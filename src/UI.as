// GoalAdvent - one ImGui layout, two colour themes. The event is not tied to
// one year: days are bucketed by December month and day only.
// Only APIs verified against OpenplanetCore.json (1.29.14) are used.
// Theme.as owns every colour and radius; these wrappers read the active one.

int g_activeTab = 0;   // 0 Calendar, 1 Leaderboard, 2 Live feed, 3 Bounties
bool g_windowSizeApplied = false;
bool g_selectedInit = false;

// One type scale for the whole dashboard - every text call uses one of these.
float FS_LABEL = 13.0f;   // labels, captions
float FS_BODY = 16.0f;    // values, sentences, table rows (matches event-calendar-dev's base font)
float FS_TITLE = 18.0f;   // day title, app name, section headers

float g_uiScale = 1.5f;
float g_uiK = 1.0f;

// Optional full-screen background image (S_BackgroundImage). Loaded once per
// path and reused; an empty path or a failed load keeps the plain backdrop.
UI::Texture@ g_bgTexture;
string g_bgTexturePath = "";

float ComputeUiScale() {
    float s = UiScaleValue(S_UIScale);
    if (s < 0.85f) s = 0.85f;
    if (s > 1.70f) s = 1.70f;
    int sw = Display::GetWidth();
    int sh = Display::GetHeight();
    if (sw > 0 && sh > 0) {
        float byH = (float(sh) * 0.92f) / 620.0f * 1.5f;
        float byW = (float(sw) * 0.92f) / 920.0f * 1.5f;
        float fit = Math::Min(byH, byW);
        if (fit < s) s = Math::Max(fit, 0.85f);
    }
    return s;
}

float UiScale() { return g_uiScale; }
float UiK()     { return g_uiK; }

void ApplyUiScale() {
    g_uiScale = ComputeUiScale();
    g_uiK = g_uiScale / 1.5f;
    FS_LABEL = 13.0f * g_uiScale;
    FS_BODY  = 16.0f * g_uiScale;
    FS_TITLE = 18.0f * g_uiScale;
}

// A day is done when the local save says so or its mirrored best clears the
// goal. /state raises myBestCp without touching g_opened, so best alone must
// also count or a completed tile would fall back to the snowflake placeholder.
bool DayDone(int day) {
    if (day < 1 || day > DAY_COUNT) return false;
    if (day - 1 >= int(g_opened.Length) || day - 1 >= int(g_bests.Length)) return false;
    if (g_opened[day - 1]) return true;
    return BestCp(day) >= GOAL_CP;
}

// A snowflake stays neutral until its day is reached. The server bucket is the
// only authority online; under S_TestMode day 1 is visible at once and each
// completed day reveals the next marker, so local QA can confirm the reveal.
bool SnowflakeRevealed(int day) {
    if (day < 1 || day > DAY_COUNT) return false;
    if (DayDone(day)) return true;
    if (S_TestMode) {
        if (day == 1) return true;
        if (day - 2 >= int(g_opened.Length)) return false;
        return g_opened[day - 2];
    }
    return DayUnlocked(day);
}

// Effective colour index for a day. Online an unclaimed day stays neutral;
// test mode previews the fixed colour of that day until the server locks one.
int DayColourIndex(int day) {
    if (day < 1 || day > DAY_COUNT || day >= int(g_dayColourIndex.Length)) return 0;
    int idx = g_dayColourIndex[day];
    if (idx < 1 || idx > DAY_COUNT) return S_TestMode ? day : 0;
    return idx;
}

// Day colour name and token. These belong to the tooltip and the day details
// only; the tile caption carries the run tier, never a snowflake colour.
string DayColourName(int day) {
    if (!SnowflakeRevealed(day)) return "Not revealed";
    int idx = DayColourIndex(day);
    if (idx < 1 || idx > DAY_COUNT || idx > int(g_dayColourNames.Length)) return "Not assigned";
    return g_dayColourNames[idx - 1];
}

string DayColourToken(int day) {
    if (!SnowflakeRevealed(day)) return "???";
    int idx = DayColourIndex(day);
    if (idx < 1 || idx > DAY_COUNT || idx > int(g_dayColourNames.Length)) return "???";
    string name = DayColourName(day);
    if (name.Length < 3) return name.ToUpper();
    return name.SubStr(0, 3).ToUpper();
}

vec4 DayColour(int day) {
    if (!SnowflakeRevealed(day)) return TextMuted();
    int idx = DayColourIndex(day);
    if (idx < 1 || idx > DAY_COUNT || idx > int(g_dayColoursRgb.Length)) return TextMuted();
    return g_dayColoursRgb[idx - 1];
}

string[] TabNames() {
    string[] names = { "CALENDAR", "LEADERBOARD", "LIVE FEED", "BOUNTIES" };
    return names;
}

// Tab row geometry, shared by the drawing code and the window-width floor.
float TabGap() { return 4.0f * UiK(); }
// Wide enough for the word SYNC at FS_BODY plus 10 px padding on each side.
float SyncButtonWidth() { return 58.0f * UiK(); }
float TabSyncGap() { return 10.0f * UiK(); }

// Width of one tab button. Measure inside the same font state used to draw the
// label; a measurement taken outside it can report a smaller advance and clip
// the last letters. The fallback is one em per character, so it cannot
// underestimate these uppercase labels when measurement is unavailable.
float TabButtonWidth(const string &in name) {
    UI::PushFontSize(FS_BODY);
    float measured = UI::MeasureString(name, null, FS_BODY).x;
    UI::PopFontSize();
    float fallback = float(int(name.Length)) * 0.68f * FS_BODY;
    float labelW = measured > fallback ? measured : fallback;
    // FramePadding is 8 px on each side plus a 1 px border; 22 px leaves a
    // small safety margin so a tab label is never cut short.
    return labelW + 22.0f * UiK();
}

// Four tab buttons, the three gaps between them, the sync button and the gap
// before it. The bar and the window floor both use this helper.
float TabRowWidth() {
    string[] names = TabNames();
    float total = 0.0f;
    for (uint i = 0; i < names.Length; i++) {
        if (i > 0) total += TabGap();
        total += TabButtonWidth(names[i]);
    }
    return total + SyncButtonWidth() + TabSyncGap();
}

// The calendar grid reads the same constants when it lays out the tiles and
// when the window computes its minimum, so the fifth column cannot be clipped.
float GridGap() { return 6.0f * UiK(); }
float GridTileMinW() { return 56.0f * UiK(); }
float GridMinWidth() { return 5.0f * GridTileMinW() + 4.0f * GridGap(); }

// Padding swallowed by the nested windows. PushDashboardStyle() sets
// WindowPadding = 14 px per side; it applies to the main window and to every
// child, including the workspace and the calendar grid. Counting only the
// outer padding leaves the tab row one child padding short, which is what
// clips the last tab and the fifth grid column.
float WindowPadWidth()    { return 2.0f * 14.0f * UiK(); }
float WorkspacePadWidth() { return 2.0f * 14.0f * UiK(); }
float GridPadWidth()      { return 2.0f * 6.0f * UiK(); }

// Minimum width of the workspace content region: the widest of the measured
// tab row, the 5x5 grid at its tile minimum, and that grid inside the 68%
// details column (plus the column gap and a usable details pane).
float WorkspaceMinWidth() {
    float tabsNeed = TabRowWidth();
    float gridNeed = GridMinWidth() + GridPadWidth();
    float detailsNeed = (GridMinWidth() + GridPadWidth()) / 0.68f +
                        8.0f * UiK() + 100.0f * UiK();
    float need = tabsNeed > gridNeed ? tabsNeed : gridNeed;
    if (need < detailsNeed) need = detailsNeed;
    return need;
}

// Presets scale the designed window; Custom uses the exact size from settings.
vec2 ComputeWindowSize() {
    if (S_UIScale == EUiScale::Custom) {
        return vec2(float(S_CustomWidth), float(S_CustomHeight));
    }
    float baseW = S_ShowDayDetails ? 920.0f : 800.0f;
    return vec2(baseW * UiK(), 620.0f * UiK());
}

bool CustomWindowLocked() {
    return S_UIScale == EUiScale::Custom && S_LockWindowToSettings;
}

// ---------------------------------------------------------------------------
// Palette accessors
// ---------------------------------------------------------------------------
vec4 Gold()      { return g_palette.gold; }
vec4 Emerald()   { return g_palette.emerald; }
vec4 Crimson()   { return g_palette.crimson; }
vec4 Purple()    { return g_palette.purple; }
vec4 Navy()      { return g_palette.navy; }
vec4 InnerBg()   { return g_palette.innerBg; }
vec4 Silver()    { return g_palette.silver; }
vec4 Bronze()    { return g_palette.bronze; }
vec4 Teal()      { return g_palette.teal; }
vec4 DimNavy()   { return g_palette.dimNavy; }
vec4 TextMain()  { return g_palette.text; }

vec4 MixCol(vec4 a, vec4 b, float t) {
    return vec4(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t,
                a.z + (b.z - a.z) * t, a.w + (b.w - a.w) * t);
}

vec4 TextMuted() { return MixCol(g_palette.textMuted, g_palette.text, 0.40f); }
vec4 TileBg()    { return g_palette.tileBg; }
vec4 TileSelectedBg() { return g_palette.tileSelectedBg; }
vec4 IceBlue()   { return g_palette.iceBlue; }

// Inner surfaces of the dashboard. Obsidian and Classic keep the dark solid
// rows; in Galaxy they become light washes on the one glass shell, so the
// whole window reads as a single translucent sheet instead of stacked black
// cards. Readability comes from the wash plus the thin bright borders.
vec4 TableRowTint()    { return GalaxyTheme() ? vec4(1.0f, 1.0f, 1.0f, 0.04f) : vec4(0.10f, 0.10f, 0.11f, 0.55f); }
vec4 TableRowAltTint() { return GalaxyTheme() ? vec4(1.0f, 1.0f, 1.0f, 0.07f) : vec4(0.14f, 0.14f, 0.15f, 0.55f); }
vec4 DisabledActionBg() { return GalaxyTheme() ? vec4(1.0f, 1.0f, 1.0f, 0.05f) : vec4(0.0f, 0.0f, 0.0f, 0.35f); }

// Checkpoint tier colours: emerald = done, silver = 15 CP, gold = 30 CP.
vec4 CpTierColour(int tier) {
    if (tier >= 3) return Gold();
    if (tier == 2) return Silver();
    if (tier == 1) return Bronze();
    return TextMuted();
}

string EventCountdown() {
    Time::Info now = Time::ParseUTC();
    if (now.Month == 12) return "";
    int days = 0;
    if (now.Month == 11) days = 31 - now.Day;
    else if (now.Month < 11) days = (11 - now.Month) * 30 + (31 - now.Day);
    if (days <= 0) return "";
    return "Event starts Dec 1 (in " + tostring(days) + (days == 1 ? " day)" : " days)");
}

vec4 Tone(vec4 col) {
    return vec4(col.x * 0.38, col.y * 0.38, col.z * 0.38, 1.00);
}

void TextTone(const vec4 &in col, const string &in text) {
    UI::PushStyleColor(UI::Col::Text, col);
    UI::Text(text);
    UI::PopStyleColor();
}

void TextToneWrapped(const vec4 &in col, const string &in text) {
    UI::PushStyleColor(UI::Col::Text, col);
    UI::TextWrapped(text);
    UI::PopStyleColor();
}

void DrawSectionHeader(const string &in title, const string &in suffix = "") {
    vec2 p = UI::GetCursorScreenPos();
    UI::GetWindowDrawList().AddRectFilled(
        vec4(p.x, p.y + 2.0f * UiK(), 3.0f * UiK(), 15.0f * UiK()),
        g_palette.iceBlue);
    UI::Dummy(vec2(12.0f * UiK(), 0));
    UI::SameLine(0, 0);
    UI::PushFontSize(FS_BODY);
    TextTone(MixCol(TextMuted(), TextMain(), 0.65f), title);
    UI::PopFontSize();
    if (suffix.Length > 0) {
        UI::SameLine(0, 8.0f * UiK());
        UI::PushFontSize(FS_LABEL);
        TextTone(TextMuted(), suffix);
        UI::PopFontSize();
    }
    UI::Dummy(vec2(0, 5));
}

// Glass action button (buttons are glass, consistent with the tiles). Classic
// keeps the stock Openplanet button, exactly like `ThemedButton()` in
// event-calendar-dev: pushing nothing is what makes it look stock.
bool GlassButton(const string &in label, vec2 size = vec2(0, 0)) {
    if (ClassicTheme()) return UI::Button(label, size);
    UI::PushStyleVar(UI::StyleVar::FrameRounding, ROUND_FRAME);
    UI::PushStyleVar(UI::StyleVar::FrameBorderSize, 1.0f);
    UI::PushStyleColor(UI::Col::Border, g_palette.tileEdge);
    UI::PushStyleColor(UI::Col::Button, g_palette.tileBg);
    UI::PushStyleColor(UI::Col::ButtonHovered, g_palette.tileHover);
    UI::PushStyleColor(UI::Col::ButtonActive, g_palette.tileActive);
    UI::PushStyleColor(UI::Col::Text, TextMain());
    bool clicked = UI::Button(label, size);
    UI::PopStyleColor(5);
    UI::PopStyleVar(2);
    return clicked;
}

// ---------------------------------------------------------------------------
// Dashboard style
// ---------------------------------------------------------------------------
void PushDashboardStyle() {
    UI::PushStyleVar(UI::StyleVar::WindowPadding, vec2(14.0f * UiK(), 12.0f * UiK()));
    UI::PushStyleVar(UI::StyleVar::ItemSpacing, vec2(10.0f * UiK(), 8.0f * UiK()));
    UI::PushStyleVar(UI::StyleVar::FramePadding, vec2(8.0f * UiK(), 4.0f * UiK()));
    UI::PushStyleVar(UI::StyleVar::WindowRounding, ROUND_WINDOW);
    UI::PushStyleVar(UI::StyleVar::ChildRounding, ROUND_WINDOW);
    UI::PushStyleVar(UI::StyleVar::FrameRounding, ROUND_FRAME);
    UI::PushStyleVar(UI::StyleVar::GrabRounding, ROUND_FRAME);
    UI::PushStyleVar(UI::StyleVar::TabRounding, ROUND_TAB);
    UI::PushStyleVar(UI::StyleVar::ChildBorderSize, 1.0f);
    UI::PushStyleVar(UI::StyleVar::FrameBorderSize, 1.0f);
    UI::PushStyleVar(UI::StyleVar::TabBorderSize, 0.0f);
    UI::PushStyleVar(UI::StyleVar::TabBarBorderSize, 0.0f);

    // Classic is the stock Openplanet look: push no colour overrides at all,
    // exactly like event-calendar-dev does for its Classic theme. Geometry
    // stays pushed because the dashboard layout is measured around it.
    if (ClassicTheme()) return;

    UI::PushStyleColor(UI::Col::WindowBg, g_palette.windowBg);
    UI::PushStyleColor(UI::Col::ChildBg, g_palette.containerBg);
    UI::PushStyleColor(UI::Col::FrameBg, g_palette.tileBg);
    UI::PushStyleColor(UI::Col::Border, g_palette.tileEdge);
    UI::PushStyleColor(UI::Col::Separator, g_palette.tileEdge);
    UI::PushStyleColor(UI::Col::Tab, g_palette.tabBg);
    UI::PushStyleColor(UI::Col::TabActive, g_palette.tabActiveBg);
    UI::PushStyleColor(UI::Col::TabSelected, g_palette.tabActiveBg);
    UI::PushStyleColor(UI::Col::TabHovered, g_palette.tabHoverBg);
    UI::PushStyleColor(UI::Col::TableHeaderBg, g_palette.tableHeaderBg);
    UI::PushStyleColor(UI::Col::Button, g_palette.tileBg);
    UI::PushStyleColor(UI::Col::ButtonHovered, g_palette.tileHover);
    UI::PushStyleColor(UI::Col::ButtonActive, g_palette.tileActive);
    UI::PushStyleColor(UI::Col::Text, g_palette.text);
    UI::PushStyleColor(UI::Col::TextDisabled, TextMuted());
}

void PopDashboardStyle() {
    if (!ClassicTheme()) UI::PopStyleColor(15);
    UI::PopStyleVar(12);
}

// ---------------------------------------------------------------------------
// Calendar grid
// ---------------------------------------------------------------------------
vec4 DayAccent(int day) {
    if (day == DAY_COUNT) return Gold();
    if (IsOffDay(day)) return Purple();
    if (DayDone(day)) return Emerald();
    if (IsPremiereDay(day)) return Gold();
    if (DayPlayableNow(day)) return Crimson();
    return TextMuted();
}

string DayTileIcon(int day) {
    // One marker for every day: the snowflake. Colour is the only thing that
    // varies between tiles (DayColour), so the grid stays uniform. The finale
    // keeps the trophy as the end-of-event marker.
    if (day == DAY_COUNT) return Icons::Trophy;
    return Icons::SnowflakeO;
}

int NextGoalHuntDay(int from) {
    for (int d = from + 1; d <= DAY_COUNT; d++) {
        if (!IsOffDay(d)) return d;
    }
    return DAY_COUNT;
}

string DayTileShort(int day) {
    return day < 10 ? "0" + tostring(day) : tostring(day);
}

string DayTileStatus(int day, float _tileW) {
    if (day == DAY_COUNT) return "FINAL";
    if (IsOffDay(day)) return "REST";
    if (DayDone(day)) return "DONE";
    if (IsPremiereDay(day)) return "x2";
    // The snowflake colour belongs to the tooltip and day details only. A token
    // here replaced the tier caption with "???" for bests mirrored from /state.
    return "";
}

// Caption colour follows the state word, not the day colour (the snowflake owns
// that). Emerald = done, gold = premiere/finale, purple = rest night.
vec4 TileCaptionColour(const string &in statusLine) {
    if (statusLine == "DONE") return Emerald();
    if (statusLine == "REST") return Purple();
    if (statusLine == "x2" || statusLine == "FINAL") return Gold();
    return TextMain();
}

bool DrawCenteredDayTile(int day, const string &in icon, const string &in label,
                         const string &in statusLine, vec4 bgCol, vec4 _textCol,
                         bool isSelected, bool isToday, int cpTier,
                         float tileW, float tileH) {
    if (S_TraditionalTiles) {
        vec4 tint = MixCol(vec4(bgCol.x, bgCol.y, bgCol.z, 1.0f),
                           vec4(g_palette.tileEdge.x, g_palette.tileEdge.y,
                                g_palette.tileEdge.z, 1.0f), 0.85f);
        bgCol = vec4(tint.x, tint.y, tint.z, 0.30f);
    }
    // The border still marks a completed day; the tile surface stays light.
    bool completed = DayDone(day);
    vec4 em = Emerald();
    // One thin outline everywhere, the same weight as the Moon Phase
    // Calendar's day buttons: the old 2 px selected/tier border read as heavy.
    UI::PushStyleVar(UI::StyleVar::FrameBorderSize, 1.0f);
    UI::PushStyleVar(UI::StyleVar::FrameRounding, ROUND_FRAME);
    vec4 edgeCol = g_palette.tileEdge;
    // Selection border is enough; no corner badges are drawn over the tiles.
    vec4 borderCol = isSelected
        ? vec4(1.0f, 1.0f, 1.0f, 0.95f)
        : (cpTier > 0 ? CpTierColour(cpTier) : (completed ? em : edgeCol));
    UI::PushStyleColor(UI::Col::Border, borderCol);
    UI::PushStyleColor(UI::Col::Button, bgCol);
    UI::PushStyleColor(UI::Col::ButtonHovered, g_palette.tileHover);
    UI::PushStyleColor(UI::Col::ButtonActive, g_palette.tileActive);
    UI::PushStyleColor(UI::Col::Text, g_palette.text);

    bool clicked = UI::Button("##goaladventtile" + tostring(day), vec2(tileW, tileH));
    vec4 r = UI::GetItemRect();
    float cx = r.x + r.z * 0.5f;
    UI::DrawList@ dl = UI::GetWindowDrawList();

    float barH = 24.0f * UiK();
    dl.AddRectFilled(vec4(r.x, r.y + r.w - barH, r.z, barH), g_palette.tileFooter);
    string caption = label;
    if (statusLine.Length > 0) caption += " | " + statusLine;
    float maxCapW = tileW - 6.0f * UiK();
    if (statusLine.Length > 0 && UI::MeasureString(caption, null, FS_LABEL).x > maxCapW) {
        // Narrow tile: keep the state word ("DONE") and drop the tier name.
        int cut = statusLine.IndexOf(" | ");
        string shortStatus = cut > 0 ? statusLine.SubStr(0, cut) : statusLine;
        caption = label + " | " + shortStatus;
        // Still too wide: the day label alone.
        if (UI::MeasureString(caption, null, FS_LABEL).x > maxCapW) caption = label;
    }
    vec2 capSize = UI::MeasureString(caption, null, FS_LABEL);
    dl.AddText(vec2(cx - capSize.x * 0.5f,
                    r.y + r.w - barH + (barH - capSize.y) * 0.5f),
               TileCaptionColour(statusLine), caption, null, FS_LABEL);

    vec2 iconSize = UI::MeasureString(icon, null, FS_TITLE);
    float glassH = r.w - barH;
    // Only the snowflake carries the day colour. Everything else on the tile is
    // neutral, so a glance compares 25 identical tiles and 25 coloured glyphs.
    vec4 iconCol = icon == Icons::Trophy ? Gold() : DayColour(day);
    dl.AddText(vec2(cx - iconSize.x * 0.5f, r.y + (glassH - iconSize.y) * 0.5f),
               iconCol, icon, null, FS_TITLE);
    if (isToday) {
        dl.AddRectFilled(vec4(r.x, r.y, r.z, 3.0f * UiK()), IceBlue());
    }

    // The completed state is already the centre icon plus the DONE caption.
    // Corner checkmarks and tier dots looked like stray glyphs on every tile.

    UI::PopStyleColor(5);
    UI::PopStyleVar(2);
    return clicked;
}

void RenderDayGrid() {
    if (S_ShowTips) {
        string rules = "Tue: Pursuit rest | Premiere day: x2 pts";
        string countdown = EventCountdown();
        string info = countdown.Length > 0
            ? countdown + " | " + rules
            : "Dec 1 to " + tostring(DAY_COUNT) + " | " + rules;
        UI::PushFontSize(FS_LABEL);
        TextTone(TextMuted(), info);
        UI::PopFontSize();
        UI::Dummy(vec2(0, 2.0f * UiK()));
    }

    vec2 origin = UI::GetCursorPos();
    vec2 avail = UI::GetContentRegionAvail();
    const float spacing = GridGap();
    float minTileH = UI::MeasureString("00", null, FS_TITLE).y + 34.0f * UiK();
    float tileH = (avail.y - 4.0f * spacing) / 5.0f;
    if (tileH < minTileH) tileH = minTileH;
    if (tileH > 130.0f * UiK()) tileH = 130.0f * UiK();
    float tileW = (avail.x - 4.0f * spacing) / 5.0f;
    if (tileW < GridTileMinW()) tileW = GridTileMinW();
    if (tileW > 200.0f * UiK()) tileW = 200.0f * UiK();
    float gridW = 5.0f * tileW + 4.0f * spacing;
    float gridX = origin.x + (avail.x - gridW) * 0.5f;
    // Never push the first or fifth column outside the panel; a negative
    // centering offset would clip both edges instead of centering the grid.
    if (gridX < origin.x) gridX = origin.x;
    int today = CurrentEventDayUtc();

    for (int day = 1; day <= DAY_COUNT; day++) {
        int col = (day - 1) % 5;
        int row = (day - 1) / 5;
        UI::SetCursorPos(vec2(gridX + col * (tileW + spacing),
                              origin.y + row * (tileH + spacing)));

        // No day-colour tint on the tile itself: text is neutral, only the
        // snowflake glyph in the centre carries the day colour.
        bool lockedDay = !IsOffDay(day) && !DayUnlocked(day);
        vec4 textCol = (IsOffDay(day) || lockedDay) ? TextMuted() : TextMain();
        string statusLine = DayTileStatus(day, tileW);
        vec4 bg = (day == g_selectedDay) ? TileSelectedBg() : TileBg();
        int best = BestCp(day);
        int tier = CpTier(best);
        if (DrawCenteredDayTile(day, DayTileIcon(day), DayTileShort(day), statusLine,
                                bg, textCol, day == g_selectedDay,
                                day == today && today > 0, tier, tileW, tileH)) {
            g_selectedDay = day;
        }
        if (UI::IsItemHovered()) {
            string snowflakeLine = !SnowflakeRevealed(day)
                ? "Snowflake ??? | not revealed"
                : "Snowflake " + DayColourToken(day) + " | " + DayColourName(day);
            int reached = LastMilestone(best);
            string milestoneLine = MilestoneLabel(reached > 0 ? reached : MILESTONE_1_CP);
            UI::SetItemTooltip(snowflakeLine + "\n" +
            "Bounty: " + tostring(g_bountyCp[day - 1]) + " CP | " +
            Text::StripFormatCodes(g_bountyHolder[day - 1]) + "\n" +
            "Best: " + tostring(best) + " CP | " + CpTierLabel(tier) + "\n" +
            milestoneLine + "\n" +
            MilestoneSummary(best) + "\n" +
            DayHint(day));
        }
    }
    UI::SetCursorPos(vec2(origin.x, origin.y + 5.0f * tileH + 4.0f * spacing));
    UI::Dummy(vec2(0, 1));
}

string FitLabel(const string &in longLabel, const string &in shortLabel, float maxW) {
    vec2 ts = UI::MeasureString(longLabel, null, FS_BODY);
    if (ts.x + 20.0f * UiK() <= maxW) return longLabel;
    return shortLabel;
}

// Three steps: full text, short text, then a stub that always fits. The stub
// matters in a narrow window - a label wider than its button gets clipped by
// the window edge, which looks like the button itself was cut off.
string FitLabel3(const string &in full, const string &in short,
                 const string &in stub, float maxW) {
    if (UI::MeasureString(full, null, FS_BODY).x + 20.0f * UiK() <= maxW) return full;
    if (UI::MeasureString(short, null, FS_BODY).x + 20.0f * UiK() <= maxW) return short;
    return stub;
}

bool CenteredButton(const string &in label) {
    UI::PushFontSize(FS_BODY);
    float btnW = UI::MeasureString(label, null, FS_BODY).x + 20.0f * UiK();
    float avail = UI::GetContentRegionAvail().x;
    if (btnW < avail) {
        UI::SetCursorPosX(UI::GetCursorPos().x + (avail - btnW) * 0.5f);
    }
    bool clicked = GlassButton(label, vec2(btnW, 30.0f * UiK()));
    UI::PopFontSize();
    return clicked;
}

void DetailLine(const string &in label, const string &in value, vec4 valueCol) {
    UI::PushFontSize(FS_LABEL);
    TextTone(TextMuted(), label);
    UI::PopFontSize();
    UI::PushFontSize(FS_BODY);
    TextToneWrapped(valueCol, value);
    UI::PopFontSize();
}

// One source for the status colour used by the details pane and the day bar.
// Same precedence as DayStatusText(): locked -> completed -> rest -> premiere.
vec4 DayStatusColour(int day) {
    bool locked = !IsOffDay(day) && !DayUnlocked(day);
    if (locked) return TextMuted();
    if (IsOffDay(day)) return Purple();
    if (DayDone(day)) return Emerald();
    if (IsPremiereDay(day)) return Gold();
    if (!DayPlayableNow(day)) return TextMuted();
    return Emerald();
}

// One source for the status line used by the details pane and the day bar.
string DayStatusText(int day) {
    bool locked = !IsOffDay(day) && !DayUnlocked(day);
    string status = "Available";
    if (locked) {
        status = "Locked until Dec " + tostring(day);
    } else if (DayDone(day)) {
        status = "Completed";
    } else if (IsOffDay(day)) {
        // The tile and the details card already say "rest day". Repeating it
        // under the day title only crowds the row.
        status = "";
    } else if (IsPremiereDay(day)) {
        status = "Premiere | double points";
    } else if (!DayPlayableNow(day)) {
        status = "Waiting for the event";
    }
    int detectedDay = DetectGoalHuntDay();
    if (!IsOffDay(day) && detectedDay > 0) {
        status += " | map #" + tostring(detectedDay);
    }
    return status;
}

void RenderDayDetails() {
    int day = g_selectedDay;
    if (day < 1 || day > DAY_COUNT) day = 1;

    bool locked = !IsOffDay(day) && !DayUnlocked(day);

    UI::PushFontSize(FS_TITLE);
    TextTone(TextMain(), "DAY " + tostring(day) + " | " + DayTitle(day));
    UI::PopFontSize();
    vec4 statusCol = DayStatusColour(day);
    string status = DayStatusText(day);
    if (status.Length > 0) {
        UI::PushFontSize(FS_BODY);
        TextTone(statusCol, status);
        UI::PopFontSize();
    }

    int best = BestCp(day);
    int tier = CpTier(best);
    int reached = LastMilestone(best);
    int shownMilestone = reached > 0 ? reached : MILESTONE_1_CP;
    DetailLine("DAY COLOUR", SnowflakeRevealed(day)
        ? DayColourName(day) + (IsOffDay(day) ? " | rest night" : "")
        : "Not revealed", DayColour(day));
    DetailLine("MINERAL", MilestoneMineralFor(shownMilestone) + " | " +
               MilestoneColourName(shownMilestone), MilestoneColour(shownMilestone));
    if (IsOffDay(day)) {
        DetailLine("PURSUIT BONUS", PursuitBonusOpen()
            ? "Open now | closes 03:00 CET (02:00 UTC)"
            : "20:00-03:00 CET (19:00-02:00 UTC)", Purple());
        DetailLine("STREAK", "Protected | no race tonight", Emerald());
    } else {
        DetailLine("BOUNTY", tostring(g_bountyCp[day - 1]) + " CP | " +
                   Text::StripFormatCodes(g_bountyHolder[day - 1]), Gold());
        DetailLine("GOAL", "Catch " + tostring(GOAL_CP) + " CP in one run | best " +
                   tostring(best) + " CP", TextMain());
        DetailLine("RUN TIER", CpTierLabel(tier) + " | bronze " + tostring(GOAL_CP) +
                   " CP | silver " + tostring(SilverTierCp()) +
                   " CP | gold " + tostring(GoldTierCp()) + " CP", CpTierColour(tier));
        DetailLine("MILESTONE", MilestoneLabel(shownMilestone) + " | " + MilestoneText(best),
                   MilestoneColour(shownMilestone));
    }
    if (locked) {
        UI::TextDisabled("This gift opens on December " + tostring(day) + ".");
    } else if (!IsOffDay(day)) {
        UI::TextWrapped(DayHint(day));
    }
}

void RenderDayAction(int day) {
    const float rowH = 38.0f * UiK();
    bool locked = !IsOffDay(day) && !DayUnlocked(day);
    float maxW = UI::GetContentRegionAvail().x;

    if (locked || IsOffDay(day)) {
        UI::BeginDisabled(true);
        UI::PushStyleVar(UI::StyleVar::FrameRounding, ROUND_FRAME);
        UI::PushStyleVar(UI::StyleVar::FrameBorderSize, 1.0f);
        UI::PushStyleColor(UI::Col::Border, g_palette.tileEdge);
        UI::PushStyleColor(UI::Col::Button, DisabledActionBg());
        UI::PushStyleColor(UI::Col::Text, TextMuted());
        if (locked) {
            UI::Button(FitLabel("AVAILABLE DEC " + tostring(day),
                                "OPENS DEC " + tostring(day), maxW), vec2(-1, rowH));
        } else {
            UI::Button(FitLabel("Next hunt: Dec " + tostring(NextGoalHuntDay(day)),
                                "Hunt: Dec " + tostring(NextGoalHuntDay(day)), maxW), vec2(-1, rowH));
            UI::SetItemTooltip("No race tonight | next Goal Hunt: Dec " +
                               tostring(NextGoalHuntDay(day)));
        }
        UI::PopStyleColor(3);
        UI::PopStyleVar(2);
        UI::EndDisabled();
        return;
    }

    string action = S_TestMode ? "SUBMIT TEST (12)" : "OPEN DAY " + tostring(day);
    string actionShort = S_TestMode ? "TEST (12)" : "OPEN " + tostring(day);
    if (GlassButton(FitLabel(action, actionShort, maxW), vec2(-1, rowH))) {
        if (S_TestMode) {
            RequestCpSubmit(day, 12);
            g_status = "Test CP submitted for day " + tostring(day) + ".";
        } else {
            g_status = "Join #" + tostring(day) + " Goal Hunt on the event server. Checkpoints are counted automatically.";
        }
    }
    UI::SetItemTooltip("Join #" + tostring(day) + " Goal Hunt | reach " + tostring(GOAL_CP) +
                       " CP in one run to complete this day.");
}

void RenderDayBar(int day) {
    bool locked = !IsOffDay(day) && !DayUnlocked(day);
    vec4 statusCol = DayStatusColour(day);
    string status = DayStatusText(day);

    vec2 rowStart = UI::GetCursorPos();
    float contentW = UI::GetContentRegionAvail().x;
    float rowH = 30.0f * UiK();
    float gap = 10.0f * UiK();

    // The day title keeps its space; the action takes the rest, up to 70%.
    // A right inset keeps the button off the border instead of being clipped.
    string dayTitle = "DAY " + tostring(day) + " | " + DayTitle(day);
    float titleMeasure = UI::MeasureString(dayTitle, null, FS_BODY).x;
    float minTitleW = titleMeasure + gap;
    if (minTitleW > contentW * 0.55f) minTitleW = contentW * 0.55f;
    float maxBtnW = contentW - minTitleW - gap;
    if (maxBtnW > contentW * 0.70f) maxBtnW = contentW * 0.70f;
    if (maxBtnW < 110.0f * UiK()) maxBtnW = 110.0f * UiK();

    string label;
    if (locked) {
        label = FitLabel3("AVAILABLE DEC " + tostring(day), "OPENS DEC " + tostring(day),
                          "LOCKED", maxBtnW);
    } else if (IsOffDay(day)) {
        label = FitLabel3("Next hunt: Dec " + tostring(NextGoalHuntDay(day)),
                          "Hunt: Dec " + tostring(NextGoalHuntDay(day)), "NEXT", maxBtnW);
    } else {
        label = FitLabel3(S_TestMode ? "SUBMIT TEST (12)" : "OPEN DAY " + tostring(day),
                          S_TestMode ? "TEST (12)" : "OPEN " + tostring(day),
                          S_TestMode ? "TEST" : "OPEN", maxBtnW);
    }
    float btnW = UI::MeasureString(label, null, FS_BODY).x + 20.0f * UiK();
    if (btnW > maxBtnW) btnW = maxBtnW;
    if (btnW < 90.0f * UiK()) btnW = 90.0f * UiK();

    float leftAvail = contentW - btnW - 2.0f * gap;
    float statusW = status.Length > 0
        ? UI::MeasureString(status, null, FS_LABEL).x + gap : 0.0f;
    UI::PushFontSize(FS_BODY);
    TextTone(TextMain(), dayTitle);
    UI::PopFontSize();
    if (status.Length > 0 && titleMeasure + statusW <= leftAvail) {
        // A pill, not stray text: the state word sits in a tinted capsule that
        // matches its colour, so it reads as a badge next to the day title.
        UI::SameLine(0, gap);
        UI::PushFontSize(FS_LABEL);
        vec2 sp = UI::GetCursorScreenPos();
        vec2 ss = UI::MeasureString(status, null, FS_LABEL);
        float pillW = ss.x + 12.0f * UiK();
        float pillH = ss.y + 4.0f * UiK();
        UI::GetWindowDrawList().AddRectFilled(
            vec4(sp.x, sp.y - 1.0f * UiK(), pillW, pillH),
            vec4(statusCol.x * 0.18f, statusCol.y * 0.18f, statusCol.z * 0.18f, 0.90f),
            3.0f * UiK());
        UI::GetWindowDrawList().AddText(vec2(sp.x + 6.0f * UiK(), sp.y),
                                        statusCol, status, null, FS_LABEL);
        UI::Dummy(vec2(pillW, ss.y));
        UI::PopFontSize();
    } else if (status.Length > 0) {
        UI::SetItemTooltip(status);
    }

    // The button frame is taller than the text, so lift it: its label then
    // centres on the "DAY N | ..." line instead of sitting near the row bottom.
    float btnX = rowStart.x + contentW - btnW - 6.0f * UiK();
    if (btnX < rowStart.x) btnX = rowStart.x;
    float btnY = rowStart.y - 8.0f * UiK();
    if (btnY < 0.0f) btnY = 0.0f;
    UI::SetCursorPos(vec2(btnX, btnY));

    bool clicked = false;
    UI::PushFontSize(FS_BODY);
    if (locked || IsOffDay(day)) {
        UI::BeginDisabled(true);
        UI::PushStyleVar(UI::StyleVar::FrameRounding, ROUND_FRAME);
        UI::PushStyleVar(UI::StyleVar::FrameBorderSize, 1.0f);
        UI::PushStyleColor(UI::Col::Border, g_palette.tileEdge);
        UI::PushStyleColor(UI::Col::Button, DisabledActionBg());
        UI::PushStyleColor(UI::Col::Text, TextMuted());
        UI::Button(label, vec2(btnW, rowH));
        if (!locked) {
            UI::SetItemTooltip("No race tonight | next Goal Hunt: Dec " +
                               tostring(NextGoalHuntDay(day)));
        }
        UI::PopStyleColor(3);
        UI::PopStyleVar(2);
        UI::EndDisabled();
    } else {
        clicked = GlassButton(label, vec2(btnW, rowH));
    }
    UI::PopFontSize();
    if (locked || IsOffDay(day)) return;

    if (clicked) {
        if (S_TestMode) {
            RequestCpSubmit(day, 12);
            g_status = "Test CP submitted for day " + tostring(day) + ".";
        } else {
            g_status = "Join #" + tostring(day) + " Goal Hunt on the event server | CP count automatically.";
        }
    }
    UI::SetItemTooltip("Join #" + tostring(day) + " Goal Hunt | reach " + tostring(GOAL_CP) +
                       " CP in one run to complete this day.");
}

// ---------------------------------------------------------------------------
// Workspace panes
// ---------------------------------------------------------------------------
void RenderCalendarGrid(float w, float hReserve) {
    UI::PushStyleColor(UI::Col::ChildBg, g_palette.containerBg);
    UI::PushStyleVar(UI::StyleVar::WindowPadding, vec2(6.0f * UiK(), 6.0f * UiK()));
    UI::PushStyleVar(UI::StyleVar::ItemSpacing, vec2(6.0f * UiK(), 4.0f * UiK()));
    UI::PushStyleVar(UI::StyleVar::ScrollbarSize, 0.0f);
    int gridFlags = UI::WindowFlags::NoScrollbar | UI::WindowFlags::NoScrollWithMouse;
    if (UI::BeginChild("##goaladventCalendarGrid", vec2(w, hReserve), UI::ChildFlags::None, gridFlags)) {
        DrawSectionHeader("ADVENT CALENDAR",
                          SeasonLabel() + " | OPENED | " +
                          tostring(OpenedCount()) + " / " + tostring(DAY_COUNT));
        UI::SetItemTooltip("REST = Pursuit night | FINAL = day " + tostring(DAY_COUNT) +
                           " finale | DONE = completed | gray snowflake = not revealed");
        RenderDayGrid();
    }
    UI::EndChild();
    UI::PopStyleVar(3);
    UI::PopStyleColor();
}

void RenderCalendarTab() {
    int day = g_selectedDay;
    if (day < 1 || day > DAY_COUNT) day = 1;

    if (!S_ShowDayDetails) {
        RenderCalendarGrid(0, -48.0f * UiK());
        // Room for the action button to sit on the title line, not below it.
        UI::Dummy(vec2(0, 12.0f * UiK()));
        RenderDayBar(day);
        return;
    }

    float width = UI::GetContentRegionAvail().x;
    float leftW = width * 0.68f;
    float rightW = width - leftW - 8.0f * UiK();
    RenderCalendarGrid(leftW, 0);
    UI::SameLine(0, 8.0f * UiK());
    UI::PushStyleColor(UI::Col::ChildBg, g_palette.containerBg);
    UI::PushStyleVar(UI::StyleVar::WindowPadding, vec2(8.0f * UiK(), 6.0f * UiK()));
    UI::PushStyleVar(UI::StyleVar::ItemSpacing, vec2(10.0f * UiK(), 6.0f * UiK()));
    if (UI::BeginChild("##goaladventDayDetailsCard", vec2(rightW, 0), UI::ChildFlags::None)) {
        DrawSectionHeader("DAY DETAILS");
        UI::PushStyleColor(UI::Col::ChildBg, g_palette.containerBg);
        UI::PushStyleVar(UI::StyleVar::ScrollbarSize, 6.0f * UiK());
        if (UI::BeginChild("##goaladventDayDetailsBody", vec2(0, -46.0f * UiK()),
                           UI::ChildFlags::None, UI::WindowFlags::None)) {
            RenderDayDetails();
        }
        UI::EndChild();
        UI::PopStyleVar();
        UI::PopStyleColor();
        RenderDayAction(day);
    }
    UI::EndChild();
    UI::PopStyleVar(2);
    UI::PopStyleColor();
}

// ManiaPlanet nicknames carry inline colour codes ($fff, $48b, $z, ...).
bool MpIsHexTriplet(const string &in s) {
    if (s.Length != 3) return false;
    for (int i = 0; i < 3; i++) {
        string c = s.SubStr(i, 1);
        if (!(c == "0" || c == "1" || c == "2" || c == "3" || c == "4" ||
              c == "5" || c == "6" || c == "7" || c == "8" || c == "9" ||
              c == "a" || c == "b" || c == "c" || c == "d" || c == "e" || c == "f" ||
              c == "A" || c == "B" || c == "C" || c == "D" || c == "E" || c == "F")) return false;
    }
    return true;
}

int MpHexDigit(const string &in s, int index) {
    string c = s.SubStr(index, 1).ToLower();
    if (c == "0") return 0;
    if (c == "1") return 1;
    if (c == "2") return 2;
    if (c == "3") return 3;
    if (c == "4") return 4;
    if (c == "5") return 5;
    if (c == "6") return 6;
    if (c == "7") return 7;
    if (c == "8") return 8;
    if (c == "9") return 9;
    if (c == "a") return 10;
    if (c == "b") return 11;
    if (c == "c") return 12;
    if (c == "d") return 13;
    if (c == "e") return 14;
    return 15;
}

vec4 MpColour(const string &in hex) {
    return vec4(float(MpHexDigit(hex, 0)) / 15.0f,
                float(MpHexDigit(hex, 1)) / 15.0f,
                float(MpHexDigit(hex, 2)) / 15.0f, 1.0f);
}

bool DrawMpSpan(const string &in text, const vec4 &in colour, bool first) {
    if (text.Length == 0) return first;
    if (!first) UI::SameLine(0, 0);
    UI::PushStyleColor(UI::Col::Text, colour);
    UI::Text(text);
    UI::PopStyleColor();
    return false;
}

void DrawMpName(const string &in raw, const vec4 &in fallback) {
    vec4 colour = fallback;
    bool first = true;
    int len = int(raw.Length);
    int i = 0;
    while (i < len) {
        if (raw.SubStr(i, 1) != "$") {
            int start = i;
            while (i < len && raw.SubStr(i, 1) != "$") i++;
            first = DrawMpSpan(raw.SubStr(start, i - start), colour, first);
            continue;
        }
        if (i + 1 < len && raw.SubStr(i + 1, 1) == "$") {
            first = DrawMpSpan("$", colour, first);
            i += 2;
            continue;
        }
        if (i + 3 < len && MpIsHexTriplet(raw.SubStr(i + 1, 3))) {
            colour = MpColour(raw.SubStr(i + 1, 3));
            i += 4;
            continue;
        }
        if (i + 1 < len) {
            string control = raw.SubStr(i + 1, 1).ToLower();
            if (control == "z") colour = fallback;
            i += 2;
            continue;
        }
        i++;
    }
}

bool FeedEventIsMine(const string &in line) {
    string me = Text::StripFormatCodes(LocalName()).Trim().ToLower();
    if (me.Length == 0) return false;
    string plain = Text::StripFormatCodes(line).ToLower();
    return plain.Contains(me);
}

vec4 FeedEventColour(const string &in line) {
    string plain = Text::StripFormatCodes(line).ToLower();
    if (plain.Contains("bounty") || plain.Contains("stole") || plain.Contains("record")) {
        return Gold();
    }
    if (plain.Contains("finished") || plain.Contains("completed") ||
        plain.Contains("reached") || plain.Contains("finale")) {
        return Emerald();
    }
    if (plain.Contains("pursuit") || plain.Contains("rest")) {
        return Purple();
    }
    return IceBlue();
}

// Fixed table column: the designed minimum, or the measured sample if it is
// wider. A hard-coded width clipped headers and values such as "BOUNTIES" or
// "000 CP | 50+", and the needed width changes with the UI scale.
float ColW(const string &in sample, float minPx) {
    float measured = UI::MeasureString(sample, null, FS_BODY).x + 16.0f * UiK();
    float floorW = minPx * UiK();
    return measured > floorW ? measured : floorW;
}

int MyBoardRank() {
    for (uint i = 0; i < g_boardNames.Length; i++) {
        bool hasId = i < g_boardAccountIds.Length && g_boardAccountIds[i].Length > 0;
        if (hasId ? (g_boardAccountIds[i] == AccountId())
                  : (g_boardNames[i] == LocalName())) return int(i) + 1;
    }
    return 0;
}

void RenderLeaderboardTab() {
    int rank = MyBoardRank();
    DrawSectionHeader("LEADERBOARD", "SEASON " + SeasonId() + " | " +
                      tostring(int(g_boardNames.Length)) + " players" +
                      (rank > 0 ? " | you #" + tostring(rank) : ""));
    if (g_boardNames.Length == 0) {
        UI::TextDisabled("No entries yet. They appear after the first submitted run.");
        UI::BeginDisabled(g_syncing);
        if (CenteredButton(Icons::Refresh + " Refresh")) SyncNow();
        UI::EndDisabled();
        return;
    }

    int flags = UI::TableFlags::RowBg | UI::TableFlags::PadOuterX |
                UI::TableFlags::ScrollY | UI::TableFlags::NoSavedSettings;
    UI::PushStyleColor(UI::Col::TableRowBg, TableRowTint());
    UI::PushStyleColor(UI::Col::TableRowBgAlt, TableRowAltTint());
    UI::PushFontSize(FS_BODY);
    // The table fills the remaining height of the content child and scrolls on
    // its own; the main window refuses the wheel, so without ScrollY the rows
    // below the window edge were unreachable.
    if (UI::BeginTable("##goaladventBoardTable", 4, flags, vec2(0, 0))) {
        UI::TableSetupColumn("#", UI::TableColumnFlags::WidthFixed, ColW("100", 36.0f));
        UI::TableSetupColumn("PLAYER", UI::TableColumnFlags::WidthStretch);
        UI::TableSetupColumn("POINTS", UI::TableColumnFlags::WidthFixed, ColW("POINTS", 84.0f));
        UI::TableSetupColumn("BOUNTIES", UI::TableColumnFlags::WidthFixed, ColW("BOUNTIES", 88.0f));
        UI::TableSetupScrollFreeze(0, 1);
        UI::TableHeadersRow();
        // Only the visible rows are drawn: DrawMpName parses the nickname
        // character by character, so a few hundred players were real work.
        UI::ListClipper clipper(int(g_boardNames.Length));
        while (clipper.Step()) {
            for (int r = clipper.DisplayStart; r < clipper.DisplayEnd; r++) {
                uint i = uint(r);
                UI::TableNextRow();
                bool mine = i < g_boardAccountIds.Length && g_boardAccountIds[i] == AccountId();
                if (!mine && g_boardNames[i] == LocalName() &&
                    (i >= g_boardAccountIds.Length || g_boardAccountIds[i].Length == 0)) {
                    mine = true;
                }
                if (mine) {
                    UI::TableSetBgColor(UI::TableBgTarget::RowBg0, Tone(Navy()));
                    UI::TableSetBgColor(UI::TableBgTarget::RowBg1, Tone(Navy()));
                }
                // The podium is marked by the rank colour and the medal tint of
                // the number only: a full gold/silver/bronze row competed with
                // the players' own nickname colours and made the table noisy.
                UI::TableSetColumnIndex(0);
                if (i < 3) TextTone(i == 0 ? Gold() : (i == 1 ? Silver() : Bronze()), tostring(int(i) + 1));
                else if (mine) TextTone(IceBlue(), tostring(int(i) + 1));
                else TextTone(TextMuted(), tostring(int(i) + 1));
                UI::TableSetColumnIndex(1);
                DrawMpName(g_boardNames[i], mine ? Gold() : TextMain());
                if (mine) {
                    UI::SameLine(0, 6);
                    TextTone(TextMuted(), "(you)");
                }
                UI::SetItemTooltip(Text::StripFormatCodes(g_boardNames[i]));
                UI::TableSetColumnIndex(2);
                TextTone(Gold(), tostring(g_boardPoints[i]));
                UI::TableSetColumnIndex(3);
                UI::Text(tostring(g_boardBounties[i]));
            }
        }
        UI::EndTable();
    }
    UI::PopFontSize();
    UI::PopStyleColor(2);
}

void RenderFeedTab() {
    if (g_liveFeed.Length == 0) {
        UI::TextDisabled("Nothing here yet | complete a day or take a bounty.");
        UI::BeginDisabled(g_syncing);
        if (CenteredButton(Icons::Refresh + " Refresh")) SyncNow();
        UI::EndDisabled();
        return;
    }

    int flags = UI::TableFlags::RowBg | UI::TableFlags::PadOuterX |
                UI::TableFlags::ScrollY | UI::TableFlags::NoSavedSettings;
    UI::PushStyleColor(UI::Col::TableRowBg, TableRowTint());
    UI::PushStyleColor(UI::Col::TableRowBgAlt, TableRowAltTint());
    UI::PushFontSize(FS_BODY);
    if (UI::BeginTable("##goaladventFeedTable", 2, flags, vec2(0, 0))) {
        UI::TableSetupColumn("#", UI::TableColumnFlags::WidthFixed, ColW("100", 36.0f));
        UI::TableSetupColumn("EVENT", UI::TableColumnFlags::WidthStretch);
        UI::TableSetupScrollFreeze(0, 1);
        UI::TableHeadersRow();
        UI::ListClipper feedClipper(int(g_liveFeed.Length));
        while (feedClipper.Step()) {
            for (int r = feedClipper.DisplayStart; r < feedClipper.DisplayEnd; r++) {
                uint i = uint(r);
                UI::TableNextRow();
                bool mine = FeedEventIsMine(g_liveFeed[i]);
                vec4 evCol = FeedEventColour(g_liveFeed[i]);

                // Same visual language as the leaderboard: Navy for your own rows,
                // a subtle podium-like tint for the three newest events.
                if (mine) {
                    UI::TableSetBgColor(UI::TableBgTarget::RowBg0, Tone(Navy()));
                    UI::TableSetBgColor(UI::TableBgTarget::RowBg1, Tone(Navy()));
                } else if (i < 3) {
                    vec4 rowTint = (i == 0 && evCol.x == IceBlue().x) ? Gold() : evCol;
                    if (i == 1 && rowTint.x == Gold().x && rowTint.y == Gold().y) rowTint = Silver();
                    UI::TableSetBgColor(UI::TableBgTarget::RowBg0, Tone(rowTint));
                    UI::TableSetBgColor(UI::TableBgTarget::RowBg1, Tone(rowTint));
                }

                UI::TableSetColumnIndex(0);
                TextTone(mine ? IceBlue() : evCol, tostring(int(i) + 1));
                UI::TableSetColumnIndex(1);
                DrawMpName(g_liveFeed[i], mine ? Gold() : TextMain());
                if (mine) {
                    UI::SameLine(0, 6);
                    TextTone(TextMuted(), "(you)");
                }
                UI::SetItemTooltip(Text::StripFormatCodes(g_liveFeed[i]));
            }
        }
        UI::EndTable();
    }
    UI::PopFontSize();
    UI::PopStyleColor(2);
}


// Display-only decoration for the starter record at DEFAULT_BOUNTY_CP. The
// bot label is "MoonBot | HEX", derived from stable data (day and colour
// index), never from a mutable nickname. Identity stays with holder_id.
string BountyBotTag(int day) {
    string hex = "0123456789ABCDEF";
    int idx = DayColourIndex(day);
    int seed = (day * 37 + idx * 17) % 4096;
    string tag = "";
    tag += hex.SubStr((seed / 256) % 16, 1);
    tag += hex.SubStr((seed / 16) % 16, 1);
    tag += hex.SubStr(seed % 16, 1);
    return tag;
}

bool BountyIsStarter(int day) {
    if (day < 1 || day > DAY_COUNT) return false;
    int idx = day - 1;
    if (g_bountyCp[idx] > DEFAULT_BOUNTY_CP) return false;
    string holderId = g_bountyHolderId[idx];
    if (holderId == BOT_HOLDER_ID) return true;
    if (holderId.Length > 0) return false;
    return Text::StripFormatCodes(g_bountyHolder[idx]).Trim() == "MoonBot" ||
           Text::StripFormatCodes(g_bountyHolder[idx]).Trim() == "Moon bot";
}

void RenderBountyTab() {
    DrawSectionHeader("BOUNTY BOARD");
    UI::TextDisabled("Each day keeps its own record. Beat the holder's CP to steal it (+" +
                     tostring(BOUNTY_POINTS) + " pts once per day).");
    UI::Dummy(vec2(0, 4));

    // Measure before BeginTable: inside a table the content region is a cell.
    float availW = UI::GetContentRegionAvail().x;
    float holderW = Math::Clamp(availW * 0.30f, 128.0f * UiK(), 220.0f * UiK());

    int flags = UI::TableFlags::RowBg | UI::TableFlags::PadOuterX |
                UI::TableFlags::ScrollY | UI::TableFlags::NoSavedSettings;
    UI::PushStyleColor(UI::Col::TableRowBg, TableRowTint());
    UI::PushStyleColor(UI::Col::TableRowBgAlt, TableRowAltTint());
    UI::PushFontSize(FS_BODY);
    if (UI::BeginTable("##goaladventBountyTable", 4, flags, vec2(0, 0))) {
        UI::TableSetupColumn("DAY", UI::TableColumnFlags::WidthFixed, ColW("DAY 25", 68.0f));
        UI::TableSetupColumn("MAP", UI::TableColumnFlags::WidthStretch);
        UI::TableSetupColumn("RECORD", UI::TableColumnFlags::WidthFixed, ColW("000 CP | 50+", 80.0f));
        UI::TableSetupColumn("HOLDER", UI::TableColumnFlags::WidthFixed, holderW);
        UI::TableHeadersRow();
        for (int day = 1; day <= DAY_COUNT; day++) {
            UI::TableNextRow();
            if (day == g_selectedDay) {
                UI::TableSetBgColor(UI::TableBgTarget::RowBg0, Tone(Gold()));
                UI::TableSetBgColor(UI::TableBgTarget::RowBg1, Tone(Gold()));
            }
            UI::TableSetColumnIndex(0);
            TextTone(IsOffDay(day) ? Purple() : (DayDone(day) ? Emerald() : TextMain()),
                     "DAY " + tostring(day));
            UI::TableSetColumnIndex(1);
            // The MAP column shows the day's name, never the raw map name.
            // A snowflake in that day's colour reveals the colour day by day.
            TextTone(DayColour(day), Icons::SnowflakeO);
            UI::SameLine(0, 6.0f * UiK());
            string dayTitle = IsOffDay(day) ? "Pursuit night" : DayTitle(day);
            if (IsOffDay(day)) UI::TextDisabled(dayTitle);
            else TextTone(TextMain(), dayTitle);
            string snowLine = SnowflakeRevealed(day)
                ? "Snowflake " + DayColourToken(day) + " | " + DayColourName(day)
                : "Snowflake ??? | not revealed";
            UI::SetItemTooltip(dayTitle + "\n" + snowLine +
                               (IsOffDay(day) ? " | no Goal Hunt today." : ""));
            int bountyCp = g_bountyCp[day - 1];
            bool starter = BountyIsStarter(day);
            string botTag = starter ? BountyBotTag(day) : "";
            string cpText = tostring(bountyCp) + " CP" +
                            (bountyCp >= MILESTONE_50_CP ? " | 50+" : "");
            UI::TableSetColumnIndex(2);
            TextTone(Gold(), cpText);
            UI::TableSetColumnIndex(3);
            // The server owns the account id; a nickname can be spoofed or
            // changed. Older rows without an id fall back to the name.
            string holderId = g_bountyHolderId[day - 1];
            bool mine = holderId.Length > 0 ? holderId == AccountId()
                                            : g_bountyHolder[day - 1] == LocalName();
            if (starter) {
                TextTone(TextMuted(), "MoonBot | " + botTag);
                UI::SetItemTooltip("Starter record | " + tostring(bountyCp) + " CP | bot " + botTag);
            } else {
                if (mine) TextTone(DayColour(day), "you");
                else DrawMpName(g_bountyHolder[day - 1], DayColour(day));
                UI::SetItemTooltip("Holder: " + Text::StripFormatCodes(g_bountyHolder[day - 1]) +
                                   " | " + tostring(bountyCp) + " CP" +
                                   (bountyCp >= MILESTONE_50_CP ? " | 50+ reached" : ""));
            }
        }
        UI::EndTable();
    }
    UI::PopFontSize();
    UI::PopStyleColor(2);
}

// ---------------------------------------------------------------------------
// Workspace & Dashboard (no footer, full height, glass buttons)
// ---------------------------------------------------------------------------
float FooterHeight() { return 30.0f * UiK(); }

string Ellipsize(const string &in s, float maxW) {
    if (UI::MeasureString(s, null, FS_LABEL).x <= maxW) return s;
    int lo = 0, hi = int(s.Length);
    while (lo < hi) {
        int mid = (lo + hi + 1) / 2;
        if (UI::MeasureString(s.SubStr(0, mid) + "...", null, FS_LABEL).x <= maxW) lo = mid;
        else hi = mid - 1;
    }
    return s.SubStr(0, lo) + "...";
}

void RenderFooter() {
    string text = g_syncing ? "Syncing with server..."
                            : (g_status.Length > 0 ? g_status : "Ready");
    // State dot: gold while a request runs, emerald after a good sync, crimson
    // after a failed one, muted when nothing has happened yet.
    vec4 dot = g_syncing ? Gold()
             : (g_lastSyncOk ? Emerald() : (g_lastSyncHttp > 0 ? Crimson() : TextMuted()));
    string right = tostring(int(g_boardNames.Length)) + " players | v" + PLUGIN_VERSION;

    UI::PushFontSize(FS_LABEL);
    vec2 start = UI::GetCursorScreenPos();
    float rowW = UI::GetContentRegionAvail().x;
    float textH = UI::MeasureString("X", null, FS_LABEL).y;
    float rightW = UI::MeasureString(right, null, FS_LABEL).x;
    bool showRight = rowW > rightW + 200.0f * UiK();

    UI::GetWindowDrawList().AddCircleFilled(
        vec2(start.x + 4.0f * UiK(), start.y + textH * 0.5f),
        3.0f * UiK(), dot);
    UI::Dummy(vec2(14.0f * UiK(), textH));
    UI::SameLine(0, 0);

    float textW = rowW - (showRight ? rightW + 18.0f * UiK() : 0.0f) - 14.0f * UiK();
    TextTone(g_syncing ? Gold() : TextMuted(), Ellipsize(text, textW));
    if (UI::IsItemHovered()) UI::SetItemTooltip(text);

    if (showRight) {
        UI::GetWindowDrawList().AddText(
            vec2(start.x + rowW - rightW, start.y), TextMuted(), right, null, FS_LABEL);
    }
    UI::PopFontSize();
}

// RenderWorkspace draws the tab row and the tab content directly on the
// window surface. An opaque child background here read as a lighter band
// right under the title bar, cutting the title off from the rest of the
// window, so the workspace stays transparent and each pane paints its own
// surface.
void RenderWorkspace() {
    UI::PushStyleColor(UI::Col::ChildBg, vec4(0.0f, 0.0f, 0.0f, 0.0f));
    // Zero the workspace child padding: PushDashboardStyle() sets 14 px on
    // every child, which silently steals width from the tabs and the grid.
    UI::PushStyleVar(UI::StyleVar::WindowPadding, vec2(0.0f, 0.0f));
    UI::PushStyleVar(UI::StyleVar::ScrollbarSize, 0.0f);
    int wsFlags = UI::WindowFlags::NoScrollbar | UI::WindowFlags::NoScrollWithMouse;
    if (UI::BeginChild("##goaladventWorkspace", vec2(0, 0), UI::ChildFlags::None, wsFlags)) {
        string[] tabNames = TabNames();
        if (g_activeTab < 0 || g_activeTab >= int(tabNames.Length)) g_activeTab = 0;

        UI::PushFontSize(FS_BODY);
        UI::PushStyleVar(UI::StyleVar::FramePadding, vec2(10.0f * UiK(), 4.0f * UiK()));
        UI::PushStyleVar(UI::StyleVar::FrameRounding, ROUND_FRAME);
        UI::PushStyleVar(UI::StyleVar::FrameBorderSize, 1.0f);
        UI::PushStyleVar(UI::StyleVar::ItemSpacing, vec2(4.0f * UiK(), 8.0f * UiK()));

        float tabH = 30.0f * UiK();
        float syncW = SyncButtonWidth();
        float rowW = UI::GetContentRegionAvail().x;

        // Spread the spare width evenly across the four tabs, so the row fills
        // the window and the sync button lands exactly on the right edge.
        // A tab never shrinks below its measured label width.
        float needSum = 0.0f;
        for (int k = 0; k < int(tabNames.Length); k++) needSum += TabButtonWidth(tabNames[k]);
        float rowAvail = rowW - syncW - TabSyncGap() - 3.0f * TabGap() - 12.0f * UiK();
        float extra = Math::Max(0.0f, Math::Floor((rowAvail - needSum) / float(tabNames.Length)));

        for (int i = 0; i < int(tabNames.Length); i++) {
            if (i > 0) UI::SameLine(0, TabGap());
            bool active = (g_activeTab == i);
            // Standard tab look in every theme: the active tab uses the theme's
            // tab fill and tab text, inactive tabs stay flat and only light up
            // on hover. No tinted segmented fill and no accent bar.
            UI::PushStyleVar(UI::StyleVar::FrameBorderSize, 0.0f);
            UI::PushStyleColor(UI::Col::Button, active ? g_palette.tabActiveBg : vec4(0, 0, 0, 0));
            UI::PushStyleColor(UI::Col::ButtonHovered, g_palette.tabHoverBg);
            UI::PushStyleColor(UI::Col::ButtonActive, g_palette.tabHoverBg);
            UI::PushStyleColor(UI::Col::Text, active ? g_palette.tabActiveText : TextMuted());
            float tw = TabButtonWidth(tabNames[i]) + extra;
            if (UI::Button(tabNames[i] + "##tab" + tostring(i), vec2(tw, tabH))) {
                g_activeTab = i;
            }
            UI::PopStyleColor(4);
            UI::PopStyleVar();
        }

        // No hairline under the tab row: the user reads it as an unwanted
        // accent strip under the menu. The tabs are separated by spacing only.

        // Glass sync pill on the right, in the same tab row. A word beats an
        // icon here: the circular arrow at 28 px read as a stray glyph.
        float availRight = UI::GetContentRegionAvail().x;
        if (availRight >= syncW + TabSyncGap()) {
            UI::SameLine(0, TabSyncGap());
            UI::BeginDisabled(g_syncing);
            UI::PushStyleVar(UI::StyleVar::FrameBorderSize, 1.0f);
            UI::PushStyleColor(UI::Col::Border, g_syncing ? g_palette.tileEdge : IceBlue());
            UI::PushStyleColor(UI::Col::Button, g_palette.tabBg);
            UI::PushStyleColor(UI::Col::ButtonHovered, g_palette.tabHoverBg);
            UI::PushStyleColor(UI::Col::ButtonActive, g_palette.tabHoverBg);
            UI::PushStyleColor(UI::Col::Text, g_syncing ? TextMuted() : TextMain());
            if (UI::Button((g_syncing ? "..." : "SYNC") + "##topSync", vec2(syncW, tabH))) {
                SyncNow();
            }
            UI::PopStyleColor(5);
            UI::PopStyleVar();
            UI::SetItemTooltip(g_syncing ? "Syncing with the event server..."
                                         : "Sync with the event server now");
            UI::EndDisabled();
        }

        UI::PopStyleVar(4);
        UI::PopFontSize();

        UI::Dummy(vec2(0, 4.0f * UiK()));
        // The content child scrolls with the wheel (the bar stays hidden), so a
        // small window can still reach the whole calendar instead of clipping it.
        int contentFlags = UI::WindowFlags::NoScrollbar;
        if (UI::BeginChild("##goaladventContent", vec2(0, -FooterHeight()),
                           UI::ChildFlags::None, contentFlags)) {
            if (g_activeTab == 0) RenderCalendarTab();
            else if (g_activeTab == 1) RenderLeaderboardTab();
            else if (g_activeTab == 2) RenderFeedTab();
            else if (g_activeTab == 3) RenderBountyTab();
        }
        UI::EndChild();
        RenderFooter();
    }
    UI::EndChild();
    UI::PopStyleVar(2);
    UI::PopStyleColor();
}

// Resolved background image: the custom path wins, then the bundled preset.
// The preset is a path relative to the plugin folder - that is what the
// texture loader resolves (the same convention other plugins use for their
// bundled assets). A custom path is passed through unchanged: absolute paths
// work, and a relative one is resolved against the plugin folder too.
string PresetImagePath() {
    if (S_BackgroundPreset == EBackgroundPreset::Clouds) return "assets/backgrounds/background-1.png";
    if (S_BackgroundPreset == EBackgroundPreset::Snow) return "assets/backgrounds/background-2.png";
    if (S_BackgroundPreset == EBackgroundPreset::Glow) return "assets/backgrounds/background-3.png";
    return "";
}

string BackgroundImagePath() {
    if (S_BackgroundImage.Length > 0) {
        string p = S_BackgroundImage;
        // A bare file name means one of the bundled backgrounds, so typing
        // "background-1.png" just works; anything with a separator is a real
        // path and is passed to the loader unchanged.
        if (p.IndexOf("/") < 0 && p.IndexOf("\\") < 0) return "assets/backgrounds/" + p;
        return p;
    }
    return PresetImagePath();
}

// Optional image behind the windows. A plugin can never blur the live game
// scene, so a pre-blurred picture is the only way to get that look. The
// texture is loaded once per path and drawn cover-fit, centred, on the
// background list (behind every window).
void DrawBackgroundImage() {
    string bgPath = BackgroundImagePath();
    if (bgPath.Length == 0) return;
    if (bgPath != g_bgTexturePath) {
        // Remember what was requested, not what was loaded: a broken custom
        // path falls back to the preset without retrying the load every frame.
        string wanted = bgPath;
        @g_bgTexture = UI::LoadTexture(bgPath);
        // A broken custom path must not hide the bundled preset.
        if (g_bgTexture is null) {
            string preset = PresetImagePath();
            if (preset.Length > 0 && preset != bgPath) {
                bgPath = preset;
                @g_bgTexture = UI::LoadTexture(bgPath);
            }
        }
        g_bgTexturePath = wanted;
        if (S_Debug) {
            string info = g_bgTexture is null
                ? "failed to load"
                : (tostring(int(g_bgTexture.GetSize().x)) + "x" +
                   tostring(int(g_bgTexture.GetSize().y)));
            print("[goaladvent][DBG] background image: '" + bgPath +
                  "' preset=" + tostring(int(S_BackgroundPreset)) +
                  " custom='" + S_BackgroundImage + "' | " + info);
        }
    }
    if (g_bgTexture is null) return;
    vec2 screen = vec2(float(Display::GetWidth()), float(Display::GetHeight()));
    if (screen.x <= 0 || screen.y <= 0) return;
    vec2 tex = g_bgTexture.GetSize();
    if (tex.x <= 0 || tex.y <= 0) return;
    float fit = Math::Max(screen.x / tex.x, screen.y / tex.y);
    vec2 size = tex * fit;
    vec2 pos = (screen - size) * 0.5f;
    UI::GetBackgroundDrawList().AddImage(g_bgTexture, pos, size);
}

// --- snow bokeh overlay ----------------------------------------------------
// Soft falling snow drawn inside the dashboard window, under the UI items.
// Ported from a Dear ImGui C++ snippet: every flake is three concentric
// translucent circles, which reads as out-of-focus bokeh without a shader.
// The colour stays a cool neutral grey so text and buttons stay readable.
class SnowFlake {
    float x;          // 0..1 of the window width
    float y;          // 0..1 of the window height
    float radius;     // bokeh radius
    float speed;      // fall speed per second
    float swayFreq;   // side sway frequency
    float swayAmp;    // side sway amplitude
    float phase;      // sway phase offset
    float alpha;      // base opacity
}

array<SnowFlake@> g_snowFlakes;
int64 g_snowLastMs = 0;

void RenderSnowOverlay(int count, float globalAlpha) {
    if (count < 1) count = 1;
    // Rebuild when the configured amount changes (the setting is live).
    if (int(g_snowFlakes.Length) != count) {
        g_snowFlakes.Resize(0);
        for (int i = 0; i < count; i++) {
            SnowFlake@ f = SnowFlake();
            f.x        = Math::Rand(0.0f, 1.0f);
            f.y        = Math::Rand(0.0f, 1.0f);
            // Bigger flakes read as closer, so they also fall a bit faster.
            f.radius   = 2.0f + Math::Rand(0.0f, 1.0f) * 6.5f;
            f.speed    = 0.03f + (f.radius / 8.5f) * 0.08f;
            f.swayFreq = 1.0f + Math::Rand(0.0f, 1.0f) * 2.0f;
            f.swayAmp  = 0.005f + Math::Rand(0.0f, 1.0f) * 0.015f;
            f.phase    = Math::Rand(0.0f, 1.0f) * 6.28318f;
            f.alpha    = 0.25f + Math::Rand(0.0f, 1.0f) * 0.55f;
            g_snowFlakes.InsertLast(f);
        }
    }

    int64 nowMs = int64(Time::Now);
    float dt = g_snowLastMs == 0 ? 0.016f : float(nowMs - g_snowLastMs) / 1000.0f;
    if (dt < 0.0f) dt = 0.0f;
    if (dt > 0.1f) dt = 0.1f;   // a paused frame must not teleport the flakes
    g_snowLastMs = nowMs;

    UI::DrawList@ dl = UI::GetWindowDrawList();
    vec2 wp = UI::GetWindowPos();
    vec2 ws = UI::GetWindowSize();
    dl.PushClipRect(vec4(wp.x, wp.y, ws.x, ws.y), true);

    float tsec = float(nowMs) / 1000.0f;
    for (uint i = 0; i < g_snowFlakes.Length; i++) {
        SnowFlake@ f = g_snowFlakes[i];
        f.y += f.speed * dt;
        if (f.y > 1.05f) {
            f.y = -0.05f;
            f.x = Math::Rand(0.0f, 1.0f);
        }
        float cx = f.x + Math::Sin(tsec * f.swayFreq + f.phase) * f.swayAmp;
        vec2 center = vec2(wp.x + cx * ws.x, wp.y + f.y * ws.y);
        float a = f.alpha * globalAlpha;
        // Three layers fake the soft edge of a blurred circle.
        dl.AddCircleFilled(center, f.radius * 1.6f, vec4(0.86f, 0.88f, 0.90f, a * 0.20f), 16);
        dl.AddCircleFilled(center, f.radius * 1.1f, vec4(0.92f, 0.93f, 0.95f, a * 0.45f), 16);
        dl.AddCircleFilled(center, f.radius * 0.6f, vec4(0.96f, 0.97f, 0.98f, a * 0.80f), 12);
    }

    dl.PopClipRect();
}

void RenderDashboard() {
    ApplyUiScale();
    RefreshPalette();

    // Image first, dim on top of it: exactly the order a blurred backdrop with
    // a dark veil would have.
    if (g_showCalendar) DrawBackgroundImage();

    // One flat dim layer behind the window - the closest a plugin can get to a
    // blurred backdrop, because it never receives the rendered scene image.
    // Drawn on the background list, so it sits behind every window on screen
    // while the dashboard is open, not only behind this one.
    if (g_showCalendar && S_DimBackground && S_DimStrength > 0.001f) {
        float dimA = Math::Clamp(S_DimStrength, 0.0f, 0.8f);
        UI::GetBackgroundDrawList().AddRectFilled(
            vec4(0.0f, 0.0f, float(Display::GetWidth()), float(Display::GetHeight())),
            vec4(0.0f, 0.0f, 0.0f, dimA));
    }

    if (!g_selectedInit) {
        int t = CurrentEventDayUtc();
        if (t >= 1 && t <= DAY_COUNT) g_selectedDay = t;
        g_selectedInit = true;
    }

    // Resizable on every tab. The size only seeds the first layout (ImGui keeps
    // whatever the player picks afterwards), and the grid, the tables and the
    // details pane all derive their geometry from the content region.
    // The constraint is a window size, so add back every layer of padding
    // between the outer window and the drawn content: the window itself, the
    // workspace child (it inherits WindowPadding) and the calendar grid child.
    // WorkspaceMinWidth() takes the widest of the measured tab row, the 5x5
    // grid at its tile minimum and the 68% details column, so neither the last
    // tab nor the fifth calendar column is clipped at the minimum.
    // Generous floor: earlier estimates still clipped the tab row at the
    // window minimum, so keep a wide safety margin above the computed value.
    float minW = WorkspaceMinWidth() + WorkspacePadWidth() + WindowPadWidth() +
                 140.0f * UiK();
    float minH = (S_ShowDayDetails ? 460.0f : 400.0f) * UiK();

    // Hard floor: the window can never be shrunk below its designed size, so
    // the calendar, the day bar and the footer always fit without clipping.
    // The display clamp below still wins on screens smaller than the design.
    float designedW = (S_ShowDayDetails ? 920.0f : 800.0f) * UiK();
    float designedH = 620.0f * UiK();
    if (minW < designedW) minW = designedW;
    if (minH < designedH) minH = designedH;

    // Never let the window exceed the display: the size constraints also clamp
    // a window that was already saved at a larger size in a previous session.
    int sw = Display::GetWidth();
    int sh = Display::GetHeight();
    float maxW = sw > 0 ? float(sw) * 0.96f : 4000.0f;
    float maxH = sh > 0 ? float(sh) * 0.94f : 4000.0f;
    if (minW > maxW) minW = maxW;
    if (minH > maxH) minH = maxH;

    vec2 winSize = ComputeWindowSize();
    bool applyAlways = CustomWindowLocked();
    if (winSize.x < minW + 60.0f * UiK()) winSize.x = minW + 60.0f * UiK();
    if (winSize.y < minH) winSize.y = minH;
    if (winSize.x > maxW) winSize.x = maxW;
    if (winSize.y > maxH) winSize.y = maxH;
    UI::SetNextWindowSize(int(winSize.x), int(winSize.y),
                          applyAlways ? UI::Cond::Always : UI::Cond::FirstUseEver);
    UI::SetNextWindowSizeConstraints(int(minW), int(minH), int(maxW), int(maxH));
    if (CustomWindowLocked()) {
        float px = Math::Clamp(float(S_PosX), 0.0f, Math::Max(0.0f, float(sw) - winSize.x));
        float py = Math::Clamp(float(S_PosY), 0.0f, Math::Max(0.0f, float(sh) - winSize.y));
        UI::SetNextWindowPos(int(px), int(py), UI::Cond::Always);
    } else if (!g_windowSizeApplied) {
        UI::SetNextWindowPos(24, 40, UI::Cond::FirstUseEver);
        g_windowSizeApplied = true;
    }
    int winFlags = UI::WindowFlags::NoScrollbar |
                   UI::WindowFlags::NoScrollWithMouse |
                   UI::WindowFlags::NoCollapse;
    // Window background is painted DURING Begin(), so the palette must be
    // pushed before it - otherwise Galaxy glass opacity has no effect.
    PushDashboardStyle();
    // Flat title bar like Map Search and Moon Phase Calendar: no outline, no
    // collapse arrow, and the title band painted in the window colour so it
    // does not read as a separate darker strip. Exact integer FramePadding.y
    // during Begin() matches event-calendar-dev and avoids a 1px subpixel seam.
    vec2 prevFramePad = UI::GetStyleVarVec2(UI::StyleVar::FramePadding);
    UI::PushStyleVar(UI::StyleVar::FramePadding, vec2(prevFramePad.x, 4.0f));
    UI::PushStyleVar(UI::StyleVar::WindowBorderSize, 0.0f);
    UI::PushStyleColor(UI::Col::TitleBg, g_palette.windowBg);
    UI::PushStyleColor(UI::Col::TitleBgActive, g_palette.windowBg);
    UI::PushStyleColor(UI::Col::TitleBgCollapsed, g_palette.windowBg);
    // PushDashboardStyle() leaves Border at tileEdge, and the title bar painted
    // by Begin() uses it for its bottom edge - the bright line under the title.
    // Keep it transparent for the whole window, like Map Search's window
    // chrome: every control that needs an edge (tiles, action buttons, the
    // SYNC pill) pushes its own border colour. The pop has to come after End()
    // - Openplanet rejects a style pop while the window item is on top.
    UI::PushStyleColor(UI::Col::Border, vec4(0.0f, 0.0f, 0.0f, 0.0f));
    bool open = UI::Begin("GoalAdvent", g_showCalendar, winFlags);
    // One push/pop pair for the whole window, no early return: Openplanet has
    // to see the matching pop after End(), and the static QA counts the text.
    if (open) {
        UI::PushStyleVar(UI::StyleVar::FramePadding, prevFramePad);
        RenderSnowOverlay(S_SnowOverlay ? S_SnowCount : 0, S_SnowOpacity);
        RenderWorkspace();
        UI::PopStyleVar();
    }
    UI::End();
    UI::PopStyleColor(4);
    UI::PopStyleVar(2);
    PopDashboardStyle();
}

// ---------------------------------------------------------------------------
// Advent gift-opening animation
// ---------------------------------------------------------------------------
// ---------------------------------------------------------------------------
// Overlays
// ---------------------------------------------------------------------------
void RenderBanner() {
    ApplyUiScale();
    if (g_bannerTimer <= 0.0f || g_bannerText.Length == 0) return;
    int screenWidth = Display::GetWidth();
    UI::SetNextWindowPos(screenWidth / 2, 40, UI::Cond::Always, 0.5f, 0.0f);
    int flags = UI::WindowFlags::NoTitleBar | UI::WindowFlags::NoResize |
                UI::WindowFlags::AlwaysAutoResize | UI::WindowFlags::NoMove |
                UI::WindowFlags::NoInputs;
    UI::PushStyleColor(UI::Col::WindowBg, g_palette.windowBg);
    if (UI::Begin("##goaladventBanner", flags)) {
        UI::PushFontSize(FS_BODY);
        TextTone(Gold(), Icons::SnowflakeO + "  " + g_bannerText);
        UI::PopFontSize();
    }
    UI::End();
    UI::PopStyleColor();
}

// Which checkpoint numbers are still missing on the current lap. Values come
// from the per-lap set, which is marked only when a checkpoint is credited.
string MapCpStatus() {
    int total = g_curRaceNbCp;
    if (total < 1) return "";
    int passed = 0;
    string left = "";
    for (int i = 1; i <= total; i++) {
        bool isDone = (i < int(g_mapCpPassed.Length)) && g_mapCpPassed[i];
        if (isDone) {
            passed++;
        } else {
            if (left.Length > 24) {
                if (!left.EndsWith(",...")) left += ",...";
            } else {
                if (left.Length > 0) left += ",";
                left += tostring(i);
            }
        }
    }
    return "Map CP " + tostring(passed) + "/" + tostring(total) +
           (left.Length > 0 ? " | left " + left : " | complete");
}

void RenderGoalHuntHud() {
    if (!S_ShowHud) return;
    // Driving overlay only: hide in menus, server screens and the editor.
    if (!InActiveRace()) return;
    // A local server never scores, so the in-race panel has nothing to report.
    if (IsLocalServer()) return;
    ApplyUiScale();
    int day = g_activeDay;
    // Outside the live event the server keeps the scoring day at 0. Still show
    // the small HUD in test mode or on a Goal Hunt map, using the selected day
    // for display only; no submit path uses this fallback.
    if (day < 1 || day > DAY_COUNT) {
        if (S_TestMode) day = g_selectedDay;
        else {
            int detected = DetectGoalHuntDay();
            if (detected >= 1 && detected <= DAY_COUNT) day = detected;
        }
    }
    if (day < 1 || day > DAY_COUNT) return;
    UI::SetNextWindowPos(20, 120, UI::Cond::FirstUseEver);
    int flags = UI::WindowFlags::NoTitleBar | UI::WindowFlags::AlwaysAutoResize;
    UI::PushStyleColor(UI::Col::WindowBg, g_palette.windowBg);
    if (UI::Begin("##goaladventGoalHuntHud", flags)) {
        // Soft drop shadow behind the panel: ImGui has no window shadow and a
        // plugin cannot blur the scene, so a dark halo is the closest match.
        // Drawn on the background list, which renders behind every window.
        vec2 hudPos = UI::GetWindowPos();
        vec2 hudSize = UI::GetWindowSize();
        UI::GetBackgroundDrawList().AddRectFilled(
            vec4(hudPos.x - 5.0f * UiK(), hudPos.y - 5.0f * UiK(),
                 hudSize.x + 10.0f * UiK(), hudSize.y + 10.0f * UiK()),
            vec4(0.0f, 0.0f, 0.0f, 0.35f), 8.0f * UiK());
        UI::PushFontSize(FS_BODY);
        bool prem = IsPremiereDay(day);
        TextTone(TextMain(), Icons::FlagCheckered + " #" + tostring(day) + " GOAL HUNT");
        UI::SameLine(0, 8.0f * UiK());
        TextTone(prem ? Gold() : TextMuted(), prem ? "x2" : "x1");

        int dayCp = ClampCp(g_sessionCp);
        int reached = LastMilestone(dayCp);
        // One deliberate fill colour. The stock PlotHistogram is the same green
        // as the emerald tier text right below it, so the panel read as two
        // emeralds stacked. The bar follows the reached milestone (or the
        // neutral ice blue), leaving emerald to the Best line only.
        UI::PushStyleColor(UI::Col::PlotHistogram,
                           reached > 0 ? MilestoneColour(reached) : IceBlue());
        UI::ProgressBar(MilestoneProgress(dayCp), vec2(220.0f * UiK(), 20.0f * UiK()),
                        tostring(dayCp) + " CP" +
                        (reached > 0 ? " | " + MilestoneLabel(reached) : ""));
        UI::PopStyleColor();

        string mapCp = MapCpStatus();
        if (mapCp.Length > 0) UI::Text(mapCp);
        UI::Text("Bounty " + tostring(g_bountyCp[day - 1]) + " CP | " +
                 Text::StripFormatCodes(g_bountyHolder[day - 1]));
        int best = BestCp(day);
        int tier = CpTier(best);
        TextTone(CpTierColour(tier), "Best " + tostring(best) + " CP | " + CpTierLabel(tier));
        UI::PopFontSize();

        // Everything that used to be a permanent line lives in one tooltip so
        // the panel stays readable while driving.
        vec2 wp = UI::GetWindowPos();
        vec2 wsz = UI::GetWindowSize();
        if (UI::IsMouseHoveringRect(wp, wp + wsz)) {
            string more = "Goal " + tostring(GOAL_CP) + " CP | run " + tostring(g_runCp) +
                          " CP | day total " + tostring(dayCp) + " CP\n" +
                          MilestoneText(dayCp);
            if (InWarmupGate()) more += "\nWarmup | checkpoints count";
            if (g_bucketDate.Length > 0) more += "\nBucket " + g_bucketDate +
                                                " | rolls " + tostring(DAY_ROLLOVER_HOUR_UTC) + ":00 UTC";
            UI::SetTooltip(more);
        }
    }
    UI::End();
    UI::PopStyleColor();
}
