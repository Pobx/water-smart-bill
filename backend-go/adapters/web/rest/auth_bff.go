package rest

import (
	"context"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"io"
	"net/http"
	"net/url"
	"strings"
	"time"

	"github.com/labstack/echo/v4"
	"golang.org/x/time/rate"

	"github.com/pobx/water-smart-bill/backend-go/adapters/web/rest/handler"
)

type keycloakTokenResponse struct {
	AccessToken  string `json:"access_token"`
	RefreshToken string `json:"refresh_token"`
	IDToken      string `json:"id_token"`
	ExpiresIn    int    `json:"expires_in"`
	TokenType    string `json:"token_type"`
	Error        string `json:"error"`
	ErrorDesc    string `json:"error_description"`
}

func registerAuthBFFRoutes(e *echo.Echo, cfg ServerConfig) {
	tokenURL := strings.TrimSpace(cfg.KeycloakTokenURL)
	if tokenURL == "" {
		tokenURL = "http://keycloak:8080/realms/water-smart-bill/protocol/openid-connect/token"
	}
	clientID := strings.TrimSpace(cfg.KeycloakClientID)
	if clientID == "" {
		clientID = "water-web"
	}
	httpClient := &http.Client{Timeout: 8 * time.Second}

	var loginIPLimiter, loginUserLimiter, refreshIPLimiter *RateLimiterStore
	if !cfg.DisableRateLimit {
		// 1 req/s burst 10 per IP (avoids locking out coworkers on shared office NAT Wi-Fi)
		loginIPLimiter = NewRateLimiterStore(rate.Limit(1), 10, 10*time.Minute, 5)
		// 5 attempts/min burst 5 per (IP + username) to block targeted brute-force
		loginUserLimiter = NewRateLimiterStore(rate.Every(12*time.Second), 5, 10*time.Minute, 15)
		// 2 req/s burst 10 per IP for token refresh
		refreshIPLimiter = NewRateLimiterStore(rate.Limit(2), 10, 10*time.Minute, 5)
	}

	// POST /api/v1/auth/login — Native mobile login via Keycloak Direct Grant + atomic Single-Device registration
	loginMiddlewares := []echo.MiddlewareFunc{}
	if loginIPLimiter != nil {
		loginMiddlewares = append(loginMiddlewares, loginIPLimiter.Middleware(ClientIPKey))
	}
	e.POST("/api/v1/auth/login", func(c echo.Context) error {
		var body struct {
			Username string `json:"username"`
			Password string `json:"password"`
			DeviceID string `json:"device_id"`
		}
		if err := c.Bind(&body); err != nil {
			return handler.WriteProblem(c, http.StatusBadRequest, "Bad Request", "รูปแบบข้อมูลเข้าสู่ระบบไม่ถูกต้อง")
		}
		username := strings.TrimSpace(body.Username)
		password := body.Password
		if username == "" || password == "" {
			return handler.WriteProblem(c, http.StatusBadRequest, "Bad Request", "กรุณากรอกชื่อผู้ใช้งานและรหัสผ่าน")
		}
		if loginUserLimiter != nil && !loginUserLimiter.Allow("login:"+c.RealIP()+":"+strings.ToLower(username)) {
			c.Response().Header().Set("Retry-After", "15")
			return handler.WriteProblem(c, http.StatusTooManyRequests, "Too Many Requests", "มีการพยายามเข้าสู่ระบบบ่อยเกินไป กรุณารอสักครู่")
		}
		deviceID := strings.TrimSpace(c.Request().Header.Get("X-Device-Id"))
		if deviceID == "" {
			deviceID = strings.TrimSpace(body.DeviceID)
		}

		form := url.Values{
			"grant_type": {"password"},
			"client_id":  {clientID},
			"username":   {username},
			"password":   {password},
			"scope":      {"openid profile email"},
		}
		tokResp, statusCode, err := callKeycloakToken(c.Request().Context(), httpClient, tokenURL, form)
		if err != nil {
			return handler.WriteProblem(c, http.StatusBadGateway, "Auth Service Unavailable", "ไม่สามารถเชื่อมต่อระบบยืนยันตัวตนได้ กรุณาลองใหม่อีกครั้ง")
		}
		if statusCode >= http.StatusInternalServerError {
			return handler.WriteProblem(c, http.StatusBadGateway, "Auth Service Unavailable", "ระบบยืนยันตัวตนขัดข้อง กรุณาลองใหม่อีกครั้ง")
		}
		if statusCode == http.StatusUnauthorized || statusCode == http.StatusBadRequest || tokResp.AccessToken == "" {
			return handler.WriteProblem(c, http.StatusUnauthorized, "Unauthorized", "ชื่อผู้ใช้งานหรือรหัสผ่านไม่ถูกต้อง")
		}

		sub, jti := extractJWTSubAndJTI(tokResp.AccessToken)
		if sub == "" {
			if cfg.Blacklist != nil && jti != "" {
				_ = cfg.Blacklist.RevokeToken(c.Request().Context(), jti, time.Now().Add(24*time.Hour))
			}
			return handler.WriteProblem(c, http.StatusBadGateway, "Auth Service Invalid Token", "โทเคนจากระบบยืนยันตัวตนไม่สมบูรณ์ (ขาด sub)")
		}
		revokedPrev := false
		if cfg.SessionRegistry != nil && deviceID != "" {
			prev, regErr := cfg.SessionRegistry.RegisterSession(c.Request().Context(), sub, deviceID, jti, 30*24*time.Hour)
			if regErr != nil {
				if cfg.Blacklist != nil && jti != "" {
					_ = cfg.Blacklist.RevokeToken(c.Request().Context(), jti, time.Now().Add(24*time.Hour))
				}
				return handler.WriteProblem(c, http.StatusServiceUnavailable, "Service Unavailable", "ไม่สามารถบันทึกสถานะเซสชันได้ กรุณาลองใหม่อีกครั้ง")
			}
			if prev != nil && prev.DeviceID != deviceID {
				revokedPrev = true
				if cfg.Blacklist != nil && prev.JTI != "" {
					_ = cfg.Blacklist.RevokeToken(c.Request().Context(), prev.JTI, time.Now().Add(24*time.Hour))
				}
			}
		}

		return c.JSON(http.StatusOK, map[string]any{
			"access_token":     tokResp.AccessToken,
			"refresh_token":    tokResp.RefreshToken,
			"id_token":         tokResp.IDToken,
			"expires_in":       tokResp.ExpiresIn,
			"token_type":       tokResp.TokenType,
			"revoked_previous": revokedPrev,
		})
	}, loginMiddlewares...)

	// POST /api/v1/auth/refresh — Refresh tokens while enforcing single-device ownership
	refreshMiddlewares := []echo.MiddlewareFunc{}
	if refreshIPLimiter != nil {
		refreshMiddlewares = append(refreshMiddlewares, refreshIPLimiter.Middleware(ClientIPKey))
	}
	e.POST("/api/v1/auth/refresh", func(c echo.Context) error {
		var body struct {
			RefreshToken string `json:"refresh_token"`
			DeviceID     string `json:"device_id"`
		}
		if err := c.Bind(&body); err != nil {
			return handler.WriteProblem(c, http.StatusBadRequest, "Bad Request", "invalid request body")
		}
		refreshToken := strings.TrimSpace(body.RefreshToken)
		if refreshToken == "" {
			return handler.WriteProblem(c, http.StatusBadRequest, "Bad Request", "refresh_token is required")
		}
		deviceID := strings.TrimSpace(c.Request().Header.Get("X-Device-Id"))
		if deviceID == "" {
			deviceID = strings.TrimSpace(body.DeviceID)
		}

		form := url.Values{
			"grant_type":    {"refresh_token"},
			"client_id":     {clientID},
			"refresh_token": {refreshToken},
		}
		tokResp, statusCode, err := callKeycloakToken(c.Request().Context(), httpClient, tokenURL, form)
		if err != nil {
			return handler.WriteProblem(c, http.StatusBadGateway, "Auth Service Unavailable", "ไม่สามารถเชื่อมต่อระบบยืนยันตัวตนได้")
		}
		if statusCode >= http.StatusInternalServerError {
			return handler.WriteProblem(c, http.StatusBadGateway, "Auth Service Unavailable", "ระบบยืนยันตัวตนขัดข้อง กรุณาลองใหม่อีกครั้ง")
		}
		if statusCode >= 400 || tokResp.AccessToken == "" {
			return handler.WriteProblem(c, http.StatusUnauthorized, "Unauthorized", "เซสชันหมดอายุ กรุณาเข้าสู่ระบบใหม่")
		}

		sub, jti := extractJWTSubAndJTI(tokResp.AccessToken)
		if sub == "" {
			if cfg.Blacklist != nil && jti != "" {
				_ = cfg.Blacklist.RevokeToken(c.Request().Context(), jti, time.Now().Add(24*time.Hour))
			}
			return handler.WriteProblem(c, http.StatusBadGateway, "Auth Service Invalid Token", "โทเคนจากระบบยืนยันตัวตนไม่สมบูรณ์ (ขาด sub)")
		}
		if cfg.SessionRegistry != nil {
			active, verifyErr := cfg.SessionRegistry.VerifySession(c.Request().Context(), sub, deviceID)
			if verifyErr != nil {
				return handler.WriteProblem(c, http.StatusServiceUnavailable, "Service Unavailable", "ไม่สามารถตรวจสอบสถานะเซสชันได้")
			}
			if !active {
				// Revoked device (or omitted X-Device-Id) tried to refresh -> immediately blacklist newly issued JTI and reject
				if cfg.Blacklist != nil && jti != "" {
					_ = cfg.Blacklist.RevokeToken(c.Request().Context(), jti, time.Now().Add(24*time.Hour))
				}
				return c.JSON(http.StatusUnauthorized, map[string]string{
					"code":    "SESSION_REVOKED_OTHER_DEVICE",
					"message": "บัญชีนี้ถูกเข้าสู่ระบบจากอุปกรณ์อื่น",
				})
			}
			if deviceID != "" {
				if _, regErr := cfg.SessionRegistry.RegisterSession(c.Request().Context(), sub, deviceID, jti, 30*24*time.Hour); regErr != nil {
					return handler.WriteProblem(c, http.StatusServiceUnavailable, "Service Unavailable", "ไม่สามารถอัปเดตสถานะเซสชันได้")
				}
			}
		}

		return c.JSON(http.StatusOK, map[string]any{
			"access_token":  tokResp.AccessToken,
			"refresh_token": tokResp.RefreshToken,
			"id_token":      tokResp.IDToken,
			"expires_in":    tokResp.ExpiresIn,
			"token_type":    tokResp.TokenType,
		})
	}, refreshMiddlewares...)
}

func callKeycloakToken(ctx context.Context, client *http.Client, tokenURL string, form url.Values) (keycloakTokenResponse, int, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, tokenURL, strings.NewReader(form.Encode()))
	if err != nil {
		return keycloakTokenResponse{}, 0, err
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")

	resp, err := client.Do(req)
	if err != nil {
		return keycloakTokenResponse{}, 0, err
	}
	defer resp.Body.Close()

	raw, err := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if err != nil {
		return keycloakTokenResponse{}, resp.StatusCode, err
	}
	var parsed keycloakTokenResponse
	_ = json.Unmarshal(raw, &parsed)
	return parsed, resp.StatusCode, nil
}

func extractJWTSubAndJTI(rawJWT string) (string, string) {
	parts := strings.Split(rawJWT, ".")
	if len(parts) < 2 {
		return "", ""
	}
	decoded, err := base64.RawURLEncoding.DecodeString(parts[1])
	if err != nil {
		return "", ""
	}
	var payload struct {
		Sub string `json:"sub"`
		JTI string `json:"jti"`
	}
	if err := json.Unmarshal(decoded, &payload); err != nil {
		return "", ""
	}
	sub := strings.TrimSpace(payload.Sub)
	jti := strings.TrimSpace(payload.JTI)
	if jti == "" && rawJWT != "" {
		sum := sha256.Sum256([]byte(rawJWT))
		jti = hex.EncodeToString(sum[:16])
	}
	return sub, jti
}
