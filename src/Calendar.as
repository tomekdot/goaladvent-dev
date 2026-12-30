// Calendar content, date rules, scoring and local storage.

// ---------------------------------------------------------------------------
// Content
// ---------------------------------------------------------------------------
// Rest-day labels are aligned with g_offDays = { 1, 8, 15, 22 }. An earlier
// version shifted them by two days, so day 3 wrongly showed "Rest Day I".
array<string> g_titles = {
    "Rest Day I", "First Snow", "The Old Garage", "Warm Cocoa", "Night Drive",
    "Frozen Circuit", "Hidden Checkpoint", "Rest Day II", "Snowman Crew", "Golden Turbo",
    "Winter Radio", "Lantern Trail", "Gift Wrap", "Starlight Lap", "Rest Day III",
    "Reindeer Shortcut", "Candlelight Run", "Frostbite Drift", "A Little Help", "Silver Bell",
    "Midnight Map", "Rest Day IV", "Snowball Fight", "The Long Way Home", "THE BIG FINALE"
};

array<string> g_hints = {
    "Pursuit night | no Goal Hunt today.",
    "Collect the goals near the spawn, then look up.",
    "Someone left the garage door open | drive through it.",
    "The warm line is never the direct line.",
    "The dark route holds two extra goals.",
    "Ice changes the racing line | brake early.",
    "One goal is not visible on the minimap.",
    "Pursuit night | no Goal Hunt today.",
    "Three snowmen point at the hidden goals.",
    "The boost pad is brighter than it looks.",
    "Turn the radio on and follow the beat.",
    "Follow the lanterns, not the road.",
    "Some goals are wrapped | bump them open.",
    "Count the stars above the finish line.",
    "Pursuit night | no Goal Hunt today.",
    "There is a shortcut only reindeer use.",
    "Slow down to see the last two goals.",
    "Drift on the cold side of the road.",
    "A friend is waiting on the roof.",
    "Listen for the bell before the last goal.",
    "The map changes after midnight.",
    "Pursuit night | no Goal Hunt today.",
    "Aim at the biggest snowball.",
    "The shortcut is the long way around.",
    "Bring all 24 fragments together and chase every goal."
};

array<string> g_fragments = {
    "M", "E", "R", "R", "Y", "X", "M", "A", "S", "O", "P", "E",
    "N", "P", "L", "A", "N", "E", "T", "2", "0", "2", "6", "!"
};

// Rest days without a Goal Hunt (Pursuit nights). This literal is the built-in
// fallback and the 2026 schedule; the live list is rebuilt by RefreshSchedule()
// as the December Tuesdays of the selected Event year. The worker keeps the
// same default in TUESDAY_OFF_DAYS and accepts an OFF_DAYS override.
array<int> g_offDays = { 1, 8, 15, 22 };
// Signature of the settings the schedule depends on; Update() rebuilds only
// when it changes, so editing a setting in the Openplanet panel applies live.
string g_scheduleSig = "";

// ---------------------------------------------------------------------------
// Dates
// ---------------------------------------------------------------------------
bool IsOffDay(int day) {
    for (uint i = 0; i < g_offDays.Length; i++) {
        if (g_offDays[i] == day) return true;
    }
    return false;
}

// 1-based position of a rest day inside the current schedule (Rest Day I, ...).
int RestDayOrdinal(int day) {
    int n = 0;
    for (uint i = 0; i < g_offDays.Length; i++) {
        if (g_offDays[i] <= day) n++;
    }
    return n;
}

string RestDayRoman(int n) {
    array<string> roman = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII" };
    if (n >= 1 && n <= int(roman.Length)) return roman[n - 1];
    return tostring(n);
}

// Single source for a day's display title. The authored g_titles list carries
// "Rest Day N" at the 2026 Tuesday slots; when the schedule moves to another
// year, those slots become normal hunt days and get a neutral title instead of
// a stale rest label.
string DayTitle(int day) {
    if (day < 1 || day > DAY_COUNT) return "";
    if (IsOffDay(day)) return "Rest Day " + RestDayRoman(RestDayOrdinal(day));
    string authored = g_titles[day - 1];
    if (authored.IndexOf("Rest Day") == 0) return "Goal Hunt Day " + tostring(day);
    return authored;
}

// Same schedule-aware fallback for the hint line.
string DayHint(int day) {
    if (day < 1 || day > DAY_COUNT) return "";
    if (IsOffDay(day)) return "Pursuit night | no Goal Hunt today.";
    string authored = g_hints[day - 1];
    if (authored == "Pursuit night | no Goal Hunt today.") {
        return "Goal Hunt map | reach " + tostring(GOAL_CP) + " CP to complete this day.";
    }
    return authored;
}

string OffDaysSummary() {
    string result = "";
    for (uint i = 0; i < g_offDays.Length; i++) {
        if (i > 0) result += ",";
        result += tostring(g_offDays[i]);
    }
    return result;
}

// Parsed Event year setting: 0 means automatic. A type-in string is used on
// purpose: the QA gate requires min/max on every int setting, and a year slider
// from 0 would fight the "0 = auto" sentinel.
int ConfiguredEventYear() {
    string raw = S_EventYear.Trim();
    if (raw.Length == 0) return 0;
    int y = Text::ParseInt(raw);
    if (y < 2020 || y > 2100) return 0;
    return y;
}

string ScheduleSignature() {
    return S_EventYear;
}

// Rebuild g_offDays for the active event year. Rest days are the Tuesdays that
// fall inside 1-25 December, so every future year gets the correct schedule
// without a code change (2026 -> 1,8,15,22; 2027 -> 7,14,21; 2028 -> 5,12,19).
// The classic list stays as a defensive fallback if the math ever yields none.
void RefreshSchedule() {
    array<int> days;
    // Weekday of 1 December: DaysFromCivil counts from 1970-01-01, which was
    // Thursday (weekday 4 with Sunday = 0). Tuesday is weekday 2.
    int64 dec1 = DaysFromCivil(EventYear(), 12, 1);
    int weekday = int((dec1 + 4) % 7);
    int firstTuesday = 1 + ((2 - weekday + 7) % 7);
    for (int d = firstTuesday; d <= DAY_COUNT; d += 7) days.InsertLast(d);
    if (days.Length == 0) {
        days.InsertLast(1);
        days.InsertLast(8);
        days.InsertLast(15);
        days.InsertLast(22);
    }
    g_offDays.Resize(days.Length);
    for (uint i = 0; i < days.Length; i++) g_offDays[i] = days[i];
    g_scheduleSig = ScheduleSignature();
}

// Apply a year edit made in the Openplanet settings panel without a reload.
void SyncScheduleSettings() {
    if (ScheduleSignature() != g_scheduleSig) RefreshSchedule();
}

// Header label for the active season.
string SeasonLabel() {
    return "DEC " + tostring(EventYear());
}

// Season id sent to the worker and used to pick the local save file. It is the
// same year as the calendar, so one Event year setting switches everything.
string SeasonId() {
    return tostring(EventYear());
}

// Starter badge code for the previewed season; the real badge comes from the
// worker, which uses the same GOALMAS-<year> rule.
string SeasonBadgeCode() {
    return "GOALMAS-" + SeasonId();
}

// The first season keeps the legacy one-file name so existing 2026 progress is
// untouched. Every later season gets its own save, backup and preserved file.
string SaveBaseName() {
    if (SeasonId() == "2026") return "GoalmasAdvent";
    return "GoalmasAdvent-" + SeasonId();
}

string SaveFilePath() {
    return IO::FromStorageFolder(SaveBaseName() + ".json");
}

string SaveBackupPath() {
    return IO::FromStorageFolder(SaveBaseName() + ".backup.json");
}

string SavePreservedPath() {
    return IO::FromStorageFolder(SaveBaseName() + ".preserved.json");
}

// Reload all season-bound state when the Event year setting changes. The board
// caches and live feed are cleared so rows from the old season cannot linger.
void SyncSeasonSwitch() {
    string season = SeasonId();
    if (g_loadedSeason.Length == 0 || season == g_loadedSeason) return;
    ResetSession();
    g_boardNames.Resize(0);
    g_boardAccountIds.Resize(0);
    g_boardPoints.Resize(0);
    g_boardBounties.Resize(0);
    g_liveFeed.Resize(0);
    g_activeDay = 0;
    g_selectedDay = 1;
    LoadProgress();
    if (S_SyncMode == 2) SyncNow();
}

// Every event-window decision uses the server UTC clock, matching the worker.
Time::Info Today() {
    return Time::ParseUTC();
}

// Pursuit bonus nights run 19:00-02:00 UTC: five hours before midnight plus
// the two hours before the 02:00 UTC bucket rollover. This is a schedule
// label only; a run still counts or not according to the server bucket.
bool PursuitBonusOpen() {
    Time::Info now = Today();
    return now.Hour >= PURSUIT_BONUS_START_HOUR_UTC ||
           now.Hour < PURSUIT_BONUS_END_HOUR_UTC;
}

// A fresh /state response is the authority for the event calendar. Offline or
// after a long outage, the local UTC clock is the only clock available.
bool ServerClockFresh() {
    if (g_serverClockStamp <= 0) return false;
    int age = int(Time::Stamp) - g_serverClockStamp;
    return age >= 0 && age <= SERVER_CLOCK_TTL_SEC;
}

bool IsPremiereDay(int day) {
    // The worker awards x2 from the server UTC clock. Use the same clock here
    // so the local badge/preview never disagrees with the leaderboard.
    if (ServerClockFresh()) return g_serverMonth == 12 && g_serverDate == day;
    Time::Info now = Today();
    return now.Month == 12 && now.Day == day;
}

// ---------------------------------------------------------------------------
// Moon phase (offline, no data file): synodic month counted from the new moon
// of 2000-01-06 18:14 UTC. Accurate to about a day, plenty for a tile caption.
// The event is not tied to one year, so its reference date is December of the
// current event year instead of a fixed 2026 timestamp.
// ---------------------------------------------------------------------------
const double SYNODIC_DAYS = 29.530588853;
const int64 NEW_MOON_REF = 947182440;     // 2000-01-06 18:14 UTC

// Event year: the explicit Event year setting wins (season prep / QA for a
// future December), otherwise the current season. January still belongs to the
// December that just ended, so it looks one year back.
int EventYear() {
    int forced = ConfiguredEventYear();
    if (forced > 0) return forced;
    Time::Info now = Time::ParseUTC(Time::Stamp);
    return now.Month < 2 ? now.Year - 1 : now.Year;
}

// Days since 1970-01-01 for a Gregorian date (Howard Hinnant's days_from_civil):
// this Openplanet build has no date-to-timestamp constructor.
int64 DaysFromCivil(int y, int m, int d) {
    y -= m <= 2 ? 1 : 0;
    int era = (y >= 0 ? y : y - 399) / 400;
    int yoe = y - era * 400;
    int doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1;
    int doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    return int64(era) * 146097 + int64(doe) - 719468;
}

// Unix timestamp of 1 December 00:00 UTC of the event year.
int64 EventDay1Utc() {
    return DaysFromCivil(EventYear(), 12, 1) * 86400;
}

// Moon age in days (0 = new moon) at noon UTC of the given event day.
double MoonAge(int day) {
    int64 stamp = EventDay1Utc() + int64(day - 1) * 86400 + 43200;
    double days = double(stamp - NEW_MOON_REF) / 86400.0;
    double age = days - Math::Floor(days / SYNODIC_DAYS) * SYNODIC_DAYS;
    return age;
}

string MoonPhaseName(int day) {
    double age = MoonAge(day);
    if (age < 1.85) return "New moon";
    if (age < 5.54) return "Waxing crescent";
    if (age < 9.23) return "First quarter";
    if (age < 12.92) return "Waxing gibbous";
    if (age < 16.61) return "Full moon";
    if (age < 20.30) return "Waning gibbous";
    if (age < 23.99) return "Last quarter";
    if (age < 27.68) return "Waning crescent";
    return "New moon";
}

int MoonIlluminationPct(int day) {
    double frac = (1.0 - Math::Cos(2.0 * Math::PI * MoonAge(day) / SYNODIC_DAYS)) * 0.5;
    return int(frac * 100.0 + 0.5);
}

// Double points only on the day a map premieres (server time decides online).
int DayMultiplier(int day) {
    return IsPremiereDay(day) ? 2 : 1;
}

// The event is strictly 1-25 December UTC. The old 5 January catch-up window
// was removed, so both the worker and the client use the same closed window.
bool FinaleOpen() {
    if (ServerClockFresh()) {
        return g_serverMonth == 12 && g_serverDate == DAY_COUNT;
    }
    Time::Info now = Today();
    return now.Month == 12 && now.Day == DAY_COUNT;
}

// Day unlock (and the premiere shown on a tile) follows the worker clock when
// it was heard recently. A changed PC clock can still unlock tiles offline,
// but /submit re-checks the day against server UTC before it counts anything.
bool ServerDayUnlocked(int day) {
    return g_serverMonth == 12 && g_serverDate >= day && g_serverDate <= DAY_COUNT;
}

// Offline mirror of the worker's event bucket: shift UTC back by the rollover
// hour, so a run at 01:00 UTC still belongs to the previous day.
int LocalBucketDay() {
    Time::Info bucket = Time::ParseUTC(Time::Stamp - int64(DAY_ROLLOVER_HOUR_UTC) * 3600);
    if (bucket.Month == 12 && bucket.Day >= 1 && bucket.Day <= DAY_COUNT) return bucket.Day;
    return 0;
}

// Event bucket used when a Goal Hunt map has no day number in its name. The
// server mirror wins; the local calculation is only an offline fallback.
int CurrentEventDayUtc() {
    if (ServerClockFresh()) return g_serverDay;
    return LocalBucketDay();
}

bool DayUnlocked(int day) {
    if (S_TestMode) return true;
    if (day < 1 || day > DAY_COUNT) return false;
    if (day == DAY_COUNT) return FinaleOpen();
    if (ServerClockFresh()) return ServerDayUnlocked(day);
    Time::Info now = Today();
    return now.Month == 12 && now.Day >= day && now.Day <= DAY_COUNT;
}

// Every day stays playable until 25 December, so a missed day only costs the
// premium multiplier, never the streak.
bool DayPlayableNow(int day) {
    if (S_TestMode) return true;
    if (IsOffDay(day)) return false;
    if (day == DAY_COUNT) return FinaleOpen();
    if (ServerClockFresh()) return ServerDayUnlocked(day);
    Time::Info now = Today();
    return now.Month == 12 && now.Day >= day && now.Day <= DAY_COUNT;
}

// ---------------------------------------------------------------------------
// Checkpoint tiers (visual only, never a scoring rule)
// ---------------------------------------------------------------------------
// The tracker, the HUD and the tiles all read the same numbers: a run can
// never show more CP than the server accepts, and never a negative count.
int ClampCp(int cp) {
    if (cp < 0) return 0;
    if (cp > MAX_CP) return MAX_CP;
    return cp;
}

// 0 = below the goal, 1 = day complete, 2 = silver, 3 = gold.
int CpTier(int cp) {
    if (cp >= GoldTierCp()) return 3;
    if (cp >= SilverTierCp()) return 2;
    if (cp >= GOAL_CP) return 1;
    return 0;
}

string CpTierLabel(int tier) {
    if (tier >= 3) return "gold";
    if (tier == 2) return "silver";
    if (tier == 1) return "completed";
    return "no run";
}

// ---------------------------------------------------------------------------
// Checkpoint milestones (visual only)
// ---------------------------------------------------------------------------
// Both helpers are derived from the same ordered list, so the displayed "last"
// and "next" values can only move forward as CP grows. Nothing here awards
// points or changes the run tiers above.
int LastMilestone(int cp) {
    int total = ClampCp(cp);
    int last = 0;
    for (uint i = 0; i < g_cpMilestones.Length; i++) {
        if (total >= g_cpMilestones[i]) last = g_cpMilestones[i];
    }
    return last;
}

// 0 means every milestone has been reached.
int NextMilestone(int cp) {
    int total = ClampCp(cp);
    for (uint i = 0; i < g_cpMilestones.Length; i++) {
        if (g_cpMilestones[i] > total) return g_cpMilestones[i];
    }
    return 0;
}

// 0..1 toward the next milestone; stays at 1 after the last one.
float MilestoneProgress(int cp) {
    int total = ClampCp(cp);
    int next = NextMilestone(total);
    if (next == 0) return 1.0f;
    int start = LastMilestone(total);
    if (next <= start) return 1.0f;
    return float(total - start) / float(next - start);
}

// Mineral name paired with a milestone value, used only for display.
string MilestoneMineralFor(int value) {
    for (uint i = 0; i < g_cpMilestones.Length; i++) {
        if (g_cpMilestones[i] == value && i < g_milestoneMinerals.Length) {
            return g_milestoneMinerals[i];
        }
    }
    return "Quartz";
}

// Colour paired with each milestone's mineral. The label is the single source
// used by the HUD, the day details and the tile tooltip, so a milestone reads
// the same way wherever it appears.
int MilestoneIndex(int value) {
    for (uint i = 0; i < g_cpMilestones.Length; i++) {
        if (g_cpMilestones[i] == value) return int(i);
    }
    return -1;
}

string MilestoneColourName(int value) {
    int i = MilestoneIndex(value);
    if (i < 0 || i >= int(g_milestoneColourNames.Length)) return "Unknown";
    return g_milestoneColourNames[i];
}

vec4 MilestoneColour(int value) {
    int i = MilestoneIndex(value);
    if (i < 0 || i >= int(g_milestoneColours.Length)) return TextMuted();
    return g_milestoneColours[i];
}

string MilestoneLabel(int value) {
    int i = MilestoneIndex(value);
    string mineral = i >= 0 && i < int(g_milestoneMinerals.Length)
        ? g_milestoneMinerals[i] : "Quartz";
    return "MILESTONE " + tostring(value) + " CP | " + mineral + " | " +
           MilestoneColourName(value);
}

string MilestoneText(int cp) {
    int total = ClampCp(cp);
    int next = NextMilestone(total);
    if (next == 0) {
        int last = LastMilestone(total);
        return "Milestone " + tostring(last) + " CP (" + MilestoneMineralFor(last) + ") | all reached";
    }
    return "Milestone " + tostring(next) + " CP (" + MilestoneMineralFor(next) +
           ") | " + tostring(next - total) + " to go";
}

string MilestoneSummary(int cp) {
    string list = "";
    for (uint i = 0; i < g_cpMilestones.Length; i++) {
        if (i > 0) list += "/";
        list += tostring(g_cpMilestones[i]);
    }
    return "Milestones " + list + " | " + MilestoneText(cp);
}

// Best known run for one day. While that day's Goal Hunt is active the live
// session wins, so the tile, the details pane and the HUD always agree.
int BestCp(int day) {
    if (day < 1 || day > DAY_COUNT) return 0;
    int best = ClampCp(g_bests[day - 1]);
    if (g_activeDay == day && g_sessionCp > best) best = ClampCp(g_sessionCp);
    return best;
}

// ---------------------------------------------------------------------------
// Scoring
// ---------------------------------------------------------------------------
int OpenedCount() {
    int n = 0;
    for (uint i = 0; i < g_opened.Length; i++) {
        if (g_opened[i]) n++;
    }
    return n;
}

// Best 15 of the 24 regular days - a missed day never kills the run.
int ScoreDays() {
    array<int> vals;
    for (int d = 1; d < DAY_COUNT; d++) {
        if (g_opened[d - 1]) vals.InsertLast(g_points[d - 1]);
    }
    vals.SortAsc();
    int total = 0;
    int start = int(vals.Length) > BEST_OF_DAYS ? int(vals.Length) - BEST_OF_DAYS : 0;
    for (int i = start; i < int(vals.Length); i++) total += vals[i];
    return total;
}

int TotalPoints() {
    int total = ScoreDays();
    total += g_points[24];   // finale always counts
    return total;
}

string FinalCode() {
    // The fragment table spells "MERRY XMAS OPENPLANET" followed by the season
    // digits and "!". The year is generated from EventYear() so the finale code
    // is correct for every season without editing the fragment table.
    string code = "";
    for (uint i = 0; i < 19 && i < g_fragments.Length; i++) code += g_fragments[i];
    code += tostring(EventYear());
    code += "!";
    return code;
}

// ---------------------------------------------------------------------------
// Badges
// ---------------------------------------------------------------------------
bool HasBadge(const string &in name) {
    for (uint i = 0; i < g_badges.Length; i++) {
        if (g_badges[i] == name) return true;
    }
    return false;
}

void AddBadge(const string &in name) {
    if (name.Length == 0) return;
    if (HasBadge(name)) return;
    g_badges.InsertLast(name);
}

string BadgeSummary() {
    if (g_badges.Length == 0) return "none";
    string result = "";
    for (uint i = 0; i < g_badges.Length; i++) {
        if (i > 0) result += ", ";
        result += g_badges[i];
    }
    return result;
}

// ---------------------------------------------------------------------------
// Storage
// ---------------------------------------------------------------------------
void ResetProgress() {
    g_previewActive = false;   // arrays are about to hold real values again
    g_opened.Resize(DAY_COUNT);
    g_bests.Resize(DAY_COUNT);
    g_points.Resize(DAY_COUNT);
    g_bountyCp.Resize(DAY_COUNT);
    g_bountyHolder.Resize(DAY_COUNT);
    g_bountyHolderId.Resize(DAY_COUNT);
    g_dayColourIndex.Resize(DAY_COUNT);
    g_bountyClaimed.Resize(DAY_COUNT);
    for (int i = 0; i < DAY_COUNT; i++) {
        g_opened[i] = false;
        g_bests[i] = 0;
        g_points[i] = 0;
        g_bountyCp[i] = DEFAULT_BOUNTY_CP;
        g_bountyHolder[i] = "MoonBot";
        g_bountyHolderId[i] = BOT_HOLDER_ID;
        g_bountyClaimed[i] = false;
        g_dayColourIndex[i] = 0;
    }
    g_badges.Resize(0);
    g_bountiesWon = 0;
}

// Dev-only preview of a complete season. It changes in-memory arrays so the
// tiles, details, board and HUD can be reviewed before release; SaveProgress()
// and the submit path are disabled while it is on, so the real save is safe.
void ApplyQaPreview() {
    if (S_QaPreview <= 0) return;
    g_previewActive = true;
    g_badges.Resize(0);
    g_bountiesWon = 0;
    for (int i = 0; i < DAY_COUNT; i++) {
        bool finale = (i == DAY_COUNT - 1);
        bool open = S_QaPreview == 3 ? finale : true;
        g_opened[i] = open;
        g_bountyClaimed[i] = false;
        g_bountyHolder[i] = "QA Bot";
        g_bountyHolderId[i] = "qa-bot";
        g_bountyCp[i] = S_QaPreview == 3 ? DEFAULT_BOUNTY_CP : GoldTierCp();
        if (!open) {
            g_bests[i] = 0;
            g_points[i] = 0;
            continue;
        }
        if (S_QaPreview == 2) {
            int mode = i % 3;
            g_bests[i] = mode == 0 ? GOAL_CP : (mode == 1 ? SilverTierCp() : GoldTierCp());
        } else {
            g_bests[i] = S_QaPreview == 3 ? GoldTierCp() : SilverTierCp();
        }
        g_points[i] = finale ? FINALE_POINTS : BASE_POINTS;
    }
    AddBadge(SeasonBadgeCode());
    AddBadge("GOALMAS-PLAYER");
    AddBadge("BOUNTY-HUNTER");
    AddBadge("ELF-VETERAN");
    AddBadge("GOALMAS-24");
    AddBadge("FINALIST");
    AddBadge("PURSUIT");
    AddBadge("MP-GALAXY");
}

void LoadArrayBool(Json::Value@ root, const string &in key, array<bool> &inout target) {
    if (root is null || !root.HasKey(key)) return;
    Json::Value@ arr = root[key];
    if (arr is null || arr.GetType() != Json::Type::Array) return;
    for (uint i = 0; i < target.Length && i < arr.Length; i++) {
        target[i] = bool(arr[i]);
    }
}

void LoadArrayInt(Json::Value@ root, const string &in key, array<int> &inout target) {
    if (root is null || !root.HasKey(key)) return;
    Json::Value@ arr = root[key];
    if (arr is null || arr.GetType() != Json::Type::Array) return;
    for (uint i = 0; i < target.Length && i < arr.Length; i++) {
        target[i] = int(arr[i]);
    }
}

void LoadProgress() {
    // Mark the season before any early return, otherwise SyncSeasonSwitch would
    // see a stale id and reload the file every frame.
    g_loadedSeason = SeasonId();
    ResetProgress();
    if (IO::FileExists(QA_CLEAN_MARKER)) {
        // One-shot reset: drop preview data and the stale save on disk.
        IO::Delete(QA_CLEAN_MARKER);
        S_QaPreview = 0;
        SaveProgress();
        return;
    }
    string savePath = SaveFilePath();
    if (!IO::FileExists(savePath)) return;

    Json::Value@ root = Json::FromFile(savePath);
    if (root is null || root.GetType() != Json::Type::Object) {
        // Keep the bytes: SaveProgress() copies the file aside before writing a
        // fresh one, so a corrupt or foreign file is never silently destroyed.
        g_saveUnreadable = true;
        DebugWarn("save", "could not parse " + savePath + " | preserving it");
        return;
    }
    if (root.HasKey("version")) {
        Json::Value@ versionValue = root["version"];
        if (versionValue !is null && versionValue.GetType() == Json::Type::Number &&
            int(versionValue) > SAVE_SCHEMA_VERSION) {
            // A newer build wrote this file. Loading the known keys is safe, but
            // saving would drop the fields this build does not understand.
            g_saveNewer = true;
            g_status = "Save file is from a newer plugin version | update the plugin.";
            DebugWarn("save", "schema " + tostring(int(versionValue)) + " > " +
                              tostring(SAVE_SCHEMA_VERSION) + " | read-only this session");
        }
    }

    if (root.HasKey("accountId")) g_cachedAccountId = string(root["accountId"]);
    if (root.HasKey("bounties")) g_bountiesWon = int(root["bounties"]);
    if (root.HasKey("resetEpoch")) {
        Json::Value@ epoch = root["resetEpoch"];
        if (epoch !is null && epoch.GetType() == Json::Type::Number) {
            g_resetEpoch = int(epoch);
        }
    }
    if (root.HasKey("dayCpBucket")) g_dayCpBucket = string(root["dayCpBucket"]);
    if (root.HasKey("dayCp")) {
        Json::Value@ savedDayCp = root["dayCp"];
        if (savedDayCp !is null && savedDayCp.GetType() == Json::Type::Number) {
            g_dayCp = ClampCp(int(savedDayCp));
        }
    }
    if (g_dayCpBucket.Length > 0) g_bucketDate = g_dayCpBucket;

    LoadArrayBool(root, "opened", g_opened);
    LoadArrayInt(root, "bests", g_bests);
    LoadArrayInt(root, "points", g_points);
    LoadArrayInt(root, "bountyCp", g_bountyCp);
    LoadArrayBool(root, "bountyClaimed", g_bountyClaimed);

    if (root.HasKey("bountyHolder")) {
        Json::Value@ arr = root["bountyHolder"];
        if (arr !is null && arr.GetType() == Json::Type::Array) {
            for (uint i = 0; i < g_bountyHolder.Length && i < arr.Length; i++) {
                g_bountyHolder[i] = string(arr[i]);
            }
        }
    }
    if (root.HasKey("bountyHolderId")) {
        Json::Value@ arr = root["bountyHolderId"];
        if (arr !is null && arr.GetType() == Json::Type::Array) {
            for (uint i = 0; i < g_bountyHolderId.Length && i < arr.Length; i++) {
                g_bountyHolderId[i] = string(arr[i]);
            }
        }
    }
    if (root.HasKey("dayColourIndex")) {
        Json::Value@ arr = root["dayColourIndex"];
        if (arr !is null && arr.GetType() == Json::Type::Array) {
            for (uint i = 0; i < g_dayColourIndex.Length && i < arr.Length; i++) {
                g_dayColourIndex[i] = int(arr[i]);
            }
        }
    }
    if (root.HasKey("badges")) {
        Json::Value@ arr = root["badges"];
        if (arr !is null && arr.GetType() == Json::Type::Array) {
            for (uint i = 0; i < arr.Length; i++) AddBadge(string(arr[i]));
        }
    }
    ApplyQaPreview();
}

// Turning QA preview off must drop the mock arrays. SaveProgress() is blocked
// while the preview is on, so the file on disk still holds the real data and a
// reload restores it without losing progress.
void SyncQaPreviewMode() {
    if (S_QaPreview == g_lastQaPreview) return;
    bool leaving = g_lastQaPreview > 0 && S_QaPreview <= 0;
    g_lastQaPreview = S_QaPreview;
    if (leaving) LoadProgress();
}

void SaveProgress() {
    // Refuse while the arrays hold preview data, even after a Settings change to
    // 0 - the mock season must never reach the disk, including on unload.
    if (g_previewActive || S_QaPreview > 0) return;
    if (IO::FileExists(QA_CLEAN_MARKER)) return;   // reset in progress
    // A file this build cannot read or that a newer build wrote: copy it aside
    // once, then continue. Losing the only copy of a season is worse than
    // writing a readable one next to it.
    if (g_saveUnreadable || g_saveNewer) {
        if (IO::FileExists(SaveFilePath())) IO::Copy(SaveFilePath(), SavePreservedPath());
        g_status = "Old save kept as " + SavePreservedPath();
        g_saveUnreadable = false;
        g_saveNewer = false;
    }
    Json::Value@ root = Json::Object();
    root["version"] = SAVE_SCHEMA_VERSION;
    root["accountId"] = AccountId();
    root["bounties"] = g_bountiesWon;
    root["resetEpoch"] = g_resetEpoch;
    root["dayCpBucket"] = g_bucketDate;
    root["dayCp"] = g_dayCp;

    Json::Value@ opened = Json::Array();
    Json::Value@ bests = Json::Array();
    Json::Value@ points = Json::Array();
    Json::Value@ bountyCp = Json::Array();
    Json::Value@ bountyHolder = Json::Array();
    Json::Value@ bountyHolderId = Json::Array();
    Json::Value@ bountyClaimed = Json::Array();
    Json::Value@ dayColourIndex = Json::Array();
    for (int i = 0; i < DAY_COUNT; i++) {
        opened.Add(g_opened[i]);
        bests.Add(g_bests[i]);
        points.Add(g_points[i]);
        bountyCp.Add(g_bountyCp[i]);
        bountyHolder.Add(g_bountyHolder[i]);
        bountyHolderId.Add(g_bountyHolderId[i]);
        bountyClaimed.Add(g_bountyClaimed[i]);
        dayColourIndex.Add(g_dayColourIndex[i]);
    }
    root["opened"] = opened;
    root["bests"] = bests;
    root["points"] = points;
    root["bountyCp"] = bountyCp;
    root["bountyHolder"] = bountyHolder;
    root["bountyHolderId"] = bountyHolderId;
    root["bountyClaimed"] = bountyClaimed;
    root["dayColourIndex"] = dayColourIndex;

    Json::Value@ badges = Json::Array();
    for (uint i = 0; i < g_badges.Length; i++) badges.Add(g_badges[i]);
    root["badges"] = badges;

    Json::ToFile(SaveFilePath(), root, true);
}

// Debug helper: keep a plain copy of the local save before experiments.
void BackupProgress() {
    if (!IO::FileExists(SaveFilePath())) {
        g_status = "No local save to back up.";
        return;
    }
    IO::Copy(SaveFilePath(), SaveBackupPath());
    g_status = "Save backed up to " + SaveBackupPath();
}

// Debug helper: clear local progress and restore the selected day to the
// current event date. The server bucket stays authoritative after next sync.
void ResetAllData() {
    ResetProgress();
    ResetSession();
    int today = CurrentEventDayUtc();
    g_selectedDay = today > 0 ? today : 1;
    SaveProgress();
    g_status = "Local progress reset | date restored to today.";
}
