<p align="center"><img src="fruitbowl-logo.png" width="140" alt="FruitBowl Logo" /></p>

# FruitBowl • Play 1.3.0, preview 3

Build a Street circuit with gates on different road levels, race your personal best or play Night Run on the in-game phone. With vcOS preview 3 installed, open Street status after a successful ATM puzzle to check the latest payout. Play also includes courier jobs, pursuit assistance, a three-slot garage, Pulse, vehicle and city services, read-only balances and optional vcOS controls and progress. It targets **GTA VI 1.0.2.1** with [VISE 0.9.10](https://github.com/letilav0/VISE/releases/tag/v0.9.10) and the standard Luau and GameUI libraries. The standalone installer leaves the companion, network settings and runner source untouched.

Close the game, back up your save and run this from the directory containing this README. Replace the example path with the folder containing the runner's plugins and scripts.

~~~powershell
.\FruitBowl\install-play.ps1 -RunnerDir 'D:\Games\Runner'
~~~

Choose **Play** on the in-game phone, or use **LB + D-pad Down** or **Shift + G** while the phone is open. See the [Play guide](FruitBowl/PLAY.md) for controls, payouts and rollback. See [TESTING.md](TESTING.md) for the offline harness and live acceptance checklist. The feature list and installation steps below describe the earlier full package, which is separate from Play setup.

---

## Earlier full package

**FruitBowl v1.2.5** supports **Vodka**, **larp-more-better (LMB / CNF)**, **VIctory - Bogdy**, and **PengVIn** (Windows/Proton) with **native D3D12 flat-portrait iFruit Companion streaming** across Vodka, LMB, and VIctory-Bogdy! **Requires VISE v0.9.8+.**

> [!NOTE]
> **What's New in v1.2.5**
> - **Native Flat-Portrait Capture Patchers for LMB & VIctory-Bogdy:** Ships idempotent anchor-based patchers for all 3 D3D12 runners using the same unchanged `vodka-bridge\phone_companion.rs` (`Local\iFruitCompanionFrame` seqlock JPEG publisher):
>   - `patch-vodka-phone.ps1` — Vodka (`larp-gpu`)
>   - `patch-lmb-phone.ps1` — larp-more-better (`larp-gpu`, `rtv_with_bounds` anchor)
>   - `patch-bogdy-phone.ps1` — VIctory-Bogdy V2.5.0 (`bogdy-gpu`)
> - **Real-Pad SDL3 Input Injection & Instant `A` Launch on LMB:** Merges virtual webphone and FruitBowl launch inputs across all polled SDL3 gamepad handles so both `A` on the FruitBowl tile and all IRL Web-Phone controls work reliably on LMB, Vodka, and VIctory-Bogdy (swallowing `EV_PHONE_APP_LAUNCH` so `A` never triggers Settings/Custom Ringtones).
> - **Home-Screen Styled Hub & Live Store Update Banner:** Clean 4-column circular app hub without the oversized blue header bar, plus an automatic `"Update available <ver>"` banner at the bottom of the FruitBowl App Store when a newer GitHub release is available.
> - **Runner-Aware Achievements & Photo Gallery:** **Gaymo** (SumoNoir Achievements) and **iFruit Gallery** automatically resolve the currently running launcher's own `data\7952987A\` directory first before falling back across other runners.
> - **Prompt Web-Phone Auto-Lock:** Tightened stow & stalled-frame detection so the IRL Web-Phone cleanly transitions to the Lock Screen as soon as the in-game phone is put away.
> - **vcOS UI Scale Sync:** Added **Small (80%) / Default (100%) / Large (120%) / X-Large (145%)** scale presets in FruitBowl's vcOS panel, synced live to `vcos.luau`.
> - **PengVIn Fallback (`Publish-iFruitScreen.ps1`):** Because PengVIn has no public Vulkan runtime source, PengVIn uses a runner-agnostic screen-crop JPEG publisher targeting the same `Local\iFruitCompanionFrame` protocol (`-PickCrop` / `-Start` / `-Stop`). Do **not** run it alongside a natively patched runner.
> - **SHM Verification Tool (`Verify-iFruitFrame.ps1`):** Checks `IFR1` magic, `seq_delta`, dimensions, `jpeg_len`, and `FF D8` JPEG SOI marker (`-SimulateClient`).
> - **LMB Hardware-Probe Note:** Do **not** drop `dxgi.dll` in the `larp-more-better` root directory (`%LOCALAPPDATA%\larp-more-better\dxgi.dll`). `larp-launcher.exe --hardware-json` will load a stray root `dxgi.dll` (e.g., OptiScaler), flooding stdout and breaking JSON parsing. LMB's real proxy slot is **`bin\dxgi.dll`**.

> [!IMPORTANT]
> **Huge Credit & Tribute to [`@hadobedo`](https://github.com/hadobedo/FruitBasket) - Creator of FruitBasket**
>
> FruitBowl would not exist without **[`hadobedo`](https://github.com/hadobedo/FruitBasket)**, who pioneered the original GTA VI PS5 **FruitBasket** custom phone app integration and its native 3D `RBF0` phone screen architecture. **FruitBowl** is a respectful Vodka / Xbox Series S (`1.0.2.1`) port that brings `@hadobedo`'s groundbreaking vision to PC via Vodka + VISE, paired with **iFruit Companion** real-smartphone mirroring. Please check out and star the original [**hadobedo/FruitBasket**](https://github.com/hadobedo/FruitBasket) repository!

Packaged as a single, self-contained **`FruitBowl/`** mod folder for **Americas Launcher / Vodka `mods\FruitBowl\`** - 1-click re-runnable installer & feature picker and 1-click clean uninstall.

---

## Showcase - Real Smartphone Mirroring (iFruit Companion IRL)

<p align="center">
  <img src="docs/screenshots/irl-companion-home.webp" width="760" alt="iFruit Companion IRL - Real Smartphone Mirroring GTA VI iFruit Home Screen" />
</p>

| Snapmatic Live Mirror (IRL) | In-Game Camera Viewfinder (IRL) | WhatUp Messages (IRL) |
| :---: | :---: | :---: |
| ![Snapmatic IRL](docs/screenshots/irl-companion-snapmatic.webp) | ![Camera IRL](docs/screenshots/irl-companion-camera.webp) | ![Messages IRL](docs/screenshots/irl-companion-messages.webp) |

## In-Game 3D Phone Screenshots

| 3D iFruit Home Grid (Circular FruitBowl Icon) | FruitBowl App Store |
| :---: | :---: |
| ![3D Home Grid](docs/screenshots/ingame-homescreen.webp) | ![App Store](docs/screenshots/app-store.webp) |

| Botfly - Live Spotify Music Player | Gaymo - 54-Achievement SumoNoir Tracker |
| :---: | :---: |
| ![Botfly Spotify](docs/screenshots/botfly-spotify.webp) | ![Gaymo Achievements](docs/screenshots/gaymo-achievements.webp) |

| Gaymo - Achievement Detail Page | Companion - Native Network Settings |
| :---: | :---: |
| ![Gaymo Detail](docs/screenshots/gaymo-detail.webp) | ![Companion Settings](docs/screenshots/companion-settings.webp) |

| Matcha - App Detail & Pinning | Ammu-Nation - Weapon & Ammo Mods |
| :---: | :---: |
| ![Matcha Detail](docs/screenshots/matcha-detail.webp) | ![Ammu-Nation](docs/screenshots/ammunation-mods.webp) |

---

## Features

### FruitBowl Hub & In-Game App Store
- **Clean 3D Home Grid**: Registers a single circular **FruitBowl** hub icon so other mods keep their home-screen slots free.
- **Native Home-Screen Hub & Live Update Check**: 4-column circular custom app launcher with an automatic `"Update available <ver>"` banner at the bottom of the App Store whenever a newer GitHub release is published.
- **On-Demand App Catalog**: Starts clean with **App Store** and **Companion** pre-installed - install or uninstall any app on demand without restarting the game.

### iFruit Companion (1:1 Real Smartphone Mirror & PWA)
Control Jason/Lucia's in-game iFruit directly from your real smartphone browser or installed Home Screen PWA (Firefox, Chrome, Safari) with zero perspective distortion and zero interference with your physical controller or keyboard:
- **Live Flat-Portrait MJPEG Streaming**: Captures the perspective-free in-game phone render target (`Local\iFruitCompanionFrame`) and streams it straight to your real phone with **Fit / Fill** scaling and fullscreen mode.
- **1:1 Touch, Swipe & Virtual Gamepad Injection**: Tap, swipe, and navigate menus directly on your real phone screen via a virtual SDL3 gamepad (`iFruit Companion Virtual Pad`) merged cleanly alongside DualSense / DualShock / 8BitDo / Xbox / KBM input.
- **Android-Style Navigation Bar**: Clean **Back**, **Lock**, and **Action (X)** bar that never blocks in-game contextual drawers, plus input guarding so taps only fire in-game while the phone is open.
- **Snapmatic Social Feed Swipe**: Swipe left/right on the Webphone while browsing the in-game social feed (`app_social_media`) to switch tabs via `LB` / `RB`. **(EXPERIMENTAL - MAY NOT WORK)**
- **Native Camera Deck**: Automatically adapts when you open the in-game Camera or Waink - drag-to-pan camera aiming, **Zoom In / Zoom Out**, **Selfie Flip (`R3`)**, a dedicated **Take Picture Shutter (`RT`)** that emulates the real in-game shutter trigger, instant **Save / Retake** toast controls, and a 1-tap Gallery shortcut.
- **In-Game Photo Gallery & Custom Lock Screen Wallpaper**:
  - Browse all of your in-game GTA VI Snapmatic photos directly from your real phone in a 3-column grid (auto-deduplicated to full-resolution `GA411_` JPEGs).
  - Open any photo in the **Fullscreen Lightbox** with pinch-to-zoom, double-tap zoom, swipe browsing, and **1-tap Download** straight to your real phone's camera roll.
  - Tap **Set Lock Screen** on any photo to apply it as your webphone's Lock Screen wallpaper (with a subtle darkened overlay so the clock, status bar, and fingerprint unlock ring stay crisp and legible), or reset it anytime from Settings.
- **Modern Phone Lock Screen**: Displays live time/date, Wi-Fi connection status, a fingerprint-style **Unlock** ring that pulls out the in-game phone automatically, and bottom **Gallery** & **Messages** quick-launch shortcuts.
- **Native In-Phone QR Pairing & Device Management**: Open **FruitBowl → Companion** inside GTA VI (or press `Shift+P` / Pause Menu → **iFruit Companion**) to display a live scannable QR code, switch live between **Local Wi-Fi HTTP (`:8765`)**, **Local Wi-Fi HTTPS (`:8766`)**, and **Tailscale HTTPS**, enter a custom LAN IP, or **Clear All Connected Devices** to rotate the session token.

### Built-In & Store FruitBowl Apps (8 Total)
- **Companion** - Native 3D Pair QR Code, live Network Mode switcher, and Clear All Connected Devices.
- **Botfly** - **Spotify Now Playing Controller**: Styled after Spotify's mobile player with centered album art card, live Track Title & Artist detection, scrubber bar, **Play/Pause** + **Prev / Next** transport controls, volume bar, and Spotify Desktop sync.
- **Fleeca** shows Cash, BuckMe and Stash. Play's balance screen is read-only. Existing BuckMe commands use VISE's game transactions. Refresh after booking to see the new balance. Wallet credits stop at $1,000,000.
- **Ricer** - **Street Tuner & Verified 1.0.2.1 Vehicle Spawner**: Single categorized **Spawn Vehicles** list (**Cars**, **Bikes**, **Air & Sea**) with 51 verified GTA VI `1.0.2.1` models (`VISE::_CREATE_VEHICLE`), **Disable Trackers / Theft** toggle, **Repair & Wash**, **Flip Upright**, momentum-preserving **Jump**, **Max 10x Nitrous**, and **150 MPH Launch Boost**.
- **Gaymo** - **54-Achievement SumoNoir Tracker**: Full 54-achievement list with live completion progress, unlock dates, and dedicated achievement detail pages powered by **SumoNoir Achievements**.
- **Enki** - **World, Weather, Tsunami & Chaos**: Control Leonida weather, time of day, Dynamic Flood / Tsunami / Ocean Beaufort / Puddles, Hurricane Wind, Ghost Town, and 3x Traffic Chaos.
- **Matcha** - **Wellness & God Mode**: 100% Health, 6-Zone Armor, Clear Wanted / 6-Star Wanted, **God Mode (Invincible)**, Infinite Stamina, No Ragdoll, Never Drown, and One-Punch (10x).
- **Ammu-Nation** - **Weapon & Ammo Mods**: Infinite Ammo, Explosive Ammo, Fire Ammo, Max Longarm Carry, 5x Outgoing Damage, and No Critical Hits Taken.

---

## First-Time Setup

### Step 1: Install VISE (Required)
FruitBowl requires **VISE (VI Script Engine)** (`vise-luau.asi` + `scripts/lib/vise_helpers.luau`) for 100% binary-verified GTA VI `1.0.2.1` Luau native execution.
- Install **VISE** first via **Americas Launcher / PortWatch (1-click)** or extract a VISE release into your Vodka `target\release\` directory.

### Step 2: Americas Launcher / Vodka `mods\FruitBowl\` 1-Click Install
1. Download **`FruitBowl-v1.2.5-PortWatch.zip`** from the [Releases](https://github.com/lethaltoast/FruitBowl/releases) page.
2. Extract the ZIP into your Vodka `mods\` folder (`%LOCALAPPDATA%\AmericasLauncher\sources\vodka\target\release\mods\`).
   - The ZIP contains **one clean top-level `FruitBowl/` folder**, creating `mods\FruitBowl\` with zero stray files!
3. Run the interactive installer & feature picker:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\mods\FruitBowl\install-fruitbowl.ps1
   ```
   Choose **`[1] Install / Update FruitBowl 3D Hub & Apps`** to deploy the VISE runtime hooks (`payload\plugins\ifruit-companion.asi` -> `plugins\`, `payload\scripts\fruitbowl.luau` + all 9 circular `payload\scripts\fruitbowl_icons\*.png` -> `scripts\`) while keeping all FruitBowl tools neatly inside `mods\FruitBowl\`.

### Step 3: Re-Runnable Feature Picker (`install-fruitbowl.ps1`)
You can re-run `mods\FruitBowl\install-fruitbowl.ps1` anytime to manage your setup:
- **`[1]` Install / Update FruitBowl** - Choose your install profile:
  - **`Full` (Default)**: All 8 apps + Companion + Spotify (Botfly) & SumoNoir (Gaymo) integrations.
  - **`CoreCompanion`**: Companion + all VISE-only apps (no 3rd-party dependencies).
  - **`ViseOnly`**: Only the custom in-game VISE apps (no Companion / no 3rd-party dependencies).
- **`[2]` Run Vodka Patcher** - Runs `patch-vodka-phone.ps1` to enable live flat-portrait iFruit Companion streaming.
- **`[3]` Configure Companion Network Mode** - Switch between **Local Wi-Fi HTTP (`:8765`)**, **Local Wi-Fi HTTPS (`:8766`)**, and **Tailscale HTTPS** (`%LOCALAPPDATA%\larp\ifruit_companion.json`).
- **`[4]` Uninstall FruitBowl cleanly** - Runs `uninstall-fruitbowl.ps1` to remove all FruitBowl files while preserving VISE and every other mod.

> **Unattended CLI flags:** Power users can also pass `-InstallOnly`, `-Profile <Full|CoreCompanion|ViseOnly>`, `-PatchVodka`, `-SkipPatch`, `-NetworkMode <lan_http|lan_https|tailscale>`, or `-VodkaDir <path>`.

### Step 4: Enable Live Flat-Portrait Streaming (`patch-vodka-phone.ps1`)
To stream the crisp flat-portrait phone render target (`Local\iFruitCompanionFrame`) from Vodka to your real smartphone, select option **`[2]`** in `install-fruitbowl.ps1` or run:
```powershell
powershell -ExecutionPolicy Bypass -File .\mods\FruitBowl\patch-vodka-phone.ps1
```
- Safely installs `vodka-bridge\phone_companion.rs` into `crates\larp-gpu\src\`, applies anchor-based hooks to `lib.rs`, `draw.rs`, and `host.rs`, and rebuilds `vodka.exe`.
- **100% idempotent** - safe to re-run after any **Vodka update** to restore the bridge cleanly.

### Step 5: Pair Your Smartphone (Local Wi-Fi or Tailscale)
1. Launch GTA VI via **Americas Launcher / Vodka** and open your in-game phone -> **FruitBowl** -> **Companion**.
2. **Local Wi-Fi Mode (`lan_http` / `lan_https`)**: Make sure your smartphone is on the same Wi-Fi/LAN as your PC and allow TCP ports `8765–8766` in Windows Firewall if prompted. Scan the QR code with your phone camera!
3. **Tailscale Mode (`tailscale`)**: Make sure **Tailscale** is running on both your PC and smartphone, select **Tailscale (HTTPS)** in option `[3]` (or toggle it live in-game), and scan the QR code to connect over HTTPS from anywhere on your tailnet.

---

## Optional Third-Party Mod Integrations

FruitBowl automatically detects and integrates with these community mods. None are bundled - please download and support their original authors:

| FruitBowl App | Optional Mod | Original Author / Repository |
| :--- | :--- | :--- |
| **Gaymo** | **SumoNoir Achievements** | [Sumo1433 / SumoNoir-Achievements](https://github.com/Sumo1433/SumoNoir-Achievements) |
| **Botfly** | **GTA-VI-Spotify-Radio** | [c4k3ss / GTA-VI-Spotify-Radio](https://github.com/c4k3ss/GTA-VI-Spotify-Radio) |

---

## Clean Package Layout

```text
mods/FruitBowl/
├── install-fruitbowl.ps1         # Interactive 1-click installer & re-runnable feature picker
├── uninstall-fruitbowl.ps1       # 1-click clean uninstaller (preserves VISE & other mods)
├── patch-vodka-phone.ps1         # Idempotent Vodka larp-gpu patcher for flat-portrait capture
├── fruitbowl-logo.png            # Circular FruitBowl logo
├── portwatch.json                # Americas Launcher / PortWatch manifest (v1.1.0)
├── README.md                     # Documentation
├── vodka-bridge/
│   └── phone_companion.rs        # Shared-memory phone capture bridge for Vodka
└── payload/
    ├── plugins/
    │   └── ifruit-companion.asi  # FruitBowl & iFruit Companion ASI plugin
    └── scripts/
        ├── fruitbowl.luau        # VISE Luau 3D hub, pinning & native bridge
        └── fruitbowl_icons/      # 9 circular 256x256 PNG app icons
```

---

## Build & Submit Your Own Custom App

Want to build an app for the **FruitBowl App Store**? Adding a new phone app takes 3 simple pieces:

### 1. Create a Circular 256×256 PNG Icon
Add a crisp `256×256` circular RGBA PNG icon under `payload/scripts/fruitbowl_icons/<yourapp>_icon.png`.

### 2. Add a `fruitbowl:cmd` Handler in `payload/scripts/fruitbowl.luau`
Register your app in `PIN_META` (for optional 2-slot home-screen pinning) and handle your custom command strings inside `fruitbowl:cmd` (always executing GTA VI `1.0.2.1` natives safely inside `vise.on_tick` using `ViseHelpers`):
```lua
-- Inside PIN_META:
myapp = {
    label = "MyApp",
    icon  = "fruitbowl_icons/myapp_icon.png",
},

-- Inside command dispatch (drained in vise.on_tick):
elseif cmd == "myapp_action" then
    -- Call binary-verified ViseHelpers natives here
    hud_toast("MyApp", "Action triggered!")
```

### 3. Add Your App to the Store Catalog
Define your app's Store entry (ID, display name, subtitle, description, and button actions that emit your `fruitbowl:cmd` payloads) in the FruitBowl app catalog (`rbf_patch.rs` / `game_hooks.rs`).

### 4. Submit to the Official FruitBowl App Store
Open a **Pull Request** or **App Submission Issue** on [`github.com/lethaltoast/FruitBowl`](https://github.com/lethaltoast/FruitBowl/issues) with:
- Your app ID, title, short description, and circular `256×256` PNG icon
- Your Luau handler snippet (using verified `1.0.2.1` `ViseHelpers` natives only, or include your required addons)
- Any optional third-party mod attribution links

---

## Architecture & Limitations (`3D RBF0` vs. 2D Overlays)

- **Why `3D RBF0`:** FruitBowl hooks GTA VI's `EV` and `LOAD` functions in `larp-image-*.dll` to inject native `RBF0` `UIScreen` trees directly into `app_sandbox` - so apps render inside Jason/Lucia's actual 3D phone (with real tilt, lighting, shadows, native focus rings, and 1:1 **iFruit Companion** mirroring).
- **Known Restrictions:**
  - `RBF0` screens are static UI trees, so actions that redraw text/toggles trigger a brief 1–2 frame scene reload flash.
  - `RBF0` `app_sandbox` screens cannot load arbitrary external PNG/JPEG/SVG bitmaps (such as live Spotify album art) or live video streams.
  - The **iFruit Companion** live phone stream requires running `patch-vodka-phone.ps1` (in-game 3D FruitBowl apps work without patching `vodka.exe`).
- **2D Overlay Disclaimer:** Other phone mods that draw floating **2D ImGui overlays** (via VISE's `on_open` callback) instead of rendering into the 3D phone render target will **not** appear in the iFruit Companion webphone mirror.

---

## Troubleshooting & Supported Versions

- **Tested Vodka & VISE Versions:** Developed & tested on **Vodka `v0.8.0-rc.1` → `v0.8.0` → `v0.8.1`** with **VISE `0.5.2`** (host ABI `1.6`, GTA VI Xbox Series S `1.0.2.1`) and the included `patch-vodka-phone.ps1` bridge.
- **"Couldn't open phone right now" / No connected devices:** The **iFruit Companion** live phone view & unlock state detection **require** running the Vodka patcher (`patch-vodka-phone.ps1`, option `[2]` in `install-fruitbowl.ps1`). Without it, Vodka does not publish the `Local\iFruitCompanionFrame` shared-memory stream or phone-visibility flag.
- **Tapping FruitBowl tile does nothing (`EV` / `LOAD` prologue mismatch):** Starting in **v1.2.0**, `ifruit-companion.asi` falls back from fixed RVAs to a **PE `.text` unique byte-signature scanner** so shifted Vodka builds (such as `0.7.6` or newer releases) hook automatically. If both checks still miss on a custom build, check `%LOCALAPPDATA%\larp\ifruit_events.log` - it now logs the exact 16 bytes found at each offset.

---

## Credits

- **Original Creator & Inspiration - [`@hadobedo`](https://github.com/hadobedo/FruitBasket)**: Massive thanks and full credit to **`hadobedo`** for creating the original GTA VI PS5 [**FruitBasket**](https://github.com/hadobedo/FruitBasket) mod and pioneering the native 3D `RBF0` phone screen architecture that made FruitBowl possible.
- **FruitBowl v1.2.0 & iFruit Companion** by **lethaltoast** (Vodka / Xbox Series S `1.0.2.1` port of **FruitBasket** + 1:1 real-smartphone Companion).
- Powered by **VISE** (`ViseHelpers`) and **Vodka** (`larp-gpu`).
- Optional integrations belong to their respective authors listed above.
