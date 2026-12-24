package main

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"regexp"
	"strings"
	"time"
	"unicode/utf8"
)

const (
	bookingModeSolo      = "solo"
	bookingModeBuddyInit = "buddy_init"
	bookingModeBuddyJoin = "buddy_join"

	sessionMorning = "morning_0630"
	sessionSunset  = "sunset_1400"

	serviceStudioHub = "studio_hub"
	serviceHotelVIP  = "hotel_vip"

	statusPending   = "pending"
	statusConfirmed = "confirmed"
	statusStyling   = "styling"
	statusShooting  = "shooting"
	statusDelivered = "delivered"
	statusCanceled  = "canceled"

	categoryOriginal  = "original"
	categoryRetouched = "retouched"
	categoryVideo     = "video"

	defaultStudioHubName    = "横店示例妆造工作室"
	defaultStudioHubAddress = "横店景区附近示例妆造工作室（示例地址）"
	defaultDeliverables     = "原片底片、精修图、走秀短视频"
)

var (
	hengdianSpots = []string{"秦王宫", "清明上河图", "明清宫苑", "广州街·香港街"}
	spotSet       = map[string]bool{
		"秦王宫": true, "清明上河图": true, "明清宫苑": true, "广州街·香港街": true,
	}
	sessionLabels = map[string]string{
		sessionMorning: "早起清凉场 06:30",
		sessionSunset:  "日落夜景场 14:00",
	}
	statusLabels = map[string]string{
		statusPending:   "待确认",
		statusConfirmed: "已确认",
		statusStyling:   "妆造中",
		statusShooting:  "拍摄中",
		statusDelivered: "成片已交付",
		statusCanceled:  "已取消",
	}
	serviceLabels = map[string]string{
		serviceStudioHub: "妆造工作室集合",
		serviceHotelVIP:  "酒店上门妆造",
	}
	modeLabels = map[string]string{
		bookingModeSolo:      "单人",
		bookingModeBuddyInit: "拼拍发起",
		bookingModeBuddyJoin: "拼拍加入",
	}
	categoryLabels = map[string]string{
		categoryOriginal:  "原片底片",
		categoryRetouched: "精修图",
		categoryVideo:     "走秀短视频",
	}
	allowedStatuses = map[string]bool{
		statusPending: true, statusConfirmed: true, statusStyling: true,
		statusShooting: true, statusDelivered: true, statusCanceled: true,
	}
	phonePattern = regexp.MustCompile(`^1\d{10}$`)
	datePattern  = regexp.MustCompile(`^\d{4}-\d{2}-\d{2}$`)
	timePattern  = regexp.MustCompile(`^\d{2}:\d{2}$`)
)

type lookCard struct {
	Number           string          `json:"编号"`
	Name             string          `json:"名称"`
	Category         string          `json:"分类"`
	ItemCount        int             `json:"包含项目数"`
	StartingPrice    int             `json:"起步价"`
	ImageName        string          `json:"模特图片"`
	DurationMinutes  int             `json:"妆造时长分钟"`
	RecommendedSpots []string        `json:"推荐景点"`
	SoloPrice        int             `json:"单人价格"`
	BuddyPrice       int             `json:"双人同行价格"`
	HotelVIPPrice    int             `json:"酒店上门妆造加价"`
	Package          lookPackageInfo `json:"套餐详情"`
}

type lookPackageInfo struct {
	Name          string   `json:"名称"`
	Summary       string   `json:"简介"`
	IncludedItems string   `json:"包含项目"`
	Duration      string   `json:"使用时长"`
	Scene         string   `json:"适合场景"`
	Deliverables  string   `json:"成片交付"`
	Sessions      []string `json:"黄金光线场次"`
	ServiceModes  []string `json:"服务方式"`
	StudioHub     string   `json:"默认妆造工作室"`
	StudioAddress string   `json:"工作室地址"`
	AddOns        []addOn  `json:"可选加项"`
}

type addOn struct {
	ID    string `json:"编号"`
	Name  string `json:"名称"`
	Price int    `json:"价格"`
}

type orderCreateInput struct {
	Phone        string   `json:"手机号"`
	Name         string   `json:"姓名"`
	LookNumber   string   `json:"造型编号"`
	PackageID    string   `json:"套餐编号"`
	BookingMode  string   `json:"预约模式"`
	ShootDate    string   `json:"拍摄日期"`
	Session      string   `json:"黄金光线场次"`
	ScenicSpot   string   `json:"横店景点"`
	ServiceMode  string   `json:"服务方式"`
	HotelName    string   `json:"酒店名称"`
	HotelRoom    string   `json:"房间备注"`
	HeightCM     int      `json:"身高厘米"`
	WeightKG     int      `json:"体重公斤"`
	ClothingSize string   `json:"服装尺码"`
	AddOnIDs     []string `json:"已选加项"`
	AccountID    string   `json:"-"`
}

type priceLine struct {
	ID    string `json:"编号"`
	Name  string `json:"名称"`
	Price int    `json:"价格"`
}

type bookingOrder struct {
	ID                  string         `json:"编号"`
	OrderNo             string         `json:"订单号"`
	GuestPhone          string         `json:"手机号"`
	GuestAccountID      string         `json:"-"`
	GuestName           string         `json:"姓名"`
	LookNumber          string         `json:"造型编号"`
	PackageID           string         `json:"套餐编号"`
	LookSnapshot        map[string]any `json:"造型快照"`
	PackageSnapshot     map[string]any `json:"套餐快照"`
	BookingMode         string         `json:"预约模式"`
	BookingModeLabel    string         `json:"预约模式名称"`
	ShootDate           string         `json:"拍摄日期"`
	Session             string         `json:"黄金光线场次"`
	SessionLabel        string         `json:"场次名称"`
	ScenicSpot          string         `json:"横店景点"`
	ServiceMode         string         `json:"服务方式"`
	ServiceModeLabel    string         `json:"服务方式名称"`
	HotelName           string         `json:"酒店名称"`
	HotelRoomNote       string         `json:"房间备注"`
	HeightCM            int            `json:"身高厘米"`
	WeightKG            int            `json:"体重公斤"`
	ClothingSize        string         `json:"服装尺码"`
	BasePrice           int            `json:"基础价格"`
	AddOns              []priceLine    `json:"已选加项"`
	AddOnsTotal         int            `json:"加项合计"`
	TotalPrice          int            `json:"总价"`
	DeliverablesSummary string         `json:"成片交付说明"`
	Status              string         `json:"状态"`
	StatusLabel         string         `json:"状态名称"`
	StudioHubName       string         `json:"妆造工作室"`
	StudioHubAddress    string         `json:"工作室地址"`
	PartnerShopNote     string         `json:"合作店备注"`
	StylistNote         string         `json:"妆造师备注"`
	ShuttleNote         string         `json:"接驳备注"`
	MeetTime            string         `json:"集合时间"`
	DepartTime          string         `json:"出发时间"`
	ShootTime           string         `json:"开拍时间"`
	ReturnTime          string         `json:"返回时间"`
	BuddyGroupID        string         `json:"拼团编号"`
	CreatedAt           string         `json:"提交时间"`
	UpdatedAt           string         `json:"更新时间"`
	Timeline            []timelineStep `json:"拍摄日行程"`
	Delivery            deliveryAlbum  `json:"成片相册"`
}

type timelineStep struct {
	Name string `json:"名称"`
	Time string `json:"时间"`
}

type deliveryAlbum struct {
	Original  []deliveryItem `json:"原片底片"`
	Retouched []deliveryItem `json:"精修图"`
	Video     []deliveryItem `json:"走秀短视频"`
	Items     []deliveryItem `json:"全部"`
}

type deliveryItem struct {
	ID            string `json:"编号"`
	OrderID       string `json:"订单编号"`
	Category      string `json:"类别"`
	CategoryLabel string `json:"类别名称"`
	Title         string `json:"标题"`
	Caption       string `json:"说明"`
	URL           string `json:"地址"`
	ExternalURL   string `json:"外部地址"`
	SortOrder     int    `json:"排序"`
	CreatedAt     string `json:"上传时间"`
	fileName      string
}

type lookRecord struct {
	Number, Name, Category, ImageName, Spots, Deliverables, PackageID string
	ItemCount, StartingPrice, Duration, Solo, Buddy, VIP              int
}

func listAPILooks(ctx context.Context, db *sql.DB, category string) ([]lookCard, error) {
	query := `SELECT number, name, category, item_count, starting_price_yuan, image_name,
		styling_duration_minutes, recommended_spots, solo_price_yuan, buddy_price_yuan,
		hotel_vip_price_yuan, included_deliverables, COALESCE(package_id, '')
		FROM looks`
	var args []any
	if category != "" && category != "全部" {
		query += ` WHERE category = ?`
		args = append(args, category)
	}
	query += ` ORDER BY number`
	rows, err := db.QueryContext(ctx, query, args...)
	if err != nil {
		return nil, err
	}
	records := make([]lookRecord, 0)
	for rows.Next() {
		rec, err := scanLook(rows)
		if err != nil {
			_ = rows.Close()
			return nil, err
		}
		records = append(records, rec)
	}
	if err := rows.Err(); err != nil {
		_ = rows.Close()
		return nil, err
	}
	if err := rows.Close(); err != nil {
		return nil, err
	}
	addons, err := listAddOns(ctx, db)
	if err != nil {
		return nil, err
	}
	looks := make([]lookCard, 0, len(records))
	for _, rec := range records {
		looks = append(looks, rec.toCard(addons))
	}
	return looks, nil
}

func getAPILook(ctx context.Context, db *sql.DB, id string) (lookCard, error) {
	row := db.QueryRowContext(ctx, `SELECT number, name, category, item_count, starting_price_yuan, image_name,
		styling_duration_minutes, recommended_spots, solo_price_yuan, buddy_price_yuan,
		hotel_vip_price_yuan, included_deliverables, COALESCE(package_id, '')
		FROM looks WHERE number = ?`, id)
	rec, err := scanLook(row)
	if errors.Is(err, sql.ErrNoRows) {
		return lookCard{}, errHint(http.StatusNotFound, "没有这套造型")
	}
	if err != nil {
		return lookCard{}, err
	}
	addons, err := listAddOns(ctx, db)
	if err != nil {
		return lookCard{}, err
	}
	return rec.toCard(addons), nil
}

type lookScanner interface {
	Scan(dest ...any) error
}

func scanLook(row lookScanner) (lookRecord, error) {
	var rec lookRecord
	err := row.Scan(&rec.Number, &rec.Name, &rec.Category, &rec.ItemCount, &rec.StartingPrice, &rec.ImageName,
		&rec.Duration, &rec.Spots, &rec.Solo, &rec.Buddy, &rec.VIP, &rec.Deliverables, &rec.PackageID)
	return rec, err
}

func (rec lookRecord) toCard(addons []addOn) lookCard {
	spots := splitSpots(rec.Spots)
	if rec.Duration <= 0 {
		rec.Duration = 60
	}
	if rec.Solo <= 0 {
		rec.Solo = rec.StartingPrice
	}
	if rec.Buddy <= 0 {
		rec.Buddy = rec.Solo * 2
	}
	deliver := rec.Deliverables
	if deliver == "" {
		deliver = defaultDeliverables
	}
	return lookCard{
		Number: rec.Number, Name: rec.Name, Category: rec.Category, ItemCount: rec.ItemCount,
		StartingPrice: rec.StartingPrice, ImageName: rec.ImageName, DurationMinutes: rec.Duration,
		RecommendedSpots: spots, SoloPrice: rec.Solo, BuddyPrice: rec.Buddy, HotelVIPPrice: rec.VIP,
		Package: lookPackageInfo{
			Name: rec.Name + "横店旅拍", Summary: "透明全包拍摄：妆造工作室集合，接驳车往返景区，含成片交付。",
			IncludedItems: "服装＋妆造＋发型＋景区接驳＋成片", Duration: fmt.Sprintf("妆造约 %d 分钟", rec.Duration),
			Scene: "横店黄金光线场次", Deliverables: deliver,
			Sessions:     []string{sessionLabels[sessionMorning], sessionLabels[sessionSunset]},
			ServiceModes: []string{serviceLabels[serviceStudioHub], serviceLabels[serviceHotelVIP]},
			StudioHub:    defaultStudioHubName, StudioAddress: defaultStudioHubAddress, AddOns: addons,
		},
	}
}

func splitSpots(raw string) []string {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return append([]string{}, hengdianSpots...)
	}
	parts := strings.Split(raw, "、")
	out := make([]string, 0, len(parts))
	for _, part := range parts {
		part = strings.TrimSpace(part)
		if part != "" {
			out = append(out, part)
		}
	}
	if len(out) == 0 {
		return append([]string{}, hengdianSpots...)
	}
	return out
}

func listAddOns(ctx context.Context, db *sql.DB) ([]addOn, error) {
	rows, err := db.QueryContext(ctx, `SELECT id, name, price_yuan FROM package_add_ons ORDER BY sort_order, id`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	items := make([]addOn, 0)
	for rows.Next() {
		var item addOn
		if err := rows.Scan(&item.ID, &item.Name, &item.Price); err != nil {
			return nil, err
		}
		items = append(items, item)
	}
	return items, rows.Err()
}

func createBookingOrder(ctx context.Context, db *sql.DB, in orderCreateInput) (bookingOrder, error) {
	cleaned, look, pkg, addons, vipPrice, err := validateOrderInput(ctx, db, in)
	if err != nil {
		return bookingOrder{}, err
	}
	base := look.Solo
	if cleaned.BookingMode != bookingModeSolo {
		base = look.Buddy
	}
	lines := make([]priceLine, 0)
	addonsTotal := 0
	if cleaned.ServiceMode == serviceHotelVIP {
		lines = append(lines, priceLine{ID: "hotel_vip", Name: "酒店上门妆造", Price: vipPrice})
		addonsTotal += vipPrice
	}
	for _, item := range addons {
		lines = append(lines, priceLine{ID: item.ID, Name: item.Name, Price: item.Price})
		addonsTotal += item.Price
	}
	lookSnap := map[string]any{
		"编号": look.Number, "名称": look.Name, "分类": look.Category, "模特图片": look.ImageName,
		"妆造时长分钟": look.Duration, "单人价格": look.Solo, "双人同行价格": look.Buddy,
		"酒店上门妆造加价": look.VIP, "成片交付": look.Deliverables,
	}
	pkgSnap := map[string]any{}
	if pkg != nil {
		pkgSnap = pkg
	}
	lookJSON, _ := json.Marshal(lookSnap)
	pkgJSON, _ := json.Marshal(pkgSnap)
	addonsJSON, _ := json.Marshal(lines)
	id, err := newID("order-")
	if err != nil {
		return bookingOrder{}, err
	}
	orderNo, err := newOrderNo()
	if err != nil {
		return bookingOrder{}, err
	}
	now := time.Now().UTC().Format("2006-01-02T15:04:05.000000000Z")
	meet, depart, shoot, ret := defaultTimeline(cleaned.Session)
	deliver := look.Deliverables
	if deliver == "" {
		deliver = defaultDeliverables
	}
	accountID := resolveAccountID(cleaned.AccountID, cleaned.Phone)
	_, err = db.ExecContext(ctx, insertOrderSQL,
		id, orderNo, cleaned.Phone, cleaned.Name, cleaned.LookNumber, nullIfEmpty(cleaned.PackageID), string(lookJSON), string(pkgJSON),
		cleaned.BookingMode, cleaned.ShootDate, cleaned.Session, cleaned.ScenicSpot, cleaned.ServiceMode, cleaned.HotelName, cleaned.HotelRoom,
		cleaned.HeightCM, cleaned.WeightKG, cleaned.ClothingSize, base, string(addonsJSON), addonsTotal, base+addonsTotal,
		deliver, statusPending, defaultStudioHubName, defaultStudioHubAddress, "", "", "景区接驳车往返妆造工作室与拍摄景点",
		meet, depart, shoot, ret, "", accountID, now, now,
	)
	if err != nil {
		return bookingOrder{}, err
	}
	return loadOrder(ctx, db, id, "")
}

func validateOrderInput(ctx context.Context, db *sql.DB, in orderCreateInput) (orderCreateInput, lookRecord, map[string]any, []addOn, int, error) {
	in.Phone = strings.TrimSpace(in.Phone)
	in.Name = strings.TrimSpace(in.Name)
	in.LookNumber = strings.TrimSpace(in.LookNumber)
	in.PackageID = strings.TrimSpace(in.PackageID)
	in.BookingMode = strings.TrimSpace(in.BookingMode)
	in.ShootDate = strings.TrimSpace(in.ShootDate)
	in.Session = strings.TrimSpace(in.Session)
	in.ScenicSpot = strings.TrimSpace(in.ScenicSpot)
	in.ServiceMode = strings.TrimSpace(in.ServiceMode)
	in.HotelName = strings.TrimSpace(in.HotelName)
	in.HotelRoom = strings.TrimSpace(in.HotelRoom)
	in.ClothingSize = strings.TrimSpace(in.ClothingSize)
	if in.BookingMode == "" {
		in.BookingMode = bookingModeSolo
	}
	if in.ServiceMode == "" {
		in.ServiceMode = serviceStudioHub
	}
	if !phonePattern.MatchString(in.Phone) {
		return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "请填写正确的手机号")
	}
	if in.Name == "" {
		return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "请填写姓名")
	}
	if utf8.RuneCountInString(in.Name) > 40 {
		return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "姓名请不要超过 40 个字")
	}
	if in.LookNumber == "" {
		return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "请选择造型")
	}
	if in.BookingMode != bookingModeSolo {
		if in.BookingMode == bookingModeBuddyInit || in.BookingMode == bookingModeBuddyJoin {
			return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "双人同行预约将在后续版本开放")
		}
		return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "预约模式只能是单人")
	}
	if !datePattern.MatchString(in.ShootDate) {
		return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "请填写拍摄日期，格式为年-月-日")
	}
	if _, err := time.Parse("2006-01-02", in.ShootDate); err != nil {
		return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "请填写拍摄日期，格式为年-月-日")
	}
	if in.Session != sessionMorning && in.Session != sessionSunset {
		return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "黄金光线场次只能是早起清凉场或日落夜景场")
	}
	if !spotSet[in.ScenicSpot] {
		return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "横店景点只能是秦王宫、清明上河图、明清宫苑、广州街·香港街")
	}
	if in.ServiceMode != serviceStudioHub && in.ServiceMode != serviceHotelVIP {
		return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "服务方式只能是妆造工作室集合或酒店上门妆造")
	}
	if in.ServiceMode == serviceHotelVIP && in.HotelName == "" {
		return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "酒店上门妆造请填写酒店名称")
	}
	if utf8.RuneCountInString(in.HotelName) > 40 || utf8.RuneCountInString(in.HotelRoom) > 60 {
		return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "酒店名称或房间备注过长")
	}
	if in.HeightCM < 100 || in.HeightCM > 220 {
		return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "请填写身高，单位厘米")
	}
	if in.WeightKG < 30 || in.WeightKG > 150 {
		return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "请填写体重，单位公斤")
	}
	if in.ClothingSize == "" {
		return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "请填写服装尺码")
	}
	if utf8.RuneCountInString(in.ClothingSize) > 20 {
		return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "服装尺码请不要超过 20 个字")
	}
	row := db.QueryRowContext(ctx, `SELECT number, name, category, item_count, starting_price_yuan, image_name,
		styling_duration_minutes, recommended_spots, solo_price_yuan, buddy_price_yuan,
		hotel_vip_price_yuan, included_deliverables, COALESCE(package_id, '')
		FROM looks WHERE number = ?`, in.LookNumber)
	look, err := scanLook(row)
	if errors.Is(err, sql.ErrNoRows) {
		return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "没有这套造型")
	}
	if err != nil {
		return in, lookRecord{}, nil, nil, 0, err
	}
	if look.Solo <= 0 {
		look.Solo = look.StartingPrice
	}
	if look.Buddy <= 0 {
		look.Buddy = look.Solo * 2
	}
	var pkg map[string]any
	if in.PackageID != "" {
		var name, included, duration, scene, deliver string
		var price int
		err := db.QueryRowContext(ctx, `SELECT name, included_items, duration, scene, price_yuan, included_deliverables FROM packages WHERE id = ?`, in.PackageID).
			Scan(&name, &included, &duration, &scene, &price, &deliver)
		if errors.Is(err, sql.ErrNoRows) {
			return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "没有这套套餐")
		}
		if err != nil {
			return in, lookRecord{}, nil, nil, 0, err
		}
		pkg = map[string]any{"编号": in.PackageID, "名称": name, "包含项目": included, "使用时长": duration, "适合场景": scene, "价格": price, "成片交付": deliver}
	}
	catalog, err := listAddOns(ctx, db)
	if err != nil {
		return in, lookRecord{}, nil, nil, 0, err
	}
	byID := map[string]addOn{}
	for _, item := range catalog {
		byID[item.ID] = item
	}
	selected := make([]addOn, 0)
	seen := map[string]bool{}
	for _, id := range in.AddOnIDs {
		id = strings.TrimSpace(id)
		if id == "" {
			continue
		}
		item, ok := byID[id]
		if !ok {
			return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "没有这项加项")
		}
		if seen[id] {
			return in, lookRecord{}, nil, nil, 0, errHint(http.StatusBadRequest, "同一加项请不要重复选择")
		}
		seen[id] = true
		selected = append(selected, item)
	}
	return in, look, pkg, selected, look.VIP, nil
}

func defaultTimeline(session string) (meet, depart, shoot, ret string) {
	if session == sessionSunset {
		return "13:10", "13:40", "14:00", "18:00"
	}
	return "05:40", "06:10", "06:30", "10:30"
}

func newOrderNo() (string, error) {
	id, err := newID("")
	if err != nil {
		return "", err
	}
	return "YS" + time.Now().Format("20060102") + strings.ToUpper(id), nil
}

func nullIfEmpty(v string) any {
	if strings.TrimSpace(v) == "" {
		return nil
	}
	return v
}

func listOrdersByPhone(ctx context.Context, db *sql.DB, phone, mediaPrefix string) ([]bookingOrder, error) {
	phone = strings.TrimSpace(phone)
	if !phonePattern.MatchString(phone) {
		return nil, errHint(http.StatusBadRequest, "请填写正确的手机号")
	}
	rows, err := db.QueryContext(ctx, orderSelect+` WHERE guest_phone = ? AND (guest_account_id = '' OR guest_account_id = ?) ORDER BY created_at DESC, id DESC`, phone, phone)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	orders := make([]bookingOrder, 0)
	for rows.Next() {
		order, err := scanOrder(rows)
		if err != nil {
			return nil, err
		}
		orders = append(orders, order)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	for i := range orders {
		album, err := loadAlbum(ctx, db, orders[i].ID, mediaPrefix)
		if err != nil {
			return nil, err
		}
		orders[i].Delivery = album
	}
	return orders, nil
}

func listOrdersForAccount(ctx context.Context, db *sql.DB, acc guestAccount, mediaPrefix string) ([]bookingOrder, error) {
	rows, err := db.QueryContext(ctx, orderSelect+` WHERE guest_account_id = ? OR (guest_account_id = '' AND guest_phone = ? AND ? != '') ORDER BY created_at DESC, id DESC`,
		acc.ID, acc.Phone, acc.Phone)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	orders := make([]bookingOrder, 0)
	for rows.Next() {
		order, err := scanOrder(rows)
		if err != nil {
			return nil, err
		}
		orders = append(orders, order)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	for i := range orders {
		album, err := loadAlbum(ctx, db, orders[i].ID, mediaPrefix)
		if err != nil {
			return nil, err
		}
		orders[i].Delivery = album
	}
	return orders, nil
}

func orderBelongsToAccount(order bookingOrder, acc guestAccount) bool {
	if order.GuestAccountID != "" {
		return order.GuestAccountID == acc.ID
	}
	return acc.Phone != "" && order.GuestPhone == acc.Phone
}

func loadOrder(ctx context.Context, db *sql.DB, id, mediaPrefix string) (bookingOrder, error) {
	if !validID(id) {
		return bookingOrder{}, errHint(http.StatusNotFound, "没有这笔订单")
	}
	row := db.QueryRowContext(ctx, orderSelect+` WHERE id = ? OR order_no = ?`, id, id)
	order, err := scanOrder(row)
	if errors.Is(err, sql.ErrNoRows) {
		return bookingOrder{}, errHint(http.StatusNotFound, "没有这笔订单")
	}
	if err != nil {
		return bookingOrder{}, err
	}
	album, err := loadAlbum(ctx, db, order.ID, mediaPrefix)
	if err != nil {
		return bookingOrder{}, err
	}
	order.Delivery = album
	return order, nil
}

const insertOrderSQL = `INSERT INTO booking_orders (
		id, order_no, guest_phone, guest_name, look_number, package_id, look_snapshot, package_snapshot,
		booking_mode, shoot_date, session, scenic_spot, service_mode, hotel_name, hotel_room_note,
		height_cm, weight_kg, clothing_size, base_price_yuan, addons_json, addons_total_yuan, total_price_yuan,
		deliverables_summary, status, studio_hub_name, studio_hub_address, partner_shop_note, stylist_note, shuttle_note,
		meet_time, depart_time, shoot_time, return_time, buddy_group_id, guest_account_id, created_at, updated_at
	) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`

const orderSelect = `SELECT id, order_no, guest_phone, guest_name, COALESCE(look_number, ''), COALESCE(package_id, ''),
	look_snapshot, package_snapshot, booking_mode, shoot_date, session, scenic_spot, service_mode,
	hotel_name, hotel_room_note, height_cm, weight_kg, clothing_size, base_price_yuan, addons_json,
	addons_total_yuan, total_price_yuan, deliverables_summary, status, studio_hub_name, studio_hub_address,
	partner_shop_note, stylist_note, shuttle_note, meet_time, depart_time, shoot_time, return_time,
	COALESCE(buddy_group_id, ''), COALESCE(guest_account_id, ''), created_at, updated_at FROM booking_orders`

func scanOrder(row lookScanner) (bookingOrder, error) {
	var order bookingOrder
	var lookSnap, pkgSnap, addonsJSON string
	err := row.Scan(
		&order.ID, &order.OrderNo, &order.GuestPhone, &order.GuestName, &order.LookNumber, &order.PackageID,
		&lookSnap, &pkgSnap, &order.BookingMode, &order.ShootDate, &order.Session, &order.ScenicSpot, &order.ServiceMode,
		&order.HotelName, &order.HotelRoomNote, &order.HeightCM, &order.WeightKG, &order.ClothingSize, &order.BasePrice, &addonsJSON,
		&order.AddOnsTotal, &order.TotalPrice, &order.DeliverablesSummary, &order.Status, &order.StudioHubName, &order.StudioHubAddress,
		&order.PartnerShopNote, &order.StylistNote, &order.ShuttleNote, &order.MeetTime, &order.DepartTime, &order.ShootTime, &order.ReturnTime,
		&order.BuddyGroupID, &order.GuestAccountID, &order.CreatedAt, &order.UpdatedAt,
	)
	if err != nil {
		return bookingOrder{}, err
	}
	_ = json.Unmarshal([]byte(lookSnap), &order.LookSnapshot)
	_ = json.Unmarshal([]byte(pkgSnap), &order.PackageSnapshot)
	_ = json.Unmarshal([]byte(addonsJSON), &order.AddOns)
	if order.LookSnapshot == nil {
		order.LookSnapshot = map[string]any{}
	}
	if order.PackageSnapshot == nil {
		order.PackageSnapshot = map[string]any{}
	}
	if order.AddOns == nil {
		order.AddOns = []priceLine{}
	}
	order.BookingModeLabel = modeLabels[order.BookingMode]
	order.SessionLabel = sessionLabels[order.Session]
	order.ServiceModeLabel = serviceLabels[order.ServiceMode]
	order.StatusLabel = statusLabels[order.Status]
	order.Timeline = []timelineStep{
		{Name: "妆造集合", Time: order.MeetTime},
		{Name: "出发去景区", Time: order.DepartTime},
		{Name: "黄金光线开拍", Time: order.ShootTime},
		{Name: "返回工作室", Time: order.ReturnTime},
	}
	order.Delivery = emptyAlbum()
	return order, nil
}

func emptyAlbum() deliveryAlbum {
	return deliveryAlbum{
		Original: []deliveryItem{}, Retouched: []deliveryItem{}, Video: []deliveryItem{}, Items: []deliveryItem{},
	}
}

func loadAlbum(ctx context.Context, db *sql.DB, orderID, mediaPrefix string) (deliveryAlbum, error) {
	rows, err := db.QueryContext(ctx, `SELECT id, order_id, category, title, caption, file_name, external_url, sort_order, created_at
		FROM delivery_items WHERE order_id = ? ORDER BY sort_order, created_at, id`, orderID)
	if err != nil {
		return deliveryAlbum{}, err
	}
	defer rows.Close()
	album := emptyAlbum()
	for rows.Next() {
		var item deliveryItem
		if err := rows.Scan(&item.ID, &item.OrderID, &item.Category, &item.Title, &item.Caption, &item.fileName, &item.ExternalURL, &item.SortOrder, &item.CreatedAt); err != nil {
			return deliveryAlbum{}, err
		}
		item.CategoryLabel = categoryLabels[item.Category]
		if item.ExternalURL != "" {
			item.URL = item.ExternalURL
		} else if mediaPrefix != "" && item.fileName != "" {
			item.URL = mediaPrefix + item.ID
		}
		album.Items = append(album.Items, item)
		switch item.Category {
		case categoryOriginal:
			album.Original = append(album.Original, item)
		case categoryRetouched:
			album.Retouched = append(album.Retouched, item)
		case categoryVideo:
			album.Video = append(album.Video, item)
		}
	}
	return album, rows.Err()
}
