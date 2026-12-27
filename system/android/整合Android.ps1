param(
    [string]$Iso = ""
)
# ============================================================
#  一键把 Android ISO 整合进 U 盘（F:）
#  用法：右键“使用 PowerShell 运行”，或：
#     powershell -ExecutionPolicy Bypass -File "F:\android\整合Android.ps1" -Iso "D:\bliss.iso"
#  不指定 -Iso 时，会自动在 D:\ E:\ 下载目录里找最大的 .iso
# ============================================================
$ErrorActionPreference = 'Stop'
$Dest = 'F:\android'

function Info($m) { Write-Host "[*] $m" -ForegroundColor Cyan }
function Ok($m)   { Write-Host "[OK] $m" -ForegroundColor Green }
function Bad($m)  { Write-Host "[!!] $m" -ForegroundColor Red }

if (-not (Test-Path 'F:\')) { Bad '找不到 F: 盘，请确认 U 盘插好（盘符必须是 F）'; exit 1 }
if (-not (Test-Path 'F:\boot\grub\grub.cfg')) { Bad 'F: 不像我们的启动盘（缺 boot\grub\grub.cfg）'; exit 1 }

if (-not $Iso) {
    Info '没指定 ISO，自动搜索…'
    $cands = @()
    foreach ($d in @('D:\', 'E:\', "$env:USERPROFILE\Downloads", "$env:USERPROFILE\Desktop", 'C:\Users\Public\Downloads')) {
        if (Test-Path $d) {
            $cands += Get-ChildItem -LiteralPath $d -Filter *.iso -File -ErrorAction SilentlyContinue
        }
    }
    $cands = $cands | Sort-Object Length -Descending
    if (-not $cands) { Bad '没找到任何 .iso，请把 Android 的 ISO 放到 D:\ 再运行'; exit 1 }
    $Iso = $cands[0].FullName
    Info "用这个：$Iso （$([math]::Round($cands[0].Length/1MB)) MB）"
}

if (-not (Test-Path -LiteralPath $Iso)) { Bad "ISO 不存在：$Iso"; exit 1 }

Info '挂载 ISO…'
$img = Mount-DiskImage -ImagePath $Iso -PassThru
Start-Sleep -Seconds 2
$vol = $img | Get-Volume
$letter = $vol.DriveLetter
if (-not $letter) { Dismount-DiskImage -ImagePath $Iso | Out-Null; Bad 'ISO 挂载后没有盘符'; exit 1 }
$src = "$($letter):\"
Info "ISO 内容目录：$src"
Get-ChildItem -LiteralPath $src | Select-Object Name, Length | Format-Table -AutoSize

# 判断是不是 Android 镜像
$hasKernel = (Test-Path "$src\kernel") -or (Test-Path "$src\KERNEL")
if (-not $hasKernel) {
    Dismount-DiskImage -ImagePath $Iso | Out-Null
    Bad '这个 ISO 里没有 kernel 文件，看起来不是 Android-x86 / Bliss OS 的 ISO'
    exit 1
}

New-Item -ItemType Directory -Force -Path $Dest | Out-Null
Info "复制到 $Dest （1~3 分钟，别拔 U 盘）…"
$r = robocopy $src $Dest /E /NFL /NDL /NJH /NJS /R:1 /W:1
Info "robocopy 退出码 $LASTEXITCODE （0~7 都算正常）"

Dismount-DiskImage -ImagePath $Iso | Out-Null
Ok 'ISO 已卸载'

# 结果核对
$need = @('kernel', 'initrd.img')
$miss = @()
foreach ($n in $need) { if (-not (Test-Path "$Dest\$n")) { $miss += $n } }
$sys = Get-ChildItem -LiteralPath $Dest -Filter 'system.*' -File -ErrorAction SilentlyContinue
if (-not $sys) { $miss += 'system.sfs / system.img' }

Write-Host ''
Write-Host '=== 核对 ===' -ForegroundColor Cyan
Get-ChildItem -LiteralPath $Dest -File | Select-Object Name, @{n = 'MB'; e = { [math]::Round($_.Length / 1MB, 1) } } | Format-Table -AutoSize

if ($miss.Count -eq 0) {
    Ok 'Android 已经就位！重启后在开机图标菜单里会出现第 2 项 Android'
    Write-Host '    提示：12 代酷睿 / UHD 730 显卡建议用 Bliss OS 15/16（内核 6.x）；' -ForegroundColor Yellow
    Write-Host '          Android-x86 9.0（内核 4.19）多半会黑屏。' -ForegroundColor Yellow
} else {
    Bad ("缺文件：" + ($miss -join ', '))
    Write-Host '    这个 ISO 的结构和 Android-x86 不太一样，把上面的文件列表发给我，我改启动参数。' -ForegroundColor Yellow
}
