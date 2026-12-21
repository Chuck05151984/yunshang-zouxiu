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

const aliyunSMSEndpoint = "https://dysmsapi.aliyuncs.com/"

type aliyunSMSConfig struct {
	AccessKeyID     string
	AccessKeySecret string
	SignName        string
	TemplateCode    string
}

func loadAliyunSMSConfig() aliyunSMSConfig {
	return aliyunSMSConfig{
		AccessKeyID:     strings.TrimSpace(os.Getenv("ALIYUN_SMS_ACCESS_KEY_ID")),
		AccessKeySecret: strings.TrimSpace(os.Getenv("ALIYUN_SMS_ACCESS_KEY_SECRET")),
		SignName:        strings.TrimSpace(os.Getenv("ALIYUN_SMS_SIGN_NAME")),
		TemplateCode:    strings.TrimSpace(os.Getenv("ALIYUN_SMS_TEMPLATE_CODE")),
	}
}

func (c aliyunSMSConfig) ready() bool {
	return c.AccessKeyID != "" && c.AccessKeySecret != "" && c.SignName != "" && c.TemplateCode != ""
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
	return &aliyunSMSClient{
		cfg:        cfg,
		httpClient: &http.Client{Timeout: 10 * time.Second},
		endpoint:   aliyunSMSEndpoint,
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
	params := map[string]string{
		"AccessKeyId":      c.cfg.AccessKeyID,
		"Action":           "SendSms",
		"Format":           "JSON",
		"PhoneNumbers":     phone,
		"RegionId":         "cn-hangzhou",
		"SignName":         c.cfg.SignName,
		"SignatureMethod":  "HMAC-SHA1",
		"SignatureNonce":   nonce,
		"SignatureVersion": "1.0",
		"TemplateCode":     c.cfg.TemplateCode,
		"TemplateParam":    fmt.Sprintf(`{"code":"%s"}`, code),
		"Timestamp":        c.now().UTC().Format("2006-01-02T15:04:05Z"),
		"Version":          "2017-05-25",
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
	var parsed struct {
		Code    string `json:"Code"`
		Message string `json:"Message"`
	}
	if err := json.Unmarshal(body, &parsed); err != nil {
		return fmt.Errorf("阿里云短信返回无法解析")
	}
	if !strings.EqualFold(parsed.Code, "OK") {
		if parsed.Message == "" {
			parsed.Message = parsed.Code
		}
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
