<p align="center"><img src="fruitbowl-logo.png" width="140" alt="FruitBowl Logo" /></p>

# FruitBowl v1.2.6 + iFruit Companion

Multi-runner PC port of **FruitBasket** for **GTA VI (`1.0.2.1`)** — built for **Vodka**, **larp-more-better (LMB)**, **VIctory-Bogdy**, and **PengVIn** (Windows/Proton). **Requires VISE v1.0.1.**

> [!IMPORTANT]
> **Huge Credit to [`@hadobedo`](https://github.com/hadobedo/FruitBasket) — Creator of FruitBasket**
>
> FruitBowl would not exist without **[`hadobedo`](https://github.com/hadobedo/FruitBasket)**, who pioneered the original GTA VI PS5 **FruitBasket** mod and its native 3D `RBF0` phone screen architecture. Please check out and star [**hadobedo/FruitBasket**](https://github.com/hadobedo/FruitBasket)!

---

## Showcase

### Real Smartphone Mirroring (iFruit Companion IRL)

<p align="center">
  <img src="docs/screenshots/irl-companion-home.webp" width="760" alt="iFruit Companion IRL - Real Smartphone Mirroring GTA VI iFruit Home Screen" />
</p>

| Snapmatic Live Mirror (IRL) | In-Game Camera Viewfinder (IRL) | WhatUp Messages (IRL) |
| :---: | :---: | :---: |
| ![Snapmatic IRL](docs/screenshots/irl-companion-snapmatic.webp) | ![Camera IRL](docs/screenshots/irl-companion-camera.webp) | ![Messages IRL](docs/screenshots/irl-companion-messages.webp) |

### In-Game 3D Phone

| 3D iFruit Home Grid | FruitBowl App Store |
| :---: | :---: |
| ![3D Home Grid](docs/screenshots/ingame-homescreen.webp) | ![App Store](docs/screenshots/app-store.webp) |

| Botfly — Spotify Music Player | Gaymo — 54-Achievement Tracker |
| :---: | :---: |
| ![Botfly Spotify](docs/screenshots/botfly-spotify.webp) | ![Gaymo Achievements](docs/screenshots/gaymo-achievements.webp) |

| Gaymo — Achievement Detail | Companion — Network Settings |
| :---: | :---: |
| ![Gaymo Detail](docs/screenshots/gaymo-detail.webp) | ![Companion Settings](docs/screenshots/companion-settings.webp) |

| Matcha — App Detail & Pinning | Ammu-Nation — Weapon & Ammo Mods |
| :---: | :---: |
| ![Matcha Detail](docs/screenshots/matcha-detail.webp) | ![Ammu-Nation](docs/screenshots/ammunation-mods.webp) |

---

## Features

### FruitBowl Hub & App Store
- **Single Circular Home Icon:** Registers one **FruitBowl** icon on the 3D iFruit grid so other mods keep their slots.
- **4-Column Custom App Hub:** Launch or install/uninstall apps on demand with an automatic `"Update available <ver>"` banner at the bottom of the store.

### iFruit Companion (1:1 Real Smartphone Mirror & PWA)
- **Live Flat-Portrait MJPEG Streaming:** Perspective-free capture (`Local\iFruitCompanionFrame`) on **Vodka**, **LMB**, and **VIctory-Bogdy** with Fit/Fill scaling and fullscreen mode.
- **1:1 Touch, Swipe & Virtual Gamepad:** Tap, swipe, and navigate directly from your phone browser/PWA via a merged SDL3 virtual pad (works alongside DualSense / Xbox / 8BitDo / KBM).
- **Camera Deck:** Drag-to-pan aim, zoom, selfie flip (`R3`), shutter (`RT`), Save/Retake, and Gallery shortcut.
- **Gallery & Lock Screen:** Browse and download Snapmatic photos, set any photo as your Lock Screen wallpaper, and unlock straight into the in-game phone (auto-locks when stowed).
- **QR Pairing & Security:** In-phone QR code (`FruitBowl → Companion`), live switching between **Local Wi-Fi HTTP (`:8765`)**, **HTTPS (`:8766`)**, and **Tailscale HTTPS**, plus **Clear All Connected Devices**.
- **Snapmatic Social Feed Swipe:** Swipe left/right to switch tabs via `LB`/`RB` *(experimental)*.

### Included Apps
- **Companion** — Live QR pairing, network mode switcher, and device reset.
- **Botfly** — Spotify Now Playing controller with album art, scrubber, Play/Pause/Prev/Next, and volume *(pairs with [GTA-VI-Spotify-Radio](https://github.com/c4k3ss/GTA-VI-Spotify-Radio))*.
- **Fleeca** — Live Cash / BuckMe / Stash balance cards, `-`/`+` stepper (`$100`–`$1M`), and instant transfers.
- **Ricer** — 51 verified `1.0.2.1` vehicles (**Cars**, **Bikes**, **Air & Sea**), Disable Trackers, Repair/Wash, Flip, Jump, 10x Nitrous, and 150 MPH Launch Boost.
- **Gaymo** — Full 54-achievement **SumoNoir** tracker with detail pages *(runner-aware; pairs with [SumoNoir-Achievements](https://github.com/Sumo1433/SumoNoir-Achievements))*.
- **Enki** — Weather, time of day, flood/tsunami/ocean levels, hurricane wind, Ghost Town, and 3x traffic chaos.
- **Matcha** — Full health, 6-zone armor, clear/6-star wanted, God Mode, infinite stamina, no ragdoll, never drown, and 10x One-Punch.
- **Ammu-Nation** — One-tap **Refill All Ammo**, 31 verified GTA VI `1.0.2.1` weapons & throwables organized by category (**Pistols & Revolvers**, **SMGs**, **Rifles**, **Shotguns**, **Snipers & Heavy**, **Throwables & Melee**), infinite/explosive/fire ammo, max longarm carry, 5x damage, and crit immunity.
- **[vcOS](https://github.com/lethaltoast/vcOS)** — Scan filter (**All / Peds / Vehicles**), scan radius, UI scale (**80%–145%**), clean `Recent Activity` log, and **ZeroDay Contracts**:
  - **Hack Credentials (`$`):** Find & hack a Fokk/vcOS target with `[X]` inside a 16m blue/red AOE ring.
  - **Eliminate a Target (`$$`):** Eliminate a high-profile Fokk/vcOS target (Shock Phone won't complete it).
  - **Sabotage a Vehicle (`$$$`):** Locate and destroy the marked surveillance vehicle any way you see fit.
- **[Minimap Blips](https://github.com/lethaltoast/MinimapBlips)** — Live phone toggles for **Armed Peds (Gold)**, **Hostile Enemies (Red)**, **Police (Flashing Red/Blue)**, and **Story Characters (Pink)**.

---

## First-Time Setup (Per Runner)

> **Requirement for all runners:** Install **VISE v1.0.1** first (via **Americas Launcher / PortWatch** or by extracting the VISE bundle into your runner folder containing `vise_core.dll`).

Download **`FruitBowl-v1.2.6.zip`** from [Releases](https://github.com/lethaltoast/FruitBowl/releases), extract it into your runner's `mods\FruitBowl\` folder, and run `install-fruitbowl.ps1`:

### Vodka (Americas Launcher)
```powershell
cd "$env:LOCALAPPDATA\AmericasLauncher\sources\vodka\target\release"
powershell -ExecutionPolicy Bypass -File .\mods\FruitBowl\install-fruitbowl.ps1
```
- Choose **`[1]`** to install FruitBowl (`Full`, `CoreCompanion`, or `ViseOnly`).
- Choose **`[2]`** to run `patch-vodka-phone.ps1` for live flat-portrait web-phone streaming (re-run after Vodka updates).

### larp-more-better (LMB / CNF)
```powershell
cd "$env:LOCALAPPDATA\larp-more-better\bin"
powershell -ExecutionPolicy Bypass -File .\mods\FruitBowl\install-fruitbowl.ps1
```
- Choose **`[1]`** to install FruitBowl, then run `patch-lmb-phone.ps1` (if included in your package) to enable native flat-portrait streaming.
- **Important:** Never drop `dxgi.dll` into the LMB root folder (`%LOCALAPPDATA%\larp-more-better\dxgi.dll`) — LMB's real proxy slot is **`bin\dxgi.dll`**.

### VIctory-Bogdy
```powershell
cd "$env:LOCALAPPDATA\VIctoryBogdy"
powershell -ExecutionPolicy Bypass -File .\mods\FruitBowl\install-fruitbowl.ps1
```
- Choose **`[1]`** to install FruitBowl, then run `patch-bogdy-phone.ps1` (if included) to enable native flat-portrait streaming.

### PengVIn (Windows / Proton)
- Install FruitBowl into your PengVIn runner directory (in-game 3D apps work natively).
- Because PengVIn has no public Vulkan runtime source, native flat-portrait capture isn't possible — use **`Publish-iFruitScreen.ps1`** (`-PickCrop` / `-Start` / `-Stop`) as the screen-crop fallback for the web-phone mirror. Do **not** run it alongside a natively patched runner.

### Pairing Your Phone
1. Open your in-game phone → **FruitBowl → Companion** (or press `Shift+P`).
2. **Local Wi-Fi (`:8765` / `:8766`):** Same Wi-Fi/LAN as your PC (allow TCP `8765–8766` in Windows Firewall if prompted), then scan the QR code.
3. **Tailscale:** Run Tailscale on PC & phone, switch to **Tailscale (HTTPS)** in Companion settings, and scan the QR code.

### Clean Uninstall
```powershell
powershell -ExecutionPolicy Bypass -File .\mods\FruitBowl\uninstall-fruitbowl.ps1
```
*(Preserves VISE and all other installed mods.)*

---

## Known Issues & Restrictions

- **3D `RBF0` Architecture:** FruitBowl injects native `RBF0` screens inside the real 3D phone (`app_sandbox`).
  - Redrawing text/toggles causes a brief 1–2 frame scene reload flash.
  - `RBF0` screens cannot load arbitrary external PNG/JPEG/SVG bitmaps (e.g., live Spotify album art) or live video streams.
  - 2D ImGui overlay mods will **not** appear in the iFruit Companion web-phone mirror.
- **No Native Flat Stream Without Patching:** In-game 3D FruitBowl apps work without patching your runner exe, but the **iFruit Companion** web-phone requires running the runner's patcher (`patch-vodka-phone.ps1` / `patch-lmb-phone.ps1` / `patch-bogdy-phone.ps1`) or `Publish-iFruitScreen.ps1` on PengVIn.
- **LMB Root `dxgi.dll` Conflict:** Placing `dxgi.dll` in LMB's root directory breaks `larp-launcher.exe --hardware-json`. Always keep it inside `bin\`.
- **Snapmatic Feed Swipe:** Experimental; may not work consistently on every build.
- **Troubleshooting Hooks:** If tapping the FruitBowl tile does nothing, check `%LOCALAPPDATA%\larp\ifruit_events.log` for the exact hook offsets/bytes detected.

---

## Build & Submit Your Own App

1. **Icon:** Add a `256×256` circular RGBA PNG under `payload/scripts/fruitbowl_icons/<yourapp>_icon.png`.
2. **Luau Handler:** Register your app in `payload/scripts/fruitbowl.luau` and handle its `fruitbowl:cmd` strings safely inside `vise.on_tick` using `ViseHelpers`.
3. **Store Entry:** Add your app's metadata & button actions to `rbf_patch.rs` / `game_hooks.rs`.
4. **Submit:** Open a **Pull Request** or **Issue** on [github.com/lethaltoast/FruitBowl](https://github.com/lethaltoast/FruitBowl/issues) with your app ID, title, short description, `256×256` icon, Luau handler, and any third-party credits.

---

## Credits & Companion Mods

- **Original Creator — [`@hadobedo`](https://github.com/hadobedo/FruitBasket):** Created the original GTA VI PS5 **FruitBasket** mod and 3D `RBF0` architecture.
- **FruitBowl & iFruit Companion:** **lethaltoast**
- **Companion Mods:**
  - [**vcOS**](https://github.com/lethaltoast/vcOS) — Watch Dogs ped/vehicle hacking & ZeroDay HUD
  - [**Minimap Blips**](https://github.com/lethaltoast/MinimapBlips) — Tactical minimap threat blips
- **Optional Third-Party Integrations** *(not bundled — support the original authors)*:
  - **Gaymo** → [Sumo1433 / SumoNoir-Achievements](https://github.com/Sumo1433/SumoNoir-Achievements)
  - **Botfly** → [c4k3ss / GTA-VI-Spotify-Radio](https://github.com/c4k3ss/GTA-VI-Spotify-Radio)
- **Powered by:** **VISE** (`ViseHelpers`) and **Vodka / LMB / VIctory-Bogdy**.
