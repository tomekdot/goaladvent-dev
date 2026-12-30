# 🎄 GoalAdvent

A 25-day Christmas **Goal Hunt** advent for ManiaPlanet 4. Collect checkpoints on event maps, fight over a daily bounty, earn badges and compete on one free shared leaderboard (up to ~30 players).

> **Dev build** for ManiaPlanet 4 / Openplanet 1.29. It is **not** submitted to the official Openplanet plugin list. Install it from this repo or from the attached `goaladvent-dev.op` package only.

Everything (code, comments, UI strings, docs) is in English. Full technical reference: [DOCS.md](DOCS.md).

![GoalAdvent dashboard](docs/screenshot.webp)

**Contents:** [Quick start](#-quick-start) · [How it works](#-how-it-works) · [Scoring](#-scoring) · [Features](#-features) · [Themes](#-themes) · [Settings](#️-settings) · [Map detection](#-map-detection) · [Sync modes](#-sync-modes) · [Admin & debugging](#-admin--debugging) · [QA](#-release-qa) · [Changelog](#-changelog) · [Troubleshooting](#-troubleshooting) · [Source layout](#-source-layout) · [Notes](#-notes)

---

## 🚀 Quick start

**Requirements:** ManiaPlanet 4 with Openplanet 1.29.14 (all natives verified against `OpenplanetCore.json`). No account and no paid service; offline mode works with nothing configured.

1. Copy this folder to your Openplanet plugins directory, e.g.
   ```
   C:\Users\<you>\Openplanet4\Plugins\goaladvent-dev
   ```
2. Reload scripts in game (`F3 → Developer → Reload Scripts`) or restart the game.
3. Open **GoalAdvent** from the Openplanet menu.

The dashboard opens automatically on start. Turn off `Show dashboard on start` if you prefer to open it manually.

The worker URL is baked in, so the plugin switches to online mode on its own. Players configure nothing. Set `Sync mode` to `0` to force offline.

Only a real server can score: runs played on a local (`localhost`) server are never counted or submitted, because that server can be restarted without limit.

---

## 🗓️ How it works

- **24 event days + a grand finale** on day 25.
- **Tuesdays (1, 8, 15, 22)** are Pursuit bonus nights on ManiaPlanet, **19:00–02:00 UTC** (20:00–03:00 CET): no Goal Hunt race, and no lost streak.
- **Strict 1–25 December, UTC.** Days roll over at **02:00 UTC**, so a run at 01:59 UTC still belongs to the previous day. No future day is accepted, and the event closes at 02:00 UTC on 26 December. There is no January catch-up window.
- Past days stay playable while the event runs. The worker's day bucket is mirrored into `/state`, so tiles unlock on **server time**; changing your local clock cannot cheat.
- **Checkpoints accumulate across the whole event day**, not just one race. Later laps keep counting until the match ends.

---

## 🧮 Scoring

| What | Points |
|---|---|
| Complete day 1–24 (10 CP) | 100 |
| Complete day 1–24 on **premiere** (server UTC) | 200 |
| Complete the finale (day 25) | 300 |
| Take a day's bounty record | +150 (once per day per player) |

**Best 15 of 24 days count**, and the finale always counts on top. Missing days never destroy a run.

The server stores the best checkpoint count and earned points **per day** in D1. The leaderboard sorts days 1–24 by points, takes the top 15 and adds the finale. This is exactly the `TOTAL SCORE` shown in the dashboard, so the local view and the online ranking always agree. Only the official worker may publish scores.

### 🛡️ Bounty

The player with the most checkpoints on a day holds the record and earns +150 pts.

- Every day starts at **15 CP held by `MoonBot`**.
- Equal CP is broken by the lower `timeMs` (the plugin sends 0 today).
- The record owner is stored as the account id, not the mutable nickname.
- The bonus is granted at most once per day per player, enforced by the D1 primary key.

### 🥇 Run tiers (visual only)

Tiers appear in the tile outline, day details, tooltip and HUD. **Points never change.**

| Tier | Checkpoints |
|---|---|
| Completed (bronze) | 10 |
| Silver | 15 |
| Gold | 30 |

### 📈 Milestones (cosmetic)

1 / 5 / 10 / 15 / 30 / 50 / 75 / 100 / 150 / 200 CP, each paired with a mineral name (Quartz, Garnet, Topaz, Ruby, Sapphire, Emerald, Diamond, Onyx, Amethyst, Meteorite). The late-game steps are deliberately close together so a normal run keeps reaching the next milestone; the server still accepts up to 500 CP. The HUD shows the day total, the last milestone reached and the next one with "to go". Day details and tile tooltips show the same ladder. No extra points. Locked tiles show a three-letter day-colour token instead of a gift glyph; each of the 25 days has its own colour name.

### 🎖️ Badges

The season badge is year-specific (`GOALMAS-2026` for the archived first season, `GOALMAS-2027` for the next one), plus `GOALMAS-PLAYER`, `GOALMAS-PARTICIPANT`, `BOUNTY-HUNTER`, `ELF-VETERAN`, `GOALMAS-24`, `FINALIST`, and the community badges `PURSUIT` and `MP-GALAXY`.

Thresholds: 10 and 24 completed days; `FINALIST` requires all 25.

---

## ✨ Features

- 🖥️ **Dashboard**: compact tab bar, 5×5 calendar, day details, leaderboard, live feed, per-day bounty board, optional in-race HUD and banners. The window is movable and manually resizable; the grid and tables follow the content region. State is shown by the snowflake colour in the centre, the caption and the border (no corner badges).
- 💬 **Discord feed**: the worker mirrors bounty takeovers and first clears to a channel webhook, so `#goalmas-leaderboard` updates by itself.
- 🌗 **Three colour themes** sharing one layout (see [Themes](#-themes)).

---

## 🎨 Themes

Three themes share **the same layout**. Only colours, transparency and corner radius change. Switch with the `UI Theme` dropdown (`Settings → Plugins → GoalAdvent`); Galaxy is the default.

| Theme | Look |
|---|---|
| 🌌 **Galaxy** (default) | Transparent glass over the game, frosted tiles and buttons, two live sliders: `Glass Opacity` and `Button opacity` |
| 🖤 **Obsidian** | Matte carbon, dark tiles, driven by the button colour settings |
| 🔵 **Classic** | The stock Openplanet look: same window, buttons, tabs and text colours as the rest of the interface |

`Classic` reads its structural colours from the live Openplanet style, so it matches every other plugin window instead of approximating it. `Obsidian` and `Galaxy` are the custom skins and therefore the only ones that use the `Button colour` family; Classic deliberately ignores those four settings.

In Galaxy, intermediate containers stay fully transparent so layers do not stack into an opaque wall: `Glass Opacity` (15–80%) tints the window, `Button opacity` (5–60%) sets the frost of buttons, tabs and tiles. Both apply live.

---

## ⚙️ Settings

All options live in Openplanet's plugin settings (there is no separate in-plugin settings window).

| Setting | Default | Meaning |
|---|---|---|
| `Show dashboard on start` | on | Open the window with the game |
| `Show advanced settings` | off | Master gate for dev/admin options (test mode, QA preview, debug, map overrides, sync internals) |
| `UI Theme` | Galaxy | Classic (stock look) / Obsidian (matte) / Galaxy (glass) |
| `UI Size` | Small | Preset (VerySmall … Huge) or Custom |
| `Glass Opacity` | 0.45 | Window tint strength (Galaxy only) |
| `Button opacity` | 0.14 | Frost strength of buttons, tabs and tiles (Galaxy only) |
| `Button colour` / `hover` / `active` | dark grey | Button and tile colours (Obsidian and Galaxy) |
| `Text colour` | near white | Dashboard text in every theme |
| `Show snowflake colour token` | on | Show the three-letter day colour in the tile tooltip |
| `Show day details` | off | Side panel with details instead of the full-width grid |
| `In-race HUD` | off | Compact Goal Hunt panel, shown only inside an active race session (hidden in menus and the editor) |
| `Show in-game tips` | on | Short hint in the calendar tab |
| `Show notifications` | on | Banners for completed days and bounties |
| `Auto sync` | on | Refresh results every 20 seconds |
| `Sync mode` | 0 (effective 2) | 0 auto/offline, 1 shared folder, 2 HTTP worker (advanced) |
| `Worker URL` | baked in | Cloudflare Worker base URL (advanced) |
| `Event server keyword` | pursuit | Restrict detection to the event server |
| `Allowed titlepacks` | Pursuit, PursuitStadium | Title ids where detection may run (spaces after commas are ignored) |
| `Automatic season year` | on | Follow the real UTC date (Dec 2026 = season 2026). Turn off to pick a fixed year |
| `Event year` | 2027 | Slider 2026-2035, used only when Automatic is off. Picks the December season for calendar, leaderboard and feed |
| `Map UID to day` | empty | `UID=day` pairs for maps without `#N` (advanced) |
| `Force current map as day` | 0 | 1–25 override for testing (advanced) |
| `Debug overlay` | off | Admin diagnostics window (advanced) |
| `QA preview` | 0 | Review the finished UI without saving or submitting: 0 off, 1 all 25 days done, 2 CP tier mix, 3 finale only (advanced) |

---

## 🏁 Map detection

The plugin tries these in order:

1. 🛠️ `Force current map as day` (1–25), then a number in the map name (`#7 Goal Hunt`, `Goal Hunt Day 7`, `GH 7`). Format codes are stripped.
2. 🆔 **UID mapping**: the first submit sends `mapUid`; the worker stores `UID → day` in D1 and shares it through `/state`. A new map works for everyone after the first run.
3. 🗺️ **MapType** `TrackMania\GoalHuntArena` is authoritative and bypasses the server/titlepack gate.
4. 📅 **UTC bucket fallback**: during the event, a Goal Hunt map without a number is assigned to today's bucket.
5. 🛠️ **Manual fallbacks**: **Assign this map to day N** in the debug panel or the `Map UID to day` setting.

Set `Event server keyword` to part of the server name or login so editor and other servers are ignored. An empty value accepts everything (test mode). `Allowed titlepacks` compares the base title id before `@author`.

---

## 🔄 Sync modes

| Mode | Transport | What you need |
|---|---|---|
| `0` | Offline | Nothing. Progress is kept in `GoalmasAdvent.json` in plugin storage |
| `1` | Shared folder | SMB / OneDrive / Dropbox folder, one JSON per player |
| `2` | HTTP worker | Free Cloudflare Workers + D1 (already deployed) |

Redeployment steps: [backend/DEPLOY.md](backend/DEPLOY.md).

---

## 🗄️ Admin & debugging

### Live database

- 📊 Read-only admin page: `https://goalmas.tomekdot.workers.dev/admin?token=<ADMIN_TOKEN>` (players, bounties, learned map UIDs, recent events). The token is a Worker secret and is deliberately **not** stored in this repo.
- 🧰 Raw D1 tables: Cloudflare dashboard → Workers & Pages → D1 → `goalmas`.
- ☁️ Worker health check: `https://goalmas.tomekdot.workers.dev/`

The reset route is restricted to the owner account and the admin secret. A player cannot reset anyone's progress.

### Debug overlay

Enable `Debug overlay` in settings. A `Debug` item appears in the plugin menu with a live state window:

- ✅ `SERVER ONLINE` / ❌ `NOT CONFIRMED`, HTTP code, last-sync age, board rows
- 🎯 detected Goal Hunt day and playable state
- 📤 submit queue, CP counters, API URL, event-server check, map name/UID
- 🔘 buttons: **Test server**, **Run sync now**, **Copy log to clipboard**, **Clear log**

A `[goaladvent][DBG]` line is written to `Openplanet.log` on load and on every map change. **Copy log to clipboard** packages state, status, test result and errors into one pasteable block.

---

## 🧪 Release QA

Node only, no dependencies:

```
node tests/qa_checks.js
node tests/qa_checks.js --live
```

It checks source hygiene, constants shared with the worker, rest days, CP tiers, server-clock gating, admin reset guards, the QA preview, the 02:00 UTC bucket and the worker syntax. With `--live` it also probes the deployed worker.

The result is written to `tests/qa-result.json`. With the debug overlay on, the log line shows `qa=passed` (or `failed`) next to `qaPreview=N`. Keep it green before a release.

---

## ❓ Troubleshooting

| Symptom | Fix |
|---|---|
| Plugin not in menu | Check `PluginsEnabled` in `Settings.ini` and reload scripts |
| `No Goal Hunt map detected` | The map has no `#N`: use the debug assign button or set a UID mapping |
| `submit: HTTP 403` | The server says that day is not open. Check the PC clock and the December date; a future day cannot be published |
| `Attempted to suspend...` | Fixed by running HTTP sync in a coroutine (`startnew`) |
| Raw `$fff` codes in feed | Fixed: notifications and feed rows use one sanitizer |
| Leaderboard disagrees with `TOTAL SCORE` | Updated worker scoring: submit once to migrate |
| `Script compilation failed` | Check `Openplanet.log`, then reload scripts |
| Test data left before the event | On the admin page (secret token required) use `Reset owner test data`; the next sync clears the local save too |

---

## 📁 Source layout

| File | Responsibility |
|---|---|
| `src/Config.as` | Settings, tuning constants, global state, storage paths |
| `src/Calendar.as` | Day titles/hints/fragments, dates, badges, scoring, JSON save |
| `src/GoalHunt.as` | Identity, map detection, checkpoint counting, rewards, upload |
| `src/Sync.as` | Banner/feed, HTTP/folder transports, `/state` parsing |
| `src/UI.as` | Dashboard layout, tabs, grid, HUD, feed |
| `src/Theme.as` | `ThemePalette`: colours, alpha and radii for both themes |
| `src/Debug.as` | Admin diagnostics and log line |
| `src/Main.as` | Entry points (`Main`, `Update`, `Render`, `RenderInterface`, `RenderMenu`) |
| `backend/worker.js` | Cloudflare Worker + D1: `/state`, `/submit`, `/admin`, `/admin/reset` |
| `backend/schema.sql` | D1 tables (`players`, `bounties`, `events`, `map_days`, `bounty_bonus`, `meta`, `day_cp`) |
| `backend/wrangler.toml` | Worker/D1 deployment config |
| `backend/DEPLOY.md` | Free-tier deployment guide |

---

## 📜 Changelog

Every release is a dev build. Tags match `info.toml` exactly and the package `goaladvent-dev.op` is rebuilt by CI on each `v*` tag.

### 1.3.1 - 2026-12-30

- The Event year control is now an **Automatic season year** toggle (on by default) plus an **Event year slider (2026-2035)**. With Auto on the plugin follows the real date, so players updating after the event land on the just-finished 2026 season and still see all their unlocked days; turn Auto off to preview 2027 and later.
- The 2026 leaderboard, bounties and Live Feed were reconciled with players' offline `GoalmasAdvent.json` saves (Mode 0): missing days, bounty records and feed events were merged into the archive without touching the 2027 tables.

### 1.3.0 - 2026-12-30

- The calendar is ready for the next season: the new `Event year` setting (Event category) switches the whole calendar to another December. This dev build ships with `2027`; clear the field for the automatic current season.
- Rest days are no longer a fixed 2026 list: they are the Tuesdays inside 1-25 December of the selected year (2026: 1, 8, 15, 22; 2027: 7, 14, 21). Day titles and hints adapt when the schedule shifts, so a former rest slot used as a hunt day no longer shows a stale "Rest Day" label.
- Moon phases and the finale code follow the selected year instead of 2026.
- The in-race HUD renders only inside an active race session (countdown, driving, finish); it no longer appears in main menus, server/vote screens or the editor.
- `Allowed titlepacks` accepts the readable `Pursuit, PursuitStadium` form; spaces around entries are trimmed.
- Leaderboard, bounties, day CP and day colours are **season-scoped**: the client sends the Event year as `season`; the worker keeps 2026 in the original tables (finished and archived) and gives 2027+ fresh `*_s<year>` tables. The local save is season-scoped too (`GoalmasAdvent.json` for 2026, `GoalmasAdvent-<year>.json` later), so testing a new season never touches 2026 progress. The leaderboard header shows `SEASON <year>`.
- The starter badge follows the season (`GOALMAS-2026` for the legacy season, `GOALMAS-2027` for the new one); existing badge rows are preserved.
- The worker derives the rest-day list per requested season and accepts an optional `OFF_DAYS` env override.

### 1.2.0-dev - 2026-12-18

- The plugin is called **GoalAdvent** now - no year in the name - and the calendar is year-agnostic: days are bucketed by December month and day only, so 2027 and later work unchanged.
- `Obsidian` replaces the old `GoalAdvent` theme name: the theme list is `Classic` / `Obsidian` / `Galaxy`, the same palette as Map Search and the Moon Phase Calendar.
- Galaxy is one glass sheet: inner containers, table rows and disabled chips are light translucent washes instead of opaque black cards, with thin bright borders.
- New background options: a dim layer behind the dashboard, three bundled transparent background presets (`Clouds`, `Snow`, `Glow`), a custom image path and an animated snow bokeh overlay (`Snow overlay`, `Snow amount`, `Snow opacity`).
- The in-race HUD progress bar follows the reached milestone colour (no more double emerald) and the panel gets a soft drop shadow.
- The dashboard can no longer be resized below its designed size.
- Goal Hunt detection and scoring only run on the allowed Pursuit titlepacks, even for a GoalHuntArena map from another titlepack.
- Flat title bar and flat tab row shared with Map Search and the Moon Phase Calendar; the tab row no longer draws a hairline.

### 1.0.9-dev - 2026-12-05

- `Classic` is the real stock Openplanet theme now: window, child panels, buttons, tabs and text are read from the live ImGui style, and action buttons are pushed no colours, so the dashboard matches every other plugin window.
- `Galaxy` stops stacking opaque containers: the window tint is the only dark layer, so `Glass Opacity` changes the whole dashboard instead of only the frame.
- New `Button opacity` slider (5-60%) sets the frost of buttons, tabs and calendar tiles in Galaxy; both sliders apply live.
- The `Button colour`, `Button hover colour` and `Button active colour` settings were dead - nothing read them. They now drive buttons and calendar tiles in Obsidian and Galaxy, and the tile colours follow them.
- `Classic` deliberately keeps the stock button palette, so the four button colour settings say so in their description.

### 1.0.8-dev - 2026-12-04

- The README screenshot is 1152x648 (16:9) with the dashboard against the in-game starfield, and the release package now ships `docs/` so the image also resolves inside the `.op`.

### 1.0.6-dev - 2026-12-04

- The day status next to the title is a tinted capsule instead of a bare word.
- Tile captions follow the state (`DONE` emerald, `REST` purple, `x2`/`FINAL` gold); the snowflake keeps the day colour.
- The footer carries a state dot, the ellipsized status and the player count plus build version on the right.

### 1.0.5-dev - 2026-12-04

- The tab row is one segmented control: transparent borders, a soft tinted fill and a 2 px accent bar on the active tab, one hairline under the row.
- The sync action is a labelled `SYNC` pill (`...` while busy) instead of a lone circular-arrow glyph.
- A completed tile says plain `DONE`; the border colour carries the tier.
- Reward feedback uses a single channel: `ShowBanner()` no longer also fires an Openplanet toast, so events are not announced twice.

### 1.0.4-dev - 2026-12-04

- Calendar tiles are neutral (background, border, caption) and every day draws the same snowflake in `DayColour(day)`; the finale keeps the trophy. A day's colour appears on unlock.
- Completion and run tier stay readable through the border and the `DONE` caption.

### 1.0.3-dev - 2026-12-04

- Log cleanup: expected server answers (403 day-not-open, 400 rejected run, 429 cooldown, failed poll) are warnings, not errors; one `DebugLog()` ring with `(xN)` collapsing and `print` only with the debug overlay.
- `ApiErrorReason()` is self-contained, and the debug panel's `g_confirmReset` state is declared again (it broke the whole compile).
- Save guard: an unreadable or newer save is copied to `GoalmasAdvent.preserved.json` before anything is written; the schema version is the named `SAVE_SCHEMA_VERSION` constant and keys are append-only since 1.0.0.

### 1.0.2-dev - 2026-12-02

- Performance: the UI scale is computed once per frame (`g_uiScale`/`g_uiK`), long leaderboard and feed tables draw only visible rows with `UI::ListClipper`, and the in-race HUD is compacted to one title row, one progress bar and the bounty line.
- Tile tooltips are built only while a tile is hovered.

### 1.0.1-dev - 2026-12-01

- `/submit` gained a realism floor: the client sends the run duration as `timeMs` and the worker rejects a payload whose CP count exceeds one checkpoint per second.
- Deployment notes cover a WAF per-IP rate limit in front of the worker.

### 1.0.0-dev - 2026-12-01

- First public dev release: 25-day Goal Hunt calendar, server-clock day gating, shared leaderboard, daily bounty, badges, milestones, three themes, offline / shared-folder / HTTP sync and the admin reset route.

---

## Contact

- Author: `tomekdot`
- Team: `vitalism-creative`
- Discord: `@tomekdot`

---

## 📝 Notes

- The local JSON file is authoritative; the worker is a shared mirror.
- `Update(float dt)` receives milliseconds; timers use seconds.
- CP counting uses a monotonic per-run counter over `CTrackManiaPlayer.ScriptAPI.CurRace.Checkpoints`, with lap and trigger identity for later laps, accumulated for the whole 02:00 UTC bucket. Milestones are display-only.
- Cloudflare's free tier handles ~30 concurrent players with a large margin.
- Release notes are generated from the commit subjects on each `v*` tag; the curated, player-facing list lives in [Changelog](#-changelog): <https://github.com/tomekdot/goaladvent-dev/releases>
