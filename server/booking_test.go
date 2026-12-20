package main

import (
	"bytes"
	"encoding/json"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
)

func TestLooksAPIReturnsShootFields(t *testing.T) {
	gin.SetMode(gin.TestMode)
	_, router, _ := openSeededAdmin(t)

	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/api/looks", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("造型列表: %d %s", rec.Code, rec.Body.String())
	}
	var looks []lookCard
	if err := json.Unmarshal(rec.Body.Bytes(), &looks); err != nil {
		t.Fatal(err)
	}
	if len(looks) != 6 {
		t.Fatalf("造型条数 %d", len(looks))
	}
	if looks[0].Number != "01" || looks[0].DurationMinutes != 90 || looks[0].SoloPrice != 1280 || looks[0].BuddyPrice != 2160 {
		t.Fatalf("第一套造型字段不对: %+v", looks[0])
	}
	if len(looks[0].RecommendedSpots) == 0 || looks[0].Package.Deliverables == "" {
		t.Fatalf("缺少推荐景点或成片交付: %+v", looks[0])
	}

	one := httptest.NewRecorder()
	router.ServeHTTP(one, httptest.NewRequest(http.MethodGet, "/api/looks/02", nil))
	if one.Code != http.StatusOK || !strings.Contains(one.Body.String(), "翠色临风") {
		t.Fatalf("造型详情: %d %s", one.Code, one.Body.String())
	}
	missing := httptest.NewRecorder()
	router.ServeHTTP(missing, httptest.NewRequest(http.MethodGet, "/api/looks/99", nil))
	if missing.Code != http.StatusNotFound || !strings.Contains(missing.Body.String(), "没有这套造型") {
		t.Fatalf("不存在的造型: %d %s", missing.Code, missing.Body.String())
	}

	home := httptest.NewRecorder()
	router.ServeHTTP(home, httptest.NewRequest(http.MethodGet, homeLooksPath, nil))
	if home.Code != http.StatusOK || !strings.Contains(home.Body.String(), `"起步价":720`) {
		t.Fatalf("原首页接口被改动: %d %s", home.Code, home.Body.String())
	}
}

func TestCreateOrderValidationAndMine(t *testing.T) {
	gin.SetMode(gin.TestMode)
	_, router, _ := openSeededAdmin(t)

	bad := postJSON(t, router, "/api/orders", `{"手机号":"123","姓名":"阿宁","造型编号":"01"}`, "")
	if bad.Code != http.StatusBadRequest || !strings.Contains(bad.Body.String(), "请填写正确的手机号") {
		t.Fatalf("错误手机号: %d %s", bad.Code, bad.Body.String())
	}
	hotel := postJSON(t, router, "/api/orders", `{
		"手机号":"13800138000","姓名":"阿宁","造型编号":"01","拍摄日期":"2026-12-25",
		"黄金光线场次":"morning_0630","横店景点":"秦王宫","服务方式":"hotel_vip",
		"身高厘米":165,"体重公斤":52,"服装尺码":"M"
	}`, "")
	if hotel.Code != http.StatusBadRequest || !strings.Contains(hotel.Body.String(), "酒店上门妆造请填写酒店名称") {
		t.Fatalf("酒店上门缺酒店名: %d %s", hotel.Code, hotel.Body.String())
	}

	created := postJSON(t, router, "/api/orders", `{
		"手机号":"13800138000","姓名":"阿宁","造型编号":"01","拍摄日期":"2026-12-25",
		"黄金光线场次":"morning_0630","横店景点":"秦王宫","服务方式":"studio_hub",
		"身高厘米":165,"体重公斤":52,"服装尺码":"M","已选加项":["addon-follow"]
	}`, "")
	if created.Code != http.StatusOK {
		t.Fatalf("提交预约: %d %s", created.Code, created.Body.String())
	}
	var order bookingOrder
	if err := json.Unmarshal(created.Body.Bytes(), &order); err != nil {
		t.Fatal(err)
	}
	if order.Status != statusPending || order.StatusLabel != "待确认" {
		t.Fatalf("初始状态不对: %+v", order)
	}
	if order.BasePrice != 1280 || order.AddOnsTotal != 300 || order.TotalPrice != 1580 {
		t.Fatalf("价格不对: 基础 %d 加项 %d 总价 %d", order.BasePrice, order.AddOnsTotal, order.TotalPrice)
	}
	if order.StudioHubName == "" || order.MeetTime != "05:40" || order.ShootTime != "06:30" {
		t.Fatalf("行程未预填: %+v", order)
	}

	mine := httptest.NewRecorder()
	router.ServeHTTP(mine, httptest.NewRequest(http.MethodGet, "/api/orders/mine?phone=13800138000", nil))
	if mine.Code != http.StatusOK || !strings.Contains(mine.Body.String(), order.OrderNo) {
		t.Fatalf("我的订单: %d %s", mine.Code, mine.Body.String())
	}
	other := httptest.NewRecorder()
	router.ServeHTTP(other, httptest.NewRequest(http.MethodGet, "/api/orders/mine?phone=13900139000", nil))
	if other.Code != http.StatusOK || strings.TrimSpace(other.Body.String()) != "[]" {
		t.Fatalf("别人的订单不应出现: %d %s", other.Code, other.Body.String())
	}

	detail := httptest.NewRecorder()
	router.ServeHTTP(detail, httptest.NewRequest(http.MethodGet, "/api/orders/"+order.ID+"?phone=13800138000", nil))
	if detail.Code != http.StatusOK || !strings.Contains(detail.Body.String(), "拍摄日行程") {
		t.Fatalf("订单详情: %d %s", detail.Code, detail.Body.String())
	}
	denied := httptest.NewRecorder()
	router.ServeHTTP(denied, httptest.NewRequest(http.MethodGet, "/api/orders/"+order.ID+"?phone=13900139000", nil))
	if denied.Code != http.StatusNotFound {
		t.Fatalf("别人查看详情: %d %s", denied.Code, denied.Body.String())
	}
}

func TestAdminScheduleAndDelivery(t *testing.T) {
	gin.SetMode(gin.TestMode)
	_, router, storage := openSeededAdmin(t)
	created := postJSON(t, router, "/api/orders", `{
		"手机号":"13800138000","姓名":"阿宁","造型编号":"02","拍摄日期":"2026-12-26",
		"黄金光线场次":"sunset_1400","横店景点":"明清宫苑","服务方式":"hotel_vip",
		"酒店名称":"横店示例酒店","房间备注":"1208","身高厘米":168,"体重公斤":54,"服装尺码":"S"
	}`, "")
	if created.Code != http.StatusOK {
		t.Fatalf("提交预约: %d %s", created.Code, created.Body.String())
	}
	var order bookingOrder
	if err := json.Unmarshal(created.Body.Bytes(), &order); err != nil {
		t.Fatal(err)
	}
	if order.TotalPrice != 1180+200 {
		t.Fatalf("酒店上门总价 %d", order.TotalPrice)
	}

	login := httptest.NewRequest(http.MethodPost, "/admin/login", strings.NewReader(url.Values{
		"账号": {"yunying"}, "密码": {"shili123"},
	}.Encode()))
	login.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	loginRec := httptest.NewRecorder()
	router.ServeHTTP(loginRec, login)
	cookies := loginRec.Result().Cookies()

	bare := httptest.NewRecorder()
	router.ServeHTTP(bare, httptest.NewRequest(http.MethodGet, "/admin/orders", nil))
	if bare.Code != http.StatusFound || locationOf(bare) != "/admin/login" {
		t.Fatalf("未登录打开预约页: %d %s", bare.Code, locationOf(bare))
	}

	list := withCookies(httptest.NewRequest(http.MethodGet, "/admin/orders?状态=pending&日期=2026-12-26", nil), cookies)
	listRec := httptest.NewRecorder()
	router.ServeHTTP(listRec, list)
	if listRec.Code != http.StatusOK || !strings.Contains(listRec.Body.String(), "预约与排班") || !strings.Contains(listRec.Body.String(), order.OrderNo) {
		t.Fatalf("预约列表: %d %s", listRec.Code, listRec.Body.String())
	}
	if !strings.Contains(listRec.Body.String(), "租赁店衣服") {
		t.Fatalf("缺少导航: %s", listRec.Body.String())
	}

	form := url.Values{
		"状态": {"confirmed"}, "妆造工作室": {"横店示例妆造工作室"}, "工作室地址": {"横店景区附近示例地址"},
		"合作店备注": {"示例租赁店"}, "妆造师备注": {"阿珍"}, "接驳备注": {"白色商务车"},
		"集合时间": {"13:00"}, "出发时间": {"13:30"}, "开拍时间": {"14:00"}, "返回时间": {"18:10"},
	}
	save := withCookies(httptest.NewRequest(http.MethodPost, "/admin/orders/"+order.ID+"/schedule", strings.NewReader(form.Encode())), cookies)
	save.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	saveRec := httptest.NewRecorder()
	router.ServeHTTP(saveRec, save)
	if saveRec.Code != http.StatusSeeOther {
		t.Fatalf("保存排班: %d %s", saveRec.Code, saveRec.Body.String())
	}

	detail := httptest.NewRecorder()
	router.ServeHTTP(detail, httptest.NewRequest(http.MethodGet, "/api/orders/"+order.ID+"?phone=13800138000", nil))
	var updated bookingOrder
	if err := json.Unmarshal(detail.Body.Bytes(), &updated); err != nil {
		t.Fatal(err)
	}
	if updated.Status != statusConfirmed || updated.MeetTime != "13:00" || updated.StylistNote != "阿珍" {
		t.Fatalf("排班未写回客人端: %+v", updated)
	}

	body, contentType := deliveryMultipart(t, map[string]string{"类别": "原片底片", "标题": "明清宫苑原片"}, tinyPNG(t), "文件", "look.png")
	upload := withCookies(httptest.NewRequest(http.MethodPost, "/admin/orders/"+order.ID+"/delivery", body), cookies)
	upload.Header.Set("Content-Type", contentType)
	uploadRec := httptest.NewRecorder()
	router.ServeHTTP(uploadRec, upload)
	if uploadRec.Code != http.StatusSeeOther {
		t.Fatalf("上传成片: %d %s", uploadRec.Code, uploadRec.Body.String())
	}

	album := httptest.NewRecorder()
	router.ServeHTTP(album, httptest.NewRequest(http.MethodGet, "/api/orders/"+order.ID+"?phone=13800138000", nil))
	var withAlbum bookingOrder
	if err := json.Unmarshal(album.Body.Bytes(), &withAlbum); err != nil {
		t.Fatal(err)
	}
	if len(withAlbum.Delivery.Original) != 1 {
		t.Fatalf("相册原片: %+v", withAlbum.Delivery)
	}
	item := withAlbum.Delivery.Original[0]
	fileRec := httptest.NewRecorder()
	router.ServeHTTP(fileRec, httptest.NewRequest(http.MethodGet, item.URL+"?phone=13800138000", nil))
	if fileRec.Code != http.StatusOK || fileRec.Header().Get("Content-Type") != "image/png" {
		t.Fatalf("读取成片: %d %s", fileRec.Code, fileRec.Header().Get("Content-Type"))
	}
	stolen := httptest.NewRecorder()
	router.ServeHTTP(stolen, httptest.NewRequest(http.MethodGet, item.URL+"?phone=13900139000", nil))
	if stolen.Code != http.StatusNotFound {
		t.Fatalf("别人读取成片: %d", stolen.Code)
	}

	entries, err := os.ReadDir(filepath.Join(storage, "delivery"))
	if err != nil || len(entries) == 0 {
		t.Fatalf("成片文件未写入 storage/delivery: %v", err)
	}

	deliver := withCookies(httptest.NewRequest(http.MethodPost, "/admin/orders/"+order.ID+"/deliver", nil), cookies)
	deliverRec := httptest.NewRecorder()
	router.ServeHTTP(deliverRec, deliver)
	if deliverRec.Code != http.StatusSeeOther {
		t.Fatalf("标记交付: %d %s", deliverRec.Code, deliverRec.Body.String())
	}
	done := httptest.NewRecorder()
	router.ServeHTTP(done, httptest.NewRequest(http.MethodGet, "/api/orders/"+order.ID+"?phone=13800138000", nil))
	if !strings.Contains(done.Body.String(), `"状态":"delivered"`) || !strings.Contains(done.Body.String(), "成片已交付") {
		t.Fatalf("交付后状态: %s", done.Body.String())
	}

	page := withCookies(httptest.NewRequest(http.MethodGet, "/admin/orders/"+order.ID, nil), cookies)
	pageRec := httptest.NewRecorder()
	router.ServeHTTP(pageRec, page)
	if pageRec.Code != http.StatusOK || !strings.Contains(pageRec.Body.String(), "成片交付") || !strings.Contains(pageRec.Body.String(), "明清宫苑原片") {
		t.Fatalf("预约详情页: %d %s", pageRec.Code, pageRec.Body.String())
	}

	del := withCookies(httptest.NewRequest(http.MethodPost, "/admin/orders/"+order.ID+"/delivery/"+item.ID+"/delete", nil), cookies)
	delRec := httptest.NewRecorder()
	router.ServeHTTP(delRec, del)
	if delRec.Code != http.StatusSeeOther {
		t.Fatalf("删除成片: %d %s", delRec.Code, delRec.Body.String())
	}
}

func TestExistingLooksEnrichedAfterSeed(t *testing.T) {
	db, _, _ := openSeededAdmin(t)
	var spots string
	var solo int
	if err := db.QueryRow(`SELECT recommended_spots, solo_price_yuan FROM looks WHERE number = '01'`).Scan(&spots, &solo); err != nil {
		t.Fatal(err)
	}
	if spots == "" || solo != 1280 {
		t.Fatalf("造型拍摄字段未写入: %s %d", spots, solo)
	}
}

func deliveryMultipart(t *testing.T, fields map[string]string, file []byte, field, filename string) (*bytes.Buffer, string) {
	t.Helper()
	var buf bytes.Buffer
	writer := multipart.NewWriter(&buf)
	for key, value := range fields {
		if err := writer.WriteField(key, value); err != nil {
			t.Fatal(err)
		}
	}
	if file != nil {
		part, err := writer.CreateFormFile(field, filename)
		if err != nil {
			t.Fatal(err)
		}
		if _, err := part.Write(file); err != nil {
			t.Fatal(err)
		}
	}
	if err := writer.Close(); err != nil {
		t.Fatal(err)
	}
	return &buf, writer.FormDataContentType()
}
