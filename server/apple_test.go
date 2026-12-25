package main

import (
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"math/big"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
)

type appleTestKeys struct {
	kid string
	key *rsa.PrivateKey
	srv *httptest.Server
}

func startAppleTestKeys(t *testing.T) *appleTestKeys {
	t.Helper()
	key, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatal(err)
	}
	item := &appleTestKeys{kid: "test-kid", key: key}
	item.srv = httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		n := base64.RawURLEncoding.EncodeToString(key.N.Bytes())
		e := base64.RawURLEncoding.EncodeToString(big.NewInt(int64(key.E)).Bytes())
		_ = json.NewEncoder(w).Encode(map[string]any{
			"keys": []map[string]string{{
				"kty": "RSA", "kid": item.kid, "alg": "RS256", "use": "sig", "n": n, "e": e,
			}},
		})
	}))
	t.Cleanup(item.srv.Close)
	appleKeys.mu.Lock()
	appleKeys.url = item.srv.URL
	appleKeys.keys = nil
	appleKeys.fetchedAt = time.Time{}
	appleKeys.client = item.srv.Client()
	appleKeys.mu.Unlock()
	t.Cleanup(func() {
		appleKeys.mu.Lock()
		appleKeys.url = appleKeysURL
		appleKeys.keys = nil
		appleKeys.fetchedAt = time.Time{}
		appleKeys.client = &http.Client{Timeout: 8 * time.Second}
		appleKeys.mu.Unlock()
	})
	return item
}

func (k *appleTestKeys) token(t *testing.T, claims map[string]any) string {
	t.Helper()
	header, _ := json.Marshal(map[string]string{"alg": "RS256", "kid": k.kid})
	payload, _ := json.Marshal(claims)
	signing := base64.RawURLEncoding.EncodeToString(header) + "." + base64.RawURLEncoding.EncodeToString(payload)
	sum := sha256.Sum256([]byte(signing))
	sig, err := rsa.SignPKCS1v15(rand.Reader, k.key, crypto.SHA256, sum[:])
	if err != nil {
		t.Fatal(err)
	}
	return signing + "." + base64.RawURLEncoding.EncodeToString(sig)
}

func appleLoginBody(token, nonce, name string) string {
	body, _ := json.Marshal(map[string]string{
		"身份令牌": token,
		"随机数":  nonce,
		"名字":   name,
	})
	return string(body)
}

func validAppleClaims(sub, nonce string, exp time.Time) map[string]any {
	return map[string]any{
		"iss":   appleIssuer,
		"aud":   defaultAppleAud,
		"sub":   sub,
		"nonce": hashAppleNonce(nonce),
		"exp":   exp.Unix(),
		"iat":   time.Now().Add(-time.Minute).Unix(),
	}
}

func TestAppleLoginRejectsInvalidTokens(t *testing.T) {
	gin.SetMode(gin.TestMode)
	_, router, _ := openSeededAdmin(t)
	keys := startAppleTestKeys(t)
	nonce := "nonce-one"

	badSig := keys.token(t, validAppleClaims("apple-user-1", nonce, time.Now().Add(time.Hour)))
	parts := strings.Split(badSig, ".")
	badSig = parts[0] + "." + parts[1] + "." + base64.RawURLEncoding.EncodeToString([]byte("not-a-signature-bytes-padding-xxxx"))
	rec := postJSON(t, router, "/api/auth/apple", appleLoginBody(badSig, nonce, "Ada"), "")
	if rec.Code != http.StatusUnauthorized || !strings.Contains(rec.Body.String(), "Apple 登录凭证无效") {
		t.Fatalf("坏签名: %d %s", rec.Code, rec.Body.String())
	}

	wrongAud := validAppleClaims("apple-user-1", nonce, time.Now().Add(time.Hour))
	wrongAud["aud"] = "other.app"
	rec = postJSON(t, router, "/api/auth/apple", appleLoginBody(keys.token(t, wrongAud), nonce, "Ada"), "")
	if rec.Code != http.StatusUnauthorized {
		t.Fatalf("错误 audience: %d %s", rec.Code, rec.Body.String())
	}

	wrongIss := validAppleClaims("apple-user-1", nonce, time.Now().Add(time.Hour))
	wrongIss["iss"] = "https://example.com"
	rec = postJSON(t, router, "/api/auth/apple", appleLoginBody(keys.token(t, wrongIss), nonce, "Ada"), "")
	if rec.Code != http.StatusUnauthorized {
		t.Fatalf("错误 issuer: %d %s", rec.Code, rec.Body.String())
	}

	expired := validAppleClaims("apple-user-1", nonce, time.Now().Add(-time.Hour))
	rec = postJSON(t, router, "/api/auth/apple", appleLoginBody(keys.token(t, expired), nonce, "Ada"), "")
	if rec.Code != http.StatusUnauthorized || !strings.Contains(rec.Body.String(), "过期") {
		t.Fatalf("过期 token: %d %s", rec.Code, rec.Body.String())
	}

	rec = postJSON(t, router, "/api/auth/apple", appleLoginBody(keys.token(t, validAppleClaims("apple-user-1", nonce, time.Now().Add(time.Hour))), "other-nonce", "Ada"), "")
	if rec.Code != http.StatusUnauthorized || !strings.Contains(rec.Body.String(), "校验失败") {
		t.Fatalf("错误 nonce: %d %s", rec.Code, rec.Body.String())
	}
}

func TestAppleLoginCreatesAndReusesAccount(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db, router, _ := openSeededAdmin(t)
	keys := startAppleTestKeys(t)
	nonce := "nonce-create"
	token := keys.token(t, validAppleClaims("apple-user-stable", nonce, time.Now().Add(time.Hour)))

	first := postJSON(t, router, "/api/auth/apple", appleLoginBody(token, nonce, "Haiwei Chen"), "")
	if first.Code != http.StatusOK {
		t.Fatalf("首次苹果登录: %d %s", first.Code, first.Body.String())
	}
	var created map[string]any
	if err := json.Unmarshal(first.Body.Bytes(), &created); err != nil {
		t.Fatal(err)
	}
	accountID, _ := created["账号编号"].(string)
	session, _ := created["登录会话"].(string)
	if accountID == "" || session == "" || created["是否新用户"] != true {
		t.Fatalf("首次建号字段: %s", first.Body.String())
	}
	if created["手机号"] != "" {
		t.Fatalf("苹果账号不应要求手机号: %s", first.Body.String())
	}
	if created["昵称"] != "Haiwei Chen" {
		t.Fatalf("应使用 Apple 名字: %s", first.Body.String())
	}
	if !strings.HasPrefix(accountID, appleAccountPrefix) {
		t.Fatalf("账号编号应不依赖手机号: %s", accountID)
	}

	nonce2 := "nonce-again"
	token2 := keys.token(t, validAppleClaims("apple-user-stable", nonce2, time.Now().Add(time.Hour)))
	again := postJSON(t, router, "/api/auth/apple", appleLoginBody(token2, nonce2, ""), "")
	if again.Code != http.StatusOK {
		t.Fatalf("再次登录: %d %s", again.Code, again.Body.String())
	}
	var second map[string]any
	if err := json.Unmarshal(again.Body.Bytes(), &second); err != nil {
		t.Fatal(err)
	}
	if second["账号编号"] != accountID || second["是否新用户"] != false || second["昵称"] != "Haiwei Chen" {
		t.Fatalf("再次登录应回到同一账号: %s", again.Body.String())
	}

	var count int
	if err := db.QueryRow(`SELECT COUNT(*) FROM guest_accounts WHERE apple_sub = 'apple-user-stable'`).Scan(&count); err != nil {
		t.Fatal(err)
	}
	if count != 1 {
		t.Fatalf("同一 Apple 用户建了 %d 个账号", count)
	}

	profileReq := httptest.NewRequest(http.MethodGet, "/api/profile", nil)
	profileReq.Header.Set("Authorization", "Bearer "+session)
	profileRec := httptest.NewRecorder()
	router.ServeHTTP(profileRec, profileReq)
	if profileRec.Code != http.StatusOK || !strings.Contains(profileRec.Body.String(), `"账号编号":"`+accountID+`"`) {
		t.Fatalf("苹果账号读取资料: %d %s", profileRec.Code, profileRec.Body.String())
	}
}

func TestAppleAndPhoneAccountsStayIsolated(t *testing.T) {
	gin.SetMode(gin.TestMode)
	_, router, _ := openSeededAdmin(t)
	keys := startAppleTestKeys(t)

	phoneLogin := postJSON(t, router, "/api/auth/sms/verify", `{"手机号":"13800138000","验证码":"123456"}`, "")
	var phoneSession map[string]any
	if err := json.Unmarshal(phoneLogin.Body.Bytes(), &phoneSession); err != nil {
		t.Fatal(err)
	}
	phoneToken, _ := phoneSession["登录会话"].(string)

	nonce := "nonce-iso"
	appleRec := postJSON(t, router, "/api/auth/apple", appleLoginBody(keys.token(t, validAppleClaims("apple-user-iso", nonce, time.Now().Add(time.Hour))), nonce, ""), "")
	var appleSession map[string]any
	if err := json.Unmarshal(appleRec.Body.Bytes(), &appleSession); err != nil {
		t.Fatal(err)
	}
	appleToken, _ := appleSession["登录会话"].(string)
	if appleSession["昵称"] == phoneSession["昵称"] {
		t.Fatalf("默认昵称不应撞车: apple=%v phone=%v", appleSession["昵称"], phoneSession["昵称"])
	}

	rename := putJSON(t, router, "/api/profile", `{"昵称":"苹果客人"}`, appleToken)
	if rename.Code != http.StatusOK {
		t.Fatalf("苹果账号改昵称: %d %s", rename.Code, rename.Body.String())
	}

	phoneProfile := httptest.NewRequest(http.MethodGet, "/api/profile", nil)
	phoneProfile.Header.Set("Authorization", "Bearer "+phoneToken)
	phoneRec := httptest.NewRecorder()
	router.ServeHTTP(phoneRec, phoneProfile)
	if !strings.Contains(phoneRec.Body.String(), `"昵称":"林晚"`) {
		t.Fatalf("手机号账号资料被苹果账号改动: %s", phoneRec.Body.String())
	}

	orderBody := `{
		"手机号":"13900001111","姓名":"苹果客人","造型编号":"01","预约模式":"solo",
		"拍摄日期":"2026-12-28","黄金光线场次":"morning_0630","横店景点":"秦王宫",
		"服务方式":"studio_hub","身高厘米":165,"体重公斤":52,"服装尺码":"M"
	}`
	create := postJSONAuth(t, router, "/api/orders", orderBody, appleToken)
	if create.Code != http.StatusOK {
		t.Fatalf("苹果账号预约: %d %s", create.Code, create.Body.String())
	}

	mine := httptest.NewRequest(http.MethodGet, "/api/orders/mine", nil)
	mine.Header.Set("Authorization", "Bearer "+appleToken)
	mineRec := httptest.NewRecorder()
	router.ServeHTTP(mineRec, mine)
	if mineRec.Code != http.StatusOK || !strings.Contains(mineRec.Body.String(), "苹果客人") {
		t.Fatalf("苹果账号应看到自己的预约: %d %s", mineRec.Code, mineRec.Body.String())
	}

	phoneMine := httptest.NewRequest(http.MethodGet, "/api/orders/mine?phone=13900001111", nil)
	phoneMine.Header.Set("Authorization", "Bearer "+phoneToken)
	phoneMineRec := httptest.NewRecorder()
	router.ServeHTTP(phoneMineRec, phoneMine)
	if strings.Contains(phoneMineRec.Body.String(), "苹果客人") {
		t.Fatalf("手机号账号看到了苹果账号的预约: %s", phoneMineRec.Body.String())
	}

	del := postJSONAuth(t, router, "/api/account/delete", `{}`, appleToken)
	if del.Code != http.StatusOK {
		t.Fatalf("注销苹果账号: %d %s", del.Code, del.Body.String())
	}
	after := httptest.NewRequest(http.MethodGet, "/api/profile", nil)
	after.Header.Set("Authorization", "Bearer "+appleToken)
	afterRec := httptest.NewRecorder()
	router.ServeHTTP(afterRec, after)
	if afterRec.Code != http.StatusUnauthorized {
		t.Fatalf("注销后会话应失效: %d %s", afterRec.Code, afterRec.Body.String())
	}
}

func postJSONAuth(t *testing.T, router http.Handler, path, body, guestToken string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodPost, path, strings.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	if guestToken != "" {
		req.Header.Set("Authorization", "Bearer "+guestToken)
	}
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	return rec
}
