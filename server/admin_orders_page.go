package main

import (
	"log"
	"net/http"
	"strings"

	"github.com/gin-gonic/gin"
)

type ordersPageData struct {
	LoggedIn bool
	Links    adminLinks
	Nav      string
	Orders   []bookingOrder
	Status   string
	Date     string
	Statuses []statusChoice
	Error    string
}

type orderDetailData struct {
	LoggedIn bool
	Links    adminLinks
	Nav      string
	Order    bookingOrder
	Missing  bool
	Error    string
	Statuses []statusChoice
	Schedule scheduleDraft
	Actions  orderActions
}

type scheduleDraft struct {
	Status, StudioHubName, StudioHubAddress     string
	PartnerShopNote, StylistNote, ShuttleNote   string
	MeetTime, DepartTime, ShootTime, ReturnTime string
}

type orderActions struct {
	Schedule string
	Status   string
	Delivery string
	Deliver  string
}

type statusChoice struct {
	Value    string
	Label    string
	Selected bool
}

func (a *serverApp) ordersPage(c *gin.Context) {
	a.renderOrders(c, c.Query("状态"), c.Query("日期"), "", http.StatusOK)
}

func (a *serverApp) renderOrders(c *gin.Context, status, date, errMsg string, code int) {
	paths := adminPathsFrom(c)
	status = normalizeStatusFilter(status)
	orders, err := listAdminOrders(c.Request.Context(), a.db, orderFilter{Status: status, Date: strings.TrimSpace(date)})
	if err != nil {
		if hint, ok := asHint(err); ok {
			errMsg = hint.hint
			code = hint.status
			orders = []bookingOrder{}
		} else {
			writePageFailure(c, err)
			return
		}
	}
	data := ordersPageData{
		LoggedIn: true,
		Links:    paths.links(),
		Nav:      "orders",
		Orders:   orders,
		Status:   status,
		Date:     strings.TrimSpace(date),
		Statuses: statusChoices(status, true),
		Error:    errMsg,
	}
	c.Header("Cache-Control", "no-store")
	c.Status(code)
	if err := adminTemplates.ExecuteTemplate(c.Writer, "orders.html", data); err != nil {
		log.Printf("渲染预约列表失败: %v", err)
	}
}

func (a *serverApp) orderDetailPage(c *gin.Context) {
	a.renderOrderDetail(c, c.Param("id"), "", scheduleDraft{}, http.StatusOK)
}

func (a *serverApp) renderOrderDetail(c *gin.Context, id, errMsg string, draft scheduleDraft, code int) {
	paths := adminPathsFrom(c)
	order, err := loadOrder(c.Request.Context(), a.db, id, paths.deliveryPrefix())
	data := orderDetailData{
		LoggedIn: true,
		Links:    paths.links(),
		Nav:      "orders",
		Error:    errMsg,
	}
	if err != nil {
		if hint, ok := asHint(err); ok && hint.status == http.StatusNotFound {
			data.Missing = true
			c.Header("Cache-Control", "no-store")
			c.Status(http.StatusNotFound)
			if err := adminTemplates.ExecuteTemplate(c.Writer, "order.html", data); err != nil {
				log.Printf("渲染预约详情失败: %v", err)
			}
			return
		}
		writePageFailure(c, err)
		return
	}
	if draft.StudioHubName == "" && draft.Status == "" {
		draft = scheduleDraft{
			Status: order.Status, StudioHubName: order.StudioHubName, StudioHubAddress: order.StudioHubAddress,
			PartnerShopNote: order.PartnerShopNote, StylistNote: order.StylistNote, ShuttleNote: order.ShuttleNote,
			MeetTime: order.MeetTime, DepartTime: order.DepartTime, ShootTime: order.ShootTime, ReturnTime: order.ReturnTime,
		}
	}
	data.Order = order
	data.Schedule = draft
	data.Statuses = statusChoices(draft.Status, false)
	data.Actions = orderActions{
		Schedule: paths.scheduleAction(order.ID),
		Status:   paths.statusAction(order.ID),
		Delivery: paths.deliveryAction(order.ID),
		Deliver:  paths.deliverAction(order.ID),
	}
	if code < 400 {
		code = http.StatusOK
	}
	c.Header("Cache-Control", "no-store")
	c.Status(code)
	if err := adminTemplates.ExecuteTemplate(c.Writer, "order.html", data); err != nil {
		log.Printf("渲染预约详情失败: %v", err)
	}
}

func (a *serverApp) saveOrderSchedulePage(c *gin.Context) {
	id := c.Param("id")
	draft := scheduleDraft{
		Status:           strings.TrimSpace(c.PostForm("状态")),
		StudioHubName:    strings.TrimSpace(c.PostForm("妆造工作室")),
		StudioHubAddress: strings.TrimSpace(c.PostForm("工作室地址")),
		PartnerShopNote:  strings.TrimSpace(c.PostForm("合作店备注")),
		StylistNote:      strings.TrimSpace(c.PostForm("妆造师备注")),
		ShuttleNote:      strings.TrimSpace(c.PostForm("接驳备注")),
		MeetTime:         strings.TrimSpace(c.PostForm("集合时间")),
		DepartTime:       strings.TrimSpace(c.PostForm("出发时间")),
		ShootTime:        strings.TrimSpace(c.PostForm("开拍时间")),
		ReturnTime:       strings.TrimSpace(c.PostForm("返回时间")),
	}
	_, err := updateOrderSchedule(c.Request.Context(), a.db, id, scheduleInput{
		Status: draft.Status, StudioHubName: draft.StudioHubName, StudioHubAddress: draft.StudioHubAddress,
		PartnerShopNote: draft.PartnerShopNote, StylistNote: draft.StylistNote, ShuttleNote: draft.ShuttleNote,
		MeetTime: draft.MeetTime, DepartTime: draft.DepartTime, ShootTime: draft.ShootTime, ReturnTime: draft.ReturnTime,
	})
	if err != nil {
		hint, status := explainAdmin(err)
		a.renderOrderDetail(c, id, hint, draft, status)
		return
	}
	c.Redirect(http.StatusSeeOther, adminPathsFrom(c).orderURL(id))
}

func (a *serverApp) saveOrderStatusPage(c *gin.Context) {
	id := c.Param("id")
	if _, err := updateOrderStatus(c.Request.Context(), a.db, id, c.PostForm("状态")); err != nil {
		hint, status := explainAdmin(err)
		a.renderOrderDetail(c, id, hint, scheduleDraft{}, status)
		return
	}
	c.Redirect(http.StatusSeeOther, adminPathsFrom(c).orderURL(id))
}

func (a *serverApp) uploadDeliveryPage(c *gin.Context) {
	id := c.Param("id")
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, maxDeliveryVideoBytes+64<<10)
	if err := c.Request.ParseMultipartForm(16 << 20); err != nil {
		a.renderOrderDetail(c, id, "请用表单提交成片", scheduleDraft{}, http.StatusBadRequest)
		return
	}
	category := deliveryCategoryFromForm(c.PostForm("类别"))
	title := strings.TrimSpace(c.PostForm("标题"))
	caption := strings.TrimSpace(c.PostForm("说明"))
	external := strings.TrimSpace(c.PostForm("外部地址"))
	var file []byte
	if files := c.Request.MultipartForm.File["文件"]; len(files) > 0 && files[0].Size > 0 {
		limit := maxDeliveryImageBytes
		if category == categoryVideo {
			limit = maxDeliveryVideoBytes
		}
		data, err := readUploadedFile(c, "文件", limit)
		if err != nil {
			hint, status := explainAdmin(err)
			if hint == "暂时完不成这个操作" {
				hint = "请选择成片文件"
				status = http.StatusBadRequest
			}
			a.renderOrderDetail(c, id, hint, scheduleDraft{}, status)
			return
		}
		file = data
	}
	if _, err := saveDeliveryItem(c.Request.Context(), a.db, a.storage, id, category, title, caption, external, file, adminPathsFrom(c).deliveryPrefix()); err != nil {
		hint, status := explainAdmin(err)
		a.renderOrderDetail(c, id, hint, scheduleDraft{}, status)
		return
	}
	c.Redirect(http.StatusSeeOther, adminPathsFrom(c).orderURL(id))
}

func (a *serverApp) deleteDeliveryPage(c *gin.Context) {
	id := c.Param("id")
	if err := deleteDeliveryItem(c.Request.Context(), a.db, a.storage, id, c.Param("item")); err != nil {
		hint, status := explainAdmin(err)
		a.renderOrderDetail(c, id, hint, scheduleDraft{}, status)
		return
	}
	c.Redirect(http.StatusSeeOther, adminPathsFrom(c).orderURL(id))
}

func (a *serverApp) markDeliveredPage(c *gin.Context) {
	id := c.Param("id")
	if _, err := markOrderDelivered(c.Request.Context(), a.db, id); err != nil {
		hint, status := explainAdmin(err)
		a.renderOrderDetail(c, id, hint, scheduleDraft{}, status)
		return
	}
	c.Redirect(http.StatusSeeOther, adminPathsFrom(c).orderURL(id))
}

func (a *serverApp) adminDeliveryFile(c *gin.Context) {
	path, _, _, _, err := deliveryFilePath(c.Request.Context(), a.db, a.storage, c.Param("id"))
	if err != nil {
		writeAPIError(c, err)
		return
	}
	a.serveStoredFile(c, path)
}

func deliveryCategoryFromForm(raw string) string {
	switch strings.TrimSpace(raw) {
	case "原片底片", categoryOriginal:
		return categoryOriginal
	case "精修图", categoryRetouched:
		return categoryRetouched
	case "走秀短视频", categoryVideo:
		return categoryVideo
	default:
		return strings.TrimSpace(raw)
	}
}

func normalizeStatusFilter(raw string) string {
	raw = strings.TrimSpace(raw)
	switch raw {
	case "", "全部":
		return ""
	case "待确认":
		return statusPending
	case "已确认":
		return statusConfirmed
	case "妆造中":
		return statusStyling
	case "拍摄中":
		return statusShooting
	case "成片已交付":
		return statusDelivered
	case "已取消":
		return statusCanceled
	default:
		return raw
	}
}

func statusChoices(selected string, withAll bool) []statusChoice {
	items := make([]statusChoice, 0, 7)
	if withAll {
		items = append(items, statusChoice{Value: "", Label: "全部", Selected: selected == ""})
	}
	for _, value := range []string{statusPending, statusConfirmed, statusStyling, statusShooting, statusDelivered, statusCanceled} {
		items = append(items, statusChoice{Value: value, Label: statusLabels[value], Selected: selected == value})
	}
	return items
}
