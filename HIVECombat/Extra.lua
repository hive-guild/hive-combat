-- Extra.lua: the extra attacks' cards.
--
-- What Windfury's card does for its strike, every other extra attack gets: a card at the target with the
-- extra swing's own amount, the game's line drawn, never read (Specs.lua, S.Card).
--   * The signal: the player's own line in HIVE's colour for SPELL_EXTRA_ATTACKS (Events.lua, LOG_PALETTE;
--     an extra line of the HIVE log, logExtraAttacks), then, within EXTRA_GAP, a main hand PLAYER_SWING
--     and the swing's own line (SWING_DAMAGE) in that swing's frame. That is the order the detection
--     reads a Totem extra in (Detect.lua, Totem.Line/Totem.Swing) and the gap it calls a swing
--     an extra (Detect.lua, EXTRA_GAP/EXTRA_MIN).
--   * Windfury keeps its own card and never counts here. Its signals are those the Hand of Justice
--     sound waits for (Detect.lua, D.HojSound): every Windfury callback reaches D.HojWindfury
--     (Events.lua, ns.ObserveHoj and the cooldown and cast branches), whose call is only watched here,
--     its work unchanged. Where Windfury could be had (ns.WindfuryLikely(true): a shaman, a shaman in
--     the group, or not readable) and those callbacks were not heard for the whole window, nothing is
--     shown: the same coverage rule as ns.HojCoveredSince, kept here without calling it, so that the
--     sound's own pending decisions are never touched.
--   * The source in the caption only where it follows by exclusion: exactly one of Reckoning (paladin),
--     Hack and Slash (rogue, sword or axe in a hand), Weaponmaster (warrior, sword in a hand), Thrash
--     Blade, Ironfoe, Flurry Axe or Hand of Justice is worn or learned, and the rest are proven not to
--     be. Anything unreadable counts as possible: then the card says EXTRA ATTACK, never a guess.
--   * A paladin's extra swing carries a seal hit, which the seal cards show (Detect.lua). The card here
--     shows the extra swing's own white line beside it; the seal's line is not tied to the extra swing
--     here, the seal logic is left as it is, and no amount stands on both cards.
-- Nothing secret is read, compared, added or kept: the lines go to the card as they came.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end   -- as every feature file: without Specs.lua's frame nothing here can stand
local D = ns.Detect
local Plain, L = ns.Plain, ns.L

local X = { decisions = {}, shown = 0, held = 0, wfSeen = {}, wfSpellAts = {}, wfListeners = {} }
ns.ExtraAttacks = X

-- ---------------------------------------------------------------------------------------------
-- Times. The detection's own, where it has them (Detect.lua): WF_REPEAT is how far back a Windfury
-- signal still belongs to a swing, EXTRA_GAP/EXTRA_MIN when a second main hand swing is an extra one,
-- the wait the Hand of Justice sound gives a callback that trails the strike (HOJ_WAIT).
-- ---------------------------------------------------------------------------------------------
local EXTRA_GAP = 0.45
local EXTRA_MIN = 1.0
local LOOKBACK = 0.6
local WAIT = 0.3
local FRAME_LATER = 0.001
local DECIDE = EXTRA_GAP + WAIT + FRAME_LATER
local FAST_SOLO = 0.06       -- single-swing source with Windfury proven absent: show promptly past SPLIT_GAP
local SPLIT_GAP = 0.06       -- SWING_DAMAGE trailing its PLAYER_SWING into the next client frame
local WF_MATCH_GAP = 0.05    -- timestamp tolerance matching a Windfury signal against a resolved spell proc
local HISTORY = 1.0
local MAX_LINES = 4      -- Reckoning's stored swings come one by one (logs: 932 single, 27 double, 5 triple)
local SINGLE_SOURCE = { hoj = true, thrash = true, flurryAxe = true, sword = true }

local MAIN_HAND = Enum and Enum.PlayerSwingType and Enum.PlayerSwingType.MainHand or 0
local RANGED_HAND = Enum and Enum.PlayerSwingType and Enum.PlayerSwingType.Ranged or 2

-- The sources: items by ID (as Events.lua knows them for the sound: HOJ_ITEM,
-- OTHER_ITEMS), talents by Specs.lua's keys (also refreshed when this module is paused).
-- wowsims/forever 2bdcfc4 proto/warrior.proto weaponmaster = 1290261, sim/warrior/talents_arms.go
-- registerWeaponmaster (its sword branch is the extra attack). Forever has no warrior Sword
-- Specialization (12281 is no talent of proto/warrior.proto). Hack and Slash's extra attack comes
-- from a sword or an axe in either hand (sim/rogue/talents_combat.go, registerHackAndSlash, swordMask).
local ITEMS = { hoj = 11815, thrash = 17705, ironfoe = 11684, flurryAxe = 871 }
local COMMAND_SEAL, COMMAND_PROC = 20375, 20424
local SOURCES = { "reckoning", "sword", "thrash", "ironfoe", "flurryAxe", "hoj" }
-- The card's caption: English, as every card's is. The proc's own icon where the logs name one.
local TITLE = { reckoning = "Reckoning", sword = "Sword Specialization", swordWarrior = "Weaponmaster",
    thrash = "Thrash Blade", ironfoe = "Ironfoe", flurryAxe = "Flurry Axe", hoj = "Hand of Justice" }
local SPELL_ICON = { reckoning = 20178, sword = 16459, swordWarrior = 1290261, thrash = 21919 }
local SETTING = { reckoning = "xaReckoning", sword = "xaSword", thrash = "xaThrash", ironfoe = "xaIronfoe",
    flurryAxe = "xaFlurryAxe", hoj = "xaHoj" }
local MELEE = { WARRIOR = true, PALADIN = true, ROGUE = true, SHAMAN = true, DRUID = true, HUNTER = true }
-- The classes' colours (RAID_CLASS_COLORS as the game gives them); grey for a card of no known source.
local CLASS_COLOR = { WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, ROGUE = { 1.00, 0.96, 0.41 },
    SHAMAN = { 0.00, 0.44, 0.87 }, DRUID = { 1.00, 0.49, 0.04 }, HUNTER = { 0.67, 0.83, 0.45 } }
local NEUTRAL = (ns.UI and ns.UI.COLOR.neutral) or { 0.70, 0.72, 0.76 }
X.CLASS_COLOR, X.NEUTRAL = CLASS_COLOR, NEUTRAL

S.Text({
    XA_PAGE = { "Extra Attacks", "Extra-Angriffe" },
    XA_SEC_CARDS = { "Cards", "Karten" },
    XA_SEC_SOURCES = { "Sources", "Quellen" },
    XA_SHOW = { "Extra Attack Cards", "Karten für Extra-Angriffe" },
    XA_SHOW_TIP = {
        "The damage of every extra swing. Needs \"Extra Attacks\" on the Combat Log page.",
        "Der Schaden jedes Zusatzschlags. Braucht „Extra-Angriffe“ auf der Kampflog-Seite.",
    },
    XA_SHOW_HINT = { "", "" },
    XA_RECKONING = { "Reckoning", "Reckoning" },
    XA_SWORD = { "Sword Specialization & Weaponmaster", "Sword Specialization & Weaponmaster" },
    XA_SWORD_TIP = {
        "Hack and Slash for rogues, Weaponmaster for warriors.",
        "Hack and Slash für Schurken, Weaponmaster für Krieger.",
    },
    XA_THRASH = { "Thrash Blade", "Thrash Blade" },
    XA_IRONFOE = { "Ironfoe", "Ironfoe" },
    XA_FLURRY_AXE = { "Flurry Axe", "Flurry Axe" },
    XA_HOJ = { "Hand of Justice", "Hand of Justice" },
    XA_SOURCE_TIP = {
        "The card says this name only if nothing else could have done it.",
        "Der Name steht nur auf der Karte, wenn nichts anderes infrage kommt.",
    },
    XA_UNKNOWN = { "Unknown Source", "Unbekannte Quelle" },
    XA_UNKNOWN_TIP = {
        "A card that just says EXTRA ATTACK when it could be more than one.",
        "Eine Karte, auf der nur EXTRA-ANGRIFF steht, wenn mehrere Quellen möglich sind.",
    },
    XA_COLOR = { "Card Color", "Kartenfarbe" },
    XA_COLOR_TIP = { "", "" },
    XA_COLOR_CLASS = { "Class", "Klasse" },
    XA_COLOR_NEUTRAL = { "Neutral", "Neutral" },
    XA_SND = { "Extra Attack", "Extra-Angriff" },
    XA_SND_TIP = { "", "" },
})

local m = S.Module({
    key = "extra",
    classes = MELEE,
    WantsEvent = function() return ns.ProcsOn() end,
    resumeEvents = { PLAYER_SWING = true },
    defaults = { xaShow = true, xaReckoning = true, xaSword = true, xaThrash = true, xaIronfoe = true,
        xaFlurryAxe = true, xaHoj = true, xaUnknown = true, xaColor = "class" },
    events = { PLAYER_SWING = true, PLAYER_EQUIPMENT_CHANGED = true, GROUP_ROSTER_UPDATE = true,
        UNIT_SPELLCAST_SUCCEEDED = true, LOADING_SCREEN_ENABLED = true, LOADING_SCREEN_DISABLED = true,
        PLAYER_ENTERING_WORLD = true, PLAYER_TARGET_CHANGED = true },
})
X.module = m
S.Want(m.events)

local function Db() return ns.db end
local function On()
    local db = Db()
    return ns.ProcCardsOn(db) and db.xaShow ~= false
end

local function Class() return S.class or ns.PlayerClass() end

-- ---------------------------------------------------------------------------------------------
-- What is worn: read where the client answers plainly, out of combat as the talents are and again
-- whenever the gear changes. A slot that cannot be read leaves every item unknown (nil).
-- ---------------------------------------------------------------------------------------------
local SUB_AXE1, SUB_AXE2, SUB_SWORD1, SUB_SWORD2 = 0, 1, 7, 8
do
    local sub = Enum and Enum.ItemWeaponSubclass
    if sub then
        SUB_AXE1, SUB_AXE2 = sub.Axe1H or SUB_AXE1, sub.Axe2H or SUB_AXE2
        SUB_SWORD1, SUB_SWORD2 = sub.Sword1H or SUB_SWORD1, sub.Sword2H or SUB_SWORD2
    end
end
local WEAPON_CLASS = Enum and Enum.ItemClass and Enum.ItemClass.Weapon or 2

-- "sword", "axe", "other", false (nothing in hand) or nil (not to be told).
local function WeaponKind(id)
    if id == nil or id == 0 then return false end
    local info = C_Item and C_Item.GetItemInfoInstant
    if type(info) ~= "function" then return nil end
    local ok, _, _, _, _, _, classID, subID = pcall(info, id)
    if not (ok and Plain(classID) and Plain(subID)) or type(classID) ~= "number" or type(subID) ~= "number" then return nil end
    if classID ~= WEAPON_CLASS then return "other" end
    if subID == SUB_SWORD1 or subID == SUB_SWORD2 then return "sword" end
    if subID == SUB_AXE1 or subID == SUB_AXE2 then return "axe" end
    return "other"
end

local function ItemName(id)
    if not id or id == 0 then return nil end
    local ci = _G.C_Item
    if ci and type(ci.GetItemNameByID) == "function" then
        local ok, n = pcall(ci.GetItemNameByID, id)
        if ok and Plain(n) and type(n) == "string" and n ~= "" then return n end
    end
    if ci and type(ci.GetItemInfo) == "function" then
        local ok, n = pcall(ci.GetItemInfo, id)
        if ok and Plain(n) and type(n) == "string" and n ~= "" then return n end
    elseif type(_G.GetItemInfo) == "function" then
        local ok, n = pcall(_G.GetItemInfo, id)
        if ok and Plain(n) and type(n) == "string" and n ~= "" then return n end
    end
end

local function IsHojItem(id)
    if not id or id == 0 then return false end
    if id == ITEMS.hoj then return true end
    local getSpell = C_Spell and C_Spell.GetSpellName
    if type(getSpell) ~= "function" then return false end
    local ok, hojName = pcall(getSpell, 15601)
    if not (ok and Plain(hojName) and type(hojName) == "string" and hojName ~= "") then return false end
    local name = ItemName(id)
    return name ~= nil and name == hojName
end

local gear = {}
X.gear = gear
local function ReadGear()
    local inventory = _G.GetInventoryItemID
    for k in pairs(gear) do gear[k] = nil end
    if type(inventory) ~= "function" then gear.why = "api"; return end
    local ids = {}
    for _, slot in ipairs({ 13, 14, 16, 17 }) do
        local ok, id = pcall(inventory, "player", slot)
        if not ok or not Plain(id) or (id ~= nil and type(id) ~= "number") then gear.why = "slot" .. slot; return end
        ids[slot] = id or false
    end
    gear.hoj = IsHojItem(ids[13]) or IsHojItem(ids[14])
    for _, key in ipairs({ "thrash", "ironfoe", "flurryAxe" }) do
        gear[key] = ids[16] == ITEMS[key] or ids[17] == ITEMS[key]
    end
    local main, off = WeaponKind(ids[16] or nil), WeaponKind(ids[17] or nil)
    if main == nil or off == nil then
        gear.sword, gear.swordOrAxe = nil, nil
    else
        gear.sword = main == "sword" or off == "sword"
        gear.swordOrAxe = gear.sword or main == "axe" or off == "axe"
    end
    gear.read = true
end
X.ReadGear = ReadGear

local ITEM_KEYS = { "thrash", "ironfoe", "flurryAxe", "hoj" }

-- Each source: true (it is the player's), false (proven not to be), nil (cannot be told).
local function SourceStates()
    local class = Class()
    local st = {}
    if class == "PALADIN" then st.reckoning = S.Talent("reckoning") else st.reckoning = false end
    local talent, weapon = false, false
    if class == "ROGUE" then talent, weapon = S.Talent("hackAndSlash"), gear.swordOrAxe
    elseif class == "WARRIOR" then talent, weapon = S.Talent("weaponmaster"), gear.sword end
    if talent == false or weapon == false then st.sword = false
    elseif talent == true and weapon == true then st.sword = true
    else st.sword = nil end
    for i = 1, #ITEM_KEYS do
        local key = ITEM_KEYS[i]
        if gear.read then st[key] = gear[key] == true else st[key] = nil end
    end
    return st
end
X.SourceStates = SourceStates

-- The one source, or nil and why not.
local function OneSource(st)
    local first, count, unsure = nil, 0, false
    for i = 1, #SOURCES do
        local key = SOURCES[i]
        if st[key] ~= false then
            count = count + 1
            if count == 1 then first = key end
            if st[key] == nil then unsure = true end
        end
    end
    if count == 1 and not unsure then return first end
    if count == 0 then return nil, "no source" end
    if count == 1 then return nil, "unsure" end
    return nil, "two sources"
end
X.OneSource = OneSource

-- True when at least one source is possible and every non-excluded source grants at most one
-- extra swing per SPELL_EXTRA_ATTACKS proc (so combinations like Rogue Sword Spec + HoJ or
-- Warrior Thrash Blade + HoJ still cap at one extra swing per proc and decide promptly, while
-- Ironfoe, Reckoning or unread gear keep the full multi-swing window).
local function AllSingleSources(st)
    if type(st) ~= "table" then return false end
    local any = false
    for i = 1, #SOURCES do
        local key = SOURCES[i]
        if st[key] ~= false then
            any = true
            if not SINGLE_SOURCE[key] then return false end
        end
    end
    return any
end
X.AllSingleSources = AllSingleSources

-- Whether a listed source is the player's for certain (worn, or learned with its weapon in hand): only
-- then are the lines taken in a fight (asked as each fight begins, Specs.lua S.LinesWanted). An unread
-- talent counts as off here as everywhere; in the caption it still counts as possible.
-- A melee player without any of them has no extra attack to name, and the HIVE log stays as the other
-- features have it.
local function AnySource()
    local class = Class()
    if class == "PALADIN" and S.Talent("reckoning") == true then return true end
    if class == "ROGUE" and S.Talent("hackAndSlash") == true and gear.swordOrAxe == true then return true end
    if class == "WARRIOR" and S.Talent("weaponmaster") == true and gear.sword == true then return true end
    if gear.read then
        for i = 1, #ITEM_KEYS do
            if gear[ITEM_KEYS[i]] == true then return true end
        end
    end
    return false
end
X.AnySource = AnySource

-- ---------------------------------------------------------------------------------------------
-- Windfury: its signals, seen as they reach the Hand of Justice sound's record, and whether they
-- were heard (or Windfury could not be had) for a whole window. Kept as ns.HojCoveredSince keeps it.
-- ---------------------------------------------------------------------------------------------
if D and type(D.HojWindfury) == "function" then
    local original = D.HojWindfury
    local function RecordWf(now)
        if Plain(now) and type(now) == "number" then
            local seen = X.wfSeen
            seen[#seen + 1] = now
            if #seen > 16 then table.remove(seen, 1) end
            for i = 1, #X.wfListeners do pcall(X.wfListeners[i], now) end
        end
    end
    D.HojWindfury = function(now, ...)
        -- The record of the sound first, as it was; this only notes the moment.
        local a, b, c = original(now, ...)
        pcall(RecordWf, now)
        return a, b, c
    end
    X.watching = true
end

local Wanted   -- whether the lines are taken (below); the coverage is kept only while they are
local cover = { hadSource = false }
X.cover = cover
local function SampleCover(now)
    now = now or ns.Now()
    if not Wanted() then cover.absentSince, cover.listenSince = nil, nil; return end
    local reg = ns.registered or {}
    if cover.loading or not (reg.LOADING_SCREEN_ENABLED and reg.LOADING_SCREEN_DISABLED and reg.PLAYER_SWING) then
        cover.absentSince, cover.listenSince = nil, nil
        return
    end
    local readable, possible = pcall(ns.WindfuryLikely, true)
    if possible then cover.hadSource = true end
    local absent = reg.GROUP_ROSTER_UPDATE and readable and not possible
    if absent and cover.hadSource then
        local ok, gone = pcall(ns.HojTotemGone)
        absent = ok and gone == true
        if absent then cover.hadSource = false end
    end
    cover.absentSince = absent and (cover.absentSince or now) or nil
    local db = Db()
    local listening = ns.eventsReady == true and db ~= nil and ns.ProcListening("windfury") and reg.SPELL_UPDATE_COOLDOWN and reg.UNIT_SPELLCAST_SUCCEEDED
    cover.listenSince = listening and (cover.listenSince or cover.absentSince or now) or nil
end
X.SampleCover = SampleCover

-- Windfury procs resolved by Detect.lua to their own SPELL_DAMAGE / SPELL_MISSED (Totem 10610)
-- or Windfury Weapon (439440) never produce SPELL_EXTRA_ATTACKS + white SWING_DAMAGE on Forever
-- (in a BRD log: 225/225 WF procs had 0 SPELL_EXTRA_ATTACKS; 2/6 HoJ procs overlapped WF Totem).
local function IsSpellWindfury(seen)
    for _, e in ipairs(X.wfSpellAts) do
        if (e.at and math.abs(e.at - seen) <= WF_MATCH_GAP)
            or (e.hit and math.abs(e.hit - seen) <= WF_MATCH_GAP)
            or (e.cand and math.abs(e.cand - seen) <= WF_MATCH_GAP) then
            return true
        end
    end
    return false
end

local TryEarlyDecide -- declared before OnWindfurySpellResolved, defined beside Decide

function ns.OnWindfurySpellResolved(wfAt, hitAt, candAt)
    local a = Plain(wfAt) and type(wfAt) == "number" and wfAt or nil
    local h = Plain(hitAt) and type(hitAt) == "number" and hitAt or nil
    local c = Plain(candAt) and type(candAt) == "number" and candAt or nil
    if not (a or h or c) then return end
    local list = X.wfSpellAts
    list[#list + 1] = { at = a, hit = h, cand = c }
    if #list > 24 then table.remove(list, 1) end
    if TryEarlyDecide then TryEarlyDecide() end
end

local function HasUnresolvedWf(at, now)
    for _, seen in ipairs(X.wfSeen) do
        if seen >= at - LOOKBACK and seen <= now and not IsSpellWindfury(seen) then
            return true
        end
    end
    return false
end

-- nil where Windfury is ruled out for the strike at `at`, else why not.
local function WindfuryWhy(at, now)
    if HasUnresolvedWf(at, now) then return "windfury" end
    SampleCover(now)
    local since = cover.absentSince
    if cover.listenSince and X.watching and (not since or cover.listenSince < since) then since = cover.listenSince end
    if not since or since > at - LOOKBACK then return "windfury" end
    return nil
end

-- ---------------------------------------------------------------------------------------------
-- A paladin's seal cards (Detect.lua): with "all seal procs" on, every seal hit; else Command's procs
-- and the releases of stored copies (Unsealed Wrath). The last seal cast seen tells Command apart.
-- ---------------------------------------------------------------------------------------------
local lastSeal   -- "command", "other", nil (none seen since login)
-- A paladin's extra swing has its card as every class's: the card shows the extra swing's own
-- white line, the seal card the seal's
-- hit; no amount stands on both. This only tells /hc check whether a seal card can stand beside it.
local function SealCardPossible()
    if Class() ~= "PALADIN" then return false end
    local db = Db()
    if not (db and ns.ProcsOn(db) and db.seals ~= false) then return false end
    if ns.AllSealsOn and ns.AllSealsOn() ~= false then return true end
    if S.Talent("unsealedWrath") ~= false then return true end
    return lastSeal ~= "other"
end
X.SealCardPossible = SealCardPossible

-- The lines are wanted while a source is on and possible: a paladin's too, beside the seal cards.
Wanted = function()
    if not On() then return false end
    -- ApplyEvents asks for lines before the option callback. A swap may have added
    -- the first source, or a second one that rules out a named card.
    if gear.paused then ReadGear() end
    return AnySource()
end
X.Wanted = Wanted
m.lines = function() return Wanted() end

-- ---------------------------------------------------------------------------------------------
-- The window of one extra-attacks line: the swings and swing lines around it, decided once
-- Windfury's callbacks had their time.
-- ---------------------------------------------------------------------------------------------
local hist = {}      -- ring buffer of recent swings and swing lines: { at, k = "main"|"off"|"hit"|"miss"|"xa", text }
local histHead, histCount, HIST_CAP = 1, 0, 32
local pending        -- the open window
local undecided = {} -- every window not decided yet (several can wait for Windfury's time at once)
local lastMainAt, lastMainDuration
local fight = { lines = 0, pairs = 0 }

local function Trim(now)
    while histCount > 0 do
        local e = hist[histHead]
        if now - e.at <= HISTORY then break end
        e.text = nil
        histHead = (histHead % HIST_CAP) + 1
        histCount = histCount - 1
    end
end

local ScheduleEarly -- defined beside Decide

local function Record(at, k, text)
    Trim(at)
    if histCount >= HIST_CAP then
        hist[histHead].text = nil
        histHead = (histHead % HIST_CAP) + 1
        histCount = histCount - 1
    end
    local idx = ((histHead + histCount - 1) % HIST_CAP) + 1
    local slot = hist[idx]
    if not slot then slot = {}; hist[idx] = slot end
    slot.at, slot.k, slot.text = at, k, text
    histCount = histCount + 1
    if pending and at >= pending.at and at <= pending.at + EXTRA_GAP then
        pending.entries[#pending.entries + 1] = { at = at, k = k, text = text }
        if (k == "hit" or k == "miss") and ScheduleEarly then ScheduleEarly(pending) end
    end
end

local function Decision(what, why)
    X.last = { what = what, why = why }
    S.Note(m, why and (what .. " " .. why) or what)
    if what == "shown" then X.shown = X.shown + 1 else X.held = X.held + 1 end
end

-- The extra swings' results in the window: the lines (amounts), how many missed, the last extra
-- swing's timestamp, and total extra swings counted — or nil and why.
local function Results(p)
    local frames, order = {}, {}
    for _, e in ipairs(p.entries) do
        local f = frames[e.at]
        if not f then
            f = { mains = 0, preMains = 0, postMains = 0, offs = 0, unsure = 0,
                pre = {}, post = {}, seq = {}, preSeq = {}, postSeq = {}, xa = false, xas = 0 }
            frames[e.at] = f
            order[#order + 1] = e.at
        end
        if e.k == "xa" then
            f.xa = true; f.xas = f.xas + 1
        else
            f.seq[#f.seq + 1] = e
            local part = f.xa and f.postSeq or f.preSeq
            part[#part + 1] = e
            if e.k == "main" then
                f.mains = f.mains + 1
                if f.xa then f.postMains = f.postMains + 1 else f.preMains = f.preMains + 1 end
            elseif e.k == "off" then f.offs = f.offs + 1
            elseif e.k == "swing?" then f.unsure = f.unsure + 1
            elseif e.k == "hit" or e.k == "miss" then
                local list = f.xa and f.post or f.pre
                list[#list + 1] = e
            end
        end
    end
    -- Strict 1:1 interleaved swing-to-result pairing within a frame that contains an off-hand swing:
    -- every swing ("main" or "off") must be immediately followed by its own single "hit"/"miss".
    -- Ambiguous batches like SWING(MH), SWING(OH), LINE, LINE return nil and stay conservative "offhand".
    local function PairSwings(seq)
        local mainResults, open = {}, nil
        for _, e in ipairs(seq) do
            if e.k == "main" or e.k == "off" then
                if open then return nil end
                open = e.k
            elseif e.k == "hit" or e.k == "miss" then
                if not open then return nil end
                if open == "main" then mainResults[#mainResults + 1] = e end
                open = nil
            end
        end
        if open then return nil end
        return mainResults
    end
    local hits, misses, swings, lastAt = {}, 0, 0, nil
    -- Single-swing sources (HoJ, Thrash Blade, Flurry Axe, Sword Spec/Weaponmaster — alone or combined)
    -- grant at most one extra swing per SPELL_EXTRA_ATTACKS proc. When triggered by an instant spell
    -- (Judgement, Holy Strike, Cleave, Sinister Strike), the regular auto-attack timer keeps running and
    -- can land in the same frame or 100-450 ms later inside EXTRA_GAP (BRD [12028]). Cap per event
    -- (counting misses too) and resume counting only from a subsequent proc's own SPELL_EXTRA_ATTACKS.
    local singleSource = AllSingleSources(p.sources)
    local timerDue = not p.prevMainAt or (p.at - p.prevMainAt >= (p.prevMainDur or EXTRA_MIN) - 0.15)
    local procsSeen = 0
    local firstExtraAt = nil
    local consumed = {}
    local function take(list, limit)
        local n = 0
        for _, e in ipairs(list) do
            if limit and n >= limit then break end
            if e.k == "hit" then hits[#hits + 1] = e.text else misses = misses + 1 end
            n = n + 1
        end
        return n
    end
    -- A SWING_DAMAGE/SWING_MISSED line can land in the very next client frame after its PLAYER_SWING.
    -- Accept it only when that next frame is close, has no swings or new proc of its own, and holds one line.
    local function TakeSplitLine(idx, at)
        local nextAt = order[idx + 1]
        if not nextAt or nextAt - at > SPLIT_GAP or consumed[idx + 1] then return false end
        local nf = frames[nextAt]
        if nf.xa or nf.mains ~= 0 or nf.offs ~= 0 or nf.unsure ~= 0 then return false end
        if #nf.pre + #nf.post ~= 1 then return false end
        consumed[idx + 1] = true
        take(nf.pre, 1); take(nf.post, 1)
        return true
    end
    for idx, at in ipairs(order) do
        local f = frames[at]
        local procsBefore = procsSeen
        procsSeen = procsSeen + f.xas
        if not consumed[idx] then
            if at == p.at or (singleSource and f.xa and procsBefore <= swings) then
                if f.unsure > 0 then return nil, "swing unread" end
                -- On Forever, SPELL_EXTRA_ATTACKS arrives 19-30 ms after the triggering swing or instant
                -- spell, and the extra swing lands 8-17 ms later. At ~60 fps the extra swing often shares
                -- SPELL_EXTRA_ATTACKS's frame with no triggering main swing before it (preMains == 0).
                local follow = at ~= p.at
                local extra
                if follow and f.postMains > 0 then extra = f.postMains
                else extra = f.preMains > 0 and (f.mains - 1) or f.postMains end
                local budget = singleSource and (procsSeen - swings) or nil
                if extra > 0 and (not budget or budget > 0) then
                    local postList = f.post
                    local preCount = #f.pre
                    if f.offs > 0 then
                        local pairedPre = PairSwings(f.preSeq)
                        local pairedPost = PairSwings(f.postSeq)
                        if not pairedPre or not pairedPost or #pairedPre ~= f.preMains or #pairedPost ~= extra then
                            return nil, "offhand"
                        end
                        postList, preCount = pairedPost, #pairedPre
                    end
                    local maxPre = (follow and f.postMains > 0) and f.preMains or 1
                    if preCount > maxPre then return nil, "unclear" end
                    if singleSource and not follow and timerDue and f.preMains == 0 and extra > budget then
                        return nil, "unclear"
                    end
                    if #postList == extra then
                        local count = budget and math.min(extra, budget) or extra
                        swings = swings + count
                        take(postList, count)
                        lastAt = at
                        if not firstExtraAt then firstExtraAt = at end
                    elseif #postList == 0 and extra == 1 and TakeSplitLine(idx, at) then
                        swings = swings + 1
                        lastAt = at
                        if not firstExtraAt then firstExtraAt = at end
                    else
                        return nil, (#postList == 0 and f.preMains == 0) and "no line" or "unclear"
                    end
                end
            elseif singleSource and procsSeen == 1 and swings >= 1 and f.mains > 0
                and timerDue and firstExtraAt and firstExtraAt <= p.at + SPLIT_GAP and at <= p.at + SPLIT_GAP then
                -- When the regular swing timer was already due (e.g. instant spell triggered HoJ right
                -- before a scheduled auto-attack) and two main-hand swings land within SPLIT_GAP of
                -- SPELL_EXTRA_ATTACKS, neither can safely be separated from the regular auto-attack.
                return nil, "unclear"
            elseif not singleSource or procsSeen > swings then
                if f.unsure > 0 then return nil, "swing unread" end
                if f.mains > 0 then
                    local budget = singleSource and (procsSeen - swings) or nil
                    if f.offs > 0 then
                        local paired = PairSwings(f.seq)
                        if not paired or #paired ~= f.mains then return nil, "offhand" end
                        if singleSource and timerDue and procsSeen == 1 and budget and f.mains > budget
                            and at <= p.at + SPLIT_GAP then
                            return nil, "unclear"
                        end
                        local count = budget and math.min(f.mains, budget) or f.mains
                        swings = swings + count
                        take(paired, count)
                        lastAt = at
                        if not firstExtraAt then firstExtraAt = at end
                    else
                        local lines = #f.pre + #f.post
                        if lines == 0 then
                            if f.mains == 1 and TakeSplitLine(idx, at) then
                                swings = swings + 1
                                lastAt = at
                                if not firstExtraAt then firstExtraAt = at end
                            else
                                return nil, "no line"
                            end
                        elseif lines ~= f.mains then
                            return nil, "unclear"
                        else
                            if singleSource and timerDue and procsSeen == 1 and budget and f.mains > budget
                                and at <= p.at + SPLIT_GAP then
                                return nil, "unclear"
                            end
                            local count = budget and math.min(f.mains, budget) or f.mains
                            swings = swings + count
                            local took = take(f.pre, count)
                            if not count or took < count then take(f.post, count and (count - took) or nil) end
                            lastAt = at
                            if not firstExtraAt then firstExtraAt = at end
                        end
                    end
                end
            end
        end
    end
    if swings == 0 then return nil, "no swing" end
    if #hits == 0 then return nil, "missed" end
    if #hits > MAX_LINES then return nil, "unclear" end
    return hits, misses, lastAt, swings
end
X.Results = Results

local function CardColor(source)
    local db = Db()
    if not source or (db and db.xaColor == "neutral") then return NEUTRAL end
    return CLASS_COLOR[Class() or ""] or NEUTRAL
end

local function Icon(source)
    local class = Class()
    local key = (source == "sword" and class == "WARRIOR") and "swordWarrior" or source
    local item = source and ITEMS[source]
    if item and C_Item and type(C_Item.GetItemIconByID) == "function" then
        local ok, icon = pcall(C_Item.GetItemIconByID, item)
        if ok and Plain(icon) and icon then return icon end
    end
    -- No known source: the main hand's weapon, as the game's Attack button shows it (Attack's own icon, 6603,
    -- is a blank placeholder in Forever's data: SpellMisc build 1.60.1.70959). Then Attack, if that is all.
    if not key and C_Item and type(C_Item.GetItemIconByID) == "function" and type(_G.GetInventoryItemID) == "function" then
        local okId, id = pcall(_G.GetInventoryItemID, "player", 16)
        if okId and Plain(id) and type(id) == "number" then
            local ok, icon = pcall(C_Item.GetItemIconByID, id)
            if ok and Plain(icon) and icon then return icon end
        end
    end
    local spell = key and SPELL_ICON[key] or 6603
    local get = C_Spell and C_Spell.GetSpellTexture
    if type(get) == "function" then
        local ok, icon = pcall(get, spell)
        if ok and Plain(icon) and icon then return icon end
    end
end

local function Decide(p)
    if p.decided then return end
    p.decided = true
    if pending == p then pending = nil end
    for i = #undecided, 1, -1 do if undecided[i] == p then table.remove(undecided, i) end end
    local now = ns.Now()
    if not On() then Decision("held", "off"); return end
    if p.swap then Decision("held", "swap"); return end
    local hits, why = Results(p)
    if not hits then Decision("held", why); return end
    local wf = WindfuryWhy(p.at, now)
    if wf then Decision("held", wf); return end
    -- The sources as they stood when the window opened (a weapon swapped before the decision
    -- lent its name to an earlier window's hit).
    local source, unknownWhy = OneSource(p.sources or SourceStates())
    local db = Db()
    if source and db[SETTING[source]] == false then Decision("held", "source off"); return end
    if not source and db.xaUnknown == false then Decision("held", "unknown off"); return end
    local class = Class()
    -- No known source: the one extra attack card, in the client's language (L.CARD_EXTRA: EXTRA ATTACK,
    -- EXTRA-ANGRIFF); a known source names it, in English as every spell's heading.
    local title = source and ((source == "sword" and class == "WARRIOR") and TITLE.swordWarrior or TITLE[source]) or L.CARD_EXTRA
    local shown = S.Card({ title = title, sub = #hits > 1 and ("×" .. #hits) or nil, color = CardColor(source),
        icon = Icon(source), lines = hits, anchor = p.anchor })
    if not shown then Decision("held", "cards off"); return end
    S.Sound("sndExtraAttack")
    X.lastSource = source or ("none:" .. tostring(unknownWhy))
    Decision("shown", source or unknownWhy)
end

-- The picture of an extra attack nobody can name: the main hand's weapon, never Windfury's (Display.lua, FillWindfury).
function X.UnnamedIcon() return Icon(nil) or ns.UI.SpellTexture(674) end

local function RunDecide(p)
    -- A fault in the decision is kept for /hc check (the window is dropped, nothing shown).
    local ok, err = pcall(Decide, p)
    if not ok then
        local text = "extra decide: " .. tostring(err)
        X.error = text:sub(1, 60)
        if ns.NoteError then ns.NoteError("extra decide", err) else S.lastError = text end
    end
end

-- Single-swing sources (HoJ, Thrash Blade, Flurry Axe, Sword Spec/Weaponmaster — alone or combined)
-- do not need the full 0.751 s multi-swing + Windfury tail once their extra swing(s) have landed:
-- decide promptly while the target's nameplate is still up (50 ms with Windfury absent; 301 ms with
-- a shaman in the group, or as soon as a trailing Windfury spell proc resolves).
local function DecideAt(p, now, single, lastExtraAt)
    SampleCover(now)
    local absent = cover.absentSince and cover.absentSince <= p.at - LOOKBACK
    if absent then
        return single and (lastExtraAt + FAST_SOLO) or (p.at + EXTRA_GAP + FRAME_LATER)
    end
    if single then
        return math.max(p.at + WAIT + FRAME_LATER, lastExtraAt + WF_MATCH_GAP + FRAME_LATER)
    end
    return p.at + DECIDE
end

local function CanDecideNow(p, now)
    if p.decided or p.swap then return false end
    local single = AllSingleSources(p.sources or SourceStates())
    local hits, _, lastExtraAt, swings = Results(p)
    if not hits then return false end
    if single and swings < (p.procs or 1) and now < p.at + EXTRA_GAP then return false end
    if not single and now < p.at + EXTRA_GAP then return false end
    if HasUnresolvedWf(p.at, now) then return false end
    return now >= DecideAt(p, now, single, lastExtraAt) - 1e-6
end

ScheduleEarly = function(p, reschedule)
    if not p or p.decided or p.earlyScheduled then return end
    local single = AllSingleSources(p.sources or SourceStates())
    local now = ns.Now()
    local lastExtraAt
    if single then
        local hits, _, lastAt, swings = Results(p)
        if not hits or swings < (p.procs or 1) then return end
        lastExtraAt = lastAt
    end
    local targetAt = DecideAt(p, now, single, lastExtraAt)
    if targetAt >= p.at + DECIDE - 1e-6 then return end
    if reschedule and targetAt <= now + 1e-6 then return end
    local delay = math.max(FRAME_LATER, targetAt - now)
    p.earlyScheduled = true
    ns.After(delay, function()
        p.earlyScheduled = nil
        if p.decided then return end
        local tNow = ns.Now()
        if CanDecideNow(p, tNow) then RunDecide(p)
        else ScheduleEarly(p, true) end
    end)
end

TryEarlyDecide = function()
    local now = ns.Now()
    for i = #undecided, 1, -1 do
        local p = undecided[i]
        if p and CanDecideNow(p, now) then
            ns.After(FRAME_LATER, function()
                if CanDecideNow(p, ns.Now()) then RunDecide(p) end
            end)
        end
    end
end

local function OpenWindow(now)
    local p = { at = now, entries = {}, procs = 1, prevMainAt = lastMainAt, prevMainDur = lastMainDuration }
    -- What came before the line in its own frame: the swing that set it off, and its line.
    for i = 0, histCount - 1 do
        local e = hist[((histHead + i - 1) % HIST_CAP) + 1]
        if e.at == now then p.entries[#p.entries + 1] = { at = e.at, k = e.k, text = e.text } end
    end
    p.anchor = ns.CaptureMessageAnchor and ns.CaptureMessageAnchor() or nil
    p.sources = SourceStates()
    pending = p
    undecided[#undecided + 1] = p
    SampleCover(now)
    ns.After(DECIDE, function() RunDecide(p) end)
    return p
end

function m.OnLine(_, now, event, text)
    if event == "SPELL_EXTRA_ATTACKS" then
        S.Probe(5, "ok", "line")
        fight.lines = fight.lines + 1
        if pending and now - pending.at <= EXTRA_GAP then
            -- Two procs in one window: they may still be one source (Reckoning's stored swings).
            pending.procs = pending.procs + 1
            Record(now, "xa", nil)
            return
        end
        -- An earlier window is decided by its own timer, after Windfury's wait: only its collecting ends.
        OpenWindow(now)
        Record(now, "xa", nil)
        return
    end
    if event == "SWING_DAMAGE" then Record(now, "hit", text)
    elseif event == "SWING_MISSED" then Record(now, "miss", nil) end
end

local function OnSwing(duration, hand)
    if not Wanted() then return end
    local now = ns.Now()
    if not (Plain(duration) and Plain(hand)) then Record(now, "swing?", nil); return end
    -- A ranged shot (a hunter's Auto Shot) is no melee hand: neither main nor off.
    if hand == RANGED_HAND then return end
    local main = hand == MAIN_HAND
    if main then
        if lastMainAt and now - lastMainAt <= EXTRA_GAP and (lastMainDuration or 0) >= EXTRA_MIN then
            fight.pairs = fight.pairs + 1
        end
        lastMainAt, lastMainDuration = now, type(duration) == "number" and duration or nil
    end
    Record(now, main and "main" or "off", nil)
    if S.inCombat and ns.specLinesOn == true and ns.specDigitsOn ~= false and ns.ProcCardsOn() then
        fight.linesOn = true
    end
end

local GEAR_SLOTS = { [13] = true, [14] = true, [16] = true, [17] = true }
-- The dispatch hands (m, event, ...); PLAYER_SWING carries (duration, hand) (Events.lua, OnEvent).
function m.OnEvent(_, event, a1, a2, a3)
    if not ns.ProcsOn() then
        -- During lockdown the same listeners stay registered. A roster or zone
        -- change breaks any earlier proof that there was no Windfury source.
        if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" or event == "LOADING_SCREEN_ENABLED" then
            cover.absentSince = nil
        end
        return
    end
    if event == "PLAYER_SWING" then
        OnSwing(a1, a2)
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        if not Plain(a1) or type(a1) ~= "number" or GEAR_SLOTS[a1] then
            local wanted = Wanted()
            ReadGear()
            -- Gear may bring the first source (Hand of Justice put on): the lines are asked for anew,
            -- out of combat at once, else as it ends.
            if Wanted() ~= wanted then S.Wants() end
            SampleCover()
            local now = ns.Now()
            X.swapAt = now
            -- Every window still waiting that the swap can touch is held (not only the newest).
            for _, w in ipairs(undecided) do
                if now >= w.at - LOOKBACK then w.swap = true end
            end
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if Class() ~= "PALADIN" or not Wanted() or not Plain(a3) or type(a3) ~= "number" or a3 == COMMAND_PROC then return end
        local name = S.SpellName(a3)
        local seals = ns.sealByName
        if name and type(seals) == "table" and seals[name] then
            lastSeal = name == S.SpellName(COMMAND_SEAL) and "command" or "other"
        end
    elseif event == "LOADING_SCREEN_ENABLED" then
        cover.loading, cover.absentSince, cover.listenSince = true, nil, nil
    elseif event == "LOADING_SCREEN_DISABLED" then
        cover.loading = nil
        SampleCover()
    elseif event == "PLAYER_TARGET_CHANGED" then
        pending = nil
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
        if event == "PLAYER_ENTERING_WORLD" then ReadGear() end
        SampleCover()
    end
end

local function Pause()
    gear.paused, gear.read = true, nil
    pending, lastMainAt, lastMainDuration = nil, nil, nil
    for i = 1, #hist do hist[i].text = nil end
    histHead, histCount = 1, 0
    for i = #undecided, 1, -1 do
        undecided[i].decided = true
        undecided[i] = nil
    end
    cover.listenSince = nil
    if not S.inCombat then cover.absentSince = nil end
end

function m.OnOptionCombat()
    if not ns.ProcsOn() then Pause(); return end
    if gear.paused then ReadGear() end
    SampleCover()
end

function m.OnProfile()
    if not ns.ProcsOn() then Pause(); return end
    ReadGear()
    SampleCover()
end

function m.OnCombat(_, entering)
    if not ns.ProcsOn() then Pause(); return end
    SampleCover()
    if entering then
        fight.lines, fight.pairs, fight.linesOn = 0, 0, false
    elseif fight.pairs > 0 and fight.lines == 0 and fight.linesOn then
        -- Extra swings came (two main hand swings this close) and no line in the extra attacks' colour:
        -- the colour did not reach this client.
        S.Probe(5, "no", "swings, no line")
    end
end

-- ---------------------------------------------------------------------------------------------
-- /hc check: the sources as they stand (T/F/?), what Windfury's coverage is, the last decision.
-- ---------------------------------------------------------------------------------------------
local function TF(v) return v == true and "T" or (v == false and "F" or "?") end
-- Called for an inactive module too (a caster: Specs.lua, S.CheckLines): no frame needed, the reason first.
function m.Check(_, add)
    if not S.Active(m) then add("active=no why=class"); return end
    local st = SourceStates()
    local db = Db() or {}
    local changed = {}
    for k, v in pairs(m.defaults) do if db[k] ~= nil and db[k] ~= v then changed[#changed + 1] = k .. "=" .. tostring(db[k]) end end
    if db.sndExtraAttack ~= nil and db.sndExtraAttack ~= ns.DEFAULTS.sndExtraAttack then changed[#changed + 1] = "sndExtraAttack=on" end
    table.sort(changed)
    add("changed=" .. (#changed > 0 and table.concat(changed, ","):sub(1, 60) or "none"))
    add("show=" .. TF(On()) .. " lines=" .. TF(Wanted()) .. (On() and "" or (" why=" .. (not ns.ProcCardsOn(db) and "addonOff" or "option"))))
    -- Without the extra-attack line of the HIVE log there is nothing to start from.
    if ns.db and ns.db.logExtraAttacks == false then add("silent: extra-attack line off (Combat log page)") end
    if type(ns.LogForeign) == "function" then
        local okF, foreign = pcall(ns.LogForeign)
        if okF and Plain(foreign) and (foreign == "nsctr" or foreign == "msbt") then
            local hasXa = false
            local proof = type(ns.CaptureLogProof) == "function" and ns.CaptureLogProof() or nil
            if type(proof) == "table" and type(proof.entries) == "table" then
                for _, entry in ipairs(proof.entries) do
                    if type(entry) == "table" and entry.event == "SPELL_EXTRA_ATTACKS" then
                        hasXa = true; break
                    end
                end
            else
                local cur = _G.Blizzard_CombatLog_CurrentSettings
                local evs = type(cur) == "table" and type(cur.filters) == "table"
                    and type(cur.filters[1]) == "table" and cur.filters[1].eventList
                local pal = type(cur) == "table" and type(cur.colors) == "table" and cur.colors.eventColoring
                local c = type(pal) == "table" and pal.SPELL_EXTRA_ATTACKS
                if type(evs) == "table" and evs.SPELL_EXTRA_ATTACKS == true and type(c) == "table"
                    and Plain(c.r) and Plain(c.g) and Plain(c.b)
                    and not (math.abs(c.r - 0.5) <= 0.02 and math.abs(c.g - 0.5) <= 0.02 and math.abs(c.b - 0.5) <= 0.02) then
                    hasXa = true
                end
            end
            if not hasXa then add("silent: " .. foreign .. " filter omits/greys SPELL_EXTRA_ATTACKS") end
        end
    end
    add("src rk=" .. TF(st.reckoning) .. " sw=" .. TF(st.sword) .. " tb=" .. TF(st.thrash) .. " if=" .. TF(st.ironfoe)
        .. " fa=" .. TF(st.flurryAxe) .. " hoj=" .. TF(st.hoj))
    -- The own class's talents only (as the talents line of the SP block).
    local class = Class()
    if class == "WARRIOR" then add("wm=" .. TF(S.Talent("weaponmaster")))
    elseif class == "ROGUE" then add("hs=" .. TF(S.Talent("hackAndSlash")))
    elseif class == "PALADIN" then add("uw=" .. TF(S.Talent("unsealedWrath"))) end
    add("gear=" .. (gear.read and "read" or ("?" .. tostring(gear.why or ""))) .. " blade=" .. TF(gear.sword) .. "/" .. TF(gear.swordOrAxe))
    local one, why = OneSource(st)
    add("title=" .. (one or ("neutral:" .. tostring(why))))
    local now = ns.Now()
    local absent = cover.absentSince and string.format("%.0fs", math.min(9999, now - cover.absentSince)) or "-"
    local listen = cover.listenSince and string.format("%.0fs", math.min(9999, now - cover.listenSince)) or "-"
    add("wf absent=" .. absent .. " heard=" .. listen .. " watch=" .. TF(X.watching == true) .. " sigs=" .. #X.wfSeen .. " sp=" .. #X.wfSpellAts)
    add("sealcard=" .. TF(SealCardPossible()) .. " seal=" .. tostring(lastSeal or "?"))
    add("shown=" .. X.shown .. " held=" .. X.held)
    if X.last then add("last=" .. X.last.what .. (X.last.why and ("(" .. X.last.why .. ")") or "")) end
    if X.lastSource then add("lastSource=" .. tostring(X.lastSource)) end
    if pending then add("window open") end
    add("undecided=" .. #undecided .. " fightLines=" .. fight.lines .. " fightPairs=" .. fight.pairs)
    -- Hand of Justice's sound (Detect.lua, D.HojSound; Events.lua, ns.HojOnly): on or off, and why not, from the
    -- same worn items and talents (HoJ worn; no Thrash Blade, Ironfoe or Flurry Axe; Reckoning and Sword
    -- Specialization proved not learned). A swing with a Windfury signal stays quiet as well.
    local hojWhy, paused = nil, ns.HojSoundPause(db)
    if ns.WarningsOnly(db) then hojWhy = "warningsOnly"
    elseif db.procModule == false then hojWhy = "procModule"
    elseif (db.sndHoJ or "none") == "none" then hojWhy = "option"
    elseif paused then hojWhy = paused
    elseif st.hoj ~= true then hojWhy = st.hoj == false and "noHoJ" or "gear?"
    elseif st.thrash ~= false or st.ironfoe ~= false or st.flurryAxe ~= false then hojWhy = "otherItem"
    elseif st.reckoning ~= false or st.sword ~= false then hojWhy = "talent?"
    end
    add("hojSound=" .. (hojWhy and ("off(" .. hojWhy .. ")") or "on(no wf signal)"))
    if X.error then add("error=" .. X.error) end
end

-- Its sound stands with Windfury's and Hand of Justice's on the Sounds page (Options.lua), for every melee class.
S.SoundRow({ key = "sndExtraAttack", label = "XA_SND", tip = "XA_SND_TIP", group = "all", section = "SEC_EXTRA", placed = true })

-- ---------------------------------------------------------------------------------------------
-- Use the combat renderer for the three examples. Their shorter tails leave
-- a clear gap between cards without shrinking the icon, caption or amounts.
local CARD = { SOLID = 166, FADE = 24, H = 64, LEAD = 12, PAD = 13, TEXT = 62, GAP = 10 }
X.CARD = CARD
function X.SampleCard(parent, title, amount, source, sub)
    local f = ns.NewMessage(parent)
    f:SetFrameStrata(parent:GetFrameStrata())
    f:SetFrameLevel(parent:GetFrameLevel() + 1)
    f.cardFade:SetSize(CARD.FADE, CARD.H)
    f.head:SetWordWrap(false)
    f.main:SetWordWrap(false)
    local payload = { title = title, text = amount, sub = sub, still = true, preview = true }
    function f.RefreshSample(c)
        payload.color = c
        payload.icon = Icon(source) or ns.UI.SpellTexture(674) or "Interface\\Icons\\INV_Misc_QuestionMark"
        ns.FillMessage(f, "spec", payload)
        f.icon:ClearAllPoints()
        local corner = f.hpMirrored and "TOPRIGHT" or "TOPLEFT"
        f.icon:SetPoint(corner, f, corner, f.hpMirrored and -CARD.LEAD or CARD.LEAD, -CARD.PAD)
        -- The real figures use Overpass under the house caption. These are
        -- plain sample strings, so apply the same font before measuring them.
        ns.SetFont(f.main, 31, "OUTLINE", ns.BodyFont(), true)
        f.main:SetTextColor(1, 1, 1)
        -- Only these fixed examples are measured. Leave the full title (notably
        -- Sword Specialization) and both Ironfoe hits on the solid background.
        local text = math.max(ns.UI.TextWidth(f.head), ns.UI.TextWidth(f.main))
        local solid = math.max(CARD.SOLID, CARD.TEXT + math.ceil(text) + 6)
        -- Allow for pixel rounding when the preview scales down. Both
        -- numbers in "251 + 263" must fit on one line on either side.
        f.head:SetWidth(solid - CARD.TEXT - 1)
        f.main:SetWidth(solid - CARD.TEXT - 1)
        f.card:SetSize(solid, CARD.H)
        f:SetSize(solid + CARD.FADE, CARD.H)
        return solid + CARD.FADE
    end
    return f
end

-- ---------------------------------------------------------------------------------------------
-- The page: ALL CLASSES → Extra attacks.
-- ---------------------------------------------------------------------------------------------
S.Page({
    key = "extra", group = "all", name = L.XA_PAGE, module = m, order = 10, icon = 674,   -- Dual Wield's crossed blades
    build = function(page, kit)
        local L2 = kit.L
        kit.Heading(page, L2.XA_SEC_CARDS, 674)
        kit.ToggleRow(page, "xaShow", L2.XA_SHOW, L2.XA_SHOW_TIP, L2.XA_SHOW_HINT)
        kit.SegmentRow(page, "xaColor", L2.XA_COLOR, L2.XA_COLOR_TIP, 200,
            { { "class", L2.XA_COLOR_CLASS }, { "neutral", L2.XA_COLOR_NEUTRAL } }).dimBy = "xaShow"
        kit.Heading(page, L2.XA_SEC_SOURCES, 16459)
        kit.Needs(kit.ToggleRow(page, "xaReckoning", L2.XA_RECKONING, L2.XA_SOURCE_TIP), "reckoning").dimBy = "xaShow"
        -- Rogue: Hack and Slash; warrior: Weaponmaster ("Needs" where missing).
        -- One of the two: each class has only its own (the other reads nil), whatever class the page was built for.
        local swordRow = kit.ToggleRow(page, "xaSword", L2.XA_SWORD, L2.XA_SWORD_TIP)
        kit.Needs(swordRow, { "hackAndSlash", "weaponmaster" })
        swordRow.dimBy = function()
            local db = Db()
            local class = Class()
            return (db and db.xaShow == false) or not (class == "ROGUE" or class == "WARRIOR")
        end
        for _, row in ipairs({ { "xaThrash", L2.XA_THRASH }, { "xaIronfoe", L2.XA_IRONFOE }, { "xaFlurryAxe", L2.XA_FLURRY_AXE },
            { "xaHoj", L2.XA_HOJ } }) do
            kit.ToggleRow(page, row[1], row[2], L2.XA_SOURCE_TIP).dimBy = "xaShow"
        end
        kit.ToggleRow(page, "xaUnknown", L2.XA_UNKNOWN, L2.XA_UNKNOWN_TIP).dimBy = "xaShow"
    end,
    sample = function(parent)
        local f = CreateFrame("Frame", nil, parent)
        local class = Class()
        -- Each class's own example: Reckoning (paladin), Thrash Blade (warrior), Sword Specialization (rogue), else
        -- Hand of Justice, which every melee class can wear.
        local firstSource = class == "PALADIN" and "reckoning" or (class == "WARRIOR" and "thrash" or (class == "ROGUE" and "sword" or "hoj"))
        local firstOpt = SETTING[firstSource]
        local a = X.SampleCard(f, TITLE[firstSource], "312", firstSource)
        a:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        local b = X.SampleCard(f, TITLE.ironfoe, "251 + 263", "ironfoe", "×2")
        b:SetPoint("TOPLEFT", a, "TOPRIGHT", CARD.GAP, 0)
        local c = X.SampleCard(f, L.CARD_EXTRA or "Extra attack", "301")
        c:SetPoint("TOPLEFT", b, "TOPRIGHT", CARD.GAP, 0)
        local function Refresh()
            local db = Db()
            local cardColor = CardColor(firstSource)
            local width = a.RefreshSample(cardColor) + b.RefreshSample(cardColor) + c.RefreshSample(NEUTRAL)
            f:SetSize(width + 2 * CARD.GAP, CARD.H)
            local on = not db or db.xaShow ~= false
            a:SetAlpha((on and (not db or db[firstOpt] ~= false)) and 1 or 0.35)
            b:SetAlpha((on and (not db or db.xaIronfoe ~= false)) and 1 or 0.35)
            c:SetAlpha((on and (not db or db.xaUnknown ~= false)) and 1 or 0.35)
        end
        Refresh()
        f.Scale = ns.MessageScale
        f.Refresh = Refresh
        f.cards = { a, b, c }
        return f
    end,
})

-- Not built, and why:
--   * C_DamageMeter after a fight in /hc check: the API is there (Gethe/wow-ui-source 3d8abb1,
--     Blizzard_APIDocumentationGenerated/DamageMeterDocumentation.lua; SecretWhenInCombat), but it gives
--     each spell's total and per-second amounts only, no number of hits. Held against the cards it would
--     need amounts, which /hc check never shows and HIVE never adds up; an extra swing is in the melee
--     total besides. Counts by spell ID alone would say nothing the cards do not.
--   * Stormstrike's window (shaman) and Shank's with an energy curve (rogue): see Rogue.lua's foot.

return X
