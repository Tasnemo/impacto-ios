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
        "SghdTitleMenuStartSelected",
        "SghdTitleMenuLoadSelected",
        "SghdTitleMenuExtraSelected",
        "SghdTitleMenuConfigSelected",
        "SghdTitleMenuHelpSelected",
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

-- Title menu chips in TITLE_CHIP.DDS, verified by decoding the Steam atlas
-- locally (round 15; only these numbers are kept). START/LOAD/EXTRA/CONFIG
-- are stacked rows; HELP sits beside START. Each label exists twice: dark
-- text (the normal Steam look) and white text (selected). The regions at
-- y=511 that Task J used are the CONFIG/SYSTEM SAVE buttons of another menu.
-- { normal x, y, selected x, y, w, h }
local menuRegions = {
    { 2140, 1,   1939, 1,   180, 47 },  -- START
    { 2140, 50,  1939, 50,  180, 48 },  -- LOAD
    { 2140, 100, 1939, 100, 180, 47 },  -- EXTRA
    { 2140, 149, 1939, 149, 180, 48 },  -- CONFIG
    { 2542, 1,   2341, 1,   180, 47 },  -- HELP
};
local menuNames = { "Start", "Load", "Extra", "Config", "Help" };
for i, region in ipairs(menuRegions) do
    root.Sprites["SghdTitleMenu" .. menuNames[i] .. "Selected"] = {
        Sheet = "Title",
        Bounds = { X = region[3], Y = region[4],
                   Width = region[5], Height = region[6] },
    };
    root.Sprites["SghdTitleMenu" .. menuNames[i]] = {
        Sheet = "Title",
        Bounds = { X = region[1], Y = region[2],
                   Width = region[5], Height = region[6] },
    };
end
