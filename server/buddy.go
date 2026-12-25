package main

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"strings"
	"time"
	"unicode/utf8"
)

const (
	buddyStatusRecruiting = "招募中"
	buddyStatusFull       = "已满员"
	buddyStatusFormed     = "已成团"
	buddyStatusCanceled   = "已取消"

	buddyRoleInitiator = "发起人"
	buddyRoleMember    = "搭子"

	buddyMemberJoined = "已加入"
	buddyMemberLeft   = "已退出"

	defaultBuddyTarget = 2
	minBuddyTarget     = 2
	maxBuddyTarget     = 3
)

var allowedBuddyStatuses = map[string]bool{
	buddyStatusRecruiting: true,
	buddyStatusFull:       true,
	buddyStatusFormed:     true,
	buddyStatusCanceled:   true,
}

type sqlQuerier interface {
	ExecContext(ctx context.Context, query string, args ...any) (sql.Result, error)
	QueryContext(ctx context.Context, query string, args ...any) (*sql.Rows, error)
	QueryRowContext(ctx context.Context, query string, args ...any) *sql.Row
}

type buddyCreateInput struct {
	Phone        string   `json:"手机号"`
	AccountID    string   `json:"-"`
	Name         string   `json:"姓名"`
	LookNumber   string   `json:"造型编号"`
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
	TargetSize   int      `json:"目标人数"`
	Requirements string   `json:"搭子要求"`
}

type buddyJoinInput struct {
	Phone        string   `json:"手机号"`
	AccountID    string   `json:"-"`
	Name         string   `json:"姓名"`
	ServiceMode  string   `json:"服务方式"`
	HotelName    string   `json:"酒店名称"`
	HotelRoom    string   `json:"房间备注"`
	HeightCM     int      `json:"身高厘米"`
	WeightKG     int      `json:"体重公斤"`
	ClothingSize string   `json:"服装尺码"`
	AddOnIDs     []string `json:"已选加项"`
}

type buddyLeaveInput struct {
	Phone     string `json:"手机号"`
	AccountID string `json:"-"`
}

type buddyFilter struct {
	ShootDate  string
	ScenicSpot string
	Session    string
	Status     string
}

type buddyPriceDetail struct {
	SoloPrice  int    `json:"单人原价"`
	BuddyPrice int    `json:"拼拍单人价"`
	Savings    int    `json:"每人立省"`
	Note       string `json:"说明"`
}

type buddyShareCard struct {
	Title      string   `json:"标题"`
	Highlights []string `json:"亮点标签"`
	Slogan     string   `json:"招募口令"`
	ShareText  string   `json:"分享文案"`
}

type buddyMemberPublic struct {
	Role        string `json:"角色"`
	DisplayName string `json:"脱敏展示名"`
	Status      string `json:"状态"`
	JoinedAt    string `json:"加入时间"`
}

type buddyMemberAdmin struct {
	ID          string `json:"编号"`
	Role        string `json:"角色"`
	Name        string `json:"姓名"`
	DisplayName string `json:"脱敏展示名"`
	Phone       string `json:"手机号"`
	Status      string `json:"状态"`
	OrderID     string `json:"预约订单编号"`
	OrderNo     string `json:"订单号"`
	JoinedAt    string `json:"加入时间"`
}

type buddyGroupCard struct {
	ID            string           `json:"编号"`
	GroupNo       string           `json:"团号"`
	InitiatorName string           `json:"发起人展示名"`
	LookNumber    string           `json:"造型编号"`
	LookName      string           `json:"造型名称"`
	ScenicSpot    string           `json:"横店景点"`
	ShootDate     string           `json:"拍摄日期"`
	Session       string           `json:"黄金光线场次"`
	SessionLabel  string           `json:"场次名称"`
	TargetSize    int              `json:"目标人数"`
	CurrentSize   int              `json:"当前人数"`
	RemainSlots   int              `json:"可拼名额"`
	BuddyPrice    int              `json:"拼拍单人价"`
	Savings       int              `json:"每人立省"`
	Requirements  string           `json:"搭子要求"`
	Status        string           `json:"拼团状态"`
	CreatedAt     string           `json:"创建时间"`
	PriceDetail   buddyPriceDetail `json:"拼拍价明细"`
	Share         buddyShareCard   `json:"招募海报"`
}

type buddyGroupDetail struct {
	buddyGroupCard
	LookSnapshot map[string]any      `json:"造型信息"`
	Members      []buddyMemberPublic `json:"已加入成员"`
	MeetTime     string              `json:"建议到达时间"`
	StudioHub    string              `json:"妆造工作室"`
	StudioAddr   string              `json:"工作室地址"`
	Photographer string              `json:"摄影师"`
	ShuttleNote  string              `json:"专车接驳安排"`
	Timeline     []timelineStep      `json:"拍摄日行程"`
}

type buddyGroupAdmin struct {
	buddyGroupDetail
	InitiatorPhone string             `json:"发起人手机号"`
	AdminMembers   []buddyMemberAdmin `json:"成员明细"`
}

type buddyGroupRecord struct {
	ID, GroupNo, InitiatorName, InitiatorDisplay, InitiatorPhone string
	LookNumber, LookName, ScenicSpot, ShootDate, Session         string
	Requirements, Status                                         string
	StudioHubName, StudioHubAddress, MeetTime                    string
	Photographer, ShuttleNote, CreatedAt, UpdatedAt              string
	TargetSize, CurrentSize, BuddyPrice, SoloPrice, Savings      int
}

func maskDisplayName(name string) string {
	name = strings.TrimSpace(name)
	runes := []rune(name)
	if len(runes) == 0 {
		return "横店搭子"
	}
	if len(runes) == 1 {
		return string(runes[0]) + "*"
	}
	return string(runes[0]) + strings.Repeat("*", len(runes)-1)
}

func buddyPerPersonPrice(look lookRecord) (solo, perPerson, savings int) {
	solo = look.Solo
	if solo <= 0 {
		solo = look.StartingPrice
	}
	buddyTotal := look.Buddy
	if buddyTotal <= 0 {
		buddyTotal = solo * 2
	}
	perPerson = buddyTotal / 2
	if perPerson <= 0 {
		perPerson = solo
	}
	savings = solo - perPerson
	if savings < 0 {
		savings = 0
	}
	return solo, perPerson, savings
}

func newBuddyGroupNo() (string, error) {
	id, err := newID("")
	if err != nil {
		return "", err
	}
	return "PT" + time.Now().Format("20060102") + strings.ToUpper(id), nil
}

func buddyShare(group buddyGroupRecord) buddyShareCard {
	remain := group.TargetSize - group.CurrentSize
	if remain < 0 {
		remain = 0
	}
	sessionLabel := sessionLabels[group.Session]
	title := fmt.Sprintf("%s · %s 约拍搭子", group.LookName, group.ScenicSpot)
	highlights := []string{
		group.ScenicSpot,
		sessionLabel,
		fmt.Sprintf("还差 %d 人", remain),
		fmt.Sprintf("每人立省 ¥%d", group.Savings),
	}
	slogan := fmt.Sprintf("横店拼拍 %s，%s %s，一起拍%s", group.GroupNo, group.ShootDate, sessionLabel, group.LookName)
	share := fmt.Sprintf("【云裳走秀·横店约拍搭子】%s 正在招募拼拍搭子。造型「%s」，%s 去 %s，%s。拼拍单人价 ¥%d，比单人约拍立省 ¥%d。目标 %d 人，目前 %d 人。%s 招募口令：%s",
		group.InitiatorDisplay, group.LookName, group.ShootDate, group.ScenicSpot, sessionLabel,
		group.BuddyPrice, group.Savings, group.TargetSize, group.CurrentSize, strings.TrimSpace(group.Requirements), group.GroupNo)
	return buddyShareCard{Title: title, Highlights: highlights, Slogan: slogan, ShareText: share}
}

func (rec buddyGroupRecord) toCard() buddyGroupCard {
	remain := rec.TargetSize - rec.CurrentSize
	if remain < 0 {
		remain = 0
	}
	return buddyGroupCard{
		ID: rec.ID, GroupNo: rec.GroupNo, InitiatorName: rec.InitiatorDisplay,
		LookNumber: rec.LookNumber, LookName: rec.LookName, ScenicSpot: rec.ScenicSpot,
		ShootDate: rec.ShootDate, Session: rec.Session, SessionLabel: sessionLabels[rec.Session],
		TargetSize: rec.TargetSize, CurrentSize: rec.CurrentSize, RemainSlots: remain,
		BuddyPrice: rec.BuddyPrice, Savings: rec.Savings, Requirements: rec.Requirements,
		Status: rec.Status, CreatedAt: rec.CreatedAt,
		PriceDetail: buddyPriceDetail{
			SoloPrice: rec.SoloPrice, BuddyPrice: rec.BuddyPrice, Savings: rec.Savings,
			Note: "拼拍价按双人同行价格折成单人价，不含可选加项和酒店上门妆造加价。",
		},
		Share: buddyShare(rec),
	}
}

const buddyGroupSelect = `SELECT id, group_no, initiator_name, initiator_display_name, initiator_phone,
	look_number, look_name, scenic_spot, shoot_date, session, target_size, current_size,
	buddy_price_yuan, solo_price_yuan, savings_yuan, requirements, status,
	studio_hub_name, studio_hub_address, meet_time, photographer, shuttle_note, created_at, updated_at
	FROM buddy_groups`

func scanBuddyGroup(row lookScanner) (buddyGroupRecord, error) {
	var rec buddyGroupRecord
	err := row.Scan(
		&rec.ID, &rec.GroupNo, &rec.InitiatorName, &rec.InitiatorDisplay, &rec.InitiatorPhone,
		&rec.LookNumber, &rec.LookName, &rec.ScenicSpot, &rec.ShootDate, &rec.Session, &rec.TargetSize, &rec.CurrentSize,
		&rec.BuddyPrice, &rec.SoloPrice, &rec.Savings, &rec.Requirements, &rec.Status,
		&rec.StudioHubName, &rec.StudioHubAddress, &rec.MeetTime, &rec.Photographer, &rec.ShuttleNote, &rec.CreatedAt, &rec.UpdatedAt,
	)
	return rec, err
}

func loadBuddyGroup(ctx context.Context, q sqlQuerier, id string) (buddyGroupRecord, error) {
	id = strings.TrimSpace(id)
	if id == "" {
		return buddyGroupRecord{}, errHint(http.StatusNotFound, "没有这个拼拍团")
	}
	row := q.QueryRowContext(ctx, buddyGroupSelect+` WHERE id = ? OR group_no = ?`, id, id)
	rec, err := scanBuddyGroup(row)
	if errors.Is(err, sql.ErrNoRows) {
		return buddyGroupRecord{}, errHint(http.StatusNotFound, "没有这个拼拍团")
	}
	return rec, err
}

func listBuddyGroups(ctx context.Context, db *sql.DB, filter buddyFilter) ([]buddyGroupCard, error) {
	query := buddyGroupSelect + ` WHERE 1=1`
	args := make([]any, 0)
	status := strings.TrimSpace(filter.Status)
	switch status {
	case "", "广场":
		query += ` AND status IN (?, ?)`
		args = append(args, buddyStatusRecruiting, buddyStatusFull)
	case "全部":
	default:
		if !allowedBuddyStatuses[status] {
			return nil, errHint(http.StatusBadRequest, "拼团状态只能是招募中、已满员、已成团、已取消")
		}
		query += ` AND status = ?`
		args = append(args, status)
	}
	if date := strings.TrimSpace(filter.ShootDate); date != "" {
		if !datePattern.MatchString(date) {
			return nil, errHint(http.StatusBadRequest, "拍摄日期格式不正确")
		}
		query += ` AND shoot_date = ?`
		args = append(args, date)
	}
	if spot := strings.TrimSpace(filter.ScenicSpot); spot != "" {
		if !spotSet[spot] {
			return nil, errHint(http.StatusBadRequest, "横店景点只能是秦王宫、清明上河图、明清宫苑、广州街·香港街")
		}
		query += ` AND scenic_spot = ?`
		args = append(args, spot)
	}
	if session := strings.TrimSpace(filter.Session); session != "" {
		if session != sessionMorning && session != sessionSunset {
			return nil, errHint(http.StatusBadRequest, "黄金光线场次只能是早起清凉场或日落夜景场")
		}
		query += ` AND session = ?`
		args = append(args, session)
	}
	query += ` ORDER BY shoot_date, created_at DESC, id DESC`
	rows, err := db.QueryContext(ctx, query, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	items := make([]buddyGroupCard, 0)
	for rows.Next() {
		rec, err := scanBuddyGroup(rows)
		if err != nil {
			return nil, err
		}
		items = append(items, rec.toCard())
	}
	return items, rows.Err()
}

func listPublicMembers(ctx context.Context, q sqlQuerier, groupID string) ([]buddyMemberPublic, error) {
	rows, err := q.QueryContext(ctx, `SELECT role, display_name, status, joined_at
		FROM buddy_group_members WHERE group_id = ? AND status = ? ORDER BY joined_at, id`, groupID, buddyMemberJoined)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	items := make([]buddyMemberPublic, 0)
	for rows.Next() {
		var item buddyMemberPublic
		if err := rows.Scan(&item.Role, &item.DisplayName, &item.Status, &item.JoinedAt); err != nil {
			return nil, err
		}
		items = append(items, item)
	}
	return items, rows.Err()
}

func listAdminMembers(ctx context.Context, q sqlQuerier, groupID string) ([]buddyMemberAdmin, error) {
	rows, err := q.QueryContext(ctx, `SELECT m.id, m.role, m.guest_name, m.display_name, m.guest_phone, m.status, m.order_id, COALESCE(o.order_no, ''), m.joined_at
		FROM buddy_group_members m LEFT JOIN booking_orders o ON o.id = m.order_id
		WHERE m.group_id = ? ORDER BY m.joined_at, m.id`, groupID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	items := make([]buddyMemberAdmin, 0)
	for rows.Next() {
		var item buddyMemberAdmin
		if err := rows.Scan(&item.ID, &item.Role, &item.Name, &item.DisplayName, &item.Phone, &item.Status, &item.OrderID, &item.OrderNo, &item.JoinedAt); err != nil {
			return nil, err
		}
		items = append(items, item)
	}
	return items, rows.Err()
}

func buddyLookSnapshot(ctx context.Context, q sqlQuerier, lookNumber string) (map[string]any, error) {
	row := q.QueryRowContext(ctx, `SELECT number, name, category, item_count, starting_price_yuan, image_name,
		styling_duration_minutes, recommended_spots, solo_price_yuan, buddy_price_yuan,
		hotel_vip_price_yuan, included_deliverables, COALESCE(package_id, '')
		FROM looks WHERE number = ?`, lookNumber)
	look, err := scanLook(row)
	if errors.Is(err, sql.ErrNoRows) {
		return map[string]any{}, nil
	}
	if err != nil {
		return nil, err
	}
	solo, perPerson, savings := buddyPerPersonPrice(look)
	return map[string]any{
		"编号": look.Number, "名称": look.Name, "分类": look.Category, "模特图片": look.ImageName,
		"妆造时长分钟": look.Duration, "单人价格": solo, "双人同行价格": look.Buddy,
		"拼拍单人价": perPerson, "每人立省": savings, "成片交付": look.Deliverables,
	}, nil
}

func getBuddyGroupDetail(ctx context.Context, db *sql.DB, id string) (buddyGroupDetail, error) {
	rec, err := loadBuddyGroup(ctx, db, id)
	if err != nil {
		return buddyGroupDetail{}, err
	}
	members, err := listPublicMembers(ctx, db, rec.ID)
	if err != nil {
		return buddyGroupDetail{}, err
	}
	look, err := buddyLookSnapshot(ctx, db, rec.LookNumber)
	if err != nil {
		return buddyGroupDetail{}, err
	}
	meet, depart, shoot, ret := defaultTimeline(rec.Session)
	if rec.MeetTime != "" {
		meet = rec.MeetTime
	}
	return buddyGroupDetail{
		buddyGroupCard: rec.toCard(),
		LookSnapshot:   look,
		Members:        members,
		MeetTime:       rec.MeetTime,
		StudioHub:      rec.StudioHubName,
		StudioAddr:     rec.StudioHubAddress,
		Photographer:   rec.Photographer,
		ShuttleNote:    rec.ShuttleNote,
		Timeline: []timelineStep{
			{Name: "妆造集合", Time: meet},
			{Name: "出发去景区", Time: depart},
			{Name: "黄金光线开拍", Time: shoot},
			{Name: "返回工作室", Time: ret},
		},
	}, nil
}

func getBuddyGroupAdmin(ctx context.Context, db *sql.DB, id string) (buddyGroupAdmin, error) {
	detail, err := getBuddyGroupDetail(ctx, db, id)
	if err != nil {
		return buddyGroupAdmin{}, err
	}
	rec, err := loadBuddyGroup(ctx, db, id)
	if err != nil {
		return buddyGroupAdmin{}, err
	}
	members, err := listAdminMembers(ctx, db, rec.ID)
	if err != nil {
		return buddyGroupAdmin{}, err
	}
	return buddyGroupAdmin{buddyGroupDetail: detail, InitiatorPhone: rec.InitiatorPhone, AdminMembers: members}, nil
}

func validateBuddyGuest(in orderCreateInput) error {
	if !phonePattern.MatchString(in.Phone) {
		return errHint(http.StatusBadRequest, "请填写正确的手机号")
	}
	if in.Name == "" {
		return errHint(http.StatusBadRequest, "请填写姓名")
	}
	if utf8.RuneCountInString(in.Name) > 40 {
		return errHint(http.StatusBadRequest, "姓名请不要超过 40 个字")
	}
	return nil
}

func prepareBuddyOrder(ctx context.Context, q sqlQuerier, in orderCreateInput, mode string, basePrice int) (orderCreateInput, lookRecord, []priceLine, int, string, error) {
	in.Phone = strings.TrimSpace(in.Phone)
	in.Name = strings.TrimSpace(in.Name)
	in.LookNumber = strings.TrimSpace(in.LookNumber)
	in.ShootDate = strings.TrimSpace(in.ShootDate)
	in.Session = strings.TrimSpace(in.Session)
	in.ScenicSpot = strings.TrimSpace(in.ScenicSpot)
	in.ServiceMode = strings.TrimSpace(in.ServiceMode)
	in.HotelName = strings.TrimSpace(in.HotelName)
	in.HotelRoom = strings.TrimSpace(in.HotelRoom)
	in.ClothingSize = strings.TrimSpace(in.ClothingSize)
	in.BookingMode = mode
	if in.ServiceMode == "" {
		in.ServiceMode = serviceStudioHub
	}
	if err := validateBuddyGuest(in); err != nil {
		return in, lookRecord{}, nil, 0, "", err
	}
	if in.LookNumber == "" {
		return in, lookRecord{}, nil, 0, "", errHint(http.StatusBadRequest, "请选择造型")
	}
	if !datePattern.MatchString(in.ShootDate) {
		return in, lookRecord{}, nil, 0, "", errHint(http.StatusBadRequest, "请填写拍摄日期，格式为年-月-日")
	}
	if _, err := time.Parse("2006-01-02", in.ShootDate); err != nil {
		return in, lookRecord{}, nil, 0, "", errHint(http.StatusBadRequest, "请填写拍摄日期，格式为年-月-日")
	}
	if in.Session != sessionMorning && in.Session != sessionSunset {
		return in, lookRecord{}, nil, 0, "", errHint(http.StatusBadRequest, "黄金光线场次只能是早起清凉场或日落夜景场")
	}
	if !spotSet[in.ScenicSpot] {
		return in, lookRecord{}, nil, 0, "", errHint(http.StatusBadRequest, "横店景点只能是秦王宫、清明上河图、明清宫苑、广州街·香港街")
	}
	if in.ServiceMode != serviceStudioHub && in.ServiceMode != serviceHotelVIP {
		return in, lookRecord{}, nil, 0, "", errHint(http.StatusBadRequest, "服务方式只能是妆造工作室集合或酒店上门妆造")
	}
	if in.ServiceMode == serviceHotelVIP && in.HotelName == "" {
		return in, lookRecord{}, nil, 0, "", errHint(http.StatusBadRequest, "酒店上门妆造请填写酒店名称")
	}
	if utf8.RuneCountInString(in.HotelName) > 40 || utf8.RuneCountInString(in.HotelRoom) > 60 {
		return in, lookRecord{}, nil, 0, "", errHint(http.StatusBadRequest, "酒店名称或房间备注过长")
	}
	if in.HeightCM < 100 || in.HeightCM > 220 {
		return in, lookRecord{}, nil, 0, "", errHint(http.StatusBadRequest, "请填写身高，单位厘米")
	}
	if in.WeightKG < 30 || in.WeightKG > 150 {
		return in, lookRecord{}, nil, 0, "", errHint(http.StatusBadRequest, "请填写体重，单位公斤")
	}
	if in.ClothingSize == "" {
		return in, lookRecord{}, nil, 0, "", errHint(http.StatusBadRequest, "请填写服装尺码")
	}
	if utf8.RuneCountInString(in.ClothingSize) > 20 {
		return in, lookRecord{}, nil, 0, "", errHint(http.StatusBadRequest, "服装尺码请不要超过 20 个字")
	}
	row := q.QueryRowContext(ctx, `SELECT number, name, category, item_count, starting_price_yuan, image_name,
		styling_duration_minutes, recommended_spots, solo_price_yuan, buddy_price_yuan,
		hotel_vip_price_yuan, included_deliverables, COALESCE(package_id, '')
		FROM looks WHERE number = ?`, in.LookNumber)
	look, err := scanLook(row)
	if errors.Is(err, sql.ErrNoRows) {
		return in, lookRecord{}, nil, 0, "", errHint(http.StatusBadRequest, "没有这套造型")
	}
	if err != nil {
		return in, lookRecord{}, nil, 0, "", err
	}
	if look.Solo <= 0 {
		look.Solo = look.StartingPrice
	}
	if look.Buddy <= 0 {
		look.Buddy = look.Solo * 2
	}
	catalogRows, err := q.QueryContext(ctx, `SELECT id, name, price_yuan FROM package_add_ons ORDER BY sort_order, id`)
	if err != nil {
		return in, lookRecord{}, nil, 0, "", err
	}
	catalog := make([]addOn, 0)
	for catalogRows.Next() {
		var item addOn
		if err := catalogRows.Scan(&item.ID, &item.Name, &item.Price); err != nil {
			_ = catalogRows.Close()
			return in, lookRecord{}, nil, 0, "", err
		}
		catalog = append(catalog, item)
	}
	if err := catalogRows.Err(); err != nil {
		_ = catalogRows.Close()
		return in, lookRecord{}, nil, 0, "", err
	}
	_ = catalogRows.Close()
	byID := map[string]addOn{}
	for _, item := range catalog {
		byID[item.ID] = item
	}
	lines := make([]priceLine, 0)
	addonsTotal := 0
	if in.ServiceMode == serviceHotelVIP {
		lines = append(lines, priceLine{ID: "hotel_vip", Name: "酒店上门妆造", Price: look.VIP})
		addonsTotal += look.VIP
	}
	seen := map[string]bool{}
	for _, id := range in.AddOnIDs {
		id = strings.TrimSpace(id)
		if id == "" {
			continue
		}
		item, ok := byID[id]
		if !ok {
			return in, lookRecord{}, nil, 0, "", errHint(http.StatusBadRequest, "没有这项加项")
		}
		if seen[id] {
			return in, lookRecord{}, nil, 0, "", errHint(http.StatusBadRequest, "同一加项请不要重复选择")
		}
		seen[id] = true
		lines = append(lines, priceLine{ID: item.ID, Name: item.Name, Price: item.Price})
		addonsTotal += item.Price
	}
	deliver := look.Deliverables
	if deliver == "" {
		deliver = defaultDeliverables
	}
	return in, look, lines, addonsTotal, deliver, nil
}

func insertBuddyOrder(ctx context.Context, q sqlQuerier, in orderCreateInput, look lookRecord, lines []priceLine, addonsTotal, basePrice int, deliver, groupID string) (string, error) {
	lookSnap := map[string]any{
		"编号": look.Number, "名称": look.Name, "分类": look.Category, "模特图片": look.ImageName,
		"妆造时长分钟": look.Duration, "单人价格": look.Solo, "双人同行价格": look.Buddy,
		"酒店上门妆造加价": look.VIP, "成片交付": look.Deliverables, "拼拍单人价": basePrice,
	}
	lookJSON, _ := json.Marshal(lookSnap)
	pkgJSON, _ := json.Marshal(map[string]any{})
	addonsJSON, _ := json.Marshal(lines)
	id, err := newID("order-")
	if err != nil {
		return "", err
	}
	orderNo, err := newOrderNo()
	if err != nil {
		return "", err
	}
	now := time.Now().UTC().Format("2006-01-02T15:04:05.000000000Z")
	meet, depart, shoot, ret := defaultTimeline(in.Session)
	accountID := resolveAccountID(in.AccountID, in.Phone)
	_, err = q.ExecContext(ctx, insertOrderSQL,
		id, orderNo, in.Phone, in.Name, in.LookNumber, nil, string(lookJSON), string(pkgJSON),
		in.BookingMode, in.ShootDate, in.Session, in.ScenicSpot, in.ServiceMode, in.HotelName, in.HotelRoom,
		in.HeightCM, in.WeightKG, in.ClothingSize, basePrice, string(addonsJSON), addonsTotal, basePrice+addonsTotal,
		deliver, statusPending, defaultStudioHubName, defaultStudioHubAddress, "", "", "景区接驳车往返妆造工作室与拍摄景点",
		meet, depart, shoot, ret, groupID, accountID, now, now,
	)
	return id, err
}

func createBuddyGroup(ctx context.Context, db *sql.DB, in buddyCreateInput) (buddyGroupDetail, bookingOrder, error) {
	target := in.TargetSize
	if target == 0 {
		target = defaultBuddyTarget
	}
	if target < minBuddyTarget || target > maxBuddyTarget {
		return buddyGroupDetail{}, bookingOrder{}, errHint(http.StatusBadRequest, "目标人数只能是 2 人或 3 人")
	}
	req := strings.TrimSpace(in.Requirements)
	if utf8.RuneCountInString(req) > 80 {
		return buddyGroupDetail{}, bookingOrder{}, errHint(http.StatusBadRequest, "搭子要求请不要超过 80 个字")
	}
	tx, err := db.BeginTx(ctx, nil)
	if err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	defer func() { _ = tx.Rollback() }()

	orderIn := orderCreateInput{
		Phone: in.Phone, Name: in.Name, LookNumber: in.LookNumber, ShootDate: in.ShootDate, Session: in.Session,
		ScenicSpot: in.ScenicSpot, ServiceMode: in.ServiceMode, HotelName: in.HotelName, HotelRoom: in.HotelRoom,
		HeightCM: in.HeightCM, WeightKG: in.WeightKG, ClothingSize: in.ClothingSize, AddOnIDs: in.AddOnIDs,
		AccountID: in.AccountID,
	}
	cleaned, look, lines, addonsTotal, deliver, err := prepareBuddyOrder(ctx, tx, orderIn, bookingModeBuddyInit, 0)
	if err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	solo, perPerson, savings := buddyPerPersonPrice(look)
	groupID, err := newID("buddy-")
	if err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	groupNo, err := newBuddyGroupNo()
	if err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	now := time.Now().UTC().Format("2006-01-02T15:04:05.000000000Z")
	meet, _, _, _ := defaultTimeline(cleaned.Session)
	display := maskDisplayName(cleaned.Name)
	accountID := resolveAccountID(cleaned.AccountID, cleaned.Phone)
	_, err = tx.ExecContext(ctx, `INSERT INTO buddy_groups (
		id, group_no, initiator_name, initiator_display_name, initiator_phone, look_number, look_name,
		scenic_spot, shoot_date, session, target_size, current_size, buddy_price_yuan, solo_price_yuan, savings_yuan,
		requirements, status, studio_hub_name, studio_hub_address, meet_time, photographer, shuttle_note, initiator_account_id, created_at, updated_at
	) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		groupID, groupNo, cleaned.Name, display, cleaned.Phone, look.Number, look.Name,
		cleaned.ScenicSpot, cleaned.ShootDate, cleaned.Session, target, 1, perPerson, solo, savings,
		req, buddyStatusRecruiting, defaultStudioHubName, defaultStudioHubAddress, meet, "", "景区接驳车往返妆造工作室与拍摄景点", accountID, now, now,
	)
	if err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	orderID, err := insertBuddyOrder(ctx, tx, cleaned, look, lines, addonsTotal, perPerson, deliver, groupID)
	if err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	memberID, err := newID("member-")
	if err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	_, err = tx.ExecContext(ctx, `INSERT INTO buddy_group_members (
		id, group_id, order_id, role, guest_name, display_name, guest_phone, status, joined_at, guest_account_id
	) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		memberID, groupID, orderID, buddyRoleInitiator, cleaned.Name, display, cleaned.Phone, buddyMemberJoined, now, accountID,
	)
	if err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	if err := tx.Commit(); err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	detail, err := getBuddyGroupDetail(ctx, db, groupID)
	if err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	order, err := loadOrder(ctx, db, orderID, "/api/delivery/")
	return detail, order, err
}

func joinBuddyGroup(ctx context.Context, db *sql.DB, groupID string, in buddyJoinInput) (buddyGroupDetail, bookingOrder, error) {
	tx, err := db.BeginTx(ctx, nil)
	if err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	defer func() { _ = tx.Rollback() }()

	rec, err := loadBuddyGroup(ctx, tx, groupID)
	if err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	if rec.Status != buddyStatusRecruiting {
		return buddyGroupDetail{}, bookingOrder{}, errHint(http.StatusBadRequest, "这个拼拍团现在不能加入")
	}
	if rec.CurrentSize >= rec.TargetSize {
		return buddyGroupDetail{}, bookingOrder{}, errHint(http.StatusBadRequest, "这个拼拍团已经满员")
	}
	phone := strings.TrimSpace(in.Phone)
	if !phonePattern.MatchString(phone) {
		return buddyGroupDetail{}, bookingOrder{}, errHint(http.StatusBadRequest, "请填写正确的手机号")
	}
	accountID := resolveAccountID(in.AccountID, phone)
	var existing int
	if err := tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM buddy_group_members WHERE group_id = ? AND status = ? AND (guest_account_id = ? OR ((guest_account_id = '' OR guest_account_id = guest_phone) AND guest_phone = ?))`,
		rec.ID, buddyMemberJoined, accountID, phone).Scan(&existing); err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	if existing > 0 {
		return buddyGroupDetail{}, bookingOrder{}, errHint(http.StatusBadRequest, "同一手机号不能重复加入同一团")
	}
	orderIn := orderCreateInput{
		Phone: in.Phone, Name: in.Name, LookNumber: rec.LookNumber, ShootDate: rec.ShootDate, Session: rec.Session,
		ScenicSpot: rec.ScenicSpot, ServiceMode: in.ServiceMode, HotelName: in.HotelName, HotelRoom: in.HotelRoom,
		HeightCM: in.HeightCM, WeightKG: in.WeightKG, ClothingSize: in.ClothingSize, AddOnIDs: in.AddOnIDs,
		AccountID: accountID,
	}
	cleaned, look, lines, addonsTotal, deliver, err := prepareBuddyOrder(ctx, tx, orderIn, bookingModeBuddyJoin, rec.BuddyPrice)
	if err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	orderID, err := insertBuddyOrder(ctx, tx, cleaned, look, lines, addonsTotal, rec.BuddyPrice, deliver, rec.ID)
	if err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	memberID, err := newID("member-")
	if err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	now := time.Now().UTC().Format("2006-01-02T15:04:05.000000000Z")
	display := maskDisplayName(cleaned.Name)
	_, err = tx.ExecContext(ctx, `INSERT INTO buddy_group_members (
		id, group_id, order_id, role, guest_name, display_name, guest_phone, status, joined_at, guest_account_id
	) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		memberID, rec.ID, orderID, buddyRoleMember, cleaned.Name, display, cleaned.Phone, buddyMemberJoined, now, accountID,
	)
	if err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	nextSize := rec.CurrentSize + 1
	nextStatus := rec.Status
	if nextSize >= rec.TargetSize {
		nextStatus = buddyStatusFull
	}
	_, err = tx.ExecContext(ctx, `UPDATE buddy_groups SET current_size = ?, status = ?, updated_at = ? WHERE id = ?`,
		nextSize, nextStatus, now, rec.ID)
	if err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	if err := tx.Commit(); err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	detail, err := getBuddyGroupDetail(ctx, db, rec.ID)
	if err != nil {
		return buddyGroupDetail{}, bookingOrder{}, err
	}
	order, err := loadOrder(ctx, db, orderID, "/api/delivery/")
	return detail, order, err
}

func leaveBuddyGroup(ctx context.Context, db *sql.DB, groupID, phone, accountID string) (buddyGroupDetail, error) {
	phone = strings.TrimSpace(phone)
	accountID = resolveAccountID(accountID, phone)
	if accountID == "" && !phonePattern.MatchString(phone) {
		return buddyGroupDetail{}, errHint(http.StatusBadRequest, "请填写正确的手机号")
	}
	if phone != "" && !phonePattern.MatchString(phone) && accountID == phone {
		return buddyGroupDetail{}, errHint(http.StatusBadRequest, "请填写正确的手机号")
	}
	tx, err := db.BeginTx(ctx, nil)
	if err != nil {
		return buddyGroupDetail{}, err
	}
	defer func() { _ = tx.Rollback() }()

	rec, err := loadBuddyGroup(ctx, tx, groupID)
	if err != nil {
		return buddyGroupDetail{}, err
	}
	if rec.Status == buddyStatusCanceled || rec.Status == buddyStatusFormed {
		return buddyGroupDetail{}, errHint(http.StatusBadRequest, "这个拼拍团现在不能退出")
	}
	var memberID, orderID, role string
	err = tx.QueryRowContext(ctx, `SELECT id, order_id, role FROM buddy_group_members
		WHERE group_id = ? AND status = ? AND (guest_account_id = ? OR ((guest_account_id = '' OR guest_account_id = guest_phone) AND guest_phone = ?))`,
		rec.ID, buddyMemberJoined, accountID, phone).
		Scan(&memberID, &orderID, &role)
	if errors.Is(err, sql.ErrNoRows) {
		return buddyGroupDetail{}, errHint(http.StatusBadRequest, "这个手机号不在该拼拍团中")
	}
	if err != nil {
		return buddyGroupDetail{}, err
	}
	now := time.Now().UTC().Format("2006-01-02T15:04:05.000000000Z")
	if _, err := tx.ExecContext(ctx, `UPDATE buddy_group_members SET status = ? WHERE id = ?`, buddyMemberLeft, memberID); err != nil {
		return buddyGroupDetail{}, err
	}
	if _, err := tx.ExecContext(ctx, `UPDATE booking_orders SET status = ?, updated_at = ? WHERE id = ?`, statusCanceled, now, orderID); err != nil {
		return buddyGroupDetail{}, err
	}
	nextSize := rec.CurrentSize - 1
	if nextSize < 0 {
		nextSize = 0
	}
	nextStatus := rec.Status
	if role == buddyRoleInitiator && nextSize == 0 {
		nextStatus = buddyStatusCanceled
	} else if nextSize < rec.TargetSize && rec.Status == buddyStatusFull {
		nextStatus = buddyStatusRecruiting
	}
	if _, err := tx.ExecContext(ctx, `UPDATE buddy_groups SET current_size = ?, status = ?, updated_at = ? WHERE id = ?`,
		nextSize, nextStatus, now, rec.ID); err != nil {
		return buddyGroupDetail{}, err
	}
	if err := tx.Commit(); err != nil {
		return buddyGroupDetail{}, err
	}
	return getBuddyGroupDetail(ctx, db, rec.ID)
}

type buddyScheduleInput struct {
	StudioHubName    string
	StudioHubAddress string
	MeetTime         string
	Photographer     string
	ShuttleNote      string
}

func syncBuddyGroupSchedule(ctx context.Context, db *sql.DB, id string, in buddyScheduleInput) (buddyGroupAdmin, error) {
	name := strings.TrimSpace(in.StudioHubName)
	address := strings.TrimSpace(in.StudioHubAddress)
	meet := strings.TrimSpace(in.MeetTime)
	photographer := strings.TrimSpace(in.Photographer)
	shuttle := strings.TrimSpace(in.ShuttleNote)
	if name == "" {
		return buddyGroupAdmin{}, errHint(http.StatusBadRequest, "请填写妆造工作室名称")
	}
	if address == "" {
		return buddyGroupAdmin{}, errHint(http.StatusBadRequest, "请填写工作室地址")
	}
	if meet == "" {
		return buddyGroupAdmin{}, errHint(http.StatusBadRequest, "请填写建议到达时间")
	}
	if !timePattern.MatchString(meet) {
		return buddyGroupAdmin{}, errHint(http.StatusBadRequest, "建议到达时间请按小时:分钟填写，例如 05:40")
	}
	if utf8.RuneCountInString(name) > 40 || utf8.RuneCountInString(address) > 80 {
		return buddyGroupAdmin{}, errHint(http.StatusBadRequest, "工作室名称或地址过长")
	}
	if utf8.RuneCountInString(photographer) > 40 {
		return buddyGroupAdmin{}, errHint(http.StatusBadRequest, "摄影师请不要超过 40 个字")
	}
	if utf8.RuneCountInString(shuttle) > 80 {
		return buddyGroupAdmin{}, errHint(http.StatusBadRequest, "专车接驳安排请不要超过 80 个字")
	}
	tx, err := db.BeginTx(ctx, nil)
	if err != nil {
		return buddyGroupAdmin{}, err
	}
	defer func() { _ = tx.Rollback() }()
	rec, err := loadBuddyGroup(ctx, tx, id)
	if err != nil {
		return buddyGroupAdmin{}, err
	}
	now := time.Now().UTC().Format("2006-01-02T15:04:05.000000000Z")
	if _, err := tx.ExecContext(ctx, `UPDATE buddy_groups SET
		studio_hub_name = ?, studio_hub_address = ?, meet_time = ?, photographer = ?, shuttle_note = ?, updated_at = ?
		WHERE id = ?`, name, address, meet, photographer, shuttle, now, rec.ID); err != nil {
		return buddyGroupAdmin{}, err
	}
	stylist := photographer
	if photographer != "" {
		stylist = "摄影师：" + photographer
	}
	_, err = tx.ExecContext(ctx, `UPDATE booking_orders SET
		studio_hub_name = ?, studio_hub_address = ?, meet_time = ?, stylist_note = ?, shuttle_note = ?, updated_at = ?
		WHERE buddy_group_id = ? AND status != ? AND id IN (
			SELECT order_id FROM buddy_group_members WHERE group_id = ? AND status = ?
		)`, name, address, meet, stylist, shuttle, now, rec.ID, statusCanceled, rec.ID, buddyMemberJoined)
	if err != nil {
		return buddyGroupAdmin{}, err
	}
	if err := tx.Commit(); err != nil {
		return buddyGroupAdmin{}, err
	}
	return getBuddyGroupAdmin(ctx, db, rec.ID)
}

func updateBuddyGroupStatus(ctx context.Context, db *sql.DB, id, status string) (buddyGroupAdmin, error) {
	status = strings.TrimSpace(status)
	if !allowedBuddyStatuses[status] {
		return buddyGroupAdmin{}, errHint(http.StatusBadRequest, "拼团状态只能是招募中、已满员、已成团、已取消")
	}
	rec, err := loadBuddyGroup(ctx, db, id)
	if err != nil {
		return buddyGroupAdmin{}, err
	}
	now := time.Now().UTC().Format("2006-01-02T15:04:05.000000000Z")
	if _, err := db.ExecContext(ctx, `UPDATE buddy_groups SET status = ?, updated_at = ? WHERE id = ?`, status, now, rec.ID); err != nil {
		return buddyGroupAdmin{}, err
	}
	return getBuddyGroupAdmin(ctx, db, rec.ID)
}

func listAdminBuddyGroups(ctx context.Context, db *sql.DB, status, date string) ([]buddyGroupCard, error) {
	filter := buddyFilter{Status: strings.TrimSpace(status), ShootDate: strings.TrimSpace(date)}
	if filter.Status == "" {
		filter.Status = "全部"
	}
	return listBuddyGroups(ctx, db, filter)
}
