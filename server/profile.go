package main

import (
	"context"
	"database/sql"
	"errors"
	"net/http"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/gin-gonic/gin"
)

const (
	reviewNickname     = "林晚"
	defaultNicknamePre = "云裳客"
	maxNicknameRunes   = 20
)

type guestProfile struct {
	Phone       string `json:"手机号"`
	MaskedPhone string `json:"脱敏手机号"`
	Nickname    string `json:"昵称"`
}

type profileUpdateInput struct {
	Nickname string `json:"昵称"`
}

func maskGuestPhone(phone string) string {
	if len(phone) != 11 {
		return phone
	}
	return phone[:3] + "****" + phone[7:]
}

func defaultGuestNickname(phone string) string {
	if phone == reviewPhone {
		return reviewNickname
	}
	if len(phone) >= 4 {
		return defaultNicknamePre + phone[len(phone)-4:]
	}
	return defaultNicknamePre
}

func ensureGuestProfile(ctx context.Context, db *sql.DB, phone string, now time.Time) (guestProfile, bool, error) {
	phone = strings.TrimSpace(phone)
	if !phonePattern.MatchString(phone) {
		return guestProfile{}, false, errHint(http.StatusBadRequest, "请填写正确的手机号")
	}
	var nickname string
	err := db.QueryRowContext(ctx, `SELECT nickname FROM guest_profiles WHERE phone = ?`, phone).Scan(&nickname)
	if err == nil {
		return guestProfile{Phone: phone, MaskedPhone: maskGuestPhone(phone), Nickname: nickname}, false, nil
	}
	if !errors.Is(err, sql.ErrNoRows) {
		return guestProfile{}, false, err
	}
	stamp := now.UTC().Format(smsTimeLayout)
	nickname = defaultGuestNickname(phone)
	_, err = db.ExecContext(ctx, `INSERT INTO guest_profiles (phone, nickname, created_at, updated_at) VALUES (?, ?, ?, ?)`,
		phone, nickname, stamp, stamp)
	if err != nil {
		if loadErr := db.QueryRowContext(ctx, `SELECT nickname FROM guest_profiles WHERE phone = ?`, phone).Scan(&nickname); loadErr == nil {
			return guestProfile{Phone: phone, MaskedPhone: maskGuestPhone(phone), Nickname: nickname}, false, nil
		}
		return guestProfile{}, false, err
	}
	return guestProfile{Phone: phone, MaskedPhone: maskGuestPhone(phone), Nickname: nickname}, true, nil
}

func updateGuestNickname(ctx context.Context, db *sql.DB, phone, nickname string, now time.Time) (guestProfile, error) {
	nickname = strings.TrimSpace(nickname)
	n := utf8.RuneCountInString(nickname)
	if n < 1 || n > maxNicknameRunes {
		return guestProfile{}, errHint(http.StatusBadRequest, "昵称请填 1 到 20 个字")
	}
	if _, _, err := ensureGuestProfile(ctx, db, phone, now); err != nil {
		return guestProfile{}, err
	}
	_, err := db.ExecContext(ctx, `UPDATE guest_profiles SET nickname = ?, updated_at = ? WHERE phone = ?`,
		nickname, now.UTC().Format(smsTimeLayout), phone)
	if err != nil {
		return guestProfile{}, err
	}
	return guestProfile{Phone: phone, MaskedPhone: maskGuestPhone(phone), Nickname: nickname}, nil
}

func guestTokenFrom(c *gin.Context) string {
	if header := strings.TrimSpace(c.GetHeader("登录会话")); header != "" {
		return header
	}
	auth := strings.TrimSpace(c.GetHeader("Authorization"))
	if len(auth) >= 7 && strings.EqualFold(auth[:7], "Bearer ") {
		return strings.TrimSpace(auth[7:])
	}
	return ""
}

func lookupGuestPhone(ctx context.Context, db *sql.DB, token string, now time.Time) (string, error) {
	token = strings.TrimSpace(token)
	if token == "" {
		return "", errHint(http.StatusUnauthorized, "请先登录")
	}
	var phone, expires string
	err := db.QueryRowContext(ctx, `SELECT phone, expires_at FROM user_sessions WHERE token = ?`, token).Scan(&phone, &expires)
	if errors.Is(err, sql.ErrNoRows) {
		return "", errHint(http.StatusUnauthorized, "请先登录")
	}
	if err != nil {
		return "", err
	}
	expireAt, parseErr := parseSMSTime(expires)
	if parseErr != nil || now.After(expireAt) {
		return "", errHint(http.StatusUnauthorized, "请先登录")
	}
	if !phonePattern.MatchString(phone) {
		return "", errHint(http.StatusUnauthorized, "请先登录")
	}
	return phone, nil
}
