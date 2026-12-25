package store

import (
	"database/sql"
	"path/filepath"
	"testing"

	_ "modernc.org/sqlite"
)

func TestMigrateExistingDatabaseKeepsRows(t *testing.T) {
	path := filepath.Join(t.TempDir(), "yunshang.sqlite")
	old, err := sql.Open("sqlite", "file:"+path+"?_pragma=foreign_keys(1)")
	if err != nil {
		t.Fatal(err)
	}
	for _, stmt := range schema {
		if _, err := old.Exec(stmt); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := old.Exec(`INSERT INTO packages (
		id, number, name, summary, image_name, category, series_label,
		included_items, included_line, duration, scene, detail_line,
		price_yuan, deposit_yuan, is_fully_booked, listing_status, used_in_ceremony_zone
	) VALUES ('package-basic', '01', '基础体验', '简介', 'look-02', '日常', '日常',
		'服装＋基础妆造', '服装、基础妆造', '3 小时', '日常、逛街', '3 小时，适合逛街',
		298, 200, 0, '上架', 0)`); err != nil {
		t.Fatal(err)
	}
	if _, err := old.Exec(`INSERT INTO looks (
		number, name, category, item_count, starting_price_yuan, image_name, package_id
	) VALUES ('01', '齐胸春罗', '唐制', 5, 720, 'look-01', NULL)`); err != nil {
		t.Fatal(err)
	}
	if _, err := old.Exec(`INSERT INTO rental_shops (id, name, created_at) VALUES ('shop-demo', '示例租赁店', '2000-01-01T00:00:00Z')`); err != nil {
		t.Fatal(err)
	}
	if _, err := old.Exec(`INSERT INTO partners (
		id, number, name, partner_type, city, cooperation_status, supports_hotel_delivery,
		row_note, image_name, image_focus_y
	) VALUES ('place-keep', '01', '示例景区', '景区', '杭州', '合作中', 0, '可选取景点', 'p-travel', 0.35)`); err != nil {
		t.Fatal(err)
	}
	if _, err := old.Exec(`INSERT INTO rental_garments (
		id, shop_id, name, dynasty, color, pattern, accessories,
		clothing_price_yuan, hair_price_yuan, makeup_price_yuan, photo_file, created_at
	) VALUES ('garment-qixiong', 'shop-demo', '齐胸春罗', '唐制', '藕粉', '缠枝', '步摇', 400, 120, 140, 'garment-qixiong.png', '2000-01-01T00:00:00Z')`); err != nil {
		t.Fatal(err)
	}
	if err := old.Close(); err != nil {
		t.Fatal(err)
	}

	db, err := Open(path)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })

	var lookName string
	var starting int
	if err := db.QueryRow(`SELECT name, starting_price_yuan FROM looks WHERE number = '01'`).Scan(&lookName, &starting); err != nil {
		t.Fatal(err)
	}
	if lookName != "齐胸春罗" || starting != 720 {
		t.Fatalf("原有造型被改动: %s %d", lookName, starting)
	}
	var pkgName string
	var price int
	if err := db.QueryRow(`SELECT name, price_yuan FROM packages WHERE id = 'package-basic'`).Scan(&pkgName, &price); err != nil {
		t.Fatal(err)
	}
	if pkgName != "基础体验" || price != 298 {
		t.Fatalf("原有套餐被改动: %s %d", pkgName, price)
	}
	var shopName, garmentName string
	if err := db.QueryRow(`SELECT name FROM rental_shops WHERE id = 'shop-demo'`).Scan(&shopName); err != nil {
		t.Fatal(err)
	}
	if err := db.QueryRow(`SELECT name FROM rental_garments WHERE id = 'garment-qixiong'`).Scan(&garmentName); err != nil {
		t.Fatal(err)
	}
	if shopName != "示例租赁店" || garmentName != "齐胸春罗" {
		t.Fatalf("原有店铺或衣服被改动: %s %s", shopName, garmentName)
	}
	var partnerName, partnerStatus, photoFile string
	if err := db.QueryRow(`SELECT name, cooperation_status, photo_file FROM partners WHERE id = 'place-keep'`).Scan(&partnerName, &partnerStatus, &photoFile); err != nil {
		t.Fatal(err)
	}
	if partnerName != "示例景区" || partnerStatus != "合作中" || photoFile != "" {
		t.Fatalf("原有合作地点被改动: %s %s %q", partnerName, partnerStatus, photoFile)
	}
	for _, col := range []string{"styling_duration_minutes", "recommended_spots", "solo_price_yuan", "buddy_price_yuan"} {
		ok, err := HasColumn(db, "looks", col)
		if err != nil || !ok {
			t.Fatalf("造型表缺少列 %s: %v", col, err)
		}
		ok, err = HasColumn(db, "packages", col)
		if err != nil || !ok {
			t.Fatalf("套餐表缺少列 %s: %v", col, err)
		}
	}
	for _, table := range []string{"booking_orders", "delivery_items", "buddy_groups", "buddy_group_members", "sms_verification_codes", "user_sessions", "guest_profiles", "guest_accounts"} {
		ok, err := TableExists(db, table)
		if err != nil || !ok {
			t.Fatalf("缺少表 %s: %v", table, err)
		}
	}
	ok, err := HasColumn(db, "booking_orders", "buddy_group_id")
	if err != nil || !ok {
		t.Fatalf("预约表缺少列 buddy_group_id: %v", err)
	}
	ok, err = HasColumn(db, "booking_orders", "guest_account_id")
	if err != nil || !ok {
		t.Fatalf("预约表缺少列 guest_account_id: %v", err)
	}
	ok, err = HasColumn(db, "user_sessions", "account_id")
	if err != nil || !ok {
		t.Fatalf("登录会话表缺少列 account_id: %v", err)
	}
	ok, err = HasColumn(db, "partners", "photo_file")
	if err != nil || !ok {
		t.Fatalf("合作地点表缺少列 photo_file: %v", err)
	}

	again, err := Open(path)
	if err != nil {
		t.Fatal(err)
	}
	_ = again.Close()
}

func TestMigrateKeepsBookingOrdersAndDelivery(t *testing.T) {
	path := filepath.Join(t.TempDir(), "yunshang.sqlite")
	old, err := sql.Open("sqlite", "file:"+path+"?_pragma=foreign_keys(1)")
	if err != nil {
		t.Fatal(err)
	}
	for _, stmt := range schema {
		if _, err := old.Exec(stmt); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := old.Exec(`INSERT INTO looks (
		number, name, category, item_count, starting_price_yuan, image_name, package_id
	) VALUES ('01', '齐胸春罗', '唐制', 5, 720, 'look-01', NULL)`); err != nil {
		t.Fatal(err)
	}
	if _, err := old.Exec(`CREATE TABLE booking_orders (
		id TEXT PRIMARY KEY,
		order_no TEXT NOT NULL UNIQUE,
		guest_phone TEXT NOT NULL,
		guest_name TEXT NOT NULL,
		look_number TEXT,
		package_id TEXT,
		look_snapshot TEXT NOT NULL,
		package_snapshot TEXT NOT NULL DEFAULT '',
		booking_mode TEXT NOT NULL DEFAULT 'solo',
		shoot_date TEXT NOT NULL,
		session TEXT NOT NULL,
		scenic_spot TEXT NOT NULL,
		service_mode TEXT NOT NULL DEFAULT 'studio_hub',
		hotel_name TEXT NOT NULL DEFAULT '',
		hotel_room_note TEXT NOT NULL DEFAULT '',
		height_cm INTEGER NOT NULL,
		weight_kg INTEGER NOT NULL,
		clothing_size TEXT NOT NULL,
		base_price_yuan INTEGER NOT NULL,
		addons_json TEXT NOT NULL DEFAULT '[]',
		addons_total_yuan INTEGER NOT NULL DEFAULT 0,
		total_price_yuan INTEGER NOT NULL,
		deliverables_summary TEXT NOT NULL,
		status TEXT NOT NULL DEFAULT 'pending',
		studio_hub_name TEXT NOT NULL DEFAULT '',
		studio_hub_address TEXT NOT NULL DEFAULT '',
		partner_shop_note TEXT NOT NULL DEFAULT '',
		stylist_note TEXT NOT NULL DEFAULT '',
		shuttle_note TEXT NOT NULL DEFAULT '',
		meet_time TEXT NOT NULL DEFAULT '',
		depart_time TEXT NOT NULL DEFAULT '',
		shoot_time TEXT NOT NULL DEFAULT '',
		return_time TEXT NOT NULL DEFAULT '',
		created_at TEXT NOT NULL,
		updated_at TEXT NOT NULL
	)`); err != nil {
		t.Fatal(err)
	}
	if _, err := old.Exec(`CREATE TABLE delivery_items (
		id TEXT PRIMARY KEY,
		order_id TEXT NOT NULL REFERENCES booking_orders(id),
		category TEXT NOT NULL,
		title TEXT NOT NULL DEFAULT '',
		caption TEXT NOT NULL DEFAULT '',
		file_name TEXT NOT NULL DEFAULT '',
		external_url TEXT NOT NULL DEFAULT '',
		sort_order INTEGER NOT NULL DEFAULT 0,
		created_at TEXT NOT NULL
	)`); err != nil {
		t.Fatal(err)
	}
	if _, err := old.Exec(`INSERT INTO booking_orders (
		id, order_no, guest_phone, guest_name, look_number, look_snapshot, package_snapshot,
		booking_mode, shoot_date, session, scenic_spot, service_mode, height_cm, weight_kg, clothing_size,
		base_price_yuan, total_price_yuan, deliverables_summary, status, created_at, updated_at
	) VALUES (
		'order-keep', 'YSKEEP001', '13800138000', '阿宁', '01', '{}', '{}',
		'solo', '2026-12-25', 'morning_0630', '秦王宫', 'studio_hub', 165, 52, 'M',
		1280, 1280, '原片底片、精修图、走秀短视频', 'pending', '2000-01-01T00:00:00Z', '2000-01-01T00:00:00Z'
	)`); err != nil {
		t.Fatal(err)
	}
	if _, err := old.Exec(`INSERT INTO delivery_items (
		id, order_id, category, title, caption, file_name, created_at
	) VALUES ('delivery-keep', 'order-keep', 'original', '秦王宫原片', '', 'keep.png', '2000-01-01T00:00:00Z')`); err != nil {
		t.Fatal(err)
	}
	if err := old.Close(); err != nil {
		t.Fatal(err)
	}

	db, err := Open(path)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })

	var name, phone, status string
	var total int
	if err := db.QueryRow(`SELECT guest_name, guest_phone, status, total_price_yuan FROM booking_orders WHERE id = 'order-keep'`).
		Scan(&name, &phone, &status, &total); err != nil {
		t.Fatal(err)
	}
	if name != "阿宁" || phone != "13800138000" || status != "pending" || total != 1280 {
		t.Fatalf("原有预约单被改动: %s %s %s %d", name, phone, status, total)
	}
	var title string
	if err := db.QueryRow(`SELECT title FROM delivery_items WHERE id = 'delivery-keep'`).Scan(&title); err != nil {
		t.Fatal(err)
	}
	if title != "秦王宫原片" {
		t.Fatalf("原有成片被改动: %s", title)
	}
	ok, err := HasColumn(db, "booking_orders", "buddy_group_id")
	if err != nil || !ok {
		t.Fatalf("旧预约表未补列 buddy_group_id: %v", err)
	}
	var groupID string
	if err := db.QueryRow(`SELECT buddy_group_id FROM booking_orders WHERE id = 'order-keep'`).Scan(&groupID); err != nil {
		t.Fatal(err)
	}
	if groupID != "" {
		t.Fatalf("旧预约单被写入拼团编号: %q", groupID)
	}
}
