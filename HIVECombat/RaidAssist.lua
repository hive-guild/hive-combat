-- RaidAssist.lua: cross-class raid utilities for WoW Forever (Interface 16001):
--   * Raid mana chip (Evocation / Mana Gem for Mage, Innervate for Druid,
--     Mana Tide Totem for Shaman): shows only in combat when a recovery cooldown is ready AND
--     mana is at or below threshold, driven natively by UnitPowerPercent step curve (no secret reads).
--   * Hosts the ALL CLASSES -> Raid assist options page (including the nameplate execute signets
--     owned by Plates.lua). No overlap with HIVE Guild Tools (pre-pull player buffs).
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L

local R = {}
ns.RaidAssist = R

local C = {
    TICK = 0.5,
    -- The chip is the notice (UI.Notice) in sky ("guard": a resource), as wide as Combat Guard's pills
    -- under it (one column).
    MANA_W = 156,
    MANA_H = (ns.UI and ns.UI.NOTICE and ns.UI.NOTICE.H) or 24,
    MANA_TONE = "guard",
    EXEC_W = 62,
    GEMS = { 8008, 8007, 5513, 5514 }, -- Mana Ruby, Citrine, Jade, Agate
}

S.Text({
    DP_SCHOOL_PICK = { "School: %s", "Schule: %s" },
    RAID_SEC_MANA = { "Mana Cooldowns", "Mana-Cooldowns" },
    RAID_MANA = { "Mana Cooldown", "Mana-Cooldown" },
    RAID_MANA_HINT = { "", "" },
    RAID_MANA_TIP = {
        "In combat, when you're low and Evocation, Mana Gem, Innervate or Mana Tide is ready.",
        "Im Kampf, wenn du wenig Mana hast und Hervorrufung, Manaedelstein, Anregen oder Manaflut bereit ist.",
    },
    RAID_MANA_AT = { "Mana below", "Mana unter" },
    RAID_MANA_AT_TIP = { "", "" },
    RAID_MANA_ANCHOR = { "Mana Cooldown", "Mana-Cooldown" },
    RAID_SEC_EXEC = { "Nameplates", "Namensplaketten" },
})

S.WatchKnown("evocation", "innervate", "manaTideTotem")
S.Watch("evocation", 480)
S.Watch("innervate", 360)
S.Watch("manaTideTotem", 300)

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    UNIT_POWER_FREQUENT = true,
    SPELL_UPDATE_COOLDOWN = true,
    UNIT_SPELLCAST_SUCCEEDED = true,
    BAG_UPDATE_DELAYED = true,
}

local m = S.Module({
    key = "raidAssist",
    classes = nil,
    defaults = {
        raidMana = true,
        raidManaAt = 0.35,
    },
    events = EVENTS,
    WantsEvent = function(_, event, class)
        if not ns.ClassDisplaysOn() then return false end
        if event == "BAG_UPDATE_DELAYED" then return class == "MAGE" end
        if event == "UNIT_POWER_FREQUENT" or event == "SPELL_UPDATE_COOLDOWN" or event == "UNIT_SPELLCAST_SUCCEEDED" then
            return class == "MAGE" or class == "DRUID" or class == "SHAMAN"
        end
        return true
    end,
})
R.module = m
S.Want(EVENTS)

local MANA_CLASSES = { MAGE = true, DRUID = true, SHAMAN = true }

local function Db() return ns.db or {} end
local function Class() return S.class or (ns.PlayerClass and ns.PlayerClass()) or nil end
---@secret-guard v accessible
local function Num(v) return Plain(v) and type(v) == "number" end
local function TF(v) return v == true and "T" or (v == false and "F" or "?") end

local function ManaClassSupported(class)
    return MANA_CLASSES[class or Class() or ""] == true
end
local function ExecClassSupported(class)
    local p = ns.Plates
    return p ~= nil and type(p.ExecSupported) == "function" and p.ExecSupported(class or Class()) == true
end

-- Bags only: never count bank, reagent bank, or warband/account bank.
local function ItemCount(id)
    local fn = (_G.C_Item and _G.C_Item.GetItemCount) or _G.GetItemCount
    if type(fn) ~= "function" then return nil end
    local ok, n = pcall(fn, id, false, false, false, false)
    if ok and Num(n) then return n end
    return nil
end

local function ManaSuppressedBySpec(class)
    if class == "DRUID" then
        return ns.Healers ~= nil and ns.Healers.SpecOn ~= nil and ns.Healers.SpecOn("DRUID") == true
    elseif class == "SHAMAN" then
        return (ns.Elemental ~= nil and ns.Elemental.TileOn ~= nil and ns.Elemental.TileOn() == true and Db().eleManaTide ~= false)
            or (ns.Healers ~= nil and ns.Healers.SpecOn ~= nil and ns.Healers.SpecOn("SHAMAN") == true)
    end
    return false
end

local function ManaProfile()
    local class = Class()
    if not ManaClassSupported(class) then return false end
    if Db().raidMana == false or not ns.ClassDisplaysOn() then return false end
    if ManaSuppressedBySpec(class) then return false end
    if class == "MAGE" then
        if S.Knows("evocation") == true then return true end
        for _, id in ipairs(C.GEMS) do
            local n = ItemCount(id)
            if n and n > 0 then return true end
        end
        return false
    elseif class == "DRUID" then
        return S.Knows("innervate") == true
    elseif class == "SHAMAN" then
        return S.Has("manaTideTotem")
    end
    return false
end
R.ManaProfile = ManaProfile

-- Whether the mana cue can ever show for this class, spec and talents (ignoring the raidMana switch and what is
-- carried or ready right now): read by the tour (Intro.lua) to offer its row only where it means something.
function R.ManaWanted()
    local class = Class()
    if not ManaClassSupported(class) or ManaSuppressedBySpec(class) then return false end
    if class == "DRUID" then return S.Knows("innervate") ~= false end
    if class == "SHAMAN" then return S.Has("manaTideTotem") == true end
    return true
end

local st = {
    manaWhy = "ooc",
    manaCue = nil,
}
R.state = st

local said = {}
local function Say(slot, what)
    if said[slot] == what then return end
    said[slot] = what
    S.Note(m, slot .. " " .. tostring(what))
end

-- ---------------------------------------------------------------------------------------------
-- Dynamic Raid Mana Economy Chip (native UnitPowerPercent step curve).
-- ---------------------------------------------------------------------------------------------
local mana = {
    unlocked = false,
    curve = nil,
    curveAt = nil,
}
R.mana = mana

-- In the warnings' column right of the main tile, over Combat Guard (4 between),
-- its left edge with the warnings' (265 = 343 - 78): nothing of HIVE's under y -207, where the player frame and the
-- action bars are.
local manaAnchor = S.Anchor("raidMana", L.RAID_MANA_ANCHOR, 343, -39, C.MANA_W, C.MANA_H)
manaAnchor.module = m
manaAnchor.scaleKey = "warningScale"
manaAnchor.free = true
manaAnchor.enabled = function() return ManaProfile() end
R.manaAnchor = manaAnchor

local function ManaThreshold()
    local v = tonumber(Db().raidManaAt) or 0.35
    if v < 0.10 then v = 0.10 elseif v > 0.80 then v = 0.80 end
    return v
end

local function ManaCurve(at)
    local util = _G.C_CurveUtil
    local step = _G.Enum and _G.Enum.LuaCurveType and _G.Enum.LuaCurveType.Step
    if not (util and type(util.CreateCurve) == "function" and step) then return nil, "no C_CurveUtil" end
    if mana.curve and mana.curveAt == at and mana.curveUtil == util then return mana.curve end
    local ok, cv = pcall(function()
        local c = util.CreateCurve()
        c:SetType(step)
        c:AddPoint(0, 1)
        c:AddPoint(at, 1)
        c:AddPoint(math.min(1, at + 0.001), 0)
        c:AddPoint(1, 0)
        return c
    end)
    if not ok or not cv then return nil, "curve refused" end
    mana.curve, mana.curveAt, mana.curveUtil = cv, at, util
    return cv
end

local function ItemCooldownReady(id)
    local fn = (_G.C_Container and _G.C_Container.GetItemCooldown)
        or (_G.C_Item and _G.C_Item.GetItemCooldown)
        or _G.GetItemCooldown
    if type(fn) ~= "function" then return nil end
    local ok, start, dur, enable = pcall(fn, id)
    if not ok then return nil end
    if not (Plain(start) and Plain(dur) and Plain(enable)) then return nil end
    if enable == 0 or enable == false then return false end
    if type(start) ~= "number" or type(dur) ~= "number" then return nil end
    if start == 0 or dur == 0 or dur <= 1.5 then return true end
    return (start + dur) <= ns.Now()
end

local function ItemIcon(id)
    local fn = _G.C_Item and _G.C_Item.GetItemIconByID
    if type(fn) == "function" then
        local ok, tex = pcall(fn, id)
        if ok and tex ~= nil and Plain(tex) then return tex end
    end
    return S.SpellTexture("evocation")
end

local CUE_GEM = { word = "MANA GEM", key = "manaGem", why = "armed:manaGem" }
local CUE_EVO = { word = "EVOCATION", key = "evocation", why = "armed:evocation" }
local CUE_INN = { word = "INNERVATE", key = "innervate", why = "armed:innervate" }
local CUE_TIDE = { word = "MANA TIDE", key = "manaTideTotem", why = "armed:manaTideTotem" }

-- Returns { word, icon, key, why } when a real mana-recovery cooldown is ready, else nil and short reason.
local function PickManaCue()
    st.gemCooling = false
    local class = Class()
    if class == "MAGE" then
        local hasGem, gemCdUnknown = false, false
        for _, id in ipairs(C.GEMS) do
            local count = ItemCount(id)
            if count and count > 0 then
                hasGem = true
                local ready = ItemCooldownReady(id)
                if ready == true then
                    CUE_GEM.icon = ItemIcon(id)
                    return CUE_GEM
                elseif ready == nil then
                    gemCdUnknown = true
                end
                st.gemCooling = true
                break
            end
        end
        if S.Knows("evocation") == true and S.Castable("evocation") then
            CUE_EVO.icon = S.SpellTexture("evocation")
            return CUE_EVO
        end
        if not hasGem and S.Knows("evocation") ~= true then return nil, "noSpell" end
        return nil, gemCdUnknown and "gemCd?" or "cd"
    elseif class == "DRUID" then
        if ManaSuppressedBySpec(class) then return nil, "specTile" end
        if S.Knows("innervate") ~= true then return nil, "noSpell" end
        if S.Castable("innervate") then
            CUE_INN.icon = S.SpellTexture("innervate")
            return CUE_INN
        end
        return nil, "cd"
    elseif class == "SHAMAN" then
        if ManaSuppressedBySpec(class) then return nil, "specTile" end
        if not S.Has("manaTideTotem") then return nil, "noTalent" end
        if S.Castable("manaTideTotem") then
            CUE_TIDE.icon = S.SpellTexture("manaTideTotem")
            return CUE_TIDE
        end
        return nil, "cd"
    end
    return nil, "class"
end
R.PickManaCue = PickManaCue

-- The chip's face: the kit's notice filling its parent. Its alpha is the game's (the gate's curve), so it neither pops
-- nor pulses: nothing here learns when it comes.
local function BuildManaFace(parent)
    local n = ns.UI.Notice(parent, { pop = false })
    n:SetAllPoints(parent)
    n:SetNotice("EVOCATION", nil, C.MANA_TONE, nil)
    return n, n.iconBox, n.icon, n.text
end

local function ManaUsesStack()
    if mana.unlocked then return false end
    local db = Db()
    local dx, dy = db.raidManaX, db.raidManaY
    return (dx == nil or dx == manaAnchor.x) and (dy == nil or dy == manaAnchor.y)
end

local function PlaceManaGate()
    if not (mana.frame and mana.gate) then return end
    if S.Locked() then mana.pendingPlace = true; return end
    mana.pendingPlace = false
    mana.gate:ClearAllPoints()
    if ManaUsesStack() and S.WarnStackTop then
        if S.PlaceWarnStack then S.PlaceWarnStack() end
        local top = S.WarnStackTop()
        if top then
            mana.gate:SetSize(mana.w or C.MANA_W, C.MANA_H)
            mana.gate:SetPoint("BOTTOMLEFT", top, "TOPLEFT", 0, (S.HINT and S.HINT.GAP) or 4)
            mana.stacked = true
            return
        end
    end
    mana.stacked = false
    mana.gate:SetAllPoints(mana.frame)
end
R.PlaceManaGate = PlaceManaGate

local function EnsureManaFrame()
    if mana.frame then return mana.frame end
    local f = S.AnchorFrame(manaAnchor)
    f:SetFrameStrata("MEDIUM")
    local gate = CreateFrame("Frame", nil, f, "DisableUntrustedLayoutScriptsTemplate")
    gate:SetAllPoints(f)
    gate:SetAlpha(0)
    local notice, iconBox, icon, text = BuildManaFace(gate)
    f:Hide()
    mana.frame, mana.gate, mana.notice, mana.iconBox, mana.icon, mana.text = f, gate, notice, iconBox, icon, text
    PlaceManaGate()
    return f
end

local function PaintManaChip(word, iconTex)
    -- Only the face is stable between power events. The native mana gate updates on every reading.
    if mana.faceWord == word and mana.faceIcon == iconTex then return end
    local w = mana.notice:SetNotice(word, nil, C.MANA_TONE, iconTex)
    if type(w) == "number" and w > 0 then
        mana.w = w
        if mana.stacked and mana.gate then pcall(mana.gate.SetSize, mana.gate, w, C.MANA_H) end
        if mana.frame and not S.Locked() then
            mana.frame:SetSize(w, C.MANA_H)
            manaAnchor.w = w
        end
    end
    mana.faceWord, mana.faceIcon = word, iconTex
end

local function HideMana(why)
    if mana.frame and mana.frame:IsShown() then
        mana.gate:SetAlpha(0)
        mana.frame:Hide()
    end
    st.manaWhy, st.manaCue = why, nil
end

local function SampleManaForClass(class)
    if class == "DRUID" then return "INNERVATE", S.SpellTexture("innervate") end
    if class == "SHAMAN" then return "MANA TIDE", S.SpellTexture("manaTideTotem") end
    return "EVOCATION", S.SpellTexture("evocation")
end

local function UpdateMana(powerOnly)
    -- The chip is the kit's notice (UI.Notice). UI.lua can be missing after an update without a restart of the game:
    -- no chip until then, its reason in /hc check.
    if not (ns.UI and ns.UI.Notice) then
        HideMana("no UI.lua (restart)")
        st.cachedCue = nil
        return
    end
    if mana.unlocked and ManaProfile() then
        EnsureManaFrame()
        local word, tex = SampleManaForClass(Class())
        PaintManaChip(word, tex)
        mana.gate:SetAlpha(1)
        mana.frame:Show()
        st.manaWhy, st.manaCue = "unlocked", word
        st.cachedCue = nil
        return
    end
    local cue, cueWhy
    if powerOnly and S.inCombat and st.cachedCue ~= nil then
        if st.cachedCue == false then return end
        cue = st.cachedCue
    else
        if not (S.inCombat and ManaProfile()) then
            HideMana(S.inCombat and "off" or "ooc")
            st.cachedCue = S.inCombat and false or nil
            return
        end
        cue, cueWhy = PickManaCue()
        if not cue then
            HideMana(cueWhy or "cd")
            Say("mana", st.manaWhy)
            st.cachedCue = false
            return
        end
        st.cachedCue = cue
    end
    local get = _G.UnitPowerPercent
    local cv, cvWhy = ManaCurve(ManaThreshold())
    if type(get) ~= "function" then cvWhy = "no UnitPowerPercent" end
    if cvWhy then
        HideMana(cvWhy)
        Say("mana", cvWhy)
        return
    end
    local pMana = (_G.Enum and _G.Enum.PowerType and _G.Enum.PowerType.Mana) or 0
    local ok, val = pcall(get, "player", pMana, false, cv)
    if not ok then
        HideMana("power refused")
        Say("mana", st.manaWhy)
        return
    end
    if Plain(val) and type(val) ~= "number" then
        HideMana("power nil")
        Say("mana", st.manaWhy)
        return
    end
    EnsureManaFrame()
    PaintManaChip(cue.word, cue.icon)
    local okSet = pcall(mana.gate.SetAlpha, mana.gate, val)
    if not okSet then
        HideMana("alpha refused")
        Say("mana", st.manaWhy)
        return
    end
    if not mana.frame:IsShown() then mana.frame:Show() end
    st.manaWhy, st.manaCue = cue.why or ("armed:" .. cue.key), cue.word
    Say("mana", st.manaWhy)
end
R.UpdateMana = UpdateMana

manaAnchor.OnUnlock = function(on)
    mana.unlocked = on == true
    UpdateMana()
    PlaceManaGate()
end

manaAnchor.OnMove = function()
    PlaceManaGate()
end
if S.OnHintAnchorMove then S.OnHintAnchorMove(PlaceManaGate) end

function R.RefreshFonts()
    if mana.text then ns.SetFont(mana.text, ns.UI.NOTICE.WORD, "") end
end

-- ---------------------------------------------------------------------------------------------
-- Combat driver (light 0.5 s tick while in combat and Mana chip is active).
-- ---------------------------------------------------------------------------------------------
local driver = CreateFrame("Frame")
driver:Hide()
local acc = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (tonumber(elapsed) or 0)
    if acc < C.TICK then return end
    acc = 0
    if not S.inCombat then driver:Hide(); return end
    local on = ManaProfile()
    UpdateMana()
    if not on or (st.cachedCue ~= false and not st.gemCooling) then driver:Hide() end
end)
R.driver = driver

local function SyncDriver()
    -- Poll while in combat when waiting on any mana cooldown, or when a Mage holds a cooling Mana Gem
    -- while Evocation is ready so the chip switches back from EVOCATION to MANA GEM once the gem comes off CD.
    if S.inCombat and ManaProfile() and (st.cachedCue == false or st.gemCooling) then
        acc = 0
        driver:Show()
    else
        driver:Hide()
    end
end

-- ---------------------------------------------------------------------------------------------
-- Lifecycle & Events.
-- ---------------------------------------------------------------------------------------------
function m.OnEvent(_, event, a1, a2, a3, a4)
    if event == "UNIT_POWER_FREQUENT" then
        if not (S.inCombat or mana.unlocked) then return end
        if Plain(a2) and type(a2) == "string" and a2 ~= "MANA" then return end
        if Plain(a1) and a1 == "player" and ManaClassSupported() then UpdateMana(true) end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        if S.inCombat and ManaProfile() then
            S.CooldownEvent(a1, a2, a3, a4)
            if (not Plain(a1)) or a1 == nil or type(a1) ~= "number" or st.cachedCue == false or st.gemCooling
                or S.Is("evocation", a1) or S.Is("innervate", a1) or S.Is("manaTideTotem", a1) then
                UpdateMana()
                SyncDriver()
            end
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not (Plain(a1) and a1 == "player" and Plain(a3) and type(a3) == "number") then return end
        local class = Class()
        if class == "MAGE" and S.Is("evocation", a3) then S.Cast("evocation"); UpdateMana(); SyncDriver()
        elseif class == "DRUID" and S.Is("innervate", a3) then S.Cast("innervate"); UpdateMana(); SyncDriver()
        elseif class == "SHAMAN" and S.Is("manaTideTotem", a3) then S.Cast("manaTideTotem"); UpdateMana(); SyncDriver() end
    elseif event == "BAG_UPDATE_DELAYED" then
        if Class() == "MAGE" and (S.inCombat or mana.unlocked) then UpdateMana(); SyncDriver() end
    elseif event == "PLAYER_ENTERING_WORLD" then
        if not S.Locked() and ManaProfile() and ns.UI and ns.UI.Notice then EnsureManaFrame() end
        PlaceManaGate()
        UpdateMana()
        SyncDriver()
    end
end

function m.OnCombat(_, entering)
    if not entering then
        said = {}
        SyncDriver()
        if mana.pendingPlace then PlaceManaGate() end
        UpdateMana()
        return
    end
    UpdateMana()
    SyncDriver()
end

function m.OnProfile()
    if not S.Locked() and ManaProfile() and ns.UI and ns.UI.Notice then EnsureManaFrame() end
    PlaceManaGate()
    UpdateMana()
    SyncDriver()
end

function m.OnOptionCombat()
    UpdateMana()
    SyncDriver()
end

-- Consistent with S.FEATURES.raidAssist ({ "mana", "raidMana" }).
function m.State()
    local class = Class()
    local manaClass = ManaClassSupported(class)
    if ManaProfile() then return true, nil end
    if manaClass then
        if not ns.ClassDisplaysOn() then return false, ns.WarningsOnly() and "warningsOnly" or "option:classDisplays" end
        if Db().raidMana == false then return false, "option:raidMana" end
        if ManaSuppressedBySpec(class) then return false, "specTile" end
        if class == "SHAMAN" and not S.Has("manaTideTotem") then return false, "noTalent:manaTideTotem" end
        return false, "noSpell"
    end
    return false, "class"
end

function m.Check(_, add)
    local class = Class()
    local manaOn = ManaProfile()
    add("mana=" .. (manaOn and ("on(" .. math.floor(ManaThreshold() * 100 + 0.5) .. "%)") or "off")
        .. " st=" .. tostring(st.manaWhy or "-"))
    if ManaClassSupported(class) then
        local sp
        if class == "MAGE" then
            local gemWord = "none"
            for _, id in ipairs(C.GEMS) do
                local n = ItemCount(id)
                if n and n > 0 then
                    local ready = ItemCooldownReady(id)
                    gemWord = tostring(id) .. ":" .. (ready == true and "ready" or (ready == false and "cd" or "?"))
                    break
                end
            end
            sp = "evo=" .. TF(S.Knows("evocation")) .. "/" .. tostring(S.Ready("evocation") or "?") .. " gem=" .. gemWord
        elseif class == "DRUID" then
            sp = "inn=" .. TF(S.Knows("innervate")) .. "/" .. tostring(S.Ready("innervate") or "?")
                .. " ds=" .. TF(S.Has("dreamstate"))
        else
            sp = "tide=" .. TF(S.Has("manaTideTotem")) .. "/" .. tostring(S.Ready("manaTideTotem") or "?")
        end
        add(sp .. (st.manaCue and (" cue=" .. st.manaCue) or ""))
    end
end

-- ---------------------------------------------------------------------------------------------
-- Class resources and Execute marks share this class tab. The pull timeline,
-- item timers and damage cards have their own destinations and previews.
function R.Sample(parent)
    local K = S.Kit()
    local p = ns.Plates
    local initSz = (p and p.SignetSize and p.SignetSize()) or 26
    local f = CreateFrame("Frame", nil, parent)
    local chip = CreateFrame("Frame", nil, f)
    chip:SetSize(C.MANA_W, C.MANA_H)
    local cNotice = BuildManaFace(chip)

    local eTag
    if p and p.BuildExecSignet then
        eTag = CreateFrame("Frame", nil, f)
        eTag:SetSize(C.EXEC_W + 2, initSz)
        local sig = p.BuildExecSignet(eTag, initSz)
        sig:SetPoint("LEFT", eTag, "LEFT", 0, 0)
        local label = eTag:CreateFontString(nil, "OVERLAY")
        ns.SetFont(label, ns.UI.TYPE.LABEL, "OUTLINE")   -- 13
        label:SetPoint("LEFT", sig, "RIGHT", 5, 0)
        ns.UI.Tint(label, ns.UI.COLOR.text)
        label:SetText("EXEC")
        eTag.signet, eTag.icon, eTag.word = sig, sig.icon, label
    elseif K then
        eTag = K.Plate(f, K.PLAQUES.warn, "EXEC", C.EXEC_W, S.TILE.MARK_H or 16, S.TILE.MARK_SIZE or 11)
    end

    local function UpdateSize(sigSz)
        local showMana, exec = ManaClassSupported(), eTag and ExecClassSupported()
        local rightW = math.max(showMana and C.MANA_W or 0, exec and C.EXEC_W + 2 or 0)
        local height = (showMana and C.MANA_H or 0) + (exec and ((showMana and 8 or 0) + sigSz) or 0)
        chip:SetShown(showMana)
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        if eTag then
            eTag:SetShown(exec)
            eTag:ClearAllPoints()
            eTag:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -(showMana and C.MANA_H + 8 or 0))
        end
        f:SetSize(math.max(1, rightW), height + 4)
    end

    function f.Refresh()
        local class = Class()
        local word, tex = SampleManaForClass(class)
        cNotice:SetNotice(word, nil, C.MANA_TONE, tex)
        chip:SetAlpha(Db().raidMana == false and 0.4 or 1)
        local sigSz = initSz
        if eTag and eTag.word then
            local ew = (p and p.ExecWord and p.ExecWord(class)) or "EXEC"
            local eIcon = (p and p.ExecIcon and p.ExecIcon(class)) or "execute"
            if eTag.signet and p and p.PaintExecSignet then
                sigSz = (p.SignetSize and p.SignetSize()) or 26
                eTag:SetSize(C.EXEC_W + 2, sigSz)
                local hasIcon = p.PaintExecSignet(eTag.signet, ew, eIcon, sigSz)
                eTag.word:SetText(ew)
                eTag.word:SetShown(hasIcon)
            else
                eTag.word:SetText(ew)
                S.DecoratePlaque(eTag, eTag.word, eIcon)
                if K and K.FitPlaque then K.FitPlaque(eTag.word) end
            end
            eTag:SetAlpha(Db().plateExecute == false and 0.4 or 1)
        end
        UpdateSize(sigSz)
    end
    function f.Extent() return 0, 2, 0, 2 end
    f.Refresh()
    f.chip, f.execTag = chip, eTag
    return f
end

-- An item proc as a fight shows it: the full card at the target, mini-cards at the other enemies it hit. The live
-- card frames (Display.lua) beside the stage's own stand-in plates, so it needs no enemy and leaves nothing behind.
local PROC_SAMPLE = {
    GAP_X = 20, GAP_Y = 12, AMOUNTS = { 158, 163, 149 },
    FLAME = { id = 11809, school = 4, title = "FLAME WRATH", spellIcon = 16559 },   -- EndgameProcs.lua's own entry
    OTHER = 278957,   -- Buriza-Do Kyanon, with Flame Wrath's cards switched off: it chains to three targets too
}
local function SampleProc()
    return PROC_SAMPLE.FLAME
end
function R.ItemProcColor() return ns.EndgameProcs.DAMAGE_SCHOOLS[SampleProc().school].color end
function R.ItemProcSample(parent)
    local WK, ep = ns.WinKit, ns.EndgameProcs
    local f = CreateFrame("Frame", nil, parent)
    f.groups = {}
    for i = 1, 3 do
        local g = { plate = WK.SamplePlate(f), card = ns.NewMessage(f), compact = i > 1 }
        g.card:SetFrameStrata(parent:GetFrameStrata())
        g.card:SetFrameLevel(g.plate:GetFrameLevel() + 5)
        f.groups[i] = g
    end

    function f.Refresh(_, sizing)
        local db = Db()
        local def = SampleProc()
        local icon = S.ItemTexture and S.ItemTexture(def.id) or S.SpellTexture(def.spellIcon)
        for i = 2, 3 do
            f.groups[i].plate:SetShown(not sizing)
            if sizing then f.groups[i].card:Hide() end
        end
        for i = 1, sizing and 1 or 3 do
            local g = f.groups[i]
            ns.AnchorMessage(g.card, 1, g.plate, g.compact)
            g.card:SetScale(ns.MessageScale())
            ns.FillMessage(g.card, "spec", {
                title = def.title, color = ep.DAMAGE_SCHOOLS[def.school].color, icon = icon,
                hits = { { amount = PROC_SAMPLE.AMOUNTS[i] } }, compact = g.compact or nil, preview = true, still = true,
            })
            -- The plate and its card, around the plate's middle.
            local x0, y0, x1, y1 = WK.CardBox(g.card, 1, g.compact)
            local pw, ph = WK.WIN.PLATE_W / 2, WK.WIN.PLATE_H / 2
            g.x0, g.y0, g.x1, g.y1 = math.min(x0, -pw), math.min(y0, -ph), math.max(x1, pw), math.max(y1, ph)
        end
        -- Cards over the plates: one row, the target in the middle. Else the target above the other two.
        local main, one, two = f.groups[1], f.groups[2], f.groups[3]
        local rows = sizing and { { main } } or db.pos == "top" and { { one, main, two } } or { { main }, { one, two } }
        local width, height = 0, (#rows - 1) * PROC_SAMPLE.GAP_Y
        for _, row in ipairs(rows) do
            row.w, row.y0, row.y1 = (#row - 1) * PROC_SAMPLE.GAP_X, 0, 0
            for _, g in ipairs(row) do
                row.w = row.w + g.x1 - g.x0
                row.y0, row.y1 = math.min(row.y0, g.y0), math.max(row.y1, g.y1)
            end
            width, height = math.max(width, row.w), height + row.y1 - row.y0
        end
        f:SetSize(width, height)
        local y = 0
        for _, row in ipairs(rows) do
            local x = (width - row.w) / 2
            for _, g in ipairs(row) do
                g.plate:ClearAllPoints()
                g.plate:SetPoint("CENTER", f, "TOPLEFT", x - g.x0, y - row.y1)
                x = x + g.x1 - g.x0 + PROC_SAMPLE.GAP_X
            end
            y = y - (row.y1 - row.y0) - PROC_SAMPLE.GAP_Y
        end
        -- The module's own switch dims the whole stage (Options.lua, WK.PlacePage).
        local on = db.trinketDamageProcs ~= false
        f:SetAlpha(on and 1 or 0.4)
    end
    function f.Extent() return 0, 0, 0, 0 end
    function f.Scale() return 1 end   -- the cards carry their own size already
    f.Refresh()
    return f
end

S.Page({
    key = "pullOpener", group = "all", name = L.MOD_PRECAST, order = 14,
    visible = function() return ns.PullOpener.Supported() == true end,
    sample = function(parent) return ns.PullOpener.Sample(parent, true) end,
    build = function(page, kit)
        local po = ns.PullOpener
        local row = kit.Row(page, L.MOD_TEST, L.PO_ENABLE_TIP, L.PO_TEST_SILENT, function() return po.Supported() end)
        local test = kit.Button(row, L.PO_TEST_6S, 136, false, function(self)
            local reason = po.TestUnavailable()
            if reason then ns.UI.ShowTip(self, L.PO_SEC, reason); return end
            ns.UI.HideTip()
            local example = kit.ShowExample(page)
            if example then po.Test(6, example) end
        end, L.PO_TEST_SILENT)
        ns.UI.Action(test, "eye")
        row.control, row.testBtn = test, test
        row.setting = "pullOpener"
    end,
})

S.Page({
    key = "raidAssist", group = "all", name = L.MOD_GEAR, order = 15, icon = 20007,
    sample = function(parent) return ns.EndgameProcs.Sample(parent) end,
    build = function(page, kit)
        local L2 = kit.L
        if ns.EndgameProcs then
            kit.Section(page, L2.MOD_GEAR, nil, nil, 20007)   -- Holy Strength (Crusader)
            kit.SegmentRow(page, "endgameProcs", L2.EP_MODE, L2.EP_MODE_TIP, 180,
                { { "auto", L2.EP_AUTO }, { "on", L2.EP_ON }, { "off", L2.EP_OFF } })
            if L2.EP_POTIONS then
                kit.ToggleRow(page, "combatPotions", L2.EP_POTIONS, L2.EP_POTIONS_TIP)
            end
            kit.ToggleRow(page, "fearWard", L2.EP_WARD, L2.EP_WARD_TIP)
        end
    end,
})

S.Page({
    key = "itemProcs", group = "all", name = L.MOD_DAMAGE, order = 16, icon = "INV_Trinket_Naxxramas06",
    sample = function(parent) return R.ItemProcSample(parent) end,
    build = function(page, kit)
        local L2 = kit.L
        local ep, UI = ns.EndgameProcs, ns.UI
        if not ep then return end
        if L2.DP_TRINKET_OPT and ep.GetCustomDamageProcs then
            kit.ToggleRow(page, "trinketDamageProcs", L2.DP_TRINKET_OPT, L2.DP_TRINKET_TIP).dimBy = "enabled"
            if not (UI and kit.Button and kit.Place) then return end
            ns.WinKit.OnVisit(page, function()
                local function dpDim()
                    local db = ns.db or ns.DEFAULTS
                    return not ns.ProcCardsOn(db) or db.trinketDamageProcs == false
                end
                local mkText = ns.WinKit.Text
                local COL, SIG = UI.COLOR, UI.SIGNAL
                local schools = ep.DAMAGE_SCHOOL_ORDER or { 4, 64, 8, 16, 32 }
                local schoolIdx = 1
                local function SchoolLabel(sch)
                    local def = ep.DAMAGE_SCHOOLS and ep.DAMAGE_SCHOOLS[sch]
                    return (def and def.nameKey and L2[def.nameKey]) or (def and def.fallback) or tostring(sch)
                end

                -- The button names what it picks, and one width holds every school: it must not jump with each click.
                local schBtn
                local function PaintSchool(fit)
                    if not (schBtn and schBtn.label) then return end
                    if fit then
                        local widest = 0
                        for _, sch in ipairs(schools) do
                            schBtn.label:SetText(L2.DP_SCHOOL_PICK:format(SchoolLabel(sch)))
                            widest = math.max(widest, UI.TextWidth(schBtn.label))
                        end
                        ns.WinKit.buttons[schBtn] = widest + 2 * ns.WinKit.WIN.BTN_PAD
                    end
                    schBtn.label:SetText(L2.DP_SCHOOL_PICK:format(SchoolLabel(schools[schoolIdx])))
                    if fit then ns.WinKit.FitButton(schBtn) end
                end

                local mkDrop = kit.DropInputBar or (ns.WinKit and ns.WinKit.DropInputBar)
                if mkDrop then
                    mkDrop(page, {
                        prompt = L2.DP_CUSTOM_PROMPT,
                        tipTitle = L2.DP_CUSTOM_LABEL,
                        tip = L2.DP_CUSTOM_HINT,
                        addLabel = L2.DP_CUSTOM_ADD,
                        addWidth = 60,
                        addTip = L2.DP_CUSTOM_HINT,
                        inputWidth = 88,
                        dimBy = dpDim,
                        locked = S.Locked,
                        extra = function(bar, addBtn)
                            schBtn = kit.Button(bar, "", 96, false, function()
                                schoolIdx = (schoolIdx % #schools) + 1
                                PaintSchool()
                            end, L2.DP_CUSTOM_HINT)
                            PaintSchool(true)
                            bar.schoolBtn = schBtn
                            schBtn:SetPoint("RIGHT", addBtn, "LEFT", -6, 0)
                            return schBtn
                        end,
                        onSubmit = function(id) return ep.AddCustomDamageProc(id, schools[schoolIdx]) end,
                    }, kit)
                end

                local MAX_ROWS, EMPTY_H = 6, 44
                local lastListH = EMPTY_H
                local listWrap = CreateFrame("Frame", nil, page)
                listWrap:SetHeight(EMPTY_H + 4)
                listWrap.dynamicHeight = EMPTY_H + 4
                listWrap.dimBy = dpDim
                local listBox = CreateFrame("Frame", nil, listWrap)
                listBox:SetHeight(EMPTY_H)
                listBox:SetPoint("TOPLEFT", listWrap, "TOPLEFT", 8, 0)
                listBox:SetPoint("TOPRIGHT", listWrap, "TOPRIGHT", -8, 0)
                listBox.bg = UI.Fill(listBox, "BACKGROUND", COL.inset, 0.85)
                listBox.bg:SetAllPoints()
                UI.Border(listBox, COL.line, 1, "BORDER", 1)
                local emptyFs = mkText(listBox, "HINT", COL.dim, L2.DP_CUSTOM_EMPTY)
                emptyFs:SetPoint("LEFT", listBox, "LEFT", 10, 0)
                emptyFs:SetPoint("RIGHT", listBox, "RIGHT", -10, 0)
                emptyFs:SetJustifyH("CENTER")

                local rows = {}
                for i = 1, MAX_ROWS do
                    local r = CreateFrame("Frame", nil, listBox)
                    r.bg = UI.Fill(r, "BACKGROUND", COL.raised, 0.5)
                    r.bg:SetAllPoints()
                    r.ico = r:CreateTexture(nil, "ARTWORK")
                    r.ico:SetSize(26, 26)
                    r.ico:SetPoint("LEFT", r, "LEFT", 4, 0)
                    r.ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                    r.nameFs = mkText(r, "BUTTON", COL.text, "")
                    r.nameFs:SetPoint("LEFT", r.ico, "RIGHT", 6, 0)
                    r.nameFs:SetJustifyH("LEFT")
                    r.delBtn = kit.Button(r, "x", 24, false, function()
                        if r._itemID then ep.RemoveCustomDamageProc(r._itemID) end
                    end)
                    ns.WinKit.Compact(r.delBtn, 32, 32, true)
                    ns.UI.Action(r.delBtn, "trash", "only", 16)
                    r.delBtn:SetPoint("RIGHT", r, "RIGHT", -4, 0)
                    r.schFs = mkText(r, "META", SIG.now.text, "")
                    r.schFs:SetPoint("RIGHT", r.delBtn, "LEFT", -8, 0)
                    r:Hide()
                    rows[i] = r
                end
                kit.Place(page, listWrap, EMPTY_H + 4)

                local function RefreshCustom(fitting)
                    local list = ep.GetCustomDamageProcs()
                    local count = #list
                    emptyFs:SetShown(count == 0)
                    local y = 4
                    for i = 1, MAX_ROWS do
                        local r = rows[i]
                        local item = list[i]
                        if item then
                            r._itemID = item.id
                            local name, tex
                            if _G.C_Item and type(_G.C_Item.GetItemInfo) == "function" then
                                local ok, n, _, _, _, _, _, _, _, _, ic = pcall(_G.C_Item.GetItemInfo, item.id)
                                if ok then name, tex = n, ic end
                                if not (type(name) == "string" and name ~= "") and ep.RequestCustomItem then
                                    ep.RequestCustomItem(item.id)
                                end
                            end
                            r.ico:SetTexture(tex or (S.ItemTexture and S.ItemTexture(item.id)) or "Interface\\Icons\\INV_Misc_QuestionMark")
                            r.nameFs:SetText((type(name) == "string" and name ~= "" and name) or ("Item #" .. tostring(item.id)))
                            r.schFs:SetText(SchoolLabel(item.school))
                            local def = ep.DAMAGE_SCHOOLS and ep.DAMAGE_SCHOOLS[item.school]
                            if def and def.color then UI.Tint(r.schFs, def.color) end
                            -- Leave room for both insets, icon, school and Remove.
                            -- Extra lines grow this entry before placing the next one.
                            local w = ns.WinKit.InnerWidth() - 8 - 36 - 52 - math.ceil(UI.TextWidth(r.schFs))
                            local h = ns.WinKit.TextHeight(r.nameFs, w, ns.WinKit.WIN.BUTTON)
                            local height = math.max(36, 4 * math.ceil((h + 8) / 4))
                            r:SetHeight(height)
                            r:ClearAllPoints()
                            r:SetPoint("TOPLEFT", listBox, "TOPLEFT", 4, -y)
                            r:SetPoint("TOPRIGHT", listBox, "TOPRIGHT", -4, -y)
                            y = y + height + 4
                            r:Show()
                        else
                            r._itemID = nil
                            r:Hide()
                        end
                    end
                    local curH = count == 0 and EMPTY_H or y
                    if curH ~= lastListH then
                        lastListH = curH
                        listBox:SetHeight(curH)
                        listWrap.dynamicHeight = curH + 4
                        listWrap:SetHeight(curH + 4)
                        if kit.Relayout and not fitting then kit.Relayout(page) end
                    end
                end
                page.FitContents = function() PaintSchool(true); RefreshCustom(true) end
                ep.OnCustomProcChange(RefreshCustom)
                page:HookScript("OnShow", function() RefreshCustom() end)
                RefreshCustom()
            end)
        end
    end,
})

S.Text({
    TAB_ALL_SPECS = { "All Specs", "Alle Specs" },
})

local function HasAllSpecsTab()
    local c = Class()
    return ManaClassSupported(c) or ExecClassSupported(c) or c == "PALADIN" or c == "SHAMAN" or c == "HUNTER"
end

S.Page({
    key = "classExtras", group = "all", name = L.MOD_SPEC, order = 17, icon = 12051,
    tabName = function() return L.TAB_ALL_SPECS end,
    visible = HasAllSpecsTab,
    build = function(page, kit)
        local L2 = kit.L
        if kit.BuildPaladinShared then kit.BuildPaladinShared(page, kit.ClassIs("PALADIN")) end
        if kit.BuildShamanShared then kit.BuildShamanShared(page, kit.ClassIs("SHAMAN")) end
        if ns.Hunter and ns.Hunter.BuildSharedSections then
            ns.Hunter.BuildSharedSections(page, kit, kit.ClassIs("HUNTER"))
        end
        kit.Section(page, L2.RAID_SEC_MANA, ManaClassSupported)
        kit.ToggleRow(page, "raidMana", L2.RAID_MANA, L2.RAID_MANA_TIP, L2.RAID_MANA_HINT, ManaClassSupported)
        kit.SliderRow(page, "raidManaAt", L2.RAID_MANA_AT, L2.RAID_MANA_AT_TIP, 0.10, 0.80, 0.05,
            kit.Percent, true, nil, ManaClassSupported).dimBy = "raidMana"
        kit.Section(page, L2.RAID_SEC_EXEC, ExecClassSupported)
        kit.ToggleRow(page, "plateExecute", L2.PLATE_EXEC, L2.PLATE_EXEC_TIP, L2.PLATE_EXEC_HINT, ExecClassSupported)
    end,
    sample = R.Sample,
})

return R
