<#
  check-laptop.ps1 - pre-purchase test for ThinkPad T14 Gen 1 AMD (Ryzen 5 PRO 4650U)

  Run:  right-click run-windows.cmd > Run as administrator   (about 25 minutes)
  Options:  -ExpectRamGB 16   -StressSeconds 180   -SkipManual

  Every line prints the measured value and the expected value / range.
  PASS = fine   WARN = check it / negotiate   FAIL = do not buy as-is   INFO = note it
  A report (report-<date>.txt) and battery-report-<date>.html are saved next to this script.

  Kept ASCII-only on purpose: Windows PowerShell 5.1 misreads non-ASCII in files without a BOM.
#>
param([int]$ExpectRamGB = 16, [int]$StressSeconds = 180, [switch]$SkipManual)

$ErrorActionPreference = 'Continue'
$results = New-Object System.Collections.Generic.List[object]
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$stamp = Get-Date -Format 'yyyyMMdd-HHmm'

function Res([string]$Status, [string]$Test, $Value, [string]$Expected) {
    $results.Add([pscustomobject]@{ Status = $Status; Test = $Test; Value = "$Value"; Expected = $Expected })
    $color = @{ PASS = 'Green'; WARN = 'Yellow'; FAIL = 'Red'; INFO = 'Cyan'; SKIP = 'DarkGray' }[$Status]
    Write-Host ('[{0}] {1}: {2}' -f $Status, $Test, $Value) -ForegroundColor $color
    Write-Host ('       expected: {0}' -f $Expected) -ForegroundColor DarkGray
}
function PF($ok) { if ($ok) { 'PASS' } else { 'FAIL' } }
function PW($ok) { if ($ok) { 'PASS' } else { 'WARN' } }
function High($v, $pass, $warn) { if ($v -ge $pass) { 'PASS' } elseif ($v -ge $warn) { 'WARN' } else { 'FAIL' } }
function Low($v, $pass, $warn) { if ($v -le $pass) { 'PASS' } elseif ($v -le $warn) { 'WARN' } else { 'FAIL' } }
function Section($t) { Write-Host "`n=== $t ===" -ForegroundColor White }
function Wmi($class) { Get-CimInstance -Namespace root\wmi -ClassName $class -ErrorAction SilentlyContinue }
function Ask($Test, $Question, $Expected) {
    if ($SkipManual) { Res SKIP $Test 'skipped (-SkipManual)' $Expected; return }
    $a = Read-Host "$Question`n  [y = OK, n = problem, Enter = skip]"
    if ($a -match '^y') { Res PASS $Test 'OK (checked by you)' $Expected }
    elseif ($a -match '^n') { Res FAIL $Test (Read-Host '  What is wrong?') $Expected }
    else { Res SKIP $Test 'skipped' $Expected }
}
# Interactive hardware step: returns $true to run it, $false to skip.
function Step($msg) {
    if ($SkipManual) { return $false }
    $a = Read-Host "$msg`n  [Enter = go, s = skip]"
    return ($a -notmatch '^s')
}

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) {
    Write-Host 'NOT running as Administrator: battery, SSD health, BIOS, TPM, Secure Boot and disk speed need it.' -ForegroundColor Red
    Write-Host 'Close this window, right-click run-windows.cmd > Run as administrator.' -ForegroundColor Red
    [void](Read-Host 'Enter = continue anyway')
}

# ---------------------------------------------------------------------------
Section '1. Identity'
$csp = Get-CimInstance Win32_ComputerSystemProduct
$bios = Get-CimInstance Win32_BIOS
$mtm = "$($csp.Name)"
Res (PF ($mtm -match '^20U[DE]')) 'Machine type' "$mtm ($($csp.Version))" '20UD or 20UE = T14 Gen 1 AMD (20S0-20S3 = Intel T14)'
Res INFO 'Serial number' $bios.SerialNumber 'same on bottom sticker and on the bill. Warranty/history: pcsupport.lenovo.com/in/en/warrantylookup'
Res INFO 'BIOS version' ('{0} ({1:yyyy-MM-dd})' -f $bios.SMBIOSBIOSVersion, $bios.ReleaseDate) 'any; update to the newest from Lenovo after purchase'

# ---------------------------------------------------------------------------
Section '2. Physical checks (look and feel)'
Ask 'Serial match' 'Serial above = sticker under the laptop = serial on the bill?' 'all three identical'
Ask 'Body' 'No cracks at hinges, palm-rest corners, around ports, bottom cover; no missing or stripped screws?' 'no cracks, all screws present'
Ask 'Hinges' 'Lid opens smoothly, stays at any angle, no creak or wobble?' 'firm, no wobble'
Ask 'Battery swelling' 'Laptop sits flat (no rocking), touchpad not raised, bottom cover not bulging?' 'flat. A swollen battery is a FAIL (fire risk)'
Ask 'Charger' 'Charger is Lenovo USB-C and the label says 20V 3.25A (65W)?' '65 W Lenovo USB-C (45 W = 20V 2.25A works but charges slower)'
Ask 'Keyboard look' 'All keycaps and the red TrackPoint cap present, no sticky or liquid marks?' 'complete and clean'

# ---------------------------------------------------------------------------
Section '3. CPU, memory, BIOS, security'
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
$cs = Get-CimInstance Win32_ComputerSystem
Res (PF ($cpu.Name -match '4650U' -and $cpu.NumberOfCores -eq 6 -and $cpu.NumberOfLogicalProcessors -eq 12)) 'CPU' ('{0}, {1} cores / {2} threads' -f "$($cpu.Name)".Trim(), $cpu.NumberOfCores, $cpu.NumberOfLogicalProcessors) 'AMD Ryzen 5 PRO 4650U, 6 cores / 12 threads'
$gpu = (Get-CimInstance Win32_VideoController | Select-Object -ExpandProperty Name) -join ', '
Res (PW ($gpu -match 'Radeon')) 'Graphics' $gpu 'AMD Radeon Graphics (integrated)'
$virt = if ($cs.HypervisorPresent) { 'on (hypervisor running)' } elseif ($cpu.VirtualizationFirmwareEnabled) { 'enabled' } else { 'DISABLED' }
Res (PW ($virt -ne 'DISABLED')) 'Virtualization (AMD-V)' $virt 'enabled (needed for KVM/VMs). If off: BIOS (F1) > Security > Virtualization > AMD-V = On'

$mods = @(Get-CimInstance Win32_PhysicalMemory)
$slots = (Get-CimInstance Win32_PhysicalMemoryArray | Measure-Object MemoryDevices -Sum).Sum
$totGB = [math]::Round(($mods | Measure-Object Capacity -Sum).Sum / 1GB)
$minMT = ($mods | Measure-Object ConfiguredClockSpeed -Minimum).Minimum
if (-not $minMT) { $minMT = ($mods | Measure-Object Speed -Minimum).Minimum }
$desc = ($mods | ForEach-Object { '{0} GB [{1}] {2}' -f ($_.Capacity / 1GB), $_.DeviceLocator, "$($_.PartNumber)".Trim() }) -join ' + '
Res (High $totGB $ExpectRamGB $ExpectRamGB) 'RAM total' "$totGB GB: $desc" "$ExpectRamGB GB as promised (max 24 GB with 8 GB soldered, 32 GB with 16 GB soldered)"
Res (High $minMT 3200 2400) 'RAM speed' "$minMT MT/s" '3200 MT/s (DDR4-3200). Lower = a slow stick in the slot drags everything down'
$layout = switch ($mods.Count) {
    1 { "1 of $slots used: $totGB GB soldered, SO-DIMM slot EMPTY. Runs single-channel; your 16 GB stick makes $($totGB + 16) GB dual-channel" }
    2 { "2 of $slots used: soldered + a stick in the slot. Swap the slot stick for your 16 GB: total = soldered + 16 GB" }
    default { "$($mods.Count) modules reported" }
}
Res INFO 'RAM layout' $layout 'best case: 16 GB soldered + empty slot (upgrade to 32 GB)'

$pw = Wmi Lenovo_BiosPasswordSettings
if ($null -eq $pw) { Res WARN 'BIOS passwords' 'could not read (need Administrator)' 'none set' }
else {
    $s = [int]$pw.PasswordState
    $set = @()
    if ($s -band 1) { $set += 'power-on' }
    if ($s -band 2) { $set += 'SUPERVISOR' }
    if ($s -band 60) { $set += 'hard-disk' }
    if ($s -band 64) { $set += 'system-management' }
    if ($s -band 128) { $set += 'BIOS certificate (company lock)' }
    if ($s -eq 0) { Res PASS 'BIOS passwords' 'none set' 'none set' }
    else { Res FAIL 'BIOS passwords' ("state $s = " + ($set -join ', ')) 'none set. A supervisor/certificate lock stops you enabling AMD-V or booting Linux - seller must remove it first' }
}
$abs = @(Wmi Lenovo_BiosSetting | ForEach-Object { "$($_.CurrentSetting)".Split(';')[0] } | Where-Object { $_ -match 'Computrace|Absolute' })
if ($abs.Count -eq 0) { Res INFO 'Anti-theft (Absolute/Computrace)' 'setting not found' 'Disable or Permanently Disable' }
foreach ($x in $abs) { Res (PW ($x -match 'Disable')) 'Anti-theft (Absolute/Computrace)' $x 'Disable / Permanently Disable. Enable = previous company may still track or lock it - ask seller' }

try { $tpm = Get-Tpm -ErrorAction Stop; Res (PW $tpm.TpmPresent) 'TPM 2.0 chip' $(if ($tpm.TpmPresent) { 'present' } else { 'not found' }) 'present (BIOS > Security > Security Chip)' }
catch { Res WARN 'TPM 2.0 chip' 'could not read (need Administrator)' 'present' }
try { $sb = Confirm-SecureBootUEFI -ErrorAction Stop; Res (PW $sb) 'Secure Boot' $(if ($sb) { 'on' } else { 'off' }) 'on (Ubuntu boots fine with it on)' }
catch { Res WARN 'Secure Boot' 'not readable: legacy/CSM boot mode or not Administrator' 'UEFI mode, Secure Boot on' }

$os = Get-CimInstance Win32_OperatingSystem
Res INFO 'Windows' ('{0}, build {1}, installed {2:yyyy-MM-dd}' -f $os.Caption, $os.BuildNumber, $os.InstallDate) 'Windows 10/11 Pro (a recent fresh install by the seller is normal)'
$lic = Get-CimInstance SoftwareLicensingProduct -Filter "ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f' AND PartialProductKey IS NOT NULL" -ErrorAction SilentlyContinue | Select-Object -First 1
Res (PW ($lic.LicenseStatus -eq 1)) 'Windows activated' $(if ($lic.LicenseStatus -eq 1) { 'yes' } else { 'NO' }) 'yes'
$oa3 = "$((Get-CimInstance SoftwareLicensingService -ErrorAction SilentlyContinue).OA3xOriginalProductKey)"
Res INFO 'Windows key in BIOS' $(if ($oa3.Length -ge 5) { 'yes (ends ' + $oa3.Substring($oa3.Length - 5) + ')' } else { 'none' }) 'yes on most original boards; none can mean a replaced motherboard'

# ---------------------------------------------------------------------------
Section '4. SSD'
$pd = Get-PhysicalDisk -ErrorAction SilentlyContinue | Where-Object { "$($_.BusType)" -in 'NVMe', '17' } | Select-Object -First 1
if (-not $pd) { Res FAIL 'SSD' 'no NVMe SSD found' 'NVMe M.2 SSD' }
else {
    Res INFO 'SSD model / size' ('{0}, {1} GB' -f $pd.FriendlyName, [math]::Round($pd.Size / 1e9)) 'what the seller promised (256 or 512 GB)'
    Res (PF ($pd.HealthStatus -eq 'Healthy')) 'SSD health flag' $pd.HealthStatus 'Healthy'
    $rc = $pd | Get-StorageReliabilityCounter -ErrorAction SilentlyContinue
    if ($rc -and $null -ne $rc.Wear) { Res (Low $rc.Wear 20 50) 'SSD wear (life used)' "$($rc.Wear) %" '0-20 % good, 21-50 % worn, >50 % replace soon' }
    else { Res WARN 'SSD wear (life used)' 'not reported here - the Ubuntu script reads it with smartctl' '0-20 %' }
    if ($rc.PowerOnHours) { Res (PW ($rc.PowerOnHours -le 15000)) 'SSD power-on hours' $rc.PowerOnHours 'under 15,000 h is normal for a 4-5 year old office laptop' }
    if ($null -ne $rc.ReadErrorsUncorrected) { Res (PF ($rc.ReadErrorsUncorrected -eq 0)) 'SSD uncorrected read errors' $rc.ReadErrorsUncorrected '0' }
    if ($rc.Temperature) { Res (Low $rc.Temperature 60 70) 'SSD temperature (idle)' "$($rc.Temperature) C" '30-60 C at idle' }
}
if ($admin) {
    Write-Host '  running disk read test (~30 s)...'
    $w = winsat disk -seq -read -drive c 2>&1 | Out-String
    if ($w -match 'Read\s+([\d\.,]+)\s*MB/s') {
        $mb = [double]($matches[1] -replace ',', '.')
        Res (High $mb 1200 600) 'SSD sequential read' ('{0:N0} MB/s' -f $mb) '1,200-3,500 MB/s (M.2 2242 PCIe x2 ~1,500-1,800; M.2 2280 PCIe x4 ~2,000-3,500)'
    }
    else { Res WARN 'SSD sequential read' 'winsat gave no result' '1,200+ MB/s' }
}

# ---------------------------------------------------------------------------
Section '5. Battery and charging'
$bsd = Wmi BatteryStaticData | Select-Object -First 1
$bfc = Wmi BatteryFullChargedCapacity | Select-Object -First 1
$bcc = Wmi BatteryCycleCount | Select-Object -First 1
if ($bsd -and $bfc -and $bsd.DesignedCapacity -gt 0) {
    $design = [int]$bsd.DesignedCapacity; $full = [int]$bfc.FullChargedCapacity
    $health = [math]::Round(100 * $full / $design, 1)
    Res (High $health 80 70) 'Battery health' "$health % ($full of $design mWh)" '80-100 % good, 70-80 % weak, under 70 % needs a new battery (negotiate)'
    Res (PW ($design -ge 47000 -and $design -le 53000)) 'Battery design capacity' "$design mWh, maker $($bsd.ManufactureName)" '~50,000 mWh (original 50 Wh). Far off = non-original battery'
    if ($bcc.CycleCount -gt 0) { Res (Low $bcc.CycleCount 500 1000) 'Battery cycles' $bcc.CycleCount '0-500 good, 500-1000 worn, over 1000 replace' }
    else { Res INFO 'Battery cycles' 'not reported here - see battery report / Ubuntu script' '0-500' }
}
else { Res WARN 'Battery health' 'could not read (need Administrator)' '80-100 %' }
$br = Join-Path $here "battery-report-$stamp.html"
powercfg /batteryreport /output "$br" | Out-Null
Res INFO 'Battery report' $br 'open later: Installed batteries, Battery capacity history'

function Batt { Wmi BatteryStatus | Select-Object -First 1 }
function Pct { (Get-CimInstance Win32_Battery | Select-Object -First 1).EstimatedChargeRemaining }
if (Step 'UNPLUG the charger, set screen to ~50% brightness, close other apps. Measures idle power for 30 s.') {
    Start-Sleep 30
    $b = Batt
    if ($b.PowerOnline) { Res SKIP 'Idle power draw' 'charger still plugged in' '3-9 W' }
    elseif ($b.DischargeRate -gt 0) {
        $wv = [math]::Round($b.DischargeRate / 1000, 1)
        Res (Low $wv 9 15) 'Idle power draw' "$wv W at $(Pct) % battery" '3-9 W idle at 50 % brightness. Higher = background task (Windows Update) or a fault - retest'
    }
    else { Res INFO 'Idle power draw' 'not reported' '3-9 W' }
}
foreach ($p in 'first USB-C port', 'second USB-C port') {
    if (Step "Plug the CHARGER into the $p (left side). Waits 10 s.") {
        Start-Sleep 10
        $b = Batt
        if ($b.PowerOnline) { Res PASS "Charging via $p" ('charger detected, charging at {0} W, battery {1} %' -f [math]::Round($b.ChargeRate / 1000, 1), (Pct)) 'detected. Below 80 % battery: 20-45 W with a 65 W charger. 0 W is OK if full or a charge limit is set' }
        else { Res FAIL "Charging via $p" 'charger NOT detected' 'detected on both USB-C ports' }
    }
}

# ---------------------------------------------------------------------------
Section '6. Screen, keyboard, camera, audio'
$res = $null; $panel = ''
$conn = Wmi WmiMonitorConnectionParams | Where-Object { $_.VideoOutputTechnology -eq 2147483648 } | Select-Object -First 1
if ($conn) {
    $inst = $conn.InstanceName
    $m = (Wmi WmiMonitorListedSupportedSourceModes | Where-Object InstanceName -eq $inst).MonitorSourceModes |
        Sort-Object { [int]$_.HorizontalActivePixels * [int]$_.VerticalActivePixels } -Descending | Select-Object -First 1
    if ($m) { $res = '{0}x{1}' -f $m.HorizontalActivePixels, $m.VerticalActivePixels }
    $key = 'HKLM:\SYSTEM\CurrentControlSet\Enum\' + ($inst -replace '_\d+$', '') + '\Device Parameters'
    $edid = (Get-ItemProperty $key -ErrorAction SilentlyContinue).EDID
    if ($edid) { $panel = ([regex]::Matches([Text.Encoding]::ASCII.GetString($edid), '[A-Z0-9][A-Z0-9.\-]{5,}') | ForEach-Object Value) -join ' ' }
}
if (-not $res) { $vc = Get-CimInstance Win32_VideoController | Select-Object -First 1; $res = '{0}x{1}' -f $vc.CurrentHorizontalResolution, $vc.CurrentVerticalResolution }
$g = if ($res -eq '1920x1080') { 'PASS' } elseif ($res -like '1366x*') { 'FAIL' } else { 'WARN' }
Res $g 'Screen resolution' $res '1920x1080 IPS. 1366x768 = cheap TN panel (220 nits, poor viewing angles) - avoid'
Res INFO 'Panel part number' $(if ($panel) { $panel } else { 'not found' }) 'search "<part number> nits": 250 nits normal, 400 nits low-power panel is better'
$touch = @(Get-PnpDevice -PresentOnly -Class HIDClass -ErrorAction SilentlyContinue | Where-Object FriendlyName -match 'touch screen')
Res INFO 'Touch screen' $(if ($touch) { 'yes' } else { 'no' }) 'either is fine'

if (-not $SkipManual) {
    Write-Host 'Full-screen colours next: black, white, red, green, blue, grey. Click or press a key for the next one.'
    Write-Host 'Look for: dead/stuck dots, lines, white blotches (pressure marks), yellow patches, light leaking at the edges on black.'
    [void](Read-Host 'Enter to start')
    Add-Type -AssemblyName System.Windows.Forms
    $script:ci = 0
    $script:colors = 'Black', 'White', 'Red', 'Lime', 'Blue', 'Gray'
    $script:form = New-Object Windows.Forms.Form
    $script:form.FormBorderStyle = 'None'; $script:form.WindowState = 'Maximized'; $script:form.TopMost = $true
    $script:form.KeyPreview = $true; $script:form.BackColor = 'Black'
    $next = { $script:ci++; if ($script:ci -ge $script:colors.Count) { $script:form.Close() } else { $script:form.BackColor = $script:colors[$script:ci] } }
    $script:form.Add_KeyDown($next); $script:form.Add_MouseClick($next)
    [void]$script:form.ShowDialog()
}
Ask 'Screen defects' 'No dead/stuck pixels, lines, pressure marks or big backlight bleed?' 'none (one stuck pixel at the edge is negotiable)'
Ask 'Brightness' 'Fn+F5 / Fn+F6 change brightness smoothly; no flicker at the lowest level?' 'smooth, no flicker'

if (-not $SkipManual) { Start-Process notepad }
Ask 'Keyboard' 'In Notepad type every key row by row (Fn row, arrows, PgUp/PgDn too). All register once, none stick?' 'every key types once'
Ask 'TrackPoint + touchpad' 'Touchpad moves, clicks, 2-finger scrolls; TrackPoint moves; all 3 buttons above the touchpad click?' 'all work'
Ask 'Keyboard backlight' 'Fn+Space cycles the keyboard light (skip if your model has none)?' 'off / low / high'

$cam = @(Get-PnpDevice -PresentOnly -Class Camera, Image -ErrorAction SilentlyContinue | Where-Object Status -eq 'OK')
Res (PF ($cam.Count -ge 1)) 'Camera detected' $(if ($cam) { $cam.FriendlyName -join ', ' } else { 'none' }) '720p camera (some models also have an IR camera)'
if (-not $SkipManual) { Start-Process 'microsoft.windows.camera:' -ErrorAction SilentlyContinue }
Ask 'Camera picture' 'Slide the ThinkShutter open: clear picture, no lines?' 'clear 720p picture'

if (-not $SkipManual) {
    Write-Host '  Turn Windows volume to max - speaking now...'
    Add-Type -AssemblyName System.Speech
    $sp = New-Object System.Speech.Synthesis.SpeechSynthesizer
    $sp.Volume = 100
    $sp.Speak('Speaker test. One, two, three, four, five.')
}
Ask 'Speakers' 'Clear voice from both speakers at max volume, no crackle or buzz?' 'clear, both sides'
if (-not $SkipManual) { Start-Process 'ms-settings:sound' }
Ask 'Microphone' 'Sound settings > Input: talk - does the level bar move?' 'bar moves when you talk'
Ask 'Headphone jack' 'Earphones in the 3.5 mm jack: sound moves to them, both ears? (skip if none)' 'both ears'
$fp = @(Get-PnpDevice -PresentOnly -Class Biometric -ErrorAction SilentlyContinue)
Res INFO 'Fingerprint reader' $(if ($fp) { 'present' } else { 'none' }) 'optional on this model'

# ---------------------------------------------------------------------------
Section '7. Wi-Fi, Bluetooth, ports'
$wifi = Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.InterfaceDescription -match 'Wi-?Fi|Wireless|802\.11' } | Select-Object -First 1
Res (PF $wifi) 'Wi-Fi card' $(if ($wifi) { $wifi.InterfaceDescription } else { 'none' }) 'Intel Wi-Fi 6 AX200 (best on Linux), MediaTek MT7921 or Realtek RTL8852AE'
$nets = @(netsh wlan show networks | Select-String '^SSID \d+').Count
Res (PF ($nets -ge 1)) 'Wi-Fi scan' "$nets networks visible" '1 or more'
$ping = @(Test-Connection -ComputerName 1.1.1.1 -Count 4 -ErrorAction SilentlyContinue)
if ($ping) { Res PASS 'Internet' ('{0} ms average' -f [math]::Round(($ping | Measure-Object ResponseTime -Average).Average)) 'replies' }
else { Res WARN 'Internet' 'no reply - not connected?' 'connect to shop Wi-Fi or your phone hotspot, then rerun' }
$bt = @(Get-PnpDevice -PresentOnly -Class Bluetooth -ErrorAction SilentlyContinue | Where-Object Status -eq 'OK')
Res (PF ($bt.Count -ge 1)) 'Bluetooth' $(if ($bt) { 'working' } else { 'not found' }) 'Bluetooth 5.1 present'

$eth = Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.InterfaceDescription -match 'Ethernet|GbE' -and $_.InterfaceDescription -notmatch 'Wi-?Fi|Wireless' } | Select-Object -First 1
Res (PF $eth) 'Ethernet port' $(if ($eth) { $eth.InterfaceDescription } else { 'none' }) 'Realtek PCIe GbE (RTL8111EPV)'
if ($eth -and (Step 'Plug a LAN cable (from the shop router) into the Ethernet port. Waits 8 s.')) {
    Start-Sleep 8
    $e = Get-NetAdapter -Name $eth.Name
    Res (PF ($e.Status -eq 'Up')) 'Ethernet link' "$($e.Status) $($e.LinkSpeed)" 'Up, 1 Gbps'
}

function UsbDisk { @(Get-CimInstance Win32_DiskDrive -Filter "InterfaceType='USB'").Count -ge 1 }
foreach ($p in 'right USB-A port (next to the vent)', 'left USB-A port (next to HDMI)', 'first USB-C port (needs a USB-C drive or adapter)', 'second USB-C port (needs a USB-C drive or adapter)') {
    if (Step "Move the pen drive into the $p.") {
        $ok = $false
        foreach ($i in 1..10) { Start-Sleep 1; if (UsbDisk) { $ok = $true; break } }
        Res (PF $ok) "USB $p" $(if ($ok) { 'pen drive detected' } else { 'NOT detected' }) 'detected'
    }
}
Ask 'microSD reader' 'Insert a microSD card: does it show up in File Explorer? (skip if no card)' 'card appears'
function Monitors { @(Wmi WmiMonitorBasicDisplayParams | Where-Object Active).Count }
if (Step 'Connect a monitor/TV to HDMI and switch it on. Waits 8 s.') {
    Start-Sleep 8
    $n = Monitors
    Res (PF ($n -ge 2)) 'HDMI output' "$n displays active" '2 (laptop + monitor) and a picture on the monitor'
}

# ---------------------------------------------------------------------------
Section "8. CPU stress test ($StressSeconds s)"
if (Step 'Charger plugged in? Settings > System > Power > Power mode = Best performance? Starts full load on all threads.') {
    $base = [int]$cpu.MaxClockSpeed; if ($base -lt 1000) { $base = 2100 }
    $threads = [int]$cpu.NumberOfLogicalProcessors
    $load = @(); $samples = @(); $temps = @()
    try {
        foreach ($i in 1..$threads) { $load += Start-Process powershell -ArgumentList '-NoProfile', '-Command', 'while ($true) {}' -WindowStyle Hidden -PassThru }
        $t0 = Get-Date
        while (((Get-Date) - $t0).TotalSeconds -lt $StressSeconds) {
            $c = (Get-Counter '\Processor Information(_Total)\% Processor Performance', '\Processor(_Total)\% Processor Time' -SampleInterval 5 -MaxSamples 1 -ErrorAction Stop).CounterSamples
            $mhz = [math]::Round(($c | Where-Object Path -like '*processor performance').CookedValue / 100 * $base)
            $util = [math]::Round(($c | Where-Object Path -like '*processor time').CookedValue)
            $tz = Wmi MSAcpi_ThermalZoneTemperature | ForEach-Object { $_.CurrentTemperature / 10 - 273.15 } | Measure-Object -Maximum
            $temp = if ($tz.Count) { [math]::Round($tz.Maximum) } else { $null }
            if ($null -ne $temp) { $temps += $temp }
            $sec = [int]((Get-Date) - $t0).TotalSeconds
            $samples += [pscustomobject]@{ Sec = $sec; MHz = $mhz; Util = $util }
            Write-Host ('  {0,4} s   {1,5} MHz   load {2,3} %   temp {3}' -f $sec, $mhz, $util, $(if ($null -ne $temp) { "$temp C" } else { 'n/a' }))
        }
    }
    catch { Res SKIP 'CPU stress' "performance counters unavailable: $($_.Exception.Message)" 'English Windows needed for counters' }
    finally { $load | Stop-Process -Force -ErrorAction SilentlyContinue }
    if ($samples.Count -ge 4) {
        $tail = $samples | Select-Object -Last ([math]::Ceiling($samples.Count / 2))
        $sus = [math]::Round(($tail | Measure-Object MHz -Average).Average)
        $avgUtil = [math]::Round(($tail | Measure-Object Util -Average).Average)
        Res (High $sus 2600 2100) 'Sustained all-core clock' "$sus MHz (load $avgUtil %)" '2,600-3,600 MHz on charger, load ~100 %. Under 2,100 (base clock) = thermal throttling: old paste / dusty fan'
        if ($temps.Count) { $maxT = ($temps | Measure-Object -Maximum).Maximum; Res (Low $maxT 95 100) 'Max temperature (ACPI sensor)' "$maxT C" 'under 95 C (CPU limit 105 C)' }
        else { Res INFO 'Max temperature' 'sensor not exposed in Windows - the Ubuntu script reads the CPU sensor' 'under 95 C' }
    }
}
Ask 'Fan' 'During the test: fan got louder, warm air out of the right-side vent, no grinding or rattle?' 'smooth fan noise, warm air out'

# ---------------------------------------------------------------------------
Section '9. Crash and error history (last 30 days)'
$since = (Get-Date).AddDays(-30)
function Ev($h) { @(Get-WinEvent -FilterHashtable $h -ErrorAction SilentlyContinue) }
$whea = Ev @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WHEA-Logger'; StartTime = $since }
$bsod = Ev @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WER-SystemErrorReporting'; Id = 1001; StartTime = $since }
$kp41 = Ev @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Power'; Id = 41; StartTime = $since }
Res (PW ($whea.Count -eq 0)) 'Hardware errors (WHEA)' $(if ($whea) { "$($whea.Count), latest: " + ($whea[0].Message -split "`n")[0] } else { '0' }) '0. Any = CPU/RAM/PCIe errors (check again after the stress test)'
Res (PW ($bsod.Count -eq 0)) 'Blue screens' $bsod.Count '0'
Res (PW ($kp41.Count -le 2)) 'Unexpected shutdowns' $kp41.Count '0-2 (seller pulling the plug is normal). A fresh Windows install has no history'
$bad = @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.Status -in 'Error', 'Degraded' })
Res (PW ($bad.Count -eq 0)) 'Device Manager problems' $(if ($bad) { $bad.FriendlyName -join '; ' } else { 'none' }) 'none (a missing driver is fixable; a dead device is not)'

# ---------------------------------------------------------------------------
Section 'SUMMARY'
$fail = @($results | Where-Object Status -eq 'FAIL')
$warn = @($results | Where-Object Status -eq 'WARN')
$verdict = if ($fail.Count) { 'DO NOT BUY as-is: get the FAIL items fixed/replaced or walk away' } elseif ($warn.Count) { 'Probably OK: read every WARN and negotiate on them' } else { 'Looks good' }
Write-Host ('PASS {0}   WARN {1}   FAIL {2}   SKIP {3}' -f @($results | Where-Object Status -eq 'PASS').Count, $warn.Count, $fail.Count, @($results | Where-Object Status -eq 'SKIP').Count)
Write-Host "Verdict: $verdict" -ForegroundColor $(if ($fail.Count) { 'Red' } elseif ($warn.Count) { 'Yellow' } else { 'Green' })
$fail + $warn | ForEach-Object { Write-Host ("  [{0}] {1}: {2}" -f $_.Status, $_.Test, $_.Value) }

$text = @("ThinkPad T14 Gen 1 AMD check (Windows) - $(Get-Date)", "MTM $mtm   Serial $($bios.SerialNumber)", "Verdict: $verdict", '') +
    ($results | Format-Table Status, Test, Value, Expected -AutoSize -Wrap | Out-String -Width 220)
$out = Join-Path $here "report-$stamp.txt"
try { $text | Set-Content -Path $out -ErrorAction Stop }
catch { $out = Join-Path ([Environment]::GetFolderPath('Desktop')) "report-$stamp.txt"; $text | Set-Content -Path $out }
Write-Host "Report saved: $out"
