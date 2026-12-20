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
	for _, table := range []string{"booking_orders", "delivery_items"} {
		ok, err := TableExists(db, table)
		if err != nil || !ok {
			t.Fatalf("缺少表 %s: %v", table, err)
		}
	}

	again, err := Open(path)
	if err != nil {
		t.Fatal(err)
	}
	_ = again.Close()
}
