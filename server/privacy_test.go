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

// 这是从 gh-pages 的 privacy/index.html 原样拷来时的摘要。正文被改过就会对不上。
const privacyPageSHA256 = "806313b2ca99ed4d80c0ee1c829899e9f2b23c5b983f677f79ebc2b2cbfa674d"

func TestPrivacyPageMatchesApprovedText(t *testing.T) {
	gin.SetMode(gin.TestMode)
	sum := sha256.Sum256(privacyPage)
	if hex.EncodeToString(sum[:]) != privacyPageSHA256 {
		t.Fatalf("隐私政策正文和已认可的版本不一致")
	}
	body := string(privacyPage)
	for _, text := range []string{
		"<title>云裳走秀隐私政策</title>",
		"更新日期：2026年12月16日",
		"运营方：王崇",
		"联系方式：17557280909",
		"当前版本使用示例验证码，不会发送真实短信。",
	} {
		if !strings.Contains(body, text) {
			t.Fatalf("隐私政策缺少 %s", text)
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
