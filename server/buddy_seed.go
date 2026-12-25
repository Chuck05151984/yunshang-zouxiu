package main

import (
	"context"
	"database/sql"
	"fmt"
	"time"
)

type sampleBuddyGroup struct {
	ID, GroupNo, Name, Phone, LookNumber, Spot, Date, Session, Requirements, Status string
	Target, Height, Weight                                                          int
	Size                                                                            string
	Joiners                                                                         []sampleBuddyJoiner
}

type sampleBuddyJoiner struct {
	Name, Phone, Size string
	Height, Weight    int
}

// seedBuddyGroups 只在拼拍团表为空时写入横店示例团，方便新库演示。已有团不会重复插入。
func seedBuddyGroups(db *sql.DB) (int, error) {
	var count int
	if err := db.QueryRow(`SELECT COUNT(*) FROM buddy_groups`).Scan(&count); err != nil {
		return 0, err
	}
	if count > 0 {
		return 0, nil
	}
	samples := []sampleBuddyGroup{
		{
			ID: "buddy-demo-qinwang", GroupNo: "PTDEMO01", Name: "阿宁", Phone: "13700001001",
			LookNumber: "01", Spot: "秦王宫", Date: "2026-12-28", Session: sessionMorning,
			Requirements: "希望一起拍唐风夜景前的清晨光线，妆造可互相帮忙整理发饰。",
			Status:       buddyStatusRecruiting, Target: 2, Height: 165, Weight: 52, Size: "M",
		},
		{
			ID: "buddy-demo-mingqing", GroupNo: "PTDEMO02", Name: "小满", Phone: "13700001002",
			LookNumber: "02", Spot: "明清宫苑", Date: "2026-12-29", Session: sessionSunset,
			Requirements: "明制成片，想找一位能接受日落场的搭子。",
			Status:       buddyStatusFull, Target: 2, Height: 168, Weight: 54, Size: "S",
			Joiners: []sampleBuddyJoiner{{Name: "清和", Phone: "13700001003", Size: "M", Height: 170, Weight: 56}},
		},
		{
			ID: "buddy-demo-qingming", GroupNo: "PTDEMO03", Name: "晚晚", Phone: "13700001004",
			LookNumber: "03", Spot: "清明上河图", Date: "2026-12-30", Session: sessionMorning,
			Requirements: "宋制清浅风格，三人同行更好出片。",
			Status:       buddyStatusRecruiting, Target: 3, Height: 162, Weight: 50, Size: "S",
		},
	}
	written := 0
	for _, sample := range samples {
		if err := insertSampleBuddyGroup(db, sample); err != nil {
			return written, err
		}
		written++
	}
	return written, nil
}

func insertSampleBuddyGroup(db *sql.DB, sample sampleBuddyGroup) error {
	ctx := context.Background()
	lookRow := db.QueryRow(`SELECT number, name, category, item_count, starting_price_yuan, image_name,
		styling_duration_minutes, recommended_spots, solo_price_yuan, buddy_price_yuan,
		hotel_vip_price_yuan, included_deliverables, COALESCE(package_id, '')
		FROM looks WHERE number = ?`, sample.LookNumber)
	look, err := scanLook(lookRow)
	if err != nil {
		return fmt.Errorf("示例拼拍团缺少造型 %s: %w", sample.LookNumber, err)
	}
	solo, perPerson, savings := buddyPerPersonPrice(look)
	now := time.Now().UTC().Format("2006-01-02T15:04:05.000000000Z")
	meet, _, _, _ := defaultTimeline(sample.Session)
	display := maskDisplayName(sample.Name)
	current := 1 + len(sample.Joiners)
	status := sample.Status
	if current >= sample.Target {
		status = buddyStatusFull
	}
	tx, err := db.Begin()
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()
	_, err = tx.Exec(`INSERT INTO buddy_groups (
		id, group_no, initiator_name, initiator_display_name, initiator_phone, look_number, look_name,
		scenic_spot, shoot_date, session, target_size, current_size, buddy_price_yuan, solo_price_yuan, savings_yuan,
		requirements, status, studio_hub_name, studio_hub_address, meet_time, photographer, shuttle_note, initiator_account_id, created_at, updated_at
	) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		sample.ID, sample.GroupNo, sample.Name, display, sample.Phone, look.Number, look.Name,
		sample.Spot, sample.Date, sample.Session, sample.Target, current, perPerson, solo, savings,
		sample.Requirements, status, defaultStudioHubName, defaultStudioHubAddress, meet, "",
		"景区接驳车往返妆造工作室与拍摄景点", sample.Phone, now, now,
	)
	if err != nil {
		return err
	}
	orderIn := orderCreateInput{
		Phone: sample.Phone, Name: sample.Name, LookNumber: sample.LookNumber, ShootDate: sample.Date,
		Session: sample.Session, ScenicSpot: sample.Spot, ServiceMode: serviceStudioHub,
		HeightCM: sample.Height, WeightKG: sample.Weight, ClothingSize: sample.Size,
	}
	cleaned, look, lines, addonsTotal, deliver, err := prepareBuddyOrder(ctx, tx, orderIn, bookingModeBuddyInit, perPerson)
	if err != nil {
		return err
	}
	orderID, err := insertBuddyOrder(ctx, tx, cleaned, look, lines, addonsTotal, perPerson, deliver, sample.ID)
	if err != nil {
		return err
	}
	if _, err := tx.Exec(`INSERT INTO buddy_group_members (
		id, group_id, order_id, role, guest_name, display_name, guest_phone, status, joined_at, guest_account_id
	) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		sample.ID+"-init", sample.ID, orderID, buddyRoleInitiator, sample.Name, display, sample.Phone, buddyMemberJoined, now, sample.Phone,
	); err != nil {
		return err
	}
	for i, joiner := range sample.Joiners {
		joinIn := orderCreateInput{
			Phone: joiner.Phone, Name: joiner.Name, LookNumber: sample.LookNumber, ShootDate: sample.Date,
			Session: sample.Session, ScenicSpot: sample.Spot, ServiceMode: serviceStudioHub,
			HeightCM: joiner.Height, WeightKG: joiner.Weight, ClothingSize: joiner.Size,
		}
		cleaned, look, lines, addonsTotal, deliver, err := prepareBuddyOrder(ctx, tx, joinIn, bookingModeBuddyJoin, perPerson)
		if err != nil {
			return err
		}
		joinOrderID, err := insertBuddyOrder(ctx, tx, cleaned, look, lines, addonsTotal, perPerson, deliver, sample.ID)
		if err != nil {
			return err
		}
		if _, err := tx.Exec(`INSERT INTO buddy_group_members (
			id, group_id, order_id, role, guest_name, display_name, guest_phone, status, joined_at, guest_account_id
		) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
			fmt.Sprintf("%s-join-%d", sample.ID, i+1), sample.ID, joinOrderID, buddyRoleMember,
			joiner.Name, maskDisplayName(joiner.Name), joiner.Phone, buddyMemberJoined, now, joiner.Phone,
		); err != nil {
			return err
		}
	}
	return tx.Commit()
}
