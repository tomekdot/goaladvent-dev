// Goal Hunt detection and checkpoint tracking for ManiaPlanet 4.

// ---------------------------------------------------------------------------
// Local player identity
// ---------------------------------------------------------------------------
string LocalLogin() {
    auto app = cast<CGameManiaPlanet>(GetApp());
    if (app !is null && app.CurrentProfile !is null && app.CurrentProfile.AccountSettings !is null) {
        string login = app.CurrentProfile.AccountSettings.OnlineLogin;
        if (login.Length > 0) return login;
    }

    string fallback = GetLocalLogin();
    if (fallback.Length > 0) return fallback;

    if (app !is null) {
        auto net = cast<CTrackManiaNetwork>(app.Network);
        if (net !is null && net.PlayerInfo !is null) return net.PlayerInfo.Login;
    }
    return "";
}

string LocalName() {
    auto app = cast<CGameManiaPlanet>(GetApp());
    if (app !is null) {
        if (app.CurrentProfile !is null && app.CurrentProfile.AccountSettings !is null) {
            string nick = string(app.CurrentProfile.AccountSettings.NickName);
            if (nick.Length > 0) return nick;
        }
        string login = LocalLogin();
        auto playground = app.CurrentPlayground;
        if (login.Length > 0 && playground !is null) {
            for (uint i = 0; i < playground.Players.Length; i++) {
                auto player = cast<CTrackManiaPlayer>(playground.Players[i]);
                if (player is null || player.User is null) continue;
                if (player.User.Login == login) return string(player.User.Name);
            }
        }
    }
    if (S_Nickname.Trim().Length > 0) return S_Nickname.Trim();
    return "Player";
}

// Stable key for scoreboards shared between players. The live login wins when
// available; while the profile is still loading we reuse the last saved id so
// the same player never gets a second, nickname-based leaderboard row.
string AccountId() {
    string login = LocalLogin();
    if (login.Length > 0) {
        g_cachedAccountId = login;
        return login;
    }
    if (g_cachedAccountId.Length > 0) return g_cachedAccountId;
    g_cachedAccountId = "local-" + LocalName().ToLower().Replace(" ", "-");
    return g_cachedAccountId;
}

// ---------------------------------------------------------------------------
// Server helpers
// ---------------------------------------------------------------------------
string CurrentServerName() {
    auto app = cast<CGameManiaPlanet>(GetApp());
    if (app is null || app.CurrentPlayground is null) return "";
    auto pgInterface = app.CurrentPlayground.Interface;
    if (pgInterface is null || pgInterface.ServerInfo is null) return "";
    return string(pgInterface.ServerInfo.ServerName);
}

string CurrentServerLogin() {
    auto app = cast<CGameManiaPlanet>(GetApp());
    if (app is null || app.CurrentPlayground is null) return "";
    auto pgInterface = app.CurrentPlayground.Interface;
    if (pgInterface is null || pgInterface.ServerInfo is null) return "";
    return pgInterface.ServerInfo.ServerLogin;
}

// A server hosted on this PC can be restarted without limit, so every run
// there is self-reported. The display name often carries no hint (a local
// server is named after its host), so also read the reported host address and
// whether this client is itself the server.
string CurrentServerHost() {
    auto app = cast<CGameManiaPlanet>(GetApp());
    if (app is null || app.CurrentPlayground is null) return "";
    auto pgInterface = app.CurrentPlayground.Interface;
    if (pgInterface is null || pgInterface.ServerInfo is null) return "";
    return pgInterface.ServerInfo.ServerHostName;
}

bool CurrentServerOnline() {
    auto app = cast<CGameManiaPlanet>(GetApp());
    if (app is null || app.CurrentPlayground is null) return false;
    auto pgInterface = app.CurrentPlayground.Interface;
    if (pgInterface is null || pgInterface.ServerInfo is null) return false;
    return pgInterface.ServerInfo.IsOnline;
}

bool ClientIsServer() {
    auto app = cast<CGameManiaPlanet>(GetApp());
    if (app is null || app.Network is null) return false;
    return app.Network.IsServer;
}

bool IsLocalHostText(const string &in raw) {
    string s = raw.ToLower();
    if (s.Contains("localhost")) return true;
    if (s.Contains("127.0.0.1")) return true;
    if (s.Contains("0.0.0.0")) return true;
    if (s.Contains("::1")) return true;
    return false;
}

bool IsLocalServer() {
    if (IsLocalHostText(CurrentServerName())) return true;
    if (IsLocalHostText(CurrentServerLogin())) return true;
    if (IsLocalHostText(CurrentServerHost())) return true;
    if (ClientIsServer()) return true;
    return false;
}

// The in-race HUD is a driving overlay, not a menu panel. It must disappear in
// the main menus, server/vote screens and the editor, where no playground or
// local race script exists. RaceState covers countdown, driving and the finish
// screen; the Esc pause menu keeps the playground and is intentionally allowed.
bool InActiveRace() {
    auto app = cast<CGameManiaPlanet>(GetApp());
    if (app is null || app.CurrentPlayground is null) return false;
    auto playground = app.CurrentPlayground;
    string login = LocalLogin();
    for (uint i = 0; i < playground.Players.Length; i++) {
        auto player = cast<CTrackManiaPlayer>(playground.Players[i]);
        if (player is null || player.User is null) continue;
        if (login.Length > 0 && player.User.Login != login) continue;
        if (player.ScriptAPI is null) return false;
        int raceState = int(player.ScriptAPI.RaceState);
        return raceState == RACE_BEFORE_START ||
               raceState == RACE_RUNNING ||
               raceState == RACE_FINISHED;
    }
    return false;
}

// Keywords used for the community badges (Pursuit / MP-Galaxy servers).
void CheckCommunityBadges() {
    string srv = (CurrentServerName() + " " + CurrentServerLogin()).ToLower();
    if (srv.Contains("pursuit")) AddBadge("PURSUIT");
    if (srv.Contains("galaxy")) AddBadge("MP-GALAXY");
}

// ---------------------------------------------------------------------------
// Map detection
// ---------------------------------------------------------------------------
string GetCurrentMapUid() {
    auto app = cast<CGameManiaPlanet>(GetApp());
    if (app is null || app.RootMap is null || app.RootMap.MapInfo is null) return "";
    return app.RootMap.MapInfo.MapUid;
}

string CurrentMapName() {
    auto app = cast<CGameManiaPlanet>(GetApp());
    if (app is null || app.RootMap is null || app.RootMap.MapInfo is null) return "";
    return string(app.RootMap.MapInfo.Name);
}

string CurrentMapType() {
    auto app = cast<CGameManiaPlanet>(GetApp());
    if (app is null || app.RootMap is null) return "";
    return string(app.RootMap.MapType);
}

// Current titlepack id (e.g. "Pursuit", "PursuitStadium", "TMNext").
string CurrentTitleId() {
    auto app = cast<CGameManiaPlanet>(GetApp());
    if (app is null) return "";
    CGameManiaTitle@ title = app.LoadedManiaTitle;
    if (title is null) return "";
    return title.TitleId;
}

// TitleId carries an author suffix in MP4, e.g. "Pursuit@domino54" or
// "TMCanyon@nadeo". Compare the base id so the setting can stay short.
string TitleIdBase(const string &in raw) {
    string id = raw.ToLower();
    int at = id.IndexOf("@");
    if (at > 0) return id.SubStr(0, at);
    return id;
}

// Detection only runs on the configured titlepacks. This prevents a map named
// "Goal Hunt" on an unrelated titlepack from triggering a false day.
bool OnAllowedTitlepack() {
    string raw = S_AllowedTitlepacks.Trim();
    if (raw.Length == 0) return true;
    string current = TitleIdBase(CurrentTitleId());
    if (current.Length == 0) return false;
    array<string>@ parts = raw.Split(",");
    for (uint i = 0; i < parts.Length; i++) {
        // "Pursuit" must also accept "PursuitStadium@author".
        string allowed = TitleIdBase(parts[i].Trim());
        if (allowed.Length >= 4 && current.StartsWith(allowed)) return true;
    }
    return false;
}

bool OnEventServer() {
    if (!OnAllowedTitlepack()) return false;
    string keyword = S_EventServerKeyword.Trim().ToLower();
    if (keyword.Length == 0) return true;
    if (CurrentServerName().ToLower().Contains(keyword)) return true;
    if (CurrentServerLogin().ToLower().Contains(keyword)) return true;
    return false;
}

bool IsGoalHuntMapName(const string &in rawName) {
    string name = Text::StripFormatCodes(rawName).ToLower();
    if (name.Contains("goal hunt") || name.Contains("goalhunt") ||
        name.Contains("goal-hunt")) return true;
    // Accept the documented short form "GH 7" only as a whole token, so
    // words like "high" do not match.
    int p = name.IndexOf("gh ");
    return p == 0 || (p > 0 && name.SubStr(p - 1, 1) == " ");
}

int DayDigitsAt(const string &in name, int start) {
    int day = 0;
    int digits = 0;
    for (int i = start; i < int(name.Length); i++) {
        string ch = name.SubStr(i, 1);
        int value = -1;
        for (uint d = 0; d < g_digits.Length; d++) {
            if (g_digits[d] == ch) {
                value = int(d);
                break;
            }
        }
        if (value < 0) break;
        day = day * 10 + value;
        digits++;
    }
    // Read the whole number (no 2-digit truncation) and validate 1-25, so
    // "Goal Hunt 2026" cannot be mistaken for day 20.
    if (digits == 0 || day < 1 || day > DAY_COUNT) return 0;
    return day;
}

// Accepts #7, "Day 7", "GH 7", "Goal Hunt 7" and goalhuntarena maps.
int ParseDayFromMapName(const string &in rawName) {
    string name = Text::StripFormatCodes(rawName).ToLower();
    if (!IsGoalHuntMapName(name)) return 0;

    int hash = name.IndexOf("#");
    if (hash >= 0) {
        int d = DayDigitsAt(name, hash + 1);
        if (d > 0) return d;
    }

    // Explicit Goal Hunt patterns first; generic "day " / "gh " last.
    string[] prefixes = { "goal hunt - ", "goal hunt ", "goalhunt ", "goal-hunt ",
                          "gh ", "day ", "arena " };
    for (uint i = 0; i < prefixes.Length; i++) {
        int pos = name.IndexOf(prefixes[i]);
        if (pos < 0) continue;
        int d = DayDigitsAt(name, pos + int(prefixes[i].Length));
        if (d > 0) return d;
    }
    return 0;   // recognised Goal Hunt map, but no number in the name
}

int DayFromUidMapping(const string &in uid) {
    if (uid.Length == 0) return 0;

    // Mappings learned by the worker from real submits, shared with all players.
    for (uint i = 0; i < g_serverMapUids.Length; i++) {
        if (g_serverMapUids[i] == uid) return g_serverMapDays[i];
    }

    if (S_MapUidDays.Length == 0) return 0;
    string[]@ parts = S_MapUidDays.Split(",");
    for (uint i = 0; i < parts.Length; i++) {
        string part = parts[i].Trim();
        int eq = part.IndexOf("=");
        if (eq <= 0) continue;
        if (part.SubStr(0, eq).Trim() != uid) continue;
        int day = Text::ParseInt(part.SubStr(eq + 1).Trim());
        if (day >= 1 && day <= DAY_COUNT) return day;
    }
    return 0;
}

bool IsGoalHuntMapType(const string &in rawType) {
    string t = rawType.ToLower();
    return t.Contains("goalhunt") || t.Contains("goal hunt") || t.Contains("goal-hunt");
}

// Detects the event day: explicit override, then UID mapping, then the name
// parser, then the map-type metadata (GoalHuntArena), then the UTC event day.
// Name and MapType are both checked because many event maps are named simply
// "Goal Hunt - Complex" while their MapType carries "GoalHuntArena".
int DetectGoalHuntDay() {
    auto app = cast<CGameManiaPlanet>(GetApp());
    if (app is null || app.RootMap is null || app.RootMap.MapInfo is null) return 0;
    string name = string(app.RootMap.MapInfo.Name);
    string mapType = string(app.RootMap.MapType);
    // The titlepack restriction is absolute: detection may only run on
    // Pursuit / PursuitStadium, even for a GoalHuntArena map from another
    // titlepack (e.g. TMALL). The arena MapType stays authoritative for the
    // day, but it no longer bypasses the titlepack gate.
    if (!OnAllowedTitlepack()) return 0;
    bool arenaMap = IsGoalHuntMapType(mapType);
    if (!arenaMap && !OnEventServer()) return 0;
    if (!arenaMap && !IsGoalHuntMapName(name)) return 0;

    if (S_MapDayOverride >= 1 && S_MapDayOverride <= DAY_COUNT) return S_MapDayOverride;
    // An explicit number in the map name (#24, Day 7, GH 7) beats any learned
    // UID mapping. A stale server mapDays entry used to turn #24 into day 1.
    int fromName = ParseDayFromMapName(name);
    if (fromName > 0) return fromName;

    int mapped = DayFromUidMapping(GetCurrentMapUid());
    if (mapped > 0) return mapped;

    // A new Goal Hunt / GoalHuntArena map with no day number: during the event
    // the day is today's UTC date - the same clock the worker uses.
    int utcDay = CurrentEventDayUtc();
    if (utcDay > 0) return utcDay;
    // Before/after the event there is no UTC day. Keep QA usable by mapping a
    // real Goal Hunt map to the selected day instead of reporting 0.
    if (g_selectedDay >= 1 && g_selectedDay <= DAY_COUNT) return g_selectedDay;
    return 1;
}

// Scoring day: the server bucket is the default. A map name or UID mapping may
// only select an earlier (missed) day; a future day is never unlocked. This
// keeps every run on a real event day and stops stale mappings from pushing
// the score onto a day that has not happened yet.
int ResolveScoringDay() {
    // Same titlepack gate as detection: no CP is scored on a titlepack other
    // than the allowed Pursuit / PursuitStadium ones, even when the map name
    // or a learned UID mapping would resolve a day.
    if (!OnAllowedTitlepack()) return 0;
    int bucket = CurrentEventDayUtc();
    if (bucket <= 0) return 0;
    if (S_TestMode && S_MapDayOverride >= 1 && S_MapDayOverride <= DAY_COUNT) {
        return S_MapDayOverride;
    }
    auto app = cast<CGameManiaPlanet>(GetApp());
    if (app is null || app.RootMap is null || app.RootMap.MapInfo is null) return bucket;
    string name = string(app.RootMap.MapInfo.Name);
    int day = ParseDayFromMapName(name);
    if (day <= 0) day = DayFromUidMapping(GetCurrentMapUid());
    if (day < 1 || day > bucket) return bucket;
    return day;
}

// Called from the debug panel: remember the current map as the selected day.
void AssignCurrentMapToDay(int day) {
    string uid = GetCurrentMapUid();
    if (uid.Length == 0 || day < 1 || day > DAY_COUNT) return;

    string result = "";
    string[]@ parts = S_MapUidDays.Split(",");
    for (uint i = 0; i < parts.Length; i++) {
        string part = parts[i].Trim();
        if (part.Length == 0) continue;
        int eq = part.IndexOf("=");
        if (eq > 0 && part.SubStr(0, eq).Trim() == uid) continue;   // replace old entry
        if (result.Length > 0) result += ",";
        result += part;
    }
    if (result.Length > 0) result += ",";
    result += uid + "=" + tostring(day);
    S_MapUidDays = result;

    // Apply immediately - the player is already on this map, so waiting for a
    // UID change would leave the debug panel showing "not detected".
    g_activeDay = day;
    g_selectedDay = day;
}

// ---------------------------------------------------------------------------
// Checkpoint tracking
// ---------------------------------------------------------------------------
// Server warmup flag, read through the same null-safe nod chain as the server
// name. Community modes may not set it; the 15 s race gate covers those.
bool ServerIsWarmUp() {
    auto app = cast<CGameManiaPlanet>(GetApp());
    if (app is null || app.CurrentPlayground is null) return false;
    auto pgInterface = app.CurrentPlayground.Interface;
    if (pgInterface is null || pgInterface.ServerInfo is null) return false;
    return pgInterface.ServerInfo.IsWarmUp;
}

// True while the current race is inside the warmup gate. Single source for
// the tracker and the HUD, so both always agree.
bool InWarmupGate() {
    if (g_activeDay <= 0) return false;
    if (ServerIsWarmUp()) return true;
    return Time::Stamp - g_raceStartStamp < WARMUP_GRACE_SEC;
}

// Per-lap checkpoint identity: one physical checkpoint can be credited once
// per lap even when ManiaScript advances CurTriggerIndex several times.
void ResetLapPassedMap(int lap) {
    g_mapCpPassedLap = lap;
    int size = (g_curRaceNbCp > 0 ? g_curRaceNbCp : 64) + 1;
    g_mapCpPassed.Resize(size);
    for (int i = 0; i < size; i++) {
        g_mapCpPassed[i] = false;
    }
}

void EnsureLapPassedCapacity(int idx) {
    if (idx < int(g_mapCpPassed.Length)) return;
    int oldLen = int(g_mapCpPassed.Length);
    g_mapCpPassed.Resize(idx + 1);
    for (int i = oldLen; i <= idx; i++) {
        g_mapCpPassed[i] = false;
    }
}

int PassedInLapCount() {
    int limit = g_curRaceNbCp > 0 ? g_curRaceNbCp : int(g_mapCpPassed.Length) - 1;
    int count = 0;
    for (int i = 1; i <= limit && i < int(g_mapCpPassed.Length); i++) {
        if (g_mapCpPassed[i]) count++;
    }
    return count;
}

int NextUnpassedCpIndex() {
    int limit = g_curRaceNbCp > 0 ? g_curRaceNbCp : int(g_mapCpPassed.Length) - 1;
    for (int i = 1; i <= limit; i++) {
        EnsureLapPassedCapacity(i);
        if (!g_mapCpPassed[i]) return i;
    }
    return 0;
}

// Checkpoints collected by the local player in the current race.
// Uses the same path as the working chase-mode overlay (CTrackManiaPlayer.ScriptAPI).
// Also refreshes the per-tick signals used by the round tracker.
int CurrentCpCount() {
    g_curRaceState = RACE_BEFORE_START;
    g_curRaceNbCp = 0;
    g_curLapIndex = 0;
    g_bufferCp = 0;
    g_bufferLastTime = -1;
    g_raceStartTime = 0;
    auto app = cast<CGameManiaPlanet>(GetApp());
    if (app is null || app.CurrentPlayground is null) return 0;

    auto playground = app.CurrentPlayground;
    string login = LocalLogin();

    for (uint i = 0; i < playground.Players.Length; i++) {
        auto player = cast<CTrackManiaPlayer>(playground.Players[i]);
        if (player is null || player.User is null) continue;
        if (login.Length > 0 && player.User.Login != login) continue;
        if (player.ScriptAPI is null || player.ScriptAPI.CurRace is null) return 0;
        auto script = player.ScriptAPI;
        g_curRaceState = int(script.RaceState);
        g_raceStartTime = int(script.RaceStartTime);
        g_curLapIndex = int(player.CurLapIndex);
        if (script.Score !is null) {
            g_curRaceNbCp = int(script.Score.LapsNbCheckpoint);
        }
        g_liveTrigger = int(script.CurTriggerIndex);
        g_lastCpTime = int(script.CurCheckpointRaceTime);
        g_bufferCp = int(script.CurRace.Checkpoints.Length);
        if (g_bufferCp > 0) {
            g_bufferLastTime = int(script.CurRace.Checkpoints[uint(g_bufferCp - 1)]);
        }
        return g_bufferCp;
    }
    return 0;
}

// Credit every checkpoint exactly once per lap. The per-lap map is the source
// of truth; a trigger index that moves several times for one checkpoint cannot
// add extra points.
void CreditCheckpointProgress() {
    int liveTime = g_lastCpTime > g_bufferLastTime ? g_lastCpTime : g_bufferLastTime;

    // Clear per-lap checkpoint flags only when CurLapIndex changes.
    if (g_curLapIndex != g_mapCpPassedLap) {
        bool lapAdvanced = g_mapCpPassedLap >= 0 && g_curLapIndex > g_mapCpPassedLap;
        ResetLapPassedMap(g_curLapIndex);
        g_runLastLap = g_curLapIndex;
        g_runLastTrigger = g_liveTrigger;
        if (g_bufferCp < g_runBufferHigh) {
            g_runBufferHigh = g_bufferCp;
            if (!lapAdvanced || liveTime < g_runLastTime || liveTime <= 0) {
                g_runLastTime = -1;
            }
        }
        if (g_bufferCp == 0) return;
    }

    // Delayed ManiaScript buffer clear inside the same lap: never credit reset.
    if (g_bufferCp < g_runBufferHigh) {
        g_runBufferHigh = g_bufferCp;
        if (g_bufferCp == 0) {
            if (liveTime < g_runLastTime || liveTime <= 0) g_runLastTime = -1;
            g_runLastTrigger = g_liveTrigger;
            return;
        }
    }

    // Normal buffer growth: mark and credit each checkpoint slot once per lap.
    if (g_bufferCp > g_runBufferHigh) {
        int startIdx = g_runBufferHigh + 1;
        g_runBufferHigh = g_bufferCp;
        for (int idx = startIdx; idx <= g_bufferCp; idx++) {
            int slot = idx;
            if (g_curRaceNbCp > 0) {
                slot = ((idx - 1) % g_curRaceNbCp) + 1;
            }
            EnsureLapPassedCapacity(slot);
            if (!g_mapCpPassed[slot]) {
                g_mapCpPassed[slot] = true;
                g_runCp += 1;
            }
        }
        g_runLastLap = g_curLapIndex;
        g_runLastTrigger = g_liveTrigger;
        if (liveTime > g_runLastTime) g_runLastTime = liveTime;
        return;
    }

    // No credit when the buffer is empty or this lap is already complete.
    if (g_bufferCp == 0) return;
    if (g_curRaceNbCp > 0 && PassedInLapCount() >= g_curRaceNbCp) return;

    // Later laps where CurRace.Checkpoints stays capped: at most one unpassed
    // slot per new trigger with a strictly newer checkpoint time.
    if (g_curLapIndex > 0 && g_liveTrigger != g_runLastTrigger &&
        liveTime > 0 && liveTime > g_runLastTime) {
        int slot = NextUnpassedCpIndex();
        if (slot > 0) {
            g_mapCpPassed[slot] = true;
            g_runCp += 1;
            g_runLastLap = g_curLapIndex;
            g_runLastTrigger = g_liveTrigger;
            g_runLastTime = liveTime;
        }
    }
}


// ---------------------------------------------------------------------------
// Rewards
// ---------------------------------------------------------------------------
void CompleteDay(int day, int cp) {
    if (day < 1 || day > DAY_COUNT) return;
    int idx = day - 1;
    if (cp > g_bests[idx]) g_bests[idx] = cp;
    if (g_opened[idx]) return;

    int mult = DayMultiplier(day);
    int points = (day == DAY_COUNT ? FINALE_POINTS : BASE_POINTS) * mult;
    g_opened[idx] = true;
    g_points[idx] += points;
    AddBadge("GOALMAS-PLAYER");

    int opened = OpenedCount();
    if (opened >= ELF_VETERAN_DAYS) AddBadge("ELF-VETERAN");
    if (opened >= DAY_COUNT - 1) AddBadge("GOALMAS-24");
    if (opened >= DAY_COUNT) AddBadge("FINALIST");

    string msg = CleanNotifyText(LocalName() + " finished day " + tostring(day) + " with " +
                                 tostring(cp) + " CP (+" + tostring(points) + " pts)");
    ShowBanner("Day " + tostring(day) + " completed: " + tostring(cp) + " CP, +" + tostring(points) + " pts");
    PushFeed(msg);
    SaveProgress();
}

void ClaimBounty(int day, int cp) {
    if (day < 1 || day > DAY_COUNT) return;
    int idx = day - 1;
    if (cp <= g_bountyCp[idx]) return;

    bool newRecord = cp > g_bountyCp[idx];
    g_bountyCp[idx] = cp;
    g_bountyHolder[idx] = LocalName();
    g_bountyHolderId[idx] = AccountId();
    int points = 0;
    // The bonus is granted once per day, exactly like the worker's `b` flag.
    if (newRecord && !g_bountyClaimed[idx]) {
        g_bountyClaimed[idx] = true;
        points = BOUNTY_POINTS * DayMultiplier(day);
        g_points[idx] += points;
        g_bountiesWon++;
        AddBadge("BOUNTY-HUNTER");
    }

    string msg = CleanNotifyText(LocalName() + " took the day " + tostring(day) +
                                 " bounty with " + tostring(cp) + " CP");
    // Bounty takeover: no banner/toast, the feed and the board show it.
    PushFeed(msg);
    SaveProgress();
}

// ---------------------------------------------------------------------------
// Session loop (called from Update)
// ---------------------------------------------------------------------------
// A map or round change ends a *run*, not the event day. Everything that
// belongs to the 02:00 UTC bucket survives; only the per-run signals restart.
void ResetRun() {
    g_lastRaceState = -1;
    g_liveCp = 0;
    g_liveTrigger = 0;
    g_lastCpTime = 0;
    g_curLapIndex = 0;
    g_runStartTime = -1;
    g_runCp = 0;
    g_runBufferHigh = 0;
    g_runLastTime = -1;
    g_runLastLap = 0;
    g_runLastTrigger = 0;
    g_creditedRunCp = 0;
    g_mapCpPassedLap = -1;
    g_mapCpPassed.Resize(0);
    g_raceStartStamp = 0;
    g_runSeedPending = true;
}

// Only a bucket change (or an admin reset) clears the whole-day total.
void ResetSession() {
    ResetRun();
    g_sessionCp = 0;
    g_dayCp = 0;
    g_lastSentCp = 0;
    g_submitPending = false;
    g_submitTimer = 0.0f;
}

void TrackGoalHunt(float dt) {
    if (S_QaPreview > 0) return;   // preview mode is display only
    string uid = GetCurrentMapUid();
    if (uid != g_lastMapUid) {
        // Flush a finished run before the map change drops it from the queue.
        if (g_submitPending && g_activeDay > 0 && g_sessionCp > g_lastSentCp) {
            RequestCpSubmit(g_activeDay, g_sessionCp);
        }
        g_lastMapUid = uid;
        ResetRun();
        g_activeDay = ResolveScoringDay();
        // Record every map played for the detection history (debug window/log).
        string histName = Text::StripFormatCodes(CurrentMapName());
        bool histGoal = IsGoalHuntMapName(CurrentMapName()) || IsGoalHuntMapType(CurrentMapType());
        g_mapHistory.InsertLast(histName + " -> day " + tostring(g_activeDay) +
            " | GH:" + (histGoal ? "Y" : "N") + " | srv:" + (OnEventServer() ? "Y" : "N"));
        if (g_mapHistory.Length > 12) g_mapHistory.RemoveAt(0);
        CheckCommunityBadges();
        if (g_activeDay > 0) g_selectedDay = g_activeDay;
        if (S_Debug) {
            print("[goaladvent][DBG] Map '" + CurrentMapName() + "' -> day " +
                  tostring(g_activeDay) + " (event server: " + tostring(OnEventServer()) + ")");
        }
    }

    if (g_activeDay <= 0) return;

    // Checkpoints on a local server are self-reported and repeatable, so they
    // never count. The resolved day is kept: joining a real server with the
    // same map must score without waiting for another map change.
    if (IsLocalServer()) {
        g_submitPending = false;
        g_submitTimer = 0.0f;
        return;
    }

    CurrentCpCount();
    int raceState = g_curRaceState;
    bool justFinished = raceState == RACE_FINISHED && g_lastRaceState != RACE_FINISHED;

    // A new round is a change of run identity, never a rewound buffer. A
    // respawn or another lap can empty CurRace.Checkpoints with a zero CP time
    // while the run continues, so that is NOT a round boundary.
    bool newRound = false;
    if (g_runStartTime > 0 && g_raceStartTime > 0 && g_raceStartTime != g_runStartTime) {
        newRound = true;
    }
    // Arena rounds can restart without a distinct start time; a fresh Running
    // transition is the only safe fallback.
    if (raceState == RACE_RUNNING && g_lastRaceState != RACE_RUNNING) newRound = true;

    if (newRound) {
        // The previous run is over: flush its final CP before resetting.
        if (g_submitPending && g_sessionCp > g_lastSentCp) {
            RequestCpSubmit(g_activeDay, g_sessionCp);
        }
        ResetRun();
        g_raceStartStamp = Time::Stamp;
        g_runStartTime = g_raceStartTime;
    } else if (g_runStartTime < 0 && g_raceStartTime > 0) {
        // Joined mid-round: adopt the current run without a false reset.
        g_runStartTime = g_raceStartTime;
    }
    g_lastRaceState = raceState;

    // A fresh run inherits whatever checkpoints ManiaScript still exposes in
    // CurRace. Seed from that buffer so retained CP are not credited twice.
    if (g_runSeedPending) {
        ResetLapPassedMap(g_curLapIndex);
        for (int idx = 1; idx <= g_bufferCp; idx++) {
            int slot = g_curRaceNbCp > 0 ? (((idx - 1) % g_curRaceNbCp) + 1) : idx;
            EnsureLapPassedCapacity(slot);
            g_mapCpPassed[slot] = true;
        }
        g_runCp = g_bufferCp;
        g_runBufferHigh = g_bufferCp;
        g_runLastTime = g_lastCpTime > g_bufferLastTime ? g_lastCpTime : g_bufferLastTime;
        g_runLastLap = g_curLapIndex;
        g_runLastTrigger = g_liveTrigger;
        g_creditedRunCp = g_bufferCp;
        g_runSeedPending = false;
    }

    CreditCheckpointProgress();
    int cp = g_runCp;
    g_liveCp = cp;

    // Checkpoints count in warmup too. The previous baseline skipped early CP
    // and cost players points when those checkpoints were never re-passed.
    int effective = cp;

    // The finish line is the map's last checkpoint. Arena mode can recycle
    // CurRace before the buffer shows it, so a finished race credits the full
    // map checkpoint count (Score.LapsNbCheckpoint) - never more.
    if (raceState == RACE_FINISHED && g_curRaceNbCp > effective) {
        effective = g_curRaceNbCp;
    }

    // Keep the local number inside the range the worker accepts (0..MAX_CP),
    // so an unusually long arena checkpoint buffer can never create a run the
    // server rejects on every retry.
    effective = ClampCp(effective);

    // Add only the newly credited checkpoints of this run. A second map or a
    // recycled arena round continues the same event-day total instead of
    // throwing away the checkpoints collected earlier in the day.
    bool gainedCp = false;
    if (effective > g_creditedRunCp) {
        int added = effective - g_creditedRunCp;
        g_creditedRunCp = effective;
        g_sessionCp = ClampCp(g_sessionCp + added);
        if (g_sessionCp > g_dayCp) g_dayCp = g_sessionCp;
        gainedCp = true;
    }

    if (gainedCp) {
        if (g_sessionCp >= GOAL_CP) CompleteDay(g_activeDay, g_sessionCp);
        if (g_sessionCp > g_bountyCp[g_activeDay - 1]) {
            ClaimBounty(g_activeDay, g_sessionCp);
        }
        g_submitPending = true;
        g_submitTimer = 0.0f;
    }

    // End of the run: send the final number straight away so the leaderboard
    // shows the completed day without waiting for the next debounce tick.
    if (justFinished && g_sessionCp > g_lastSentCp) {
        g_submitPending = false;
        RequestCpSubmit(g_activeDay, g_sessionCp);
    }

    if (!g_submitPending) return;
    g_submitTimer += dt / 1000.0f;
    if (g_submitTimer < SUBMIT_DEBOUNCE_SEC) return;

    g_submitPending = false;
    if (g_sessionCp <= g_lastSentCp) return;
    // Do NOT advance g_lastSentCp here. If a sync is in flight the submit is
    // queued, and only the successful upload may mark these CP as sent.
    RequestCpSubmit(g_activeDay, g_sessionCp);
}

// ---------------------------------------------------------------------------
// Upload
// ---------------------------------------------------------------------------
void RequestCpSubmit(int day, int cp) {
    if (S_QaPreview > 0) return;
    if (day < 1 || day > DAY_COUNT) return;
    if (cp <= 0) return;
    g_pendingDay = day;
    g_pendingCp = cp;

    if (S_SyncMode == 2) {
        // A /state request may be in flight. Wait for it instead of dropping
        // the submit - otherwise these CP are never retried.
        if (!g_submitQueued) {
            g_submitQueued = true;
            startnew(SubmitWhenFree);
        }
    } else if (S_SyncMode == 1) {
        WriteFolderFile();
    }
}

void SubmitWhenFree() {
    while (g_syncing) yield();
    g_submitQueued = false;
    Coroutine_SubmitCp();   // still inside a coroutine, yield() is legal here
}

// The worker answers with a machine reason ("unrealistic"). The player only
// needs to know what to do about it, so the reason becomes a plain sentence.
string RejectText(const string &in reason) {
    if (reason == "unrealistic") return "checkpoints were too fast";
    if (reason == "day-not-open") return "day is not open";
    if (reason == "rate-limited") return "too many submits";
    return "server refused the run";
}

void Coroutine_SubmitCp() {
    if (S_QaPreview > 0) return;
    if (g_syncing) return;
    if (S_SyncMode != 2 || ApiUrl().Length == 0) return;

    int day = g_pendingDay;
    int cp = g_pendingCp;
    string mapUid = S_TestMode ? "" : g_lastMapUid;

    g_syncing = true;

    Json::Value@ payload = Json::Object();
    payload["accountId"] = AccountId();
    payload["name"] = LocalName();
    payload["day"] = day;
    payload["mapUid"] = mapUid;
    payload["cpCount"] = cp;
    int runMs = 0;
    if (g_raceStartStamp > 0) {
        int64 elapsed = Time::Stamp - g_raceStartStamp;
        if (elapsed < 0) elapsed = 0;
        runMs = int(elapsed) * 1000;
    }
    payload["timeMs"] = runMs;
    payload["colourIndex"] = day;
    payload["season"] = SeasonId();

    Net::HttpRequest@ req = Net::HttpPost(ApiUrl() + "/submit", Json::Write(payload), "application/json");
    if (req is null) {
        DebugError("submit", "could not create upload request");
        g_syncing = false;
        QueueSubmitRetry();
        return;
    }
    while (!req.Finished()) yield();

    int code = req.ResponseCode();
    g_syncing = false;

    if (code == 200) {
        g_submitRetries = 0;
        if (cp > g_lastSentCp) g_lastSentCp = cp;
        AddBadge("GOALMAS-PARTICIPANT");
        g_status = "Sent " + tostring(cp) + " CP to the event server.";
        // Persist the full run (10 -> 30 CP) after each successful upload;
        // CompleteDay() returns early on later CP, so it cannot save them.
        SaveProgress();
        SyncState();
    } else if (code == 403) {
        // The server clock decides which day is open. A retry cannot fix a
        // wrong PC clock, so drop this run instead of looping forever.
        g_submitRetries = 0;
        if (cp > g_lastSentCp) g_lastSentCp = cp;
        g_status = "Day " + tostring(day) + " is not open on the server | check the PC clock.";
        DebugWarn("submit", "HTTP 403 " + ApiErrorReason(req.String()) +
                            " | day " + tostring(day) + " cp " + tostring(cp));
        SyncState();
    } else if (code == 400) {
        // The worker rejected the payload itself (unrealistic run, CP out of
        // range). Retrying the same numbers can only fail again, so mark the
        // run as sent and drop it - one readable line, no retry loop.
        g_submitRetries = 0;
        if (cp > g_lastSentCp) g_lastSentCp = cp;
        string reason = ApiErrorReason(req.String());
        g_status = "Run rejected | " + RejectText(reason) + ".";
        DebugWarn("submit", "HTTP 400 " + reason +
                            " | day " + tostring(day) + " cp " + tostring(cp) +
                            " ms " + tostring(runMs));
        SyncState();
    } else if (code == 429) {
        // Normal while several checkpoints land inside the submit cooldown.
        g_status = "Server asked to slow down | retrying.";
        DebugWarn("submit", "HTTP 429 rate-limited | day " + tostring(day) +
                            " cp " + tostring(cp));
        QueueSubmitRetry();
    } else {
        g_status = "Upload failed (HTTP " + tostring(code) + ") | retrying.";
        DebugError("submit", "HTTP " + tostring(code) + " | day " + tostring(day) +
                             " cp " + tostring(cp));
        QueueSubmitRetry();
    }
}

// A failed upload must not lose the run: wait a few seconds, then send the
// still-pending CP again. g_lastSentCp stays unchanged until HTTP 200.
void QueueSubmitRetry() {
    if (g_submitQueued || g_submitRetries >= 5) return;
    g_submitRetries++;
    g_submitQueued = true;
    startnew(RetrySubmitLater);
}

void RetrySubmitLater() {
    sleep(5000);
    while (g_syncing) yield();
    g_submitQueued = false;
    Coroutine_SubmitCp();
}
