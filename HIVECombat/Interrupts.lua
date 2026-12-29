-- Interrupts.lua: missed interrupt cards at the target's nameplate.
--
-- Shows a card at the target when an interrupt misses, is dodged, parried, resisted, deflected, evaded,
-- reflected or hits an immune enemy. Absorbed and blocked hits still interrupt in WoW and stay quiet.
-- Covers Kick (Rogue), Pummel & Shield Bash (Warrior), Earth Shock (Shaman), Counterspell (Mage),
-- Feral Charge (Druid) and Silence (Priest).
--
-- Uses the same combat-safe single-cast frame isolation and named-line rule as Tanks.lua (Taunt/Growl):
--   * Named SPELL_MISSED* line matching an interrupt spell shows immediately (even if another cast shared the frame).
--   * Unnamed SPELL_MISSED* (or MSBT OTHER_MISSED) line in the exact frame of an isolated interrupt cast
--     settles on the next tick and shows only when no other own cast shared that frame.
--   * Never guesses; never reads a secret value; never prints a spell name twice or situational advice.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L

local IN = {}
ns.Interrupts = IN

local EMBER = (ns.UI and ns.UI.COLOR and ns.UI.COLOR.cardEmber) or { 1.000, 0.420, 0.478 }   -- the one card ember
local INTERRUPT_CLASSES = {
    ROGUE = true, WARRIOR = true, SHAMAN = true, MAGE = true, DRUID = true, PRIEST = true,
}

-- Spells per class: key in S.RANKS and English card caption (uppercase, matching TAUNT / MOCKING BLOW / GROWL).
local CLASS_SPELLS = {
    ROGUE   = { "kick" },
    WARRIOR = { "pummel", "shieldBash" },
    SHAMAN  = { "earthShock" },
    MAGE    = { "counterspell" },
    DRUID   = { "feralCharge" },
    PRIEST  = { "silence" },
}
local TITLES = {
    kick         = "KICK",
    pummel       = "PUMMEL",
    shieldBash   = "SHIELD BASH",
    earthShock   = "EARTH SHOCK",
    counterspell = "COUNTERSPELL",
    feralCharge  = "FERAL CHARGE",
    silence      = "SILENCE",
}
local ALL_KEYS = { "kick", "pummel", "shieldBash", "earthShock", "counterspell", "feralCharge", "silence" }
S.WatchKnown(unpack(ALL_KEYS))

-- Miss results that actually prevent an interrupt. ABSORB and BLOCK still interrupt on Forever and stay silent;
-- generic SPELL_MISSED / OTHER_MISSED (e.g. MSBT combat collapsing block/absorb into one colour) cannot prove
-- a failed interrupt and stay silent.
-- The card's line: what happened (KICK / Dodged, COUNTERSPELL / Resisted).
local MISS_WORD = {
    SPELL_MISSED_MISS    = "MISS_MISSED",
    SPELL_MISSED_DODGE   = "MISS_DODGED",
    SPELL_MISSED_PARRY   = "MISS_PARRIED",
    SPELL_MISSED_RESIST  = "MISS_RESISTED",
    SPELL_MISSED_IMMUNE  = "MISS_IMMUNE",
    SPELL_MISSED_DEFLECT = "MISS_DEFLECTED",
    SPELL_MISSED_EVADE   = "MISS_EVADED",
    SPELL_MISSED_REFLECT = "MISS_REFLECTED",
}
local IGNORED_MISS = {
    SPELL_MISSED_ABSORB = true,
    SPELL_MISSED_BLOCK  = true,
}

S.Text({
    INT_CARD = { "Missed Interrupts", "Verfehlte Unterbrecher" },
    INT_CARD_HINT = { "", "" },
    INT_CARD_TIP = {
        "A card with the reason. Needs \"Missed Abilities\" on the Combat Log page.",
        "Eine Karte mit dem Grund. Braucht „Verfehlte Fähigkeiten“ auf der Kampflog-Seite.",
    },
    INT_SND = { "Missed Interrupts", "Verfehlte Unterbrecher" },
    INT_SND_TIP = { "", "" },
})
for _, group in ipairs({ "rogue", "warrior", "shaman", "mage", "druid", "priest" }) do
    S.SoundRow({ key = "sndInterrupt", label = "INT_SND", tip = "INT_SND_TIP", group = group, section = "INT_SND_SEC_" .. group })
end
S.Text({
    INT_SND_SEC_rogue   = { "Rogue · Interrupts", "Schurke · Unterbrecher" },
    INT_SND_SEC_warrior = { "Warrior · Interrupts", "Krieger · Unterbrecher" },
    INT_SND_SEC_shaman  = { "Shaman · Interrupts", "Schamane · Unterbrecher" },
    INT_SND_SEC_mage    = { "Mage · Interrupts", "Magier · Unterbrecher" },
    INT_SND_SEC_druid   = { "Druid · Interrupts", "Druide · Unterbrecher" },
    INT_SND_SEC_priest  = { "Priest · Interrupts", "Priester · Unterbrecher" },
})

local m = S.Module({
    key = "interrupts",
    classes = INTERRUPT_CLASSES,
    defaults = { interruptCard = true },
    events = { UNIT_SPELLCAST_SUCCEEDED = true },
})
IN.module = m
S.Want(m.events)

local function Db() return ns.db or {} end
local function Class() return S.class or (ns.PlayerClass and ns.PlayerClass()) or nil end

local EMPTY = {}
local function ClassKeys()
    return CLASS_SPELLS[Class() or ""] or EMPTY
end

local function KnowsAny()
    local keys = ClassKeys()
    local anyFalse = false
    for i = 1, #keys do
        local k = S.Knows(keys[i])
        if k == true then return true end
        if k == false then anyFalse = true end
    end
    return anyFalse and false or nil
end

function IN.Supported()
    return INTERRUPT_CLASSES[Class() or ""] == true
end

local function CardOn()
    local db = Db()
    if not (ns.MissCardsOn(db) and db.interruptCard ~= false) then return false end
    return KnowsAny() == true
end
IN.CardOn = CardOn
m.linesIndependent = "miss"
m.lines = function() return CardOn() end
m.WantsEvent = function() return CardOn() end

local st = { shown = 0, held = 0, last = nil, frame_ = nil, settlePending = false }
IN.state = st

function IN.Reset()
    st.shown, st.held, st.last, st.frame_, st.settlePending = 0, 0, nil, nil, false
end

local function IconOf(key, rank)
    local id = rank or S.Rank(key) or (S.RANKS[key] and S.RANKS[key][1])
    local get = C_Spell and C_Spell.GetSpellTexture
    if id and type(get) == "function" then
        local ok, tex = pcall(get, id)
        if ok and Plain(tex) and tex then return tex end
    end
    return nil
end

local function ReasonWord(event)
    local lkey = MISS_WORD[event]
    return (lkey and L[lkey]) or L.MISS_AVOIDED
end

local function EmitCard(key, rank, missEvent, how, anchor)
    local shown = S.Card({
        missCard = true,
        title = TITLES[key] or "INTERRUPT",
        text = ReasonWord(missEvent),
        color = EMBER,
        icon = IconOf(key, rank),
        anchor = anchor,
    })
    if shown then
        st.shown = st.shown + 1
        st.last = "shown " .. key .. " " .. tostring(missEvent):gsub("^SPELL_MISSED_", ""):lower() .. " (" .. how .. ")"
        S.Sound("sndInterrupt")
        S.Note(m, st.last)
    else
        st.held = st.held + 1
        st.last = "held: cards off"
        S.Note(m, st.last)
    end
end

local function Decide(f)
    if not (f.spell and f.miss) then return end
    if f.other then
        st.held = st.held + 1
        st.last = "held: another cast in frame"
        S.Note(m, st.last)
        return
    end
    if f.landed then
        st.held = st.held + 1
        st.last = "held: damage in frame"
        S.Note(m, st.last)
        return
    end
    if f.ignored then
        st.held = st.held + 1
        st.last = "held: absorb/block in frame"
        S.Note(m, st.last)
        return
    end
    if f.misses > 1 then
        st.held = st.held + 1
        st.last = "held: multiple misses in frame"
        S.Note(m, st.last)
        return
    end
    if not CardOn() then
        st.held = st.held + 1
        st.last = "held: card off"
        S.Note(m, st.last)
        return
    end
    EmitCard(f.spell, f.rank, f.miss, "frame", f.anchor)
end

local function Settle()
    st.settlePending = false
    local f = st.frame_
    if not f then return end
    st.frame_ = nil
    Decide(f)
end

local frameBuf = {}
local function FrameOf(now)
    local f = st.frame_
    if f and f.at ~= now then
        st.frame_ = nil
        Decide(f)
        f = nil
    end
    if not f then
        f = frameBuf
        f.at, f.misses, f.spell, f.rank, f.miss, f.anchor = now, 0, nil, nil, nil, nil
        f.other, f.landed, f.ignored = nil, nil, nil
        if st.lastDamageAt == now then f.landed = true end
        st.frame_ = f
    end
    if not st.settlePending then
        st.settlePending = true
        ns.After(0, Settle)
    end
    return f
end

function m.OnEvent(_, event, a1, _, a3)
    if event ~= "UNIT_SPELLCAST_SUCCEEDED" then return end
    if not CardOn() then return end
    if not (Plain(a1) and a1 == "player" and Plain(a3) and type(a3) == "number") then return end
    local now = ns.Now()
    local key = S.Which(a3, ClassKeys())
    if not key then
        -- Passive self-buff/energize procs never emit hostile SPELL_MISSED* lines.
        if ns.PASSIVE_PROCS and ns.PASSIVE_PROCS[a3] then return end
        st.otherCastAt = now
        local f = st.frame_
        if f and f.at == now then f.other = true end
        return
    end
    local f = FrameOf(now)
    if st.otherCastAt == now then f.other = true end
    if f.spell and f.spell ~= key then
        f.other = true
    else
        f.spell, f.rank = key, a3
        f.anchor = f.anchor or (ns.CaptureMessageAnchor and ns.CaptureMessageAnchor()) or nil
    end
end

function m.OnLine(_, now, event, _, identity, spellID, readable)
    if identity == false or not event then return end
    local isFailMiss = MISS_WORD[event] ~= nil
    local isIgnored = IGNORED_MISS[event] == true
    local isDamage = event == "SPELL_DAMAGE"
    if not (isFailMiss or isIgnored or isDamage) then return end
    -- Proved own spell at the target (Specs.lua:790): emit named miss immediately, or mark landed/absorbed.
    if spellID ~= nil then
        local key = S.Which(spellID, ClassKeys())
        if key then
            if isFailMiss then
                if not CardOn() then
                    st.held = st.held + 1
                    st.last = "held: card off"
                    S.Note(m, st.last)
                    return
                end
                local anchor = (st.frame_ and st.frame_.at == now and st.frame_.anchor)
                    or (ns.CaptureMessageAnchor and ns.CaptureMessageAnchor()) or nil
                if st.frame_ and st.frame_.at == now and st.frame_.spell == key then st.frame_.spell = nil end
                EmitCard(key, type(spellID) == "number" and spellID or nil, event, "named", anchor)
            elseif st.frame_ and st.frame_.at == now then
                if isDamage then st.frame_.landed = true else st.frame_.ignored = true end
            end
        end
        return
    end
    -- Readable spell with unproved target (Specs.lua:791): only rules a foreign spell out of the frame.
    if readable ~= nil and S.Which(readable, ClassKeys()) == nil then
        FrameOf(now).other = true
        return
    end
    -- Unnamed own line: record SPELL_DAMAGE and ABSORB/BLOCK on the frame so a same-frame poison or
    -- weapon-proc resist/immune never masquerades as a missed Kick/Pummel/Shield Bash.
    if isDamage then
        st.lastDamageAt = now
        if st.frame_ and st.frame_.at == now then st.frame_.landed = true end
        return
    end
    if not CardOn() then return end
    if isIgnored then
        local f = FrameOf(now)
        f.misses = f.misses + 1
        f.ignored = true
        return
    end
    local f = FrameOf(now)
    f.misses = f.misses + 1
    f.miss = event
end

function m.OnCombat(_, entering)
    if not entering then st.frame_, st.lastDamageAt = nil, nil end
end

local function TF(v) return v == true and "T" or (v == false and "F" or "?") end

function m.State()
    if not S.Active(m) then return false, "class" end
    local db = Db()
    if not ns.MissCardsOn(db) then return false, db.combatWarnings == false and "option:combatWarnings" or "option:missCards" end
    if db.interruptCard == false then return false, "option:interruptCard" end
    if KnowsAny() ~= true then return false, "noSpell" end
    return true, nil
end

function m.Check(_, add)
    if not S.Active(m) then add("active=no why=class"); return end
    local db = Db()
    local on = CardOn()
    local why = not ns.MissCardsOn(db) and (db.combatWarnings == false and "option:combatWarnings" or "option:missCards")
        or (db.interruptCard == false and "option:interruptCard")
        or (KnowsAny() ~= true and "noSpell") or nil
    local known = {}
    for _, key in ipairs(ClassKeys()) do known[#known + 1] = key .. "=" .. TF(S.Knows(key)) end
    add("card=" .. (on and "on" or "off") .. (why and ("(" .. why .. ")") or ""))
    add("lines=" .. TF(m.lines()) .. (S.linesWhy and ("(log:" .. tostring(S.linesWhy) .. ")") or ""))
    add("shown=" .. st.shown .. " held=" .. st.held)
    add("spells=" .. (#known > 0 and table.concat(known, ",") or "none")
        .. " snd=" .. ((db.sndInterrupt and db.sndInterrupt ~= "none") and "on" or "off")
        .. (st.last and (" last=" .. st.last:sub(1, 36)) or ""))
    if ns.LogEventOff and ns.LogEventOff("SPELL_MISSED") then add("silent: missed-abilities line off") end
end

return IN
