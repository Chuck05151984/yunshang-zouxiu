package main

import (
	"net/http"
	"time"

	"github.com/gin-gonic/gin"
)

func (a *serverApp) requireGuest(c *gin.Context) (string, bool) {
	phone, err := lookupGuestPhone(c.Request.Context(), a.db, guestTokenFrom(c), time.Now().UTC())
	if err != nil {
		writeAPIError(c, err)
		return "", false
	}
	return phone, true
}

func (a *serverApp) apiGetProfile(c *gin.Context) {
	phone, ok := a.requireGuest(c)
	if !ok {
		return
	}
	profile, _, err := ensureGuestProfile(c.Request.Context(), a.db, phone, time.Now().UTC())
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, profile)
}

func (a *serverApp) apiUpdateProfile(c *gin.Context) {
	phone, ok := a.requireGuest(c)
	if !ok {
		return
	}
	var in profileUpdateInput
	if err := c.ShouldBindJSON(&in); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"提示": "请用 JSON 提交昵称"})
		return
	}
	profile, err := updateGuestNickname(c.Request.Context(), a.db, phone, in.Nickname, time.Now().UTC())
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, profile)
}
