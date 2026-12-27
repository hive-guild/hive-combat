-- Plates.lua: nameplate Signet-Dock for tanks, Overpower (MS/BT) and Execute marks.
-- Blizzard's plates are never touched: every piece here is a frame of the addon's own, anchored
-- beside a plate (never overlapping Blizzard's target arrows or HIVE's proc cards).
--
-- Signet-Dock layout (opposite Display.lua's proc cards by default: left when cards sit right/top,
-- right when db.pos == "left"; or pinned via db.plateDockSide):
--   * Both target and non-target plates default to a snug 3 px off the bar (plateTargetGap / plateDockGap,
--     each independently configurable 0..80 px under Placement, e.g. target 36-40 px for UIs with arrows).
--   * Signet size defaults to 26x26 (plateSignetSize configurable 20..36 px live even in combat;
--     percentage width scales as floor(s * 1.4 + 0.5) = 36x26 at default; word fallback 52x26).
--   * Inner slot (slot.tag): tank aggro signet — LOOSE (Ember "!"), TAUNT (Gold taunt icon),
--     calm % (Obsidian/Amber with 2 px threat meter + 2 px DPS class-color bottom bar),
--     hot % >= 97% (filled Amber, hysteresis to < 95%, pulsing + class-color bar), or
--     boss/state-only THREAT (filled Amber with pixel-drawn double chevron + class-color bar).
--   * Middle slot (slot.opTag): gold-framed Overpower spell-icon signet for Warriors
--     with Mortal Strike or Bloodthirst talented (Battle Stance IsSpellUsable with pin across
--     stance/target swaps, overlay glow, same-frame paired Berserker spell-dodge, and solo/5-man
--     delayed white-swing dodge pairing). Docks 3 px outside slot.tag, or inner when no tank signet.
--   * Outer slot (slot.execTag): Obsidian/steel-white spell-icon signet for EXEC (Warrior, skipped for Prot),
--     HOW (Paladin), or SW:D (Priest with Early Demise) at <= 20% HP via a native UnitHealthPercent
--     Step curve handed straight to SetAlpha (zero secret reads; word fallback if icon texture missing).
--     Sits 3 px outside slot.opTag / slot.tag when active, or takes the inner slot otherwise.
--   * Early aggro sound (sndThreatWarn, off by default, 6 s cooldown): fires on rising edge for any
--     active threat warning — including off-screen targets (tall raid bosses) via CheckTargetThreat.
--
-- No Sunder Armor or Lacerate stacks at the plates (every nameplate addon shows them). New
-- Lacerate ranks are still learned here from the player's casts, for the bear tile's Lacerate field (Tanks.lua).
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain = ns.Plain
local L = ns.L

local P = {}
ns.Plates = P

S.Text({
    TANK_THREAT_WARN = { "Early Aggro Warning", "Aggro-Vorwarnung" },
    TANK_THREAT_WARN_TIP = {
        "When a DPS gets close to pulling aggro: a percentage on your target, an arrow on other nameplates.",
        "Wenn dir ein DPS bei der Aggro nahekommt: am Ziel mit Prozent, an anderen Plaketten mit Pfeil.",
    },
    TANK_THREAT_MARGIN = { "Warn This Early", "So früh warnen" },
    TANK_THREAT_MARGIN_TIP = {
        "At 5% you're warned once a DPS is at 95% of pulling aggro.",
        "Bei 5 % kommt die Warnung, sobald ein DPS 95 % zum Aggro-Ziehen erreicht hat.",
    },
    TANK_SND_THREAT = { "Early Aggro Warning", "Aggro-Vorwarnung" },
    TANK_SND_THREAT_TIP = { "At most every 6 seconds.", "Höchstens alle 6 Sekunden." },
    PLATE_EXEC = { "Execute Range", "Hinrichten-Bereich" },
    PLATE_EXEC_HINT = { "", "" },
    PLATE_EXEC_TIP = {
        "A small icon at the nameplate from 20% health down.",
        "Ein kleines Symbol an der Namensplakette ab 20 % Leben.",
    },
    PLATE_OVERPOWER = { "Overpower", "Überwältigen" },
    PLATE_OVERPOWER_HINT = { "", "" },
    PLATE_OVERPOWER_TIP = {
        "A gold icon at the nameplate for 5 s after a dodge. With many melees on one target it can miss a few.",
        "Ein goldenes Symbol an der Namensplakette, 5 s nach dem Ausweichen. Bei vielen Nahkämpfern am Ziel fehlt "
            .. "mal eins.",
    },
    PLATE_SIGNETS_SEC = { "Nameplate Icons", "Plaketten-Symbole" },
    PLATE_DOCK_SIDE = { "Side", "Seite" },
    PLATE_DOCK_SIDE_TIP = {
        "Auto takes the side opposite your proc cards. At other enemies the execute icon makes room for the small cards.",
        "Auto nimmt die Seite gegenüber deinen Proc-Karten. An anderen Gegnern macht das Hinrichten-Symbol den kleinen "
            .. "Karten Platz.",
    },
    PLATE_TARGET_GAP = { "Gap at Target", "Abstand am Ziel" },
    PLATE_TARGET_GAP_TIP = {
        "Try 36 to 40 px if your UI shows target arrows next to the bar.",
        "Nimm 36 bis 40 px, wenn dein UI Zielpfeile neben dem Balken zeigt.",
    },
    PLATE_DOCK_GAP = { "Other Enemies", "Andere Gegner" },
    PLATE_DOCK_GAP_TIP = { "Gap at all other nameplates.", "Abstand an allen anderen Namensplaketten." },
    PLATE_EXAMPLE_TARGET = { "Your target", "Dein Ziel" },
    PLATE_EXAMPLE_OTHER = { "Other enemy", "Anderer Gegner" },
})

local C = {
    MAX = 40,               -- nameplate tokens a slot is kept for
    SIGNET_S = 26,          -- default square signet size (22x22 icon art -> crisp 32x32 mipmap, matches bar height)
    SIGNET_MIN = 20,
    SIGNET_MAX = 36,
    DOCK_GAP = 3,           -- gap between adjacent signets in the horizontal dock
    DEFAULT_GAP = 3,        -- snug default gap beside target & non-target plates (both configurable 0..80)
    GAP_MAX = 80,
    TICK = 0.5,
    ALL_GAP = 0.2,          -- throttle for non-plate threat events (raidN, target, bossN)
    HYSTERESIS = 2,         -- % drop below threshold before clearing target threat warning
    HOT_ON = 97,            -- % at which threat signet escalates to filled pulsing amber
    HOT_OFF = 95,           -- % below which hot threat signet cools back down on same target
    SOUND_CD = 6,           -- minimum seconds between optional early-aggro sounds
    NO_UI = "no UI.lua (restart)",   -- why no tags were built: UI.lua missing until the game restarts (Setup)
}

-- Colours from the design tokens only (§3, UI.COLOR / UI.SIGNAL). Filled are only LOOSE (alarm: ember) and the
-- hot threat (97 % and up, and the chevron: amber), as the kit's filled plaques: from the tone's light text colour at
-- the top to its line at the foot (§1, "gefüllt heißt jetzt"); TAUNT, OP, calm % and EXEC are hollow.
local UIT = ns.UI or {}
local TOK, SIG = UIT.COLOR or {}, UIT.SIGNAL or {}
local PAL = {
    black = TOK.key or { 0, 0, 0 },
    ink   = S.INK,   -- UI.COLOR.ink (its fallback in Specs.lua)
    text  = TOK.text or { 0.933, 0.941, 0.953 },
    alarmTop = TOK.cardEmber or { 1.000, 0.420, 0.478 },   -- LOOSE's fill, top
    alarmFoot = SIG.miss and SIG.miss.line or { 0.941, 0.176, 0.294 },
    amberTop = SIG.amber and SIG.amber.text or { 1.000, 0.780, 0.302 },   -- hot %/chevron fill, top
    amberFoot = SIG.amber and SIG.amber.line or { 0.961, 0.620, 0.141 },
    amberText = SIG.amber and SIG.amber.text or { 1.000, 0.780, 0.302 },
    nowText = SIG.now and SIG.now.text or { 1.000, 0.859, 0.451 },
}
-- EXEC's line and word: the light text colour, on purpose no signal (an execute often marks several plates at once).
local EXEC_TONE = { line = PAL.text, text = PAL.text }

local CLASS_COLORS = {
    WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, HUNTER = { 0.67, 0.83, 0.45 },
    ROGUE = { 1.00, 0.96, 0.41 }, PRIEST = { 1.00, 1.00, 1.00 }, SHAMAN = { 0.00, 0.44, 0.87 },
    MAGE = { 0.25, 0.78, 0.92 }, WARLOCK = { 0.53, 0.53, 0.93 }, DRUID = { 1.00, 0.49, 0.04 },
}
local HEAL_CLASSES = { PRIEST = true, DRUID = true, SHAMAN = true, PALADIN = true }

-- "nameplateN" -> N without a string match per event (threat events come for every raid member).
local PLATE_INDEX = {}
for i = 1, C.MAX do PLATE_INDEX["nameplate" .. i] = i end

S.Watch("judgement", 10)
S.Watch("overpower", 5)
S.WatchKnown("execute", "shadowWordDeath", "overpower")

local EVENTS = { NAME_PLATE_UNIT_ADDED = true, NAME_PLATE_UNIT_REMOVED = true, UNIT_THREAT_LIST_UPDATE = true,
    UNIT_THREAT_SITUATION_UPDATE = true, PLAYER_TARGET_CHANGED = true, UNIT_SPELLCAST_SUCCEEDED = true,
    SPELL_UPDATE_COOLDOWN = true, SPELL_UPDATE_USABLE = true, SPELL_ACTIVATION_OVERLAY_GLOW_SHOW = true,
    SPELL_ACTIVATION_OVERLAY_GLOW_HIDE = true, GROUP_ROSTER_UPDATE = true, PLAYER_ROLES_ASSIGNED = true,
    UPDATE_SHAPESHIFT_FORM = true, PLAYER_ENTERING_WORLD = true }

-- The settings: warriorLoose/warriorThreatWarn and bearLoose/bearThreatWarn are declared on the warrior's
-- and bear's modules (Tanks.lua); protLoose/protThreatWarn on Prot.lua. The shared lead margin, nameplate
-- execute and warrior Overpower signet toggles live here.
local m = S.Module({
    key = "plates",
    classes = { PALADIN = true, WARRIOR = true, DRUID = true, PRIEST = true },
    events = EVENTS,
    defaults = {
        tankThreatMargin = 10,
        plateExecute = true,
        plateOverpower = true,
        plateDockSide = "auto",
        plateTargetGap = 3,
        plateDockGap = 3,
        plateSignetSize = 26,
    },
})
P.module = m
S.Want(EVENTS)

local slots = {}             -- [index] = { unit, tag, execTag, plate, state, threatInfo, ... }
local stats = { threat = "?", detail = "none", loose = 0, taunt = 0, warn = 0, seen = 0, exec = "?", execArmed = 0 }
local tanks = {}             -- the group's other tanks, by unit token (read out of a fight)
local dps = {}               -- the group's DPS / unassigned non-tank, non-healer members (read out of a fight)
local healers = {}           -- the group's known healers (read out of a fight)
local tanksPending = false
local warnState = { active = false, lastSound = -99, source = nil, pct = nil, hot = false, targetGen = 0 }
local targetThreat = { active = false, hot = false, gen = 0 }
local targetGen = 0
P.slots, P.stats, P.tanks, P.dps, P.healers, P.warnState, P.targetThreat =
    slots, stats, tanks, dps, healers, warnState, targetThreat

local function Db() return ns.db or {} end
local function Class() return S.class or ns.PlayerClass() end
local function Tanks() return ns.Tanks end

local function Call(fn, a, b)
    if type(fn) ~= "function" then return false end
    if b ~= nil then return pcall(fn, a, b) end
    if a ~= nil then return pcall(fn, a) end
    return pcall(fn)
end

local function Yes(fn, a, b)
    if type(fn) ~= "function" then return false end
    local ok, v
    if b ~= nil then ok, v = pcall(fn, a, b)
    elseif a ~= nil then ok, v = pcall(fn, a)
    else ok, v = pcall(fn) end
    return ok and Plain(v) and v == true
end

P._active = {}
P._activeIdx = {}
P._byPlate = setmetatable({}, { __mode = "k" })

function P._Attach(slot, plate)
    local prev = slot.plate
    if prev == plate then
        if plate and P._byPlate[plate] ~= slot then P._byPlate[plate] = slot end
        if plate and not P._activeIdx[slot] then
            local act = P._active
            local idx = #act + 1
            act[idx] = slot
            P._activeIdx[slot] = idx
        end
        return
    end
    if prev and P._byPlate[prev] == slot then P._byPlate[prev] = nil end
    slot.plate = plate
    if plate then
        P._byPlate[plate] = slot
        if not P._activeIdx[slot] then
            local act = P._active
            local idx = #act + 1
            act[idx] = slot
            P._activeIdx[slot] = idx
        end
    else
        local idx = P._activeIdx[slot]
        if idx then
            local act = P._active
            local last = act[#act]
            act[idx] = last
            act[#act] = nil
            P._activeIdx[slot] = nil
            if last and last ~= slot then P._activeIdx[last] = idx end
        end
    end
end

function P._Detach(slot)
    P._Attach(slot, nil)
end

local function Supported()
    local cls = ns.PlayerClass()
    return cls == "PALADIN" or cls == "WARRIOR" or cls == "DRUID" or cls == "PRIEST"
end
P.Supported = Supported

local function DockSide()
    local opt = Db().plateDockSide
    if opt == "left" or opt == "right" then return opt end
    return Db().pos == "left" and "right" or "left"
end
P.DockSide = DockSide

-- The Execute signet's side. At other enemies it leaves the mini-cards' side (Display.lua, CompactSide) to them: in a
-- fight the client does not say whether it is seen, and its place kept free there held every card
-- 29 px off its plate.
local function ExecSide(side, isTarget)
    local pos = Db().pos
    if isTarget or pos == "top" or side ~= (pos == "left" and "right" or "left") then return side end
    return side == "left" and "right" or "left"
end
P.ExecSide = ExecSide

local function ClampGap(v)
    local n = tonumber(v)
    if not n then return C.DEFAULT_GAP end
    n = math.floor(n + 0.5)
    if n < 0 then return 0 elseif n > C.GAP_MAX then return C.GAP_MAX end
    return n
end

local function GapFor(isTarget)
    local db = Db()
    return isTarget and ClampGap(db.plateTargetGap) or ClampGap(db.plateDockGap)
end
P.GapFor = GapFor

local function SignetSize()
    local n = tonumber(Db().plateSignetSize)
    if not n then n = C.SIGNET_S end
    n = math.floor(n + 0.5)
    if n < C.SIGNET_MIN then n = C.SIGNET_MIN elseif n > C.SIGNET_MAX then n = C.SIGNET_MAX end
    local g = ns.GlobalScale and ns.GlobalScale() or 1
    if g ~= 1 then
        n = math.floor(n * g + 0.5)
        if n < 16 then n = 16 elseif n > 52 then n = 52 end
    end
    return n
end
P.SignetSize = SignetSize

local function PctWidth(s)
    s = s or SignetSize()
    return math.floor(s * 1.4 + 0.5)
end

local function ExecFbWidth(s)
    s = s or SignetSize()
    return math.max(46, math.floor(s * 2.0 + 0.5))
end

-- A signet's word or figure: 14 (UI.TYPE.WORD) from a signet of 24 up, 12 under it and for a
-- threat of 100 % and more (three figures in 36). Nothing under 12.
local function WordSize(s, wide)
    if wide or (s or C.SIGNET_S) < 24 then return (ns.UI and ns.UI.TYPE.MICRO) or 12 end
    return (ns.UI and ns.UI.TYPE.WORD) or 14
end

-- ---------------------------------------------------------------------------------------------
-- Pixel-clean drawing primitives for the Signet-Dock.
-- ---------------------------------------------------------------------------------------------
local function Unsnap(t)
    if not t then return t end
    if ns.UI and ns.UI.Unsnap then
        ns.UI.Unsnap(t)
    else
        if t.SetSnapToPixelGrid then pcall(t.SetSnapToPixelGrid, t, false) end
        if t.SetTexelSnappingBias then pcall(t.SetTexelSnappingBias, t, 0) end
    end
    return t
end

local function Solid(parent, layer, c, a, sublevel)
    local t = sublevel ~= nil and parent:CreateTexture(nil, layer, nil, sublevel) or parent:CreateTexture(nil, layer)
    t:SetColorTexture(c[1], c[2], c[3], a ~= nil and a or (c[4] or 1))
    return Unsnap(t)
end

-- A signet of the kit (UI.Signet): the key outside, a line of its tone inside (top, left, right;
-- the bottom too where it has no foot), the icon 2 in at the HUD's crop, no shadow and no bevel. Its figure (s.word, the
-- signet's time) sits in the middle with the figures' drop. s.pop / s.pulse: the pop (1.08 to 1) and the lines' two
-- pulses as it comes (UI.Arrive); nothing pulses on and on.
local function NewSignet(parent, sz, tone, foot)
    local s = ns.UI.Signet(parent, { size = sz, tone = tone, foot = foot })
    s.word = s.time
    s.pop, s.pulse = rawget(s, "hpPop"), rawget(s.rim, "hpPulse")
    return s
end

-- A filled signet's ground: the tone's gradient inside the key (as the kit's filled plaques), under the icon and lines.
local function AddFill(s, top, foot)
    local fill = s:CreateTexture(nil, "BORDER")
    fill:SetPoint("TOPLEFT", s, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -1, 1)
    fill:SetColorTexture(1, 1, 1, 1)
    local ok = type(_G.CreateColor) == "function" and fill.SetGradient and pcall(fill.SetGradient, fill, "VERTICAL",
        _G.CreateColor(foot[1], foot[2], foot[3], 1), _G.CreateColor(top[1], top[2], top[3], 1))
    if not ok then fill:SetColorTexture(foot[1], foot[2], foot[3], 1) end
    Unsnap(fill)
    s.fill = fill
    return fill
end

-- Places the figure in the middle (the figures' drop of its size) in a size and colour; ink without outline on a fill.
local function SetWord(s, size, filled, color)
    local drop = ns.UI and ns.UI.FigureDrop(size) or 0
    ns.SetFont(s.word, size, filled and "" or "OUTLINE")
    s.word:ClearAllPoints()
    s.word:SetPoint("CENTER", s, "CENTER", 0, drop)
    s.word:SetTextColor(color[1], color[2], color[3])
    if s.word.SetShadowOffset then s.word:SetShadowOffset(0, 0) end
end

-- Pixel-drawn double upward chevron (^^) centered with integer TOP offsets (no half-pixel rows at 20..36 px).
local CHEVRON_ROWS = {
    -- Top chevron (row 0..3)
    { dx = 0, row = 0, w = 2 },
    { dx = -1, row = 1, w = 2 }, { dx = 1, row = 1, w = 2 },
    { dx = -2, row = 2, w = 2 }, { dx = 2, row = 2, w = 2 },
    { dx = -3, row = 3, w = 2 }, { dx = 3, row = 3, w = 2 },
    -- Bottom chevron (row 5..8)
    { dx = 0, row = 5, w = 2 },
    { dx = -1, row = 6, w = 2 }, { dx = 1, row = 6, w = 2 },
    { dx = -2, row = 7, w = 2 }, { dx = 2, row = 7, w = 2 },
    { dx = -3, row = 8, w = 2 }, { dx = 3, row = 8, w = 2 },
}

local function LayoutChevron(holder, size)
    if not (holder and holder.segs) then return end
    size = size or C.SIGNET_S
    local u = size >= 24 and 2 or 1   -- 14 x 18 from a signet of 24
    local topY = math.floor((size - 9 * u) / 2)
    if holder._unit == u and holder._topY == topY then return end
    holder._unit, holder._topY = u, topY
    for i = 1, #CHEVRON_ROWS do
        local px = CHEVRON_ROWS[i]
        local t = holder.segs[i]
        t:ClearAllPoints()
        t:SetPoint("TOP", holder, "TOP", px.dx * u, -(topY + px.row * u))
        t:SetSize(px.w * u, u)
    end
end

local function BuildChevron(parent, size)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetAllPoints(parent)
    holder.segs = {}
    for i = 1, #CHEVRON_ROWS do
        holder.segs[i] = Solid(holder, "OVERLAY", PAL.ink, 1, 3)
    end
    LayoutChevron(holder, size)
    holder:Hide()
    return holder
end

-- ---------------------------------------------------------------------------------------------
-- Who gets what.
-- ---------------------------------------------------------------------------------------------
local function TankSpecProfile()
    local class = Class()
    if class == "PALADIN" then return S.Has("holyShield") end
    if class == "WARRIOR" then return Tanks() ~= nil and Tanks().WarriorProfile() end
    if class == "DRUID" then return true end
    return false
end

local function TankingStance()
    local class, tk = Class(), Tanks()
    if class == "WARRIOR" then return tk ~= nil and tk.WarriorTanking() end
    if class == "DRUID" then return tk ~= nil and tk.BearTanking() end
    local prot = ns.Prot
    if prot and prot.RFDown and prot.RFDown() then return false end
    return true
end

-- The setting and the talents (built for, out of a fight); LooseOn adds stance and form.
local function LooseProfile()
    if Db().combatWarnings == false then return false end
    if not TankSpecProfile() then return false end
    local db, class = Db(), Class()
    if class == "PALADIN" then return db.protLoose ~= false end
    if class == "WARRIOR" then return db.warriorLoose == true end
    if class == "DRUID" then return db.bearLoose == true end
    return false
end
local function LooseOn()
    -- The marks follow their own switches, not the messages' one.
    return LooseProfile() and TankingStance()
end
P.LooseOn = LooseOn

local function ThreatWarnProfile()
    if Db().combatWarnings == false or not TankSpecProfile() then return false end
    local db, class = Db(), Class()
    if class == "PALADIN" then return db.protThreatWarn ~= false end
    if class == "WARRIOR" then return db.warriorThreatWarn ~= false end
    if class == "DRUID" then return db.bearThreatWarn ~= false end
    return false
end
local function ThreatWarnOn()
    return ThreatWarnProfile() and TankingStance()
end
P.ThreatWarnOn = ThreatWarnOn

local lastFury = false
local function TauntReady()
    local class = Class()
    if class == "PALADIN" then
        -- Seal of Fury as the shield tile knows it (Prot.lua, FuryUp: its 30 s, or until another seal is cast;
        -- after a switch to Command the plate must not say TAUNT). Without that module: none.
        local prot = ns.Prot
        local fury = prot and prot.FuryUp and prot.FuryUp() == true or false
        lastFury = fury
        return fury and prot.TauntChoice() ~= nil
    end
    local tk = Tanks()
    return tk ~= nil and tk.TauntReady(class) == true
end
P.TauntReady = TauntReady

local function TauntIconSpec(class)
    class = class or Class()
    if class == "PALADIN" then return "judgement" end
    if class == "DRUID" then return "growl" end
    return "taunt"
end

-- ---------------------------------------------------------------------------------------------
-- Nameplate Execute signet (P3.2): EXEC (Warrior), HOW (Paladin), SW:D (Priest with Early Demise)
-- at <= 20% HP via a native UnitHealthPercent Step curve (zero secret reads, fail-closed).
-- Grouped into one table to stay well below Lua 5.1's local/upvalue limits.
-- ---------------------------------------------------------------------------------------------
local E = {
    HAMMER_RANKS = { 24275, 24274, 24239 },
    hammerKnown = nil,
    curve = nil,
    on = false,
}
P.Exec = E

function E.RefreshHammer()
    if S.Locked() or type(ns.PlayerKnows) ~= "function" then return end
    local answer, answered = nil, false
    for _, id in ipairs(E.HAMMER_RANKS) do
        local ok, known = pcall(ns.PlayerKnows, id)
        if ok and known == true then answer = true; break end
        if ok and known == false then answered = true end
    end
    if answer == nil and answered then answer = false end
    E.hammerKnown = answer
end

function E.Supported(class)
    class = class or Class()
    return class == "WARRIOR" or class == "PALADIN" or class == "PRIEST"
end
P.ExecSupported = E.Supported

function E.Word(class)
    class = class or Class()
    if class == "WARRIOR" then return "EXEC" end
    if class == "PALADIN" then return "HOW" end
    if class == "PRIEST" then return "SW:D" end
    return nil
end
P.ExecWord = E.Word

function E.Icon(class)
    class = class or Class()
    if class == "WARRIOR" then return "execute" end
    if class == "PALADIN" then return E.HAMMER_RANKS[1] end
    if class == "PRIEST" then return "shadowWordDeath" end
    return nil
end
P.ExecIcon = E.Icon

function E.ProtExcluded(class)
    if (class or Class()) ~= "WARRIOR" then return false end
    if S.Has("shieldSlam") then return true end
    if S.Has("defiance") and not (S.Has("mortalStrike") or S.Has("bloodthirst")) then return true end
    return false
end

function E.HasSpell(class)
    class = class or Class()
    if class == "WARRIOR" then
        if E.ProtExcluded(class) then return false end
        return S.Knows("execute") == true
    end
    if class == "PALADIN" then return E.hammerKnown == true end
    if class == "PRIEST" then return S.Has("earlyDemise") and S.Knows("shadowWordDeath") == true end
    return false
end

function E.Profile()
    if not E.Supported() then return false end
    if Db().plateExecute == false or not ns.ClassDisplaysOn() then return false end
    return E.HasSpell()
end
P.ExecProfile = E.Profile

function E.On() return E.Profile() end
P.ExecOn = E.On

function E.Curve()
    local util = _G.C_CurveUtil
    local step = _G.Enum and _G.Enum.LuaCurveType and _G.Enum.LuaCurveType.Step
    if not (util and type(util.CreateCurve) == "function" and step) then return nil, "noCurve" end
    if E.curve and E.curveUtil == util then return E.curve end
    local ok, cv = pcall(function()
        local c = util.CreateCurve()
        c:SetType(step)
        c:AddPoint(0, 1)
        c:AddPoint(0.20, 1)
        c:AddPoint(0.2001, 0)
        c:AddPoint(1, 0)
        return c
    end)
    if not ok or not cv then return nil, "curveRefused" end
    E.curve, E.curveUtil = cv, util
    return cv
end

-- Shared Obsidian & steel-white Execute signet face (used both at nameplates and in RaidAssist preview).
-- Concentric solid layers + Unsnap on all textures (including icon) keep every 1 px edge razor-sharp on moving plates.
function P.BuildExecSignet(parent, size)
    local sz = size or SignetSize()
    local f = NewSignet(parent, sz, EXEC_TONE, false)
    f.icon:Hide()
    SetWord(f, WordSize(sz), false, PAL.text)
    f.word:SetText("EXEC")
    f.word:Hide()
    return f
end

-- Applies the class's Execute spell icon (square icon signet) or a clean obsidian/steel-white word fallback.
function P.PaintExecSignet(signet, wordText, iconSpec, size)
    local sz = size or SignetSize()
    if not signet then return false, sz end
    signet.word:SetText(wordText or "EXEC")
    ns.SetFont(signet.word, WordSize(sz), "OUTLINE")
    local tex = iconSpec and S.SpellTexture and S.SpellTexture(iconSpec) or nil
    if tex then
        signet.icon:SetTexture(tex)
        signet.icon:Show()
        signet.word:Hide()
        signet:SetSize(sz, sz)
        return true, sz
    end
    signet.icon:Hide()
    signet.word:Show()
    local fbW = ExecFbWidth(sz)
    signet:SetSize(fbW, sz)
    return false, fbW
end

-- Whether a card on the execute signet's side has to leave it its place (P.SideOffset).
function E.Room(slot, wants)
    if (slot.execRoom == true) == wants then return end
    slot.execRoom = wants
    if ns.RestackCards and slot.plate then ns.RestackCards(slot.plate) end
end

function E.Hide(slot)
    if slot and slot.execTag and slot.execShown ~= false then
        slot.execTag:SetAlpha(0)
        slot.execTag:Hide()
        slot.execShown = false
        slot.execRoom = false   -- a card that is up stays where it is: its enemy has just died, most of the time
    end
end

local Place -- forward declaration (Paint/E.Update call Place when width or visibility shifts)
local passSide, passGapTarget, passGapOther, passSz, passExecWord, passExecIcon

function E.Update(slot, canAttack, isDead, inPass)
    if not (slot and slot.plate and S.inCombat and E.on) then E.Hide(slot); return end
    if canAttack == nil then canAttack = Yes(_G.UnitCanAttack, "player", slot.unit) end
    if isDead == nil then isDead = Yes(_G.UnitIsDead, slot.unit) end
    if not canAttack or isDead then
        E.Hide(slot)
        return
    end
    if not slot.execTag then
        if not P._EnsureTag(slot) then E.Hide(slot); return end
        if Place then Place(slot, inPass) end
    end
    if slot.execPlaced ~= slot.plate then E.Hide(slot); return end
    local unit = slot.unit
    local get = _G.UnitHealthPercent
    if type(get) ~= "function" then
        stats.exec = "noApi"
        E.Hide(slot)
        return
    end
    local cv, why = E.Curve()
    if not cv then
        stats.exec = why or "noCurve"
        E.Hide(slot)
        return
    end
    local ok, val = pcall(get, unit, false, cv)
    if not ok then
        E.passErr = "refused"
        stats.exec = "refused"
        E.Hide(slot)
        return
    end
    -- Fail closed on plain non-number (e.g. nil); never read or compare a secret value.
    if Plain(val) and type(val) ~= "number" then
        E.passErr = "nil"
        stats.exec = "nil"
        E.Hide(slot)
        return
    end
    local word = passExecWord
    if word == nil then word = E.Word() or "EXEC"; passExecWord = word end
    local iconSpec = passExecIcon
    if iconSpec == nil then iconSpec = E.Icon() or false; passExecIcon = iconSpec end
    iconSpec = iconSpec or nil
    local sz = passSz or SignetSize()
    if slot.execPlate then
        if slot.execWord ~= word or slot.execIcon ~= iconSpec or not slot.execDecorated or slot.execSize ~= sz then
            local hasIcon, w = P.PaintExecSignet(slot.execPlate, word, iconSpec, sz)
            slot.execWord, slot.execIcon, slot.execDecorated, slot.execSize = word, iconSpec, hasIcon, sz
            if slot.execW ~= w or slot.execH ~= sz then
                slot.execW, slot.execH = w, sz
                slot.execTag:SetSize(w, sz)
                if Place then Place(slot) end
            end
        end
    end
    local okSet = pcall(slot.execTag.SetAlpha, slot.execTag, val)
    if not okSet then
        stats.exec = "alphaRefused"
        E.Hide(slot)
        return
    end
    if not slot.execShown then
        slot.execTag:Show()
        slot.execShown = true
    end
    -- A secret alpha cannot be asked whether the signet is seen: then its place stays free. A plain one says it.
    E.Room(slot, not Plain(val) or val > 0)
    if not E.passErr then stats.exec = "ok" end
    stats.execArmed = (stats.execArmed or 0) + 1
end

-- ---------------------------------------------------------------------------------------------
-- Nameplate Overpower proc signet: Warrior only, for Arms, Fury
-- and a warrior levelling towards them (OP.Talented), not Protection. Grouped into one table to keep Lua 5.1 local/upvalue counts low.
-- Signals (all 16001-safe, zero secret reads, zero protected AuraContainers on nameplates):
--   1. Battle Stance: plain C_Spell.IsSpellUsable (usable == true; covers dodges + Arms Bloodthrill).
--      Pins a 5 s window on rising edge so target/stance swaps keep the signet on the dodged mob;
--      bare noPower == true without an active proc window stays quiet (avoids false signets at 0 rage).
--   2. Stance-independent: SPELL_ACTIVATION_OVERLAY_GLOW_SHOW/_HIDE / C_SpellActivationOverlay.
--   3. Stance-independent (Berserker Stance / multi-target):
--      a) Same-frame (<= 20 ms) paired own HIVE combat log SPELL_MISSED_DODGE (everywhere) or MSBT
--         SPELL_MISSED (solo & 5-man only; silent in raids) + UNIT_COMBAT("target", "DODGE") -> 5 s proc timer.
--      b) Delayed white-swing pairing (out of Battle Stance): own SWING_MISSED (excluding extra
--         attacks) + UNIT_COMBAT("target", "DODGE") in [0.45..0.78 s] (17/17 real hive-1311* Paladin
--         misses without an in-flight cast in 0.521..0.667 s; 3/3 with an in-flight cast shifted to
--         ~1.5..1.7 s, so any non-passive player cast drops still-open swings). Solo shows at once
--         and records min/max swing-outcome lag for /hc check; any group holds display quietly until
--         swingAt + 0.78 s so a trailing own PARRY/MISS cancels with zero false flash. Raids too since 1.3.0: the
--         own swing's outcome falls into its window, so dodges alone in it are the own dodge, however many others
--         hit the target. A foreign miss in it only costs the signet. Modelled on 23 server logs (7,052 white
--         misses of warriors): about half of their dodges shown, none of them another player's.
-- ---------------------------------------------------------------------------------------------
local OP = {
    WINDOW = 5.0,
    PAIR_GAP = 0.020001, -- 20 ms inclusive with float rounding margin (e.g. 8000.020 - 8000.000)
    SWING_MIN = 0.45,
    SWING_MAX = 0.78,
    SWING_EPS = 0.000001,
    SWING_LIMIT = 4,
    EXTRA_GUARD = 0.25,  -- suppress extra-attack SWING_MISSED whose UNIT_COMBAT arrives ~2.1 s late
    TARGET_MISS = { DODGE = true, PARRY = true, MISS = true, BLOCK = true, IMMUNE = true,
        EVADE = true, DEFLECT = true, ABSORB = true },
    on = false,
    overlayOn = false,
    overlayAt = nil,
    spellDodgeAt = nil,
    spellOtherAt = nil,
    targetDodgeAt = nil,
    extraAt = nil,
    soloSwingAt = nil,
    soloLagN = 0,
    soloLagMin = nil,
    soloLagMax = nil,
    usableActive = false,
    usablePinUntil = nil,
    usableTargetGen = nil,
    swings = {},
    pendingConfirm = {},
    confirmGen = 0,
    confirmAt = nil,
    seen = { usable = 0, overlay = 0, spell = 0, swing = 0, consumed = 0, castDrop = 0, revoked = 0, unplaced = 0 },
    lastSrc = "none",
    sweepGen = 0,
    sweepAt = nil,
}
P.Overpower = OP

-- Arms and Fury, and a warrior still levelling towards them; not Protection. An unread talent is no answer.
function OP.Talented()
    if S.Has("mortalStrike") or S.Has("bloodthirst") then return true end
    return S.Talent("mortalStrike") == false and S.Talent("bloodthirst") == false
        and S.Talent("shieldSlam") == false and S.Talent("defiance") == false
end

function OP.Profile()
    if Class() ~= "WARRIOR" then return false end
    if Db().plateOverpower == false or not ns.ClassDisplaysOn() then return false end
    if not OP.Talented() then return false end
    return S.Knows("overpower") == true
end
P.OverpowerProfile = OP.Profile

-- The Arms and the Fury tile show Overpower out of Battle Stance too (Arms.lua, Fury.lua), with or without the icon on the
-- nameplate.
function OP.Wanted()
    if OP.Profile() then return true end
    return Class() == "WARRIOR" and ns.ClassDisplaysOn() and OP.Talented() and S.Knows("overpower") == true
        and ((ns.Arms and ns.Arms.TileOn and ns.Arms.TileOn()) or (ns.Fury and ns.Fury.OverpowerOn and ns.Fury.OverpowerOn())) == true
end
P.OverpowerWanted = OP.Wanted

function OP.On() return OP.Profile() end
P.OverpowerOn = OP.On

-- Once both halves of a dodge are available, follow them for this fight
-- even while the signet is hidden. Never request a listener for a pause.
function OP.Tracking()
    return (S.inCombat and OP.watching) or OP.Wanted()
end

function P.WantTargetDodge()
    return OP.Tracking()
end

function OP.ActiveCount()
    local n, act = 0, P._active
    for i = 1, #act do
        local slot = act[i]
        if slot.plate and slot.opShown == true then n = n + 1 end
    end
    return n
end

-- The Signet-Dock's language: hollow, a gold line inside the key ("jetzt": Overpower is up); waiting for
-- rage it is drained and darkened in slate.
function P.BuildOpSignet(parent, size)
    local sz = size or SignetSize()
    local s = NewSignet(parent, sz, "now", false)
    s.icon:Hide()
    SetWord(s, WordSize(sz), false, PAL.nowText)
    s.word:SetText("OP")
    s.word:Hide()
    return s
end

-- Ready (gold) or waiting for rage (slate, drained): only when it changes.
function P.PaintOpMode(s, mode)
    if not s or s._opMode == mode then return end
    s._opMode = mode
    local waiting = mode == "nopower"
    s:SetTone(waiting and "wait" or "now")
    s:SetDim(waiting)
end

function P.PaintOpSignet(s)
    if not s then return false end
    if s._hasIcon then return true end
    local tex = S.SpellTexture and S.SpellTexture("overpower") or nil
    if tex then
        s.icon:SetTexture(tex)
        s.icon:Show()
        s.word:Hide()
        s._hasIcon = true
        return true
    end
    s.icon:Hide()
    s.word:Show()
    return false
end

function OP.OverlayActive(now)
    now = now or ns.Now()
    if OP.overlayOn then
        if not OP.overlayAt or (now - OP.overlayAt) < OP.WINDOW then return true end
        OP.overlayOn, OP.overlayAt = false, nil
    end
    local sao = _G.C_SpellActivationOverlay
    if not (sao and type(sao.IsSpellOverlayed) == "function") then return false end
    local rank = S.Rank("overpower")
    if not rank then return false end
    local ok, on = pcall(sao.IsSpellOverlayed, rank)
    return ok and Plain(on) and on == true
end

function OP.InRaid()
    return Yes(_G.IsInRaid)
end

function OP.InGroup()
    return Yes(_G.IsInGroup) or OP.InRaid()
end

-- The target's window after a dodge, in any stance, for the Arms tile: with the nameplate's icon switched off, or on a
-- target without a nameplate, too.
function P.OverpowerWindow()
    if not (S.inCombat and OP.Tracking()) then return false end
    local now = ns.Now()
    local win = OP.window
    if win and win.gen == targetGen and now < win.untilAt then return true end
    if OP.OverlayActive(now) then return true end
    local act = P._active
    for i = 1, #act do
        local slot = act[i]
        if slot.plate and slot.opUntil and now < slot.opUntil and Yes(_G.UnitIsUnit, slot.unit, "target") then return true end
    end
    return false
end

function OP.Hide(slot)
    if not (slot and slot.opTag) then return end
    slot.opUnplaced = nil
    if slot.opShown ~= false then
        slot.opTag:Hide()
        slot.opShown = false
        if ns.RestackCards and slot.plate then ns.RestackCards(slot.plate) end
        if Place then Place(slot) end
    end
end

function OP.ClearPending()
    OP.spellDodgeAt = nil
    OP.spellOtherAt = nil
    OP.targetDodgeAt = nil
    OP.extraAt = nil
    OP.soloSwingAt = nil
    for i = #OP.swings, 1, -1 do OP.swings[i] = nil end
    for i = #OP.pendingConfirm, 1, -1 do OP.pendingConfirm[i] = nil end
    OP.confirmGen = (OP.confirmGen or 0) + 1
    OP.confirmAt = nil
end

-- An own non-passive cast while a white swing is in flight shifts that swing's UNIT_COMBAT target outcome
-- past the [0.45..0.78 s] window (~1.5..1.7 s in Forever traces). Drop still-open swings so they cannot pair
-- with a teammate's dodge; leave already-paired pendingConfirm entries untouched (a raid's are dropped too).
function OP.OnPlayerCast(now, spellID)
    if not (S.inCombat and OP.Tracking()) then return end
    if Plain(spellID) and ns.PASSIVE_PROCS and ns.PASSIVE_PROCS[spellID] then return end
    now = now or ns.Now()
    if OP.soloSwingAt and (now - OP.soloSwingAt) > OP.PAIR_GAP then
        OP.soloSwingAt = nil
    end
    -- In a raid a waiting dodge may be another player's, and the own outcome that would call it off now comes late.
    if OP.InRaid() then
        for i = #OP.pendingConfirm, 1, -1 do
            OP.pendingConfirm[i] = nil
            OP.seen.castDrop = (OP.seen.castDrop or 0) + 1
        end
    end
    local sw = OP.swings
    if #sw == 0 then return end
    OP.PruneSwings(now)
    local i = 1
    while i <= #sw do
        if (now - sw[i]) > OP.PAIR_GAP then
            table.remove(sw, i)
            OP.seen.castDrop = (OP.seen.castDrop or 0) + 1
        else
            i = i + 1
        end
    end
end

function OP.RecordSoloLag(now)
    local at = OP.soloSwingAt
    if not at then return end
    if Yes(_G.IsInGroup) or OP.InRaid() then
        OP.soloSwingAt = nil
        return
    end
    local lag = now - at
    if lag >= 0.05 and lag <= 2.00 then
        OP.soloLagN = (OP.soloLagN or 0) + 1
        if not OP.soloLagMin or lag < OP.soloLagMin then OP.soloLagMin = lag end
        if not OP.soloLagMax or lag > OP.soloLagMax then OP.soloLagMax = lag end
        OP.soloSwingAt = nil
    elseif lag > 2.00 then
        OP.soloSwingAt = nil
    end
end

function OP.PruneSwings(now)
    local lim = OP.SWING_MAX + OP.SWING_EPS
    local sw = OP.swings
    while #sw > 0 and (now - sw[1]) > lim do table.remove(sw, 1) end
end

function OP.ClearAll()
    OP.overlayOn = false
    OP.overlayAt = nil
    OP.window = nil
    OP.usableActive = false
    OP.usablePinUntil = nil
    OP.usableTargetGen = nil
    OP.ClearPending()
    for _, slot in pairs(slots) do
        slot.opUntil = nil
        slot.opMarkedAt = nil
        slot.opSrc = nil
        slot.opUsableOn = nil
        slot.opUnplaced = nil
        OP.Hide(slot)
    end
end

local function InBattleStance()
    if ns.Tanks and type(ns.Tanks.BattleStance) == "function" then
        return ns.Tanks.BattleStance() == true
    end
    if ns.Arms and type(ns.Arms.Stance) == "function" then
        return ns.Arms.Stance() == "battle"
    end
    return false
end

function OP.Update(slot, resuming, canAttack, isDead, inPass)
    if not (slot and slot.plate and S.inCombat and OP.on) then
        if slot then slot.opUsableOn = nil end
        OP.Hide(slot)
        return
    end
    local unit = slot.unit
    if canAttack == nil then canAttack = Yes(_G.UnitCanAttack, "player", unit) end
    if isDead == nil then isDead = Yes(_G.UnitIsDead, unit) end
    if not canAttack or isDead then
        if slot.isTarget and InBattleStance() then
            OP.usableActive, OP.usablePinUntil, OP.usableTargetGen = false, nil, nil
        end
        slot.opUntil, slot.opMarkedAt, slot.opSrc, slot.opUsableOn = nil, nil, nil, nil
        OP.Hide(slot)
        return
    end
    local curPass = OP.batchPass
    if curPass then
        if OP.passId == curPass then
            if OP.passCooling then
                slot.opUsableOn = false
                OP.Hide(slot)
                return
            end
        else
            OP.passId = curPass
            OP.passCooling = S.Ready("overpower") == "cooling"
            if OP.passCooling then
                slot.opUsableOn = false
                OP.Hide(slot)
                return
            end
        end
    elseif S.Ready("overpower") == "cooling" then
        slot.opUsableOn = false
        OP.Hide(slot)
        return
    end
    local now = ns.Now()
    if slot.opUntil and now >= slot.opUntil then
        slot.opUntil, slot.opMarkedAt, slot.opSrc = nil, nil, nil
    end

    local mode, src = nil, nil
    if slot.isTarget then
        local usable, noPower = S.Usable("overpower")
        if usable == true then
            mode, src = "ready", "usable"
            if not slot.opUsableOn then
                slot.opUsableOn = true
                local hadWindow = slot.opUntil and now < slot.opUntil
                if not hadWindow then
                    if not resuming then OP.seen.usable = (OP.seen.usable or 0) + 1 end
                    -- Pin on a true Battle Stance rising edge (or same-target plate reappear with remaining time).
                    -- Tabbing to a second mob while usable stays continuously true (e.g. Arms Bloodthrill)
                    -- shows while targeted without pinning a false 5 s window onto the non-dodging mob.
                    local remaining = OP.usableActive and OP.usableTargetGen == targetGen
                        and OP.usablePinUntil and now < OP.usablePinUntil
                    if InBattleStance() and (remaining or (not resuming and not OP.usableActive)) then
                        local pinUntil = remaining and OP.usablePinUntil or (now + OP.WINDOW)
                        slot.opUntil = pinUntil
                        slot.opMarkedAt = pinUntil - OP.WINDOW
                        slot.opSrc = "usable"
                        OP.usablePinUntil = pinUntil
                        OP.usableTargetGen = targetGen
                        OP.QueueSweep(pinUntil - now)
                        if P.StartTick then P.StartTick() end
                    end
                end
            end
            if InBattleStance() then
                if not OP.usableActive or (slot.opSrc == "usable" and slot.opUntil and now < slot.opUntil) then
                    OP.usableTargetGen = targetGen
                    if slot.opUntil and now < slot.opUntil then OP.usablePinUntil = slot.opUntil end
                end
                OP.usableActive = true
            end
        else
            slot.opUsableOn = false
            if InBattleStance() and usable == false and noPower == false then
                OP.usableActive = false
                OP.usablePinUntil = nil
                OP.usableTargetGen = nil
            end
            if OP.OverlayActive(now) then
                mode, src = (noPower == true and "nopower" or "ready"), "overlay"
            elseif slot.opUntil and now < slot.opUntil then
                -- In Battle Stance, IsSpellUsable is authoritative immediately for a usable-pinned window
                -- and after the initial 250 ms settle window for combat-log dodge windows.
                if InBattleStance() and usable == false and noPower == false
                    and (slot.opSrc == "usable" or (now - (slot.opMarkedAt or 0)) > 0.25) then
                    slot.opUntil, slot.opMarkedAt, slot.opSrc = nil, nil, nil
                else
                    mode, src = (noPower == true and "nopower" or "ready"), slot.opSrc or "dodge"
                end
            end
        end
    else
        slot.opUsableOn = false
        if slot.opUntil and now < slot.opUntil then
            mode, src = "ready", slot.opSrc or "dodge"
        end
    end

    if not mode then
        OP.Hide(slot)
        return
    end
    if not slot.opTag then
        if not P._EnsureTag(slot) then OP.Hide(slot); return end
        if Place then Place(slot, inPass) end
    end
    if slot.opPlaced ~= slot.plate then
        if not slot.opUnplaced then
            OP.seen.unplaced = (OP.seen.unplaced or 0) + 1
            slot.opUnplaced = true
        end
        if slot.opShown ~= false then
            slot.opTag:Hide()
            slot.opShown = false
            if ns.RestackCards then ns.RestackCards(slot.plate) end
            if Place then Place(slot, inPass) end
        end
        return
    end
    slot.opUnplaced = nil

    local sz = (inPass and passSz) or SignetSize()
    if slot.opSize ~= sz then
        slot.opSize = sz
        slot.opTag:SetSize(sz, sz)
        if slot.opPlate and slot.opPlate.word then
            ns.SetFont(slot.opPlate.word, WordSize(sz), "OUTLINE")
        end
        if Place then Place(slot, inPass) end
    end
    P.PaintOpSignet(slot.opPlate)
    P.PaintOpMode(slot.opPlate, mode)
    local wasShown = slot.opShown == true
    if not wasShown then
        slot.opTag:Show()
        slot.opShown = true
        if ns.RestackCards then ns.RestackCards(slot.plate) end
        if Place then Place(slot, inPass) end
        -- The pop and two pulses of its line as it comes, after it is shown.
        if slot.opPlate then ns.UI.Arrive(slot.opPlate) end
    end
    OP.lastSrc = src or OP.lastSrc
end

function OP.QueueSweep(delay)
    local wait = math.max(0.01, (delay or OP.WINDOW) + 0.05)
    local targetAt = ns.Now() + wait
    if OP.sweepAt and targetAt >= OP.sweepAt - 0.01 then return end
    OP.sweepAt = targetAt
    OP.sweepGen = (OP.sweepGen or 0) + 1
    local gen = OP.sweepGen
    ns.After(wait, function()
        if gen == OP.sweepGen then OP.SweepExpired() end
    end)
end

function OP.SweepExpired()
    OP.sweepAt = nil
    if not (S.inCombat and OP.on) then return end
    local now = ns.Now()
    local nextIn = nil
    if OP.overlayOn and OP.overlayAt then
        local rem = (OP.overlayAt + OP.WINDOW) - now
        if rem <= 0 then
            OP.overlayOn, OP.overlayAt = false, nil
            local act = P._active
            for i = 1, #act do
                local slot = act[i]
                if slot.plate and slot.isTarget then OP.Update(slot); break end
            end
        else
            nextIn = rem
        end
    end
    for _, slot in pairs(slots) do
        if slot.opUntil then
            if now >= slot.opUntil then
                slot.opUntil, slot.opMarkedAt, slot.opSrc = nil, nil, nil
                OP.Update(slot)
            else
                local rem = slot.opUntil - now
                if not nextIn or rem < nextIn then nextIn = rem end
            end
        end
    end
    if OP.usableActive and OP.usablePinUntil then
        if now >= OP.usablePinUntil and not InBattleStance() then
            OP.usableActive, OP.usablePinUntil, OP.usableTargetGen = false, nil, nil
        elseif now < OP.usablePinUntil then
            local rem = OP.usablePinUntil - now
            if not nextIn or rem < nextIn then nextIn = rem end
        end
    end
    if nextIn then OP.QueueSweep(nextIn) end
end

function OP.MarkTargetDodge(now, src, procAt)
    if not (S.inCombat and OP.Tracking()) then return false end
    local visible = OP.Profile()
    local baseAt = procAt or now
    local untilAt = baseAt + OP.WINDOW
    if untilAt <= now then return false end
    if Yes(_G.UnitCanAttack, "player", "target") and not Yes(_G.UnitIsDead, "target") then
        OP.window = { untilAt = untilAt, gen = targetGen }
    end
    local targetSlot, act = nil, P._active
    for i = 1, #act do
        local slot = act[i]
        -- With all markers hidden the cached target flag is not refreshed.
        if slot.plate and ((visible and slot.isTarget == true) or Yes(_G.UnitIsUnit, slot.unit, "target")) then
            slot.isTarget = true
            targetSlot = slot
            break
        end
    end
    if not targetSlot then return false end
    if not Yes(_G.UnitCanAttack, "player", targetSlot.unit) or Yes(_G.UnitIsDead, targetSlot.unit) then
        return false
    end
    targetSlot.opUntil = untilAt
    targetSlot.opMarkedAt = now
    targetSlot.opSrc = src
    OP.lastSrc = src
    if src == "spellDodge" then OP.seen.spell = (OP.seen.spell or 0) + 1
    elseif src == "swingDodge" then OP.seen.swing = (OP.seen.swing or 0) + 1 end
    if not visible then return true, targetSlot end
    OP.on = true
    Place(targetSlot)
    OP.Update(targetSlot)
    OP.QueueSweep(untilAt - now)
    if P.StartTick then P.StartTick() end
    S.Note(m, "op proc: " .. tostring(src))
    return true, targetSlot
end

function OP.ScheduleConfirm(delay)
    local wait = math.max(0.01, delay or 0.05)
    local targetAt = ns.Now() + wait
    if OP.confirmAt and targetAt >= OP.confirmAt - 0.005 then return end
    OP.confirmAt = targetAt
    OP.confirmGen = (OP.confirmGen or 0) + 1
    local gen = OP.confirmGen
    ns.After(wait, function()
        if gen == OP.confirmGen then OP.FlushConfirm() end
    end)
end

function OP.FlushConfirm()
    OP.confirmAt = nil
    local pc = OP.pendingConfirm
    if #pc == 0 then return end
    local now = ns.Now()
    local nextIn = nil
    local i = 1
    while i <= #pc do
        local rec = pc[i]
        if rec.gen ~= targetGen or not (S.inCombat and OP.Tracking()) or InBattleStance() then
            table.remove(pc, i)
        elseif now >= rec.confirmAt - OP.SWING_EPS then
            table.remove(pc, i)
            OP.MarkTargetDodge(now, "swingDodge", rec.at)
        else
            local rem = rec.confirmAt - now
            if not nextIn or rem < nextIn then nextIn = rem end
            i = i + 1
        end
    end
    if nextIn then OP.ScheduleConfirm(nextIn) end
end

-- Pairs own combat-log misses with UNIT_COMBAT("target", action):
--   * Same-frame (<= 20 ms) SPELL_MISSED_DODGE (or MSBT SPELL_MISSED) + DODGE -> "spellDodge".
--   * Delayed ([0.45..0.78 s]) SWING_MISSED + DODGE -> "swingDodge" (out of Battle Stance):
--     - Solo: shown immediately (no teammates on target).
--     - Any group: quietly held until swingAt + 0.78 s so a trailing own PARRY/MISS cancels before display.
--   * Non-DODGE physical miss outcomes in [0.45..0.78 s] consume the oldest open SWING_MISSED silently,
--     or cancel a pending group confirmation before it ever shows. Also records pre-combat pull-opener DODGE.
function P.OnTargetResult(now, action)
    if not (action and OP.TARGET_MISS[action] and OP.Tracking()) then return end
    now = now or ns.Now()
    if action == "DODGE" then
        if S.inCombat and OP.spellDodgeAt and math.abs(now - OP.spellDodgeAt) <= OP.PAIR_GAP then
            OP.spellDodgeAt, OP.targetDodgeAt = nil, nil
            OP.MarkTargetDodge(now, "spellDodge")
            return
        end
        OP.targetDodgeAt = now
        if not S.inCombat or InBattleStance() then return end
        OP.RecordSoloLag(now)
        OP.PruneSwings(now)
        local lo, hi = OP.SWING_MIN - OP.SWING_EPS, OP.SWING_MAX + OP.SWING_EPS
        for i = 1, #OP.swings do
            local dt = now - OP.swings[i]
            if dt >= lo and dt <= hi then
                local swingAt = table.remove(OP.swings, i)
                if OP.InGroup() then
                    local confirmAt = swingAt + OP.SWING_MAX + OP.SWING_EPS
                    if now >= confirmAt - OP.SWING_EPS then
                        OP.MarkTargetDodge(now, "swingDodge", swingAt)
                    else
                        OP.pendingConfirm[#OP.pendingConfirm + 1] = {
                            at = swingAt, confirmAt = confirmAt, gen = targetGen,
                        }
                        if #OP.pendingConfirm > OP.SWING_LIMIT then table.remove(OP.pendingConfirm, 1) end
                        OP.ScheduleConfirm(confirmAt - now)
                    end
                else
                    OP.MarkTargetDodge(now, "swingDodge", swingAt)
                end
                return
            end
        end
        return
    end
    if not S.inCombat then return end
    if OP.spellOtherAt and math.abs(now - OP.spellOtherAt) <= OP.PAIR_GAP then
        OP.spellOtherAt = nil
        return
    end
    -- Under MSBT foreign filter, all spell misses arrive as generic SPELL_MISSED: a same-frame non-DODGE
    -- outcome belongs to that spell, not to a pending white swing.
    if ns.LogForeign ~= nil and ns.LogForeign() ~= nil
        and OP.spellDodgeAt and math.abs(now - OP.spellDodgeAt) <= OP.PAIR_GAP then
        OP.spellDodgeAt = nil
        return
    end
    if InBattleStance() then return end
    OP.RecordSoloLag(now)
    OP.PruneSwings(now)
    local lo, hi = OP.SWING_MIN - OP.SWING_EPS, OP.SWING_MAX + OP.SWING_EPS
    if OP.InRaid() then
        -- Anyone's, and perhaps the answer to any own swing whose window is open (two weapons): all of them stay open.
        local pc, cut = OP.pendingConfirm, false
        for i = #OP.swings, 1, -1 do
            local dt = now - OP.swings[i]
            if dt >= lo and dt <= hi then
                table.remove(OP.swings, i)
                OP.seen.consumed = (OP.seen.consumed or 0) + 1
            end
        end
        for i = #pc, 1, -1 do
            local dt = now - pc[i].at
            if dt >= lo and dt <= hi then
                table.remove(pc, i)
                OP.seen.revoked = (OP.seen.revoked or 0) + 1
                cut = true
            end
        end
        if cut then S.Note(m, "op cancel: swingDodge") end
        return
    end
    for i = 1, #OP.swings do
        local dt = now - OP.swings[i]
        if dt >= lo and dt <= hi then
            table.remove(OP.swings, i)
            OP.seen.consumed = (OP.seen.consumed or 0) + 1
            return
        end
    end
    for i = 1, #OP.pendingConfirm do
        local dt = now - OP.pendingConfirm[i].at
        if dt >= lo and dt <= hi then
            table.remove(OP.pendingConfirm, i)
            OP.seen.revoked = (OP.seen.revoked or 0) + 1
            S.Note(m, "op cancel: swingDodge")
            return
        end
    end
end

function P.OnExtraSwing(now)
    if not (S.inCombat and OP.Tracking()) then return end
    OP.extraAt = now or ns.Now()
end

-- Shared option row on the Arms and the Fury page. No "needs <talent>": a levelling warrior has it too.
function P.BuildOverpowerOption(page, kit)
    return kit.ToggleRow(page, "plateOverpower", L.PLATE_OVERPOWER, L.PLATE_OVERPOWER_TIP, L.PLATE_OVERPOWER_HINT)
end

m.linesIndependent = true
m.lines = OP.Tracking

function m.OnLine(_, now, event, _, identity)
    if identity == false or not (S.inCombat and OP.Tracking()) then return end
    local spellDodge = event == "SPELL_MISSED_DODGE"
        or (event == "SPELL_MISSED" and ns.LogForeign ~= nil and ns.LogForeign() ~= nil and not OP.InRaid())
    if spellDodge then
        if OP.targetDodgeAt and math.abs(now - OP.targetDodgeAt) <= OP.PAIR_GAP then
            OP.spellDodgeAt, OP.targetDodgeAt = nil, nil
            OP.MarkTargetDodge(now, "spellDodge")
        else
            OP.spellDodgeAt = now
        end
    elseif event == "SPELL_EXTRA_ATTACKS" then
        OP.extraAt = now
    elseif event == "SWING_MISSED" then
        if InBattleStance() then return end
        if OP.extraAt and (now - OP.extraAt) <= OP.EXTRA_GUARD then return end
        if not Yes(_G.IsInGroup) then OP.soloSwingAt = now end
        OP.PruneSwings(now)
        OP.swings[#OP.swings + 1] = now
        if #OP.swings > OP.SWING_LIMIT then table.remove(OP.swings, 1) end
    elseif type(event) == "string" and (event:sub(1, 13) == "SPELL_MISSED_"
        or event == "SPELL_PERIODIC_MISSED" or event == "DAMAGE_SHIELD_MISSED"
        or event == "RANGE_MISSED" or event == "OTHER_MISSED") then
        OP.spellOtherAt = now
    end
end

-- ---------------------------------------------------------------------------------------------
-- Threat & Roster.
-- ---------------------------------------------------------------------------------------------
-- A unit's threat state on an enemy: 0 to 3, nil where it is on no list; "secret" where unreadable.
local function Situation(unit, mob)
    local ok, s = Call(_G.UnitThreatSituation, unit, mob)
    if not ok then return "secret" end
    if not Plain(s) then return "secret" end
    if s ~= nil and type(s) ~= "number" then return "secret" end
    return s
end

-- A ready taunt stays visible as a reserve. Do not frame it as an
-- immediate action when this opponent is already on one of our tanks.
function P.TauntSituation()
    local ok, attack = Call(_G.UnitCanAttack, "player", "target")
    if ok and Plain(attack) and attack == false then return "inactive" end
    local read, dead = Call(_G.UnitIsDead, "target")
    if read and Plain(dead) and dead == true then return "inactive" end
    local own = Situation("player", "target")
    if type(own) == "number" and own >= 2 then return "held" end
    if tanksPending then return "unknown" end
    local unsure = false
    for i = 1, #tanks do
        local other = Situation(tanks[i], "target")
        if type(other) == "number" and other >= 2 then return "held" end
        if other == "secret" then unsure = true end
    end
    if not unsure and not P.raidBlind and type(own) == "number" and ok and Plain(attack) and attack == true
        and read and Plain(dead) and dead == false then return "loose" end
    return "unknown"
end

-- Exact scaled threat percentage of a DPS unit against "target" (100% = pull threshold, plain on non-bosses).
-- Checks Plain before any nil comparison; never falls back to rawPct (which is not pull-threshold-scaled).
-- Returns number (0..100), nil (not on threat list), or "secret".
local function DetailedPct(unit, mob)
    local fn = _G.UnitDetailedThreatSituation
    if type(fn) ~= "function" then return nil end
    local ok, isTanking, _, scaledPct = pcall(fn, unit, mob)
    if not ok then return "secret" end
    if not Plain(isTanking) then return "secret" end
    if isTanking == true then return nil end
    if not Plain(scaledPct) then return "secret" end
    if scaledPct ~= nil and type(scaledPct) == "number" then return scaledPct end
    return nil
end

-- Whether a group member is alive and connected, asked once per pass over the plates (BeginPass): else twenty plates
-- in a raid ask the same thirty members again for every plate. Plain answers only.
local pass = 0
local aliveAt, aliveIs = {}, {}
local unitColorAt, unitColorVal = {}, {}
local function BeginPass()
    pass = pass + 1
    P._pass = pass
    passSide = DockSide()
    passGapTarget = GapFor(true)
    passGapOther = GapFor(false)
    passSz = SignetSize()
    passExecWord = nil
    passExecIcon = nil
end
local function UnitAliveConnected(unit)
    if aliveAt[unit] == pass then return aliveIs[unit] end
    local alive = true
    if Yes(_G.UnitIsDeadOrGhost, unit) then
        alive = false
    else
        local okC, conn = Call(_G.UnitIsConnected, unit)
        if okC and Plain(conn) and conn == false then alive = false end
    end
    aliveAt[unit], aliveIs[unit] = pass, alive
    return alive
end

local function UnitClassColor(unit)
    if not unit then return nil end
    if unitColorAt[unit] == pass then return unitColorVal[unit] or nil end
    local okC, _, rawClass = Call(_G.UnitClass, unit)
    if not (okC and Plain(rawClass) and type(rawClass) == "string") then return nil end
    local col = (ns.UI and ns.UI.ClassColor) and ns.UI.ClassColor(rawClass) or CLASS_COLORS[rawClass]
    unitColorAt[unit], unitColorVal[unit] = pass, col or false
    return col
end

local function SavedPullRole(unit)
    local roles = ns.db and type(ns.db.pullRoles) == "table" and ns.db.pullRoles or nil
    if not roles then return nil end
    local ok, name, realm = Call(_G.UnitName, unit)
    if not (ok and Plain(name) and type(name) == "string" and name ~= "") then return nil end
    if Plain(realm) and type(realm) == "string" and realm ~= "" then
        local r = roles[name .. "-" .. realm]
        if r == "healer" or r == "dps" then return r end
    end
    local r = roles[name]
    if r == "healer" or r == "dps" then return r end
    return nil
end

-- The group's other tanks, known healers and DPS members, by their role; out of a fight only.
local function ReadTanks()
    if S.Locked() then tanksPending = true; return end
    tanksPending = false
    for i = #tanks, 1, -1 do tanks[i] = nil end
    for i = #dps, 1, -1 do dps[i] = nil end
    for i = #healers, 1, -1 do healers[i] = nil end
    local okR, raid = Call(_G.IsInRaid)
    raid = okR and Plain(raid) and raid == true
    local okN, n = Call(_G.GetNumGroupMembers)
    n = (okN and Plain(n) and type(n) == "number") and n or 0
    local prefix, count = raid and "raid" or "party", raid and math.min(n, 40) or math.min(math.max(n - 1, 0), 4)
    local unknownHeal = {}
    for i = 1, count do
        local unit = prefix .. i
        if not Yes(_G.UnitIsUnit, unit, "player") then
            local okRole, role = Call(_G.UnitGroupRolesAssigned, unit)
            local plainRole = (okRole and Plain(role) and type(role) == "string") and role or "NONE"
            local savedRole = SavedPullRole(unit)
            local tank = plainRole == "TANK"
            -- In a raid the main tank mark counts as well: roles are often unset there.
            if not tank and raid then
                -- Main tank only: a main assist is a damage dealer as a rule.
                tank = Yes(_G.GetPartyAssignment, "MAINTANK", unit)
            end
            if tank then
                tanks[#tanks + 1] = unit
            elseif plainRole == "HEALER" or savedRole == "healer" then
                healers[#healers + 1] = unit
            elseif plainRole == "DAMAGER" or savedRole == "dps" then
                dps[#dps + 1] = unit
            else
                -- Manual group with unassigned role: pure DPS classes always count; healing-capable classes
                -- reuse PullLight's talent/aura/cast-resolved role when known and otherwise wait until a healer is known.
                local okC, _, cls = Call(_G.UnitClass, unit)
                if okC and Plain(cls) and HEAL_CLASSES[cls] then
                    local inferred = ns.PullLight and ns.PullLight.ResolvedRole and ns.PullLight.ResolvedRole(unit)
                    if inferred == "healer" then
                        healers[#healers + 1] = unit
                    elseif inferred == "dps" then
                        dps[#dps + 1] = unit
                    else
                        unknownHeal[#unknownHeal + 1] = unit
                    end
                else
                    dps[#dps + 1] = unit
                end
            end
        end
    end
    if #healers > 0 then
        for _, unit in ipairs(unknownHeal) do dps[#dps + 1] = unit end
    else
        for _, unit in ipairs(unknownHeal) do healers[#healers + 1] = unit end
    end
    P.inGroup = n > 1 or raid
    -- A raid with no other tank known: another tank's enemies cannot be told apart, so no LOOSE/THREAT there
    -- (in doubt, silence). A party has one tank as a rule.
    P.raidBlind = raid and #tanks == 0
end
P.RefreshRoles = ReadTanks

local function Margin()
    local v = tonumber(Db().tankThreatMargin) or 10
    if v < 5 then v = 5 elseif v > 25 then v = 25 end
    return v
end

local function ClearTargetThreat()
    targetThreat.active, targetThreat.hot, targetThreat.gen = false, false, targetGen
end

-- Returns { pct = number|nil, unit = unitToken, source = "target"|"plate", hot = bool } when a confirmed
-- DPS player is threatening the player's aggro on mob (where player currently holds s == 2 or 3).
-- Never fires for a co-tank (unconditional veto), known healer, pet/totem, solo, or raidBlind.
local function CheckDpsThreat(mob, playerState, isTarget, out)
    if not P.inGroup then if isTarget then ClearTargetThreat() end; stats.veto = "solo"; return nil end
    if P.raidBlind then if isTarget then ClearTargetThreat() end; stats.veto = "raidNoTank"; return nil end
    if #dps == 0 then if isTarget then ClearTargetThreat() end; stats.veto = "noDps"; return nil end
    if playerState ~= 2 and playerState ~= 3 then
        if isTarget then ClearTargetThreat() end
        stats.veto = "notHolding"
        return nil
    end
    -- Unconditional co-tank veto before both Tier 1 and Tier 2: if any known co-tank is overtaking
    -- (status 1) or unreadable, stay quiet (even on trash with plain percentages during a tank swap).
    for i = 1, #tanks do
        local t = Situation(tanks[i], mob)
        if t == "secret" or t == 1 then
            if isTarget then ClearTargetThreat() end
            stats.veto = t == 1 and "coTank" or "coTankSecret"
            return nil
        end
    end
    -- Tier 1: exact scaled percentage on the player's target (non-bosses).
    if isTarget then
        local bestPct, bestUnit, sawSecret = nil, nil, false
        for i = 1, #dps do
            local member = dps[i]
            if UnitAliveConnected(member) then
                local pct = DetailedPct(member, "target")
                if pct == "secret" then
                    sawSecret = true
                elseif type(pct) == "number" then
                    if not bestPct or pct > bestPct then bestPct, bestUnit = pct, member end
                end
            end
        end
        if bestPct ~= nil then
            stats.detail = "plain"
            local threshold = 100 - Margin()
            if targetThreat.active and targetThreat.gen == targetGen then
                threshold = math.max(0, threshold - C.HYSTERESIS)
            end
            if bestPct >= threshold then
                local wasHot = targetThreat.active and targetThreat.hot and targetThreat.gen == targetGen
                local hot = bestPct >= C.HOT_ON or (wasHot and bestPct >= C.HOT_OFF)
                local shownPct = math.floor(bestPct)
                targetThreat.active, targetThreat.hot, targetThreat.gen = true, hot, targetGen
                stats.veto, stats.tier = nil, "plain"
                local r = out or {}
                r.pct, r.unit, r.source, r.hot, r.targetGen = shownPct, bestUnit, "target", hot, targetGen
                return r
            end
            ClearTargetThreat()
            stats.veto = "belowMargin"
            return nil
        elseif not sawSecret then
            -- Every DPS player was read cleanly and none had threat on the target (e.g. a pet/totem or
            -- healer holds state 1): never fall through into Tier 2.
            ClearTargetThreat()
            stats.detail = "plain"
            stats.veto = "noDpsThreat"
            return nil
        else
            ClearTargetThreat()
            stats.detail = "secret"
        end
    end
    -- Tier 2: native threat state fallback (all nameplates and bosses where threat figures are secret).
    if playerState ~= 2 then stats.veto = "secure"; return nil end
    -- Require a confirmed DPS player at status 1 (excludes pets, totems, healers and unknown causes).
    local dpsUnit = nil
    for i = 1, #dps do
        local member = dps[i]
        if UnitAliveConnected(member) then
            local ms = Situation(member, mob)
            if ms == 1 then dpsUnit = member; break end
        end
    end
    if not dpsUnit then stats.veto = "noDpsAt1"; return nil end
    stats.veto, stats.tier = nil, "state"
    local r = out or {}
    r.pct, r.unit, r.source, r.hot, r.targetGen = nil, dpsUnit, isTarget and "target" or "plate", true, targetGen
    return r
end

-- LOOSE, TAUNT, THREAT (plus optional pct/unit/hot) or nothing for a plate's enemy.
local function Judge(slot, looseEnabled, warnEnabled, isTarget, canAttack, isDead)
    local unit = slot.unit
    -- Asked first: a target's plate that turns dead or friendly also answers for the target (UpdateOne).
    if isTarget == nil then isTarget = Yes(_G.UnitIsUnit, unit, "target") end
    slot.isTarget = isTarget
    if canAttack == nil then canAttack = Yes(_G.UnitCanAttack, "player", unit) end
    if not canAttack then if isTarget then ClearTargetThreat() end; return nil end
    if isDead == nil then isDead = Yes(_G.UnitIsDead, unit) end
    if isDead then if isTarget then ClearTargetThreat() end; return nil end
    local s = Situation("player", unit)
    if s == "secret" then
        if isTarget then ClearTargetThreat() end
        stats.threat = "no"
        if S.inCombat then S.Probe(3, "no", "secret") end
        return nil
    end
    stats.threat = "yes"
    if S.inCombat then S.Probe(3, "ok") end
    if s == nil then if isTarget then ClearTargetThreat() end; return nil end
    if s >= 2 then
        if not warnEnabled then if isTarget then ClearTargetThreat() end; return nil end
        slot.threatBuf = slot.threatBuf or {}
        local info = CheckDpsThreat(unit, s, isTarget, slot.threatBuf)
        if info then return "THREAT", info end
        return nil
    end
    if isTarget then ClearTargetThreat() end
    if not looseEnabled then return nil end
    if P.raidBlind then return nil end
    for i = 1, #tanks do
        local t = Situation(tanks[i], unit)
        if t == "secret" then return nil end
        if type(t) == "number" and t >= 2 then return nil end
    end
    if isTarget and TauntReady() then return "TAUNT" end
    return "LOOSE"
end

-- ---------------------------------------------------------------------------------------------
-- Signet-Dock frame builders (LOOSE, TAUNT, THREAT/%, EXEC/HOW/SW:D).
-- ---------------------------------------------------------------------------------------------
-- LOOSE: filled (alarm) - somebody else has the mob. Its "!" is drawn of two ink rectangles in whole pixels (a Highway
-- "!" is too thin on ember): 4 x 11 and 4 x 4 with 2 between from a signet of 24, 2 x 8 and 2 x 2 under it.
local function LayoutMark(s, sz)
    local big = sz >= 24
    local w, h, gap, dot = big and 4 or 2, big and 11 or 8, 2, big and 4 or 2
    local top = math.floor((sz - (h + gap + dot)) / 2)
    s.mark[1]:ClearAllPoints(); s.mark[1]:SetPoint("TOP", s, "TOP", 0, -top); s.mark[1]:SetSize(w, h)
    s.mark[2]:ClearAllPoints(); s.mark[2]:SetPoint("TOP", s, "TOP", 0, -(top + h + gap)); s.mark[2]:SetSize(w, dot)
    s._markSize = sz
end

local function BuildLooseSignet(parent, size)
    local sz = size or SignetSize()
    local s = NewSignet(parent, sz, "miss", false)
    s.icon:Hide()
    s.word:Hide()
    AddFill(s, PAL.alarmTop, PAL.alarmFoot)
    UIT.PaintLines(s.lines, PAL.alarmTop)   -- the light line inside, as a filled plaque's
    s.mark = { Solid(s.over, "OVERLAY", PAL.ink, 1), Solid(s.over, "OVERLAY", PAL.ink, 1) }
    LayoutMark(s, sz)
    s:Hide()
    return s
end

-- TAUNT: hollow, a gold line ("jetzt": the taunt is ready), the class's taunt icon; a gold "T" where it has none.
local function BuildTauntSignet(parent, size)
    local sz = size or SignetSize()
    local s = NewSignet(parent, sz, "now", false)
    s.icon:Hide()
    SetWord(s, WordSize(sz), false, PAL.nowText)
    s.word:SetText("T")
    s.word:Hide()
    s:Hide()
    return s
end

-- THREAT: calm (under 97 %) hollow in amber with the figure in amber and the meter as its foot (between the side
-- lines); hot (97 % and up) and the chevron filled amber with ink on it. Under it, outside, the DPS's class colour
-- (who: an identity colour, 2 high on a key of 3).
local function BuildThreatSignet(parent, size)
    local sz = size or SignetSize()
    local s = NewSignet(parent, sz, "amber", true)
    s.icon:Hide()
    SetWord(s, WordSize(sz), false, PAL.amberText)
    s.word:SetText("")
    s.bg = AddFill(s, PAL.amberTop, PAL.amberFoot)
    s.fill:Hide()
    s.meter = s.foot
    s:SetFoot(nil)
    s._footOn = false

    -- 2 px DPS class-color bottom bar (subtle replacement for the removed player-name banner).
    local classBg = Solid(s, "BACKGROUND", PAL.black, 1, 0)
    classBg:SetPoint("TOPLEFT", s, "BOTTOMLEFT", 0, 0)
    classBg:SetPoint("TOPRIGHT", s, "BOTTOMRIGHT", 0, 0)
    classBg:SetHeight(3)
    classBg:Hide()
    local classBar = Solid(s, "OVERLAY", PAL.text, 1, 4)
    classBar:SetPoint("TOPLEFT", s, "BOTTOMLEFT", 1, 0)
    classBar:SetPoint("TOPRIGHT", s, "BOTTOMRIGHT", -1, 0)
    classBar:SetHeight(2)
    classBar:Hide()

    local chevron = BuildChevron(s.over, sz)
    s.classBg, s.classBar, s.chevron = classBg, classBar, chevron
    s._classR = false -- no class stripe displayed
    s:Hide()
    return s
end

-- Lazy per-plate builder: allocates signets only when a nameplate actually appears (saves ~5 MB / 800 frames at startup).
local function BuildTag(slot)
    local sz = passSz or SignetSize()
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(sz, sz)
    f:SetFrameStrata("HIGH")

    local loose = BuildLooseSignet(f, sz)
    loose:SetAllPoints(f)
    local taunt = BuildTauntSignet(f, sz)
    taunt:SetAllPoints(f)
    local threat = BuildThreatSignet(f, sz)
    threat:SetAllPoints(f)
    f:Hide()

    local ef = CreateFrame("Frame", nil, UIParent)
    ef:SetSize(sz, sz)
    ef:SetFrameStrata("HIGH")
    -- Cards on its side leave it its place (P.SideOffset, E.Room).
    ef:SetFrameLevel(60)
    local eWord = E.Word() or "EXEC"
    local eIcon = E.Icon()
    local execPlate = P.BuildExecSignet(ef, sz)
    execPlate:SetAllPoints(ef)
    local hasIcon, execW = P.PaintExecSignet(execPlate, eWord, eIcon, sz)
    ef:SetSize(execW, sz)
    ef:SetAlpha(0)
    ef:Hide()

    local of = CreateFrame("Frame", nil, UIParent)
    of:SetSize(sz, sz)
    of:SetFrameStrata("HIGH")
    local opPlate = P.BuildOpSignet(of, sz)
    opPlate:SetAllPoints(of)
    of:Hide()

    slot.tag, slot.loosePlate, slot.tauntPlate, slot.threatPlate = f, loose, taunt, threat
    slot.tagW, slot.tagH, slot.tagShown = sz, sz, false
    slot.opTag, slot.opPlate, slot.opSize, slot.opShown = of, opPlate, sz, false
    slot.execTag, slot.execPlate, slot.execWord, slot.execIcon, slot.execDecorated, slot.execShown, slot.execW, slot.execH, slot.execSize =
        ef, execPlate, eWord, eIcon, hasIcon, false, execW, sz, sz
end

function P._EnsureTag(slot)
    if slot.tag then return true end
    if not (P.tagsBuilt and ns.UI and ns.UI.Signet) then return false end
    local ok, err = pcall(BuildTag, slot)
    if not ok then
        P.tagsFailed = tostring(err):sub(1, 30)
        S.Note(m, "tags: " .. P.tagsFailed)
        return false
    end
    return true
end

-- Lacerate ranks a later patch adds, learned by their name from the player's own casts (Specs.lua, S.Is): the bear
-- tile's Lacerate field takes them out of combat (Tanks.lua, RefilterLacerate).
local learned = { lacerate = {} }
local refilter = false
local function IdsOf(kind)
    local ids = {}
    for _, id in ipairs(S.RANKS[kind]) do ids[id] = true end
    for id in pairs(learned[kind] or {}) do ids[id] = true end
    return ids
end
local function Learn(kind, id)
    if not (Plain(id) and type(id) == "number") or not learned[kind] or learned[kind][id] then return end
    for _, known in ipairs(S.RANKS[kind]) do if known == id then return end end
    if S.Is(kind, id) then learned[kind][id], refilter = true, true end
end
P.Learned = learned

-- A frame of the addon's that may be moved now: any out of a fight; in one only where the client says
-- it is not protected.
local function Movable(f)
    if not S.Locked() then return true end
    local ok, protected = Call(f.IsProtected, f)
    return ok and Plain(protected) and protected == false
end

local function PlateOf(unit)
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if ok and Plain(plate) and plate then return plate end
end

-- Anchors the Signet-Dock cleanly beside each plate (left by default, mirroring db.pos == "left",
-- or pinned via plateDockSide). Target and non-target gaps both default to a snug 3 px and can be
-- tuned independently (e.g. target 36-40 px for UIs with target arrows). Signets dock left-to-right
-- (or right-to-left) with 3 px gaps: aggro -> Overpower -> Execute, zero overlap, zero vertical stack.
-- At other enemies the Execute signet sits alone on the far side (ExecSide).
Place = function(slot, inPass)
    local plate = slot.plate
    if not plate then return end
    local side = (inPass and passSide) or DockSide()
    local isT = slot.isTarget == true
    local gap = (inPass and (isT and passGapTarget or passGapOther)) or GapFor(isT)
    local sz = (inPass and passSz) or SignetSize()
    local myPt = side == "left" and "RIGHT" or "LEFT"
    local relPt = side == "left" and "LEFT" or "RIGHT"
    local sign = side == "left" and -1 or 1
    local tagW = slot.tagW or sz
    local opOff = gap + (slot.tagShown and (tagW + C.DOCK_GAP) or 0)
    local execSide = ExecSide(side, isT)
    local execOff = execSide == side and opOff + (slot.opShown and (sz + C.DOCK_GAP) or 0) or gap
    local moved = false

    if slot.tag and (slot.tagPlaced ~= plate or slot.tagSide ~= side or slot.tagGap ~= gap) and Movable(slot.tag) then
        slot.tag:ClearAllPoints()
        slot.tagPlaced = pcall(slot.tag.SetPoint, slot.tag, myPt, plate, relPt, sign * gap, 0) and plate or nil
        slot.tagSide = slot.tagPlaced and side or nil
        slot.tagGap = slot.tagPlaced and gap or nil
        moved = slot.tagShown == true
    end
    if slot.opTag and (slot.opPlaced ~= plate or slot.opSide ~= side or slot.opOff ~= opOff)
        and Movable(slot.opTag) then
        slot.opTag:ClearAllPoints()
        slot.opPlaced = pcall(slot.opTag.SetPoint, slot.opTag, myPt, plate, relPt, sign * opOff, 0) and plate or nil
        slot.opSide = slot.opPlaced and side or nil
        slot.opOff = slot.opPlaced and opOff or nil
        moved = moved or slot.opShown == true
    end
    if slot.execTag and (slot.execPlaced ~= plate or slot.execSide ~= execSide or slot.execOff ~= execOff)
        and Movable(slot.execTag) then
        slot.execTag:ClearAllPoints()
        local left = execSide == "left"
        slot.execPlaced = pcall(slot.execTag.SetPoint, slot.execTag, left and "RIGHT" or "LEFT", plate,
            left and "LEFT" or "RIGHT", left and -execOff or execOff, 0) and plate or nil
        slot.execSide = slot.execPlaced and execSide or nil
        slot.execOff = slot.execPlaced and execOff or nil
        moved = moved or slot.execShown == true
    end
    -- A target change moves what is shown: the cards still up at this plate make room anew.
    if moved and ns.RestackCards then ns.RestackCards(plate) end
end

-- Horizontal space occupied by visible Signet-Dock icons on `wantSide` ("left" or "right") of `plate`.
-- Pure read of our own tracked slot state (zero secret or API reads) so compact off-target cards clear the dock.
function P.SideOffset(plate, wantSide)
    if not (plate and wantSide) then return 0 end
    local slot = P._byPlate[plate]
    if not (slot and slot.plate == plate) then
        slot = nil
        local act = P._active
        for i = 1, #act do
            if act[i].plate == plate then slot = act[i]; break end
        end
        if not slot then
            for i = 1, C.MAX do
                local cand = slots[i]
                if cand and cand.plate == plate then slot = cand; break end
            end
        end
    end
    if not slot then return 0 end
    local dock = DockSide()
    local sz = SignetSize()
    local gap = GapFor(slot.isTarget == true)
    local total = 0
    if slot.tagShown and (slot.tagSide or dock) == wantSide then total = gap + (slot.tagW or sz) end
    if slot.opShown and (slot.opSide or dock) == wantSide then total = (total > 0 and (total + C.DOCK_GAP) or gap) + sz end
    -- The execute signet too (nothing lies over a card). Its alpha is secret, so on its side
    -- its place stays free above 20 % life as well, where the class has it and the enemy can be attacked.
    if slot.execShown and slot.execRoom and (slot.execSide or ExecSide(dock, slot.isTarget == true)) == wantSide then
        total = (total > 0 and (total + C.DOCK_GAP) or gap) + (slot.execW or sz)
    end
    return total
end

local function PaintTauntFace(s)
    local spec = TauntIconSpec()
    if s._spec == spec and s._hasIcon then return end
    s._spec = spec
    local tex = S.SpellTexture and S.SpellTexture(spec) or nil
    if tex then
        s.icon:SetTexture(tex)
        s.icon:Show()
        s.word:Hide()
        s._hasIcon = true
    else
        s.icon:Hide()
        s.word:Show()
        s._hasIcon = false
    end
end

local function PaintThreatFace(s, info, size)
    local sz = size or SignetSize()
    local pct = info and info.pct or nil
    local hot = (info and info.hot == true) or pct == nil
    local w = pct and PctWidth(sz) or sz
    local mode = pct and (hot and "hot" or "calm") or "chevron"

    -- A threat event still refreshes the inputs. Only write changed appearance to our own regions.
    if s._mode ~= mode then
        local calm, chevron = mode == "calm", mode == "chevron"
        local was = s._mode
        s.chevron:SetShown(chevron)
        s.word:SetShown(not chevron)
        s.fill:SetShown(not calm)
        UIT.PaintLines(s.lines, calm and SIG.amber.line or PAL.amberTop)
        if not calm then s:SetFoot(nil); s._footOn = false end
        s._mode = mode
        s._barW = nil
        -- Hotter (calm to hot or to the chevron) is urgent: the lines pulse twice; nothing pulses on and on.
        if not calm and (was == "calm") and s:IsShown() then UIT.Arrive(s) end
    end
    if pct then
        local fontSize = WordSize(sz, pct >= 100)
        if s._pct == nil or s._hot ~= hot or s._fsize ~= fontSize then
            SetWord(s, fontSize, hot, hot and PAL.ink or PAL.amberText)
            s._fsize = fontSize
        end
        if s._pct ~= pct then
            local txt = tostring(pct)
            s.word:SetText(txt)
            s._txt = txt
            s._pct = pct
        end
        if not hot then
            local margin = Margin()
            local threshold = 100 - margin
            local frac = (pct - threshold) / math.max(1, margin)
            if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
            -- At least two units of the foot, in whole units of its length (between the side lines: w - 4).
            local len = math.max(1, w - 4)
            local barW = math.max(2, math.floor(len * frac + 0.5))
            if s._barW ~= barW then
                -- Only the bar's value once it stands (a threat event writes nothing it need not).
                if s._footOn then s.meter:SetValue(barW / len) else s:SetFoot(barW / len); s._footOn = true end
                s._barW = barW
            end
        end
    else
        LayoutChevron(s.chevron, sz)
        s._txt, s._pct = nil, nil
    end

    local clsColor = info and UnitClassColor(info.unit) or nil
    if clsColor then
        local r, g, b = clsColor[1], clsColor[2], clsColor[3]
        if s._classR ~= r or s._classG ~= g or s._classB ~= b then
            s.classBar:SetColorTexture(r, g, b, 1)
            if s._classR == false then
                s.classBg:Show()
                s.classBar:Show()
            end
            s._classR, s._classG, s._classB = r, g, b
        end
    elseif s._classR ~= false then
        s.classBg:Hide()
        s.classBar:Hide()
        s._classR, s._classG, s._classB = false, nil, nil
    end
    s._hot = hot
    if s._width ~= w or s._height ~= sz then
        s:SetSize(w, sz)
        s._width, s._height = w, sz
    end
end

-- A player can keep the lost-aggro signet without the earlier percent warning.
-- The tour uses the same faces as the live dock without binding a unit.
function P.SampleTankSignet(parent, threat, size)
    local s
    if threat then
        s = BuildThreatSignet(parent, size)
        PaintThreatFace(s, { pct = 97, hot = true }, size)
    else
        s = BuildLooseSignet(parent, size)
    end
    s:Show()
    return s
end

-- Use the same class icon, gap and side as a real plate, without looking
-- up or registering a unit. On Position the plates stay put as icons move.
local function SamplePlate(parent, isTarget, name)
    local f = CreateFrame("Frame", nil, parent)
    local execute = E.Supported()
    local health = isTarget and 0.18 or 0.12
    local plate = ns.WinKit.SamplePlate(f, name, execute and health or nil)
    local signet = execute and P.BuildExecSignet(f) or BuildThreatSignet(f)
    function f.Refresh()
        local size, gap = SignetSize(), GapFor(isTarget)
        if execute then
            P.PaintExecSignet(signet, E.Word(), E.Icon(), size)
        else
            PaintThreatFace(signet, { pct = 97, hot = true }, size)
        end
        local side = DockSide()
        local left = (execute and ExecSide(side, isTarget) or side) == "left"
        local near, far = left and "RIGHT" or "LEFT", left and "LEFT" or "RIGHT"
        local reach = gap + signet:GetWidth()
        f:SetSize(plate:GetWidth() + (name and 2 or 1) * reach, math.max(plate:GetHeight(), size))
        plate:ClearAllPoints()
        if name then plate:SetPoint("CENTER", f, "CENTER", 0, 0)
        else plate:SetPoint(near, f, near, 0, 0) end
        signet:ClearAllPoints()
        signet:SetPoint(near, plate, far, left and -gap or gap, 0)
        signet:Show()
    end
    function f.Scale() return 1 end -- SignetSize already includes the global scale.
    f.plate, f.signet = plate, signet
    f.Refresh()
    return f
end

function P.SizeSample(parent)
    return SamplePlate(parent, true)
end

function P.PlacementSample(parent)
    local f = CreateFrame("Frame", nil, parent)
    local target = SamplePlate(f, true, L.PLATE_EXAMPLE_TARGET)
    local other = SamplePlate(f, false, L.PLATE_EXAMPLE_OTHER)
    target:SetPoint("TOP", f, "TOP", 0, 0)
    other:SetPoint("BOTTOM", f, "BOTTOM", 0, 0)
    function f.Refresh()
        target.Refresh()
        other.Refresh()
        f:SetSize(math.max(target:GetWidth(), other:GetWidth()), target:GetHeight() + other:GetHeight() + 16)
    end
    f.target, f.other, f.Scale = target, other, target.Scale
    f.Refresh()
    return f
end

local function Paint(slot, word, info, inPass)
    local prevState = slot.state
    local wasShown = slot.tagShown == true
    local sz = (inPass and passSz) or SignetSize()
    local prevW, prevH = slot.tagW or sz, slot.tagH or sz
    slot.state = word
    slot.threatInfo = info
    if word and not slot.tag and slot.plate then
        if P._EnsureTag(slot) then Place(slot, inPass) end
    end
    if not slot.tag then return end
    if not word or slot.tagPlaced ~= slot.plate then
        -- Hidden once; forty plates out of a fight are not hidden again on every event.
        if slot.tagShown ~= false then
            slot.tag:Hide()
            slot.tagShown = false
            if ns.RestackCards then ns.RestackCards(slot.plate) end
            slot.shownPlate = nil
            Place(slot, inPass)
        end
        return
    end
    local shownPlate = word == "TAUNT" and slot.tauntPlate or (word == "THREAT" and slot.threatPlate or slot.loosePlate)
    local w = (word == "THREAT" and info and info.pct) and PctWidth(sz) or sz
    if slot.tagW ~= w or slot.tagH ~= sz then
        slot.tagW, slot.tagH = w, sz
        slot.tag:SetSize(w, sz)
        if slot.loosePlate and slot.loosePlate._markSize ~= sz then LayoutMark(slot.loosePlate, sz) end
        if slot.tauntPlate and slot.tauntPlate.word then
            ns.SetFont(slot.tauntPlate.word, WordSize(sz), "OUTLINE")
        end
    end
    local switched = slot.shownPlate ~= shownPlate or slot.tagShown ~= true
    if switched then
        if slot.loosePlate and slot.loosePlate ~= shownPlate then slot.loosePlate:Hide() end
        if slot.tauntPlate and slot.tauntPlate ~= shownPlate then slot.tauntPlate:Hide() end
        if slot.threatPlate and slot.threatPlate ~= shownPlate then slot.threatPlate:Hide() end
        if shownPlate then shownPlate:Show() end
        slot.shownPlate = shownPlate
    end
    -- Show container before starting any animations so WoW never drops Play() on a hidden region.
    if slot.tagShown ~= true then
        slot.tag:Show()
        slot.tagShown = true
        if ns.RestackCards then ns.RestackCards(slot.plate) end
    end
    if not wasShown or prevW ~= w or prevH ~= sz then
        Place(slot, inPass)
        -- Wider in the same place (a percentage at the target): nothing moved, the cards still need to know.
        if wasShown and ns.RestackCards then ns.RestackCards(slot.plate) end
    end
    -- A signet that comes (or another in its place) pops and its line pulses twice, after it is shown; nothing
    -- pulses on and on.
    if word == "TAUNT" then
        PaintTauntFace(slot.tauntPlate)
        if switched and prevState ~= "TAUNT" and slot.tauntPlate then UIT.Arrive(slot.tauntPlate) end
    elseif word == "THREAT" then
        PaintThreatFace(slot.threatPlate, info, sz)
        if switched and slot.threatPlate then UIT.Arrive(slot.threatPlate) end
    elseif word == "LOOSE" and slot.loosePlate then
        if switched then UIT.Arrive(slot.loosePlate) end
    end
end

local looseOn, warnOn = false, false

local function Update(slot, inPass, isTarget, canAttack, isDead)
    if not slot.plate or not (S.inCombat and (slot.tag or P.tagsBuilt)) then slot.isTarget = nil; Paint(slot, nil, nil, inPass); return end
    local word, info = Judge(slot, looseOn, warnOn, isTarget, canAttack, isDead)
    Place(slot, inPass)
    Paint(slot, word, info, inPass)
end

-- Also checks "target" directly even if the target's nameplate is off-screen (e.g. tall raid boss),
-- so the optional early-aggro warning sound still triggers there — and clears targetThreat on aggro loss.
local targetThreatBuf = {}
local function CheckTargetThreat()
    if not (S.inCombat and warnOn) then ClearTargetThreat(); return nil end
    if not Yes(_G.UnitExists, "target") or not Yes(_G.UnitCanAttack, "player", "target") or Yes(_G.UnitIsDead, "target") then
        ClearTargetThreat()
        return nil
    end
    local s = Situation("player", "target")
    if s == 2 or s == 3 then return CheckDpsThreat("target", s, true, targetThreatBuf) end
    ClearTargetThreat()
    return nil
end

local function SyncWarnState(info)
    if not info then
        if warnState.active then S.Note(m, "warn off: " .. tostring(stats.veto or "gone")) end
        warnState.active, warnState.source, warnState.pct, warnState.hot = false, nil, nil, false
        return
    end
    local wasActive = warnState.active
    warnState.active = true
    warnState.source = info.source
    warnState.pct = info.pct
    warnState.hot = info.hot == true
    warnState.targetGen = info.targetGen or targetGen
    if not wasActive then
        S.Note(m, "warn on: " .. tostring(info.source) .. "/" .. tostring(stats.tier))
        local now = ns.Now()
        if now - warnState.lastSound >= C.SOUND_CD then
            warnState.lastSound = now
            S.Sound("sndThreatWarn")
        end
    end
end

local targetInfo
local function SyncTopWarn(full)
    local top, act = nil, P._active
    for i = 1, #act do
        local slot = act[i]
        if slot.state == "THREAT" then
            local info = slot.threatInfo
            if info and (not top or (info.source == "target" and top.source ~= "target")
                or ((info.pct or 0) > (top.pct or 0))) then
                top = info
            end
        end
    end
    if top and top.source == "target" then
        targetInfo = top
    else
        if full then targetInfo = CheckTargetThreat() end
        if targetInfo then top = targetInfo end
    end
    SyncWarnState(top)
end

local lastAll = -math.huge
local function UpdateAll(resuming)
    lastAll = ns.Now()
    BeginPass()
    looseOn = LooseOn()
    warnOn = ThreatWarnOn()
    E.on = E.On()
    OP.on = OP.On()
    if S.inCombat and OP.on and ns.registered and ns.registered.UNIT_COMBAT and ns.registered.COMBAT_LOG_MESSAGE then
        OP.watching = true
    end
    E.passErr = nil
    stats.execArmed = 0
    local loose, taunt, warn, seen = 0, 0, 0, 0
    OP.batchPass = pass
    local inCombat = S.inCombat
    local needTank = looseOn or warnOn
    local needOp = OP.on and inCombat
    local needExec = E.on and inCombat
    local needStatus = inCombat and (needTank or needOp or needExec)
    for i = 1, C.MAX do
        local slot = slots[i]
        if slot then
            local plate = slot.plate
            if plate then
                if P._byPlate[plate] ~= slot then P._Attach(slot, plate) end
                seen = seen + 1
                local unit = slot.unit
                local isT = Yes(_G.UnitIsUnit, unit, "target")
                if slot.isTarget ~= isT then slot.isTarget = isT end
                local canAttack, isDead
                if needStatus then
                    canAttack = Yes(_G.UnitCanAttack, "player", unit)
                    isDead = canAttack and Yes(_G.UnitIsDead, unit) or false
                end
                if needTank then
                    Update(slot, true, isT, canAttack, isDead)
                else
                    Paint(slot, nil, nil, true)
                    Place(slot, true)
                end
                if needOp then OP.Update(slot, resuming, canAttack, isDead, true) else OP.Hide(slot) end
                if needExec then E.Update(slot, canAttack, isDead, true) else E.Hide(slot) end
                if slot.state == "LOOSE" then loose = loose + 1
                elseif slot.state == "TAUNT" then taunt = taunt + 1
                elseif slot.state == "THREAT" then warn = warn + 1 end
            else
                if P._activeIdx[slot] then P._Detach(slot) end
                if slot.state ~= nil or slot.tagShown ~= false then slot.isTarget = nil; Paint(slot, nil, nil, true) end
                if slot.opShown ~= false then OP.Hide(slot) end
                if slot.execShown ~= false then E.Hide(slot) end
            end
        end
    end
    OP.batchPass = nil
    SyncTopWarn(true)
    if loose ~= stats.loose or taunt ~= stats.taunt or warn ~= stats.warn then
        S.Note(m, "loose " .. loose .. " taunt " .. taunt .. " threat " .. warn)
    end
    stats.loose, stats.taunt, stats.warn, stats.seen = loose, taunt, warn, seen
    -- Threat events may come seldom: a light tick while there is something to mark (a stance taken in
    -- the fight starts it too).
    if (looseOn or warnOn or E.on or OP.on) and S.inCombat and P.StartTick then P.StartTick() end
end
function P.QueuedAll()
    P.allQueued = false
    P.queuedRuns = (P.queuedRuns or 0) + 1
    -- In a timer: a fault is kept for /hc check (P.Fault, below).
    local ok, err = pcall(UpdateAll)
    if not ok and P.Fault then P.Fault("pass", err) end
end
P.UpdateAll = UpdateAll

-- A full pass soon: in the next frame, or ALL_GAP after the last one, however many events ask for it meanwhile.
local function ScheduleAll()
    if P.allQueued then P.throttled = (P.throttled or 0) + 1; return end
    P.allQueued = true
    local wait = lastAll + C.ALL_GAP - ns.Now()
    ns.After(wait > 0 and wait or 0, P.QueuedAll)
end
P.ScheduleAll = ScheduleAll

-- One plate's own threat event: that plate judged anew, and the warning state from what the plates now say.
local function UpdateOne(slot)
    local wasThreat = slot.state == "THREAT"
    BeginPass()
    Update(slot, true)
    -- The target's plate answers for the target: what it says now replaces the target's last full check.
    if slot.isTarget then targetInfo = slot.state == "THREAT" and slot.threatInfo or nil end
    if wasThreat or slot.state == "THREAT" or warnState.active then SyncTopWarn(false) end
end

local function Index(unit)
    if not (Plain(unit) and type(unit) == "string") then return nil end
    return PLATE_INDEX[unit]
end

-- Builds what the player's class and settings want, out of a fight only.
local function Setup()
    if S.Locked() then return false end
    E.RefreshHammer()
    local wantTags = LooseProfile() or ThreatWarnProfile() or E.Profile() or OP.Profile()
    if not wantTags then return true end
    -- The signets are the kit's (UI.Signet). UI.lua can be missing after an update without a restart of the game: no
    -- tags until then, the module's other parts (Overpower's dodge, its options) unchanged.
    if not (ns.UI and ns.UI.Signet) then
        if P.tagsFailed ~= C.NO_UI then P.tagsFailed = C.NO_UI; S.Note(m, "tags: " .. C.NO_UI) end
        return true
    end
    if not P.tagsBuilt then
        for i = 1, C.MAX do
            slots[i] = slots[i] or { unit = "nameplate" .. i }
        end
        P.tagsBuilt = true
        P.tagsFailed = nil
    end
    return true
end

-- The plates up now (after the slots were built, or as a fight ends): each hung again.
local function Rescan()
    for i, slot in pairs(slots) do
        local okE, exists = Call(_G.UnitExists, "nameplate" .. i)
        local plate = (okE and Plain(exists) and exists == true) and PlateOf("nameplate" .. i) or nil
        P._Attach(slot, plate)
        slot.isTarget = plate ~= nil and Yes(_G.UnitIsUnit, slot.unit, "target") or nil
        if plate then
            if not slot.tag and P.tagsBuilt then P._EnsureTag(slot) end
            Place(slot)
        end
    end
    UpdateAll()
end

-- Refreshes signet fonts after a house-font load or user font switch (Display.lua, HouseFontRefresh).
function P.RefreshFonts()
    local sz = SignetSize()
    for _, slot in pairs(slots) do
        if slot.tauntPlate and slot.tauntPlate.word then ns.SetFont(slot.tauntPlate.word, WordSize(sz), "OUTLINE") end
        if slot.threatPlate and slot.threatPlate.word then
            slot.threatPlate._txt, slot.threatPlate._pct = nil, nil
            ns.SetFont(slot.threatPlate.word, slot.threatPlate._fsize or WordSize(sz), slot.threatPlate._hot and "" or "OUTLINE")
        end
        if slot.opPlate and slot.opPlate.word then ns.SetFont(slot.opPlate.word, WordSize(sz), "OUTLINE") end
        if slot.execPlate and slot.execPlate.word then ns.SetFont(slot.execPlate.word, WordSize(sz), "OUTLINE") end
    end
end

-- Shared option rows for Early Aggro Warning (Warrior Protection, Druid Bear, Paladin Protection).
-- "At the nameplates", alike on all three tank pages (Tanks.lua, Prot.lua): loose enemies, the early aggro warning
-- and how early it warns (dimmed while the warning is off).
local PLATE_ROWS = {
    WARRIOR = { loose = "warriorLoose", warn = "warriorThreatWarn", icon = 1161, tip = "TANK_LOOSE_TIP" },
    DRUID = { loose = "bearLoose", warn = "bearThreatWarn", icon = 5209, tip = "TANK_LOOSE_TIP" },
    PALADIN = { loose = "protLoose", warn = "protThreatWarn", icon = 25780, tip = "PROT_LOOSE_TIP" },
}
function P.BuildThreatOptions(page, kit, class, needFn)
    local wrap = needFn or function(row) return row end
    local rows = PLATE_ROWS[class] or PLATE_ROWS.WARRIOR
    kit.Heading(page, L.TANK_SEC_PLATES, rows.icon)
    wrap(kit.ToggleRow(page, rows.loose, L.TANK_LOOSE, L[rows.tip] or L.TANK_LOOSE_TIP))
    wrap(kit.ToggleRow(page, rows.warn, L.TANK_THREAT_WARN, L.TANK_THREAT_WARN_TIP))
    wrap(kit.SliderRow(page, "tankThreatMargin", L.TANK_THREAT_MARGIN, L.TANK_THREAT_MARGIN_TIP, 5, 25, 5,
        function(v) return ("%d%s%%"):format(math.floor(v + 0.5), L.PERCENT_GAP or "") end, true)).dimBy = rows.warn
end

-- ---------------------------------------------------------------------------------------------
-- Events.
-- ---------------------------------------------------------------------------------------------
local ticking = false
-- A fault in a timer's pass is kept for /hc check (the next tick tries again).
local function Fault(where, err)
    local text = "plates " .. where .. ": " .. tostring(err)
    P.error = text:sub(1, 60)
    if ns.NoteError then ns.NoteError("plates " .. where, err) else S.lastError = text end
end
local function Tick()
    if not (S.inCombat and S.Active(m) and (LooseOn() or ThreatWarnOn() or E.On() or OP.On())) then
        -- Off now (out of the stance, no Righteous Fury, the setting): no tag left standing from before.
        ticking = false
        local ok, err = pcall(UpdateAll)
        if not ok then Fault("tick", err) end
        return
    end
    local ok, err = pcall(UpdateAll)
    if not ok then Fault("tick", err) end
    ns.After(C.TICK, Tick)
end
function P.StartTick()
    if ticking then return end
    ticking = true
    ns.After(C.TICK, Tick)
end

function m.OnEvent(_, event, ...)
    if event == "NAME_PLATE_UNIT_ADDED" then
        local i = Index((...))
        local slot = i and slots[i]
        if not slot then return end
        local plate = PlateOf(slot.unit)
        P._Attach(slot, plate)
        slot.isTarget = plate ~= nil and Yes(_G.UnitIsUnit, slot.unit, "target") or nil
        if plate then P._EnsureTag(slot) end
        Place(slot)
        local canAttack, isDead
        if plate and S.inCombat and (looseOn or warnOn or OP.on or E.on) then
            canAttack = Yes(_G.UnitCanAttack, "player", slot.unit)
            isDead = canAttack and Yes(_G.UnitIsDead, slot.unit) or false
        end
        if looseOn or warnOn then
            BeginPass()
            Update(slot, true, slot.isTarget, canAttack, isDead)
            if slot.isTarget then targetInfo = slot.state == "THREAT" and slot.threatInfo or nil end
            if slot.state == "THREAT" or warnState.active then SyncTopWarn(false) end
        end
        if OP.on and S.inCombat then OP.Update(slot, false, canAttack, isDead) end
        if E.on and S.inCombat then E.Update(slot, canAttack, isDead) end
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        local i = Index((...))
        local slot = i and slots[i]
        if not slot then return end
        local wasTarget = slot.isTarget == true
        P._Detach(slot)
        slot.isTarget = nil
        slot.opUntil, slot.opMarkedAt, slot.opSrc, slot.opUsableOn = nil, nil, nil, nil
        local warned = slot.state == "THREAT"
        Paint(slot, nil)
        OP.Hide(slot)
        E.Hide(slot)
        -- If the target's plate vanished (e.g. V key or camera tilt), keep target threat live
        -- so warnState never blips off and triggers a duplicate sound on the next tick.
        if warned then
            if wasTarget then targetInfo = CheckTargetThreat() end
            SyncTopWarn(false)
        end
    elseif event == "UNIT_THREAT_LIST_UPDATE" or event == "UNIT_THREAT_SITUATION_UPDATE" then
        -- Nothing marked or warned for this player now (no tank, out of the stance, the settings): no pass at all.
        if not (looseOn or warnOn) then return end
        local i = Index((...))
        if i and slots[i] then
            UpdateOne(slots[i])
        else
            -- Another unit's threat (raidN, target, bossN): every plate once, at most every ALL_GAP, however many
            -- such events come meanwhile (a raid pull would repaint forty plates per event).
            ScheduleAll()
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellID = ...
        if unit ~= "player" then return end
        local cls = Class()
        local immediate = false
        if cls == "PALADIN" then
            if S.Is("judgement", spellID) then S.Cast("judgement"); immediate = true end
            if S.Is("sealOfFury", spellID) then P.sofRank = spellID; immediate = true end
            if S.Is("righteousFury", spellID) then immediate = true end
            local prot = ns.Prot
            local furyNow = prot and prot.FuryUp and prot.FuryUp() == true or false
            if furyNow ~= lastFury then lastFury = furyNow; immediate = true end
        elseif cls == "WARRIOR" then
            if Plain(spellID) and S.Is("overpower", spellID) then
                S.Cast("overpower")
                OP.ClearAll()
                immediate = true
            else
                OP.OnPlayerCast(ns.Now(), spellID)
                if Plain(spellID) and (S.Is("taunt", spellID) or S.Is("mockingBlow", spellID)
                    or S.Is("challengingShout", spellID)) then
                    immediate = true
                end
            end
        elseif cls == "DRUID" then
            Learn("lacerate", spellID)
            if S.Is("growl", spellID) or S.Is("challengingRoar", spellID) then immediate = true end
        end
        if refilter and not S.Locked() then P.Refilter() end
        if immediate then UpdateAll()
        elseif looseOn or warnOn then ScheduleAll() end
    elseif event == "SPELL_UPDATE_USABLE" then
        if not (S.inCombat and OP.on) then return end
        local act = P._active
        for i = 1, #act do
            local slot = act[i]
            if slot.plate and (slot.isTarget == true or Yes(_G.UnitIsUnit, slot.unit, "target")) then
                slot.isTarget = true
                Place(slot)
                OP.Update(slot)
                break
            end
        end
    elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" then
        local spellID = ...
        if S.inCombat and OP.Profile() and Plain(spellID) and S.Is("overpower", spellID) then
            local wasOn = OP.overlayOn
            OP.overlayOn = true
            OP.overlayAt = ns.Now()
            OP.on = true
            if not wasOn then OP.seen.overlay = (OP.seen.overlay or 0) + 1 end
            local act = P._active
            for i = 1, #act do
                local slot = act[i]
                if slot.plate and (slot.isTarget == true or Yes(_G.UnitIsUnit, slot.unit, "target")) then
                    slot.isTarget = true
                    Place(slot)
                    OP.Update(slot)
                    break
                end
            end
            OP.QueueSweep(OP.WINDOW)
            if P.StartTick then P.StartTick() end
            S.Note(m, "op proc: overlay")
        end
    elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
        local spellID = ...
        if OP.overlayOn and Plain(spellID) and S.Is("overpower", spellID) then
            OP.overlayOn = false
            OP.overlayAt = nil
            UpdateAll()
        end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        -- Feed S.CooldownEvent whenever nameplate taunt/Overpower signets are active, even when the class's
        -- tile module is muted (warningsOnly), off, or not active (e.g. leveling Warrior / non-Holy-Shield Paladin).
        -- Specs.CooldownEvent deduplicates per event dispatch so earlier readers cause zero duplicate work.
        local cls = Class()
        if (looseOn or warnOn or OP.on) and not (S.CooldownHandled and S.CooldownHandled()) then S.CooldownEvent(...) end
        local sid, base = ...
        -- TAUNT's / Overpower's readiness: one pass soon, not one per cooldown event (they come with every global cooldown).
        if looseOn or warnOn then
            local relevant = (not Plain(sid)) or sid == nil
            if not relevant then
                local tk = cls == "PALADIN" and "judgement" or (cls == "DRUID" and "growl" or "taunt")
                local baseMatch = (not Plain(base)) or (base ~= nil and S.Is(tk, base))
                relevant = S.Is(tk, sid) or baseMatch
                    or (cls == "WARRIOR" and (S.Is("overpower", sid) or (Plain(base) and base ~= nil and S.Is("overpower", base))))
            end
            if relevant then ScheduleAll() end
        elseif OP.on and S.inCombat then
            if (not Plain(sid)) or sid == nil or S.Is("overpower", sid) then
                pass = pass + 1
                P._pass = pass
                OP.batchPass = pass
                local act = P._active
                for i = 1, #act do
                    local slot = act[i]
                    if slot.plate and (slot.isTarget or slot.opShown or slot.opUntil) then
                        OP.Update(slot)
                    end
                end
                OP.batchPass = nil
            end
        end
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ROLES_ASSIGNED" then
        ReadTanks()
    elseif event == "PLAYER_ENTERING_WORLD" then
        ReadTanks()
        if Setup() then Rescan() end
    elseif event == "PLAYER_TARGET_CHANGED" then
        targetGen = targetGen + 1
        ClearTargetThreat()
        targetInfo = nil
        OP.ClearPending()
        if looseOn or warnOn or E.on or OP.on or LooseOn() or ThreatWarnOn() or E.On() or OP.On() then
            UpdateAll()
        end
    else
        UpdateAll()
    end
end

function m.WantsEvent(_, event, class)
    if event == "UNIT_THREAT_LIST_UPDATE" or event == "UNIT_THREAT_SITUATION_UPDATE" then
        return class ~= "PRIEST" and (LooseProfile() or ThreatWarnProfile())
    end
    if event == "SPELL_UPDATE_USABLE" or event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW"
        or event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
        return class == "WARRIOR"
    end
    return true
end

-- New Lacerate ranks into the bear tile's field, out of combat (Tanks.lua).
function P.Refilter()
    if not refilter or S.Locked() then return end
    refilter = false
    if ns.Tanks and ns.Tanks.RefilterLacerate then ns.Tanks.RefilterLacerate(IdsOf("lacerate")) end
end

function m.OnCombat(_, entering)
    OP.watching = nil
    if entering then
        UpdateAll()
        return
    end
    targetInfo = nil
    ClearTargetThreat()
    SyncWarnState(nil)
    OP.ClearAll()
    P.Refilter()
    if tanksPending then ReadTanks() end
    Setup()
    Rescan()
end

function m.OnProfile()
    if not OP.Wanted() then OP.ClearAll() end
    if Setup() then Rescan() else UpdateAll() end
end

function m.OnOptionCombat()
    -- Keep pairs only while both inputs remain available. A usable spell
    -- first seen on resume has no known start time.
    local enabled = OP.Profile()
    local resume = not OP.on and enabled
    if not OP.Wanted() and not OP.watching then OP.ClearPending() end
    UpdateAll(resume)
    if resume and not OP.sweepAt then OP.SweepExpired() end
end

P.Fault = Fault

local function TF(v) return v == true and "T" or (v == false and "F" or "?") end
-- The tags' state for the check: built, not built yet, off until the game restarts (no UI.lua), or the build's fault.
local function TagsWord()
    if P.tagsBuilt then return "built" end
    if P.tagsFailed == C.NO_UI then return "off:" .. C.NO_UI end
    return P.tagsFailed and ("failed:" .. P.tagsFailed) or "notBuilt"
end
-- Called for an inactive module too (another class: Specs.lua, S.CheckLines): no frame needed.
function m.Check(_, add)
    local class = Class()
    if not S.Active(m) then add("active=no why=class"); return end
    local profile = TankSpecProfile()
    local execProf = E.Profile()
    local opProf = OP.Profile()
    local active = profile or execProf or opProf
    local paused = not ns.ClassDisplaysOn() and (ns.WarningsOnly() and "warningsOnly" or "option:classDisplays")
    local offWhy
    if not active then
        if paused and (class == "PRIEST" or class == "WARRIOR") then
            offWhy = paused
        elseif class == "PRIEST" then
            offWhy = Db().plateExecute == false and "option:plateExecute"
                or (not S.Has("earlyDemise") and "noTalent:earlyDemise" or "noSpell:shadowWordDeath")
        elseif class == "PALADIN" then
            offWhy = "noTalent:holyShield"
        elseif class == "WARRIOR" then
            if OP.Talented() then
                offWhy = Db().plateOverpower == false and "option:plateOverpower"
                    or (S.Knows("overpower") ~= true and "noSpell:overpower" or "off")
            else
                offWhy = "noTalent:shieldSlam/defiance"
            end
        else
            offWhy = "profile"
        end
    end
    add("active=" .. (active and "yes" or ("no why=" .. offWhy)))
    if class == "PALADIN" then add("holyShield=" .. TF(S.Talent("holyShield"))) end
    if class == "WARRIOR" then
        local opWhy = opProf and tostring(OP.lastSrc or "ok") or paused
            or (Db().plateOverpower == false and "opt"
                or (not OP.Talented() and "noTal:prot" or "noSpell"))
        add("op=" .. TF(opProf) .. "(" .. opWhy .. ") ms=" .. TF(S.Talent("mortalStrike"))
            .. " bt=" .. TF(S.Talent("bloodthirst")) .. " shown=" .. tostring(OP.ActiveCount()))
        if opProf then
            local logWhy = not ns.specLinesOn and S.linesWhy and S.linesWhy ~= "nofight" and tostring(S.linesWhy) or nil
            if not logWhy and ns.LogStatus then
                local okL, st = pcall(ns.LogStatus)
                if okL and Plain(st) and type(st) == "string" and st ~= "" then
                    local okS, step = false, nil
                    if ns.LogStep then okS, step = pcall(ns.LogStep) end
                    local stepTxt = (okS and Plain(step) and type(step) == "string" and step ~= "") and ("(" .. step .. ")") or ""
                    logWhy = st .. stepTxt
                end
            end
            if logWhy then add("op berserker log=" .. logWhy) end
            if Db().logSpellMisses == false then add("op berserker lines: spellMiss=F") end
            if Db().logSwingMisses == false then add("op berserker lines: swingMiss=F") end
            -- In a group a white swing's dodge waits for the end of its window (OnTargetResult); solo it shows at once.
            if OP.InRaid() then add("opSwing=raid:confirm") end
            local sn = OP.seen
            add(("opSeen=u%d/o%d/sp%d/sw%d/c%d/d%d/r%d/up%d"):format(sn.usable or 0, sn.overlay or 0,
                sn.spell or 0, sn.swing or 0, sn.consumed or 0, sn.castDrop or 0, sn.revoked or 0, sn.unplaced or 0))
            if (OP.soloLagN or 0) > 0 and OP.soloLagMin and OP.soloLagMax then
                add(("opLag=%d:%d-%dms"):format(OP.soloLagN,
                    math.floor(OP.soloLagMin * 1000 + 0.5), math.floor(OP.soloLagMax * 1000 + 0.5)))
            end
        end
    end
    if E.Supported(class) then
        local execWhy = execProf and tostring(stats.exec or "ok") or paused
            or (Db().plateExecute == false and "opt"
                or (E.ProtExcluded(class) and "prot"
                    or (class == "PRIEST" and not S.Has("earlyDemise") and "noTal" or "noSpell")))
        add("exec=" .. TF(execProf) .. "(" .. tostring(E.Word(class) or "-") .. ":" .. execWhy
            .. ") checked=" .. tostring(stats.execArmed or 0)
            .. " side=" .. DockSide() .. "/" .. ExecSide(DockSide(), false)
            .. "(" .. GapFor(true) .. "/" .. GapFor(false) .. ")")
    end
    -- Without a tank, Overpower or execute profile nothing is built or judged: the reason says it all.
    if not active then
        if P.error then add("error=" .. P.error) end
        return
    end
    local changed = {}
    local db = Db()
    if db.tankThreatMargin ~= nil and db.tankThreatMargin ~= m.defaults.tankThreatMargin then
        changed[#changed + 1] = "margin=" .. tostring(db.tankThreatMargin)
    end
    if db.plateDockSide ~= nil and db.plateDockSide ~= m.defaults.plateDockSide then
        changed[#changed + 1] = "side=" .. tostring(db.plateDockSide)
    end
    if db.plateTargetGap ~= nil and db.plateTargetGap ~= m.defaults.plateTargetGap then
        changed[#changed + 1] = "tGap=" .. tostring(db.plateTargetGap)
    end
    if db.plateDockGap ~= nil and db.plateDockGap ~= m.defaults.plateDockGap then
        changed[#changed + 1] = "oGap=" .. tostring(db.plateDockGap)
    end
    if db.plateSignetSize ~= nil and db.plateSignetSize ~= m.defaults.plateSignetSize then
        changed[#changed + 1] = "sz=" .. tostring(db.plateSignetSize)
    end
    if #changed > 0 then add("changed=" .. table.concat(changed, ",")) end
    if not profile then
        local hpApi = type(_G.UnitHealthPercent) == "function" and (_G.C_CurveUtil ~= nil)
        add("fight=" .. TF(S.inCombat) .. " plates=" .. stats.seen .. " hpApi=" .. TF(hpApi))
        add("tags=" .. TagsWord())
        if P.error then add("error=" .. P.error) end
        return
    end
    -- The stance or form the marks ask for: why LOOSE/THREAT are off with the settings on.
    add("stance=" .. TF(TankingStance()) .. " fight=" .. TF(S.inCombat)
        .. " side=" .. DockSide() .. "(" .. GapFor(true) .. "/" .. GapFor(false) .. ")")
    add("loose=" .. TF(LooseOn()) .. "(" .. (LooseProfile() and "profile" or "off") .. ")")
    add("warn=" .. TF(ThreatWarnOn()) .. "(" .. Margin() .. "%)" .. (ThreatWarnProfile() and "" or "(off)"))
    add("plates=" .. stats.seen)
    add("threat=" .. stats.threat .. " detail=" .. stats.detail .. (P.raidBlind and " raid=no other tank known" or ""))
    add("LOOSE=" .. stats.loose .. " TAUNT=" .. stats.taunt .. " THREAT=" .. stats.warn)
    -- Early aggro state: tier (plain percentage on target, or threat state), hot escalation, veto.
    add("warnState=" .. (warnState.active and ("on:" .. tostring(warnState.source)) or "off")
        .. (warnState.hot and " hot=T" or "")
        .. " tier=" .. tostring(stats.tier or "-")
        .. " veto=" .. tostring(stats.veto or "-"))
    if warnState.lastSound > 0 then add(string.format("sound=%.0fs", math.min(9999, ns.Now() - warnState.lastSound))) end
    -- The taunt's range as the client answers it: T, F, or ? (unread or no answer).
    local rangeKey = (class == "PALADIN" and "judgement") or (class == "WARRIOR" and "taunt") or (class == "DRUID" and "growl") or nil
    add("tauntReady=" .. TF(TauntReady()) .. (rangeKey and (" range=" .. TF(S.InRange(rangeKey))) or ""))
    if class == "PALADIN" and P.sofRank then add("sof=" .. tostring(P.sofRank)) end
    add("group=" .. TF(P.inGroup == true) .. " tanks=" .. #tanks .. " dps=" .. #dps .. " heal=" .. #healers
        .. (tanksPending and " roles=pending" or ""))
    -- The throttle: full passes asked for while one was queued, the passes run, the last one's age.
    add("throttle=" .. tostring(P.throttled or 0) .. " passes=" .. tostring(P.queuedRuns or 0)
        .. string.format(" lastPass=%.1fs", math.min(9999, ns.Now() - lastAll)) .. " tick=" .. TF(ticking))
    add("tags=" .. TagsWord())
    if P.error then add("error=" .. P.error) end
end

-- A separate list, never an extra row on a nameplate. Each unit has one
-- native aura slot. Blizzard picks the first expiry and owns the timer.
-- The addon only remembers which enemies we cast on and lays out its own
-- wrappers. It never asks a button whether an aura is present.
local function InstallMultiDot()
    S.Text({
        DOTS_TITLE = { "Multi-DoT", "Multi-DoT" },
        DOTS_ON = { "DoTs on other targets", "DoTs auf weiteren Zielen" },
        DOTS_ON_TIP = {
            "A separate list shows which of your DoTs or bleeds ends first on up to four other enemies. "
                .. "They need visible nameplates.",
            "Deine DoTs und Blutungen auf bis zu vier weiteren Gegnern mit sichtbarer Namensplakette. "
                .. "Pro Gegner siehst du, was zuerst ausläuft.",
        },
        DOTS_SIZE_TIP = {
            "Move the list with /hc unlock.", "Mit /hc unlock kannst du die Liste verschieben.",
        },
        DOTS_SAMPLE = { "Blackhand Veteran", "Veteran der Schwarzfaust" },
        DOTS_GUARD = { "Risen Guard", "Totenwache" },
        DOTS_ACOLYTE = { "Acolyte", "Akolyth" },
    })
    local spells = {
        DRUID = { "rake", "rip", "moonfire", "insectSwarm", "lacerate" },
        HUNTER = { "serpentSting" },
        PRIEST = { "shadowWordPain", "devouringPlague" },
        ROGUE = { "garrote", "rupture" },
        SHAMAN = { "flameShock" },
        WARLOCK = { "immolate", "corruption", "baneOfAgony", "baneOfDoom", "siphonLife" },
        WARRIOR = { "rend" },
    }
    local classes = {}
    for class in pairs(spells) do classes[class] = true end
    local mod = S.Module({
        key = "multiDot", classes = classes,
        defaults = { multiDot = false, dotScale = 1 },
        events = { PLAYER_TARGET_CHANGED = true, UNIT_SPELLCAST_SUCCEEDED = true,
            UNIT_SPELLCAST_SENT = true, UNIT_SPELLCAST_START = true,
            UNIT_SPELLCAST_INTERRUPTED = true, UNIT_SPELLCAST_FAILED = true,
            NAME_PLATE_UNIT_ADDED = true, NAME_PLATE_UNIT_REMOVED = true,
            PLAYER_ENTERING_WORLD = true, PLAYER_LEAVING_WORLD = true },
    })
    local W, H, STEP, LIMIT = 244, 26, 29, 4
    local anchor = S.Anchor("multiDotList", L.DOTS_TITLE, -286, 76, W, STEP * LIMIT - 3)
    anchor.module, anchor.scaleKey = mod, "dotScale"
    local D = { module = mod, rows = {}, built = 0, on = false, spells = spells, anchor = anchor }
    ns.MultiDot = D
    local driver, elapsed, recent = nil, 0, {}
    local casts, targetChange = {}, 0

    function D.Supported() return classes[ns.PlayerClass()] == true end
    local function Wanted()
        return Db() and Db().multiDot == true and ns.ClassDisplaysOn() and D.Supported()
    end
    anchor.enabled = Wanted
    -- Reserve all four rows even before the first cast. The bar can wrap
    -- between pulls and the pull light's roster grows down and to the right.
    local function Fit(scale, y)
        local sw, sh, db = UIParent:GetWidth(), UIParent:GetHeight(), Db()
        local top = S.AutoTop(sh)
        local centre = 164 * ns.GlobalScale()
        if not (Plain(sw) and type(sw) == "number" and sw >= 480 and top) then
            return scale, math.floor(-centre/scale - W/2), y
        end
        local edge, toolbar = sw/2 - 12, db.largeText and 384 or 360
        local bar, light = S.anchors.consumables, S.anchors.pullLight
        local left, right, high
        if light and db.pullLight ~= "off" then
            local lx, ly = S.AnchorPlace(light)
            local lw, lh = light.dockSize()
            local s = S.AnchorScale(light)
            left = (lx - math.max(36, lw/2))*s - 8
            right = (lx + math.max(36, lw/2 + light.captionExtra()))*s + 8
            high = (ly + lh/2)*s + 8
        end
        local size, x, rowY = 0
        -- Try the normal spot first. Keep the largest fit and leave one
        -- local pixel for rounding. A roster may fill everything below it.
        local function Room(l, r, b, t)
            local s = math.min(scale, (r-l)/(W+1), (t-b)/(anchor.h+1))
            if s <= size then return end
            size = s
            x = math.floor(r/s - W/2)
            rowY = math.max(math.ceil(b/s + anchor.h/2), math.min(y, math.floor(t/s - anchor.h/2)))
        end
        local function ClearLight(l, r, b, t)
            if not left or r <= left or l >= right or b >= high then
                Room(l, r, b, t)
            else
                Room(l, left, b, t)
                Room(right, r, b, t)
                Room(l, r, high, t)
            end
        end
        local bl, br, bt, bb
        if bar and db.consumables and not ns.WarningsOnly() then
            local bx, by = S.AnchorPlace(bar)
            local s = S.AnchorScale(bar)
            bl, br = (bx-bar.w/2)*s - 8, (bx+bar.w/2)*s + 8
            bb, bt = (by-bar.h/2)*s - 8, (by+bar.h/2)*s + 8
        end
        local function Column(l, r, t)
            if size == scale or r <= l then return end
            if not bl or r <= bl or l >= br or bt <= 0 then
                ClearLight(l, r, 0, t)
            else
                ClearLight(l, r, bt, t)
                ClearLight(l, bl, 0, t)
                ClearLight(br, r, 0, t)
            end
        end
        -- Above the editor toolbar's lower edge only the two outer
        -- columns are free. Use the space below the bar as a last resort.
        Column(-edge, -centre, top)
        Column(-edge, -math.max(toolbar, centre), sh/2 - 12)
        Column(centre, edge, top)
        Column(math.max(toolbar, centre), edge, sh/2 - 12)
        if size < 0.6 and bb then ClearLight(-edge, -centre, -207, math.min(0, bb)) end
        if size == 0 then return scale, math.floor(-centre/scale - W/2), y end
        return size, x, rowY
    end
    function anchor.FitScale(scale)
        return (Fit(scale, ns.DEFAULTS.multiDotListY))
    end
    function anchor.AutoPlace(_, y)
        local _, x, rowY = Fit(ns.ElementScale(anchor.scaleKey), y)
        return x, rowY
    end
    function mod.WantsEvent() return Wanted() end

    -- The label is ours. Only the icon, stack, time and thin line are children
    -- of the aura button. No method on these children is called during combat.
    local function Label(wrap)
        local ui = ns.UI
        local bg = ui.Fill(wrap, "BACKGROUND", ui.COLOR.ink, 0.88)
        bg:SetAllPoints(wrap)
        local name = ui.Text(wrap, 15, ui.COLOR.text)
        name:SetPoint("LEFT", wrap, "LEFT", 7, 1)
        name:SetSize(W - 111, H - 2)
        name:SetJustifyH("LEFT")
        name:SetWordWrap(false)
        name:SetMaxLines(1)
        local health = ui.Text(wrap, 13, ui.COLOR.dim)
        health:SetPoint("RIGHT", wrap, "RIGHT", -69, 1)
        health:SetJustifyH("RIGHT")
        local empty = ui.Text(wrap, 14, ui.COLOR.dim, "–")
        empty:SetPoint("RIGHT", wrap, "RIGHT", -11, 0)
        ui.Shadow(name); ui.Shadow(health)
        local mark = wrap:CreateTexture(nil, "ARTWORK")
        mark:SetPoint("LEFT", wrap, "LEFT", 5, 0)
        mark:SetSize(18, 18)
        mark:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
        mark:Hide()
        return name, health, mark
    end
    local function Face(b)
        local ui = ns.UI
        local f = CreateFrame("Frame", nil, b)
        f:EnableMouse(false)
        f:SetAllPoints(b)
        local bg = ui.Fill(f, "BACKGROUND", ui.COLOR.ink)
        bg:SetPoint("TOPRIGHT", 0, 0)
        bg:SetSize(36, H)
        local tile = ui.Signet(f, { size = H, pop = false, time = false, foot = false, tone = "run" })
        tile:SetPoint("RIGHT", f, "RIGHT", -36, 0)
        local time = ui.Text(f, 18, ui.COLOR.white)
        time:SetPoint("RIGHT", f, "RIGHT", -5, 0)
        time:SetJustifyH("RIGHT")
        ui.Shadow(time)
        local line = CreateFrame("StatusBar", nil, f)
        line:SetPoint("BOTTOMLEFT", tile, "BOTTOMLEFT", 0, 0)
        line:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
        line:SetFrameLevel(tile:GetFrameLevel() + 3)
        line:SetHeight(2)
        line:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        line:SetStatusBarColor(unpack(ui.SIGNAL.run.line))
        line:SetMinMaxValues(0, 1)
        line:SetValue(0)
        return tile, time, line
    end
    local function Build(row, host, ids, opts, method)
        local wrap = CreateFrame("Frame", nil, host)
        row.wrap = wrap
        wrap:EnableMouse(false)
        wrap:SetSize(W, H)
        wrap:SetAlpha(0)
        row.name, row.health, row.mark = Label(wrap)
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        row.box = box
        box:SetAllPoints(wrap)
        box:SetEnabled(false)
        if box:SetUnit(row.unit) == false then return false end
        local ready = false
        local slot = box:AddAuraSlot("FirstExpiry", "HARMFUL|PLAYER", {
            candidateFilters = { includeSpellIDs = ids }, sortMethod = method,
            initializeFrame = function(button)
                button:EnableMouse(false)
                button:SetAllPoints(box)
                local tile, time, line = Face(button)
                if button:SetIcon(tile.icon) == false then return end
                local ok, res = pcall(button.SetDurationText, button, time, opts)
                if not (ok and res ~= false) then ok, res = pcall(button.SetDurationText, button, time, {}) end
                if not ok or res == false then return end
                local dir = Enum and Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.RemainingTime
                local bound, accepted = pcall(button.SetDurationBar, button, line, dir ~= nil and { direction = dir } or {})
                if not bound or accepted == false then line:Hide() end
                if D.class == "DRUID" then S.NativeCount(button, tile, { min = 2, max = 5, up = 0 }) end
                ready = true
            end,
        })
        if slot == false or not ready then return false end
        box:Show()
        return true
    end

    local function LabelUnit(row)
        local ok, name = Call(_G.UnitName, row.unit)
        if not ok or (Plain(name) and (type(name) ~= "string" or name == "")) then return false end
        return pcall(row.name.SetText, row.name, name)
    end
    local function UpdateLabel(row)
        -- Dungeon packs often have several enemies with the same name.
        -- Pass the index straight to the native texture, including in combat.
        local ok, index = Call(_G.GetRaidTargetIndex, row.unit)
        local marked = false
        if ok and (not Plain(index) or type(index) == "number") then
            marked = pcall(row.mark.SetSpriteSheetCell, row.mark, index, 4, 4)
        end
        if marked ~= row.marked then
            row.marked = marked
            row.mark:SetShown(marked)
            row.name:ClearAllPoints()
            row.name:SetPoint("LEFT", row.wrap, "LEFT", marked and 27 or 7, 1)
            row.name:SetWidth(W - (marked and 131 or 111))
        end
        local curve = _G.CurveConstants and _G.CurveConstants.ScaleTo100
        if not (curve and _G.UnitHealthPercent) then row.health:SetText(""); return end
        local got, hp = pcall(_G.UnitHealthPercent, row.unit, false, curve)
        if not got or not pcall(row.health.SetFormattedText, row.health, "%.0f%%", hp) then row.health:SetText("") end
    end
    local function Enemy(plate, unit)
        if not plate or Yes(plate.IsForbidden, plate) or not Yes(_G.UnitCanAttack, "player", unit) then return false end
        local ok, dead = Call(_G.UnitIsDead, unit)
        return ok and Plain(dead) and dead == false
    end
    local function Forget(n)
        local row = table.remove(recent, n)
        row.wrap:SetAlpha(0)
        row.plate, row.frames, row.place = nil, nil, nil
    end
    local function Clear()
        for i = #recent, 1, -1 do Forget(i) end
        for i = #casts, 1, -1 do casts[i] = nil end
        D.pendingCast, elapsed = nil, 0
        if driver then driver:Hide() end
    end
    local function Layout()
        local target, place = PlateOf("target"), 0
        for _, row in ipairs(recent) do
            local current = row.plate == target or Yes(_G.UnitIsUnit, row.unit, "target")
            if current or place == LIMIT or not S.inCombat then
                row.place = nil
                row.wrap:SetAlpha(0)
            else
                place = place + 1
                if row.place ~= place then
                    row.place = nil
                    row.wrap:SetAlpha(0)
                    if Movable(row.wrap) then
                        row.wrap:ClearAllPoints()
                        row.wrap:SetPoint("TOPLEFT", anchor.frame, "TOPLEFT", 0, -(place - 1) * STEP)
                        row.place = place
                    end
                end
                if row.place and not row.frames then row.wrap:SetAlpha(1) end
            end
        end
    end
    local function Remove(row)
        for i = #recent, 1, -1 do
            if recent[i] == row then Forget(i); Layout(); break end
        end
    end
    local function Current(unit)
        local plate = PlateOf(unit or "target")
        if not plate or Yes(plate.IsForbidden, plate) then return end
        local ok, key = pcall(function() return plate.namePlateUnitToken end)
        local row = ok and D.rows[Index(key)]
        if not row or PlateOf(row.unit) ~= plate then
            row = nil
            for _, r in ipairs(D.rows) do
                if PlateOf(r.unit) == plate then row = r; break end
            end
        end
        if row and Enemy(plate, row.unit) then return row, plate end
    end
    -- Blizzard action buttons choose a hostile mouseover before a
    -- modified focus cast. The pointer alone never redirects a normal cast.
    local function CastUnit()
        local cv = _G.GetCVarBool or _G.C_CVar and _G.C_CVar.GetCVarBool
        if Yes(cv, "enableMouseoverCast") and Yes(_G.UnitExists, "mouseover")
            and Yes(_G.UnitCanAttack, "player", "mouseover") then
            local ok, key = Call(_G.GetModifiedClick, "MOUSEOVERCAST")
            if ok and Plain(key) and key == "NONE" or Yes(_G.IsModifiedClick, "MOUSEOVERCAST") then return "mouseover" end
        end
        if Yes(_G.IsModifiedClick, "FOCUSCAST") and Yes(_G.UnitExists, "focus")
            and Yes(_G.UnitCanAttack, "player", "focus") then return "focus" end
        return "target"
    end
    local recipients = { "target", "mouseover", "focus" }
    local function Recipient(name)
        local unit = CastUnit()
        if not Plain(name) or type(name) ~= "string" or name == "" then return unit end
        -- A macro can override the normal choice. A readable, different
        -- name may disambiguate a live token. Never key the list by name.
        local match, different
        for _, u in ipairs(recipients) do
            local ok, value = Call(_G.UnitName, u)
            if ok and Plain(value) and type(value) == "string" and value ~= "" then
                if value == name then
                    if u == unit then return u end
                    local plate = PlateOf(u)
                    if plate then
                        if match and PlateOf(match) ~= plate then return nil end
                        match = u
                    end
                elseif u == unit then different = true end
            end
        end
        if different or match and not PlateOf(unit) then return match end
        return unit
    end
    local function Remember(row, plate)
        if not row then row, plate = Current() end
        if not row then return false end
        for i = #recent, 1, -1 do
            if recent[i] == row or recent[i].plate == plate then Forget(i) end
        end
        if not LabelUnit(row) then Layout(); return false end
        local updated, accepted = pcall(row.box.UpdateAllAuras, row.box)
        if not updated or accepted == false then D.failed = "refresh"; Layout(); return false end
        if D.failed == "refresh" then D.failed = nil end
        row.plate, row.frames = plate, 2
        table.insert(recent, 1, row)
        if #recent > LIMIT + 1 then Forget(#recent) end
        D.pendingCast = nil
        UpdateLabel(row)
        Layout()
        driver:Show()
        return true
    end
    local function UpdateRows(self, dt)
        elapsed = elapsed + dt
        local check, dirty = elapsed >= 0.25, false
        if check then elapsed = 0 end
        if D.pendingCast and check then
            if ns.Now() > D.pendingCast + 0.6 then D.pendingCast = nil else Remember() end
        end
        for i = #recent, 1, -1 do
            local row = recent[i]
            if check or row.frames then
                if PlateOf(row.unit) ~= row.plate or not Enemy(row.plate, row.unit) then
                    Forget(i); dirty = true
                elseif row.frames then
                    row.frames = row.frames - 1
                    if row.frames == 0 then row.frames = nil; dirty = true end
                elseif row.place then
                    UpdateLabel(row)
                end
            end
        end
        if dirty then Layout() end
        if not next(recent) and not D.pendingCast then self:Hide() end
    end

    local function Apply()
        local want = Wanted()
        if not want and not D.on and not D.enabled then D.pending = nil; return end
        if not want then D.on = false; Clear() end
        if S.AurasClosed() then
            D.pending = true
            if not S.Locked() then S.RetryAura(D, Apply) end
            return
        end
        D.pending = nil
        local class = ns.PlayerClass()
        if D.enabled and (not want or D.class ~= class) then
            Clear()
            for _, row in ipairs(D.rows) do row.box:SetEnabled(false) end
            D.enabled, D.on = false, false
        end
        if not want then return end
        if D.on or D.auraWait then return end
        if D.failed == "slot" and (D.auraTries or 0) >= S.AURA_TRIES then return end
        if not S.EnsureAuraContainer() or not (_G.AuraContainerSortMethod and _G.AuraContainerSortMethod.ExpirationOnly) then
            D.failed = "api"
            S.RetryAura(D, Apply)
            return
        end
        if not driver then
            driver = CreateFrame("Frame", nil, UIParent)
            driver:Hide()
            driver:SetScript("OnUpdate", UpdateRows)
            D.driver = driver
        end
        if D.class ~= class then D.rows, D.built = {}, 0 end
        D.class = class
        local host, ids, opts = S.AnchorFrame(anchor), {}, S.AuraClockOptions(3)
        for _, key in ipairs(spells[class]) do
            for id in pairs(IdsOf(key)) do ids[id] = true end
        end
        D.ids = ids
        for i = D.built + 1, C.MAX do
            local row = { unit = "nameplate" .. i }
            local ok, built = pcall(Build, row, host, ids, opts, _G.AuraContainerSortMethod.ExpirationOnly)
            if not ok or not built then
                if row.wrap then row.wrap:Hide() end
                D.failed = "slot"
                S.RetryAura(D, Apply)
                return
            end
            D.rows[i], D.built = row, i
        end
        for _, row in ipairs(D.rows) do row.box:SetEnabled(true) end
        D.failed, D.enabled, D.on, D.auraTries = nil, true, true, 0
    end

    -- SENT captures instant casts before a tab, START also works for a
    -- hard cast if SENT was unavailable. The latter must not replace the
    -- original token. Only a token and its current plate can own a row.
    local function Cast(event, guid, id, name)
        if not (Plain(id) and type(id) == "number" and D.ids[id]) then return end
        local now, found = ns.Now()
        guid = Plain(guid) and type(guid) == "string" and guid ~= "" and guid or nil
        for i = #casts, 1, -1 do
            local cast = casts[i]
            if now - cast.at > 10 then
                table.remove(casts, i)
            elseif cast.guid == guid and cast.id == id then
                found = i
            end
        end
        if event == "UNIT_SPELLCAST_SENT" or event == "UNIT_SPELLCAST_START" then
            if found and event == "UNIT_SPELLCAST_START" then return end
            if found then table.remove(casts, found) end
            if #casts == 6 then table.remove(casts, 1) end
            local unit = Recipient(name)
            local row, plate
            if unit then row, plate = Current(unit) end
            casts[#casts + 1] = { id = id, guid = guid, at = now, change = targetChange,
                row = row, plate = plate, generation = row and row.generation, other = unit ~= "target" }
            return
        end
        local cast = found and table.remove(casts, found)
        if event ~= "UNIT_SPELLCAST_SUCCEEDED" then return end
        D.pendingCast = nil
        if cast and cast.row then
            local row = cast.row
            if row.generation == cast.generation and PlateOf(row.unit) == cast.plate and Enemy(cast.plate, row.unit) then
                Remember(row, cast.plate)
            end
            return
        end
        if cast and (cast.other or cast.change ~= targetChange) then return end
        if not Remember() then D.pendingCast = now; driver:Show() end
    end
    function mod.OnEvent(_, event, unit, arg2, arg3, arg4)
        if not D.on then return end
        if event == "PLAYER_TARGET_CHANGED" then
            targetChange = targetChange + 1
            D.pendingCast = nil
            Layout()
        elseif event == "PLAYER_LEAVING_WORLD" or event == "PLAYER_ENTERING_WORLD" then
            Clear()
        elseif event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
            local row = D.rows[Index(unit)]
            if row then
                row.generation = (row.generation or 0) + 1
                if row.plate then Remove(row) end
            end
            if event == "NAME_PLATE_UNIT_ADDED" and D.pendingCast and ns.Now() <= D.pendingCast + 0.6 then
                Remember()
            end
        elseif Plain(unit) and unit == "player" then
            if event == "UNIT_SPELLCAST_SENT" then Cast(event, arg3, arg4, arg2) else Cast(event, arg2, arg3) end
        end
    end
    mod.OnProfile = Apply
    function mod.OnOptionCombat()
        if not Wanted() then
            D.pending = nil
            if D.on then D.on = false; Clear() end
        elseif D.enabled then
            D.on = true
        else
            D.pending = true
        end
    end
    function mod.OnCombat(_, entering)
        if entering then
            if D.on then Layout() end
        else
            Clear(); Apply()
        end
    end
    function mod.OnOOCSync()
        if D.pending then Apply() end
    end
    function mod.State()
        if not D.Supported() then return false, "class" end
        if Db().multiDot ~= true then return false, "option:multiDot" end
        if not ns.ClassDisplaysOn() then return false, "classDisplays" end
        if not D.on then return false, D.failed or (D.pending and "pending" or "setup") end
        return true
    end
    function mod.Check(_, add)
        if not Wanted() then return end
        local placed = 0
        for _, row in ipairs(recent) do if row.place then placed = placed + 1 end end
        add(("slots=%d/40 other=%d/4 pending=%s first=expiry"):format(D.built, placed, TF(D.pendingCast ~= nil)))
        add("filters=own " .. table.concat(spells[ns.PlayerClass()], ","))
        if D.failed then add("failed=" .. D.failed) end
    end

    function D.Sample(parent, index, name, pct, spell, seconds, total)
        local f = CreateFrame("Frame", nil, parent)
        f:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(index - 1) * STEP)
        f:SetSize(W, H)
        local text, health = Label(f)
        text:SetText(name)
        health:SetFormattedText("%.0f%%", pct)
        local tile, time, line = Face(f)
        S.Picture(tile.icon, spell)
        time:SetText((tostring(seconds):gsub("%.", L.NUMBER_DOT or ".")))
        if seconds < 3 then ns.UI.Tint(time, ns.UI.SIGNAL.amber.text) end
        line:SetValue(seconds / total)
        return f
    end
    function D.SizeSample(parent)
        local keys = spells[ns.PlayerClass()]
        if not keys then return end
        local f = CreateFrame("Frame", nil, parent)
        f:SetSize(W, STEP + H)
        D.Sample(f, 1, L.DOTS_GUARD, 37, keys[1], 2.4, 12)
        D.Sample(f, 2, L.DOTS_ACOLYTE, 72, keys[1], 8, 12)
        function f.Scale() return ns.ElementScale("dotScale") end
        return f
    end
    function anchor.OnUnlock(on)
        if on and not D.sample then
            local keys = spells[ns.PlayerClass()]
            if keys then D.sample = D.Sample(S.AnchorFrame(anchor), 1, L.DOTS_SAMPLE, 63, keys[1], 6, 12) end
        end
        if D.sample then D.sample:SetShown(on) end
    end
    S.Want(mod.events)
end
InstallMultiDot()
