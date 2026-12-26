# FruitBowl 1.3.0 • Play, preview 3

Play adds an in-game phone screen for driving jobs, vehicle favourites and two arcade games. It runs on GTA VI 1.0.2.1 with [VISE 0.9.10](https://github.com/letilav0/VISE/releases/tag/v0.9.10), including the standard Luau, GameUI, HUD, phone and world navigation libraries. vcOS 1.1.0 is optional. This standalone package contains no companion plugin or network configuration.

## Install or roll back

If the earlier Play preview is installed, close the game and run its original `install-play.ps1` with `-Undo` before switching packages. The new installer refuses an incompatible backup.

Close the game and back up your save. In the extracted FruitBowl folder, run the following in PowerShell, using the folder containing the runner's plugins and scripts.

```powershell
.\install-play.ps1 -RunnerDir 'D:\Games\Runner'
```

Add `-WhatIf` to preview. The installer backs up the existing entry script, four Play libraries and Ricer icon under `mods\FruitBowl-Play-backup`. It only updates these gameplay files. Keep the extracted package. Use the same command with `-Undo` to restore the original files. If the files have since been edited, reinstall and rollback both stop to protect those edits. Keep any edits elsewhere before restoring the package files. The existing full-package installer is separate.

## Play

Open the in-game phone and select **Play** using the Ricer icon. If a home slot or app events are unavailable, use **LB + D-pad Down** or **Shift + G** while the phone is open. Use Up / Down, A or Enter and B or Backspace. Play uses VISE's phone-screen overlay. It closes when the phone is stowed. Accepted jobs continue in the world. Only one Dispatch job can run at a time. To stop early, reopen Dispatch and select Cancel run.

### Street circuit

1. Take the driver's seat and open **Dispatch → Street circuit**. Pick one of three course slots with Left / Right.
2. Choose **Add my position** or **Add map pin** at each gate. Build a route with two to six gates. Each leg must be 150 m to 4 km. The maximum combined distance is 12 km. **Close loop** adds the first gate again when there are at least three gates and room for one more. Use **Undo last gate** or **Clear course** to edit. Changing a recorded course asks for confirmation and clears its times and replay.
3. Choose **Track map**. Left / Right cycles through the gates and their best splits. The amber square marks the selected gate. The blue segments show direct gate order. The mint line shows the best recorded drive. North is up. Press A or Enter to race, or B or Backspace to return. You can also select **Race** in the editor.
4. Reach the first gate within five minutes. Stop inside 12 m and hold below 1.5 m/s for three seconds. The timed run begins at GO. Reach every subsequent gate in order within 18 m. Keep the same driver and vehicle. Leaving the driver's seat, warping, switching characters or timing out ends the run.
5. Follow the yellow map blip, bearing and projected number near the next gate. Each gate replaces the previous blip and leaves your personal waypoint alone. For gates placed with **Add my position**, the car must be within five metres of the recorded height. On a stacked road, **Above** or **Below** gives the vertical distance to the correct level. **Close loop** keeps the starting gate’s height rule. Map pins and courses saved by older previews still use horizontal distance. Course lengths, rewards and replay maps use horizontal distance for every gate. **Race map** toggles a small north-up map. White is your car, amber is the goal and mint replays the position from your personal best at the same elapsed time.

The timer gives 30 seconds plus one second per 12 m. A finish earns $75 per leg plus $0.25 per metre, rounded down after bonuses. Silver adds 10% if you finish within 20 seconds plus one second per 14 m. Gold adds 25% within 15 seconds plus one second per 18 m. A 600 m course with two legs pays $375 for Gold. Each leg uses direct distance. Driving farther does not increase the award.

Courses, times, cumulative gate splits and personal bests persist in local VISE script storage. The replay samples your vehicle's horizontal position up to 160 times and interpolates between samples. It draws on the HUD without spawning a vehicle. If storage is tight, Play tries saving the route and times alone. A bad replay cannot affect the timer or rewards.

### Other phone activities

- **Dispatch → Courier** requires the driver's seat and a map pin 250 m to 8 km away. Start the job, stow the phone and reach the original pin in the same vehicle. The timer allows 30 seconds plus one second per 12 m of direct distance. Arrive within 22 m to collect $100 plus $0.32 per metre of direct distance, rounded down. Protect engine health for a 25% bonus. Changing drivers or vehicles, a large position jump, or more than five seconds out of the vehicle cancels the run. The wallet cap is $1,000,000.
- **Dispatch → Air support** is available during an active chase. Stay at or above 45 km/h for 15 continuous seconds and cover at least 150 m during that streak. Complete it within 45 seconds to request wanted-level clearance. Slowing resets the streak. You must be the driver for either job.
- **Garage** saves three vehicle model IDs. Change slot with Left / Right. Confirm before replacing. Delivery requests a fresh copy in front of the player with a ten-second cooldown. Paint, cargo and upgrades do not transfer. Pick an open space. A character change or death while the model is loading cancels delivery.
- **Arcade → Night Run** starts with A or Enter. Tap Left / Right to dodge traffic. Press A or Enter again for a two-second shield. Cyan cells recharge it and add five points. Every fifth safe crossing earns three points. Lose three lives to end the run. Retry with A or Enter, or use B or Backspace to leave. Play keeps your best score even if you stow the phone.
- **Arcade → Pulse** gives three lives. Hit A or Enter when the moving needle crosses the green zone. Centre hits give three points. The target narrows as the streak grows. High scores, garage slots and courier completions persist in VISE storage.
- **vcOS** switches between All, Peds, Cars and Devices. The last option requires the street network build. In **Range + size**, use Left / Right to pick a scan radius from 6 to 30 metres and a display scale from 70% to 145%. Select **Apply** to send both changes. Back discards them. **Street status** requests a fresh read-only snapshot of XP, free points, Shadow wins and phase, remaining bundles and the portrait toggle. Use Refresh for a new snapshot. If there is no compatible vcOS reply, the page shows offline after 1.5 seconds. No image or NPC identity is transmitted.
- **Street status → ATM receipt** appears after a successful puzzle with vcOS preview 3. It shows wallet-confirmed credit versus offered cash, how many physical props vcOS matched, unconfirmed credits and the remaining pickups and time. Use **Refresh** for a new snapshot. An unconfirmed credit can still be present in the wallet. No request from this screen can issue a payment. The latest receipt clears on player change or scanner reset. Preview 2 continues to supply basic status without the receipt.
- **Pit stop** repairs and washes the vehicle. **Services** has shortcuts for health and armour, refuelling and righting a vehicle. In **Weather + clock**, use Left / Right to browse choices. **Apply weather** and **Set hour** work independently. Choose **Dynamic** and apply to give the game control of the weather again.
- **Services → Fleeca balances** shows the current wallet, bank and stash. Choose **Refresh** to read them again. Unavailable buckets show **Offline**. The view never requests a deposit or withdrawal.

## Design and verification

The phone arcade and chase-assistance ideas draw on [FruitBasket](https://github.com/hadobedo/FruitBasket) and its [app catalog](https://github.com/hadobedo/FruitBasket-repo). The implementations are original Luau for VISE. They do not require PS5 payloads, external game assets or a character swap.

The offline tests exercise input, native call sequences, payouts, interruptions, garage persistence, course editing, map navigation, replay validation, both games and the optional vcOS connection. Live phone alignment, native app opening, keyboard and pad focus, real driving and save behaviour still need verification in the game.
