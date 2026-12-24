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

func TestAliyunSMSProviderDefaultAndDypnsParams(t *testing.T) {
	t.Setenv("ALIYUN_SMS_PROVIDER", "")
	t.Setenv("ALIYUN_SMS_TEMPLATE_MIN", "")
	cfg := loadAliyunSMSConfig()
	if cfg.Provider != aliyunSMSProviderDysms || cfg.TemplateMin != "5" {
		t.Fatalf("默认通道不对: %+v", cfg)
	}
	if cfg.endpoint() != aliyunDysmsEndpoint {
		t.Fatalf("默认地址不对: %s", cfg.endpoint())
	}

	t.Setenv("ALIYUN_SMS_PROVIDER", "dypnsapi")
	t.Setenv("ALIYUN_SMS_TEMPLATE_MIN", "5")
	t.Setenv("ALIYUN_SMS_ACCESS_KEY_ID", "testid")
	t.Setenv("ALIYUN_SMS_ACCESS_KEY_SECRET", "testsecret")
	t.Setenv("ALIYUN_SMS_SIGN_NAME", "赠送签名")
	t.Setenv("ALIYUN_SMS_TEMPLATE_CODE", "100001")
	cfg = loadAliyunSMSConfig()
	if cfg.Provider != aliyunSMSProviderDypns || cfg.endpoint() != aliyunDypnsEndpoint {
		t.Fatalf("短信认证通道不对: %+v %s", cfg, cfg.endpoint())
	}

	now := time.Date(2026, 12, 21, 0, 0, 0, 0, time.UTC)
	params, err := buildAliyunSMSParams(cfg, "13900001111", "654321", "nonce-1", now)
	if err != nil {
		t.Fatal(err)
	}
	if params["Action"] != "SendSmsVerifyCode" || params["Version"] != "2017-05-25" {
		t.Fatalf("短信认证动作不对: %+v", params)
	}
	if params["PhoneNumber"] != "13900001111" || params["SignName"] != "赠送签名" || params["TemplateCode"] != "100001" {
		t.Fatalf("短信认证业务参数不对: %+v", params)
	}
	if params["TemplateParam"] != `{"code":"654321","min":"5"}` {
		t.Fatalf("模板参数不对: %s", params["TemplateParam"])
	}
	if _, ok := params["PhoneNumbers"]; ok {
		t.Fatalf("短信认证不应带传统短信字段: %+v", params)
	}
	sig := aliyunRPCSignature(http.MethodGet, params, cfg.AccessKeySecret)
	if sig == "" || strings.Contains(sig, "testsecret") {
		t.Fatalf("短信认证签名异常: %s", sig)
	}
	params["Signature"] = sig
	query := aliyunCanonicalQuery(params)
	if !strings.Contains(query, "Action=SendSmsVerifyCode") || !strings.Contains(query, "PhoneNumber=13900001111") {
		t.Fatalf("签名查询串缺少关键参数: %s", query)
	}

	t.Setenv("ALIYUN_SMS_TEMPLATE_MIN", "10")
	cfg = loadAliyunSMSConfig()
	params, err = buildAliyunSMSParams(cfg, "13900001111", "654321", "nonce-1", now)
	if err != nil {
		t.Fatal(err)
	}
	if params["TemplateParam"] != `{"code":"654321","min":"10"}` {
		t.Fatalf("自定义分钟数不对: %s", params["TemplateParam"])
	}
}

func TestAliyunDysmsParamsStayCompatible(t *testing.T) {
	cfg := aliyunSMSConfig{
		Provider: aliyunSMSProviderDysms, AccessKeyID: "testid", AccessKeySecret: "testsecret",
		SignName: "云裳走秀", TemplateCode: "SMS_123", TemplateMin: "5",
	}
	params, err := buildAliyunSMSParams(cfg, "13900001111", "654321", "nonce-1", time.Date(2026, 12, 21, 0, 0, 0, 0, time.UTC))
	if err != nil {
		t.Fatal(err)
	}
	if params["Action"] != "SendSms" || params["PhoneNumbers"] != "13900001111" || params["TemplateParam"] != `{"code":"654321"}` {
		t.Fatalf("传统短信参数被改动: %+v", params)
	}
}

func TestParseAliyunSMSResponse(t *testing.T) {
	if err := parseAliyunSMSResponse([]byte(`{"Code":"OK","Message":"成功","Success":true}`)); err != nil {
		t.Fatalf("成功响应: %v", err)
	}
	if err := parseAliyunSMSResponse([]byte(`{"Code":"OK","Message":"OK"}`)); err != nil {
		t.Fatalf("传统短信成功响应: %v", err)
	}
	if err := parseAliyunSMSResponse([]byte(`{"Code":"isv.BUSINESS_LIMIT_CONTROL","Message":"触发号码天级流控","Success":false}`)); err == nil {
		t.Fatal("失败响应应报错")
	}
	if err := parseAliyunSMSResponse([]byte(`not-json`)); err == nil {
		t.Fatal("无法解析的响应应报错")
	}
}

func TestAliyunDypnsSendUsesMockServer(t *testing.T) {
	var gotQuery string
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		gotQuery = r.URL.RawQuery
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write([]byte(`{"Code":"OK","Message":"成功","Success":true,"Model":{"BizId":"demo"}}`))
	}))
	t.Cleanup(server.Close)

	client := newAliyunSMSClient(aliyunSMSConfig{
		Provider: aliyunSMSProviderDypns, AccessKeyID: "testid", AccessKeySecret: "testsecret",
		SignName: "赠送签名", TemplateCode: "100001", TemplateMin: "5",
	})
	client.endpoint = server.URL + "/"
	client.nonce = func() (string, error) { return "fixed-nonce", nil }
	client.now = func() time.Time { return time.Date(2026, 12, 21, 0, 0, 0, 0, time.UTC) }
	if err := client.Send("13900001111", "654321"); err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(gotQuery, "Action=SendSmsVerifyCode") || !strings.Contains(gotQuery, "PhoneNumber=13900001111") {
		t.Fatalf("模拟请求参数不对: %s", gotQuery)
	}
	if !strings.Contains(gotQuery, "Signature=") {
		t.Fatalf("模拟请求缺少签名: %s", gotQuery)
	}
	if strings.Contains(gotQuery, "testsecret") {
		t.Fatalf("请求串不应出现密钥: %s", gotQuery)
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
