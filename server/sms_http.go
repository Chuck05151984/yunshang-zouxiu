package main

import (
	"net/http"
	"time"

	"github.com/gin-gonic/gin"
)

func (a *serverApp) apiSMSSend(c *gin.Context) {
	var in smsSendInput
	if err := c.ShouldBindJSON(&in); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"提示": "请用 JSON 提交手机号"})
		return
	}
	result, err := sendSMSCode(c.Request.Context(), a.db, a.sms, in.Phone, time.Now().UTC())
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, result)
}

func (a *serverApp) apiSMSVerify(c *gin.Context) {
	var in smsVerifyInput
	if err := c.ShouldBindJSON(&in); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"提示": "请用 JSON 提交手机号和验证码"})
		return
	}
	result, err := verifySMSCode(c.Request.Context(), a.db, in.Phone, in.Code, time.Now().UTC())
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, result)
}
