package rest

import (
	"context"
	"net/http"
	"strconv"
	"time"

	"github.com/labstack/echo/v4"

	"github.com/pobx/water-smart-bill/backend-go/adapters/web/rest/handler"
)

// WithConcurrencyQueue limits concurrent execution on heavy endpoints (e.g. batch sync,
// offline bundle, reports). Excess requests wait politely up to maxWait; if still full,
// the middleware responds with 503 Service Unavailable + Retry-After so clients/WorkManager
// retry gracefully without exhausting database connections.
//
// execTimeout starts AFTER acquiring a concurrency slot, ensuring total request duration
// remains bounded within the <= 10s server timeout budget (e.g. 3s wait + 6s exec).
func WithConcurrencyQueue(maxConcurrent int, maxWait time.Duration, execTimeout time.Duration, retryAfterSeconds int) echo.MiddlewareFunc {
	if maxConcurrent <= 0 {
		maxConcurrent = 5
	}
	if maxWait <= 0 {
		maxWait = 3 * time.Second
	}
	if execTimeout <= 0 {
		execTimeout = 6 * time.Second
	}
	if retryAfterSeconds <= 0 {
		retryAfterSeconds = 5
	}
	retryHeader := strconv.Itoa(retryAfterSeconds)
	sem := make(chan struct{}, maxConcurrent)

	return func(next echo.HandlerFunc) echo.HandlerFunc {
		return func(c echo.Context) error {
			reqCtx := c.Request().Context()
			timer := time.NewTimer(maxWait)
			defer timer.Stop()

			select {
			case sem <- struct{}{}:
				defer func() { <-sem }()
			case <-timer.C:
				c.Response().Header().Set("Retry-After", retryHeader)
				return handler.WriteProblem(
					c,
					http.StatusServiceUnavailable,
					"Service Unavailable",
					"server queue is busy, please retry shortly",
				)
			case <-reqCtx.Done():
				return handler.WriteProblem(
					c,
					http.StatusRequestTimeout,
					"Request Timeout",
					"request cancelled while waiting in queue",
				)
			}

			execCtx, cancel := context.WithTimeout(reqCtx, execTimeout)
			defer cancel()
			c.SetRequest(c.Request().WithContext(execCtx))
			return next(c)
		}
	}
}

// WithRequestTimeout bounds normal API request execution with a context deadline
// when no tighter deadline is already set on the request context.
func WithRequestTimeout(timeout time.Duration) echo.MiddlewareFunc {
	if timeout <= 0 {
		timeout = 4 * time.Second
	}
	return func(next echo.HandlerFunc) echo.HandlerFunc {
		return func(c echo.Context) error {
			ctx, cancel := context.WithTimeout(c.Request().Context(), timeout)
			defer cancel()
			c.SetRequest(c.Request().WithContext(ctx))
			return next(c)
		}
	}
}
