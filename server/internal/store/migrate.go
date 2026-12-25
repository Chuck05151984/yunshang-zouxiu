package store

import (
	"database/sql"
	"fmt"
	"strings"
)

// migrate 给已有库补上 1.1a / 1.1b 需要的列和新表。
// 只 ADD COLUMN 或 CREATE TABLE IF NOT EXISTS，不删表、不改已有行里原来的列。
// 合作地点只补 photo_file，不改已有地点、景点或可约套餐。
func migrate(db *sql.DB) error {
	lookCols := []columnDef{
		{name: "styling_duration_minutes", decl: "INTEGER NOT NULL DEFAULT 60"},
		{name: "recommended_spots", decl: "TEXT NOT NULL DEFAULT ''"},
		{name: "solo_price_yuan", decl: "INTEGER NOT NULL DEFAULT 0"},
		{name: "buddy_price_yuan", decl: "INTEGER NOT NULL DEFAULT 0"},
		{name: "hotel_vip_price_yuan", decl: "INTEGER NOT NULL DEFAULT 0"},
		{name: "included_deliverables", decl: "TEXT NOT NULL DEFAULT ''"},
	}
	if err := addMissingColumns(db, "looks", lookCols); err != nil {
		return err
	}
	packageCols := []columnDef{
		{name: "styling_duration_minutes", decl: "INTEGER NOT NULL DEFAULT 60"},
		{name: "recommended_spots", decl: "TEXT NOT NULL DEFAULT ''"},
		{name: "solo_price_yuan", decl: "INTEGER NOT NULL DEFAULT 0"},
		{name: "buddy_price_yuan", decl: "INTEGER NOT NULL DEFAULT 0"},
		{name: "hotel_vip_price_yuan", decl: "INTEGER NOT NULL DEFAULT 0"},
		{name: "included_deliverables", decl: "TEXT NOT NULL DEFAULT ''"},
	}
	if err := addMissingColumns(db, "packages", packageCols); err != nil {
		return err
	}
	for _, stmt := range bookingSchema {
		if _, err := db.Exec(stmt); err != nil {
			return fmt.Errorf("建预约表: %w", err)
		}
	}
	if err := addMissingColumns(db, "booking_orders", []columnDef{
		{name: "buddy_group_id", decl: "TEXT NOT NULL DEFAULT ''"},
	}); err != nil {
		return err
	}
	for _, stmt := range buddySchema {
		if _, err := db.Exec(stmt); err != nil {
			return fmt.Errorf("建拼图表: %w", err)
		}
	}
	for _, stmt := range smsSchema {
		if _, err := db.Exec(stmt); err != nil {
			return fmt.Errorf("建短信登录表: %w", err)
		}
	}
	for _, stmt := range guestProfileSchema {
		if _, err := db.Exec(stmt); err != nil {
			return fmt.Errorf("建个人资料表: %w", err)
		}
	}
	for _, stmt := range guestAccountSchema {
		if _, err := db.Exec(stmt); err != nil {
			return fmt.Errorf("建客人账号表: %w", err)
		}
	}
	if err := addMissingColumns(db, "user_sessions", []columnDef{
		{name: "account_id", decl: "TEXT NOT NULL DEFAULT ''"},
	}); err != nil {
		return err
	}
	if err := addMissingColumns(db, "booking_orders", []columnDef{
		{name: "guest_account_id", decl: "TEXT NOT NULL DEFAULT ''"},
	}); err != nil {
		return err
	}
	if err := addMissingColumns(db, "buddy_groups", []columnDef{
		{name: "initiator_account_id", decl: "TEXT NOT NULL DEFAULT ''"},
	}); err != nil {
		return err
	}
	if err := addMissingColumns(db, "buddy_group_members", []columnDef{
		{name: "guest_account_id", decl: "TEXT NOT NULL DEFAULT ''"},
	}); err != nil {
		return err
	}
	if err := addMissingColumns(db, "partners", []columnDef{
		{name: "photo_file", decl: "TEXT NOT NULL DEFAULT ''"},
	}); err != nil {
		return err
	}
	if err := backfillGuestAccounts(db); err != nil {
		return err
	}
	for _, stmt := range []string{
		`CREATE INDEX IF NOT EXISTS booking_orders_account ON booking_orders (guest_account_id, created_at)`,
		`CREATE INDEX IF NOT EXISTS buddy_group_members_account ON buddy_group_members (guest_account_id, group_id)`,
		`CREATE INDEX IF NOT EXISTS user_sessions_account ON user_sessions (account_id, expires_at)`,
	} {
		if _, err := db.Exec(stmt); err != nil {
			return fmt.Errorf("建账号索引: %w", err)
		}
	}
	return nil
}

type columnDef struct {
	name string
	decl string
}

func addMissingColumns(db *sql.DB, table string, cols []columnDef) error {
	have, err := tableColumns(db, table)
	if err != nil {
		return err
	}
	if len(have) == 0 {
		return fmt.Errorf("找不到表 %s", table)
	}
	for _, col := range cols {
		if have[col.name] {
			continue
		}
		stmt := fmt.Sprintf("ALTER TABLE %s ADD COLUMN %s %s", table, col.name, col.decl)
		if _, err := db.Exec(stmt); err != nil {
			return fmt.Errorf("给 %s 加列 %s: %w", table, col.name, err)
		}
	}
	return nil
}

func tableColumns(db *sql.DB, table string) (map[string]bool, error) {
	rows, err := db.Query(`PRAGMA table_info(` + table + `)`)
	if err != nil {
		return nil, fmt.Errorf("读取 %s 结构: %w", table, err)
	}
	defer rows.Close()
	have := map[string]bool{}
	for rows.Next() {
		var cid int
		var name, ctype string
		var notnull, pk int
		var dflt sql.NullString
		if err := rows.Scan(&cid, &name, &ctype, &notnull, &dflt, &pk); err != nil {
			return nil, err
		}
		have[name] = true
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	return have, nil
}

// bookingSchema 是 1.1a 预约与成片交付用的新表。
var bookingSchema = []string{
	`CREATE TABLE IF NOT EXISTS booking_orders (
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
		buddy_group_id TEXT NOT NULL DEFAULT '',
		guest_account_id TEXT NOT NULL DEFAULT '',
		created_at TEXT NOT NULL,
		updated_at TEXT NOT NULL
	)`,
	`CREATE INDEX IF NOT EXISTS booking_orders_phone ON booking_orders (guest_phone, created_at)`,
	`CREATE INDEX IF NOT EXISTS booking_orders_status ON booking_orders (status, shoot_date)`,
	`CREATE TABLE IF NOT EXISTS delivery_items (
		id TEXT PRIMARY KEY,
		order_id TEXT NOT NULL REFERENCES booking_orders(id),
		category TEXT NOT NULL,
		title TEXT NOT NULL DEFAULT '',
		caption TEXT NOT NULL DEFAULT '',
		file_name TEXT NOT NULL DEFAULT '',
		external_url TEXT NOT NULL DEFAULT '',
		sort_order INTEGER NOT NULL DEFAULT 0,
		created_at TEXT NOT NULL
	)`,
	`CREATE INDEX IF NOT EXISTS delivery_items_order ON delivery_items (order_id, sort_order, created_at)`,
}

// buddySchema 是 1.1b 约拍搭子广场用的新表。
var buddySchema = []string{
	`CREATE TABLE IF NOT EXISTS buddy_groups (
		id TEXT PRIMARY KEY,
		group_no TEXT NOT NULL UNIQUE,
		initiator_name TEXT NOT NULL,
		initiator_display_name TEXT NOT NULL,
		initiator_phone TEXT NOT NULL,
		look_number TEXT NOT NULL,
		look_name TEXT NOT NULL,
		scenic_spot TEXT NOT NULL,
		shoot_date TEXT NOT NULL,
		session TEXT NOT NULL,
		target_size INTEGER NOT NULL DEFAULT 2,
		current_size INTEGER NOT NULL DEFAULT 1,
		buddy_price_yuan INTEGER NOT NULL,
		solo_price_yuan INTEGER NOT NULL DEFAULT 0,
		savings_yuan INTEGER NOT NULL DEFAULT 0,
		requirements TEXT NOT NULL DEFAULT '',
		status TEXT NOT NULL DEFAULT '招募中',
		studio_hub_name TEXT NOT NULL DEFAULT '',
		studio_hub_address TEXT NOT NULL DEFAULT '',
		meet_time TEXT NOT NULL DEFAULT '',
		photographer TEXT NOT NULL DEFAULT '',
		shuttle_note TEXT NOT NULL DEFAULT '',
		initiator_account_id TEXT NOT NULL DEFAULT '',
		created_at TEXT NOT NULL,
		updated_at TEXT NOT NULL
	)`,
	`CREATE INDEX IF NOT EXISTS buddy_groups_plaza ON buddy_groups (status, shoot_date, scenic_spot, session)`,
	`CREATE TABLE IF NOT EXISTS buddy_group_members (
		id TEXT PRIMARY KEY,
		group_id TEXT NOT NULL REFERENCES buddy_groups(id),
		order_id TEXT NOT NULL REFERENCES booking_orders(id),
		role TEXT NOT NULL,
		guest_name TEXT NOT NULL,
		display_name TEXT NOT NULL,
		guest_phone TEXT NOT NULL,
		status TEXT NOT NULL DEFAULT '已加入',
		joined_at TEXT NOT NULL,
		guest_account_id TEXT NOT NULL DEFAULT ''
	)`,
	`CREATE INDEX IF NOT EXISTS buddy_group_members_group ON buddy_group_members (group_id, status, joined_at)`,
	`CREATE INDEX IF NOT EXISTS buddy_group_members_phone ON buddy_group_members (guest_phone, group_id)`,
}

// smsSchema 是 1.1b 短信验证码登录用的新表。验证码只存哈希，不存明文。
var smsSchema = []string{
	`CREATE TABLE IF NOT EXISTS sms_verification_codes (
		id TEXT PRIMARY KEY,
		phone TEXT NOT NULL,
		code_hash TEXT NOT NULL,
		expires_at TEXT NOT NULL,
		used INTEGER NOT NULL DEFAULT 0,
		sent_at TEXT NOT NULL,
		attempt_count INTEGER NOT NULL DEFAULT 0
	)`,
	`CREATE INDEX IF NOT EXISTS sms_verification_codes_phone ON sms_verification_codes (phone, sent_at)`,
	`CREATE TABLE IF NOT EXISTS user_sessions (
		token TEXT PRIMARY KEY,
		phone TEXT NOT NULL,
		created_at TEXT NOT NULL,
		expires_at TEXT NOT NULL,
		account_id TEXT NOT NULL DEFAULT ''
	)`,
	`CREATE INDEX IF NOT EXISTS user_sessions_phone ON user_sessions (phone, expires_at)`,
}

// guestProfileSchema 保存短信登录后的客人昵称。已有行不会被启动覆盖。
var guestProfileSchema = []string{
	`CREATE TABLE IF NOT EXISTS guest_profiles (
		phone TEXT PRIMARY KEY,
		nickname TEXT NOT NULL DEFAULT '',
		created_at TEXT NOT NULL,
		updated_at TEXT NOT NULL
	)`,
}

// guestAccountSchema 用不依赖手机号的账号编号识别客人。
// 已有手机号账号的编号仍等于手机号，避免旧预约和会话对不上。
var guestAccountSchema = []string{
	`CREATE TABLE IF NOT EXISTS guest_accounts (
		id TEXT PRIMARY KEY,
		phone TEXT NOT NULL DEFAULT '',
		apple_sub TEXT NOT NULL DEFAULT '',
		nickname TEXT NOT NULL DEFAULT '',
		apple_refresh_token TEXT NOT NULL DEFAULT '',
		created_at TEXT NOT NULL,
		updated_at TEXT NOT NULL
	)`,
	`CREATE UNIQUE INDEX IF NOT EXISTS guest_accounts_phone ON guest_accounts (phone) WHERE phone != ''`,
	`CREATE UNIQUE INDEX IF NOT EXISTS guest_accounts_apple_sub ON guest_accounts (apple_sub) WHERE apple_sub != ''`,
}

func backfillGuestAccounts(db *sql.DB) error {
	if _, err := db.Exec(`INSERT OR IGNORE INTO guest_accounts (id, phone, apple_sub, nickname, apple_refresh_token, created_at, updated_at)
		SELECT phone, phone, '', nickname, '', created_at, updated_at FROM guest_profiles WHERE phone != ''`); err != nil {
		return fmt.Errorf("回填客人账号: %w", err)
	}
	if _, err := db.Exec(`UPDATE user_sessions SET account_id = phone WHERE account_id = '' AND phone != ''`); err != nil {
		return fmt.Errorf("回填登录会话账号: %w", err)
	}
	if _, err := db.Exec(`UPDATE booking_orders SET guest_account_id = guest_phone WHERE guest_account_id = '' AND guest_phone != ''`); err != nil {
		return fmt.Errorf("回填预约账号: %w", err)
	}
	if _, err := db.Exec(`UPDATE buddy_groups SET initiator_account_id = initiator_phone WHERE initiator_account_id = '' AND initiator_phone != ''`); err != nil {
		return fmt.Errorf("回填拼团发起人账号: %w", err)
	}
	if _, err := db.Exec(`UPDATE buddy_group_members SET guest_account_id = guest_phone WHERE guest_account_id = '' AND guest_phone != ''`); err != nil {
		return fmt.Errorf("回填拼团成员账号: %w", err)
	}
	return nil
}

// HasColumn 给测试确认迁移后的列是否存在。
func HasColumn(db *sql.DB, table, column string) (bool, error) {
	have, err := tableColumns(db, table)
	if err != nil {
		return false, err
	}
	return have[column], nil
}

// TableExists 给测试确认新表是否建好。
func TableExists(db *sql.DB, table string) (bool, error) {
	var name string
	err := db.QueryRow(`SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?`, table).Scan(&name)
	if err == sql.ErrNoRows {
		return false, nil
	}
	if err != nil {
		return false, err
	}
	return strings.TrimSpace(name) == table, nil
}
