package rest_test

import (
	"bytes"
	"encoding/base64"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/pobx/water-smart-bill/backend-go/adapters/blacklist"
	"github.com/pobx/water-smart-bill/backend-go/adapters/memory"
	"github.com/pobx/water-smart-bill/backend-go/adapters/web/rest"
	"github.com/pobx/water-smart-bill/backend-go/application/services"
)

func makeFakeJWT(sub, jti string) string {
	header := base64.RawURLEncoding.EncodeToString([]byte(`{"alg":"RS256","typ":"JWT"}`))
	payloadBytes, _ := json.Marshal(map[string]string{"sub": sub, "jti": jti})
	payload := base64.RawURLEncoding.EncodeToString(payloadBytes)
	return header + "." + payload + ".sig"
}

func TestAuthBFFLoginAndSingleDeviceRevocation(t *testing.T) {
	callNum := 0
	mockKC := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		_ = r.ParseForm()
		if r.FormValue("grant_type") == "password" {
			if r.FormValue("username") != "somchai_staff" || r.FormValue("password") != "water1234" {
				w.WriteHeader(http.StatusUnauthorized)
				_, _ = w.Write([]byte(`{"error":"invalid_grant"}`))
				return
			}
			callNum++
			jti := "jti-dev-1"
			if callNum > 1 {
				jti = "jti-dev-2"
			}
			w.Header().Set("Content-Type", "application/json")
			_ = json.NewEncoder(w).Encode(map[string]any{
				"access_token":  makeFakeJWT("sub-somchai", jti),
				"refresh_token": "refresh-" + jti,
				"id_token":      "id-" + jti,
				"expires_in":    300,
				"token_type":    "Bearer",
			})
			return
		}
		if r.FormValue("grant_type") == "refresh_token" {
			w.Header().Set("Content-Type", "application/json")
			_ = json.NewEncoder(w).Encode(map[string]any{
				"access_token":  makeFakeJWT("sub-somchai", "jti-refreshed"),
				"refresh_token": "refresh-new",
				"expires_in":    300,
				"token_type":    "Bearer",
			})
			return
		}
		w.WriteHeader(http.StatusBadRequest)
	}))
	defer mockKC.Close()

	store := memory.NewStore()
	svc := services.NewWaterBillService(store)
	bl := blacklist.NewStore("")
	srv := rest.NewServer(rest.ServerConfig{
		AppEnv:           "demo",
		Verifier:         &stubVerifier{},
		Blacklist:        bl,
		WaterService:     svc,
		KeycloakTokenURL: mockKC.URL,
		KeycloakClientID: "water-web",
	})

	// 1. Invalid password -> 401
	badBody, _ := json.Marshal(map[string]string{"username": "somchai_staff", "password": "wrong"})
	reqBad := httptest.NewRequest(http.MethodPost, "/api/v1/auth/login", bytes.NewReader(badBody))
	reqBad.Header.Set("Content-Type", "application/json")
	reqBad.Header.Set("X-Device-Id", "device-1")
	recBad := httptest.NewRecorder()
	srv.ServeHTTP(recBad, reqBad)
	if recBad.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 for wrong password, got %d: %s", recBad.Code, recBad.Body.String())
	}

	// 2. Device 1 valid login -> 200 OK
	okBody, _ := json.Marshal(map[string]string{"username": "somchai_staff", "password": "water1234"})
	req1 := httptest.NewRequest(http.MethodPost, "/api/v1/auth/login", bytes.NewReader(okBody))
	req1.Header.Set("Content-Type", "application/json")
	req1.Header.Set("X-Device-Id", "device-1")
	rec1 := httptest.NewRecorder()
	srv.ServeHTTP(rec1, req1)
	if rec1.Code != http.StatusOK {
		t.Fatalf("expected 200 for device-1 login, got %d: %s", rec1.Code, rec1.Body.String())
	}

	// 3. Device 2 valid login -> 200 OK with revoked_previous=true & jti-dev-1 blacklisted
	req2 := httptest.NewRequest(http.MethodPost, "/api/v1/auth/login", bytes.NewReader(okBody))
	req2.Header.Set("Content-Type", "application/json")
	req2.Header.Set("X-Device-Id", "device-2")
	rec2 := httptest.NewRecorder()
	srv.ServeHTTP(rec2, req2)
	if rec2.Code != http.StatusOK || !strings.Contains(rec2.Body.String(), `"revoked_previous":true`) {
		t.Fatalf("expected 200 with revoked_previous=true, got %d: %s", rec2.Code, rec2.Body.String())
	}
	revoked, _ := bl.IsRevoked(t.Context(), "jti-dev-1")
	if !revoked {
		t.Fatalf("expected jti-dev-1 to be blacklisted immediately after device-2 login")
	}

	// 4. Revoked Device 1 tries to refresh -> 401 SESSION_REVOKED_OTHER_DEVICE
	refBody, _ := json.Marshal(map[string]string{"refresh_token": "refresh-jti-dev-1"})
	reqRef := httptest.NewRequest(http.MethodPost, "/api/v1/auth/refresh", bytes.NewReader(refBody))
	reqRef.Header.Set("Content-Type", "application/json")
	reqRef.Header.Set("X-Device-Id", "device-1")
	recRef := httptest.NewRecorder()
	srv.ServeHTTP(recRef, reqRef)
	if recRef.Code != http.StatusUnauthorized || !strings.Contains(recRef.Body.String(), "SESSION_REVOKED_OTHER_DEVICE") {
		t.Fatalf("expected 401 SESSION_REVOKED_OTHER_DEVICE on refresh for revoked device-1, got %d: %s", recRef.Code, recRef.Body.String())
	}
}
