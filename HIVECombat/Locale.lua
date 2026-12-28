-- Locale.lua: every text the addon shows, English unless the client is German.
local _, ns = ...

local L = {
    LEGACY_REMOVE = "The old HIVEProcs folder is still installed, so HIVE Combat is paused. Quit WoW, delete "
        .. "Interface/AddOns/HIVEProcs and start the game again.",
    LEGACY_OK = "Got it",
    LEGACY_CLICK = "Paused because of HIVEProcs. Click for help.",
    NOT_READY = "Starts once this fight is over.",
    TEST = "Test",
    DUMMY = "Training Dummy",
    ENABLED_TIP = "Damage cards next to your target. Missed interrupts and taunts have their own switch.",
    SEALS = "Seal Procs",
    SEALS_TIP = "One card when your stored copies go off, with damage and hits like 2/3.",
    MIN_PROCS_TIP = "Smaller releases get no card, but still play their sound.",
    WHIFF = "Show 0/3",
    WHIFF_TIP = "A card even when none of your stored Command copies hit.",
    MIN_1 = "All",
    WINDFURY = "Windfury",
    -- Why a Windfury proc has no amount, as the game's combat text says it (Detect.lua, WindowReason).
    WF_DODGE = "Dodge",
    WF_PARRY = "Parry",
    WF_MISS = "Miss",
    WF_BLOCK = "Block",
    WF_ABSORB = "Absorb",
    WF_RESIST = "Resist",
    WF_REFLECT = "Reflect",
    WF_EVADE = "Evade",
    WF_IMMUNE = "Immune",
    WF_DEFLECT = "Deflect",
    WF_AVOIDED = "Avoided",       -- missed for certain, but the client never said which way
    WF_DIED = "Target died",      -- the proc came, the target died before the extra attack
    -- What became of a taunt or an interrupt that did not land, the big line under the spell's name (
    -- the heading is what was pressed, the line what happened). Windfury keeps its own words above.
    MISS_RESISTED = "Resisted",
    MISS_MISSED = "Missed",
    MISS_DODGED = "Dodged",
    MISS_PARRIED = "Parried",
    MISS_IMMUNE = "Immune",
    MISS_REFLECTED = "Reflected",
    MISS_EVADED = "Evaded",
    MISS_DEFLECTED = "Deflected",
    MISS_AVOIDED = "Avoided",
    -- The kind in a message's caption (Display.lua): the spell's own name, in every language.
    CARD_COMMAND = "COMMAND",
    CARD_EXTRA = "Extra Attack",
    CARD_SEALS = "SEALS",
    -- Behind WINDFURY, where its origin is known: Windfury Weapon or Windfury Totem, in every language.
    CARD_WF_WEAPON = "WEAPON",
    CARD_WF_TOTEM = "TOTEM",
    WINDFURY_TIP = "Every Windfury hit with its own number, or why it did no damage. Needs the HIVE combat log on "
        .. "an English, German or Spanish client.",
    WF_LINES = "Windfury amount from your combat log (test)",
    WF_LINES_TIP = "Reads Windfury damage from your own combat log lines, in groups too. /hc status says what's missing.",
    POS_TIP = "Above, the cards sit right in the floating damage numbers.",
    POS_LEFT = "Left",
    POS_TOP = "Above",
    POS_RIGHT = "Right",
    SCALE = "Size",
    SCALE_TIP = "",
    NUMBER_DOT = ".", PERCENT_GAP = "",
    FALLBACK_TIP = "Drag everything where you want it. Locks itself in combat.",
    MOVE = "Unlock",
    LOCK = "Lock",
    ANCHOR = "Cards without Nameplate",
    TWIST_TILE = "Twist Tile",
    TILE_SIZE = "Size",
    TILE_SIZE_TIP = "For the class tiles of every spec.",
    SEAL_CHIP = "Active Seal",
    SEAL_CHIP_TIP = "Your seal and how long it lasts. In combat without one the field turns gray with a red frame.",
    PALADIN_CUES = "Holy Spells",
    PALADIN_CUES_SEC = "Holy Spells · All Specs",
    HAMMER = "Hammer of Wrath",
    HAMMER_TIP = "Lights up once your target is low enough. Dimmed on cooldown.",
    EXORCISM = "Exorcism",
    EXORCISM_TIP = "Only against undead and demons. Dimmed on cooldown.",
    HOLY_WRATH = "Holy Wrath",
    HOLY_WRATH_TIP = "Only against undead and demons. Dimmed on cooldown.",
    COMBAT_HINT = "No Blessing",
    COMBAT_HINT_TIP = "NO BLESSING in dungeons and raids, outside briefly on the pull. In combat it goes by what "
        .. "you had at the pull.",
    SEAL_STYLE = "Seal Display",
    SEAL_STYLE_TIP = "Icon sits left of the tile, Caption runs across the top.",
    SEAL_SIZE = "Seal Size",
    SEAL_ALONE = "Standalone Size",
    SEAL_LINK = "On the bar, the icon scales with the tile.",
    SEAL_FIT = "This tile fits a caption up to %s.",
    SEAL_LABEL = "Icon",
    SEAL_CAPTION = "Caption",
    SND_TWIST = "Time to Twist",
    SND_TWIST_TIP = "Plays when you have enough copies to switch. Stays quiet if the count is unclear.",
    TWIST = "Twist Tile",
    TWIST_TIP = "Needs Unsealed Wrath. On keeps it up while your talents are still loading.",
    PATTERN = "Twist Pattern",
    PATTERN_TIP = "3 / 3 stacks both seals. 3 / 1 stacks your main seal and swaps right back after one swing.",
    SEAL_A = "Main Seal",
    SEAL_B = "Second Seal",
    AT_TIP = "Copies to store before you switch.",
    TRACE = "Diagnostic log",
    TRACE_TIP = "Saves the last 3000 combat events the addon saw (swings, target hits and casts, no damage amounts) to "
        .. "SavedVariables for troubleshooting. Nothing is recorded while off.",
    HOLD_TIP = "",
    FONT = "Font",
    FONT_TIP = "For proc cards. Shared fonts from your other addons show up here too.",
    SND_WINDFURY = "Windfury",
    SND_WINDFURY_TIP = "",
    SND_SEAL1 = "1 Copy Goes Off",
    SND_SEAL2 = "2 Copies Go Off",
    SND_SEAL3 = "3 Copies Go Off",
    SND_TIP = "Seal of Command only. Righteousness stays silent.",
    PLAY = "Play",
    SOUND_CHANNEL = "Sound Channel",
    SOUND_CHANNEL_TIP = "You set the volume in WoW's own sound options.",
    CHANNEL_MASTER = "Master Volume",
    CHANNEL_SFX = "Sound Effects",
    CHANNEL_MUSIC = "Music",
    CHANNEL_AMBIENCE = "Ambience",
    CHANNEL_DIALOG = "Dialog",
    NONE = "None",
    GROUP_GAME = "Game",
    GROUP_SHARED = "Other Addons",
    RESET = "Reset Everything",
    RESET_CONFIRM = "Click Again",
    RESET_TIP = "Puts every setting back to default.",
    GLOW = "Effect",
    GLOW_TIP = "How a tile stands out when it's ready.",
    GLOW_PROC = "Proc Glow",
    GLOW_CORNERS = "Corners",
    GLOW_RIM = "Thin Rim",
    GLOW_NONE = "Off",
    GLOW_COLOR = "Color",
    GLOW_COLOR_TIP = "",
    COLOR_GOLD = "Gold",
    COLOR_WHITE = "White",
    CRIT_TIP = "At 100% the number is as big as on a normal hit.",
    TILE_LAYOUT = "Layout", TILE_LAYOUT_CARD = "Card", TILE_LAYOUT_ROW = "Row",
    TILE_LAYOUT_TIP = "Card puts the word above the icon, Row puts it beside it. Needs a /reload.",
    ROW_HINT = "Miss the old tiles? You can have them as a row again: /hc, then Layout, Tile Look, and pick Row.",
    CRIT_STYLE = "Crit Style", CRIT_STYLE_TIP = "How a crit stands out on your damage cards.",
    CRIT_LINE = "Underline", CRIT_STAR = "Spark", CRIT_WORD = "CRIT Tag", CRIT_SIZE = "Size Only",
    OPEN = "Open Settings",
    ABOUT = "Proc cards, class tiles and warnings for your class and talents.",

    -- The settings window's sidebar, its pages and their sections (Options.lua).
    NAV_ALL = "All Classes", NAV_PALADIN = "Paladin", NAV_SHAMAN = "Shaman",
    NAV_WARRIOR = "Warrior", NAV_DRUID = "Druid", NAV_ROGUE = "Rogue", NAV_HUNTER = "Hunter",
    NAV_MAGE = "Mage", NAV_WARLOCK = "Warlock", NAV_PRIEST = "Priest",
    NEEDS = "Needs %s",
    PAGE_MESSAGES = "Messages", PAGE_PLACEMENT = "Placement", PAGE_SOUNDS = "Sounds",
    PAGE_LOOK = "Tile Look",
    PAGE_RET = "Retribution", PAGE_ENH = "Enhancement",
    SEC_REAL_SOUND = "Undermine Reals",
    SND_REAL_LOOT = "Loot Your Real",
    SND_REAL_LOOT_TIP = "",
    SLIDER_RESET_TIP = "Right-click resets it.",
    SLIDER_OFF = "Off",
    KEYBIND_CLEAR_TIP = "Right-click clears it.",
    SHIFT_X_TIP = "",
    SHIFT_Y_TIP = "",
    SEAL_SIZE_TIP = "Caption grows only as far as the tile has room.",
    GUIDE_SPECS_FMT = "%d specs", GUIDE_SPEC_ONE = "1 spec", GUIDE_YOUR_CLASS = "Your Class",
    ADDONS_STATUS_ON = "Active", ADDONS_STATUS_OFF = "Paused",
    ADDONS_COMMANDS = "/hc  ·  /hc guide  ·  /hc unlock",
    SPEC_HINT_ANCHOR = "Warnings",
    REMINDERS_ANCHOR = "Shaman Warnings",
    COVERAGE_ANCHOR = "Windfury Coverage",
    SHIELD_ANCHOR = "Shaman Shield",
    RANGE_ANCHOR = "Melee Range",
    MOVER_DRAG_TIP = "Drag to move · Shift ignores the grid · /hc lock when you're done",
    MOVER_DOCKED_TIP = "Follows your class tile · drag it to place it on its own",
    SEC_SHOWN = "Display", SEC_TEXT = "Text", SEC_NAMEPLATE = "At the Nameplate",
    SEC_SEALS = "Seals", SEC_TWIST = "Twist",
    SEC_TILE_LAYOUT = "Order",
    TILE_SIDE_DOCK = "Side Tiles",
    TILE_SIDE_DOCK_TIP = "Which side of your class tile they sit on. Anything you moved in /hc unlock stays where "
        .. "you put it.",
    TILE_DOCK_BALANCED = "Balanced",
    TILE_DOCK_FREE = "Free",
    TILE_DOCK_HINT = "Choose Free to move each group separately.",
    TILE_ORDER_RESET = "Reset",
    TILE_ORDER_TIP = "Use the arrows to swap two neighbours. Changes made in combat take effect afterwards.",
    TILE_ORDER_HOLY = "Holy Spells",
    TILE_ORDER_FURY = "Fury Tile",
    TILE_ORDER_WTANK = "Protection Tile",
    TILE_ORDER_BEAR = "Bear Tile",
    ANCHOR_SIDE_HOLY = "Holy Spells",
    ANCHOR_SIDE_PROTAURAS = "Redoubt & Reckoning",
    SEC_RELEASES = "Seal Releases", SEC_ROTATION = "Twisting", SEC_TILE = "Tile",
    SEC_HIGHLIGHT = "Highlight", SEC_ACTIVE_SEAL = "Active Seal",
    FOOT_HINT = "/hc or Options > AddOns",
    SHOW_PROCS = "Proc Cards",
    SHOW_PROCS_HINT = "",
    SHOW_WINDFURY = "Windfury",
    RANGE_AUTO = "Auto",
    RANGE_ON = "On",
    RANGE_OFF = "Off",
    MELEE_RANGE = "Out of Melee",
    MELEE_RANGE_HINT = "",
    MELEE_RANGE_TIP = "Auto warns warriors and rogues all fight, everyone else after their first melee hit. On "
        .. "starts at the pull.",
    SEC_PVP = "PvP",
    PVP_HIDE_TARGET_CHIPS = "No Debuff Warnings in PvP",
    PVP_HIDE_TARGET_CHIPS_TIP = "Battlegrounds, arenas, duels and enemy players.",
    MELEE_RANGE_PVP_OFF = "No \"Out of Melee\" in PvP",
    MELEE_RANGE_PVP_OFF_TIP = "Battlegrounds, arenas, duels and enemy players.",
    CLEARCAST_OOC = "Clearcasting out of Combat",
    CLEARCAST_OOC_TIP = "Keeps the proc and its timer up after the fight. For every spec that has it.",
    OUT_OF_MELEE = "OUT OF MELEE",
    MINIMAP = "Minimap Button",
    SEC_MINIMAP = "Minimap",
    MINIMAP_HINT = "",
    MINIMAP_TIP = "Click opens the settings, drag moves it around the rim.",
    MINIMAP_CLICK = "Left-click: Settings",
    MINIMAP_RIGHT = "Right-click: Unlock / Lock",
    MINIMAP_SHIFT = "Shift-click: Preview",
    MINIMAP_DRAG = "Drag: Move",
    SHOW_SEALS = "Seal Cards",
    SHOW_SEALS_HINT = "",
    -- All seal procs (AllSeals.lua): a setting on the Seals page, on by default.
    ALL_SEALS = "Single Hits",
    ALL_SEALS_HINT = "",
    ALL_SEALS_TIP = "A card for every seal hit, not just releases. Unclear Holy hits get none.",
    CRIT_LARGER = "Bigger Crits",
    HOLD_FOR = "Duration",
    -- The combat log's page (Options.lua): the HIVE log is the only way.
    -- Blizzard's own names, as the Classic client's GlobalStrings have them, so that a player finds them.
    LOG_TIP = "Changes your \"My actions\" filter on logout or /reload and turns \"Use Verbose Mode\" off. \"Combat "
        .. "Log Defaults\" brings Blizzard's version back.",
    -- What is missing while the HIVE log is not read (Events.lua, ns.LogStatus): what's up and what to do.
    LOG_STATUS_RELOAD = "Not active yet. Your next /reload or logout turns it on.",
    LOG_STATUS_FILTER = "No numbers right now. Pick \"My actions\" at the top of the combat log.",
    -- The card above the chat while another filter is selected (Events.lua, RefreshHint): it is the click.
    LOG_HINT_TITLE = "HIVE: Numbers paused",
    LOG_HINT_SEALS = "HIVE: Seal sounds off",
    LOG_HINT_OVERPOWER = "HIVE: Overpower log off",
    LOG_HINT = "Your combat log isn't on \"%s\". Click to switch back.",
    LOG_HINT_BTN = "Switch to \"%s\"",
    LOG_HINT_REPAIR = "Your combat log filter \"%s\" was renamed. One click fixes it and reloads.",
    LOG_HINT_REPAIR_CHANGED = "Your combat log filter \"%s\" was changed. One click fixes it and reloads.",
    LOG_HINT_REPAIR_VERBOSE = "\"Use Verbose Mode\" is on in \"%s\". One click turns it off and reloads. "
        .. "NameplateSCT Reforged isn't touched.",
    LOG_HINT_REPAIR_UNDONE = "The reload lost your combat log filter \"%s\". Turn off all other addons and click again. If you get numbers "
        .. "then, turn the addons back on one at a time until it happens again.",
    LOG_HINT_REPAIR_UNSAVED = "WoW isn't saving your combat log filter \"%s\". Close WoW and delete the Blizzard_CombatLog files in WTF > "
        .. "Account > your account > SavedVariables. This resets all your combat log filters.",
    LOG_HINT_REPAIR_BTN = "Fix & /reload",
    LOG_HINT_RESET = "Your combat log filter \"%s\" is gone. Open Combat Log Settings > Filters > \"Combat Log "
        .. "Defaults\", then /reload.",
    LOG_HINT_OK = "Got it",
    LOG_HINT_MINE = "My actions",
    LOG_HINT_SUB = "Right-click hides this.",
    LOG_STATUS_REPAIR_RENAMED = "No numbers right now. Your \"My actions\" filter was renamed. Click \"Fix & "
        .. "/reload\" out of combat.",
    LOG_STATUS_REPAIR_CHANGED = "No numbers right now. Your \"My actions\" filter was changed. Click \"Fix & "
        .. "/reload\" out of combat.",
    LOG_STATUS_REPAIR_VERBOSE = "No numbers right now. \"Use Verbose Mode\" is on. Click \"Fix & /reload\" or "
        .. "uncheck it under \"Formatting\".",
    LOG_STATUS_REPAIR_UNDONE = "No numbers right now. The reload lost your filter. Turn off all other addons, repair it again "
        .. "and turn them back on one at a time.",
    LOG_STATUS_REPAIR_UNSAVED = "WoW isn't saving your filter. Close WoW and delete the Blizzard_CombatLog files in "
        .. "SavedVariables. This resets all your filters.",
    LOG_STATUS_VERBOSE = "No numbers right now. Uncheck \"Use Verbose Mode\" under \"Formatting\" in the combat log "
        .. "settings.",
    LOG_STATUS_TIMESTAMPS = "No numbers right now. Uncheck \"Show Timestamp\" under \"Formatting\" in the combat "
        .. "log settings.",
    LOG_STATUS_UNSUPPORTED = "No numbers right now. HIVE can't color this filter. Use \"Combat Log Defaults\" in "
        .. "the combat log settings.",
    LOG_STATUS_NOADDON = "No numbers right now. Blizzard's combat log isn't loaded, maybe another addon turned it "
        .. "off.",
    -- MSBT's and NameplateSCT Reforged's filters are read as they stand (Events.lua, Foreign).
    LOG_STATUS_MSBT = "Reads MSBT's filter. Misses show as \"Avoided\" and the switches below do nothing. A fire "
        .. "totem hit can slip in now and then.",
    LOG_STATUS_NSCTR = "Reads NameplateSCT Reforged's filter. Misses show as \"Avoided\" and the switches below do "
        .. "nothing. A fire totem hit can slip in now and then.",
    LOG_STATUS_OK = "Active on \"My actions\".",
    LOG_STATUS_PET = "No numbers right now. This filter includes your pet. Dismiss it or go back to the HIVE filter.",
    LOG_RELOAD = "Reload to Apply",
    LOG_REPAIR_ROW = "Repair \"My actions\"",
    LOG_REPAIR_TIP = "Puts the filter back to your own actions in HIVE's colors and reloads.",
    PAGE_LOG = "Combat Log",
    SEC_LOG_LINES = "Extra Lines",
    -- Lines in the game's combat log window (not chat messages), each with its own switch.
    LOG_SWING_MISSES = "Missed Swings",
    LOG_SWING_MISSES_HINT = "",
    LOG_SWING_MISSES_TIP = "In the combat log, so Windfury can say why a swing did no damage.",
    LOG_SPELL_MISSES = "Missed Abilities",
    LOG_SPELL_MISSES_HINT = "",
    LOG_SPELL_MISSES_TIP = "In the combat log. Cards for missed interrupts and taunts need this.",
    LOG_EXTRA_ATTACKS = "Extra Attacks",
    LOG_EXTRA_ATTACKS_HINT = "",
    LOG_EXTRA_ATTACKS_TIP = "In the combat log. The extra attack cards need this.",
    LOG_SHIELD_HITS = "Retribution Aura Hits",
    LOG_SHIELD_HITS_HINT = "",
    LOG_SHIELD_HITS_TIP = "In the combat log, so aura and shield damage doesn't count as seal hits.",
    LOGCOLORS_RELOAD = "Reload Now",
    LOGCOLORS_LATER = "Later",
    SIDE = "Side",
    SHIFT_X = "Left / Right",
    SHIFT_Y = "Up / Down",
    MOVE_FRAMES_HINT = "Cards without a nameplate",
    RELEASES_FROM = "Releases from",
    PATTERN_HINT = "",
    COMBAT_HINT_HINT = "",
    TOTEM_HINT = "No Windfury Totem",
    TOTEM_HINT_HINT = "",
    TOTEM_HINT_TIP = "Also when a melee in your group is out of its range. Any shaman's totem counts, and it stays "
        .. "quiet while your own Air totem is another one.",
    IMBUE_HINT = "No Weapon Imbue",
    IMBUE_HINT_HINT = "",
    IMBUE_HINT_TIP = "In combat, and in dungeons and raids before the pull.",
    -- The reminders themselves stay English in every language, as NO BLESSING does (Reminders.lua).
    NO_WF_TOTEM = "NO WINDFURY TOTEM",
    WF_TOTEM_FAR = "TOTEM OUT OF RANGE",
    NO_IMBUE = "NO WEAPON IMBUE",

    MOVE_ON = "Unlocked. Drag to move, then Done or /hc lock.",
    MOVE_OFF = "Locked.",
    UNLOCK_COMBAT = "Not in combat. Try again after the fight.",
    RESTART_AFTER_UPDATE = "HIVE Combat was updated. Restart WoW once to load the new files.",
    -- Media.lua, after HOUSE_WAIT without the addon's own fonts.
    FONT_RESTART = "HIVE Combat was updated. Restart WoW once for the new font, a /reload isn't enough.",
    TRACE_ON = "Recording on.",
    TRACE_OFF = "Recording off.",
    TRACE_CLEARED = "Recording cleared.",
    NO_OPTIONS = "The settings window didn't open: %s",
    IN_COMBAT = "This menu doesn't open in combat, but /hc does.",
    HELP = "/hc opens settings · /hc guide · /hc preview · /hc unlock · /hc lock · /hc kb",
    HELP_DEV = "/hc opens settings · /hc guide · /hc test · /hc unlock · /hc lock · /hc kb · /hc status · /hc trace on|off|clear",
    ON = "on", OFF = "off",
    STATUS_1 = "Version %s, display %s, Windfury %s, seals %s (from %d), placement %s %d/%d, size %d%%",
    STATUS_2 = "Events: swing %s, target hits %s, combat text %s (game's floating combat text %s)",
    STATUS_3 = "Seen: %d swings, %d target hits (%d Holy, %d amounts secret), %d seal bursts, %d double swings, %d extra attack texts, %d Windfury spells, %d messages",
    STATUS_4 = "Target nameplate %s, font %s",
    STATUS_TRACE = "Recording %s (%d lines)",
    STATUS_LINES = "Combat log lines: %s",
    LINES_FORMAT = "not taken, combat log colors are not the game's defaults",
    LINES_FONT = "not taken, amount fonts have not loaded yet (restart the game once after an update)",
    LINES_WIDTHS = "not taken, this client lays lines out differently than expected",
    LINES_TIMESTAMP = "not taken, combat log shows timestamps",
    LINES_EVENTS = "not taken, combat log filter includes extra lines beyond \"My Actions\"",
    LINES_LOCALE = "not taken, amounts need an English client or a checked German or Spanish client",
    STATUS_WFLINES = "Windfury amount from the combat log (test): %s",
    TEST_WFLINES = "Windfury renderer test (%s): %s",
    LINES_READY = "taken in fights", LINES_OFF = "not taken (%s)",
    LINES_FAILED = ", stopped in the last fight after a hit without its line",
    PLATE_YES = "found", PLATE_NO = "missing",
    LAST_ERROR = "Last error: %s",

    -- The first start (Intro.lua): at most two short sentences a step. Each tile's own line: ClassGuide.lua, INTRO_CUE_*.
    INTRO_BUTTON = "Intro", INTRO_NEXT = "Next", INTRO_DONE = "Done", INTRO_SETTINGS = "Settings", INTRO_PLACE = "Unlock",
    INTRO_PLACE_TIP = "Drag things where you want them. Arrow keys nudge by 1 px, with Ctrl by 10.",
    INTRO_WELCOME = "Welcome",
    INTRO_TILE = "This is your tile.",
    INTRO_TILE_OFF = "This is your tile, but it's off right now. Settings turns it back on.",
    INTRO_CARD = "Your procs pop up as cards like this one. Your tile joins in once you have the talents for it.",
    INTRO_CARD_OFF = "Proc cards look like this, but they're off right now. Settings turns them back on.",
    INTRO_RELOAD_HEAD = "Combat log",
    INTRO_RELOAD = "HIVE reads damage from your combat log. One /reload sets it up and replaces the colors in your "
        .. "\"My actions\" filter.",
    INTRO_RELOAD_MAYBE = "HIVE reads damage from your combat log. If it isn't set up yet, one /reload does it and "
        .. "replaces the colors in your \"My actions\" filter.",
    INTRO_RELOAD_REPAIR = "Your \"My actions\" filter was changed, and HIVE can't read it anymore. One /reload puts "
        .. "HIVE's colors back.",
    INTRO_RELOAD_VERBOSE = "\"Use Verbose Mode\" is on in your combat log, and HIVE can't read that. One /reload "
        .. "switches it off.",
    INTRO_RELOAD_FOREIGN = "Your %s filter stays as it is.",
    INTRO_END_HEAD = "That's it",
    INTRO_END = "/hc opens the settings. Unlock lets you move things around.",
    HELP_INTRO = "/hc intro - replay the %s intro",
    SND_HAMMER = "Hammer of Wrath",
    SEC_EXTRA = "Extra Attacks",
    SND_HOJ = "Hand of Justice",
    SND_HOJ_TIP = "Quiet when Windfury hits on the same swing or another extra attack source is active.",
    SND_HAMMER_TIP = "Every time it's ready to use.",
    -- A shaman's reminders (Reminders.lua); the warnings themselves stay English, as NO BLESSING does.
    IMBUE_SOON = "IMBUE ENDS SOON",
    COVERAGE_TITLE = "WINDFURY",
    COVER_SELF = "YOU",
    IMBUE_SOON_OPT = "Imbue Ends Soon",
    IMBUE_SOON_HINT = "",
    IMBUE_SOON_TIP = "About a minute before your weapon imbue runs out.",
    COVERAGE = "Windfury Coverage",
    COVERAGE_HINT = "",
    COVERAGE_TIP = "Which melees have Windfury, from any shaman. Green rim is covered, red is out of range.",
    COVER_STYLE = "Coverage Style",
    COVER_STYLE_TIP = "Compact leaves out the names. From six melees on, the default spot always uses Compact.",
    COVER_STYLE_CARD = "Card",
    COVER_STYLE_COMPACT = "Compact",
    COVER_SELF_OPT = "Include Yourself",
    COVER_SELF_HINT = "",
    COVER_SELF_TIP = "Then it also shows when you're alone.",
    SEC_SHAMAN = "Shaman",
    SEC_SHAMAN_SHARED = "Totems & Weapon · All Specs",
    REDROP_OPT = "Totem Out of Range",
    SND_SEC_SEALS = "Paladin · Seals", SND_SEC_TWIST = "Paladin · Abilities", SND_SEC_SHAMAN = "Shaman · Totems & "
        .. "Weapon",
    SND_TOTEM = "Totem Warning",
    SND_TOTEM_TIP = "",
    SND_IMBUE = "Imbue Warning",
    SND_IMBUE_TIP = "",
    -- The window of /hc check (CheckWindow.lua).
    CHECK_TITLE = "DIAGNOSTIC REPORT",
    CHECK_LINES = "%d lines",
    CHECK_COPY = "Copy",
    CHECK_CLOSE = "Close",
    CHECK_KEYS = "Ctrl+C to copy",
    CHECK_PRESS = "Press Ctrl+C",
    PAGE_SCALE = "Sizes",
    SCALE_PREVIEW_FIT = "Preview scaled down",
    NAV_LAYOUT = "Layout",
    NAV_FEED = "Combat Feed",
    NAV_WARNINGS = "Warnings",
    TAB_SCALE = "Sizes",
    TAB_POSITION = "Position",
    TAB_STYLE = "Tile Look",
    TAB_CARDS = "General",
    TAB_EXTRA = "Extra Attacks",
    TAB_LOG = "Combat Log",
    GLOBAL_SCALE = "Overall",
    GLOBAL_SCALE_HINT = "",
    GLOBAL_SCALE_TIP = "Makes everything bigger or smaller at once. The sizes below come on top.",
    SCALE_TILES = "Class Tiles",
    SCALE_CARDS = "Proc Cards",
    GEAR_PROC_SCALE_TIP = "",
    TANK_CD_SCALE = "Tank Cooldowns",
    TANK_CD_SCALE_TIP = "",
    WARNING_SCALE = "Warnings",
    WARNING_SCALE_TIP = "Out of Melee and the mana warning too.",
    BANNER_SCALE_TIP = "",
    COMBAT_TIMER_SCALE_TIP = "",
    SEC_UNLOCK_GRID = "Grid & Docking",
    UNLOCK_GRID = "Grid",
    UNLOCK_GRID_TIP = "Only while unlocked.",
    UNLOCK_SNAP = "Snap to Grid",
    UNLOCK_SNAP_TIP = "Also snaps to the center lines. Hold Shift to drag freely.",
    UNLOCK_DOCK = "Magnet",
    UNLOCK_DOCK_TIP = "Frames stick together and then move as one. Hold Shift to skip it.",
    UNLOCK_DOCK_GAP = "Magnet Gap",
    UNLOCK_DOCK_GAP_TIP = "Space between two docked frames.",
    UNLOCK_NUDGE_TIP = "Arrow keys move the frame by 1 px, with Ctrl by 10 px.",
    MOVE_GRID = "Grid",
    MOVE_SNAP = "Snap",
    MOVE_MAGNET = "Magnet",
    MOVE_STATE_OFF = "Off",
    MOVE_DONE = "Done",
    MOVE_LINKED = "Linked",
    MOVE_FREE = "Free",
    MOVE_DETACH = "Detach",
    MOVE_ATTACH = "Reattach",
    MOVE_FOLLOW = "Follows %s",
    MOVE_HINT = "Drag to move · Shift skips grid and magnet",
    MOVE_LINK_HINT = "Follows your class tile · drag it to place it on its own",
    MOVE_FREE_HINT = "Stands on its own · Reattach brings it back to your class tile",
    MOVE_MAGNET_TIP = "Left-click turns it on or off, right-click changes the gap.",
    MOVE_SCALE_TIP = "The mouse wheel works too. Some elements share one size.",
    MOVE_MANUAL_HINT = "Drag it or click Detach to undock it",
    MOVE_DETACH_TIP = "Undocks only this group so you can place it on its own.",
    MOVE_ATTACH_TIP = "Puts this group back on your class tile.",
    MOVE_NAMES = "All Frames",
    MOVE_NAMES_TIP = "Pick a frame from the list, even if it's hidden behind another.",
    NAV_BACK = "Back",
    NAV_FORWARD = "Forward",
    NAV_ACTIVE = "Open your class tile",
    SEARCH_RETURN = "Back to results",
    SEARCH_NEXT = "Next result",
    SEARCH_OPEN = "Open",
    SEARCH_PLACEHOLDER = "Search settings",
    SEARCH_SOUNDS = "Search sounds",
    SEARCH_FONTS = "Search fonts",
    SEARCH_COUNT = "%d results",
    SEARCH_ONE = "1 result",
    SEARCH_EMPTY = "Nothing found for \"%s\"",
    SEARCH_EMPTY_HINT = "Try a spell, a buff or a word from the tile.",
    SEARCH_CLEAR_TIP = "Clear Search",

    -- 1.0 welcome screen, 5-section menu, independent switches, previews and calmer defaults.
    V1_MISSES = "Missed Interrupts & Taunts",
    V1_HOLY = "Holy Spells",
    V1_HOLY_TIP = "Hammer of Wrath at low target health. Exorcism and Holy Wrath against undead and demons.",
    V1_LAYOUT = "Layout",
    V1_WARN_ONLY = "Warnings Only",
    V1_WARN_ONLY_TIP = "Hides class tiles and proc cards. Warnings and missed interrupts or taunts stay.",
    V1_TEXT_SIZE = "Text Size",
    V1_TEXT_TIP = "Only in this window.",
    V1_NORMAL = "Normal",
    V1_BACK_TOP = "Back to Top",
    V1_LARGE = "Large",
    V1_PAUSED = "Paused",
    V1_BEFORE = "Before the Pull",
    V1_FIGHT = "In Combat",
    V1_AFTER = "After Combat",
    V1_RESTORE = "Restore Layout",
    V1_RESTORE_TIP = "Brings back the positions you had before the reset.",
    V1_APPLY_LAYOUT = "Reset Layout",
    V1_APPLY_LAYOUT_TIP = "Puts every frame back to its default spot. Your old layout is saved, so you can bring it "
        .. "back.",
    V1_LAYOUT_SAVED = "Your old positions are saved",
    V1_HORN = "Emergency Horn",
    V1_HORN_HINT = "You pull, a healer is dead or offline",
    V1_HORN_TIP = "Needs the pull light. Plays even with all other sounds off, but never for low mana alone.",
    V1_MOTION = "Animations",
    V1_MOTION_HINT = "",
    V1_MOTION_TIP = "Tiles move a little. Without it, warnings stand out more.",
    V1_PREVIEW = "Preview",
    V1_MISSES_PAUSED = "Misses are off",
    V1_CARDS_PAUSED = "Proc cards are off",
    V1_HOLY_PAUSED = "Holy spells are off",
    V1_WARNING_PAUSED = "Warnings Only is on",
    V1_PAUSED_HINT = "Paused by another switch. Your setting stays saved.",
    V1_NO_PREVIEW = "Nothing to show here for your spec.",
    V1_LAYOUT_PROMPT = "Try the default positions",
    V1_BEFORE_EMPTY = "Nothing to show before the pull. The pull light is off here, and Pre-Cast is off or doesn't "
        .. "fit your spec.",
    V1_AFTER_EMPTY = "Undermine Reals are turned off.",
    V1_PAUSED_BY = "Paused while %s is off",
    V1_NO_SPELL = "Your spec has no spell to pre-cast.",
    V1_LAYOUT_ACTIVE = "Default positions active",
    V1_PORT_HEAD = "New layout",
    V1_PORT_NOTE = "Everything you never moved has a new spot, your own spots stayed. If you change your mind later, the old layout is in the settings under %s.",
    V1_PORT_CHECK = "Take a look",
    V1_PORT_KEEP = "Keep it",
}

if GetLocale() == "deDE" then
    L.LEGACY_REMOVE = "Der alte Ordner HIVEProcs ist noch da, deshalb pausiert HIVE Combat. Beende WoW, lösche "
        .. "Interface/AddOns/HIVEProcs und starte das Spiel neu."
    L.LEGACY_OK = "Alles klar"
    L.LEGACY_CLICK = "Pausiert wegen HIVEProcs. Klick für Hilfe."
    L.NOT_READY = "Startet, sobald dieser Kampf vorbei ist."
    L.WF_DODGE = "Ausweichen"
    L.WF_PARRY = "Parieren"
    L.WF_MISS = "Verfehlt"
    L.WF_BLOCK = "Geblockt"
    L.WF_ABSORB = "Absorbiert"
    L.WF_RESIST = "Widerstanden"
    L.WF_REFLECT = "Reflektiert"
    L.WF_EVADE = "Entkommen"
    L.WF_IMMUNE = "Immun"
    L.WF_DEFLECT = "Abgelenkt"
    L.WF_AVOIDED = "Abgewehrt"
    L.WF_DIED = "Ziel tot"
    L.MISS_RESISTED = "Widerstanden"
    L.MISS_MISSED = "Verfehlt"
    L.MISS_DODGED = "Ausgewichen"
    L.MISS_PARRIED = "Pariert"
    L.MISS_IMMUNE = "Immun"
    L.MISS_REFLECTED = "Reflektiert"
    L.MISS_EVADED = "Entkommen"
    L.MISS_DEFLECTED = "Abgelenkt"
    L.MISS_AVOIDED = "Abgewehrt"
    L.CARD_SEALS = "SIEGEL"
    L.TEST = "Testen"
    L.DUMMY = "Trainingsattrappe"
    L.ENABLED_TIP = "Schadenskarten neben deinem Ziel. Verfehlte Unterbrecher und Spotts haben einen eigenen "
        .. "Schalter."
    L.SEALS = "Siegel-Procs"
    L.SEALS_TIP = "Eine Karte, wenn deine gespeicherten Kopien losgehen, mit Schaden und Treffern wie 2/3."
    L.MIN_PROCS_TIP = "Kleinere Entladungen bekommen keine Karte, ihr Ton spielt trotzdem."
    L.WHIFF = "0/3 zeigen"
    L.WHIFF_TIP = "Eine Karte auch dann, wenn keine deiner gespeicherten Command-Kopien trifft."
    L.MIN_1 = "Alle"
    L.WINDFURY_TIP = "Jeder Windfury-Treffer mit eigener Zahl, sonst der Grund ohne Schaden. Braucht den "
        .. "HIVE-Kampflog auf einem englischen, deutschen oder spanischen Client."
    L.WF_LINES = "Windfury-Betrag aus deinem Kampflog (Test)"
    L.WF_LINES_TIP = "Liest Windfury-Schaden aus deinen eigenen Kampflog-Zeilen, auch in Gruppen. /hc status sagt, was fehlt."
    L.POS_TIP = "Darüber stehen die Karten mitten in den Schadenszahlen."
    L.POS_LEFT = "Links"
    L.POS_TOP = "Darüber"
    L.POS_RIGHT = "Rechts"
    L.SCALE = "Größe"
    L.SCALE_TIP = ""
    L.NUMBER_DOT, L.PERCENT_GAP = ",", " "
    L.CARD_EXTRA = "Extra-Angriff"
    L.FALLBACK_TIP = "Zieh alles dahin, wo du es haben willst. Im Kampf sperrt es sich von selbst."
    L.MOVE = "Entsperren"
    L.LOCK = "Sperren"
    L.ANCHOR = "Karten ohne Namensplakette"
    L.TILE_SIZE = "Größe"
    L.TILE_SIZE_TIP = "Für die Klassenkacheln aller Specs."
    L.SEAL_CHIP = "Aktives Siegel"
    L.SEAL_CHIP_TIP = "Dein Siegel und wie lange es noch läuft. Im Kampf ohne Siegel wird das Feld grau mit rotem Rahmen."
    L.PALADIN_CUES = "Heilig-Zauber"
    L.PALADIN_CUES_SEC = "Heilig-Zauber · alle Specs"
    L.HAMMER = "Hammer des Zorns"
    L.HAMMER_TIP = "Leuchtet, sobald dein Ziel wenig genug Leben hat. Auf Abklingzeit gedimmt."
    L.EXORCISM = "Exorzismus"
    L.EXORCISM_TIP = "Nur gegen Untote und Dämonen. Auf Abklingzeit gedimmt."
    L.HOLY_WRATH = "Heiliger Zorn"
    L.HOLY_WRATH_TIP = "Nur gegen Untote und Dämonen. Auf Abklingzeit gedimmt."
    L.COMBAT_HINT = "Kein Segen"
    L.COMBAT_HINT_TIP = "NO BLESSING in Dungeons und Raids, draußen kurz beim Pull. Im Kampf zählt, was du beim "
        .. "Pull hattest."

    L.SEAL_STYLE = "Siegel-Anzeige"
    L.SEAL_STYLE_TIP = "Das Symbol sitzt links an der Kachel, die Kopfzeile oben drüber."
    L.SEAL_SIZE = "Siegel-Größe"
    L.SEAL_ALONE = "Größe ohne Kachel"
    L.SEAL_LINK = "In der Leiste wächst das Symbol mit der Kachel."
    L.SEAL_FIT = "Die Kopfzeile passt bis %s auf diese Kachel."
    L.SEAL_LABEL = "Symbol"
    L.SEAL_CAPTION = "Kopfzeile"
    L.SND_TWIST = "Zeit zu twisten"
    L.SND_TWIST_TIP = "Spielt, wenn du genug Kopien zum Wechseln hast. Bei unklarer Zählung bleibt es still."
    L.TWIST_TILE = "Twist-Kachel"
    L.TWIST = "Twist-Kachel"
    L.TWIST_TIP = "Braucht Unsealed Wrath. Auf An bleibt sie auch stehen, während deine Talente noch laden."
    L.PATTERN = "Twist-Muster"
    L.PATTERN_TIP = "3 / 3 stapelt beide Siegel. 3 / 1 stapelt dein Haupt-Siegel und wechselt nach einem Schlag "
        .. "direkt zurück."
    L.SEAL_A = "Haupt-Siegel"
    L.SEAL_B = "Zweites Siegel"
    L.AT_TIP = "So viele Kopien sammelst du vor dem Wechsel."
    L.TRACE = "Diagnose-Protokoll"
    L.TRACE_TIP = "Speichert die letzten 3000 gesehenen Kampfereignisse (Schläge, Zieltreffer und Zauber ohne Beträge) "
        .. "in den SavedVariables zur Fehlersuche. Aus wird nichts aufgezeichnet."
    L.HOLD_TIP = ""
    L.FONT = "Schriftart"
    L.FONT_TIP = "Für Proc-Karten. Geteilte Schriften deiner anderen Addons stehen hier auch."
    L.SND_SEAL1 = "1 Kopie geht los"
    L.SND_SEAL2 = "2 Kopien gehen los"
    L.SND_SEAL3 = "3 Kopien gehen los"
    L.SND_WINDFURY_TIP = ""
    L.SND_TIP = "Nur bei Seal of Command. Righteousness bleibt still."
    L.PLAY = "Hören"
    L.SOUND_CHANNEL = "Soundkanal"
    L.SOUND_CHANNEL_TIP = "Die Lautstärke stellst du in WoWs Sound-Optionen ein."
    L.CHANNEL_MASTER = "Gesamtlautstärke"
    L.CHANNEL_SFX = "Soundeffekte"
    L.CHANNEL_MUSIC = "Musik"
    L.CHANNEL_AMBIENCE = "Umgebungsgeräusche"
    L.CHANNEL_DIALOG = "Dialog"
    L.NONE = "Keiner"
    L.GROUP_GAME = "Spiel"
    L.GROUP_SHARED = "Andere Addons"
    L.RESET = "Alles zurücksetzen"
    L.RESET_CONFIRM = "Noch mal klicken"
    L.RESET_TIP = "Setzt alle Einstellungen auf Standard zurück."
    L.GLOW = "Effekt"
    L.GLOW_TIP = "Wie eine bereite Kachel auffällt."
    L.GLOW_PROC = "Proc Glow"
    L.GLOW_CORNERS = "Ecken"
    L.GLOW_RIM = "Dünner Rand"
    L.GLOW_NONE = "Aus"
    L.GLOW_COLOR = "Farbe"
    L.GLOW_COLOR_TIP = ""
    L.COLOR_WHITE = "Weiß"
    L.CRIT_TIP = "Bei 100 % ist die Zahl so groß wie bei einem normalen Treffer."
    L.TILE_LAYOUT, L.TILE_LAYOUT_CARD, L.TILE_LAYOUT_ROW = "Layout", "Karte", "Zeile"
    L.TILE_LAYOUT_TIP = "Karte zeigt das Wort über dem Symbol, Zeile daneben. Braucht ein /reload."
    L.ROW_HINT = "Fehlen dir die alten Kacheln? Als Zeile gibt es sie wieder: /hc, dann Layout, Kachel-Optik und dort Zeile."
    L.CRIT_STYLE, L.CRIT_STYLE_TIP = "Crit-Stil", "Wie Crits auf deinen Schadenskarten auffallen."
    L.CRIT_LINE, L.CRIT_STAR, L.CRIT_WORD, L.CRIT_SIZE = "Unterstrich", "Funke", "CRIT-Schild", "Nur größer"
    L.OPEN = "Einstellungen öffnen"
    L.ABOUT = "Proc-Karten, Klassenkacheln und Warnungen für deine Klasse und deine Talente."
    L.NAV_ALL, L.NAV_PALADIN, L.NAV_SHAMAN = "Alle Klassen", "Paladin", "Schamane"
    L.NAV_WARRIOR, L.NAV_DRUID, L.NAV_ROGUE, L.NAV_HUNTER, L.NAV_MAGE = "Krieger", "Druide", "Schurke", "Jäger", "Magier"
    L.NAV_WARLOCK, L.NAV_PRIEST = "Hexenmeister", "Priester"
    L.NEEDS = "Braucht %s"
    L.PAGE_MESSAGES, L.PAGE_PLACEMENT, L.PAGE_SOUNDS = "Meldungen", "Platzierung", "Töne"
    L.PAGE_LOOK = "Kachel-Optik"
    L.PAGE_RET, L.PAGE_ENH = "Vergeltung", "Verstärkung"
    L.SEC_REAL_SOUND = "Undermine Reals"
    L.SND_REAL_LOOT = "Real looten"
    L.SND_REAL_LOOT_TIP = ""
    L.SLIDER_RESET_TIP = "Rechtsklick setzt zurück."
    L.SLIDER_OFF = "Aus"
    L.KEYBIND_CLEAR_TIP = "Rechtsklick löscht sie."
    L.SHIFT_X_TIP = ""
    L.SHIFT_Y_TIP = ""
    L.SEAL_SIZE_TIP = "Die Kopfzeile wächst nur, solange die Kachel Platz hat."
    L.GUIDE_SPECS_FMT, L.GUIDE_SPEC_ONE, L.GUIDE_YOUR_CLASS = "%d Specs", "1 Spec", "Deine Klasse"
    L.ADDONS_STATUS_ON, L.ADDONS_STATUS_OFF = "Aktiv", "Pausiert"
    L.ADDONS_COMMANDS = "/hc  ·  /hc guide  ·  /hc unlock"
    L.SPEC_HINT_ANCHOR = "Warnungen"
    L.REMINDERS_ANCHOR = "Schamanen-Warnungen"
    L.COVERAGE_ANCHOR = "Windfury-Abdeckung"
    L.SHIELD_ANCHOR = "Schamanen-Schild"
    L.RANGE_ANCHOR = "Nahkampfreichweite"
    L.MOVER_DRAG_TIP = "Ziehen verschiebt · Shift ohne Raster · /hc lock, wenn alles passt"
    L.MOVER_DOCKED_TIP = "Folgt deiner Klassenkachel · beim Ziehen löst es sich"
    L.SEC_SHOWN, L.SEC_TEXT, L.SEC_NAMEPLATE = "Anzeige", "Text", "An der Namensplakette"
    L.SEC_SEALS, L.SEC_TWIST = "Siegel", "Twist"
    L.SEC_TILE_LAYOUT = "Reihenfolge"
    L.TILE_SIDE_DOCK = "Seiten-Kacheln"
    L.TILE_SIDE_DOCK_TIP = "Auf welcher Seite deiner Klassenkachel sie sitzen. Was du in /hc unlock verschoben "
        .. "hast, bleibt dort."
    L.TILE_DOCK_BALANCED = "Ausgewogen"
    L.TILE_DOCK_FREE = "Frei"
    L.TILE_DOCK_HINT = "Mit „Frei“ verschiebst du die Gruppen einzeln."
    L.TILE_ORDER_RESET = "Zurücksetzen"
    L.TILE_ORDER_TIP = "Mit den Pfeilen tauschst du zwei Plätze. Änderungen im Kampf gelten ab Kampfende."
    L.TILE_ORDER_HOLY = "Heilig-Zauber"
    L.TILE_ORDER_FURY = "Furor-Kachel"
    L.TILE_ORDER_WTANK = "Schutz-Kachel"
    L.TILE_ORDER_BEAR = "Bären-Kachel"
    L.ANCHOR_SIDE_HOLY = "Heilig-Zauber"
    L.ANCHOR_SIDE_PROTAURAS = "Redoubt & Reckoning"
    L.SEC_RELEASES, L.SEC_ROTATION, L.SEC_TILE = "Siegel-Entladungen", "Twisten", "Kachel"
    L.SEC_HIGHLIGHT, L.SEC_ACTIVE_SEAL = "Hervorhebung", "Aktives Siegel"
    L.FOOT_HINT = "/hc oder Optionen > AddOns"
    L.SHOW_PROCS = "Proc-Karten"
    L.SHOW_PROCS_HINT = ""
    L.SHOW_WINDFURY = "Windfury"
    L.MELEE_RANGE = "Außer Nahkampf"
    L.MELEE_RANGE_HINT = ""
    L.MELEE_RANGE_TIP = "Auto warnt Krieger und Schurken den ganzen Kampf, alle anderen ab dem ersten "
        .. "Nahkampftreffer. An gilt ab dem Pull."
    L.SEC_PVP = "PvP"
    L.PVP_HIDE_TARGET_CHIPS = "Keine Debuff-Warnungen im PvP"
    L.PVP_HIDE_TARGET_CHIPS_TIP = "Schlachtfelder, Arenen, Duelle und feindliche Spieler."
    L.MELEE_RANGE_PVP_OFF = "Kein „Außer Nahkampf“ im PvP"
    L.MELEE_RANGE_PVP_OFF_TIP = "Schlachtfelder, Arenen, Duelle und feindliche Spieler."
    L.CLEARCAST_OOC = "Freizaubern außerhalb des Kampfs"
    L.CLEARCAST_OOC_TIP = "Proc und Restzeit bleiben nach dem Kampf stehen. Gilt für alle Specs, die ihn haben."
    L.OUT_OF_MELEE = "AUSSER NAHKAMPF"
    L.MINIMAP = "Minimap-Knopf"
    L.SEC_MINIMAP = "Minimap"
    L.MINIMAP_HINT = ""
    L.MINIMAP_TIP = "Klick öffnet die Einstellungen, Ziehen schiebt ihn am Rand entlang."
    L.MINIMAP_CLICK = "Linksklick: Einstellungen"
    L.MINIMAP_RIGHT = "Rechtsklick: Entsperren / Sperren"
    L.MINIMAP_SHIFT = "Shift-Klick: Vorschau"
    L.MINIMAP_DRAG = "Ziehen: Verschieben"
    L.SHOW_SEALS = "Siegelkarten"
    L.SHOW_SEALS_HINT = ""
    L.ALL_SEALS = "Einzelne Treffer"
    L.ALL_SEALS_HINT = ""
    L.ALL_SEALS_TIP = "Eine Karte für jeden Siegel-Treffer, nicht nur für Entladungen. Unklare Heilig-Treffer "
        .. "bekommen keine."
    L.CRIT_LARGER = "Größere Crits"
    L.HOLD_FOR = "Dauer"
    L.LOG_TIP = "Ändert beim Logout oder /reload deinen Filter „Meine Aktionen“ und schaltet „Volltextmodus "
        .. "verwenden“ aus. „Kampflog: Standard“ holt Blizzards Version zurück."
    L.LOG_STATUS_RELOAD = "Noch nicht aktiv. Dein nächster /reload oder Logout schaltet ihn ein."
    L.LOG_STATUS_FILTER = "Gerade keine Zahlen. Wähl oben im Kampflog „Meine Aktionen“."
    L.LOG_HINT_TITLE = "HIVE: Zahlen pausiert"
    L.LOG_HINT_SEALS = "HIVE: Siegel-Sounds aus"
    L.LOG_HINT_OVERPOWER = "HIVE: Overpower-Log aus"
    L.LOG_HINT = "Dein Kampflog steht nicht auf „%s“. Ein Klick stellt ihn zurück."
    L.LOG_HINT_BTN = "Auf „%s“ stellen"
    L.LOG_HINT_REPAIR = "Dein Kampflog-Filter „%s“ wurde umbenannt. Ein Klick repariert ihn und lädt neu."
    L.LOG_HINT_REPAIR_CHANGED = "Dein Kampflog-Filter „%s“ wurde geändert. Ein Klick repariert ihn und lädt neu."
    L.LOG_HINT_REPAIR_VERBOSE = "In „%s“ ist „Volltextmodus verwenden“ an. Ein Klick schaltet ihn aus und lädt neu. "
        .. "NameplateSCT Reforged bleibt unberührt."
    L.LOG_HINT_REPAIR_UNDONE = "Beim Neuladen ging dein Kampflog-Filter „%s“ verloren. Schalte alle anderen Addons aus und klick noch mal. "
        .. "Kommen dann Zahlen, schalte die Addons einzeln wieder ein, bis es wieder passiert."
    L.LOG_HINT_REPAIR_UNSAVED = "WoW speichert deinen Kampflog-Filter „%s“ nicht. Beende WoW und lösche die Blizzard_CombatLog-Dateien unter "
        .. "WTF > Account > dein Account > SavedVariables. Das setzt alle deine Kampflog-Filter zurück."
    L.LOG_HINT_REPAIR_BTN = "Reparieren & /reload"
    L.LOG_HINT_RESET = "Dein Kampflog-Filter „%s“ fehlt. Öffne Kampflog-Einstellungen > Filter > „Kampflog: "
        .. "Standard“ und mach /reload."
    L.LOG_HINT_OK = "Klar"
    L.LOG_HINT_MINE = "Meine Aktionen"
    L.LOG_HINT_SUB = "Rechtsklick blendet das aus."
    L.LOG_STATUS_REPAIR_RENAMED = "Gerade keine Zahlen. Dein Filter „Meine Aktionen“ wurde umbenannt. Klick "
        .. "außerhalb des Kampfs auf „Reparieren & /reload“."
    L.LOG_STATUS_REPAIR_CHANGED = "Gerade keine Zahlen. Dein Filter „Meine Aktionen“ wurde geändert. Klick "
        .. "außerhalb des Kampfs auf „Reparieren & /reload“."
    L.LOG_STATUS_REPAIR_VERBOSE = "Gerade keine Zahlen. „Volltextmodus verwenden“ ist an. Klick auf „Reparieren & "
        .. "/reload“ oder nimm den Haken unter „Format“ raus."
    L.LOG_STATUS_REPAIR_UNDONE = "Beim Neuladen ging dein Filter verloren. Schalte alle anderen Addons aus, reparier ihn "
        .. "noch mal und schalte sie einzeln wieder ein."
    L.LOG_STATUS_REPAIR_UNSAVED = "WoW speichert deinen Filter nicht. Beende WoW und lösche die Blizzard_CombatLog-Dateien in "
        .. "SavedVariables. Das setzt alle Filter zurück."
    L.LOG_STATUS_VERBOSE = "Gerade keine Zahlen. Nimm in den Kampflog-Optionen unter „Format“ den Haken bei "
        .. "„Volltextmodus verwenden“ raus."
    L.LOG_STATUS_TIMESTAMPS = "Gerade keine Zahlen. Nimm in den Kampflog-Optionen unter „Format“ den Haken bei "
        .. "„Zeitstempel anzeigen“ raus."
    L.LOG_STATUS_UNSUPPORTED = "Gerade keine Zahlen. Diesen Filter kann HIVE nicht einfärben. „Kampflog: Standard“ "
        .. "holt Blizzards Filter zurück."
    L.LOG_STATUS_NOADDON = "Gerade keine Zahlen. Blizzards Kampflog ist nicht geladen, vielleicht hat ein anderes "
        .. "Addon ihn abgeschaltet."
    L.LOG_STATUS_MSBT = "Liest den Filter von MSBT. Fehlschläge heißen „Abgewehrt“, die Schalter unten tun nichts. "
        .. "Ab und zu rutscht ein Feuertotem-Treffer mit rein."
    L.LOG_STATUS_NSCTR = "Liest den Filter von NameplateSCT Reforged. Fehlschläge heißen „Abgewehrt“, die Schalter "
        .. "unten tun nichts. Ab und zu rutscht ein Feuertotem-Treffer mit rein."
    L.LOG_STATUS_OK = "Aktiv auf „Meine Aktionen“."
    L.LOG_STATUS_PET = "Gerade keine Zahlen. Dieser Filter zählt deinen Begleiter mit. Schick ihn weg oder nimm "
        .. "wieder den HIVE-Filter."
    L.LOG_RELOAD = "Zum Anwenden neu laden"
    L.LOG_REPAIR_ROW = "„Meine Aktionen“ reparieren"
    L.LOG_REPAIR_TIP = "Stellt den Filter wieder auf deine eigenen Aktionen in HIVE-Farben und lädt neu."
    L.PAGE_LOG = "Kampflog"
    L.SEC_LOG_LINES = "Zusätzliche Zeilen"
    L.LOG_SWING_MISSES = "Verfehlte Schläge"
    L.LOG_SWING_MISSES_HINT = ""
    L.LOG_SWING_MISSES_TIP = "Im Kampflog, damit Windfury sagen kann, warum ein Schlag keinen Schaden gemacht hat."
    L.LOG_SPELL_MISSES = "Verfehlte Fähigkeiten"
    L.LOG_SPELL_MISSES_HINT = ""
    L.LOG_SPELL_MISSES_TIP = "Im Kampflog. Die Karten für verfehlte Unterbrecher und Spotts brauchen das."
    L.LOG_EXTRA_ATTACKS = "Extra-Angriffe"
    L.LOG_EXTRA_ATTACKS_HINT = ""
    L.LOG_EXTRA_ATTACKS_TIP = "Im Kampflog. Die Karten für Extra-Angriffe brauchen das."
    L.LOG_SHIELD_HITS = "Treffer der Vergeltungsaura"
    L.LOG_SHIELD_HITS_HINT = ""
    L.LOG_SHIELD_HITS_TIP = "Im Kampflog, damit Aura- und Schildschaden nicht als Siegel-Treffer zählt."
    L.LOGCOLORS_RELOAD = "Jetzt neu laden"
    L.LOGCOLORS_LATER = "Später"
    L.SIDE = "Seite"
    L.SHIFT_X = "Links / Rechts"
    L.SHIFT_Y = "Hoch / Runter"
    L.MOVE_FRAMES_HINT = "Karten ohne Namensplakette"
    L.RELEASES_FROM = "Entladungen ab"
    L.PATTERN_HINT = ""
    L.COMBAT_HINT_HINT = ""
    L.TOTEM_HINT = "Kein Windfury Totem"
    L.TOTEM_HINT_HINT = ""
    L.TOTEM_HINT_TIP = "Auch wenn ein Nahkämpfer außer Reichweite steht. Jedes Schamanen-Totem zählt, und mit einem "
        .. "anderen Lufttotem von dir bleibt es still."
    L.IMBUE_HINT = "Keine Waffenverzauberung"
    L.IMBUE_HINT_HINT = ""
    L.IMBUE_HINT_TIP = "Im Kampf, in Dungeons und Raids auch schon vor dem Pull."
    L.MOVE_ON = "Entsperrt. Zieh alles an seinen Platz, dann Fertig oder /hc lock."
    L.MOVE_OFF = "Gesperrt."
    L.UNLOCK_COMBAT = "Geht nicht im Kampf. Probier es danach noch mal."
    L.RESTART_AFTER_UPDATE = "HIVE Combat wurde aktualisiert. Starte WoW einmal neu, damit die neuen Dateien laden."
    L.FONT_RESTART = "HIVE Combat wurde aktualisiert. Starte WoW einmal neu für die neue Schrift, ein /reload "
        .. "reicht nicht."
    L.TRACE_ON = "Aufzeichnung an."
    L.TRACE_OFF = "Aufzeichnung aus."
    L.TRACE_CLEARED = "Aufzeichnung geleert."
    L.NO_OPTIONS = "Das Einstellungsfenster ging nicht auf: %s"
    L.IN_COMBAT = "Dieses Menü geht im Kampf nicht auf, /hc aber schon."
    L.HELP = "/hc Einstellungen · /hc guide · /hc preview · /hc unlock · /hc lock · /hc kb"
    L.HELP_DEV = "/hc Einstellungen · /hc guide · /hc test · /hc unlock · /hc lock · /hc kb · /hc status · /hc trace on|off|clear"
    L.ON, L.OFF = "an", "aus"
    L.RANGE_ON, L.RANGE_OFF = "An", "Aus"
    L.STATUS_1 = "Version %s, Anzeige %s, Windfury %s, Siegel %s (ab %d), Platzierung %s %d/%d, Größe %d%%"
    L.STATUS_2 = "Ereignisse: Swing %s, Zieltreffer %s, Kampftext %s (Kampftext des Spiels %s)"
    L.STATUS_3 = "Gesehen: %d Swings, %d Zieltreffer (%d Heilig, %d Beträge secret), %d Siegel-Bursts, %d Doppel-Swings, %d Extra-Attack-Texte, %d Windfury-Zauber, %d Meldungen"
    L.STATUS_4 = "Ziel-Namensplakette %s, Schrift %s"
    L.STATUS_TRACE = "Aufzeichnung %s (%d Zeilen)"
    L.STATUS_LINES = "Kampflog-Zeilen: %s"
    L.LINES_FORMAT = "nicht genutzt, das Kampflog hat nicht die Standardfarben des Spiels"
    L.LINES_FONT = "nicht genutzt, die Betrags-Schriften sind noch nicht geladen (nach einem Update einmal neu starten)"
    L.LINES_WIDTHS = "nicht genutzt, dieser Client setzt Zeilen anders als erwartet"
    L.LINES_TIMESTAMP = "nicht genutzt, das Kampflog zeigt Zeitstempel"
    L.LINES_EVENTS = "nicht genutzt, der Filter zeigt mehr als „Meine Aktionen“ im Standard"
    L.LINES_LOCALE = "nicht genutzt, Beträge brauchen einen englischen oder geprüften deutschen bzw. spanischen Client"
    L.STATUS_WFLINES = "Windfury-Betrag aus dem Kampflog (Test): %s"
    L.TEST_WFLINES = "Windfury-Anzeigetest (%s): %s"
    L.LINES_READY, L.LINES_OFF = "im Kampf genutzt", "nicht genutzt (%s)"
    L.LINES_FAILED = ", im letzten Kampf nach einem Treffer ohne seine Zeile gestoppt"
    L.PLATE_YES, L.PLATE_NO = "da", "fehlt"
    L.LAST_ERROR = "Letzter Fehler: %s"
    L.INTRO_BUTTON, L.INTRO_NEXT, L.INTRO_DONE = "Intro", "Weiter", "Fertig"
    L.INTRO_SETTINGS, L.INTRO_PLACE = "Einstellungen", "Entsperren"
    L.INTRO_PLACE_TIP = "Zieh alles dahin, wo du es haben willst. Pfeiltasten schieben um 1 px, mit Strg um 10."
    L.INTRO_WELCOME = "Willkommen"
    L.INTRO_TILE = "Das ist deine Kachel."
    L.INTRO_TILE_OFF = "Das ist deine Kachel, gerade ist sie aus. In den Einstellungen machst du sie wieder an."
    L.INTRO_CARD = "Deine Procs siehst du auf Karten wie dieser. Deine Kachel kommt dazu, sobald du die Talente dafür hast."
    L.INTRO_CARD_OFF = "So sehen Proc-Karten aus, gerade sind sie aus. In den Einstellungen machst du sie wieder an."
    L.INTRO_RELOAD_HEAD = "Kampflog"
    L.INTRO_RELOAD = "HIVE liest den Schaden aus deinem Kampflog. Ein /reload richtet ihn ein und ersetzt die Farben im "
        .. "Filter „Meine Aktionen“."
    L.INTRO_RELOAD_MAYBE = "HIVE liest den Schaden aus deinem Kampflog. Fehlt er noch, richtet ein /reload ihn ein und "
        .. "ersetzt die Farben im Filter „Meine Aktionen“."
    L.INTRO_RELOAD_REPAIR = "Dein Filter „Meine Aktionen“ wurde geändert, und HIVE kann ihn nicht mehr lesen. Ein /reload "
        .. "holt die HIVE-Farben zurück."
    L.INTRO_RELOAD_VERBOSE = "In deinem Kampflog ist „Volltextmodus verwenden“ an, den kann HIVE nicht lesen. Ein /reload "
        .. "schaltet ihn aus."
    L.INTRO_RELOAD_FOREIGN = "Dein Filter von %s bleibt, wie er ist."
    L.INTRO_END_HEAD = "Das war's"
    L.INTRO_END = "/hc öffnet die Einstellungen. Mit „Entsperren“ verschiebst du deine Anzeigen."
    L.HELP_INTRO = "/hc intro - Intro von %s noch einmal zeigen"
    L.SND_HAMMER = "Hammer des Zorns"
    L.SEC_EXTRA = "Extra-Angriffe"
    L.SND_HOJ = "Hand of Justice"
    L.SND_HOJ_TIP = "Bleibt still, wenn im selben Schlag Windfury trifft oder du noch eine andere Quelle für "
        .. "Extra-Angriffe hast."
    L.SND_HAMMER_TIP = "Jedes Mal, wenn er bereit ist."
    L.IMBUE_SOON_OPT = "Verzauberung läuft aus"
    L.IMBUE_SOON_HINT = ""
    L.IMBUE_SOON_TIP = "Etwa eine Minute, bevor deine Waffenverzauberung ausläuft."
    L.COVER_SELF = "DU"
    L.COVERAGE = "Windfury-Abdeckung"
    L.COVERAGE_HINT = ""
    L.COVERAGE_TIP = "Welche Nahkämpfer Windfury haben, egal von welchem Schamanen. Grüner Rand heißt ja, roter "
        .. "heißt außer Reichweite."
    L.COVER_STYLE = "Stil der Abdeckung"
    L.COVER_STYLE_TIP = "Kompakt lässt die Namen weg. Ab sechs Nahkämpfern gilt am Standardplatz immer Kompakt."
    L.COVER_STYLE_CARD = "Karte"
    L.COVER_STYLE_COMPACT = "Kompakt"
    L.COVER_SELF_OPT = "Dich selbst zeigen"
    L.COVER_SELF_HINT = ""
    L.COVER_SELF_TIP = "Dann erscheint sie auch, wenn du allein unterwegs bist."
    L.SEC_SHAMAN = "Schamane"
    L.SEC_SHAMAN_SHARED = "Totems & Waffe · alle Specs"
    L.REDROP_OPT = "Totem außer Reichweite"
    L.SND_SEC_SEALS, L.SND_SEC_TWIST, L.SND_SEC_SHAMAN = "Paladin · Siegel", "Paladin · Fähigkeiten", "Schamane · Totems & Waffe"
    L.SND_TOTEM = "Totem-Warnung"
    L.SND_TOTEM_TIP = ""
    L.SND_IMBUE = "Verzauberungs-Warnung"
    L.SND_IMBUE_TIP = ""
    L.CHECK_TITLE = "DIAGNOSEBERICHT"
    L.CHECK_LINES = "%d Zeilen"
    L.CHECK_COPY = "Kopieren"
    L.CHECK_CLOSE = "Schließen"
    L.CHECK_KEYS = "Strg+C kopiert"
    L.CHECK_PRESS = "Strg+C drücken"
    L.PAGE_SCALE = "Größen"
    L.SCALE_PREVIEW_FIT = "Vorschau verkleinert"
    L.NAV_LAYOUT = "Layout"
    L.NAV_FEED = "Kampf-Meldungen"
    L.NAV_WARNINGS = "Warnungen"
    L.TAB_SCALE = "Größen"
    L.TAB_POSITION = "Position"
    L.TAB_STYLE = "Kachel-Optik"
    L.TAB_CARDS = "Allgemein"
    L.TAB_EXTRA = "Extra-Angriffe"
    L.TAB_LOG = "Kampflog"
    L.GLOBAL_SCALE = "Gesamt"
    L.GLOBAL_SCALE_HINT = ""
    L.GLOBAL_SCALE_TIP = "Macht alles auf einmal größer oder kleiner. Die Größen darunter kommen noch dazu."
    L.SCALE_TILES = "Klassenkacheln"
    L.SCALE_CARDS = "Proc-Karten"
    L.GEAR_PROC_SCALE_TIP = ""
    L.TANK_CD_SCALE = "Tank-Cooldowns"
    L.TANK_CD_SCALE_TIP = ""
    L.WARNING_SCALE = "Warnungen"
    L.WARNING_SCALE_TIP = "Auch Außer Nahkampf und die Mana-Warnung."
    L.BANNER_SCALE_TIP = ""
    L.COMBAT_TIMER_SCALE_TIP = ""
    L.SEC_UNLOCK_GRID = "Raster & Andocken"
    L.UNLOCK_GRID = "Raster"
    L.UNLOCK_GRID_TIP = "Nur im Entsperrmodus."
    L.UNLOCK_SNAP = "Am Raster einrasten"
    L.UNLOCK_SNAP_TIP = "Rastet auch an den Mittellinien ein. Mit Shift ziehst du frei."
    L.UNLOCK_DOCK = "Magnet"
    L.UNLOCK_DOCK_TIP = "Rahmen haften aneinander und bewegen sich dann zusammen. Mit Shift ziehst du frei."
    L.UNLOCK_DOCK_GAP = "Magnet-Abstand"
    L.UNLOCK_DOCK_GAP_TIP = "Platz zwischen zwei angedockten Rahmen."
    L.UNLOCK_NUDGE_TIP = "Pfeiltasten schieben den Rahmen um 1 px, mit Strg um 10 px."
    L.MOVE_GRID = "Raster"
    L.MOVE_SNAP = "Einrasten"
    L.MOVE_MAGNET = "Magnet"
    L.MOVE_STATE_OFF = "Aus"
    L.MOVE_DONE = "Fertig"
    L.MOVE_LINKED = "Angeheftet"
    L.MOVE_FREE = "Frei"
    L.MOVE_DETACH = "Lösen"
    L.MOVE_ATTACH = "Anheften"
    L.MOVE_FOLLOW = "Folgt %s"
    L.MOVE_HINT = "Ziehen verschiebt · Shift ohne Raster und Magnet"
    L.MOVE_LINK_HINT = "Folgt deiner Klassenkachel · beim Ziehen löst es sich"
    L.MOVE_FREE_HINT = "Steht für sich · Anheften bringt es zurück an die Klassenkachel"
    L.MOVE_MAGNET_TIP = "Linksklick schaltet an und aus, Rechtsklick ändert den Abstand."
    L.MOVE_SCALE_TIP = "Geht auch mit dem Mausrad. Manche Elemente teilen sich eine Größe."
    L.MOVE_MANUAL_HINT = "Ziehen oder Lösen dockt es ab"
    L.MOVE_DETACH_TIP = "Dockt nur diese Gruppe ab, damit du sie einzeln platzieren kannst."
    L.MOVE_ATTACH_TIP = "Hängt diese Gruppe wieder an deine Klassenkachel."
    L.MOVE_NAMES = "Alle Rahmen"
    L.MOVE_NAMES_TIP = "Wähl einen Rahmen aus der Liste, auch wenn er hinter einem anderen liegt."
    L.NAV_BACK = "Zurück"
    L.NAV_FORWARD = "Vorwärts"
    L.NAV_ACTIVE = "Eigene Klassenkachel öffnen"
    L.SEARCH_RETURN = "Zurück zu den Treffern"
    L.SEARCH_NEXT = "Nächster Treffer"
    L.SEARCH_OPEN = "Öffnen"
    L.SEARCH_PLACEHOLDER = "Einstellung suchen"
    L.SEARCH_SOUNDS = "Ton suchen"
    L.SEARCH_FONTS = "Schrift suchen"
    L.SEARCH_COUNT = "%d Treffer"
    L.SEARCH_ONE = "1 Treffer"
    L.SEARCH_EMPTY = "Nichts gefunden für „%s“"
    L.SEARCH_EMPTY_HINT = "Probier einen Zauber, einen Buff oder ein Wort von der Kachel."
    L.SEARCH_CLEAR_TIP = "Suche leeren"

    L.V1_MISSES = "Verfehlte Unterbrecher & Spotts"
    L.V1_HOLY = "Heilig-Zauber"
    L.V1_HOLY_TIP = "Hammer des Zorns bei wenig Zielleben. Exorzismus und Heiliger Zorn gegen Untote und Dämonen."
    L.V1_LAYOUT = "Layout"
    L.V1_WARN_ONLY = "Nur Warnungen"
    L.V1_WARN_ONLY_TIP = "Blendet Klassenkacheln und Proc-Karten aus. Warnungen und verfehlte Unterbrecher und "
        .. "Spotts bleiben."
    L.V1_TEXT_SIZE = "Schriftgröße"
    L.V1_TEXT_TIP = "Nur in diesem Fenster."
    L.V1_NORMAL = "Normal"
    L.V1_BACK_TOP = "Nach oben"
    L.V1_LARGE = "Groß"
    L.V1_PAUSED = "Pausiert"
    L.V1_BEFORE = "Vor dem Pull"
    L.V1_FIGHT = "Im Kampf"
    L.V1_AFTER = "Nach dem Kampf"
    L.V1_RESTORE = "Layout zurück"
    L.V1_RESTORE_TIP = "Holt deine Positionen von vor dem Zurücksetzen zurück."
    L.V1_APPLY_LAYOUT = "Layout zurücksetzen"
    L.V1_APPLY_LAYOUT_TIP = "Stellt alle Rahmen auf ihren Standardplatz. Dein altes Layout wird gespeichert, du "
        .. "kannst es also zurückholen."
    L.V1_LAYOUT_SAVED = "Deine alten Positionen sind gespeichert"
    L.V1_HORN = "Notfallhupe"
    L.V1_HORN_HINT = "Du pullst, ein Heiler ist tot oder offline"
    L.V1_HORN_TIP = "Braucht die Pull-Ampel. Hupt auch, wenn alle anderen Töne aus sind, aber nie nur wegen wenig "
        .. "Mana."
    L.V1_MOTION = "Animationen"
    L.V1_MOTION_HINT = ""
    L.V1_MOTION_TIP = "Kacheln bewegen sich leicht. Ohne fallen Warnungen mehr auf."
    L.V1_PREVIEW = "Vorschau"
    L.V1_MISSES_PAUSED = "Fehlschläge sind aus"
    L.V1_CARDS_PAUSED = "Proc-Karten sind aus"
    L.V1_HOLY_PAUSED = "Heilig-Zauber sind aus"
    L.V1_WARNING_PAUSED = "Nur Warnungen ist an"
    L.V1_PAUSED_HINT = "Pausiert durch einen anderen Schalter. Deine Einstellung bleibt gespeichert."
    L.V1_NO_PREVIEW = "Hier gibt es für deinen Spec nichts zu zeigen."
    L.V1_LAYOUT_PROMPT = "Standardpositionen ausprobieren"
    L.V1_BEFORE_EMPTY = "Vor dem Pull gibt es nichts zu zeigen. Die Pull-Ampel ist hier aus, und Pre-Cast ist aus "
        .. "oder passt nicht zu deinem Spec."
    L.V1_AFTER_EMPTY = "Undermine Reals sind ausgeschaltet."
    L.V1_PAUSED_BY = "Pausiert, solange %s aus ist"
    L.V1_NO_SPELL = "Dein Spec hat keinen Zauber zum Vorcasten."
    L.V1_LAYOUT_ACTIVE = "Standardpositionen aktiv"
    L.V1_PORT_HEAD = "Neues Layout"
    L.V1_PORT_NOTE = "Alles, was du nie verschoben hast, hat einen neuen Platz, deine eigenen Plätze sind geblieben. Das alte Layout findest du auch später noch in den Einstellungen unter %s."
    L.V1_PORT_CHECK = "Ansehen"
    L.V1_PORT_KEEP = "Passt so"
end

ns.L = L
