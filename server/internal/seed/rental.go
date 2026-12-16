package seed

import (
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
)

// sampleGarmentFile 是写进数据库、并放在 storage/clothing 下的文件名。
func sampleGarmentFile(garment SampleGarment) string {
	return garment.ID + strings.ToLower(filepath.Ext(garment.Photo))
}

// CopySampleGarmentPhotos 把示例衣服的照片拷到 storage/clothing。
// 目标文件已经在时不覆盖，避免启动时冲掉后来换过的照片。
// 数据库里对应的行如果已经被删掉，这里仍会把文件补上；没有行时页面不会引用它。
func CopySampleGarmentPhotos(file File, samplePath, storageDir string) error {
	sampleDir := filepath.Join(filepath.Dir(samplePath), "clothing")
	destDir := filepath.Join(storageDir, "clothing")
	if err := os.MkdirAll(destDir, 0o755); err != nil {
		return fmt.Errorf("建立衣服照片目录: %w", err)
	}
	for _, shop := range file.Shops {
		for _, garment := range shop.Garments {
			src := filepath.Join(sampleDir, garment.Photo)
			dst := filepath.Join(destDir, sampleGarmentFile(garment))
			if _, err := os.Stat(dst); err == nil {
				continue
			} else if !os.IsNotExist(err) {
				return fmt.Errorf("检查衣服照片 %s: %w", garment.Name, err)
			}
			if err := copyFile(src, dst); err != nil {
				return fmt.Errorf("复制衣服 %s 的照片: %w", garment.Name, err)
			}
		}
	}
	return nil
}

func copyFile(src, dst string) error {
	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer in.Close()
	out, err := os.OpenFile(dst, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0o644)
	if err != nil {
		return err
	}
	_, copyErr := io.Copy(out, in)
	closeErr := out.Close()
	if copyErr != nil {
		_ = os.Remove(dst)
		return copyErr
	}
	if closeErr != nil {
		_ = os.Remove(dst)
		return closeErr
	}
	return nil
}
