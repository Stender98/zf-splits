# ⏱️ ZF Splits

### Speedrun split timer & autosplitter for Zul'Farrak, built for WoW Forever

> Zone in, pull, and play. **ZF Splits** times your run, splits at every boss, tracks the rare elites, and tells you how you're doing compared to your best run.

---

## 🗺️ The Route

| # | Boss |
|:-:|---|
| 1 | **Theka the Martyr** |
| 2 | **Antu'sul** |
| 3 | **Witch Doctor Zum'rah** |
| 4 | **Chief Ukorz Sandscalp** |
| 5 | **Hydromancer Velratha** |
| 6 | **Gahz'rilla** |

---

## ✨ Features

### ⚡ Automatic timing
- 🚪 **Auto-start** when you enter Zul'Farrak. Optionally waits for your first pull instead.
- 🎯 **Autosplits** on every boss kill. No buttons to press mid-run.
- 🏁 **Finishes at Gahz'rilla** and saves the run automatically.
- 🔄 **Survives `/reload`**, so a run in progress is never lost.

### 📊 Live comparison
- 🟢 **Green**: ahead of your PB
- 🔴 **Red**: behind your PB
- 🟡 **Gold**: your fastest time ever for that boss
- The current boss is highlighted, and its delta updates **live** once you fall behind.
- Shows your **category PB**, **route PB** and **sum of best segments** at a glance.

### 💎 Rare elite tracking
Tracks all three rare elites: **Zerillis**, **Dustwraith** and **Sandarr Dunereaver**.

| Rare | Where it shows up |
|---|---|
| **Zerillis** | Before Theka |
| **Dustwraith** | Next to Zum'rah, or after Gahz'rilla |
| **Sandarr Dunereaver** | After Gahz'rilla |

- 🔔 **On-screen alert and sound** when a rare appears on a nameplate, as your target or under your mouse.
- 🏷️ **Status tags** for each rare: ⚪ grey = not seen · 🟡 yellow = seen · 🟢 green = killed
- 🟣 Killed rares get their own **split row**, placed at the moment they died.
- ⏳ **Overtime counter after Gahz'rilla.** The main timer stops and the run is saved, then a small grey `+0:42.3` counter keeps going and reminds you which rares to check. A Dustwraith or Sandarr kill during that time is **added to the run you just saved**.
- 🖱️ **Manual override:** left-click a rare's tag to mark it killed, right-click to clear it.

### 🗂️ Run categories
Every run is filed by **which rares died and in what order**:

```
No rares
Zerillis
Zerillis > Dustwraith (Zum'rah)
Zerillis > Dustwraith (end) > Sandarr
```

Each category has its **own personal best and best segments**, so a full rare clear is never compared against a clean run.

### 📜 Run history
- 📁 **Grouped by category**, fewest rares first. Each group shows its run count, PB and average time, with runs ranked by time.
- 🕒 One click switches to a **plain list of recent runs**.
- 📈 Overall stats: saved runs, completed runs, route PB, average time and sum of best.
- 🗑️ Delete the last run or clear the whole history.

### 🪟 Minimal UI
- A small, dark window you can **drag anywhere** and **lock** in place.
- **Start · Stop · Reset · End · Save** buttons.
- Adjustable scale.

---

## ⌨️ Slash Commands

| Command | Description |
|---|---|
| `/zfs` | Show or hide the window |
| `/zfs show` · `/zfs hide` | Show or hide the window |
| `/zfs start` | Start or resume the timer |
| `/zfs stop` | Pause the timer |
| `/zfs reset` | Discard the current run |
| `/zfs end` | End the run, or stop looking for rares after Gahz'rilla |
| `/zfs save` | Save the run to history |
| `/zfs split` | Split the current boss by hand |
| `/zfs rare <name>` | Mark a rare as killed (`zerillis`, `dustwraith`, `sandarr`) |
| `/zfs unrare <name>` | Clear a rare kill |
| `/zfs history` | Open the run history |
| `/zfs options` | Open the options |
| `/zfs lock` | Lock or unlock the window position |
| `/zfs scale <0.5-2>` | Set the window scale |
| `/zfs debug` | Show zone info, and what the game lets the addon read about your target, for bug reports |

---

## 📝 Good to Know

> ✅ **Read-only and ToS-friendly.** ZF Splits only reads game events and shows timers. It never plays, moves, targets or loots for you.

- Boss kills are detected through the game's **encounter events**.
- Inside dungeons, WoW Forever hides which NPC a unit is from addons. Rares are therefore recognised by their **rare elite status and your position in the route**: before the first boss means Zerillis, before Gahz'rilla means Dustwraith. After Gahz'rilla, a rare is recorded automatically if only one is still missing; otherwise you're asked to click the right tag, and the kill keeps the time it died.
- If a kill is ever missed, use `/zfs split` or click the rare's tag.

---

## 🐛 Bug Reports & Feedback

If a boss or rare isn't detected:

1. **Target** the boss or rare
2. Type **`/zfs debug`**
3. Paste the output into your report

It shows the zone and the IDs the addon sees, which makes the problem much easier to fix. 🙏

---

<p align="center"><b>Good luck with your runs! 🏃💨</b></p>
