package session_test

import (
	"context"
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
