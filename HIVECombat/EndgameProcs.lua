-- EndgameProcs.lua: Potions & Buffs,
-- WoW Forever (Interface 16001).
--
-- A small signet per gear proc (weapon enchant, weapon proc or Tier 0/0.5 set bonus) or active combat potion that puts
-- a buff on you — shown during combat, on pre-pot before a pull and out of combat after a fight while the buff is still
-- running (visible through chain pulls; WoW Forever combat potions in all ranks). No card, no words: a small
-- piece of information, not one in your face.
-- The enchants with a buff on the player that are in the game (wowsims/forever 5e73ab8, enchants.go, spells_auto_gen.go;
-- wago.tools wowf SpellItemEnchantment 1.60.1.71037 and .71139, identical):
--   Crusader 1900 -> Holy Strength 20007   Insight 8216 -> Insight 1299796   Revelation 8217 -> a buff per class
-- Not here: the Grand enchants (Crusader 7940, Inquisitor 7943, Arcanist 7941, Sorcerer 7942) stand in the game's data,
-- but they have not been seen in the game.
-- Recovery (8721) heals 5 % at once and leaves no buff to show.
-- and the weapons whose own proc does (item ID; wowsims/forever ee6d5076 / 362ce26 db.json,
-- stat_bonus_procs_auto_gen.go, items_weapons.go, items_blackblade_of_shahram.go;
-- wago wowf Item/ItemEffect/SpellDuration 1.60.1.71139 / .71346):
--   Destiny 647 -> Destiny 17152 (+200 Str, 12 s in Forever)
--   Arcanite Champion 12790 -> Strength of the Champion 16916 (+120 Str, 30 s)
--   Felstriker 12590 -> Felstriker 16551 (100% crit & hit, 3 s)
--   Blackblade of Shahram 12592 -> Fist of Shahram 16601 (+30% melee haste, 8 s; cast on the wearer by the summoned
--     guardian Shahram 16602 since Forever hotfix 114378; Will 16598 and Blessing 16599 are left out on purpose)
--   Flame Wrath 11809 -> Flame Wrath 16560 (15 s Fire Shield + Fire Resist self-buff on proc; separate from the 16559 AoE hit)
--   Eskhandar's Right Claw 18203 -> Eskhandar's Rage 22640 (+10% melee haste, 6 s; Onyxia, ImplicitTarget 1)
--   Hexcalibur 278661 -> Hexcalibur 1308843 (+50 Spell Damage & Healing, 10 s; Phase-1 raid, ImplicitTarget 1)
--   Quel'Serrar 18348 -> Sanctuary 22850 (+13 Defense, +300 Armor, +30 AP, +36 AP vs Dragonkin, 10 s; 2 PPM)
-- and Tier 0 / Tier 0.5 dungeon set bonuses with a player buff (wago wowf ItemSet/ItemSetSpell/SpellEffect 1.60.1.71139):
--   Paladin: Lightforge (188 5pc, 1672 6pc) / Soulforge (516/1673 4pc) -> Crusader's Wrath 27499 (+65 SP, 10 s)
--   Shaman:  The Elements (187 5pc, 1678 6pc) / The Five Thunders (519/1679 4pc) -> The Furious Storm 27775 (+65 SP, 10 s)
--   Priest:  Devout (182 4pc) / Virtuous (514 4pc, 1675 5pc) -> Divine Protection 27779 (30 s absorb shield)
--   Druid:   Wildheart (185 5pc, 1666 6pc) / Feralheart (1667 4pc) -> Nature's Bounty 27784 (5 s energy HoT)
--            Wildheart (185 4pc) / Feralheart (1667 5pc) -> Wild Heart 1302707 (8 s movement speed)
--   (Other T0/T0.5 bonuses are instant resource/heal/dispel procs or target CC debuffs with no player buff.)
-- and WoW Forever & Classic combat potions with a timed player buff (wago wowf Item/ItemEffect/SpellMisc 1.60.1.71139):
--   Forever 30 s combat potions (all 6 ranks: Minor / Lesser / normal / Greater / Superior / Major):
--     Spellblasting Potion: 1251919, 1251922, 1251923, 1251924, 1251931, 1251932 (+7..+47 Spell Damage)
--     Frenzy Potion:        1251933, 1251935, 1251936, 1251937, 1251938, 1251940 (+12..+80 Attack Power)
--     Mender's Potion:      1251942, 1251944, 1251945, 1251946, 1251947, 1251948 (+13..+88 Spell Healing)
--   Forever short utility: Potion of Venomous Blood 1251986 (20 s)
--   Classic combat potions: Mighty Rage 17528 (20 s), Free Action 6615 (30 s), Living Action 24364 (5 s),
--     Limited Invulnerability 3169 (6 s), Restorative 11359 (30 s), Swiftness 2379 (15 s),
--     Lesser Stoneshield 4941 (90 s), Greater Stoneshield 17540 (120 s), Oil of Immolation 11350 (15 s)
-- Left out, with no buff on the player: Fiery, Lifestealing, Icy Chill, Unholy, Demonslaying, Dismantle, Recovery,
-- Caustic Smog Potion (ground cloud), Dragonfire Potion (enemy cone DoT). Mongoose, Executioner and the like are not
-- in Forever's table.
--
-- Auto (the default for gear procs) reads equipped links out of combat and registers one native HELPFUL AddAuraGroup
-- per worn proc inside a single shared FlowLayout AuraContainer (ui.gearBox, ordered by ENCHANTS layoutIndex so
-- Crusader stays at slot 1..2 for its dual-proc glow and downstream procs like Felstriker never chain across
-- secret-sized containers). All 16 gear/set procs are strictly self-only (ImplicitTarget 1 or 27 in Forever 1.60.1.71346),
-- so HELPFUL (matching combat potions and Fist of Shahram) avoids silently dropping item-triggered procs when Forever
-- omits sourceUnit == "player". Combat potions share one native HELPFUL AuraContainer (max 2) in its own wrapper
-- (ui.potWrap) anchored OOC after ui.gearBox so gear procs and potions toggle independently without ever touching
-- Blizzard's AuraContainers once built. Fear Ward on you has a third wrapper (ui.wardWrap) behind those, last in
-- the row because it can stand for minutes. Active buffs stay visible before, during and after combat until they expire.
-- Nothing protected is built or registered in a fight or while auras are closed (bounded OOC retry).
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L

local EP = {}
ns.EndgameProcs = EP

-- The signet (UI.Signet): 34 in HUD, key outside, emerald line inside,
-- 3px foot running down between the side lines, seconds 16 in the middle.
local SIGNET = ns.UI and ns.UI.SIGNET or { HUD = 34, TIME = 16 }
local C = {
    SIG = SIGNET.HUD,  -- a signet's side
    SECS = SIGNET.TIME,   -- the seconds, in the middle of the signet (16 px at 34 px signet)
    GAP = 4,           -- between two signets
    MAX = 3,           -- the mover's width in signets (two weapons, each with an enchant's and its own proc, rarely more)
    TONE = "run",      -- procs & combat potions are "run" everywhere
    ICON_FALLBACK = 20007,   -- Holy Strength (Crusader), the gear proc's own icon
    POTION_FALLBACK = 1251932, -- Major Spellblasting Potion (Forever 1.60.1.71139)
    FEAR_WARD = 6346,  -- Fear Ward: 3 min, one charge, from any priest (SpellMisc/SpellAuraOptions 1.60.1.71619)
    -- Dual Crusader glow: native 2-instance detector via FlowLayout + SetClipsChildren (zero secret reads).
    -- 2 px halo keeps 2 px air before the next signet (GAP = 4) and stays inside the 76x38 clip window.
    DUAL_PAD = 2,
    DUAL_STEP = 160,
}
C.W = C.MAX * C.SIG + (C.MAX - 1) * C.GAP
C.H = C.SIG

-- Combat potions with a timed player buff (verified against wago.tools wowf 1.60.1.71139):
--   18 Forever 30 s core combat potions (Spellblasting, Frenzy, Mender's; all 6 ranks Minor..Major),
--   Forever short utility (Potion of Venomous Blood, 20 s),
--   Classic short combat potions (Mighty Rage, Free/Living Action, LIP, Restorative, Swiftness) & Stoneshield (90/120 s).
local POTION_IDS = {
    -- Forever Spellblasting Potion (Minor / Lesser / normal / Greater / Superior / Major: +7..+47 Spell Damage, 30 s)
    [1251919] = true, [1251922] = true, [1251923] = true, [1251924] = true, [1251931] = true, [1251932] = true,
    -- Forever Frenzy Potion (Minor / Lesser / normal / Greater / Superior / Major: +12..+80 Attack Power, 30 s)
    [1251933] = true, [1251935] = true, [1251936] = true, [1251937] = true, [1251938] = true, [1251940] = true,
    -- Forever Mender's Potion (Minor / Lesser / normal / Greater / Superior / Major: +13..+88 Spell Healing, 30 s)
    [1251942] = true, [1251944] = true, [1251945] = true, [1251946] = true, [1251947] = true, [1251948] = true,
    -- Forever short combat utility: Potion of Venomous Blood (20 s)
    [1251986] = true,
    -- Classic short combat potions (5..30 s) & Stoneshield (90/120 s)
    [17528] = true, -- Mighty Rage Potion (20 s)
    [6615]  = true, -- Free Action Potion (30 s)
    [24364] = true, -- Living Action Potion (5 s)
    [3169]  = true, -- Limited Invulnerability Potion (6 s)
    [11359] = true, -- Restorative Potion (30 s)
    [2379]  = true, -- Swiftness Potion (15 s)
    [4941]  = true, -- Lesser Stoneshield Potion (90 s)
    [17540] = true, -- Greater Stoneshield Potion (120 s)
    -- Drunk like a potion: Oil of Immolation 8956 (Fire Shield, 15 s; SpellMisc 1.60.1.71619)
    [11350] = true,
}
EP.POTION_IDS = POTION_IDS

-- Iconic Forever combat potion icon per class for the Unlock / Options / Intro preview.
local POTION_SAMPLE_ICON = {
    MAGE = 1251932, WARLOCK = 1251932, DRUID = 1251932, SHAMAN = 1251932,
    PRIEST = 1251948,
    WARRIOR = 1251940, ROGUE = 1251940, HUNTER = 1251940, PALADIN = 1251940,
}

local REV_CLASS = {
    MAGE = 1248808, PRIEST = 1323377, WARLOCK = 1323392, DRUID = 1323400,
    HUNTER = 1323410, SHAMAN = 1323418, PALADIN = 1323419,
}

-- In layoutIndex order: the enchants, then the weapons' own procs, then T0/T0.5 dungeon set bonuses.
-- All 16 buffs are strictly self-only (ImplicitTarget_0 = 1, or 27 TARGET_UNIT_MASTER for Fist of Shahram in Forever
-- 1.60.1.71346), so every group filters HELPFUL on "player" with exact includeSpellIDs (never dropping item-cast procs
-- like Felstriker 16551 if Forever omits sourceUnit == "player").
local ENCHANTS = {
    -- max: room for two of the same buff (Crusader on both weapons: two Holy Strengths). An empty group takes no room.
    { key = "crusader",         enchant = 1900, buff = 20007,   word = "HOLY STRENGTH", max = 2 },
    { key = "insight",          enchant = 8216, buff = 1299796, word = "INSIGHT" },
    { key = "revelation",       enchant = 8217, byClass = REV_CLASS, word = "REVELATION" },
    { key = "destiny",          item = 647,     buff = 17152,   word = "DESTINY" },
    { key = "arcaniteChampion", item = 12790,   buff = 16916,   word = "STRENGTH OF THE CHAMPION" },
    { key = "felstriker",       item = 12590,   buff = 16551,   word = "FELSTRIKER" },
    -- Summoned guardian Shahram (16602) casts Fist of Shahram (16601) only on its master (TARGET_UNIT_MASTER);
    -- two Fists can overlap on separate 8 s timers without refreshing.
    { key = "fistOfShahram",    item = 12592,   buff = 16601,   word = "FIST OF SHAHRAM", max = 2 },
    { key = "flameWrath",       item = 11809,   buff = 16560,   word = "FLAME WRATH" },
    { key = "eskhandarsRage",   item = 18203,   buff = 22640,   word = "ESKHANDAR'S RAGE" },
    { key = "hexcalibur",       item = 278661,  buff = 1308843, word = "HEXCALIBUR" },
    { key = "quelSerrar",       item = 18348,   buff = 22850,   word = "SANCTUARY" },
    -- Tier 0 & Tier 0.5 dungeon set bonus procs with a player buff (Forever 1.60.1.71139).
    { key = "crusadersWrath",   byClass = { PALADIN = 27499 },  word = "CRUSADER'S WRATH" },
    { key = "furiousStorm",     byClass = { SHAMAN = 27775 },   word = "THE FURIOUS STORM" },
    { key = "divineProtection", byClass = { PRIEST = 27779 },   word = "DIVINE PROTECTION" },
    { key = "naturesBounty",    byClass = { DRUID = 27784 },    word = "NATURE'S BOUNTY" },
    { key = "wildHeart",        byClass = { DRUID = 1302707 },  word = "WILD HEART" },
    -- The Gnomish Battle Chicken's Battle Squawk: on its master alone (TARGET_UNIT_MASTER), 240 s.
    { key = "battleSquawk",     item = 10725,   buff = 23060,   word = "BATTLE SQUAWK" },
}
EP.ENCHANTS = ENCHANTS
EP.REV_CLASS = REV_CLASS
local SLOTS = { 16, 17, 18 }
local ARMOR_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 15 }

local function ItemRange(a, b)
    local set = {}
    for id = a, b do set[id] = true end
    return set
end
-- Set 185 (Wildheart Raiment) is non-contiguous: 16706 + 16714..16720 (16707..16713 belong to Shadowcraft).
local WILDHEART_185 = ItemRange(16714, 16720)
WILDHEART_185[16706] = true

-- All Tier 0 & Tier 0.5 dungeon sets granting a timed player buff in Forever 1.60.1.71139.
local SET_PROCS = {
    { key = "crusadersWrath", class = "PALADIN", passives = { 450625, 27498 }, sets = {
        { ItemRange(16722, 16729), 5 }, { ItemRange(226732, 226739), 6 },
        { ItemRange(22086, 22093), 4 }, { ItemRange(226993, 227000), 4 },
    } },
    { key = "furiousStorm", class = "SHAMAN", passives = { 450626, 27774 }, sets = {
        { ItemRange(16666, 16673), 5 }, { ItemRange(226748, 226755), 6 },
        { ItemRange(22095, 22102), 4 }, { ItemRange(227033, 227040), 4 },
    } },
    { key = "divineProtection", class = "PRIEST", passives = { 27778 }, sets = {
        { ItemRange(16690, 16697), 4 }, { ItemRange(22078, 22085), 4 }, { ItemRange(226961, 226968), 5 },
    } },
    { key = "naturesBounty", class = "DRUID", passives = { 450608 }, sets = {
        { WILDHEART_185, 5 }, { ItemRange(226708, 226715), 6 }, { ItemRange(226815, 226822), 4 },
    } },
    { key = "wildHeart", class = "DRUID", passives = { 1302708 }, sets = {
        { WILDHEART_185, 4 }, { ItemRange(226815, 226822), 5 },
    } },
}
EP.SET_PROCS = SET_PROCS

S.Text({
    -- Potions & Buffs: gear procs, Forever & Classic combat potions and Fear Ward.
    EP_MODE = { "Item Procs", "Item-Procs" },
    EP_MODE_TIP = {
        "Seconds left on weapon, enchant and set bonus procs. Auto only watches what you wear.",
        "Restsekunden für Procs von Waffen, Verzauberungen und Setboni. Auto achtet nur auf das, was du trägst.",
    },
    EP_POTIONS = { "Combat Potions", "Kampftränke" },
    EP_POTIONS_TIP = { "Seconds left until the potion runs out. Includes Oil of Immolation.", "Restsekunden, bis der Trank ausläuft. Auch für Öl des Feuerbrandes." },
    EP_WARD = { "Fear Ward", "Furchtzauberschutz" },
    EP_WARD_TIP = {
        "Shows while Fear Ward is on you. Gone once a fear uses it up.",
        "Zeigt, solange der Schutz auf dir ist. Weg, sobald ein Fear ihn verbraucht.",
    },
    EP_AUTO = { "Auto", "Auto" },
    EP_ON = { "On", "An" },
    EP_OFF = { "Off", "Aus" },
    FLAME_WRATH_OPT = { "Flame Wrath", "Flame Wrath" },
    FLAME_WRATH_TIP = {
        "The fire damage on your target, with small cards on everyone else it hits.",
        "Der Feuerschaden am Ziel, mit kleinen Karten an allen anderen, die es trifft.",
    },
    DP_TRINKET_OPT = { "Item & Oil Damage", "Item- & Öl-Schaden" },
    DP_TRINKET_TIP = {
        "Damage from trinkets, weapons, shields and oils. No card when two of them share the same damage school.",
        "Schaden von Trinkets, Waffen, Schilden und Ölen. Keine Karte, wenn zwei davon dieselbe Schadensschule haben.",
    },
    DP_CUSTOM_LABEL = { "Your Own Items", "Eigene Items" },
    DP_CUSTOM_PROMPT = { "Drop item or enter Item ID…", "Item reinziehen oder Item-ID…" },
    DP_CUSTOM_HINT = {
        "For a trinket or weapon that's missing. It counts while you wear it.",
        "Für ein Trinket oder eine Waffe, die fehlt. Zählt, solange du es trägst.",
    },
    DP_CUSTOM_ADD = { "Add", "Hinzu" },
    DP_CUSTOM_EMPTY = { "Nothing added yet.", "Noch nichts eingetragen." },
    DP_SCHOOL_PHYSICAL = { "Physical", "Körperlich" },
    DP_SCHOOL_FIRE = { "Fire", "Feuer" },
    DP_SCHOOL_ARCANE = { "Arcane", "Arkan" },
    DP_SCHOOL_NATURE = { "Nature", "Natur" },
    DP_SCHOOL_FROST = { "Frost", "Frost" },
    DP_SCHOOL_SHADOWFLAME = { "Shadowflame", "Schattenflamme" },
    DP_SCHOOL_SHADOW = { "Shadow", "Schatten" },
})

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    PLAYER_EQUIPMENT_CHANGED = true,
    UNIT_INVENTORY_CHANGED = true,
    UNIT_SPELLCAST_SUCCEEDED = true,
    UNIT_SPELLCAST_CHANNEL_START = true,
    UNIT_SPELLCAST_CHANNEL_STOP = true,
    UNIT_AURA = true,
    GET_ITEM_INFO_RECEIVED = true,
}

-- Item damage goes to the proc module, while aura timers belong to Gear & potions.
-- Stop watching equipment once neither group needs it.
local function WatchingItems()
    local db = ns.db
    return ns.GearTimersOn(db) or (ns.ProcCardsOn(db) and (db.flameWrath ~= false or db.trinketDamageProcs ~= false))
end

local m = S.Module({
    key = "endgameProcs",
    classes = nil,
    defaults = {
        endgameProcs = "auto",
        combatPotions = true,
        fearWard = true,
    },
    events = EVENTS,
    WantsEvent = function(_, event, class)
        if event == "UNIT_AURA" then return class == "SHAMAN" end
        if not WatchingItems() then
            -- Casts can still be dealing damage when cards resume.
            if event == "UNIT_SPELLCAST_SUCCEEDED" then return true end
            return (event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_CHANNEL_STOP")
                and (class == "MAGE" or class == "DRUID" or class == "PRIEST" or class == "HUNTER" or class == "WARLOCK")
        end
        return true
    end,
})
EP.module = m
S.Want(EVENTS)

local function Db() return ns.db or {} end
local function Class() return S.class or (ns.PlayerClass and ns.PlayerClass()) or nil end

local BUILD_TRIES = 3
local RETRY_FAST = 10
local RETRY_MAX = 15

local st = {
    worn = {},       -- key -> how many equipped weapons carry it (0 or absent: none)
    built = {},      -- key -> true once its group/container stands
    failed = {},     -- key -> why its group/container could not be built (after retries or hard refusal)
    tries = {},      -- key -> transient build attempts so far
    lastErr = {},    -- key -> latest transient error while retrying
    pending = false,
    aurasClosed = false,
    retryPending = false,
    retryCount = 0,
    unlocked = false,
    eid = {},        -- slot -> the enchant ID its link carries (for /hc check)
    item = {},       -- slot -> the item ID (a weapon with its own proc)
    timedText = {},  -- key -> the game took the seconds (SetDurationText)
    timedBar = {},   -- key -> the game took the running foot (SetDurationBar)
    popped = {},     -- key -> the game took the signet's pop as its shown animation
    dualBuilt = false,  -- true once the native dual-Crusader glow detector stands
    dualFailed = nil,   -- why the dual-Crusader glow detector could not be built (exhausted/hard)
    dualErr = nil,      -- latest transient dual-Crusader error while retrying
}
EP.state = st

local function AurasClosed()
    if S.AurasClosed then return S.AurasClosed() end
    return S.Locked()
end

local function ShortErr(err)
    return tostring(err):gsub("^.-:%d+:%s*", ""):gsub("%s+", " "):sub(1, 28)
end

local function HardErr(why)
    return why == "no C_AddOns" or why == "no flow layout"
end

-- The item ID and the enchant ID an item link carries.
local function ParseLink(link)
    if not (Plain(link) and type(link) == "string") then return nil, nil end
    local item, enchant = link:match("item:(%d+):(%d*)")
    return tonumber(item), tonumber(enchant)
end

-- The buff an enchant puts on this character, or nil (Revelation has none for a warrior or a rogue).
local function BuffOf(def, class)
    if def.byClass then return def.byClass[class or Class() or ""] end
    return def.buff
end
EP.BuffOf = BuffOf

local BY_ENCHANT, BY_ITEM, SET_PROCS_BY_CLASS = {}, {}, {}
for _, def in ipairs(ENCHANTS) do
    if def.enchant then BY_ENCHANT[def.enchant] = def end
    if def.item then BY_ITEM[def.item] = def end
end
for _, sp in ipairs(SET_PROCS) do
    local list = SET_PROCS_BY_CLASS[sp.class]
    if not list then list = {}; SET_PROCS_BY_CLASS[sp.class] = list end
    list[#list + 1] = sp
end
local wornArmorBuf = {}

local TRINKET_SLOTS = { 13, 14 }
local RING_SLOTS = { 11, 12 }
local DAMAGE_PROC_SLOTS = { 13, 14, 16, 17, 18 }
local MAX_CUSTOM_PROCS = 6

-- Curated damage-proc trinkets, thrown bomb satchels & iconic endgame/raid weapons (active automatically while worn in
-- DAMAGE_PROC_SLOTS; zero setup required; selfId exclusion prevents built-in weapons from self-blocking).
-- Dual-school items set `schools = { s1, s2 }` and `procSpellsBySchool = { [s1] = {...}, [s2] = {...} }`.
local TRINKET_DAMAGE_PROCS = {
    -- Trinkets (slots 13/14)
    -- The game applies the demon restriction. Only the exact Shadowflame hit identifies the projectile.
    [280573] = { id = 280573, school = 36, title = "RIGHT TUSK",     spellIcon = 1309323, exactSpell = true, procSpells = { 1309323 } },
    [22321]  = { id = 22321,  school = 4,  title = "WYRMTHALAK",     spellIcon = 27656,   procSpells = { 27655, 27656 } }, -- Heart of Wyrmthalak (Fire), hits as 27655
    [260205] = { id = 260205, school = 64, title = "HIGHBORNE",      spellIcon = 5143,    procSpells = { 1265634 } },      -- Highborne Research Tablet (Arcane)
    [19289]  = { id = 19289,  school = 8,  title = "DMC: MAELSTROM", spellIcon = 23686,   procSpells = { 23686, 23687 } }, -- Darkmoon Card: Maelstrom (Nature)
    [274760] = { id = 274760, school = 4,  title = "DELIVERY BOT",   spellIcon = 1295633, procSpells = { 1295633 } },      -- Everlook Delivery Bot (Fire)
    [280032] = { id = 280032, school = 8,  title = "CHARGED EYE",    spellIcon = 1315996, procSpells = { 1315996 } },      -- Bolt's Charged Eyeball (Nature)
    [269741] = { id = 269741, school = 8,  title = "RUNEWOOD",       spellIcon = 1318324, procSpells = { 1318324 } },      -- Scented Runewood Brooch (Nature)
    [278304] = { id = 278304, schools = { 8, 64 }, title = "PRISM DUALITY", spellIcon = 1308128,
        procSpellsBySchool = { [8] = { 1308131 }, [64] = { 1308132 } } },                                                   -- Prism of Duality (Nature / Arcane)
    -- Thrown bomb satchels & ranged proc weapons (slot 18)
    [285277] = { id = 285277, school = 4,  title = "IRON BOMBS",     spellIcon = 1318069, procSpells = { 1318069 } },      -- Satchel of Iron Bombs (Fire)
    [285278] = { id = 285278, school = 4,  title = "DARK IRON BOMB", spellIcon = 1318123, procSpells = { 1318123 } },      -- Satchel of Dark Iron Bombs (Fire)
    [278219] = { id = 278219, school = 8,  title = "FEATHERSTORM",   spellIcon = 1306765, procSpells = { 1306765 } },      -- Featherstorm Longbow (Nature)
    [278957] = { id = 278957, school = 16, title = "BURIZA-DO",      spellIcon = 1309005, procSpells = { 1309005 } },      -- Buriza-Do Kyanon (Frost, 3-target chain)
    -- Skullflame Shield: Drain Life and Flamestrike can trigger independently on a melee hit taken.
    [1168]   = { id = 1168, schools = { 32, 4 }, title = "SKULLFLAME", spellIcon = 18818, exactSpell = true,
        procSpellsBySchool = { [32] = { 18817 }, [4] = { 18818 } } },
    -- Iconic endgame & Phase-1 raid proc weapons (slots 16/17)
    [19324]  = { id = 19324,  school = 32, title = "LOBOTOMIZER",    spellIcon = 1290950, exactSpell = true, procSpells = { 1290950 } }, -- Brain Damage
    [19019]  = { id = 19019,  school = 8,  title = "THUNDERFURY",    spellIcon = 21992,   procSpells = { 21992 } },        -- Thunderfury (Nature)
    [18816]  = { id = 18816,  school = 4,  title = "PERDITION",      spellIcon = 23267,   procSpells = { 23267 } },        -- Perdition's Blade (Fire)
    [17182]  = { id = 17182,  school = 4,  title = "SULFURAS",       spellIcon = 21162,   procSpells = { 21162 } },        -- Sulfuras, Hand of Ragnaros (Fire)
    [17780]  = { id = 17780,  school = 32, title = "ETERNAL DARK",   spellIcon = 21978,   procSpells = { 21978 } },        -- Blade of Eternal Darkness (Shadow)
    [280080] = { id = 280080, school = 64, title = "TWO MOONS",      spellIcon = 1319378, procSpells = { 1319378 } },      -- Claymore of Two Moons (Arcane)
    [17068]  = { id = 17068,  school = 32, title = "DEATHBRINGER",   spellIcon = 1305398, procSpells = { 1305398 } },      -- Deathbringer (Shadow, Onyxia)
    [278217] = { id = 278217, school = 8,  title = "ROTCLEAVER",     spellIcon = 1306622, procSpells = { 1306622 } },      -- Wyr'raendor, the Rotcleaver (Nature)
    [278461] = { id = 278461, school = 8,  title = "SECARE'ALAS",    spellIcon = 1307696, procSpells = { 1307696 } },      -- Secare'alas, Edge of Shattering Skies (Nature)
    -- Yjn'raathma, Sword of the Still Wind (Frost + Snowy Fire)
    [278224] = { id = 278224, schools = { 16, 4 }, title = "YJN'RAATHMA", spellIcon = 1306933,
        procSpellsBySchool = { [16] = { 1306933 }, [4] = { 1306934 } } },
    [278229] = { id = 278229, school = 32, title = "SOULRIP",        spellIcon = 1307288, procSpells = { 1307288 } },      -- Soulrip Staff (Shadow)
    [278665] = { id = 278665, school = 64, title = "RIFTBITE",       spellIcon = 1309191, procSpells = { 1309191 } },      -- Riftbite (Arcane, x3 vs casting)
    -- Rumination (One-Hand Sword, Forever DB2: Equip 1306682 50% on miss 6 s ICD -> 1306683 MH / 1306684 OH
    -- Effect 58 SPELL_EFFECT_WEAPON_DAMAGE, Physical school 1; strictly gated on observed proc cast/CD signal).
    [278218] = { id = 278218, school = 1,  title = "RUMINATION",     spellIcon = 1306682,
        procSpells = { 1306683, 1306684, 1306682 }, icdSpells = { 1306682 }, requireObserved = true },
}
EP.TRINKET_DAMAGE_PROCS = TRINKET_DAMAGE_PROCS

local OBSERVED_PROC_SCHOOL, OBSERVED_ICD_SPELLS = {}, {}
for _, def in pairs(TRINKET_DAMAGE_PROCS) do
    if def.requireObserved and def.procSpells and def.school then
        for i = 1, #def.procSpells do
            OBSERVED_PROC_SCHOOL[def.procSpells[i]] = def.school
        end
        if def.icdSpells then
            for i = 1, #def.icdSpells do
                OBSERVED_ICD_SPELLS[def.icdSpells[i]] = true
            end
        end
    end
end

local ENCHANT_DAMAGE_PROCS = {
    -- Temporary weapon oils & Warlock Firestones (Enum.ItemEnchantType.Temporary)
    -- Its Shadow Bolt is 350026 (2,488 hits of 38 oiled players in the logs of 12/2026, no item in common).
    [25]   = { eid = 25,   id = 3824,  school = 32, title = "SHADOW OIL", spellIcon = 686, procSpells = { 350026 } },
    [26]   = { eid = 26,   id = 3829,  school = 16, title = "FROST OIL",  spellIcon = 116 },
    [1803] = { eid = 1803, id = 1254,  school = 4,  title = "FIRESTONE",  spellIcon = 133 },
    [1823] = { eid = 1823, id = 13699, school = 4,  title = "FIRESTONE",  spellIcon = 133 },
    [1824] = { eid = 1824, id = 13700, school = 4,  title = "FIRESTONE",  spellIcon = 133 },
    [1825] = { eid = 1825, id = 13701, school = 4,  title = "FIRESTONE",  spellIcon = 133 },
}
EP.ENCHANT_DAMAGE_PROCS = ENCHANT_DAMAGE_PROCS

local DAMAGE_SCHOOLS = {
    [1]  = { key = "physical", color = { 0.86, 0.78, 0.64 }, nameKey = "DP_SCHOOL_PHYSICAL", fallback = "Physical", fallbackSpell = 6603 },
    [4]  = { key = "fire",   color = { 1.00, 0.48, 0.18 }, nameKey = "DP_SCHOOL_FIRE",   fallback = "Fire",   fallbackSpell = 133 },
    [64] = { key = "arcane", color = { 0.55, 0.72, 1.00 }, nameKey = "DP_SCHOOL_ARCANE", fallback = "Arcane", fallbackSpell = 5143 },
    [8]  = { key = "nature", color = { 0.35, 0.88, 0.55 }, nameKey = "DP_SCHOOL_NATURE", fallback = "Nature", fallbackSpell = 403 },
    [16] = { key = "frost",  color = { 0.45, 0.82, 1.00 }, nameKey = "DP_SCHOOL_FROST",  fallback = "Frost",  fallbackSpell = 116 },
    [36] = { key = "sfl", color = { 1.00, 0.39, 0.68 }, nameKey = "DP_SCHOOL_SHADOWFLAME", fallback = "Shadowflame", fallbackSpell = 1309323 },
    [32] = { key = "shadow", color = { 0.74, 0.46, 1.00 }, nameKey = "DP_SCHOOL_SHADOW", fallback = "Shadow", fallbackSpell = 686 },
}
local DAMAGE_SCHOOL_ORDER = { 4, 64, 8, 16, 32, 36 }
local CUSTOM_DAMAGE_SCHOOLS = { [4] = true, [64] = true, [8] = true, [16] = true, [32] = true, [36] = true }
local CHECK_SCHOOL_ORDER = { 1, 4, 64, 8, 16, 32, 36 }
EP.DAMAGE_SCHOOLS = DAMAGE_SCHOOLS
EP.DAMAGE_SCHOOL_ORDER = DAMAGE_SCHOOL_ORDER

local FIRE_ENCHANTS = {
    [36] = true, -- Fiery Blaze also triggers from non-damaging melee abilities
    [803] = true, [3] = true, [4] = true, [5] = true, [523] = true, [1665] = true, [1666] = true,
    [1803] = true, [1823] = true, [1824] = true, [1825] = true, -- Warlock Firestones
    [8700] = true, [8706] = true, [8713] = true, [8716] = true, -- Forever Fire Imbue scrolls
}
local NATURE_ENCHANTS = {
    [323] = true, [324] = true, [325] = true, [623] = true, [624] = true, [625] = true,
    [703] = true, [704] = true, [705] = true, [706] = true,
    [8707] = true, -- Forever Spark Imbue scroll
}
local FROST_ENCHANTS = {
    [1894] = true, [2] = true, [12] = true, [524] = true, [1667] = true, [1668] = true, [26] = true,
    [8709] = true, [8714] = true, [8717] = true, -- Forever Frost Imbue scrolls
}
local SHADOW_ENCHANTS = { [25] = true, [1898] = true } -- Shadow Oil + Lifestealing
-- Known Forever non-poison Enum.ItemEnchantType.Imbue enchants (Mage Scrolls of Imbue from ConsumablesData.lua;
-- Shadow/Frost Oil 25/26 stay listed defensively even though Forever reports oils under Temporary).
-- Any unknown/missing-ID Imbue on a Rogue stays fail-closed as "poison"; Spark (8707) still conflicts via NATURE_ENCHANTS.
local NON_POISON_IMBUES = {
    [25] = true, [26] = true,
    [8698] = true, [8700] = true, [8706] = true, [8707] = true, [8708] = true, [8709] = true, [8710] = true,
    [8711] = true, [8712] = true, [8713] = true, [8714] = true, [8715] = true, [8716] = true, [8717] = true,
    [8718] = true,
}
-- Known weapons, shields & thrown items whose built-in school damage procs would collide with same-school procs.
-- Bulwark of Lost Seasons (278216) blocks with seasonal Fire (1306675), Nature (1306677), Shadow (1306678) or
-- Winter Frost/Shadow (1306679: tooltip Frost, DB2 Shadow); Yjn'raathma (278224) deals Frost (1306933) + Snowy Fire (1306934).
local SCHOOL_WEAPON_ITEMS = {
    [4]  = { [1168] = true, [11809] = true, [18816] = true, [17182] = true, [17193] = true, [14555] = true,
        [12792] = true, [11803] = true, [11750] = true, [285275] = true, [285276] = true, [285277] = true, [285278] = true,
        [278216] = true, [278224] = true,
        -- Main-hand, one-hand and ranged Fire procs that can accompany Skullflame.
        [1728] = true, [2099] = true, [2825] = true, [5243] = true, [6220] = true,
        [7682] = true, [9386] = true, [9412] = true, [9419] = true, [10797] = true,
        [12531] = true, [13146] = true, [18671] = true, [273003] = true, [275439] = true,
        [275441] = true, [276631] = true, [281665] = true, [284386] = true },
    [8]  = { [19019] = true, [17223] = true, [12794] = true, [19100] = true, [18168] = true,
        [278216] = true, [278217] = true, [278219] = true, [278461] = true },
    [16] = { [13952] = true, [19099] = true, [274603] = true, [278216] = true, [278224] = true, [278957] = true },
    -- Direct Shadow hits from weapons and off-hands that can be worn alongside The Lobotomizer.
    [32] = {
        [1131] = true, [1168] = true, [1481] = true, [1482] = true, [2163] = true,
        [2256] = true, [2912] = true, [6831] = true, [7747] = true, [10804] = true,
        [10805] = true, [11121] = true, [11920] = true, [12974] = true, [13040] = true,
        [13401] = true, [16004] = true, [17068] = true, [17071] = true, [17752] = true,
        [17780] = true, [19170] = true, [19324] = true, [19852] = true, [19910] = true,
        [22458] = true, [209525] = true, [209526] = true, [209691] = true, [220578] = true,
        [221451] = true, [223964] = true, [227842] = true, [227941] = true, [228267] = true,
        [229372] = true, [230934] = true, [231293] = true, [231851] = true, [231856] = true,
        [278216] = true, [278229] = true, [282700] = true, [288907] = true,
    },
    [64] = { [280080] = true, [22458] = true, [278665] = true },
}
-- Known rings (slots 11/12) whose passive damage shields would collide with same-school damage proc cards.
local SCHOOL_RING_ITEMS = {
    [8]  = { [278506] = true }, -- Ring of Root and Star (Bramble Root 1307508, Nature damage shield)
    [64] = { [278506] = true }, -- Ring of Root and Star (Blazing Star 1307509, Arcane damage shield)
}
-- Red Whelp Gloves, Fiery Plate Gauntlets and Blazefury Medallion deal direct Fire damage.
local FIRE_ARMOR = { [7284] = true, [12631] = true, [17111] = true }
local SHADOW_ARMOR = { [11861] = true, [233837] = true, [233826] = true, [233833] = true }
local NECROPILE = { [14626] = true, [14629] = true, [14631] = true, [14632] = true, [14633] = true }
local SCHOOL_TRINKET_ITEMS = {
    [4]  = { [12805] = true }, -- Orb of Fire
    [32] = { [273840] = true, [221307] = true }, -- Cursed Murloc Eye, Decay
    [36] = { [278990] = true }, -- Left Tusk of Umbrinoth
}
local requestedCustomItems = {}

local tempWeaponSlots = {}
local function ReadWeaponTempEnchants()
    local ids, hasPoisonImbue = nil, false
    local ws = _G.Enum and _G.Enum.WeaponSlot
    local et = _G.Enum and _G.Enum.ItemEnchantType
    local imbueType = et and et.Imbue
    local ci = _G.C_Item
    if ws and ci and type(ci.GetWeaponEnchantInfo) == "function" then
        tempWeaponSlots[1], tempWeaponSlots[2] = ws.MainHand, ws.OffHand
        for sIdx = 1, 2 do
            local slotEnum = tempWeaponSlots[sIdx]
            if slotEnum ~= nil then
                local ok, list = pcall(ci.GetWeaponEnchantInfo, slotEnum)
                if ok and Plain(list) and type(list) == "table" then
                    for i = 1, #list do
                        local e = list[i]
                        if Plain(e) and type(e) == "table" and Plain(e.hasEnchant) and e.hasEnchant == true then
                            local eid = Plain(e.enchantID) and type(e.enchantID) == "number" and e.enchantID > 0 and e.enchantID or nil
                            if imbueType and Plain(e.enchantType) and e.enchantType == imbueType then
                                if not (eid and NON_POISON_IMBUES[eid]) then
                                    hasPoisonImbue = true
                                end
                            end
                            if eid then
                                if not ids then ids = {} end
                                ids[eid] = true
                            end
                        end
                    end
                end
            end
        end
    elseif type(_G.GetWeaponEnchantInfo) == "function" then
        local ok, hasMH, _, _, mhId, hasOH, _, _, ohId = pcall(_G.GetWeaponEnchantInfo)
        if ok then
            if Plain(hasMH) and hasMH and Plain(mhId) and type(mhId) == "number" and mhId > 0 then
                ids = ids or {}; ids[mhId] = true
            end
            if Plain(hasOH) and hasOH and Plain(ohId) and type(ohId) == "number" and ohId > 0 then
                ids = ids or {}; ids[ohId] = true
            end
        end
    end
    return ids, hasPoisonImbue
end

-- Tracks Shaman Lightning Shield OOC (and live via cast events) so Nature trinkets fail closed while LS is active.
local function RefreshShamanLightningShieldOOC()
    if Class() ~= "SHAMAN" then st.shamanLSActive = false; return end
    if AurasClosed() then return end
    local cu = _G.C_UnitAuras
    if not (cu and type(cu.GetAuraDataByIndex) == "function") then st.shamanLSActive = false; return end
    local found = false
    for i = 1, 64 do
        local ok, data = pcall(cu.GetAuraDataByIndex, "player", i, "HELPFUL")
        if not ok or type(data) ~= "table" then break end
        local sid = data.spellId
        if Plain(sid) and type(sid) == "number" and S.Is("lightningShield", sid) then
            found = true
            break
        end
    end
    st.shamanLSActive = found
end

local function DefHasSchool(def, school)
    if not def then return false end
    if def.school == school then return true end
    if def.schools then
        for i = 1, #def.schools do
            if def.schools[i] == school then return true end
        end
    end
    return false
end

local function SchoolEnchantConflict(school, tempIds, hasImbue, selfId, selfEid)
    local trinkets = SCHOOL_TRINKET_ITEMS[school]
    if trinkets then
        for _, slot in ipairs(TRINKET_SLOTS) do
            local id = st.item[slot]
            if id and id ~= selfId and trinkets[id] then return "multi" end
        end
    end
    if (school == 32 and st.shadowArmor) or (school == 4 and st.fireArmor) then return "armor" end
    local wset = SCHOOL_WEAPON_ITEMS[school]
    if wset then
        for _, slot in ipairs({ 16, 17, 18 }) do
            local wid = st.item[slot]
            if wid and wid ~= selfId and wset[wid] then return "weapon" end
        end
    end
    local rset = SCHOOL_RING_ITEMS[school]
    if rset then
        for i = 1, #RING_SLOTS do
            local rid = st.item[RING_SLOTS[i]]
            if rid and rid ~= selfId and rset[rid] then return "ring" end
        end
    end
    -- Even if a toggle (flameWrath / trinketDamageProcs) is off, another physically worn same-school proc item still
    -- fires direct spell hits in combat and would misattribute to the remaining active card -> fail closed ("multi").
    for i = 1, #DAMAGE_PROC_SLOTS do
        local tid = st.item[DAMAGE_PROC_SLOTS[i]]
        local def = tid and tid ~= selfId and TRINKET_DAMAGE_PROCS[tid]
        if DefHasSchool(def, school) then return "multi" end
    end
    local custom = EP.GetCustomDamageProcs and EP.GetCustomDamageProcs() or nil
    if custom then
        for i = 1, #custom do
            local c = custom[i]
            if c.id ~= selfId and c.school == school then
                for j = 1, #DAMAGE_PROC_SLOTS do
                    if st.item[DAMAGE_PROC_SLOTS[j]] == c.id then return "multi" end
                end
            end
        end
    end
    if school == 8 then
        if Class() == "ROGUE" and hasImbue then return "poison" end
        if Class() == "SHAMAN" and st.shamanLSActive ~= false then return "ls" end
        local e16, e17 = st.eid[16], st.eid[17]
        if (e16 and e16 ~= selfEid and NATURE_ENCHANTS[e16]) or (e17 and e17 ~= selfEid and NATURE_ENCHANTS[e17]) then return "enchant" end
        if tempIds then
            for eid in pairs(tempIds) do
                if eid ~= selfEid and NATURE_ENCHANTS[eid] then return "enchant" end
            end
        end
        return nil
    end
    local set = (school == 4 and FIRE_ENCHANTS) or (school == 16 and FROST_ENCHANTS) or (school == 32 and SHADOW_ENCHANTS) or nil
    if not set then return nil end
    local e16, e17 = st.eid[16], st.eid[17]
    if (e16 and e16 ~= selfEid and set[e16]) or (e17 and e17 ~= selfEid and set[e17]) then return "enchant" end
    if tempIds then
        for eid in pairs(tempIds) do
            if eid ~= selfEid and set[eid] then return "enchant" end
        end
    end
    return nil
end

local function CleanCustomProc(entry)
    if type(entry) ~= "table" then return nil end
    local id = tonumber(entry.id)
    local sch = tonumber(entry.school)
    if not (id and id > 0 and id == math.floor(id) and sch and CUSTOM_DAMAGE_SCHOOLS[sch]) then return nil end
    return { id = id, school = sch }
end

local EMPTY_CUSTOM = {}
function EP.GetCustomDamageProcs()
    local db = ns.db
    local raw = db and type(db.customDamageProcs) == "table" and db.customDamageProcs or nil
    if not raw or #raw == 0 then return EMPTY_CUSTOM end
    local out, seen = {}, {}
    for i = 1, math.min(#raw, MAX_CUSTOM_PROCS) do
        local c = CleanCustomProc(raw[i])
        if c and not seen[c.id] then
            seen[c.id] = true
            out[#out + 1] = c
        end
    end
    return out
end

function EP.RequestCustomItem(itemID)
    if not itemID or requestedCustomItems[itemID] then return end
    local ci = _G.C_Item
    if ci and type(ci.RequestLoadItemDataByID) == "function" then
        requestedCustomItems[itemID] = true
        pcall(ci.RequestLoadItemDataByID, itemID)
    end
end

local function CustomProcTitle(itemID)
    local name
    local ci = _G.C_Item
    if ci and type(ci.GetItemInfo) == "function" then
        local ok, n = pcall(ci.GetItemInfo, itemID)
        if ok and Plain(n) and type(n) == "string" and n ~= "" then name = n end
    elseif type(_G.GetItemInfo) == "function" then
        local ok, n = pcall(_G.GetItemInfo, itemID)
        if ok and Plain(n) and type(n) == "string" and n ~= "" then name = n end
    end
    if not name then
        EP.RequestCustomItem(itemID)
        return "PROC #" .. tostring(itemID)
    end
    local chars, cut = 0, #name
    local i = 1
    while i <= #name do
        local b = name:byte(i)
        if b < 128 or b >= 192 then
            chars = chars + 1
            if chars > 15 then cut = i - 1; break end
        end
        i = i + 1
    end
    if cut < #name then name = name:sub(1, cut):gsub("%s+$", "") end
    return (ns.Upper and ns.Upper(name)) or name:upper()
end

local function RebuildDamageProcs()
    local db = Db()
    local tempIds, hasImbue = ReadWeaponTempEnchants()
    local bySchool = {}
    local function addOne(sch, rec)
        local list = bySchool[sch]
        if not list then list = {}; bySchool[sch] = list end
        for i = 1, #list do
            if (rec.id and list[i].id == rec.id) or (rec.eid and list[i].eid == rec.eid) then return end
        end
        list[#list + 1] = rec
    end
    local function add(rec)
        if rec.schools then
            for i = 1, #rec.schools do addOne(rec.schools[i], rec) end
        elseif rec.school then
            addOne(rec.school, rec)
        end
    end

    st.flameWrathWorn = (st.item[16] == 11809)
    local fireConflict = SchoolEnchantConflict(4, tempIds, hasImbue, 11809)
    st.flameWrathFiery = (st.flameWrathWorn and fireConflict == "enchant") or false

    if st.flameWrathWorn and db.flameWrath ~= false then
        add({ id = 11809, school = 4, title = "FLAME WRATH", spellIcon = 16559, procSpells = { 16559, 16560 }, isFlameWrath = true })
    end
    if db.trinketDamageProcs ~= false then
        for i = 1, #DAMAGE_PROC_SLOTS do
            local tid = st.item[DAMAGE_PROC_SLOTS[i]]
            local def = tid and TRINKET_DAMAGE_PROCS[tid]
            if def then add(def) end
        end
        local custom = EP.GetCustomDamageProcs()
        for i = 1, #custom do
            local c = custom[i]
            local worn = false
            for j = 1, #DAMAGE_PROC_SLOTS do
                if st.item[DAMAGE_PROC_SLOTS[j]] == c.id then worn = true; break end
            end
            if worn then
                local built = TRINKET_DAMAGE_PROCS[c.id]
                if built then
                    add(built)
                else
                    add({ id = c.id, school = c.school, custom = true })
                end
            end
        end
        -- Built-in temporary weapon oils & Warlock Firestones (Shadow Oil 25, Frost Oil 26, Firestone 1803/1823..1825)
        -- activate automatically whenever no equipped item/trinket already claims that school.
        local itemSchools = {}
        for sch in pairs(bySchool) do itemSchools[sch] = true end
        if tempIds then
            for eid in pairs(tempIds) do
                local edef = ENCHANT_DAMAGE_PROCS[eid]
                if edef and not itemSchools[edef.school] then addOne(edef.school, edef) end
            end
        end
    end

    local active, conflict = {}, {}
    for sch, list in pairs(bySchool) do
        if #list > 1 then
            conflict[sch] = "multi"
        else
            local why = SchoolEnchantConflict(sch, tempIds, hasImbue, list[1].id, list[1].eid)
            if why then
                conflict[sch] = why
            else
                active[sch] = list[1]
            end
        end
    end
    for _, proc in pairs(active) do
        if proc.id and (proc.custom or not (S.ItemTexture and S.ItemTexture(proc.id))) then
            EP.RequestCustomItem(proc.id)
        end
    end
    st.activeProcs = active
    st.procConflict = conflict
    st.flameOpt, st.trinketOpt = db.flameWrath, db.trinketDamageProcs
    ns.hasDamageProc = next(active) ~= nil
end

local function EquippedItem(get, getId, slot)
    local item, eid
    if type(get) == "function" then
        local ok, link = pcall(get, "player", slot)
        if ok then item, eid = ParseLink(link) end
    end
    if not item and type(getId) == "function" then
        local ok, id = pcall(getId, "player", slot)
        if ok and Plain(id) and type(id) == "number" and id > 0 then item = id end
    end
    return item, eid
end

local function ScanEnchants()
    st.itemsPaused = nil
    local get = _G.GetInventoryItemLink
    local getId = _G.GetInventoryItemID
    if type(get) ~= "function" and type(getId) ~= "function" then return end
    local worn = {}
    for _, slot in ipairs(SLOTS) do
        local item, eid = EquippedItem(get, getId, slot)
        st.eid[slot] = eid
        st.item[slot] = item
        -- The enchant's proc and the weapon's own, each on its own (a weapon without an enchant has no eid).
        local byE, byI = eid and BY_ENCHANT[eid], item and BY_ITEM[item]
        if byE then worn[byE.key] = (worn[byE.key] or 0) + 1 end
        if byI then worn[byI.key] = (worn[byI.key] or 0) + 1 end
    end
    for _, slot in ipairs(TRINKET_SLOTS) do
        local item = EquippedItem(get, getId, slot)
        st.item[slot] = item
        local byI = item and BY_ITEM[item]
        if byI then worn[byI.key] = (worn[byI.key] or 0) + 1 end
    end
    for _, slot in ipairs(RING_SLOTS) do
        st.item[slot] = EquippedItem(get, getId, slot)
    end
    local classSets = SET_PROCS_BY_CLASS[Class()]
    st.shadowArmor, st.fireArmor = nil, nil
    local nArmor, volcanic, necropile = 0, 0, 0
    for _, slot in ipairs(ARMOR_SLOTS) do
        local item = EquippedItem(get, getId, slot)
        -- Three pieces grant a damage proc. Rider spans cloak, weapon and either ring slot.
        if item and item >= 15053 and item <= 15055 then volcanic = volcanic + 1 end
        if NECROPILE[item] then necropile = necropile + 1 end
        if item == 284100 and st.item[16] == 284101 and (st.item[11] == 284102 or st.item[12] == 284102) then
            st.shadowArmor = true
        end
        if FIRE_ARMOR[item] then st.fireArmor = true end
        if SHADOW_ARMOR[item] then st.shadowArmor = true end
        if item then nArmor = nArmor + 1; wornArmorBuf[nArmor] = item end
    end
    if volcanic >= 3 then st.fireArmor = true end
    if necropile >= 3 then st.shadowArmor = true end
    for i = nArmor + 1, #wornArmorBuf do wornArmorBuf[i] = nil end
    if classSets and type(get) == "function" then
        local hasSpell = type(_G.IsPlayerSpell) == "function" and _G.IsPlayerSpell or nil
        for _, sp in ipairs(classSets) do
            local active = false
            for _, setDef in ipairs(sp.sets) do
                local ids, need, count = setDef[1], setDef[2], 0
                for i = 1, nArmor do
                    if ids[wornArmorBuf[i]] then count = count + 1 end
                end
                if count >= need then active = true; break end
            end
            if not active and hasSpell and sp.passives then
                for _, pid in ipairs(sp.passives) do
                    local okS, known = pcall(hasSpell, pid)
                    if okS and Plain(known) and known == true then active = true; break end
                end
            end
            if active then worn[sp.key] = 1 end
        end
    end
    st.worn = worn
    RefreshShamanLightningShieldOOC()
    RebuildDamageProcs()
end
EP.ScanEnchants = ScanEnchants

-- Equipment and shield casts can change while both consumers are off. ApplyEvents asks
-- about damage before OnOptionCombat runs, so the first reader must refresh the snapshot.
local function ResumeItems()
    local db = Db()
    if st.itemsPaused then
        if WatchingItems() then ScanEnchants() end
    elseif st.activeProcs and (st.flameOpt ~= db.flameWrath or st.trinketOpt ~= db.trinketDamageProcs) then
        -- The equipped items are current. Re-evaluate only their eligibility
        -- before ApplyEvents decides which lines the new settings need.
        RebuildDamageProcs()
    end
end

-- Direct spell-damage procs (Flame Wrath 11809, Heart of Wyrmthalak 22321, Highborne Research Tablet 260205,
-- Darkmoon Card: Maelstrom 19289, plus user-added custom items). DoTs emit SPELL_PERIODIC_DAMAGE, never SPELL_DAMAGE.
local SCHOOL_CASTS = {
    [4] = {
        instant = { "fireBlast", "blastWave", "flamestrike", "fireNova", "immolate", "conflagrate",
            "flameShock", "searingPain", "scorch" },
        proj    = { "fireball", "pyroblast", "incinerate", "frostfireBolt", "soulFire" },
        channel = { "rainOfFire", "hellfire" },
        trap    = { "explosiveTrap" },
    },
    [64] = {
        instant = { "arcaneBlast", "arcaneWrath", "arcaneExplosion", "moonfire", "starfire" },
        proj    = { "arcaneShot" },
        channel = { "arcaneMissiles", "volley" },
    },
    [8] = {
        instant = { "earthShock", "chainLightning" },
        proj    = { "lightningBolt", "wrath" },
        channel = { "hurricane" },
    },
    [16] = {
        instant = { "coneOfCold", "frostShock", "frostNova" },
        proj    = { "frostbolt", "iceLance", "frostfireBolt" },
        channel = { "blizzard" },
    },
    [32] = {
        instant = { "mindBlast", "shadowWordDeath", "shadowburn" },
        proj    = { "shadowBolt", "deathCoil" },
        channel = { "mindFlay", "wrack" },
    },
}
-- Fire items block attribution on use, without silencing a whole school while equipped.
-- Seconds from cast success. Allow for the longest flight (30 yd at 14 yd/s,
-- 45 yd at 25 yd/s, 40 yd at 14 yd/s for Goblin Mortar), or the last pulse.
local FIRE_ITEM_VETO_IDS = {
    -- Instant effects, short throws and triggered hits.
    [1940] = 1.5, [4065] = 1.5, [4067] = 1.5, [4069] = 1.5, [10578] = 1.5,
    [11351] = 1.5, [12278] = 1.5, [12543] = 1.5, [12562] = 1.5, [13184] = 1.5,
    [13241] = 1.5, [15239] = 1.5, [15851] = 1.5, [17283] = 1.5, [18374] = 1.5,
    [19784] = 1.5, [26789] = 1.5, [1252554] = 1.5, [1269192] = 1.5, [1269268] = 1.5,
    [1269272] = 1.5, [1269334] = 1.5, [1284784] = 1.5, [1295039] = 1.5, [1326475] = 1.5,
    -- Dynamite, grenades and other projectiles, including SAF-T and EZ-Thro.
    [4054] = 2.4, [4061] = 2.4, [4062] = 2.4, [4064] = 1.7, [4066] = 1.7,
    [4068] = 2.1, [8331] = 2.4, [12419] = 2.4, [12421] = 2.4, [13237] = 3.2,
    [13808] = 2.4, [19769] = 2.1, [23000] = 2.4, [23063] = 2.4, [1269155] = 2.4,
    [1269161] = 1.7, [1269216] = 1.7, [1269264] = 2.4, [1269270] = 2.4,
    [1269278] = 2.4, [1269282] = 2.4, [1269330] = 2.1, [1284780] = 2.4,
    [1298707] = 3.2, [1337177] = 1.8, [1309685] = 1.5,
    [434488] = 30.6, [436445] = 1.5, -- Shawarmageddon: Spicy! and its Fire Strike
    -- Oil of Immolation, Thunderbrew's Boot Flask, Goblin Dragon Gun and Cloak of Fire.
    [11350] = 15.6, [12257] = 5.6, [13183] = 10.6, [18364] = 15.6,
}
local SHADOW_PROC_VETO_IDS = {
    [16375] = true, -- Faintly Glowing Skull
    [1260198] = true, -- Undead Touch of the Grave (Forever)
}
local fw = {
    fireItemAt = nil, castUntil = {}, channelUntil = {}, channelFallback = {},
    obsAt = {}, obsUsed = {}, obsConsumedAt = {}, shield = {},
    shadowFrame = { at = nil, items = {} },
    hits = 0, dpHits = 0, plateHits = 0, batched = 0, drop = 0,
    dpVetoCast = 0, dpVetoItem = 0, dpVetoChan = 0, dpVetoOpt = 0, dpDropBatched = 0,
}
EP.flameWrathState = fw

-- Flametongue, Dragonbreath Chili and Spicy! can add Fire damage to melee hits.
-- The player's spell name can arrive on either side of the hit in its frame.
function EP.NoteShieldSpell(now, id)
    if id == 18818 then fw.shield[4] = now
    elseif id == 18817 then fw.shield[32] = now
    elseif id == 10444 or id == 16368 or id == 29469 or id == 29470 or id == 15851 or id == 436445 then
        fw.shield.otherFire = now
    end
end

local function Recent(at, now, limit)
    return at and at <= now and now - at <= limit
end

-- Touch of the Grave and Shadow Oil both hit with Shadow. The client names each ahead of its hit
-- or at the end of the hit's frame, in their order: names that came first wait here for theirs.
local shadowNames, SHADOW_OIL = {}, 350026
function EP.NoteShadowName(now, spellID)
    if spellID ~= SHADOW_OIL and not SHADOW_PROC_VETO_IDS[spellID] then return end
    while shadowNames[1] and now - shadowNames[1].at > 0.05 do table.remove(shadowNames, 1) end
    shadowNames[#shadowNames + 1] = { at = now, id = spellID }
end

-- The spell a Shadow hit of the player's belongs to by a name waiting for it, or nil.
local function ShadowName(now)
    while shadowNames[1] and now - shadowNames[1].at > 0.05 do table.remove(shadowNames, 1) end
    local first = shadowNames[1]
    if not first or first.at == now then return nil end
    table.remove(shadowNames, 1)
    return first.id
end

function EP.NoteShadowProcVeto(now)
    now = now or ns.Now()
    local lim = now + 0.25
    if not fw.castUntil[32] or lim > fw.castUntil[32] then fw.castUntil[32] = lim end
    -- In 93.5 % of recorded Forever Undead Touch-of-the-Grave procs, SPELL_UPDATE_COOLDOWN(1260198)
    -- arrives AFTER CL+UC(school 32) in the exact same frame (t_CD == t_UC). Revoke any unobserved
    -- Shadow proc card emitted earlier in this same frame before the client renders it.
    local sf = fw.shadowFrame
    if sf and sf.at == now and #sf.items > 0 then
        for i = 1, #sf.items do
            local rec = sf.items[i]
            if rec and rec.payload then
                if ns.RevokeMessage then ns.RevokeMessage(rec.payload) end
                if rec.offTarget then
                    fw.plateHits = math.max(0, (fw.plateHits or 0) - 1)
                else
                    fw.dpHits = math.max(0, (fw.dpHits or 0) - 1)
                end
                fw.dpVetoCast = (fw.dpVetoCast or 0) + 1
            end
            sf.items[i] = nil
        end
        sf.at = nil
    end
end

local function NoteObservedProc(now, spellID, isCooldown)
    local sch = OBSERVED_PROC_SCHOOL[spellID]
    if not sch then return false end
    local proc = st.activeProcs and st.activeProcs[sch]
    if not (proc and proc.requireObserved) then return false end
    -- For ICD spells (e.g. Rumination 1306682), ignore cooldown-ready or GCD callbacks so an expiring ICD cannot
    -- open a false hit window. In Forever combat duration/startTime are secret while isActive/isOnGCD stay NeverSecret.
    if isCooldown and OBSERVED_ICD_SPELLS[spellID] and C_Spell and type(C_Spell.GetSpellCooldown) == "function" then
        local ok, info = pcall(C_Spell.GetSpellCooldown, spellID)
        if ok and Plain(info) and type(info) == "table" then
            if (Plain(info.isActive) and info.isActive == false)
                or (Plain(info.isOnGCD) and info.isOnGCD == true)
                or (Plain(info.duration) and info.duration == 0) then
                return false
            end
        end
    end
    -- A matching cooldown callback arriving right after the cast already emitted must not open a second hit credit.
    local consumed = fw.obsConsumedAt[sch]
    if isCooldown and consumed and now >= consumed and now - consumed <= 0.15 then return true end
    fw.obsAt[sch] = now
    fw.obsUsed[sch] = false
    return true
end
EP.NoteObservedProc = NoteObservedProc

function EP.FlameWrathActive()
    local db = Db()
    local p4 = st.activeProcs and st.activeProcs[4]
    return p4 ~= nil and p4.id == 11809 and db.flameWrath ~= false and ns.ProcCardsOn(db)
end

function EP.DamageProcActive()
    local db = Db()
    if not ns.ProcCardsOn(db) then return false end
    ResumeItems()
    return st.activeProcs ~= nil and next(st.activeProcs) ~= nil
end

function EP.HasActiveDamageProcSchool(school)
    local db = Db()
    if not ns.ProcCardsOn(db) then return false end
    local proc = st.activeProcs and st.activeProcs[school]
    if not proc then return false end
    if proc.isFlameWrath and db.flameWrath == false then return false end
    if not proc.isFlameWrath and db.trinketDamageProcs == false then return false end
    return true
end

local function ProcSpells(proc, school)
    return (proc.procSpellsBySchool and proc.procSpellsBySchool[school]) or proc.procSpells
end

function EP.DamageProcObserved(school, now, castAtId, cdAtId)
    local proc = st.activeProcs and st.activeProcs[school]
    if not proc then return false end
    if proc.requireObserved then
        local obsAt = fw.obsAt[school]
        return obsAt ~= nil and not fw.obsUsed[school] and now >= obsAt and now - obsAt <= 0.05
    end
    local spells = ProcSpells(proc, school)
    if not spells then return false end
    for i = 1, #spells do
        local sid = spells[i]
        local at = castAtId and castAtId[sid]
        if at and now - at >= 0 and now - at <= 0.05 then return true end
        local cat = cdAtId and cdAtId[sid]
        if cat and now - cat >= 0 and now - cat <= 0.05 then return true end
    end
    return false
end

function m.lines()
    return EP.DamageProcActive()
end

-- The target's side of EP.HoldPlateHit: an observed-only proc (Rumination) whose name stands behind its hit in the same
-- frame. Only a hit that was the frame's one candidate is told; of two, nothing says which was the proc's. It waits as
-- long as the name does: where names come ahead (December 2026), the proc's own hit follows a moment later, takes the
-- name (EmitDamageProcHit), and the hit before it was another strike's.
local EmitDamageProcHit
local heldTarget = {}
local function HoldTargetHit(now, action, flag, amount, school)
    heldTarget[#heldTarget + 1] = { at = now, action = action, flag = flag, amount = amount, school = school }
    if #heldTarget > 1 then return end
    ns.After(0, function()
        local list = heldTarget
        heldTarget = {}
        local h = list[1]
        if #list > 1 or fw.obsAt[h.school] ~= h.at then return end
        ns.After(0.05, function()
            if fw.obsAt[h.school] == h.at and not fw.obsUsed[h.school] then
                EmitDamageProcHit("target", h.at, h.action, h.flag, h.amount, h.school, true, "SPELL_DAMAGE", nil, false)
            end
        end)
    end)
end

function EmitDamageProcHit(unit, now, action, flag, amount, school, own, lineKind, hitSpell, observed, savedAnchor)
    if action ~= "WOUND" or own ~= true or lineKind ~= "SPELL_DAMAGE" then return false end
    local offTarget = unit ~= nil and unit ~= "target"
    if offTarget and school == 1 then return false end
    local proc = st.activeProcs and st.activeProcs[school]
    if not proc then return false end
    local db = Db()
    if not ns.ProcCardsOn(db) or (proc.isFlameWrath and db.flameWrath == false)
        or (not proc.isFlameWrath and db.trinketDamageProcs == false) then
        fw.dpVetoOpt = (fw.dpVetoOpt or 0) + 1
        return false
    end
    if proc.exactSpell and Plain(hitSpell) and type(hitSpell) == "number"
        and hitSpell ~= ProcSpells(proc, school)[1] then return false end
    if proc.id == 1168 then
        local shield = fw.shield
        if school == 4 then
            if Recent(shield.otherFire, now, 0.13) then return false end
            -- One blast can strike many enemies, but its name must not also
            -- confirm an extra attack on the same enemy within that batch.
            if Recent(shield[unit], now, 0.05) then return false end
            -- A late spell name cannot tell two pending Fire hits on one enemy
            -- apart. Reject both, regardless of the order of frame callbacks.
            local waiting = shield.pending and shield.pending[unit]
            if waiting and not savedAnchor then
                waiting.ambiguous = true
                return false
            end
        end
        observed = observed or (Plain(hitSpell) and type(hitSpell) == "number") or Recent(shield[school], now, 0.05)
        if not savedAnchor and (not observed or (school == 4 and Recent(shield.swing, now, 0.13))) then
            -- Keep the original plate while waiting for the frame's incoming melee hit
            -- or a late spell name. An outgoing swing can also carry unnamed Flametongue.
            local anchor = ns.CaptureMessageAnchor and ns.CaptureMessageAnchor(offTarget and unit or nil) or {}
            local pending
            if school == 4 then
                pending = {}
                shield.pending = shield.pending or {}
                shield.pending[unit] = pending
            end
            ns.After(0, function()
                if pending then
                    shield.pending[unit] = nil
                    if pending.ambiguous then return end
                end
                if shield ~= fw.shield or not st.activeProcs or st.activeProcs[school] ~= proc then return end
                EmitDamageProcHit(unit, now, action, flag, amount, school, true, lineKind, nil, observed, anchor)
            end)
            return true
        end
        if not observed and (not Recent(shield.taken, now, 0.10)
            or (school == 4 and Recent(shield.swing, now, 0.13))) then return false end
    end
    if proc.requireObserved then
        if offTarget then return false end
        if Plain(hitSpell) and type(hitSpell) == "number" then
            local matched = false
            local spells = proc.procSpells
            if spells then
                for i = 1, #spells do
                    if spells[i] == hitSpell then matched = true; break end
                end
            end
            if not matched then return false end
        end
        local obsAt = fw.obsAt[school]
        if not obsAt or fw.obsUsed[school] or now < obsAt or now - obsAt > 0.05 then
            if not hitSpell and not (obsAt == now and fw.obsUsed[school]) then HoldTargetHit(now, action, flag, amount, school) end
            return false
        end
        fw.obsUsed[school] = true
        fw.obsConsumedAt[school] = now
    end
    if school == 4 and fw.fireItemAt and (now - fw.fireItemAt) <= 1.50 then
        fw.dpVetoItem = (fw.dpVetoItem or 0) + 1
        return false
    end
    local shadow = school == 32 and ShadowName(now) or nil
    if shadow and (shadow ~= SHADOW_OIL or proc.exactSpell) then
        fw.dpVetoCast = (fw.dpVetoCast or 0) + 1
        return false
    end
    observed = observed or shadow == SHADOW_OIL
    local untilAt = fw.castUntil[school]
    if untilAt and now <= untilAt and shadow ~= SHADOW_OIL then
        fw.dpVetoCast = (fw.dpVetoCast or 0) + 1
        return false
    end
    local chUntil = fw.channelUntil and fw.channelUntil[school]
    if chUntil and now <= chUntil then
        fw.dpVetoChan = (fw.dpVetoChan or 0) + 1
        return false
    end
    local chFb = fw.channelFallback and fw.channelFallback[school]
    if chFb and now <= chFb then
        fw.dpVetoChan = (fw.dpVetoChan or 0) + 1
        return false
    end

    local anchor = savedAnchor or (ns.CaptureMessageAnchor and ns.CaptureMessageAnchor(offTarget and unit or nil) or nil)
    if offTarget and not (anchor and anchor.plate) then return false end
    if proc.id == 1168 and school == 4 then fw.shield[unit] = now end

    if offTarget then
        fw.plateHits = (fw.plateHits or 0) + 1
    elseif proc.isFlameWrath then
        fw.hits = fw.hits + 1
    else
        fw.dpHits = fw.dpHits + 1
    end
    local schInfo = DAMAGE_SCHOOLS[school] or DAMAGE_SCHOOLS[4]
    local title = proc.title or CustomProcTitle(proc.id)
    local icon = (proc.id and S.ItemTexture and S.ItemTexture(proc.id))
        or (proc.spellIcon and S.SpellTexture and S.SpellTexture(proc.spellIcon))
        or (schInfo.fallbackSpell and S.SpellTexture and S.SpellTexture(schInfo.fallbackSpell))
        or nil
    local crit = (Plain(flag) and flag == "CRITICAL") == true
    local payload = {
        title = title,
        color = schInfo.color,
        icon = icon,
        anchor = anchor,
        hits = { { amount = amount, crit = crit } },
        crit = crit,
        strong = crit,
        compact = offTarget or nil,
        noStandIn = offTarget or nil,
    }
    if ns.Emit then
        ns.Emit("spec", payload)
    end
    if school == 32 and not observed then
        local sf = fw.shadowFrame
        if sf.at ~= now then
            sf.at = now
            for i = #sf.items, 1, -1 do sf.items[i] = nil end
        end
        sf.items[#sf.items + 1] = { payload = payload, offTarget = offTarget }
    end
    return true
end

function EP.OnTargetSpellHit(now, action, flag, amount, school, own, lineKind, hitSpell)
    return EmitDamageProcHit("target", now, action, flag, amount, school, own, lineKind, hitSpell, false)
end
EP.OnTargetFireHit = EP.OnTargetSpellHit

function EP.OnPlateSpellHit(unit, now, action, flag, amount, school, own, lineKind, hitSpell, observed)
    if not (Plain(unit) and type(unit) == "string" and unit:sub(1, 9) == "nameplate") then return false end
    return EmitDamageProcHit(unit, now, action, flag, amount, school, own, lineKind, hitSpell, observed == true)
end

-- A hit on another enemy's nameplate in a group, before anything named the proc: at a low frame rate the name
-- stands behind the hits of its own frame. Kept until the frame is over (Events.lua, OnUnitCombat).
local held = {}
function EP.HoldPlateHit(unit, now, action, flag, amount, school, castAtId, cdAtId)
    if #held >= 16 then return end
    held[#held + 1] = { unit = unit, at = now, action = action, flag = flag, amount = amount, school = school }
    if #held > 1 then return end
    ns.After(0, function()
        local list = held
        held = {}
        for i = 1, #list do
            local h = list[i]
            if EP.DamageProcObserved(h.school, h.at, castAtId, cdAtId) then
                EP.OnPlateSpellHit(h.unit, h.at, h.action, h.flag, h.amount, h.school, true, "SPELL_DAMAGE", nil, true)
            end
        end
    end)
end

local onCustomChange
function EP.OnCustomProcChange(fn) onCustomChange = fn end

local function NotifyCustomChange()
    local wasDP = EP.DamageProcActive()
    ScanEnchants()
    if EP.DamageProcActive() ~= wasDP then
        if S.Locked() then
            st.fwApplyPending = true
        elseif ns.ApplyEvents then
            st.fwApplyPending = false
            pcall(ns.ApplyEvents)
        end
    end
    if type(onCustomChange) == "function" then pcall(onCustomChange) end
end

function EP.AddCustomDamageProc(itemID, school)
    itemID = tonumber(itemID)
    school = tonumber(school)
    if not (itemID and itemID > 0 and itemID == math.floor(itemID)) then return false, "invalid" end
    if not (school and CUSTOM_DAMAGE_SCHOOLS[school]) then return false, "school" end
    local db = ns.db
    if not db then return false, "nodb" end
    if type(db.customDamageProcs) ~= "table" then db.customDamageProcs = {} end
    local list = db.customDamageProcs
    for i = 1, #list do
        if list[i] and list[i].id == itemID then
            list[i].school = school
            NotifyCustomChange()
            return true
        end
    end
    if #list >= MAX_CUSTOM_PROCS then return false, "full" end
    list[#list + 1] = { id = itemID, school = school }
    NotifyCustomChange()
    return true
end

function EP.RemoveCustomDamageProc(itemID)
    itemID = tonumber(itemID)
    local db = ns.db
    local list = db and type(db.customDamageProcs) == "table" and db.customDamageProcs or nil
    if not (list and itemID) then return false end
    for i = 1, #list do
        if list[i] and list[i].id == itemID then
            table.remove(list, i)
            if #list == 0 then db.customDamageProcs = nil end
            NotifyCustomChange()
            return true
        end
    end
    return false
end

local function Mode()
    if not ns.GearTimersOn() then return "off" end
    local v = Db().endgameProcs
    if v == "off" or v == "on" then return v end
    return "auto"
end

local function PotionsOn()
    return Db().combatPotions ~= false and ns.GearTimersOn()
end

local function WardOn()
    return Db().fearWard ~= false and ns.GearTimersOn()
end

-- Whether an enchant's signet is wanted: on shows every enchant this class can have a buff of, auto only the worn.
local function Want(def)
    local mode = Mode()
    if mode == "off" or not BuffOf(def) then return false end
    return mode == "on" or (st.worn[def.key] or 0) > 0
end

local function GearActive()
    for _, def in ipairs(ENCHANTS) do
        if Want(def) then return true end
    end
    return false
end

local function ActiveNow()
    return PotionsOn() or WardOn() or GearActive()
end
EP.Active = ActiveNow

local function HasBuiltGear()
    for _, def in ipairs(ENCHANTS) do
        if st.built[def.key] then return true end
    end
    return false
end

local anchor = S.Anchor("endgameProc", L.MOD_GEAR, 200, -96, C.W, C.H)
anchor.module = m
anchor.scaleKey = "gearProcScale"
anchor.enabled = ActiveNow
EP.anchor = anchor

local ui = {
    frame = nil,
    chain = nil,     -- gear-proc AuraContainer's own addon wrapper (alpha-controlled without touching game containers)
    gearBox = nil,   -- single shared FlowLayout AuraContainer hosting one AddAuraGroup per wanted gear proc
    potWrap = nil,   -- combat-potion AuraContainer's own addon wrapper (chained OOC after ui.gearBox)
    wardWrap = nil,  -- Fear Ward AuraContainer's own addon wrapper (chained OOC behind the potions)
    boxes = {},      -- key -> its AuraContainer (gear proc keys -> ui.gearBox; "potions" and "fearWard" -> their own)
    crusaderDual = nil, -- native 2-instance Crusader glow detector & clipped gold overlay ({ clip, box, carrier, slots })
    sample = nil,
    secs = {},       -- every signet's seconds (EP.RefreshFonts)
}
EP.ui = ui

-- Gold glow for dual simultaneous Crusader procs ("now" tone): static 1 px gold border over the
-- emerald rim plus a breathing additive gold halo & corner accents within +-DUAL_PAD (2 px) of the 34x34 signet so
-- neighbouring signets at GAP = 4 never overlap and no nested SetClipsChildren breaks the outer dual-detector clip.
local DUAL_GOLD_CORE = { 1.000, 0.910, 0.580 }
local DUAL_GOLD_SOFT = { 1.000, 0.722, 0.188 }
local DUAL_GOLD_CORNER = { 1.000, 0.949, 0.722 }

local function AddGlowLine(parent, color, alpha, inset, sides, px)
    local lines = ns.UI.Lines(parent, color, inset, "OVERLAY", 2, sides, px)
    for _, tex in pairs(lines) do
        tex:SetColorTexture(color[1], color[2], color[3], alpha)
        if tex.SetBlendMode then tex:SetBlendMode("ADD") end
    end
    return lines
end

local function BuildSignetGlow(parent)
    local UI = ns.UI
    local gold = UI.SIGNAL and UI.SIGNAL.now and UI.SIGNAL.now.line or { 1.000, 0.812, 0.329 }
    local g = CreateFrame("Frame", nil, parent)
    g:SetAllPoints(parent)
    g:EnableMouse(false)

    -- Solid gold rim over the emerald top/left/right signet lines; leaves the 3 px bottom foot bar readable.
    g.rim = UI.Lines(g, gold, 1, "OVERLAY", 1, "tlr", 1)

    -- Breathing additive glow layer (zero nested SetClipsChildren so outer clip always masks).
    local pulse = CreateFrame("Frame", nil, g)
    pulse:SetAllPoints(g)
    pulse:EnableMouse(false)
    pulse.core = AddGlowLine(pulse, DUAL_GOLD_CORE, 0.95, 0, "tlrb", 1)
    pulse.inner = AddGlowLine(pulse, gold, 0.42, 2, "tlr", 2)
    pulse.halo = AddGlowLine(pulse, gold, 0.80, -1, "tlrb", 1)
    pulse.outer = AddGlowLine(pulse, DUAL_GOLD_SOFT, 0.38, -C.DUAL_PAD, "tlrb", 1)

    -- Crisp gold corner accents 1 px outside the signet (accent without reaching past +-2 px).
    pulse.corners = {}
    for _, c in ipairs({
        { "TOPLEFT", -1, 1 }, { "TOPRIGHT", 1, 1 },
        { "BOTTOMLEFT", -1, -1 }, { "BOTTOMRIGHT", 1, -1 },
    }) do
        local pt, ox, oy = c[1], c[2], c[3]
        local h = UI.Fill(pulse, "OVERLAY", DUAL_GOLD_CORNER, 0.95, 3)
        h:SetSize(6, 2)
        h:SetPoint(pt, pulse, pt, ox, oy)
        if h.SetBlendMode then h:SetBlendMode("ADD") end
        local v = UI.Fill(pulse, "OVERLAY", DUAL_GOLD_CORNER, 0.95, 3)
        v:SetSize(2, 6)
        v:SetPoint(pt, pulse, pt, ox, oy)
        if v.SetBlendMode then v:SetBlendMode("ADD") end
        pulse.corners[#pulse.corners + 1] = h
        pulse.corners[#pulse.corners + 1] = v
    end

    local ag = pulse:CreateAnimationGroup()
    ag:SetLooping("BOUNCE")
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.42)
    a:SetDuration(0.55)
    a:SetSmoothing("IN_OUT")
    g.pulse, g.anim = pulse, ag

    function g:SetLit(on)
        if on then
            self:Show()
            self.anim:Play()
        else
            self.anim:Stop()
            self:Hide()
        end
    end
    return g
end

-- Refresh ClipsChildren on our own addon wrapper after layout/show (as Reminders.lua RefreshShieldClip:
-- a clip set before the frame has its screen rect can clip to zero until toggled once laid out).
local function RefreshCrusaderClip()
    local clip = ui.crusaderDual and ui.crusaderDual.clip
    if clip and type(clip.SetClipsChildren) == "function" then
        pcall(clip.SetClipsChildren, clip, false)
        pcall(clip.SetClipsChildren, clip, true)
    end
end

-- Native 2-instance Crusader (Holy Strength 20007) detector: an invisible horizontal FlowLayout AuraContainer with
-- step DUAL_STEP (160 px) and maxFrameCount = 2. The glow carrier hangs off its TOPRIGHT at -2 * DUAL_STEP (-320 px)
-- inside a 76x38 SetClipsChildren window over the two Crusader signets:
--   0 active -> carrier at x = -320 (clipped out)
--   1 active -> carrier at x = -160 (clipped out)
--   2 active -> carrier at x =    0 (both Crusader signets glow gold, no secret reads in combat).
local function BuildCrusaderDualGlow(gearBox)
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then return false, ShortErr(whyA) end
    local util = _G.AnchorUtil
    local axis = util and util.FlowLayoutAxis and util.FlowLayoutAxis.Horizontal
    local flow = util and util.FlowDirection
    if not (axis and flow and flow.Right and flow.Down) then return false, "no flow layout" end
    local clip, box, carrier, slots
    local ok, err = pcall(function()
        local pairW = 2 * C.SIG + C.GAP
        clip = CreateFrame("Frame", nil, ui.chain, "DisableUntrustedLayoutScriptsTemplate")
        clip:SetSize(pairW + 2 * C.DUAL_PAD, C.SIG + 2 * C.DUAL_PAD)
        clip:SetPoint("TOPLEFT", gearBox, "TOPLEFT", -C.DUAL_PAD, C.DUAL_PAD)
        clip:SetFrameLevel(gearBox:GetFrameLevel() + 8)
        clip:EnableMouse(false)
        clip:SetClipsChildren(true)
        clip:Show()

        box = CreateFrame("AuraContainer", nil, clip, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        if box:SetUnit("player") == false then error("unit refused", 0) end
        box:SetFlowLayoutAxis(axis)
        box:SetFlowLayoutAnchorPoint("TOPLEFT")
        box:SetFlowLayoutGrowthDirection(flow.Right, flow.Down)
        box:SetSize(1, 1)
        box:SetPoint("TOPLEFT", gearBox, "TOPLEFT", 0, 0)
        local added = box:AddAuraGroup("EP_crusader_dual", "HELPFUL", {
            maxFrameCount = 2,
            candidateFilters = { includeSpellIDs = { [20007] = true } },
            layout = { elementWidth = C.DUAL_STEP, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(C.DUAL_STEP, 1)
                b:SetAlpha(0)
                b:EnableMouse(false)
            end,
        })
        if added == false then error("group refused", 0) end
        box:Show()

        carrier = CreateFrame("Frame", nil, clip, "DisableUntrustedLayoutScriptsTemplate")
        carrier:SetSize(pairW, C.SIG)
        carrier:SetPoint("TOPLEFT", box, "TOPRIGHT", -2 * C.DUAL_STEP, 0)
        carrier:SetFrameLevel(clip:GetFrameLevel() + 1)
        carrier:EnableMouse(false)
        carrier:Show()

        slots = {}
        for i = 1, 2 do
            local slot = CreateFrame("Frame", nil, carrier)
            slot:SetSize(C.SIG, C.SIG)
            slot:SetPoint("TOPLEFT", carrier, "TOPLEFT", (i - 1) * (C.SIG + C.GAP), 0)
            slot:EnableMouse(false)
            slot.glow = BuildSignetGlow(slot)
            slot.glow:SetLit(true)
            slots[i] = slot
        end
    end)
    if not ok then
        if box then pcall(function() box:Hide() end) end
        if clip then pcall(function() clip:Hide() end) end
        return false, ShortErr(err)
    end
    ui.crusaderDual = { clip = clip, box = box, carrier = carrier, slots = slots }
    st.dualBuilt, st.dualFailed, st.dualErr, st.tries.dual = true, nil, nil, nil
    RefreshCrusaderClip()
    return true
end

-- A signet (UI.Signet): the buff's icon, the seconds left in its middle and the foot that runs down with the buff
-- (the time left has to show visually). In a fight the game
-- writes both (SetDurationText, SetDurationBar: as the seal and Reckoning fields, Prot.lua and Twist.lua); the preview
-- sets them itself. pop: false for the preview's row (the game's own signets get theirs handed to the button).
local function BuildSignetFace(parent, buffID, pop)
    local s = ns.UI.Signet(parent, { size = C.SIG, tone = C.TONE, pop = pop })
    s:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    local tex = S.SpellTexture(buffID) or S.SpellTexture(C.ICON_FALLBACK)
    if tex then s.icon:SetTexture(tex) end
    ui.secs[#ui.secs + 1] = s.time
    return s.icon, s.foot, s.time, s
end

-- Whole seconds, "12" and not "12 s" (Prot.lua, Twist.lua SecondsFormatter); nil where the client has none.
local formatter
local function SecondsFormatter()
    if formatter ~= nil then return formatter or nil end
    formatter = false
    local su = _G.C_StringUtil
    if not (su and type(su.CreateNumericRuleFormatter) == "function") then return nil end
    local ok, made = pcall(su.CreateNumericRuleFormatter)
    if not (ok and made) then return nil end
    if pcall(made.SetBreakpoints, made, { { threshold = 0, step = 1, format = "%d" } }) then formatter = made end
    return formatter or nil
end

-- The game's own countdown in a signet the container made: the seconds and the running foot. Every call guarded: a
-- client that refuses one keeps the signet, without that part (/hc check: timed=).
local function BindDuration(b, icon, foot, secs)
    pcall(b.SetIcon, b, icon)
    local fmt = SecondsFormatter()
    local text = (fmt and pcall(b.SetDurationText, b, secs, { textFormatter = fmt }))
        or pcall(b.SetDurationText, b, secs, {})
    local running = _G.Enum and _G.Enum.StatusBarTimerDirection and _G.Enum.StatusBarTimerDirection.RemainingTime
    local bar = pcall(b.SetDurationBar, b, foot, { direction = running })
    return text and true or false, bar and true or false
end

local function CreateFlowContainer(parent)
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then return nil, ShortErr(whyA) end
    local util = _G.AnchorUtil
    local axis = util and util.FlowLayoutAxis and util.FlowLayoutAxis.Horizontal
    local flow = util and util.FlowDirection
    if not (axis and flow and flow.Right and flow.Down) then return nil, "no flow layout" end
    local box
    local ok, err = pcall(function()
        box = CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        if box:SetUnit("player") == false then error("unit refused", 0) end
        box:SetFlowLayoutAxis(axis)
        box:SetFlowLayoutAnchorPoint("TOPLEFT")
        box:SetFlowLayoutGrowthDirection(flow.Right, flow.Down)
        box:SetSize(1, C.SIG)
        box:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
        box:Show()
    end)
    if not ok then
        if box then pcall(function() box:Hide() end) end
        return nil, ShortErr(err)
    end
    return box
end

local function AddSignetGroup(box, key, filter, maxCount, includeIDs, fallbackIcon, layoutIndex)
    local ok, err = pcall(function()
        local gKey = "EP_" .. key
        if type(box.HasAuraGroup) == "function" and box:HasAuraGroup(gKey) then return end
        -- Each frame carries the gap behind its signet so FlowLayout places consecutive signets with their gap.
        -- Forever Blizzard_CustomAuraContainer.lua:158-159,178-179,675-754 validates & sorts layoutIndex/groupSpacing;
        -- Blizzard_AuraContainerShared.lua:155-164 defines defaults; AnchorUtil.lua:615,693 skips empty groups.
        local layout = {
            elementWidth = C.SIG + C.GAP,
            elementHeight = C.SIG,
            elementSpacing = 0,
            groupSpacing = 0,
        }
        if layoutIndex then layout.layoutIndex = layoutIndex end
        local added = box:AddAuraGroup(gKey, filter or "HELPFUL", {
            maxFrameCount = maxCount or 1,
            candidateFilters = { includeSpellIDs = includeIDs },
            layout = layout,
            initializeFrame = function(b)
                b:SetSize(C.SIG + C.GAP, C.SIG)
                b:EnableMouse(false)
                local icon, foot, secs, signet = BuildSignetFace(b, fallbackIcon, true)
                st.timedText[key], st.timedBar[key] = BindDuration(b, icon, foot, secs)
                S.BindAuraMotion(b, signet, st.popped, key)
            end,
        })
        if added == false then error("group refused", 0) end
    end)
    if not ok then return false, ShortErr(err) end
    return true
end

local function BuildPotionContainer()
    local box, why = CreateFlowContainer(ui.potWrap)
    if not box then return nil, why end
    local ids = {}
    for id in pairs(POTION_IDS) do ids[id] = true end
    -- Two slots so a longer Stoneshield (90/120 s) and a 30 s combat potion can show side by side.
    -- All 28 combat potions are strictly self-only consumables; HELPFUL avoids dropping item-cast buffs.
    local ok, gWhy = AddSignetGroup(box, "potions", "HELPFUL", 2, ids, POTION_SAMPLE_ICON[Class()] or C.POTION_FALLBACK)
    if not ok then
        pcall(function() box:Hide() end)
        return nil, gWhy
    end
    return box
end

-- One slot; HELPFUL without PLAYER, because the priest who cast it is somebody else.
local function BuildWardContainer()
    local box, why = CreateFlowContainer(ui.wardWrap)
    if not box then return nil, why end
    local ok, gWhy = AddSignetGroup(box, "fearWard", "HELPFUL", 1, { [C.FEAR_WARD] = true }, C.FEAR_WARD)
    if not ok then
        pcall(function() box:Hide() end)
        return nil, gWhy
    end
    return box
end

local SAMPLE_WARD = { buff = C.FEAR_WARD, isWard = true }

local function SamplePotionDef(class)
    return { buff = POTION_SAMPLE_ICON[class or Class() or ""] or C.POTION_FALLBACK, isPotion = true }
end

-- The mover's preview while unlocked: worn gear procs plus a class combat potion when enabled, and Fear Ward where
-- one of the mover's places is left.
-- Wearing two Crusader weapons shows both Crusader signets with their gold dual-proc glow right in the unlock preview.
local function SampleDefs()
    local list = {}
    local gearOn, potOn = Mode() ~= "off", PotionsOn()
    if gearOn then
        local gearLimit = potOn and (C.MAX - 1) or C.MAX
        local dualCrusader = (st.worn.crusader or 0) >= 2 and gearLimit - #list >= 2
        if dualCrusader then
            list[#list + 1] = { key = "crusader", buff = 20007, dualGlow = true }
            list[#list + 1] = { key = "crusader", buff = 20007, dualGlow = true }
        end
        for _, def in ipairs(ENCHANTS) do
            if not (dualCrusader and def.key == "crusader")
                and BuffOf(def) and (st.worn[def.key] or 0) > 0 and #list < gearLimit then
                list[#list + 1] = def
            end
        end
        if #list == 0 then
            -- An example proc only fills up: potion and Fear Ward are on, a proc of nothing worn is not.
            local limit = 2 - (potOn and 1 or 0) - (WardOn() and 1 or 0)
            for _, def in ipairs(ENCHANTS) do
                if BuffOf(def) and #list < limit then list[#list + 1] = def end
            end
        end
    end
    if potOn and #list < C.MAX then
        list[#list + 1] = SamplePotionDef()
    end
    if WardOn() and #list < C.MAX then list[#list + 1] = SAMPLE_WARD end
    return list
end

local function BuildSampleRow(parent, defs, count)
    count = count or C.MAX
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(count * C.SIG + (count - 1) * C.GAP, C.H)
    row.signets = {}
    for i = 1, count do
        local s = CreateFrame("Frame", nil, row)
        s:SetSize(C.SIG, C.SIG)
        s:SetPoint("TOPLEFT", row, "TOPLEFT", (i - 1) * (C.SIG + C.GAP), 0)
        local signet
        s.icon, s.foot, s.secs, signet = BuildSignetFace(s, defs[i] and BuffOf(defs[i]) or C.ICON_FALLBACK, false)
        s.signet = signet
        s.dualGlow = BuildSignetGlow(s)
        s.dualGlow:SetFrameLevel(signet:GetFrameLevel() + 6)
        s.dualGlow:SetLit(false)
        s.secs:SetText(({ "12", "8", "26", "95" })[i])
        signet:SetFoot(({ 0.8, 0.45, 0.87, 0.53 })[i])
        row.signets[i] = s
    end
    function row.Paint(list)
        for i, s in ipairs(row.signets) do
            local def = list[i]
            if def then
                s.isPotion, s.isWard = def.isPotion == true, def.isWard == true
                local tex = S.SpellTexture(BuffOf(def))
                    or S.SpellTexture(def.isPotion and C.POTION_FALLBACK or C.ICON_FALLBACK)
                if tex then s.icon:SetTexture(tex) end
                s.dualGlow:SetLit(def.dualGlow == true)
                s:Show()
            else
                s.isPotion, s.isWard = false, false
                s.dualGlow:SetLit(false)
                s:Hide()
            end
        end
    end
    row.Paint(defs)
    return row
end

-- Position the combat-potion wrapper right behind the shared gear AuraContainer (or at TOPLEFT when gear procs are off/empty).
-- Strictly out of combat; never touches any Blizzard AuraContainer.
local function AnchorPotWrap()
    if S.Locked() or not ui.potWrap then return end
    ui.potWrap:ClearAllPoints()
    if Mode() ~= "off" and ui.gearBox and HasBuiltGear() then
        local ok = pcall(ui.potWrap.SetPoint, ui.potWrap, "TOPLEFT", ui.gearBox, "TOPRIGHT", 0, 0)
        if ok then return end
    end
    ui.potWrap:SetPoint("TOPLEFT", ui.frame, "TOPLEFT", 0, 0)
end

-- Fear Ward's wrapper stands behind the last row that is on. A row switched off keeps its width while a buff of it
-- runs, so it is skipped and not anchored to.
local function AnchorWardWrap()
    if S.Locked() or not ui.wardWrap then return end
    local prev = PotionsOn() and st.built.potions and ui.boxes.potions
        or (Mode() ~= "off" and HasBuiltGear() and ui.gearBox)
    ui.wardWrap:ClearAllPoints()
    if prev and pcall(ui.wardWrap.SetPoint, ui.wardWrap, "TOPLEFT", prev, "TOPRIGHT", 0, 0) then return end
    ui.wardWrap:SetPoint("TOPLEFT", ui.frame, "TOPLEFT", 0, 0)
end

local EnsureFrames, Update

local function ScheduleRetry()
    if st.retryPending or S.Locked() then return end
    if (st.retryCount or 0) >= RETRY_MAX then return end
    if type(ns.After) ~= "function" then return end
    st.retryPending = true
    st.retryCount = (st.retryCount or 0) + 1
    local delay = st.retryCount <= RETRY_FAST and 1 or 5
    ns.After(delay, function()
        st.retryPending = false
        if S.Locked() or not ActiveNow() then return end
        EnsureFrames()
        Update()
    end)
end

local function RecordFail(key, why)
    st.tries[key] = (st.tries[key] or 0) + 1
    if HardErr(why) or st.tries[key] >= BUILD_TRIES then
        st.failed[key] = why
        st.lastErr[key] = nil
        return false
    end
    st.lastErr[key] = why
    return true
end

EnsureFrames = function()
    if not ActiveNow() then st.pending, st.aurasClosed = false, false; return end
    if S.Locked() then st.pending = true; return end
    if not ui.frame then
        local f = S.AnchorFrame(anchor)
        f:SetFrameStrata("MEDIUM")
        ui.frame = f
        -- Addon-owned wrappers: shown or dimmed as a whole, so that nothing of the game's is touched once built
        -- (the containers' alpha must not be set in a fight).
        -- ui.potWrap anchors to ui.gearBox (AddAuraGroup stamps UntrustedLayoutScriptExecution),
        -- so it must inherit DisableUntrustedLayoutScriptsTemplate at creation or the engine rejects the SetPoint.
        ui.chain = CreateFrame("Frame", nil, f)
        ui.chain:SetAllPoints(f)
        ui.potWrap = CreateFrame("Frame", nil, f, "DisableUntrustedLayoutScriptsTemplate")
        ui.potWrap:SetSize(C.SIG * 2 + C.GAP, C.H)
        ui.potWrap:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        ui.wardWrap = CreateFrame("Frame", nil, f, "DisableUntrustedLayoutScriptsTemplate")
        ui.wardWrap:SetSize(C.SIG, C.H)
        ui.wardWrap:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        ui.sample = BuildSampleRow(f, SampleDefs())
        ui.sample:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        ui.sample:Hide()
        S.Visible(f, false)
    end
    if AurasClosed() then
        st.pending, st.aurasClosed = true, true
        ScheduleRetry()
        return
    end
    st.pending, st.aurasClosed = false, false
    local needRetry = false
    local wantAnyGear = false
    for _, def in ipairs(ENCHANTS) do
        if Want(def) and not st.built[def.key] and not st.failed[def.key] then
            wantAnyGear = true
            break
        end
    end
    if wantAnyGear then
        local gearBox, gearErr = ui.gearBox, nil
        if not gearBox then
            gearBox, gearErr = CreateFlowContainer(ui.chain)
            if gearBox then ui.gearBox = gearBox end
        end
        if gearBox then
            for idx, def in ipairs(ENCHANTS) do
                if Want(def) and not st.built[def.key] and not st.failed[def.key] then
                    local buffID = BuffOf(def)
                    -- Fixed maxFrameCount, not what is worn now: a second Crusader weapon put on later shows too.
                    local okG, whyG = AddSignetGroup(gearBox, def.key, def.filter or "HELPFUL", def.max or 1, { [buffID] = true }, buffID, idx)
                    if okG then
                        ui.boxes[def.key], st.built[def.key] = gearBox, true
                        st.tries[def.key], st.lastErr[def.key] = nil, nil
                    elseif RecordFail(def.key, whyG) then
                        needRetry = true
                    end
                end
            end
            if not HasBuiltGear() then
                pcall(function() gearBox:Hide() end)
                ui.gearBox = nil
            end
        else
            for _, def in ipairs(ENCHANTS) do
                if Want(def) and not st.built[def.key] and not st.failed[def.key] then
                    if RecordFail(def.key, gearErr) then needRetry = true end
                end
            end
        end
    end
    if st.built.crusader and ui.gearBox and not st.dualBuilt and not st.dualFailed then
        local okD, whyD = BuildCrusaderDualGlow(ui.gearBox)
        if not okD then
            st.tries.dual = (st.tries.dual or 0) + 1
            if HardErr(whyD) or st.tries.dual >= BUILD_TRIES then
                st.dualFailed, st.dualErr = whyD, nil
            else
                st.dualErr, needRetry = whyD, true
            end
        end
    end
    if PotionsOn() and not st.built.potions and not st.failed.potions then
        local box, why = BuildPotionContainer()
        if box then
            ui.boxes.potions, st.built.potions = box, true
            st.tries.potions, st.lastErr.potions = nil, nil
        elseif RecordFail("potions", why) then
            needRetry = true
        end
    end
    if WardOn() and not st.built.fearWard and not st.failed.fearWard then
        local box, why = BuildWardContainer()
        if box then
            ui.boxes.fearWard, st.built.fearWard = box, true
            st.tries.fearWard, st.lastErr.fearWard = nil, nil
        elseif RecordFail("fearWard", why) then
            needRetry = true
        end
    end
    if needRetry then
        st.pending = true
        ScheduleRetry()
    end
    AnchorPotWrap()
    AnchorWardWrap()
end

local function FrameShown()
    if not ui.frame then return false end
    local gearOn, potOn = Mode() ~= "off", PotionsOn()
    return (gearOn and (GearActive() or HasBuiltGear())) or (potOn and st.built.potions == true)
        or (WardOn() and st.built.fearWard == true)
end

Update = function()
    if st.unlocked and ActiveNow() then
        EnsureFrames()
        if ui.frame and ui.sample then
            S.Visible(ui.chain, false)
            S.Visible(ui.potWrap, false)
            S.Visible(ui.wardWrap, false)
            ui.sample.Paint(SampleDefs())
            ui.sample:Show()
            S.Visible(ui.frame, true)
        end
        return
    end
    if ui.sample then ui.sample:Hide() end
    if not ui.frame then return end
    AnchorPotWrap()
    AnchorWardWrap()
    -- Containers stay in their chain once built and show whatever buff is up — also out of combat on pre-pot or
    -- after a fight while a proc/potion is still running (empty AuraContainers draw nothing and take no room).
    -- Only our own addon wrapper frames are shown or dimmed, never Blizzard's containers.
    local gearOn, potOn = Mode() ~= "off", PotionsOn()
    S.Visible(ui.chain, gearOn)
    S.Visible(ui.potWrap, potOn)
    S.Visible(ui.wardWrap, WardOn())
    S.Visible(ui.frame, FrameShown())
    if gearOn then RefreshCrusaderClip() end
end
EP.Update = Update

anchor.OnUnlock = function(on)
    st.unlocked = on == true
    Update()
end

-- The seconds of every signet, in the font chosen now (out of a fight; a button the game closes refuses quietly).
function EP.RefreshFonts()
    if S.Locked() then return end
    for _, fs in ipairs(ui.secs) do pcall(ns.SetFont, fs, C.SECS, "OUTLINE") end
end

local function ExtendVeto(sch, lim)
    if not fw.castUntil[sch] or lim > fw.castUntil[sch] then fw.castUntil[sch] = lim end
end

local function SyncDamageProcEvents(wasDP)
    if EP.DamageProcActive() == wasDP then return end
    if S.Locked() then
        st.fwApplyPending = true
    elseif S.Wants then
        st.fwApplyPending = false
        S.Wants()
    elseif ns.ApplyEvents then
        st.fwApplyPending = false
        pcall(ns.ApplyEvents)
    end
end

local function SyncShamanShieldCast(spellID, watching)
    if Class() ~= "SHAMAN" then return end
    local lightning = S.Is("lightningShield", spellID)
    if not lightning and not S.Is("waterShield", spellID) then return end
    if st.shamanLSActive == lightning then return end
    -- Shield casts are already delivered for the class. Remember just the school
    -- conflict during a pause, without reading gear or building any proc list.
    local wasDP = watching and EP.DamageProcActive()
    st.shamanLSActive = lightning
    if watching then
        RebuildDamageProcs()
        SyncDamageProcEvents(wasDP)
    end
end

-- No item scans during a pause. Limit spell matching to the schools of known
-- player casts, keeping both schools for Frostfire Bolt.
local vetoSchools, vetoAction = {}, {}
for school, casts in pairs(SCHOOL_CASTS) do
    local single = { [school] = true }
    local function RegVeto(keys, kind, dur)
        if not keys then return end
        for i = 1, #keys do
            local key = keys[i]
            local clsGate = (key == "shadowBolt" and "WARLOCK") or (key == "frostbolt" and "MAGE") or nil
            -- All ranks of this cast share the same immutable rule.
            local rec = { sch = school, kind = kind, dur = dur, cls = clsGate }
            for _, id in ipairs(S.RANKS[key] or {}) do
                -- A multi-school spell needs the full match below.
                vetoSchools[id] = vetoSchools[id] and SCHOOL_CASTS or single
                local prev = vetoAction[id]
                if not prev then vetoAction[id] = rec
                elseif prev.sch then vetoAction[id] = { prev, rec }
                else prev[#prev + 1] = rec end
            end
        end
    end
    RegVeto(casts.instant, "instant", 0.40)
    RegVeto(casts.proj, "proj", 2.10)
    RegVeto(casts.trap, "trap", 60.0)
    RegVeto(casts.channel, "channel", 5.80)
end

local function ApplyVetoRec(rec, now, cls)
    if rec.cls and cls ~= rec.cls then return end
    if rec.kind == "channel" then
        if not (fw.channelUntil and fw.channelUntil[rec.sch]) then
            fw.channelFallback[rec.sch] = now + rec.dur
        end
    else
        ExtendVeto(rec.sch, now + rec.dur)
    end
end

local function HandleChannelEvent(starting, spellID, active)
    if spellID == 13183 then
        fw.channelFallback[4] = nil
        fw.channelUntil[4] = starting and ns.Now() + FIRE_ITEM_VETO_IDS[13183] or nil
        if not starting then ExtendVeto(4, ns.Now() + 0.25) end
        return
    end
    if not (active and next(active) ~= nil) then return end
    local now = ns.Now()
    for sch in pairs(active) do
        local sc = SCHOOL_CASTS[sch]
        local ch = sc and sc.channel
        if ch then
            for i = 1, #ch do
                if S.Is(ch[i], spellID) then
                    -- Clear any SUCCEEDED channel fallback once real CHANNEL_START/STOP signals arrive.
                    if fw.channelFallback then fw.channelFallback[sch] = nil end
                    if starting then
                        -- 16 s ceiling covers full 15 s Hellfire and 10 s Hurricane; CHANNEL_STOP clears immediately.
                        fw.channelUntil[sch] = now + 16.0
                    else
                        fw.channelUntil[sch] = nil
                        -- Keep a 1.20 s tail after channel stop so in-flight Arcane Missiles bolts never false-trigger.
                        ExtendVeto(sch, now + 1.20)
                    end
                    break
                end
            end
        end
    end
end

local function ReadSnapSlot(get, slot)
    local ok, link = pcall(get, "player", slot)
    return (ok and Plain(link) and link) or false
end

local function TempSnapTuple()
    local hasPoison, t1, t2, tn = false, 0, 0, 0
    local ws = _G.Enum and _G.Enum.WeaponSlot
    local et = _G.Enum and _G.Enum.ItemEnchantType
    local imbueType = et and et.Imbue
    local ci = _G.C_Item
    local function addEid(eid)
        if eid == t1 or eid == t2 then return end
        tn = tn + 1
        if tn == 1 then t1 = eid
        elseif tn == 2 then
            if eid < t1 then t2 = t1; t1 = eid else t2 = eid end
        end
    end
    if ws and ci and type(ci.GetWeaponEnchantInfo) == "function" then
        tempWeaponSlots[1], tempWeaponSlots[2] = ws.MainHand, ws.OffHand
        for sIdx = 1, 2 do
            local slotEnum = tempWeaponSlots[sIdx]
            if slotEnum ~= nil then
                local ok, list = pcall(ci.GetWeaponEnchantInfo, slotEnum)
                if ok and Plain(list) and type(list) == "table" then
                    for i = 1, #list do
                        local e = list[i]
                        if Plain(e) and type(e) == "table" and Plain(e.hasEnchant) and e.hasEnchant == true then
                            local eid = Plain(e.enchantID) and type(e.enchantID) == "number" and e.enchantID > 0 and e.enchantID or nil
                            if imbueType and Plain(e.enchantType) and e.enchantType == imbueType then
                                if not (eid and NON_POISON_IMBUES[eid]) then hasPoison = true end
                            end
                            if eid then addEid(eid) end
                        end
                    end
                end
            end
        end
    elseif type(_G.GetWeaponEnchantInfo) == "function" then
        local ok, hasMH, _, _, mhId, hasOH, _, _, ohId = pcall(_G.GetWeaponEnchantInfo)
        if ok then
            if Plain(hasMH) and hasMH and Plain(mhId) and type(mhId) == "number" and mhId > 0 then addEid(mhId) end
            if Plain(hasOH) and hasOH and Plain(ohId) and type(ohId) == "number" and ohId > 0 then addEid(ohId) end
        end
    end
    return hasPoison, tn, t1, t2
end

function m.OnEvent(_, event, a1, a2, a3)
    local watching = WatchingItems()
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not (Plain(a1) and a1 == "player" and Plain(a3) and type(a3) == "number") then return end
        SyncShamanShieldCast(a3, watching)
        EP.NoteShieldSpell(ns.Now(), a3)
        if OBSERVED_PROC_SCHOOL[a3] then
            if watching then NoteObservedProc(ns.Now(), a3, false) end
            return
        end
        local fireWindow = FIRE_ITEM_VETO_IDS[a3]
        if fireWindow then
            local now = ns.Now()
            fw.fireItemAt = now
            if a3 == 13183 then
                if not fw.channelUntil[4] then fw.channelFallback[4] = now + fireWindow end
            elseif fireWindow > 1.5 then
                ExtendVeto(4, now + fireWindow)
            end
            return
        end
        if a3 == 426320 or a3 == 426331 then -- Shadowflame and Invocation
            ExtendVeto(36, ns.Now() + 0.40)
            return
        end
        if SHADOW_PROC_VETO_IDS[a3] then
            ExtendVeto(32, ns.Now() + 0.60)
            return
        end
        -- The shield's Flamestrike shares its localized name with the Mage spell.
        if a3 == 18818 or a3 == 18816 then return end
        -- O(1) direct dispatch for all catalogued spell ranks (zero S.Is / pairs loops).
        local act = vetoAction[a3]
        if act then
            local now = ns.Now()
            local cls = Class()
            if act.sch then
                ApplyVetoRec(act, now, cls)
            else
                for i = 1, #act do ApplyVetoRec(act[i], now, cls) end
            end
            return
        end
        -- Fallback for uncatalogued localized rank IDs while a damage proc is active.
        local active = watching and st.activeProcs
        if not (active and next(active) ~= nil) then return end
        local now = ns.Now()
        for sch in pairs(active) do
            local sc = SCHOOL_CASTS[sch]
            if sc then
                local matched = false
                for i = 1, #sc.instant do
                    if S.Is(sc.instant[i], a3) then
                        ExtendVeto(sch, now + 0.40)
                        matched = true
                        break
                    end
                end
                if not matched then
                    local cls = Class()
                    for i = 1, #sc.proj do
                        local key = sc.proj[i]
                        -- Shadow Oil (Shadow Bolt) and Frost Oil (Frostbolt) must not self-veto non-Warlock/non-Mage classes.
                        if not ((key == "shadowBolt" and cls ~= "WARLOCK") or (key == "frostbolt" and cls ~= "MAGE"))
                            and S.Is(key, a3) then
                            -- 2.10 s covers 36-41 yd projectiles (Wrath, Shadow Bolt, Fireball, Lightning Bolt).
                            ExtendVeto(sch, now + 2.10)
                            matched = true
                            break
                        end
                    end
                end
                if not matched and sc.trap then
                    for i = 1, #sc.trap do
                        if S.Is(sc.trap[i], a3) then
                            -- Explosive Trap stays armed for up to 60 s, even between pulls.
                            ExtendVeto(sch, now + 60.0)
                            matched = true
                            break
                        end
                    end
                end
                if not matched and sc.channel then
                    for i = 1, #sc.channel do
                        if S.Is(sc.channel[i], a3) then
                            -- Separate fallback in case a client fires SUCCEEDED without CHANNEL_START; cleared on real CHANNEL_START/STOP.
                            if not (fw.channelUntil and fw.channelUntil[sch]) then
                                fw.channelFallback[sch] = now + 5.80
                            end
                            break
                        end
                    end
                end
            end
        end
        return
    end
    if event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if Plain(a1) and a1 == "player" and Plain(a3) and type(a3) == "number" then
            HandleChannelEvent(event == "UNIT_SPELLCAST_CHANNEL_START", a3, vetoSchools[a3] or (watching and st.activeProcs))
        end
        return
    end
    if event == "UNIT_AURA" then
        if Plain(a1) and a1 == "player" and Class() == "SHAMAN" and not AurasClosed()
            and (st.shamanLSActive ~= false or (st.activeProcs and st.activeProcs[8] ~= nil)) then
            local prev = st.shamanLSActive
            RefreshShamanLightningShieldOOC()
            if watching and st.shamanLSActive ~= prev then
                local wasDP = EP.DamageProcActive()
                RebuildDamageProcs()
                SyncDamageProcEvents(wasDP)
            end
        end
        return
    end
    if not watching then
        if event == "PLAYER_ENTERING_WORLD" and Class() == "SHAMAN" then RefreshShamanLightningShieldOOC() end
        return
    end
    if event == "GET_ITEM_INFO_RECEIVED" then
        if Plain(a1) and type(a1) == "number" and Plain(a2) and a2 == true and type(onCustomChange) == "function" then
            local custom = EP.GetCustomDamageProcs()
            for i = 1, #custom do
                if custom[i].id == a1 then pcall(onCustomChange); break end
            end
        end
        return
    end
    if event == "UNIT_INVENTORY_CHANGED" then
        if not (Plain(a1) and a1 == "player") then return end
        -- Fast scalar guard (zero string allocation): ammo consumption (Hunter) and poison procs (Rogue)
        -- fire UNIT_INVENTORY_CHANGED on every shot/swing without changing weapons, trinkets, rings, or temp oils.
        local snap = st.invSnap
        local get = snap and _G.GetInventoryItemLink
        if type(get) == "function" then
            local v11, v12 = ReadSnapSlot(get, 11), ReadSnapSlot(get, 12)
            local v13, v14 = ReadSnapSlot(get, 13), ReadSnapSlot(get, 14)
            local v16, v17, v18 = ReadSnapSlot(get, 16), ReadSnapSlot(get, 17), ReadSnapSlot(get, 18)
            local pFlag, tn, t1, t2 = TempSnapTuple()
            if tn <= 2 and snap[1] == v13 and snap[2] == v14 and snap[3] == v16 and snap[4] == v17
                and snap[5] == v18 and snap[6] == pFlag and snap[7] == tn and snap[8] == t1 and snap[9] == t2
                and snap[10] == v11 and snap[11] == v12 then
                return
            end
            snap[1], snap[2], snap[3], snap[4], snap[5] = v13, v14, v16, v17, v18
            snap[6], snap[7], snap[8], snap[9] = pFlag, tn, t1, t2
            snap[10], snap[11] = v11, v12
        end
    end
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_EQUIPMENT_CHANGED" then
        st.retryCount = 0
        st.invSnap = nil
    end
    local wasDP = EP.DamageProcActive()
    ScanEnchants()
    local get = not st.invSnap and _G.GetInventoryItemLink
    if type(get) == "function" then
        local pFlag, tn, t1, t2 = TempSnapTuple()
        st.invSnap = {
            ReadSnapSlot(get, 13), ReadSnapSlot(get, 14),
            ReadSnapSlot(get, 16), ReadSnapSlot(get, 17), ReadSnapSlot(get, 18),
            pFlag, tn, t1, t2,
            ReadSnapSlot(get, 11), ReadSnapSlot(get, 12),
        }
    end
    if EP.DamageProcActive() ~= wasDP then
        if S.Locked() then
            st.fwApplyPending = true
        elseif ns.ApplyEvents then
            st.fwApplyPending = false
            pcall(ns.ApplyEvents)
        end
    end
    EnsureFrames()
    Update()
end

local function ClearObservedProcs()
    fw.shield = {}
    for k in pairs(fw.obsAt) do fw.obsAt[k] = nil end
    for k in pairs(fw.obsUsed) do fw.obsUsed[k] = nil end
    for k in pairs(fw.obsConsumedAt) do fw.obsConsumedAt[k] = nil end
    if fw.shadowFrame then
        fw.shadowFrame.at = nil
        local items = fw.shadowFrame.items
        for i = #items, 1, -1 do items[i] = nil end
    end
end

local function PauseItems()
    st.itemsPaused, st.invSnap, st.activeProcs = true, nil, nil
    ns.hasDamageProc = nil
    ClearObservedProcs()
    -- The next pull can lock aura reads before the player unmutes the cards.
    if Class() == "SHAMAN" and not S.Locked() then RefreshShamanLightningShieldOOC() end
    Update()
end

function m.OnCombat(_, entering)
    if not entering then
        -- Channels stop when combat ends; keep castUntil intact so active Oil of Immolation pulses (15.6 s)
        -- and armed Explosive Traps (60 s) stay vetoed across fast chain-pulls.
        for k in pairs(fw.channelUntil) do fw.channelUntil[k] = nil end
        for k in pairs(fw.channelFallback) do fw.channelFallback[k] = nil end
        ClearObservedProcs()
    end
    if not WatchingItems() then PauseItems(); return end
    if not entering then
        st.retryCount = 0
        local wasDP = EP.DamageProcActive()
        ScanEnchants()
        if (EP.DamageProcActive() ~= wasDP or st.fwApplyPending) and not S.Locked() and ns.ApplyEvents then
            st.fwApplyPending = false
            pcall(ns.ApplyEvents)
        end
        EnsureFrames()
    end
    Update()
end

function m.OnProfile()
    st.retryCount = 0
    if not WatchingItems() then PauseItems(); return end
    local wasDP = EP.DamageProcActive()
    ScanEnchants()
    if EP.DamageProcActive() ~= wasDP then
        if S.Locked() then
            st.fwApplyPending = true
        elseif S.Wants then
            st.fwApplyPending = false
            S.Wants()
        elseif ns.ApplyEvents then
            st.fwApplyPending = false
            pcall(ns.ApplyEvents)
        end
    end
    EnsureFrames()
    Update()
end

function m.OnOptionCombat()
    if not WatchingItems() then PauseItems(); return end
    ResumeItems()
    Update()
end

function m.State()
    local mode = Mode()
    local pot = PotionsOn() or WardOn()
    if mode == "off" and not pot then return false, "option:endgameProcs" end
    if mode == "on" or pot or GearActive() then return true, nil end
    return false, "noEnchant"
end

local function FormatBoxState(key)
    if st.built[key] then
        local dual = ""
        if key == "crusader" then
            if st.dualBuilt then
                dual = ":dual"
            elseif st.dualFailed then
                dual = ":dual=err:" .. st.dualFailed
            elseif st.dualErr then
                dual = ":dual=retry:" .. st.dualErr
            end
        end
        return key .. dual .. ((st.timedText[key] == false or st.timedBar[key] == false)
            and (":timed=" .. (st.timedText[key] and "T" or "F") .. (st.timedBar[key] and "T" or "F")) or "")
            .. (st.popped[key] == false and ":pop=F" or "")
    elseif st.failed[key] then
        return key .. ":err:" .. st.failed[key]
    elseif st.lastErr[key] then
        return key .. ":retry:" .. st.lastErr[key]
    end
end

function m.Check(_, add)
    local worn, boxes = {}, {}
    for _, def in ipairs(ENCHANTS) do
        local n = st.worn[def.key]
        if n and n > 0 then worn[#worn + 1] = def.key .. (n > 1 and ("x" .. n) or "") .. (BuffOf(def) and "" or "(noBuff)") end
        local b = FormatBoxState(def.key)
        if b then boxes[#boxes + 1] = b end
    end
    local pb = FormatBoxState("potions")
    if pb then boxes[#boxes + 1] = pb end
    local wb = FormatBoxState("fearWard")
    if wb then boxes[#boxes + 1] = wb end
    -- Each field its own part, so that S.Wrap breaks between them instead of cutting a long line.
    add("mode=" .. Mode())
    add("pot=" .. (PotionsOn() and "T" or "F"))
    add("ward=" .. (WardOn() and "T" or "F"))
    add("worn=" .. (#worn > 0 and table.concat(worn, ",") or "-"))
    if #boxes == 0 then
        add("boxes=-")
    else
        local cur, tag = "", "boxes="
        for _, b in ipairs(boxes) do
            local nextPart = cur == "" and (tag .. b) or (cur .. "," .. b)
            if cur ~= "" and #nextPart > 68 then
                add(cur)
                cur, tag = "boxes+=" .. b, "boxes+="
            else
                cur = nextPart
            end
        end
        if cur ~= "" then add(cur) end
    end
    add(("eid=%s/%s/%s"):format(tostring(st.eid[16] or "-"), tostring(st.eid[17] or "-"), tostring(st.eid[18] or "-")))
    add(("item=%s/%s/%s"):format(tostring(st.item[16] or "-"), tostring(st.item[17] or "-"), tostring(st.item[18] or "-")))
    add("shown=" .. (FrameShown() and "T" or "F"))
    if st.aurasClosed then add("auras=closed") end
    if (st.retryCount or 0) > 0 and (st.pending or st.retryPending) then add("retry=" .. st.retryCount) end
    local b, d = fw.batched or 0, fw.drop or 0
    local bTag = (b > 0 or d > 0) and ("(b" .. b .. "/d" .. d .. ")") or ""
    add(("fw=%s/%s/%d%s"):format(st.flameWrathWorn and "T" or "F", st.flameWrathFiery and "fiery" or "ok", fw.hits, bTag))
    local dpParts = {}
    if st.activeProcs then
        for _, sch in ipairs(CHECK_SCHOOL_ORDER) do
            local p = st.activeProcs[sch]
            if p and not p.isFlameWrath then
                local tag = p.id and tostring(p.id) or ("e" .. tostring(p.eid or 0))
                dpParts[#dpParts + 1] = ("%s:%s"):format(tag, DAMAGE_SCHOOLS[sch].key:sub(1, 3))
            end
        end
    end
    if st.procConflict then
        for _, sch in ipairs(CHECK_SCHOOL_ORDER) do
            local c = st.procConflict[sch]
            if c then
                dpParts[#dpParts + 1] = ("!%s:%s"):format(DAMAGE_SCHOOLS[sch].key:sub(1, 3), c)
            end
        end
    end
    local customN = #EP.GetCustomDamageProcs()
    local vc, vi, vch, vo = fw.dpVetoCast or 0, fw.dpVetoItem or 0, fw.dpVetoChan or 0, fw.dpVetoOpt or 0
    local dbDrop, plateHits = fw.dpDropBatched or 0, fw.plateHits or 0
    if #dpParts > 0 or customN > 0 or (fw.dpHits or 0) > 0 or vc > 0 or vi > 0 or vch > 0 or vo > 0 or dbDrop > 0 then
        add(("dp=%s/%d(c=%d)"):format(#dpParts > 0 and table.concat(dpParts, ",") or "-", fw.dpHits or 0, customN))
        if plateHits > 0 then
            add("aoe=" .. plateHits)
        end
        if vc > 0 or vi > 0 or vch > 0 or vo > 0 then
            add(("veto=%d/%d/%d/%d"):format(vc, vi, vch, vo))
        end
        if dbDrop > 0 then
            add("drop=" .. dbDrop)
        end
    elseif plateHits > 0 then
        add("aoe=" .. plateHits)
    end
end

-- The raid page's & intro's preview: two class gear procs, one class combat potion and Fear Ward in one row.
function EP.Sample(parent)
    local class = Class()
    local defs = {}
    local rev
    for _, def in ipairs(ENCHANTS) do if def.key == "revelation" then rev = def end end
    if BuffOf(rev, class) then defs[#defs + 1] = rev end
    for _, def in ipairs(ENCHANTS) do
        if #defs < (C.MAX - 1) and def ~= rev and BuffOf(def, class) then defs[#defs + 1] = def end
    end
    defs[#defs + 1] = SamplePotionDef(class)
    defs[#defs + 1] = SAMPLE_WARD
    local f = BuildSampleRow(parent, defs, #defs)
    function f.Refresh()
        local gearOn, potOn, wardOn = Mode() ~= "off", PotionsOn(), WardOn()
        local allOff = not (gearOn or potOn or wardOn)
        f:SetAlpha(allOff and ns.GearTimersOn() and 0.4 or 1)   -- the module's switch dims the whole stage
        for _, s in ipairs(f.signets) do
            local on = gearOn
            if s.isPotion then on = potOn elseif s.isWard then on = wardOn end
            s:SetAlpha((on or allOff) and 1 or 0.35)
        end
    end
    function f.Extent() return 0, 2, 0, 2 end
    function f.Scale() return ns.GearProcScale() end
    f.Refresh()
    return f
end

-- The signet row's size, for the raid page's preview beside it (RaidAssist.lua).
function EP.Size()
    return C.W, C.H
end

return EP
