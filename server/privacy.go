package main

import (
	_ "embed"
	"net/http"

	"github.com/gin-gonic/gin"
)

// 中文隐私政策公开地址是 https://yszx8.cn/privacy/ 。
// 英文隐私政策公开地址是 https://yszx8.cn/privacy/en 。
//
//go:embed privacy/index.html
var privacyPage []byte

//go:embed privacy/en/index.html
var privacyPageEN []byte

func (a *serverApp) privacy(c *gin.Context) {
	servePrivacyPage(c, privacyPage)
}

func (a *serverApp) privacyEN(c *gin.Context) {
	servePrivacyPage(c, privacyPageEN)
}

func servePrivacyPage(c *gin.Context, page []byte) {
	c.Header("X-Content-Type-Options", "nosniff")
	c.Header("Cache-Control", "public, max-age=300")
	c.Data(http.StatusOK, "text/html; charset=utf-8", page)
}
