豆包修复系统（浏览器版）· 说明
================================================

这个文件夹是 U 盘上的「第二套系统」。它不是另一个 Linux，而是一个
开机菜单里独立可选的“浏览器式修复台”：开机选它，系统连上网，
浏览器全屏打开，里面就是网络体检 + 系统读取 + 引导修复。

文件夹里有什么
--------------
index.html          修复台本体。纯 HTML/JS，不联网也能打开（联网才做体检）
collect-windows.cmd 双击 → 采集这台 Windows 的信息，生成 report.json
collect-windows.ps1 上面那个 .cmd 实际调用的脚本（只读，不改系统）
collect-linux.sh    在 Linux 里跑，生成 system-report.txt
start-kiosk.sh      在 Linux 里直接全屏打开修复台（不装任何东西）
README.txt          本文件


三种用法
--------
【A】在 U 盘 Linux 系统里（推荐，已随开机菜单做好）
    开机 → 选第 ② 项「豆包修复系统（浏览器版）」
    → 自动进桌面 → 自动全屏打开修复台。

    注意：第一次必须先做两件事（只需一次，之后就都有了）：
      1) 开机选「试用」→ 终端：sudo bash /cdrom/make-persist.sh → 重启
      2) 选「持久化启动」→ 终端：sudo bash /cdrom/install-apps.sh
         （装 Edge + 杀毒），再：sudo bash /cdrom/install-repair-mode.sh
         这两条也可以只跑 install-apps.sh，它会自动带上修复模式。

【B】就在这台 Windows 上
    双击 collect-windows.cmd → 生成 report.json
    双击 index.html（或 open-in-browser.cmd）→ 用 Edge 打开修复台
    → 「系统读取」里选中 report.json

【C】在任何一台能上网的电脑上
    把 index.html 拷出来，用浏览器打开就能做网络体检。单个文件，无依赖。


能干什么 / 不能干什么
--------------------
能：
  · 真去访问 5 个站点，判断“到底能不能上网、卡在哪”；
  · 读本机的系统版本、启动模式（UEFI/BIOS）、Secure Boot、磁盘剩余、
    网卡 IP/网关/DNS、驱动异常设备、近 3 天系统错误、已装更新；
  · 自动给结论（磁盘快满 / 没拿到 IP / 驱动异常 / 日志报错多）；
  · 给出可直接复制的修复命令（netsh 系、sfc/DISM、bcdboot 引导重建）；
  · 生成一份纯文本诊断报告，复制或存成 txt。

不能：
  · 浏览器里点一下就把系统修好——浏览器没有权限动系统文件；
    真正的修复仍然要在那个系统里执行命令（页面已经把命令给你排好序）；
  · 代替 WinPE 做分区/格式化/密码重置（那些要专门的 PE 工具）。


快捷键
------
Alt + Esc      在麒麟桌面里打开修复台（备用：Ctrl + Alt + R）
Ctrl + Esc     在修复台里关掉窗口，回到桌面（也可点右上角 ✕ 退出）
Alt + F4       窗口模式下关窗口（备用）
Ctrl + L       在浏览器里重新载入页面
