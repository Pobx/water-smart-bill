package blacklist_test

import (
	"context"
	"net"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/pobx/water-smart-bill/backend-go/adapters/blacklist"
)

func TestMemoryAndRedisTokenBlacklist(t *testing.T) {
	ctx := context.Background()
	store := blacklist.NewStore("") // In-memory fallback when no redis addr or in unit test

	revoked, err := store.IsRevoked(ctx, "jti-12345")
	if err != nil || revoked {
		t.Fatalf("expected token not revoked initially, got revoked=%v err=%v", revoked, err)
	}

	err = store.RevokeToken(ctx, "jti-12345", time.Now().Add(15*time.Minute))
	if err != nil {
		t.Fatalf("unexpected error revoking token: %v", err)
	}

	revoked, err = store.IsRevoked(ctx, "jti-12345")
	if err != nil || !revoked {
		t.Fatalf("expected token to be revoked after logout, got revoked=%v err=%v", revoked, err)
	}
}

func TestRedisProtocolBlacklistStore(t *testing.T) {
	// Spin up a lightweight mock Redis RESP server on localhost
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen: %v", err)
	}
	defer ln.Close()

	var mu sync.Mutex
	keys := map[string]string{}
	authSeen := false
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
					req := string(buf[:n])
					upper := strings.ToUpper(req)
					mu.Lock()
					switch {
					case strings.Contains(upper, "HELLO"):
						_, _ = c.Write([]byte("-ERR unknown command 'HELLO'\r\n"))
					case strings.Contains(upper, "AUTH") && strings.Contains(req, "backend") && strings.Contains(req, "s3cr3t"):
						authSeen = true
						_, _ = c.Write([]byte("+OK\r\n"))
					case strings.Contains(upper, "SETEX"):
						keys["revoked"] = "1"
						_, _ = c.Write([]byte("+OK\r\n"))
					case strings.Contains(upper, "EXISTS"):
						if keys["revoked"] == "1" {
							_, _ = c.Write([]byte(":1\r\n"))
						} else {
							_, _ = c.Write([]byte(":0\r\n"))
						}
					default:
						_, _ = c.Write([]byte("+OK\r\n"))
					}
					mu.Unlock()
				}
			}(conn)
		}
	}()

	ctx := context.Background()
	store := blacklist.NewStoreWithOptions(blacklist.Options{
		Addr:     ln.Addr().String(),
		Username: "backend",
		Password: "s3cr3t",
	})
	defer store.Close()

	revoked, err := store.IsRevoked(ctx, "jti-redis-1")
	if err != nil || revoked {
		t.Fatalf("expected false before revoke, got %v, err=%v", revoked, err)
	}

	if err := store.RevokeToken(ctx, "jti-redis-1", time.Now().Add(10*time.Minute)); err != nil {
		t.Fatalf("revoke on redis: %v", err)
	}

	revoked, err = store.IsRevoked(ctx, "jti-redis-1")
	if err != nil || !revoked {
		t.Fatalf("expected true after revoke on redis, got %v, err=%v", revoked, err)
	}

	mu.Lock()
	sawAuth := authSeen
	mu.Unlock()
	if !sawAuth {
		t.Fatalf("expected go-redis client to authenticate with ACL user/password")
	}
}

func TestBlacklist_IsRevokedFailsClosedOnRedisError(t *testing.T) {
	// Point to a closed port so Redis returns a connection error
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen: %v", err)
	}
	closedAddr := ln.Addr().String()
	_ = ln.Close()

	store := blacklist.NewStore(closedAddr)
	defer store.Close()

	ctx, cancel := context.WithTimeout(context.Background(), 500*time.Millisecond)
	defer cancel()

	_, err = store.IsRevoked(ctx, "jti-unreachable")
	if err == nil {
		t.Fatalf("expected IsRevoked to return non-nil error when Redis is unreachable (fail closed)")
	}
}
