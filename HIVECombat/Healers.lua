-- Healers.lua: combat tiles for the four healing classes in WoW Forever (Interface 16001).
--
-- One card per spec, its word and its picture the next button; no raid frames and no plain cooldown bar:
--   * Holy Paladin (healPaladin): Light's Vigil (1310911..1311595), a 30-second window (cleared when Holy Shock refunds
--     its cooldown): SHOCK in gold while Holy Shock can be cast, a calm VIGIL while it cools, the window's time in the
--     picture either way. No window: VIGIL in gold with both ready (Holy Shock then takes no cooldown), a calm SHOCK with
--     Holy Shock alone, else WAIT. Beside it Infusion of Light (437063), native
--     HELPFUL|PLAYER: LIGHT with Holy Light's picture.
--   * Resto Shaman (healShaman): the last Riptide's 15 s (408521..1239243, 8 s CD). Chain Heal gains +50% on a
--     primary target with Riptide and leaves the HoT up. Beside it MANA TIDE (16190..1325256, <= 50% mana).
--   * Resto Druid (healDruid): native Clearcasting (16870) FREE, beside it INNERVATE (29166), gated
--     natively via UnitPowerPercent (<= 45% mana). Hidden in Bear, Dire Bear, and Cat Form.
--   * Holy & Disc Priest (healPriest): native PI +20% (Power Infusion on yourself, 10060, 15 s),
--     beside it FOCUS (Inner Focus, 14751), gated natively via UnitPowerPercent (<= 65% mana).
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L

local H = {}
ns.Healers = H

local FORM_FERAL = { [1] = true, [5] = true, [8] = true } -- Cat, Bear, Dire Bear

local C = {
    TICK = 0.1,
    VIGIL_DUR = 30,
    SHOCK_CD = 10,
    RIPTIDE_CD = 8,
    RIPTIDE_DUR = 15,
    TIDE_CD = 300,
    GROWTH_CD = 6,
    SWIFTMEND_CD = 15,
    INNERVATE_CD = 360,
    MENDING_CD = 10,
    PENANCE_CD = 12,
    FOCUS_CD = 180,
    PI_CD = 180,
    SHAMAN_MANA = 0.50,
    DRUID_MANA = 0.45,
    PRIEST_MANA = 0.65,
    W = S.CARD.W,
    H = S.CARD.H,
    HOLY_LIGHT = 635,
}
if not S.RANKS.chainHeal then S.RANKS.chainHeal = { 1064, 10622, 10623 } end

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
        "VIGIL for Light's Vigil, then SHOCK for Holy Shock. Infusion of Light's timer stays beside them.",
        "VIGIL für Wacht des Lichts, dann SHOCK für Heiligen Schock. Lichtinfusion läuft als Timer daneben mit.",
    },
    HEAL_SHA_PAGE = { "Restoration", "Wiederherstellung" },
    HEAL_SHA_SEC = { "Riptide & Mana Tide", "Springflut & Manaflut" },
    HEAL_SHA_NAME = { "Restoration Tile", "Wiederherstellungs-Kachel" },
    HEAL_SHA_OPT = { "Restoration Tile", "Wiederherstellungs-Kachel" },
    HEAL_SHA_TIP = {
        "CH +50% means Chain Heal still hits your Riptide target in time. Low mana puts MANA TIDE in the middle.",
        "CH +50% heißt: Kettenheilung trifft dein Springflut-Ziel noch rechtzeitig. Bei wenig Mana rückt MANA TIDE "
            .. "in die Mitte.",
    },
    HEAL_SHA_MANA = { "Mana Tide below", "Manaflut unter" },
    HEAL_SHA_MANA_TIP = { "", "" },
    HEAL_DRU_PAGE = { "Restoration", "Wiederherstellung" },
    HEAL_DRU_SEC = { "Clearcasting & Innervate", "Freizaubern & Anregen" },
    HEAL_DRU_NAME = { "Restoration Tile", "Wiederherstellungs-Kachel" },
    HEAL_DRU_OPT = { "Restoration Tile", "Wiederherstellungs-Kachel" },
    HEAL_DRU_TIP = {
        "FREE means your next heal is free. If INNERVATE comes up, you can still see how long Clearcasting lasts.",
        "Bei FREE kostet deine nächste Heilung kein Mana. Erscheint INNERVATE, läuft Freizaubern daneben weiter.",
    },
    HEAL_DRU_MANA = { "Innervate below", "Anregen unter" },
    HEAL_DRU_MANA_TIP = { "", "" },
    HEAL_PRI_PAGE = { "Holy & Discipline", "Heilig & Disziplin" },
    HEAL_PRI_SEC = { "Inner Focus & Power Infusion", "Innerer Fokus & Seele der Macht" },
    HEAL_PRI_NAME = { "Healing Tile", "Heil-Kachel" },
    HEAL_PRI_OPT = { "Healing Tile", "Heil-Kachel" },
    HEAL_PRI_TIP = {
        "FOCUS at low mana when Inner Focus is ready. Power Infusion's timer stays beside it.",
        "FOCUS bei wenig Mana, wenn Innerer Fokus bereit ist. Daneben läuft die Restzeit von Seele der Macht.",
    },
    HEAL_PRI_MANA = { "Inner Focus below", "Innerer Fokus unter" },
    HEAL_PRI_MANA_TIP = { "", "" },
})

S.WatchKnown("holyShock", "lightsVigil", "riptide", "chainHeal", "manaTideTotem", "wildGrowth", "swiftmend", "innervate",
    "prayerOfMending", "penance", "innerFocus", "powerInfusion")
S.Watch("holyShock", C.SHOCK_CD)
S.Watch("lightsVigil")   -- its cooldown is the client's to tell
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

local Db, Num, TF = S.Db, S.Num, S.TF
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
-- Whether a card is the player's own: another healer's in the guide is an example.
local function Mine(key)
    local spec = MySpec()
    return spec ~= nil and spec.key == key and SpecOn()
end
-- All that these cards know. A build with nothing of it never gets to see one.
local KNOWS = {
    PRIEST = function() return S.Talent("innerFocus") ~= false or S.Talent("powerInfusion") ~= false end,
    DRUID = function() return S.Talent("omenOfClarity") ~= false or S.Knows("innervate") ~= false end,
    SHAMAN = function() return S.Talent("riptide") ~= false or S.Talent("manaTideTotem") ~= false end,
}
-- The spec whose card stays silent for this player (CLASS_SPEC's key), or nil.
function H.Mute()
    local knows = KNOWS[MyClass()]
    return knows and SpecOn() and not knows() and MySpec().key or nil
end

-- CRITICAL: check ONLY the sub-feature for the player's own class so e.g. a Paladin is never evaluated on Resto Shaman.
function m.State()
    return SpecState(MySpec(), true)
end

local journal = S.Journal(m)
local Say, Fail = journal.Say, journal.Fail
H.said = journal.said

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
local function CapCurve(cap, invert)
    local util = _G.C_CurveUtil
    local step = _G.Enum and _G.Enum.LuaCurveType and _G.Enum.LuaCurveType.Step
    if not (util and type(util.CreateCurve) == "function" and step) then return nil, "no C_CurveUtil" end
    local key = math.floor(cap * 1000 + 0.5) + (invert and 2000 or 0)
    if manaCurves[key] then return manaCurves[key] end
    local ok, cv = pcall(function()
        local c = util.CreateCurve()
        c:SetType(step)
        local low, high = invert and 0 or 1, invert and 1 or 0
        c:AddPoint(0, low)
        c:AddPoint(cap, low)
        c:AddPoint(math.min(1, cap + 0.001), high)
        c:AddPoint(1, high)
        return c
    end)
    if not ok then return nil, "curve refused" end
    manaCurves[key] = cv
    return cv
end

local function ApplyManaGate(t, show, castable, cap)
    if not (t.manaReadyWrap and t.manaCurveWrap) then return end
    local why
    if not (show and castable) then
        why = not show and "hidden" or "cd"
    elseif type(_G.UnitPowerPercent) ~= "function" then
        why = "no UnitPowerPercent"
    else
        -- One central face at a time. Both curves go straight to the addon's own
        -- parents. No branch reads mana, a resulting alpha or an aura button.
        local cv, refused = CapCurve(cap)
        local inverse = CapCurve(cap, true)
        if not (cv and inverse) then
            why = refused or "curve refused"
        else
            local pMana = _G.Enum and _G.Enum.PowerType and _G.Enum.PowerType.Mana or 0
            local ok, val = pcall(_G.UnitPowerPercent, "player", pMana, false, cv)
            local read, other = pcall(_G.UnitPowerPercent, "player", pMana, false, inverse)
            if not (ok and read) then why = "power refused"
            elseif not pcall(t.manaCurveWrap.SetAlpha, t.manaCurveWrap, val)
                or not pcall(t.normal.SetAlpha, t.normal, other) then why = "alphaRefused" end
        end
    end
    if why then t.normal:SetAlpha(1) end
    S.Visible(t.manaReadyWrap, why == nil)
    st.manaWhy = why or "armed"
end

-- ---------------------------------------------------------------------------------------------
-- Native HELPFUL|PLAYER proc/self-buff overlay (Infusion of Light 437063 / Clearcasting 16870 / Power Infusion 10060).
-- ---------------------------------------------------------------------------------------------


-- A native timer takes priority over a cooldown in the same square.
-- Spent spells remain visible on the normal layer until they are ready.
local function Square(t, parent, right)
    local f = S.Field(parent, S.CARD.FIELD)
    S.CardShape(f, nil, S.CARD.ROW and S.CARD.PIC or nil)
    f:SetPoint("BOTTOM", right and t.cue or t.other, "BOTTOM", 0, 0)
    f.join = right and "left" or "right"
    S.Kit().Join(f.hpCell, f, S.CardRoom() < 0 and f.join or nil)
    t.sides[#t.sides + 1] = f
    return f
end

local function Side(t, parent, spell)
    local f = Square(t, parent, true)
    f:SetFrameLevel(parent:GetFrameLevel() + 8)
    S.Picture(f.icon, spell, nil, parent ~= t.manaCurveWrap and parent ~= t.cue)
    S.FieldRun(f, "run")
    S.FieldTime(f)
    return f
end

local function Cooldown(t, parent, right)
    local f = Square(t, parent, right)
    S.Visible(f, false)
    t.cooldowns[#t.cooldowns + 1] = f
    return f
end

local function BindSide(t, button, spell)
    local f = Side(t, button, spell)
    t.buffSide = f
    st.sideTime, st.sideBar = S.BindFieldTimer(button, f)
end

local procRetry = false
local oocCc = S.OocPlaque({
    group = "HealDruidCCOOC", rankKey = "clearcastingBuff", word = "FREE CAST", palette = "swing", level = 12,
    onRetry = function() if H.Update then H.Update(ns.Now()) end end,
})
H.oocCc = oocCc

local function AttachProc(t, cfg)
    if not (cfg and cfg.procGroup) then return end
    if t.procBuilt or t.procFailed then return end
    if S.Locked() or S.AurasClosed() then
        t.procPending = true
        if not S.Locked() and not procRetry then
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
    local ids = {}
    for _, id in ipairs(S.RANKS[cfg.procRank]) do ids[id] = true end
    local function Bind(parent, side)
        local wrap = CreateFrame("Frame", nil, parent)
        wrap:SetSize(S.CARD.W, S.CARD.HEAD)
        S.PlacePlaque(wrap, t.primary)
        wrap:SetFrameLevel(t.parent:GetFrameLevel() + 12)
        wrap:SetAlpha(0)
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetSize(1, 1)
        box:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraGroup(cfg.procGroup .. (side and "Side" or ""), "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                local spell = cfg.procPicture or cfg.procRank
                if side then BindSide(t, b, spell); return end
                local face, okTime, okBar = S.BindTimedPlaque(b, wrap, cfg.procWord, "swing",
                    { over = "picture", picture = spell })
                st.procTime, st.procBar = okTime, okBar
                -- The game locks this aura button in combat. Mutable cooldowns belong on our own cue frames.
                S.GateGlow(t, face, b, t.main, math.max(t.main:GetFrameLevel(), face:GetFrameLevel()) + 3)
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        return wrap, box
    end
    local ok, err = pcall(function()
        if not t.procBox then t.procWrap, t.procBox = Bind(t.normal, false) end
        if not t.sideBox then t.procSide, t.sideBox = Bind(t.manaCurveWrap or t.parent, true) end
    end)
    if not ok then
        t.procFailed, st.procWhy = true, tostring(err):sub(1, 32)
        S.RetryField(t, "proc", function() AttachProc(t, cfg) end)
        return
    end
    t.procBuilt, st.procWhy = true, "built"
end

-- ---------------------------------------------------------------------------------------------
-- One anchor for the card and the independent cue.
-- ---------------------------------------------------------------------------------------------
-- needs: the talent of the buff whose time stands at the card's side.
local SPEC_CFG = {
    healPaladin = { timed = true, needs = "infusionOfLight", procGroup = "HealInfusion", procRank = "infusionOfLightBuff", procWord = "HOLY LIGHT", procPicture = C.HOLY_LIGHT },
    healShaman = { timed = true, needs = "riptide", manaWord = "MANA TIDE", manaSpell = "manaTideTotem" },
    healDruid = {
        needs = "omenOfClarity", procGroup = "HealDruidCC", procRank = "clearcastingBuff", procWord = "FREE CAST",
        manaWord = "INNERVATE", manaSpell = "innervate",
    },
    healPriest = {
        needs = "powerInfusion", procGroup = "HealPriestPI", procRank = "powerInfusion", procWord = "PI +20%",
        manaWord = "INNER FOCUS", manaSpell = "innerFocus",
    },
}

local PAIR = { healDruid = { home = "right" }, healShaman = { home = "right" },
    healPriest = { home = "right" }, healPaladin = {} }

local function ManaCard(t, cfg)
    local ready = CreateFrame("Frame", nil, t.parent)
    ready:SetAllPoints(t.parent)
    ready:SetAlpha(0)
    local curve = CreateFrame("Frame", nil, ready)
    curve:SetSize(C.W, C.H)
    curve:SetPoint("CENTER", t.parent)
    curve:SetAlpha(0)
    local card = { parent = curve }
    S.CardOnly(card, PAIR[t.specKey])
    S.CardSpell(card.main, cfg.manaSpell, false)
    S.Lit(card.main, true)
    local plate = S.Head(curve, S.Kit().PLAQUES.twist, cfg.manaWord)
    plate:SetFrameLevel(curve:GetFrameLevel() + 6)
    card.plate = plate
    card.main.glow(S.GlowKind(), S.GlowColor())
    t.manaReadyWrap, t.manaCurveWrap, t.manaCard = ready, curve, card
    t.manaCD = Cooldown(t, curve)
    if t.specKey == "healPriest" and not S.CARD.ROW then t.piCD = Cooldown(t, curve, true) end
    if cfg.timed then t.hot = Side(t, curve, "riptide") end
end

local function BuildTile(root, key, isSample)
    local K = S.Kit()
    if not K then return nil end
    local cfg = SPEC_CFG[key]
    local normal = CreateFrame("Frame", nil, root)
    normal:SetAllPoints(root)
    local parent = CreateFrame("Frame", nil, normal)
    parent:SetPoint("CENTER", root)
    local card = { parent = parent }
    S.CardOnly(card, PAIR[key])
    if S.CARD.ROW then normal.hpRowCard = card.card end
    local t = { parent = root, primary = parent, main = card.main, card = card.card, specKey = key, isSample = isSample,
        normal = normal, sides = {}, cooldowns = {} }
    t.cue = CreateFrame("Frame", nil, root)
    t.cue:SetSize(S.CARD.ROW and S.CARD.PIC or S.CARD.FIELD, S.CARD.FIELD)
    t.other = S.CARD.ROW and t.cue or CreateFrame("Frame", nil, root)
    if not S.CARD.ROW then t.other:SetSize(S.CARD.FIELD, S.CARD.FIELD) end
    -- The base WAIT tile can disappear while these spells are cooling.
    -- The game owns the proc button above them, never the mutable timer.
    t.mainCD = Cooldown(t, normal)
    if key == "healShaman" and not S.CARD.ROW then t.tideCD = Cooldown(t, normal, true) end
    if key == "healPriest" then
        t.infusionCD = Cooldown(t, normal, true)
        if S.CARD.ROW then
            -- The active PI picture covers its own cooldown until the aura ends.
            t.infusionCD:ClearAllPoints()
            t.infusionCD:SetPoint("BOTTOMRIGHT", t.card, "BOTTOMRIGHT")
        end
    end
    if cfg.timed then S.FieldRun(t.main); S.FieldTime(t.main) end

    S.HeadPlates(t, parent, { "wait", "twist", "swing" })

    if cfg.manaWord then ManaCard(t, cfg) end

    function t.Lay()
        S.CardLay(card)
        t.layKind = card.layKind
        local gap = S.CardRoom()
        t.width = S.CARD.ROW and C.W or C.W + 2 * (S.CARD.FIELD + gap)
        root:SetSize(t.width, C.H)
        t.cue:ClearAllPoints()
        if S.CARD.ROW then
            local at = PAIR[key].home == "right" and "BOTTOMLEFT" or "BOTTOMRIGHT"
            t.cue:SetPoint(at, t.card, at, 0, 0)
        else
            t.cue:SetPoint("BOTTOMLEFT", t.card, "BOTTOMRIGHT", gap, 0)
            t.other:ClearAllPoints()
            t.other:SetPoint("BOTTOMRIGHT", t.card, "BOTTOMLEFT", -gap, 0)
        end
        for _, f in ipairs(t.sides) do K.Join(f.hpCell, f, gap < 0 and f.join or nil) end
        return t.width
    end
    t.Lay()

    if (not isSample) and cfg.procGroup then
        AttachProc(t, cfg)
    end
    return t
end
H.BuildTile = BuildTile

-- A window's time in the middle of the picture and what is left of it as the line at its foot, in the window's signal
-- (tone). The time anew only when its figure changes (UI.TimeText: whole from 10 on, a tenth under it).
local function SetTimer(t, left, dur, tone)
    if left and left > 0 and dur and dur > 0 then
        local key = left >= 10 and math.floor(left) or (math.floor(left * 10 + 1e-6) / 10 + 100)
        if t.timerKey ~= key then S.SetTime(t.main, left); t.timerKey = key end
        S.SetRun(t.main, math.min(1, left / dur), tone or "run")
        t.timerTone = tone or "run"
    elseif t.timerKey then
        S.SetTime(t.main, nil)
        S.SetRun(t.main, nil)
        t.timerKey, t.timerTone = nil, nil
    end
end

-- lit: a sample's, which has no cooldown to ask for; nil in a fight.
local function ShowSpell(f, spell, lit)
    if not f then return end
    local old = rawget(f, "activeSpell")
    if spell and (lit ~= nil or S.Knows(spell) == true) then
        S.CardSpell(f, spell, lit == nil, true)
        if lit == nil then lit = S.Castable(spell) end
        S.Lit(f, lit)
        if not old then S.Visible(f, true) end
        f.activeSpell = spell
    elseif old then
        S.Visible(f, false)
        f.activeSpell, f.hpSpell = nil, nil
    end
end

-- The spec's own spell for a card that waits: the first of the list that is learned.
local function Learned(list, last)
    for i = 1, #list do if S.Has(list[i]) then return list[i] end end
    return last
end
local DRUID_MAIN, PRIEST_MAIN = { "wildGrowth", "swiftmend" }, { "penance", "prayerOfMending", "powerInfusion" }

-- Whether an example has the time of a buff at its side: on the player's own card only where the build has it.
local function SideRuns(t, d) return d.sideTime ~= nil and (not Mine(t.specKey) or S.Has(SPEC_CFG[t.specKey].needs)) end

local function Companions(t, d)
    local key, sample = t.specKey, d.sample
    if sample then
        -- A row has one other end: the running timer goes first there.
        -- On one's own page as one's own build has it.
        local mine, beside = Mine(key), d.beside
        if mine and beside then
            if key == "healDruid" then beside = Learned(DRUID_MAIN) elseif key == "healPriest" then beside = Learned(PRIEST_MAIN)
            elseif not S.Has(beside) and (beside == "lightsVigil" or S.Knows(beside) == false) then beside = nil end
        end
        local tide = d.tide and (not mine or S.Has("manaTideTotem")) and "manaTideTotem"
        ShowSpell(t.mainCD, not (S.CARD.ROW and SideRuns(t, d)) and (beside or S.CARD.ROW and tide), not d.rests)
        ShowSpell(t.tideCD, tide, true)
        ShowSpell(t.infusionCD, nil)
        return
    end
    if key == "healPaladin" then
        local beside = d.spell == "holyShock" and "lightsVigil" or "holyShock"
        if d.state == "WAIT" then beside = S.Ready("holyShock") == "cooling" and "holyShock" end
        ShowSpell(t.mainCD, beside)
    elseif key == "healShaman" then
        local combo = d.spell == "chainHeal"
        local tide = (d.timer or S.Ready("manaTideTotem") == "cooling") and "manaTideTotem"
        ShowSpell(t.mainCD, combo and "riptide" or S.CARD.ROW and tide)
        ShowSpell(t.tideCD, tide)
        ShowSpell(t.manaCD, not d.timer and "riptide")
    else
        local mana = SPEC_CFG[key].manaSpell
        local heal = d.spell ~= mana and d.spell ~= "powerInfusion" and d.spell
        local pi = S.CARD.ROW and key == "healPriest" and S.Knows("powerInfusion") == true
        ShowSpell(t.mainCD, not d.manaCastable and S.Ready(mana) == "cooling" and mana)
        ShowSpell(t.manaCD, pi and "powerInfusion" or heal)
        ShowSpell(t.piCD, "powerInfusion")
        if t.infusionCD then ShowSpell(t.infusionCD, S.Ready("powerInfusion") == "cooling" and "powerInfusion") end
    end
end

local function Paint(t, d)
    S.HeadSay(t, d.state, d.palette, d.spell)
    -- A window's own time stands in the picture instead of the spell's cooldown.
    local window = (d.timer or 0) > 0
    S.CardSpell(t.main, d.spell, false)
    S.Lit(t.main, d.lit == true)
    Companions(t, d)
    -- Idle mana spells must not duplicate the cue, and no dark field should sit behind an absent proc.
    S.Visible(t.primary, d.state ~= "WAIT")
    if t.hot then
        local hot = window and not d.sample
        S.Visible(t.hot, hot)
        S.SetTime(t.hot, hot and d.timer or nil)
        S.SetRun(t.hot, hot and d.timer / d.dur or nil, "run")
    end
    local cfg = SPEC_CFG[t.specKey]
    local running = SideRuns(t, d)
    if running and not t.preview then
        local side = Side(t, t.cue, cfg.procPicture or cfg.procRank or "riptide")
        S.SetTime(side, d.sideTime)
        S.SetRun(side, d.sideTime / 15, "run")
        t.preview = side
    end
    if t.preview then S.Visible(t.preview, running) end
    S.CardRelay(t)
    S.SyncGateGlows(t)
    if S.GlowOn(t, d.glow) and t.manaCard then t.manaCard.main.glow(t.glowKind, t.glowColor) end
    SetTimer(t, d.timer, d.dur, d.tone)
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
anchors.healShaman.module,  anchors.healShaman.enabled  = m, function() return MyClass() == "SHAMAN"  and SpecOn("SHAMAN") and not H.Mute() end
anchors.healDruid.module,   anchors.healDruid.enabled   = m, function() return MyClass() == "DRUID"   and SpecOn("DRUID") and not H.Mute() end
anchors.healPriest.module,  anchors.healPriest.enabled  = m, function() return MyClass() == "PRIEST"  and SpecOn("PRIEST") and not H.Mute() end
-- Nothing stands there until something is due (the status page, Options.lua). A paladin has Holy Shock from the start.
for _, key in ipairs({ "healShaman", "healDruid", "healPriest" }) do anchors[key].waits = function() return true end end
H.anchors = anchors

local tiles = {}
local unlocked = {}

-- Anchor the shared spell cues to the healer tile.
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
    S.Visible(f, false)   -- unseen until it is built: a build that breaks off leaves no black field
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

-- The picture anew with the next look: a spell's can come a moment after login, and another talent has another spell.
local function SyncIcons(t) if t then t.main.hpSpell = nil end end

local function Sweeps()
    local spec = MySpec()
    local t = spec and tiles[spec.key]
    if t then
        S.CardSpell(t.main)
        for _, f in ipairs(t.cooldowns) do
            if rawget(f, "activeSpell") then S.CardSpell(f) end
        end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Per-class combat decisions (strictly dynamic procs, synergy windows & mana gates; zero static CD spam).
-- ---------------------------------------------------------------------------------------------
local dec = {}
local function Set(state, palette, spell, lit, glow, why)
    dec.state, dec.palette, dec.spell, dec.lit, dec.glow, dec.why = state, palette, spell, lit, glow, why
    dec.timer, dec.dur, dec.tone, dec.manaCastable, dec.manaCap = nil, nil, nil, nil, nil
    return dec
end

local function DecidePaladin(now)
    local left = st.vigilUntil and math.max(0, st.vigilUntil - now) or 0
    if left <= 0 then st.vigilUntil = nil end
    -- Holy Shock has 10 s of its own (20930, category 892), also after one on another target: gold only when it can be
    -- pressed (S.Castable). The window runs on calmly until then.
    -- Infusion of Light comes before Holy Shock on the way to 60: the card waits with the spell it is for then.
    local known = S.Knows("holyShock") ~= false
    local ready = known and S.Castable("holyShock")
    local wait = ready and "ready" or not known and "unlearned" or (S.Ready("holyShock") == "ready" and "oom" or "cd")
    if left > 0 then
        if ready then Set("SHOCK", "twist", "holyShock", true, true, "vigil:active")
        else Set("VIGIL", "wait", "lightsVigil", false, false, "vigil:shock " .. wait) end
        dec.timer, dec.dur, dec.tone = left, C.VIGIL_DUR, ready and "now" or "guard"
    elseif ready and S.Has("lightsVigil") and S.Castable("lightsVigil") then
        -- The Holy Shock on it takes no cooldown: Light's Vigil goes first.
        Set("VIGIL", "twist", "lightsVigil", true, true, "vigil:ready")
    else
        Set(ready and "SHOCK" or "WAIT", "wait", known and "holyShock" or C.HOLY_LIGHT, ready, false, "shock:" .. wait)
    end
    return dec
end

local function DecideShaman(now)
    local left = st.riptideUntil and math.max(0, st.riptideUntil - now) or 0
    if left <= 0 then st.riptideUntil = nil end
    if left > 0 then
        -- The bonus is checked on the primary target when Chain Heal lands.
        -- Budget the time of the spell already being cast as well as a new heal.
        local duration = S.CastSeconds("chainHeal")
        local why
        if S.Knows("chainHeal") ~= true then why = "unlearned"
        elseif S.Usable("chainHeal") ~= true then why = "unusable"
        elseif not duration then why = "unknown"
        elseif duration > 0 and S.Moving() then why = "moving"
        elseif left <= S.CastRemaining(now) + duration then why = "late" end
        if why then Set("RIPTIDE", "wait", "riptide", true, false, "riptide:" .. why)
        else Set("CH +50%", "swing", "chainHeal", true, true, "riptide:hot") end
        dec.timer, dec.dur, dec.tone = left, C.RIPTIDE_DUR, "run"
    else
        Set("WAIT", "wait", S.Knows("riptide") == false and "manaTideTotem" or "riptide", false, false, "wait")
    end
    dec.manaCastable = S.Has("manaTideTotem") and S.Castable("manaTideTotem")
    dec.manaCap = tonumber(Db().healShamanMana) or C.SHAMAN_MANA
    return dec
end

local function DecideDruid()
    local ready = S.Knows("innervate") ~= false and S.Castable("innervate")
    Set("WAIT", "wait", Learned(DRUID_MAIN, "innervate"), false, false, ready and "innervate:ready" or "innervate:cd")
    dec.manaCastable, dec.manaCap = ready, tonumber(Db().healDruidMana) or C.DRUID_MANA
    return dec
end

local function DecidePriest()
    local ready = S.Has("innerFocus") and S.Castable("innerFocus")
    Set("WAIT", "wait", Learned(PRIEST_MAIN, "innerFocus"), false, false, ready and "focus:ready" or "wait")
    dec.manaCastable, dec.manaCap = ready, tonumber(Db().healPriestMana) or C.PRIEST_MANA
    return dec
end

-- The previews: each spec in a state of a fight, a window's time and line with it.
local SAMPLES = {
    healPaladin = {
        state = "SHOCK", palette = "twist", spell = "holyShock", lit = true, glow = true,
        timer = 22.4, dur = C.VIGIL_DUR, tone = "now", sideTime = 8, beside = "lightsVigil", rests = true,
    },
    healShaman = { state = "MANA TIDE", palette = "twist", spell = "manaTideTotem", lit = true, glow = true, sideTime = 11 },
    healDruid = { state = "INNERVATE", palette = "twist", spell = "innervate", lit = true, glow = true, sideTime = 12, beside = "wildGrowth" },
    healPriest = { state = "INNER FOCUS", palette = "twist", spell = "innerFocus", lit = true, glow = true, sideTime = 9, beside = "penance" },
}
for _, d in pairs(SAMPLES) do d.sample = true end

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
        if key == "healPaladin" then d = DecidePaladin(now)
        elseif key == "healShaman" then d = DecideShaman(now)
        elseif key == "healDruid" then d = DecideDruid()
        else d = DecidePriest() end
        if d.state ~= st.state or d.why ~= st.why or key ~= st.saidKey then
            st.state, st.why, st.saidKey = d.state, d.why, key
            Say("tile", key .. ":" .. d.state .. " " .. d.why)
        end
        Paint(t, d)
        if t.procWrap then
            -- With Vigil or Shock up, Infusion docks beside it. The other
            -- healers' complementary mana curves select the two parent frames.
            local beside = key == "healPaladin" and d.state ~= "WAIT"
            S.Visible(t.procWrap, not beside)
            S.Visible(t.procSide, key ~= "healPaladin" or beside)
        end
        ApplyManaGate(t, true, d.manaCastable == true, d.manaCap or 0.50)
        S.Visible(t.frame, true)
        SyncDruidOoc(t, key, on, feral)
        return
    end
    if t.procWrap then S.Visible(t.procWrap, false); S.Visible(t.procSide, false) end
    ApplyManaGate(t, false, false, 0.50)
    if unlocked[key] and on then
        Paint(t, S.Example(key, SAMPLES[key]))
        S.Visible(t.frame, true)
    else
        S.Visible(t.frame, false)
        S.CardRelay(t)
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
            if S.CooldownEvent(a1, a2, a3, a4) ~= false then Sweeps() end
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
        if t and spec then SyncIcons(t) end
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
        SyncIcons(t)
    end
    Update(ns.Now())
end

local Vis, Coord = S.Vis, S.Coord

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
        -- The picture's spell, the window's time and line in it, the highlight, the heads the game and the curve show.
        local shown = rawget(t.main, "hpTime")
        add(("look spell=%s lit=%s time=%s run=%s glow=%s"):format(tostring(t.main.hpSpell or "-"), TF(t.main._lit),
            t.timerKey and shown and (rawget(shown, "text") or shown:GetText()) or "-", tostring(t.timerTone or "-"),
            tostring(t.glow or "none")))
        add(("cue=%s proc=%s mana=%s gateGlow=%d"):format(key == "healPaladin" and "light" or "mana",
            S.BuiltWord(t, "proc", st.procWhy), t.manaReadyWrap and "built" or "none",
            t.gateGlows and #t.gateGlows or 0))
        if t.procBuilt then add("sideTimer=" .. TF(st.sideTime) .. " sideBar=" .. TF(st.sideBar)) end
        local function SideKey(f) return f and rawget(f, "activeSpell") or "-" end
        add(("sides=%s/%s mana=%s/%s"):format(SideKey(t.mainCD), SideKey(t.tideCD), SideKey(t.manaCD), SideKey(t.piCD)))
        if t.infusionCD then add("piCooldown=" .. SideKey(t.infusionCD)) end
        add(("anchor=%s,%s w=%s"):format(Coord(db[a.key .. "X"]), Coord(db[a.key .. "Y"]), Coord(t.width))
            .. (a.pending and " pending" or ""))
    end
    if on == true then
        add(("state=%s why=%s"):format(tostring(st.state), tostring(st.why or "-")))
        if key == "healPaladin" then
            local left = st.vigilUntil and math.max(0, st.vigilUntil - ns.Now()) or 0
            add(("vigil=%.1fs hs=%s lv=%s pend=%s proc=%s"):format(left, SpellWord("holyShock"),
                SpellWord("lightsVigil"), TF(st.vigilShock ~= nil), S.BuiltWord(t, "proc", st.procWhy)))
            add(("procTimer=%s%s"):format(TF(st.procTime), TF(st.procBar)))
        elseif key == "healShaman" then
            local left = st.riptideUntil and math.max(0, st.riptideUntil - ns.Now()) or 0
            add(("riptide=%.1fs(%s) mt=%s mana=%s"):format(left, SpellWord("riptide"),
                SpellWord("manaTideTotem"), tostring(st.manaWhy)))
        elseif key == "healDruid" then
            add(("feral=%s inn=%s oom=%s proc=%s mana=%s"):format(TF(InFeralForm()), SpellWord("innervate"),
                TF(S.Talent("omenOfClarity")), S.BuiltWord(t, "proc", st.procWhy), tostring(st.manaWhy)))
            add(("ccTimer=%s%s oocCc=%s/%s"):format(TF(st.procTime), TF(st.procBar), oocCc.Status(), tostring(oocCc.arm or "idle")))
        elseif key == "healPriest" then
            add(("if=%s/%s pi=%s/%s sf=%s mana=%s"):format(TF(S.Talent("innerFocus")), SpellWord("innerFocus"),
                TF(S.Talent("powerInfusion")), SpellWord("powerInfusion"), TF(S.Talent("shadowform")), tostring(st.manaWhy)))
            add(("piProc=%s piTimer=%s%s"):format(S.BuiltWord(t, "proc", st.procWhy), TF(st.procTime), TF(st.procBar)))
        end
    end
    if journal.errors > 0 then add("errors=" .. journal.errors) end
end

-- Supports H.Sample(key, parent) as well as H.Sample(parent) (picks current class).
function H.Sample(key, parent)
    if type(key) ~= "string" then
        parent = key
        local spec = MySpec()
        key = spec and spec.key or "healPaladin"
    end
    if not SPEC_CFG[key] then return nil end
    return S.CardSample(parent, function(holder) return BuildTile(holder, key, true) end,
        function(t, d) Paint(t, d or SAMPLES[key]) end, C.W, C.H, function() return Mine(key) end)
end
-- What stands at the card's sides meanwhile (Companions, Paint): beside: a spell at its left, rests: it is not ready; time: the
-- buff that runs at its right. A buff that is the card's own word stands at no side.
local function Beside(d, beside, rests, time) d.sample, d.beside, d.rests, d.sideTime = true, beside, rests, time; return d end
local function OwnFor(key) return function() return Mine(key) end end
local ownPal, ownSha, ownDru, ownPri = OwnFor("healPaladin"), OwnFor("healShaman"), OwnFor("healDruid"), OwnFor("healPriest")
local BuildPal, BuildSha, BuildDru, BuildPri = S.WordsOf(ownPal), S.WordsOf(ownSha), S.WordsOf(ownDru), S.WordsOf(ownPri)
local function NoVigil() return Mine("healPaladin") and not S.Has("lightsVigil") end
S.Words("healPaladin", {
    Beside({ state = "VIGIL", palette = "twist", spell = "lightsVigil", lit = true, glow = true, when = BuildPal("lightsVigil"),
        "Light's Vigil first.", "Erst Wacht des Lichts." }, "holyShock", false, 8),
    Beside({ usual = true, state = "SHOCK", palette = "twist", spell = "holyShock", lit = true, glow = true, timer = 22.4, dur = C.VIGIL_DUR, tone = "now",
        when = BuildPal("lightsVigil"), "Then Holy Shock while Light's Vigil is running. The number shows how long.",
        "Dann Heiliger Schock, solange Wacht des Lichts läuft. Die Zahl zeigt, wie lange noch." }, "lightsVigil", true, 8),
    Beside({ state = "SHOCK", palette = "wait", spell = "holyShock", lit = true, when = BuildPal("lightsVigil"), "Holy Shock is ready, but Light's Vigil isn't.",
        "Heiliger Schock ist bereit, Wacht des Lichts aber nicht." }, "lightsVigil", true),
    Beside({ state = "SHOCK", palette = "wait", spell = "holyShock", lit = true, when = NoVigil, "Holy Shock is ready.", "Heiliger Schock ist bereit." }),
    Beside({ state = "HOLY LIGHT", palette = "swing", spell = C.HOLY_LIGHT, lit = true, glow = true, timer = 8, dur = 15,
        when = BuildPal("infusionOfLight"), "Infusion of Light is up for your Holy Light.",
        "Lichtinfusion ist bereit für dein Heiliges Licht." }, "holyShock", true),
}, ownPal)
S.Words("healShaman", {
    Beside({ state = "CH +50%", palette = "swing", spell = "chainHeal", lit = true, glow = true, timer = 9, dur = C.RIPTIDE_DUR, tone = "run", tide = true,
        when = BuildSha("riptide"), "Chain Heal still lands on your Riptide target in time.", "Kettenheilung trifft dein Springflut-Ziel noch rechtzeitig." }, "riptide"),
    Beside({ state = "RIPTIDE", palette = "wait", spell = "riptide", lit = true, timer = 1.6, dur = C.RIPTIDE_DUR, tone = "run", tide = true,
        when = BuildSha("riptide"), "Riptide is still running, but Chain Heal would land too late.", "Springflut läuft noch, aber Kettenheilung käme zu spät." }),
    Beside({ usual = true, state = "MANA TIDE", palette = "twist", spell = "manaTideTotem", lit = true, glow = true, when = BuildSha("manaTideTotem"),
        "You're low on mana and Mana Tide is ready.",
        "Dein Mana ist knapp, und Manaflut ist bereit." }, nil, nil, 11),
}, ownSha)
S.Words("healDruid", {
    Beside({ state = "FREE CAST", palette = "swing", spell = "clearcastingBuff", lit = true, glow = true, timer = 12, dur = 15,
        when = BuildDru("omenOfClarity"), "Clearcasting. Your next heal costs no mana.",
        "Freizaubern. Deine nächste Heilung kostet kein Mana." }),
    Beside({ usual = true, state = "INNERVATE", palette = "twist", spell = "innervate", lit = true, glow = true, "You're low on mana and Innervate is ready.",
        "Dein Mana ist knapp, und Anregen ist bereit." }, "wildGrowth", false, 12),
}, ownDru)
S.Words("healPriest", {
    Beside({ usual = true, state = "INNER FOCUS", palette = "twist", spell = "innerFocus", lit = true, glow = true, when = BuildPri("innerFocus"),
        "You're low on mana and Inner Focus is ready.",
        "Dein Mana ist knapp, und Innerer Fokus ist bereit." }, "penance", false, 9),
    Beside({ state = "PI +20%", palette = "swing", spell = "powerInfusion", lit = true, glow = true, timer = 9, dur = 15, tone = "run",
        when = BuildPri("powerInfusion"), "Power Infusion is on you. The number shows how long.", "Seele der Macht liegt auf dir. Die Zahl zeigt, wie lange noch." }),
}, ownPri)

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
