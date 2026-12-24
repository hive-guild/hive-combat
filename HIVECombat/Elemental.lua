-- Elemental.lua: Elemental Shaman tile for WoW Forever (Interface 16001).
--
-- Grounded in Forever game data (wowsims/forever PR #1234 / #1401 / #1425 & sim/shaman/talents_elemental.go):
--   * Lightning Mastery (16166, 15 s window, 120 s CD since Forever 1.60.1.71309): lowers Lightning Bolt cast time by
--     0.5 s (1.5 s = GCD) AND removes Chain Lightning's cooldown. Per defaults.siml (PR #1425), single-target bosses
--     cast Lightning Bolt during Lightning Mastery (higher Overload chance, better SP coefficient, far lower mana),
--     while 2-3+ target cleave weaves zero-CD Chain Lightning -> neutral gold MASTERY plaque with live countdown,
--     progress bar, and left-field glow; Chain Lightning stays lit (available for cleave) without a forced right glow,
--     and the outside-LM CL / Clearcasting CL gates pause during the window. Also backed by a native HELPFUL|PLAYER
--     AuraContainer on 16166 (level +12, above Clearcasting +10 and CL +8) for mid-fight reload resilience.
--   * Elemental Focus / Clearcasting (16246): native HELPFUL|PLAYER AuraContainer FREE CAST overlay (suppressed while
--     Lightning Mastery is active so the burst plaque never flickers on crits and matches mid-fight reload layering);
--     also available as optional Chain Lightning gate (eleClMode = "clearcast") for leveling or long mana fights.
--   * Mana-gated Chain Lightning (421..10605, 6 s CD): default eleClMode = "mana" since Forever 1.60.1.71309 (Call of
--     Thunder -50% LB/CL mana cost, wowsims/forever PR #1425 casts CL on cooldown outside Lightning Mastery above the
--     downrank floor) via native UnitPowerPercent("player", Mana, false, clManaCurve) >= eleClMana (default 20%,
--     matching LOW MANA <= 20%), or "clearcast" (Clearcasting only), or "off" (no Chain Lightning cue). Existing
--     profiles (v <= 13) keep their saved eleClMode / eleClMana via Core.lua schema v14 migration.
--   * Optional Fire Nova (408341..408345, 10 s CD) field beside the tile when learned and a Fire totem is down.
--   * Dynamic chips below the tile (all toggleable, zero static bar clutter):
--     - NO FLAME: native HARMFUL|PLAYER missing Flame Shock (8050..29228) on hostile target.
--     - NO FIRE TOTEM: safe Fire totem check (GetTotemDuration(1) in combat, strict OOC GetTotemInfo(1) + casts).
--     - LOW MANA: native UnitPowerPercent step curve (<= 20% mana, matching default.build.json line 15).
--     - MANA TIDE: native UnitPowerPercent step curve (<= 50% mana) AND Mana Tide Totem castable.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L

local EL = {}
ns.Elemental = EL

local FIRE_TOTEM_SLOT = _G.FIRE_TOTEM_SLOT or 1
local INK = S.INK   -- obsidian (UI.COLOR.ink; its fallback in Specs.lua)

local C = {
    TICK = 0.1,
    LM_DUR = 15,
    LM_CD = 120,
    CL_CD = 6,
    NOVA_CD = 10,
    TIDE_CD = 300,
    CL_MANA = 0.20,
    LOW_MANA = 0.20,
    TIDE_MANA = 0.50,
    W = S.TILE.ICON_W * 2 + S.TILE.MID,
    H = S.TILE.H,
    ICON = S.TILE.ICON_W,
    PLATE_W = S.TILE.TIMED_W,
    TAG_H = S.TILE.TAG_H or 18,
    TAG_SIZE = S.TILE.TAG_SIZE or 12,
    CHIP_GAP = 4,                    -- beside each other and between the two rows
    -- The chips' widths of 0.75.0: the least while the client has no width of the word yet (Chip).
    FLAME_W = 78,
    TOTEM_W = 104,
    LOW_W = 80,
    TIDE_W = 86,
}

S.Text({
    ELE_PAGE = { "Elemental", "Elementar" },
    ELE_SEC = { "Class Tile", "Klassenkachel" },
    ELE_SEC_CHIPS = { "Warnings & Mana", "Warnungen & Mana" },
    ELE_PAGE_SUB = { "Lightning Mastery, Chain Lightning and mana", "Blitzschlagbeherrschung, Kettenblitz und Mana" },
    ELE_TILE_NAME = { "Elemental Tile", "Elementar-Kachel" },
    ELE_FLAME_ANCHOR = { "Flame Shock (Ele)", "Flammenschock (Ele)" },
    ELE_TILE = { "Elemental Tile", "Elementar-Kachel" },
    ELE_TILE_TIP = {
        "MASTERY counts down your 15 seconds of Lightning Mastery. FREE CAST is Clearcasting.",
        "MASTERY zählt deine 15 Sekunden Blitzschlagbeherrschung runter. FREE CAST steht für Freizaubern.",
    },
    ELE_AUTO = { "Auto", "Auto" },
    ELE_ON = { "On", "An" },
    ELE_OFF = { "Off", "Aus" },
    ELE_CL_MODE = { "Chain Lightning", "Kettenblitz" },
    ELE_CL_MODE_TIP = {
        "When it lights up outside Lightning Mastery.",
        "Wann er außerhalb von Blitzschlagbeherrschung aufleuchtet.",
    },
    ELE_CL_CC = { "Clearcasting", "Freizaubern" },
    ELE_CL_MANA_OPT = { "By Mana", "Nach Mana" },
    ELE_CL_MANA = { "Chain Lightning above", "Kettenblitz ab" },
    ELE_CL_MANA_TIP = {
        "Mana needed when set to By Mana. At 0% it lights up whenever it's ready.",
        "So viel Mana braucht es bei Nach Mana. Bei 0 % leuchtet er immer, wenn er bereit ist.",
    },
    ELE_FLAME = { "No Flame Shock", "Kein Flammenschock" },
    ELE_FLAME_TIP = { "NO FLAME in combat.", "NO FLAME im Kampf." },
    ELE_FIRE_TOTEM = { "No Fire Totem", "Kein Feuertotem" },
    ELE_FIRE_TOTEM_TIP = {
        "In combat, when neither Searing nor Magma Totem is up.",
        "Im Kampf, wenn weder Verbrennung noch Magma steht.",
    },
    ELE_LOW_MANA = { "Low Mana", "Wenig Mana" },
    ELE_LOW_MANA_TIP = {
        "LOW MANA from 20% down. Time to downrank Lightning Bolt.",
        "LOW MANA ab 20 %. Zeit, Blitzschlag runterzuranken.",
    },
    ELE_MANA_TIDE = { "Mana Tide", "Manaflut" },
    ELE_MANA_TIDE_TIP = {
        "MANA TIDE from 50% mana down, when the totem is ready.",
        "MANA TIDE ab 50 % Mana, wenn das Totem bereit ist.",
    },
})

S.WatchKnown("lightningBolt", "chainLightning", "lightningMastery", "flameShock", "fireNova",
    "manaTideTotem", "searingTotem", "magmaTotem")
S.Watch("chainLightning", C.CL_CD)
S.Watch("lightningMastery", C.LM_CD)
S.Watch("fireNova", C.NOVA_CD)
S.Watch("manaTideTotem", C.TIDE_CD)

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    PLAYER_DEAD = true,
    UNIT_SPELLCAST_SUCCEEDED = true,
    SPELL_UPDATE_COOLDOWN = true,
    PLAYER_TARGET_CHANGED = true,
    PLAYER_TOTEM_UPDATE = true,
    UPDATE_MULTI_CAST_ACTIONBAR = true,
    ACTIONBAR_SLOT_CHANGED = true,
}

local m = S.Module({
    key = "elemental",
    classes = { SHAMAN = true },
    tile = true,
    defaults = {
        eleTile = "auto",
        eleClMode = "mana",
        eleClMana = C.CL_MANA,
        eleFlame = true,
        eleFireTotem = true,
        eleLowMana = true,
        eleManaTide = true,
    },
    events = EVENTS,
})
EL.module = m
S.Want(EVENTS)

local function Db() return ns.db or {} end
local function Num(v) return Plain(v) and type(v) == "number" end

-- A chip (UI.Chip) in `holder` (a frame of the layout template Blizzard demands of what hangs on its
-- container, Blizzard_CustomAuraContainer.lua:317, or a plain one): hollow, an edge in its tone (ember: missing;
-- guard: the mana; now: the tip), the spell's icon, the word 12; as wide as its word as the client draws it (even),
-- the width of 0.75.0 while the client has no width for it yet. Returns the chip (or plaque) and its width.
local function ChipIn(holder, word, tone, decor, fallbackW)
    local UI = ns.UI
    if UI and UI.Chip then
        local chip = UI.Chip(holder, { tone = tone })
        chip:SetAllPoints(holder)
        local natural = chip:SetChip(word, tone, S.SpellTexture and S.SpellTexture(decor) or nil)
        local w = natural > UI.CHIP.TEXT_X + UI.CHIP.PAD_R and 2 * math.ceil(natural / 2) or fallbackW
        holder:SetSize(w, C.TAG_H)
        holder.chip, holder.word, holder.hpTone = chip, chip.word, chip.hpTone
        return holder, w
    end
    -- UI.lua missing until the game restarts: the kit's plaque, as before.
    local K = S.Kit()
    local key = tone == "now" and "swing" or "warn"
    holder:SetSize(fallbackW, C.TAG_H)
    K.PlaqueFill(holder, K.PLAQUES[key])
    local text = K.PlaqueText(holder, word, K.PLAQUES[key], C.TAG_SIZE)
    text:SetPoint("CENTER", 0, K.TEXT_DROP)
    S.DecoratePlaque(holder, text, decor)
    holder.word = text
    return holder, fallbackW
end
EL.ChipIn = ChipIn
local function TF(v)
    if v == true then return "T" elseif v == false then return "F" end
    return "?"
end

local function TileWhy()
    local v = Db().eleTile
    if v == "on" then return true, "option:on" end
    if v == "off" then return false, "option:off" end
    if S.Has("lightningMastery") then return true, "auto:lightningMastery" end
    if S.Has("elementalFocus") then
        if S.Has("maelstromWeapon") or S.Has("stormstrike") then return false, "enhBuild" end
        return true, "auto:elementalFocus"
    end
    if S.Talent("lightningMastery") == nil or S.Talent("elementalFocus") == nil then
        return false, "unread:lightningMastery"
    end
    return false, "noTalent:lightningMastery"
end
function EL.TileOn() return (TileWhy()) end
EL.TileWhy = TileWhy
local function TileOn() return ns.ClassDisplaysEnabled() and EL.TileOn() end

local function ClMode()
    local v = Db().eleClMode
    if v == "clearcast" or v == "off" then return v end
    return "mana"
end
EL.ClMode = ClMode

function m.State()
    local v = Db().eleTile
    if v == "off" then return false, "option:eleTile" end
    if v == "on" then return true, nil end
    if S.Has("lightningMastery") then return true, nil end
    if S.Has("elementalFocus") then
        if S.Has("maelstromWeapon") or S.Has("stormstrike") then return false, "enhBuild" end
        return true, nil
    end
    if S.Talent("lightningMastery") == nil or S.Talent("elementalFocus") == nil then
        return nil, "unread:lightningMastery"
    end
    return false, "noTalent:lightningMastery"
end

local said = {}
local function Say(key, value)
    if said[key] == value then return end
    said[key] = value
    S.Note(m, key .. "=" .. tostring(value))
end
EL.said = said

local errors = 0
local function Fail(err)
    errors = errors + 1
    if ns.NoteError then ns.NoteError("elemental", err) else S.lastError = "elemental: " .. tostring(err) end
end

local function TargetEnemy()
    local okE, exists = pcall(_G.UnitExists, "target")
    if not (okE and Plain(exists) and exists == true) then return false end
    local okA, attack = pcall(_G.UnitCanAttack, "player", "target")
    local okD, dead = pcall(_G.UnitIsDead, "target")
    if not (okA and Plain(attack) and okD and Plain(dead)) then return nil end
    return attack == true and dead ~= true
end

-- ---------------------------------------------------------------------------------------------
-- Fire totem tracking (same Forever-safe pattern as Enhancement.lua).
-- ---------------------------------------------------------------------------------------------
local hasTotemDuration = true
local CALLS = { [66842] = 1, [66843] = 2, [66844] = 3 }
local callFire = {}
local MAX_TOTEMS = 4

local st = {
    lmUntil = nil,
    fireTotemUntil = nil,
    fireTotemRecalled = false,
    shown = false,
    state = "BOLT",
    why = "-",
    lmWhy = "none",
    ccWhy = "none",
    ccTime = nil,
    ccBar = nil,
    flameWhy = "none",
    clManaWhy = "none",
    lowManaWhy = "none",
    tideManaWhy = "none",
    flameArm = "idle",
    totemArm = "idle",
    ccClWhy = "none",
}
EL.state = st

local function FireTotemDuration(kind)
    if kind == "searing" then return 55 end
    if kind == "magma" then return S.Has("trialByFire") and 40 or 20 end
    if kind == "long" then return 300 end
    return nil
end

local function FireTotemKind(id)
    if S.Is("searingTotem", id) then return "searing" end
    if S.Is("magmaTotem", id) then return "magma" end
    if S.Is("flametongueTotem", id) or S.Is("frostResistanceTotem", id) then return "long" end
    return nil
end

local function ReadCallPages()
    if S.Locked() then return end
    local bar = _G.C_ActionBar
    local okI, index = pcall(bar and bar.GetMultiCastBarIndex)
    callFire = {}
    if not (okI and Num(index) and index >= 1) then return end
    local per = Num(_G.NUM_ACTIONBAR_BUTTONS) and _G.NUM_ACTIONBAR_BUTTONS or 12
    local base = (index - 1) * per
    for page = 1, 3 do
        local ok, kind, id = pcall(_G.GetActionInfo, base + (page - 1) * MAX_TOTEMS + FIRE_TOTEM_SLOT)
        if ok and Plain(kind) and Plain(id) then
            if kind == nil then
                callFire[page] = false
            elseif kind == "spell" and Num(id) then
                callFire[page] = FireTotemKind(id) or "other"
            end
        end
    end
end

local function SyncFireTotemOOC(now)
    if S.Locked() then return end
    local get = _G.GetTotemInfo
    if type(get) ~= "function" then return end
    local ok, have, _, start, dur = pcall(get, FIRE_TOTEM_SLOT)
    if not ok or not Plain(have) or type(have) ~= "boolean" then return end
    if not have then st.fireTotemUntil = nil; return end
    if Plain(start) and Plain(dur) and type(start) == "number" and type(dur) == "number" and dur > 0 and (start + dur) > now then
        st.fireTotemUntil = start + dur
        st.fireTotemRecalled = false
    else
        st.fireTotemUntil = nil
    end
end

local function FireTotemUp()
    local now = ns.Now()
    local getDur = _G.GetTotemDuration
    if hasTotemDuration and type(getDur) == "function" then
        local ok, d = pcall(getDur, FIRE_TOTEM_SLOT)
        local okZ, zero = false, nil
        if ok and d ~= nil and Plain(d) and type(d) == "table" and type(d.IsZero) == "function" then
            okZ, zero = pcall(d.IsZero, d)
        end
        if not ok or (d ~= nil and Plain(d) and type(d) == "table" and not okZ) then
            hasTotemDuration = false
        elseif d == nil then
            return false
        elseif okZ and not Plain(zero) then
            if st.fireTotemRecalled then return false end
            if st.fireTotemUntil and now > st.fireTotemUntil + 2 then return false end
            return true
        elseif okZ and type(zero) == "boolean" then
            return not zero
        end
    end
    local get = _G.GetTotemInfo
    if type(get) == "function" then
        local ok, have, _, start, dur = pcall(get, FIRE_TOTEM_SLOT)
        if ok and Plain(have) and type(have) == "boolean" then
            if not have then return false end
            if Plain(start) and Plain(dur) and type(start) == "number" and type(dur) == "number" and dur > 0 then
                return (start + dur) > now
            end
            return false
        end
    end
    return not st.fireTotemRecalled and st.fireTotemUntil ~= nil and st.fireTotemUntil > now
end
EL.FireTotemUp = FireTotemUp

-- ---------------------------------------------------------------------------------------------
-- Native UnitPowerPercent step curves (zero secret reads):
--   * clManaCurve:   Mana >= eleClMana (default 0.20) -> 1, else 0
--   * lowManaCurve:  Mana <= 0.20 -> 1, else 0
--   * tideManaCurve: Mana <= 0.50 -> 1, else 0
-- ---------------------------------------------------------------------------------------------
local clCurve, clFloor, lowCurve, tideCurve
local function MinCurve(floor)
    local util = _G.C_CurveUtil
    local step = _G.Enum and _G.Enum.LuaCurveType and _G.Enum.LuaCurveType.Step
    if not (util and type(util.CreateCurve) == "function" and step) then return nil, "no C_CurveUtil" end
    if clCurve and clFloor == floor then return clCurve end
    local ok, cv = pcall(function()
        local c = util.CreateCurve()
        c:SetType(step)
        c:AddPoint(0, floor <= 0 and 1 or 0)
        if floor > 0 then c:AddPoint(floor, 1) end
        c:AddPoint(1, 1)
        return c
    end)
    if not ok then return nil, "curve refused" end
    clCurve, clFloor = cv, floor
    return clCurve
end

local function CapCurve(cache, cap)
    if cache then return cache end
    local util = _G.C_CurveUtil
    local step = _G.Enum and _G.Enum.LuaCurveType and _G.Enum.LuaCurveType.Step
    if not (util and type(util.CreateCurve) == "function" and step) then return nil, "no C_CurveUtil" end
    local ok, cv = pcall(function()
        local c = util.CreateCurve()
        c:SetType(step)
        c:AddPoint(0, 1)
        c:AddPoint(cap, 1)
        c:AddPoint(math.min(1, cap + 0.001), 0)
        c:AddPoint(1, 0)
        return c
    end)
    if not ok then return nil, "curve refused" end
    return cv
end

local function EvalMana(cv)
    local get = _G.UnitPowerPercent
    if type(get) ~= "function" then return nil, "no UnitPowerPercent" end
    local pMana = _G.Enum and _G.Enum.PowerType and _G.Enum.PowerType.Mana or 0
    local ok, val = pcall(get, "player", pMana, false, cv)
    if not ok then return nil, "power refused" end
    return val
end

-- ---------------------------------------------------------------------------------------------
-- Native AuraContainers: Lightning Mastery (16166), Clearcasting (16246), Clearcasting CL glow
-- (16246 in its own outer wrapper t.ccClWrap so combat never touches any AuraButton child,
-- matching Mage.lua:608-645 for Forever 16001 DenyTaintedAccessWhenAurasAreSecret), and missing
-- Flame Shock. Built out of combat only; in combat only outer addon wrapper alpha changes.
-- ---------------------------------------------------------------------------------------------
local function AurasRestricted()
    if S.Locked() then return true end
    local actions = _G.C_RestrictedActions
    if actions and actions.IsAddOnRestrictionActive and _G.Enum and _G.Enum.AddOnRestrictionType then
        local ok, active = pcall(actions.IsAddOnRestrictionActive, _G.Enum.AddOnRestrictionType.Combat)
        if ok and Plain(active) and active == true then return true end
    end
    local secrets = _G.C_Secrets
    if secrets and type(secrets.ShouldAurasBeSecret) == "function" then
        local ok, secret = pcall(secrets.ShouldAurasBeSecret)
        if not ok or not Plain(secret) or secret == true then return true end
    end
    return false
end

local ccGlowRetry = false
local function SyncCcClGlow(t, glowKind, color)
    local gates = t and t.ccClGates
    if not gates or #gates == 0 then return end
    local key = glowKind .. color
    if t.ccClGlowKey == key then return end
    if AurasRestricted() then
        if not S.Locked() and not ccGlowRetry and ns.After then
            ccGlowRetry = true
            ns.After(1, function()
                ccGlowRetry = false
                SyncCcClGlow(t, S.GlowKind(), S.GlowColor())
            end)
        end
        return
    end
    local allOk = true
    for i = 1, #gates do
        if not pcall(gates[i].pick, glowKind, color) then allOk = false end
    end
    if allOk then
        t.ccClGlowKey = key
    elseif not ccGlowRetry and ns.After then
        ccGlowRetry = true
        ns.After(1, function()
            ccGlowRetry = false
            SyncCcClGlow(t, S.GlowKind(), S.GlowColor())
        end)
    end
end

local Update -- forward declaration for retries and chip callbacks
local ccRetry = false
local oocCc = S.OocPlaque({
    group = "EleClearcastOOC", rankKey = "elementalFocusBuff", word = "FREE CAST", palette = "swing",
    level = 10, width = C.PLATE_W,
    onRetry = function() Update(ns.Now()) end,
})
EL.oocCc = oocCc
local function AttachOverlay(t, field, groupName, rankKey, wordText, plaqueKey, level, whyField, timed)
    if t[field .. "Built"] or t[field .. "Failed"] then return end
    if S.Locked() or (timed and S.AurasClosed and S.AurasClosed()) then
        t[field .. "Pending"] = true
        if timed and not S.Locked() and not ccRetry and ns.After then
            ccRetry = true
            ns.After(1, function()
                ccRetry = false
                if t[field .. "Pending"] then
                    AttachOverlay(t, field, groupName, rankKey, wordText, plaqueKey, level, whyField, timed)
                end
            end)
        end
        return
    end
    t[field .. "Pending"] = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t[field .. "Failed"], st[whyField] = true, whyA; return end
    local K = S.Kit()
    local ids = {}
    for _, id in ipairs(S.RANKS[rankKey]) do ids[id] = true end
    local ok, err = pcall(function()
        local wrap = CreateFrame("Frame", nil, t.parent)
        S.PlacePlaque(wrap, t.parent)
        wrap:SetSize(C.PLATE_W, K.BADGE_H)
        wrap:SetFrameLevel(t.parent:GetFrameLevel() + level)
        wrap:Show()
        wrap:SetAlpha(0)
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetSize(1, 1)
        box:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraGroup(groupName, "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                if timed and S.BindTimedPlaque then
                    local _, okTime, okBar = S.BindTimedPlaque(b, wrap, wordText, plaqueKey, { width = C.PLATE_W })
                    st.ccTime, st.ccBar = okTime, okBar
                else
                    local face = CreateFrame("Frame", nil, b, "DisableUntrustedLayoutScriptsTemplate")
                    face:SetAllPoints(wrap)
                    face:SetFrameLevel(wrap:GetFrameLevel() + 1)
                    K.PlaqueFill(face, K.PLAQUES[plaqueKey])
                    local word = K.PlaqueText(face, wordText, K.PLAQUES[plaqueKey], K.BADGE_SIZE)
                    word:SetPoint("CENTER", 0, K.TEXT_DROP)
                    if K.FitPlaque then K.FitPlaque(word) end
                end
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        t[field .. "Wrap"], t[field .. "Box"] = wrap, box
    end)
    if not ok then
        t[field .. "Failed"], st[whyField] = true, tostring(err):sub(1, 32)
        S.RetryField(t, field, function() AttachOverlay(t, field, groupName, rankKey, wordText, plaqueKey, level, whyField, timed) end)
        return
    end
    t[field .. "Built"], st[whyField] = true, "built"
end

-- Dedicated outer addon wrapper + 1x1 AuraContainer for the Clearcasting (16246) Chain Lightning highlight.
-- In combat only S.Visible(t.ccClWrap, on) changes alpha on our own outer frame; AuraButton children are never touched.
local function AttachClearcastClGlow(t)
    if t.ccClBuilt or t.ccClFailed or not t.right then return end
    if S.Locked() then t.ccClPending = true; return end
    t.ccClPending = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t.ccClFailed, st.ccClWhy = true, whyA; return end
    local K = S.Kit()
    local ids = {}
    for _, id in ipairs(S.RANKS.elementalFocusBuff) do ids[id] = true end
    local ok, err = pcall(function()
        local wrap = CreateFrame("Frame", nil, t.parent)
        wrap:SetAllPoints(t.right)
        wrap:SetFrameLevel(t.right:GetFrameLevel() + 4)
        wrap:Show()
        wrap:SetAlpha(0)
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetSize(1, 1)
        box:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraGroup("EleClearcastCL", "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                local host = CreateFrame("Frame", nil, b, "DisableUntrustedLayoutScriptsTemplate")
                host:SetAllPoints(wrap)
                host:SetFrameLevel(wrap:GetFrameLevel() + 1)
                local _, ccPick = K.Glow(host, b.AddAuraShownAnimation and b or nil, C.ICON, C.H)
                local gk, gc = S.GlowKind(), S.GlowColor()
                ccPick(gk, gc)
                t.ccClGates = t.ccClGates or {}
                t.ccClGates[#t.ccClGates + 1] = { pick = ccPick }
                t.ccClGlowKey = gk .. gc
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        t.ccClWrap, t.ccClBox = wrap, box
    end)
    if not ok then
        t.ccClFailed, st.ccClWhy = true, tostring(err):sub(1, 32)
        S.RetryField(t, "ccCl", function() AttachClearcastClGlow(t) end)
        return
    end
    t.ccClBuilt, st.ccClWhy = true, "built"
end

local function FlameOn()
    return TileOn() and Db().eleFlame ~= false and S.Knows("flameShock") ~= false
end
EL.FlameOn = FlameOn

local flameChip
local function RelayoutEle()
    if S.Locked() then return end
    if EL._tile and EL._tile.Lay then EL._tile.Lay() end
end
flameChip = S.ChipAnchor({
    key = "eleFlame", label = L.ELE_FLAME_ANCHOR, class = "SHAMAN", ownerKey = "eleTile", module = m,
    x = 0, y = S.CHIP_Y, w = C.FLAME_W, h = C.TAG_H,
    word = "NO FLAME", decor = "flameShock",
    group = "EleFlameShock", unit = "target", filter = "HARMFUL|PLAYER", ranks = "flameShock",
    enabled = FlameOn,
    onMove = RelayoutEle,
    onUnlock = function(on)
        if on or flameChip.frame then Update(ns.Now()) end
    end,
})
EL.flame, EL.flameAnchor = flameChip, flameChip.anchor

-- ---------------------------------------------------------------------------------------------
-- Tile construction (shared S.TILE Row geometry).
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
        readyWrap:SetAlpha(0)
        local manaWrap = CreateFrame("Frame", nil, readyWrap)
        manaWrap:SetAllPoints(f)
        manaWrap:SetAlpha(0)
        f.glowReady, f.glowMana = readyWrap, manaWrap
        glowParent = manaWrap
    end
    local top, pick = K.Glow(glowParent, nil, C.ICON, C.H)
    f.glowTop, f.glow = top, pick
    pick("none")
    return f
end

-- A chip of the addon's own (NO FIRE TOTEM, LOW MANA, MANA TIDE): the outer frame's alpha shows it, the inner one's
-- the game's mana curve where it has one.
local function BuildChip(parent, w, label, tone, spellKey)
    local outer = CreateFrame("Frame", nil, parent)
    outer:Show()
    outer:SetAlpha(0)
    local inner = CreateFrame("Frame", nil, outer)
    inner:SetAlpha(1)
    local _, cw = ChipIn(inner, label, tone, spellKey, w)
    outer:SetSize(cw, C.TAG_H)
    inner:ClearAllPoints()
    inner:SetAllPoints(outer)
    return { outer = outer, inner = inner, word = inner.word, w = cw, tone = tone }
end

local function BuildTile(parent, isSample)
    local K = S.Kit()
    if not K then return nil end
    local t = { parent = parent, isSample = isSample }
    K.Solid(parent, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
    local middle = K.Solid(parent, "BORDER", INK)
    middle:SetPoint("TOPLEFT", C.ICON + 1, -1)
    middle:SetPoint("BOTTOMRIGHT", -(C.ICON + 1), 1)
    t.left = Field(parent, "TOPLEFT", 0, false)
    t.right = Field(parent, "TOPRIGHT", 0, not isSample)

    -- Lightning Mastery's 15 s in the left field's middle and its foot line
    -- in gold: the active MASTERY burst window.
    t.seconds = S.FieldTime(t.left)
    t.run = S.FieldRun(t.left, "now")
    S.SetTime(t.left, nil)

    t.plates = {}
    for _, kind in ipairs({ "wait", "twist", "swing" }) do
        local plate, text = K.Plate(parent, K.PLAQUES[kind], "", C.PLATE_W, K.BADGE_H, K.BADGE_SIZE)
        S.PlacePlaque(plate, parent)
        plate:SetFrameLevel(parent:GetFrameLevel() + 6)
        plate:Hide()
        t.plates[kind] = { plate = plate, text = text }
    end

    -- Native mana-gated CL overlay plaque (between base plaque +6 and Clearcasting +10 / LM +12).
    if not isSample then
        local clReady = CreateFrame("Frame", nil, parent)
        S.PlacePlaque(clReady, parent)
        clReady:SetSize(C.PLATE_W, K.BADGE_H)
        clReady:SetFrameLevel(parent:GetFrameLevel() + 8)
        clReady:SetAlpha(0)
        local clMana = CreateFrame("Frame", nil, clReady)
        clMana:SetAllPoints(clReady)
        clMana:SetAlpha(0)
        K.PlaqueFill(clMana, K.PLAQUES.twist)
        local clWord = K.PlaqueText(clMana, "CHAIN", K.PLAQUES.twist, K.BADGE_SIZE)
        clWord:SetPoint("CENTER", 0, K.TEXT_DROP)
        if K.FitPlaque then K.FitPlaque(clWord) end
        t.clReadyWrap, t.clManaWrap = clReady, clMana
    end

    -- No marks under the plaque (they only doubled the fields' "ready").

    -- Optional Fire Nova beside the tile (when learned), on one band with it; no NOVA label (a static name).
    local nova = S.Field(parent, C.H)
    local nTop, nPick = K.Glow(nova, nil, C.H, C.H)
    nova.glowTop, nova.glow = nTop, nPick
    nPick("none")
    nova.label = false   -- no label; the options' stage asks for one
    nova:Hide()
    t.nova = nova
    t.band = ns.UI and ns.UI.Band and ns.UI.Band(parent) or nil

    if not isSample then
        -- Missing: ember; the mana: guard (a resource); Mana Tide to drop: a tip in gold, hollow
        -- (filled means now, and that on the tile alone).
        t.fireTotemChip = BuildChip(parent, C.TOTEM_W, "NO FIRE TOTEM", "miss", "searingTotem")
        t.lowManaChip = BuildChip(parent, C.LOW_W, "LOW MANA", "guard", "lightningBolt")
        t.tideChip = BuildChip(parent, C.TIDE_W, "MANA TIDE", "now", "manaTideTotem")
    end

    function t.Lay()
        local side, up = S.GlowRoom(C.ICON, C.H)
        local w = math.max(C.W, 2 * C.ICON + C.PLATE_W + 2 * side)
        parent:SetSize(w, C.H)
        t.width = w
        t.layKind = S.GlowKind()
        t.belowGap = math.max(4, up)
        local novaSide = S.GlowRoom(C.H, C.H)
        t.novaGap = side + novaSide
        t.dockMode = S.AttachSide(t.nova, parent, t.novaGap, not isSample and t.novaAnchor or nil)
        if t.band then
            if t.dockMode == "free" and not isSample then
                t.band:Hide()
                t.bandOn = false
            elseif t.dockMode == "left" then
                t.band:Span(t.nova, t.right)
                local bandOn = t.nova:IsShown() == true
                t.band.key:SetShown(bandOn); t.band.ink:SetShown(bandOn)
                t.bandOn = bandOn
            else
                t.band:Span(t.left, t.nova)
                local bandOn = t.nova:IsShown() == true
                t.band.key:SetShown(bandOn); t.band.ink:SetShown(bandOn)
                t.bandOn = bandOn
            end
        end

        if not isSample and not S.Locked() then
            local db = Db()
            local row1, row2 = {}, {}
            if t.fireTotemChip and db.eleFireTotem ~= false then row1[#row1 + 1] = { f = t.fireTotemChip.outer, w = t.fireTotemChip.w } end
            if t.lowManaChip and db.eleLowMana ~= false then row2[#row2 + 1] = { f = t.lowManaChip.outer, w = t.lowManaChip.w } end
            if t.tideChip and db.eleManaTide ~= false and S.Has("manaTideTotem") then
                row2[#row2 + 1] = { f = t.tideChip.outer, w = t.tideChip.w }
            end
            local function RowWidth(items)
                local total = 0
                for i, it in ipairs(items) do total = total + it.w + (i > 1 and C.CHIP_GAP or 0) end
                return total
            end
            local function PlaceRow(items, yOff)
                local total = RowWidth(items)
                local x = -math.floor(total / 2)
                for _, it in ipairs(items) do
                    it.f:ClearAllPoints()
                    it.f:SetPoint("TOP", parent, "BOTTOM", x + it.w / 2, -yOff)
                    x = x + it.w + C.CHIP_GAP
                end
            end
            local w1, w2 = RowWidth(row1), RowWidth(row2)
            local drop1 = (#row1 > 0 and t.anchor) and S.ChipClearDrop(t.anchor, w1, up, "SHAMAN") or t.belowGap
            local drop2Start = #row1 > 0 and (drop1 + C.TAG_H + C.CHIP_GAP) or up
            local drop2 = (#row2 > 0 and t.anchor) and S.ChipClearDrop(t.anchor, w2, drop2Start, "SHAMAN") or drop2Start
            t.totemDrop1, t.totemDrop2, t.totemW1, t.totemW2 = drop1, drop2, w1, w2
            PlaceRow(row1, drop1)
            PlaceRow(row2, drop2)
            t.chipFT = db.eleFireTotem ~= false
            t.chipLM, t.chipMT, t.chipHMT = db.eleLowMana ~= false, db.eleManaTide ~= false, S.Has("manaTideTotem")
        end
        return w
    end

    if not isSample then
        AttachOverlay(t, "lm", "EleLM", "lightningMastery", "MASTERY", "twist", 12, "lmWhy")
        AttachOverlay(t, "cc", "EleClearcast", "elementalFocusBuff", "FREE CAST", "swing", 10, "ccWhy", true)
        AttachClearcastClGlow(t)
    end
    t.Lay()
    return t
end
EL.BuildTile = BuildTile

local function Relay(t)
    if not S.Locked() and t.Lay then
        local db = Db()
        local ft, lm, mt, hmt = db.eleFireTotem ~= false,
            db.eleLowMana ~= false, db.eleManaTide ~= false, S.Has("manaTideTotem")
        local chipChanged = not t.isSample and (t.chipFT ~= ft or t.chipLM ~= lm or t.chipMT ~= mt or t.chipHMT ~= hmt)
        local dropChanged = false
        if not t.isSample and t.anchor then
            local _, up = S.GlowRoom(C.ICON, C.H)
            local w1, w2 = t.totemW1 or 0, t.totemW2 or 0
            local d1 = w1 > 0 and S.ChipClearDrop(t.anchor, w1, up, "SHAMAN") or math.max(4, up)
            local d2Start = w1 > 0 and (d1 + C.TAG_H + C.CHIP_GAP) or up
            local d2 = w2 > 0 and S.ChipClearDrop(t.anchor, w2, d2Start, "SHAMAN") or d2Start
            dropChanged = (w1 > 0 and t.totemDrop1 ~= d1) or (w2 > 0 and t.totemDrop2 ~= d2)
        end
        if t.layKind ~= S.GlowKind() or t.dockMode ~= S.SideDockMode(t.novaAnchor) or chipChanged or dropChanged then
            local w = t.Lay()
            if t.anchor then t.anchor.w = w end
            t.chipFT, t.chipLM, t.chipMT, t.chipHMT = ft, lm, mt, hmt
        end
    end
    SyncCcClGlow(t, S.GlowKind(), S.GlowColor())
end

local function ApplyManaGates(t, show, lmActive, clReady)
    local db = Db()
    local mode = ClMode()
    local floor = tonumber(db.eleClMana) or C.CL_MANA
    -- Chain Lightning highlight gate: paused during Lightning Mastery (defaults.siml PR #1425: single target casts
    -- Lightning Bolt during LM; right field stays lit for 2-3+ target cleave without forcing a CL glow), otherwise
    -- mana-gated on cooldown ("mana" default), Clearcasting-coupled ("clearcast"), or off ("off").
    if t.clReadyWrap and t.clManaWrap then
        local function ClearCL()
            if t._clZero ~= true then
                t.clReadyWrap:SetAlpha(0)
                if t.right.glowReady then t.right.glowReady:SetAlpha(0) end
                t._clZero = true
            end
        end
        if not show then
            ClearCL()
            if t.ccClWrap then S.Visible(t.ccClWrap, false) end
            st.clManaWhy = "hidden"
        elseif lmActive then
            -- Base plaque shows MASTERY and left field glows; suppress CL overlay and right-field CL glow.
            ClearCL()
            if t.ccClWrap then S.Visible(t.ccClWrap, false) end
            st.clManaWhy = "lm:off"
        elseif mode == "off" then
            ClearCL()
            if t.ccClWrap then S.Visible(t.ccClWrap, false) end
            st.clManaWhy = "option"
        elseif mode == "clearcast" then
            ClearCL()
            if clReady then
                if t.ccClFailed then
                    if t.ccClWrap then S.Visible(t.ccClWrap, false) end
                    st.clManaWhy = "cc:" .. tostring(st.ccClWhy)
                else
                    if t.ccClWrap then S.Visible(t.ccClWrap, true) end
                    st.clManaWhy = t.ccClBuilt and "cc:armed" or "cc:pending"
                end
            else
                if t.ccClWrap then S.Visible(t.ccClWrap, false) end
                st.clManaWhy = "cd"
            end
        elseif clReady then
            if t.ccClWrap then S.Visible(t.ccClWrap, false) end
            local cv, why = MinCurve(floor)
            local val, eWhy
            if cv then val, eWhy = EvalMana(cv) end
            why = why or eWhy
            if why then
                ClearCL()
                st.clManaWhy = why
            else
                local okSet = pcall(t.clManaWrap.SetAlpha, t.clManaWrap, val)
                t._clZero = not okSet
                t.clReadyWrap:SetAlpha(okSet and 1 or 0)
                if t.right.glowReady and t.right.glowMana then
                    t.right.glowReady:SetAlpha(okSet and 1 or 0)
                    if okSet then pcall(t.right.glowMana.SetAlpha, t.right.glowMana, val) end
                end
                st.clManaWhy = okSet and "armed" or "alphaRefused"
            end
        else
            ClearCL()
            if t.ccClWrap then S.Visible(t.ccClWrap, false) end
            st.clManaWhy = "cd"
        end
    end
    -- Low Mana (<= 20%) chip.
    if t.lowManaChip then
        if show and db.eleLowMana ~= false then
            local cv, why = CapCurve(lowCurve, C.LOW_MANA)
            lowCurve = cv or lowCurve
            local val, eWhy
            if cv then val, eWhy = EvalMana(cv) end
            why = why or eWhy
            if why then
                S.Visible(t.lowManaChip.outer, false)
                st.lowManaWhy = why
            else
                local okSet = pcall(t.lowManaChip.inner.SetAlpha, t.lowManaChip.inner, val)
                S.Visible(t.lowManaChip.outer, okSet)
                st.lowManaWhy = okSet and "armed" or "alphaRefused"
            end
        else
            S.Visible(t.lowManaChip.outer, false)
            st.lowManaWhy = db.eleLowMana == false and "option" or "idle"
        end
    end
    -- Mana Tide Totem (<= 50% AND castable) chip.
    if t.tideChip then
        local wantTide = show and db.eleManaTide ~= false and S.Has("manaTideTotem") and S.Castable("manaTideTotem")
        if wantTide then
            local cv, why = CapCurve(tideCurve, C.TIDE_MANA)
            tideCurve = cv or tideCurve
            local val, eWhy
            if cv then val, eWhy = EvalMana(cv) end
            why = why or eWhy
            if why then
                S.Visible(t.tideChip.outer, false)
                st.tideManaWhy = why
            else
                local okSet = pcall(t.tideChip.inner.SetAlpha, t.tideChip.inner, val)
                S.Visible(t.tideChip.outer, okSet)
                st.tideManaWhy = okSet and "armed" or "alphaRefused"
            end
        else
            S.Visible(t.tideChip.outer, false)
            st.tideManaWhy = db.eleManaTide == false and "option" or (not S.Has("manaTideTotem") and "noTalent")
                or (not show and "idle") or "cd"
        end
    end
end

local function Paint(t, d)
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
    S.Lit(t.left, d.leftLit == true)
    S.Lit(t.right, d.rightLit == true)
    if t.nova then
        local novaOn = d.novaShown == true
        if t.novaShown ~= novaOn then t.nova:SetShown(novaOn); t.novaShown = novaOn end
        S.Lit(t.nova, d.novaLit == true)
        -- The band shows with the docked Fire Nova only (its gap); shown or hidden, never laid in a fight.
        local bandOn = novaOn and (t.dockMode ~= "free" or t.isSample == true)
        if t.band and t.band.first and t.bandOn ~= bandOn then
            t.band.key:SetShown(bandOn); t.band.ink:SetShown(bandOn)
            t.bandOn = bandOn
        end
    end
    Relay(t)
    local glowKind, color = S.GlowKind(), S.GlowColor()
    if t.glowPrevL ~= d.glowL or t.glowPrevR ~= d.glowR or t.glowPrevN ~= d.glowN or t.glowPrevK ~= glowKind or t.glowPrevC ~= color then
        t.glowL = d.glowL and glowKind or "none"
        t.glowR = d.glowR and glowKind or "none"
        t.glowN = d.glowN and glowKind or "none"
        t.left.glow(t.glowL, color)
        t.right.glow(t.glowR, color)
        if t.nova then t.nova.glow(t.glowN, color) end
        t.glowPrevL, t.glowPrevR, t.glowPrevN, t.glowPrevK, t.glowPrevC = d.glowL, d.glowR, d.glowN, glowKind, color
    end
    if d.lmLeft and d.lmLeft > 0 then
        S.SetTime(t.left, d.lmLeft)
        S.SetRun(t.left, d.lmLeft / C.LM_DUR, "now")
    else
        S.SetTime(t.left, nil)
        S.SetRun(t.left, nil)
    end
end
EL.Paint = Paint

-- Placed below enhTile (-248) so Shaman default anchors never collide.
local anchor = S.Anchor("eleTile", L.ELE_TILE_NAME, 0, -296, C.W, C.H)
anchor.module = m
anchor.enabled = TileOn
anchor.OnMove = RelayoutEle
-- Automatic independent chips sit above this stack. Only attached rows
-- reserve space below it, without asking the stack for its own position.
local function RowDepth(class)
    local db = Db()
    local _, up = S.GlowRoom(C.ICON, C.H)
    local reach = S.ChipBottomExtra(anchor, class)
    local hasRow1 = db.eleFireTotem ~= false
    local hasRow2 = db.eleLowMana ~= false or (db.eleManaTide ~= false and S.Has("manaTideTotem"))
    local t = EL._tile
    local w1 = (t and t.totemW1 and t.totemW1 > 0) and t.totemW1 or (hasRow1 and 96 or 0)
    local w2 = (t and t.totemW2 and t.totemW2 > 0) and t.totemW2 or (hasRow2 and 96 or 0)
    local d1 = hasRow1 and S.ChipClearDrop(anchor, w1, up, class) or math.max(4, up)
    if hasRow1 then
        local r1 = d1 + C.TAG_H
        if r1 > reach then reach = r1 end
    end
    if hasRow2 then
        local d2Start = hasRow1 and (d1 + C.TAG_H + C.CHIP_GAP) or up
        local r2 = S.ChipClearDrop(anchor, w2, d2Start, class) + C.TAG_H
        if r2 > reach then reach = r2 end
    end
    return reach
end
anchor.bottomExtra = function() return RowDepth("SHAMAN") end
anchor.attachedDepth = RowDepth
EL.anchor = anchor
local novaAnchor = S.SideAnchor("eleNovaDock", L.ANCHOR_SIDE_NOVA or "Fire Nova", 120, -296, C.H, C.H, m, TileOn)
EL.novaAnchor = novaAnchor

local tile, unlocked

local function Tile()
    if tile then return tile end
    if not (S.Active(m) and TileOn()) then return nil end
    if S.Locked() then return nil end
    local f = S.AnchorFrame(anchor)
    tile = BuildTile(f, false)
    if tile then
        EL._tile = tile
        tile.frame = f
        tile.anchor = anchor
        tile.novaAnchor = novaAnchor
        tile.Lay()
        anchor.w = tile.width
        local okTex, tex = pcall(C_Spell and C_Spell.GetSpellTexture, 16166)
        if okTex and Plain(tex) and tex then tile.left.icon:SetTexture(tex) else S.SetIcon(tile.left, "lightningBolt") end
        S.SetIcon(tile.right, "chainLightning")
        if tile.nova then S.SetIcon(tile.nova, "fireNova") end
        S.Visible(f, false)
    end
    return tile
end
EL.Tile = Tile

local function Sweeps()
    if not tile or not ns.ClassDisplaysOn() then return end
    if tile.left and tile.left.cooldown then tile.sweepL = S.Sweep(tile.left.cooldown, "lightningMastery") end
    if tile.right and tile.right.cooldown then tile.sweepR = S.Sweep(tile.right.cooldown, "chainLightning") end
    if tile.nova and tile.nova.cooldown then tile.sweepN = S.Sweep(tile.nova.cooldown, "fireNova") end
end

local dec = {}
local function Decide(now)
    local lmLeft = st.lmUntil and math.max(0, st.lmUntil - now) or 0
    if st.lmUntil and lmLeft <= 0 then st.lmUntil = nil end
    local lmActive = lmLeft > 0
    local lmReady = S.Has("lightningMastery") and S.Castable("lightningMastery")
    local clReady = S.Knows("chainLightning") ~= false and S.Castable("chainLightning")
    local novaKnown = S.Knows("fireNova") == true
    local needTotem = novaKnown or Db().eleFireTotem ~= false
    local totemUp = needTotem and FireTotemUp() or false
    local novaReady = novaKnown and totemUp and S.Castable("fireNova")
    dec.state = lmActive and "MASTERY" or "BOLT"
    dec.palette = lmActive and "twist" or "wait"
    dec.leftLit = lmActive or lmReady
    dec.rightLit = lmActive or clReady
    dec.dot1 = lmActive or lmReady
    dec.dot2 = lmActive or clReady
    dec.glowL = lmActive
    dec.glowR = (not lmActive) and clReady and ClMode() == "mana"
    dec.glowN = false
    dec.lmLeft = lmLeft
    dec.lmActive = lmActive
    dec.clReady = clReady
    dec.novaShown = novaKnown
    dec.novaLit = novaReady == true
    dec.totemUp = totemUp
    dec.why = lmActive and "lm:window" or (clReady and "cl:ready" or "cl:cd")
    return dec
end
EL.Decide = Decide

local function UpdateFlame(on)
    local db = Db()
    local want = on and db.eleFlame ~= false and S.Knows("flameShock") ~= false
    local enemy = (want and S.inCombat) and TargetEnemy() or nil
    local showLive, winShown, pvpPaused = flameChip.Apply(want, enemy == true)
    st.flameWhy = flameChip.why
    local reason
    if showLive then
        reason = "armed"
    elseif not want then
        if db.eleFlame == false then reason = "option"
        elseif S.Knows("flameShock") == false then reason = "noSpell"
        else reason = "tileOff" end
    elseif not S.inCombat then
        reason = "ooc"
    elseif pvpPaused then
        reason = "pvp"
    elseif flameChip.win == nil then
        reason = flameChip.pending and "fight" or (flameChip.failed and "failed" or "unbuilt")
    elseif not winShown then
        reason = "fight"
    elseif enemy == nil then
        reason = "target?"
    else
        reason = "noEnemy"
    end
    st.flameArm = reason
    flameChip.armWhy = reason
    Say("noFlame", reason)
end

local function SyncOocClearcast(t, on)
    local db = Db()
    local optOn = db.clearcastOoc == true
    -- If both Enhancement and Elemental tiles are manually forced on, let Enhancement own the single OOC FREE CAST badge.
    local enhOwns = optOn and on and ns.Enhancement and ns.Enhancement.TileOn and ns.Enhancement.TileOn() == true
        and db.enhClearcast ~= false
    local arm = oocCc.Sync(t and t.parent, on and not enhOwns, optOn, unlocked, enhOwns and "enhOwns" or "tileOff")
    Say("oocCc", arm)
end

local unlockDec = {
    state = "MASTERY", palette = "twist", leftLit = true, rightLit = true,
    dot1 = true, dot2 = true, glowL = true, glowR = false, glowN = false,
    lmLeft = 11.4, novaShown = true, novaLit = true,
}

Update = function(now)
    now = now or ns.Now()
    if not S.Active(m) then return end
    local db = Db()
    local on = TileOn()
    local t = tile or (on and Tile()) or nil
    local enabled, routine = ns.ClassDisplaysEnabled(db), ns.ClassDisplaysOn(db)
    if enabled and st.disabled and FlameOn() then flameChip.RefreshTarget() end
    if routine and st.paused then Sweeps() end
    st.disabled, st.paused = not enabled, not routine
    if t then
        local show = on and S.inCombat
        st.shown = show
        if show then
            local d = Decide(now)
            if d.state ~= st.state or d.why ~= st.why then
                st.state, st.why = d.state, d.why
                Say("tile", d.state .. " " .. d.why)
            end
            Paint(t, d)
            if t.lmWrap then S.Visible(t.lmWrap, true) end
            if t.ccWrap then S.Visible(t.ccWrap, not d.lmActive) end
            ApplyManaGates(t, true, d.lmActive, d.clReady)
            if t.fireTotemChip then
                local knowsFire = S.Knows("searingTotem") ~= false or S.Knows("magmaTotem") ~= false
                local showTotem = db.eleFireTotem ~= false and knowsFire and not d.totemUp
                S.Visible(t.fireTotemChip.outer, showTotem)
                st.totemArm = showTotem and "missing" or (db.eleFireTotem == false and "option") or "up"
                Say("fireTotem", st.totemArm)
            end
            S.Visible(t.frame, true)
        else
            if t.lmWrap then S.Visible(t.lmWrap, false) end
            if t.ccWrap then S.Visible(t.ccWrap, false) end
            ApplyManaGates(t, false, false, false)
            if t.fireTotemChip then S.Visible(t.fireTotemChip.outer, false) end
            if unlocked and on then
                unlockDec.novaShown = S.Knows("fireNova") ~= false
                Paint(t, unlockDec)
                S.Visible(t.frame, true)
            else
                S.Visible(t.frame, false)
                Relay(t)
            end
        end
    else
        st.shown = false
    end
    SyncOocClearcast(t, on)
    UpdateFlame(on)
end
EL.Update = Update

anchor.OnUnlock = function(on)
    unlocked = on == true
    if S.inCombat then return end
    local ok, err = pcall(Update, ns.Now())
    if not ok then Fail(err) end
end

local driver = CreateFrame("Frame")
driver:Hide()
EL.driver = driver
local acc = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    local step = st.lmUntil ~= nil and C.TICK or 0.2
    if acc < step then return end
    acc = 0
    if not (ns.db and S.Active(m) and S.inCombat) then driver:Hide(); return end
    local on = TileOn()
    local ok, err = pcall(Update, ns.Now())
    if not ok then Fail(err) end
    if not on then driver:Hide() end
end)
local function Drive(on) if on and TileOn() then driver:Show() else driver:Hide() end end
function m.OnOptionCombat()
    Drive(S.inCombat)
    local ok, err = pcall(Update, ns.Now())
    if not ok then Fail(err) end
end

function m.WantsEvent(_, event)
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_DEAD" then return true end
    return EL.TileOn() or st.lmUntil ~= nil
end

function m.OnEvent(_, event, a1, a2, a3, a4)
    -- Own casts and death still determine a running Mastery window and
    -- whether Chain Lightning starts a cooldown, even with no tile visible.
    if event ~= "PLAYER_ENTERING_WORLD" and event ~= "PLAYER_DEAD" and not (EL.TileOn() or st.lmUntil) then
        return
    end
    local enabled = ns.ClassDisplaysEnabled()
    local now = ns.Now()
    -- A Call may be cast in lockdown before displays are turned on. Cache its fire slot
    -- outside combat even when the tile is paused and the bar has not changed since login.
    if event == "PLAYER_ENTERING_WORLD" or event == "UPDATE_MULTI_CAST_ACTIONBAR" or event == "ACTIONBAR_SLOT_CHANGED" then
        if EL.TileOn() then ReadCallPages() end
        if event ~= "PLAYER_ENTERING_WORLD" then return end
    end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not (Plain(a1) and a1 == "player" and Num(a3)) then return end
        local id = a3
        local page = CALLS[id]
        if page then
            local slot = callFire[page]
            if slot ~= false then
                local dur = FireTotemDuration(slot)
                st.fireTotemUntil = dur and (now + dur) or nil
                st.fireTotemRecalled = false
            end
            return
        end
        local fireKind = FireTotemKind(id)
        if fireKind then
            st.fireTotemUntil = now + FireTotemDuration(fireKind)
            st.fireTotemRecalled = false
            return
        end
        if S.Is("totemicRecall", id) then st.fireTotemUntil = nil; st.fireTotemRecalled = true; return end
        if S.Is("lightningMastery", id) then
            st.lmUntil = now + C.LM_DUR
            S.Cast("lightningMastery")
            if not enabled then return end
            Say("lm", "cast")
            Sweeps()
            if S.inCombat then Update(now) end
            return
        end
        if S.Is("chainLightning", id) then
            if not (st.lmUntil and st.lmUntil > now) then S.Cast("chainLightning") end
            Sweeps()
            return
        end
        if S.Is("fireNova", id) then S.Cast("fireNova"); Sweeps(); return end
        if S.Is("manaTideTotem", id) then S.Cast("manaTideTotem"); return end
    elseif event == "PLAYER_DEAD" then
        st.lmUntil = nil
        if enabled and S.inCombat then Update(now) end
    elseif not enabled then
        return
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        if TileOn() then
            S.CooldownEvent(a1, a2, a3, a4)
            Sweeps()
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        if FlameOn() then flameChip.RefreshTarget() end
        if S.inCombat then Update(now) end
    elseif event == "PLAYER_TOTEM_UPDATE" then
        if not S.inCombat then SyncFireTotemOOC(now) end
        if S.inCombat then Update(now) end
    elseif event == "PLAYER_ENTERING_WORLD" then
        Drive(S.inCombat)
        SyncFireTotemOOC(now)
        Tile()
        Update(now)
    end
end

function m.OnCombat(_, entering)
    local now = ns.Now()
    Drive(entering)
    if entering then
        if FlameOn() then flameChip.RefreshTarget() end
        Update(now)
        return
    end
    if EL.TileOn() then ReadCallPages() end
    SyncFireTotemOOC(now)
    if tile then
        if tile.lmPending then AttachOverlay(tile, "lm", "EleLM", "lightningMastery", "MASTERY", "twist", 12, "lmWhy") end
        if tile.ccPending then AttachOverlay(tile, "cc", "EleClearcast", "elementalFocusBuff", "FREE CAST", "swing", 10, "ccWhy", true) end
        if oocCc.pending then oocCc.Attach(tile.parent) end
        if tile.ccClPending then AttachClearcastClGlow(tile) end
        oocCc.SyncScale()
    end
    Update(now)
end

function m.OnOOCSync()
    if not S.Active(m) then return end
    if tile then
        if tile.ccPending then AttachOverlay(tile, "cc", "EleClearcast", "elementalFocusBuff", "FREE CAST", "swing", 10, "ccWhy", true) end
        if oocCc.pending then oocCc.Attach(tile.parent) end
        oocCc.SyncScale()
    end
    Update(ns.Now())
end

function m.OnProfile()
    if not S.Active(m) then return end
    if st.disabled and TileOn() then ReadCallPages() end
    local t = Tile()
    if t then
        if t.lmPending then AttachOverlay(t, "lm", "EleLM", "lightningMastery", "MASTERY", "twist", 12, "lmWhy") end
        if t.ccPending then AttachOverlay(t, "cc", "EleClearcast", "elementalFocusBuff", "FREE CAST", "swing", 10, "ccWhy", true) end
        if oocCc.pending then oocCc.Attach(t.parent) end
        if t.ccClPending then AttachClearcastClGlow(t) end
        oocCc.SyncScale()
        S.SetIcon(t.right, "chainLightning")
        if t.nova then S.SetIcon(t.nova, "fireNova") end
        SyncCcClGlow(t, S.GlowKind(), S.GlowColor())
    end
    Update(ns.Now())
    if t and t.Lay and not S.Locked() then t.Lay() end
end

local function Vis(f)
    if not f then return "-" end
    local okS, shown = pcall(f.IsShown, f)
    local okA, alpha = pcall(f.GetAlpha, f)
    if not (okS and Plain(shown)) then return "?" end
    if shown ~= true then return "F" end
    if okA and Plain(alpha) and type(alpha) == "number" then return alpha > 0 and "T" or "F" end
    return "T"
end
local function Box(t, key, why)
    if not t then return "-" end
    if t[key .. "Built"] then return "built" end
    if t[key .. "Failed"] then return "failed:" .. tostring(why):sub(1, 24) end
    if t[key .. "Pending"] then return "pending" end
    return "none"
end
local function Coord(v) return type(v) == "number" and ("%.0f"):format(v) or "-" end

function m.Check(_, add)
    local db = Db()
    add(("talents lm=%s ef=%s mt=%s tbf=%s"):format(TF(S.Talent("lightningMastery")), TF(S.Talent("elementalFocus")),
        TF(S.Talent("manaTideTotem")), TF(S.Talent("trialByFire"))))
    add(("known cl=%s lb=%s fs=%s nova=%s mt=%s"):format(TF(S.Knows("chainLightning")), TF(S.Knows("lightningBolt")),
        TF(S.Knows("flameShock")), TF(S.Knows("fireNova")), TF(S.Knows("manaTideTotem"))))
    local on, why = TileWhy()
    add("tile=" .. tostring(db.eleTile) .. "/" .. (on and "on" or "off") .. " why=" .. why)
    local t = tile
    if not t then
        local whyNot = not S.Active(m) and "class" or (not on and "tileOff") or (not S.Kit() and "noKit")
            or (S.Locked() and "fight") or "notBuilt"
        add("built=F why=" .. whyNot)
    else
        add(("built=T vis=%s fight=%s plaque=%s/%s band=%s"):format(Vis(t.frame), TF(st.shown), tostring(t.word or "-"),
            tostring(t.kind or "-"), TF(t.bandOn)))
        add(("anchor=%s,%s w=%s"):format(Coord(db[anchor.key .. "X"]), Coord(db[anchor.key .. "Y"]), Coord(t.width))
            .. (anchor.pending and " pending" or ""))
    end
    if on then
        local lmLeft = st.lmUntil and math.max(0, st.lmUntil - ns.Now()) or 0
        local clMode = ClMode()
        local clTag = clMode == "mana"
            and ("mana(%d%%)"):format(math.floor((tonumber(db.eleClMana) or C.CL_MANA) * 100 + 0.5))
            or clMode
        add(("state=%s why=%s lmLeft=%.1fs cl=%s:%s"):format(tostring(st.state), tostring(st.why or "-"), lmLeft, clTag, tostring(st.clManaWhy):sub(1, 20)))
        add(("boxes lm=%s cc=%s ccCl=%s flame=%s %s"):format(Box(t, "lm", st.lmWhy),
            Box(t, "cc", st.ccWhy),
            Box(t, "ccCl", st.ccClWhy), flameChip.Status(), flameChip.PosTag("pos")))
        add(("ccTimer=%s%s oocCc=%s/%s"):format(TF(st.ccTime), TF(st.ccBar),
            oocCc.Status(), tostring(oocCc.arm or "idle")))
        add(("chips flame=%s totem=%s low=%s tide=%s"):format(tostring(st.flameArm), tostring(st.totemArm),
            tostring(st.lowManaWhy), tostring(st.tideManaWhy)))
        add(("fireTotem=%s novaVis=%s cd=cl:%s/fs:%s/nv:%s"):format(TF(FireTotemUp()), Vis(t and t.nova),
            tostring(S.Ready("chainLightning") or "?"):sub(1, 4), tostring(S.Ready("flameShock") or "?"):sub(1, 4),
            tostring(S.Ready("fireNova") or "?"):sub(1, 4)))
    end
    if errors > 0 then add("errors=" .. errors) end
end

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
        local ok1, tex1 = pcall(get, 16166)
        if ok1 and tex1 then t.left.icon:SetTexture(tex1) end
        local ok2, tex2 = pcall(get, 10605)
        if ok2 and tex2 then t.right.icon:SetTexture(tex2) end
        local ok3, tex3 = pcall(get, 408345)
        if ok3 and tex3 and t.nova then t.nova.icon:SetTexture(tex3) end
    end
    local function Refresh()
        t.glowPrevK, t.layKind = nil, nil
        Paint(t, {
            state = "MASTERY", palette = "twist", leftLit = true, rightLit = true,
            dot1 = true, dot2 = true, glowL = true, glowR = false, glowN = false,
            lmLeft = 11.4, novaShown = true, novaLit = true,
        })
        local extra = (t.novaGap or 12) + C.H
        f:SetSize(t.width + 2 * extra, C.H)
    end
    Refresh()
    f.tile, f.Refresh = t, Refresh
    return f
end
EL.Sample = Sample

S.Page({
    key = "elemental", group = "shaman", name = L.ELE_PAGE, module = m, order = 42, icon = S.SPEC_ICON.elemental,
    sample = Sample, sub = L.ELE_PAGE_SUB, segW = 288,
    build = function(page, kit)
        local Lk = kit.L
        kit.Heading(page, Lk.ELE_SEC, 16166)
        kit.SegmentRow(page, "eleTile", Lk.ELE_TILE, Lk.ELE_TILE_TIP, 180,
            { { "auto", Lk.ELE_AUTO }, { "on", Lk.ELE_ON }, { "off", Lk.ELE_OFF } })
        kit.SegmentRow(page, "eleClMode", Lk.ELE_CL_MODE, Lk.ELE_CL_MODE_TIP, 286,
            { { "mana", Lk.ELE_CL_MANA_OPT }, { "clearcast", Lk.ELE_CL_CC }, { "off", Lk.ELE_OFF } })
        kit.SliderRow(page, "eleClMana", Lk.ELE_CL_MANA, Lk.ELE_CL_MANA_TIP, 0, 0.70, 0.05, kit.Percent, true).dimBy = function()
            return ClMode() ~= "mana"
        end
        kit.Needs(kit.ToggleRow(page, "clearcastOoc", Lk.CLEARCAST_OOC, Lk.CLEARCAST_OOC_TIP), "elementalFocus")
        kit.Heading(page, Lk.ELE_SEC_CHIPS, 8050)
        kit.ToggleRow(page, "eleFlame", Lk.ELE_FLAME, Lk.ELE_FLAME_TIP)
        kit.ToggleRow(page, "eleFireTotem", Lk.ELE_FIRE_TOTEM, Lk.ELE_FIRE_TOTEM_TIP)
        kit.ToggleRow(page, "eleLowMana", Lk.ELE_LOW_MANA, Lk.ELE_LOW_MANA_TIP)
        kit.Needs(kit.ToggleRow(page, "eleManaTide", Lk.ELE_MANA_TIDE, Lk.ELE_MANA_TIDE_TIP), "manaTideTotem")
        -- Totems, weapon and shield: every shaman spec's (Options.lua, SpecKit.ShamanCues).
        if kit.ShamanCues then kit.ShamanCues(page) end
    end,
})

return EL
