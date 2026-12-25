package main

import (
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"runtime"
	"strings"
	"testing"

	"github.com/Chuck05151984/yunshang-zouxiu/server/internal/seed"
	"github.com/Chuck05151984/yunshang-zouxiu/server/internal/store"
	"github.com/gin-gonic/gin"
)

func TestHealthOnlyConfirmsStartup(t *testing.T) {
	gin.SetMode(gin.TestMode)
	_, file, _, ok := runtime.Caller(0)
	if !ok {
		t.Fatal("找不到测试文件路径")
	}
	db, err := store.Open(filepath.Join(t.TempDir(), "yunshang.sqlite"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	sample, err := seed.Load(filepath.Join(filepath.Dir(file), "sample", "sample.json"))
	if err != nil {
		t.Fatal(err)
	}
	if _, err := seed.Apply(db, sample); err != nil {
		t.Fatal(err)
	}

	router := gin.New()
	router.GET("/health", health(db))
	req := httptest.NewRequest(http.MethodGet, "/health", nil)
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("状态码 %d", rec.Code)
	}
	body := rec.Body.String()
	if !strings.Contains(body, "运行中") {
		t.Fatalf("响应是 %s", body)
	}
	if strings.Contains(body, "基础体验") || strings.Contains(body, "套餐") {
		t.Fatalf("健康检查带出了业务数据: %s", body)
	}
}
