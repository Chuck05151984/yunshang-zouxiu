package main

import (
	"bytes"
	"database/sql"
	"encoding/json"
	"image"
	"image/color"
	"image/png"
	"io"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"testing"

	"github.com/Chuck05151984/yunshang-zouxiu/server/internal/seed"
	"github.com/Chuck05151984/yunshang-zouxiu/server/internal/store"
	"github.com/gin-gonic/gin"
)

func TestMain(m *testing.M) {
	// 原有后台测试走本机示例账号。正式账号的行为在 admin_auth_test.go 里单独设置环境变量。
	_ = os.Setenv("YUNSHANG_ENV", "local")
	_ = os.Unsetenv("YUNSHANG_PRODUCTION")
	_ = os.Unsetenv("YUNSHANG_ADMIN_ACCOUNT")
	_ = os.Unsetenv("YUNSHANG_ADMIN_PASSWORD")
	os.Exit(m.Run())
}

func TestAdminRequiresLoginAndKeepsPublicRoutes(t *testing.T) {
	gin.SetMode(gin.TestMode)
	_, router, _ := openAdmin(t)

	healthReq := httptest.NewRequest(http.MethodGet, "/health", nil)
	healthRec := httptest.NewRecorder()
	router.ServeHTTP(healthRec, healthReq)
	if healthRec.Code != http.StatusOK || !strings.Contains(healthRec.Body.String(), "运行中") {
		t.Fatalf("健康检查: %d %s", healthRec.Code, healthRec.Body.String())
	}

	lookReq := httptest.NewRequest(http.MethodGet, homeLooksPath, nil)
	lookRec := httptest.NewRecorder()
	router.ServeHTTP(lookRec, lookReq)
	if lookRec.Code != http.StatusOK || strings.TrimSpace(lookRec.Body.String()) != "[]" {
		t.Fatalf("首页走秀造型: %d %s", lookRec.Code, lookRec.Body.String())
	}

	for _, path := range []string{"/后台/租赁店", "/后台/租赁店/shop-demo/衣服", "/后台/衣服照片/garment-qixiong"} {
		req := httptest.NewRequest(http.MethodGet, path, nil)
		rec := httptest.NewRecorder()
		router.ServeHTTP(rec, req)
		if rec.Code != http.StatusUnauthorized || !strings.Contains(rec.Body.String(), "请先登录后台") {
			t.Fatalf("%s 未登录: %d %s", path, rec.Code, rec.Body.String())
		}
	}

	page := httptest.NewRequest(http.MethodGet, "/后台", nil)
	pageRec := httptest.NewRecorder()
	router.ServeHTTP(pageRec, page)
	if pageRec.Code != http.StatusFound || locationOf(pageRec) != "/后台/登录" {
		t.Fatalf("未登录打开后台: %d %s", pageRec.Code, locationOf(pageRec))
	}

	body := strings.NewReader(`{"名称":"示例租赁店（三）"}`)
	create := httptest.NewRequest(http.MethodPost, "/后台/租赁店", body)
	create.Header.Set("Content-Type", "application/json")
	createRec := httptest.NewRecorder()
	router.ServeHTTP(createRec, create)
	if createRec.Code != http.StatusUnauthorized {
		t.Fatalf("未登录新增店铺: %d %s", createRec.Code, createRec.Body.String())
	}
}

func TestAdminLoginCreateShopAndGarment(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db, router, storage := openAdmin(t)

	bad := postJSON(t, router, "/后台/登录", `{"账号":"yunying","密码":"不对"}`, "")
	if bad.Code != http.StatusUnauthorized || !strings.Contains(bad.Body.String(), "账号或密码不正确") {
		t.Fatalf("错误密码: %d %s", bad.Code, bad.Body.String())
	}

	ok := postJSON(t, router, "/后台/登录", `{"账号":"yunying","密码":"shili123"}`, "")
	if ok.Code != http.StatusOK {
		t.Fatalf("登录: %d %s", ok.Code, ok.Body.String())
	}
	var logged struct {
		Result string `json:"登录结果"`
		Token  string `json:"后台登录信息"`
	}
	if err := json.Unmarshal(ok.Body.Bytes(), &logged); err != nil {
		t.Fatal(err)
	}
	if logged.Result != "已登录" || logged.Token == "" {
		t.Fatalf("登录响应 %s", ok.Body.String())
	}
	if cookie := ok.Result().Cookies(); len(cookie) == 0 || cookie[0].Name != adminCookieName {
		t.Fatalf("登录没有写下 Cookie")
	}

	shopRec := postJSON(t, router, "/后台/租赁店", `{"名称":"示例租赁店（三）"}`, logged.Token)
	if shopRec.Code != http.StatusOK {
		t.Fatalf("新增店铺: %d %s", shopRec.Code, shopRec.Body.String())
	}
	var shop rentalShop
	if err := json.Unmarshal(shopRec.Body.Bytes(), &shop); err != nil {
		t.Fatal(err)
	}
	if shop.Name != "示例租赁店（三）" || shop.GarmentCount != 0 || shop.ID == "" {
		t.Fatalf("店铺响应 %s", shopRec.Body.String())
	}
	if strings.Contains(shopRec.Body.String(), `"name"`) {
		t.Fatalf("字段名不是中文: %s", shopRec.Body.String())
	}

	again := postJSON(t, router, "/后台/租赁店", `{"名称":"示例租赁店（三）"}`, logged.Token)
	if again.Code != http.StatusBadRequest || !strings.Contains(again.Body.String(), "已经有同名店铺") {
		t.Fatalf("同名店铺: %d %s", again.Code, again.Body.String())
	}

	fields := map[string]string{
		"名称":   "窄袖晚风",
		"朝代款式": "唐制",
		"颜色":   "藕粉",
		"纹样":   "缠枝花卉",
		"配饰":   "步摇、发簪",
		"服装价格": "480",
		"发型价格": "160",
		"妆造价格": "180",
	}
	created := postGarment(t, router, "/后台/租赁店/"+shop.ID+"/衣服", fields, tinyPNG(t), logged.Token)
	if created.Code != http.StatusOK {
		t.Fatalf("录入衣服: %d %s", created.Code, created.Body.String())
	}
	var garment rentalGarment
	if err := json.Unmarshal(created.Body.Bytes(), &garment); err != nil {
		t.Fatal(err)
	}
	if garment.Name != "窄袖晚风" || garment.Dynasty != "唐制" || garment.Color != "藕粉" || garment.Pattern != "缠枝花卉" || garment.Accessories != "步摇、发簪" || garment.ShopName != "示例租赁店（三）" || garment.ClothingPrice != 480 || garment.HairPrice != 160 || garment.MakeupPrice != 180 {
		t.Fatalf("衣服响应 %s", created.Body.String())
	}

	list := getAuth(t, router, "/后台/租赁店/"+shop.ID+"/衣服", logged.Token)
	if list.Code != http.StatusOK || !strings.Contains(list.Body.String(), "窄袖晚风") || !strings.Contains(list.Body.String(), `"所属店铺":"示例租赁店（三）"`) {
		t.Fatalf("衣服列表: %d %s", list.Code, list.Body.String())
	}

	photo := getAuth(t, router, garment.Photo, logged.Token)
	if photo.Code != http.StatusOK || photo.Header().Get("Content-Type") != "image/png" || photo.Body.Len() == 0 {
		t.Fatalf("照片: %d %s %d", photo.Code, photo.Header().Get("Content-Type"), photo.Body.Len())
	}
	anon := httptest.NewRequest(http.MethodGet, garment.Photo, nil)
	anonRec := httptest.NewRecorder()
	router.ServeHTTP(anonRec, anon)
	if anonRec.Code != http.StatusUnauthorized {
		t.Fatalf("未登录看照片: %d", anonRec.Code)
	}

	qing := map[string]string{}
	for k, v := range fields {
		qing[k] = v
	}
	qing["朝代款式"] = "清制"
	qing["名称"] = "不该录入"
	rejected := postGarment(t, router, "/后台/租赁店/"+shop.ID+"/衣服", qing, tinyPNG(t), logged.Token)
	if rejected.Code != http.StatusBadRequest || !strings.Contains(rejected.Body.String(), "朝代款式只能是唐制、宋制、明制、仪式") {
		t.Fatalf("清制: %d %s", rejected.Code, rejected.Body.String())
	}
	if strings.Contains(listGarmentNames(t, router, shop.ID, logged.Token), "不该录入") {
		t.Fatal("清制仍被录入")
	}

	text := postGarment(t, router, "/后台/租赁店/"+shop.ID+"/衣服", fields, []byte("not-an-image"), logged.Token)
	if text.Code != http.StatusBadRequest || !strings.Contains(text.Body.String(), "照片请用 JPG、PNG 或 WEBP") {
		t.Fatalf("错误照片: %d %s", text.Code, text.Body.String())
	}

	var stored int
	if err := db.QueryRow(`SELECT COUNT(*) FROM rental_garments WHERE shop_id = ?`, shop.ID).Scan(&stored); err != nil {
		t.Fatal(err)
	}
	if stored != 1 {
		t.Fatalf("库里的衣服是 %d 件", stored)
	}
	if _, err := filepath.Glob(filepath.Join(storage, "clothing", "*.png")); err != nil {
		t.Fatal(err)
	}
}

func TestAdminPagesAndSampleClothes(t *testing.T) {
	gin.SetMode(gin.TestMode)
	_, router, _ := openSeededAdmin(t)

	loginPage := httptest.NewRequest(http.MethodGet, "/后台/登录", nil)
	loginRec := httptest.NewRecorder()
	router.ServeHTTP(loginRec, loginPage)
	loginHTML := loginRec.Body.String()
	for _, text := range []string{"后台登录", "平台运营人员使用", "登录后，可以新增租赁店，并为店铺录入衣服。", "第一版使用示例账号", "请输入示例账号"} {
		if !strings.Contains(loginHTML, text) {
			t.Fatalf("登录页缺少 %s", text)
		}
	}
	if strings.Contains(loginHTML, exampleAdminPassword) || strings.Contains(loginHTML, "已录入的衣服") || strings.Contains(loginHTML, "清制") {
		t.Fatalf("登录页带了不该出现的内容")
	}
	for _, path := range []string{`action="/后台/登录"`, `href="/后台/静态/admin.css"`, `href="/后台">`} {
		if !strings.Contains(loginHTML, path) {
			t.Fatalf("中文登录页地址缺少 %s", path)
		}
	}
	if strings.Contains(loginHTML, `="/admin`) || strings.Contains(loginHTML, "/admin/") {
		t.Fatalf("中文登录页写了英文地址")
	}

	badForm := url.Values{"账号": {exampleAdminAccount}, "密码": {"不对"}}
	badReq := httptest.NewRequest(http.MethodPost, "/后台/登录", strings.NewReader(badForm.Encode()))
	badReq.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	badRec := httptest.NewRecorder()
	router.ServeHTTP(badRec, badReq)
	if badRec.Code != http.StatusUnauthorized || !strings.Contains(badRec.Body.String(), "账号或密码不正确") || !strings.Contains(badRec.Body.String(), `value="yunying"`) {
		t.Fatalf("页面登录失败: %d %s", badRec.Code, badRec.Body.String())
	}

	form := url.Values{"账号": {exampleAdminAccount}, "密码": {exampleAdminPassword}}
	req := httptest.NewRequest(http.MethodPost, "/后台/登录", strings.NewReader(form.Encode()))
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	if rec.Code != http.StatusSeeOther || locationOf(rec) != "/后台" {
		t.Fatalf("页面登录: %d %s", rec.Code, locationOf(rec))
	}

	home := withCookies(httptest.NewRequest(http.MethodGet, "/后台", nil), rec.Result().Cookies())
	homeRec := httptest.NewRecorder()
	router.ServeHTTP(homeRec, home)
	if homeRec.Code != http.StatusFound || locationOf(homeRec) != "/后台/店铺/shop-demo" {
		t.Fatalf("进入后台: %d %s", homeRec.Code, locationOf(homeRec))
	}

	pageReq := withCookies(httptest.NewRequest(http.MethodGet, "/后台/店铺/shop-demo", nil), rec.Result().Cookies())
	pageRec := httptest.NewRecorder()
	router.ServeHTTP(pageRec, pageReq)
	page := pageRec.Body.String()
	for _, text := range []string{
		"已录入的衣服", "示例租赁店", "当前店铺", "共 4 件", "＋ 新增", "新增服装",
		"齐胸春罗", "唐制", "藕粉", "缠枝花卉", "步摇、披帛", "¥400", "¥120", "¥140",
		"宋韵清浅", "宋制", "月白", "折枝花", "发簪", "¥280", "¥160",
		"翠色临风", "明制", "黛绿", "暗纹团花", "手串、发簪", "¥460", "¥80",
		"凤冠仪成", "仪式", "正红", "金线花卉", "凤冠、红盖头", "¥1100", "¥220",
		"示例租赁店（二）", "已录入 0 件衣服", "选择店铺", "＋ 新增店铺", "已登录", "退出",
		"价格均为示例，取自现有造型清单。一套里有两件服装时，服装价格按两件相加。",
	} {
		if !strings.Contains(page, text) {
			t.Fatalf("店铺页缺少 %s", text)
		}
	}
	if strings.Contains(page, "清制") {
		t.Fatal("页面出现了清制")
	}
	for _, path := range []string{
		`href="/后台">`,
		`action="/后台/退出"`,
		`href="/后台/静态/admin.css"`,
		`href="/后台/店铺/shop-demo"`,
		`href="/后台/店铺/shop-demo-2"`,
		`action="/后台/店铺"`,
		`action="/后台/店铺/shop-demo/衣服"`,
		`src="/后台/衣服照片/garment-qixiong"`,
	} {
		if !strings.Contains(page, path) {
			t.Fatalf("中文店铺页地址缺少 %s", path)
		}
	}
	if strings.Contains(page, `="/admin`) || strings.Contains(page, "/admin/") {
		t.Fatalf("中文店铺页写了英文地址")
	}

	photoReq := withCookies(httptest.NewRequest(http.MethodGet, "/后台/衣服照片/garment-qixiong", nil), rec.Result().Cookies())
	photoRec := httptest.NewRecorder()
	router.ServeHTTP(photoRec, photoReq)
	if photoRec.Code != http.StatusOK || photoRec.Header().Get("Content-Type") != "image/png" {
		t.Fatalf("示例照片: %d %s", photoRec.Code, photoRec.Header().Get("Content-Type"))
	}

	shopForm := url.Values{"名称": {"<img src=x onerror=alert(1)>"}, "当前店铺": {"shop-demo"}}
	shopReq := withCookies(httptest.NewRequest(http.MethodPost, "/后台/店铺", strings.NewReader(shopForm.Encode())), rec.Result().Cookies())
	shopReq.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	shopRec := httptest.NewRecorder()
	router.ServeHTTP(shopRec, shopReq)
	if shopRec.Code != http.StatusSeeOther {
		t.Fatalf("页面新增店铺: %d %s", shopRec.Code, shopRec.Body.String())
	}
	next := withCookies(httptest.NewRequest(http.MethodGet, locationOf(shopRec), nil), rec.Result().Cookies())
	nextRec := httptest.NewRecorder()
	router.ServeHTTP(nextRec, next)
	if strings.Contains(nextRec.Body.String(), "<img src=x") || !strings.Contains(nextRec.Body.String(), "&lt;img src=x onerror=alert(1)&gt;") {
		t.Fatalf("店铺名没有按文字显示")
	}

	body, contentType := garmentMultipart(t, map[string]string{
		"名称": "页面新衣", "朝代款式": "宋制", "颜色": "月白", "纹样": "折枝花", "配饰": "发簪",
		"服装价格": "280", "发型价格": "120", "妆造价格": "160",
	}, tinyPNG(t))
	addReq := withCookies(httptest.NewRequest(http.MethodPost, "/后台/店铺/shop-demo-2/衣服", body), rec.Result().Cookies())
	addReq.Header.Set("Content-Type", contentType)
	addRec := httptest.NewRecorder()
	router.ServeHTTP(addRec, addReq)
	if addRec.Code != http.StatusSeeOther || locationOf(addRec) != "/后台/店铺/shop-demo-2" {
		t.Fatalf("页面录入衣服: %d %s", addRec.Code, locationOf(addRec))
	}
	listReq := withCookies(httptest.NewRequest(http.MethodGet, "/后台/店铺/shop-demo-2", nil), rec.Result().Cookies())
	listRec := httptest.NewRecorder()
	router.ServeHTTP(listRec, listReq)
	listHTML := listRec.Body.String()
	for _, text := range []string{"页面新衣", "宋制", "月白", "折枝花", "发簪", "¥280", "¥120", "¥160", "当前店铺：示例租赁店（二）", "共 1 件"} {
		if !strings.Contains(listHTML, text) {
			t.Fatalf("新衣服列表缺少 %s\n%s", text, listHTML)
		}
	}

	outForm := url.Values{"页面": {"1"}}
	outReq := withCookies(httptest.NewRequest(http.MethodPost, "/后台/退出", strings.NewReader(outForm.Encode())), rec.Result().Cookies())
	outReq.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	outRec := httptest.NewRecorder()
	router.ServeHTTP(outRec, outReq)
	if outRec.Code != http.StatusSeeOther || locationOf(outRec) != "/后台/登录" {
		t.Fatalf("退出: %d %s", outRec.Code, locationOf(outRec))
	}
	after := withCookies(httptest.NewRequest(http.MethodGet, "/后台/店铺/shop-demo", nil), outRec.Result().Cookies())
	afterRec := httptest.NewRecorder()
	router.ServeHTTP(afterRec, after)
	if afterRec.Code != http.StatusFound {
		t.Fatalf("退出后仍能进录入页: %d", afterRec.Code)
	}
}

func TestAdminEnglishPathsStayEnglish(t *testing.T) {
	gin.SetMode(gin.TestMode)
	_, router, _ := openSeededAdmin(t)

	for _, path := range []string{"/admin/static/admin.css", "/后台/静态/admin.css"} {
		req := httptest.NewRequest(http.MethodGet, path, nil)
		rec := httptest.NewRecorder()
		router.ServeHTTP(rec, req)
		if rec.Code != http.StatusOK || !strings.Contains(rec.Header().Get("Content-Type"), "text/css") || !strings.Contains(rec.Body.String(), "--ink") {
			t.Fatalf("样式 %s: %d %s", path, rec.Code, rec.Header().Get("Content-Type"))
		}
	}

	bare := httptest.NewRequest(http.MethodGet, "/admin", nil)
	bareRec := httptest.NewRecorder()
	router.ServeHTTP(bareRec, bare)
	if bareRec.Code != http.StatusFound || locationOf(bareRec) != "/admin/login" {
		t.Fatalf("未登录打开英文后台: %d %s", bareRec.Code, locationOf(bareRec))
	}
	shopBare := httptest.NewRequest(http.MethodGet, "/admin/shops/shop-demo", nil)
	shopBareRec := httptest.NewRecorder()
	router.ServeHTTP(shopBareRec, shopBare)
	if shopBareRec.Code != http.StatusFound || locationOf(shopBareRec) != "/admin/login" {
		t.Fatalf("未登录打开英文店铺: %d %s", shopBareRec.Code, locationOf(shopBareRec))
	}
	apiBare := httptest.NewRequest(http.MethodGet, "/admin/rental-shops", nil)
	apiBareRec := httptest.NewRecorder()
	router.ServeHTTP(apiBareRec, apiBare)
	if apiBareRec.Code != http.StatusUnauthorized || !strings.Contains(apiBareRec.Body.String(), "请先登录后台") {
		t.Fatalf("未登录英文接口: %d %s", apiBareRec.Code, apiBareRec.Body.String())
	}

	loginPage := httptest.NewRequest(http.MethodGet, "/admin/login", nil)
	loginRec := httptest.NewRecorder()
	router.ServeHTTP(loginRec, loginPage)
	loginHTML := loginRec.Body.String()
	for _, text := range []string{"后台登录", "平台运营人员使用", "登录后，可以新增租赁店，并为店铺录入衣服。", "第一版使用示例账号"} {
		if !strings.Contains(loginHTML, text) {
			t.Fatalf("英文登录页缺少中文文字 %s", text)
		}
	}
	for _, path := range []string{`action="/admin/login"`, `href="/admin/static/admin.css"`, `href="/admin">`} {
		if !strings.Contains(loginHTML, path) {
			t.Fatalf("英文登录页地址缺少 %s", path)
		}
	}
	if strings.Contains(loginHTML, "/后台") {
		t.Fatalf("英文登录页写了中文地址")
	}

	encoded := httptest.NewRequest(http.MethodGet, "/%E5%90%8E%E5%8F%B0/%E7%99%BB%E5%BD%95", nil)
	encodedRec := httptest.NewRecorder()
	router.ServeHTTP(encodedRec, encoded)
	encodedHTML := encodedRec.Body.String()
	if encodedRec.Code != http.StatusOK || !strings.Contains(encodedHTML, `action="/后台/登录"`) || strings.Contains(encodedHTML, `="/admin`) || strings.Contains(encodedHTML, "/admin/") {
		t.Fatalf("百分号编码的旧登录地址: %d", encodedRec.Code)
	}

	badForm := url.Values{"账号": {exampleAdminAccount}, "密码": {"不对"}}
	badReq := httptest.NewRequest(http.MethodPost, "/admin/login", strings.NewReader(badForm.Encode()))
	badReq.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	badRec := httptest.NewRecorder()
	router.ServeHTTP(badRec, badReq)
	if badRec.Code != http.StatusUnauthorized || !strings.Contains(badRec.Body.String(), "账号或密码不正确") || !strings.Contains(badRec.Body.String(), `action="/admin/login"`) || strings.Contains(badRec.Body.String(), "/后台") {
		t.Fatalf("英文地址登录失败后跳走了: %d %s", badRec.Code, badRec.Body.String())
	}

	form := url.Values{"账号": {exampleAdminAccount}, "密码": {exampleAdminPassword}}
	req := httptest.NewRequest(http.MethodPost, "/admin/login", strings.NewReader(form.Encode()))
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	if rec.Code != http.StatusSeeOther || locationOf(rec) != "/admin" {
		t.Fatalf("英文页面登录: %d %s", rec.Code, locationOf(rec))
	}
	cookies := rec.Result().Cookies()

	again := withCookies(httptest.NewRequest(http.MethodGet, "/admin/login", nil), cookies)
	againRec := httptest.NewRecorder()
	router.ServeHTTP(againRec, again)
	if againRec.Code != http.StatusFound || locationOf(againRec) != "/admin" {
		t.Fatalf("已登录再打开英文登录页: %d %s", againRec.Code, locationOf(againRec))
	}

	home := withCookies(httptest.NewRequest(http.MethodGet, "/admin", nil), cookies)
	homeRec := httptest.NewRecorder()
	router.ServeHTTP(homeRec, home)
	if homeRec.Code != http.StatusFound || locationOf(homeRec) != "/admin/shops/shop-demo" {
		t.Fatalf("进入英文后台: %d %s", homeRec.Code, locationOf(homeRec))
	}

	pageReq := withCookies(httptest.NewRequest(http.MethodGet, "/admin/shops/shop-demo", nil), cookies)
	pageRec := httptest.NewRecorder()
	router.ServeHTTP(pageRec, pageReq)
	page := pageRec.Body.String()
	for _, text := range []string{"已录入的衣服", "示例租赁店", "齐胸春罗", "退出", "＋ 新增"} {
		if !strings.Contains(page, text) {
			t.Fatalf("英文店铺页缺少中文文字 %s", text)
		}
	}
	for _, path := range []string{
		`href="/admin">`,
		`action="/admin/logout"`,
		`href="/admin/static/admin.css"`,
		`href="/admin/shops/shop-demo"`,
		`href="/admin/shops/shop-demo-2"`,
		`action="/admin/shops"`,
		`action="/admin/shops/shop-demo/garments"`,
		`src="/admin/garment-photos/garment-qixiong"`,
	} {
		if !strings.Contains(page, path) {
			t.Fatalf("英文店铺页地址缺少 %s", path)
		}
	}
	if strings.Contains(page, "/后台") {
		t.Fatalf("英文店铺页写了中文地址")
	}

	photoReq := withCookies(httptest.NewRequest(http.MethodGet, "/admin/garment-photos/garment-qixiong", nil), cookies)
	photoRec := httptest.NewRecorder()
	router.ServeHTTP(photoRec, photoReq)
	if photoRec.Code != http.StatusOK || photoRec.Header().Get("Content-Type") != "image/png" {
		t.Fatalf("英文照片: %d %s", photoRec.Code, photoRec.Header().Get("Content-Type"))
	}

	dup := url.Values{"名称": {"示例租赁店"}, "当前店铺": {"shop-demo"}}
	dupReq := withCookies(httptest.NewRequest(http.MethodPost, "/admin/shops", strings.NewReader(dup.Encode())), cookies)
	dupReq.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	dupRec := httptest.NewRecorder()
	router.ServeHTTP(dupRec, dupReq)
	if dupRec.Code != http.StatusBadRequest || !strings.Contains(dupRec.Body.String(), "已经有同名店铺") || !strings.Contains(dupRec.Body.String(), `action="/admin/shops"`) || strings.Contains(dupRec.Body.String(), "/后台") {
		t.Fatalf("英文地址提交失败后跳走了: %d", dupRec.Code)
	}

	shopForm := url.Values{"名称": {"英文地址新店"}, "当前店铺": {"shop-demo"}}
	shopReq := withCookies(httptest.NewRequest(http.MethodPost, "/admin/shops", strings.NewReader(shopForm.Encode())), cookies)
	shopReq.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	shopRec := httptest.NewRecorder()
	router.ServeHTTP(shopRec, shopReq)
	if shopRec.Code != http.StatusSeeOther || !strings.HasPrefix(locationOf(shopRec), "/admin/shops/") || strings.Contains(locationOf(shopRec), "/后台") {
		t.Fatalf("英文地址新增店铺: %d %s", shopRec.Code, locationOf(shopRec))
	}

	body, contentType := garmentMultipart(t, map[string]string{
		"名称": "英文地址新衣", "朝代款式": "宋制", "颜色": "月白", "纹样": "折枝花", "配饰": "发簪",
		"服装价格": "280", "发型价格": "120", "妆造价格": "160",
	}, tinyPNG(t))
	addReq := withCookies(httptest.NewRequest(http.MethodPost, "/admin/shops/shop-demo-2/garments", body), cookies)
	addReq.Header.Set("Content-Type", contentType)
	addRec := httptest.NewRecorder()
	router.ServeHTTP(addRec, addReq)
	if addRec.Code != http.StatusSeeOther || locationOf(addRec) != "/admin/shops/shop-demo-2" {
		t.Fatalf("英文地址录入衣服: %d %s", addRec.Code, locationOf(addRec))
	}

	badBody, badType := garmentMultipart(t, map[string]string{
		"名称": "不该留下", "朝代款式": "清制", "颜色": "月白", "纹样": "折枝花", "配饰": "发簪",
		"服装价格": "280", "发型价格": "120", "妆造价格": "160",
	}, tinyPNG(t))
	badAdd := withCookies(httptest.NewRequest(http.MethodPost, "/admin/shops/shop-demo/garments", badBody), cookies)
	badAdd.Header.Set("Content-Type", badType)
	badAddRec := httptest.NewRecorder()
	router.ServeHTTP(badAddRec, badAdd)
	if badAddRec.Code != http.StatusBadRequest || !strings.Contains(badAddRec.Body.String(), "朝代款式只能是唐制、宋制、明制、仪式") || !strings.Contains(badAddRec.Body.String(), `action="/admin/shops/shop-demo/garments"`) || strings.Contains(badAddRec.Body.String(), "/后台") {
		t.Fatalf("英文地址录入失败后跳走了: %d", badAddRec.Code)
	}

	outForm := url.Values{"页面": {"1"}}
	outReq := withCookies(httptest.NewRequest(http.MethodPost, "/admin/logout", strings.NewReader(outForm.Encode())), cookies)
	outReq.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	outRec := httptest.NewRecorder()
	router.ServeHTTP(outRec, outReq)
	if outRec.Code != http.StatusSeeOther || locationOf(outRec) != "/admin/login" {
		t.Fatalf("英文地址退出: %d %s", outRec.Code, locationOf(outRec))
	}
	after := withCookies(httptest.NewRequest(http.MethodGet, "/admin/shops/shop-demo", nil), outRec.Result().Cookies())
	afterRec := httptest.NewRecorder()
	router.ServeHTTP(afterRec, after)
	if afterRec.Code != http.StatusFound || locationOf(afterRec) != "/admin/login" {
		t.Fatalf("英文地址退出后: %d %s", afterRec.Code, locationOf(afterRec))
	}

	token := loginTokenAt(t, router, "/admin/login")
	list := getAuth(t, router, "/admin/rental-shops/shop-demo/garments", token)
	if list.Code != http.StatusOK || !strings.Contains(list.Body.String(), `"/admin/garment-photos/garment-qixiong"`) || strings.Contains(list.Body.String(), "/后台") {
		t.Fatalf("英文接口的照片地址: %d %s", list.Code, list.Body.String())
	}
	apiPhoto := getAuth(t, router, "/admin/garment-photos/garment-qixiong", token)
	if apiPhoto.Code != http.StatusOK || apiPhoto.Header().Get("Content-Type") != "image/png" {
		t.Fatalf("英文接口照片: %d %s", apiPhoto.Code, apiPhoto.Header().Get("Content-Type"))
	}
	chineseList := getAuth(t, router, "/后台/租赁店/shop-demo/衣服", token)
	if chineseList.Code != http.StatusOK || !strings.Contains(chineseList.Body.String(), `"/后台/衣服照片/garment-qixiong"`) || strings.Contains(chineseList.Body.String(), "/admin/") {
		t.Fatalf("中文接口的照片地址被改掉了: %s", chineseList.Body.String())
	}
}

func loginTokenAt(t *testing.T, router http.Handler, path string) string {
	t.Helper()
	rec := postJSON(t, router, path, `{"账号":"`+exampleAdminAccount+`","密码":"`+exampleAdminPassword+`"}`, "")
	if rec.Code != http.StatusOK {
		t.Fatalf("登录: %d %s", rec.Code, rec.Body.String())
	}
	var logged struct {
		Token string `json:"后台登录信息"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &logged); err != nil {
		t.Fatal(err)
	}
	if logged.Token == "" {
		t.Fatal("没有后台登录信息")
	}
	return logged.Token
}

func TestAdminDataSurvivesRestart(t *testing.T) {
	gin.SetMode(gin.TestMode)
	dir := t.TempDir()
	dbPath := filepath.Join(dir, "yunshang.sqlite")
	storage := filepath.Join(dir, "storage")
	db, err := store.Open(dbPath)
	if err != nil {
		t.Fatal(err)
	}
	router := newRouterAt(db, storage)
	token := loginToken(t, router)
	shopRec := postJSON(t, router, "/后台/租赁店", `{"名称":"示例租赁店（四）"}`, token)
	var shop rentalShop
	if err := json.Unmarshal(shopRec.Body.Bytes(), &shop); err != nil {
		t.Fatal(err)
	}
	created := postGarment(t, router, "/后台/租赁店/"+shop.ID+"/衣服", map[string]string{
		"名称": "重启后还在", "朝代款式": "明制", "颜色": "黛绿", "纹样": "暗纹团花", "配饰": "手串",
		"服装价格": "460", "发型价格": "80", "妆造价格": "120",
	}, tinyPNG(t), token)
	if created.Code != http.StatusOK {
		t.Fatalf("录入: %d %s", created.Code, created.Body.String())
	}
	var garment rentalGarment
	if err := json.Unmarshal(created.Body.Bytes(), &garment); err != nil {
		t.Fatal(err)
	}
	if err := db.Close(); err != nil {
		t.Fatal(err)
	}

	db2, err := store.Open(dbPath)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db2.Close() })
	router2 := newRouterAt(db2, storage)
	token2 := loginToken(t, router2)
	list := getAuth(t, router2, "/后台/租赁店/"+shop.ID+"/衣服", token2)
	if list.Code != http.StatusOK {
		t.Fatalf("重启后列表: %d %s", list.Code, list.Body.String())
	}
	for _, text := range []string{"重启后还在", "明制", "黛绿", "暗纹团花", "手串", "示例租赁店（四）", "460", "80", "120"} {
		if !strings.Contains(list.Body.String(), text) {
			t.Fatalf("重启后缺少 %s：%s", text, list.Body.String())
		}
	}
	photo := getAuth(t, router2, garment.Photo, token2)
	if photo.Code != http.StatusOK || photo.Header().Get("Content-Type") != "image/png" {
		t.Fatalf("重启后照片: %d %s", photo.Code, photo.Header().Get("Content-Type"))
	}
	old := getAuth(t, router2, "/后台/租赁店", token)
	if old.Code != http.StatusUnauthorized {
		t.Fatalf("重启后旧登录信息仍可用: %d", old.Code)
	}
}

func openAdmin(t *testing.T) (*sql.DB, http.Handler, string) {
	t.Helper()
	dir := t.TempDir()
	db, err := store.Open(filepath.Join(dir, "yunshang.sqlite"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	storage := filepath.Join(dir, "storage")
	return db, newRouterAt(db, storage), storage
}

func openSeededAdmin(t *testing.T) (*sql.DB, http.Handler, string) {
	t.Helper()
	db, router, storage := openAdmin(t)
	_, file, _, ok := runtime.Caller(0)
	if !ok {
		t.Fatal("找不到测试文件路径")
	}
	samplePath := filepath.Join(filepath.Dir(file), "sample", "sample.json")
	sample, err := seed.Load(samplePath)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := seed.Apply(db, sample); err != nil {
		t.Fatal(err)
	}
	if err := seed.CopySampleGarmentPhotos(sample, samplePath, storage); err != nil {
		t.Fatal(err)
	}
	return db, router, storage
}

func loginToken(t *testing.T, router http.Handler) string {
	t.Helper()
	return loginTokenAt(t, router, "/后台/登录")
}

func postJSON(t *testing.T, router http.Handler, path, body, token string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodPost, path, strings.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	if token != "" {
		req.Header.Set("后台登录信息", token)
	}
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	return rec
}

func getAuth(t *testing.T, router http.Handler, path, token string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodGet, path, nil)
	req.Header.Set("后台登录信息", token)
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	return rec
}

func postGarment(t *testing.T, router http.Handler, path string, fields map[string]string, photo []byte, token string) *httptest.ResponseRecorder {
	t.Helper()
	body, contentType := garmentMultipart(t, fields, photo)
	req := httptest.NewRequest(http.MethodPost, path, body)
	req.Header.Set("Content-Type", contentType)
	req.Header.Set("后台登录信息", token)
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	return rec
}

func garmentMultipart(t *testing.T, fields map[string]string, photo []byte) (*bytes.Buffer, string) {
	t.Helper()
	var buf bytes.Buffer
	writer := multipart.NewWriter(&buf)
	for key, value := range fields {
		if err := writer.WriteField(key, value); err != nil {
			t.Fatal(err)
		}
	}
	part, err := writer.CreateFormFile("照片", "look.png")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := io.Copy(part, bytes.NewReader(photo)); err != nil {
		t.Fatal(err)
	}
	if err := writer.Close(); err != nil {
		t.Fatal(err)
	}
	return &buf, writer.FormDataContentType()
}

func tinyPNG(t *testing.T) []byte {
	t.Helper()
	img := image.NewRGBA(image.Rect(0, 0, 2, 3))
	img.Set(0, 0, color.RGBA{R: 180, G: 40, B: 40, A: 255})
	var buf bytes.Buffer
	if err := png.Encode(&buf, img); err != nil {
		t.Fatal(err)
	}
	return buf.Bytes()
}

func locationOf(rec *httptest.ResponseRecorder) string {
	loc, err := url.PathUnescape(rec.Header().Get("Location"))
	if err != nil {
		return rec.Header().Get("Location")
	}
	return loc
}

func withCookies(req *http.Request, cookies []*http.Cookie) *http.Request {
	for _, cookie := range cookies {
		req.AddCookie(cookie)
	}
	return req
}

func listGarmentNames(t *testing.T, router http.Handler, shopID, token string) string {
	t.Helper()
	return getAuth(t, router, "/后台/租赁店/"+shopID+"/衣服", token).Body.String()
}
