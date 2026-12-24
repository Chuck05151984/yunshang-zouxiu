package main

import (
	"context"
	"crypto"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"database/sql"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"io"
	"log"
	"math/big"
	"net/http"
	"net/url"
	"os"
	"strings"
	"sync"
	"time"
	"unicode"
)

const (
	appleIssuer     = "https://appleid.apple.com"
	appleKeysURL    = "https://appleid.apple.com/auth/keys"
	appleTokenURL   = "https://appleid.apple.com/auth/token"
	defaultAppleAud = "live.yunshang.zouxiu"
)

var appleRevokeURL = "https://appleid.apple.com/auth/revoke"

type appleLoginInput struct {
	IdentityToken     string `json:"身份令牌"`
	AuthorizationCode string `json:"授权码"`
	Nonce             string `json:"随机数"`
	FullName          string `json:"名字"`
}

type appleIdentityClaims struct {
	Issuer   string
	Audience string
	Subject  string
	Nonce    string
	Expires  time.Time
}

type appleJWK struct {
	Kty string `json:"kty"`
	Kid string `json:"kid"`
	Alg string `json:"alg"`
	N   string `json:"n"`
	E   string `json:"e"`
}

type appleJWKS struct {
	Keys []appleJWK `json:"keys"`
}

type appleKeyCache struct {
	mu        sync.Mutex
	keys      map[string]*rsa.PublicKey
	fetchedAt time.Time
	url       string
	client    *http.Client
}

var appleKeys = &appleKeyCache{
	url:    appleKeysURL,
	client: &http.Client{Timeout: 8 * time.Second},
}

func appleBundleID() string {
	if given := strings.TrimSpace(os.Getenv("YUNSHANG_APPLE_BUNDLE_ID")); given != "" {
		return given
	}
	if given := strings.TrimSpace(os.Getenv("YUNSHANG_APPLE_CLIENT_ID")); given != "" {
		return given
	}
	return defaultAppleAud
}

func hashAppleNonce(raw string) string {
	sum := sha256.Sum256([]byte(raw))
	return hex.EncodeToString(sum[:])
}

func (c *appleKeyCache) publicKey(ctx context.Context, kid string) (*rsa.PublicKey, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if key, ok := c.keys[kid]; ok && time.Since(c.fetchedAt) < 6*time.Hour {
		return key, nil
	}
	if err := c.refreshLocked(ctx); err != nil {
		if key, ok := c.keys[kid]; ok {
			return key, nil
		}
		return nil, err
	}
	key, ok := c.keys[kid]
	if !ok {
		return nil, errHint(http.StatusUnauthorized, "Apple 登录凭证无效")
	}
	return key, nil
}

func (c *appleKeyCache) refreshLocked(ctx context.Context) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, c.url, nil)
	if err != nil {
		return err
	}
	resp, err := c.client.Do(req)
	if err != nil {
		return errHint(http.StatusBadGateway, "暂时无法校验 Apple 登录")
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return errHint(http.StatusBadGateway, "暂时无法校验 Apple 登录")
	}
	body, err := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if err != nil {
		return err
	}
	var jwks appleJWKS
	if err := json.Unmarshal(body, &jwks); err != nil {
		return errHint(http.StatusBadGateway, "暂时无法校验 Apple 登录")
	}
	keys := map[string]*rsa.PublicKey{}
	for _, item := range jwks.Keys {
		if item.Kty != "RSA" || item.Kid == "" || item.N == "" || item.E == "" {
			continue
		}
		pub, err := rsaPublicKeyFromJWK(item.N, item.E)
		if err != nil {
			continue
		}
		keys[item.Kid] = pub
	}
	if len(keys) == 0 {
		return errHint(http.StatusBadGateway, "暂时无法校验 Apple 登录")
	}
	c.keys = keys
	c.fetchedAt = time.Now()
	return nil
}

func rsaPublicKeyFromJWK(nB64, eB64 string) (*rsa.PublicKey, error) {
	nBytes, err := base64.RawURLEncoding.DecodeString(nB64)
	if err != nil {
		return nil, err
	}
	eBytes, err := base64.RawURLEncoding.DecodeString(eB64)
	if err != nil {
		return nil, err
	}
	var e int
	for _, b := range eBytes {
		e = e<<8 + int(b)
	}
	if e == 0 {
		return nil, errors.New("invalid exponent")
	}
	return &rsa.PublicKey{N: new(big.Int).SetBytes(nBytes), E: e}, nil
}

func verifyAppleIdentityToken(ctx context.Context, token, rawNonce string, now time.Time) (appleIdentityClaims, error) {
	token = strings.TrimSpace(token)
	rawNonce = strings.TrimSpace(rawNonce)
	if token == "" {
		return appleIdentityClaims{}, errHint(http.StatusBadRequest, "请提交 Apple 身份令牌")
	}
	if rawNonce == "" {
		return appleIdentityClaims{}, errHint(http.StatusBadRequest, "请提交登录随机数")
	}
	parts := strings.Split(token, ".")
	if len(parts) != 3 {
		return appleIdentityClaims{}, errHint(http.StatusUnauthorized, "Apple 登录凭证无效")
	}
	headerJSON, err := base64.RawURLEncoding.DecodeString(parts[0])
	if err != nil {
		return appleIdentityClaims{}, errHint(http.StatusUnauthorized, "Apple 登录凭证无效")
	}
	var header struct {
		Alg string `json:"alg"`
		Kid string `json:"kid"`
	}
	if err := json.Unmarshal(headerJSON, &header); err != nil || header.Alg != "RS256" || header.Kid == "" {
		return appleIdentityClaims{}, errHint(http.StatusUnauthorized, "Apple 登录凭证无效")
	}
	pub, err := appleKeys.publicKey(ctx, header.Kid)
	if err != nil {
		return appleIdentityClaims{}, err
	}
	signing := parts[0] + "." + parts[1]
	sig, err := base64.RawURLEncoding.DecodeString(parts[2])
	if err != nil {
		return appleIdentityClaims{}, errHint(http.StatusUnauthorized, "Apple 登录凭证无效")
	}
	sum := sha256.Sum256([]byte(signing))
	if err := rsa.VerifyPKCS1v15(pub, crypto.SHA256, sum[:], sig); err != nil {
		return appleIdentityClaims{}, errHint(http.StatusUnauthorized, "Apple 登录凭证无效")
	}
	payload, err := base64.RawURLEncoding.DecodeString(parts[1])
	if err != nil {
		return appleIdentityClaims{}, errHint(http.StatusUnauthorized, "Apple 登录凭证无效")
	}
	var raw map[string]any
	if err := json.Unmarshal(payload, &raw); err != nil {
		return appleIdentityClaims{}, errHint(http.StatusUnauthorized, "Apple 登录凭证无效")
	}
	claims := appleIdentityClaims{
		Issuer:   stringClaim(raw["iss"]),
		Audience: audienceClaim(raw["aud"]),
		Subject:  stringClaim(raw["sub"]),
		Nonce:    stringClaim(raw["nonce"]),
	}
	if exp, ok := numericClaim(raw["exp"]); ok {
		claims.Expires = time.Unix(exp, 0).UTC()
	}
	if claims.Issuer != appleIssuer {
		return appleIdentityClaims{}, errHint(http.StatusUnauthorized, "Apple 登录凭证无效")
	}
	if claims.Audience != appleBundleID() {
		return appleIdentityClaims{}, errHint(http.StatusUnauthorized, "Apple 登录凭证无效")
	}
	if claims.Subject == "" {
		return appleIdentityClaims{}, errHint(http.StatusUnauthorized, "Apple 登录凭证无效")
	}
	if claims.Expires.IsZero() || now.After(claims.Expires.Add(30*time.Second)) {
		return appleIdentityClaims{}, errHint(http.StatusUnauthorized, "Apple 登录已过期，请重新登录")
	}
	if claims.Nonce == "" || claims.Nonce != hashAppleNonce(rawNonce) {
		return appleIdentityClaims{}, errHint(http.StatusUnauthorized, "Apple 登录校验失败")
	}
	return claims, nil
}

func stringClaim(v any) string {
	s, _ := v.(string)
	return strings.TrimSpace(s)
}

func audienceClaim(v any) string {
	switch typed := v.(type) {
	case string:
		return strings.TrimSpace(typed)
	case []any:
		if len(typed) == 1 {
			return stringClaim(typed[0])
		}
	}
	return ""
}

func numericClaim(v any) (int64, bool) {
	switch typed := v.(type) {
	case float64:
		return int64(typed), true
	case json.Number:
		n, err := typed.Int64()
		return n, err == nil
	}
	return 0, false
}

func loginWithApple(ctx context.Context, db *sql.DB, in appleLoginInput, now time.Time) (map[string]any, error) {
	claims, err := verifyAppleIdentityToken(ctx, in.IdentityToken, in.Nonce, now)
	if err != nil {
		return nil, err
	}
	refresh := ""
	if code := strings.TrimSpace(in.AuthorizationCode); code != "" {
		if token, exchangeErr := exchangeAppleCode(ctx, code); exchangeErr == nil {
			refresh = token
		}
	}
	acc, found, err := loadGuestAccountByAppleSub(ctx, db, claims.Subject)
	if err != nil {
		return nil, err
	}
	created := false
	if !found {
		acc, err = createAppleAccount(ctx, db, claims.Subject, in.FullName, refresh, now)
		if err != nil {
			return nil, err
		}
		created = true
	} else if refresh != "" {
		if err := updateAppleRefreshToken(ctx, db, acc.ID, refresh, now); err != nil {
			return nil, err
		}
		acc.AppleRefreshToken = refresh
	}
	return issueAccountSession(ctx, db, acc, created, now)
}

type appleAuthConfig struct {
	TeamID     string
	KeyID      string
	ClientID   string
	PrivateKey string
}

func loadAppleAuthConfig() appleAuthConfig {
	return appleAuthConfig{
		TeamID:     strings.TrimSpace(os.Getenv("YUNSHANG_APPLE_TEAM_ID")),
		KeyID:      strings.TrimSpace(os.Getenv("YUNSHANG_APPLE_KEY_ID")),
		ClientID:   appleBundleID(),
		PrivateKey: strings.TrimSpace(os.Getenv("YUNSHANG_APPLE_PRIVATE_KEY")),
	}
}

func (c appleAuthConfig) ready() bool {
	return c.TeamID != "" && c.KeyID != "" && c.ClientID != "" && c.PrivateKey != ""
}

func appleClientSecret(cfg appleAuthConfig, now time.Time) (string, error) {
	key, err := parseApplePrivateKey(cfg.PrivateKey)
	if err != nil {
		return "", err
	}
	header, _ := json.Marshal(map[string]string{"alg": "ES256", "kid": cfg.KeyID})
	claims, _ := json.Marshal(map[string]any{
		"iss": cfg.TeamID,
		"iat": now.Unix(),
		"exp": now.Add(20 * time.Minute).Unix(),
		"aud": appleIssuer,
		"sub": cfg.ClientID,
	})
	signing := base64.RawURLEncoding.EncodeToString(header) + "." + base64.RawURLEncoding.EncodeToString(claims)
	sum := sha256.Sum256([]byte(signing))
	r, s, err := ecdsa.Sign(rand.Reader, key, sum[:])
	if err != nil {
		return "", err
	}
	sig := append(paddedBytes(r, 32), paddedBytes(s, 32)...)
	return signing + "." + base64.RawURLEncoding.EncodeToString(sig), nil
}

func parseApplePrivateKey(raw string) (*ecdsa.PrivateKey, error) {
	raw = strings.ReplaceAll(raw, `\n`, "\n")
	block, _ := pem.Decode([]byte(raw))
	if block == nil {
		return nil, errors.New("invalid apple private key")
	}
	if key, err := x509.ParsePKCS8PrivateKey(block.Bytes); err == nil {
		if ec, ok := key.(*ecdsa.PrivateKey); ok && ec.Curve == elliptic.P256() {
			return ec, nil
		}
	}
	return x509.ParseECPrivateKey(block.Bytes)
}

func paddedBytes(n *big.Int, size int) []byte {
	out := make([]byte, size)
	b := n.Bytes()
	copy(out[size-len(b):], b)
	return out
}

func exchangeAppleCode(ctx context.Context, code string) (string, error) {
	cfg := loadAppleAuthConfig()
	if !cfg.ready() {
		return "", errors.New("apple auth is not configured")
	}
	secret, err := appleClientSecret(cfg, time.Now().UTC())
	if err != nil {
		return "", err
	}
	form := url.Values{}
	form.Set("client_id", cfg.ClientID)
	form.Set("client_secret", secret)
	form.Set("code", code)
	form.Set("grant_type", "authorization_code")
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, appleTokenURL, strings.NewReader(form.Encode()))
	if err != nil {
		return "", err
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	body, err := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if err != nil {
		return "", err
	}
	if resp.StatusCode != http.StatusOK {
		return "", fmt.Errorf("apple token status %d", resp.StatusCode)
	}
	var parsed struct {
		RefreshToken string `json:"refresh_token"`
	}
	if err := json.Unmarshal(body, &parsed); err != nil {
		return "", err
	}
	return strings.TrimSpace(parsed.RefreshToken), nil
}

type appleRevokeError struct {
	Status  int
	Summary string
	Err     error
}

func (e *appleRevokeError) Error() string {
	if e == nil {
		return "apple revoke failed"
	}
	if e.Status > 0 {
		if e.Summary != "" {
			return fmt.Sprintf("HTTP %d %s", e.Status, e.Summary)
		}
		return fmt.Sprintf("HTTP %d", e.Status)
	}
	if e.Summary != "" {
		return e.Summary
	}
	if e.Err != nil {
		return e.Err.Error()
	}
	return "apple revoke failed"
}

func (e *appleRevokeError) Unwrap() error {
	if e == nil {
		return nil
	}
	return e.Err
}

func revokeAppleAccount(ctx context.Context, refreshToken string) error {
	refreshToken = strings.TrimSpace(refreshToken)
	if refreshToken == "" {
		return nil
	}
	cfg := loadAppleAuthConfig()
	if !cfg.ready() {
		return errors.New("apple revoke is not configured")
	}
	secret, err := appleClientSecret(cfg, time.Now().UTC())
	if err != nil {
		return &appleRevokeError{Summary: "client secret unavailable", Err: err}
	}
	form := url.Values{}
	form.Set("client_id", cfg.ClientID)
	form.Set("client_secret", secret)
	form.Set("token", refreshToken)
	form.Set("token_type_hint", "refresh_token")
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, appleRevokeURL, strings.NewReader(form.Encode()))
	if err != nil {
		return &appleRevokeError{Summary: "request failed", Err: err}
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		return &appleRevokeError{Summary: "network error", Err: err}
	}
	defer resp.Body.Close()
	body, readErr := io.ReadAll(io.LimitReader(resp.Body, 1<<16))
	if resp.StatusCode != http.StatusOK {
		return &appleRevokeError{
			Status:  resp.StatusCode,
			Summary: appleRevokeBodySummary(body),
			Err:     readErr,
		}
	}
	return nil
}

func appleRevokeBodySummary(body []byte) string {
	trimmed := strings.TrimSpace(string(body))
	if trimmed == "" {
		return ""
	}
	var parsed struct {
		Error            string `json:"error"`
		ErrorDescription string `json:"error_description"`
	}
	if err := json.Unmarshal(body, &parsed); err == nil {
		parts := make([]string, 0, 2)
		if code := sanitizeAppleRevokeText(parsed.Error); code != "" {
			parts = append(parts, code)
		}
		if desc := sanitizeAppleRevokeText(parsed.ErrorDescription); desc != "" {
			parts = append(parts, desc)
		}
		return strings.Join(parts, " ")
	}
	return sanitizeAppleRevokeText(trimmed)
}

func sanitizeAppleRevokeText(raw string) string {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return ""
	}
	var b strings.Builder
	for _, r := range raw {
		if unicode.IsLetter(r) || unicode.IsDigit(r) || r == '_' || r == '-' || r == ' ' || r == '.' {
			b.WriteRune(r)
		}
		if b.Len() >= 80 {
			break
		}
	}
	return strings.TrimSpace(b.String())
}

func logAppleRevocation(ctx context.Context, acc guestAccount) {
	if acc.AppleSub == "" {
		return
	}
	refreshToken := strings.TrimSpace(acc.AppleRefreshToken)
	if refreshToken == "" {
		log.Printf("注销账号：Sign in with Apple 撤销已跳过（没有刷新令牌）")
		return
	}
	if !loadAppleAuthConfig().ready() {
		log.Printf("注销账号：Sign in with Apple 撤销已跳过（未配置）")
		return
	}
	if err := revokeAppleAccount(ctx, refreshToken); err != nil {
		log.Printf("注销账号：Sign in with Apple 撤销失败：%s", appleRevokeLogSummary(err))
		return
	}
	log.Printf("注销账号：Sign in with Apple 撤销成功")
}

func appleRevokeLogSummary(err error) string {
	if err == nil {
		return ""
	}
	var revokeErr *appleRevokeError
	if errors.As(err, &revokeErr) {
		return revokeErr.Error()
	}
	return sanitizeAppleRevokeText(err.Error())
}

func deleteGuestAccount(ctx context.Context, db *sql.DB, acc guestAccount) error {
	if acc.AppleSub != "" {
		logAppleRevocation(ctx, acc)
	}
	tx, err := db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()
	if _, err := tx.ExecContext(ctx, `DELETE FROM user_sessions WHERE account_id = ? OR phone = ?`, acc.ID, acc.ID); err != nil {
		return err
	}
	if acc.Phone != "" {
		if _, err := tx.ExecContext(ctx, `DELETE FROM user_sessions WHERE phone = ?`, acc.Phone); err != nil {
			return err
		}
		if _, err := tx.ExecContext(ctx, `DELETE FROM guest_profiles WHERE phone = ?`, acc.Phone); err != nil {
			return err
		}
	}
	if _, err := tx.ExecContext(ctx, `DELETE FROM guest_accounts WHERE id = ?`, acc.ID); err != nil {
		return err
	}
	return tx.Commit()
}
