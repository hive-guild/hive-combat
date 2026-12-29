-- TankCDs.lua: active duration timers and expiring alerts for Mass Taunts and major defensive tank
-- cooldowns across Protection Warrior, Feral Bear Druid and Protection Paladin.
--
-- Forever spell data (verified against wowsims/forever sim/core/spelldata/spells_auto_gen.go):
--   * Warrior: Challenging Shout 1161 (6 s), Shield Wall 871 (12 s, ends without shield),
--     Last Stand 12975/12976 (20 s).
--   * Bear Druid: Challenging Roar 5209 (6 s), Barkskin 22812/428713 (15 s),
--     Frenzied Regeneration 22842/428708 (10 s, ends on leaving Bear/Dire Bear Form).
--   * Protection Paladin: Templar's Bulwark 1311015 (up to 8 s, 100% max-HP absorb shield; Divine
--     Protection and Divine Shield are immunities that drop aggro and are deliberately excluded).
--     Because player auras are secret in Forever combat, an absorb shield may break before 8 s:
--     its HUD bar is labelled MAX 8s and its unconfirmed expiring sound warning is suppressed
--     (cancelled early whenever the player aura is readable out of combat).
--
-- Detection relies solely on UNIT_SPELLCAST_SUCCEEDED on "player" (plain spellID in combat; NyteLyte
-- combat probe #2). No chat/yell announcements are sent: Forever's combat chat lockdown blocks
-- addon chat callouts unreliably in dungeons and raids.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain = ns.Plain
local L = ns.L

local CD = {}
ns.TankCDs = CD

S.Text({
    TANK_CD_TIMERS = { "Tank Cooldowns", "Tank-Cooldowns" },
    TANK_CD_TIMERS_PALADIN = { "Defensive Cooldowns", "Defensive Cooldowns" },
    TANK_CD_TIMERS_TIP = {
        "Time left on big defensives in blue and mass taunts in amber. Red just before the end.",
        "Restzeit großer Defensiv-Cooldowns in Blau und Massenspotts in Orange. Kurz vor Schluss rot.",
    },
    TANK_CD_ANCHOR = { "Tank Cooldowns", "Tank-Cooldowns" },
    TANK_SND_CD_EXP = { "Tank Cooldown Ending", "Tank-Cooldown läuft aus" },
    TANK_SND_CD_EXP_TIP = { "2 to 3 seconds before the end.", "2 bis 3 Sekunden vor dem Ende." },
})

local EVENTS = {
    UNIT_SPELLCAST_SUCCEEDED = true,
    PLAYER_DEAD = true,
    PLAYER_ENTERING_WORLD = true,
    PLAYER_EQUIPMENT_CHANGED = true,
    UPDATE_SHAPESHIFT_FORM = true,
    GROUP_ROSTER_UPDATE = true,
    PLAYER_ROLES_ASSIGNED = true,
}

local m = S.Module({
    key = "tankCDs",
    classes = { WARRIOR = true, DRUID = true, PALADIN = true },
    events = EVENTS,
    defaults = {
        tankCDTimers = true,
    },
})
CD.module = m
S.Want(EVENTS)

-- ---------------------------------------------------------------------------------------------
-- Spell catalog: verified Forever durations and early-end rules.
-- ---------------------------------------------------------------------------------------------
local SPELLS = {
    WARRIOR = {
        { key = "challengingShout", fallback = "Challenging Shout", dur = 6, warn = 2, kind = "mass", tag = "MASS TAUNT" },
        { key = "shieldWall", fallback = "Shield Wall", dur = 12, warn = 3, kind = "big", tag = "-60% DMG", needsShield = true },
        { key = "lastStand", fallback = "Last Stand", dur = 20, warn = 3, kind = "big", tag = "+30% HP" },
    },
    DRUID = {
        { key = "challengingRoar", fallback = "Challenging Roar", dur = 6, warn = 2, kind = "mass", tag = "MASS TAUNT" },
        { key = "barkskin", fallback = "Barkskin", dur = 15, warn = 3, kind = "big", tag = "-20% PHYS" },
        { key = "frenziedRegen", fallback = "Frenzied Regeneration", dur = 10, warn = 3, kind = "big", tag = "HEAL", needsBear = true },
    },
    PALADIN = {
        { key = "templarsBulwark", fallback = "Templar's Bulwark", dur = 8, warn = 0, kind = "big", tag = "MAX 8s", absorb = true },
    },
}
CD.SPELLS = SPELLS

local function Db() return ns.db or {} end
local function Class() return S.class or ns.PlayerClass() end
local function Now() return ns.Now() end

local function Call(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

local function Yes(fn, ...)
    local ok, v = Call(fn, ...)
    return ok and Plain(v) and v == true
end

-- Player's own group role cached out of combat so DPS/Healer off-specs (e.g. a Fury warrior's emergency
-- Defensive Stance + Shield Wall, or a Resto druid shifting Bear + Barkskin) never fire tank callouts.
local playerRole = "NONE"
local rolePending = false
local function ReadPlayerRole()
    if S.Locked() then rolePending = true; return end
    rolePending = false
    local okR, role = Call(_G.UnitGroupRolesAssigned, "player")
    local plainRole = (okR and Plain(role) and type(role) == "string") and role or "NONE"
    if plainRole == "NONE" and Yes(_G.IsInRaid) and Yes(_G.GetPartyAssignment, "MAINTANK", "player") then
        plainRole = "TANK"
    end
    playerRole = plainRole
end
CD.PlayerRole = function() return playerRole end

local function TankContext(class)
    if playerRole == "DAMAGER" or playerRole == "HEALER" then return false end
    if class == "WARRIOR" then
        local tk = ns.Tanks
        if not tk then return false end
        -- Consistent with Tanks.lua/Plates.lua: requires Prot profile, or explicit TANK role in Defensive Stance.
        return tk.WarriorProfile() or (playerRole == "TANK" and tk.DefensiveStance())
    end
    if class == "DRUID" then
        local tk = ns.Tanks
        if not (tk ~= nil and tk.BearTanking()) then return false end
        -- Require a positive tank signal (assigned TANK role, Lacerate or Primal Bite learned, as Tanks.lua TK.BearWanted) so a Resto/Balance/Cat
        -- druid with unassigned role ("NONE") shifting Bear for emergency Barkskin never triggers tank CDs.
        return playerRole == "TANK" or S.Has("lacerate") or S.Has("primalBite")
    end
    if class == "PALADIN" then
        -- Confirmed Prot profile (Holy Shield learned) suffices even if Righteous Fury just fell off.
        return ns.Prot ~= nil and ns.Prot.Active ~= nil and ns.Prot.Active() == true
    end
    return false
end
CD.TankContext = TankContext

local function UnlockProfile()
    local class = Class()
    if playerRole == "DAMAGER" or playerRole == "HEALER" then return false end
    if class == "WARRIOR" then
        local tk = ns.Tanks
        return (tk ~= nil and tk.WarriorProfile()) or playerRole == "TANK"
    end
    if class == "DRUID" then
        return playerRole == "TANK" or S.Has("lacerate") or S.Has("primalBite")
    end
    if class == "PALADIN" then
        return S.Has("holyShield")
    end
    return false
end
CD.IsTank = UnlockProfile

local function DisplaySpellName(spec, spellID)
    return (spellID and S.SpellName(spellID)) or S.Name(spec.key) or spec.fallback
end

-- ---------------------------------------------------------------------------------------------
-- Active cooldown signets: the HUD signet (UI.Signet) with a running foot.
-- ---------------------------------------------------------------------------------------------
-- A signet per running cooldown, as the Gear Procs show theirs (EndgameProcs.lua), not a card, which is far too big
-- and in your face: 24, the key line outside, a line of its tone inside (guard a defensive, amber a mass taunt, miss
-- just before a fixed one ends), the spell's icon cut to 0.15, a foot that runs down with it, the time 13 in the
-- middle (UI.TimeText: whole from 10 on, one decimal under it). It arrives with a pop and two pulses of its lines;
-- ENDING pulses on until it goes. Soonest end first, side by side, no gap left. No word on it (the note is /hc
-- check's).
local SIG = S.TILE.SIGNET or 34   -- a signet's side, the Gear Procs'
local SIG_GAP = 4
local MAX_ROWS = 3
local BAR_W, BAR_H = MAX_ROWS * SIG + (MAX_ROWS - 1) * SIG_GAP, SIG
-- The time's colour: white, light ember while it ends (UI.SIGNAL.miss.text).
local WHITE = { 0.95, 0.96, 0.98 }
local EMBER_LIT = (ns.UI and ns.UI.SIGNAL and ns.UI.SIGNAL.miss and ns.UI.SIGNAL.miss.text) or { 1.00, 0.56, 0.60 }
local TONE = { mass = "amber", big = "guard", ending = "miss" }
CD.TONE = TONE

-- Left of centre at the Gear Procs' height, mirrored to them (they stand at 200, -96): the defensive signets and the
-- gear's on either side above the warnings, clear of the tiles in the middle and of specHint at the right.
local anchor = S.Anchor("tankCDs", L.TANK_CD_ANCHOR, -200, -96, BAR_W, BAR_H)
anchor.module = m
anchor.scaleKey = "tankCdScale"
anchor.free = true
anchor.enabled = function() return UnlockProfile() and Db().tankCDTimers ~= false and ns.ClassDisplaysOn() end
CD.anchor = anchor

local function Solid(parent, layer, c, a)
    local t = parent:CreateTexture(nil, layer)
    t:SetColorTexture(c[1], c[2], c[3], a or 1)
    return t
end

-- The pulse that goes on while it ends: the signet's lines, as many times as it takes (UI.MOTION's pulse, looping).
local function EndingPulse(region)
    local M = (ns.UI and ns.UI.MOTION) or { PULSE = 0.15, PULSE_LOW = 0.25 }
    local group = region:CreateAnimationGroup()
    group:SetLooping("REPEAT")
    local out = group:CreateAnimation("Alpha")
    out:SetFromAlpha(1); out:SetToAlpha(M.PULSE_LOW); out:SetDuration(M.PULSE); out:SetOrder(1)
    local back = group:CreateAnimation("Alpha")
    back:SetFromAlpha(M.PULSE_LOW); back:SetToAlpha(1); back:SetDuration(M.PULSE); back:SetOrder(2)
    return group
end

local function BuildRow(parent, index, still)
    local UI = ns.UI
    local f
    if UI and UI.Signet then
        f = UI.Signet(parent, { size = SIG, tone = "guard", pop = not still })
        f.timer, f.bar = f.time, f.foot
    else
        -- UI.lua missing until the game restarts: a black square, the icon and the seconds, nothing more.
        f = CreateFrame("Frame", nil, parent)
        f:SetSize(SIG, SIG)
        Solid(f, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
        local icon = f:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", 2, -2)
        icon:SetPoint("BOTTOMRIGHT", -2, 2)
        icon:SetTexCoord(0.15, 0.85, 0.15, 0.85)
        f.icon = icon
        local timer = f:CreateFontString(nil, "OVERLAY")
        ns.SetFont(timer, S.TILE.TIME_SIGNET or 13, "OUTLINE")
        timer:SetPoint("CENTER", f, "CENTER", 0, 0)
        f.timer = timer
    end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", (index - 1) * (SIG + SIG_GAP), 0)
    f.timer:SetJustifyH("CENTER")
    f.timer:SetTextColor(WHITE[1], WHITE[2], WHITE[3])
    -- ENDING pulses on (the edge, never the time): the lines' own frame where it has one.
    f.pulseRegion = rawget(f, "rim") or f
    f.pulse = not still and EndingPulse(f.pulseRegion)
    f.pulsing = false
    f:Hide()
    return f
end

local ui = { built = false, rows = {}, unlocked = false }
CD.ui = ui

local function EnsureUI()
    if ui.built then return ui.frame end
    if S.Locked() then return nil end
    local f = S.AnchorFrame(anchor)
    f:SetFrameStrata("MEDIUM")
    for i = 1, MAX_ROWS do ui.rows[i] = BuildRow(f, i) end
    f:Hide()
    ui.frame, ui.built = f, true
    return f
end

local function SpellIcon(key, spellID)
    local get = C_Spell and C_Spell.GetSpellTexture
    if type(get) ~= "function" then return nil end
    local id = spellID or S.Rank(key)
    if not id then return nil end
    local ok, tex = pcall(get, id)
    if ok and Plain(tex) and tex then return tex end
end

-- note: what the old bar's tag said (MAX 8s, MASS TAUNT), kept for /hc check; the signet itself shows no words.
local function PaintRow(row, label, tagText, iconTex, left, total, kind, expiring)
    local tone = expiring and TONE.ending or (TONE[kind] or TONE.big)
    -- The signet's own methods read with rawget (a plain frame of the fallback has none).
    local setTone, setFoot = rawget(row, "SetTone"), rawget(row, "SetFoot")
    if setTone and rawget(row, "hpTone") ~= tone then setTone(row, tone) end
    row.tone = tone
    local share = total > 0 and math.max(0, math.min(1, left / total)) or 0
    if setFoot then setFoot(row, share) end
    if iconTex and row.iconTex ~= iconTex then row.icon:SetTexture(iconTex); row.iconTex = iconTex end
    -- The time as every field shows it: whole from 10 on, one decimal under it.
    local text = (ns.UI and ns.UI.TimeText) and ns.UI.TimeText(math.max(0, left)) or tostring(math.max(0, math.ceil(left)))
    local shown = row:IsShown()
    if row.secs ~= text or not shown then row.timer:SetText(text); row.secs = text end
    local timeColor = expiring and EMBER_LIT or WHITE
    if row.timeColor ~= timeColor then
        row.timer:SetTextColor(timeColor[1], timeColor[2], timeColor[3])
        row.timeColor = timeColor
    end
    row.note = expiring and "ENDING" or (tagText or "")
    row.expiring = expiring == true
    row.shownKey = label
    local arriving = not shown
    if arriving then row:Show() end
    -- Arriving: the pop and two pulses of its lines; ENDING then pulses on until it goes or is renewed.
    if arriving and row.pulse and ns.UI and ns.UI.Arrive then ns.UI.Arrive(row) end
    if expiring and row.pulse then
        -- ENDING's steady pulse owns the lines: the arrival's two pulses on the same region stop first.
        local twice = row.rim and rawget(row.rim, "hpPulse")
        if twice and twice.Stop then twice:Stop() end
        if not row.pulsing then row.pulse:Play(); row.pulsing = true end
    elseif row.pulsing then
        row.pulse:Stop()
        row.pulseRegion:SetAlpha(1)
        row.pulsing = false
    end
end

local function StopRow(row)
    if row.pulsing then row.pulse:Stop(); row.pulseRegion:SetAlpha(1); row.pulsing = false end
    if row:IsShown() then row:Hide() end
end

-- ---------------------------------------------------------------------------------------------
-- Active cooldown state and tick loop (idle-free: stops immediately when nothing runs).
-- ---------------------------------------------------------------------------------------------
local active = {}
local seenGuid, guidCount = {}, 0
local seq = 0
local ticking = false
local lastCast = { key = nil, id = nil }
CD.active = active

-- The seconds left of a running cooldown, and its whole duration (the tank tile's running line); nil when none runs.
function CD.ActiveLeft(key)
    if not ns.ClassDisplaysOn() then return nil end
    local e = active[key]
    if not e then return nil end
    local left = e.endsAt - Now()
    if left <= 0 then return nil end
    return left, e.dur
end

local function Examples()
    local class = Class()
    local list = SPELLS[class] or SPELLS.WARRIOR
    -- Every tone the class has, soonest end first as in a fight (ending, a mass taunt, a defensive).
    local samples = {}
    for _, sp in ipairs(list) do
        if sp.kind == "mass" then samples[#samples + 1] = { sp = sp, left = 4.2, at = 2 }
        elseif #samples < MAX_ROWS then samples[#samples + 1] = { sp = sp, left = sp.dur * 0.65, at = 3 } end
    end
    -- The last defensive of a class with three ends (no absorb: its end is never claimed).
    local last = samples[#samples]
    if #samples >= 3 and last and not last.sp.absorb then last.left, last.exp, last.at = 2.1, true, 1 end
    table.sort(samples, function(a, b) return a.at < b.at end)
    return samples
end

local function PaintSamples()
    if not ui.built then return end
    local samples = Examples()
    local shown = 0
    for i = 1, math.min(MAX_ROWS, #samples) do
        local e = samples[i]
        PaintRow(ui.rows[i], S.Name(e.sp.key) or e.sp.fallback, e.sp.tag, SpellIcon(e.sp.key), e.left, e.sp.dur, e.sp.kind,
            e.exp == true)
        shown = shown + 1
    end
    for i = shown + 1, MAX_ROWS do StopRow(ui.rows[i]) end
    local wantFrame = shown > 0
    if ui.frame:IsShown() ~= wantFrame then ui.frame:SetShown(wantFrame) end
end

-- A still preview owns no timers, never borrows a live signet and does
-- not enter the tank profile or build the HUD.
function CD.Sample(parent)
    local samples = Examples()
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(#samples * (SIG + SIG_GAP) - SIG_GAP, SIG)
    for i, e in ipairs(samples) do
        local row = BuildRow(f, i, true)
        PaintRow(row, e.sp.fallback, e.sp.tag, SpellIcon(e.sp.key), e.left, e.sp.dur, e.sp.kind, e.exp == true)
    end
    function f.Scale() return ns.TankCdScale() end
    return f
end

-- The running timers, soonest end first: one list and one order kept, not made anew ten times a second.
local renderList = {}
local function SoonerEnd(a, b) return a.endsAt < b.endsAt end
local function Render()
    if ui.unlocked and ns.ClassDisplaysOn() then PaintSamples(); return end
    if not ui.built then return end
    if Db().tankCDTimers == false or not ns.ClassDisplaysOn() then
        for i = 1, MAX_ROWS do StopRow(ui.rows[i]) end
        ui.frame:Hide()
        return
    end
    local now = Now()
    for i = #renderList, 1, -1 do renderList[i] = nil end
    for key, e in pairs(active) do
        local left = e.endsAt - now
        if left > 0 then
            renderList[#renderList + 1] = e
        else
            active[key] = nil
        end
    end
    table.sort(renderList, SoonerEnd)
    local shown = math.min(#renderList, MAX_ROWS)
    for i = 1, shown do
        local e = renderList[i]
        local left = math.max(0, e.endsAt - now)
        local exp = (not e.absorb) and (e.warn > 0) and (left <= e.warn)
        PaintRow(ui.rows[i], e.label, e.tag, e.icon, left, e.dur, e.kind, exp)
    end
    for i = shown + 1, MAX_ROWS do StopRow(ui.rows[i]) end
    local wantFrame = shown > 0
    if ui.frame:IsShown() ~= wantFrame then ui.frame:SetShown(wantFrame) end
end
CD.Render = Render

local function RefreshTankTile()
    local tk = ns.Tanks
    if not tk then return end
    if Class() == "WARRIOR" and tk.warrior and tk.Refresh then tk.Refresh(tk.warrior) end
    if Class() == "DRUID" and tk.bear and tk.Refresh then tk.Refresh(tk.bear) end
end

-- The tank tile's reserve fields count whole seconds (Tanks.lua, PaintFace): repainted from here only as a second
-- turns over or a timer ends, not ten times a second (in a fight Tanks.lua's own tick paints too).
local tileSecs = {}
local function TileDue(now)
    local due = false
    for key, e in pairs(active) do
        local s = math.ceil(e.endsAt - now)
        if tileSecs[key] ~= s then tileSecs[key] = s; due = true end
    end
    for key in pairs(tileSecs) do
        if not active[key] then tileSecs[key] = nil; due = true end
    end
    return due
end

-- A fault in a timer is kept for /hc check (Events.lua's ns.NoteError where there).
local function Fault(where, err)
    local text = "tankCDs " .. where .. ": " .. tostring(err)
    CD.error = text:sub(1, 60)
    if ns.NoteError then ns.NoteError("tankCDs " .. where, err) else S.lastError = text end
end
local function Safe(where, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then Fault(where, err) end
end

local CheckReadableAbsorb
local function TickBody()
    if not ns.ClassDisplaysOn() then return false end
    if active.templarsBulwark and not S.inCombat then CheckReadableAbsorb() end
    if next(active) == nil then
        ticking = false
        Render()
        TileDue(Now())
        RefreshTankTile()
        return false
    end
    Render()
    if TileDue(Now()) then RefreshTankTile() end
    return true
end
local function Tick()
    local ok, again = pcall(TickBody)
    if not ok then Fault("tick", again); again = next(active) ~= nil end
    if again then ns.After(0.1, Tick) else ticking = false end
end

local function StartTick()
    if ticking or not ns.ClassDisplaysOn() then return end
    ticking = true
    ns.After(0.1, Tick)
end

local function Cancel(key, why)
    local e = active[key]
    if not e then return end
    active[key] = nil
    S.Note(m, key .. " ended: " .. tostring(why))
    Render()
    RefreshTankTile()
end

local function CancelAll(why)
    if next(active) == nil then return end
    for key in pairs(active) do active[key] = nil end
    S.Note(m, "all cleared: " .. tostring(why))
    Render()
    RefreshTankTile()
end

-- Out of combat (when auras are readable), verify absorb shields like Templar's Bulwark still exist.
CheckReadableAbsorb = function()
    local e = active.templarsBulwark
    if not e or S.Locked() or S.inCombat then return end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local okS, sec = pcall(C_Secrets.ShouldAurasBeSecret)
        if not okS or not Plain(sec) or sec ~= false then return end
    end
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    if type(get) ~= "function" or not e.label then return end
    if Now() - e.startedAt < 0.3 then return end
    local ok, aura = pcall(get, "player", e.label, "HELPFUL")
    if ok and Plain(aura) and aura == nil then Cancel("templarsBulwark", "aura gone") end
end

local function FindSpell(class, spellID)
    local list = SPELLS[class]
    if not list then return nil end
    for i = 1, #list do
        local sp = list[i]
        if S.Is(sp.key, spellID) then return sp end
    end
end

local function OnCast(spellID, castGUID)
    if not (Plain(spellID) and type(spellID) == "number") then return end
    local class = Class()
    local sp = FindSpell(class, spellID)
    if not sp then return end
    if Plain(castGUID) and type(castGUID) == "string" then
        if seenGuid[castGUID] then return end
        seenGuid[castGUID] = true
        guidCount = guidCount + 1
        if guidCount > 64 then seenGuid, guidCount = { [castGUID] = true }, 1 end
    end
    if not TankContext(class) then
        S.Note(m, sp.key .. " ignored: not tanking")
        return
    end
    local now = Now()
    -- Last Stand (12975) can trigger its buff spell (12976) in the same cast frame: never double-fire.
    local prev = active[sp.key]
    if prev and now - prev.startedAt < 0.5 then return end

    local dur = (sp.byRank and sp.byRank[spellID]) or sp.dur
    local warn = sp.absorb and 0 or (dur <= 6 and 2 or sp.warn)
    local label = DisplaySpellName(sp, spellID)
    seq = seq + 1
    local run = seq
    local entry = {
        key = sp.key,
        label = label,
        tag = sp.tag,
        kind = sp.kind,
        absorb = sp.absorb == true,
        icon = SpellIcon(sp.key, spellID),
        startedAt = now,
        endsAt = now + dur,
        dur = dur,
        warn = warn,
        silent = not ns.ClassDisplaysOn(),
        run = run,
        expiring = false,
        needsShield = sp.needsShield,
        needsBear = sp.needsBear,
    }
    active[sp.key] = entry
    lastCast.key, lastCast.id = sp.key, spellID
    S.Note(m, sp.key .. " cast (" .. dur .. "s)")

    -- Expiring alert & sound only for fixed-duration CDs (absorb shields can break early unreadably in combat).
    local warnDelay = warn > 0 and (dur - warn) or 0
    if warnDelay > 0 and not entry.silent then
        ns.After(warnDelay, function() Safe("expiring", function()
            local cur = active[sp.key]
            if not (cur and cur.run == run) or cur.silent or not ns.ClassDisplaysOn() then return end
            cur.expiring = true
            S.Sound("sndTankCDExpiring")
            Render()
        end) end)
    end
    ns.After(dur, function() Safe("end", function()
        local cur = active[sp.key]
        if cur and cur.run == run then Cancel(sp.key, "expired") end
    end) end)

    if not ns.ClassDisplaysOn() then return end
    Render()
    RefreshTankTile()
    StartTick()
end

local function NeedUI()
    return ui.unlocked or next(active) ~= nil or (UnlockProfile() and Db().tankCDTimers ~= false)
end

-- ---------------------------------------------------------------------------------------------
-- Events & lifecycle.
-- ---------------------------------------------------------------------------------------------
function m.WantsEvent(_, event)
    if event == "PLAYER_EQUIPMENT_CHANGED" then
        return active.shieldWall ~= nil or UnlockProfile()
    elseif event == "UPDATE_SHAPESHIFT_FORM" then
        return active.frenziedRegen ~= nil or UnlockProfile()
    end
    return true
end

function m.OnEvent(_, event, a1, a2, a3)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if Plain(a1) and a1 == "player" then OnCast(a3, a2) end
    elseif event == "PLAYER_DEAD" then
        CancelAll("dead")
    elseif event == "PLAYER_ENTERING_WORLD" then
        CancelAll("world")
        ReadPlayerRole()
        if NeedUI() then EnsureUI() end
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ROLES_ASSIGNED" then
        ReadPlayerRole()
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        if active.shieldWall and S.ShieldOn() == false then Cancel("shieldWall", "shield off") end
    elseif event == "UPDATE_SHAPESHIFT_FORM" then
        if active.frenziedRegen and ns.Tanks and not ns.Tanks.BearTanking() then Cancel("frenziedRegen", "left bear") end
    end
end

function m.OnCombat(_, entering)
    if not entering then
        if rolePending then ReadPlayerRole() end
        if NeedUI() then EnsureUI() end
        CheckReadableAbsorb()
    end
end

function m.OnOptionCombat()
    -- Preserve elapsed time and early cancellations. Only new casts can arm a sound after a pause.
    if not ns.ClassDisplaysOn() then
        for _, entry in pairs(active) do entry.silent = true end
    elseif next(active) then
        CheckReadableAbsorb()
        StartTick()
    end
    Render()
end

function m.OnProfile()
    ReadPlayerRole()
    if NeedUI() then EnsureUI() end
    m.OnOptionCombat()
end

anchor.OnUnlock = function(on)
    ui.unlocked = on == true
    if on then EnsureUI() end
    Render()
end

-- ---------------------------------------------------------------------------------------------
-- Options section shared across Warrior Protection, Druid Feral (Bear) and Paladin Protection.
-- ---------------------------------------------------------------------------------------------
-- One row, in the taunt section of each tank page (Tanks.lua, Prot.lua): no section of its own.
function CD.BuildOptions(page, kit, class, needFn)
    local wrap = needFn or function(row) return row end
    local label = class == "PALADIN" and L.TANK_CD_TIMERS_PALADIN or L.TANK_CD_TIMERS
    return wrap(kit.ToggleRow(page, "tankCDTimers", label, L.TANK_CD_TIMERS_TIP))
end

-- ---------------------------------------------------------------------------------------------
-- /hc check: active timers and last cast IDs (plain words & counts only).
-- ---------------------------------------------------------------------------------------------
-- Called for an inactive module too (another class: Specs.lua, S.CheckLines): no frame needed.
local function TF(v) return v == true and "T" or (v == false and "F" or "?") end
function m.Check(_, add)
    if not S.Active(m) then add("active=no why=class"); return end
    local class = Class()
    local db = Db()
    local tank = TankContext(class)
    add("tank=" .. (tank and "T" or "F") .. "(" .. tostring(playerRole) .. (rolePending and ",pending" or "") .. ")")
    if not tank then
        add("active=no why=" .. ((playerRole == "DAMAGER" or playerRole == "HEALER") and ("role:" .. playerRole:lower())
            or (class == "PALADIN" and "noTalent:holyShield" or (class == "DRUID" and "form/role" or "noTalent/stance"))))
    end
    if class == "PALADIN" then add("bulwark=" .. TF(S.Talent("templarsBulwark"))) end
    -- Not a tank and nothing running: no timer to tell of.
    if not tank and next(active) == nil and not ui.unlocked then
        if lastCast.key then add("last=" .. tostring(lastCast.key) .. "(" .. tostring(lastCast.id) .. ")") end
        if CD.error then add("error=" .. CD.error) end
        return
    end
    local changed = {}
    for k, v in pairs(m.defaults) do if db[k] ~= nil and db[k] ~= v then changed[#changed + 1] = k .. "=" .. tostring(db[k]) end end
    table.sort(changed)
    add("changed=" .. (#changed > 0 and table.concat(changed, ",") or "none"))
    add("timers=" .. (db.tankCDTimers ~= false and ns.ClassDisplaysOn(db) and "on" or "off"))
    local running = {}
    local now = Now()
    for key, e in pairs(active) do
        local left = e.endsAt - now
        if left > 0 then running[#running + 1] = key .. ":" .. string.format("%.0fs", left) .. (e.expiring and "!" or "") end
    end
    table.sort(running)
    add("up=" .. (#running > 0 and table.concat(running, ",") or "none") .. " tick=" .. TF(ticking))
    -- The rows: built, the frame seen, rows shown, the anchor moved, unlocked.
    local rows, tones = 0, {}
    for _, row in ipairs(ui.rows) do
        if row:IsShown() then
            rows = rows + 1
            tones[#tones + 1] = tostring(row.tone or "?") .. (row.pulsing and "~" or "")
        end
    end
    local moved = db.tankCDsX ~= ns.DEFAULTS.tankCDsX or db.tankCDsY ~= ns.DEFAULTS.tankCDsY
    add("ui=" .. (ui.built and ((ui.frame:IsShown() and "seen" or "hidden") .. " rows=" .. rows) or "notBuilt")
        .. " anchor=" .. (moved and "moved" or "default") .. " unlocked=" .. TF(ui.unlocked == true))
    -- The signets' tones as shown (guard, amber, miss; "~" pulsing while it ends) and how they were built.
    add("tones=" .. (#tones > 0 and table.concat(tones, ",") or "none")
        .. " signet=" .. (ui.built and (rawget(ui.rows[1] or {}, "rim") and "v2" or "plain") or "-"))
    if lastCast.key then add("last=" .. tostring(lastCast.key) .. "(" .. tostring(lastCast.id) .. ")") end
    if CD.error then add("error=" .. CD.error) end
end

function CD.Reset()
    for key in pairs(active) do active[key] = nil end
    for key in pairs(tileSecs) do tileSecs[key] = nil end
    seenGuid, guidCount = {}, 0
    ticking = false
    playerRole, rolePending = "NONE", false
    CD.error = nil
    lastCast.key, lastCast.id = nil, nil
    Render()
end

return CD
