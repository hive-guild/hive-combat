-- Specs.lua: the frame every spec feature stands on.
--
-- What lives here, and nothing else:
--   * the rank lists of every spell a feature watches, told apart by ID or, for a rank
--     Blizzard adds later, by the localized name of a known rank, as Windfury does (Events.lua). No
--     logic hangs on a single rank; Forever's own IDs (12xxxxx/13xxxxx) are never asked of C_Secrets.
--   * talents and known spells, read out of combat only (Events.lua, TalentKnown and PlayerKnows):
--     true, false or nil, and nil counts as off.
--   * the features themselves register as modules: their defaults, their texts, their option page,
--     their lines for /hc check. Each feature hangs on its own talents.
--   * one event frame for all of them. Events are registered out of combat only, one by one, and a
--     refused one is tried again later; what a module needs and did not get keeps it silent and is
--     named in /hc check.
--   * the player's own combat log lines by their HIVE colour (Events.lua hands them over, only while
--     a module wants them in this fight): never read, only handed on to a card (Display.lua, "spec").
--   * the shared pieces of the look: movable anchors, the warning plates in NO BLESSING's style, a
--     spell's readiness as Hammer.lua tells it, and the tile kit taken from the twist tile.
-- Nothing secret is compared, added or kept; amounts reach the screen only as the game's own lines.
local _, ns = ...
if ns.legacyPresent then return end
local Plain = ns.Plain
local L = ns.L

local S = { modules = {}, talent = {}, known = {}, probes = {}, missing = {}, pages = {}, sounds = {}, anchors = {},
    SPEC_ICON = ns.UI.SPEC_ICON, profileGen = 1, _evDirty = true, _form = {}, _pvp = {},
    keeping = false, linesWhy = "nofight" }
-- Kept private until SpecData, SpecLayout and SpecKit finish loading; SpecKit publishes ns.Specs.
ns._specs = S
-- The ground and the dim text of every spec module and of the coverage names.
S.INK, S.DIM = ns.UI.COLOR.ink, ns.UI.COLOR.dim

-- The last error of any feature, for /hc check ("SP error:"), and each one kept per module (ns.NoteError, Core.lua).
-- A feature's own pcall may still write S.lastError = "<key>: <message>": it lands in the module's place too. Never
-- stored in S itself, so that every write passes here.
local lastError
setmetatable(S, {
    __index = function(_, k) if k == "lastError" then return lastError end end,
    __newindex = function(t, k, v)
        if k ~= "lastError" then rawset(t, k, v); return end
        if v == nil then lastError = nil; return end
        local text = Plain(v) and tostring(v) or "?"
        local where, rest = text:match("^([%w_]+): (.*)$")
        lastError = text
        ns.NoteError(where or "specs", rest or text)
    end,
})
-- A module's fault, from the frame's own pcalls (Dispatch, OnLine, OnCombat, OnProfile and the like).
local function Fail(m, err)
    local key = type(m) == "table" and type(m.key) == "string" and m.key or "specs"
    local text = ns.NoteError(key, err) or (Plain(err) and tostring(err) or "?")
    lastError = key .. ": " .. text
    return text
end
S.Fail = Fail


local spellNameCache, spellNameApi = {}, nil
local cdNameMaps = {}
local function SpellName(id)
    if type(id) ~= "number" then return nil end
    local cSpell = _G.C_Spell
    local get = cSpell and cSpell.GetSpellName
    if not get then return nil end
    if get ~= spellNameApi then
        if type(get) ~= "function" then return nil end
        spellNameCache, spellNameApi = {}, get
        cdNameMaps = {}
        if S._resetNames then S._resetNames() end
    end
    local cached = spellNameCache[id]
    if cached ~= nil then
        if type(cached) == "string" then return cached end
        if S.inCombat then return nil end
        local now = ns.Now()
        if now < -cached then return nil end
    end
    local ok, name = pcall(get, id)
    if ok and Plain(name) and type(name) == "string" and name ~= "" then
        spellNameCache[id] = name
        return name
    end
    local now = ns.Now()
    spellNameCache[id] = -(now + (cached ~= nil and 15 or 1.5))
end
S.SpellName = SpellName

-- The localized name of a rank list: that of its first rank the client names, asked again until one
-- is there (a name can come a moment after login).
local names = {}
function S.Name(key)
    local name = names[key]
    if name ~= nil then
        if type(name) == "string" then return name end
        if S.inCombat then return nil end
        local now = ns.Now()
        if now < -name then return nil end
    end
    local list = S.RANKS[key]
    if not list then return nil end
    for i = 1, #list do
        local found = SpellName(list[i])
        if found then names[key] = found; return found end
    end
    local now = ns.Now()
    names[key] = -(now + (name ~= nil and 15 or 1.5))
end

-- Whether a spell ID is one of the list's ranks: by its ID, or by its name being that of a known rank
-- (a rank not in the list yet). An unreadable ID is none. Answers by name are kept per
-- ID once the client named it; an ID without a name yet is asked again.
local byId, matched = {}, {}
-- The rank S.Rank found per key, kept until the spellbook changes (S.ForgetRanks: SPELLS_CHANGED and the
-- other reads below, a rank told by its name, another IsPlayerSpell). Every tile asks it several times a
-- tenth of a second, each answer up to a dozen IsPlayerSpell calls.
local rankOf, rankAsk = {}, nil
function S.ForgetRanks() rankOf = {} end
function S.Is(key, id)
    if type(id) ~= "number" or not Plain(id) then return false end
    local set = byId[key]
    if not set then
        local list = S.RANKS and S.RANKS[key]
        if not list then return false end
        set = {}
        for _, rank in ipairs(list) do set[rank] = true end
        byId[key], matched[key] = set, {}
    end
    if set[id] then return true end
    local seen = matched[key][id]
    if seen ~= nil then return seen end
    local name = SpellName(id)
    if not name then return false end
    local own = S.Name(key)
    if not own then return false end
    if name == own then
        matched[key][id] = true
        -- A rank newer than the list: S.Rank looks for it first.
        rankOf[key] = nil
        return true
    end
    matched[key][id] = false
    return false
end

-- What was learnt of names, asked anew (the tests' pretend clients name spells differently).
function S.ForgetNames()
    names = {}
    spellNameCache = {}
    cdNameMaps = {}
    for key in pairs(matched) do matched[key] = {} end
    rankOf = {}
    if S._resetNames then S._resetNames() end
end

-- Which of a set of keys a spell ID is, or nil.
function S.Which(id, keys)
    for _, key in ipairs(keys) do
        if S.Is(key, id) then return key end
    end
end

-- The talent as last read out of combat: true, false or nil (nil counts as off).
function S.Talent(key) return S.talent[key] end
function S.Has(key) return S.talent[key] == true end
-- The points in it: 0 without the talent, nil where the rank was not told (a caller takes the full one then).
local talentRank = {}
function S.TalentRank(key)
    if S.talent[key] == false then return 0 end
    return S.talent[key] == true and talentRank[key] or nil
end
-- A spell of the list known by the player: true where any rank is, false where every rank was answered
-- no, nil where it cannot be told.
function S.Knows(key) return S.known[key] end

-- Whether the player can cast spell ID id right now (shared internal helper to avoid duplicate S.Rank calls).
local function UsableById(id)
    local cSpell = _G.C_Spell
    local api = cSpell and cSpell.IsSpellUsable
    if type(api) ~= "function" then return nil end
    if not id then return nil end
    local ok, usable, noPower = pcall(api, id)
    if not (ok and Plain(usable) and type(usable) == "boolean" and Plain(noPower)) then return nil end
    return usable, noPower == true
end

-- Whether a spell can be cast now as C_Spell.IsSpellUsable says it (rage, stance, the like; Hammer.lua,
-- Usability): true, false, or nil where unread. Advice asks for true (never a shout with no rage).
function S.Usable(key, rankId)
    return UsableById(rankId or S.Rank(key))
end

-- A missing range answer alone says nothing about the target. An absent,
-- friendly or dead target rules out an attack. An unreadable reaction or
-- life state is not a confirmed rejection.
function S.TargetEnemy()
    local okE, exists = pcall(_G.UnitExists, "target")
    if not (okE and Plain(exists) and type(exists) == "boolean") then return nil end
    if not exists then return false end
    local okA, attack = pcall(_G.UnitCanAttack, "player", "target")
    local knownAttack = okA and Plain(attack) and type(attack) == "boolean"
    if knownAttack and not attack then return false end
    local okD, dead = pcall(_G.UnitIsDead, "target")
    if not (okD and Plain(dead) and type(dead) == "boolean") then return nil end
    if dead then return false end
    if knownAttack then return true end
    return nil
end

-- Whether the target is in the spell's range, as C_Spell.IsSpellInRange answers it (Hammer.lua: plain in a fight):
-- true, false, or nil where unread or no answer. A recommendation at a target asks for true.
function S.InRange(key)
    local cSpell = _G.C_Spell
    local api = cSpell and cSpell.IsSpellInRange
    if type(api) ~= "function" then return nil end
    -- The name first, then the rank's ID, as the melee range cue asks (Hammer.lua).
    local name = S.Name(key)
    if name then
        local ok, v = pcall(api, name, "target")
        if ok and Plain(v) then
            if v == true or v == 1 then return true end
            if v == false or v == 0 then return false end
        end
    end
    local id = S.Rank(key)
    if id then
        local ok, v = pcall(api, id, "target")
        if ok and Plain(v) then
            if v == true or v == 1 then return true end
            if v == false or v == 0 then return false end
        end
    end
    return nil
end

-- The target stands out of the spell's own range, told in so many words: unread or without a target it does not.
function S.Far(key) return S.InRange(key) == false end

-- Zero is an instant (including a proc). An unread duration is not.
function S.CastSeconds(key)
    local get = key and C_Spell and C_Spell.GetSpellInfo
    if type(get) == "function" then
        local id = S.Rank(key)
        if id then
            local read, info = pcall(get, id)
            if read and Plain(info) and type(info) == "table" then
                local ms = info.castTime
                if Plain(ms) and type(ms) == "number" and ms >= 0 then return ms / 1000 end
            end
        end
    end
end

-- A follow-up cannot finish before both the current cast and the next spell
-- have completed. Read the player's own times only, including any pushback.
do
    local function Remaining(get, now)
        if type(get) ~= "function" then return end
        local ok, _, _, _, start, finish = pcall(get, "player")
        if not (ok and Plain(start) and Plain(finish) and type(start) == "number" and type(finish) == "number") then return end
        if start <= now * 1000 and finish > now * 1000 then return finish / 1000 - now end
    end
    function S.CastRemaining(now)
        now = now or ns.Now()
        return Remaining(_G.UnitCastingInfo, now) or Remaining(_G.UnitChannelInfo, now) or 0
    end
end

-- Only a confirmed run takes a cast out of the way. Channels that need the
-- player to stand still ask without a key (their cast time is zero).
function S.Moving(key)
    local moving = _G.IsPlayerMoving
    if type(moving) ~= "function" then return false end
    local ok, value = pcall(moving)
    return ok and Plain(value) and value == true and (not key or S.CastSeconds(key) ~= 0)
end

-- The game leaves out the figure of a single stack; this formatter keeps it.
local keepOne
function S.KeepOne()
    if keepOne then return keepOne end
    local su = _G.C_StringUtil
    if not (su and type(su.CreateNumericRuleFormatter) == "function") then return nil end
    local ok, fmt = pcall(su.CreateNumericRuleFormatter)
    if ok and fmt and pcall(fmt.SetBreakpoints, fmt, { { threshold = 0, format = "" }, { threshold = 1, format = "%d" } }) then keepOne = fmt end
    return keepOne
end

-- Ready and readably castable now: every recommendation of a tile, a plate or a card asks this (else the gold advice
-- stands for spells without the mana or rage for them). Consistent across every class.
function S.Castable(key)
    local id = S.Rank(key)
    if not id then return false end
    return S.Ready(key, nil, id) == "ready" and UsableById(id) == true
end

-- Event-cached shapeshift form spell ID (0 = humanoid/no form, nil = unread).
-- Invalidated on UPDATE_SHAPESHIFT_FORM, PLAYER_ENTERING_WORLD, SPELLS_CHANGED and API ref swaps.
function S.Form()
    local fFn, iFn = _G.GetShapeshiftForm, _G.GetShapeshiftFormInfo
    if type(fFn) ~= "function" then return nil end
    local fc = S._form
    if fc.valid and fc.fApi == fFn and fc.iApi == iFn and S.registered.UPDATE_SHAPESHIFT_FORM then
        return fc.val
    end
    local ok, idx = pcall(fFn)
    if not (ok and Plain(idx) and type(idx) == "number") then return nil end
    local val
    if idx == 0 then
        val = 0
    elseif type(iFn) == "function" then
        local okI, _, _, _, spellID = pcall(iFn, idx)
        if okI and Plain(spellID) and type(spellID) == "number" then val = spellID end
    end
    if val ~= nil then
        fc.valid, fc.val, fc.fApi, fc.iApi = true, val, fFn, iFn
    else
        fc.valid = false
    end
    return val
end

-- A shield in the off hand: true, false, or nil where it cannot be read (GetInventoryItemID 17 and its equip
-- location, as Events.lua reads the hands). Holy Shield and Shield Block want one.
function S.ShieldOn()
    local inventory = _G.GetInventoryItemID
    if type(inventory) ~= "function" then return nil end
    local ok, id = pcall(inventory, "player", 17)
    if not (ok and Plain(id)) then return nil end
    if id == nil or id == 0 then return false end
    local item = _G.C_Item
    local fn = item and item.GetItemInfoInstant
    if type(fn) ~= "function" then return nil end
    if S._shieldApi ~= fn then S._shieldApi, S._shieldLoc = fn, {} end
    local cached = S._shieldLoc[id]
    if cached ~= nil then return cached end
    local got, _, _, _, loc = pcall(fn, id)
    if got and Plain(loc) and type(loc) == "string" and loc ~= "" then
        local isShield = loc == "INVTYPE_SHIELD"
        S._shieldLoc[id] = isShield
        return isShield
    end
    return nil
end

-- The talent's name for "Needs <Talent>": the client's, else the English one.
function S.TalentName(key)
    local t = S.TALENTS[key]
    if not t then return key end
    return SpellName(t[1]) or t[2]
end

local function Locked()
    local ok, locked = pcall(InCombatLockdown)
    return not ok or not Plain(locked) or locked == true
end
S.Locked = Locked

-- Whether the player is inside a dungeon ("party") or raid ("raid") instance. Fail-closed on secret/missing API.
function S.InGroupInstance()
    local fn = _G.IsInInstance
    if type(fn) ~= "function" then return false, "none" end
    local ok, inside, kind = pcall(fn)
    if ok and Plain(inside) and (inside == true or inside == 1) and Plain(kind) and type(kind) == "string" then
        return (kind == "party" or kind == "raid"), kind
    end
    return false, "none"
end

-- Duels and PvP flags can change without PLAYER_TARGET_CHANGED. Cache
-- the instance and target kind, but check a world player's hostility live.
local function PlayerHostility(attack)
    local ok, hostile = pcall(attack, "player", "target")
    if ok and Plain(hostile) and hostile == true then return true, "target" end
    return false, "none"
end

-- Whether the player is in PvP: battleground ("pvp") or arena ("arena") instance, or targeting a hostile player
-- outside PvE dungeons/raids. Fail-closed on secret/missing APIs; never triggers inside party/raid instances.
function S.InPvP()
    local fn, uE, uP, uA = _G.IsInInstance, _G.UnitExists, _G.UnitIsPlayer, _G.UnitCanAttack
    local pc = S._pvp
    if pc.valid and pc.fn == fn and pc.uE == uE and pc.uP == uP and pc.uA == uA
        and S.registered.PLAYER_TARGET_CHANGED then
        if pc.worldPlayer then return PlayerHostility(uA) end
        return pc.val, pc.kind
    end
    local val, kind = false, "none"
    local decided = false
    if type(fn) == "function" then
        local ok, inside, k = pcall(fn)
        if ok and Plain(inside) and (inside == true or inside == 1) and Plain(k) and type(k) == "string" then
            if k == "pvp" or k == "arena" then val, kind, decided = true, k, true
            elseif k == "party" or k == "raid" then val, kind, decided = false, k, true end
        end
    end
    pc.worldPlayer = false
    if not decided then
        local okE, exists = pcall(uE, "target")
        if okE and Plain(exists) and exists == true then
            local okP, isPlayer = pcall(uP, "target")
            pc.worldPlayer = okP and Plain(isPlayer) and isPlayer == true
        end
    end
    pc.valid, pc.val, pc.kind, pc.fn, pc.uE, pc.uP, pc.uA = true, val, kind, fn, uE, uP, uA
    if pc.worldPlayer then return PlayerHostility(uA) end
    return val, kind
end

-- Suppress preparation warnings only for a confirmed death or ghost. Riding never
-- changes which buffs or equipment are required for the next pull.
function S.PlayerDead()
    local dFn = _G.UnitIsDeadOrGhost
    if type(dFn) == "function" then
        local okD, d = pcall(dFn, "player")
        if okD and Plain(d) and d == true then return true end
    end
    return false
end

-- Hunter pull openers (unlike warnings) still require being on foot. Their update
-- driver can be asleep if a portal strips the mount without sending a mount event.
local function WaitingForDismount()
    if S.class ~= "HUNTER" or type(_G.IsMounted) ~= "function" then return false end
    local ok, mounted = pcall(_G.IsMounted)
    return ok and Plain(mounted) and mounted == true
end

local function NeedsOOCWatch()
    return S.InGroupInstance() == true and (S.PlayerDead() or WaitingForDismount())
end

local oocSyncTok = 0
local oocZonePending = false
local oocWatchTok = 0
local oocWatchPending = false
local ScheduleOOCWatch

-- S.Active with the class read once for a whole event or registration pass (else SPELL_UPDATE_COOLDOWN and
-- RegisterWanted would ask UnitClass once per listening module). class false: unread.
local function ActiveFor(m, class)
    if not m.classes then return true end
    return class ~= false and m.classes[class] == true
end

local function ClassNow()
    if S.inCombat and S.class then return S.class end
    return ns.PlayerClass() or S.class or false
end
S._ActiveFor = ActiveFor
S._ClassNow = ClassNow

-- Native aura buttons play their own entrance animations, bypassing UI.Arrive.
-- Track only the groups we hand over. Never query an aura's visibility, alpha
-- or animation progress, and never clear someone else's display elements.
local auraMotion = setmetatable({}, { __mode = "k" })
local function MotionGroup(button, group, bound, on)
    if not group or bound == on then return bound end
    local change = button[on and "AddAuraShownAnimation" or "RemoveAuraShownAnimation"]
    if change and pcall(change, button, group) then return on end
    return bound
end
local function ApplyMotion(button, rec, on)
    rec.popOn = MotionGroup(button, rec.pop, rec.popOn, on)
    rec.pulseOn = MotionGroup(button, rec.pulse, rec.pulseOn, on)
    if rec.report then
        local ok = rec.popOn == on and (not rec.pulse or rec.pulseOn == on)
        if not ok then rec.report[rec.key] = false
        elseif on then rec.report[rec.key] = true
        else rec.report[rec.key] = nil end
    end
end

function S.BindAuraMotion(button, face, report, key)
    local edge = rawget(face, "hpEdgePulse")
    local rec = { pop = rawget(face, "hpPop"), pulse = edge and rawget(edge, "hpPulse"),
        popOn = false, pulseOn = false, report = report, key = key }
    auraMotion[button] = rec
    if ns.db and ns.db.softMotion ~= false and not S.inCombat and not S.AurasClosed() then
        ApplyMotion(button, rec, true)
    end
end

local function SyncAuraMotion(retry)
    if not ns.db then return end
    local on = ns.db.softMotion ~= false
    for button, rec in pairs(auraMotion) do
        if rec.popOn ~= on or (rec.pulse and rec.pulseOn ~= on) then
            if S.inCombat or S.AurasClosed() then
                if retry then S.ScheduleOOCSync("motion", 0.5) end
                return
            end
            ApplyMotion(button, rec, on)
        end
    end
end

local function DispatchOOCSync(reason)
    if S.inCombat then return end
    SyncAuraMotion(false)
    local class = ClassNow()
    for i = 1, #S.modules do
        local m = S.modules[i]
        if m.OnOOCSync and ActiveFor(m, class) then
            local ok, err = pcall(m.OnOOCSync, m, reason)
            if not ok then Fail(m, err) end
        end
    end
    if ns.sealClass and ns.ReadBuffs then pcall(ns.ReadBuffs) end
    if ns.sealClass and ns.Twist and ns.Twist.SyncBlessingOOC then pcall(ns.Twist.SyncBlessingOOC) end
    if NeedsOOCWatch() then
        ScheduleOOCWatch()
    else
        oocWatchTok = oocWatchTok + 1
        oocWatchPending = false
    end
end
S.DispatchOOCSync = DispatchOOCSync

-- A missed resurrection or hunter dismount must still wake the relevant modules.
ScheduleOOCWatch = function()
    if S.inCombat or oocWatchPending or type(ns.After) ~= "function" then return end
    if not NeedsOOCWatch() then return end
    oocWatchPending = true
    oocWatchTok = oocWatchTok + 1
    local tok = oocWatchTok
    ns.After(1.0, function()
        if tok ~= oocWatchTok then return end
        oocWatchPending = false
        if S.inCombat then return end
        if NeedsOOCWatch() then
            ScheduleOOCWatch()
            return
        end
        DispatchOOCSync("oocWatch")
    end)
end

-- A coalesced OOC pass after zone, loading screen or mount events catches delayed IsInInstance()
-- and delayed C_UnitAuras readability without polling in combat.
function S.ScheduleOOCSync(reason, delay)
    if S.inCombat or type(ns.After) ~= "function" then return end
    oocSyncTok = oocSyncTok + 1
    local tok = oocSyncTok
    local first = tonumber(delay) or 0.5
    if first >= 0.4 then oocZonePending = true end
    ns.After(first, function()
        if tok ~= oocSyncTok or S.inCombat then return end
        DispatchOOCSync(reason or "settle1")
        if tok ~= oocSyncTok or S.inCombat then return end
        -- Preserve a pending zone/loading follow-up even if a shorter 0.25s mount/state event fired in between.
        if oocZonePending and (S.InGroupInstance() ~= true or S.PlayerDead() or WaitingForDismount() or S.AurasClosed()) then
            ns.After(1.0, function()
                if tok ~= oocSyncTok or S.inCombat then return end
                oocZonePending = false
                DispatchOOCSync("settle2")
            end)
        else
            oocZonePending = false
        end
    end)
end

local KNOWN_KEYS = {}
local watches = {}
local lastRefreshClass

S.KNOWN_KEYS = KNOWN_KEYS
S.WATCHES = watches
-- A newly created config can already list the nodes with rank zero while
-- the game is still filling it. Only a definite false warrants another look.
local function ConfigLoading()
    local check = _G.C_ClassTalents and _G.C_ClassTalents.IsConfigPopulated
    if not (check and ns.ActiveTalentConfigID) then return false end
    local id = ns.ActiveTalentConfigID()
    if not id then return false end
    local ok, ready = pcall(check, id)
    return ok and Plain(ready) and ready == false
end
-- Talents and known spells, out of combat only. In a fight it is remembered and done
-- as the fight ends.
function S.Refresh()
    -- The spellbook may have changed: the ranks are looked up anew, in a fight too (a plain lookup, nothing registered).
    S.ForgetRanks()
    ns.ForgetKnown()
    S.profileGen = S.profileGen + 1
    S._evDirty = true
    S._form.valid = false
    if S._bumpCdSnap then S._bumpCdSnap() end
    if Locked() then S.refreshPending = true; return false end
    S.refreshPending = false
    local newClass = ns.PlayerClass()
    local treeRead, bookRead, scan = false, false, {}
    if type(ns.TalentKnown) == "function" then
        -- Another class's talent is not learned: its tree is not searched (at login and on every
        -- spellbook change).
        local owner = S.TALENT_CLASS or {}
        for key, t in pairs(S.TALENTS) do
            if newClass and owner[key] and owner[key] ~= newClass then
                S.talent[key], talentRank[key] = false, nil
            else
                local ok, known, rank = pcall(ns.TalentKnown, t[1], t[2], true, scan)
                if ok and (known == true or known == false) then S.talent[key] = known else S.talent[key] = nil end
                if owner[key] == newClass and S.talent[key] ~= nil then treeRead = true end
                talentRank[key] = ok and known == true and type(rank) == "number" and rank or nil
            end
        end
    end
    local spellClass = S.SPELL_CLASS or {}
    for key in pairs(KNOWN_KEYS) do
        local owner = spellClass[key]
        if newClass and owner and owner ~= newClass then
            S.known[key] = false
        else
            local answer, answered = nil, false
            for _, id in ipairs(S.RANKS[key]) do
                local ok, known = pcall(ns.PlayerKnows, id)
                if ok and known == true then answer = true; break end
                if ok and known == false then answered = true end
            end
            if answer == nil and answered then answer = false end
            S.known[key] = answer
            if owner == newClass and answer == true then bookRead = true end
        end
    end
    if lastRefreshClass and newClass and lastRefreshClass ~= newClass then
        for _, w in pairs(watches) do w.castAt, w.castDur, w.castPending, w.cd = nil, nil, nil, nil end
    end
    if newClass then lastRefreshClass = newClass end
    S.class = newClass
    S.profileMissing = not newClass and "class" or ConfigLoading() and "config" or not treeRead and "tree"
        or not bookRead and "book" or nil
    S.refreshedAt = ns.Now()
    -- A dual-spec change can finish after the initial talent event. Let
    -- RetShock and Twist pick the same profile before creating native frames.
    if newClass == "PALADIN" and ns.sealClass and ns.ReadWrath and S.talent.unsealedWrath ~= ns.wrathKnown then
        ns.ReadWrath(scan)
    end
    SyncAuraMotion(true)
    -- The warnings' anchor made and placed out of combat, where a feature of the class has warnings.
    local hints = S.anchors.specHint
    if hints and hints.enabled and hints.enabled() then S.AnchorFrame(hints) end
    -- What the features want of the events (the player's own lines above all) follows the talents just
    -- read: listened to anew, out of combat as here (else a warrior with Windfury's cards off has no lines for the
    -- taunt until a setting changes).
    -- The features first (what they read of gear and talents decides whether they want lines), then the
    -- events (the other way round, a feature's first read would come after the events are applied).
    local activeClass = newClass or false
    for i = 1, #S.modules do
        local m = S.modules[i]
        if m.OnProfile and ActiveFor(m, activeClass) then
            local ok, err = pcall(m.OnProfile, m)
            if not ok then Fail(m, err); S.profileMissing = "build" end
        end
    end
    -- A player's own places taken over before anything is drawn at the main place (S.AdoptMain).
    if newClass and ns.db then pcall(S.AdoptMain, newClass) end
    -- Retribution Twist tile "auto" depends on Holy Shield / Infusion of Light / Light's Vigil:
    -- re-apply out of combat whenever talents refresh so respecs toggle the tile without /reload.
    if ns.sealClass and ns.db then
        if ns.Twist and ns.Twist.Apply then pcall(ns.Twist.Apply) end
        if ns.Hammer and ns.Hammer.Update then pcall(ns.Hammer.Update) end
        if ns.MeleeRange and ns.MeleeRange.Place then pcall(ns.MeleeRange.Place) end
    end
    -- The class's main tiles anew: which of them stand decides which stands under which (S.MainDrop).
    if newClass and ns.db then pcall(S.PlaceMains, newClass) end
    if ns.ApplyEvents and ns.db then pcall(ns.ApplyEvents, scan) end
    -- A respec can add or remove the last need for the player's own log
    -- lines. Refresh the prompt before the next pull, leaving the filter alone.
    if ns.db and ns.RefreshLogHint then ns.RefreshLogHint() end
    if S.RegisterWanted then S.RegisterWanted() end
    -- A respec while unlocked: the new spec's movers and samples at once, the old one's gone.
    if ns.unlocked == true and ns.db then
        if ns.sealClass and ns.Twist and ns.Twist.SetUnlocked then pcall(ns.Twist.SetUnlocked, true) end
        pcall(S.SetUnlocked, true)
        if ns.RetShock and ns.RetShock.SetUnlocked then pcall(ns.RetShock.SetUnlocked, true) end
        if ns.Mage and ns.Mage.SetUnlocked then pcall(ns.Mage.SetUnlocked, true) end
        if ns.MeleeRange and ns.MeleeRange.SetUnlocked then pcall(ns.MeleeRange.SetUnlocked, true) end
        if ns.Hammer and ns.Hammer.SetUnlocked then pcall(ns.Hammer.SetUnlocked, true) end
        ns.UI.Unlock.SyncSides()
    end
    if ns.OptionsChanged then pcall(ns.OptionsChanged) end
    return true
end

-- A feature's own read changed what it wants (gear, Extra.lua): the events again, out of combat or as it ends.
function S.Wants()
    if Locked() then ns.eventsPending = true; return end
    if ns.ApplyEvents and ns.db then pcall(ns.ApplyEvents) end
end

-- A setting changed in the window (Options.lua, Bind and Reset): the anchors take the size and places at once,
-- and every feature of the player's class reads its settings anew (builds what a switch now wants), out of
-- combat; in a fight as it ends (no switch or size waits for a reload).
function S.OnOption(key)
    S.profileGen = S.profileGen + 1
    S._evDirty = true
    -- The addon's parent frames alone may change alpha during lockdown. Keep each module's intended
    -- visibility so switching back never reveals a tile it already dismissed.
    for _, a in pairs(S.anchors) do
        if a.frame and a.routine then
            local owned = S.UnifiedCardOwns and S.UnifiedCardOwns(a.key)
            a.frame:SetAlpha((ns.ClassDisplaysOn() and not owned) and a.frame.hcRoutineAlpha or 0)
        end
    end
    if ns.db and ns.db.combatWarnings == false and S.ClearLiveHints then S.ClearLiveHints() end
    if Locked() then
        S.refreshPending = true
        for _, a in pairs(S.anchors) do a.pending = true end
        local class = ClassNow()
        if S.RebuildActiveEvents then S.RebuildActiveEvents(class) end
        for i = 1, #S.modules do
            local m = S.modules[i]
            if m.OnOptionCombat and ActiveFor(m, class) then
                local ok, err = pcall(m.OnOptionCombat, m, key)
                if not ok then Fail(m, err) end
            end
        end
        return
    end
    SyncAuraMotion(true)
    for _, a in pairs(S.anchors) do S.PlaceAnchor(a) end
    local class = ns.PlayerClass() or S.class or false
    if class then S.class = class end
    for i = 1, #S.modules do
        local m = S.modules[i]
        -- A single edit can be cheaper than a full profile read. Resets
        -- and changes that affect several settings still take the full path.
        local apply = key and m.OnOption or m.OnProfile
        if apply and ActiveFor(m, class) then
            local ok, err = pcall(apply, m, key)
            if not ok then Fail(m, err) end
        end
    end
    -- A Holy or Protection option can move the common cues to or from the fallback handle.
    if S.class and ns.db then pcall(S.PlaceMains, S.class) end
    if ns.sealClass and ns.Twist and ns.Twist.ApplySeal then pcall(ns.Twist.ApplySeal) end
    if ns.sealClass and ns.Twist and ns.Twist.ApplyTauntGuard then pcall(ns.Twist.ApplyTauntGuard) end
    if ns.unlocked then
        if ns.sealClass and ns.Twist and ns.Twist.SetUnlocked then ns.Twist.SetUnlocked(true) end
        S.SetUnlocked(true)
        if ns.RetShock and ns.RetShock.SetUnlocked then pcall(ns.RetShock.SetUnlocked, true) end
        if ns.Mage and ns.Mage.SetUnlocked then pcall(ns.Mage.SetUnlocked, true) end
        if ns.sealClass and ns.Hammer and ns.Hammer.SetUnlocked then pcall(ns.Hammer.SetUnlocked, true) end
        ns.UI.Unlock.SyncSides()
        pcall(ns.UI.LayMoverTabs)
    end
    if ns.Hammer and ns.Hammer.Update then pcall(ns.Hammer.Update) end
    if S.RegisterWanted then S.RegisterWanted() end
    if S.RelinkWarnStack then pcall(S.RelinkWarnStack) end
end

-- Shown or not, for a frame of the addon's that holds a container of the game's (aura containers register
-- their events as they show and hide, Blizzard_AuraContainer.lua:71-79): out of a fight shown and its alpha
-- set; in a fight only its alpha. A frame hidden out of a fight that is wanted in one
-- stays hidden until the fight ends; callers keep such frames shown out of combat (alpha 0).
function S.Visible(frame, on)
    if not frame then return end
    if on and frame.Show then
        local needShow = true
        local isShown = frame.IsShown
        if isShown then
            local s = isShown(frame)
            -- Children of Blizzard's native AuraContainer buttons can return a secret boolean from IsShown().
            -- Never perform a boolean test on a secret value, and avoid calling Show() on protected aura children.
            if not Plain(s) or s == true then needShow = false end
        end
        if needShow and not Locked() then pcall(frame.Show, frame) end
    end
    local a = on and 1 or 0
    if rawget(frame, "hcRoutineAlpha") then
        frame.hcRoutineAlpha = a
        if not ns.ClassDisplaysOn() or (frame.hcAnchorKey and S.UnifiedCardOwns and S.UnifiedCardOwns(frame.hcAnchorKey)) then
            a = 0
        end
    end
    local getAlpha = frame.GetAlpha
    local cur
    if getAlpha then cur = getAlpha(frame) end
    if not (Plain(cur) and cur == a) and frame.SetAlpha then pcall(frame.SetAlpha, frame, a) end
end

-- Blizzard's aura containers, loaded where nothing else has (a warrior, druid or hunter has no twist tile to load
-- them): true, or false and why. Out of combat only, as everything that builds them.
function S.EnsureAuraContainer()
    local addons = _G.C_AddOns
    if not (addons and addons.LoadAddOn and addons.IsAddOnLoaded) then return false, "no C_AddOns" end
    local ok, loaded = pcall(addons.IsAddOnLoaded, "Blizzard_AuraContainer")
    if ok and loaded then return true end
    if Locked() then return false, "in a fight" end
    local okL, done, reason = pcall(addons.LoadAddOn, "Blizzard_AuraContainer")
    if okL and done then return true end
    return false, "Blizzard_AuraContainer: " .. tostring(okL and reason or done)
end

-- Whether native AuraContainer mutations must currently be deferred (combat lockdown, active combat addon restriction,
-- or secret auras out of combat).
function S.AurasClosed()
    if Locked() then return true end
    local actions = _G.C_RestrictedActions
    if actions and actions.IsAddOnRestrictionActive and Enum and Enum.AddOnRestrictionType then
        local ok, active = pcall(actions.IsAddOnRestrictionActive, Enum.AddOnRestrictionType.Combat)
        if not ok or not Plain(active) or active == true then return true end
    end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, secret = pcall(C_Secrets.ShouldAurasBeSecret)
        return not ok or not Plain(secret) or secret ~= false
    end
    return false
end

-- A native aura field whose building was refused (auras still closed behind a loading screen) is built anew, out of a
-- fight and a few times only. state: the field's own table; build: builds it once more. Without this one refusal left
-- the field dark until the next /reload.
S.AURA_TRIES = 6
function S.RetryAura(state, build)
    if state.auraWait or (state.auraTries or 0) >= S.AURA_TRIES or type(ns.After) ~= "function" then return false end
    state.auraWait = true
    ns.After((state.auraTries or 0) < 3 and 1 or 5, function()
        state.auraWait = nil
        -- Still closed: waits on without using up a try.
        if S.AurasClosed() then S.RetryAura(state, build) return end
        state.auraTries = (state.auraTries or 0) + 1
        build()
    end)
    return true
end

-- The same for a tile's field: t[field .. "Built"] and t[field .. "Failed"] tell how its building went.
function S.RetryField(t, field, build)
    local all = t.auraRetry or {}
    t.auraRetry = all
    all[field] = all[field] or {}
    return S.RetryAura(all[field], function()
        if t[field .. "Built"] or not t[field .. "Failed"] then return end
        t[field .. "Failed"] = nil
        build()
    end)
end

-- A frame of the addon's that may be moved now: any out of a fight; in one only where the client plainly says
-- it is not protected (one holding the game's container may be).
function S.Movable(f)
    if not Locked() then return true end
    local ok, protected = pcall(f.IsProtected, f)
    return ok and Plain(protected) and protected == false
end

-- Spells whose known state a module asks for (S.Knows).
function S.WatchKnown(...)
    for i = 1, select("#", ...) do KNOWN_KEYS[select(i, ...)] = true end
end

-- ---------------------------------------------------------------------------------------------
-- Texts: { KEY = { english, german } }. The words on the warnings and plaques stay English in every
-- language, as NO BLESSING does; the window's texts are translated.
-- ---------------------------------------------------------------------------------------------
local german = (GetLocale and GetLocale() == "deDE") or false
function S.Text(list)
    for key, pair in pairs(list) do
        if L[key] == nil then
            local text = german and pair[2] or pair[1]
            L[key] = S.ROW_WORDS and text:gsub("%f[%w]%u+%f[%W]", S.ROW_WORDS) or text
        end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Modules. A module is a table:
--   key       its name, also in /hc check
--   classes   { PALADIN = true, ... } or nil for every class
--   defaults  its settings, added to ns.DEFAULTS as the file loads (before the saved variables do)
--   events    { EVENT = true, ... } it is handed (OnEvent(m, event, ...)); "unit" events are the player's
--   lines     a function: whether it wants the player's own lines in the fight beginning now
--   OnLine(m, now, event, text, identity, spellID)  a typed line of the player's own (Events.lua)
--   OnCombat(m, entering), OnProfile(m) after a read of the talents, Check(m, add) for /hc check,
--   SetUnlocked(m, unlock), Preview(m)
-- ---------------------------------------------------------------------------------------------
local byEvent, byEventActive, byEventActiveClass = {}, {}, nil
local function InvalidateActiveEvents()
    byEventActiveClass = nil
    S._evDirty = true
end

-- Registration is shared. Each class listener may use an event that
-- another module requested. Only the registration pass asks who needs it.
local function CollectListeners(event, list, class, registering)
    local active = class and byEventActive[event]
    if class and not active then active = {}; byEventActive[event] = active end
    local n, needed = 0, false
    for i = 1, #list do
        local m = list[i]
        if ActiveFor(m, class) then
            if active and m.OnEvent then
                n = n + 1
                active[n] = m
            end
            -- A paused module may resume before registration is possible again.
            if registering and (not m.WantsEvent or m.WantsEvent(m, event, class)
                or (m.resumeEvents and m.resumeEvents[event])) then
                needed = true
            end
        end
    end
    if active then
        for i = n + 1, #active do active[i] = nil end
    end
    return needed
end

function S.RebuildActiveEvents(class)
    if not class then InvalidateActiveEvents(); return end
    if not S._evDirty and byEventActiveClass == class then return end
    for event, list in pairs(byEvent) do
        CollectListeners(event, list, class)
    end
    byEventActiveClass = class
    S._evDirty = false
end

local lineModules, lineModulesDirty, lineModulesClass = {}, true, nil
local function RebuildLineModules(class)
    local n = 0
    for i = 1, #S.modules do
        local m = S.modules[i]
        if m.OnLine and m.lines and ActiveFor(m, class) then n = n + 1; lineModules[n] = m end
    end
    for i = n + 1, #lineModules do lineModules[i] = nil end
    lineModulesDirty, lineModulesClass = false, class
end
local function IndexModuleEvents(m)
    if not m.events then return end
    for event in pairs(m.events) do
        local list = byEvent[event]
        if not list then list = {}; byEvent[event] = list end
        list[#list + 1] = m
    end
    InvalidateActiveEvents()
end
function S.Module(m)
    S.modules[#S.modules + 1] = m
    lineModulesDirty = true
    if m.defaults then
        for k, v in pairs(m.defaults) do
            if ns.DEFAULTS[k] == nil then ns.DEFAULTS[k] = v end
        end
    end
    m.recent, m.next = {}, 1
    IndexModuleEvents(m)
    return m
end

-- A module taken out again (the tests' own probes; nothing in the addon removes one).
function S.Remove(m)
    for i = #S.modules, 1, -1 do
        if S.modules[i] == m then table.remove(S.modules, i) end
    end
    lineModulesDirty = true
    for _, list in pairs(byEvent) do
        for i = #list, 1, -1 do
            if list[i] == m then table.remove(list, i) end
        end
    end
    InvalidateActiveEvents()
end

function S.Active(m)
    if not m.classes then return true end
    -- In combat the player's class cannot change; out of combat read live (login/tests).
    local class = (S.inCombat and S.class) and S.class or (ns.PlayerClass() or S.class)
    return class ~= nil and m.classes[class] == true
end
-- Whether a module's tile can be this character's at all. The settings are the account's: another class's can be on as well,
-- and its card in the class guide stays the whole example then.
function S.Stands(m) return ns.ClassDisplaysEnabled() and S.Active(m) end

-- What happened, for /hc check: the last few decisions of a module, each with its reason. No amount,
-- no name, no secret: words the module chose and the time since.
local RECENT = 8
function S.Note(m, what)
    if type(what) ~= "string" then return end
    local slot = m.recent[m.next]
    if slot then
        slot.at = ns.Now()
        slot.what = what:sub(1, 60)
    else
        m.recent[m.next] = { at = ns.Now(), what = what:sub(1, 60) }
    end
    m.next = m.next % RECENT + 1
end

-- The fire totem as both shaman cards follow it. st: the module's own state (fireTotemUntil, fireTotemRecalled).
-- In a fight GetTotemInfo(1) is secret, but GetTotemDuration(1) is nil for an empty place and else an object whose IsZero
-- answers, plain or secret. Out of a fight GetTotemInfo(1) must have time left: a duration of 0 is no totem.
function S.FireTotem(st)
    local PLACE, PER_CALL = _G.FIRE_TOTEM_SLOT or 1, 4
    local CALLS = { [66842] = 1, [66843] = 2, [66844] = 3 }   -- Call of the Elements, of the Ancestors, of the Spirits
    local T, onCall, askDuration = {}, {}, true
    local function Kind(id)
        if S.Is("searingTotem", id) then return "searing" end
        if S.Is("magmaTotem", id) then return "magma" end
        if S.Is("flametongueTotem", id) or S.Is("frostResistanceTotem", id) then return "long" end
    end
    local function Lasts(kind)
        if kind == "searing" then return 55 end
        if kind == "magma" then return S.Has("trialByFire") and 40 or 20 end
        if kind == "long" then return 300 end
    end
    local function Set(untilWhen, recalled) st.fireTotemUntil, st.fireTotemRecalled = untilWhen, recalled end
    -- The fire totem each call sets, read out of a fight: its kind, false where there is none, nil where it could not be read.
    function T.ReadCalls()
        if S.Locked() then return end
        local bar = _G.C_ActionBar
        local okI, index = pcall(bar and bar.GetMultiCastBarIndex)
        onCall = {}
        if not (okI and S.Num(index) and index >= 1) then return end
        local per = S.Num(_G.NUM_ACTIONBAR_BUTTONS) and _G.NUM_ACTIONBAR_BUTTONS or 12
        for page = 1, 3 do
            local ok, kind, id = pcall(_G.GetActionInfo, (index - 1) * per + (page - 1) * PER_CALL + PLACE)
            if ok and Plain(kind) and Plain(id) then
                if kind == nil then onCall[page] = false
                elseif kind == "spell" and S.Num(id) then onCall[page] = Kind(id) or "other" end
            end
        end
    end
    function T.Sync(now)
        local get = _G.GetTotemInfo
        if S.Locked() or type(get) ~= "function" then return end
        local ok, have, _, start, dur = pcall(get, PLACE)
        if not ok or not Plain(have) or type(have) ~= "boolean" then return end
        if have and S.Num(start) and S.Num(dur) and dur > 0 and start + dur > now then Set(start + dur, false)
        else st.fireTotemUntil = nil end
    end
    function T.Up()
        local now, get = ns.Now(), _G.GetTotemDuration
        if askDuration and type(get) == "function" then
            local ok, d = pcall(get, PLACE)
            local object = ok and d ~= nil and Plain(d) and type(d) == "table"
            local okZ, zero = false, nil
            if object and type(d.IsZero) == "function" then okZ, zero = pcall(d.IsZero, d) end
            if not ok or (object and not okZ) then askDuration = false
            elseif d == nil then return false
            elseif okZ and not Plain(zero) then
                return not st.fireTotemRecalled and not (st.fireTotemUntil and now > st.fireTotemUntil + 2)
            elseif okZ and type(zero) == "boolean" then return not zero end
        end
        get = _G.GetTotemInfo
        if type(get) == "function" then
            local ok, have, _, start, dur = pcall(get, PLACE)
            if ok and Plain(have) and type(have) == "boolean" then
                return have and S.Num(start) and S.Num(dur) and dur > 0 and start + dur > now
            end
        end
        return not st.fireTotemRecalled and st.fireTotemUntil ~= nil and st.fireTotemUntil > now
    end
    -- One of the player's casts; true where it set a fire totem or took it back.
    function T.Cast(id, now)
        local page = CALLS[id]
        local kind = page == nil and Kind(id) or page and onCall[page]
        if page and kind == false then return true end
        if page or kind then
            local lasts = Lasts(kind)
            Set(lasts and now + lasts or nil, false)
            return true
        end
        if S.Is("totemicRecall", id) then Set(nil, true); return true end
        return false
    end
    return T
end


-- A module's journal: Say(slot, a, b) notes each change once, not every tick; Unsay() lets a new fight say it all again;
-- Fail(err) counts a fault of its driver.
function S.Journal(m)
    local j, also = { said = {}, errors = 0 }, {}
    function j.Say(slot, a, b)
        if j.said[slot] == a and also[slot] == b then return end
        j.said[slot], also[slot] = a, b
        S.Note(m, slot .. "=" .. tostring(a) .. (b ~= nil and " " .. tostring(b) or ""))
    end
    function j.Unsay()
        for slot in pairs(j.said) do j.said[slot], also[slot] = nil, nil end
    end
    function j.Fail(err)
        j.errors = j.errors + 1
        ns.NoteError(m.key, err)
    end
    return j
end

-- The words the modules' lines in /hc check are made of.
function S.Db() return ns.db or {} end
---@secret-guard v accessible
function S.Num(v) return Plain(v) and type(v) == "number" end
function S.TF(v) return v == true and "T" or v == false and "F" or "?" end
function S.Coord(v) return type(v) == "number" and ("%.0f"):format(v) or "-" end
-- A frame: "-" there is none, "F" hidden or clear, "T" to be seen, "?" the game does not say.
function S.Vis(f)
    if not f then return "-" end
    local okS, shown = pcall(f.IsShown, f)
    local okA, alpha = pcall(f.GetAlpha, f)
    if not (okS and Plain(shown)) then return "?" end
    if shown ~= true then return "F" end
    if okA and S.Num(alpha) then return alpha > 0 and "T" or "F" end
    return "T"
end
-- The same in full: whether a curve of the game's steers it ("native").
function S.Seen(f)
    if not f then return "none" end
    if not f:IsShown() then return "hidden" end
    local get = f.GetAlpha
    local a = type(get) == "function" and get(f) or nil
    if a == nil then return "shown" end
    if not Plain(a) then return "native" end
    return a > 0 and "shown" or "a0"
end
-- What a tile keeps of the game's own (t[key .. "Built"], "Failed", "Pending").
function S.BuiltWord(t, key, why)
    if not t then return "-" end
    if t[key .. "Built"] then return "built" end
    if t[key .. "Failed"] then return "failed:" .. tostring(why):sub(1, 24) end
    return t[key .. "Pending"] and "pending" or "none"
end
-- Where an anchor stands (units from the screen's middle), and its width.
function S.PlaceWord(a)
    local db = S.Db()
    local x, y = db[a.key .. "X"], db[a.key .. "Y"]
    local moved = x ~= ns.DEFAULTS[a.key .. "X"] or y ~= ns.DEFAULTS[a.key .. "Y"]
    return ("%s(%s,%s) w=%s%s"):format(moved and "moved" or "default", tostring(x), tostring(y),
        tostring(a.w), a.pending and " pending" or "")
end
-- Whether a spell can be pressed, or what is in its way.
function S.CastWord(key, noCooldown)
    local known = S.Knows(key)
    if known ~= true then return known == false and "unknown" or "known?" end
    local ready = not noCooldown and S.Ready(key) or nil
    if ready == "cooling" then return "cd" end
    local usable, noPower = S.Usable(key)
    if usable == false then return noPower and "nopower" or "unusable" end
    if S.InRange(key) == false then return "range" end
    if usable == nil then return "usable?" end
    return (noCooldown or ready == "ready") and "ready" or "cd?"
end
-- The settings that are not as delivered: of a list of keys, or of a module's own defaults.
function S.OptsLine(add, keys)
    local list = {}
    for k, v in pairs(keys) do list[#list + 1] = type(k) == "number" and v or k end
    if #keys == 0 then table.sort(list) end
    local any = false
    for _, key in ipairs(list) do
        local v = S.Db()[key]
        if v ~= nil and v ~= ns.DEFAULTS[key] then
            any = true
            add("opt:" .. key .. "=" .. (type(v) == "number" and ("%.2f"):format(v) or ns.SafeSoundCheck(v):sub(1, 12)))
        end
    end
    if not any then add("opts=default") end
end

-- A probe: what this client showed of a signal, as far as it can tell at
-- runtime. result: "ok", "no", "?" with a short reason.
function S.Probe(n, result, why)
    local p = S.probes[n]
    if not p then
        p = {}
        S.probes[n] = p
    end
    p.result, p.why, p.at = result, why, ns.Now()
end

-- ---------------------------------------------------------------------------------------------
-- Events: one frame, registered out of combat only; each event on its own (an event this client does
-- not have must not take the others with it), tried again where refused.
-- ---------------------------------------------------------------------------------------------
local frame = CreateFrame("Frame", "HIVECombatSpecs")
local wanted = {}
local BOOT = { "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }
S.registered = {}

do
    local UNIT_EVENTS = { UNIT_SPELLCAST_SUCCEEDED = "player", UNIT_SPELLCAST_START = "player", UNIT_SPELLCAST_SENT = "player",
        UNIT_SPELLCAST_STOP = "player", UNIT_SPELLCAST_INTERRUPTED = "player", UNIT_SPELLCAST_FAILED = "player",
        UNIT_SPELLCAST_CHANNEL_START = "player", UNIT_SPELLCAST_CHANNEL_STOP = "player",
        UNIT_SPELLCAST_CHANNEL_UPDATE = "player", UNIT_HEALTH = "player",
        UNIT_COMBAT = "player", UNIT_AURA = "player", UNIT_PET = "player", UNIT_POWER_FREQUENT = "player",
        UNIT_INVENTORY_CHANGED = "player" }

    local function IsRegistered(event)
        local ok, v = pcall(frame.IsEventRegistered, frame, event)
        return ok and Plain(v) and v == true
    end

    local BOOT_SET = {}
    for _, event in ipairs(BOOT) do BOOT_SET[event] = true end
    local tries = {}
    local REGISTER_TRIES = 8

    local function EnsureRegistered(event)
        if IsRegistered(event) then return true end
        local count = tries[event] or 0
        if count >= REGISTER_TRIES then return false end
        tries[event] = count + 1
        local unit = UNIT_EVENTS[event]
        if unit then pcall(frame.RegisterUnitEvent, frame, event, unit)
        else pcall(frame.RegisterEvent, frame, event) end
        return IsRegistered(event)
    end

    function S.RegisterWanted()
        if not ns.Specs then return false end
        if Locked() then S.registerPending = true; return false end
        S.registerPending = false
        local class = ns.PlayerClass() or false
        S._evDirty = true
        local prevPassClass = ns._passClass
        ns._passClass = class or nil
        local all, retry = true, false
        for event in pairs(wanted) do
            -- Talent and gear events with no module listeners are shared by all classes.
            local list = byEvent[event]
            if not list or CollectListeners(event, list, class, true) or #list == 0 then
                if not S.registered[event] then
                    S.registered[event] = EnsureRegistered(event)
                    if not S.registered[event] then
                        all = false
                        if tries[event] < REGISTER_TRIES then retry = true end
                    end
                end
            elseif not BOOT_SET[event] and (S.registered[event] ~= nil or IsRegistered(event)) then
                pcall(frame.UnregisterEvent, frame, event)
                S.registered[event] = nil
                tries[event] = nil
            end
        end
        ns._passClass = prevPassClass
        if class then
            for event, list in pairs(byEvent) do
                if not wanted[event] then CollectListeners(event, list, class) end
            end
            byEventActiveClass = class
            S._evDirty = false
        else
            byEventActiveClass = nil
        end
        if retry and not S.retryTimer then
            S.retryTimer = true
            ns.After(1, function() S.retryTimer = false; S.RegisterWanted() end)
        end
        return all
    end
end

function S.SyncClassEvents(class)
    if byEventActiveClass == nil or Locked() then return end
    class = class or ns.PlayerClass() or false
    if class ~= byEventActiveClass then S.RegisterWanted() end
end

-- Whether every event a module needs is heard; else the missing one, for its silence and /hc check.
function S.Hears(m)
    local class = ClassNow()
    for event in pairs(m.events or {}) do
        if (not m.WantsEvent or m.WantsEvent(m, event, class)) and not S.registered[event] then
            return false, event
        end
    end
    return true
end

S.inCombat = false

-- Which event is being handed out now (S.CooldownEvent: one event, read once however many modules pass it on).
local serial, dispatching = 0, nil
function S.WithSnap(fn, ...)
    if dispatching ~= nil then return fn(...) end
    serial = serial + 1
    dispatching = serial
    local ok, r1, r2 = pcall(fn, ...)
    dispatching = nil
    if not ok then error(r1, 0) end
    return r1, r2
end
local function Dispatch(event, ...)
    if not ns.Specs then return end
    local list = byEvent[event]
    if not list then return end
    local class = ClassNow()
    local useActive = class == byEventActiveClass and not S._evDirty and byEventActive[event]
    local iter = useActive or list
    local n = #iter
    if n == 0 then return end
    local outer = dispatching
    serial = serial + 1
    dispatching = serial
    for i = 1, n do
        local m = iter[i]
        if m.OnEvent and (useActive or (m.events and m.events[event] and ActiveFor(m, class))) then
            local ok, err = pcall(m.OnEvent, m, event, ...)
            if not ok then
                ns.lastError = ns.ErrorText(err)
                Fail(m, err)
            end
        end
    end
    dispatching = outer
end

-- The config may still be staged, or the spellbook empty, when the last
-- login/spec event arrives. Re-read only an incomplete profile. A switch
-- also gets one read after the old, still populated config has gone away.
local function ProfileChanged()
    local missing = S.profileMissing
    if not missing then return false end
    local class = ns.PlayerClass()
    if not class then return false end
    if missing == "build" or missing == "class" then return true end
    if missing == "config" then return not ConfigLoading() end
    -- Probing an empty book or tree must not reinitialise timers, apply
    -- saved settings or switch a consumable set until data really arrived.
    if missing == "tree" and ns.TalentKnown then
        local scan = {}
        for key, t in pairs(S.TALENTS) do
            if S.TALENT_CLASS[key] == class then
                local ok, known = pcall(ns.TalentKnown, t[1], t[2], true, scan)
                if ok and (known == true or known == false) then return true end
            end
        end
    elseif missing == "book" then
        local spellClass = S.SPELL_CLASS or {}
        for key in pairs(KNOWN_KEYS) do
            if spellClass[key] == class then
                for _, id in ipairs(S.RANKS[key]) do
                    local ok, known = pcall(ns.PlayerKnows, id)
                    if ok and known == true then return true end
                end
            end
        end
    end
    return false
end

local function SettleProfile(force, attempt)
    local token = (S._specSettleTok or 0) + 1
    S._specSettleTok = token
    S.profileWaiting = nil
    if not (force or S.profileMissing) or not ns.After then return end
    if S.inCombat or Locked() then S.refreshPending = true; return end
    attempt = attempt or 1
    if attempt > 3 then return end
    S.profileWaiting = force and "switch" or "probe"
    ns.After(attempt == 1 and 0.25 or attempt == 2 and 0.75 or 2, function()
        if token ~= S._specSettleTok then return end
        S.profileWaiting = nil
        if S.inCombat or Locked() then S.refreshPending = true; return end
        if force or ProfileChanged() then S.Refresh() end
        SettleProfile(false, attempt + 1)
    end)
end

local function CombatChange(entering, world)
    if not ns.Specs then return end
    -- One transient boundary for a running encounter. Enabling the timer in a
    -- fight can still show its elapsed time without saving disabled fights.
    -- Entering the world mid-fight is not an observed pull. A timestamp
    -- from an earlier zone must never become the next encounter's start.
    S.combatSince = entering and not world and (S.combatSince or ns.Now()) or nil
    S.inCombat = entering
    ns.inCombat = entering
    if entering then
        S.class = ns.PlayerClass() or S.class
        ns.ForgetClass()
        ns.ForgetKnown()
    end
    oocSyncTok = oocSyncTok + 1
    oocZonePending = false
    oocWatchTok = oocWatchTok + 1
    oocWatchPending = false
    S._specSettleTok = (S._specSettleTok or 0) + 1
    if S.profileWaiting then S.profileDeferred, S.profileWaiting = S.profileWaiting, nil end
    if entering then
        if S.HidePreview then S.HidePreview() end
    end
    local class = ClassNow()
    for i = 1, #S.modules do
        local m = S.modules[i]
        if m.OnCombat and ActiveFor(m, class) then
            local ok, err = pcall(m.OnCombat, m, entering)
            if not ok then Fail(m, err) end
        end
    end
    if not entering then
        if S.registerPending then S.RegisterWanted() end
        local deferred = S.profileDeferred
        S.profileDeferred = nil
        if S.refreshPending or deferred == "switch" or (deferred and not Locked() and ProfileChanged()) then
            S.Refresh()
            SettleProfile()
        elseif deferred then
            SettleProfile()
        end
        if S.RestorePendingStrata then S.RestorePendingStrata() end
        for _, a in pairs(S.anchors) do if a.pending then S.PlaceAnchor(a) end end
        if ns.UI.Unlock.docksPending then ns.UI.Unlock.ReflowDocks() end
        if ns.db then ns.UI.WatchScale(S._reflowViewport) end
        if S.warnStack then
            if S.warnStack.pendingPlace and S.PlaceWarnStack then pcall(S.PlaceWarnStack) end
            if S.warnStack.pendingRelink and S.RelinkWarnStack then pcall(S.RelinkWarnStack) end
        end
        if NeedsOOCWatch() then ScheduleOOCWatch() end
    end
end

local REFRESH_EVENTS = { TRAIT_CONFIG_UPDATED = true, TRAIT_CONFIG_CREATED = true, TRAIT_CONFIG_LIST_UPDATED = true,
    PLAYER_TALENT_UPDATE = true, SPELLS_CHANGED = true,
    ACTIVE_COMBAT_CONFIG_CHANGED = true, ACTIVE_TALENT_GROUP_CHANGED = true, PLAYER_EQUIPMENT_CHANGED = true }
local OOC_SETTLE_ZONE = { ZONE_CHANGED_NEW_AREA = true, LOADING_SCREEN_DISABLED = true }
local OOC_SETTLE_FAST = { PLAYER_MOUNT_DISPLAY_CHANGED = true, PLAYER_ALIVE = true, PLAYER_UNGHOST = true, PLAYER_DEAD = true }
frame:SetScript("OnEvent", function(_, event, ...)
    if not ns.db or not ns.Specs then return end
    if event == "UPDATE_SHAPESHIFT_FORM" then S._form.valid = false
    elseif event == "PLAYER_TARGET_CHANGED" or event == "ZONE_CHANGED_NEW_AREA" or event == "LOADING_SCREEN_DISABLED" then
        S._pvp.valid = false
    end
    if event == "PLAYER_ENTERING_WORLD" then
        S._form.valid = false
        S._pvp.valid = false
        if S._bumpCdSnap then S._bumpCdSnap() end
        local okC, combat = pcall(UnitAffectingCombat, "player")
        S.combatSince = nil
        S.inCombat = okC and Plain(combat) and combat == true or false
        ns.inCombat = S.inCombat
        -- Invalidate zone-specific state before the profile can act on it.
        -- This phase runs even when a fight defers the actual profile read.
        for i = 1, #S.modules do
            local m = S.modules[i]
            if m.BeforeWorld and ActiveFor(m, ClassNow()) then
                local ok, err = pcall(m.BeforeWorld, m)
                if not ok then Fail(m, err) end
            end
        end
        S.RegisterWanted()
        S.Refresh()
        for _, a in pairs(S.anchors) do S.PlaceAnchor(a) end
        Dispatch(event, ...)
        if S.inCombat then
            CombatChange(true, true)
        else
            -- After an update a tile may have another size, and another character may have moved what this one's hangs on.
            ns.UI.Unlock.ReflowDocks()
            ns.UI.WatchScale(S._reflowViewport)
            S.ScheduleOOCSync("world", 0.5)
            SettleProfile()
            if NeedsOOCWatch() then ScheduleOOCWatch() end
        end
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then CombatChange(true); Dispatch(event, ...); return end
    if event == "PLAYER_REGEN_ENABLED" then CombatChange(false); Dispatch(event, ...); return end
    if REFRESH_EVENTS[event] then
        -- A talent saved, a spell learned, gear changed: read again, now or as the fight ends.
        if event ~= "PLAYER_EQUIPMENT_CHANGED" and S.Refresh() then
            local switched = event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "ACTIVE_COMBAT_CONFIG_CHANGED"
                or event == "TRAIT_CONFIG_CREATED"
            if switched or (S.profileMissing and not S.profileWaiting) then SettleProfile(switched) end
        end
    end
    Dispatch(event, ...)
    if not S.inCombat then
        if OOC_SETTLE_ZONE[event] then
            S.ScheduleOOCSync(event == "LOADING_SCREEN_DISABLED" and "loading" or "zone", 0.5)
            if NeedsOOCWatch() then ScheduleOOCWatch() end
        elseif OOC_SETTLE_FAST[event] then
            if event ~= "PLAYER_DEAD" then S.ScheduleOOCSync("state", 0.25) end
            if NeedsOOCWatch() then ScheduleOOCWatch() end
        end
    end
end)

-- The frame's start, as every module's (Core.lua, ns.Start): the lifecycle events must go in; every
-- other event is optional and its absence named where it matters.
ns.Start({
    register = function() return ns.Listen(frame, BOOT) end,
    world = function()
        local handler = frame:GetScript("OnEvent")
        if handler then handler(frame, "PLAYER_ENTERING_WORLD") end
    end,
})
for _, event in ipairs(BOOT) do S.registered[event] = true end

-- Called by each module file as it loads: its events join what is registered, out of combat.
function S.Want(list)
    for event in pairs(list) do wanted[event] = true end
    for _, e in ipairs({ "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE", "SPELLS_CHANGED" }) do wanted[e] = true end
    -- Not as the files load: the start keeps the events and order it always had; they go
    -- in at the world's entry (PLAYER_ENTERING_WORLD above), or at once where the settings stand already and no
    -- fight runs, else as the fight ends.
    if not ns.db or not ns.Specs then return end
    if Locked() then S.registerPending = true else S.RegisterWanted() end
end

-- ---------------------------------------------------------------------------------------------
-- The player's own lines (Events.lua). Asked as each fight begins: whether any module wants them now.
-- ---------------------------------------------------------------------------------------------
function S.LinesWanted()
    if not ns.db then return false end
    local cards = ns.ProcCardsOn()
    local class = ClassNow()
    for i = 1, #S.modules do
        local m = S.modules[i]
        if m.lines and (cards or m.linesIndependent) and ActiveFor(m, class) then
            local ok, want = pcall(m.lines, m)
            if ok and want then return true end
        end
    end
    return false
end

-- Whether any active line-reading module renders numeric proc cards (and therefore requires DigitsWhy() == nil).
-- Independent modules (Overpower and miss cards) only read event types, never amounts.
function S.LinesNeedDigits()
    if not ns.ProcCardsOn() then return false end
    local class = ClassNow()
    for i = 1, #S.modules do
        local m = S.modules[i]
        if m.lines and not m.linesIndependent and ActiveFor(m, class) then
            local ok, want = pcall(m.lines, m)
            if ok and want then return true end
        end
    end
    return false
end

-- Whether any active independent module wants own combat-log event types
-- (works even with proc cards off or on non-English clients where amount-font reading is off).
function S.LinesIndependentWanted(group)
    if not ns.db then return false end
    local class = ClassNow()
    for i = 1, #S.modules do
        local m = S.modules[i]
        if m.lines and m.linesIndependent and (not group or m.linesIndependent == group) and ActiveFor(m, class) then
            local ok, want = pcall(m.lines, m)
            if ok and want then return true end
        end
    end
    return false
end

-- A typed own line, in a fight: handed to every module that wants lines. text is the game's wrapped
-- line, kept only to be drawn on a card; identity false: readably not the player's own (never passed).
-- spellID: the line's spell where the line is proved the player's at the target; readable: its spell as the
-- line names it, the target unproved, good only to rule the line out.
function S.OnLine(now, event, text, identity, spellID, readable)
    if identity == false or not event then return end
    local class = ClassNow()
    if lineModulesDirty or class ~= lineModulesClass then RebuildLineModules(class) end
    if #lineModules == 0 then return end
    local cards = ns.ProcCardsOn() and ns.specDigitsOn ~= false
    local misses = ns.MissCardsOn()
    for i = 1, #lineModules do
        local m = lineModules[i]
        if (cards or m.linesIndependent) and (misses or m.linesIndependent ~= "miss") then
            local raw
            if not m.linesIndependent then raw = text end
            local ok, err = pcall(m.OnLine, m, now, event, raw, identity, spellID, readable)
            if not ok then Fail(m, err) end
        end
    end
end

-- Why there are no own lines in this fight (Events.lua sets it as the fight begins), nil when there are.
-- Initialized to "nofight" at table creation above.

-- ---------------------------------------------------------------------------------------------
-- Cards: one more kind beside Windfury's and the seals' (Display.lua, "spec"). payload:
--   title    the caption's word in capitals (English, as the cards' captions are)
--   sub      a short grey text after it
--   color    { r, g, b } of the caption and the edge
--   icon     a texture
--   lines    the player's own lines whose amounts are drawn, each alone ("412 + 287"), never added
--   text     a plain main text where there is no amount ("RESISTED", "+0.9 s")
--   noLog    true where the card says nothing taken from the log, so that it stands without it
--   missCard true for failed interrupts and taunts, independent of proc cards and numeric rendering
-- ---------------------------------------------------------------------------------------------
function S.Card(payload)
    if not ns.CardOn(payload) then return false end
    if payload.lines and #payload.lines > 0 and ns.CaptureLogProof then payload.logProof = ns.CaptureLogProof() end
    ns.Emit("spec", payload)
    -- Whether a card stands now: Display.lua drops one with nothing it can draw (else a sound and "shown" in /hc
    -- check without a card). The addon's own frame, its own shown state.
    local f = payload.frame
    if not (f and f.payload == payload) then return false end
    local ok, shown = pcall(f.IsShown, f)
    return ok and shown == true
end

function S.Sound(key)
    if not ns.db then return end
    if (key == "sndMaelstrom" or key == "sndDeathMark" or key == "sndExtraAttack") and not ns.ProcCardsOn() then return end
    if (key == "sndTankCDExpiring" or key == "sndShieldDown") and not ns.ClassDisplaysOn() then return end
    if key == "sndPull" and ns.db.pullLight == "off" then return end
    if key == "sndPullOpener" and (not ns.db.pullOpener or ns.WarningsOnly()) then return end
    local db = ns.db
    local v = db and db[key]
    if v and v ~= "none" then ns.PlaySoundKey(v) end
end

-- Sounds of the features, on the Sounds page under the class's own section (Options.lua). group: the
-- class's page group ("paladin", "warrior", ...).
function S.SoundRow(row)
    S.sounds[#S.sounds + 1] = row
    if ns.DEFAULTS[row.key] == nil then ns.DEFAULTS[row.key] = "none" end
end

-- Option pages of the features (Options.lua builds them with its own rows). page: { key, group, name,
-- tile, build = function(page, kit) end, sample = function(parent) return frame end, order }.
function S.Page(page)
    S.pages[#S.pages + 1] = page
end

-- Whether the player's class has a tile of a spec feature (module.tile): the Tile look page is then theirs
-- too (Options.lua), and its preview shows the first such page's sample.
function S.HasTiles()
    local class = ClassNow()
    for i = 1, #S.modules do
        local m = S.modules[i]
        if m.tile and ActiveFor(m, class) then return true end
    end
    return false
end
local function SamplePage(key)
    for _, page in ipairs(S.pages) do
        if page.key == key and page.sample then return page end
    end
end
-- The page of the spec the talents say (Intro.lua), or of a tile that is of use before its main talent is learned. The menu, the
-- guide and the search go by it: changing a display must never change which spec the menu says the player has. Only a ranged
-- hunter with Expose Prey picks between two tiles that way (Intro.lua).
function S.PlayerPage()
    local own = ns.Intro and ns.Intro.SpecPage and ns.Intro.SpecPage()
    if own then return own end
    local class = ns.PlayerClass() or S.class
    if class == "DRUID" and S.Has("moonkinForm") then return "balance" end
    if class == "PALADIN" and (ns.PaladinRetDps() or S.Has("sealOfCommand")) then return "seals" end
    if class == "MAGE" and S.Has("improvedScorch") then return "mageFire" end
end
-- The player's own tile, for the Tile look page: that of all abilities where it is on, else the played spec's, switched on or
-- off, else the first of the class that a fight shows, else the first there is.
function S.TilePage()
    local class = ns.PlayerClass() or S.class
    if ns.AbilityCard and ns.AbilityCard.Chosen(class) then
        local page = SamplePage("abilityCard")
        if page then return page end
    end
    local key = S.PlayerPage()
    for _, tile in ipairs(not key and S.MAIN_TILES[class] or {}) do
        if not key and S.MainStands(tile) then key = S.TILE_PAGE[tile] end
    end
    if class == "SHAMAN" and (not key or key == "reminders") then return { key = "enhancement", sample = ns.Enhancement.Sample } end
    local own = SamplePage(key)
    if own then return own end
    local group = type(class) == "string" and class:lower() or nil
    local first   -- in the menu's order
    for _, page in ipairs(S.pages) do
        if page.sample and page.module and page.module.tile and S.Active(page.module)
            and (not group or not page.group or page.group == group) and (not first or (page.order or 50) < (first.order or 50)) then
            first = page
        end
    end
    return first
end


-- ---------------------------------------------------------------------------------------------
-- A spell's readiness, as Hammer.lua tells it (its comments hold the measurements): isActive is plain
-- in a fight; isOnGCD only in the answer to SPELL_UPDATE_COOLDOWN; a cast seen without a readable
-- answer counts down from the spell's longest cooldown. "ready", "cooling" or nil (not known).
-- ---------------------------------------------------------------------------------------------
local cdIdx = { byClass = {}, any = {}, byId = {}, shareGroup = {}, shareByClass = {}, shareAny = {}, shareById = {},
    nonMatch = {}, snap = {}, snapGen = 0, snapApi = nil }
S._resetNames = function()
    names = {}
    cdIdx.nonMatch = {}
end
S._bumpCdSnap = function()
    cdIdx.snapGen = cdIdx.snapGen + 1
end
local function AddKeyToIdMap(map, id, key)
    local cur = map[id]
    if cur == nil then
        map[id] = key
    elseif type(cur) == "table" then
        for i = 1, #cur do if cur[i] == key then return end end
        cur[#cur + 1] = key
    elseif cur ~= key then
        map[id] = { cur, key }
    end
end
function S.Watch(key, base)
    local w = watches[key]
    if not w then
        w = { key = key, base = base or 0 }
        watches[key] = w
        local owner = S.SPELL_CLASS and S.SPELL_CLASS[key]
        if owner then
            local bucket = cdIdx.byClass[owner]
            if not bucket then bucket = {}; cdIdx.byClass[owner] = bucket end
            bucket[#bucket + 1] = key
        else
            cdIdx.any[#cdIdx.any + 1] = key
        end
        local list = S.RANKS and S.RANKS[key]
        if list then
            for i = 1, #list do AddKeyToIdMap(cdIdx.byId, list[i], key) end
        end
        cdNameMaps = {}
        cdIdx.nonMatch = {}
    end
    return w
end


-- Spells that share one cooldown category in Forever's spell data (traps, shocks, Fire Blast and Ice Lance): name a
-- word of our own, then their rank keys, watched or not. A cooldown answer named for one of them answers for the
-- others too (S.CooldownEvent, scope "shared"), so a category that talents shorten (Survivalist's Discipline,
-- Reverberation, Improved Fire Blast) frees the partner as the client says, not at the untalented maximum.
local shareOf = {}
function S.Share(name, ...)
    local group = cdIdx.shareGroup[name]
    if not group then group = {}; cdIdx.shareGroup[name] = group end
    for i = 1, select("#", ...) do
        local key = select(i, ...)
        if shareOf[key] ~= name then
            shareOf[key] = name
            group[#group + 1] = key
            local owner = S.SPELL_CLASS and S.SPELL_CLASS[key]
            if owner then
                local bucket = cdIdx.shareByClass[owner]
                if not bucket then bucket = {}; cdIdx.shareByClass[owner] = bucket end
                bucket[#bucket + 1] = key
            else
                cdIdx.shareAny[#cdIdx.shareAny + 1] = key
            end
            local list = S.RANKS and S.RANKS[key]
            if list then
                for j = 1, #list do cdIdx.shareById[list[j]] = name end
            end
            cdNameMaps = {}
            cdIdx.nonMatch = {}
        end
    end
end

-- The highest rank the player knows, else the first.
-- A rank matched by its name (S.Is) that the player has learned comes first: it is newer than the list
-- (else a new Raptor Strike rank is told by its name, yet its cooldown is asked of rank 1).
function S.Rank(key)
    local f = _G.IsPlayerSpell
    if f == rankAsk then
        local kept = rankOf[key]
        if kept then return kept end
    else
        rankOf, rankAsk = {}, f
    end
    local list = S.RANKS[key]
    if not list then return nil end
    local sure = true
    if f then
        local named = matched[key]
        if named then
            for id, yes in pairs(named) do
                if yes then
                    local ok, known = pcall(f, id)
                    if ok and Plain(known) and known == true then rankOf[key] = id; return id end
                    if not (ok and Plain(known)) then sure = false end
                end
            end
        end
        for i = #list, 1, -1 do
            local ok, known = pcall(f, list[i])
            if ok and Plain(known) and known == true then rankOf[key] = list[i]; return list[i] end
            if not (ok and Plain(known)) then sure = false end
        end
    end
    if sure and f then rankOf[key] = list[1] end
    return list[1]
end

local function CooldownInfo(id, get)
    if not get then
        local cSpell = _G.C_Spell
        get = cSpell and cSpell.GetSpellCooldown
    end
    if type(get) ~= "function" then return nil, nil end
    local ok, info = pcall(get, id)
    if ok and Plain(info) and type(info) == "table" then return info, get end
    return nil, get
end

-- scope: "full" in the answer to SPELL_UPDATE_COOLDOWN for this spell (or all), "shared" in one for a spell of its
-- shared category (S.Share), "gcd" in one for the global cooldown's category; nil a look in between. As Hammer.lua
-- (CooldownScope, Cooldown): isOnGCD is believed in any answer, a cast is acknowledged by a full one; a shared one
-- acknowledges it only on positive evidence, its own cooldown active and not the global one (a foreign event never
-- makes a pending cast ready on an inactive answer).
-- A spell off the global cooldown (watch.offGCD: Judgement) gets no isOnGCD from the client at all: active is its own.
function S.Ready(key, scope, rankId)
    if scope == true then scope = "full" end
    local scoped = scope ~= nil
    local w = watches[key]
    if not w then return nil end
    local id = rankId or S.Rank(key)
    local cSpell = _G.C_Spell
    local get = cSpell and cSpell.GetSpellCooldown
    if type(get) ~= "function" then get = nil end
    local now = ns.Now()
    local snap
    if dispatching ~= nil then
        if get ~= cdIdx.snapApi then
            cdIdx.snapApi = get
            cdIdx.snapGen = cdIdx.snapGen + 1
        end
        snap = cdIdx.snap[key]
        if not scoped and snap and snap.dispatch == dispatching
            and snap.gen == cdIdx.snapGen and snap.at == now and snap.id == id then
            return snap.res
        end
    end
    local active
    local info = id and get and CooldownInfo(id, get) or nil
    if info then
        local a = info.isActive
        if Plain(a) and type(a) == "boolean" then active = a end
        if active == true and scoped then
            local gcd = info.isOnGCD
            if Plain(gcd) and gcd == true then w.cd = "gcd"
            elseif Plain(gcd) and gcd == false then w.cd = "cooling"
            else w.cd = w.offGCD and "cooling" or nil end
        end
    end
    local res
    local dur = w.castDur or w.base
    if w.castPending then
        if (scope == "full" and (active == true or (active ~= nil and now > w.castAt)))
            or (scope == "shared" and active == true and w.cd == "cooling")
            or now >= w.castAt + dur then
            w.castPending = nil
        else
            w.cd = "cooling"
            res = "cooling"
        end
    end
    if res == nil then
        if active == false then
            w.cd = "ready"
            res = "ready"
        elseif active == true then
            if w.cd == "gcd" then res = "ready"
            elseif w.cd == "cooling" or w.offGCD then res = "cooling" end
        elseif w.castAt then
            res = now < w.castAt + dur and "cooling" or "ready"
        elseif w.cd == "ready" then
            res = "ready"
        end
    end
    if dispatching ~= nil then
        if not snap then
            snap = {}
            cdIdx.snap[key] = snap
        end
        snap.gen, snap.dispatch, snap.at, snap.id, snap.res = cdIdx.snapGen, dispatching, now, id, res
    end
    return res
end

-- The player cast a rank of it (optional dur overrides w.base for an asymmetric shared-category cooldown).
function S.Cast(key, dur)
    local w = watches[key]
    if not w then return end
    w.castAt = ns.Now()
    w.castDur = (type(dur) == "number" and dur > 0) and dur or nil
    w.castPending = true
    w.cd = "cooling"
    local snap = cdIdx.snap[key]
    if snap then snap.gen = -1 end
end

-- Clear a watch's local cast/cooldown state immediately (e.g. Rogue Preparation resetting Shank).
function S.ResetCooldown(key)
    local w = watches[key]
    if not w then return end
    w.castAt, w.castDur, w.castPending = nil, nil, nil
    w.cd = "ready"
    local snap = cdIdx.snap[key]
    if snap then snap.gen = -1 end
    local id = S.Rank(key)
    local info = id and CooldownInfo(id)
    if info then
        local a, gcd = info.isActive, info.isOnGCD
        if Plain(a) and a == true and Plain(gcd) and gcd == true then
            w.cd = "gcd"
        end
    end
end

-- Remaining seconds from an observed cast while cooling, or nil when ready or unknown.
function S.CooldownLeft(key, now, knownReady)
    if (knownReady or S.Ready(key)) ~= "cooling" then return nil end
    local w = watches[key]
    local dur = w and (w.castDur or w.base)
    if not (w and w.castAt and dur and dur > 0) then return nil end
    local left = w.castAt + dur - (now or ns.Now())
    if left < 0 then return nil end
    return left
end

-- A cooldown event: which watches it may answer for (its spell's ranks, or all where it names none).
-- SPELL_UPDATE_COOLDOWN's spellID, baseSpellID, category and startRecoveryCategory (not only the first: the base ID
-- and the global cooldown's category answer for a spell too, Hammer.lua CooldownScope).
-- A spell of a shared category (S.Share) answers for its partners too, as "shared".
local cooldownRead, cooldownRelevant
local function MatchIdBucket(hit, key)
    if hit == nil then return false end
    if hit == key then return true end
    if type(hit) == "table" then
        for i = 1, #hit do if hit[i] == key then return true end end
    end
    return false
end
local function ReadyList(list, all, gcd, shared, id, base, directHit, directBase, needName)
    if not list then return end
    if not directHit and not directBase and not shared and not needName then
        if all or gcd then
            local scope = all and "full" or "gcd"
            for i = 1, #list do S.Ready(list[i], scope) end
        end
        return
    end
    for i = 1, #list do
        local key = list[i]
        if all or MatchIdBucket(directHit, key) or MatchIdBucket(directBase, key)
            or (needName and (S.Is(key, id) or S.Is(key, base))) then
            S.Ready(key, "full")
        elseif shared and shareOf[key] == shared then
            S.Ready(key, "shared")
        elseif gcd then
            S.Ready(key, "gcd")
        end
    end
end
-- Unrelated cooldowns are common. Only scan ranks for a localized name that
-- belongs to a watch or one of its partners. Leave late names on the retry
-- list until the client supplies them. A hit still takes the normal S.Is path,
-- including learning a new rank and resolving a shared cooldown in list order.
local function IndexNames(index, list)
    if not list then return end
    for i = 1, #list do
        local key = list[i]
        local name = S.Name(key)
        if name then index.names[name] = true
        else index.pending[key] = true; index.hasPending = true end
    end
end
local function WatchesName(class, first, second)
    if not (first or second) then return false, true end
    if not class then return true, false end
    local index = cdNameMaps[class]
    if not index then
        index = { names = {}, pending = {}, hasPending = false, retryAt = 0 }
        IndexNames(index, cdIdx.byClass[class])
        IndexNames(index, cdIdx.any)
        IndexNames(index, cdIdx.shareByClass[class])
        IndexNames(index, cdIdx.shareAny)
        cdNameMaps[class] = index
    elseif index.hasPending then
        local now = ns.Now()
        if now >= index.retryAt then
            index.retryAt = now + 1.5
            local still = false
            for key in pairs(index.pending) do
                local name = S.Name(key)
                if name then index.names[name], index.pending[key] = true, nil
                else still = true end
            end
            index.hasPending = still
        end
    end
    return index.names[first] or index.names[second], not index.hasPending
end
local function FindSharedIn(list, id, base)
    if not list then return nil end
    for i = 1, #list do
        local key = list[i]
        if S.Is(key, id) or S.Is(key, base) then return shareOf[key] end
    end
end
local function ReadyDirectHit(hit)
    if type(hit) == "string" then
        S.Ready(hit, "full")
    elseif type(hit) == "table" then
        for i = 1, #hit do S.Ready(hit[i], "full") end
    end
end
local function ReadyForeignHit(hit, class)
    local spellClass = S.SPELL_CLASS or {}
    if type(hit) == "string" then
        if spellClass[hit] and spellClass[hit] ~= class then S.Ready(hit, "full") end
    elseif type(hit) == "table" then
        for i = 1, #hit do
            local k = hit[i]
            if spellClass[k] and spellClass[k] ~= class then S.Ready(k, "full") end
        end
    end
end
function S.CooldownHandled()
    return dispatching ~= nil and cooldownRead == dispatching
end
function S.CooldownEvent(id, base, _, recovery)
    -- The same event handed to several modules of a class (a warrior's Arms, Fury and tank tile): its answers are read
    -- once (else every watch's cooldown is asked three times an event). Outside a hand-out, every call reads.
    if dispatching then
        if cooldownRead == dispatching then return cooldownRelevant end
        cooldownRead = dispatching
        cooldownRelevant = true
    end
    -- No table or closure per event (a fight's steady events allocate nothing).
    local plainId = Plain(id) and type(id) == "number" and id or nil
    local plainBase = Plain(base) and type(base) == "number" and base or nil
    local all = Plain(id) and id == nil
    local constants = _G.Constants
    local consts = constants and constants.SpellCooldownConsts
    local gcdCategory = consts and consts.GLOBAL_RECOVERY_CATEGORY
    local gcd = type(gcdCategory) == "number" and Plain(gcdCategory) and type(recovery) == "number" and Plain(recovery) and recovery == gcdCategory
    local class = ClassNow()
    if all then
        cdIdx.snapGen = cdIdx.snapGen + 1
        if class then
            ReadyList(cdIdx.byClass[class], true)
            ReadyList(cdIdx.any, true)
        else
            for key in pairs(watches) do S.Ready(key, "full") end
        end
        return true
    end
    if plainBase == plainId then plainBase = nil end
    local directHit = plainId and cdIdx.byId[plainId] or nil
    local directBase = plainBase and cdIdx.byId[plainBase] or nil
    local shared = (plainId and cdIdx.shareById[plainId]) or (plainBase and cdIdx.shareById[plainBase]) or nil
    local needName = false
    if not directHit and not directBase and not shared then
        -- O(1) negative cache for known unrelated foreign spell IDs (invalidated on ForgetNames / Watch / Share / API swap).
        local nm = cdIdx.nonMatch
        local cSpell = _G.C_Spell
        local get = cSpell and cSpell.GetSpellName
        if get == spellNameApi and (plainId ~= nil or plainBase ~= nil)
            and (not plainId or nm[plainId]) and (not plainBase or nm[plainBase]) then
            if not gcd then
                if dispatching then cooldownRelevant = false end
                return false
            end
        else
            local n1 = plainId and SpellName(plainId) or nil
            local n2 = plainBase and SpellName(plainBase) or nil
            local matchedName, complete = WatchesName(class, n1, n2)
            needName = matchedName == true
            if not needName and complete and class then
                if plainId and n1 then nm[plainId] = true end
                if plainBase and n2 then nm[plainBase] = true end
            end
        end
    end
    if not (needName or directHit or directBase or shared or gcd) then
        local readable = Plain(id) and (base == nil or Plain(base)) and (plainId ~= nil or plainBase ~= nil)
        if readable then
            if dispatching then cooldownRelevant = false end
            return false
        end
        return true
    end
    cdIdx.snapGen = cdIdx.snapGen + 1
    -- O(1) direct fast-path: single known watched spell without GCD or shared category.
    if not gcd and not shared and not needName then
        if directHit then ReadyDirectHit(directHit) end
        if directBase then ReadyDirectHit(directBase) end
        return true
    end
    if needName then
        -- Unknown ID (e.g. a future rank matched by localized name): check only the player's class shares.
        if class then
            shared = FindSharedIn(cdIdx.shareByClass[class], id, base) or FindSharedIn(cdIdx.shareAny, id, base)
        else
            for key, name in pairs(shareOf) do
                if S.Is(key, id) or S.Is(key, base) then shared = name; break end
            end
        end
    end
    local spellClass = S.SPELL_CLASS or {}
    if class then
        ReadyList(cdIdx.byClass[class], false, gcd, shared, id, base, directHit, directBase, needName)
        ReadyList(cdIdx.any, false, gcd, shared, id, base, directHit, directBase, needName)
        -- If a direct ID hit belongs to another class (e.g. direct unit test call), still honor that O(1) hit.
        if directHit then ReadyForeignHit(directHit, class) end
        if directBase then ReadyForeignHit(directBase, class) end
        if shared then
            local grp = cdIdx.shareGroup[shared]
            if grp then
                for i = 1, #grp do
                    local k = grp[i]
                    if watches[k] and spellClass[k] and spellClass[k] ~= class
                        and not MatchIdBucket(directHit, k) and not MatchIdBucket(directBase, k) then
                        S.Ready(k, "shared")
                    end
                end
            end
        end
    else
        for key in pairs(watches) do
            if MatchIdBucket(directHit, key) or MatchIdBucket(directBase, key)
                or (needName and (S.Is(key, id) or S.Is(key, base))) then
                S.Ready(key, "full")
            elseif shared and shareOf[key] == shared then
                S.Ready(key, "shared")
            elseif gcd then
                S.Ready(key, "gcd")
            end
        end
    end
    return true
end

-- The game's sweep and seconds on a Cooldown frame (Hammer.lua, Sweep): its duration object, never read.
function S.Sweep(cooldown, key)
    if not (cooldown and C_Spell and C_Spell.GetSpellCooldownDuration) then return false end
    local id = S.Rank(key)
    if not id then return false end
    local ok, duration = pcall(C_Spell.GetSpellCooldownDuration, id, true)
    if not ok or not duration then return false end
    local okSet = pcall(cooldown.SetCooldownFromDurationObject, cooldown, duration, true)
    return okSet
end


-- ---------------------------------------------------------------------------------------------
-- /hc check: one block for the specs. Profiles and talents, events, the lines, every module's state
-- and last decisions, and the probes. Words and counts only.
-- ---------------------------------------------------------------------------------------------
local TF = S.TF

-- Lines of at most 80 characters (CheckWindow sizes itself by them), each "SP " first: a label, then
-- its parts, carried on to further lines where they do not fit.
local CHECK_W = 80
-- prefix: "SP" for this block; Events.lua's own block ("HC") takes the same way.
local function Wrap(out, label, parts, prefix)
    prefix = prefix or "SP"
    local line = prefix .. " " .. label .. ":"
    for _, part in ipairs(parts) do
        part = tostring(part):sub(1, CHECK_W - 6)
        if #line + 1 + #part > CHECK_W then
            out[#out + 1] = line
            line = prefix .. "  " .. part
        else
            line = line .. " " .. part
        end
    end
    out[#out + 1] = line
end
S.Wrap = Wrap

-- Seconds since a moment of ns.Now(), for the report ("12s"); "?" where there is none.
function S.Ago(at)
    if type(at) ~= "number" then return "?" end
    return string.format("%.0fs", math.max(0, math.min(9999, ns.Now() - at)))
end

-- A setting's value in a few plain characters: T/F, a short number, a short word.
-- Custom sound file paths are redacted so /hc check never exposes player filenames.
function S.Short(v)
    if v == true then return "T" elseif v == false then return "F" end
    if type(v) == "number" then return (string.format("%.2f", v):gsub("0+$", ""):gsub("%.$", "")) end
    if type(v) == "string" then
        if v:sub(1, 5) == "file:" then return "file:custom" end
        return v:sub(1, 16)
    end
    return "?"
end

-- A module's settings that differ from their defaults (only keys of its own defaults; places and the addon's
-- own keys left out): "armsDance=F".
function S.ChangedOptions(keys)
    local db, out = ns.db, {}
    if not db then return out end
    local list = {}
    for key in pairs(keys) do list[#list + 1] = key end
    table.sort(list)
    for _, key in ipairs(list) do
        local default, v = ns.DEFAULTS[key], db[key]
        if v ~= nil and v ~= default and not (ns.INTERNAL_KEYS and ns.INTERNAL_KEYS[key]) then
            out[#out + 1] = key .. "=" .. S.Short(v)
        end
    end
    return out
end


-- Whether any of the talents is there: true, false (all read, none), nil (none there, one or more unread).
local function AnyTalent(list)
    local unread = false
    for _, key in ipairs(list) do
        local known = key:match("^known:(.+)$")
        local v
        if known then v = S.known[known] else v = S.talent[key] end
        if v == true then return true end
        if v == nil then unread = true end
    end
    if unread then return nil end
    return false
end

-- The specs the talents show, "arms+prot", or "none" ("?" where nothing could be read).
local WARRIOR_ARMS_DEEP = { "mortalStrike", "bloodthrill" }
function S.SpecLabel(class)
    class = class or ns.PlayerClass() or S.class
    local list, unread = {}, false
    for _, spec in ipairs(S.SPECS[class] or {}) do
        -- 17/34/0 Fury takes Spearing Strike alongside Bloodthirst: count Spearing Strike as Arms only without Bloodthirst.
        local talents = (class == "WARRIOR" and spec[1] == "arms" and S.Has("bloodthirst")) and WARRIOR_ARMS_DEEP or spec[2]
        local any = AnyTalent(talents)
        if any == true then list[#list + 1] = spec[1] elseif any == nil then unread = true end
    end
    if #list > 0 then
        local label = table.concat(list, "+")
        if #label > 20 then label = label:gsub("balance", "bal") end
        return label
    end
    -- A paladin without Holy Shield plays Retribution's twist (no talent of its own decides it).
    if class == "PALADIN" and not unread then return "ret" end
    return unread and "?" or "none"
end

-- One feature's state: "on", "off(option)", "off(noTalent)", "?(unread)".
local function FeatureState(f)
    local db = ns.db or {}
    local v = f[2] and db[f[2]]
    if f[2] and (v == false or v == "off") then return false, "option:" .. f[2] end
    if v == "on" or not f[3] then return true end
    local any = AnyTalent(f[3])
    if any == true then
        local own = f[4] and f[4]()
        if own then return false, own end
        return true
    end
    local first = f[3][1]:gsub("^known:", "")
    if any == nil then return nil, "unread:" .. first end
    return false, "noTalent:" .. first
end

-- A module's state for the report: on (true/false/nil), why, and its features' parts ("arcane=on").
function S.ModuleState(m)
    local parts = {}
    if not (ns.db and ns.db.enabled ~= nil) then return nil, "noSettings", parts end
    if m.State then
        local ok, on, why, extra = pcall(m.State, m)
        if ok then return on, why, type(extra) == "table" and extra or parts end
        Fail(m, on)
    end
    -- A module that says its own state in its check ("active=yes" / "active=no why=…"): that answer, so that the head's
    -- "HC modules" and the module's own line agree.
    if m.Check then
        local said
        pcall(m.Check, m, function(part)
            if said == nil then
                local yes, rest = tostring(part):match("^active=(%a+)%s*(.*)$")
                if yes == "yes" or yes == "no" then said = { yes == "yes", rest:match("why=(%S+)") } end
            end
        end)
        if said then return said[1], (not said[1]) and said[2] or nil, parts end
    end
    local list = S.FEATURES[m.key]
    if not list then return true, nil, parts end
    local anyOn, firstWhy, unread = false, nil, false
    for _, f in ipairs(list) do
        local on, why = FeatureState(f)
        if #list > 1 then parts[#parts + 1] = f[1] .. "=" .. (on == true and "on" or (on == false and "off" or "?")) end
        if on == true then anyOn = true elseif on == nil then unread = true end
        firstWhy = firstWhy or why
    end
    if anyOn then return true, nil, parts end
    if unread then return nil, firstWhy, parts end
    return false, firstWhy, parts
end

-- The modules of the player's class (and those of every class), in their order.
function S.MyModules()
    local list = {}
    for _, m in ipairs(S.modules) do if S.Active(m) then list[#list + 1] = m end end
    return list
end

function S.CheckLines()
    local out = {}
    local class = ns.PlayerClass() or S.class or "?"
    -- Only the player's own class's talents: a report a player can read, not every class's list (/hc check is usable
    -- for every spec).
    local keys = {}
    local talentClass = S.TALENT_CLASS or {}
    for key in pairs(S.TALENTS or {}) do
        if talentClass[key] == class then keys[#keys + 1] = key end
    end
    table.sort(keys)
    local talents = {}
    for _, key in ipairs(keys) do talents[#talents + 1] = key .. "=" .. TF(S.talent[key]) end
    if #talents == 0 then talents[1] = "none of this class" end
    Wrap(out, "talents " .. tostring(class):sub(1, 12) .. (S.refreshPending and " (pending)" or ""), talents)
    local missing = {}
    for event in pairs(wanted) do if S.registered[event] == false then missing[#missing + 1] = event end end
    table.sort(missing)
    if #missing == 0 then missing[1] = "all heard" end
    if S.profileMissing then missing[#missing + 1] = "profile=" .. S.profileMissing end
    Wrap(out, "events", missing)
    Wrap(out, "own lines", { S.linesWhy == nil and "on" or tostring(S.linesWhy),
        "digits=" .. (ns.specDigitsOn and "on" or "off") })
    -- Icons the game did not hand over (S.IconMiss): drawn as none; the spell ID, rank key or item and why.
    local misses = {}
    for key, e in pairs(S.iconMisses or {}) do misses[#misses + 1] = key:sub(1, 24) .. "=" .. tostring(e.why) .. "x" .. e.n end
    table.sort(misses)
    Wrap(out, "icons", #misses == 0 and { "all resolved" } or misses)
    -- The warnings' column (notices), while one shows: each by its reason and signal, and the column's one
    -- width (no line without one: the spec block keeps its length).
    local hints = S._hints
    if hints then
        local warned = {}
        for id, plate in pairs(hints.byId) do
            warned[#warned + 1] = tostring(id):sub(1, 18) .. "=" .. tostring(rawget(plate, "hpTone") or "?")
        end
        table.sort(warned)
        if #warned > 0 then
            warned[#warned + 1] = "w=" .. tostring(hints.width or 0)
            Wrap(out, "warnings", warned)
        end
    end
    local warnStack = S.warnStack
    if warnStack and next(warnStack.nodes) then
        local wsParts = { "active=" .. tostring(warnStack.activeCount or 0) }
        local activeKeys = {}
        for i = 1, #warnStack.ordered do
            local node = warnStack.ordered[i]
            if node and node.active then activeKeys[#activeKeys + 1] = tostring(node.key):sub(1, 20) end
        end
        if #activeKeys > 0 then wsParts[#wsParts + 1] = "order=" .. table.concat(activeKeys, ",") end
        local aura = warnStack.nodes.cg_paladinAura
        if aura and aura.active and aura.side and aura.dockX then
            wsParts[#wsParts + 1] = aura.dockX > 0 and "aura=paired" or "aura=below"
        end
        if warnStack.pendingRelink then wsParts[#wsParts + 1] = "relink=pending" end
        Wrap(out, "warn stack", wsParts)
    end
    local layoutParts = {}
    local dockMode = S.SideDockMode and S.SideDockMode() or "balanced"
    if dockMode ~= "balanced" then layoutParts[#layoutParts + 1] = "dock=" .. dockMode end
    for _, a in ipairs(S.sideAnchors or {}) do
        local link = ns.db and ns.db[a.key .. "Link"]
        if (link == "free" or link == "main") and S.Active(a.module) then
            layoutParts[#layoutParts + 1] = a.key .. "=" .. link
        end
    end
    if ns.db and type(ns.db.tileOrder) == "table" then
        local oKeys = {}
        for k in pairs(ns.db.tileOrder) do oKeys[#oKeys + 1] = k end
        table.sort(oKeys)
        for _, k in ipairs(oKeys) do
            local list = ns.db.tileOrder[k]
            if type(list) == "table" and #list > 0 then
                layoutParts[#layoutParts + 1] = "order:" .. tostring(k) .. "=" .. table.concat(list, ",")
            end
        end
    end
    if #layoutParts > 0 then Wrap(out, "tile layout", layoutParts) end
    -- The class's main place (S.MAIN_TILES): where it is, and which main tiles stand there now, each with how far under
    -- the place it stands (a hybrid's second tile). Places only, nothing of a fight.
    if S.MAIN_TILES and S.MAIN_TILES[class] then
        local mx, my = S.MainPlace(class, true)
        local stands = {}
        for _, key in ipairs(S.MAIN_TILES[class]) do
            if S.MainStands(key) then
                local drop = key ~= "@twist" and S.MainDrop(key) or 0
                stands[#stands + 1] = key:gsub("^@", "") .. (drop > 0 and ("-" .. math.floor(drop + 0.5)) or "")
            end
        end
        if S.MainStands("abilityCardTile") then
            local drop = S.MainDrop("abilityCardTile")
            stands[#stands + 1] = "abilityCardTile" .. (drop > 0 and ("-" .. math.floor(drop + 0.5)) or "")
        end
        Wrap(out, "main place", { ("%s=%d,%d"):format(class:sub(1, 3), math.floor(mx + 0.5), math.floor(my + 0.5)),
            "stands=" .. (#stands > 0 and table.concat(stands, ",") or "none"),
            "adopted=" .. TF(ns.db and ns.db["mainSet" .. class]) })
    end
    -- Every module of the class, on or off with its reason, then its own check, its settings
    -- that differ from the defaults, its last decisions and its last error.
    for _, m in ipairs(S.MyModules()) do
        local on, why, parts = S.ModuleState(m)
        local head = on == true and "on" or (on == false and "off" or "?")
        table.insert(parts, 1, head .. (why and (" why=" .. tostring(why):sub(1, 40)) or ""))
        local hears, event = S.Hears(m)
        if not hears then parts[#parts + 1] = "noEvent=" .. tostring(event) end
        if m.Check then
            local ok, err = pcall(m.Check, m, function(part) parts[#parts + 1] = tostring(part) end)
            if not ok then
                Fail(m, err)
                parts[#parts + 1] = "check failed " .. ns.ErrorText(err):sub(1, 40)
            end
        end
        -- A module that knows its own state better says so in its check ("active=yes", "active=no why=form"): that
        -- answer stands in the head, once (else two heads can disagree for the tank modules).
        for i = 2, #parts do
            local yes, rest = tostring(parts[i]):match("^active=(%a+)%s*(.*)$")
            if yes == "yes" or yes == "no" then
                local own = rest:match("why=(%S+)")
                parts[1] = yes == "yes" and "on" or ("off" .. (own and (" why=" .. own:sub(1, 40)) or ""))
                rest = rest:gsub("why=%S+%s*", "", 1)
                if rest ~= "" then parts[i] = rest else table.remove(parts, i) end
                break
            end
        end
        if m.defaults then
            local changed = S.ChangedOptions(m.defaults)
            if #changed > 0 then parts[#parts + 1] = "opt " .. table.concat(changed, " ") end
        end
        Wrap(out, m.key, parts)
        -- Newest first; the same decision again and again (a module that notes each tick) stands once, with its count
        -- and the newest time.
        local list, prev, count = {}, nil, 0
        local function flush()
            if prev then
                list[#list + 1] = string.format("%.0fs:%s%s;", math.min(9999, ns.Now() - prev.at), prev.what,
                    count > 1 and (" x" .. count) or "")
            end
        end
        for i = 0, RECENT - 1 do
            local e = m.recent[((m.next - 1 - i - 1) % RECENT) + 1]
            if e then
                if prev and e.what == prev.what then count = count + 1
                else flush(); prev, count = e, 1 end
            end
        end
        flush()
        if #list > 0 then Wrap(out, m.key .. " last", list) end
        local e = ns.errors and ns.errors[m.key]
        if e then Wrap(out, m.key .. " err", { "n=" .. e.n, S.Ago(e.at), tostring(e.msg):sub(1, 60) }) end
    end
    local probes = {}
    for n = 1, #(S.PROBES or {}) do
        local p = S.probes[n]
        if p then probes[#probes + 1] = n .. "=" .. p.result .. (p.why and ("(" .. p.why .. ")") or "") end
    end
    Wrap(out, "probes", #probes > 0 and probes or { "none seen yet" })
    if lastError then Wrap(out, "error", { tostring(lastError):sub(1, 70) }) end
    return out
end



-- The talents and gear are read again whenever they change, with or without a feature.
S.Want({ PLAYER_EQUIPMENT_CHANGED = true, ACTIVE_COMBAT_CONFIG_CHANGED = true, ACTIVE_TALENT_GROUP_CHANGED = true,
    TRAIT_CONFIG_CREATED = true, TRAIT_CONFIG_LIST_UPDATED = true })

return S
