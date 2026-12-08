package rest_test

import (
	"bytes"
	"context"
	"encoding/base64"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/pobx/water-smart-bill/backend-go/adapters/blacklist"
	"github.com/pobx/water-smart-bill/backend-go/adapters/memory"
	"github.com/pobx/water-smart-bill/backend-go/adapters/session"
	"github.com/pobx/water-smart-bill/backend-go/adapters/web/rest"
	"github.com/pobx/water-smart-bill/backend-go/application"
	"github.com/pobx/water-smart-bill/backend-go/application/services"
)

type staticClaimsVerifier struct {
	byToken map[string]application.Claims
}

func (s *staticClaimsVerifier) VerifyAccessToken(_ context.Context, rawToken string) (application.Claims, error) {
	if cl, ok := s.byToken[rawToken]; ok {
		return cl, nil
	}
	return application.Claims{}, application.ErrUnauthorized
}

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

	// 5. Revoked device omitting X-Device-Id on refresh MUST ALSO be rejected with 401 SESSION_REVOKED_OTHER_DEVICE
	reqRefNoDev := httptest.NewRequest(http.MethodPost, "/api/v1/auth/refresh", bytes.NewReader(refBody))
	reqRefNoDev.Header.Set("Content-Type", "application/json")
	recRefNoDev := httptest.NewRecorder()
	srv.ServeHTTP(recRefNoDev, reqRefNoDev)
	if recRefNoDev.Code != http.StatusUnauthorized || !strings.Contains(recRefNoDev.Body.String(), "SESSION_REVOKED_OTHER_DEVICE") {
		t.Fatalf("expected 401 SESSION_REVOKED_OTHER_DEVICE when omitting X-Device-Id on refresh, got %d: %s", recRefNoDev.Code, recRefNoDev.Body.String())
	}
}

func TestAuthBFF_Keycloak5xxReturns502Not401(t *testing.T) {
	mockKC := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusInternalServerError)
		_, _ = w.Write([]byte(`{"error":"server_error"}`))
	}))
	defer mockKC.Close()

	srv := rest.NewServer(rest.ServerConfig{
		AppEnv:           "demo",
		Verifier:         &stubVerifier{},
		Blacklist:        blacklist.NewStore(""),
		WaterService:     services.NewWaterBillService(memory.NewStore()),
		KeycloakTokenURL: mockKC.URL,
		KeycloakClientID: "water-web",
		DisableRateLimit: true,
	})

	loginBody, _ := json.Marshal(map[string]string{"username": "somchai", "password": "secret"})
	req := httptest.NewRequest(http.MethodPost, "/api/v1/auth/login", bytes.NewReader(loginBody))
	req.Header.Set("Content-Type", "application/json")
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, req)
	if rec.Code != http.StatusBadGateway {
		t.Fatalf("expected 502 Bad Gateway on Keycloak 5xx login, got %d: %s", rec.Code, rec.Body.String())
	}

	refBody, _ := json.Marshal(map[string]string{"refresh_token": "tok-1"})
	reqRef := httptest.NewRequest(http.MethodPost, "/api/v1/auth/refresh", bytes.NewReader(refBody))
	reqRef.Header.Set("Content-Type", "application/json")
	recRef := httptest.NewRecorder()
	srv.ServeHTTP(recRef, reqRef)
	if recRef.Code != http.StatusBadGateway {
		t.Fatalf("expected 502 Bad Gateway on Keycloak 5xx refresh, got %d: %s", recRef.Code, recRef.Body.String())
	}
}

func TestAuthBFF_RejectsMissingSubClaimAndSessionRegistryError(t *testing.T) {
	// Token intentionally missing "sub" (simulating misconfigured Keycloak 26 without "basic" scope)
	noSubJWT := makeFakeJWT("", "jti-missing-sub-1")
	validJWT := makeFakeJWT("sub-valid-1", "jti-valid-1")

	var issueNoSub bool
	mockKC := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		tok := validJWT
		if issueNoSub {
			tok = noSubJWT
		}
		_ = json.NewEncoder(w).Encode(map[string]any{
			"access_token":  tok,
			"refresh_token": "rt-1",
			"expires_in":    300,
			"token_type":    "Bearer",
		})
	}))
	defer mockKC.Close()

	bl := blacklist.NewStore("")
	srv := rest.NewServer(rest.ServerConfig{
		AppEnv:           "production",
		Verifier:         &stubVerifier{},
		Blacklist:        bl,
		SessionRegistry:  session.NewStore(""),
		WaterService:     services.NewWaterBillService(memory.NewStore()),
		KeycloakTokenURL: mockKC.URL,
		KeycloakClientID: "water-web",
		DisableRateLimit: true,
	})

	// 1. Login with token missing sub -> 502 Bad Gateway (fail closed)
	issueNoSub = true
	loginBody, _ := json.Marshal(map[string]string{"username": "qa_admin", "password": "secret"})
	reqLogin := httptest.NewRequest(http.MethodPost, "/api/v1/auth/login", bytes.NewReader(loginBody))
	reqLogin.Header.Set("Content-Type", "application/json")
	reqLogin.Header.Set("X-Device-Id", "dev-1")
	recLogin := httptest.NewRecorder()
	srv.ServeHTTP(recLogin, reqLogin)
	if recLogin.Code != http.StatusBadGateway {
		t.Fatalf("expected 502 Bad Gateway on login when Keycloak token lacks sub, got %d: %s", recLogin.Code, recLogin.Body.String())
	}

	// 2. Refresh with token missing sub -> 502 Bad Gateway and newly issued JTI is blacklisted
	refBody, _ := json.Marshal(map[string]string{"refresh_token": "rt-1"})
	reqRef := httptest.NewRequest(http.MethodPost, "/api/v1/auth/refresh", bytes.NewReader(refBody))
	reqRef.Header.Set("Content-Type", "application/json")
	reqRef.Header.Set("X-Device-Id", "dev-1")
	recRef := httptest.NewRecorder()
	srv.ServeHTTP(recRef, reqRef)
	if recRef.Code != http.StatusBadGateway {
		t.Fatalf("expected 502 Bad Gateway on refresh when Keycloak token lacks sub, got %d: %s", recRef.Code, recRef.Body.String())
	}
	if revoked, _ := bl.IsRevoked(context.Background(), "jti-missing-sub-1"); !revoked {
		t.Fatalf("expected JTI from rejected missing-sub refresh token to be blacklisted")
	}

	// 3. Login with valid sub when SessionRegistry errors -> 503 Service Unavailable (fail closed)
	issueNoSub = false
	srvErrReg := rest.NewServer(rest.ServerConfig{
		AppEnv:           "production",
		Verifier:         &stubVerifier{},
		Blacklist:        blacklist.NewStore(""),
		SessionRegistry:  &errSessionRegistry{regErr: errors.New("redis down")},
		WaterService:     services.NewWaterBillService(memory.NewStore()),
		KeycloakTokenURL: mockKC.URL,
		KeycloakClientID: "water-web",
		DisableRateLimit: true,
	})
	reqErr := httptest.NewRequest(http.MethodPost, "/api/v1/auth/login", bytes.NewReader(loginBody))
	reqErr.Header.Set("Content-Type", "application/json")
	reqErr.Header.Set("X-Device-Id", "dev-1")
	recErr := httptest.NewRecorder()
	srvErrReg.ServeHTTP(recErr, reqErr)
	if recErr.Code != http.StatusServiceUnavailable {
		t.Fatalf("expected 503 Service Unavailable when SessionRegistry fails on login, got %d: %s", recErr.Code, recErr.Body.String())
	}
}

func TestKeycloakRealmConfigsAllowAdminOrgIDAttributeAndStaffMeterAccess(t *testing.T) {
	realmFiles := []string{
		filepath.Join("..", "..", "..", "..", "deploy", "keycloak", "realm-water.prod.json"),
		filepath.Join("..", "..", "..", "..", "deploy", "keycloak", "realm-water.json"),
	}

	for _, relPath := range realmFiles {
		raw, err := os.ReadFile(relPath)
		if err != nil {
			t.Fatalf("read %s: %v", relPath, err)
		}
		var realm struct {
			Components map[string][]struct {
				ProviderID string              `json:"providerId"`
				Config     map[string][]string `json:"config"`
			} `json:"components"`
			Clients []struct {
				ClientID            string   `json:"clientId"`
				DefaultClientScopes []string `json:"defaultClientScopes"`
				ProtocolMappers     []struct {
					Name   string            `json:"name"`
					Config map[string]string `json:"config"`
				} `json:"protocolMappers"`
			} `json:"clients"`
		}
		if err := json.Unmarshal(raw, &realm); err != nil {
			t.Fatalf("parse %s: %v", relPath, err)
		}

		providers := realm.Components["org.keycloak.userprofile.UserProfileProvider"]
		if len(providers) == 0 {
			t.Fatalf("%s: missing org.keycloak.userprofile.UserProfileProvider component — Keycloak 26 strips unmanaged org_id attributes on Admin REST API user creation!", relPath)
		}
		cfgList := providers[0].Config["kc.user.profile.config"]
		if len(cfgList) == 0 {
			t.Fatalf("%s: missing kc.user.profile.config", relPath)
		}
		var upCfg struct {
			UnmanagedAttributePolicy string `json:"unmanagedAttributePolicy"`
		}
		if err := json.Unmarshal([]byte(cfgList[0]), &upCfg); err != nil {
			t.Fatalf("%s: invalid kc.user.profile.config JSON: %v", relPath, err)
		}
		if upCfg.UnmanagedAttributePolicy != "ADMIN_EDIT" {
			t.Fatalf("%s: expected unmanagedAttributePolicy=ADMIN_EDIT (prevents Keycloak 26 stripping org_id while blocking end-user self-edit), got %q", relPath, upCfg.UnmanagedAttributePolicy)
		}

		for _, targetClient := range []string{"water-web", "water-mobile"} {
			foundOrgMapper := false
			foundAudMapper := false
			for _, cl := range realm.Clients {
				if cl.ClientID != targetClient {
					continue
				}
				if len(cl.DefaultClientScopes) > 0 {
					hasBasic := false
					for _, sc := range cl.DefaultClientScopes {
						if sc == "basic" {
							hasBasic = true
							break
						}
					}
					if !hasBasic {
						t.Fatalf("%s client %s specifies defaultClientScopes=%v without \"basic\" (Keycloak 26 omits sub claim without basic scope!)", relPath, targetClient, cl.DefaultClientScopes)
					}
				}
				for _, pm := range cl.ProtocolMappers {
					if pm.Config["claim.name"] == "org_id" && pm.Config["access.token.claim"] == "true" {
						foundOrgMapper = true
					}
					if pm.Config["included.client.audience"] == "water-api" && pm.Config["access.token.claim"] == "true" {
						foundAudMapper = true
					}
				}
			}
			if !foundOrgMapper || !foundAudMapper {
				t.Fatalf("%s client %s missing org_id (%v) or water-api audience (%v) mapper", relPath, targetClient, foundOrgMapper, foundAudMapper)
			}
		}
	}

	// Verify somchai_staff (tabwater_staff + org_id=1) gets 200 OK on offline-bundle & meter-routes,
	// whereas missing org_id returns 403 with clear diagnostic detail.
	orgOne := int64(1)
	verifier := &staticClaimsVerifier{
		byToken: map[string]application.Claims{
			"tok-somchai-ok": {
				JTI:      "jti-ok",
				Subject:  "sub-somchai",
				Username: "somchai_staff",
				Roles:    []string{application.RoleTabwaterStaff},
				OrgID:    &orgOne,
			},
			"tok-somchai-no-org": {
				JTI:      "jti-no-org",
				Subject:  "sub-somchai",
				Username: "somchai_staff",
				Roles:    []string{application.RoleTabwaterStaff},
				OrgID:    nil,
			},
		},
	}
	srv := rest.NewServer(rest.ServerConfig{
		AppEnv:       "production",
		Verifier:     verifier,
		Blacklist:    blacklist.NewStore(""),
		WaterService: services.NewWaterBillService(memory.NewStore()),
	})

	for _, path := range []string{"/api/v1/tabwater/offline-bundle", "/api/v1/tabwater/meter-routes"} {
		reqOK := httptest.NewRequest(http.MethodGet, path, nil)
		reqOK.Header.Set("Authorization", "Bearer tok-somchai-ok")
		recOK := httptest.NewRecorder()
		srv.ServeHTTP(recOK, reqOK)
		if recOK.Code != http.StatusOK {
			t.Fatalf("expected 200 OK for somchai_staff on %s, got %d: %s", path, recOK.Code, recOK.Body.String())
		}
	}

	reqNoOrg := httptest.NewRequest(http.MethodGet, "/api/v1/tabwater/offline-bundle", nil)
	reqNoOrg.Header.Set("Authorization", "Bearer tok-somchai-no-org")
	recNoOrg := httptest.NewRecorder()
	srv.ServeHTTP(recNoOrg, reqNoOrg)
	if recNoOrg.Code != http.StatusForbidden || !strings.Contains(recNoOrg.Body.String(), "missing org_id") {
		t.Fatalf("expected 403 mentioning missing org_id when OrgID is nil, got %d: %s", recNoOrg.Code, recNoOrg.Body.String())
	}
}

func TestHealthzAndVersionEndpointsExposeSemVer(t *testing.T) {
	srv := rest.NewServer(rest.ServerConfig{
		AppEnv:       "production",
		AppVersion:   "1.1.0",
		AppCommit:    "e5721d1",
		AppBuildTime: "2026-12-06T06:00:00Z",
		Verifier:     &stubVerifier{},
		Blacklist:    blacklist.NewStore(""),
		WaterService: services.NewWaterBillService(memory.NewStore()),
	})

	for _, tc := range []struct {
		path string
		want []string
	}{
		{path: "/healthz", want: []string{`"status":"ok"`, `"version":"1.1.0"`, `"commit":"e5721d1"`}},
		{path: "/version", want: []string{`"service":"water-smart-bill-api"`, `"version":"1.1.0"`, `"commit":"e5721d1"`}},
	} {
		req := httptest.NewRequest(http.MethodGet, tc.path, nil)
		rec := httptest.NewRecorder()
		srv.ServeHTTP(rec, req)
		if rec.Code != http.StatusOK {
			t.Fatalf("%s returned %d: %s", tc.path, rec.Code, rec.Body.String())
		}
		for _, needle := range tc.want {
			if !strings.Contains(rec.Body.String(), needle) {
				t.Fatalf("%s missing %s in %s", tc.path, needle, rec.Body.String())
			}
		}
	}
}

