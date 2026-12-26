# Checking FruitBowl Play 1.3.0

## Offline gameplay and installation

Extract the Windows x64 Runner Bundle and Developer SDK from [VISE 0.9.10](https://github.com/letilav0/VISE/releases/tag/v0.9.10). Choose the runner folder containing `scripts`, `profiles` and `plugins`. The offline Luau test executable is inside the Developer SDK. From this repository root in PowerShell, substitute your paths.

```powershell
$runner = 'D:\VISE-Runner-Bundle-0.9.10-windows-x64'
$hostExe = 'D:\VISE-Offline-Luau-0.1.0-windows-x64\bin\vise-mod-test.exe'
.\tests\verify.ps1 -RunnerDir $runner -TestExe $hostExe
.\tests\install.tests.ps1
```

With Python 3 available as `python`, add `-Validate` to `verify.ps1` to run the Runner Bundle's strict Luau validator. The temporary copy pairs only the mod's sources with their required VISE libraries. A warning or error fails the check.

The offline host runs the shipping gameplay script and Play libraries against VISE's real Luau plugin, libraries and 1.0.2.1 profile. It simulates inputs and native results. Tests cover courier rules, pursuit streaks, payments, garage slots, model request cleanup, arcade state, keyboard and controller navigation, overlay ownership and gameplay commands. The circuit cases cover gates, personal bests, malformed replays, interrupted runs, map controls and storage for three 12 km courses. Night Run checks 10,000 traffic patterns, shield timing and playability at simulated 10, 30, 60 and 120 FPS.

The bank tests cover the existing Fleeca commands. Confirm that a capped credit uses `_BANK_CREDIT` and a debit uses `_BANK_DEBIT`. A stale or unrelated balance must never trigger another write. Only zero-delta reads of the bank stack are allowed through `_ADD_CASH`. See [VISE money and banking](https://github.com/letilav0/VISE/blob/v0.9.10/docs/luau-cookbook.md#money).

The installer test creates files under the temporary directory and reports the path so you can inspect the result. It checks dependency failures, preview, source checkout resolution, reinstall, modified files, damaged backups, interrupted deployment with a locked script, rollback and preservation of unrelated files. To test a Play distribution, pass `-Package` with the extracted FruitBowl directory. Neither test starts the game or the companion.

## Optional joint test with vcOS

Point `-VcOSDir` at a checkout of vcOS 1.1.0 preview 3 containing `payload\scripts`. The following also runs the standalone tests.

```powershell
.\tests\verify.ps1 -RunnerDir $runner -TestExe $hostExe -VcOSDir 'D:\src\vcOS'
```

The extra tests stage the two entries and their modules together in a temporary folder. They exercise device targeting, shared configuration, independent storage on reload, rejected values, cancelling a trace on a filter change and focus handoff when holding D-pad Up in Play. They also check that status responses match a fresh request, malformed requests do nothing and opening Play aborts an active Switchboard. Full ATM runs check pending bundles, the collected wallet, XP, all three balance reads, limited wallet space, expiry, an uncertain payment and clearing the last receipt when the player changes.

## Live acceptance before release

Use a backed-up single-player save on GTA VI 1.0.2.1. Follow [the Play guide](FruitBowl/PLAY.md) and record the runner build, input device, resolution and any script errors.

- [ ] Open Play from the phone and both shortcut methods. Check menu alignment, scrolling, Back, stowing and reopening. A single press should select once. The underlying phone should regain focus after closing.
- [ ] Build an open route and a loop. Place a gate on a bridge with **Add my position**. Drive under it, check the Above hint and pass it on the correct level. Try a gate from an earlier preview. Cycle the gates on Track map. Start a race, check the countdown, take a wrong turn and try a missed gate. Finish twice. Verify the faster time, replay path and payouts. Change the race map setting. Check the player's original waypoint after finishing and after cancelling.
- [ ] Race again after restarting. Cancel an edit to keep the record. Then confirm the edit and verify that only that slot is reset. Check the HUD on a low-resolution phone.
- [ ] Drive to a courier pin, move the waypoint during the job and finish at the original position. Check wallet credit, clean bonus, damage, changing vehicles, timeout and cancellation.
- [ ] Start Air support during a pursuit, briefly slow down and rebuild a full streak. Check the wanted level after success and after expiry.
- [ ] Save a car, cancel and confirm a replacement, restart and deliver a copy in an open area. Check the cooldown and a failed delivery. Verify that a request interrupted by death does not carry over to the respawn.
- [ ] Play Night Run with both input methods, collect a cell and use the shield. Play Pulse through three misses. Restart and confirm both best scores. Check vehicle services, health, weather and time. Browsing choices and viewing balances should leave settings and money untouched.
- [ ] With vcOS present, change filters, range and size and check focus handoff. Check Street status while a Shadow is running and again after completion. Compare the ATM receipt with wallet changes and the models visible in the world. Repeat Play without vcOS and check that status goes offline. Close the runner, undo setup and compare the original scripts, icons and unrelated plugins.
