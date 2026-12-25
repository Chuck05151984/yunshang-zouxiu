package seed

import (
	"database/sql"
	"path/filepath"
	"runtime"
	"testing"

	"github.com/Chuck05151984/yunshang-zouxiu/server/internal/store"
)

func TestSampleMatchesClientAndDoesNotDuplicate(t *testing.T) {
	db := openTemp(t)
	file := loadSample(t)

	first, err := Apply(db, file)
	if err != nil {
		t.Fatal(err)
	}
	if first.Packages != 4 || first.AddOns != 3 || first.Looks != 6 || first.LookItems != 29 || first.Partners != 9 || first.PartnerSpots != 6 || first.PartnerPackages != 18 {
		t.Fatalf("第一次写入条数不对: %+v", first)
	}

	assertClientSample(t, db)

	if _, err := db.Exec(`UPDATE packages SET price_yuan = 1 WHERE id = 'package-basic'`); err != nil {
		t.Fatal(err)
	}
	if _, err := db.Exec(`DELETE FROM partner_spots WHERE partner_id = 'place-hangzhou-scenic' AND sort_order = 2`); err != nil {
		t.Fatal(err)
	}

	second, err := Apply(db, file)
	if err != nil {
		t.Fatal(err)
	}
	if second.Packages != 0 || second.AddOns != 0 || second.Looks != 0 || second.LookItems != 0 || second.Partners != 0 || second.PartnerPackages != 0 {
		t.Fatalf("重复写入了已有数据: %+v", second)
	}
	if second.PartnerSpots != 1 {
		t.Fatalf("缺掉的景点应补回 1 条，实际 %+v", second)
	}

	var price int
	if err := db.QueryRow(`SELECT price_yuan FROM packages WHERE id = 'package-basic'`).Scan(&price); err != nil {
		t.Fatal(err)
	}
	if price != 1 {
		t.Fatalf("已有套餐价格被示例数据覆盖成 %d", price)
	}

	var spots int
	if err := db.QueryRow(`SELECT COUNT(*) FROM partner_spots`).Scan(&spots); err != nil {
		t.Fatal(err)
	}
	if spots != 6 {
		t.Fatalf("景点条数 %d，想要 6", spots)
	}

	var fk int
	if err := db.QueryRow(`PRAGMA foreign_keys`).Scan(&fk); err != nil {
		t.Fatal(err)
	}
	if fk != 1 {
		t.Fatal("外键没有打开")
	}
	if _, err := db.Exec(`INSERT INTO look_items (
		id, look_number, sort_order, category, name, note, price_yuan, is_temporarily_unavailable, placeholder_text
	) VALUES ('missing', '99', 1, '服装', '不存在的造型', '说明', 1, 0, '服装')`); err == nil {
		t.Fatal("不存在的造型也应该拒绝写入项目")
	}
}

func assertClientSample(t *testing.T, db *sql.DB) {
	t.Helper()
	assertNames(t, db, `SELECT name FROM packages ORDER BY number`, []string{"基础体验", "雅集体验", "全套旅拍", "仪式礼服"})
	assertNames(t, db, `SELECT name FROM package_add_ons ORDER BY sort_order`, []string{"加跟拍 1 小时", "加配饰", "加换一套造型"})
	assertNames(t, db, `SELECT name FROM looks ORDER BY number`, []string{"齐胸春罗", "翠色临风", "宋韵清浅", "马面秋声", "窄袖晚风", "凤冠仪成"})
	assertNames(t, db, `SELECT name FROM partners ORDER BY id`, []string{
		"示例酒店", "示例旅拍点", "示例景区",
		"横店示例酒店", "横店示例旅拍点", "横店示例景区",
		"乌镇示例酒店", "乌镇示例旅拍点", "乌镇示例景区",
	})

	var category, series string
	var price, deposit, ceremony int
	if err := db.QueryRow(`SELECT category, series_label, price_yuan, deposit_yuan, used_in_ceremony_zone FROM packages WHERE id = 'package-gathering'`).Scan(&category, &series, &price, &deposit, &ceremony); err != nil {
		t.Fatal(err)
	}
	if category != "日常" || series != "雅集" || price != 498 || deposit != 200 || ceremony != 0 {
		t.Fatalf("雅集体验字段不对: %s %s %d %d %d", category, series, price, deposit, ceremony)
	}
	if err := db.QueryRow(`SELECT price_yuan, deposit_yuan, used_in_ceremony_zone FROM packages WHERE id = 'package-ceremony'`).Scan(&price, &deposit, &ceremony); err != nil {
		t.Fatal(err)
	}
	if price != 1680 || deposit != 500 || ceremony != 1 {
		t.Fatalf("仪式礼服字段不对: %d %d %d", price, deposit, ceremony)
	}

	var itemCount, starting int
	var packageID sql.NullString
	if err := db.QueryRow(`SELECT item_count, starting_price_yuan, package_id FROM looks WHERE number = '02'`).Scan(&itemCount, &starting, &packageID); err != nil {
		t.Fatal(err)
	}
	if itemCount != 6 || starting != 680 || packageID.Valid {
		t.Fatalf("翠色临风字段不对: %d %d %v", itemCount, starting, packageID)
	}

	var unavailable int
	if err := db.QueryRow(`SELECT is_temporarily_unavailable FROM look_items WHERE id = '05-3'`).Scan(&unavailable); err != nil {
		t.Fatal(err)
	}
	if unavailable != 1 {
		t.Fatal("檀木团扇应是暂不可约")
	}

	var address sql.NullString
	var hotel int
	if err := db.QueryRow(`SELECT address, supports_hotel_delivery FROM partners WHERE id = 'place-hangzhou-hotel'`).Scan(&address, &hotel); err != nil {
		t.Fatal(err)
	}
	if address.Valid || hotel != 1 {
		t.Fatalf("示例酒店字段不对: address=%v hotel=%d", address, hotel)
	}

	assertNames(t, db, `SELECT name FROM partner_spots WHERE partner_id = 'place-wuzhen-scenic' ORDER BY sort_order`, []string{"示例景点三", "示例景点四"})
	assertNames(t, db, `SELECT package_id FROM partner_packages WHERE partner_id = 'place-hangzhou-scenic' ORDER BY sort_order`, []string{"package-gathering", "package-travel"})
}

func assertNames(t *testing.T, db *sql.DB, query string, want []string) {
	t.Helper()
	rows, err := db.Query(query)
	if err != nil {
		t.Fatal(err)
	}
	defer rows.Close()
	var got []string
	for rows.Next() {
		var name string
		if err := rows.Scan(&name); err != nil {
			t.Fatal(err)
		}
		got = append(got, name)
	}
	if err := rows.Err(); err != nil {
		t.Fatal(err)
	}
	if len(got) != len(want) {
		t.Fatalf("条数 %d，想要 %d\n得到 %v\n想要 %v", len(got), len(want), got, want)
	}
	for i := range want {
		if got[i] != want[i] {
			t.Fatalf("第 %d 条是 %s，想要 %s", i+1, got[i], want[i])
		}
	}
}

func openTemp(t *testing.T) *sql.DB {
	t.Helper()
	db, err := store.Open(filepath.Join(t.TempDir(), "yunshang.sqlite"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	return db
}

func loadSample(t *testing.T) File {
	t.Helper()
	_, file, _, ok := runtime.Caller(0)
	if !ok {
		t.Fatal("找不到测试文件路径")
	}
	sample := filepath.Join(filepath.Dir(file), "..", "..", "sample", "sample.json")
	loaded, err := Load(sample)
	if err != nil {
		t.Fatal(err)
	}
	return loaded
}
