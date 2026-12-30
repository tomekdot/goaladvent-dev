# GoalAdvent dev - agent instructions

Source of truth for any AI agent working in this repository. Read it before
editing code. The broader workspace rules also apply:
`C:\Users\tomekdot\Openplanet4\AGENTS.md`.

## 1. Project identity

- **GoalAdvent** - a 25-day Goal Hunt advent event for **ManiaPlanet 4** with
  **Openplanet 1.29.14**. Dev-only build; never submit to the official
  Openplanet plugin list.
- Folder / repo / package: `goaladvent-dev`.
  Remote: `https://github.com/tomekdot/goaladvent-dev`, default branch `main`,
  active feature branch `ui-layout-fixes`.
- Version: `info.toml` is the single source of truth and is bumped with every
  release tag - never hardcode the current version number in this file.
  Development builds use the `-dev` suffix (`v1.3.1-dev`); a stable release
  requested by the owner drops the suffix (`1.3.0`, tag `v1.3.0`). The tag must
  equal `info.toml` exactly; keep the debug-only `PLUGIN_VERSION` in
  `Config.as` in sync with it. Each release bumps the patch by one; only a
  deliberate milestone changes the minor number.
- Leaderboard points come from `scoreFromBests(bests)`: best 15 of days 1-24
  plus finale. Each day stores `pts` and a one-time bounty flag `b` in `bests`.
  Verified with 3x100 CP submits -> 300 points in `/state`.
- Renamed: folder / repo / package are `goaladvent-dev`, display name is
  `GoalAdvent`. Deliberately unchanged: Cloudflare worker + D1 name `goalmas`,
  API URL, save file `GoalmasAdvent.json` and badge codes `GOALMAS-*` - changing
  those would break live data and saved progress.
- AngelScript 1.29 rejects `&inout` on primitives (e.g. `bool`); use plain
  `bool&` for an in/out reference parameter. This broke the whole compile in
  `DrawMpSpan()` once.
- Top bar uses 16 px title / 13 px tagline; the footer uses 13 px text. Footer
  reserve is `FooterHeight()` = 30 px, subtracted from the tab content child so
  the status line sits low without a tall empty band.
- New maps are learned automatically: the plugin sends `mapUid` with every
  submit, the worker stores it in D1 `map_days` and returns it as `mapDays` in
  `/state`. Detection order: override -> server mapDays -> local UID setting ->
  name parser (#N / Day N / GH N / goalhuntarena) -> UTC date during the event.
- `/submit` must accept runs on every day. The old Tuesday 403 check was
  removed from `backend/worker.js` after a real Goal Hunt map mapped to day 1
  was rejected; redeploy with `wrangler deploy` from `backend/` after edits.
- Detection order: `S_MapDayOverride` -> `S_MapUidDays` (UID=day pairs) ->
  `#N Goal Hunt` name parser. Maps like "Goal Hunt - Minesweeper" have no
  number, so they need a UID mapping; the debug button adds the current map to
  the selected day immediately.
- Debug panel has `Copy log to clipboard` (`IO::SetClipboard`), which pastes
  the full state line, status, server-test result and every log line as one
  block. Keep `DebugStateLine()` as the single source for log and clipboard.
- Logging policy (`Debug.as`): one `DebugLog(level, source, detail)` writes the
  capped (`DEBUG_LOG_MAX = 50`) ring `g_debugLog`, collapses a repeated
  identical line into `(xN)` and only echoes to `Openplanet.log` when `S_Debug`
  is on - a normal player's log must stay clean. `DebugError()` = `ERR` is for
  something the plugin failed to do (no request object, HTTP 5xx); `DebugWarn()`
  = `WARN` is for an expected server answer (403 day-not-open, 400 rejected
  run, 429 cooldown, a failed poll) that the client handles on purpose. Never
  print per frame or per poll.
- `/submit` response handling: 200 saves, 403 means the PC clock is wrong (drop
  the run, tell the player), 400 means the worker refused the payload
  permanently (`unrealistic`, CP out of range) so the run is dropped after one
  line that carries the server's `error` code via `ApiErrorReason()`; 429 is the
  submit cooldown and is the only retryable rejection. 5xx retries with
  `QueueSubmitRetry()` (`g_submitRetries` caps it at 5).
- The optional day-details strip (`S_ShowDayDetails`, default off) is split:
  a non-scrolling body child plus a fixed 46 px action row (`RenderDayAction`)
  so the button is always visible. The default view is the full-width grid
  with a thin day bar (`RenderDayBar`) below it. Never pin the button with
  `SetCursorPosY()` on the whole panel again.
- Readiness at a glance: debug panel starts with SERVER ONLINE / NOT CONFIRMED,
  HTTP code, last-sync age, board row count and Goal Hunt map detection. The
  `Test server` button runs `SelfTestServer()` (a coroutine) and prints OK/FAIL.
  The footer shows the same live health plus player count.
- `SyncState()` yields on HTTP and **must** be launched with `startnew()` from
  any UI path (`SyncNow()`, buttons). Direct calls are only valid inside
  coroutines (`AutoSyncLoop`, `Coroutine_SubmitCp`). Calling it from `Render()`
  throws `Attempted to suspend in script context that does not support suspension`.
- Backend is live at `https://goalmas.tomekdot.workers.dev` and baked
  into `DEFAULT_API_URL` in `Config.as`, so sync mode 2 is automatic for every
  player. D1 `goalmas` ID is in `backend/wrangler.toml`; redeploy with
  `wrangler deploy` from `backend/`.
- Map detection order: `S_MapDayOverride` -> server `mapDays` (UID) -> local
  `S_MapUidDays` -> name parser (`#N`, `Day N`, `GH N`, `goalhuntarena`) ->
  MapType `TrackMania\GoalHuntArena` -> UTC event day. A MapType containing
  `GoalHuntArena` is authoritative and **bypasses** `OnEventServer()` (the
  titlepack/keyword gate); without it the gate still applies. When there is no
  day in the name or UID mapping and we are outside the event window, a real
  Goal Hunt map maps to `g_selectedDay` (usually 1) so QA is not stuck at 0.
   A number in the map name (`#24`, `Day 7`, `GH 7`) is checked BEFORE UID
   mappings, so a stale `mapDays` entry cannot override it.
  `CurrentTitleId()` returns an id with an author suffix in MP4 (observed
  `Pursuit@domino54`); `TitleIdBase()` strips everything from `@` and allowed
  entries are matched by prefix, so `Pursuit` accepts both `Pursuit@domino54`
  and `PursuitStadium@author`. `CurrentMapName()` and the live `detected day`
  are shown in the debug panel with `title` / `titleRaw`; a
  `[goaladvent][DBG] Map ... -> day ...` line is logged on every map change
  when `S_Debug` is on.
- Header card is a single row: tagline on the left, sync/save/reset/theme
  icon buttons on the right. Progress numbers live only in the footer
  (points | gifts | badges, with icon anchors); no header progress strip.
  Navigation is a compact four-tab bar (Calendar / Leaderboard / Live feed /
  Bounties), not a sidebar. The standalone Finale tab was removed because it
  did nothing; day 25 still lives in the calendar and in scoring. The footer
  shows connection status. Every tab has a tint from `TabTint()` (Calendar
  gold, Leaderboard teal, Live feed emerald, Bounties purple). The row is a
  segmented control, not four boxes: transparent borders, flat labels, the
  active tab a soft tinted fill (`tint * 0.20`) with a 2 px accent bar on its
  bottom edge, and one hairline under the whole row. The sync action is a
  labelled `SYNC` pill (58 px, ice-blue border, `...` while busy) on the right
  end - an icon-only 28 px square read as a stray glyph. Never a white fill.
- Admin debug: `S_Debug` (Settings -> Advanced -> Debug overlay) adds a `Debug`
  menu item and writes one `[goaladvent][DBG]` line on load. `LogDebugState()` is
  the single place to extend when adding a new diagnostic field.
- There is NO in-plugin settings window. All options are `[Setting]` globals in
  `Config.as`, edited only in Openplanet -> Settings -> Plugins -> GoalAdvent.
  `Glass Opacity` and `Button opacity` use min/max there; changing either
  updates the palette on the next frame.
- `Show advanced settings` (`S_Advanced`, default off) is the master gate for
  dev/test/admin controls. Eight options are `if="S_Advanced"` and live in the
  `Advanced` category: QA preview, debug overlay, test mode, map UID/day
  overrides, sync mode, worker URL and shared folder. `if=` hides rows only -
  saved values still apply, so never change logic behind that gate.
- `S_QaPreview` (Advanced, 0 off / 1 all days / 2 CP tiers / 3 finale only)
  fills the in-memory arrays with a mock 25-day season for release review.
  `ApplyQaPreview()` runs after `LoadProgress()` and after every `ApplyState()`;
  while it is on, `SaveProgress()`, `TrackGoalHunt()` and the submit path are
  disabled so the real save and D1 are untouched. `g_previewActive` latches on
  the first preview fill and is cleared only by `ResetProgress()`, so
  `SaveProgress()` still refuses after the setting returns to 0 - not even the
  `OnDisabled` save on unload can write a mock season to disk. Openplanet caches newly
  added settings until a full restart - to test a variant before that, change
  the default in `Config.as` and reload. Setting the mode back to 0 does not
  need a reload: `SyncQaPreviewMode()` in `Update()` notices the transition and
  calls `LoadProgress()` so the mock arrays are dropped and the real save is
  read again. Only do it before the next run - once the preview is off, a
  save is allowed again.
  To force a clean local slate, create `.qa-clean-slate` in the plugin folder
  and reload: `LoadProgress()` deletes it, sets `S_QaPreview = 0`, resets the
  arrays and writes a fresh save; `SaveProgress()` skips writes while the
  marker exists so an unload cannot restore preview data.
- QA gate: `node tests/qa_checks.js` (add `--live` for worker checks). It writes
  `tests/qa-result.json` with `status: passed|failed`; the debug panel shows
  it as `qa=passed` through `QaResultText()` in `Debug.as`. Keep it green
  before tagging a release.
- `S_ShowOnStart` defaults to `true` - the dashboard opens by itself. There is
  deliberately no startup banner; banners are only for in-game Goal Hunt events.
- The in-race HUD (`RenderGoalHuntHud()`) is opt-in: `S_ShowHud` defaults to
  `false`, and the function returns before `UI::Begin()` when it is off, when
  `InActiveRace()` is false (no playground/local race script - menus, server
  screens, editor), or on a local server. `InActiveRace()` accepts
  BeforeStart/Running/Finished so the Esc pause menu keeps the HUD but main menus
  do not. The dashboard carries the same numbers. While driving it stays
  to one title row (`#N GOAL HUNT` + `x1`/`x2`), one 20 px progress bar with
  `dayCp CP | milestone` inside, the map CP status, the bounty line and the
  best/tier. Goal, run CP, day total, the milestone ladder, warmup and bucket
  live in a tooltip shown while the mouse is over the window
  (`UI::IsMouseHoveringRect`); twelve permanent lines were unreadable in a run.
- Reward feedback is a plain `ShowBanner()` toast drawn by the plugin. There is
  no gift-opening overlay and no second Openplanet toast: `ShowBanner()` used to
  also call `UI::ShowNotification()`, so every event appeared twice. A completed
  tile shows a plain `DONE` caption and the tier border; no corner badges and
  no tier word in the caption.
- Discord mirror: worker secret `DISCORD_WEBHOOK_URL` posts an embed for every
  bounty takeover (holder change) and first day completion. Repeated +0 submits
  stay silent. `/admin` shows `Discord webhook: configured / not set`.
- The worker has a read-only `/admin?token=<ADMIN_TOKEN>` HTML page (secret is
  never committed) and D1 can be browsed in the Cloudflare dashboard.
- Admin reset: `POST /admin/reset?token=<ADMIN_TOKEN>` with JSON
  `{ "accountId": "tomek_k.", "confirm": "RESET" }`. It requires the secret
  **and** the fixed `OWNER_ACCOUNT_ID`, so only the owner's test data can be
  wiped; no token in the request means 404, any other account or confirm value
  means 403. The route deletes that player's row and bounty bonuses, resets any
  bounty they hold to MoonBot by matching `bounties.holder_id` (legacy rows
  with an empty id fall back to the display name), deletes their `day_cp`
  buckets, clears their submit cooldown key and bumps `meta.reset_epoch` (Unix seconds,
  must fit an AngelScript int). `/state` returns `resetEpoch`; the plugin
  clears its local save once when the value changes. The admin page has a
  button that calls this route after a confirmation. Use it to clean test
  data before the event starts.
- `[Setting]` entries carry user-facing `description` (and `min`/`max` for
  numbers), following the style of `event-calendar-dev`. Every `vec4` colour
  setting uses the `color` flag, so Openplanet shows an RGB picker instead of
  four raw numbers.
- Stat-card icons are centred with a borderless `Button` + `ButtonTextAlign`;
  do not go back to manual `MeasureString()` offsets for icon glyphs.
- Progress bars thinner than ~20 px must not carry overlay text; put the label
  on its own line.
- Calendar tile height is derived from available column height (60-84 px);
  moon percentage sits on its own centred line below the status, never in the
  top-right corner where it collided with the tile icon.
- The dashboard never exceeds the display. `UiScale()` caps the chosen preset so
  the designed 920x620 window fits inside 92% of the screen, and
  `SetNextWindowSizeConstraints` uses 96% width / 94% height as the maximum, so
  a window saved larger in an earlier session is clamped as well. The four tabs
  share the leftover width evenly (`extra` in `RenderWorkspace`) and the sync
  icon lands on the right edge instead of being pushed out. Tab content lives
  in the `##goaladventContent` child, whose height reserves the footer
  (`FooterHeight()` = 30 px), so tables take `vec2(0, 0)` and fill that child.
  They keep `TableFlags::ScrollY` - the main window still refuses the mouse
  wheel, so a table without `ScrollY` makes its lower rows unreachable. Fixed
  columns use `ColW()`, which keeps the designed minimum but grows to the
  measured header or value (`BOUNTIES`, `000 CP | 50+`) instead of clipping it.
  A tile caption degrades `02 | DONE` -> `02` by measured width; the tier name
  lives in the tooltip and in the border colour, not in the caption.
- `ApplyUiScale()` caches the scale once per frame (`g_uiScale`/`g_uiK`):
  `UiScale()`/`UiK()` are plain getters, so a few hundred `UiK()` calls per
  frame no longer read settings and `Display::GetWidth/Height`. Every render
  entry point (`RenderDashboard`, `RenderBanner`, `RenderGoalHuntHud`) calls it
  before drawing geometry.
- Tile tooltips are built only under `UI::IsItemHovered()`. Building 25
  snowflake/milestone strings per frame was pure waste - at most one tile is
  hovered.
- The calendar selects `CurrentEventDayUtc()` on the first frame
  (`g_selectedInit`) and marks that tile with a 3 px `IceBlue()` bar. The
  dashboard opens on today, not on day 1.
- Leaderboard and feed tables freeze the header row (`TableSetupScrollFreeze(0, 1)`)
  and draw only visible rows with `UI::ListClipper`; `DrawMpName()` parses the
  nickname character by character, so a long board was real per-frame work.
  Every clipped row must stay the same height.
- The footer (`RenderFooter()`) is the only place `g_status` is shown: it
  prints `Syncing with server...` while a sync runs, else the last status or
  `Ready`, ellipsized to the window width with the full text in a tooltip. The
  per-tab Refresh buttons were removed to give the tables that 30 px back;
  empty states keep their Refresh button.
- The Bounties tab colours a day green from `DayDone(day)`, not
  `g_opened[day - 1]`: `/state` raises a mirrored best without flipping the
  local opened flag. The day-details pane carries a single `DAY COLOUR` row
  (`DayColourName(day)` + `| rest night` on off days) and no separate
  `SNOWFLAKE` row, and its body scrolls with a 6 px scrollbar.
- `TextMuted()` is deliberately 40% brighter than the raw palette value so
  labels, hints and footer text stay readable. Adjust there, not in `Theme.as`.
- `Transparent Glass` uses neutral backgrounds (R == G == B). Intermediate
  containers must stay `alpha = 0` (`containerBg`) or transparency stacks into
  an opaque wall. The window tint is `S_GlassOpacity` (0.15-0.80, default 0.45),
  matching the Galaxy look of event-calendar-dev; `windowBg` uses the same
  neutral `vec4(0.055, 0.055, 0.067, a)`. `PushDashboardStyle()` MUST happen
  before `UI::Begin()` in `RenderDashboard()` - the window background is
  painted inside `Begin`, so pushing after it leaves opacity ineffective.
- Three themes share the **same layout**: `Classic`, `Obsidian` and `Galaxy`,
  selected with the single `UI Theme` dropdown (`S_Theme`). Galaxy is NOT
  controlled by a separate toggle (`S_GalaxyOn` was removed); `GlassTheme()`/
  `GalaxyTheme()` only check `S_Theme == UiTheme::Galaxy`. `Glass Opacity` and
  `Button opacity` are both `if=`-gated for Galaxy and clamped again by
  `GlassAlpha()`/`ButtonAlpha()`. `Theme.as` holds `ThemePalette` and
  `RefreshPalette()`. UI code reads colours only through `Gold()`,
  `TextMain()`, `g_palette.*` wrappers - never hard-code a colour in a layout
  function. `Render()` and `RenderDashboard()` call `RefreshPalette()` before
  drawing.
  - **Classic is the stock Openplanet look**, the same approach as
    `event-calendar-dev`: `SetClassic()` reads `UI::GetStyleColor()` for
    window, child, button, border, text and tab colours, `GlassButton()` returns
    a plain `UI::Button`, the tab row uses the stock tab fill and the accent bar
    is skipped. Never invent a blue palette there again - pushing the stock
    values is a no-op, which is exactly why the theme looks native.
  - **Obsidian and Galaxy are the custom skins** and the only themes driven by
    the `Button colour` / `Button hover colour` / `Button active colour`
    settings. Those settings were dead once (nothing read `g_palette.buttonBg`);
    tiles now read `S_ButtonColour` / `S_ButtonActiveColour`, so keep them wired.
  - Galaxy uses the window tint as the only dark layer: children, columns and
    the grid are `alpha = 0`, tiles/buttons are white frost at `Button Alpha`.
    Stacking an opaque child on the window was what made `Glass Opacity` look
    inert. Tab fills come from `g_palette.tab*`; no white hardcoded tab colours.
  Calendar tiles carry **no corner checkmarks or tier dots**, and every day
  uses the same centre icon: a snowflake in `DayColour(day)` (the finale keeps
  the trophy). Only that glyph carries the day colour - the tile background,
  the border and the caption are neutral, so 25 tiles differ by one snowflake
  and by the `DONE`/`x2`/`REST` caption, never by a whole-tile tint. A day's
  colour appears once `SnowflakeRevealed(day)` is true, i.e. on unlock.
  The border colour still marks a completed day and run tier.
- The Bounties table's MAP column shows the day name (never the raw map name)
  with a snowflake in that day's colour; its tooltip carries the colour token.
- Release workflow pins `ubuntu-24.04` and `actions/checkout@v6` (Node 24).
  Do not revert to `ubuntu-latest` or `checkout@v4` - GitHub warns about both.
- `main` is the default branch and the source of releases. Merge feature work
  there first, then push a `v*` tag from `main`.
- Display name is `GoalAdvent` in the README and UI; folder/repo/package id is
  lowercase `goaladvent-dev`. Keep uppercase data identifiers unchanged:
  `GoalmasAdvent.json` (save file, would reset progress) and badge codes such as
  `GOALMAS-2026`.
- Pushing a `v*` tag runs `.github/workflows/release.yml`, which zips
  `info.toml`, `README.md` and `src/` into `goaladvent-dev.op` and publishes a
  GitHub release automatically. Do not upload the asset by hand. Release notes
  are a short human-readable list of commit subjects since the previous tag,
  not just the auto-generated Full Changelog.
- **Everything in English**: code, comments, identifiers, UI strings, docs.
  Chat with the user may be Polish. Source files (`src/*.as`, `backend/*`) must
  contain no non-ASCII text; `README.md` may use emojis for readability.

## 2. Layout

| Path | Responsibility |
|---|---|
| `src/Config.as` | Settings, tuning constants, global state, storage paths |
| `src/Calendar.as` | Day titles/hints/fragments, `g_offDays`, dates, scoring, save/load |
| `src/GoalHunt.as` | Identity, `#N Goal Hunt` detection, checkpoint counting, submission |
| `src/Sync.as` | Banner/feed, shared-folder + HTTP transports, `/state` parsing |
| `src/UI.as` | Single dashboard layout, tabs, tile grid, HUD, banner, settings |
| `src/Theme.as` | `ThemePalette` - colours, alpha and radii for both themes |
| `src/Debug.as` | Admin diagnostics window + `[goaladvent][DBG]` log line |
| `src/Main.as` | Entry points: `Main`, `Update`, `Render`, `RenderInterface`, `RenderMenu` |
| `backend/worker.js` | Cloudflare Worker + D1: `/state`, `/submit`, `/admin` |
| `backend/schema.sql` | D1 tables (`players`, `bounties`, `events`) |
| `backend/wrangler.toml` | Worker/D1 config (fill in `database_id`) |
| `backend/DEPLOY.md` | Free-tier deployment guide |
| `README.md` | Player-facing overview and install steps |
| `tests/qa_checks.js` | Dependency-free release QA gate, writes `tests/qa-result.json` |
| `DOCS.md` | Full technical reference (rules, architecture, troubleshooting) |
| `goaladvent-dev.op` | Built package - **not** tracked in git; rebuild after changes |

Openplanet compiles `.as` recursively from `src/`; there is no manifest listing.

## 3. Rules that must not be broken

### Event logic (single source of truth)

- Rest days are the Tuesdays inside 1-25 December of the active event year.
  `RefreshSchedule()` in `Calendar.as` computes them from `EventYear()` (2026 ->
  1,8,15,22; 2027 -> 7,14,21; 2028 -> 5,12,19) and rebuilds `g_offDays`; the
  literal `g_offDays = { 1, 8, 15, 22 }` stays only as the initializer/fallback
  and is what the QA regex reads. The worker keeps the same literal
  `TUESDAY_OFF_DAYS` and resolves the live list per request with
  `resolveOffDays()` (year Tuesdays, optional `OFF_DAYS` env override).
  `S_EventYearAuto` (bool, default true) + `S_EventYear` (int slider
  2026-2035, default 2027, `if="!S_EventYearAuto"`) are the season switch. Auto
  follows the UTC clock, so a player updating after the event lands on the
  just-finished season (Dec 2026 -> 2026); turn Auto off and drag the slider to
  preview a future December. `DayTitle()`/`DayHint()` must be used
  instead of indexing `g_titles`/`g_hints` directly, because the authored rest
  slots (1,8,15,22) become normal hunt days when the Tuesday schedule shifts.
  The Pursuit bonus window is 19:00-02:00 UTC (`PURSUIT_BONUS_*_HOUR_UTC`), shown
  by `PursuitBonusOpen()`; it is a schedule label only and never changes scoring.
- Runs played on a `localhost` / loopback server never count: `IsLocalServer()`
  in `GoalHunt.as` makes `TrackGoalHunt()` skip checkpoint crediting there,
  because such a server can be restarted without limit. Only a real server can
  score; the resolved day is kept so rejoining a real server on the same map
  works without another map change. Detection is not just the name: an MP4
  local server reports `ServerName` = the host login and `ServerHost` =
  `#SRV#`, so `ClientIsServer()` (`app.Network.IsServer`) is the reliable
  signal. `CurrentServerHost()`, `CurrentServerOnline()` and `ClientIsServer()`
  are printed in the debug line for live verification.
- Feed events are a log, never a toast: `Sync.as` updates `g_lastTopEvent` for
  the debug panel but never calls `ShowBanner()`. The only banners left are the
  player's own completed-day and bounty feedback.
- `DAY_COUNT = 25`, `GOAL_CP = 10`; days 1-24 score 100, finale 300, bounty 150.
  Checkpoint counting continues past the goal up to `MAX_CP` (tiers at 10, 15
  and 30). The count is a **monotonic per-round counter**, not a raw buffer read:
  `RaceStartTime` identifies the round (a fresh `Running` transition is the
  fallback), and inside a round `g_runCp` only grows. Buffer growth credits the
  difference; when an arena respawn truncates `CurRace.Checkpoints` but the
  newest entry is newer than the last credited time, exactly one checkpoint is
  credited. A respawn or a new lap may empty the buffer without ending the run,
  so no buffer drop is a round boundary - resetting on them discarded earlier
   CP and was the missed-checkpoint bug. Later laps can keep the buffer capped
   at the map checkpoint count; `player.CurLapIndex` plus `CurTriggerIndex`
   and a fresh checkpoint time then credit one CP per physical checkpoint.
   `CurTriggerIndex` alone can advance twice for one checkpoint, so it is
   never the count by itself.
   `g_mapCpPassed` is the per-lap authority: each checkpoint number can be
   credited once per lap, so a trigger index jumping twice for one CP cannot
   add extra points. The set is cleared only when `CurLapIndex` changes, and
   `g_mapCpPassedLap` records which lap it belongs to.
  `ResetRun()` ends one run but keeps the whole-day total; `ResetSession()` is
  only for a bucket change or an admin reset. `g_creditedRunCp` prevents a
  run's CP from being added to `g_sessionCp` twice. Debug shows `liveCp`,
  `trigger`, `cpTime`, `sessionCp`, `dayCp`, `bucket`, `milestone` and `bestCp`.
  `SaveProgress()` runs after a successful upload so CP above 10 is persisted. When the race enters Finished, the pending CP is submitted
  immediately so the leaderboard shows the final run without waiting for the
  debounce timer.
- The event is strictly **1-25 December UTC**; the old 5 January catch-up
  window is gone (`FINALE_GRACE_DAYS` no longer exists). Days are buckets that
  roll at **02:00 UTC** (`DAY_ROLLOVER_HOUR_UTC = 2` in worker and client):
  01:59 UTC on 2 December still belongs to day 1, and 02:00 UTC starts day 2.
  `dayAllowedByServer()` checks day 1..25 against the bucket, so the final
  bucket closes at 02:00 UTC on 26 December. `/state` returns `serverDay = 0`
  plus `bucketDate` / `bucketHourUtc` outside the window. A server-only secret
  `QA_ALLOW_OFFSEASON=1` is the sole off-season escape hatch for QA; it must
  never be set on the live worker and is never exposed to clients. `S_TestMode`
  only affects local map/UID preview and never bypasses the server.
- Checkpoints accumulate for the whole bucket, not per race or per map. The
  worker stores the cumulative total in `day_cp(bucket_date, account_id, day)`
  and `/state` returns `dayCp`; `MAX` keeps a stale replay from lowering it.
  The plugin keeps `g_sessionCp` across map/round changes and resets it only
  when `bucketDate` changes. The scoring formula is unchanged - cumulative CP
  is simply the input where a single-run CP used to be.
- Cosmetic milestone ladder in `Config.as`: `MILESTONE_1_CP`, `MILESTONE_5_CP`,
  `MILESTONE_10_CP`, `MILESTONE_15_CP`, `MILESTONE_30_CP`, `MILESTONE_50_CP`,
  `MILESTONE_75_CP`, `MILESTONE_100_CP`, `MILESTONE_150_CP`, `MILESTONE_200_CP`
  (1 / 5 / 10 / 15 / 30 / 50 / 75 / 100 / 150 / 200), collected in `g_cpMilestones`.
  The tail was tightened from 100/200/300/500 to friendlier 75/100/150/200 in
  1.3.0; `MAX_CP = 500` stays the server submit ceiling. `Calendar.as`
  derives `LastMilestone`, `NextMilestone`, `MilestoneProgress`, `MilestoneText`
  and `MilestoneSummary` from that one list. The HUD shows current CP, last
  reached milestone, next milestone with "to go" and a slim progress bar; day
  details and the tile tooltip show the same ladder. No corner badges, no
  points. Run tiers use the SAME list: `SilverTierCp()` is `g_cpMilestones[3]`
  and `GoldTierCp()` is `g_cpMilestones[4]`, so there are no separate
  `SILVER_CP` / `GOLD_CP` constants that can drift from the milestones.
- Seasons are the Event year (`SeasonId()` = `tostring(EventYear())`), switched
  by `S_EventYearAuto` + the `S_EventYear` slider. The worker keeps 2026 in the original un-suffixed tables
  (`LEGACY_SEASON = "2026"`) and stores every later season in `*_s<year>`
  tables resolved by `seasonTables()` after `resolveSeason()` validates the
  year in 2026..2030 (missing/invalid/out-of-range season = 2026, so old clients and the
  live 2026 board never break). `ensureSeasonSchema()` creates the six season
  tables (`players`, `bounties`, `bounty_bonus`, `day_cp`, `day_colours`,
  `events`); the live feed is per-season too (`pushEvent(env, t.events, ...)`),
  so a new season starts with an empty feed while the legacy `events` table
  keeps 2026 history. Only `map_days` and the submit cooldown stay global,
  while the reset epoch meta key is `reset_epoch` for 2026 and
  `reset_epoch:<year>` later. Discord messages pass through `discordSafe()`
  (mention neutralization + length cap).
  Clients send `season` on `/state` and `/submit`; the starter badge is
  `GOALMAS-<season>` (2026 keeps the literal `GOALMAS-2026`). Local saves are
  season-scoped via `SaveFilePath()`: `GoalmasAdvent.json` for 2026,
  `GoalmasAdvent-<year>.json` otherwise (backup/preserved siblings follow).
  `SyncSeasonSwitch()` in `Update()` reloads the save and clears board/feed
  caches when the year changes; `g_loadedSeason` is set at the top of
  `LoadProgress()` including early returns. The server bucket clock is still
  the only unlock authority - the season year only picks calendar metadata and
  the data partition, never fakes `serverDay`.
- Local JSON (`GoalmasAdvent.json`, or `GoalmasAdvent-<year>.json` for later
  seasons) is authoritative; the worker is a mirror.
  `ApplyState()` writes the save once per poll when `/state` raised the day
  total, a best CP, a bounty record or a badge, so gains mirrored from the
  server survive a restart; an unchanged poll does not touch the disk.
- Map detection uses UID mappings learned by the worker first, then the name
  parser (`#N Goal Hunt`, `Goal Hunt Day N`, `GH N`, `goalhuntarena`), then the
  UTC event day. The old "name only" rule is obsolete.
- Premiere x2, day unlock and the finale window are decided by the **server
  bucket clock**. `/state` returns `serverMonth`, `serverDate` (both shifted by
  the 02:00 UTC rollover), `serverDay`, `bucketDate`, `bucketHourUtc` and
  `dayCp`; `Config.as` keeps a `SERVER_CLOCK_TTL_SEC = 180` mirror and
  `Calendar.as` only falls back to the local shifted clock when offline or
  stale. `/submit` re-checks the day against the bucket and answers HTTP 403
  `day-not-open` for a future or out-of-window day. Never let the client clock
  decide a day.
- `/submit` is rate limited per account with an atomic conditional upsert on
  `meta` key `submit:<accountId>` (`SUBMIT_COOLDOWN_MS = 1000`). It runs before
  any state write and answers HTTP 429 `{ error: "rate-limited" }`, so a burst
  cannot corrupt players/bounties. Admin reset deletes that key.
- Bounty identity is the **account id**, stored in `bounties.holder_id`; the
  `holder` column is a mutable display name only. `/state` returns both
  `bountyHolder` (legacy display string) and `bountyHolderAccountId`. Compare
  ids for ownership; never trust the client nickname. Legacy rows with an empty
  `holder_id` are matched by name only until their next submit. The client
  mirrors the id for the Bounties tab "you" marker and falls back to the name
  when the id is empty.
- The server caps `name` at `MAX_NAME_LEN = 60`, validates `accountId` as a
  non-empty string, `day` 1..25 and `cpCount` 1..`MAX_CP` (500).
- `/submit` also enforces a realism floor: the client sends the run's wall-clock
  duration as `timeMs` (from `g_raceStartStamp`), and the worker rejects the
  submit when `cpCount > floor(timeMs / MIN_MS_PER_CP)` (MIN_MS_PER_CP = 1000,
  i.e. at most one CP per second). A `timeMs` of 0 (joined mid-round, unknown
  duration) skips the check. This blocks the most common forged-submit pattern
  without changing the architecture.
- Run tiers are cosmetic: `GOAL_CP`, `SilverTierCp()` and `GoldTierCp()` in
  `Config.as` define 10 / 15 / 30 CP (the last two read positions 3 and 4 of
  `g_cpMilestones`) and colour the tile border/dot, the day details, tooltip
  and HUD. Tier 1 is bronze, tier 2 silver, tier 3 gold. Points stay
  100 / 300 / 150.
  `ClampCp()` in `Calendar.as` keeps every display inside 0..`MAX_CP` (500),
  the same limit the worker accepts.
- Bounty record: higher CP wins, equal CP goes to the lower `timeMs`. The D1
  `bounty_bonus(day, account_id)` primary key grants the +150 only once per
  player per day; two simultaneous submits cannot double-grant it.
- Optional anti-cheat gate: `S_EventServerKeyword` matches part of the server
  name/login; empty accepts every server (test mode).

### Sync

- Modes: `0` offline, `1` shared folder, `2` HTTP worker. If `ApiUrl()` is
  non-empty (setting or `DEFAULT_API_URL`), `Main()` switches from 0 to 2
  automatically - zero setup for players.
- `SyncNow()` must never start a second request while `g_syncing` is true.
  Refresh buttons additionally use `UI::BeginDisabled(g_syncing)`.
- HTTP requests are coroutines: `Net::HttpRequest@ req` (handle), `yield()`
  until `Finished()`. Never pass a request by value or start parallel submits.

### ImGui / AngelScript (compile-killers verified on MP4 1.29)

Ground truth for any native: `C:\Users\tomekdot\Openplanet4\OpenplanetCore.json`.
Grep it before using a new API. Absent in this build: `I2S`, `UI::TextColored`,
`UI::CalcTextSize`, `GetItemRectMin/Max`, `UI::InputInt3`, `mp.ManiaApp`,
`UI::BeginTable(id, flags)` two-arg form.

- `tostring(uint)` is ambiguous -> cast to `int` or use `Text::Format`.
- No `char()` or char literals; no `out` as an identifier (reserved keyword).
- `AddRectFilled(const vec4&in rect, ...)` takes **(x, y, width, height)**,
  not end coordinates. Passing `x2, y2` paints giant rectangles.
- `DrawList::AddText(const vec2&in pos, ...)` takes a **position**.
- `UI::MeasureString(str, null, size, 0.0f)` returns text size in `vec2`; use it
  for pill widths and right-aligned footer text.
- `UI::GetCursorPos()` exists; `UI::GetCursorPosX()` does **not** in this build.
- Every `SetCursorPos()` that moves the cursor past current content must be
  followed by an item (`UI::Dummy(vec2(0, 1))`) or `EndChild()` throws
  `UI assertion failed ... Please submit an item e.g. Dummy() afterwards`.
- Centring: `UI::StyleVar::ButtonTextAlign = vec2(0.5, 0.5)`. Do **not** call
  `SetCursorScreenPos()` inside `BeginChild` - it triggers
  `UI assertion failed ... Please submit an item e.g. Dummy() afterwards`.
- Child cards that must not scroll:
  `UI::WindowFlags::NoScrollbar | UI::WindowFlags::NoScrollWithMouse` plus
  `UI::StyleVar::ScrollbarSize = 0.0f`.
- Every `PushStyleColor` / `PushStyleVar` needs a matching pop in the same
  function. `PushDashboardStyle()` = 15 colours + 12 vars,
  `PopDashboardStyle()` pops exactly those counts.
- Json enum member is `Json::Type::Boolean` (not `Bool`). `goaladvent_check.js`
  and `goalmas_check.js` verify all `Json::Type::*` members against the
  whitelist; a wrong one fails compile with `No matching symbol`.
- UI Size uses the same preset dropdown as event-calendar-dev: `EUiScale`
  (VerySmall / Small / Medium / Large / ExtraLarge / Huge / Custom), with
  `Large` keeping the old 1.25 baseline. Custom Width/Height, Position X/Y and
  `Lock Window To Settings` are `if="S_UIScale Custom"`. `ComputeWindowSize()`
  returns the seed size (no `&out` params - the static checker rejects bare
  `out`); `applyAlways` + `CustomWindowLocked()` use `Cond::Always`
  ONLY for a locked Custom window, otherwise `FirstUseEver` so manual drag and
  resize still work. If a Custom setting is unlocked it seeds once and the user
  can move/resize freely. `SetNextWindowSizeConstraints()` still guards the
  minimum. No `NoResize`.
- `ApplyState()` treats `/state` as hostile: every leaf goes through
  `JsonIntOr()` / `JsonStrOr()` / `JsonBoolOr()` with a type check and a CP
  clamp. A malformed response must never throw a script exception.
- `UI::BeginDisabled(bool)` / `UI::EndDisabled()` are available.
- `UI::BeginTabBar(id)` takes only the id. `UI::ListBox(label, int& item,
  string[] items)` exists (value array).
- UI strings stay English. Palette functions live at the top of `UI.as`.
- Keep cards text-wrapped; stat card = 64 px, icon box 36x36 centred vertically,
  label and value on separate rows with a 14 px gap after the box.
- Calendar tiles use absolute column positions derived from
  `GetContentRegionAvail()`; do not use `SameLine()` for the 5x5 grid (it leaves
  an unused strip after column five). Draw the icon and status with `AddText()`
  at the measured centre so a short glyph stays aligned with a wider label.
- Empty-state refresh buttons are centred (`CenteredButton`, FS_BODY); a list
  tab with rows has no bottom button (the footer shows the sync status and the
  tab bar carries the sync icon). Day action
  buttons size to their measured label (`FitLabel` / `FitLabel3`, which has a
  third stub fallback for narrow windows). The day bar keeps the title on the
  left and reserves up to 70% of the row for the button, with a 6 px inset at
  the right border. The button is lifted 8 px so its label lines up with the
  title text, and the grid reserve grows by 10 px to make room. Rest days show no "Pursuit night" line under the title -
  the tile says REST and the details card carries the bonus info.
  The footer alone shows connection status and totals.

### UI text and typography

- Font scale: 13 px for labels and the footer, 15 px for body text and values,
  18 px for the day title and the app name. Nothing below 13 px; do not add
  extra sizes.
- Section headers and card labels are UPPERCASE; navigation, values and
  sentences are sentence case.
- Separators are ` | ` or `:` - never ` - `. Source files stay ASCII, so no
  middle dots or other non-ASCII punctuation.
- Stat card = muted 13 px label above a 15 px value in the main text colour.
- Spell out units: `Last quarter | 56% lit`, `TOTAL 240 pts`.
- Times carry UTC next to local time: `Bonus 20:00 CET (19:00 UTC)`.
- Tone: short, factual, plain English, no exclamation marks. It should read
  like a tool, not a gadget.

### Runtime integration

- `Update(float dt)` receives **milliseconds** (timers are in seconds).
- The dashboard opens on start (`S_ShowOnStart = true`); the only menu entry
  is `Icons::Calendar + " GoalAdvent"` in `RenderMenu()`. Do not add top-bar menus.
- Checkpoint count path (same as working chase-mode overlay):
  `app.CurrentPlayground.Players[i]` -> `cast<CTrackManiaPlayer>` ->
  `player.ScriptAPI.CurRace.Checkpoints.Length`.
- Login: `CurrentProfile.AccountSettings.OnlineLogin` -> `GetLocalLogin()` ->
  `S_Nickname` fallback.
- Never kill `ManiaPlanet.exe`. Edit `.as`, ask the user to reload scripts
  (`F3 -> Developer -> Reload Scripts`) or restart the game.

## 4. Verification workflow

1. Edit only what the task needs; keep changes consistent with surrounding code.
2. Run the repo's own dependency-free QA gate (the old
   `%TEMP%\opencode\goaladvent_check.js` / `ui_balance.js` scripts are gone):
   ```
   node tests/qa_checks.js
   ```
   It runs 260+ checks: braces, UI API names/enums, reserved keywords,
   duplicate signatures, icons, worker syntax, save-schema compatibility and
   functional worker guards against an in-memory SQLite stub (including season
   isolation). It writes `tests/qa-result.json`; expect `RESULT: PASSED`.
   Add `--live` only when the deployed worker is reachable and intended to be
   probed.
4. After the user reloads the plugin, grep `C:\Users\tomekdot\Openplanet4\Openplanet.log`:
   ```
   Get-Content ...\Openplanet.log -Tail 400 | Select-String 'goaladvent|ERR :|Script compilation failed'
   ```
   Success = `Loaded plugin 'goaladvent-dev'` + `[goaladvent] Loaded: 25 days...`
   with no `ERR :`.
5. Do not declare a task done on static checks alone if a game reload is
   possible - say what still needs visual confirmation.

## 5. Git workflow

- One clean commit per change. Conventional Commits **with scope**:
  `feat(goaladvent): ...`, `fix(goaladvent): ...`, `style(goaladvent): ...`.
  Do NOT put version numbers in the subject; older commits contain them, but
  they are unreadable and must not be rewritten. Put the version in the commit
  body as `Version: 0.8.1-dev` when the change is tied to a release.
- Author identity: `tomekdot <73403480+tomekdot@users.noreply.github.com>`
  (the GitHub ID + noreply address, identical to the global git config and all
  other repos). Never use the plain `tomekdot@users.noreply.github.com` form.
- Iterate with `git commit --amend` + `git push --force-with-lease` on the
  personal feature branch; do not stack fixup commits.
- Another agent may rebase/rewrite this branch concurrently. If a push is
  rejected, `git fetch` + inspect `git log --graph --all` and `.git/rebase-merge`
  **before** force-pushing. Never clobber a rebase in progress.
- After code changes, rebuild `goaladvent-dev.op` (`info.toml` + `README.md` at
  root, code in `src/`) and refresh the latest `v*` release only when asked.

- Day colours are locked server-side on the first 15 CP submit.