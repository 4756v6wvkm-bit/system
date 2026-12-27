#!/bin/bash
# 在优麒麟 U 盘系统里安装：Microsoft Edge 浏览器 + 杀毒软件（ClamAV + ClamTK）
# 并自动在你的桌面放好两个图标（装完重启仍在）
# 用法（选「持久化启动」进桌面后）：sudo bash /cdrom/install-apps.sh
set -e

if [ "$(id -u)" -ne 0 ]; then echo "请用 sudo 运行：sudo bash $0"; exit 1; fi

SUDO_USER_NAME="${SUDO_USER:-ubuntu}"
USER_HOME=$(getent passwd "$SUDO_USER_NAME" | cut -d: -f6)
[ -d "$USER_HOME" ] || USER_HOME=/home/ubuntu

SELF=$(readlink -f "$0")
MNT=$(df -P "$SELF" | awk 'NR==2{print $6}')
echo "U 盘挂载点: $MNT"
echo "桌面用户: $SUDO_USER_NAME  ($USER_HOME)"

echo "--- 检查是否处于持久化模式 ---"
if ! grep -q "casper-rw" /proc/mounts; then
    echo "⚠ 当前不是持久化模式，现在装的软件重启后会全部丢失！"
    echo "  请先退出，按说明用「试用」启动后执行 sudo bash /cdrom/make-persist.sh，"
    echo "  重启并选择「持久化启动」，再回来跑本脚本。"
    read -r -p "仍要继续吗？(y/N) " a
    [ "$a" = y ] || [ "$a" = Y ] || exit 1
else
    echo "持久化已挂载，改动会被保存。"
fi

echo "--- 检查网络 ---"
if ! (ping -c1 -W3 223.5.5.5 >/dev/null 2>&1 || ping -c1 -W3 1.1.1.1 >/dev/null 2>&1); then
    echo "没有网络。请先插网线或连 Wi-Fi，再重新运行本脚本。"
    exit 1
fi
echo "网络正常。"

FREE=$(df -Pm / | awk 'NR==2{print $4}')
echo "系统可写空间: ${FREE} MB"
if [ "$FREE" -lt 1200 ]; then
    echo "⚠ 可写空间不足 1.2GB：Edge（约 450MB）+ 杀毒（约 600MB）可能装不下。"
    read -r -p "仍要继续吗？(y/N) " a
    [ "$a" = y ] || [ "$a" = Y ] || exit 1
fi

echo "=== 1/6 更新软件源 ==="
apt-get update

echo "=== 2/6 安装 Microsoft Edge ==="
DEB=$(ls "$MNT"/apps/microsoft-edge-stable_*.deb 2>/dev/null | head -n1)
if [ -n "$DEB" ]; then
    echo "使用本地安装包: $DEB"
    apt-get install -y "$DEB" || { dpkg -i "$DEB" || true; apt-get install -f -y; }
else
    echo "未找到本地包，改为在线下载安装"
    curl -L -o /tmp/edge.deb 'https://go.microsoft.com/fwlink?linkid=2149051'
    apt-get install -y /tmp/edge.deb
fi

echo "=== 3/6 安装杀毒（ClamAV 引擎 + ClamTK 图形界面）==="
apt-get install -y clamav clamtk || { apt-get install -y clamav; echo "ClamTK 安装失败（多为依赖问题），命令行仍可用 clamscan"; }

echo "=== 4/6 更新病毒库（约 300MB，视网速 3~10 分钟）==="
systemctl stop clamav-freshclam 2>/dev/null || true
freshclam || echo "病毒库更新未完成，稍后可手动执行：sudo freshclam"

echo "=== 5/6 在桌面放图标 ==="
DESK=$(sudo -u "$SUDO_USER_NAME" bash -lc 'xdg-user-dir DESKTOP' 2>/dev/null || true)
[ -n "$DESK" ] && [ "$DESK" != "$USER_HOME" ] || { [ -d "$USER_HOME/桌面" ] && DESK="$USER_HOME/桌面" || DESK="$USER_HOME/Desktop"; }
mkdir -p "$DESK"

cat > "$DESK/microsoft-edge.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Version=1.0
Name=Microsoft Edge
Name[zh_CN]=微软 Edge 浏览器
Comment=Browse the web
Comment[zh_CN]=微软官方浏览器
Exec=/usr/bin/microsoft-edge-stable %U
Icon=microsoft-edge
Terminal=false
Categories=Network;WebBrowser;
StartupNotify=true
EOF

cat > "$DESK/clamtk.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Version=1.0
Name=ClamTK
Name[zh_CN]=杀毒软件 ClamTK
Comment=Antivirus scanner
Comment[zh_CN]=扫描病毒（重点查 Windows 病毒与可疑文件）
Exec=clamtk
Icon=clamtk
Terminal=false
Categories=System;Security;
EOF

chown "$SUDO_USER_NAME":"$SUDO_USER_NAME" "$DESK"/*.desktop
chmod 755 "$DESK"/*.desktop
for f in "$DESK"/microsoft-edge.desktop "$DESK"/clamtk.desktop; do
    sudo -u "$SUDO_USER_NAME" gio set "$f" metadata::trusted true 2>/dev/null || true
done

# 同时放进应用菜单（保险）
cp -f "$DESK/microsoft-edge.desktop" /usr/share/applications/microsoft-edge-desktop-icon.desktop 2>/dev/null || true
update-desktop-database /usr/share/applications 2>/dev/null || true

echo "=== 6/6 安装「修复模式」（开机菜单第 ② 项：豆包修复系统） ==="
if [ -f "$MNT/install-repair-mode.sh" ]; then
    bash "$MNT/install-repair-mode.sh" || echo "修复模式没装成功，可单独执行：sudo bash /cdrom/install-repair-mode.sh"
else
    echo "U 盘上没有 install-repair-mode.sh，跳过这一步。"
fi

sync
echo
echo "=== 完成 ==="
echo "桌面图标：微软 Edge 浏览器、杀毒软件 ClamTK、豆包修复系统"
echo "命令：microsoft-edge  /  clamtk  /  clamscan -r --bell -i ~"
echo "现在装的软件在持久化模式下重启后仍然存在，桌面图标也会一直在。"
