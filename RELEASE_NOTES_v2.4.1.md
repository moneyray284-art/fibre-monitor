# LinkWave v2.4.1

This release fixes how daily usage is recorded, repairs speed tests on Cloudflare, and makes router changes and syncing more reliable.

Install it over your current version. Deleting LinkWave first also deletes your usage history.

## Usage

- **Usage goes to the right day:** Data used between two syncs is now shared over the days in between, instead of all counting on the day of the second sync.
- **No more sudden jumps:** A late or slightly lower router reading no longer adds the router's whole counter to today.
- **Recording keeps going:** Usage is still recorded when a router stops reporting its 64-bit counter.
- **Midnight fix:** Usage from before midnight is no longer counted again on the new day.
- **Internet traffic only:** On routers without the 64-bit GPON counter, usage is read from the internet connection and not from a management or phone one.
- **Sync Router Usage shortcut:** It now has its own title and icon in the Shortcuts app.

**Good to know:** The router only reports running totals, so the split between days is an estimate unless LinkWave syncs around midnight. A daily automation at 23:59 that runs Sync Router Usage keeps it close. Usage between the last sync and a router restart can't be recovered. Figures may differ from your provider's, so use theirs for data caps and bills. Days that earlier versions recorded wrongly are not corrected.

## Speed test

- Tests on Cloudflare no longer sit at 0 Mbps and restart on another server.
- Dropped connections are retried, and a test moves on sooner when a server can't finish it.
- The screen stays on during a test. If you leave the app, the test stops and saves nothing.
- Fixed a possible crash when cancelling early in a transfer.

## Router and sync

- Wi-Fi changes and device renames are read back from the router, so a refused change is no longer shown as saved.
- Fixed syncs that could get stuck on "Connecting".
- Better support for unfamiliar Huawei routers, with a new **Settings > Connection Report** that leaves out passwords, device names and Wi-Fi names.
