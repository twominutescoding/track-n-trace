# Track'n'Trace

![Track'n'Trace](docs/img/banner.jpg)

[![Check](https://github.com/twominutescoding/track-n-trace/actions/workflows/check.yml/badge.svg)](https://github.com/twominutescoding/track-n-trace/actions/workflows/check.yml) [![Release](https://img.shields.io/github/v/release/twominutescoding/track-n-trace)](https://github.com/twominutescoding/track-n-trace/releases)

A farming and leveling tracker for **World of Warcraft: Forever** (interface `16001`, Midnight API). It tracks kills, loot, gold and experience per session and all-time, and shows what your time is actually worth.

**Website:** [twominutescoding.github.io/track-n-trace](https://twominutescoding.github.io/track-n-trace/)

## Features

### Tracking
- **Kills:** group kills, your killing blows, deaths and time in combat. In dungeons, where the game hides trash kills from addons, kills are counted from looted corpses.
- **Mobs:** kills, value per kill, empty-corpse rate and item drop rates for every mob.
- **Loot:** every item with its value, gear/loot filters, quality counts and an option to hide grey items.
- **Loot sources:** mobs, skinning, mining, herbalism, fishing, pick pocket, chests and containers.
- **Gold:** raw gold, gear value and other loot value. Gold per hour is shown as coin only or coin plus loot, with a trend over the last 15 minutes.
- **Ledger:** every change in money by category: loot, quests, vendor, repairs, mail and AH sales, auction house, flights, training and trade.
- **Experience:** XP per hour, XP per kill, kills to level, how many kills your rested bonus lasts, and XP split into mobs, quests and other.
- **Zones:** gold per hour and XP per hour for each zone.
- **Instances:** new instances entered in the last hour (the limit is 5 per hour) and when the next slot frees up.
- **Account:** all-time totals for the whole account and a comparison of characters.

### New in 0.4
- **Session report:** when a session ends, a report card shows:
  - gold per hour compared with your average,
  - best drop, best mob and best lap,
  - any records you broke.

  Share it to party or guild chat with one click.
- **Personal records:** best gold/h, XP/h and kills/h, your biggest drop, and the fastest time per level across all your characters. Breaking one shows a "New record" alert.
- **Bag forecast:** estimates how many minutes until your bags are full, based on your loot speed, and warns you in time for a vendor run.
- **Party leaderboard:** group members who also run Track'n'Trace share their gold/h, XP/h, kills and best drop.
- **Laps:** split a session into parts, like a stopwatch. Press Lap, or let a new lap start when you change zone, and compare spots in one evening.

### New in 0.5: Farm Coach
- **Coach list:** your zones ranked by gold per hour across all characters, with XP per hour and the average level you farmed them at.
- **Pace:** your gold per hour over the last 15 minutes against your usual rate in this zone. It is shown in the HUD, the compact window and the Coach list.
- **Drying-up alert:** after 15 minutes of a lap, if you're 40% below your usual rate here, Coach suggests a better zone. That's the best gold per hour at max level, or the best XP per hour near your level while leveling.

### New in 0.6
- **Dungeon runs:** each instance visit is recorded with its time, gold, XP and kills.
- **Days:** time played, gold and XP for every day.
- **Smarter clock:** time at merchants, mailboxes, the auction house and the bank doesn't count.
- **Leveling:** XP per kill and kills to level for each mob. A "Ready to ding" alert tells you when turning in completed quests will level you, and another alert tells you when rested XP runs out.
- **At the merchant:** optionally sell grey items and repair automatically.
- **More price sources:** Auctioneer and Oribos Exchange.
- **Tools:**
  - two alert tiers,
  - item goals,
  - watched items,
  - hiding mobs and removing items from stats,
  - deleting sessions,
  - search in every list,
  - Wowhead links,
  - HUD opacity and click-through,
  - gold on all characters,
  - `/tnt debug`.

### Windows
- **Main window** (`/tnt`) with Session, All time, History and Settings tabs.
  - **Session:** stat cards (hover them for details), a goal bar, a 5-minute timeline and a list. The list can show gear, loot, mobs, sources, zones, ledger, laps or party.
  - **All time:** the same for your whole tracked time, for one character or the whole account, plus your records.
  - **History:** the last 30 sessions. You can rename, compare and export them and open their report.
- **Compact window** (`/tnt mini`) with the basics. Press More for the timeline and the Recent, Top items, Mobs and Party lists.
- **Mini HUD** (`/tnt hud`), an always-visible strip. It shows session time, gold/h, XP/h and time to level; your goal, party rank, bag space and instance count are added when they apply.
- **Valuable drop alerts** with an adjustable threshold and sound.
- **Tooltips:** mob tooltips show your kills, value per kill and top drops. Item tooltips show how many you looted and the best source.
- **Minimap button and addon compartment.** You choose whether left-click opens the full or the compact window.
- **LibDataBroker feed** for Titan Panel, ElvUI and similar.

### Sessions and clock
- **Auto session (default):** a new session starts on every login. With it off, a session keeps running across logins until you stop it.
- **Pause:** press Pause in the window or type `/tnt pause`.
- **AFK:** the clock stops while you are AFK.
- **Idle:** time without activity (kills, loot or XP) longer than the idle limit is not counted. The default limit is 5 minutes.

### Prices
- **Modes:** Best (the higher of vendor and AH), Conservative (the lower) or Vendor only.
- **Options:** subtract the 5% auction cut, count disenchant value (TSM) and ignore stale auction prices.
- **Per-item rules:** right-click an item to switch it between automatic, vendor only and excluded. Set your own price with `/tnt price <shift-click item> 12g 50s`.
- **AH price source:** Auctionator or TSM.
- Finished sessions keep the loot value they ended with.

### New in 0.9
- **Questing or grinding:** see how many kills one quest is worth in a zone and how long those kills take you.
- **Weekly overview:** days grouped by week, with a bar per day.
- **Auction list:** items in your bags worth listing, shown next to the auction house (`/tnt ah`).
- **HUD your way:** choose the fields, their order, row or column layout and size (Settings > HUD).

### New in 0.10
- **PvP counter:** honorable kills, killing blows, deaths and honor for each battleground or arena, shown automatically in a match or always if you like (`/tnt pvp`). All time > PvP lists every match with its result.

### New in 0.11
- **Group chat at the end:** one line with the dungeon run's or battleground's stats to your group, e.g. `Warsong Gulch: Win in 18m 20s | 14 HK | 5 KB | 2 deaths | 386 honor - Track'n'Trace`. Turn it on in Settings > More.

## Backup
- **Text backup:** Settings > Data > **Back up this character** or **Back up account** (also `/tnt backup` and `/tnt backup account`). It gives you a text code; copy it with Ctrl+C into a text file.
- **Import:** Settings > Data > **Import a backup** (or `/tnt import`). Paste the code, check what it contains, confirm and reload. A cut-off or damaged code is rejected and changes nothing.
- **Snapshots:** before every reset, history clear, session delete or import, Track'n'Trace keeps a copy of the character's data. The last three can be restored from Settings > Data.
- **Full copy on disk:** your data lives in `WTF\Account\<account>\SavedVariables\TrackNTrace.lua` in the game folder. Copy that file to keep everything.

## Languages
Track'n'Trace follows your game client's language: English, German, French, Spanish (Spain and Mexico), Russian, Brazilian Portuguese and Italian. Any text without a translation is shown in English. Corrections are welcome: translations live in `TrackNTrace/Locales/<language>.lua`, one line per text.

## Installation

### WowUp
1. In WowUp, choose **Get Addons → Install from URL**.
2. Paste `https://github.com/twominutescoding/track-n-trace`.

WowUp installs the latest release and keeps it updated.

### Manually
Download `TrackNTrace-vX.Y.Z-forever.zip` from [Releases](https://github.com/twominutescoding/track-n-trace/releases) and extract it into `<World of Warcraft>\_forever_\Interface\AddOns\`.

### From source
Copy (or link) the `TrackNTrace` folder to `<World of Warcraft>\_forever_\Interface\AddOns\TrackNTrace`. For development, a junction is easiest:

```powershell
cmd /c mklink /J "<World of Warcraft>\_forever_\Interface\AddOns\TrackNTrace" "C:\Development\Repos\Games\WowTracker\TrackNTrace"
```

## Commands
| Command | What it does |
|---|---|
| `/tnt` | open the main window |
| `/tnt mini` | open the compact window |
| `/tnt hud` | show or hide the HUD |
| `/tnt start` / `/tnt stop` | start or stop a session |
| `/tnt reset` | start over: save the current session to History and start a new one (also shift-right-click the minimap button or HUD) |
| `/tnt pause` | pause or resume the session |
| `/tnt lap` | start a new lap |
| `/tnt report` | show the report for the current (or last) session |
| `/tnt export` | export the current (or last) session as text |
| `/tnt price <item> <12g 50s \| vendor \| exclude \| clear>` | set a price rule for an item |
| `/tnt minimap` | show or hide the minimap button |
| Shift/Alt-click the HUD | post your session (or battleground) stats to the group |
| `/tnt pvp` | PvP counter: in battlegrounds and arenas only, always, or off |

`/trackntrace` and `/wt` work too.

## Limitations (Forever / Midnight API)
- `COMBAT_LOG_EVENT_UNFILTERED` is blocked for addons. Kills are counted from `PARTY_KILL`, "X dies" messages and looted corpses.
- In dungeons the game hides trash kills, so a kill only counts once you loot the corpse. Empty corpses can't be seen there.
- A mob's name is known only if you saw it as your target, as mouseover or on its nameplate before it died. Otherwise it is listed as "Unknown (instance)".
- Gathering sources are recognised from the spell you cast just before looting.
- The party leaderboard needs Track'n'Trace on both sides. Trial accounts can't send addon messages.
- Data from the earlier WowTracker builds is not carried over, because the saved variables were renamed.

## Releasing
Push a tag and GitHub Actions builds the zip and publishes the release, with notes taken from `CHANGELOG.md`:

```
git tag v0.5.0
git push origin v0.5.0
```

## License
MIT
