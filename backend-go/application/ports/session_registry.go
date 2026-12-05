package ports

import (
	"context"
	"time"
)

// ActiveSession represents the single active mobile/client device session for a user.
type ActiveSession struct {
	UserSub   string    `json:"user_sub"`
	DeviceID  string    `json:"device_id"`
	JTI       string    `json:"jti"`
	UpdatedAt time.Time `json:"updated_at"`
}

// SessionRegistryInterface enforces single-device login per user subject.
type SessionRegistryInterface interface {
	// RegisterSession records deviceID as the sole active session for userSub
	// and returns any previous active session (so callers can revoke its JTI).
	RegisterSession(ctx context.Context, userSub, deviceID, jti string, ttl time.Duration) (*ActiveSession, error)
	// VerifySession returns true if no session is registered yet or deviceID matches the active session.
	VerifySession(ctx context.Context, userSub, deviceID string) (bool, error)
	// ClearSession removes the active session if it belongs to deviceID.
	ClearSession(ctx context.Context, userSub, deviceID string) error
}
