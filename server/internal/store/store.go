// Package store 打开 SQLite，并在文件里建好这一步要用的表。
package store

import (
	"database/sql"
	"fmt"
	"os"
	"path/filepath"

	_ "modernc.org/sqlite"
)

// 这一步只建套餐、造型、合作地点／合作方，以及它们自己的明细。
// 预约、订单、会员、剧集、客人都不建表。
var schema = []string{
	`CREATE TABLE IF NOT EXISTS packages (
		id TEXT PRIMARY KEY,
		number TEXT NOT NULL,
		name TEXT NOT NULL,
		summary TEXT NOT NULL,
		image_name TEXT NOT NULL,
		category TEXT NOT NULL,
		series_label TEXT NOT NULL,
		included_items TEXT NOT NULL,
		included_line TEXT NOT NULL,
		duration TEXT NOT NULL,
		scene TEXT NOT NULL,
		detail_line TEXT NOT NULL,
		price_yuan INTEGER NOT NULL,
		deposit_yuan INTEGER NOT NULL,
		is_fully_booked INTEGER NOT NULL,
		listing_status TEXT NOT NULL,
		used_in_ceremony_zone INTEGER NOT NULL
	)`,
	`CREATE TABLE IF NOT EXISTS package_add_ons (
		id TEXT PRIMARY KEY,
		name TEXT NOT NULL,
		price_yuan INTEGER NOT NULL,
		sort_order INTEGER NOT NULL
	)`,
	`CREATE TABLE IF NOT EXISTS looks (
		number TEXT PRIMARY KEY,
		name TEXT NOT NULL,
		category TEXT NOT NULL,
		item_count INTEGER NOT NULL,
		starting_price_yuan INTEGER NOT NULL,
		image_name TEXT NOT NULL,
		package_id TEXT REFERENCES packages(id)
	)`,
	`CREATE TABLE IF NOT EXISTS look_items (
		id TEXT PRIMARY KEY,
		look_number TEXT NOT NULL REFERENCES looks(number),
		sort_order INTEGER NOT NULL,
		category TEXT NOT NULL,
		name TEXT NOT NULL,
		note TEXT NOT NULL,
		price_yuan INTEGER NOT NULL,
		is_temporarily_unavailable INTEGER NOT NULL,
		image_name TEXT,
		placeholder_text TEXT NOT NULL
	)`,
	`CREATE TABLE IF NOT EXISTS partners (
		id TEXT PRIMARY KEY,
		number TEXT NOT NULL,
		name TEXT NOT NULL,
		partner_type TEXT NOT NULL,
		city TEXT NOT NULL,
		address TEXT,
		contact_name TEXT,
		contact_phone TEXT,
		cooperation_status TEXT NOT NULL,
		cooperation_start_date TEXT,
		remark TEXT,
		business_scope TEXT,
		supports_hotel_delivery INTEGER NOT NULL,
		supports_store_pickup INTEGER,
		shoot_periods TEXT,
		shoot_fee TEXT,
		row_note TEXT NOT NULL,
		image_name TEXT NOT NULL,
		image_focus_y REAL NOT NULL
	)`,
	`CREATE TABLE IF NOT EXISTS partner_spots (
		partner_id TEXT NOT NULL REFERENCES partners(id),
		sort_order INTEGER NOT NULL,
		name TEXT NOT NULL,
		PRIMARY KEY (partner_id, sort_order)
	)`,
	`CREATE TABLE IF NOT EXISTS partner_packages (
		partner_id TEXT NOT NULL REFERENCES partners(id),
		package_id TEXT NOT NULL REFERENCES packages(id),
		sort_order INTEGER NOT NULL,
		PRIMARY KEY (partner_id, package_id)
	)`,
}

// Open 打开或新建 SQLite 文件，并建好表。
// 连接池收成 1 条，是临时处理：外键开关按连接生效，先保证这一条连接开着外键。
func Open(path string) (*sql.DB, error) {
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return nil, fmt.Errorf("建立数据库目录: %w", err)
	}
	dsn := "file:" + path + "?_pragma=foreign_keys(1)&_pragma=busy_timeout(5000)"
	db, err := sql.Open("sqlite", dsn)
	if err != nil {
		return nil, fmt.Errorf("打开数据库: %w", err)
	}
	db.SetMaxOpenConns(1)
	if err := db.Ping(); err != nil {
		_ = db.Close()
		return nil, fmt.Errorf("连接数据库: %w", err)
	}
	for _, stmt := range schema {
		if _, err := db.Exec(stmt); err != nil {
			_ = db.Close()
			return nil, fmt.Errorf("建表: %w", err)
		}
	}
	return db, nil
}
