-- Fury.lua: Reckless Swings counted,
-- and Flurry as the game draws it.
--
-- Reckless Swings is a cast (wowsims/forever 2bdcfc4 sim/warrior/talents_fury.go, registerRecklessSwings:
-- a spell of its own with a health cost, whose effect puts the aura 1329555 up at its full stacks). Its
-- four charges go, one each (same file, the trigger's comment and ExtraCondition):
--   * with every melee swing, white or extra, landed or not: here each PLAYER_SWING, either hand;
--   * with a Heroic Strike or Cleave (every rank), once per cast however many targets it hits. The swing
--     it replaces comes as a PLAYER_SWING in the very frame of its cast (Detect.lua, Totem.Cast: "the
--     replacement's cast can arrive in either order"), so the two are one charge;
--   * with Windfury Totem's strike. That strike comes as a swing event of its own, a second main hand
--     swing within EXTRA_GAP (Detect.lua, D.OnSwing and its records' "SX"), and is counted as one; a
--     Windfury signal (Extra.lua, the callbacks the Hand of Justice sound hears) without such a swing
--     around it takes one charge instead, never two.
-- The aura itself is never read: the game hides it in a fight. Your logs: 468 auras, gone after 5.6 s in
-- the median and 8.2 s at the longest; the aura lasts 8 s (game data), and the count ends there.
-- Flurry (12966, three charges) is not counted: HIVE cannot tell the player's own crits for certain.
-- It is the game's to draw, in an aura container of its own (Twist.lua does the same for the echoes).
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
local Plain, L = ns.Plain, ns.L
local X = ns.ExtraAttacks

local F = {}
ns.Fury = F

local CHARGES = 4
-- The aura's duration in Forever's game data: 8 s (wowsims/forever 2bdcfc4, sim/core/spelldata/spells_auto_gen.go,
-- 1329555 DurationMs 8000; the logs' 8.2 s at the longest is delivery). After it the aura is gone.
local SAFE = 8
local EXTRA_GAP, EXTRA_MIN = 0.45, 1.0   -- Detect.lua: a second main hand swing this close is an extra one
local WF_AROUND = 0.6      -- Detect.lua WF_REPEAT: a Windfury signal and its strike's swing
local FLURRY_BUFF = 12966
local GORE_DRINKER_BUFF = 1323969
local GORE_DRINKER_ICON = 135727
local MAIN_HAND = Enum and Enum.PlayerSwingType and Enum.PlayerSwingType.MainHand or 0
-- A ranged shot (a warrior's throw or bow) is no melee swing: Reckless Swings counts none.
local RANGED = Enum and Enum.PlayerSwingType and Enum.PlayerSwingType.Ranged or 2
local FIELD = S.TILE.FIELD
-- The tile (the Signal design): Reckless Swings, Flurry, and the optional Bloodthirst / Whirlwind / Execute cue
-- in one 34 high row on a band (UI.Band), spaced by S.GlowRoom(FIELD) so highlights never overlap. One figure, one
-- place: Reckless Swings' charges in the field's corner chip (the addon's own count, shown from 1), its 8 s as the
-- running foot line (in a 34 field with a count the time is the line); Flurry's stacks in the game's corner chip from 2
-- (S.NativeCount) over its own icon, dim while it is down (as Lacerate's, Tanks.lua). The cue names no spell in words:
-- its icon says which, its highlight that it is due.
local TILE_H = S.TILE.H
local INK = S.INK   -- obsidian (UI.COLOR.ink; its fallback in Specs.lua)
local COUNT_SIZE = S.TILE.COUNT_SIZE or 13
local CD = ns.CreatureDisplay
local SP = {
    GIANT = 5,
    DRAGONKIN = 2,
    CD = 15,
    X2_W = 30,
    X2_H = S.TILE.LABEL_ROW or 14,
    LABEL_SIZE = S.TILE.LABEL_SIZE or 13,
    GOLD = (ns.UI and ns.UI.SIGNAL and ns.UI.SIGNAL.now and ns.UI.SIGNAL.now.line) or { 1.00, 0.81, 0.33 },
}
local function Gap() return S.GlowRoom(FIELD, FIELD) end
local function RowWidth(n)
    n = math.max(1, n or 2)
    return n * FIELD + (n - 1) * Gap()
end
local function TileWidth(cue, gore)
    return RowWidth(2 + (cue and 1 or 0) + (gore and 1 or 0))
end
F.TileWidth = TileWidth
local TILE_W = RowWidth(2)

S.Text({
    FURY_PAGE = { "Fury", "Furor" },
    FURY_SEC = { "Fury Tile", "Furor-Kachel" },
    FURY_PAGE_SUB = { "Class tile, strikes and Rend", "Klassenkachel, Schläge und Verwunden" },
    FURY_TILE_OPT = { "Fury Tile", "Furor-Kachel" },
    FURY_TILE_TIP = {
        "Auto turns on with your first Fury talent for it, like Flurry or Bloodthirst.",
        "Auto geht mit dem ersten passenden Talent an, etwa Schlaghagel oder Blutdurst.",
    },
    FURY_AUTO = { "Auto", "Auto" },
    FURY_ON = { "On", "An" },
    FURY_OFF = { "Off", "Aus" },
    FURY_RECKLESS = { "Reckless Swings", "Reckless Swings" },
    FURY_RECKLESS_TIP = {
        "Charges and time left, then the cooldown.",
        "Ladungen und Restzeit, danach die Abklingzeit.",
    },
    FURY_RECKLESS_HINT = { "", "" },
    FURY_FLURRY = { "Flurry", "Schlaghagel" },
    FURY_FLURRY_TIP = { "Your stacks.", "Deine Stapel." },
    FURY_GORE_DRINKER = { "Gore Drinker", "Gore Drinker" },
    FURY_GORE_DRINKER_TIP = { "Your healing charges, up to 3.", "Deine Heilladungen, bis zu 3." },
    FURY_ROT = { "Next Strike", "Nächster Schlag" },
    FURY_ROT_TIP = {
        "Bloodthirst, Whirlwind or Execute, whichever is ready first in your order.",
        "Blutdurst, Wirbelwind oder Hinrichten, je nachdem was in deiner Reihenfolge zuerst bereit ist.",
    },
    FURY_PRIO = { "First Strike", "Zuerst" },
    FURY_PRIO_TIP = {
        "Whirlwind first (WW > Execute > Bloodthirst) fits early gear. Bloodthirst first pays off from about 1500 "
            .. "attack power.",
        "Wirbelwind zuerst (WW > Hinrichten > Blutdurst) passt zu früher Ausrüstung. Blutdurst zuerst lohnt sich ab "
            .. "etwa 1500 Angriffskraft.",
    },
    FURY_PRIO_WW = { "Whirlwind", "Wirbelwind" },
    FURY_PRIO_BT = { "Bloodthirst", "Blutdurst" },
    FURY_SPEAR = { "Spearing Strike", "Spearing Strike" },
    FURY_SPEAR_TIP = {
        "x2 on giants and dragonkin. In Berserker Stance it waits until Bloodthirst and Whirlwind are on cooldown.",
        "x2 bei Riesen und Drachkin. In Berserkerhaltung wartet es, bis Blutdurst und Wirbelwind abklingen.",
    },
    FURY_REND = { "No Rend", "Kein Verwunden" },
    FURY_REND_TIP = {
        "NO REND in combat, for when you weave it in. Gone below 20% target health.",
        "NO REND im Kampf, falls du es mit reinnimmst. Unter 20 % Zielleben ist Schluss.",
    },
    ANCHOR_SIDE_FURY_SPEAR = { "Fury: Spearing Strike", "Furor: Spearing Strike" },
    FURY_TILE = { "Reckless Swings", "Reckless Swings" },
})

S.WatchKnown("bloodthirst", "whirlwind", "execute", "spearingStrike")
S.Watch("bloodthirst", 6)
S.Watch("whirlwind", 10)
-- Reckless Swings' own cooldown, 15 s (wowsims/forever c83d90c spells_auto_gen.go 1329555: CooldownMs 15000,
-- DurationMs 8000): once its charges are gone the field shows the game's sweep until it is back.
S.Watch("recklessSwings", 15)
-- Spearing Strike: 15 s CD, 0 cost / +15 rage, Battle Stance (wowsims/forever PR #1613 / Hotfix 115073).
S.Watch("spearingStrike", SP.CD)

local m = S.Module({
    key = "fury",
    classes = { WARRIOR = true },
    tile = true,
    defaults = { furyTile = "auto", furyReckless = true, furyFlurry = true, furyGoreDrinker = true,
        furyRotation = true, furySpear = true, furyRend = false, furyPrio = "ww" },
    events = {
        UNIT_SPELLCAST_SUCCEEDED = true,
        PLAYER_SWING = true,
        SPELL_UPDATE_COOLDOWN = true,
        PLAYER_TARGET_CHANGED = true,
        UPDATE_SHAPESHIFT_FORM = true,
    },
})
F.module = m
S.Want(m.events)

-- The state of the count: charges left, when it was cast, what last took one.
local st = { charges = 0, swings = 0, strikes = 0, wfOnly = 0, unsure = false, revision = 0 }
F.state = st

local function Db() return ns.db end
local function TileMode(db)
    db = db or ns.db
    local v = db and db.furyTile
    if v == false or v == "off" then return "off" end
    if v == "on" then return "on" end
    return "auto"
end
local function RecklessOn()
    local db = ns.db
    -- The tile follows its own switches, not the messages' one (as the twist tile).
    if not db then return false end
    local mode = TileMode(db)
    if mode == "off" then return false end
    return db.furyReckless ~= false and (mode == "on" or S.Has("recklessSwings"))
end
local function FlurryOn()
    local db = ns.db
    if not db then return false end
    local mode = TileMode(db)
    if mode == "off" then return false end
    return db.furyFlurry ~= false and (mode == "on" or S.Has("flurry"))
end
local function GoreDrinkerOn()
    local db = ns.db
    if not db then return false end
    local mode = TileMode(db)
    if mode == "off" then return false end
    return db.furyGoreDrinker ~= false and (mode == "on" or S.Has("goreDrinker"))
end
-- The cue is Fury's: Bloodthirst learned. Arms at 60 takes Reckless Swings too (32/19; wowsims arms.apl.json casts
-- 1329555) and has its own tile with Execute; it keeps only the charges here.
local function RotationTalent()
    local db = ns.db
    if not db then return false end
    local mode = TileMode(db)
    if mode == "off" then return false end
    return db.furyRotation ~= false and (mode == "on" or S.Has("bloodthirst"))
end
local function RotationOn()
    if not RotationTalent() then return false end
    if ns.Tanks and ns.Tanks.DefensiveStance and ns.Tanks.DefensiveStance() then
        return S.Has("defiance") == true
    end
    return true
end
local function DefensiveStance()
    return ns.Tanks and ns.Tanks.DefensiveStance and ns.Tanks.DefensiveStance() == true or false
end
local function TargetEnemy()
    local okE, exists = pcall(_G.UnitExists, "target")
    if not (okE and Plain(exists) and exists == true) then return false end
    local okA, attack = pcall(_G.UnitCanAttack, "player", "target")
    local okD, dead = pcall(_G.UnitIsDead, "target")
    if not (okA and Plain(attack) and okD and Plain(dead)) then return nil end
    return attack == true and dead ~= true
end
local function ExecUsable()
    return S.Knows("execute") == true and S.Usable("execute") == true and S.InRange("execute") ~= false
end
-- 17/34/0 Fury weaves Spearing Strike (Battle Stance, 15 s CD, +15 rage). Keep silent when the Arms tile already owns it,
-- and in "auto" require at least one Fury talent so a leveling Arms warrior who turns armsTile off doesn't get a lone spear.
local function SpearTalent()
    local db = ns.db
    if not (db and db.furySpear ~= false) then return false end
    local mode = TileMode(db)
    if mode == "off" then return false end
    if mode == "on" then return true end
    local hasFury = S.Has("bloodthirst") or S.Has("recklessSwings") or S.Has("flurry") or S.Has("goreDrinker")
    return S.Has("spearingStrike") and hasFury and not (ns.Arms and ns.Arms.TileOn and ns.Arms.TileOn())
end
local function SpearOn(preDef)
    if not SpearTalent() then return false end
    local def = preDef
    if def == nil then def = DefensiveStance() end
    if def then return false end
    return true
end
local function SpearWhy(preDef)
    local db = Db()
    if db == nil then return "noDb" end
    local mode = TileMode()
    if mode == "off" or db.furySpear == false then return "option" end
    if mode ~= "on" then
        if not S.Has("spearingStrike") then return "noTalent:spearingStrike" end
        if ns.Arms and ns.Arms.TileOn and ns.Arms.TileOn() then return "armsOwns" end
        if not (S.Has("bloodthirst") or S.Has("recklessSwings") or S.Has("flurry") or S.Has("goreDrinker")) then return "noTalent:fury" end
    end
    local def = preDef
    if def == nil then def = DefensiveStance() end
    if def then return "stance:defensive" end
    return "on"
end
-- Native target-HP step curve for Fury Spearing Strike: hidden at <= 20% HP (Execute phase), visible above 20% HP,
-- completely independent of current Rage so spending all rage on Execute never causes the weave cue to flicker back in.
local spearHpCurve, spearHpUtil
local function SpearHpCurve()
    local util = _G.C_CurveUtil
    local step = _G.Enum and _G.Enum.LuaCurveType and _G.Enum.LuaCurveType.Step
    if not (util and type(util.CreateCurve) == "function" and step) then return nil end
    if spearHpCurve and spearHpUtil == util then return spearHpCurve end
    local ok, cv = pcall(function()
        local c = util.CreateCurve()
        c:SetType(step)
        c:AddPoint(0, 0)
        c:AddPoint(0.20, 0)
        c:AddPoint(0.201, 1)
        c:AddPoint(1, 1)
        return c
    end)
    if not ok or not cv then return nil end
    spearHpCurve, spearHpUtil = cv, util
    return cv
end
local function ApplySpearHpGate(t, inFightOn, unlockedOoc, preEnemy)
    local hpWrap = t and t.spearHpWrap
    if not hpWrap then return end
    if unlockedOoc then
        S.Visible(hpWrap, true)
        st.spearHpWhy = "unlocked"
        return
    end
    if not inFightOn then
        S.Visible(hpWrap, false)
        st.spearHpWhy = "hidden"
        return
    end
    local enemy = preEnemy
    if enemy == nil then enemy = TargetEnemy() end
    if enemy ~= true then
        S.Visible(hpWrap, true)
        st.spearHpWhy = "noTarget"
        return
    end
    local get = _G.UnitHealthPercent
    local cv = SpearHpCurve()
    if type(get) ~= "function" or not cv then
        local exec = ExecUsable()
        S.Visible(hpWrap, not exec)
        st.spearHpWhy = exec and "exec" or "noApi"
        return
    end
    local ok, val = pcall(get, "target", false, cv)
    if not ok or (Plain(val) and type(val) ~= "number") then
        hpWrap:SetAlpha(1)
        st.spearHpWhy = "refused"
        return
    end
    local okSet = pcall(hpWrap.SetAlpha, hpWrap, val)
    if not okSet then hpWrap:SetAlpha(1); st.spearHpWhy = "alphaRefused"; return end
    st.spearHpWhy = "hpCurve"
end
-- From Berserker Stance only while Bloodthirst and Whirlwind both have a global cooldown or more to go (fury.apl.json,
-- "Delay Check"): the stance swap would push them back. Cooldowns by the own casts; one not seen (a /reload) counts as
-- due. Once in Battle Stance Spearing Strike comes whatever they say.
local WEAVE_GCD = 1.5
local WEAVE_KEYS = { { "bloodthirst", "bt:first" }, { "whirlwind", "ww:first" } }
local function WeaveRoom()
    for _, e in ipairs(WEAVE_KEYS) do
        if S.Knows(e[1]) == true then
            local left = S.CooldownLeft(e[1])
            if not (left and left >= WEAVE_GCD) then return false, e[2] end
        end
    end
    return true
end
local function SpearReady(preEnemy)
    if S.Knows("spearingStrike") ~= true then return false, "unknown" end
    local ready = S.Ready("spearingStrike")
    if ready ~= "ready" then return false, ready == "cooling" and "cd" or "cd?" end
    local enemy = preEnemy
    if enemy == nil then enemy = TargetEnemy() end
    if enemy == false then return false, "noTarget" end
    if S.InRange("spearingStrike") == false then return false, "range" end
    local stance = ns.Arms and ns.Arms.Stance and ns.Arms.Stance() or nil
    local usable, noPower = S.Usable("spearingStrike")
    if usable == false then
        if noPower then return false, "nopower" end
        -- Spearing Strike requires Battle Stance; in Berserker Stance it is still ready to stance-weave.
        if stance == "battle" then return false, "unusable" end
    end
    if stance == "battle" then return true, "ready" end
    local room, why = WeaveRoom()
    if not room then return false, why end
    return true, "weave"
end
local function AnySpecWanted()
    local db = ns.db
    if not db then return false end
    local mode = TileMode(db)
    if mode == "off" then return false end
    if mode == "on" then
        return db.furyReckless ~= false or db.furyFlurry ~= false or db.furyGoreDrinker ~= false
            or db.furyRotation ~= false or db.furySpear ~= false
    end
    local hasRS = S.Has("recklessSwings")
    if db.furyReckless ~= false and hasRS then return true end
    local hasFL = S.Has("flurry")
    if db.furyFlurry ~= false and hasFL then return true end
    local hasGD = S.Has("goreDrinker")
    if db.furyGoreDrinker ~= false and hasGD then return true end
    local hasBT = S.Has("bloodthirst")
    if db.furyRotation ~= false and hasBT then return true end
    return db.furySpear ~= false and S.Has("spearingStrike") and (hasBT or hasRS or hasFL or hasGD)
        and not (ns.Arms and ns.Arms.TileOn and ns.Arms.TileOn())
end
local function AnyWanted()
    return ns.ClassDisplaysOn() and AnySpecWanted()
end
F.RecklessOn, F.FlurryOn, F.GoreDrinkerOn, F.RotationOn = RecklessOn, FlurryOn, GoreDrinkerOn, RotationOn
F.SpearTalent, F.SpearOn, F.SpearReady = SpearTalent, SpearOn, SpearReady

local function Prio()
    local db = Db()
    return db and db.furyPrio == "bt" and "bt" or "ww"
end
local function SyncWhirlwindBase()
    -- Improved Whirlwind: 1 s per point (1310315), both where the rank was not told.
    local base = 10 - (S.TalentRank("improvedWhirlwind") or (S.Has("improvedWhirlwind") and 2 or 0))
    local w = S.Watch("whirlwind", base)
    if w then w.base = base end
    return base
end
F.SyncWhirlwindBase = SyncWhirlwindBase

-- Why a part is off, as a word: its setting, its talent, or Defensive Stance (the cue).
local function PartWhy(option, talent)
    local db = Db()
    if db == nil then return "noDb" end
    local mode = TileMode()
    if mode == "off" then return "option" end
    if db[option] == false then return "option" end
    if mode ~= "on" and not S.Has(talent) then return "noTalent:" .. talent end
    return "on"
end

-- A decision noted for /hc check only when it changes (S.Note keeps the last eight, with the time since): no string
-- is made while nothing changes (the tick runs ten times a second in a fight).
local saidA, saidB = {}, {}
-- Each fight notes its first decisions anew (OnCombat).
local function Unsay() saidA, saidB = {}, {} end
local function Say(slot, a, b)
    if saidA[slot] == a and saidB[slot] == b then return end
    saidA[slot], saidB[slot] = a, b
    S.Note(m, slot .. " " .. tostring(a) .. (b ~= nil and (" " .. tostring(b)) or ""))
end

-- An error in the tick or a handler of its own: kept for /hc check (ns.NoteError where the frame has it).
local errors = 0
local function Fail(err)
    errors = errors + 1
    if not (type(ns.NoteError) == "function" and pcall(ns.NoteError, m.key, err)) then
        S.lastError = m.key .. ": " .. tostring(err)
    end
end

-- The cue's spell, its word, whether it is lit, and why (a constant word: /hc check).
-- wowsims/forever PR #1682: with Whirlwind first out of Defensive Stance, WW stays ahead of Execute
-- while Bloodthirst remains strictly behind Execute (WW > Execute > BT); Bloodthirst first keeps Execute
-- strictly ahead of Bloodthirst. In Defensive Stance Execute is unusable (SpellShapeshift 5308/20662: Battle and
-- Berserker) and Whirlwind left out: Bloodthirst alone.
local function NextFuryCue(preDef)
    local def = preDef
    if def == nil then def = ns.Tanks and ns.Tanks.DefensiveStance and ns.Tanks.DefensiveStance() == true end
    local btKnown = S.Knows("bloodthirst") == true
    local wwKnown = not def and S.Knows("whirlwind") == true
    local prio = Prio()
    local execReady = ExecUsable()
    if prio == "ww" then
        if wwKnown and S.Castable("whirlwind") and S.InRange("whirlwind") ~= false then
            return "whirlwind", "WW", true, "ww:ready"
        end
        if execReady then
            return "execute", "EXEC", true, "exec:usable"
        end
        if btKnown and S.Castable("bloodthirst") and S.InRange("bloodthirst") ~= false then
            return "bloodthirst", "BT", true, "bt:ready"
        end
    else
        if execReady then
            return "execute", "EXEC", true, "exec:usable"
        end
        if btKnown and S.Castable("bloodthirst") and S.InRange("bloodthirst") ~= false then
            return "bloodthirst", "BT", true, "bt:ready"
        end
        if wwKnown and S.Castable("whirlwind") and S.InRange("whirlwind") ~= false then
            return "whirlwind", "WW", true, "ww:ready"
        end
    end
    if btKnown and (def or prio == "bt" or not wwKnown) then return "bloodthirst", "BT", false, "bt:wait" end
    if wwKnown then return "whirlwind", "WW", false, "ww:wait" end
    return "bloodthirst", "BT", false, "bt:wait"
end
F.NextFuryCue = NextFuryCue

-- Charges left now, or 0 once spent or past SAFE.
local function Left(now)
    if st.charges <= 0 or not st.castAt then return 0 end
    if (now or ns.Now()) - st.castAt > SAFE then st.charges = 0; return 0 end
    return st.charges
end
F.Left = Left

local function Spend(why, now)
    if Left(now) <= 0 then return end
    st.charges = st.charges - 1
    st.lastSpend = why
    if st.charges == 0 then S.Note(m, "spent " .. why) end
end

-- ---------------------------------------------------------------------------------------------
-- The tile: one field for Reckless Swings with its four bars and seconds, one the game fills for
-- Flurry. In a fight; out of one only unlocked or in the preview.
-- ---------------------------------------------------------------------------------------------
-- Below the warrior's tank tile (Tanks.lua, -170): a Defiance and Reckless Swings hybrid has both.
local anchor = S.Anchor("furyTile", L.FURY_TILE, 0, -245, TILE_W, TILE_H)
F.anchor = anchor
local spearAnchor = S.SideAnchor("furySpearDock", L.ANCHOR_SIDE_FURY_SPEAR or "Fury: Spearing Strike", 120, -190, FIELD, FIELD, m, SpearTalent)
F.spearAnchor = spearAnchor
local tile
-- Flurry's container and how its building went: kept apart from the frame, whose fields are the game's.
local FLURRY_TRIES = 5
local FLURRY_RETRY_FAST = 10
local FLURRY_RETRY_MAX = 15
local flurry = { box = nil, why = "none", tries = 0, chip = nil, err = nil, enabled = nil, retryPending = false, retryCount = 0 }
F.flurry = flurry
local gore = { box = nil, why = "none", tries = 0, chip = nil, err = nil, enabled = nil, retryPending = false, retryCount = 0 }
F.gore = gore

local function AurasClosed()
    if S.AurasClosed then return S.AurasClosed() end
    return S.Locked()
end

local function ShortErr(err)
    return tostring(err):gsub("^.-:%d+: ", ""):gsub("%s+", " "):sub(1, 30)
end

local BuildFlurry, SetFlurry, BuildGoreDrinker, SetGoreDrinker

local function RetryAura(boxState, isOn, buildFn, setFn)
    if boxState.retryPending or S.Locked() then return end
    if (boxState.retryCount or 0) >= FLURRY_RETRY_MAX then return end
    if type(ns.After) ~= "function" then return end
    boxState.retryPending = true
    boxState.retryCount = (boxState.retryCount or 0) + 1
    local delay = boxState.retryCount <= FLURRY_RETRY_FAST and 1 or 5
    ns.After(delay, function()
        boxState.retryPending = false
        if S.Locked() or not (tile and S.Active(m)) then return end
        if not isOn() then
            if boxState.box then setFn(false) end
            return
        end
        if ns.ClassDisplaysOn() and not boxState.box then buildFn(tile) end
        if boxState.box then setFn(true) end
    end)
end
local function RetryFlurry() RetryAura(flurry, FlurryOn, BuildFlurry, SetFlurry) end
local function RetryGoreDrinker() RetryAura(gore, GoreDrinkerOn, BuildGoreDrinker, SetGoreDrinker) end

-- The row's ground: the band under the whole row, as high as its fields; without UI.lua (an update before the
-- game restarts) a black ground with a dark middle, as until 0.75.0.
local function Ground(f)
    if ns.UI and ns.UI.Band then
        local band = ns.UI.Band(f)
        band:Span(f, f)
        return band
    end
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 1)
    local middle = f:CreateTexture(nil, "BORDER")
    middle:SetPoint("TOPLEFT", 1, -1)
    middle:SetPoint("BOTTOMRIGHT", -1, 1)
    middle:SetColorTexture(INK[1], INK[2], INK[3], 1)
    return { bg = bg, middle = middle }
end

-- Flurry's own icon under the game's button, dim: the button shows the buff bright over it, with its stacks.
local function BuffIcon(field, spellID, fallback)
    local get = C_Spell and C_Spell.GetSpellTexture
    local tex
    if type(get) == "function" then
        local ok, got = pcall(get, spellID)
        if ok and got then tex = got end
    end
    field.icon:SetTexture(tex or fallback)
end
local function FlurryIcon(field) BuffIcon(field, FLURRY_BUFF) end
local function GoreDrinkerIcon(field) BuffIcon(field, GORE_DRINKER_BUFF, GORE_DRINKER_ICON) end

-- Flurry's field: an aura container of the addon's own, one slot for the buff, the game's icon and
-- stack count on its button. Built out of combat only; parented to t.flurryIcon with SetAllPoints so
-- Blizzard's empty-group FlowLayout (OnLayoutComplete -> SetSize(1, 1)) can never collapse it to 1x1.
BuildFlurry = function(t)
    if flurry.box then return end
    if flurry.why == "none" then flurry.tries, flurry.err, flurry.chip, flurry.enabled, flurry.retryCount = 0, nil, nil, nil, 0 end
    if (flurry.tries or 0) >= FLURRY_TRIES or flurry.why == "refused" then return end
    if AurasClosed() then
        flurry.why = "auras closed"
        RetryFlurry()
        return
    end
    local made
    local ok, err = pcall(function()
        -- Blizzard's containers loaded first: no twist tile has done it for this class.
        do local okA, whyA = S.EnsureAuraContainer(); if not okA then error(whyA, 0) end end
        local host = t.flurryIcon
        local c = CreateFrame("AuraContainer", nil, host, "CustomAuraContainerTemplate")
        made = c
        c:SetAllPoints(host)
        c:SetFrameLevel(host:GetFrameLevel() + 3)
        c:SetEnabled(false)
        c:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None)
        local button = c:AddAuraSlot("Flurry", "HELPFUL", {
            candidateFilters = { includeSpellIDs = { [FLURRY_BUFF] = true } },
            initializeFrame = function(b)
                b:SetFrameLevel(c:GetFrameLevel() + 1)
                b:SetAllPoints(c)
                b:EnableMouse(false)
                -- Inside the field's key line, as every field's icon (until 0.75.0 Flurry had no edge).
                local icon = b:CreateTexture(nil, "ARTWORK")
                icon:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
                icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
                icon:SetTexCoord(0.15, 0.85, 0.15, 0.85)
                b:SetIcon(icon)
                -- Its stacks in the corner chip from 2 (S.NativeCount: stacks as a field with a
                -- number).
                local chip, gate, took = S.NativeCount(b, b, { min = 2, max = 3 })
                flurry.chip = took and "native" or (chip and "refused" or "fallback")
                if not took then
                    if gate then gate:Hide() end
                    local count = b:CreateFontString(nil, "OVERLAY")
                    ns.SetFont(count, COUNT_SIZE, "OUTLINE")
                    count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
                    if not pcall(b.SetApplicationCount, b, count, {}) then b:SetApplicationCount(count) end
                end
            end,
        })
        if button == false then error("slot refused", 0) end
        if c:SetUnit("player") == false then error("aura unit refused", 0) end
        flurry.box = c
        flurry.enabled = false
    end)
    if ok then
        flurry.why, flurry.err, flurry.retryCount = "built", nil, 0
        -- Built and listening; what the game draws in it can never be read back (no IsShown of its
        -- buttons: that would undo the protection).
        S.Probe(2, "?", "flurry built")
    else
        if made then
            pcall(made.SetEnabled, made, false)
            pcall(made.Hide, made)
        end
        flurry.tries = (flurry.tries or 0) + 1
        flurry.err = ShortErr(err)
        flurry.why = flurry.tries >= FLURRY_TRIES and "refused" or "retry"
        S.Note(m, "flurry refused " .. flurry.err)
        if flurry.tries < FLURRY_TRIES then RetryFlurry() end
    end
end

SetFlurry = function(on)
    local box = flurry.box
    if not box then return end
    on = on == true
    if flurry.enabled == on then return end
    if AurasClosed() then RetryFlurry(); return end
    local ok1, r1 = pcall(box.SetEnabled, box, on)
    local ok2 = pcall(box.SetShown, box, on)
    if ok1 and r1 ~= false and ok2 then
        flurry.enabled = on
    else
        RetryFlurry()
    end
end

-- Gore Drinker (1323969, 3 healing charges, 8 s): native player AuraContainer over the dimmed icon,
-- using S.TimedStackFace + S.BindTimedStack for top emerald duration bar, remaining seconds and 1-3 stack chip.
BuildGoreDrinker = function(t)
    if gore.box or not (t and t.goreIcon) then return end
    if gore.why == "none" then gore.tries, gore.err, gore.chip, gore.enabled, gore.retryCount = 0, nil, nil, nil, 0 end
    if (gore.tries or 0) >= FLURRY_TRIES or gore.why == "refused" then return end
    if AurasClosed() then
        gore.why = "auras closed"
        RetryGoreDrinker()
        return
    end
    local made
    local ok, err = pcall(function()
        do local okA, whyA = S.EnsureAuraContainer(); if not okA then error(whyA, 0) end end
        local host = t.goreIcon
        local c = CreateFrame("AuraContainer", nil, host, "CustomAuraContainerTemplate")
        made = c
        c:SetAllPoints(host)
        c:SetFrameLevel(host:GetFrameLevel() + 3)
        c:SetEnabled(false)
        c:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None)
        local button = c:AddAuraSlot("GoreDrinker", "HELPFUL", {
            candidateFilters = { includeSpellIDs = { [GORE_DRINKER_BUFF] = true } },
            initializeFrame = function(b)
                b:SetFrameLevel(c:GetFrameLevel() + 1)
                b:SetAllPoints(c)
                b:EnableMouse(false)
                if S.TimedStackFace and S.BindTimedStack then
                    local obj = S.TimedStackFace(b, { size = FIELD, fillParent = true, icon = GORE_DRINKER_BUFF, tone = "run" })
                    if obj.icon and (not obj.icon.GetTexture or not obj.icon:GetTexture()) then
                        obj.icon:SetTexture(GORE_DRINKER_ICON)
                    end
                    local chip, _, took, okTime, okBar = S.BindTimedStack(b, obj, { min = 1, max = 3 })
                    gore.chip = took and "native" or (chip and "refused" or "fallback")
                    gore.time, gore.bar = okTime, okBar
                else
                    local icon = b:CreateTexture(nil, "ARTWORK")
                    icon:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
                    icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
                    icon:SetTexCoord(0.15, 0.85, 0.15, 0.85)
                    b:SetIcon(icon)
                    local chip, gate, took = S.NativeCount(b, b, { min = 1, max = 3 })
                    gore.chip = took and "native" or (chip and "refused" or "fallback")
                    if not took then
                        if gate then gate:Hide() end
                        local count = b:CreateFontString(nil, "OVERLAY")
                        ns.SetFont(count, COUNT_SIZE, "OUTLINE")
                        count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
                        if not pcall(b.SetApplicationCount, b, count, {}) then b:SetApplicationCount(count) end
                    end
                end
            end,
        })
        if button == false then error("slot refused", 0) end
        if c:SetUnit("player") == false then error("aura unit refused", 0) end
        gore.box = c
        gore.enabled = false
    end)
    if ok then
        gore.why, gore.err, gore.retryCount = "built", nil, 0
    else
        if made then
            pcall(made.SetEnabled, made, false)
            pcall(made.Hide, made)
        end
        gore.tries = (gore.tries or 0) + 1
        gore.err = ShortErr(err)
        gore.why = gore.tries >= FLURRY_TRIES and "refused" or "retry"
        S.Note(m, "gore refused " .. gore.err)
        if gore.tries < FLURRY_TRIES then RetryGoreDrinker() end
    end
end

SetGoreDrinker = function(on)
    local box = gore.box
    if not box then return end
    on = on == true
    if gore.enabled == on then return end
    if AurasClosed() then RetryGoreDrinker(); return end
    local ok1, r1 = pcall(box.SetEnabled, box, on)
    local ok2 = pcall(box.SetShown, box, on)
    if ok1 and r1 ~= false and ok2 then
        gore.enabled = on
    else
        RetryGoreDrinker()
    end
end

local unlocked = false   -- the anchor dragged: the tile shows its sample

local DEFAULT_ORDER = { "reckless", "flurry", "goreDrinker", "cue" }
S.RegisterTileOrder({
    key = "fury", class = "WARRIOR", labelKey = "TILE_ORDER_FURY", default = DEFAULT_ORDER,
    items = {
        { key = "reckless",    label = "Reckless",     de = "Reckless",     icon = 1329555 },
        { key = "flurry",      label = "Flurry",       de = "Schlaghagel",  icon = FLURRY_BUFF },
        { key = "goreDrinker", label = "Gore Drinker", de = "Gore Drinker", icon = GORE_DRINKER_BUFF },
        { key = "cue",         label = "BT / WW",      de = "BT / WW",      icon = 23881 },
    },
})

-- Symmetric left-to-right layout of active fields in user-chosen order with S.GlowRoom(FIELD) spacing.
-- Out of a fight only (Flurry's and Gore Drinker's containers live in the frame); anchor width follows so the mover matches exactly.
local function Lay()
    local f = tile
    if not f or S.Locked() then return end
    local gap = Gap()
    local rsOn = RecklessOn()
    local flWant = FlurryOn()
    local gdWant = GoreDrinkerOn()
    local flOn, gdOn = flWant, gdWant
    local cueOn = RotationTalent()
    local spOn = SpearTalent()
    if not (rsOn or flOn or gdOn or cueOn or spOn) then rsOn, flOn = true, true end
    local order = S.TileOrder("fury", DEFAULT_ORDER)
    local x = 0
    local function Place(part)
        part:ClearAllPoints()
        part:SetPoint("TOPLEFT", f, "TOPLEFT", x, 0)
        x = x + FIELD + gap
    end
    for _, key in ipairs(order) do
        if key == "reckless" and rsOn then
            Place(f.reckless)
        elseif key == "flurry" and flOn then
            Place(f.flurryIcon)
        elseif key == "goreDrinker" and gdOn and f.goreIcon then
            Place(f.goreIcon)
        elseif key == "cue" and cueOn and f.cue then
            Place(f.cue)
        end
    end
    f.reckless:SetShown(rsOn)
    f._rsShown = rsOn
    f.flurryIcon:SetShown(flOn)
    S.Visible(f.flurryIcon, flOn)
    f._flShown, f._flWant = flOn, flWant
    if f.goreIcon then
        f.goreIcon:SetShown(gdOn)
        S.Visible(f.goreIcon, gdOn)
        f._gdShown, f._gdWant = gdOn, gdWant
    end
    if f.cue then f.cue:SetShown(cueOn); f._cueShown = cueOn end
    local w = x > 0 and (x - gap) or FIELD
    if f.width ~= w then
        f:SetSize(w, TILE_H)
        f.width = w
    end
    if f.band and f.band.Span then
        if x > 0 then f.band:Span(f, f) else f.band:Hide() end
    end
    if f.spear then
        local sSide, sTop = S.GlowRoom(FIELD, FIELD)
        -- Both cue and spear can glow simultaneously: reserve both glows' room so highlights never touch.
        f.spearGap = 2 * sSide
        f.dockMode = S.AttachSide(f.spear, f, f.spearGap, spearAnchor)
        -- With all three row fields switched off, the docked spear is the row.
        if x == 0 and f.dockMode ~= "free" then
            f.spear:ClearAllPoints()
            f.spear:SetPoint("CENTER", f, "CENTER", 0, 0)
        end
        f.spear:SetShown(spOn)
        if f.giantView then
            f.giantView.frame:ClearAllPoints()
            f.giantView.frame:SetPoint("BOTTOM", f.spear, "TOP", 0, math.max(S.TILE.LABEL_GAP or 6, sTop or 0))
        end
    end
    f.spearTal = spOn
    f.layKind = S.GlowKind()
    f.orderSig = table.concat(order, ",")
    anchor.w, anchor.h = w, TILE_H
end
F.Lay = Lay

local function UpdateGiantBadge(t, spearVisible)
    if not (t and t.giantView and CD) then return end
    if not (S.inCombat and spearVisible and TargetEnemy() == true) then
        CD.Hide(t.giantView)
        st.giantDraw = not S.inCombat and "ooc" or (not spearVisible and "noSpear" or "noTarget")
        return
    end
    if t.giantView.fed and t.giantView.revision == st.revision then
        st.giantDraw = "native"
        return
    end
    local fn = _G.UnitCreatureType
    if type(fn) ~= "function" then CD.Hide(t.giantView); st.giantDraw = "noApi"; return end
    local ok, _, numType = pcall(fn, "target")
    if ok and numType ~= nil then
        CD.Draw(t.giantView, numType, SP.X2_W, SP.X2_H, st.revision)
        st.giantDraw = "native"
    else
        CD.Hide(t.giantView)
        st.giantDraw = "unread"
    end
end

local function Build()
    if tile then return tile end
    local f = S.AnchorFrame(anchor)
    f:SetSize(TILE_W, TILE_H)
    f.width = TILE_W
    tile = f
    f.band = Ground(f)
    local field = S.Field(f, FIELD, "recklessSwings")
    field:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    f.reckless = field
    -- The charges in the corner chip, the seconds as the running foot line (the 34 field with a count).
    f.chip = S.FieldCount(field)
    f.run = S.FieldRun(field, "run")
    -- Flurry's own icon, dim, where the game's button stands over it (BuildFlurry).
    local fl = S.Field(f, FIELD)
    FlurryIcon(fl)
    S.Lit(fl, false)
    f.flurryIcon = fl
    -- Gore Drinker's own icon, dim, where the game's button stands over it (BuildGoreDrinker).
    local gd = S.Field(f, FIELD)
    GoreDrinkerIcon(gd)
    S.Lit(gd, false)
    gd:Hide()
    f.goreIcon = gd
    -- Optional BT / WW / Execute cue field spaced by S.GlowRoom so highlights never touch Flurry.
    local cue = S.Field(f, FIELD, "bloodthirst")
    local K = S.Kit()
    if K and K.Glow then
        local gWrap = CreateFrame("Frame", nil, cue)
        gWrap:SetAllPoints(cue)
        local _, pick = K.Glow(gWrap, nil, FIELD, FIELD)
        cue.glowTop, cue.glow = gWrap, pick
        pick("none")
    end
    cue:Hide()
    f.cue = cue
    -- Optional Spearing Strike side field (17/34/0 Fury weave) wrapped in spearHpWrap for native <= 20% target HP suppression.
    local spearHpWrap = CreateFrame("Frame", nil, f)
    spearHpWrap:SetSize(1, 1)
    spearHpWrap:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    spearHpWrap:Show()
    f.spearHpWrap = spearHpWrap
    local spear = S.Field(spearHpWrap, FIELD, "spearingStrike")
    if K and K.Glow then
        local sWrap = CreateFrame("Frame", nil, spear)
        sWrap:SetAllPoints(spear)
        local _, sPick = K.Glow(sWrap, nil, FIELD, FIELD)
        spear.glowTop, spear.glow = sWrap, sPick
        sPick("none")
    end
    spear.label = false
    spear:Hide()
    f.spear = spear
    if CD and CD.Create then
        f.giantView = CD.Create(spear, { SP.DRAGONKIN, SP.GIANT }, function(cell)
            local lbl = cell:CreateFontString(nil, "OVERLAY")
            ns.SetFont(lbl, SP.LABEL_SIZE, "OUTLINE")
            lbl:SetTextColor(SP.GOLD[1], SP.GOLD[2], SP.GOLD[3])
            lbl:SetPoint("CENTER", cell, "CENTER", 0, ns.UI and ns.UI.FigureDrop and ns.UI.FigureDrop(SP.LABEL_SIZE) or 0)
            lbl:SetText("x2")
            cell:Show()
        end)
        if f.giantView then
            f.giantView.frame:SetFrameLevel(spear:GetFrameLevel() + 6)
            st.giantWhy = "built"
        end
    end
    -- Shown from the start at alpha 0: a fight changes only its alpha (S.Visible); Flurry's container is in it.
    f:Show()
    f:SetAlpha(0)
    Lay()
    return f
end
F.Build = Build

-- The tick: a tenth of a second at most, on a frame of its own that shows only in a fight or unlocked (the tile is
-- always shown for Flurry's container, so its own OnUpdate would run every frame of the session, unprotected: an
-- error there would come every tick).
local driver = CreateFrame("Frame")
driver:Hide()
F.driver = driver
local elapsed = 0
driver:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + (tonumber(dt) or 0)
    local step = st.charges > 0 and 0.1 or 0.2
    if elapsed < step then return end
    elapsed = 0
    if not (tile and S.Active(m) and (S.inCombat or unlocked)) then driver:Hide(); return end
    local on = unlocked or AnyWanted()
    local ok, err = pcall(F.Refresh)
    if not ok then Fail(err) end
    if not on then driver:Hide() end
end)
local function Drive()
    if ns.ClassDisplaysOn() and tile and S.Active(m) and (unlocked or (S.inCombat and AnyWanted())) then
        driver:Show()
    else
        driver:Hide()
    end
end
function m.OnOptionCombat()
    Drive()
    local ok, err = pcall(F.Refresh)
    if not ok then Fail(err) end
end

function F.Refresh(now)
    now = now or ns.Now()
    local t = tile
    if not t then return end
    if not ns.ClassDisplaysOn() then
        S.Visible(t, false)
        ApplySpearHpGate(t, false, false)
        UpdateGiantBadge(t, false)
        return
    end
    local left = Left(now)
    local def = DefensiveStance()
    local db = ns.db
    local mode = TileMode(db)
    local active = db ~= nil and mode ~= "off"
    local rsOn = active and db.furyReckless ~= false and (mode == "on" or S.Has("recklessSwings"))
    local flOn = active and db.furyFlurry ~= false and (mode == "on" or S.Has("flurry"))
    local gdOn = active and db.furyGoreDrinker ~= false and (mode == "on" or S.Has("goreDrinker"))
    local rotTal = active and db.furyRotation ~= false and (mode == "on" or S.Has("bloodthirst"))
    local rotOn = rotTal and (not def or S.Has("defiance") == true)
    local spTal = SpearTalent()
    local spOn = spTal and not def
    local anySpec = rsOn or flOn or gdOn or rotTal or spTal
    local show = (S.inCombat and (rsOn or flOn or gdOn or rotOn or spOn)) or unlocked
    -- It holds Flurry's and Gore Drinker's containers of the game's: only its alpha in a fight (S.Visible), shown out of one.
    S.Visible(t, show == true)
    if not S.Locked() then
        t:Show()
        if t.layKind ~= S.GlowKind() or t.orderSig ~= S.TileOrderSig("fury", DEFAULT_ORDER)
            or t.dockMode ~= S.SideDockMode(spearAnchor) or t.spearTal ~= spTal
            or t._gdWant ~= gdOn or t._flWant ~= flOn then
            Lay()
        end
    end
    if not show then
        ApplySpearHpGate(t, false, false)
        UpdateGiantBadge(t, false)
        return
    end
    -- Counted only while the swings are heard: without PLAYER_SWING no charge can be taken off.
    local heard = S.registered.PLAYER_SWING == true
    local activeRS = rsOn and left > 0 and not st.unsure and heard
    -- Reckless Swings' phase, a word (/hc check, noted when it changes in a fight).
    st.phase = not rsOn and "off" or (not heard and "unheard")
        or (left > 0 and (st.unsure and "unsure" or "charges")) or "after"
    if S.inCombat then Say("phase", st.phase) end
    S.Lit(t.reckless, activeRS or unlocked)
    -- The charges in the corner chip from 1, the seconds left of its 8 as the foot line (unlocked: 2 left, 6 s).
    local count = activeRS and left or (unlocked and 2 or 0)
    local share = activeRS and math.max(0, math.min(1, (SAFE - (now - st.castAt)) / SAFE)) or (unlocked and 0.75 or nil)
    if t.chip then t.chip:SetCount(count) end
    S.SetRun(t.reckless, share, "run")
    st.drawnCount, st.drawnShare = count, share   -- numbers: written out by /hc check only
    -- After its charges: the game's sweep of the 15 s cooldown, set as it changes (a cast, SPELL_UPDATE_COOLDOWN),
    -- not every tick. While charges run the seconds above stand alone.
    local rsLive = not activeRS and not unlocked and S.inCombat and rsOn
    if t.reckless.cooldown and (t.rsSweep or t.rsLive ~= rsLive) then
        if rsLive then
            S.Sweep(t.reckless.cooldown, "recklessSwings")
        else
            pcall(t.reckless.cooldown.Clear, t.reckless.cooldown)
        end
        t.rsSweep, t.rsLive = false, rsLive
    end
    st.rsSweep = rsLive
    local fallbackUnlocked = unlocked and not anySpec
    local showRS = (rsOn or fallbackUnlocked) == true
    if t._rsShown ~= showRS then t._rsShown = showRS; t.reckless:SetShown(showRS) end
    -- Immediate alpha hide/show for native AuraContainer hosts when toggled mid-combat (layout settles OOC).
    if t.flurryIcon then S.Visible(t.flurryIcon, flOn or fallbackUnlocked) end
    if t.goreIcon then S.Visible(t.goreIcon, gdOn) end
    if t.cue then
        local showCue = (rotOn or (unlocked and rotTal)) == true
        if t._cueShown ~= showCue then t._cueShown = showCue; t.cue:SetShown(showCue) end
        if showCue then
            local spellKey, tag, lit, why = NextFuryCue(def)
            if unlocked and not S.inCombat then
                local wwFirst = Prio() == "ww"
                spellKey, tag, lit, why = wwFirst and "whirlwind" or "bloodthirst", wwFirst and "WW" or "BT", true, "unlocked"
            end
            st.cueWhy = why
            if S.inCombat then Say("cue", tag, why) end
            if t.cueKey ~= spellKey then
                S.SetIcon(t.cue, spellKey)
                t.cueKey = spellKey
                t.cueSweep = true
            end
            st.cueKey = spellKey
            S.Lit(t.cue, lit)
            if t.cue.glow then
                local gKind, gCol = S.GlowKind(), S.GlowColor()
                if t.layKind ~= gKind and not S.Locked() then Lay() end
                if t.cueGlowLit ~= lit or t.cueGlowK ~= gKind or t.cueGlowC ~= gCol then
                    t.cue.glow(lit and gKind or "none", gCol)
                    t.cueGlowLit, t.cueGlowK, t.cueGlowC = lit, gKind, gCol
                end
            end
            -- The game's sweep is set when the cue's spell or its cooldown changed (a cast, SPELL_UPDATE_COOLDOWN),
            -- not every tick: the Cooldown frame runs it on its own.
            local live = (not unlocked or S.inCombat) and (spellKey == "bloodthirst" or spellKey == "whirlwind")
            if t.cue.cooldown and (t.cueSweep or t.cueLive ~= live) then
                if live then
                    S.Sweep(t.cue.cooldown, spellKey)
                else
                    pcall(t.cue.cooldown.Clear, t.cue.cooldown)
                end
                t.cueSweep, t.cueLive = false, live
            end
        end
    end
    if t.spear then
        local showSpear = ((S.inCombat and spOn) or (unlocked and spTal)) == true
        S.Visible(t.spear, showSpear)
        if not S.Locked() then t.spear:SetShown(spTal) end
        local spearFight = S.inCombat and spOn
        local enemy = spearFight and TargetEnemy() or nil
        ApplySpearHpGate(t, spearFight, unlocked and not S.inCombat and spTal, enemy)
        if showSpear then
            local sLit, sWhy
            if unlocked and not S.inCombat then
                sLit, sWhy = true, "unlocked"
            else
                sLit, sWhy = SpearReady(enemy)
            end
            st.spearWhy = sWhy
            if S.inCombat then Say("spear", sLit and "lit" or "wait", sWhy) end
            S.Lit(t.spear, sLit)
            if t.spear.glow then
                local gKind, gCol = S.GlowKind(), S.GlowColor()
                if t.spGlowLit ~= sLit or t.spGlowK ~= gKind or t.spGlowC ~= gCol then
                    t.spear.glow(sLit and gKind or "none", gCol)
                    t.spGlowLit, t.spGlowK, t.spGlowC = sLit, gKind, gCol
                end
            end
            local spLive = S.inCombat and spOn
            if t.spear.cooldown and (t.spearSweep or t.spLive ~= spLive) then
                if spLive then
                    S.Sweep(t.spear.cooldown, "spearingStrike")
                else
                    pcall(t.spear.cooldown.Clear, t.spear.cooldown)
                end
                t.spearSweep, t.spLive = false, spLive
            end
        else
            st.spearWhy = SpearWhy(def)
            if t.spear.glow and t.spGlowLit ~= false then
                t.spear.glow("none")
                t.spGlowLit = false
            end
        end
        UpdateGiantBadge(t, showSpear)
    end
end

anchor.module = m
anchor.enabled = AnyWanted
anchor.OnUnlock = function(on)
    unlocked = on == true
    -- Every anchor hears every unlock (Specs.lua, S.SetUnlocked): the tile is built only where it is wanted
    -- (else unlocking builds it for every class, and its tick then runs every frame).
    local wanted = AnyWanted()
    if unlocked and wanted then
        local t = Build()
        Lay()
        if not S.Locked() then
            if FlurryOn() then BuildFlurry(t); SetFlurry(true) end
            if GoreDrinkerOn() then BuildGoreDrinker(t); SetGoreDrinker(true) end
        end
    elseif tile and not S.Locked() then
        Lay()
    end
    Drive()
    if wanted or tile then
        local ok, err = pcall(F.Refresh)
        if not ok then Fail(err) end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Events.
-- ---------------------------------------------------------------------------------------------
local mains = {}   -- recent main hand swings: { at, extra }
local lastMainAt, lastMainDuration
local abilityAt, mainAt   -- the frame of the last Heroic Strike/Cleave, of the last main swing
local absorbedAt          -- the frame whose one main swing the ability's cast already paid for

local mainsHead = 0
local function OnSwing(duration, hand, now)
    if not (Plain(duration) and Plain(hand)) then
        -- A swing whose hand cannot be read took a charge, but whether it was an ability's own
        -- swing is not to be told: the count is no longer sure, and the bars stay dark until the
        -- next cast (in doubt, silence).
        if Left(now) > 0 then Spend("swing?", now); st.unsure = true end
        return
    end
    if hand == RANGED then return end
    local main = hand == MAIN_HAND
    if main then
        local extra = lastMainAt and now - lastMainAt <= EXTRA_GAP and (lastMainDuration or 0) >= EXTRA_MIN or false
        mainsHead = (mainsHead % 8) + 1
        local rec = mains[mainsHead]
        if rec then rec.at, rec.extra = now, extra else mains[mainsHead] = { at = now, extra = extra } end
        lastMainAt, lastMainDuration = now, type(duration) == "number" and duration or nil
        -- The ability's own swing, the first main swing of its frame: its cast paid; an extra swing in the
        -- same frame pays its own (else the count depends on the order of the events).
        if abilityAt == now and absorbedAt ~= now then absorbedAt, mainAt = now, now; return end
        mainAt = now
    end
    st.swings = st.swings + 1
    Spend(main and "swing" or "offhand", now)
end

-- A Windfury signal (Extra.lua): its strike is counted by its own swing event; only where none came
-- around it does the signal take the charge itself.
local wfLastAt
local function OnWindfury(at)
    if not (S.Active(m) and Left(at) > 0) then return end
    -- One signal reaches here by more than one way (the HoJ watcher and the cooldown's own): taken once
    -- (else one callback spends two charges).
    if wfLastAt and math.abs(at - wfLastAt) < 0.05 then return end
    wfLastAt = at
    ns.After(WF_AROUND, function()
        if Left(ns.Now()) <= 0 or st.castAt > at then return end
        for _, s in ipairs(mains) do
            if s.extra and math.abs(s.at - at) <= WF_AROUND then return end
        end
        st.wfOnly = st.wfOnly + 1
        Spend("windfury", ns.Now())
    end)
end
if X and X.wfListeners then X.wfListeners[#X.wfListeners + 1] = OnWindfury end

local STRIKE_KEYS = { "heroicStrike", "cleave" }

function m.WantsEvent(_, event)
    if event == "PLAYER_SWING" then
        return st.charges > 0 or RecklessOn()
    end
    return tile ~= nil or st.charges > 0 or AnySpecWanted()
end

function m.OnEvent(_, event, a1, a2, a3, a4)
    -- Shared cast and swing events still spend the eight-second buff while the tile sleeps.
    if not (tile or st.charges > 0 or AnySpecWanted()) then return end
    local visible = ns.ClassDisplaysOn()
    local now = ns.Now()
    if event == "PLAYER_SWING" then
        if not visible and Left(now) <= 0 then return end
        if not (RecklessOn() or st.charges > 0) then return end
        OnSwing(a1, a2, now)
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        S.CooldownEvent(a1, a2, a3, a4)
        if tile then tile.cueSweep, tile.rsSweep, tile.spearSweep = true, true, true end
    elseif event == "PLAYER_TARGET_CHANGED" then
        st.revision = (st.revision or 0) + 1
        if not (tile and S.inCombat) then return end
    elseif event == "UPDATE_SHAPESHIFT_FORM" then
        if not (tile and S.inCombat) then return end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not (Plain(a3) and type(a3) == "number") then return end
        if S.Is("bloodthirst", a3) then S.Cast("bloodthirst"); if tile then tile.cueSweep = true end
        elseif S.Is("whirlwind", a3) then SyncWhirlwindBase(); S.Cast("whirlwind"); if tile then tile.cueSweep = true end
        elseif S.Is("spearingStrike", a3) then S.Cast("spearingStrike"); if tile then tile.spearSweep = true end
        elseif S.Is("recklessSwings", a3) then
            S.Cast("recklessSwings"); if tile then tile.rsSweep = true end
            st.charges, st.castAt, st.castRank, st.unsure = CHARGES, now, a3, false
            st.lastSpend = nil
            S.Note(m, "cast " .. a3)
        elseif RecklessOn() or st.charges > 0 then
            local key = S.Which(a3, STRIKE_KEYS)
            if key then
                st.strikeRank = a3
                st.strikes = st.strikes + 1
                if abilityAt == now then return end
                abilityAt = now
                -- Its swing already took the charge in this frame (then that swing counts as the ability's),
                -- else the cast takes it and the frame's first main swing is the ability's own.
                if mainAt ~= now then Spend(key, now) else absorbedAt = now end
            end
        end
    end
    if visible and (tile or AnySpecWanted()) then F.Refresh(now) end
end

function m.OnProfile()
    SyncWhirlwindBase()
    if not AnyWanted() and not tile then return end
    flurry.retryCount, gore.retryCount = 0, 0
    local t = Build()
    Lay()
    if t and t.spear then S.SetIcon(t.spear, "spearingStrike") end
    if ns.ClassDisplaysOn() and FlurryOn() then BuildFlurry(t) end
    if ns.ClassDisplaysOn() and GoreDrinkerOn() then BuildGoreDrinker(t) end
    -- Prepared stack displays must survive a pause that spans the pull.
    -- F.Refresh hides the whole row. Only the individual field can disarm it.
    SetFlurry(FlurryOn())
    SetGoreDrinker(GoreDrinkerOn())
    Drive()
    F.Refresh()
end

function m.OnCombat(_, entering)
    SyncWhirlwindBase()
    if entering then
        Unsay()
        st.revision = (st.revision or 0) + 1
    end
    if not entering then
        -- The charges stay with their 8 s: the next pull may come before they run out (else a chain pull loses
        -- three). Left() ends them by the clock.
        if Left() == 0 then st.unsure = false end
        flurry.retryCount, gore.retryCount = 0, 0
        local t = tile
        -- What changed in the fight (the setting, a talent) is set as it ends.
        if t then
            Lay()
            if ns.ClassDisplaysOn() and FlurryOn() then BuildFlurry(t) end
            if ns.ClassDisplaysOn() and GoreDrinkerOn() then BuildGoreDrinker(t) end
            SetFlurry(FlurryOn())
            SetGoreDrinker(GoreDrinkerOn())
        end
    elseif AnyWanted() then
        Build()
    end
    Drive()
    F.Refresh()
end

-- ---------------------------------------------------------------------------------------------
-- /hc check.
-- ---------------------------------------------------------------------------------------------
local function TF(v) return v == true and "T" or (v == false and "F" or "?") end

-- A spell as the cue asks it: ready, cd, nopower, unusable, range, unknown, or "?" where the client did not say.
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

-- A frame of the addon's own whose alpha only S.Visible sets: none, hidden, a0 (shown, see-through) or shown.
local function Seen(f)
    if not f then return "none" end
    if not f:IsShown() then return "hidden" end
    local get = f.GetAlpha
    local a = type(get) == "function" and get(f) or nil
    if a == nil then return "shown" end
    if not Plain(a) then return "native" end
    return a > 0 and "shown" or "a0"
end

-- /hc check: talents, each part on or off and why, Reckless Swings' phase and count, the cue and why, the frame.
-- Runs without a tile (an Arms or Protection warrior, before its first build): it then says why there is none.
function m.Check(_, add)
    add("rs=" .. TF(S.Talent("recklessSwings")) .. " flurry=" .. TF(S.Talent("flurry"))
        .. " gd=" .. TF(S.Talent("goreDrinker")) .. " bt=" .. TF(S.Talent("bloodthirst"))
        .. " sp=" .. TF(S.Talent("spearingStrike")))
    local def = DefensiveStance()
    local spOn, gdOn = SpearOn(def), GoreDrinkerOn()
    add("show rs=" .. TF(RecklessOn()) .. " fl=" .. TF(FlurryOn()) .. " gd=" .. TF(gdOn)
        .. " rot=" .. TF(RotationOn()) .. " sp=" .. TF(spOn) .. " rend=" .. TF(Db() and Db().furyRend == true))
    add("phase=" .. tostring(st.phase or "none") .. " unsure=" .. TF(st.unsure) .. " cueLast=" .. tostring(st.cueWhy or "none"))
    local cueWhy = PartWhy("furyRotation", "bloodthirst")
    if cueWhy == "on" and def then cueWhy = S.Has("defiance") and "on(def:defiance)" or "stance:defensive" end
    local any = RecklessOn() or FlurryOn() or gdOn or RotationOn() or spOn
    add("active=" .. (any and "yes" or ("no why=" .. PartWhy("furyReckless", "recklessSwings"))))
    add("rsWhy=" .. PartWhy("furyReckless", "recklessSwings"))
    add("flWhy=" .. PartWhy("furyFlurry", "flurry"))
    add("prio=" .. Prio() .. " impWW=" .. TF(S.Talent("improvedWhirlwind")) .. " defTal=" .. TF(S.Talent("defiance")))
    add("gdWhy=" .. PartWhy("furyGoreDrinker", "goreDrinker"))
    add("cueWhy=" .. cueWhy)
    add("spWhy=" .. SpearWhy(def))
    if S.registered.PLAYER_SWING ~= true then add("charges silent: PLAYER_SWING not heard") end
    local now = ns.Now()
    local left = Left(now)
    add("tile=" .. (left > 0 and "RS" or "idle") .. " charges=" .. left
        .. (left > 0 and string.format(" age=%.1fs", now - st.castAt) or ""))
    if st.castRank then add("cast=" .. st.castRank) end
    if st.strikeRank then add("hs=" .. st.strikeRank) end
    add("swings=" .. st.swings .. " strikes=" .. st.strikes)
    add("wfonly=" .. st.wfOnly)
    if st.lastSpend then add("last=" .. st.lastSpend) end
    add("flurrybox=" .. flurry.why .. " flChip=" .. tostring(flurry.chip or "none")
        .. " flEn=" .. TF(flurry.enabled)
        .. " flTry=" .. tostring(flurry.tries or 0) .. "/" .. tostring(flurry.retryCount or 0)
        .. (flurry.retryPending and " flRetry=pending" or ""))
    if flurry.err then add("flErr=" .. flurry.err) end
    if gdOn or gore.box or gore.why ~= "none" then
        add("gorebox=" .. gore.why .. " gdChip=" .. tostring(gore.chip or "none")
            .. " gdEn=" .. TF(gore.enabled)
            .. " gdTry=" .. tostring(gore.tries or 0) .. "/" .. tostring(gore.retryCount or 0)
            .. (gore.retryPending and " gdRetry=pending" or ""))
        if gore.time ~= nil or gore.bar ~= nil then
            add("gdTime=" .. TF(gore.time) .. " gdBar=" .. TF(gore.bar))
        end
        if gore.err then add("gdErr=" .. gore.err) end
    end
    add("cue=" .. tostring(st.cueKey or "none") .. " def=" .. TF(def))
    add("rscd=" .. TF(st.rsSweep) .. " ready=" .. tostring(S.Ready("recklessSwings") or "?"))
    if spOn or SpearTalent() or st.giantWhy then
        add("spState=" .. tostring(st.spearWhy or "none") .. " spHp=" .. tostring(st.spearHpWhy or "none")
            .. " giant=" .. tostring(st.giantWhy or "none") .. " x2=" .. tostring(st.giantDraw or "none"))
    end
    -- What the field drew: the charges in its chip / the share of its 8 s on the foot line.
    if tile then
        local n = st.drawnCount or 0
        add("drawn rs=" .. (n > 0 and (n .. "/" .. ("%.1f"):format(st.drawnShare or 0)) or "-") .. " flIcon=" .. Seen(tile.flurryIcon))
    end
    add("exec=" .. SpellWord("execute", true) .. " bt=" .. SpellWord("bloodthirst")
        .. " ww=" .. SpellWord("whirlwind") .. " sp=" .. SpellWord("spearingStrike"))
    local t = tile
    if t then
        add("frame=" .. Seen(t) .. " rsField=" .. Seen(t.reckless) .. " cueField=" .. Seen(t.cue)
            .. " flurryOn=" .. TF(flurry.box ~= nil and flurry.enabled == true)
            .. " gdOn=" .. TF(gore.box ~= nil and gore.enabled == true))
        add("spField=" .. Seen(t.spear) .. " spDock=" .. tostring(t.dockMode or "-")
            .. " gdField=" .. Seen(t.goreIcon))
    else
        add("frame=none")
    end
    local db = ns.db or {}
    local x, y = db.furyTileX, db.furyTileY
    local moved = x ~= ns.DEFAULTS.furyTileX or y ~= ns.DEFAULTS.furyTileY
    add(("anchor=%s(%s,%s) w=%s"):format(moved and "moved" or "default", tostring(x), tostring(y), tostring(anchor.w))
        .. (anchor.pending and " pending" or ""))
    local diff = {}
    for k, v in pairs(m.defaults) do
        if db[k] ~= nil and db[k] ~= v then diff[#diff + 1] = k .. "=" .. tostring(db[k]) end
    end
    table.sort(diff)
    if #diff == 0 then add("opts=default") else add("opts:"); for _, d in ipairs(diff) do add(d) end end
    if errors > 0 then add("errors=" .. errors) end
end

-- ---------------------------------------------------------------------------------------------
-- The page: WARRIOR → Fury. Its preview: the tile with two charges left and Flurry full.
-- ---------------------------------------------------------------------------------------------
S.Page({
    key = "fury", group = "warrior", name = L.FURY_PAGE, module = m, order = 30, icon = S.SPEC_ICON.fury,
    sub = L.FURY_PAGE_SUB, segW = 240,
    build = function(page, kit)
        local L2 = kit.L
        kit.Heading(page, L2.FURY_SEC, 1329555)
        kit.SegmentRow(page, "furyTile", L2.FURY_TILE_OPT, L2.FURY_TILE_TIP, 180,
            { { "auto", L2.FURY_AUTO }, { "on", L2.FURY_ON }, { "off", L2.FURY_OFF } })
        kit.Needs(kit.ToggleRow(page, "furyReckless", L2.FURY_RECKLESS, L2.FURY_RECKLESS_TIP, L2.FURY_RECKLESS_HINT), "recklessSwings").dimBy = "furyTile"
        kit.Needs(kit.ToggleRow(page, "furyFlurry", L2.FURY_FLURRY, L2.FURY_FLURRY_TIP), "flurry").dimBy = "furyTile"
        kit.Needs(kit.ToggleRow(page, "furyGoreDrinker", L2.FURY_GORE_DRINKER, L2.FURY_GORE_DRINKER_TIP), "goreDrinker").dimBy = "furyTile"
        kit.Needs(kit.ToggleRow(page, "furyRotation", L2.FURY_ROT, L2.FURY_ROT_TIP), "bloodthirst").dimBy = "furyTile"
        kit.Needs(kit.SegmentRow(page, "furyPrio", L2.FURY_PRIO, L2.FURY_PRIO_TIP, 180,
            { { "ww", L2.FURY_PRIO_WW }, { "bt", L2.FURY_PRIO_BT } }), "bloodthirst").dimBy = "furyTile"
        kit.Needs(kit.ToggleRow(page, "furySpear", L2.FURY_SPEAR, L2.FURY_SPEAR_TIP), "spearingStrike").dimBy = "furyTile"
        kit.ToggleRow(page, "furyRend", L2.FURY_REND, L2.FURY_REND_TIP)
        if ns.Plates and ns.Plates.BuildOverpowerOption then
            ns.Plates.BuildOverpowerOption(page, kit)
        end
    end,
    -- The preview as a fight draws it: two charges left with 6 s, Flurry at 3, the cue due,
    -- plus Spearing Strike beside the row when talented on a 17/34/0 Fury build.
    sample = function(parent)
        local f = CreateFrame("Frame", nil, parent)
        local holder = CreateFrame("Frame", nil, f)
        holder:SetPoint("CENTER", f, "CENTER", 0, 0)
        holder:SetSize(TILE_W, TILE_H)
        f.band = Ground(holder)
        local rs = S.Field(holder, FIELD, "recklessSwings")
        rs:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
        S.SetCount(rs, 2)
        S.SetRun(rs, 0.75, "run")
        local fl = S.Field(holder, FIELD)
        FlurryIcon(fl)
        -- Its stacks as the fight draws them: in the corner chip.
        S.SetCount(fl, 3)
        local gd = S.Field(holder, FIELD)
        GoreDrinkerIcon(gd)
        if S.TimedStackFace then
            gd.face = S.TimedStackFace(gd, {
                size = FIELD, fillParent = true, icon = GORE_DRINKER_BUFF,
                secs = 6, stacks = 3, barShare = 0.75, tone = "run",
            })
            if gd.face.icon and (not gd.face.icon.GetTexture or not gd.face.icon:GetTexture()) then
                gd.face.icon:SetTexture(GORE_DRINKER_ICON)
            end
        else
            S.SetCount(gd, 3)
        end
        gd:Hide()
        local wwFirst = Prio() == "ww"
        local cue = S.Field(holder, FIELD, wwFirst and "whirlwind" or "bloodthirst")
        local K = S.Kit()
        if K and K.Glow then
            local gWrap = CreateFrame("Frame", nil, cue)
            gWrap:SetAllPoints(cue)
            local _, pick = K.Glow(gWrap, nil, FIELD, FIELD)
            cue.glow = pick
        end
        local spear = S.Field(f, FIELD, "spearingStrike")
        spear.label = false
        S.Lit(spear, true)
        spear:Hide()
        local function Refresh()
            local db = Db()
            local gap = Gap()
            local cueOn = RotationTalent()
            local mode = TileMode()
            local gdShow = mode == "on" or S.Has("goreDrinker")
            local hasFury = S.Has("bloodthirst") or S.Has("recklessSwings") or S.Has("flurry") or S.Has("goreDrinker")
            local spShow = mode == "on"
                or (S.Has("spearingStrike") and hasFury and not (ns.Arms and ns.Arms.TileOn and ns.Arms.TileOn()))
            local order = S.TileOrder("fury", DEFAULT_ORDER)
            local map = { reckless = rs, flurry = fl, goreDrinker = gd, cue = cue }
            local x, shown = 0, 0
            for _, key in ipairs(order) do
                if (key ~= "cue" or cueOn) and (key ~= "goreDrinker" or gdShow) then
                    local part = map[key]
                    part:ClearAllPoints()
                    part:SetPoint("TOPLEFT", holder, "TOPLEFT", x, 0)
                    x = x + FIELD + gap
                    shown = shown + 1
                end
            end
            local baseW = RowWidth(shown)
            holder:SetSize(baseW, TILE_H)
            gd:SetShown(gdShow)
            cue:SetShown(cueOn)
            local ww = Prio() == "ww"
            f.cueKey = ww and "whirlwind" or "bloodthirst"
            S.SetIcon(cue, f.cueKey)
            if cue.glow then cue.glow(S.GlowKind(), S.GlowColor()) end
            local spGap = 2 * gap
            local solo = SpearTalent() and not (RecklessOn() or FlurryOn() or GoreDrinkerOn() or cueOn)
                and S.SideDockMode(spearAnchor) ~= "free"
            holder:SetShown(not solo)
            spear:SetShown(spShow)
            if solo then
                spear:ClearAllPoints()
                spear:SetPoint("CENTER", f, "CENTER", 0, 0)
            elseif spShow then
                S.AttachSide(spear, holder, spGap)
            end
            f.spearGap = spGap
            f:SetSize(solo and FIELD or baseW + (spShow and 2 * (spGap + FIELD) or 0), TILE_H)
            local tileOn = mode ~= "off"
            rs:SetAlpha((tileOn and db.furyReckless ~= false) and 1 or 0.3)
            fl:SetAlpha((tileOn and db.furyFlurry ~= false) and 1 or 0.3)
            gd:SetAlpha((tileOn and db.furyGoreDrinker ~= false) and 1 or 0.3)
            cue:SetAlpha((tileOn and db.furyRotation ~= false) and 1 or 0.3)
            spear:SetAlpha((tileOn and db.furySpear ~= false) and 1 or 0.3)
        end
        Refresh()
        f.rs, f.fl, f.gd, f.cue, f.spear, f.Refresh = rs, fl, gd, cue, spear, Refresh
        return f
    end,
})

return F
