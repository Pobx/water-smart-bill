package rest

import (
	"net/http"
	"net/http/httptest"
	"sync"
	"testing"
	"time"

	"github.com/labstack/echo/v4"
)

func TestWithConcurrencyQueue_Returns503AndRetryAfterWhenFull(t *testing.T) {
	e := echo.New()
	started := make(chan struct{}, 1)
	release := make(chan struct{})

	e.GET("/heavy", func(c echo.Context) error {
		select {
		case started <- struct{}{}:
		default:
		}
		<-release
		return c.String(http.StatusOK, "ok")
	}, WithConcurrencyQueue(1, 40*time.Millisecond, 2*time.Second, 5))

	var wg sync.WaitGroup
	wg.Add(1)
	rec1 := httptest.NewRecorder()
	go func() {
		defer wg.Done()
		req1 := httptest.NewRequest(http.MethodGet, "/heavy", nil)
		e.ServeHTTP(rec1, req1)
	}()

	<-started

	rec2 := httptest.NewRecorder()
	req2 := httptest.NewRequest(http.MethodGet, "/heavy", nil)
	e.ServeHTTP(rec2, req2)

	if rec2.Code != http.StatusServiceUnavailable {
		t.Fatalf("expected 503 when queue wait expires, got %d", rec2.Code)
	}
	if got := rec2.Header().Get("Retry-After"); got != "5" {
		t.Fatalf("expected Retry-After=5, got %q", got)
	}

	close(release)
	wg.Wait()
	if rec1.Code != http.StatusOK {
		t.Fatalf("expected first request to succeed with 200, got %d", rec1.Code)
	}
}

func TestWithConcurrencyQueue_AppliesExecTimeoutAfterAcquiringSlot(t *testing.T) {
	e := echo.New()
	var deadlineRemaining time.Duration
	var hasDeadline bool

	e.GET("/heavy", func(c echo.Context) error {
		dl, ok := c.Request().Context().Deadline()
		hasDeadline = ok
		if ok {
			deadlineRemaining = time.Until(dl)
		}
		return c.NoContent(http.StatusOK)
	}, WithConcurrencyQueue(2, 50*time.Millisecond, 500*time.Millisecond, 5))

	rec := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, "/heavy", nil)
	e.ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200, got %d", rec.Code)
	}
	if !hasDeadline {
		t.Fatalf("expected exec context deadline to be set")
	}
	if deadlineRemaining <= 0 || deadlineRemaining > 600*time.Millisecond {
		t.Fatalf("expected deadline around 500ms, got %v", deadlineRemaining)
	}
}
