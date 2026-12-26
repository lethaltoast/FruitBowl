<#
.SYNOPSIS
  1-Click Interactive Installer & Feature Picker for FruitBowl v1.3.0 + iFruit Companion (Vodka, PengVIn, VIctory-Bogdy, larp-more-better).
.DESCRIPTION
  Multi-select runner chooser supporting Vodka, PengVIn (Windows/Proton), VIctory-Bogdy, and larp-more-better (LMB / CNF).
  Re-runnable anytime from <RunnerDir>\mods\FruitBowl\install-fruitbowl.ps1 (or from an extracted FruitBowl\ folder):
  - [1] Install / Update FruitBowl 3D Hub & Apps (Choose Full [Default], Core + Companion, or VISE Apps Only)
  - [2] Run Vodka Patcher (Vodka only) for live flat-portrait iFruit Companion phone streaming
  - [3] Configure Companion Network Mode (Local Wi-Fi HTTP / Local Wi-Fi HTTPS / Tailscale HTTPS)
  - [4] Uninstall FruitBowl cleanly (preserves VISE and all other mods)
#>
param(
    [string]$VodkaDir = "",
    [string[]]$TargetDirs = @(),
    [switch]$InstallOnly,
    [switch]$PatchVodka,
    [switch]$SkipPatch,
    [ValidateSet("", "Full", "CoreCompanion", "ViseOnly")]
    [string]$Profile = "",
    [ValidateSet("", "lan_http", "lan_https", "tailscale")]
    [string]$NetworkMode = ""
)

$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

function Discover-Runners {
    $found = @()
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)

    $addCandidate = {
        param([string]$Label, [string]$Path, [string]$Kind)
        if ([string]::IsNullOrWhiteSpace($Path)) { return }
        if (-not (Test-Path $Path)) { return }
        $full = [System.IO.Path]::GetFullPath($Path).TrimEnd('\')
        if (Test-Path (Join-Path $full "target\release")) {
            $full = Join-Path $full "target\release"
        }
        if (-not $seen.Add($full)) { return }
        $hasVise = (Test-Path (Join-Path $full "plugins\vise-luau.asi")) -or (Test-Path (Join-Path $full "vise_core.dll"))
        $script:discoveredTmp += [PSCustomObject]@{
            Label   = $Label
            Kind    = $Kind
            Path    = $full
            HasVise = $hasVise
        }
    }
    $script:discoveredTmp = @()

    # Check AmericasLauncher config.json if present
    $alCfgPath = Join-Path $env:LOCALAPPDATA "AmericasLauncher\config.json"
    if (Test-Path $alCfgPath) {
        try {
            $c = Get-Content $alCfgPath -Raw | ConvertFrom-Json
            if ($c.VodkaInstallDir)    { & $addCandidate "Vodka" $c.VodkaInstallDir "vodka" }
            if ($c.ReVIctoryFolder)    { & $addCandidate "VIctory - Bogdy" $c.ReVIctoryFolder "victory-bogdy" }
            if ($c.CnfCommunityFolder) { & $addCandidate "larp-more-better (CNF Community)" $c.CnfCommunityFolder "lmb" }
            if ($c.CnfFolder)          { & $addCandidate "larp-more-better (CNF)" $c.CnfFolder "lmb" }
            if ($c.PlayerRunnerFolders) {
                foreach ($pf in $c.PlayerRunnerFolders) { & $addCandidate "Custom Runner" $pf "custom" }
            }
        } catch {}
    }

    # Well-known default locations
    & $addCandidate "Vodka" "$env:LOCALAPPDATA\AmericasLauncher\sources\vodka\target\release" "vodka"
    & $addCandidate "Vodka" "$env:LOCALAPPDATA\vodka\target\release" "vodka"
    & $addCandidate "VIctory - Bogdy" "$env:LOCALAPPDATA\VIctoryBogdy" "victory-bogdy"
    & $addCandidate "VIctory - Bogdy" "$env:LOCALAPPDATA\AmericasLauncher\sources\victory-bogdy\target\release" "victory-bogdy"
    & $addCandidate "larp-more-better (LMB)" "$env:LOCALAPPDATA\larp-more-better" "lmb"
    & $addCandidate "larp-more-better (LMB)" "$env:LOCALAPPDATA\AmericasLauncher\sources\larp-more-better\target\release" "lmb"

    foreach ($root in @($env:LOCALAPPDATA, $env:USERPROFILE, $env:APPDATA)) {
        if (-not [string]::IsNullOrWhiteSpace($root) -and (Test-Path $root)) {
            Get-ChildItem -Path $root -Directory -Filter "PengVIn*" -ErrorAction SilentlyContinue | ForEach-Object {
                & $addCandidate "PengVIn ($($_.Name))" $_.FullName "pengvin"
            }
            Get-ChildItem -Path $root -Directory -Filter "*more-better*" -ErrorAction SilentlyContinue | ForEach-Object {
                & $addCandidate "larp-more-better ($($_.Name))" $_.FullName "lmb"
            }
        }
    }

    return $script:discoveredTmp
}

function Select-RunnerTargets {
    param([string]$InputDir, [string[]]$ExplicitTargets)

    if ($ExplicitTargets -and $ExplicitTargets.Count -gt 0) {
        $list = @()
        foreach ($d in $ExplicitTargets) {
            if (Test-Path $d) {
                $p = (Resolve-Path $d).Path
                if (Test-Path (Join-Path $p "target\release")) { $p = Join-Path $p "target\release" }
                $list += [PSCustomObject]@{ Label = (Split-Path -Leaf $p); Kind = "custom"; Path = $p; HasVise = (Test-Path (Join-Path $p "plugins\vise-luau.asi")) }
            }
        }
        return $list
    }
    if (-not [string]::IsNullOrWhiteSpace($InputDir)) {
        $paths = Resolve-VodkaPaths -InputDir $InputDir
        return @([PSCustomObject]@{ Label = "Specified Dir"; Kind = "vodka"; Path = $paths.ReleaseDir; HasVise = (Test-Path (Join-Path $paths.ReleaseDir "plugins\vise-luau.asi")) })
    }

    $detected = @(Discover-Runners)
    Write-Host "  Detected Runners (Vodka / PengVIn / VIctory-Bogdy / larp-more-better):" -ForegroundColor Cyan
    if ($detected.Count -eq 0) {
        Write-Host "    (None auto-detected — enter a custom path below)" -ForegroundColor Yellow
    } else {
        for ($i = 0; $i -lt $detected.Count; $i++) {
            $r = $detected[$i]
            $vTag = if ($r.HasVise) { "[VISE OK]" } else { "[VISE MISSING]" }
            $vCol = if ($r.HasVise) { "Green" } else { "Yellow" }
            Write-Host ("    [{0}] {1,-34} {2}  {3}" -f ($i + 1), $r.Label, $vTag, $r.Path) -ForegroundColor $vCol
        }
    }
    Write-Host "    [A] All detected runners" -ForegroundColor White
    Write-Host "    [C] Add custom runner folder" -ForegroundColor DarkGray
    Write-Host ""
    $pick = Read-Host "Select runner(s) e.g. 1,2 or A or C (Enter = 1)"
    $pick = $pick.Trim()

    $selected = @()
    if ([string]::IsNullOrWhiteSpace($pick) -and $detected.Count -gt 0) {
        $selected += $detected[0]
    } elseif ($pick.ToUpper() -eq "A") {
        $selected = $detected
    } elseif ($pick.ToUpper() -eq "C") {
        $cp = Read-Host "Enter full path to runner folder (contains plugins\ and scripts\)"
        if (-not [string]::IsNullOrWhiteSpace($cp) -and (Test-Path $cp)) {
            $p = (Resolve-Path $cp).Path
            $selected += [PSCustomObject]@{ Label = "Custom"; Kind = "custom"; Path = $p; HasVise = (Test-Path (Join-Path $p "plugins\vise-luau.asi")) }
        }
    } else {
        foreach ($tok in ($pick -split ",")) {
            $idx = 0
            if ([int]::TryParse($tok.Trim(), [ref]$idx) -and $idx -ge 1 -and $idx -le $detected.Count) {
                $selected += $detected[$idx - 1]
            }
        }
    }

    if ($selected.Count -eq 0) {
        throw "No valid runner folder selected. Re-run and pass -VodkaDir <path> or -TargetDirs <path1>,<path2>."
    }
    return $selected
}

function Resolve-VodkaPaths {
    param([string]$InputDir)

    $defaultSourceRoot = Join-Path $env:LOCALAPPDATA "AmericasLauncher\sources\vodka"
    $defaultReleaseDir = Join-Path $defaultSourceRoot "target\release"

    if ([string]::IsNullOrWhiteSpace($InputDir)) {
        $parentMods = Split-Path -Parent $scriptDir
        $maybeRelease = Split-Path -Parent $parentMods
        if ((Split-Path -Leaf $scriptDir) -eq "FruitBowl" -and (Split-Path -Leaf $parentMods) -eq "mods" -and (Test-Path (Join-Path $maybeRelease "plugins"))) {
            $releaseDir = $maybeRelease
            $parentTarget = Split-Path -Parent $maybeRelease
            $maybeRoot = Split-Path -Parent $parentTarget
            if (Test-Path (Join-Path $maybeRoot "crates\larp-gpu\src")) {
                $sourceRoot = $maybeRoot
            } else {
                $sourceRoot = $defaultSourceRoot
            }
        } elseif (Test-Path $defaultReleaseDir) {
            $releaseDir = $defaultReleaseDir
            $sourceRoot = $defaultSourceRoot
        } elseif (Test-Path (Join-Path $scriptDir "vodka.exe")) {
            $releaseDir = $scriptDir
            $sourceRoot = $defaultSourceRoot
        } else {
            throw "Could not auto-detect Vodka release directory at '$defaultReleaseDir'. Re-run with -VodkaDir <path-to-vodka-release>."
        }
    } else {
        $resolved = (Resolve-Path $InputDir).Path
        if (Test-Path (Join-Path $resolved "target\release")) {
            $sourceRoot = $resolved
            $releaseDir = Join-Path $resolved "target\release"
        } else {
            $releaseDir = $resolved
            $parentTarget = Split-Path -Parent $resolved
            $maybeRoot = Split-Path -Parent $parentTarget
            if (Test-Path (Join-Path $maybeRoot "crates\larp-gpu\src")) {
                $sourceRoot = $maybeRoot
            } else {
                $sourceRoot = $defaultSourceRoot
            }
        }
    }

    return @{
        ReleaseDir = $releaseDir
        SourceRoot = $sourceRoot
    }
}

function Show-EnvironmentStatus {
    param(
        [string]$VodkaReleaseDir,
        [string]$VodkaSourceRoot
    )

    $pluginsDir = Join-Path $VodkaReleaseDir "plugins"
    $scriptsDir = Join-Path $VodkaReleaseDir "scripts"

    $hasViseLuau    = Test-Path (Join-Path $pluginsDir "vise-luau.asi")
    $hasViseVfs     = Test-Path (Join-Path $pluginsDir "vise-vfs.asi")
    $hasViseHelpers = Test-Path (Join-Path $scriptsDir "lib\vise_helpers.luau")
    $hasFruitBowl   = (Test-Path (Join-Path $pluginsDir "ifruit-companion.asi")) -and (Test-Path (Join-Path $scriptsDir "fruitbowl.luau"))

    $hasAchievements = (Test-Path (Join-Path $pluginsDir "Achievements.dll")) -or
                       (Test-Path (Join-Path $pluginsDir "Achievements.asi")) -or
                       (Test-Path (Join-Path $env:LOCALAPPDATA "larp\achievements\progress.txt"))
    $hasSpotifyRadio = (Test-Path (Join-Path $pluginsDir "vi_radio.asi")) -or
                       (Test-Path (Join-Path $pluginsDir "vi_radio.dll")) -or
                       (Test-Path (Join-Path $pluginsDir "gta6-custom-radio"))

    $cfgPath = Join-Path $env:LOCALAPPDATA "larp\ifruit_companion.json"
    $currentNetMode = "lan_http (default)"
    if (Test-Path $cfgPath) {
        try {
            $cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json
            if ($cfg.network_mode) { $currentNetMode = $cfg.network_mode }
        } catch {
            $currentNetMode = "lan_http (default)"
        }
    }

    Write-Host "  Vodka Release Dir : $VodkaReleaseDir" -ForegroundColor Gray
    Write-Host "  Vodka Source Root : $VodkaSourceRoot" -ForegroundColor Gray
    if ($hasViseLuau -or $hasViseVfs -or $hasViseHelpers) {
        Write-Host "  VISE Runtime      : [DETECTED]" -ForegroundColor Green
    } else {
        Write-Host "  VISE Runtime      : [NOT DETECTED] (Required! Install VISE via Americas Launcher)" -ForegroundColor Yellow
    }
    if ($hasFruitBowl) {
        Write-Host "  FruitBowl Payload : [INSTALLED]" -ForegroundColor Green
    } else {
        Write-Host "  FruitBowl Payload : [NOT INSTALLED]" -ForegroundColor Yellow
    }
    Write-Host "  Companion Network : $currentNetMode" -ForegroundColor Cyan

    Write-Host ""
    Write-Host "  Optional Mod Integrations:" -ForegroundColor Cyan
    if ($hasAchievements) {
        Write-Host "    [READY]    Gaymo  <- SumoNoir Achievements detected" -ForegroundColor Green
    } else {
        Write-Host "    [OPTIONAL] Gaymo  <- SumoNoir Achievements: https://github.com/Sumo1433/SumoNoir-Achievements" -ForegroundColor DarkGray
    }
    if ($hasSpotifyRadio) {
        Write-Host "    [READY]    Botfly <- GTA-VI-Spotify-Radio detected" -ForegroundColor Green
    } else {
        Write-Host "    [OPTIONAL] Botfly <- GTA-VI-Spotify-Radio: https://github.com/c4k3ss/GTA-VI-Spotify-Radio" -ForegroundColor DarkGray
    }
}

function Install-FruitBowlPayload {
    param([string]$VodkaReleaseDir)

    $pluginsDir = Join-Path $VodkaReleaseDir "plugins"
    $scriptsDir = Join-Path $VodkaReleaseDir "scripts"
    $iconsDir   = Join-Path $scriptsDir "fruitbowl_icons"
    $modDir     = Join-Path $VodkaReleaseDir "mods\FruitBowl"

    New-Item -ItemType Directory -Force -Path $pluginsDir, $scriptsDir, $iconsDir, $modDir | Out-Null

    # Detect or install bundled VISE if present
    $hasViseLuau    = Test-Path (Join-Path $pluginsDir "vise-luau.asi")
    $hasViseVfs     = Test-Path (Join-Path $pluginsDir "vise-vfs.asi")
    $hasViseHelpers = Test-Path (Join-Path $scriptsDir "lib\vise_helpers.luau")
    $bundledViseDir = Join-Path $scriptDir "vise"

    if ($hasViseLuau -or $hasViseVfs -or $hasViseHelpers) {
        Write-Host "[FruitBowl] Existing VISE installation detected — preserving VISE files." -ForegroundColor Green
        if (-not $hasViseLuau)    { Write-Host "  [!] Note: plugins\vise-luau.asi not found — make sure VISE Luau runtime is enabled." -ForegroundColor Yellow }
        if (-not $hasViseHelpers) { Write-Host "  [!] Note: scripts\lib\vise_helpers.luau not found — make sure VISE helper libraries are installed." -ForegroundColor Yellow }
    } elseif (Test-Path $bundledViseDir) {
        Write-Host "[FruitBowl] Bundled .\vise\ folder detected — installing VISE automatically..." -ForegroundColor Yellow
        Copy-Item -Path (Join-Path $bundledViseDir "*") -Destination $VodkaReleaseDir -Recurse -Force
        Write-Host "[FruitBowl] VISE installed." -ForegroundColor Green
    } else {
        Write-Host "[FruitBowl] WARNING: VISE was not detected in '$VodkaReleaseDir'!" -ForegroundColor Yellow
        Write-Host "  FruitBowl requires VISE (VI Script Engine) for Luau native execution." -ForegroundColor Yellow
        Write-Host "  Install VISE via Americas Launcher / PortWatch (1-click) before launching GTA VI." -ForegroundColor Yellow
    }

    # Play depends on the stock 0.9.10 UI provider and Luau libraries.
    $manifest = Join-Path $VodkaReleaseDir 'vise-bundle.json'
    if (Test-Path -LiteralPath $manifest -PathType Leaf) {
        $version = (Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json).version
        if ([version]$version -lt [version]'0.9.10') { throw "VISE $version is too old. Install VISE 0.9.10 first." }
    }
    foreach ($required in @('plugins\vise-luau.asi','scripts\lib\game_ui.luau','scripts\lib\game_ui_native.luau',
        'scripts\lib\prompt_helpers.luau','scripts\lib\list_menu_helpers.luau',
        'scripts\lib\phone_app.luau','scripts\lib\vise_helpers.luau','scripts\lib\world_nav.luau')) {
        if (-not (Test-Path -LiteralPath (Join-Path $VodkaReleaseDir $required) -PathType Leaf)) {
            throw "Install the VISE 0.9.10 runner bundle first. Missing $required."
        }
    }

    # Resolve payload source (payload/ subfolder inside FruitBowl/)
    $srcPlugin = Join-Path $scriptDir "payload\plugins\ifruit-companion.asi"
    $srcScript = Join-Path $scriptDir "payload\scripts\fruitbowl.luau"
    $gameplayModules = @('fruitbowl_pace.luau','fruitbowl_routes.luau','fruitbowl_arcade.luau','fruitbowl_play.luau')
    foreach ($moduleName in $gameplayModules) {
        $srcPlay = Join-Path $scriptDir "payload\scripts\lib\$moduleName"
        if (-not (Test-Path -LiteralPath $srcPlay -PathType Leaf)) { throw "Missing $moduleName" }
    }
    $srcIcons  = Join-Path $scriptDir "payload\scripts\fruitbowl_icons"

    $dstPlugin = Join-Path $pluginsDir "ifruit-companion.asi"
    $dstScript = Join-Path $scriptsDir "fruitbowl.luau"

    if (Test-Path $srcPlugin) {
        if ((Test-Path $dstPlugin) -and ((Get-FileHash $srcPlugin).Hash -eq (Get-FileHash $dstPlugin).Hash)) {
            Write-Host "[FruitBowl] plugins\ifruit-companion.asi is already up to date." -ForegroundColor Green
        } else {
            try {
                Copy-Item -Path $srcPlugin -Destination $dstPlugin -Force
                Write-Host "[FruitBowl] Deployed plugins\ifruit-companion.asi" -ForegroundColor Green
            } catch {
                throw "Could not update '$dstPlugin' (file is in use). Close GTA VI / Vodka and re-run install-fruitbowl.ps1."
            }
        }
    } elseif (Test-Path $dstPlugin) {
        Write-Host "[FruitBowl] Verified existing plugins\ifruit-companion.asi" -ForegroundColor Green
    } else {
        throw "Missing required payload file: $srcPlugin"
    }

    [IO.Directory]::CreateDirectory((Join-Path $scriptsDir "lib")) | Out-Null
    foreach ($moduleName in $gameplayModules) {
        Copy-Item -LiteralPath (Join-Path $scriptDir "payload\scripts\lib\$moduleName") -Destination (Join-Path $scriptsDir "lib\$moduleName") -Force
    }
    if (Test-Path $srcScript) {
        Copy-Item -Path $srcScript -Destination $dstScript -Force
        Write-Host "[FruitBowl] Deployed scripts\fruitbowl.luau" -ForegroundColor Green
    } elseif (Test-Path $dstScript) {
        Write-Host "[FruitBowl] Verified existing scripts\fruitbowl.luau" -ForegroundColor Green
    } else {
        throw "Missing required payload file: $srcScript"
    }

    if (Test-Path $srcIcons) {
        Copy-Item -Path (Join-Path $srcIcons "*.png") -Destination $iconsDir -Force
        $iconCount = (Get-ChildItem -Path $iconsDir -Filter "*.png").Count
        Write-Host "[FruitBowl] Deployed $iconCount circular PNG icons into scripts\fruitbowl_icons\" -ForegroundColor Green
    } elseif (Test-Path $iconsDir) {
        $iconCount = (Get-ChildItem -Path $iconsDir -Filter "*.png").Count
        Write-Host "[FruitBowl] Verified $iconCount existing PNG icons in scripts\fruitbowl_icons\" -ForegroundColor Green
    } else {
        throw "Missing required payload directory: $srcIcons"
    }

    # Sync self-contained FruitBowl folder into <VodkaDir>\mods\FruitBowl\ if run from outside
    $normScript = [System.IO.Path]::GetFullPath($scriptDir).TrimEnd('\')
    $normMod    = [System.IO.Path]::GetFullPath($modDir).TrimEnd('\')
    if ($normScript -ne $normMod) {
        $managedRootFiles = @(
            "install-fruitbowl.ps1",
            "install-play.ps1",
            "PLAY.md",
            "uninstall-fruitbowl.ps1",
            "patch-vodka-phone.ps1",
            "fruitbowl-logo.png",
            "portwatch.json",
            "README.md"
        )
        foreach ($f in $managedRootFiles) {
            $s = Join-Path $scriptDir $f
            if (Test-Path $s) {
                Copy-Item -Path $s -Destination (Join-Path $modDir $f) -Force
            }
        }
        $srcBridgeDir = Join-Path $scriptDir "vodka-bridge"
        if (Test-Path $srcBridgeDir) {
            New-Item -ItemType Directory -Force -Path (Join-Path $modDir "vodka-bridge") | Out-Null
            Copy-Item -Path (Join-Path $srcBridgeDir "*") -Destination (Join-Path $modDir "vodka-bridge") -Recurse -Force
        }
        $srcPayloadDir = Join-Path $scriptDir "payload"
        if (Test-Path $srcPayloadDir) {
            Copy-Item -Path $srcPayloadDir -Destination $modDir -Recurse -Force
        }
        Write-Host "[FruitBowl] Synced self-contained mod package to mods\FruitBowl\" -ForegroundColor Green
    } else {
        Write-Host "[FruitBowl] Running from mods\FruitBowl\ — managed folder is in place." -ForegroundColor Green
    }
}

function Invoke-VodkaPatcher {
    param(
        [string]$VodkaReleaseDir,
        [string]$VodkaSourceRoot
    )

    $patcherPath = Join-Path $scriptDir "patch-vodka-phone.ps1"
    if (-not (Test-Path $patcherPath)) {
        $patcherPath = Join-Path $VodkaReleaseDir "mods\FruitBowl\patch-vodka-phone.ps1"
    }
    if (-not (Test-Path $patcherPath)) {
        Write-Host "[FruitBowl] ERROR: patch-vodka-phone.ps1 not found." -ForegroundColor Red
        return
    }

    if (Test-Path (Join-Path $VodkaSourceRoot "crates\larp-gpu\src")) {
        Write-Host "[FruitBowl] Running patch-vodka-phone.ps1 against '$VodkaSourceRoot'..." -ForegroundColor Cyan
        & $patcherPath -VodkaDir $VodkaSourceRoot
    } else {
        Write-Host "[FruitBowl] Vodka source tree not found at '$VodkaSourceRoot'." -ForegroundColor Yellow
        $customSrc = Read-Host "Enter path to Vodka source folder (or press Enter to cancel)"
        if (-not [string]::IsNullOrWhiteSpace($customSrc) -and (Test-Path (Join-Path $customSrc "crates\larp-gpu\src"))) {
            & $patcherPath -VodkaDir $customSrc
        } else {
            Write-Host "[FruitBowl] Skipped Vodka patcher. You can run it later with: .\patch-vodka-phone.ps1 -VodkaDir <path>" -ForegroundColor Yellow
        }
    }
}

function Set-CompanionNetworkMode {
    param([string]$Mode)

    $larpDir = Join-Path $env:LOCALAPPDATA "larp"
    $cfgPath = Join-Path $larpDir "ifruit_companion.json"
    New-Item -ItemType Directory -Force -Path $larpDir | Out-Null

    if ([string]::IsNullOrWhiteSpace($Mode)) {
        Write-Host ""
        Write-Host "Select iFruit Companion Network Mode:" -ForegroundColor Cyan
        Write-Host "  [1] Local Wi-Fi (HTTP  :8765) — Fast & zero cert prompts on home LAN (Recommended)" -ForegroundColor White
        Write-Host "  [2] Local Wi-Fi (HTTPS :8766) — Encrypted LAN with self-signed cert" -ForegroundColor White
        Write-Host "  [3] Tailscale   (HTTPS)       — Connect from anywhere on your Tailscale tailnet" -ForegroundColor White
        Write-Host "  [B] Back" -ForegroundColor DarkGray
        $choice = Read-Host "Choose mode [1/2/3/B]"
        switch ($choice.Trim().ToUpper()) {
            "1" { $Mode = "lan_http" }
            "2" { $Mode = "lan_https" }
            "3" { $Mode = "tailscale" }
            default { return }
        }
    }

    $cfgObj = $null
    if (Test-Path $cfgPath) {
        try {
            $cfgObj = Get-Content $cfgPath -Raw | ConvertFrom-Json
        } catch {
            $cfgObj = $null
        }
    }

    if ($null -eq $cfgObj) {
        $cfgObj = [PSCustomObject]@{
            network_mode = $Mode
            custom_ip    = ""
            require_pin  = $true
        }
    } else {
        if ($cfgObj.PSObject.Properties.Name -contains "network_mode") {
            $cfgObj.network_mode = $Mode
        } else {
            $cfgObj | Add-Member -NotePropertyName "network_mode" -NotePropertyValue $Mode
        }
    }

    $cfgObj | ConvertTo-Json -Depth 4 | Set-Content -Path $cfgPath -Encoding UTF8
    Write-Host "[FruitBowl] Companion network_mode set to '$Mode' in $cfgPath" -ForegroundColor Green
    if ($Mode -eq "tailscale") {
        Write-Host "  Tip: Ensure Tailscale is running on both your PC and smartphone, then scan the QR code in-game." -ForegroundColor DarkGray
    } else {
        Write-Host "  Tip: Ensure your phone is on the same Wi-Fi/LAN and Windows Firewall allows TCP 8765-8766." -ForegroundColor DarkGray
    }
}

function Set-InstallProfile {
    param([string]$ProfileName)

    if ([string]::IsNullOrWhiteSpace($ProfileName)) {
        Write-Host ""
        Write-Host "Select FruitBowl Install Profile:" -ForegroundColor Cyan
        Write-Host "  [1] Full Install (Default)           — ALL 8 apps + Companion + Spotify (Botfly) & SumoNoir (Gaymo)" -ForegroundColor White
        Write-Host "  [2] Core + Companion (No 3rd-Party)  — Companion + all VISE-only apps (no Spotify / SumoNoir)" -ForegroundColor White
        Write-Host "  [3] VISE Apps Only                   — Only in-game VISE apps (Enki, Ricer, Matcha, Ammu, Fleeca)" -ForegroundColor White
        $pChoice = Read-Host "Choose profile [1/2/3] (Enter = 1 Full)"
        switch ($pChoice.Trim()) {
            "2" { $ProfileName = "CoreCompanion" }
            "3" { $ProfileName = "ViseOnly" }
            default { $ProfileName = "Full" }
        }
    }

    $appsCsv = switch ($ProfileName) {
        "CoreCompanion" { "companion,enki,ricer,matcha,ammu,fleeca" }
        "ViseOnly"      { "enki,ricer,matcha,ammu,fleeca" }
        default         { "companion,botfly,gaymo,enki,ricer,matcha,ammu,fleeca" }
    }

    $larpDir = Join-Path $env:LOCALAPPDATA "larp"
    $cfgPath = Join-Path $larpDir "ifruit_companion.json"
    New-Item -ItemType Directory -Force -Path $larpDir | Out-Null

    $cfgObj = $null
    if (Test-Path $cfgPath) {
        try {
            $cfgObj = Get-Content $cfgPath -Raw | ConvertFrom-Json
        } catch {
            $cfgObj = $null
        }
    }

    if ($null -eq $cfgObj) {
        $cfgObj = [PSCustomObject]@{
            network_mode   = "lan_http"
            custom_ip      = ""
            require_pin    = $false
            installed_apps = $appsCsv
        }
    } else {
        if ($cfgObj.PSObject.Properties.Name -contains "installed_apps") {
            $cfgObj.installed_apps = $appsCsv
        } else {
            $cfgObj | Add-Member -NotePropertyName "installed_apps" -NotePropertyValue $appsCsv
        }
    }

    $cfgObj | ConvertTo-Json -Depth 4 | Set-Content -Path $cfgPath -Encoding UTF8
    Write-Host "[FruitBowl] Applied profile '$ProfileName' -> installed_apps = $appsCsv" -ForegroundColor Green
}

# ============================================================================
# Main Entrypoint
# ============================================================================

Write-Host ""
Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host "  FruitBowl v1.3.0 + iFruit Companion — Multi-Runner Installer" -ForegroundColor Cyan
Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host ""

$selectedRunners = @(Select-RunnerTargets -InputDir $VodkaDir -ExplicitTargets $TargetDirs)
$paths = Resolve-VodkaPaths -InputDir $selectedRunners[0].Path
$VodkaReleaseDir = $paths.ReleaseDir
$VodkaSourceRoot = $paths.SourceRoot

Show-EnvironmentStatus -VodkaReleaseDir $VodkaReleaseDir -VodkaSourceRoot $VodkaSourceRoot

# Non-interactive / CLI flag mode
if ($InstallOnly -or $PatchVodka -or $SkipPatch -or -not [string]::IsNullOrWhiteSpace($NetworkMode) -or -not [string]::IsNullOrWhiteSpace($Profile)) {
    Write-Host ""
    foreach ($r in $selectedRunners) {
        Write-Host "--- Installing into: $($r.Label) ($($r.Path)) ---" -ForegroundColor Cyan
        Install-FruitBowlPayload -VodkaReleaseDir $r.Path
    }
    $effectiveProfile = if ([string]::IsNullOrWhiteSpace($Profile)) { "Full" } else { $Profile }
    Set-InstallProfile -ProfileName $effectiveProfile
    if (-not [string]::IsNullOrWhiteSpace($NetworkMode)) {
        Set-CompanionNetworkMode -Mode $NetworkMode
    }
    if ($PatchVodka) {
        Invoke-VodkaPatcher -VodkaReleaseDir $VodkaReleaseDir -VodkaSourceRoot $VodkaSourceRoot
    }
    Write-Host ""
    Write-Host "[FruitBowl] Done! Installed into $($selectedRunners.Count) runner(s)." -ForegroundColor Green
    Write-Host ""
    exit 0
}

# Interactive Feature Picker Loop
while ($true) {
    Write-Host ""
    Write-Host "------------------------------------------------------------------" -ForegroundColor DarkCyan
    Write-Host "  Choose an action (re-run this script anytime to change options):" -ForegroundColor Cyan
    Write-Host "------------------------------------------------------------------" -ForegroundColor DarkCyan
    Write-Host "  [1] Install / Update FruitBowl (Full [Default], Core+Companion, or VISE-Only)" -ForegroundColor White
    Write-Host "  [2] Run Vodka Patcher for iFruit Companion live phone streaming" -ForegroundColor White
    Write-Host "  [3] Configure Companion Network Mode (Local Wi-Fi / Tailscale)" -ForegroundColor White
    Write-Host "  [4] Uninstall FruitBowl cleanly" -ForegroundColor Yellow
    Write-Host "  [Q] Quit" -ForegroundColor DarkGray
    Write-Host ""

    $sel = Read-Host "Select option [1/2/3/4/Q]"
    switch ($sel.Trim().ToUpper()) {
        "1" {
            Write-Host ""
            Set-InstallProfile -ProfileName ""
            foreach ($r in $selectedRunners) {
                Write-Host "--- Installing into: $($r.Label) ($($r.Path)) ---" -ForegroundColor Cyan
                Install-FruitBowlPayload -VodkaReleaseDir $r.Path
            }
        }
        "2" {
            Write-Host ""
            Invoke-VodkaPatcher -VodkaReleaseDir $VodkaReleaseDir -VodkaSourceRoot $VodkaSourceRoot
        }
        "3" {
            Set-CompanionNetworkMode -Mode ""
        }
        "4" {
            Write-Host ""
            $uninstaller = Join-Path $scriptDir "uninstall-fruitbowl.ps1"
            if (Test-Path $uninstaller) {
                foreach ($r in $selectedRunners) {
                    & $uninstaller -VodkaDir $r.Path
                }
            } else {
                Write-Host "[FruitBowl] uninstall-fruitbowl.ps1 not found." -ForegroundColor Red
            }
            break
        }
        "Q" {
            Write-Host ""
            Write-Host "[FruitBowl] Goodbye! Enjoy FruitBowl v1.3.0." -ForegroundColor Green
            Write-Host ""
            exit 0
        }
        default {
            Write-Host "  Invalid choice. Please enter 1, 2, 3, 4, or Q." -ForegroundColor Yellow
        }
    }
}
