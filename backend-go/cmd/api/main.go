package main

import (
	"context"
	"errors"
	"log"
	"net/http"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"

	"github.com/pobx/water-smart-bill/backend-go/adapters/blacklist"
	"github.com/pobx/water-smart-bill/backend-go/adapters/keycloak"
	"github.com/pobx/water-smart-bill/backend-go/adapters/memory"
	"github.com/pobx/water-smart-bill/backend-go/adapters/session"
	"github.com/pobx/water-smart-bill/backend-go/adapters/sqldb"
	"github.com/pobx/water-smart-bill/backend-go/adapters/web/rest"
	"github.com/pobx/water-smart-bill/backend-go/application/ports"
	"github.com/pobx/water-smart-bill/backend-go/application/services"
)

var (
	appVersion   = "1.1.1"
	appCommit    = "dev"
	appBuildTime = ""
)

type pinger interface {
	Ping(context.Context) error
}

func getenv(key, fallback string) string {
	if v := strings.TrimSpace(os.Getenv(key)); v != "" {
		return v
	}
	return fallback
}

func isProductionEnv(appEnv string) bool {
	env := strings.TrimSpace(appEnv)
	return strings.EqualFold(env, "production") || strings.EqualFold(env, "prod")
}

func openRepository(
	ctx context.Context,
	dbURL string,
	migrationsDir string,
	pgFactory func(context.Context, string, string) (ports.WaterBillRepositoryInterface, func(), error),
) (ports.WaterBillRepositoryInterface, func(), error) {
	if strings.TrimSpace(dbURL) != "" {
		repo, cleanup, err := pgFactory(ctx, dbURL, migrationsDir)
		if err != nil {
			return nil, nil, err
		}
		log.Printf("INFO: Connected to PostgreSQL and applied migrations")
		return repo, cleanup, nil
	}
	log.Printf("INFO: No DATABASE_URL provided, using seeded in-memory store for demo")
	return memory.NewStore(), nil, nil
}

func buildReadinessCheck(repo any, redisPinger pinger) func(context.Context) error {
	return func(ctx context.Context) error {
		if p, ok := repo.(pinger); ok && p != nil {
			if err := p.Ping(ctx); err != nil {
				return err
			}
		}
		if redisPinger != nil {
			if err := redisPinger.Ping(ctx); err != nil {
				return err
			}
		}
		return nil
	}
}

func main() {
	httpAddr := getenv("HTTP_ADDR", ":8080")
	appEnv := getenv("APP_ENV", "demo")
	dbURL := os.Getenv("DATABASE_URL")
	redisAddr := strings.TrimSpace(os.Getenv("REDIS_ADDR"))
	redisPassword := os.Getenv("REDIS_PASSWORD")
	redisUser := strings.TrimSpace(os.Getenv("REDIS_USER"))
	if redisPassword != "" && redisUser == "" {
		redisUser = "backend"
	}
	migrationsDir := getenv("MIGRATIONS_DIR", "db/migrations")
	uploadDir := getenv("UPLOAD_DIR", "/tmp/water-smart-bill-uploads")
	openAPIPath := getenv("OPENAPI_PATH", "api/openapi.yaml")

	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()

	repo, cleanupRepo, err := openRepository(ctx, dbURL, migrationsDir, func(ctx context.Context, url, migDir string) (ports.WaterBillRepositoryInterface, func(), error) {
		pgStore, err := sqldb.NewStore(ctx, url, migDir)
		if err != nil {
			return nil, nil, err
		}
		return pgStore, pgStore.Close, nil
	})
	if err != nil {
		log.Fatalf("FATAL: PostgreSQL connection failed: %v", err)
	}
	if cleanupRepo != nil {
		defer cleanupRepo()
	}

	verifier := keycloak.NewVerifier(keycloak.Config{
		Issuer:   os.Getenv("KEYCLOAK_ISSUER"),
		JWKSURL:  getenv("KEYCLOAK_JWKS_URL", "http://keycloak:8080/realms/water-smart-bill/protocol/openid-connect/certs"),
		Audience: os.Getenv("KEYCLOAK_AUDIENCE"),
	})

	bl := blacklist.NewStoreWithOptions(blacklist.Options{
		Addr:     redisAddr,
		Username: redisUser,
		Password: redisPassword,
	})
	defer bl.Close()
	sessReg := session.NewStoreWithOptions(session.Options{
		Addr:     redisAddr,
		Username: redisUser,
		Password: redisPassword,
	})
	defer sessReg.Close()
	svc := services.NewWaterBillService(repo)
	specBytes, _ := os.ReadFile(openAPIPath)

	var allowedOrigins []string
	if rawOrigins := strings.TrimSpace(os.Getenv("CORS_ALLOWED_ORIGINS")); rawOrigins != "" {
		for _, o := range strings.Split(rawOrigins, ",") {
			if trimmed := strings.TrimSpace(o); trimmed != "" {
				allowedOrigins = append(allowedOrigins, trimmed)
			}
		}
	}

	var redisPinger pinger
	if redisAddr != "" {
		redisPinger = bl
	}

	srv := rest.NewServer(rest.ServerConfig{
		AppEnv:           appEnv,
		AppVersion:       appVersion,
		AppCommit:        appCommit,
		AppBuildTime:     appBuildTime,
		Verifier:         verifier,
		Blacklist:        bl,
		SessionRegistry:  sessReg,
		WaterService:     svc,
		UploadDir:        uploadDir,
		OpenAPISpec:      specBytes,
		AllowDemoTokens:  !isProductionEnv(appEnv),
		KeycloakTokenURL: getenv("KEYCLOAK_TOKEN_URL", "http://keycloak:8080/realms/water-smart-bill/protocol/openid-connect/token"),
		KeycloakClientID: getenv("KEYCLOAK_CLIENT_ID", "water-web"),
		AllowedOrigins:   allowedOrigins,
		ReadinessCheck:   buildReadinessCheck(repo, redisPinger),
	})

	srv.Server.ReadHeaderTimeout = 5 * time.Second
	srv.Server.ReadTimeout = 10 * time.Second
	srv.Server.WriteTimeout = 10 * time.Second
	srv.Server.IdleTimeout = 60 * time.Second

	sigCtx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	errCh := make(chan error, 1)
	go func() {
		log.Printf("Starting Water Smart Bill API on %s (env=%s)", httpAddr, appEnv)
		if err := srv.Start(httpAddr); err != nil && !errors.Is(err, http.ErrServerClosed) {
			errCh <- err
		}
	}()

	select {
	case err := <-errCh:
		log.Fatalf("server error: %v", err)
	case <-sigCtx.Done():
		log.Printf("INFO: Shutdown signal received, draining HTTP connections...")
		shutdownCtx, shutdownCancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer shutdownCancel()
		if err := srv.Shutdown(shutdownCtx); err != nil {
			log.Printf("WARN: HTTP server graceful shutdown error: %v", err)
		}
		log.Printf("INFO: Server stopped cleanly")
	}
}
