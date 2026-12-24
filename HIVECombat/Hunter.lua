-- Hunter.lua: the hunter's one page, four sections, each on its own talents: Survival (the weave tile and
-- the mark tag), Pet, Tracking and Marksmanship.
--
-- What the client tells, and where it is from:
--   * PLAYER_SWING(swingDuration, swingType): Enum.PlayerSwingType is MainHand 0, OffHand 1, Ranged 2
--     (wow-ui-source 3d8abb1, Blizzard_APIDocumentationGenerated/SwingTimerDocumentation.lua:72-82). Events.lua
--     uses MainHand only (MAIN_HAND); here 0 and 1 are a melee blow, 2 is the Auto Shot's own swing. Plain in a
--     fight as Events.lua measured for the main hand.
--   * The player's own casts (UNIT_SPELLCAST_SUCCEEDED with the cast rank's ID) are plain in a fight (measured).
--     Auto Shot is 75; Raptor Strike, Mongoose Bite and Strider Kick by every rank (Specs.lua, S.RANKS).
--   * C_Spell.IsSpellInRange is plain in a fight (Hammer.lua's measure for Exorcism; forever-addon-kit for melee
--     spells); C_Spell.IsSpellUsable answers two booleans (Hammer.lua, Usability). Cooldowns: Specs.lua, S.Ready.
--   * Aura containers: harmful auras on a unit that cannot be assisted may be matched by spell ID, from any
--     caster (Blizzard_CustomAuraContainer.lua:76-81, Blizzard_AuraContainerUtil.lua:51-110), and a container
--     takes the size of its flow layout (Blizzard_CustomAuraContainer.lua:799-801, SetSize(secretwrap(...))).
--     UpdateAllAuras only marks the container dirty (Blizzard_ManagedAuraContainer.lua:63-65); the container
--     itself listens to no target change (Blizzard_CustomAuraContainer.lua:589-620), so a target change asks it.
--     Only the container's buttons are closed to addon code while auras are secret
--     (Blizzard_AuraContainerFrameProviders.lua:74-87): nothing here touches one after it is made.
--   * UnitCreatureType(unit) returns name and id (UnitDocumentation.lua:1030-1045); Hammer.lua measured the id plain
--     in a fight (6 undead, 1 beast). The ids: 1 Beast, 2 Dragonkin, 3 Demon, 4 Elemental, 5 Giant, 6 Undead,
--     7 Humanoid, 9 Mechanical (CreatureType.dbc, as the classic clients have them).
--   * C_Minimap.GetNumTrackingTypes / GetTrackingInfo(i) -> { name, texture, active, type, subType, spellID },
--     MINIMAP_UPDATE_TRACKING (MinimapDocumentation.lua:61-116, 271-276, 296-311). Not measured in a fight.
--   * UnitExists / UnitIsDead for the pet: not declared secret (UnitDocumentation.lua:1192-1205,
--     1916-1929); in a fight unmeasured.
--
-- Weave tile. The Auto Shot's rhythm is the lower edge of the last gaps between own Auto Shots without a melee
-- trip between them (steps only ever lengthen a gap): haste is in it
-- without reading a value. A trip begins with the first melee blow or melee
-- cast after an Auto Shot and ends with the next Auto Shot. Whether a melee blow resets the Auto Shot (the logs:
-- the next shot 2.82 s after the last blow in the median, wowsims PR #722; forever-bugs #14 open) is told anew by
-- every trip: a shot sooner than a rhythm after the blow says no reset; one a full rhythm after it, later than
-- the shot would have come without the trip, says reset. Until a trip has told, the logs' reset stands.
-- After each trip a card: how much later the Auto Shot came than without the trip ("AUTO +0.9 s"; times are
-- plain, they are HIVE's own), and the melee hits of the trip one by one from the player's own lines, never added.
--
-- Mark tag. Built natively, as Reminders.lua's totem slide (icons for a missing buff): a container on the
-- target, one element a tag's width long for any rank of Hunter's Mark. Empty, the container is a pixel and the
-- tag hung on its start corner stands in a clipping window; with a mark it grows by the window and the tag
-- moves out of the clip. HIVE reads nothing: neither the aura nor the frames' sizes. No guess from casts and
-- durations (a target change would make it wrong). Untried in a client.
--
-- Rapid Killing is not built: the talent procs on a kill that yields
-- experience or honour, or on a target dying with the player's Serpent Sting. HIVE sees its own killing blow
-- (PARTY_KILL's colour) but neither whether the kill counted nor a sting's death; a card would guess. /hc check
-- says so, and with the developer's addon the own kill colour is noted.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain = ns.Plain
local L = ns.L
local INK = S.INK   -- obsidian (UI.COLOR.ink; its fallback in Specs.lua)

S.Text({
    HUNTER_PAGE = { "Survival", "Überleben" },
    HUNTER_SEC_SURVIVAL = { "Weave", "Weave" },
    HUNTER_SEC_MARK = { "Hunter's Mark · All Specs", "Mal des Jägers · alle Specs" },
    HUNTER_SEC_STING = { "Serpent Sting · All Specs", "Schlangenbiss · alle Specs" },
    HUNTER_SEC_PET = { "Pet · All Specs", "Begleiter · alle Specs" },
    HUNTER_SEC_TRACK = { "Tracking · All Specs", "Aufspüren · alle Specs" },
    HUNTER_AUTO = { "Auto", "Auto" },
    HUNTER_ON = { "On", "An" },
    HUNTER_OFF = { "Off", "Aus" },
    HUNTER_WEAVE = { "Weave Tile", "Weave-Kachel" },
    HUNTER_WEAVE_TIP = {
        "WEAVE to go in, HIT, STAY, then BACK before your next Auto Shot. Auto needs Strider Kick, or Expose Prey "
            .. "with Lacerating Strikes.",
        "WEAVE heißt rein, dann HIT, STAY und BACK vor dem nächsten Auto Shot. Auto braucht Strider Kick oder "
            .. "Expose Prey mit Lacerating Strikes.",
    },
    HUNTER_WEAVE_MODE = { "Weave Style", "Weave-Modus" },
    HUNTER_WEAVE_MODE_TIP = {
        "Auto is Melee with Strider Kick and Normal without it. Normal puts your shots first, Melee stays in without "
            .. "Auto Shots.",
        "Auto ist Nahkampf mit Strider Kick und Normal ohne. Normal stellt deine Schüsse voran, Nahkampf bleibt drin, "
            .. "ganz ohne Auto Shots.",
    },
    HUNTER_MODE_NORMAL = { "Normal", "Normal" },
    HUNTER_MODE_MELEE = { "Melee", "Nahkampf" },
    HUNTER_TRAP = { "Trap in Melee", "Falle im Nahkampf" },
    HUNTER_TRAP_TIP = {
        "TRAP when Immolation or Explosive Trap is ready in melee range. On works without the weave tile too.",
        "TRAP, wenn im Nahkampf Feuerbrand- oder Sprengfalle bereit ist. An geht auch ohne Weave-Kachel.",
    },
    HUNTER_WINDOW = { "Time to Go In", "Zeit zum Reingehen" },
    HUNTER_WINDOW_TIP = {
        "How long WEAVE stays up after an Auto Shot. A melee hit resets Auto Shot, so earlier is better.",
        "So lange steht WEAVE nach einem Auto Shot. Ein Nahkampftreffer setzt den Auto Shot zurück, also lieber "
            .. "früh rein.",
    },
    HUNTER_CARD = { "Weave Cards", "Weave-Karten" },
    HUNTER_CARD_TIP = {
        "Your Auto Shot delay and melee hits after each weave. Haste procs and kiting can skew the time.",
        "Auto-Shot-Verzögerung und Nahkampftreffer nach jedem Weave. Tempo-Procs und Kiten können die Zeit "
            .. "verfälschen.",
    },
    HUNTER_WARN = { "Red above", "Rot ab" },
    HUNTER_WARN_TIP = {
        "With a longer Auto Shot delay the card turns red.",
        "Bei längerer Auto-Shot-Verzögerung wird die Karte rot.",
    },
    HUNTER_MARK_ANCHOR = { "Hunter's Mark", "Mal des Jägers" },
    HUNTER_STING_ANCHOR = { "Serpent Sting", "Schlangenbiss" },
    HUNTER_MARK = { "No Hunter's Mark", "Kein Mal des Jägers" },
    HUNTER_MARK_TIP = {
        "MARK when no hunter has marked your target. Expose Prey needs the mark.",
        "MARK, wenn kein Jäger dein Ziel markiert hat. Expose Prey braucht das Mal.",
    },
    HUNTER_MARK_ALWAYS = { "Without Expose Prey", "Ohne Expose Prey" },
    HUNTER_MARK_ALWAYS_TIP = { "Then on bosses only.", "Dann nur an Bossen." },
    HUNTER_STING = { "No Serpent Sting", "Kein Schlangenbiss" },
    HUNTER_STING_TIP = {
        "NO STING in combat. Auto skips pure melee Survival.",
        "NO STING im Kampf. Auto lässt reines Nahkampf-Überleben aus.",
    },
    HUNTER_PET_OUT = { "Pet Out with Lone Wolf", "Begleiter trotz Lone Wolf" },
    HUNTER_PET_OUT_TIP = {
        "PET OUT until you dismiss your pet, even a dead one.",
        "PET OUT, bis du deinen Begleiter wegschickst, auch einen toten.",
    },
    HUNTER_NO_PET = { "No Pet", "Kein Begleiter" },
    HUNTER_NO_PET_TIP = {
        "NO PET in dungeons and raids, outside briefly on the pull. Not with Lone Wolf.",
        "NO PET in Dungeons und Raids, draußen kurz beim Pull. Nicht mit Lone Wolf.",
    },
    HUNTER_PET_LOW = { "Pet Low", "Begleiter hat wenig Leben" },
    HUNTER_PET_LOW_TIP = { "PET LOW in combat.", "PET LOW im Kampf." },
    HUNTER_PET_LOW_AT = { "Pet Health below", "Begleiter-Leben unter" },
    HUNTER_PET_LOW_AT_TIP = { "", "" },
    HUNTER_PET_LOW_SUB = { "Mend Pet", "Tier heilen" },
    HUNTER_TRACK = { "Wrong Tracking", "Falsches Aufspüren" },
    HUNTER_TRACK_TIP = {
        "With Improved Tracking. Click the warning or use your key to switch, in combat too.",
        "Mit Verbessertem Aufspüren. Klick auf die Warnung oder nimm deine Taste zum Wechseln, auch im Kampf.",
    },
    HUNTER_TRACK_KEY = { "Tracking Key", "Taste zum Aufspüren" },
    HUNTER_TRACK_KEY_TIP = {
        "Switches to the right tracking for your target. Where WoW hides the type, it does what you pick below.",
        "Wechselt zum passenden Aufspüren für dein Ziel. Wo WoW den Typ verbirgt, gilt deine Wahl darunter.",
    },
    HUNTER_TRACK_DUNGEON = { "Key in Dungeons", "Taste in Dungeons" },
    HUNTER_TRACK_DUNGEON_TIP = {
        "Picker opens a small bar at your cursor with the right one marked. Cycle goes through the types of this "
            .. "dungeon.",
        "Leiste öffnet eine kleine Auswahl am Cursor, die passende ist markiert. Wechseln geht die Typen des "
            .. "Dungeons durch.",
    },
    HUNTER_TRACK_PICKER = { "Picker", "Leiste" },
    HUNTER_TRACK_CYCLE = { "Cycle", "Wechseln" },
    HUNTER_PICKER_HEAD = { "TRACKING", "AUFSPÜREN" },
    HUNTER_PICKER_CLOSE = { "Right-click", "Rechtsklick" },
    HUNTER_ASPECT_WARN = { "Cheetah or Pack in Combat", "Gepard oder Rudel im Kampf" },
    HUNTER_ASPECT_WARN_TIP = { "So nobody gets dazed.", "Damit niemand benommen wird." },
    HUNTER_TRACK_BIND = { "Switch Tracking to Target", "Aufspüren ans Ziel anpassen" },
    HUNTER_TRACK_CLICK = { "Click", "Klick" },
    HUNTER_TRACK_CAST = { "Click to switch to %s", "Klicken für %s" },
    HUNTER_UNBOUND = { "Not Bound", "Nicht belegt" },
    HUNTER_PRESS_KEY = { "Press a key...", "Taste drücken..." },
    HUNTER_KEY_IN_USE = { "In use, press again", "Belegt, noch mal drücken" },
    HUNTER_TILE = { "Weave Tile", "Weave-Kachel" },
    HUNTER_PAGE_BM = { "Beast Mastery", "Tierherrschaft" },
    HUNTER_PAGE_MM = { "Marksmanship", "Treffsicherheit" },
    HUNTER_PAGE_SUB = { "Weaving, pet and tracking", "Weaven, Begleiter und Aufspüren" },
    HUNTER_PAGE_SUB_BM = { "Hawks, pet and tracking", "Falken, Begleiter und Aufspüren" },
    HUNTER_PAGE_SUB_MM = { "Sniper Shot, pet and tracking", "Scharfschützenschuss, Begleiter und Aufspüren" },
    HUNTER_SEC_HAWK = { "Summon Hawk", "Falke beschwören" },
    HUNTER_HAWK_TILE = { "Hawk Tile", "Falken-Kachel" },
    HUNTER_HAWK = { "Hawk Tile", "Falken-Kachel" },
    HUNTER_HAWK_TIP = {
        "HAWK when one is missing or about to end, ARCANE when both are fresh. They share a cooldown with Arcane "
            .. "Shot.",
        "HAWK, wenn ein Falke fehlt oder bald ausläuft, ARCANE bei zwei frischen. Sie teilen sich den Cooldown mit "
            .. "Arkanem Schuss.",
    },
    HUNTER_HAWK_REFRESH = { "Renew Hawk below", "Falken erneuern unter" },
    HUNTER_HAWK_REFRESH_TIP = {
        "Time left on the older hawk. 6 s is enough to keep both up.",
        "Restzeit des älteren Falken. 6 s reichen, um beide oben zu halten.",
    },
    HUNTER_SEC_SNIPER = { "Sniper Shot", "Scharfschützenschuss" },
    HUNTER_SNIPER_TILE = { "Sniper Tile", "Scharfschützen-Kachel" },
    HUNTER_SNIPER = { "Sniper Tile", "Scharfschützen-Kachel" },
    HUNTER_SNIPER_TIP = {
        "Counts down the 10 seconds and 3 shots with more range. SNIPER waits while Aimed or Arcane Shot is ready.",
        "Zählt die 10 Sekunden und 3 Schüsse mit mehr Reichweite runter. SNIPER wartet, solange Gezielter oder "
            .. "Arkaner Schuss bereit ist.",
    },
})

local TRACK_BINDING = "HIVECOMBAT_TRACK"
_G.BINDING_HEADER_HIVECOMBAT = ns.TITLE
_G["BINDING_NAME_" .. TRACK_BINDING] = L.HUNTER_TRACK_BIND

local H = {}
ns.Hunter = H

-- Swing types (SwingTimerDocumentation.lua:72-82); the client's Enum where it has them.
local function SwingType(name, fallback)
    local e = Enum and Enum.PlayerSwingType
    local v = e and e[name]
    if type(v) == "number" then return v end
    return fallback
end
local MAIN_HAND, OFF_HAND, RANGED = SwingType("MainHand", 0), SwingType("OffHand", 1), SwingType("Ranged", 2)

local C = {
    TICK = 0.1,            -- how often the tile and the tag are looked at in a fight
    GAPS = 6,              -- gaps between Auto Shots kept for the rhythm
    MEASURED = 3,          -- gaps it takes before the rhythm counts
    GAP_MIN = 0.8,         -- a gap shorter or longer is no rhythm (a second source, a pause in shooting)
    GAP_MAX = 5,
    GAP_UP = 1.08,         -- a gap this much longer than the rhythm is a short pause (kiting), not the rhythm
    GAP_TOL = 1.1,         -- this much shorter, a haste buff began (30 % let kiting move the median)
    HASTE_MAX = 20,        -- an unseen haste buff (Quick Shots 12 s) is over after this at the latest: back to the base
    HASTE_MIN = 10,        -- an unseen one may be over from this on: trips in between give no numbers
    RAPID_FIRE = 15,       -- the haste buffs the hunter casts, their known time (Forever's data: SpellDuration 8, 15 s)
    BERSERKING = 15,
    RAPID_FIRE_SET = 4,    -- Cryptstalker Armor (2 pieces) lengthens Rapid Fire: from 15 s on unsure, the base after 19 s
    RESET_SURE = 3,        -- trips saying a blow resets the shot, none saying no: the reset counts as known
    TRIP_NO_RHYTHM = 3.0,  -- no rhythm measured yet, the target lost: the trip ends this long after its last blow
    TRIP_PAUSE = 4.0,      -- the shot this much later than its due: a pause, not a trip's cost (no card, no vote)
    TRIP_LOST = 1.0,       -- no target and the next Auto Shot this late: the trip is over without one
    TRIP_MAX = 12,         -- a trip that long is no weave: no card
    EARLY = 0.2,           -- a shot this much before its due: the rhythm is stale, the trip tells nothing
    VOTES = 5,             -- trips whose reset answer is kept
    NO_RESET = 0.8,        -- a shot sooner than this share of the rhythm after the last blow: no reset
    RESET = 0.95,          -- a shot from this share on, later than without the trip: reset
    SETTLE = 0.25,         -- after a target change the tag waits this long for the container
    HINT_SECONDS = 6,      -- NO PET at a fight's start
    PET_POLL = 1,          -- how often the pet is asked
    TRACK_SECONDS = 8,
    STAY_SOON = 1.5,       -- Normal weave: stay in melee while a melee cooldown comes up within this time
    LINES = 3,             -- melee hits on a trip's card
    -- The tile: shared row geometry (Specs.lua, S.TILE; matching Twist.lua Row), 176 by 34, icons 46 wide.
    -- The shared measures (Specs.lua, S.TILE; the fallbacks are the same values).
    W = S.TILE.ICON_W * 2 + S.TILE.MID, H = S.TILE.H, ICON = S.TILE.ICON_W, PLATE_W = S.TILE.PLATE_W or 72,
    -- MARK / NO STING as chips: 18 high, the word 12; MARK_W / STING_W the least widths, the
    -- least while the client has no width for the word yet (NativeChip).
    MARK_W = 54, STING_W = 78, CHIP_GAP = 4, MARK_H = S.TILE.MARK_H or 18, MARK_SIZE = S.TILE.MARK_SIZE or 12,
    HAWK_DUR = 18.0,       -- Summon Hawk duration (wowsims/forever a73af71451, max 2 hawks, 6 s shared CD with Arcane Shot)
    HAWK_FLIGHT = 1.0,     -- ~1 s dive travel time before the 18 s hawk guardian lands
    HAWK_MAX = 2,
    STING_DUR = 15.0,      -- Serpent Sting duration for full-melee pull approach tracking (no duplicate STING while fresh)
    SNIPER_DUR = 10.0,     -- Sniper Shot buff duration & charges (wowsims/forever a73af71451, 15 s CD, 3 shot charges)
    SNIPER_CHARGES = 3,
    AUTO_DEBOUNCE = 0.25,  -- avoids double-spending a Sniper charge when swing & cast fire for the first Auto Shot
    AIMED_CD = 6,          -- Category 2 duration triggered by Aimed Shot / Multi-Shot
    KICK_CD = 8,           -- Strider Kick own + Category 2 cooldown (wowsims/forever PR #1392)
    VOLLEY_DUR = 6.0,      -- Volley channel fallback (Forever 1.60.1.71309, PR #1419: pauses swings & Auto Shot)
    VOLLEY_MAX = 10.0,     -- upper sanity cap on UnitChannelInfo end time
    PET_LOW_AT = 0.20,     -- default PET LOW threshold (20 % HP)
    ASPECT_Y = 32,         -- Slot 2 above specHint.TOPLEFT (4 + 28; clears CombatGuard Slot 1 VIPER ON +4..+28 by 4 px)
    PET_LOW_Y = 60,        -- Slot 3 above specHint.TOPLEFT (4 + 2 * 28; clears Slot 2 CHEETAH/PACK +32..+56 by 4 px)
}
-- The weave card's colours (tokens: "run" for a clean trip, the cards' one ember for a late one), with
-- this file's values where UI.lua is missing until the game restarts.
local UIK = ns.UI or {}
local GREEN = UIK.SIGNAL and UIK.SIGNAL.run.line or { 0.227, 0.816, 0.471 }
local EMBER = UIK.COLOR and UIK.COLOR.cardEmber or S.WARN.edge
local MELEE_KEYS = { "raptorStrike", "mongooseBite", "striderKick" }
local TRAP_KEYS = { "immolationTrap", "explosiveTrap", "freezingTrap", "frostTrap" }

-- Creature type ids (UnitCreatureType's second value) and the tracking spell for each kind.
local CREATURE = {
    [1] = { key = "trackBeasts", word = "BEASTS" },
    [2] = { key = "trackDragonkin", word = "DRAGONKIN" },
    [3] = { key = "trackDemons", word = "DEMONS" },
    [4] = { key = "trackElementals", word = "ELEMENTALS" },
    [5] = { key = "trackGiants", word = "GIANTS" },
    [6] = { key = "trackUndead", word = "UNDEAD" },
    [7] = { key = "trackHumanoids", word = "HUMANOIDS" },
}
local TRACK_KEYS = {}
for _, c in pairs(CREATURE) do TRACK_KEYS[#TRACK_KEYS + 1] = c.key end
table.sort(TRACK_KEYS)
S.WatchKnown(unpack(TRACK_KEYS))
S.WatchKnown("aimedShot", "arcaneShot", "multiShot", "summonHawk", "sniperShot", "immolationTrap", "explosiveTrap", "serpentSting",
    "callPet", "tameBeast")

-- Readiness of the melee spells, Normal-weave ranged shots, BM/MM spec shots, and shared-cooldown fire traps.
S.Watch("raptorStrike", 6)
S.Watch("mongooseBite", 5)
S.Watch("striderKick", C.KICK_CD)
S.Watch("aimedShot", C.AIMED_CD)
S.Watch("arcaneShot", 6)
S.Watch("summonHawk", 6)
S.Watch("sniperShot", 15)
S.Watch("immolationTrap", 30)
S.Watch("explosiveTrap", 30)
-- The shared categories (the casts below start each other's cooldown): an answer for one frees the others as the
-- client tells it, Survivalist's Discipline's shorter trap cooldown included (Specs.lua S.Share).
-- In Forever, Strider Kick (8 s) shares Category 2 with Aimed Shot and Multi-Shot (6 s).
S.Share("trap", "immolationTrap", "explosiveTrap", "freezingTrap", "frostTrap")
S.Share("arcaneHawk", "arcaneShot", "summonHawk")
S.Share("aimedMulti", "aimedShot", "multiShot", "striderKick")

local function Call(f, ...)
    if type(f) ~= "function" then return false end
    return pcall(f, ...)
end
-- A plain boolean answer, else nil.
local function Bool(f, ...)
    local ok, v = Call(f, ...)
    if ok and Plain(v) and type(v) == "boolean" then return v end
    return nil
end
local function Db() return ns.db end
---@secret-guard v accessible
---@type-narrows v number
local function Num(v) return Plain(v) and type(v) == "number" end
local function Guid(v) return Plain(v) and type(v) == "string" and v or nil end

-- Seconds as the client's language writes them: "+0.9 s", in German "+0,9 s".
local function Secs(v, signed)
    local text = (signed and "%+.1f s" or "%.1f s"):format(v)
    return (text:gsub("%.", L.NUMBER_DOT or ".", 1))
end
local function Short(v) return ((("%.1f"):format(v)):gsub("%.", L.NUMBER_DOT or ".", 1)) end
local function TF(v)
    if v == true then return "T" elseif v == false then return "F" end
    return "?"
end

-- ---------------------------------------------------------------------------------------------
-- The target: a living enemy, read plain or not at all (nil).
-- ---------------------------------------------------------------------------------------------
local function TargetEnemy()
    local exists = Bool(_G.UnitExists, "target")
    if exists == false then return false end
    if exists == nil then return nil end
    local attack, dead = Bool(_G.UnitCanAttack, "player", "target"), Bool(_G.UnitIsDead, "target")
    if attack == nil or dead == nil then return nil end
    return attack and not dead
end

local function TargetGuid()
    local fn = _G.UnitGUID
    if type(fn) ~= "function" then return nil end
    local ok, g = pcall(fn, "target")
    if not ok or not Plain(g) or type(g) ~= "string" then return nil end
    if g ~= "" then return g end
    return nil
end

-- Pull openers require being on foot. The NO PET warning does not.
local function AliveUnmounted()
    if S.PlayerDead() then return false end
    local mFn = _G.IsMounted
    if type(mFn) == "function" then
        local okM, mv = pcall(mFn)
        if okM and Plain(mv) and mv == true then return false end
    end
    return true
end

-- ---------------------------------------------------------------------------------------------
-- The module.
-- ---------------------------------------------------------------------------------------------
local m = S.Module({
    key = "hunter",
    classes = { HUNTER = true },
    tile = true,
    hints = true,
    defaults = {
        hunterWeave = "auto",        -- Auto: on with Strider Kick, or Expose Prey and Lacerating Strikes (WeaveWhy)
        hunterWeaveMode = "auto",    -- "auto" (melee with Strider Kick, else normal), "normal" (shots first) or "melee"
                                     -- (full-melee Survival without Auto Shots; wowsims sv_melee.siml / melee.apl.siml)
        hunterWeaveWindow = 0.6,     -- WEAVE this long after an Auto Shot
        hunterWeaveCard = false,     -- the card after each trip; off until seen in a fight (the
                                     -- rhythm without a readable weapon speed can be a little off)
        hunterWeaveWarn = 1.5,       -- the card's edge ember above this delay
        hunterTrap = "auto",         -- Auto: on with weave tile; On: also standalone TRAP hint in melee; Off: disabled
        hunterMark = false,          -- MARK at the target (with Expose Prey);
                                     -- off until seen in a fight
        hunterMarkAlways = false,    -- also without Expose Prey, at bosses
        hunterSting = "auto",        -- NO STING (Serpent Sting, HARMFUL|PLAYER): Auto on for all ranged & weave specs once learned (off in pure melee Survival), else On/Off
        hunterPetOut = true,         -- PET OUT with Lone Wolf
        hunterNoPet = true,          -- NO PET without Lone Wolf
        hunterPetLow = true,         -- PET LOW in combat below hunterPetLowAt (native UnitHealthPercent Step curve)
        hunterPetLowAt = 0.20,       -- threshold (0.10..0.50, step 0.05)
        hunterAspectWarn = true,     -- CHEETAH ON / PACK ON in combat (native player AuraContainer)
        hunterTrack = true,          -- TRACK <KIND> with Improved Tracking
        hunterTrackDungeon = "picker", -- "picker" (natively-highlighted 7-icon bar) or "cycle" (instance cycle)
        hunterHawk = "auto",         -- Auto: on with Summon Hawk (BM)
        hunterHawkRefresh = 6.0,     -- Refresh oldest hawk at or below this many seconds left: Arcane Shot starts the shared
                                     -- 6 s cooldown, so Arcane only while both hawks have more than 6 s (Icy Veins BM; wowsims
                                     -- turret_hawk.apl.siml "HHA"). New installs; saves keep theirs.
        hunterSniper = "auto",       -- Auto: on with Sniper Shot (MM)
    },
    events = {
        PLAYER_ENTERING_WORLD = true, PLAYER_DEAD = true,
        PLAYER_ALIVE = true, PLAYER_UNGHOST = true, PLAYER_MOUNT_DISPLAY_CHANGED = true,
        UNIT_SPELLCAST_SUCCEEDED = true, UNIT_SPELLCAST_CHANNEL_START = true, UNIT_SPELLCAST_CHANNEL_STOP = true,
        PLAYER_SWING = true, SPELL_UPDATE_COOLDOWN = true,
        PLAYER_TARGET_CHANGED = true, MINIMAP_UPDATE_TRACKING = true, UPDATE_BINDINGS = true,
        UNIT_PET = true,
        ENCOUNTER_START = true, ENCOUNTER_END = true, ZONE_CHANGED_NEW_AREA = true, LOADING_SCREEN_DISABLED = true,
    },
})
H.module = m
S.Want(m.events)
-- UNIT_PET tells of a pet that comes or goes; the pet's state is also asked once a second, for a
-- death in a fight that UNIT_PET may not bring (the same UnitExists/UnitIsDead, plain or nothing).

-- What a feature needs heard; a missing event keeps it silent and is named in /hc check.
local NEEDS = {
    weave = { "UNIT_SPELLCAST_SUCCEEDED", "PLAYER_SWING", "SPELL_UPDATE_COOLDOWN" },
    mark = { "PLAYER_TARGET_CHANGED" },
    pet = {},
    track = { "PLAYER_TARGET_CHANGED" },
}
local function Hears(feature)
    for _, event in ipairs(NEEDS[feature]) do
        if not S.registered[event] then return false, event end
    end
    return true
end

-- Whether the weave tile is wanted, and why (for /hc check): the setting, else what is learned.
local function WeaveWhy()
    local db = Db()
    if not db then return false, "noDb" end
    local v = db.hunterWeave
    if v == "on" then return true, "option:on" end
    if v == "off" then return false, "option:off" end
    if S.Has("striderKick") then return true, "auto:striderKick" end
    -- Expose Prey alone is the Survival Turret (wowsims sv.siml: one point, never in melee); the weave build has
    -- Lacerating Strikes beside it (sv_weave.siml), Lone Wolf both. Unread: as before.
    if S.Has("exposePrey") then
        if S.Talent("laceratingStrikes") == false then return false, "turret:noLaceratingStrikes" end
        return true, "auto:exposePrey"
    end
    return false, "noTalent:striderKick+exposePrey"
end
local function WeaveOn() return (WeaveWhy()) end
H.WeaveOn, H.WeaveWhy = WeaveOn, WeaveWhy

-- ---------------------------------------------------------------------------------------------
-- /hc check: a note on each change only (not every tick), and the driver's errors where the report shows them.
-- ---------------------------------------------------------------------------------------------
local said = {}
local function Say(key, value)
    if said[key] == value then return end
    said[key] = value
    S.Note(m, key .. "=" .. tostring(value))
end
H.said = said
local function Fail(err)
    if ns.NoteError then ns.NoteError("hunter", err) else S.lastError = "hunter: " .. tostring(err) end
end

-- ---------------------------------------------------------------------------------------------
-- The weave tile: the rhythm, the trips, the card.
-- ---------------------------------------------------------------------------------------------
local W = { gaps = {}, votes = {}, rank = {}, counts = { casts = 0, ranged = 0, melee = 0, rangePlain = 0, rangeOther = 0 },
    state = "SHOOT", pending = { at = nil, list = {} } }
H.W = W

-- Back to the base rhythm before a haste buff (or measured anew where none was); W.changedAt marks it, so a trip
-- across the change gives no numbers (CloseTrip).
function W.BackToBase(now, why)
    local base = W.base
    W.gaps, W.period = base and base.gaps or {}, base and base.period or nil
    W.base, W.fastAt, W.hasteEnd, W.hasteFirst, W.hasteUnsure, W.off = nil, nil, nil, nil, nil, {}
    W.changedAt = now
    S.Note(m, (base and "rhythm: back to the base, " or "rhythm: measured anew, ") .. why)
end

-- A faster rhythm is over at its known end (a cast Rapid Fire or Berserking) or HASTE_MAX after it began (an unseen
-- one): back to the base (while every shot is weaved no plain gap tells it).
function W.HasteOver(now)
    if not W.fastAt then return false end
    -- Two cast buffs at once (Rapid Fire and Berserking): the first to end leaves a rhythm not yet known; measured
    -- anew, the base kept, until the last one ends.
    if W.hasteEnd and W.hasteFirst and now >= W.hasteFirst and W.hasteFirst < W.hasteEnd then
        W.hasteFirst = nil
        W.gaps, W.period, W.off = {}, nil, {}
        W.changedAt = now
        S.Note(m, "rhythm: one haste buff over, measured anew")
        return false
    end
    local over = W.hasteEnd and now >= W.hasteEnd or (not W.hasteEnd and now - W.fastAt > C.HASTE_MAX)
    if not over then return false end
    W.BackToBase(now, "haste over")
    return true
end

function W.Period()
    local now = ns.Now()
    W.HasteOver(now)
    if #W.gaps < C.MEASURED then return nil end
    -- An unseen haste buff may be over from HASTE_MIN on: no seconds until it is known; Rapid Fire
    -- likewise between its 15 s and the set's 19 s.
    if W.fastAt and not W.hasteEnd and now - W.fastAt >= C.HASTE_MIN then return nil end
    if W.fastAt and W.hasteUnsure and now >= W.hasteUnsure then return nil end
    -- A gap off the rhythm since the last one on it: unsure, no seconds told.
    if W.off and #W.off > 0 then return nil end
    return W.period
end

-- A faster rhythm begins (a haste buff; length: its known time, nil where unseen): the rhythm before it is kept as
-- the base, to come back to.
function W.Faster(now, length)
    -- A young rhythm (less than a full window, the first shots of a session) is simply measured anew: no haste is
    -- assumed where no base stands.
    if not length and not W.fastAt and #W.gaps < C.GAPS then
        W.gaps, W.period, W.off = {}, nil, {}
        W.changedAt = now
        return
    end
    if not W.fastAt then
        local copy = {}
        for i, v in ipairs(W.gaps) do copy[i] = v end
        -- Only a rhythm measured from a full window is kept as the base; a young one (the first shots of a session,
        -- some of them while moving) is measured anew after the buff.
        if #copy >= C.GAPS then W.base = { gaps = copy, period = W.period } end
    end
    -- An unseen one seen again within its longest time keeps its clock (else a late plain shot restarts it).
    if length or not W.fastAt or now - W.fastAt > C.HASTE_MAX then W.fastAt = now end
    if length then
        local ends = now + length
        -- Two at once: the later end is the base's, the earlier one a change in between (HasteOver).
        if W.hasteEnd and W.hasteEnd > now then
            W.hasteFirst = math.min(W.hasteEnd, ends)
            W.hasteEnd = math.max(W.hasteEnd, ends)
        else
            W.hasteFirst, W.hasteEnd = nil, ends
        end
    end
    W.gaps, W.period, W.off = {}, nil, {}
    W.changedAt = now
end

-- A gap between two plain Auto Shots. Longer than the rhythm allows: kept apart, the rhythm unsure (no seconds)
-- until a gap on it comes. Gaps alone never make the rhythm slower: steady kiting looks the same as a slower bow.
-- A haste buff's faster rhythm ends HASTE_MAX after it began, back to the base before it (or
-- measured anew where none was); a new ranged weapon measures anew (m.OnCombat). Clearly shorter: a haste buff
-- began, measured anew.
do
    local function Near(gap, rhythm) return gap <= rhythm * C.GAP_UP and gap >= rhythm / C.GAP_TOL end

    -- The rhythm is the lower edge of the gaps kept: steps between two shots only ever make a gap longer, never shorter
    -- (a median moved up with every short delay while kiting). The edge is the second lowest, so that a
    -- single short gap (a lag pair) does not pull it down alone.
    local function Lowest(list)
        if #list < 2 then return list[1] end
        local copy = {}
        for i, v in ipairs(list) do copy[i] = v end
        table.sort(copy)
        -- The smallest gap another one agrees with (within 3 %): two alike are the rhythm, not a lag.
        for i = 1, #copy - 1 do
            if copy[i + 1] <= copy[i] * 1.03 then return copy[i + 1] end
        end
        return copy[2]
    end

    function W.Record(gap, now)
        local period = #W.gaps >= C.MEASURED and W.period or nil
        local confirmed = period ~= nil
        W.off = W.off or {}
        -- After a haste buff, a gap back at the base rhythm and off the fast one: the buff is over.
        -- Not before a cast buff's known end: a step can make a gap look like the base.
        local base = W.fastAt and not (W.hasteEnd and now < W.hasteEnd) and W.base
        if base and base.period and Near(gap, base.period) and not (period and Near(gap, period)) then
            W.BackToBase(now, "a gap at the base")
            return W.Record(gap, now)
        end
        if period and gap > period * C.GAP_UP then
            if W.HasteOver(now) then return W.Record(gap, now) end
            table.insert(W.off, gap)
            -- A young rhythm (some first shots fell short of a steady one): three alike longer gaps measure it anew. A
            -- rhythm from a full window never rises from gaps (steady kiting looks the same).
            local n = #W.off
            if not W.fastAt and #W.gaps < C.GAPS and n >= 3 then
                local a, b, c = W.off[n - 2], W.off[n - 1], W.off[n]
                local lo, hi = math.min(a, b, c), math.max(a, b, c)
                if hi <= lo * 1.03 then
                    W.gaps, W.off = { a, b, c }, {}
                    W.period = Lowest(W.gaps)
                    W.changedAt = now
                    S.Note(m, "rhythm: young, measured anew")
                    return
                end
            end
            S.Note(m, "gap: off the rhythm, unsure")
            return
        end
        W.off = {}
        if period and gap < period / C.GAP_TOL then
            W.Faster(now)
            S.Note(m, "rhythm: faster, measured anew")
        end
        table.insert(W.gaps, gap)
        W.fightGaps = (W.fightGaps or 0) + 1
        while #W.gaps > C.GAPS do table.remove(W.gaps, 1) end
        -- Never higher than it was: a window full of slightly delayed gaps does not lift it either; only
        -- the end of a haste buff (BackToBase) or another ranged weapon (m.OnCombat) lets it be slower.
        -- Until MEASURED gaps stand, the edge is taken from them alone (else a short first gap sticks).
        local low = Lowest(W.gaps)
        W.period = (confirmed and W.period) and math.min(W.period, low) or low
    end
end
H.Period = W.Period

-- Whether a melee blow resets the Auto Shot, as the last trips told; the logs' answer until one did.
local function ResetsBool()
    local yes, no = 0, 0
    for i = 1, #W.votes do
        if W.votes[i] then yes = yes + 1 else no = no + 1 end
    end
    return yes + no == 0 or yes >= no
end
function W.Resets()
    local yes, no = 0, 0
    for i = 1, #W.votes do
        if W.votes[i] then yes = yes + 1 else no = no + 1 end
    end
    if yes + no == 0 then return true, "logs" end
    return yes >= no, yes .. "/" .. (yes + no)
end
H.Resets = W.Resets

-- When the next Auto Shot is due by the rhythm, or nil.
function W.NextShot(now)
    local period = W.Period()
    if not (period and W.lastShot) then return nil end
    local trip = W.trip
    if trip then
        if ResetsBool() then return trip.last + period end
        return math.max(W.lastShot + period, now)
    end
    return W.lastShot + period
end
H.NextShot = W.NextShot

function W.TripDue(trip, period)
    if ResetsBool() then return trip.last + period end
    return trip.from + period
end

function W.CloseTrip(trip, now)
    local period = W.Period()
    if not period then
        S.Note(m, (W.off and #W.off > 0) and ("trip: rhythm unsure (off=" .. #W.off .. ")") or "trip: no rhythm yet")
        return
    end
    if now - trip.from > C.TRIP_MAX then S.Note(m, "trip: too long, no card"); return end
    if W.changedAt and trip.from < W.changedAt then S.Note(m, "trip: the rhythm changed during it"); return end
    local delay = now - (trip.from + period)
    local yes, no = 0, 0
    for _, v in ipairs(W.votes) do if v then yes = yes + 1 else no = no + 1 end end
    local sure = yes >= C.RESET_SURE and no == 0
    local early = delay < -C.EARLY or (sure and now - (trip.last + period) < -C.EARLY)
    if early then
        W.Faster(now)
        S.Note(m, "trip: shot early, rhythm stale, dropped")
        return
    end
    if delay < 0 then delay = 0 end
    if (trip.switched or trip.retargeted) and delay > C.TRIP_LOST then
        S.Note(m, "trip: target changed, the delay not the trip's")
        return
    end
    if now - W.TripDue(trip, period) > C.TRIP_PAUSE then S.Note(m, "trip: a pause, not the trip's"); return end
    local sinceBlow = now - trip.last
    if sinceBlow < period * C.NO_RESET then
        table.insert(W.votes, false)
        while #W.votes > C.VOTES do table.remove(W.votes, 1) end
    elseif sinceBlow >= period * C.RESET and now > trip.from + period + 0.3 then
        table.insert(W.votes, true)
        while #W.votes > C.VOTES do table.remove(W.votes, 1) end
    end
    W.last = { delay = delay, at = now, lines = #trip.lines }
    local db = Db()
    if not (db and db.hunterWeaveCard and WeaveOn()) then S.Note(m, "trip " .. Secs(delay, true) .. ": card off"); return end
    local warn = tonumber(db.hunterWeaveWarn) or 1.5
    local color = delay > warn and EMBER or GREEN
    local icon
    local id, get = S.Rank("raptorStrike"), C_Spell and C_Spell.GetSpellTexture
    if id and type(get) == "function" then
        local okI, tex = pcall(get, id)
        if okI and tex then icon = tex end
    end
    local payload = { title = "Weave", color = color, icon = icon, text = Secs(delay, true), anchor = trip.anchor }
    if trip.switched then S.Note(m, "trip: target changed, hits before it kept") end
    if #trip.lines > 0 then
        payload.sub = "AUTO " .. Secs(delay, true)
        payload.lines = trip.lines
    else
        payload.sub = "AUTO"
        payload.noLog = true
    end
    if S.Card(payload) then
        S.Note(m, "card " .. Secs(delay, true) .. " lines=" .. #trip.lines)
    else
        S.Note(m, "card held: cards off")
    end
end

-- A melee hit of the trip: an own swing, or an own melee spell (its rank by the line's spell, or a melee cast in
-- this very frame where the line names none). Anything else in the trip stays out.
function W.TakeLine(trip, entry)
    if #trip.lines >= C.LINES or trip.switched then return end
    if entry.event == "SWING_DAMAGE" then
        trip.lines[#trip.lines + 1] = entry.text
    elseif entry.event == "SPELL_DAMAGE" then
        local melee = entry.spellID and S.Which(entry.spellID, MELEE_KEYS)
        if melee or (entry.spellID == nil and W.meleeCastAt == entry.at) then trip.lines[#trip.lines + 1] = entry.text end
    end
end

function W.ShotStale(now)
    if not W.lastShot then return false end
    local period = W.Period() or C.TRIP_NO_RHYTHM
    return now > W.lastShot + period + C.TRIP_PAUSE
end

function W.ShotFresh(now)
    return W.lastShot ~= nil and W.pausedShot ~= W.lastShot and not W.ShotStale(now)
end

-- Volley (6 s channel, Forever PR #1419) pauses both melee swings and Auto Shot.
local function ReadVolleyEnd(now)
    local fn = _G.UnitChannelInfo
    if type(fn) == "function" then
        local ok, _, _, _, startMs, endMs = pcall(fn, "player")
        if ok and Num(startMs) and Num(endMs) then
            if endMs > startMs then
                local startSec, endSec = startMs / 1000, endMs / 1000
                if endSec > now and startSec <= now + 0.5 and (endSec - now) <= C.VOLLEY_MAX then
                    return endSec
                end
            end
        end
    end
    return now + C.VOLLEY_DUR
end

function W.VolleyActive(now)
    if not W.volleyUntil then return false end
    if now >= W.volleyUntil then
        W.volleyUntil, W.volleyGuid = nil, nil
        return false
    end
    return true
end
H.VolleyActive = W.VolleyActive

function W.OpenTrip(now)
    if not (W.lastShot and S.inCombat) then return end
    if W.pausedShot == W.lastShot then return end
    if W.ShotStale(now) then
        W.pausedShot = W.lastShot
        S.Note(m, "trip: none, the shot overdue (a pause)")
        return
    end
    local trip = { from = W.lastShot, at = now, last = now, swung = false, lines = {}, retargeted = W.switchedShot == W.lastShot,
        anchor = ns.CaptureMessageAnchor and ns.CaptureMessageAnchor() or nil }
    W.trip = trip
    if W.pending.at == now then
        local list = W.pending.list
        local n = W.pending.n or #list
        for i = 1, n do W.TakeLine(trip, list[i]) end
    end
end

function W.Melee(now)
    if W.trip then W.trip.last = now else W.OpenTrip(now) end
end

function W.AutoShot(now, source)
    if source == "swing" then
        W.counts.ranged = W.counts.ranged + 1
        if W.castSeen then return end
    else
        W.counts.casts = W.counts.casts + 1
        if not W.castSeen then
            W.castSeen = true
            if W.source == "swing" then
                W.lastShot, W.gaps, W.period, W.off, W.base, W.fastAt, W.hasteEnd, W.hasteFirst, W.hasteUnsure = nil, {}, nil, {}, nil, nil, nil, nil, nil
            end
        end
    end
    W.source = source
    local prev = W.lastShot
    W.lastShot = now
    W.meleeSpecials = 0
    W.autoMelee = false
    local volleyBreak = W.volleyBreak == true
    W.volleyBreak = false
    local trip = W.trip
    if trip then
        W.trip = nil
        W.CloseTrip(trip, now)
    elseif prev and not volleyBreak then
        local gap = now - prev
        if gap >= C.GAP_MIN and gap <= C.GAP_MAX then W.Record(gap, now) end
    elseif prev and volleyBreak then
        S.Note(m, "rhythm: volley gap skipped")
    end
    if W.VolleyActive(now) then
        W.pausedShot = W.lastShot
        W.volleyBreak = true
    end
end
H.AutoShot = W.AutoShot

-- Raptor Strike's range to the target: true, false or nil (not plain, no answer). Asked only at a living enemy;
-- each in-combat answer counted.
function W.InRange(preEnemy, hasPreEnemy)
    local enemy = hasPreEnemy and preEnemy or TargetEnemy()
    if enemy ~= true then return nil end
    local v = S.InRange("raptorStrike")
    if S.inCombat then
        W.fightRangeAsked = true
        if v == nil then W.counts.rangeOther = W.counts.rangeOther + 1 else W.counts.rangePlain = W.counts.rangePlain + 1 end
    end
    return v
end

-- Mongoose Bite's window: usable as two plain booleans say (Hammer.lua, Usability), else not open.
do
    local function UsableBy(arg)
        if arg == nil then return nil end
        local ok, usable, noPower = pcall(C_Spell.IsSpellUsable, arg)
        if ok and Plain(usable) and Plain(noPower) and type(usable) == "boolean" and type(noPower) == "boolean" then
            return usable
        end
    end
    function W.MongooseOpen()
        if not (C_Spell and C_Spell.IsSpellUsable) then return false end
        local usable = UsableBy(S.Rank("mongooseBite"))
        if usable == nil then usable = UsableBy(S.Name("mongooseBite")) end
        return usable == true
    end
end

-- What the build plays: the choice, or by itself from the talents, so that switching between two Survival builds needs
-- no hand. "max" (a weave after every Auto Shot) went in 1.4.5.
function W.BuildMode()
    local db = Db()
    local v = db and db.hunterWeaveMode
    if v == "melee" or v == "normal" then return v end
    -- With the tile switched off nobody asked for the melee rotation: opener and NO STING stay as for a shooter.
    if db and (db.hunterWeave == "off" or db.hunterWeave == false) then return "normal" end
    return S.Has("striderKick") == true and "melee" or "normal"
end
-- Two melee abilities with no Auto Shot: seen as melee until the next shot. Not against a fixed "normal".
function W.Mode()
    local db = Db()
    if W.autoMelee and not (db and db.hunterWeaveMode == "normal") then return "melee" end
    return W.BuildMode()
end
H.WeaveMode = W.Mode
-- A melee build told to stay in melee. The mode alone does not say it: it stays saved when the talents change.
function H.StaysInMelee()
    return W.Mode() == "melee" and (WeaveOn() or S.Has("striderKick") == true)
end

function W.TrapOn()
    local db = Db()
    if not db then return false end
    local v = db.hunterTrap
    -- Standalone TRAP belongs to warnings. Its field inside an enabled
    -- weave tile stays available even if standalone warnings are muted.
    if (v == "on" or v == true) and db.combatWarnings ~= false then return true end
    if v == "off" or v == false then return false end
    return ns.ClassDisplaysOn(db) and WeaveOn()
end
H.TrapOn = W.TrapOn

function W.TrapSpell()
    if S.Knows("immolationTrap") == true then return "immolationTrap" end
    if S.Knows("explosiveTrap") == true then return "explosiveTrap" end
    return nil
end

function W.TrapReady()
    if not W.TrapOn() then return false, nil end
    local key = W.TrapSpell()
    if not key then return false, nil end
    return S.Castable(key) == true, key
end
H.TrapReady = W.TrapReady

do
    local function ShotBlocks(key)
        if S.Knows(key) ~= true then return false end
        local ready = S.Ready(key)
        if ready == "cooling" then return false end
        if ready == "ready" and S.Usable(key) == false then return false end
        return true
    end

    local function MeleeSwingLeft(now)
        if not (W.meleeAt and W.meleeDur) then return 0 end
        return math.max(0, W.meleeAt + W.meleeDur - now)
    end

    local SOON_KEYS = { "striderKick", "raptorStrike", "mongooseBite" }
    local function MeleeSoon(now, useKick)
        local bestKey, bestLeft
        local swingLeft = MeleeSwingLeft(now)
        for _, key in ipairs(SOON_KEYS) do
            if (key ~= "striderKick" or useKick) and (key ~= "mongooseBite" or W.MongooseOpen()) then
                local left = S.CooldownLeft(key, now)
                if left then
                    local wait = key == "raptorStrike" and math.max(left, swingLeft) or left
                    if wait <= C.STAY_SOON and (not bestLeft or wait < bestLeft) then
                        bestKey, bestLeft = key, wait
                    end
                end
            end
        end
        return bestKey
    end

    function W.HasMeleeHawk()
        local tal = S.Talent("summonHawk")
        if tal == false then return false end
        if tal == true then return S.Knows("summonHawk") ~= false end
        return S.Knows("summonHawk") == true
    end

    function W.OOCPullWanted()
        local db = Db()
        if not (ns.ClassDisplaysOn(db) and W.BuildMode() == "melee" and WeaveOn()) then return false end
        return TargetEnemy() == true and AliveUnmounted()
    end

    function W.StingFresh(now)
        local tg = TargetGuid()
        if tg and W.stingByGuid then
            local at = W.stingByGuid[tg]
            if at and (now - at) < C.STING_DUR then return true end
            if W.stingGuid ~= nil then return false end
        end
        return W.stingAt ~= nil and (now - W.stingAt) < C.STING_DUR
    end

    function W.NoteSting(now)
        local tg = TargetGuid()
        W.stingAt, W.stingGuid = now, tg
        if tg then
            W.stingByGuid = W.stingByGuid or {}
            for g, at in pairs(W.stingByGuid) do
                if (now - at) >= C.STING_DUR then W.stingByGuid[g] = nil end
            end
            W.stingByGuid[tg] = now
        end
    end

    function W.SyncTargetSting(now)
        local tg = TargetGuid()
        local prevAt = tg and W.stingByGuid and W.stingByGuid[tg] or nil
        if prevAt and (now - prevAt) < C.STING_DUR then
            W.stingAt, W.stingGuid = prevAt, tg
        else
            W.stingAt, W.stingGuid = nil, nil
        end
    end

    function W.ClearSting()
        W.stingAt, W.stingGuid, W.stingByGuid = nil, nil, nil
        W.pullRangeS, W.pullRangeH = nil, nil
    end

    -- What the tile shows now: state, seconds to the next shot, which spell on the right, the two marks, and trap state.
    function W.Decide(now, preEnemy, hasPreEnemy)
        local db = Db()
        local mode = W.Mode()
        local useKick = mode == "melee" and S.Has("striderKick")
        local raptor = S.Castable("raptorStrike")
        local kick = useKick and S.Castable("striderKick")
        local open = W.MongooseOpen()
        local mongoose = open and S.Ready("mongooseBite") == "ready"
        local hasHawk = W.HasMeleeHawk()
        local hawk = hasHawk and S.Castable("summonHawk") == true
        local meleeCore = raptor or kick
        local instant = kick or mongoose
        local anyMelee = raptor or instant
        local meleeLeft = MeleeSwingLeft(now)
        local swingReady = meleeLeft <= 0
        local trapReady, trapKey = W.TrapReady()
        local right
        if mongoose then right = "mongooseBite"
        elseif kick then right = "striderKick"
        elseif raptor then right = "raptorStrike"
        else right = open and "mongooseBite" or (useKick and "striderKick" or "raptorStrike") end
        local nextAt = W.NextShot(now)
        local seconds = nextAt and math.max(0, nextAt - now) or nil
        local enemy = hasPreEnemy and preEnemy or TargetEnemy()
        local range
        if S.inCombat or W.OOCPullWanted() then range = W.InRange(enemy, true) end
        W.range = range
        local window = tonumber(db and db.hunterWeaveWindow) or 0.6
        local dueAt = nextAt
        local period = W.Period()
        if W.trip and not ResetsBool() and W.lastShot and period then dueAt = W.lastShot + period end
        if W.trip and enemy ~= true and not dueAt and now - W.trip.last > C.TRIP_NO_RHYTHM then
            W.trip, W.pausedShot = nil, W.lastShot
            S.Note(m, "trip: ended without a shot, no rhythm")
        end
        if W.trip and period and now - W.TripDue(W.trip, period) > C.TRIP_PAUSE then
            W.trip, W.pausedShot = nil, W.lastShot
            S.Note(m, "trip: a pause, ended")
        end
        if W.trip and ((enemy ~= true and dueAt and now > dueAt + C.TRIP_LOST)
            or now - W.trip.from > C.TRIP_MAX) then
            W.trip, W.pausedShot = nil, W.lastShot
            S.Note(m, "trip: ended without a shot")
        end
        local trapInMelee = range == true and trapReady == true
        local d = W.dec
        if not d then d = {}; W.dec = d end
        d.left, d.leftLit = "autoShot", true
        d.right, d.seconds, d.dot1, d.dot2, d.glow = right, seconds, swingReady, anyMelee, nil
        d.trap, d.trapKey, d.period, d.state, d.why = trapInMelee, trapKey or "immolationTrap", period, nil, nil
        if W.VolleyActive(now) then
            if mode == "melee" and hasHawk then d.left, d.leftLit = "summonHawk", hawk end
            d.state, d.why = "SHOOT", "volley"
            d.seconds, d.trap, d.glow = nil, false, nil
        elseif mode == "melee" then
            local leftKey = hasHawk and "summonHawk" or "autoShot"
            d.left = leftKey
            d.leftLit = leftKey == "autoShot" or hawk
            if leftKey ~= "autoShot" then d.seconds = nil end
            if range == true then
                if mongoose or kick then
                    d.state, d.glow = "HIT", "right"
                    d.why = "melee:ready"
                elseif hawk then
                    d.state, d.glow = "HAWK", "left"
                    d.why = "melee:hawk"
                elseif raptor then
                    d.state, d.glow, d.right = "HIT", "right", "raptorStrike"
                    d.why = "melee:ready"
                elseif trapInMelee then
                    d.state, d.glow = "HIT", nil
                    d.why = "melee:trap"
                else
                    d.state = "STAY"
                    local soon = MeleeSoon(now, useKick)
                    d.right = soon or d.right
                    d.why = soon and ("melee:soon " .. soon) or "melee:cd"
                end
            else
                local stingFresh = W.StingFresh(now)
                local pullSting = false
                if range == false and enemy == true and S.Knows("serpentSting") == true
                    and not stingFresh and S.Usable("serpentSting") == true then
                    local sr = S.InRange("serpentSting")
                    W.pullRangeS = sr
                    pullSting = sr == true
                end
                local pullHawk = false
                if not pullSting and range == false and enemy == true and hawk then
                    local hr = S.InRange("summonHawk")
                    W.pullRangeH = hr
                    pullHawk = hr == true
                end
                if pullSting then
                    d.state, d.left, d.leftLit, d.glow, d.seconds = "STING", "serpentSting", true, "left", nil
                    d.why = "melee:pullSting"
                elseif pullHawk then
                    d.state, d.left, d.leftLit, d.glow, d.seconds = "HAWK", "summonHawk", true, "left", nil
                    d.why = "melee:pullHawk"
                else
                    d.state = "SHOOT"
                    d.why = range == false and "melee:range=F" or "melee:range=?"
                end
            end
        elseif W.trip then
            if range == true and (instant or trapInMelee) then
                d.state, d.glow = "HIT", instant and "right" or nil
                d.why = instant and "trip:instant" or "trip:trap"
            elseif range == true and not W.trip.swung and raptor and meleeLeft <= C.STAY_SOON then
                d.state = "HIT"
                d.right, d.glow = "raptorStrike", "right"
                d.why = "trip:swing due"
            elseif range == true and raptor and meleeLeft <= C.STAY_SOON then
                d.state, d.glow, d.right = "HIT", "right", "raptorStrike"
                d.why = "trip:raptor+swing"
            elseif range == true then
                local soon = MeleeSoon(now, useKick)
                if soon then
                    d.state, d.right = "STAY", soon
                    d.why = "trip:soon " .. soon
                else
                    d.state = "BACK"
                    d.why = "trip:melee done"
                end
            else
                d.state = "BACK"
                d.why = range == false and "trip:range=F" or "trip:range=?"
            end
        elseif range == true and W.ShotFresh(now) and (anyMelee or trapInMelee) then
            d.state, d.glow = "HIT", (instant or raptor) and "right" or nil
            if not instant and raptor then d.right = "raptorStrike" end
            d.why = anyMelee and "inRange+melee" or "inRange+trap"
        elseif W.lastShot and W.ShotFresh(now) and range ~= nil and enemy == true then
            if now - W.lastShot > window then d.why = "window over"
            elseif not meleeCore then d.why = "melee:cd"
            elseif ShotBlocks("aimedShot") then d.why = "shot:aimed"
            elseif ShotBlocks("arcaneShot") then d.why = "shot:arcane"
            else d.why = "window" end
            if d.why == "window" then d.state, d.glow = "WEAVE", "left" else d.state = "SHOOT" end
        else
            d.state = "SHOOT"
            d.why = not W.lastShot and "noShot" or (not W.ShotFresh(now) and "shot:stale") or (range == nil and "range?")
                or (enemy ~= true and "noEnemy") or "range=F"
        end
        local r = d.right
        d.lit = (r == "raptorStrike" and raptor or r == "striderKick" and kick or r == "mongooseBite" and mongoose) == true
        return d
    end
end
H.Decide = W.Decide

-- ---------------------------------------------------------------------------------------------
-- The tile: the twist tile's row look. Left Auto Shot with the time to the next shot in its middle and the rhythm as
-- its foot line, in the middle the plaque, at the right Raptor Strike (Strider Kick in Melee mode)
-- or, while its window is open, Mongoose Bite; the fire trap beside it on one band with the tile.
-- ---------------------------------------------------------------------------------------------
local PLAQUE = { SHOOT = "wait", WEAVE = "twist", HIT = "twist", HAWK = "twist", STING = "twist", STAY = "wait", BACK = "swing" }

local function Field(parent, point, x)
    local K = S.Kit()
    local f = S.Field(parent, C.H)
    f:SetSize(C.ICON, C.H)
    f:SetPoint(point, parent, point, x, 0)
    K.Crop(f.icon, C.ICON - 2, C.H - 2)
    local top, pick = K.Glow(f, nil, C.ICON, C.H)
    f.glowTop, f.glow = top, pick
    pick("none")
    return f
end

local function BuildTile(parent)
    local K = S.Kit()
    if not K then return nil end
    local t = { parent = parent }
    K.Solid(parent, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
    local middle = K.Solid(parent, "BORDER", INK)
    middle:SetPoint("TOPLEFT", C.ICON + 1, -1)
    middle:SetPoint("BOTTOMRIGHT", -(C.ICON + 1), 1)
    t.left = Field(parent, "TOPLEFT", 0)
    t.leftKey = "autoShot"
    t.right = Field(parent, "TOPRIGHT", 0)
    t.rightKey = (W.Mode() == "melee" and S.Has("striderKick")) and "striderKick" or "raptorStrike"
    -- The seconds to the next shot in the left field's middle, the rhythm (how far to the next shot) as its foot line.
    t.seconds = S.FieldTime(t.left)
    t.run = S.FieldRun(t.left, "wait")
    S.SetTime(t.left, nil)
    -- One plaque per colour, one shown at a time.
    t.plates = {}
    for _, kind in ipairs({ "wait", "twist", "swing" }) do
        local plate, text = K.Plate(parent, K.PLAQUES[kind], "SHOOT", C.PLATE_W, K.BADGE_H, K.BADGE_SIZE)
        S.PlacePlaque(plate, parent)
        plate:SetFrameLevel(parent:GetFrameLevel() + 6)
        plate:Hide()
        t.plates[kind] = { plate = plate, text = text }
    end
    -- No marks under the plaque (the melee swing's and ability's "ready" marks only doubled
    -- the right field and the plaque).
    -- Fire trap reminder beside the weave tile (shown in melee while Immolation or Explosive
    -- Trap is off cooldown; spaced by both fields' S.GlowRoom so highlights never touch). No TRAP label over it
    -- (a static name); it lights when it is to be dropped.
    local trap = S.Field(parent, C.H)
    local tTop, tPick = K.Glow(trap, nil, C.H, C.H)
    trap.glowTop, trap.glow = tTop, tPick
    tPick("none")
    trap.label = false   -- no label; the options' stage asks for one
    trap:Hide()
    t.trap = trap
    t.trapKey = "immolationTrap"
    -- The band under the tile and the docked trap: it fills the glow room between them while the trap shows.
    t.band = ns.UI and ns.UI.Band and ns.UI.Band(parent) or nil
    -- As wide as the chosen highlight on either icon leaves the plaque its room (S.GlowRoom:
    -- a highlight never lies on another part), 176 at the least.
    function t.Lay()
        local side = S.GlowRoom(C.ICON, C.H)
        local w = math.max(C.W, 2 * C.ICON + C.PLATE_W + 2 * side)
        parent:SetSize(w, C.H)
        t.width = w
        t.layKind = S.GlowKind()
        local trapSide = S.GlowRoom(C.H, C.H)
        t.trapGap = side + trapSide
        t.dockMode = S.AttachSide(t.trap, parent, t.trapGap, t.trapAnchor)
        if t.band then
            if t.dockMode == "free" then
                t.band:Hide()
                t.bandOn = false
            elseif t.dockMode == "left" then
                t.band:Span(t.trap, t.right)
                local bandOn = t.trap:IsShown() == true
                t.band.key:SetShown(bandOn); t.band.ink:SetShown(bandOn)
                t.bandOn = bandOn
            else
                t.band:Span(t.left, t.trap)
                local bandOn = t.trap:IsShown() == true
                t.band.key:SetShown(bandOn); t.band.ink:SetShown(bandOn)
                t.bandOn = bandOn
            end
        end
        return w
    end
    t.Lay()
    return t
end
H.BuildTile = BuildTile

-- Shows a decision on a tile; only what changed is touched.
local function Paint(t, d, now)
    local K = S.Kit()
    local kind = PLAQUE[d.state] or "wait"
    -- One figure, one place: BACK's time stands in the Auto Shot field, not in the word as well.
    local word = d.state
    if t.kind ~= kind then
        for k, p in pairs(t.plates) do p.plate:SetShown(k == kind) end
        t.kind = kind
        t.word = nil
    end
    if t.word ~= word then
        local p = t.plates[kind]
        p.text.hpFull = nil
        p.text:SetText(word)
        if K and K.FitPlaque then K.FitPlaque(p.text) end
        t.word = word
    end
    local leftKey = d.left or "autoShot"
    if t.leftKey ~= leftKey then
        S.SetIcon(t.left, leftKey)
        t.leftKey = leftKey
        if t.left.cooldown then
            if leftKey == "summonHawk" then
                t.sweepL = S.Sweep(t.left.cooldown, leftKey)
            else
                if t.left.cooldown.Clear then pcall(t.left.cooldown.Clear, t.left.cooldown) end
                t.sweepL = nil
            end
        end
    end
    local leftLit = d.leftLit
    if leftLit == nil then leftLit = true end
    S.Lit(t.left, leftLit)
    if t.rightKey ~= d.right then
        S.SetIcon(t.right, d.right)
        t.rightKey = d.right
        if t.right.cooldown then S.Sweep(t.right.cooldown, d.right) end
    end
    local lit = d.lit
    if lit == nil then lit = d.dot2 == true end
    S.Lit(t.right, lit)
    local trapOn = d.trap == true
    local trapKey = d.trapKey or "immolationTrap"
    if t.trap then
        if t.trapKey ~= trapKey then
            S.SetIcon(t.trap, trapKey)
            t.trapKey = trapKey
            if t.trap.cooldown then S.Sweep(t.trap.cooldown, trapKey) end
        end
        if t.trapShown ~= trapOn then
            t.trap:SetShown(trapOn)
            t.trapShown = trapOn
        end
        S.Lit(t.trap, trapOn)
        -- The band shows with the docked trap only (its gap); alone the tile is its own band. Shown or hidden only.
        local bandOn = trapOn and t.dockMode ~= "free"
        if t.band and t.band.first and t.bandOn ~= bandOn then
            t.band.key:SetShown(bandOn); t.band.ink:SetShown(bandOn)
            t.bandOn = bandOn
        end
    end
    -- Laid anew only when the highlight style changed, out of combat (Mark.window anchors here; same rule as Arms.lua).
    local glowKind, glowColor = S.GlowKind(), S.GlowColor()
    if t.Lay and (t.layKind ~= glowKind or (t.trap and t.dockMode ~= S.SideDockMode(t.trapAnchor))) and not S.Locked() then
        local w = t.Lay()
        if t.anchor then t.anchor.w = w end
    end
    if t.glowPrevD ~= d.glow or t.glowPrevT ~= trapOn or t.glowPrevK ~= glowKind or t.glowPrevC ~= glowColor then
        t.glowL = d.glow == "left" and glowKind or "none"
        t.glowR = d.glow == "right" and glowKind or "none"
        t.glowT = trapOn and glowKind or "none"
        t.left.glow(t.glowL, glowColor)
        t.right.glow(t.glowR, glowColor)
        if t.trap then t.trap.glow(t.glowT, glowColor) end
        t.glowPrevD, t.glowPrevT, t.glowPrevK, t.glowPrevC = d.glow, trapOn, glowKind, glowColor
    end
    if d.seconds then
        S.SetTime(t.left, d.seconds)
        local period = d.period or W.Period()
        local share = period and period > 0 and math.min(1, math.max(0, 1 - d.seconds / period)) or 0
        -- The rhythm as the foot line: gold while to weave now, "run" on the way back, slate otherwise.
        local tone = d.state == "WEAVE" and "now" or (d.state == "BACK" and "run" or "wait")
        S.SetRun(t.left, share, tone)
        t.runTone = tone
    else
        S.SetTime(t.left, nil)
        S.SetRun(t.left, nil)
        t.runTone = nil
    end
    t.painted = now
end
H.Paint = Paint

local anchor = S.Anchor("hunterWeave", L.HUNTER_TILE, 0, -190, C.W, C.H)
anchor.module = m
anchor.enabled = WeaveOn
local trapAnchor = S.SideAnchor("hunterTrapDock", L.ANCHOR_SIDE_TRAP or "Melee Trap", 120, -190, C.H, C.H, m, WeaveOn)
H.trapAnchor = trapAnchor
local tile, unlocked

local function Tile()
    if tile then return tile end
    local f = S.AnchorFrame(anchor)
    tile = BuildTile(f)
    if tile then
        tile.frame = f
        tile.anchor = anchor
        tile.trapAnchor = trapAnchor
        tile.Lay()
        anchor.w = tile.width
        tile.leftKey = (W.Mode() == "melee" and W.HasMeleeHawk()) and "summonHawk" or "autoShot"
        S.SetIcon(tile.left, tile.leftKey)
        S.SetIcon(tile.right, tile.rightKey)
        if tile.trap then S.SetIcon(tile.trap, tile.trapKey) end
        f:Hide()
    end
    return tile
end
H.Tile = Tile

-- The cooldown sweep of the left (when Summon Hawk), right and trap fields: after a cast, a cooldown event, and as the field's spell changes.
function W.Sweep()
    if not tile or not ns.ClassDisplaysEnabled() then return end
    if tile.left and tile.left.cooldown and tile.leftKey == "summonHawk" then
        tile.sweepL = S.Sweep(tile.left.cooldown, "summonHawk")
    end
    if tile.right.cooldown then tile.sweepR = S.Sweep(tile.right.cooldown, tile.rightKey) end
    if tile.trap and tile.trap.cooldown then tile.sweepT = S.Sweep(tile.trap.cooldown, tile.trapKey) end
end

local SAMPLE = { state = "WEAVE", seconds = 2.5, dot1 = true, dot2 = true, glow = "left", right = "raptorStrike", period = 2.6,
    trap = true, trapKey = "immolationTrap" }

function W.UpdateTrapHint(show)
    if show then
        if not S.Hinting("hunterTrap") then
            S.Hint("hunterTrap", "TRAP", nil, true, nil, nil, S.Rank("immolationTrap") or S.Rank("explosiveTrap") or 13795)
            S.Note(m, "TRAP hint shown")
        end
    elseif S.Hinting("hunterTrap") then
        S.Unhint("hunterTrap")
    end
end

local unlockSample = {}
function W.UpdateTile(now, preEnemy, hasPreEnemy)
    local on = ns.ClassDisplaysOn() and WeaveOn()
    local t = (on or tile) and Tile() or nil
    local heard, missing = Hears("weave")
    local show = on and S.inCombat and heard
    W.shown = show and true or false
    W.hideWhy = not on and "off" or (not S.inCombat and "ooc") or (not heard and ("noEvent:" .. tostring(missing))) or nil
    if show and t then
        W.UpdateTrapHint(false)
        local d = W.Decide(now, preEnemy, hasPreEnemy)
        if d.state ~= W.state or d.why ~= W.why then
            W.state, W.why = d.state, d.why
            Say("tile", d.state .. " " .. tostring(d.why))
        end
        Paint(t, d, now)
        if not t.frame:IsShown() then t.frame:Show() end
        return
    end
    -- Out-of-combat pull approach for explicit full-melee Survival: show STING / HAWK while running in toward a living enemy.
    if not S.inCombat and not unlocked and on and heard and t and W.OOCPullWanted() then
        local d = W.Decide(now, preEnemy, hasPreEnemy)
        if d.state == "STING" or d.state == "HAWK" then
            W.shown, W.hideWhy = true, nil
            W.UpdateTrapHint(false)
            if d.state ~= W.state or d.why ~= W.why then
                W.state, W.why = d.state, d.why
                Say("tile", d.state .. " " .. tostring(d.why))
            end
            Paint(t, d, now)
            if not t.frame:IsShown() then t.frame:Show() end
            return
        end
    end
    -- When the weave tile is off and hunterTrap is explicitly On, show a standalone gold TRAP hint in melee.
    if S.inCombat and not show and W.TrapOn() then
        local volley = W.VolleyActive(now)
        local ready = (not volley) and W.TrapReady()
        local range = ready and W.InRange(preEnemy, hasPreEnemy) or nil
        W.range = range
        local trapWhy = volley and "volley" or (not W.TrapSpell() and "noSpell") or (not ready and "cd")
            or (range ~= true and ("range=" .. TF(range))) or "shown"
        if trapWhy ~= W.trapWhy then
            W.trapWhy = trapWhy
            Say("trapHint", trapWhy)
        end
        W.UpdateTrapHint(ready and range == true)
    else
        W.UpdateTrapHint(false)
    end
    if not t then return end
    if unlocked and on then
        local meleeMode = W.Mode() == "melee"
        local meleeHawk = meleeMode and W.HasMeleeHawk()
        unlockSample.state = meleeHawk and "HAWK" or SAMPLE.state
        unlockSample.left = meleeHawk and "summonHawk" or "autoShot"
        unlockSample.leftLit = true
        unlockSample.seconds = (not meleeHawk) and SAMPLE.seconds or nil
        unlockSample.dot1, unlockSample.dot2, unlockSample.glow = SAMPLE.dot1, SAMPLE.dot2, SAMPLE.glow
        unlockSample.right = (meleeMode and S.Has("striderKick")) and "striderKick" or "raptorStrike"
        unlockSample.period = SAMPLE.period
        unlockSample.trap = W.TrapOn()
        unlockSample.trapKey = W.TrapSpell() or SAMPLE.trapKey
        Paint(t, unlockSample, now)
        if not t.frame:IsShown() then t.frame:Show() end
    else
        if t.frame:IsShown() then t.frame:Hide() end
    end
end

anchor.OnUnlock = function(on)
    unlocked = on == true
    if S.inCombat then return end
    W.UpdateTile(ns.Now())
end

-- ---------------------------------------------------------------------------------------------
-- Beast Mastery (Summon Hawk shared 6 s CD with Arcane Shot) & Marksmanship (Sniper Shot).
-- ---------------------------------------------------------------------------------------------
local BM = { hawks = {}, state = "WAIT", shown = false }
local MM = { untilAt = nil, charges = 0, lastAutoAt = nil, state = "COOL", shown = false }
H.BM, H.MM = BM, MM

do
    local function SpecWhy(v, key)
        if v == "on" then return true, "option:on" end
        if v == "off" then return false, "option:off" end
        if S.Has(key) then return true, "auto:" .. key end
        return false, "noTalent:" .. key
    end
    function BM.Why()
        local db = Db()
        if not db then return false, "noDb" end
        local v = db.hunterHawk
        if v == "on" then return true, "option:on" end
        if v == "off" then return false, "option:off" end
        if S.Has("summonHawk") then
            if W.Mode() == "melee" and WeaveOn() then return false, "svMelee" end
            return true, "auto:summonHawk"
        end
        return false, "noTalent:summonHawk"
    end
    function MM.Why()
        local db = Db()
        if not db then return false, "noDb" end
        return SpecWhy(db.hunterSniper, "sniperShot")
    end
    function BM.On() return (BM.Why()) end
    function MM.On() return (MM.Why()) end
    H.HawkOn, H.SniperOn = BM.On, MM.On

    -- In place: it runs ten times a second in a fight.
    function BM.Prune(now)
        local keep = BM.hawks
        for i = #keep, 1, -1 do
            if keep[i] <= now then table.remove(keep, i) end
        end
        return keep
    end

    -- The shared cast event still tells us exactly when these windows end.
    -- Keep only their short-lived data to resume without inventing a cast
    -- or spending a second charge. No tile or extra polling is needed.
    function BM.Add(now)
        local keep = BM.Prune(now)
        while #keep >= C.HAWK_MAX do table.remove(keep, 1) end
        keep[#keep + 1] = now + C.HAWK_FLIGHT + C.HAWK_DUR
        BM.hawks = keep
        if ns.ClassDisplaysEnabled() then S.Note(m, "hawk summoned (" .. #keep .. "/2)") end
    end

    function BM.Decide(now)
        local keep = BM.Prune(now)
        local count = #keep
        local oldestLeft = count > 0 and math.max(0, keep[1] - now) or nil
        local db = Db()
        local refresh = tonumber(db and db.hunterHawkRefresh) or 6.0
        local hawkReady = S.Knows("summonHawk") == true and S.Castable("summonHawk")
        local arcaneReady = S.Knows("arcaneShot") == true and S.Castable("arcaneShot")
        local needHawk = count < C.HAWK_MAX or (oldestLeft ~= nil and oldestLeft <= refresh)
        local d = BM.dec
        if not d then d = {}; BM.dec = d end
        d.count, d.left, d.state, d.palette, d.glow = count, oldestLeft, "WAIT", "wait", nil
        d.leftLit, d.rightLit = hawkReady, arcaneReady
        if needHawk then
            if hawkReady then d.state, d.palette, d.glow = "HAWK", "twist", "left" end
            if count < C.HAWK_MAX then
                d.why = hawkReady and ("hawks=" .. count) or ("hawks=" .. count .. " hawk:cd")
            else
                d.why = hawkReady and "refresh" or "refresh hawk:cd"
            end
        elseif arcaneReady then
            d.state, d.palette, d.glow = "ARCANE", "swing", "right"
            d.why = "hawks up"
        else
            d.why = S.Knows("arcaneShot") ~= true and "arcane:noSpell" or "arcane:cd"
        end
        return d
    end
    H.DecideHawk = BM.Decide

    function MM.Open(now)
        MM.untilAt = now + C.SNIPER_DUR
        MM.charges = C.SNIPER_CHARGES
        if ns.ClassDisplaysEnabled() then S.Note(m, "sniper window 3/3") end
    end

    function MM.Spend(now, isAuto)
        if not (MM.untilAt and MM.charges > 0) then return end
        if now >= MM.untilAt then MM.untilAt, MM.charges = nil, 0; return end
        if isAuto then
            if MM.lastAutoAt and (now - MM.lastAutoAt) < C.AUTO_DEBOUNCE then return end
            MM.lastAutoAt = now
        end
        MM.charges = MM.charges - 1
        if MM.charges <= 0 then MM.untilAt, MM.charges = nil, 0 end
    end

    function MM.Decide(now)
        local charges = 0
        local left = nil
        if MM.untilAt and MM.charges > 0 then
            local rem = MM.untilAt - now
            if rem > 0 then
                charges, left = MM.charges, rem
            else
                MM.untilAt, MM.charges = nil, 0
            end
        end
        local sniperReady = S.Knows("sniperShot") == true and S.Castable("sniperShot")
        local aimedReady = S.Knows("aimedShot") == true and S.Castable("aimedShot")
        -- Out of its own range (closer than 8 yd, or too far) no shot is advised; an unread range counts as in range.
        local sniperNear = sniperReady and S.InRange("sniperShot") ~= false
        local aimedNear = aimedReady and S.InRange("aimedShot") ~= false
        -- Sniper Shot is the least damage per second of casting: only once neither of these is ready, the instant
        -- Arcane Shot before Aimed Shot (turret.apl.siml). A target too far for them leaves Sniper Shot, whose range
        -- is longer.
        local arcaneFirst = (sniperReady or charges > 0) and S.Knows("arcaneShot") == true and S.Castable("arcaneShot")
            and S.InRange("arcaneShot") ~= false
        local d = MM.dec
        if not d then d = {}; MM.dec = d end
        d.charges, d.left, d.state, d.palette, d.glow, d.word = charges, left, "COOL", "wait", nil, nil
        d.leftLit, d.rightLit = sniperNear or charges > 0, aimedNear
        if charges > 0 then
            -- The window's shots in the same order: no highlight on Aimed Shot while Arcane Shot goes before it.
            d.state, d.palette, d.glow = "SNIPER", "swing", (aimedNear and not arcaneFirst) and "right" or nil
            d.why = arcaneFirst and "window+arcane" or (aimedNear and "window+aimed" or "window")
        elseif arcaneFirst then
            d.state, d.palette = "ARCANE", "swing"
            d.why = "arcane first"
        elseif sniperReady and aimedNear then
            d.state, d.palette, d.glow = "AIMED", "swing", "right"
            d.why = "aimed first"
        elseif sniperReady and not sniperNear then
            d.why = "sniper:range=F"
        elseif sniperReady then
            -- The press and the window running after it say the same word, gold and green: a state each.
            d.state, d.word, d.palette, d.glow = "SNIPER READY", "SNIPER", "twist", "left"
            d.why = "sniper:ready"
        else
            d.why = S.Knows("sniperShot") ~= true and "sniper:noSpell" or "sniper:cd"
        end
        return d
    end
    H.DecideSniper = MM.Decide

    function BM.BuildSpecTile(parent, pipCount)
        local K = S.Kit()
        if not K then return nil end
        local t = { parent = parent }
        K.Solid(parent, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
        local middle = K.Solid(parent, "BORDER", INK)
        middle:SetPoint("TOPLEFT", C.ICON + 1, -1)
        middle:SetPoint("BOTTOMRIGHT", -(C.ICON + 1), 1)
        t.left = Field(parent, "TOPLEFT", 0)
        t.right = Field(parent, "TOPRIGHT", 0)
        t.seconds = S.FieldTime(t.left)
        t.run = S.FieldRun(t.left, "run")
        S.SetTime(t.left, nil)
        t.plates = {}
        for _, kind in ipairs({ "wait", "twist", "swing" }) do
            local plate, text = K.Plate(parent, K.PLAQUES[kind], "", C.PLATE_W, K.BADGE_H, K.BADGE_SIZE)
            S.PlacePlaque(plate, parent, true)
            plate:SetFrameLevel(parent:GetFrameLevel() + 6)
            plate:Hide()
            t.plates[kind] = { plate = plate, text = text }
        end
        t.marks = S.MarksUnder(t.plates.wait.plate, pipCount)
        function t.Lay()
            local side = S.GlowRoom(C.ICON, C.H)
            local w = math.max(C.W, 2 * C.ICON + C.PLATE_W + 2 * side)
            parent:SetSize(w, C.H)
            t.width = w
            t.layKind = S.GlowKind()
            return w
        end
        t.Lay()
        return t
    end

    function BM.PaintSpecTile(t, word, palette, glow, leftLit, rightLit, pipsOn, pipTone, leftSec, maxSec)
        local K = S.Kit()
        local kind = palette or "wait"
        if t.kind ~= kind then
            for k, p in pairs(t.plates) do p.plate:SetShown(k == kind) end
            t.kind = kind
            t.word = nil
        end
        if t.word ~= word then
            local p = t.plates[kind]
            p.text.hpFull = nil
            p.text:SetText(word)
            if K and K.FitPlaque then K.FitPlaque(p.text) end
            t.word = word
        end
        if t.marks then t.marks:FillMarks(pipsOn or 0, pipTone or "run") end
        t.marksOn = pipsOn or 0
        S.Lit(t.left, leftLit == true)
        S.Lit(t.right, rightLit == true)
        local glowKind, glowColor = S.GlowKind(), S.GlowColor()
        if t.Lay and t.layKind ~= glowKind and not S.Locked() then
            local w = t.Lay()
            if t.anchor then t.anchor.w = w end
        end
        if t.glowPrevD ~= glow or t.glowPrevK ~= glowKind or t.glowPrevC ~= glowColor then
            t.glowL = glow == "left" and glowKind or "none"
            t.glowR = glow == "right" and glowKind or "none"
            t.left.glow(t.glowL, glowColor)
            t.right.glow(t.glowR, glowColor)
            t.glowPrevD, t.glowPrevK, t.glowPrevC = glow, glowKind, glowColor
        end
        if leftSec and leftSec > 0 and maxSec and maxSec > 0 then
            S.SetTime(t.left, leftSec)
            S.SetRun(t.left, leftSec / maxSec, "run")
        else
            S.SetTime(t.left, nil)
            S.SetRun(t.left, nil)
        end
    end

    anchor.bottomExtra = function() return S.ChipBottomExtra(anchor, "HUNTER") end
    BM.anchor = S.Anchor("hunterHawk", L.HUNTER_HAWK_TILE, 0, -238, C.W, C.H)
    BM.anchor.module, BM.anchor.enabled = m, BM.On
    BM.anchor.bottomExtra = function() return S.ChipBottomExtra(BM.anchor, "HUNTER") end
    MM.anchor = S.Anchor("hunterSniper", L.HUNTER_SNIPER_TILE, 0, -286, C.W, C.H)
    MM.anchor.module, MM.anchor.enabled = m, MM.On
    MM.anchor.bottomExtra = function() return S.ChipBottomExtra(MM.anchor, "HUNTER") end
    H.hawkAnchor, H.sniperAnchor = BM.anchor, MM.anchor

    function BM.Tile()
        if BM.tile then return BM.tile end
        local f = S.AnchorFrame(BM.anchor)
        BM.tile = BM.BuildSpecTile(f, C.HAWK_MAX)
        if BM.tile then
            BM.tile.frame, BM.tile.anchor = f, BM.anchor
            BM.anchor.w = BM.tile.width
            S.SetIcon(BM.tile.left, "summonHawk")
            S.SetIcon(BM.tile.right, "arcaneShot")
            f:Hide()
        end
        return BM.tile
    end

    function MM.Tile()
        if MM.tile then return MM.tile end
        local f = S.AnchorFrame(MM.anchor)
        MM.tile = BM.BuildSpecTile(f, C.SNIPER_CHARGES)
        if MM.tile then
            MM.tile.frame, MM.tile.anchor = f, MM.anchor
            MM.anchor.w = MM.tile.width
            S.SetIcon(MM.tile.left, "sniperShot")
            S.SetIcon(MM.tile.right, "aimedShot")
            f:Hide()
        end
        return MM.tile
    end
    H.HawkTile, H.SniperTile = BM.Tile, MM.Tile

    function BM.SweepSpec()
        if not ns.ClassDisplaysEnabled() then return end
        if BM.tile then
            if BM.tile.left.cooldown then S.Sweep(BM.tile.left.cooldown, "summonHawk") end
            if BM.tile.right.cooldown then S.Sweep(BM.tile.right.cooldown, "arcaneShot") end
        end
        if MM.tile then
            if MM.tile.left.cooldown then S.Sweep(MM.tile.left.cooldown, "sniperShot") end
            if MM.tile.right.cooldown then S.Sweep(MM.tile.right.cooldown, "aimedShot") end
        end
    end

    function BM.Update(now)
        local on = ns.ClassDisplaysEnabled() and BM.On()
        local t = (on or BM.tile) and BM.Tile() or nil
        local show = on and S.inCombat
        BM.shown = show
        if show and t then
            local d = BM.Decide(now)
            if d.state ~= BM.state or d.why ~= BM.why then
                BM.state, BM.why = d.state, d.why
                Say("hawk", d.state .. " " .. d.why)
            end
            BM.PaintSpecTile(t, d.state, d.palette, d.glow, d.leftLit, d.rightLit, d.count, "run", d.left, C.HAWK_DUR)
            if not t.frame:IsShown() then t.frame:Show() end
            return
        end
        if not t then return end
        if BM.unlocked and on then
            BM.PaintSpecTile(t, "HAWK", "twist", "left", true, true, 1, "run", 2.4, C.HAWK_DUR)
            if not t.frame:IsShown() then t.frame:Show() end
        else
            if t.frame:IsShown() then t.frame:Hide() end
        end
    end
    H.UpdateHawk = BM.Update

    function MM.Update(now)
        local on = ns.ClassDisplaysEnabled() and MM.On()
        local t = (on or MM.tile) and MM.Tile() or nil
        local show = on and S.inCombat
        MM.shown = show
        if show and t then
            local d = MM.Decide(now)
            if d.state ~= MM.state or d.why ~= MM.why or d.charges ~= MM.saidCharges then
                MM.state, MM.why, MM.saidCharges = d.state, d.why, d.charges
                Say("sniper", d.state .. (d.charges > 0 and (" " .. d.charges .. "/3") or "") .. " " .. d.why)
            end
            BM.PaintSpecTile(t, d.word or d.state, d.palette, d.glow, d.leftLit, d.rightLit, d.charges, "run", d.left, C.SNIPER_DUR)
            if not t.frame:IsShown() then t.frame:Show() end
            return
        end
        if not t then return end
        if MM.unlocked and on then
            BM.PaintSpecTile(t, "SNIPER", "swing", "right", true, true, 2, "run", 6.5, C.SNIPER_DUR)
            if not t.frame:IsShown() then t.frame:Show() end
        else
            if t.frame:IsShown() then t.frame:Hide() end
        end
    end
    H.UpdateSniper = MM.Update

    BM.anchor.OnUnlock = function(on)
        BM.unlocked = on == true
        if not S.inCombat then BM.Update(ns.Now()) end
    end
    MM.anchor.OnUnlock = function(on)
        MM.unlocked = on == true
        if not S.inCombat then MM.Update(ns.Now()) end
    end
end

-- ---------------------------------------------------------------------------------------------
-- The mark tag & optional NO STING chip (Serpent Sting, HARMFUL|PLAYER).
-- ---------------------------------------------------------------------------------------------
local Mark = { why = "off", learned = {} }
local Sting = { why = "off", learned = {} }
H.Mark, H.Sting = Mark, Sting

do
    function Mark.Wanted()
        local db = Db()
        if not ns.ClassDisplaysEnabled(db) then return false end
        return (db.hunterMark == true and S.Has("exposePrey")) or db.hunterMarkAlways == true
    end

    local function IsPureMelee()
        if not (WeaveOn() or S.Has("striderKick") or S.Has("exposePrey")) then return false end
        return W.Mode() == "melee"
    end

    function Sting.Wanted()
        local db = Db()
        if not db then return false, "noDb" end
        if not ns.ClassDisplaysEnabled(db) then return false, "classDisplays" end
        local v = db.hunterSting
        if v == "off" or v == false then return false, "option:off" end
        if v == "on" or v == true then return true, "option:on" end
        if IsPureMelee() then return false, "auto:melee" end
        if S.Knows("serpentSting") ~= true then return false, "noSpell:serpentSting" end
        return true, "auto:ranged"
    end

    function Mark.IDs()
        local ids = {}
        for _, id in ipairs(S.RANKS.huntersMark) do ids[id] = true end
        for id in pairs(Mark.learned) do ids[id] = true end
        return ids
    end

    function Sting.IDs()
        local ids = {}
        for _, id in ipairs(S.RANKS.serpentSting) do ids[id] = true end
        for id in pairs(Sting.learned) do ids[id] = true end
        return ids
    end

    H.NativeChip = S.NativeChip

    local markChip, stingChip
    local function SyncMarkFields()
        Mark.window, Mark.container, Mark.tag, Mark.w = markChip.win, markChip.container, markChip.tag, markChip.w
        Mark.failed, Mark.pending, Mark.why, Mark.filtered = markChip.failed, markChip.pending, markChip.why, markChip.filtered
        Mark.host, Mark.hostName = markChip.frame, "anchor"
    end
    local function SyncStingFields()
        Sting.window, Sting.container, Sting.tag, Sting.w = stingChip.win, stingChip.container, stingChip.tag, stingChip.w
        Sting.failed, Sting.pending, Sting.why, Sting.filtered = stingChip.failed, stingChip.pending, stingChip.why, stingChip.filtered
        Sting.host, Sting.hostName = stingChip.frame, "anchor"
    end

    markChip = S.ChipAnchor({
        key = "hunterMark", label = L.HUNTER_MARK_ANCHOR, class = "HUNTER", module = m,
        x = -46, y = S.CHIP_Y, w = C.MARK_W, h = C.MARK_H,
        word = "MARK", decor = "huntersMark",
        group = "Mark", unit = "target", filter = "HARMFUL", idsFn = Mark.IDs,
        enabled = Mark.Wanted,
        onRetry = function() Mark.Sync() end,
        onUnlock = function(on)
            if on or markChip.frame then
                Mark.Build()
                markChip.Apply(Mark.Wanted(), false)
                SyncMarkFields()
            end
        end,
    })
    stingChip = S.ChipAnchor({
        key = "hunterSting", label = L.HUNTER_STING_ANCHOR, class = "HUNTER", module = m,
        x = 44, y = S.CHIP_Y, w = C.STING_W, h = C.MARK_H,
        word = "NO STING", decor = "serpentSting",
        group = "SerpentSting", unit = "target", filter = "HARMFUL|PLAYER", idsFn = Sting.IDs,
        enabled = function() return (Sting.Wanted()) == true end,
        onRetry = function() Mark.Sync() end,
        onUnlock = function(on)
            if on or stingChip.frame then
                Sting.Build()
                stingChip.Apply((Sting.Wanted()) == true, false)
                SyncStingFields()
            end
        end,
    })
    Mark.chip, Mark.anchor = markChip, markChip.anchor
    Sting.chip, Sting.anchor = stingChip, stingChip.anchor

    function Mark.Place()
        if S.Locked() then return end
        if markChip.frame then S.PlaceAnchor(markChip.anchor) end
        if stingChip.frame then S.PlaceAnchor(stingChip.anchor) end
        if H.PL and H.PL.Place then H.PL.Place() end
    end

    function Mark.Sync()
        if S.Locked() then return end
        markChip.Apply(Mark.Wanted(), false)
        SyncMarkFields()
        stingChip.Apply((Sting.Wanted()) == true, false)
        SyncStingFields()
        Mark.Place()
    end

    function Mark.Build()
        if markChip.built or markChip.failed or not Mark.Wanted() then SyncMarkFields(); return end
        if S.Locked() then markChip.pending = true; SyncMarkFields(); return end
        markChip.Ensure()
        SyncMarkFields()
        if markChip.failed then
            Mark.why = markChip.why == "no flow layout" and "no flow layout"
                or ("refused " .. tostring(markChip.why):sub(1, 24))
            S.Probe(10, "no", markChip.why == "no flow layout" and "no flow layout" or "container refused")
            S.Note(m, "mark: container refused")
        elseif markChip.built then
            S.Probe(10, "?", "native, unread")
            S.Note(m, "mark: container built")
        end
    end
    H.BuildMark = Mark.Build

    function Mark.Learn(id)
        local listed = false
        for _, known in ipairs(S.RANKS.huntersMark) do if known == id then listed = true end end
        if listed or Mark.learned[id] then return end
        Mark.learned[id] = true
        Mark.refilter = true
    end
    function Mark.Refilter()
        if not (Mark.refilter and markChip.container) or S.Locked() then return end
        Mark.refilter = false
        markChip.Refilter(Mark.IDs())
        Mark.filtered = markChip.filtered
    end

    local BOSS_UNITS = { "boss1", "boss2", "boss3", "boss4", "boss5" }
    function Mark.TargetBossUnit()
        for i = 1, 5 do
            if Bool(_G.UnitIsUnit, "target", BOSS_UNITS[i]) == true then return true end
        end
        return false
    end

    local function TargetIsBoss()
        local ok, class = Call(_G.UnitClassification, "target")
        if ok and Plain(class) and class == "worldboss" then return true end
        return Mark.TargetBossUnit()
    end

    function Mark.WhyNow(now, preEnemy, hasPreEnemy)
        if not markChip.container then return markChip.failed and "failed" or "notbuilt" end
        if not S.inCombat then return "nofight" end
        local db = Db()
        if not Mark.Wanted() then return "off" end
        if not Hears("mark") then return "noevent" end
        if markChip.win and markChip.win:IsShown() ~= true then return "fight" end
        local enemy = hasPreEnemy and preEnemy or TargetEnemy()
        if enemy == nil then return "target?" end
        if not enemy then return "notarget" end
        local assist = Bool(_G.UnitCanAssist, "player", "target")
        if assist ~= false then return "assist?" end
        local everywhere = S.Has("exposePrey") and db and db.hunterMark == true
        if not everywhere and not TargetIsBoss() then return "noboss" end
        if Mark.refreshFailed then return "refresh" end
        if Mark.settleUntil and now < Mark.settleUntil then return "settle" end
        return nil
    end

    function Mark.Update(now, preEnemy, hasPreEnemy)
        if not markChip.win then return end
        local why = Mark.WhyNow(now, preEnemy, hasPreEnemy)
        local live = why == nil
        markChip.Apply(Mark.Wanted(), live)
        SyncMarkFields()
        if live then why = "armed" end
        markChip.armWhy = why
        if why ~= Mark.state then
            Mark.state = why
            if why == "armed" or why == "noboss" or why == "assist?" or why == "refresh" then
                S.Note(m, "mark " .. why)
            end
        end
    end

    function Mark.Target(now)
        Mark.settleUntil = now + C.SETTLE
        if markChip.win then S.Visible(markChip.win, false) end
        if markChip.frame and S.inCombat then S.Visible(markChip.frame, false) end
        if not markChip.container then return end
        local ok = markChip.RefreshTarget()
        Mark.refreshFailed = not ok
        if not ok then S.Note(m, "mark: refresh refused") end
    end

    function Sting.Build()
        if stingChip.built or stingChip.failed or not (Sting.Wanted()) then SyncStingFields(); return end
        if S.Locked() then stingChip.pending = true; SyncStingFields(); return end
        stingChip.Ensure()
        SyncStingFields()
        if stingChip.failed then
            S.Note(m, "sting: container refused")
        elseif stingChip.built then
            S.Note(m, "sting: container built")
        end
    end
    H.BuildSting = Sting.Build

    function Sting.Learn(id)
        local listed = false
        for _, known in ipairs(S.RANKS.serpentSting) do if known == id then listed = true end end
        if listed or Sting.learned[id] then return end
        Sting.learned[id] = true
        Sting.refilter = true
    end

    function Sting.Refilter()
        if not (Sting.refilter and stingChip.container) or S.Locked() then return end
        Sting.refilter = false
        stingChip.Refilter(Sting.IDs())
        Sting.filtered = stingChip.filtered
    end

    function Sting.WhyNow(now, preEnemy, hasPreEnemy)
        if not stingChip.container then return stingChip.failed and "failed" or "notbuilt" end
        if not S.inCombat then return "nofight" end
        if not (Sting.Wanted()) then return "off" end
        if not Hears("mark") then return "noevent" end
        if stingChip.win and stingChip.win:IsShown() ~= true then return "fight" end
        if S.Knows("serpentSting") ~= true then return "noSpell" end
        local enemy = hasPreEnemy and preEnemy or TargetEnemy()
        if enemy == nil then return "target?" end
        if not enemy then return "notarget" end
        local assist = Bool(_G.UnitCanAssist, "player", "target")
        if assist ~= false then return "assist?" end
        if Sting.refreshFailed then return "refresh" end
        if Sting.settleUntil and now < Sting.settleUntil then return "settle" end
        return nil
    end

    function Sting.Update(now, preEnemy, hasPreEnemy)
        if not stingChip.win then return end
        local why = Sting.WhyNow(now, preEnemy, hasPreEnemy)
        local live = why == nil
        stingChip.Apply((Sting.Wanted()) == true, live)
        SyncStingFields()
        if live then why = "armed" end
        stingChip.armWhy = why
        if why ~= Sting.state then
            Sting.state = why
            if why == "armed" or why == "assist?" or why == "refresh" or why == "noSpell" then
                S.Note(m, "sting " .. why)
            end
        end
    end

    function Sting.Target(now)
        Sting.settleUntil = now + C.SETTLE
        if stingChip.win then S.Visible(stingChip.win, false) end
        if stingChip.frame and S.inCombat then S.Visible(stingChip.frame, false) end
        if not stingChip.container then return end
        local ok = stingChip.RefreshTarget()
        Sting.refreshFailed = not ok
        if not ok then S.Note(m, "sting: refresh refused") end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Lone Wolf, pet status, and native PET LOW warning (UnitHealthPercent Step curve, fail-closed).
-- ---------------------------------------------------------------------------------------------
local P = { read = "unread" }
local PL = { why = "unbuilt" }
H.P, H.PL = P, PL

do
    function P.State()
        local okE, exists = Call(_G.UnitExists, "pet")
        if not okE then P.read = "noapi"; return nil end
        if not Plain(exists) then P.read = "secret"; return nil end
        if exists ~= true then P.read = "plain"; return false end
        local okD, dead = Call(_G.UnitIsDead, "pet")
        if okD and not Plain(dead) then P.read = "secret"; return nil end
        P.read = "plain"
        return true, okD and dead == true
    end

    function P.Probe11()
        if not S.inCombat then return end
        if P.read == "plain" then S.Probe(11, "ok", "pet plain")
        elseif P.read == "secret" then S.Probe(11, "no", "pet secret") end
    end

    function P.Out(pull)
        local db = Db()
        local exists, dead = P.State()
        local was = P.exists
        P.exists, P.dead = exists, dead
        P.Probe11()
        local want = db and db.hunterPetOut and S.Has("loneWolf") and Hears("pet")
        if want and exists == true then
            if pull or was ~= true then
                S.Hint("hunterPet", "PET OUT", "Lone Wolf off", false, C.HINT_SECONDS, nil, 883)
                P.shown = "out"
                S.Note(m, "PET OUT shown")
            end
            return
        end
        if P.shown == "out" then
            S.Unhint("hunterPet")
            P.shown = nil
            S.Note(m, exists == nil and "PET OUT gone: unreadable" or "PET OUT gone")
        end
    end

    function P.CanHave()
        local call, tame = S.Knows("callPet"), S.Knows("tameBeast")
        if call == true or tame == true then return true end
        if call == false and tame == false then return false end
        return nil
    end
    H.CanHavePet = P.CanHave

    function P.NoPet()
        local db = Db()
        if not (db and db.hunterNoPet and Hears("pet")) then return end
        if S.Talent("loneWolf") ~= false then
            if S.Talent("loneWolf") == nil then S.Note(m, "NO PET silent: talents unread") end
            return
        end
        local canPet = P.CanHave()
        if canPet ~= true then
            S.Note(m, canPet == false and "NO PET silent: no pet spell" or "NO PET silent: pet spell unread")
            return
        end
        local exists, dead = P.State()
        P.Probe11()
        if exists == nil then S.Note(m, "NO PET silent: pet unread"); return end
        if exists and not dead then return end
        local inInst = S.InGroupInstance and S.InGroupInstance() == true
        S.Hint("hunterPet", "NO PET", dead and "dead" or nil, false, not inInst and C.HINT_SECONDS or nil, nil, 883)
        P.shown = "none"
        P.noPetKind = dead and "dead" or "none"
        P.noPetOOC = inInst and true or nil
        S.Note(m, dead and "NO PET shown: dead" or "NO PET shown")
    end

    -- Check once at the pull and when the reminder itself is enabled. An unrelated option
    -- change must not bring back a timed reminder that already ended in the open world.
    function P.SyncNoPetCombat(pull)
        local db = Db()
        local on = db.combatWarnings ~= false and db.hunterNoPet == true
        if on and (pull or not P.noPetEnabled) and not S.PlayerDead() then P.NoPet() end
        P.noPetEnabled = on
    end

    -- Out-of-combat NO PET reminder inside dungeons & raids: stays live until a living pet is out,
    -- the player leaves the instance, or dies; clears outside instances.
    function P.SyncNoPetOOC()
        if S.inCombat then return end
        local db = Db()
        local inInst = S.InGroupInstance and S.InGroupInstance() == true
        local want = S.Active(m) and inInst and db and db.hunterNoPet and Hears("pet")
            and S.Talent("loneWolf") == false and P.CanHave() == true and not S.PlayerDead()
        if not want then
            if P.shown == "none" and P.noPetOOC then
                S.Unhint("hunterPet")
                P.shown, P.noPetKind, P.noPetOOC = nil, nil, nil
            end
            return
        end
        local exists, dead = P.State()
        if exists == nil or (exists and not dead) then
            if P.shown == "none" then
                S.Unhint("hunterPet")
                P.shown, P.noPetKind, P.noPetOOC = nil, nil, nil
            end
            return
        end
        local kind = dead and "dead" or "none"
        if P.shown ~= "none" or P.noPetKind ~= kind or not S.Hinting("hunterPet") then
            S.Hint("hunterPet", "NO PET", dead and "dead" or nil, false, nil, nil, 883)
            P.shown, P.noPetKind, P.noPetOOC = "none", kind, true
            S.Note(m, dead and "NO PET shown: dead (inst)" or "NO PET shown (inst)")
        else
            P.noPetOOC = true
        end
    end

    function P.Why()
        local db = Db() or {}
        local lw = S.Talent("loneWolf")
        if lw == true then return "petOut=" .. (db.hunterPetOut and (P.exists == true and "pet out" or "no pet") or "option") end
        if lw == nil then return "noPet=silent:talent?" end
        if not db.hunterNoPet then return "noPet=option" end
        local canPet = P.CanHave()
        if canPet == false then return "noPet=noSpell:callPet" end
        if canPet == nil then return "noPet=silent:spell?" end
        return "noPet=" .. (P.exists == true and not P.dead and "pet ok" or "armed")
    end

    -- PET LOW: UnitHealthPercent("pet", false, stepCurve) -> wrap:SetAlpha(val). Built & registered strictly OOC;
    -- in combat alpha-only and fail-closed on missing/dead/unreadable pet, Lone Wolf, or combatWarnings off.
    local function PetDeadPlain()
        local fn = _G.UnitIsDeadOrGhost or _G.UnitIsDead
        if type(fn) ~= "function" then return nil end
        local ok, v = pcall(fn, "pet")
        if ok and Plain(v) and type(v) == "boolean" then return v end
        return nil
    end

    function PL.Threshold()
        local db = Db()
        local v = tonumber(db and db.hunterPetLowAt) or C.PET_LOW_AT
        if v < 0.10 then v = 0.10 elseif v > 0.50 then v = 0.50 end
        return v
    end

    function PL.Curve(thr)
        local util = _G.C_CurveUtil
        local step = _G.Enum and _G.Enum.LuaCurveType and _G.Enum.LuaCurveType.Step
        if not (util and type(util.CreateCurve) == "function" and step) then return nil, "noCurve" end
        if PL.curve and PL.curveThr == thr and PL.curveUtil == util then return PL.curve end
        local ok, cv = pcall(function()
            local c = util.CreateCurve()
            c:SetType(step)
            c:AddPoint(0, 1)
            c:AddPoint(thr, 1)
            c:AddPoint(math.min(1, thr + 0.001), 0)
            c:AddPoint(1, 0)
            return c
        end)
        if not ok or not cv then return nil, "curveRefused" end
        PL.curve, PL.curveThr, PL.curveUtil = cv, thr, util
        return cv
    end

    function PL.Place()
        if S.Locked() or not PL.wrap then return end
        if S.PlaceWarnStack then S.PlaceWarnStack() end
        local top = S.WarnStackTop and S.WarnStackTop()
        local gap = (S.HINT and S.HINT.GAP) or 4
        PL.wrap:ClearAllPoints()
        if top then
            PL.wrap:SetScale(1)
            PL.wrap:SetPoint("BOTTOMLEFT", top, "TOPLEFT", 0, gap)
        else
            local hintA = S.HintAnchor and S.HintAnchor() or S.anchors.specHint
            local host = hintA and S.AnchorFrame(hintA)
            local scale = (hintA and S.AnchorScale and S.AnchorScale(hintA)) or (ns.WarningScale and ns.WarningScale()) or 1
            PL.wrap:SetScale(scale)
            if host then
                PL.wrap:SetPoint("BOTTOMLEFT", host, "TOPLEFT", 0, C.PET_LOW_Y)
            else
                PL.wrap:SetPoint("CENTER", UIParent, "CENTER", 343, -67 + C.PET_LOW_Y)
            end
        end
    end
    if S.OnHintAnchorMove then S.OnHintAnchorMove(PL.Place) end

    function PL.RefreshFonts()
        if S.Locked() or not PL.notice then return end
        local UI = ns.UI
        local N = UI and UI.NOTICE
        if not (N and ns.SetFont) then return end
        if PL.notice.text then pcall(ns.SetFont, PL.notice.text, N.WORD, "") end
        if PL.notice.sub then pcall(ns.SetFont, PL.notice.sub, N.SUB, "") end
        local w = PL.notice:NaturalWidth()
        PL.notice:SetWidth(w)
        if PL.wrap then PL.wrap:SetSize(w, N.H) end
    end

    local prevRefresh = ns.RefreshBodyFonts
    if prevRefresh then
        function ns.RefreshBodyFonts(...)
            prevRefresh(...)
            PL.RefreshFonts()
        end
    end

    function PL.Build()
        if PL.wrap or PL.failed then return end
        if S.Locked() then PL.pending = true; return end
        PL.pending = false
        local UI = ns.UI
        local ok, err = pcall(function()
            local stackRoot = S.WarnStackRoot and S.WarnStackRoot()
            local wrap = CreateFrame("Frame", nil, stackRoot or UIParent, "DisableUntrustedLayoutScriptsTemplate")
            wrap:SetFrameStrata("MEDIUM")
            wrap:SetScale(stackRoot and 1 or ((ns.WarningScale and ns.WarningScale()) or 1))
            wrap:SetAlpha(0)
            wrap:Show()
            local n
            if UI and UI.Notice then
                n = UI.Notice(wrap, { pop = false, urgent = true })
                local w = n:SetNotice("PET LOW", L.HUNTER_PET_LOW_SUB, "miss", S.SpellTexture and S.SpellTexture(136) or nil)
                n:SetWidth(w)
                n:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
                wrap:SetSize(w, UI.NOTICE.H)
            else
                wrap:SetSize(134, 24)
            end
            PL.wrap, PL.notice = wrap, n
            PL.Place()
        end)
        if not ok then
            PL.failed, PL.why = true, ns.ErrorText and ns.ErrorText(err) or tostring(err):sub(1, 24)
            return
        end
        PL.why = "built"
    end

    function PL.WantEvents()
        local db = Db()
        return S.Active(m) and db ~= nil and db.combatWarnings ~= false and db.hunterPetLow ~= false
            and S.Talent("loneWolf") ~= true
    end

    function PL.SyncEvents()
        local want = PL.WantEvents()
        if S.Locked() then
            if want ~= (PL.evReg == true) then PL.evPending = true end
            return
        end
        PL.evPending = false
        if want then
            if not PL.evFrame then
                local f = CreateFrame("Frame")
                f:SetScript("OnEvent", function(_, _, unit)
                    if Plain(unit) and unit ~= "pet" then return end
                    if not S.Active(m) then
                        if PL.wrap then PL.wrap:SetAlpha(0) end
                        if not S.Locked() then PL.SyncEvents() end
                        return
                    end
                    PL.Update()
                end)
                PL.evFrame = f
            end
            if not PL.evReg then
                local ok1, a1 = pcall(PL.evFrame.RegisterUnitEvent, PL.evFrame, "UNIT_HEALTH", "pet")
                local ok2, a2 = pcall(PL.evFrame.RegisterUnitEvent, PL.evFrame, "UNIT_MAXHEALTH", "pet")
                if ok1 and a1 ~= false and ok2 and a2 ~= false then
                    PL.evReg = true
                else
                    PL.evReg = false
                    PL.evPending = true
                end
            end
        elseif PL.evFrame and PL.evReg then
            pcall(PL.evFrame.UnregisterEvent, PL.evFrame, "UNIT_HEALTH")
            pcall(PL.evFrame.UnregisterEvent, PL.evFrame, "UNIT_MAXHEALTH")
            PL.evReg = false
        end
    end

    function PL.State()
        local db = Db()
        if not (db and S.Active(m)) then return "off" end
        if db.combatWarnings == false then return "nocw" end
        if db.hunterPetLow == false then return "off" end
        if S.Talent("loneWolf") == true then return "lonewolf" end
        local thr = PL.Threshold()
        if not (thr and thr > 0) then return "off" end
        if not S.inCombat then return "ooc" end
        local exists = Bool(_G.UnitExists, "pet")
        if exists ~= true then return exists == false and "nopet" or "pet?" end
        local dead = PetDeadPlain()
        if dead ~= false then return dead == true and "dead" or "dead?" end
        if type(_G.UnitHealthPercent) ~= "function" then return "noapi" end
        local cv, cWhy = PL.Curve(thr)
        if not cv then return cWhy or "noCurve" end
        return "armed", cv, thr
    end

    function PL.Update()
        local state, cv = PL.State()
        PL.state = state
        if state ~= "armed" then
            if PL.wrap then PL.wrap:SetAlpha(0) end
            return
        end
        if not PL.wrap then
            PL.Build()
            if not PL.wrap then PL.state = PL.failed and "failed" or "pending"; return end
        end
        local ok, val = pcall(_G.UnitHealthPercent, "pet", false, cv)
        if not ok or (Plain(val) and type(val) ~= "number") then
            PL.wrap:SetAlpha(0)
            PL.state = "err"
            return
        end
        pcall(PL.wrap.SetAlpha, PL.wrap, val)
    end

    function PL.CheckPart()
        local state = PL.State()
        if state == "armed" then
            return ("petLow=armed(%d%%)"):format(math.floor(PL.Threshold() * 100 + 0.5))
        end
        return "petLow=" .. tostring(state)
    end
    H.RefreshFonts = PL.RefreshFonts

    function P.Poll()
        local db = Db()
        if not db or db.combatWarnings == false then
            if P.shown then S.Unhint("hunterPet") end
            P.shown, P.noPetKind, P.noPetOOC, P.exists, P.dead = nil, nil, nil, nil, nil
            PL.Update()
            return
        end
        P.Out()
        if P.shown == "none" and (P.exists == nil or (P.exists and not P.dead) or not db.hunterNoPet
            or S.Talent("loneWolf") ~= false or P.CanHave() ~= true or S.PlayerDead()
            or (P.noPetOOC and not S.InGroupInstance())) then
            S.Unhint("hunterPet")
            P.shown, P.noPetKind, P.noPetOOC = nil, nil, nil
        end
        P.SyncNoPetOOC()
        PL.Update()
    end
    H.PetPoll = P.Poll
end

-- ---------------------------------------------------------------------------------------------
-- Tracking & combat aspect warning.
-- ---------------------------------------------------------------------------------------------
local T = { read = "unread", ctype = "unread", aspect = { why = "unbuilt" } }
H.T = T

do
    function T.Tracking()
        local mm = _G.C_Minimap
        if not (mm and mm.GetNumTrackingTypes and mm.GetTrackingInfo) then T.read = "noapi"; return nil end
        local ok, n = pcall(mm.GetNumTrackingTypes)
        if not (ok and Num(n)) then T.read = "secret"; return nil end
        local active, indexByKey = {}, {}
        for i = 1, n do
            local okI, info = pcall(mm.GetTrackingInfo, i)
            if not okI or info == nil then T.read = "incomplete"; return nil end
            if not (Plain(info) and type(info) == "table") then T.read = "secret"; return nil end
            local on, id, name = info.active, info.spellID, info.name
            if not Plain(on) or not Plain(id) or not Plain(name) then T.read = "secret"; return nil end
            local matchedKey
            for _, c in pairs(CREATURE) do
                if (type(id) == "number" and S.Is(c.key, id))
                    or (type(name) == "string" and name ~= "" and name == S.Name(c.key)) then
                    matchedKey = c.key
                    indexByKey[c.key] = i
                    break
                end
            end
            if on == true then
                if type(id) == "number" then active[id] = true
                elseif matchedKey then active[S.RANKS[matchedKey][1]] = true end
            end
        end
        T.read = "plain"
        return active, indexByKey
    end

    function T.CreatureKind()
        local ok, _, id = Call(_G.UnitCreatureType, "target")
        if not ok then T.ctype = "noapi"; return nil end
        if not Plain(id) then T.ctype = "secret"; return nil, id end
        if type(id) ~= "number" then T.ctype = "none"; return false end
        T.ctype = tostring(id)
        return id
    end

    function T.HideIcon()
        ns.CreatureDisplay.Hide(T.view)
        T.expires = nil
    end

    function T.KeyText()
        local get = _G.GetBindingKey
        if type(get) ~= "function" then return nil end
        local ok, key = pcall(get, TRACK_BINDING)
        if not (ok and type(key) == "string" and key ~= "") then return nil end
        local fmt = _G.GetBindingText
        if type(fmt) == "function" then
            local okF, text = pcall(fmt, key, "KEY_")
            if okF and type(text) == "string" and text ~= "" then return text end
        end
        return key
    end

    function T.Apply(key, kind, how)
        local active, indexByKey = T.Tracking()
        if not active then return false end
        for id in pairs(active) do
            if S.Is(key, id) then return false end
        end
        local idx = indexByKey and indexByKey[key]
        if not idx then return false end
        local now = ns.Now()
        if T.pendingKey == key and now < (T.pendingUntil or 0) then return false end
        local set = _G.C_Minimap and _G.C_Minimap.SetTracking
        if type(set) ~= "function" then return false end
        local ok = pcall(set, idx, true)
        if ok then
            T.pendingKey, T.pendingUntil = key, now + 2.0
            S.Note(m, "track switched " .. tostring(kind) .. (how and (" (" .. how .. ")") or ""))
        end
        return ok
    end
    H.ApplyTracking = T.Apply

    function T.Switch()
        if not (ns.db and ns.db.hunterTrack and S.Active(m)) then return false end
        if TargetEnemy() ~= true then
            if H.TrackDungeon then H.TrackDungeon.HidePicker() end
            return false
        end
        local kind, raw = T.CreatureKind()
        if kind then
            local c = CREATURE[kind]
            if not c then return false end
            return T.Apply(c.key, kind, "direct")
        end
        if T.ctype == "secret" and H.TrackDungeon then
            local bossKind = H.TrackDungeon.BossKind()
            if bossKind and CREATURE[bossKind] then
                local c = CREATURE[bossKind]
                local _, byKey = T.Tracking()
                if S.Knows(c.key) == true or (byKey ~= nil and byKey[c.key] ~= nil) then
                    H.TrackDungeon.HidePicker()
                    return T.Apply(c.key, bossKind, "boss")
                end
            end
            if Db().hunterTrackDungeon == "cycle" then
                return H.TrackDungeon.Cycle()
            end
            return H.TrackDungeon.TogglePicker(raw)
        end
        return false
    end
    H.SwitchTracking = T.Switch
    _G.HIVECombat_SwitchTracking = T.Switch

    function T.PlaceAspect()
        local a = T.aspect
        if S.Locked() or not (a and a.wrap) then return end
        if S.PlaceWarnStack then S.PlaceWarnStack() end
        if a.stacked and S.RelinkWarnStack then
            a.wrap:SetScale(1)
            S.RelinkWarnStack()
            return
        end
        local hintAnc = S.HintAnchor and S.HintAnchor() or S.anchors.specHint
        local host = hintAnc and S.AnchorFrame(hintAnc)
        if not host then return end
        a.wrap:SetScale((hintAnc and S.AnchorScale and S.AnchorScale(hintAnc)) or (ns.WarningScale and ns.WarningScale()) or 1)
        a.wrap:ClearAllPoints()
        a.wrap:SetPoint("BOTTOMLEFT", host, "TOPLEFT", 0, C.ASPECT_Y)
    end
    if S.OnHintAnchorMove then S.OnHintAnchorMove(T.PlaceAspect) end

    -- Combat aspect warning: native HELPFUL|PLAYER AuraContainer for Aspect of the Cheetah (5118)
    -- and Aspect of the Pack (13159), chained in S.WarnStack so absent aspects take 0 px.
    function T.BuildAspect()
        local a = T.aspect
        if a.built or a.failed then return end
        if S.Locked() then a.pending = true; return end
        a.pending = false
        local okA, whyA = S.EnsureAuraContainer()
        if not okA then a.failed, a.why = true, whyA; return end
        local K, UI = S.Kit(), ns.UI
        if not K then a.why = "noKit"; return end
        local util = _G.AnchorUtil
        local axis = util and util.FlowLayoutAxis and util.FlowLayoutAxis.Horizontal
        local flow = util and util.FlowDirection
        local ok, err = pcall(function()
            local stackRoot = S.WarnStackRoot and S.WarnStackRoot()
            local pillH = UI and UI.NOTICE and UI.NOTICE.H or 24
            local pillW = UI and UI.NOTICE and UI.NOTICE.MIN_W or 134
            local elemH = (S.WARN_STEP or (pillH + 4)) + 1
            local useFlow = (axis ~= nil and flow ~= nil and flow.Right ~= nil and flow.Down ~= nil)
            local wrap = CreateFrame("Frame", nil, stackRoot or UIParent, "DisableUntrustedLayoutScriptsTemplate")
            wrap:SetFrameStrata("MEDIUM")
            wrap:SetSize(useFlow and 1 or pillW, useFlow and 1 or pillH)
            wrap:EnableMouse(false)
            wrap:SetAlpha(0)
            wrap:Show()
            local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
            if box:SetUnit("player") == false then error("unit refused") end
            if useFlow and type(box.SetFlowLayoutAxis) == "function" then
                box:SetFlowLayoutAxis(axis)
                box:SetFlowLayoutAnchorPoint("TOPLEFT")
                box:SetFlowLayoutGrowthDirection(flow.Right, flow.Down)
            end
            box:SetSize(1, 1)
            box:SetPoint("BOTTOMLEFT", wrap, "BOTTOMLEFT", 0, 0)
            local function addGroup(name, id, label)
                return box:AddAuraGroup(name, "HELPFUL|PLAYER", {
                    maxFrameCount = 1,
                    candidateFilters = { includeSpellIDs = { [id] = true } },
                    layout = { elementWidth = useFlow and pillW or 1, elementHeight = useFlow and elemH or 1, elementSpacing = 0 },
                    initializeFrame = function(b)
                        b:SetSize(useFlow and pillW or 1, useFlow and elemH or 1)
                        b:EnableMouse(false)
                        if UI and UI.Notice then
                            local n = UI.Notice(b)
                            local nw = n:SetNotice(label, nil, "miss", S.SpellTexture and S.SpellTexture(id) or nil)
                            n:SetSize(nw, pillH)
                            n:SetPoint("TOPLEFT", useFlow and b or wrap, "TOPLEFT", 0, 0)
                            S.BindAuraMotion(b, n)
                            a.notices = a.notices or {}
                            a.notices[label] = n
                            return
                        end
                        local plate = K.Plate(b, K.PLAQUES.warn, label, 134, 20, 12)
                        S.DecoratePlaque(plate, plate.word, id)
                        plate:SetPoint("TOPLEFT", useFlow and b or wrap, "TOPLEFT", 0, 0)
                    end,
                })
            end
            if addGroup("Cheetah", 5118, "CHEETAH ON") == false then error("cheetah refused") end
            if addGroup("Pack", 13159, "PACK ON") == false then error("pack refused") end
            box:Show()
            a.wrap, a.box, a.stacked = wrap, box, useFlow == true
            if a.stacked and S.RegisterWarnNode then
                S.RegisterWarnNode("hunter_aspect", {
                    order = 35,
                    mode = "present",
                    container = box,
                    wrap = wrap,
                    active = true,
                    deferRelink = true,
                })
            end
            T.PlaceAspect()
        end)
        if not ok then
            a.failed, a.why = true, ns.ErrorText and ns.ErrorText(err) or tostring(err):sub(1, 32)
            S.RetryAura(a, function() if a.failed and not a.built then a.failed = false; T.BuildAspect() end end)
            return
        end
        a.built, a.why = true, "built"
    end

    function T.UpdateAspect()
        local a = T.aspect
        local db = Db()
        local enabled = S.Active(m) and db ~= nil and db.hunterAspectWarn ~= false
        -- Keep the prepared aspect row below PET LOW even through a global mute.
        local want = enabled and db.combatWarnings ~= false and S.inCombat
        if want and not a.built and not a.failed then T.BuildAspect() end
        if a.stacked and S.SetWarnNodeActive and not S.Locked() then
            S.SetWarnNodeActive("hunter_aspect", enabled)
        end
        if a.wrap then S.Visible(a.wrap, want) end
        a.shown = want and a.built == true
    end
    H.UpdateAspectWarn = T.UpdateAspect

    function T.EnsureView()
        if T.view == nil then
            T.view = ns.CreatureDisplay.Create(UIParent, { 1, 2, 3, 4, 5, 6, 7 }, function(cell)
                local key = cell:CreateTexture(nil, "BACKGROUND")
                key:SetColorTexture(0, 0, 0, 1)
                key:SetAllPoints()
                local icon = cell:CreateTexture(nil, "ARTWORK")
                icon:SetPoint("TOPLEFT", 1, -1)
                icon:SetPoint("BOTTOMRIGHT", -1, 1)
                icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                if ns.UI and ns.UI.Unsnap then ns.UI.Unsnap(key); ns.UI.Unsnap(icon) end
                cell.icon = icon
                cell:SetAlpha(0)
                cell:Show()
            end) or false
        end
        return T.view
    end

    function T.PlaceView(view)
        if not (view and view.frame) then return end
        local hintFrame = S.AnchorFrame(S.anchors.specHint)
        local scale = ns.TwistScale()
        if view.placedHost == hintFrame and view.placedScale == scale then return end
        ns.CreatureDisplay.Detach(view)
        view.frame:SetScale(scale)
        view.frame:ClearAllPoints()
        view.frame:SetPoint("TOPLEFT", hintFrame, "BOTTOMLEFT", 0, -3)
        view.placedHost, view.placedScale = hintFrame, scale
    end

    function T.PrepareCell(cell, id)
        local key = CREATURE[id].key
        local needed = S.Knows(key) == true
        local active = T.prepareActive
        if active then
            for spell in pairs(active) do
                if S.Is(key, spell) then needed = false end
            end
        end
        local texture = C_Spell.GetSpellTexture(S.RANKS[key][1])
        if Plain(texture) and type(texture) == "number" then
            if cell.tex ~= texture then
                cell.icon:SetTexture(texture)
                cell.tex = texture
            end
            cell:SetAlpha(needed and 1 or 0)
        else
            cell:SetAlpha(0)
        end
    end

    local function TrackingIcon(kind, active)
        local view = T.EnsureView()
        if not view then return false end
        T.PlaceView(view)
        T.prepareActive = active
        local ok = ns.CreatureDisplay.Draw(view, kind, 32, 32, T.revision, T.PrepareCell)
        T.prepareActive = nil
        if ok then
            T.expires = ns.Now() + C.TRACK_SECONDS
            T.seen = "native"
            return true
        end
        T.seen = "refused"
        return false
    end

    function T.Unhint(why)
        T.HideIcon()
        if S.Hinting("hunterTrack") then S.Unhint("hunterTrack") end
        if why then
            if why ~= T.last then S.Note(m, "track " .. why) end
            T.lastReason, T.lastAt = why, ns.Now()
        end
        T.last = why
    end

    function T.Check(onlyNative)
        local db = Db()
        if not (db and db.combatWarnings ~= false and db.hunterTrack and S.Has("improvedTracking") and Hears("track")) then
            T.Unhint()
            return
        end
        local enemy = TargetEnemy()
        if enemy ~= true then T.Unhint(enemy == nil and "silent: target unread" or nil); return end
        local kind, raw = T.CreatureKind()
        if T.ctype == "secret" then
            if S.Hinting("hunterTrack") then S.Unhint("hunterTrack") end
            if S.inCombat then S.Probe(12, "no", "kind secret in fight") end
            local active = T.Tracking()
            if active and S.registered.MINIMAP_UPDATE_TRACKING then
                local ok, shown = pcall(TrackingIcon, raw, active)
                if not ok then
                    T.seen = "error"
                    Fail(shown)
                elseif shown then
                    T.last = "native display"
                    T.lastReason, T.lastAt = T.last, ns.Now()
                    return
                end
            end
            T.Unhint("silent: native display unavailable")
            return
        end
        T.HideIcon()
        if onlyNative then return end
        if not kind then
            T.Unhint(kind == nil and "silent: kind unread" or nil)
            return
        end
        local c = CREATURE[kind]
        if not c then T.Unhint("none for kind " .. kind); return end
        if S.Knows(c.key) ~= true then T.Unhint("silent: no spell for kind " .. kind); return end
        local active = T.Tracking()
        if S.inCombat and (T.read == "plain") and T.ctype ~= "secret" then S.Probe(12, "ok", "tracking+kind plain") end
        if S.inCombat and (T.read == "secret" or T.ctype == "secret") then S.Probe(12, "no", "secret in fight") end
        if not active then T.Unhint("silent: tracking unread"); return end
        for id in pairs(active) do
            if S.Is(c.key, id) then T.Unhint("tracked " .. kind); return end
        end
        local spellID = S.Rank(c.key) or S.RANKS[c.key][1]
        local keyText = T.KeyText()
        local sub = keyText and ("[" .. keyText .. "]") or L.HUNTER_TRACK_CLICK
        local action = {
            onClick = T.Switch,
            onTip = function(plate)
                if not GameTooltip then return end
                local name = S.SpellName(spellID) or ""
                GameTooltip:SetOwner(plate, "ANCHOR_RIGHT", 6, 0)
                ns.UI.TipTitle(GameTooltip, L.HUNTER_TRACK_CAST:format(name ~= "" and name or "Tracking"))
                local key = T.KeyText()
                if key then ns.UI.TipLine(GameTooltip, L.HUNTER_TRACK_KEY .. ": " .. key, "hint", true) end
                GameTooltip:Show()
            end,
        }
        S.Hint("hunterTrack", "TRACK " .. c.word, sub, true, C.TRACK_SECONDS, action, c.key)
        if T.last ~= "shown " .. kind then S.Note(m, "TRACK shown kind " .. kind) end
        T.last = "shown " .. kind
        T.lastReason, T.lastAt = T.last, ns.Now()
    end
    H.TrackCheck = T.Check

    function T.Why()
        local db = Db() or {}
        if not db.hunterTrack or db.combatWarnings == false then return "option" end
        if not S.Has("improvedTracking") then return "noTalent:improvedTracking" end
        local heard, missing = Hears("track")
        if not heard then return "noEvent:" .. tostring(missing) end
        return tostring(T.last or "idle")
    end

    H.TrackAPI = {
        CREATURE = CREATURE,
        Tracking = T.Tracking,
        ApplyTracking = T.Apply,
        TargetBossUnit = Mark.TargetBossUnit,
        RefreshNative = function()
            T.revision = (T.revision or 0) + 1
            H.TrackCheck(true)
            if H.SyncDriver then H.SyncDriver() end
        end,
    }
end

-- ---------------------------------------------------------------------------------------------
-- Lifecycle.
-- ---------------------------------------------------------------------------------------------
local driver = CreateFrame("Frame")
driver:Hide()
H.driver = driver
local function NeedDriver()
    if not (ns.db and S.Active(m)) then return false end
    if S.inCombat and ns.ClassDisplaysEnabled() then return true end
    if W.OOCPullWanted() then return true end
    -- Standalone warnings may still need polling while the hunter tiles are off.
    if ns.db.combatWarnings == false then return false end
    if S.inCombat and (W.TrapOn() or PL.WantEvents()) then return true end
    if T.expires or S.Hinting("hunterTrack") or (P.shown and S.Hinting("hunterPet")) then return true end
    local db = Db()
    return db and db.hunterPetOut == true and S.Has("loneWolf") and not (S.registered and S.registered.UNIT_PET)
end
local function SyncDriver()
    if NeedDriver() then driver:Show() else driver:Hide() end
end
H.SyncDriver = SyncDriver
function m.OnOptionCombat()
    P.Poll()
    if S.inCombat then P.SyncNoPetCombat(false) end
    PL.Place()
    PL.SyncEvents()
    PL.Update()
    if ns.Consumables and ns.Consumables.PlaceWarnHost then pcall(ns.Consumables.PlaceWarnHost) end
    local now = ns.Now()
    W.UpdateTile(now)
    BM.Update(now)
    MM.Update(now)
    W.Sweep()
    BM.SweepSpec()
    Mark.Update(now)
    Sting.Update(now)
    T.UpdateAspect()
    T.Check(true)
    SyncDriver()
end
do
    local acc, petAcc = 0, 0
    driver:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + (elapsed or 0)
        local fast = W.shown or W.trip ~= nil or (BM.hawks and #BM.hawks > 0) or MM.untilAt ~= nil or T.expires ~= nil
        if acc < (fast and C.TICK or 0.2) then return end
        petAcc = petAcc + acc
        acc = 0
        local enemy, hasEnemy = nil, false
        if T.expires or S.Hinting("hunterTrack") then
            enemy, hasEnemy = TargetEnemy(), true
            if enemy ~= true or not (ns.db and ns.db.hunterTrack and S.Active(m)) then
                T.Unhint()
            elseif T.expires and ns.Now() >= T.expires then
                T.HideIcon()
            end
        end
        if not ns.db then driver:Hide(); return end
        if not NeedDriver() then
            if not S.inCombat and not unlocked and tile and tile.frame and tile.frame:IsShown() then
                local okO, errO = pcall(W.UpdateTile, ns.Now(), enemy, hasEnemy)
                if not okO then Fail(errO) end
            end
            driver:Hide(); return
        end
        local now = ns.Now()
        if petAcc >= C.PET_POLL then
            petAcc = 0
            local okP, errP = pcall(P.Poll)
            if not okP then Fail(errP) end
        end
        if not S.inCombat then
            if (tile and tile.frame and tile.frame:IsShown()) or W.OOCPullWanted() then
                local okO, errO = pcall(W.UpdateTile, now, enemy, hasEnemy)
                if not okO then Fail(errO) end
            end
            return
        end
        if not hasEnemy then enemy = TargetEnemy() end
        local ok, err
        if not ns.ClassDisplaysEnabled() then
            if W.TrapOn() then
                ok, err = pcall(W.UpdateTile, now, enemy, true)
                if not ok then Fail(err) end
            end
            return
        end
        if Db().hunterWeave ~= "off" or W.TrapOn() then
            ok, err = pcall(W.UpdateTile, now, enemy, true)
            if not ok then Fail(err) end
        end
        if BM.tile or BM.On() then
            ok, err = pcall(BM.Update, now)
            if not ok then Fail(err) end
        end
        if MM.tile or MM.On() then
            ok, err = pcall(MM.Update, now)
            if not ok then Fail(err) end
        end
        if Mark.window then
            ok, err = pcall(Mark.Update, now, enemy, true)
            if not ok then Fail(err) end
        end
        if Sting.window then
            ok, err = pcall(Sting.Update, now, enemy, true)
            if not ok then Fail(err) end
        end
    end)
end
H.Tick = function(now)
    W.UpdateTile(now)
    BM.Update(now)
    MM.Update(now)
    Mark.Update(now)
    Sting.Update(now)
end

function W.Probe14()
    local c = W.counts
    if (W.fightGaps or 0) >= C.MEASURED and (W.fightMelee or 0) > 0 and c.rangePlain > 0 then
        S.Probe(14, "ok", "rhythm+swing+range")
    end
end

function m.OnEvent(_, event, a1, a2, a3, a4)
    local now = ns.Now()
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not (Plain(a1) and a1 == "player" and Num(a3)) then return end
        local id = a3
        if W.meleeAt and S.RestartsSwing(a2, id) then W.meleeAt = now end
        if S.Is("autoShot", id) then
            local wasAutoMelee = W.autoMelee == true
            MM.Spend(now, true)
            W.AutoShot(now, "cast")
            if wasAutoMelee and S.inCombat then
                if WeaveOn() then W.UpdateTile(now) end
                BM.Update(now)
            end
            return
        end
        if S.Is("rapidFire", id) or S.Is("berserking", id) then
            local rapid = S.Is("rapidFire", id)
            W.Faster(now, rapid and (C.RAPID_FIRE + C.RAPID_FIRE_SET) or C.BERSERKING)
            if rapid then W.hasteUnsure = now + C.RAPID_FIRE end
            S.Note(m, "rhythm: haste cast, measured anew")
            return
        end
        local key = S.Which(id, MELEE_KEYS)
        if key then
            S.Cast(key)
            if key == "striderKick" then S.Cast("aimedShot", C.KICK_CD) end
            W.rank[key] = id
            W.meleeCastAt = now
            W.meleeSpecials = (W.meleeSpecials or 0) + 1
            if W.meleeSpecials >= 2 and not W.autoMelee
                and (not W.lastShot or (now - W.lastShot) >= (W.Period() or 3.0)) then
                W.autoMelee = true
                S.Note(m, "weave: auto-melee cadence (no Auto Shot)")
                if S.inCombat then
                    if WeaveOn() then W.UpdateTile(now) end
                    BM.Update(now)
                end
            end
            W.Melee(now)
            W.Sweep()
            if key == "striderKick" then BM.SweepSpec() end
            return
        end
        if S.Is("aimedShot", id) then S.Cast("aimedShot"); S.Cast("striderKick", C.AIMED_CD); MM.Spend(now); W.Sweep(); BM.SweepSpec(); return end
        if S.Is("arcaneShot", id) then S.Cast("arcaneShot"); S.Cast("summonHawk"); MM.Spend(now); W.Sweep(); BM.SweepSpec(); return end
        if S.Is("multiShot", id) then S.Cast("aimedShot"); S.Cast("striderKick", C.AIMED_CD); MM.Spend(now); W.Sweep(); BM.SweepSpec(); return end
        if S.Is("scatterShot", id) or S.Is("concussiveShot", id) then MM.Spend(now); return end
        if S.Is("summonHawk", id) then
            S.Cast("summonHawk")
            S.Cast("arcaneShot")
            BM.Add(now)
            W.Sweep()
            BM.SweepSpec()
            if S.inCombat then
                if WeaveOn() then W.UpdateTile(now) end
                BM.Update(now)
            elseif W.OOCPullWanted() then
                W.UpdateTile(now)
            end
            return
        end
        if S.Is("sniperShot", id) then
            S.Cast("sniperShot")
            MM.Open(now)
            BM.SweepSpec()
            if S.inCombat then MM.Update(now) end
            return
        end
        if S.Which(id, TRAP_KEYS) then
            S.Cast("immolationTrap")
            S.Cast("explosiveTrap")
            W.Sweep()
            return
        end
        if S.Is("huntersMark", id) then Mark.Learn(id) end
        if S.Is("serpentSting", id) then
            W.NoteSting(now)
            Sting.Learn(id)
            if (S.inCombat or W.OOCPullWanted()) and WeaveOn() then W.UpdateTile(now) end
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        if not (Plain(a1) and a1 == "player" and Num(a3)) then return end
        if S.Is("volley", a3) then
            W.volleyGuid = Guid(a2)
            W.volleyUntil = ReadVolleyEnd(now)
            W.volleyBreak = true
            if W.lastShot then W.pausedShot = W.lastShot end
            if W.trip then
                W.trip = nil
                S.Note(m, "trip: ended by volley")
            end
            S.Note(m, "volley: channel start")
            if S.inCombat then W.UpdateTile(now) end
        elseif W.volleyUntil then
            W.volleyUntil, W.volleyGuid = nil, nil
            if S.inCombat then W.UpdateTile(now) end
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if not (Plain(a1) and a1 == "player" and (not Num(a3) or S.Is("volley", a3))) then return end
        local guid = Guid(a2)
        if guid and W.volleyGuid and guid ~= W.volleyGuid then return end
        if W.volleyUntil then
            W.volleyUntil, W.volleyGuid = nil, nil
            S.Note(m, "volley: channel stop")
            if S.inCombat then W.UpdateTile(now) end
        end
    elseif event == "PLAYER_DEAD" then
        W.ClearSting()
        if W.volleyUntil or W.trip then
            W.volleyUntil, W.volleyGuid, W.trip = nil, nil, nil
            if S.inCombat then W.UpdateTile(now) end
        elseif not S.inCombat and tile and tile.frame and tile.frame:IsShown() then
            W.UpdateTile(now)
        end
        P.Poll()
        SyncDriver()
    elseif event == "PLAYER_SWING" then
        if not (Plain(a1) and Plain(a2)) then return end
        if a2 == RANGED then
            local wasAutoMelee = W.autoMelee == true
            if not W.castSeen then MM.Spend(now, true) end
            W.AutoShot(now, "swing")
            if wasAutoMelee and S.inCombat then
                if WeaveOn() then W.UpdateTile(now) end
                BM.Update(now)
            end
        elseif a2 == MAIN_HAND or a2 == OFF_HAND then
            W.counts.melee = W.counts.melee + 1
            W.fightMelee = (W.fightMelee or 0) + 1
            -- Raptor Strike goes with the main hand's next swing: only that hand sets its clock.
            if a2 == MAIN_HAND then W.meleeAt, W.meleeDur = now, type(a1) == "number" and a1 or nil end
            W.Melee(now)
            if W.trip then W.trip.swung = true end
        end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        S.CooldownEvent(a1, a2, a3, a4)
        W.Sweep()
        BM.SweepSpec()
    elseif event == "UNIT_PET" then
        P.Poll()
        SyncDriver()
    elseif event == "PLAYER_TARGET_CHANGED" then
        T.revision = (T.revision or 0) + 1
        T.pendingKey, T.pendingUntil = nil, nil
        W.SyncTargetSting(now)
        Mark.Target(now)
        Sting.Target(now)
        if W.trip then W.trip.switched = true end
        if S.inCombat and W.lastShot then W.switchedShot = W.lastShot end
        if S.inCombat then
            if S.Hinting("hunterTrack") then T.Unhint("target changed") end
            T.Check(true)
        end
        if not S.inCombat then
            Mark.Build()
            Sting.Build()
            Mark.Sync()
            T.Check()
            W.UpdateTile(now)
        end
        if H.TrackDungeon and H.TrackDungeon.state.picker and H.TrackDungeon.state.picker:IsShown() then
            local _, raw = T.CreatureKind()
            H.TrackDungeon.RefreshPicker(raw)
        end
        SyncDriver()
    elseif event == "MINIMAP_UPDATE_TRACKING" then
        T.revision = (T.revision or 0) + 1
        T.pendingKey, T.pendingUntil = nil, nil
        if S.Hinting("hunterTrack") or T.expires or not S.inCombat then
            T.Check()
        else
            T.Check(true)
        end
        if H.TrackDungeon and H.TrackDungeon.state.picker and H.TrackDungeon.state.picker:IsShown() then
            local _, raw = T.CreatureKind()
            H.TrackDungeon.RefreshPicker(raw)
        end
        SyncDriver()
    elseif event == "ENCOUNTER_START" then
        if H.TrackDungeon then H.TrackDungeon.OnEncounterStart(a1) end
    elseif event == "ENCOUNTER_END" then
        if H.TrackDungeon then H.TrackDungeon.OnEncounterEnd() end
    elseif event == "ZONE_CHANGED_NEW_AREA" or event == "LOADING_SCREEN_DISABLED" then
        if H.TrackDungeon then H.TrackDungeon.OnZone() end
        P.Poll()
        SyncDriver()
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" or event == "PLAYER_MOUNT_DISPLAY_CHANGED" then
        P.Poll()
        if not S.inCombat then W.UpdateTile(now) end
        SyncDriver()
    elseif event == "UPDATE_BINDINGS" then
        if S.Hinting("hunterTrack") then T.Check() end
        if ns.OptionsChanged then pcall(ns.OptionsChanged) end
    elseif event == "PLAYER_ENTERING_WORLD" then
        T.revision = (T.revision or 0) + 1
        if H.TrackDungeon then
            H.TrackDungeon.OnZone()
            local db = Db()
            if db and db.hunterTrack ~= false and db.hunterTrackDungeon ~= "cycle" then
                H.TrackDungeon.BuildPicker()
            end
        end
        T.BuildAspect()
        if PL.WantEvents() or PL.pending then PL.Build() end
        PL.Place()
        PL.SyncEvents()
        PL.Update()
        T.Check()
        P.Poll()
        SyncDriver()
    end
end

function m.OnOOCSync()
    if S.inCombat then return end
    P.Poll()
    SyncDriver()
end

function m.lines()
    local db = Db()
    if db and db.hunterWeaveCard and WeaveOn() then return true end
    return ns.DEV == true and S.Has("rapidKilling")
end

local lineEntryBuf = {}
function m.OnLine(_, now, event, text, identity, spellID, readable)
    if identity == false then return end
    if event == "PARTY_KILL" then
        if not H.killSeen then S.Probe(13, "?", "own kill seen; sting deaths unseen") end
        H.killSeen = true
        return
    end
    if event ~= "SWING_DAMAGE" and event ~= "SPELL_DAMAGE" then return end
    if event == "SPELL_DAMAGE" and spellID == nil and readable ~= nil and not S.Which(readable, MELEE_KEYS) then return end
    if W.trip then
        lineEntryBuf.at, lineEntryBuf.event, lineEntryBuf.text, lineEntryBuf.spellID = now, event, text, spellID
        W.TakeLine(W.trip, lineEntryBuf)
        return
    end
    local pend = W.pending
    if pend.at ~= now then pend.at, pend.n = now, 0 end
    local n = pend.n or 0
    if n < C.LINES then
        n = n + 1
        pend.n = n
        local e = pend.list[n]
        if e then e.at, e.event, e.text, e.spellID = now, event, text, spellID
        else pend.list[n] = { at = now, event = event, text = text, spellID = spellID } end
    end
end

function m.OnCombat(_, entering)
    local now = ns.Now()
    if entering then
        W.lastShot, W.trip, W.meleeAt, W.meleeDur, W.pausedShot, W.switchedShot = nil, nil, nil, nil, nil, nil
        W.changedAt, W.meleeSpecials, W.autoMelee = nil, 0, false
        W.pullRangeS, W.pullRangeH = nil, nil
        if W.stingByGuid then
            for g, at in pairs(W.stingByGuid) do
                if (now - at) >= C.STING_DUR then W.stingByGuid[g] = nil end
            end
        end
        if W.stingAt and (now - W.stingAt) >= C.STING_DUR then W.stingAt, W.stingGuid = nil, nil end
        W.volleyUntil, W.volleyGuid, W.volleyBreak = nil, nil, false
        if #W.gaps >= C.GAPS then W.off = {} end
        local okB, bow = pcall(_G.GetInventoryItemID, "player", 18)
        bow = okB and Plain(bow) and bow or nil
        if bow ~= W.bow then W.gaps, W.period, W.off, W.base, W.fastAt, W.hasteEnd, W.hasteFirst, W.hasteUnsure = {}, nil, {}, nil, nil, nil, nil, nil end
        W.bow = bow
        W.fightRangeAsked = false
        W.counts.rangePlain, W.counts.rangeOther = 0, 0
        W.fightMelee, W.fightGaps = 0, 0
        T.revision = (T.revision or 0) + 1
        Mark.Target(now)
        Sting.Target(now)
        P.SyncNoPetCombat(true)
        if Db().combatWarnings ~= false then P.Out(true) end
        PL.Update()
        T.UpdateAspect()
        T.Check()
        W.UpdateTile(now)
        BM.Update(now)
        MM.Update(now)
        SyncDriver()
        return
    end
    W.trip = nil
    W.meleeSpecials, W.autoMelee = 0, false
    W.ClearSting()
    W.volleyUntil, W.volleyGuid, W.volleyBreak = nil, nil, false
    T.UpdateAspect()
    if T.aspect and T.aspect.pending then T.BuildAspect() end
    PL.Update()
    if PL.pending or PL.WantEvents() then PL.Build() end
    PL.SyncEvents()
    if H.TrackDungeon and Db() and Db().hunterTrack ~= false and Db().hunterTrackDungeon ~= "cycle" then
        H.TrackDungeon.BuildPicker()
    end
    W.Probe14()
    if W.fightRangeAsked and W.counts.rangePlain == 0 then S.Probe(14, "no", "range unread") end
    W.fightMelee, W.fightGaps, W.fightRangeAsked = 0, 0, false
    if tile and tile.frame then
        W.UpdateTile(now)
    end
    BM.Update(now)
    MM.Update(now)
    W.UpdateTrapHint(false)
    if Mark.window then S.Visible(Mark.window, false) end
    Mark.state = nil
    if Sting.window then S.Visible(Sting.window, false) end
    Sting.state = nil
    T.Unhint()
    if Mark.pending or Mark.refilter then Mark.Build(); Mark.Refilter() end
    if Sting.pending or Sting.refilter then Sting.Build(); Sting.Refilter() end
    Mark.Sync()
    P.Poll()
    SyncDriver()
end

function m.OnProfile()
    Tile()
    if tile then
        local leftKey = (W.Mode() == "melee" and W.HasMeleeHawk()) and "summonHawk" or "autoShot"
        tile.leftKey = leftKey
        S.SetIcon(tile.left, leftKey)
        if tile.left.cooldown then
            if leftKey == "summonHawk" then
                tile.sweepL = S.Sweep(tile.left.cooldown, leftKey)
            else
                if tile.left.cooldown.Clear then pcall(tile.left.cooldown.Clear, tile.left.cooldown) end
                tile.sweepL = nil
            end
        end
        tile.rightKey = (W.Mode() == "melee" and S.Has("striderKick")) and "striderKick" or "raptorStrike"
        S.SetIcon(tile.right, tile.rightKey)
        if tile.trap then S.SetIcon(tile.trap, W.TrapSpell() or tile.trapKey) end
    end
    Mark.Build()
    Mark.Refilter()
    Sting.Build()
    Sting.Refilter()
    Mark.Sync()
    if PL.WantEvents() or PL.pending then PL.Build() end
    PL.Place()
    PL.RefreshFonts()
    PL.SyncEvents()
    if ns.Consumables and ns.Consumables.PlaceWarnHost then pcall(ns.Consumables.PlaceWarnHost) end
    P.Poll()
    local db = Db()
    if not S.Locked() and db and db.hunterTrack and S.Has("improvedTracking") then
        T.EnsureView()
    end
    if T.view then T.PlaceView(T.view) end
    T.revision = (T.revision or 0) + 1
    if BM.On() or BM.tile then
        local ht = BM.Tile()
        if ht then S.SetIcon(ht.left, "summonHawk"); S.SetIcon(ht.right, "arcaneShot") end
    end
    if MM.On() or MM.tile then
        local st2 = MM.Tile()
        if st2 then S.SetIcon(st2.left, "sniperShot"); S.SetIcon(st2.right, "aimedShot") end
    end
    local now = ns.Now()
    W.UpdateTile(now)
    BM.Update(now)
    MM.Update(now)
    W.Sweep()
    BM.SweepSpec()
    T.BuildAspect()
    T.PlaceAspect()
    T.UpdateAspect()
    if H.TrackDungeon and Db() and Db().hunterTrack ~= false and Db().hunterTrackDungeon ~= "cycle" then
        H.TrackDungeon.BuildPicker()
    end
    T.Check()
    SyncDriver()
end

-- ---------------------------------------------------------------------------------------------
-- /hc check: talents, the rhythm, the tile, the last trip, what can be read, PET LOW, Cat2, mark tag, Rapid Killing.
-- ---------------------------------------------------------------------------------------------
function m.State()
    local db = Db()
    if not db then return nil, "noSettings", {} end
    local weave, hawk, sniper = WeaveOn(), BM.On(), MM.On()
    local sting = (Sting.Wanted()) == true
    local mark = Mark.Wanted()
    local lw = S.Talent("loneWolf")
    local canPet = P.CanHave()
    local petOut = db.hunterPetOut == true and lw == true
    local noPet = db.hunterNoPet == true and lw == false and canPet == true
    local noPetUnread = db.hunterNoPet == true and (lw == nil or (lw == false and canPet == nil))
    local petLow = db.combatWarnings ~= false and db.hunterPetLow ~= false and lw ~= true and canPet == true
    local track = db.combatWarnings ~= false and db.hunterTrack == true and S.Has("improvedTracking")
    local aspect = db.hunterAspectWarn ~= false
    local function Flag(v) return v and "on" or "off" end
    local parts = {
        "weave=" .. Flag(weave),
        "hawk=" .. Flag(hawk),
        "sniper=" .. Flag(sniper),
        "sting=" .. Flag(sting),
        "petOut=" .. Flag(petOut),
        "noPet=" .. (noPetUnread and "?" or Flag(noPet)),
        "petLow=" .. Flag(petLow),
        "track=" .. Flag(track),
        "aspect=" .. Flag(aspect),
    }
    if weave or hawk or sniper or sting or mark or petOut or noPet or petLow or track or aspect then
        return true, nil, parts
    end
    if db.hunterNoPet and lw == nil then return nil, "unread:loneWolf", parts end
    if db.hunterNoPet and lw == false and canPet == nil then return nil, "unread:callPet", parts end
    local _, stWhy = Sting.Wanted()
    if stWhy and stWhy ~= "option:off" then return false, stWhy, parts end
    if db.hunterNoPet and lw == false and canPet == false then return false, "noSpell:callPet", parts end
    return false, stWhy or "option:off", parts
end

do
    local function Vis(f)
        if not f then return "-" end
        local okS, shown = pcall(f.IsShown, f)
        local okA, alpha = pcall(f.GetAlpha, f)
        if not (okS and Plain(shown)) then return "?" end
        if shown ~= true then return "F" end
        if okA and Plain(alpha) and type(alpha) == "number" then return alpha > 0 and "T" or "F" end
        return "T"
    end
    local function Sw(v) return v == nil and "-" or TF(v) end
    local function Coord(v) return type(v) == "number" and ("%.0f"):format(v) or "-" end
    local OPTS = { "hunterWeave", "hunterWeaveMode", "hunterWeaveWindow", "hunterWeaveCard", "hunterWeaveWarn", "hunterTrap",
        "hunterMark", "hunterMarkAlways", "hunterSting", "hunterPetOut", "hunterNoPet", "hunterPetLow", "hunterPetLowAt",
        "hunterAspectWarn", "hunterTrack", "hunterTrackDungeon", "hunterHawk", "hunterHawkRefresh", "hunterSniper" }
    local function Opts(add, db)
        local any = false
        for _, key in ipairs(OPTS) do
            local v, d = db[key], ns.DEFAULTS[key]
            if v ~= nil and v ~= d then
                any = true
                add("opt:" .. key .. "=" .. (type(v) == "number" and ("%.2f"):format(v) or tostring(v):sub(1, 12)))
            end
        end
        if not any then add("opts=default") end
    end
    local function TilePart(add, db, name, t, a)
        if not t then add(name .. "Built=F why=" .. (S.Kit() and "notBuilt" or "noKit")); return end
        add(("%sVis=%s plaque=%s/%s glow=%s/%s%s"):format(name, Vis(t.frame), tostring(t.word or "-"), tostring(t.kind or "-"),
            tostring(t.glowL or "none"), tostring(t.glowR or "none"), t.trap and ("/" .. tostring(t.glowT or "none")) or ""))
        add(("%sAnchor=%s,%s w=%s"):format(name, Coord(db[a.key .. "X"]), Coord(db[a.key .. "Y"]), Coord(t.width))
            .. (a.pending and " pending" or ""))
        local run = t.left and rawget(t.left, "hpRun")
        add(("%sFoot=%s marks=%s band=%s"):format(name, run and run:IsShown() and tostring(rawget(run, "hpTone") or "run") or "-",
            t.marks and tostring(t.marksOn or 0) .. "/" .. tostring(rawget(t.marks, "hpCount") or "?") or "-",
            t.band and TF(t.bandOn) or "-"))
    end
    local function Cat2Part()
        local wa, wk = S.Watch("aimedShot"), S.Watch("striderKick")
        local ad, kd = wa and wa.castDur, wk and wk.castDur
        local al, kl = S.CooldownLeft("aimedShot"), S.CooldownLeft("striderKick")
        if al or kl or ad or kd then
            return ("cat2=as:%s/%s,sk:%s/%s"):format(
                ad and tostring(ad) or "-", al and Short(al) or "-",
                kd and tostring(kd) or "-", kl and Short(kl) or "-")
        end
        return ("cat2=%d/%d"):format(C.AIMED_CD, C.KICK_CD)
    end
    local function CheckWeave(add, db, t)
        add(("talents ls=%s ep=%s sk=%s lw=%s it=%s rk=%s sh=%s ss=%s"):format(TF(S.Talent("laceratingStrikes")), TF(S.Talent("exposePrey")), TF(S.Talent("striderKick")),
            TF(S.Talent("loneWolf")), TF(S.Talent("improvedTracking")), TF(S.Talent("rapidKilling")),
            TF(S.Talent("summonHawk")), TF(S.Talent("sniperShot"))))
        local heard, missing = Hears("weave")
        local weaveOn, weaveWhy = WeaveWhy()
        add("weave=" .. tostring(db.hunterWeave) .. (weaveOn and "/on" or "/off") .. " mode=" .. W.Mode() .. "(" .. tostring(db.hunterWeaveMode) .. ")"
            .. " trap=" .. tostring(db.hunterTrap) .. (W.TrapOn() and "/on" or "/off") .. (heard and "" or (" no " .. missing)))
        add("weaveWhy=" .. weaveWhy .. " hide=" .. tostring(W.hideWhy or "-"))
        local period = W.Period()
        add(("takt=%s gaps=%d off=%d"):format(period and Short(period) or "no", #W.gaps, W.off and #W.off or 0))
        if W.fastAt then
            local base = W.base and W.base.period
            add(("haste=%ss %s base=%s"):format(Short(ns.Now() - W.fastAt), W.hasteEnd and "known" or "unseen",
                base and Short(base) or "no"))
        end
        local c = W.counts
        add(("shots cast=%d swing=%d melee=%d"):format(c.casts, c.ranged, c.melee))
        add(("meleeSwing=%s restart=%s"):format(W.meleeAt and W.meleeDur
            and ("%.1f/%.1f"):format(math.max(0, W.meleeAt + W.meleeDur - ns.Now()), W.meleeDur) or "none", S.SwingRestartText()))
        add(("fight gaps=%d melee=%d src=%s"):format(W.fightGaps or 0, W.fightMelee or 0, tostring(W.source or "-")))
        add((W.shown and ("tile=" .. tostring(W.state)) or ("tile=hidden last=" .. tostring(W.state)))
            .. " fresh=" .. TF(W.ShotFresh(ns.Now())) .. " why=" .. tostring(W.why or "-"))
        TilePart(add, db, "weave", t, anchor)
        if t then add(("right=%s sweep=%s trap=%s/%s"):format(tostring(t.rightKey), Sw(t.sweepR), tostring(t.trapKey),
            Sw(t.sweepT))) end
        local nowS = ns.Now()
        local stingLeft = W.stingAt and (C.STING_DUR - (nowS - W.stingAt)) or nil
        if stingLeft and stingLeft <= 0 then stingLeft = nil end
        local pRng = (W.pullRangeS == nil and "-" or TF(W.pullRangeS)) .. "/" .. (W.pullRangeH == nil and "-" or TF(W.pullRangeH))
        add(("meleeHawk=%s pullSting=%s left=%s/%s pRng=%s"):format(TF(W.HasMeleeHawk()),
            stingLeft and (Short(stingLeft) .. "s") or "-",
            tostring(t and t.leftKey or "-"), Sw(t and t.sweepL), pRng))
        add(("trapSpell=%s hint=%s"):format(tostring(W.TrapSpell() or "none"), tostring(W.trapWhy or "-")))
        local resets, how = W.Resets()
        add("reset=" .. (resets and "yes" or "no") .. "(" .. how .. ")")
        add("trip=" .. (W.last and Secs(W.last.delay, true) or "-") .. (W.last and (" lines=" .. W.last.lines) or ""))
        add(("card=%s"):format(db.hunterWeaveCard and "on" or "off why=option"))
        add(("range=%s plain=%d other=%d"):format(TF(W.range), c.rangePlain, c.rangeOther))
        local ranks = {}
        for _, key in ipairs(MELEE_KEYS) do
            if W.rank[key] then ranks[#ranks + 1] = key:sub(1, 2) .. "=" .. W.rank[key] end
        end
        add("ranks " .. (#ranks > 0 and table.concat(ranks, " ") or "-"))
        add(Cat2Part())
        local nowC = ns.Now()
        local vLeft = W.VolleyActive(nowC) and math.max(0, W.volleyUntil - nowC) or nil
        add(("volley=%s chEv=%s/%s"):format(vLeft and (Short(vLeft) .. "s") or "F",
            TF(S.registered.UNIT_SPELLCAST_CHANNEL_START == true),
            TF(S.registered.UNIT_SPELLCAST_CHANNEL_STOP == true)))
    end
    local function CheckPetAndTrack(add, db)
        add(("pet=%s read=%s can=%s(%s/%s)"):format(TF(P.exists), P.read, TF(P.CanHave()), TF(S.Knows("callPet")), TF(S.Knows("tameBeast"))))
        add(P.Why())
        add(PL.CheckPart() .. " petEv=" .. (PL.evReg and "T" or (PL.evPending and "pend" or "F")))
        add(("tracking=%s kind=%s key=%s"):format(T.read, T.ctype, T.KeyText() or "-"))
        add("track=" .. T.Why())
        local tView = T.view and (Vis(T.view.frame) .. "/" .. tostring(T.seen or "-")) or "-"
        local tLast = T.lastReason and (" last=" .. T.lastReason:sub(1, 32)
            .. "(" .. math.floor(math.max(0, ns.Now() - (T.lastAt or ns.Now()))) .. "s)") or ""
        add("view=" .. tView .. tLast)
        if H.TrackDungeon and H.TrackDungeon.CheckParts then H.TrackDungeon.CheckParts(add) end
        add("aspectWarn=" .. (db.hunterAspectWarn == false and "off" or tostring(T.aspect and T.aspect.why or "unbuilt"))
            .. " autoMelee=" .. TF(W.autoMelee == true))
        add("j2=" .. Mark.why .. (Mark.state and ("/" .. Mark.state) or "")
            .. " " .. Mark.chip.PosTag("pos"))
        add(("mark=%s always=%s vis=%s"):format(Mark.Wanted() and "on" or ("off why=" .. ((db.hunterMark == true and "noTalent:exposePrey")
            or "option")), TF(db.hunterMarkAlways == true), Vis(Mark.window)))
        local stOn, stWhy = Sting.Wanted()
        add(("sting=%s/%s why=%s vis=%s %s"):format(tostring(db.hunterSting or "auto"), stOn and (Sting.state or Sting.why) or "off",
            stWhy, Vis(Sting.window), Sting.chip.PosTag("pos")))
    end
    local function CheckSpecs(add, db)
        add(("bm=%s/%s hawks=%d state=%s mm=%s/%s ch=%d state=%s"):format(tostring(db.hunterHawk), BM.On() and "on" or "off",
            #BM.hawks, tostring(BM.state), tostring(db.hunterSniper), MM.On() and "on" or "off", MM.charges, tostring(MM.state)))
        local hOn, hWhy = BM.Why()
        add("hawk=" .. (hOn and "on" or "off") .. " why=" .. hWhy .. " last=" .. tostring(BM.why or "-"))
        if BM.tile then TilePart(add, db, "hawk", BM.tile, BM.anchor) end
        local sOn, sWhy = MM.Why()
        add("sniper=" .. (sOn and "on" or "off") .. " why=" .. sWhy .. " last=" .. tostring(MM.why or "-"))
        if MM.tile then TilePart(add, db, "sniper", MM.tile, MM.anchor) end
        add("j5=not built: trigger unseen")
        Opts(add, db)
    end
    function m.Check(_, add)
        local db = Db() or {}
        CheckWeave(add, db, tile)
        CheckPetAndTrack(add, db)
        CheckSpecs(add, db)
    end
end

-- ---------------------------------------------------------------------------------------------
-- The pages (Survival, Beast Mastery, Marksmanship).
-- ---------------------------------------------------------------------------------------------
do
    local function Sample(parent, guide)
        local K = S.Kit()
        if not K then return nil end
        local f = CreateFrame("Frame", nil, parent)
        local holder = CreateFrame("Frame", nil, f)
        holder:SetSize(C.W, C.H)
        holder:SetPoint("CENTER", f, "CENTER", 0, 0)
        local t = BuildTile(holder)
        if not t then return nil end
        for field, key in pairs({ [t.left] = "autoShot", [t.right] = "raptorStrike", [t.trap] = "immolationTrap" }) do
            local ok, texture = Call(C_Spell and C_Spell.GetSpellTexture, S.RANKS[key][1])
            if ok and texture then field.icon:SetTexture(texture) end
        end
        t.rightKey = "raptorStrike"
        t.trapKey = "immolationTrap"
        -- The guide places both reminders separately. In the strip the smaller MARK
        -- follows the trap and PET OUT balances them on the other side of WEAVE.
        local mark, pet
        if not guide then
            mark = S.SampleTags(f, { { "MARK", C.MARK_W - 21, "huntersMark" } })
            pet = S.SampleHint(f, "PET OUT", nil, "miss", 883)
        end
        local function Refresh()
            t.glowPrevK = nil
            Paint(t, SAMPLE, 0)
            local extra = t.trapGap + C.H
            if mark then
                local left = t.dockMode == "left"
                local near, far = left and "RIGHT" or "LEFT", left and "LEFT" or "RIGHT"
                local gap = math.max(12, S.GlowRoom(C.ICON, C.H))
                mark:ClearAllPoints()
                mark:SetPoint(near, t.trap, far, left and -gap or gap, 0)
                pet:ClearAllPoints()
                pet:SetPoint(far, holder, near, left and gap or -gap, 0)
                extra = gap + math.max(extra + mark:GetWidth(), pet:GetWidth())
            end
            f:SetSize(t.width + 2 * extra, C.H)
        end
        Refresh()
        f.tile, f.Refresh, f.mark, f.pet = t, Refresh, mark, pet
        return f
    end
    H.Sample = Sample

    local function HawkSample(parent)
        local f = CreateFrame("Frame", nil, parent)
        local holder = CreateFrame("Frame", nil, f)
        holder:SetSize(C.W, C.H)
        holder:SetPoint("LEFT", f, "LEFT", 0, 0)
        local t = BM.BuildSpecTile(holder, C.HAWK_MAX)
        if not t then return nil end
        for field, key in pairs({ [t.left] = "summonHawk", [t.right] = "arcaneShot" }) do
            local ok, tex = Call(C_Spell and C_Spell.GetSpellTexture, S.RANKS[key][1])
            if ok and Plain(tex) and tex then field.icon:SetTexture(tex) end
        end
        local function Refresh()
            t.glowPrevK = nil
            BM.PaintSpecTile(t, "HAWK", "twist", "left", true, true, 1, "run", 2.4, C.HAWK_DUR)
            f:SetSize(t.width, C.H)
        end
        Refresh()
        f.tile, f.Refresh = t, Refresh
        return f
    end

    local function SniperSample(parent)
        local f = CreateFrame("Frame", nil, parent)
        local holder = CreateFrame("Frame", nil, f)
        holder:SetSize(C.W, C.H)
        holder:SetPoint("LEFT", f, "LEFT", 0, 0)
        local t = BM.BuildSpecTile(holder, C.SNIPER_CHARGES)
        if not t then return nil end
        for field, key in pairs({ [t.left] = "sniperShot", [t.right] = "aimedShot" }) do
            local ok, tex = Call(C_Spell and C_Spell.GetSpellTexture, S.RANKS[key][1])
            if ok and Plain(tex) and tex then field.icon:SetTexture(tex) end
        end
        local function Refresh()
            t.glowPrevK = nil
            BM.PaintSpecTile(t, "SNIPER", "swing", "right", true, true, 2, "run", 6.5, C.SNIPER_DUR)
            f:SetSize(t.width, C.H)
        end
        Refresh()
        f.tile, f.Refresh = t, Refresh
        return f
    end

    function H.SpecKey()
        if WeaveOn() then return "hunter" end
        if BM.On() then return "hunterBM" end
        if MM.On() then return "hunterMM" end
        return "hunter"
    end

    function H.TileSample(parent)
        if WeaveOn() then return Sample(parent) end
        if BM.On() then return HawkSample(parent) end
        if MM.On() then return SniperSample(parent) end
        return Sample(parent)
    end

    -- What every hunter spec shares, on each of the three pages alike (Hunter's Mark, Serpent Sting, the pet with the
    -- aspect warning, Tracking): Mark.Wanted, Sting.Wanted, P and T ask no spec.
    local function BuildSharedSections(page, kit)
        local Lk = kit.L
        kit.Heading(page, Lk.HUNTER_SEC_MARK, 1130)
        kit.Needs(kit.ToggleRow(page, "hunterMark", Lk.HUNTER_MARK, Lk.HUNTER_MARK_TIP), "exposePrey")
        kit.ToggleRow(page, "hunterMarkAlways", Lk.HUNTER_MARK_ALWAYS, Lk.HUNTER_MARK_ALWAYS_TIP)
        kit.Heading(page, Lk.HUNTER_SEC_STING, 1978)
        kit.SegmentRow(page, "hunterSting", Lk.HUNTER_STING, Lk.HUNTER_STING_TIP, 180,
            { { "auto", Lk.HUNTER_AUTO }, { "on", Lk.HUNTER_ON }, { "off", Lk.HUNTER_OFF } })
        kit.Heading(page, Lk.HUNTER_SEC_PET, 883)
        kit.ToggleRow(page, "hunterPetLow", Lk.HUNTER_PET_LOW, Lk.HUNTER_PET_LOW_TIP)
        kit.SliderRow(page, "hunterPetLowAt", Lk.HUNTER_PET_LOW_AT, Lk.HUNTER_PET_LOW_AT_TIP,
            0.10, 0.50, 0.05, kit.Percent, true).dimBy = "hunterPetLow"
        kit.Needs(kit.ToggleRow(page, "hunterPetOut", Lk.HUNTER_PET_OUT, Lk.HUNTER_PET_OUT_TIP), "loneWolf")
        kit.ToggleRow(page, "hunterNoPet", Lk.HUNTER_NO_PET, Lk.HUNTER_NO_PET_TIP)
        kit.ToggleRow(page, "hunterAspectWarn", Lk.HUNTER_ASPECT_WARN, Lk.HUNTER_ASPECT_WARN_TIP)
        kit.Heading(page, Lk.HUNTER_SEC_TRACK, 19883)
        kit.Needs(kit.ToggleRow(page, "hunterTrack", Lk.HUNTER_TRACK, Lk.HUNTER_TRACK_TIP), "improvedTracking")
        kit.Needs(kit.KeybindRow(page, TRACK_BINDING, Lk.HUNTER_TRACK_KEY, Lk.HUNTER_TRACK_KEY_TIP), "improvedTracking")
        kit.Needs(kit.SegmentRow(page, "hunterTrackDungeon", Lk.HUNTER_TRACK_DUNGEON, Lk.HUNTER_TRACK_DUNGEON_TIP, 180,
            { { "picker", Lk.HUNTER_TRACK_PICKER }, { "cycle", Lk.HUNTER_TRACK_CYCLE } }), "improvedTracking")
    end
    H.BuildSharedSections = BuildSharedSections

    S.Page({
        key = "hunter", group = "hunter", name = L.HUNTER_PAGE, module = m, order = 50, icon = S.SPEC_ICON.hunter,
        sample = Sample, sub = L.HUNTER_PAGE_SUB, segW = 240,
        build = function(page, kit)
            local Lk = kit.L
            kit.Heading(page, Lk.HUNTER_SEC_SURVIVAL, 2973)
            kit.SegmentRow(page, "hunterWeave", Lk.HUNTER_WEAVE, Lk.HUNTER_WEAVE_TIP, 180,
                { { "auto", Lk.HUNTER_AUTO }, { "on", Lk.HUNTER_ON }, { "off", Lk.HUNTER_OFF } })
            kit.SegmentRow(page, "hunterWeaveMode", Lk.HUNTER_WEAVE_MODE, Lk.HUNTER_WEAVE_MODE_TIP, 210,
                { { "auto", Lk.HUNTER_AUTO }, { "normal", Lk.HUNTER_MODE_NORMAL }, { "melee", Lk.HUNTER_MODE_MELEE } })
            kit.SliderRow(page, "hunterWeaveWindow", Lk.HUNTER_WINDOW, Lk.HUNTER_WINDOW_TIP, 0.2, 1.5, 0.1, kit.Seconds, true)
            kit.ToggleRow(page, "hunterWeaveCard", Lk.HUNTER_CARD, Lk.HUNTER_CARD_TIP)
            kit.SliderRow(page, "hunterWeaveWarn", Lk.HUNTER_WARN, Lk.HUNTER_WARN_TIP, 0.5, 3, 0.1, kit.Seconds, true)
            kit.SegmentRow(page, "hunterTrap", Lk.HUNTER_TRAP, Lk.HUNTER_TRAP_TIP, 180,
                { { "auto", Lk.HUNTER_AUTO }, { "on", Lk.HUNTER_ON }, { "off", Lk.HUNTER_OFF } })
            BuildSharedSections(page, kit)
        end,
    })

    S.Page({
        key = "hunterBM", group = "hunter", name = L.HUNTER_PAGE_BM, module = m, order = 51, icon = S.SPEC_ICON.hunterBM,
        sample = HawkSample, sub = L.HUNTER_PAGE_SUB_BM,
        build = function(page, kit)
            local Lk = kit.L
            kit.Heading(page, Lk.HUNTER_SEC_HAWK, 1293241)
            kit.Needs(kit.SegmentRow(page, "hunterHawk", Lk.HUNTER_HAWK, Lk.HUNTER_HAWK_TIP, 180,
                { { "auto", Lk.HUNTER_AUTO }, { "on", Lk.HUNTER_ON }, { "off", Lk.HUNTER_OFF } }), "summonHawk")
            kit.SliderRow(page, "hunterHawkRefresh", Lk.HUNTER_HAWK_REFRESH, Lk.HUNTER_HAWK_REFRESH_TIP, 1, 8, 0.5, kit.Seconds, true)
            BuildSharedSections(page, kit)
        end,
    })

    S.Page({
        key = "hunterMM", group = "hunter", name = L.HUNTER_PAGE_MM, module = m, order = 52, icon = S.SPEC_ICON.hunterMM,
        sample = SniperSample, sub = L.HUNTER_PAGE_SUB_MM,
        build = function(page, kit)
            local Lk = kit.L
            kit.Heading(page, Lk.HUNTER_SEC_SNIPER, 1310687)
            kit.Needs(kit.SegmentRow(page, "hunterSniper", Lk.HUNTER_SNIPER, Lk.HUNTER_SNIPER_TIP, 180,
                { { "auto", Lk.HUNTER_AUTO }, { "on", Lk.HUNTER_ON }, { "off", Lk.HUNTER_OFF } }), "sniperShot")
            BuildSharedSections(page, kit)
        end,
    })
end
