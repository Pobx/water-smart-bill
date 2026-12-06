package blacklist

import (
	"context"
	"strings"
	"sync"
	"time"

	"github.com/redis/go-redis/v9"
)

// Options configures Redis connectivity for the token blacklist store.
type Options struct {
	Addr     string
	Username string
	Password string
}

// Store implements domain.TokenBlacklist backed by Redis (via go-redis/v9 with
// connection pooling and ACL auth) with an automatic thread-safe in-memory
// cache/fallback when Redis is unconfigured or temporarily unreachable.
type Store struct {
	client *redis.Client
	mu     sync.RWMutex
	mem    map[string]time.Time
}

func NewStore(redisAddr string) *Store {
	return NewStoreWithOptions(Options{Addr: redisAddr})
}

func NewStoreWithOptions(opts Options) *Store {
	addr := strings.TrimSpace(opts.Addr)
	var client *redis.Client
	if addr != "" {
		client = redis.NewClient(&redis.Options{
			Addr:            addr,
			Username:        strings.TrimSpace(opts.Username),
			Password:        opts.Password,
			Protocol:        2,
			DisableIdentity: true,
			DialTimeout:     1500 * time.Millisecond,
			ReadTimeout:     1500 * time.Millisecond,
			WriteTimeout:    1500 * time.Millisecond,
			PoolSize:        10,
			MinIdleConns:    1,
		})
	}
	return &Store{
		client: client,
		mem:    make(map[string]time.Time),
	}
}

func (s *Store) Close() error {
	if s.client != nil {
		return s.client.Close()
	}
	return nil
}

func (s *Store) RevokeToken(ctx context.Context, jti string, expiresAt time.Time) error {
	trimmed := strings.TrimSpace(jti)
	if trimmed == "" {
		return nil
	}
	ttl := time.Until(expiresAt)
	if ttl <= 0 {
		ttl = 15 * time.Minute
	}
	seconds := int(ttl.Seconds())
	if seconds <= 0 {
		seconds = 60
	}
	effectiveTTL := time.Duration(seconds) * time.Second

	s.mu.Lock()
	s.mem[trimmed] = time.Now().Add(effectiveTTL)
	s.mu.Unlock()

	if s.client != nil {
		key := "blacklist:jwt:" + trimmed
		_ = s.client.SetEx(ctx, key, "1", effectiveTTL).Err()
	}
	return nil
}

func (s *Store) IsRevoked(ctx context.Context, jti string) (bool, error) {
	trimmed := strings.TrimSpace(jti)
	if trimmed == "" {
		return false, nil
	}

	if s.client != nil {
		key := "blacklist:jwt:" + trimmed
		if count, err := s.client.Exists(ctx, key).Result(); err == nil && count > 0 {
			return true, nil
		}
	}

	s.mu.RLock()
	exp, exists := s.mem[trimmed]
	s.mu.RUnlock()
	if !exists {
		return false, nil
	}
	if time.Now().After(exp) {
		s.mu.Lock()
		delete(s.mem, trimmed)
		s.mu.Unlock()
		return false, nil
	}
	return true, nil
}
