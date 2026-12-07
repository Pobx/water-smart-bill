package cache

import (
	"context"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

func TestOrgCache_SingleflightCoalescesConcurrentMisses(t *testing.T) {
	c := NewOrgCache(64)
	var calls atomic.Int32

	const workers = 20
	var wg sync.WaitGroup
	wg.Add(workers)
	results := make([]string, workers)

	for i := 0; i < workers; i++ {
		go func(idx int) {
			defer wg.Done()
			val, err := GetOrLoad(c, context.Background(), "org:1:rate_config", 5*time.Minute, func(ctx context.Context) (string, error) {
				calls.Add(1)
				time.Sleep(25 * time.Millisecond)
				return "rate-v1", nil
			})
			if err != nil {
				t.Errorf("unexpected error: %v", err)
				return
			}
			results[idx] = val
		}(i)
	}
	wg.Wait()

	if got := calls.Load(); got != 1 {
		t.Fatalf("expected singleflight to invoke loader exactly 1 time, got %d", got)
	}
	for i, r := range results {
		if r != "rate-v1" {
			t.Fatalf("worker[%d] expected rate-v1, got %q", i, r)
		}
	}
}

func TestOrgCache_InvalidateAndExpiration(t *testing.T) {
	c := NewOrgCache(64)
	var calls atomic.Int32

	loader := func(ctx context.Context) (int, error) {
		return int(calls.Add(1)), nil
	}

	v1, _ := GetOrLoad(c, context.Background(), "org:1:offline_bundle", 50*time.Millisecond, loader)
	v2, _ := GetOrLoad(c, context.Background(), "org:1:offline_bundle", 50*time.Millisecond, loader)
	if v1 != 1 || v2 != 1 {
		t.Fatalf("expected cached value 1, got v1=%d v2=%d", v1, v2)
	}

	c.InvalidateKey("org:1:offline_bundle")
	v3, _ := GetOrLoad(c, context.Background(), "org:1:offline_bundle", 50*time.Millisecond, loader)
	if v3 != 2 {
		t.Fatalf("expected reload after InvalidateKey -> 2, got %d", v3)
	}

	time.Sleep(60 * time.Millisecond)
	v4, _ := GetOrLoad(c, context.Background(), "org:1:offline_bundle", 50*time.Millisecond, loader)
	if v4 != 3 {
		t.Fatalf("expected reload after TTL expiration -> 3, got %d", v4)
	}
}
