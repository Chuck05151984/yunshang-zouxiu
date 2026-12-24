package main

import (
	"context"
	"crypto/rand"
	"database/sql"
	"encoding/hex"
	"errors"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

// 后台录入的朝代款式。与首页走秀造型一致，不加清制。
var garmentDynasties = map[string]bool{
	"唐制": true,
	"宋制": true,
	"明制": true,
	"仪式": true,
}

const (
	maxShopNameRunes  = 40
	maxGarmentRunes   = 40
	maxAccessoryRunes = 60
	maxPhotoBytes     = 8 << 20
)

type hintError struct {
	status int
	hint   string
}

func (e *hintError) Error() string { return e.hint }

func errHint(status int, hint string) error {
	return &hintError{status: status, hint: hint}
}

func asHint(err error) (hintError, bool) {
	var hint *hintError
	if errors.As(err, &hint) {
		return *hint, true
	}
	return hintError{}, false
}

type rentalShop struct {
	ID           string `json:"编号"`
	Name         string `json:"名称"`
	GarmentCount int    `json:"已录入件数"`
}

type rentalGarment struct {
	ID            string `json:"编号"`
	Photo         string `json:"照片"`
	Name          string `json:"名称"`
	Dynasty       string `json:"朝代款式"`
	Color         string `json:"颜色"`
	Pattern       string `json:"纹样"`
	Accessories   string `json:"配饰"`
	ShopName      string `json:"所属店铺"`
	ShopID        string `json:"所属店铺编号"`
	ClothingPrice int    `json:"服装价格"`
	HairPrice     int    `json:"发型价格"`
	MakeupPrice   int    `json:"妆造价格"`
}

type garmentInput struct {
	Name          string
	Dynasty       string
	Color         string
	Pattern       string
	Accessories   string
	ClothingPrice int
	HairPrice     int
	MakeupPrice   int
}

func listRentalShops(ctx context.Context, db *sql.DB) ([]rentalShop, error) {
	rows, err := db.QueryContext(ctx, `
		SELECT s.id, s.name, COUNT(g.id)
		FROM rental_shops s
		LEFT JOIN rental_garments g ON g.shop_id = s.id
		GROUP BY s.id, s.name, s.created_at
		ORDER BY s.created_at, s.id`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	shops := make([]rentalShop, 0)
	for rows.Next() {
		var shop rentalShop
		if err := rows.Scan(&shop.ID, &shop.Name, &shop.GarmentCount); err != nil {
			return nil, err
		}
		shops = append(shops, shop)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	return shops, nil
}

func createRentalShop(ctx context.Context, db *sql.DB, rawName string) (rentalShop, error) {
	name := strings.TrimSpace(rawName)
	if name == "" {
		return rentalShop{}, errHint(http.StatusBadRequest, "请填写店铺名称")
	}
	if len([]rune(name)) > maxShopNameRunes {
		return rentalShop{}, errHint(http.StatusBadRequest, "店铺名称请不要超过 40 个字")
	}
	var existing string
	err := db.QueryRowContext(ctx, `SELECT id FROM rental_shops WHERE name = ?`, name).Scan(&existing)
	if err == nil {
		return rentalShop{}, errHint(http.StatusBadRequest, "已经有同名店铺")
	}
	if !errors.Is(err, sql.ErrNoRows) {
		return rentalShop{}, err
	}
	id, err := newID("shop-")
	if err != nil {
		return rentalShop{}, err
	}
	created := time.Now().UTC().Format("2006-01-02T15:04:05.000000000Z")
	if _, err := db.ExecContext(ctx, `INSERT INTO rental_shops (id, name, created_at) VALUES (?, ?, ?)`, id, name, created); err != nil {
		return rentalShop{}, err
	}
	return rentalShop{ID: id, Name: name, GarmentCount: 0}, nil
}

func listRentalGarments(ctx context.Context, db *sql.DB, shopID, photoPrefix string) ([]rentalGarment, error) {
	if !validID(shopID) {
		return nil, errHint(http.StatusNotFound, "没有这家店铺")
	}
	var shopName string
	err := db.QueryRowContext(ctx, `SELECT name FROM rental_shops WHERE id = ?`, shopID).Scan(&shopName)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, errHint(http.StatusNotFound, "没有这家店铺")
	}
	if err != nil {
		return nil, err
	}
	rows, err := db.QueryContext(ctx, `
		SELECT id, name, dynasty, color, pattern, accessories,
			clothing_price_yuan, hair_price_yuan, makeup_price_yuan
		FROM rental_garments
		WHERE shop_id = ?
		ORDER BY created_at, id`, shopID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	garments := make([]rentalGarment, 0)
	for rows.Next() {
		var garment rentalGarment
		if err := rows.Scan(
			&garment.ID, &garment.Name, &garment.Dynasty, &garment.Color, &garment.Pattern, &garment.Accessories,
			&garment.ClothingPrice, &garment.HairPrice, &garment.MakeupPrice,
		); err != nil {
			return nil, err
		}
		garment.ShopName = shopName
		garment.ShopID = shopID
		garment.Photo = photoPrefix + url.PathEscape(garment.ID)
		garments = append(garments, garment)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	return garments, nil
}

func saveRentalGarment(ctx context.Context, db *sql.DB, storage, shopID string, in garmentInput, photo []byte, photoPrefix string) (rentalGarment, error) {
	cleaned, err := cleanGarment(in)
	if err != nil {
		return rentalGarment{}, err
	}
	ext, ok := imageExt(photo)
	if !ok {
		return rentalGarment{}, errHint(http.StatusBadRequest, "照片请用 JPG、PNG 或 WEBP")
	}
	if !validID(shopID) {
		return rentalGarment{}, errHint(http.StatusNotFound, "没有这家店铺")
	}
	var shopName string
	err = db.QueryRowContext(ctx, `SELECT name FROM rental_shops WHERE id = ?`, shopID).Scan(&shopName)
	if errors.Is(err, sql.ErrNoRows) {
		return rentalGarment{}, errHint(http.StatusNotFound, "没有这家店铺")
	}
	if err != nil {
		return rentalGarment{}, err
	}
	if err := os.MkdirAll(filepath.Join(storage, "clothing"), 0o755); err != nil {
		return rentalGarment{}, err
	}
	id, err := newID("garment-")
	if err != nil {
		return rentalGarment{}, err
	}
	fileName := id + ext
	full := filepath.Join(storage, "clothing", fileName)
	if err := os.WriteFile(full, photo, 0o644); err != nil {
		return rentalGarment{}, err
	}
	created := time.Now().UTC().Format("2006-01-02T15:04:05.000000000Z")
	_, err = db.ExecContext(ctx, `INSERT INTO rental_garments (
		id, shop_id, name, dynasty, color, pattern, accessories,
		clothing_price_yuan, hair_price_yuan, makeup_price_yuan,
		photo_file, created_at
	) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		id, shopID, cleaned.Name, cleaned.Dynasty, cleaned.Color, cleaned.Pattern, cleaned.Accessories,
		cleaned.ClothingPrice, cleaned.HairPrice, cleaned.MakeupPrice, fileName, created,
	)
	if err != nil {
		_ = os.Remove(full)
		return rentalGarment{}, err
	}
	return rentalGarment{
		ID:            id,
		Photo:         photoPrefix + url.PathEscape(id),
		Name:          cleaned.Name,
		Dynasty:       cleaned.Dynasty,
		Color:         cleaned.Color,
		Pattern:       cleaned.Pattern,
		Accessories:   cleaned.Accessories,
		ShopName:      shopName,
		ShopID:        shopID,
		ClothingPrice: cleaned.ClothingPrice,
		HairPrice:     cleaned.HairPrice,
		MakeupPrice:   cleaned.MakeupPrice,
	}, nil
}

func garmentPhotoPath(ctx context.Context, db *sql.DB, storage, id string) (string, error) {
	if !validID(id) {
		return "", errHint(http.StatusNotFound, "找不到这张照片")
	}
	var file string
	err := db.QueryRowContext(ctx, `SELECT photo_file FROM rental_garments WHERE id = ?`, id).Scan(&file)
	if errors.Is(err, sql.ErrNoRows) {
		return "", errHint(http.StatusNotFound, "找不到这张照片")
	}
	if err != nil {
		return "", err
	}
	if file == "" || file != filepath.Base(file) || strings.Contains(file, "..") {
		return "", errHint(http.StatusNotFound, "找不到这张照片")
	}
	return filepath.Join(storage, "clothing", file), nil
}

func cleanGarment(in garmentInput) (garmentInput, error) {
	var err error
	if in.Name, err = cleanField("名称", in.Name, maxGarmentRunes); err != nil {
		return garmentInput{}, err
	}
	if in.Color, err = cleanField("颜色", in.Color, maxGarmentRunes); err != nil {
		return garmentInput{}, err
	}
	if in.Pattern, err = cleanField("纹样", in.Pattern, maxGarmentRunes); err != nil {
		return garmentInput{}, err
	}
	if in.Accessories, err = cleanField("配饰", in.Accessories, maxAccessoryRunes); err != nil {
		return garmentInput{}, err
	}
	dynasty := strings.TrimSpace(in.Dynasty)
	if dynasty == "" {
		return garmentInput{}, errHint(http.StatusBadRequest, "请选择朝代款式")
	}
	if !garmentDynasties[dynasty] {
		return garmentInput{}, errHint(http.StatusBadRequest, "朝代款式只能是唐制、宋制、明制、仪式")
	}
	in.Dynasty = dynasty
	if in.ClothingPrice < 0 || in.HairPrice < 0 || in.MakeupPrice < 0 {
		return garmentInput{}, errHint(http.StatusBadRequest, "价格请填整数，单位是元")
	}
	return in, nil
}

func cleanField(label, raw string, max int) (string, error) {
	value := strings.TrimSpace(raw)
	if value == "" {
		return "", errHint(http.StatusBadRequest, "请填写"+label)
	}
	if len([]rune(value)) > max {
		return "", errHint(http.StatusBadRequest, label+"请不要超过 "+strconv.Itoa(max)+" 个字")
	}
	return value, nil
}

func cleanPrice(label, raw string) (int, error) {
	raw = strings.TrimSpace(raw)
	raw = strings.TrimPrefix(raw, "¥")
	raw = strings.TrimPrefix(raw, "￥")
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return 0, errHint(http.StatusBadRequest, "请填写"+label)
	}
	if strings.Contains(raw, ".") || strings.HasPrefix(raw, "+") || strings.HasPrefix(raw, "-") {
		return 0, errHint(http.StatusBadRequest, label+"请填整数，单位是元")
	}
	n, err := strconv.Atoi(raw)
	if err != nil || n < 0 {
		return 0, errHint(http.StatusBadRequest, label+"请填整数，单位是元")
	}
	return n, nil
}

func validID(id string) bool {
	if id == "" || len(id) > 80 {
		return false
	}
	for _, r := range id {
		if (r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') || (r >= '0' && r <= '9') || r == '-' || r == '_' {
			continue
		}
		return false
	}
	return true
}

func newID(prefix string) (string, error) {
	buf := make([]byte, 8)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return prefix + hex.EncodeToString(buf), nil
}

func imageExt(data []byte) (string, bool) {
	if len(data) >= 3 && data[0] == 0xFF && data[1] == 0xD8 && data[2] == 0xFF {
		return ".jpg", true
	}
	if len(data) >= 8 && string(data[:8]) == "\x89PNG\r\n\x1a\n" {
		return ".png", true
	}
	if len(data) >= 12 && string(data[0:4]) == "RIFF" && string(data[8:12]) == "WEBP" {
		return ".webp", true
	}
	return "", false
}
