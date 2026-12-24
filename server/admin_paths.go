package main

import (
	"html/template"
	"net/url"
	"strings"

	"github.com/gin-gonic/gin"
)

// adminPaths 是这一次请求要用的后台地址。
// 从 /admin 进来，登录、退出、跳转、表单、样式和照片都留在英文地址。
// 从 /后台 进来，仍用原来的中文地址，旧链接不会失效。
type adminPaths struct {
	english bool
}

func adminPathsFrom(c *gin.Context) adminPaths {
	path := c.Request.URL.Path
	if path == "/admin" || strings.HasPrefix(path, "/admin/") {
		return adminPaths{english: true}
	}
	return adminPaths{}
}

// adminLinks 是页面里的链接。中文地址由模板函数 attr 原样写进页面，
// 避免 html/template 把它们再转成百分号。
type adminLinks struct {
	CSS           string
	Home          string
	Login         string
	Logout        string
	CreateShop    string
	ShopPrefix    string
	Garment       string
	Orders        string
	OrderPrefix   string
	ShopsHome     string
	DeliveryFile  string
	BuddyGroups   string
	BuddyPrefix   string
	Partners      string
	PartnerPrefix string
	NewPartner    string
}

// rawAttr 把程序自己生成的地址原样写成属性。
// 值里如果出现引号或尖括号，就留空，避免把地址写坏。
func rawAttr(name, value string) template.HTMLAttr {
	if name == "" || strings.ContainsAny(value, "\"'<>&` \t\r\n") {
		return template.HTMLAttr(name + `=""`)
	}
	return template.HTMLAttr(name + `="` + value + `"`)
}

func (p adminPaths) links() adminLinks {
	if p.english {
		return adminLinks{
			CSS:           "/admin/static/admin.css",
			Home:          "/admin",
			Login:         "/admin/login",
			Logout:        "/admin/logout",
			CreateShop:    "/admin/shops",
			ShopPrefix:    "/admin/shops/",
			Garment:       "/garments",
			Orders:        "/admin/orders",
			OrderPrefix:   "/admin/orders/",
			ShopsHome:     "/admin",
			DeliveryFile:  "/admin/delivery/",
			BuddyGroups:   "/admin/buddy-groups",
			BuddyPrefix:   "/admin/buddy-groups/",
			Partners:      "/admin/partners",
			PartnerPrefix: "/admin/partners/",
			NewPartner:    "/admin/partners/new",
		}
	}
	return adminLinks{
		CSS:           "/后台/静态/admin.css",
		Home:          "/后台",
		Login:         "/后台/登录",
		Logout:        "/后台/退出",
		CreateShop:    "/后台/店铺",
		ShopPrefix:    "/后台/店铺/",
		Garment:       "/衣服",
		Orders:        "/后台/预约",
		OrderPrefix:   "/后台/预约/",
		ShopsHome:     "/后台",
		DeliveryFile:  "/后台/成片/",
		BuddyGroups:   "/后台/拼团",
		BuddyPrefix:   "/后台/拼团/",
		Partners:      "/后台/合作地点",
		PartnerPrefix: "/后台/合作地点/",
		NewPartner:    "/后台/合作地点/新增",
	}
}

func (p adminPaths) loginURL() string {
	if p.english {
		return "/admin/login"
	}
	return "/后台/登录"
}

func (p adminPaths) homeURL() string {
	if p.english {
		return "/admin"
	}
	return "/后台"
}

func (p adminPaths) shopURL(id string) string {
	return p.links().ShopPrefix + url.PathEscape(id)
}

func (p adminPaths) photoPrefix() string {
	if p.english {
		return "/admin/garment-photos/"
	}
	return "/后台/衣服照片/"
}

func (p adminPaths) ordersURL() string {
	return p.links().Orders
}

func (p adminPaths) orderURL(id string) string {
	return p.links().OrderPrefix + url.PathEscape(id)
}

func (p adminPaths) deliveryPrefix() string {
	return p.links().DeliveryFile
}

func (p adminPaths) scheduleAction(id string) string {
	if p.english {
		return "/admin/orders/" + url.PathEscape(id) + "/schedule"
	}
	return "/后台/预约/" + url.PathEscape(id) + "/排班"
}

func (p adminPaths) statusAction(id string) string {
	if p.english {
		return "/admin/orders/" + url.PathEscape(id) + "/status"
	}
	return "/后台/预约/" + url.PathEscape(id) + "/状态"
}

func (p adminPaths) deliveryAction(id string) string {
	if p.english {
		return "/admin/orders/" + url.PathEscape(id) + "/delivery"
	}
	return "/后台/预约/" + url.PathEscape(id) + "/成片"
}

func (p adminPaths) deleteDeliveryAction(id, item string) string {
	if p.english {
		return "/admin/orders/" + url.PathEscape(id) + "/delivery/" + url.PathEscape(item) + "/delete"
	}
	return "/后台/预约/" + url.PathEscape(id) + "/成片/" + url.PathEscape(item) + "/删除"
}

func (p adminPaths) deliverAction(id string) string {
	if p.english {
		return "/admin/orders/" + url.PathEscape(id) + "/deliver"
	}
	return "/后台/预约/" + url.PathEscape(id) + "/交付"
}

func (p adminPaths) buddyGroupURL(id string) string {
	return p.links().BuddyPrefix + url.PathEscape(id)
}

func (p adminPaths) buddyScheduleAction(id string) string {
	if p.english {
		return "/admin/buddy-groups/" + url.PathEscape(id) + "/schedule"
	}
	return "/后台/拼团/" + url.PathEscape(id) + "/排班"
}

func (p adminPaths) buddyStatusAction(id string) string {
	if p.english {
		return "/admin/buddy-groups/" + url.PathEscape(id) + "/status"
	}
	return "/后台/拼团/" + url.PathEscape(id) + "/状态"
}

func (p adminPaths) partnersURL() string {
	return p.links().Partners
}

func (p adminPaths) partnerURL(id string) string {
	return p.links().PartnerPrefix + url.PathEscape(id)
}

func (p adminPaths) partnerPhotoPrefix() string {
	if p.english {
		return "/admin/partner-photos/"
	}
	return "/后台/地点照片/"
}

func (p adminPaths) partnerStatusAction(id string) string {
	if p.english {
		return "/admin/partners/" + url.PathEscape(id) + "/status"
	}
	return "/后台/合作地点/" + url.PathEscape(id) + "/状态"
}
