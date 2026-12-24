-- Tanks.lua: the warrior's and the bear's tank tiles.
--
-- What it shows, and from what:
--   * T1 taunt tile: Taunt (warrior) or Growl (bear) under a TAUNT plaque, the reserves beside it
--     (Mocking Blow and Challenging Shout; Challenging Roar). Readiness is isActive of the spell's cooldown
--     and the player's own casts (Specs.lua, S.Ready); the sweep and its seconds are the game's own
--     (S.Sweep, a duration object never read). No off-tank red: a warrior's Taunt is a button pressed on
--     purpose.
--   * RESISTED under TAUNT, MOCKING BLOW or GROWL: a card when a line in HIVE's colour of a missed spell
--     (SPELL_MISSED_*) comes in the very frame of the player's own Taunt, Mocking Blow or Growl, and no
--     other own cast of that frame could own it; a line that names its spell needs no frame. The line is
--     never read: its colour is the event (Events.lua), the card draws no amount.
--   * T3 Shield Block: the cast sets Forever's two charges (in the logs: two stacks as it goes up,
--     3.4 s in the median), every BLOCK or BLOCK_REDUCED on the player (UNIT_COMBAT, plain in a fight)
--     takes one, the last ends it (wowsims); without a block it runs out after 7 s, its
--     aura's time (spells_auto_gen.go 2565), and taking the shield off ends it; its cooldown is 5 s.
--   * The warrior's Revenge field (option warriorRevenge, on for a new install): reactive proc beside the reserves,
--     lit and glowing only when a dodge, parry or block makes it usable, with the game's sweep on its 5 s cooldown.
--   * The bear's Lacerate field (talent Lacerate only): the game's own aura container on the target,
--     harmful auras of the player's by spell ID, its stacks drawn by the game and never read
--     (Blizzard_CustomAuraContainer.lua:79-85: "Spell ID matching is only permitted for ... harmful buffs
--     on non-assistable units"; Catnip measured Lacerate on the target).
--
-- When a tank is a tank (probe 8):
--   * warrior: Shield Slam or Defiance learned, and in Defensive Stance. The stance is the active form's
--     spell (GetShapeshiftForm, GetShapeshiftFormInfo: texture, isActive, isCastable, spellID, as
--     Blizzard_ActionBar/Shared/StanceBar.lua:70 reads it) by its rank list, else the form's ID
--     (GetShapeshiftFormID 18). A stance that cannot be read in a fight falls back on a shield in the
--     off hand (GetInventoryItemID 17, equip location INVTYPE_SHIELD, as Events.lua reads it).
--   * bear: Bear Form or Dire Bear Form active, the same way (form ID 5, or 8 for Dire Bear Form in the
--     classic clients). Nothing else stands in for it: a druid in another form is no bear.
-- Whatever cannot be read keeps quiet and is named in /hc check.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain = ns.Plain
local L = ns.L
local INK = S.INK   -- obsidian (UI.COLOR.ink; its fallback in Specs.lua)

local TK = {}
ns.Tanks = TK

S.Text({
    PAGE_WARRIOR_TANKING = { "Protection", "Schutz" },
    PAGE_DRUID_TANKING = { "Feral (Bear)", "Wilder Kampf (Bär)" },
    PAGE_SUB_WARRIOR_TANKING = { "Taunts, Shield Block and warnings", "Spott, Schildblock und Warnungen" },
    PAGE_SUB_DRUID_TANKING = { "Growl, nameplates and cooldowns", "Knurren, Namensplaketten und Cooldowns" },
    SEC_TANKING_WARRIOR = { "Warrior · Protection", "Krieger · Schutz" },
    SEC_TANKING_DRUID = { "Druid · Feral (Bear)", "Druide · Wilder Kampf (Bär)" },
    TANK_SEC_TAUNT = { "Taunt", "Spott" },
    TANK_SEC_GROWL = { "Growl", "Knurren" },
    TANK_SEC_PLATES = { "At the Nameplates", "An den Namensplaketten" },
    TANK_SEC_BLOCK = { "Shield Block", "Schildblock" },
    TANK_AUTO = { "Auto", "Auto" },
    TANK_ON = { "On", "An" },
    TANK_OFF = { "Off", "Aus" },
    TANK_TAUNT_TILE = { "Taunt Tile", "Spott-Kachel" },
    TANK_TAUNT_TILE_TIP = {
        "Taunt, Mocking Blow and Challenging Shout, in Defensive Stance. Mocking Blow still needs Battle Stance.",
        "Spott, Spöttischer Schlag und Herausforderungsruf, in Verteidigungshaltung. Spöttischer Schlag braucht "
            .. "trotzdem Kampfhaltung.",
    },
    TANK_REVENGE = { "Revenge", "Rache" },
    TANK_REVENGE_TIP = {
        "Lights up next to the taunt tile when you can use it.",
        "Leuchtet neben der Spott-Kachel auf, sobald du es benutzen kannst.",
    },
    TANK_TAUNT_CARD = { "Failed Taunts", "Verfehlter Spott" },
    TANK_TAUNT_CARD_TIP = {
        "A card when Taunt or Mocking Blow fails. Needs the HIVE combat log.",
        "Eine Karte, wenn Spott oder Spöttischer Schlag danebengeht. Braucht den HIVE-Kampflog.",
    },
    TANK_LOOSE = { "Loose Enemies", "Lose Gegner" },
    TANK_LOOSE_TIP = {
        "A small ! on enemies that left you for someone else. Raids need tank roles or main tank marks for this.",
        "Ein kleines ! an Gegnern, die von dir zu jemand anderem gelaufen sind. Im Raid braucht es Tankrollen oder "
            .. "Maintank-Markierungen.",
    },
    TANK_BLOCK = { "Shield Block", "Schildblock" },
    TANK_BLOCK_TIP = {
        "Gold when it's ready, green while it's up, with charges in the corner. Charges can lag a moment.",
        "Gold, wenn er bereit ist, grün, solange er läuft, Ladungen in der Ecke. Die Ladungen hängen manchmal kurz "
            .. "nach.",
    },
    TANK_SHIELD_WARN = { "Shield Warning", "Schild-Warnung" },
    TANK_SHIELD_WARN_TIP = {
        "NO SHIELD in Defensive Stance without one, SHIELD ON when a DPS warrior still carries one.",
        "NO SHIELD in Verteidigungshaltung ohne Schild, SHIELD ON, wenn du als DPS noch eins trägst.",
    },
    TANK_REND = { "No Rend", "Kein Verwunden" },
    TANK_REND_TIP = {
        "In Defensive Stance. Gone below 20% target health.",
        "In Verteidigungshaltung. Unter 20 % Zielleben ist Schluss.",
    },
    TANK_GROWL_TILE = { "Growl Tile", "Knurren-Kachel" },
    TANK_GROWL_TILE_TIP = {
        "Growl, Challenging Roar and your target's Lacerate stacks, in Bear Form.",
        "Knurren, Herausforderndes Gebrüll und die Aufschlitzen-Stapel am Ziel, in Bärengestalt.",
    },
    TANK_GROWL_CARD = { "Failed Growls", "Verfehltes Knurren" },
    TANK_GROWL_CARD_TIP = {
        "A card when Growl fails. Needs the HIVE combat log.",
        "Eine Karte, wenn Knurren danebengeht. Braucht den HIVE-Kampflog.",
    },
    TANK_BEAR_HINT = { "", "" },
    TANK_WARRIOR_HINT = { "", "" },
    TANK_SND_TAUNT = { "Failed Taunts", "Verfehlter Spott" },
    TANK_SND_TAUNT_TIP = { "", "" },
    TANK_SND_GROWL = { "Failed Growls", "Verfehltes Knurren" },
    TANK_SND_GROWL_TIP = { "", "" },
    TANK_ANCHOR_WARRIOR = { "Protection Tile", "Schutz-Kachel" },
    TANK_ANCHOR_BEAR = { "Bear Tile", "Bären-Kachel" },
})

-- Revenge ranks for its reactive proc field: Specs.lua's list (Forever's data). A cast is also told by its ID
-- here (OnCast), whatever S.Is knows. Static 6 s strikes (Shield Slam, Primal Bite) are intentionally omitted to
-- keep tank tiles free of action-bar clutter.
if not S.RANKS.revenge then S.RANKS.revenge = { 6572, 6574, 7379, 11600, 11601, 25288 } end
local REVENGE_IDS = {}
for _, id in ipairs(S.RANKS.revenge) do REVENGE_IDS[id] = true end
-- Every taunt, reserve and reactive proc is known by rank (S.Knows); unknown ones are left out of the tile.
S.WatchKnown("taunt", "mockingBlow", "challengingShout", "shieldBlock", "growl", "challengingRoar", "revenge")
-- Each spell's longest cooldown, counted from a cast only where isActive cannot be read (Build 71542:
-- Taunt and Growl 8 s, Mocking Blow 2 min, both shouts 10 min, Shield Block 5 s; Revenge 5 s, Forever 1.60.1).
-- The field's sweep is the game's either way (S.Sweep).
local BASE = { taunt = 8, mockingBlow = 120, challengingShout = 600, shieldBlock = 5, growl = 8, challengingRoar = 600,
    revenge = 5 }
-- Reactive proc fields beside the reserves: warrior's Revenge (#1 threat/rage proc).
local STRIKES = { "revenge" }
for key, base in pairs(BASE) do S.Watch(key, base) end

-- What a single-target taunt is, per class: these may be resisted, and a card says so. The shouts
-- reach many enemies at once, one of them resisting is no failed taunt: no card for them.
local TAUNTS = { WARRIOR = { "taunt", "mockingBlow" }, DRUID = { "growl" } }
local EMBER = { 1.00, 0.36, 0.42 }
-- Shield Block's aura: two charges for 7 s, its cooldown 5 s (wowsims/forever spells_auto_gen.go 2565: DurationMs
-- 7000, CooldownMs 5000: the cooldown is not the aura's time).
local BLOCK_CHARGES, BLOCK_SECONDS = 2, 7
local BLOCK_LAG_MIN, BLOCK_LAG_MAX = 0.15, 0.9
local TICK = 0.2

-- ---------------------------------------------------------------------------------------------
-- Stance and form (probe 8), the shield in the off hand.
-- ---------------------------------------------------------------------------------------------
local FORM_IDS = { defensiveStance = { [18] = true }, battleStance = { [17] = true }, bear = { [5] = true, [8] = true } }
local formRead = { at = nil, how = "none", combat = nil }

-- The active form: its spell ID, false for none, or "form" and the form's ID where only that is plain;
-- nil where nothing can be read.
local function ActiveForm()
    local get = _G.GetShapeshiftForm
    if type(get) ~= "function" then return nil end
    local okI, index = pcall(get)
    if not (okI and Plain(index) and type(index) == "number") then return nil end
    if index == 0 then return false end
    local info = _G.GetShapeshiftFormInfo
    if type(info) == "function" then
        local okF, _, active, _, spellID = pcall(info, index)
        if okF and Plain(active) and Plain(spellID) and active == true and type(spellID) == "number" then return spellID end
    end
    local formID = _G.GetShapeshiftFormID
    if type(formID) == "function" then
        local okD, id = pcall(formID)
        if okD and Plain(id) and type(id) == "number" then return "form", id end
    end
    return nil
end

-- Whether a stance or form is up: true, false, or nil where it cannot be read. keys: its rank lists;
-- ids: its form IDs.
local function FormIs(keys, ids)
    local spell, formID = ActiveForm()
    local combat = S.Locked()
    if spell == nil then
        formRead.how = "unread"
        if combat then S.Probe(8, "no", "unreadable") end
        return nil
    end
    formRead.at, formRead.combat = ns.Now(), combat
    if combat then S.Probe(8, "ok") end
    if spell == false then formRead.how = "none"; return false end
    if spell == "form" then
        formRead.how = "id" .. tostring(formID)
        return ids[formID] == true
    end
    formRead.how = "spell"
    return S.Which(spell, keys) ~= nil
end

local ShieldOn = S.ShieldOn

function TK.WarriorProfile() return S.Has("shieldSlam") or S.Has("defiance") end
-- The rank lists asked of the active form: kept, not made anew on every tick.
local DEFENSIVE_KEYS, BEAR_KEYS = { "defensiveStance" }, { "bearForm", "direBearForm" }
-- Defensive Stance readably up, talents or not (PullLight.lua: a levelling tank without a group role).
function TK.DefensiveStance() return FormIs(DEFENSIVE_KEYS, FORM_IDS.defensiveStance) == true end
-- Battle Stance readably up (Mocking Blow's stance); unread is no.
local BATTLE_KEYS = { "battleStance" }
function TK.BattleStance() return FormIs(BATTLE_KEYS, FORM_IDS.battleStance) == true end
TK.state = { warrior = {}, bear = {} }

-- A warrior tanks: the profile (unless forced via warriorTauntTile = "on"), and Defensive Stance
-- (or, where the stance cannot be read, a shield).
function TK.WarriorTanking(forceProfile)
    local st = TK.state.warrior
    if not forceProfile and not TK.WarriorProfile() then st.why = "talent"; return false end
    local stance = FormIs(DEFENSIVE_KEYS, FORM_IDS.defensiveStance)
    st.stance = stance
    if stance == true then st.why = nil; return true end
    if stance == false then st.why = "stance"; return false end
    local shield = ShieldOn()
    st.shield = shield
    if shield == true then st.why = "shield"; return true end
    st.why = shield == false and "noshield" or "stance?"
    return false
end

-- A bear tanks: Bear Form or Dire Bear Form. Nothing stands in for a form that cannot be read.
function TK.BearTanking()
    local st = TK.state.bear
    local form = FormIs(BEAR_KEYS, FORM_IDS.bear)
    st.form = form
    st.why = form == true and nil or (form == false and "form" or "form?")
    return form == true
end

-- The player's own group role where it can be read ("TANK", "HEALER", "DAMAGER", "NONE"), else nil.
local function OwnRole()
    local fn = _G.UnitGroupRolesAssigned
    if type(fn) ~= "function" then return nil end
    local ok, role = pcall(fn, "player")
    if ok and Plain(role) and type(role) == "string" then return role end
    return nil
end

-- Whether the bear tile has its place now, out of a fight: unlocked, in the preview and at the druid's main place
-- (Specs.lua, S.MainStands; its tiles stand under it). Only where a fight would show it (unlocked shows what is
-- skilled right now; else it stands for every Balance, Feral and Restoration druid and pushes their own tile down):
-- the mode "on", a bear's talents (Lacerate, Primal Bite), the TANK role, or Bear Form
-- up now. Returns yes or no and the reason, for /hc check.
function TK.BearWanted()
    local mode = ns.db and ns.db.bearGrowlTile
    if mode == false or mode == "off" then return false, "option" end
    if mode == "on" then return true, "on" end
    if S.Has("lacerate") then return true, "lacerate" end
    if S.Has("primalBite") then return true, "primalBite" end
    if OwnRole() == "TANK" then return true, "role" end
    if FormIs(BEAR_KEYS, FORM_IDS.bear) == true then return true, "form" end
    return false, "noBear"
end

-- Whether the player's own single-target taunt is ready now (Plates.lua, TAUNT at the target).
function TK.TauntReady(class)
    -- Castable and in range: TAUNT at the plate only where the taunt reaches.
    if class == "WARRIOR" then return S.Castable("taunt") and S.InRange("taunt") == true end
    if class == "DRUID" then return S.Castable("growl") and S.InRange("growl") == true end
    return false
end

-- ---------------------------------------------------------------------------------------------
-- The tile: in the twist tile's row look (Twist.lua, CardBase): black ground, a dark middle, icon
-- fields with the game's sweep, words on plaques, the Tile look page's highlight around what is due.
-- ---------------------------------------------------------------------------------------------
local FIELD, SMALL, GAP = S.TILE.FIELD, S.TILE.SMALL, S.TILE.GAP
local ROW_H = FIELD
-- The Signal design: the row of fields is the tile, 34 high, its middle on the anchor's (the class's main place,
-- -190, as Arms and Fury; until 0.75.0 the row stood 11 lower under a fixed head room for the TAUNT plaque). TAUNT is a
-- word over the taunt's field, shown only while the taunt is ready (S.Label: 13 OUTLINE, gold, 6 or the highlight's
-- room over it), so it takes no room of the row: the gaps beside the taunt are the highlight's room alone (the bear
-- 14 -> 6). BLOCK keeps its plaque (54 x 18, word 14; filled only while it is the one to press), Shield Block's
-- charges are a figure in the field's corner chip (a count of the addon's own: shown from 1) and its 7 s a running
-- foot line; a mass taunt's seconds stand in the middle of its reserve over a foot line in amber (the tank
-- cooldowns' tone for it); Lacerate's stacks in the game's corner chip from 2 (S.NativeCount). The fields stand on one
-- band (UI.Band) as high as they are.
-- Every word and figure of the tank tiles at S.TILE's sizes, never under 12 (UI.TYPE.MICRO), so that all of it reads
-- well. BLOCK is wide enough for its word in the widest of the addon's fonts (Overpass, unscaled), so
-- FitPlaque never takes a size off: 46.5 at 14 in 54 - 6.
local LABEL_ROW, LABEL_GAP = S.TILE.LABEL_ROW or 14, S.TILE.LABEL_GAP or 6
local PLAQUE_W, PLAQUE_H, PLAQUE_SIZE = 54, S.TILE.PLAQUE_H, S.TILE.PLAQUE_SIZE
local BLOCK_KINDS = { "twist", "run", "wait" }   -- ready (now) / charges running / waiting
-- The room a tank tile keeps free over its row for the TAUNT word (S.MainDrop, the mover's tab): its row and its gap.
local function LabelRoom()
    local _, up = S.GlowRoom(FIELD)
    return LABEL_ROW + math.max(LABEL_GAP, up or 0)
end
TK.LabelRoom = LabelRoom

local function Kit() return S.Kit() end

local function Solid(parent, layer, c, a)
    local t = parent:CreateTexture(nil, layer)
    t:SetColorTexture(c[1], c[2], c[3], a or 1)
    return t
end

-- A plaque in each of the given colours, all in one place; Paint shows the one wanted.
local function Plaques(parent, word, w, h, size, kinds)
    local kit = Kit()
    local set = { word = word }
    for _, kind in ipairs(kinds) do
        local plate, text = kit.Plate(parent, kit.PLAQUES[kind], word, w, h, size)
        plate:Hide()
        set[kind] = { plate = plate, text = text }
    end
    function set.Paint(kind)
        local fk = ns.FontKey and ns.FontKey() or nil
        if set.kind == kind and set.font == fk then return end
        for _, k in ipairs(kinds) do
            local p = set[k]
            if k == kind then
                p.text:SetText(set.word)
                if kit.FitPlaque then kit.FitPlaque(p.text) end
                p.plate:Show()
            else
                p.plate:Hide()
            end
        end
        set.kind, set.font = kind, fk
    end
    function set.Point(...)
        for _, k in ipairs(kinds) do set[k].plate:SetPoint(...) end
    end
    return set
end

-- A field with its highlight over it (shown while it is due).
local function GlowField(parent, size, key)
    local f = S.Field(parent, size, key)
    local holder = CreateFrame("Frame", nil, f)
    holder:SetAllPoints(f)
    local kit = Kit()
    local okG, top, pick = pcall(kit.Glow, holder, nil, size, size)
    if okG and pick then
        f.pick = pick
        if top and top.GetFrameLevel and f.cooldown then holder:SetFrameLevel(f.cooldown:GetFrameLevel() + 1) end
    end
    holder:Hide()
    f.glow = holder
    function f.SetGlow(on)
        on = on == true
        if on and f.pick then
            local k, c = S.GlowKind(), S.GlowColor()
            if f.glowK ~= k or f.glowC ~= c then
                if pcall(f.pick, k, c) then f.glowK, f.glowC = k, c end
            end
        end
        if f.glowOn ~= on then
            holder:SetShown(on)
            f.glowOn = on
        end
    end
    return f
end

-- The faces: built for the live tile and, the same way, for the options' preview.
-- parts: which parts there are ("block", "taunt", "lacerate"); keys of the main taunt and its reserves.
local function BuildFace(parent, def)
    local face = { parts = {}, def = def }
    -- The band under the row: spans the lane, a frame of the row's height from the first field to the last.
    local lane = CreateFrame("Frame", nil, parent)
    lane:SetSize(FIELD, FIELD)
    face.lane = lane
    if ns.UI and ns.UI.Band then
        face.band = ns.UI.Band(parent)
    else
        -- UI.lua missing until the game restarts: a plain black ground with a dark middle (INK).
        local bg = Solid(parent, "BACKGROUND", { 0, 0, 0 })
        bg:SetAllPoints(lane)
        local middle = Solid(parent, "BORDER", INK)
        middle:SetPoint("TOPLEFT", lane, "TOPLEFT", 1, -1)
        middle:SetPoint("BOTTOMRIGHT", lane, "BOTTOMRIGHT", -1, 1)
        face.bg, face.middle = bg, middle
    end
    if def.block then
        local b = { }
        b.field = GlowField(parent, FIELD, "shieldBlock")
        b.plaque = Plaques(parent, "BLOCK", PLAQUE_W, PLAQUE_H, PLAQUE_SIZE, BLOCK_KINDS)
        -- The charges as a figure in the field's corner chip (the addon's own count, shown from 1), Shield Block's
        -- seconds as the running foot line.
        b.chip = S.FieldCount(b.field)
        S.FieldRun(b.field, "run")
        face.parts.block = b
    end
    local t = {}
    t.field = GlowField(parent, FIELD, def.taunt)
    t.reserves = {}
    for i, key in ipairs(def.reserves) do
        local field = S.Field(parent, SMALL, key)
        -- A mass taunt's seconds while it holds: the time in the middle (14 in a 28), a foot line in amber.
        S.FieldTime(field)
        S.FieldRun(field, "amber")
        t.reserves[i] = { key = key, field = field }
    end
    face.parts.taunt = t
    if def.lacerate then
        -- The spell's own icon, dim: the game's button over it shows the debuff bright, with its stacks.
        local field = S.Field(parent, SMALL, "lacerate")
        S.Lit(field, false)
        face.parts.lacerate = { field = field }
    end
    -- Reactive proc strikes: lit when usable & castable, the game's sweep on their cooldown (Revenge).
    for _, key in ipairs(STRIKES) do
        if def[key] then
            local field = key == "revenge" and GlowField(parent, SMALL, key) or S.Field(parent, SMALL, key)
            face.parts[key] = { field = field }
        end
    end
    return face
end

-- The fields from left to right; the big piece (BLOCK, else the taunt) stands in the middle whatever its place here,
-- which only settles a tie (TK.SplitSides). Warrior: Taunt | Shield Block BLOCK | Mocking Blow, Challenging Shout,
-- Revenge (until 0.75.0 BLOCK first, left of the middle).
local WARRIOR_ORDER = { "taunt", "block", "reserves", "revenge" }
-- Bear balanced default: Lacerate (left) | Growl/TAUNT (center) | Challenging Roar (right).
local BEAR_ORDER = { "lacerate", "taunt", "reserves" }
S.RegisterTileOrder({
    key = "warriorTank", class = "WARRIOR", labelKey = "TILE_ORDER_WTANK", default = WARRIOR_ORDER,
    items = {
        { key = "block",    label = "Block",    de = "Block",    icon = 2565 },
        { key = "taunt",    label = "Taunt",    de = "Spott",    icon = 355 },
        { key = "reserves", label = "Reserves", de = "Reserven", icon = 1161 },
        { key = "revenge",  label = "Revenge",  de = "Rache",    icon = 6572 },
    },
})
S.RegisterTileOrder({
    key = "bearTank", class = "DRUID", labelKey = "TILE_ORDER_BEAR", default = BEAR_ORDER,
    items = {
        { key = "lacerate", label = "Lacerate", de = "Aufschlitzen", icon = 1328617 },
        { key = "taunt",    label = "Growl",    de = "Knurren",      icon = 6795 },
        { key = "reserves", label = "Roar",     de = "Gebrüll",      icon = 5209 },
    },
})

-- Which side of the big piece each of the other fields stands on: a big piece like Block stays central among the
-- rest, never with too many icons on one side, in every spec and combination. others: the fields in the order chosen
-- (tileOrder), the big piece left out; before: how many of them that order puts before the big piece;
-- attached: the big piece's own icons on its left (Shield Block's beside BLOCK).
-- Returns how many of the others stand on the left: the icons left and right differ by one at most, and of the counts
-- that allow, the one nearest the chosen order. The others keep their order from left to right.
function TK.SplitSides(n, before, attached)
    local a = attached or 0
    local lo = math.max(0, math.ceil((n - a - 1) / 2))
    local hi = math.min(n, math.floor((n - a + 1) / 2))
    if lo > hi then lo = hi end
    return math.max(lo, math.min(hi, before or 0))
end

-- Lays the shown parts out: the big piece (the BLOCK plaque where it stands, else the taunt's field) with its middle
-- on the tile's middle, so on the anchor's middle and the class's main axis (Specs.lua, S.MainPlace); the other fields
-- beside it, as many left as right where that can be (TK.SplitSides), in the chosen order from left to right. The frame
-- is the row (34 high) and as wide on both sides of that middle; the band lies under the fields alone. Every
-- glowing field keeps S.GlowRoom air from its neighbours; the TAUNT word over the taunt's field takes no room of the row
-- (it stands over the tile, LabelRoom). Returns the width and height.
local function LayFace(parent, face, show)
    local side = S.GlowRoom(FIELD)
    local sSide = S.GlowRoom(SMALL)
    local y = 0

    local b = face.parts.block
    local blockOn = b ~= nil and show.block == true
    if b then
        b.field:SetShown(blockOn)
        if not blockOn then
            b.plaque.kind = nil
            for _, k in ipairs(BLOCK_KINDS) do b.plaque[k].plate:Hide() end
        end
    end
    local t = face.parts.taunt
    local tauntOn = show.taunt == true
    t.field:SetShown(tauntOn)
    local resShown = {}
    for _, r in ipairs(t.reserves) do
        local onR = tauntOn and r.shown ~= false
        r.field:SetShown(onR)
        if onR then resShown[#resShown + 1] = r end
    end
    local lac = face.parts.lacerate
    local lacOn = lac ~= nil and tauntOn and show.lacerate == true
    if lac then lac.field:SetShown(lacOn) end
    local rev = face.parts.revenge
    local revOn = rev ~= nil and tauntOn and show.revenge == true
    if rev then rev.field:SetShown(revOn) end

    local orderKey = face.def.block and "warriorTank" or "bearTank"
    local orderDef = face.def.block and WARRIOR_ORDER or BEAR_ORDER
    local order = S.TileOrder(orderKey, orderDef)
    -- Every field that stands, one by one in the chosen order (the reserves each on their own: a group of two is
    -- what tipped the balance). w: its width; lreq/rreq: the room it wants from a neighbour on that side (a highlight's
    -- reach and air); edgeL/edgeR: its room at the tile's edge; core: the big piece's middle from the unit's left; icons:
    -- how many of its own icons stand left of that middle. The taunt's room is its highlight's alone (
    -- until 0.75.0 the 58 wide TAUNT plaque asked 14 on either side).
    local tauntRoom = side
    local units = {}
    local function Unit(kind, w, lreq, rreq, edgeL, edgeR, extra)
        local u = extra or {}
        u.kind, u.w, u.lreq, u.rreq, u.edgeL, u.edgeR = kind, w, lreq, rreq, edgeL, edgeR
        units[#units + 1] = u
        return u
    end
    for _, key in ipairs(order) do
        if key == "block" and blockOn then
            -- Shield Block's icon (its highlight while ready) and the BLOCK plaque beside it, centered as one piece.
            Unit("block", FIELD + side + PLAQUE_W, side, 0, 0, 4, { core = (FIELD + side + PLAQUE_W) / 2, icons = 1 })
        elseif key == "taunt" and tauntOn then
            Unit("taunt", FIELD, tauntRoom, tauntRoom, side, side, { core = FIELD / 2, icons = 0 })
        elseif key == "reserves" then
            for _, r in ipairs(resShown) do Unit("reserve", SMALL, 0, 0, 3, 3, { field = r.field }) end
        elseif key == "lacerate" and lacOn then
            Unit("lacerate", SMALL, 0, 0, 3, 3, { field = lac.field })
        elseif key == "revenge" and revOn then
            Unit("revenge", SMALL, sSide, sSide, math.max(3, sSide), math.max(3, sSide), { field = rev.field })
        end
    end

    -- The big piece: BLOCK where it stands, else the taunt. The others split around it (TK.SplitSides).
    local coreAt
    for i, u in ipairs(units) do if u.kind == "block" then coreAt = i end end
    if not coreAt then for i, u in ipairs(units) do if u.kind == "taunt" then coreAt = i end end end
    local seq = {}
    if coreAt then
        local core = units[coreAt]
        local others = {}
        for i, u in ipairs(units) do if i ~= coreAt then others[#others + 1] = u end end
        local nLeft = TK.SplitSides(#others, coreAt - 1, core.icons)
        for i = 1, nLeft do seq[#seq + 1] = others[i] end
        seq[#seq + 1] = core
        for i = nLeft + 1, #others do seq[#seq + 1] = others[i] end
        face.lay = { core = core.kind, left = nLeft + core.icons, right = #others - nLeft }
    else
        seq = units
        face.lay = { core = "none", left = 0, right = #units }
    end

    -- The room between two neighbours: their highlights' reach and air, never less than the tile's gaps (a reserve
    -- beside a reserve GAP, BLOCK and the taunt 3 GAP, the taunt beside any other GAP: its room is its highlight's;
    -- else 2 GAP).
    local function Between(a, bU)
        local base = 2 * GAP
        if a.kind == "reserve" and bU.kind == "reserve" then base = GAP end
        if a.kind == "taunt" or bU.kind == "taunt" then base = GAP end
        if (a.kind == "block" and bU.kind == "taunt") or (a.kind == "taunt" and bU.kind == "block") then base = 3 * GAP end
        return math.max(base, a.rreq + bU.lreq)
    end
    -- Left to right from 0, then moved so that the big piece's middle is the tile's.
    local x, minX, maxX = 0, 0, FIELD
    for i, u in ipairs(seq) do
        if i == 1 then x = u.edgeL else x = x + Between(seq[i - 1], u) end
        u.x = x
        x = x + u.w
    end
    if #seq > 0 then
        minX, maxX = 0, seq[#seq].x + seq[#seq].w + seq[#seq].edgeR
    end
    local mid = coreAt and (units[coreAt].x + units[coreAt].core) or (minX + maxX) / 2
    local half = math.ceil(math.max(mid - minX, maxX - mid, FIELD / 2))
    local shift = half - mid
    local w = 2 * half
    face.lay.w, face.lay.mid = w, half

    for _, u in ipairs(seq) do
        local ux = u.x + shift
        if u.kind == "block" then
            b.field:ClearAllPoints()
            b.field:SetPoint("TOPLEFT", parent, "TOPLEFT", ux, y)
            for _, k in ipairs(BLOCK_KINDS) do
                b.plaque[k].plate:ClearAllPoints()
                b.plaque[k].plate:SetFrameLevel(parent:GetFrameLevel() + 6)
            end
            b.plaque.Point("LEFT", parent, "TOPLEFT", ux + FIELD + side, y - FIELD / 2)
        elseif u.kind == "taunt" then
            t.field:ClearAllPoints()
            t.field:SetPoint("TOPLEFT", parent, "TOPLEFT", ux, y)
        else
            u.field:ClearAllPoints()
            u.field:SetPoint("LEFT", parent, "TOPLEFT", ux, y - FIELD / 2)
        end
    end
    -- The band under the fields only, from the first field's left edge to the last one's right (the BLOCK plaque's where
    -- it stands last): a side left empty for the middle's sake stays open.
    local gx0, gx1 = 0, 0
    if #seq > 0 then
        gx0 = seq[1].x + shift
        gx1 = seq[#seq].x + seq[#seq].w + shift
    end
    face.lay.x0, face.lay.x1 = gx0, gx1
    local lane = face.lane
    lane:ClearAllPoints()
    lane:SetPoint("TOPLEFT", parent, "TOPLEFT", gx0, y)
    lane:SetSize(math.max(1, gx1 - gx0), ROW_H)
    if face.band then
        if #seq > 0 then face.band:Span(lane, lane) else face.band:Hide() end
    end
    return w, ROW_H
end

-- Paints a face from a state: { block = "ready"|"charged"|"wait", charges = n, unsure = n, blockShare = 0..1,
-- taunt = "ready"|"wait", reserves = { key = bool }, revenge = bool }. What it painted stands in face.drawn (/hc check).
local DIM_TEXT = S.DIM
local LIGHT_TEXT = (ns.UI and ns.UI.COLOR and ns.UI.COLOR.text) or { 0.933, 0.941, 0.953 }
local function PaintFace(face, state)
    local drawn = face.drawn or {}
    face.drawn = drawn
    local b = face.parts.block
    if b and b.field:IsShown() then
        -- Filled only while it is the one to press: yellow ready, hollow green while its charges run, slate waiting.
        local kind = state.block == "charged" and "run" or (state.block == "ready" and "twist" or "wait")
        b.plaque.Paint(kind)
        b.field.SetGlow(state.block == "ready")
        S.Lit(b.field, state.block ~= "wait")
        -- The charges in the corner chip (from 1); a charge that may be gone (a block reported just after the
        -- cast) in dim where no sure one is left. Its seconds as the running foot line.
        local sure, unsure = state.charges or 0, state.unsure or 0
        local count = sure > 0 and sure or unsure
        if b.chip then
            b.chip:SetCount(count)
            local isUnsure = sure <= 0 and unsure > 0
            if b.chip.hpUnsure ~= isUnsure then
                local c = isUnsure and DIM_TEXT or LIGHT_TEXT
                b.chip.text:SetTextColor(c[1], c[2], c[3])
                b.chip.hpUnsure = isUnsure
            end
        end
        S.SetRun(b.field, state.block == "charged" and (state.blockShare or 1) or nil, "run")
        -- Kept as numbers (painted five times a second in a fight: no string made here), written out by /hc check.
        drawn.chip, drawn.chipUnsure = count, sure <= 0 and unsure > 0
        drawn.run = state.block == "charged" and (state.blockShare or 1) or nil
    end
    local t = face.parts.taunt
    if t.field:IsShown() then
        local ready = state.taunt == "ready"
        -- TAUNT only as the state it tells: gold over the field while the taunt is ready, nothing while it waits.
        t.label = S.Label(t.field, ready and "TAUNT" or nil, "now")
        drawn.label = ready
        t.field.SetGlow(ready)
        S.Lit(t.field, ready)
        local up = 0
        for _, r in ipairs(t.reserves) do
            local activeLeft, total
            if ns.TankCDs and ns.TankCDs.ActiveLeft then activeLeft, total = ns.TankCDs.ActiveLeft(r.key) end
            local activeOn = activeLeft ~= nil and activeLeft > 0
            S.Lit(r.field, activeOn or (state.reserves and state.reserves[r.key] == true))
            if r.field.cooldown and r.field.cooldown.SetHideCountdownNumbers and r.hideCd ~= activeOn then
                if pcall(r.field.cooldown.SetHideCountdownNumbers, r.field.cooldown, activeOn) then
                    r.hideCd = activeOn
                end
            end
            -- A mass taunt holding: its time in the middle, a foot line in amber running down with it.
            S.SetTime(r.field, activeOn and activeLeft or nil)
            S.SetRun(r.field, (activeOn and total and total > 0) and (activeLeft / total) or nil, "amber")
            if activeOn then up = up + 1 end
        end
        drawn.massUp = up
    end
    for _, key in ipairs(STRIKES) do
        local p = face.parts[key]
        if p and p.field:IsShown() then
            local lit = state[key] == true
            S.Lit(p.field, lit)
            if p.field.SetGlow then p.field.SetGlow(lit) end
        end
    end
end

-- ---------------------------------------------------------------------------------------------
-- The modules.
-- ---------------------------------------------------------------------------------------------
local EVENTS = { UNIT_SPELLCAST_SUCCEEDED = true, SPELL_UPDATE_COOLDOWN = true, UPDATE_SHAPESHIFT_FORM = true,
    PLAYER_EQUIPMENT_CHANGED = true, PLAYER_TARGET_CHANGED = true, PLAYER_ENTERING_WORLD = true }
local WARRIOR_EVENTS = {}
for k in pairs(EVENTS) do WARRIOR_EVENTS[k] = true end
WARRIOR_EVENTS.UNIT_COMBAT = true
-- The bear's: its role too, which gives the tile its place out of a fight (TK.BearWanted).
local BEAR_EVENTS = {}
for k in pairs(EVENTS) do BEAR_EVENTS[k] = true end
BEAR_EVENTS.PLAYER_ROLES_ASSIGNED = true

local function Db() return ns.db or {} end
local function TileMode(v)
    if v == false or v == "off" then return "off" end
    if v == "on" then return "on" end
    return "auto"
end

local warrior = S.Module({
    key = "warriorTank", classes = { WARRIOR = true }, tile = true, hints = true, events = WARRIOR_EVENTS,
    -- warriorLoose and warriorThreatWarn belong to warrior/bear pages (not paladin).
    -- warriorRevenge: reactive proc, on for fresh installs; static 6 s strikes removed.
    defaults = { warriorTauntTile = "auto", warriorTauntCard = true, warriorBlock = true, warriorRevenge = true,
        warriorShieldWarn = true, warriorRend = false, warriorLoose = true, warriorThreatWarn = true },
})
local bear = S.Module({
    key = "bearTank", classes = { DRUID = true }, tile = true, events = BEAR_EVENTS,
    defaults = { bearGrowlTile = "auto", bearGrowlCard = true, bearLoose = true,
        bearThreatWarn = true },
})
warrior.class, bear.class = "WARRIOR", "DRUID"
TK.warrior, TK.bear = warrior, bear
S.Want(WARRIOR_EVENTS)
S.Want(BEAR_EVENTS)

warrior.block = { charges = 0, run = 0 }
warrior.def = { block = true, taunt = "taunt", reserves = { "mockingBlow", "challengingShout" }, revenge = true }
bear.def = { taunt = "growl", reserves = { "challengingRoar" }, lacerate = true }
warrior.anchor = S.Anchor("warriorTankTile", L.TANK_ANCHOR_WARRIOR, 0, -170, 200, ROW_H)
bear.anchor = S.Anchor("bearTankTile", L.TANK_ANCHOR_BEAR, 0, -170, 160, ROW_H)
-- The TAUNT word stands over the row: a tile under another of the class's main tiles keeps that room
-- free over itself (S.MainDrop), and the mover's tab keeps clear of it.
warrior.anchor.topExtra, bear.anchor.topExtra = LabelRoom, LabelRoom

local function Profile(m)
    if m == warrior then
        return TileMode(Db().warriorTauntTile) == "on" or TK.WarriorProfile()
    end
    return true    -- a bear is a bear by its form alone
end
local function TileOn(m)
    if not ns.ClassDisplaysOn() then return false end
    local db = Db()
    if m == warrior then
        local mode = TileMode(db.warriorTauntTile)
        return mode ~= "off" or db.warriorBlock == true
    end
    return TileMode(db.bearGrowlTile) ~= "off"
end
local function Tanking(m)
    if m == warrior then return TK.WarriorTanking(TileMode(Db().warriorTauntTile) == "on") end
    if TileMode(Db().bearGrowlTile) == "on" then return true end
    return TK.BearTanking()
end

warrior.anchor.module, bear.anchor.module = warrior, bear
warrior.anchor.enabled = function() return Profile(warrior) and TileOn(warrior) end
-- The bear's: only where a fight would show it (TK.BearWanted); in a fight its form decides (Tanking).
bear.anchor.enabled = function() return TileOn(bear) and TK.BearWanted() == true end

-- Bear Form taken or left, the role or the bear's switch changed, out of a fight: where that changes whether the bear
-- tile has its place, the druid's main tiles are placed anew (the next under it moves up or down), and while unlocked
-- the movers follow (S.SetUnlocked asks every anchor's enabled again).
local function BearPlace()
    if S.Locked() then return end
    local wanted = bear.anchor.enabled() == true
    if bear.wantedWas == wanted then return end
    local first = bear.wantedWas == nil
    bear.wantedWas = wanted
    if first then return end
    S.Note(bear, "place: " .. (wanted and "stands" or "none") .. " (" .. tostring(select(2, TK.BearWanted())) .. ")")
    if S.PlaceMains then pcall(S.PlaceMains, "DRUID") end
    if ns.unlocked and S.SetUnlocked then pcall(S.SetUnlocked, true) end
end
TK.BearPlace = BearPlace

-- The bear's Lacerate field: the game's container on the target, built out of a fight only, once.
-- Its button is never touched again (an aura button refuses addon code while auras are secret:
-- Blizzard_AuraContainerFrameProviders.lua:84-86, CustomAuraContainerConstants.AccessRestrictionFlags).
local function BuildLacerate(m)
    local lac = m.face and m.face.parts.lacerate
    if not lac or lac.container or lac.failed or S.Locked() then return end
    local field = lac.field
    local ids = {}
    for _, id in ipairs(S.RANKS.lacerate) do ids[id] = true end
    -- Ranks learned by their name (Plates.lua, from the player's casts).
    local learned = ns.Plates and ns.Plates.Learned and ns.Plates.Learned.lacerate
    for id in pairs(learned or {}) do ids[id] = true end
    local ok, err = pcall(function()
        -- Blizzard's containers loaded first: no twist tile has done it for this class.
        do local okA, whyA = S.EnsureAuraContainer(); if not okA then error(whyA) end end
        local c = CreateFrame("AuraContainer", nil, field, "CustomAuraContainerTemplate")
        lac.container = c
        c:SetAllPoints(field)
        c:SetFrameLevel(field:GetFrameLevel() + 3)
        c:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None)
        local button = c:AddAuraSlot("Lacerate", "HARMFUL|PLAYER", {
            candidateFilters = { includeSpellIDs = ids },
            initializeFrame = function(b)
                b:SetAllPoints(c)
                b:EnableMouse(false)
                local icon = b:CreateTexture(nil, "ARTWORK")
                icon:SetPoint("TOPLEFT", 1, -1)
                icon:SetPoint("BOTTOMRIGHT", -1, 1)
                icon:SetTexCoord(0.15, 0.85, 0.15, 0.85)
                b:SetIcon(icon)
                -- The stacks in the corner chip as every native stack (S.NativeCount: the game's figure
                -- on a chip it shows from 2 on; at 1 it hides its figure, and an empty chip would stand there).
                local _, _, took = S.NativeCount(b, b, { min = 2 })
                if not took then
                    -- UI.lua missing until the game restarts: the game's figure alone, in the corner.
                    local count = b:CreateFontString(nil, "OVERLAY")
                    ns.SetFont(count, S.TILE.COUNT_SIZE or 13, "OUTLINE")
                    count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
                    b:SetApplicationCount(count, {})
                end
            end,
        })
        if button == false then error("slot refused") end
        if c:SetUnit("target") == false then error("unit refused") end
        if c:SetEnabled(true) == false then error("enable refused") end
        c:Show()
    end)
    if not ok then
        lac.failed = tostring(err):sub(1, 30)
        if lac.container then pcall(lac.container.Hide, lac.container) end
        S.Note(m, "lacerate field: " .. lac.failed)
    end
end

local function EnsureTile(m)
    if m.frame then return m.frame end
    local f = S.AnchorFrame(m.anchor)
    f:SetFrameStrata("MEDIUM")
    m.frame = f
    m.face = BuildFace(f, m.def)
    f:SetAlpha(0)
    return f
end

-- What the tile shows of itself; reserves only where known.
local function Shown(m)
    local db = Db()
    local show = m.showBuf
    if not show then show = {}; m.showBuf = show end
    if m == warrior then
        show.block = db.warriorBlock == true and S.Knows("shieldBlock") ~= false
        show.taunt = TileMode(db.warriorTauntTile) ~= "off"
        -- Revenge: reactive proc in Defensive Stance (baseline warrior skill).
        show.revenge = db.warriorRevenge ~= false and S.Knows("revenge") ~= false
        show.lacerate = nil
    else
        show.block, show.revenge = nil, nil
        show.taunt = TileMode(db.bearGrowlTile) ~= "off"
        show.lacerate = S.Has("lacerate")
    end
    return show
end

-- Lays the tile out (out of a fight, or for a tile that holds no container of the game's).
local function Layout(m)
    local f = EnsureTile(m)
    local face = m.face
    for _, r in ipairs(face.parts.taunt.reserves) do r.shown = S.Knows(r.key) ~= false end
    if face.parts.lacerate and S.Locked() then return end
    local w, h = LayFace(f, face, Shown(m))
    f:SetSize(w, h)
    m.anchor.w, m.anchor.h = w, h
    if face.parts.lacerate and Shown(m).lacerate then BuildLacerate(m) end
    m.laid = true
end

-- The tile's state now. One table per module, filled anew each time (the tile is painted five times a second in a
-- fight): read it before the next call.
local function State(m)
    local state = m.stateBuf
    if not state then
        state = { reserves = {} }
        m.stateBuf = state
    end
    for k in pairs(state.reserves) do state.reserves[k] = nil end
    state.block, state.charges, state.unsure, state.blockShare = nil, nil, nil, nil
    state.taunt = S.Castable(m.def.taunt) and "ready" or "wait"
    -- Lit where ready and readably castable now (rage, stance): as the card names them.
    local mbReady
    for _, key in ipairs(m.def.reserves) do
        local rdy = S.Ready(key) == "ready"
        if key == "mockingBlow" then mbReady = rdy end
        state.reserves[key] = rdy and S.Usable(key) == true
    end
    -- Mocking Blow wants Battle Stance (wowsims/forever spells_auto_gen.go), the tile stands in Defensive Stance: there
    -- the game calls it unusable for the stance alone. Lit there when its cooldown is ready, the reserve a stance dance
    -- away (else it never lights on the tile); in Battle Stance castable as the others.
    if state.reserves.mockingBlow == false and mbReady and not TK.BattleStance() then
        state.reserves.mockingBlow = true
    end
    if m.def.revenge then
        state.revenge = Db().warriorRevenge ~= false and S.Castable("revenge")
            and S.InRange("revenge") ~= false
    end
    if m == warrior then
        local b = m.block
        -- Charges claimed only where the hits on the player are heard and none was unreadable.
        local castable = S.Ready("shieldBlock") == "ready" and ShieldOn() == true and S.Usable("shieldBlock") == true
        if b.charges > 0 and (b.unsure or S.registered.UNIT_COMBAT ~= true or b.charges - (b.maybe or 0) <= 0) then
            -- Charges unsure: no count claimed; yellow again once Shield Block can be cast anew.
            state.block, state.charges = castable and "ready" or "wait", 0
            -- Charges that may be gone still drawn at half strength, where the hits are heard.
            if not b.unsure and S.registered.UNIT_COMBAT == true then state.unsure = math.min(b.maybe or 0, b.charges) end
        elseif b.charges > 0 then
            state.block, state.charges, state.unsure = "charged", b.charges - (b.maybe or 0), b.maybe or 0
            -- Shield Block's seconds left of its 7 (the running foot line): by the clock from the cast.
            local left = BLOCK_SECONDS - (ns.Now() - (b.at or ns.Now()))
            state.blockShare = math.max(0, math.min(1, left / BLOCK_SECONDS))
        elseif castable then
            -- Yellow only where castable now: a shield on the arm and the rage for it.
            state.block, state.charges = "ready", 0
        else state.block, state.charges = "wait", 0 end
    end
    return state
end

-- What /hc check says of the tile: kept as it stands, written out only when asked (a fight's steady events allocate
-- nothing).
local function Describe(m, state, why)
    m.tileWhy, m.tileTaunt, m.tileBlock = why or "on", state and state.taunt or "-", state and state.block or "-"
end
local function TileText(m)
    local text = "tile=" .. tostring(m.tileWhy or "-") .. " taunt=" .. tostring(m.tileTaunt or "-")
    if m == warrior then
        text = text .. " block=" .. tostring(m.tileBlock or "-") .. " charges=" .. tostring(m.block.charges)
            .. ((m.block.maybe or 0) > 0 and ("(" .. m.block.maybe .. "?)") or "")
    end
    return text
end

-- The layout as last laid (LayFace): the big piece in the middle, how many icons left and right of it, the width.
local function LayText(m)
    local lay = m.face and m.face.lay
    if not lay then return "lay=none" end
    return "lay=" .. tostring(lay.core) .. " L" .. tostring(lay.left) .. "|R" .. tostring(lay.right)
        .. " w=" .. tostring(lay.w)
end
TK.LayText = LayText

-- What the tile drew last: the TAUNT word, Shield Block's corner chip ("?" an unsure charge) and running
-- line, the mass taunts running on their reserves, the band's span.
local function DrawnText(m)
    local d = m.face and m.face.drawn
    if not d then return nil end
    local lay = m.face.lay or {}
    local text = "drawn label=" .. (d.label and "TAUNT" or "-")
    if m.face.parts.block then
        text = text .. " chip=" .. ((d.chip or 0) > 0 and (d.chip .. (d.chipUnsure and "?" or "")) or "-")
            .. " run=" .. (d.run and ("%.1f"):format(d.run) or "-")
    end
    return text .. " mass=" .. tostring(d.massUp or 0) .. " band=" .. tostring(lay.x0 or "-") .. ".." .. tostring(lay.x1 or "-")
end
TK.DrawnText = DrawnText

TK.TileText = TileText

-- Positive evidence of a DPS warrior build (never guess "DPS" for low-level warriors leveling with a shield):
-- any Arms/Fury signature talent or an explicit DAMAGER group role.
local function WarriorDpsProfile()
    if S.Has("mortalStrike") or S.Has("bloodthirst") or S.Has("bloodthrill")
        or S.Has("spearingStrike") or S.Has("recklessSwings") or S.Has("flurry") or S.Has("goreDrinker") then
        return true
    end
    local fn = _G.UnitGroupRolesAssigned
    if type(fn) == "function" then
        local ok, role = pcall(fn, "player")
        if ok and Plain(role) then
            if role == "DAMAGER" then return true end
        end
    end
    return false
end

-- Combat shield warnings for warriors: Prot fighting in Defensive Stance without a shield (NO SHIELD
-- after 1.5 s), or a confirmed DPS warrior fighting outside Defensive Stance with a shield left on (SHIELD ON
-- after 2.0 s). Low-level warriors without tank or DPS talents stay silent.
local SHIELD_WARN_NO, SHIELD_WARN_ON = 1.5, 2.0
local function ShieldWarn(m)
    if m ~= warrior then return end
    local db = Db()
    local kind
    if S.inCombat and db.warriorShieldWarn ~= false then
        local shield = ShieldOn()
        local def = FormIs(DEFENSIVE_KEYS, FORM_IDS.defensiveStance)
        if TK.WarriorProfile() then
            if def == true and shield == false then kind = "no" end
        elseif WarriorDpsProfile() then
            if def == false and shield == true then kind = "on" end
        end
    end
    if not kind then
        m.shieldWarnKind, m.shieldWarnAt = nil, nil
        if S.Hinting("warriorShield") then S.Unhint("warriorShield") end
        return
    end
    local now = ns.Now()
    if m.shieldWarnKind ~= kind then
        m.shieldWarnKind, m.shieldWarnAt = kind, now
        if S.Hinting("warriorShield") then S.Unhint("warriorShield") end
        return
    end
    local grace = kind == "no" and SHIELD_WARN_NO or SHIELD_WARN_ON
    if now - (m.shieldWarnAt or now) >= grace and not S.Hinting("warriorShield") then
        local word = kind == "no" and "NO SHIELD" or "SHIELD ON"
        S.Hint("warriorShield", word, nil, false, nil, nil, 2565)
        S.Note(m, "shield warn: " .. word)
    end
end

-- Shows, paints or hides the tile. The bear's holds a container of the game's: never shown or hidden in a
-- fight (that would change its event registrations, AuraContainer.lua:71-79), only its alpha.
local function Refresh(m, fromCooldown)
    if not S.Active(m) then return end
    if not fromCooldown then ShieldWarn(m) end
    local why
    -- The tile follows its own switches, not the messages' one (as the twist tile).
    if not Profile(m) then why = "talent"
    elseif not TileOn(m) then why = "setting"
    elseif m.unlocked or m.preview then why = nil
    elseif not S.inCombat then why = "nofight"
    elseif not Tanking(m) then why = (m == warrior and TK.state.warrior or TK.state.bear).why or "stance"
    end
    local on = why == nil
    -- Out of a fight with the tile wanted, it is built and laid out now, at alpha 0: a fight may only show it,
    -- and the bear's Lacerate container may only be placed out of one (else there is none in the first fight of a
    -- session).
    local prepare = why == "nofight" and not S.Locked()
    if not on and not m.frame and not prepare then Describe(m, nil, why); return end
    local f = EnsureTile(m)
    if not m.laid then Layout(m) end
    -- A tile not laid out yet (its container may only be placed out of a fight) stays away.
    if on and not m.laid then why, on = "layout", false end
    local state
    if on then
        local lac = m.face.parts.lacerate
        if lac and lac.targetPending and lac.container then
            lac.targetPending = nil
            pcall(lac.container.UpdateAllAuras, lac.container)
        end
        state = State(m)
        if m.preview then state = m.preview end
        PaintFace(m.face, state)
    end
    S.Visible(f, on)
    if on ~= m.shown then
        m.shown = on
        S.Note(m, on and "tile shown" or ("tile hidden: " .. tostring(why)))
    end
    Describe(m, state, why)
end

local function Sweeps(m)
    if not m.face then return end
    local t = m.face.parts.taunt
    S.Sweep(t.field.cooldown, m.def.taunt)
    for _, r in ipairs(t.reserves) do S.Sweep(r.field.cooldown, r.key) end
    if m.face.parts.block then S.Sweep(m.face.parts.block.field.cooldown, "shieldBlock") end
    -- Reactive proc strikes (Revenge): a fight's start sweeps it anew.
    for _, key in ipairs(STRIKES) do
        local p = m.face.parts[key]
        if p and p.field:IsShown() then S.Sweep(p.field.cooldown, key) end
    end
end

-- A light tick in a fight: readiness that a countdown from a cast decides, and Shield Block's end. While no tile
-- stands (a Fury warrior, a druid out of Bear Form) only once a second, for a stance or form whose event was missed
-- (not five times a second for every warrior and druid).
local ticking
local MODULES = { warrior, bear }
local IDLE_TICK = 1
local function Tick(callback)
    if callback ~= ticking then return end
    if not S.inCombat or (not ns.ClassDisplaysOn() and (not S.Active(warrior)
        or Db().combatWarnings == false or Db().warriorShieldWarn == false)) then
        ticking = nil
        return
    end
    local shown = false
    for _, m in ipairs(MODULES) do
        if S.Active(m) then
            -- A fault in one tick is kept for /hc check; the tick goes on (the next may succeed).
            local ok, err = pcall(Refresh, m)
            if not ok then TK.Fault(m, "tick", err) end
            if m.shown or m.shieldWarnKind then shown = true end
        end
    end
    ns.After(shown and TICK or IDLE_TICK, callback)
end
local function StartTick()
    if ticking then return end
    -- One callback per fight. A late idle tick cannot delay or duplicate
    -- the first shield warning of the next pull.
    local function run() Tick(run) end
    ticking = run
    ns.After(TICK, run)
end

-- ---------------------------------------------------------------------------------------------
-- Taunt resisted: the frame of the player's own taunt, and a miss line in it.
-- ---------------------------------------------------------------------------------------------
local SOUND = { WARRIOR = "sndTauntResisted", DRUID = "sndGrowlResisted" }

local function CardOn(m)
    local db = Db()
    if not ns.MissCardsOn(db) then return false end
    if m == warrior then return db.warriorTauntCard == true and TK.WarriorProfile() end
    return db.bearGrowlCard == true and S.Knows("growl") ~= false
end
warrior.linesIndependent, bear.linesIndependent = "miss", "miss"
warrior.lines = function(m) return CardOn(m) end
-- Every druid with the card on takes the lines: a fight may begin in any form and turn bear in it (else a Moonfire or
-- cat pull, then Bear Form, has no card). A Growl is cast in Bear Form only, so the card stays a
-- bear's; the lines cost a caster or healer next to nothing (a line in microseconds).
bear.lines = function(m) return CardOn(m) end

-- The heading names the spell that did not land, the big line only says so, nothing to press next: what helps now
-- depends on the pull (no Challenging Shout or Roar asked for, no spell named twice).
local SPELL = { taunt = "TAUNT", mockingBlow = "MOCKING BLOW", growl = "GROWL" }
-- The big line is what happened, as the combat log names the miss: TAUNT / Resisted,
-- MOCKING BLOW / Dodged, GROWL / Missed. One ember for every such card (UI.COLOR.cardEmber).
local MISS_WORD = { SPELL_MISSED_RESIST = "MISS_RESISTED", SPELL_MISSED_MISS = "MISS_MISSED",
    SPELL_MISSED_DODGE = "MISS_DODGED", SPELL_MISSED_PARRY = "MISS_PARRIED", SPELL_MISSED_DEFLECT = "MISS_DEFLECTED" }
local CARD_EMBER = (ns.UI and ns.UI.COLOR and ns.UI.COLOR.cardEmber) or EMBER

local function Resisted(m, key, how, anchor, event)
    local id = S.Rank(key)
    local icon
    if id and C_Spell and type(C_Spell.GetSpellTexture) == "function" then
        local ok, texture = pcall(C_Spell.GetSpellTexture, id)
        if ok and Plain(texture) then icon = texture end
    end
    local word = L[MISS_WORD[event] or "MISS_RESISTED"] or "Resisted"
    local shown = S.Card({ missCard = true, title = SPELL[key], color = CARD_EMBER, icon = icon, text = word, anchor = anchor })
    if shown then
        S.Sound(SOUND[m.class])
        S.Note(m, "card " .. key .. " " .. tostring(event or "?"):gsub("^SPELL_MISSED_", ""):lower() .. " (" .. how .. ")")
    end
end

-- Decided once every cast and line of that frame is in: a frame later, or as the next frame's first
-- cast or line comes, whichever is first.
local function Decide(m, f)
    if not (f.taunt and f.miss) then return end
    if f.other then S.Note(m, "held: another cast in the frame"); return end
    if f.unhelpful then S.Note(m, "held: " .. tostring(f.unhelpful):gsub("^SPELL_MISSED_", ""):lower()); return end
    if f.misses > 1 then S.Note(m, "held: more than one miss in the frame"); return end
    if not CardOn(m) then S.Note(m, "held: card off"); return end
    Resisted(m, f.taunt, "frame", f.anchor, f.event)
end

-- A timer of no seconds runs in a later frame than the one it was set in (C_Timer.After).
local function Settle(m)
    m.settlePending = false
    local f = m.frame_
    if not f then return end
    m.frame_ = nil
    Decide(m, f)
end

local function FrameOf(m, now)
    local f = m.frame_
    if f and f.at ~= now then
        m.frame_ = nil
        Decide(m, f)
        f = nil
    end
    if not f then
        f = m.framePool
        if not f then f = {}; m.framePool = f end
        f.at, f.misses, f.taunt, f.miss, f.event, f.other, f.unhelpful, f.anchor = now, 0, nil, nil, nil, nil, nil, nil
        m.frame_ = f
    end
    if not m.settlePending then
        m.settlePending = true
        ns.After(0, m.settle)
    end
    return f
end

warrior.settle = function() Settle(warrior) end
bear.settle = function() Settle(bear) end

-- The ways a taunt fails that the card names: missed, resisted, dodged, parried, deflected. Immune, evaded,
-- reflected or absorbed are no resist (an enemy immune to taunts): no card.
local TAUNT_MISSES = { SPELL_MISSED_MISS = true, SPELL_MISSED_RESIST = true, SPELL_MISSED_DODGE = true,
    SPELL_MISSED_PARRY = true, SPELL_MISSED_DEFLECT = true }
local function OnLine(m, now, event, _, _, spellID, readable)
    if type(event) ~= "string" or not event:find("^SPELL_MISSED") or not CardOn(m) then return end
    -- A line naming another spell readably, its target unproved: no taunt's miss, and it holds the
    -- frame back.
    if spellID == nil and readable ~= nil and not S.Which(readable, TAUNTS[m.class]) then
        local f = FrameOf(m, now)
        f.misses, f.unhelpful = f.misses + 1, "other spell"
        return
    end
    -- Another kind of miss (immune and the like) holds the frame's decision back: its advice would be wrong.
    if not TAUNT_MISSES[event] then
        if spellID == nil then
            local f = FrameOf(m, now)
            f.misses, f.unhelpful = f.misses + 1, event
        end
        return
    end
    if spellID ~= nil then
        -- A line that names its spell: the taunt's own, or not a taunt at all.
        local key = S.Which(spellID, TAUNTS[m.class])
        if key and CardOn(m) then Resisted(m, key, "named", nil, event) end
        if key then m.lastRank = spellID end
        return
    end
    local f = FrameOf(m, now)
    f.miss, f.event = true, event
    f.misses = f.misses + 1
end
warrior.OnLine, bear.OnLine = OnLine, OnLine

-- ---------------------------------------------------------------------------------------------
-- Events.
-- ---------------------------------------------------------------------------------------------
local function BlockEnd(m, run)
    if m.block.run ~= run or m.block.charges == 0 then return end
    m.block.charges = 0
    S.Note(m, "block: ran out")
    Refresh(m)
end

-- Off-GCD pure self-buffs that can share a frame with Taunt/Mocking Blow/Growl (e.g. macros)
-- without ever producing a hostile SPELL_MISSED* line.
local SELF_ONLY_TANKS = {
    [2565] = true,   -- Shield Block
    [2687] = true,   -- Bloodrage
    [12975] = true, [12976] = true, -- Last Stand
    [871] = true,    -- Shield Wall
    [18499] = true,  -- Berserker Rage
    [5229] = true,   -- Enrage (Bear)
    [22812] = true, [428713] = true, -- Barkskin
    [22842] = true, [428708] = true, -- Frenzied Regeneration
}

local function OnCast(m, spellID)
    local now = ns.Now()
    m.castKeys = m.castKeys or { m.def.taunt, "mockingBlow", "challengingShout", "challengingRoar", "shieldBlock", "revenge" }
    local key = S.Which(spellID, m.castKeys)
    -- Revenge fallback by ID table, whatever S.Is knows.
    if not key and m.def.revenge and Plain(spellID) and REVENGE_IDS[spellID] then key = "revenge" end
    if key and BASE[key] then S.Cast(key) end
    if key then m.lastRank, m.lastKey = spellID, key end
    local taunt = S.Which(spellID, TAUNTS[m.class])
    if m.lines(m) then
        if taunt then
            local f = FrameOf(m, now)
            if m.lastOtherCastAt == now then f.other = true end
            f.taunt = taunt
            -- The card goes to the enemy taunted, not one tabbed to before the frame is decided.
            -- A taunt cast at another unit (a mouseover) cannot be told: the test list says so.
            f.anchor = ns.CaptureMessageAnchor and ns.CaptureMessageAnchor() or nil
        elseif not (key == "shieldBlock" or (Plain(spellID) and (SELF_ONLY_TANKS[spellID]
            or (ns.PASSIVE_PROCS and ns.PASSIVE_PROCS[spellID])))) then
            m.lastOtherCastAt = now
            if m.frame_ and m.frame_.at == now then m.frame_.other = true end
        end
    end
    if m.block and key == "shieldBlock" then
        local b = m.block
        b.charges, b.at, b.run, b.unsure, b.maybe = BLOCK_CHARGES, now, b.run + 1, false, 0
        local run = b.run
        ns.After(BLOCK_SECONDS, function() BlockEnd(m, run) end)
        S.Note(m, "block: cast, " .. BLOCK_CHARGES .. " charges")
    end
    if not ns.ClassDisplaysOn() then return end
    Sweeps(m)
    Refresh(m)
end

-- A hit on the player: blocked whole ("BLOCK") or in part ("BLOCK_REDUCED" among its flags).
local function OnCombatHit(m, unit, action, descriptor)
    if unit ~= "player" then return end
    if not (Plain(action) and Plain(descriptor)) then
        S.Probe(1, "no", "secret flags")
        -- A hit that may have been a block, unread: Shield Block's charges cannot be told until
        -- its next cast.
        if m.block.charges > 0 and not m.block.unsure then
            m.block.unsure = true
            S.Note(m, "block: charges unsure, unread hit")
            Refresh(m)
        end
        return
    end
    if action == nil and descriptor == nil then return end
    local blocked = action == "BLOCK" or (type(descriptor) == "string" and descriptor:find("BLOCK", 1, true) ~= nil)
    if not blocked then return end
    -- Probe 1 is about the block flags themselves: ok once one came readable (as Prot.lua).
    S.Probe(1, "ok")
    local b = m.block
    if b.charges <= 0 then return end
    -- A block's report comes 0.2-0.9 s late: sooner after the cast it was a hit from before it,
    -- up to 0.9 s it may be either; such a one decides nothing on its own.
    local since = b.at and (ns.Now() - b.at) or BLOCK_LAG_MAX
    if since < BLOCK_LAG_MIN then S.Note(m, "block: before the cast"); return end
    if since < BLOCK_LAG_MAX then
        b.maybe = math.min(BLOCK_CHARGES, (b.maybe or 0) + 1)
        S.Note(m, "block: maybe before the cast")
        Refresh(m)
        return
    end
    b.charges = b.charges - 1
    S.Note(m, "block: hit taken, " .. b.charges .. " left")
    Refresh(m)
end

warrior.WantsEvent = function(m, event)
    if event == "UNIT_COMBAT" then
        return m.block.charges > 0 or Profile(m) or Db().warriorBlock == true
    end
    if event == "SPELL_UPDATE_COOLDOWN" then
        return m.shown or Profile(m)
    end
    return true
end
bear.WantsEvent = function(m, event)
    if event == "UNIT_COMBAT" then return false end
    if event == "SPELL_UPDATE_COOLDOWN" then
        return m.shown or Profile(m)
    end
    return true
end

local function OnEvent(m, event, ...)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellID = ...
        if unit == "player" and (m.shown or Profile(m) or CardOn(m) or (m.block and m.block.charges > 0)) then
            OnCast(m, spellID)
        end
    elseif event == "UNIT_COMBAT" then
        if m == warrior and (ns.ClassDisplaysOn() or m.block.charges > 0) then OnCombatHit(m, ...) end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        local active = m.shown or (S.inCombat and TileOn(m) and Profile(m))
        if active or Profile(m) then
            S.CooldownEvent(...)
            if active then
                Sweeps(m)
                Refresh(m, true)
            end
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        local lac = m.face and m.face.parts.lacerate
        -- The target container is told of a new target: a refresh, no registration (Managed AuraContainer,
        -- UpdateAllAuras; Catnip: "re-apply on PLAYER_TARGET_CHANGED for target containers").
        if lac and lac.container then
            if ns.ClassDisplaysOn() then pcall(lac.container.UpdateAllAuras, lac.container)
            else lac.targetPending = true end
        end
    else
        if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_EQUIPMENT_CHANGED" then
            if not S.Locked() then m.laid = false end
        end
        -- The shield taken off: Shield Block ends with it (wowsims/forever shield_block.go, deactivateWithoutShield).
        if event == "PLAYER_EQUIPMENT_CHANGED" and m == warrior and m.block.charges > 0 and ShieldOn() == false then
            m.block.charges = 0
            S.Note(m, "block: shield off")
        end
        Refresh(m)
        -- Bear Form, the role: whether the bear tile has its place out of a fight (TK.BearWanted).
        if m == bear then BearPlace() end
    end
end
warrior.OnEvent, bear.OnEvent = OnEvent, OnEvent

local function OnCombat(m, entering)
    if entering then
        if m == bear or TK.WarriorProfile() or WarriorDpsProfile() or Db().warriorTauntTile == "on" then StartTick() end
        Sweeps(m)
    else
        ticking = nil
        if not m.laid then Layout(m) end
        if m.face and m.face.parts.lacerate and Shown(m).lacerate then BuildLacerate(m) end
    end
    Refresh(m)
end
warrior.OnCombat, bear.OnCombat = OnCombat, OnCombat

local function OnProfile(m)
    if m.frame then m.laid = false; Layout(m) end
    Refresh(m)
    if m == bear then BearPlace() end
end
warrior.OnProfile, bear.OnProfile = OnProfile, OnProfile
local function OnOptionCombat(m)
    if S.inCombat and (m == bear or TK.WarriorProfile() or WarriorDpsProfile() or Db().warriorTauntTile == "on") then
        StartTick()
    end
    if not m.shown and TileOn(m) then Sweeps(m) end
    Refresh(m)
end
warrior.OnOptionCombat, bear.OnOptionCombat = OnOptionCombat, OnOptionCombat

warrior.anchor.OnUnlock = function(on) warrior.unlocked = on; if on then Layout(warrior) end; Refresh(warrior) end
bear.anchor.OnUnlock = function(on) bear.unlocked = on; if on then Layout(bear) end; Refresh(bear) end

-- /hc check: talents, stance or form as read, the tile's state, Shield Block's charges, why it is quiet.
-- Called for an inactive module too (another class: Specs.lua, S.CheckLines): no frame needed.
local function TF(v) return v == true and "T" or (v == false and "F" or "?") end

function TK.Fault(m, where, err)
    local text = m.key .. " " .. where .. ": " .. (ns.ErrorText and ns.ErrorText(err) or tostring(err))
    m.error = text:sub(1, 60)
    if ns.NoteError then ns.NoteError(m.key .. " " .. where, err) else S.lastError = text end
end

-- Options not at their default, each as key=value (settings only).
local function Changed(m, add)
    local db, list = Db(), {}
    for k, v in pairs(m.defaults) do
        if db[k] ~= nil and db[k] ~= v then list[#list + 1] = k .. "=" .. tostring(db[k]) end
    end
    table.sort(list)
    add("changed=" .. (list[1] or "none"))
    for i = 2, #list do add(list[i]) end
end

-- The tile as it stands: built, laid out, seen (alpha), moved from its place, unlocked.
local function Display(m, add)
    local f = m.frame
    if not f then add("frame=notBuilt"); return end
    local okA, alpha = pcall(function() return f:GetAlpha() end)
    local seen = f:IsShown() and (not okA or not Plain(alpha) or (alpha or 0) > 0)
    local db, key = Db(), m.anchor.key
    local moved = db[key .. "X"] ~= ns.DEFAULTS[key .. "X"] or db[key .. "Y"] ~= ns.DEFAULTS[key .. "Y"]
    add("frame=" .. (seen and "seen" or "unseen") .. " laid=" .. TF(m.laid == true) .. " anchor=" .. (moved and "moved" or "default")
        .. " unlocked=" .. TF(m.unlocked == true))
end

-- Each field: its spell's readiness as the tile reads it (ready/cooling, castable, shown where known).
local function Fields(m, add)
    local parts = {}
    local function Field(key, extra)
        parts[#parts + 1] = key:sub(1, 12) .. "=" .. tostring(S.Ready(key) or "?"):sub(1, 4) .. "/" .. TF(S.Usable(key))
            .. (S.Knows(key) == false and "/unknown" or "") .. (extra or "")
    end
    Field(m.def.taunt)
    for _, key in ipairs(m.def.reserves) do
        local left = ns.TankCDs and ns.TankCDs.ActiveLeft and ns.TankCDs.ActiveLeft(key) or nil
        Field(key, (left and left > 0) and ("/up" .. math.ceil(left)) or nil)
    end
    if m.def.block then Field("shieldBlock") end
    if m.def.revenge then Field("revenge") end
    add("fields")
    for _, part in ipairs(parts) do add(part) end
end

local function Head(m, add, talentKeys, isOn, offWhy)
    local classOn = S.Active(m)
    if not classOn then
        add("active=no why=class")
        if m.error then add("error=" .. m.error) end
        return false
    end
    add("active=" .. (isOn and "yes" or ("no why=" .. tostring(offWhy or "off"))))
    for _, key in ipairs(talentKeys) do add(key .. "=" .. TF(S.Talent(key))) end
    Changed(m, add)
    return true
end

function warrior.Check(m, add)
    local mode = TileMode(Db().warriorTauntTile)
    local prof = TK.WarriorProfile()
    local cardOn = CardOn(m)
    local shieldWarn = m.shieldWarnKind ~= nil
    local isOn = mode == "on" or shieldWarn or cardOn or (prof and (mode == "auto" or Db().warriorBlock == true))
    local unread = S.Talent("shieldSlam") == nil and S.Talent("defiance") == nil
    local noTalWhy = unread and "talent:unread" or "noTalent:shieldSlam/defiance"
    local offWhy = (prof and not isOn) and "option" or (not prof and noTalWhy or "option")
    if not Head(m, add, { "shieldSlam", "defiance" }, isOn, offWhy) then add("tile=off why=class"); return end
    if mode == "off" and Db().warriorBlock ~= true then add("tile=off why=option")
    elseif mode ~= "on" and not prof then add("tile=off why=" .. noTalWhy) end
    if S.registered.UNIT_COMBAT ~= true then add("block charges silent: UNIT_COMBAT not heard") end
    -- The resisted card starts from the HIVE log's spell miss line: without it, it stays quiet.
    if ns.db and ns.db.logSpellMisses == false then add("card silent: spell miss line off (Combat log page)") end
    local tanking = TK.WarriorTanking(mode == "on")
    local st = TK.state.warrior
    add("stance=" .. (st.stance == true and "def" or (st.stance == false and "other" or "unread")) .. "(" .. formRead.how .. ")"
        .. " battle=" .. TF(TK.BattleStance()))
    add("shield=" .. TF(st.shield ~= nil and st.shield or ShieldOn())
        .. " shieldWarn=" .. (Db().warriorShieldWarn ~= false and (m.shieldWarnKind or "ready") or "off"))
    add("tanking=" .. TF(tanking) .. (st.why and ("(" .. st.why .. ")") or ""))
    add(TileText(m))
    add(LayText(m))
    if m.face and m.face.drawn then add(DrawnText(m)) end
    Display(m, add)
    Fields(m, add)
    -- Mocking Blow wants Battle Stance: in Defensive Stance lit by its cooldown alone (State).
    add("mockLit=" .. TF(m.stateBuf and m.stateBuf.reserves and m.stateBuf.reserves.mockingBlow))
    -- Revenge reactive proc field: option, known, shown, lit and range.
    add("revenge opt=" .. TF(Db().warriorRevenge ~= false) .. " known=" .. TF(S.Knows("revenge"))
        .. " shown=" .. TF(Shown(m).revenge) .. " lit=" .. TF(m.stateBuf and m.stateBuf.revenge)
        .. " range=" .. TF(S.InRange("revenge")) .. " rend=" .. TF(Db().warriorRend == true))
    add("card=" .. TF(CardOn(m)) .. (S.linesWhy and ("(nolines:" .. tostring(S.linesWhy) .. ")") or ""))
    if m.lastRank then add((m.lastKey or "cast") .. "=" .. tostring(m.lastRank)) end
    if m.error then add("error=" .. m.error) end
end
function bear.Check(m, add)
    local mode = TileMode(Db().bearGrowlTile)
    local inForm = TK.BearTanking()
    local cardOn = CardOn(m)
    local wanted, wantWhy = TK.BearWanted()
    local isOn = mode == "on" or cardOn or (mode == "auto" and wanted == true)
    local offWhy = (mode == "off" and not cardOn) and "option" or "form"
    if not Head(m, add, { "lacerate", "primalBite" }, isOn, offWhy) then add("tile=off why=class"); return end
    if mode == "off" then add("tile=off why=option") end
    -- Out of a fight: whether the tile has its place (unlocked, the preview, the druid's main place) and why, and how
    -- far under the main place it stands (a feral tile over it).
    add("place=" .. (wanted and "stands" or "none") .. "(" .. tostring(wantWhy) .. ") role=" .. tostring(OwnRole() or "?")
        .. " drop=" .. string.format("%d", S.MainDrop and S.MainDrop("bearTankTile") or 0)
        .. (ns.unlocked and (" unlock=" .. (m.unlocked and "shown" or "hidden")) or ""))
    -- The resisted card starts from the HIVE log's spell miss line: without it, it stays quiet.
    if ns.db and ns.db.logSpellMisses == false then add("card silent: spell miss line off (Combat log page)") end
    local tanking = mode == "on" or inForm
    local st = TK.state.bear
    add("form=" .. (st.form == true and "bear" or (st.form == false and "other" or "unread")) .. "(" .. formRead.how .. ")")
    add("tanking=" .. TF(tanking))
    add(TileText(m))
    add(LayText(m))
    if m.face and m.face.drawn then add(DrawnText(m)) end
    Display(m, add)
    Fields(m, add)
    local show = Shown(m)
    add("shown lac=" .. TF(show.lacerate))
    local lac = m.face and m.face.parts.lacerate
    add("lacField=" .. (lac and (lac.container and "bound" or (lac.failed and ("failed:" .. lac.failed) or "none")) or "none"))
    add("card=" .. TF(CardOn(m)) .. (S.linesWhy and ("(nolines:" .. tostring(S.linesWhy) .. ")") or ""))
    if m.lastRank then add((m.lastKey or "cast") .. "=" .. tostring(m.lastRank)) end
    if m.error then add("error=" .. m.error) end
end

-- ---------------------------------------------------------------------------------------------
-- Options: WARRIOR -> Protection, DRUID -> Feral (Bear), each with its spell icons; the sounds on the Sounds page.
-- ---------------------------------------------------------------------------------------------
local PROFILE_NEEDS = { "shieldSlam", "defiance" }

-- show: what the preview shows, or a function that says it as it is laid out (an option the page holds). Fixed states
-- only: nothing here asks the player's talents or known spells (a class's preview may show another class's tile).
-- The preview keeps the TAUNT word's room over its row inside its frame (the stage and the class guide fit the frame).
local function Sample(def, state, show, alphaFn)
    return function(parent)
        local f = CreateFrame("Frame", nil, parent)
        local row = CreateFrame("Frame", nil, f)
        row:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
        local face = BuildFace(row, def)
        for _, r in ipairs(face.parts.taunt.reserves) do r.shown = true end
        local function Lay()
            local w, h = LayFace(row, face, type(show) == "function" and show() or show)
            row:SetSize(w, h)
            f:SetSize(w, h + LabelRoom())
            if alphaFn then f:SetAlpha(alphaFn()) end
        end
        Lay()
        PaintFace(face, state)
        -- A highlight chosen on the Tile look page lays the preview out anew, as it does the tile.
        function f.Refresh()
            Lay()
            PaintFace(face, state)
        end
        f.face, f.row = face, row
        return f
    end
end

-- The previews' states: the warrior's with Revenge lit (shown as its option says, or always in the full
-- preview), the bear's with Growl, Challenging Roar and Lacerate.
local WARRIOR_SAMPLE = { block = "charged", charges = 1, blockShare = 0.55, taunt = "ready",
    reserves = { mockingBlow = false, challengingShout = true }, revenge = true }
local WARRIOR_SHOW_FULL = { block = true, taunt = true, revenge = true }
local BEAR_SAMPLE = { taunt = "ready", reserves = { challengingRoar = false } }
local BEAR_SHOW = { taunt = true, lacerate = true }
local SAMPLE_FULL = {
    WARRIOR = Sample(warrior.def, WARRIOR_SAMPLE, WARRIOR_SHOW_FULL),
    DRUID = Sample(bear.def, BEAR_SAMPLE, BEAR_SHOW),
}
-- Every field of a class's tank tile, whatever the options and the player's own talents (a class preview):
-- TK.SampleFull(parent[, class]) -> frame, class "WARRIOR" (default) or "DRUID"; nil for another class. The frame has
-- :Refresh() as the options' previews do.
function TK.SampleFull(parent, class)
    local build = SAMPLE_FULL[class or "WARRIOR"]
    return build and build(parent) or nil
end

local function ModeGet(key) return function() return TileMode(Db()[key]) end end
local function ModeSet(key)
    return function(v)
        ns.SetOption(key, v)
        if ns.Specs and ns.Specs.OnOption then pcall(ns.Specs.OnOption) end
        if ns.OptionsChanged then ns.OptionsChanged() end
    end
end
local TANK_CHOICES = { { "auto", L.TANK_AUTO }, { "on", L.TANK_ON }, { "off", L.TANK_OFF } }

S.Page({
    key = "warriorTanking", group = "warrior", name = L.PAGE_WARRIOR_TANKING, module = warrior, order = 10, icon = S.SPEC_ICON.warriorTank,
    sub = L.PAGE_SUB_WARRIOR_TANKING,
    build = function(page, kit)
        local function Need(row) return kit.Needs(row, PROFILE_NEEDS) end
        kit.Heading(page, L.TANK_SEC_TAUNT, 355)
        kit.SegmentRow(page, "warriorTauntTile", L.TANK_TAUNT_TILE, L.TANK_TAUNT_TILE_TIP, 180, TANK_CHOICES, nil,
            L.TANK_WARRIOR_HINT, nil, ModeGet("warriorTauntTile"), ModeSet("warriorTauntTile"))
        Need(kit.ToggleRow(page, "warriorRevenge", L.TANK_REVENGE, L.TANK_REVENGE_TIP))
        if ns.TankCDs and ns.TankCDs.BuildOptions then ns.TankCDs.BuildOptions(page, kit, "WARRIOR", Need) end
        kit.Heading(page, L.TANK_SEC_BLOCK, 2565)
        Need(kit.ToggleRow(page, "warriorBlock", L.TANK_BLOCK, L.TANK_BLOCK_TIP))
        kit.ToggleRow(page, "warriorShieldWarn", L.TANK_SHIELD_WARN, L.TANK_SHIELD_WARN_TIP)
        kit.ToggleRow(page, "warriorRend", L.TANK_REND, L.TANK_REND_TIP)
        -- At the nameplates: the same section on all three tank pages (Plates.lua, P.BuildThreatOptions).
        if ns.Plates and ns.Plates.BuildThreatOptions then ns.Plates.BuildThreatOptions(page, kit, "WARRIOR", Need) end
    end,
    -- Revenge in the preview as its option says (the stage refreshes the preview as an option changes).
    sample = Sample(warrior.def, WARRIOR_SAMPLE, function()
        local db = Db()
        return { block = true, taunt = true, revenge = db.warriorRevenge ~= false }
    end, function() return TileOn(warrior) and 1 or 0.3 end),
})

S.Page({
    key = "druidTanking", group = "druid", name = L.PAGE_DRUID_TANKING, module = bear, order = 10, icon = S.SPEC_ICON.bear,
    sub = L.PAGE_SUB_DRUID_TANKING,
    build = function(page, kit)
        kit.Heading(page, L.TANK_SEC_GROWL, 6795)
        kit.SegmentRow(page, "bearGrowlTile", L.TANK_GROWL_TILE, L.TANK_GROWL_TILE_TIP, 180, TANK_CHOICES, nil,
            L.TANK_BEAR_HINT, nil, ModeGet("bearGrowlTile"), ModeSet("bearGrowlTile"))
        if ns.TankCDs and ns.TankCDs.BuildOptions then ns.TankCDs.BuildOptions(page, kit, "DRUID") end
        if ns.Plates and ns.Plates.BuildThreatOptions then ns.Plates.BuildThreatOptions(page, kit, "DRUID") end
    end,
    sample = Sample(bear.def, BEAR_SAMPLE, BEAR_SHOW, function() return TileOn(bear) and 1 or 0.3 end),
})

S.SoundRow({ key = "sndTauntResisted", label = "TANK_SND_TAUNT", tip = "TANK_SND_TAUNT_TIP", group = "warrior", section = "SEC_TANKING_WARRIOR" })
S.SoundRow({ key = "sndThreatWarn", label = "TANK_SND_THREAT", tip = "TANK_SND_THREAT_TIP", group = "warrior", section = "SEC_TANKING_WARRIOR" })
S.SoundRow({ key = "sndTankCDExpiring", label = "TANK_SND_CD_EXP", tip = "TANK_SND_CD_EXP_TIP", group = "warrior", section = "SEC_TANKING_WARRIOR" })
S.SoundRow({ key = "sndGrowlResisted", label = "TANK_SND_GROWL", tip = "TANK_SND_GROWL_TIP", group = "druid", section = "SEC_TANKING_DRUID" })
S.SoundRow({ key = "sndThreatWarn", label = "TANK_SND_THREAT", tip = "TANK_SND_THREAT_TIP", group = "druid", section = "SEC_TANKING_DRUID" })
S.SoundRow({ key = "sndTankCDExpiring", label = "TANK_SND_CD_EXP", tip = "TANK_SND_CD_EXP_TIP", group = "druid", section = "SEC_TANKING_DRUID" })

-- For the tests and the preview: a state painted as it would be.
TK.Refresh = Refresh
TK.State = State
-- For the tests: a face built and laid out as the tile's (every option and order).
TK.BuildFace, TK.LayFace = BuildFace, LayFace
TK.PLAQUE_W = PLAQUE_W

-- New Lacerate ranks into the bear tile's own container, out of combat (Plates.lua, P.Refilter).
function TK.RefilterLacerate(ids)
    if S.Locked() then return end
    local bearModule = TK.bear
    local lac = bearModule and bearModule.face and bearModule.face.parts.lacerate
    local c = lac and lac.container
    if not c then return end
    pcall(function()
        c:SetEnabled(false)
        c:SetAuraSlotCandidateFilters("Lacerate", { includeSpellIDs = ids })
        c:SetEnabled(true)
    end)
end
