package main

import (
	"net/http"
	"time"

	"github.com/gin-gonic/gin"
)

func (a *serverApp) requireGuest(c *gin.Context) (guestAccount, bool) {
	acc, err := lookupGuestAccount(c.Request.Context(), a.db, guestTokenFrom(c), time.Now().UTC())
	if err != nil {
		writeAPIError(c, err)
		return guestAccount{}, false
	}
	return acc, true
}

func (a *serverApp) optionalGuest(c *gin.Context) (guestAccount, bool) {
	token := guestTokenFrom(c)
	if token == "" {
		return guestAccount{}, false
	}
	acc, err := lookupGuestAccount(c.Request.Context(), a.db, token, time.Now().UTC())
	if err != nil {
		return guestAccount{}, false
	}
	return acc, true
}

func (a *serverApp) apiGetProfile(c *gin.Context) {
	acc, ok := a.requireGuest(c)
	if !ok {
		return
	}
	profile, err := ensureAccountProfile(c.Request.Context(), a.db, acc.ID, time.Now().UTC())
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, profile)
}

func (a *serverApp) apiUpdateProfile(c *gin.Context) {
	acc, ok := a.requireGuest(c)
	if !ok {
		return
	}
	var in profileUpdateInput
	if err := c.ShouldBindJSON(&in); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"提示": "请用 JSON 提交昵称"})
		return
	}
	profile, err := updateAccountNickname(c.Request.Context(), a.db, acc.ID, in.Nickname, time.Now().UTC())
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, profile)
}
