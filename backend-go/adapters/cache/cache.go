package cache

import (
	"context"
	"fmt"
	"strings"
	"sync"
	"time"

	"golang.org/x/sync/singleflight"
)

const defaultSingleflightTimeout = 5 * time.Second

type entry struct {
	val       any
	expiresAt time.Time
}

// OrgCache is a bounded, thread-safe in-process TTL cache paired with
// singleflight.Group to prevent cache stampedes (thundering herds) on
// read-heavy organization config and offline-bundle endpoints without
// sharing memory with Redis JWT blacklist / active_session stores.
type OrgCache struct {
	mu         sync.RWMutex
	items      map[string]entry
	maxEntries int
	sf         singleflight.Group
}

func NewOrgCache(maxEntries int) *OrgCache {
	if maxEntries <= 0 {
		maxEntries = 1024
	}
	return &OrgCache{
		items:      make(map[string]entry, 64),
		maxEntries: maxEntries,
	}
}

// GetOrLoad returns a cached value for key if fresh; otherwise coalesces
// concurrent misses via singleflight so loader executes only once.
func GetOrLoad[T any](
	c *OrgCache,
	ctx context.Context,
	key string,
	ttl time.Duration,
	loader func(ctx context.Context) (T, error),
) (T, error) {
	if c == nil || key == "" || ttl <= 0 {
		return loader(ctx)
	}

	if v, ok := c.get(key); ok {
		if typed, castOK := v.(T); castOK {
			return typed, nil
		}
		var zero T
		return zero, fmt.Errorf("cache type mismatch for key %q: got %T, want %T", key, v, zero)
	}

	ch := c.sf.DoChan(key, func() (any, error) {
		// Re-check cache after winning singleflight in case another call just populated it.
		if v, ok := c.get(key); ok {
			return v, nil
		}
		loadCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), defaultSingleflightTimeout)
		defer cancel()
		loaded, loadErr := loader(loadCtx)
		if loadErr != nil {
			return nil, loadErr
		}
		c.set(key, loaded, ttl)
		return loaded, nil
	})

	select {
	case <-ctx.Done():
		var zero T
		return zero, ctx.Err()
	case res := <-ch:
		if res.Err != nil {
			var zero T
			return zero, res.Err
		}
		typed, ok := res.Val.(T)
		if !ok {
			var zero T
			return zero, fmt.Errorf("cache type mismatch for key %q: got %T, want %T", key, res.Val, zero)
		}
		return typed, nil
	}
}

func (c *OrgCache) get(key string) (any, bool) {
	c.mu.RLock()
	e, ok := c.items[key]
	c.mu.RUnlock()
	if !ok {
		return nil, false
	}
	if time.Now().After(e.expiresAt) {
		c.mu.Lock()
		if cur, still := c.items[key]; still && time.Now().After(cur.expiresAt) {
			delete(c.items, key)
		}
		c.mu.Unlock()
		return nil, false
	}
	return e.val, true
}

func (c *OrgCache) set(key string, val any, ttl time.Duration) {
	now := time.Now()
	c.mu.Lock()
	defer c.mu.Unlock()
	if len(c.items) >= c.maxEntries {
		// Evict expired entries first; if still full, drop one arbitrary entry to stay bounded.
		for k, v := range c.items {
			if now.After(v.expiresAt) {
				delete(c.items, k)
			}
		}
		if len(c.items) >= c.maxEntries {
			for k := range c.items {
				delete(c.items, k)
				break
			}
		}
	}
	c.items[key] = entry{
		val:       val,
		expiresAt: now.Add(ttl),
	}
}

// InvalidateKey deletes one or more exact cache keys.
func (c *OrgCache) InvalidateKey(keys ...string) {
	if c == nil || len(keys) == 0 {
		return
	}
	c.mu.Lock()
	for _, k := range keys {
		delete(c.items, k)
	}
	c.mu.Unlock()
}

// InvalidatePrefix deletes all keys matching prefix (e.g. "org:1:").
func (c *OrgCache) InvalidatePrefix(prefix string) {
	if c == nil || prefix == "" {
		return
	}
	c.mu.Lock()
	for k := range c.items {
		if strings.HasPrefix(k, prefix) {
			delete(c.items, k)
		}
	}
	c.mu.Unlock()
}
