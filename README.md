# FruitBowl + iFruit Companion

**FruitBowl** is a **Vodka port/fork of FruitBasket for GTA VI (Xbox Series S `1.0.2.1`)**, bundled with **iFruit Companion** — letting you **control your in-game GTA VI phone 1:1 from your real smartphone** over your local network!

Built for **Vodka** (`larp-gpu`) + **VISE**, with **1-click Americas Launcher / PortWatch** installation and a smart PowerShell installer.

---

## What's Included

### 1. FruitBowl In-Game App Store
- **Clean Home Grid**: Registers a single `FruitBowl` tile on slot 12, with up to **2 user-pinned home-screen shortcuts** managed right from the App Store.
- **Pre-Installed Core**: Starts clean with only **App Store** and **Companion** installed — install or uninstall any other app on demand:
  - **Companion** — Live QR pairing, PIN security, and real-time flat-portrait phone streaming to your real smartphone.
  - **Matcha** — Wellness & God Perks (100% HP, 6-Zone Armor, Clear Wanted / 6-Star, Infinite Stamina, No Ragdoll, Never Drown, One-Punch).
  - **Ammu-Nation** — Instant weapon loadouts, Infinite / Explosive / Fire Ammo, 5x Damage, No Critical Hits.
  - **Enki** — Leonida World & Disasters (Weather, Clock, Dynamic Flood / Ocean Beaufort / Puddles, Hurricane Wind, Ghost Town, 3x Traffic Chaos).
  - **Ricer** — Street Tuner (Repair, Flip, Nitrous, Boost, Locks, Smooth Hydraulic Hop, Waypoint Teleport, Refuel, All Lights, Seatbelt).
  - **Catfish** — Character & Ped Toolkit (safe async Jason/Lucia model swap, random outfit, clean/heal, bodyguard spawn) + optional **Modmee** integration.
  - **Gaymo** — Live achievements & completion progress hub + optional **SumoNoir Achievements** integration.
  - **Botfly** — Now Playing & media transport controls + optional **GTA-VI-Spotify-Radio** integration.

### 2. iFruit Companion (Real Smartphone 1:1 Control)
- Open **Companion** on your in-game phone (or press the companion hotkey) to display the live QR code and PIN.
- Scan the QR code with your physical smartphone on the same Wi-Fi/LAN to stream the **flat-portrait in-game iFruit screen** and tap/navigate it 1:1 from your hand!

---

## First-Time Setup

### Step 1: Install VISE (Required)
FruitBowl requires **VISE (VI Script Engine)** (`vise-luau.asi` + `scripts/lib/vise_helpers.luau`) for 100% binary-verified GTA VI `1.0.2.1` Luau native execution.
- Install **VISE** first via **Americas Launcher / PortWatch (1-click)** or extract a VISE release into your Vodka `target\release\` directory.

### Step 2: Install FruitBowl (Choose One)

#### Option A: Smart 1-Click Installer (`install-fruitbowl.ps1`)
1. Download and extract **`FruitBowl-v1.0.0-PortWatch.zip`** from the [Releases](https://github.com/lethaltoast/FruitBowl/releases) page.
2. Run the smart installer:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install-fruitbowl.ps1
   ```
   The installer automatically:
   - Detects `%LOCALAPPDATA%\AmericasLauncher\sources\vodka\target\release` (or pass `-VodkaDir <path>`).
   - Detects and preserves your existing **VISE** installation (or installs VISE automatically if you place a `vise\` folder next to the script).
   - Installs FruitBowl's managed mod folder in **`mods\FruitBowl\`** (installer, uninstaller, Vodka patcher, bridge source, manifest, and docs) so everything is easy to find, update, or remove from one place.
   - Deploys VISE's required runtime hooks into `plugins\ifruit-companion.asi`, `scripts\fruitbowl.luau`, and all 10 `scripts\fruitbowl_icons\*.png` (VISE automatically loads `.asi` plugins from `plugins/` and Luau scripts from `scripts/`).
   - Checks for optional third-party mods (`Achievements.dll`, `modmee.asi`, `vi_radio.asi`) and reports which integrations are ready.
   - Offers to run `patch-vodka-phone.ps1` right away (pass `-PatchVodka` to run unattended, or `-SkipPatch` to skip).

#### Folder Layout & 1-Click Uninstall
Why are files in both `mods\FruitBowl\` and `plugins/` + `scripts/`?
- **VISE** requires runtime `.asi` plugins in `plugins/` and Luau scripts/icons in `scripts/` to load automatically on game launch.
- **`mods\FruitBowl\`** keeps all FruitBowl management tools (`install-fruitbowl.ps1`, `uninstall-fruitbowl.ps1`, `patch-vodka-phone.ps1`, `vodka-bridge\phone_companion.rs`, `portwatch.json`, `README.md`) cleanly organized in one folder.
- To **uninstall FruitBowl cleanly** at any time (removing `plugins\ifruit-companion.asi`, `scripts\fruitbowl.luau`, `scripts\fruitbowl_icons\`, and `mods\FruitBowl\` while preserving VISE and all other mods):
  ```powershell
  powershell -ExecutionPolicy Bypass -File .\mods\FruitBowl\uninstall-fruitbowl.ps1
  ```

#### Option B: Americas Launcher / PortWatch (1-Click ZIP)
1. Open **Americas Launcher** -> **Mods / PortWatch**.
2. Install **FruitBowl** from `https://github.com/lethaltoast/FruitBowl` (or import `FruitBowl-v1.0.0-PortWatch.zip`).
3. Run `patch-vodka-phone.ps1` once (see Step 3) to enable flat-portrait Companion streaming.

### Step 3: Enable Live Flat-Portrait Companion Streaming (`patch-vodka-phone.ps1`)
To stream the crisp flat-portrait phone render target (`Local\iFruitCompanionFrame`) from Vodka to your real smartphone:
```powershell
powershell -ExecutionPolicy Bypass -File .\patch-vodka-phone.ps1
```
- Safely installs `vodka-bridge\phone_companion.rs` into `crates\larp-gpu\src\`, applies anchor-based hooks to `lib.rs`, `draw.rs`, and `host.rs`, and rebuilds `vodka.exe`.
- **100% idempotent** — re-run `patch-vodka-phone.ps1` anytime after a **Vodka update** to restore the bridge cleanly.

---

## Optional Third-Party Mod Integrations

FruitBowl detects and integrates with these community mods automatically. None are bundled — please download and support their original authors:

| FruitBowl App | Optional Mod | Original Author / Repository |
| :--- | :--- | :--- |
| **Gaymo** | **SumoNoir Achievements** | [Sumo1433 / SumoNoir-Achievements](https://github.com/Sumo1433/SumoNoir-Achievements) |
| **Catfish** | **Modmee Character Editor** | [Modmee / modmee-character-editor](https://github.com/Modmee/modmee-character-editor) |
| **Botfly** | **GTA-VI-Spotify-Radio** | [c4k3ss / GTA-VI-Spotify-Radio](https://github.com/c4k3ss/GTA-VI-Spotify-Radio) |

---

## Create & Submit Your Own Custom App

Want to build an app for the **FruitBowl App Store**? Adding a new phone app takes 3 simple pieces:

### 1. Create a 256×256 PNG Icon
Add a crisp `256×256` RGBA PNG icon under `scripts/fruitbowl_icons/<yourapp>_icon.png`.

### 2. Add a `fruitbowl:cmd` Handler in `scripts/fruitbowl.luau`
Register your app in `PIN_META` (for optional home-screen pinning) and handle your custom command strings inside `fruitbowl:cmd` (always executing GTA VI `1.0.2.1` natives safely inside `vise.on_tick` using `ViseHelpers`):
```lua
-- Inside PIN_META:
myapp = {
    title = "MyApp",
    icon  = "scripts/fruitbowl_icons/myapp_icon.png",
},

-- Inside command dispatch (drained in vise.on_tick):
elseif cmd == "myapp_action" then
    -- Call binary-verified ViseHelpers natives here
    notify("MyApp action triggered!")
```

### 3. Add Your App to the Store Catalog
Define your app's Store entry (ID, display name, subtitle, description, and button actions that emit your `fruitbowl:cmd` payloads) in the FruitBowl app catalog (`rbf_patch.rs` / `game_hooks.rs`).

### 4. Submit to the Official FruitBowl App Store
Open a **Pull Request** or **Feature / App Submission Issue** on [`github.com/lethaltoast/FruitBowl`](https://github.com/lethaltoast/FruitBowl/issues) with:
- Your app ID, title, short description, and `256×256` PNG icon
- Your Luau handler snippet (using verified `1.0.2.1` `ViseHelpers` natives only)
- Any optional third-party mod attribution links

---

## Credits

- **FruitBowl & iFruit Companion** by **lethaltoast** (Vodka port/fork of **FruitBasket** for GTA VI `1.0.2.1`).
- Powered by **VISE** (`ViseHelpers`) and **Vodka** (`larp-gpu`).
- Optional integrations belong to their respective authors listed above.
