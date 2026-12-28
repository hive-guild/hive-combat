-- Arms.lua: Arms Warrior rotation & stance-dance tile for WoW Forever (Interface 16001).
--
-- Grounded in Forever game data (wowsims/forever a73af71451):
--   * Mortal Strike: 12294..21553 (6 s CD).
--   * Bloodthrill (talent 1289682) triggers Overpower buff 1282733 (5 s): drawn natively via
--     Blizzard's AuraContainer over the card, its head and picture, alongside normal dodge Overpower (7384..11585,
--     5 s CD, plain C_Spell.IsSpellUsable in Battle Stance).
--   * Spearing Strike: 1310222 (15 s CD, Battle Stance, +15 Rage, deals 2x damage against Giants and Dragonkin,
--     wowsims/forever PR #1613 / Hotfix 115073). While it is the card, a native CreatureDisplay (kinds 2 = Dragonkin, 5 = Giant)
--     writes x2 in the picture's corner, also in dungeons where UnitCreatureType("target") is secret.
--   * Tactical Mastery (1310185 / Improved 12295): native UnitPowerPercent("player", Rage, false, curve)
--     step curve flags DUMP RAGE when standing in Berserker Stance above your retained rage cap so you
--     never waste rage before stance-dancing to Battle Stance for Overpower/Spearing Strike.
--   * Execute (5308..20662): C_Spell.IsSpellUsable is plain in combat when target health <= 20%.
--   * Rend (772..11574): native HARMFUL|PLAYER missing-debuff indicator (NO REND), parented to the tile's
--     clip window so it scales cleanly with twistScale. On for a new install: Bloodthrill procs only on a
--     target with the warrior's own Rend (sim/warrior/talents_arms.go, registerBloodthrill).
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L
local CD = ns.CreatureDisplay

local A = {}
ns.Arms = A

local GIANT = 5
local DRAGONKIN = 2   -- CreatureType.dbc, as Hunter.lua
local FORM_BATTLE = { [17] = true }
local FORM_BERSERKER = { [19] = true }
local FORM_DEFENSIVE = { [18] = true }

-- Mortal Strike and Overpower flank the card: the spell to press next is its picture and the word in its head.
-- OVERPOWER, MORTAL and EXECUTE filled yellow (now), SPEAR filled green (Spearing Strike's window open), WAIT hollow slate
-- over Mortal Strike, dim, with its cooldown. NO REND and DUMP RAGE chips under the tile, hollow with an ember edge, the
-- spell's icon, the word 12.
local GOLD = (ns.UI and ns.UI.SIGNAL and ns.UI.SIGNAL.now and ns.UI.SIGNAL.now.line) or { 1.00, 0.81, 0.33 }

local C = {
    TICK = 0.1,
    MS_CD = 6,
    GCD = 1.5,
    IMMUNE_GAP = 0.1,   -- a Rend's cast and the line that calls its target immune
    OP_CD = 5,
    SPEAR_CD = 15,
    W = S.CARD.W,
    H = S.CARD.H,
    -- The chips under the tile (18 high, word 12): wide enough for their word with the icon in the widest of the
    -- addon's fonts (Overpass, unscaled): NO REND 52.8 in 82 - 25, DUMP RAGE 71.0 in 116 - 2 * 21.
    TAG_W = 82,
    TAG_H = S.TILE.TAG_H or 18,
    TAG_SIZE = S.TILE.TAG_SIZE or 12,
    -- x2 in the picture's corner: the room of a count there, wide enough for the word.
    X2_W = 30,
    X2_H = S.TILE.COUNT_H,
}

S.Text({
    ARMS_PAGE = { "Arms", "Waffen" },
    ARMS_SEC = { "Arms & Stance Dance", "Waffen & Haltungswechsel" },
    ARMS_PAGE_SUB = { "Class tile, stance dance and Rend", "Klassenkachel, Haltungswechsel und Verwunden" },
    ARMS_RAGE = { "%d rage", "%d Wut" },
    ARMS_TILE_NAME = { "Arms Tile", "Waffen-Kachel" },
    ARMS_REND_ANCHOR = { "Rend", "Verwunden" },
    ARMS_TILE = { "Arms Tile", "Waffen-Kachel" },
    ARMS_TILE_TIP = {
        "Your next strike: MORTAL, OP for Overpower, EXECUTE or SPEAR, with x2 on giants and dragonkin. Hidden in "
            .. "Defensive Stance.",
        "Dein nächster Schlag: MORTAL, OP für Überwältigen, EXECUTE oder SPEAR, mit x2 bei Riesen und Drachkin. In "
            .. "Verteidigungshaltung ausgeblendet.",
    },
    ARMS_AUTO = { "Auto", "Auto" },
    ARMS_ON = { "On", "An" },
    ARMS_OFF = { "Off", "Aus" },
    ARMS_DANCE = { "Too Much Rage", "Zu viel Wut" },
    ARMS_DANCE_TIP = {
        "DUMP RAGE in Berserker Stance when you'd lose rage by swapping.",
        "DUMP RAGE in Berserkerhaltung, wenn du beim Wechsel Wut verlieren würdest.",
    },
    ARMS_DANCE_AT = { "Rage You Keep", "Wut, die bleibt" },
    ARMS_DANCE_AT_TIP = {
        "What Tactical Mastery saves on a stance swap, usually 10 to 25.",
        "So viel rettet Taktiker beim Haltungswechsel, meist 10 bis 25.",
    },
    ARMS_REND = { "Rend", "Verwunden" },
    ARMS_REND_TIP = {
        "Your Rend timer turns amber in the last 1.5 seconds. NO REND means the bleed is missing, and both "
            .. "disappear at 20% health.",
        "Die Restzeit wird in den letzten 1,5 Sekunden gelb. Fehlt deine Blutung, erscheint NO REND, bei 20 % "
            .. "Zielleben verschwindet beides.",
    },
})

S.WatchKnown("mortalStrike", "overpower", "spearingStrike", "execute", "rend")
S.Watch("mortalStrike", C.MS_CD)
S.Watch("overpower", C.OP_CD)
S.Watch("spearingStrike", C.SPEAR_CD)

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    UNIT_SPELLCAST_SUCCEEDED = true,
    SPELL_UPDATE_COOLDOWN = true,
    UPDATE_SHAPESHIFT_FORM = true,
    PLAYER_TARGET_CHANGED = true,
    UNIT_POWER_FREQUENT = true,
}

local m = S.Module({
    key = "arms",
    classes = { WARRIOR = true },
    tile = true,
    defaults = {
        armsTile = "auto",
        armsDance = true,
        armsDanceRage = 0.25,
        armsRend = true,
    },
    events = EVENTS,
})
A.module = m
S.Want(EVENTS)

local function Db() return ns.db or {} end
---@secret-guard v accessible
local function Num(v) return Plain(v) and type(v) == "number" end
local function TF(v)
    if v == true then return "T" elseif v == false then return "F" end
    return "?"
end

-- ---------------------------------------------------------------------------------------------
-- /hc check's words (a copy of the report tells why the tile showed or not). Words, counts
-- and settings only: no amount, no name, no protected value. The frames whose alpha a native curve sets (DUMP RAGE)
-- are never read back; their gate's last reason stands for them.
-- ---------------------------------------------------------------------------------------------
-- A spell as the tile asks it: ready, cd, nopower, unusable, range, unknown, or "?" where the client did not say.
local function SpellWord(key, noCooldown)
    if key == "mortalStrike" and not S.Has("mortalStrike") then
        return S.Talent("mortalStrike") == nil and "talent?" or "noTalent"
    end
    local known = S.Knows(key)
    if known ~= true then return known == false and "unknown" or "known?" end
    local ready = not noCooldown and S.Ready(key) or nil
    if ready == "cooling" then return "cd" end
    local usable, noPower = S.Usable(key)
    if usable == false then return noPower and "nopower" or "unusable" end
    if S.InRange(key) == false then return "range" end
    if usable == nil then return "usable?" end
    if noCooldown or ready == "ready" then return "ready" end
    return "cd?"
end

-- A frame of the addon's own whose alpha only S.Visible sets: none, hidden, a0 (shown, see-through) or shown.
local function Seen(f)
    if not f then return "none" end
    if not f:IsShown() then return "hidden" end
    local get = f.GetAlpha
    local a = type(get) == "function" and get(f) or nil
    if a == nil then return "shown" end
    if not Plain(a) then return "native" end
    return a > 0 and "shown" or "a0"
end

-- The settings that differ from their defaults, each as key=value.
local function Opts(add, defaults)
    local db, diff = ns.db or {}, {}
    for k, v in pairs(defaults) do
        local now = db[k]
        if now ~= nil and now ~= v then diff[#diff + 1] = k .. "=" .. tostring(now) end
    end
    table.sort(diff)
    if #diff == 0 then add("opts=default") return end
    add("opts:")
    for _, d in ipairs(diff) do add(d) end
end

-- Where a tile's anchor stands (saved units from the screen's middle), and its width.
local function Where(a)
    local db = ns.db or {}
    local x, y = db[a.key .. "X"], db[a.key .. "Y"]
    local moved = x ~= ns.DEFAULTS[a.key .. "X"] or y ~= ns.DEFAULTS[a.key .. "Y"]
    return ("anchor=%s(%s,%s) w=%s%s"):format(moved and "moved" or "default", tostring(x), tostring(y),
        tostring(a.w), a.pending and " pending" or "")
end

-- A decision noted for /hc check only when it changes (S.Note: the last eight, with the time since): no string
-- is made while nothing changes (a tick ten times a second in a fight).
local saidA, saidB = {}, {}
-- Each fight notes its first decisions anew (OnCombat).
local function Unsay() saidA, saidB = {}, {} end
local function Say(slot, a, b)
    if saidA[slot] == a and saidB[slot] == b then return end
    saidA[slot], saidB[slot] = a, b
    S.Note(m, slot .. " " .. tostring(a) .. (b ~= nil and (" " .. tostring(b)) or ""))
end

-- An error in the tick or a handler of its own: kept for /hc check (ns.NoteError where the frame has it).
local errors = 0
local function Fail(err)
    errors = errors + 1
    if not (type(ns.NoteError) == "function" and pcall(ns.NoteError, m.key, err)) then
        S.lastError = m.key .. ": " .. tostring(err)
    end
end

function A.TileOn()
    local db = Db()
    local v = db.armsTile
    if v == "on" then return true end
    if v == "off" then return false end
    return S.Has("mortalStrike") or S.Has("bloodthrill") or (S.Has("spearingStrike") and not S.Has("bloodthirst"))
end
local function TileOn() return ns.ClassDisplaysEnabled() and A.TileOn() end

function m.State()
    local db = Db()
    if not ns.ClassDisplaysEnabled(db) then return false, "option:classDisplays" end
    if db.armsTile == "off" then
        if A.RendOn and A.RendOn() then return true end
        return false, "option:armsTile"
    end
    if db.armsTile == "on" then return true end
    if TileOn() then return true end
    if A.RendOn and A.RendOn() then return true end
    if S.Has("spearingStrike") and S.Has("bloodthirst") then return false, "furyBuild" end
    if S.Talent("mortalStrike") == nil and S.Talent("bloodthrill") == nil and S.Talent("spearingStrike") == nil then
        return nil, "unread:mortalStrike"
    end
    return false, "noTalent:mortalStrike"
end

-- Read current Warrior stance via GetShapeshiftForm / GetShapeshiftFormInfo / GetShapeshiftFormID (Tanks.lua pattern).
local function Stance()
    local get = _G.GetShapeshiftForm
    if type(get) ~= "function" then return nil end
    local okI, index = pcall(get)
    if not (okI and Num(index)) then return nil end
    if index == 0 then return "none" end
    local info = _G.GetShapeshiftFormInfo
    if type(info) == "function" then
        local okF, _, active, _, spellID = pcall(info, index)
        if okF and Plain(active) and active == true and Num(spellID) then
            if S.Is("battleStance", spellID) then return "battle" end
            if S.Is("defensiveStance", spellID) then return "defensive" end
            if S.Is("berserkerStance", spellID) then return "berserker" end
        end
    end
    local formID = _G.GetShapeshiftFormID
    if type(formID) == "function" then
        local okD, id = pcall(formID)
        if okD and Num(id) then
            if FORM_BATTLE[id] then return "battle" end
            if FORM_DEFENSIVE[id] then return "defensive" end
            if FORM_BERSERKER[id] then return "berserker" end
        end
    end
    return nil
end
A.Stance = Stance

local TargetEnemy = S.TargetEnemy

local st = {
    state = "WAIT",
    shown = false,
    btWhy = "none",
    rendWhy = "none",
    rageWhy = "none",
    revision = 0,
}
A.state = st

-- The three stances share a one-second cooldown. Do not send a player
-- straight back to Battle Stance on a dodge during that second.
function A.StanceLocked()
    if not st.stanceAt then return false end
    local elapsed = ns.Now() - st.stanceAt
    return elapsed >= 0 and elapsed < 1
end

-- One decision table, filled anew every look (ticks ten times a second in a fight: no table per tick).
local dec = {}
local function Decide(stance, enemy)
    if enemy == nil then enemy = TargetEnemy() end
    stance = stance or Stance()
    local msKnown = S.Has("mortalStrike")
    local msReady = msKnown and S.Castable("mortalStrike") and S.InRange("mortalStrike") ~= false
    local opKnown = S.Knows("overpower") == true
    local opStatus = opKnown and S.Ready("overpower") or nil
    local opUsable, opNoPower
    local opInRange = false
    if opStatus == "ready" then
        opUsable, opNoPower = S.Usable("overpower")
        opInRange = S.InRange("overpower") ~= false
    end
    local opReady = stance == "battle" and opUsable == true and opInRange
    local spearKnown = S.Knows("spearingStrike") == true
    local spearStatus = spearKnown and S.Ready("spearingStrike") or nil
    local spearUsable, spearNoPower
    local spearInRange = false
    if spearStatus == "ready" then
        spearUsable, spearNoPower = S.Usable("spearingStrike")
        spearInRange = S.InRange("spearingStrike") ~= false
    end
    local spearReady = spearUsable == true and spearInRange

    local d = dec
    -- Both need Battle Stance. In Berserker Stance the client calls them unusable, so the target's dodge (Plates.lua
    -- pairs it) and Spearing Strike's own cooldown speak for them. Not in the Execute phase: the sim's Arms does not
    -- change its stance there ("Battle Stance: Swap Ready"), nor for Spearing Strike with Mortal Strike about to be ready.
    local execUsable, execNoPower = S.Usable("execute")
    local execReady = S.Knows("execute") == true and execUsable == true and S.InRange("execute") ~= false
    -- An Execute spends the rage, the phase goes on: kept for this target until Execute is refused for more than rage.
    if execUsable == true then st.execPhase = true
    elseif execUsable == false and execNoPower ~= true then st.execPhase = nil end
    local dance = stance == "berserker" and not A.StanceLocked() and not execReady and not st.execPhase
    local canSwap = dance and opStatus == "ready" and opNoPower ~= true and opInRange
    local opDance = canSwap
        and ns.Plates ~= nil and ns.Plates.OverpowerWindow ~= nil and ns.Plates.OverpowerWindow() == true
    local spearDance = dance and spearStatus == "ready" and not spearReady
        and spearUsable == false and spearNoPower ~= true and spearInRange
    d.state, d.palette, d.why = "WAIT", "wait", "none ready"
    -- Waiting: Mortal Strike, or the first of the others that is learned.
    d.spell = (msKnown or not (spearKnown or opKnown)) and "mortalStrike" or spearKnown and "spearingStrike" or "overpower"
    -- Keep the next strike underneath both native overlays. Rage never enters the decision table.
    d.msReady, d.opReady, d.spearReady = msReady, opReady, spearReady
    d.opDance = enemy ~= false and opDance
    d.spearDance = false
    d.btSwap = canSwap
    d.btBattle = stance == "battle" and opStatus == "ready" and opNoPower ~= true and opInRange
    -- Forever's Arms order at 60 (wowsims/forever PR #1629, ui/specs/warrior/dps/apls/arms.apl.json: Overpower 15-16,
    -- Mortal Strike 20, Execute 21, Spearing Strike 25): in Execute phase (<= 20% HP) Execute comes ahead of
    -- Spearing Strike; right after spending rage on Execute (< 15 rage), free +15-rage Spearing Strike lights up.
    -- (Slam in the Execute phase, PR #1761, is left out like Slam everywhere: a plain cooldown button.)
    if enemy == false then
        d.why = "noEnemy"
    elseif opReady then
        d.state, d.palette, d.spell, d.why = "OVERPOWER", "twist", "overpower", "op:ready"
    elseif msReady then
        d.state, d.palette, d.spell, d.why = "MORTAL", "twist", "mortalStrike", "ms:ready"
    elseif execReady then
        d.state, d.palette, d.spell, d.why = "EXECUTE", "twist", "execute", "exec:usable"
    elseif spearReady then
        d.state, d.palette, d.spell, d.why = "SPEAR", "twist", "spearingStrike", "spear:ready"
    elseif spearDance and (not msKnown or (S.CooldownLeft("mortalStrike") or 0) >= C.GCD) then
        d.spearDance, d.why = true, "spear:dance"
    end
    return d
end
A.Decide = Decide

-- ---------------------------------------------------------------------------------------------
-- The step is evaluated by the client. A failed curve leaves the underlying strike visible.
local swapCurves = {}
function A.SwapAlpha(frame, cap, costsFive)
    local util, get = _G.C_CurveUtil, _G.UnitPowerPercent
    local step = _G.Enum and _G.Enum.LuaCurveType and _G.Enum.LuaCurveType.Step
    if swapCurves.util ~= util then swapCurves = { util = util } end
    local key = costsFive and cap or -cap
    if util and step and type(get) == "function" then
        local cv = swapCurves[key]
        if not cv then
            local ok, curve = pcall(function()
                local c = util.CreateCurve()
                c:SetType(step)
                c:AddPoint(0, costsFive and 0 or 1)
                if costsFive then c:AddPoint(0.05, 1) end
                c:AddPoint(cap + 0.005, 0)
                c:AddPoint(1, 0)
                return c
            end)
            if ok then cv, swapCurves[key] = curve, curve end
        end
        if cv then
            local power = _G.Enum.PowerType and _G.Enum.PowerType.Rage or 1
            local ok, value = pcall(get, "player", power, false, cv)
            if ok and (not Plain(value) or type(value) == "number") and pcall(frame.SetAlpha, frame, value) then return true end
        end
    end
    frame:SetAlpha(0)
    return false
end

function A.SwapHead(parent, word, spell, level)
    local face = S.Head(parent, S.Kit().PLAQUES.twist, word, "picture")
    face:SetFrameLevel(parent:GetFrameLevel() + level)
    face:SetAlpha(0)
    return face, S.HeadPicture(face, spell)
end

-- One proc glow per card. A lit base or SPEAR already frames the whole picture.
function A.SwapLights(t, spear, op)
    local kind, color = S.GlowKind(), S.GlowColor()
    local spKind = spear and kind or "none"
    -- Fury can show OP below 20% even when health hides SPEAR. Split the two glows
    -- at five rage so OP never needs to borrow a hidden glow or light twice.
    local split = rawget(t, "spearGlowGate")
    if split then
        if spear and op and kind == "proc" then A.SwapAlpha(split, 0.04, false)
        else split:SetAlpha(1) end
    end
    local opKind = op and (not spear or split) and kind or "none"
    if t.swapGlowKind ~= spKind or t.swapGlowColor ~= color then t.swapGlow(spKind, color) end
    if t.opGlowKind ~= opKind or t.swapGlowColor ~= color then t.opGlow(opKind, color) end
    t.swapGlowKind, t.opGlowKind, t.swapGlowColor = spKind, opKind, color
end

-- Native Tactical Mastery Rage curve: alpha 1 when Rage > retained cap in Berserker Stance.
-- ---------------------------------------------------------------------------------------------
local rageCurve, rageShare
local function RageCurve(share)
    if rageCurve and rageShare == share then return rageCurve end
    local util = _G.C_CurveUtil
    local step = _G.Enum and _G.Enum.LuaCurveType and _G.Enum.LuaCurveType.Step
    if not (util and type(util.CreateCurve) == "function" and step) then return nil, "no C_CurveUtil" end
    local ok, cv = pcall(function()
        local c = util.CreateCurve()
        c:SetType(step)
        -- Trigger strictly ABOVE the retained rage cap (so sitting at exact 25 rage stays quiet).
        c:AddPoint(0, 0)
        c:AddPoint(share, 0)
        c:AddPoint(math.min(1, share + 0.005), 1)
        c:AddPoint(1, 1)
        return c
    end)
    if not ok then return nil, "curve refused" end
    rageCurve, rageShare = cv, share
    return cv
end

local function ApplyRageGate(t, stance)
    if not (t and t.dumpWrap) then return end
    local db = Db()
    local share = tonumber(db.armsDanceRage) or 0.25
    -- The stance read once (every rage change asks here in a fight).
    local berserker = S.inCombat and (stance or Stance()) == "berserker"
    if db.armsDance == false or share <= 0 or not berserker then
        if t._dumpZero ~= true then t.dumpWrap:SetAlpha(0); t._dumpZero = true end
        st.rageWhy = not S.inCombat and "ooc" or (not berserker and "stance" or "off")
        if S.inCombat then Say("rage", st.rageWhy) end
        return
    end
    local get = _G.UnitPowerPercent
    local cv, why = RageCurve(share)
    if type(get) ~= "function" then why = "no UnitPowerPercent" end
    if why then
        if t._dumpZero ~= true then t.dumpWrap:SetAlpha(0); t._dumpZero = true end
        st.rageWhy = why; Say("rage", why); return
    end
    local power = _G.Enum and _G.Enum.PowerType and _G.Enum.PowerType.Rage or 1
    local okVal, val = pcall(get, "player", power, false, cv)
    if not okVal then
        if t._dumpZero ~= true then t.dumpWrap:SetAlpha(0); t._dumpZero = true end
        st.rageWhy = "power refused"; Say("rage", st.rageWhy); return
    end
    local okSet = pcall(t.dumpWrap.SetAlpha, t.dumpWrap, val)
    if not okSet then
        if t._dumpZero ~= true then t.dumpWrap:SetAlpha(0); t._dumpZero = true end
        st.rageWhy = "alpha refused"; Say("rage", st.rageWhy); return
    end
    t._dumpZero = false
    st.rageWhy = "on"
    Say("rage", "on(native)")
end

-- ---------------------------------------------------------------------------------------------
-- Native Bloodthrill (1282733) OVERPOWER overlay & optional NO REND missing-debuff indicator.
-- ---------------------------------------------------------------------------------------------
local function AttachBloodthrill(t)
    if t.btBuilt or t.btFailed then return end
    if S.Locked() then t.btPending = true; return end
    t.btPending = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t.btFailed, st.btWhy = true, whyA; return end
    local K = S.Kit()
    local ids = {}
    for _, id in ipairs(S.RANKS.bloodthrillBuff) do ids[id] = true end
    local half
    local ok, err = pcall(function()
        local wrap = CreateFrame("Frame", nil, t.swapLayer)
        half = wrap
        S.PlacePlaque(wrap, t.parent)
        wrap:SetSize(C.W, S.CARD.HEAD)
        wrap:SetFrameLevel(t.parent:GetFrameLevel() + 20)
        wrap:Show()
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetSize(1, 1)
        box:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraGroup("Bloodthrill", "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                local face = CreateFrame("Frame", nil, b, "DisableUntrustedLayoutScriptsTemplate")
                face:SetAllPoints(wrap)
                face:SetFrameLevel(wrap:GetFrameLevel() + 1)
                S.HeadFill(face, K.PLAQUES.twist, "OVERPOWER", "picture")
                S.HeadPicture(face, "overpower")
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        t.btWrap, t.btBox = wrap, box
    end)
    if not ok then
        t.btFailed, st.btWhy = true, tostring(err):sub(1, 32)
        if half then half:Hide() end
        S.RetryField(t, "bt", function()
            AttachBloodthrill(t)
            if t.btWrap then S.Visible(t.btWrap, false) end
        end)
        return
    end
    t.btBuilt, st.btWhy = true, "built"
end

-- Shared Warrior NO REND reminder: on by default for Arms (armsRend = true, required for Bloodthrill);
-- off by default for Fury (furyRend = false) and Protection (warriorRend = false) so each spec shares one anchor.
local function RendWant(stance)
    local db = Db()
    if not ns.ClassDisplaysEnabled(db) then return false, "classDisplays" end
    local armsOn = A.TileOn()
    if stance == "defensive" then
        if db.warriorRend == true then return true, "prot" end
        if not armsOn and db.furyRend == true then
            if S.Has("defiance") == true then return true, "furyProt" end
            return false, "stance:defensive"
        end
        if armsOn and db.armsRend == true then return false, "tileHidden" end
        return false, "option"
    end
    if armsOn then
        if db.armsRend == true then return true, "arms" end
        return false, "option"
    end
    if db.furyRend == true then return true, "fury" end
    return false, "option"
end
A.RendWant = RendWant

local function RendOn()
    local db = Db()
    if not ns.ClassDisplaysEnabled(db) then return false end
    if A.TileOn() then
        return db.armsRend == true or db.warriorRend == true
    end
    return db.furyRend == true or db.warriorRend == true
end
A.RendOn = RendOn

local Update -- forward declaration for chip callbacks
local rendChip
local function RelayoutArms()
    if S.Locked() then return end
    local t = A._tile
    if not (t and t.Lay and t.anchor) then return end
    local _, up = S.GlowRoom(C.W, C.H)
    local wantDrop = S.ChipClearDrop(t.anchor, 102, up, "WARRIOR")
    if t.dumpDrop ~= wantDrop or t.layKind ~= S.GlowKind() then t.Lay() end
end
rendChip = S.ChipAnchor({
    key = "armsRend", label = L.ARMS_REND_ANCHOR, class = "WARRIOR", ownerKey = "armsTile", module = m,
    x = 0, y = S.CHIP_Y, w = C.TAG_W, h = C.TAG_H, fixedW = true,
    word = "NO REND", decor = "rend",
    group = "Rend", unit = "target", filter = "HARMFUL|PLAYER", ranks = "rend",
    hpWrap = true,
    enabled = RendOn,
    onMove = RelayoutArms,
    onUnlock = function(on)
        if on or rendChip.frame then Update() end
    end,
})
A.rend, A.rendAnchor = rendChip, rendChip.anchor

-- ---------------------------------------------------------------------------------------------
-- Spearing Strike's x2 on giants and dragonkin, on this card and on Fury's (Fury.lua): where a count stands in a picture, in
-- the game's own cell. The creature type is handed to the game unread (in a dungeon it is protected).
-- ---------------------------------------------------------------------------------------------
function A.GiantView(picture)
    if not (CD and CD.Create) then return nil end
    local view = CD.Create(picture, { DRAGONKIN, GIANT }, function(cell)
        cell.text = cell:CreateFontString(nil, "OVERLAY")
        S.CardCount(cell)
        cell.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        cell.text:SetText("x2")
        cell:Show()
    end)
    if view then
        view.frame:SetPoint("BOTTOMRIGHT", picture, "BOTTOMRIGHT", 0, S.CardFoot(picture))
        view.frame:SetFrameLevel(picture:GetFrameLevel() + 4)
    end
    return view
end
-- spear: SPEAR is the card; revision: a new target. Returns what was done, a word for /hc check, never the type.
function A.DrawGiant(view, spear, enemy, revision)
    if not (S.inCombat and spear and enemy == true) then
        CD.Hide(view)
        return not S.inCombat and "ooc" or (not spear and "noSpear" or "noTarget")
    end
    if view.fed and view.revision == revision then return "native" end
    local fn = _G.UnitCreatureType
    if type(fn) ~= "function" then CD.Hide(view); return "noApi" end
    local ok, _, numType = pcall(fn, "target")
    if ok and numType ~= nil then
        CD.Draw(view, numType, C.X2_W, C.X2_H, revision)
        return "native"
    end
    CD.Hide(view)
    return "unread"
end

-- ---------------------------------------------------------------------------------------------
-- Tile construction (shared Row geometry with Twist.lua / Enhancement.lua / Mage.lua).
-- ---------------------------------------------------------------------------------------------
-- Before Mortal Strike is learned, Spearing Strike has its place. Move the
-- native stance cue and its opposite edge together when talents change.
local function PlaceSpear(t)
    if not S.CARD.ROW or t.isSample or S.Locked() then return end
    local left = not S.Has("mortalStrike") and S.Knows("spearingStrike") == true
    if left == (t.spearLeft == true) then return end
    t.spearLeft = left
    local pair = t.card.hpPair
    pair.own.spearingStrike = left
    pair.keep = left and "spearingStrike" or "mortalStrike"
    t.main.hpSpell = nil
    local at = t.spearWrap.hpPictureAt
    local x = (S.CARD.MID_W + S.CARD.PIC) / 2 * (left and -1 or 1)
    at:ClearAllPoints()
    at:SetPoint("CENTER", t.spearWrap, "CENTER", x, 0)
    at.hpOther:ClearAllPoints()
    at.hpOther:SetPoint("CENTER", t.spearWrap, "CENTER", -x, 0)
    if t.giantView then
        local picture = left and t.main or t.card.hpMate
        t.giantView.frame:ClearAllPoints()
        t.giantView.frame:SetPoint("BOTTOMRIGHT", picture, "BOTTOMRIGHT", 0, S.CardFoot(picture))
    end
end

local function BuildTile(parent, isSample)
    local K = S.Kit()
    if not K then return nil end
    local t = { parent = parent, isSample = isSample }
    S.CardOnly(t, { own = { mortalStrike = true }, keep = "mortalStrike", mate = "overpower" })
    S.CardSides(t, "mortalStrike", "overpower")

    t.plates = {}
    for _, kind in ipairs({ "wait", "twist", "swing", "warn" }) do
        local plate, text = S.Head(parent, K.PLAQUES[kind], "")
        plate:SetFrameLevel(parent:GetFrameLevel() + 6)
        plate:Hide()
        t.plates[kind] = { plate = plate, text = text }
    end

    if not isSample then
        t.swapLayer = CreateFrame("Frame", nil, parent)
        t.swapLayer:SetAllPoints(parent)
        t.opWrap = A.SwapHead(t.swapLayer, "OVERPOWER", "overpower", 20)
        t.opGlow = select(2, S.CardGlow(t.opWrap, nil, t.main))
        local wrap, picture = A.SwapHead(t.swapLayer, "SPEAR", "spearingStrike", 10)
        t.spearWrap, t.swapGiant = wrap, A.GiantView(picture)
        t.swapGlow = select(2, S.CardGlow(wrap, nil, t.main))
        t.giantView = A.GiantView(S.CARD.ROW and t.card.hpMate or t.main)
        if t.giantView then st.giantWhy = "built" end
        PlaceSpear(t)
    end

    -- Native DUMP RAGE band below the tile (driven by UnitPowerPercent Rage step curve in Berserker Stance).
    local dumpWrap = CreateFrame("Frame", nil, parent)
    dumpWrap:SetSize(116, C.TAG_H)
    dumpWrap:SetPoint("TOP", parent, "BOTTOM", 0, -8)
    dumpWrap:SetFrameLevel(parent:GetFrameLevel() + 8)
    K.PlaqueFill(dumpWrap, K.PLAQUES.warn)
    local dumpWord = K.PlaqueText(dumpWrap, "DUMP RAGE", K.PLAQUES.warn, C.TAG_SIZE)
    dumpWord:SetPoint("CENTER", K.TEXT_NUDGE, K.TEXT_DROP)
    S.DecoratePlaque(dumpWrap, dumpWord, "battleStance", true)
    if isSample then dumpWrap:Hide() else dumpWrap:Show(); dumpWrap:SetAlpha(0) end
    t.dumpWrap = dumpWrap

    -- The tile's size and its neighbours follow the highlight's kind (S.GlowRoom). The tile holds the game's aura
    -- containers: laid out of a fight only (Paint asks; a frame anchored to a container may be protected in one).
    function t.Lay()
        local w, up = S.CardLay(t)
        if t.dumpWrap and not isSample then
            local drop = t.anchor and S.ChipClearDrop(t.anchor, 102, up, "WARRIOR") or t.belowGap
            t.dumpDrop = drop
            t.dumpWrap:ClearAllPoints()
            t.dumpWrap:SetPoint("TOP", parent, "BOTTOM", 0, -drop)
        end
        return w
    end
    t.Lay()

    if not isSample then
        AttachBloodthrill(t)
    end
    return t
end
A.BuildTile = BuildTile

-- Only a landed Rend starts a bleed. Let the client's target button keep
-- the time and decide when the picture is there, also after a target swap.
-- Arms can plan the refresh in the last global. Fury and Protection wait
-- until the bleed has actually fallen off.
local clocks, clockRetries = {}, {}
A.rendClocks = clocks
local function PrepareRendClock(key)
    local a = S.anchors[key]
    local db = Db()
    if not a or not a.enabled or not a.enabled() or not RendOn() then return end
    if key == "armsTile" and not db.armsRend or key == "furyTile" and (TileOn() or not db.furyRend)
        or key == "warriorTankTile" and not db.warriorRend then return end
    if not S.AurasClosed() and S.EnsureAuraContainer() then
        local host = S.AnchorFrame(a)
        if clocks[key] then S.PlaceAuraSide(clocks[key], host); return end
        local clockOptions = key == "armsTile" and S.AuraClockOptions(1.501) or S.AuraClockOptions()
        clocks[key] = S.AuraSide(host, "Rend", "rend", "rend", true, clockOptions)
        if clocks[key] then clockRetries[key] = nil; return end
    end
    clockRetries[key] = clockRetries[key] or {}
    S.RetryAura(clockRetries[key], function() PrepareRendClock(key) end)
end

local function RendClock(source, active)
    local key = source == "arms" and "armsTile" or source == "prot" and "warriorTankTile"
        or (source == "fury" or source == "furyProt") and "furyTile"
    local clock = active and clocks[key] and S.anchors[key].enabled() and clocks[key] or nil
    if st.clock ~= clock then
        if st.clock then st.clock:SetAlpha(0) end
        st.clock = clock
        if clock then pcall(clock.box.UpdateAllAuras, clock.box) end
    end
    return clock
end

local function RefreshRend()
    rendChip.RefreshTarget()
    if st.clock then pcall(st.clock.box.UpdateAllAuras, st.clock.box) end
end

-- Native target-HP step curve for NO REND: hidden at <= 20% HP (Execute phase), visible above 20% HP,
-- completely independent of current Rage (no flicker right after casting Execute).
local rendHpCurve, rendHpUtil
local function RendHpCurve()
    local util = _G.C_CurveUtil
    local step = _G.Enum and _G.Enum.LuaCurveType and _G.Enum.LuaCurveType.Step
    if not (util and type(util.CreateCurve) == "function" and step) then return nil end
    if rendHpCurve and rendHpUtil == util then return rendHpCurve end
    local ok, cv = pcall(function()
        local c = util.CreateCurve()
        c:SetType(step)
        c:AddPoint(0, 0)
        c:AddPoint(0.20, 0)
        c:AddPoint(0.201, 1)
        c:AddPoint(1, 1)
        return c
    end)
    if not ok or not cv then return nil end
    rendHpCurve, rendHpUtil = cv, util
    return cv
end

-- A new target can already be in Execute range before we have the rage to use it.
-- The parent takes health, the child takes rage. Neither alpha is read back.
function A.SwapHealth(layer, outsideExecute)
    if outsideExecute then
        local get, cv = _G.UnitHealthPercent, RendHpCurve()
        if type(get) == "function" and cv then
            local ok, value = pcall(get, "target", false, cv)
            if ok and (not Plain(value) or type(value) == "number") and pcall(layer.SetAlpha, layer, value) then return end
            layer:SetAlpha(0)
            return
        end
    end
    layer:SetAlpha(1)
end

local function ApplyRendHpGate(armed, clock)
    local hpWrap = rendChip and rendChip.hpWrap
    if not hpWrap then return end
    if not armed then
        S.Visible(hpWrap, false)
        st.rendHpWhy = "hidden"
        return
    end
    local get = _G.UnitHealthPercent
    local cv = RendHpCurve()
    if type(get) ~= "function" or not cv then
        -- Fallback when native UnitHealthPercent/C_CurveUtil is absent: stay visible unless Execute is usable.
        local exec = S.Usable("execute") == true
        S.Visible(hpWrap, not exec)
        if clock then S.Visible(clock, not exec) end
        st.rendHpWhy = exec and "exec" or "noApi"
        return
    end
    local ok, val = pcall(get, "target", false, cv)
    if not ok or (Plain(val) and type(val) ~= "number") then
        hpWrap:SetAlpha(1)
        if clock then clock:SetAlpha(1) end
        st.rendHpWhy = "refused"
        return
    end
    local okSet = pcall(hpWrap.SetAlpha, hpWrap, val)
    if clock and not pcall(clock.SetAlpha, clock, val) then clock:SetAlpha(0) end
    if not okSet then hpWrap:SetAlpha(1); st.rendHpWhy = "alphaRefused"; return end
    st.rendHpWhy = "hpCurve"
end

local function Paint(t, d, enemy)
    local K = S.Kit()
    local kind = d.palette or "wait"
    if t.kind ~= kind then
        for k, p in pairs(t.plates) do p.plate:SetShown(k == kind) end
        t.kind = kind
        t.word = nil
    end
    if t.word ~= d.state or t.wordSpell ~= d.spell then
        local p = t.plates[kind]
        p.text.hpFull = nil
        p.text:SetText(S.HeadWord(d.state, d.spell))
        if K and K.FitPlaque then K.FitPlaque(p.text) end
        t.word, t.wordSpell = d.state, d.spell
    end
    local runClocks = S.inCombat and not t.isSample
    S.CardSpell(t.main, d.spell, runClocks and d.spell ~= "execute")
    local spear = runClocks and not S.Has("mortalStrike") and S.Knows("spearingStrike") == true
    S.SideSpells(t, spear and "spearingStrike" or "mortalStrike", "overpower", runClocks, runClocks)
    if t.flankL then
        S.Lit(t.flankL, not runClocks or d.msReady or (spear and d.spearReady))
        S.Lit(t.flankR, d.opReady or d.opDance)
    end
    local due = kind ~= "wait"
    S.Lit(t.main, due)
    local live = S.inCombat and enemy ~= false
    st.opWhy = "off"
    if t.opWrap then
        local swap = live and d.spearDance
        A.SwapHealth(t.swapLayer, swap or (live and d.btSwap))
        t.spearWrap:SetAlpha(swap and 1 or 0)
        A.SwapLights(t, swap, live and d.opDance and not due)
        if t.swapGiant then st.swapGiant = A.DrawGiant(t.swapGiant, swap, enemy, st.revision) end
        if live and d.opDance then
            st.opWhy = A.SwapAlpha(t.opWrap, 0.30, true) and "rage5-30" or "noCurve"
        else
            t.opWrap:SetAlpha(0)
        end
    end
    if t.btWrap then
        if live and d.btSwap then
            st.btGate = A.SwapAlpha(t.btWrap, 0.30, true) and "rage5-30" or "noCurve"
        else
            local battle = live and d.btBattle
            t.btWrap:SetAlpha(battle and 1 or 0)
            st.btGate = battle and "battle" or "off"
        end
    end
    local glowKind, color = S.GlowKind(), S.GlowColor()
    -- Laid anew only where the highlight's kind changed, and out of a fight: the tile holds the game's containers.
    if t.Lay and t.layKind ~= glowKind and not S.Locked() then
        local w = t.Lay()
        if t.anchor then t.anchor.w = w end
    end
    -- The overlay covers the picture but not a proc animation outside it.
    if S.CARD.ROW and glowKind == "proc" and (d.spell == "mortalStrike" or (spear and d.spell == "spearingStrike"))
        and (d.opDance or (t.btWrap and (d.btSwap or d.btBattle) and S.Has("bloodthrill"))) then
        glowKind = "corners"
    end
    if t.glowDue ~= due or t.glowKind ~= glowKind or t.glowColor ~= color then
        t.main.glow(due and glowKind or "none", color)
        t.glowDue, t.glowKind, t.glowColor = due, glowKind, color
    end
    if t.giantView then
        local showingSpear = d.state == "SPEAR"
        if showingSpear and enemy == nil then enemy = TargetEnemy() end
        st.giantDraw = A.DrawGiant(t.giantView, showingSpear, enemy, st.revision)
    end
end
A.Paint = Paint

-- Positioned at -190 (warriorTankTile is -170 in Defensive Stance; furyTile is -245).
local anchor = S.Anchor("armsTile", L.ARMS_TILE_NAME, 0, -190, C.W, C.H)
anchor.module = m
anchor.enabled = TileOn
anchor.OnMove = RelayoutArms
-- Automatic independent chips sit above this stack. Only attached rows
-- reserve space below it, without asking the stack for its own position.
local function RowDepth(class)
    local db = Db()
    local danceOn = db.armsDance ~= false and (tonumber(db.armsDanceRage) or 0.25) > 0
    local _, up = S.GlowRoom(C.W, C.H)
    local reach = S.ChipBottomExtra(anchor, class)
    if danceOn then
        local danceReach = S.ChipClearDrop(anchor, 102, up, class) + C.TAG_H
        if danceReach > reach then reach = danceReach end
    end
    return reach
end
anchor.bottomExtra = function() return RowDepth("WARRIOR") end
anchor.attachedDepth = RowDepth
A.anchor = anchor

local tile, unlocked

local function Tile()
    if tile then return tile end
    if not (S.Active(m) and TileOn()) then return nil end
    if S.Locked() then return nil end
    local f = S.AnchorFrame(anchor)
    S.Visible(f, false)   -- unseen until it is built: a build that breaks off leaves no black field
    tile = BuildTile(f, false)
    if tile then
        A._tile = tile
        tile.frame = f
        tile.anchor = anchor
        tile.Lay()
        anchor.w = tile.width
        S.Visible(f, false)
    end
    return tile
end
A.Tile = Tile

-- The target cannot bleed: the own Rend was answered with an immune line (m.OnLine). NO REND rests until
-- the target changes. The cast and its line come in either order.
function A.RendAnswer(kind, now)
    if kind == "target" then
        st.rendImmune, st.rendCastAt, st.immuneAt, st.execPhase = nil, nil, nil, nil
        return
    end
    if kind == "cast" then st.rendCastAt = now else st.immuneAt = now end
    if st.rendCastAt and st.immuneAt and math.abs(st.rendCastAt - st.immuneAt) <= C.IMMUNE_GAP then
        st.rendImmune = true
    end
end

-- Event types only, no text and no amount; works beside any setting of the cards and of the nameplates.
m.linesIndependent = true
m.lines = RendOn
function m.OnLine(_, now, event)
    if event == "SPELL_MISSED_IMMUNE" and S.inCombat then A.RendAnswer("immune", now) end
end

local function UpdateRend(on, stance, preEnemy)
    local rendAny = RendOn()
    local wantNow, src = RendWant(stance)
    if rendAny and st.rendTargetPending then
        st.rendTargetPending = nil
        RefreshRend()
    end
    local enemy
    if wantNow and S.inCombat then
        enemy = preEnemy
        if enemy == nil then enemy = TargetEnemy() end
    end
    local liveReady = wantNow and enemy == true and not st.rendImmune
    local showLive, winShown = rendChip.Apply(rendAny, liveReady)
    ApplyRendHpGate(showLive, RendClock(src, showLive))
    st.rendWhy = rendChip.why
    st.rendSrc = src
    local reason
    if showLive then
        reason = st.rendHpWhy == "exec" and "exec" or "armed"
    elseif not wantNow then
        if src == "tileHidden" then reason = "tileHidden"
        elseif src == "stance:defensive" then reason = "stance:defensive"
        elseif src == "classDisplays" then reason = "classDisplays"
        elseif not on and Db().armsRend == true and Db().furyRend ~= true and Db().warriorRend ~= true then
            reason = "tileOff"
        else reason = "option" end
    elseif not S.inCombat then
        reason = "ooc"
    elseif st.rendImmune then
        reason = "immune"
    elseif rendChip.win == nil then
        reason = rendChip.pending and "fight" or (rendChip.failed and "failed" or "unbuilt")
    elseif not winShown then
        reason = "fight"
    else
        reason = "noTarget"
    end
    st.rendShow = reason
    rendChip.armWhy = reason
    if S.inCombat and (on or rendAny or rendChip.built) then Say("rend", reason) end
end

local function Sweeps()
    if tile then S.CardSpell(tile.main) end
end

local SAMPLE = { state = "MORTAL", palette = "twist", spell = "mortalStrike" }

Update = function()
    if not S.Active(m) then return end
    local on = TileOn()
    local stance = Stance()
    local t = tile or (on and Tile()) or nil
    local enemy
    if S.inCombat and (t or RendOn()) then enemy = TargetEnemy() end
    if t then
        local show = on and S.inCombat and stance ~= "defensive"
        st.shown = show
        -- Why the tile shows or not, as a word (no string made per tick: constants only).
        st.tileWhy = not ns.ClassDisplaysEnabled() and "classDisplays" or not on and (Db().armsTile == "off" and "option" or "noTalent")
            or (not S.inCombat and (unlocked and "unlocked" or "ooc"))
            or (stance == "defensive" and "stance:defensive") or "shown"
        if S.inCombat then Say("tile", st.tileWhy) end
        if show then
            if st.sweepsPending then Sweeps(); st.sweepsPending = nil end
            local d = Decide(stance, enemy)
            st.state, st.why = d.state, d.why
            Say("rec", d.state, d.why)
            Paint(t, d, enemy)
            ApplyRageGate(t, stance)
            S.Visible(t.frame, true)
        elseif unlocked and on then
            Paint(t, SAMPLE, enemy)
            if t.btWrap then S.Visible(t.btWrap, false) end
            if t.dumpWrap then t.dumpWrap:SetAlpha(0); t._dumpZero = true end
            S.Visible(t.frame, true)
        else
            S.Visible(t.frame, false)
            if t.btWrap then S.Visible(t.btWrap, false) end
            if t.dumpWrap and t._dumpZero ~= true then t.dumpWrap:SetAlpha(0); t._dumpZero = true end
            if t.giantView and CD then CD.Hide(t.giantView) end
        end
        if not S.Locked() and t.Lay then
            local _, up = S.GlowRoom(C.W, C.H)
            local dropChanged = t.anchor and t.dumpDrop ~= S.ChipClearDrop(t.anchor, 102, up, "WARRIOR")
            if t.layKind ~= S.GlowKind() or dropChanged then
                local w = t.Lay()
                if t.anchor then t.anchor.w = w end
            end
        end
    else
        st.shown = false
    end
    UpdateRend(on, stance, enemy)
end
A.Update = Update

anchor.OnUnlock = function(on)
    unlocked = on == true
    if not S.inCombat then
        local ok, err = pcall(Update)
        if not ok then Fail(err) end
    end
end

-- The tick runs in a fight only, and only for a warrior: OnCombat shows it (S.Active modules only), the fight's end
-- hides it (else every class runs this OnUpdate every frame, in and out of combat).
local driver = CreateFrame("Frame")
driver:Hide()
A.driver = driver
local acc = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc < 0.2 then return end
    acc = 0
    if not (ns.db and S.Active(m) and S.inCombat) then driver:Hide(); return end
    local on = TileOn() or RendOn()
    local ok, err = pcall(Update)
    if not ok then Fail(err) end
    if not on then driver:Hide() end
end)
local function Drive(on) if on and (TileOn() or RendOn()) then driver:Show() else driver:Hide() end end
function m.OnOptionCombat()
    Drive(S.inCombat)
    local ok, err = pcall(Update)
    if not ok then Fail(err) end
end

function m.WantsEvent(_, event)
    if event == "PLAYER_ENTERING_WORLD" then return true end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then return ns.ClassDisplaysEnabled() end
    if event == "UNIT_POWER_FREQUENT" then
        return A.TileOn() and Db().armsDance ~= false
    end
    return A.TileOn() or RendOn()
end

function m.OnEvent(_, event, a1, a2, a3, a4)
    if not ns.ClassDisplaysEnabled() then
        if event == "PLAYER_TARGET_CHANGED" then
            A.RendAnswer("target")
            st.revision = st.revision + 1
            st.rendTargetPending = true
        elseif event == "SPELL_UPDATE_COOLDOWN" then
            st.sweepsPending = true
        end
        return
    end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not (Plain(a1) and a1 == "player" and Num(a3)) then return end
        local id = a3
        if S.Is("battleStance", id) or S.Is("defensiveStance", id) or S.Is("berserkerStance", id) then
            st.stanceAt = ns.Now()
        elseif S.Is("mortalStrike", id) then S.Cast("mortalStrike"); Sweeps()
        elseif S.Is("overpower", id) then S.Cast("overpower"); Sweeps()
        elseif S.Is("rend", id) then A.RendAnswer("cast", ns.Now())
        elseif S.Is("spearingStrike", id) then S.Cast("spearingStrike"); Sweeps()
        end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        if A.TileOn() then
            S.CooldownEvent(a1, a2, a3, a4)
            Sweeps()
        end
    elseif event == "UNIT_POWER_FREQUENT" then
        -- Every rage change in a fight: only while the tile shows (hidden in Defensive Stance or switched off).
        if S.inCombat and tile and st.shown then ApplyRageGate(tile) end
    elseif event == "UPDATE_SHAPESHIFT_FORM" then
        if S.inCombat then Update() end
    elseif event == "PLAYER_TARGET_CHANGED" then
        A.RendAnswer("target")
        st.revision = st.revision + 1
        if RendOn() then RefreshRend() end
        if S.inCombat then Update() end
    elseif event == "PLAYER_ENTERING_WORLD" then
        Drive(S.inCombat)
        Tile()
        Update()
    end
end

function m.OnCombat(_, entering)
    if entering then Unsay() end
    Drive(entering)
    if entering then
        st.revision = st.revision + 1
        if RendOn() then RefreshRend() end
        Update()
        return
    end
    st.execPhase = nil
    if tile and tile.btPending then AttachBloodthrill(tile) end
    Update()
end

function m.OnProfile()
    if not S.Active(m) then return end
    local t = Tile()
    if RendOn() then
        PrepareRendClock(TileOn() and "armsTile" or "furyTile")
        PrepareRendClock("warriorTankTile")
    end
    if t then
        if t.btPending then AttachBloodthrill(t) end
        PlaceSpear(t)
        -- A rank learned or a picture the client had not loaded yet.
        t.main.hpSpell = nil
    end
    Update()
    RelayoutArms()
end

-- /hc check: talents, whether the tile shows and why, the recommendation and why, each spell as the tile asks it,
-- the game-drawn parts (Bloodthrill, Rend, DUMP RAGE, Spearing Strike's x2) and the tile's display. Runs without
-- a tile (another spec, switched off, before its first build): it then says why there is none.
function m.Check(_, add)
    S.CheckSides(tile, add)
    local db = Db()
    add(("talents ms=%s bt=%s sp=%s tm=%s"):format(TF(S.Talent("mortalStrike")), TF(S.Talent("bloodthrill")),
        TF(S.Talent("spearingStrike")), TF(S.Talent("tacticalMastery"))))
    local stance = Stance()
    local why
    if not S.Active(m) then why = "class"
    elseif not ns.ClassDisplaysEnabled(db) then why = "classDisplays"
    elseif db.armsTile == "off" then why = "option"
    elseif not TileOn() then
        why = (S.Has("spearingStrike") and S.Has("bloodthirst")) and "furyBuild" or "noTalent:ms/bt/sp"
    elseif not tile then why = S.Locked() and "notBuilt(combat)" or "notBuilt"
    elseif not S.inCombat then why = unlocked and "unlocked" or "ooc"
    elseif stance == "defensive" then why = "stance:defensive"
    else why = "shown" end
    add(("tile=%s/%s active=%s why=%s stance=%s"):format(tostring(db.armsTile), TileOn() and "on" or "off",
        (why == "shown" or why == "ooc" or why == "unlocked") and "yes" or "no", why, tostring(stance)))
    add("state=" .. tostring(st.state))
    add("recWhy=" .. tostring(st.why or "none"))
    add("stanceLock=" .. TF(A.StanceLocked()))
    add(("ms=%s op=%s sp=%s ex=%s"):format(SpellWord("mortalStrike"), SpellWord("overpower"),
        SpellWord("spearingStrike"), SpellWord("execute", true)))
    -- The game's parts: how their building went, and their last decision (the type of a target is never read).
    -- One part each: a refusal's reason can be long (S.Wrap cuts a part at 74 characters).
    local rendPart = "rend=" .. rendChip.Status()
    if RendOn() or rendChip.built or rendChip.failed or rendChip.pending then
        rendPart = rendPart .. " " .. rendChip.PosTag("pos")
    end
    add("opWeave=" .. tostring(st.opWhy or "off") .. " btGate=" .. tostring(st.btGate or "off"))
    add("bt=" .. st.btWhy); add(rendPart); add("rage=" .. st.rageWhy)
    if RendOn() then
        add("rendTime=" .. (st.clock and (st.clock.time and "native" or "noText") or "idle"))
    end
    add("giant=" .. tostring(st.giantWhy or "none"))
    add(("btMask=%s rendChip=%s/%s x2=%s rendKnown=%s"):format(st.btGate == "rage5-30" and "native" or Seen(tile and tile.btWrap), Seen(rendChip.win),
        tostring(st.rendShow or "none"), tostring(st.why == "spear:dance" and st.swapGiant or st.giantDraw or "none"), TF(S.Knows("rend"))))
    if st.rendSrc and st.rendSrc ~= "arms" and st.rendSrc ~= "option" and st.rendSrc ~= "tileHidden" then
        add("rendSrc=" .. tostring(st.rendSrc))
    end
    add(("rageCap=%d%% dance=%s"):format(math.floor((tonumber(db.armsDanceRage) or 0.25) * 100 + 0.5),
        db.armsDance == false and "off" or "on"))
    if tile then
        add(("frame=%s glow=%s/%s w=%s"):format(Seen(tile.frame), TF(tile.glowDue == true),
            tostring(tile.glowKind or S.GlowKind()), tostring(tile.width or "-")))
        -- The word and the picture's spell as painted.
        add(("word=%s/%s pic=%s"):format(tostring(tile.word or "-"), tostring(tile.kind or "-"),
            tostring(tile.main.hpSpell or "-")))
    else
        add("frame=none")
    end
    add(Where(anchor))
    Opts(add, m.defaults)
    if errors > 0 then add("errors=" .. errors) end
end

-- ---------------------------------------------------------------------------------------------
-- Spec option page: WARRIOR -> Arms.
-- ---------------------------------------------------------------------------------------------
local function Sample(parent)
    local K = S.Kit()
    if not K then return nil end
    local f = CreateFrame("Frame", nil, parent)
    local holder = CreateFrame("Frame", nil, f)
    holder:SetSize(C.W, C.H)
    holder:SetPoint("CENTER", f, "CENTER", 0, 0)
    local t = BuildTile(holder, true)
    if not t then return nil end
    local function Refresh()
        t.glowDue, t.layKind = nil, nil
        Paint(t, SAMPLE)
        f:SetSize(t.width, C.H)
    end
    Refresh()
    f.tile, f.Refresh = t, Refresh
    return f
end
A.Sample = Sample

local function RageLabel(v)
    return (L.ARMS_RAGE or "%d"):format(math.floor((v or 0.25) * 100 + 0.5))
end

S.Page({
    key = "arms", group = "warrior", name = L.ARMS_PAGE, module = m, order = 25, icon = S.SPEC_ICON.arms,
    sample = Sample, sub = L.ARMS_PAGE_SUB,
    build = function(page, kit)
        local Lk = kit.L
        kit.Heading(page, Lk.ARMS_SEC, 12294)
        kit.SegmentRow(page, "armsTile", Lk.ARMS_TILE, Lk.ARMS_TILE_TIP, 180,
            { { "auto", Lk.ARMS_AUTO }, { "on", Lk.ARMS_ON }, { "off", Lk.ARMS_OFF } })
        kit.ToggleRow(page, "armsDance", Lk.ARMS_DANCE, Lk.ARMS_DANCE_TIP)
        local rage = kit.SliderRow(page, "armsDanceRage", Lk.ARMS_DANCE_AT, Lk.ARMS_DANCE_AT_TIP, 0.10, 0.40, 0.05, RageLabel, true)
        rage.dimBy = "armsDance"
        -- "25 rage" is wider than a percentage: the value's field a little wider (the page's only slider).
        if rage.slider and rage.slider.value then rage.slider.value:SetWidth(64) end
        kit.ToggleRow(page, "armsRend", Lk.ARMS_REND, Lk.ARMS_REND_TIP)
        if ns.Plates and ns.Plates.BuildOverpowerOption then
            ns.Plates.BuildOverpowerOption(page, kit)
        end
    end,
})

return A
