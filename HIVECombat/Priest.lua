-- Priest.lua: Shadow Priest Mind Flay No-Clip & Shadow Word: Death recoil-guard tile
-- for WoW Forever (Interface 16001).
--
-- Grounded in Forever game data (wowsims/forever a73af71451):
--   * Improved Mind Flay (talent 1225139, Build 1.60.1.71309: 18%/35% tick scaling): clipping the
--     final tick loses heavy damage. Tracks active Mind Flay channels via UNIT_SPELLCAST_CHANNEL_START/STOP
--     (with UnitChannelInfo("player") duration, fallback 3.0 s) and displays HOLD FLAY + countdown bar.
--   * Shadow Word: Death (1309595..1309636, 18 s CD, 30% max-HP recoil): gated natively by Blizzard's
--     UnitHealthPercent("player", false, curve) dual step curves so DEATH + highlight appear ONLY while
--     your HP stays above your chosen safety threshold (default 35%), while an inverse LOW HP tag warns
--     when SW:D is off cooldown but unsafe to press (zero secret health reads).
--   * Mind Blast (8092..10947, 8 s CD): tracked on the left field with native cooldown sweep.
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

local INK = S.INK   -- obsidian (UI.COLOR.ink; its fallback in Specs.lua)

local C = {
    TICK = 0.05,        -- while Mind Flay channels (its bar and tenths)
    TICK_IDLE = 0.1,    -- else
    MB_CD = 8,
    SWD_CD = 18,
    DP_CD = 24,
    SAC_CD = 600,
    FLAY_DUR = 3.0,
    DEATH_HP_MIN = 0.35,
    W = S.TILE.ICON_W * 2 + S.TILE.MID,
    H = S.TILE.H,
    ICON = S.TILE.ICON_W,
    PLATE_W = S.TILE.PLATE_W or 72,
    -- The chips 18 high with their word at 12 (NO PLAGUE with its icon needs 21 + 62 + 7, so
    -- 90 for both); Mind Flay's time in the middle of its field with a foot line instead of a shaded box and a
    -- bar over the icon; Dark Sacrifice a side field of 34 on the band instead of a 94 x 16 chip. The
    -- two marks under the plaque only doubled the fields' state and are gone.
    TAG_W = 90,
    SAC_W = S.TILE.FIELD or 34,
    TAG_H = S.TILE.TAG_H or 18,
    TAG_SIZE = S.TILE.TAG_SIZE or 12,
    TAG_GAP = 4,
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
        "HOLD FLAY until your Mind Flay is done, BLAST and DEATH when they're ready.",
        "HOLD FLAY, bis Gedankenschinden durch ist, BLAST und DEATH, wenn sie bereit sind.",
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
        "Lights up in combat when you need the mana and can spare the health.",
        "Leuchtet im Kampf auf, wenn du das Mana brauchst und das Leben übrig hast.",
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
---@type-narrows v number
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

local function TargetEnemy()
    local okE, exists = pcall(_G.UnitExists, "target")
    if not (okE and Plain(exists) and exists == true) then return false end
    local okA, attack = pcall(_G.UnitCanAttack, "player", "target")
    local okD, dead = pcall(_G.UnitIsDead, "target")
    if not (okA and Plain(attack) and okD and Plain(dead)) then return nil end
    return attack == true and dead ~= true
end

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
    local mbReady = enemy and S.Knows("mindBlast") == true and S.Castable("mindBlast") and S.InRange("mindBlast") ~= false
    local swdReady = enemy and S.Knows("shadowWordDeath") == true and S.Castable("shadowWordDeath") and S.InRange("shadowWordDeath") ~= false
    local flayReady = enemy and S.Knows("mindFlay") == true and S.Usable("mindFlay") == true and S.InRange("mindFlay") == true

    local d = dec
    d.valid = true
    d.state, d.palette, d.glow, d.why = "WAIT", "wait", nil, enemy and "none ready" or "noTarget"
    d.mbLit, d.swdLit = mbReady, swdReady
    d.mbReady = mbReady
    d.swdActive = (flay <= 0) and (not mbReady) and swdReady
    d.sacReady = (Db().priestSacrifice ~= false) and S.Knows("darkSacrifice") == true and S.Castable("darkSacrifice")
    d.flayLeft, d.flayDur = flay, st.flayDur
    d.dot1, d.dot2 = mbReady, swdReady
    if flay > 0 then
        -- The channel runs (hollow emerald, not filled: nothing to press, keep it going).
        d.state, d.palette, d.why = "HOLD FLAY", "run", "channel"
    elseif mbReady then
        d.state, d.palette, d.glow, d.why = "BLAST", "twist", "left", "mb:ready"
    elseif flayReady then
        d.state, d.palette, d.why = "FLAY", "wait", "flay:usable"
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

-- d: the look of this tick (Decide), else the last one (a health change between ticks re-applies the curves only).
local function ApplyDeathGuard(t, now, d)
    if not (t and t.deathReadyWrap and t.deathSafeWrap and t.deathDangerWrap) then return end
    local db = Db()
    if not (d and d.valid) then d = Decide(now or ns.Now()) end
    local flay = d.flayLeft or 0
    local mbReady = d.mbReady == true
    local swdReady = S.inCombat and d.swdActive == true
    if not swdReady then
        if t._deathState ~= "zero" then
            t.deathReadyWrap:SetAlpha(0)
            t.deathDangerWrap:SetAlpha(0)
            if t.right and t.right.glowTop then t.right.glowTop:SetAlpha(0) end
            t._deathState = "zero"
        end
        st.hpWhy = not S.inCombat and "ooc" or (flay > 0 and "flay" or (mbReady and "mb" or "cd"))
        if S.inCombat then Say("swd", st.hpWhy) end
        return
    end
    local minHp = tonumber(db.priestDeathHpMin) or 0.35
    if minHp <= 0 then
        if t._deathState ~= "always" then
            t.deathReadyWrap:SetAlpha(1)
            t.deathSafeWrap:SetAlpha(1)
            t.deathDangerWrap:SetAlpha(0)
            if t.right and t.right.glowTop then t.right.glowTop:SetAlpha(1) end
            t._deathState = "always"
        end
        st.hpWhy = "always"
        Say("swd", "always")
        return
    end
    local get = _G.UnitHealthPercent
    local hiCv, loCv, why = HealthCurves(minHp)
    if type(get) ~= "function" then why = "no UnitHealthPercent" end
    if why then
        if t._deathState ~= "zero" then
            t.deathReadyWrap:SetAlpha(0)
            t.deathDangerWrap:SetAlpha(0)
            if t.right and t.right.glowTop then t.right.glowTop:SetAlpha(0) end
            t._deathState = "zero"
        end
        st.hpWhy = why
        Say("swd", why)
        return
    end
    local okHi, hiVal = pcall(get, "player", false, hiCv)
    local okLo, loVal = pcall(get, "player", false, loCv)
    if not (okHi and okLo) then
        if t._deathState ~= "zero" then
            t.deathReadyWrap:SetAlpha(0)
            t.deathDangerWrap:SetAlpha(0)
            if t.right and t.right.glowTop then t.right.glowTop:SetAlpha(0) end
            t._deathState = "zero"
        end
        st.hpWhy = "health refused"
        Say("swd", st.hpWhy)
        return
    end
    local okSet = pcall(t.deathSafeWrap.SetAlpha, t.deathSafeWrap, hiVal)
    if not okSet then
        if t._deathState ~= "zero" then
            t.deathReadyWrap:SetAlpha(0)
            t.deathDangerWrap:SetAlpha(0)
            if t.right and t.right.glowTop then t.right.glowTop:SetAlpha(0) end
            t._deathState = "zero"
        end
        st.hpWhy = "alpha refused"
        Say("swd", st.hpWhy)
        return
    end
    t._deathState = "curve"
    t.deathReadyWrap:SetAlpha(1)
    pcall(t.deathDangerWrap.SetAlpha, t.deathDangerWrap, loVal)
    if t.right and t.right.glowTop then pcall(t.right.glowTop.SetAlpha, t.right.glowTop, hiVal) end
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

local function ApplySacrifice(t, d)
    if not (t and t.sacReadyWrap and t.sacManaWrap and t.sacHpWrap) then return end
    local db = Db()
    if not S.inCombat then
        if t._sacZero ~= true then t.sacReadyWrap:SetAlpha(0); t._sacZero = true end
        st.sacWhy = "ooc"
        return
    end
    if db.priestSacrifice == false then
        if t._sacZero ~= true then t.sacReadyWrap:SetAlpha(0); t._sacZero = true end
        st.sacWhy = "off"
        Say("sac", "off")
        return
    end
    if S.Knows("darkSacrifice") ~= true then
        if t._sacZero ~= true then t.sacReadyWrap:SetAlpha(0); t._sacZero = true end
        st.sacWhy = "unlearned"
        Say("sac", "unlearned")
        return
    end
    local ready = (d and d.valid) and d.sacReady == true or S.Castable("darkSacrifice")
    if not ready then
        if t._sacZero ~= true then t.sacReadyWrap:SetAlpha(0); t._sacZero = true end
        st.sacWhy = "cd"
        Say("sac", "cd")
        return
    end
    local getPow, getHp = _G.UnitPowerPercent, _G.UnitHealthPercent
    local mMax = tonumber(db.priestSacMana) or 0.60
    local hMin = tonumber(db.priestSacHp) or 0.50
    local mCv, hCv, why = SacCurves(mMax, hMin)
    if type(getPow) ~= "function" then why = "no UnitPowerPercent"
    elseif type(getHp) ~= "function" then why = "no UnitHealthPercent" end
    if why then
        if t._sacZero ~= true then t.sacReadyWrap:SetAlpha(0); t._sacZero = true end
        st.sacWhy = why
        Say("sac", why)
        return
    end
    local pMana = _G.Enum and _G.Enum.PowerType and _G.Enum.PowerType.Mana or 0
    local okM, mVal = pcall(getPow, "player", pMana, false, mCv)
    local okH, hVal = pcall(getHp, "player", false, hCv)
    if not okM then
        if t._sacZero ~= true then t.sacReadyWrap:SetAlpha(0); t._sacZero = true end
        st.sacWhy = "power refused"
        Say("sac", st.sacWhy)
        return
    end
    if not okH then
        if t._sacZero ~= true then t.sacReadyWrap:SetAlpha(0); t._sacZero = true end
        st.sacWhy = "health refused"
        Say("sac", st.sacWhy)
        return
    end
    local okSetM = pcall(t.sacManaWrap.SetAlpha, t.sacManaWrap, mVal)
    local okSetH = pcall(t.sacHpWrap.SetAlpha, t.sacHpWrap, hVal)
    if not (okSetM and okSetH) then
        if t._sacZero ~= true then t.sacReadyWrap:SetAlpha(0); t._sacZero = true end
        st.sacWhy = "alpha refused"
        Say("sac", st.sacWhy)
        return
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
-- Tile construction (shared Row geometry).
-- ---------------------------------------------------------------------------------------------
local function Field(parent, point, x)
    local K = S.Kit()
    local f = S.Field(parent, C.H)
    f:SetSize(C.ICON, C.H)
    f:SetPoint(point, parent, point, x, 0)
    K.Crop(f.icon, C.ICON - 2, C.H - 2)
    local glowWrap = CreateFrame("Frame", nil, f)
    glowWrap:SetAllPoints(f)
    local _, pick = K.Glow(glowWrap, nil, C.ICON, C.H)
    f.glowTop, f.glow = glowWrap, pick
    pick("none")
    return f
end

local function BuildTile(parent, isSample)
    local K = S.Kit()
    if not K then return nil end
    local t = { parent = parent, isSample = isSample }
    K.Solid(parent, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
    local middle = K.Solid(parent, "BORDER", INK)
    middle:SetPoint("TOPLEFT", C.ICON + 1, -1)
    middle:SetPoint("BOTTOMRIGHT", -(C.ICON + 1), 1)
    t.left = Field(parent, "TOPLEFT", 0)
    t.right = Field(parent, "TOPRIGHT", 0)

    -- Mind Flay's channel on the left field: its time in the middle, the time left as the running foot line.
    t.seconds = S.FieldTime(t.left)
    t.bar = S.FieldRun(t.left, "run")
    S.SetTime(t.left, nil)

    t.plates = {}
    for _, kind in ipairs({ "wait", "twist", "run", "warn" }) do
        local plate, text = K.Plate(parent, K.PLAQUES[kind], "", C.PLATE_W, K.BADGE_H, K.BADGE_SIZE)
        S.PlacePlaque(plate, parent)
        plate:SetFrameLevel(parent:GetFrameLevel() + 6)
        plate:Hide()
        t.plates[kind] = { plate = plate, text = text }
    end

    -- Native health-gated DEATH plaque overlay (above base plaque when HP > minHp and SW:D is ready).
    local readyWrap = CreateFrame("Frame", nil, parent)
    readyWrap:SetSize(C.PLATE_W, K.BADGE_H)
    S.PlacePlaque(readyWrap, parent)
    readyWrap:SetFrameLevel(parent:GetFrameLevel() + 9)
    local safeWrap = CreateFrame("Frame", nil, readyWrap)
    safeWrap:SetAllPoints(readyWrap)
    local deathPlate = K.Plate(safeWrap, K.PLAQUES.twist, "DEATH", C.PLATE_W, K.BADGE_H, K.BADGE_SIZE)
    deathPlate:SetAllPoints(safeWrap)
    deathPlate:Show()
    -- Inverse LOW HP tag below the tile when SW:D is ready but HP <= minHp.
    local dangerWrap = CreateFrame("Frame", nil, parent)
    dangerWrap:SetSize(C.TAG_W + 12, C.TAG_H)
    dangerWrap:SetPoint("TOP", parent, "BOTTOM", 0, -8)
    dangerWrap:SetFrameLevel(parent:GetFrameLevel() + 8)
    K.PlaqueFill(dangerWrap, K.PLAQUES.warn)
    local dangerWord = K.PlaqueText(dangerWrap, "LOW HP", K.PLAQUES.warn, C.TAG_SIZE)
    dangerWord:SetPoint("CENTER", 0, K.TEXT_DROP)
    S.DecoratePlaque(dangerWrap, dangerWord, "shadowWordDeath", true)
    if isSample then
        readyWrap:Hide()
        dangerWrap:Hide()
    else
        readyWrap:Show(); readyWrap:SetAlpha(0)
        safeWrap:Show(); safeWrap:SetAlpha(0)
        dangerWrap:Show(); dangerWrap:SetAlpha(0)
    end
    t.deathReadyWrap, t.deathSafeWrap, t.deathDangerWrap = readyWrap, safeWrap, dangerWrap

    -- Dual-curve Dark Sacrifice cue beside the tile (Mana <= priestSacMana AND HP >= priestSacHp):
    -- a side field of 34 with its spell's icon (the side fields' form: Cold Snap, TRAP, NOVA), lit with the chosen
    -- highlight (it is the one thing to do now), on the band that joins it to the tile; the band's piece lies in
    -- the curves' frames, so that it comes and goes with the field.
    local sacReady = CreateFrame("Frame", nil, parent)
    sacReady:SetSize(C.SAC_W, C.H)
    sacReady:SetPoint("LEFT", parent, "RIGHT", 12, 0)
    sacReady:SetFrameLevel(parent:GetFrameLevel() + 8)
    local sacMana = CreateFrame("Frame", nil, sacReady)
    sacMana:SetAllPoints(sacReady)
    local sacHp = CreateFrame("Frame", nil, sacMana)
    sacHp:SetAllPoints(sacMana)
    local sacTag = S.Field(sacHp, C.SAC_W, "darkSacrifice")
    sacTag:SetAllPoints(sacHp)
    local sacGlow = CreateFrame("Frame", nil, sacTag)
    sacGlow:SetAllPoints(sacTag)
    local _, sacPick = K.Glow(sacGlow, nil, C.SAC_W, C.SAC_W)
    sacTag.glowTop, sacTag.glow = sacGlow, sacPick
    sacPick(S.GlowKind(), S.GlowColor())
    t.sacGlowK, t.sacGlowC = S.GlowKind(), S.GlowColor()
    if ns.UI and ns.UI.Band then
        local bridge = CreateFrame("Frame", nil, sacHp)
        bridge:SetFrameLevel(parent:GetFrameLevel())
        t.sacBand = ns.UI.Band(bridge)
        t.sacBridge = bridge
    end
    if isSample then
        sacReady:Hide()
    else
        sacReady:Show(); sacReady:SetAlpha(0)
        sacMana:Show(); sacMana:SetAlpha(0)
        sacHp:Show(); sacHp:SetAlpha(0)
    end
    t.sacReadyWrap, t.sacManaWrap, t.sacHpWrap, t.sacTag = sacReady, sacMana, sacHp, sacTag

    -- The tile's size and its neighbours follow the highlight's kind (S.GlowRoom). The tile holds the game's aura
    -- container: laid out of a fight only (Paint asks).
    function t.Lay()
        local side, up = S.GlowRoom(C.ICON, C.H)
        local w = math.max(C.W, 2 * C.ICON + C.PLATE_W + 2 * side)
        parent:SetSize(w, C.H)
        t.width = w
        t.layKind = S.GlowKind()
        t.belowGap = math.max(4, up)
        if t.deathDangerWrap and not isSample then
            local drop = t.anchor and S.ChipClearDrop(t.anchor, C.TAG_W + 12, up, "PRIEST") or t.belowGap
            t.dangerDrop = drop
            t.deathDangerWrap:ClearAllPoints()
            t.deathDangerWrap:SetPoint("TOP", parent, "BOTTOM", 0, -drop)
        end
        if t.sacReadyWrap and not isSample then
            -- The side fields' gap: each field's highlight room (12 for the corners), the band fills it.
            t.sacGap = side + S.GlowRoom(C.SAC_W, C.SAC_W)
            t.dockMode = S.AttachSide(t.sacReadyWrap, parent, t.sacGap, t.sacAnchor)
            if t.sacBand then
                local bridge = t.sacBridge
                bridge:ClearAllPoints()
                if t.dockMode == "free" then
                    t.sacBand:Hide()
                else
                    -- One unit onto the tile and the field on each side: the band's key lines lie on theirs.
                    local a, b = parent, t.sacReadyWrap
                    if t.dockMode == "left" then a, b = t.sacReadyWrap, parent end
                    bridge:SetPoint("TOPLEFT", a, "TOPRIGHT", -1, 0)
                    bridge:SetPoint("BOTTOMRIGHT", b, "BOTTOMLEFT", 1, 0)
                    t.sacBand:Span(bridge, bridge)
                end
            end
        end
        return w
    end
    t.Lay()
    return t
end
P.BuildTile = BuildTile

local function Paint(t, d, isPreview)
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
    S.Lit(t.left, d.mbLit == true or (d.flayLeft or 0) > 0)
    S.Lit(t.right, d.swdLit == true)
    local swdGlow = not isPreview and d.swdActive == true
    local glowKind, color = S.GlowKind(), S.GlowColor()
    -- Laid anew only where the highlight's kind changed, and out of a fight (else the frame holding the game's
    -- container is sized in a fight whenever BLAST or DEATH comes or goes).
    if t.Lay and (t.layKind ~= glowKind or (t.sacReadyWrap and not isPreview and t.dockMode ~= S.SideDockMode(t.sacAnchor))) and not S.Locked() then
        local w = t.Lay()
        if t.anchor then t.anchor.w = w end
    end
    local glow = d.glow or "none"
    if t.glowAt ~= glow or t.glowSwd ~= swdGlow or t.glowKind ~= glowKind or t.glowColor ~= color then
        t.left.glow(glow == "left" and glowKind or "none", color)
        t.right.glow(swdGlow and glowKind or "none", color)
        t.glowAt, t.glowSwd, t.glowKind, t.glowColor = glow, swdGlow, glowKind, color
    end
    -- Dark Sacrifice's field: its highlight picked anew out of a fight only (the curves show or hide it).
    if t.sacTag and (t.sacGlowK ~= glowKind or t.sacGlowC ~= color) and not S.Locked() then
        t.sacTag.glow(glowKind, color)
        t.sacGlowK, t.sacGlowC = glowKind, color
    end
    if (d.flayLeft or 0) > 0 and (d.flayDur or 0) > 0 then
        -- The time anew only when its tenth changes (no string per tick; UI.TimeText cuts to the tenth).
        local tenths = math.floor(d.flayLeft * 10 + 1e-6)
        if t.tenths ~= tenths then S.SetTime(t.left, d.flayLeft); t.tenths = tenths end
        S.SetRun(t.left, math.min(1, math.max(0, d.flayLeft / d.flayDur)), "run")
    elseif t.tenths ~= false then
        S.SetTime(t.left, nil)
        S.SetRun(t.left, nil)
        t.tenths = false
    end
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
    local _, up = S.GlowRoom(C.ICON, C.H)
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
local sacAnchor = S.SideAnchor("priestSacDock", L.ANCHOR_SIDE_SAC or "Dark Sacrifice", 140, -190, C.SAC_W, C.H, m, TileOn)
P.sacAnchor = sacAnchor

local tile, unlocked

local function Tile()
    if tile then return tile end
    if not (S.Active(m) and TileOn()) then return nil end
    if S.Locked() then return nil end
    local f = S.AnchorFrame(anchor)
    tile = BuildTile(f, false)
    if tile then
        P._tile = tile
        tile.frame = f
        tile.anchor = anchor
        tile.sacAnchor = sacAnchor
        tile.Lay()
        anchor.w = tile.width
        S.SetIcon(tile.left, "mindBlast")
        S.SetIcon(tile.right, "shadowWordDeath")
        S.Visible(f, false)
    end
    return tile
end
P.Tile = Tile

local function Sweeps()
    if not ns.ClassDisplaysEnabled() then return end
    if not tile then return end
    if tile.left and tile.left.cooldown then S.Sweep(tile.left.cooldown, "mindBlast") end
    if tile.right and tile.right.cooldown then S.Sweep(tile.right.cooldown, "shadowWordDeath") end
end

-- Mind Flay channels: HOLD FLAY hollow in run, its time in the middle of Mind Blast's field with the foot
-- line; nothing lights (nothing to press).
local SAMPLE = {
    state = "HOLD FLAY", palette = "run", mbLit = true, swdLit = true,
    flayLeft = 1.8, flayDur = 3.0,
}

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

Update = function(now)
    now = now or ns.Now()
    if not S.Active(m) then return end
    local on = TileOn()
    local enabled = ns.ClassDisplaysEnabled()
    if enabled and st.disabled then
        RefreshTargetAuras()
        Sweeps()
    end
    st.disabled = not enabled
    local t = tile or (on and Tile()) or nil
    local enemy, hasEnemy = nil, false
    if t then
        local show = on and S.inCombat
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
            ApplyDeathGuard(t, now, d)
            ApplySacrifice(t, d)
            S.Visible(t.frame, true)
        elseif unlocked and on then
            t._deathState, t._sacZero = nil, nil
            Paint(t, SAMPLE, true)
            if t.deathReadyWrap then t.deathReadyWrap:SetAlpha(0) end
            if t.deathDangerWrap then t.deathDangerWrap:SetAlpha(0) end
            if t.sacReadyWrap then t.sacReadyWrap:SetAlpha(0) end
            if t.right and t.right.glowTop then t.right.glowTop:SetAlpha(1) end
            S.Visible(t.frame, true)
        else
            t._deathState, t._sacZero = nil, nil
            S.Visible(t.frame, false)
            if t.deathReadyWrap then t.deathReadyWrap:SetAlpha(0) end
            if t.deathDangerWrap then t.deathDangerWrap:SetAlpha(0) end
            if t.sacReadyWrap then t.sacReadyWrap:SetAlpha(0) end
        end
        if t.Lay and not S.Locked() then
            local _, up = S.GlowRoom(C.ICON, C.H)
            local dropChanged = t.anchor and t.dangerDrop ~= S.ChipClearDrop(t.anchor, C.TAG_W + 12, up, "PRIEST")
            if t.layKind ~= S.GlowKind() or (t.sacReadyWrap and t.dockMode ~= S.SideDockMode(t.sacAnchor)) or dropChanged then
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
        if tile.left then
            S.SetTime(tile.left, left)
            S.SetRun(tile.left, left / dur, "run")
        end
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
        S.SetIcon(t.left, "mindBlast")
        S.SetIcon(t.right, "shadowWordDeath")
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
        add(("frame=%s glow=%s swdGlow=%s kind=%s guard=%s"):format(Seen(tile.frame), tostring(tile.glowAt or "none"),
            TF(tile.glowSwd), tostring(tile.glowKind or S.GlowKind()), tile.deathReadyWrap and "built" or "none"))
        -- Mind Flay's time in its field (and the foot line), Dark Sacrifice's side field, its gap and band.
        local time = rawget(tile.left, "hpTime")
        add(("look time=%s run=%s sac=field gap=%s dock=%s band=%s"):format(
            time and time:IsShown() and (rawget(time, "text") or time:GetText() or "") or "-", tostring(tile.bar and tile.bar:IsShown() and tile.bar.hpTone or "-"),
            tostring(tile.sacGap or "-"), tostring(tile.dockMode or "-"), tile.sacBand and (tile.sacBand.first and "on" or "off") or "none"))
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
    local get = C_Spell and C_Spell.GetSpellTexture
    if type(get) == "function" then
        local ok1, tex1 = pcall(get, 10947)
        if ok1 and tex1 then t.left.icon:SetTexture(tex1) end
        local ok2, tex2 = pcall(get, 1309636)
        if ok2 and tex2 then t.right.icon:SetTexture(tex2) end
    end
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
