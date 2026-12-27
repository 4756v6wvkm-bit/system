# collect-windows.ps1 —— 采集本机 Windows 系统信息，生成 report.json
# 用法：双击同目录的 collect-windows.cmd（或右键本文件 →「使用 PowerShell 运行」）
# 不需要管理员权限，不改动系统任何设置，只读。

$ErrorActionPreference = 'SilentlyContinue'
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$outFile = Join-Path $dir 'report.json'

Write-Host "==============================================" -ForegroundColor Cyan
Write-Host "  豆包修复系统 · 本机信息采集（只读，不改任何设置）" -ForegroundColor Cyan
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host ""

function TryGet([scriptblock]$sb) {
    try { return (& $sb) } catch { return $null }
}

$out = [ordered]@{}
$out.collectedAt  = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
$out.computerName = $env:COMPUTERNAME
$out.user         = $env:USERNAME

Write-Host "[1/7] 读取操作系统…"
$os = TryGet { Get-CimInstance Win32_OperatingSystem }
if ($os) {
    $out.os = [ordered]@{
        caption     = $os.Caption
        version     = $os.Version
        build       = $os.BuildNumber
        arch        = $os.OSArchitecture
        installDate = if ($os.InstallDate) { $os.InstallDate.ToString('yyyy-MM-dd') } else { '' }
        lastBoot    = if ($os.LastBootUpTime) { $os.LastBootUpTime.ToString('yyyy-MM-dd HH:mm') } else { '' }
        locale      = (Get-Culture).DisplayName
        timezone    = (Get-TimeZone).DisplayName
    }
    if ($os.LastBootUpTime) {
        $out.uptimeMin = [math]::Round(((Get-Date) - $os.LastBootUpTime).TotalMinutes)
    }
    $out.memory = [ordered]@{
        totalGB = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
        freeGB  = [math]::Round($os.FreePhysicalMemory / 1MB, 1)
    }
}

Write-Host "[2/7] 读取固件与启动模式…"
$fwMode = ''
$fw = TryGet { (Get-ComputerInfo -Property BiosFirmwareType).BiosFirmwareType }
if ($fw) { $fwMode = [string]$fw }
if (-not $fwMode) {
    # 退路：看有没有 EFI 系统分区（GPT: System）
    $pt = TryGet { Get-CimInstance Win32_DiskPartition | Where-Object { $_.Type -like '*System*' } | Select-Object -First 1 }
    if ($pt -and $pt.Type -like 'GPT*') { $fwMode = 'UEFI' } elseif ($pt) { $fwMode = 'BIOS' }
}
$sbVal = $null
$sbKey = TryGet { Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' -Name UEFISecureBootEnabled }
if ($sbKey) { $sbVal = ([int]$sbKey.UEFISecureBootEnabled -eq 1) }
if ($fwMode -match 'Uefi') { $fwMode = 'UEFI' }
elseif ($fwMode -match 'Bios|Legacy') { $fwMode = 'BIOS' }

$board = TryGet { Get-CimInstance Win32_BaseBoard | Select-Object -First 1 }
$bios  = TryGet { Get-CimInstance Win32_BIOS | Select-Object -First 1 }
$out.firmware = [ordered]@{ mode = $fwMode; secureBoot = $sbVal }
$out.board = [ordered]@{
    name = if ($board) { ($board.Manufacturer + ' ' + $board.Product).Trim() } else { '' }
    bios = if ($bios) { ($bios.SMBIOSBIOSVersion + ' ' + $(if ($bios.ReleaseDate) { $bios.ReleaseDate.ToString('yyyy-MM-dd') } else { '' })).Trim() } else { '' }
}

Write-Host "[3/7] 读取 CPU…"
$cpu = TryGet { Get-CimInstance Win32_Processor | Select-Object -First 1 }
if ($cpu) {
    $out.cpu = [ordered]@{
        name    = $cpu.Name.Trim()
        cores   = $cpu.NumberOfCores
        threads = $cpu.NumberOfLogicalProcessors
    }
}

Write-Host "[4/7] 读取磁盘与分区…"
$vols = @()
foreach ($v in (TryGet { Get-CimInstance Win32_LogicalDisk | Where-Object { $_.DriveType -eq 3 } })) {
    $vols += [ordered]@{
        letter = $v.DeviceID.TrimEnd(':')
        label  = $v.VolumeName
        fs     = $v.FileSystem
        sizeGB = [math]::Round($v.Size / 1GB, 1)
        freeGB = [math]::Round($v.FreeSpace / 1GB, 1)
    }
}
$out.volumes = $vols

$disks = @()
foreach ($d in (TryGet { Get-CimInstance Win32_DiskDrive })) {
    $disks += [ordered]@{
        model  = $d.Model
        sizeGB = [math]::Round($d.Size / 1GB, 1)
        type   = $d.MediaType
        status = $d.Status
    }
}
$out.disks = $disks

Write-Host "[5/7] 读取网卡…"
$nets = @()
foreach ($n in (TryGet { Get-CimInstance Win32_NetworkAdapterConfiguration | Where-Object { $_.IPEnabled -eq $true } })) {
    $nets += [ordered]@{
        name    = $n.Description
        status  = 'IPEnabled'
        ipv4    = @($n.IPAddress | Where-Object { $_ -match '^\d+\.\d+\.\d+\.\d+$' })
        gateway = @($n.DefaultIPGateway)
        dns     = @($n.DNSServerSearchOrder)
    }
}
$out.net = $nets

Write-Host "[6/7] 检查驱动异常设备…"
$prob = @()
foreach ($p in (TryGet { Get-CimInstance Win32_PnPEntity | Where-Object { $_.ConfigManagerErrorCode -ne 0 -and $_.ConfigManagerErrorCode -ne $null -and $_.ConfigManagerErrorCode -ne 24 } })) {
    $prob += [ordered]@{
        name   = $p.Name
        code   = $p.ConfigManagerErrorCode
        status = $p.Status
    }
}
$out.problems = $prob

Write-Host "[7/7] 读取近期错误事件与更新…"
$errs = @()
$evts = TryGet {
    Get-WinEvent -FilterHashtable @{ LogName = 'System'; Level = 1, 2; StartTime = (Get-Date).AddDays(-3) } -MaxEvents 20
}
foreach ($e in $evts) {
    $msg = ''
    if ($e.Message) { $msg = ($e.Message -split "`r?`n")[0] }
    $errs += [ordered]@{
        time   = $e.TimeCreated.ToString('MM-dd HH:mm')
        source = $e.ProviderName
        id     = $e.Id
        msg    = $msg
    }
}
$out.errors = $errs

$hf = @()
foreach ($h in (TryGet { Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 12 })) {
    $hf += [ordered]@{
        id   = $h.HotFixID
        date = if ($h.InstalledOn) { $h.InstalledOn.ToString('yyyy-MM-dd') } else { '' }
    }
}
$out.hotfix = $hf

$json = $out | ConvertTo-Json -Depth 6
[System.IO.File]::WriteAllText($outFile, $json, (New-Object System.Text.UTF8Encoding($false)))

Write-Host ""
Write-Host "----------------------------------------------" -ForegroundColor Green
Write-Host " 已生成： $outFile" -ForegroundColor Green
Write-Host (" 体积： {0:N1} KB" -f ((Get-Item -LiteralPath $outFile).Length / 1KB)) -ForegroundColor Green
Write-Host " 下一步：回到修复系统页面 → 「系统读取」→ 选择这个 report.json" -ForegroundColor Green
Write-Host "----------------------------------------------" -ForegroundColor Green
Write-Host ""
Read-Host "按回车键关闭"
