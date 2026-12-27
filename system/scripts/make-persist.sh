#!/bin/bash
# 为单分区 FAT32 优麒麟 U 盘创建持久化存储（casper-rw 文件，最大 4GB 受 FAT32 限制）
# 并顺手把「修复模式」的自启动项预先写进去 —— 这样重启后选第 2 项就能直接进修复台
# 用法：在 U 盘系统的终端里执行   sudo bash /cdrom/make-persist.sh
set -e

SIZE_MB=3800   # 3.8GB，留出余量避免触碰 FAT32 的 4GB 单文件上限

echo "=== 优麒麟 U 盘：创建持久化存储 ==="
if [ "$(id -u)" -ne 0 ]; then echo "请用 sudo 运行：sudo bash $0"; exit 1; fi

SELF=$(readlink -f "$0")
MNT=$(df -P "$SELF" | awk 'NR==2{print $6}')
echo "脚本所在介质挂载点: $MNT"

if [ -f "$MNT/casper-rw" ]; then
    echo "已存在 casper-rw："
    ls -lh "$MNT/casper-rw"
    echo "无需重复创建。若第 2 项还进不了修复台，请执行：sudo bash $MNT/install-repair-mode.sh"
    exit 0
fi

if touch "$MNT/.wtest" 2>/dev/null; then rm -f "$MNT/.wtest"; echo "介质当前可写。"
else
    echo "介质当前只读，尝试重新以读写方式挂载..."
    mount -o remount,rw "$MNT" || { echo "重新挂载失败，请手动执行：sudo mount -o remount,rw $MNT"; exit 1; }
    touch "$MNT/.wtest" && rm -f "$MNT/.wtest" && echo "已切换为可写。"
fi

FREE=$(df -Pm "$MNT" | awk 'NR==2{print $4}')
echo "可用空间: ${FREE} MB"
if [ "$FREE" -lt $((SIZE_MB + 200)) ]; then
    echo "空间不足，至少需要 $((SIZE_MB + 200)) MB"
    exit 1
fi

echo "① 正在创建 ${SIZE_MB}MB 持久化文件（约 3-6 分钟，请勿断电）..."
dd if=/dev/zero of="$MNT/casper-rw" bs=1M count=$SIZE_MB status=progress

echo "② 格式化为 ext4 并标记为 casper-rw ..."
mkfs.ext4 -F -L casper-rw "$MNT/casper-rw"

echo "③ 把「修复模式」的自启动项预先写进这个 ext4 ..."
BUILD=/mnt/.casper-rw-build
mkdir -p "$BUILD"
if mount -o loop "$MNT/casper-rw" "$BUILD" 2>/dev/null; then
    mkdir -p "$BUILD/usr/local/bin" \
             "$BUILD/etc/xdg/autostart" \
             "$BUILD/home/ubuntu/.config/autostart" \
             "$BUILD/home/ubuntu/Desktop" \
             "$BUILD/home/ubuntu/桌面"

    cat > "$BUILD/usr/local/bin/repair-launch.sh" <<'EOS'
#!/bin/bash
LOG=/tmp/repair-launch.log
say(){ echo "[$(date '+%H:%M:%S')] $*" >> "$LOG"; }
LOCK=/tmp/.repair-launch.lock
if [ -f "$LOCK" ] && kill -0 "$(cat "$LOCK" 2>/dev/null)" 2>/dev/null; then
    say "修复台已在运行，忽略本次启动"
    exit 0
fi
REPAIR=""
for d in /cdrom /media/*/* /media/* /mnt/* /run/media/*/*; do
    if [ -f "$d/repair/index.html" ]; then REPAIR="$d/repair"; break; fi
done
if [ -z "$REPAIR" ]; then
    say "找不到 repair/index.html，U 盘可能没挂载"
    command -v notify-send >/dev/null 2>&1 && notify-send "修复系统" "没找到 U 盘上的 repair 目录。"
    exit 1
fi
URL="file://$REPAIR/index.html"
echo $$ > "$LOCK"
say "页面: $URL"
for b in microsoft-edge-stable microsoft-edge google-chrome google-chrome-stable chromium chromium-browser firefox; do
    if command -v "$b" >/dev/null 2>&1; then
        say "用浏览器: $b"
        case "$b" in
            firefox) exec "$b" --kiosk "$URL" ;;
            *)       exec "$b" --app="$URL" --start-maximized --window-position=0,0 --no-first-run --no-default-browser-check ;;
        esac
    fi
done
say "没有找到浏览器，改用 xdg-open"
exec xdg-open "$URL"
EOS
    chmod 755 "$BUILD/usr/local/bin/repair-launch.sh"

    cat > "$BUILD/usr/local/bin/repair-mode.sh" <<'EOS'
#!/bin/bash
FORCE=0
[ "$1" = "--force" ] && FORCE=1
[ "$FORCE" = "1" ] || grep -q 'repairmode=1' /proc/cmdline || exit 0
echo "[$(date '+%H:%M:%S')] repair-mode 启动: $(cat /proc/cmdline)" >> /tmp/repair-launch.log
sleep 5
for i in $(seq 1 30); do
    if ping -c1 -W1 223.5.5.5 >/dev/null 2>&1 || ping -c1 -W1 1.1.1.1 >/dev/null 2>&1; then break; fi
    sleep 1
done
exec /usr/local/bin/repair-launch.sh
EOS
    chmod 755 "$BUILD/usr/local/bin/repair-mode.sh"

    cat > "$BUILD/etc/xdg/autostart/repair-mode.desktop" <<'EOS'
[Desktop Entry]
Type=Application
Name=修复模式自动启动
Comment=开机菜单选了「豆包修复系统」时自动打开修复台
Exec=/usr/local/bin/repair-mode.sh
Terminal=false
X-GNOME-Autostart-enabled=true
NoDisplay=true
EOS
    cp -f "$BUILD/etc/xdg/autostart/repair-mode.desktop" \
          "$BUILD/home/ubuntu/.config/autostart/repair-mode.desktop"

    for D in "$BUILD/home/ubuntu/Desktop" "$BUILD/home/ubuntu/桌面"; do
    cat > "$D/repair-console.desktop" <<'EOS'
[Desktop Entry]
Type=Application
Version=1.0
Name=豆包修复系统
Name[zh_CN]=豆包修复系统
Comment=Open the browser repair console
Comment[zh_CN]=在浏览器里打开网络/系统修复台
Exec=/usr/local/bin/repair-launch.sh
Icon=applications-system
Terminal=false
Categories=System;
EOS
    chmod 755 "$D/repair-console.desktop"
    done

    chown -R 1000:1000 "$BUILD/home/ubuntu" 2>/dev/null || true
    chmod 644 "$BUILD/etc/xdg/autostart/repair-mode.desktop"
    sync
    umount "$BUILD"
    echo "   已写入：自启动项 + 启动脚本 + 桌面图标（重启后选第 2 项即进修复台）"
else
    echo "   ⚠ 无法挂载 loop 设备，跳过预置（不影响持久化本身，重启后仍可手动执行 install-repair-mode.sh）"
fi
rmdir "$BUILD" 2>/dev/null || true

sync
echo
echo "=== 完成 ==="
ls -lh "$MNT/casper-rw"
echo
echo "下一步（重启后）："
echo "  · 选「1. 优麒麟 24.04 完整桌面」→ 联网后执行 sudo bash $MNT/install-apps.sh 装 Edge 和杀毒；"
echo "  · 选「2. 豆包修复系统」→ 直接全屏进修复台（此时可能只能用系统自带浏览器打开）。"
echo "  · 装的软件、改的设置都会保存在这个 casper-rw 里。"
