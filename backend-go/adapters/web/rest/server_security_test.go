package rest_test

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/pobx/water-smart-bill/backend-go/adapters/blacklist"
	"github.com/pobx/water-smart-bill/backend-go/adapters/memory"
	"github.com/pobx/water-smart-bill/backend-go/adapters/session"
	"github.com/pobx/water-smart-bill/backend-go/adapters/web/rest"
	"github.com/pobx/water-smart-bill/backend-go/application"
	"github.com/pobx/water-smart-bill/backend-go/application/ports"
	"github.com/pobx/water-smart-bill/backend-go/application/services"
)

type errSessionRegistry struct {
	verifyErr error
}

func (e *errSessionRegistry) RegisterSession(_ context.Context, _, _, _ string, _ time.Duration) (*ports.ActiveSession, error) {
	return nil, nil
}
func (e *errSessionRegistry) VerifySession(_ context.Context, _, _ string) (bool, error) {
	return false, e.verifyErr
}
func (e *errSessionRegistry) ClearSession(_ context.Context, _, _ string) error {
	return nil
}

type leakingErrVerifier struct{}

func (v *leakingErrVerifier) VerifyAccessToken(_ context.Context, _ string) (application.Claims, error) {
	return application.Claims{}, errors.New("jwks fetch: dial tcp http://internal-keycloak:8080/certs refused")
}

func TestAuthMiddleware_SanitizesJWTErrorAndFailsClosedOnSessionError(t *testing.T) {
	// 1. JWT verify error must NOT leak internal JWKS URL
	srvLeak := rest.NewServer(rest.ServerConfig{
		AppEnv:           "production",
		Verifier:         &leakingErrVerifier{},
		Blacklist:        blacklist.NewStore(""),
		WaterService:     services.NewWaterBillService(memory.NewStore()),
		DisableRateLimit: true,
	})
	reqLeak := httptest.NewRequest(http.MethodGet, "/api/v1/me", nil)
	reqLeak.Header.Set("Authorization", "Bearer bad-tok")
	recLeak := httptest.NewRecorder()
	srvLeak.ServeHTTP(recLeak, reqLeak)
	if recLeak.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401, got %d", recLeak.Code)
	}
	if strings.Contains(recLeak.Body.String(), "internal-keycloak") {
		t.Fatalf("expected JWT error response to hide internal JWKS URL, got: %s", recLeak.Body.String())
	}

	// 2. SessionRegistry VerifySession error must fail closed (503) instead of allowing request
	orgOne := int64(1)
	srvSessErr := rest.NewServer(rest.ServerConfig{
		AppEnv: "production",
		Verifier: &staticClaimsVerifier{byToken: map[string]application.Claims{
			"valid-tok": {JTI: "j1", Subject: "sub-1", OrgID: &orgOne, Roles: []string{application.RoleAdmin}},
		}},
		Blacklist:        blacklist.NewStore(""),
		SessionRegistry:  &errSessionRegistry{verifyErr: errors.New("redis connection refused")},
		WaterService:     services.NewWaterBillService(memory.NewStore()),
		DisableRateLimit: true,
	})
	reqErr := httptest.NewRequest(http.MethodGet, "/api/v1/me", nil)
	reqErr.Header.Set("Authorization", "Bearer valid-tok")
	reqErr.Header.Set("X-Device-Id", "dev-1")
	recErr := httptest.NewRecorder()
	srvSessErr.ServeHTTP(recErr, reqErr)
	if recErr.Code != http.StatusServiceUnavailable {
		t.Fatalf("expected 503 fail-closed when SessionRegistry errors, got %d: %s", recErr.Code, recErr.Body.String())
	}

	// 3. Registered mobile session: omitting X-Device-Id MUST be rejected with 401 SESSION_REVOKED_OTHER_DEVICE
	sessReg := session.NewStore("")
	_, _ = sessReg.RegisterSession(context.Background(), "sub-mobile", "dev-active", "jti-active", time.Hour)
	srvMobile := rest.NewServer(rest.ServerConfig{
		AppEnv: "production",
		Verifier: &staticClaimsVerifier{byToken: map[string]application.Claims{
			"mob-tok": {JTI: "jti-active", Subject: "sub-mobile", OrgID: &orgOne, Roles: []string{application.RoleTabwaterStaff}},
		}},
		Blacklist:        blacklist.NewStore(""),
		SessionRegistry:  sessReg,
		WaterService:     services.NewWaterBillService(memory.NewStore()),
		DisableRateLimit: true,
	})
	reqNoDev := httptest.NewRequest(http.MethodGet, "/api/v1/me", nil)
	reqNoDev.Header.Set("Authorization", "Bearer mob-tok")
	recNoDev := httptest.NewRecorder()
	srvMobile.ServeHTTP(recNoDev, reqNoDev)
	if recNoDev.Code != http.StatusUnauthorized || !strings.Contains(recNoDev.Body.String(), "SESSION_REVOKED_OTHER_DEVICE") {
		t.Fatalf("expected 401 SESSION_REVOKED_OTHER_DEVICE when active mobile user omits X-Device-Id, got %d: %s", recNoDev.Code, recNoDev.Body.String())
	}
}

func TestUploads_SetsNoSniffHeaderAndNoDirectoryListing(t *testing.T) {
	uploadDir := t.TempDir()
	_ = os.MkdirAll(filepath.Join(uploadDir, "avatars"), 0o755)
	_ = os.WriteFile(filepath.Join(uploadDir, "avatars", "test.png"), []byte("pngdata"), 0o644)

	srv := rest.NewServer(rest.ServerConfig{
		AppEnv:           "production",
		UploadDir:        uploadDir,
		WaterService:     services.NewWaterBillService(memory.NewStore()),
		DisableRateLimit: true,
	})

	req := httptest.NewRequest(http.MethodGet, "/uploads/avatars/test.png", nil)
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200 for uploaded file, got %d", rec.Code)
	}
	if got := rec.Header().Get("X-Content-Type-Options"); got != "nosniff" {
		t.Fatalf("expected X-Content-Type-Options: nosniff, got %q", got)
	}

	// Directory listing must not succeed
	reqDir := httptest.NewRequest(http.MethodGet, "/uploads/avatars/", nil)
	recDir := httptest.NewRecorder()
	srv.ServeHTTP(recDir, reqDir)
	if recDir.Code == http.StatusOK {
		t.Fatalf("expected directory listing on /uploads/avatars/ to be blocked, got 200")
	}
}

func TestReadyz_UsesReadinessCheck(t *testing.T) {
	srv := rest.NewServer(rest.ServerConfig{
		AppEnv:       "production",
		WaterService: services.NewWaterBillService(memory.NewStore()),
		ReadinessCheck: func(_ context.Context) error {
			return errors.New("db down")
		},
	})
	req := httptest.NewRequest(http.MethodGet, "/readyz", nil)
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	if rec.Code != http.StatusServiceUnavailable {
		t.Fatalf("expected 503 when ReadinessCheck fails, got %d: %s", rec.Code, rec.Body.String())
	}
}
