# Changelog

## 1.2.2
- Fixed rare elites not being detected. WoW Forever hides which NPC a unit is from addons inside dungeons, so rares are now recognised by their rare elite status and where you are in the route.
- After Gahz'rilla, if it can't tell Dustwraith from Sandarr, the addon asks you to click the right tag and keeps the time the rare died.
- A kill only counts for a rare that was seen alive, so looting an old corpse no longer records anything.
- No longer tries to use the combat log, which addons can't access on this client.
- `/zfs debug` now shows what the game lets the addon read about your target (name, ID, rare status, dead or alive).

## 1.2.1
- Marked as compatible with WoW Forever 1.60.2 (interface 16002) as well as 1.60.1.
- `/zfs debug` no longer errors if the game hides a target's name or ID.

## 1.2.0
- Added Hydromancer Velratha as a boss split before Gahz'rilla.
- Saved runs from older versions are moved to the new split order automatically. Their Velratha split stays empty.

## 1.1.0
- Added rare elite tracking for Zerillis, Dustwraith and Sandarr Dunereaver: alerts when spotted, and split rows when killed.
- Added run categories based on which rares died and in what order, each with its own PB and best segments.
- Added an overtime counter after Gahz'rilla. Dustwraith and Sandarr kills during it are added to the saved run.
- The history can now be grouped by category or shown as a list of recent runs.
- Added the `/zfs hide`, `/zfs show`, `/zfs rare` and `/zfs unrare` commands.
- Removed gold tracking.

## 1.0.0
- First version: split timer with autosplits for Theka the Martyr, Antu'sul, Witch Doctor Zum'rah, Chief Ukorz Sandscalp and Gahz'rilla.
