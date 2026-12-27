#!/bin/bash
# 采集本机 Linux 信息，输出 system-report.txt（可在修复台的「系统读取」里导入，纯文本按原文显示）
out="$(dirname "$(readlink -f "$0")")/system-report.txt"
{
  echo "豆包修复系统 · Linux 本机报告"
  echo "采集时间：$(date '+%Y-%m-%d %H:%M:%S')"
  echo "主机名：$(hostname)    用户：$(whoami)"
  echo
  echo "== 发行版 =="
  ( . /etc/os-release 2>/dev/null; echo "$PRETTY_NAME  ($VERSION_CODENAME)" ) 2>/dev/null
  echo "内核：$(uname -srm)"
  echo "启动模式：$([ -d /sys/firmware/efi ] && echo UEFI || echo BIOS/Legacy)"
  echo "已运行：$(uptime -p 2>/dev/null)"
  echo
  echo "== 硬件 =="
  echo "CPU：$(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2 | sed 's/^ //')"
  echo "内存：$(free -h | awk 'NR==2{print $2" 总 / "$7" 可用"}')"
  echo
  echo "== 磁盘 =="
  lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINT,MODEL 2>/dev/null
  echo
  df -h -x tmpfs -x devtmpfs 2>/dev/null
  echo
  echo "== 网络 =="
  ip -br addr 2>/dev/null
  echo
  echo "网关：$(ip route | awk '/default/{print $3; exit}')"
  echo "DNS：$(systemd-resolve --status 2>/dev/null | awk '/DNS Servers/{getline; print $2}' | paste -sd' ')"
  echo "联网测试："
  for h in 223.5.5.5 1.1.1.1 www.baidu.com; do
    if ping -c1 -W2 "$h" >/dev/null 2>&1; then echo "  $h 通"; else echo "  $h 不通"; fi
  done
  echo
  echo "== 近期内核错误 =="
  dmesg -T --level=err,crit,alert,emerg 2>/dev/null | tail -n 20
  [ -n "$(dmesg -T --level=err,crit,alert,emerg 2>/dev/null)" ] || echo "  （无，或需要 root 才能读）"
} > "$out" 2>&1
echo "已生成：$out"
