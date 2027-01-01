-- TwistJudge.lua: what Judgement says on the twist tile. It has no field of its own: how long it still cools the action bar
-- tells; what that does not tell is under which seal to press it.
--   JUDGE           the last chance before the switch: ready, in range, the seal that is up is the one to judge with, and all
--                   its copies are stored. It comes before TWIST and holds that up by nothing (no global cooldown); after the
--                   switch it would have to wait for the switch back. Earlier the tile keeps quiet: that Judgement is ready the action bar tells.
--   JUDGE, gray     all copies are stored and Judgement is ready in a moment, early enough before the next swing to judge and
--                   switch: how long still. Told once, as the last copy lands; where it does not fit, TWIST stands at once.
--   struck out      ready, but not under this seal: the tile's picture is Judgement crossed out while the head still tells the
--                   twist. At TWIST the seal to put up stands there again.
--   a seal's name   the debuff's seal (the Crusader at the pull) has been judged: this one now. Every swing until then
--                   stores no copy.
-- Judgement does not use the seal up in Forever and unleashes the one that is up. Command's hits harder: it takes its
-- crit from the melee table and sets off what a melee hit does. So under Righteousness it waits while the switch back is
-- at most one swing away (all of 3 / 1); further off it is free (3 / 2 and 3 / 3 as the seal goes up), since waiting two
-- swings costs more than it brings: nothing is said. Under Fury never: that Judgement taunts.
-- wowsims/forever of December 2026, 20,000 fights each, against "judge whenever it is ready": +0.8 % at 3 / 1,
-- +0.2 % at 3 / 2, +0.4 % at 3 / 3. Holding Command for a Judgement that is still cooling loses to switching at once.
-- What it is told by, all plain in a fight: the player's own casts (which seal is up, Judgement's cast), PLAYER_SWING,
-- C_Spell.GetSpellCooldown's isActive (S.Ready) and IsSpellUsable. No aura is read in a fight; the copies are counted
-- by the swings since the seal went up.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
local T = ns.Twist
if not (S and T) then return end
local Plain = ns.Plain

local TJ = {}
ns.TwistJudge = TJ

local C = {
    TICK = 0.05,
    CD = 10,           -- 20271; Improved Judgement (25956, two ranks) takes 1 or 2 s off
    SEAL_TIME = 30,    -- every seal's own time
    MAIN_HAND = 0,     -- Enum.PlayerSwingType.MainHand
    GAP = 0.25,        -- so long after the blow that makes the switch back due its TWIST lies under the game's tile
    SOON = 1.5,        -- so long after the last copy Judgement is still waited for
    REACT = 1,         -- what judging and switching need before the next swing: from then on it is the switch alone
    HEARD = 30,        -- so long after a copy it told the detection's word for a miss is taken
    LATE = 0.3,        -- so long past its time the client may take to call it ready
    WAIT_SWINGS = 1,   -- so many swings short of the switch back, Judgement waits for it
    EXTRA = 0.3,       -- a swing this soon after another is an extra attack, which stores no copy
    FRESH = 1,         -- a seal's own cast is believed over the aura for so long
    SPELL = 20271,
    VENGEANCE = 20050,
    ZOOM = 0.15,       -- cut off all round, as every field's icon: what is left of 64 is brought down by half, not by two thirds
    FADE = 0.2,        -- in and out, seconds
    ECHO = 15,         -- how long stored copies keep
}
TJ.C = C

S.Text({
    TWIST_JUDGE = { "Judgement", "Richturteil" },
    TWIST_JUDGE_TIP = {
        "JUDGE right before the twist: judge first, then switch. Crossed out means wait for the switch back.",
        "JUDGE kurz vor dem Twist: erst richten, dann wechseln. Durchgestrichen heißt: auf den Wechsel zurück warten.",
    },
    SEC_BAR = { "On the Bar", "In der Leiste" },
    TWIST_JUDGE_HINT = { "", "" },
})

S.WatchKnown("judgement")
S.Watch("judgement", C.CD).offGCD = true

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    PLAYER_SWING = true, PLAYER_EQUIPMENT_CHANGED = true,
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

local st = { seal = nil, sealEnds = nil, stored = 0, judged = false, linger = false, whole = nil, state = nil, why = "-" }
TJ.state = st

local Num = S.Num

-- The pattern's two sides for Judgement: the seal to judge with, the one not to, and how many copies of that one the
-- switch back waits for; last how many of the first the switch away does. Nil where the pattern has neither Command nor Righteousness beside Fury.
local function Sides(db)
    local a, b = db.twistA or "command", db.twistB or "righteousness"
    if a == b then return nil end
    local good = (a == "command" or b == "command") and "command"
        or ((a == "righteousness" and b == "fury") or (a == "fury" and b == "righteousness")) and "righteousness" or nil
    if not good then return nil end
    local bad, at = b, db.twistAtB
    if b == good then bad, at = a, db.twistAtA end
    if bad ~= "righteousness" and bad ~= "fury" then bad = nil end
    return good, bad, tonumber(at) or 3, tonumber(good == a and db.twistAtA or db.twistAtB) or 3
end

-- "on", or why Judgement cannot be told.
local function Why()
    local db = ns.db
    if not db or db.twistJudge == false then return "option:twistJudge" end
    if not (ns.ClassDisplaysOn() == true and ns.TwistOn ~= nil and ns.TwistOn() == true) then return "tileOff" end
    if not Sides(db) then return "pattern:noCommand" end
    return "on"
end
local function On() return Why() == "on" end
TJ.Shows = On
-- The row itself, with Judgement or without it.
local function RowOn()
    local db = ns.db
    return db ~= nil and ns.ClassDisplaysOn() == true and ns.TwistOn ~= nil and ns.TwistOn() == true
        and (db.twistA or "command") ~= (db.twistB or "righteousness")
end
local function BarUp() return RowOn() and (S.inCombat == true or st.linger == true) end

function m.State()
    local why = Why()
    return why == "on", why ~= "on" and why or nil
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

-- A seal of neither side that has been judged: its work is done. Never Fury, a tank's own.
local function Done(db)
    return st.judged and st.seal ~= nil and st.seal ~= "fury" and st.seal ~= (db.twistA or "command")
        and st.seal ~= (db.twistB or "righteousness")
end
-- The copies stored are still up: the game's tile stands with them after a fight, and the row with it.
local function Echoes(now)
    return T.EchoUp() and now < (st.lastSwing or 0) + C.ECHO
end
-- The copies of the seal that is up, for all that is said of Judgement: where the detection has told its own count for this
-- seal since it went up, that one; else the swings, less those it has told to have missed. No word from it is no miss.
local function Stored(now)
    local told = T.copies
    if told and told.key == st.seal and told.at >= (st.castAt or 0) and now - told.at <= C.ECHO then return told.count end
    return st.stored
end
function ns.OnSwingMissed(at)
    -- Where no blow of the player's is heard at all, every one looks missed.
    if not T.heardAt or at - T.heardAt > C.HEARD then return end
    if st.lastSwing and st.counted and math.abs(at - st.lastSwing) < 0.05 then
        st.stored, st.counted = math.max(0, st.stored - 1), false
    end
end
-- The state, nil where there is no fight, and why.
local function Decide(now)
    if not On() then return nil, "off" end
    if not S.inCombat and not st.linger then return nil, "noFight" end
    if S.Knows("judgement") ~= true then return nil, "unlearned" end
    local good, bad, at = Sides(ns.db)
    local seal = st.seal
    if not seal or not st.sealEnds or now >= st.sealEnds then return "wait", "noSeal" end
    if Done(ns.db) then return "seal", "judged" end
    local why = seal == good and "seal" or "debuff"
    if seal == bad then
        local short = math.max(0, at - Stored(now))
        if seal == "fury" then return "no", "taunts" end
        if short <= C.WAIT_SWINGS then return "no", short > 0 and "swing" or "switch" end
        why = "switchFar"
    elseif seal == "fury" then
        return "wait", "otherSeal"
    end
    if S.Usable("judgement") ~= true then return "wait", "unusable" end
    local ready = S.Ready("judgement")
    if ready ~= "ready" then return "wait", ready == "cooling" and "cooling" or "cdUnread" end
    return "go", why
end
-- How long the last chance is still waited for, nil where it is not: from the last copy on Judgement comes within SOON and
-- leaves REACT before the next swing. Both by the clock, so the answer does not turn round between two swings.
local function Soon(now)
    if st.state ~= "wait" or st.why ~= "cooling" or not (st.lastSwing and st.swingEnd) then return nil end
    local good, _, _, own = Sides(ns.db)
    if st.seal ~= good or Stored(now) < own then return nil end
    local left = S.CooldownLeft("judgement", now)
    if left then st.readyAt = now + left end
    local at = st.readyAt
    if not at or at < st.lastSwing or now > at + C.LATE then return nil end
    if at > st.lastSwing + C.SOON or at > st.swingEnd - C.REACT or now > st.swingEnd - C.REACT then return nil end
    return math.max(0, at - now)
end
-- Too close to the next swing to judge first and still switch in time: the tile's own TWIST takes over, and it stays until
-- that swing. With no swing told yet, or one long due, the blow can come at any moment.
local function TooLate(now)
    return st.swingEnd ~= nil and now > st.swingEnd - C.REACT
end
-- What the tile says of it (T.PaintJudgeFace): "judge", "no", the pattern's seal that is to be put up, or nothing.
local function Says()
    local state = st.state
    if state == "go" then
        -- A debuff's seal is there to be judged. The pattern's own only once the twist is due.
        local _, _, _, own = Sides(ns.db)
        local due = st.why == "debuff" or st.why == "seal" and Stored(ns.Now()) >= own and not TooLate(ns.Now())
        return due and S.InRange("judgement") == true and "judge" or nil
    end
    if state == "seal" then return (Sides(ns.db)) end
    if state == "wait" and S.InRange("judgement") == true then
        local left = Soon(ns.Now())
        if left then return "soon", left end
    end
    -- Struck out only where a press would go off, and not over the seal to twist to.
    if state == "no" and st.why ~= "switch" and S.Usable("judgement") == true and S.Ready("judgement") == "ready" then
        local _, _, at = Sides(ns.db)
        if Stored(ns.Now()) < at then return "no" end
    end
end

-- ---------------------------------------------------------------------------------------------
-- The row's own frames. Under the game's tile lies an empty one of the addon's own, as high and as wide: the game draws its
-- tile only once a copy is stored, and until the first swing the band had a hole there. What the game draws covers it. Over
-- both what Judgement says, at the right Vengeance's place. Built and placed out of a fight; in one only alphas change, and
-- the words and pictures of the addon's own.
-- ---------------------------------------------------------------------------------------------
local ground, veng
local grounds = {}      -- the empty tile by look and pattern
local function Icon()
    local ok, icon = pcall(C_Spell.GetSpellTexture, C.SPELL)
    return ok and Plain(icon) and icon or nil
end
-- The picture, off the pixel grid as every icon of the HUD. No texture is set where none is known, and no filter is asked
-- for: a version with the trilinear one, a clipping frame and bands of no width took the client down as it loaded.
local function Picture(parent)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetTexCoord(C.ZOOM, 1 - C.ZOOM, C.ZOOM, 1 - C.ZOOM)
    ns.UI.Unsnap(t)
    return t
end
local function Show(t, icon) if icon then t:SetTexture(icon) end end
-- How far the row reaches from the tile's middle to the right with Vengeance, and its top; in screen units.
function TJ.Reach()
    local scale, w, h = ns.TwistScale(), T.Size()
    local x, y = T.MainPlace(scale)
    return x + (w / 2 + T.RowGap() + T.Fields().v) * scale, y + h / 2 * scale
end
-- In and out softly: each of the two goes its own way to where it is wanted.
local fader = CreateFrame("Frame")
fader:Hide()
local function Step(f, elapsed)
    if not f or f.at == f.want then return true end
    local by = elapsed / C.FADE
    f.at = f.want > f.at and math.min(f.want, f.at + by) or math.max(f.want, f.at - by)
    f:SetAlpha(f.at)
    return f.at == f.want
end
fader:SetScript("OnUpdate", function(_, elapsed)
    local a, b = Step(ground, elapsed or 0), Step(veng, elapsed or 0)
    if a and b then fader:Hide() end
end)
TJ.fader = fader
local function Want(f, on, now)
    if not f then return end
    f.want = on and 1 or 0
    f.at = f.at or 0
    if now then
        f.at = f.want
        f:SetAlpha(f.at)
    elseif f.at ~= f.want then
        fader:Show()
    end
end
local function Say()
    local left
    st.says = nil
    if S.inCombat and st.state ~= nil and On() then st.says, left = Says() end
    local f = ground and rawget(ground, "judge")
    if f then T.PaintJudgeFace(f, st.says, Icon(), left) end
end
-- The gap between the old copies and the new one (T.GapFace): only under the seal that is switched back from.
local function Gap(now)
    local f = ground and rawget(ground, "gap")
    if not f then return end
    local good, bad, at = Sides(ns.db)
    local on = S.inCombat == true and good ~= nil and bad ~= nil and st.seal == bad and st.lastSwing ~= nil
        and now - st.lastSwing <= C.GAP and Stored(now) >= at
    if f.on ~= on then f.on = on; f:SetAlpha(on and 1 or 0) end
end
function TJ.Place()
    if S.Locked() then return end
    local host = _G.HIVECombatTwist
    if not host or not RowOn() then
        Want(ground, false, true)
        Want(veng, false, true)
        ground = nil
        return
    end
    local key = T.EmptyKey()
    if ground and ground ~= grounds[key] then Want(ground, false, true) end
    if not grounds[key] then
        local g = T.Sample(host, "empty", { seal = false, veng = false })
        g:SetPoint("CENTER", host, "CENTER", 0, 0)
        g:SetFrameLevel(math.max(1, host:GetFrameLevel()))
        -- Between the seal's display and the tile: there while the tile is, in a fight and as its copies run out after it.
        g.seam = T.Seam(g)
        g.seam:SetFrameLevel(T.SeamLevel(host))
        grounds[key] = g
    end
    ground = grounds[key]
    if ground.Refit then ground.Refit() end
    T.PlaceSeam(ground.seam, host)
    TJ.ground = ground
    local good = Sides(ns.db)
    if good and not rawget(ground, "gap") then ground.gap = T.GapFace(ground, good) end
    local gap = rawget(ground, "gap")
    -- A missed blow leaves SWING over the gap. It can cover only an inset highlight.
    if gap then
        local kind = T.GlowKind()
        gap.ready.glow(kind == "proc" and "rim" or kind, ns.db.twistGlowColor)
    end
    -- What Judgement says over the tile, there while its ground is.
    ground.judge = rawget(ground, "judge") or T.JudgeFace(ground, host)
    local _, _, at = Sides(ns.db)
    T.DressJudgeFace(ground.judge, host, at == 1)
    Say()
    Want(ground, BarUp(), true)
    -- Vengeance's place, gray until the game draws the buff over it.
    if not veng then
        veng = CreateFrame("Frame", nil, host)
        veng:SetFrameLevel(math.max(1, host:GetFrameLevel()))
        veng.cell = S.Kit().Cell(veng)
        local icon = Picture(veng)
        icon:SetPoint("TOPLEFT", 1, -1)
        icon:SetPoint("BOTTOMRIGHT", -1, 1)
        icon:SetDesaturated(true)
        icon:SetVertexColor(S.TILE.WAIT_SHADE, S.TILE.WAIT_SHADE, S.TILE.WAIT_SHADE)
        veng.icon = icon
        TJ.vengeance = veng
    end
    local ok, buff = pcall(C_Spell.GetSpellTexture, C.VENGEANCE)
    Show(veng.icon, ok and Plain(buff) and buff or nil)
    S.Kit().JoinLeft(veng.cell, veng, T.PlaceVengeance(veng, host))
    veng.docked = ns.RetShock ~= nil and ns.RetShock.TwistDocked ~= nil and ns.RetShock.TwistDocked()
    Want(veng, BarUp() and veng.docked, true)
end
-- On a sample tile: struck out after the switch, or the mode given (T.PaintJudgeFace).
function TJ.Sample(tile, state, mode)
    mode = mode or state == "swing" and "no" or nil
    if not mode then return end
    local _, _, at = Sides(ns.db)
    tile.judge = rawget(tile, "judge") or T.JudgeFace(tile, tile)
    T.DressJudgeFace(tile.judge, tile, at == 1)
    T.PaintJudgeFace(tile.judge, mode, Icon())
    tile.judge:Show()
    return tile.judge
end

-- The twist card with all it says, one word at a time: a face for each, made as it is first shown.
S.Words("seals", {
    { face = "build", palette = "wait", state = function() return T.ShortName(T.SealByKey(ns.db.twistA)) end,
        "Keep hitting with this seal. The marks count your stored copies.",
        "Schlag mit diesem Siegel weiter. Die Striche zählen deine gespeicherten Kopien." },
    { face = "judge", palette = "twist", state = "JUDGE", when = function() return ns.db.twistJudge ~= false and Sides(ns.db) ~= nil end,
        "All copies are stored. Judge first, then switch.", "Alle Kopien sind gespeichert. Erst richten, dann wechseln." },
    { usual = true, face = "ready", palette = "twist", state = "TWIST", "Switch to the seal in the picture. The number shows how long your copies still last.",
        "Wechsle auf das Siegel im Bild. Die Zahl zeigt, wie lange deine Kopien noch halten." },
    { face = "swing", palette = "wait", state = function() return T.ShortName(T.SealByKey(ns.db.twistB)) end, when = function() return (ns.db.twistAtB or 3) > 1 end,
        "You've switched and stay on this seal. Its own copies count from zero.",
        "Du hast gewechselt und bleibst auf diesem Siegel. Seine Kopien zählen ab null." },
    { face = "swing", palette = "swing", state = "SWING", when = function() return (ns.db.twistAtB or 3) <= 1 end, "You've switched. Your next hit sets off the stored copies.",
        "Du hast gewechselt. Dein nächster Treffer löst die gespeicherten Kopien aus." },
})
function TJ.WordSample(parent)
    local f = CreateFrame("Frame", nil, parent)
    local faces, said = {}, nil
    local function Face(d)
        -- Staying on the other seal looks different from a single blow with it (T.Sample): one face for each.
        local key = d.face == "swing" and (ns.db.twistAtB or 3) > 1 and "stay" or d.face
        local face = faces[key]
        if face then face:RefreshTile() else
            face = T.Sample(f, d.face == "judge" and "ready" or d.face, { reusable = true })
            face:SetPoint("CENTER")
            faces[key] = face
        end
        if d.face == "judge" then TJ.Sample(face, "ready", "judge") end   -- over the tile that is ready, as in a fight
        if face.SetGlow then face:SetGlow(T.GlowKind(), ns.db.twistGlowColor) end
        return face
    end
    function f.Refresh()
        local at = Face(said or S.WORDS.seals[3])
        for _, face in pairs(faces) do face:SetShown(face == at) end
        f.at = at
        f:SetSize(at:GetWidth(), at:GetHeight())
    end
    function f.Say(d) said = d; f.Refresh() end
    -- What stands beside the card: the seal's display and Vengeance.
    function f.Extent() return f.at.Extent() end
    f.Refresh()
    return f
end

-- ---------------------------------------------------------------------------------------------
-- The lock, for whoever has the macros for it: a button of the game's secure kind that casts Judgement, clicked by the player's own macro
-- (/click HIVECombatJudge). As it is clicked, a snippet in the game's restricted environment may refuse the click.
-- It cannot ask for the seal that is up: the macros of the two seals tell it, with a click of their own ("lock" under
-- Righteousness, "free" under Command). That is the key pressed, not the cast: a seal pressed in the global cooldown is
-- told a moment early. Out of a fight the seal that is really up is set, so that the Judgement that begins one is held
-- back as well. With Shift it always judges.
-- Every paladin has the button, so that such a macro still judges in another pattern or spec.
-- ---------------------------------------------------------------------------------------------
local lock = { why = "-" }
TJ.lock = lock
lock.SNIPPET = [[
    if button == "lock" or button == "free" then
        owner:SetAttribute("locked", button == "lock")
        owner:SetAttribute("told", true)
        return false
    end
    if owner:GetAttribute("on") and owner:GetAttribute("locked") and not IsShiftKeyDown() then
        return false
    end
]]
-- A second one beside it (/click HIVECombatFill): Hammer of Wrath and Exorcism by turns, one with each press. A macro
-- cannot fall through from one to the other: the game takes only the first cast with a global cooldown a press.
lock.FILL = [[
    local turn = owner:GetAttribute("turn") == 1 and 2 or 1
    owner:SetAttribute("turn", turn)
    self:SetAttribute("spell", owner:GetAttribute("fill" .. turn))
]]
local function SpellName(id)
    local ok, name = pcall(C_Spell.GetSpellName, id)
    return ok and Plain(name) and type(name) == "string" and name ~= "" and name or nil
end
local function LockWhy()
    if not On() then return "field:" .. Why() end
    local good, bad, at = Sides(ns.db)
    if good ~= "command" or bad ~= "righteousness" or at > C.WAIT_SWINGS then return "pattern" end
    return "on"
end
local function BuildLock()
    if type(_G.SecureHandlerWrapScript) ~= "function" then lock.failed = "noSecureHandler"; return end
    local ok, err = pcall(function()
        local owner = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
        local function Button(name, snippet)
            local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
            b:SetSize(1, 1)
            b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
            b:SetAlpha(0)
            b:EnableMouse(false)
            b:RegisterForClicks("AnyUp")
            b:SetAttribute("useOnKeyDown", false)
            b:SetAttribute("type", "spell")
            _G.SecureHandlerWrapScript(b, "OnClick", owner, snippet)
            return b
        end
        lock.owner, lock.button = owner, Button("HIVECombatJudge", lock.SNIPPET)
        lock.fill = Button("HIVECombatFill", lock.FILL)
    end)
    if not ok then
        lock.failed = "refused"
        S.Fail(m, err)
    end
end
local function SyncLock()
    if S.Locked() then lock.pending = true; return end
    lock.pending = false
    if not lock.button and not lock.failed then BuildLock() end
    lock.why = lock.failed or LockWhy()
    if not lock.button then return end
    lock.button:SetAttribute("spell", SpellName(C.SPELL))
    lock.owner:SetAttribute("fill1", SpellName(24275))
    lock.owner:SetAttribute("fill2", SpellName(879))
    lock.owner:SetAttribute("on", lock.why == "on")
    lock.owner:SetAttribute("locked", st.seal == "righteousness")
end
TJ.SyncLock = SyncLock
local errors = 0
local function Update()
    local now = ns.Now()
    -- A pause between two pulls: the copies of the last fight have run out.
    if st.lastSwing and now - st.lastSwing > C.ECHO then st.stored = 0 end
    local ok, state, why = pcall(Decide, now)
    if not ok then
        errors = errors + 1
        S.Fail(m, state)
        state, why = nil, "error"
    end
    if why ~= st.why then
        st.why = why
        S.Note(m, why)
    end
    st.state = state
    Say()
    Gap(now)
    local up = BarUp()
    Want(ground, up)
    Want(veng, up and veng ~= nil and veng.docked)
end
TJ.Update = Update

-- The buff's own field goes with the row, not with the fight.
local function KeepVengeance()
    if ns.RetShock and ns.RetShock.ShowVengeance then pcall(ns.RetShock.ShowVengeance, S.inCombat == true or st.linger == true) end
end
local driver, acc = CreateFrame("Frame"), 0
driver:Hide()
driver:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc < C.TICK then return end
    acc = 0
    if st.linger and not Echoes(ns.Now()) then
        st.linger = false
        KeepVengeance()
    end
    if not BarUp() then driver:Hide(); Update(); return end
    Update()
end)
TJ.driver = driver
local function Drive() driver:SetShown(BarUp()) end

-- Out of a fight the seal is read from its aura: one put up before the addon ran, one clicked off.
-- Not right after a cast of one: the aura read as the fight begins can still be the seal before it.
local function ReadSeal()
    if st.castAt and ns.Now() - st.castAt < C.FRESH then return end
    local key, ends = T.ReadSeal()
    if key == nil then return end
    if key ~= (st.seal or false) then st.stored, st.judged = 0, false end
    st.seal = key or nil
    st.sealEnds = key and (ends or ns.Now() + C.SEAL_TIME) or nil
end

-- Equipping a different main hand removes all Echoes. Bag updates, another slot and
-- equipping the same weapon again leave them alone. Never infer a swap from an unread ID.
local function Hand()
    local ok, id = pcall(_G.GetInventoryItemID, "player", 16)
    if ok and Num(id) then return id end
end

function m.OnEvent(_, event, a1, a2, a3, a4)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not (Plain(a1) and a1 == "player") then return end
        -- A cast that cannot be read may have been a seal: what is up is no longer known.
        if not Num(a3) then st.seal, st.sealEnds = nil, nil; Update(); return end
        local seal = T.SealCast(a3)
        if seal then
            if seal ~= st.seal then st.stored = 0 end
            st.judged, st.castAt = false, ns.Now()
            st.seal, st.sealEnds = seal, ns.Now() + C.SEAL_TIME
            -- For /hc check: how often a fight's seal and what the macros told were apart once the cast went off.
            if S.Locked() and lock.owner and lock.owner:GetAttribute("told") == true
                and (lock.owner:GetAttribute("locked") == true) ~= (seal == "righteousness") then
                lock.apart = (lock.apart or 0) + 1
            end
            if not S.Locked() then SyncLock() end
        elseif S.Is("judgement", a3) then
            S.Cast("judgement")
            st.readyAt = nil
            st.judged = true
        else
            return
        end
        Update()
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        if not Num(a1) or a1 ~= 16 then return end
        local hand = Plain(a2) and a2 == false and 0 or Hand()
        if not hand or hand == st.hand then return end
        local previous = st.hand
        st.hand = hand
        if not previous or not (ns.unsealedWrath == true or ns.wrathKnown == true) then return end
        if ns.Detect and ns.Detect.DropSealCopies then ns.Detect.DropSealCopies() end
        T.copies, st.stored, st.counted, st.lastSwing, st.swingEnd = nil, 0, false, nil, nil
        st.linger, st.swaps = false, (st.swaps or 0) + 1
        Drive()
        Update()
    elseif event == "PLAYER_SWING" then
        if Num(a1) and a1 > 0 and Num(a2) and a2 == C.MAIN_HAND then
            local now = ns.Now()
            if st.lastSwing and now - st.lastSwing > C.ECHO then st.stored = 0 end   -- a pause: those have run out
            st.counted = not st.lastSwing or now - st.lastSwing > C.EXTRA
            if st.counted then st.stored = math.min(3, st.stored + 1) end
            st.lastSwing, st.swingEnd = now, now + a1
            Update()
        end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        -- Only for the tile's own paladin: Prot.lua asks for its own.
        if not On() then return end
        S.CooldownEvent(a1, a2, a3, a4)
        if not (S.inCombat or st.linger) then return end
        local constants = _G.Constants
        local gcdCat = constants and constants.SpellCooldownConsts and constants.SpellCooldownConsts.GLOBAL_RECOVERY_CATEGORY
        if (not Plain(a1)) or a1 == nil or S.Is("judgement", a1)
            or (Plain(a2) and a2 ~= nil and S.Is("judgement", a2))
            or (gcdCat ~= nil and Plain(a4) and a4 == gcdCat) then
            Update()
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        st.hand = Hand()
        ReadSeal()
        SyncCooldown()
        SyncLock()
        Drive()
        Update()
    end
end

function m.OnCombat(_, entering)
    -- The next target is not judged yet. Only after a fight: what is judged from afar comes before one.
    if not entering and st.fought then st.judged = false end
    st.fought = entering == true
    st.linger = not entering and RowOn() and Echoes(ns.Now())
    if st.linger then KeepVengeance() end
    ReadSeal()
    if not S.Locked() then SyncLock() end
    SyncCooldown()
    Drive()
    Update()
end

function m.OnOptionCombat()
    lock.pending = true
    Drive()
    Update()
end

function m.OnProfile()
    if not st.hand then st.hand = Hand() end
    -- The row's gaps go with what stands on it. As the addon loads the tile is not built yet, and is
    -- applied once by those who build it.
    local whole = tostring(T.Whole()) .. tostring(On())
    if st.whole ~= nil and whole ~= st.whole and _G.HIVECombatTwist and not S.Locked() then ns.After(0, T.Apply) end
    st.whole = whole
    ReadSeal()
    SyncCooldown()
    TJ.Place()
    SyncLock()
    Drive()
    Update()
end

function m.Check(_, add)
    local now = ns.Now()
    local good, bad, at = Sides(ns.db)
    add("opt=" .. (ns.db.twistJudge ~= false and "on" or "off") .. " field=" .. Why() .. " built=" .. (ground and rawget(ground, "judge") and "yes" or "no"))
    add("state=" .. tostring(st.state or "none") .. " why=" .. tostring(st.why) .. (st.linger and " linger" or "")
        .. (" shown=%.1f"):format(ground and ground.at or 0))
    add("judge=" .. tostring(good or "?") .. " wait=" .. tostring(bad or "none") .. " copies=" .. st.stored .. "/" .. tostring(at or "?")
        .. " says=" .. tostring(st.says or "none") .. " inRange=" .. tostring(S.InRange("judgement")))
    add("seal=" .. tostring(st.seal or "?") .. (st.sealEnds and ("/" .. math.max(0, math.floor(st.sealEnds - now)) .. "s") or ""))
    local u, noPower = S.Usable("judgement")
    local left = S.CooldownLeft("judgement", now)
    add("known=" .. tostring(S.Knows("judgement")) .. " cd=" .. tostring(S.Ready("judgement") or "?")
        .. (left and ("/%.1f"):format(left) or "") .. " base=" .. tostring(S.Watch("judgement").base)
        .. " impJudge=" .. tostring(S.TalentRank("improvedJudgement") or "?")
        .. " t1=" .. tostring(st.pieces or 0))
    add("usable=" .. tostring(u) .. (noPower and "(oom)" or ""))
    -- Only where a seal's macro has told it something.
    if st.swaps then add("weaponSwaps=" .. st.swaps) end
    if lock.owner and lock.owner:GetAttribute("told") == true then
        add("lock=" .. lock.why .. " locked=" .. (lock.owner:GetAttribute("locked") == true and "yes" or "no")
            .. " apart=" .. (lock.apart or 0) .. (lock.pending and " pending" or ""))
    end
    if errors > 0 then add("errors=" .. errors) end
end

function TJ.Blocked()
    return st.state == "no" or (st.state == "wait" and st.why == "otherSeal")
end

function TJ.Ready()
    return Says() == "judge"
end

return TJ
