# FruitBowl

Custom in-game iFruit hub, **ZeroDay Contracts**, **Ammu-Nation Arsenal**, **Blips**, and companion web-phone bridge for **GTA VI (VISE v1.0.1)**.

## Features
- **FruitBowl App Store & Hub:** Native phone hub for installing and launching custom apps (**Ricer**, **Matcha**, **Ammu-Nation**, **Enki**, **Fleeca**, [**vcOS**](https://github.com/lethaltoast/vcOS), [**Blips**](https://github.com/lethaltoast/MinimapBlips)).
- **ZeroDay Contracts (via [vcOS](https://github.com/lethaltoast/vcOS) app):**
  - **Hack Credentials (`$`):** Find a Fokk / vcOS target, open vcOS, press `[X] Hack Credentials`, and stay inside the 16m blue/red AOE ring.
  - **Eliminate a Target (`$$`):** Eliminate a high-profile Fokk / vcOS operative (Shock Phone alone won't finish it).
  - **Sabotage a Vehicle (`$$$`):** Locate and destroy the marked surveillance vehicle any way you see fit.
  - Randomized BuckMe payouts, live `"Contract Target"` pink blip, consistent target profiles, and custom SFX.
- **Ammu-Nation:** One-tap **Refill All Ammo** plus 31 verified GTA VI `1.0.2.1` weapons & throwables organized by category.
- **Blips App ([Minimap Blips](https://github.com/lethaltoast/MinimapBlips)):** Toggle **Armed Peds (Gold)**, **Hostile Enemies (Red)**, **Police (Flashing Red/Blue)**, and **Story Characters (Pink)** live from your phone.
- **Web-Phone Companion:** Live phone streaming & touch control from your browser/mobile over local LAN (supports **Vodka**, **larp-more-better**, and **VIctory-Bogdy**).

## Quick Install
Requires **VISE v1.0.1**.

1. Download the release ZIP and extract it.
2. Run the installer and pick your runner:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install-fruitbowl.ps1
   ```
   Supported runners: **Vodka**, **larp-more-better (LMB)**, **VIctory-Bogdy** *(PengVIn uses screen-crop fallback for the web-phone)*.
3. **Important (LMB users):** Never place `dxgi.dll` in the LMB root folder — LMB's proxy slot is `bin\dxgi.dll`.
4. To uninstall cleanly:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\uninstall-fruitbowl.ps1
   ```

## Compatibility
- Tested with **VISE v1.0.1** on GTA VI `1.0.2.1`.
- Keep `ifruit-companion.asi` in `<Runner>\plugins\` and scripts in `<Runner>\scripts\`.
