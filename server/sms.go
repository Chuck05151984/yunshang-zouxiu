package main

import (
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"database/sql"
	"encoding/hex"
	"fmt"
	"math/big"
	"net/http"
	"os"
	"strings"
	"time"
)

const (
	reviewPhone    = "13800138000"
	reviewCode     = "123456"
	smsCodeTTL     = 5 * time.Minute
	smsResendGap   = 60 * time.Second
	smsDailyLimit  = 10
	smsMaxAttempts = 5
	userSessionTTL = 30 * 24 * time.Hour
	smsTimeLayout  = "2006-01-02T15:04:05.000000000Z"
)

type smsSendInput struct {
	Phone string `json:"手机号"`
}

type smsVerifyInput struct {
	Phone string `json:"手机号"`
	Code  string `json:"验证码"`
}

func smsPepper() string {
	if given := strings.TrimSpace(os.Getenv("YUNSHANG_SMS_PEPPER")); given != "" {
		return given
	}
	return "yunshang-sms-code"
}

func hashSMSCode(phone, code string) string {
	mac := hmac.New(sha256.New, []byte(smsPepper()))
	_, _ = mac.Write([]byte(phone + ":" + code))
	return hex.EncodeToString(mac.Sum(nil))
}

func randomSMSCode() (string, error) {
	n, err := rand.Int(rand.Reader, big.NewInt(1000000))
	if err != nil {
		return "", err
	}
	return fmt.Sprintf("%06d", n.Int64()), nil
}

func parseSMSTime(raw string) (time.Time, error) {
	if ts, err := time.Parse(smsTimeLayout, raw); err == nil {
		return ts, nil
	}
	return time.Parse(time.RFC3339Nano, raw)
}

func sendSMSCode(ctx context.Context, db *sql.DB, sender smsSender, phone string, now time.Time) (map[string]any, error) {
	phone = strings.TrimSpace(phone)
	if !phonePattern.MatchString(phone) {
		return nil, errHint(http.StatusBadRequest, "请填写正确的手机号")
	}
	if err := checkSMSRateLimit(ctx, db, phone, now); err != nil {
		return nil, err
	}
	result := map[string]any{
		"发送结果": "验证码已发送",
		"有效分钟": 5,
	}
	if phone == reviewPhone {
		if err := storeSMSCode(ctx, db, phone, reviewCode, now); err != nil {
			return nil, err
		}
		result["提示"] = "演示账号可直接使用固定验证码登录"
		return result, nil
	}
	code, err := randomSMSCode()
	if err != nil {
		return nil, err
	}
	if err := storeSMSCode(ctx, db, phone, code, now); err != nil {
		return nil, err
	}
	cfg := loadAliyunSMSConfig()
	if cfg.ready() {
		if sender == nil {
			sender = newAliyunSMSClient(cfg)
		}
		if err := sender.Send(phone, code); err != nil {
			return nil, errHint(http.StatusBadGateway, "短信暂时发不出去，请稍后再试")
		}
		return result, nil
	}
	if smsDevEcho() {
		result["测试提示"] = "当前是测试模式，验证码 " + code
	}
	return result, nil
}

func checkSMSRateLimit(ctx context.Context, db *sql.DB, phone string, now time.Time) error {
	var lastSent sql.NullString
	if err := db.QueryRowContext(ctx, `SELECT sent_at FROM sms_verification_codes WHERE phone = ? ORDER BY sent_at DESC LIMIT 1`, phone).Scan(&lastSent); err != nil && err != sql.ErrNoRows {
		return err
	}
	if lastSent.Valid {
		sentAt, err := parseSMSTime(lastSent.String)
		if err == nil && now.Sub(sentAt) < smsResendGap {
			return errHint(http.StatusTooManyRequests, "同一手机号 60 秒内只能发送一次验证码")
		}
	}
	since := now.Add(-24 * time.Hour).UTC().Format(smsTimeLayout)
	var daily int
	if err := db.QueryRowContext(ctx, `SELECT COUNT(*) FROM sms_verification_codes WHERE phone = ? AND sent_at >= ?`, phone, since).Scan(&daily); err != nil {
		return err
	}
	if daily >= smsDailyLimit {
		return errHint(http.StatusTooManyRequests, "同一手机号 24 小时内发送次数已达上限")
	}
	return nil
}

func storeSMSCode(ctx context.Context, db *sql.DB, phone, code string, now time.Time) error {
	id, err := newID("sms-")
	if err != nil {
		return err
	}
	_, err = db.ExecContext(ctx, `INSERT INTO sms_verification_codes (
		id, phone, code_hash, expires_at, used, sent_at, attempt_count
	) VALUES (?, ?, ?, ?, 0, ?, 0)`,
		id, phone, hashSMSCode(phone, code), now.Add(smsCodeTTL).UTC().Format(smsTimeLayout), now.UTC().Format(smsTimeLayout),
	)
	return err
}

func verifySMSCode(ctx context.Context, db *sql.DB, phone, code string, now time.Time) (map[string]any, error) {
	phone = strings.TrimSpace(phone)
	code = strings.TrimSpace(code)
	if !phonePattern.MatchString(phone) {
		return nil, errHint(http.StatusBadRequest, "请填写正确的手机号")
	}
	if code == "" {
		return nil, errHint(http.StatusBadRequest, "请填写验证码")
	}
	if phone == reviewPhone && subtle.ConstantTimeCompare([]byte(code), []byte(reviewCode)) == 1 {
		return issueUserSession(ctx, db, phone, now)
	}
	var id, hash, expires string
	var used, attempts int
	err := db.QueryRowContext(ctx, `SELECT id, code_hash, expires_at, used, attempt_count
		FROM sms_verification_codes WHERE phone = ? ORDER BY sent_at DESC LIMIT 1`, phone).
		Scan(&id, &hash, &expires, &used, &attempts)
	if err == sql.ErrNoRows {
		return nil, errHint(http.StatusBadRequest, "请先获取验证码")
	}
	if err != nil {
		return nil, err
	}
	if used == 1 {
		return nil, errHint(http.StatusBadRequest, "验证码已使用，请重新获取")
	}
	expireAt, err := parseSMSTime(expires)
	if err != nil || now.After(expireAt) {
		return nil, errHint(http.StatusBadRequest, "验证码已过期，请重新获取")
	}
	if attempts >= smsMaxAttempts {
		return nil, errHint(http.StatusBadRequest, "验证码尝试次数过多，请重新获取")
	}
	if subtle.ConstantTimeCompare([]byte(hash), []byte(hashSMSCode(phone, code))) != 1 {
		_, _ = db.ExecContext(ctx, `UPDATE sms_verification_codes SET attempt_count = attempt_count + 1 WHERE id = ?`, id)
		if attempts+1 >= smsMaxAttempts {
			return nil, errHint(http.StatusBadRequest, "验证码尝试次数过多，请重新获取")
		}
		return nil, errHint(http.StatusBadRequest, "验证码不正确")
	}
	res, err := db.ExecContext(ctx, `UPDATE sms_verification_codes SET used = 1 WHERE id = ? AND used = 0`, id)
	if err != nil {
		return nil, err
	}
	affected, _ := res.RowsAffected()
	if affected == 0 {
		return nil, errHint(http.StatusBadRequest, "验证码已使用，请重新获取")
	}
	return issueUserSession(ctx, db, phone, now)
}

func issueUserSession(ctx context.Context, db *sql.DB, phone string, now time.Time) (map[string]any, error) {
	acc, created, err := ensurePhoneAccount(ctx, db, phone, now)
	if err != nil {
		return nil, err
	}
	return issueAccountSession(ctx, db, acc, created, now)
}

func issueAccountSession(ctx context.Context, db *sql.DB, acc guestAccount, created bool, now time.Time) (map[string]any, error) {
	buf := make([]byte, 32)
	if _, err := rand.Read(buf); err != nil {
		return nil, err
	}
	token := hex.EncodeToString(buf)
	phone := acc.Phone
	_, err := db.ExecContext(ctx, `INSERT INTO user_sessions (token, phone, created_at, expires_at, account_id) VALUES (?, ?, ?, ?, ?)`,
		token, phone, now.UTC().Format(smsTimeLayout), now.Add(userSessionTTL).UTC().Format(smsTimeLayout), acc.ID,
	)
	if err != nil {
		return nil, err
	}
	profile := accountProfile(acc)
	return map[string]any{
		"登录结果":   "已登录",
		"登录会话":   token,
		"手机号":    profile.Phone,
		"登录会话令牌": token,
		"脱敏手机号":  profile.MaskedPhone,
		"昵称":     profile.Nickname,
		"是否新用户":  created,
		"账号编号":   acc.ID,
	}, nil
}
