package session

import (
	"context"
	"encoding/json"
	"errors"
	"strings"
	"sync"
	"time"

	"github.com/pobx/water-smart-bill/backend-go/application/ports"
	"github.com/redis/go-redis/v9"
)

const maxMemEntries = 10000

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

func (s *Store) Ping(ctx context.Context) error {
	if s.client != nil {
		return s.client.Ping(ctx).Err()
	}
	return nil
}

func (s *Store) RegisterSession(ctx context.Context, userSub, deviceID, jti string, ttl time.Duration) (*ports.ActiveSession, error) {
	sub := strings.TrimSpace(userSub)
	dev := strings.TrimSpace(deviceID)
	if sub == "" || dev == "" {
		return nil, errors.New("userSub and deviceID are required")
	}
	if ttl <= 0 {
		ttl = 30 * 24 * time.Hour
	}

	next := ports.ActiveSession{
		UserSub:   sub,
		DeviceID:  dev,
		JTI:       strings.TrimSpace(jti),
		UpdatedAt: time.Now().UTC(),
	}

	if s.client != nil {
		raw, err := json.Marshal(next)
		if err != nil {
			return nil, err
		}
		seconds := int(ttl.Seconds())
		if seconds <= 0 {
			seconds = 3600
		}
		prevRaw, err := s.client.SetArgs(ctx, redisKey(sub), string(raw), redis.SetArgs{
			Get: true,
			TTL: time.Duration(seconds) * time.Second,
		}).Result()
		if err != nil && !errors.Is(err, redis.Nil) {
			// Fallback for Redis ACLs that grant +get +setex without +set (SET ... GET EX).
			if strings.Contains(strings.ToUpper(err.Error()), "NOPERM") {
				prevRaw, _ = s.client.Get(ctx, redisKey(sub)).Result()
				if setErr := s.client.SetEx(ctx, redisKey(sub), string(raw), time.Duration(seconds)*time.Second).Err(); setErr != nil {
					return nil, setErr
				}
			} else {
				return nil, err
			}
		}
		if prevRaw != "" {
			var prev ports.ActiveSession
			if unmarshalErr := json.Unmarshal([]byte(prevRaw), &prev); unmarshalErr == nil && prev.DeviceID != "" {
				return &prev, nil
			}
		}
		return nil, nil
	}

	now := time.Now()
	s.mu.Lock()
	defer s.mu.Unlock()

	var previous *ports.ActiveSession
	if entry, exists := s.mem[sub]; exists && !now.After(entry.expiresAt) {
		copyVal := entry.session
		previous = &copyVal
	}

	if len(s.mem) >= maxMemEntries {
		for k, v := range s.mem {
			if now.After(v.expiresAt) {
				delete(s.mem, k)
			}
		}
		if len(s.mem) >= maxMemEntries {
			evictTarget := maxMemEntries / 10
			if evictTarget < 1 {
				evictTarget = 1
			}
			for k := range s.mem {
				delete(s.mem, k)
				evictTarget--
				if evictTarget <= 0 {
					break
				}
			}
		}
	}

	s.mem[sub] = memEntry{
		session:   next,
		expiresAt: now.Add(ttl),
	}
	return previous, nil
}

func (s *Store) VerifySession(ctx context.Context, userSub, deviceID string) (bool, error) {
	sub := strings.TrimSpace(userSub)
	dev := strings.TrimSpace(deviceID)
	if sub == "" {
		return false, errors.New("userSub is required")
	}

	active, err := s.getActive(ctx, sub)
	if err != nil {
		return false, err
	}
	if active == nil {
		// No device has registered yet -> allow (e.g. web client or pre-register).
		return true, nil
	}
	if dev == "" {
		// Active device session exists, but caller omitted X-Device-Id -> reject.
		return false, nil
	}
	return active.DeviceID == dev, nil
}

func (s *Store) ClearSession(ctx context.Context, userSub, deviceID string) error {
	sub := strings.TrimSpace(userSub)
	dev := strings.TrimSpace(deviceID)
	if sub == "" {
		return nil
	}

	if s.client != nil {
		active, err := s.getActive(ctx, sub)
		if err != nil {
			return err
		}
		if active != nil && dev != "" && active.DeviceID != dev {
			return nil
		}
		return s.client.Del(ctx, redisKey(sub)).Err()
	}

	s.mu.Lock()
	defer s.mu.Unlock()
	if entry, exists := s.mem[sub]; exists && !time.Now().After(entry.expiresAt) {
		if dev != "" && entry.session.DeviceID != dev {
			return nil
		}
	}
	delete(s.mem, sub)
	return nil
}

func (s *Store) getActive(ctx context.Context, sub string) (*ports.ActiveSession, error) {
	if s.client != nil {
		val, err := s.client.Get(ctx, redisKey(sub)).Result()
		if errors.Is(err, redis.Nil) {
			return nil, nil
		}
		if err != nil {
			return nil, err
		}
		if val == "" {
			return nil, nil
		}
		var parsed ports.ActiveSession
		if err := json.Unmarshal([]byte(val), &parsed); err != nil || parsed.DeviceID == "" {
			return nil, nil
		}
		return &parsed, nil
	}

	s.mu.RLock()
	entry, exists := s.mem[sub]
	s.mu.RUnlock()
	if !exists {
		return nil, nil
	}
	if time.Now().After(entry.expiresAt) {
		s.mu.Lock()
		if cur, still := s.mem[sub]; still && time.Now().After(cur.expiresAt) {
			delete(s.mem, sub)
		}
		s.mu.Unlock()
		return nil, nil
	}
	copyVal := entry.session
	return &copyVal, nil
}

func redisKey(sub string) string {
	return "active_session:user:" + sub
}
