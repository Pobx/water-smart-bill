package keycloak_test

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"sync/atomic"
	"testing"
	"time"

	"github.com/lestrrat-go/jwx/v2/jwa"
	"github.com/lestrrat-go/jwx/v2/jwk"
	"github.com/lestrrat-go/jwx/v2/jws"
	"github.com/lestrrat-go/jwx/v2/jwt"

	"github.com/pobx/water-smart-bill/backend-go/adapters/keycloak"
	"github.com/pobx/water-smart-bill/backend-go/application"
)

func TestKeycloakVerifierExtractsClaimsAndJTI(t *testing.T) {
	priv, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatalf("generate rsa key: %v", err)
	}
	pubJWK, err := jwk.FromRaw(priv.PublicKey)
	if err != nil {
		t.Fatalf("from raw pubkey: %v", err)
	}
	_ = pubJWK.Set(jwk.KeyIDKey, "test-kid-1")
	_ = pubJWK.Set(jwk.AlgorithmKey, jwa.RS256)
	set := jwk.NewSet()
	_ = set.AddKey(pubJWK)

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(set)
	}))
	defer srv.Close()

	tok, err := jwt.NewBuilder().
		JwtID("jti-xyz-999").
		Subject("user-uuid-1").
		Issuer("http://localhost:8081/realms/water").
		Audience([]string{"water-api"}).
		Expiration(time.Now().Add(15 * time.Minute)).
		Claim("preferred_username", "somchai_admin").
		Claim("org_id", 1).
		Claim("realm_access", map[string]any{"roles": []string{"admin", "tabwater_staff"}}).
		Build()
	if err != nil {
		t.Fatalf("build token: %v", err)
	}

	hdrs := jws.NewHeaders()
	_ = hdrs.Set(jws.KeyIDKey, "test-kid-1")
	signed, err := jwt.Sign(tok, jwt.WithKey(jwa.RS256, priv, jws.WithProtectedHeaders(hdrs)))
	if err != nil {
		t.Fatalf("sign token: %v", err)
	}

	verifier := keycloak.NewVerifier(keycloak.Config{
		Issuer:   "http://localhost:8081/realms/water",
		JWKSURL:  srv.URL,
		Audience: "water-api",
	})

	claims, err := verifier.VerifyAccessToken(context.Background(), string(signed))
	if err != nil {
		t.Fatalf("verify token failed: %v", err)
	}
	if claims.JTI != "jti-xyz-999" || claims.Username != "somchai_admin" || claims.OrgID == nil || *claims.OrgID != 1 {
		t.Fatalf("unexpected claims: %+v", claims)
	}
	if !claims.HasAnyRole("tabwater_staff") {
		t.Fatalf("expected tabwater_staff role")
	}
}

func TestKeycloakVerifier_RejectsMissingSubAndDerivesFallbackJTI(t *testing.T) {
	priv, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatalf("generate rsa key: %v", err)
	}
	pubJWK, err := jwk.FromRaw(priv.PublicKey)
	if err != nil {
		t.Fatalf("from raw pubkey: %v", err)
	}
	_ = pubJWK.Set(jwk.KeyIDKey, "kid-sub-test")
	_ = pubJWK.Set(jwk.AlgorithmKey, jwa.RS256)
	set := jwk.NewSet()
	_ = set.AddKey(pubJWK)

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(set)
	}))
	defer srv.Close()

	verifier := keycloak.NewVerifier(keycloak.Config{JWKSURL: srv.URL})
	hdrs := jws.NewHeaders()
	_ = hdrs.Set(jws.KeyIDKey, "kid-sub-test")

	// 1. Missing sub claim must fail closed with ErrUnauthorized
	tokNoSub, err := jwt.NewBuilder().
		JwtID("jti-no-sub").
		Expiration(time.Now().Add(10 * time.Minute)).
		Claim("preferred_username", "qa_admin").
		Build()
	if err != nil {
		t.Fatalf("build no-sub token: %v", err)
	}
	signedNoSub, err := jwt.Sign(tokNoSub, jwt.WithKey(jwa.RS256, priv, jws.WithProtectedHeaders(hdrs)))
	if err != nil {
		t.Fatalf("sign no-sub token: %v", err)
	}
	if _, err := verifier.VerifyAccessToken(context.Background(), string(signedNoSub)); !errors.Is(err, application.ErrUnauthorized) {
		t.Fatalf("expected ErrUnauthorized for token missing sub, got %v", err)
	}

	// 2. Token with sub and empty jti must derive sha256[:16] hex fallback JTI
	tokNoJTI, err := jwt.NewBuilder().
		Subject("user-sub-123").
		Expiration(time.Now().Add(10 * time.Minute)).
		Build()
	if err != nil {
		t.Fatalf("build no-jti token: %v", err)
	}
	signedNoJTI, err := jwt.Sign(tokNoJTI, jwt.WithKey(jwa.RS256, priv, jws.WithProtectedHeaders(hdrs)))
	if err != nil {
		t.Fatalf("sign no-jti token: %v", err)
	}
	claims, err := verifier.VerifyAccessToken(context.Background(), string(signedNoJTI))
	if err != nil {
		t.Fatalf("verify valid sub token without jti failed: %v", err)
	}
	sum := sha256.Sum256(signedNoJTI)
	wantJTI := hex.EncodeToString(sum[:16])
	if claims.Subject != "user-sub-123" || claims.JTI != wantJTI {
		t.Fatalf("unexpected claims: got sub=%q jti=%q want sub=user-sub-123 jti=%q", claims.Subject, claims.JTI, wantJTI)
	}
}

func makeSignedRS256Token(t *testing.T, priv *rsa.PrivateKey, kid string) string {
	t.Helper()
	tok, err := jwt.NewBuilder().
		JwtID("jti-" + kid).
		Subject("user-1").
		Expiration(time.Now().Add(15 * time.Minute)).
		Build()
	if err != nil {
		t.Fatalf("build token: %v", err)
	}
	hdrs := jws.NewHeaders()
	_ = hdrs.Set(jws.KeyIDKey, kid)
	signed, err := jwt.Sign(tok, jwt.WithKey(jwa.RS256, priv, jws.WithProtectedHeaders(hdrs)))
	if err != nil {
		t.Fatalf("sign token: %v", err)
	}
	return string(signed)
}

func TestKeycloakVerifier_UnknownKidFetchDoesNotBlockCachedKey(t *testing.T) {
	priv, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatalf("generate rsa key: %v", err)
	}
	pubJWK, _ := jwk.FromRaw(priv.PublicKey)
	_ = pubJWK.Set(jwk.KeyIDKey, "cached-kid")
	_ = pubJWK.Set(jwk.AlgorithmKey, jwa.RS256)
	set := jwk.NewSet()
	_ = set.AddKey(pubJWK)

	var reqCount atomic.Int32
	secondFetchStarted := make(chan struct{})
	releaseSecondFetch := make(chan struct{})

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		n := reqCount.Add(1)
		if n == 2 {
			close(secondFetchStarted)
			<-releaseSecondFetch
		}
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(set)
	}))
	defer srv.Close()

	verifier := keycloak.NewVerifier(keycloak.Config{
		JWKSURL:         srv.URL,
		RefreshCooldown: 10 * time.Millisecond,
		Timeout:         2 * time.Second,
	})

	cachedTok := makeSignedRS256Token(t, priv, "cached-kid")
	unknownTok := makeSignedRS256Token(t, priv, "unknown-kid")

	// Prime cache with cached-kid
	if _, err := verifier.VerifyAccessToken(context.Background(), cachedTok); err != nil {
		t.Fatalf("initial verify failed: %v", err)
	}
	// Let cooldown expire so unknown-kid triggers a second JWKS HTTP fetch
	time.Sleep(20 * time.Millisecond)

	unknownDone := make(chan struct{})
	go func() {
		defer close(unknownDone)
		_, _ = verifier.VerifyAccessToken(context.Background(), unknownTok)
	}()

	<-secondFetchStarted

	// While the slow JWKS fetch for unknown-kid is in flight, verifying cached-kid MUST NOT block!
	start := time.Now()
	cachedDone := make(chan error, 1)
	go func() {
		_, err := verifier.VerifyAccessToken(context.Background(), cachedTok)
		cachedDone <- err
	}()

	select {
	case err := <-cachedDone:
		if err != nil {
			t.Fatalf("cached verify failed while unknown fetch in flight: %v", err)
		}
		if elapsed := time.Since(start); elapsed > 200*time.Millisecond {
			t.Fatalf("cached verify took too long (%v), likely blocked on lock", elapsed)
		}
	case <-time.After(300 * time.Millisecond):
		close(releaseSecondFetch)
		<-unknownDone
		t.Fatalf("cached key verification was blocked by in-flight unknown-kid JWKS HTTP fetch")
	}

	close(releaseSecondFetch)
	<-unknownDone
}

func TestKeycloakVerifier_FailedFetchDoesNotArmCooldown(t *testing.T) {
	priv, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatalf("generate rsa key: %v", err)
	}
	pubJWK, _ := jwk.FromRaw(priv.PublicKey)
	_ = pubJWK.Set(jwk.KeyIDKey, "kid-recover")
	_ = pubJWK.Set(jwk.AlgorithmKey, jwa.RS256)
	set := jwk.NewSet()
	_ = set.AddKey(pubJWK)

	var reqCount atomic.Int32
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if reqCount.Add(1) == 1 {
			w.WriteHeader(http.StatusInternalServerError)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(set)
	}))
	defer srv.Close()

	verifier := keycloak.NewVerifier(keycloak.Config{
		JWKSURL:         srv.URL,
		RefreshCooldown: 10 * time.Second,
	})

	tok := makeSignedRS256Token(t, priv, "kid-recover")
	if _, err := verifier.VerifyAccessToken(context.Background(), tok); err == nil {
		t.Fatalf("expected error on 500 JWKS response")
	}
	// Immediate retry must NOT be blocked by 10s cooldown
	if _, err := verifier.VerifyAccessToken(context.Background(), tok); err != nil {
		t.Fatalf("expected immediate retry after failed JWKS fetch to succeed, got: %v", err)
	}
}

func TestKeycloakVerifier_LimitsJWKSResponseBodySize(t *testing.T) {
	priv, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatalf("generate rsa key: %v", err)
	}
	pubJWK, _ := jwk.FromRaw(priv.PublicKey)
	_ = pubJWK.Set(jwk.KeyIDKey, "kid-big")
	_ = pubJWK.Set(jwk.AlgorithmKey, jwa.RS256)
	set := jwk.NewSet()
	_ = set.AddKey(pubJWK)
	validJSON, _ := json.Marshal(set)

	// Pad with > 2 MiB of leading spaces so valid JSON ends past the 2 MiB limit
	oversized := append(bytes.Repeat([]byte(" "), (2<<20)+1024), validJSON...)

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write(oversized)
	}))
	defer srv.Close()

	verifier := keycloak.NewVerifier(keycloak.Config{JWKSURL: srv.URL})
	tok := makeSignedRS256Token(t, priv, "kid-big")
	if _, err := verifier.VerifyAccessToken(context.Background(), tok); err == nil {
		t.Fatalf("expected oversized JWKS response (>2MiB) to be rejected by LimitReader")
	}
}
