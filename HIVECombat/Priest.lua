-- Priest.lua: Shadow Priest Mind Flay No-Clip & Shadow Word: Death recoil-guard tile
-- for WoW Forever (Interface 16001).
--
-- One card, its word and its picture the next button: HOLD FLAY with the channel's time, BLAST, DEATH, SACRIFICE, FLAY,
-- WAIT (dark). Mind Blast and Death keep their own cooldowns on the left and right. Grounded in Forever game data (wowsims/forever a73af71451):
--   * Improved Mind Flay (talent 1225139, Build 1.60.1.71309: 18%/35% tick scaling): clipping the
--     final tick loses heavy damage. Tracks active Mind Flay channels via UNIT_SPELLCAST_CHANNEL_START/STOP
--     (with UnitChannelInfo("player") duration, fallback 3.0 s) and displays HOLD FLAY with its time and line.
--   * Shadow Word: Death (1309595..1309636, 18 s CD, 30% max-HP recoil): gated natively by Blizzard's
--     UnitHealthPercent("player", false, curve) dual step curves so DEATH (its own head and picture over the card) appears ONLY while
--     your HP stays above your chosen safety threshold (default 35%), while an inverse LOW HP tag warns
--     when SW:D is off cooldown but unsafe to press (zero secret health reads).
--   * Mind Blast (8092..10947, 8 s CD): BLAST once it can be cast.
--   * Dark Sacrifice (1277324..1277328): SACRIFICE while mana is low and health high enough, both the game's curves. Under
--     DEATH, and never over HOLD FLAY or BLAST.
--   * Shadow Word: Pain (589..10894): optional native HARMFUL|PLAYER NO PAIN indicator below the tile.
--   * Devouring Plague (2944..19280, every race from level 20 on Forever, priest.go:53; 24 s duration and 24 s
--     cooldown): native HARMFUL|PLAYER NO PLAGUE indicator beside NO PAIN, shown only while the plague can be cast
--     (a fresh target right after a cast has none, yet the cooldown still runs).
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L

local P = {}
ns.Priest = P


local C = {
    TICK = 0.05,        -- while Mind Flay channels (its bar and tenths)
    TICK_IDLE = 0.1,    -- else
    MB_CD = 8,
    SWD_CD = 18,
    DP_CD = 24,
    SAC_CD = 600,
    FLAY_DUR = 3.0,
    DEATH_HP_MIN = 0.35,
    W = S.CARD.W,
    H = S.CARD.H,
    TAG_W = 90,         -- both chips as wide as NO PLAGUE with its icon wants
    TAG_H = S.TILE.TAG_H or 18,
    TAG_SIZE = S.TILE.TAG_SIZE or 12,
}

S.Text({
    PRIEST_PAGE = { "Shadow", "Schatten" },
    PRIEST_SEC = { "Class Tile", "Klassenkachel" },
    PRIEST_SEC_SAC = { "Dark Sacrifice", "Dunkles Opfer" },
    PRIEST_PAGE_SUB = { "Mind Flay, Shadow Word: Death and DoTs", "Gedankenschinden, Schattenwort: Tod und DoTs" },
    PRIEST_TILE_NAME = { "Shadow Tile", "Schatten-Kachel" },
    PRIEST_PAIN_ANCHOR = { "SW: Pain", "Schmerz" },
    PRIEST_PLAGUE_ANCHOR = { "Devouring Plague", "Verschl. Seuche" },
    PRIEST_TILE = { "Shadow Tile", "Schatten-Kachel" },
    PRIEST_TILE_TIP = {
        "Mind Blast on the left, Shadow Word: Death on the right. HOLD FLAY until the last tick.",
        "Gedankenschlag links, Schattenwort: Tod rechts. HOLD FLAY bleibt bis zum letzten Tick stehen.",
    },
    PRIEST_AUTO = { "Auto", "Auto" },
    PRIEST_ON = { "On", "An" },
    PRIEST_OFF = { "Off", "Aus" },
    PRIEST_SWD_HP = { "Death above Health", "Tod ab Leben" },
    PRIEST_SWD_HP_TIP = {
        "It costs you 30% of your health. Below this you get LOW HP instead of DEATH, 0% turns that off.",
        "Er kostet dich 30 % deines Lebens. Darunter steht LOW HP statt DEATH, 0 % schaltet das aus.",
    },
    PRIEST_PAIN = { "No Shadow Word: Pain", "Kein Schattenwort: Schmerz" },
    PRIEST_PAIN_TIP = { "NO PAIN in combat.", "NO PAIN im Kampf." },
    PRIEST_PLAGUE = { "No Devouring Plague", "Keine Verschlingende Seuche" },
    PRIEST_PLAGUE_TIP = { "NO PLAGUE in combat, once it's ready.", "NO PLAGUE im Kampf, sobald sie bereit ist." },
    PRIEST_SAC = { "Dark Sacrifice", "Dunkles Opfer" },
    PRIEST_SAC_TIP = {
        "SACRIFICE in combat when you need the mana and can spare the health. HOLD FLAY, BLAST and DEATH go first.",
        "SACRIFICE im Kampf, wenn du das Mana brauchst und das Leben übrig hast. HOLD FLAY, BLAST und DEATH gehen vor.",
    },
    PRIEST_SAC_MANA = { "Mana below", "Mana unter" },
    PRIEST_SAC_MANA_TIP = { "", "" },
    PRIEST_SAC_HP = { "Health above", "Leben über" },
    PRIEST_SAC_HP_TIP = { "", "" },
})

S.WatchKnown("mindBlast", "shadowWordDeath", "mindFlay", "shadowWordPain", "devouringPlague", "darkSacrifice")
S.Watch("mindBlast", C.MB_CD)
S.Watch("shadowWordDeath", C.SWD_CD)
S.Watch("devouringPlague", C.DP_CD)
S.Watch("darkSacrifice", C.SAC_CD)

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    PLAYER_DEAD = true,
    UNIT_SPELLCAST_SUCCEEDED = true,
    UNIT_SPELLCAST_CHANNEL_START = true,
    UNIT_SPELLCAST_CHANNEL_STOP = true,
    UNIT_SPELLCAST_CHANNEL_UPDATE = true,
    SPELL_UPDATE_COOLDOWN = true,
    UNIT_HEALTH = true,
    UNIT_POWER_FREQUENT = true,
    PLAYER_TARGET_CHANGED = true,
}

local m = S.Module({
    key = "priest",
    classes = { PRIEST = true },
    tile = true,
    defaults = {
        priestTile = "auto",
        priestDeathHpMin = 0.35,
        priestPain = true,  -- SW:P is priority 1 at 60 (Icy Veins, wowsims shadow APL)
        priestPlague = true,
        priestSacrifice = true,
        priestSacMana = 0.60,
        priestSacHp = 0.50,
    },
    events = EVENTS,
})
P.module = m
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
-- and settings only: no amount, no name, no protected value. The frames whose alpha the native health curves set
-- (DEATH, LOW HP) are never read back; the guard's last reason stands for them.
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

function P.TileOn()
    local db = Db()
    local v = db.priestTile
    if v == "on" then return true end
    if v == "off" then return false end
    if S.Has("shadowform") or S.Has("improvedMindFlay") then return true end
    -- Mind Flay alone only where no healer's talent is learned (unlocked, a Holy or Discipline priest sees their own
    -- tile, not the Shadow tile over it).
    if S.Has("prayerOfMending") or S.Has("penance") or S.Has("powerInfusion") then return false end
    return S.Knows("mindFlay") == true
end
local function TileOn() return ns.ClassDisplaysEnabled() and P.TileOn() end

local TargetEnemy = S.TargetEnemy

local st = {
    flayStart = nil,
    flayEnd = nil,
    flayDur = C.FLAY_DUR,
    state = "WAIT",
    shown = false,
    hpWhy = "none",
    sacWhy = "none",
    painWhy = "none",
    plagueWhy = "none",
}
P.state = st

local function FlayLeft(now)
    if not st.flayEnd then return 0 end
    local left = st.flayEnd - now
    if left <= 0 then
        st.flayStart, st.flayEnd = nil, nil
        return 0
    end
    return left
end
P.FlayLeft = FlayLeft

-- The channel's cast GUID as its start named it: a stop of another cast (a Mind Flay clipped by the next one, its
-- stop coming after the new start) does not end the new bar. Unreadable or empty: any stop ends it.
local function Guid(v)
    if Plain(v) and type(v) == "string" and v ~= "" then return v end
end

local function ReadChannel(now, isUpdate)
    local fn = _G.UnitChannelInfo
    if type(fn) == "function" then
        local ok, _, _, _, startMs, endMs = pcall(fn, "player")
        if ok and Num(startMs) and Num(endMs) then
            if endMs > startMs then
                local startSec, endSec = startMs / 1000, endMs / 1000
                if endSec > now and startSec <= now + 0.5 then
                    st.flayStart = startSec
                    st.flayDur = endSec - startSec
                    st.flayEnd = endSec
                    return
                end
            end
        end
    end
    if isUpdate and st.flayEnd then return end
    st.flayStart = now
    st.flayDur = C.FLAY_DUR
    st.flayEnd = now + C.FLAY_DUR
end

-- One decision table, filled anew every look (a tick up to twenty times a second in a fight: no table per tick).
-- Shadow Word: Death's guard reads the same look (ApplyDeathGuard): the spells are asked once per tick.
local dec = { valid = false }
local function Decide(now, preEnemy)
    local flay = FlayLeft(now)
    local enemy = preEnemy ~= nil and (preEnemy == true) or (TargetEnemy() == true)
    -- A ready Mind Blast must not cover an instant while the player has to run.
    -- Only the channel's own stop (or its end time) releases HOLD FLAY.
    local moving = enemy and S.Moving()
    local mbReady = enemy and S.Knows("mindBlast") == true and S.Castable("mindBlast") and not S.Far("mindBlast")
        and not (moving and S.Moving("mindBlast"))
    local swdReady = enemy and S.Knows("shadowWordDeath") == true and S.Castable("shadowWordDeath") and S.InRange("shadowWordDeath") ~= false
    local flayReady = enemy and not moving and S.Knows("mindFlay") == true and S.Usable("mindFlay") == true and S.InRange("mindFlay") == true

    local d = dec
    d.valid = true
    d.state, d.palette, d.spell, d.lit, d.glow = "WAIT", "wait", "mindBlast", false, false
    d.why = moving and "moving" or enemy and "none ready" or "noTarget"
    d.mbReady, d.swdReady = mbReady, swdReady
    d.swdActive = (flay <= 0) and (not mbReady) and swdReady
    d.sacReady = (Db().priestSacrifice ~= false) and S.Knows("darkSacrifice") == true and S.Castable("darkSacrifice")
    d.flayLeft, d.flayDur = flay, st.flayDur
    if flay > 0 then
        -- The channel runs (hollow emerald, not filled: nothing to press, keep it going).
        d.state, d.palette, d.spell, d.lit, d.why = "HOLD FLAY", "run", "mindFlay", true, "channel"
    elseif mbReady then
        d.state, d.palette, d.lit, d.glow, d.why = "BLAST", "twist", true, true, "mb:ready"
    elseif flayReady then
        d.state, d.spell, d.lit, d.why = "FLAY", "mindFlay", true, "flay:usable"
    end
    return d
end
P.Decide = Decide

-- ---------------------------------------------------------------------------------------------
-- Native UnitHealthPercent dual step curves: guard Shadow Word: Death above recoil threshold.
-- ---------------------------------------------------------------------------------------------
local hpHighCurve, hpLowCurve, hpShare
local function HealthCurves(minHp)
    if hpHighCurve and hpLowCurve and hpShare == minHp then return hpHighCurve, hpLowCurve end
    local util = _G.C_CurveUtil
    local step = _G.Enum and _G.Enum.LuaCurveType and _G.Enum.LuaCurveType.Step
    if not (util and type(util.CreateCurve) == "function" and step) then return nil, nil, "no C_CurveUtil" end
    local ok, hi, lo = pcall(function()
        local cHi = util.CreateCurve()
        cHi:SetType(step)
        cHi:AddPoint(0, 0)
        cHi:AddPoint(minHp, 0)
        cHi:AddPoint(math.min(1, minHp + 0.001), 1)
        cHi:AddPoint(1, 1)
        local cLo = util.CreateCurve()
        cLo:SetType(step)
        cLo:AddPoint(0, 1)
        cLo:AddPoint(minHp, 1)
        cLo:AddPoint(math.min(1, minHp + 0.001), 0)
        cLo:AddPoint(1, 0)
        return cHi, cLo
    end)
    if not ok then return nil, nil, "curve refused" end
    hpHighCurve, hpLowCurve, hpShare = hi, lo, minHp
    return hi, lo
end

-- DEATH and LOW HP hidden, and why; the alpha set only where it changed.
local function HideDeath(t, why)
    if t._deathState ~= "zero" then
        t.deathReadyWrap:SetAlpha(0)
        t.deathDangerWrap:SetAlpha(0)
        t._deathState = "zero"
    end
    st.hpWhy = why
    if S.inCombat then Say("swd", why) end
end

-- d: the look of this tick (Decide), else the last one (a health change between ticks re-applies the curves only).
local function ApplyDeathGuard(t, now, d)
    if not (t and t.deathReadyWrap) then return end
    if not (d and d.valid) then d = Decide(now or ns.Now()) end
    if not S.inCombat then return HideDeath(t, "ooc") end
    if d.swdActive ~= true then
        return HideDeath(t, (d.flayLeft or 0) > 0 and "flay" or (d.mbReady == true and "mb" or "cd"))
    end
    local minHp = tonumber(Db().priestDeathHpMin) or 0.35
    if minHp <= 0 then
        if t._deathState ~= "always" then
            t.deathReadyWrap:SetAlpha(1)
            t.deathSafeWrap:SetAlpha(1)
            t.deathDangerWrap:SetAlpha(0)
            t._deathState = "always"
        end
        st.hpWhy = "always"
        Say("swd", "always")
        return
    end
    local get = _G.UnitHealthPercent
    if type(get) ~= "function" then return HideDeath(t, "no UnitHealthPercent") end
    local hiCv, loCv, why = HealthCurves(minHp)
    if why then return HideDeath(t, why) end
    local okHi, hiVal = pcall(get, "player", false, hiCv)
    local okLo, loVal = pcall(get, "player", false, loCv)
    if not (okHi and okLo) then return HideDeath(t, "health refused") end
    if not pcall(t.deathSafeWrap.SetAlpha, t.deathSafeWrap, hiVal) then return HideDeath(t, "alpha refused") end
    t._deathState = "curve"
    t.deathReadyWrap:SetAlpha(1)
    pcall(t.deathDangerWrap.SetAlpha, t.deathDangerWrap, loVal)
    -- Armed: the game shows DEATH above the threshold and LOW HP at or below it (the health never read here).
    st.hpWhy = "on"
    Say("swd", "armed(native)")
end

-- ---------------------------------------------------------------------------------------------
-- Dual native curves for Dark Sacrifice (1277324..1277328): Mana <= priestSacMana AND HP >= priestSacHp.
-- Same nested-alpha pattern as Feral.lua (zero secret reads; WoW multiplies parent * child alpha natively).
-- ---------------------------------------------------------------------------------------------
local sacManaCurve, sacManaFor, sacHpCurve, sacHpFor
local function SacCurves(mMax, hMin)
    local util = _G.C_CurveUtil
    local step = _G.Enum and _G.Enum.LuaCurveType and _G.Enum.LuaCurveType.Step
    if not (util and type(util.CreateCurve) == "function" and step) then return nil, nil, "no C_CurveUtil" end
    if not (sacManaCurve and sacManaFor == mMax) then
        local ok, cv = pcall(function()
            local c = util.CreateCurve()
            c:SetType(step)
            c:AddPoint(0, 1)
            c:AddPoint(mMax, 1)
            if mMax < 1 then c:AddPoint(math.min(1, mMax + 0.001), 0) end
            c:AddPoint(1, mMax >= 1 and 1 or 0)
            return c
        end)
        if not ok then return nil, nil, "mana curve refused" end
        sacManaCurve, sacManaFor = cv, mMax
    end
    if not (sacHpCurve and sacHpFor == hMin) then
        local ok, cv = pcall(function()
            local c = util.CreateCurve()
            c:SetType(step)
            c:AddPoint(0, hMin <= 0 and 1 or 0)
            if hMin > 0 then c:AddPoint(hMin, 1) end
            c:AddPoint(1, 1)
            return c
        end)
        if not ok then return nil, nil, "hp curve refused" end
        sacHpCurve, sacHpFor = cv, hMin
    end
    return sacManaCurve, sacHpCurve
end

local function HideSacrifice(t, why)
    if t._sacZero ~= true then t.sacReadyWrap:SetAlpha(0); t._sacZero = true end
    st.sacWhy = why
    -- Behind the channel or Mind Blast many times a fight: not noted, else the last decisions hold nothing else.
    if S.inCombat and why ~= "flay" and why ~= "mb" then Say("sac", why) end
end

local function ApplySacrifice(t, d)
    if not (t and t.sacReadyWrap) then return end
    local db = Db()
    if not S.inCombat then return HideSacrifice(t, "ooc") end
    if db.priestSacrifice == false then return HideSacrifice(t, "off") end
    if S.Knows("darkSacrifice") ~= true then return HideSacrifice(t, "unlearned") end
    if not ((d and d.valid) and d.sacReady == true or S.Castable("darkSacrifice")) then return HideSacrifice(t, "cd") end
    -- It covers the whole card: never the channel to hold, nor Mind Blast.
    if d and d.valid then
        if (d.flayLeft or 0) > 0 then return HideSacrifice(t, "flay") end
        if d.mbReady == true then return HideSacrifice(t, "mb") end
    end
    local getPow, getHp = _G.UnitPowerPercent, _G.UnitHealthPercent
    if type(getPow) ~= "function" then return HideSacrifice(t, "no UnitPowerPercent") end
    if type(getHp) ~= "function" then return HideSacrifice(t, "no UnitHealthPercent") end
    local mCv, hCv, why = SacCurves(tonumber(db.priestSacMana) or 0.60, tonumber(db.priestSacHp) or 0.50)
    if why then return HideSacrifice(t, why) end
    local pMana = _G.Enum and _G.Enum.PowerType and _G.Enum.PowerType.Mana or 0
    local okM, mVal = pcall(getPow, "player", pMana, false, mCv)
    if not okM then return HideSacrifice(t, "power refused") end
    local okH, hVal = pcall(getHp, "player", false, hCv)
    if not okH then return HideSacrifice(t, "health refused") end
    if not (pcall(t.sacManaWrap.SetAlpha, t.sacManaWrap, mVal) and pcall(t.sacHpWrap.SetAlpha, t.sacHpWrap, hVal)) then
        return HideSacrifice(t, "alpha refused")
    end
    t._sacZero = false
    t.sacReadyWrap:SetAlpha(1)
    st.sacWhy = "on"
    Say("sac", "armed(native)")
end

-- ---------------------------------------------------------------------------------------------
-- Independent movable missing-DoT chips (NO PAIN and NO PLAGUE; Specs.lua S.ChipAnchor).
-- ---------------------------------------------------------------------------------------------
local function PainOn()
    return TileOn() and Db().priestPain == true and S.Knows("shadowWordPain") ~= false
end
local function PlagueOn()
    return TileOn() and Db().priestPlague ~= false and S.Knows("devouringPlague") ~= false
end
P.PainOn, P.PlagueOn = PainOn, PlagueOn

local Update -- forward declaration for chip callbacks
local function RelayoutPriest()
    if S.Locked() then return end
    if P._tile and P._tile.Lay then P._tile.Lay() end
end
local painChip, plagueChip
painChip = S.ChipAnchor({
    key = "priestPain", label = L.PRIEST_PAIN_ANCHOR, class = "PRIEST", ownerKey = "priestShadowTile", module = m,
    x = -48, y = S.CHIP_Y, w = C.TAG_W, h = C.TAG_H, fixedW = true,
    word = "NO PAIN", decor = "shadowWordPain",
    group = "SWPain", unit = "target", filter = "HARMFUL|PLAYER", ranks = "shadowWordPain",
    enabled = PainOn,
    onMove = RelayoutPriest,
    onUnlock = function(on)
        if on or painChip.frame then Update(ns.Now()) end
    end,
})
plagueChip = S.ChipAnchor({
    key = "priestPlague", label = L.PRIEST_PLAGUE_ANCHOR, class = "PRIEST", ownerKey = "priestShadowTile", module = m,
    x = 48, y = S.CHIP_Y, w = C.TAG_W, h = C.TAG_H, fixedW = true,
    word = "NO PLAGUE", decor = "devouringPlague",
    group = "DevouringPlague", unit = "target", filter = "HARMFUL|PLAYER", ranks = "devouringPlague",
    enabled = PlagueOn,
    onMove = RelayoutPriest,
    onUnlock = function(on)
        if on or plagueChip.frame then Update(ns.Now()) end
    end,
})
P.pain, P.painAnchor = painChip, painChip.anchor
P.plague, P.plagueAnchor = plagueChip, plagueChip.anchor

-- ---------------------------------------------------------------------------------------------
-- Tile construction: two fixed cooldowns around the advice.
-- ---------------------------------------------------------------------------------------------
-- The highlight round the card in the frame of a head the game's curves show, so that it comes and goes with the word;
-- its kind picked anew out of a fight only (SyncHeadGlows).
local function HeadGlow(t, owner)
    local host = CreateFrame("Frame", nil, owner)
    host:SetAllPoints(t.main)
    host:SetFrameLevel(t.main:GetFrameLevel() + 3)
    local _, pick = S.CardGlow(host, nil, t.main)
    t.headGlows = t.headGlows or {}
    t.headGlows[#t.headGlows + 1] = pick
end

local function SyncHeadGlows(t)
    local kind, color = S.GlowKind(), S.GlowColor()
    if not t.headGlows or (t.headGlowKind == kind and t.headGlowColor == color) or S.Locked() then return end
    for _, pick in ipairs(t.headGlows) do pick(kind, color) end
    t.headGlowKind, t.headGlowColor = kind, color
end

-- A frame over the card's head at a level of its own, unseen until it is told otherwise.
local function Wrap(parent, level)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(S.CARD.W, S.CARD.HEAD)
    S.PlacePlaque(f, parent)
    f:SetFrameLevel(parent:GetFrameLevel() + level)
    f:SetAlpha(0)
    return f
end

local function BuildTile(parent, isSample)
    local K = S.Kit()
    if not K then return nil end
    local t = { parent = parent, isSample = isSample }
    -- In a row the ends are the fields themselves. DEATH can cover its own
    -- ready icon, but must leave the opposite countdown in sight.
    S.CardOnly(t, { own = { mindBlast = true }, mate = "shadowWordDeath" })
    if S.CARD.ROW then
        t.blast, t.death = t.main, t.card.hpMate
    else
        t.blast, t.death = S.CardThird(parent), S.CardThird(parent)
        t.flankL, t.flankR = t.blast, t.death
    end

    t.plates = {}
    for _, kind in ipairs({ "wait", "twist", "run" }) do
        local plate, text = S.Head(parent, K.PLAQUES[kind], "")
        plate:SetFrameLevel(parent:GetFrameLevel() + 6)
        plate:Hide()
        t.plates[kind] = { plate = plate, text = text }
    end

    -- Keep channel time off both countdowns. The row has room for it
    -- beside HOLD FLAY and for the running line below the word.
    if S.CARD.ROW then
        local run = t.plates.run
        t.channel = CreateFrame("Frame", nil, run.plate)
        t.channel:SetSize(S.CARD.PLATE, S.CARD.H)
        t.channel:SetPoint("CENTER")
        run.text.hpRoom = S.CARD.ROOM - 22
        run.text:ClearAllPoints()
        run.text:SetPoint("CENTER", -11, K.TEXT_DROP)
        local time = S.FieldTime(t.channel, { size = S.CARD.SIZE })
        time:ClearAllPoints()
        time:SetPoint("CENTER", t.channel, "CENTER", 29, K.TEXT_DROP)
    else
        t.channel = t.main
        S.FieldTime(t.channel)
    end
    S.FieldRun(t.channel, "run")

    if not isSample then
        -- SACRIFICE, shown by two curves one in the other (mana low, health high), under DEATH.
        local sacReady = Wrap(parent, 8)
        local sacMana = Wrap(sacReady, 1)
        local sacHp = Wrap(sacMana, 1)
        local sacWord = S.HeadFill(sacHp, K.PLAQUES.twist, "SACRIFICE", "picture")
        if S.CARD.ROW then
            -- Keep the spell on its gold plaque, clear of the two cooldowns.
            local badge = CreateFrame("Frame", nil, sacHp)
            badge:SetSize(S.CARD.PLATE, 18)
            badge:SetPoint("CENTER")
            S.DecoratePlaque(badge, sacWord, "darkSacrifice")
            t.sacBadge = badge
        else
            S.HeadPicture(sacHp, "darkSacrifice")
            HeadGlow(t, sacHp)
        end
        t.sacReadyWrap, t.sacManaWrap, t.sacHpWrap = sacReady, sacMana, sacHp

        -- DEATH above the health chosen, and under it LOW HP, a chip below the tile: the card then names the next spell.
        local ready = Wrap(parent, 12)
        local safe = Wrap(ready, 1)
        S.HeadFill(safe, K.PLAQUES.twist, "DEATH", "picture")
        S.HeadPicture(safe, "shadowWordDeath")
        HeadGlow(t, safe)
        local danger = CreateFrame("Frame", nil, parent)
        danger:SetSize(C.TAG_W + 12, C.TAG_H)
        danger:SetPoint("TOP", parent, "BOTTOM", 0, -8)
        danger:SetFrameLevel(parent:GetFrameLevel() + 8)
        K.PlaqueFill(danger, K.PLAQUES.warn)
        local word = K.PlaqueText(danger, "LOW HP", K.PLAQUES.warn, C.TAG_SIZE)
        word:SetPoint("CENTER", K.TEXT_NUDGE, K.TEXT_DROP)
        S.DecoratePlaque(danger, word, "shadowWordDeath", true)
        danger:SetAlpha(0)
        t.deathReadyWrap, t.deathSafeWrap, t.deathDangerWrap = ready, safe, danger
        SyncHeadGlows(t)
    end

    -- The room under the tile follows the highlight's kind (S.GlowRoom). Laid out of a fight only (Paint asks).
    function t.Lay()
        local w, up = S.CardLay(t)
        if not S.CARD.ROW then
            w = S.CardRow(parent, t.card, { t.blast }, { t.death })
            t.width = w
        end
        if t.deathDangerWrap then
            local drop = t.anchor and S.ChipClearDrop(t.anchor, C.TAG_W + 12, up, "PRIEST") or t.belowGap
            t.dangerDrop = drop
            t.deathDangerWrap:ClearAllPoints()
            t.deathDangerWrap:SetPoint("TOP", parent, "BOTTOM", 0, -drop)
        end
        return w
    end
    t.Lay()
    return t
end
P.BuildTile = BuildTile

local function PaintFlay(t, left, dur)
    if left > 0 and dur > 0 then
        -- The time anew only when its tenth changes (no string per tick; UI.TimeText cuts to the tenth).
        local tenths = math.floor(left * 10 + 1e-6)
        if t.tenths ~= tenths then S.SetTime(t.channel, left); t.tenths = tenths end
        S.SetRun(t.channel, math.min(1, left / dur), "run")
    elseif t.tenths then
        S.SetTime(t.channel, nil)
        S.SetRun(t.channel, nil)
        t.tenths = nil
    end
end

local function Paint(t, d, isPreview)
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
    -- CardSpell updates both ends of a row together. Only the card has
    -- a third, changing picture under the word.
    if S.CARD.ROW then
        S.CardSpell(t.blast, "mindBlast", not isPreview)
    else
        S.CardSpell(t.main, d.spell, false)
        S.Lit(t.main, d.lit == true)
    end
    S.SideSpells(t, "mindBlast", "shadowWordDeath", not isPreview, not isPreview)
    S.Lit(t.blast, isPreview or d.mbReady == true)
    S.Lit(t.death, isPreview or d.swdReady == true)
    -- Laid anew only where the highlight's kind changed, and out of a fight.
    local glowKind, color = S.GlowKind(), S.GlowColor()
    if t.layKind ~= glowKind and not S.Locked() then
        local w = t.Lay()
        if t.anchor then t.anchor.w = w end
    end
    SyncHeadGlows(t)
    local glow = d.glow == true
    if t.glowAt ~= glow or t.glowKind ~= glowKind or t.glowColor ~= color then
        t.main.glow(glow and glowKind or "none", color)
        t.glowAt, t.glowKind, t.glowColor = glow, glowKind, color
    end
    PaintFlay(t, d.flayLeft or 0, d.flayDur or 0)
end
P.Paint = Paint

local anchor = S.Anchor("priestShadowTile", L.PRIEST_TILE_NAME, 0, -190, C.W, C.H)
anchor.module = m
anchor.enabled = TileOn
anchor.OnMove = RelayoutPriest
-- Automatic independent chips sit above this stack. Only attached rows
-- reserve space below it, without asking the stack for its own position.
local function RowDepth(class)
    local db = Db()
    local _, up = S.GlowRoom(C.W, C.H)
    local reach = S.ChipBottomExtra(anchor, class)
    local minHp = tonumber(db.priestDeathHpMin)
    if minHp == nil then minHp = C.DEATH_HP_MIN end
    if minHp > 0 then
        local dangerReach = S.ChipClearDrop(anchor, C.TAG_W + 12, up, class) + C.TAG_H
        if dangerReach > reach then reach = dangerReach end
    end
    return reach
end
anchor.bottomExtra = function() return RowDepth("PRIEST") end
anchor.attachedDepth = RowDepth
P.anchor = anchor

local tile, unlocked

local function Tile()
    if tile then return tile end
    if not (S.Active(m) and TileOn()) then return nil end
    if S.Locked() then return nil end
    local f = S.AnchorFrame(anchor)
    S.Visible(f, false)   -- unseen until it is built: a build that breaks off leaves no black field
    tile = BuildTile(f, false)
    if tile then
        P._tile = tile
        tile.frame = f
        tile.anchor = anchor
        tile.Lay()
        anchor.w = tile.width
        S.Visible(f, false)
    end
    return tile
end
P.Tile = Tile

local function Sweeps()
    if not tile or not st.shown or not ns.ClassDisplaysEnabled() then return end
    S.CardSpell(tile.blast)
    if not S.CARD.ROW then S.CardSpell(tile.death) end
end

local SAMPLE = { state = "HOLD FLAY", palette = "run", spell = "mindFlay", lit = true, flayLeft = 1.8, flayDur = 3.0 }

local function UpdateDots(on, preEnemy, hasPreEnemy)
    local db = Db()
    local wantPain = on and db.priestPain == true and S.Knows("shadowWordPain") ~= false
    local wantPlague = on and db.priestPlague ~= false and S.Knows("devouringPlague") ~= false
    local enemy
    if S.inCombat and (wantPain or wantPlague) then
        enemy = hasPreEnemy and preEnemy or TargetEnemy()
    end
    local livePain = enemy == true and S.Knows("shadowWordPain") == true
    local showPain, painWinShown = painChip.Apply(wantPain, livePain)
    st.painWhy = painChip.why
    local painReason
    if showPain then
        painReason = "on"
    elseif not wantPain then
        painReason = (db.priestPain ~= true and "off") or (S.Knows("shadowWordPain") == false and "unlearned") or "tileOff"
    elseif not S.inCombat then
        painReason = "ooc"
    elseif S.Knows("shadowWordPain") ~= true then
        painReason = "unlearned"
    elseif painChip.win == nil then
        painReason = painChip.pending and "fight" or (painChip.failed and "failed" or "notBuilt")
    elseif not painWinShown then
        painReason = "fight"
    else
        painReason = "no target"
    end
    st.painShow = painReason
    painChip.armWhy = painReason

    local canPlague = enemy == true and S.Knows("devouringPlague") == true and S.Castable("devouringPlague")
    local showPlague, plagueWinShown = plagueChip.Apply(wantPlague, canPlague)
    local plagueReason
    if showPlague then
        plagueReason = "on"
    elseif not wantPlague then
        plagueReason = (db.priestPlague == false and "off") or (S.Knows("devouringPlague") == false and "unlearned") or "tileOff"
    elseif not S.inCombat then
        plagueReason = "ooc"
    elseif S.Knows("devouringPlague") ~= true then
        plagueReason = "unlearned"
    elseif plagueChip.win == nil then
        plagueReason = plagueChip.pending and "fight" or (plagueChip.failed and "failed" or "notBuilt")
    elseif not plagueWinShown then
        plagueReason = "fight"
    elseif enemy ~= true then
        plagueReason = "no target"
    else
        plagueReason = "cd"
    end
    st.plagueWhy = plagueReason
    plagueChip.armWhy = plagueReason
    if S.inCombat then Say("pain", st.painShow); Say("plague", st.plagueWhy) end
end

local function RefreshTargetAuras()
    if PainOn() then painChip.RefreshTarget() end
    if PlagueOn() then plagueChip.RefreshTarget() end
end

-- Out of a fight none of the game's heads stands over the card.
local function HideHeads(t)
    t._deathState, t._sacZero = "zero", true
    t.deathReadyWrap:SetAlpha(0)
    t.deathDangerWrap:SetAlpha(0)
    t.sacReadyWrap:SetAlpha(0)
end

Update = function(now)
    now = now or ns.Now()
    if not S.Active(m) then return end
    local on = TileOn()
    local enabled = ns.ClassDisplaysEnabled()
    if enabled and st.disabled then
        RefreshTargetAuras()
    end
    st.disabled = not enabled
    local t = tile or (on and Tile()) or nil
    local enemy, hasEnemy = nil, false
    if t then
        local show = on and S.inCombat
        local resume = show and not st.shown and t.blast.hpSweep == true
        st.shown = show
        st.tileWhy = not enabled and "classDisplays" or not on and (Db().priestTile == "off" and "option" or "noTalent")
            or (not S.inCombat and (unlocked and "unlocked" or "ooc")) or "shown"
        if S.inCombat then Say("tile", st.tileWhy) end
        if show then
            enemy, hasEnemy = TargetEnemy(), true
            local d = Decide(now, enemy)
            st.state, st.why = d.state, d.why
            Say("rec", d.state, d.why)
            Paint(t, d, false)
            if resume then Sweeps() end
            ApplyDeathGuard(t, now, d)
            ApplySacrifice(t, d)
            S.Visible(t.frame, true)
        elseif unlocked and on then
            HideHeads(t)
            Paint(t, SAMPLE, true)
            S.Visible(t.frame, true)
        else
            HideHeads(t)
            S.Visible(t.frame, false)
        end
        if t.Lay and not S.Locked() then
            local _, up = S.GlowRoom(C.W, C.H)
            local dropChanged = t.anchor and t.dangerDrop ~= S.ChipClearDrop(t.anchor, C.TAG_W + 12, up, "PRIEST")
            if t.layKind ~= S.GlowKind() or dropChanged then
                local w = t.Lay()
                if t.anchor then t.anchor.w = w end
            end
        end
    else
        st.shown = false
    end
    UpdateDots(on, enemy, hasEnemy)
end
P.Update = Update

anchor.OnUnlock = function(on)
    unlocked = on == true
    if not S.inCombat then
        local ok, err = pcall(Update, ns.Now())
        if not ok then Fail(err) end
    end
end

-- The tick runs in a fight only, and only for a priest: OnCombat shows it (S.Active modules only), the fight's end
-- hides it (else every class runs this OnUpdate every frame). Twenty times a second while Mind Flay
-- channels, else ten.
local driver = CreateFrame("Frame")
driver:Hide()
P.driver = driver
local acc, fullAcc = 0, 0
driver:SetScript("OnUpdate", function(_, elapsed)
    local dt = elapsed or 0
    acc = acc + dt
    fullAcc = fullAcc + dt
    local flaying = st.flayEnd ~= nil
    if acc < (flaying and C.TICK or 0.2) then return end
    acc = 0
    if not (ns.db and S.Active(m) and S.inCombat) then driver:Hide(); return end
    local now = ns.Now()
    -- During Mind Flay, update the smooth 20 Hz bar/timer every 0.05 s, but only run full
    -- Decide/Paint/ApplyDeathGuard/ApplySacrifice at 10 Hz (or immediately when Flay finishes).
    if flaying and fullAcc < C.TICK_IDLE and tile and st.shown and st.flayEnd and now < st.flayEnd then
        local left = st.flayEnd - now
        local dur = st.flayStart and (st.flayEnd - st.flayStart) or C.FLAY_DUR
        if dur <= 0 then dur = C.FLAY_DUR end
        PaintFlay(tile, left, dur)
        return
    end
    fullAcc = 0
    local on = TileOn()
    local ok, err = pcall(Update, now)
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
    return P.TileOn() or st.flayEnd ~= nil
end

function m.OnEvent(_, event, a1, a2, a3, a4)
    -- Remember the player's channel and cooldowns across a display pause without repainting.
    if event ~= "PLAYER_ENTERING_WORLD" and event ~= "PLAYER_DEAD" and not (P.TileOn() or st.flayEnd ~= nil) then
        return
    end
    local enabled = ns.ClassDisplaysEnabled()
    local live = enabled and S.inCombat
    local now = ns.Now()
    if event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
        if Plain(a1) and a1 == "player" and Num(a3) and S.Is("mindFlay", a3) then
            if event == "UNIT_SPELLCAST_CHANNEL_START" then st.flayGuid = Guid(a2) end
            ReadChannel(now, event == "UNIT_SPELLCAST_CHANNEL_UPDATE")
            if live then Update(now) end
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if Plain(a1) and a1 == "player" and (not Num(a3) or S.Is("mindFlay", a3)) then
            -- The stop of an older cast (a clipped Mind Flay whose stop came after the next one's start) keeps the bar.
            local guid = Guid(a2)
            if guid and st.flayGuid and guid ~= st.flayGuid then return end
            st.flayStart, st.flayEnd, st.flayGuid = nil, nil, nil
            if live then Update(now) end
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not (Plain(a1) and a1 == "player" and Num(a3)) then return end
        local id = a3
        if S.Is("mindBlast", id) then S.Cast("mindBlast"); Sweeps(); if live then Update(now) end
        elseif S.Is("shadowWordDeath", id) then S.Cast("shadowWordDeath"); Sweeps(); if live then Update(now) end
        elseif S.Is("devouringPlague", id) then S.Cast("devouringPlague"); if live then Update(now) end
        elseif S.Is("darkSacrifice", id) then S.Cast("darkSacrifice"); if live then Update(now) end
        end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        S.CooldownEvent(a1, a2, a3, a4)
        Sweeps()
        if live then Update(now) end
    elseif event == "UNIT_HEALTH" and enabled then
        -- Every health change in a fight: the curves applied anew with the tick's last look (no spell asked here).
        if Plain(a1) and a1 == "player" and S.inCombat and st.shown and tile then
            ApplyDeathGuard(tile, now, dec)
            ApplySacrifice(tile, dec)
        end
    elseif event == "UNIT_POWER_FREQUENT" and enabled then
        if Plain(a1) and a1 == "player" and S.inCombat and st.shown and tile then ApplySacrifice(tile, dec) end
    elseif event == "PLAYER_TARGET_CHANGED" and enabled then
        RefreshTargetAuras()
        if live then Update(now) end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_DEAD" then
        st.flayStart, st.flayEnd, st.flayGuid = nil, nil, nil
        if not enabled then return end
        if event == "PLAYER_ENTERING_WORLD" then Drive(S.inCombat) end
        Tile()
        Update(now)
    end
end

function m.OnCombat(_, entering)
    if entering then Unsay() end
    local now = ns.Now()
    Drive(entering)
    if entering then
        RefreshTargetAuras()
        Update(now)
        return
    end
    st.flayStart, st.flayEnd, st.flayGuid = nil, nil, nil
    dec.valid = false
    Update(now)
end

function m.OnProfile()
    if not S.Active(m) then return end
    local t = Tile()
    if t then
        t.main.hpSpell, t.blast.hpSpell, t.death.hpSpell = nil, nil, nil
    end
    Update(ns.Now())
    if t and t.Lay and not S.Locked() then t.Lay() end
end

-- /hc check: talents, whether the tile shows and why, the advice and why (Mind Flay's hold, Mind Blast), Shadow Word:
-- Death's guard (its threshold is a setting; the health is never read), NO PAIN / NO PLAGUE and the display. Runs
-- without a tile (a healer, switched off, before its first build): it then says why there is none.
function m.Check(_, add)
    local db = Db()
    add(("talents sf=%s imf=%s ed=%s"):format(TF(S.Talent("shadowform")), TF(S.Talent("improvedMindFlay")), TF(S.Talent("earlyDemise"))))
    local why
    if not S.Active(m) then why = "class"
    elseif not ns.ClassDisplaysEnabled(db) then why = "classDisplays"
    elseif db.priestTile == "off" then why = "option"
    elseif not TileOn() then why = "noTalent:sf/imf/flay"
    elseif not tile then why = S.Locked() and "notBuilt(combat)" or "notBuilt"
    elseif not S.inCombat then why = unlocked and "unlocked" or "ooc"
    else why = "shown" end
    add(("active=%s why=%s"):format((why == "shown" or why == "ooc" or why == "unlocked") and "yes" or "no", why))
    add(("tile=%s/%s state=%s"):format(tostring(db.priestTile), TileOn() and "on" or "off", tostring(st.state)))
    -- One part each: a refusal's reason can be long (S.Wrap cuts a part at 74 characters).
    add(("hp=%s(%d%%)"):format(st.hpWhy, math.floor((tonumber(db.priestDeathHpMin) or 0.35) * 100 + 0.5)))
    add(("sac=%s(%d%%/%d%%) ds=%s"):format(st.sacWhy, math.floor((tonumber(db.priestSacMana) or 0.60) * 100 + 0.5),
        math.floor((tonumber(db.priestSacHp) or 0.50) * 100 + 0.5), SpellWord("darkSacrifice")))
    add(("pain=%s/%s"):format(st.painWhy, TF(S.Knows("shadowWordPain"))))
    add(("plague=%s/%s"):format(st.plagueWhy, TF(S.Knows("devouringPlague"))))
    local left = FlayLeft(ns.Now())
    add(("recWhy=%s flay=%s guid=%s mb=%s swd=%s mf=%s dp=%s"):format(tostring(st.why or "none"),
        left > 0 and ("%.1fs"):format(left) or "off", st.flayGuid and "yes" or "no", SpellWord("mindBlast"),
        SpellWord("shadowWordDeath"), SpellWord("mindFlay", true), SpellWord("devouringPlague")))
    add(("painShow=%s painChip=%s plagueChip=%s"):format(tostring(st.painShow or "none"), Seen(painChip.win),
        Seen(plagueChip.win)))
    if PainOn() or painChip.built or painChip.failed or painChip.pending then
        add(painChip.CheckLine("painAnchor", st.painShow))
    end
    if PlagueOn() or plagueChip.built or plagueChip.failed or plagueChip.pending then
        add(plagueChip.CheckLine("plagueAnchor", st.plagueWhy))
    end
    if tile then
        add(("frame=%s glow=%s kind=%s guard=%s sacHead=%s"):format(Seen(tile.frame), TF(tile.glowAt),
            tostring(tile.glowKind or S.GlowKind()), tile.deathReadyWrap and "built" or "none", tile.sacReadyWrap and "built" or "none"))
        -- The card as painted: its word, its picture's spell, Mind Flay's time and line.
        local time = tile.tenths and rawget(tile.channel, "hpTime")
        add(("look word=%s/%s spell=%s lit=%s"):format(tostring(tile.word or "-"), tostring(tile.kind or "-"),
            tostring(tile.main.hpSpell or "-"), TF(tile.main._lit)))
        local flag = S.CARD.ROW and "hpRuns" or "hpSweep"
        add(("cdLeft=MB/%s cdRight=SWD/%s"):format(TF(rawget(tile.blast, flag)), TF(rawget(tile.death, flag))))
        add(("time=%s run=%s"):format(time and (rawget(time, "text") or time:GetText()) or "-", tile.tenths and "run" or "-"))
    else
        add("frame=none")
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
    local function Refresh()
        t.glowAt, t.layKind = nil, nil
        Paint(t, SAMPLE, true)
        f:SetSize(t.width, C.H)
    end
    Refresh()
    f.tile, f.Refresh = t, Refresh
    return f
end
P.Sample = Sample

S.Page({
    key = "priestShadow", group = "priest", name = L.PRIEST_PAGE, module = m, order = 70, icon = S.SPEC_ICON.priestShadow,
    sample = Sample, sub = L.PRIEST_PAGE_SUB,
    build = function(page, kit)
        local Lk = kit.L
        kit.Heading(page, Lk.PRIEST_SEC, 15473)
        kit.SegmentRow(page, "priestTile", Lk.PRIEST_TILE, Lk.PRIEST_TILE_TIP, 180,
            { { "auto", Lk.PRIEST_AUTO }, { "on", Lk.PRIEST_ON }, { "off", Lk.PRIEST_OFF } })
        -- 0 turns the guard off and says "Off" there (SpecKit.OffAtZero).
        local swdFormat = kit.OffAtZero and kit.OffAtZero(kit.Percent) or kit.Percent
        kit.SliderRow(page, "priestDeathHpMin", Lk.PRIEST_SWD_HP, Lk.PRIEST_SWD_HP_TIP, 0.00, 0.55, 0.05, swdFormat, true)
        kit.ToggleRow(page, "priestPain", Lk.PRIEST_PAIN, Lk.PRIEST_PAIN_TIP)
        kit.ToggleRow(page, "priestPlague", Lk.PRIEST_PLAGUE, Lk.PRIEST_PLAGUE_TIP)
        -- Dark Sacrifice: its switch and its two limits, dimmed while it is off.
        kit.Heading(page, Lk.PRIEST_SEC_SAC, 1277324)
        kit.ToggleRow(page, "priestSacrifice", Lk.PRIEST_SAC, Lk.PRIEST_SAC_TIP)
        kit.SliderRow(page, "priestSacMana", Lk.PRIEST_SAC_MANA, Lk.PRIEST_SAC_MANA_TIP, 0.20, 0.90, 0.05, kit.Percent, true).dimBy = "priestSacrifice"
        kit.SliderRow(page, "priestSacHp", Lk.PRIEST_SAC_HP, Lk.PRIEST_SAC_HP_TIP, 0.15, 0.85, 0.05, kit.Percent, true).dimBy = "priestSacrifice"
    end,
})

return P
