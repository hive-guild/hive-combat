-- WindfuryLedger.lua: which own lines are Windfury's: the totem's for every class, and a shaman's weapon's.
-- Detect.lua waits up to 0.4 s for the one physical line nobody else could own. A paladin's swing mostly has
-- just that one. A warrior's has Deep Wound, Whirlwind, Cleave and Bloodthirst beside it, and Heroic Strike and
-- a swing can set the totem off twice within a quarter of a second: held to the server for 15 warriors of the
-- raids, 73 % of their Windfury hits got an amount.
-- The client names every spell that hits (SPELL_UPDATE_COOLDOWN). Each name here is a token that waits for its
-- lines, in its own frame or up to one server step later (SealLedger.lua, law 2):
--   * Tokens get their lines in the order they were named. A spell cast in the very frame comes last,
--     whatever its place among the names (44 of 45).
--   * Windfury Totem owns one line, Windfury Weapon (439440) two and rarely one, side by side; an ability one, an
--     attack on many any number. Deep Wound is named as well when it is only put on, without a line.
--   * A line never goes to a token of another school than its result on the target.
--   * The explanation that leaves the least unanswered counts; two equally good ones are none.
-- Amounts and texts are kept as they came, never read.
local _, ns = ...
if ns.legacyPresent then return end
local Plain = ns.Plain

local WL = {}
ns.WindfuryLedger = WL

local K = {
    KEPT = 0.5, LINES = 24, STEPS = 1000,
    LEAD = 0.13,          -- a name's line comes at most this long after it
    FIRST = 0.06, LAST = 0.14,    -- when the lines of a proc are looked at: the step behind it, and at the latest
    NONE = 5,             -- a line no token can own
    UNKNOWN = 1.5,          -- ... or only a spell nothing is known of
    TIE = 0.05,           -- explanations this close are equally good
}
local WEAPON = 439440

-- Spells whose direct hit has an own damage line, one rank each: compared by name, so every rank and language
-- is covered. What the player casts (its name also comes with every press of the key, so it counts only
-- with its cast) ...
local CAST_ONE = { 11567, 23894, 21553, 20647, 11585, 11601, 23925, 7373, 6554, 72, 402927, 20615, 694, -- Warrior
    16511, 11300, 11294, 11281, 11269, 1329549, 1329326, 14278, 1767, 1777,                          -- Rogue
    9830, 9850, 9881, 9904, 22829, 1235827, 1238070,                                                -- Druid
    14266, 14268, 14271, 14287, 20904, 1293527, 1310786, 1317257, 1310222,                           -- Hunter
    17364, 10414, 10448, 10473, 15208,                                                                -- Shaman
    10333, 24239, 10314 }                                                                            -- Paladin
local CAST_MANY = { 1680, 20569, 11581, 1279715, 2643, 9908, 408428, 10605 }
-- ... and what goes off by itself, with its school.
local PROC_ONE = { [1260198] = 32, [350026] = 32, [1306683] = 1, [1306933] = 16, [1306934] = 4, [23687] = 8, [11337] = 8,
    [20662] = 1 }
local PROC_MANY = { [462891] = 1, [20240] = 1, [14315] = 4, [15851] = 4, [27655] = 4, [13241] = 4, [23063] = 4, [4068] = 4,
    [1269270] = 4, [1252554] = 4, [1293537] = 16, [1298630] = 8, [1269557] = 32, [17496] = 1, [17148] = 1, [16624] = 1,
    [20424] = 2, [25713] = 2, [20418] = 2, [20966] = 2, [20286] = 2, [20414] = 2, [1280349] = 2, [10318] = 2,
    [1308777] = 1, [9782] = 1, [11351] = 4, [1306622] = 8, [26363] = 8, [16368] = 4 }
-- A seal's hits land on the target; a line without a result there is hardly one of them.
local SEALS = { [20424] = true, [25713] = true, [20418] = true }
-- Named when it is put on as well as when it ticks; Sunder Armor, which rarely hits.
local QUIET = { [412613] = 1, [412609] = 1, [11597] = 1 }

local PALADIN_HOLY_CAST = { 10333, 24239, 10314 }
local CONS_TICKS = { [1280345] = true, [1280346] = true, [1280347] = true, [1280348] = true, [1280349] = true }
local SPELL_MISS = { SPELL_MISSED_MISS = true, SPELL_MISSED_RESIST = true, SPELL_MISSED_IMMUNE = true }

local kinds, kindByName, asked = {}, nil, nil
local KIND_BY_ID = {}
do
    local castOne = { most = 1, cast = true }
    local castMany = { most = 99, cast = true }
    for i = 1, #CAST_ONE do KIND_BY_ID[CAST_ONE[i]] = castOne end
    for i = 1, #CAST_MANY do KIND_BY_ID[CAST_MANY[i]] = castMany end
    for spell, school in pairs(PROC_ONE) do KIND_BY_ID[spell] = { most = 1, school = school } end
    for spell, school in pairs(PROC_MANY) do KIND_BY_ID[spell] = { most = 99, school = school, seal = SEALS[spell] } end
    for spell, school in pairs(QUIET) do KIND_BY_ID[spell] = { most = 99, school = school, quiet = true } end
end
local function Name(id)
    local get = C_Spell and C_Spell.GetSpellName
    if not get then return nil end
    local ok, name = pcall(get, id)
    return ok and Plain(name) and type(name) == "string" and name ~= "" and name or nil
end

local function BuildKindByName()
    local map = {}
    for i = 1, #CAST_ONE do
        local n = Name(CAST_ONE[i])
        if n then map[n] = KIND_BY_ID[CAST_ONE[i]] end
    end
    for i = 1, #CAST_MANY do
        local n = Name(CAST_MANY[i])
        if n then map[n] = KIND_BY_ID[CAST_MANY[i]] end
    end
    for spell in pairs(PROC_ONE) do
        local n = Name(spell)
        if n and not map[n] then map[n] = KIND_BY_ID[spell] end
    end
    for spell in pairs(PROC_MANY) do
        local n = Name(spell)
        if n and not map[n] then map[n] = KIND_BY_ID[spell] end
    end
    for spell in pairs(QUIET) do
        local n = Name(spell)
        if n then map[n] = KIND_BY_ID[spell] end
    end
    return map
end

-- What is known of a spell's lines: { most, cast, school, quiet }, or false.
local function Kind(id)
    local get = C_Spell and C_Spell.GetSpellName
    if asked ~= get then kinds, kindByName, asked = {}, nil, get end
    local kind = kinds[id]
    if kind ~= nil then return kind end
    local name = Name(id)
    if not name then return false end    -- a name still to come is asked again
    local direct = KIND_BY_ID[id]
    if direct ~= nil then
        kinds[id] = direct
        return direct
    end
    if not kindByName then kindByName = BuildKindByName() end
    kind = kindByName[name] or false
    kinds[id] = kind
    return kind
end

local frames, framePool, framePoolN = {}, {}, 0
-- Whether this client names a hit ahead of it or in its frame, learned as in SealLedger.lua.
local ahead = 3

local function On()
    return ns.wfLinesOn and ns.lineTyped
end

local function Fires(f)
    for i = 1, #f.names do
        local token = f.names[i]
        if token.totem or token.weapon or (token.kind and not token.kind.cast and not token.kind.quiet) then return true end
    end
    return false
end

local function Learn(f)
    if #f.lines == 0 then return end
    local before = false
    for i = #frames - 1, 1, -1 do
        if f.at - frames[i].at > K.LEAD then break end
        if Fires(frames[i]) then before = true; break end
    end
    local here = Fires(f)
    if here and not before then ahead = math.max(-3, ahead - 1)
    elseif before and not here then ahead = math.min(3, ahead + 1) end
end

local function RecycleFrame(f)
    if (f.due and not f.settled) or framePoolN >= 16 then return end
    local lines = f.lines
    for i = #lines, 1, -1 do lines[i] = nil end
    local names = f.names
    for i = #names, 1, -1 do names[i] = nil end
    local has = f.has
    for k in pairs(has) do has[k] = nil end
    local cast = f.cast
    for k in pairs(cast) do cast[k] = nil end
    f.at, f.open, f.last, f.unread, f.totem, f.weapon, f.due, f.settled = nil, nil, nil, nil, nil, nil, nil, nil
    framePoolN = framePoolN + 1
    framePool[framePoolN] = f
end

local function Frame(now)
    local f = frames[#frames]
    if f and f.at == now then return f end
    if f then Learn(f) end
    while frames[1] and now - frames[1].at > K.KEPT do
        RecycleFrame(table.remove(frames, 1))
    end
    if framePoolN > 0 then
        f = framePool[framePoolN]
        framePool[framePoolN] = nil
        framePoolN = framePoolN - 1
        f.at = now
    else
        f = { at = now, lines = {}, names = {}, has = {}, cast = {} }
    end
    frames[#frames + 1] = f
    return f
end

function WL.Reset()
    frames = {}
    framePool, framePoolN = {}, 0
end

function WL.Line(now, event, text)
    if not On() then return end
    local f = Frame(now)
    f.open = nil
    if event == nil then f.unread = true
    elseif event == "PARTY_KILL" then
        if f.last then f.last.killed = true end
        f.last = nil
    elseif event == "SPELL_DAMAGE" or (type(event) == "string" and event:sub(1, 12) == "SPELL_MISSED") then
        if #f.lines >= K.LINES then f.unread = true; return end
        local line = { text = text, miss = event ~= "SPELL_DAMAGE" and event or nil }
        if not line.miss then f.open = line end
        f.lines[#f.lines + 1] = line
        f.last = line
    else f.last = nil end
end

-- The result right behind an own line: on the target, or on another enemy's nameplate.
function WL.Hit(now, unit, flag, amount, school)
    local f = frames[#frames]
    local line = f and f.at == now and f.open
    if not line then return end
    if line.school then
        -- The target's own nameplate reports the same hit.
        if unit == "target" then f.open = nil else return end
    end
    line.school = school
    if school ~= 1 then return end
    if unit == "target" then line.hit, line.unit = { amount = amount, crit = Plain(flag) and flag == "CRITICAL" }, nil
    else line.unit = unit end
end

function WL.Cast(now, id)
    if On() then Frame(now).cast[id] = true end
end

local function IsPaladinHolyCast(id)
    for i = 1, #PALADIN_HOLY_CAST do
        if id == PALADIN_HOLY_CAST[i] then return true end
    end
    local name = Name(id)
    if not name then return false end
    for i = 1, #PALADIN_HOLY_CAST do
        if Name(PALADIN_HOLY_CAST[i]) == name then return true end
    end
    return false
end

-- A paladin's Rotcleaver or multi-target Consecration can produce many non-physical
-- lines on both sides of the totem strike, swamping the general solver.
-- Keep the single paired physical result when no competing physical source or melee miss exists.
local function PaladinTotem(mine, window)
    if not ns.sealClass or not mine.totem then return end
    local physical, miss, cleave, consecration, hammer, command, landed, looseAt
    local misses, loose, otherMiss, badMiss, foreignCast = 0, 0, false, false, false
    for i, f in ipairs(window) do
        if f.at - mine.at > K.LEAD or f.weapon or (f.totem and f ~= mine) then return end
        for _, token in ipairs(f.names) do
            if token.kind and token.kind.school == 1 then return end
            if token.kind and token.kind.cast and not IsPaladinHolyCast(token.id) then foreignCast = true end
            if CONS_TICKS[token.id] then consecration = true end
        end
        for id in pairs(f.cast) do
            if id ~= 20424 and id ~= 1306622 and not IsPaladinHolyCast(id) then
                local k = Kind(id)
                if k and (k.school == 1 or k.cast) then foreignCast = true end
            end
        end
        if f.has[1306622] or f.cast[1306622] then cleave = true end
        if f.cast[24239] or f.cast[24274] or f.cast[24275] then hammer = f.at end
        if f.cast[20424] then command, landed = f.at, nil end
        for j, line in ipairs(f.lines) do
            if line.school == 1 then
                if physical or f.at < mine.at then return end
                physical = { f = i, from = j, n = 1 }
            elseif line.miss then
                if f.at < mine.at then return end
                if line.miss == "SPELL_MISSED_DODGE" then
                    misses = misses + 1
                    miss = miss or { f = i, from = j, n = 1 }
                    if miss.f ~= i then return end
                elseif SPELL_MISS[line.miss] then
                    otherMiss = true
                else
                    badMiss = true
                end
            elseif line.school == 2 and command and not miss then
                landed = true
            elseif not line.school and f.at >= mine.at then
                loose, looseAt = loose + 1, f.at
            end
        end
    end
    if physical then
        if cleave and not miss and not otherMiss and not badMiss then return physical end
        if consecration and not miss and not badMiss and not foreignCast then return physical end
        return
    end
    if not miss or otherMiss or badMiss then return end
    local at = window[miss.f].at
    -- Both Command and the totem were dodged. Swapping the two identical
    -- outcomes makes no difference to the card.
    if misses == 2 and command == at and loose == 0 then return miss end
    -- Command already landed. The projectile's damage line can precede
    -- its Holy result and must not replace the totem's own dodge.
    if misses == 1 and hammer and command and hammer < command and command < at
        and landed and loose == 1 and looseAt > at then return miss end
end

-- Every way of giving the lines of these frames to the tokens. Returns the lines of one frame's totem and weapon.
local function Shares(mine, now)
    local window = {}
    for _, f in ipairs(frames) do
        if f.at >= mine.at - K.LEAD and f.at <= now then
            if f.unread then return nil end
            window[#window + 1] = f
        end
    end
    local paired = PaladinTotem(mine, window)
    if paired then return { T = paired }, window end
    local best, key, count, take, steps = math.huge, nil, 0, nil, 0
    local got = {}      -- what our tokens own so far

    local Walk
    local function Due(token) return token.totem or token.weapon or (token.kind and not token.kind.quiet) end

    -- Token k of the frame's queue takes some of the lines from j on, as many as it can first. passed: one named
    -- before it was left without a line here.
    local function Give(i, queue, k, j, kept, cost, passed)
        steps = steps + 1
        if cost >= best + K.TIE or steps > K.STEPS then return end
        local f = window[i]
        local token = queue[k]
        if not token then
            -- What hits many may go on behind another spell's line (Flame Lash, Windfury, Flame Lash).
            for x = j, #f.lines do
                local again = false
                for q = 1, #queue do
                    local kind, school = queue[q].kind, f.lines[x].school
                    if kind and kind.most > 1 and (not school or not kind.school or kind.school == school) then again = true; break end
                end
                cost = cost + (again and 0.2 or K.NONE)
            end
            return Walk(i + 1, kept, cost)
        end
        local kind = token.kind
        local most = token.totem and 1 or token.weapon and 2 or kind and kind.most or 99
        local beside = token.at == f.at and not f.cast[token.id] and Due(token) and ahead > 0 and 0.4 or 0
        local wants, room = (token.totem or token.weapon) and 1 or kind and kind.school, 0
        while room < most and j + room <= #f.lines do
            local school = f.lines[j + room].school
            if school and wants and school ~= wants then break end
            room = room + 1
        end
        for n = room, 0, -1 do
            local more = 0
            if n > 0 then
                -- An ability hits with its cast, not a step later.
                if kind and kind.cast and token.at < f.at then more = 0.5 end
                more = more + beside + (passed and not f.cast[token.id] and 0.5 or 0)
                if kind and kind.quiet then more = more + 0.1
                elseif not Due(token) then more = more + K.UNKNOWN end
                if token.weapon and n == 1 then more = more + 0.5 end
                if kind and kind.seal then
                    for x = j, j + n - 1 do if not f.lines[x].school then more = more + 0.5 end end
                end
            end
            local left = kept
            if n == 0 then
                left = {}
                for x = 1, #kept do left[x] = kept[x] end
                left[#left + 1] = token
            end
            local ours = n > 0 and token.at == mine.at and (token.totem and "T" or token.weapon and "W")
            if ours then got[ours] = { f = i, from = j, n = n } end
            Give(i, queue, k + 1, j + n, left, cost + more, passed or n == 0 and Due(token) and token.at < f.at)
            if ours then got[ours] = nil end
        end
    end

    function Walk(i, waiting, cost)
        if cost >= best + K.TIE or steps > K.STEPS then return end
        local f = window[i]
        local at = f and f.at or now
        local queue = {}
        for _, token in ipairs(waiting) do
            if at - token.at > K.LEAD then
                if Due(token) then
                    local kind = token.kind
                    cost = cost + (kind and (kind.cast or kind.most > 1) and 0.3 or 1)
                end
            else queue[#queue + 1] = token end
        end
        if not f then
            for _, token in ipairs(queue) do
                if token.at == mine.at and (token.totem or token.weapon) then cost = cost + 1 end
            end
            if cost >= best + K.TIE then return end
            local t, w = got.T, got.W
            local mark = (t and (t.f .. "." .. t.from) or "-") .. "/" .. (w and (w.f .. "." .. w.from .. "." .. w.n) or "-")
            if cost < best - K.TIE then best, key, count, take = cost, mark, 1, { T = t, W = w }
            elseif mark ~= key then count = count + 1 end
            return
        end
        local last = {}
        for _, token in ipairs(f.names) do
            local list = f.cast[token.id] and last or queue
            list[#list + 1] = token
        end
        for _, token in ipairs(last) do queue[#queue + 1] = token end
        Give(i, queue, 1, 1, {}, cost, false)
    end

    Walk(1, {}, 0)
    if steps > K.STEPS or count ~= 1 or best >= K.NONE then return nil end
    return take, window
end

local function Lines(window, share)
    local out = {}
    for i = share.from, share.from + share.n - 1 do out[#out + 1] = window[share.f].lines[i] end
    return out, window[share.f].at
end

-- /hc check: procs whose lines were told, and those left to Detect.lua's own rules.
local told, open = 0, 0
function WL.CheckLines()
    if told + open == 0 then return {} end
    return { ("HC wfbook: named=%s told=%d open=%d"):format(ahead > 0 and "ahead" or "beside", told, open) }
end

-- A line stands on one card only, whichever proc's books come second.
local function Claim(list)
    for i = 1, #list do if list[i].taken then return false end end
    for i = 1, #list do list[i].taken = true end
    return true
end

-- of: the frames as they were when the proc was named. A fight that ended since does not undo it, a reset does.
local function Settle(f, final, of, stamp)
    if f.settled or f.at ~= stamp or of ~= frames then return end
    local take, window = Shares(f, ns.Now())
    if not take then
        if final then open = open + 1 end
        return
    end
    -- Early only with everything found: the line may still be on its way.
    if not final and ((f.totem and not take.T) or (f.weapon and not take.W)) then return end
    f.settled = true
    told = told + 1
    if take.W then
        local list, at = Lines(window, take.W)
        if Claim(list) then ns.Detect.WeaponNamed(f.at, list, at) end
    end
    if take.T then
        local list, at = Lines(window, take.T)
        if Claim(list) then ns.Detect.TotemNamed(f.at, list[1], at) end
    end
end

function WL.Named(now, id, totem)
    if not On() then return end
    local isWf = totem or id == WEAPON
    local f = frames[#frames]
    local sameFrame = f and f.at == now
    if sameFrame and f.has[id] then return end
    local kind = not isWf and Kind(id) or nil
    -- An ability's name without its cast is a pressed key, or its cooldown's end.
    -- Bail before allocating/evicting a frame when no cast arrived in this frame.
    if kind and kind.cast and not (sameFrame and f.cast[id]) then return end
    f = sameFrame and f or Frame(now)
    f.has[id] = true
    -- One hit named twice, by its cast and by its damage (Execute 20647 and 20662).
    if kind and kind.most == 1 then
        local name = Name(id)
        for i = #frames, 1, -1 do
            if now - frames[i].at > K.FIRST then break end
            for _, token in ipairs(frames[i].names) do if token.id ~= id and token.kind and Name(token.id) == name then return end end
        end
    end
    f.names[#f.names + 1] = { id = id, at = now, kind = kind, totem = totem or nil, weapon = id == WEAPON or nil }
    f.totem, f.weapon = f.totem or totem, f.weapon or id == WEAPON
    if isWf and not f.due then
        f.due = true
        local of, at = frames, now
        ns.After(K.FIRST, function() Settle(f, false, of, at) end)
        ns.After(K.LAST, function() Settle(f, true, of, at) end)
    end
end
