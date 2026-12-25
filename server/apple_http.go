package main

import (
	"net/http"
	"time"

	"github.com/gin-gonic/gin"
)

func (a *serverApp) apiAppleLogin(c *gin.Context) {
	var in appleLoginInput
	if err := c.ShouldBindJSON(&in); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"提示": "请用 JSON 提交 Apple 登录凭证"})
		return
	}
	result, err := loginWithApple(c.Request.Context(), a.db, in, time.Now().UTC())
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, result)
}

func (a *serverApp) apiDeleteAccount(c *gin.Context) {
	acc, ok := a.requireGuest(c)
	if !ok {
		return
	}
	if err := deleteGuestAccount(c.Request.Context(), a.db, acc); err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"注销结果": "已注销"})
}
