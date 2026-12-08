package rest

import (
	"context"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/labstack/echo/v4"
	"github.com/labstack/echo/v4/middleware"
	"golang.org/x/time/rate"

	"github.com/pobx/water-smart-bill/backend-go/adapters/session"
	"github.com/pobx/water-smart-bill/backend-go/adapters/web/rest/handler"
	"github.com/pobx/water-smart-bill/backend-go/application"
	"github.com/pobx/water-smart-bill/backend-go/application/ports"
)

type ServerConfig struct {
	AppEnv           string
	AppVersion       string
	AppCommit        string
	AppBuildTime     string
	Verifier         ports.TokenVerifierInterface
	Blacklist        ports.TokenBlacklistInterface
	SessionRegistry  ports.SessionRegistryInterface
	WaterService     ports.WaterBillServiceInterface
	UploadDir        string
	OpenAPISpec      []byte
	AllowDemoTokens  bool
	KeycloakTokenURL string
	KeycloakClientID string
	AllowedOrigins   []string
	DisableRateLimit bool
	ReadinessCheck   func(context.Context) error
}

func NewServer(cfg ServerConfig) *echo.Echo {
	e := echo.New()
	e.HideBanner = true
	e.HidePort = true
	e.IPExtractor = echo.ExtractIPFromXFFHeader(
		echo.TrustLoopback(true),
		echo.TrustLinkLocal(false),
		echo.TrustPrivateNet(true),
	)

	isProd := strings.EqualFold(strings.TrimSpace(cfg.AppEnv), "production") || strings.EqualFold(strings.TrimSpace(cfg.AppEnv), "prod")
	allowOrigins := make([]string, 0, len(cfg.AllowedOrigins))
	for _, raw := range cfg.AllowedOrigins {
		if trimmed := strings.TrimSpace(raw); trimmed != "" {
			allowOrigins = append(allowOrigins, trimmed)
		}
	}
	corsCfg := middleware.CORSConfig{
		AllowMethods: []string{http.MethodGet, http.MethodPost, http.MethodPut, http.MethodPatch, http.MethodDelete, http.MethodOptions},
		AllowHeaders: []string{echo.HeaderOrigin, echo.HeaderContentType, echo.HeaderAccept, echo.HeaderAuthorization, "Idempotency-Key", "X-Device-Id", "If-None-Match"},
	}
	if len(allowOrigins) > 0 {
		corsCfg.AllowOrigins = allowOrigins
	} else if isProd {
		// In production with no explicit CORS_ALLOWED_ORIGINS, deny all cross-origin requests
		// rather than letting Echo fall back to DefaultCORSConfig.AllowOrigins ("*").
		corsCfg.AllowOriginFunc = func(string) (bool, error) { return false, nil }
	} else {
		corsCfg.AllowOrigins = []string{"*"}
	}

	e.Use(middleware.Recover())
	e.Use(middleware.BodyLimit("12M"))
	e.Use(middleware.CORSWithConfig(corsCfg))

	uploadDir := strings.TrimSpace(cfg.UploadDir)
	if uploadDir == "" {
		uploadDir = "/tmp/water-smart-bill-uploads"
	}
	_ = os.MkdirAll(filepath.Join(uploadDir, "avatars"), 0o755)
	_ = os.MkdirAll(filepath.Join(uploadDir, "meters"), 0o755)
	_ = os.MkdirAll(filepath.Join(uploadDir, "incidents"), 0o755)
	uploads := e.Group("/uploads", func(next echo.HandlerFunc) echo.HandlerFunc {
		return func(c echo.Context) error {
			c.Response().Header().Set("X-Content-Type-Options", "nosniff")
			return next(c)
		}
	})
	uploads.Static("/", uploadDir)

	appVersion := strings.TrimSpace(cfg.AppVersion)
	if appVersion == "" {
		appVersion = "1.1.0"
	}
	appCommit := strings.TrimSpace(cfg.AppCommit)
	if appCommit == "" {
		appCommit = "dev"
	}
	appBuildTime := strings.TrimSpace(cfg.AppBuildTime)

	// Health, Readiness & Version (safe public metadata only — no internal runtime/DB info)
	e.GET("/healthz", func(c echo.Context) error {
		return c.JSON(http.StatusOK, map[string]string{
			"status":  "ok",
			"env":     cfg.AppEnv,
			"version": appVersion,
			"commit":  appCommit,
		})
	})
	e.GET("/version", func(c echo.Context) error {
		return c.JSON(http.StatusOK, map[string]string{
			"service":    "water-smart-bill-api",
			"version":    appVersion,
			"commit":     appCommit,
			"build_time": appBuildTime,
		})
	})
	e.GET("/readyz", func(c echo.Context) error {
		if cfg.ReadinessCheck != nil {
			checkCtx, cancel := context.WithTimeout(c.Request().Context(), 2*time.Second)
			defer cancel()
			if err := cfg.ReadinessCheck(checkCtx); err != nil {
				return handler.WriteProblem(c, http.StatusServiceUnavailable, "Service Unavailable", "dependency check failed")
			}
		}
		return c.JSON(http.StatusOK, map[string]string{"status": "ready"})
	})

	// Non-Prod Swagger Gate (strictly disabled in production)
	if !isProd {
		e.GET("/api/v1/openapi.yaml", func(c echo.Context) error {
			return c.Blob(http.StatusOK, "application/yaml", cfg.OpenAPISpec)
		})
		e.GET("/swagger/*", func(c echo.Context) error {
			html := `<!DOCTYPE html>
<html lang="th">
<head>
  <meta charset="UTF-8">
  <title>Water Smart Bill API — Swagger UI (Non-Prod)</title>
  <link rel="stylesheet" href="https://unpkg.com/swagger-ui-dist@5/swagger-ui.css" />
</head>
<body>
  <div id="swagger-ui"></div>
  <script src="https://unpkg.com/swagger-ui-dist@5/swagger-ui-bundle.js"></script>
  <script>
    window.onload = () => {
      window.ui = SwaggerUIBundle({ url: '/api/v1/openapi.yaml', dom_id: '#swagger-ui' });
    };
  </script>
</body>
</html>`
			return c.HTML(http.StatusOK, html)
		})
	}

	restHandler := handler.NewWaterBillRestHandler(cfg.WaterService, cfg.Blacklist, uploadDir)

	// Public Endpoints: Default Avatar SVG & LINE LIFF Resident Portal
	e.GET("/api/v1/avatars/default", restHandler.DefaultAvatar)
	liffMiddlewares := []echo.MiddlewareFunc{}
	if !cfg.DisableRateLimit {
		liffLimiter := NewRateLimiterStore(rate.Limit(5), 15, 10*time.Minute, 5)
		liffMiddlewares = append(liffMiddlewares, liffLimiter.Middleware(ClientIPKey))
	}
	e.GET("/api/v1/liff/bills", restHandler.GetLiffBills, liffMiddlewares...)
	e.POST("/api/v1/liff/link", restHandler.LinkLiffAccount, liffMiddlewares...)

	sessionReg := cfg.SessionRegistry
	if sessionReg == nil {
		sessionReg = session.NewStore("")
	}
	cfg.SessionRegistry = sessionReg

	// Public Native Mobile Auth BFF (Keycloak Direct Grant + Atomic Single-Device Session)
	registerAuthBFFRoutes(e, cfg)

	// Protected API Group (Keycloak JWT + Redis Blacklist + Single-Device Session Check)
	apiMiddlewares := []echo.MiddlewareFunc{authMiddleware(cfg)}
	var heavyRateLimit echo.MiddlewareFunc
	if !cfg.DisableRateLimit {
		generalLimiter := NewRateLimiterStore(rate.Limit(20), 40, 10*time.Minute, 5)
		heavyLimiter := NewRateLimiterStore(rate.Every(3*time.Second), 3, 10*time.Minute, 5)
		apiMiddlewares = append(apiMiddlewares, generalLimiter.Middleware(UserOrIPKey))
		heavyRateLimit = heavyLimiter.Middleware(UserAndRouteKey)
	}
	api := e.Group("/api/v1", apiMiddlewares...)

	api.POST("/auth/logout", func(c echo.Context) error {
		claims := handler.GetClaims(c)
		deviceID := strings.TrimSpace(c.Request().Header.Get("X-Device-Id"))
		if claims.Subject != "" && deviceID != "" {
			_ = sessionReg.ClearSession(c.Request().Context(), claims.Subject, deviceID)
		}
		return restHandler.Logout(c)
	})
	api.POST("/auth/sessions/register", func(c echo.Context) error {
		claims := handler.GetClaims(c)
		deviceID := strings.TrimSpace(c.Request().Header.Get("X-Device-Id"))
		if deviceID == "" {
			var body struct {
				DeviceID string `json:"device_id"`
			}
			if err := c.Bind(&body); err != nil {
				return handler.WriteProblem(c, http.StatusBadRequest, "Bad Request", "invalid JSON body")
			}
			deviceID = strings.TrimSpace(body.DeviceID)
		}
		if deviceID == "" {
			return handler.WriteProblem(c, http.StatusBadRequest, "Bad Request", "device_id or X-Device-Id header is required")
		}
		if strings.TrimSpace(claims.Subject) == "" {
			return handler.WriteProblem(c, http.StatusUnauthorized, "Unauthorized", "token missing subject claim")
		}
		prev, err := sessionReg.RegisterSession(c.Request().Context(), claims.Subject, deviceID, claims.JTI, 30*24*time.Hour)
		if err != nil {
			return handler.WriteProblem(c, http.StatusInternalServerError, "Internal Server Error", "failed to register active session")
		}
		revokedPrev := false
		if prev != nil && prev.DeviceID != deviceID {
			revokedPrev = true
			if cfg.Blacklist != nil && prev.JTI != "" {
				_ = cfg.Blacklist.RevokeToken(c.Request().Context(), prev.JTI, time.Now().Add(24*time.Hour))
			}
		}
		return c.JSON(http.StatusOK, map[string]any{
			"registered":       true,
			"device_id":        deviceID,
			"revoked_previous": revokedPrev,
		})
	})
	api.GET("/auth/sessions/verify", func(c echo.Context) error {
		return c.JSON(http.StatusOK, map[string]any{
			"active":    true,
			"device_id": strings.TrimSpace(c.Request().Header.Get("X-Device-Id")),
		})
	})
	api.GET("/me", restHandler.GetMe)

	// Master Data: SAO (อบต.), Tambons, Villages (Zones/Subzones), Homeowners & Avatars
	rolesAdminOnly := []string{application.RoleAdmin, application.RoleSuperAdmin}
	rolesStaffOrAdmin := []string{application.RoleTabwaterStaff, application.RoleAdmin, application.RoleSuperAdmin}
	rolesFinanceOrAdmin := []string{application.RoleFinanceStaff, application.RoleAdmin, application.RoleSuperAdmin}
	rolesStaffAdminOrUser := []string{application.RoleTabwaterStaff, application.RoleAdmin, application.RoleSuperAdmin, application.RoleUser}

	// Separate bounded concurrency queues for heavy reads vs heavy writes to prevent cross-workload starvation
	heavyReadQueue := WithConcurrencyQueue(4, 3*time.Second, 6*time.Second, 5)
	heavyWriteQueue := WithConcurrencyQueue(3, 3*time.Second, 6*time.Second, 5)
	heavyReadChain := []echo.MiddlewareFunc{heavyReadQueue}
	heavyWriteChain := []echo.MiddlewareFunc{heavyWriteQueue}
	if heavyRateLimit != nil {
		heavyReadChain = []echo.MiddlewareFunc{heavyRateLimit, heavyReadQueue}
		heavyWriteChain = []echo.MiddlewareFunc{heavyRateLimit, heavyWriteQueue}
	}
	stdTimeout := WithRequestTimeout(4 * time.Second)

	api.GET("/organizations", restHandler.GetOrganization, stdTimeout)
	api.POST("/organizations", restHandler.UpsertOrganization, RequireRoles(rolesAdminOnly), stdTimeout)
	api.GET("/locations/tambons", restHandler.ListTambons, stdTimeout)
	api.GET("/zones", restHandler.ListZones, stdTimeout)
	api.POST("/zones", restHandler.CreateZone, RequireRoles(rolesAdminOnly), stdTimeout)
	api.GET("/users", restHandler.ListHomeowners, stdTimeout)
	api.POST("/users", restHandler.CreateHomeowner, RequireRoles(rolesStaffOrAdmin), stdTimeout)
	api.POST("/users/:id/avatar", restHandler.UploadHomeownerAvatar, RequireRoles(rolesStaffOrAdmin), stdTimeout)
	api.GET("/users/:id/outstanding", restHandler.GetOutstandingBalance, RequireRoles(rolesFinanceOrAdmin), stdTimeout)

	// Tariffs, Periods, Meters & Readings
	api.GET("/tabwater/rate-configs", restHandler.GetActiveRateConfig, stdTimeout)
	api.POST("/tabwater/rate-configs", restHandler.SaveRateConfig, RequireRoles(rolesAdminOnly), stdTimeout)
	api.PUT("/tabwater/rate-configs/:id", restHandler.UpdateRateConfig, RequireRoles(rolesAdminOnly), stdTimeout)
	api.GET("/tabwater/periods", restHandler.ListPeriods, stdTimeout)
	api.POST("/tabwater/periods", restHandler.CreatePeriod, RequireRoles(rolesAdminOnly), stdTimeout)
	api.GET("/tabwater/meters", restHandler.ListMeters, stdTimeout)
	api.POST("/tabwater/meters", restHandler.CreateMeter, RequireRoles(rolesStaffOrAdmin), stdTimeout)
	api.GET("/tabwater/meter-routes", restHandler.GetMeterRoutes, RequireRoles(rolesStaffOrAdmin), stdTimeout)
	api.GET("/tabwater/offline-bundle", restHandler.GetOfflineBundle, append([]echo.MiddlewareFunc{RequireRoles(rolesStaffOrAdmin)}, heavyReadChain...)...)
	api.POST("/tabwater/ocr/meter-read", restHandler.ParseMeterOCR, RequireRoles(rolesStaffOrAdmin), stdTimeout)
	api.GET("/tabwater/readings", restHandler.ListReadings, RequireRoles(rolesStaffOrAdmin), stdTimeout)
	api.POST("/tabwater/readings", restHandler.RecordMeterReading, RequireRoles(rolesStaffOrAdmin), stdTimeout)
	api.PUT("/tabwater/readings/:id", restHandler.UpdateMeterReading, RequireRoles(rolesStaffOrAdmin), stdTimeout)
	api.POST("/tabwater/readings/photo", restHandler.UploadMeterReadingPhoto, RequireRoles(rolesStaffOrAdmin), stdTimeout)
	api.POST("/tabwater/readings/sync", restHandler.SyncOfflineReadings, append([]echo.MiddlewareFunc{RequireRoles(rolesStaffOrAdmin)}, heavyWriteChain...)...)
	api.GET("/tabwater/invoices", restHandler.ListInvoices, stdTimeout)
	api.POST("/tabwater/invoices/:id/pay", restHandler.PayInvoice, RequireRoles(rolesFinanceOrAdmin), stdTimeout)
	api.POST("/tabwater/payments/bulk", restHandler.PayInvoicesBulk, append([]echo.MiddlewareFunc{RequireRoles(rolesFinanceOrAdmin)}, heavyWriteChain...)...)
	api.GET("/tabwater/reports/collections", restHandler.GetCollectionReport, append([]echo.MiddlewareFunc{RequireRoles(rolesFinanceOrAdmin)}, heavyReadChain...)...)
	api.GET("/water-bills/reports/collections", restHandler.GetCollectionReport, append([]echo.MiddlewareFunc{RequireRoles(rolesFinanceOrAdmin)}, heavyReadChain...)...)

	// Debt Notices & Meter Disconnection / Restoration
	api.POST("/debt-notices", restHandler.CreateDebtNotice, RequireRoles(rolesAdminOnly), stdTimeout)
	api.GET("/debt-notices", restHandler.ListDebtNotices, RequireRoles(rolesStaffOrAdmin), stdTimeout)
	api.PATCH("/debt-notices/:id/cut", restHandler.CutMeter, RequireRoles(rolesStaffOrAdmin), stdTimeout)
	api.PATCH("/debt-notices/:id/restore", restHandler.RestoreMeter, RequireRoles(rolesStaffOrAdmin), stdTimeout)
	api.GET("/users/:user_id/debt-notices", restHandler.GetUserDebtNotices, RequireRoles(rolesStaffAdminOrUser), stdTimeout)

	// Incident Reporting (GPS + Photo + Assign/Resolve Workflow)
	api.POST("/incidents", restHandler.CreateIncident, RequireRoles(rolesStaffAdminOrUser), stdTimeout)
	api.GET("/incidents", restHandler.ListIncidents, RequireRoles(rolesStaffOrAdmin), stdTimeout)
	api.GET("/incidents/my", restHandler.GetMyIncidents, RequireRoles(rolesStaffAdminOrUser), stdTimeout)
	api.GET("/incidents/:id", restHandler.GetIncidentByID, RequireRoles(rolesStaffAdminOrUser), stdTimeout)
	api.PATCH("/incidents/:id/assign", restHandler.AssignIncident, RequireRoles(rolesStaffOrAdmin), stdTimeout)
	api.PATCH("/incidents/:id/resolve", restHandler.ResolveIncident, RequireRoles(rolesStaffOrAdmin), stdTimeout)

	return e
}

// RequireRoles returns Echo middleware that enforces Role-Based Access Control (RBAC).
// It accepts exactly 1 parameter (allowedRoles []string) containing multiple allowed role values.
func RequireRoles(allowedRoles []string) echo.MiddlewareFunc {
	return func(next echo.HandlerFunc) echo.HandlerFunc {
		return func(c echo.Context) error {
			claims, ok := c.Get(handler.ClaimsContextKey).(application.Claims)
			if !ok {
				return handler.WriteProblem(c, http.StatusUnauthorized, "Unauthorized", "missing authentication claims")
			}
			if len(allowedRoles) > 0 && !claims.HasAnyRole(allowedRoles...) {
				return handler.WriteProblem(c, http.StatusForbidden, "Forbidden", "insufficient role permissions")
			}
			return next(c)
		}
	}
}

func authMiddleware(cfg ServerConfig) echo.MiddlewareFunc {
	return func(next echo.HandlerFunc) echo.HandlerFunc {
		return func(c echo.Context) error {
			authHeader := strings.TrimSpace(c.Request().Header.Get(echo.HeaderAuthorization))
			if !strings.HasPrefix(strings.ToLower(authHeader), "bearer ") {
				return handler.WriteProblem(c, http.StatusUnauthorized, "Unauthorized", "missing bearer token")
			}
			rawToken := strings.TrimSpace(authHeader[7:])
			if rawToken == "" {
				return handler.WriteProblem(c, http.StatusUnauthorized, "Unauthorized", "empty bearer token")
			}

			var claims application.Claims
			var err error

			if cfg.AllowDemoTokens && strings.HasPrefix(rawToken, "demo-jwt-") {
				claims = buildDemoClaims(rawToken)
			} else if cfg.Verifier != nil {
				claims, err = cfg.Verifier.VerifyAccessToken(c.Request().Context(), rawToken)
				if err != nil {
					return handler.WriteProblem(c, http.StatusUnauthorized, "Unauthorized", "invalid or expired token")
				}
			} else {
				return handler.WriteProblem(c, http.StatusUnauthorized, "Unauthorized", "token verifier not configured")
			}

			if strings.TrimSpace(claims.Subject) == "" {
				return handler.WriteProblem(c, http.StatusUnauthorized, "Unauthorized", "token missing subject claim")
			}

			deviceID := strings.TrimSpace(c.Request().Header.Get("X-Device-Id"))
			isRegisterPath := c.Path() == "/api/v1/auth/sessions/register"

			if cfg.SessionRegistry != nil && !isRegisterPath {
				active, verifyErr := cfg.SessionRegistry.VerifySession(c.Request().Context(), claims.Subject, deviceID)
				if verifyErr != nil {
					return handler.WriteProblem(c, http.StatusServiceUnavailable, "Service Unavailable", "unable to verify session state")
				}
				if !active {
					return c.JSON(http.StatusUnauthorized, map[string]string{
						"code":    "SESSION_REVOKED_OTHER_DEVICE",
						"message": "บัญชีนี้ถูกเข้าสู่ระบบจากอุปกรณ์อื่น",
					})
				}
			}

			if cfg.Blacklist != nil && claims.JTI != "" {
				revoked, err := cfg.Blacklist.IsRevoked(c.Request().Context(), claims.JTI)
				if err != nil || revoked {
					return handler.WriteProblem(c, http.StatusUnauthorized, "Unauthorized", "session has been revoked or logged out")
				}
			}

			c.Set(handler.ClaimsContextKey, claims)
			return next(c)
		}
	}
}

func buildDemoClaims(rawToken string) application.Claims {
	orgID := int64(1)
	base := application.Claims{
		JTI:       rawToken,
		OrgID:     &orgID,
		ExpiresAt: time.Now().Add(2 * time.Hour),
	}
	switch {
	case strings.HasPrefix(rawToken, "demo-jwt-role-admin-"):
		base.Subject = "demo-admin-1"
		base.Username = "admin_hsg"
		base.Roles = []string{application.RoleAdmin}
	case strings.HasPrefix(rawToken, "demo-jwt-role-tabwater_staff-"):
		base.Subject = "demo-staff-1"
		base.Username = "somchai_staff"
		base.Roles = []string{application.RoleTabwaterStaff}
	case strings.HasPrefix(rawToken, "demo-jwt-role-finance_staff-"):
		base.Subject = "demo-finance-1"
		base.Username = "finance_naree"
		base.Roles = []string{application.RoleFinanceStaff}
	case strings.HasPrefix(rawToken, "demo-jwt-role-user-"):
		uid := int64(1)
		base.Subject = "demo-user-1"
		base.Username = "resident_sommai"
		base.Roles = []string{application.RoleUser}
		base.UserID = &uid
	default:
		base.Subject = "demo-staff-1"
		base.Username = "somchai_staff"
		base.Roles = []string{application.RoleAdmin, application.RoleTabwaterStaff, application.RoleFinanceStaff}
	}
	return base
}
