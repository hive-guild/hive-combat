-- SealLedger.lua: the second reading of a paladin's swing. Detect.lua decides from what might disturb a
-- card (a cast on its way, a tick near by) and stays silent in doubt; in combat logs
-- that cost about every sixth seal card although nothing was open. This file keeps the books instead: it
-- writes down every own line of the frames around a swing and, once a Holy hit is due and no card of it was
-- shown, looks for the explanations that account for ALL of them. Only what every best
-- explanation agrees on becomes a card. A card Detect.lua has shown is never touched.
--
-- What an explanation has to obey, each measured (client: five recordings, 119 releases
-- with the server's log; server: 23 combat logs, about 3,900 seal swings):
--   1. An own damage line stands right before its result on the target (UNIT_COMBAT).
--   2. A Holy hit's spell is named by SPELL_UPDATE_COOLDOWN in its own frame (93 % in one set) or a server
--      step earlier (24 of 28 frames in a client recording, 8 to 35 ms; up to 0.12 s in
--      others); no hit was ever named by a wrong spell only, and none later.
--   3. The first names of a frame stand in the order of its landed hits (56 of 56). Misses do not keep it,
--      nor does a spell cast in that frame: its name is the cast's. All of them stand behind the hits they
--      are for (323 of 323): a hit behind a name is not that name's, unless the name waited for it.
--   4. All seal hits of one swing are one server batch (3,893 of 3,906), so they share a client frame.
--   5. Their order is a grammar: Command's copies stand together with Righteousness before or behind them
--      (CC R, R CC); behind copies of Righteousness Command's own hit is the last (RR C).
--   6. The seal hit of an extra attack (Windfury Totem, a second swing) comes behind all of these.
--      Holy Strike cast in the very frame of the seals' hits lands behind them (12 of 12, client 3 of 3).
--   7. Righteousness is never dodged, parried or missed (0 of 11,015).
--   8. Once the target has died, a name may stay without its hit.
-- Amounts are secret: they are kept as they came and handed to the card, never read or compared.
local _, ns = ...
if ns.legacyPresent then return end
local Plain = ns.Plain

local LG = {}
ns.Ledger = LG

local K = {
    LEAD = 0.13,      -- a name comes at most this long before its hit
    TAIL = 0.40,      -- the window of a swing's hits (Detect.lua, HIT_LAG_SURE)
    LATE = 0.25,      -- the swing's own seal hits after it: 0.09 s on the server plus one client batch
    DUE = 0.40,       -- the books are read this long after a hit: Detect.lua's own deadline, and just behind it
    CHAIN = 0.40,     -- another own swing this soon is an extra attack of the first
    SPELL = 0.15,     -- Windfury Totem this soon after a Holy attack of the player's is that attack's
    CAST = 0.50,      -- an instant Holy cast this long before a hit may be its spell
    PRESS = 1.5,      -- a cast's own name counts this long after it (Hammer of Wrath flies)
    KEPT = 1.2,       -- frames are kept this long
    FRAMES = 60,
    ITEMS = 24,       -- own lines of one frame; a frame beyond it is not read
    STEPS = 1000,
}

-- Misses only a melee attack can have: never Righteousness (law 7).
local MELEE_MISS = { SPELL_MISSED_DODGE = true, SPELL_MISSED_PARRY = true, SPELL_MISSED_MISS = true, SPELL_MISSED_BLOCK = true }

local frames, swings, shown, castAt = {}, {}, {}, {}
local framePool, framePoolN = {}, 0
local itemPool, itemPoolN = {}, 0
local epoch = 0

function LG.Reset()
    frames, swings, shown, castAt = {}, {}, {}, {}
    framePool, framePoolN = {}, 0
    itemPool, itemPoolN = {}, 0
    epoch = epoch + 1
end

local Due, Gone   -- below: a Holy hit's own deadline, and the end of its target

local function On()
    return ns.sealClass and ns.unsealedWrath == true
end

-- "Show all seal procs" (AllSeals.lua): off, only releases of stored copies get a card.
local function All()
    return ns.AllSealsOn ~= nil and ns.AllSealsOn() == true
end

-- Whether this client names a hit ahead of it or in its frame (law 2), told by the hits that leave no choice.
-- Kept across fights; the recorded result stands at the start.
local ahead = 3
local function Named(f)
    for i = 1, #f.names do
        local name = f.names[i]
        if (name == "C" or name == "R" or name == "T") and not (f.casts and f.casts[name]) then return true end
    end
    return false
end
local function Learn(f)
    if f.hits == 0 or f.misses > 0 then return end
    local before = false
    for i = #frames - 1, 1, -1 do
        if f.at - frames[i].at > K.LEAD then break end
        if Named(frames[i]) then before = true; break end
    end
    local here = Named(f)
    if here and not before then ahead = math.max(-3, ahead - 1)
    elseif before and not here then ahead = math.min(3, ahead + 1) end
end

local function AllocItem(kind, melee)
    local item
    if itemPoolN > 0 then
        item = itemPool[itemPoolN]
        itemPool[itemPoolN] = nil
        itemPoolN = itemPoolN - 1
    else
        item = {}
    end
    item.kind, item.melee, item.hit, item.many, item.early = kind, melee, nil, nil, nil
    return item
end

local function RecycleFrame(f)
    if framePoolN >= K.FRAMES then return end
    local items = f.items
    for i = #items, 1, -1 do
        local it = items[i]
        items[i] = nil
        if itemPoolN < 256 then
            it.hit = nil
            itemPoolN = itemPoolN + 1
            itemPool[itemPoolN] = it
        end
    end
    local names = f.names
    for i = #names, 1, -1 do names[i] = nil end
    local has = f.has
    for k in pairs(has) do has[k] = nil end
    if f.casts then for k in pairs(f.casts) do f.casts[k] = nil end end
    if f.upTo then for k in pairs(f.upTo) do f.upTo[k] = nil end end
    f.at, f.epoch, f.hits, f.misses = nil, nil, 0, 0
    f.physicalIndex, f.procAfter = nil, nil
    f.open, f.lined, f.kill, f.unread, f.strike, f.lost, f.dead, f.offs = nil, nil, nil, nil, nil, nil, nil, nil
    framePoolN = framePoolN + 1
    framePool[framePoolN] = f
end

local function Frame(now)
    local f = frames[#frames]
    if f and f.at == now then return f end
    if f then Learn(f) end
    while frames[1] and (now - frames[1].at > K.KEPT or #frames >= K.FRAMES) do
        RecycleFrame(table.remove(frames, 1))
    end
    if framePoolN > 0 then
        f = framePool[framePoolN]
        framePool[framePoolN] = nil
        framePoolN = framePoolN - 1
        f.at, f.epoch = now, epoch
    else
        f = { at = now, epoch = epoch, items = {}, names = {}, has = {}, casts = nil, hits = 0, misses = 0 }
    end
    frames[#frames + 1] = f
    return f
end

-- An own line of the combat log, by its event.
function LG.Line(now, event)
    if not On() then return end
    local f = Frame(now)
    f.open = nil
    if event == "SPELL_DAMAGE" then
        -- Lines off the target in a row (the ground on many) are one: nothing tells them apart.
        local prev = f.items[#f.items]
        if prev and prev.kind == "off" and f.lined == prev then
            f.open, prev.many = prev, (prev.many or 0) + 1
        else
            f.open = AllocItem("off", nil)
            f.items[#f.items + 1] = f.open
        end
        f.lined = f.open
    elseif event == "PARTY_KILL" then
        f.kill = true
        Gone(now, true)
    elseif type(event) == "string" and event:sub(1, 12) == "SPELL_MISSED" then
        f.items[#f.items + 1] = AllocItem("miss", MELEE_MISS[event])
        f.misses = f.misses + 1
    elseif event == nil then f.unread = true
    end
    if #f.items > K.ITEMS then f.unread = true end
end

-- A result on the target that Detect.lua took for the player's own SPELL_DAMAGE line's.
function LG.Hit(now, flag, amount, school)
    if not On() then return end
    local f = Frame(now)
    local item = f.open
    f.open, f.lined = nil, nil
    if item and item.many then
        item.many = item.many > 1 and item.many - 1 or nil
        item = AllocItem("off", nil)
        f.items[#f.items + 1] = item
    end
    if not item then
        -- A line of a batch, told as own by its count alone (Events.lua, fwSpellCredits).
        if school == 2 then f.unread = true end
        return
    end
    if school == 1 then f.physicalIndex = f.physicalIndex and -1 or #f.items end
    if school ~= 2 then item.kind = "else"; return end
    f.hits = f.hits + 1
    item.kind = "hit"
    item.hit = { amount = amount, crit = Plain(flag) and flag == "CRITICAL", at = now, order = f.hits }
    if f.hits == 1 then Due(now) end
end

-- A cooldown's name: "C", "R", "T", "J", "j", "o:<name>" (Events.lua, HolyNamed) or "W", the totem's attack.
function LG.Name(now, name)
    if not On() then return end
    -- Holy Strike and its like are named at every press of their key, cast or not.
    if name:sub(1, 2) == "o:" and not (castAt[name] and now - castAt[name] <= K.PRESS) then return end
    local f = Frame(now)
    f.upTo = f.upTo or {}
    f.upTo[name] = #f.items
    if f.has[name] then return end
    f.has[name] = #f.names + 1
    f.names[#f.names + 1] = name
end

function LG.Cast(now, name, strike)
    if not On() or not name then return end
    local f = Frame(now)
    f.casts = f.casts or {}
    if name == "C" then f.procAfter = (f.casts.C or f.open) and -1 or #f.items end
    f.casts[name] = true
    castAt[name] = now
    if strike then f.strike = name end
end

function LG.Target(now)
    if On() then Gone(now) end
    epoch = epoch + 1
    if not On() then return end
    -- What still comes in this frame belongs to the next target.
    local f = frames[#frames]
    if f and f.at == now then f.lost = true end
end

local function Key(at, order) return at * 1000 * 32 + order end

local told = {}    -- hits of an explanation without a rival, by the same key

-- Whether one of these hits had its card, or (mark) has it now.
local function Each(p, mark)
    local hits = p.renderHits or p.hits
    if not hits then return false end
    for i = 1, p.renderHits and #hits or math.min(#hits, p.heard or #hits) do
        local hit = hits[i]
        local at, order = hit.at or (hit.frame and hit.frame.at), hit.order
        if at and order then
            if mark then shown[Key(at, order)] = at
            elseif shown[Key(at, order)] then return true end
        end
    end
    return false
end

-- Also a hit the books have explained and will show at its own deadline, or know to be no seal's.
function LG.Taken(p)
    if Each(p) then return true end
    local hits = p.renderHits or p.hits
    for i = 1, hits and #hits or 0 do
        local at, order = hits[i].at or (hits[i].frame and hits[i].frame.at), hits[i].order
        if at and order and told[Key(at, order)] then return true end
    end
    return false
end

-- These hits get their card now. False where one of them already had one: no amount is shown twice.
function LG.Claim(p)
    if Each(p) then return false end
    Each(p, true)
    return true
end

----------------------------------------------------------------------------------------------------
-- The explanations
----------------------------------------------------------------------------------------------------

-- How many hits of the sequence are the swing's own (law 5), the rest being its extra attacks' (law 6).
-- As many as possible: only what does not fit the swing is an extra attack's.
local function Body(seq, n, ctx)
    for e = 0, math.min(#ctx.extras, n) do
        local ok = true
        -- Extra attacks need not all proc. Match each hit to the earliest unused attack:
        -- a later white swing cannot rule out Command from the totem just before it.
        for k = 1, e do
            local hit = seq[n - e + k]
            if hit.seal ~= ctx.active or hit.at < ctx.extras[k].at then ok = false; break end
        end
        local c, r, changes = 0, 0, 0
        for i = 1, n - e do
            if seq[i].seal == "C" then c = c + 1 else r = r + 1 end
            if i > 1 then
                if seq[i].seal ~= seq[i - 1].seal then changes = changes + 1 end
                if seq[i].at ~= seq[1].at then ok = false end      -- law 4
            end
        end
        if ok and n - e > 0 then
            local first = seq[1]
            if first.at < ctx.at or first.item.early or first.at > ctx.at + (ctx.spell and K.SPELL or K.LATE) then ok = false end
        end
        if ok then
            if ctx.source == "C" then
                ok = c <= ctx.n and r <= (ctx.active == "R" and 1 or 0) and changes <= 1
                -- Righteousness hits with every landed swing (law 7): without its hit the group is not all here.
                if ctx.active == "R" and r == 0 and c > 0 and not (ctx.killed or ctx.cut or ctx.spared) then ok = false end
            elseif ctx.source == "R" then ok = r <= ctx.n and c <= (ctx.active == "C" and 1 or 0) and changes <= 1 and not (c == 1 and r > 0 and seq[1].seal == "C")
                -- Its copies never miss (law 7) and land before Command's own hit (law 5): that hit is never alone.
                if c == 1 and r == 0 and not ctx.uncertain then ok = false end
            elseif ctx.active == "R" then ok = c == 0 and r <= 1
            else ok = r == 0 and c <= (ctx.active == "C" and 1 or 0) end
        end
        if ok then return n - e end
    end
    return nil
end

-- Module-level backtracking solver state: zero per-call closures, in-place seen/used undo,
-- and pooled per-depth waiting/token tables.
local exCtx, exWindow, exBest, exFound, exCount, exSteps, exMaxC, exMaxR, exSeqN
local exSeq, exUsed = {}, {}
local exSeenPool, exKeepPool, exNextPool, exTokPool, exWaitTokPool = {}, {}, {}, {}, {}
local exParts, exOnly = {}, {}
local EMPTY_WAIT = {}

local function PoolTab(pool, i)
    local t = pool[i]
    if not t then t = {}; pool[i] = t
    else for k in pairs(t) do t[k] = nil end end
    return t
end

local function FrameTok(pool, i, name, at, pos, cast, strike)
    local byName = pool[i]
    if not byName then byName = {}; pool[i] = byName end
    local tok = byName[name]
    if not tok then tok = {}; byName[name] = tok end
    tok.at, tok.pos, tok.cast, tok.strike = at, pos, cast, strike
    return tok
end

local function ExAccept(cost)
    local ctx, seqN = exCtx, exSeqN
    local body = Body(exSeq, seqN, ctx)
    if not body then return end
    -- A separately confirmed proc shares the copies' frame, but never their count or sound.
    if body > 0 and exSeq[body].separate then body = body - 1 end
    if ctx.source == "R" and not ctx.uncertain then
        -- Every stored copy of Righteousness goes off (law 7).
        local r = 0
        for i = 1, body do if exSeq[i].seal == "R" then r = r + 1 end end
        if r ~= ctx.counted then cost = cost + 1 end
        if cost > exBest then return end
    end
    for i = 1, seqN do
        local e = exSeq[i]
        local tail = i > body and "+" or ""
        exOnly[i] = e.at .. ":" .. e.item.hit.order .. tail
        exParts[i] = e.at .. ":" .. e.item.hit.order .. e.seal .. tail
    end
    local key = table.concat(exParts, " ", 1, seqN)
    local only = table.concat(exOnly, " ", 1, seqN)
    if cost < exBest then exBest, exFound, exCount = cost, nil, 0 end
    if not exFound then
        local view = {}
        for i = 1, seqN do
            local e = exSeq[i]
            view[i] = { seal = e.seal, at = e.at, item = e.item }
        end
        exFound, exCount = { key = key, only = only, seq = view, body = body }, 1
    elseif exFound.key ~= key then
        exCount = exCount + 1
        if exFound.only ~= only then exFound.only = nil end
    end
end

local ExWalk, ExLine

-- A proc's own name can follow the copies and still precede its damage (law 3).
-- Require the complete named release, a physical result and the successful cast
-- between the two Holy results. Never infer the proc from its cooldown alone.
local function AfterCopies(f, j, seen)
    local ctx = exCtx
    return f.procAfter == j - 1 and f.physicalIndex == j - 1 and f.has.C and seen.R
        and ctx.active == "C" and ctx.source == "R" and not ctx.uncertain and exUsed.R == ctx.counted
end

local function SeparateCommand(f, j, seen, waiting)
    local ctx = exCtx
    if not AfterCopies(f, j, seen) or ctx.cut or ctx.killed or ctx.ground or not waiting.R
        or ctx.casts.C ~= 1 or #f.names ~= 1 or f.upTo.C ~= f.procAfter or exSeqN ~= ctx.counted
        or f.hits ~= ctx.counted + 1 or f.items[j].hit.order ~= f.hits then return false end
    for name in pairs(waiting) do if name ~= "R" then return false end end
    for name, count in pairs(ctx.casts) do if name ~= "C" and exUsed[name] ~= count then return false end end
    local totem = false
    for _, other in ipairs(ctx.window) do
        if other.misses > 0 or other.offs or other.has.T then return false end
        if other.at == waiting.R.at and other.has.W then totem = true end
        if other.at >= ctx.at and other ~= f and (other.hits > 0 or other.physicalIndex) then return false end
    end
    return totem
end

local function ExTry(i, j, f, item, kind, seen, waiting, cost, name)
    local seal = name == "C" or name == "R"
    if name == "j" or name == "W" then return end
    if seal and kind == "off" and not f.lost then return end
    if name == "R" and item.melee then return end
    -- Losing the target or seeing a miss can leave Command unanswered. That does
    -- not turn the result behind its cast into another stored copy.
    if name == "R" and kind == "hit" and AfterCopies(f, j, seen) then return end
    if kind == "miss" and name == "T" and item.melee then return end
    if kind == "hit" and seal and f.strike and seen[f.strike] then return end
    local casts = f.casts
    if kind == "hit" and f.has[name] and not seen[name] and f.misses == 0 and not (casts and casts[name]) then
        -- Law 3, for the seals and the ground: a name that stands before this one has had its hit.
        local pos = f.has[name]
        for other in pairs(seen) do
            if f.has[other] and f.has[other] > pos and not (casts and casts[other]) then return end
        end
        for p = 1, pos - 1 do
            local other = f.names[p]
            if (other == "C" or other == "R" or other == "T") and not seen[other]
                and not (casts and casts[other]) then return end
        end
    end
    local waits = not f.has[name] and waiting[name]
    local behind = 0
    if kind == "hit" and seal then
        -- Named ahead, Holy Strike still lands behind the seals (law 6).
        for _, token in pairs(seen) do if token.strike and token.at < f.at then behind = 0.5 end end
    end
    if kind == "hit" and waits and not seen[name] and f.misses == 0 and not waits.cast then
        -- Names that came ahead together keep their order as well.
        for _, token in pairs(seen) do
            if token.at == waits.at and token.pos > waits.pos and not token.cast then return end
        end
        for other, token in pairs(waiting) do
            if not seen[other] and token.at == waits.at and token.pos < waits.pos and not token.cast
                and (other == "C" or other == "R" or other == "T") then return end
        end
    end
    local ctx = exCtx
    local updateUsed = kind == "hit" or (kind == "miss" and name ~= "T")
    local prevUsedName, have
    if updateUsed then
        prevUsedName = exUsed[name]
        have = (prevUsedName or 0) + 1
        local most = name == "C" and exMaxC or name == "R" and exMaxR or name == "T" and 9 or (ctx.casts[name] or 1)
        if have > most then return end
        if name == "T" and seen.T then return end    -- the ground hits the target once
    end
    local more = behind
    -- Behind its name: only a leading name or the proc's own cast could be waiting.
    local separate = false
    if f.has[name] and j > f.upTo[name] then
        if kind ~= "hit" then return end
        if f.upTo[name] > 0 then
            if name ~= "C" or not SeparateCommand(f, j, seen, waiting) then return end
            separate = true
        end
        more = 1
    end
    -- Where names come ahead, one in the hit's own frame mostly belongs to the next.
    local markFrame = ahead > 0 and kind == "hit" and f.has[name] and not seen[name] and (seal or name == "T")
        and not (casts and casts[name]) and not exUsed[i]
    if markFrame then more = more + 1 end
    if name == "T" and ctx.ground ~= nil and (kind == "hit") ~= ctx.ground then more = more + 1
    -- A target nothing is known of: ground that hits its neighbours mostly hits it too.
    elseif name == "T" and ctx.ground == nil and kind == "off" and not seen.T then more = more + 0.25 end
    -- The ground's lines come in one frame: lines off the target between its name and this hit were its.
    if name == "T" and kind == "hit" and waits and not seen.T then
        for k = i - 1, 1, -1 do
            if exWindow[k].at < waits.at then break end
            if exWindow[k].offs then more = more + 1.25; break end
        end
    end
    -- What was named first hits first, across frames too; a cast's own name keeps no order (law 3).
    if kind == "hit" and waits and not seen[name] and not waits.cast then
        for other, token in pairs(waiting) do
            if not seen[other] and token.at < waits.at and other ~= "j"
                and not (token.cast and other:sub(1, 2) == "o:") then more = more + 0.5; break end
        end
    end
    local prevSeen = seen[name]
    if not prevSeen then
        seen[name] = waits or FrameTok(exTokPool, i, name, f.at, f.has[name], casts and casts[name], nil)
    end
    if updateUsed then exUsed[name] = have end
    local prevUsedI
    if markFrame then prevUsedI = exUsed[i]; exUsed[i] = 1 end
    local put = kind == "hit" and seal
    if put then
        exSeqN = exSeqN + 1
        local slot = exSeq[exSeqN]
        if not slot then slot = {}; exSeq[exSeqN] = slot end
        slot.seal, slot.at, slot.item, slot.separate = name, f.at, item, separate
    end
    ExLine(i, j + 1, seen, waiting, cost + more)
    if put then exSeqN = exSeqN - 1 end
    if markFrame then exUsed[i] = prevUsedI end
    if updateUsed then exUsed[name] = prevUsedName end
    if not prevSeen then seen[name] = nil end
end

-- Line j of frame i: which name it answers. seen: the names of this frame answered so far.
ExLine = function(i, j, seen, waiting, cost)
    exSteps = exSteps + 1
    if exSteps > K.STEPS or cost > exBest then return end
    local f = exWindow[i]
    local item = f.items[j]
    if not item then
        local nextWaiting
        for name, at in pairs(waiting) do
            if not seen[name] then
                if not nextWaiting then nextWaiting = PoolTab(exNextPool, i) end
                nextWaiting[name] = at
            end
        end
        local names = f.names
        for n = 1, #names do
            local name = names[n]
            local seal = name == "C" or name == "R"
            if not seen[name] and name ~= "j" and name ~= "W" and not ((f.kill or f.dead) and seal) then
                local cast = f.casts and f.casts[name] or false
                if not nextWaiting then nextWaiting = PoolTab(exNextPool, i) end
                nextWaiting[name] = FrameTok(exWaitTokPool, i, name, f.at, f.has[name], cast, f.strike == name)
                -- Left for a later frame though this one had a hit for it: only where names come beside.
                if f.hits > 0 and not cast and ahead <= 0 then cost = cost + 1 end
            end
        end
        return ExWalk(i + 1, nextWaiting or EMPTY_WAIT, cost)
    end
    local kind = item.kind
    if kind == "else" then return ExLine(i, j + 1, seen, waiting, cost) end
    local names = f.names
    for n = 1, #names do ExTry(i, j, f, item, kind, seen, waiting, cost, names[n]) end
    for name in pairs(waiting) do
        if not f.has[name] then ExTry(i, j, f, item, kind, seen, waiting, cost, name) end
    end
    -- A line off the target, another school's hit or a miss may be a spell nobody named here.
    if kind ~= "hit" then ExLine(i, j + 1, seen, waiting, cost) end
end

ExWalk = function(i, waiting, cost)
    if exSteps > K.STEPS or cost > exBest then return end
    local f = exWindow[i]
    local ctx = exCtx
    local now = f and f.at or ctx.closed
    local keep
    for name, token in pairs(waiting) do
        if now - token.at > K.LEAD then
            -- A seal's name nobody answered: this is no explanation.
            if (name == "C" or name == "R") and not (ctx.cut or ctx.killed) and token.at >= ctx.at then return end
            -- Nor did a tick reach a target that stood in the ground a second ago.
            if name == "J" or (name == "T" and ctx.ground == true) then cost = cost + 1
            elseif name == "T" and ctx.ground == nil then cost = cost + 0.25 end
        else
            if not keep then keep = PoolTab(exKeepPool, i) end
            keep[name] = token
        end
    end
    if not f then return ExAccept(cost) end
    return ExLine(i, 1, PoolTab(exSeenPool, i), keep or EMPTY_WAIT, cost)
end

local function Explain(ctx)
    exCtx, exWindow = ctx, ctx.window
    exBest, exFound, exCount, exSteps, exSeqN = 99, nil, 0, 0, 0
    exMaxC = (ctx.source == "C" and ctx.n or 0) + (ctx.active == "C" and 1 + #ctx.extras or 0)
    exMaxR = (ctx.source == "R" and ctx.n or 0) + (ctx.active == "R" and 1 + #ctx.extras or 0)
    for k in pairs(exUsed) do exUsed[k] = nil end
    ExWalk(1, EMPTY_WAIT, 0)
    local found, count, steps = exFound, exCount, exSteps
    exCtx, exWindow, exFound = nil, nil, nil
    if steps > K.STEPS then return nil, "deep" end
    if not found then return nil, "open" end
    if count > 1 then
        -- The target died within the group: whether its last hit was a copy's or the active seal's is open, that
        -- every one of them was a seal's is not. Their amounts are shown without a split (MainCard).
        if (ctx.killed or ctx.cut) and ctx.source and found.only then found.open = true; return found end
        return nil, "several"
    end
    return found
end

----------------------------------------------------------------------------------------------------
-- The cards
----------------------------------------------------------------------------------------------------

local function Family(seal)
    if type(seal) ~= "table" then return nil end
    return seal.chance and "C" or seal.echo == 1311704 and "R" or nil
end

-- /hc check: what the books said since the reload, and how this client names its hits.
function LG.CheckLines()
    if not ns.sealClass then return {} end
    local parts = {}
    for why, n in pairs(LG.count or {}) do parts[#parts + 1] = why .. "=" .. n end
    table.sort(parts)
    return { "HC sealbook: named=" .. (ahead > 0 and "ahead" or "beside") .. " "
        .. (#parts > 0 and table.concat(parts, " ") or "none") }
end

local function Note(why, detail)
    LG.count = LG.count or {}
    LG.count[why] = (LG.count[why] or 0) + 1
    ns.Trace("LEDGER", why, detail)
end

local function Card(swing, p, hits)
    p.hits, p.heard, p.inputCount = hits, p.heard or #hits, #hits
    p.count = p.count or #hits
    p.crit = false
    for i = 1, #hits do p.crit = p.crit or hits[i].crit end
    p.eventAt, p.soundAt, p.anchor, p.logProof = hits[1].at, ns.Now(), swing.anchor, swing.logProof
    p.away = swing.epoch ~= epoch or nil
    p.ledger = true
    p.generic, p.whiff = p.generic or false, p.whiff or false
    if not LG.Claim(p) then return end
    ns.Emit("seal", p)
end

local function Free(list, first, last)
    for i = first, last do
        local hit = list[i].item.hit
        if shown[Key(hit.at, hit.order)] then return false end
    end
    return true
end

local function ExtraCards(swing, found, active, due)
    if not All() then return end
    for i = found.body + 1, #found.seq do
        local entry = found.seq[i]
        if entry.at <= due and Free(found.seq, i, i) then
            local command = entry.seal == "C"
            Card(swing, { single = true, plain = not command, lone = false, silent = true, own = 0, restN = 0,
                command = command and 1 or 0, name = active.name, icon = active.icon, activeSeal = active,
                extraAttack = true }, { entry.item.hit })
            Note("extra")
        end
    end
end

local function SingleCard(swing, ctx, hits, command)
    if not All() then return "single" end
    local active = ctx.activeSeal
    -- Command's own proc comes with its cast. Without one the hit is a copy's of a release nobody counted:
    -- the amount is Command's, that it procced is not said.
    if command and not ctx.proc then
        return Card(swing, { uncounted = true, silent = true, plain = false, lone = false, sourceSeal = active,
            activeSeal = active, icon = active.icon }, hits)
    end
    return Card(swing, { single = true, lone = command, plain = not command, command = command and 1 or 0, own = 0, restN = 0,
        icon = active.icon, name = not command and active.name or nil, sourceSeal = ctx.sourceSeal, activeSeal = active }, hits)
end

local function MainCard(swing, ctx, found)
    local active, source = ctx.activeSeal, ctx.sourceSeal
    local c, r, first = {}, {}, nil
    local hits = {}
    for i = 1, found.body do
        local entry = found.seq[i]
        first = first or entry.seal
        hits[i] = entry.item.hit
        local list = entry.seal == "C" and c or r
        list[#list + 1] = entry.item.hit
    end
    local db = ns.db
    if found.open then
        -- "kill" only with the target itself seen dead: a kill line names nobody (Detect.lua, targetDead).
        local dead = swing.record and swing.record.targetDead == true
        return Card(swing, { kill = dead or nil, uncounted = not dead or nil, silent = true, plain = false,
            lone = false, sourceSeal = source, activeSeal = active, icon = source.icon, unsealed = All() or nil }, hits)
    end
    if ctx.source == "C" then
        -- The denominator is Detect.lua's count of stored copies. More that landed prove it short (a copy
        -- stored unseen): then no number of stored copies is claimed.
        local stacks = not ctx.uncertain and #c <= ctx.counted and ctx.counted or nil
        if #c == 0 then
            -- Silent copies: Righteousness beside them shows that the swing landed.
            -- A single copy that stayed silent, or a target Righteousness killed first: no event, its own hit's card.
            if ctx.killed or (stacks and stacks < 2) then return SingleCard(swing, ctx, hits, false) end
            if not (stacks and db.whiff) then return "silent" end
            return Card(swing, { command = 0, stacks = stacks, whiff = true, restN = 1, rest = active.icon, own = 0,
                icon = source.icon, sourceSeal = source, activeSeal = active, exactSplit = true, unsealed = All() or nil }, hits)
        end
        local render = {}
        for i = 1, #c do render[i] = c[i] end
        for i = 1, #r do render[#render + 1] = r[i] end
        local p = { command = #c, stacks = stacks, restN = #r, rest = #r > 0 and active.icon or nil, own = 0,
            icon = source.icon, sourceSeal = source, activeSeal = active, exactSplit = true, unsealed = All() or nil,
            renderHits = render, restFirst = first == "R", ownFirst = first == "C", plain = false, lone = false }
        p.hits, p.soundAt, p.logProof = hits, ns.Now(), swing.logProof
        ns.QueueSound("seal", p)
        -- "Show releases from 2 or 3 on" hides the card, never the sound (Locale.lua).
        if #c < (db.minProcs or 1) then LG.Claim(p); return "minimum" end
        return Card(swing, p, hits)
    elseif ctx.source == "R" then
        if #r == 0 then return SingleCard(swing, ctx, hits, true) end
        local render = {}
        for i = 1, #r do render[i] = r[i] end
        for i = 1, #c do render[#render + 1] = c[i] end
        return Card(swing, { command = #c, own = #c, restN = 0, rest = #c > 0 and active.icon or nil, plain = true,
            lone = false, icon = source.icon, name = source.name, sourceSeal = source, activeSeal = active,
            exactSplit = true, unsealed = All() or nil, renderHits = render, restFirst = first == "R", ownFirst = first == "C" }, hits)
    end
    if #hits ~= 1 then return "none" end
    if ctx.spell then
        if not All() then return "single" end
        local command = ctx.active == "C"
        return Card(swing, { single = true, plain = not command, lone = false, silent = true, own = 0, restN = 0,
            command = command and 1 or 0, name = active.name, icon = active.icon, activeSeal = active, extraAttack = true }, hits)
    end
    return SingleCard(swing, ctx, hits, ctx.active == "C")
end

local ctxScratch = { extras = {}, window = {}, casts = {} }
local extraSlotPool = {}
local function SortExtraAt(a, b) return a.at < b.at end

local function AddExtra(extras, at)
    local i = #extras + 1
    local slot = extraSlotPool[i]
    if not slot then slot = {}; extraSlotPool[i] = slot end
    slot.at = at
    extras[i] = slot
end

-- The totem and the copies can be named together before the swing. Only
-- credit the actual physical hit after all copies, followed by a distinct
-- Command cast and hit. The early name alone could belong to Judgement.
local function EarlyTotem(ctx, lead)
    if ctx.active ~= "C" or ctx.source ~= "R" or ctx.uncertain or ctx.cut or ctx.killed
        or ctx.ground or ctx.casts.C ~= 1 then return end
    for name in pairs(ctx.casts) do if name ~= "C" and name ~= "J" then return end end
    local landed, proc, command
    for _, f in ipairs(ctx.window) do
        if f.misses > 0 or f.offs or f.has.T or (f ~= lead and (f.has.W or f.has.R)) then return end
        if f.at >= lead.at and (f.has.J or (f.casts and f.casts.J)) then return end
        if f.physicalIndex then
            local prior = f.items[f.physicalIndex - 1]
            if landed or f.at < ctx.at or f.at - lead.at > K.LEAD or not prior or not prior.hit
                or prior.hit.order ~= ctx.counted or f.hits ~= ctx.counted then return end
            landed = f.at
        end
        if f.procAfter then
            if not landed or f.at <= landed or f.procAfter ~= 0 or not f.has.C then return end
            proc = f.at
        end
        if f.at >= ctx.at and f.at ~= landed and f.hits > 0 then
            if not proc or command or f.hits ~= 1 or f.at - proc > K.LEAD then return end
            command = f.at
        end
    end
    if command then return landed end
end

local function Context(swing)
    local record = swing.record
    local active = record and (record.activeSeal or record.seal) or swing.seal
    if record and record.echo and active and record.echo ~= active.echo then return nil, "echo" end
    local actFam = Family(active)
    -- A seal without damage of its own (Light, Wisdom) still sets off the copies of the one before.
    if not actFam and active and not active.always then actFam = "-" end
    if not actFam then return nil, "seal" end
    local release = record and record.discharge
    local srcFam, srcSeal, counted, uncertain, nCopies = nil, nil, nil, nil, 0
    if release and (release.seal.chance or release.seal.always) then
        srcFam, srcSeal = Family(release.seal), release.seal
        if not srcFam then return nil, "seal" end
        if srcFam == actFam then srcFam, srcSeal = nil, nil
        else counted, uncertain, nCopies = release.n, release.uncertain, 3 end
    end
    local ctx = ctxScratch
    local extras, window, casts = ctx.extras, ctx.window, ctx.casts
    for i = #extras, 1, -1 do extras[i] = nil end
    for i = #window, 1, -1 do window[i] = nil end
    for k in pairs(casts) do casts[k] = nil end
    ctx.at, ctx.active, ctx.activeSeal = swing.at, actFam, active
    ctx.source, ctx.sourceSeal, ctx.counted, ctx.uncertain, ctx.n = srcFam, srcSeal, counted, uncertain, nCopies
    ctx.closed, ctx.spell, ctx.ground = ns.Now(), swing.spell, swing.ground
    ctx.cut, ctx.killed, ctx.proc, ctx.spared = nil, nil, nil, nil
    for i = 1, #swing.extras do AddExtra(extras, swing.extras[i]) end
    local last = swing.extras[#swing.extras] or swing.at
    local winN, early = 0, nil
    for fi = 1, #frames do
        local f = frames[fi]
        if f.at >= swing.at - K.CAST and f.casts then
            for name in pairs(f.casts) do casts[name] = (casts[name] or 0) + 1 end
        end
        local mine = f.at >= swing.at - K.LEAD and f.at <= last + K.TAIL and not (swing.next and f.at > swing.next)
        if mine and f.epoch > swing.epoch then ctx.cut = true; mine = false end
        if mine and f.epoch == swing.epoch then
            if f.unread then return nil, "unread" end
            if f.kill then ctx.killed = true end
            f.dead = ctx.killed
            if f.casts and f.casts.C then ctx.proc = true end
            local items = f.items
            local hasOff = false
            for ii = 1, #items do
                local it = items[ii]
                if it.kind == "miss" and not it.melee then ctx.spared = true
                elseif it.kind == "off" then hasOff = true end
            end
            if f.lost then ctx.cut = true end
            if f.has.W and not swing.spell and #extras < 3 then
                if f.at >= swing.at then AddExtra(extras, f.at)
                elseif f.has.R then early = f end
            end
            f.offs = hasOff
            winN = winN + 1
            window[winN] = f
        end
    end
    if early and #extras < 3 then
        local at = EarlyTotem(ctx, early)
        if at then AddExtra(extras, at) end
    end
    if #extras > 1 then table.sort(extras, SortExtraAt) end
    return ctx
end

local function HasUnshownHit(swing)
    local last = swing.extras[#swing.extras] or swing.at
    local hi = last + K.TAIL
    local nxt, atS, epS = swing.next, swing.at, swing.epoch
    for i = 1, #frames do
        local f = frames[i]
        local fat = f.at
        if fat >= atS and fat <= hi and (not nxt or fat <= nxt) and f.epoch == epS and f.hits > 0 then
            local items = f.items
            for j = 1, #items do
                local item = items[j]
                local hit = item.hit
                if hit and not item.early and not shown[Key(hit.at, hit.order)] then
                    return true
                end
            end
        end
    end
    return false
end

local function Judge(swing)
    if not On() or not ns.ProcsOn() then return end
    if not HasUnshownHit(swing) then return end
    if swing.logProof ~= nil and ns.LogStatus and ns.LogStatus(swing.logProof) ~= nil then return end
    -- Another source of Holy hits (Eye for an Eye, Holy Shield, gear): not told apart by a name.
    if ns.ReactiveHolyRisk and ns.ReactiveHolyRisk() then return end
    local ctx, why = Context(swing)
    if not ctx then Note(why); return end
    local found
    found, why = Explain(ctx)
    if not found then Note(why); return end
    for wi = 1, #ctx.window do
        local f = ctx.window[wi]
        if f.at >= swing.at and f.hits > 0 then
            local items = f.items
            for ii = 1, #items do
                local item = items[ii]
                if item.hit and not item.early then told[Key(item.hit.at, item.hit.order)] = f.at end
            end
        end
    end
    if #found.seq == 0 then return end
    -- A hit is shown at its own deadline, never before: what comes until then may still speak against it.
    -- Nothing more comes on a target that is gone (law 4): its killing blow is shown at once.
    local due = ns.Now() - (swing.gone and 0 or K.DUE - 0.002)    -- gone: judged by a timer, that frame is over
    if found.body > 0 and found.seq[1].at <= due and Free(found.seq, 1, found.body) then
        -- The hits are one batch (law 4). Only a target lost in their very frame, with lines behind it that
        -- have no result, may have cost some of them; losing it later cannot.
        local whole = true
        for wi = 1, #ctx.window do
            local f = ctx.window[wi]
            if f.at == found.seq[1].at and f.lost then
                local items = f.items
                for ii = 1, #items do if items[ii].kind == "off" then whole = false; break end end
            end
        end
        if whole then
            why = MainCard(swing, ctx, found)
            Note(why or "card")
        else
            for i = 1, found.body do
                local hit = found.seq[i].item.hit
                told[Key(hit.at, hit.order)] = nil
            end
            Note("lost")
        end
    end
    ExtraCards(swing, found, ctx.activeSeal, due)
end

-- Detect.lua is about to show a group: what the books explain without doubt goes first, and that group is
-- then taken. In its own reckoning a tick of the ground beside the seals passes for one of their copies.
function LG.First()
    for i = math.max(1, #swings - 1), #swings do Judge(swings[i]) end
end

-- One frame behind the deadline: Detect.lua's timer of the same hit has had its turn.
function Due(now)
    local swing = swings[#swings]
    if not swing or swing.epoch ~= epoch or now - ((swing.extras[#swing.extras]) or swing.at) > K.TAIL then return end
    local owner = swings
    ns.After(K.DUE, function()
        ns.After(0, function() if swings == owner then Judge(swing) end end)
    end)
end

-- The target died or was left: read the books as soon as this frame is over. A kill line names no target;
-- the target itself has to be dead then.
function Gone(now, kill)
    local swing = swings[#swings]
    if not swing or swing.epoch ~= epoch or now - swing.at > K.TAIL + K.LEAD then return end
    local owner = swings
    ns.After(0, function()
        if swings ~= owner or swing.gone then return end
        if kill and swing.epoch == epoch then
            local ok, dead = pcall(_G.UnitIsDead or function() end, "target")
            if not (ok and Plain(dead) and dead == true) then return end
        end
        swing.gone = now
        Judge(swing)
    end)
end

-- The ground's last tick a second ago tells whether the target stands in it. Asked as the swing begins: its frame is
-- dropped before a hit named late is read.
local function Ground(at)
    local ground
    for i, f in ipairs(frames) do
        if f.has.T and f.epoch == epoch and f.at >= at - 1.15 and f.at <= at - 0.6 then
            ground = f.hits > 0
            -- Named ahead, the tick lands in one of the next frames (law 2).
            for k = i + 1, #frames do
                if frames[k].at - f.at > K.LEAD then break end
                if frames[k].hits > 0 then ground = true end
            end
        end
    end
    return ground
end

local function Open(now, record, seal)
    for at, when in pairs(shown) do if now - when > 5 then shown[at] = nil end end
    for at, when in pairs(told) do if now - when > 5 then told[at] = nil end end
    while #swings >= 4 do table.remove(swings, 1) end
    local swing = { at = now, epoch = epoch, record = record, seal = seal, extras = {}, ground = Ground(now),
        anchor = record and record.anchor or (ns.CaptureMessageAnchor and ns.CaptureMessageAnchor()),
        logProof = ns.CaptureLogProof and ns.CaptureLogProof() }
    swings[#swings + 1] = swing
    return swing
end

function LG.Swing(now, record, seal)
    if not On() then return end
    local f = Frame(now)
    local last = swings[#swings]
    if last and not last.spell and now - last.at <= K.CHAIN and last.epoch == epoch then
        last.extras[#last.extras + 1] = now
        return
    end
    if last then last.next = now end
    -- What this frame already holds came before the swing: another attack's.
    for i = 1, #f.items do if f.items[i].hit then f.items[i].early = true end end
    Open(now, record, seal)
end

-- Windfury Totem set off by Holy Strike or Judgement, no swing near by: its one seal hit (law 6).
function LG.Totem(now, seal)
    if not On() or not seal then return end
    local last = swings[#swings]
    if last and (now - last.at <= K.TAIL or (last.spell and now == last.at)) and last.epoch == epoch then return end
    if last then last.next = now end
    Open(now, nil, seal).spell = true
end
