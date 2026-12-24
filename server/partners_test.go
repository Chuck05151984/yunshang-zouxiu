package main

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
)

func TestAdminCreateUpdatePausePartnerAndGuestSeesActiveOnly(t *testing.T) {
	gin.SetMode(gin.TestMode)
	_, router, _ := openSeededAdmin(t)

	guest := httptest.NewRecorder()
	router.ServeHTTP(guest, httptest.NewRequest(http.MethodGet, "/api/partner-places?城市=杭州", nil))
	if guest.Code != http.StatusOK {
		t.Fatalf("客人端列表: %d %s", guest.Code, guest.Body.String())
	}
	var initial partnerPlaceList
	if err := json.Unmarshal(guest.Body.Bytes(), &initial); err != nil {
		t.Fatal(err)
	}
	if len(initial.Places) != 3 || initial.Places[0].Name != "示例景区" {
		t.Fatalf("杭州示例地点不对: %+v", initial.Places)
	}

	token := loginTokenAt(t, router, "/admin/login")
	createBody := `{
		"名称":"西湖旅拍点",
		"合作类型":"旅拍点",
		"城市":"杭州",
		"列表说明":"湖边可约旅拍",
		"序号":"04",
		"图片名":"r8",
		"是否支持送到酒店":false,
		"可选取景点":["断桥"],
		"可约套餐编号":["package-travel"],
		"地址":"示例地址",
		"联系人":"阿宁"
	}`
	created := postJSON(t, router, "/admin/partner-places", createBody, token)
	if created.Code != http.StatusOK {
		t.Fatalf("新增合作地点: %d %s", created.Code, created.Body.String())
	}
	var place partnerPlace
	if err := json.Unmarshal(created.Body.Bytes(), &place); err != nil {
		t.Fatal(err)
	}
	if place.Name != "西湖旅拍点" || place.City != "杭州" || place.CooperationStatus != "合作中" {
		t.Fatalf("新增结果不对: %+v", place)
	}

	guestAfterCreate := httptest.NewRecorder()
	router.ServeHTTP(guestAfterCreate, httptest.NewRequest(http.MethodGet, "/api/partner-places?城市=杭州", nil))
	var afterCreate partnerPlaceList
	if err := json.Unmarshal(guestAfterCreate.Body.Bytes(), &afterCreate); err != nil {
		t.Fatal(err)
	}
	if len(afterCreate.Places) != 4 {
		t.Fatalf("新增后客人端条数 %d", len(afterCreate.Places))
	}

	updateBody := `{
		"名称":"西湖旅拍点（改）",
		"合作类型":"旅拍点",
		"城市":"杭州",
		"列表说明":"湖边可约旅拍",
		"序号":"04",
		"图片名":"r8",
		"是否支持送到酒店":true,
		"可选取景点":["断桥","苏堤"],
		"可约套餐编号":["package-travel","package-gathering"]
	}`
	updated := putAdminJSON(t, router, "/admin/partner-places/"+place.ID, updateBody, token)
	if updated.Code != http.StatusOK {
		t.Fatalf("修改合作地点: %d %s", updated.Code, updated.Body.String())
	}

	detail := httptest.NewRecorder()
	router.ServeHTTP(detail, httptest.NewRequest(http.MethodGet, "/api/partner-places/"+place.ID, nil))
	if detail.Code != http.StatusOK {
		t.Fatalf("客人端详情: %d %s", detail.Code, detail.Body.String())
	}
	var got partnerPlaceDetail
	if err := json.Unmarshal(detail.Body.Bytes(), &got); err != nil {
		t.Fatal(err)
	}
	if got.Name != "西湖旅拍点（改）" || !got.SupportsHotelDelivery || len(got.Spots) != 2 || len(got.Packages) != 2 {
		t.Fatalf("修改后详情不对: %+v", got)
	}
	if got.Packages[0].Name == "" || got.Packages[0].StartingPrice == 0 {
		t.Fatalf("可约套餐缺少名称或起步价: %+v", got.Packages)
	}

	paused := postJSON(t, router, "/admin/partner-places/"+place.ID+"/status", `{"合作状态":"已暂停"}`, token)
	if paused.Code != http.StatusOK {
		t.Fatalf("停用合作地点: %d %s", paused.Code, paused.Body.String())
	}

	guestAfterPause := httptest.NewRecorder()
	router.ServeHTTP(guestAfterPause, httptest.NewRequest(http.MethodGet, "/api/partner-places?城市=杭州", nil))
	var afterPause partnerPlaceList
	if err := json.Unmarshal(guestAfterPause.Body.Bytes(), &afterPause); err != nil {
		t.Fatal(err)
	}
	if len(afterPause.Places) != 3 {
		t.Fatalf("停用后客人端仍看到该地点: %+v", afterPause.Places)
	}
	for _, item := range afterPause.Places {
		if item.ID == place.ID {
			t.Fatalf("停用地点仍出现在客人端: %+v", item)
		}
	}

	pausedDetail := httptest.NewRecorder()
	router.ServeHTTP(pausedDetail, httptest.NewRequest(http.MethodGet, "/api/partner-places/"+place.ID, nil))
	if pausedDetail.Code != http.StatusNotFound || !strings.Contains(pausedDetail.Body.String(), "没有这个合作地点") {
		t.Fatalf("停用后详情: %d %s", pausedDetail.Code, pausedDetail.Body.String())
	}

	adminList := getAuth(t, router, "/admin/partner-places", token)
	if adminList.Code != http.StatusOK || !strings.Contains(adminList.Body.String(), "西湖旅拍点（改）") || !strings.Contains(adminList.Body.String(), "已暂停") {
		t.Fatalf("后台仍应看到停用地点: %d %s", adminList.Code, adminList.Body.String())
	}
}

func TestAdminPartnerPagesAndExistingSamplesStay(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db, router, _ := openSeededAdmin(t)

	var count int
	if err := db.QueryRow(`SELECT COUNT(*) FROM partners`).Scan(&count); err != nil {
		t.Fatal(err)
	}
	if count != 9 {
		t.Fatalf("示例合作地点条数 %d", count)
	}

	login := url.Values{"账号": {exampleAdminAccount}, "密码": {exampleAdminPassword}}
	req := httptest.NewRequest(http.MethodPost, "/admin/login", strings.NewReader(login.Encode()))
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	cookies := rec.Result().Cookies()

	page := withCookies(httptest.NewRequest(http.MethodGet, "/admin/partners", nil), cookies)
	pageRec := httptest.NewRecorder()
	router.ServeHTTP(pageRec, page)
	html := pageRec.Body.String()
	for _, text := range []string{"合作地点", "示例景区", "示例酒店", "示例旅拍点", "租赁店衣服", "预约与排班", "约拍拼团"} {
		if !strings.Contains(html, text) {
			t.Fatalf("合作地点页缺少 %s", text)
		}
	}
	if strings.Contains(html, "/后台") {
		t.Fatalf("英文合作地点页写了中文地址")
	}

	form := url.Values{
		"名称":       {"运河酒店"},
		"合作类型":     {"酒店"},
		"城市":       {"杭州"},
		"列表说明":     {"支持送到酒店"},
		"图片名":      {"p-gather"},
		"是否支持送到酒店": {"1"},
		"可约套餐":     {"package-basic", "package-gathering"},
	}
	create := withCookies(httptest.NewRequest(http.MethodPost, "/admin/partners", strings.NewReader(form.Encode())), cookies)
	create.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	createRec := httptest.NewRecorder()
	router.ServeHTTP(createRec, create)
	if createRec.Code != http.StatusSeeOther {
		t.Fatalf("页面新增合作地点: %d %s", createRec.Code, createRec.Body.String())
	}

	guest := httptest.NewRecorder()
	router.ServeHTTP(guest, httptest.NewRequest(http.MethodGet, "/api/partner-places?城市=杭州", nil))
	if !strings.Contains(guest.Body.String(), "运河酒店") {
		t.Fatalf("页面新增后客人端看不到: %s", guest.Body.String())
	}

	unauth := httptest.NewRecorder()
	router.ServeHTTP(unauth, httptest.NewRequest(http.MethodGet, "/admin/partner-places", nil))
	if unauth.Code != http.StatusUnauthorized {
		t.Fatalf("未登录后台接口: %d", unauth.Code)
	}
}

func TestGuestPartnerPlacesRejectPausedSample(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db, router, _ := openSeededAdmin(t)
	if _, err := db.Exec(`UPDATE partners SET cooperation_status = '已暂停' WHERE id = 'place-hangzhou-scenic'`); err != nil {
		t.Fatal(err)
	}
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/api/partner-places?城市=杭州", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("客人端列表: %d %s", rec.Code, rec.Body.String())
	}
	if strings.Contains(rec.Body.String(), "示例景区") {
		t.Fatalf("已暂停景区仍返回给客人端: %s", rec.Body.String())
	}
	detail := httptest.NewRecorder()
	router.ServeHTTP(detail, httptest.NewRequest(http.MethodGet, "/api/partner-places/place-hangzhou-scenic", nil))
	if detail.Code != http.StatusNotFound {
		t.Fatalf("已暂停详情: %d %s", detail.Code, detail.Body.String())
	}
}

func putAdminJSON(t *testing.T, router http.Handler, path, body, token string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(http.MethodPut, path, strings.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	if token != "" {
		req.Header.Set("后台登录信息", token)
	}
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	return rec
}
