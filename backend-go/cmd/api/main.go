package main

import (
	"context"
	"log"
	"os"
	"strings"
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

func getenv(key, fallback string) string {
	if v := strings.TrimSpace(os.Getenv(key)); v != "" {
		return v
	}
	return fallback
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

	var repo ports.WaterBillRepositoryInterface
	if strings.TrimSpace(dbURL) != "" {
		pgStore, err := sqldb.NewStore(ctx, dbURL, migrationsDir)
		if err != nil {
			log.Printf("WARN: PostgreSQL connection failed (%v), falling back to seeded memory store", err)
			repo = memory.NewStore()
		} else {
			defer pgStore.Close()
			repo = pgStore
			log.Printf("INFO: Connected to PostgreSQL and applied migrations")
		}
	} else {
		log.Printf("INFO: No DATABASE_URL provided, using seeded in-memory store for demo")
		repo = memory.NewStore()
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
		AllowDemoTokens:  !strings.EqualFold(appEnv, "production"),
		KeycloakTokenURL: getenv("KEYCLOAK_TOKEN_URL", "http://keycloak:8080/realms/water-smart-bill/protocol/openid-connect/token"),
		KeycloakClientID: getenv("KEYCLOAK_CLIENT_ID", "water-web"),
		AllowedOrigins:   allowedOrigins,
	})

	srv.Server.ReadHeaderTimeout = 5 * time.Second
	srv.Server.ReadTimeout = 10 * time.Second
	srv.Server.WriteTimeout = 10 * time.Second
	srv.Server.IdleTimeout = 60 * time.Second

	log.Printf("Starting Water Smart Bill API on %s (env=%s)", httpAddr, appEnv)
	if err := srv.Start(httpAddr); err != nil {
		log.Fatalf("server error: %v", err)
	}
}
