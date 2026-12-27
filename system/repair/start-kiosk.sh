#!/bin/bash
# 手动启动修复台（在 U 盘系统里直接运行，不需要安装）
# 用法：在文件管理器里双击，或终端 bash /cdrom/repair/start-kiosk.sh

find_repair() {
    for d in /cdrom /media/*/* /media/* /mnt/* /run/media/*/*; do
        [ -f "$d/repair/index.html" ] && { echo "$d/repair"; return; }
    done
    for d in /cdrom /media/*/* /media/* /mnt/*; do
        [ -f "$d/index.html" ] && { echo "$d"; return; }
    done
}

R=$(find_repair)
if [ -z "$R" ]; then
    echo "没找到 index.html，请确认 U 盘已挂载（通常在 /cdrom）"
    exit 1
fi

URL="file://$R/index.html"
echo "打开：$URL"

for b in microsoft-edge-stable microsoft-edge google-chrome google-chrome-stable chromium chromium-browser brave-browser firefox; do
    command -v "$b" >/dev/null 2>&1 || continue
    echo "用浏览器: $b"
    case "$b" in
        firefox) exec "$b" --kiosk "$URL" ;;
        *)       exec "$b" --app="$URL" --start-maximized --window-position=0,0 \
                            --no-first-run --no-default-browser-check ;;
    esac
done
exec xdg-open "$URL"
