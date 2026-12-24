package main

import (
	"bytes"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/x509"
	"encoding/json"
	"encoding/pem"
	"log"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
)

func TestDeleteAccountRequiresLogin(t *testing.T) {
	gin.SetMode(gin.TestMode)
	_, router, _ := openSeededAdmin(t)

	rec := postJSONAuth(t, router, "/api/account/delete", `{}`, "")
	if rec.Code != http.StatusUnauthorized || !strings.Contains(rec.Body.String(), "请先登录") {
		t.Fatalf("未登录注销: %d %s", rec.Code, rec.Body.String())
	}
}

func TestDeletePhoneAccount(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db, router, _ := openSeededAdmin(t)

	login := postJSON(t, router, "/api/auth/sms/verify", `{"手机号":"13800138000","验证码":"123456"}`, "")
	if login.Code != http.StatusOK {
		t.Fatalf("手机号登录: %d %s", login.Code, login.Body.String())
	}
	var session map[string]any
	if err := json.Unmarshal(login.Body.Bytes(), &session); err != nil {
		t.Fatal(err)
	}
	token, _ := session["登录会话"].(string)
	if token == "" {
		t.Fatalf("手机号登录没有会话: %s", login.Body.String())
	}

	logs := captureLogs(t)
	del := postJSONAuth(t, router, "/api/account/delete", `{}`, token)
	if del.Code != http.StatusOK || !strings.Contains(del.Body.String(), "已注销") {
		t.Fatalf("注销手机号账号: %d %s", del.Code, del.Body.String())
	}
	if strings.Contains(logs.String(), "Sign in with Apple") {
		t.Fatalf("手机号账号不应记录 Apple 撤销: %s", logs.String())
	}

	after := httptest.NewRequest(http.MethodGet, "/api/profile", nil)
	after.Header.Set("Authorization", "Bearer "+token)
	afterRec := httptest.NewRecorder()
	router.ServeHTTP(afterRec, after)
	if afterRec.Code != http.StatusUnauthorized {
		t.Fatalf("注销后会话应失效: %d %s", afterRec.Code, afterRec.Body.String())
	}

	var count int
	if err := db.QueryRow(`SELECT COUNT(*) FROM guest_accounts WHERE id = '13800138000' OR phone = '13800138000'`).Scan(&count); err != nil {
		t.Fatal(err)
	}
	if count != 0 {
		t.Fatalf("手机号账号还在库里: %d", count)
	}
}

func TestDeleteAppleAccountLogsRevocationOutcomes(t *testing.T) {
	gin.SetMode(gin.TestMode)

	t.Run("没有刷新令牌时跳过", func(t *testing.T) {
		_, router, _ := openSeededAdmin(t)
		token, accountID := loginAppleAccount(t, router, "apple-user-skip-token")
		logs := captureLogs(t)

		del := postJSONAuth(t, router, "/api/account/delete", `{}`, token)
		if del.Code != http.StatusOK {
			t.Fatalf("注销苹果账号: %d %s", del.Code, del.Body.String())
		}
		if !strings.Contains(logs.String(), "Sign in with Apple 撤销已跳过（没有刷新令牌）") {
			t.Fatalf("应记录跳过原因: %s", logs.String())
		}
		assertAccountDeleted(t, router, token, accountID)
	})

	t.Run("未配置时跳过", func(t *testing.T) {
		db, router, _ := openSeededAdmin(t)
		clearAppleAuthEnv(t)
		token, accountID := loginAppleAccount(t, router, "apple-user-skip-config")
		refresh := "refresh-token-must-not-appear-in-logs"
		if _, err := db.Exec(`UPDATE guest_accounts SET apple_refresh_token = ? WHERE id = ?`, refresh, accountID); err != nil {
			t.Fatal(err)
		}
		logs := captureLogs(t)

		del := postJSONAuth(t, router, "/api/account/delete", `{}`, token)
		if del.Code != http.StatusOK {
			t.Fatalf("注销苹果账号: %d %s", del.Code, del.Body.String())
		}
		got := logs.String()
		if !strings.Contains(got, "Sign in with Apple 撤销已跳过（未配置）") {
			t.Fatalf("应记录未配置跳过: %s", got)
		}
		assertNoSecretsInLogs(t, got, refresh, "")
		assertAccountDeleted(t, router, token, accountID)
	})

	t.Run("撤销成功", func(t *testing.T) {
		db, router, _ := openSeededAdmin(t)
		privateKey := configureAppleAuthEnv(t)
		refresh := "refresh-token-success-must-not-appear"
		startAppleRevokeServer(t, http.StatusOK, "")
		token, accountID := loginAppleAccount(t, router, "apple-user-revoke-ok")
		if _, err := db.Exec(`UPDATE guest_accounts SET apple_refresh_token = ? WHERE id = ?`, refresh, accountID); err != nil {
			t.Fatal(err)
		}
		logs := captureLogs(t)

		del := postJSONAuth(t, router, "/api/account/delete", `{}`, token)
		if del.Code != http.StatusOK {
			t.Fatalf("注销苹果账号: %d %s", del.Code, del.Body.String())
		}
		got := logs.String()
		if !strings.Contains(got, "Sign in with Apple 撤销成功") {
			t.Fatalf("应记录撤销成功: %s", got)
		}
		assertNoSecretsInLogs(t, got, refresh, privateKey)
		assertAccountDeleted(t, router, token, accountID)
	})

	t.Run("撤销失败仍删除本地账号", func(t *testing.T) {
		db, router, _ := openSeededAdmin(t)
		privateKey := configureAppleAuthEnv(t)
		refresh := "refresh-token-failure-must-not-appear"
		startAppleRevokeServer(t, http.StatusBadRequest, `{"error":"invalid_grant","error_description":"token revoked"}`)
		token, accountID := loginAppleAccount(t, router, "apple-user-revoke-fail")
		if _, err := db.Exec(`UPDATE guest_accounts SET apple_refresh_token = ? WHERE id = ?`, refresh, accountID); err != nil {
			t.Fatal(err)
		}
		logs := captureLogs(t)

		del := postJSONAuth(t, router, "/api/account/delete", `{}`, token)
		if del.Code != http.StatusOK {
			t.Fatalf("撤销失败仍应注销本地账号: %d %s", del.Code, del.Body.String())
		}
		got := logs.String()
		if !strings.Contains(got, "Sign in with Apple 撤销失败") || !strings.Contains(got, "HTTP 400") || !strings.Contains(got, "invalid_grant") {
			t.Fatalf("应记录失败状态和摘要: %s", got)
		}
		assertNoSecretsInLogs(t, got, refresh, privateKey)
		assertAccountDeleted(t, router, token, accountID)
	})
}

func loginAppleAccount(t *testing.T, router http.Handler, sub string) (string, string) {
	t.Helper()
	keys := startAppleTestKeys(t)
	nonce := "nonce-" + sub
	rec := postJSON(t, router, "/api/auth/apple", appleLoginBody(keys.token(t, validAppleClaims(sub, nonce, time.Now().Add(time.Hour))), nonce, "Ada"), "")
	if rec.Code != http.StatusOK {
		t.Fatalf("苹果登录: %d %s", rec.Code, rec.Body.String())
	}
	var created map[string]any
	if err := json.Unmarshal(rec.Body.Bytes(), &created); err != nil {
		t.Fatal(err)
	}
	token, _ := created["登录会话"].(string)
	accountID, _ := created["账号编号"].(string)
	if token == "" || accountID == "" {
		t.Fatalf("苹果登录字段: %s", rec.Body.String())
	}
	return token, accountID
}

func assertAccountDeleted(t *testing.T, router http.Handler, token, accountID string) {
	t.Helper()
	after := httptest.NewRequest(http.MethodGet, "/api/profile", nil)
	after.Header.Set("Authorization", "Bearer "+token)
	afterRec := httptest.NewRecorder()
	router.ServeHTTP(afterRec, after)
	if afterRec.Code != http.StatusUnauthorized {
		t.Fatalf("注销后会话应失效: %d %s", afterRec.Code, afterRec.Body.String())
	}
	if accountID == "" {
		t.Fatal("账号编号为空")
	}
}

func captureLogs(t *testing.T) *bytes.Buffer {
	t.Helper()
	var buf bytes.Buffer
	prev := log.Writer()
	log.SetOutput(&buf)
	t.Cleanup(func() { log.SetOutput(prev) })
	return &buf
}

func clearAppleAuthEnv(t *testing.T) {
	t.Helper()
	t.Setenv("YUNSHANG_APPLE_TEAM_ID", "")
	t.Setenv("YUNSHANG_APPLE_KEY_ID", "")
	t.Setenv("YUNSHANG_APPLE_PRIVATE_KEY", "")
	t.Setenv("YUNSHANG_APPLE_CLIENT_ID", "")
	t.Setenv("YUNSHANG_APPLE_BUNDLE_ID", "")
}

func configureAppleAuthEnv(t *testing.T) string {
	t.Helper()
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	der, err := x509.MarshalPKCS8PrivateKey(key)
	if err != nil {
		t.Fatal(err)
	}
	privateKey := string(pem.EncodeToMemory(&pem.Block{Type: "PRIVATE KEY", Bytes: der}))
	t.Setenv("YUNSHANG_APPLE_TEAM_ID", "TEAMIDTEST")
	t.Setenv("YUNSHANG_APPLE_KEY_ID", "KEYIDTEST")
	t.Setenv("YUNSHANG_APPLE_CLIENT_ID", defaultAppleAud)
	t.Setenv("YUNSHANG_APPLE_PRIVATE_KEY", privateKey)
	return privateKey
}

func startAppleRevokeServer(t *testing.T, status int, body string) {
	t.Helper()
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			t.Errorf("撤销请求方法: %s", r.Method)
		}
		w.WriteHeader(status)
		_, _ = w.Write([]byte(body))
	}))
	prev := appleRevokeURL
	appleRevokeURL = srv.URL
	t.Cleanup(func() {
		appleRevokeURL = prev
		srv.Close()
	})
}

func assertNoSecretsInLogs(t *testing.T, logs, refreshToken, privateKey string) {
	t.Helper()
	if refreshToken != "" && strings.Contains(logs, refreshToken) {
		t.Fatalf("日志里出现了刷新令牌")
	}
	if privateKey != "" && strings.Contains(logs, privateKey) {
		t.Fatalf("日志里出现了私钥")
	}
	if strings.Contains(logs, "BEGIN PRIVATE KEY") || strings.Contains(logs, "client_secret") {
		t.Fatalf("日志里出现了密钥材料: %s", logs)
	}
}
