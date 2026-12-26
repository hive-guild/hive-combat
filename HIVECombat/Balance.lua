-- Balance.lua: Balance Druid Eclipse & Clearcasting tile and NO MOONKIN combat warning for WoW Forever (16001).
--
-- One card, its word and its picture the next button: WRATH, and over it STARFIRE with Eclipse's charges.
-- Grounded in Forever game data (wowsims/forever a73af71451 & a Blizzard hotfix):
--   * Eclipse (talent 408248, buff 408255, up to 4 charges, 15 s): every Wrath adds 2, every Starfire spends one
--     (wowsims sim/druid/talents_balance.go:139-175; its APL casts Starfire whenever Eclipse is up). Drawn natively
--     via Blizzard's AuraContainer: a native SetApplicationBar({ minApplications = 1, maxApplications = 4 }) shows
--     STARFIRE with Starfire's picture while any charge is left, SetApplicationCount the charges on it. A charge is spent
--     only as Starfire's cast ends: while the player casts one, a second gate from 2 charges on stands instead, so that
--     the last Starfire already names Wrath (wowsims druid/balance APL).
--   * Omen of Clarity (talent 16864, buff 16870 Clearcasting): native AuraContainer FREE over the head alone, STARFIRE's
--     too: the picture under it is still the next button, and it costs nothing.
--   * Native missing-DoT chips below the tile, each its own clip window (the Affliction tile's COR / BOA / SL):
--     MF (Moonfire 8921..9835) and IS (Insect Swarm 5570..24977), both by default as every level-60 guide keeps
--     both up; a chip shows only for a known spell.
--   * Optional NO MOONKIN combat warning (talent 24858 Moonkin Form, +10% Arcane & Nature damage + 5% crit aura):
--     shown via S.Hint in combat whenever a Balance Druid with Moonkin Form talented drops out of Moonkin Form
--     (e.g. after Rebirth, Innervate or Remove Curse). Silent OOC outside instances, while dead or in Bear/Cat Form,
--     and fail-closed whenever form APIs return secret or unreadable values.
--   * Automatically hidden in Bear Form or Cat Form so hybrid druids never see overlapping tiles.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L

local B = {}
ns.Balance = B

local FORM_FERAL = { [1] = true, [5] = true, [8] = true } -- Cat, Bear, Dire Bear
local FORM_MOONKIN = 31 -- Moonkin Form (GetShapeshiftFormID)

local C = {
    TICK = 0.15,
    W = S.CARD.W,
    H = S.CARD.H,
    CAST_MAX = 8,       -- a Starfire whose end was not heard
    CAST_HOLD = 0.3,    -- after its end at most so long until its charge is gone
    CHIP_W = 50,
    CHIP_GAP = 4,
    TAG_H = S.TILE.TAG_H or 18,
    TAG_SIZE = S.TILE.TAG_SIZE or 12,
}

S.Text({
    BAL_PAGE = { "Balance", "Gleichgewicht" },
    BAL_SEC = { "Class Tile", "Klassenkachel" },
    BAL_PAGE_SUB = { "Eclipse, Clearcasting and DoTs", "Finsternis, Freizaubern und DoTs" },
    BAL_TILE_NAME = { "Balance Tile", "Gleichgewichts-Kachel" },
    BAL_MF_ANCHOR = { "Moonfire", "Mondfeuer" },
    BAL_IS_ANCHOR = { "Insect Swarm", "Insektenschwarm" },
    BAL_TILE = { "Balance Tile", "Gleichgewichts-Kachel" },
    BAL_TILE_TIP = {
        "WRATH, and STARFIRE with the charges left while Eclipse is up. FREE is Clearcasting.",
        "WRATH, und STARFIRE mit den übrigen Aufladungen, solange Finsternis läuft. FREE steht für Freizaubern.",
    },
    BAL_AUTO = { "Auto", "Auto" },
    BAL_ON = { "On", "An" },
    BAL_OFF = { "Off", "Aus" },
    BAL_MISSING = { "Missing DoTs", "Fehlende DoTs" },
    BAL_MISSING_TIP = {
        "MF and IS in combat, for your own Moonfire and Insect Swarm.",
        "MF und IS im Kampf, für dein Mondfeuer und deinen Insektenschwarm.",
    },
    BAL_MISS_BOTH = { "Both", "Beide" },
    BAL_MISS_MF = { "Moonfire", "Mondfeuer" },
    BAL_MISS_IS = { "Swarm", "Schwarm" },
    BAL_MISS_OFF = { "Off", "Aus" },
    BAL_NO_MOONKIN = { "No Moonkin Form", "Keine Mondkingestalt" },
    BAL_NO_MOONKIN_TIP = {
        "NO MOONKIN in combat, and in dungeons and raids. Not in Bear or Cat Form.",
        "NO MOONKIN im Kampf und in Dungeons und Raids. Nicht in Bären- oder Katzengestalt.",
    },
})

S.WatchKnown("wrath", "starfire", "moonfire", "insectSwarm")

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    ZONE_CHANGED_NEW_AREA = true,
    LOADING_SCREEN_DISABLED = true,
    PLAYER_MOUNT_DISPLAY_CHANGED = true,
    PLAYER_DEAD = true,
    PLAYER_ALIVE = true,
    PLAYER_UNGHOST = true,
    UPDATE_SHAPESHIFT_FORM = true,
    PLAYER_TARGET_CHANGED = true,
}
-- The player's own Starfire and the change of auras that follows it (StarfireEvent).
local CAST_EVENTS = {
    UNIT_SPELLCAST_START = true,
    UNIT_SPELLCAST_STOP = true,
    UNIT_SPELLCAST_INTERRUPTED = true,
    UNIT_SPELLCAST_FAILED = true,
    UNIT_SPELLCAST_SUCCEEDED = true,
    UNIT_AURA = true,
}
for event in pairs(CAST_EVENTS) do EVENTS[event] = true end

local m = S.Module({
    key = "balance",
    classes = { DRUID = true },
    tile = true,
    hints = true,
    defaults = {
        balanceTile = "auto",
        balanceMissing = "both",
        balanceNoMoonkin = true,
    },
    events = EVENTS,
})
B.module = m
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
-- and settings only: no amount, no name, no protected value; what the game draws in its containers (Eclipse's
-- charges, STARFIRE, FREE, the chips) is never read back.
-- ---------------------------------------------------------------------------------------------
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

function B.TileOn()
    local db = Db()
    local v = db.balanceTile
    if v == "on" then return true end
    if v == "off" then return false end
    return S.Has("eclipse")
end
local function TileOn() return ns.ClassDisplaysEnabled() and B.TileOn() end

local function MoonkinWarnOn()
    return Db().combatWarnings ~= false and Db().balanceNoMoonkin ~= false and S.Has("moonkinForm")
end
B.MoonkinWarnOn = MoonkinWarnOn

-- Unified secret-safe shapeshift form reader: "none" (caster), "cat", "bear", "moonkin", "other" (travel/aquatic),
-- or nil when APIs are missing or return a secret/unreadable value (fail-closed, never guesses).
local function ReadForm()
    local sawActive = false
    local get = _G.GetShapeshiftForm
    if type(get) == "function" then
        local okI, index = pcall(get)
        if not okI or not Plain(index) then return nil end
        if Num(index) then
            if index == 0 then return "none" end
            sawActive = true
            local info = _G.GetShapeshiftFormInfo
            if type(info) == "function" then
                local okF, _, active, _, spellID = pcall(info, index)
                if okF and Plain(active) and active == true and Num(spellID) then
                    if S.Is("moonkinForm", spellID) then return "moonkin" end
                    if S.Is("catForm", spellID) then return "cat" end
                    if S.Is("bearForm", spellID) or S.Is("direBearForm", spellID) then return "bear" end
                    return "other"
                end
            end
        end
    end
    local formID = _G.GetShapeshiftFormID
    if type(formID) == "function" then
        local okD, id = pcall(formID)
        if not okD or not Plain(id) then return nil end
        if id == nil or id == 0 then
            if sawActive then return nil end
            return "none"
        end
        if Num(id) then
            if id == FORM_MOONKIN then return "moonkin" end
            if id == 1 then return "cat" end
            if FORM_FERAL[id] then return "bear" end
            return "other"
        end
    end
    return nil
end
B.ReadForm = ReadForm

local function InFeralForm()
    local form = ReadForm()
    return form == "cat" or form == "bear"
end
B.InFeralForm = InFeralForm

-- The form as a word, for /hc check: none, cat, bear, moonkin, other (travel), or "?" where the client did not say.
local function FormWord()
    return ReadForm() or "?"
end

local function PlayerDead()
    local fn = _G.UnitIsDeadOrGhost
    if type(fn) ~= "function" then return false end
    local ok, dead = pcall(fn, "player")
    if not ok or not Plain(dead) then return nil end
    return dead == true
end

local TargetEnemy = S.TargetEnemy

local st = {
    shown = false,
    ecWhy = "none",
    oomWhy = "none",
    dotWhy = "none",
    moonkinShown = false,
    moonkinWhy = "idle",
}
B.state = st

local function ClearMoonkin(why)
    st.moonkinWhy = why
    if st.moonkinShown or S.Hinting("balNoMoonkin") then S.Unhint("balNoMoonkin") end
    st.moonkinShown = false
    if S.inCombat then Say("noMoonkin", why) end
end

-- NO MOONKIN combat warning: active in combat when Moonkin Form is talented, option is on,
-- player is alive, not in Bear/Cat Form, and readably out of Moonkin Form.
local function UpdateMoonkin(forceDead)
    local db = Db()
    if not S.Active(m) then ClearMoonkin("class"); return end
    if db.combatWarnings == false or db.balanceNoMoonkin == false then ClearMoonkin("option"); return end
    if not S.Has("moonkinForm") then
        ClearMoonkin(S.Talent("moonkinForm") == nil and "unread" or "noTalent")
        return
    end
    if not S.inCombat and not (S.InGroupInstance and S.InGroupInstance() == true) then ClearMoonkin("ooc"); return end
    local dead = forceDead and true or PlayerDead()
    if dead ~= false then ClearMoonkin(dead == true and "dead" or "dead?"); return end
    local form = ReadForm()
    if form == nil then ClearMoonkin("form?"); return end
    if form == "moonkin" then ClearMoonkin("inForm"); return end
    if form == "cat" or form == "bear" then ClearMoonkin("form:" .. form); return end
    st.moonkinWhy = "shown"
    if not st.moonkinShown or not S.Hinting("balNoMoonkin") then
        S.Hint("balNoMoonkin", "NO MOONKIN", nil, false, nil, nil, 24858)
        st.moonkinShown = true
        Say("noMoonkin", "shown", form)
    end
end
B.UpdateMoonkin = UpdateMoonkin

-- ---------------------------------------------------------------------------------------------
-- Native Eclipse (408255): STARFIRE with its charges (1-4), Clearcasting, and missing DoTs.
-- ---------------------------------------------------------------------------------------------
-- The highlight round the card in the frame of the head the game shows, so that it comes and goes with the word; its
-- kind picked anew out of a fight only (SyncGateGlows).
local function GateGlow(t, owner, b, field)
    local host = CreateFrame("Frame", nil, owner, "DisableUntrustedLayoutScriptsTemplate")
    host:SetAllPoints(field)
    host:SetFrameLevel(field:GetFrameLevel() + 3)
    local _, pick = S.CardGlow(host, b and b.AddAuraShownAnimation and b or nil, field)
    local kind, color = S.GlowKind(), S.GlowColor()
    pick(kind, color)
    t.gateGlows = t.gateGlows or {}
    t.gateGlows[#t.gateGlows + 1] = pick
    t.gateGlowKind, t.gateGlowColor, t.gateGlowKey = kind, color, kind .. color
    return host
end

local function SyncGateGlows(t)
    if not (t and t.gateGlows) or S.Locked() then return end
    local kind, color = S.GlowKind(), S.GlowColor()
    if t.gateGlowKind == kind and t.gateGlowColor == color then return end   -- no string per tick
    for _, pick in ipairs(t.gateGlows) do pcall(pick, kind, color) end
    t.gateGlowKind, t.gateGlowColor, t.gateGlowKey = kind, color, kind .. color
end

-- The game's count from 1 on: the last charge is still a Starfire (by itself it hides a 1).
local function ChargeFormatter()
    local su = _G.C_StringUtil
    if not (su and type(su.CreateNumericRuleFormatter) == "function") then return nil end
    local ok, fmt = pcall(su.CreateNumericRuleFormatter)
    if ok and fmt and pcall(fmt.SetBreakpoints, fmt, { { threshold = 0, format = "" }, { threshold = 1, format = "%d" } }) then
        return fmt
    end
end

local function AttachEclipse(t)
    if t.ecBuilt or t.ecFailed then return end
    if S.Locked() then t.ecPending = true; return end
    t.ecPending = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t.ecFailed, st.ecWhy = true, whyA; return end
    local K = S.Kit()
    local ids = {}
    for _, id in ipairs(S.RANKS.eclipseBuff) do ids[id] = true end
    -- STARFIRE with Starfire's picture and the charges on it, from so many charges on. Returns its frame.
    local function Gate(min)
        local wrap = CreateFrame("Frame", nil, t.parent)
        S.PlacePlaque(wrap, t.parent)
        wrap:SetSize(S.CARD.W, S.CARD.HEAD)
        wrap:SetFrameLevel(t.parent:GetFrameLevel() + 10)
        wrap:Show()
        wrap:SetAlpha(0)
        -- Keep the count on the card even when Starfire cannot be started.
        local hint = CreateFrame("Frame", nil, wrap)
        hint:SetAllPoints(wrap)
        local gBox = CreateFrame("AuraContainer", nil, hint, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        gBox:SetSize(1, 1)
        gBox:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
        if gBox:SetUnit("player") == false then error("gate unit refused") end
        local gAdded = gBox:AddAuraGroup("EclipseGate" .. min, "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                if b.SetApplicationBar then
                    local gate = CreateFrame("StatusBar", nil, b)
                    gate:SetAllPoints(wrap)
                    gate:SetFrameLevel(wrap:GetFrameLevel() + 1)
                    local face = CreateFrame("Frame", nil, gate, "DisableUntrustedLayoutScriptsTemplate")
                    face:SetAllPoints(gate)
                    S.HeadFill(face, K.PLAQUES.twist, "STARFIRE", "picture")
                    S.HeadPicture(face, "starfire")
                    GateGlow(t, gate, b, t.main)
                    b:SetApplicationBar(gate, { minApplications = min, maxApplications = 4 })
                end
            end,
        })
        if gAdded == false then error("gate group refused") end
        gBox:Show()

        -- The charges at the bottom right of Starfire's picture, over it: a button of their own, as each has one bar.
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetAllPoints(t.main)
        box:SetFrameLevel(wrap:GetFrameLevel() + 4)
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraGroup("EclipseCount" .. min, "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = S.CARD.PIC, elementHeight = S.CARD.FIELD, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(S.CARD.PIC, S.CARD.FIELD)
                b:EnableMouse(false)
                if b.SetApplicationCount then
                    local chip = S.NativeCount(b, t.main, { min = min, max = 4, formatter = ChargeFormatter() })
                    t.ecChip = chip or t.ecChip
                end
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        return wrap, box, hint
    end
    -- Both built before either is kept: a client that refused one tries both again.
    local ok, err = pcall(function()
        local any, box, anyHint = Gate(1)
        local more, _, moreHint = Gate(2)
        t.ecGateWrap, t.ecBox, t.ecCastWrap = any, box, more
        t.ecGateHint, t.ecCastHint = anyHint, moreHint
    end)
    if not ok then
        t.ecFailed, st.ecWhy = true, tostring(err):sub(1, 32)
        S.RetryField(t, "ec", function() AttachEclipse(t) end)
        return
    end
    t.ecBuilt, st.ecWhy = true, "built"
end

-- The player's own Starfire: "cast" while it is cast, "hold" from its end until its charge is gone (the next change of
-- the player's auras, C.CAST_HOLD at most), else nil. Its cast ID tells it from a press of the button in between, which
-- fails with one of its own.
local sf = {}
B.starfire = sf

local function ApplyGates(t)
    if not (t and t.ecGateWrap) then return end
    if sf.phase == "cast" and ns.Now() > sf.at + C.CAST_MAX then sf.phase = nil end
    S.Visible(t.ecGateWrap, st.shown and sf.phase == nil)
    S.Visible(t.ecCastWrap, st.shown and sf.phase ~= nil)
    if st.shown then
        st.sfHeld = TargetEnemy() == false and "noEnemy" or S.Far("starfire") and "range"
            or S.Moving("starfire") and "moving" or nil
        S.Visible(sf.phase and t.ecCastHint or t.ecGateHint, not st.sfHeld)
    else
        st.sfHeld = nil
    end
end

-- What an event of the player's says about it; true where the phase changed.
local function StarfireEvent(event, guid, id)
    if event == "UNIT_AURA" then
        if sf.phase == "cast" then sf.auraAt = ns.Now()
        elseif sf.phase == "hold" then sf.phase = nil; return true end
        return false
    end
    if not S.Is("starfire", id) then return false end
    guid = Plain(guid) and type(guid) == "string" and guid ~= "" and guid or nil
    local now = ns.Now()
    if event == "UNIT_SPELLCAST_START" then
        sf.phase, sf.guid, sf.at, sf.auraAt = "cast", guid, now, nil
        return true
    end
    local same = guid ~= nil and guid == sf.guid
    if sf.phase == nil or not (same or event ~= "UNIT_SPELLCAST_FAILED" and (guid == nil or sf.guid == nil)) then return false end
    if event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
        sf.phase = nil
        return true
    end
    -- STOP comes before or after SUCCEEDED: the first of them ends the cast, the other finds it ended.
    if sf.phase ~= "cast" then return false end
    if sf.auraAt == now then sf.phase = nil; return true end   -- the charge went in this very moment
    sf.phase, sf.at = "hold", now
    ns.After(C.CAST_HOLD, function()
        if sf.phase == "hold" and ns.Now() - sf.at >= C.CAST_HOLD - 0.01 then
            sf.phase = nil
            ApplyGates(B._tile)
        end
    end)
    return true
end

local oocRetry = false
local oocCc = S.OocPlaque({
    group = "BalClearcastOOC", rankKey = "clearcastingBuff", word = "FREE CAST", palette = "swing",
    level = 10,
    onRetry = function() if B.Update then B.Update() end end,
})
B.oocCc = oocCc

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
    local ids = {}
    for _, id in ipairs(S.RANKS.clearcastingBuff) do ids[id] = true end
    local ok, err = pcall(function()
        local wrap = CreateFrame("Frame", nil, t.parent)
        S.PlacePlaque(wrap, t.parent)
        wrap:SetSize(S.CARD.W, S.CARD.HEAD)
        wrap:SetFrameLevel(t.parent:GetFrameLevel() + 20)   -- over STARFIRE and its charges
        wrap:Show()
        wrap:SetAlpha(0)
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetSize(1, 1)
        box:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraGroup("BalClearcast", "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                local _, okTime, okBar = S.BindTimedPlaque(b, wrap, "FREE CAST", "swing", { over = "beside" })
                st.oomTime, st.oomBar = okTime, okBar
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

-- In the order the chips stand.
local DOT_DEFS = {
    { key = "moonfire", anchorKey = "balanceMoonfire", labelKey = "BAL_MF_ANCHOR", x = -29, group = "BalMoonfire", ranks = "moonfire", label = "MF" },
    { key = "swarm", anchorKey = "balanceSwarm", labelKey = "BAL_IS_ANCHOR", x = 29, group = "BalSwarm", ranks = "insectSwarm", label = "IS" },
}
-- The setting's choices; "moonfire" and "swarm" alone were the single reminders of 0.56-0.57.
local DOT_SETS = {
    both = { moonfire = true, swarm = true },
    moonfire = { moonfire = true },
    swarm = { swarm = true },
}
B.DOT_SETS = DOT_SETS

local function Chosen() return DOT_SETS[Db().balanceMissing] end

-- The chips the setting wants, a spell not known for sure left out only where the game says so (levelling).
local function ChipKeys()
    local set, keys = Chosen(), {}
    if set then
        for _, def in ipairs(DOT_DEFS) do
            if set[def.key] and S.Knows(def.ranks) ~= false then keys[#keys + 1] = def.key end
        end
    end
    return keys
end

local function DotWanted(def)
    local set = Chosen()
    return TileOn() and set ~= nil and set[def.key] == true and S.Knows(def.ranks) ~= false
end

local Update -- forward declaration for chip callbacks
local dotChips = {}
local dotAnchors = {}
for _, def in ipairs(DOT_DEFS) do
    local ch
    ch = S.ChipAnchor({
        key = def.anchorKey, label = L[def.labelKey], class = "DRUID", ownerKey = "balanceTile", module = m,
        x = def.x, y = S.CHIP_Y, w = C.CHIP_W, h = C.TAG_H, fixedW = true,
        word = def.label, decor = def.ranks,
        group = def.group, unit = "target", filter = "HARMFUL|PLAYER", ranks = def.ranks,
        enabled = function() return DotWanted(def) end,
        onUnlock = function(on)
            if on or ch.frame then Update() end
        end,
    })
    dotChips[def.key] = ch
    dotAnchors[def.key] = ch.anchor
end
B.chips, B.chipAnchors = dotChips, dotAnchors

-- ---------------------------------------------------------------------------------------------
-- Tile construction: the card alone.
-- ---------------------------------------------------------------------------------------------
local function BuildTile(parent, isSample)
    local K = S.Kit()
    if not K then return nil end
    local t = { parent = parent, isSample = isSample }
    S.CardOnly(t, { own = { wrath = true }, keep = "wrath", mate = "starfire" })

    t.plates = {}
    for _, kind in ipairs({ "wait", "twist" }) do
        local plate, text = S.Head(parent, K.PLAQUES[kind], "")
        plate:SetFrameLevel(parent:GetFrameLevel() + 6)
        plate:Hide()
        t.plates[kind] = { plate = plate, text = text }
    end

    -- The tile's size and its neighbours follow the highlight's kind (S.GlowRoom). The tile holds the game's aura
    -- containers: laid out of a fight only (Paint asks).
    function t.Lay() return (S.CardLay(t)) end

    if not isSample then
        AttachEclipse(t)
        AttachClearcasting(t)
    end
    return t
end
B.BuildTile = BuildTile

local function Paint(t, word, palette, spell, glow)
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
        p.text:SetText(S.HeadWord(word))
        if K and K.FitPlaque then K.FitPlaque(p.text) end
        t.word = word
    end
    S.CardSpell(t.main, spell, false)   -- neither has a cooldown
    S.Lit(t.main, true)
    local glowKind, color = S.GlowKind(), S.GlowColor()
    SyncGateGlows(t)
    -- Laid anew only where the highlight's kind changed, and out of a fight (else the frame holding the game's
    -- containers is sized in a fight).
    if t.Lay and t.layKind ~= glowKind and not S.Locked() then
        local w = t.Lay()
        if t.anchor then t.anchor.w = w end
    end
    local lit = glow == true
    if t.glowAt ~= lit or t.glowKind ~= glowKind or t.glowColor ~= color then
        t.main.glow(lit and glowKind or "none", color)
        t.glowAt, t.glowKind, t.glowColor = lit, glowKind, color
    end
end
B.Paint = Paint

-- Staggered below bearTankTile (-170) and feralTile (-245).
local anchor = S.Anchor("balanceTile", L.BAL_TILE_NAME, 0, -295, C.W, C.H)
anchor.module = m
anchor.enabled = TileOn
anchor.bottomExtra = function() return S.ChipBottomExtra(anchor, "DRUID") end
B.anchor = anchor

local tile, unlocked

local function Tile()
    if tile then return tile end
    if not (S.Active(m) and TileOn()) then return nil end
    if S.Locked() then return nil end
    local f = S.AnchorFrame(anchor)
    S.Visible(f, false)   -- unseen until it is built: a build that breaks off leaves no black field
    tile = BuildTile(f, false)
    if tile then
        B._tile = tile
        tile.frame = f
        tile.anchor = anchor
        anchor.w = tile.width
        S.Visible(f, false)
    end
    return tile
end
B.Tile = Tile

local function UpdateDots(on, feral)
    local set = Chosen()
    local enemy = (on and set ~= nil and S.inCombat and not feral) and TargetEnemy() or nil
    local anyArmed = false
    for _, def in ipairs(DOT_DEFS) do
        local ch = dotChips[def.key]
        local want = on and set ~= nil and set[def.key] == true and S.Knows(def.ranks) ~= false
        local liveReady = (not feral) and enemy == true and S.Knows(def.ranks) == true
        local showLive, winShown = ch.Apply(want, liveReady)
        if showLive then anyArmed = true end
        local reason
        if showLive then
            reason = "armed"
        elseif not want then
            reason = (not on and "tileOff") or (set == nil and "option") or (not set[def.key] and "option") or "noSpell"
        elseif not S.inCombat then
            reason = "ooc"
        elseif feral then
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
    st.dotWhy = (dotChips.moonfire.built or dotChips.swarm.built) and "built"
        or (dotChips.moonfire.failed and dotChips.moonfire.why)
        or (dotChips.swarm.failed and dotChips.swarm.why)
        or ((dotChips.moonfire.pending or dotChips.swarm.pending) and "pending") or "none"
    if S.inCombat then
        st.chipShow = (not on or feral) and "tileHidden" or (set == nil and "option") or (anyArmed and "armed" or "noTarget")
        Say("chips", st.chipShow)
    end
end

local function RefreshDots()
    for _, def in ipairs(DOT_DEFS) do
        if DotWanted(def) then dotChips[def.key].RefreshTarget() end
    end
end

Update = function()
    if not S.Active(m) then ClearMoonkin("class"); return end
    UpdateMoonkin()
    local on = TileOn()
    if on and st.disabled then RefreshDots() end
    st.disabled = not ns.ClassDisplaysEnabled()
    local feral = InFeralForm()
    local t = tile or (on and Tile()) or nil
    if t then
        local show = on and S.inCombat and not feral
        st.shown = show
        st.tileWhy = not ns.ClassDisplaysEnabled() and "classDisplays" or not on and (Db().balanceTile == "off" and "option" or "noTalent")
            or (not S.inCombat and (unlocked and "unlocked" or "ooc")) or (feral and "form") or "shown"
        if S.inCombat then Say("tile", st.tileWhy) end
        ApplyGates(t)
        if t.oomWrap then S.Visible(t.oomWrap, show) end
        if show then
            -- The charges are the game's (the native count); the preview's own stands down.
            if rawget(t.main, "hpCount") then S.SetCount(t.main, nil) end
            Paint(t, "WRATH", "wait", "wrath", false)
            S.Visible(t.frame, true)
        elseif unlocked and on then
            -- As in a fight with Eclipse up.
            Paint(t, "STARFIRE", "twist", "starfire", true)
            S.SetCount(t.main, 4)
            S.Visible(t.frame, true)
        else
            S.Visible(t.frame, false)
        end
        if t.Lay and t.layKind ~= S.GlowKind() and not S.Locked() then
            local w = t.Lay()
            if t.anchor then t.anchor.w = w end
        end
    else
        st.shown = false
    end
    oocCc.Sync(t and t.parent, on and not feral, Db().clearcastOoc == true, unlocked, feral and "form" or "tileOff")
    UpdateDots(on, feral)
end
B.Update = Update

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
B.driver = driver
local acc, gateAcc = 0, 0
driver:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    gateAcc = gateAcc + (elapsed or 0)
    if acc < 1.0 and (not st.shown or gateAcc < 0.1) then return end
    gateAcc = 0
    if not (ns.db and S.Active(m) and S.inCombat) then driver:Hide(); return end
    if acc < 1.0 then
        local ok, err = pcall(ApplyGates, tile)
        if not ok then Fail(err) end
        return
    end
    acc = 0
    local on = TileOn() or MoonkinWarnOn()
    local ok, err = pcall(Update)
    if not ok then Fail(err) end
    if not on then driver:Hide() end
end)
local function Drive(on) if on and (TileOn() or MoonkinWarnOn()) then driver:Show() else driver:Hide() end end
function m.OnOptionCombat()
    Drive(S.inCombat)
    local ok, err = pcall(Update)
    if not ok then Fail(err) end
end

function m.WantsEvent(_, event)
    if event == "PLAYER_ENTERING_WORLD" then return true end
    if event == "PLAYER_TARGET_CHANGED" or CAST_EVENTS[event] then return B.TileOn() end
    return B.TileOn() or MoonkinWarnOn() or Db().clearcastOoc == true
end

function m.OnEvent(_, event, a1, a2, a3)
    if CAST_EVENTS[event] then
        -- Followed out of a fight and while the display pauses too: a pull begins with a cast.
        if Plain(a1) and a1 == "player" and StarfireEvent(event, a2, a3) then ApplyGates(tile) end
    elseif event == "UPDATE_SHAPESHIFT_FORM" then
        if S.inCombat or Db().clearcastOoc == true then Update() else UpdateMoonkin() end
    elseif event == "PLAYER_DEAD" then
        UpdateMoonkin(true)
    elseif event == "ZONE_CHANGED_NEW_AREA" or event == "LOADING_SCREEN_DISABLED"
        or event == "PLAYER_MOUNT_DISPLAY_CHANGED"
        or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        UpdateMoonkin()
    elseif event == "PLAYER_TARGET_CHANGED" then
        RefreshDots()
        if S.inCombat then Update() end
    elseif event == "PLAYER_ENTERING_WORLD" then
        sf.phase = nil
        Drive(S.inCombat)
        Tile()
        Update()
    end
end

function m.OnOOCSync()
    if S.inCombat then return end
    if tile then
        if tile.oomPending then AttachClearcasting(tile) end
        if oocCc.pending then oocCc.Attach(tile.parent) end
        oocCc.SyncScale()
    end
    Update()
end

function m.OnCombat(_, entering)
    if entering then Unsay() end
    Drive(entering)
    if entering then
        RefreshDots()
        Update()
        return
    end
    if tile then
        if tile.ecPending then AttachEclipse(tile) end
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
        if t.ecPending then AttachEclipse(t) end
        if t.oomPending then AttachClearcasting(t) end
        if oocCc.pending then oocCc.Attach(t.parent) end
        oocCc.SyncScale()
        t.main.hpSpell = nil   -- its picture anew with the next look
    end
    Update()
end

-- /hc check: talents, whether the tile shows and why (its setting, the talent, the form), how the game's parts were
-- built (Eclipse's STARFIRE gate and its charges, FREE, the chips) and the display. Runs without a tile (a cat or
-- a bear, switched off, before its first build): it then says why there is none.
function m.Check(_, add)
    local db = Db()
    add(("talents ec=%s oom=%s mk=%s ds=%s"):format(TF(S.Talent("eclipse")), TF(S.Talent("omenOfClarity")),
        TF(S.Talent("moonkinForm")), TF(S.Talent("dreamstate"))))
    local form = FormWord()
    local mkOn = MoonkinWarnOn()
    local why
    if not S.Active(m) then why = "class"
    elseif TileOn() then
        if not tile then why = mkOn and "notBuilt+noMoonkin" or (S.Locked() and "notBuilt(combat)" or "notBuilt")
        elseif not S.inCombat then why = unlocked and "unlocked" or "ooc"
        elseif form == "cat" or form == "bear" then why = "form:" .. form
        else why = "shown" end
    elseif mkOn then
        why = S.inCombat and (form == "cat" or form == "bear") and ("form:" .. form) or "noMoonkin"
    elseif not ns.ClassDisplaysEnabled(db) then why = "classDisplays"
    elseif db.balanceTile == "off" then why = "option"
    else why = "noTalent:eclipse" end
    local active = why == "shown" or why == "ooc" or why == "unlocked" or why == "noMoonkin" or why == "notBuilt+noMoonkin"
    add(("active=%s why=%s form=%s"):format(active and "yes" or "no", why, form))
    add(("tile=%s/%s feral=%s missing=%s mf=%s is=%s"):format(tostring(db.balanceTile), TileOn() and "on" or "off",
        TF(form == "cat" or form == "bear"), tostring(db.balanceMissing or "off"), TF(S.Knows("moonfire")),
        TF(S.Knows("insectSwarm"))))
    add(("noMoonkin=%s/%s"):format(db.balanceNoMoonkin ~= false and "on" or "off", tostring(st.moonkinWhy or "idle")))
    -- One part each: a refusal's reason can be long (S.Wrap cuts a part at 74 characters).
    add("ec=" .. st.ecWhy); add("oom=" .. st.oomWhy); add("dot=" .. st.dotWhy)
    add(("ccTimer=%s%s oocCc=%s/%s"):format(TF(st.oomTime), TF(st.oomBar), oocCc.Status(), tostring(oocCc.arm or "idle")))
    -- The STARFIRE gates: the game's own bars over Eclipse's charges (1-4, 2-4 while Starfire is cast); "built" means it listens, what it shows is
    -- the game's.
    add(("gate=%s charges=%s free=%s wrath=%s starfire=%s"):format(tile and tile.ecGateWrap and "built" or "none",
        tile and tile.ecBox and "built" or "none", Seen(tile and tile.oomWrap), TF(S.Knows("wrath")), TF(S.Knows("starfire"))))
    -- The game's count of the charges, the highlight inside the STARFIRE gate, the card as painted under it.
    add(("look charges=%s sfGlow=%d glowKey=%s"):format(tile and tile.ecChip and "native" or "none",
        tile and tile.gateGlows and #tile.gateGlows or 0, tostring(tile and tile.gateGlowKey or "none")))
    add(("starfireCast=%s castGate=%s held=%s"):format(tostring(sf.phase or "none"), Seen(tile and tile.ecCastWrap), st.sfHeld or "-"))
    if tile then
        add(("card word=%s/%s spell=%s"):format(tostring(tile.word or "-"), tostring(tile.kind or "-"), tostring(tile.main.hpSpell or "-")))
    end
    add("chips=" .. table.concat(ChipKeys(), ","))
    local wins = {}
    for _, def in ipairs(DOT_DEFS) do
        local ch = dotChips[def.key]
        wins[#wins + 1] = def.key .. ":" .. Seen(ch.win)
        if DotWanted(def) or ch.built or ch.failed or ch.pending then
            add(ch.CheckLine(def.key))
        end
    end
    add("chipShow=" .. tostring(st.chipShow or "none") .. " " .. table.concat(wins, " "))
    if tile then
        add(("frame=%s gateWrap=%s glow=%s kind=%s"):format(Seen(tile.frame), Seen(tile.ecGateWrap), TF(tile.glowAt),
            tostring(tile.glowKind or S.GlowKind())))
    else
        add("frame=" .. (TileOn() and (S.Locked() and "notBuilt(combat)" or "notBuilt") or "none"))
    end
    add(Where(anchor))
    Opts(add, m.defaults)
    if errors > 0 then add("errors=" .. errors) end
end

local function Sample(parent)
    local K = S.Kit()
    if not K then return nil end
    local f = CreateFrame("Frame", nil, parent)
    local holder = CreateFrame("Frame", nil, f)
    holder:SetSize(C.W, C.H)
    holder:SetPoint("LEFT", f, "LEFT", 0, 0)
    local t = BuildTile(holder, true)
    if not t then return nil end
    S.SetCount(t.main, 4)
    local function Refresh()
        t.glowAt, t.layKind = nil, nil
        Paint(t, "STARFIRE", "twist", "starfire", true)
        f:SetSize(t.width, C.H)
    end
    Refresh()
    f.tile, f.Refresh = t, Refresh
    return f
end
B.Sample = Sample

S.Page({
    key = "balance", group = "druid", name = L.BAL_PAGE, module = m, order = 38, icon = S.SPEC_ICON.balance,
    sample = Sample, sub = L.BAL_PAGE_SUB, segW = 288,
    build = function(page, kit)
        local Lk = kit.L
        kit.Heading(page, Lk.BAL_SEC, 408248)
        kit.SegmentRow(page, "balanceTile", Lk.BAL_TILE, Lk.BAL_TILE_TIP, 180,
            { { "auto", Lk.BAL_AUTO }, { "on", Lk.BAL_ON }, { "off", Lk.BAL_OFF } })
        kit.SegmentRow(page, "balanceMissing", Lk.BAL_MISSING, Lk.BAL_MISSING_TIP, 256,
            { { "both", Lk.BAL_MISS_BOTH }, { "moonfire", Lk.BAL_MISS_MF }, { "swarm", Lk.BAL_MISS_IS },
              { "off", Lk.BAL_MISS_OFF } })
        kit.Needs(kit.ToggleRow(page, "balanceNoMoonkin", Lk.BAL_NO_MOONKIN, Lk.BAL_NO_MOONKIN_TIP), "moonkinForm")
        kit.Needs(kit.ToggleRow(page, "clearcastOoc", Lk.CLEARCAST_OOC, Lk.CLEARCAST_OOC_TIP), "omenOfClarity")
    end,
})

return B
