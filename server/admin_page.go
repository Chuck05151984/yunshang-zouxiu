package main

import (
	"context"
	"embed"
	"html/template"
	"log"
	"net/http"
	"strconv"
	"strings"

	"github.com/gin-gonic/gin"
)

//go:embed web/admin.css web/login.html web/shop.html web/layout.html web/orders.html web/order.html web/buddy_groups.html web/buddy_group.html web/partners.html web/partner.html
var webFS embed.FS

var adminTemplates = template.Must(template.New("admin").Funcs(template.FuncMap{
	"yuan": func(n int) string { return "¥" + strconv.Itoa(n) },
	"attr": rawAttr,
	"deleteAction": func(paths adminLinks, orderID, itemID string) string {
		if strings.HasPrefix(paths.Orders, "/admin/") {
			return "/admin/orders/" + orderID + "/delivery/" + itemID + "/delete"
		}
		return "/后台/预约/" + orderID + "/成片/" + itemID + "/删除"
	},
}).ParseFS(webFS, "web/layout.html", "web/login.html", "web/shop.html", "web/orders.html", "web/order.html", "web/buddy_groups.html", "web/buddy_group.html", "web/partners.html", "web/partner.html"))

const adminFailureHTML = `<!DOCTYPE html><html lang="zh-CN"><meta charset="utf-8"><title>后台暂时不可用</title><p>暂时完不成这个操作。请稍后再打开后台。</p>`

type loginPageData struct {
	LoggedIn    bool
	Error       string
	Account     string
	Placeholder string
	Note        string
	Links       adminLinks
}

type dynastyChoice struct {
	Name     string
	Selected bool
}

type shopFormState struct {
	Draft        garmentDraft
	GarmentError string
	ShopError    string
	ShopDraft    string
	OpenGarment  bool
	OpenShop     bool
}

type shopPageData struct {
	LoggedIn     bool
	Links        adminLinks
	Nav          string
	Shops        []rentalShop
	Current      *rentalShop
	Missing      bool
	Garments     []rentalGarment
	Dynasties    []dynastyChoice
	Draft        garmentDraft
	GarmentError string
	ShopError    string
	ShopDraft    string
	OpenGarment  bool
	OpenShop     bool
}

func (a *serverApp) adminCSS(c *gin.Context) {
	data, err := webFS.ReadFile("web/admin.css")
	if err != nil {
		c.Status(http.StatusNotFound)
		return
	}
	c.Data(http.StatusOK, "text/css; charset=utf-8", data)
}

func (a *serverApp) loginPage(c *gin.Context) {
	if a.sessions.valid(tokenFrom(c)) {
		c.Redirect(http.StatusFound, adminPathsFrom(c).homeURL())
		return
	}
	a.renderLogin(c, http.StatusOK, "", "")
}

func (a *serverApp) renderLogin(c *gin.Context, status int, msg, account string) {
	c.Header("Cache-Control", "no-store")
	c.Status(status)
	if err := adminTemplates.ExecuteTemplate(c.Writer, "login.html", a.loginPageData(adminPathsFrom(c), msg, account)); err != nil {
		log.Printf("渲染登录页失败: %v", err)
	}
}

func (a *serverApp) loginPageData(paths adminPaths, msg, account string) loginPageData {
	data := loginPageData{
		Error:       msg,
		Account:     account,
		Placeholder: "请输入账号",
		Note:        "请使用运营账号登录",
		Links:       paths.links(),
	}
	if !a.auth.ready {
		data.Note = "后台暂未开放。请先在服务器上设置运营账号和密码。"
		return data
	}
	if a.auth.example {
		data.Placeholder = "请输入示例账号"
		data.Note = "第一版使用示例账号"
	}
	return data
}

func (a *serverApp) shopPage(c *gin.Context) {
	id := c.Param("id")
	if id == "" {
		shops, err := listRentalShops(c.Request.Context(), a.db)
		if err != nil {
			writePageFailure(c, err)
			return
		}
		if len(shops) > 0 {
			c.Redirect(http.StatusFound, adminPathsFrom(c).shopURL(shops[0].ID))
			return
		}
	}
	a.renderShop(c, id, shopFormState{}, http.StatusOK)
}

func (a *serverApp) renderShop(c *gin.Context, shopID string, state shopFormState, status int) {
	data, loaded, err := a.loadShopPage(c.Request.Context(), shopID, state, adminPathsFrom(c))
	if err != nil {
		writePageFailure(c, err)
		return
	}
	if status < 400 {
		status = loaded
	}
	c.Header("Cache-Control", "no-store")
	c.Status(status)
	if err := adminTemplates.ExecuteTemplate(c.Writer, "shop.html", data); err != nil {
		log.Printf("渲染店铺页失败: %v", err)
	}
}

func (a *serverApp) loadShopPage(ctx context.Context, shopID string, state shopFormState, paths adminPaths) (shopPageData, int, error) {
	shops, err := listRentalShops(ctx, a.db)
	if err != nil {
		return shopPageData{}, http.StatusInternalServerError, err
	}
	data := shopPageData{
		LoggedIn:     true,
		Links:        paths.links(),
		Nav:          "shops",
		Shops:        shops,
		Draft:        state.Draft,
		GarmentError: state.GarmentError,
		ShopError:    state.ShopError,
		ShopDraft:    state.ShopDraft,
		OpenGarment:  state.OpenGarment,
		OpenShop:     state.OpenShop,
		Dynasties:    dynastyChoices(state.Draft.Dynasty),
		Garments:     []rentalGarment{},
	}
	if shopID == "" {
		return data, http.StatusOK, nil
	}
	if !validID(shopID) {
		data.Missing = true
		return data, http.StatusNotFound, nil
	}
	var current rentalShop
	found := false
	for _, shop := range shops {
		if shop.ID == shopID {
			current = shop
			found = true
			break
		}
	}
	if !found {
		data.Missing = true
		return data, http.StatusNotFound, nil
	}
	data.Current = &current
	garments, err := listRentalGarments(ctx, a.db, shopID, paths.photoPrefix())
	if err != nil {
		return shopPageData{}, http.StatusInternalServerError, err
	}
	data.Garments = garments
	return data, http.StatusOK, nil
}

func dynastyChoices(selected string) []dynastyChoice {
	names := []string{"唐制", "宋制", "明制", "仪式"}
	choices := make([]dynastyChoice, 0, len(names))
	for _, name := range names {
		choices = append(choices, dynastyChoice{Name: name, Selected: name == selected})
	}
	return choices
}

func writePageFailure(c *gin.Context, err error) {
	log.Printf("后台页面失败: %v", err)
	c.Data(http.StatusInternalServerError, "text/html; charset=utf-8", []byte(adminFailureHTML))
}
