-- RetShock.lua: Combat tile for 21/0/30 Holy Shock Retribution Paladins in WoW Forever (Interface 16001).
--
-- Strictly dynamic synergy & state cues (no static 6-s button clutter):
--   * The card's word and picture:
--       1. CRIT (native HELPFUL|PLAYER AuraContainer on 20216, filled emerald): Divine Favor (2 min CD, 100% crit on the next
--          Holy Shock) is up, Holy Shock now.
--       2. FAVOR (filled gold) when both Divine Favor and Holy Shock are ready (holy_shock.apl.siml synergy).
--       3. SHOCK (calm hollow gold) when Holy Shock (1311606/20473/20929/20930, 10 s category CD) is ready alone.
--       4. the spell waited for, gray, while Holy Shock cools.
--   * At its left the active seal (Twist.lua HIVECombatSealRoot), at its right native Vengeance (20050, 30 s, 1-5 stacks) over a
--     gray place of its own: one row, as wide on either side.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L

local RS = {}
ns.RetShock = RS

local C = {
    TICK = 0.1,
    SHOCK_CD = 10,
    FAVOR_CD = 120,
    W = S.CARD.T,
    H = S.CARD.H,
    ICON = S.CARD.W,
    SIDE = S.CARD.FIELD,
    PLATE_W = S.CARD.W,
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
---@secret-guard v accessible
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
    return S.CARD.W + 2 * (S.CARD.FIELD + S.CardRoom())
end

local tile, unlocked

function RS.Size()
    if tile and tile.width then return tile.width, C.H end
    return CalcWidth(), C.H
end

local function SetSpellTex(field, id, fallback) S.Picture(field.icon, id, fallback) end

-- ---------------------------------------------------------------------------------------------
-- Native HELPFUL|PLAYER overlay for Divine Favor (20216): CRIT SHOCK + glow on Holy Shock.
-- ---------------------------------------------------------------------------------------------
local function GateGlow(t, owner, b, field)
    local host = CreateFrame("Frame", nil, owner, "DisableUntrustedLayoutScriptsTemplate")
    host:SetAllPoints(field)
    host:SetFrameLevel(field:GetFrameLevel() + 3)
    local _, pick = S.CardGlow(host, b and b.AddAuraShownAnimation and b or nil, field)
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
        wrap:SetSize(C.PLATE_W, S.CARD.HEAD)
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
                S.HeadFill(face, K.PLAQUES.twist, "CRIT SHOCK", "picture")
                S.HeadPicture(face, C.SHOCK_ICON)
                GateGlow(t, face, b, t.main)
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

-- One piece with the field at its left, or a field of its own (want: "level", "low", "right": its neighbour stands there, or "none"). It is in the game's
-- button: set out of a fight, and only where it changed.
local function JoinVengeance(want)
    veng.want = want or veng.want or "none"
    local face, on = veng.face, veng.want ~= "none"
    if not (face and face.cell) or (veng.joint or "none") == veng.want then return end
    local Kit = S.Kit()
    local ok = true
    if veng.want == "right" or veng.joint == "right" then
        ok = pcall(Kit.Join, face.cell, face.frame, veng.want == "right" and "right" or nil, true)
    end
    if ok then ok = pcall(Kit.JoinLeft, face.cell, face.frame, on and veng.want ~= "right", veng.want == "level") end
    if ok and veng.want == "right" then ok = pcall(Kit.Join, face.cell, face.frame, "right", true) end
    if ok then veng.joint = veng.want end
end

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
        wrap:SetSize(C.SIDE, C.SIDE)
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
                local obj = S.TimedStackFace(b, { size = C.SIDE, fillParent = true, foot = true, clockAbove = true, art = S.VENGEANCE_ART })
                S.BindTimedStack(b, obj, { min = 1, max = 5 })
                veng.face = obj
                JoinVengeance()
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

local vengSideAnchor = S.SideAnchor("retShockVeng", L.ANCHOR_SIDE_VENG, 110, -190, C.SIDE, C.SIDE, m, function()
    return MyClass() == "PALADIN" and VengeanceWanted()
end)
RS.vengSideAnchor = vengSideAnchor

local function SoloSealGap()
    local db = Db()
    local gap = 6
    local k = math.max(0.6, math.min(2.5, tonumber(db.sealScale) or 1))
    -- HIVECombatSealRoot stays as wide as a field; the label draws that times k, the caption 112 at any size. Match the 6 px clearance of /hc unlock exactly.
    local visW = db.sealStyle == "caption" and 112 or C.SIDE * k
    return gap + math.ceil((visW - C.SIDE) / 2)
end

local function VengeanceHost(forUnlock)
    if TileOn() then
        local f = (tile and tile.frame) or S.AnchorFrame(anchor)
        return f, "retShock", S.CardRoom(), true
    end
    if ns.TwistOn and ns.TwistOn() then
        local mv = forUnlock and ns.Twist and ns.Twist.MoverFrame and ns.Twist.MoverFrame() or nil
        local f = (mv and mv:IsShown()) and mv or _G.HIVECombatTwist
        local gap = (ns.Twist and ns.Twist.SideGap and ns.Twist.SideGap()) or S.GlowRoom(C.ICON, C.H)
        return f, "twist", gap, true
    end
    if ns.Prot and ns.Prot.VengeanceDock then
        local pf, pgap, _, strike = ns.Prot.VengeanceDock(forUnlock)
        if pf then return pf, "prot", pgap, false, strike end
    end
    if ns.SealChipOn and ns.SealChipOn() then
        local mv = forUnlock and ns.Twist and ns.Twist.MoverFrame and ns.Twist.MoverFrame() or nil
        if mv and mv:IsShown() then return mv, "solo", 6, false end
        return _G.HIVECombatSealRoot, "solo", SoloSealGap(), false
    end
    return S.AnchorFrame(vengSideAnchor), "free", 0, false
end

vengSideAnchor.topExtra = function() return S.CARD.HEAD end
vengSideAnchor.noHost = function()
    local host, kind = VengeanceHost(true)
    return not host or kind == "free"
end

local function PlaceVengFrame(frame, forUnlock)
    if not frame or S.Locked() then return "none" end
    local sc = (ns.TwistScale and ns.TwistScale()) or 1
    if frame.SetScale then frame:SetScale(sc) end
    local side = S.SideDockMode and S.SideDockMode("retShockVeng") or "balanced"
    local host, kind, gap, hasSealLeft, strike = VengeanceHost(forUnlock)
    frame:ClearAllPoints()
    if side == "free" or kind == "free" or not host then
        local sf = S.AnchorFrame(vengSideAnchor)
        frame:SetPoint("CENTER", sf, "CENTER", 0, 0)
        return "free"
    end
    -- In the twist tile's own row as high as its fields; anywhere else its own size.
    local row = kind == "twist" or kind == "retShock"
    local fields = row and ns.Twist and ns.Twist.Fields and side ~= "left" and ns.Twist.Fields() or nil
    frame:SetSize(fields and fields.v or C.SIDE, fields and fields.h or C.SIDE)
    local room = forUnlock and type(rawget(host, "hpRoom")) == "table" and rawget(host, "hpRoom") or nil
    if side == "left" then
        local sealW = (hasSealLeft and ns.Twist and ns.Twist.SealLeftWidth and ns.Twist.SealLeftWidth()) or 0
        local roomL = (room and room[1]) or 0
        if (kind == "retShock" or kind == "prot") and roomL == 0 then
            -- At another card: past the field at its left and what stands there already, one piece with it.
            local x, y = S.CardEdge("left")
            if kind == "prot" then
                -- Without a field at that side of it the card's own place there is empty.
                if strike ~= "left" then x = C.SIDE end
                x = x - (gap - S.CardRoom())
            end
            frame:SetPoint("RIGHT", host, "LEFT", x - sealW, y)
            return kind, S.CardRoom() < 0, "right"
        end
        local leftOff = roomL > 0 and math.max(gap + sealW, roomL + 6) or (gap + sealW)
        frame:SetPoint("RIGHT", host, "LEFT", -leftOff, 0)
        return kind
    end
    local roomR = (room and room[2]) or 0
    local rightOff = roomR > 0 and math.max(gap, roomR + 6) or gap
    -- An unlocked tile's room has the row's gap already.
    if row and roomR == 0 and ns.Twist then
        if fields and frame == veng.wrap then
            local on, level = ns.Twist.PlaceVengeance(frame, host)
            return kind, on, level
        end
        rightOff = ns.Twist.RowGap()
    end
    -- At another card: a field of it, one piece with it.
    if kind == "prot" and roomR == 0 then
        local x, y = S.CardEdge("right")
        -- Past the field and the shield a Protection paladin has there.
        x = x + gap - S.CardRoom() + (strike == "right" and C.SIDE + S.CardRoom() or 0)
        frame:SetPoint("LEFT", host, "RIGHT", x, y)
        return kind, S.CardRoom() < 0, true
    end
    frame:SetPoint("LEFT", host, "RIGHT", rightOff, fields and fields.y or 0)
    return kind
end

-- Whether Vengeance stands at the right of Holy Shock's card.
function RS.CardDocked()
    local side = S.SideDockMode("retShockVeng")
    return VengeanceWanted() and side ~= "left" and side ~= "free"
end
-- Vengeance has its place at the right of the twist tile: the row keeps a gray one there (TwistJudge.lua).
function RS.TwistDocked()
    local side = S.SideDockMode("retShockVeng")
    if not VengeanceWanted() or side == "left" or side == "free" then return false end
    local _, kind = VengeanceHost()
    return kind == "twist"
end

local unlockVeng
local function PlaceVengeance()
    if S.Locked() or not ns.ClassDisplaysOn() then return end
    local hosted = VengeanceWanted() and ns.Prot and ns.Prot.VengeanceHosted and ns.Prot.VengeanceHosted() == true
    if hosted then
        veng.hostKind = "prot(flow)"
    elseif veng.wrap then
        local on, level
        veng.hostKind, on, level = PlaceVengFrame(veng.wrap, false)
        JoinVengeance(on and (level == "right" and "right" or level and "level" or "low") or "none")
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

-- The card's spell and the gray place beside it: a spell's picture can come a moment after login.
local function SyncIcons(t)
    if not t then return end
    if S.CARD.ROW then
        SetSpellTex(t.main, C.FAVOR_ICON, C.SHOCK_ICON)
        SetSpellTex(t.card.hpMate, C.SHOCK_ICON, C.FAVOR_ICON)
        t.main.hpShown, t.card.hpMate.hpShown = "divineFavor", "holyShock"   -- which cooldown darkens which (S.Lit)
        t.main.hpAway = t.spell ~= "divineFavor"
        t.glowPrevK = nil   -- the brackets with it
    elseif t.spell ~= "divineFavor" then SetSpellTex(t.main, C.SHOCK_ICON, C.FAVOR_ICON) else SetSpellTex(t.main, C.FAVOR_ICON, C.SHOCK_ICON) end
    SetSpellTex(t.side, C.VENG_ICON, C.FAVOR_ICON)
end

local function BuildTile(parent, isSample)
    local K = S.Kit()
    if not K then return nil end
    local t = { parent = parent, isSample = isSample }
    -- Holy Shock's card; at its right Vengeance's place, gray until the game draws the buff over it, as wide as the seal's
    -- display at the left.
    S.CardOnly(t, { own = { divineFavor = true, [C.FAVOR_ICON] = true }, keep = C.FAVOR_ICON, mate = C.SHOCK_ICON })
    t.sealed, t.side = true, S.Field(parent, S.CARD.FIELD)
    S.CardShape(t.side)
    S.Lit(t.side, false)

    t.plates = {}
    for _, kind in ipairs({ "wait", "now", "twist", "swing" }) do
        local plate, text = S.Head(parent, K.PLAQUES[kind], "")
        plate:SetFrameLevel(parent:GetFrameLevel() + 6)
        plate:Hide()
        t.plates[kind] = { plate = plate, text = text }
    end

    function t.Lay()
        local w = S.CardLay(t)
        -- The seal's display at its left, one piece with it.
        if ns.Twist and ns.Twist.Seam then
            t.seam = t.seam or ns.Twist.Seam(parent)
            t.seam:SetFrameLevel(ns.Twist.SeamLevel(parent))
            ns.Twist.PlaceSeam(t.seam, parent)
        end
        t.side:SetShown(not isSample and RS.CardDocked())
        if ns.Twist and ns.Twist.PlaceVengeance then K.JoinLeft(t.side.hpCell, t.side, ns.Twist.PlaceVengeance(t.side, parent)) end
        PlaceVengeance()
        return w
    end
    t.Lay()
    SyncIcons(t)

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
    if t.word ~= d.state or t.wordSpell ~= d.spell then
        local p = t.plates[kind]
        p.text.hpFull = nil
        p.text:SetText(S.HeadWord(d.state, d.spell))
        if K and K.FitPlaque then K.FitPlaque(p.text) end
        t.word, t.wordSpell = d.state, d.spell
    end
    local spell = d.spell or "holyShock"
    if t.spell ~= spell then
        t.spell = spell
        SyncIcons(t)
    end
    S.Lit(t.main, d.lit == true)
    Relay(t)
    SyncGateGlows(t)
    local glowKind, color = S.GlowKind(), S.GlowColor()
    if t.glowPrev ~= d.glow or t.glowPrevK ~= glowKind or t.glowPrevC ~= color then
        t.glow = d.glow and glowKind or "none"
        t.main.glow(t.glow, color)
        t.glowPrev, t.glowPrevK, t.glowPrevC = d.glow, glowKind, color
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
    S.Visible(f, false)   -- unseen until it is built: a build that breaks off leaves no black field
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

-- After a fight it stays as long as the twist row does.
RS.ShowVengeance = SyncVengeance

-- ---------------------------------------------------------------------------------------------
-- Combat decisions: Divine Favor + Holy Shock synergy without static 10-s glow spam.
-- ---------------------------------------------------------------------------------------------
local dec = {}
local function Decide()
    local dfHas = S.Has("divineFavor") or S.Knows("divineFavor") == true
    local dfReady = dfHas and S.Castable("divineFavor")
    local hsReady = S.Knows("holyShock") ~= false and S.Castable("holyShock")
    dec.spell, dec.lit, dec.glow = "holyShock", hsReady, false
    if dfReady and hsReady then
        dec.state, dec.palette, dec.spell, dec.glow = "FAVOR", "twist", "divineFavor", true
        dec.why = "favor+shock"
    elseif hsReady then
        dec.state, dec.palette = "SHOCK", "now"
        dec.why = "shock:ready"
    else
        dec.state, dec.palette = "WAIT", "wait"
        dec.why = dfReady and "shock:cd/dfReady" or "shock:cd"
    end
    -- This is the damage cue. Holy's healing tile has its own rules.
    if hsReady and S.TargetEnemy() == false then
        dec.palette, dec.lit, dec.glow, dec.why = "wait", false, false, "noEnemy"
    elseif hsReady and S.Far("holyShock") then
        dec.palette, dec.lit, dec.glow, dec.why = "wait", false, false, "shock:range"
    end
    return dec
end
RS.Decide = Decide

local SAMPLE_DEC = { state = "FAVOR", palette = "twist", spell = "divineFavor", lit = true, glow = true }

local function BuildVengSample(parent, withChrome)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(C.SIDE, C.SIDE)
    if S.TimedStackFace then
        f.face = S.TimedStackFace(f, {
            size = C.SIDE, fillParent = true, art = S.VENGEANCE_ART, clockAbove = true, secs = "24", stacks = 5, barShare = 0.8, foot = true,
        })
    end
    if withChrome and ns.UI and ns.UI.MoverChrome then
        local cf = CreateFrame("Frame", nil, f)
        cf:SetAllPoints(f)
        cf:SetFrameLevel(f:GetFrameLevel() + 4)
        cf:EnableMouse(true)
        f.chromeFrame = cf
        f.chrome = ns.UI.MoverChrome(cf, {
            label = L.ANCHOR_SIDE_VENG or "Vengeance", over = vengSideAnchor.topExtra,
            tabSide = "above",
            tip = L.MOVER_DOCKED_TIP,
        })
    end
    return f
end

-- Its picture on a sample of the twist row (Twist.lua, T.Sample).
function RS.VengeanceFace(parent) return BuildVengSample(parent) end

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
        if t.procWrap then S.Visible(t.procWrap, d.lit == true) end   -- CRIT needs a castable shock in reach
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
        if S.inCombat then Update() end
    elseif not ns.ClassDisplaysOn() then
        return
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        if TileOn() then
            S.CooldownEvent(a1, a2, a3, a4)
            if S.inCombat then Update() end
        end
    elseif event == "PLAYER_DEAD" then
        if S.inCombat then Update() end
    elseif event == "PLAYER_ENTERING_WORLD" then
        Drive(S.inCombat)
        if tile then SyncIcons(tile) end
        Update()
    end
end

function m.OnCombat(_, entering)
    Drive(entering)
    if entering then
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
        add(("spell=%s glow=%s gateGlow=%d place=%s"):format(tostring(tile.spell or "-"),
            tostring(tile.glow or "none"), tile.gateGlows and #tile.gateGlows or 0, Vis(tile.side)))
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
        local wantVeng = Db().retVengeance ~= false
        vengSample:SetShown(wantVeng)
        local wantSeal = withSeal and ns.Twist and ns.Twist.SealSample and Db().sealChip ~= false
        local leftPad, topPad = 0, 0
        if wantSeal and Db().sealStyle == "caption" then
            topPad = ns.Twist.SealTopHeight(t.width)
        elseif wantSeal then
            leftPad = ns.Twist.SealLeftWidth()
        end
        local wing = math.max(leftPad, wantVeng and ns.Twist.RowGap() + C.SIDE or 0)
        holder:ClearAllPoints()
        holder:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", wing, 0)
        local skey = wantSeal and ((ns.Twist.SampleKey and ns.Twist.SampleKey() or "") .. ":" .. tostring(t.width)) or nil
        for k, sf in pairs(sealSamples) do sf:SetShown(skey ~= nil and k == skey) end
        if skey then
            if not sealSamples[skey] then
                sealSamples[skey] = ns.Twist.SealSample(f, holder, false, t.width, C.H)
            end
            if sealSamples[skey] then sealSamples[skey]:Show() end
        end
        if wantVeng then
            local face, on, level = rawget(vengSample, "face"), ns.Twist.PlaceVengeance(vengSample, holder)
            if face and face.cell then S.Kit().JoinLeft(face.cell, face.frame, on, level) end
        end
        f:SetSize(t.width + 2 * wing, C.H + topPad)
    end
    Refresh()
    f.tile, f.veng, f.Refresh = t, vengSample, Refresh
    return f
end

return RS
