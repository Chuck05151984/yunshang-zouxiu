package main

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
)

func TestSMSSendRateLimitVerifyAndReviewAccount(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db, router, _ := openSeededAdmin(t)
	t.Setenv("SMS_DEV_ECHO", "1")
	t.Setenv("ALIYUN_SMS_ACCESS_KEY_ID", "")
	t.Setenv("ALIYUN_SMS_ACCESS_KEY_SECRET", "")
	t.Setenv("ALIYUN_SMS_SIGN_NAME", "")
	t.Setenv("ALIYUN_SMS_TEMPLATE_CODE", "")

	bad := postJSON(t, router, "/api/auth/sms/send", `{"手机号":"123"}`, "")
	if bad.Code != http.StatusBadRequest || !strings.Contains(bad.Body.String(), "请填写正确的手机号") {
		t.Fatalf("错误手机号: %d %s", bad.Code, bad.Body.String())
	}

	send := postJSON(t, router, "/api/auth/sms/send", `{"手机号":"13900007777"}`, "")
	if send.Code != http.StatusOK || !strings.Contains(send.Body.String(), "测试提示") {
		t.Fatalf("测试模式发送: %d %s", send.Code, send.Body.String())
	}
	var sent map[string]any
	if err := json.Unmarshal(send.Body.Bytes(), &sent); err != nil {
		t.Fatal(err)
	}
	hint, _ := sent["测试提示"].(string)
	code := strings.TrimPrefix(hint, "当前是测试模式，验证码 ")
	if len(code) != 6 {
		t.Fatalf("测试验证码: %s", hint)
	}

	again := postJSON(t, router, "/api/auth/sms/send", `{"手机号":"13900007777"}`, "")
	if again.Code != http.StatusTooManyRequests || !strings.Contains(again.Body.String(), "60 秒内只能发送一次") {
		t.Fatalf("60 秒限流: %d %s", again.Code, again.Body.String())
	}

	wrong := postJSON(t, router, "/api/auth/sms/verify", `{"手机号":"13900007777","验证码":"000000"}`, "")
	if wrong.Code != http.StatusBadRequest || !strings.Contains(wrong.Body.String(), "验证码不正确") {
		t.Fatalf("错误验证码: %d %s", wrong.Code, wrong.Body.String())
	}

	ok := postJSON(t, router, "/api/auth/sms/verify", `{"手机号":"13900007777","验证码":"`+code+`"}`, "")
	if ok.Code != http.StatusOK || !strings.Contains(ok.Body.String(), "登录会话") || !strings.Contains(ok.Body.String(), "13900007777") {
		t.Fatalf("验证成功: %d %s", ok.Code, ok.Body.String())
	}
	reuse := postJSON(t, router, "/api/auth/sms/verify", `{"手机号":"13900007777","验证码":"`+code+`"}`, "")
	if reuse.Code != http.StatusBadRequest || !strings.Contains(reuse.Body.String(), "验证码已使用") {
		t.Fatalf("验证码应单次消费: %d %s", reuse.Code, reuse.Body.String())
	}

	reviewSend := postJSON(t, router, "/api/auth/sms/send", `{"手机号":"13800138000"}`, "")
	if reviewSend.Code != http.StatusOK {
		t.Fatalf("审核账号发送: %d %s", reviewSend.Code, reviewSend.Body.String())
	}
	review := postJSON(t, router, "/api/auth/sms/verify", `{"手机号":"13800138000","验证码":"123456"}`, "")
	if review.Code != http.StatusOK || !strings.Contains(review.Body.String(), `"手机号":"13800138000"`) {
		t.Fatalf("审核账号登录: %d %s", review.Code, review.Body.String())
	}
	reviewAgain := postJSON(t, router, "/api/auth/sms/verify", `{"手机号":"13800138000","验证码":"123456"}`, "")
	if reviewAgain.Code != http.StatusOK {
		t.Fatalf("审核账号应始终可登录: %d %s", reviewAgain.Code, reviewAgain.Body.String())
	}

	now := time.Now().UTC()
	for i := 0; i < smsDailyLimit; i++ {
		if err := storeSMSCode(context.Background(), db, "13900008888", "111111", now.Add(-time.Duration(i+2)*time.Minute)); err != nil {
			t.Fatal(err)
		}
	}
	daily := postJSON(t, router, "/api/auth/sms/send", `{"手机号":"13900008888"}`, "")
	if daily.Code != http.StatusTooManyRequests || !strings.Contains(daily.Body.String(), "24 小时内发送次数已达上限") {
		t.Fatalf("每日上限: %d %s", daily.Code, daily.Body.String())
	}

	t.Setenv("SMS_DEV_ECHO", "")
	hidden := postJSON(t, router, "/api/auth/sms/send", `{"手机号":"13900009999"}`, "")
	if hidden.Code != http.StatusOK || strings.Contains(hidden.Body.String(), "测试提示") || strings.Contains(hidden.Body.String(), "验证码 ") {
		t.Fatalf("生产模式不应泄露验证码: %d %s", hidden.Code, hidden.Body.String())
	}
}

func TestSMSBruteForceLock(t *testing.T) {
	gin.SetMode(gin.TestMode)
	_, router, _ := openSeededAdmin(t)
	t.Setenv("SMS_DEV_ECHO", "1")
	send := postJSON(t, router, "/api/auth/sms/send", `{"手机号":"13900001212"}`, "")
	if send.Code != http.StatusOK {
		t.Fatalf("发送: %d %s", send.Code, send.Body.String())
	}
	var last *httptest.ResponseRecorder
	for i := 0; i < smsMaxAttempts; i++ {
		last = postJSON(t, router, "/api/auth/sms/verify", `{"手机号":"13900001212","验证码":"000000"}`, "")
	}
	if last.Code != http.StatusBadRequest || !strings.Contains(last.Body.String(), "尝试次数过多") {
		t.Fatalf("防暴力: %d %s", last.Code, last.Body.String())
	}
}

func TestAliyunRPCSignatureStable(t *testing.T) {
	params := map[string]string{
		"AccessKeyId":      "testid",
		"Action":           "SendSms",
		"Format":           "JSON",
		"SignatureMethod":  "HMAC-SHA1",
		"SignatureNonce":   "nonce",
		"SignatureVersion": "1.0",
		"Timestamp":        "2026-12-21T00:00:00Z",
		"Version":          "2017-05-25",
	}
	sig := aliyunRPCSignature(http.MethodGet, params, "testsecret")
	if sig == "" || strings.Contains(sig, "testsecret") {
		t.Fatalf("签名异常: %s", sig)
	}
	again := aliyunRPCSignature(http.MethodGet, params, "testsecret")
	if sig != again {
		t.Fatalf("签名不稳定")
	}
}

func TestHealthPrivacyAndLooksStayUp(t *testing.T) {
	gin.SetMode(gin.TestMode)
	_, router, _ := openSeededAdmin(t)
	for _, path := range []string{"/health", "/privacy/", "/api/looks"} {
		rec := httptest.NewRecorder()
		router.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, path, nil))
		if rec.Code != http.StatusOK {
			t.Fatalf("%s: %d %s", path, rec.Code, rec.Body.String())
		}
	}
}
