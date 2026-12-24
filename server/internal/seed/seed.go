// Package seed 把集中存放的示例数据写入 SQLite。
// 已经存在的主键不会覆盖，也不会再插一行。
package seed

import (
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
)

// File 是 sample/sample.json 的形状。键用简体中文，方便以后整份替换。
type File struct {
	Note     string       `json:"说明"`
	AddOns   []AddOn      `json:"可选加项"`
	Packages []Package    `json:"套餐"`
	Looks    []Look       `json:"造型"`
	Places   []Place      `json:"合作地点"`
	Shops    []RentalShop `json:"租赁店"`
}

// RentalShop 是后台示例里的租赁店。不是真实店家。
type RentalShop struct {
	ID       string          `json:"编号"`
	Name     string          `json:"名称"`
	Garments []SampleGarment `json:"衣服"`
}

// SampleGarment 是一家示例店里已经录入的衣服。
// 照片是 sample/clothing 下的文件名。服装价格在一套有两件服装时，是这两件相加。
type SampleGarment struct {
	ID            string `json:"编号"`
	Name          string `json:"名称"`
	Dynasty       string `json:"朝代款式"`
	Color         string `json:"颜色"`
	Pattern       string `json:"纹样"`
	Accessories   string `json:"配饰"`
	ClothingPrice int    `json:"服装价格"`
	HairPrice     int    `json:"发型价格"`
	MakeupPrice   int    `json:"妆造价格"`
	Photo         string `json:"照片"`
}

type AddOn struct {
	ID    string `json:"编号"`
	Name  string `json:"名称"`
	Price int    `json:"价格"`
}

type Package struct {
	ID            string       `json:"编号"`
	Number        string       `json:"序号"`
	Name          string       `json:"名称"`
	Summary       string       `json:"简介"`
	ImageName     string       `json:"主图"`
	Category      string       `json:"分类"`
	SeriesLabel   string       `json:"系列名"`
	IncludedItems string       `json:"包含项目"`
	IncludedLine  string       `json:"列表包含项目"`
	Duration      string       `json:"使用时长"`
	Scene         string       `json:"适合场景"`
	DetailLine    string       `json:"列表说明"`
	Price         int          `json:"价格"`
	Deposit       int          `json:"押金"`
	FullyBooked   bool         `json:"是否已约满"`
	ListingStatus string       `json:"上架或下架"`
	CeremonyZone  bool         `json:"是否用于仪式专区"`
	Shoot         ShootProfile `json:"横店拍摄"`
}

// ShootProfile 是 1.1a 横店旅拍的妆造时长、推荐景点和透明价格。
type ShootProfile struct {
	DurationMinutes int      `json:"妆造时长分钟"`
	Spots           []string `json:"推荐景点"`
	SoloPrice       int      `json:"单人价格"`
	BuddyPrice      int      `json:"双人同行价格"`
	HotelVIPPrice   int      `json:"酒店上门妆造加价"`
	Deliverables    string   `json:"成片交付"`
}

type Look struct {
	Number        string       `json:"编号"`
	Name          string       `json:"名称"`
	Category      string       `json:"分类"`
	ItemCount     int          `json:"包含项目数"`
	StartingPrice int          `json:"起步价"`
	ImageName     string       `json:"模特图片"`
	PackageID     *string      `json:"对应的套餐"`
	Shoot         ShootProfile `json:"横店拍摄"`
	Items         []LookItem   `json:"项目"`
}

type LookItem struct {
	ID          string  `json:"编号"`
	Category    string  `json:"类别"`
	Name        string  `json:"名称"`
	Note        string  `json:"说明"`
	Price       int     `json:"价格"`
	Unavailable bool    `json:"是否暂不可约"`
	ImageName   *string `json:"图片名"`
	Placeholder string  `json:"占位文字"`
}

type Place struct {
	ID                    string   `json:"编号"`
	Number                string   `json:"序号"`
	Name                  string   `json:"名称"`
	PartnerType           string   `json:"合作类型"`
	City                  string   `json:"城市"`
	Address               *string  `json:"地址"`
	ContactName           *string  `json:"联系人"`
	ContactPhone          *string  `json:"联系电话"`
	CooperationStatus     string   `json:"合作状态"`
	CooperationStartDate  *string  `json:"合作开始日期"`
	Remark                *string  `json:"备注"`
	BusinessScope         *string  `json:"商家合作内容"`
	SupportsHotelDelivery bool     `json:"是否支持送到酒店"`
	SupportsStorePickup   *bool    `json:"是否支持到店自取"`
	ShootPeriods          *string  `json:"可拍时段"`
	ShootFee              *string  `json:"拍摄收费"`
	RowNote               string   `json:"列表说明"`
	ImageName             string   `json:"图片名"`
	ImageFocusY           float64  `json:"图片竖直裁切"`
	Spots                 []string `json:"可选取景点"`
	PackageIDs            []string `json:"可约套餐"`
}

// Result 只说明这一次新写进库的条数。已存在的行不算在内。
type Result struct {
	Packages        int
	AddOns          int
	Looks           int
	LookItems       int
	Partners        int
	PartnerSpots    int
	PartnerPackages int
	Shops           int
	Garments        int
}

func (r Result) Total() int {
	return r.Packages + r.AddOns + r.Looks + r.LookItems + r.Partners + r.PartnerSpots + r.PartnerPackages + r.Shops + r.Garments
}

var (
	packageCategories = map[string]bool{"日常": true, "旅拍": true, "仪式": true}
	lookCategories    = map[string]bool{"唐制": true, "宋制": true, "明制": true, "仪式": true}
	itemCategories    = map[string]bool{"服装": true, "配饰": true, "妆造": true, "发型": true, "跟拍": true}
	listingStatuses   = map[string]bool{"上架": true, "下架": true}
	coopStatuses      = map[string]bool{"合作中": true, "已暂停": true}
	// 旅拍点是客户端合作地点的类型。规范里的五类也允许出现在文件里，这一步的示例没有那几条。
	partnerTypes = map[string]bool{
		"商家": true, "酒店": true, "景区": true, "汉服线下店": true, "拍摄团队": true, "旅拍点": true,
	}
)

// Load 读取示例文件。多出来的键会报错，避免写错字段名还照样启动。
func Load(path string) (File, error) {
	f, err := os.Open(path)
	if err != nil {
		return File{}, fmt.Errorf("打开示例数据 %s: %w", path, err)
	}
	defer f.Close()
	dec := json.NewDecoder(f)
	dec.DisallowUnknownFields()
	var file File
	if err := dec.Decode(&file); err != nil {
		return File{}, fmt.Errorf("解析示例数据: %w", err)
	}
	if err := file.validate(); err != nil {
		return File{}, err
	}
	return file, nil
}

// Apply 把示例写入数据库。主键已存在时跳过，不更新原来的内容。
func Apply(db *sql.DB, file File) (Result, error) {
	tx, err := db.Begin()
	if err != nil {
		return Result{}, fmt.Errorf("开始写入示例数据: %w", err)
	}
	rolled := false
	defer func() {
		if !rolled {
			_ = tx.Rollback()
		}
	}()

	var result Result
	packageIDs := map[string]bool{}
	for _, item := range file.Packages {
		inserted, err := insert(tx, `INSERT OR IGNORE INTO packages (
			id, number, name, summary, image_name, category, series_label,
			included_items, included_line, duration, scene, detail_line,
			price_yuan, deposit_yuan, is_fully_booked, listing_status, used_in_ceremony_zone,
			styling_duration_minutes, recommended_spots, solo_price_yuan, buddy_price_yuan,
			hotel_vip_price_yuan, included_deliverables
		) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
			item.ID, item.Number, item.Name, item.Summary, item.ImageName, item.Category, item.SeriesLabel,
			item.IncludedItems, item.IncludedLine, item.Duration, item.Scene, item.DetailLine,
			item.Price, item.Deposit, boolInt(item.FullyBooked), item.ListingStatus, boolInt(item.CeremonyZone),
			item.Shoot.DurationMinutes, joinSpots(item.Shoot.Spots), item.Shoot.SoloPrice, item.Shoot.BuddyPrice,
			item.Shoot.HotelVIPPrice, item.Shoot.Deliverables,
		)
		if err != nil {
			return Result{}, fmt.Errorf("写入套餐 %s: %w", item.Name, err)
		}
		if inserted {
			result.Packages++
		}
		packageIDs[item.ID] = true
	}
	for i, item := range file.AddOns {
		inserted, err := insert(tx, `INSERT OR IGNORE INTO package_add_ons (
			id, name, price_yuan, sort_order
		) VALUES (?, ?, ?, ?)`, item.ID, item.Name, item.Price, i+1)
		if err != nil {
			return Result{}, fmt.Errorf("写入可选加项 %s: %w", item.Name, err)
		}
		if inserted {
			result.AddOns++
		}
	}
	for _, look := range file.Looks {
		inserted, err := insert(tx, `INSERT OR IGNORE INTO looks (
			number, name, category, item_count, starting_price_yuan, image_name, package_id,
			styling_duration_minutes, recommended_spots, solo_price_yuan, buddy_price_yuan,
			hotel_vip_price_yuan, included_deliverables
		) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
			look.Number, look.Name, look.Category, look.ItemCount, look.StartingPrice, look.ImageName, nullString(look.PackageID),
			look.Shoot.DurationMinutes, joinSpots(look.Shoot.Spots), look.Shoot.SoloPrice, look.Shoot.BuddyPrice,
			look.Shoot.HotelVIPPrice, look.Shoot.Deliverables,
		)
		if err != nil {
			return Result{}, fmt.Errorf("写入造型 %s: %w", look.Name, err)
		}
		if inserted {
			result.Looks++
		}
		for i, item := range look.Items {
			inserted, err := insert(tx, `INSERT OR IGNORE INTO look_items (
				id, look_number, sort_order, category, name, note, price_yuan,
				is_temporarily_unavailable, image_name, placeholder_text
			) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
				item.ID, look.Number, i+1, item.Category, item.Name, item.Note, item.Price,
				boolInt(item.Unavailable), nullString(item.ImageName), item.Placeholder,
			)
			if err != nil {
				return Result{}, fmt.Errorf("写入造型项目 %s: %w", item.Name, err)
			}
			if inserted {
				result.LookItems++
			}
		}
	}
	for _, place := range file.Places {
		inserted, err := insert(tx, `INSERT OR IGNORE INTO partners (
			id, number, name, partner_type, city, address, contact_name, contact_phone,
			cooperation_status, cooperation_start_date, remark, business_scope,
			supports_hotel_delivery, supports_store_pickup, shoot_periods, shoot_fee,
			row_note, image_name, image_focus_y
		) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
			place.ID, place.Number, place.Name, place.PartnerType, place.City,
			nullString(place.Address), nullString(place.ContactName), nullString(place.ContactPhone),
			place.CooperationStatus, nullString(place.CooperationStartDate), nullString(place.Remark), nullString(place.BusinessScope),
			boolInt(place.SupportsHotelDelivery), nullBool(place.SupportsStorePickup), nullString(place.ShootPeriods), nullString(place.ShootFee),
			place.RowNote, place.ImageName, place.ImageFocusY,
		)
		if err != nil {
			return Result{}, fmt.Errorf("写入合作地点 %s: %w", place.Name, err)
		}
		if inserted {
			result.Partners++
		} else {
			// 地点已经在库里时，不再按示例文件补景点或可约套餐，避免覆盖后台改过的内容。
			continue
		}
		for i, spot := range place.Spots {
			inserted, err := insert(tx, `INSERT OR IGNORE INTO partner_spots (
				partner_id, sort_order, name
			) VALUES (?, ?, ?)`, place.ID, i+1, spot)
			if err != nil {
				return Result{}, fmt.Errorf("写入景点 %s: %w", spot, err)
			}
			if inserted {
				result.PartnerSpots++
			}
		}
		for i, packageID := range place.PackageIDs {
			if !packageIDs[packageID] {
				return Result{}, fmt.Errorf("合作地点 %s 的可约套餐 %s 不在套餐示例里", place.Name, packageID)
			}
			inserted, err := insert(tx, `INSERT OR IGNORE INTO partner_packages (
				partner_id, package_id, sort_order
			) VALUES (?, ?, ?)`, place.ID, packageID, i+1)
			if err != nil {
				return Result{}, fmt.Errorf("写入合作地点 %s 的可约套餐: %w", place.Name, err)
			}
			if inserted {
				result.PartnerPackages++
			}
		}
	}
	shopSeq := 0
	for _, shop := range file.Shops {
		owner, err := shopNameOwner(tx, shop.Name)
		if err != nil {
			return Result{}, err
		}
		if owner != "" && owner != shop.ID {
			return Result{}, fmt.Errorf("示例租赁店 %s 的名称已被其他店铺占用", shop.Name)
		}
		shopSeq++
		inserted, err := insert(tx, `INSERT OR IGNORE INTO rental_shops (
			id, name, created_at
		) VALUES (?, ?, ?)`, shop.ID, shop.Name, sampleTime(shopSeq))
		if err != nil {
			return Result{}, fmt.Errorf("写入租赁店 %s: %w", shop.Name, err)
		}
		if inserted {
			result.Shops++
		}
		for _, garment := range shop.Garments {
			shopSeq++
			inserted, err := insert(tx, `INSERT OR IGNORE INTO rental_garments (
				id, shop_id, name, dynasty, color, pattern, accessories,
				clothing_price_yuan, hair_price_yuan, makeup_price_yuan,
				photo_file, created_at
			) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
				garment.ID, shop.ID, garment.Name, garment.Dynasty, garment.Color, garment.Pattern, garment.Accessories,
				garment.ClothingPrice, garment.HairPrice, garment.MakeupPrice,
				sampleGarmentFile(garment), sampleTime(shopSeq),
			)
			if err != nil {
				return Result{}, fmt.Errorf("写入衣服 %s: %w", garment.Name, err)
			}
			if inserted {
				result.Garments++
			}
		}
	}

	if err := enrichShootFields(tx, file); err != nil {
		return Result{}, err
	}

	if err := tx.Commit(); err != nil {
		return Result{}, fmt.Errorf("保存示例数据: %w", err)
	}
	rolled = true
	return result, nil
}

// enrichShootFields 给已经在库里的造型和套餐补上 1.1a 拍摄字段。
// 只在推荐景点还是空的时候写入，避免覆盖后来改过的内容，也不改原来的名称、起步价等列。
func enrichShootFields(tx *sql.Tx, file File) error {
	for _, item := range file.Packages {
		if _, err := tx.Exec(`UPDATE packages SET
			styling_duration_minutes = ?, recommended_spots = ?, solo_price_yuan = ?,
			buddy_price_yuan = ?, hotel_vip_price_yuan = ?, included_deliverables = ?
			WHERE id = ? AND recommended_spots = ''`,
			item.Shoot.DurationMinutes, joinSpots(item.Shoot.Spots), item.Shoot.SoloPrice,
			item.Shoot.BuddyPrice, item.Shoot.HotelVIPPrice, item.Shoot.Deliverables, item.ID,
		); err != nil {
			return fmt.Errorf("补齐套餐 %s 的横店拍摄字段: %w", item.Name, err)
		}
	}
	for _, look := range file.Looks {
		if _, err := tx.Exec(`UPDATE looks SET
			styling_duration_minutes = ?, recommended_spots = ?, solo_price_yuan = ?,
			buddy_price_yuan = ?, hotel_vip_price_yuan = ?, included_deliverables = ?
			WHERE number = ? AND recommended_spots = ''`,
			look.Shoot.DurationMinutes, joinSpots(look.Shoot.Spots), look.Shoot.SoloPrice,
			look.Shoot.BuddyPrice, look.Shoot.HotelVIPPrice, look.Shoot.Deliverables, look.Number,
		); err != nil {
			return fmt.Errorf("补齐造型 %s 的横店拍摄字段: %w", look.Name, err)
		}
	}
	return nil
}

func joinSpots(spots []string) string {
	return strings.Join(spots, "、")
}

func validateShoot(kind, name string, shoot ShootProfile) error {
	if shoot.DurationMinutes <= 0 {
		return fmt.Errorf("%s %s 缺少妆造时长分钟", kind, name)
	}
	if len(shoot.Spots) == 0 {
		return fmt.Errorf("%s %s 缺少推荐景点", kind, name)
	}
	for _, spot := range shoot.Spots {
		if strings.TrimSpace(spot) == "" {
			return fmt.Errorf("%s %s 有空的推荐景点", kind, name)
		}
	}
	if shoot.SoloPrice <= 0 || shoot.BuddyPrice <= 0 {
		return fmt.Errorf("%s %s 的单人价格和双人同行价格须大于 0", kind, name)
	}
	if shoot.HotelVIPPrice < 0 {
		return fmt.Errorf("%s %s 的酒店上门妆造加价不能是负数", kind, name)
	}
	if strings.TrimSpace(shoot.Deliverables) == "" {
		return fmt.Errorf("%s %s 缺少成片交付", kind, name)
	}
	return nil
}

func (file File) validate() error {
	if strings.TrimSpace(file.Note) == "" {
		return fmt.Errorf("示例数据缺少说明")
	}
	seen := map[string]bool{}
	packageIDs := map[string]bool{}
	for _, item := range file.Packages {
		if err := requireID("套餐", item.ID, item.Name, seen); err != nil {
			return err
		}
		if err := requireText("套餐", item.Name, "序号", item.Number); err != nil {
			return err
		}
		if err := requireText("套餐", item.Name, "名称", item.Name); err != nil {
			return err
		}
		if err := requireText("套餐", item.Name, "简介", item.Summary); err != nil {
			return err
		}
		if err := requireText("套餐", item.Name, "主图", item.ImageName); err != nil {
			return err
		}
		if !packageCategories[item.Category] {
			return fmt.Errorf("套餐 %s 的分类 %q 不在已定名称里", item.Name, item.Category)
		}
		if err := requireText("套餐", item.Name, "系列名", item.SeriesLabel); err != nil {
			return err
		}
		if err := requireText("套餐", item.Name, "包含项目", item.IncludedItems); err != nil {
			return err
		}
		if err := requireText("套餐", item.Name, "列表包含项目", item.IncludedLine); err != nil {
			return err
		}
		if err := requireText("套餐", item.Name, "使用时长", item.Duration); err != nil {
			return err
		}
		if err := requireText("套餐", item.Name, "适合场景", item.Scene); err != nil {
			return err
		}
		if err := requireText("套餐", item.Name, "列表说明", item.DetailLine); err != nil {
			return err
		}
		if !listingStatuses[item.ListingStatus] {
			return fmt.Errorf("套餐 %s 的上架状态 %q 不在已定名称里", item.Name, item.ListingStatus)
		}
		if err := validateShoot("套餐", item.Name, item.Shoot); err != nil {
			return err
		}
		packageIDs[item.ID] = true
	}
	if len(file.Packages) == 0 {
		return fmt.Errorf("示例数据没有套餐")
	}
	for _, item := range file.AddOns {
		if err := requireID("可选加项", item.ID, item.Name, seen); err != nil {
			return err
		}
		if err := requireText("可选加项", item.ID, "名称", item.Name); err != nil {
			return err
		}
	}
	for _, look := range file.Looks {
		if err := requireID("造型", look.Number, look.Name, seen); err != nil {
			return err
		}
		if err := requireText("造型", look.Number, "名称", look.Name); err != nil {
			return err
		}
		if !lookCategories[look.Category] {
			return fmt.Errorf("造型 %s 的分类 %q 不在已定名称里", look.Name, look.Category)
		}
		if look.ItemCount != len(look.Items) {
			return fmt.Errorf("造型 %s 的包含项目数是 %d，项目列表是 %d 条", look.Name, look.ItemCount, len(look.Items))
		}
		if err := requireText("造型", look.Name, "模特图片", look.ImageName); err != nil {
			return err
		}
		if look.PackageID != nil {
			if strings.TrimSpace(*look.PackageID) == "" {
				return fmt.Errorf("造型 %s 的对应套餐是空文字，没有对应关系时请写 null", look.Name)
			}
			if !packageIDs[*look.PackageID] {
				return fmt.Errorf("造型 %s 的对应套餐 %s 不在套餐示例里", look.Name, *look.PackageID)
			}
		}
		if err := validateShoot("造型", look.Name, look.Shoot); err != nil {
			return err
		}
		for _, item := range look.Items {
			if err := requireID("造型项目", item.ID, item.Name, seen); err != nil {
				return err
			}
			if !itemCategories[item.Category] {
				return fmt.Errorf("造型项目 %s 的类别 %q 不在已定名称里", item.Name, item.Category)
			}
			if err := requireText("造型项目", item.Name, "名称", item.Name); err != nil {
				return err
			}
			if err := requireText("造型项目", item.Name, "说明", item.Note); err != nil {
				return err
			}
			if err := requireText("造型项目", item.Name, "占位文字", item.Placeholder); err != nil {
				return err
			}
		}
	}
	for _, place := range file.Places {
		if err := requireID("合作地点", place.ID, place.Name, seen); err != nil {
			return err
		}
		if err := requireText("合作地点", place.Name, "序号", place.Number); err != nil {
			return err
		}
		if err := requireText("合作地点", place.Name, "名称", place.Name); err != nil {
			return err
		}
		if !partnerTypes[place.PartnerType] {
			return fmt.Errorf("合作地点 %s 的合作类型 %q 不在已定名称里", place.Name, place.PartnerType)
		}
		if err := requireText("合作地点", place.Name, "城市", place.City); err != nil {
			return err
		}
		if !coopStatuses[place.CooperationStatus] {
			return fmt.Errorf("合作地点 %s 的合作状态 %q 不在已定名称里", place.Name, place.CooperationStatus)
		}
		if err := requireText("合作地点", place.Name, "列表说明", place.RowNote); err != nil {
			return err
		}
		if err := requireText("合作地点", place.Name, "图片名", place.ImageName); err != nil {
			return err
		}
		seenPackage := map[string]bool{}
		for _, packageID := range place.PackageIDs {
			if strings.TrimSpace(packageID) == "" {
				return fmt.Errorf("合作地点 %s 有空的可约套餐编号", place.Name)
			}
			if seenPackage[packageID] {
				return fmt.Errorf("合作地点 %s 的可约套餐 %s 重复", place.Name, packageID)
			}
			seenPackage[packageID] = true
			if !packageIDs[packageID] {
				return fmt.Errorf("合作地点 %s 的可约套餐 %s 不在套餐示例里", place.Name, packageID)
			}
		}
		for _, spot := range place.Spots {
			if strings.TrimSpace(spot) == "" {
				return fmt.Errorf("合作地点 %s 有空的景点名称", place.Name)
			}
		}
	}
	if err := file.validateShops(seen); err != nil {
		return err
	}
	return nil
}

func (file File) validateShops(seen map[string]bool) error {
	names := map[string]bool{}
	for _, shop := range file.Shops {
		if err := requireID("租赁店", shop.ID, shop.Name, seen); err != nil {
			return err
		}
		if err := requireText("租赁店", shop.ID, "名称", shop.Name); err != nil {
			return err
		}
		if names[shop.Name] {
			return fmt.Errorf("租赁店名称 %s 重复", shop.Name)
		}
		names[shop.Name] = true
		for _, garment := range shop.Garments {
			if err := requireID("衣服", garment.ID, garment.Name, seen); err != nil {
				return err
			}
			if err := requireText("衣服", garment.Name, "名称", garment.Name); err != nil {
				return err
			}
			if !lookCategories[garment.Dynasty] {
				return fmt.Errorf("衣服 %s 的朝代款式 %q 不在已定名称里", garment.Name, garment.Dynasty)
			}
			if err := requireText("衣服", garment.Name, "颜色", garment.Color); err != nil {
				return err
			}
			if err := requireText("衣服", garment.Name, "纹样", garment.Pattern); err != nil {
				return err
			}
			if err := requireText("衣服", garment.Name, "配饰", garment.Accessories); err != nil {
				return err
			}
			if garment.ClothingPrice < 0 || garment.HairPrice < 0 || garment.MakeupPrice < 0 {
				return fmt.Errorf("衣服 %s 的价格不能是负数", garment.Name)
			}
			if err := requireText("衣服", garment.Name, "照片", garment.Photo); err != nil {
				return err
			}
			if filepath.Base(garment.Photo) != garment.Photo || strings.Contains(garment.Photo, "..") {
				return fmt.Errorf("衣服 %s 的照片文件名不正确", garment.Name)
			}
		}
	}
	return nil
}

func shopNameOwner(tx *sql.Tx, name string) (string, error) {
	var id string
	err := tx.QueryRow(`SELECT id FROM rental_shops WHERE name = ?`, name).Scan(&id)
	if errors.Is(err, sql.ErrNoRows) {
		return "", nil
	}
	if err != nil {
		return "", fmt.Errorf("查找租赁店 %s: %w", name, err)
	}
	return id, nil
}

func sampleTime(seq int) string {
	return fmt.Sprintf("2000-01-01T00:00:00.%09dZ", seq)
}

func requireID(kind, id, name string, seen map[string]bool) error {
	if strings.TrimSpace(id) == "" {
		return fmt.Errorf("%s %s 缺少编号", kind, name)
	}
	if seen[id] {
		return fmt.Errorf("%s编号 %s 重复", kind, id)
	}
	seen[id] = true
	return nil
}

func requireText(kind, name, field, value string) error {
	if strings.TrimSpace(value) == "" {
		return fmt.Errorf("%s %s 缺少%s", kind, name, field)
	}
	return nil
}

func insert(tx *sql.Tx, query string, args ...any) (bool, error) {
	res, err := tx.Exec(query, args...)
	if err != nil {
		return false, err
	}
	n, err := res.RowsAffected()
	if err != nil {
		return false, err
	}
	return n > 0, nil
}

func boolInt(v bool) int {
	if v {
		return 1
	}
	return 0
}

func nullString(v *string) any {
	if v == nil {
		return nil
	}
	return *v
}

func nullBool(v *bool) any {
	if v == nil {
		return nil
	}
	return boolInt(*v)
}
