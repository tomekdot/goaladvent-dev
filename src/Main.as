// goaladvent Calendar & Bounty - entry points.
// Windows stay closed until the player opens them from the Openplanet menu.

// Dev-only helper: the local QA script drops this marker file when new sources
// are ready. The plugin reloads itself so no keyboard/menu interaction is
// needed while iterating on the UI. The file is deleted immediately.
const string AGENT_RELOAD_MARKER = "C:/Users/tomekdot/Openplanet4/Plugins/goaladvent-dev/.agent-reload";
const string AGENT_RELOAD_PURSUIT = "C:/Users/tomekdot/Openplanet4/Plugins/goaladvent-dev/.agent-reload-pursuit";
const string AGENT_RELOAD_VEHICLE = "C:/Users/tomekdot/Openplanet4/Plugins/goaladvent-dev/.agent-reload-vehicle";
const string AGENT_RELOAD_CALENDAR = "C:/Users/tomekdot/Openplanet4/Plugins/goaladvent-dev/.agent-reload-calendar";
const string AGENT_RELOAD_VECDET = "C:/Users/tomekdot/Openplanet4/Plugins/goaladvent-dev/.agent-reload-vecdet";
const string AGENT_RELOAD_SOCIAL = "C:/Users/tomekdot/Openplanet4/Plugins/goaladvent-dev/.agent-reload-social";
Meta::Plugin@ g_selfPlugin;

void ReloadPluginById(const string &in id) {
    Meta::Plugin@ p = Meta::GetPluginFromID(id);
    if (p is null) {
        print("[goaladvent] Reload target not found: " + id);
        return;
    }
    print("[goaladvent] Reloading " + id + ".");
    Meta::ReloadPlugin(p);
}

void Main() {
    @g_selfPlugin = Meta::ExecutingPlugin();
    startnew(AgentReloadLoop);

    LoadProgress();

    // Settings are user input: never let an out-of-range spinbox value break
    // sync, map detection or QA. A negative sync mode used to disable HTTP.
    if (S_SyncMode < 0 || S_SyncMode > 2) S_SyncMode = 0;
    if (S_MapDayOverride < 0 || S_MapDayOverride > DAY_COUNT) S_MapDayOverride = 0;
    if (S_QaPreview < 0 || S_QaPreview > 3) S_QaPreview = 0;
    if (int(S_UIScale) < 0 || int(S_UIScale) > int(EUiScale::Custom))
        S_UIScale = EUiScale::Large;
    if (S_QaPreview > 0) {
        print("[goaladvent] QA preview " + tostring(S_QaPreview) +
              " active | progress is not saved or submitted.");
        g_status = "QA preview active | progress is not saved or submitted.";
    }

    // Build the active rest-day schedule (year-aware Tuesdays or the custom
    // list) before the first frame draws the calendar.
    RefreshSchedule();

    // Zero-setup sync: only the OFFICIAL worker URL may publish scores. A
    // localhost or third-party URL is downgraded to offline mode so it can never
    // feed the real leaderboard (anti-cheat).
    if (S_SyncMode == 0 && ApiUrl().Length > 0 && IsOfficialApiUrl()) S_SyncMode = 2;
    if (S_SyncMode == 2 && !IsOfficialApiUrl()) S_SyncMode = 0;

    if (S_ShowOnStart) g_showCalendar = true;

    if (S_SyncMode == 1) {
        WriteFolderFile();
        RefreshFolderBoard();
    } else if (S_SyncMode == 2) {
        startnew(SyncState);
    }

    startnew(AutoSyncLoop);

    // No startup banner: the window opens itself when S_ShowOnStart is on.
    // Banners are reserved for in-game events (completed day, bounty taken).

    print("[goaladvent] Loaded: " + tostring(DAY_COUNT) + " days, goal " +
          tostring(GOAL_CP) + " CP, sync mode " + tostring(S_SyncMode) + ".");
    if (S_Debug) LogDebugState();
}

void OnDisabled() {
    SaveProgress();
}

// Reload on demand from the local QA script. Sleeping in a coroutine keeps
// this off the render thread; no Openplanet menu clicks are required.
void AgentReloadLoop() {
    while (true) {
        sleep(1000);
        if (IO::FileExists(AGENT_RELOAD_MARKER)) {
            IO::Delete(AGENT_RELOAD_MARKER);
            if (g_selfPlugin !is null) Meta::ReloadPlugin(g_selfPlugin);
            return;
        }
        if (IO::FileExists(AGENT_RELOAD_PURSUIT)) {
            IO::Delete(AGENT_RELOAD_PURSUIT);
            ReloadPluginById("pursuit-suite-dev");
        }
        if (IO::FileExists(AGENT_RELOAD_VEHICLE)) {
            IO::Delete(AGENT_RELOAD_VEHICLE);
            ReloadPluginById("czatsky-vehicle-dev");
        }
        if (IO::FileExists(AGENT_RELOAD_CALENDAR)) {
            IO::Delete(AGENT_RELOAD_CALENDAR);
            ReloadPluginById("event-calendar-dev");
        }
        if (IO::FileExists(AGENT_RELOAD_VECDET)) {
            IO::Delete(AGENT_RELOAD_VECDET);
            ReloadPluginById("vehicle-detector-dev");
        }
        if (IO::FileExists(AGENT_RELOAD_SOCIAL)) {
            IO::Delete(AGENT_RELOAD_SOCIAL);
            ReloadPluginById("anim-banner-dev");
        }
    }
}

// Background leaderboard refresh - never blocks the game loop.
void AutoSyncLoop() {
    while (true) {
        sleep(uint64(SYNC_INTERVAL_SEC) * 1000);
        if (!S_AutoSync) continue;
        if (S_SyncMode == 1) {
            RefreshFolderBoard();
        } else if (S_SyncMode == 2) {
            SyncState();
        }
    }
}

void Update(float dt) {
    if (g_bannerTimer > 0.0f) g_bannerTimer -= dt / 1000.0f;
    SyncQaPreviewMode();
    SyncScheduleSettings();
    SyncSeasonSwitch();
    TrackGoalHunt(dt);
}

void Render() {
    RefreshPalette();   // HUD and banners use the same theme colours
    RenderBanner();
    RenderGoalHuntHud();
    if (S_Debug) RenderDebugWindow();
}

void RenderInterface() {
    // All panels are tabs of one dashboard; the menu controls its visibility.
    // Interface windows are suppressed by Openplanet during active driving,
    // so the dashboard must live here, not in Render().
    if (g_showCalendar) RenderDashboard();
}

// The dashboard lives in the main menu bar, like Event Calendar, so it is one
// click away and matches how the other Openplanet plugins are opened.
void RenderMenuMain() {
    if (UI::MenuItem(Icons::Calendar + " GoalAdvent", "", g_showCalendar)) {
        g_showCalendar = !g_showCalendar;
    }
    UI::SetItemTooltip("Open the GoalAdvent dashboard | calendar, bounties and leaderboard.");
}

void RenderMenu() {
    if (S_Debug && UI::MenuItem(Icons::Info + " Debug", "", g_showDebug)) {
        g_showDebug = !g_showDebug;
    }
}
