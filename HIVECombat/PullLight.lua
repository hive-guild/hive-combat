-- PullLight.lua: the pull light, a traffic light for the tank over the group's mana.
-- Its parts are in files of their own (Lua 5.1's limit of 200 locals per chunk):
-- the list PullLightList.lua, the card PullLightCard.lua, the options page
-- PullLightPage.lua; they share through PL.share at the end of this file.
--
-- What it shows: green PULL, yellow SLOW, red STOP. By default only healers count:
-- per strictness a healer turns it yellow and red; dead or offline is always red, out of group range yellow.
-- Optionally ("Include DPS mana", off by default) mana-using DPS count in groups up to ten: one low turns it
-- yellow, two low at once red. Drinking counts for nothing (a healer who starts a drink
-- as the tank pulls is normal in Classic). In a raid over ten only the healers count, always on Relaxed.
-- A tank has it on of their own accord, anyone else may.
--
-- How, without ever reading mana (Forever keeps every unit's mana secret, in a fight and out of it):
-- the game compares, the addon never does.
--   * UnitPowerPercent(unit, Mana, false, curve) with a step curve (1 under the share, 0 from it on; inputs
--     0..1) goes straight into a frame's SetAlpha (UnitDocumentation: SecretWhenCurveSecret; SetAlpha's
--     SecretArguments "AllowedWhenTainted", wow-ui-source forever 734f065, as Prot.lua's LOW MANA).
--   * Each state is a whole face of the light (housing, lamps, word), fully opaque. A yellow face lies over the
--     green one, a red over the yellow. One copy of a face per condition ("this healer under 30 %"), each behind
--     its own gate whose alpha the game sets: copies side by side make OR, gates inside each other make AND
--     (an alpha is multiplied down the frames), so "two damage dealers low" is a pair of gates. Opaque faces
--     drawn twice look exactly as once, so any number of conditions may hold at once.
--   * Out of range: UnitInRange's two secret answers (checked, in range) go to SetAlphaFromBoolean of two gates,
--     so that an unchecked range never turns it yellow.
--   * What can be read is read (wow-ui-source forever 734f065, SecretPredicates; Battle Buddy's HealerMana.lua):
--     a unit's existence, death, connection, power type and group role. Death and a lost connection switch red
--     themselves, and only for those does the addon know
--     the light was red: the card's sound hangs on them alone.
--   * The mana bars of the list are the game's: a StatusBar takes UnitPower and UnitPowerMax as they come
--     (SetMinMaxValues/SetValue, "AllowedWhenTainted", as CompactUnitFrame draws them).
-- Pulling on red ("RAN A RED"): the fight begins and an own spell or swing came just before it (a patrol that
-- runs into the tank is no pull). A card at the target, one copy per red condition behind the same gates as the
-- light's, opaque, so that the game shows it only where the light was red; the red lamp blinks.
--
-- Nothing secret is compared, added, kept or measured; SetShown never takes a secret. Frames are made out of a
-- fight only; in one the addon only sets alphas and shows or hides its own frames.
local _, ns = ...
if ns.legacyPresent or not ns.UI then return end
local S = ns.Specs
if not S then return end
local Plain = ns.Plain
local L = ns.L

local PL = { cards = 0 }   -- cards shown this session, for /hc check only (no points)
ns.PullLight = PL

-- Texts.
S.Text({
    PAGE_PULL = { "Pull Light", "Pull-Ampel" },
    PULL_SEC_LIGHT = { "Light", "Ampel" },
    PULL_SEC_GROUP = { "Your Group", "Deine Gruppe" },
    PULL_SEC_RED = { "Pull on Red", "Pull bei Rot" },
    PULL_MODE = { "Show for", "Zeigen für" },
    PULL_MODE_TIP = {
        "Auto is for tanks, Always for every role. Dungeons and raids only.",
        "Auto gilt für Tanks, Immer für jede Rolle. Nur in Dungeons und Raids.",
    },
    PULL_MODE_HINT = { "", "" },
    PULL_MODE_AUTO = { "Auto", "Auto" },
    PULL_MODE_ALWAYS = { "Always", "Immer" },
    PULL_STYLE = { "Style", "Stil" },
    PULL_STYLE_TIP = {
        "The list names your healers. Click one to change the role.",
        "Die Liste nennt deine Heiler. Ein Klick auf den Namen ändert die Rolle.",
    },
    PULL_STYLE_LIST = { "Light & List", "Ampel & Liste" },
    PULL_STYLE_LIGHT = { "Light Only", "Nur Ampel" },
    PULL_STYLE_DOT = { "Single Dot", "Nur Punkt" },
    PULL_SIZE_TIP = { "", "" },
    PULL_COMBAT = { "In Combat", "Im Kampf" },
    PULL_COMBAT_TIP = { "", "" },
    PULL_COMBAT_SHOW = { "Show", "Zeigen" },
    PULL_COMBAT_DIM = { "Dim", "Abdunkeln" },
    PULL_COMBAT_HIDE = { "Hide", "Ausblenden" },
    PULL_STRICT = { "Strictness", "Strenge" },
    PULL_STRICT_TIP = {
        "How much mana your group needs for green. Raids over 10 players always use Relaxed and healers only.",
        "So viel Mana braucht deine Gruppe für Grün. Ab 11 Spielern gilt immer Locker, und nur Heiler zählen.",
    },
    PULL_STRICT_HINT_RELAXED_H = { "Healer <40% yellow, <15% red", "Heiler <40 % gelb, <15 % rot" },
    PULL_STRICT_HINT_NORMAL_H = { "Healer <50% yellow, <30% red", "Heiler <50 % gelb, <30 % rot" },
    PULL_STRICT_HINT_STRICT_H = { "Healer <80% yellow, <50% red", "Heiler <80 % gelb, <50 % rot" },
    PULL_STRICT_HINT_RELAXED = { "Healer <40% yellow, <15% red · DPS <15% yellow", "Heiler <40 % gelb, <15 % rot · DPS <15 % gelb" },
    PULL_STRICT_HINT_NORMAL = { "Healer <50% yellow, <30% red · DPS <30% yellow, two <15% red",
        "Heiler <50 % gelb, <30 % rot · DPS <30 % gelb, zwei <15 % rot" },
    PULL_STRICT_HINT_STRICT = { "Healer <80% yellow, <50% red · DPS <50% yellow, two <25% red",
        "Heiler <80 % gelb, <50 % rot · DPS <50 % gelb, zwei <25 % rot" },
    PULL_STRICT_RELAXED = { "Relaxed", "Locker" },
    PULL_STRICT_NORMAL = { "Normal", "Normal" },
    PULL_STRICT_STRICT = { "Strict", "Streng" },
    PULL_DPS = { "Count DPS Mana", "DPS-Mana zählt mit" },
    PULL_DPS_TIP = {
        "Only in groups up to 10. One low DPS means yellow, two mean red from Normal up.",
        "Nur in Gruppen bis 10 Spieler. Ein DPS mit wenig Mana heißt Gelb, zwei heißen ab Normal Rot.",
    },
    PULL_RANGE = { "Healer Out of Range", "Heiler außer Reichweite" },
    PULL_RANGE_TIP = {
        "Yellow when a healer is more than about 40 yards away, in combat too. Doesn't check line of sight.",
        "Gelb, wenn ein Heiler mehr als rund 40 Meter weg ist, auch im Kampf. Sichtlinie prüft sie nicht.",
    },
    PULL_ROAST = { "Red Pull Card", "Strafzettel" },
    PULL_ROAST_TIP = {
        "Only for your own pulls. Patrols don't count.",
        "Nur für deine eigenen Pulls. Patrouillen zählen nicht.",
    },
    PULL_TRY = { "Preview", "Vorschau" },
    PULL_FLASH = { "Speed Camera", "Blitzer" },
    PULL_FLASH_TIP = {
        "The screen flashes white when you pull on red.",
        "Der Bildschirm blitzt weiß auf, wenn du bei Rot pullst.",
    },
    PULL_TRY_TIP = {
        "Plays every red pull card once, with the horn if it's on.",
        "Spielt alle Strafzettel einmal durch, mit Hupe, falls sie an ist.",
    },
    PULL_ROAST_HINT = { "A short remark when you pull on red", "Ein kurzer Spruch, wenn du bei Rot pullst" },
    PULL_ANCHOR = { "Pull Light", "Pull-Ampel" },
    PULL_MOVE_TIP = { "", "" },
    PULL_ROLE_TIP = {
        "Click changes the role: Healer, DPS or Auto. Saved for this player.",
        "Klick ändert die Rolle: Heiler, DPS oder Auto. Bleibt für diesen Spieler gespeichert.",
    },
    PULL_ROLE_HEALER = { "Healer", "Heiler" },
    PULL_ROLE_DPS = { "DPS", "DPS" },
    PULL_SRC_ROLE = { "Group Role", "Gruppenrolle" },
    PULL_SRC_MANUAL = { "Set by you", "Von dir gesetzt" },
    PULL_SRC_TALENT = { "From their talents", "Laut Talenten" },
    PULL_SRC_AURA = { "From their spec buff", "Laut Spec-Buff" },
    PULL_SRC_CAST = { "From their spells", "Laut Zaubern" },
    PULL_SRC_GUESS = { "Only healing class in the group", "Einzige Heilklasse in der Gruppe" },
    PULL_WHY_DEAD = { "%s is dead", "%s ist tot" },
    PULL_WHY_OFFLINE = { "%s is offline", "%s ist offline" },
    PULL_WHY_MANA = { "%s is low on mana", "%s hat wenig Mana" },
    PULL_WHY_DPS = { "Two DPS are low on mana", "Zwei DPS haben wenig Mana" },
    SEC_PULL_SOUND = { "Pull Light", "Pull-Ampel" },
    SND_PULL = { "Emergency Horn", "Notfallhupe" },
    SND_PULL_TIP = {
        "When you pull and a healer is dead or offline. Never for low mana alone.",
        "Wenn du pullst und ein Heiler tot oder offline ist. Nie nur wegen wenig Mana.",
    },
})

-- ---------------------------------------------------------------------------------------------
-- Measures, colours, levels.
-- ---------------------------------------------------------------------------------------------
local SHAPES = "Interface\\AddOns\\HIVECombat\\Media\\Shapes\\"
local HOUSING, DOT_HOUSING = SHAPES .. "housing", SHAPES .. "dot_housing"
local WELL, LENS, HALO, SPEC = SHAPES .. "well", SHAPES .. "lens", SHAPES .. "halo", SHAPES .. "spec"
-- The Signal design: the tokens of UI.lua, no palette of the light's own. A lamp and its edge
-- in the signal's line, its word in the signal's text: PULL runs (emerald), SLOW is amber ("only just": not
-- TWIST's gold, which means "press now"), STOP is ember. The tables are UI.SIGNAL's own: read, never written.
local INK, RULE, DIM = ns.UI.COLOR.ink, ns.UI.COLOR.rule, ns.UI.COLOR.dim
local STATE_COLOR = { green = ns.UI.SIGNAL.run.line, yellow = ns.UI.SIGNAL.amber.line, red = ns.UI.SIGNAL.miss.line }
local STATE_TEXT = { green = ns.UI.SIGNAL.run.text, yellow = ns.UI.SIGNAL.amber.text, red = ns.UI.SIGNAL.miss.text }
local WORDS = { green = "PULL", yellow = "SLOW", red = "STOP" }
-- The warning left of the light when a healer is out of range:
-- the compact banner (32 high, icon 24, head 12, name 14) in amber, centred on the yellow lamp, with the healer's class
-- spell icon and class-coloured name; as wide as its plain text, all copies one width.
local RANGE_WORD = "OUT OF RANGE"
local WARN_H, WARN_MIN, WARN_MAX = 32, 136, 220
-- The light's whole-unit look (no half pixel anywhere) and the fight's dim. Fields, not locals: the main
-- chunk stands near Lua 5.1's limit of 200 locals.
local LOOK = {
    EDGE_X = 2, EDGE_W = 3,                 -- the signal edge in the housing's left channel
    WORD = 13, DOT_WORD = 14,               -- the lamp words (14 does not fit the tall housing's 48 wide bay)
    DOT_CX = 16, DOT_WORD_X = 56,           -- the dot: its lamp's and its word's middles
    REASON = 12, ROLE_W = 72, ROLE_H = 16,  -- DEAD / SET ROLES under the light, two fixed rows
    SHADE = 0.60,                           -- ink over housing and unlit lenses in a fight
    LIST_DIM = 0.85,                        -- the list in a fight (text never under 0.85 but where chosen)
    SMALL_WELL = 4, SMALL_HALO = 6,         -- the card's mini light: lamps 8, bezel 12, bloom 14 (even, whole)
    BELOW = 36,                             -- a range banner under the light keeps clear of the two text rows
}
local HEAL_ICON = {
    PRIEST = { 2061, "Spell_Holy_FlashHeal" },
    DRUID = { 5185, "Spell_Nature_HealingTouch" },
    SHAMAN = { 331, "Spell_Nature_MagicImmunity" },
    PALADIN = { 635, "Spell_Holy_HolyBolt" },
}
local HEAL_ICON_FALLBACK = { 139, "Spell_Holy_Renew" }
local ORDER = { "red", "yellow", "green" }  -- the lamps from the top
local RANK = { green = 2, yellow = 10, red = 20 }   -- face levels over the light's own
local UNLIT = 0.22                          -- an unlit Fresnel lens: dark smoked glass in its bezel

-- The light (styles "list" and "light"): machined dark housing 48 x 100, three hooded Fresnel lamps, recessed word bay.
-- 48 wide so that the lenses' middle (24) and every ring around it (18, 24, 32) stand on whole units.
local LAMP, PAD, GAP = 18, 6, 7
local LIGHT_W, LIGHT_H = 48, 100
local LIGHT_CX, LIGHT_WORD_Y = 24, 88
-- The dot: machined dark housing 84 x 28, hooded Fresnel lamp on the left, divider groove, recessed word bay on the right.
local DOT_W, DOT_H, DOT_LAMP = 84, 28, 16
local WELL_GROW = 6                         -- machined circular bezel ring around each glass lens
local HALO_GROW = 14                        -- soft optical bloom around a lit lamp
-- The list beside it (PullLightList.lua keeps its own measures; these the light shares for its place).
-- rows 168 x 28, 2 apart, 6 in: three rows are the housing's 100.
local LIST_GAP, LIST_PAD, ROW_H, ROW_W, ROW_GAP = 6, 6, 28, 168, 2
local BLINK_STEP = 0.2                      -- the red lamp blinks this often (the card: PullLightCard.lua)

local LEVELS = {
    relaxed = { hy = 0.40, hr = 0.15, dy = 0.15 },
    normal = { hy = 0.50, hr = 0.30, dy = 0.30, dr = 0.15 },   -- yellow from 50 %
    strict = { hy = 0.80, hr = 0.50, dy = 0.50, dr = 0.25 },
}
PL.LEVELS = LEVELS
local MANA = 0                              -- Enum.PowerType.Mana
local NO_MANA = { WARRIOR = true, ROGUE = true, DEATHKNIGHT = true }
local HEAL_CLASSES = { PRIEST = true, DRUID = true, SHAMAN = true, PALADIN = true }
local TICK_SHOWN, TICK_HIDDEN, TICK_BLINK = 0.2, 1.0, 0.1

local function Db() return ns.db or {} end

local m = S.Module({
    key = "pull",
    -- Light only, normal and healers only by default (normal turns yellow under 50 % healer mana).
    defaults = { pullLight = "auto", pullStyle = "light", pullScale = 1, pullCombat = "dim", pullStrict = "normal",
        pullDps = false, pullRange = true, pullRoast = false, pullFlash = false },
    events = { UNIT_SPELLCAST_SUCCEEDED = true, PLAYER_SWING = true },
    WantsEvent = function() return PL.WantsCastEvents and PL.WantsCastEvents() or false end,
})
PL.module = m
S.Want(m.events)
-- On the Sounds page, under its own section of ALL CLASSES (Options.lua). The horn by default: the one sound of the
-- addon that is on from the start.
if ns.DEFAULTS.sndPull == nil then ns.DEFAULTS.sndPull = "own:Horn" end

-- At the screen's edge: at 300/150 it stood in the cards' corridor right of the
-- target's nameplate, under a Command card. A place moved by hand stays (Core.lua, layoutV2).
local anchor = S.Anchor("pullLight", L.PULL_ANCHOR, -460, 140, LIGHT_W, LIGHT_H)
anchor.module = m
anchor.scaleKey = "pullScale"
anchor.free = true   -- frames of the addon's own, none of the game's: placed at once, in a fight too
anchor.enabled = function() return Db().pullLight ~= "off" end

-- ---------------------------------------------------------------------------------------------
-- Reading what may be read.
-- ---------------------------------------------------------------------------------------------
local function Call(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end
-- A plain answer of the client's, or nil.
local function Read(fn, ...)
    local ok, v = Call(fn, ...)
    if ok and Plain(v) then return v end
    return nil
end

local function Locked() return S.Locked() end

local function InstanceKind()
    local ok, inside, kind = Call(_G.IsInInstance)
    if not (ok and Plain(inside) and Plain(kind)) then return nil end
    if inside == true and (kind == "party" or kind == "raid") then return kind end
    return nil
end

local function Grouped()
    return Read(_G.IsInGroup) == true
end

local function Raid()
    return Read(_G.IsInRaid) == true
end

-- The player tanks: their group role, or their class's own sign (Tanks.lua, Prot.lua). A sign seen out of a fight
-- holds for the rest of the instance (a bear drinks in caster form, a paladin's Righteous Fury runs out between
-- pulls); in a fight a stance or form proves nothing (a damage dealer's Shield Wall).
local tankSeen = false
local function RighteousFury()
    local name = S.Name and S.Name("righteousFury")
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    if not name or S.Locked() then return nil end
    local ok, aura = Call(get, "player", name, "HELPFUL")
    if not ok or not Plain(aura) then return nil end
    return aura ~= nil
end
local function Tanking()
    local role = Read(_G.UnitGroupRolesAssigned, "player")
    if role == "TANK" then return true end
    -- A role set in the group says it: a healer or damage dealer in bear form for a moment is
    -- no tank. Only without one do the class's signs count.
    if role == "HEALER" or role == "DAMAGER" then return false end
    if Raid() and Read(_G.GetPartyAssignment, "MAINTANK", "player") == true then return true end
    local class = ns.PlayerClass()
    local tk = ns.Tanks
    local sign
    if class == "WARRIOR" then
        if tk and tk.WarriorProfile and tk.WarriorProfile() == true then return true end
        sign = tk ~= nil and tk.DefensiveStance ~= nil and tk.DefensiveStance() == true
    elseif class == "PALADIN" then
        if ns.Prot and ns.Prot.Active and ns.Prot.Active() == true then return true end
        sign = RighteousFury() == true
    elseif class == "DRUID" then
        sign = tk ~= nil and tk.BearTanking ~= nil and tk.BearTanking() == true
    else
        return false
    end
    if sign and not S.Locked() then tankSeen = true end
    return tankSeen
end
PL.Tanking = Tanking

-- Whether the light is wanted now, and why not (for /hc check).
local unlocked = false
local function Wanted()
    local db = Db()
    local mode = db.pullLight
    if mode == "off" then return false, "off" end
    if unlocked then return true end
    if not Grouped() then return false, "no group" end
    if not InstanceKind() then return false, "not in an instance" end
    if mode == "always" then return true end
    if Tanking() then return true end
    return false, "not tanking"
end
PL.Wanted = Wanted

-- The share's step curve: 1 under it, 0 from it on (curves take 0..1; a curve is linear unless told).
local curves = {}
PL.curves = curves
local function Curve(share)
    if curves[share] ~= nil then return curves[share] or nil end
    local util = _G.C_CurveUtil
    local types = Enum and Enum.LuaCurveType
    if not (util and type(util.CreateCurve) == "function" and types and types.Step) then curves[share] = false; return nil end
    local ok, curve = pcall(util.CreateCurve)
    if not (ok and curve) then curves[share] = false; return nil end
    local set = pcall(curve.SetType, curve, types.Step) and pcall(curve.AddPoint, curve, 0, 1) and pcall(curve.AddPoint, curve, share, 0)
    curves[share] = set and curve or false
    return set and curve or nil
end

-- One look of the light (a tick, the fight's start): what a unit plainly is, asked once in it, not once per condition
-- (else a healer's red, yellow and range copies and the list each ask the same five things; with DPS
-- mana a ten-player group's pairs asked them up to eighteen times). Plain answers only; nothing is kept past the look.
-- One table, not eight locals: the file's main chunk stands near Lua 5.1's limit of 200 locals.
local seen = { look = 0, on = false, presentAt = {}, presentIs = {}, usableAt = {}, usableIs = {} }
function PL.BeginLook() seen.look, seen.on = seen.look + 1, true end
function PL.EndLook() seen.on = false end

local function RangeOf(unit)
    if seen.on and seen.rangeAt and seen.rangeAt[unit] == seen.look then
        return seen.rangeOk[unit], seen.rangeIn[unit], seen.rangeCh[unit]
    end
    local ok, inRange, checked = Call(_G.UnitInRange, unit)
    if seen.on then
        if not seen.rangeAt then seen.rangeAt, seen.rangeOk, seen.rangeIn, seen.rangeCh = {}, {}, {}, {} end
        seen.rangeAt[unit] = seen.look
        seen.rangeOk[unit] = ok
        seen.rangeIn[unit] = inRange
        seen.rangeCh[unit] = checked
    end
    return ok, inRange, checked
end
PL.RangeOf = RangeOf

-- What a unit is, as far as it reads plainly: here, alive, connected, on mana.
-- Here, connected and alive: enough for the range (a druid in travel form is far all the same).
local function Present(unit)
    if seen.on and seen.presentAt[unit] == seen.look then return seen.presentIs[unit] end
    local is = true
    if Read(_G.UnitExists, unit) ~= true then is = false
    elseif Read(_G.UnitIsConnected, unit) == false then is = false
    elseif Read(_G.UnitIsDeadOrGhost, unit) == true then is = false end
    if seen.on then seen.presentAt[unit], seen.presentIs[unit] = seen.look, is end
    return is
end

local function Usable(unit)
    if seen.on and seen.usableAt[unit] == seen.look then return seen.usableIs[unit] end
    local is = Present(unit)
    if is then
        -- A druid in an animal form shows rage or energy: its mana is not what the curve would see (untested
        -- for other players), so it stays out until it is a caster again.
        local power = Read(_G.UnitPowerType, unit)
        if power ~= nil and power ~= MANA then is = false end
    end
    if is then
        local max = Read(_G.UnitPowerMax, unit, MANA)
        if max ~= nil and (type(max) ~= "number" or max <= 0) then is = false end
    end
    if seen.on then seen.usableAt[unit], seen.usableIs[unit] = seen.look, is end
    return is
end

-- The game's answer whether a unit's mana is under a share: a value for SetAlpha, never looked at.
local function ManaUnder(unit, share)
    if not Usable(unit) then return 0 end
    local curve = Curve(share)
    if not curve then return 0 end
    local ok, value = Call(_G.UnitPowerPercent, unit, MANA, false, curve)
    -- Handed on as it came: not even compared with nil (an answer that is none fails SetAlpha, Gate shuts it).
    if not ok then return 0 end
    return value
end

-- A gate's alpha: a value the game gave (maybe secret), never read back.
local function Gate(frame, value)
    if not pcall(frame.SetAlpha, frame, value) then frame:SetAlpha(0) end
end

-- A gate from one of the game's yes/no answers (maybe secret): alpha yes or no.
local function GateBool(frame, value, yes, no)
    if Plain(value) then
        if value == true then frame:SetAlpha(yes) elseif value == false then frame:SetAlpha(no) else frame:SetAlpha(0) end
        return
    end
    if type(frame.SetAlphaFromBoolean) == "function" and pcall(frame.SetAlphaFromBoolean, frame, value, yes, no) then return end
    frame:SetAlpha(0)
end

-- ---------------------------------------------------------------------------------------------
-- The group: who counts, and as what. Out of a fight, or in one without making a frame.
-- ---------------------------------------------------------------------------------------------
local members = {}      -- { unit, name, full, class, role = "healer"|"dps", unknown, guessed, self }
PL.members = members

local function FullName(unit)
    local ok, name, realm = Call(_G.UnitName, unit)
    if not (ok and Plain(name) and type(name) == "string" and name ~= "") then return nil end
    if Plain(realm) and type(realm) == "string" and realm ~= "" then return name, name .. "-" .. realm end
    return name, name
end

local function Saved()
    local db = ns.db
    if not db then return {} end
    if type(db.pullRoles) ~= "table" then db.pullRoles = {} end
    return db.pullRoles
end

PL.PARTY_UNITS = { "player", "party1", "party2", "party3", "party4" }
PL.RAID_UNITS = {}
for i = 1, 40 do PL.RAID_UNITS[i] = "raid" .. i end
PL.unitsBuf = {}
PL.healerBuf = {}
PL.uiState = {}
PL.memberPool = {}
PL.condPool = {}
PL.candBuf = {}
PL.inferredBuf = {}
PL.activeKeysBuf = {}
PL.dpsBuf = {}
PL.takenBuf = {}
PL.warnsBuf = {}
PL.sigBuf = {}

local function Units()
    local list = PL.unitsBuf
    local count
    if Raid() then
        local n = Read(_G.GetNumGroupMembers) or 0
        count = math.min(type(n) == "number" and n or 0, 40)
        for i = 1, count do list[i] = PL.RAID_UNITS[i] end
    else
        local n = Read(_G.GetNumGroupMembers) or 0
        count = 1 + math.min(math.max((type(n) == "number" and n or 1) - 1, 0), 4)
        for i = 1, count do list[i] = PL.PARTY_UNITS[i] end
    end
    for i = count + 1, #list do list[i] = nil end
    return list
end

-- ---------------------------------------------------------------------------------------------
-- Role & healer detection without assigned Blizzard group roles:
--   1) Own healing/DPS talents read directly for player (C_Traits + S.Talent fallback).
--   2) Polite OOC talent inspection (NotifyInspect -> INSPECT_READY -> C_Traits) with SkillLine
--      matching, orderIndex sorting, GetTreeNodes/GetNodeInfo fallback when GetGroupCurrencyInfo
--      is empty, passive read-along of foreign inspects, and strict yield to InspectFrame / other addons.
--   3) Instant OOC spec-exclusive auras (Shadowform, Moonkin Form, Righteous Fury, Tree of Life).
--   4) O(1)-guarded plain UNIT_SPELLCAST_SUCCEEDED observation for unassigned healing classes
--      (spec-exclusive spells immediately; 3+ direct heals in 45 s promote a leveling healer when
--      no healer is otherwise detected, and spec casts invalidate stale inspect cache on dual-spec).
-- ---------------------------------------------------------------------------------------------
do
    local PACE = 1.5
    local FOREIGN_PAUSE = 5.0
    local TIMEOUT = 4.0
    local FRESH = 300
    local RETRY = 12
    local NO_DATA_RETRY = 60
    local AURA_EVERY = 2.0
    local HEAL_WINDOW = 45
    local HEAL_MIN_CASTS = 3
    local HEAL_TTL = 300
    local CACHE_MAX = 80

    -- WoW Forever (1.60.1) talent-tree SkillLine IDs per healing class (order: tab 1, 2, 3).
    local TREE_LINES = {
        PALADIN = { [594] = 1, [267] = 2, [184] = 3 }, -- Holy, Protection, Retribution
        PRIEST  = { [613] = 1, [56]  = 2, [78]  = 3 }, -- Discipline, Holy, Shadow
        SHAMAN  = { [375] = 1, [373] = 2, [374] = 3 }, -- Elemental, Enhancement, Restoration
        DRUID   = { [574] = 1, [134] = 2, [573] = 3 }, -- Balance, Feral, Restoration
    }

    -- OOC spec-exclusive buffs: { spellID, fallbackEnglishName, role }.
    local SPEC_AURAS = {
        PRIEST  = { { 15473, "Shadowform", "dps" } },
        DRUID   = { { 24858, "Moonkin Form", "dps" }, { 33891, "Tree of Life", "healer" } },
        PALADIN = { { 25780, "Righteous Fury", "dps" } },
    }

    -- Deep / exclusive spec casts per class: allowed to invalidate a stale talent inspect OOC (dual-spec swap).
    -- Sub-tree or hybrid casts (Mana Tide on 31/0/20 Ele, Holy Shock/Seal of Command on hybrids, Mind Flay/VE)
    -- live in SOFT_CAST_IDS below (or are omitted entirely for Mana Tide) so they never override inspected talents.
    local SPEC_CAST_IDS = {
        PRIEST = {
            [402174] = "healer", [1240720] = "healer", [1240721] = "healer", [1316995] = "healer", -- Penance
            [401859] = "healer", [1240826] = "healer", [1240827] = "healer",                       -- Prayer of Mending
            [10060]  = "healer", [724] = "healer", [34861] = "healer",                             -- Power Infusion, Lightwell, CoH
            [15473]  = "dps",                                                                       -- Shadowform
        },
        PALADIN = {
            [1310911] = "healer", [1311590] = "healer", [1311595] = "healer",                       -- Light's Vigil
            [20925]   = "dps", [20927] = "dps", [20928] = "dps", [1239570] = "dps",                 -- Holy Shield
        },
        SHAMAN = {
            [408521] = "healer", [1239242] = "healer", [1239243] = "healer",                        -- Riptide
            [974]    = "healer",                                                                     -- Earth Shield
            [17364]  = "dps", [16166] = "dps",                                                       -- Stormstrike, Elemental/Lightning Mastery
        },
        DRUID = {
            [408120] = "healer", [1238214] = "healer", [1238215] = "healer",                        -- Wild Growth
            [18562]  = "healer", [33891] = "healer",                                                 -- Swiftmend, Tree of Life
            [24858]  = "dps",                                                                        -- Moonkin Form
            [1328617] = "dps", [1328616] = "dps", [414644] = "dps", [1235826] = "dps", [1235827] = "dps", -- Lacerate
            [407995] = "dps", [1238069] = "dps", [1238070] = "dps",                                  -- Primal Bite
        },
    }

    -- Sub-tree / hybrid casts: helpful before talents are inspected (e.g. out of inspect range),
    -- never allowed to override or invalidate an inspected talentRole.
    local SOFT_CAST_IDS = {
        PRIEST = {
            [15407] = "dps", [17311] = "dps", [17312] = "dps", [17313] = "dps", [17314] = "dps", [18807] = "dps", -- Mind Flay
            [15286] = "dps", [34914] = "dps",                                                                      -- Vampiric Embrace / Touch
        },
        PALADIN = {
            [1311606] = "healer", [20473] = "healer", [20929] = "healer", [20930] = "healer",       -- Holy Shock (Shockadin possible)
            [20216]   = "healer",                                                                    -- Divine Favor
            [20375]   = "dps", [20915] = "dps", [20918] = "dps", [20919] = "dps", [20920] = "dps",  -- Seal of Command (11-pt Ret)
            [25780]   = "dps",                                                                       -- Righteous Fury
        },
    }

    -- Base spell IDs for spec-cast name lookup (catches any extra Forever rank) and direct healing spells.
    local SPEC_CAST_BASES = {
        PRIEST  = { { 402174, "healer", true }, { 401859, "healer", true }, { 10060, "healer", true }, { 724, "healer", true },
            { 15473, "dps", true }, { 15407, "dps", false }, { 15286, "dps", false } },
        PALADIN = { { 1310911, "healer", true }, { 20925, "dps", true },
            { 20473, "healer", false }, { 20216, "healer", false }, { 20375, "dps", false }, { 25780, "dps", false } },
        SHAMAN  = { { 408521, "healer", true }, { 974, "healer", true },
            { 17364, "dps", true }, { 16166, "dps", true } },
        DRUID   = { { 408120, "healer", true }, { 18562, "healer", true }, { 33891, "healer", true },
            { 24858, "dps", true }, { 1328617, "dps", true }, { 407995, "dps", true } },
    }
    local HEAL_CAST_BASES = {
        PRIEST  = { 2061, 2054, 2050, 2060, 596, 139 }, -- Flash Heal, Heal, Lesser Heal, Greater Heal, Prayer of Healing, Renew
        PALADIN = { 635, 19750 },                        -- Holy Light, Flash of Light
        SHAMAN  = { 331, 8004, 1064 },                   -- Healing Wave, Lesser Healing Wave, Chain Heal
        DRUID   = { 5185, 8936, 774 },                   -- Healing Touch, Regrowth, Rejuvenation
    }
    local HEAL_CAST_IDS = {
        PRIEST  = { [2061] = true, [2054] = true, [2050] = true, [2060] = true, [596] = true, [139] = true },
        PALADIN = { [635] = true, [19750] = true },
        SHAMAN  = { [331] = true, [8004] = true, [1064] = true },
        DRUID   = { [5185] = true, [8936] = true, [774] = true },
    }

    local R = {
        cache = {},
        inspectQueue = {},
        castWatch = {},
        auraWatch = {},
        watchCasts = false,
        pending = nil,
        asking = false,
        foreignAt = -math.huge,
        lastStart = -math.huge,
        lastAuraAt = -math.huge,
        stats = { ok = 0, passive = 0, noData = 0, timeout = 0 },
    }
    PL.Roles = R

    local specCastNames, healCastNames = {}, {}
    local function SpellName(id)
        if S.SpellName then return S.SpellName(id) end
        local cs = _G.C_Spell
        local name = cs and Read(cs.GetSpellName, id)
        if type(name) == "string" and name ~= "" then return name end
        return nil
    end

    local function SpecCastRole(class, spellID)
        local ids = SPEC_CAST_IDS[class]
        if ids and ids[spellID] then return ids[spellID], true end
        local soft = SOFT_CAST_IDS[class]
        if soft and soft[spellID] then return soft[spellID], false end
        local name = SpellName(spellID)
        if not name then return nil, false end
        local byName = specCastNames[class]
        if not byName or next(byName) == nil then
            byName = {}
            for _, item in ipairs(SPEC_CAST_BASES[class] or {}) do
                local n = SpellName(item[1])
                if n then byName[n] = { item[2], item[3] } end
            end
            specCastNames[class] = byName
        end
        local hit = byName[name]
        if hit then return hit[1], hit[2] end
        return nil, false
    end

    local function IsDirectHeal(class, spellID)
        local ids = HEAL_CAST_IDS[class]
        if ids and ids[spellID] then return true end
        local name = SpellName(spellID)
        if not name then return false end
        local byName = healCastNames[class]
        if not byName or next(byName) == nil then
            byName = {}
            for _, id in ipairs(HEAL_CAST_BASES[class] or {}) do
                local n = SpellName(id)
                if n then byName[n] = true end
            end
            healCastNames[class] = byName
        end
        return byName[name] == true
    end

    local function ReadTable(fn, ...)
        local ok, v = Call(fn, ...)
        if ok and Plain(v) and type(v) == "table" then return v end
        return nil
    end

    local function KeyOf(unit, full)
        local guid = Read(_G.UnitGUID, unit)
        if type(guid) == "string" and guid ~= "" then return guid, guid end
        return full, nil
    end
    R.KeyOf = KeyOf

    local function Entry(key, create)
        if not key then return nil end
        local e = R.cache[key]
        if not e and create then
            e = {}
            R.cache[key] = e
        end
        return e
    end
    R.Entry = Entry

    local function PruneCache(activeKeys)
        local count = 0
        for _ in pairs(R.cache) do count = count + 1 end
        if activeKeys and count <= CACHE_MAX then return end
        for k in pairs(R.cache) do
            if not (activeKeys and activeKeys[k]) then R.cache[k] = nil end
        end
    end

    local function ClassifyPoints(class, p1, p2, p3)
        p1, p2, p3 = p1 or 0, p2 or 0, p3 or 0
        if p1 + p2 + p3 <= 0 then return nil end
        if class == "PRIEST" then
            local heal, dps = p1 + p2, p3
            if heal > dps then return "healer" elseif dps > heal then return "dps" end
            return nil
        elseif class == "PALADIN" then
            if p1 > p2 and p1 > p3 then return "healer" elseif p2 > p1 or p3 > p1 then return "dps" end
            return nil
        elseif class == "SHAMAN" or class == "DRUID" then
            if p3 > p1 and p3 > p2 then return "healer" elseif p1 > p3 or p2 > p3 then return "dps" end
            return nil
        end
        return nil
    end
    R.ClassifyPoints = ClassifyPoints

    -- Reads a Forever C_Traits config (own or inspected) into (ok, role, p1, p2, p3).
    -- Matches groups by SkillLine ID first, else orderIndex-sorted position; falls back from
    -- GetGroupCurrencyInfo to summing GetTreeNodes/GetNodeInfo active ranks whenever currency is 0/empty.
    local function ReadTraits(configID, class)
        local traits = _G.C_Traits
        if not (traits and configID and TREE_LINES[class]) then return false end
        local config = ReadTable(traits.GetConfigInfo, configID)
        local treeIDs = config and Plain(config.treeIDs) and type(config.treeIDs) == "table" and config.treeIDs or nil
        local treeID = treeIDs and Plain(treeIDs[1]) and treeIDs[1] or nil
        if not treeID then return false end
        local groups = ReadTable(traits.GetGroupDisplayInfoByTreeID, treeID)
        if not (groups and #groups > 0) then return false end
        local sorted = {}
        for i, g in ipairs(groups) do
            if Plain(g) and type(g) == "table" then sorted[#sorted + 1] = { g = g, idx = i } end
        end
        if #sorted == 0 then return false end
        table.sort(sorted, function(a, b)
            local oa = Plain(a.g.orderIndex) and type(a.g.orderIndex) == "number" and a.g.orderIndex or a.idx
            local ob = Plain(b.g.orderIndex) and type(b.g.orderIndex) == "number" and b.g.orderIndex or b.idx
            if oa ~= ob then return oa < ob end
            return a.idx < b.idx
        end)
        local lines = TREE_LINES[class]
        local byGroupId, groupIds = {}, {}
        for i, item in ipairs(sorted) do
            local g = item.g
            local gid = Plain(g.groupID) and g.groupID or nil
            local line = Plain(g.skillLineID) and g.skillLineID or nil
            -- Only fall back to positional orderIndex when skillLineID is absent (nil); a present but
            -- foreign skillLineID indicates a mismatched class buffer and is skipped.
            local slot
            if line ~= nil then slot = lines[line] else slot = i end
            if gid ~= nil and slot and slot >= 1 and slot <= 3 then
                byGroupId[gid] = slot
                groupIds[#groupIds + 1] = gid
            end
        end
        if #groupIds == 0 then return false end
        local pts = { 0, 0, 0 }
        local total = 0
        local infos = traits.GetGroupCurrencyInfo and ReadTable(traits.GetGroupCurrencyInfo, configID, groupIds) or nil
        if infos then
            for _, info in ipairs(infos) do
                local gid = Plain(info) and type(info) == "table" and Plain(info.traitNodeGroupID) and info.traitNodeGroupID
                local slot = gid and byGroupId[gid]
                local cur = slot and Plain(info.currencyInfos) and type(info.currencyInfos) == "table" and info.currencyInfos[1]
                local spent = cur and Plain(cur) and type(cur) == "table" and Plain(cur.spent) and cur.spent
                if type(spent) == "number" and spent > 0 then
                    pts[slot] = pts[slot] + spent
                    total = total + spent
                end
            end
        end
        if total == 0 and traits.GetTreeNodes and traits.GetNodeInfo then
            local nodes = ReadTable(traits.GetTreeNodes, treeID)
            if nodes then
                for _, nodeID in ipairs(nodes) do
                    if Plain(nodeID) then
                        local node = ReadTable(traits.GetNodeInfo, configID, nodeID)
                        local active = node and Plain(node.activeRank) and type(node.activeRank) == "number" and node.activeRank or 0
                        local bought = node and Plain(node.ranksPurchased) and type(node.ranksPurchased) == "number" and node.ranksPurchased or 0
                        local rank = active > 0 and active or bought
                        if rank > 0 and Plain(node.groupIDs) and type(node.groupIDs) == "table" then
                            local slot
                            for _, gid in ipairs(node.groupIDs) do
                                if Plain(gid) and byGroupId[gid] then slot = byGroupId[gid]; break end
                            end
                            if slot then
                                pts[slot] = pts[slot] + rank
                                total = total + rank
                            end
                        end
                    end
                end
            end
        end
        return true, ClassifyPoints(class, pts[1], pts[2], pts[3]), pts[1], pts[2], pts[3]
    end
    R.ReadTraits = ReadTraits

    -- Own healing/DPS role from active talent config, falling back to Specs.lua's S.Talent keys.
    function R.ReadSelfRole(class)
        if not HEAL_CLASSES[class] then return nil end
        local configID
        if type(ns.ActiveTalentConfigID) == "function" then
            configID = ns.ActiveTalentConfigID()
        else
            local cs = _G.C_SpecializationInfo
            if cs and cs.GetActiveSpecGroup and cs.GetCombatConfigIDForSpecGroup then
                local active = Read(cs.GetActiveSpecGroup)
                if type(active) == "number" and active >= 1 then
                    local v = Read(cs.GetCombatConfigIDForSpecGroup, active)
                    if type(v) == "number" and v > 0 then configID = v end
                end
            end
            if not configID then
                local ct = _G.C_ClassTalents
                if ct and ct.GetActiveConfigID then
                    local v = Read(ct.GetActiveConfigID)
                    if type(v) == "number" and v > 0 then configID = v end
                end
            end
        end
        if configID then
            local ok, role = ReadTraits(configID, class)
            if ok and role then return role end
        end
        -- Fallback when C_Traits tree groups are absent (e.g. partial API / tests using S.Talent).
        if class == "PRIEST" then
            if S.Has("shadowform") or S.Has("improvedMindFlay") then return "dps" end
            if S.Has("prayerOfMending") or S.Has("penance") or S.Has("powerInfusion") then return "healer" end
        elseif class == "PALADIN" then
            if S.Has("holyShield") then return "dps" end
            if S.Has("lightsVigil") then return "healer" end
            if ns.PaladinRetDps and ns.PaladinRetDps() then return "dps" end
            if S.Has("infusionOfLight") or S.Has("holyShock") then return "healer" end
        elseif class == "SHAMAN" then
            local dps = S.Has("lightningMastery") or S.Has("elementalFocus") or S.Has("maelstromWeapon") or S.Has("stormstrike")
            if S.Has("riptide") or (S.Has("manaTideTotem") and not dps) then return "healer" end
            if dps then return "dps" end
        elseif class == "DRUID" then
            if S.Has("wildGrowth") or S.Has("swiftmend") then return "healer" end
            if S.Has("moonkinForm") or S.Has("eclipse") or S.Has("lacerate") or S.Has("primalBite") then return "dps" end
        end
        return nil
    end

    local function InspectConfigID()
        local tc = _G.Constants and _G.Constants.TraitConsts
        local id = tc and Plain(tc.INSPECT_TRAIT_CONFIG_ID) and tc.INSPECT_TRAIT_CONFIG_ID
        return type(id) == "number" and id or -1
    end

    local function ReadSpecAura(unit, class)
        if Locked() or S.inCombat then return nil, false end
        local list = SPEC_AURAS[class]
        local ua = _G.C_UnitAuras
        local get = ua and ua.GetAuraDataBySpellName
        if not (list and type(get) == "function") then return nil, false end
        for _, item in ipairs(list) do
            local name = SpellName(item[1]) or item[2]
            if name then
                local ok, aura = Call(get, unit, name, "HELPFUL")
                if ok and Plain(aura) and aura ~= nil then return item[3], true end
            end
        end
        return nil, true
    end
    R.ReadSpecAura = ReadSpecAura

    local function InspectBusy()
        local frame = _G.InspectFrame
        if frame and Read(frame.IsShown, frame) == true then return true end
        local spells = _G.PlayerSpellsFrame
        if spells and type(spells.IsInspecting) == "function" and Read(spells.IsInspecting, spells) == true then return true end
        return false
    end

    local function ClearOwnInspect(started)
        if not InspectBusy() and R.foreignAt < started and type(_G.ClearInspectPlayer) == "function" then
            Call(_G.ClearInspectPlayer)
        end
    end

    if type(_G.hooksecurefunc) == "function" then
        pcall(_G.hooksecurefunc, "NotifyInspect", function()
            if not R.asking then
                local now = ns.Now()
                R.foreignAt = now
                -- A foreign inspect overwrote the client's single inspect buffer: drop ours without retry penalty.
                if R.pending and now >= R.pending.started then R.pending = nil end
            end
        end)
    end

    local function RefreshAfterRoleChange()
        -- Rebuild() updates members and synchronizes Plates.RefreshRoles() once roles are rebuilt.
        if PL.MarkRolesDirty then PL.MarkRolesDirty() end
        if not Locked() and not S.inCombat and ns.Reminders and ns.Reminders.Refresh then
            ns.Reminders.Refresh()
        end
    end

    function R.StepInspect(now)
        if Locked() or S.inCombat then return end
        if not (Grouped() and InstanceKind()) or Db().pullLight == "off" then return end
        -- Periodic OOC spec-aura check while any uninspected hybrid exists (zero work once talents are known).
        if #R.auraWatch > 0 and now - R.lastAuraAt >= AURA_EVERY then
            R.lastAuraAt = now
            local changed = false
            for _, item in ipairs(R.auraWatch) do
                local role, checked = ReadSpecAura(item.unit, item.class)
                if checked then
                    local e = Entry(item.key, role ~= nil)
                    if e and e.auraRole ~= role then
                        e.auraRole = role
                        changed = true
                    end
                end
            end
            if changed then RefreshAfterRoleChange() end
        end
        -- Timeout check for an in-flight inspect.
        if R.pending then
            if now - R.pending.started >= TIMEOUT then
                local req = R.pending
                R.pending = nil
                R.stats.timeout = R.stats.timeout + 1
                local e = Entry(req.key, true)
                if e then e.retryAt = now + RETRY end
                ClearOwnInspect(req.started)
            else
                return
            end
        end
        if #R.inspectQueue == 0 then return end
        if InspectBusy() then return end
        if now - R.foreignAt < FOREIGN_PAUSE then return end
        if now - R.lastStart < PACE then return end
        if type(_G.NotifyInspect) ~= "function" then return end
        for _, item in ipairs(R.inspectQueue) do
            local e = Entry(item.key, true)
            local fresh = e.inspAt and (now - e.inspAt < FRESH)
            local cooling = e.retryAt and (now < e.retryAt)
            if not fresh and not cooling then
                local unit = item.unit
                if Read(_G.UnitExists, unit) == true and Read(_G.UnitIsConnected, unit) == true
                    and Read(_G.CanInspect, unit) == true then
                    local guid = Read(_G.UnitGUID, unit)
                    if type(guid) == "string" and guid ~= "" then
                        R.pending = { unit = unit, guid = guid, key = item.key, class = item.class, started = now }
                        R.lastStart = now
                        R.asking = true
                        local ok = Call(_G.NotifyInspect, unit)
                        R.asking = false
                        if not ok then
                            R.pending = nil
                            e.retryAt = now + RETRY
                        end
                        return
                    end
                end
            end
        end
    end

    local function FindGroupUnitByGuid(guid)
        for _, unit in ipairs(Units()) do
            if unit ~= "player" and Read(_G.UnitExists, unit) == true and Read(_G.UnitIsUnit, unit, "player") ~= true then
                if Read(_G.UnitGUID, unit) == guid then
                    local ok, _, class = Call(_G.UnitClass, unit)
                    class = ok and Plain(class) and class or nil
                    local _, full = FullName(unit)
                    return unit, class, full
                end
            end
        end
        return nil
    end

    function R.OnInspectReady(guid)
        local now = ns.Now()
        if Locked() or S.inCombat then
            -- Fight began while waiting: drop without penalty so we retry right after combat.
            if R.pending then R.pending = nil end
            return
        end
        if not (Plain(guid) and type(guid) == "string" and guid ~= "") then
            R.foreignAt = now
            return
        end
        local traits = _G.C_Traits
        local hasData = traits and traits.HasValidInspectData and Read(traits.HasValidInspectData) == true
        if R.pending and R.pending.guid == guid then
            local req = R.pending
            R.pending = nil
            -- Someone else inspected in between: never attribute their buffer to our target or clear it.
            if R.foreignAt >= req.started then return end
            local stillHere = Read(_G.UnitGUID, req.unit) == guid
            if not stillHere then
                local movedUnit, movedClass = FindGroupUnitByGuid(guid)
                stillHere = movedUnit ~= nil and movedClass == req.class
            end
            if not stillHere then
                ClearOwnInspect(req.started)
                return
            end
            local e = Entry(req.key, true)
            local changed = false
            if hasData then
                local ok, role, p1, p2, p3 = ReadTraits(InspectConfigID(), req.class)
                if ok then
                    local prev = e.talentRole
                    local hadSpecCast = e.castSpecRole ~= nil
                    e.talentRole, e.inspAt, e.retryAt = role, now, nil
                    if role ~= nil then e.castSpecRole = nil end
                    e.pts = { p1, p2, p3 }
                    R.stats.ok = R.stats.ok + 1
                    changed = (prev ~= role) or (role ~= nil and hadSpecCast)
                else
                    e.retryAt = now + NO_DATA_RETRY
                    R.stats.noData = R.stats.noData + 1
                end
            else
                e.retryAt = now + NO_DATA_RETRY
                R.stats.noData = R.stats.noData + 1
            end
            ClearOwnInspect(req.started)
            if changed then RefreshAfterRoleChange() end
            return
        end
        -- Foreign inspect: record timestamp so we stay polite, and read along passively if it is a
        -- healing-capable group member (never calling ClearInspectPlayer).
        R.foreignAt = now
        if R.pending and now >= R.pending.started then R.pending = nil end
        if not (hasData and Grouped() and InstanceKind() and Db().pullLight ~= "off") then return end
        local unit, class, full = FindGroupUnitByGuid(guid)
        if not (unit and class and HEAL_CLASSES[class]) then return end
        local key = KeyOf(unit, full)
        if not key then return end
        local ok, role, p1, p2, p3 = ReadTraits(InspectConfigID(), class)
        if not ok then return end
        local e = Entry(key, true)
        local prev = e.talentRole
        local hadSpecCast = e.castSpecRole ~= nil
        e.talentRole, e.inspAt, e.retryAt = role, now, nil
        if role ~= nil then e.castSpecRole = nil end
        e.pts = { p1, p2, p3 }
        R.stats.passive = R.stats.passive + 1
        if (prev ~= role) or (role ~= nil and hadSpecCast) then RefreshAfterRoleChange() end
    end

    function R.OnUnitCast(unit, spellID)
        if not R.watchCasts then return end
        if not (Plain(unit) and type(unit) == "string") then return end
        local slot = R.castWatch[unit]
        if not slot then return end
        if not (Plain(spellID) and type(spellID) == "number") then return end
        local existing = Entry(slot.key, false)
        if S.inCombat and existing and existing.talentRole and not PL.needRoles then return end
        local now = ns.Now()
        local specRole, deep = SpecCastRole(slot.class, spellID)
        if specRole then
            local e = Entry(slot.key, true)
            local changed = false
            -- Only a deep/exclusive spec cast out of combat may invalidate a cached talent inspect
            -- (dual-spec swaps cannot happen mid-fight, and sub-tree casts never override inspected talents).
            if e.talentRole then
                if deep and not S.inCombat and e.talentRole ~= specRole then
                    e.talentRole, e.inspAt, e.retryAt = nil, nil, nil
                    e.castSpecRole = specRole
                    changed = true
                end
            elseif e.castSpecRole ~= specRole then
                e.castSpecRole = specRole
                changed = true
            end
            if changed then RefreshAfterRoleChange() end
            return
        end
        -- Direct healing casts: promote a leveling/off-spec healer once they cast >= 3 heals in 45 s
        -- ONLY while no healer is known (PL.needRoles == true), so off-heals never linger once a healer exists.
        if PL.needRoles and IsDirectHeal(slot.class, spellID) then
            local e = Entry(slot.key, true)
            local times = e.healTimes
            if not times then times = {}; e.healTimes = times end
            local keep = 0
            for i = 1, #times do
                if now - times[i] <= HEAL_WINDOW then
                    keep = keep + 1
                    times[keep] = times[i]
                end
            end
            for i = keep + 1, #times do times[i] = nil end
            times[keep + 1] = now
            if #times >= HEAL_MIN_CASTS then
                local was = e.castHealAt and (now - e.castHealAt < HEAL_TTL)
                e.castHealAt = now
                if not was then RefreshAfterRoleChange() end
            end
        end
    end

    function R.OnCombat(entering)
        if entering then
            -- Never hold an in-flight inspect across combat; retry once combat ends.
            R.pending = nil
        end
    end

    function R.OnLeaveGroup()
        R.pending = nil
        R.PreparePass()
        if not Grouped() then PruneCache(nil) end
    end

    function R.Reset()
        for k in pairs(R.cache) do R.cache[k] = nil end
        for i = #R.inspectQueue, 1, -1 do R.inspectQueue[i] = nil end
        for k in pairs(R.castWatch) do R.castWatch[k] = nil end
        for i = #R.auraWatch, 1, -1 do R.auraWatch[i] = nil end
        R.watchCasts = false
        R.pending = nil
        R.asking = false
        R.foreignAt = -math.huge
        R.lastStart = -math.huge
        R.lastAuraAt = -math.huge
        R.stats.ok, R.stats.passive, R.stats.noData, R.stats.timeout = 0, 0, 0, 0
        specCastNames, healCastNames = {}, {}
    end

    function R.PreparePass()
        for i = #R.inspectQueue, 1, -1 do R.inspectQueue[i] = nil end
        for k in pairs(R.castWatch) do R.castWatch[k] = nil end
        for i = #R.auraWatch, 1, -1 do R.auraWatch[i] = nil end
        R.watchCasts = false
    end

    function R.FinishPass(activeKeys)
        PruneCache(activeKeys)
    end

    function R.HealCastActive(e, now)
        return e ~= nil and e.castHealAt ~= nil and (now - e.castHealAt) < HEAL_TTL
    end

    function R.Summary()
        local cRole, cMan, cTalH, cTalD, cAura, cCast, cGuess = 0, 0, 0, 0, 0, 0, 0
        for _, mem in ipairs(members) do
            local src = mem.source
            if src == "role" or src == "maintank" or src == "selfTank" then cRole = cRole + 1
            elseif src == "manual" then cMan = cMan + 1
            elseif src == "talent" then
                if mem.role == "healer" then cTalH = cTalH + 1 else cTalD = cTalD + 1 end
            elseif src == "aura" then cAura = cAura + 1
            elseif src == "cast" or src == "castHeal" then cCast = cCast + 1
            elseif src == "guess" then cGuess = cGuess + 1 end
        end
        local s = R.stats
        return ("roles role=%d man=%d tal=%d(%dH/%dD) aura=%d cast=%d guess=%d"):format(
            cRole, cMan, cTalH + cTalD, cTalH, cTalD, cAura, cCast, cGuess),
            ("insp ok=%d pas=%d nd=%d to=%d q=%d"):format(s.ok, s.passive, s.noData, s.timeout, #R.inspectQueue)
    end
end

local membersByUnit = {}
local SyncRoleEvents
local function ReadMembers()
    for i = #members, 1, -1 do members[i] = nil end
    for k in pairs(membersByUnit) do membersByUnit[k] = nil end
    local saved = Saved()
    local R = PL.Roles
    R.PreparePass()
    local now = ns.Now()
    local anyManual = false
    local candidates, inferredDps, activeKeys = PL.candBuf, PL.inferredBuf, PL.activeKeysBuf
    for i = #candidates, 1, -1 do candidates[i] = nil end
    for i = #inferredDps, 1, -1 do inferredDps[i] = nil end
    for k in pairs(activeKeys) do activeKeys[k] = nil end
    local tank = Tanking()
    local poolN = 0
    for _, unit in ipairs(Units()) do
        if Read(_G.UnitExists, unit) == true then
            local isSelf = unit == "player" or Read(_G.UnitIsUnit, unit, "player") == true
            local ok, _, class = Call(_G.UnitClass, unit)
            class = ok and Plain(class) and class or nil
            local name, full = FullName(unit)
            local role = Read(_G.UnitGroupRolesAssigned, unit)
            poolN = poolN + 1
            local e = PL.memberPool[poolN]
            if not e then e = {}; PL.memberPool[poolN] = e end
            e.unit = isSelf and "player" or unit
            e.name, e.full, e.class, e.self = name or "?", full, class, isSelf
            e.role, e.set, e.source, e.unknown, e.guessed, e.inferredDps, e._roleKey, e.why = nil, nil, nil, nil, nil, nil, nil, nil
            local pick = full and saved[full]
            if class and NO_MANA[class] then
                e.role = nil
            elseif pick == "healer" or pick == "dps" then
                -- Manual override always wins over Blizzard role and automatic detection.
                e.role, e.set, e.source = pick, true, "manual"
                anyManual = true
            elseif role == "HEALER" then
                e.role, e.source = "healer", "role"
            elseif role == "DAMAGER" or role == "TANK" then
                e.role, e.source = "dps", "role"
            elseif Raid() and Read(_G.GetPartyAssignment, "MAINTANK", unit) == true then
                e.role, e.source = "dps", "maintank"
            elseif isSelf and tank then
                e.role, e.source = "dps", "selfTank"
            elseif class and HEAL_CLASSES[class] then
                if isSelf then
                    local own = R.ReadSelfRole(class)
                    if own == "healer" then
                        e.role, e.source = "healer", "talent"
                    elseif own == "dps" then
                        e.role, e.source, e.inferredDps = "dps", "talent", true
                        inferredDps[#inferredDps + 1] = e
                    else
                        e.role, e.unknown = "dps", true
                        candidates[#candidates + 1] = e
                    end
                else
                    local key = R.KeyOf(unit, full)
                    if key then activeKeys[key] = true end
                    local cached = R.Entry(key, false)
                    -- Watch casts for all unassigned healing classes (catches spec casts, dual-spec swaps & leveling heals).
                    if key then
                        R.castWatch[unit] = { key = key, class = class }
                        R.watchCasts = true
                    end
                    local freshInsp = cached and cached.inspAt and (now - cached.inspAt < 300)
                    if key and not freshInsp then
                        R.inspectQueue[#R.inspectQueue + 1] = { unit = unit, key = key, class = class }
                    end
                    -- Instant OOC spec-exclusive aura check while no inspected talent result exists.
                    if not (cached and cached.talentRole) then
                        if not Locked() and not S.inCombat then
                            local auraRole, checked = R.ReadSpecAura(unit, class)
                            if checked then
                                if auraRole then
                                    cached = R.Entry(key, true)
                                    if cached then cached.auraRole = auraRole end
                                elseif cached then
                                    cached.auraRole = nil
                                end
                            end
                        end
                        if key then R.auraWatch[#R.auraWatch + 1] = { unit = unit, key = key, class = class } end
                    end
                    local inferred, src
                    if cached and cached.talentRole then
                        inferred, src = cached.talentRole, "talent"
                    elseif cached and cached.castSpecRole then
                        inferred, src = cached.castSpecRole, "cast"
                    elseif cached and cached.auraRole then
                        inferred, src = cached.auraRole, "aura"
                    end
                    e._roleKey = key
                    if inferred == "healer" then
                        e.role, e.source = "healer", src
                    elseif inferred == "dps" then
                        e.role, e.source, e.inferredDps = "dps", src, true
                        inferredDps[#inferredDps + 1] = e
                    else
                        e.role, e.unknown = "dps", true
                        candidates[#candidates + 1] = e
                    end
                end
            else
                e.role, e.source = "dps", "class"
            end
            if e.role then
                members[#members + 1] = e
                membersByUnit[e.unit] = e
                if unit ~= e.unit then membersByUnit[unit] = e end
            end
        end
    end
    R.FinishPass(activeKeys)
    local healers = 0
    for _, e in ipairs(members) do if e.role == "healer" then healers = healers + 1 end end
    -- Leveling / off-spec healer fallback: if no healer is otherwise known, promote anyone who has cast >= 3 heals recently.
    if healers == 0 then
        for _, list in ipairs({ candidates, inferredDps }) do
            for _, e in ipairs(list) do
                local cached = e._roleKey and R.Entry(e._roleKey, false)
                if R.HealCastActive(cached, now) then
                    e.role, e.unknown, e.inferredDps, e.source = "healer", nil, nil, "castHeal"
                    healers = healers + 1
                end
            end
        end
    end
    -- Process of elimination in groups up to 10 (no manual clicks active): if no healer is known yet and
    -- exactly one unassigned healing candidate remains, that sole candidate is the healer.
    if healers == 0 and not (PL.BigRaid and PL.BigRaid()) and not anyManual and #candidates == 1 then
        candidates[1].role, candidates[1].unknown, candidates[1].guessed, candidates[1].source = "healer", nil, true, "guess"
        healers = 1
    end
    -- Nobody counts as healer while healing-capable members exist (unassigned or DPS-specced): keep SET ROLES available.
    PL.needRoles = healers == 0 and (#candidates > 0 or #inferredDps > 0)
    PL._stale = false
    if SyncRoleEvents then SyncRoleEvents() end
end
PL.ReadMembers = ReadMembers

-- Resolved automatic role ("healer" | "dps" | nil) for another module (e.g. Plates.lua tank threat signets).
-- Only reads from members while the list is fresh, active in an instance and matches the same player (GUID/name);
-- falls back to the GUID-keyed cache during a 0.2 s roster-update window without ever leaking to a different player.
function PL.ResolvedRole(unit)
    if not unit or not Grouped() then return nil end
    local _, full = FullName(unit)
    local key = PL.Roles and PL.Roles.KeyOf(unit, full)
    if not PL._stale and Db().pullLight ~= "off" and InstanceKind() then
        local e = membersByUnit[unit]
        if e then
            local same = (key and e._roleKey and key == e._roleKey) or (full and e.full and full == e.full)
            if same then
                if e.unknown then return nil end
                return e.role
            end
        end
        for _, mEntry in ipairs(members) do
            if mEntry ~= e and (mEntry.unit == unit or Read(_G.UnitIsUnit, mEntry.unit, unit) == true) then
                local same = (key and mEntry._roleKey and key == mEntry._roleKey) or (full and mEntry.full and full == mEntry.full)
                if same then
                    if mEntry.unknown then return nil end
                    return mEntry.role
                end
            end
        end
    end
    local cached = key and PL.Roles and PL.Roles.Entry(key, false)
    if cached then return cached.talentRole or cached.castSpecRole or cached.auraRole end
    return nil
end

local pending = true   -- the group changed (or nothing is built yet): rebuild on the next visible tick
local reread = false   -- reuse the existing copies when the roster needs a refresh in combat
function PL.ClearInactive()
    local had = #members > 0
    for i = #members, 1, -1 do members[i] = nil end
    for k in pairs(membersByUnit) do membersByUnit[k] = nil end
    PL.needRoles = false
    PL._platesRoleSig = nil
    -- Switching back on does not generate a roster event.
    pending, reread, PL._stale = true, true, true
    if PL.Roles then PL.Roles.OnLeaveGroup() end
    if SyncRoleEvents then SyncRoleEvents() end
    if had and not Locked() and ns.Plates and ns.Plates.RefreshRoles then
        ns.Plates.RefreshRoles()
    end
end

-- ---------------------------------------------------------------------------------------------
-- Drawing: delegates primitives to ns.UI (UI.lua) while keeping PullLight's compact helpers.
-- ---------------------------------------------------------------------------------------------
local UI = ns.UI
local function Solid(parent, layer, color, sub)
    return UI.Fill(parent, layer, color, 1, sub)
end

local function Text(parent, size, color, flags)
    local fs = UI.Text(parent, size, color, "", flags or "OUTLINE")
    fs:SetWordWrap(false)
    return fs
end

-- A box: a black outline, the ink inside it, a hairline along its top. x, y from the parent's top left.
local function Box(f, x, y, w, h, sub)
    local outline, body = UI.Box(f, x, y, w, h, { sub = sub or 0, ink = INK, rule = RULE })
    return outline, body
end

-- A lamp at its centre (cx, cy from the parent's top left): a machined circular bezel/hood (well), concentric
-- Fresnel glass lens, curved specular crescent; lit with an atmospheric ADD bloom. Every ring even and its middle on a
-- whole unit. Layers: an unlit lamp on BORDER, under the fight's shade (BORDER 7); a lit one on ARTWORK,
-- over it, so that the dim never takes the lit lens.
local function Lamp(f, cx, cy, size, color, lit)
    local wellGrow = size >= 14 and WELL_GROW or LOOK.SMALL_WELL
    local haloGrow = size >= 14 and HALO_GROW or LOOK.SMALL_HALO
    local layer = lit and "ARTWORK" or "BORDER"
    local socket = f:CreateTexture(nil, layer, nil, 0)
    socket:SetTexture(WELL)
    socket:SetSize(size + wellGrow, size + wellGrow)
    socket:SetPoint("CENTER", f, "TOPLEFT", cx, -cy)
    if lit then
        local halo = f:CreateTexture(nil, layer, nil, 1)
        halo:SetTexture(HALO)
        halo:SetBlendMode("ADD")
        halo:SetVertexColor(color[1], color[2], color[3], 0.62)
        halo:SetSize(size + haloGrow, size + haloGrow)
        halo:SetPoint("CENTER", socket, "CENTER", 0, 0)
    end
    local glass = f:CreateTexture(nil, layer, nil, 2)
    glass:SetTexture(LENS)
    local k = lit and 1 or UNLIT
    glass:SetVertexColor(color[1] * k, color[2] * k, color[3] * k, 1)
    glass:SetSize(size, size)
    glass:SetPoint("CENTER", socket, "CENTER", 0, 0)
    local glint = f:CreateTexture(nil, layer, nil, 3)
    glint:SetTexture(SPEC)
    glint:SetVertexColor(1, 1, 1, lit and 0.65 or 0.16)
    glint:SetSize(size, size)
    glint:SetPoint("CENTER", socket, "CENTER", 0, 0)
    -- The layer it was drawn on, for /hc check's and the tests' look at the dim (the client keeps no such field).
    glass.hpLayer = layer
    return glass
end

-- The size of a face in a style.
local function FaceSize(style)
    if style == "dot" then return DOT_W, DOT_H end
    return LIGHT_W, LIGHT_H
end
PL.FaceSize = FaceSize

-- The fight's dim of one face: ink at 0.60 over the housing, its edge and the unlit lenses only (BORDER
-- 7: over the BACKGROUND housing and the BORDER of unlit lamps, under the lit lamp's ARTWORK and the word's OVERLAY), as
-- large as the part of the face it darkens. Each face its own: the faces are opaque (the housing has no clear pixel), so a
-- shaded face over another looks exactly as one; a field of PL, not a local (the chunk's limit of locals).
function PL.Shade(f, w, h)
    local shade = f:CreateTexture(nil, "BORDER", nil, 7)
    shade:SetColorTexture(INK[1], INK[2], INK[3], LOOK.SHADE)
    shade:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    shade:SetSize(w, h)
    shade:Hide()
    shade.hpLayer = "BORDER"
    f.shade = shade
    return shade
end

-- A face of the light in one state, in a style. Everything in it opaque, so that a copy over another is as one.
-- In a fight only the housing and the unlit lenses dim (PL.Shade); the lit lens and the word stay whole.
-- The blink has covers of its own (RedCover).
local function Face(parent, state, style)
    local f = CreateFrame("Frame", nil, parent)
    local w, h = FaceSize(style)
    f:SetSize(w, h)
    local color = STATE_COLOR[state]
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, 0)
    bg:SetTexture(style == "dot" and DOT_HOUSING or HOUSING)
    bg:SetAllPoints(f)
    -- The signal edge seated inside the housing's recessed left channel: 3 wide at 2.
    local edge = Solid(f, "BACKGROUND", color, 2)
    edge:SetPoint("TOPLEFT", f, "TOPLEFT", LOOK.EDGE_X, -3)
    edge:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", LOOK.EDGE_X, 3)
    edge:SetWidth(LOOK.EDGE_W)
    edge:SetShown(state ~= "green")   -- an edge warns: SLOW and STOP have it, PULL has not
    f.edge = edge
    PL.Shade(f, w, h)
    local wordX, wordY, size
    if style == "dot" then
        f.lit = Lamp(f, LOOK.DOT_CX, DOT_H / 2, DOT_LAMP, color, true)
        wordX, wordY, size = LOOK.DOT_WORD_X, DOT_H / 2, LOOK.DOT_WORD
    else
        for i, s in ipairs(ORDER) do
            local cy = PAD + LAMP / 2 + (i - 1) * (LAMP + GAP)
            local glass = Lamp(f, LIGHT_CX, cy, LAMP, STATE_COLOR[s], s == state)
            if s == state then f.lit = glass end
        end
        wordX, wordY, size = LIGHT_CX, LIGHT_WORD_Y, LOOK.WORD
    end
    -- The word in the signal's text colour, 13 (the dot's 14), by the figures' middle (UI.FigureDrop).
    local word = Text(f, size, STATE_TEXT[state])
    word:SetPoint("CENTER", f, "TOPLEFT", wordX, -wordY + ns.UI.FigureDrop(size))
    word:SetText(WORDS[state])
    f.word = word
    f.state, f.style = state, style
    function f.Lift(level) f:SetFrameLevel(level) end
    return f
end
PL.Face = Face

-- The blink's cover: exact slice of the machined housing + unlit red Fresnel lamp over the lit one (its bloom goes
-- too). Opaque, so that two over each other look as one; its own shade, as a face's.
local function RedCover(parent, style)
    local cover = CreateFrame("Frame", nil, parent)
    local w, h = FaceSize(style)
    cover:SetSize(w, h)
    local bg = cover:CreateTexture(nil, "BACKGROUND", nil, 0)
    bg:SetTexture(style == "dot" and DOT_HOUSING or HOUSING)
    local edge = Solid(cover, "BACKGROUND", STATE_COLOR.red, 2)
    edge:SetPoint("TOPLEFT", cover, "TOPLEFT", LOOK.EDGE_X, -3)
    edge:SetWidth(LOOK.EDGE_W)
    if style == "dot" then
        local right = 32   -- past the lit lamp's bloom (16 +- 15), short of the word bay
        bg:SetPoint("TOPLEFT", cover, "TOPLEFT", 0, 0)
        bg:SetSize(right, h)
        bg:SetTexCoord(0, right / w, 0, 1)
        edge:SetPoint("BOTTOMLEFT", cover, "BOTTOMLEFT", LOOK.EDGE_X, 3)
        PL.Shade(cover, right, h)
        Lamp(cover, LOOK.DOT_CX, DOT_H / 2, DOT_LAMP, STATE_COLOR.red, false)
    else
        local cy = PAD + LAMP / 2
        local bottom = cy + LAMP / 2 + WELL_GROW / 2 + 1
        bg:SetPoint("TOPLEFT", cover, "TOPLEFT", 0, 0)
        bg:SetSize(w, bottom)
        bg:SetTexCoord(0, 1, 0, bottom / h)
        edge:SetHeight(bottom - 3)
        PL.Shade(cover, w, bottom)
        Lamp(cover, LIGHT_CX, cy, LAMP, STATE_COLOR.red, false)
    end
    cover:Hide()
    return cover
end

local function ClassColor(class)
    return UI.ClassColor(class) or { 0.92, 0.93, 0.95 }
end

local function HealIcon(class)
    local entry = (type(class) == "string" and HEAL_ICON[class]) or HEAL_ICON_FALLBACK
    local tex = UI.SpellTexture(entry[1])
    if tex then return tex end
    return "Interface\\Icons\\" .. entry[2]
end

-- The warning for a healer out of range: the compact banner (UI.Banner: 32 high, key, ink, edge 3,
-- icon 24 at 8/4, head 12 at 39/3, line 14 at 39/16) in amber, left of the light, centred on the yellow lamp and linked
-- by a 2 unit amber bar; class heal icon and class-coloured name. Opaque (ink 1, not the banners' 0.94), so that two
-- healers' copies stack as one; never dimmed (a warning). No pop: the game's gates show it, nobody sees when.
local function RangeWarn(parent, anchorTo, style)
    local f = ns.UI.Banner(parent, { compact = true, tone = "amber", w = WARN_MIN, pop = false })
    ns.UI.Paint(f.ink, INK, 1)
    if style == "dot" then
        f:SetPoint("RIGHT", anchorTo, "LEFT", -LIST_GAP, 0)
    else
        f:SetPoint("RIGHT", anchorTo, "TOPLEFT", -LIST_GAP, -(PAD + LAMP * 1.5 + GAP))
    end
    local link = Solid(f, "BORDER", STATE_COLOR.yellow, 2)
    link:SetPoint("LEFT", f, "RIGHT", 0, 0)
    link:SetSize(LIST_GAP, 2)
    f:SetBannerIcon(HealIcon(nil))
    f.head:SetText(RANGE_WORD)
    -- The names the light's tests and /hc check have known it by.
    f.word, f.name = f.head, f.line
    f.anchorTo, f.style = anchorTo, style
    f.link = link
    f.side = "left"
    return f
end
PL.RangeWarn = RangeWarn

local light = { copies = { yellow = {}, red = {} }, used = {}, style = nil }
PL.light = light
local root, list, reason, driver

-- Positions a range card within screen bounds (out of combat): default left of the yellow lamp, flipping
-- right for light/dot when near the left screen edge, or above (falling back to below the deeper bottom edge of the
-- light and visible group list) for list style so it never covers any list row.
local function PlaceWarn(w, anchorTo, style, warnW)
    if not (w and anchorTo) then return end
    -- At its default place (-460/140) the light stands ~170 units from the left edge on a 16:9 screen:
    -- the banner (136..220 + 6) fits left of it; nearer the edge (4:3, a larger size, moved by hand) it goes right.
    local need = (warnW or WARN_MAX) + LIST_GAP + 4
    local leftSpace = root and Read(root.GetLeft, root)
    local isList = (style ~= "dot") and (Db().pullStyle == "list" or PL.flyout == true)
    local listH = (isList and list and list:IsShown() and list.height) or 0
    local drop = math.max(LOOK.BELOW, (listH > LIGHT_H and (listH - LIGHT_H + LIST_GAP)) or LOOK.BELOW)
    local side = "left"
    if type(leftSpace) == "number" and leftSpace < need then
        if not isList then
            side = "right"
        else
            local topY = root and Read(root.GetTop, root)
            local screenTop = UIParent and Read(UIParent.GetTop, UIParent)
            local rScale = (root and Read(root.GetEffectiveScale, root)) or 1
            local uScale = (UIParent and Read(UIParent.GetEffectiveScale, UIParent)) or 1
            local maxTop = (type(screenTop) == "number" and type(rScale) == "number" and rScale > 0)
                and (screenTop * uScale / rScale) or nil
            local topSpace = (type(topY) == "number" and type(maxTop) == "number") and (maxTop - topY) or nil
            if type(topSpace) == "number" and topSpace < WARN_H + LIST_GAP + 4 then
                side = "below"
            else
                side = "above"
            end
        end
    end
    w:ClearAllPoints()
    if w.link then w.link:ClearAllPoints() end
    local lampY = -(PAD + LAMP * 1.5 + GAP)
    if side == "left" then
        if style == "dot" then
            w:SetPoint("RIGHT", anchorTo, "LEFT", -LIST_GAP, 0)
        else
            w:SetPoint("RIGHT", anchorTo, "TOPLEFT", -LIST_GAP, lampY)
        end
        if w.link then w.link:SetPoint("LEFT", w, "RIGHT", 0, 0); w.link:SetSize(LIST_GAP, 2) end
    elseif side == "right" then
        if style == "dot" then
            w:SetPoint("LEFT", anchorTo, "RIGHT", LIST_GAP, 0)
        else
            w:SetPoint("LEFT", anchorTo, "TOPRIGHT", LIST_GAP, lampY)
        end
        if w.link then w.link:SetPoint("RIGHT", w, "LEFT", 0, 0); w.link:SetSize(LIST_GAP, 2) end
    elseif side == "below" then
        w:SetPoint("TOPLEFT", anchorTo, "BOTTOMLEFT", 0, -drop)
        if w.link then w.link:SetPoint("BOTTOM", w, "TOPLEFT", LIGHT_CX, 0); w.link:SetSize(2, drop) end
    else
        w:SetPoint("BOTTOMLEFT", anchorTo, "TOPLEFT", 0, LIST_GAP)
        if w.link then w.link:SetPoint("TOP", w, "BOTTOMLEFT", LIGHT_CX, 0); w.link:SetSize(2, LIST_GAP) end
    end
    w.side = side
end

-- ---------------------------------------------------------------------------------------------
-- The light: a frame, the green face at the bottom, copies of the yellow and red faces over it, each behind
-- its gates. Built out of a fight; its pool only grows.
-- ---------------------------------------------------------------------------------------------

-- A copy: depth gates inside each other, the face in the innermost.
local function NewCopy(state, depth)
    local parent = light.frame
    local gates = {}
    for i = 1, depth do
        local g = CreateFrame("Frame", nil, parent)
        g:SetAllPoints(light.frame)
        g:SetAlpha(0)
        gates[i] = g
        parent = g
    end
    local face = Face(parent, state, light.style)
    face:SetPoint("TOPLEFT", light.frame, "TOPLEFT", 0, 0)
    face.Lift(light.frame:GetFrameLevel() + RANK[state] + depth)
    local copy = { gates = gates, face = face, depth = depth, state = state }
    -- A red copy's blink: inside this copy's gates (red now) and gates of its own that hold the pull's answers (red
    -- then). Both must hold: what was red at the pull and has turned back (a mana potion) does not
    -- blink over the new colour, and what turned red after the pull does not blink at all.
    if state == "red" then
        local held, inner = {}, parent
        for i = 1, depth do
            local g = CreateFrame("Frame", nil, inner)
            g:SetAllPoints(light.frame)
            g:SetAlpha(0)
            held[i] = g
            inner = g
        end
        local cover = RedCover(inner, light.style)
        cover:SetPoint("TOPLEFT", light.frame, "TOPLEFT", 0, 0)
        cover:SetFrameLevel(light.frame:GetFrameLevel() + RANK.red + 8)
        copy.blink = { gates = held, cover = cover }
    end
    -- A yellow copy with two gates is a healer's range (checked × out of it): the gold side card stands
    -- behind the same gates.
    if state == "yellow" and depth == 2 then
        copy.warn = RangeWarn(parent, light.frame, light.style)
        copy.warn:SetFrameLevel(light.frame:GetFrameLevel() + RANK.red + 14)
    end
    return copy
end

-- Takes a free copy of a state and depth from the pool, made where there is none (out of a fight only).
local function TakeCopy(state, depth, taken)
    for _, c in ipairs(light.copies[state]) do
        if c.depth == depth and not taken[c] then taken[c] = true; return c end
    end
    if Locked() then return nil end
    local c = NewCopy(state, depth)
    table.insert(light.copies[state], c)
    taken[c] = true
    return c
end

local function ClearCopies()
    if light.demoBlink then light.demoBlink:Hide(); light.demoBlink = nil end
    for _, state in ipairs(PL.STATES_YR) do
        for _, c in ipairs(light.copies[state]) do
            c.face:Hide()
            if c.warn then c.warn:Hide() end
            for _, g in ipairs(c.gates) do g:SetAlpha(0) end
        end
        light.copies[state] = {}
    end
    light.used = {}
end

-- ---------------------------------------------------------------------------------------------
-- Conditions: what turns the light, each bound to a copy.
--   { state, kind = "mana", unit, share } · { kind = "pair", a, b, share } · { kind = "range", unit }
--   · { state = "red", kind = "plain" }
-- ---------------------------------------------------------------------------------------------
local conditions = {}
PL.conditions = conditions
local plainRed, plainWhy, plainName = false, nil, nil
PL.plain = {}

-- More than ten: a raid with many healers, where one low healer is no reason to stop (raids
-- relaxed). A ten-player group keeps the chosen level and its damage dealers, whatever form the group has.
local function BigRaid()
    if not Raid() then return false end
    local n = Read(_G.GetNumGroupMembers)
    return type(n) == "number" and n > 10
end
PL.BigRaid = BigRaid

local function Level()
    if BigRaid() then return LEVELS.relaxed, true end
    return LEVELS[Db().pullStrict] or LEVELS.normal, false
end
PL.Level = Level

function PL.UseDps()
    return (not BigRaid()) and Db().pullDps == true
end

local function BuildConditions()
    for i = #conditions, 1, -1 do conditions[i] = nil end
    local level = Level()
    local db = Db()
    local useDps = PL.UseDps()
    local dps = PL.dpsBuf
    for i = #dps, 1, -1 do dps[i] = nil end
    local cn = 0
    local function PushCond(state, kind, unit, share, who, a, b)
        cn = cn + 1
        local c = PL.condPool[cn]
        if not c then c = {}; PL.condPool[cn] = c end
        c.state, c.kind, c.unit, c.share, c.who, c.a, c.b = state, kind, unit, share, who, a, b
        c.copy, c.card, c.blink = nil, nil, nil
        conditions[cn] = c
    end
    PushCond("red", "plain")
    -- Dead non-healer group member (groups up to 10; >10 raids stay strictly healer-only):
    -- turns the light yellow (SLOW) without ever triggering RAN A RED.
    if not BigRaid() then
        PushCond("yellow", "deadOther")
    end
    for _, e in ipairs(members) do
        if e.role == "healer" then
            PushCond("red", "mana", e.unit, level.hr, e)
            PushCond("yellow", "mana", e.unit, level.hy, e)
            if db.pullRange ~= false and not e.self then
                PushCond("yellow", "range", e.unit, nil, e)
            end
        elseif useDps or (not BigRaid() and PL.needRoles and e.unknown) then
            -- Unassigned healing-capable members ("?") keep the yellow mana check ONLY in groups up to 10
            -- where no healer is known yet, so a manual group never goes blind before roles are clicked,
            -- while known healers and >10 raids stay strictly healer-only when pullDps is off.
            PushCond("yellow", "mana", e.unit, level.dy, e)
            if useDps then dps[#dps + 1] = e end
        end
    end
    if level.dr and useDps then
        for i = 1, #dps do
            for j = i + 1, #dps do
                PushCond("red", "pair", nil, level.dr, nil, dps[i].unit, dps[j].unit)
            end
        end
    end
end

local function Bind()
    local taken, warns = PL.takenBuf, PL.warnsBuf
    for k in pairs(taken) do taken[k] = nil end
    for i = #warns, 1, -1 do warns[i] = nil end
    local widest = 0
    for _, c in ipairs(conditions) do
        local depth = (c.kind == "pair" or c.kind == "range") and 2 or 1
        c.copy = TakeCopy(c.state, depth, taken)
        if c.copy and c.copy.warn then
            local w = c.copy.warn
            local who = c.who
            w.name:SetWidth(0)
            w.name:SetText(who and who.name or "")
            -- The class colour, drawn lighter where it falls under 4.5 : 1 on the ink (the shaman's blue, Display.lua).
            local cc = ClassColor(who and who.class)
            if ns.CardHeadColor then cc = ns.CardHeadColor(cc) end
            w.name:SetTextColor(cc[1], cc[2], cc[3])
            w:SetBannerIcon(HealIcon(who and who.class))
            -- The width from the plain text (the head, a name read plainly).
            widest = math.max(widest, w:NaturalWidth(WARN_MIN))
            warns[#warns + 1] = w
        end
    end
    -- Every range banner gets the same, even width so stacked opaque copies cover one another.
    local warnW = math.min(WARN_MAX, 2 * math.ceil(math.max(WARN_MIN, widest) / 2))
    light.warnW = warnW
    local baseLevel = light.frame and (light.frame:GetFrameLevel() + RANK.red + 14) or 34
    local B = ns.UI.BANNER_COMPACT
    for i, w in ipairs(warns) do
        w:SetWidth(warnW)
        w.name:SetWidth(warnW - B.TEXT_X - B.PAD_R)
        w:SetFrameLevel(baseLevel + i * 2)
        if not Locked() then PlaceWarn(w, light.frame, light.style, warnW) end
    end
    -- Copies no condition holds now: shut.
    for _, state in ipairs(PL.STATES_YR) do
        for _, copy in ipairs(light.copies[state]) do
            if not taken[copy] then
                for _, g in ipairs(copy.gates) do g:SetAlpha(0); g._plainA = 0 end
            end
            copy.face:SetShown(taken[copy] == true)
            if copy.warn then copy.warn:SetShown(taken[copy] == true) end
        end
    end
end

PL.STATES_YR = { "yellow", "red" }

-- One condition's gates, from the game's answers.
local function Apply(c)
    local copy = c.copy
    if not copy then return end
    local g = copy.gates
    if c.kind == "mana" then
        g[1]._plainA = nil
        Gate(g[1], ManaUnder(c.unit, c.share))
    elseif c.kind == "pair" then
        g[1]._plainA, g[2]._plainA = nil, nil
        Gate(g[1], ManaUnder(c.a, c.share))
        Gate(g[2], ManaUnder(c.b, c.share))
    elseif c.kind == "range" then
        if not Present(c.unit) then
            if g[1]._plainA ~= 0 then g[1]:SetAlpha(0); g[1]._plainA = 0 end
            return
        end
        local ok, inRange, checked = RangeOf(c.unit)
        if not ok then
            if g[1]._plainA ~= 0 then g[1]:SetAlpha(0); g[1]._plainA = 0 end
            return
        end
        -- Only where the range was checked (else another zone would read as far), and out of it.
        g[1]._plainA, g[2]._plainA = nil, nil
        GateBool(g[1], checked, 1, 0)
        GateBool(g[2], inRange, 0, 1)
    elseif c.kind == "plain" then
        local a = plainRed and 1 or 0
        if g[1]._plainA ~= a then g[1]:SetAlpha(a); g[1]._plainA = a end
    elseif c.kind == "deadOther" then
        local a = ((PL.plain.deadOther or 0) > 0) and 1 or 0
        if g[1]._plainA ~= a then g[1]:SetAlpha(a); g[1]._plainA = a end
    end
end

-- The plain red: a healer dead or offline. Also counts dead non-healers for a yellow SLOW warning.
-- Not drinking.
local function ReadPlain()
    plainRed, plainWhy, plainName = false, nil, nil
    local healers = PL.healerBuf
    for k in pairs(healers) do healers[k] = nil end
    for _, e in ipairs(members) do
        if e.role == "healer" then
            healers[e.unit] = true
            local why
            if Read(_G.UnitIsConnected, e.unit) == false then why = "offline"
            elseif Read(_G.UnitIsDeadOrGhost, e.unit) == true then why = "dead" end
            e.why = why
            if seen.on then
                seen.presentAt[e.unit] = seen.look
                seen.presentIs[e.unit] = (why == nil) and (Read(_G.UnitExists, e.unit) == true)
            end
            if why and not plainRed then plainRed, plainWhy, plainName = true, why, e.name end
        else
            e.why = nil
        end
    end
    local deadOther = 0
    if not BigRaid() then
        for _, unit in ipairs(Units()) do
            local isHealer = healers[unit] == true
                or (healers.player == true and (unit == "player" or Read(_G.UnitIsUnit, unit, "player") == true))
            if not isHealer and Read(_G.UnitExists, unit) == true and Read(_G.UnitIsDeadOrGhost, unit) == true then
                deadOther = deadOther + 1
            end
        end
    end
    PL.plain.red, PL.plain.why, PL.plain.name, PL.plain.deadOther = plainRed, plainWhy, plainName, deadOther
end

-- ---------------------------------------------------------------------------------------------
-- The list beside the light: PullLightList.lua (its rows, PL.FillList, PL.UpdateRows). Its tags are the reason's
-- words under the light too.
-- ---------------------------------------------------------------------------------------------
local TAGS = { dead = "DEAD", offline = "OFFLINE" }

-- ---------------------------------------------------------------------------------------------
-- Building and laying out (out of a fight).
-- ---------------------------------------------------------------------------------------------
local function Style()
    local s = Db().pullStyle
    if s == "list" or s == "dot" then return s end
    return "light"
end
PL.Style = Style
-- Leave room for both lines below the light. The roster grows to the right,
-- then down. Reserve its maximum only for automatic positioning so joining a
-- group or assigning roles never moves a light in the middle of a pull.
anchor.captionExtra = function()
    return Style() == "list" and LIST_GAP + ROW_W + 2 * LIST_PAD or 0
end
anchor.dockSize = function() return FaceSize(Style()) end
anchor.under = function()
    local depth = list and list:IsShown() and (list.height or 0) * (list.rowScale or 1) or 0
    return math.max(LOOK.BELOW, depth - LIGHT_H)
end
anchor.AutoPlace = function(x, y)
    local scale = S.AnchorScale(anchor)
    local width, height = FaceSize(Style())
    local left, right = math.max(width, LOOK.ROLE_W) / 2, width / 2 + anchor.captionExtra()
    right = math.max(left, right)
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    local top = S.AutoTop(sh)
    local edge = Plain(sw) and type(sw) == "number" and sw >= 480 and (sw / 2 - 12) / scale
    local toolbar = (Db().largeText and 384 or 360) / scale
    if edge then x = math.max(x, math.ceil(left - edge)) end
    -- Reserve the whole roster above the warnings. Move to the outside of
    -- the toolbar when possible. The lamp stays put as healers join or leave.
    if Style() == "list" and edge and top then
        if (x + right) * scale > -156 * ns.GlobalScale() then x = math.floor(edge - right) end
        local highest = (x + right <= -toolbar or x - left >= toolbar) and sh / 2 - 12 or top
        y = math.min(math.floor(highest / scale - height / 2), math.max(y, PL.maxListHeight - height / 2))
    end
    -- Either side can run under the toolbar when the roster is wide.
    if top and x + right > -toolbar and x - left < toolbar then
        y = math.min(y, math.floor(top / scale - height / 2))
    end
    local bar = S.anchors.consumables
    if not (bar and Db().consumables and not ns.WarningsOnly()
        and ns.LayoutAuto("consumablesX", "consumablesY", bar.key)) then return x, y end
    local bx, by = S.AnchorPlace(bar)
    local ratio = S.AnchorScale(bar) / scale
    local barLeft, barTop = (bx - bar.w / 2) * ratio, (by + bar.h / 2) * ratio
    local bottom = height / 2 + LOOK.BELOW
    if Style() == "list" then
        bottom = math.max(bottom, PL.maxListHeight - height / 2)
    end
    local gap = 8 / scale
    if x + right + gap > barLeft and x - left - gap < (bx + bar.w / 2) * ratio and y - bottom < barTop + gap then
        local side, above = math.floor(barLeft - right - gap), math.ceil(barTop + gap + bottom)
        if not (edge and top) then return x, above end
        if side - left >= -edge then
            x = side
        elseif (above + height / 2) * scale <= top then
            y = above
        elseif (above + height / 2) * scale <= sh / 2 - 32 and edge - left - right >= toolbar then
            x, y = math.floor(-toolbar - right), above
        else
            -- A tall column and a full roster may not fit on the same side of
            -- a compact UI. The opposite outer edge leaves the centre free.
            x = math.floor(edge - right)
            local highest = x - left < toolbar and top or sh / 2 - 12
            if Style() == "list" then y = math.max(y, PL.maxListHeight - height / 2) end
            y = math.min(y, math.floor(highest / scale - height / 2))
        end
    end
    return x, y
end
-- "list" and "light" share one shape: switching between them makes no frame.
local function Shape() return Style() == "dot" and "dot" or "tall" end

local function Build()
    if root and light.shape == Shape() then return true end
    if Locked() then return false end
    local holder = S.AnchorFrame(anchor)
    if not root then
        root = CreateFrame("Frame", "HIVECombatPullLight", holder)
        root:Hide()
        root:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
        root:SetSize(1, 1)
        -- The light arrives with a pop (1.08 to 1 in 0.12 s) as it comes into sight.
        ns.UI.AddPop(root)
        PL.root = root
        list = CreateFrame("Frame", nil, root)
        list:SetSize(ROW_W + 2 * LIST_PAD, ROW_H + 2 * LIST_PAD)
        -- The material (key, ink 0.94, the rule) and in the guard's blue (mana is a resource) the
        -- link bridging the 6 unit gap to the housing, on the yellow lamp's line (y 39..41).
        ns.UI.Slab(list, { alpha = 0.94, rule = true })
        local listLink = Solid(list, "BORDER", ns.UI.SIGNAL.guard.line, 2)
        listLink:SetPoint("RIGHT", list, "TOPLEFT", 0, -(PAD + LAMP * 1.5 + GAP))
        listLink:SetSize(LIST_GAP, 2)
        PL.list = list
        -- Status text on fixed row 1 (DEAD / OFFLINE / DEAD ×N, or SET ROLES when no status stands) plus two
        -- fixed-position role buttons built once OOC (row 1 hit button + row 2 SET ROLES button 16 lower)
        -- so combat never moves frames and DEAD + SET ROLES never overlap mid-fight. Texts 12.
        reason = Text(root, LOOK.REASON, DIM)
        PL.reason = reason
        local function ToggleFlyout()
            if Locked() or not PL.needRoles or Style() == "list" then return end
            PL.flyout = not PL.flyout
            PL.FillList(false)
            if PL.flyout then PL.UpdateRows(false) end
            for _, c in ipairs(light.copies.yellow) do
                if c.warn then PlaceWarn(c.warn, light.frame, light.style, light.warnW) end
            end
        end
        local function MakeRoleBtn(lbl, alwaysResetDim)
            local btn = CreateFrame("Button", nil, root)
            btn:SetSize(LOOK.ROLE_W, LOOK.ROLE_H)
            btn:EnableMouse(false)
            if not lbl then
                lbl = Text(btn, LOOK.REASON, DIM)
                lbl:SetText("SET ROLES")
                PL.roleText = lbl
            end
            btn:SetScript("OnClick", ToggleFlyout)
            btn:SetScript("OnEnter", function(self)
                if not (PL.needRoles and Style() ~= "list" and not Locked()) then return end
                -- Gold on the hover: "do something here" (the "now" signal).
                local now = ns.UI.SIGNAL.now.text
                lbl:SetTextColor(now[1], now[2], now[3])
                if lbl == reason then PL.uiState.rCol = now end
                local tip = _G.GameTooltip
                if tip then
                    tip:SetOwner(self, "ANCHOR_RIGHT")
                    ns.UI.TipTitle(tip, "SET ROLES")
                    ns.UI.TipLine(tip, L.PULL_ROLE_TIP)
                    tip:Show()
                end
            end)
            btn:SetScript("OnLeave", function()
                if _G.GameTooltip then _G.GameTooltip:Hide() end
                if alwaysResetDim or PL.needRoles then
                    lbl:SetTextColor(DIM[1], DIM[2], DIM[3])
                    if lbl == reason then PL.uiState.rCol = DIM end
                end
            end)
            btn:Hide()
            return btn
        end
        PL.reasonTopBtn = MakeRoleBtn(reason, false)
        PL.reasonBtn = MakeRoleBtn(nil, true)
    end
    -- A new shape: the faces anew; the old ones go out of sight and out of the pool.
    if light.frame then
        ClearCopies()
        light.base:Hide()
        light.frame:Hide()
    end
    light.shape = Shape()
    light.style = light.shape == "dot" and "dot" or "list"
    local w, h = FaceSize(light.style)
    light.frame = CreateFrame("Frame", nil, root)
    light.frame:SetSize(w, h)
    light.frame:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
    light.base = Face(light.frame, "green", light.style)
    light.base:SetPoint("TOPLEFT", light.frame, "TOPLEFT", 0, 0)
    light.base.Lift(light.frame:GetFrameLevel() + RANK.green)
    -- The fight's dim: each face's own shade over its housing and unlit lenses (PL.Shade); light.dimOn says it.
    light.dimOn = nil
    -- The preview's blink: a cover with no gates (the preview has no pull's answers to hold).
    light.demoBlink = RedCover(light.frame, light.style)
    light.demoBlink:SetPoint("TOPLEFT", light.frame, "TOPLEFT", 0, 0)
    light.demoBlink:SetFrameLevel(light.frame:GetFrameLevel() + RANK.red + 8)
    reason:ClearAllPoints()
    if light.shape == "dot" then
        reason:SetPoint("TOPLEFT", light.frame, "BOTTOMLEFT", 3, -3)
    else
        reason:SetPoint("TOP", light.frame, "BOTTOM", 0, -3)
    end
    if PL.reasonTopBtn then
        PL.reasonTopBtn:ClearAllPoints()
        if light.shape == "dot" then
            PL.reasonTopBtn:SetPoint("TOPLEFT", light.frame, "BOTTOMLEFT", 0, -2)
        else
            PL.reasonTopBtn:SetPoint("TOP", light.frame, "BOTTOM", 0, -2)
        end
        PL.reasonTopBtn.rowY = -2
    end
    if PL.reasonBtn then
        -- Row 2 a whole row (16) under row 1: a 12 text in each, never on each other.
        local rowY = -2 - LOOK.ROLE_H
        PL.reasonBtn:ClearAllPoints()
        if light.shape == "dot" then
            PL.reasonBtn:SetPoint("TOPLEFT", light.frame, "BOTTOMLEFT", 0, rowY)
        else
            PL.reasonBtn:SetPoint("TOP", light.frame, "BOTTOM", 0, rowY)
        end
        PL.roleText:ClearAllPoints()
        PL.roleText:SetPoint(light.shape == "dot" and "LEFT" or "CENTER", PL.reasonBtn, light.shape == "dot" and "LEFT" or "CENTER", light.shape == "dot" and 3 or 0, 0)
        PL.reasonBtn.rowY = rowY
    end
    list:ClearAllPoints()
    list:SetPoint("TOPLEFT", light.frame, "TOPRIGHT", LIST_GAP, 0)
    return true
end

-- The list is an ordinary addon frame. On roster changes only its existing
-- rows are fitted to the space measured out of combat. The lamp stays put.
local function FitRoster()
    local depth, room = rawget(list, "height") or 0, rawget(list, "room")
    local fit = room and depth > 0 and math.min(1, math.max(0.5, room / depth)) or 1
    if list.rowScale ~= fit then
        list.rowScale = fit
        list:SetScale(fit)
    end
end

-- The anchor is the light's own size, whatever the list beside it holds (so that the light stands
-- still also while the list changes): the list hangs on its right.
local function Layout()
    if not root then return end
    local scale = S.AnchorScale(anchor)
    local units = scale / math.max(0.05, anchor._appliedScale or scale)
    root:SetScale(units)
    local w, h = FaceSize(light.style)
    root:SetSize(w, h)
    local holder = S.AnchorFrame(anchor)
    if not Locked() then
        holder:SetSize(w * units, h * units)
        if anchor.mover then anchor.mover:SetAllPoints(holder) end
        list.room = nil
        if Style() == "list" and ns.LayoutAuto("pullLightX", "pullLightY", anchor.key) then
            local _, y = S.AnchorPlace(anchor)
            local floorY = -8
            local warnTop = S.WarnColumnTop and S.WarnColumnTop(anchor)
            if warnTop then floorY = math.max(floorY, warnTop + 8) end
            list.room = math.max(0, y + h / 2 - floorY / scale)
        end
        FitRoster()
        if S.SyncWarnBudget then S.SyncWarnBudget() end
        for _, c in ipairs(light.copies.yellow) do
            if c.warn then PlaceWarn(c.warn, light.frame, light.style, light.warnW) end
        end
    end
end

-- Everything anew from the group: members, conditions, copies, the list. Out of a fight; asked for in one, it
-- waits for the fight's end.
local function Rebuild()
    if Locked() then
        pending = true
        if not root then return false end
        -- In a fight nothing is made; but a unit token may now be someone else (one left, the raid was sorted), so
        -- the group is read anew at once onto the copies and rows that stand. What lacks a copy waits for the end.
        if reread then
            reread = false
            ReadMembers()
            BuildConditions()
            Bind()
            PL.FillList(false)
            FitRoster()
            if PL.TicketCopies and (Db().pullRoast or Db().pullFlash) then PL.TicketCopies() end
        end
        return true
    end
    pending, reread = false, false
    if not Build() then return false end
    if unlocked and not (Grouped() and InstanceKind()) then
        for i = #members, 1, -1 do members[i] = nil end
        for i = #conditions, 1, -1 do conditions[i] = nil end
        Bind()
        PL.FillList(true)
    else
        ReadMembers()
        if not PL.needRoles then PL.flyout = false end
        BuildConditions()
        Bind()
        PL.FillList(false)
        if ns.Plates and ns.Plates.RefreshRoles then
            local sig = PL.sigBuf
            for i = #sig, 1, -1 do sig[i] = nil end
            for i, mem in ipairs(members) do
                sig[i] = (mem.unit or "") .. ":" .. (mem.unknown and "?" or (mem.role or ""))
            end
            local stamp = table.concat(sig, ",")
            if PL._platesRoleSig ~= stamp then
                PL._platesRoleSig = stamp
                ns.Plates.RefreshRoles()
            end
        end
    end
    Layout()
    light.dimOn = nil
    if PL.TicketCopies and (Db().pullRoast or Db().pullFlash) then PL.TicketCopies() end
    return true
end
PL.Rebuild = Rebuild

-- ---------------------------------------------------------------------------------------------
-- The tick: every condition from the game anew; the fight's look.
-- ---------------------------------------------------------------------------------------------
local blinkUntil, blinkOn, blinkNext, blinkDemo = 0, false, 0, false
-- The red lamp blinks from now on for so long (the card and its preview, PullLightCard.lua); demo: the preview's
-- cover with no gates.
function PL.Blink(now, length, demo)
    blinkUntil, blinkNext, blinkDemo = now + length, now, demo
    if driver then driver:Show() end
end
local function SetBlink(on)
    if blinkOn == on then return end
    blinkOn = on
    for _, c in ipairs(light.copies.red) do if c.blink then c.blink.cover:SetShown(on) end end
    if light.demoBlink then light.demoBlink:SetShown(on and blinkDemo) end
end

-- "Dim in a fight": every face's and every blink cover's shade over its housing and unlit lenses; the
-- lit lens and the word stay whole, the list goes to 0.85 (text never lower); the reason (DEAD, OFFLINE, SET ROLES on
-- row 1), SET ROLES on row 2 beside a DEAD and the OUT OF RANGE banner stay whole: they are warnings and hints, in either
-- row alike.
local function SetDim(on)
    on = on == true
    if light.dimOn == on then return end
    light.dimOn = on
    local function Shade(f) if f and f.shade then f.shade:SetShown(on) end end
    Shade(light.base)
    Shade(light.demoBlink)
    for _, state in ipairs(PL.STATES_YR) do
        for _, c in ipairs(light.copies[state]) do
            Shade(c.face)
            if c.blink then Shade(c.blink.cover) end
        end
    end
    if list then list:SetAlpha(on and LOOK.LIST_DIM or 1) end
end

local shownNow = false
function PL.ShownNow() return shownNow end   -- the card asks (PullLightCard.lua)
local since = 0   -- seconds since the driver's last tick (set high to tick at once)
local function Update(now)
    PL.EndLook()
    -- The card follows its plate whether the light shows or not (else, hidden in a fight, it stays).
    PL.Follow()
    local want, why = Wanted()
    PL.why = why
    local inFight = S.inCombat == true
    local mode = Db().pullCombat
    if want and inFight and mode == "hide" and not unlocked then want, PL.why = false, "hidden in combat" end
    if not inFight then PL.shownBefore = want end
    -- For /hc check: the light shown or not and why, noted only as it changes (a field: no new local here).
    if PL._lastWant ~= want or PL._lastWhy ~= PL.why then
        PL._lastWant, PL._lastWhy = want, PL.why
        local word = want and "light shown" or ("light hidden: " .. tostring(PL.why))
        if PL.noted ~= word then PL.noted = word; S.Note(m, word) end
    end
    if not want then
        if root and root:IsShown() then root:Hide() end
        shownNow = false
        if PL.why ~= "hidden in combat" then PL.ClearInactive() end
        if blinkUntil > now then
            if now >= blinkNext then
                blinkNext = now + BLINK_STEP
                SetBlink(not blinkOn)
            end
        elseif blinkOn then
            SetBlink(false)
        end
        if driver and not unlocked and not blinkOn and blinkUntil <= now
            and not (PL.CardShown and PL.CardShown()) then
            local sleep = Db().pullLight == "off" or not (Grouped() and InstanceKind())
                or PL.why == "hidden in combat"
            if not sleep and PL.why == "not tanking" then
                -- Sleep non-tanks immediately (events wake on role/stance/roster/option changes).
                -- Keep polling OOC only for an unassigned non-Prot Paladin who may toggle Righteous Fury.
                local cls = ns.PlayerClass()
                local role = cls == "PALADIN" and Read(_G.UnitGroupRolesAssigned, "player") or nil
                sleep = inFight or cls ~= "PALADIN" or role == "HEALER" or role == "DAMAGER"
            end
            if sleep then driver:Hide() end
        end
        return
    end
    if not root or light.shape ~= Shape() or pending then
        -- In a fight a change waits (nothing is made there); what was built goes on meanwhile.
        if not Rebuild() and not root then return end
    end
    if not shownNow then
        shownNow = true
        root:Show()
        ns.UI.Arrive(root)
    end
    local sample = unlocked and not (Grouped() and InstanceKind())
    PL.BeginLook()
    if not sample then ReadPlain() end
    for _, c in ipairs(conditions) do Apply(c) end
    -- Status text (DEAD / OFFLINE / DEAD ×N) and clickable SET ROLES action stay independent so a dead
    -- non-healer never disappears behind SET ROLES in a manual group.
    local deadOther = (not sample and PL.plain.deadOther) or 0
    local showReason = false
    local rText, rCol = "", nil
    if plainWhy and Style() ~= "list" then
        rText, rCol, showReason = TAGS[plainWhy] or "", STATE_TEXT.red, true
    elseif deadOther > 0 and not plainRed and not sample then
        rText, rCol, showReason = deadOther > 1 and ("DEAD ×" .. deadOther) or "DEAD", STATE_TEXT.yellow, true
    elseif PL.needRoles == true and not sample then
        rText, rCol = "SET ROLES", DIM
    end
    if PL.uiState.rText ~= rText then
        PL.uiState.rText = rText
        reason:SetText(rText)
    end
    if rCol and PL.uiState.rCol ~= rCol then
        PL.uiState.rCol = rCol
        reason:SetTextColor(rCol[1], rCol[2], rCol[3])
    end
    local showRoles = PL.needRoles == true and not sample and not (plainWhy and Style() ~= "list")
    local canFlyout = showRoles and Style() ~= "list" and not Locked()
    if PL.reasonTopBtn then
        local topShown = showRoles and not showReason
        local topMouse = canFlyout and not showReason
        if PL.uiState.topShown ~= topShown then
            PL.uiState.topShown = topShown
            PL.reasonTopBtn:SetShown(topShown)
            if not topShown and PL.uiState.rCol == ns.UI.SIGNAL.now.text then PL.uiState.rCol = nil end
        end
        if PL.uiState.topMouse ~= topMouse then PL.uiState.topMouse = topMouse; PL.reasonTopBtn:EnableMouse(topMouse) end
    end
    if PL.reasonBtn then
        local separate = showRoles and showReason
        local sepMouse = canFlyout and separate
        if PL.uiState.sepShown ~= separate then PL.uiState.sepShown = separate; PL.reasonBtn:SetShown(separate) end
        if PL.uiState.sepMouse ~= sepMouse then PL.uiState.sepMouse = sepMouse; PL.reasonBtn:EnableMouse(sepMouse) end
    end
    if list and list:IsShown() then PL.UpdateRows(sample) end
    PL.EndLook()
    if not sample and not inFight and not Locked() and PL.Roles then
        PL.Roles.StepInspect(now)
    end
    SetDim(inFight and mode == "dim" and not unlocked)
    if blinkUntil > now then
        if now >= blinkNext then
            blinkNext = now + BLINK_STEP
            SetBlink(not blinkOn)
        end
    elseif blinkOn then
        SetBlink(false)
    end
end
PL.Update = Update

-- ---------------------------------------------------------------------------------------------
-- RAN A RED, the pull and its card: PullLightCard.lua (PL.FightBegins, PL.Follow, PL.TicketCopies). The fight's
-- start and end here, where the light's own state is.
-- ---------------------------------------------------------------------------------------------
function PL.ShouldWake()
    if unlocked or shownNow or blinkOn or (PL.CardShown and PL.CardShown()) then return true end
    local db = Db()
    if db.pullLight == "off" or not (Grouped() and InstanceKind()) then return false end
    if db.pullLight == "always" or Tanking() then return true end
    if not S.inCombat and ns.PlayerClass() == "PALADIN" then
        local role = Read(_G.UnitGroupRolesAssigned, "player")
        if role ~= "HEALER" and role ~= "DAMAGER" then return true end
    end
    return false
end

function PL.WantsCastEvents()
    local db = ns.db
    if not db or db.pullLight == "off" then return false end
    local alerts = db.pullRoast or db.pullFlash or (db.pullHorn ~= false and db.sndPull ~= nil and db.sndPull ~= "none")
    if not alerts then return false end
    return shownNow or PL.shownBefore == true or unlocked or db.pullLight == "always" or Tanking()
end

function m.OnCombat(_, entering)
    if PL.Roles then PL.Roles.OnCombat(entering) end
    if entering then
        if PL.flyout then
            PL.flyout = false
            if list and Style() ~= "list" then list:Hide() end
        end
        -- Before any tick of the fight: the card made ready, decided a moment later (PullLightCard.lua).
        PL.FightBegins()
    else
        tankSeen = tankSeen and InstanceKind() ~= nil
        since = TICK_HIDDEN
        if SyncRoleEvents then SyncRoleEvents() end
    end
    if driver and PL.ShouldWake() then
        driver:Show()
    end
end

function PL.MarkRolesDirty()
    pending, reread, PL._stale = true, true, true
    since = TICK_HIDDEN
    if driver and PL.ShouldWake() then
        driver:Show()
    end
end

-- ---------------------------------------------------------------------------------------------
-- Driver: a tick while shown, a slower look while not; sleeps completely when off or solo outside instances.
-- ---------------------------------------------------------------------------------------------
driver = CreateFrame("Frame", "HIVECombatPullDriver")
driver:Hide()
PL.driver = driver
driver:SetScript("OnUpdate", function(_, elapsed)
    since = since + (elapsed or 0)
    local step
    if shownNow then
        if blinkUntil > 0 and blinkUntil > ns.Now() then step = TICK_BLINK
        elseif S.inCombat and Db().pullCombat == "dim" then step = 0.5
        else step = TICK_SHOWN end
    else
        step = TICK_HIDDEN
    end
    if since < step then return end
    since = 0
    if not ns.db then driver:Hide(); return end
    local ok, err = pcall(Update, ns.Now())
    if not ok then PL.Fault("tick", err) end
end)

-- A fault in the driver or a timer, kept for /hc check (Events.lua's ns.NoteError where there).
function PL.Fault(where, err)
    local text = "pull " .. where .. ": " .. (ns.ErrorText and ns.ErrorText(err) or tostring(err))
    PL.error = text:sub(1, 60)
    if ns.NoteError then ns.NoteError("pull " .. where, err) else S.lastError = text end
end

local GROUP_EVENTS = { "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }
local OPTIONAL = { "PLAYER_ROLES_ASSIGNED", "UPDATE_SHAPESHIFT_FORM" }
local events = CreateFrame("Frame")
SyncRoleEvents = function()
    if Locked() then return end
    local R = PL.Roles
    local active = ns.db ~= nil and Db().pullLight ~= "off" and Grouped() and InstanceKind() ~= nil
    local wantCasts = active and R ~= nil and R.watchCasts == true
    local wantInspect = active and R ~= nil and (R.watchCasts == true or #R.inspectQueue > 0 or R.pending ~= nil)
    if PL._castEvt ~= wantCasts then
        PL._castEvt = wantCasts
        if wantCasts then pcall(events.RegisterEvent, events, "UNIT_SPELLCAST_SUCCEEDED")
        else pcall(events.UnregisterEvent, events, "UNIT_SPELLCAST_SUCCEEDED") end
    end
    if PL._inspEvt ~= wantInspect then
        PL._inspEvt = wantInspect
        if wantInspect then pcall(events.RegisterEvent, events, "INSPECT_READY")
        else pcall(events.UnregisterEvent, events, "INSPECT_READY") end
    end
end
events:SetScript("OnEvent", function(_, event, arg1, _, arg3)
    if not ns.db then return end
    local zone = event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_ENTERING_WORLD"
    if zone and tankSeen and not InstanceKind() then tankSeen = false end
    if ns.db.pullLight == "off" then return end
    if event == "INSPECT_READY" then
        if PL.Roles then PL.Roles.OnInspectReady(arg1) end
        return
    end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if PL.Roles then PL.Roles.OnUnitCast(arg1, arg3) end
        return
    end
    if zone or event == "GROUP_ROSTER_UPDATE" then
        if not (Grouped() and InstanceKind()) then PL.ClearInactive() end
    elseif event == "PLAYER_ROLES_ASSIGNED" then
        if ns.Reminders and ns.Reminders.Refresh then
            ns.Reminders.Refresh("roles")
        end
    end
    if event == "UPDATE_SHAPESHIFT_FORM" then
        Tanking()
        if driver and PL.ShouldWake() then
            since = TICK_HIDDEN
            driver:Show()
        end
        return
    end
    pending, reread, PL._stale = true, true, true
    -- At once where the light is not shown yet, or in a fight (a unit token may be someone else now). Shown out of a
    -- fight, the next tick (0.2 s) builds anew: a raid forming fires the roster event many times a second, and each
    -- frame rebuilt the whole group.
    if not shownNow or S.inCombat then since = TICK_HIDDEN end
    if driver then
        if PL.ShouldWake() then
            driver:Show()
        else
            driver:Hide()
        end
    end
end)
ns.Start({
    register = function()
        local all = ns.Listen(events, GROUP_EVENTS)
        -- Not every client has these; one missing must not hold the others' start (Core.lua, ns.Start).
        for _, e in ipairs(OPTIONAL) do pcall(events.RegisterEvent, events, e) end
        return all
    end,
})

-- A setting changed (Specs.lua, S.OnOption), the talents read: the light anew.
local function StopLight()
    if PL.StopAlerts then PL.StopAlerts() end
    blinkUntil, blinkDemo = 0, nil
    SetBlink(false)
    PL.shownBefore = false
    Update(ns.Now())
end
function m.OnProfile()
    pending, PL._stale = true, true
    since = TICK_HIDDEN
    PL.uiState.rText, PL.uiState.rCol = nil, nil
    if Db().pullLight == "off" then StopLight(); return end
    if driver then
        if PL.ShouldWake() then
            driver:Show()
        else
            pcall(Update, ns.Now())
        end
    end
end
function m.OnOptionCombat()
    if Db().pullLight == "off" then StopLight(); return end
    since = TICK_HIDDEN
    if driver then
        if PL.ShouldWake() then
            driver:Show()
        end
        pcall(Update, ns.Now())
    end
end

anchor.OnUnlock = function(on)
    unlocked = on == true
    pending = true
    since = TICK_HIDDEN
    if driver and unlocked then driver:Show() end
    pcall(Update, ns.Now())
end
anchor.OnMove = Layout
anchor.previewWanted = function()
    local mode = Db().pullLight
    return mode == "always" or (mode ~= "off" and Tanking())
end

-- Whether the light can be dragged now (Options.lua, the Placement page's hint).
function PL.Movable() return Db().pullLight ~= "off" end

-- ---------------------------------------------------------------------------------------------
-- /hc check: what the light sees, no name, no amount, no secret.
-- ---------------------------------------------------------------------------------------------
local function TF(v) return v == true and "true" or (v == false and "false" or "nil") end
-- A gate's answer as far as it may be read: true lit, false dark, nil secret or unreadable. A field of PL, not a
-- local: the file's main block stands at its limit of locals.
function PL.GateLit(g)
    local ok, alpha = pcall(function() return g:GetAlpha() end)
    if not (ok and Plain(alpha) and type(alpha) == "number") then return nil end
    return alpha > 0
end

function m.Check(_, add)
    local db = Db()
    local want, why = Wanted()
    local dpsMode = PL.UseDps() and "on" or (BigRaid() and db.pullDps == true and "raid-off" or "off")
    add("mode=" .. tostring(db.pullLight) .. " style=" .. tostring(db.pullStyle) .. " strict=" .. tostring(db.pullStrict)
        .. " dps=" .. dpsMode .. " combat=" .. tostring(db.pullCombat) .. " range=" .. TF(db.pullRange ~= false))
    local changed = {}
    for k, v in pairs(m.defaults) do if db[k] ~= nil and db[k] ~= v then changed[#changed + 1] = k:gsub("^pull", "") .. "=" .. tostring(db[k]) end end
    if db.sndPull ~= nil and db.sndPull ~= ns.DEFAULTS.sndPull then changed[#changed + 1] = "sound=" .. tostring(db.sndPull) end
    table.sort(changed)
    add("changed=" .. (#changed > 0 and table.concat(changed, ","):sub(1, 64) or "none"))
    add("shown=" .. TF(shownNow) .. " wanted=" .. TF(want) .. (why and ("(" .. why .. ")") or "")
        .. (PL.why and PL.why ~= why and (" tick=" .. tostring(PL.why)) or ""))
    add("group=" .. TF(Grouped()) .. " instance=" .. tostring(InstanceKind()) .. " tanking=" .. TF(Tanking())
        .. " bigRaid=" .. TF(BigRaid()))
    -- Not wanted and not standing: the reason above says it all; the card's last decision still counts.
    if not (want or shownNow) then
        if PL.decided then
            add(("decided %.0fs ago: %s"):format(math.min(9999, ns.Now() - PL.decided.at), tostring(PL.decided.why)))
        end
        if PL.error then add("error=" .. PL.error) end
        return
    end
    local h, d, u = 0, 0, 0
    for _, e in ipairs(members) do
        if e.role == "healer" then h = h + 1 elseif e.unknown then u = u + 1 else d = d + 1 end
    end
    add(("members healer=%d dps=%d unknown=%d"):format(h, d, u) .. (PL.needRoles and " needRoles" or ""))
    if PL.Roles and PL.Roles.Summary then
        local rLine, iLine = PL.Roles.Summary()
        if rLine then add(rLine) end
        if iLine then add(iLine) end
    end
    -- What the light counts: each condition by kind; the healers' mana and range, the damage dealers' pairs.
    local kinds = { mana = { red = 0, yellow = 0 }, range = { yellow = 0 }, pair = { red = 0 },
        plain = { red = 0 }, deadOther = { yellow = 0 } }
    local y, r = 0, 0
    for _, c in ipairs(conditions) do
        if c.state == "red" then r = r + 1 else y = y + 1 end
        local k = kinds[c.kind]
        if k and k[c.state] then k[c.state] = k[c.state] + 1 end
    end
    add(("conditions red=%d yellow=%d copies red=%d yellow=%d"):format(r, y, #light.copies.red, #light.copies.yellow))
    add(("manaRed=%d manaYellow=%d range=%d pairs=%d"):format(kinds.mana.red, kinds.mana.yellow, kinds.range.yellow,
        kinds.pair.red))
    -- The colour and why: red known plainly (a healer dead or offline, never the name), else what the gates hold
    -- where the client lets them be read (out of a fight); in a fight the game's own answer, unread.
    local lit = { red = 0, yellow = 0 }
    local unread = 0
    local litWhy = {}
    for _, c in ipairs(conditions) do
        local copy = c.copy
        if copy then
            local on = true
            for _, g in ipairs(copy.gates) do
                local v = PL.GateLit(g)
                if v == nil then on = nil; break end
                if v == false then on = false end
            end
            if on == nil then unread = unread + 1
            elseif on then lit[c.state] = lit[c.state] + 1; litWhy[c.kind] = true end
        end
    end
    local color = plainRed and "red" or (lit.red > 0 and "red" or (lit.yellow > 0 and "yellow"
        or (unread > 0 and "native" or (shownNow and "green" or "off"))))
    local because = plainRed and ("plain:" .. tostring(plainWhy)) or nil
    if not because then
        local kindsLit = {}
        for kind in pairs(litWhy) do kindsLit[#kindsLit + 1] = kind end
        table.sort(kindsLit)
        because = #kindsLit > 0 and table.concat(kindsLit, "+") or (unread > 0 and "gates unread" or "none")
    end
    add("color=" .. color .. " why=" .. because .. (" lit red=%d yellow=%d unread=%d"):format(lit.red, lit.yellow, unread))
    -- The healers' range where the client answers it plainly: in, out, unchecked or unread. Counts only.
    local rIn, rOut, rUnk = 0, 0, 0
    for _, e in ipairs(members) do
        if e.role == "healer" and not e.self then
            local ok, inRange, checked = Call(_G.UnitInRange, e.unit)
            if ok and Plain(inRange) and Plain(checked) and checked == true then
                if inRange == true then rIn = rIn + 1 else rOut = rOut + 1 end
            else rUnk = rUnk + 1 end
        end
    end
    add(("healerRange in=%d out=%d unread=%d"):format(rIn, rOut, rUnk))
    add("curve=" .. ((_G.C_CurveUtil and Enum and Enum.LuaCurveType) and "yes" or "no")
        .. " power%=" .. (type(_G.UnitPowerPercent) == "function" and "yes" or "no")
        .. " fromBool=" .. ((root and type(root.SetAlphaFromBoolean) == "function") and "yes" or "no"))
    -- The light itself: built, its shape, dimmed in a fight, blinking, the anchor moved, unlocked.
    local moved = db.pullLightX ~= ns.DEFAULTS.pullLightX or db.pullLightY ~= ns.DEFAULTS.pullLightY
    add("frame=" .. (root and (root:IsShown() and "shown" or "hidden") or "notBuilt") .. " shape=" .. tostring(light.shape)
        .. " dim=" .. TF(light.dimOn == true) .. " blink=" .. TF(blinkOn)
        .. " anchor=" .. (moved and "moved" or "default") .. " unlocked=" .. TF(unlocked))
    -- What the dim covers now, the list's alpha, the OUT OF RANGE banners (bound, side, width)
    -- and the card's last width (from its plain text, 360 at least).
    local oor, side = 0, "-"
    for _, c in ipairs(light.copies.yellow) do
        if c.warn and c.warn:IsShown() then oor, side = oor + 1, tostring(c.warn.side) end
    end
    add(("look dim=%s list=%.2f oor=%d side=%s w=%d card w=%d"):format(light.dimOn and "housing+unlit" or "off",
        light.dimOn and LOOK.LIST_DIM or 1, oor, side, light.warnW or 0, PL.ticket and PL.ticket.w or 0))
    -- The card (the penalty): on/off, flash, sound, cards so far, the last fight start's decision and why.
    add("plain red=" .. TF(plainRed) .. (plainWhy and ("(" .. plainWhy .. ")") or "")
        .. " deadO=" .. tostring(PL.plain.deadOther or 0) .. " fly=" .. (PL.flyout and "T" or "F")
        .. " cards=" .. PL.cards .. " r=" .. (db.pullRoast ~= false and "T" or "F")
        .. " f=" .. (db.pullFlash ~= false and "T" or "F")
        .. " s=" .. ((db.sndPull and db.sndPull ~= "none") and "T" or "F")
        .. " horn=" .. (db.pullHorn ~= false and "T" or "F"))
    if PL.decided then
        add(("decided %.0fs ago: %s"):format(math.min(9999, ns.Now() - PL.decided.at), tostring(PL.decided.why)))
    end
    if PL.last then add(("last card %.0fs ago known=%s why=%s"):format(ns.Now() - PL.last.at, TF(PL.last.known), PL.last.why)) end
    if PL.error then add("error=" .. PL.error) end
end

-- ---------------------------------------------------------------------------------------------
-- For the parts split off (this file's main chunk is near Lua 5.1's limit of 200 locals): the list
-- (PullLightList.lua), the card (PullLightCard.lua) and the options page (PullLightPage.lua) take the light's
-- helpers and measures from here, one table, so that none of them costs a local. They add their own to it.
-- ---------------------------------------------------------------------------------------------
PL.share = {
    Db = Db, Locked = Locked, Call = Call, Read = Read, Saved = Saved,
    Present = Present, Usable = Usable, ManaUnder = ManaUnder, Gate = Gate, GateBool = GateBool,
    Solid = Solid, Text = Text, Box = Box, Lamp = Lamp, ClassColor = ClassColor,
    SHAPES = SHAPES, STATE_COLOR = STATE_COLOR, STATE_TEXT = STATE_TEXT, LOOK = LOOK, DIM = DIM, ORDER = ORDER,
    TAGS = TAGS, MANA = MANA, HOUSING = HOUSING,
    PAD = PAD, LAMP = LAMP, GAP = GAP, LIST_GAP = LIST_GAP, LIST_PAD = LIST_PAD, ROW_W = ROW_W, ROW_H = ROW_H,
    ROW_GAP = ROW_GAP,
}

return PL
