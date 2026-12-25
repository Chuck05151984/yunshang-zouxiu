package main

import (
	"log"
	"net/http"
	"strings"

	"github.com/gin-gonic/gin"
)

func (a *serverApp) apiBuddyGroups(c *gin.Context) {
	filter := buddyFilter{
		ShootDate:  firstQuery(c, "shoot_date", "拍摄日期"),
		ScenicSpot: firstQuery(c, "scenic_spot", "横店景点"),
		Session:    firstQuery(c, "session", "黄金光线场次"),
		Status:     firstQuery(c, "status", "拼团状态"),
	}
	items, err := listBuddyGroups(c.Request.Context(), a.db, filter)
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, items)
}

func (a *serverApp) apiBuddyGroup(c *gin.Context) {
	detail, err := getBuddyGroupDetail(c.Request.Context(), a.db, c.Param("id"))
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, detail)
}

func (a *serverApp) apiCreateBuddyGroup(c *gin.Context) {
	var in buddyCreateInput
	if err := c.ShouldBindJSON(&in); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"提示": "请用 JSON 提交拼拍信息"})
		return
	}
	if acc, ok := a.optionalGuest(c); ok {
		in.AccountID = acc.ID
	}
	detail, order, err := createBuddyGroup(c.Request.Context(), a.db, in)
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"拼拍团": detail, "预约订单": order})
}

func (a *serverApp) apiJoinBuddyGroup(c *gin.Context) {
	var in buddyJoinInput
	if err := c.ShouldBindJSON(&in); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"提示": "请用 JSON 提交加入信息"})
		return
	}
	if acc, ok := a.optionalGuest(c); ok {
		in.AccountID = acc.ID
	}
	detail, order, err := joinBuddyGroup(c.Request.Context(), a.db, c.Param("id"), in)
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"拼拍团": detail, "预约订单": order})
}

func (a *serverApp) apiLeaveBuddyGroup(c *gin.Context) {
	var in buddyLeaveInput
	if err := c.ShouldBindJSON(&in); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"提示": "请用 JSON 提交退出信息"})
		return
	}
	if acc, ok := a.optionalGuest(c); ok {
		in.AccountID = acc.ID
	}
	detail, err := leaveBuddyGroup(c.Request.Context(), a.db, c.Param("id"), in.Phone, in.AccountID)
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"拼拍团": detail, "提示": "已退出拼拍"})
}

func firstQuery(c *gin.Context, keys ...string) string {
	for _, key := range keys {
		if value := strings.TrimSpace(c.Query(key)); value != "" {
			return value
		}
	}
	return ""
}

func (a *serverApp) buddyGroupsPage(c *gin.Context) {
	a.renderBuddyGroups(c, firstQuery(c, "状态", "status"), firstQuery(c, "日期", "shoot_date"), "", http.StatusOK)
}

func (a *serverApp) renderBuddyGroups(c *gin.Context, status, date, errMsg string, code int) {
	paths := adminPathsFrom(c)
	groups, err := listAdminBuddyGroups(c.Request.Context(), a.db, status, date)
	if err != nil {
		if hint, ok := asHint(err); ok {
			errMsg = hint.hint
			code = hint.status
			groups = []buddyGroupCard{}
		} else {
			writePageFailure(c, err)
			return
		}
	}
	data := buddyGroupsPageData{
		LoggedIn: true,
		Links:    paths.links(),
		Nav:      "buddy",
		Groups:   groups,
		Status:   strings.TrimSpace(status),
		Date:     strings.TrimSpace(date),
		Statuses: buddyStatusChoices(strings.TrimSpace(status), true),
		Error:    errMsg,
	}
	c.Header("Cache-Control", "no-store")
	c.Status(code)
	if err := adminTemplates.ExecuteTemplate(c.Writer, "buddy_groups.html", data); err != nil {
		log.Printf("渲染拼团列表失败: %v", err)
	}
}

func (a *serverApp) buddyGroupDetailPage(c *gin.Context) {
	a.renderBuddyGroupDetail(c, c.Param("id"), "", buddyScheduleDraft{}, http.StatusOK)
}

func (a *serverApp) renderBuddyGroupDetail(c *gin.Context, id, errMsg string, draft buddyScheduleDraft, code int) {
	paths := adminPathsFrom(c)
	group, err := getBuddyGroupAdmin(c.Request.Context(), a.db, id)
	data := buddyGroupPageData{
		LoggedIn: true,
		Links:    paths.links(),
		Nav:      "buddy",
		Error:    errMsg,
	}
	if err != nil {
		if hint, ok := asHint(err); ok && hint.status == http.StatusNotFound {
			data.Missing = true
			c.Header("Cache-Control", "no-store")
			c.Status(http.StatusNotFound)
			if err := adminTemplates.ExecuteTemplate(c.Writer, "buddy_group.html", data); err != nil {
				log.Printf("渲染拼团详情失败: %v", err)
			}
			return
		}
		writePageFailure(c, err)
		return
	}
	if draft.StudioHubName == "" && draft.MeetTime == "" {
		draft = buddyScheduleDraft{
			StudioHubName: group.StudioHub, StudioHubAddress: group.StudioAddr,
			MeetTime: group.MeetTime, Photographer: group.Photographer, ShuttleNote: group.ShuttleNote,
		}
		if draft.MeetTime == "" {
			draft.MeetTime, _, _, _ = defaultTimeline(group.Session)
		}
	}
	data.Group = group
	data.Schedule = draft
	data.Statuses = buddyStatusChoices(group.Status, false)
	data.ScheduleAction = paths.buddyScheduleAction(group.ID)
	data.StatusAction = paths.buddyStatusAction(group.ID)
	if code < 400 {
		code = http.StatusOK
	}
	c.Header("Cache-Control", "no-store")
	c.Status(code)
	if err := adminTemplates.ExecuteTemplate(c.Writer, "buddy_group.html", data); err != nil {
		log.Printf("渲染拼团详情失败: %v", err)
	}
}

func (a *serverApp) saveBuddySchedulePage(c *gin.Context) {
	id := c.Param("id")
	draft := buddyScheduleDraft{
		StudioHubName:    strings.TrimSpace(c.PostForm("妆造工作室")),
		StudioHubAddress: strings.TrimSpace(c.PostForm("工作室地址")),
		MeetTime:         strings.TrimSpace(c.PostForm("建议到达时间")),
		Photographer:     strings.TrimSpace(c.PostForm("摄影师")),
		ShuttleNote:      strings.TrimSpace(c.PostForm("专车接驳安排")),
	}
	if _, err := syncBuddyGroupSchedule(c.Request.Context(), a.db, id, buddyScheduleInput{
		StudioHubName: draft.StudioHubName, StudioHubAddress: draft.StudioHubAddress,
		MeetTime: draft.MeetTime, Photographer: draft.Photographer, ShuttleNote: draft.ShuttleNote,
	}); err != nil {
		hint, status := explainAdmin(err)
		a.renderBuddyGroupDetail(c, id, hint, draft, status)
		return
	}
	c.Redirect(http.StatusSeeOther, adminPathsFrom(c).buddyGroupURL(id))
}

func (a *serverApp) saveBuddyStatusPage(c *gin.Context) {
	id := c.Param("id")
	if _, err := updateBuddyGroupStatus(c.Request.Context(), a.db, id, c.PostForm("拼团状态")); err != nil {
		hint, status := explainAdmin(err)
		a.renderBuddyGroupDetail(c, id, hint, buddyScheduleDraft{}, status)
		return
	}
	c.Redirect(http.StatusSeeOther, adminPathsFrom(c).buddyGroupURL(id))
}

type buddyGroupsPageData struct {
	LoggedIn bool
	Links    adminLinks
	Nav      string
	Groups   []buddyGroupCard
	Status   string
	Date     string
	Statuses []statusChoice
	Error    string
}

type buddyGroupPageData struct {
	LoggedIn       bool
	Links          adminLinks
	Nav            string
	Group          buddyGroupAdmin
	Missing        bool
	Error          string
	Statuses       []statusChoice
	Schedule       buddyScheduleDraft
	ScheduleAction string
	StatusAction   string
}

type buddyScheduleDraft struct {
	StudioHubName, StudioHubAddress, MeetTime, Photographer, ShuttleNote string
}

func buddyStatusChoices(selected string, withAll bool) []statusChoice {
	items := make([]statusChoice, 0, 5)
	if withAll {
		items = append(items, statusChoice{Value: "", Label: "全部", Selected: selected == "" || selected == "全部"})
	}
	for _, value := range []string{buddyStatusRecruiting, buddyStatusFull, buddyStatusFormed, buddyStatusCanceled} {
		items = append(items, statusChoice{Value: value, Label: value, Selected: selected == value})
	}
	return items
}
