# 豆包 U 盘系统（system）

一个 U 盘装三套系统 + 一个浏览器修复台，开机先进入**图标选择中心**（GRUB 主题菜单）：

| 序号 | 图标 | 系统 | 说明 |
|---|---|---|---|
| 1 | 企鹅 | Ubuntu Kylin 24.04 LTS | 内核 6.8、默认中文、UKUI 桌面、可持久化 |
| 2 | 安卓机器人 | Android（Android-x86 / Bliss OS） | 放了 ISO 才出现（条件：`/android/kernel`） |
| 3 | 扳手 | 修复台（浏览器版） | 开机直接进浏览器诊断台 |
| 4 | 循环箭头 | 试用（不保存） | 只读模式 |
| 5 | 盾牌 | 安全图形模式 | `nomodeset`，黑屏/花屏时用 |
| 6 | 企鹅 | 旧结构保底项 | 万一第 1 项起不来，用这项进桌面 |

## 仓库结构

```
index.html                                   下载中心（GitHub Pages 首页）
system/
├─ boot/grub/grub.cfg                        开机菜单（6 项）
├─ boot/grub/themes/doubao/                  菜单主题：theme.txt + 图标 + 高亮块
├─ repair/                                   浏览器修复台（index.html 单文件 + 采集脚本）
├─ scripts/
│   ├─ make-persist.sh                       建 casper-rw 持久化（含预写自启动钩子）
│   ├─ install-repair-mode.sh                装 Alt+Esc 热键、repair 命令、桌面图标
│   └─ install-apps.sh                       装 Edge + ClamAV/ClamTK + 桌面图标
├─ android/整合Android.ps1                    把 Android ISO 一键整合进 U 盘
└─ docs/系统说明.txt                          使用说明
```

## 为什么仓库里没有 ISO 和 Linux 镜像本体

- Linux 的 `minimal*.squashfs` 合计 3.63 GB，Android ISO 0.9~1.4 GB；
- GitHub 单文件上限 **100 MB**，Pages 站点上限 1 GB，所以大文件只能留在 U 盘本地，或走 Release 附件（单文件 ≤ 2 GB）。

## 装机步骤

1. U 盘做成 MBR + 单 FAT32 分区（Rufus），把 Ubuntu Kylin ISO 的文件树拷进去 → 放进 `kylin/`；
2. 把本仓库的 `system/boot/`、`system/repair/`、`system/scripts/` 覆盖到 U 盘对应位置；
3. 进 Linux 后：

```bash
sudo bash /cdrom/make-persist.sh          # 建持久化（8~15 分钟，U 盘慢）
sudo reboot
sudo bash /cdrom/install-repair-mode.sh   # Alt+Esc 热键 + 桌面图标
sudo bash /cdrom/install-apps.sh          # Edge + 杀毒 + 桌面图标
```

4. Android：下 Bliss OS 15/16 的 ISO，双击 `android\整合Android.ps1`，重启后菜单第 2 项自动出现。

## 热键

- 桌面 → 修复台：**Alt+Esc**（备用 `Ctrl+Alt+R`、桌面图标、终端 `repair`）
- 修复台 → 桌面：**Ctrl+Esc** 或右上角 ✕
- 注意：热键由 `install-repair-mode.sh` 写入，**没跑过这个脚本就没有热键**。
