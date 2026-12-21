<p align="center">
  <img src="docs/logo.png" alt="ZF Splits logo" width="256">
</p>

# ZF Splits

A split timer and autosplitter for the Zul'Farrak farm in WoW Forever.

Route: Theka the Martyr → Antu'sul → Witch Doctor Zum'rah → Chief Ukorz Sandscalp → Hydromancer Velratha → Gahz'rilla

## Install
Copy the `ZFSplits` folder into `World of Warcraft\<forever client folder>\Interface\AddOns\`.
If it shows as "out of date" on the character screen, tick **Load out of date AddOns**,
or change the `## Interface:` number in `ZFSplits.toc`. To find the right number, type
`/dump select(4, GetBuildInfo())` in game.

## Boss splits
- **Auto-start:** the timer starts when you zone in. In Options you can make it wait for your first pull instead.
- **Autosplit:** splits when each route boss dies, through encounter events, combat-log deaths and dead-unit checks.
- **Finish:** the run ends at Gahz'rilla and auto-saves.

## Rare elites
- **Zerillis** comes before Theka.
- **Dustwraith** comes either with Zum'rah or after Gahz'rilla.
- **Sandarr Dunereaver** comes after Gahz'rilla.

How they're tracked:
- Spotting a rare on a nameplate, as your target or under your mouse gives an alert, and its tag turns yellow.
- A kill adds a purple split row at the time it died, and the tag turns green.
- After Gahz'rilla, a small grey **+counter** keeps running and tells you which rares are left to check.
  A Dustwraith or Sandarr kill during that time is added to the run, even after it's saved.
  The counter stops when you leave the instance, kill both, or press **End**.
- Left-click a rare tag to mark a kill by hand. Right-click it to clear the kill.

## Categories
Each run is filed by which rares died and in what order, for example
`No rares`, `Zerillis`, `Zerillis > Dustwraith (Zum'rah)` or `Zerillis > Dustwraith (end) > Sandarr`.
Each category has its own PB and best segments. During a run, splits are compared to the PB of the
category you're in so far. **Route PB** is the fastest Gahz'rilla kill across all categories.

History (**H**) groups runs by category, fewest rares first, and ranks each group by time.
A button switches to a plain list of recent runs.

## Commands
- `/zfs`: show or hide the window. `/zfs hide` and `/zfs show` do one or the other.
- `/zfs start | stop | reset | end | save`
- `/zfs split`: manual boss split.
- `/zfs rare <name>` and `/zfs unrare <name>`: mark or clear a rare kill.
- `/zfs history | options | lock | scale <n> | debug`

`/zfs debug` also shows your target's ID and what it matches.

## Releasing
Pushing a version tag runs [.github/workflows/release.yml](.github/workflows/release.yml). It uses the
[BigWigs packager](https://github.com/BigWigsMods/packager) to build the zip, upload it to CurseForge
and create a GitHub release, with `CHANGELOG.md` as the release notes.

One-time setup, in the repository's **Settings → Secrets and variables → Actions**:

| Name | Type | Value |
|---|---|---|
| `CF_API_KEY` | Secret | Your CurseForge API token (from your CurseForge account's API tokens page) |
| `CURSEFORGE_PROJECT_ID` | Variable | The Project ID shown on the addon's CurseForge page |
| `CURSEFORGE_GAME_VERSION` | Variable (optional) | Forces the CurseForge game version if the packager can't detect it from the TOC |

To release:
1. Update `## Version:` in `ZFSplits.toc` and add an entry to `CHANGELOG.md`.
2. Commit and push.
3. Tag the release and push the tag:
   ```
   git tag v1.2.0
   git push origin v1.2.0
   ```

## License
MIT. See [LICENSE](LICENSE).
