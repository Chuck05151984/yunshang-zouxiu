package main

import (
	"context"
	"crypto/rand"
	"database/sql"
	"encoding/hex"
	"errors"
	"net/http"
	"strings"
	"time"
	"unicode/utf8"
)

const appleAccountPrefix = "apple-"

type guestAccount struct {
	ID                string
	Phone             string
	AppleSub          string
	Nickname          string
	AppleRefreshToken string
}

func newAppleAccountID() (string, error) {
	buf := make([]byte, 12)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return appleAccountPrefix + hex.EncodeToString(buf), nil
}

func defaultAppleNickname(fullName, accountID string) string {
	name := strings.TrimSpace(fullName)
	if name != "" {
		if utf8.RuneCountInString(name) > maxNicknameRunes {
			runes := []rune(name)
			name = string(runes[:maxNicknameRunes])
		}
		return name
	}
	tail := accountID
	if len(tail) > 4 {
		tail = tail[len(tail)-4:]
	}
	if tail == "" {
		return defaultNicknamePre
	}
	return defaultNicknamePre + tail
}

func loadGuestAccount(ctx context.Context, db *sql.DB, accountID string) (guestAccount, error) {
	accountID = strings.TrimSpace(accountID)
	if accountID == "" {
		return guestAccount{}, errHint(http.StatusUnauthorized, "请先登录")
	}
	var acc guestAccount
	err := db.QueryRowContext(ctx, `SELECT id, phone, apple_sub, nickname, apple_refresh_token FROM guest_accounts WHERE id = ?`, accountID).
		Scan(&acc.ID, &acc.Phone, &acc.AppleSub, &acc.Nickname, &acc.AppleRefreshToken)
	if errors.Is(err, sql.ErrNoRows) {
		return guestAccount{}, errHint(http.StatusUnauthorized, "请先登录")
	}
	return acc, err
}

func loadGuestAccountByAppleSub(ctx context.Context, db *sql.DB, appleSub string) (guestAccount, bool, error) {
	appleSub = strings.TrimSpace(appleSub)
	if appleSub == "" {
		return guestAccount{}, false, errHint(http.StatusBadRequest, "Apple 登录凭证无效")
	}
	var acc guestAccount
	err := db.QueryRowContext(ctx, `SELECT id, phone, apple_sub, nickname, apple_refresh_token FROM guest_accounts WHERE apple_sub = ?`, appleSub).
		Scan(&acc.ID, &acc.Phone, &acc.AppleSub, &acc.Nickname, &acc.AppleRefreshToken)
	if errors.Is(err, sql.ErrNoRows) {
		return guestAccount{}, false, nil
	}
	if err != nil {
		return guestAccount{}, false, err
	}
	return acc, true, nil
}

func ensurePhoneAccount(ctx context.Context, db *sql.DB, phone string, now time.Time) (guestAccount, bool, error) {
	profile, created, err := ensureGuestProfile(ctx, db, phone, now)
	if err != nil {
		return guestAccount{}, false, err
	}
	stamp := now.UTC().Format(smsTimeLayout)
	_, err = db.ExecContext(ctx, `INSERT INTO guest_accounts (id, phone, apple_sub, nickname, apple_refresh_token, created_at, updated_at)
		VALUES (?, ?, '', ?, '', ?, ?)
		ON CONFLICT(id) DO UPDATE SET phone = excluded.phone, nickname = CASE WHEN guest_accounts.nickname = '' THEN excluded.nickname ELSE guest_accounts.nickname END, updated_at = excluded.updated_at`,
		phone, phone, profile.Nickname, stamp, stamp)
	if err != nil {
		return guestAccount{}, false, err
	}
	acc, err := loadGuestAccount(ctx, db, phone)
	if err != nil {
		return guestAccount{}, false, err
	}
	if acc.Nickname == "" {
		acc.Nickname = profile.Nickname
	}
	return acc, created, nil
}

func createAppleAccount(ctx context.Context, db *sql.DB, appleSub, fullName, refreshToken string, now time.Time) (guestAccount, error) {
	id, err := newAppleAccountID()
	if err != nil {
		return guestAccount{}, err
	}
	nickname := defaultAppleNickname(fullName, id)
	stamp := now.UTC().Format(smsTimeLayout)
	_, err = db.ExecContext(ctx, `INSERT INTO guest_accounts (id, phone, apple_sub, nickname, apple_refresh_token, created_at, updated_at)
		VALUES (?, '', ?, ?, ?, ?, ?)`,
		id, appleSub, nickname, strings.TrimSpace(refreshToken), stamp, stamp)
	if err != nil {
		if acc, found, loadErr := loadGuestAccountByAppleSub(ctx, db, appleSub); loadErr == nil && found {
			return acc, nil
		}
		return guestAccount{}, err
	}
	return guestAccount{ID: id, AppleSub: appleSub, Nickname: nickname, AppleRefreshToken: strings.TrimSpace(refreshToken)}, nil
}

func updateAppleRefreshToken(ctx context.Context, db *sql.DB, accountID, refreshToken string, now time.Time) error {
	refreshToken = strings.TrimSpace(refreshToken)
	if refreshToken == "" {
		return nil
	}
	_, err := db.ExecContext(ctx, `UPDATE guest_accounts SET apple_refresh_token = ?, updated_at = ? WHERE id = ?`,
		refreshToken, now.UTC().Format(smsTimeLayout), accountID)
	return err
}

func accountProfile(acc guestAccount) guestProfile {
	return guestProfile{
		AccountID:   acc.ID,
		Phone:       acc.Phone,
		MaskedPhone: maskGuestPhone(acc.Phone),
		Nickname:    acc.Nickname,
	}
}

func resolveAccountID(accountID, phone string) string {
	accountID = strings.TrimSpace(accountID)
	if accountID != "" {
		return accountID
	}
	return strings.TrimSpace(phone)
}
