package main

import (
	"log"
	"net/http"
	"strings"

	"github.com/gin-gonic/gin"
)

type partnersPageData struct {
	LoggedIn bool
	Links    adminLinks
	Nav      string
	Places   []partnerPlace
	City     string
	Type     string
	Status   string
	Cities   []statusChoice
	Types    []statusChoice
	Statuses []statusChoice
	Error    string
}

type partnerFormData struct {
	LoggedIn  bool
	Links     adminLinks
	Nav       string
	Creating  bool
	Missing   bool
	Place     partnerPlace
	Draft     partnerDraft
	Packages  []packageChoice
	Types     []statusChoice
	Error     string
	SaveURL   string
	StatusURL string
}

func (a *serverApp) partnersPage(c *gin.Context) {
	a.renderPartners(c, c.Query("城市"), c.Query("合作类型"), c.Query("合作状态"), "", http.StatusOK)
}

func (a *serverApp) renderPartners(c *gin.Context, city, kind, status, errMsg string, code int) {
	paths := adminPathsFrom(c)
	places, err := listAdminPartnerPlaces(c.Request.Context(), a.db, partnerFilter{
		City:   strings.TrimSpace(city),
		Type:   strings.TrimSpace(kind),
		Status: strings.TrimSpace(status),
	}, paths.partnerPhotoPrefix())
	if err != nil {
		writePageFailure(c, err)
		return
	}
	allPlaces, err := listAdminPartnerPlaces(c.Request.Context(), a.db, partnerFilter{}, paths.partnerPhotoPrefix())
	if err != nil {
		writePageFailure(c, err)
		return
	}
	data := partnersPageData{
		LoggedIn: true,
		Links:    paths.links(),
		Nav:      "partners",
		Places:   places,
		City:     strings.TrimSpace(city),
		Type:     strings.TrimSpace(kind),
		Status:   strings.TrimSpace(status),
		Cities:   partnerCityChoices(allPlaces, city),
		Types:    namedChoices([]string{"景区", "酒店", "旅拍点"}, kind, true),
		Statuses: namedChoices([]string{"合作中", "已暂停"}, status, true),
		Error:    errMsg,
	}
	c.Header("Cache-Control", "no-store")
	c.Status(code)
	if err := adminTemplates.ExecuteTemplate(c.Writer, "partners.html", data); err != nil {
		log.Printf("渲染合作地点列表失败: %v", err)
	}
}

func (a *serverApp) newPartnerPage(c *gin.Context) {
	a.renderPartnerForm(c, "", partnerDraft{City: "杭州", PartnerType: "景区", CooperationStatus: "合作中", ImageFocusY: "0.35"}, "", http.StatusOK)
}

func (a *serverApp) partnerDetailPage(c *gin.Context) {
	a.renderPartnerForm(c, c.Param("id"), partnerDraft{}, "", http.StatusOK)
}

func (a *serverApp) renderPartnerForm(c *gin.Context, id string, draft partnerDraft, errMsg string, code int) {
	paths := adminPathsFrom(c)
	data := partnerFormData{
		LoggedIn: true,
		Links:    paths.links(),
		Nav:      "partners",
		Creating: id == "",
		Draft:    draft,
		Error:    errMsg,
		SaveURL:  paths.partnersURL(),
	}
	if id != "" {
		place, err := loadPartnerPlace(c.Request.Context(), a.db, id, paths.partnerPhotoPrefix())
		if err != nil {
			if hint, ok := asHint(err); ok && hint.status == http.StatusNotFound {
				data.Missing = true
			} else {
				writePageFailure(c, err)
				return
			}
		} else {
			data.Place = place
			if draft.Name == "" && draft.City == "" {
				data.Draft = draftFromPartner(place)
			}
			data.SaveURL = paths.partnerURL(id)
			data.StatusURL = paths.partnerStatusAction(id)
		}
	}
	choices, err := listPackageChoices(c.Request.Context(), a.db, data.Draft.PackageIDs)
	if err != nil {
		writePageFailure(c, err)
		return
	}
	data.Packages = choices
	data.Types = namedChoices([]string{"景区", "酒店", "旅拍点"}, data.Draft.PartnerType, false)
	c.Header("Cache-Control", "no-store")
	c.Status(code)
	if err := adminTemplates.ExecuteTemplate(c.Writer, "partner.html", data); err != nil {
		log.Printf("渲染合作地点表单失败: %v", err)
	}
}

func namedChoices(values []string, selected string, withAll bool) []statusChoice {
	choices := make([]statusChoice, 0, len(values)+1)
	if withAll {
		choices = append(choices, statusChoice{Value: "", Label: "全部", Selected: selected == ""})
	}
	for _, value := range values {
		choices = append(choices, statusChoice{Value: value, Label: value, Selected: selected == value})
	}
	return choices
}

func partnerCityChoices(places []partnerPlace, selected string) []statusChoice {
	seen := map[string]bool{}
	cities := make([]string, 0)
	for _, city := range preferredPartnerCities {
		cities = append(cities, city)
		seen[city] = true
	}
	for _, place := range places {
		if !seen[place.City] {
			cities = append(cities, place.City)
			seen[place.City] = true
		}
	}
	if selected != "" && !seen[selected] {
		cities = append(cities, selected)
	}
	return namedChoices(cities, selected, true)
}
