-- Feral.lua: Feral Cat Druid tile (Shifting Power dual native curve + Clearcasting + target debuff)
-- for WoW Forever (Interface 16001).
--
-- Grounded in Forever game data (wowsims/forever a73af71451):
--   * Shifting Power (talent 1322605): 8 s CD in Cat Form (768, form ID 1), restores 40 Energy, cannot be used
--     at full Energy, costs Mana. The cap's default, 50 %, follows the level-60 guides (below 50 Energy) and
--     wowsims' adaptive Cat rotation (at or below 53 Energy, ui/specs/druid/feralcat/apls/adaptive.apl.json).
--   * Dual native UnitPowerPercent curve gate (zero secret reads):
--     - shiftManaWrap alpha = UnitPowerPercent("player", Mana, false, manaHighCurve)  (1 when Mana >= min)
--     - shiftEnergyWrap (child of shiftManaWrap) alpha = UnitPowerPercent("player", Energy, false, energyLowCurve)
--       (1 when Energy <= cap)
--     - shiftReadyWrap (parent) alpha = 1 when Shifting Power is castable, else 0.
--     WoW multiplies nested frame alphas, so SHIFT + glow appear natively ONLY when CD is free AND Energy
--     is low enough not to overcap AND Mana is above reserve.
--   * Omen of Clarity (talent 16864) -> Clearcasting (16870): native AuraContainer SHRED overlay.
--   * Native missing-debuff chips below the tile, each its own clip window (the Affliction tile's COR / BOA / SL):
--     RAKE (1822..9904) and RIP (1079..9896) by default, as a level-60 Cat keeps both bleeds up; "All three" adds FF
--     (Faerie Fire 770..17392 from any Druid, usable in Cat Form on Forever). A chip shows only for a known spell.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L

local FL = {}
ns.Feral = FL

local FORM_CAT = { [1] = true }
local FORM_BEAR = { [5] = true, [8] = true }   -- Bear, Dire Bear (Balance.lua)
local INK = S.INK   -- obsidian (UI.COLOR.ink; its fallback in Specs.lua)
-- The Signal design: the tile on a band (UI.Band); READY / CAT hollow slate, SHIFT filled
-- yellow, SHRED filled green. The highlight follows the word that is now: Shifting Power's while SHIFT may
-- stand, Shred's while the game shows SHRED (Clearcasting: drawn by the game with the plaque, never read here). No marks
-- (the dots only doubled the fields, the right one was always on); RAKE, RIP and FF hollow chips with an ember edge,
-- the spell's icon and the word 12, each as wide as its word wants.

local C = {
    TICK = 0.1,
    SHIFT_CD = 8,
    W = S.TILE.ICON_W * 2 + S.TILE.MID,
    H = S.TILE.H,
    ICON = S.TILE.ICON_W,
    PLATE_W = S.TILE.TIMED_W,
    -- The chips (18 high, the icon 14 at 4, the word 12 after it): as wide as their word wants in the widest of the
    -- addon's fonts (Overpass, unscaled: RAKE 32.7 in 58 - 25, RIP 19.7 in 48 - 25, FF 13.9 in 44 - 25).
    CHIP_W = { faerie = 44, rake = 58, rip = 48 },
    CHIP_GAP = 4,
    TAG_H = S.TILE.TAG_H or 18,
    TAG_SIZE = S.TILE.TAG_SIZE or 12,
    ENERGY_AT = 0.50,
}

S.Text({
    FERAL_PAGE = { "Feral (Cat)", "Wilder Kampf (Katze)" },
    FERAL_SEC = { "Class Tile", "Klassenkachel" },
    FERAL_PAGE_SUB = { "Shifting Power, Clearcasting and bleeds", "Shifting Power, Freizaubern und Blutungen" },
    FERAL_TILE_NAME = { "Cat Tile", "Katzen-Kachel" },
    FERAL_FF_ANCHOR = { "Faerie Fire", "Feenfeuer" },
    FERAL_RAKE_ANCHOR = { "Rake", "Krallenhieb" },
    FERAL_RIP_ANCHOR = { "Rip", "Zerfetzen" },
    FERAL_TILE = { "Cat Tile", "Katzen-Kachel" },
    FERAL_TILE_TIP = {
        "SHIFT when Shifting Power is worth it, SHRED on Clearcasting. Only in Cat Form.",
        "SHIFT, wenn sich Shifting Power lohnt, SHRED bei Freizaubern. Nur in Katzengestalt.",
    },
    FERAL_AUTO = { "Auto", "Auto" },
    FERAL_ON = { "On", "An" },
    FERAL_OFF = { "Off", "Aus" },
    FERAL_ENERGY = { "Shift below Energy", "Shiften unter Energie" },
    FERAL_ENERGY_TIP = {
        "Shifting Power gives 40 Energy. Set too high, some of it is lost.",
        "Shifting Power gibt 40 Energie. Stellst du zu hoch, verfällt ein Teil davon.",
    },
    FERAL_MANA = { "Keep Mana", "Mana aufheben" },
    FERAL_MANA_TIP = {
        "No SHIFT below this, so you have mana left for emergencies.",
        "Darunter kommt kein SHIFT, damit dir Mana für den Notfall bleibt.",
    },
    FERAL_MISSING = { "Missing Debuffs", "Fehlende Debuffs" },
    FERAL_MISSING_TIP = {
        "RAKE and RIP in combat. Faerie Fire counts from any druid.",
        "RAKE und RIP im Kampf. Feenfeuer zählt von jedem Druiden.",
    },
    FERAL_MISS_BLEEDS = { "Bleeds", "Blutungen" },
    FERAL_MISS_ALL = { "+ Faerie Fire", "+ Feenfeuer" },
    FERAL_MISS_OFF = { "Off", "Aus" },
})

S.WatchKnown("shiftingPower", "shred", "faerieFire", "rake", "rip")
S.Watch("shiftingPower", C.SHIFT_CD)

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    UNIT_SPELLCAST_SUCCEEDED = true,
    SPELL_UPDATE_COOLDOWN = true,
    UPDATE_SHAPESHIFT_FORM = true,
    PLAYER_TARGET_CHANGED = true,
    UNIT_POWER_FREQUENT = true,
}

local m = S.Module({
    key = "feral",
    classes = { DRUID = true },
    tile = true,
    defaults = {
        feralTile = "auto",
        feralEnergyAt = C.ENERGY_AT,
        feralManaMin = 0.15,
        feralMissing = "bleeds",
    },
    events = EVENTS,
})
FL.module = m
S.Want(EVENTS)

local function Db() return ns.db or {} end
local function Num(v) return Plain(v) and type(v) == "number" end
local function TF(v)
    if v == true then return "T" elseif v == false then return "F" end
    return "?"
end

-- ---------------------------------------------------------------------------------------------
-- /hc check's words (a copy of the report tells why the tile showed or not). Words, counts
-- and settings only: no amount, no name, no protected value. The frames whose alpha a native curve sets (SHIFT) are
-- never read back; their gate's last reason stands for them.
-- ---------------------------------------------------------------------------------------------
local function SpellWord(key, noCooldown)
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

local function Seen(f)
    if not f then return "none" end
    if not f:IsShown() then return "hidden" end
    local get = f.GetAlpha
    local a = type(get) == "function" and get(f) or nil
    if a == nil then return "shown" end
    if not Plain(a) then return "native" end
    return a > 0 and "shown" or "a0"
end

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

local function Where(a)
    local db = ns.db or {}
    local x, y = db[a.key .. "X"], db[a.key .. "Y"]
    local moved = x ~= ns.DEFAULTS[a.key .. "X"] or y ~= ns.DEFAULTS[a.key .. "Y"]
    return ("anchor=%s(%s,%s) w=%s%s"):format(moved and "moved" or "default", tostring(x), tostring(y),
        tostring(a.w), a.pending and " pending" or "")
end

local saidA, saidB = {}, {}
-- Each fight notes its first decisions anew (OnCombat).
local function Unsay() saidA, saidB = {}, {} end
local function Say(slot, a, b)
    if saidA[slot] == a and saidB[slot] == b then return end
    saidA[slot], saidB[slot] = a, b
    S.Note(m, slot .. " " .. tostring(a) .. (b ~= nil and (" " .. tostring(b)) or ""))
end

local errors = 0
local function Fail(err)
    errors = errors + 1
    if not (type(ns.NoteError) == "function" and pcall(ns.NoteError, m.key, err)) then
        S.lastError = m.key .. ": " .. tostring(err)
    end
end

function FL.TileOn()
    local db = Db()
    local v = db.feralTile
    if v == "on" then return true end
    if v == "off" then return false end
    if S.Has("shiftingPower") then return true end
    -- Omen of Clarity alone where no bear's talent is learned: a bear tank with it has the
    -- bear tile at the druid's main place, not the cat tile over it (Specs.lua, S.MAIN_TILES).
    if S.Has("lacerate") or S.Has("primalBite") then return false end
    return S.Has("omenOfClarity")
end
local function TileOn() return ns.ClassDisplaysEnabled() and FL.TileOn() end

local function InCatForm()
    local get = _G.GetShapeshiftForm
    if type(get) ~= "function" then return false end
    local okI, index = pcall(get)
    if not (okI and Num(index)) or index == 0 then return false end
    local info = _G.GetShapeshiftFormInfo
    if type(info) == "function" then
        local okF, _, active, _, spellID = pcall(info, index)
        if okF and Plain(active) and active == true and Num(spellID) then
            return S.Is("catForm", spellID)
        end
    end
    local formID = _G.GetShapeshiftFormID
    if type(formID) == "function" then
        local okD, id = pcall(formID)
        if okD and Num(id) then return FORM_CAT[id] == true end
    end
    return false
end
FL.InCatForm = InCatForm

-- The form as a word, for /hc check: cat, bear, none, other, or "?" where the client did not say.
local function FormWord()
    local get = _G.GetShapeshiftForm
    if type(get) ~= "function" then return "?" end
    local okI, index = pcall(get)
    if not (okI and Num(index)) then return "?" end
    if index == 0 then return "none" end
    local info = _G.GetShapeshiftFormInfo
    if type(info) == "function" then
        local okF, _, active, _, spellID = pcall(info, index)
        if okF and Plain(active) and active == true and Num(spellID) then
            if S.Is("catForm", spellID) then return "cat" end
            if S.Is("bearForm", spellID) or S.Is("direBearForm", spellID) then return "bear" end
            return "other"
        end
    end
    local formID = _G.GetShapeshiftFormID
    if type(formID) == "function" then
        local okD, id = pcall(formID)
        if okD and Num(id) then return FORM_CAT[id] and "cat" or (FORM_BEAR[id] and "bear" or "other") end
    end
    return "?"
end

local function TargetEnemy()
    local okE, exists = pcall(_G.UnitExists, "target")
    if not (okE and Plain(exists) and exists == true) then return false end
    local okA, attack = pcall(_G.UnitCanAttack, "player", "target")
    local okD, dead = pcall(_G.UnitIsDead, "target")
    if not (okA and Plain(attack) and okD and Plain(dead)) then return nil end
    return attack == true and dead ~= true
end

local st = {
    shown = false,
    shiftWhy = "none",
    oomWhy = "none",
    debuffWhy = "none",
}
FL.state = st

-- ---------------------------------------------------------------------------------------------
-- Dual native UnitPowerPercent step curves: Energy <= cap AND Mana >= min.
-- ---------------------------------------------------------------------------------------------
local energyCurve, energyCap, manaCurve, manaFloor
local function StepCurves(eCap, mMin)
    local util = _G.C_CurveUtil
    local step = _G.Enum and _G.Enum.LuaCurveType and _G.Enum.LuaCurveType.Step
    if not (util and type(util.CreateCurve) == "function" and step) then return nil, nil, "no C_CurveUtil" end
    if not (energyCurve and energyCap == eCap) then
        local ok, cv = pcall(function()
            local c = util.CreateCurve()
            c:SetType(step)
            c:AddPoint(0, 1)
            c:AddPoint(eCap, 1)
            c:AddPoint(math.min(1, eCap + 0.001), 0)
            c:AddPoint(1, 0)
            return c
        end)
        if not ok then return nil, nil, "energy curve refused" end
        energyCurve, energyCap = cv, eCap
    end
    if not (manaCurve and manaFloor == mMin) then
        local ok, cv = pcall(function()
            local c = util.CreateCurve()
            c:SetType(step)
            c:AddPoint(0, mMin <= 0 and 1 or 0)
            if mMin > 0 then c:AddPoint(mMin, 1) end
            c:AddPoint(1, 1)
            return c
        end)
        if not ok then return nil, nil, "mana curve refused" end
        manaCurve, manaFloor = cv, mMin
    end
    return energyCurve, manaCurve
end

local function ApplyShiftGates(t, preCat, preReady)
    if not (t and t.shiftReadyWrap and t.shiftManaWrap and t.shiftEnergyWrap) then return end
    local db = Db()
    local ready
    if preReady ~= nil then
        ready = S.inCombat and (preCat == true) and (preReady == true)
    else
        local inCat = preCat ~= nil and preCat or InCatForm()
        ready = S.inCombat and inCat and S.Knows("shiftingPower") == true and S.Castable("shiftingPower")
    end
    if not ready then
        if t._shiftZero ~= true then
            t.shiftReadyWrap:SetAlpha(0)
            if t.leftGlowReady then t.leftGlowReady:SetAlpha(0) end
            t._shiftZero = true
        end
        st.shiftWhy = not S.inCombat and "ooc" or "cd"
        if S.inCombat then Say("shift", st.shiftWhy) end
        return
    end
    t._shiftZero = false
    local get = _G.UnitPowerPercent
    local eCap = tonumber(db.feralEnergyAt) or C.ENERGY_AT
    local mMin = tonumber(db.feralManaMin) or 0.15
    local eCv, mCv, why = StepCurves(eCap, mMin)
    if type(get) ~= "function" then why = "no UnitPowerPercent" end
    if why then
        t.shiftReadyWrap:SetAlpha(0)
        if t.leftGlowReady then t.leftGlowReady:SetAlpha(0) end
        st.shiftWhy = why
        Say("shift", why)
        return
    end
    local pEnergy = _G.Enum and _G.Enum.PowerType and _G.Enum.PowerType.Energy or 3
    local pMana = _G.Enum and _G.Enum.PowerType and _G.Enum.PowerType.Mana or 0
    local okE, eVal = pcall(get, "player", pEnergy, false, eCv)
    local okM, mVal = pcall(get, "player", pMana, false, mCv)
    if not (okE and okM) then
        t.shiftReadyWrap:SetAlpha(0)
        if t.leftGlowReady then t.leftGlowReady:SetAlpha(0) end
        st.shiftWhy = "power refused"
        Say("shift", st.shiftWhy)
        return
    end
    local okSetE = pcall(t.shiftEnergyWrap.SetAlpha, t.shiftEnergyWrap, eVal)
    local okSetM = pcall(t.shiftManaWrap.SetAlpha, t.shiftManaWrap, mVal)
    if not (okSetE and okSetM) then
        t.shiftReadyWrap:SetAlpha(0)
        if t.leftGlowReady then t.leftGlowReady:SetAlpha(0) end
        st.shiftWhy = "alpha refused"
        Say("shift", st.shiftWhy)
        return
    end
    t.shiftReadyWrap:SetAlpha(1)
    if t.leftGlowReady and t.leftGlowMana and t.left.glowTop then
        t.leftGlowReady:SetAlpha(1)
        pcall(t.leftGlowMana.SetAlpha, t.leftGlowMana, mVal)
        pcall(t.left.glowTop.SetAlpha, t.left.glowTop, eVal)
    end
    -- Ready: the game shows SHIFT where Energy is low and Mana high enough (never read here).
    st.shiftWhy = "on"
    Say("shift", "armed(native)")
end

-- ---------------------------------------------------------------------------------------------
-- Native Clearcasting (16870) SHRED overlay & optional missing target debuffs (FF / Rake / Rip).
-- ---------------------------------------------------------------------------------------------
local oocRetry = false
local oocCc = S.OocPlaque({
    group = "FeralClearcastOOC", rankKey = "clearcastingBuff", word = "SHRED", palette = "swing",
    level = 12, width = C.PLATE_W,
    onRetry = function() if FL.Update then FL.Update() end end,
})
FL.oocCc = oocCc

local function AttachClearcasting(t)
    if t.oomBuilt or t.oomFailed then return end
    if S.Locked() or (S.AurasClosed and S.AurasClosed()) then
        t.oomPending = true
        if not S.Locked() and not oocRetry and ns.After then
            oocRetry = true
            ns.After(1, function()
                oocRetry = false
                if t.oomPending then AttachClearcasting(t) end
            end)
        end
        return
    end
    t.oomPending = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t.oomFailed, st.oomWhy = true, whyA; return end
    local K = S.Kit()
    local ids = {}
    for _, id in ipairs(S.RANKS.clearcastingBuff) do ids[id] = true end
    local ok, err = pcall(function()
        local wrap = CreateFrame("Frame", nil, t.parent)
        S.PlacePlaque(wrap, t.parent)
        wrap:SetSize(C.PLATE_W, K.BADGE_H)
        wrap:SetFrameLevel(t.parent:GetFrameLevel() + 12)
        wrap:Show()
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetSize(1, 1)
        box:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraGroup("Clearcasting", "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                if S.BindTimedPlaque then
                    local _, okTime, okBar = S.BindTimedPlaque(b, wrap, "SHRED", "swing", { width = C.PLATE_W })
                    st.oomTime, st.oomBar = okTime, okBar
                else
                    local face = CreateFrame("Frame", nil, b, "DisableUntrustedLayoutScriptsTemplate")
                    face:SetAllPoints(wrap)
                    face:SetFrameLevel(wrap:GetFrameLevel() + 1)
                    K.PlaqueFill(face, K.PLAQUES.swing)
                    local word = K.PlaqueText(face, "SHRED", K.PLAQUES.swing, K.BADGE_SIZE)
                    word:SetPoint("CENTER", 0, K.TEXT_DROP)
                    if K.FitPlaque then K.FitPlaque(word) end
                end
                -- The highlight on Shred while SHRED stands, shown and hidden with it by the game (its button);
                -- its kind and colour set as built and, out of a fight, as the Tile look page changes them (SyncShredGlow).
                local host = CreateFrame("Frame", nil, b, "DisableUntrustedLayoutScriptsTemplate")
                host:SetAllPoints(t.right)
                host:SetFrameLevel(t.right:GetFrameLevel() + 5)
                local _, pick = K.Glow(host, b.AddAuraShownAnimation and b or nil, C.ICON, C.H)
                local gk, gc = S.GlowKind(), S.GlowColor()
                pick(gk, gc)
                t.shredGates = t.shredGates or {}
                t.shredGates[#t.shredGates + 1] = { pick = pick, host = host }
                t.shredGlowKey = gk .. gc
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        t.oomWrap, t.oomBox = wrap, box
    end)
    if not ok then
        t.oomFailed, st.oomWhy = true, tostring(err):sub(1, 32)
        S.RetryField(t, "oom", function() AttachClearcasting(t) end)
        return
    end
    t.oomBuilt, st.oomWhy = true, "built"
end

-- The highlight on Shred while the game shows SHRED, in the kind and colour chosen: set again out of a fight only,
-- where the Tile look page changed them (the button is the game's; its children are set while no aura is secret).
local function SyncShredGlow(t)
    local gates = t and t.shredGates
    if not gates or #gates == 0 or S.Locked() then return end
    local gk, gc = S.GlowKind(), S.GlowColor()
    if t.shredGlowKey == gk .. gc then return end
    local allOk = true
    for i = 1, #gates do if not pcall(gates[i].pick, gk, gc) then allOk = false end end
    if allOk then t.shredGlowKey = gk .. gc end
end
FL.SyncShredGlow = SyncShredGlow

-- In the order the chips stand. Faerie Fire is a shared armor debuff on the target (any Druid's counts), while
-- Rake and Rip are personal bleeds.
local DEBUFF_DEFS = {
    { key = "faerie", anchorKey = "feralFaerie", labelKey = "FERAL_FF_ANCHOR", x = -90, group = "FeralFF", filter = "HARMFUL", ranks = "faerieFire", label = "FF" },
    { key = "rake", anchorKey = "feralRake", labelKey = "FERAL_RAKE_ANCHOR", x = -30, group = "FeralRake", filter = "HARMFUL|PLAYER", ranks = "rake", label = "RAKE" },
    { key = "rip", anchorKey = "feralRip", labelKey = "FERAL_RIP_ANCHOR", x = 30, group = "FeralRip", filter = "HARMFUL|PLAYER", ranks = "rip", label = "RIP" },
}
-- The setting's choices; "faerie", "rake" and "rip" are the single reminders of 0.55-0.57, kept for their saves.
local DEBUFF_SETS = {
    bleeds = { rake = true, rip = true },
    all = { faerie = true, rake = true, rip = true },
    faerie = { faerie = true },
    rake = { rake = true },
    rip = { rip = true },
}
FL.DEBUFF_SETS = DEBUFF_SETS

local function Chosen() return DEBUFF_SETS[Db().feralMissing] end

-- The chips the setting wants, a spell not known for sure left out only where the game says so (levelling).
local function ChipKeys()
    local set, keys = Chosen(), {}
    if set then
        for i = 1, #DEBUFF_DEFS do
        local def = DEBUFF_DEFS[i]
            if set[def.key] and S.Knows(def.ranks) ~= false then keys[#keys + 1] = def.key end
        end
    end
    return keys
end

local function DebuffWanted(def)
    local set = Chosen()
    return TileOn() and set ~= nil and set[def.key] == true and S.Knows(def.ranks) ~= false
end

local Update -- forward declaration for chip callbacks
local debuffChips = {}
local debuffAnchors = {}
for _, def in ipairs(DEBUFF_DEFS) do
    local ch
    ch = S.ChipAnchor({
        key = def.anchorKey, label = L[def.labelKey], class = "DRUID", ownerKey = "feralTile", module = m,
        x = def.x, y = S.CHIP_Y, w = C.CHIP_W[def.key] or 50, h = C.TAG_H, fixedW = true,
        word = def.label, decor = def.ranks,
        group = def.group, unit = "target", filter = def.filter, ranks = def.ranks,
        enabled = function() return DebuffWanted(def) end,
        onUnlock = function(on)
            if on or ch.frame then Update() end
        end,
    })
    debuffChips[def.key] = ch
    debuffAnchors[def.key] = ch.anchor
end
FL.chips, FL.chipAnchors = debuffChips, debuffAnchors

-- ---------------------------------------------------------------------------------------------
-- Tile construction (shared Row geometry).
-- ---------------------------------------------------------------------------------------------
local function Field(parent, point, x, nestedGlow)
    local K = S.Kit()
    local f = S.Field(parent, C.H)
    f:SetSize(C.ICON, C.H)
    f:SetPoint(point, parent, point, x, 0)
    K.Crop(f.icon, C.ICON - 2, C.H - 2)
    local glowParent = f
    if nestedGlow then
        local readyWrap = CreateFrame("Frame", nil, f)
        readyWrap:SetAllPoints(f)
        local manaWrap = CreateFrame("Frame", nil, readyWrap)
        manaWrap:SetAllPoints(f)
        f.glowReady, f.glowMana = readyWrap, manaWrap
        glowParent = manaWrap
    end
    local glowWrap = CreateFrame("Frame", nil, glowParent)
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
        t.band = ns.UI.Band(parent)
        t.band:Span(parent, parent)
    else
        -- UI.lua missing until the game restarts: the ground of 0.75.0.
        K.Solid(parent, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
        local middle = K.Solid(parent, "BORDER", INK)
        middle:SetPoint("TOPLEFT", C.ICON + 1, -1)
        middle:SetPoint("BOTTOMRIGHT", -(C.ICON + 1), 1)
    end
    t.left = Field(parent, "TOPLEFT", 0, not isSample)
    t.right = Field(parent, "TOPRIGHT", 0, false)
    t.leftGlowReady, t.leftGlowMana = t.left.glowReady, t.left.glowMana

    t.plates = {}
    for _, kind in ipairs({ "wait", "twist", "swing" }) do
        local plate, text = K.Plate(parent, K.PLAQUES[kind], "", C.PLATE_W, K.BADGE_H, K.BADGE_SIZE)
        S.PlacePlaque(plate, parent)
        plate:SetFrameLevel(parent:GetFrameLevel() + 6)
        plate:Hide()
        t.plates[kind] = { plate = plate, text = text }
    end

    -- Nested dual-curve SHIFT plaque gate: ReadyWrap -> ManaWrap -> EnergyWrap -> SHIFT plaque.
    local readyWrap = CreateFrame("Frame", nil, parent)
    readyWrap:SetSize(C.PLATE_W, K.BADGE_H)
    S.PlacePlaque(readyWrap, parent)
    readyWrap:SetFrameLevel(parent:GetFrameLevel() + 9)
    local manaWrap = CreateFrame("Frame", nil, readyWrap)
    manaWrap:SetAllPoints(readyWrap)
    local energyWrap = CreateFrame("Frame", nil, manaWrap)
    energyWrap:SetAllPoints(manaWrap)
    local shiftPlate = K.Plate(energyWrap, K.PLAQUES.twist, "SHIFT", C.PLATE_W, K.BADGE_H, K.BADGE_SIZE)
    shiftPlate:SetAllPoints(energyWrap)
    shiftPlate:Show()
    if isSample then
        readyWrap:Hide()
    else
        readyWrap:Show(); readyWrap:SetAlpha(0)
        manaWrap:Show(); manaWrap:SetAlpha(0)
        energyWrap:Show(); energyWrap:SetAlpha(0)
    end
    t.shiftReadyWrap, t.shiftManaWrap, t.shiftEnergyWrap = readyWrap, manaWrap, energyWrap

    -- The tile's size and its neighbours follow the highlight's kind (S.GlowRoom). The tile and the debuff windows
    -- hold the game's aura containers: laid out of a fight only (Paint asks).
    function t.Lay()
        local side = S.GlowRoom(C.ICON, C.H)
        local w = math.max(C.W, 2 * C.ICON + C.PLATE_W + 2 * side)
        parent:SetSize(w, C.H)
        t.width = w
        t.layKind = S.GlowKind()
        return w
    end
    t.Lay()

    if not isSample then
        AttachClearcasting(t)
    end
    return t
end
FL.BuildTile = BuildTile

local function Paint(t, shiftReady, word, palette)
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
    S.Lit(t.left, shiftReady == true)
    S.Lit(t.right, true)
    local glowKind, color = S.GlowKind(), S.GlowColor()
    SyncShredGlow(t)
    -- Laid anew only where the highlight's kind changed, and out of a fight (else SetSize and SetPoint of the frames
    -- holding the game's containers run in a fight whenever SHIFT comes or goes).
    if t.Lay and t.layKind ~= glowKind and not S.Locked() then
        local w = t.Lay()
        if t.anchor then t.anchor.w = w end
    end
    local lit = shiftReady == true
    if t.glowAt ~= lit or t.glowKind ~= glowKind or t.glowColor ~= color then
        t.left.glow(lit and glowKind or "none", color)
        t.glowAt, t.glowKind, t.glowColor = lit, glowKind, color
    end
end
FL.Paint = Paint

-- Positioned at -245 (bearTankTile is -170 in Bear Form; feralTile appears only in Cat Form).
local anchor = S.Anchor("feralTile", L.FERAL_TILE_NAME, 0, -245, C.W, C.H)
anchor.module = m
anchor.enabled = TileOn
anchor.bottomExtra = function() return S.ChipBottomExtra(anchor, "DRUID") end
FL.anchor = anchor

local tile, unlocked

local function Tile()
    if tile then return tile end
    if not (S.Active(m) and TileOn()) then return nil end
    if S.Locked() then return nil end
    local f = S.AnchorFrame(anchor)
    tile = BuildTile(f, false)
    if tile then
        tile.frame = f
        tile.anchor = anchor
        anchor.w = tile.width
        S.SetIcon(tile.left, "shiftingPower")
        S.SetIcon(tile.right, "shred")
        S.Visible(f, false)
        local set = Chosen()
        for i = 1, #DEBUFF_DEFS do
        local def = DEBUFF_DEFS[i]
            local ch = debuffChips[def.key]
            ch.Ensure()
            if ch.win then
                local want = set ~= nil and set[def.key] == true and S.Knows(def.ranks) ~= false
                ch.win:SetShown(want)
            end
        end
    end
    return tile
end
FL.Tile = Tile

local function Sweeps()
    if tile and tile.left and tile.left.cooldown then S.Sweep(tile.left.cooldown, "shiftingPower") end
end

local function UpdateDebuffs(on, cat)
    local set = Chosen()
    local enemy = (on and set ~= nil and S.inCombat and cat) and TargetEnemy() or nil
    local anyArmed, anyBuilt, anyPending, failWhy = false, false, false, nil
    for i = 1, #DEBUFF_DEFS do
        local def = DEBUFF_DEFS[i]
        local ch = debuffChips[def.key]
        local want = on and set ~= nil and set[def.key] == true and S.Knows(def.ranks) ~= false
        local liveReady = cat and enemy == true and S.Knows(def.ranks) == true
        local showLive, winShown = ch.Apply(want, liveReady)
        if showLive then anyArmed = true end
        if ch.built then anyBuilt = true end
        if ch.pending then anyPending = true end
        if ch.failed and not failWhy then failWhy = ch.why end
        local reason
        if showLive then
            reason = "armed"
        elseif not want then
            reason = (not on and "tileOff") or (set == nil and "option") or (not set[def.key] and "option") or "noSpell"
        elseif not S.inCombat then
            reason = "ooc"
        elseif not cat then
            reason = "tileHidden"
        elseif S.Knows(def.ranks) ~= true then
            reason = "noSpell"
        elseif ch.win == nil then
            reason = ch.pending and "fight" or (ch.failed and "failed" or "unbuilt")
        elseif not winShown then
            reason = "fight"
        else
            reason = "noTarget"
        end
        ch.armWhy = reason
    end
    st.debuffWhy = anyBuilt and "built" or failWhy or (anyPending and "pending") or "none"
    if S.inCombat then
        st.chipShow = (not on or not cat) and "tileHidden" or (set == nil and "option") or (anyArmed and "armed" or "noTarget")
        Say("chips", st.chipShow)
    end
end

local function RefreshDebuffs()
    for i = 1, #DEBUFF_DEFS do
        local def = DEBUFF_DEFS[i]
        if DebuffWanted(def) then debuffChips[def.key].RefreshTarget() end
    end
end

Update = function()
    if not S.Active(m) then return end
    local on = TileOn()
    if on and st.disabled then
        RefreshDebuffs()
        Sweeps()
    end
    st.disabled = not ns.ClassDisplaysEnabled()
    local cat = InCatForm()
    local t = tile or (on and Tile()) or nil
    if t then
        local show = on and S.inCombat and cat
        st.shown = show
        st.tileWhy = not ns.ClassDisplaysEnabled() and "classDisplays" or not on and (Db().feralTile == "off" and "option" or "noTalent")
            or (not S.inCombat and (unlocked and "unlocked" or "ooc")) or (not cat and "form") or "shown"
        if S.inCombat then Say("tile", st.tileWhy) end
        if show then
            local ready = S.Knows("shiftingPower") == true and S.Castable("shiftingPower")
            st.lastReady = ready
            Paint(t, ready, ready and "READY" or "CAT", "wait")
            ApplyShiftGates(t, cat, ready)
            S.Visible(t.frame, true)
        elseif unlocked and on then
            Paint(t, true, "SHIFT", "twist")
            if t.shiftReadyWrap then t.shiftReadyWrap:SetAlpha(0) end
            t._shiftZero = false
            if t.leftGlowReady then t.leftGlowReady:SetAlpha(1) end
            if t.leftGlowMana then t.leftGlowMana:SetAlpha(1) end
            if t.left and t.left.glowTop then t.left.glowTop:SetAlpha(1) end
            S.Visible(t.frame, true)
        else
            S.Visible(t.frame, false)
            if t.shiftReadyWrap then t.shiftReadyWrap:SetAlpha(0) end
            if t.leftGlowReady then t.leftGlowReady:SetAlpha(0) end
            t._shiftZero = true
        end
        if t.Lay and t.layKind ~= S.GlowKind() and not S.Locked() then
            local w = t.Lay()
            if t.anchor then t.anchor.w = w end
        end
    else
        st.shown = false
    end
    oocCc.Sync(t and t.parent, on and cat, Db().clearcastOoc == true, unlocked, not cat and "form" or "tileOff")
    UpdateDebuffs(on, cat)
end
FL.Update = Update

anchor.OnUnlock = function(on)
    unlocked = on == true
    if not S.inCombat then
        local ok, err = pcall(Update)
        if not ok then Fail(err) end
    end
end

-- The tick runs in a fight only, and only for a druid: OnCombat shows it (S.Active modules only), the fight's end
-- hides it (else every class runs this OnUpdate every frame, in and out of combat).
local driver = CreateFrame("Frame")
driver:Hide()
FL.driver = driver
local acc = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc < 0.25 then return end
    acc = 0
    if not (ns.db and S.Active(m) and S.inCombat) then driver:Hide(); return end
    local on = TileOn()
    local ok, err = pcall(Update)
    if not ok then Fail(err) end
    if not on then driver:Hide() end
end)
local function Drive(on) if on and TileOn() then driver:Show() else driver:Hide() end end
function m.OnOptionCombat()
    Drive(S.inCombat)
    local ok, err = pcall(Update)
    if not ok then Fail(err) end
end

function m.WantsEvent(_, event)
    if event == "PLAYER_ENTERING_WORLD" then return true end
    if event == "UPDATE_SHAPESHIFT_FORM" then
        return FL.TileOn() or Db().clearcastOoc == true
    end
    return FL.TileOn()
end

function m.OnEvent(_, event, a1, a2, a3, a4)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if Plain(a1) and a1 == "player" and Num(a3) and FL.TileOn() and S.Is("shiftingPower", a3) then
            S.Cast("shiftingPower")
            if not ns.ClassDisplaysEnabled() then return end
            Sweeps()
            if S.inCombat then Update() end
        end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        if FL.TileOn() then
            S.CooldownEvent(a1, a2, a3, a4)
            if ns.ClassDisplaysEnabled() then Sweeps() end
        end
    elseif not ns.ClassDisplaysEnabled() then
        return
    elseif event == "UNIT_POWER_FREQUENT" then
        -- Every Energy and Mana change in a fight: only while the tile shows (in Cat Form, switched on).
        if S.inCombat and tile and st.shown then ApplyShiftGates(tile, true, st.lastReady) end
    elseif event == "UPDATE_SHAPESHIFT_FORM" then
        if S.inCombat or Db().clearcastOoc == true then Update() end
    elseif event == "PLAYER_TARGET_CHANGED" then
        if FL.TileOn() then
            RefreshDebuffs()
            if S.inCombat then Update() end
        end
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
        RefreshDebuffs()
        Update()
        return
    end
    if tile then
        if tile.oomPending then AttachClearcasting(tile) end
        if oocCc.pending then oocCc.Attach(tile.parent) end
        oocCc.SyncScale()
    end
    Update()
end

function m.OnOOCSync()
    if S.inCombat or not S.Active(m) then return end
    if tile then
        if tile.oomPending then AttachClearcasting(tile) end
        if oocCc.pending then oocCc.Attach(tile.parent) end
        oocCc.SyncScale()
    end
    Update()
end

function m.OnProfile()
    if not S.Active(m) then return end
    local t = Tile()
    if t then
        if t.oomPending then AttachClearcasting(t) end
        if oocCc.pending then oocCc.Attach(t.parent) end
        oocCc.SyncScale()
        S.SetIcon(t.left, "shiftingPower")
        S.SetIcon(t.right, "shred")
    end
    Update()
end

-- /hc check: talents, whether the tile shows and why (its setting, the talents, the form), Shifting Power's gate with
-- its Energy cap and Mana reserve (settings, never the power read), Clearcasting, the chips and the display. Runs
-- without a tile (a bear or a moonkin, switched off, before its first build): it then says why there is none.
function m.Check(_, add)
    local db = Db()
    add(("talents sp=%s oom=%s"):format(TF(S.Talent("shiftingPower")), TF(S.Talent("omenOfClarity"))))
    local form = FormWord()
    local why
    if not S.Active(m) then why = "class"
    elseif not ns.ClassDisplaysEnabled(db) then why = "classDisplays"
    elseif db.feralTile == "off" then why = "option"
    elseif not TileOn() then why = "noTalent:sp/oom"
    elseif not tile then why = S.Locked() and "notBuilt(combat)" or "notBuilt"
    elseif not S.inCombat then why = unlocked and "unlocked" or "ooc"
    elseif form ~= "cat" then why = "form:" .. form
    else why = "shown" end
    add(("active=%s why=%s form=%s"):format((why == "shown" or why == "ooc" or why == "unlocked") and "yes" or "no",
        why, form))
    add(("tile=%s/%s cat=%s missing=%s"):format(tostring(db.feralTile), TileOn() and "on" or "off", TF(form == "cat"),
        tostring(db.feralMissing or "off")))
    -- One part each: a refusal's reason can be long (S.Wrap cuts a part at 74 characters).
    add("shift=" .. st.shiftWhy); add("oom=" .. st.oomWhy); add("debuff=" .. st.debuffWhy)
    add(("energyCap=%d%% manaMin=%d%% sp=%s shred=%s"):format(math.floor((tonumber(db.feralEnergyAt) or C.ENERGY_AT) * 100 + 0.5),
        math.floor((tonumber(db.feralManaMin) or 0.15) * 100 + 0.5), SpellWord("shiftingPower"), SpellWord("shred", true)))
    add(("chips=%s ff=%s rake=%s rip=%s"):format(table.concat(ChipKeys(), ","), TF(S.Knows("faerieFire")),
        TF(S.Knows("rake")), TF(S.Knows("rip"))))
    local wins, pos = {}, {}
    for i = 1, #DEBUFF_DEFS do
        local def = DEBUFF_DEFS[i]
        local ch = debuffChips[def.key]
        wins[#wins + 1] = def.key .. ":" .. Seen(ch.win)
        pos[#pos + 1] = ch.PosTag(def.key)
    end
    add("chipShow=" .. tostring(st.chipShow or "none") .. " " .. table.concat(wins, " "))
    add("chipPos=" .. table.concat(pos, " "))
    if tile then
        add(("frame=%s glow=%s kind=%s shredWrap=%s"):format(Seen(tile.frame), TF(tile.glowAt),
            tostring(tile.glowKind or S.GlowKind()), tile.oomWrap and "built" or "none"))
        -- Shred's highlight with SHRED (its kind as last set), the band, the word as painted.
        add(("shredGlow=%s/%s band=%s word=%s/%s"):format(tile.shredGates and #tile.shredGates or 0,
            tostring(tile.shredGlowKey or "-"), tile.band and "on" or "plain", tostring(tile.word or "-"), tostring(tile.kind or "-")))
        add(("ccTimer=%s%s oocCc=%s/%s"):format(TF(st.oomTime), TF(st.oomBar), oocCc.Status(), tostring(oocCc.arm or "idle")))
    else
        add("frame=none")
    end
    add(Where(anchor))
    Opts(add, m.defaults)
    if errors > 0 then add("errors=" .. errors) end
end

-- ---------------------------------------------------------------------------------------------
-- Spec option page: DRUID -> Feral (Cat).
-- ---------------------------------------------------------------------------------------------
local function Sample(parent)
    local K = S.Kit()
    if not K then return nil end
    local f = CreateFrame("Frame", nil, parent)
    local holder = CreateFrame("Frame", nil, f)
    holder:SetSize(C.W, C.H)
    holder:SetPoint("LEFT", f, "LEFT", 0, 0)
    local t = BuildTile(holder, true)
    if not t then return nil end
    local get = C_Spell and C_Spell.GetSpellTexture
    if type(get) == "function" then
        local ok1, tex1 = pcall(get, 1322605)
        if ok1 and tex1 then t.left.icon:SetTexture(tex1) end
        local ok2, tex2 = pcall(get, 5221)
        if ok2 and tex2 then t.right.icon:SetTexture(tex2) end
    end
    local function Refresh()
        t.glowAt, t.layKind = nil, nil
        Paint(t, true, "SHIFT", "twist")
        t.left.glow(S.GlowKind(), S.GlowColor())
        f:SetSize(t.width, C.H)
    end
    Refresh()
    f.tile, f.Refresh = t, Refresh
    return f
end
FL.Sample = Sample

S.Page({
    key = "feral", group = "druid", name = L.FERAL_PAGE, module = m, order = 36, icon = S.SPEC_ICON.feral,
    sample = Sample, sub = L.FERAL_PAGE_SUB, segW = 288,
    build = function(page, kit)
        local Lk = kit.L
        kit.Heading(page, Lk.FERAL_SEC, 1322605)
        kit.SegmentRow(page, "feralTile", Lk.FERAL_TILE, Lk.FERAL_TILE_TIP, 180,
            { { "auto", Lk.FERAL_AUTO }, { "on", Lk.FERAL_ON }, { "off", Lk.FERAL_OFF } })
        kit.SliderRow(page, "feralEnergyAt", Lk.FERAL_ENERGY, Lk.FERAL_ENERGY_TIP, 0.20, 0.70, 0.05, kit.Percent, true)
        kit.SliderRow(page, "feralManaMin", Lk.FERAL_MANA, Lk.FERAL_MANA_TIP, 0.00, 0.40, 0.05, kit.Percent, true)
        kit.SegmentRow(page, "feralMissing", Lk.FERAL_MISSING, Lk.FERAL_MISSING_TIP, 250,
            { { "bleeds", Lk.FERAL_MISS_BLEEDS }, { "all", Lk.FERAL_MISS_ALL }, { "off", Lk.FERAL_MISS_OFF } })
        kit.Needs(kit.ToggleRow(page, "clearcastOoc", Lk.CLEARCAST_OOC, Lk.CLEARCAST_OOC_TIP), "omenOfClarity")
    end,
})

return FL
