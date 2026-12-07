package sqldb

import (
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
)

func TestBuildPoolConfig_DefaultsAndEnvOverrides(t *testing.T) {
	t.Setenv("DB_MAX_CONNS", "")
	t.Setenv("DB_SIMPLE_PROTOCOL", "")

	cfg, err := buildPoolConfig("postgres://user:pass@localhost:5432/wsbill")
	if err != nil {
		t.Fatalf("buildPoolConfig error: %v", err)
	}
	if cfg.MaxConns != 8 {
		t.Fatalf("expected default MaxConns=8, got %d", cfg.MaxConns)
	}
	if cfg.MinConns != 1 {
		t.Fatalf("expected MinConns=1, got %d", cfg.MinConns)
	}
	if cfg.MaxConnLifetime != 30*time.Minute {
		t.Fatalf("expected MaxConnLifetime=30m, got %v", cfg.MaxConnLifetime)
	}
	if cfg.MaxConnIdleTime != 5*time.Minute {
		t.Fatalf("expected MaxConnIdleTime=5m, got %v", cfg.MaxConnIdleTime)
	}

	t.Setenv("DB_MAX_CONNS", "12")
	t.Setenv("DB_SIMPLE_PROTOCOL", "true")
	cfg2, err := buildPoolConfig("postgres://user:pass@localhost:5432/wsbill")
	if err != nil {
		t.Fatalf("buildPoolConfig override error: %v", err)
	}
	if cfg2.MaxConns != 12 {
		t.Fatalf("expected overridden MaxConns=12, got %d", cfg2.MaxConns)
	}
	if cfg2.ConnConfig.DefaultQueryExecMode != pgx.QueryExecModeSimpleProtocol {
		t.Fatalf("expected QueryExecModeSimpleProtocol when DB_SIMPLE_PROTOCOL=true")
	}
}
