package main

import (
	"context"
	"database/sql"
	"errors"
	"io"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"time"
)

const (
	maxDeliveryImageBytes = 8 << 20
	maxDeliveryVideoBytes = 50 << 20
)

func saveDeliveryItem(ctx context.Context, db *sql.DB, storage, orderID, category, title, caption, externalURL string, file []byte, mediaPrefix string) (deliveryItem, error) {
	if !validID(orderID) {
		return deliveryItem{}, errHint(http.StatusNotFound, "没有这笔订单")
	}
	var exists string
	err := db.QueryRowContext(ctx, `SELECT id FROM booking_orders WHERE id = ?`, orderID).Scan(&exists)
	if errors.Is(err, sql.ErrNoRows) {
		return deliveryItem{}, errHint(http.StatusNotFound, "没有这笔订单")
	}
	if err != nil {
		return deliveryItem{}, err
	}
	category = strings.TrimSpace(category)
	if _, ok := categoryLabels[category]; !ok {
		return deliveryItem{}, errHint(http.StatusBadRequest, "成片类别只能是原片底片、精修图、走秀短视频")
	}
	title = strings.TrimSpace(title)
	caption = strings.TrimSpace(caption)
	externalURL = strings.TrimSpace(externalURL)
	if title == "" {
		title = categoryLabels[category]
	}
	if len([]rune(title)) > 40 || len([]rune(caption)) > 80 {
		return deliveryItem{}, errHint(http.StatusBadRequest, "标题或说明过长")
	}
	fileName := ""
	if len(file) > 0 {
		ext, ok := deliveryExt(category, file)
		if !ok {
			if category == categoryVideo {
				return deliveryItem{}, errHint(http.StatusBadRequest, "走秀短视频请用 MP4 或 MOV")
			}
			return deliveryItem{}, errHint(http.StatusBadRequest, "成片照片请用 JPG、PNG 或 WEBP")
		}
		limit := maxDeliveryImageBytes
		if category == categoryVideo {
			limit = maxDeliveryVideoBytes
		}
		if len(file) > limit {
			if category == categoryVideo {
				return deliveryItem{}, errHint(http.StatusBadRequest, "走秀短视频请不要超过 50MB")
			}
			return deliveryItem{}, errHint(http.StatusBadRequest, "成片照片请不要超过 8MB")
		}
		id, err := newID("media-")
		if err != nil {
			return deliveryItem{}, err
		}
		fileName = id + ext
		dir := filepath.Join(storage, "delivery")
		if err := os.MkdirAll(dir, 0o755); err != nil {
			return deliveryItem{}, err
		}
		full := filepath.Join(dir, fileName)
		if err := os.WriteFile(full, file, 0o644); err != nil {
			return deliveryItem{}, err
		}
		item, err := insertDelivery(ctx, db, orderID, category, title, caption, fileName, "", mediaPrefix)
		if err != nil {
			_ = os.Remove(full)
			return deliveryItem{}, err
		}
		return item, nil
	}
	if externalURL == "" {
		return deliveryItem{}, errHint(http.StatusBadRequest, "请上传成片文件，或填写外部地址")
	}
	parsed, err := url.Parse(externalURL)
	if err != nil || (parsed.Scheme != "http" && parsed.Scheme != "https") || parsed.Host == "" {
		return deliveryItem{}, errHint(http.StatusBadRequest, "外部地址请用 http 或 https 链接")
	}
	return insertDelivery(ctx, db, orderID, category, title, caption, "", externalURL, mediaPrefix)
}

func insertDelivery(ctx context.Context, db *sql.DB, orderID, category, title, caption, fileName, externalURL, mediaPrefix string) (deliveryItem, error) {
	id, err := newID("delivery-")
	if err != nil {
		return deliveryItem{}, err
	}
	var maxSort int
	_ = db.QueryRowContext(ctx, `SELECT COALESCE(MAX(sort_order), 0) FROM delivery_items WHERE order_id = ?`, orderID).Scan(&maxSort)
	created := time.Now().UTC().Format("2006-01-02T15:04:05.000000000Z")
	_, err = db.ExecContext(ctx, `INSERT INTO delivery_items (
		id, order_id, category, title, caption, file_name, external_url, sort_order, created_at
	) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`, id, orderID, category, title, caption, fileName, externalURL, maxSort+1, created)
	if err != nil {
		return deliveryItem{}, err
	}
	item := deliveryItem{
		ID: id, OrderID: orderID, Category: category, CategoryLabel: categoryLabels[category],
		Title: title, Caption: caption, ExternalURL: externalURL, SortOrder: maxSort + 1, CreatedAt: created, fileName: fileName,
	}
	if externalURL != "" {
		item.URL = externalURL
	} else if mediaPrefix != "" {
		item.URL = mediaPrefix + id
	}
	return item, nil
}

func deleteDeliveryItem(ctx context.Context, db *sql.DB, storage, orderID, itemID string) error {
	if !validID(orderID) || !validID(itemID) {
		return errHint(http.StatusNotFound, "没有这条成片")
	}
	var fileName string
	err := db.QueryRowContext(ctx, `SELECT file_name FROM delivery_items WHERE id = ? AND order_id = ?`, itemID, orderID).Scan(&fileName)
	if errors.Is(err, sql.ErrNoRows) {
		return errHint(http.StatusNotFound, "没有这条成片")
	}
	if err != nil {
		return err
	}
	if _, err := db.ExecContext(ctx, `DELETE FROM delivery_items WHERE id = ? AND order_id = ?`, itemID, orderID); err != nil {
		return err
	}
	if fileName != "" && fileName == filepath.Base(fileName) && !strings.Contains(fileName, "..") {
		_ = os.Remove(filepath.Join(storage, "delivery", fileName))
	}
	return nil
}

func deliveryFilePath(ctx context.Context, db *sql.DB, storage, itemID string) (string, string, string, string, error) {
	if !validID(itemID) {
		return "", "", "", "", errHint(http.StatusNotFound, "找不到这份成片")
	}
	var fileName, orderID, phone, accountID string
	err := db.QueryRowContext(ctx, `SELECT d.file_name, d.order_id, o.guest_phone, COALESCE(o.guest_account_id, '')
		FROM delivery_items d JOIN booking_orders o ON o.id = d.order_id WHERE d.id = ?`, itemID).
		Scan(&fileName, &orderID, &phone, &accountID)
	if errors.Is(err, sql.ErrNoRows) {
		return "", "", "", "", errHint(http.StatusNotFound, "找不到这份成片")
	}
	if err != nil {
		return "", "", "", "", err
	}
	if fileName == "" {
		return "", "", "", "", errHint(http.StatusNotFound, "这份成片没有本地文件")
	}
	if fileName != filepath.Base(fileName) || strings.Contains(fileName, "..") {
		return "", "", "", "", errHint(http.StatusNotFound, "找不到这份成片")
	}
	full := filepath.Join(storage, "delivery", fileName)
	cleanStorage, err := filepath.Abs(filepath.Join(storage, "delivery"))
	if err != nil {
		return "", "", "", "", err
	}
	cleanFull, err := filepath.Abs(full)
	if err != nil {
		return "", "", "", "", err
	}
	rel, err := filepath.Rel(cleanStorage, cleanFull)
	if err != nil || strings.HasPrefix(rel, "..") {
		return "", "", "", "", errHint(http.StatusNotFound, "找不到这份成片")
	}
	return cleanFull, orderID, phone, accountID, nil
}

func deliveryExt(category string, data []byte) (string, bool) {
	if category == categoryVideo {
		return videoExt(data)
	}
	return imageExt(data)
}

func videoExt(data []byte) (string, bool) {
	if len(data) >= 12 && string(data[4:8]) == "ftyp" {
		brand := string(data[8:12])
		if strings.HasPrefix(brand, "qt") {
			return ".mov", true
		}
		return ".mp4", true
	}
	return "", false
}

func readDeliveryUpload(r io.Reader, limit int) ([]byte, error) {
	data, err := io.ReadAll(io.LimitReader(r, int64(limit)+1))
	if err != nil {
		return nil, err
	}
	if len(data) > limit {
		return nil, errHint(http.StatusBadRequest, "文件过大")
	}
	return data, nil
}

func contentTypeForDelivery(path string) string {
	switch strings.ToLower(filepath.Ext(path)) {
	case ".mp4":
		return "video/mp4"
	case ".mov":
		return "video/quicktime"
	default:
		return contentTypeForExt(filepath.Ext(path))
	}
}
