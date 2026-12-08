package session_test

import (
	"context"
	"net"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/pobx/water-smart-bill/backend-go/adapters/session"
)

func TestSessionRegistrySingleDeviceEnforcement(t *testing.T) {
	store := session.NewStore("")
	ctx := context.Background()

	// Device 1 registers
	prev, err := store.RegisterSession(ctx, "user-1", "device-A", "jti-A", time.Hour)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if prev != nil {
		t.Fatalf("expected nil previous session on first register, got %+v", prev)
	}

	ok, err := store.VerifySession(ctx, "user-1", "device-A")
	if err != nil || !ok {
		t.Fatalf("expected device-A to be active, got ok=%v err=%v", ok, err)
	}

	// Device 2 registers -> returns Device 1 as previous and invalidates Device 1
	prev2, err := store.RegisterSession(ctx, "user-1", "device-B", "jti-B", time.Hour)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if prev2 == nil || prev2.DeviceID != "device-A" || prev2.JTI != "jti-A" {
		t.Fatalf("expected previous session device-A/jti-A, got %+v", prev2)
	}

	okA, _ := store.VerifySession(ctx, "user-1", "device-A")
	if okA {
		t.Fatalf("expected device-A to be revoked after device-B logged in")
	}
	okB, _ := store.VerifySession(ctx, "user-1", "device-B")
	if !okB {
		t.Fatalf("expected device-B to be active")
	}

	// ClearSession for device-A must not clear device-B
	_ = store.ClearSession(ctx, "user-1", "device-A")
	okBStill, _ := store.VerifySession(ctx, "user-1", "device-B")
	if !okBStill {
		t.Fatalf("clearing revoked device-A must not remove active device-B")
	}
}

func TestSessionRegistry_RejectsEmptyDeviceIDWhenSessionActive(t *testing.T) {
	store := session.NewStore("")
	ctx := context.Background()

	// No session yet -> empty device ID allowed (web-only user)
	ok, err := store.VerifySession(ctx, "user-web", "")
	if err != nil || !ok {
		t.Fatalf("expected web user without active session to be allowed, got ok=%v err=%v", ok, err)
	}

	// Register a mobile device session
	_, err = store.RegisterSession(ctx, "user-mobile", "device-1", "jti-1", time.Hour)
	if err != nil {
		t.Fatalf("register: %v", err)
	}

	// Omitting device ID when active session exists MUST be rejected
	ok, err = store.VerifySession(ctx, "user-mobile", "")
	if err != nil || ok {
		t.Fatalf("expected empty deviceID to be rejected when active session exists, got ok=%v err=%v", ok, err)
	}
}

func TestSessionRegistry_ConcurrentRegisterReturnsPreviousAtomically(t *testing.T) {
	store := session.NewStore("")
	ctx := context.Background()

	const n = 20
	var wg sync.WaitGroup
	wg.Add(n)
	var mu sync.Mutex
	prevCount := 0

	for i := 0; i < n; i++ {
		go func(idx int) {
			defer wg.Done()
			dev := "dev-" + string(rune('A'+idx))
			prev, err := store.RegisterSession(ctx, "user-race", dev, "jti-"+dev, time.Hour)
			if err != nil {
				t.Errorf("register error: %v", err)
				return
			}
			if prev != nil {
				mu.Lock()
				prevCount++
				mu.Unlock()
			}
		}(i)
	}
	wg.Wait()

	// Exactly n-1 concurrent registrations must observe a previous session (only the very first gets nil)
	if prevCount != n-1 {
		t.Fatalf("expected exactly %d previous sessions returned across %d concurrent logins, got %d", n-1, n, prevCount)
	}
}

func TestSessionRegistry_RedisNilDoesNotFallbackToStaleMemoryAndErrorFailsClosed(t *testing.T) {
	// Mock Redis that always returns nil ($-1\r\n) on GET and +OK on SET
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen: %v", err)
	}
	defer ln.Close()

	go func() {
		for {
			conn, err := ln.Accept()
			if err != nil {
				return
			}
			go func(c net.Conn) {
				defer c.Close()
				buf := make([]byte, 4096)
				for {
					n, err := c.Read(buf)
					if err != nil {
						return
					}
					upper := strings.ToUpper(string(buf[:n]))
					switch {
					case strings.Contains(upper, "HELLO"):
						_, _ = c.Write([]byte("-ERR unknown command 'HELLO'\r\n"))
					case strings.Contains(upper, "GET") && !strings.Contains(upper, "SET"):
						_, _ = c.Write([]byte("$-1\r\n"))
					case strings.Contains(upper, "SET"):
						_, _ = c.Write([]byte("$-1\r\n"))
					default:
						_, _ = c.Write([]byte("+OK\r\n"))
					}
				}
			}(conn)
		}
	}()

	ctx := context.Background()
	store := session.NewStore(ln.Addr().String())
	defer store.Close()

	// Register session via Redis
	_, err = store.RegisterSession(ctx, "user-redis", "dev-1", "jti-1", time.Hour)
	if err != nil {
		t.Fatalf("register via redis: %v", err)
	}
	// Since Redis GET returns redis.Nil (simulating ClearSession on another instance),
	// VerifySession must NOT fall back to stale in-memory dev-1 and reject dev-2.
	ok, err := store.VerifySession(ctx, "user-redis", "dev-2")
	if err != nil || !ok {
		t.Fatalf("expected redis.Nil to mean no active session (not stale mem fallback), got ok=%v err=%v", ok, err)
	}

	// Unreachable Redis must return non-nil error (fail closed)
	closedLn, _ := net.Listen("tcp", "127.0.0.1:0")
	closedAddr := closedLn.Addr().String()
	_ = closedLn.Close()
	brokenStore := session.NewStore(closedAddr)
	defer brokenStore.Close()
	cctx, cancel := context.WithTimeout(ctx, 500*time.Millisecond)
	defer cancel()
	if _, err := brokenStore.VerifySession(cctx, "user-x", "dev-x"); err == nil {
		t.Fatalf("expected VerifySession to return error when Redis is unreachable")
	}
}

func TestSessionRegistry_EmptyUserSubFailsClosedAndWebUserAllowed(t *testing.T) {
	ctx := context.Background()
	store := session.NewStore("")
	defer store.Close()

	if _, err := store.RegisterSession(ctx, "", "dev-1", "jti-1", time.Hour); err == nil {
		t.Fatalf("expected RegisterSession to fail closed on empty userSub")
	}
	if _, err := store.RegisterSession(ctx, "sub-1", "", "jti-1", time.Hour); err == nil {
		t.Fatalf("expected RegisterSession to fail closed on empty deviceID")
	}
	if ok, err := store.VerifySession(ctx, "", "dev-1"); err == nil || ok {
		t.Fatalf("expected VerifySession to fail closed on empty userSub, got ok=%v err=%v", ok, err)
	}

	// Web-only user (no registered mobile device in Redis) must be allowed without X-Device-Id
	ok, err := store.VerifySession(ctx, "web-user-sub-1", "")
	if err != nil || !ok {
		t.Fatalf("expected web-only user without X-Device-Id to be allowed, got ok=%v err=%v", ok, err)
	}
}
