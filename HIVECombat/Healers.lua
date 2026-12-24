-- Healers.lua: combat tiles for the four healing classes in WoW Forever (Interface 16001).
--
-- Cues that change with the fight; no raid frames and no plain cooldown bar:
--   * Holy Paladin (healPaladin): Infusion of Light (437063) native HELPFUL|PLAYER FAST HL overlay + Light's Vigil
--     (1310911..1311595) 30-second staged window (cleared when Holy Shock refunds its cooldown) -> VIGIL SHOCK
--     while Holy Shock can be cast, a calm VIGIL with the window's time while it cools. Without Light's Vigil the
--     right field is Holy Shock's own.
--   * Resto Shaman (healShaman): Riptide (408521..1239243, 15 s HoT / Chain Heal +50% synergy window, 8 s CD) +
--     Mana Tide Totem (16190..1325256) gated natively via UnitPowerPercent (<= 50% mana -> MANA TIDE). Water Shield via Reminders.lua.
--   * Resto Druid (healDruid): Clearcasting (16870) native FREE HEAL overlay + Innervate (29166) gated natively via
--     UnitPowerPercent (<= 45% mana -> INNERVATE). Automatically hidden in Bear, Dire Bear, and Cat Form.
--   * Holy & Disc Priest (healPriest): Power Infusion (10060, 3 min CD, native HELPFUL|PLAYER 15 s PI +20% self-buff
--     overlay with live timer & foot line since Forever Dec 15/16 tuning) + Inner Focus (14751) gated natively via
--     UnitPowerPercent (<= 65% mana -> INNER FOCUS).
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L

local H = {}
ns.Healers = H

local FORM_FERAL = { [1] = true, [5] = true, [8] = true } -- Cat, Bear, Dire Bear
local INK = S.INK   -- obsidian (UI.COLOR.ink; its fallback in Specs.lua)

local C = {
    TICK = 0.1,
    VIGIL_DUR = 30,
    SHOCK_CD = 10,
    RIPTIDE_CD = 8,
    RIPTIDE_DUR = 15,
    TIDE_CD = 300,
    GROWTH_CD = 10,
    SWIFTMEND_CD = 15,
    INNERVATE_CD = 360,
    MENDING_CD = 10,
    PENANCE_CD = 12,
    FOCUS_CD = 180,
    PI_CD = 180,
    SHAMAN_MANA = 0.50,
    DRUID_MANA = 0.45,
    PRIEST_MANA = 0.65,
    W = S.TILE.ICON_W * 2 + S.TILE.MID,
    H = S.TILE.H,
    ICON = S.TILE.ICON_W,
    PLATE_W = S.TILE.TIMED_W,
    -- A window's time in the middle of its field with a foot line (S.SetTime / S.SetRun),
    -- no shaded box, no bar over the icon; the two marks under the plaque only doubled the fields' state and
    -- are gone.
}

S.Text({
    HEAL_AUTO = { "Auto", "Auto" },
    HEAL_ON = { "On", "An" },
    HEAL_OFF = { "Off", "Aus" },
    HEAL_PAL_PAGE = { "Holy", "Heilig" },
    HEAL_PAL_PAGE_SUB = {
        "Infusion of Light, Light's Vigil and Holy spells",
        "Lichtinfusion, Wacht des Lichts und Heilig-Zauber",
    },
    HEAL_SHA_PAGE_SUB = { "Riptide, Mana Tide, totem and shield", "Springflut, Manaflut, Totem und Schild" },
    HEAL_DRU_PAGE_SUB = { "Clearcasting and Innervate", "Freizaubern und Anregen" },
    HEAL_PRI_PAGE_SUB = { "Inner Focus and Power Infusion", "Innerer Fokus und Seele der Macht" },
    HEAL_PAL_SEC = { "Infusion of Light & Light's Vigil", "Lichtinfusion & Wacht des Lichts" },
    HEAL_PAL_NAME = { "Holy Tile", "Heilig-Kachel" },
    HEAL_PAL_OPT = { "Holy Tile", "Heilig-Kachel" },
    HEAL_PAL_TIP = {
        "HOLY LIGHT on Infusion of Light. VIGIL SHOCK when Holy Shock is ready for Light's Vigil.",
        "HOLY LIGHT bei Lichtinfusion. VIGIL SHOCK, wenn Heiliger Schock für Wacht des Lichts bereit ist.",
    },
    HEAL_SHA_PAGE = { "Restoration", "Wiederherstellung" },
    HEAL_SHA_SEC = { "Riptide & Mana Tide", "Springflut & Manaflut" },
    HEAL_SHA_NAME = { "Restoration Tile", "Wiederherstellungs-Kachel" },
    HEAL_SHA_OPT = { "Restoration Tile", "Wiederherstellungs-Kachel" },
    HEAL_SHA_TIP = {
        "CH +50% for the 15 seconds in which Chain Heal on your Riptide target heals more. MANA TIDE when you're "
            .. "low.",
        "CH +50% für die 15 Sekunden, in denen Kettenheilung auf dein Springflut-Ziel stärker heilt. MANA TIDE bei "
            .. "wenig Mana.",
    },
    HEAL_SHA_MANA = { "Mana Tide below", "Manaflut unter" },
    HEAL_SHA_MANA_TIP = { "", "" },
    HEAL_DRU_PAGE = { "Restoration", "Wiederherstellung" },
    HEAL_DRU_SEC = { "Clearcasting & Innervate", "Freizaubern & Anregen" },
    HEAL_DRU_NAME = { "Restoration Tile", "Wiederherstellungs-Kachel" },
    HEAL_DRU_OPT = { "Restoration Tile", "Wiederherstellungs-Kachel" },
    HEAL_DRU_TIP = {
        "FREE HEAL on Clearcasting, INNERVATE when you're low on mana. Hidden in Bear and Cat Form.",
        "FREE HEAL bei Freizaubern, INNERVATE bei wenig Mana. In Bären- und Katzengestalt ausgeblendet.",
    },
    HEAL_DRU_MANA = { "Innervate below", "Anregen unter" },
    HEAL_DRU_MANA_TIP = { "", "" },
    HEAL_PRI_PAGE = { "Holy & Discipline", "Heilig & Disziplin" },
    HEAL_PRI_SEC = { "Inner Focus & Power Infusion", "Innerer Fokus & Seele der Macht" },
    HEAL_PRI_NAME = { "Healing Tile", "Heil-Kachel" },
    HEAL_PRI_OPT = { "Healing Tile", "Heil-Kachel" },
    HEAL_PRI_TIP = {
        "INNER FOCUS when you're low on mana. PI +20% counts down Power Infusion on yourself.",
        "INNER FOCUS bei wenig Mana. PI +20% zählt Seele der Macht auf dir selbst runter.",
    },
    HEAL_PRI_MANA = { "Inner Focus below", "Innerer Fokus unter" },
    HEAL_PRI_MANA_TIP = { "", "" },
})

S.WatchKnown("holyShock", "lightsVigil", "riptide", "manaTideTotem", "wildGrowth", "swiftmend", "innervate",
    "prayerOfMending", "penance", "innerFocus", "powerInfusion")
S.Watch("holyShock", C.SHOCK_CD)
S.Watch("riptide", C.RIPTIDE_CD)
S.Watch("manaTideTotem", C.TIDE_CD)
S.Watch("wildGrowth", C.GROWTH_CD)
S.Watch("swiftmend", C.SWIFTMEND_CD)
S.Watch("innervate", C.INNERVATE_CD)
S.Watch("prayerOfMending", C.MENDING_CD)
S.Watch("penance", C.PENANCE_CD)
S.Watch("innerFocus", C.FOCUS_CD)
S.Watch("powerInfusion", C.PI_CD)

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    PLAYER_DEAD = true,
    UNIT_SPELLCAST_SUCCEEDED = true,
    SPELL_UPDATE_COOLDOWN = true,
    UPDATE_SHAPESHIFT_FORM = true,
}

local m = S.Module({
    key = "healers",
    classes = { PALADIN = true, SHAMAN = true, DRUID = true, PRIEST = true },
    tile = true,
    defaults = {
        healPaladin = "auto",
        healShaman = "auto",
        healShamanMana = C.SHAMAN_MANA,
        healDruid = "auto",
        healDruidMana = C.DRUID_MANA,
        healPriest = "auto",
        healPriestMana = C.PRIEST_MANA,
    },
    events = EVENTS,
})
H.module = m
S.Want(EVENTS)

local CLASS_SPEC = {
    PALADIN = { key = "healPaladin", switch = "healPaladin", talents = { "infusionOfLight", "lightsVigil" },
        dpsTalents = { "championOfTheLight", "vengeance", "sacredArbiter" },
        guarded = { infusionOfLight = true } },
    SHAMAN  = { key = "healShaman",  switch = "healShaman",  talents = { "riptide", "manaTideTotem" },
        dpsTalents = { "lightningMastery", "elementalFocus", "maelstromWeapon", "stormstrike" },
        guarded = { manaTideTotem = true } },
    DRUID   = { key = "healDruid",   switch = "healDruid",   talents = { "wildGrowth", "swiftmend" } },
    PRIEST  = { key = "healPriest",  switch = "healPriest",  talents = { "prayerOfMending", "penance", "powerInfusion" },
        blockIf = { "shadowform" } },
}
H.CLASS_SPEC = CLASS_SPEC

local function Db() return ns.db or {} end
local function Num(v) return Plain(v) and type(v) == "number" end
local function TF(v)
    if v == true then return "T" elseif v == false then return "F" end
    return "?"
end
local function MyClass()
    if S.inCombat and S.class then return S.class end
    return ns.PlayerClass() or S.class
end
local function MySpec() return CLASS_SPEC[MyClass()] end

local function HasAny(list)
    if not list then return false end
    local tal = S.talent
    for i = 1, #list do
        local key = list[i]
        if tal[key] == true then return true, key end
    end
    return false
end

local function SpecState(spec, wantWhy)
    if not spec then return false, wantWhy and "class" or nil end
    local db = ns.db
    local v = db and db[spec.switch]
    if v == "off" then return false, wantWhy and ("option:" .. spec.switch) or nil end
    if v == "on" then return true, nil end
    local blocked, blkKey = HasAny(spec.blockIf)
    if blocked then return false, wantWhy and ("dpsSpec:" .. blkKey) or nil end
    local isDps = HasAny(spec.dpsTalents)
    local unread = false
    local talents = spec.talents
    local guarded = spec.guarded
    local tal = S.talent
    for i = 1, #talents do
        local key = talents[i]
        local tv = tal[key]
        if tv == true then
            if not (isDps and guarded and guarded[key]) then return true, nil end
        elseif tv == nil then
            unread = true
        end
    end
    if isDps then return false, wantWhy and "dpsSpec" or nil end
    if unread then return nil, wantWhy and ("unread:" .. talents[1]) or nil end
    return false, wantWhy and ("noTalent:" .. talents[1]) or nil
end

local specOnCache = {}
function H.SpecOn(class)
    local cls = class or MyClass()
    local spec = CLASS_SPEC[cls]
    if not spec then return false end
    local db = ns.db
    local sw = db and db[spec.switch]
    local locked = S.inCombat and S.Locked()
    if locked and specOnCache.cls == cls and specOnCache.gen == S.profileGen and specOnCache.sw == sw then
        return specOnCache.val
    end
    local on = SpecState(spec, false) == true
    if locked then
        specOnCache.cls, specOnCache.gen, specOnCache.sw, specOnCache.val = cls, S.profileGen, sw, on
    end
    return on
end
-- Reminder selection and the Paladin seal profile use the build even without a tile.
local function SpecOn(class) return ns.ClassDisplaysOn() and H.SpecOn(class) end

-- CRITICAL: check ONLY the sub-feature for the player's own class so e.g. a Paladin is never evaluated on Resto Shaman.
function m.State()
    return SpecState(MySpec(), true)
end

local said = {}
local function Say(key, value)
    if said[key] == value then return end
    said[key] = value
    S.Note(m, key .. "=" .. tostring(value))
end
H.said = said

local errors = 0
local function Fail(err)
    errors = errors + 1
    if ns.NoteError then ns.NoteError("healers", err) else S.lastError = "healers: " .. tostring(err) end
end

local function InFeralForm()
    local get = _G.GetShapeshiftForm
    if type(get) ~= "function" then return false end
    local okI, index = pcall(get)
    if not (okI and Num(index)) or index == 0 then return false end
    local info = _G.GetShapeshiftFormInfo
    if type(info) == "function" then
        local okF, _, active, _, spellID = pcall(info, index)
        if okF and Plain(active) and active == true and Num(spellID) then
            return S.Is("catForm", spellID) or S.Is("bearForm", spellID) or S.Is("direBearForm", spellID)
        end
    end
    local formID = _G.GetShapeshiftFormID
    if type(formID) == "function" then
        local okD, id = pcall(formID)
        if okD and Num(id) then return FORM_FERAL[id] == true end
    end
    return false
end
H.InFeralForm = InFeralForm

local st = {
    vigilUntil = nil,
    riptideUntil = nil,
    shown = false,
    state = "WAIT",
    why = "-",
    procWhy = "none",
    manaWhy = "none",
}
H.state = st

-- ---------------------------------------------------------------------------------------------
-- Native UnitPowerPercent cap curve (Mana <= threshold -> 1, else 0).
-- ---------------------------------------------------------------------------------------------
local manaCurves = {}
local function CapCurve(cap)
    local util = _G.C_CurveUtil
    local step = _G.Enum and _G.Enum.LuaCurveType and _G.Enum.LuaCurveType.Step
    if not (util and type(util.CreateCurve) == "function" and step) then return nil, "no C_CurveUtil" end
    local key = math.floor(cap * 1000 + 0.5)
    if manaCurves[key] then return manaCurves[key] end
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
    manaCurves[key] = cv
    return cv
end

local function ApplyManaGate(t, show, castable, cap)
    if not (t.manaReadyWrap and t.manaCurveWrap) then return end
    if not (show and castable) then
        S.Visible(t.manaReadyWrap, false)
        if t.glowReadyWrap then S.Visible(t.glowReadyWrap, false) end
        st.manaWhy = not show and "hidden" or "cd"
        return
    end
    local get = _G.UnitPowerPercent
    if type(get) ~= "function" then
        S.Visible(t.manaReadyWrap, false)
        if t.glowReadyWrap then S.Visible(t.glowReadyWrap, false) end
        st.manaWhy = "no UnitPowerPercent"
        return
    end
    local cv, why = CapCurve(cap)
    if why then
        S.Visible(t.manaReadyWrap, false)
        if t.glowReadyWrap then S.Visible(t.glowReadyWrap, false) end
        st.manaWhy = why
        return
    end
    local pMana = _G.Enum and _G.Enum.PowerType and _G.Enum.PowerType.Mana or 0
    local ok, val = pcall(get, "player", pMana, false, cv)
    if not ok then
        S.Visible(t.manaReadyWrap, false)
        if t.glowReadyWrap then S.Visible(t.glowReadyWrap, false) end
        st.manaWhy = "power refused"
        return
    end
    local okSet = pcall(t.manaCurveWrap.SetAlpha, t.manaCurveWrap, val)
    S.Visible(t.manaReadyWrap, okSet)
    if t.glowReadyWrap and t.glowManaWrap then
        S.Visible(t.glowReadyWrap, okSet)
        if okSet then pcall(t.glowManaWrap.SetAlpha, t.glowManaWrap, val) end
    end
    st.manaWhy = okSet and "armed" or "alphaRefused"
end

-- ---------------------------------------------------------------------------------------------
-- Native HELPFUL|PLAYER proc/self-buff overlay (Infusion of Light 437063 / Clearcasting 16870 / Power Infusion 10060).
-- ---------------------------------------------------------------------------------------------
-- The highlight on the field the game's word points to (the proc/buff's own field under FAST HL,
-- FREE HEAL and PI +20%), drawn inside the game's face so that it comes and goes with the word; its kind picked anew
-- out of a fight only (SyncGateGlows).
local function GateGlow(t, owner, b, field)
    local K = S.Kit()
    local host = CreateFrame("Frame", nil, owner, "DisableUntrustedLayoutScriptsTemplate")
    host:SetAllPoints(field)
    host:SetFrameLevel(field:GetFrameLevel() + 3)
    local _, pick = K.Glow(host, b and b.AddAuraShownAnimation and b or nil, C.ICON, C.H)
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

local procRetry = false
local oocCc = S.OocPlaque({
    group = "HealDruidCCOOC", rankKey = "clearcastingBuff", word = "FREE HEAL", palette = "swing",
    level = 12, width = C.PLATE_W,
    onRetry = function() if H.Update then H.Update(ns.Now()) end end,
})
H.oocCc = oocCc

local function SetSpellTex(field, id, fallback)
    local get = C_Spell and C_Spell.GetSpellTexture
    if type(get) ~= "function" then return end
    local ok, tex = pcall(get, id)
    if ok and Plain(tex) and tex then field.icon:SetTexture(tex); return end
    if fallback then
        local ok2, tex2 = pcall(get, fallback)
        if ok2 and Plain(tex2) and tex2 then field.icon:SetTexture(tex2) end
    end
end

local function AttachProc(t, cfg)
    if not (cfg and cfg.procGroup) then return end
    if t.procBuilt or t.procFailed then return end
    if S.Locked() or (S.AurasClosed and S.AurasClosed()) then
        t.procPending = true
        if not S.Locked() and not procRetry and ns.After then
            procRetry = true
            ns.After(1, function()
                procRetry = false
                if t.procPending then AttachProc(t, cfg) end
            end)
        end
        return
    end
    t.procPending = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t.procFailed, st.procWhy = true, whyA; return end
    local K = S.Kit()
    local ids = {}
    for _, id in ipairs(S.RANKS[cfg.procRank]) do ids[id] = true end
    local ok, err = pcall(function()
        local wrap = CreateFrame("Frame", nil, t.parent)
        S.PlacePlaque(wrap, t.parent)
        wrap:SetSize(C.PLATE_W, K.BADGE_H)
        wrap:SetFrameLevel(t.parent:GetFrameLevel() + 12)
        wrap:Show()
        wrap:SetAlpha(0)
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetSize(1, 1)
        box:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraGroup(cfg.procGroup, "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                local face
                if S.BindTimedPlaque then
                    local okTime, okBar
                    face, okTime, okBar = S.BindTimedPlaque(b, wrap, cfg.procWord, "swing", { width = C.PLATE_W })
                    st.procTime, st.procBar = okTime, okBar
                else
                    face = CreateFrame("Frame", nil, b, "DisableUntrustedLayoutScriptsTemplate")
                    face:SetAllPoints(wrap)
                    face:SetFrameLevel(wrap:GetFrameLevel() + 1)
                    K.PlaqueFill(face, K.PLAQUES.swing)
                    local word = K.PlaqueText(face, cfg.procWord, K.PLAQUES.swing, K.BADGE_SIZE)
                    word:SetPoint("CENTER", 0, K.TEXT_DROP)
                    if K.FitPlaque then K.FitPlaque(word) end
                end
                -- Active self-buff over a long-CD field (Power Infusion 15 s over 3 min sweep): keep the field bright while active.
                if cfg.procFieldIcon then
                    local lit = CreateFrame("Frame", nil, face, "DisableUntrustedLayoutScriptsTemplate")
                    lit:SetAllPoints(t.left)
                    lit:SetFrameLevel(t.left:GetFrameLevel() + 2)
                    lit:EnableMouse(false)
                    local key = lit:CreateTexture(nil, "BACKGROUND")
                    key:SetColorTexture(0, 0, 0, 1)
                    key:SetAllPoints()
                    local tex = lit:CreateTexture(nil, "ARTWORK")
                    tex:SetPoint("TOPLEFT", 1, -1)
                    tex:SetPoint("BOTTOMRIGHT", -1, 1)
                    K.Crop(tex, C.ICON - 2, C.H - 2)
                    if ns.UI and ns.UI.Unsnap then ns.UI.Unsnap(key); ns.UI.Unsnap(tex) end
                    SetSpellTex({ icon = tex }, cfg.procFieldIcon, cfg.leftFallback)
                    face.fieldIcon = lit
                    t.procFieldIcon = lit
                end
                -- The proc/buff's field (Infusion of Light, Clearcasting, Power Infusion) lights with its word.
                GateGlow(t, face, b, t.left)
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        t.procWrap, t.procBox = wrap, box
    end)
    if not ok then
        t.procFailed, st.procWhy = true, tostring(err):sub(1, 32)
        S.RetryField(t, "proc", function() AttachProc(t, cfg) end)
        return
    end
    t.procBuilt, st.procWhy = true, "built"
end

-- ---------------------------------------------------------------------------------------------
-- Shared lean tile construction (S.TILE Row geometry).
-- ---------------------------------------------------------------------------------------------
local function Field(parent, point, x, nestedGlow)
    local K = S.Kit()
    local f = S.Field(parent, C.H)
    f:SetSize(C.ICON, C.H)
    f:SetPoint(point, parent, point, x, 0)
    K.Crop(f.icon, C.ICON - 2, C.H - 2)
    local glowParent = f
    local readyWrap, manaWrap
    if nestedGlow then
        readyWrap = CreateFrame("Frame", nil, f)
        readyWrap:SetAllPoints(f)
        readyWrap:SetAlpha(0)
        manaWrap = CreateFrame("Frame", nil, readyWrap)
        manaWrap:SetAllPoints(f)
        manaWrap:SetAlpha(0)
        f.glowReady, f.glowMana = readyWrap, manaWrap
        glowParent = manaWrap
    end
    local top, pick = K.Glow(glowParent, nil, C.ICON, C.H)
    f.glowTop, f.glow = top, pick
    pick("none")
    return f, readyWrap, manaWrap
end

-- A window's field (Light's Vigil, Riptide): its time in the middle, white, and the time left as the
-- running foot line in the window's signal.
local function AttachTimer(field)
    field.hasTimer = true
    field.timerSecs = S.FieldTime(field)
    field.timerBar = S.FieldRun(field, "run")
    S.SetTime(field, nil)
end

local SPEC_CFG = {
    healPaladin = {
        timerSide = "right", procGroup = "HealInfusion", procRank = "infusionOfLightBuff", procWord = "HOLY LIGHT",
        leftIcon = 437063, leftFallback = 20473, rightIcon = 1310911, rightFallback = 20473,
    },
    healShaman = {
        timerSide = "left", manaWord = "MANA TIDE",
        leftIcon = 408521, rightIcon = 16190,
    },
    healDruid = {
        procGroup = "HealDruidCC", procRank = "clearcastingBuff", procWord = "FREE HEAL", manaWord = "INNERVATE",
        leftIcon = 16870, leftFallback = 408120, rightIcon = 29166,
    },
    healPriest = {
        procGroup = "HealPriestPI", procRank = "powerInfusion", procWord = "PI +20%", procFieldIcon = 10060,
        manaWord = "INNER FOCUS",
        leftIcon = 10060, leftFallback = 401859, rightIcon = 14751, rightFallback = 401859,
    },
}

local function BuildTile(parent, key, isSample)
    local K = S.Kit()
    if not K then return nil end
    local cfg = SPEC_CFG[key]
    local t = { parent = parent, specKey = key, isSample = isSample }
    K.Solid(parent, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
    local middle = K.Solid(parent, "BORDER", INK)
    middle:SetPoint("TOPLEFT", C.ICON + 1, -1)
    middle:SetPoint("BOTTOMRIGHT", -(C.ICON + 1), 1)
    t.left = Field(parent, "TOPLEFT", 0, false)
    t.right, t.glowReadyWrap, t.glowManaWrap = Field(parent, "TOPRIGHT", 0, (not isSample) and cfg.manaWord ~= nil)
    if cfg.timerSide == "left" then AttachTimer(t.left)
    elseif cfg.timerSide == "right" then AttachTimer(t.right) end

    t.plates = {}
    for _, kind in ipairs({ "wait", "twist", "swing" }) do
        local plate, text = K.Plate(parent, K.PLAQUES[kind], "", C.PLATE_W, K.BADGE_H, K.BADGE_SIZE)
        S.PlacePlaque(plate, parent)
        plate:SetFrameLevel(parent:GetFrameLevel() + 6)
        plate:Hide()
        t.plates[kind] = { plate = plate, text = text }
    end

    if (not isSample) and cfg.manaWord then
        local ready = CreateFrame("Frame", nil, parent)
        S.PlacePlaque(ready, parent)
        ready:SetSize(C.PLATE_W, K.BADGE_H)
        ready:SetFrameLevel(parent:GetFrameLevel() + 10)
        ready:SetAlpha(0)
        local curve = CreateFrame("Frame", nil, ready)
        curve:SetAllPoints(ready)
        curve:SetAlpha(0)
        K.PlaqueFill(curve, K.PLAQUES.twist)
        local word = K.PlaqueText(curve, cfg.manaWord, K.PLAQUES.twist, K.BADGE_SIZE)
        word:SetPoint("CENTER", 0, K.TEXT_DROP)
        if K.FitPlaque then K.FitPlaque(word) end
        t.manaReadyWrap, t.manaCurveWrap = ready, curve
    end

    function t.Lay()
        local side = S.GlowRoom(C.ICON, C.H)
        local w = math.max(C.W, 2 * C.ICON + C.PLATE_W + 2 * side)
        parent:SetSize(w, C.H)
        t.width = w
        t.layKind = S.GlowKind()
        return w
    end
    t.Lay()

    SetSpellTex(t.left, cfg.leftIcon, cfg.leftFallback)
    SetSpellTex(t.right, cfg.rightIcon, cfg.rightFallback)

    if (not isSample) and cfg.procGroup then
        AttachProc(t, cfg)
    end
    return t
end
H.BuildTile = BuildTile

local function Relay(t)
    if t.Lay and t.layKind ~= S.GlowKind() and not S.Locked() then
        local w = t.Lay()
        if t.anchor then t.anchor.w = w end
    end
end

-- The time anew only when its figure changes (UI.TimeText: whole from 10 on, a tenth under it); the foot line in the
-- window's signal (tone): the Vigil's window is one to act in (now), Riptide's one that runs (run).
local function SetTimer(field, left, dur, tone)
    if not (field and field.hasTimer == true) then return end
    if left and left > 0 and dur and dur > 0 then
        local key = left >= 10 and math.floor(left) or (math.floor(left * 10 + 1e-6) / 10 + 100)
        if rawget(field, "timerKey") ~= key then S.SetTime(field, left); field.timerKey = key end
        S.SetRun(field, math.min(1, math.max(0, left / dur)), tone or "run")
        field.timerTone = tone or "run"
    elseif rawget(field, "timerKey") ~= false then
        S.SetTime(field, nil)
        S.SetRun(field, nil)
        field.timerKey, field.timerTone = false, nil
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
    Relay(t)
    SyncGateGlows(t)
    local glowKind, color = S.GlowKind(), S.GlowColor()
    if t.glowPrevL ~= d.glowL or t.glowPrevR ~= d.glowR or t.glowPrevK ~= glowKind or t.glowPrevC ~= color then
        t.glowL = d.glowL and glowKind or "none"
        t.glowR = d.glowR and glowKind or "none"
        t.left.glow(t.glowL, color)
        t.right.glow(t.glowR, color)
        t.glowPrevL, t.glowPrevR, t.glowPrevK, t.glowPrevC = d.glowL, d.glowR, glowKind, color
    end
    SetTimer(t.left, d.leftTimer, d.leftDur, d.timerTone)
    SetTimer(t.right, d.rightTimer, d.rightDur, d.timerTone)
end
H.Paint = Paint

-- ---------------------------------------------------------------------------------------------
-- Anchors (staggered safely below every class's existing DPS/Tank tiles).
-- ---------------------------------------------------------------------------------------------
local anchors = {
    healPaladin = S.Anchor("healPaladinTile", L.HEAL_PAL_NAME, 0, -240, C.W, C.H),
    healShaman  = S.Anchor("healShamanTile",  L.HEAL_SHA_NAME, 0, -384, C.W, C.H),
    healDruid   = S.Anchor("healDruidTile",   L.HEAL_DRU_NAME, 0, -345, C.W, C.H),
    healPriest  = S.Anchor("healPriestTile",  L.HEAL_PRI_NAME, 0, -242, C.W, C.H),
}
anchors.healPaladin.module, anchors.healPaladin.enabled = m, function() return MyClass() == "PALADIN" and SpecOn("PALADIN") end
anchors.healShaman.module,  anchors.healShaman.enabled  = m, function() return MyClass() == "SHAMAN"  and SpecOn("SHAMAN") end
anchors.healDruid.module,   anchors.healDruid.enabled   = m, function() return MyClass() == "DRUID"   and SpecOn("DRUID") end
anchors.healPriest.module,  anchors.healPriest.enabled  = m, function() return MyClass() == "PRIEST"  and SpecOn("PRIEST") end
H.anchors = anchors

local tiles = {}
local unlocked = {}

-- Anchor the shared spell cues to the full healer tile, including its right-hand spell.
-- Only use a prepared frame. The cues also work with the healer tile switched off.
function H.PaladinHost()
    local tile = tiles.healPaladin
    if tile and MyClass() == "PALADIN" and SpecOn("PALADIN") then return tile.frame end
end

local function TileFor(key)
    if tiles[key] then return tiles[key] end
    if S.Locked() then return nil end
    local a = anchors[key]
    if not a then return nil end
    local f = S.AnchorFrame(a)
    local t = BuildTile(f, key, false)
    if t then
        t.frame = f
        t.anchor = a
        a.w = t.width
        S.Visible(f, false)
        tiles[key] = t
    end
    return t
end
H.TileFor = TileFor

local function CurrentTile()
    local spec = MySpec()
    if not spec then return nil, nil end
    -- Return an already-built tile even after the option is turned off so Update() can hide it cleanly.
    if tiles[spec.key] then return tiles[spec.key], spec end
    if not SpecOn() then return nil, spec end
    return TileFor(spec.key), spec
end

local function SyncIcons(t, key)
    if not t then return end
    if key == "healPaladin" then
        SetSpellTex(t.left, 437063, 20473)
        SetSpellTex(t.right, S.Has("lightsVigil") and 1310911 or 20473, 20473)
        t.shockSwept = nil   -- another talent, another sweep (DecidePaladin)
    elseif key == "healShaman" then
        S.SetIcon(t.left, "riptide")
        S.SetIcon(t.right, "manaTideTotem")
    elseif key == "healDruid" then
        SetSpellTex(t.left, 16870, 408120)
        S.SetIcon(t.right, "innervate")
    elseif key == "healPriest" then
        SetSpellTex(t.left, 10060, 401859)
        S.SetIcon(t.right, "innerFocus")
    end
end

local function Sweeps()
    local spec = MySpec()
    local t = spec and tiles[spec.key]
    if not t then return end
    if spec.key == "healPaladin" then
        -- Holy Shock's cooldown: over the Vigil's window, whose own time is the figure then, or on Holy Shock's own field.
        -- Outside the window the field is Light's Vigil's: no foreign sweep on it.
        local cooldown = t.right.cooldown
        if not cooldown then return end
        local window = st.vigilUntil ~= nil and st.vigilUntil > ns.Now()
        if t.hideCd ~= window and cooldown.SetHideCountdownNumbers
            and pcall(cooldown.SetHideCountdownNumbers, cooldown, window) then t.hideCd = window end
        if window or not S.Has("lightsVigil") then
            t.sweepR = S.Sweep(cooldown, "holyShock")
        else
            pcall(cooldown.Clear, cooldown)
            t.sweepR = false
        end
    elseif spec.key == "healShaman" then
        if t.left.cooldown then t.sweepL = S.Sweep(t.left.cooldown, "riptide") end
        if t.right.cooldown then t.sweepR = S.Sweep(t.right.cooldown, "manaTideTotem") end
    elseif spec.key == "healDruid" then
        if t.right.cooldown then t.sweepR = S.Sweep(t.right.cooldown, "innervate") end
    elseif spec.key == "healPriest" then
        if S.Has("powerInfusion") and t.left.cooldown then t.sweepL = S.Sweep(t.left.cooldown, "powerInfusion") end
        if t.right.cooldown then t.sweepR = S.Sweep(t.right.cooldown, "innerFocus") end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Per-class combat decisions (strictly dynamic procs, synergy windows & mana gates; zero static CD spam).
-- ---------------------------------------------------------------------------------------------
local dec = {}
local function DecidePaladin(now)
    local vigilLeft = st.vigilUntil and math.max(0, st.vigilUntil - now) or 0
    if st.vigilUntil and vigilLeft <= 0 then st.vigilUntil = nil end
    local vigilOn = vigilLeft > 0
    -- Holy Shock has 10 s of its own (20930, category 892), also after one on another target: gold only when it can be
    -- pressed (S.Castable). The window runs on calmly until then, with Holy Shock's sweep on it.
    local shockReady = S.Castable("holyShock")
    local ownShock = not vigilOn and not S.Has("lightsVigil")
    local wait = shockReady and "ready" or (S.Ready("holyShock") == "ready" and "oom" or "cd")
    local act = vigilOn and shockReady
    if vigilOn then dec.state = act and "VIGIL SHOCK" or "VIGIL"
    else dec.state = ownShock and shockReady and "SHOCK" or "WAIT" end
    dec.palette = act and "twist" or "wait"
    dec.leftLit = S.Has("infusionOfLight")
    dec.rightLit = act or (ownShock and shockReady)
    dec.glowL, dec.glowR = false, act
    dec.leftTimer, dec.leftDur = nil, nil
    -- The window to act in: its foot line in now (gold), its field lit with the word; waiting, in guard.
    dec.rightTimer, dec.rightDur, dec.timerTone = vigilLeft, C.VIGIL_DUR, act and "now" or "guard"
    dec.manaCastable, dec.manaCap = nil, nil
    if vigilOn then dec.why = act and "vigil:active" or ("vigil:shock " .. wait)
    else dec.why = ownShock and ("shock:" .. wait) or "wait" end
    return dec
end

local function DecideShaman(now)
    local ripLeft = st.riptideUntil and math.max(0, st.riptideUntil - now) or 0
    if st.riptideUntil and ripLeft <= 0 then st.riptideUntil = nil end
    local ripHot = ripLeft > 0
    local tideReady = S.Has("manaTideTotem") and S.Castable("manaTideTotem")
    dec.state = ripHot and "CH +50%" or "WAIT"
    dec.palette = ripHot and "swing" or "wait"
    dec.leftLit = ripHot
    dec.rightLit = tideReady
    -- CH +50% points to Chain Heal, not Riptide: Riptide's field runs (time and foot line), it no longer
    -- lights; Mana Tide's lights with MANA TIDE (the game's mana curve).
    dec.glowL, dec.glowR = false, tideReady
    dec.leftTimer, dec.leftDur, dec.timerTone = ripLeft, C.RIPTIDE_DUR, "run"
    dec.rightTimer, dec.rightDur = nil, nil
    dec.manaCastable, dec.manaCap = tideReady, tonumber(Db().healShamanMana) or C.SHAMAN_MANA
    dec.why = ripHot and "riptide:hot" or "wait"
    return dec
end

local function DecideDruid()
    local innReady = S.Knows("innervate") ~= false and S.Castable("innervate")
    dec.state, dec.palette = "WAIT", "wait"
    dec.leftLit = S.Has("omenOfClarity")
    dec.rightLit = innReady
    dec.glowL, dec.glowR = false, innReady
    dec.leftTimer, dec.leftDur = nil, nil
    dec.rightTimer, dec.rightDur = nil, nil
    dec.manaCastable, dec.manaCap = innReady, tonumber(Db().healDruidMana) or C.DRUID_MANA
    dec.why = innReady and "innervate:ready" or "innervate:cd"
    return dec
end

local function DecidePriest()
    local focusReady = S.Has("innerFocus") and S.Castable("innerFocus")
    local piReady = S.Has("powerInfusion") and S.Castable("powerInfusion")
    dec.state, dec.palette = "WAIT", "wait"
    dec.leftLit = piReady
    dec.rightLit = focusReady
    dec.glowL, dec.glowR = false, focusReady
    dec.leftTimer, dec.leftDur = nil, nil
    dec.rightTimer, dec.rightDur = nil, nil
    dec.manaCastable, dec.manaCap = focusReady, tonumber(Db().healPriestMana) or C.PRIEST_MANA
    dec.why = focusReady and "focus:ready" or (piReady and "pi:ready" or "wait")
    return dec
end

-- The previews: the word that is now, the field it points to lit, a window's time
-- in the middle of its field with its foot line, what waits dark.
local SAMPLES = {
    healPaladin = {
        state = "VIGIL SHOCK", palette = "twist", leftLit = false, rightLit = true, glowL = false, glowR = true,
        rightTimer = 22.4, rightDur = C.VIGIL_DUR, timerTone = "now",
    },
    healShaman = {
        state = "CH +50%", palette = "swing", leftLit = true, rightLit = false, glowL = false, glowR = false,
        leftTimer = 11.4, leftDur = C.RIPTIDE_DUR, timerTone = "run",
    },
    healDruid = {
        state = "FREE HEAL", palette = "swing", leftLit = true, rightLit = false, glowL = true, glowR = false,
    },
    healPriest = {
        state = "INNER FOCUS", palette = "twist", leftLit = false, rightLit = true, glowL = false, glowR = true,
    },
}

local function SyncDruidOoc(t, key, on, feral)
    if key ~= "healDruid" then
        oocCc.Sync(nil, false, false, false, "spec")
        return
    end
    local optOn = Db().clearcastOoc == true
    local balOwns = optOn and on and not feral and ns.Balance and ns.Balance.TileOn and ns.Balance.TileOn() == true
    local skipWhy = feral and "form" or (balOwns and "balOwns" or "tileOff")
    oocCc.Sync(t and t.parent, on and not feral and not balOwns, optOn, unlocked[key] == true, skipWhy)
end

local function Update(now, preOn)
    now = now or ns.Now()
    if not S.Active(m) then return end
    local t, spec = CurrentTile()
    if not (t and spec) then
        SyncDruidOoc(nil, nil, false, false)
        return
    end
    local key = spec.key
    local on = preOn ~= nil and preOn or SpecOn()
    local feral = key == "healDruid" and InFeralForm()
    local show = on and S.inCombat and not feral
    st.shown = show
    if show then
        local d
        if key == "healPaladin" then
            d = DecidePaladin(now)
            local window = st.vigilUntil ~= nil
            if t.shockSwept ~= window then t.shockSwept = window; Sweeps() end
        elseif key == "healShaman" then d = DecideShaman(now)
        elseif key == "healDruid" then d = DecideDruid()
        else d = DecidePriest() end
        if d.state ~= st.state or d.why ~= st.why or key ~= st.saidKey then
            st.state, st.why, st.saidKey = d.state, d.why, key
            Say("tile", key .. ":" .. d.state .. " " .. d.why)
        end
        Paint(t, d)
        if t.procWrap then S.Visible(t.procWrap, true) end
        ApplyManaGate(t, true, d.manaCastable == true, d.manaCap or 0.50)
        S.Visible(t.frame, true)
        SyncDruidOoc(t, key, on, feral)
        return
    end
    if t.procWrap then S.Visible(t.procWrap, false) end
    ApplyManaGate(t, false, false, 0.50)
    if unlocked[key] and on then
        Paint(t, SAMPLES[key])
        if t.glowReadyWrap and t.glowManaWrap then
            local g = SAMPLES[key].glowR == true
            t.glowReadyWrap:SetAlpha(g and 1 or 0)
            t.glowManaWrap:SetAlpha(g and 1 or 0)
        end
        S.Visible(t.frame, true)
    else
        S.Visible(t.frame, false)
        Relay(t)
    end
    SyncDruidOoc(t, key, on, feral)
end
H.Update = Update

for key, a in pairs(anchors) do
    a.OnUnlock = function(on)
        unlocked[key] = on == true
        if S.inCombat then return end
        local ok, err = pcall(Update, ns.Now())
        if not ok then Fail(err) end
    end
end

local function HealerOn() return SpecOn(ns.PlayerClass() or S.class) end
local driver = CreateFrame("Frame")
driver:Hide()
H.driver = driver
local acc = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc < C.TICK then return end
    if acc < 0.3 then
        local running = false
        if st.vigilUntil or st.riptideUntil then
            local now = ns.Now()
            running = (st.vigilUntil ~= nil and st.vigilUntil > now)
                or (st.riptideUntil ~= nil and st.riptideUntil > now)
        end
        if not running then return end
    end
    acc = 0
    if not (ns.db and S.Active(m) and S.inCombat) then driver:Hide(); return end
    local on = HealerOn()
    local ok, err = pcall(Update, ns.Now(), on)
    if not ok then Fail(err) end
    if not on then driver:Hide() end
end)
local function Drive(on) if on and HealerOn() then driver:Show() else driver:Hide() end end
function m.OnOptionCombat()
    Drive(S.inCombat)
    if HealerOn() then Sweeps() end
    local ok, err = pcall(Update, ns.Now())
    if not ok then Fail(err) end
end

-- In Forever, casting Holy Shock on the Light's Vigil target consumes the mark AND refunds Holy Shock's 10 s cooldown
-- (isActive == false, or only on 1.5 s GCD during SPELL_UPDATE_COOLDOWN without any real 10 s CD arriving). Casting
-- Holy Shock on an enemy or a different ally starts the normal 10 s CD (isActive == true and isOnGCD == false).
-- Wait through the 0.20 s settle window so neither an early GCD event (before the CD) nor an early CD event
-- (before the 20-52 ms server refund) misclassifies the cast. Works for @target, @mouseover, and click-cast.
local function HolyShockCooldownState(id)
    local fn = _G.C_Spell and _G.C_Spell.GetSpellCooldown
    if type(fn) ~= "function" then return "unknown" end
    local ok, info = pcall(fn, id or 20473)
    if not (ok and type(info) == "table") then return "unknown" end
    if Plain(info.isActive) and info.isActive == false then return "refunded" end
    if Plain(info.isActive) and info.isActive == true then
        if Plain(info.isOnGCD) and info.isOnGCD == true then return "gcd" end
        if Plain(info.isOnGCD) and info.isOnGCD == false then return "cooling" end
    end
    return "unknown"
end

local function CooldownMatchesHolyShock(id, base, recovery)
    if Plain(id) and id == nil then return true end
    if S.Is("holyShock", id) or S.Is("holyShock", base) then return true end
    local constants = _G.Constants
    local consts = constants and constants.SpellCooldownConsts
    local gcdCategory = consts and consts.GLOBAL_RECOVERY_CATEGORY
    if Plain(gcdCategory) and type(gcdCategory) == "number" and Plain(recovery) and recovery == gcdCategory then
        return true
    end
    return false
end

local function ResolveVigilShock(now, final, id, base, recovery)
    local pend = st.vigilShock
    if not pend then return end
    if not st.vigilUntil then st.vigilShock = nil; return end
    if not final then
        if not CooldownMatchesHolyShock(id, base, recovery) then return end
        local state = HolyShockCooldownState(pend.id)
        if state == "cooling" or state == "gcd" then
            pend.last = state
        elseif state == "refunded" then
            pend.sawRefund = true
            st.vigilUntil, st.vigilShock = nil, nil
            S.ResetCooldown("holyShock")
            Say("vigil", "spent")
            if S.inCombat and SpecOn() then Update(now) end
        end
        return
    end
    -- Final 0.20 s check: trust the latest SPELL_UPDATE_COOLDOWN state (never let a stale isOnGCD outside the event
    -- override a GCD-only refund, and allow a 0 ms cooling -> +20-52 ms server refund to GCD transition to clear).
    local fresh = HolyShockCooldownState(pend.id)
    st.vigilShock = nil
    if fresh == "refunded" or pend.sawRefund then
        st.vigilUntil = nil
        S.ResetCooldown("holyShock")
        Say("vigil", "spent")
        if S.inCombat and SpecOn() then Update(now) end
    elseif pend.last == "cooling" or (pend.last == nil and fresh == "cooling") then
        Say("vigil", "kept:cd")
    elseif pend.last == "gcd" then
        st.vigilUntil = nil
        S.ResetCooldown("holyShock")
        Say("vigil", "spent:gcd")
        if S.inCombat and SpecOn() then Update(now) end
    else
        Say("vigil", "kept:?")
    end
end

function m.WantsEvent(_, event, cls)
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_DEAD" then return true end
    cls = cls or MyClass()
    if event == "UPDATE_SHAPESHIFT_FORM" then
        return cls == "DRUID" and (H.SpecOn("DRUID") or (ns.db ~= nil and ns.db.clearcastOoc == true))
    end
    if H.SpecOn(cls) then return true end
    if event == "UNIT_SPELLCAST_SUCCEEDED" or event == "SPELL_UPDATE_COOLDOWN" then
        return st.vigilUntil ~= nil or st.riptideUntil ~= nil or st.vigilShock ~= nil
    end
    return false
end

function m.OnEvent(_, event, a1, a2, a3, a4)
    -- Hiding the tile neither pauses a spell nor protects Vigil from
    -- consumption. Keep only the cast deadlines, refund and death events.
    local display = ns.ClassDisplaysOn()
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not (Plain(a1) and a1 == "player" and Num(a3)) then return end
        local cls = MyClass()
        local id = a3
        if cls == "PALADIN" then
            if not (H.SpecOn("PALADIN") or st.vigilUntil or st.vigilShock) then return end
            local now = ns.Now()
            if S.Is("lightsVigil", id) then
                st.vigilUntil = now + C.VIGIL_DUR
                st.vigilShock = nil
                Say("vigil", "staged")
                if display and S.inCombat then Update(now) end
                return
            end
            if S.Is("holyShock", id) then
                S.Cast("holyShock")
                if display then Sweeps() end
                if st.vigilUntil and st.vigilUntil > now then
                    st.vigilShock = { at = now, id = id, last = nil, sawRefund = false }
                    ns.After(0.20, function() ResolveVigilShock(ns.Now(), true) end)
                end
            end
        elseif cls == "SHAMAN" then
            if not (H.SpecOn("SHAMAN") or st.riptideUntil) then return end
            if S.Is("riptide", id) then
                local now = ns.Now()
                st.riptideUntil = now + C.RIPTIDE_DUR
                S.Cast("riptide")
                if not display then return end
                Sweeps()
                if S.inCombat then Update(now) end
                return
            end
            if display and S.Is("manaTideTotem", id) then S.Cast("manaTideTotem"); Sweeps() end
        elseif cls == "DRUID" then
            if not (display and H.SpecOn("DRUID")) then return end
            if S.Is("wildGrowth", id) then S.Cast("wildGrowth"); Sweeps()
            elseif S.Is("swiftmend", id) then S.Cast("swiftmend"); Sweeps()
            elseif S.Is("innervate", id) then S.Cast("innervate"); Sweeps() end
        elseif cls == "PRIEST" then
            if not (display and H.SpecOn("PRIEST")) then return end
            if S.Is("prayerOfMending", id) then S.Cast("prayerOfMending"); Sweeps()
            elseif S.Is("penance", id) then S.Cast("penance"); Sweeps()
            elseif S.Is("innerFocus", id) then S.Cast("innerFocus"); Sweeps()
            elseif S.Is("powerInfusion", id) then S.Cast("powerInfusion"); Sweeps() end
        end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        if display and H.SpecOn() then
            S.CooldownEvent(a1, a2, a3, a4)
            Sweeps()
        end
        if st.vigilShock then ResolveVigilShock(ns.Now(), false, a1, a2, a4) end
    elseif display and event == "UPDATE_SHAPESHIFT_FORM" then
        if MyClass() == "DRUID" and (S.inCombat or Db().clearcastOoc == true) then Update(ns.Now()) end
    elseif event == "PLAYER_DEAD" then
        st.vigilUntil, st.vigilShock = nil, nil
        st.riptideUntil = nil
        if display and S.inCombat then Update(ns.Now()) end
    elseif display and event == "PLAYER_ENTERING_WORLD" then
        Drive(S.inCombat)
        local t, spec = CurrentTile()
        if t and spec then SyncIcons(t, spec.key) end
        Update(ns.Now())
    end
end

function m.OnCombat(_, entering)
    local now = ns.Now()
    Drive(entering)
    if entering then
        Update(now)
        return
    end
    local spec = MySpec()
    local t = spec and tiles[spec.key]
    if t then
        if t.procPending then
            local cfg = SPEC_CFG[spec.key]
            if cfg and cfg.procGroup then AttachProc(t, cfg) end
        end
        if spec.key == "healDruid" then
            if oocCc.pending then oocCc.Attach(t.parent) end
            oocCc.SyncScale()
        end
    end
    Update(now)
end

function m.OnOOCSync()
    if S.inCombat or not S.Active(m) then return end
    local spec = MySpec()
    local t = spec and tiles[spec.key]
    if t then
        if t.procPending then
            local cfg = SPEC_CFG[spec.key]
            if cfg and cfg.procGroup then AttachProc(t, cfg) end
        end
        if spec.key == "healDruid" then
            if oocCc.pending then oocCc.Attach(t.parent) end
            oocCc.SyncScale()
        end
    end
    Update(ns.Now())
end

function m.OnProfile()
    if not S.Active(m) then return end
    local t, spec = CurrentTile()
    if t and spec then
        if t.procPending then
            local cfg = SPEC_CFG[spec.key]
            if cfg and cfg.procGroup then AttachProc(t, cfg) end
        end
        if spec.key == "healDruid" then
            if oocCc.pending then oocCc.Attach(t.parent) end
            oocCc.SyncScale()
        end
        SyncIcons(t, spec.key)
    end
    Update(ns.Now())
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
local function Box(t, why)
    if not t then return "-" end
    if t.procBuilt then return "built" end
    if t.procFailed then return "failed:" .. tostring(why):sub(1, 24) end
    if t.procPending then return "pending" end
    return "none"
end
local function Coord(v) return type(v) == "number" and ("%.0f"):format(v) or "-" end

local function SpellWord(key)
    if S.Knows(key) ~= true then return "unk" end
    local r = S.Ready(key)
    local u, noPower = S.Usable(key)
    if r == "cooling" then return "cd" end
    if u == false then return noPower and "oom" or "no" end
    return r == "ready" and "ok" or "?"
end

function m.Check(_, add)
    local spec = MySpec()
    if not spec then add("spec=none"); return end
    local db = Db()
    local key = spec.key
    local on, why = SpecState(spec, true)
    local tlist = {}
    for _, tk in ipairs(spec.talents) do tlist[#tlist + 1] = tk .. "=" .. TF(S.Talent(tk)) end
    add("spec=" .. key .. " " .. table.concat(tlist, " "))
    add("tile=" .. tostring(db[spec.switch]) .. "/" .. (on == true and "on" or (on == false and "off" or "?"))
        .. (why and (" why=" .. why) or ""))
    local t = tiles[key]
    local a = anchors[key]
    if not t then
        local whyNot = not on and "tileOff" or (not S.Kit() and "noKit") or (S.Locked() and "fight") or "notBuilt"
        add("built=F why=" .. whyNot)
    else
        add(("built=T vis=%s fight=%s plaque=%s/%s"):format(Vis(t.frame), TF(st.shown), tostring(t.word or "-"), tostring(t.kind or "-")))
        -- The window's time in its field (its foot line's signal) and the proc's highlight in the game's face.
        local timed = rawget(t.left, "hasTimer") and t.left or (rawget(t.right, "hasTimer") and t.right or nil)
        local shown = timed and rawget(timed, "hpTime")
        add(("look time=%s run=%s glowL=%s glowR=%s gateGlow=%d"):format(
            shown and shown:IsShown() and (rawget(shown, "text") or shown:GetText() or "") or "-", tostring(timed and rawget(timed, "timerTone") or "-"),
            tostring(t.glowL or "none"), tostring(t.glowR or "none"), t.gateGlows and #t.gateGlows or 0))
        add(("anchor=%s,%s w=%s"):format(Coord(db[a.key .. "X"]), Coord(db[a.key .. "Y"]), Coord(t.width))
            .. (a.pending and " pending" or ""))
    end
    if on == true then
        add(("state=%s why=%s"):format(tostring(st.state), tostring(st.why or "-")))
        if key == "healPaladin" then
            local left = st.vigilUntil and math.max(0, st.vigilUntil - ns.Now()) or 0
            add(("vigil=%.1fs hs=%s lv=%s pend=%s proc=%s"):format(left, SpellWord("holyShock"),
                TF(S.Knows("lightsVigil")), TF(st.vigilShock ~= nil), Box(t, st.procWhy)))
            add(("procTimer=%s%s"):format(TF(st.procTime), TF(st.procBar)))
        elseif key == "healShaman" then
            local left = st.riptideUntil and math.max(0, st.riptideUntil - ns.Now()) or 0
            add(("riptide=%.1fs(%s) mt=%s mana=%s"):format(left, SpellWord("riptide"),
                SpellWord("manaTideTotem"), tostring(st.manaWhy)))
        elseif key == "healDruid" then
            add(("feral=%s inn=%s oom=%s proc=%s mana=%s"):format(TF(InFeralForm()), SpellWord("innervate"),
                TF(S.Talent("omenOfClarity")), Box(t, st.procWhy), tostring(st.manaWhy)))
            add(("ccTimer=%s%s oocCc=%s/%s"):format(TF(st.procTime), TF(st.procBar), oocCc.Status(), tostring(oocCc.arm or "idle")))
        elseif key == "healPriest" then
            add(("if=%s/%s pi=%s/%s sf=%s mana=%s"):format(TF(S.Talent("innerFocus")), SpellWord("innerFocus"),
                TF(S.Talent("powerInfusion")), SpellWord("powerInfusion"), TF(S.Talent("shadowform")), tostring(st.manaWhy)))
            add(("piProc=%s piTimer=%s%s"):format(Box(t, st.procWhy), TF(st.procTime), TF(st.procBar)))
        end
    end
    if errors > 0 then add("errors=" .. errors) end
end

-- Supports H.Sample(key, parent) as well as H.Sample(parent) (picks current class).
function H.Sample(key, parent)
    if type(key) ~= "string" then
        parent = key
        local spec = MySpec()
        key = spec and spec.key or "healPaladin"
    end
    local cfg = SPEC_CFG[key]
    if not cfg then return nil end
    local K = S.Kit()
    if not K then return nil end
    local f = CreateFrame("Frame", nil, parent)
    local holder = CreateFrame("Frame", nil, f)
    holder:SetSize(C.W, C.H)
    holder:SetPoint("LEFT", f, "LEFT", 0, 0)
    local t = BuildTile(holder, key, true)
    if not t then return nil end
    local sample = SAMPLES[key]
    local function Refresh()
        t.glowPrevK, t.layKind = nil, nil
        Paint(t, sample)
        f:SetSize(t.width, C.H)
    end
    Refresh()
    f.tile, f.Refresh = t, Refresh
    return f
end

S.Page({
    key = "healPaladin", group = "paladin", name = L.HEAL_PAL_PAGE, module = m, order = 35, icon = S.SPEC_ICON.healPaladin,
    sub = L.HEAL_PAL_PAGE_SUB,
    sample = function(parent) return H.Sample("healPaladin", parent) end,
    build = function(page, kit)
        local Lk = kit.L
        kit.Heading(page, Lk.HEAL_PAL_SEC, 1310911)
        kit.SegmentRow(page, "healPaladin", Lk.HEAL_PAL_OPT, Lk.HEAL_PAL_TIP, 180,
            { { "auto", Lk.HEAL_AUTO }, { "on", Lk.HEAL_ON }, { "off", Lk.HEAL_OFF } })
        kit.PaladinCues(page)
    end,
})

S.Page({
    key = "healShaman", group = "shaman", name = L.HEAL_SHA_PAGE, module = m, order = 44, icon = S.SPEC_ICON.healShaman,
    sub = L.HEAL_SHA_PAGE_SUB, segW = 288,
    sample = function(parent) return H.Sample("healShaman", parent) end,
    build = function(page, kit)
        local Lk = kit.L
        kit.Heading(page, Lk.HEAL_SHA_SEC, 408521)
        kit.SegmentRow(page, "healShaman", Lk.HEAL_SHA_OPT, Lk.HEAL_SHA_TIP, 180,
            { { "auto", Lk.HEAL_AUTO }, { "on", Lk.HEAL_ON }, { "off", Lk.HEAL_OFF } })
        kit.SliderRow(page, "healShamanMana", Lk.HEAL_SHA_MANA, Lk.HEAL_SHA_MANA_TIP, 0.20, 0.75, 0.05, kit.Percent, true)
        -- Totems, weapon and shield: every shaman spec's (Options.lua, SpecKit.ShamanCues).
        if kit.ShamanCues then kit.ShamanCues(page) end
    end,
})

S.Page({
    key = "healDruid", group = "druid", name = L.HEAL_DRU_PAGE, module = m, order = 40, icon = S.SPEC_ICON.healDruid,
    sub = L.HEAL_DRU_PAGE_SUB,
    sample = function(parent) return H.Sample("healDruid", parent) end,
    build = function(page, kit)
        local Lk = kit.L
        kit.Heading(page, Lk.HEAL_DRU_SEC, 408120)
        kit.SegmentRow(page, "healDruid", Lk.HEAL_DRU_OPT, Lk.HEAL_DRU_TIP, 180,
            { { "auto", Lk.HEAL_AUTO }, { "on", Lk.HEAL_ON }, { "off", Lk.HEAL_OFF } })
        kit.SliderRow(page, "healDruidMana", Lk.HEAL_DRU_MANA, Lk.HEAL_DRU_MANA_TIP, 0.15, 0.70, 0.05, kit.Percent, true)
        kit.Needs(kit.ToggleRow(page, "clearcastOoc", Lk.CLEARCAST_OOC, Lk.CLEARCAST_OOC_TIP), "omenOfClarity")
    end,
})

S.Page({
    key = "healPriest", group = "priest", name = L.HEAL_PRI_PAGE, module = m, order = 72, icon = S.SPEC_ICON.healPriest,
    sub = L.HEAL_PRI_PAGE_SUB,
    sample = function(parent) return H.Sample("healPriest", parent) end,
    build = function(page, kit)
        local Lk = kit.L
        kit.Heading(page, Lk.HEAL_PRI_SEC, 401859)
        kit.SegmentRow(page, "healPriest", Lk.HEAL_PRI_OPT, Lk.HEAL_PRI_TIP, 180,
            { { "auto", Lk.HEAL_AUTO }, { "on", Lk.HEAL_ON }, { "off", Lk.HEAL_OFF } })
        kit.SliderRow(page, "healPriestMana", Lk.HEAL_PRI_MANA, Lk.HEAL_PRI_MANA_TIP, 0.25, 0.85, 0.05, kit.Percent, true)
    end,
})

return H
