<p align="center"><img src="fruitbowl-logo.png" width="140" alt="FruitBowl Logo" /></p>

# FruitBowl v1.1.0 (Vodka Port of FruitBasket) + iFruit Companion

**FruitBowl v1.1.0** is a **Vodka port of [FruitBasket](https://github.com/hadobedo/FruitBasket) for GTA VI (Xbox Series S `1.0.2.1`)**, bundled with **iFruit Companion** — letting you **mirror and control Jason & Lucia's in-game 3D iFruit phone 1:1 from your real smartphone** over Local Wi-Fi or Tailscale!

> [!IMPORTANT]
> **Huge Credit & Tribute to [`@hadobedo`](https://github.com/hadobedo/FruitBasket) — Creator of FruitBasket**
>
> FruitBowl would not exist without **[`hadobedo`](https://github.com/hadobedo/FruitBasket)**, who pioneered the original GTA VI PS5 **FruitBasket** custom phone app integration and its native 3D `RBF0` phone screen architecture. **FruitBowl** is a respectful Vodka / Xbox Series S (`1.0.2.1`) port that brings `@hadobedo`'s groundbreaking vision to PC via Vodka + VISE, paired with **iFruit Companion** real-smartphone mirroring. Please check out and star the original [**hadobedo/FruitBasket**](https://github.com/hadobedo/FruitBasket) repository!

Packaged as a single, self-contained **`FruitBowl/`** mod folder for **Americas Launcher / Vodka `mods\FruitBowl\`** — zero scattered files, 1-click re-runnable installer & feature picker, and 1-click clean uninstall.

---

## Showcase — Real Smartphone Mirroring (iFruit Companion IRL)

<p align="center">
  <img src="docs/screenshots/irl-companion-home.webp" width="760" alt="iFruit Companion IRL — Real Smartphone Mirroring GTA VI iFruit Home Screen" />
</p>

| Snapmatic Live Mirror (IRL) | In-Game Camera Viewfinder (IRL) | WhatUp Messages (IRL) |
| :---: | :---: | :---: |
| ![Snapmatic IRL](docs/screenshots/irl-companion-snapmatic.webp) | ![Camera IRL](docs/screenshots/irl-companion-camera.webp) | ![Messages IRL](docs/screenshots/irl-companion-messages.webp) |

## In-Game 3D Phone Screenshots

| 3D iFruit Home Grid (Circular FruitBowl Icon) | FruitBowl App Store |
| :---: | :---: |
| ![3D Home Grid](docs/screenshots/ingame-homescreen.webp) | ![App Store](docs/screenshots/app-store.webp) |

| Botfly — Live Spotify Music Player | Gaymo — 54-Achievement SumoNoir Tracker |
| :---: | :---: |
| ![Botfly Spotify](docs/screenshots/botfly-spotify.webp) | ![Gaymo Achievements](docs/screenshots/gaymo-achievements.webp) |

| Gaymo — Achievement Detail Page | Companion — Native Network Settings |
| :---: | :---: |
| ![Gaymo Detail](docs/screenshots/gaymo-detail.webp) | ![Companion Settings](docs/screenshots/companion-settings.webp) |

| Matcha — App Detail & Pinning | Ammu-Nation — Weapon & Ammo Mods |
| :---: | :---: |
| ![Matcha Detail](docs/screenshots/matcha-detail.webp) | ![Ammu-Nation](docs/screenshots/ammunation-mods.webp) |

---

## Features

### FruitBowl Hub & In-Game App Store
- **Clean 3D Home Grid**: Registers a single circular **FruitBowl** hub icon on slot 12 so other mods keep their slots free.
- **2-Slot Home Screen Pinning**: Pin up to **2 favorite apps** directly onto Jason/Lucia's 3D iFruit Home Screen (slots 13–14) and swap them anytime inside the App Store.
- **On-Demand App Catalog**: Starts clean with **App Store** and **Companion** pre-installed — install or uninstall any app on demand without restarting the game.

### iFruit Companion (1:1 Real Smartphone Mirror)
- **Live Flat-Portrait Streaming**: Streams the crisp flat-portrait in-game iFruit render target (`Local\iFruitCompanionFrame`) straight to your real smartphone browser/PWA with 1:1 touch & navigation control.
- **QR Pairing**: Open **Companion** in-game (or the desktop QR window) to scan the live QR code and pair instantly over Local Wi-Fi or Tailscale.
- **Gallery Wallpapers**: Upload or pick custom photos from your real phone gallery to use as your in-game iFruit wallpaper.
- **Camera Controls**: Trigger and control in-game phone camera actions directly from your paired smartphone.
- **Flexible Network Modes**: Switch live between **Local Wi-Fi HTTP (`:8765`)**, **Local Wi-Fi HTTPS (`:8766`)**, and **Tailscale HTTPS** (`*.ts.net`) from the installer, desktop window, or in-game Companion app.

### Built-In FruitBowl Apps
- **Botfly** — **Spotify Music Player**: Live Now Playing display and media transport controls (Play/Pause, Next, Previous) with automatic optional **GTA-VI-Spotify-Radio** integration.
- **Gaymo** — **54-Achievement SumoNoir Tracker**: Full 54-achievement list with live completion progress, unlock dates, and dedicated achievement detail pages powered by **SumoNoir Achievements**.
- **Enki** — **World, Weather, Tsunami & Chaos**: Control Leonida weather, time of day, Dynamic Flood / Tsunami / Ocean Beaufort / Puddles, Hurricane Wind, Ghost Town, and 3x Traffic Chaos.
- **Ricer** — **Street Tuner**: Instant **Repair & Wash Whip**, **Flip Upright**, **Smooth Hydraulic Car Hop**, **Max 10x Nitrous**, and **150 MPH Launch Boost**.
- **Matcha** — **Wellness & Perks**: 100% Health, 6-Zone Armor, Clear Wanted / 6-Star Wanted, Infinite Stamina, No Ragdoll, Never Drown, and One-Punch.
- **Ammu-Nation** — **Weapon & Ammo Mods**: Infinite Ammo, Explosive Ammo, Fire Ammo, Max Longarm Carry, 5x Outgoing Damage, and No Critical Hits Taken.

---

## First-Time Setup

### Step 1: Install VISE (Required)
FruitBowl requires **VISE (VI Script Engine)** (`vise-luau.asi` + `scripts/lib/vise_helpers.luau`) for 100% binary-verified GTA VI `1.0.2.1` Luau native execution.
- Install **VISE** first via **Americas Launcher / PortWatch (1-click)** or extract a VISE release into your Vodka `target\release\` directory.

### Step 2: Americas Launcher / Vodka `mods\FruitBowl\` 1-Click Install
1. Download **`FruitBowl-v1.1.0-PortWatch.zip`** from the [Releases](https://github.com/lethaltoast/FruitBowl/releases) page.
2. Extract the ZIP into your Vodka `mods\` folder (`%LOCALAPPDATA%\AmericasLauncher\sources\vodka\target\release\mods\`).
   - The ZIP contains **one clean top-level `FruitBowl/` folder**, creating `mods\FruitBowl\` with zero stray files!
3. Run the interactive installer & feature picker:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\mods\FruitBowl\install-fruitbowl.ps1
   ```
   Choose **`[1] Install / Update FruitBowl 3D Hub & Apps`** to deploy the VISE runtime hooks (`payload\plugins\ifruit-companion.asi` -> `plugins\`, `payload\scripts\fruitbowl.luau` + all 9 circular `payload\scripts\fruitbowl_icons\*.png` -> `scripts\`) while keeping all FruitBowl tools neatly inside `mods\FruitBowl\`.

### Step 3: Re-Runnable Feature Picker (`install-fruitbowl.ps1`)
You can re-run `mods\FruitBowl\install-fruitbowl.ps1` anytime to manage your setup:
- **`[1]` Install / Update FruitBowl 3D Hub & Apps** — Deploys/updates the plugin, Luau script, and all 9 circular PNG icons, while auto-detecting VISE and optional mods.
- **`[2]` Run Vodka Patcher** — Runs `patch-vodka-phone.ps1` to enable live flat-portrait iFruit Companion streaming.
- **`[3]` Configure Companion Network Mode** — Switch between **Local Wi-Fi HTTP (`:8765`)**, **Local Wi-Fi HTTPS (`:8766`)**, and **Tailscale HTTPS** (`%LOCALAPPDATA%\larp\ifruit_companion.json`).
- **`[4]` Uninstall FruitBowl cleanly** — Runs `uninstall-fruitbowl.ps1` to remove all FruitBowl files while preserving VISE and every other mod.

> **Unattended CLI flags:** Power users can also pass `-InstallOnly`, `-PatchVodka`, `-SkipPatch`, `-NetworkMode <lan_http|lan_https|tailscale>`, or `-VodkaDir <path>`.

### Step 4: Enable Live Flat-Portrait Streaming (`patch-vodka-phone.ps1`)
To stream the crisp flat-portrait phone render target (`Local\iFruitCompanionFrame`) from Vodka to your real smartphone, select option **`[2]`** in `install-fruitbowl.ps1` or run:
```powershell
powershell -ExecutionPolicy Bypass -File .\mods\FruitBowl\patch-vodka-phone.ps1
```
- Safely installs `vodka-bridge\phone_companion.rs` into `crates\larp-gpu\src\`, applies anchor-based hooks to `lib.rs`, `draw.rs`, and `host.rs`, and rebuilds `vodka.exe`.
- **100% idempotent** — safe to re-run after any **Vodka update** to restore the bridge cleanly.

### Step 5: Pair Your Smartphone (Local Wi-Fi or Tailscale)
1. Launch GTA VI via **Americas Launcher / Vodka** and open your in-game phone -> **FruitBowl** -> **Companion**.
2. **Local Wi-Fi Mode (`lan_http` / `lan_https`)**: Make sure your smartphone is on the same Wi-Fi/LAN as your PC and allow TCP ports `8765–8766` in Windows Firewall if prompted. Scan the QR code with your phone camera!
3. **Tailscale Mode (`tailscale`)**: Make sure **Tailscale** is running on both your PC and smartphone, select **Tailscale (HTTPS)** in option `[3]` (or toggle it live in-game), and scan the QR code to connect over HTTPS from anywhere on your tailnet.

---

## Optional Third-Party Mod Integrations

FruitBowl automatically detects and integrates with these community mods. None are bundled — please download and support their original authors:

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

## Credits

- **Original Creator & Inspiration — [`@hadobedo`](https://github.com/hadobedo/FruitBasket)**: Massive thanks and full credit to **`hadobedo`** for creating the original GTA VI PS5 [**FruitBasket**](https://github.com/hadobedo/FruitBasket) mod and pioneering the native 3D `RBF0` phone screen architecture that made FruitBowl possible.
- **FruitBowl v1.1.0 & iFruit Companion** by **lethaltoast** (Vodka / Xbox Series S `1.0.2.1` port of **FruitBasket** + 1:1 real-smartphone Companion).
- Powered by **VISE** (`ViseHelpers`) and **Vodka** (`larp-gpu`).
- Optional integrations belong to their respective authors listed above.
