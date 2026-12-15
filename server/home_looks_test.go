package main

import (
	"database/sql"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"path/filepath"
	"runtime"
	"strings"
	"testing"

	"github.com/Chuck05151984/yunshang-zouxiu/server/internal/seed"
	"github.com/Chuck05151984/yunshang-zouxiu/server/internal/store"
	"github.com/gin-gonic/gin"
)

// 和 iOS SampleData.homeRunwayLooks 的六套一致。
// 翠色临风起步价是 680，不是清单相加的 1000。窄袖晚风是 820，不是相加的 880。
var clientHomeLooks = []homeLook{
	{Number: "01", Name: "齐胸春罗", Category: "唐制", ItemCount: 5, StartingPrice: 720, ImageName: "look-01"},
	{Number: "02", Name: "翠色临风", Category: "明制", ItemCount: 6, StartingPrice: 680, ImageName: "look-02"},
	{Number: "03", Name: "宋韵清浅", Category: "宋制", ItemCount: 3, StartingPrice: 560, ImageName: "look-03"},
	{Number: "04", Name: "马面秋声", Category: "明制", ItemCount: 4, StartingPrice: 760, ImageName: "look-04"},
	{Number: "05", Name: "窄袖晚风", Category: "唐制", ItemCount: 5, StartingPrice: 820, ImageName: "look-05"},
	{Number: "06", Name: "凤冠仪成", Category: "仪式", ItemCount: 6, StartingPrice: 1680, ImageName: "look-06"},
}

func TestHomeLooksMatchClient(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db := openLookDB(t)
	router := newRouter(db)

	body := getLooks(t, router, "")
	assertLooksJSON(t, body, clientHomeLooks)
	if strings.Contains(body, "齐胸襦裙") || strings.Contains(body, "对应的套餐") || strings.Contains(body, "\"number\"") {
		t.Fatalf("返回了这一步不该带的内容: %s", body)
	}

	all := getLooks(t, router, "全部")
	assertLooksJSON(t, all, clientHomeLooks)
	spaced := getLooks(t, router, "  全部  ")
	assertLooksJSON(t, spaced, clientHomeLooks)

	assertLooksJSON(t, getLooks(t, router, "唐制"), filterLooks("唐制"))
	assertLooksJSON(t, getLooks(t, router, "宋制"), filterLooks("宋制"))
	assertLooksJSON(t, getLooks(t, router, "明制"), filterLooks("明制"))
	assertLooksJSON(t, getLooks(t, router, "仪式"), filterLooks("仪式"))

	for _, category := range []string{"清制", "唐", "日常"} {
		rec := requestLooks(t, router, category)
		if rec.Code != http.StatusBadRequest {
			t.Fatalf("分类 %s 状态码 %d，想要 400", category, rec.Code)
		}
		if !strings.Contains(rec.Body.String(), homeLookCategoryHint) {
			t.Fatalf("分类 %s 的提示是 %s", category, rec.Body.String())
		}
		if strings.Contains(rec.Body.String(), "齐胸春罗") {
			t.Fatalf("不认识的分类仍返回了造型: %s", rec.Body.String())
		}
	}

	sample := loadLookSample(t)
	again, err := seed.Apply(db, sample)
	if err != nil {
		t.Fatal(err)
	}
	if again.Total() != 0 {
		t.Fatalf("再次写入示例数据不应新增，实际 %+v", again)
	}
	assertLooksJSON(t, getLooks(t, router, ""), clientHomeLooks)

	healthReq := httptest.NewRequest(http.MethodGet, "/health", nil)
	healthRec := httptest.NewRecorder()
	router.ServeHTTP(healthRec, healthReq)
	if healthRec.Code != http.StatusOK || !strings.Contains(healthRec.Body.String(), "运行中") {
		t.Fatalf("健康检查异常: %d %s", healthRec.Code, healthRec.Body.String())
	}
	if strings.Contains(healthRec.Body.String(), "齐胸春罗") {
		t.Fatalf("健康检查带出了造型: %s", healthRec.Body.String())
	}
}

func TestHomeLooksEmptyDatabaseReturnsEmptyArray(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db, err := store.Open(filepath.Join(t.TempDir(), "empty.sqlite"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	router := newRouter(db)
	body := strings.TrimSpace(getLooks(t, router, ""))
	if body != "[]" {
		t.Fatalf("空库应返回 []，实际 %s", body)
	}
}

func TestHomeLooksReportsDatabaseError(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db := openLookDB(t)
	if err := db.Close(); err != nil {
		t.Fatal(err)
	}
	router := newRouter(db)
	rec := requestLooks(t, router, "")
	if rec.Code != http.StatusInternalServerError {
		t.Fatalf("状态码 %d", rec.Code)
	}
	if !strings.Contains(rec.Body.String(), "暂时读不到首页走秀造型") {
		t.Fatalf("响应是 %s", rec.Body.String())
	}
}

func filterLooks(category string) []homeLook {
	var got []homeLook
	for _, look := range clientHomeLooks {
		if look.Category == category {
			got = append(got, look)
		}
	}
	return got
}

func getLooks(t *testing.T, router http.Handler, category string) string {
	t.Helper()
	rec := requestLooks(t, router, category)
	if rec.Code != http.StatusOK {
		t.Fatalf("分类 %q 状态码 %d，响应 %s", category, rec.Code, rec.Body.String())
	}
	return rec.Body.String()
}

func requestLooks(t *testing.T, router http.Handler, category string) *httptest.ResponseRecorder {
	t.Helper()
	path := homeLooksPath
	if category != "" {
		path += "?分类=" + url.QueryEscape(category)
	}
	req := httptest.NewRequest(http.MethodGet, path, nil)
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	return rec
}

func assertLooksJSON(t *testing.T, body string, want []homeLook) {
	t.Helper()
	if want == nil {
		want = []homeLook{}
	}
	encoded, err := json.Marshal(want)
	if err != nil {
		t.Fatal(err)
	}
	if strings.TrimSpace(body) != string(encoded) {
		t.Fatalf("响应\n%s\n想要\n%s", body, encoded)
	}
}

func openLookDB(t *testing.T) *sql.DB {
	t.Helper()
	db, err := store.Open(filepath.Join(t.TempDir(), "yunshang.sqlite"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	sample := loadLookSample(t)
	if _, err := seed.Apply(db, sample); err != nil {
		t.Fatal(err)
	}
	return db
}

func loadLookSample(t *testing.T) seed.File {
	t.Helper()
	_, file, _, ok := runtime.Caller(0)
	if !ok {
		t.Fatal("找不到测试文件路径")
	}
	loaded, err := seed.Load(filepath.Join(filepath.Dir(file), "sample", "sample.json"))
	if err != nil {
		t.Fatal(err)
	}
	return loaded
}
