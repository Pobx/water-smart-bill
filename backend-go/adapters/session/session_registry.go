package session

import (
	"context"
	"encoding/json"
	"strings"
	"sync"
	"time"

	"github.com/pobx/water-smart-bill/backend-go/application/ports"
	"github.com/redis/go-redis/v9"
)

// Options configures Redis connectivity for the single-device session registry.
type Options struct {
	Addr     string
	Username string
	Password string
}

type memEntry struct {
	session   ports.ActiveSession
	expiresAt time.Time
}

// Store implements ports.SessionRegistryInterface backed by Redis (via go-redis/v9
// with connection pooling and ACL auth) with an automatic thread-safe in-memory
// cache/fallback when Redis is unconfigured or temporarily unreachable.
type Store struct {
	client *redis.Client
	mu     sync.RWMutex
	mem    map[string]memEntry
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
		mem:    make(map[string]memEntry),
	}
}

func (s *Store) Close() error {
	if s.client != nil {
		return s.client.Close()
	}
	return nil
}

func (s *Store) RegisterSession(ctx context.Context, userSub, deviceID, jti string, ttl time.Duration) (*ports.ActiveSession, error) {
	sub := strings.TrimSpace(userSub)
	dev := strings.TrimSpace(deviceID)
	if sub == "" || dev == "" {
		return nil, nil
	}
	if ttl <= 0 {
		ttl = 30 * 24 * time.Hour
	}

	previous := s.getActive(ctx, sub)

	next := ports.ActiveSession{
		UserSub:   sub,
		DeviceID:  dev,
		JTI:       strings.TrimSpace(jti),
		UpdatedAt: time.Now().UTC(),
	}

	s.mu.Lock()
	s.mem[sub] = memEntry{
		session:   next,
		expiresAt: time.Now().Add(ttl),
	}
	s.mu.Unlock()

	if s.client != nil {
		if raw, err := json.Marshal(next); err == nil {
			key := redisKey(sub)
			seconds := int(ttl.Seconds())
			if seconds <= 0 {
				seconds = 3600
			}
			_ = s.client.SetEx(ctx, key, string(raw), time.Duration(seconds)*time.Second).Err()
		}
	}

	return previous, nil
}

func (s *Store) VerifySession(ctx context.Context, userSub, deviceID string) (bool, error) {
	sub := strings.TrimSpace(userSub)
	dev := strings.TrimSpace(deviceID)
	if sub == "" || dev == "" {
		return true, nil
	}

	active := s.getActive(ctx, sub)
	if active == nil {
		// No device has registered yet -> allow (e.g. web client or pre-register).
		return true, nil
	}
	return active.DeviceID == dev, nil
}

func (s *Store) ClearSession(ctx context.Context, userSub, deviceID string) error {
	sub := strings.TrimSpace(userSub)
	dev := strings.TrimSpace(deviceID)
	if sub == "" {
		return nil
	}

	active := s.getActive(ctx, sub)
	if active != nil && dev != "" && active.DeviceID != dev {
		return nil
	}

	s.mu.Lock()
	delete(s.mem, sub)
	s.mu.Unlock()

	if s.client != nil {
		_ = s.client.Del(ctx, redisKey(sub)).Err()
	}
	return nil
}

func (s *Store) getActive(ctx context.Context, sub string) *ports.ActiveSession {
	if s.client != nil {
		if val, err := s.client.Get(ctx, redisKey(sub)).Result(); err == nil && val != "" {
			var parsed ports.ActiveSession
			if err := json.Unmarshal([]byte(val), &parsed); err == nil && parsed.DeviceID != "" {
				return &parsed
			}
		}
	}

	s.mu.RLock()
	entry, exists := s.mem[sub]
	s.mu.RUnlock()
	if !exists {
		return nil
	}
	if time.Now().After(entry.expiresAt) {
		s.mu.Lock()
		delete(s.mem, sub)
		s.mu.Unlock()
		return nil
	}
	copyVal := entry.session
	return &copyVal
}

func redisKey(sub string) string {
	return "active_session:user:" + sub
}
