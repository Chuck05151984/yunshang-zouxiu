#!/bin/bash
# 备份云裳走秀的数据库和衣服照片。
# 不读取、不保存运营账号和密码。

set -euo pipefail

db="/var/lib/yunshang-zouxiu/yunshang.sqlite"
storage="/var/lib/yunshang-zouxiu/storage"
stamp="$(date +%Y%m%d-%H%M%S)"
dest="/var/backups/yunshang-zouxiu/${stamp}"

if [[ ! -f "$db" ]]; then
  echo "找不到数据库：$db" >&2
  echo "请确认服务已经至少成功启动过一次。" >&2
  exit 1
fi
if [[ ! -d "$storage" ]]; then
  echo "找不到照片目录：$storage" >&2
  exit 1
fi
if ! command -v sqlite3 >/dev/null 2>&1; then
  echo "还没有安装 sqlite3。请先执行：sudo apt install -y sqlite3" >&2
  exit 1
fi

mkdir -p "$dest"
sqlite3 "$db" ".backup '${dest}/yunshang.sqlite'"
cp -a "$storage" "${dest}/storage"

echo "备份完成：$dest"
echo "数据库：$dest/yunshang.sqlite"
echo "衣服照片：$dest/storage/clothing/"
echo "请把整个 $dest 拷到另一台电脑或网盘。只留在这台服务器上，服务器坏了就一起丢。"
