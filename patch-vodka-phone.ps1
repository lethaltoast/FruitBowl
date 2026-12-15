<#
.SYNOPSIS
  1-Click Auto-Patcher for Vodka (larp-gpu) -> iFruit Companion Flat Portrait Capture.
.DESCRIPTION
  Safely detects if a Vodka update overwrote the ~4-line shared-memory phone capture
  bridge (`Local\iFruitCompanionFrame`) in `crates/larp-gpu`, re-applies it using
  code anchors (never fragile line numbers), and rebuilds `vodka.exe`.
  100% idempotent — safe to run after every Vodka update.
#>
param(
    [string]$VodkaDir = "$env:LOCALAPPDATA\AmericasLauncher\sources\vodka",
    [switch]$SkipBuild
)

$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$srcBridge = Join-Path $scriptDir "vodka-bridge\phone_companion.rs"
$gpuSrc = Join-Path $VodkaDir "crates\larp-gpu\src"

if (-not (Test-Path $gpuSrc)) {
    throw "Vodka source directory not found at: $gpuSrc"
}
if (-not (Test-Path $srcBridge)) {
    throw "Bundled phone_companion.rs not found at: $srcBridge"
}

$changed = $false

# 1. Copy phone_companion.rs
$dstBridge = Join-Path $gpuSrc "phone_companion.rs"
if (-not (Test-Path $dstBridge) -or (Get-FileHash $srcBridge).Hash -ne (Get-FileHash $dstBridge).Hash) {
    Copy-Item $srcBridge $dstBridge -Force
    Write-Host "[iFruit Patcher] Installed crates/larp-gpu/src/phone_companion.rs" -ForegroundColor Green
    $changed = $true
}

# 2. Ensure `pub mod phone_companion;` in lib.rs
$libPath = Join-Path $gpuSrc "lib.rs"
$libTxt = Get-Content $libPath -Raw
if ($libTxt -notmatch "pub mod phone_companion;") {
    $libTxt = $libTxt.TrimEnd() + "`r`npub mod phone_companion;`r`n"
    Set-Content $libPath $libTxt -NoNewline
    Write-Host "[iFruit Patcher] Added pub mod phone_companion to lib.rs" -ForegroundColor Green
    $changed = $true
}

# 3. Ensure `note_rt` hook in draw.rs
$drawPath = Join-Path $gpuSrc "draw.rs"
$drawTxt = Get-Content $drawPath -Raw
if ($drawTxt -notmatch "phone_companion::note_rt") {
    $anchor = "rtvs.push(host.rtv(rtvs.len() as u32, Some(texture), desc.as_ref()));"
    if ($drawTxt.Contains($anchor)) {
        $hook = "if crate::phone_companion::is_capturing() {`r`n                crate::phone_companion::note_rt(record.resource, texture);`r`n            }`r`n            $anchor"
        $drawTxt = $drawTxt.Replace($anchor, $hook)
        Set-Content $drawPath $drawTxt -NoNewline
        Write-Host "[iFruit Patcher] Patched note_rt hook into draw.rs" -ForegroundColor Green
        $changed = $true
    } else {
        throw "Could not find OMSetRenderTargets anchor in draw.rs"
    }
}

# 4. Ensure `on_present` hook in host.rs
$hostPath = Join-Path $gpuSrc "host.rs"
$hostTxt = Get-Content $hostPath -Raw
if ($hostTxt -notmatch "phone_companion::on_present") {
    $anchor = "crate::barriers::record_textures(list, &unread);"
    if ($hostTxt.Contains($anchor)) {
        $hook = "$anchor`r`n            crate::phone_companion::on_present(&self.device, list, &back, &mut state);"
        $hostTxt = $hostTxt.Replace($anchor, $hook)
        Set-Content $hostPath $hostTxt -NoNewline
        Write-Host "[iFruit Patcher] Patched on_present hook into host.rs" -ForegroundColor Green
        $changed = $true
    } else {
        throw "Could not find present anchor in host.rs"
    }
}

if (-not $changed) {
    Write-Host "[iFruit Patcher] Vodka is already patched — nothing to change!" -ForegroundColor Cyan
}

if (-not $SkipBuild) {
    $vcvars = Get-ChildItem -Path "C:\Program Files\Microsoft Visual Studio","C:\Program Files (x86)\Microsoft Visual Studio" -Filter "vcvars64.bat" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
    Write-Host "[iFruit Patcher] Building updated vodka.exe..." -ForegroundColor Yellow
    if ($vcvars) {
        cmd /c "`"$vcvars`" >nul && cargo build --release --manifest-path `"$VodkaDir\Cargo.toml`""
    } else {
        cargo build --release --manifest-path "$VodkaDir\Cargo.toml"
    }
    if ($LASTEXITCODE -ne 0) {
        throw "Vodka build failed (exit code $LASTEXITCODE)"
    }
    Write-Host "[iFruit Patcher] Done! Flat portrait iFruit Companion capture is active." -ForegroundColor Green
}
