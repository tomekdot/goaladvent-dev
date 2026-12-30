// goaladvent Calendar & Bounty - ManiaPlanet 4 / Openplanet 1.29
// 25 days of Goal Hunt checkpoint hunting, bounties, badges and a free
// leaderboard (offline, shared folder or a free HTTP worker + D1).
// Code, comments and UI strings are English by project convention.

// ---------------------------------------------------------------------------
// Appearance
// ---------------------------------------------------------------------------
enum UiTheme { Classic, Obsidian, Galaxy }

[Setting category="Appearance" name="UI Theme" description="Classic = stock Openplanet look; Obsidian = matte carbon; Galaxy = transparent glass."]
UiTheme S_Theme = UiTheme::Classic;

// Master gate for developer and admin controls. Leave it off for normal play:
// the settings panel then only shows options that matter during the event.
[Setting category="General" name="Show advanced settings" description="Show developer and admin options: test mode, QA preview, debug overlay, map overrides and network internals. Leave off for normal play."]
bool S_Advanced = false;

// Button palette, edited directly in Openplanet's settings panel (same style
// as the Event Calendar plugin). No extra window is needed.
// Colour settings use the `color` flag, like event-calendar-dev, so Openplanet
// shows a colour picker instead of four raw numbers.
[Setting category="Appearance" name="Button colour" description="Obsidian and Galaxy themes: button and calendar tile base colour. Classic uses the stock Openplanet colours." color]
vec4 S_ButtonColour = vec4(0.11, 0.11, 0.14, 1.0);
[Setting category="Appearance" name="Button hover colour" description="Obsidian and Galaxy themes: button and calendar tile hover colour." color]
vec4 S_ButtonHoverColour = vec4(0.17, 0.17, 0.21, 1.0);
[Setting category="Appearance" name="Button active colour" description="Obsidian and Galaxy themes: pressed and selected tile colour." color]
vec4 S_ButtonActiveColour = vec4(0.21, 0.21, 0.26, 1.0);
[Setting category="Appearance" name="Text colour" description="Dashboard text colour in every theme." color]
vec4 S_ButtonTextColour = vec4(0.92, 0.92, 0.95, 1.0);

// UI size presets, matching event-calendar-dev. Member names are what the
// player sees in the dropdown, so keep them plain words.
enum EUiScale {
    VerySmall, Small, Medium, Large, ExtraLarge, Huge, Custom
}

[Setting category="Appearance" name="UI Size" description="How big the dashboard should be. Pick a preset for your screen, or Custom to set an exact window size."]
EUiScale S_UIScale = EUiScale::Small;

[Setting category="Appearance" name="Custom Width" description="Dashboard width in pixels. Used only when UI Size = Custom." if="S_UIScale Custom"]
int S_CustomWidth = 920;

[Setting category="Appearance" name="Custom Height" description="Dashboard height in pixels. Used only when UI Size = Custom." if="S_UIScale Custom"]
int S_CustomHeight = 620;

[Setting category="Appearance" name="Position X" description="Horizontal position from the left screen edge (pixels). Used only when UI Size = Custom." if="S_UIScale Custom"]
int S_PosX = 24;

[Setting category="Appearance" name="Position Y" description="Vertical position from the top screen edge (pixels). Used only when UI Size = Custom." if="S_UIScale Custom"]
int S_PosY = 40;

[Setting category="Appearance" name="Lock Window To Settings" description="ON = window follows Custom size and position live. OFF = custom values apply once, then you can drag and resize freely." if="S_UIScale Custom"]
bool S_LockWindowToSettings = true;

// Large keeps the previous default (1.25), so existing users see no jump.
float UiScaleValue(EUiScale s) {
    if      (s == EUiScale::VerySmall)  return 0.85f;
    else if (s == EUiScale::Small)      return 1.00f;
    else if (s == EUiScale::Medium)     return 1.10f;
    else if (s == EUiScale::ExtraLarge) return 1.45f;
    else if (s == EUiScale::Huge)       return 1.70f;
    else if (s == EUiScale::Custom)     return 1.25f;
    return 1.25f; // Large
}

[Setting category="Appearance" name="Glass Opacity" description="Galaxy theme only: window tint strength. Lower values let more of the game show through." min=0.15 max=0.80 if="S_Theme Galaxy"]
float S_GlassOpacity = 0.45f;

[Setting category="Appearance" name="Button opacity" description="Galaxy theme only: frost strength of buttons, tabs and calendar tiles. Lower values are clearer glass." min=0.05 max=0.60 if="S_Theme Galaxy"]
float S_ButtonOpacity = 0.14f;

// Galaxy is chosen only from the UI Theme dropdown - no separate toggle.
bool GalaxyTheme() { return S_Theme == UiTheme::Galaxy; }
bool ClassicTheme() { return S_Theme == UiTheme::Classic; }
bool GlassTheme() { return GalaxyTheme(); }

// Both sliders are clamped again in code: an out-of-range value saved by an
// older or hand-edited Settings.ini must never break the palette.
float GlassAlpha() {
    float a = S_GlassOpacity;
    if (a < 0.15f) a = 0.15f;
    if (a > 0.80f) a = 0.80f;
    return a;
}

float ButtonAlpha() {
    float a = S_ButtonOpacity;
    if (a < 0.05f) a = 0.05f;
    if (a > 0.60f) a = 0.60f;
    return a;
}

// One display name for the debug window, the log line and the clipboard block.
string ThemeName() {
    if (GalaxyTheme()) return "Galaxy glass";
    if (ClassicTheme()) return "Classic stock";
    return "Obsidian matte";
}

[Setting category="Advanced" name="QA preview" description="Dev only: 0 off, 1 all days done, 2 CP tier mix, 3 finale only. Fills the dashboard with a mock 25-day season; preview data is never saved or submitted." min=0 max=3 if="S_Advanced"]
int S_QaPreview = 0;

[Setting category="Advanced" name="Debug overlay" description="Admin-only diagnostics: live plugin state and a button that writes one readable line to Openplanet.log." if="S_Advanced"]
bool S_Debug = false;

[Setting category="Appearance" name="Show snowflake colour token" description="Show the three-letter day colour token in the tile tooltip, never in the tile caption."]
bool S_ShowSnowflakeToken = true;

[Setting category="Appearance" name="Show day details" description="Show the day details strip next to the calendar. Off = full-width calendar only."]
bool S_ShowDayDetails = false;

[Setting category="Appearance" name="In-race HUD" description="Show the compact Goal Hunt panel only while inside a race session. Off by default; the dashboard carries the same numbers."]
bool S_ShowHud = false;

[Setting category="Appearance" name="Traditional tiles" description="Colour each calendar tile surface by its state: gold premiere/finale, emerald completed, crimson action, purple rest, gray locked. Off = uniform frosted glass."]
bool S_TraditionalTiles = false;

[Setting category="Sync" name="Auto sync" description="Refresh the leaderboard every 20 seconds in the background."]
bool S_AutoSync = true;

[Setting category="Advanced" name="Map UID to day" description="Dev fallback: UID=day pairs for maps with no day in the name, e.g. P_abc=3. The server normally learns these from played maps." if="S_Advanced"]
string S_MapUidDays = "";

[Setting category="Advanced" name="Force current map as day" description="Dev only: 0 = auto-detect; 1-25 treats the current map as that day for local testing." min=0 max=25 if="S_Advanced"]
int S_MapDayOverride = 0;



// Debug overlay only. info.toml is the real version source; keep this in sync.
const string PLUGIN_VERSION = "1.3.1";

// ---------------------------------------------------------------------------
// Tuning
// ---------------------------------------------------------------------------
const int DAY_COUNT = 25;
const int BEST_OF_DAYS = 15;       // best days 1..24 count toward the score
const int GOAL_CP = 10;            // checkpoints needed to complete a day
const int BASE_POINTS = 100;       // days 1..24
const int FINALE_POINTS = 300;     // day 25
const int BOUNTY_POINTS = 150;

// Pursuit bonus nights run 19:00-02:00 UTC, the seven hours before the 02:00
// UTC bucket rollover. The window is a schedule label, never a scoring rule.
const int PURSUIT_BONUS_START_HOUR_UTC = 19;
const int PURSUIT_BONUS_END_HOUR_UTC = 2;
const int DEFAULT_BOUNTY_CP = 15;  // starting MoonBot record
// Must match BOT_HOLDER_ID in backend/worker.js. Identity, not the display
// nickname, decides who owns a bounty record.
const string BOT_HOLDER_ID = "grinchbot";
const int MAX_CP = 500;            // must match MAX_CP in backend/worker.js
// Cosmetic milestone ladder is the SINGLE source for run tiers and milestones.
// Scoring never reads this list: points stay 100 / 300 / bounty 150.
// Keep the numbers here, not in UI strings.
const int MILESTONE_1_CP = 1;
const int MILESTONE_5_CP = 5;
const int MILESTONE_10_CP = GOAL_CP;
const int MILESTONE_15_CP = 15;
const int MILESTONE_30_CP = 30;
const int MILESTONE_50_CP = 50;
const int MILESTONE_75_CP = 75;
const int MILESTONE_100_CP = 100;
const int MILESTONE_150_CP = 150;
const int MILESTONE_200_CP = 200;
array<int> g_cpMilestones = {
    MILESTONE_1_CP, MILESTONE_5_CP, MILESTONE_10_CP, MILESTONE_15_CP,
    MILESTONE_30_CP, MILESTONE_50_CP, MILESTONE_75_CP, MILESTONE_100_CP,
    MILESTONE_150_CP, MILESTONE_200_CP
};

// Run tiers are cosmetic only: bronze starts at GOAL_CP, silver and gold are
// milestone positions 3 and 4, so editing the ladder above changes tiers,
// details, tooltip and HUD together.
int SilverTierCp() {
    return g_cpMilestones.Length > 3 ? g_cpMilestones[3] : MILESTONE_15_CP;
}

int GoldTierCp() {
    return g_cpMilestones.Length > 4 ? g_cpMilestones[4] : MILESTONE_30_CP;
}

// Twenty-five distinct day colours, used as tile markers instead of the
// gift glyph. The short token is the first three letters of the name.
array<string> g_dayColourNames = {
    "Crimson", "Vermilion", "Orange", "Amber", "Gold", "Yellow", "Lime", "Chartreuse", "Green", "Emerald", "Mint", "Teal", "Cyan", "Azure", "Blue", "Indigo", "Violet", "Purple", "Magenta", "Rose", "Coral", "Salmon", "Bronze", "Copper", "Silver"
};
array<vec4> g_dayColoursRgb = {
    vec4(0.829, 0.446, 0.411, 1.000),  // Crimson
    vec4(0.829, 0.546, 0.411, 1.000),  // Vermilion
    vec4(0.829, 0.646, 0.411, 1.000),  // Orange
    vec4(0.829, 0.747, 0.411, 1.000),  // Amber
    vec4(0.811, 0.829, 0.411, 1.000),  // Gold
    vec4(0.711, 0.829, 0.411, 1.000),  // Yellow
    vec4(0.610, 0.829, 0.411, 1.000),  // Lime
    vec4(0.510, 0.829, 0.411, 1.000),  // Chartreuse
    vec4(0.411, 0.829, 0.412, 1.000),  // Green
    vec4(0.411, 0.829, 0.513, 1.000),  // Emerald
    vec4(0.411, 0.829, 0.613, 1.000),  // Mint
    vec4(0.411, 0.829, 0.713, 1.000),  // Teal
    vec4(0.411, 0.829, 0.814, 1.000),  // Cyan
    vec4(0.411, 0.744, 0.829, 1.000),  // Azure
    vec4(0.411, 0.644, 0.829, 1.000),  // Blue
    vec4(0.411, 0.543, 0.829, 1.000),  // Indigo
    vec4(0.411, 0.443, 0.829, 1.000),  // Violet
    vec4(0.479, 0.411, 0.829, 1.000),  // Purple
    vec4(0.580, 0.411, 0.829, 1.000),  // Magenta
    vec4(0.680, 0.411, 0.829, 1.000),  // Rose
    vec4(0.780, 0.411, 0.829, 1.000),  // Coral
    vec4(0.829, 0.411, 0.777, 1.000),  // Salmon
    vec4(0.829, 0.411, 0.677, 1.000),  // Bronze
    vec4(0.829, 0.411, 0.577, 1.000),  // Copper
    vec4(0.829, 0.411, 0.476, 1.000),  // Silver
};

// Milestone minerals, aligned with g_cpMilestones below.
array<string> g_milestoneMinerals = {
    "Quartz", "Garnet", "Topaz", "Ruby", "Sapphire", "Emerald", "Diamond",
    "Onyx", "Amethyst", "Meteorite"
};
// One fixed colour per milestone, parallel to g_milestoneMinerals and
// g_cpMilestones. Names are display-only; the values mirror palette shades so
// a milestone reads like a day colour without touching scoring or tile borders.
array<string> g_milestoneColourNames = {
    "Silver", "Crimson", "Gold", "Rose", "Azure", "Emerald", "Ice",
    "Graphite", "Violet", "Copper"
};
array<vec4> g_milestoneColours = {
    vec4(0.900, 0.900, 0.920, 1.000),  // Silver  | Quartz
    vec4(0.780, 0.320, 0.340, 1.000),  // Crimson | Garnet
    vec4(0.930, 0.820, 0.550, 1.000),  // Gold    | Topaz
    vec4(0.680, 0.411, 0.829, 1.000),  // Rose    | Ruby
    vec4(0.411, 0.644, 0.829, 1.000),  // Azure   | Sapphire
    vec4(0.360, 0.780, 0.520, 1.000),  // Emerald | Emerald
    vec4(0.920, 0.960, 1.000, 1.000),  // Ice     | Diamond
    vec4(0.420, 0.440, 0.500, 1.000),  // Graphite | Onyx
    vec4(0.620, 0.440, 0.880, 1.000),  // Violet  | Amethyst
    vec4(0.850, 0.600, 0.360, 1.000)   // Copper  | Meteorite
};
// Server-locked colour index per day (0 = not claimed yet). The worker sets it
// on the first 15 CP submit for that day; clients only mirror it.
array<int> g_dayColourIndex;
// Must match DAY_ROLLOVER_HOUR_UTC in backend/worker.js. A run before 02:00 UTC
// still belongs to the previous event day; 02:00 UTC starts a fresh bucket.
const int DAY_ROLLOVER_HOUR_UTC = 2;
const float SUBMIT_DEBOUNCE_SEC = 6.0f;
const int SYNC_INTERVAL_SEC = 20;
const int SERVER_CLOCK_TTL_SEC = 180;      // server day mirror stays valid 3x the sync interval
const int MAX_FEED_EVENTS = 15;    // must match MAX_EVENTS in backend/worker.js
const int ELF_VETERAN_DAYS = 10;   // badge threshold, both client and server

// ---------------------------------------------------------------------------
// Settings
// ---------------------------------------------------------------------------
[Setting category="General" name="Show dashboard on start" description="Open the GoalAdvent window when the game starts. Turn off to hide it until selected from the menu."]
bool S_ShowOnStart = true;

[Setting category="General" name="Dim background" description="Darken the game behind the dashboard window. A real blur of the scene is not available to plugins."]
bool S_DimBackground = true;

[Setting category="General" name="Background image" description="Optional image drawn full-screen behind the dashboard (PNG/JPG/WebP if the loader supports it). A pre-blurred picture fakes the blur a plugin cannot do itself. Leave empty for none."]
string S_BackgroundImage = "";

[Setting category="General" name="Snow overlay" description="Draw soft animated snow inside the dashboard window."]
bool S_SnowOverlay = false;

[Setting category="General" name="Snow amount" description="Number of snowflakes in the overlay." min=10 max=120 if="S_SnowOverlay"]
int S_SnowCount = 45;

[Setting category="General" name="Snow opacity" description="Overall strength of the snow overlay." min=0.05 max=0.8 if="S_SnowOverlay"]
float S_SnowOpacity = 0.35f;

enum EBackgroundPreset {
    None   = 0,   // no bundled background
    Clouds = 1,   // assets/backgrounds/background-1.png
    Snow   = 2,   // assets/backgrounds/background-2.png
    Glow   = 3    // assets/backgrounds/background-3.png
}

[Setting category="General" name="Background preset" description="Bundled transparent background drawn behind the dashboard. The custom image path above overrides it."]
EBackgroundPreset S_BackgroundPreset = EBackgroundPreset::None;

[Setting category="General" name="Dim strength" description="How dark the background gets behind the window: 0 = clear, 0.8 = almost black." min=0.0 max=0.8 if="S_DimBackground"]
float S_DimStrength = 0.35f;

[Setting category="Advanced" name="Test mode" description="Dev only: unlock all days and submit test checkpoints. Leave off during the real event." if="S_Advanced"]
bool S_TestMode = false;

[Setting category="General" name="Show notifications" description="Enable in-game banners for completed days and bounties."]
bool S_Notifications = true;

[Setting category="General" name="Show in-game tips" description="Show the short how-to-play hint inside the calendar tab."]
bool S_ShowTips = true;

[Setting category="General" name="Display name" description="Used only when the game login cannot be read."]
string S_Nickname = "Player";

[Setting category="Advanced" name="Sync mode" description="0 = automatic (uses the built-in worker when available), 1 = shared folder, 2 = forced HTTP worker. Normal play needs no change." min=0 max=2 if="S_Advanced"]
int S_SyncMode = 0;

[Setting category="Advanced" name="Worker URL" description="Advanced: override the built-in sync server URL. Leave empty to use the configured default worker." if="S_Advanced"]
string S_ApiBaseUrl = "";

[Setting category="Advanced" name="Shared folder" description="Only used in shared-folder sync mode: SMB / OneDrive / Dropbox folder shared by all players." if="S_Advanced"]
string S_SharedFolder = "";

[Setting category="Event" name="Event server keyword" description="Part of the event server name or login. Empty = accept any server (testing)."]
string S_EventServerKeyword = "pursuit";

[Setting category="Event" name="Allowed titlepacks" description="Comma-separated TitleIds where detection may run, e.g. Pursuit, PursuitStadium. Spaces after commas are ignored. Empty = allow any titlepack."]
string S_AllowedTitlepacks = "Pursuit, PursuitStadium";

// One season control. The event window itself is always 1-25 December; this
// picks WHICH December (weekday rest days, moon phases, the finale code and the
// server data partition). Auto follows the real UTC date, so a player updating
// after the event still lands on the just-finished season (2026 in Dec 2026);
// turn Auto off and drag the slider to preview a future season.
const int MIN_EVENT_YEAR = 2026;
const int MAX_EVENT_YEAR = 2035;
[Setting category="Event" name="Automatic season year" description="Follow the real UTC date for the December season (January looks one year back). Turn off to pick a fixed year with the Event year slider."]
bool S_EventYearAuto = true;

[Setting category="Event" name="Event year" description="December season year for the calendar, leaderboard and feed (2026-2035). Used only when Automatic season year is off." min=2026 max=2035 if="!S_EventYearAuto"]
int S_EventYear = 2027;

// ---------------------------------------------------------------------------
// Storage
// ---------------------------------------------------------------------------
// Save paths are season-aware functions in Calendar.as (SaveFilePath and
// friends): the 2026 season keeps the legacy GoalmasAdvent.json, later seasons
// use GoalmasAdvent-<year>.json so a new season never reads the old board save.
// Save schema is append-only. Every key written since 1.0.0 must keep being
// written and read: players upgrade in place, nobody tolerates a wiped season.
const int SAVE_SCHEMA_VERSION = 2;
// Written by tests/qa_checks.js; the debug panel shows PASS/FAIL from it.
const string QA_RESULT_FILE = "C:/Users/tomekdot/Openplanet4/Plugins/goaladvent-dev/tests/qa-result.json";
// Written by QA to force a clean local slate on the next reload.
const string QA_CLEAN_MARKER = "C:/Users/tomekdot/Openplanet4/Plugins/goaladvent-dev/.qa-clean-slate";
const string SYNC_SUBFOLDER = "GoalAdvent";

// Deployed worker URL. Paste it here once and every player syncs with no setup:
// the plugin switches to HTTP mode automatically when this is not empty.
const string DEFAULT_API_URL = "https://goalmas.tomekdot.workers.dev";

// ---------------------------------------------------------------------------
// Windows
// ---------------------------------------------------------------------------
bool g_showCalendar = false;
bool g_showDay = false;
bool g_showFinale = false;
bool g_showBoard = false;
bool g_showFeed = false;
int g_selectedDay = 1;
string g_status = "";

// ---------------------------------------------------------------------------
// Progress
// ---------------------------------------------------------------------------
array<bool> g_opened;
array<int> g_bests;        // best checkpoint count of the local player
array<int> g_points;       // points collected per day
array<int> g_bountyCp;     // current bounty record per day
array<bool> g_bountyClaimed;  // bounty bonus already granted per day
array<string> g_bountyHolder;
array<string> g_bountyHolderId;  // canonical account id of each holder ("" if unknown)
array<string> g_badges;
int g_bountiesWon = 0;
// Last known account id, persisted so a profile that has not loaded yet does
// not fall back to a nickname-based id and create a second leaderboard row.
string g_cachedAccountId = "";

// Map detection history: every map played this session -> detected day, so the
// debug window can verify text detection catches each Goal Hunt map on the server.
array<string> g_mapHistory;

// ---------------------------------------------------------------------------
// Leaderboard cache (shared folder or worker)
// ---------------------------------------------------------------------------
array<string> g_boardNames;
array<string> g_boardAccountIds;   // stable MP4 login, independent of the nickname
array<int> g_boardPoints;
array<int> g_boardBounties;

// ---------------------------------------------------------------------------
// Live feed / banner
// ---------------------------------------------------------------------------
array<string> g_liveFeed;
string g_bannerText = "";
float g_bannerTimer = 0.0f;
string g_lastTopEvent = "";
// Last seen QA preview mode. Leaving the preview reloads the real save instead
// of keeping the mock arrays that S_QaPreview filled in memory.
int g_lastQaPreview = -1;
// Season (Event year) whose save file and server board are currently loaded.
// SyncSeasonSwitch() reloads everything when the year setting changes.
string g_loadedSeason = "";
// True while the arrays hold mock data. SaveProgress() refuses to write until
// ResetProgress() reloads the real save, so an unload cannot persist a preview.
bool g_previewActive = false;
// Save compatibility guards. A save written by 1.0.0 must always load; a save
// this build cannot read is preserved on disk instead of being overwritten.
bool g_saveUnreadable = false;
bool g_saveNewer = false;

// ---------------------------------------------------------------------------
// Sync state
// ---------------------------------------------------------------------------
bool g_syncing = false;
int g_lastSyncStamp = 0;
bool g_lastSyncOk = false;
int g_lastSyncHttp = 0;
int g_boardCount = 0;
string g_selfTestResult = "not run";
// UID->day pairs learned from the server (shared by all players).
array<string> g_serverMapUids;
array<int> g_serverMapDays;
// Server clock mirror. The worker decides which day is open and which day is a
// premiere; these four values only let the UI show the same answer. They go
// stale on purpose so a long offline session falls back to the local clock.
int g_serverMonth = 0;
int g_serverDate = 0;
int g_serverDay = 0;       // event-day bucket, rolled at 02:00 UTC
string g_bucketDate = "";  // YYYY-MM-DD of the current bucket
int g_serverClockStamp = 0;
int g_resetEpoch = 0;      // server reset counter; 0 until the first /state

// ---------------------------------------------------------------------------
// Goal Hunt state
// ---------------------------------------------------------------------------
int g_activeDay = 0;
string g_lastMapUid = "";
int g_sessionCp = 0;       // checkpoints collected in the whole event-day bucket
int g_dayCp = 0;           // mirror of the server bucket counter
string g_dayCpBucket = ""; // bucket date this local counter belongs to
int g_creditedRunCp = 0;   // part of g_runCp already added to g_sessionCp
bool g_runSeedPending = false;  // seed the next tick from the live buffer
int g_liveCp = 0;          // checkpoints credited in the current round
int g_liveTrigger = 0;     // raw CurTriggerIndex, debug only (never a count)
int g_lastSentCp = 0;
int g_pendingDay = 0;
int g_pendingCp = 0;
bool g_submitPending = false;
bool g_submitQueued = false;
int g_submitRetries = 0;
float g_submitTimer = 0.0f;

// Warmup is informational only: checkpoints passed in warmup count as well.
// Skipping them made early CP disappear for the rest of the run.
const int64 WARMUP_GRACE_SEC = 15;
// CTrackManiaScriptPlayer::ERaceState values (BeforeStart, Running, Finished,
// Eliminated) as ints, so the tracker does not depend on enum scope syntax.
const int RACE_BEFORE_START = 0;
const int RACE_RUNNING = 1;
const int RACE_FINISHED = 2;
int64 g_raceStartStamp = 0;   // Time::Stamp when the local race last started
int g_lastRaceState = -1;     // previous ERaceState snapshot
int g_lastCpTime = 0;         // CurCheckpointRaceTime this tick (informational)
int g_curRaceState = 0;       // refreshed by CurrentCpCount()
int g_curRaceNbCp = 0;        // map checkpoints per lap (Score.LapsNbCheckpoint)
array<bool> g_mapCpPassed;   // which checkpoint numbers are passed this lap
int g_mapCpPassedLap = -1;   // lap the passed map belongs to
int g_raceStartTime = 0;      // ScriptAPI.RaceStartTime this tick (run identity)
int g_bufferCp = 0;           // raw CurRace.Checkpoints.Length this tick
int g_bufferLastTime = -1;    // newest CurRace.Checkpoints[] value this tick

// Per-round checkpoint accounting. A respawn can rewind the checkpoint buffer
// and the trigger index without ending the run, so neither a buffer drop nor a
// trigger/time drop is a round boundary. The round identity is RaceStartTime
// (plus an explicit Running transition); inside a round the counter is a
// high-water mark that only ever grows.
int g_runStartTime = -1;      // RaceStartTime of the round being counted
int g_runCp = 0;              // checkpoints credited in this round
int g_runBufferHigh = 0;      // highest Checkpoints.Length seen this round
int g_runLastTime = -1;       // newest checkpoint time credited this round
int g_curLapIndex = 0;        // player.CurLapIndex this tick
int g_runLastLap = 0;         // lap index credited in this round
int g_runLastTrigger = 0;     // trigger index credited in this round

// Digits used by the "#N Goal Hunt" name parser.
array<string> g_digits = { "0", "1", "2", "3", "4", "5", "6", "7", "8", "9" };
