package session

import (
	"bufio"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/pobx/water-smart-bill/backend-go/application/ports"
)

type memEntry struct {
	session   ports.ActiveSession
	expiresAt time.Time
}

// Store implements ports.SessionRegistryInterface backed by Redis (native RESP TCP)
// with an automatic thread-safe in-memory cache/fallback.
type Store struct {
	redisAddr string
	mu        sync.RWMutex
	mem       map[string]memEntry
}

func NewStore(redisAddr string) *Store {
	return &Store{
		redisAddr: strings.TrimSpace(redisAddr),
		mem:       make(map[string]memEntry),
	}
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

	if s.redisAddr != "" {
		if raw, err := json.Marshal(next); err == nil {
			key := redisKey(sub)
			seconds := int(ttl.Seconds())
			if seconds <= 0 {
				seconds = 3600
			}
			secStr := strconv.Itoa(seconds)
			cmd := fmt.Sprintf("*4\r\n$5\r\nSETEX\r\n$%d\r\n%s\r\n$%d\r\n%s\r\n$%d\r\n%s\r\n",
				len(key), key, len(secStr), secStr, len(raw), string(raw))
			_, _ = s.sendRedisCmd(ctx, cmd)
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

	if s.redisAddr != "" {
		key := redisKey(sub)
		cmd := fmt.Sprintf("*2\r\n$3\r\nDEL\r\n$%d\r\n%s\r\n", len(key), key)
		_, _ = s.sendRedisCmd(ctx, cmd)
	}
	return nil
}

func (s *Store) getActive(ctx context.Context, sub string) *ports.ActiveSession {
	if s.redisAddr != "" {
		key := redisKey(sub)
		cmd := fmt.Sprintf("*2\r\n$3\r\nGET\r\n$%d\r\n%s\r\n", len(key), key)
		if val, ok := s.getRedisBulkString(ctx, cmd); ok && val != "" {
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

func (s *Store) sendRedisCmd(ctx context.Context, rawCmd string) (string, error) {
	d := net.Dialer{Timeout: 1500 * time.Millisecond}
	conn, err := d.DialContext(ctx, "tcp", s.redisAddr)
	if err != nil {
		return "", err
	}
	defer conn.Close()
	_ = conn.SetDeadline(time.Now().Add(1500 * time.Millisecond))
	if _, err := conn.Write([]byte(rawCmd)); err != nil {
		return "", err
	}
	reader := bufio.NewReader(conn)
	line, err := reader.ReadString('\n')
	if err != nil {
		return "", err
	}
	return strings.TrimSpace(line), nil
}

func (s *Store) getRedisBulkString(ctx context.Context, rawCmd string) (string, bool) {
	d := net.Dialer{Timeout: 1500 * time.Millisecond}
	conn, err := d.DialContext(ctx, "tcp", s.redisAddr)
	if err != nil {
		return "", false
	}
	defer conn.Close()
	_ = conn.SetDeadline(time.Now().Add(1500 * time.Millisecond))
	if _, err := conn.Write([]byte(rawCmd)); err != nil {
		return "", false
	}
	reader := bufio.NewReader(conn)
	header, err := reader.ReadString('\n')
	if err != nil {
		return "", false
	}
	header = strings.TrimSpace(header)
	if !strings.HasPrefix(header, "$") {
		return "", false
	}
	length, err := strconv.Atoi(header[1:])
	if err != nil || length < 0 {
		return "", false
	}
	buf := make([]byte, length+2)
	if _, err := io.ReadFull(reader, buf); err != nil {
		return "", false
	}
	return string(buf[:length]), true
}
