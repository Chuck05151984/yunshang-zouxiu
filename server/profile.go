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
	AccountID   string `json:"账号编号"`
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
		return guestProfile{AccountID: phone, Phone: phone, MaskedPhone: maskGuestPhone(phone), Nickname: nickname}, false, nil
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
			return guestProfile{AccountID: phone, Phone: phone, MaskedPhone: maskGuestPhone(phone), Nickname: nickname}, false, nil
		}
		return guestProfile{}, false, err
	}
	return guestProfile{AccountID: phone, Phone: phone, MaskedPhone: maskGuestPhone(phone), Nickname: nickname}, true, nil
}

func ensureAccountProfile(ctx context.Context, db *sql.DB, accountID string, now time.Time) (guestProfile, error) {
	acc, err := loadGuestAccount(ctx, db, accountID)
	if err != nil {
		if hint, ok := asHint(err); ok && hint.status == http.StatusUnauthorized && phonePattern.MatchString(accountID) {
			profile, _, ensureErr := ensurePhoneAccount(ctx, db, accountID, now)
			if ensureErr != nil {
				return guestProfile{}, ensureErr
			}
			return accountProfile(profile), nil
		}
		return guestProfile{}, err
	}
	if acc.Nickname == "" && phonePattern.MatchString(acc.Phone) {
		profile, _, ensureErr := ensurePhoneAccount(ctx, db, acc.Phone, now)
		if ensureErr != nil {
			return guestProfile{}, ensureErr
		}
		return accountProfile(profile), nil
	}
	if acc.Nickname == "" {
		acc.Nickname = defaultAppleNickname("", acc.ID)
		_, _ = db.ExecContext(ctx, `UPDATE guest_accounts SET nickname = ?, updated_at = ? WHERE id = ?`,
			acc.Nickname, now.UTC().Format(smsTimeLayout), acc.ID)
	}
	return accountProfile(acc), nil
}

func updateAccountNickname(ctx context.Context, db *sql.DB, accountID, nickname string, now time.Time) (guestProfile, error) {
	nickname = strings.TrimSpace(nickname)
	n := utf8.RuneCountInString(nickname)
	if n < 1 || n > maxNicknameRunes {
		return guestProfile{}, errHint(http.StatusBadRequest, "昵称请填 1 到 20 个字")
	}
	profile, err := ensureAccountProfile(ctx, db, accountID, now)
	if err != nil {
		return guestProfile{}, err
	}
	stamp := now.UTC().Format(smsTimeLayout)
	if _, err := db.ExecContext(ctx, `UPDATE guest_accounts SET nickname = ?, updated_at = ? WHERE id = ?`, nickname, stamp, accountID); err != nil {
		return guestProfile{}, err
	}
	if phonePattern.MatchString(profile.Phone) {
		if _, _, err := ensureGuestProfile(ctx, db, profile.Phone, now); err != nil {
			return guestProfile{}, err
		}
		if _, err := db.ExecContext(ctx, `UPDATE guest_profiles SET nickname = ?, updated_at = ? WHERE phone = ?`, nickname, stamp, profile.Phone); err != nil {
			return guestProfile{}, err
		}
	}
	profile.Nickname = nickname
	return profile, nil
}

func updateGuestNickname(ctx context.Context, db *sql.DB, phone, nickname string, now time.Time) (guestProfile, error) {
	return updateAccountNickname(ctx, db, phone, nickname, now)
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

func lookupGuestAccount(ctx context.Context, db *sql.DB, token string, now time.Time) (guestAccount, error) {
	token = strings.TrimSpace(token)
	if token == "" {
		return guestAccount{}, errHint(http.StatusUnauthorized, "请先登录")
	}
	var phone, accountID, expires string
	err := db.QueryRowContext(ctx, `SELECT phone, COALESCE(account_id, ''), expires_at FROM user_sessions WHERE token = ?`, token).
		Scan(&phone, &accountID, &expires)
	if errors.Is(err, sql.ErrNoRows) {
		return guestAccount{}, errHint(http.StatusUnauthorized, "请先登录")
	}
	if err != nil {
		return guestAccount{}, err
	}
	expireAt, parseErr := parseSMSTime(expires)
	if parseErr != nil || now.After(expireAt) {
		return guestAccount{}, errHint(http.StatusUnauthorized, "请先登录")
	}
	accountID = resolveAccountID(accountID, phone)
	if accountID == "" {
		return guestAccount{}, errHint(http.StatusUnauthorized, "请先登录")
	}
	if _, err := ensureAccountProfile(ctx, db, accountID, now); err != nil {
		return guestAccount{}, err
	}
	return loadGuestAccount(ctx, db, accountID)
}

func lookupGuestPhone(ctx context.Context, db *sql.DB, token string, now time.Time) (string, error) {
	acc, err := lookupGuestAccount(ctx, db, token, now)
	if err != nil {
		return "", err
	}
	if acc.Phone != "" {
		return acc.Phone, nil
	}
	return acc.ID, nil
}
