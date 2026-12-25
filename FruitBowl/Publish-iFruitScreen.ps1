<#
.SYNOPSIS
  Runner-agnostic fallback publisher for iFruit Companion live flat portrait streaming.
.DESCRIPTION
  Captures a configurable portrait region of the game window (or desktop) and
  publishes JPEG frames into `Local\iFruitCompanionFrame` using the exact
  SharedFrameHeader protocol used by FruitBowl's `ifruit-companion.asi`.
  Use this only for runners without a native phone_companion.rs port (e.g.
  PengVIn / Vulkan); do NOT run it alongside a natively patched runner
  (Vodka, LarpMoreBetter, VIctory-Bogdy), as both would write the same mapping.
.EXAMPLE
  .\Publish-iFruitScreen.ps1 -PickCrop -WindowTitleContains "PengVIn"
  .\Publish-iFruitScreen.ps1 -Start
  .\Publish-iFruitScreen.ps1 -Stop
#>
param(
    [switch]$PickCrop,
    [switch]$Start,
    [switch]$Stop,
    [switch]$Run,
    [string]$Config = "$env:LOCALAPPDATA\AmericasLauncher\ifruit-screen-publisher.json"
)

$ErrorActionPreference = "Stop"
$pidFile = "$env:LOCALAPPDATA\AmericasLauncher\ifruit-screen-publisher.pid"

$defaultConfig = [ordered]@{
    WindowTitleContains = ""
    CropX = 0.72        # normalized within game client area (0..1)
    CropY = 0.18
    CropW = 0.22
    CropH = 0.64
    AbsoluteCrop = $false
    TargetW = 540
    TargetH = 960
    Fps = 30
    Quality = 70
}

function Load-Config {
    if (Test-Path $Config) {
        $data = Get-Content $Config -Raw | ConvertFrom-Json
        $cfg = [ordered]@{}
        foreach ($k in $defaultConfig.Keys) {
            $cfg[$k] = if ($data.PSObject.Properties.Name -contains $k) { $data.$k } else { $defaultConfig[$k] }
        }
        return $cfg
    }
    return $defaultConfig
}

function Save-Config($cfg) {
    $dir = Split-Path -Parent $Config
    New-Item -ItemType Directory -Force $dir | Out-Null
    $cfg | ConvertTo-Json -Depth 4 | Set-Content $Config -Encoding UTF8
}

Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms

function Get-GameClientRect([string]$titleMatch) {
    if ([string]::IsNullOrWhiteSpace($titleMatch)) { return $null }
    $found = [IntPtr]::Zero
    $cb = [Win32.Native+EnumProc]{
        param($h, $l)
        if ([Win32.Native]::IsWindowVisible($h)) {
            $sb = New-Object System.Text.StringBuilder 512
            [void][Win32.Native]::GetWindowText($h, $sb, $sb.Capacity)
            if ($sb.ToString() -like "*$titleMatch*") {
                $script:found = $h
                return $false
            }
        }
        return $true
    }
    $script:found = [IntPtr]::Zero
    [void][Win32.Native]::EnumWindows($cb, [IntPtr]::Zero)
    if ($script:found -eq [IntPtr]::Zero) { return $null }
    $r = New-Object Win32.Native+RECT
    [void][Win32.Native]::GetClientRect($script:found, [ref]$r)
    $pt = New-Object Win32.Native+POINT
    $pt.X = $r.Left; $pt.Y = $r.Top
    [void][Win32.Native]::ClientToScreen($script:found, [ref]$pt)
    return @{ X = $pt.X; Y = $pt.Y; W = ($r.Right - $r.Left); H = ($r.Bottom - $r.Top) }
}

if (-not ("Win32.Native" -as [type])) {
    Add-Type @'
using System;
using System.Runtime.InteropServices;
using System.Text;
namespace Win32 {
  public static class Native {
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int max);
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
    [DllImport("kernel32.dll", CharSet=CharSet.Ansi)] public static extern IntPtr CreateFileMappingA(IntPtr h, IntPtr a, uint p, uint hi, uint lo, string name);
    [DllImport("kernel32.dll")] public static extern IntPtr MapViewOfFile(IntPtr h, uint access, uint hi, uint lo, uint bytes);
    [DllImport("kernel32.dll")] public static extern bool UnmapViewOfFile(IntPtr p);
    [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
  }
}
'@
}

if ($PickCrop) {
    $cfg = Load-Config
    $form = New-Object System.Windows.Forms.Form
    $form.FormBorderStyle = 'None'
    $form.WindowState = 'Maximized'
    $form.TopMost = $true
    $form.BackColor = [System.Drawing.Color]::FromArgb(120, 0, 0, 0)
    $form.DoubleBuffered = $true
    $start = $null
    $rect = [System.Drawing.Rectangle]::Empty
    $form.Add_MouseDown({ param($s,$e) $script:start = $e.Location; $script:rect = [System.Drawing.Rectangle]::Empty; $s.Invalidate() })
    $form.Add_MouseMove({ param($s,$e) if ($script:start -ne $null) { $script:rect = [System.Drawing.Rectangle]::FromLTRB([Math]::Min($script:start.X,$e.X),[Math]::Min($script:start.Y,$e.Y),[Math]::Max($script:start.X,$e.X),[Math]::Max($script:start.Y,$e.Y)); $s.Invalidate() } })
    $form.Add_MouseUp({ param($s,$e) if ($script:start -ne $null -and $script:rect.Width -gt 16 -and $script:rect.Height -gt 16) { $s.DialogResult = 'OK'; $s.Close() } else { $s.DialogResult = 'Cancel'; $s.Close() } })
    $form.Add_KeyDown({ param($s,$e) if ($e.KeyCode -eq 'Escape') { $s.DialogResult = 'Cancel'; $s.Close() } })
    $form.Add_Paint({
        param($s,$e)
        if ($script:rect.Width -gt 0) {
            $g = $e.Graphics
            $g.DrawRectangle((New-Object System.Drawing.Pen([System.Drawing.Color]::Lime, 2)), $script:rect)
        }
        $e.Graphics.DrawString('Drag a rectangle around the in-game phone portrait, release to save (Esc to cancel)', (New-Object System.Drawing.Font('Segoe UI', 14)), [System.Drawing.Brushes]::White, 24, 24)
    })
    if ($form.ShowDialog() -eq 'OK') {
        $win = if ($cfg.WindowTitleContains) { Get-GameClientRect $cfg.WindowTitleContains } else { $null }
        if ($win -and -not $cfg.AbsoluteCrop) {
            $cfg.CropX = [Math]::Round(($rect.X - $win.X) / [double]$win.W, 4)
            $cfg.CropY = [Math]::Round(($rect.Y - $win.Y) / [double]$win.H, 4)
            $cfg.CropW = [Math]::Round($rect.Width / [double]$win.W, 4)
            $cfg.CropH = [Math]::Round($rect.Height / [double]$win.H, 4)
        } else {
            $cfg.AbsoluteCrop = $true
            $cfg.CropX = $rect.X; $cfg.CropY = $rect.Y; $cfg.CropW = $rect.Width; $cfg.CropH = $rect.Height
        }
        Save-Config $cfg
        Write-Host "Saved crop to $Config" -ForegroundColor Green
        $cfg | Format-List | Out-String | Write-Host
    } else {
        Write-Host "Crop selection canceled." -ForegroundColor Yellow
    }
    return
}

if ($Stop) {
    if (Test-Path $pidFile) {
        $p = Get-Content $pidFile | Select-Object -First 1
        try { Stop-Process -Id ([int]$p) -Force -ErrorAction Stop; Write-Host "Stopped screen publisher (PID $p)." -ForegroundColor Green }
        catch { Write-Host "Process $p was not running." -ForegroundColor Yellow }
        Remove-Item $pidFile -Force -ErrorAction SilentlyContinue
    } else {
        Write-Host "No screen publisher PID file found." -ForegroundColor Yellow
    }
    return
}

if ($Start) {
    if (Test-Path $pidFile) {
        $p = Get-Content $pidFile | Select-Object -First 1
        if (Get-Process -Id ([int]$p) -ErrorAction SilentlyContinue) { Write-Host "Screen publisher already running (PID $p)." -ForegroundColor Yellow; return }
    }
    $self = $MyInvocation.MyCommand.Path
    $proc = Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-WindowStyle','Hidden','-File',"`"$self`"",'-Run','-Config',"`"$Config`"") -PassThru
    Set-Content $pidFile $proc.Id
    Write-Host "Started iFruit screen publisher (PID $proc.Id)." -ForegroundColor Green
    Write-Host "Run with -Stop to stop, or -PickCrop to choose the phone region." -ForegroundColor Gray
    return
}

if (-not $Run) {
    Write-Host "Usage: -PickCrop | -Start | -Stop (or -Run for foreground)" -ForegroundColor Cyan
    return
}

# ---- Foreground publisher loop ----
$cfg = Load-Config
$SHM_MAGIC = 0x49465231u
$SHM_TOTAL_BYTES = 2 * 1024 * 1024
$SHM_DATA_OFFSET = 64
$SHM_MAX_JPEG = $SHM_TOTAL_BYTES - $SHM_DATA_OFFSET

$hmap = [Win32.Native]::CreateFileMappingA([IntPtr]::new(-1), [IntPtr]::Zero, 0x04, 0, [uint32]$SHM_TOTAL_BYTES, 'Local\iFruitCompanionFrame')
if ($hmap -eq [IntPtr]::Zero) { throw "CreateFileMappingA failed" }
$base = [Win32.Native]::MapViewOfFile($hmap, 0x000F001F, 0, 0, [uint32]$SHM_TOTAL_BYTES)
if ($base -eq [IntPtr]::Zero) { throw "MapViewOfFile failed" }
[System.Runtime.InteropServices.Marshal]::WriteInt32($base, 0, [int]$SHM_MAGIC)

$codec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' } | Select-Object -First 1
$encParams = New-Object System.Drawing.Imaging.EncoderParameters 1
$encParams.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter ([System.Drawing.Imaging.Encoder]::Quality), ([long][int]$cfg.Quality)

$sw = [System.Diagnostics.Stopwatch]::StartNew()
$frameMs = [int](1000.0 / [Math]::Max(1, [int]$cfg.Fps))
$last = [TimeSpan]::Zero
try {
    while ($true) {
        $win = if ($cfg.WindowTitleContains) { Get-GameClientRect $cfg.WindowTitleContains } else { $null }
        if ($cfg.WindowTitleContains -and $null -eq $win) { Start-Sleep -Milliseconds 250; continue }

        if ($win -and -not $cfg.AbsoluteCrop) {
            $cx = [int]($win.X + $win.W * [double]$cfg.CropX)
            $cy = [int]($win.Y + $win.H * [double]$cfg.CropY)
            $cw = [int]($win.W * [double]$cfg.CropW)
            $ch = [int]($win.H * [double]$cfg.CropH)
        } else {
            $cx = [int]$cfg.CropX; $cy = [int]$cfg.CropY; $cw = [int]$cfg.CropW; $ch = [int]$cfg.CropH
        }
        $cw = [Math]::Max(16, $cw); $ch = [Math]::Max(16, $ch)

        # Dynamic FPS/quality from the companion ASI (offset 44 = asi_stream_opts)
        $opts = [System.Runtime.InteropServices.Marshal]::ReadInt32($base, 44)
        $fps = [int]$cfg.Fps
        $f = $opts -band 0xFF
        if ($f -eq 15 -or $f -eq 30 -or $f -eq 60) { $fps = $f }
        $q = ($opts -shr 8) -band 0xFF
        $quality = [int]$cfg.Quality
        if ($q -eq 1) { $quality = 45 } elseif ($q -eq 3) { $quality = 85 }
        if ($quality -ne $encParams.Param[0].Value) { $encParams.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter ([System.Drawing.Imaging.Encoder]::Quality), ([long]$quality) }

        if (($sw.Elapsed - $last).TotalMilliseconds -ge (1000.0 / $fps)) {
            $last = $sw.Elapsed
            $bmp = New-Object System.Drawing.Bitmap $cw, $ch
            try {
                $g = [System.Drawing.Graphics]::FromImage($bmp)
                $g.CopyFromScreen($cx, $cy, 0, 0, (New-Object System.Drawing.Size($cw, $ch)))
                $g.Dispose()

                $tw = [int]$cfg.TargetW; $th = [int]$cfg.TargetH
                $out = New-Object System.Drawing.Bitmap $tw, $th
                try {
                    $g2 = [System.Drawing.Graphics]::FromImage($out)
                    $g2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBilinear
                    # aspect-fill crop to portrait target
                    $srcAspect = [double]$cw / $ch; $dstAspect = [double]$tw / $th
                    if ($srcAspect -gt $dstAspect) {
                        $drawW = [int]($ch * $dstAspect); $drawX = [int](($cw - $drawW) / 2)
                        $g2.DrawImage($bmp, (New-Object System.Drawing.Rectangle(0,0,$tw,$th)), (New-Object System.Drawing.Rectangle($drawX,0,$drawW,$ch)), [System.Drawing.GraphicsUnit]::Pixel)
                    } else {
                        $drawH = [int]($cw / $dstAspect); $drawY = [int](($ch - $drawH) / 2)
                        $g2.DrawImage($bmp, (New-Object System.Drawing.Rectangle(0,0,$tw,$th)), (New-Object System.Drawing.Rectangle(0,$drawY,$cw,$drawH)), [System.Drawing.GraphicsUnit]::Pixel)
                    }
                    $g2.Dispose()
                    $ms = New-Object System.IO.MemoryStream
                    $out.Save($ms, $codec, $encParams)
                    $jpeg = $ms.ToArray()
                    $ms.Dispose()
                } finally { $out.Dispose() }

                if ($jpeg.Length -gt 0 -and $jpeg.Length -le $SHM_MAX_JPEG) {
                    $cur = [System.Runtime.InteropServices.Marshal]::ReadInt64($base, 8)
                    $odd = (($cur -band (-bnot 1L)) + 1L)
                    [System.Runtime.InteropServices.Marshal]::WriteInt64($base, 8, $odd)
                    [System.Runtime.InteropServices.Marshal]::Copy($jpeg, 0, [IntPtr]($base.ToInt64() + $SHM_DATA_OFFSET), $jpeg.Length)
                    [System.Runtime.InteropServices.Marshal]::WriteInt32($base, 40, $jpeg.Length)
                    [System.Runtime.InteropServices.Marshal]::WriteInt32($base, 32, $tw)
                    [System.Runtime.InteropServices.Marshal]::WriteInt32($base, 36, $th)
                    [System.Runtime.InteropServices.Marshal]::WriteInt32($base, 28, 1)
                    [System.Runtime.InteropServices.Marshal]::WriteInt64($base, 8, $odd + 1L)
                }
            } finally { $bmp.Dispose() }
        }
        Start-Sleep -Milliseconds 2
    }
} finally {
    [void][Win32.Native]::UnmapViewOfFile($base)
    [void][Win32.Native]::CloseHandle($hmap)
    Remove-Item $pidFile -Force -ErrorAction SilentlyContinue
}
