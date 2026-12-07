package rest

import (
	"fmt"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/labstack/echo/v4"
	"golang.org/x/time/rate"
)

func TestRateLimiterStore_Returns429WithRetryAfterWhenBurstExceeded(t *testing.T) {
	e := echo.New()
	store := NewRateLimiterStore(rate.Every(3*time.Second), 2, time.Minute, 5)
	e.GET("/limited", func(c echo.Context) error {
		return c.NoContent(http.StatusOK)
	}, store.Middleware(func(c echo.Context) string { return "sub:user-1" }))

	for i := 0; i < 2; i++ {
		rec := httptest.NewRecorder()
		req := httptest.NewRequest(http.MethodGet, "/limited", nil)
		e.ServeHTTP(rec, req)
		if rec.Code != http.StatusOK {
			t.Fatalf("request %d expected 200, got %d", i+1, rec.Code)
		}
	}

	rec := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, "/limited", nil)
	e.ServeHTTP(rec, req)
	if rec.Code != http.StatusTooManyRequests {
		t.Fatalf("expected 429 on 3rd burst request, got %d", rec.Code)
	}
	if got := rec.Header().Get("Retry-After"); got != "5" {
		t.Fatalf("expected Retry-After=5, got %q", got)
	}
}

func TestCORS_StrictAllowedOriginsInProduction(t *testing.T) {
	srv := NewServer(ServerConfig{
		AppEnv:         "production",
		AllowedOrigins: []string{"https://prod-site1.wsbill.tech"},
	})

	// Allowed origin receives matching Access-Control-Allow-Origin
	reqOK := httptest.NewRequest(http.MethodOptions, "/healthz", nil)
	reqOK.Header.Set("Origin", "https://prod-site1.wsbill.tech")
	reqOK.Header.Set("Access-Control-Request-Method", http.MethodGet)
	recOK := httptest.NewRecorder()
	srv.ServeHTTP(recOK, reqOK)
	if got := recOK.Header().Get("Access-Control-Allow-Origin"); got != "https://prod-site1.wsbill.tech" {
		t.Fatalf("expected allowed origin header, got %q", got)
	}

	// Untrusted origin MUST NOT receive Access-Control-Allow-Origin or wildcard *
	reqEvil := httptest.NewRequest(http.MethodOptions, "/healthz", nil)
	reqEvil.Header.Set("Origin", "https://evil.example.com")
	reqEvil.Header.Set("Access-Control-Request-Method", http.MethodGet)
	recEvil := httptest.NewRecorder()
	srv.ServeHTTP(recEvil, reqEvil)
	if got := recEvil.Header().Get("Access-Control-Allow-Origin"); got != "" {
		t.Fatalf("expected empty Access-Control-Allow-Origin for untrusted origin, got %q", got)
	}
}

func TestCORS_ProductionEmptyOriginsDeniesAllInsteadOfWildcard(t *testing.T) {
	for _, tc := range []struct {
		name    string
		env     string
		origins []string
	}{
		{name: "production nil origins", env: "production", origins: nil},
		{name: "prod whitespace origins", env: "prod", origins: []string{"  ", ""}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			srv := NewServer(ServerConfig{
				AppEnv:         tc.env,
				AllowedOrigins: tc.origins,
			})
			req := httptest.NewRequest(http.MethodOptions, "/healthz", nil)
			req.Header.Set("Origin", "https://evil.example.com")
			req.Header.Set("Access-Control-Request-Method", http.MethodGet)
			rec := httptest.NewRecorder()
			srv.ServeHTTP(rec, req)
			if got := rec.Header().Get("Access-Control-Allow-Origin"); got != "" {
				t.Fatalf("expected empty Access-Control-Allow-Origin in prod with empty config, got %q", got)
			}
		})
	}
}

func TestRateLimiterStore_BatchEvictsOldestAtMaxKeys(t *testing.T) {
	store := NewRateLimiterStore(rate.Limit(10), 10, time.Hour, 5)
	store.maxKeys = 100

	for i := 0; i < 100; i++ {
		store.Allow(fmt.Sprintf("k-%d", i))
	}
	// Inserting the 101st key should trigger batch eviction (at least 10% = 10 keys removed)
	store.Allow("k-trigger")

	store.mu.Lock()
	size := len(store.entries)
	store.mu.Unlock()

	if size > 92 {
		t.Fatalf("expected batch eviction (~10%%) to bring map size <= 92, got %d", size)
	}
}
