// 云裳走秀服务端。启动、建立 SQLite、装入示例数据，并提供获取首页走秀造型。
package main

import (
	"database/sql"
	"fmt"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"strings"

	"github.com/Chuck05151984/yunshang-zouxiu/server/internal/seed"
	"github.com/Chuck05151984/yunshang-zouxiu/server/internal/store"
	"github.com/gin-gonic/gin"
)

func main() {
	log.SetFlags(0)
	samplePath, root, err := resolveSample()
	if err != nil {
		log.Fatal(err)
	}
	dbPath := resolveDB(root)
	storageDir, err := resolveStorage(root)
	if err != nil {
		log.Fatal(err)
	}
	for _, sub := range []string{"photos", "effects", "videos", "clothing", "delivery", "partners"} {
		if err := os.MkdirAll(filepath.Join(storageDir, sub), 0o755); err != nil {
			log.Fatal(err)
		}
	}

	db, err := store.Open(dbPath)
	if err != nil {
		log.Fatal(err)
	}
	defer db.Close()

	file, err := seed.Load(samplePath)
	if err != nil {
		log.Fatal(err)
	}
	written, err := seed.Apply(db, file)
	if err != nil {
		log.Fatal(err)
	}
	if err := seed.CopySampleGarmentPhotos(file, samplePath, storageDir); err != nil {
		log.Fatal(err)
	}
	buddyWritten, err := seedBuddyGroups(db)
	if err != nil {
		log.Fatal(err)
	}
	counts, err := countRows(db)
	if err != nil {
		log.Fatal(err)
	}
	log.Printf("数据库文件：%s", dbPath)
	log.Printf("衣服照片目录：%s", filepath.Join(storageDir, "clothing"))
	log.Printf("示例数据：%s", samplePath)
	log.Printf("库里现有：套餐 %d，可选加项 %d，造型 %d，造型项目 %d，合作地点 %d，景点 %d，地点可约套餐 %d，租赁店 %d，衣服 %d",
		counts.packages, counts.addOns, counts.looks, counts.lookItems, counts.partners, counts.spots, counts.links, counts.shops, counts.garments)
	if written.Total() == 0 {
		log.Printf("这一次没有新写入。已有的行保持原样，没有重复插入。")
	} else {
		log.Printf("这一次新写入：套餐 %d，可选加项 %d，造型 %d，造型项目 %d，合作地点 %d，景点 %d，地点可约套餐 %d，租赁店 %d，衣服 %d",
			written.Packages, written.AddOns, written.Looks, written.LookItems, written.Partners, written.PartnerSpots, written.PartnerPackages, written.Shops, written.Garments)
	}

	port := os.Getenv("PORT")
	if port == "" {
		port = "8080"
	}
	gin.SetMode(gin.ReleaseMode)
	auth := loadAdminCredentials()
	logAdminCredentials(auth)
	router := newRouterWithAuth(db, storageDir, auth)

	addr := "127.0.0.1:" + port
	log.Printf("服务已启动：http://%s/health", addr)
	log.Printf("获取首页走秀造型：http://%s%s", addr, homeLooksPath)
	log.Printf("隐私政策：http://%s/privacy/", addr)
	log.Printf("后台登录：http://%s/admin/login", addr)
	log.Printf("造型列表：http://%s/api/looks", addr)
	log.Printf("预约与排班：http://%s/admin/orders", addr)
	log.Printf("约拍拼团：http://%s/admin/buddy-groups", addr)
	log.Printf("合作地点：http://%s/admin/partners", addr)
	log.Printf("拼拍广场：http://%s/api/buddy-groups", addr)
	log.Printf("客人端合作地点：http://%s/api/partner-places", addr)
	if buddyWritten == 0 {
		log.Printf("示例拼拍团：库里已有拼团，没有重复插入。")
	} else {
		log.Printf("示例拼拍团：这一次新写入 %d 条。", buddyWritten)
	}
	if cfg := loadAliyunSMSConfig(); cfg.ready() {
		if cfg.Provider == aliyunSMSProviderDypns {
			log.Printf("短信验证码：已读取阿里云短信认证服务配置。")
		} else {
			log.Printf("短信验证码：已读取阿里云传统短信服务配置。")
		}
	} else {
		log.Printf("短信验证码：未配置阿里云短信，当前为安全测试模式。")
	}
	if loadAppleAuthConfig().ready() {
		log.Printf("苹果登录：已读取 Sign in with Apple 服务端配置。")
	} else {
		log.Printf("苹果登录：未配置撤销授权所需的环境变量，登录校验仍可用。")
	}
	if err := router.Run(addr); err != nil {
		log.Fatal(err)
	}
}

func newRouter(db *sql.DB) *gin.Engine {
	return newRouterAt(db, "")
}

func health(db *sql.DB) gin.HandlerFunc {
	return func(c *gin.Context) {
		if err := db.PingContext(c.Request.Context()); err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"状态": "数据库不可用"})
			return
		}
		c.JSON(http.StatusOK, gin.H{"状态": "运行中"})
	}
}

type rowCounts struct {
	packages  int
	addOns    int
	looks     int
	lookItems int
	partners  int
	spots     int
	links     int
	shops     int
	garments  int
}

func countRows(db *sql.DB) (rowCounts, error) {
	var counts rowCounts
	err := db.QueryRow(`SELECT
		(SELECT COUNT(*) FROM packages),
		(SELECT COUNT(*) FROM package_add_ons),
		(SELECT COUNT(*) FROM looks),
		(SELECT COUNT(*) FROM look_items),
		(SELECT COUNT(*) FROM partners),
		(SELECT COUNT(*) FROM partner_spots),
		(SELECT COUNT(*) FROM partner_packages),
		(SELECT COUNT(*) FROM rental_shops),
		(SELECT COUNT(*) FROM rental_garments)`).Scan(
		&counts.packages, &counts.addOns, &counts.looks, &counts.lookItems,
		&counts.partners, &counts.spots, &counts.links, &counts.shops, &counts.garments,
	)
	if err != nil {
		return rowCounts{}, fmt.Errorf("统计示例数据: %w", err)
	}
	return counts, nil
}

// resolveSample 找到示例文件，并返回它所在的 server 目录。
// 在 server 目录里启动时读 sample/sample.json；在仓库根目录启动时读 server/sample/sample.json。
func resolveSample() (string, string, error) {
	if given := os.Getenv("YUNSHANG_SAMPLE"); given != "" {
		abs, err := filepath.Abs(given)
		if err != nil {
			return "", "", err
		}
		return abs, rootBesideSample(abs), nil
	}
	cwd, err := os.Getwd()
	if err != nil {
		return "", "", err
	}
	candidates := []string{
		filepath.Join(cwd, "sample", "sample.json"),
		filepath.Join(cwd, "server", "sample", "sample.json"),
	}
	for _, candidate := range candidates {
		info, err := os.Stat(candidate)
		if err == nil && !info.IsDir() {
			return candidate, rootBesideSample(candidate), nil
		}
	}
	return "", "", fmt.Errorf("找不到示例数据。请在 server 目录执行 go run .，或设置 YUNSHANG_SAMPLE")
}

// 示例文件放在 sample 目录里时，数据库和 storage 放在它的上一级。
// 这样不会把目录建到文件系统根上。
func rootBesideSample(samplePath string) string {
	dir := filepath.Dir(samplePath)
	if filepath.Base(dir) == "sample" {
		return filepath.Dir(dir)
	}
	return dir
}

func resolveDB(root string) string {
	if given := os.Getenv("YUNSHANG_DB"); given != "" {
		abs, err := filepath.Abs(given)
		if err != nil {
			return given
		}
		return abs
	}
	return filepath.Join(root, "data", "yunshang.sqlite")
}

// resolveStorage 决定照片目录。正式服务器用 YUNSHANG_STORAGE 指到固定位置。
// 不设置时仍放在示例数据旁边的 storage，和原来的本机启动方式一样。
func resolveStorage(root string) (string, error) {
	if given := strings.TrimSpace(os.Getenv("YUNSHANG_STORAGE")); given != "" {
		abs, err := filepath.Abs(given)
		if err != nil {
			return "", err
		}
		return abs, nil
	}
	return filepath.Join(root, "storage"), nil
}
