package main

import (
	_ "embed"
	"net/http"

	"github.com/gin-gonic/gin"
)

// privacy/index.html 与 gh-pages 分支上的 privacy/index.html 是同一份。
// 正文不要改。公开地址是 https://yszx8.cn/privacy/ 。
//
//go:embed privacy/index.html
var privacyPage []byte

func (a *serverApp) privacy(c *gin.Context) {
	c.Header("X-Content-Type-Options", "nosniff")
	c.Header("Cache-Control", "public, max-age=300")
	c.Data(http.StatusOK, "text/html; charset=utf-8", privacyPage)
}
