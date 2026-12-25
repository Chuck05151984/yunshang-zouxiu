package main

import (
	"crypto/rand"
	"crypto/subtle"
	"encoding/hex"
	"log"
	"net/http"
	"os"
	"strings"
	"sync"
	"time"

	"github.com/gin-gonic/gin"
)

// 第一版示例账号。产品文档没有给出具体账号和密码，这里临时选定。
// 只在本机模式、并且没有设置正式账号时使用。正式服务器不使用这组账号。
// 怎么区分本机和生产，见 loadAdminCredentials。
const (
	exampleAdminAccount  = "yunying"
	exampleAdminPassword = "shili123"
	adminCookieName      = "yunshang_admin"
	adminSessionTTL      = 24 * time.Hour
)

// adminCredentials 是这一次进程用来核对后台登录的账号。
// ready 为 false 时，任何账号都不能登录，包括示例账号。
// example 为 true 时，用的是写在程序里的示例账号，只应出现在本机模式。
type adminCredentials struct {
	account    string
	password   string
	ready      bool
	example    bool
	incomplete bool
}

func (a adminCredentials) matches(account, password string) bool {
	if !a.ready || a.account == "" || a.password == "" {
		return false
	}
	accountOK := subtle.ConstantTimeCompare([]byte(account), []byte(a.account)) == 1
	passwordOK := subtle.ConstantTimeCompare([]byte(password), []byte(a.password)) == 1
	return accountOK && passwordOK
}

// explicitLocal 表示这次启动明确声明自己是本机开发。
// 只认 YUNSHANG_ENV=local，并且没有 YUNSHANG_PRODUCTION=1。
// 监听 127.0.0.1 不算本机模式：正式服务器也只监听本机，再由 Nginx 转发。
func explicitLocal() bool {
	if productionLocked() {
		return false
	}
	return strings.EqualFold(strings.TrimSpace(os.Getenv("YUNSHANG_ENV")), "local")
}

// productionLocked 为真时，一律按正式服务器处理，不再接受本机示例账号。
// systemd 服务文件里会设置 YUNSHANG_PRODUCTION=1。账号文件即使误写了 YUNSHANG_ENV=local，也盖不过这个开关。
func productionLocked() bool {
	switch strings.ToLower(strings.TrimSpace(os.Getenv("YUNSHANG_PRODUCTION"))) {
	case "1", "true", "yes", "production":
		return true
	default:
		return false
	}
}

// loadAdminCredentials 决定后台用哪组账号。
//
//  1. YUNSHANG_ADMIN_ACCOUNT 和 YUNSHANG_ADMIN_PASSWORD 都设置了：只用这一组。示例账号不能登录。本机和生产都一样。
//  2. 两个只设置了一个：后台不开放，不用示例账号。
//  3. 两个都没设置，并且 YUNSHANG_ENV=local：用示例账号。这是本机试用。
//  4. 两个都没设置，并且不是 local（没设置、production、或其他值）：后台不开放，不用示例账号。
//  5. YUNSHANG_PRODUCTION=1 时按正式服务器处理。这时即使 YUNSHANG_ENV=local，也不使用示例账号。
//
// 没写 YUNSHANG_ENV 时按第 4 条处理。正式服务器漏写环境变量时，也不会把示例账号暴露出去。
func loadAdminCredentials() adminCredentials {
	account, hasAccount := lookupSecret("YUNSHANG_ADMIN_ACCOUNT")
	password, hasPassword := lookupSecret("YUNSHANG_ADMIN_PASSWORD")
	if hasAccount && hasPassword {
		return adminCredentials{account: account, password: password, ready: true}
	}
	if hasAccount || hasPassword {
		return adminCredentials{incomplete: true}
	}
	if explicitLocal() {
		return adminCredentials{
			account:  exampleAdminAccount,
			password: exampleAdminPassword,
			ready:    true,
			example:  true,
		}
	}
	return adminCredentials{}
}

// lookupSecret 把空字符串和只有空白的值当成没设置。
// 账号会去掉首尾空白。密码保留原文，避免把故意留的空格删掉。
func lookupSecret(key string) (string, bool) {
	value, ok := os.LookupEnv(key)
	if !ok || strings.TrimSpace(value) == "" {
		return "", false
	}
	if key == "YUNSHANG_ADMIN_ACCOUNT" {
		return strings.TrimSpace(value), true
	}
	return value, true
}

func logAdminCredentials(auth adminCredentials) {
	switch {
	case auth.incomplete:
		log.Printf("后台登录未开放：YUNSHANG_ADMIN_ACCOUNT 和 YUNSHANG_ADMIN_PASSWORD 必须同时设置，现在只设置了其中一个。示例账号不能登录。")
	case auth.ready && auth.example:
		log.Printf("后台登录：本机模式（YUNSHANG_ENV=local），没有正式账号，使用示例账号。正式服务器不要这样启动。")
	case auth.ready:
		log.Printf("后台登录：已读取 YUNSHANG_ADMIN_ACCOUNT 和 YUNSHANG_ADMIN_PASSWORD。示例账号不能登录。")
	case productionLocked():
		log.Printf("后台登录未开放：这是正式服务器（YUNSHANG_PRODUCTION=1），还没有同时设置正式账号和密码。示例账号不能登录。")
	default:
		log.Printf("后台登录未开放：没有设置正式账号和密码。当前不是本机模式（YUNSHANG_ENV 不是 local），示例账号不能登录。自己的电脑上试用请设置 YUNSHANG_ENV=local。正式服务器请设置正式账号和密码。")
	}
}

type sessions struct {
	mu    sync.Mutex
	items map[string]time.Time
}

func newSessions() *sessions {
	return &sessions{items: map[string]time.Time{}}
}

func (s *sessions) start() (string, error) {
	buf := make([]byte, 32)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	token := hex.EncodeToString(buf)
	s.mu.Lock()
	s.items[token] = time.Now().Add(adminSessionTTL)
	s.mu.Unlock()
	return token, nil
}

func (s *sessions) valid(token string) bool {
	if token == "" {
		return false
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	expires, ok := s.items[token]
	if !ok {
		return false
	}
	if time.Now().After(expires) {
		delete(s.items, token)
		return false
	}
	return true
}

func (s *sessions) end(token string) {
	s.mu.Lock()
	delete(s.items, token)
	s.mu.Unlock()
}

func tokenFrom(c *gin.Context) string {
	if header := strings.TrimSpace(c.GetHeader("后台登录信息")); header != "" {
		return header
	}
	cookie, err := c.Request.Cookie(adminCookieName)
	if err != nil {
		return ""
	}
	return cookie.Value
}

func setAdminCookie(c *gin.Context, token string) {
	http.SetCookie(c.Writer, &http.Cookie{
		Name:     adminCookieName,
		Value:    token,
		Path:     "/",
		HttpOnly: true,
		SameSite: http.SameSiteLaxMode,
		MaxAge:   int(adminSessionTTL.Seconds()),
	})
}

func clearAdminCookie(c *gin.Context) {
	http.SetCookie(c.Writer, &http.Cookie{
		Name:     adminCookieName,
		Value:    "",
		Path:     "/",
		HttpOnly: true,
		SameSite: http.SameSiteLaxMode,
		MaxAge:   -1,
	})
}
