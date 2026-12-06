-- STEINS;GATE (Steam) title menu, driven by 10 34 (Thread 07c protocol:
-- docs/threads/07c-title-menu.md). The engine reports decisions through
-- SF_TITLEEND (1241) and, in the main menu, SW_TITLECUR (2139).
--
-- Item order and choice ids come from the script's switch after the main
-- menu loop (SW_TITLECUR == 0 / 10, 11 / 20-24 / 30 / 40) and the five
-- entries of the original title (START LOAD EXTRA CONFIG HELP). Only START
-- is enabled: LOAD and EXTRA open sub-menus whose ids are not mapped yet,
-- CONFIG and HELP lead to screens impacto does not have for SGHD.
--
-- ItemBounds are hit boxes in 1080p design pixels, measured on the owner's
-- 1280x720 screenshot of the original title (orange bar + chip, x1.5;
-- +-3 px): bar at x 1041, chips to x 1170, rows every 79 px from y 123.
--
-- The title uses opaque regions from the Steam TITLE_CHIP.DDS atlas.
-- No copyrighted pixels are bundled; only coordinates into system.mpk.
root.TitleMenu = {
    Type = TitleMenuType.SGHD,
    DrawType = DrawComponentType.SystemMenu,
    -- members the shared loader requires; unused by the SGHD menu
    MenuEntriesNum = 0,
    PressToStartPos = { X = 0, Y = 0 },
    PressToStartAnimDurationIn = 0.5,
    PressToStartAnimDurationOut = 0.5,
    PressToStartSprite = "TitleMenuPressToStart",

    -- SW_TITLEMODE value while the main menu loop runs (script: 4 = fade
    -- from press-start, then 3 with SW_TITLEDISPCT 32 before the loop)
    MainMenuMode = 3,
    ItemChoiceIds = { 0, 10, 20, 30, 40 },
    PreviewBackgroundSprite = "SghdTitleBackground",
    ItemSprites = {
        "SghdTitleMenuStart",
        "SghdTitleMenuLoad",
        "SghdTitleMenuExtra",
        "SghdTitleMenuConfig",
        "SghdTitleMenuHelp",
    },
    ItemSelectedSprites = {
        "SghdTitleMenuStart",
        "SghdTitleMenuLoad",
        "SghdTitleMenuExtra",
        "SghdTitleMenuConfig",
        "SghdTitleMenuHelp",
    },

    ItemEnabled = { 1, 0, 0, 0, 0 },
    ItemBounds = {
        { X = 1557, Y = 112, Width = 198, Height = 50 },
        { X = 1557, Y = 230.5, Width = 198, Height = 50 },
        { X = 1557, Y = 349, Width = 198, Height = 50 },
        { X = 1557, Y = 467.5, Width = 198, Height = 50 },
        { X = 1557, Y = 586, Width = 198, Height = 50 },
    },
};

root.Sprites["TitleMenuPressToStart"] = {
    Sheet = "Title",
    Bounds = { X = 1656, Y = 1103, Width = 42, Height = 22 },
};

-- Title background crop: the opaque alpha region spans roughly
-- X=0 Y=0 W=1932 H=1125, but the backdrop itself is the 1920x1080 frame at
-- the origin; cropping exactly that keeps it 1:1 on the 1920x1080 viewport
-- (drawing the larger region into 1920x1080 would squash it).
root.Sprites["SghdTitleBackground"] = {
    Sheet = "Title",
    Bounds = { X = 0, Y = 0, Width = 1920, Height = 1080 },
};

-- The five menu labels are independent opaque regions in TITLE_CHIP.DDS.
-- They are all drawn with the same tint; selection is the orange bar drawn
-- by the native SGHD title renderer. These are the regions measured from the
-- Steam atlas, not guessed PS3 coordinates.
local menuRegions = {
    { 1930, 511, 276, 76 },
    { 2245, 511, 249, 76 },
    { 2533, 511, 249, 76 },
    { 2341, 1,   179, 47 },
    { 2542, 1,   179, 47 },
};
local menuNames = { "Start", "Load", "Extra", "Config", "Help" };
for i, region in ipairs(menuRegions) do
    root.Sprites["SghdTitleMenu" .. menuNames[i]] = {
        Sheet = "Title",
        Bounds = { X = region[1], Y = region[2],
                   Width = region[3], Height = region[4] },
    };
end
