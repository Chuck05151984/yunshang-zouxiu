package main

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"unicode/utf8"
)

var partnerPlaceTypes = map[string]bool{
	"景区":  true,
	"酒店":  true,
	"旅拍点": true,
}

var partnerCoopStatuses = map[string]bool{
	"合作中": true,
	"已暂停": true,
}

var preferredPartnerCities = []string{"杭州", "乌镇", "横店"}

const (
	maxPartnerNameRunes  = 40
	maxPartnerCityRunes  = 20
	maxPartnerNoteRunes  = 40
	maxPartnerSpotRunes  = 40
	maxPartnerSpots      = 20
	maxPartnerAddress    = 80
	maxPartnerContact    = 40
	maxPartnerPhone      = 20
	maxPartnerRemark     = 80
	maxPartnerImageName  = 40
	defaultPartnerFocusY = 0.35
)

type partnerPlace struct {
	ID                    string   `json:"编号"`
	Number                string   `json:"序号"`
	Name                  string   `json:"名称"`
	PartnerType           string   `json:"合作类型"`
	City                  string   `json:"城市"`
	Address               string   `json:"地址"`
	ContactName           string   `json:"联系人"`
	ContactPhone          string   `json:"联系电话"`
	CooperationStatus     string   `json:"合作状态"`
	CooperationStartDate  string   `json:"合作开始日期"`
	Remark                string   `json:"备注"`
	SupportsHotelDelivery bool     `json:"是否支持送到酒店"`
	RowNote               string   `json:"列表说明"`
	ImageName             string   `json:"图片名"`
	Image                 string   `json:"图片"`
	ImageFocusY           float64  `json:"图片竖直裁切"`
	Spots                 []string `json:"可选取景点"`
	PackageIDs            []string `json:"可约套餐编号"`
	PhotoFile             string   `json:"-"`
}

type partnerPackageLine struct {
	ID            string `json:"编号"`
	Name          string `json:"名称"`
	Scene         string `json:"适合场景"`
	StartingPrice int    `json:"起步价"`
}

type partnerPlaceDetail struct {
	partnerPlace
	Packages []partnerPackageLine `json:"可约套餐"`
}

type partnerPlaceList struct {
	Cities []string       `json:"城市"`
	Places []partnerPlace `json:"地点"`
}

type partnerInput struct {
	Number                string
	Name                  string
	PartnerType           string
	City                  string
	Address               string
	ContactName           string
	ContactPhone          string
	CooperationStatus     string
	CooperationStartDate  string
	Remark                string
	SupportsHotelDelivery bool
	RowNote               string
	ImageName             string
	ImageFocusY           string
	SpotsText             string
	PackageIDs            []string
}

type partnerDraft struct {
	Number, Name, PartnerType, City                 string
	Address, ContactName, ContactPhone              string
	CooperationStatus, CooperationStartDate, Remark string
	RowNote, ImageName, ImageFocusY, SpotsText      string
	SupportsHotelDelivery                           bool
	PackageIDs                                      []string
}

type packageChoice struct {
	ID       string
	Name     string
	Selected bool
}

func listGuestPartnerPlaces(ctx context.Context, db *sql.DB, city string) (partnerPlaceList, error) {
	cities, err := listActivePartnerCities(ctx, db)
	if err != nil {
		return partnerPlaceList{}, err
	}
	places, err := listPartnerPlaces(ctx, db, partnerFilter{City: strings.TrimSpace(city), Status: "合作中", GuestOnly: true}, "/api/partner-photos/")
	if err != nil {
		return partnerPlaceList{}, err
	}
	return partnerPlaceList{Cities: cities, Places: places}, nil
}

func getGuestPartnerPlace(ctx context.Context, db *sql.DB, id string) (partnerPlaceDetail, error) {
	place, err := loadPartnerPlace(ctx, db, id, "/api/partner-photos/")
	if err != nil {
		return partnerPlaceDetail{}, err
	}
	if place.CooperationStatus != "合作中" || !partnerPlaceTypes[place.PartnerType] {
		return partnerPlaceDetail{}, errHint(http.StatusNotFound, "没有这个合作地点")
	}
	packages, err := listPartnerPackageLines(ctx, db, place.ID)
	if err != nil {
		return partnerPlaceDetail{}, err
	}
	return partnerPlaceDetail{partnerPlace: place, Packages: packages}, nil
}

type partnerFilter struct {
	City      string
	Type      string
	Status    string
	GuestOnly bool
}

func listAdminPartnerPlaces(ctx context.Context, db *sql.DB, filter partnerFilter, photoPrefix string) ([]partnerPlace, error) {
	return listPartnerPlaces(ctx, db, filter, photoPrefix)
}

func listPartnerPlaces(ctx context.Context, db *sql.DB, filter partnerFilter, photoPrefix string) ([]partnerPlace, error) {
	query := `
		SELECT id, number, name, partner_type, city, address, contact_name, contact_phone,
			cooperation_status, cooperation_start_date, remark, supports_hotel_delivery,
			row_note, image_name, image_focus_y, photo_file
		FROM partners
		WHERE 1 = 1`
	args := []any{}
	if filter.GuestOnly {
		query += ` AND cooperation_status = '合作中' AND partner_type IN ('景区', '酒店', '旅拍点')`
	}
	if city := strings.TrimSpace(filter.City); city != "" {
		query += ` AND city = ?`
		args = append(args, city)
	}
	if kind := strings.TrimSpace(filter.Type); kind != "" {
		query += ` AND partner_type = ?`
		args = append(args, kind)
	}
	if status := strings.TrimSpace(filter.Status); status != "" {
		query += ` AND cooperation_status = ?`
		args = append(args, status)
	}
	query += ` ORDER BY city, number, id`
	rows, err := db.QueryContext(ctx, query, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	places := make([]partnerPlace, 0)
	for rows.Next() {
		place, err := scanPartnerPlace(rows, photoPrefix)
		if err != nil {
			return nil, err
		}
		places = append(places, place)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	for i := range places {
		if err := fillPartnerChildren(ctx, db, &places[i]); err != nil {
			return nil, err
		}
	}
	return places, nil
}

func loadPartnerPlace(ctx context.Context, db *sql.DB, id, photoPrefix string) (partnerPlace, error) {
	if !validID(id) {
		return partnerPlace{}, errHint(http.StatusNotFound, "没有这个合作地点")
	}
	row := db.QueryRowContext(ctx, `
		SELECT id, number, name, partner_type, city, address, contact_name, contact_phone,
			cooperation_status, cooperation_start_date, remark, supports_hotel_delivery,
			row_note, image_name, image_focus_y, photo_file
		FROM partners WHERE id = ?`, id)
	place, err := scanPartnerPlace(row, photoPrefix)
	if errors.Is(err, sql.ErrNoRows) {
		return partnerPlace{}, errHint(http.StatusNotFound, "没有这个合作地点")
	}
	if err != nil {
		return partnerPlace{}, err
	}
	if err := fillPartnerChildren(ctx, db, &place); err != nil {
		return partnerPlace{}, err
	}
	return place, nil
}

type partnerScanner interface {
	Scan(dest ...any) error
}

func scanPartnerPlace(row partnerScanner, photoPrefix string) (partnerPlace, error) {
	var place partnerPlace
	var address, contactName, contactPhone, startDate, remark sql.NullString
	var hotel int
	err := row.Scan(
		&place.ID, &place.Number, &place.Name, &place.PartnerType, &place.City,
		&address, &contactName, &contactPhone, &place.CooperationStatus, &startDate, &remark,
		&hotel, &place.RowNote, &place.ImageName, &place.ImageFocusY, &place.PhotoFile,
	)
	if err != nil {
		return partnerPlace{}, err
	}
	place.Address = address.String
	place.ContactName = contactName.String
	place.ContactPhone = contactPhone.String
	place.CooperationStartDate = startDate.String
	place.Remark = remark.String
	place.SupportsHotelDelivery = hotel == 1
	place.Spots = []string{}
	place.PackageIDs = []string{}
	if place.PhotoFile != "" {
		place.Image = photoPrefix + place.ID
	}
	return place, nil
}

func fillPartnerChildren(ctx context.Context, db *sql.DB, place *partnerPlace) error {
	spots, err := listPartnerSpots(ctx, db, place.ID)
	if err != nil {
		return err
	}
	place.Spots = spots
	ids, err := listPartnerPackageIDs(ctx, db, place.ID)
	if err != nil {
		return err
	}
	place.PackageIDs = ids
	return nil
}

func listPartnerSpots(ctx context.Context, db *sql.DB, id string) ([]string, error) {
	rows, err := db.QueryContext(ctx, `SELECT name FROM partner_spots WHERE partner_id = ? ORDER BY sort_order`, id)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	spots := make([]string, 0)
	for rows.Next() {
		var name string
		if err := rows.Scan(&name); err != nil {
			return nil, err
		}
		spots = append(spots, name)
	}
	return spots, rows.Err()
}

func listPartnerPackageIDs(ctx context.Context, db *sql.DB, id string) ([]string, error) {
	rows, err := db.QueryContext(ctx, `SELECT package_id FROM partner_packages WHERE partner_id = ? ORDER BY sort_order, package_id`, id)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	ids := make([]string, 0)
	for rows.Next() {
		var packageID string
		if err := rows.Scan(&packageID); err != nil {
			return nil, err
		}
		ids = append(ids, packageID)
	}
	return ids, rows.Err()
}

func listPartnerPackageLines(ctx context.Context, db *sql.DB, id string) ([]partnerPackageLine, error) {
	rows, err := db.QueryContext(ctx, `
		SELECT p.id, p.name, p.detail_line, p.scene, p.price_yuan
		FROM partner_packages link
		JOIN packages p ON p.id = link.package_id
		WHERE link.partner_id = ?
		ORDER BY link.sort_order, p.number, p.id`, id)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	lines := make([]partnerPackageLine, 0)
	for rows.Next() {
		var line partnerPackageLine
		var detail, scene string
		if err := rows.Scan(&line.ID, &line.Name, &detail, &scene, &line.StartingPrice); err != nil {
			return nil, err
		}
		line.Scene = partnerPackageScene(detail, scene)
		lines = append(lines, line)
	}
	return lines, rows.Err()
}

func partnerPackageScene(detail, scene string) string {
	parts := strings.SplitN(detail, "，", 2)
	if len(parts) == 2 {
		short := strings.TrimSpace(parts[1])
		if short != "" {
			return short
		}
	}
	return scene
}

func listActivePartnerCities(ctx context.Context, db *sql.DB) ([]string, error) {
	rows, err := db.QueryContext(ctx, `
		SELECT DISTINCT city FROM partners
		WHERE cooperation_status = '合作中' AND partner_type IN ('景区', '酒店', '旅拍点')
		ORDER BY city`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	have := map[string]bool{}
	extra := make([]string, 0)
	for rows.Next() {
		var city string
		if err := rows.Scan(&city); err != nil {
			return nil, err
		}
		have[city] = true
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	cities := make([]string, 0)
	for _, city := range preferredPartnerCities {
		if have[city] {
			cities = append(cities, city)
			delete(have, city)
		}
	}
	for city := range have {
		extra = append(extra, city)
	}
	for i := 0; i < len(extra); i++ {
		for j := i + 1; j < len(extra); j++ {
			if extra[j] < extra[i] {
				extra[i], extra[j] = extra[j], extra[i]
			}
		}
	}
	return append(cities, extra...), nil
}

func listPackageChoices(ctx context.Context, db *sql.DB, selected []string) ([]packageChoice, error) {
	rows, err := db.QueryContext(ctx, `SELECT id, name FROM packages ORDER BY number, id`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	want := map[string]bool{}
	for _, id := range selected {
		want[id] = true
	}
	choices := make([]packageChoice, 0)
	for rows.Next() {
		var choice packageChoice
		if err := rows.Scan(&choice.ID, &choice.Name); err != nil {
			return nil, err
		}
		choice.Selected = want[choice.ID]
		choices = append(choices, choice)
	}
	return choices, rows.Err()
}

func createPartnerPlace(ctx context.Context, db *sql.DB, storage string, in partnerInput, photo []byte, photoPrefix string) (partnerPlace, error) {
	cleaned, spots, focus, err := cleanPartnerInput(ctx, db, in, true)
	if err != nil {
		return partnerPlace{}, err
	}
	id, err := newID("place-")
	if err != nil {
		return partnerPlace{}, err
	}
	photoFile := ""
	if len(photo) > 0 {
		photoFile, err = savePartnerPhoto(storage, id, photo)
		if err != nil {
			return partnerPlace{}, err
		}
	}
	tx, err := db.BeginTx(ctx, nil)
	if err != nil {
		return partnerPlace{}, err
	}
	defer func() { _ = tx.Rollback() }()
	_, err = tx.ExecContext(ctx, `INSERT INTO partners (
		id, number, name, partner_type, city, address, contact_name, contact_phone,
		cooperation_status, cooperation_start_date, remark, business_scope,
		supports_hotel_delivery, supports_store_pickup, shoot_periods, shoot_fee,
		row_note, image_name, image_focus_y, photo_file
	) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL, ?, NULL, NULL, NULL, ?, ?, ?, ?)`,
		id, cleaned.Number, cleaned.Name, cleaned.PartnerType, cleaned.City,
		nullIfEmpty(cleaned.Address), nullIfEmpty(cleaned.ContactName), nullIfEmpty(cleaned.ContactPhone),
		cleaned.CooperationStatus, nullIfEmpty(cleaned.CooperationStartDate), nullIfEmpty(cleaned.Remark),
		boolInt(cleaned.SupportsHotelDelivery), cleaned.RowNote, cleaned.ImageName, focus, photoFile,
	)
	if err != nil {
		if photoFile != "" {
			_ = os.Remove(filepath.Join(storage, "partners", photoFile))
		}
		return partnerPlace{}, err
	}
	if err := replacePartnerChildren(ctx, tx, id, spots, cleaned.PackageIDs); err != nil {
		return partnerPlace{}, err
	}
	if err := tx.Commit(); err != nil {
		return partnerPlace{}, err
	}
	return loadPartnerPlace(ctx, db, id, photoPrefix)
}

func updatePartnerPlace(ctx context.Context, db *sql.DB, storage, id string, in partnerInput, photo []byte, photoPrefix string) (partnerPlace, error) {
	current, err := loadPartnerPlace(ctx, db, id, photoPrefix)
	if err != nil {
		return partnerPlace{}, err
	}
	cleaned, spots, focus, err := cleanPartnerInput(ctx, db, in, false)
	if err != nil {
		return partnerPlace{}, err
	}
	if cleaned.CooperationStatus == "" {
		cleaned.CooperationStatus = current.CooperationStatus
	}
	photoFile := current.PhotoFile
	if len(photo) > 0 {
		photoFile, err = savePartnerPhoto(storage, id, photo)
		if err != nil {
			return partnerPlace{}, err
		}
	}
	tx, err := db.BeginTx(ctx, nil)
	if err != nil {
		return partnerPlace{}, err
	}
	defer func() { _ = tx.Rollback() }()
	_, err = tx.ExecContext(ctx, `UPDATE partners SET
		number = ?, name = ?, partner_type = ?, city = ?, address = ?, contact_name = ?, contact_phone = ?,
		cooperation_status = ?, cooperation_start_date = ?, remark = ?, supports_hotel_delivery = ?,
		row_note = ?, image_name = ?, image_focus_y = ?, photo_file = ?
		WHERE id = ?`,
		cleaned.Number, cleaned.Name, cleaned.PartnerType, cleaned.City,
		nullIfEmpty(cleaned.Address), nullIfEmpty(cleaned.ContactName), nullIfEmpty(cleaned.ContactPhone),
		cleaned.CooperationStatus, nullIfEmpty(cleaned.CooperationStartDate), nullIfEmpty(cleaned.Remark),
		boolInt(cleaned.SupportsHotelDelivery), cleaned.RowNote, cleaned.ImageName, focus, photoFile, id,
	)
	if err != nil {
		return partnerPlace{}, err
	}
	if err := replacePartnerChildren(ctx, tx, id, spots, cleaned.PackageIDs); err != nil {
		return partnerPlace{}, err
	}
	if err := tx.Commit(); err != nil {
		return partnerPlace{}, err
	}
	return loadPartnerPlace(ctx, db, id, photoPrefix)
}

func setPartnerStatus(ctx context.Context, db *sql.DB, id, status, photoPrefix string) (partnerPlace, error) {
	status = strings.TrimSpace(status)
	if !partnerCoopStatuses[status] {
		return partnerPlace{}, errHint(http.StatusBadRequest, "合作状态只能是合作中或已暂停")
	}
	if _, err := loadPartnerPlace(ctx, db, id, photoPrefix); err != nil {
		return partnerPlace{}, err
	}
	if _, err := db.ExecContext(ctx, `UPDATE partners SET cooperation_status = ? WHERE id = ?`, status, id); err != nil {
		return partnerPlace{}, err
	}
	return loadPartnerPlace(ctx, db, id, photoPrefix)
}

func replacePartnerChildren(ctx context.Context, tx *sql.Tx, id string, spots, packageIDs []string) error {
	if _, err := tx.ExecContext(ctx, `DELETE FROM partner_spots WHERE partner_id = ?`, id); err != nil {
		return err
	}
	if _, err := tx.ExecContext(ctx, `DELETE FROM partner_packages WHERE partner_id = ?`, id); err != nil {
		return err
	}
	for i, spot := range spots {
		if _, err := tx.ExecContext(ctx, `INSERT INTO partner_spots (partner_id, sort_order, name) VALUES (?, ?, ?)`, id, i+1, spot); err != nil {
			return err
		}
	}
	for i, packageID := range packageIDs {
		if _, err := tx.ExecContext(ctx, `INSERT INTO partner_packages (partner_id, package_id, sort_order) VALUES (?, ?, ?)`, id, packageID, i+1); err != nil {
			return err
		}
	}
	return nil
}

func cleanPartnerInput(ctx context.Context, db *sql.DB, in partnerInput, creating bool) (partnerInput, []string, float64, error) {
	var err error
	if in.Name, err = cleanField("名称", in.Name, maxPartnerNameRunes); err != nil {
		return partnerInput{}, nil, 0, err
	}
	if in.City, err = cleanField("城市", in.City, maxPartnerCityRunes); err != nil {
		return partnerInput{}, nil, 0, err
	}
	in.PartnerType = strings.TrimSpace(in.PartnerType)
	if in.PartnerType == "" {
		return partnerInput{}, nil, 0, errHint(http.StatusBadRequest, "请选择合作类型")
	}
	if !partnerPlaceTypes[in.PartnerType] {
		return partnerInput{}, nil, 0, errHint(http.StatusBadRequest, "合作类型只能是景区、酒店、旅拍点")
	}
	if in.RowNote, err = cleanField("列表说明", in.RowNote, maxPartnerNoteRunes); err != nil {
		return partnerInput{}, nil, 0, err
	}
	in.Number = strings.TrimSpace(in.Number)
	if in.Number == "" {
		in.Number, err = nextPartnerNumber(ctx, db, in.City)
		if err != nil {
			return partnerInput{}, nil, 0, err
		}
	}
	if utf8.RuneCountInString(in.Number) > 8 {
		return partnerInput{}, nil, 0, errHint(http.StatusBadRequest, "序号请不要超过 8 个字")
	}
	in.ImageName = strings.TrimSpace(in.ImageName)
	if in.ImageName == "" {
		in.ImageName = defaultPartnerImage(in.PartnerType)
	}
	if utf8.RuneCountInString(in.ImageName) > maxPartnerImageName || strings.ContainsAny(in.ImageName, `/\`) {
		return partnerInput{}, nil, 0, errHint(http.StatusBadRequest, "图片名不正确")
	}
	focus, err := parseFocusY(in.ImageFocusY)
	if err != nil {
		return partnerInput{}, nil, 0, err
	}
	in.Address = strings.TrimSpace(in.Address)
	in.ContactName = strings.TrimSpace(in.ContactName)
	in.ContactPhone = strings.TrimSpace(in.ContactPhone)
	in.Remark = strings.TrimSpace(in.Remark)
	in.CooperationStartDate = strings.TrimSpace(in.CooperationStartDate)
	if err := optionalRunes("地址", in.Address, maxPartnerAddress); err != nil {
		return partnerInput{}, nil, 0, err
	}
	if err := optionalRunes("联系人", in.ContactName, maxPartnerContact); err != nil {
		return partnerInput{}, nil, 0, err
	}
	if err := optionalRunes("联系电话", in.ContactPhone, maxPartnerPhone); err != nil {
		return partnerInput{}, nil, 0, err
	}
	if err := optionalRunes("备注", in.Remark, maxPartnerRemark); err != nil {
		return partnerInput{}, nil, 0, err
	}
	in.CooperationStatus = strings.TrimSpace(in.CooperationStatus)
	if creating && in.CooperationStatus == "" {
		in.CooperationStatus = "合作中"
	}
	if in.CooperationStatus != "" && !partnerCoopStatuses[in.CooperationStatus] {
		return partnerInput{}, nil, 0, errHint(http.StatusBadRequest, "合作状态只能是合作中或已暂停")
	}
	spots, err := parsePartnerSpots(in.SpotsText)
	if err != nil {
		return partnerInput{}, nil, 0, err
	}
	packages, err := cleanPartnerPackages(ctx, db, in.PackageIDs)
	if err != nil {
		return partnerInput{}, nil, 0, err
	}
	in.PackageIDs = packages
	return in, spots, focus, nil
}

func nextPartnerNumber(ctx context.Context, db *sql.DB, city string) (string, error) {
	rows, err := db.QueryContext(ctx, `SELECT number FROM partners WHERE city = ?`, city)
	if err != nil {
		return "", err
	}
	defer rows.Close()
	max := 0
	for rows.Next() {
		var number string
		if err := rows.Scan(&number); err != nil {
			return "", err
		}
		n, err := strconv.Atoi(number)
		if err == nil && n > max {
			max = n
		}
	}
	if err := rows.Err(); err != nil {
		return "", err
	}
	return fmt.Sprintf("%02d", max+1), nil
}

func parseFocusY(raw string) (float64, error) {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return defaultPartnerFocusY, nil
	}
	n, err := strconv.ParseFloat(raw, 64)
	if err != nil || n < 0 || n > 1 {
		return 0, errHint(http.StatusBadRequest, "图片竖直裁切请填 0 到 1 之间的数字")
	}
	return n, nil
}

func parsePartnerSpots(raw string) ([]string, error) {
	raw = strings.ReplaceAll(raw, "\r\n", "\n")
	raw = strings.ReplaceAll(raw, "、", "\n")
	raw = strings.ReplaceAll(raw, ",", "\n")
	raw = strings.ReplaceAll(raw, "，", "\n")
	parts := strings.Split(raw, "\n")
	spots := make([]string, 0)
	seen := map[string]bool{}
	for _, part := range parts {
		name := strings.TrimSpace(part)
		if name == "" {
			continue
		}
		if utf8.RuneCountInString(name) > maxPartnerSpotRunes {
			return nil, errHint(http.StatusBadRequest, "景点名称请不要超过 40 个字")
		}
		if seen[name] {
			continue
		}
		seen[name] = true
		spots = append(spots, name)
	}
	if len(spots) > maxPartnerSpots {
		return nil, errHint(http.StatusBadRequest, "可选取景点请不要超过 20 个")
	}
	return spots, nil
}

func cleanPartnerPackages(ctx context.Context, db *sql.DB, ids []string) ([]string, error) {
	cleaned := make([]string, 0)
	seen := map[string]bool{}
	for _, id := range ids {
		id = strings.TrimSpace(id)
		if id == "" || seen[id] {
			continue
		}
		var exists string
		err := db.QueryRowContext(ctx, `SELECT id FROM packages WHERE id = ?`, id).Scan(&exists)
		if errors.Is(err, sql.ErrNoRows) {
			return nil, errHint(http.StatusBadRequest, "没有这个套餐")
		}
		if err != nil {
			return nil, err
		}
		seen[id] = true
		cleaned = append(cleaned, id)
	}
	return cleaned, nil
}

func defaultPartnerImage(kind string) string {
	switch kind {
	case "酒店":
		return "p-gather"
	case "旅拍点":
		return "r8"
	default:
		return "p-travel"
	}
}

func savePartnerPhoto(storage, id string, photo []byte) (string, error) {
	ext, ok := imageExt(photo)
	if !ok {
		return "", errHint(http.StatusBadRequest, "照片请用 JPG、PNG 或 WEBP")
	}
	if err := os.MkdirAll(filepath.Join(storage, "partners"), 0o755); err != nil {
		return "", err
	}
	fileName := id + ext
	full := filepath.Join(storage, "partners", fileName)
	if err := os.WriteFile(full, photo, 0o644); err != nil {
		return "", err
	}
	return fileName, nil
}

func partnerPhotoPath(ctx context.Context, db *sql.DB, storage, id string, guestOnly bool) (string, error) {
	if !validID(id) {
		return "", errHint(http.StatusNotFound, "找不到这张照片")
	}
	var file, status string
	err := db.QueryRowContext(ctx, `SELECT photo_file, cooperation_status FROM partners WHERE id = ?`, id).Scan(&file, &status)
	if errors.Is(err, sql.ErrNoRows) {
		return "", errHint(http.StatusNotFound, "找不到这张照片")
	}
	if err != nil {
		return "", err
	}
	if guestOnly && status != "合作中" {
		return "", errHint(http.StatusNotFound, "找不到这张照片")
	}
	if file == "" || file != filepath.Base(file) || strings.Contains(file, "..") {
		return "", errHint(http.StatusNotFound, "找不到这张照片")
	}
	return filepath.Join(storage, "partners", file), nil
}

func optionalRunes(label, value string, max int) error {
	if utf8.RuneCountInString(value) > max {
		return errHint(http.StatusBadRequest, label+"请不要超过 "+strconv.Itoa(max)+" 个字")
	}
	return nil
}

func boolInt(v bool) int {
	if v {
		return 1
	}
	return 0
}

func draftFromPartner(place partnerPlace) partnerDraft {
	return partnerDraft{
		Number:                place.Number,
		Name:                  place.Name,
		PartnerType:           place.PartnerType,
		City:                  place.City,
		Address:               place.Address,
		ContactName:           place.ContactName,
		ContactPhone:          place.ContactPhone,
		CooperationStatus:     place.CooperationStatus,
		CooperationStartDate:  place.CooperationStartDate,
		Remark:                place.Remark,
		RowNote:               place.RowNote,
		ImageName:             place.ImageName,
		ImageFocusY:           strconv.FormatFloat(place.ImageFocusY, 'f', -1, 64),
		SpotsText:             strings.Join(place.Spots, "\n"),
		SupportsHotelDelivery: place.SupportsHotelDelivery,
		PackageIDs:            place.PackageIDs,
	}
}

func inputFromDraft(draft partnerDraft) partnerInput {
	return partnerInput{
		Number:                draft.Number,
		Name:                  draft.Name,
		PartnerType:           draft.PartnerType,
		City:                  draft.City,
		Address:               draft.Address,
		ContactName:           draft.ContactName,
		ContactPhone:          draft.ContactPhone,
		CooperationStatus:     draft.CooperationStatus,
		CooperationStartDate:  draft.CooperationStartDate,
		Remark:                draft.Remark,
		SupportsHotelDelivery: draft.SupportsHotelDelivery,
		RowNote:               draft.RowNote,
		ImageName:             draft.ImageName,
		ImageFocusY:           draft.ImageFocusY,
		SpotsText:             draft.SpotsText,
		PackageIDs:            draft.PackageIDs,
	}
}
