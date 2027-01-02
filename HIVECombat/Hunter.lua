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

S.Text({
    HUNTER_PAGE = { "Survival", "Überleben" },
    HUNTER_SEC_SURVIVAL = { "Survival", "Überleben" },
    HUNTER_SEC_MARK = { "Hunter's Mark", "Mal des Jägers" },
    HUNTER_SEC_STING = { "Serpent Sting", "Schlangenbiss" },
    HUNTER_SEC_PET = { "Pet", "Begleiter" },
    HUNTER_SEC_TRACK = { "Tracking", "Aufspüren" },
    HUNTER_AUTO = { "Auto", "Auto" },
    HUNTER_ON = { "On", "An" },
    HUNTER_OFF = { "Off", "Aus" },
    HUNTER_WEAVE = { "Survival Tile", "Überleben-Kachel" },
    HUNTER_WEAVE_TIP = {
        "With Expose Prey alone, Auto shows your next shot. Choose On if you want to weave too.",
        "Mit Expose Prey allein zeigt Auto deinen nächsten Schuss. Wähl An, wenn du trotzdem weaven willst.",
    },
    HUNTER_TIMERS = { "Weave Display", "Weave-Ansicht" },
    HUNTER_TIMERS_3 = { "3 Icons", "3 Symbole" },
    HUNTER_TIMERS_4 = { "4 Icons", "4 Symbole" },
    HUNTER_TIMERS_COMPACT = { "Compact", "Kompakt" },
    HUNTER_TIMERS_TIP = {
        "3 Icons shows swing timing on Raptor Strike, 4 Icons adds Auto Shot seconds, Compact only the next move.",
        "3 Symbole zeigen den Schwung auf Raptorstoß, 4 Symbole dazu Auto-Shot-Sekunden, Kompakt nur den nächsten "
            .. "Schritt.",
    },
    HUNTER_WEAVE_MODE = { "Weave Style", "Weave-Modus" },
    HUNTER_WEAVE_MODE_TIP = {
        "Auto picks Melee if you've learned Strider Kick. In Normal, leave melee range in time for your next Auto Shot.",
        "Mit Strider Kick wählt Auto den Nahkampf. Im normalen Modus gehst du für den nächsten Auto Shot wieder auf Distanz.",
    },
    HUNTER_MODE_NORMAL = { "Normal", "Normal" },
    HUNTER_MODE_MELEE = { "Melee", "Nahkampf" },
    HUNTER_TRAP = { "Trap in Melee", "Falle im Nahkampf" },
    HUNTER_TRAP_TIP = {
        "TRAP when Immolation or Explosive Trap fits between swings. On shows it without the Survival Tile.",
        "TRAP, wenn Feuerbrand- oder Sprengfalle zwischen Schläge passt. Mit An auch ohne Überleben-Kachel.",
    },
    HUNTER_WINDOW = { "Time to Go In", "Zeit zum Reingehen" },
    HUNTER_WINDOW_TIP = {
        "How long WEAVE stays open after an Auto Shot. Shorter leaves more time to get back out.",
        "So lange bleibt WEAVE nach einem Auto Shot offen. Kürzer lässt mehr Puffer für den Rückweg.",
    },
    HUNTER_RAPTOR_CARD = { "Raptor Strike Damage", "Schaden von Raptorstoß" },
    HUNTER_RAPTOR_CARD_TIP = {
        "Damage card beside your target. With Weave Cards on, it joins that card.",
        "Schadenskarte neben deinem Ziel. Mit Weave-Karten steht der Treffer dort mit drauf.",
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
        "Picker opens a cursor bar with the right type marked. Cycle steps through this dungeon's types.",
        "Leiste öffnet eine Auswahl am Cursor mit markiertem Typ. Wechseln schaltet die Dungeon-Typen durch.",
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
    HUNTER_TILE = { "Survival Tile", "Überleben-Kachel" },
    HUNTER_PAGE_BM = { "Beast Mastery", "Tierherrschaft" },
    HUNTER_PAGE_MM = { "Marksmanship", "Treffsicherheit" },
    HUNTER_PAGE_SUB = { "Weaving, pet and tracking", "Weaven, Begleiter und Aufspüren" },
    HUNTER_PAGE_SUB_BM = { "Hawks, pet and tracking", "Falken, Begleiter und Aufspüren" },
    HUNTER_PAGE_SUB_MM = { "Sniper Shot, pet and tracking", "Scharfschützenschuss, Begleiter und Aufspüren" },
    HUNTER_SEC_HAWK = { "Summon Hawk", "Falke beschwören" },
    HUNTER_HAWK_TILE = { "Hawk Tile", "Falken-Kachel" },
    HUNTER_HAWK = { "Hawk Tile", "Falken-Kachel" },
    HUNTER_HAWK_TIP = {
        "HAWK overrides Arcane Shot on their shared cooldown when a hawk is missing or about to expire.",
        "HAWK geht vor Arkanem Schuss, wenn ein Falke fehlt oder der ältere bald ausläuft.",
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
        "Marks the 3 extra-range shots after Sniper Shot and their 10 s beside your next shot.",
        "Markiert die 3 Schüsse mit Extra-Reichweite (10 s) nach Scharfschützenschuss direkt an der Kachel.",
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
    -- The card (Specs.lua, S.CARD), and the shared measures (S.TILE; the fallbacks are the same values).
    W = S.CARD.W, H = S.CARD.H, ICON = S.CARD.W, PLATE_W = S.CARD.W,
    -- MARK / NO STING as chips: 18 high, the word 12; MARK_W / STING_W the least widths, the
    -- least while the client has no width for the word yet (NativeChip).
    MARK_W = 54, STING_W = 78, CHIP_GAP = 4, MARK_H = S.TILE.MARK_H, MARK_SIZE = S.TILE.MARK_SIZE,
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
-- The weave card's colours: "run" for a clean trip, the cards' one ember for a late one.
local UIK = ns.UI
local GREEN = UIK.SIGNAL.run.line
local EMBER = UIK.COLOR.cardEmber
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
S.WatchKnown("raptorStrike", "mongooseBite", "aimedShot", "arcaneShot", "multiShot", "summonHawk", "sniperShot", "immolationTrap", "explosiveTrap",
    "serpentSting", "callPet", "tameBeast")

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
local Db, Num = S.Db, S.Num
local function Guid(v) return Plain(v) and type(v) == "string" and v or nil end

-- Seconds as the client's language writes them: "+0.9 s", in German "+0,9 s".
local function Secs(v, signed)
    local text = (signed and "%+.1f s" or "%.1f s"):format(v)
    return (text:gsub("%.", L.NUMBER_DOT or ".", 1))
end
local function Short(v) return ((("%.1f"):format(v)):gsub("%.", L.NUMBER_DOT or ".", 1)) end
local TF = S.TF

-- ---------------------------------------------------------------------------------------------
-- The target: a living enemy, read plain or not at all (nil).
-- ---------------------------------------------------------------------------------------------
local TargetEnemy = S.TargetEnemy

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
        hunterWeaveView = "three",   -- the main-hand line on Raptor, a separate clock ("four") or the one card ("compact")
        hunterRaptorCard = true,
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
        PLAYER_SWING = true, SPELL_UPDATE_COOLDOWN = true, PLAYER_EQUIPMENT_CHANGED = true,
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
local function WeaveOn() return S.Active(m) and (WeaveWhy()) end
H.WeaveOn, H.WeaveWhy = WeaveOn, WeaveWhy

-- Ranged Survival has Expose Prey but no melee talent. Keep the Survival
-- anchor and its off switch, without enabling melee range or trap advice.
function H.TurretOn()
    local db = Db()
    return db and db.hunterWeave == "auto" and S.Has("exposePrey") and S.Talent("laceratingStrikes") == false
        and not S.Has("striderKick") and (not S.Has("summonHawk") or db.hunterHawk == "off")
        and (not S.Has("sniperShot") or db.hunterSniper == "off")
end

local journal = S.Journal(m)
local Say, Fail = journal.Say, journal.Fail
H.said = journal.said
-- ---------------------------------------------------------------------------------------------
-- The weave tile: the rhythm, the trips, the card.
-- ---------------------------------------------------------------------------------------------
local W = { gaps = {}, votes = {}, rank = {}, counts = { casts = 0, ranged = 0, melee = 0, rangePlain = 0, rangeOther = 0 },
    state = "SHOOT", pending = { at = nil, list = {} } }
H.W = W

-- Raptor Strike replaces a main hand swing. The queue is not a hit. Match a
-- successful cast to the player's own direct spell line in either order. The
-- line stays opaque: only the card renderer receives it.
do
    local R = {}
    local WINDOW = 0.035
    local color = UIK.ClassColor("HUNTER") or GREEN
    function W.RaptorWanted()
        return Db() and Db().hunterRaptorCard ~= false and ns.ClassDisplaysOn()
            and ns.ProcCardsOn() and S.Knows("raptorStrike") == true
    end
    local function WeaveSummary()
        return Db() and Db().hunterWeaveCard and WeaveOn() and ns.ClassDisplaysOn() and ns.ProcCardsOn()
    end
    local function Live()
        return S.inCombat and ns.specDigitsOn and not S.linesWhy and (W.RaptorWanted() or WeaveSummary())
    end
    function W.ResetRaptor(why)
        R.pending, R.line, R.previous, R.other, R.miss = nil, nil, nil, nil, nil
        if why then W.raptorResult = why end
    end
    local function Near(a, b) return a and math.abs(a - b) <= WINDOW end
    local function ShowHit(p)
        if not W.RaptorWanted() or not Live() or not p.proof or p.proof ~= ns.CaptureLogProof() then return "off" end
        local shown = S.Card({ title = "Raptor Strike", color = color, icon = S.SpellTexture(p.id),
            lines = { p.text }, anchor = p.anchor })
        return shown and "hit" or "hidden"
    end
    -- An uncertain delay by itself does not invalidate a confirmed strike.
    function W.ReturnHit(trip, now)
        local p = trip and trip.hit
        if not p then return end
        trip.hit = nil
        if not trip.switched and now - p.at <= C.TRIP_MAX then
            W.raptorResult = ShowHit(p)
            -- A delayed Auto Shot may still close this trip. Never repeat
            -- the hit on its card or compare protected amounts.
            if W.raptorResult == "hit" then table.remove(trip.lines, p.slot) end
        end
    end
    local function Finish(p)
        if R.pending ~= p then return end
        local hit = R.line
        local why
        if not Live() or not p.proof or p.proof ~= ns.CaptureLogProof() then why = "off"
        elseif not hit or not Near(hit.at, p.at) or hit.proof ~= p.proof then why = "no hit"
        elseif Near(R.previous, p.at) or Near(R.miss, p.at) then why = "ambiguous"
        elseif not hit.named and (Near(R.other, p.at) or not ns.spellMissLines) then why = "unconfirmed"
        elseif Bool(C_Spell and C_Spell.IsCurrentSpell, p.id) then why = "queued"
        else
            local trip = p.trip
            p.trip, p.text = nil, hit.text
            if trip and trip == W.trip and not trip.switched and W.Period() and WeaveSummary()
                and not (W.changedAt and W.changedAt > trip.from) and #trip.lines < C.LINES then
                p.slot = #trip.lines + 1
                trip.lines[p.slot] = hit.text
                trip.hit, why = p, "weave"
            else why = ShowHit(p) end
        end
        W.ResetRaptor(why)
    end
    function W.RaptorCast(now, id)
        if not Live() then return end
        if not S.Is("raptorStrike", id) then
            R.other = now
            return
        end
        local trip = WeaveSummary() and W.trip or nil
        if not (trip or W.RaptorWanted()) then return end
        if R.pending then W.ResetRaptor("duplicate"); return end
        local p = { at = now, id = id, trip = trip, anchor = ns.CaptureMessageAnchor(), proof = ns.CaptureLogProof() }
        R.pending = p
        ns.After(WINDOW + 0.005, function() Finish(p) end)
    end
    function W.RaptorLine(now, event, text, spellID, readable)
        if event ~= "SPELL_DAMAGE" and event:sub(1, 12) ~= "SPELL_MISSED" then return end
        if not Live() then return end
        local id = spellID or readable
        if id and not S.Is("raptorStrike", id) then return end
        if event ~= "SPELL_DAMAGE" then R.miss = now; return end
        R.previous = R.line and R.line.at
        R.line = { at = now, text = text, named = spellID ~= nil, proof = ns.CaptureLogProof() }
    end
end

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
        trip.hit = nil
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
        -- All Raptor amounts go through the same checks as a single hit.
        if melee == "raptorStrike" then return end
        if melee or (entry.spellID == nil and W.meleeCastAt == entry.at and W.raptorCastAt ~= entry.at) then
            trip.lines[#trip.lines + 1] = entry.text
        end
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
    if H.TurretOn() then return end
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
        W.ReturnHit(trip, now)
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

-- Raptor Strike can be queued on the way in. Ask for the actual swing ranges first. An unavailable
-- swing check says nothing; the spell is still a fallback. No change to the game's range listeners.
function W.InRange(preEnemy, hasPreEnemy)
    local enemy = preEnemy
    if not hasPreEnemy then enemy = TargetEnemy() end
    W.shotRange, W.rangeVia = nil, "none"
    if enemy ~= true then return nil end
    local api = _G.C_SwingTimer and _G.C_SwingTimer.IsTargetWithinSwingRange
    local v = Bool(api, MAIN_HAND)
    W.shotRange = Bool(api, RANGED)
    if v ~= nil then
        W.rangeVia = "swing"
    elseif W.shotRange == true then
        W.rangeVia, v = "ranged", false
    else
        W.rangeVia, v = "raptor", S.InRange("raptorStrike")
    end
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

-- Whether the card has a field for the trap: as set, and in the hunter's own once one is learned.
function W.TrapField(preview)
    local v = Db().hunterTrap
    return v ~= "off" and v ~= false and (W.TrapSpell() ~= nil or preview == true and not (WeaveOn() or H.TurretOn()))
end

function W.TrapReady()
    if not W.TrapOn() then return false, nil end
    local key = W.TrapSpell()
    if not key then return false, nil end
    return S.Castable(key) == true, key
end
H.TrapReady = W.TrapReady

do
    -- Keep the next second free for a shot we know is coming back. Shared
    -- shots start the same watch. A bare cooldown swipe has no readable end.
    local function ShotBlocks(key, now)
        if S.Knows(key) ~= true or (key == "aimedShot" and S.Moving(key)) then return false end
        local ready = S.Ready(key)
        if ready == "cooling" then
            local left = S.CooldownLeft(key, now, ready)
            return left ~= nil and left <= 1
        end
        return ready ~= "ready" or S.Usable(key) ~= false
    end

    local function MeleeSwingLeft(now)
        if not (W.meleeAt and W.meleeDur) then return 0 end
        return math.max(0, W.meleeAt + W.meleeDur - now)
    end

    local SOON_KEYS = { "striderKick", "raptorStrike", "mongooseBite" }
    local function MeleeSoon(now, useKick, budget)
        local bestKey, bestLeft
        local swingLeft = MeleeSwingLeft(now)
        for _, key in ipairs(SOON_KEYS) do
            if (key ~= "striderKick" or useKick) and (key ~= "mongooseBite" or W.MongooseOpen()) then
                local left = S.CooldownLeft(key, now)
                if left then
                    local wait = key == "raptorStrike" and math.max(left, swingLeft) or left
                    if wait <= C.STAY_SOON and (not budget or wait < budget) and (not bestLeft or wait < bestLeft) then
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

    -- The two clocks never wait for the other action. A ranged swing gives the first interval even before there
    -- have been enough undelayed Auto Shots to measure a rhythm. Never feed an estimate back into the trip log.
    function W.Clocks(now, d, nextAt, period)
        d.handLeft, d.shotLeft, d.shotDur, d.budget = nil, nil, nil, nil
        if W.VolleyActive(now) then return end
        local left = MeleeSwingLeft(now)
        if left > 0 then d.handLeft = left end
        local freshCast = W.lastShot and W.pausedShot ~= W.lastShot
        -- A ranged swing is still a clock if the cast callback was absent. Only
        -- confirmed shots participate in the calibrated rhythm and delay cards.
        if W.rangedAt and W.rangedDur and (not W.lastShot or W.rangedAt >= W.lastShot - C.AUTO_DEBOUNCE)
            and (not W.pausedShot or W.rangedAt > W.pausedShot + C.AUTO_DEBOUNCE)
            and (not W.changedAt or W.rangedAt >= W.changedAt) then
            local start = W.rangedAt
            if W.trip and ResetsBool() then start = math.max(start, W.trip.last) end
            nextAt, period = start + W.rangedDur, W.rangedDur
        elseif not freshCast then return end
        if nextAt then
            d.budget = math.max(0, nextAt - now)
            if d.budget > 0 then d.shotLeft, d.shotDur = d.budget, period end
        end
    end

    -- A button to press now: its word and its picture, lit and framed.
    local function Press(d, state, spell, why)
        d.state, d.spell, d.glow, d.seconds, d.why = state, spell, true, nil, why
    end
    local function Stay(d, spell, why)
        d.state, d.spell, d.lit, d.seconds, d.why = "STAY", spell, false, nil, why
    end

    -- Ranged Survival follows the two shots it knows. Keep the next Auto
    -- Shot visible while the player decides whether to stop for Aimed Shot.
    function W.Ranged(now, enemy)
        local d = W.rangedDec or {}
        W.rangedDec = d
        d.state, d.spell, d.glow, d.why = "SHOOT", "autoShot", false, "turret:wait"
        d.lit = enemy == true
        W.Clocks(now, d, W.NextShot(now), W.Period())
        if enemy ~= true then d.why = "turret:noEnemy"
        elseif W.VolleyActive(now) or S.CastRemaining(now) > 0 then d.why = "turret:casting"
        elseif S.Knows("arcaneShot") and S.Castable("arcaneShot") and not S.Far("arcaneShot") then
            Press(d, "ARCANE", "arcaneShot", "turret:arcane")
        elseif S.Knows("aimedShot") and S.Castable("aimedShot") and not S.Far("aimedShot") and not S.Moving("aimedShot") then
            Press(d, "AIMED", "aimedShot", "turret:aimed")
        end
        return d
    end

    -- What the card shows now: the word, the spell whose picture stands under it, and on Auto Shot's the seconds to the next shot.
    function W.Decide(now, preEnemy, hasPreEnemy)
        local db = Db()
        local enemy = preEnemy
        if not hasPreEnemy then enemy = TargetEnemy() end
        if H.TurretOn() then return W.Ranged(now, enemy) end
        local range
        if S.inCombat or W.OOCPullWanted() then range = W.InRange(enemy, true) end
        W.range = range
        -- Two specials can happen during a delayed weave. Only an observed return to
        -- shooting range cancels inferred melee. An explicit melee build keeps its opener.
        if W.autoMelee and W.shotRange == true and range == false and W.BuildMode() == "normal" then
            W.autoMelee, W.meleeSpecials = false, 0
        end
        local mode = W.Mode()
        local useKick = mode == "melee" and S.Has("striderKick")
        local rank = S.Rank("raptorStrike")
        local queued = S.inCombat and rank and Bool(C_Spell and C_Spell.IsCurrentSpell, rank)
        local raptor = not queued and S.Castable("raptorStrike")
        local kick = useKick and S.Castable("striderKick")
        local open = W.MongooseOpen()
        local mongoose = open and S.Ready("mongooseBite") == "ready"
        local hasHawk = W.HasMeleeHawk()
        local hawk = hasHawk and S.Castable("summonHawk") == true
        local meleeCore = queued or raptor or kick
        local instant = kick or mongoose
        local meleeLeft = MeleeSwingLeft(now)
        local trapReady, trapKey = W.TrapReady()
        local strike
        if mongoose then strike = "mongooseBite"
        elseif kick then strike = "striderKick"
        elseif raptor then strike = "raptorStrike"
        else strike = open and "mongooseBite" or (useKick and "striderKick" or "raptorStrike") end
        local nextAt = W.NextShot(now)
        local window = tonumber(db and db.hunterWeaveWindow) or 0.6
        local dueAt = nextAt
        local period = W.Period()
        if W.trip and not ResetsBool() and W.lastShot and period then dueAt = W.lastShot + period end
        if W.trip and W.trip.hit and now - W.trip.hit.at >= C.TRIP_PAUSE then W.ReturnHit(W.trip, now) end
        if W.trip and enemy ~= true and not dueAt and now - W.trip.last > C.TRIP_NO_RHYTHM then
            W.ReturnHit(W.trip, now)
            W.trip, W.pausedShot = nil, W.lastShot
            S.Note(m, "trip: ended without a shot, no rhythm")
        end
        if W.trip and period and now - W.TripDue(W.trip, period) > C.TRIP_PAUSE then
            W.ReturnHit(W.trip, now)
            W.trip, W.pausedShot = nil, W.lastShot
            S.Note(m, "trip: a pause, ended")
        end
        if W.trip and ((enemy ~= true and dueAt and now > dueAt + C.TRIP_LOST)
            or now - W.trip.from > C.TRIP_MAX) then
            W.ReturnHit(W.trip, now)
            W.trip, W.pausedShot = nil, W.lastShot
            S.Note(m, "trip: ended without a shot")
        end
        local trapInMelee = range == true and trapReady == true
        local d = W.dec
        if not d then d = {}; W.dec = d end
        d.spell, d.lit, d.glow = "autoShot", true, false
        W.Clocks(now, d, nextAt, period)
        d.seconds, d.period, d.state, d.why = d.shotLeft, d.shotDur, nil, nil
        d.queued, d.raptorReady, d.trapKey, d.trapReady = queued, queued or raptor, trapKey, trapReady
        -- An on-next-swing strike cannot land before the main hand. Never
        -- wait out the next known Auto Shot for a second melee hit.
        local fits = not d.budget or meleeLeft < d.budget
        local spent = d.budget == 0
        if W.VolleyActive(now) then
            d.state, d.why, d.seconds = "SHOOT", "volley", nil
        elseif S.CastRemaining(now) > 0 then
            d.state, d.why = "SHOOT", "casting"
        elseif mode == "melee" then
            if range == true then
                if mongoose or kick then
                    Press(d, "HIT", strike, "melee:ready")
                elseif hawk then
                    Press(d, "HAWK", "summonHawk", "melee:hawk")
                elseif raptor then
                    Press(d, "HIT", "raptorStrike", "melee:ready")
                elseif trapInMelee then
                    Press(d, "TRAP", trapKey, "melee:trap")
                elseif queued then
                    Stay(d, "raptorStrike", "melee:queued")
                else
                    -- No Auto Shot to go back to: the strike that comes up next, dimmed, with its cooldown.
                    local soon = MeleeSoon(now, useKick)
                    Stay(d, soon or strike, soon and ("melee:soon " .. soon) or "melee:cd")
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
                    Press(d, "STING", "serpentSting", "melee:pullSting")
                elseif pullHawk then
                    Press(d, "HAWK", "summonHawk", "melee:pullHawk")
                else
                    d.state = "SHOOT"
                    if hasHawk then d.seconds = nil end
                    d.why = range == false and "melee:range=F" or "melee:range=?"
                end
            end
        elseif W.trip then
            if range == true and spent then
                d.state, d.why = "BACK", "trip:shot due"
            elseif range == true and instant then
                Press(d, "HIT", strike, "trip:instant")
            elseif range == true and raptor and fits and meleeLeft <= C.STAY_SOON then
                Press(d, "HIT", "raptorStrike", W.trip.swung and "trip:raptor+swing" or "trip:swing due")
            elseif trapInMelee then
                Press(d, "TRAP", trapKey, "trip:trap")
            elseif range == true and queued and fits and meleeLeft <= C.STAY_SOON then
                Stay(d, "raptorStrike", "trip:queued")
            elseif range == true then
                local soon = MeleeSoon(now, useKick, d.budget)
                if soon then
                    d.state, d.why = "STAY", "trip:soon " .. soon
                else
                    d.state, d.why = "BACK", "trip:melee done"
                end
            elseif W.shotRange == true or (range == false and not d.shotLeft and now - W.trip.last >= (period or C.TRIP_NO_RHYTHM)) then
                -- Already out. The following shot still closes the trip for the delay card.
                d.state, d.why = "SHOOT", "trip:at range"
            else
                d.state = "BACK"
                d.why = range == false and "trip:range=F" or "trip:range=?"
            end
        elseif range == true and W.ShotFresh(now) and spent then
            d.state, d.why = "BACK", "inRange:shot due"
        elseif range == true and W.ShotFresh(now) and (instant or (raptor and fits)) then
            Press(d, "HIT", strike, "inRange+melee")
        elseif trapInMelee and W.ShotFresh(now) then
            Press(d, "TRAP", trapKey, "inRange+trap")
        elseif range == true and W.ShotFresh(now) and queued and fits then
            Stay(d, "raptorStrike", "inRange:queued")
        elseif range == true and W.ShotFresh(now) and not fits then
            d.state, d.why = "BACK", "inRange:slow hand"
        elseif W.lastShot and W.ShotFresh(now) and range ~= nil and enemy == true then
            if now - W.lastShot > window then d.why = "window over"
            elseif not meleeCore then d.why = "melee:cd"
            elseif not fits then d.why = "shot:slow hand"
            elseif ShotBlocks("aimedShot", now) then d.why = "shot:aimed"
            elseif ShotBlocks("arcaneShot", now) then d.why = "shot:arcane"
            else d.why = "window" end
            if d.why == "window" then d.state, d.glow = "WEAVE", true else d.state = "SHOOT" end
        else
            d.state = "SHOOT"
            d.why = not W.lastShot and "noShot" or (not W.ShotFresh(now) and "shot:stale") or (range == nil and "range?")
                or (enemy ~= true and "noEnemy") or "range=F"
        end
        return d
    end
end
H.Decide = W.Decide

-- ---------------------------------------------------------------------------------------------
-- Raptor on the left carries the main-hand rhythm at its foot. Auto Shot has the middle,
-- the fire trap the right. The detailed view gives each swing its own clock instead.
-- The compact view uses the same decision and keeps the single large icon.
local PLAQUE = { SHOOT = "wait", WEAVE = "twist", HIT = "twist", HAWK = "twist", STING = "twist", TRAP = "twist", STAY = "wait",
    ARCANE = "twist", AIMED = "twist",
    BACK = "swing", BITE = "twist" }

local function Clock(parent, point, icon)
    local f = S.Field(parent, S.CARD.FIELD, icon)
    f:SetWidth(S.CARD.PIC / 2)
    f:SetPoint(point, parent, point, 0, 0)
    if not S.CARD.ROW then f.hpCardW = S.CARD.W / 2 end
    S.FieldRun(f, "wait")
    S.FieldTime(f)
    S.SetTime(f, nil)
    return f
end

local function HandIcon(t)
    local ok, id = Call(_G.GetInventoryItemID, "player", 16)
    local tex = ok and Plain(id) and id and S.ItemTexture(id)
    t.hand.icon:SetTexture(tex or "Interface\\Icons\\INV_Sword_27")
end

local function BuildTile(parent)
    local K = S.Kit()
    if not K then return nil end
    local t = { parent = parent }
    S.CardOnly(t, { take = "left" })
    t.seconds = S.FieldTime(t.main)
    t.run = S.FieldRun(t.main, "wait")
    S.SetTime(t.main, nil)
    t.raptor, t.trap = S.CardThird(parent), S.CardThird(parent)
    t.ranged = S.CardThird(parent)
    S.CardSpell(t.ranged, "autoShot", false)
    S.FieldRun(t.ranged, "wait")
    S.FieldTime(t.ranged)
    S.FieldRun(t.raptor, "run")
    t.hand, t.auto = Clock(t.main, "BOTTOMLEFT"), Clock(t.main, "BOTTOMRIGHT", "autoShot")
    HandIcon(t)
    S.HeadPlates(t, parent, { "wait", "twist", "swing" })
    function t.Split(split)
        t.split = split
        t.shot = t.split and t.auto or t.main
        t.hand:SetShown(t.split)
        t.auto:SetShown(t.split)
        t.main.icon:SetShown(not t.split)
        if not t.split then S.SetTime(t.hand, nil); S.SetTime(t.auto, nil) end
        if t.split then S.SetTime(t.main, nil); S.SetRun(t.main, nil) end
        S.SetRun(t.raptor, nil)
    end
    function t.Lay()
        local db = Db() or {}
        t.view = db.hunterWeaveView or "three"
        t.turret = H.TurretOn()
        t.details = not t.turret and t.view ~= "compact"
        t.hasTrap = t.details and W.TrapField(t.preview)
        t.Split(t.details and t.view == "four")
        t.raptor:SetShown(t.details)
        t.trap:SetShown(t.hasTrap)
        t.ranged:Hide()
        local left = t.details and t.raptor or (t.turret and t.view ~= "compact" and t.ranged)
        t.width = S.CardRow(parent, t.card, left and { left } or {}, t.hasTrap and { t.trap } or {})
        -- Leave the unused space transparent when the trap is disabled or not learned yet.
        for _, blank in ipairs(parent.hpBlanks) do blank:Hide() end
        t.layKind = S.GlowKind()
        t.glowOn = nil
        if t.anchor then t.anchor.w = t.width end
        return t.width
    end
    t.Lay()
    return t
end
H.BuildTile = BuildTile

local function RunClock(field, left, period, tone)
    local active = left and left >= 0.1 and period and period > 0
    S.SetTime(field, active and left or nil)
    S.SetRun(field, active and (1 - left / period) or nil, tone)
end

local function FixedFields(t, d, center)
    local sample = d.sample
    S.CardSpell(t.raptor, "raptorStrike", not sample, true)
    S.Lit(t.raptor, d.raptorReady == true or sample and d.raptorReady ~= false)
    if t.hasTrap then
        S.CardSpell(t.trap, d.trapKey or sample and W.TrapSpell() or "immolationTrap", not sample, true)
        S.Lit(t.trap, d.trapReady == true)
        S.SetTime(t.trap, sample and not d.trapReady and 8.4 or nil)
    end
    local tone = d.state == "WEAVE" and "now" or (d.state == "BACK" and "run" or "wait")
    local shot = d.shotLeft
    local hand, period = sample and 0.7 or d.handLeft, sample and 2.8 or W.meleeDur
    if t.split then
        RunClock(t.hand, hand, period, "run")
        S.Lit(t.hand, sample or hand ~= nil or W.range == true)
        S.Lit(t.auto, sample or shot ~= nil or W.shotRange == true)
    else
        S.SetRun(t.raptor, hand and period and period > 0 and (1 - hand / period) or nil, "run")
        if center ~= "autoShot" then shot = nil end
    end
    RunClock(t.shot, shot, d.shotDur or d.period, tone)
    t.runTone = shot and tone or nil
end

-- Shows a decision on a tile; only what changed is touched.
local function Paint(t, d, now)
    local K = S.Kit()
    local kind = PLAQUE[d.state] or "wait"
    local word = d.state
    local glowKind, glowColor = S.GlowKind(), S.GlowColor()
    local db = Db()
    if t.view ~= (db.hunterWeaveView or "three") or (t.layKind ~= glowKind and not S.Locked()) then t.Lay() end
    if t.kind ~= kind then
        for k, p in pairs(t.plates) do p.plate:SetShown(k == kind) end
        t.kind, t.word = kind, nil
    end
    local p = t.plates[kind]
    local raptor = d.spell == "raptorStrike"
    local trap = d.state == "TRAP"
    -- A full melee build has no next shot during its opener and its instants.
    -- In a weave the shot never leaves its place, even on a missed global.
    local melee = W.Mode() == "melee"
    local split = t.details and t.view == "four" and not melee
    if t.split ~= split then t.Split(split) end
    local center = d.spell
    if t.details and (raptor or trap or not melee) then center = "autoShot" end
    -- In a weave both cooldowns and the shot clock keep their places.
    -- A reactive Bite gets the gold word without lighting up Auto Shot.
    local bite = t.details and not melee and d.spell == "mongooseBite" and d.state == "HIT"
    if bite then word = "BITE" end
    if t.word ~= word then
        p.text.hpFull = nil
        p.text:SetText(word)
        if K.FitPlaque then K.FitPlaque(p.text) end
        t.word = word
    end
    S.CardSpell(t.main, center, false)
    S.Lit(t.main, d.lit ~= false)
    if t.turret then
        local clock = center == "autoShot"
        t.ranged:SetShown(not clock and t.view ~= "compact" and d.shotLeft ~= nil)
        RunClock(t.ranged, not clock and d.shotLeft, d.shotDur, "wait")
        RunClock(t.main, clock and d.shotLeft, d.shotDur, "wait")
    elseif t.details then
        FixedFields(t, d, center)
    else
        local tone = d.state == "WEAVE" and "now" or (d.state == "BACK" and "run" or "wait")
        RunClock(t.main, d.seconds, d.period, tone)
        t.runTone = d.seconds and tone or nil
    end
    local which = t.details and (raptor and t.raptor or trap and t.trap) or t.main
    local glow = d.glow and not bite or false
    if t.glowOn ~= glow or t.glowKind ~= glowKind or t.glowColor ~= glowColor or t.focus ~= which then
        if t.focus and t.focus ~= which then t.focus.glow("none") end
        t.glow = glow and glowKind or "none"
        which.glow(t.glow, glowColor)
        t.glowOn, t.glowKind, t.glowColor, t.focus = glow, glowKind, glowColor, which
    end
    t.painted = now
end
H.Paint = Paint


local anchor = S.Anchor("hunterWeave", L.HUNTER_TILE, 0, -190, C.W, C.H)
anchor.module = m
anchor.enabled = function() return WeaveOn() or H.TurretOn() end
local tile, unlocked

local function Tile()
    if tile then return tile end
    local f = S.AnchorFrame(anchor)
    f:Hide()   -- unseen until it is built: a build that breaks off leaves no black field
    tile = BuildTile(f)
    if tile then
        tile.frame = f
        tile.anchor = anchor
        anchor.w = tile.width
        f:Hide()
    end
    return tile
end
H.Tile = Tile

-- The cooldown sweep of the picture: after a cast and a cooldown event.
function W.Sweep()
    if tile and tile.details and ns.ClassDisplaysEnabled() then
        S.CardSpell(tile.raptor)
        if tile.hasTrap then S.CardSpell(tile.trap) end
    end
end

local SAMPLE = { state = "WEAVE", spell = "autoShot", glow = true, seconds = 2.5, period = 2.6, shotLeft = 2.5, shotDur = 2.6, sample = true }
local SAMPLE_RANGED = { state = "ARCANE", spell = "arcaneShot", glow = true, shotLeft = 1.8, shotDur = 2.6, sample = true }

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

function W.UpdateTile(now, preEnemy, hasPreEnemy)
    local on = ns.ClassDisplaysOn() and anchor.enabled()
    local t = (on or tile) and Tile() or nil
    local heard, missing = Hears("weave")
    local show = on and S.inCombat and heard
    W.shown = show and true or false
    W.hideWhy = not on and "off" or (not S.inCombat and "ooc") or (not heard and ("noEvent:" .. tostring(missing))) or nil
    -- Ranged Survival and a hidden weave tile share the standalone trap.
    -- An enemy running in during a channel is no reason to interrupt it.
    if S.inCombat and (not show or t and t.turret) and W.TrapOn() then
        local busy = W.VolleyActive(now) and "volley" or S.CastRemaining(now) > 0 and "casting"
        local ready = not busy and W.TrapReady()
        local range = ready and W.InRange(preEnemy, hasPreEnemy) or nil
        W.range = range
        local trapWhy = busy or (not W.TrapSpell() and "noSpell") or (not ready and "cd")
            or (range ~= true and ("range=" .. TF(range))) or "shown"
        if trapWhy ~= W.trapWhy then
            W.trapWhy = trapWhy
            Say("trapHint", trapWhy)
        end
        W.UpdateTrapHint(ready and range == true)
    else
        W.UpdateTrapHint(false)
    end
    if show and t then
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
            if d.state ~= W.state or d.why ~= W.why then
                W.state, W.why = d.state, d.why
                Say("tile", d.state .. " " .. tostring(d.why))
            end
            Paint(t, d, now)
            if not t.frame:IsShown() then t.frame:Show() end
            return
        end
    end
    if not t then return end
    if unlocked and on then
        Paint(t, S.Example("hunter", t.turret and SAMPLE_RANGED or SAMPLE), now)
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
        if v == "off" then return false, "option:off" end
        if v == "on" then
            -- A saved switch belongs to the build that learned the shot.
            -- Leave a manual override available while the tree is unreadable.
            if not S.Has(key) and (S.Talent(key) == false or WeaveOn() or H.TurretOn()
                or S.Has("summonHawk") or S.Has("sniperShot")) then return false, "noTalent:" .. key end
            return true, "option:on"
        end
        if S.Has(key) then return true, "auto:" .. key end
        return false, "noTalent:" .. key
    end
    function BM.Why()
        local db = Db()
        if not db then return false, "noDb" end
        local on, why = SpecWhy(db.hunterHawk, "summonHawk")
        if on and db.hunterHawk ~= "on" and W.Mode() == "melee" and WeaveOn() then return false, "svMelee" end
        return on, why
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

    function H.NeedHawk(now)
        now = now or ns.Now()
        local keep = BM.Prune(now)
        local count = #keep
        local oldestLeft = count > 0 and math.max(0, keep[1] - now) or nil
        local db = Db()
        local refresh = tonumber(db and db.hunterHawkRefresh) or 6.0
        return count < C.HAWK_MAX or (oldestLeft ~= nil and oldestLeft <= refresh), count, oldestLeft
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
        local d = BM.dec
        if not d then d = {}; BM.dec = d end
        d.count, d.left, d.state, d.palette, d.spell, d.glow = count, oldestLeft, "WAIT", "wait", "summonHawk", false
        d.leftLit, d.rightLit = count > 0, false
        -- A melee build can explicitly keep the hawk counter. Leave the
        -- action to Survival until the player starts shooting again.
        if db and db.hunterHawk == "on" and W.Mode() == "melee" and WeaveOn() then
            if count > 0 then d.state, d.palette = "HAWK", "swing" end
            d.why = "svMelee"
            return d
        end
        local refresh = tonumber(db and db.hunterHawkRefresh) or 6.0
        local hawkReady = S.Knows("summonHawk") == true and S.Castable("summonHawk")
        local arcaneReady = S.Knows("arcaneShot") == true and S.Castable("arcaneShot") and not S.Far("arcaneShot")
        d.leftLit, d.rightLit = count > 0 or hawkReady, arcaneReady
        -- The last of the list (turret.apl.siml with hawks): while the other two share their cooldown.
        local aimedReady = S.Knows("aimedShot") == true and S.Castable("aimedShot") and not S.Far("aimedShot") and not S.Moving("aimedShot")
        local needHawk = count < C.HAWK_MAX or (oldestLeft ~= nil and oldestLeft <= refresh)
        -- Too far for the hawk, or for the shot: the next that reaches.
        needHawk = needHawk and not (hawkReady and S.Far("summonHawk"))
        if TargetEnemy() == false or W.VolleyActive(now) then
            d.why = W.VolleyActive(now) and "volley" or "noEnemy"
            return d
        end
        if needHawk then
            if hawkReady then d.state, d.palette, d.glow = "HAWK", "twist", true end
            if count < C.HAWK_MAX then
                d.why = hawkReady and ("hawks=" .. count) or ("hawks=" .. count .. " hawk:cd")
            else
                d.why = hawkReady and "refresh" or "refresh hawk:cd"
            end
        elseif arcaneReady then
            d.state, d.palette, d.spell, d.glow = "ARCANE", "twist", "arcaneShot", true
            d.why = count < C.HAWK_MAX and "hawk:range" or "hawks up"
        else
            d.why = S.Knows("arcaneShot") ~= true and "arcane:noSpell" or "arcane:cd"
        end
        if d.state == "WAIT" and aimedReady then
            d.state, d.palette, d.spell, d.glow = "AIMED", "twist", "aimedShot", true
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
        local sniperNear = sniperReady and not S.Far("sniperShot") and not S.Moving("sniperShot")
        local aimedNear = aimedReady and not S.Far("aimedShot") and not S.Moving("aimedShot")
        local arcaneNear = S.Knows("arcaneShot") == true and S.Castable("arcaneShot") and S.InRange("arcaneShot") ~= false
        local d = MM.dec
        if not d then d = {}; MM.dec = d end
        d.charges, d.left, d.state, d.palette, d.spell, d.glow = charges, left, "COOL", "wait", "sniperShot", false
        d.leftLit, d.rightLit = charges > 0 or sniperNear, aimedNear
        -- The next shot, Sniper Shot's window or not: Arcane Shot, Aimed Shot, and Sniper Shot, the least damage per second of
        -- casting, once neither is ready (turret.apl.siml). A target too far for them leaves it, whose range is longer.
        if TargetEnemy() == false or W.VolleyActive(now) then
            d.why = W.VolleyActive(now) and "volley" or "noEnemy"
            return d
        end
        if arcaneNear then
            d.state, d.palette, d.spell, d.glow, d.why = "ARCANE", "twist", "arcaneShot", true, "arcane:ready"
        elseif aimedNear then
            d.state, d.palette, d.spell, d.glow, d.why = "AIMED", "twist", "aimedShot", true, "aimed:ready"
        elseif sniperNear then
            d.state, d.palette, d.glow, d.why = "SNIPER", "twist", true, "sniper:ready"
        elseif (sniperReady or aimedReady) and S.Moving() then
            d.why = "moving"
        elseif sniperReady then
            d.why = "sniper:range=F"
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
        local hawk = pipCount == C.HAWK_MAX
        t.window, t.mate = hawk and "summonHawk" or "sniperShot", hawk and "arcaneShot" or "aimedShot"
        S.CardOnly(t, { own = { [t.window] = true }, keep = t.window, mate = t.mate })
        S.CardSides(t, t.window, t.mate)
        S.HeadPlates(t, parent, { "wait", "twist", "swing" })
        t.windowField = t.flankL or t.main
        t.marks = S.CardMarks(t.windowField, pipCount)
        t.marks.On(false)
        t.seconds = S.SetTime(t.windowField, nil)
        function t.Lay() return (S.CardLay(t)) end
        t.Lay()
        return t
    end

    -- The window keeps the left field, even when the next shot changes.
    function BM.PaintSpecTile(t, word, palette, spell, glow, count, seconds, sample, decision)
        local kind = palette or "wait"
        S.HeadSay(t, word, kind, spell)
        t.card.hpCools = sample and decision and decision.cools or nil
        t.marks.On(count ~= nil)
        t.marksOn = count
        t.marks:FillMarks(count or 0, "run")
        S.CardSpell(t.main, spell, false)
        -- Show the shared cooldown only once. The window's own time takes
        -- priority over a sweep on the same field.
        local right = S.CARD.ROW and t.card.hpMate.hpShown or t.mate
        local shared = t.window == "summonHawk" and right == "arcaneShot"
        S.SideSpells(t, t.window, right, not sample and not shared and seconds == nil, not sample)
        if t.flankL then
            S.Lit(t.flankL, sample or (decision and decision.leftLit) == true)
            S.Lit(t.flankR, sample and not (decision and decision.rests) or (decision and decision.rightLit) == true)
        end
        S.Lit(t.main, kind ~= "wait")
        S.CardRelay(t)
        S.GlowOn(t, glow)
        S.SetTime(t.windowField, seconds)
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
        f:Hide()
        BM.tile = BM.BuildSpecTile(f, C.HAWK_MAX)
        BM.anchor.specTile = BM.tile
        if BM.tile then
            BM.tile.frame, BM.tile.anchor = f, BM.anchor
            BM.anchor.w = BM.tile.width
            f:Hide()
        end
        return BM.tile
    end

    function MM.Tile()
        if MM.tile then return MM.tile end
        local f = S.AnchorFrame(MM.anchor)
        f:Hide()
        MM.tile = BM.BuildSpecTile(f, C.SNIPER_CHARGES)
        MM.anchor.specTile = MM.tile
        if MM.tile then
            MM.tile.frame, MM.tile.anchor = f, MM.anchor
            MM.anchor.w = MM.tile.width
            f:Hide()
        end
        return MM.tile
    end
    H.HawkTile, H.SniperTile = BM.Tile, MM.Tile

    function BM.SweepSpec()
        if not ns.ClassDisplaysEnabled() then return end
        if BM.tile then S.CardSpell(BM.tile.main) end
        if MM.tile then S.CardSpell(MM.tile.main) end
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
            -- The older hawk keeps ticking through the shared cooldown and the next shot.
            local count = (d.count > 0 or d.spell == "summonHawk") and d.count or nil
            BM.PaintSpecTile(t, d.state, d.palette, d.spell, d.glow, count, d.left, false, d)
            if not t.frame:IsShown() then t.frame:Show() end
            return
        end
        if not t then return end
        if BM.unlocked and on then
            local d = S.Example("hunterBM", S.WORDS.hunterBM[1])
            BM.PaintSpecTile(t, d.state, d.palette, d.spell, true, d.count, d.left, true, d)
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
            -- The timer and the remaining charges belong to Sniper Shot.
            BM.PaintSpecTile(t, d.state, d.palette, d.spell, d.glow, d.charges > 0 and d.charges or nil, d.left, false, d)
            if not t.frame:IsShown() then t.frame:Show() end
            return
        end
        if not t then return end
        if MM.unlocked and on then
            local d = S.Example("hunterMM", S.WORDS.hunterMM[3])
            BM.PaintSpecTile(t, d.state, d.palette, d.spell, true, d.count, d.left, true, d)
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
        local _, _, pvpPaused = markChip.Apply(Mark.Wanted(), live)
        SyncMarkFields()
        if pvpPaused then why = "pvp"
        elseif live then why = "armed" end
        markChip.armWhy = why
        if why ~= Mark.state then
            Mark.state = why
            if why == "armed" or why == "pvp" or why == "noboss" or why == "assist?" or why == "refresh" then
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
        local _, _, pvpPaused = stingChip.Apply((Sting.Wanted()) == true, live)
        SyncStingFields()
        if pvpPaused then why = "pvp"
        elseif live then why = "armed" end
        stingChip.armWhy = why
        if why ~= Sting.state then
            Sting.state = why
            if why == "armed" or why == "pvp" or why == "assist?" or why == "refresh" or why == "noSpell" then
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
        local inInst = S.InGroupInstance() == true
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
        local inInst = S.InGroupInstance() == true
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
        S.PlaceWarnStack()
        local top = S.WarnStackTop()
        local gap = (S.HINT and S.HINT.GAP) or 4
        PL.wrap:ClearAllPoints()
        if top then
            PL.wrap:SetScale(1)
            PL.wrap:SetPoint("BOTTOMLEFT", top, "TOPLEFT", 0, gap)
        else
            local hintA = S.HintAnchor() or S.anchors.specHint
            local host = hintA and S.AnchorFrame(hintA)
            local scale = (hintA and S.AnchorScale(hintA)) or ns.WarningScale()
            PL.wrap:SetScale(scale)
            if host then
                PL.wrap:SetPoint("BOTTOMLEFT", host, "TOPLEFT", 0, C.PET_LOW_Y)
            else
                PL.wrap:SetPoint("CENTER", UIParent, "CENTER", 343, -67 + C.PET_LOW_Y)
            end
        end
    end
    S.OnHintAnchorMove(PL.Place)

    function PL.RefreshFonts()
        if S.Locked() or not PL.notice then return end
        local UI = ns.UI
        local N = UI.NOTICE
        if not (N and ns.SetFont) then return end
        if PL.notice.text then pcall(ns.SetFont, PL.notice.text, N.WORD, "") end
        if PL.notice.sub then pcall(ns.SetFont, PL.notice.sub, N.SUB, "") end
        local w = PL.notice:NaturalWidth()
        PL.notice:SetWidth(w)
        if PL.wrap then PL.wrap:SetSize(w, N.H) end
    end

    ns.WatchBodyFonts(PL.RefreshFonts)

    function PL.Build()
        if PL.wrap or PL.failed then return end
        if S.Locked() then PL.pending = true; return end
        PL.pending = false
        local UI = ns.UI
        local ok, err = pcall(function()
            local stackRoot = S.WarnStackRoot()
            local wrap = CreateFrame("Frame", nil, stackRoot or UIParent, "DisableUntrustedLayoutScriptsTemplate")
            wrap:SetFrameStrata("MEDIUM")
            wrap:SetScale(stackRoot and 1 or ns.WarningScale())
            wrap:SetAlpha(0)
            wrap:Show()
            local n
            n = UI.Notice(wrap, { pop = false, urgent = true })
            local w = n:SetNotice("PET LOW", L.HUNTER_PET_LOW_SUB, "miss", S.SpellTexture and S.SpellTexture(136) or nil)
            n:SetWidth(w)
            n:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
            wrap:SetSize(w, UI.NOTICE.H)
            PL.wrap, PL.notice = wrap, n
            PL.Place()
        end)
        if not ok then
            PL.failed, PL.why = true, ns.ErrorText(err):sub(1, 24)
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
        S.PlaceWarnStack()
        if a.stacked then
            a.wrap:SetScale(1)
            S.RelinkWarnStack()
            return
        end
        local hintAnc = S.HintAnchor() or S.anchors.specHint
        local host = hintAnc and S.AnchorFrame(hintAnc)
        if not host then return end
        a.wrap:SetScale((hintAnc and S.AnchorScale(hintAnc)) or ns.WarningScale())
        a.wrap:ClearAllPoints()
        a.wrap:SetPoint("BOTTOMLEFT", host, "TOPLEFT", 0, C.ASPECT_Y)
    end
    S.OnHintAnchorMove(T.PlaceAspect)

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
            local stackRoot = S.WarnStackRoot()
            local pillH = UI.NOTICE.H
            local pillW = UI.NOTICE.MIN_W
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
                        local n = UI.Notice(b)
                        local nw = n:SetNotice(label, nil, "miss", S.SpellTexture and S.SpellTexture(id) or nil)
                        n:SetSize(nw, pillH)
                        n:SetPoint("TOPLEFT", useFlow and b or wrap, "TOPLEFT", 0, 0)
                        S.BindAuraMotion(b, n)
                        a.notices = a.notices or {}
                        a.notices[label] = n
                        return
                    end,
                })
            end
            if addGroup("Cheetah", 5118, "CHEETAH ON") == false then error("cheetah refused") end
            if addGroup("Pack", 13159, "PACK ON") == false then error("pack refused") end
            box:Show()
            a.wrap, a.box, a.stacked = wrap, box, useFlow == true
            if a.stacked then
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
            a.failed, a.why = true, ns.ErrorText(err):sub(1, 32)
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
        if a.stacked and not S.Locked() then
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
                ns.UI.Unsnap(key); ns.UI.Unsnap(icon)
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
    if not m.lines() or not ns.ClassDisplaysOn() or not ns.ProcCardsOn() then W.ResetRaptor("off") end
    if tile then tile.Lay() end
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

function W.ChannelChanged(now)
    if not S.inCombat then return end
    W.UpdateTile(now)
    BM.Update(now)
    MM.Update(now)
end

function m.OnEvent(_, event, a1, a2, a3, a4)
    local now = ns.Now()
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not (Plain(a1) and a1 == "player" and Num(a3)) then return end
        local id = a3
        if not S.Is("raptorStrike", id) then W.RaptorCast(now, id) end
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
            W.raptorCastAt = key == "raptorStrike" and now or nil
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
            if key == "raptorStrike" then W.RaptorCast(now, id) end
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
            W.meleeAt, W.meleeDur, W.rangedAt, W.rangedDur = nil, nil, nil, nil
            W.volleyGuid = Guid(a2)
            W.volleyUntil = ReadVolleyEnd(now)
            W.volleyBreak = true
            if W.lastShot then W.pausedShot = W.lastShot end
            if W.trip then
                W.ReturnHit(W.trip, now)
                W.trip = nil
                S.Note(m, "trip: ended by volley")
            end
            S.Note(m, "volley: channel start")
            W.ChannelChanged(now)
        elseif W.volleyUntil then
            W.volleyUntil, W.volleyGuid = nil, nil
            W.ChannelChanged(now)
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if not (Plain(a1) and a1 == "player" and (not Num(a3) or S.Is("volley", a3))) then return end
        local guid = Guid(a2)
        if guid and W.volleyGuid and guid ~= W.volleyGuid then return end
        if W.volleyUntil then
            W.volleyUntil, W.volleyGuid = nil, nil
            S.Note(m, "volley: channel stop")
            W.ChannelChanged(now)
        end
    elseif event == "PLAYER_DEAD" then
        W.ResetRaptor("dead")
        W.meleeAt, W.meleeDur, W.rangedAt, W.rangedDur, W.lastShot = nil, nil, nil, nil, nil
        W.ClearSting()
        if W.volleyUntil or W.trip then
            W.volleyUntil, W.volleyGuid, W.trip = nil, nil, nil
            if S.inCombat then W.UpdateTile(now) end
        elseif not S.inCombat and tile and tile.frame and tile.frame:IsShown() then
            W.UpdateTile(now)
        end
        P.Poll()
        SyncDriver()
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        if Num(a1) and a1 == 16 then
            W.meleeAt, W.meleeDur = nil, nil
            if tile then HandIcon(tile) end
        end
        if Num(a1) and a1 == 18 then
            W.ReturnHit(W.trip, now)
            W.rangedAt, W.rangedDur, W.lastShot, W.trip = nil, nil, nil, nil
            W.gaps, W.period, W.off, W.base, W.fastAt, W.hasteEnd, W.hasteFirst, W.hasteUnsure = {}, nil, {}, nil, nil, nil, nil, nil
        end
    elseif event == "PLAYER_SWING" then
        if not (Plain(a1) and Plain(a2)) then return end
        if a2 == RANGED then
            if Num(a1) and a1 > 0 and a1 <= 10 then W.rangedAt, W.rangedDur = now, a1 end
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
            if a2 == MAIN_HAND and Num(a1) and a1 > 0 and a1 <= 10 then W.meleeAt, W.meleeDur = now, a1 end
            W.Melee(now)
            if W.trip then W.trip.swung = true end
        end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        if S.CooldownEvent(a1, a2, a3, a4) == false then return end
        W.Sweep()
        BM.SweepSpec()
    elseif event == "UNIT_PET" then
        P.Poll()
        SyncDriver()
    elseif event == "PLAYER_TARGET_CHANGED" then
        T.revision = (T.revision or 0) + 1
        T.pendingKey, T.pendingUntil = nil, nil
        W.ResetRaptor()
        W.SyncTargetSting(now)
        Mark.Target(now)
        Sting.Target(now)
        if W.trip then W.trip.switched = true end
        if S.inCombat and W.lastShot then W.switchedShot = W.lastShot end
        if S.inCombat then
            if S.Hinting("hunterTrack") then T.Unhint("target changed") end
            T.Check(true)
            W.UpdateTile(now)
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
    if W.RaptorWanted() then return true end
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
    W.RaptorLine(now, event, text, spellID, readable)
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
    W.ResetRaptor(entering and "waiting" or nil)
    W.meleeCastAt, W.raptorCastAt = nil, nil
    local now = ns.Now()
    -- A pack can walk into a Volley already in progress, even between pulls.
    -- Keep its cast GUID and original end time until the channel actually ends.
    W.volleyBreak = W.VolleyActive(now)
    if entering then
        W.lastShot, W.trip, W.meleeAt, W.meleeDur, W.pausedShot, W.switchedShot = nil, nil, nil, nil, nil, nil
        W.rangedAt, W.rangedDur, W.shotRange, W.rangeVia = nil, nil, nil, nil
        W.changedAt, W.meleeSpecials, W.autoMelee = nil, 0, false
        W.pullRangeS, W.pullRangeH = nil, nil
        if W.stingByGuid then
            for g, at in pairs(W.stingByGuid) do
                if (now - at) >= C.STING_DUR then W.stingByGuid[g] = nil end
            end
        end
        if W.stingAt and (now - W.stingAt) >= C.STING_DUR then W.stingAt, W.stingGuid = nil, nil end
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
    -- A tile that is not drawn just now takes a new highlight's room at once too.
    for _, a in ipairs({ H.hawkAnchor, H.sniperAnchor }) do
        local t = a and a.specTile
        if t and t.Lay and t.layKind ~= S.GlowKind() and not S.Locked() then a.w = t.Lay() end
    end
    Tile()
    if tile then
        tile.Lay()
        S.SetIcon(tile.raptor, "raptorStrike")
        S.SetIcon(tile.ranged, "autoShot")
        S.SetIcon(tile.trap, W.TrapSpell() or "immolationTrap")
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
    if BM.On() then BM.Tile() end
    if MM.On() then MM.Tile() end
    -- A spell's picture and rank can come later than the tile.
    for _, t in pairs({ tile, BM.tile, MM.tile }) do
        if t.main.hpSpell then S.SetIcon(t.main, t.main.hpSpell) end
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
        "turret=" .. Flag(H.TurretOn()),
        "hawk=" .. Flag(hawk),
        "sniper=" .. Flag(sniper),
        "sting=" .. Flag(sting),
        "petOut=" .. Flag(petOut),
        "noPet=" .. (noPetUnread and "?" or Flag(noPet)),
        "petLow=" .. Flag(petLow),
        "track=" .. Flag(track),
        "aspect=" .. Flag(aspect),
    }
    if weave or H.TurretOn() or hawk or sniper or sting or mark or petOut or noPet or petLow or track or aspect then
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
    local function Coord(v) return type(v) == "number" and ("%.0f"):format(v) or "-" end
    local OPTS = { "hunterWeave", "hunterWeaveView", "hunterWeaveMode", "hunterWeaveWindow", "hunterWeaveCard", "hunterRaptorCard", "hunterWeaveWarn", "hunterTrap",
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
        add(("%sVis=%s plaque=%s/%s glow=%s"):format(name, Vis(t.frame), tostring(t.word or "-"), tostring(t.kind or "-"),
            tostring(t.glow or "none")))
        add(("%sAnchor=%s,%s w=%s"):format(name, Coord(db[a.key .. "X"]), Coord(db[a.key .. "Y"]), Coord(t.width))
            .. (a.pending and " pending" or ""))
        local run = rawget(t.details and t.shot or t.main, "hpRun")
        add(("%sSpell=%s foot=%s marks=%s"):format(name, tostring(t.main.hpSpell or "-"),
            run and run:IsShown() and tostring(rawget(run, "hpTone") or "run") or "-",
            t.marks and tostring(t.marksOn or "off") .. "/" .. tostring(rawget(t.marks, "hpCount") or "?") or "-"))
        if t.window then S.CheckSides(t, add) end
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
        local clock = H.TurretOn() and W.rangedDec or W.dec
        add(("timers=%s hand=%s shot=%s via=%s shoot=%s queued=%s"):format(t and t.view or "-",
            clock and clock.handLeft and Short(clock.handLeft) or "-", clock and clock.shotLeft and Short(clock.shotLeft) or "-",
            W.rangeVia or "-", TF(W.shotRange), TF(clock and clock.queued)))
        local nowS = ns.Now()
        local stingLeft = W.stingAt and (C.STING_DUR - (nowS - W.stingAt)) or nil
        if stingLeft and stingLeft <= 0 then stingLeft = nil end
        local pRng = (W.pullRangeS == nil and "-" or TF(W.pullRangeS)) .. "/" .. (W.pullRangeH == nil and "-" or TF(W.pullRangeH))
        add(("meleeHawk=%s pullSting=%s pRng=%s"):format(TF(W.HasMeleeHawk()), stingLeft and (Short(stingLeft) .. "s") or "-", pRng))
        add(("trapSpell=%s ready=%s hint=%s"):format(tostring(W.TrapSpell() or "none"), TF((W.TrapReady())),
            tostring(W.trapWhy or "-")))
        local resets, how = W.Resets()
        add("reset=" .. (resets and "yes" or "no") .. "(" .. how .. ")")
        add("trip=" .. (W.last and Secs(W.last.delay, true) or "-") .. (W.last and (" lines=" .. W.last.lines) or ""))
        add("raptor=" .. (W.RaptorWanted() and (W.raptorResult or "ready") or "off"))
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
    local function Sample(parent)
        local K = S.Kit()
        if not K then return nil end
        local f = CreateFrame("Frame", nil, parent)
        local holder = CreateFrame("Frame", nil, f)
        holder:SetSize(C.W, C.H)
        holder:SetPoint("CENTER", f, "CENTER", 0, 0)
        local t = BuildTile(holder)
        if not t then return nil end
        t.preview = true
        local said
        local function Refresh()
            t.Lay()
            local d = said and said.when() and said or t.turret and SAMPLE_RANGED or SAMPLE
            if d.unlessHawk then d.seconds = not W.HasMeleeHawk() and d.shotLeft or nil end
            Paint(t, d, 0)
            f:SetSize(t.width, C.H)
        end
        Refresh()
        f.tile, f.Refresh = t, Refresh
        function f.Say(d) said = d; Refresh() end
        return f
    end
    H.Sample = Sample

    local function SpecTile(charges, key, first, mine)
        return function(parent)
            return S.CardSample(parent, function(holder) return BM.BuildSpecTile(holder, charges) end, function(t, d)
                d = d or S.WORDS[key][first]
                BM.PaintSpecTile(t, d.state, d.palette, d.spell, true, d.count, d.left, true, d)
            end, C.W, C.H, mine)
        end
    end
    local HawkSample, SniperSample = SpecTile(C.HAWK_MAX, "hunterBM", 1, BM.On), SpecTile(C.SNIPER_CHARGES, "hunterMM", 3, MM.On)
    -- rests: the shot at the card's right is not ready.
    local function Shot(state, spell, count, left, en, de, rests, usual, cools)
        return { usual = usual, state = state, palette = "twist", spell = spell, count = count, left = left, rests = rests, cools = cools, en, de }
    end
    S.Words("hunterBM", {
        Shot("HAWK", "summonHawk", 1, 2.4, "Call another hawk. One is missing or about to leave.",
            "Ruf den nächsten Falken. Einer fehlt oder verschwindet gleich.", nil, true),
        Shot("ARCANE", "arcaneShot", 2, 9, "Arcane Shot is ready. Your older hawk's time runs beside it.",
            "Arkaner Schuss ist bereit. Daneben läuft die Zeit deines älteren Falken."),
        Shot("AIMED", "aimedShot", 2, 9, "Aimed Shot is ready.", "Gezielter Schuss ist bereit.", true, nil, "summonHawk"),
    }, BM.On)
    S.Words("hunterMM", {
        Shot("SNIPER", "sniperShot", nil, nil, "Sniper Shot is ready.", "Scharfschützenschuss ist bereit.", true, nil, "aimedShot"),
        Shot("ARCANE", "arcaneShot", 3, 8, "Arcane Shot is ready. Beside it: the time and shots left at Sniper range.",
            "Arkaner Schuss ist bereit. Daneben: Zeit und Schüsse, die mit Sniper-Reichweite bleiben.", nil, nil, "sniperShot"),
        Shot("AIMED", "aimedShot", 2, 6.5, "Aimed Shot is ready.", "Gezielter Schuss ist bereit.", nil, true, "sniperShot"),
    }, MM.On)
    -- Survival is played in three ways, each with its own words: going in between two shots, from range, or in melee.
    local function Way() return H.TurretOn() and "range" or W.Mode() == "melee" and "melee" or "weave" end
    local function When(way, trap)
        return function() return Way() == way and (not trap or W.TrapField(true)) end
    end
    local Weave, Range, Melee = When("weave"), When("range"), When("melee")
    local function Compact() return Db().hunterWeaveView == "compact" end
    -- Each a decision as W.Decide makes it. left: the time to the next shot, which runs on under every word; it is the card's
    -- own (seconds) while no button is due.
    local function At(left, d)
        d.sample, d.shotLeft, d.shotDur = true, left, 2.6
        if d.palette ~= "twist" or d.state == "WEAVE" then d.seconds, d.period = left, 2.6 end
        return d
    end
    -- The strike a melee build has most of.
    local function Strike(spell, kick)
        return { state = "HIT", palette = "twist", spell = spell, glow = true, sample = true, when = function() return Melee() and S.Has("striderKick") == kick end,
            "A strike is ready.", "Ein Schlag ist bereit." }
    end
    S.Words("hunter", {
        At(1.4, { state = "SHOOT", palette = "wait", spell = "autoShot", when = Weave,
            "Stay at range. The number counts down to your next Auto Shot.", "Bleib auf Abstand. Die Zahl läuft bis zu deinem nächsten Auto Shot." }),
        At(2.5, { usual = true, state = "WEAVE", palette = "twist", spell = "autoShot", glow = true, when = Weave,
            "Your shot is out. Run in now.", "Dein Schuss ist raus. Lauf jetzt rein." }),
        At(1.6, { state = "HIT", palette = "twist", spell = "raptorStrike", glow = true, when = Weave,
            "You're close enough. Hit with Raptor Strike.", "Du bist nah genug. Schlag mit Raptorstoß zu." }),
        -- The compact card has the Bite's picture and says HIT, the others keep the shot's and say BITE (Paint).
        At(1.6, { state = "HIT", palette = "twist", spell = "mongooseBite", glow = true, when = Weave,
            word = function() return Compact() and "HIT" or "BITE" end,
            "Mongoose Bite is ready. Use it before you run back out.", "Mungobiss ist bereit. Nutz ihn, bevor du wieder rausläufst." }),
        At(1.4, { state = "TRAP", palette = "twist", spell = "immolationTrap", glow = true, raptorReady = false, trapReady = true,
            when = When("weave", true), "No strike is ready. There's time to drop your trap.", "Kein Schlag ist bereit. Zeit, deine Falle zu legen." }),
        At(1.8, { state = "STAY", palette = "wait", spell = "autoShot", raptorReady = false, when = Weave,
            "Stay in. Your next strike is almost ready.", "Bleib dran. Dein nächster Schlag ist gleich bereit." }),
        At(0.9, { state = "BACK", palette = "swing", spell = "autoShot", raptorReady = false, when = Weave,
            "Get back out before the next Auto Shot.", "Lauf zurück, bevor der nächste Auto Shot kommt." }),
        At(1.4, { state = "SHOOT", palette = "wait", spell = "autoShot", when = Range,
            "Nothing else is ready. The number counts down to your next Auto Shot.",
            "Sonst ist nichts bereit. Die Zahl läuft bis zu deinem nächsten Auto Shot." }),
        At(1.8, { usual = true, state = "ARCANE", palette = "twist", spell = "arcaneShot", glow = true, when = function() return Range() and not Compact() end,
            "Arcane Shot is ready. Beside it: the time to your next Auto Shot.", "Arkaner Schuss ist bereit. Daneben: die Zeit bis zu deinem nächsten Auto Shot." }),
        At(1.8, { usual = true, state = "ARCANE", palette = "twist", spell = "arcaneShot", glow = true, when = function() return Range() and Compact() end,
            "Arcane Shot is ready.", "Arkaner Schuss ist bereit." }),   -- the compact card has nothing beside it
        At(2.2, { state = "AIMED", palette = "twist", spell = "aimedShot", glow = true, when = Range,
            "Aimed Shot is ready, and you're standing still.", "Gezielter Schuss ist bereit, und du stehst still." }),
        At(1.4, { state = "SHOOT", palette = "wait", spell = "autoShot", unlessHawk = true, when = Melee,
            "You're out of reach. Auto Shot goes on until you're back in.", "Du bist zu weit weg. Auto Shot läuft, bis du wieder dran bist." }),
        Strike("striderKick", true), Strike("raptorStrike", false),
        { state = "HAWK", palette = "twist", spell = "summonHawk", glow = true, sample = true,
            when = function() return Melee() and (not WeaveOn() or W.HasMeleeHawk()) end, "Your hawk is ready. Call it.",
            "Dein Falke ist bereit. Ruf ihn." },
        { state = "TRAP", palette = "twist", spell = "immolationTrap", glow = true, raptorReady = false, trapReady = true, sample = true,
            when = When("melee", true),
            "No strike is ready. Drop your trap.", "Kein Schlag ist bereit. Leg deine Falle." },
        { state = "STAY", palette = "wait", spell = "raptorStrike", lit = false, raptorReady = false, sample = true, when = Melee,
            "Everything is on cooldown. Stay on your target.", "Alles hat noch Abklingzeit. Bleib an deinem Ziel." },
        { state = "STING", palette = "twist", spell = "serpentSting", glow = true, sample = true, when = Melee,
            "Put Serpent Sting on your target before you run in.", "Setz Schlangenbiss auf dein Ziel, bevor du reinläufst." },
    }, function() return WeaveOn() or H.TurretOn() end)

    -- What every hunter spec shares, on each of the three pages alike (Hunter's Mark, Serpent Sting, the pet with the
    -- aspect warning, Tracking): Mark.Wanted, Sting.Wanted, P and T ask no spec.
    local function BuildSharedSections(page, kit, visible)
        local Lk = kit.L
        kit.Section(page, Lk.HUNTER_SEC_MARK, visible)
        kit.Needs(kit.ToggleRow(page, "hunterMark", Lk.HUNTER_MARK, Lk.HUNTER_MARK_TIP, nil, visible), "exposePrey")
        kit.ToggleRow(page, "hunterMarkAlways", Lk.HUNTER_MARK_ALWAYS, Lk.HUNTER_MARK_ALWAYS_TIP, nil, visible)
        kit.Section(page, Lk.HUNTER_SEC_STING, visible)
        kit.SegmentRow(page, "hunterSting", Lk.HUNTER_STING, Lk.HUNTER_STING_TIP, 180,
            { { "auto", Lk.HUNTER_AUTO }, { "on", Lk.HUNTER_ON }, { "off", Lk.HUNTER_OFF } }, false, nil, visible)
        kit.Section(page, Lk.HUNTER_SEC_PET, visible)
        kit.ToggleRow(page, "hunterPetLow", Lk.HUNTER_PET_LOW, Lk.HUNTER_PET_LOW_TIP, nil, visible)
        kit.SliderRow(page, "hunterPetLowAt", Lk.HUNTER_PET_LOW_AT, Lk.HUNTER_PET_LOW_AT_TIP,
            0.10, 0.50, 0.05, kit.Percent, true, nil, visible).dimBy = "hunterPetLow"
        kit.Needs(kit.ToggleRow(page, "hunterPetOut", Lk.HUNTER_PET_OUT, Lk.HUNTER_PET_OUT_TIP, nil, visible), "loneWolf")
        kit.ToggleRow(page, "hunterNoPet", Lk.HUNTER_NO_PET, Lk.HUNTER_NO_PET_TIP, nil, visible)
        kit.ToggleRow(page, "hunterAspectWarn", Lk.HUNTER_ASPECT_WARN, Lk.HUNTER_ASPECT_WARN_TIP, nil, visible)
        kit.Section(page, Lk.HUNTER_SEC_TRACK, visible)
        kit.Needs(kit.ToggleRow(page, "hunterTrack", Lk.HUNTER_TRACK, Lk.HUNTER_TRACK_TIP, nil, visible), "improvedTracking")
        kit.Needs(kit.KeybindRow(page, TRACK_BINDING, Lk.HUNTER_TRACK_KEY, Lk.HUNTER_TRACK_KEY_TIP, nil, visible), "improvedTracking")
        kit.Needs(kit.SegmentRow(page, "hunterTrackDungeon", Lk.HUNTER_TRACK_DUNGEON, Lk.HUNTER_TRACK_DUNGEON_TIP, 180,
            { { "picker", Lk.HUNTER_TRACK_PICKER }, { "cycle", Lk.HUNTER_TRACK_CYCLE } }, false, nil, visible), "improvedTracking")
    end
    H.BuildSharedSections = BuildSharedSections

    S.Page({
        key = "hunter", group = "hunter", name = L.HUNTER_PAGE, module = m, order = 50, icon = S.SPEC_ICON.hunter,
        sample = Sample, sub = L.HUNTER_PAGE_SUB, segW = 240,
        build = function(page, kit)
            local Lk = kit.L
            kit.Heading(page, Lk.HUNTER_SEC_SURVIVAL)
            kit.SegmentRow(page, "hunterWeave", Lk.HUNTER_WEAVE, Lk.HUNTER_WEAVE_TIP, 180,
                { { "auto", Lk.HUNTER_AUTO }, { "on", Lk.HUNTER_ON }, { "off", Lk.HUNTER_OFF } })
            kit.SegmentRow(page, "hunterWeaveView", Lk.HUNTER_TIMERS, Lk.HUNTER_TIMERS_TIP, 236,
                { { "three", Lk.HUNTER_TIMERS_3 }, { "four", Lk.HUNTER_TIMERS_4 }, { "compact", Lk.HUNTER_TIMERS_COMPACT } })
            kit.SegmentRow(page, "hunterWeaveMode", Lk.HUNTER_WEAVE_MODE, Lk.HUNTER_WEAVE_MODE_TIP, 210,
                { { "auto", Lk.HUNTER_AUTO }, { "normal", Lk.HUNTER_MODE_NORMAL }, { "melee", Lk.HUNTER_MODE_MELEE } })
            kit.SliderRow(page, "hunterWeaveWindow", Lk.HUNTER_WINDOW, Lk.HUNTER_WINDOW_TIP, 0.2, 1.5, 0.1, kit.Seconds, true)
            kit.ToggleRow(page, "hunterRaptorCard", Lk.HUNTER_RAPTOR_CARD, Lk.HUNTER_RAPTOR_CARD_TIP)
            kit.ToggleRow(page, "hunterWeaveCard", Lk.HUNTER_CARD, Lk.HUNTER_CARD_TIP)
            kit.SliderRow(page, "hunterWeaveWarn", Lk.HUNTER_WARN, Lk.HUNTER_WARN_TIP, 0.5, 3, 0.1, kit.Seconds, true)
            kit.SegmentRow(page, "hunterTrap", Lk.HUNTER_TRAP, Lk.HUNTER_TRAP_TIP, 180,
                { { "auto", Lk.HUNTER_AUTO }, { "on", Lk.HUNTER_ON }, { "off", Lk.HUNTER_OFF } })
        end,
    })

    S.Page({
        key = "hunterBM", group = "hunter", name = L.HUNTER_PAGE_BM, module = m, order = 51, icon = S.SPEC_ICON.hunterBM,
        sample = HawkSample, sub = L.HUNTER_PAGE_SUB_BM,
        build = function(page, kit)
            local Lk = kit.L
            kit.Heading(page, Lk.HUNTER_SEC_HAWK)
            kit.Needs(kit.SegmentRow(page, "hunterHawk", Lk.HUNTER_HAWK, Lk.HUNTER_HAWK_TIP, 180,
                { { "auto", Lk.HUNTER_AUTO }, { "on", Lk.HUNTER_ON }, { "off", Lk.HUNTER_OFF } }), "summonHawk")
            kit.SliderRow(page, "hunterHawkRefresh", Lk.HUNTER_HAWK_REFRESH, Lk.HUNTER_HAWK_REFRESH_TIP, 1, 8, 0.5, kit.Seconds, true)
        end,
    })

    S.Page({
        key = "hunterMM", group = "hunter", name = L.HUNTER_PAGE_MM, module = m, order = 52, icon = S.SPEC_ICON.hunterMM,
        sample = SniperSample, sub = L.HUNTER_PAGE_SUB_MM,
        build = function(page, kit)
            local Lk = kit.L
            kit.Heading(page, Lk.HUNTER_SEC_SNIPER)
            kit.Needs(kit.SegmentRow(page, "hunterSniper", Lk.HUNTER_SNIPER, Lk.HUNTER_SNIPER_TIP, 180,
                { { "auto", Lk.HUNTER_AUTO }, { "on", Lk.HUNTER_ON }, { "off", Lk.HUNTER_OFF } }), "sniperShot")
        end,
    })
end
