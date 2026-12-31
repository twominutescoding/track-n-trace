# Changelog

## 0.11.2 - 2026-12-31
- New addon icon in the game's addon list.
- Website: [twominutescoding.github.io/track-n-trace](https://twominutescoding.github.io/track-n-trace/), with every feature, install steps and commands.
- Group chat signed with "Link" now points to the website.

## 0.11.1 - 2026-12-31
- Shift- or alt-click the HUD to post your stats to the group: the match in a battleground or arena, otherwise the session. On the PvP counter it posts the match, or your PvP totals outside one. Not in a group: the line is shown only to you.
- Long chat lines keep item links whole: the signature is shortened or left out instead.

## 0.11.0 - 2026-12-31
- Group chat at the end: after a dungeon run, and when a battleground or arena ends, Track'n'Trace can post one line with the run's or match's stats to your group (instance, raid or party chat), signed with the addon's name, its link, or nothing. Off by default: Settings > More > Group chat at the end.
- Fixed: sharing the report card to the group used a translated word as the chat type, so it failed on non-English clients.

## 0.10.0 - 2026-12-31
- PvP counter: a strip that shows itself in battlegrounds and arenas with the match time, honorable kills, killing blows, deaths and honor, and the result at the end. Set it to Always (Settings > HUD, or `/tnt pvp`) to see this session's PvP totals, honor per hour and wins-losses everywhere.
- PvP list: All time > PvP lists every battleground and arena match with its result, time, kills and honor; the session view shows it once you have played PvP.

## 0.9.1 - 2026-12-30
- Start over: a New button in the compact window, shift-right-click on the minimap button, HUD or broker, and `/tnt reset` save the current session to History and start a fresh one. A session still starts by itself when you log in (Settings > General).

## 0.9.0 - 2026-12-30
- Questing or grinding: for each zone, XP from quests and from mobs is tracked separately, and Track'n'Trace tells you how many kills one quest is worth and how long those kills take you there (Experience card, Zones list).
- Weekly overview: All time > Days is grouped by week with time, gold, XP and levels, and a bar per day.
- Auction list: next to the auction house, a panel lists items in your bags worth at least 3x (adjustable) the vendor price at auction, with the total. Also `/tnt ah` and the AH tab in the compact window.
- HUD your way: Settings > HUD picks which of 16 fields are shown and in which order, a row or a column layout, and the size.

## 0.8.0 - 2026-12-30
- Backup and import: Settings > Data (or `/tnt backup`, `/tnt backup account`, `/tnt import`) turns this character or the whole account into a text code you can copy, and imports such a code back. Damaged or cut-off codes are rejected before anything changes.
- Snapshots: before every reset, history clear, session delete or import, the character's data is saved; the last three can be restored from Settings > Data.
- Resets moved from General to the new Data page.

## 0.7.0 - 2026-12-30
- Translations: German, French, Spanish (Spain and Mexico), Russian, Brazilian Portuguese and Italian. The addon follows your game client's language and falls back to English.
- Localized addon descriptions in the addon list.

## 0.6.1 - 2026-12-30
- Clearer wording: ctrl-right-click on an item now says "remove from stats".

## 0.6.0 - 2026-12-30
- Dungeon runs: entering an instance starts a lap, and finished runs are listed under All time > Runs.
- Days list: time played, gold and XP per day.
- Clock pauses at merchants, mailboxes, the auction house and the bank.
- Mob tooltips and lists show XP per kill, kills to level and each mob's share of your loot value.
- "Ready to ding" alert when completed quests in your log are enough to level, and a rested XP used-up alert.
- Optional auto-sell of grey items and auto-repair at merchants.
- Auctioneer and Oribos Exchange price sources.
- Huge drop alert tier with its own sound.
- Item goals (`/tnt goal <item> <count>`), watched items in the compact window, hiding mobs, removing a wrong drop and deleting sessions.
- Search box for every list, Wowhead links (ctrl-click), HUD opacity and click-through, gold on all characters, items per hour and time in a group.
- `/tnt debug` diagnostics.

## 0.5.1 - 2026-12-30
- Release zip is now named `TrackNTrace-vX.Y.Z-forever.zip` and includes a `TrackNTrace_Forever.toc`, so WowUp recognises it as a WoW Forever addon.

## 0.5.0 - 2026-12-30
- Farm Coach: ranks your zones by gold and XP per hour across all characters, shows your pace against your usual rate in the current zone, and suggests a better spot when the current one dries up.
- List mode buttons shrink their text when a view has many modes.

## 0.4.0 - 2026-12-30
- Renamed to Track'n'Trace (`/tnt`). Saved data from earlier WowTracker builds is not carried over.
- Session report card with gold per hour against your average, best drop, best mob, best lap and broken records. Share it to party or guild chat.
- Personal records: best gold/h, XP/h, kills/h, biggest drop and fastest time per level across characters.
- Bag forecast with a warning before your bags are full.
- Party leaderboard for group members running Track'n'Trace.
- Laps: split a session manually or on zone change.

## 0.3.0 - 2026-12-30
- Dungeon trash kills counted from looted corpses.
- Value per kill, empty-corpse rate and drop rates per mob.
- Pause, AFK pause and idle time that is taken back.
- Ledger of every money change by category.
- Price modes, 5% auction cut, disenchant value, stale price limit and per-item rules.
- Mob and item tooltips, loot sources, zones, goals, instance counter, account view, session compare, rename and export, LibDataBroker feed.

## 0.2.0 - 2026-12-24
- Mini HUD, session timeline, valuable drop alerts and the compact window.

## 0.1.0 - 2026-12-24
- First version: kills, loot, gold and XP per session and all-time.
