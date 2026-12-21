package main

import (
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha1"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"sort"
	"strings"
	"time"
)

const (
	aliyunSMSProviderDysms  = "dysmsapi"
	aliyunSMSProviderDypns  = "dypnsapi"
	aliyunDysmsEndpoint     = "https://dysmsapi.aliyuncs.com/"
	aliyunDypnsEndpoint     = "https://dypnsapi.aliyuncs.com/"
	aliyunSMSAPIVersion     = "2017-05-25"
	defaultAliyunSMSMinText = "5"
)

type aliyunSMSConfig struct {
	Provider        string
	AccessKeyID     string
	AccessKeySecret string
	SignName        string
	TemplateCode    string
	TemplateMin     string
}

func loadAliyunSMSConfig() aliyunSMSConfig {
	minText := strings.TrimSpace(os.Getenv("ALIYUN_SMS_TEMPLATE_MIN"))
	if minText == "" {
		minText = defaultAliyunSMSMinText
	}
	return aliyunSMSConfig{
		Provider:        normalizeAliyunSMSProvider(os.Getenv("ALIYUN_SMS_PROVIDER")),
		AccessKeyID:     strings.TrimSpace(os.Getenv("ALIYUN_SMS_ACCESS_KEY_ID")),
		AccessKeySecret: strings.TrimSpace(os.Getenv("ALIYUN_SMS_ACCESS_KEY_SECRET")),
		SignName:        strings.TrimSpace(os.Getenv("ALIYUN_SMS_SIGN_NAME")),
		TemplateCode:    strings.TrimSpace(os.Getenv("ALIYUN_SMS_TEMPLATE_CODE")),
		TemplateMin:     minText,
	}
}

func normalizeAliyunSMSProvider(raw string) string {
	switch strings.ToLower(strings.TrimSpace(raw)) {
	case aliyunSMSProviderDypns:
		return aliyunSMSProviderDypns
	default:
		return aliyunSMSProviderDysms
	}
}

func (c aliyunSMSConfig) ready() bool {
	return c.AccessKeyID != "" && c.AccessKeySecret != "" && c.SignName != "" && c.TemplateCode != ""
}

func (c aliyunSMSConfig) endpoint() string {
	if c.Provider == aliyunSMSProviderDypns {
		return aliyunDypnsEndpoint
	}
	return aliyunDysmsEndpoint
}

func smsDevEcho() bool {
	return strings.TrimSpace(os.Getenv("SMS_DEV_ECHO")) == "1"
}

type smsSender interface {
	Send(phone, code string) error
}

type aliyunSMSClient struct {
	cfg        aliyunSMSConfig
	httpClient *http.Client
	endpoint   string
	now        func() time.Time
	nonce      func() (string, error)
}

func newAliyunSMSClient(cfg aliyunSMSConfig) *aliyunSMSClient {
	if cfg.Provider == "" {
		cfg.Provider = aliyunSMSProviderDysms
	}
	if cfg.TemplateMin == "" {
		cfg.TemplateMin = defaultAliyunSMSMinText
	}
	return &aliyunSMSClient{
		cfg:        cfg,
		httpClient: &http.Client{Timeout: 10 * time.Second},
		endpoint:   cfg.endpoint(),
		now:        time.Now,
		nonce:      randomNonce,
	}
}

func randomNonce() (string, error) {
	buf := make([]byte, 16)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return hex.EncodeToString(buf), nil
}

func (c *aliyunSMSClient) Send(phone, code string) error {
	if c == nil || !c.cfg.ready() {
		return fmt.Errorf("阿里云短信未配置")
	}
	nonce, err := c.nonce()
	if err != nil {
		return err
	}
	params, err := buildAliyunSMSParams(c.cfg, phone, code, nonce, c.now().UTC())
	if err != nil {
		return err
	}
	params["Signature"] = aliyunRPCSignature(http.MethodGet, params, c.cfg.AccessKeySecret)
	query := aliyunCanonicalQuery(params)
	req, err := http.NewRequest(http.MethodGet, c.endpoint+"?"+query, nil)
	if err != nil {
		return err
	}
	resp, err := c.httpClient.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	body, err := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if err != nil {
		return err
	}
	return parseAliyunSMSResponse(body)
}

func buildAliyunSMSParams(cfg aliyunSMSConfig, phone, code, nonce string, now time.Time) (map[string]string, error) {
	params := map[string]string{
		"AccessKeyId":      cfg.AccessKeyID,
		"Format":           "JSON",
		"SignatureMethod":  "HMAC-SHA1",
		"SignatureNonce":   nonce,
		"SignatureVersion": "1.0",
		"Timestamp":        now.UTC().Format("2006-01-02T15:04:05Z"),
		"Version":          aliyunSMSAPIVersion,
		"SignName":         cfg.SignName,
		"TemplateCode":     cfg.TemplateCode,
	}
	if cfg.Provider == aliyunSMSProviderDypns {
		templateParam, err := json.Marshal(map[string]string{
			"code": code,
			"min":  cfg.TemplateMin,
		})
		if err != nil {
			return nil, err
		}
		params["Action"] = "SendSmsVerifyCode"
		params["PhoneNumber"] = phone
		params["TemplateParam"] = string(templateParam)
		return params, nil
	}
	templateParam, err := json.Marshal(map[string]string{"code": code})
	if err != nil {
		return nil, err
	}
	params["Action"] = "SendSms"
	params["PhoneNumbers"] = phone
	params["RegionId"] = "cn-hangzhou"
	params["TemplateParam"] = string(templateParam)
	return params, nil
}

func parseAliyunSMSResponse(body []byte) error {
	var parsed struct {
		Code    string `json:"Code"`
		Message string `json:"Message"`
		Success *bool  `json:"Success"`
	}
	if err := json.Unmarshal(body, &parsed); err != nil {
		return fmt.Errorf("阿里云短信返回无法解析")
	}
	if parsed.Success != nil && !*parsed.Success {
		return fmt.Errorf("阿里云短信发送失败")
	}
	if !strings.EqualFold(parsed.Code, "OK") {
		return fmt.Errorf("阿里云短信发送失败")
	}
	return nil
}

func aliyunCanonicalQuery(params map[string]string) string {
	keys := make([]string, 0, len(params))
	for key := range params {
		keys = append(keys, key)
	}
	sort.Strings(keys)
	parts := make([]string, 0, len(keys))
	for _, key := range keys {
		parts = append(parts, aliyunPercentEncode(key)+"="+aliyunPercentEncode(params[key]))
	}
	return strings.Join(parts, "&")
}

func aliyunRPCSignature(method string, params map[string]string, secret string) string {
	canonical := aliyunCanonicalQuery(params)
	stringToSign := method + "&" + aliyunPercentEncode("/") + "&" + aliyunPercentEncode(canonical)
	mac := hmac.New(sha1.New, []byte(secret+"&"))
	_, _ = mac.Write([]byte(stringToSign))
	return base64.StdEncoding.EncodeToString(mac.Sum(nil))
}

func aliyunPercentEncode(value string) string {
	encoded := url.QueryEscape(value)
	encoded = strings.ReplaceAll(encoded, "+", "%20")
	encoded = strings.ReplaceAll(encoded, "*", "%2A")
	encoded = strings.ReplaceAll(encoded, "%7E", "~")
	return encoded
}
