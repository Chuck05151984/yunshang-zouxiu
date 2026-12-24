package main

import (
	"io"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"strings"

	"github.com/gin-gonic/gin"
)

func (a *serverApp) mountAPI(router *gin.Engine) {
	router.GET("/api/looks", a.apiLooks)
	router.GET("/api/looks/:id", a.apiLook)
	router.POST("/api/orders", a.apiCreateOrder)
	router.GET("/api/orders/mine", a.apiMyOrders)
	router.GET("/api/orders/:id", a.apiOrder)
	router.GET("/api/delivery/:id", a.apiDeliveryFile)
	router.GET("/api/buddy-groups", a.apiBuddyGroups)
	router.GET("/api/buddy-groups/:id", a.apiBuddyGroup)
	router.POST("/api/buddy-groups", a.apiCreateBuddyGroup)
	router.POST("/api/buddy-groups/:id/join", a.apiJoinBuddyGroup)
	router.POST("/api/buddy-groups/:id/leave", a.apiLeaveBuddyGroup)
	router.POST("/api/auth/sms/send", a.apiSMSSend)
	router.POST("/api/auth/sms/verify", a.apiSMSVerify)
	router.POST("/api/auth/apple", a.apiAppleLogin)
	router.GET("/api/profile", a.apiGetProfile)
	router.PUT("/api/profile", a.apiUpdateProfile)
	router.POST("/api/account/delete", a.apiDeleteAccount)
	router.GET("/api/partner-places", a.apiPartnerPlaces)
	router.GET("/api/partner-places/:id", a.apiPartnerPlace)
	router.GET("/api/partner-photos/:id", a.apiPartnerPhoto)
}

func (a *serverApp) apiLooks(c *gin.Context) {
	category := strings.TrimSpace(c.Query("分类"))
	if category == "" {
		category = strings.TrimSpace(c.Query("category"))
	}
	if category != "" && category != "全部" && !homeLookCategories[category] {
		c.JSON(http.StatusBadRequest, gin.H{"提示": homeLookCategoryHint})
		return
	}
	looks, err := listAPILooks(c.Request.Context(), a.db, category)
	if err != nil {
		log.Printf("读取造型失败: %v", err)
		c.JSON(http.StatusInternalServerError, gin.H{"提示": "暂时读不到造型"})
		return
	}
	c.JSON(http.StatusOK, looks)
}

func (a *serverApp) apiLook(c *gin.Context) {
	look, err := getAPILook(c.Request.Context(), a.db, c.Param("id"))
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, look)
}

func (a *serverApp) apiCreateOrder(c *gin.Context) {
	var in orderCreateInput
	if err := c.ShouldBindJSON(&in); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"提示": "请用 JSON 提交预约"})
		return
	}
	if acc, ok := a.optionalGuest(c); ok {
		in.AccountID = acc.ID
	}
	order, err := createBookingOrder(c.Request.Context(), a.db, in)
	if err != nil {
		writeAPIError(c, err)
		return
	}
	order, err = loadOrder(c.Request.Context(), a.db, order.ID, "/api/delivery/")
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, order)
}

func (a *serverApp) apiMyOrders(c *gin.Context) {
	if acc, ok := a.optionalGuest(c); ok {
		orders, err := listOrdersForAccount(c.Request.Context(), a.db, acc, "/api/delivery/")
		if err != nil {
			writeAPIError(c, err)
			return
		}
		c.JSON(http.StatusOK, orders)
		return
	}
	phone := strings.TrimSpace(c.Query("phone"))
	if phone == "" {
		phone = strings.TrimSpace(c.Query("手机号"))
	}
	orders, err := listOrdersByPhone(c.Request.Context(), a.db, phone, "/api/delivery/")
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, orders)
}

func (a *serverApp) apiOrder(c *gin.Context) {
	order, err := loadOrder(c.Request.Context(), a.db, c.Param("id"), "/api/delivery/")
	if err != nil {
		writeAPIError(c, err)
		return
	}
	if acc, ok := a.optionalGuest(c); ok {
		if !orderBelongsToAccount(order, acc) {
			c.JSON(http.StatusNotFound, gin.H{"提示": "没有这笔订单"})
			return
		}
		c.JSON(http.StatusOK, order)
		return
	}
	phone := strings.TrimSpace(c.Query("phone"))
	if phone == "" {
		phone = strings.TrimSpace(c.Query("手机号"))
	}
	if !phonePattern.MatchString(phone) {
		c.JSON(http.StatusBadRequest, gin.H{"提示": "请填写正确的手机号"})
		return
	}
	if order.GuestPhone != phone || (order.GuestAccountID != "" && order.GuestAccountID != phone) {
		c.JSON(http.StatusNotFound, gin.H{"提示": "没有这笔订单"})
		return
	}
	c.JSON(http.StatusOK, order)
}

func (a *serverApp) apiDeliveryFile(c *gin.Context) {
	phone := strings.TrimSpace(c.Query("phone"))
	if phone == "" {
		phone = strings.TrimSpace(c.Query("手机号"))
	}
	path, _, ownerPhone, ownerAccount, err := deliveryFilePath(c.Request.Context(), a.db, a.storage, c.Param("id"))
	if err != nil {
		writeAPIError(c, err)
		return
	}
	adminOK := a.sessions.valid(tokenFrom(c))
	if !adminOK {
		allowed := false
		if guestTokenFrom(c) == "" {
			if session := strings.TrimSpace(c.Query("session")); session != "" {
				c.Request.Header.Set("Authorization", "Bearer "+session)
			}
		}
		if acc, ok := a.optionalGuest(c); ok {
			allowed = ownerAccount == acc.ID || (ownerAccount == "" && acc.Phone != "" && ownerPhone == acc.Phone)
		}
		if !allowed && phonePattern.MatchString(phone) && phone == ownerPhone && (ownerAccount == "" || ownerAccount == phone) {
			allowed = true
		}
		if !allowed {
			c.JSON(http.StatusNotFound, gin.H{"提示": "找不到这份成片"})
			return
		}
	}
	a.serveStoredFile(c, path)
}

func (a *serverApp) serveStoredFile(c *gin.Context, path string) {
	file, err := os.Open(path)
	if err != nil {
		if os.IsNotExist(err) {
			c.JSON(http.StatusNotFound, gin.H{"提示": "找不到这份成片"})
			return
		}
		writeAPIError(c, err)
		return
	}
	defer file.Close()
	info, err := file.Stat()
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.Header("Content-Type", contentTypeForDelivery(path))
	c.Header("X-Content-Type-Options", "nosniff")
	c.Header("Cache-Control", "private, max-age=3600")
	http.ServeContent(c.Writer, c.Request, filepath.Base(path), info.ModTime(), file)
}

func readUploadedFile(c *gin.Context, field string, limit int) ([]byte, error) {
	file, _, err := c.Request.FormFile(field)
	if err != nil {
		return nil, err
	}
	defer file.Close()
	data, err := io.ReadAll(io.LimitReader(file, int64(limit)+1))
	if err != nil {
		return nil, err
	}
	if len(data) > limit {
		return nil, errHint(http.StatusBadRequest, "文件过大")
	}
	return data, nil
}
