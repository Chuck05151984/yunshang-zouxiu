package main

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"sync"
	"testing"

	"github.com/gin-gonic/gin"
)

func TestBuddyPlazaCreateJoinFullLeave(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db, router, _ := openSeededAdmin(t)
	if n, err := seedBuddyGroups(db); err != nil || n != 3 {
		t.Fatalf("示例拼拍团: %d %v", n, err)
	}
	if n, err := seedBuddyGroups(db); err != nil || n != 0 {
		t.Fatalf("示例拼拍团重复插入: %d %v", n, err)
	}

	list := httptest.NewRecorder()
	router.ServeHTTP(list, httptest.NewRequest(http.MethodGet, "/api/buddy-groups", nil))
	if list.Code != http.StatusOK {
		t.Fatalf("广场列表: %d %s", list.Code, list.Body.String())
	}
	if strings.Contains(list.Body.String(), "13700001001") || strings.Contains(list.Body.String(), `"手机号"`) {
		t.Fatalf("广场列表泄露手机号: %s", list.Body.String())
	}
	if !strings.Contains(list.Body.String(), "招募口令") || !strings.Contains(list.Body.String(), "每人立省") {
		t.Fatalf("广场列表缺少海报字段: %s", list.Body.String())
	}

	filtered := httptest.NewRecorder()
	router.ServeHTTP(filtered, httptest.NewRequest(http.MethodGet, "/api/buddy-groups?shoot_date=2026-12-28&scenic_spot=秦王宫&session=morning_0630", nil))
	if filtered.Code != http.StatusOK || !strings.Contains(filtered.Body.String(), "PTDEMO01") {
		t.Fatalf("筛选广场: %d %s", filtered.Code, filtered.Body.String())
	}

	created := postJSON(t, router, "/api/buddy-groups", `{
		"手机号":"13900001111","姓名":"青禾","造型编号":"01","拍摄日期":"2026-12-31",
		"黄金光线场次":"sunset_1400","横店景点":"广州街·香港街","身高厘米":166,"体重公斤":51,
		"服装尺码":"M","目标人数":2,"搭子要求":"一起拍港风街景"
	}`, "")
	if created.Code != http.StatusOK {
		t.Fatalf("发起拼拍: %d %s", created.Code, created.Body.String())
	}
	var createdBody struct {
		Group buddyGroupDetail `json:"拼拍团"`
		Order bookingOrder     `json:"预约订单"`
	}
	if err := json.Unmarshal(created.Body.Bytes(), &createdBody); err != nil {
		t.Fatal(err)
	}
	if createdBody.Order.BookingMode != bookingModeBuddyInit || createdBody.Order.BuddyGroupID != createdBody.Group.ID {
		t.Fatalf("发起订单模式不对: %+v", createdBody.Order)
	}
	if createdBody.Group.BuddyPrice != 1080 || createdBody.Group.Savings != 200 {
		t.Fatalf("拼拍价不对: %+v", createdBody.Group.buddyGroupCard)
	}
	if createdBody.Order.GuestPhone != "13900001111" {
		t.Fatalf("发起人自己的订单应保留手机号")
	}

	dup := postJSON(t, router, "/api/buddy-groups/"+createdBody.Group.ID+"/join", `{
		"手机号":"13900001111","姓名":"青禾","身高厘米":166,"体重公斤":51,"服装尺码":"M"
	}`, "")
	if dup.Code != http.StatusBadRequest || !strings.Contains(dup.Body.String(), "同一手机号不能重复加入同一团") {
		t.Fatalf("重复加入: %d %s", dup.Code, dup.Body.String())
	}

	joined := postJSON(t, router, "/api/buddy-groups/"+createdBody.Group.ID+"/join", `{
		"手机号":"13900002222","姓名":"南枝","身高厘米":170,"体重公斤":55,"服装尺码":"S"
	}`, "")
	if joined.Code != http.StatusOK {
		t.Fatalf("加入拼拍: %d %s", joined.Code, joined.Body.String())
	}
	var joinBody struct {
		Group buddyGroupDetail `json:"拼拍团"`
		Order bookingOrder     `json:"预约订单"`
	}
	if err := json.Unmarshal(joined.Body.Bytes(), &joinBody); err != nil {
		t.Fatal(err)
	}
	if joinBody.Order.BookingMode != bookingModeBuddyJoin || joinBody.Group.Status != buddyStatusFull || joinBody.Group.CurrentSize != 2 {
		t.Fatalf("满员状态不对: %+v %+v", joinBody.Group.buddyGroupCard, joinBody.Order)
	}

	detail := httptest.NewRecorder()
	router.ServeHTTP(detail, httptest.NewRequest(http.MethodGet, "/api/buddy-groups/"+createdBody.Group.ID, nil))
	if detail.Code != http.StatusOK || strings.Contains(detail.Body.String(), "13900001111") || strings.Contains(detail.Body.String(), "13900002222") {
		t.Fatalf("详情泄露手机号: %d %s", detail.Code, detail.Body.String())
	}
	if !strings.Contains(detail.Body.String(), "青*") || !strings.Contains(detail.Body.String(), "分享文案") {
		t.Fatalf("详情缺少脱敏名或分享文案: %s", detail.Body.String())
	}

	full := postJSON(t, router, "/api/buddy-groups/"+createdBody.Group.ID+"/join", `{
		"手机号":"13900003333","姓名":"晚舟","身高厘米":168,"体重公斤":53,"服装尺码":"M"
	}`, "")
	if full.Code != http.StatusBadRequest || !strings.Contains(full.Body.String(), "不能加入") {
		t.Fatalf("满员后再加入: %d %s", full.Code, full.Body.String())
	}

	leave := postJSON(t, router, "/api/buddy-groups/"+createdBody.Group.ID+"/leave", `{"手机号":"13900002222"}`, "")
	if leave.Code != http.StatusOK || !strings.Contains(leave.Body.String(), "已退出拼拍") {
		t.Fatalf("退出拼拍: %d %s", leave.Code, leave.Body.String())
	}
	after := httptest.NewRecorder()
	router.ServeHTTP(after, httptest.NewRequest(http.MethodGet, "/api/buddy-groups/"+createdBody.Group.ID, nil))
	if !strings.Contains(after.Body.String(), `"拼团状态":"招募中"`) || !strings.Contains(after.Body.String(), `"当前人数":1`) {
		t.Fatalf("退出后未释放名额: %s", after.Body.String())
	}

	solo := postJSON(t, router, "/api/orders", `{
		"手机号":"13800138000","姓名":"阿宁","造型编号":"01","拍摄日期":"2026-12-25",
		"黄金光线场次":"morning_0630","横店景点":"秦王宫","预约模式":"buddy_init",
		"身高厘米":165,"体重公斤":52,"服装尺码":"M"
	}`, "")
	if solo.Code != http.StatusBadRequest || !strings.Contains(solo.Body.String(), "双人同行预约将在后续版本开放") {
		t.Fatalf("单人预约接口仍应拒绝拼拍模式: %d %s", solo.Code, solo.Body.String())
	}
}

func TestBuddyJoinConcurrentAndInitiatorLeave(t *testing.T) {
	gin.SetMode(gin.TestMode)
	_, router, _ := openSeededAdmin(t)
	created := postJSON(t, router, "/api/buddy-groups", `{
		"手机号":"13900004444","姓名":"清晏","造型编号":"03","拍摄日期":"2026-12-27",
		"黄金光线场次":"morning_0630","横店景点":"清明上河图","身高厘米":160,"体重公斤":48,
		"服装尺码":"S","目标人数":2
	}`, "")
	if created.Code != http.StatusOK {
		t.Fatalf("发起拼拍: %d %s", created.Code, created.Body.String())
	}
	var createdBody struct {
		Group buddyGroupDetail `json:"拼拍团"`
	}
	if err := json.Unmarshal(created.Body.Bytes(), &createdBody); err != nil {
		t.Fatal(err)
	}

	var wg sync.WaitGroup
	results := make([]*httptest.ResponseRecorder, 2)
	phones := []string{"13900005555", "13900006666"}
	for i := range phones {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			results[i] = postJSON(t, router, "/api/buddy-groups/"+createdBody.Group.ID+"/join", `{
				"手机号":"`+phones[i]+`","姓名":"搭子","身高厘米":165,"体重公斤":52,"服装尺码":"M"
			}`, "")
		}(i)
	}
	wg.Wait()
	ok, fail := 0, 0
	for _, rec := range results {
		if rec.Code == http.StatusOK {
			ok++
		} else {
			fail++
		}
	}
	if ok != 1 || fail != 1 {
		t.Fatalf("并发加入应一成一败: ok=%d fail=%d %s %s", ok, fail, results[0].Body.String(), results[1].Body.String())
	}

	leave := postJSON(t, router, "/api/buddy-groups/"+createdBody.Group.ID+"/leave", `{"手机号":"13900004444"}`, "")
	if leave.Code != http.StatusOK {
		t.Fatalf("发起人退出: %d %s", leave.Code, leave.Body.String())
	}
}

func TestAdminBuddyGroupScheduleSync(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db, router, _ := openSeededAdmin(t)
	if _, err := seedBuddyGroups(db); err != nil {
		t.Fatal(err)
	}

	login := httptest.NewRequest(http.MethodPost, "/admin/login", strings.NewReader(url.Values{
		"账号": {"yunying"}, "密码": {"shili123"},
	}.Encode()))
	login.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	loginRec := httptest.NewRecorder()
	router.ServeHTTP(loginRec, login)
	cookies := loginRec.Result().Cookies()

	bare := httptest.NewRecorder()
	router.ServeHTTP(bare, httptest.NewRequest(http.MethodGet, "/admin/buddy-groups", nil))
	if bare.Code != http.StatusFound || locationOf(bare) != "/admin/login" {
		t.Fatalf("未登录打开拼团页: %d %s", bare.Code, locationOf(bare))
	}

	list := withCookies(httptest.NewRequest(http.MethodGet, "/admin/buddy-groups?状态=已满员&日期=2026-12-29", nil), cookies)
	listRec := httptest.NewRecorder()
	router.ServeHTTP(listRec, list)
	if listRec.Code != http.StatusOK || !strings.Contains(listRec.Body.String(), "约拍拼团") || !strings.Contains(listRec.Body.String(), "PTDEMO02") {
		t.Fatalf("拼团列表: %d %s", listRec.Code, listRec.Body.String())
	}
	if !strings.Contains(listRec.Body.String(), "2/2") {
		t.Fatalf("人数进度: %s", listRec.Body.String())
	}

	cn := withCookies(httptest.NewRequest(http.MethodGet, "/后台/拼团", nil), cookies)
	cnRec := httptest.NewRecorder()
	router.ServeHTTP(cnRec, cn)
	if cnRec.Code != http.StatusOK || !strings.Contains(cnRec.Body.String(), "约拍拼团") {
		t.Fatalf("中文拼团页: %d %s", cnRec.Code, cnRec.Body.String())
	}

	form := url.Values{
		"妆造工作室": {"横店云裳妆造馆"}, "工作室地址": {"横店镇康庄路示例 18 号"},
		"建议到达时间": {"13:05"}, "摄影师": {"阿年"}, "专车接驳安排": {"白色商务车统一接送"},
	}
	save := withCookies(httptest.NewRequest(http.MethodPost, "/admin/buddy-groups/buddy-demo-mingqing/schedule", strings.NewReader(form.Encode())), cookies)
	save.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	saveRec := httptest.NewRecorder()
	router.ServeHTTP(saveRec, save)
	if saveRec.Code != http.StatusSeeOther {
		t.Fatalf("整团排班: %d %s", saveRec.Code, saveRec.Body.String())
	}

	rows, err := db.Query(`SELECT guest_phone, studio_hub_name, studio_hub_address, meet_time, stylist_note, shuttle_note
		FROM booking_orders WHERE buddy_group_id = 'buddy-demo-mingqing' AND status != 'canceled'`)
	if err != nil {
		t.Fatal(err)
	}
	defer rows.Close()
	count := 0
	for rows.Next() {
		var phone, studio, addr, meet, stylist, shuttle string
		if err := rows.Scan(&phone, &studio, &addr, &meet, &stylist, &shuttle); err != nil {
			t.Fatal(err)
		}
		if studio != "横店云裳妆造馆" || addr != "横店镇康庄路示例 18 号" || meet != "13:05" || shuttle != "白色商务车统一接送" || !strings.Contains(stylist, "阿年") {
			t.Fatalf("成员排班未同步: %s %s %s %s %s %s", phone, studio, addr, meet, stylist, shuttle)
		}
		count++
	}
	if count != 2 {
		t.Fatalf("同步成员数 %d", count)
	}

	statusForm := url.Values{"拼团状态": {buddyStatusFormed}}
	statusReq := withCookies(httptest.NewRequest(http.MethodPost, "/admin/buddy-groups/buddy-demo-mingqing/status", strings.NewReader(statusForm.Encode())), cookies)
	statusReq.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	statusRec := httptest.NewRecorder()
	router.ServeHTTP(statusRec, statusReq)
	if statusRec.Code != http.StatusSeeOther {
		t.Fatalf("修改拼团状态: %d %s", statusRec.Code, statusRec.Body.String())
	}

	page := withCookies(httptest.NewRequest(http.MethodGet, "/admin/buddy-groups/buddy-demo-mingqing", nil), cookies)
	pageRec := httptest.NewRecorder()
	router.ServeHTTP(pageRec, page)
	if pageRec.Code != http.StatusOK || !strings.Contains(pageRec.Body.String(), "一键同步整团排班") || !strings.Contains(pageRec.Body.String(), "已成团") {
		t.Fatalf("拼团详情页: %d %s", pageRec.Code, pageRec.Body.String())
	}

	orders := withCookies(httptest.NewRequest(http.MethodGet, "/admin/orders", nil), cookies)
	ordersRec := httptest.NewRecorder()
	router.ServeHTTP(ordersRec, orders)
	if ordersRec.Code != http.StatusOK || !strings.Contains(ordersRec.Body.String(), "预约与排班") {
		t.Fatalf("预约页仍应可用: %d", ordersRec.Code)
	}
}
