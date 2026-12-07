package main

import (
	"context"
	"errors"
	"testing"

	"github.com/pobx/water-smart-bill/backend-go/application/ports"
)

type stubPingRepo struct {
	ports.WaterBillRepositoryInterface
	pingErr error
}

func (s *stubPingRepo) Ping(_ context.Context) error {
	return s.pingErr
}

func TestIsProductionEnv(t *testing.T) {
	for _, env := range []string{"production", "PRODUCTION", "prod", "PROD", "  Prod  "} {
		if !isProductionEnv(env) {
			t.Fatalf("expected %q to be treated as production", env)
		}
	}
	for _, env := range []string{"", "demo", "dev", "staging", "local"} {
		if isProductionEnv(env) {
			t.Fatalf("expected %q NOT to be treated as production", env)
		}
	}
}

func TestOpenRepository_FailsFastWhenDatabaseURLSetAndConnectFails(t *testing.T) {
	_, _, err := openRepository(context.Background(), "postgres://user:pass@localhost:5432/wsb", "db/migrations", func(context.Context, string, string) (ports.WaterBillRepositoryInterface, func(), error) {
		return nil, nil, errors.New("connection refused")
	})
	if err == nil {
		t.Fatalf("expected error when DATABASE_URL is set and PostgreSQL connection fails (must not fall back to memory store)")
	}

	repo, cleanup, err := openRepository(context.Background(), "", "db/migrations", nil)
	if err != nil || repo == nil {
		t.Fatalf("expected memory store when DATABASE_URL is empty, got repo=%v err=%v", repo, err)
	}
	if cleanup != nil {
		cleanup()
	}
}

func TestBuildReadinessCheck_ChecksStoreAndRedisPing(t *testing.T) {
	failingDB := &stubPingRepo{pingErr: errors.New("pg down")}
	checkDB := buildReadinessCheck(failingDB, nil)
	if err := checkDB(context.Background()); err == nil {
		t.Fatalf("expected readiness check to fail when DB Ping fails")
	}

	healthyDB := &stubPingRepo{pingErr: nil}
	failingRedis := &stubPingRepo{pingErr: errors.New("redis down")}
	checkRedis := buildReadinessCheck(healthyDB, failingRedis)
	if err := checkRedis(context.Background()); err == nil {
		t.Fatalf("expected readiness check to fail when Redis Ping fails")
	}

	healthyRedis := &stubPingRepo{pingErr: nil}
	checkOK := buildReadinessCheck(healthyDB, healthyRedis)
	if err := checkOK(context.Background()); err != nil {
		t.Fatalf("expected readiness check to succeed when DB and Redis are healthy, got %v", err)
	}
}
