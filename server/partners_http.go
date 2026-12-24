package main

import (
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"

	"github.com/gin-gonic/gin"
)

func (a *serverApp) apiPartnerPlaces(c *gin.Context) {
	city := strings.TrimSpace(c.Query("城市"))
	if city == "" {
		city = strings.TrimSpace(c.Query("city"))
	}
	list, err := listGuestPartnerPlaces(c.Request.Context(), a.db, city)
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, list)
}

func (a *serverApp) apiPartnerPlace(c *gin.Context) {
	detail, err := getGuestPartnerPlace(c.Request.Context(), a.db, c.Param("id"))
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, detail)
}

func (a *serverApp) apiPartnerPhoto(c *gin.Context) {
	path, err := partnerPhotoPath(c.Request.Context(), a.db, a.storage, c.Param("id"), true)
	if err != nil {
		writeAPIError(c, err)
		return
	}
	a.servePartnerPhoto(c, path)
}

func (a *serverApp) adminPartnerPhoto(c *gin.Context) {
	path, err := partnerPhotoPath(c.Request.Context(), a.db, a.storage, c.Param("id"), false)
	if err != nil {
		writeAPIError(c, err)
		return
	}
	a.servePartnerPhoto(c, path)
}

func (a *serverApp) servePartnerPhoto(c *gin.Context, path string) {
	file, err := os.Open(path)
	if err != nil {
		if os.IsNotExist(err) {
			c.JSON(http.StatusNotFound, gin.H{"提示": "找不到这张照片"})
			return
		}
		writeAPIError(c, err)
		return
	}
	defer file.Close()
	info, err := file.Stat()
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.Header("Content-Type", contentTypeForExt(filepath.Ext(path)))
	c.Header("X-Content-Type-Options", "nosniff")
	c.Header("Cache-Control", "private, max-age=3600")
	http.ServeContent(c.Writer, c.Request, filepath.Base(path), info.ModTime(), file)
}

func (a *serverApp) listPartnersAPI(c *gin.Context) {
	places, err := listAdminPartnerPlaces(c.Request.Context(), a.db, partnerFilter{
		City:   strings.TrimSpace(c.Query("城市")),
		Type:   strings.TrimSpace(c.Query("合作类型")),
		Status: strings.TrimSpace(c.Query("合作状态")),
	}, adminPathsFrom(c).partnerPhotoPrefix())
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, places)
}

func (a *serverApp) getPartnerAPI(c *gin.Context) {
	place, err := loadPartnerPlace(c.Request.Context(), a.db, c.Param("id"), adminPathsFrom(c).partnerPhotoPrefix())
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, place)
}

func (a *serverApp) createPartnerAPI(c *gin.Context) {
	in, photo, err := readPartnerAPIBody(c)
	if err != nil {
		writeAPIError(c, err)
		return
	}
	place, err := createPartnerPlace(c.Request.Context(), a.db, a.storage, in, photo, adminPathsFrom(c).partnerPhotoPrefix())
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, place)
}

func (a *serverApp) updatePartnerAPI(c *gin.Context) {
	in, photo, err := readPartnerAPIBody(c)
	if err != nil {
		writeAPIError(c, err)
		return
	}
	place, err := updatePartnerPlace(c.Request.Context(), a.db, a.storage, c.Param("id"), in, photo, adminPathsFrom(c).partnerPhotoPrefix())
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, place)
}

func (a *serverApp) setPartnerStatusAPI(c *gin.Context) {
	var body struct {
		Status string `json:"合作状态"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"提示": "请用 JSON 提交合作状态"})
		return
	}
	place, err := setPartnerStatus(c.Request.Context(), a.db, c.Param("id"), body.Status, adminPathsFrom(c).partnerPhotoPrefix())
	if err != nil {
		writeAPIError(c, err)
		return
	}
	c.JSON(http.StatusOK, place)
}

func readPartnerAPIBody(c *gin.Context) (partnerInput, []byte, error) {
	contentType := strings.ToLower(c.ContentType())
	if strings.Contains(contentType, "multipart/form-data") {
		return readPartnerForm(c)
	}
	var body struct {
		Number                string   `json:"序号"`
		Name                  string   `json:"名称"`
		PartnerType           string   `json:"合作类型"`
		City                  string   `json:"城市"`
		Address               string   `json:"地址"`
		ContactName           string   `json:"联系人"`
		ContactPhone          string   `json:"联系电话"`
		CooperationStatus     string   `json:"合作状态"`
		CooperationStartDate  string   `json:"合作开始日期"`
		Remark                string   `json:"备注"`
		SupportsHotelDelivery bool     `json:"是否支持送到酒店"`
		RowNote               string   `json:"列表说明"`
		ImageName             string   `json:"图片名"`
		ImageFocusY           any      `json:"图片竖直裁切"`
		Spots                 []string `json:"可选取景点"`
		PackageIDs            []string `json:"可约套餐编号"`
		Packages              []string `json:"可约套餐"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		return partnerInput{}, nil, errHint(http.StatusBadRequest, "请用 JSON 提交合作地点")
	}
	packages := body.PackageIDs
	if len(packages) == 0 {
		packages = body.Packages
	}
	return partnerInput{
		Number:                body.Number,
		Name:                  body.Name,
		PartnerType:           body.PartnerType,
		City:                  body.City,
		Address:               body.Address,
		ContactName:           body.ContactName,
		ContactPhone:          body.ContactPhone,
		CooperationStatus:     body.CooperationStatus,
		CooperationStartDate:  body.CooperationStartDate,
		Remark:                body.Remark,
		SupportsHotelDelivery: body.SupportsHotelDelivery,
		RowNote:               body.RowNote,
		ImageName:             body.ImageName,
		ImageFocusY:           stringifyFocus(body.ImageFocusY),
		SpotsText:             strings.Join(body.Spots, "\n"),
		PackageIDs:            packages,
	}, nil, nil
}

func stringifyFocus(value any) string {
	switch v := value.(type) {
	case nil:
		return ""
	case string:
		return v
	case float64:
		return strconv.FormatFloat(v, 'f', -1, 64)
	default:
		return ""
	}
}

func readPartnerForm(c *gin.Context) (partnerInput, []byte, error) {
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, maxPhotoBytes+64<<10)
	if strings.Contains(strings.ToLower(c.ContentType()), "multipart/form-data") {
		if err := c.Request.ParseMultipartForm(8 << 20); err != nil {
			return partnerInput{}, nil, errHint(http.StatusBadRequest, "照片请不要超过 8MB")
		}
	} else if err := c.Request.ParseForm(); err != nil {
		return partnerInput{}, nil, errHint(http.StatusBadRequest, "请填写合作地点")
	}
	in := partnerInput{
		Number:                strings.TrimSpace(c.PostForm("序号")),
		Name:                  strings.TrimSpace(c.PostForm("名称")),
		PartnerType:           strings.TrimSpace(c.PostForm("合作类型")),
		City:                  strings.TrimSpace(c.PostForm("城市")),
		Address:               strings.TrimSpace(c.PostForm("地址")),
		ContactName:           strings.TrimSpace(c.PostForm("联系人")),
		ContactPhone:          strings.TrimSpace(c.PostForm("联系电话")),
		CooperationStatus:     strings.TrimSpace(c.PostForm("合作状态")),
		CooperationStartDate:  strings.TrimSpace(c.PostForm("合作开始日期")),
		Remark:                strings.TrimSpace(c.PostForm("备注")),
		SupportsHotelDelivery: c.PostForm("是否支持送到酒店") == "1" || c.PostForm("是否支持送到酒店") == "支持",
		RowNote:               strings.TrimSpace(c.PostForm("列表说明")),
		ImageName:             strings.TrimSpace(c.PostForm("图片名")),
		ImageFocusY:           strings.TrimSpace(c.PostForm("图片竖直裁切")),
		SpotsText:             c.PostForm("可选取景点"),
		PackageIDs:            c.PostFormArray("可约套餐"),
	}
	photo, err := readOptionalPhoto(c)
	if err != nil {
		return partnerInput{}, nil, err
	}
	return in, photo, nil
}

func readOptionalPhoto(c *gin.Context) ([]byte, error) {
	file, _, err := c.Request.FormFile("照片")
	if err != nil {
		return nil, nil
	}
	defer file.Close()
	data, err := io.ReadAll(io.LimitReader(file, maxPhotoBytes+1))
	if err != nil {
		return nil, err
	}
	if len(data) == 0 {
		return nil, nil
	}
	if len(data) > maxPhotoBytes {
		return nil, errHint(http.StatusBadRequest, "照片请不要超过 8MB")
	}
	if _, ok := imageExt(data); !ok {
		return nil, errHint(http.StatusBadRequest, "照片请用 JPG、PNG 或 WEBP")
	}
	return data, nil
}

func (a *serverApp) createPartnerPage(c *gin.Context) {
	in, photo, err := readPartnerForm(c)
	if err != nil {
		hint, status := explainAdmin(err)
		a.renderPartnerForm(c, "", draftFromInput(in), hint, status)
		return
	}
	place, err := createPartnerPlace(c.Request.Context(), a.db, a.storage, in, photo, adminPathsFrom(c).partnerPhotoPrefix())
	if err != nil {
		hint, status := explainAdmin(err)
		a.renderPartnerForm(c, "", draftFromInput(in), hint, status)
		return
	}
	c.Redirect(http.StatusSeeOther, adminPathsFrom(c).partnerURL(place.ID))
}

func (a *serverApp) updatePartnerPage(c *gin.Context) {
	id := c.Param("id")
	in, photo, err := readPartnerForm(c)
	if err != nil {
		hint, status := explainAdmin(err)
		a.renderPartnerForm(c, id, draftFromInput(in), hint, status)
		return
	}
	if _, err := updatePartnerPlace(c.Request.Context(), a.db, a.storage, id, in, photo, adminPathsFrom(c).partnerPhotoPrefix()); err != nil {
		hint, status := explainAdmin(err)
		a.renderPartnerForm(c, id, draftFromInput(in), hint, status)
		return
	}
	c.Redirect(http.StatusSeeOther, adminPathsFrom(c).partnerURL(id))
}

func (a *serverApp) setPartnerStatusPage(c *gin.Context) {
	id := c.Param("id")
	status := strings.TrimSpace(c.PostForm("合作状态"))
	if _, err := setPartnerStatus(c.Request.Context(), a.db, id, status, adminPathsFrom(c).partnerPhotoPrefix()); err != nil {
		hint, code := explainAdmin(err)
		a.renderPartnerForm(c, id, partnerDraft{}, hint, code)
		return
	}
	c.Redirect(http.StatusSeeOther, adminPathsFrom(c).partnerURL(id))
}

func draftFromInput(in partnerInput) partnerDraft {
	return partnerDraft{
		Number:                in.Number,
		Name:                  in.Name,
		PartnerType:           in.PartnerType,
		City:                  in.City,
		Address:               in.Address,
		ContactName:           in.ContactName,
		ContactPhone:          in.ContactPhone,
		CooperationStatus:     in.CooperationStatus,
		CooperationStartDate:  in.CooperationStartDate,
		Remark:                in.Remark,
		RowNote:               in.RowNote,
		ImageName:             in.ImageName,
		ImageFocusY:           in.ImageFocusY,
		SpotsText:             in.SpotsText,
		SupportsHotelDelivery: in.SupportsHotelDelivery,
		PackageIDs:            in.PackageIDs,
	}
}
