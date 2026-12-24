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

// 测试里用的正式账号。这不是服务器上的运营密码。
const (
	testFormalAccount  = "ops-test"
	testFormalPassword = "not-a-real-password"
)

func TestLoadAdminCredentials(t *testing.T) {
	t.Run("未设置时不开放示例账号", func(t *testing.T) {
		t.Setenv("YUNSHANG_ENV", "")
		t.Setenv("YUNSHANG_ADMIN_ACCOUNT", "")
		t.Setenv("YUNSHANG_ADMIN_PASSWORD", "")
		got := loadAdminCredentials()
		if got.ready || got.example || got.matches(exampleAdminAccount, exampleAdminPassword) {
			t.Fatal("没设置环境变量时仍可用示例账号登录")
		}
	})

	t.Run("生产方式没有账号时不开放", func(t *testing.T) {
		t.Setenv("YUNSHANG_ENV", "production")
		t.Setenv("YUNSHANG_ADMIN_ACCOUNT", "")
		t.Setenv("YUNSHANG_ADMIN_PASSWORD", "")
		got := loadAdminCredentials()
		if got.ready || got.example || got.matches(exampleAdminAccount, exampleAdminPassword) {
			t.Fatal("生产方式没有正式账号时仍可用示例账号登录")
		}
	})

	t.Run("不认识的环境值按生产处理", func(t *testing.T) {
		t.Setenv("YUNSHANG_ENV", "staging")
		t.Setenv("YUNSHANG_ADMIN_ACCOUNT", "")
		t.Setenv("YUNSHANG_ADMIN_PASSWORD", "")
		got := loadAdminCredentials()
		if got.ready || got.example {
			t.Fatal("不是 local 时仍开放了示例账号")
		}
	})

	t.Run("本机且没有正式账号时用示例", func(t *testing.T) {
		t.Setenv("YUNSHANG_ENV", "local")
		t.Setenv("YUNSHANG_PRODUCTION", "")
		t.Setenv("YUNSHANG_ADMIN_ACCOUNT", "")
		t.Setenv("YUNSHANG_ADMIN_PASSWORD", "   ")
		got := loadAdminCredentials()
		if !got.ready || !got.example || !got.matches(exampleAdminAccount, exampleAdminPassword) {
			t.Fatal("本机模式没有用示例账号")
		}
	})

	t.Run("只设置账号不算正式账号", func(t *testing.T) {
		t.Setenv("YUNSHANG_ENV", "local")
		t.Setenv("YUNSHANG_ADMIN_ACCOUNT", testFormalAccount)
		t.Setenv("YUNSHANG_ADMIN_PASSWORD", "")
		got := loadAdminCredentials()
		if !got.incomplete || got.ready || got.example || got.matches(exampleAdminAccount, exampleAdminPassword) {
			t.Fatal("只设置了账号，却开放了登录")
		}
	})

	t.Run("正式账号启用后示例账号无效", func(t *testing.T) {
		t.Setenv("YUNSHANG_ENV", "local")
		t.Setenv("YUNSHANG_ADMIN_ACCOUNT", "  "+testFormalAccount+"  ")
		t.Setenv("YUNSHANG_ADMIN_PASSWORD", testFormalPassword)
		got := loadAdminCredentials()
		if !got.ready || got.example {
			t.Fatal("正式账号没有生效，或仍标成示例账号")
		}
		if !got.matches(testFormalAccount, testFormalPassword) {
			t.Fatal("正式账号不能登录")
		}
		if got.matches(exampleAdminAccount, exampleAdminPassword) {
			t.Fatal("设置正式账号后示例账号仍能登录")
		}
	})

	t.Run("生产方式只用正式账号", func(t *testing.T) {
		t.Setenv("YUNSHANG_ENV", "production")
		t.Setenv("YUNSHANG_PRODUCTION", "")
		t.Setenv("YUNSHANG_ADMIN_ACCOUNT", testFormalAccount)
		t.Setenv("YUNSHANG_ADMIN_PASSWORD", testFormalPassword)
		got := loadAdminCredentials()
		if !got.matches(testFormalAccount, testFormalPassword) || got.matches(exampleAdminAccount, exampleAdminPassword) || got.example {
			t.Fatal("生产方式的账号核对不对")
		}
	})

	t.Run("正式开关盖过本机模式", func(t *testing.T) {
		t.Setenv("YUNSHANG_ENV", "local")
		t.Setenv("YUNSHANG_PRODUCTION", "1")
		t.Setenv("YUNSHANG_ADMIN_ACCOUNT", "")
		t.Setenv("YUNSHANG_ADMIN_PASSWORD", "")
		got := loadAdminCredentials()
		if got.ready || got.example || got.matches(exampleAdminAccount, exampleAdminPassword) {
			t.Fatal("YUNSHANG_PRODUCTION=1 时仍开放了示例账号")
		}
	})
}

func TestProductionLoginRejectsExampleAccount(t *testing.T) {
	gin.SetMode(gin.TestMode)
	t.Setenv("YUNSHANG_ENV", "production")
	t.Setenv("YUNSHANG_ADMIN_ACCOUNT", testFormalAccount)
	t.Setenv("YUNSHANG_ADMIN_PASSWORD", testFormalPassword)
	_, router, _ := openAdmin(t)

	page := httptest.NewRequest(http.MethodGet, "/后台/登录", nil)
	pageRec := httptest.NewRecorder()
	router.ServeHTTP(pageRec, page)
	html := pageRec.Body.String()
	if !strings.Contains(html, "请使用运营账号登录") || !strings.Contains(html, "请输入账号") {
		t.Fatalf("正式登录页提示不对: %s", html)
	}
	if strings.Contains(html, "第一版使用示例账号") || strings.Contains(html, "请输入示例账号") || strings.Contains(html, exampleAdminPassword) {
		t.Fatalf("正式登录页仍在提示示例账号")
	}

	example := postJSON(t, router, "/后台/登录", `{"账号":"`+exampleAdminAccount+`","密码":"`+exampleAdminPassword+`"}`, "")
	if example.Code != http.StatusUnauthorized || strings.Contains(example.Body.String(), "后台登录信息") {
		t.Fatalf("示例账号在正式环境下登录成功: %d %s", example.Code, example.Body.String())
	}

	ok := postJSON(t, router, "/后台/登录", `{"账号":"`+testFormalAccount+`","密码":"`+testFormalPassword+`"}`, "")
	if ok.Code != http.StatusOK || !strings.Contains(ok.Body.String(), "已登录") {
		t.Fatalf("正式账号不能登录: %d %s", ok.Code, ok.Body.String())
	}
	var logged struct {
		Token string `json:"后台登录信息"`
	}
	if err := json.Unmarshal(ok.Body.Bytes(), &logged); err != nil || logged.Token == "" {
		t.Fatalf("正式登录没有后台登录信息: %s", ok.Body.String())
	}
	shops := getAuth(t, router, "/后台/租赁店", logged.Token)
	if shops.Code != http.StatusOK {
		t.Fatalf("正式登录后进不了后台: %d %s", shops.Code, shops.Body.String())
	}
}

func TestProductionWithoutCredentialsKeepsAdminClosed(t *testing.T) {
	gin.SetMode(gin.TestMode)
	t.Setenv("YUNSHANG_ENV", "production")
	t.Setenv("YUNSHANG_ADMIN_ACCOUNT", "")
	t.Setenv("YUNSHANG_ADMIN_PASSWORD", "")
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
	if lookRec.Code != http.StatusOK {
		t.Fatalf("首页走秀造型: %d %s", lookRec.Code, lookRec.Body.String())
	}
	privacyReq := httptest.NewRequest(http.MethodGet, "/privacy/", nil)
	privacyRec := httptest.NewRecorder()
	router.ServeHTTP(privacyRec, privacyReq)
	if privacyRec.Code != http.StatusOK || !strings.Contains(privacyRec.Body.String(), "运营方：王崇") {
		t.Fatalf("隐私政策: %d", privacyRec.Code)
	}

	page := httptest.NewRequest(http.MethodGet, "/后台/登录", nil)
	pageRec := httptest.NewRecorder()
	router.ServeHTTP(pageRec, page)
	if !strings.Contains(pageRec.Body.String(), "后台暂未开放") || strings.Contains(pageRec.Body.String(), exampleAdminPassword) {
		t.Fatalf("未配置时的登录页不对")
	}

	for _, body := range []string{
		`{"账号":"` + exampleAdminAccount + `","密码":"` + exampleAdminPassword + `"}`,
		`{"账号":"` + testFormalAccount + `","密码":"` + testFormalPassword + `"}`,
	} {
		rec := postJSON(t, router, "/后台/登录", body, "")
		if rec.Code != http.StatusUnauthorized || !strings.Contains(rec.Body.String(), "后台登录还没有设置") || strings.Contains(rec.Body.String(), "后台登录信息") {
			t.Fatalf("没有正式账号时仍开放了登录: %d %s", rec.Code, rec.Body.String())
		}
	}

	form := url.Values{"账号": {exampleAdminAccount}, "密码": {exampleAdminPassword}}
	req := httptest.NewRequest(http.MethodPost, "/后台/登录", strings.NewReader(form.Encode()))
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	if rec.Code != http.StatusUnauthorized || locationOf(rec) == "/后台" {
		t.Fatalf("页面登录被放开: %d %s", rec.Code, locationOf(rec))
	}

	shops := httptest.NewRequest(http.MethodGet, "/后台/租赁店", nil)
	shopsRec := httptest.NewRecorder()
	router.ServeHTTP(shopsRec, shops)
	if shopsRec.Code != http.StatusUnauthorized {
		t.Fatalf("未配置时能看店铺: %d", shopsRec.Code)
	}
}

func TestResolveStorage(t *testing.T) {
	t.Setenv("YUNSHANG_STORAGE", "")
	got, err := resolveStorage("/var/example-root")
	if err != nil {
		t.Fatal(err)
	}
	if got != "/var/example-root/storage" {
		t.Fatalf("默认照片目录是 %s", got)
	}

	dir := t.TempDir()
	t.Setenv("YUNSHANG_STORAGE", dir)
	got, err = resolveStorage("/var/example-root")
	if err != nil {
		t.Fatal(err)
	}
	if got != dir {
		t.Fatalf("YUNSHANG_STORAGE 没有生效: %s", got)
	}
}
