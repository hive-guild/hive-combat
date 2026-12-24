-- TwistJudge.lua: "Judgement first" on the twist tile. Leaving Seal of Command with the copies
-- full, Judgement comes before the switch where it is ready, or will be before the next swing and the global cooldown
-- after it: it then still unleashes Command. wowsims/forever, retribution default.apl.siml, "Judgement outlasts the
-- swap": time_to_ready >= auto_time_to_next(main_hand) + gcd lets the switch go at once. Judgement does not use the
-- seal up in Forever, so TWIST follows as soon as it is on cooldown. Only this one moment: no rotation.
--
-- Twist.lua draws it (J.Build): the copies stay the game's to compare, this file only says which face may be seen:
--   "now"   JUDGE filled and lit: Judgement is ready and can be cast
--   "soon"  JUDGE hollow, dimmed: hold the seal, Judgement comes first
--   nil     TWIST and SWING, as without this file. Also wherever something here cannot be told.
-- What it is told by, all plain in a fight: the player's own casts (which seal is up, Judgement's cast), PLAYER_SWING
-- with the swing's length, the casts that restart the swing (S.RestartsSwing), C_Spell.GetSpellCooldown's isActive
-- (S.Ready) and IsSpellUsable. No aura is read in a fight.
-- Between two swings Judgement's time and the swing's run down together, so the answer only changes with a swing, a
-- cast or Judgement coming ready, and never flickers.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
local T = ns.Twist
if not (S and T) then return end
local Plain = ns.Plain

local TJ = {}
ns.TwistJudge = TJ

local C = {
    TICK = 0.1,
    CD = 10,           -- 20271; Improved Judgement (25956, two ranks) takes 1 or 2 s off
    GCD = 1.5,         -- after the swing, before the switch
    SEAL_TIME = 30,    -- every seal's own time
    MAIN_HAND = 0,     -- Enum.PlayerSwingType.MainHand
}
TJ.C = C

S.Text({
    TWIST_JUDGE = { "Judge First", "Richturteil zuerst" },
    TWIST_JUDGE_TIP = {
        "Judge while Seal of Command is still up, then switch at TWIST.",
        "Richte noch mit Siegel des Befehls und wechsle dann bei TWIST.",
    },
    TWIST_JUDGE_HINT = { "Gray: keep your seal. Gold: judge now.", "Grau: Siegel halten. Gold: jetzt richten." },
})

S.WatchKnown("judgement")
S.Watch("judgement", C.CD)

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    PLAYER_TARGET_CHANGED = true,
    PLAYER_SWING = true,
    UNIT_SPELLCAST_START = true,
    UNIT_SPELLCAST_SUCCEEDED = true,
    SPELL_UPDATE_COOLDOWN = true,
}
local m = S.Module({
    key = "twistJudge",
    classes = { PALADIN = true },
    defaults = { twistJudge = true },
    events = EVENTS,
})
TJ.module = m
S.Want(EVENTS)

local st = { seal = nil, sealEnds = nil, swingAt = nil, swingDur = nil, state = nil, why = "-" }
TJ.state = st

local function Num(v) return Plain(v) and type(v) == "number" end

local function On()
    local db = ns.db
    if not (db and db.twistJudge ~= false and ns.ClassDisplaysOn() == true and ns.TwistOn ~= nil and ns.TwistOn() == true) then
        return false
    end
    local a, b = db.twistA or "command", db.twistB or "righteousness"
    return a ~= b and (a == "command" or b == "command")
end

function m.State()
    if On() then return true end
    local why = T.JudgeState()
    return false, why ~= "on" and why or "tileOff"
end

-- Retribution's tier 1, Justice Battlegear (item set 2106, wowsims/forever 5bb771a6d): five pieces take half a second
-- off Judgement (1301702). By slot: head, shoulders, chest, legs, feet, hands; some pieces also come crafted.
local SET_SLOTS = { 1, 3, 5, 7, 8, 10 }
local SET_ITEMS = { [280925] = true, [280926] = true, [280927] = true, [280928] = true, [280929] = true, [280930] = true,
    [273908] = true, [273909] = true, [273910] = true, [273911] = true }
local function SetPieces()
    local get, n = _G.GetInventoryItemID, 0
    if type(get) ~= "function" then return 0 end
    for i = 1, #SET_SLOTS do
        local ok, id = pcall(get, "player", SET_SLOTS[i])
        if ok and Plain(id) and id and SET_ITEMS[id] then n = n + 1 end
    end
    return n
end
-- Judgement's cooldown with the talent as last read and the set worn; unread, the longest it can be. Armour cannot be
-- changed in a fight, so it is read as one begins.
local function SyncCooldown()
    st.pieces = SetPieces()
    S.Watch("judgement").base = C.CD - math.min(2, S.TalentRank("improvedJudgement") or 0) - (st.pieces >= 5 and 0.5 or 0)
end

-- Seconds to the next main hand swing; 0 where it is due or none was seen yet.
local function NextSwing(now)
    if not st.swingAt then return 0 end
    return math.max(0, st.swingAt + st.swingDur - now)
end

local function Said(f, a, b)
    if type(f) ~= "function" then return nil end
    local ok, v = pcall(f, a, b)
    if ok and Plain(v) then return v end
    return nil
end
local function Enemy()
    return Said(_G.UnitExists, "target") == true and Said(_G.UnitIsDead, "target") == false
        and Said(_G.UnitCanAttack, "player", "target") == true
end

-- "now", "soon" or nil, and why.
local function Decide(now)
    if not On() then return nil, "off" end
    if not S.inCombat then return nil, "noFight" end
    if st.seal ~= "command" then return nil, "otherSeal" end
    if not st.sealEnds or now >= st.sealEnds then return nil, "sealOver" end
    if S.Knows("judgement") ~= true then return nil, "unlearned" end
    if not Enemy() then return nil, "target" end
    if S.InRange("judgement") == false then return nil, "range" end
    if S.Usable("judgement") ~= true then return nil, "unusable" end
    local ready = S.Ready("judgement")
    if ready == "ready" then return "now", "ready" end
    local left = S.CooldownLeft("judgement", now, ready)
    if not left then return nil, "cdUnread" end
    if left < NextSwing(now) + C.GCD then
        -- Held only for a Judgement that Command lives to see.
        if now + left >= st.sealEnds then return nil, "sealEnds" end
        return "soon", "due"
    end
    return nil, "cooling"
end

local errors = 0
local function Update()
    local ok, state, why = pcall(Decide, ns.Now())
    if not ok then
        errors = errors + 1
        S.Fail(m, state)
        state, why = nil, "error"
    end
    if why ~= st.why then
        st.why = why
        S.Note(m, why)
    end
    if state ~= st.state then
        st.state = state
        local okS, err = pcall(T.SetJudge, state)
        if not okS then errors = errors + 1; S.Fail(m, err) end
    end
end
TJ.Update = Update

local driver, acc = CreateFrame("Frame"), 0
driver:Hide()
driver:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc < C.TICK then return end
    acc = 0
    if not S.inCombat or not On() then driver:Hide(); Update(); return end
    if st.seal ~= "command" and st.state == nil then return end
    Update()
end)
TJ.driver = driver
local function Drive() driver:SetShown(S.inCombat == true and On()) end

-- Out of a fight the seal is read from its aura: one put up before the addon ran, one clicked off.
local function ReadSeal()
    local key, ends = T.ReadSeal()
    if key == nil then return end
    st.seal = key or nil
    st.sealEnds = key and (ends or ns.Now() + C.SEAL_TIME) or nil
end

function m.OnEvent(_, event, a1, a2, a3, a4)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not (Plain(a1) and a1 == "player") then return end
        -- A cast that cannot be read may have been a seal: what is up is no longer known.
        if not Num(a3) then st.seal, st.sealEnds = nil, nil; Update(); return end
        -- A swing seen before starts over with the cast; none seen stays none.
        local restarted = st.swingAt ~= nil and S.RestartsSwing(a2, a3)
        if restarted then st.swingAt = ns.Now() end
        local seal = T.SealCast(a3)
        if seal then
            st.seal, st.sealEnds = seal, ns.Now() + C.SEAL_TIME
        elseif S.Is("judgement", a3) then
            S.Cast("judgement")
        elseif not restarted then
            return
        end
        Update()
    elseif event == "UNIT_SPELLCAST_START" then
        if Plain(a1) and a1 == "player" then S.CastBegan(a2, a3) end
    elseif event == "PLAYER_SWING" then
        if Num(a1) and a1 > 0 and Num(a2) and a2 == C.MAIN_HAND then
            st.swingAt, st.swingDur = ns.Now(), a1
            Update()
        end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        -- Only for the tile's own paladin: Prot.lua asks for its own.
        if not On() then return end
        S.CooldownEvent(a1, a2, a3, a4)
        if not S.inCombat or (st.seal ~= "command" and st.state == nil) then return end
        local constants = _G.Constants
        local gcdCat = constants and constants.SpellCooldownConsts and constants.SpellCooldownConsts.GLOBAL_RECOVERY_CATEGORY
        if (not Plain(a1)) or a1 == nil or S.Is("judgement", a1)
            or (Plain(a2) and a2 ~= nil and S.Is("judgement", a2))
            or (gcdCat ~= nil and Plain(a4) and a4 == gcdCat) then
            Update()
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        if S.inCombat then Update() end
    elseif event == "PLAYER_ENTERING_WORLD" then
        ReadSeal()
        SyncCooldown()
        Drive()
        Update()
    end
end

function m.OnCombat()
    st.swingAt = nil
    ReadSeal()
    SyncCooldown()
    Drive()
    Update()
end

function m.OnOptionCombat()
    Drive()
    Update()
end

function m.OnProfile()
    ReadSeal()
    SyncCooldown()
    Drive()
    Update()
end

function m.Check(_, add)
    local now = ns.Now()
    local tile, seen = T.JudgeState()
    add("opt=" .. (ns.db.twistJudge ~= false and "on" or "off") .. " faces=" .. tostring(tile) .. " seen=" .. tostring(seen or "twist"))
    add("state=" .. tostring(st.state or "twist") .. " why=" .. tostring(st.why))
    add("seal=" .. tostring(st.seal or "?") .. (st.sealEnds and ("/" .. math.max(0, math.floor(st.sealEnds - now)) .. "s") or ""))
    local u, noPower = S.Usable("judgement")
    local left = S.CooldownLeft("judgement", now)
    add("known=" .. tostring(S.Knows("judgement")) .. " cd=" .. tostring(S.Ready("judgement") or "?")
        .. (left and ("/%.1f"):format(left) or "") .. " base=" .. tostring(S.Watch("judgement").base)
        .. " impJudge=" .. tostring(S.TalentRank("improvedJudgement") or "?")
        .. " t1=" .. tostring(st.pieces or 0))
    add("usable=" .. tostring(u) .. (noPower and "(oom)" or "") .. " range=" .. tostring(S.InRange("judgement"))
        .. " target=" .. (Enemy() and "ok" or "no"))
    add("swing=" .. (st.swingAt and ("%.1f/%.1f"):format(NextSwing(now), st.swingDur) or "none")
        .. " restart=" .. S.SwingRestartText())
    if errors > 0 then add("errors=" .. errors) end
end

return TJ
