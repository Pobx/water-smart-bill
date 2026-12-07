package rest

import (
	"net/http"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/labstack/echo/v4"
	"golang.org/x/time/rate"

	"github.com/pobx/water-smart-bill/backend-go/adapters/web/rest/handler"
)

type limiterEntry struct {
	limiter  *rate.Limiter
	lastSeen time.Time
}

// RateLimiterStore manages per-key token-bucket rate limiters with bounded
// memory and lazy/periodic TTL eviction to prevent unbounded map growth.
type RateLimiterStore struct {
	mu           sync.Mutex
	entries      map[string]*limiterEntry
	limit        rate.Limit
	burst        int
	idleTTL      time.Duration
	maxKeys      int
	lastSweep    time.Time
	retryAfter   string
	sweepEvery   time.Duration
}

func NewRateLimiterStore(limit rate.Limit, burst int, idleTTL time.Duration, retryAfterSeconds int) *RateLimiterStore {
	if burst <= 0 {
		burst = 1
	}
	if idleTTL <= 0 {
		idleTTL = 10 * time.Minute
	}
	if retryAfterSeconds <= 0 {
		retryAfterSeconds = 5
	}
	return &RateLimiterStore{
		entries:    make(map[string]*limiterEntry, 128),
		limit:      limit,
		burst:      burst,
		idleTTL:    idleTTL,
		maxKeys:    10000,
		lastSweep:  time.Now(),
		retryAfter: strconv.Itoa(retryAfterSeconds),
		sweepEvery: 5 * time.Minute,
	}
}

func (s *RateLimiterStore) Allow(key string) bool {
	now := time.Now()
	s.mu.Lock()
	defer s.mu.Unlock()

	if now.Sub(s.lastSweep) >= s.sweepEvery || len(s.entries) >= s.maxKeys {
		for k, e := range s.entries {
			if now.Sub(e.lastSeen) > s.idleTTL {
				delete(s.entries, k)
			}
		}
		if len(s.entries) >= s.maxKeys {
			// Batch-evict the oldest 10% of entries so subsequent insertions are O(1) amortized
			// and active victims are not randomly evicted on every new key.
			evictCount := s.maxKeys / 10
			if evictCount < 1 {
				evictCount = 1
			}
			type kv struct {
				key      string
				lastSeen time.Time
			}
			snapshot := make([]kv, 0, len(s.entries))
			for k, e := range s.entries {
				snapshot = append(snapshot, kv{key: k, lastSeen: e.lastSeen})
			}
			sort.Slice(snapshot, func(i, j int) bool {
				return snapshot[i].lastSeen.Before(snapshot[j].lastSeen)
			})
			if evictCount > len(snapshot) {
				evictCount = len(snapshot)
			}
			for i := 0; i < evictCount; i++ {
				delete(s.entries, snapshot[i].key)
			}
		}
		s.lastSweep = now
	}

	e, ok := s.entries[key]
	if !ok {
		e = &limiterEntry{
			limiter:  rate.NewLimiter(s.limit, s.burst),
			lastSeen: now,
		}
		s.entries[key] = e
	} else {
		e.lastSeen = now
	}
	return e.limiter.Allow()
}

// Middleware applies this rate limiter using keyFn to derive the bucket key.
func (s *RateLimiterStore) Middleware(keyFn func(c echo.Context) string) echo.MiddlewareFunc {
	return func(next echo.HandlerFunc) echo.HandlerFunc {
		return func(c echo.Context) error {
			key := ""
			if keyFn != nil {
				key = strings.TrimSpace(keyFn(c))
			}
			if key == "" {
				key = c.RealIP()
			}
			if !s.Allow(key) {
				c.Response().Header().Set("Retry-After", s.retryAfter)
				return handler.WriteProblem(
					c,
					http.StatusTooManyRequests,
					"Too Many Requests",
					"rate limit exceeded, please retry shortly",
				)
			}
			return next(c)
		}
	}
}

// UserOrIPKey returns the authenticated user's subject (preventing shared-NAT
// office Wi-Fi lockouts) and falls back to the trusted client IP.
func UserOrIPKey(c echo.Context) string {
	claims := handler.GetClaims(c)
	if sub := strings.TrimSpace(claims.Subject); sub != "" {
		return "sub:" + sub
	}
	return "ip:" + c.RealIP()
}

// UserAndRouteKey scopes heavy endpoint limits per (authenticated user + route)
// so legitimately navigating across /offline-bundle, /readings/sync, and /reports
// does not cross-throttle while still blocking rapid spam on any single heavy route.
func UserAndRouteKey(c echo.Context) string {
	return UserOrIPKey(c) + "|route:" + c.Path()
}

// ClientIPKey keys requests by the trusted client IP extracted from Caddy proxy headers.
func ClientIPKey(c echo.Context) string {
	return "ip:" + c.RealIP()
}
