-- Arms.lua: Arms Warrior rotation & stance-dance tile for WoW Forever (Interface 16001).
--
-- Grounded in Forever game data (wowsims/forever a73af71451):
--   * Mortal Strike: 12294..21553 (6 s CD).
--   * Bloodthrill (talent 1289682) triggers Overpower buff 1282733 (5 s): drawn natively via
--     Blizzard's AuraContainer as an OVERPOWER overlay, alongside normal dodge Overpower (7384..11585,
--     5 s CD, plain C_Spell.IsSpellUsable in Battle Stance).
--   * Spearing Strike: 1310222 (15 s CD, Battle Stance, +15 Rage, deals 2x damage against Giants and Dragonkin,
--     wowsims/forever PR #1613 / Hotfix 115073). Drawn beside the tile with a native CreatureDisplay (kinds 2 = Dragonkin,
--     5 = Giant) x2 badge that works even in dungeons where UnitCreatureType("target") is secret.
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

-- The Signal design: the tile and Spearing Strike beside it on one band (UI.Band) as high as the fields;
-- OVERPOWER, MORTAL and EXECUTE filled yellow (now), SPEAR filled green (Spearing Strike's window open, its glow on
-- its field), WAIT hollow slate; no static SPEAR over the field and no marks that only doubled the fields'
-- state (the two dots of 0.75.0); x2 a state's word over Spearing Strike (13 OUTLINE, gold), drawn by the game;
-- NO REND and DUMP RAGE chips under the tile, hollow with an ember edge, the spell's icon, the word 12.
local GOLD = (ns.UI and ns.UI.SIGNAL and ns.UI.SIGNAL.now and ns.UI.SIGNAL.now.line) or { 1.00, 0.81, 0.33 }
local INK = S.INK   -- obsidian (UI.COLOR.ink; its fallback in Specs.lua)

local C = {
    TICK = 0.1,
    MS_CD = 6,
    GCD = 1.5,
    IMMUNE_GAP = 0.1,   -- a Rend's cast and the line that calls its target immune
    OP_CD = 5,
    SPEAR_CD = 15,
    W = S.TILE.ICON_W * 2 + S.TILE.MID,
    H = S.TILE.H,
    ICON = S.TILE.ICON_W,
    PLATE_W = S.TILE.PLATE_W or 72,
    -- The chips under the tile (18 high, word 12): wide enough for their word with the icon in the widest of the
    -- addon's fonts (Overpass, unscaled): NO REND 52.8 in 82 - 25, DUMP RAGE 71.0 in 116 - 2 * 21.
    TAG_W = 82,
    TAG_H = S.TILE.TAG_H or 18,
    TAG_SIZE = S.TILE.TAG_SIZE or 12,
    -- x2 over Spearing Strike: a label's row, wide enough for the word.
    X2_W = 30,
    X2_H = S.TILE.LABEL_ROW or 14,
    LABEL_SIZE = S.TILE.LABEL_SIZE or 13,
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
        "Mortal Strike, Overpower, Execute and Spearing Strike, with x2 on giants and dragonkin. Hidden in "
            .. "Defensive Stance.",
        "Tödlicher Stoß, Überwältigen, Hinrichten und Spearing Strike, mit x2 bei Riesen und Drachkin. In "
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
    ARMS_REND = { "No Rend", "Kein Verwunden" },
    ARMS_REND_TIP = {
        "NO REND in combat, because Bloodthrill needs it. Gone below 20% target health.",
        "NO REND im Kampf, denn Bloodthrill braucht es. Unter 20 % Zielleben ist Schluss.",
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

local function TargetEnemy()
    local okE, exists = pcall(_G.UnitExists, "target")
    if not (okE and Plain(exists) and exists == true) then return false end
    local okA, attack = pcall(_G.UnitCanAttack, "player", "target")
    local okD, dead = pcall(_G.UnitIsDead, "target")
    if not (okA and Plain(attack) and okD and Plain(dead)) then return nil end
    return attack == true and dead ~= true
end

local st = {
    state = "WAIT",
    shown = false,
    btWhy = "none",
    rendWhy = "none",
    rageWhy = "none",
    revision = 0,
}
A.state = st

-- One decision table, filled anew every look (ticks ten times a second in a fight: no table per tick).
local dec = {}
local function Decide(stance)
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
    local opReady = opUsable == true and opInRange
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
    local dance = stance == "berserker" and not execReady and not st.execPhase
    local opDance = dance and opStatus == "ready" and not opReady and opNoPower ~= true and opInRange
        and ns.Plates ~= nil and ns.Plates.OverpowerWindow ~= nil and ns.Plates.OverpowerWindow() == true
    local spearDance = dance and spearStatus == "ready" and not spearReady
        and spearUsable == false and spearNoPower ~= true and spearInRange
    d.state, d.palette, d.glow, d.why = "WAIT", "wait", nil, "none ready"
    d.msLit, d.opLit = msReady, opReady or opDance
    d.opCooling = opStatus == "cooling"
    d.spearShown, d.spearLit = spearKnown, spearReady or spearDance
    d.stance = stance
    -- Forever's Arms order at 60 (wowsims/forever PR #1629, ui/specs/warrior/dps/apls/arms.apl.json: Overpower 15-16,
    -- Mortal Strike 20, Execute 21, Spearing Strike 25): in Execute phase (<= 20% HP) Execute comes ahead of
    -- Spearing Strike; right after spending rage on Execute (< 15 rage), free +15-rage Spearing Strike lights up.
    -- (Slam in the Execute phase, PR #1761, is left out like Slam everywhere: a plain cooldown button.)
    if opReady or opDance then
        d.state, d.palette, d.glow, d.why = "OVERPOWER", "twist", "right", opReady and "op:ready" or "op:dance"
    elseif msReady then
        d.state, d.palette, d.glow, d.why = "MORTAL", "twist", "left", "ms:ready"
    elseif execReady then
        d.state, d.palette, d.glow, d.why = "EXECUTE", "twist", "left", "exec:usable"
    elseif spearReady then
        d.state, d.palette, d.glow, d.why = "SPEAR", "swing", "spear", "spear:ready"
    elseif spearDance and (not msKnown or (S.CooldownLeft("mortalStrike") or 0) >= C.GCD) then
        d.state, d.palette, d.glow, d.why = "SPEAR", "swing", "spear", "spear:dance"
    end
    return d
end
A.Decide = Decide

-- ---------------------------------------------------------------------------------------------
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
        local wrap = CreateFrame("Frame", nil, t.parent)
        half = wrap
        S.PlacePlaque(wrap, t.parent)
        wrap:SetSize(C.PLATE_W, K.BADGE_H)
        wrap:SetFrameLevel(t.parent:GetFrameLevel() + 10)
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
                K.PlaqueFill(face, K.PLAQUES.twist)
                local word = K.PlaqueText(face, "OVERPOWER", K.PLAQUES.twist, K.BADGE_SIZE)
                word:SetPoint("CENTER", 0, K.TEXT_DROP)
                if K.FitPlaque then K.FitPlaque(word) end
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
    local _, up = S.GlowRoom(C.ICON, C.H)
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
-- Tile construction (shared Row geometry with Twist.lua / Enhancement.lua / Mage.lua).
-- ---------------------------------------------------------------------------------------------
local function Field(parent, point, x)
    local K = S.Kit()
    local f = S.Field(parent, C.H)
    f:SetSize(C.ICON, C.H)
    f:SetPoint(point, parent, point, x, 0)
    K.Crop(f.icon, C.ICON - 2, C.H - 2)
    local glowWrap = CreateFrame("Frame", nil, f)
    glowWrap:SetAllPoints(f)
    local _, pick = K.Glow(glowWrap, nil, C.ICON, C.H)
    f.glowTop, f.glow = glowWrap, pick
    pick("none")
    return f
end

local function BuildTile(parent, isSample)
    local K = S.Kit()
    if not K then return nil end
    local t = { parent = parent, isSample = isSample }
    if ns.UI and ns.UI.Band then
        -- The band under the tile and Spearing Strike docked beside it (t.Lay spans it).
        t.band = ns.UI.Band(parent)
    else
        -- UI.lua missing until the game restarts: the ground of 0.75.0.
        K.Solid(parent, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
        local middle = K.Solid(parent, "BORDER", INK)
        middle:SetPoint("TOPLEFT", C.ICON + 1, -1)
        middle:SetPoint("BOTTOMRIGHT", -(C.ICON + 1), 1)
    end
    t.left = Field(parent, "TOPLEFT", 0)
    t.right = Field(parent, "TOPRIGHT", 0)

    t.plates = {}
    for _, kind in ipairs({ "wait", "twist", "swing", "warn" }) do
        local plate, text = K.Plate(parent, K.PLAQUES[kind], "", C.PLATE_W, K.BADGE_H, K.BADGE_SIZE)
        S.PlacePlaque(plate, parent)
        plate:SetFrameLevel(parent:GetFrameLevel() + 6)
        plate:Hide()
        t.plates[kind] = { plate = plate, text = text }
    end

    -- Spearing Strike beside the tile (spaced by S.GlowRoom), with a native CreatureDisplay x2 badge for Giants and Dragonkin.
    local spear = S.Field(parent, C.H)
    local sWrap = CreateFrame("Frame", nil, spear)
    sWrap:SetAllPoints(spear)
    local _, sPick = K.Glow(sWrap, nil, C.H, C.H)
    spear.glowTop, spear.glow = sWrap, sPick
    sPick("none")
    -- No static SPEAR over the field. false, not nil: a reader that asks a side field for its label (the
    -- options' stage, Options.lua) finds none.
    spear.label = false
    spear:Hide()
    t.spear = spear

    if not isSample and CD and CD.Create then
        -- x2 as a state's word over the field (13 OUTLINE, gold, as S.Label), in the game's own cell: the creature
        -- type is handed over unread (in a dungeon it is protected).
        t.giantView = CD.Create(spear, { DRAGONKIN, GIANT }, function(cell)
            local lbl = cell:CreateFontString(nil, "OVERLAY")
            ns.SetFont(lbl, C.LABEL_SIZE, "OUTLINE")
            lbl:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
            lbl:SetPoint("CENTER", cell, "CENTER", 0, ns.UI and ns.UI.FigureDrop and ns.UI.FigureDrop(C.LABEL_SIZE) or 0)
            lbl:SetText("x2")
            cell:Show()
        end)
        if t.giantView then
            t.giantView.frame:SetFrameLevel(spear:GetFrameLevel() + 6)
            st.giantWhy = "built"
        end
    end

    -- Native DUMP RAGE band below the tile (driven by UnitPowerPercent Rage step curve in Berserker Stance).
    local dumpWrap = CreateFrame("Frame", nil, parent)
    dumpWrap:SetSize(116, C.TAG_H)
    dumpWrap:SetPoint("TOP", parent, "BOTTOM", 0, -8)
    dumpWrap:SetFrameLevel(parent:GetFrameLevel() + 8)
    K.PlaqueFill(dumpWrap, K.PLAQUES.warn)
    local dumpWord = K.PlaqueText(dumpWrap, "DUMP RAGE", K.PLAQUES.warn, C.TAG_SIZE)
    dumpWord:SetPoint("CENTER", 0, K.TEXT_DROP)
    S.DecoratePlaque(dumpWrap, dumpWord, "battleStance", true)
    if isSample then dumpWrap:Hide() else dumpWrap:Show(); dumpWrap:SetAlpha(0) end
    t.dumpWrap = dumpWrap

    -- The tile's size and its neighbours follow the highlight's kind (S.GlowRoom). The tile holds the game's aura
    -- containers: laid out of a fight only (Paint asks; a frame anchored to a container may be protected in one).
    function t.Lay()
        local side, up = S.GlowRoom(C.ICON, C.H)
        local w = math.max(C.W, 2 * C.ICON + C.PLATE_W + 2 * side)
        parent:SetSize(w, C.H)
        t.width = w
        t.layKind = S.GlowKind()
        t.belowGap = math.max(4, up)
        if t.dumpWrap and not isSample then
            local drop = t.anchor and S.ChipClearDrop(t.anchor, 102, up, "WARRIOR") or t.belowGap
            t.dumpDrop = drop
            t.dumpWrap:ClearAllPoints()
            t.dumpWrap:SetPoint("TOP", parent, "BOTTOM", 0, -drop)
        end
        local sSide, sTop = S.GlowRoom(C.H, C.H)
        t.spearGap = side + sSide
        t.dockMode = S.AttachSide(t.spear, parent, t.spearGap, not isSample and t.spearAnchor or nil)
        -- x2 over Spearing Strike, where a state's word stands (S.Label: 6 or the highlight's room over the field).
        if t.giantView then
            t.giantView.frame:ClearAllPoints()
            t.giantView.frame:SetPoint("BOTTOM", t.spear, "TOP", 0, math.max(S.TILE.LABEL_GAP or 6, sTop or 0))
        end
        -- The band: the tile, and Spearing Strike where it is docked beside it (a free one stands on its own band).
        t.spearKnown = isSample or S.Knows("spearingStrike") == true
        if t.band then
            if t.spearKnown and t.dockMode == "left" then t.band:Span(t.spear, parent); t.bandSpan = "spear+tile"
            elseif t.spearKnown and t.dockMode ~= "free" then t.band:Span(parent, t.spear); t.bandSpan = "tile+spear"
            else t.band:Span(parent, parent); t.bandSpan = "tile" end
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

-- The creature type goes to the game's CreatureDisplay unread (in a dungeon it is protected): /hc check names only
-- whether it was handed over (st.giantDraw), never the type.
local function UpdateGiantBadge(t, preEnemy)
    if not (t and t.giantView and CD) then return end
    local enemy = preEnemy
    if enemy == nil then enemy = TargetEnemy() end
    if not (S.inCombat and t.spear and t.spear:IsShown() and enemy == true) then
        CD.Hide(t.giantView)
        st.giantDraw = not S.inCombat and "ooc" or (not (t.spear and t.spear:IsShown()) and "noSpear" or "noTarget")
        return
    end
    if t.giantView.fed and t.giantView.revision == st.revision then
        st.giantDraw = "native"
        return
    end
    local fn = _G.UnitCreatureType
    if type(fn) ~= "function" then CD.Hide(t.giantView); st.giantDraw = "noApi"; return end
    local ok, _, numType = pcall(fn, "target")
    if ok and numType ~= nil then
        CD.Draw(t.giantView, numType, C.X2_W, C.X2_H, st.revision)
        st.giantDraw = "native"
    else
        CD.Hide(t.giantView)
        st.giantDraw = "unread"
    end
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

local function ApplyRendHpGate(armed)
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
        st.rendHpWhy = exec and "exec" or "noApi"
        return
    end
    local ok, val = pcall(get, "target", false, cv)
    if not ok or (Plain(val) and type(val) ~= "number") then
        hpWrap:SetAlpha(1)
        st.rendHpWhy = "refused"
        return
    end
    local okSet = pcall(hpWrap.SetAlpha, hpWrap, val)
    if not okSet then hpWrap:SetAlpha(1); st.rendHpWhy = "alphaRefused"; return end
    st.rendHpWhy = "hpCurve"
end

local function Paint(t, d, preEnemy)
    local K = S.Kit()
    local kind = d.palette or "wait"
    if t.kind ~= kind then
        for k, p in pairs(t.plates) do p.plate:SetShown(k == kind) end
        t.kind = kind
        t.word = nil
    end
    if t.word ~= d.state then
        local p = t.plates[kind]
        p.text.hpFull = nil
        p.text:SetText(d.state)
        if K and K.FitPlaque then K.FitPlaque(p.text) end
        t.word = d.state
    end
    -- Switch left icon & cooldown sweep to Execute while EXECUTE is recommended so it never shows a cooling MS icon.
    local leftSpell = d.state == "EXECUTE" and "execute" or "mortalStrike"
    if not t.isSample and t.leftSpell ~= leftSpell then
        S.SetIcon(t.left, leftSpell)
        t.leftSpell = leftSpell
        if t.left.cooldown then
            if leftSpell == "execute" then
                pcall(t.left.cooldown.Clear, t.left.cooldown)
            else
                S.Sweep(t.left.cooldown, "mortalStrike")
            end
        end
    end
    S.Lit(t.left, d.msLit == true or d.state == "EXECUTE")
    S.Lit(t.right, d.opLit == true)
    -- Mask the native Bloodthrill OVERPOWER overlay while Overpower is on its 5 s cooldown.
    if t.btWrap then
        local cooling = d.opCooling
        if cooling == nil then cooling = S.Ready("overpower") == "cooling" end
        S.Visible(t.btWrap, S.inCombat and not cooling)
    end
    local spearOn = d.spearShown == true
    if t.spear then
        t.spear:SetShown(spearOn)
        S.Lit(t.spear, d.spearLit == true)
    end
    local glowKind, color = S.GlowKind(), S.GlowColor()
    -- Laid anew only where the highlight's kind changed, and out of a fight (BuildTile, t.Lay): the glow's target
    -- changes in every fight, the tile's size does not (else SetSize and SetPoint of the frames holding the game's
    -- containers run in a fight with every new recommendation).
    if t.Lay and (t.layKind ~= glowKind or t.dockMode ~= S.SideDockMode(t.spearAnchor)
        or t.spearKnown ~= (t.isSample or S.Knows("spearingStrike") == true)) and not S.Locked() then
        local w = t.Lay()
        if t.anchor then t.anchor.w = w end
    end
    local glow = d.glow or "none"
    if t.glowAt ~= glow or t.glowSpear ~= spearOn or t.glowKind ~= glowKind or t.glowColor ~= color then
        t.left.glow(glow == "left" and glowKind or "none", color)
        t.right.glow(glow == "right" and glowKind or "none", color)
        if t.spear then t.spear.glow(glow == "spear" and glowKind or "none", color) end
        t.glowAt, t.glowSpear, t.glowKind, t.glowColor = glow, spearOn, glowKind, color
    end
    UpdateGiantBadge(t, preEnemy)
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
    local _, up = S.GlowRoom(C.ICON, C.H)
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
local spearAnchor = S.SideAnchor("armsSpearDock", L.ANCHOR_SIDE_SPEAR or "Spearing Strike", 120, -190, C.H, C.H, m, TileOn)
A.spearAnchor = spearAnchor

local tile, unlocked

local function Tile()
    if tile then return tile end
    if not (S.Active(m) and TileOn()) then return nil end
    if S.Locked() then return nil end
    local f = S.AnchorFrame(anchor)
    tile = BuildTile(f, false)
    if tile then
        A._tile = tile
        tile.frame = f
        tile.anchor = anchor
        tile.spearAnchor = spearAnchor
        tile.Lay()
        anchor.w = tile.width
        S.SetIcon(tile.left, "mortalStrike")
        S.SetIcon(tile.right, "overpower")
        if tile.spear then S.SetIcon(tile.spear, "spearingStrike") end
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
        rendChip.RefreshTarget()
    end
    local enemy
    if wantNow and S.inCombat then
        enemy = preEnemy
        if enemy == nil then enemy = TargetEnemy() end
    end
    local liveReady = wantNow and enemy == true and not st.rendImmune
    local showLive, winShown = rendChip.Apply(rendAny, liveReady)
    ApplyRendHpGate(showLive)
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
    if not tile then return end
    if tile.left and tile.left.cooldown then
        if tile.leftSpell == "execute" then
            pcall(tile.left.cooldown.Clear, tile.left.cooldown)
        else
            S.Sweep(tile.left.cooldown, "mortalStrike")
        end
    end
    if tile.right and tile.right.cooldown then S.Sweep(tile.right.cooldown, "overpower") end
    if tile.spear and tile.spear.cooldown then S.Sweep(tile.spear.cooldown, "spearingStrike") end
end

local SAMPLE = {
    state = "MORTAL", palette = "twist", glow = "left", msLit = true, opLit = false,
    spearShown = true, spearLit = true,
}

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
            local d = Decide(stance)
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
            local _, up = S.GlowRoom(C.ICON, C.H)
            local dropChanged = t.anchor and t.dumpDrop ~= S.ChipClearDrop(t.anchor, 102, up, "WARRIOR")
            if t.layKind ~= S.GlowKind() or t.dockMode ~= S.SideDockMode(t.spearAnchor)
                or t.spearKnown ~= (S.Knows("spearingStrike") == true) or dropChanged then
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
        if S.Is("mortalStrike", id) then S.Cast("mortalStrike"); Sweeps()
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
        if RendOn() then rendChip.RefreshTarget() end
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
        if RendOn() then rendChip.RefreshTarget() end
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
    if t then
        if t.btPending then AttachBloodthrill(t) end
        S.SetIcon(t.left, "mortalStrike")
        t.leftSpell = "mortalStrike"
        S.SetIcon(t.right, "overpower")
        if t.spear then S.SetIcon(t.spear, "spearingStrike") end
    end
    Update()
    RelayoutArms()
end

-- /hc check: talents, whether the tile shows and why, the recommendation and why, each spell as the tile asks it,
-- the game-drawn parts (Bloodthrill, Rend, DUMP RAGE, Spearing Strike's x2) and the tile's display. Runs without
-- a tile (another spec, switched off, before its first build): it then says why there is none.
function m.Check(_, add)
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
    add(("state=%s recWhy=%s"):format(tostring(st.state), tostring(st.why or "none")))
    add(("ms=%s op=%s sp=%s ex=%s"):format(SpellWord("mortalStrike"), SpellWord("overpower"),
        SpellWord("spearingStrike"), SpellWord("execute", true)))
    -- The game's parts: how their building went, and their last decision (the type of a target is never read).
    -- One part each: a refusal's reason can be long (S.Wrap cuts a part at 74 characters).
    local rendPart = "rend=" .. rendChip.Status()
    if RendOn() or rendChip.built or rendChip.failed or rendChip.pending then
        rendPart = rendPart .. " " .. rendChip.PosTag("pos")
    end
    add("bt=" .. st.btWhy); add(rendPart); add("rage=" .. st.rageWhy)
    add("giant=" .. tostring(st.giantWhy or "none"))
    add(("btMask=%s rendChip=%s/%s x2=%s rendKnown=%s"):format(Seen(tile and tile.btWrap), Seen(rendChip.win),
        tostring(st.rendShow or "none"), tostring(st.giantDraw or "none"), TF(S.Knows("rend"))))
    if st.rendSrc and st.rendSrc ~= "arms" and st.rendSrc ~= "option" and st.rendSrc ~= "tileHidden" then
        add("rendSrc=" .. tostring(st.rendSrc))
    end
    add(("rageCap=%d%% dance=%s"):format(math.floor((tonumber(db.armsDanceRage) or 0.25) * 100 + 0.5),
        db.armsDance == false and "off" or "on"))
    if tile then
        add(("frame=%s glow=%s kind=%s left=%s spear=%s"):format(Seen(tile.frame), tostring(tile.glowAt or "none"),
            tostring(tile.glowKind or S.GlowKind()), tostring(tile.leftSpell or "mortalStrike"), Seen(tile.spear)))
        -- What the band spans and the plaque's word as painted.
        add(("band=%s dock=%s word=%s/%s"):format(tostring(tile.bandSpan or "none"), tostring(tile.dockMode or "-"),
            tostring(tile.word or "-"), tostring(tile.kind or "-")))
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
    local get = C_Spell and C_Spell.GetSpellTexture
    if type(get) == "function" then
        local ok1, tex1 = pcall(get, 12294)
        if ok1 and tex1 then t.left.icon:SetTexture(tex1) end
        local ok2, tex2 = pcall(get, 7384)
        if ok2 and tex2 then t.right.icon:SetTexture(tex2) end
        local ok3, tex3 = pcall(get, 1310222)
        if ok3 and tex3 and t.spear then t.spear.icon:SetTexture(tex3) end
    end
    local function Refresh()
        t.glowAt, t.layKind = nil, nil
        Paint(t, SAMPLE)
        local extra = (t.spearGap or 12) + C.H
        f:SetSize(t.width + 2 * extra, C.H)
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
