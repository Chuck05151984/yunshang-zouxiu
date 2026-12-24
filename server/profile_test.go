package main

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
)

func TestSMSVerifyCreatesGuestProfile(t *testing.T) {
	gin.SetMode(gin.TestMode)
	_, router, _ := openSeededAdmin(t)
	t.Setenv("SMS_DEV_ECHO", "1")

	review := postJSON(t, router, "/api/auth/sms/verify", `{"手机号":"13800138000","验证码":"123456"}`, "")
	if review.Code != http.StatusOK {
		t.Fatalf("审核账号登录: %d %s", review.Code, review.Body.String())
	}
	var first map[string]any
	if err := json.Unmarshal(review.Body.Bytes(), &first); err != nil {
		t.Fatal(err)
	}
	if first["昵称"] != "林晚" || first["脱敏手机号"] != "138****8000" || first["是否新用户"] != true {
		t.Fatalf("审核账号首次建号: %s", review.Body.String())
	}
	if first["登录会话"] == "" || first["手机号"] != "13800138000" {
		t.Fatalf("审核账号登录字段缺失: %s", review.Body.String())
	}

	again := postJSON(t, router, "/api/auth/sms/verify", `{"手机号":"13800138000","验证码":"123456"}`, "")
	var second map[string]any
	if err := json.Unmarshal(again.Body.Bytes(), &second); err != nil {
		t.Fatal(err)
	}
	if second["是否新用户"] != false || second["昵称"] != "林晚" {
		t.Fatalf("审核账号再次登录: %s", again.Body.String())
	}

	send := postJSON(t, router, "/api/auth/sms/send", `{"手机号":"17557280909"}`, "")
	if send.Code != http.StatusOK {
		t.Fatalf("发送验证码: %d %s", send.Code, send.Body.String())
	}
	var sent map[string]any
	if err := json.Unmarshal(send.Body.Bytes(), &sent); err != nil {
		t.Fatal(err)
	}
	hint, _ := sent["测试提示"].(string)
	code := strings.TrimPrefix(hint, "当前是测试模式，验证码 ")
	created := postJSON(t, router, "/api/auth/sms/verify", `{"手机号":"17557280909","验证码":"`+code+`"}`, "")
	if created.Code != http.StatusOK {
		t.Fatalf("新手机号登录: %d %s", created.Code, created.Body.String())
	}
	var body map[string]any
	if err := json.Unmarshal(created.Body.Bytes(), &body); err != nil {
		t.Fatal(err)
	}
	if body["昵称"] != "云裳客0909" || body["脱敏手机号"] != "175****0909" || body["是否新用户"] != true {
		t.Fatalf("新用户默认资料: %s", created.Body.String())
	}
}

func TestProfileGetAndUpdate(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db, router, _ := openSeededAdmin(t)

	bare := httptest.NewRecorder()
	router.ServeHTTP(bare, httptest.NewRequest(http.MethodGet, "/api/profile", nil))
	if bare.Code != http.StatusUnauthorized || !strings.Contains(bare.Body.String(), "请先登录") {
		t.Fatalf("未登录读取资料: %d %s", bare.Code, bare.Body.String())
	}

	login := postJSON(t, router, "/api/auth/sms/verify", `{"手机号":"13800138000","验证码":"123456"}`, "")
	var session map[string]any
	if err := json.Unmarshal(login.Body.Bytes(), &session); err != nil {
		t.Fatal(err)
	}
	token, _ := session["登录会话"].(string)
	if token == "" {
		t.Fatalf("缺少登录会话: %s", login.Body.String())
	}

	get := httptest.NewRequest(http.MethodGet, "/api/profile", nil)
	get.Header.Set("Authorization", "Bearer "+token)
	getRec := httptest.NewRecorder()
	router.ServeHTTP(getRec, get)
	if getRec.Code != http.StatusOK || !strings.Contains(getRec.Body.String(), `"昵称":"林晚"`) || !strings.Contains(getRec.Body.String(), `"脱敏手机号":"138****8000"`) {
		t.Fatalf("读取资料: %d %s", getRec.Code, getRec.Body.String())
	}

	bad := putJSON(t, router, "/api/profile", `{"昵称":"   "}`, token)
	if bad.Code != http.StatusBadRequest || !strings.Contains(bad.Body.String(), "昵称请填 1 到 20 个字") {
		t.Fatalf("空昵称: %d %s", bad.Code, bad.Body.String())
	}
	tooLong := putJSON(t, router, "/api/profile", `{"昵称":"一二三四五六七八九十一二三四五六七八九十多"}`, token)
	if tooLong.Code != http.StatusBadRequest || !strings.Contains(tooLong.Body.String(), "昵称请填 1 到 20 个字") {
		t.Fatalf("超长昵称: %d %s", tooLong.Code, tooLong.Body.String())
	}

	updated := putJSONHeader(t, router, "/api/profile", `{"昵称":"  晚舟  "}`, "登录会话", token)
	if updated.Code != http.StatusOK || !strings.Contains(updated.Body.String(), `"昵称":"晚舟"`) {
		t.Fatalf("更新昵称: %d %s", updated.Code, updated.Body.String())
	}

	again := httptest.NewRequest(http.MethodGet, "/api/profile", nil)
	again.Header.Set("登录会话", token)
	againRec := httptest.NewRecorder()
	router.ServeHTTP(againRec, again)
	if againRec.Code != http.StatusOK || !strings.Contains(againRec.Body.String(), `"昵称":"晚舟"`) {
		t.Fatalf("更新后读取: %d %s", againRec.Code, againRec.Body.String())
	}

	if _, err := db.Exec(`DELETE FROM guest_profiles WHERE phone = '13800138000'`); err != nil {
		t.Fatal(err)
	}
	if _, err := db.Exec(`DELETE FROM guest_accounts WHERE id = '13800138000'`); err != nil {
		t.Fatal(err)
	}
	repair := httptest.NewRequest(http.MethodGet, "/api/profile", nil)
	repair.Header.Set("Authorization", "Bearer "+token)
	repairRec := httptest.NewRecorder()
	router.ServeHTTP(repairRec, repair)
	if repairRec.Code != http.StatusOK || !strings.Contains(repairRec.Body.String(), `"昵称":"林晚"`) {
		t.Fatalf("老会话补建资料: %d %s", repairRec.Code, repairRec.Body.String())
	}

	invalid := httptest.NewRequest(http.MethodGet, "/api/profile", nil)
	invalid.Header.Set("Authorization", "Bearer not-a-session")
	invalidRec := httptest.NewRecorder()
	router.ServeHTTP(invalidRec, invalid)
	if invalidRec.Code != http.StatusUnauthorized || !strings.Contains(invalidRec.Body.String(), "请先登录") {
		t.Fatalf("无效会话: %d %s", invalidRec.Code, invalidRec.Body.String())
	}
}

func putJSON(t *testing.T, router http.Handler, path, body, token string) *httptest.ResponseRecorder {
	t.Helper()
	return putJSONHeader(t, router, path, body, "Authorization", "Bearer "+token)
}

func putJSONHeader(t *testing.T, router http.Handler, path, body, header, value string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodPut, path, strings.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	if value != "" {
		req.Header.Set(header, value)
	}
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	return rec
}
