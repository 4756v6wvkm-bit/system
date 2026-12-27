#!/bin/bash
# 安装 / 修复「修复模式」：让开机菜单第 2 项自动进浏览器修复台，并在桌面加图标
# 用法（在优麒麟 U 盘系统里，持久化启动进桌面后）：
#     sudo bash /cdrom/install-repair-mode.sh
# 本脚本不需要联网，不需要装任何东西。
set -e

if [ "$(id -u)" -ne 0 ]; then echo "请用 sudo 运行：sudo bash $0"; exit 1; fi

TARGET_USER="${SUDO_USER:-ubuntu}"
USER_HOME=$(getent passwd "$TARGET_USER" | cut -d: -f6)
[ -d "$USER_HOME" ] || USER_HOME=/home/ubuntu

SELF=$(readlink -f "$0")
MNT=$(df -P "$SELF" | awk 'NR==2{print $6}')
echo "U 盘挂载点 : $MNT"
echo "桌面用户   : $TARGET_USER ($USER_HOME)"

if [ ! -f "$MNT/repair/index.html" ]; then
    echo "错误：找不到 $MNT/repair/index.html，U 盘上的 repair 文件夹不完整。"
    exit 1
fi
echo "修复台页面 : 找到 $MNT/repair/index.html"

install -d /usr/local/bin

# ---------- 1. 启动器：找 U 盘上的页面，挑一个能用浏览器全屏打开 ----------
cat > /usr/local/bin/repair-launch.sh <<'EOS'
#!/bin/bash
# 全屏打开 U 盘上的 repair/index.html
LOG=/tmp/repair-launch.log
say(){ echo "[$(date '+%H:%M:%S')] $*" >> "$LOG"; }

# 已经在修复台里再按热键：不要再开一个，直接忽略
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
    command -v notify-send >/dev/null 2>&1 && notify-send "修复系统" "没找到 U 盘上的 repair 目录，请确认 U 盘插好。"
    exit 1
fi
URL="file://$REPAIR/index.html"
echo $$ > "$LOCK"
say "页面: $URL"

for b in microsoft-edge-stable microsoft-edge google-chrome google-chrome-stable chromium chromium-browser brave-browser firefox; do
    if command -v "$b" >/dev/null 2>&1; then
        say "用浏览器: $b"
        case "$b" in
            firefox) exec "$b" --kiosk "$URL" ;;
            *)       exec "$b" --app="$URL" --start-maximized --window-position=0,0 --no-first-run --no-default-browser-check ;;
        esac
    fi
done

say "没有找到任何浏览器，改用 xdg-open"
command -v notify-send >/dev/null 2>&1 && notify-send "修复系统" "系统里还没有安装浏览器（Edge / Firefox），请先跑 install-apps.sh。日志：/tmp/repair-launch.log"
exec xdg-open "$URL"
EOS
chmod 755 /usr/local/bin/repair-launch.sh

# ---------- 2. 开机自检：只有内核命令行带 repairmode=1 才自动进修复台 ----------
cat > /usr/local/bin/repair-mode.sh <<'EOS'
#!/bin/bash
# --force 可强制打开（手动测试用）
FORCE=0
[ "$1" = "--force" ] && FORCE=1
[ "$FORCE" = "1" ] || grep -q 'repairmode=1' /proc/cmdline || exit 0
echo "[$(date '+%H:%M:%S')] repair-mode: 启动（cmdline=$(cat /proc/cmdline)）" >> /tmp/repair-launch.log
sleep 5
for i in $(seq 1 30); do
    if ping -c1 -W1 223.5.5.5 >/dev/null 2>&1 || ping -c1 -W1 1.1.1.1 >/dev/null 2>&1; then break; fi
    sleep 1
done
exec /usr/local/bin/repair-launch.sh
EOS
chmod 755 /usr/local/bin/repair-mode.sh

# ---------- 3. 自启动（两处都放：用户级 + 系统级，谁先读到都能起） ----------
AUTODIR="$USER_HOME/.config/autostart"
mkdir -p "$AUTODIR" /etc/xdg/autostart
cat > "$AUTODIR/repair-mode.desktop" <<'EOS'
[Desktop Entry]
Type=Application
Name=修复模式自动启动
Comment=开机菜单选了「豆包修复系统」时自动打开修复台
Exec=/usr/local/bin/repair-mode.sh
Terminal=false
X-GNOME-Autostart-enabled=true
NoDisplay=true
EOS
cp -f "$AUTODIR/repair-mode.desktop" /etc/xdg/autostart/repair-mode.desktop
chmod 644 /etc/xdg/autostart/repair-mode.desktop

# ---------- 4. 全局快捷键 Alt+Esc：在麒麟桌面里随时打开修复台 ----------
UID_=$(id -u "$TARGET_USER")
BUS="unix:path=/run/user/$UID_/bus"
gsu(){ sudo -u "$TARGET_USER" DBUS_SESSION_BUS_ADDRESS="$BUS" "$@"; }

HOTKEY_OK=""
for S in org.ukui.SettingsDaemon.plugins.media-keys org.gnome.settings-daemon.plugins.media-keys; do
    gsu gsettings list-schemas 2>/dev/null | grep -qx "$S" || continue
    case "$S" in
        org.ukui*) PFX=/org/ukui ;;
        *)         PFX=/org/gnome ;;
    esac
    D="$PFX/settings-daemon/plugins/media-keys/custom-keybindings"
    # 两条：custom0 = Alt+Esc（主键，你要的），custom1 = Ctrl+Alt+R（备用）
    gsu gsettings set "$S" custom-keybindings "['$D/custom0/', '$D/custom1/']" 2>/dev/null || true
    for i in 0 1; do
        gsu gsettings set "$S.custom-keybinding:$D/custom$i/" name '豆包修复系统' 2>/dev/null || true
        gsu gsettings set "$S.custom-keybinding:$D/custom$i/" command '/usr/local/bin/repair-launch.sh' 2>/dev/null || true
    done
    gsu gsettings set "$S.custom-keybinding:$D/custom0/" binding '<Alt>Escape' 2>/dev/null || true
    gsu gsettings set "$S.custom-keybinding:$D/custom1/" binding '<Control><Alt>r' 2>/dev/null || true
    if gsu gsettings get "$S.custom-keybinding:$D/custom0/" binding 2>/dev/null | grep -qi escape; then
        HOTKEY_OK="$S"
    fi
done

# 兜底：桌面环境的快捷键服务绑不上，就用 xbindkeys（X11 更底层，Alt+Esc 一定抓得到）
XBIND=""
    if ! command -v xbindkeys >/dev/null 2>&1; then
        apt-get install -y xbindkeys >/dev/null 2>&1 || { apt-get update >/dev/null 2>&1 && apt-get install -y xbindkeys >/dev/null 2>&1; } || true
    fi
    if command -v xbindkeys >/dev/null 2>&1; then
        cat > "$USER_HOME/.xbindkeysrc" <<'EOS'
# Alt+Esc 打开豆包修复台
"/usr/local/bin/repair-launch.sh"
    Alt + Escape

# 备用 Ctrl+Alt+R
"/usr/local/bin/repair-launch.sh"
    Control+Alt + r
EOS
        cat > "$AUTODIR/xbindkeys.desktop" <<'EOS'
[Desktop Entry]
Type=Application
Name=xbindkeys
Exec=xbindkeys
Terminal=false
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOS
        chown "$TARGET_USER":"$TARGET_USER" "$USER_HOME/.xbindkeysrc" "$AUTODIR/xbindkeys.desktop" 2>/dev/null || true
        sudo -u "$TARGET_USER" bash -lc 'pkill xbindkeys >/dev/null 2>&1; nohup xbindkeys >/dev/null 2>&1 &' >/dev/null 2>&1 || true
        XBIND="已启用（xbindkeys）"
    fi
ln -sf /usr/local/bin/repair-launch.sh /usr/local/bin/repair

# ---------- 5. 桌面图标（想手动打开时用） ----------
DESK=$(sudo -u "$TARGET_USER" bash -lc 'xdg-user-dir DESKTOP' 2>/dev/null || true)
[ -n "$DESK" ] && [ "$DESK" != "$USER_HOME" ] || { [ -d "$USER_HOME/桌面" ] && DESK="$USER_HOME/桌面" || DESK="$USER_HOME/Desktop"; }
mkdir -p "$DESK"
cat > "$DESK/repair-console.desktop" <<'EOS'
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
chmod 755 "$DESK/repair-console.desktop"
chown "$TARGET_USER":"$TARGET_USER" "$DESK/repair-console.desktop" 2>/dev/null || true
sudo -u "$TARGET_USER" gio set "$DESK/repair-console.desktop" metadata::trusted true 2>/dev/null || true
chown -R "$TARGET_USER":"$TARGET_USER" "$USER_HOME/.config" 2>/dev/null || true

# ---------- 6. 自检 ----------
echo
echo "=== 自检 ==="
echo -n "启动脚本       : "; [ -x /usr/local/bin/repair-launch.sh ] && echo "OK" || echo "缺失"
echo -n "自检脚本       : "; [ -x /usr/local/bin/repair-mode.sh ] && echo "OK" || echo "缺失"
echo -n "用户级自启动   : "; [ -f "$AUTODIR/repair-mode.desktop" ] && echo "OK ($AUTODIR)" || echo "缺失"
echo -n "系统级自启动   : "; [ -f /etc/xdg/autostart/repair-mode.desktop ] && echo "OK (/etc/xdg/autostart)" || echo "缺失"
echo -n "桌面图标       : "; [ -f "$DESK/repair-console.desktop" ] && echo "OK ($DESK)" || echo "缺失"
echo -n "快捷键 Alt+Esc : "
if [ -n "$HOTKEY_OK" ]; then echo "已绑定（$HOTKEY_OK）"; elif [ -n "$XBIND" ]; then echo "$XBIND"; else echo "没绑上，请手动在 设置→键盘→快捷键 加一条，命令填 /usr/local/bin/repair-launch.sh"; fi
B=""
for b in microsoft-edge-stable microsoft-edge firefox chromium google-chrome; do
    command -v "$b" >/dev/null 2>&1 && { B="$b"; break; }
done
echo -n "可用浏览器     : "; [ -n "$B" ] && echo "$B" || echo "无（请先跑 install-apps.sh 装 Edge）"
echo -n "本次内核参数   : "; grep -o 'repairmode=1' /proc/cmdline || echo "无（正常，只有选第 2 项启动才带）"
echo -n "持久化是否生效 : "; grep -q casper-rw /proc/mounts && echo "是" || echo "否（不是持久化启动，装了也会丢！）"
echo
echo "=== 完成 ==="
echo "· 桌面里随时开：按 Alt+Esc（备用 Ctrl+Alt+R；也可双击桌面「豆包修复系统」图标，或终端敲 repair）"
echo "· 修复台里退回桌面：Ctrl+Esc（或右上角 ✕ 退出）；窗口模式下 Alt+F4 也能关"
echo "· 现在想立刻试一下（不用重启）：sudo /usr/local/bin/repair-mode.sh --force"
echo "· 下次开机：菜单选 2 → 自动进修复台"
echo "· 快捷键想换成别的：设置 → 键盘 → 快捷键 → 自定义快捷键，命令填 /usr/local/bin/repair-launch.sh"
