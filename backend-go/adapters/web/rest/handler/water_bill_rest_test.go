package handler_test

import (
	"bytes"
	"context"
	"errors"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/labstack/echo/v4"

	"github.com/pobx/water-smart-bill/backend-go/adapters/web/rest/handler"
	"github.com/pobx/water-smart-bill/backend-go/application"
	"github.com/pobx/water-smart-bill/backend-go/application/ports"
)

type stubService struct {
	ports.WaterBillServiceInterface
	lastPayCmd     application.PayWaterInvoiceCommand
	lastBulkPayCmd application.BulkPaymentCommand
	avatarErr      error
}

func (s *stubService) PayInvoice(_ context.Context, _ application.Claims, cmd application.PayWaterInvoiceCommand) (application.WaterInvoice, error) {
	s.lastPayCmd = cmd
	return application.WaterInvoice{ID: cmd.InvoiceID, Status: "paid"}, nil
}

func (s *stubService) PayInvoicesBulk(_ context.Context, _ application.Claims, cmd application.BulkPaymentCommand) (application.PaymentBatchResult, error) {
	s.lastBulkPayCmd = cmd
	return application.PaymentBatchResult{BatchID: cmd.BatchID}, nil
}

func (s *stubService) UpdateHomeownerAvatar(_ context.Context, _ application.Claims, _ int64, avatarURL string) (application.HomeownerUser, error) {
	if s.avatarErr != nil {
		return application.HomeownerUser{}, s.avatarErr
	}
	return application.HomeownerUser{ID: 1, ImageURL: avatarURL}, nil
}

func TestMapDomainError_SanitizesInternalError(t *testing.T) {
	e := echo.New()
	req := httptest.NewRequest(http.MethodGet, "/", nil)
	rec := httptest.NewRecorder()
	c := e.NewContext(req, rec)

	_ = handler.MapDomainError(c, errors.New("pq: relation secret_table does not exist at /var/lib/pg"))
	if rec.Code != http.StatusInternalServerError {
		t.Fatalf("expected 500, got %d", rec.Code)
	}
	if strings.Contains(rec.Body.String(), "secret_table") || strings.Contains(rec.Body.String(), "/var/lib/pg") {
		t.Fatalf("expected 500 response to sanitize raw internal error, got: %s", rec.Body.String())
	}
}

func TestPayInvoice_UsesClaimsCashierIDAndRejectsMalformedJSON(t *testing.T) {
	e := echo.New()
	svc := &stubService{}
	h := handler.NewWaterBillRestHandler(svc, nil, t.TempDir())

	// 1. Malformed JSON -> 400 Bad Request
	reqBad := httptest.NewRequest(http.MethodPost, "/api/v1/tabwater/invoices/10/pay", strings.NewReader(`{"payment_method":`))
	reqBad.Header.Set("Content-Type", "application/json")
	recBad := httptest.NewRecorder()
	cBad := e.NewContext(reqBad, recBad)
	cBad.SetParamNames("id")
	cBad.SetParamValues("10")
	_ = h.PayInvoice(cBad)
	if recBad.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 on malformed JSON, got %d: %s", recBad.Code, recBad.Body.String())
	}

	// 2. Valid JSON with numeric UserID in claims -> CashierID uses claims.UserID (42), not hardcoded 1
	uid := int64(42)
	reqOK := httptest.NewRequest(http.MethodPost, "/api/v1/tabwater/invoices/10/pay", strings.NewReader(`{"payment_method":"cash"}`))
	reqOK.Header.Set("Content-Type", "application/json")
	recOK := httptest.NewRecorder()
	cOK := e.NewContext(reqOK, recOK)
	cOK.SetParamNames("id")
	cOK.SetParamValues("10")
	cOK.Set(handler.ClaimsContextKey, application.Claims{Subject: "sub-cashier", UserID: &uid})
	if err := h.PayInvoice(cOK); err != nil {
		t.Fatalf("PayInvoice returned err: %v", err)
	}
	if recOK.Code != http.StatusOK {
		t.Fatalf("expected 200, got %d: %s", recOK.Code, recOK.Body.String())
	}
	if svc.lastPayCmd.CashierID != 42 {
		t.Fatalf("expected CashierID=42 from claims.UserID, got %d", svc.lastPayCmd.CashierID)
	}

	// 3. Bulk payment also uses claims.UserID
	reqBulk := httptest.NewRequest(http.MethodPost, "/api/v1/tabwater/payments/bulk", strings.NewReader(`{"user_id":5,"invoice_ids":[1,2],"amount":100,"batch_id":"11111111-1111-4111-8111-111111111111","payment_method":"cash"}`))
	reqBulk.Header.Set("Content-Type", "application/json")
	recBulk := httptest.NewRecorder()
	cBulk := e.NewContext(reqBulk, recBulk)
	cBulk.Set(handler.ClaimsContextKey, application.Claims{Subject: "sub-cashier", UserID: &uid})
	if err := h.PayInvoicesBulk(cBulk); err != nil {
		t.Fatalf("PayInvoicesBulk returned err: %v", err)
	}
	if recBulk.Code != http.StatusOK {
		t.Fatalf("expected 200 for bulk pay, got %d: %s", recBulk.Code, recBulk.Body.String())
	}
	if svc.lastBulkPayCmd.CashierID != 42 {
		t.Fatalf("expected bulk CashierID=42 from claims.UserID, got %d", svc.lastBulkPayCmd.CashierID)
	}
}

func TestUploadHomeownerAvatar_UUIDFilenameAndCleanupOnError(t *testing.T) {
	uploadDir := t.TempDir()
	_ = os.MkdirAll(filepath.Join(uploadDir, "avatars"), 0o755)

	// Minimal valid 1x1 PNG header bytes (enough for http.DetectContentType -> image/png)
	pngBytes := []byte{
		0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
		0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
	}

	makeAvatarReq := func() *http.Request {
		var buf bytes.Buffer
		w := multipart.NewWriter(&buf)
		part, _ := w.CreateFormFile("avatar", "me.png")
		_, _ = part.Write(pngBytes)
		_ = w.Close()
		req := httptest.NewRequest(http.MethodPost, "/api/v1/users/7/avatar", &buf)
		req.Header.Set("Content-Type", w.FormDataContentType())
		return req
	}

	// 1. Success: filename must NOT be predictable "user-7-..."
	e := echo.New()
	svcOK := &stubService{}
	hOK := handler.NewWaterBillRestHandler(svcOK, nil, uploadDir)
	recOK := httptest.NewRecorder()
	cOK := e.NewContext(makeAvatarReq(), recOK)
	cOK.SetParamNames("id")
	cOK.SetParamValues("7")
	_ = hOK.UploadHomeownerAvatar(cOK)
	if recOK.Code != http.StatusOK {
		t.Fatalf("expected 200, got %d: %s", recOK.Code, recOK.Body.String())
	}
	if strings.Contains(recOK.Body.String(), "user-7-") {
		t.Fatalf("expected unpredictable UUID avatar filename, got: %s", recOK.Body.String())
	}

	// 2. DB failure: orphaned file MUST be deleted from disk
	uploadDir2 := t.TempDir()
	_ = os.MkdirAll(filepath.Join(uploadDir2, "avatars"), 0o755)
	svcErr := &stubService{avatarErr: errors.New("db write failed")}
	hErr := handler.NewWaterBillRestHandler(svcErr, nil, uploadDir2)
	recErr := httptest.NewRecorder()
	cErr := e.NewContext(makeAvatarReq(), recErr)
	cErr.SetParamNames("id")
	cErr.SetParamValues("7")
	_ = hErr.UploadHomeownerAvatar(cErr)
	if recErr.Code != http.StatusInternalServerError {
		t.Fatalf("expected 500 on service error, got %d", recErr.Code)
	}
	entries, _ := os.ReadDir(filepath.Join(uploadDir2, "avatars"))
	if len(entries) != 0 {
		t.Fatalf("expected orphaned avatar file to be cleaned up on service error, found %d files", len(entries))
	}
}
