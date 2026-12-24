-- RetShock.lua: Combat tile for 21/0/30 Holy Shock Retribution Paladins in WoW Forever (Interface 16001).
--
-- Strictly dynamic synergy & state cues (no static 6-s button clutter):
--   * Left field (46x34): Divine Favor (20216, 2 min CD, 100% crit on next Holy Shock).
--   * Right field (46x34): Holy Shock (1311606/20473/20929/20930, 10 s category CD).
--   * Center plaque (72x18):
--       1. CRIT SHOCK (native HELPFUL|PLAYER AuraContainer on 20216, filled emerald + HS glow) while Divine Favor buff is up.
--       2. FAVOR (filled gold + DF glow) when both Divine Favor and Holy Shock are ready (holy_shock.apl.siml synergy).
--       3. SHOCK (calm hollow gold, HS lit, no loud glow) when Holy Shock is ready while DF cools or is untalented.
--       4. WAIT (calm hollow slate, native cooldown sweeps) while Holy Shock cools.
--   * Optional side field (34x34): native Vengeance (20050, 30 s, 1-5 stacks) duration + stack count via AuraContainer.
--   * Active seal timer (Twist.lua HIVECombatSealRoot) docks to this tile's left/top edge on the same band.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L

local RS = {}
ns.RetShock = RS

local INK = S.INK
local C = {
    TICK = 0.1,
    SHOCK_CD = 10,
    FAVOR_CD = 120,
    W = S.TILE.ICON_W * 2 + S.TILE.MID,
    H = S.TILE.H,
    ICON = S.TILE.ICON_W,
    SIDE = S.TILE.FIELD,
    PLATE_W = S.TILE.PLATE_W or 72,
    TIME_SIZE = 16,
    FAVOR_ICON = 20216,
    SHOCK_ICON = 20473,
    VENG_ICON = 20050,
}
RS.C = C

S.Text({
    RET_SHOCK_SEC = { "Holy Shock Ret", "Holy-Shock-Vergelter" },
    RET_SHOCK_NAME = { "Holy Shock Tile", "Holy-Shock-Kachel" },
    RET_SHOCK_OPT = { "Holy Shock Tile", "Holy-Shock-Kachel" },
    RET_SHOCK_TIP = {
        "FAVOR when Divine Favor and Holy Shock are ready, then CRIT SHOCK. Only without Unsealed Wrath.",
        "FAVOR, wenn Göttliche Gunst und Heiliger Schock bereit sind, danach CRIT SHOCK. Nur ohne Unsealed Wrath.",
    },
    RET_VENG_OPT = { "Vengeance", "Rache" },
    RET_VENG_TIP = {
        "Stacks and time left, next to your class tile.",
        "Stapel und Restzeit neben deiner Klassenkachel.",
    },
    ANCHOR_SIDE_VENG = { "Vengeance", "Rache" },
})

S.WatchKnown("holyShock", "divineFavor")
S.Watch("holyShock", C.SHOCK_CD)
S.Watch("divineFavor", C.FAVOR_CD)

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    PLAYER_DEAD = true,
    UNIT_SPELLCAST_SUCCEEDED = true,
    SPELL_UPDATE_COOLDOWN = true,
}

local m = S.Module({
    key = "retShock",
    classes = { PALADIN = true },
    tile = true,
    defaults = {
        retShock = "auto",
        retVengeance = true,
    },
    events = EVENTS,
})
RS.module = m
S.Want(EVENTS)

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

local function RetDpsTalent()
    if ns.PaladinRetDps and ns.PaladinRetDps() then return true end
    return S.Has("sealOfCommand")
end

local function RetDpsUnread()
    return S.Talent("championOfTheLight") == nil or S.Talent("vengeance") == nil
        or S.Talent("sacredArbiter") == nil or S.Talent("sealOfCommand") == nil
end

local function TileState()
    if MyClass() ~= "PALADIN" then return false, "class" end
    local v = Db().retShock
    if v == "off" then return false, "option:retShock" end
    if v == "on" then return true, nil end
    if (ns.TwistOn and ns.TwistOn() == true) or ns.wrathKnown == true or S.Has("unsealedWrath") then
        return false, "twist"
    end
    if S.Has("holyShield") then return false, "prot" end
    if ns.PaladinHolyHealer and ns.PaladinHolyHealer() == true then return false, "holyHealer" end
    local hs = S.Talent("holyShock")
    if hs == false then return false, "noTalent:holyShock" end
    if hs == nil then
        if S.Knows("holyShock") == true and RetDpsTalent() then return true, nil end
        return nil, "unread:holyShock"
    end
    if RetDpsTalent() then return true, nil end
    if RetDpsUnread() then return nil, "unread:retDps" end
    return false, "noTalent:retDps"
end

local tileOnCache = {}
function RS.TileOn()
    local db = ns.db
    local sw = db and db.retShock
    local tw = db and db.twist
    local locked = S.inCombat and S.Locked()
    if locked and tileOnCache.gen == S.profileGen and tileOnCache.wrath == ns.wrathKnown
        and tileOnCache.sw == sw and tileOnCache.tw == tw and tileOnCache.cls == S.class then
        return tileOnCache.val
    end
    local on = TileState() == true
    if locked then
        tileOnCache.gen, tileOnCache.wrath, tileOnCache.sw, tileOnCache.tw, tileOnCache.cls, tileOnCache.val =
            S.profileGen, ns.wrathKnown, sw, tw, S.class, on
    end
    return on
end
local function TileOn() return ns.ClassDisplaysOn() and RS.TileOn() end

function m.State()
    return TileState()
end

local said = {}
local function Say(key, value)
    if said[key] == value then return end
    said[key] = value
    S.Note(m, key .. "=" .. tostring(value))
end

local errors = 0
local function Fail(err)
    errors = errors + 1
    if ns.NoteError then ns.NoteError("retShock", err) else S.lastError = "retShock: " .. tostring(err) end
end

local st = {
    shown = false,
    state = "WAIT",
    why = "-",
    procWhy = "none",
    vengWhy = "none",
}
RS.state = st

local function CalcWidth()
    local side = S.GlowRoom and S.GlowRoom(C.ICON, C.H) or 6
    return math.max(C.W, 2 * C.ICON + C.PLATE_W + 2 * side)
end

local tile, unlocked

function RS.Size()
    if tile and tile.width then return tile.width, C.H end
    return CalcWidth(), C.H
end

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

-- ---------------------------------------------------------------------------------------------
-- Native HELPFUL|PLAYER overlay for Divine Favor (20216): CRIT SHOCK + glow on Holy Shock.
-- ---------------------------------------------------------------------------------------------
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
    t.gateGlowKind, t.gateGlowColor = kind, color
    return host
end

local function SyncGateGlows(t)
    if not (t and t.gateGlows) or S.Locked() then return end
    local kind, color = S.GlowKind(), S.GlowColor()
    if t.gateGlowKind == kind and t.gateGlowColor == color then return end
    for _, pick in ipairs(t.gateGlows) do pcall(pick, kind, color) end
    t.gateGlowKind, t.gateGlowColor = kind, color
end

local function AttachFavorProc(t)
    if t.procBuilt or t.procFailed then return end
    if S.Locked() then t.procPending = true; return end
    t.procPending = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t.procFailed, st.procWhy = true, whyA; return end
    local K = S.Kit()
    local ids = {}
    for _, id in ipairs(S.RANKS.divineFavor) do ids[id] = true end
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
        local added = box:AddAuraGroup("RetShockFavor", "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                local face = CreateFrame("Frame", nil, b, "DisableUntrustedLayoutScriptsTemplate")
                face:SetAllPoints(wrap)
                face:SetFrameLevel(wrap:GetFrameLevel() + 1)
                K.PlaqueFill(face, K.PLAQUES.swing)
                local word = K.PlaqueText(face, "CRIT SHOCK", K.PLAQUES.swing, K.BADGE_SIZE)
                word:SetPoint("CENTER", 0, K.TEXT_DROP)
                if K.FitPlaque then K.FitPlaque(word) end
                GateGlow(t, face, b, t.right)
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        t.procWrap, t.procBox = wrap, box
    end)
    if not ok then
        t.procFailed, st.procWhy = true, tostring(err):sub(1, 32)
        S.RetryField(t, "proc", function() AttachFavorProc(t) end)
        return
    end
    t.procBuilt, st.procWhy = true, "built"
end

-- ---------------------------------------------------------------------------------------------
-- Native HELPFUL|PLAYER side field for Vengeance (20050, 30 s, 1-5 stacks).
-- Independent of the 21/0/30 tile so Unsealed Wrath, 21/0/30 Holy Shock and leveling Ret all
-- share one UIParent-owned AuraContainer (zero SetParent, zero OnUpdate overhead for UW Ret).
-- ---------------------------------------------------------------------------------------------
local veng = {
    wrap = nil,
    box = nil,
    built = false,
    failed = false,
    pending = false,
    enabled = false,
    hostKind = "none",
}
RS.veng = veng

local function VengeanceConfigured()
    local db = Db()
    if MyClass() ~= "PALADIN" then return false end
    if db.retVengeance == false then return false end
    if ns.PaladinHolyHealer and ns.PaladinHolyHealer() then return false end
    if ns.Healers and ns.Healers.SpecOn and ns.Healers.SpecOn("PALADIN") then return false end
    -- Prot/Ret hybrids with Vengeance (such as 0/21/30) get the native Vengeance tracker beside the Shield tile;
    -- deep Protection builds without Vengeance stay completely quiet.
    if S.Has("holyShield") or db.protShield == "on" or db.protTaunt == "on"
        or (ns.Prot and ns.Prot.Active and ns.Prot.Active()) then
        return S.Has("vengeance")
    end
    return S.Has("vengeance") or db.retShock == "on"
end
local function VengeanceWanted() return ns.ClassDisplaysOn() and VengeanceConfigured() end
RS.VengeanceWanted, RS.VengeanceConfigured = VengeanceWanted, VengeanceConfigured

local function AttachVengeance()
    if veng.built or veng.failed then return end
    if S.Locked() then veng.pending = true; return end
    veng.pending = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then veng.failed, st.vengWhy = true, whyA; return end
    local ids = {}
    for _, id in ipairs(S.RANKS.vengeanceBuff) do ids[id] = true end
    local ok, err = pcall(function()
        local wrap = CreateFrame("Frame", "HIVECombatRetVengeance", UIParent)
        wrap:SetFrameStrata("MEDIUM")
        wrap:SetSize(C.SIDE, C.H)
        wrap:Show()
        wrap:SetAlpha(0)
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetAllPoints(wrap)
        box:SetFrameLevel(wrap:GetFrameLevel() + 1)
        box:SetEnabled(false)
        if CustomAuraContainerAuraProcessingPolicy and box.SetAuraProcessingPolicy then
            box:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None)
        end
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraSlot("RetVengeance", "HELPFUL|PLAYER", {
            candidateFilters = { includeSpellIDs = ids },
            initializeFrame = function(b)
                b:SetFrameLevel(box:GetFrameLevel() + 1)
                b:SetAllPoints(box)
                b:EnableMouse(false)
                local obj = S.TimedStackFace(b, { size = C.SIDE, fillParent = true })
                S.BindTimedStack(b, obj, { min = 1, max = 5 })
            end,
        })
        if added == false then error("slot refused") end
        local enabled = VengeanceWanted()
        box:SetEnabled(enabled)
        box:SetShown(enabled)
        wrap:SetShown(enabled)
        veng.wrap, veng.box, veng.enabled = wrap, box, enabled
    end)
    if not ok then
        veng.failed, st.vengWhy = true, tostring(err):sub(1, 32)
        S.RetryAura(veng, function() if veng.failed and not veng.built then veng.failed = false; AttachVengeance() end end)
        return
    end
    veng.built, st.vengWhy = true, "built"
end

-- ---------------------------------------------------------------------------------------------
-- Anchors & Tile construction (S.TILE Row geometry).
-- ---------------------------------------------------------------------------------------------
local anchor = S.Anchor("retShockTile", L.RET_SHOCK_NAME, 0, -190, C.W, C.H)
anchor.module = m
anchor.enabled = function() return MyClass() == "PALADIN" and TileOn() end
-- The movers' names clear the seal's caption over the tile as they do the highlight.
anchor.over = function()
    local _, up = S.GlowRoom(C.ICON, C.H)
    local seal = ns.SealChipOn and ns.SealChipOn() and ns.Twist and ns.Twist.SealTopHeight
    return math.max(up or 0, seal and ns.Twist.SealTopHeight((RS.Size())) or 0)
end
RS.anchor = anchor

local vengSideAnchor = S.SideAnchor("retShockVeng", L.ANCHOR_SIDE_VENG, 110, -190, C.SIDE, C.H, m, function()
    return MyClass() == "PALADIN" and VengeanceWanted()
end)
RS.vengSideAnchor = vengSideAnchor

local function Field(parent, point)
    local K = S.Kit()
    local f = S.Field(parent, C.H)
    f:SetSize(C.ICON, C.H)
    f:SetPoint(point, parent, point, 0, 0)
    K.Crop(f.icon, C.ICON - 2, C.H - 2)
    local top, pick = K.Glow(f, nil, C.ICON, C.H)
    f.glowTop, f.glow = top, pick
    pick("none")
    return f
end

local function SoloSealGap()
    local db = Db()
    local gap = 6
    local k = math.max(0.6, math.min(2.5, tonumber(db.sealScale) or 1))
    -- HIVECombatSealRoot stays 56 wide (M.LABEL_W); column draws 22*k, label 56*k and caption 112 at any size. Match the 6 px clearance of /hc unlock exactly.
    local visW = db.sealStyle == "caption" and 112 or (db.sealStyle == "column" and 22 or 56) * k
    return gap + math.ceil((visW - 56) / 2)
end

local function VengeanceHost(forUnlock)
    if TileOn() then
        local f = (tile and tile.frame) or S.AnchorFrame(anchor)
        return f, "retShock", S.GlowRoom(C.ICON, C.H), true
    end
    if ns.TwistOn and ns.TwistOn() then
        local mv = forUnlock and ns.Twist and ns.Twist.MoverFrame and ns.Twist.MoverFrame() or nil
        local f = (mv and mv:IsShown()) and mv or _G.HIVECombatTwist
        local gap = (ns.Twist and ns.Twist.SideGap and ns.Twist.SideGap()) or S.GlowRoom(C.ICON, C.H)
        return f, "twist", gap, true
    end
    if ns.Prot and ns.Prot.VengeanceDock then
        local pf, pgap = ns.Prot.VengeanceDock(forUnlock)
        if pf then return pf, "prot", pgap, false end
    end
    if ns.SealChipOn and ns.SealChipOn() then
        local mv = forUnlock and ns.Twist and ns.Twist.MoverFrame and ns.Twist.MoverFrame() or nil
        if mv and mv:IsShown() then return mv, "solo", 6, false end
        return _G.HIVECombatSealRoot, "solo", SoloSealGap(), false
    end
    return S.AnchorFrame(vengSideAnchor), "free", 0, false
end

vengSideAnchor.noHost = function()
    local host, kind = VengeanceHost(true)
    return not host or kind == "free"
end

local function PlaceVengFrame(frame, forUnlock)
    if not frame or S.Locked() then return "none" end
    local sc = (ns.TwistScale and ns.TwistScale()) or 1
    if frame.SetScale then frame:SetScale(sc) end
    local side = S.SideDockMode and S.SideDockMode("retShockVeng") or "balanced"
    local host, kind, gap, hasSealLeft = VengeanceHost(forUnlock)
    frame:ClearAllPoints()
    if side == "free" or kind == "free" or not host then
        local sf = S.AnchorFrame(vengSideAnchor)
        frame:SetPoint("CENTER", sf, "CENTER", 0, 0)
        return "free"
    end
    local room = forUnlock and type(rawget(host, "hpRoom")) == "table" and rawget(host, "hpRoom") or nil
    if side == "left" then
        local sealW = (hasSealLeft and ns.Twist and ns.Twist.SealLeftWidth and ns.Twist.SealLeftWidth()) or 0
        local roomL = (room and room[1]) or 0
        local leftOff = roomL > 0 and math.max(gap + sealW, roomL + 6) or (gap + sealW)
        frame:SetPoint("RIGHT", host, "LEFT", -leftOff, 0)
        return kind
    end
    local roomR = (room and room[2]) or 0
    local rightOff = roomR > 0 and math.max(gap, roomR + 6) or gap
    frame:SetPoint("LEFT", host, "RIGHT", rightOff, 0)
    return kind
end

local unlockVeng
local function PlaceVengeance()
    if S.Locked() or not ns.ClassDisplaysOn() then return end
    local hosted = VengeanceWanted() and ns.Prot and ns.Prot.VengeanceHosted and ns.Prot.VengeanceHosted() == true
    if hosted then
        veng.hostKind = "prot(flow)"
    elseif veng.wrap then
        veng.hostKind = PlaceVengFrame(veng.wrap, false)
    end
    if unlockVeng and unlockVeng:IsShown() then
        local uKind = PlaceVengFrame(unlockVeng, true)
        if unlockVeng.chromeFrame then
            local docked = uKind ~= "free" and ns.unlocked == true
            unlockVeng.chromeFrame:SetShown(docked)
            unlockVeng.chromeFrame:EnableMouse(docked)
        end
    end
end
RS.PlaceVengeance = PlaceVengeance

local function BuildTile(parent, isSample)
    local K = S.Kit()
    if not K then return nil end
    local t = { parent = parent, isSample = isSample }
    K.Solid(parent, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
    local middle = K.Solid(parent, "BORDER", INK)
    middle:SetPoint("TOPLEFT", C.ICON + 1, -1)
    middle:SetPoint("BOTTOMRIGHT", -(C.ICON + 1), 1)
    t.left = Field(parent, "TOPLEFT")
    t.right = Field(parent, "TOPRIGHT")

    t.plates = {}
    for _, kind in ipairs({ "wait", "now", "twist", "swing" }) do
        local plate, text = K.Plate(parent, K.PLAQUES[kind], "", C.PLATE_W, K.BADGE_H, K.BADGE_SIZE)
        S.PlacePlaque(plate, parent)
        plate:SetFrameLevel(parent:GetFrameLevel() + 6)
        plate:Hide()
        t.plates[kind] = { plate = plate, text = text }
    end

    function t.Lay()
        local w = CalcWidth()
        parent:SetSize(w, C.H)
        t.width = w
        t.layKind = S.GlowKind()
        PlaceVengeance()
        return w
    end
    t.Lay()

    SetSpellTex(t.left, C.FAVOR_ICON, C.SHOCK_ICON)
    SetSpellTex(t.right, C.SHOCK_ICON, C.FAVOR_ICON)

    if not isSample then
        AttachFavorProc(t)
    end
    return t
end
RS.BuildTile = BuildTile

local function Relay(t)
    if t.Lay and t.layKind ~= S.GlowKind() and not S.Locked() then
        local w = t.Lay()
        if t.anchor then t.anchor.w = w end
        if ns.Twist and ns.Twist.Apply then pcall(ns.Twist.Apply) end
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
end
RS.Paint = Paint

function RS.PaladinHost()
    if tile and MyClass() == "PALADIN" and TileOn() then return tile.frame end
end

local function EnsureTile()
    if tile then return tile end
    if S.Locked() then return nil end
    local f = S.AnchorFrame(anchor)
    local t = BuildTile(f, false)
    if t then
        t.frame = f
        t.anchor = anchor
        anchor.w = t.width
        S.Visible(f, false)
        tile = t
    end
    return tile
end
RS.EnsureTile = EnsureTile

local function SyncIcons(t)
    if not t then return end
    SetSpellTex(t.left, C.FAVOR_ICON, C.SHOCK_ICON)
    SetSpellTex(t.right, C.SHOCK_ICON, C.FAVOR_ICON)
end

local function Sweeps()
    if not tile then return end
    if tile.left and tile.left.cooldown and (S.Has("divineFavor") or S.Knows("divineFavor") == true) then
        tile.sweepL = S.Sweep(tile.left.cooldown, "divineFavor")
    end
    if tile.right and tile.right.cooldown then
        tile.sweepR = S.Sweep(tile.right.cooldown, "holyShock")
    end
end

-- Separate OOC feature activation (SetEnabled / Show on the AuraContainer & wrapper) from in-combat visibility
-- (SetAlpha via S.Visible) so Vengeance renders immediately on pull under InCombatLockdown() for all Ret specs.
-- When Prot's shared FlowLayout AuraContainer hosts Vengeance (0/21/30 docked beside SHIELD so Vengeance sits
-- flush against SHIELD whenever Redoubt is down), keep our standalone container disabled to avoid duplicates.
local function SyncVengeance(show)
    if not S.Locked() and ns.Prot and ns.Prot.SyncVengeanceHost then
        pcall(ns.Prot.SyncVengeanceHost)
    end
    local configured = VengeanceConfigured()
    local hosted = configured and ns.Prot and ns.Prot.VengeanceHosted and ns.Prot.VengeanceHosted() == true
    local enabled = configured and not hosted
    local visible = enabled and ns.ClassDisplaysOn()
    if visible and not veng.built and not veng.failed then
        AttachVengeance()
    end
    if hosted then
        veng.pending = false
        veng.hostKind = "prot(flow)"
    end
    if not veng.wrap then return end
    if not S.Locked() then
        if not hosted then PlaceVengeance() end
        if veng.enabled ~= enabled then
            local ok = pcall(function()
                veng.box:SetEnabled(enabled)
                veng.box:SetShown(enabled)
                veng.wrap:SetShown(enabled)
            end)
            if ok then veng.enabled = enabled end
        elseif enabled and not veng.wrap:IsShown() then
            veng.wrap:Show()
        end
    end
    S.Visible(veng.wrap, show and visible and veng.enabled)
end

-- ---------------------------------------------------------------------------------------------
-- Combat decisions: Divine Favor + Holy Shock synergy without static 10-s glow spam.
-- ---------------------------------------------------------------------------------------------
local dec = {}
local function Decide()
    local dfHas = S.Has("divineFavor") or S.Knows("divineFavor") == true
    local dfReady = dfHas and S.Castable("divineFavor")
    local hsReady = S.Knows("holyShock") ~= false and S.Castable("holyShock")
    if dfReady and hsReady then
        dec.state, dec.palette = "FAVOR", "twist"
        dec.leftLit, dec.rightLit = true, true
        dec.glowL, dec.glowR = true, false
        dec.why = "favor+shock"
    elseif hsReady then
        dec.state, dec.palette = "SHOCK", "now"
        dec.leftLit, dec.rightLit = dfReady, true
        dec.glowL, dec.glowR = false, false
        dec.why = "shock:ready"
    else
        dec.state, dec.palette = "WAIT", "wait"
        dec.leftLit, dec.rightLit = dfReady, false
        dec.glowL, dec.glowR = false, false
        dec.why = dfReady and "shock:cd/dfReady" or "shock:cd"
    end
    return dec
end
RS.Decide = Decide

local SAMPLE_DEC = {
    state = "FAVOR", palette = "twist", leftLit = true, rightLit = true, glowL = true, glowR = false,
}

local function BuildVengSample(parent, withChrome)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(C.SIDE, C.H)
    if S.TimedStackFace then
        f.face = S.TimedStackFace(f, {
            size = C.SIDE, fillParent = true, icon = C.VENG_ICON, secs = "24", stacks = 5, barShare = 0.8,
        })
    end
    if withChrome and ns.UI and ns.UI.MoverChrome then
        local cf = CreateFrame("Frame", nil, f)
        cf:SetAllPoints(f)
        cf:SetFrameLevel(f:GetFrameLevel() + 4)
        cf:EnableMouse(true)
        f.chromeFrame = cf
        f.chrome = ns.UI.MoverChrome(cf, {
            label = L.ANCHOR_SIDE_VENG or "Vengeance",
            tabSide = "above",
            tip = L.MOVER_DOCKED_TIP,
        })
    end
    return f
end

local function SyncUnlockVengeance(show)
    if show and not S.inCombat and VengeanceWanted() then
        if not unlockVeng then
            unlockVeng = BuildVengSample(UIParent, true)
            RS.unlockVeng = unlockVeng
            vengSideAnchor.sideTarget, vengSideAnchor.sideChrome = unlockVeng, unlockVeng.chrome
        end
        if unlockVeng then
            local host = VengeanceHost(true)
            local strata = (host and host.GetFrameStrata and host:GetFrameStrata()) or "DIALOG"
            if strata ~= "TOOLTIP" then strata = "DIALOG" end
            if unlockVeng.SetFrameStrata then unlockVeng:SetFrameStrata(strata) end
            local kind = PlaceVengFrame(unlockVeng, true)
            if unlockVeng.chromeFrame then
                local docked = kind ~= "free" and ns.unlocked == true
                unlockVeng.chromeFrame:SetShown(docked)
                unlockVeng.chromeFrame:EnableMouse(docked)
            end
            unlockVeng:Show()
            if ns.unlocked == true and ns.UI and ns.UI.LayMoverTabs then pcall(ns.UI.LayMoverTabs) end
        end
    elseif unlockVeng then
        if unlockVeng.chromeFrame then unlockVeng.chromeFrame:Hide() end
        unlockVeng:Hide()
    end
end

local function SyncUnlockExtras(t, show)
    if not t then return end
    if show then
        t.unlockSeals = t.unlockSeals or {}
        local wantSeal = ns.Twist and ns.Twist.SealSample and ns.SealChipOn and ns.SealChipOn()
        local skey = wantSeal and ((ns.Twist.SampleKey and ns.Twist.SampleKey() or "") .. ":" .. tostring(t.width)) or nil
        for k, f in pairs(t.unlockSeals) do f:SetShown(skey ~= nil and k == skey) end
        if skey then
            if not t.unlockSeals[skey] then
                t.unlockSeals[skey] = ns.Twist.SealSample(t.parent, t.parent, false, t.width, C.H)
            end
            if t.unlockSeals[skey] then t.unlockSeals[skey]:Show() end
        end
    elseif t.unlockSeals then
        for _, f in pairs(t.unlockSeals) do f:Hide() end
    end
end

local function Update(preOn, fromTick)
    if not S.Active(m) then
        if veng.wrap and not S.Locked() then SyncVengeance(false) end
        SyncUnlockVengeance(false)
        return
    end
    local on = preOn ~= nil and preOn or TileOn()
    if not fromTick then
        SyncVengeance(S.inCombat)
        if S.inCombat then SyncUnlockVengeance(false) end
    end
    if not tile and not on then return end
    local t = tile or EnsureTile()
    if not t then return end
    local show = on and S.inCombat
    st.shown = show
    if show then
        if not fromTick then SyncUnlockExtras(t, false) end
        local d = Decide()
        if d.state ~= st.state or d.why ~= st.why then
            st.state, st.why = d.state, d.why
            Say("tile", d.state .. " " .. d.why)
        end
        Paint(t, d)
        if t.procWrap then S.Visible(t.procWrap, true) end
        S.Visible(t.frame, true)
        return
    end
    if t.procWrap then S.Visible(t.procWrap, false) end
    if unlocked and on then
        Paint(t, SAMPLE_DEC)
        SyncUnlockExtras(t, true)
        S.Visible(t.frame, true)
    else
        SyncUnlockExtras(t, false)
        S.Visible(t.frame, false)
        Relay(t)
    end
end
RS.Update = function() return Update() end

function RS.SetUnlocked(on)
    local active = on == true and S.Active(m) and not S.inCombat
    SyncUnlockVengeance(active)
end

anchor.OnUnlock = function(on)
    unlocked = on == true
    if S.inCombat then return end
    local ok, err = pcall(Update)
    if not ok then Fail(err) end
    local okV, errV = pcall(SyncUnlockVengeance, unlocked or ns.unlocked == true)
    if not okV then Fail(errV) end
end

vengSideAnchor.OnUnlock = function(on)
    if S.inCombat then return end
    local ok, err = pcall(SyncUnlockVengeance, on == true or ns.unlocked == true)
    if not ok then Fail(err) end
end

local driver = CreateFrame("Frame")
driver:Hide()
RS.driver = driver
local acc = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc < 0.2 then return end
    acc = 0
    if not (ns.db and S.Active(m) and S.inCombat) then driver:Hide(); return end
    local on = TileOn()
    local ok, err = pcall(Update, on, true)
    if not ok then Fail(err) end
    if not on then driver:Hide() end
end)
local function Drive(on) if on and TileOn() then driver:Show() else driver:Hide() end end

function m.OnOptionCombat()
    Drive(S.inCombat)
    if S.inCombat and not st.shown and TileOn() then Sweeps() end
    local ok, err = pcall(Update)
    if not ok then Fail(err) end
end

function m.WantsEvent(_, event)
    if event == "PLAYER_ENTERING_WORLD" then return true end
    return RS.TileOn()
end

function m.OnEvent(_, event, a1, a2, a3, a4)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not (Plain(a1) and a1 == "player" and Num(a3) and RS.TileOn()) then return end
        local id = a3
        if S.Is("holyShock", id) then
            S.Cast("holyShock")
        elseif S.Is("divineFavor", id) then
            S.Cast("divineFavor")
        else
            return
        end
        if not ns.ClassDisplaysOn() then return end
        Sweeps()
        if S.inCombat then Update() end
    elseif not ns.ClassDisplaysOn() then
        return
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        if TileOn() then
            S.CooldownEvent(a1, a2, a3, a4)
            Sweeps()
            if S.inCombat then Update() end
        end
    elseif event == "PLAYER_DEAD" then
        if S.inCombat then Update() end
    elseif event == "PLAYER_ENTERING_WORLD" then
        Drive(S.inCombat)
        if tile then SyncIcons(tile) end
        Sweeps()
        Update()
    end
end

function m.OnCombat(_, entering)
    Drive(entering)
    if entering then
        Sweeps()
        Update()
        return
    end
    if tile and tile.procPending then AttachFavorProc(tile) end
    Update()
end

function m.OnProfile()
    if not S.Active(m) then
        if veng.wrap and not S.Locked() then SyncVengeance(false) end
        SyncUnlockVengeance(false)
        return
    end
    if tile then
        if tile.procPending then AttachFavorProc(tile) end
        if not S.Locked() then
            tile.Lay()
            anchor.w = tile.width
        end
        SyncIcons(tile)
    elseif TileOn() then
        EnsureTile()
    end
    Update()
    if ns.Twist and ns.Twist.Apply then pcall(ns.Twist.Apply) end
    if ns.Hammer and ns.Hammer.Update then pcall(ns.Hammer.Update) end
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

local function SpellWord(key)
    if S.Knows(key) ~= true then return "unk" end
    local r = S.Ready(key)
    local u, noPower = S.Usable(key)
    if r == "cooling" then return "cd" end
    if u == false then return noPower and "oom" or "no" end
    return r == "ready" and "ok" or "?"
end

local function BoxState(built, failed, pending, why)
    if built then return "built" end
    if failed then return "failed:" .. tostring(why):sub(1, 20) end
    if pending then return "pending" end
    return "none"
end

local function Coord(v) return type(v) == "number" and ("%.0f"):format(v) or "-" end

function m.Check(_, add)
    local db = Db()
    local on, why = TileState()
    add(("hs=%s df=%s veng=%s retDps=%s"):format(
        TF(S.Talent("holyShock")), TF(S.Talent("divineFavor")), TF(S.Talent("vengeance")), TF(RetDpsTalent())))
    add("tile=" .. tostring(db.retShock) .. "/" .. (on == true and "on" or (on == false and "off" or "?"))
        .. (why and (" why=" .. why) or ""))
    if not tile then
        local whyNot = not on and "tileOff" or (not S.Kit() and "noKit") or (S.Locked() and "fight") or "notBuilt"
        add("built=F why=" .. whyNot)
    else
        add(("built=T vis=%s fight=%s plaque=%s/%s"):format(
            Vis(tile.frame), TF(st.shown), tostring(tile.word or "-"), tostring(tile.kind or "-")))
        add(("glowL=%s glowR=%s gateGlow=%d"):format(
            tostring(tile.glowL or "none"), tostring(tile.glowR or "none"), tile.gateGlows and #tile.gateGlows or 0))
        local mx, my = S.MainPlace("PALADIN", true)
        add(("anchor=%s,%s w=%s"):format(Coord(mx), Coord(my), Coord(tile.width)))
    end
    if on == true then
        add(("state=%s why=%s"):format(tostring(st.state), tostring(st.why or "-")))
        add(("cd hs=%s df=%s favor=%s"):format(
            SpellWord("holyShock"), SpellWord("divineFavor"),
            BoxState(tile and tile.procBuilt, tile and tile.procFailed, tile and tile.procPending, st.procWhy)))
    end
    if on == true or VengeanceWanted() or veng.built then
        local hosted = VengeanceWanted() and ns.Prot and ns.Prot.VengeanceHosted and ns.Prot.VengeanceHosted() == true
        local stateStr = hosted and "hosted" or BoxState(veng.built, veng.failed, veng.pending, st.vengWhy)
        local visStr
        if hosted then
            local vVis = ns.Prot and ns.Prot.VengeanceVisible and ns.Prot.VengeanceVisible() == true
            visStr = vVis and "T" or "F"
        else
            visStr = Vis(veng.wrap)
        end
        add(("veng=%s/%s host=%s en=%s vis=%s"):format(
            db.retVengeance ~= false and "on" or "off",
            stateStr,
            tostring(veng.hostKind or "-"),
            TF(veng.enabled == true or hosted), visStr))
    end
    if errors > 0 then add("errors=" .. errors) end
end

-- Sample for Options Tile look, Retribution stage, and ClassGuide.
function RS.Sample(parent, withSeal)
    local K = S.Kit()
    if not K then return nil end
    local f = CreateFrame("Frame", nil, parent)
    local holder = CreateFrame("Frame", nil, f)
    holder:SetSize(C.W, C.H)
    local t = BuildTile(holder, true)
    if not t then return nil end
    local vengSample = BuildVengSample(f)
    local sealSamples = {}
    local function Refresh()
        t.glowPrevK, t.layKind = nil, nil
        Paint(t, SAMPLE_DEC)
        local gap = S.GlowRoom(C.ICON, C.H)
        local wantVeng = Db().retVengeance ~= false
        vengSample:SetShown(wantVeng)
        local wantSeal = withSeal and ns.Twist and ns.Twist.SealSample and Db().sealChip ~= false
        local leftPad, topPad = 0, 0
        if wantSeal and Db().sealStyle == "caption" then
            topPad = ns.Twist.SealTopHeight(t.width)
        elseif wantSeal then
            local sc = math.max(0.6, math.min(2.5, tonumber(Db().sealScale) or 1))
            local base = Db().sealStyle == "column" and 22 or 56
            leftPad = base * sc + (ns.Twist.SideGap and ns.Twist.SideGap() or 6)
        end
        holder:ClearAllPoints()
        holder:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", leftPad, 0)
        local skey = wantSeal and ((ns.Twist.SampleKey and ns.Twist.SampleKey() or "") .. ":" .. tostring(t.width)) or nil
        for k, sf in pairs(sealSamples) do sf:SetShown(skey ~= nil and k == skey) end
        if skey then
            if not sealSamples[skey] then
                sealSamples[skey] = ns.Twist.SealSample(f, holder, false, t.width, C.H)
            end
            if sealSamples[skey] then sealSamples[skey]:Show() end
        end
        local rightPad = 0
        if wantVeng then
            vengSample:ClearAllPoints()
            vengSample:SetPoint("LEFT", holder, "RIGHT", gap, 0)
            rightPad = gap + C.SIDE
        end
        f:SetSize(leftPad + t.width + rightPad, C.H + topPad)
    end
    Refresh()
    f.tile, f.veng, f.Refresh = t, vengSample, Refresh
    return f
end

return RS
