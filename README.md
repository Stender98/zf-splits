<p align="center">
  <img src="docs/logo.png" alt="ZF Splits logo" width="256">
</p>

<h1 align="center">ZF Splits</h1>

<p align="center">
  <b>A speedrun split timer and autosplitter for Zul'Farrak in WoW Forever.</b><br>
  Times your runs, splits at every boss automatically, tracks the rare elites,<br>
  and compares each run against your personal best.
</p>

<p align="center">
  <a href="https://github.com/Stender98/zf-splits/releases/latest">Download</a> ·
  <a href="#getting-started">Getting started</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#commands">Commands</a> ·
  <a href="#troubleshooting">Troubleshooting</a>
</p>

---

## Features

- **Automatic timing.** The timer starts when you zone in (or on your first pull), splits at every boss kill and stops at Gahz'rilla. You don't need to press anything during the run.
- **Live comparison.** Each split shows how far ahead (green) or behind (red) you are compared to your PB. Gold marks your fastest time ever for that boss.
- **Rare elite tracking.** Get an alert when Zerillis, Dustwraith or Sandarr Dunereaver shows up. Their kills appear as splits in the run.
- **Run categories.** Each run is grouped by which rares you killed and in what order, and every group has its own PB. A run with all the rares is never compared against a clean one.
- **Run history.** Every run is saved with averages, rankings and your best times per category.
- **Small and out of the way.** A compact window you can drag anywhere, lock and resize.

## Installation

**CurseForge app:** search for **ZF Splits** and click Install.

**Manual:**
1. Download the latest `ZFSplits-…-forever.zip` from the [Releases page](https://github.com/Stender98/zf-splits/releases/latest).
2. Unzip it into your WoW Forever `Interface\AddOns\` folder, so you end up with `Interface\AddOns\ZFSplits\ZFSplits.toc`.
3. Restart the game.

ZF Splits supports WoW Forever patches **1.60.1** and **1.60.2**.

## Getting started

1. Log in. The ZF Splits window appears in the middle of the screen. Drag it wherever you like.
2. Walk into Zul'Farrak. The timer starts on its own.
3. Play the route. Every boss kill fills in a split.
4. Kill Gahz'rilla. The run finishes and is saved to your history.
5. Reset the instance and go again.

That's it. The rest is optional.

## How it works

### The route

| # | Boss |
|:-:|---|
| 1 | Theka the Martyr |
| 2 | Antu'sul |
| 3 | Witch Doctor Zum'rah |
| 4 | Chief Ukorz Sandscalp |
| 5 | Hydromancer Velratha |
| 6 | Gahz'rilla |

You can kill bosses in a different order, and each one still gets its split. The run ends when Gahz'rilla dies.

### The window

| Part | What it shows |
|---|---|
| **Split rows** | Each boss with its split time. The column next to it is the difference from your PB. The boss you're on is highlighted. |
| **Big timer** | Total run time. White while running, yellow when paused, gold when you set a new PB. |
| **Category** | Which rares you've killed so far this run. |
| **Rare tags** | One tag per rare. Grey: not seen. Yellow: seen. Green: killed. |
| **PB line** | Your PB for this category, and your route PB (fastest Gahz'rilla kill in any category). |
| **Buttons** | **Start** (or resume), **Stop** (pause), **Reset**, **End**, **Save**. **H** opens history, **O** opens options. |

### Rare elites

| Rare | Where it shows up |
|---|---|
| **Zerillis** | Before Theka |
| **Dustwraith** | Next to Zum'rah, or after Gahz'rilla |
| **Sandarr Dunereaver** | After Gahz'rilla |

- When a rare appears on a nameplate, as your target or under your mouse, you get an on-screen alert and a sound.
- When it dies, it gets its own purple split row at the moment it died.
- **After Gahz'rilla**, the main timer stops and the run is saved. A small grey counter (for example `+0:42.3 check for Dustwraith / Sandarr`) keeps running while you look around. Rare kills during that time are added to the run you just saved. The counter stops when you leave the instance, kill both, or press **End**.
- If a kill isn't picked up, left-click the rare's tag to mark it killed. Right-click it to clear it.

#### How rares are recognised

Inside dungeons, WoW Forever hides which NPC a unit is from addons. Its name and ID come through as hidden "secret values". So ZF Splits recognises a rare by its **rare elite** status and **where you are in the route**:

| When you meet a rare elite | It's counted as |
|---|---|
| Before any boss is dead | Zerillis |
| After the first boss, before Gahz'rilla | Dustwraith (next to Zum'rah) |
| After Gahz'rilla, with one of the two already killed | The other one |
| After Gahz'rilla, with neither killed yet | You're asked to click the **Dustwraith** or **Sandarr** tag. The kill is recorded at the time it died, not when you click. |

A kill only counts for a rare the addon saw alive, on a nameplate or as your target, so looting an old corpse never records a kill.

### Categories

Each run is filed by the rares that died, in the order they died:

```
No rares
Zerillis
Zerillis > Dustwraith (Zum'rah)
Zerillis > Dustwraith (end) > Sandarr
```

Dustwraith is labelled by where you killed it: next to Zum'rah, or at the end after Gahz'rilla.
Each category keeps its own PB and best segments. During a run, you're compared against the best run of the category you're in so far.

### History

Open it with **H** or `/zfs history`.

- **Categories view:** runs grouped by category, fewest rares first. Each group shows its run count, PB and average time, with runs ranked from fastest to slowest.
- **Recent view:** every saved run, newest first.
- At the top: saved runs, route PB, average time and sum of best (the best possible run from your fastest time on each boss).

### Options

Open with **O** or `/zfs options`:

- Lock the window position
- Auto-start when entering Zul'Farrak
- Wait for your first pull instead of starting on zone-in
- Auto-save completed runs
- Rare elite alerts
- Window scale and position reset

## Commands

| Command | What it does |
|---|---|
| `/zfs` | Show or hide the window |
| `/zfs show` / `/zfs hide` | Show or hide the window |
| `/zfs start` | Start or resume the timer |
| `/zfs stop` | Pause the timer |
| `/zfs reset` | Discard the current run |
| `/zfs end` | End the run now, or stop looking for rares after Gahz'rilla |
| `/zfs save` | Save the run to history |
| `/zfs split` | Split the current boss by hand |
| `/zfs rare <name>` | Mark a rare as killed (`zerillis`, `dustwraith`, `sandarr`) |
| `/zfs unrare <name>` | Clear a rare kill |
| `/zfs history` | Open the run history |
| `/zfs options` | Open the options |
| `/zfs lock` | Lock or unlock the window |
| `/zfs scale <0.5-2>` | Set the window scale |
| `/zfs debug` | Show zone info, and what the game lets the addon read about your target, for bug reports |

## Troubleshooting

**The addon shows as "out of date".**
On the character select screen, open **AddOns** and tick **Load out of date AddOns**. It still works fine. A new version with the updated game version number usually follows soon after a patch.

**The timer didn't start when I zoned in.**
Check that **Auto-start** is on in Options. If **Wait for first pull** is on, the timer starts when you enter combat. You can always press **Start**.

**A boss or rare didn't split.**
Use `/zfs split` for a boss, or click the rare's tag. Then please [report it](#bug-reports) so it can be fixed.

**Does it work in other languages?**
It should. Bosses are recognised by the game's boss-kill events, and rares by their rare elite status and your position in the route, and neither depends on names. It has only been tested on the English client.

**Is this allowed by Blizzard?**
Yes. ZF Splits only reads game events and shows timers. It never moves, targets, casts or loots for you, and it uses only the standard addon API.

## Bug reports

Open an issue on the [Issues page](https://github.com/Stender98/zf-splits/issues). If a boss or rare wasn't detected:

1. Target the boss or rare.
2. Type `/zfs debug`.
3. Paste the output into the issue.

It shows the zone and the IDs the addon sees, which makes problems much easier to fix.

## Changelog

See [CHANGELOG.md](CHANGELOG.md).

## License

MIT. See [LICENSE](LICENSE).
