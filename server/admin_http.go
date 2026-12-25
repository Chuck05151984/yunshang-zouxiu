package main

import (
	"database/sql"
	"errors"
	"io"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"strings"

	"github.com/gin-gonic/gin"
)

type serverApp struct {
	db       *sql.DB
	storage  string
	sessions *sessions
	auth     adminCredentials
	sms      smsSender
}

func newApp(db *sql.DB, storageDir string, auth adminCredentials) *serverApp {
	app := &serverApp{db: db, storage: storageDir, sessions: newSessions(), auth: auth}
	if cfg := loadAliyunSMSConfig(); cfg.ready() {
		app.sms = newAliyunSMSClient(cfg)
	}
	return app
}

func newRouterAt(db *sql.DB, storageDir string) *gin.Engine {
	return newRouterWithAuth(db, storageDir, loadAdminCredentials())
}

func newRouterWithAuth(db *sql.DB, storageDir string, auth adminCredentials) *gin.Engine {
	if storageDir == "" {
		dir, err := os.MkdirTemp("", "yunshang-admin-")
		if err != nil {
			panic(err)
		}
		storageDir = dir
	}
	return newApp(db, storageDir, auth).router()
}

func (a *serverApp) router() *gin.Engine {
	router := gin.New()
	router.Use(gin.Recovery())
	_ = router.SetTrustedProxies(nil)
	router.GET("/health", health(a.db))
	router.GET(homeLooksPath, homeLooks(a.db))
	router.GET("/privacy", a.privacy)
	router.GET("/privacy/", a.privacy)
	router.GET("/privacy/index.html", a.privacy)
	router.GET("/privacy/en", a.privacyEN)
	router.GET("/privacy/en/", a.privacyEN)
	a.mountAPI(router)

	a.mountAdmin(router, true)
	a.mountAdmin(router, false)
	return router
}

func (a *serverApp) mountAdmin(router *gin.Engine, english bool) {
	if english {
		router.GET("/admin/static/admin.css", a.adminCSS)
		router.GET("/admin/login", a.loginPage)
		router.POST("/admin/login", a.login)
		router.POST("/admin/logout", a.logout)

		api := router.Group("/admin", a.requireAPI)
		api.GET("/rental-shops", a.listShopsAPI)
		api.POST("/rental-shops", a.createShopAPI)
		api.GET("/rental-shops/:id/garments", a.listGarmentsAPI)
		api.POST("/rental-shops/:id/garments", a.createGarmentAPI)
		api.GET("/garment-photos/:id", a.garmentPhoto)
		api.GET("/delivery/:id", a.adminDeliveryFile)
		api.GET("/partner-places", a.listPartnersAPI)
		api.POST("/partner-places", a.createPartnerAPI)
		api.GET("/partner-places/:id", a.getPartnerAPI)
		api.PUT("/partner-places/:id", a.updatePartnerAPI)
		api.POST("/partner-places/:id/status", a.setPartnerStatusAPI)
		api.GET("/partner-photos/:id", a.adminPartnerPhoto)

		pages := router.Group("/admin", a.requirePage)
		pages.GET("", a.shopPage)
		pages.GET("/shops/:id", a.shopPage)
		pages.POST("/shops", a.createShopPage)
		pages.POST("/shops/:id/garments", a.createGarmentPage)
		pages.GET("/orders", a.ordersPage)
		pages.GET("/orders/:id", a.orderDetailPage)
		pages.POST("/orders/:id/schedule", a.saveOrderSchedulePage)
		pages.POST("/orders/:id/status", a.saveOrderStatusPage)
		pages.POST("/orders/:id/delivery", a.uploadDeliveryPage)
		pages.POST("/orders/:id/delivery/:item/delete", a.deleteDeliveryPage)
		pages.POST("/orders/:id/deliver", a.markDeliveredPage)
		pages.GET("/buddy-groups", a.buddyGroupsPage)
		pages.GET("/buddy-groups/:id", a.buddyGroupDetailPage)
		pages.POST("/buddy-groups/:id/schedule", a.saveBuddySchedulePage)
		pages.POST("/buddy-groups/:id/status", a.saveBuddyStatusPage)
		pages.GET("/partners", a.partnersPage)
		pages.GET("/partners/new", a.newPartnerPage)
		pages.POST("/partners", a.createPartnerPage)
		pages.GET("/partners/:id", a.partnerDetailPage)
		pages.POST("/partners/:id", a.updatePartnerPage)
		pages.POST("/partners/:id/status", a.setPartnerStatusPage)
		return
	}

	router.GET("/后台/静态/admin.css", a.adminCSS)
	router.GET("/后台/登录", a.loginPage)
	router.POST("/后台/登录", a.login)
	router.POST("/后台/退出", a.logout)

	api := router.Group("/后台", a.requireAPI)
	api.GET("/租赁店", a.listShopsAPI)
	api.POST("/租赁店", a.createShopAPI)
	api.GET("/租赁店/:id/衣服", a.listGarmentsAPI)
	api.POST("/租赁店/:id/衣服", a.createGarmentAPI)
	api.GET("/衣服照片/:id", a.garmentPhoto)
	api.GET("/成片/:id", a.adminDeliveryFile)
	api.GET("/合作方", a.listPartnersAPI)
	api.POST("/合作方", a.createPartnerAPI)
	api.GET("/合作方/:id", a.getPartnerAPI)
	api.PUT("/合作方/:id", a.updatePartnerAPI)
	api.POST("/合作方/:id/状态", a.setPartnerStatusAPI)
	api.GET("/地点照片/:id", a.adminPartnerPhoto)

	pages := router.Group("/后台", a.requirePage)
	pages.GET("", a.shopPage)
	pages.GET("/店铺/:id", a.shopPage)
	pages.POST("/店铺", a.createShopPage)
	pages.POST("/店铺/:id/衣服", a.createGarmentPage)
	pages.GET("/预约", a.ordersPage)
	pages.GET("/预约/:id", a.orderDetailPage)
	pages.POST("/预约/:id/排班", a.saveOrderSchedulePage)
	pages.POST("/预约/:id/状态", a.saveOrderStatusPage)
	pages.POST("/预约/:id/成片", a.uploadDeliveryPage)
	pages.POST("/预约/:id/成片/:item/删除", a.deleteDeliveryPage)
	pages.POST("/预约/:id/交付", a.markDeliveredPage)
	pages.GET("/拼团", a.buddyGroupsPage)
	pages.GET("/拼团/:id", a.buddyGroupDetailPage)
	pages.POST("/拼团/:id/排班", a.saveBuddySchedulePage)
	pages.POST("/拼团/:id/状态", a.saveBuddyStatusPage)
	pages.GET("/合作地点", a.partnersPage)
	pages.GET("/合作地点/新增", a.newPartnerPage)
	pages.POST("/合作地点", a.createPartnerPage)
	pages.GET("/合作地点/:id", a.partnerDetailPage)
	pages.POST("/合作地点/:id", a.updatePartnerPage)
	pages.POST("/合作地点/:id/状态", a.setPartnerStatusPage)
}

func (a *serverApp) requireAPI(c *gin.Context) {
	if !a.sessions.valid(tokenFrom(c)) {
		c.AbortWithStatusJSON(http.StatusUnauthorized, gin.H{"提示": "请先登录后台"})
		return
	}
	c.Next()
}

func (a *serverApp) requirePage(c *gin.Context) {
	if !a.sessions.valid(tokenFrom(c)) {
		c.Redirect(http.StatusFound, adminPathsFrom(c).loginURL())
		c.Abort()
		return
	}
	c.Next()
}

func (a *serverApp) login(c *gin.Context) {
	account, password, asJSON := readCredentials(c)
	if !a.auth.matches(account, password) {
		hint := "账号或密码不正确"
		if !a.auth.ready {
			hint = "后台登录还没有设置"
		}
		if asJSON {
			c.JSON(http.StatusUnauthorized, gin.H{"提示": hint})
			return
		}
		a.renderLogin(c, http.StatusUnauthorized, hint, account)
		return
	}
	token, err := a.sessions.start()
	if err != nil {
		log.Printf("签发后台登录信息失败: %v", err)
		if asJSON {
			c.JSON(http.StatusInternalServerError, gin.H{"提示": "暂时完不成这个操作"})
			return
		}
		a.renderLogin(c, http.StatusInternalServerError, "暂时完不成这个操作", account)
		return
	}
	setAdminCookie(c, token)
	if asJSON {
		c.JSON(http.StatusOK, gin.H{"登录结果": "已登录", "后台登录信息": token})
		return
	}
	c.Redirect(http.StatusSeeOther, adminPathsFrom(c).homeURL())
}

func (a *serverApp) logout(c *gin.Context) {
	a.sessions.end(tokenFrom(c))
	clearAdminCookie(c)
	if c.PostForm("页面") == "1" {
		c.Redirect(http.StatusSeeOther, adminPathsFrom(c).loginURL())
		return
	}
	c.JSON(http.StatusOK, gin.H{"登录结果": "已退出"})
}

func readCredentials(c *gin.Context) (account, password string, asJSON bool) {
	asJSON = strings.Contains(strings.ToLower(c.ContentType()), "application/json")
	if asJSON {
		var body struct {
			Account  string `json:"账号"`
			Password string `json:"密码"`
		}
		if err := c.ShouldBindJSON(&body); err != nil {
			return "", "", true
		}
		return strings.TrimSpace(body.Account), strings.TrimSpace(body.Password), true
	}
	return strings.TrimSpace(c.PostForm("账号")), strings.TrimSpace(c.PostForm("密码")), false
}

func (a *serverApp) listShopsAPI(c *gin.Context) {
	shops, err := listRentalShops(c.Request.Context(), a.db)
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, shops)
}

func (a *serverApp) createShopAPI(c *gin.Context) {
	var body struct {
		Name string `json:"名称"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"提示": "请用 JSON 提交店铺名称"})
		return
	}
	shop, err := createRentalShop(c.Request.Context(), a.db, body.Name)
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, shop)
}

func (a *serverApp) listGarmentsAPI(c *gin.Context) {
	garments, err := listRentalGarments(c.Request.Context(), a.db, c.Param("id"), adminPathsFrom(c).photoPrefix())
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, garments)
}

func (a *serverApp) createGarmentAPI(c *gin.Context) {
	if !strings.Contains(strings.ToLower(c.ContentType()), "multipart/form-data") {
		c.JSON(http.StatusBadRequest, gin.H{"提示": "请用 multipart 提交衣服和照片"})
		return
	}
	in, photo, _, err := readGarmentForm(c)
	if err != nil {
		writeAPIError(c, err)
		return
	}
	garment, err := saveRentalGarment(c.Request.Context(), a.db, a.storage, c.Param("id"), in, photo, adminPathsFrom(c).photoPrefix())
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, garment)
}

func (a *serverApp) garmentPhoto(c *gin.Context) {
	path, err := garmentPhotoPath(c.Request.Context(), a.db, a.storage, c.Param("id"))
	if err != nil {
		writeAPIError(c, err)
		return
	}
	file, err := os.Open(path)
	if err != nil {
		if os.IsNotExist(err) {
			c.JSON(http.StatusNotFound, gin.H{"提示": "找不到这张照片"})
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
	c.Header("Content-Type", contentTypeForExt(filepath.Ext(path)))
	c.Header("X-Content-Type-Options", "nosniff")
	c.Header("Cache-Control", "private, max-age=3600")
	http.ServeContent(c.Writer, c.Request, filepath.Base(path), info.ModTime(), file)
}

func contentTypeForExt(ext string) string {
	switch strings.ToLower(ext) {
	case ".jpg", ".jpeg":
		return "image/jpeg"
	case ".png":
		return "image/png"
	case ".webp":
		return "image/webp"
	default:
		return "application/octet-stream"
	}
}

func writeAPIError(c *gin.Context, err error) {
	if hint, ok := asHint(err); ok {
		c.JSON(hint.status, gin.H{"提示": hint.hint})
		return
	}
	log.Printf("后台操作失败: %v", err)
	c.JSON(http.StatusInternalServerError, gin.H{"提示": "暂时完不成这个操作"})
}

type garmentDraft struct {
	Name, Dynasty, Color, Pattern, Accessories string
	Clothing, Hair, Makeup                     string
}

func readGarmentForm(c *gin.Context) (garmentInput, []byte, garmentDraft, error) {
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, maxPhotoBytes+64<<10)
	if err := c.Request.ParseMultipartForm(8 << 20); err != nil {
		var maxBytes *http.MaxBytesError
		if errors.As(err, &maxBytes) || strings.Contains(err.Error(), "too large") {
			return garmentInput{}, nil, garmentDraft{}, errHint(http.StatusBadRequest, "照片请不要超过 8MB")
		}
		return garmentInput{}, nil, garmentDraft{}, errHint(http.StatusBadRequest, "请用 multipart 提交衣服和照片")
	}
	draft := garmentDraft{
		Name:        strings.TrimSpace(c.PostForm("名称")),
		Dynasty:     strings.TrimSpace(c.PostForm("朝代款式")),
		Color:       strings.TrimSpace(c.PostForm("颜色")),
		Pattern:     strings.TrimSpace(c.PostForm("纹样")),
		Accessories: strings.TrimSpace(c.PostForm("配饰")),
		Clothing:    strings.TrimSpace(c.PostForm("服装价格")),
		Hair:        strings.TrimSpace(c.PostForm("发型价格")),
		Makeup:      strings.TrimSpace(c.PostForm("妆造价格")),
	}
	in := garmentInput{
		Name:        draft.Name,
		Dynasty:     draft.Dynasty,
		Color:       draft.Color,
		Pattern:     draft.Pattern,
		Accessories: draft.Accessories,
	}
	var err error
	if _, err = cleanField("名称", in.Name, maxGarmentRunes); err != nil {
		return garmentInput{}, nil, draft, err
	}
	if _, err = cleanField("颜色", in.Color, maxGarmentRunes); err != nil {
		return garmentInput{}, nil, draft, err
	}
	if _, err = cleanField("纹样", in.Pattern, maxGarmentRunes); err != nil {
		return garmentInput{}, nil, draft, err
	}
	if _, err = cleanField("配饰", in.Accessories, maxAccessoryRunes); err != nil {
		return garmentInput{}, nil, draft, err
	}
	if in.ClothingPrice, err = cleanPrice("服装价格", draft.Clothing); err != nil {
		return garmentInput{}, nil, draft, err
	}
	if in.HairPrice, err = cleanPrice("发型价格", draft.Hair); err != nil {
		return garmentInput{}, nil, draft, err
	}
	if in.MakeupPrice, err = cleanPrice("妆造价格", draft.Makeup); err != nil {
		return garmentInput{}, nil, draft, err
	}
	if strings.TrimSpace(in.Dynasty) == "" {
		return garmentInput{}, nil, draft, errHint(http.StatusBadRequest, "请选择朝代款式")
	}
	if !garmentDynasties[strings.TrimSpace(in.Dynasty)] {
		return garmentInput{}, nil, draft, errHint(http.StatusBadRequest, "朝代款式只能是唐制、宋制、明制、仪式")
	}
	photo, err := readPhoto(c)
	if err != nil {
		return garmentInput{}, nil, draft, err
	}
	return in, photo, draft, nil
}

func readPhoto(c *gin.Context) ([]byte, error) {
	file, _, err := c.Request.FormFile("照片")
	if err != nil {
		var maxBytes *http.MaxBytesError
		if errors.As(err, &maxBytes) || strings.Contains(err.Error(), "too large") {
			return nil, errHint(http.StatusBadRequest, "照片请不要超过 8MB")
		}
		return nil, errHint(http.StatusBadRequest, "请选择照片")
	}
	defer file.Close()
	data, err := io.ReadAll(io.LimitReader(file, maxPhotoBytes+1))
	if err != nil {
		return nil, err
	}
	if len(data) == 0 {
		return nil, errHint(http.StatusBadRequest, "请选择照片")
	}
	if len(data) > maxPhotoBytes {
		return nil, errHint(http.StatusBadRequest, "照片请不要超过 8MB")
	}
	if _, ok := imageExt(data); !ok {
		return nil, errHint(http.StatusBadRequest, "照片请用 JPG、PNG 或 WEBP")
	}
	return data, nil
}

func (a *serverApp) createShopPage(c *gin.Context) {
	current := c.PostForm("当前店铺")
	name := c.PostForm("名称")
	shop, err := createRentalShop(c.Request.Context(), a.db, name)
	if err != nil {
		hint, status := explainAdmin(err)
		a.renderShop(c, current, shopFormState{
			OpenShop:  true,
			ShopError: hint,
			ShopDraft: strings.TrimSpace(name),
		}, status)
		return
	}
	c.Redirect(http.StatusSeeOther, adminPathsFrom(c).shopURL(shop.ID))
}

func (a *serverApp) createGarmentPage(c *gin.Context) {
	id := c.Param("id")
	in, photo, draft, err := readGarmentForm(c)
	if err != nil {
		hint, status := explainAdmin(err)
		a.renderShop(c, id, shopFormState{OpenGarment: true, GarmentError: hint, Draft: draft}, status)
		return
	}
	if _, err := saveRentalGarment(c.Request.Context(), a.db, a.storage, id, in, photo, adminPathsFrom(c).photoPrefix()); err != nil {
		hint, status := explainAdmin(err)
		a.renderShop(c, id, shopFormState{OpenGarment: true, GarmentError: hint, Draft: draft}, status)
		return
	}
	c.Redirect(http.StatusSeeOther, adminPathsFrom(c).shopURL(id))
}

func explainAdmin(err error) (string, int) {
	if hint, ok := asHint(err); ok {
		return hint.hint, hint.status
	}
	log.Printf("后台操作失败: %v", err)
	return "暂时完不成这个操作", http.StatusInternalServerError
}
