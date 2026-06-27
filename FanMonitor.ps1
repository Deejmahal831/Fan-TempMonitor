<#
    FanMonitor.ps1  -  Local fan & temperature dashboard (modern UI)
    ----------------------------------------------------------------
    Animated spinning fans (speed = real RPM), ring-gauge temperatures that
    change colour with heat and glow when hot, and PWM control bars.
    Sensors via LibreHardwareMonitorLib 0.9.6 (+ PawnIO), bundled in .\lib.

    Launch with "Fan Monitor (no console).vbs" (hidden console) or
    "Start Fan Monitor.cmd". Requires Administrator.
#>

# --- 0. Hide this PowerShell console window --------------------------------
try {
    $hide = Add-Type -Name WinHide -Namespace Native -PassThru -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("kernel32.dll")] public static extern System.IntPtr GetConsoleWindow();
[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool ShowWindow(System.IntPtr hWnd, int nCmdShow);
'@
    $null = $hide::ShowWindow($hide::GetConsoleWindow(), 0)
} catch {}

# --- 1. Elevate to Administrator -------------------------------------------
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -ArgumentList @(
        '-NoProfile','-ExecutionPolicy','Bypass','-WindowStyle','Hidden','-File',"`"$PSCommandPath`""
    )
    exit
}

$ErrorActionPreference = 'Stop'
$Root   = Split-Path -Parent $MyInvocation.MyCommand.Definition
$LibDir = Join-Path $Root 'lib'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# --- 2. Load sensor library (leaves-first) ---------------------------------
$dllOrder = @(
    'System.Runtime.CompilerServices.Unsafe','System.Buffers','System.Numerics.Vectors','System.Memory',
    'System.Security.Principal.Windows','System.Security.AccessControl','System.Threading.AccessControl',
    'System.Management','BlackSharp.Core','HidSharp','RAMSPDToolkit-NDD','DiskInfoToolkit','LibreHardwareMonitorLib'
)
$missing = @()
foreach ($n in $dllOrder) {
    $p = Join-Path $LibDir ($n + '.dll')
    if (Test-Path $p) { try { [System.Reflection.Assembly]::LoadFrom($p) | Out-Null } catch {} }
    elseif ($n -eq 'LibreHardwareMonitorLib') { $missing += $n }
}
if ($missing.Count -gt 0) {
    [System.Windows.Forms.MessageBox]::Show("Missing sensor library in:`n$LibDir","Fan Monitor",'OK','Error') | Out-Null
    exit 1
}

# --- 3. Open hardware monitor ----------------------------------------------
$computer = New-Object LibreHardwareMonitor.Hardware.Computer
$computer.IsMotherboardEnabled = $true
$computer.IsControllerEnabled  = $true
$computer.IsCpuEnabled         = $true
$computer.IsGpuEnabled         = $true
try { $computer.IsStorageEnabled = $true } catch {}
$computer.Open()

# Is the modern signed PawnIO driver present? (needed for motherboard fans + CPU
# temperature on PCs with Memory Integrity / the vulnerable-driver blocklist on)
function Test-PawnIO {
    if (Get-Service -Name 'PawnIO' -ErrorAction SilentlyContinue) { return $true }
    foreach ($d in @("$env:ProgramFiles\PawnIO","${env:ProgramFiles(x86)}\PawnIO","$env:SystemRoot\System32\PawnIOLib.dll")) {
        if (Test-Path $d) { return $true }
    }
    return $false
}
$script:pawnIO = Test-PawnIO

function Get-Components {
    $result = New-Object System.Collections.ArrayList
    foreach ($hw in $computer.Hardware) {
        $hw.Update(); foreach ($sub in $hw.SubHardware) { $sub.Update() }
        $temps=@(); $fans=@(); $controls=@()
        $collect = {
            param($node)
            foreach ($s in $node.Sensors) {
                switch ($s.SensorType.ToString()) {
                    'Temperature' { $script:_t += $s }
                    'Fan'         { $script:_f += $s }
                    'Control'     { $script:_c += $s }
                }
            }
        }
        $script:_t=@(); $script:_f=@(); $script:_c=@()
        & $collect $hw; foreach ($sub in $hw.SubHardware) { & $collect $sub }
        if ($script:_t.Count -or $script:_f.Count -or $script:_c.Count) {
            [void]$result.Add([PSCustomObject]@{
                Name=$hw.Name; Type=$hw.HardwareType.ToString();
                Temps=$script:_t; Fans=$script:_f; Controls=$script:_c
            })
        }
    }
    return $result
}

# --- 4. Shared drawing helpers + fonts -------------------------------------
$script:frame = 0
$script:deg   = [char]0x00B0
$script:fBig  = New-Object System.Drawing.Font("Segoe UI Semibold", 13)
$script:fRpm  = New-Object System.Drawing.Font("Consolas", 9, [System.Drawing.FontStyle]::Bold)
$script:fName = New-Object System.Drawing.Font("Segoe UI", 8)
$script:fHdr  = New-Object System.Drawing.Font("Segoe UI Semibold", 12)
$script:fSec  = New-Object System.Drawing.Font("Segoe UI Semibold", 8)

function Get-RoundRectPath($x,$y,$w,$h,$r) {
    $gp = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $gp.AddArc($x,$y,$d,$d,180,90)
    $gp.AddArc($x+$w-$d,$y,$d,$d,270,90)
    $gp.AddArc($x+$w-$d,$y+$h-$d,$d,$d,0,90)
    $gp.AddArc($x,$y+$h-$d,$d,$d,90,90)
    $gp.CloseFigure()
    return $gp
}
function Get-HeatColor([double]$t) {
    if ($t -le 0) { return [System.Drawing.Color]::FromArgb(90,100,115) }
    $f = [Math]::Max(0.0,[Math]::Min(1.0,($t-30.0)/60.0))
    if ($f -lt 0.5) { $k=$f*2.0;       $r=[int](90+$k*150); $g=200;               $b=[int](120-$k*45) }
    else            { $k=($f-0.5)*2.0; $r=240;              $g=[int](200-$k*135); $b=[int](75-$k*5) }
    return [System.Drawing.Color]::FromArgb($r,$g,$b)
}
function Get-FanColor([double]$t) {
    if ($t -le 0) { return [System.Drawing.Color]::FromArgb(80,205,220) }
    $f = [Math]::Max(0.0,[Math]::Min(1.0,($t-30.0)/60.0))
    if ($f -lt 0.5) { $k=$f*2.0;       $r=[int](80+$k*160); $g=[int](205-$k*5); $b=[int](220-$k*145) }
    else            { $k=($f-0.5)*2.0; $r=240;              $g=[int](200-$k*135); $b=[int](75-$k*5) }
    return [System.Drawing.Color]::FromArgb($r,$g,$b)
}
$ClrCard = [System.Drawing.Color]::FromArgb(30,33,41)
$ClrTile = [System.Drawing.Color]::FromArgb(36,40,50)

function New-Buffered([type]$t) {
    $c = New-Object $t
    $c.GetType().GetProperty('DoubleBuffered',[Reflection.BindingFlags]'Instance,NonPublic').SetValue($c,$true,$null)
    return $c
}

# --- Paint handlers --------------------------------------------------------
$script:fanPaint = {
    param($sender,$e)
    $g=$e.Graphics; $g.SmoothingMode='AntiAlias'; $g.TextRenderingHint='ClearTypeGridFit'
    $t=$sender.Tag
    $rpm=0.0; if ($null -ne $t.sensor.Value) { $rpm=[double]$t.sensor.Value }
    $heat=0.0; foreach ($ts in $t.compTemps) { if ($null -ne $ts.Value -and [double]$ts.Value -gt $heat) { $heat=[double]$ts.Value } }
    $w=$sender.Width; $h=$sender.Height
    $bgp=Get-RoundRectPath 0 0 ($w-1) ($h-1) 12
    $bb=New-Object System.Drawing.SolidBrush $ClrTile; $g.FillPath($bb,$bgp); $bb.Dispose(); $bgp.Dispose()
    $cx=$w/2.0; $cy=42.0; $R=22.0
    if ($rpm -gt 0) { $col=Get-FanColor $heat } else { $col=[System.Drawing.Color]::FromArgb(70,76,90) }
    if ($rpm -gt 0) {
        $gi=[int]([Math]::Min(110,$rpm/2500.0*110))
        $gb=New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb([int]($gi*0.45),$col.R,$col.G,$col.B))
        $g.FillEllipse($gb,[single]($cx-$R-6),[single]($cy-$R-6),[single](($R+6)*2),[single](($R+6)*2)); $gb.Dispose()
    }
    $rp=New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(58,64,78)), 2
    $g.DrawEllipse($rp,[single]($cx-$R-3),[single]($cy-$R-3),[single](($R+3)*2),[single](($R+3)*2)); $rp.Dispose()
    $st=$g.Save()
    $g.TranslateTransform([single]$cx,[single]$cy)
    if ($rpm -gt 0) { $ang=($script:frame*($rpm*0.02))%360; $g.RotateTransform([single]$ang) }
    $blade=New-Object System.Drawing.SolidBrush $col
    for ($i=0;$i -lt 6;$i++) { $g.FillEllipse($blade,-5,[single](-$R),10,[single]($R*0.92)); $g.RotateTransform(60) }
    $blade.Dispose(); $g.Restore($st)
    $hub=New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(18,20,26))
    $g.FillEllipse($hub,[single]($cx-7),[single]($cy-7),14,14); $hub.Dispose()
    $hp=New-Object System.Drawing.Pen $col,2; $g.DrawEllipse($hp,[single]($cx-7),[single]($cy-7),14,14); $hp.Dispose()
    $sf=New-Object System.Drawing.StringFormat; $sf.Alignment='Center'
    if ($rpm -gt 0) { $rtxt=("{0:0} RPM" -f $rpm); $rc=$col } else { $rtxt="0 RPM"; $rc=[System.Drawing.Color]::FromArgb(110,120,135) }
    $tb=New-Object System.Drawing.SolidBrush $rc
    $g.DrawString($rtxt,$script:fRpm,$tb,(New-Object System.Drawing.RectangleF(0,[single]($cy+$R+3),$w,16)),$sf); $tb.Dispose()
    $nb=New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(150,158,172))
    $g.DrawString($t.sensor.Name,$script:fName,$nb,(New-Object System.Drawing.RectangleF(0,[single]($cy+$R+19),$w,14)),$sf); $nb.Dispose(); $sf.Dispose()
}

$script:tempPaint = {
    param($sender,$e)
    $g=$e.Graphics; $g.SmoothingMode='AntiAlias'; $g.TextRenderingHint='ClearTypeGridFit'
    $t=$sender.Tag
    $val=$null; if ($null -ne $t.sensor.Value) { $val=[double]$t.sensor.Value }
    $w=$sender.Width; $h=$sender.Height
    $bgp=Get-RoundRectPath 0 0 ($w-1) ($h-1) 12
    $bb=New-Object System.Drawing.SolidBrush $ClrTile; $g.FillPath($bb,$bgp); $bb.Dispose(); $bgp.Dispose()
    $cx=$w/2.0; $cy=40.0; $R=26.0
    if ($null -ne $val) { $col=Get-HeatColor $val } else { $col=[System.Drawing.Color]::FromArgb(90,100,115) }
    if ($null -ne $val) { $frac=[Math]::Max(0.0,[Math]::Min(1.0,($val-20.0)/75.0)) } else { $frac=0.0 }
    if ($null -ne $val -and $val -ge 75) {
        $pulse=0.5+0.5*[Math]::Sin($script:frame*0.18)
        $ga=[int](35+55*$pulse)
        $gb=New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb($ga,$col.R,$col.G,$col.B))
        $g.FillEllipse($gb,[single]($cx-$R-7),[single]($cy-$R-7),[single](($R+7)*2),[single](($R+7)*2)); $gb.Dispose()
    }
    $bp=New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(52,58,70)), 6
    $g.DrawArc($bp,[single]($cx-$R),[single]($cy-$R),[single]($R*2),[single]($R*2),0,360); $bp.Dispose()
    if ($frac -gt 0) {
        $vp=New-Object System.Drawing.Pen $col,6; $vp.StartCap='Round'; $vp.EndCap='Round'
        $g.DrawArc($vp,[single]($cx-$R),[single]($cy-$R),[single]($R*2),[single]($R*2),-90,[single](360*$frac)); $vp.Dispose()
    }
    $sf=New-Object System.Drawing.StringFormat; $sf.Alignment='Center'; $sf.LineAlignment='Center'
    if ($null -ne $val) { $vt=("" + [int][Math]::Round($val) + $script:deg) } else { $vt="--" }
    $tb=New-Object System.Drawing.SolidBrush $col
    $g.DrawString($vt,$script:fBig,$tb,(New-Object System.Drawing.RectangleF([single]($cx-$R),[single]($cy-$R),[single]($R*2),[single]($R*2))),$sf); $tb.Dispose()
    $sf2=New-Object System.Drawing.StringFormat; $sf2.Alignment='Center'
    $nb=New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(150,158,172))
    $g.DrawString($t.sensor.Name,$script:fName,$nb,(New-Object System.Drawing.RectangleF(2,[single]($cy+$R+4),[single]($w-4),26)),$sf2); $nb.Dispose(); $sf2.Dispose(); $sf.Dispose()
}

$script:pwmPaint = {
    param($sender,$e)
    $g=$e.Graphics; $g.SmoothingMode='AntiAlias'; $g.TextRenderingHint='ClearTypeGridFit'
    $t=$sender.Tag
    $p=0.0; if ($null -ne $t.sensor.Value) { $p=[double]$t.sensor.Value }
    $w=$sender.Width; $h=$sender.Height
    $nb=New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(170,178,192))
    $g.DrawString($t.sensor.Name,$script:fName,$nb,2,1); $nb.Dispose()
    $sf=New-Object System.Drawing.StringFormat; $sf.Alignment='Far'
    $pb=New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(185,200,235))
    $g.DrawString(("{0:0}%" -f $p),$script:fName,$pb,(New-Object System.Drawing.RectangleF(0,1,[single]($w-2),14)),$sf); $pb.Dispose(); $sf.Dispose()
    $tk=Get-RoundRectPath 2 19 ($w-4) 8 4
    $tkb=New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(20,24,32)); $g.FillPath($tkb,$tk); $tkb.Dispose(); $tk.Dispose()
    $fw=[int](($w-4)*($p/100.0)); if ($fw -lt 2 -and $p -gt 0) { $fw=2 }
    if ($fw -gt 0) {
        $fp=Get-RoundRectPath 2 19 $fw 8 4
        $rect=New-Object System.Drawing.Rectangle(2,19,[Math]::Max(1,$fw),8)
        $lg=New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect,([System.Drawing.Color]::FromArgb(74,111,208)),([System.Drawing.Color]::FromArgb(111,155,255)),[System.Drawing.Drawing2D.LinearGradientMode]::Horizontal)
        $g.FillPath($lg,$fp); $lg.Dispose(); $fp.Dispose()
    }
}

# --- 5. Build the window ---------------------------------------------------
$form=New-Object System.Windows.Forms.Form
$form.Text="Fan & Temperature Monitor"
$form.Size=New-Object System.Drawing.Size(760, 820)
$form.StartPosition='CenterScreen'
$form.BackColor=[System.Drawing.Color]::FromArgb(20,22,28)
$form.Font=New-Object System.Drawing.Font("Segoe UI",9)
$form.MinimumSize=New-Object System.Drawing.Size(560,460)

$header=New-Object System.Windows.Forms.Label
$header.Text="   Fan & Temperature Monitor"
$header.Dock='Top'; $header.Height=50
$header.ForeColor=[System.Drawing.Color]::White
$header.BackColor=[System.Drawing.Color]::FromArgb(28,31,39)
$header.Font=New-Object System.Drawing.Font("Segoe UI Semibold",15)
$header.TextAlign='MiddleLeft'; $header.UseMnemonic=$false
$form.Controls.Add($header)

$status=New-Object System.Windows.Forms.Label
$status.Dock='Bottom'; $status.Height=28
$status.ForeColor=[System.Drawing.Color]::FromArgb(150,155,165)
$status.BackColor=[System.Drawing.Color]::FromArgb(28,31,39)
$status.TextAlign='MiddleLeft'; $status.Text="  Starting..."; $status.UseMnemonic=$false
$form.Controls.Add($status)

# Info banner: shown when CPU/motherboard sensors are blocked because PawnIO is missing
$banner=New-Object System.Windows.Forms.Panel
$banner.Dock='Top'; $banner.Height=0
$banner.BackColor=[System.Drawing.Color]::FromArgb(58,46,24)
$bannerLink=New-Object System.Windows.Forms.LinkLabel
$bannerLink.Dock='Fill'; $bannerLink.BackColor=[System.Drawing.Color]::FromArgb(58,46,24)
$bannerLink.ForeColor=[System.Drawing.Color]::FromArgb(255,222,150)
$bannerLink.Font=New-Object System.Drawing.Font("Segoe UI",9)
$bannerLink.Padding=New-Object System.Windows.Forms.Padding(12,8,12,8)
$bannerLink.LinkColor=[System.Drawing.Color]::FromArgb(140,200,255)
$bannerLink.ActiveLinkColor=[System.Drawing.Color]::White
$bannerTxt="CPU & motherboard sensors need the free, signed PawnIO driver (Windows Memory Integrity blocks the old one). Install it from pawnio.eu, then reopen this app. GPU readings work without it."
$bannerLink.Text=$bannerTxt
$bannerLink.UseCompatibleTextRendering=$true
$bi=$bannerTxt.IndexOf('pawnio.eu')
$bannerLink.LinkArea=New-Object System.Windows.Forms.LinkArea($bi,9)
$bannerLink.Add_LinkClicked({ Start-Process "https://pawnio.eu" })
$banner.Controls.Add($bannerLink)
$form.Controls.Add($banner)

$panel=New-Buffered ([System.Windows.Forms.FlowLayoutPanel])
$panel.Dock='Fill'; $panel.AutoScroll=$true
$panel.FlowDirection='TopDown'; $panel.WrapContents=$false
$panel.Padding=New-Object System.Windows.Forms.Padding(10)
$panel.BackColor=[System.Drawing.Color]::FromArgb(20,22,28)
$form.Controls.Add($panel); $panel.BringToFront()

$script:fanTiles=@(); $script:tempTiles=@(); $script:pwmTiles=@()

function Add-SectionLabel($parent,$text) {
    $l=New-Object System.Windows.Forms.Label
    $l.Text=$text; $l.AutoSize=$true; $l.Font=$script:fSec
    $l.ForeColor=[System.Drawing.Color]::FromArgb(120,128,142)
    $l.BackColor=$ClrCard; $l.Margin=New-Object System.Windows.Forms.Padding(4,8,0,2)
    $parent.Controls.Add($l)
}
function New-Tile($w,$h,$paint,$tag) {
    $t=New-Buffered ([System.Windows.Forms.Panel])
    $t.Width=$w; $t.Height=$h; $t.BackColor=$ClrCard
    $t.Margin=New-Object System.Windows.Forms.Padding(5,3,5,3)
    $t.Tag=$tag; $t.Add_Paint($paint)
    return $t
}

function Get-Icon($type) {
    switch ($type) {
        'Cpu'         { return [char]::ConvertFromUtf32(0x1F9E0) }   # brain
        'GpuAmd'      { return [char]::ConvertFromUtf32(0x1F3AE) }   # game pad
        'GpuNvidia'   { return [char]::ConvertFromUtf32(0x1F3AE) }
        'GpuIntel'    { return [char]::ConvertFromUtf32(0x1F3AE) }
        'Motherboard' { return [char]::ConvertFromUtf32(0x1F9E9) }   # puzzle
        'Storage'     { return [char]::ConvertFromUtf32(0x1F4BE) }   # floppy
        default       { return [char]::ConvertFromUtf32(0x1F527) }   # wrench
    }
}

function Build-Layout {
    $panel.SuspendLayout(); $panel.Controls.Clear()
    $script:fanTiles=@(); $script:tempTiles=@(); $script:pwmTiles=@()
    foreach ($comp in (Get-Components)) {
        $card=New-Buffered ([System.Windows.Forms.Panel])
        $card.AutoSize=$true; $card.AutoSizeMode='GrowAndShrink'
        $card.BackColor=$ClrCard; $card.Width=680
        $card.Margin=New-Object System.Windows.Forms.Padding(0,0,0,14)
        $card.Padding=New-Object System.Windows.Forms.Padding(12,8,12,12)
        $card.Add_Resize({ $gp=Get-RoundRectPath 0 0 $this.Width $this.Height 16; $this.Region=New-Object System.Drawing.Region($gp); $gp.Dispose() })

        $col=New-Object System.Windows.Forms.FlowLayoutPanel
        $col.FlowDirection='TopDown'; $col.WrapContents=$false; $col.AutoSize=$true; $col.Width=656; $col.BackColor=$ClrCard
        $card.Controls.Add($col)

        $title=New-Object System.Windows.Forms.Label
        $title.Text="$($comp.Name)"
        $title.AutoSize=$true; $title.Font=$script:fHdr; $title.UseMnemonic=$false
        $title.ForeColor=[System.Drawing.Color]::FromArgb(225,230,240); $title.BackColor=$ClrCard
        $title.Margin=New-Object System.Windows.Forms.Padding(2,0,0,2)
        $col.Controls.Add($title)
        $sub=New-Object System.Windows.Forms.Label
        $sub.Text=$comp.Type; $sub.AutoSize=$true; $sub.Font=$script:fName; $sub.UseMnemonic=$false
        $sub.ForeColor=[System.Drawing.Color]::FromArgb(110,160,210); $sub.BackColor=$ClrCard
        $sub.Margin=New-Object System.Windows.Forms.Padding(4,0,0,2)
        $col.Controls.Add($sub)

        if ($comp.Temps.Count) {
            Add-SectionLabel $col "TEMPERATURES"
            $tf=New-Object System.Windows.Forms.FlowLayoutPanel
            $tf.AutoSize=$true; $tf.WrapContents=$true; $tf.MaximumSize=New-Object System.Drawing.Size(656,0); $tf.BackColor=$ClrCard
            foreach ($s in $comp.Temps) {
                $tile=New-Tile 96 102 $script:tempPaint @{ sensor=$s }
                $tf.Controls.Add($tile); $script:tempTiles+=$tile
            }
            $col.Controls.Add($tf)
        }
        if ($comp.Fans.Count) {
            Add-SectionLabel $col "FANS"
            $ff=New-Object System.Windows.Forms.FlowLayoutPanel
            $ff.AutoSize=$true; $ff.WrapContents=$true; $ff.MaximumSize=New-Object System.Drawing.Size(656,0); $ff.BackColor=$ClrCard
            foreach ($s in $comp.Fans) {
                $tile=New-Tile 96 112 $script:fanPaint @{ sensor=$s; compTemps=$comp.Temps }
                $ff.Controls.Add($tile); $script:fanTiles+=$tile
            }
            $col.Controls.Add($ff)
        }
        if ($comp.Controls.Count) {
            Add-SectionLabel $col "FAN CONTROL (PWM)"
            foreach ($s in $comp.Controls) {
                $tile=New-Tile 640 30 $script:pwmPaint @{ sensor=$s }
                $tile.Margin=New-Object System.Windows.Forms.Padding(4,1,4,1)
                $col.Controls.Add($tile); $script:pwmTiles+=$tile
            }
        }
        $panel.Controls.Add($card)
        $gp=Get-RoundRectPath 0 0 $card.Width $card.Height 16; $card.Region=New-Object System.Drawing.Region($gp); $gp.Dispose()
    }
    $panel.ResumeLayout()
}

function Update-Data {
    foreach ($hw in $computer.Hardware) { $hw.Update(); foreach ($sub in $hw.SubHardware) { $sub.Update() } }
    foreach ($t in $script:tempTiles) { $t.Invalidate() }
    foreach ($t in $script:pwmTiles)  { $t.Invalidate() }
    # status line
    $cpuMax=0.0; $spin=0
    foreach ($t in $script:tempTiles) {
        $s=$t.Tag.sensor
        if ($s.Identifier.ToString() -match '/(cpu|amdcpu|intelcpu)/' -and $null -ne $s.Value -and [double]$s.Value -gt $cpuMax) { $cpuMax=[double]$s.Value }
    }
    foreach ($t in $script:fanTiles) { if ($null -ne $t.Tag.sensor.Value -and [double]$t.Tag.sensor.Value -gt 0) { $spin++ } }
    # Show the PawnIO banner if CPU temperature can't be read and the driver is absent
    if ($cpuMax -le 0 -and -not $script:pawnIO) {
        if ($banner.Height -ne 52) { $banner.Height = 52 }
    } elseif ($banner.Height -ne 0) { $banner.Height = 0 }
    $stamp=(Get-Date).ToString('HH:mm:ss')
    $cpuTxt = if ($cpuMax -gt 0) { "  CPU max $([int][Math]::Round($cpuMax))$($script:deg)C" } else { "" }
    $status.Text = "  $([char]0x25CF) live  $stamp$cpuTxt   ·   $spin fan(s) spinning   ·   refresh 1s"
    $status.ForeColor = if ($cpuMax -ge 90) { [System.Drawing.Color]::FromArgb(255,150,120) } else { [System.Drawing.Color]::FromArgb(150,155,165) }
}

# --- 6. Run ----------------------------------------------------------------
Build-Layout
Update-Data

$render=New-Object System.Windows.Forms.Timer
$render.Interval=50
$render.Add_Tick({
    $script:frame++
    foreach ($t in $script:fanTiles) { $t.Invalidate() }
    if ($script:frame % 3 -eq 0) { foreach ($t in $script:tempTiles) { $t.Invalidate() } }
})
$render.Start()

$data=New-Object System.Windows.Forms.Timer
$data.Interval=1000
$data.Add_Tick({ try { Update-Data } catch { $status.Text="  Error: $($_.Exception.Message)" } })
$data.Start()

$form.Add_FormClosing({ $render.Stop(); $data.Stop(); try { $computer.Close() } catch {} })

[System.Windows.Forms.Application]::EnableVisualStyles()
[void]$form.ShowDialog()
