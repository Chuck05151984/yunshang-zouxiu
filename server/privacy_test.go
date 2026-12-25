package main

import (
	"crypto/sha256"
	"encoding/hex"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
)

// 中文隐私政策 v1.1 的摘要。正文被改过就会对不上。
const privacyPageSHA256 = "3bd606dc891c74abbde466200b37ad4a9b4e69b297a278fda94b5491210aabd1"

// 英文隐私政策 v1.1 的摘要。正文被改过就会对不上。
const privacyPageENSHA256 = "818cd622ce9f39aa4f271a93ac8847359a6f70ddd7d36e4017366a7dea70f69e"

func TestPrivacyPageMatchesApprovedText(t *testing.T) {
	gin.SetMode(gin.TestMode)
	sum := sha256.Sum256(privacyPage)
	if hex.EncodeToString(sum[:]) != privacyPageSHA256 {
		t.Fatalf("隐私政策正文和已认可的版本不一致")
	}
	body := string(privacyPage)
	for _, text := range []string{
		"<title>云裳走秀隐私政策</title>",
		"更新日期：2026年12月25日",
		"运营方：王崇",
		"联系方式：17557280909",
		"验证码由阿里云短信发送到你的手机。",
		"通过 Apple 登录",
		"href=\"/privacy/en\"",
		">English</a>",
	} {
		if !strings.Contains(body, text) {
			t.Fatalf("隐私政策缺少 %s", text)
		}
	}
	for _, stale := range []string{
		"更新日期：2026年12月16日",
		"当前版本使用示例验证码，不会发送真实短信。",
		"当前版本不会把上述信息上传到服务器",
	} {
		if strings.Contains(body, stale) {
			t.Fatalf("隐私政策仍含过期表述 %s", stale)
		}
	}

	_, router, _ := openAdmin(t)
	for _, path := range []string{"/privacy", "/privacy/", "/privacy/index.html"} {
		req := httptest.NewRequest(http.MethodGet, path, nil)
		rec := httptest.NewRecorder()
		router.ServeHTTP(rec, req)
		if rec.Code != http.StatusOK {
			t.Fatalf("%s 状态码 %d", path, rec.Code)
		}
		if rec.Body.String() != body {
			t.Fatalf("%s 返回的正文和文件不一致", path)
		}
		if got := rec.Header().Get("Content-Type"); !strings.HasPrefix(got, "text/html") {
			t.Fatalf("%s 的类型是 %s", path, got)
		}
	}
}

func TestEnglishPrivacyPageMatchesApprovedText(t *testing.T) {
	gin.SetMode(gin.TestMode)
	sum := sha256.Sum256(privacyPageEN)
	if hex.EncodeToString(sum[:]) != privacyPageENSHA256 {
		t.Fatalf("英文隐私政策正文和已认可的版本不一致")
	}
	body := string(privacyPageEN)
	for _, text := range []string{
		"<title>Yunshang Runway Privacy Policy</title>",
		"Last updated: December 25, 2026",
		"Yunshang Runway Privacy Policy",
		"1. Information We Use",
		"2. Device Permissions",
		"3. How Information Is Stored and Shared",
		"4. Account Deletion and Revoking Sign in with Apple",
		"5. Children",
		"6. Changes to This Policy",
		"7. Contact Us",
		"Operator: 王崇 (Chong Wang)",
		"Contact: 17557280909",
		"Alibaba Cloud SMS",
		"href=\"/privacy/\"",
		">中文</a>",
		"The app does not send your email address to our server, and our server does not store it.",
		"Booking and Photo Buddy records that were stored on our server for a booking you made are not removed automatically by account deletion.",
	} {
		if !strings.Contains(body, text) {
			t.Fatalf("英文隐私政策缺少 %s", text)
		}
	}

	_, router, _ := openAdmin(t)
	for _, path := range []string{"/privacy/en", "/privacy/en/"} {
		req := httptest.NewRequest(http.MethodGet, path, nil)
		rec := httptest.NewRecorder()
		router.ServeHTTP(rec, req)
		if rec.Code != http.StatusOK {
			t.Fatalf("%s 状态码 %d", path, rec.Code)
		}
		if rec.Body.String() != body {
			t.Fatalf("%s 返回的正文和文件不一致", path)
		}
		if got := rec.Header().Get("Content-Type"); !strings.HasPrefix(got, "text/html") {
			t.Fatalf("%s 的类型是 %s", path, got)
		}
	}
}
