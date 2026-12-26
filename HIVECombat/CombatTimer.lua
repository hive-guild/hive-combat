-- CombatTimer.lua: optional fight-duration timer for all 9 classes in WoW Forever (Interface 16001).
--
-- Off by default (db.combatTimer = false). Tracks the duration of the current fight from
-- PLAYER_REGEN_DISABLED / PLAYER_REGEN_ENABLED, persists the fight start timestamp in HIVECombatDB
-- for mid-combat /reload recovery (with wall-clock sanity check + C_DamageMeter fallback), renders
-- tabular digits that do not jitter in the Signal design (panel or text only), reads no secret
-- values and uses no CPU when idle out of combat. It integrates into Unlock mode, Sizes
-- and /hc check.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L

local CT = {}
ns.CombatTimer = CT

local C = {
    H = 28,
    PANEL_W = 104,
    PANEL_W_TENTHS = 116,
    PANEL_W_HOURS = 124,
    MIN_W = 80,
    MIN_W_TENTHS = 96,
    MIN_W_HOURS = 96,
    BOX = 18,
    BOX_X = 5,
    CROP = 0.08,
    PAD_ICON = 27,
    PAD_R = 5,
    HOLD_SECS = 5,
    WALL_DRIFT_MAX = 5,
    TICK_COMBAT = 0.1,
    TICK_TENTHS = 0.05,
    TICK_HOLD = 0.25,
    TIME_SIZE = (ns.UI and ns.UI.TYPE and ns.UI.TYPE.STATUS) or 18,
    MIN_TIME_SIZE = (ns.UI and ns.UI.TYPE and ns.UI.TYPE.CLOCK) or 20,
    ICON = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    SAMPLE_SECS = 102.4,
    DEFAULT_X = 0,
    DEFAULT_Y = 140,
}
CT.CONST = C

S.Text({
    CT_PAGE_SUB = { "How long the fight has lasted", "Wie lange der Kampf schon dauert" },
    CT_STYLE = { "Style", "Stil" },
    CT_STYLE_TIP = { "", "" },
    CT_STYLE_PANEL = { "Box & Icon", "Box & Symbol" },
    CT_STYLE_MIN = { "Text Only", "Nur Text" },
    CT_TENTHS = { "Tenths of a Second", "Zehntelsekunden" },
    CT_TENTHS_TIP = { "01:24.3 instead of 01:24.", "01:24,3 statt 01:24." },
    CT_OOC = { "After Combat", "Nach dem Kampf" },
    CT_OOC_TIP = {
        "5 Seconds keeps the final time up for a moment.",
        "5 Sekunden lässt die Endzeit noch kurz stehen.",
    },
    CT_OOC_HIDE = { "Hide", "Ausblenden" },
    CT_OOC_HOLD = { "5 Seconds", "5 Sekunden" },
    CT_OOC_ALWAYS = { "Always", "Immer" },
})

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
}

local m = S.Module({
    key = "combatTimer",
    classes = nil,
    defaults = {
        combatTimer = false,
        combatTimerStyle = "panel",
        combatTimerTenths = false,
        combatTimerOoc = "hold",
        combatTimerScale = 1,
    },
    events = EVENTS,
})
CT.module = m
S.Want(EVENTS)

local function ReadDb()
    if ns.db then return ns.db end
    local raw = _G.HIVECombatDB
    if type(raw) == "table" then return raw end
    return {}
end
---@secret-guard v accessible
local function Num(v) return Plain(v) and type(v) == "number" end
local function Enabled(db) return (db or ReadDb()).combatTimer == true and not ns.WarningsOnly(db) end
local function Style(db)
    return (db or ReadDb()).combatTimerStyle == "minimal" and "minimal" or "panel"
end
local function Tenths(db) return (db or ReadDb()).combatTimerTenths == true end
local function OocMode(db)
    local v = (db or ReadDb()).combatTimerOoc
    if v == "hide" or v == "always" then return v end
    return "hold"
end
local function TimerScale(db)
    local d = db or ReadDb()
    local elem = tonumber(d.combatTimerScale) or 1
    if elem < 0.5 then elem = 0.5 elseif elem > 2.5 then elem = 2.5 end
    local glob = tonumber(d.globalScale) or 1
    if glob < 0.5 then glob = 0.5 elseif glob > 2 then glob = 2 end
    return glob * elem
end
local function WallNow()
    local fn = _G.time
    if type(fn) ~= "function" then return nil end
    local ok, t = pcall(fn)
    if ok and Num(t) and t > 0 then return t end
    return nil
end

local TWO_DIGIT = {}
for i = 0, 59 do TWO_DIGIT[i] = (i < 10 and "0" or "") .. tostring(i) end
local fmtLastTotal, fmtLastStr

local function FormatTime(secs, tenths)
    local s = tonumber(secs) or 0
    if s ~= s or s < 0 then s = 0 end
    if s >= 3600 then
        local total = math.floor(s + 1e-6)
        local h = math.floor(total / 3600)
        local rem = total % 3600
        return tostring(h) .. ":" .. TWO_DIGIT[math.floor(rem / 60)] .. ":" .. TWO_DIGIT[rem % 60]
    end
    if tenths then
        local totalTenths = math.floor(s * 10 + 1e-6)
        local mins = math.floor(totalTenths / 600)
        local rem = totalTenths % 600
        local sec = math.floor(rem / 10)
        local d = rem % 10
        local dot = L.NUMBER_DOT or "."
        local mStr = TWO_DIGIT[mins] or tostring(mins)
        return mStr .. ":" .. TWO_DIGIT[sec] .. dot .. tostring(d)
    end
    local total = math.floor(s + 1e-6)
    if total == fmtLastTotal then return fmtLastStr end
    local mins = math.floor(total / 60)
    local mStr = TWO_DIGIT[mins] or tostring(mins)
    local out = mStr .. ":" .. TWO_DIGIT[total % 60]
    fmtLastTotal, fmtLastStr = total, out
    return out
end
CT.FormatTime = FormatTime

local function FrameWidth(style, tenths, secs)
    local hours = (tonumber(secs) or 0) >= 3600
    if style == "minimal" then
        if hours then return C.MIN_W_HOURS end
        return tenths and C.MIN_W_TENTHS or C.MIN_W
    end
    if hours then return C.PANEL_W_HOURS end
    return tenths and C.PANEL_W_TENTHS or C.PANEL_W
end

local function ReadSessionDuration()
    local dm = _G.C_DamageMeter
    local stEnum = _G.Enum and _G.Enum.DamageMeterSessionType
    if not (dm and type(dm.GetSessionDurationSeconds) == "function" and stEnum and stEnum.Current ~= nil) then
        return nil
    end
    local ok, dur = pcall(dm.GetSessionDurationSeconds, stEnum.Current)
    if ok and Num(dur) and dur > 0 and dur < 86400 then return dur end
    return nil
end

local function PlayerInCombat()
    if S.inCombat then return true end
    local fn = _G.UnitAffectingCombat
    if type(fn) == "function" then
        local ok, inC = pcall(fn, "player")
        if ok and Plain(inC) and inC == true then return true end
    end
    return false
end

local function SaveCombatStart(startedAt)
    if not ns.db then return end
    if not (Num(startedAt) and startedAt ~= 0) then
        ns.db.combatTimerSavedStart = 0
        ns.db.combatTimerSavedWall = 0
        return
    end
    local wallNow = WallNow()
    local elapsed = math.max(0, ns.Now() - startedAt)
    local startWall = wallNow and math.floor(wallNow - elapsed + 0.5) or 0
    ns.db.combatTimerSavedStart = startedAt
    ns.db.combatTimerSavedWall = startWall > 0 and startWall or 0
end

local function ClearCombatStart()
    if not ns.db then return end
    ns.db.combatTimerSavedStart = 0
    ns.db.combatTimerSavedWall = 0
end

local function ResolveStartTime(now, db)
    local d = db or ReadDb()
    local savedStart = d.combatTimerSavedStart
    if Num(savedStart) and savedStart ~= 0 then
        local elapsed = now - savedStart
        if elapsed > 0 and elapsed < 86400 then
            local savedWall = d.combatTimerSavedWall
            local wallNow = WallNow()
            local wallOk = true
            if Num(savedWall) and savedWall > 0 and wallNow then
                local wallElapsed = wallNow - savedWall
                if wallElapsed < -C.WALL_DRIFT_MAX or math.abs(wallElapsed - elapsed) > C.WALL_DRIFT_MAX then
                    wallOk = false
                end
            end
            if wallOk then return savedStart, "saved" end
        end
    end
    local dur = ReadSessionDuration()
    if dur then return now - dur, "dm" end
    return now, "now"
end

local st = {
    inCombat = false,
    startedAt = nil,
    endedAt = 0,
    elapsed = 0,
    lastDuration = nil,
    holding = false,
    holdUntil = 0,
    unlocked = false,
    wasEnabled = nil,
    lockedResume = false,
    resumeSrc = "-",
    stateLabel = "idle",
}
CT.state = st

local anchor = S.Anchor("combatTimer", L.MOD_TIMER, C.DEFAULT_X, C.DEFAULT_Y, C.PANEL_W, C.H)
anchor.module = m
anchor.scaleKey = "combatTimerScale"
anchor.maxWidth = C.PANEL_W_HOURS
anchor.free = true
anchor.enabled = function() return Enabled() end
local function ExpectedWidth(db)
    local d = db or ReadDb()
    local secs = 0
    if st.unlocked then
        secs = C.SAMPLE_SECS
    elseif st.inCombat then
        secs = st.elapsed or 0
    elseif OocMode(d) == "always" then
        secs = st.lastDuration or 0
    elseif OocMode(d) == "hold" and st.holding then
        secs = st.lastDuration or st.elapsed or 0
    end
    return FrameWidth(Style(d), Tenths(d), secs)
end
anchor.dockSize = function() return ExpectedWidth(), C.H end
CT.anchor = anchor

local ui = { frame = nil, face = nil, driver = nil, acc = 0 }
CT.ui = ui

-- One run of tabular figures. Measure a stable reference only when the format or scale changes.
local function BuildFace(parent, opts)
    opts = opts or {}
    local UI = ns.UI
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)

    local slab = UI.Slab(f, { alpha = UI.INK_ALPHA.hud, rule = true, sheen = true })

    local box = CreateFrame("Frame", nil, f)
    box:SetSize(C.BOX, C.BOX)
    box:SetPoint("LEFT", f, "LEFT", C.BOX_X, 0)
    UI.Fill(box, "BACKGROUND", UI.COLOR.key):SetAllPoints(box)
    local icon = box:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", box, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -1, 1)
    icon:SetTexture(C.ICON)
    icon:SetTexCoord(C.CROP, 1 - C.CROP, C.CROP, 1 - C.CROP)
    UI.Unsnap(icon)

    icon:SetAlpha(0.85)
    local textArea = CreateFrame("Frame", nil, f)
    local timeText = textArea:CreateFontString(nil, "OVERLAY")
    timeText:SetJustifyH("LEFT")
    timeText:SetShadowOffset(0, 0)
    if timeText.SetWordWrap then timeText:SetWordWrap(false) end

    if opts.pop ~= false then
        UI.AddPop(f)
    end

    local face = {
        frame = f, slab = slab, iconBox = box, icon = icon,
        textArea = textArea, time = timeText, displayText = "00:00",
    }

    local function Layout(self, style, scale)
        local panel = (style ~= "minimal")
        if self._layoutStyle ~= style then
            slab.key:SetShown(panel)
            slab.ink:SetShown(panel)
            if slab.rule then slab.rule:SetShown(panel) end
            if slab.sheen then slab.sheen:SetShown(panel) end
            box:SetShown(panel)
            textArea:ClearAllPoints()
            if panel then
                textArea:SetPoint("TOPLEFT", f, "TOPLEFT", C.PAD_ICON, 0)
                textArea:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -C.PAD_R, 0)
            else
                textArea:SetAllPoints(f)
            end
        end
        self._layoutStyle, self._scale = style, scale
        local size = panel and C.TIME_SIZE or C.MIN_TIME_SIZE
        ns.SetFont(timeText, size, panel and "" or "OUTLINE", ns.TIMER_FONT, true)
        -- The outline on a bare timer supplies the contrast. A second shadow
        -- would fill in the counters, especially when the UI is scaled down.
        timeText:SetText((self.displayText:gsub("%d", "8")))
        local px = UI.PixelSize(parent)
        local half = math.floor(UI.TextWidth(timeText) / (2 * px) + 0.5) * px
        local y = UI.FigureDrop(size, timeText:GetFont())
        timeText:ClearAllPoints()
        timeText:SetPoint("LEFT", textArea, "CENTER", -half, math.floor(y / px + 0.5) * px)
        timeText:SetText(self.displayText)
    end

    function face:ApplyTone(active)
        local toneKey = active and "run" or "wait"
        if self.hpTone == toneKey then return end
        self.hpTone = toneKey
        local tone = UI.Tone(toneKey, "wait")
        UI.Tint(timeText, active and UI.COLOR.text or (tone and tone.text or UI.COLOR.dim))
    end

    function face:Paint(secs, active, style, tenths)
        self:ApplyTone(active)
        local s = tonumber(secs) or 0
        if s ~= s or s < 0 then s = 0 end
        local hours = s >= 3600
        local decimal = not hours and tenths and (L.NUMBER_DOT or ".") or nil
        local bucket = decimal and math.floor(s * 10 + 1e-6) or math.floor(s + 1e-6)
        local scale = parent.GetEffectiveScale and parent:GetEffectiveScale() or 1
        local formatChanged = self._decimal ~= decimal or self._hours ~= hours
        local change = formatChanged or self._bucket ~= bucket
        local layout = formatChanged or self._layoutStyle ~= style or self._scale ~= scale
        if change then
            self._bucket, self._decimal, self._hours = bucket, decimal, hours
            local txt = FormatTime(s, tenths)
            layout = layout or #txt ~= #self.displayText
            self.displayText = txt
        end
        if layout then
            Layout(self, style, scale)
        elseif change then
            timeText:SetText(self.displayText)
        end
        return FrameWidth(style, tenths, s)
    end

    function face:RefreshFonts()
        if self._layoutStyle then Layout(self, self._layoutStyle, self._scale) end
    end
    return face
end

local function PlaceFromRaw(f, db)
    local scale = TimerScale(db)
    local x = Num(db.combatTimerX) and db.combatTimerX or C.DEFAULT_X
    local y = Num(db.combatTimerY) and db.combatTimerY or C.DEFAULT_Y
    f:SetScale(scale)
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", ns.TwistUnits(x), ns.TwistUnits(y))
end

local function EnsureFrame()
    if ui.frame then return ui.frame end
    local f = S.AnchorFrame(anchor)
    f:SetFrameStrata("MEDIUM")
    if not ns.db then PlaceFromRaw(f, ReadDb()) end
    ui.face = BuildFace(f)
    f:Hide()
    ui.frame = f
    return f
end

local function ReflowTimerDocks()
    local u = ns.UI and ns.UI.Unlock
    if not u then return end
    if ns.LayoutDocked and ns.LayoutDocked("combatTimer") then
        if u.ReflowDocks then
            pcall(u.ReflowDocks)
        elseif u.PropagateDocks and not S.Locked() then
            local docks = ReadDb().anchorDocks
            local dock = type(docks) == "table" and docks.combatTimer
            pcall(u.PropagateDocks, type(dock) == "table" and dock.target or "combatTimer")
        end
    elseif ns.unlocked and not S.Locked() and u.PropagateDocks then
        pcall(u.PropagateDocks, "combatTimer")
    end
end

local function ResizeFrame(w, noReflow)
    if not (Num(w) and w > 0) then return end
    local changed = anchor.w ~= w or (ui.frame ~= nil and ui.frameW ~= w)
    anchor.w = w
    if ui.frame and ui.frameW ~= w then
        ui.frameW = w
        ui.frame:SetSize(w, C.H)
    end
    if changed then
        if anchor.mover and not S.Locked() then
            anchor.mover:SetSize(w, C.H)
        end
        if not noReflow then ReflowTimerDocks() end
        if ns.unlocked and not S.Locked() and ns.UI and ns.UI.LayMoverTabs then
            pcall(ns.UI.LayMoverTabs)
        end
    end
end

local function StopDriver()
    ui.acc = 0
    if ui.driver and ui.driver:IsShown() then ui.driver:Hide() end
end

local Tick -- forward declaration for EnsureDriver

local function EnsureDriver()
    if ui.driver then return ui.driver end
    local d = CreateFrame("Frame")
    d:Hide()
    d:SetScript("OnUpdate", function(_, elapsed)
        ui.acc = ui.acc + (tonumber(elapsed) or 0)
        local step = st.inCombat and (Tenths() and C.TICK_TENTHS or C.TICK_COMBAT) or C.TICK_HOLD
        if ui.acc < step then return end
        ui.acc = ui.acc - step
        if ui.acc >= step then ui.acc = 0 end
        Tick()
    end)
    ui.driver = d
    return d
end

local function HideFrame(why)
    StopDriver()
    if ui.frame and ui.frame:IsShown() then ui.frame:Hide() end
    st.stateLabel = why or "idle"
end

local function PaintAndShow(secs, active, arrive, db)
    if not (ns.UI and ns.UI.Slab) then
        HideFrame("noUI")
        return
    end
    local d = db or ReadDb()
    local f = EnsureFrame()
    local wasShown = f:IsShown()
    local w = ui.face:Paint(secs, active, Style(d), Tenths(d))
    ResizeFrame(w)
    if not wasShown then f:Show() end
    -- A new fight while the last one's time still stands pops as well.
    if arrive and ns.UI and ns.UI.Arrive then ns.UI.Arrive(ui.face.frame) end
end

local function FinishCombat(now, db)
    local d = db or ReadDb()
    if st.startedAt ~= nil then
        st.elapsed = math.max(0, now - st.startedAt)
        st.lastDuration = st.elapsed
    end
    st.inCombat = false
    st.lockedResume = false
    st.endedAt = now
    ClearCombatStart()
    if Enabled(d) and st.lastDuration ~= nil and OocMode(d) == "hold" then
        st.holding = true
        st.holdUntil = now + C.HOLD_SECS
    else
        st.holding = false
        st.holdUntil = 0
    end
end

Tick = function()
    local db = ReadDb()
    if not Enabled(db) then
        HideFrame("off")
        return
    end
    if st.unlocked then
        StopDriver()
        st.stateLabel = "unlocked"
        PaintAndShow(C.SAMPLE_SECS, true, false, db)
        return
    end
    if st.lockedResume and not ns.db and not PlayerInCombat() then
        FinishCombat(ns.Now(), db)
    end
    if st.inCombat then
        local now = ns.Now()
        if st.startedAt == nil then st.startedAt = now end
        st.elapsed = math.max(0, now - st.startedAt)
        st.stateLabel = "combat"
        local tenths = Tenths(db)
        local style = Style(db)
        local hours = st.elapsed >= 3600
        local wantDec = not hours and tenths
        local bucket = wantDec and math.floor(st.elapsed * 10 + 1e-6) or math.floor(st.elapsed + 1e-6)
        local face = ui.face
        if ui.frame and ui.frame:IsShown() and face
            and face._bucket == bucket and face._layoutStyle == style
            and (face._decimal ~= nil) == wantDec
            and face._hours == hours and face.hpTone == "run" then
            return
        end
        PaintAndShow(st.elapsed, true, false, db)
        return
    end
    local ooc = OocMode(db)
    if ooc == "always" then
        StopDriver()
        st.stateLabel = "always"
        PaintAndShow(st.lastDuration or 0, false, false, db)
        return
    end
    if ooc == "hold" and st.holding then
        if ns.Now() >= st.holdUntil then
            st.holding = false
            HideFrame("idle")
            ResizeFrame(ExpectedWidth(db))
            return
        end
        st.stateLabel = "hold"
        PaintAndShow(st.lastDuration or st.elapsed or 0, false, false, db)
        return
    end
    HideFrame("idle")
    ResizeFrame(ExpectedWidth(db))
end

local function Sync(arrive, noReflow)
    local db = ReadDb()
    if not Enabled(db) then
        st.holding = false
        HideFrame("off")
        return
    end
    if st.unlocked then
        Tick()
        return
    end
    if st.inCombat then
        local now = ns.Now()
        if st.startedAt == nil then st.startedAt = now end
        st.elapsed = math.max(0, now - st.startedAt)
        st.stateLabel = "combat"
        PaintAndShow(st.elapsed, true, arrive == true, db)
        local d = EnsureDriver()
        ui.acc = 0
        d:Show()
        return
    end
    local ooc = OocMode(db)
    if ooc == "always" then
        st.holding = false
        StopDriver()
        st.stateLabel = "always"
        PaintAndShow(st.lastDuration or 0, false, false, db)
        return
    end
    if ooc == "hold" and st.holding and ns.Now() < st.holdUntil then
        st.stateLabel = "hold"
        PaintAndShow(st.lastDuration or st.elapsed or 0, false, false, db)
        local d = EnsureDriver()
        ui.acc = 0
        d:Show()
        return
    end
    st.holding = false
    HideFrame("idle")
    ResizeFrame(ExpectedWidth(db), noReflow)
end
CT.Sync = Sync

local function SyncInitialCombat(db)
    local d = db or ReadDb()
    if not Enabled(d) then
        if st.inCombat then ClearCombatStart() end
        st.inCombat, st.startedAt, st.holding, st.lockedResume = false, nil, false, false
        return
    end
    if PlayerInCombat() then
        if not st.inCombat then
            local now = ns.Now()
            local startAt, src = ResolveStartTime(now, d)
            if src == "now" and S.inCombat and S.combatSince then startAt, src = S.combatSince, "pull" end
            st.inCombat = true
            st.startedAt = startAt
            st.elapsed = math.max(0, now - startAt)
            st.holding = false
            st.resumeSrc = src
            if ns.db then SaveCombatStart(startAt) end
        end
    else
        if st.inCombat then
            FinishCombat(ns.Now(), d)
        else
            st.lockedResume = false
            if ns.db then ClearCombatStart() end
        end
    end
end

-- Read-only resume hook for mid-combat /reload while Core.lua defers event registration until combat ends.
-- Registers zero events, creates zero Blizzard aura frames, and never writes to HIVECombatDB.
function CT.ResumeLocked()
    if ns.db then return end
    local raw = _G.HIVECombatDB
    if type(raw) ~= "table" or raw.combatTimer ~= true then return end
    if not (ns.UI and ns.UI.Slab) then return end
    if not PlayerInCombat() then return end
    if not st.inCombat then
        local now = ns.Now()
        local startAt, src = ResolveStartTime(now, raw)
        st.inCombat = true
        st.startedAt = startAt
        st.elapsed = math.max(0, now - startAt)
        st.holding = false
        st.resumeSrc = src
    end
    st.lockedResume = true
    Sync(false)
end

anchor.OnUnlock = function(on)
    st.unlocked = on == true
    Sync(false)
end

function CT.RefreshFonts()
    if ui.face and ui.face.RefreshFonts then ui.face:RefreshFonts() end
    if ui.sampleFace and ui.sampleFace.RefreshFonts then ui.sampleFace:RefreshFonts() end
end

function m.OnCombat(_, entering)
    if not Enabled() then SyncInitialCombat(); Sync(false); return end
    local now = ns.Now()
    if entering then
        local resuming = st.inCombat and st.startedAt ~= nil
        st.inCombat = true
        st.lockedResume = false
        if not resuming then
            st.startedAt = now
            st.elapsed = 0
            st.resumeSrc = "-"
        else
            st.elapsed = math.max(0, now - st.startedAt)
        end
        SaveCombatStart(st.startedAt)
        st.holding = false
        st.holdUntil = 0
        if Enabled() then
            S.Note(m, resuming and ("combat:resume:" .. tostring(st.resumeSrc)) or "combat:start")
            Sync(not resuming)
        end
    else
        FinishCombat(now)
        if Enabled() then
            S.Note(m, "combat:end " .. FormatTime(st.lastDuration or 0, false))
        end
        Sync(false)
    end
end

function m.OnEvent(_, event)
    if event == "PLAYER_ENTERING_WORLD" then
        SyncInitialCombat()
        anchor.w = ExpectedWidth()
        if ui.frame and ns.db then S.PlaceAnchor(anchor) end
        Sync(false, true)
    end
end

local function SyncOption(inCombat)
    SyncInitialCombat()
    local nowOn = Enabled()
    local toggled = (st.wasEnabled ~= nil and st.wasEnabled ~= nowOn)
    st.wasEnabled = nowOn
    if ui.frame then S.PlaceAnchor(anchor) end
    Sync(false)
    if toggled and not inCombat and ns.unlocked and not S.Locked() and S.SetUnlocked then
        pcall(S.SetUnlocked, true)
    end
end

function m.OnProfile()
    SyncOption(false)
end

function m.OnOptionCombat()
    SyncOption(true)
end

function m.State()
    if not Enabled() then return false, "option:combatTimer" end
    return true, nil
end

function m.Check(_, add)
    local last = st.lastDuration ~= nil and FormatTime(st.lastDuration, false) or "-"
    local shown = (ui.frame and ui.frame:IsShown() and ui.face) and tostring(ui.face.hpTone or "?") or "-"
    add(("on=%s st=%s style=%s ooc=%s t10=%s res=%s last=%s ui=%s"):format(
        Enabled() and "T" or "F",
        tostring(st.stateLabel or "idle"),
        Style(),
        OocMode(),
        Tenths() and "T" or "F",
        tostring(st.resumeSrc or "-"),
        last,
        shown
    ))
end

-- ---------------------------------------------------------------------------------------------
-- Options page & live stage preview (ALL CLASSES -> Warnings & tools -> Combat Timer).
-- ---------------------------------------------------------------------------------------------
function CT.Sample(parent)
    local f = CreateFrame("Frame", nil, parent)
    local face = BuildFace(f, { pop = false })
    ui.sampleFace = face
    function f.Refresh()
        local w = face:Paint(C.SAMPLE_SECS, true, Style(), Tenths())
        f:SetSize(w, C.H)
    end
    function f.Scale()
        return (ns.CombatTimerScale and ns.CombatTimerScale()) or TimerScale()
    end
    function f.Extent() return 0, 2, 0, 2 end
    f.Refresh()
    f.face = face
    return f
end

local function Off() return not Enabled() end

S.Page({
    key = "combatTimer",
    group = "all",
    name = L.MOD_TIMER,
    sub = L.CT_PAGE_SUB,
    module = m,
    order = 22,
    icon = "INV_Misc_PocketWatch_01",
    sample = CT.Sample,
    build = function(page, kit)
        local L2 = kit.L
        kit.Heading(page, L2.MOD_TIMER, "INV_Misc_PocketWatch_01")
        kit.SegmentRow(page, "combatTimerStyle", L2.CT_STYLE, L2.CT_STYLE_TIP, 224,
            { { "panel", L2.CT_STYLE_PANEL }, { "minimal", L2.CT_STYLE_MIN } }).dimBy = Off
        kit.ToggleRow(page, "combatTimerTenths", L2.CT_TENTHS, L2.CT_TENTHS_TIP).dimBy = Off
        kit.SegmentRow(page, "combatTimerOoc", L2.CT_OOC, L2.CT_OOC_TIP, 288,
            { { "hide", L2.CT_OOC_HIDE }, { "hold", L2.CT_OOC_HOLD }, { "always", L2.CT_OOC_ALWAYS } }).dimBy = Off
    end,
})

return CT
