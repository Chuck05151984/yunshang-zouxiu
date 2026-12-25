// Package seed 把集中存放的示例数据写入 SQLite。
// 已经存在的主键不会覆盖，也不会再插一行。
package seed

import (
	"database/sql"
	"encoding/json"
	"fmt"
	"os"
	"strings"
)

// File 是 sample/sample.json 的形状。键用简体中文，方便以后整份替换。
type File struct {
	Note     string    `json:"说明"`
	AddOns   []AddOn   `json:"可选加项"`
	Packages []Package `json:"套餐"`
	Looks    []Look    `json:"造型"`
	Places   []Place   `json:"合作地点"`
}

type AddOn struct {
	ID    string `json:"编号"`
	Name  string `json:"名称"`
	Price int    `json:"价格"`
}

type Package struct {
	ID            string `json:"编号"`
	Number        string `json:"序号"`
	Name          string `json:"名称"`
	Summary       string `json:"简介"`
	ImageName     string `json:"主图"`
	Category      string `json:"分类"`
	SeriesLabel   string `json:"系列名"`
	IncludedItems string `json:"包含项目"`
	IncludedLine  string `json:"列表包含项目"`
	Duration      string `json:"使用时长"`
	Scene         string `json:"适合场景"`
	DetailLine    string `json:"列表说明"`
	Price         int    `json:"价格"`
	Deposit       int    `json:"押金"`
	FullyBooked   bool   `json:"是否已约满"`
	ListingStatus string `json:"上架或下架"`
	CeremonyZone  bool   `json:"是否用于仪式专区"`
}

type Look struct {
	Number        string     `json:"编号"`
	Name          string     `json:"名称"`
	Category      string     `json:"分类"`
	ItemCount     int        `json:"包含项目数"`
	StartingPrice int        `json:"起步价"`
	ImageName     string     `json:"模特图片"`
	PackageID     *string    `json:"对应的套餐"`
	Items         []LookItem `json:"项目"`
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
}

func (r Result) Total() int {
	return r.Packages + r.AddOns + r.Looks + r.LookItems + r.Partners + r.PartnerSpots + r.PartnerPackages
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
			price_yuan, deposit_yuan, is_fully_booked, listing_status, used_in_ceremony_zone
		) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
			item.ID, item.Number, item.Name, item.Summary, item.ImageName, item.Category, item.SeriesLabel,
			item.IncludedItems, item.IncludedLine, item.Duration, item.Scene, item.DetailLine,
			item.Price, item.Deposit, boolInt(item.FullyBooked), item.ListingStatus, boolInt(item.CeremonyZone),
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
			number, name, category, item_count, starting_price_yuan, image_name, package_id
		) VALUES (?, ?, ?, ?, ?, ?, ?)`,
			look.Number, look.Name, look.Category, look.ItemCount, look.StartingPrice, look.ImageName, nullString(look.PackageID),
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

	if err := tx.Commit(); err != nil {
		return Result{}, fmt.Errorf("保存示例数据: %w", err)
	}
	rolled = true
	return result, nil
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
	return nil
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
