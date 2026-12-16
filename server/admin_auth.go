package main

import (
	"crypto/rand"
	"crypto/subtle"
	"encoding/hex"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/gin-gonic/gin"
)

// 第一版示例账号。产品文档没有给出具体账号和密码，这里临时选定。
// 不是正式账号系统。说明写在 server/README.md。
const (
	exampleAdminAccount  = "yunying"
	exampleAdminPassword = "shili123"
	adminCookieName      = "yunshang_admin"
	adminSessionTTL      = 24 * time.Hour
)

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

func exampleCredentials(account, password string) bool {
	accountOK := subtle.ConstantTimeCompare([]byte(account), []byte(exampleAdminAccount)) == 1
	passwordOK := subtle.ConstantTimeCompare([]byte(password), []byte(exampleAdminPassword)) == 1
	return accountOK && passwordOK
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
