package main

import (
	"context"
	"database/sql"
	"net/http"
	"strings"
	"time"
	"unicode/utf8"
)

type orderFilter struct {
	Status string
	Date   string
}

type scheduleInput struct {
	Status           string
	StudioHubName    string
	StudioHubAddress string
	PartnerShopNote  string
	StylistNote      string
	ShuttleNote      string
	MeetTime         string
	DepartTime       string
	ShootTime        string
	ReturnTime       string
}

func listAdminOrders(ctx context.Context, db *sql.DB, filter orderFilter) ([]bookingOrder, error) {
	query := orderSelect + ` WHERE 1=1`
	args := make([]any, 0)
	if filter.Status != "" {
		if !allowedStatuses[filter.Status] {
			return nil, errHint(http.StatusBadRequest, "订单状态不正确")
		}
		query += ` AND status = ?`
		args = append(args, filter.Status)
	}
	if filter.Date != "" {
		if !datePattern.MatchString(filter.Date) {
			return nil, errHint(http.StatusBadRequest, "拍摄日期格式不正确")
		}
		query += ` AND shoot_date = ?`
		args = append(args, filter.Date)
	}
	query += ` ORDER BY created_at DESC, id DESC`
	rows, err := db.QueryContext(ctx, query, args...)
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
	return orders, rows.Err()
}

func updateOrderSchedule(ctx context.Context, db *sql.DB, id string, in scheduleInput) (bookingOrder, error) {
	order, err := loadOrder(ctx, db, id, "")
	if err != nil {
		return bookingOrder{}, err
	}
	status := strings.TrimSpace(in.Status)
	if status == "" {
		status = order.Status
	}
	if !allowedStatuses[status] {
		return bookingOrder{}, errHint(http.StatusBadRequest, "订单状态只能是待确认、已确认、妆造中、拍摄中、成片已交付、已取消")
	}
	name := strings.TrimSpace(in.StudioHubName)
	address := strings.TrimSpace(in.StudioHubAddress)
	if name == "" {
		return bookingOrder{}, errHint(http.StatusBadRequest, "请填写妆造工作室名称")
	}
	if address == "" {
		return bookingOrder{}, errHint(http.StatusBadRequest, "请填写工作室地址")
	}
	if utf8.RuneCountInString(name) > 40 || utf8.RuneCountInString(address) > 80 {
		return bookingOrder{}, errHint(http.StatusBadRequest, "工作室名称或地址过长")
	}
	notes := []struct {
		label string
		value string
		max   int
	}{
		{"合作店备注", strings.TrimSpace(in.PartnerShopNote), 80},
		{"妆造师备注", strings.TrimSpace(in.StylistNote), 80},
		{"接驳备注", strings.TrimSpace(in.ShuttleNote), 80},
	}
	for _, note := range notes {
		if utf8.RuneCountInString(note.value) > note.max {
			return bookingOrder{}, errHint(http.StatusBadRequest, note.label+"请不要超过 80 个字")
		}
	}
	times := []struct {
		label string
		value string
	}{
		{"集合时间", strings.TrimSpace(in.MeetTime)},
		{"出发时间", strings.TrimSpace(in.DepartTime)},
		{"开拍时间", strings.TrimSpace(in.ShootTime)},
		{"返回时间", strings.TrimSpace(in.ReturnTime)},
	}
	for _, item := range times {
		if item.value != "" && !timePattern.MatchString(item.value) {
			return bookingOrder{}, errHint(http.StatusBadRequest, item.label+"请按小时:分钟填写，例如 06:30")
		}
	}
	now := time.Now().UTC().Format("2006-01-02T15:04:05.000000000Z")
	_, err = db.ExecContext(ctx, `UPDATE booking_orders SET
		status = ?, studio_hub_name = ?, studio_hub_address = ?, partner_shop_note = ?, stylist_note = ?, shuttle_note = ?,
		meet_time = ?, depart_time = ?, shoot_time = ?, return_time = ?, updated_at = ?
		WHERE id = ?`,
		status, name, address, notes[0].value, notes[1].value, notes[2].value,
		times[0].value, times[1].value, times[2].value, times[3].value, now, order.ID)
	if err != nil {
		return bookingOrder{}, err
	}
	return loadOrder(ctx, db, order.ID, "")
}

func markOrderDelivered(ctx context.Context, db *sql.DB, id string) (bookingOrder, error) {
	order, err := loadOrder(ctx, db, id, "")
	if err != nil {
		return bookingOrder{}, err
	}
	now := time.Now().UTC().Format("2006-01-02T15:04:05.000000000Z")
	if _, err := db.ExecContext(ctx, `UPDATE booking_orders SET status = ?, updated_at = ? WHERE id = ?`, statusDelivered, now, order.ID); err != nil {
		return bookingOrder{}, err
	}
	return loadOrder(ctx, db, order.ID, "")
}

func updateOrderStatus(ctx context.Context, db *sql.DB, id, status string) (bookingOrder, error) {
	order, err := loadOrder(ctx, db, id, "")
	if err != nil {
		return bookingOrder{}, err
	}
	status = strings.TrimSpace(status)
	if !allowedStatuses[status] {
		return bookingOrder{}, errHint(http.StatusBadRequest, "订单状态只能是待确认、已确认、妆造中、拍摄中、成片已交付、已取消")
	}
	now := time.Now().UTC().Format("2006-01-02T15:04:05.000000000Z")
	if _, err := db.ExecContext(ctx, `UPDATE booking_orders SET status = ?, updated_at = ? WHERE id = ?`, status, now, order.ID); err != nil {
		return bookingOrder{}, err
	}
	return loadOrder(ctx, db, order.ID, "")
}
