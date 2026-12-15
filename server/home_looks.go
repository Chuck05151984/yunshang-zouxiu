package main

import (
	"context"
	"database/sql"
	"log"
	"net/http"
	"strings"

	"github.com/gin-gonic/gin"
)

// 获取首页走秀造型。规范不写路径，这一步临时用这个地址。
const homeLooksPath = "/首页走秀造型"

// 首页分类。清制仍待确认，这里不加，也不把它当成可用分类。
// 「全部」表示不筛选。造型表里存的分类只有唐制、宋制、明制、仪式。
var homeLookCategories = map[string]bool{
	"全部": true,
	"唐制": true,
	"宋制": true,
	"明制": true,
	"仪式": true,
}

const homeLookCategoryHint = "分类只能是全部、唐制、宋制、明制、仪式"

// 返回字段用中文，和 /health 的「状态」一样。
// 包含项目数、起步价读造型表里已经有的列，不把清单价格加总。
// 模特图片是客户端资源名，例如 look-01，不是服务器文件路径。
type homeLook struct {
	Number        string `json:"编号"`
	Name          string `json:"名称"`
	Category      string `json:"分类"`
	ItemCount     int    `json:"包含项目数"`
	StartingPrice int    `json:"起步价"`
	ImageName     string `json:"模特图片"`
}

func homeLooks(db *sql.DB) gin.HandlerFunc {
	return func(c *gin.Context) {
		category := strings.TrimSpace(c.Query("分类"))
		if category == "" {
			category = "全部"
		}
		if !homeLookCategories[category] {
			c.JSON(http.StatusBadRequest, gin.H{"提示": homeLookCategoryHint})
			return
		}
		looks, err := listHomeLooks(c.Request.Context(), db, category)
		if err != nil {
			log.Printf("读取首页走秀造型失败: %v", err)
			c.JSON(http.StatusInternalServerError, gin.H{"提示": "暂时读不到首页走秀造型"})
			return
		}
		c.JSON(http.StatusOK, looks)
	}
}

func listHomeLooks(ctx context.Context, db *sql.DB, category string) ([]homeLook, error) {
	query := `SELECT number, name, category, item_count, starting_price_yuan, image_name FROM looks`
	var args []any
	if category != "全部" {
		query += ` WHERE category = ?`
		args = append(args, category)
	}
	query += ` ORDER BY number`
	rows, err := db.QueryContext(ctx, query, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	looks := make([]homeLook, 0)
	for rows.Next() {
		var look homeLook
		if err := rows.Scan(&look.Number, &look.Name, &look.Category, &look.ItemCount, &look.StartingPrice, &look.ImageName); err != nil {
			return nil, err
		}
		looks = append(looks, look)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	return looks, nil
}
