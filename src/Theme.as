// One shared layout, three colour schemes. The palette holds every colour,
// transparency and corner radius used by the dashboard; UI.as reads only from
// g_palette, so switching themes never touches the layout code.
//
// Classic   - the stock Openplanet look. Every structural colour is read from
//             the live ImGui style, so the dashboard matches the rest of the
//             interface exactly (same pattern as event-calendar-dev, whose
//             Classic theme pushes nothing at all).
// Obsidian  - matte carbon, driven by the Button colour settings. Same palette
//             as Map Search and the Moon Phase Calendar Obsidian theme.
// Galaxy    - transparent window (Glass Opacity) with frosted controls
//             (Button opacity), so both sliders visibly change the result.

class ThemePalette {
    vec4 windowBg;
    vec4 childBg;
    vec4 containerBg;   // columns / workspace: transparent in glass theme
    vec4 innerBg;
    vec4 headerBg;
    vec4 frameBg;
    vec4 border;
    vec4 borderStrong;
    vec4 borderWeak;
    vec4 buttonBg;
    vec4 buttonHover;
    vec4 buttonActive;
    vec4 text;
    vec4 textMuted;
    vec4 tableHeaderBg;

    vec4 gold;
    vec4 emerald;
    vec4 crimson;
    vec4 purple;
    vec4 navy;
    vec4 silver;
    vec4 bronze;
    vec4 teal;
    vec4 dimNavy;
    vec4 tileBg;
    vec4 tileSelectedBg;
    vec4 iceBlue;

    // GTA-style HUD surfaces: sharp white/dark tab pair, frosted tiles with
    // a dark status bar, and a quiet edge line around each tile.
    vec4 tabBg;
    vec4 tabActiveBg;
    vec4 tabActiveText;
    vec4 tabHoverBg;
    vec4 tileEdge;
    vec4 tileHover;
    vec4 tileActive;
    vec4 tileFooter;

    float windowRounding;
    float childRounding;
    float frameRounding;
    float tabRounding;

    ThemePalette() {
        SetObsidian();
    }

    // Matte carbon: dark neutral shell, tiles follow the Button colour settings
    // so those sliders are not dead settings.
    void SetObsidian() {
        windowBg       = vec4(0.055, 0.055, 0.067, 0.98);
        childBg        = vec4(0.082, 0.082, 0.102, 1.00);
        containerBg    = vec4(0.082, 0.082, 0.102, 1.00);
        innerBg        = vec4(0.105, 0.105, 0.130, 1.00);
        headerBg       = vec4(0.120, 0.150, 0.220, 1.00);
        frameBg        = vec4(0.060, 0.090, 0.140, 1.00);
        border         = vec4(0.160, 0.160, 0.200, 1.00);
        borderStrong   = vec4(0.920, 0.930, 0.960, 1.00);
        borderWeak     = vec4(0.160, 0.160, 0.200, 1.00);
        buttonBg       = S_ButtonColour;
        buttonHover    = S_ButtonHoverColour;
        buttonActive   = S_ButtonActiveColour;
        text           = S_ButtonTextColour;
        textMuted      = vec4(0.550, 0.550, 0.620, 1.00);
        tableHeaderBg  = innerBg;

        gold = vec4(0.93, 0.82, 0.55, 1.00);
        emerald = vec4(0.36, 0.78, 0.52, 1.00);
        crimson = vec4(0.78, 0.32, 0.34, 1.00);
        purple = vec4(0.66, 0.60, 0.88, 1.00);
        navy = vec4(0.20, 0.24, 0.32, 1.00);
        silver = vec4(0.72, 0.74, 0.78, 1.00);
        bronze = vec4(0.62, 0.50, 0.38, 1.00);
        teal = vec4(0.45, 0.62, 0.70, 1.00);
        dimNavy = vec4(0.095, 0.095, 0.120, 1.00);
        tileBg = S_ButtonColour;
        tileSelectedBg = S_ButtonActiveColour;
        iceBlue = vec4(0.92, 0.93, 0.96, 1.00);

        // Flat tab row like event-calendar-dev: no dark band under the title,
        // the active tab is a soft lift of the same surface, not a white chip.
        tabBg = vec4(1.000, 1.000, 1.000, 0.04);
        tabActiveBg = vec4(1.000, 1.000, 1.000, 0.16);
        tabActiveText = vec4(1.000, 1.000, 1.000, 1.00);
        tabHoverBg = vec4(1.000, 1.000, 1.000, 0.10);
        tileEdge = border;
        tileHover = S_ButtonHoverColour;
        tileActive = S_ButtonActiveColour;
        tileFooter = vec4(0.000, 0.000, 0.000, 0.52);

        windowRounding = 0.0f;
        childRounding = 0.0f;
        frameRounding = 0.0f;
        tabRounding = 0.0f;
    }

    // Transparent glass. The window tint is Glass Alpha; buttons, tiles and the
    // sync pill are white frost at Button Alpha, so both sliders matter. Every
    // intermediate container stays alpha = 0, otherwise the layers stack into an
    // opaque wall and the window looks just like the matte theme.
    void SetTransparentGlass() {
        float a = GlassAlpha();
        float b = ButtonAlpha();
        // Same neutral base as event-calendar-dev's Galaxy glass: the window
        // tint is the only dark layer, children stay alpha = 0.
        windowBg       = vec4(0.055, 0.055, 0.067, a);
        containerBg    = vec4(0.000, 0.000, 0.000, 0.00);  // columns: no extra layer
        childBg        = vec4(0.000, 0.000, 0.000, 0.00);
        innerBg        = vec4(1.000, 1.000, 1.000, 0.06);  // stat cards
        headerBg       = vec4(0.000, 0.000, 0.000, 0.14);  // top / footer
        frameBg        = vec4(1.000, 1.000, 1.000, 0.08);
        border         = vec4(1.000, 1.000, 1.000, 0.10);
        borderStrong   = vec4(1.000, 1.000, 1.000, 0.75);
        borderWeak     = vec4(1.000, 1.000, 1.000, 0.08);
        buttonBg       = vec4(1.000, 1.000, 1.000, b);
        buttonHover    = vec4(1.000, 1.000, 1.000, b + 0.06f);
        buttonActive   = vec4(1.000, 1.000, 1.000, b + 0.10f);
        text           = S_ButtonTextColour;
        textMuted      = vec4(1.000, 1.000, 1.000, 0.50);
        tableHeaderBg  = headerBg;

        gold = vec4(1.00, 0.86, 0.35, 1.00);          // leader star
        emerald = vec4(0.55, 1.00, 0.65, 1.00);       // completed
        crimson = vec4(1.00, 0.55, 0.65, 1.00);       // premium
        purple = vec4(0.78, 0.74, 0.98, 1.00);        // rest day: soft lavender
        navy = vec4(0.60, 0.60, 0.60, 1.00);
        silver = vec4(0.90, 0.90, 0.90, 1.00);
        bronze = vec4(0.75, 0.70, 0.60, 1.00);
        teal = vec4(0.70, 0.86, 0.95, 1.00);          // playable now: cool cyan
        dimNavy = vec4(1.000, 1.000, 1.000, 0.07);
        tileBg = vec4(1.000, 1.000, 1.000, b);
        tileSelectedBg = vec4(1.000, 1.000, 1.000, b + 0.10f);
        iceBlue = vec4(1.000, 1.000, 1.000, 0.96);

        // Flat tab row in Galaxy too: the frosted fills at Button Alpha made a
        // grey band under the title. Only the active tab lifts, the rest sit
        // almost on the glass.
        tabBg = vec4(1.000, 1.000, 1.000, 0.03);
        tabActiveBg = vec4(1.000, 1.000, 1.000, 0.12);
        tabActiveText = vec4(1.000, 1.000, 1.000, 0.98);
        tabHoverBg = vec4(1.000, 1.000, 1.000, 0.08);
        tileEdge = vec4(1.000, 1.000, 1.000, 0.16);
        tileHover = vec4(1.000, 1.000, 1.000, b + 0.06f);
        tileActive = vec4(1.000, 1.000, 1.000, b + 0.10f);
        tileFooter = vec4(0.000, 0.000, 0.000, 0.20);

        windowRounding = 0.0f;
        childRounding = 0.0f;
        frameRounding = 0.0f;
        tabRounding = 0.0f;
    }

    // Classic: exactly the stock Openplanet surface, button and text colours.
    // The semantic accents (gold / emerald / crimson / purple) stay, because the
    // snowflake and the state captions carry meaning. UI.as skips its own button
    // and tab styling for this theme, so a stock control looks stock again.
    void SetClassic() {
        SetObsidian();
        windowBg       = UI::GetStyleColor(UI::Col::WindowBg);
        childBg        = UI::GetStyleColor(UI::Col::ChildBg);
        containerBg    = childBg;
        innerBg        = UI::GetStyleColor(UI::Col::FrameBg);
        headerBg       = UI::GetStyleColor(UI::Col::TitleBg);
        frameBg        = UI::GetStyleColor(UI::Col::FrameBg);
        border         = UI::GetStyleColor(UI::Col::Border);
        borderStrong   = UI::GetStyleColor(UI::Col::Text);
        borderWeak     = border;
        buttonBg       = UI::GetStyleColor(UI::Col::Button);
        buttonHover    = UI::GetStyleColor(UI::Col::ButtonHovered);
        buttonActive   = UI::GetStyleColor(UI::Col::ButtonActive);
        text           = UI::GetStyleColor(UI::Col::Text);
        textMuted      = UI::GetStyleColor(UI::Col::TextDisabled);
        tableHeaderBg  = UI::GetStyleColor(UI::Col::TableHeaderBg);

        tileBg         = buttonBg;
        tileSelectedBg = buttonActive;
        tileEdge       = border;
        tileHover      = buttonHover;
        tileActive     = buttonActive;
        tileFooter     = vec4(0.000, 0.000, 0.000, 0.28);
        // The original accent colour of the interface, used for the sync pill
        // border and the section marker.
        iceBlue        = UI::GetStyleColor(UI::Col::NavCursor);

        tabBg          = buttonBg;
        tabActiveBg    = UI::GetStyleColor(UI::Col::TabSelected);
        tabActiveText  = text;
        tabHoverBg     = UI::GetStyleColor(UI::Col::TabHovered);

        windowRounding = 0.0f;
        childRounding = 0.0f;
        frameRounding = 0.0f;
        tabRounding = 0.0f;
    }
}

ThemePalette g_palette;

// One rounding language for the whole dashboard, matching the soft look of
// map-search-dev and event-calendar-dev: lightly rounded corners everywhere
// instead of hard 0 px edges.
const float ROUND_WINDOW = 4.0f;
const float ROUND_FRAME  = 3.0f;
const float ROUND_TAB    = 3.0f;

void RefreshPalette() {
    if (GalaxyTheme()) g_palette.SetTransparentGlass();
    else if (ClassicTheme()) g_palette.SetClassic();
    else g_palette.SetObsidian();
}
