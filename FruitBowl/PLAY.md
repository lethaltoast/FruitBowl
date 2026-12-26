# FruitBowl 1.3.0 • Play

Play adds an in-game phone screen for driving jobs, vehicle favourites and a one-button arcade game. It runs on GTA VI 1.0.2.1 with [VISE 0.9.10](https://github.com/letilav0/VISE/releases/tag/v0.9.10), including the standard Luau, GameUI, HUD and phone libraries. vcOS 1.1.0 is optional. This standalone package contains no companion plugin or network configuration.

## Install or roll back

Close the game and back up your save. In the extracted FruitBowl folder, run the following in PowerShell, using the folder containing the runner's plugins and scripts.

```powershell
.\install-play.ps1 -RunnerDir 'D:\Games\Runner'
```

Add `-WhatIf` to preview. The installer backs up the existing entry script, Play library and Ricer icon under `mods\FruitBowl-Play-backup`. It only updates these gameplay files. Keep the extracted package. Use the same command with `-Undo` to restore the original files. If the files have since been edited, reinstall and rollback both stop to protect those edits. Keep any edits elsewhere before restoring the package files. The existing full-package installer is separate.

## Play

Open the in-game phone and select **Play** using the Ricer icon. If a home slot or app events are unavailable, use **LB + D-pad Down** or **Shift + G** while the phone is open. Use Up / Down, A or Enter and B or Backspace. Play uses VISE's phone-screen overlay. It closes when the phone is stowed. Accepted jobs continue in the world.

- **Dispatch → Courier** requires the driver's seat and a map pin 250 m to 8 km away. Start the job, stow the phone and reach the original pin in the same vehicle. The timer allows 30 seconds plus one second per 12 m of direct distance. Arrive within 22 m to collect $100 plus $0.32 per metre of direct distance, rounded down. Protect engine health for a 25% bonus. Changing drivers or vehicles, a large position jump, or more than five seconds out of the vehicle cancels the run. The wallet cap is $1,000,000.
- **Dispatch → Air support** is available during an active chase. Stay at or above 45 km/h for 15 continuous seconds and cover at least 150 m during that streak. Complete it within 45 seconds to request wanted-level clearance. Slowing resets the streak. Reopen Dispatch to cancel either job.
- **Garage** saves three vehicle model IDs. Change slot with Left / Right. Confirm before replacing. Delivery requests a fresh copy in front of the player with a ten-second cooldown. Paint, cargo and upgrades do not transfer. Pick an open space.
- **Pulse** gives three lives. Hit A or Enter when the moving needle crosses the green zone. Centre hits give three points. The target narrows as the streak grows. High scores, garage slots and courier completions persist in VISE storage.
- **vcOS** switches between All, Peds, Cars and Devices. The last option requires the street network build. In **Range + size**, use Left / Right to pick a scan radius from 6 to 30 metres and a display scale from 70% to 145%. Select **Apply** to send both changes. Back discards them.
- **Pit stop** repairs and washes the vehicle. **Services** has shortcuts for health and armour, refuelling and righting a vehicle. In **Weather + clock**, use Left / Right to browse choices. **Apply weather** and **Set hour** work independently. Choose **Dynamic** and apply to give the game control of the weather again.
- **Services → Fleeca balances** shows the current wallet, bank and stash. Choose **Refresh** to read them again. Unavailable buckets show **Offline**. The view never requests a deposit or withdrawal.

## Design and verification

The phone arcade and chase-assistance ideas draw on [FruitBasket](https://github.com/hadobedo/FruitBasket) and its [app catalog](https://github.com/hadobedo/FruitBasket-repo). The implementations are original Luau for VISE. They do not require PS5 payloads, external game assets or a character swap.

The offline tests exercise native call sequences, payouts, interruptions, garage persistence and arcade state. Live phone alignment, native app opening, keyboard and pad focus, real driving and save behaviour still need verification in the game.
