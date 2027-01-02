-- RealLoot.lua: Tarnished Undermine Real boss-loot reminder for WoW Forever (Interface 16001).
--
-- Reminds the player after killing a verified Tarnished Undermine Real dungeon boss to loot
-- their daily currency (Currency ID 3469, icon 133799 / INV_Misc_Coin_16), since unlooted Reals
-- are lost and not mailed. Whitelist first, to avoid false positives:
--   * 81 Forever dungeon boss encounterIDs across Sunken Temple, BRD, LBRS/UBRS,
--     Dire Maul, Scholomance, Stratholme, Blackmaw Hold and The Shaper's Terrace (plus an
--     explicit NON_DROP list of 32 confirmed non-Real encounters that Auto-Learn never learns).
--   * By IDs only, in any language: uses ENCOUNTER_END, LOOT_READY/LOOT_OPENED/
--     LOOT_CLOSED, GetInstanceInfo, C_CurrencyInfo.GetCurrencyInfo(3469), CURRENCY_DISPLAY_UPDATE
--     and GetSecondsUntilDailyReset.
--   * Separates visible card display (dismiss/auto-hide) from pending loot attribution (60 min
--     window while in the dungeon; survives dismiss, timer expiry and corpse-run zone transitions)
--     so looting a boss always locks its daily state and never misattributes Reals to Auto-Learn.
--   * No frames are created and no events registered at file load time;
--     the HUD card frame is pre-built out of combat on PLAYER_ENTERING_WORLD.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L, UI = ns.Plain, ns.L, ns.UI

local RL = {}
ns.RealLoot = RL

local CURRENCY_ID = 3469
local ICON_FALLBACK = "Interface\\Icons\\INV_Misc_Coin_16"
local MIN_PLAYER_LEVEL = 55
local CONFIRM_SECS = 1.6
local SAMPLE_QTY, SAMPLE_CAP = 24, 250
local FADE_SECS = UI.MOTION.LEAVE
local PENDING_TTL = 3600
local LEARN_WINDOW = 180
local LOOT_MATCH_SECS = 15
local QUEUE_MAX = 6
-- Only the coin and its words are clickable. Keep max room for a queue or near-cap balance; the anchor hugs Fit().
local CARD_W, CARD_H, DEFAULT_W = 256, 40, 136
local COIN_SIZE, GAP, PAD = 26, 8, 10
local TEXT_X = PAD + COIN_SIZE + GAP

local TOK, SIG = UI.COLOR, UI.SIGNAL
local COL = {
    ink = S.INK,
    inset = TOK.inset,
    line = TOK.line,
    text = TOK.text,
    dim = TOK.dim,
    goldLine = SIG.now.line,
    goldText = SIG.now.text,
    okLine = SIG.run.line,
    okText = SIG.run.text,
}

S.Text({
    REAL_PAGE = { "Undermine Reals", "Undermine Reals" },
    REAL_ANCHOR = { "Undermine Reals", "Undermine Reals" },
    REAL_KICKER = { "Loot Real", "Real looten" },
    REAL_LOOTED = { "+%d Real", "+%d Real" },
    REAL_DISMISS = { "Click to hide", "Klick blendet aus" },
    REAL_CHECKED = { "Done for today", "Für heute erledigt" },
    REAL_MORE = { "+%d more", "+%d weitere" },
    REAL_CONFIRM = { "Looted Reals", "Gelootete Reals" },
    REAL_CONFIRM_TIP = { "A short green +1 when you get one.", "Ein kurzes grünes +1, wenn du einen bekommst." },
    REAL_DURATION = { "Hide after", "Ausblenden nach" },
    REAL_DURATION_TIP = {
        "The boss still counts if you loot him later.",
        "Der Boss zählt auch, wenn du ihn später lootest.",
    },
    REAL_SCALE_TIP = { "", "" },
    REAL_AUTOLEARN = { "Learn New Bosses", "Neue Bosse merken" },
    REAL_AUTOLEARN_HINT = { "", "" },
    REAL_AUTOLEARN_TIP = {
        "Remembers a boss that isn't on the list once he really gave you a Real.",
        "Merkt sich einen Boss, der nicht auf der Liste steht, sobald er dir wirklich einen Real gegeben hat.",
    },
    REAL_SEC_TODAY = { "Looted Today", "Heute gelootet" },
    REAL_RESETS_IN = { "Resets in %dh %02dm", "Reset in %d Std. %02d Min." },
    REAL_RESETS_SOON = { "Resets in %dm", "Reset in %d Min." },
    REAL_TOTAL = { "Bosses Today", "Bosse heute" },
    REAL_TODAY_SHORT = { "%s · %d/%d", "%s · %d/%d" },
    REAL_PREVIEW = { "Preview", "Vorschau" },
    REAL_PREVIEW_TIP = { "", "" },
    REAL_RESET_TODAY = { "Reset Today", "Heute zurücksetzen" },
    REAL_RESET_TODAY_TIP = {
        "Clears today's boss list for this character.",
        "Leert die heutige Bossliste für diesen Charakter.",
    },
    REAL_RESET_LEARNED = { "Forget New Bosses", "Gelernte löschen" },
    REAL_RESET_LEARNED_TIP = { "Only the ones HIVE learned from you.", "Nur die, die HIVE bei dir dazugelernt hat." },
    REAL_SAMPLE_BOSS = { "General Angerforge", "General Angerforge" },
})

-- WoW Forever (1.60.1.71091) DungeonEncounter IDs confirmed to drop Tarnished Undermine Real
-- (DB2 + community drop logs; Sunken Temple Jammal'an/Dreamscythe/Weaver also observed live).
local DUNGEONS = {
    {
        mapID = 109, short = "ST", name = "Sunken Temple", nameDE = "Versunkener Tempel",
        bosses = { 3582, 3589, 3588, 3586, 3583, 3584 },
    },
    {
        mapID = 230, short = "BRD", name = "Blackrock Depths", nameDE = "Schwarzfelstiefen",
        bosses = { 232, 234, 235, 236, 237, 238, 239, 242, 244, 2789, 2790 },
    },
    {
        mapID = 229, short = "BRS", name = "LBRS / UBRS", nameDE = "LBRS / UBRS",
        bosses = { 267, 268, 269, 270, 271, 273, 274, 275, 3062, 3063, 3068, 3069 },
    },
    {
        mapID = 429, short = "DM", name = "Dire Maul", nameDE = "Düsterbruch",
        bosses = { 2792, 343, 344, 345, 346, 350, 347, 348, 349, 361, 368 },
    },
    {
        mapID = 289, short = "Scholo", name = "Scholomance", nameDE = "Scholomance",
        bosses = { 2805, 2804, 2811, 2809, 2813, 2810, 2803, 2802, 2808, 2812, 2807, 2806, 2801 },
    },
    {
        mapID = 329, short = "Strat", name = "Stratholme", nameDE = "Stratholme",
        bosses = { 472, 474, 475, 476, 477, 478, 479, 480, 481, 482, 483, 484, 2798, 2797 },
    },
    {
        mapID = 2974, short = "Blackmaw", name = "Blackmaw Hold", nameDE = "Blackmaw Hold",
        bosses = { 3315, 3316, 3322, 3323, 3327, 3334, 3336 },
    },
    {
        mapID = 3001, short = "Shaper", name = "The Shaper's Terrace", nameDE = "The Shaper's Terrace",
        bosses = { 3498, 3499, 3500, 3501, 3502, 3504, 3507 },
    },
}

-- Confirmed Forever non-drop encounters that Auto-Learn must never record:
-- Sunken Temple Hazzas/Weaver, BRD low/event/chest/Stilgiss/Vault/Seven/Ribbly/Plugger,
-- BRS Zigris/Valthalak, DM North guards/Cho'Rush/rares, Scholo Kormok,
-- Strat rares/summons, Shaper's Terrace raptors.
local NON_DROP = {
    [3585] = true, [3587] = true,
    [227] = true, [228] = true, [229] = true, [230] = true, [231] = true,
    [233] = true, [240] = true, [241] = true, [243] = true, [2791] = true,
    [272] = true, [3070] = true,
    [362] = true, [363] = true, [364] = true, [365] = true, [366] = true,
    [367] = true, [2793] = true, [2794] = true,
    [3055] = true,
    [473] = true, [2795] = true, [2796] = true, [2799] = true, [2800] = true,
    [3503] = true, [3505] = true, [3597] = true, [3600] = true,
}

local BOSS_TO_DUNGEON, DUNGEON_BY_MAP = {}, {}
for i = 1, #DUNGEONS do
    local d = DUNGEONS[i]
    DUNGEON_BY_MAP[d.mapID] = d
    for j = 1, #d.bosses do
        BOSS_TO_DUNGEON[d.bosses[j]] = d
    end
end
RL.CURRENCY_ID = CURRENCY_ID
RL.DUNGEONS = DUNGEONS
RL.BOSS_TO_DUNGEON = BOSS_TO_DUNGEON
RL.NON_DROP = NON_DROP

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    ZONE_CHANGED_NEW_AREA = true,
    PLAYER_UNGHOST = true,
    PLAYER_ALIVE = true,
    PLAYER_REGEN_DISABLED = true,
    ENCOUNTER_START = true,
    ENCOUNTER_END = true,
    LOOT_READY = true,
    LOOT_OPENED = true,
    LOOT_CLOSED = true,
    CURRENCY_DISPLAY_UPDATE = true,
}

local m = S.Module({
    key = "realLoot",
    classes = nil,
    defaults = {
        realLoot = true,
        realConfirm = true,
        realDuration = 90,
        realScale = 1,
        realAutoLearn = true,
        sndRealLoot = "none",
    },
    events = EVENTS,
    -- A boss can die and be looted before the rest of the pack goes down.
    -- Enabling the module establishes its own currency baseline immediately.
    resumeEvents = {
        ENCOUNTER_END = true, LOOT_READY = true, LOOT_OPENED = true,
        LOOT_CLOSED = true, CURRENCY_DISPLAY_UPDATE = true,
    },
})
RL.module = m
S.Want(EVENTS)

local function Db() return ns.db or ns.DEFAULTS end
local function Off() return Db().realLoot == false end
local function German() return _G.GetLocale and _G.GetLocale() == "deDE" end

local function NowEpoch()
    local fn = _G.GetServerTime
    if type(fn) == "function" then
        local ok, v = pcall(fn)
        if ok and Plain(v) and type(v) == "number" and v > 0 then return v end
    end
    local tfn = _G.time
    if type(tfn) == "function" then
        local ok, t = pcall(tfn)
        if ok and Plain(t) and type(t) == "number" then return t end
    end
    return 0
end

local function SecondsUntilReset()
    local dt = _G.C_DateAndTime
    if dt and type(dt.GetSecondsUntilDailyReset) == "function" then
        local ok, secs = pcall(dt.GetSecondsUntilDailyReset)
        if ok and Plain(secs) and type(secs) == "number" and secs > 0 then return secs, "api" end
    end
    return 86400, "86400"
end

local function InCombat()
    local fn = _G.InCombatLockdown
    if type(fn) == "function" then
        local ok, v = pcall(fn)
        if ok and Plain(v) and v == true then return true end
    end
    return false
end

local function PlayerDead()
    local fn = _G.UnitIsDeadOrGhost
    if type(fn) ~= "function" then return false end
    local ok, dead = pcall(fn, "player")
    return ok and Plain(dead) and dead == true
end

local function ReadCurrency()
    local ci = _G.C_CurrencyInfo
    if not (ci and type(ci.GetCurrencyInfo) == "function") then return nil, nil, nil end
    local ok, info = pcall(ci.GetCurrencyInfo, CURRENCY_ID)
    if not (ok and type(info) == "table") then return nil, nil, nil end
    local qty = (Plain(info.quantity) and type(info.quantity) == "number") and info.quantity or nil
    local maxQty = (Plain(info.maxQuantity) and type(info.maxQuantity) == "number") and info.maxQuantity or nil
    local icon = (Plain(info.iconFileID) and (type(info.iconFileID) == "number" or type(info.iconFileID) == "string"))
        and info.iconFileID or nil
    return qty, maxQty, icon
end

local function ReadInstance()
    local fn = _G.GetInstanceInfo
    if type(fn) ~= "function" then return nil, nil end
    local ok, _, instanceType, _, _, _, _, _, mapID = pcall(fn)
    if not ok then return nil, nil end
    local it = (Plain(instanceType) and type(instanceType) == "string") and instanceType or nil
    local id = (Plain(mapID) and type(mapID) == "number" and mapID >= 0) and mapID or nil
    return it, id
end

local function PlayerLevel()
    local fn = _G.UnitLevel
    if type(fn) ~= "function" then return nil end
    local ok, lvl = pcall(fn, "player")
    if ok and Plain(lvl) and type(lvl) == "number" then return lvl end
    return nil
end

-- ---------------------------------------------------------------------------------------------
-- Runtime state
-- ---------------------------------------------------------------------------------------------
local st = {
    charKey = nil,
    lastQty = nil,
    lastMax = nil,
    icon = nil,
    mapID = nil,
    instanceType = nil,
    corpseRun = false,
    loadedPending = false,
    pending = {},    -- unlooted verified bosses: { id, name, mapID, killedAt, killedEpoch, startedAt, expiresAt, dismissed }
    untracked = {},  -- recent unlisted non-NON_DROP dungeon/raid kills awaiting auto-learn: { id, mapID, at }
    lootName = nil,  -- boss name captured at LOOT_OPENED for multi-boss matching
    lootVia = nil,   -- how LOOT_OPENED resolved lootName (guidT/guidM/guidMiss/target/mouseover/none)
    lastMatch = nil, -- how PickPendingToCredit attributed the last Real (guidT/guidM/target/mouseover/vis/recent)
    lootOpen = false,
    lootAt = 0,
    confirm = nil,   -- { name, mapID, qty, maxQty, delta, startedAt, expiresAt }
    demo = false,
    demoEntry = nil, -- isolated preview entry (never touches st.pending)
    demoToken = 0,
    unlocked = false,
    card = nil,
    sampleCard = nil,
    todayUI = nil,
}
RL.state = st

local function RealIcon(fromTick)
    if fromTick or Off() then return st.icon or ICON_FALLBACK end
    local _, _, icon = ReadCurrency()
    if icon then st.icon = icon; return icon end
    return st.icon or ICON_FALLBACK
end

local function MigrateLegacyTable(tbl, key, name, realm, fromUnit)
    if type(tbl) ~= "table" or tbl[key] ~= nil then return end
    if realm == "Forever" or realm == "Realm" then return end
    local old = name .. "-Forever"
    if tbl[old] ~= nil then
        tbl[key] = tbl[old]
        tbl[old] = nil
        return
    end
    old = name .. "-Realm"
    if tbl[old] ~= nil then
        tbl[key] = tbl[old]
        tbl[old] = nil
        return
    end
    local normFn = _G.GetNormalizedRealmName
    if type(normFn) == "function" then
        local okR, r = pcall(normFn)
        if okR and Plain(r) and type(r) == "string" and r ~= "" and r ~= realm then
            old = name .. "-" .. r
            if tbl[old] ~= nil then
                tbl[key] = tbl[old]
                tbl[old] = nil
                return
            end
        end
    end
    if fromUnit and type(_G.GetRealmName) == "function" then
        local okR, r = pcall(_G.GetRealmName)
        if okR and Plain(r) and type(r) == "string" and r ~= "" and r ~= realm then
            old = name .. "-" .. r
            if tbl[old] ~= nil then
                tbl[key] = tbl[old]
                tbl[old] = nil
            end
        end
    end
end

---@return string
local function RefreshCharKey()
    local nameFn = _G.UnitName
    local okN, name, sub = false, nil, nil
    if type(nameFn) == "function" then okN, name, sub = pcall(nameFn, "player") end
    if not (okN and Plain(name) and type(name) == "string" and name ~= "" and name ~= "Unknown") then
        return st.charKey or "Player-Forever"
    end
    local realm, fromUnit
    if Plain(sub) and type(sub) == "string" and sub ~= "" then
        realm, fromUnit = sub, true
    end
    if not realm then
        local realmFn = _G.GetRealmName
        if type(realmFn) == "function" then
            local okR, r = pcall(realmFn)
            if okR and Plain(r) and type(r) == "string" and r ~= "" then realm = r end
        end
    end
    if not realm then
        local normFn = _G.GetNormalizedRealmName
        if type(normFn) == "function" then
            local okR, r = pcall(normFn)
            if okR and Plain(r) and type(r) == "string" and r ~= "" then realm = r end
        end
    end
    realm = realm or "Forever"
    local key = name .. "-" .. realm
    st.charKey = key
    local db = ns.db
    if db then
        MigrateLegacyTable(db.realDaily, key, name, realm, fromUnit)
        MigrateLegacyTable(db.realPending, key, name, realm, fromUnit)
    end
    return key
end

---@return string
local function CharKey()
    if st.charKey and InCombat() then return st.charKey end
    return RefreshCharKey()
end
RL.CharKey = CharKey

-- ---------------------------------------------------------------------------------------------
-- Per-character daily lockout and safe auto-learn persistence (HIVECombatDB.realDaily/realLearned)
-- ---------------------------------------------------------------------------------------------
local function DailyTable(create)
    local db = ns.db
    if not db then return nil end
    if type(db.realDaily) ~= "table" then
        if not create then return nil end
        db.realDaily = {}
    end
    local key = CharKey()
    if type(db.realDaily[key]) ~= "table" then
        if not create then return nil end
        db.realDaily[key] = {}
    end
    return db.realDaily[key]
end

local function LearnedTable(create)
    local db = ns.db
    if not db then return nil end
    if type(db.realLearned) ~= "table" then
        if not create then return nil end
        db.realLearned = {}
    end
    return db.realLearned
end

local function PruneLearned()
    local db = ns.db
    if not (db and type(db.realLearned) == "table") then return end
    local kept = false
    for id in pairs(db.realLearned) do
        if BOSS_TO_DUNGEON[id] or NON_DROP[id] then
            db.realLearned[id] = nil
        else
            kept = true
        end
    end
    if not kept then db.realLearned = nil end
end

local function InvalidateCardCache()
    st.summaryMap, st.summaryText, st.summaryResetAt = nil, nil, nil
    st.pillExtra, st.pillSecs, st.pillQty, st.pillMax, st.pillStr, st.pillTip = nil, nil, nil, nil, nil, nil
end

local function PruneDaily(nowEpoch)
    local db = ns.db
    if not (db and type(db.realDaily) == "table") then return end
    nowEpoch = nowEpoch or NowEpoch()
    local pruned = false
    for charName, map in pairs(db.realDaily) do
        if type(map) == "table" then
            local kept = false
            for encID, resetAt in pairs(map) do
                if NON_DROP[encID] or type(resetAt) ~= "number" or resetAt <= nowEpoch then
                    map[encID] = nil
                    pruned = true
                else
                    kept = true
                end
            end
            if not kept then db.realDaily[charName] = nil end
        else
            db.realDaily[charName] = nil
            pruned = true
        end
    end
    if pruned then InvalidateCardCache() end
end
RL.PruneDaily = PruneDaily

local function IsLootedToday(encounterID, nowEpoch)
    local daily = DailyTable(false)
    if not daily then return false end
    local resetAt = daily[encounterID]
    if type(resetAt) ~= "number" then return false end
    nowEpoch = nowEpoch or NowEpoch()
    if resetAt <= nowEpoch then
        daily[encounterID] = nil
        InvalidateCardCache()
        return false
    end
    return true
end
RL.IsLootedToday = IsLootedToday

local function MarkLootedToday(encounterID, nowEpoch)
    local daily = DailyTable(true)
    if not daily then return end
    nowEpoch = nowEpoch or NowEpoch()
    daily[encounterID] = nowEpoch + SecondsUntilReset()
end

local function SavePending()
    local db = ns.db
    if not db then return end
    local key = CharKey()
    if #st.pending == 0 then
        if type(db.realPending) == "table" then
            db.realPending[key] = nil
            if next(db.realPending) == nil then db.realPending = nil end
        end
        return
    end
    if type(db.realPending) ~= "table" then db.realPending = {} end
    local nowT, nowEpoch = ns.Now(), NowEpoch()
    local list = {}
    for i = 1, #st.pending do
        local e = st.pending[i]
        local rem = math.max(0, (e.expiresAt or nowT) - nowT)
        list[i] = {
            id = e.id,
            name = e.name,
            mapID = e.mapID,
            killedEpoch = e.killedEpoch or nowEpoch,
            expiresEpoch = nowEpoch + rem,
            dismissed = e.dismissed == true,
        }
    end
    db.realPending[key] = list
end

local function LoadPending()
    if st.loadedPending then return end
    local db = ns.db
    if not db then return end
    st.loadedPending = true
    if type(db.realPending) ~= "table" then return end
    local saved = db.realPending[CharKey()]
    if type(saved) ~= "table" or #saved == 0 then return end
    local nowT, nowEpoch = ns.Now(), NowEpoch()
    PruneDaily(nowEpoch)
    local seen = {}
    for i = 1, #st.pending do seen[st.pending[i].id] = true end
    for i = 1, #saved do
        local r = saved[i]
        if type(r) == "table" and type(r.id) == "number" and not seen[r.id] and not NON_DROP[r.id] then
            local kEpoch = type(r.killedEpoch) == "number" and r.killedEpoch or nowEpoch
            local age = math.max(0, nowEpoch - kEpoch)
            if age <= PENDING_TTL and not IsLootedToday(r.id, nowEpoch) then
                local eEpoch = type(r.expiresEpoch) == "number" and r.expiresEpoch or 0
                local rem = math.max(0, eEpoch - nowEpoch)
                st.pending[#st.pending + 1] = {
                    id = r.id,
                    name = type(r.name) == "string" and r.name or ("Boss #" .. tostring(r.id)),
                    mapID = type(r.mapID) == "number" and r.mapID or nil,
                    killedAt = nowT - age,
                    killedEpoch = kEpoch,
                    startedAt = nowT,
                    expiresAt = nowT + rem,
                    dismissed = r.dismissed == true,
                }
                seen[r.id] = true
            end
        end
    end
    SavePending()
end

local function IsEligibleBoss(encounterID)
    if BOSS_TO_DUNGEON[encounterID] then return true, "whitelist" end
    if NON_DROP[encounterID] then return false, "nondrop" end
    local learned = LearnedTable(false)
    if learned and learned[encounterID] ~= nil then return true, "learned" end
    return false, nil
end
RL.IsEligibleBoss = IsEligibleBoss

local function CountLearned()
    local learned = LearnedTable(false)
    if not learned then return 0 end
    local n = 0
    for id in pairs(learned) do
        if not NON_DROP[id] and not BOSS_TO_DUNGEON[id] then n = n + 1 end
    end
    return n
end

local function CountDungeonToday(d, nowEpoch)
    local daily = DailyTable(false)
    if not daily then return 0, #d.bosses end
    nowEpoch = nowEpoch or NowEpoch()
    local got = 0
    for i = 1, #d.bosses do
        local exp = daily[d.bosses[i]]
        if type(exp) == "number" and exp > nowEpoch then got = got + 1 end
    end
    return got, #d.bosses
end

local function CountTotalToday(nowEpoch)
    local daily = DailyTable(false)
    if not daily then return 0 end
    nowEpoch = nowEpoch or NowEpoch()
    local n = 0
    for _, exp in pairs(daily) do
        if type(exp) == "number" and exp > nowEpoch then n = n + 1 end
    end
    return n
end

local function DurationSecs()
    local v = tonumber(Db().realDuration) or 90
    if v < 30 then v = 30 elseif v > 180 then v = 180 end
    return v
end

local function CardScale()
    local v = tonumber(Db().realScale) or 1
    if v < 0.5 then v = 0.5 elseif v > 2.0 then v = 2.0 end
    local g = ns.GlobalScale()
    return v * g
end

local function SafeRatio()
    local a = RL.anchor
    local base = a and a._appliedScale
    if not (Plain(base) and type(base) == "number" and base > 0) and a and a.frame and a.frame.GetScale then
        base = a.frame:GetScale()
    end
    if not (Plain(base) and type(base) == "number" and base > 0) then
        base = (a and S.AnchorScale(a)) or ns.TwistScale()
    end
    if not (Plain(base) and type(base) == "number" and base > 0) then base = 1 end
    -- OnMove has already fitted the anchor. Only a size edit deferred by
    -- combat needs a temporary ratio on the card itself.
    if a and a._appliedScale and not a.pending then return 1 end
    return ((a and S.AnchorScale(a)) or CardScale()) / base
end

local function SyncCurrency()
    local qty, maxQty = ReadCurrency()
    if qty ~= nil then st.lastQty = qty end
    if maxQty ~= nil then st.lastMax = maxQty end
    return qty, maxQty
end

local function FormatResetLeft()
    local secs = SecondsUntilReset()
    local hrs = math.floor(secs / 3600)
    local mins = math.floor((secs % 3600) / 60)
    if hrs > 0 then return (L.REAL_RESETS_IN or "Resets in %dh %02dm"):format(hrs, mins) end
    return (L.REAL_RESETS_SOON or "Resets in %dm"):format(math.max(1, mins))
end

local function InstanceSummary(mapID)
    local d = mapID and DUNGEON_BY_MAP[mapID] or nil
    if not d then return "" end
    local got, total = CountDungeonToday(d)
    return (L.REAL_TODAY_SHORT or "%s · %d/%d"):format(d.short, got, total)
end

local function RefreshTodayUI()
    local ui = st.todayUI
    if not ui or not ui.page:IsVisible() then return end
    local nowEpoch = NowEpoch()
    PruneDaily(nowEpoch)
    if ui.resetText then ui.resetText:SetText(FormatResetLeft()) end
    for i = 1, #DUNGEONS do
        local d = DUNGEONS[i]
        local row = ui.rows and ui.rows[i]
        if row then
            local got, total = CountDungeonToday(d, nowEpoch)
            row.count:SetText(("%d / %d"):format(got, total))
            if got >= total and total > 0 then
                row.count:SetTextColor(COL.okText[1], COL.okText[2], COL.okText[3])
            elseif got > 0 then
                row.count:SetTextColor(COL.text[1], COL.text[2], COL.text[3])
            else
                row.count:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
            end
        end
    end
    if ui.totalCount then
        local total = CountTotalToday(nowEpoch)
        -- Daily lockouts count bosses. One boss can drop more than one Real.
        ui.totalCount:SetText(tostring(total))
        if total > 0 then
            ui.totalCount:SetTextColor(COL.text[1], COL.text[2], COL.text[3])
        else
            ui.totalCount:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
        end
    end
    if ui.learnedBtn then
        local n = CountLearned()
        ui.learnedBtn:SetAlpha(n > 0 and 1 or 0.45)
    end
end

-- ---------------------------------------------------------------------------------------------
-- One free-standing coin, shared by the reminder, confirmation and previews.
-- ---------------------------------------------------------------------------------------------
local RenderCard, SyncAnchorSize

local function BuildCardFace(parent, clickable)
    local f = CreateFrame(clickable and "Button" or "Frame", nil, parent)
    f:SetSize(DEFAULT_W, CARD_H)
    if clickable and f.RegisterForClicks then f:RegisterForClicks("LeftButtonUp") end
    -- Obsidian Signal backing with a top hairline and square cropped coin inside a 1 px keyline.
    local slab = UI.Slab(f, { alpha = UI.INK_ALPHA.hud, rule = true })
    f.slab, f.bg = slab, slab.ink
    local iconBox = CreateFrame("Frame", nil, f)
    iconBox:SetSize(COIN_SIZE + 2, COIN_SIZE + 2)
    iconBox:SetPoint("LEFT", f, "LEFT", PAD - 1, 0)
    UI.Fill(iconBox, "BACKGROUND", TOK.key, 1, 0):SetAllPoints(iconBox)
    f.iconBox = iconBox
    f.icon = iconBox:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(COIN_SIZE, COIN_SIZE)
    f.icon:SetPoint("CENTER", iconBox, "CENTER", 0, 0)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if UI.Unsnap then UI.Unsnap(f.icon) end

    local function Word()
        local fs = f:CreateFontString(nil, "OVERLAY")
        fs:SetWordWrap(false)
        fs:SetJustifyH("LEFT")
        fs:SetShadowColor(0, 0, 0, 1)
        fs:SetShadowOffset(0, -1)
        return fs
    end
    f.kicker, f.pillText = Word(), Word()
    f._pill = ""
    f.kicker:SetPoint("LEFT", f, "LEFT", TEXT_X, 0)
    f.pillText:SetPoint("LEFT", f.kicker, "RIGHT", GAP, 0)
    UI.Tint(f.pillText, COL.goldText)

    -- On a fresh client start a font can stand before its metrics do.
    -- Allow for the outline and use a temporary box until HouseFontRefresh.
    local function Width(fs, fallback)
        local w = UI.TextWidth(fs)
        return w > 0 and math.ceil(w) + 2 or fallback
    end

    -- The card hangs by its middle: whatever it says stands centred where the player put it (room kept
    -- on the right for "+5 more" would hold the plain prompt left of it).
    if clickable then f:SetPoint("CENTER", parent, "CENTER", 0, 0) end
    local FALLBACK_MAIN, FALLBACK_EXTRA = 108, 74
    local function SetFonts()
        f._fontKey = Db().font
        local font = ns.FontPath(f._fontKey)
        f.kicker:SetWidth(0)
        f.pillText:SetWidth(0)
        ns.SetFont(f.kicker, UI.TYPE.CLOCK, "OUTLINE", font)
        ns.SetFont(f.pillText, UI.TYPE.WORD, "OUTLINE", font)
        f.kicker:SetText(L.REAL_KICKER)
        if f._mode == "looted" then f.kicker:SetText(L.REAL_LOOTED:format(f._delta)) end
        f.pillText:SetText(f._pill)
    end
    SetFonts()

    -- The shared tooltip may have changed owner or been replaced while the
    -- card was visible. Only refresh or hide one we can still identify.
    local function OwnsDetails(self)
        local tip = GameTooltip
        if not tip then return false end
        if tip.IsOwned then return tip:IsOwned(self) end
        return tip.GetOwner and tip:GetOwner() == self
    end
    local function ShowDetails(self)
        if ns.unlocked or not (GameTooltip and (GameTooltip.IsOwned or GameTooltip.GetOwner)) then return end
        local detail = self._hintR
        local function Append(value)
            if value and value ~= "" then detail = detail ~= "" and (detail .. " · " .. value) or value end
        end
        Append(self._detail)
        if self._pill:sub(1, 1) == "+" then Append(self._pill) end
        if self._mode == "looted" then Append(L.REAL_CHECKED) end
        UI.ShowTip(self, self._boss, detail .. "\n" .. L.REAL_DISMISS)
    end
    if clickable then
        local function Leave(self)
            if OwnsDetails(self) then UI.HideTip() end
        end
        f:SetScript("OnEnter", ShowDetails)
        f:SetScript("OnLeave", Leave)
        f:SetScript("OnHide", function(self)
            self:SetScript("OnUpdate", nil)
            Leave(self)
        end)
    end

    local function Fit(self)
        local room = CARD_W - TEXT_X - PAD
        local main = Width(self.kicker, FALLBACK_MAIN)
        local extra = self._pill ~= "" and Width(self.pillText, FALLBACK_EXTRA) + GAP or 0
        -- Also bound unusually wide third-party fonts. No visible boss name to truncate.
        self.kicker:SetWidth(math.max(1, math.min(room, main)))
        self.pillText:SetWidth(math.max(1, math.min(room - main, extra) - GAP))
        -- An even width: half of it is a whole unit, so the middle blurs nothing.
        self._w = 2 * math.ceil((TEXT_X + math.min(room, main + extra) + PAD) / 2)
        self:SetSize(self._w, CARD_H)
    end

    function f:SetVisual(mode, bossName, summary, _, label, detail, delta, fromTick)
        local iconTex = RealIcon(fromTick)
        if self._icon ~= iconTex then
            self._icon = iconTex
            self.icon:SetTexture(iconTex)
        end
        local done = mode == "looted"
        if done then detail, label = label, "" end
        delta = delta or 1
        local changed = self._mode ~= mode or self._delta ~= delta
        local fontChanged = rawget(self, "_fontKey") ~= Db().font
        if fontChanged then SetFonts() end
        local refit = changed or fontChanged or self._pill ~= label
        if changed then
            self._mode, self._delta = mode, delta
            self.hpTone = done and "run" or "now"
            self.kicker:SetText(done and L.REAL_LOOTED:format(delta) or L.REAL_KICKER)
            UI.Tint(self.kicker, done and COL.okText or COL.text)
        end
        if self._pill ~= label then
            self._pill = label
            self.pillText:SetText(label)
        end
        if refit then Fit(self) end
        if refit or self._boss ~= bossName or self._hintR ~= summary or self._detail ~= detail then
            self._boss, self._hintR, self._detail = bossName or "", summary or "", detail or ""
            if clickable and OwnsDetails(self) then ShowDetails(self) end
        end
    end

    function f:RefreshBorder()
        local b = rawget(self, "border")
        if not b then return end
        local w = UI.PixelSize and UI.PixelSize(self) or 1
        if b.top then b.top:SetHeight(w) end
        if b.bottom then b.bottom:SetHeight(w) end
        if b.left then b.left:SetWidth(w) end
        if b.right then b.right:SetWidth(w) end
    end

    function f:RefreshFonts()
        SetFonts()
        Fit(self)
        self:RefreshBorder()
        if self == st.card and SyncAnchorSize then SyncAnchorSize() end
    end

    Fit(f)
    return f
end

-- ---------------------------------------------------------------------------------------------
-- Anchor and live HUD card
-- ---------------------------------------------------------------------------------------------
local anchor = S.Anchor("realLoot", L.REAL_ANCHOR, 0, 210, DEFAULT_W, CARD_H)
anchor.free = true
anchor.module = m
anchor.scaleKey = "realScale"
anchor.enabled = function() return Db().realLoot ~= false and not ns.WarningsOnly() end
RL.anchor = anchor

SyncAnchorSize = function()
    local ratio = SafeRatio()
    local w = (st.card and type(st.card._w) == "number" and st.card._w > 0) and st.card._w or DEFAULT_W
    local changed = anchor.w ~= w
    anchor.w = w
    if S.Locked() then
        if changed or st.anchorScaleRatio ~= ratio or st.anchorW ~= w then
            st.pendingSync = true
            if changed then st.pendingDock = true end
        end
        return
    end
    local needDock = changed or st.pendingDock == true
    st.pendingSync, st.pendingDock = false, false
    if anchor.frame and (st.anchorScaleRatio ~= ratio or st.anchorW ~= w) then
        st.anchorScaleRatio, st.anchorW = ratio, w
        anchor.frame:SetSize(math.floor(w * ratio + 0.5), math.floor(CARD_H * ratio + 0.5))
    end
    if needDock and ns.db and type(ns.db.anchorDocks) == "table" and next(ns.db.anchorDocks) then
        ns.UI.Unlock.ReflowDocks()
    end
end

local function ApplyScale()
    local ratio = SafeRatio()
    SyncAnchorSize()
    if st.card and st.cardScaleRatio ~= ratio then
        st.cardScaleRatio = ratio
        st.card:SetScale(ratio)
        if st.card.RefreshBorder then st.card:RefreshBorder() end
    end
end

local function PrunePending(nowT)
    nowT = nowT or ns.Now()
    local changed = false
    for i = #st.pending, 1, -1 do
        if nowT - st.pending[i].killedAt > PENDING_TTL then
            table.remove(st.pending, i)
            changed = true
        end
    end
    if changed then SavePending() end
    for i = #st.untracked, 1, -1 do
        if nowT - st.untracked[i].at > LEARN_WINDOW then table.remove(st.untracked, i) end
    end
end

local function FirstVisible(nowT)
    nowT = nowT or ns.Now()
    local first, count = nil, 0
    for i = 1, #st.pending do
        local e = st.pending[i]
        local sameMap = (e.mapID == nil or e.mapID == st.mapID)
        if not e.dismissed and e.expiresAt > nowT and sameMap then
            if not first then first = e end
            count = count + 1
        end
    end
    return first, count
end

local function VisibleEntries(nowT)
    nowT = nowT or ns.Now()
    local out = {}
    for i = 1, #st.pending do
        local e = st.pending[i]
        local sameMap = (e.mapID == nil or e.mapID == st.mapID)
        if not e.dismissed and e.expiresAt > nowT and sameMap then
            out[#out + 1] = e
        end
    end
    return out
end
RL.VisibleEntries = VisibleEntries

local function CancelDemo()
    if not st.demo and not st.demoEntry then return end
    st.demo = false
    st.demoEntry = nil
    st.demoToken = st.demoToken + 1
    st.confirm = nil
    RenderCard()
end

local function DismissCurrent()
    if st.demo or st.demoEntry then
        CancelDemo()
        return
    end
    if st.unlocked and not ns.unlocked then
        st.unlocked = false
        RenderCard()
        return
    end
    if st.confirm then
        st.confirm = nil
        RenderCard()
        return
    end
    local vis = VisibleEntries()
    if #vis > 0 then
        -- Hide the visible card without removing the boss from st.pending:
        -- if the player loots it afterwards, it still locks daily and never feeds Auto-Learn.
        vis[1].dismissed = true
        SavePending()
        S.Note(m, "dismiss:" .. tostring(vis[1].id))
    end
    RenderCard()
end
RL.DismissCurrent = DismissCurrent

local function SetCardAlpha(card, remaining)
    local alpha = remaining and math.max(0, math.min(1, remaining / FADE_SECS)) or 1
    if card._cardAlpha ~= alpha then
        card._cardAlpha = alpha
        card:SetAlpha(alpha)
    end
end

local function EnsureCard()
    if st.card then return st.card end
    local holder = S.AnchorFrame(anchor)
    holder:SetFrameStrata("HIGH")
    if holder.SetClampedToScreen then holder:SetClampedToScreen(true) end
    local card = BuildCardFace(holder, true)
    card:SetScript("OnClick", function(_, btn)
        if btn == "LeftButton" and not ns.unlocked then DismissCurrent() end
    end)
    card:Hide()
    local elapsedAcc = 0
    local function Tick(self, dt)
        if st.unlocked and not st.confirm and not st.demo and not next(st.pending) then return end
        elapsedAcc = elapsedAcc + (dt or 0)
        if elapsedAcc < 0.1 then
            if not st.confirm then return end
            local remaining = st.confirm.expiresAt - ns.Now()
            if remaining > 0 then
                -- Only the final fade needs frame-rate updates between regular card ticks.
                if remaining < FADE_SECS then SetCardAlpha(self, remaining) end
                return
            end
        end
        elapsedAcc = 0
        RenderCard(true)
    end
    card:SetScript("OnShow", function(self)
        -- A deliberate test while disabled runs only the two preview callbacks.
        if not Off() then self:SetScript("OnUpdate", Tick) end
    end)
    st.card = card
    ApplyScale()
    return card
end

local function FormatBalance(qty, maxQty)
    if qty == nil then return nil end
    if maxQty and maxQty > 0 then return ("%d / %d"):format(qty, maxQty) end
    return tostring(qty)
end

local function TickSummary(mapID, fromTick)
    local nowEpoch = NowEpoch()
    if fromTick and st.summaryMap == mapID and st.summaryText ~= nil
        and (not st.summaryResetAt or nowEpoch < st.summaryResetAt) then
        return st.summaryText
    end
    local text = InstanceSummary(mapID)
    st.summaryMap, st.summaryText = mapID, text
    st.summaryResetAt = nowEpoch + SecondsUntilReset()
    return text
end

-- Keep a pending queue and a nearly full wallet visible. Ordinary countdown
-- changes update just the tooltip and never remeasure or rewrite the prompt.
local function TickPill(extra, secs, qty, maxQty, fromTick)
    if fromTick and st.pillExtra == extra and st.pillSecs == secs
        and st.pillQty == qty and st.pillMax == maxQty and st.pillTip ~= nil then
        return st.pillStr, st.pillTip
    end
    local bal = FormatBalance(qty, maxQty)
    local label = ""
    if extra > 0 then
        label = L.REAL_MORE:format(extra)
    elseif bal and maxQty and maxQty > 0 and maxQty - qty <= 5 then
        label = bal
    end
    local detail = bal and (bal .. (" · %ds"):format(secs)) or ("%ds"):format(secs)
    st.pillExtra, st.pillSecs, st.pillQty, st.pillMax = extra, secs, qty, maxQty
    st.pillStr, st.pillTip = label, detail
    return label, detail
end

local function SetActive(card, name, summary, extra, secs, fromTick, sample)
    local qty, maxQty
    if sample then qty, maxQty = SAMPLE_QTY, SAMPLE_CAP
    elseif fromTick then qty, maxQty = st.lastQty, st.lastMax
    else qty, maxQty = ReadCurrency() end
    local label, detail = TickPill(extra, secs, qty, maxQty, fromTick)
    card:SetVisual("active", name, summary, nil, label, detail, nil, fromTick)
end

RenderCard = function(fromTick)
    local nowT = ns.Now()
    PrunePending(nowT)

    if st.confirm and st.confirm.expiresAt <= nowT then st.confirm = nil end
    if st.demoEntry and st.demoEntry.expiresAt <= nowT then st.demoEntry = nil end

    if (Off() or ns.WarningsOnly()) and not st.demo then
        if st.card then st.card:Hide() end
        return
    end

    if st.confirm then
        local card = EnsureCard()
        ApplyScale()
        local c = st.confirm
        local left = math.max(0, c.expiresAt - nowT)
        SetCardAlpha(card, left)
        local d = c.delta or 1
        c._pillStr = c._pillStr or FormatBalance(c.qty, c.maxQty) or ""
        card:SetVisual("looted", c.name, st.demo and "BRD · 5/11" or TickSummary(c.mapID, fromTick), nil, c._pillStr, nil, d, fromTick)
        SyncAnchorSize()
        if not card:IsShown() then card:Show() end
        return
    end

    if st.demo and st.demoEntry then
        local card = EnsureCard()
        ApplyScale()
        SetCardAlpha(card)
        local cur = st.demoEntry
        local left = math.max(0, cur.expiresAt - nowT)
        local secs = math.ceil(left)
        SetActive(card, cur.name, "BRD · 4/11", 0, secs, fromTick, true)
        SyncAnchorSize()
        if not card:IsShown() then card:Show() end
        return
    end

    local cur, visCount = FirstVisible(nowT)

    if st.unlocked and visCount == 0 then
        local card = EnsureCard()
        ApplyScale()
        SetCardAlpha(card)
        SetActive(card, L.REAL_SAMPLE_BOSS, "BRD · 4/11", 0, 84, fromTick, true)
        SyncAnchorSize()
        if not card:IsShown() then card:Show() end
        return
    end

    if cur then
        local card = EnsureCard()
        ApplyScale()
        SetCardAlpha(card)
        local left = math.max(0, cur.expiresAt - nowT)
        local secs = math.ceil(left)
        SetActive(card, cur.name, TickSummary(cur.mapID, fromTick), visCount - 1, secs, fromTick)
        SyncAnchorSize()
        if not card:IsShown() then card:Show() end
        return
    end

    if st.card then st.card:Hide() end
end

anchor.OnUnlock = function(unlock)
    st.unlocked = unlock == true
    RenderCard()
    if st.unlocked then S.PlaceAnchor(anchor) end
end
anchor.OnMove = function() ApplyScale() end

function RL.Demo()
    if InCombat() then return end
    if #VisibleEntries() > 0 and not st.demo then return end
    st.demo = true
    st.demoToken = st.demoToken + 1
    local token = st.demoToken
    local nowT = ns.Now()
    local bossName = L.REAL_SAMPLE_BOSS or "General Angerforge"
    st.confirm = nil
    st.demoEntry = { name = bossName, mapID = 230, startedAt = nowT, expiresAt = nowT + 3.0 }
    if not Off() and not ns.WarningsOnly() and Db().sndRealLoot and Db().sndRealLoot ~= "none" then
        ns.PlaySoundKey(Db().sndRealLoot)
    end
    RenderCard()
    ns.After(1.05, function()
        if token ~= st.demoToken or not st.demo then return end
        st.demoEntry = nil
        if Db().realConfirm ~= false then
            local t2 = ns.Now()
            st.confirm = {
                name = bossName, mapID = 230,
                qty = SAMPLE_QTY + 1, maxQty = SAMPLE_CAP, delta = 1,
                startedAt = t2, expiresAt = t2 + CONFIRM_SECS,
            }
            RenderCard()
            ns.After(CONFIRM_SECS + 0.1, function()
                if token ~= st.demoToken then return end
                st.demo = false
                st.confirm = nil
                RenderCard()
            end)
        else
            st.demo = false
            RenderCard()
        end
    end)
end

function RL.ResetToday()
    local db = ns.db
    if db and type(db.realDaily) == "table" then
        db.realDaily[CharKey()] = nil
    end
    InvalidateCardCache()
    S.Note(m, "resetToday")
    RefreshTodayUI()
    RenderCard()
end

function RL.ResetLearned()
    local db = ns.db
    if db then db.realLearned = nil end
    InvalidateCardCache()
    S.Note(m, "resetLearned")
    RefreshTodayUI()
    RenderCard()
end

-- ---------------------------------------------------------------------------------------------
-- Event logic
-- ---------------------------------------------------------------------------------------------
local function PushPending(encounterID, encounterName, mapID)
    local nowT, nowEpoch = ns.Now(), NowEpoch()
    local index
    for i = 1, #st.pending do
        if st.pending[i].id == encounterID then index = i; break end
    end
    if not index and #st.pending >= QUEUE_MAX then table.remove(st.pending, 1) end
    local name = (Plain(encounterName) and type(encounterName) == "string" and encounterName ~= "")
        and encounterName or ("Boss #" .. tostring(encounterID))
    st.pending[index or #st.pending + 1] = {
        id = encounterID,
        name = name,
        mapID = mapID,
        killedAt = nowT,
        killedEpoch = nowEpoch,
        startedAt = nowT,
        expiresAt = nowT + DurationSecs(),
        dismissed = false,
    }
    SavePending()
    local visibleHere = mapID == nil or mapID == st.mapID
    if visibleHere and not ns.WarningsOnly() and Db().sndRealLoot and Db().sndRealLoot ~= "none" then
        ns.PlaySoundKey(Db().sndRealLoot)
    end
    RenderCard()
end

local function SameMap(entry)
    return entry.mapID == nil or entry.mapID == st.mapID
end

local function FindPendingByName(name)
    if not (Plain(name) and type(name) == "string" and name ~= "") then return nil end
    local lower = string.lower(name)
    for i = 1, #st.pending do
        local e = st.pending[i]
        if SameMap(e) and e.name and string.lower(e.name) == lower then return i end
    end
    return nil
end

local function ReadUnitName(unit)
    local fn = _G.UnitName
    if type(fn) ~= "function" then return nil end
    local ok, name = pcall(fn, unit)
    if not ok or not Plain(name) or type(name) ~= "string" then return nil end
    if name ~= "" then return name end
    return nil
end

local function ReadUnitGUID(unit)
    local fn = _G.UnitGUID
    if type(fn) ~= "function" then return nil end
    local ok, guid = pcall(fn, unit)
    if not ok or not Plain(guid) or type(guid) ~= "string" then return nil end
    if guid ~= "" then return guid end
    return nil
end

local function MatchLootSourceUnit(tgtGUID, overGUID)
    local numFn, srcFn = _G.GetNumLootItems, _G.GetLootSourceInfo
    if type(numFn) ~= "function" or type(srcFn) ~= "function" then return nil, false end
    local okN, count = pcall(numFn)
    if not (okN and Plain(count) and type(count) == "number" and count > 0) then return nil, false end
    local maxSlots = math.min(count, 20)
    local sawSource = false
    for slot = 1, maxSlots do
        local info = { pcall(srcFn, slot) }
        if info[1] then
            for i = 2, #info, 2 do
                local g = info[i]
                if Plain(g) and type(g) == "string" and g ~= "" then
                    sawSource = true
                    if tgtGUID and g == tgtGUID then return "target", true end
                    if overGUID and g == overGUID then return "mouseover", true end
                end
            end
        end
    end
    return nil, sawSource
end

local function CaptureLootSource(preserveFresh)
    local nowT = ns.Now()
    local isFresh = preserveFresh and (nowT - (st.lootAt or 0)) <= 1.0
    local hadFresh = isFresh and st.lootName ~= nil
    local hadFreshGuidMiss = isFresh and st.lootVia == "guidMiss"
    local prevName, prevVia = st.lootName, st.lootVia
    st.lootOpen = true
    st.lootAt = nowT
    st.lootName = nil
    st.lootVia = "none"

    local tgt = ReadUnitName("target")
    local over = ReadUnitName("mouseover")
    local tgtGUID = ReadUnitGUID("target")
    local overGUID = ReadUnitGUID("mouseover")

    -- When GetLootSourceInfo + UnitGUID are available, match the exact looted corpse GUID first
    -- (disambiguates right-clicking corpse B while targeting A vs Interact-with-Target A while hovering B).
    local srcUnit, sawSource = MatchLootSourceUnit(tgtGUID, overGUID)
    if srcUnit == "target" and tgt then
        st.lootName = tgt
        st.lootVia = "guidT"
        return
    elseif srcUnit == "mouseover" and over then
        st.lootName = over
        st.lootVia = "guidM"
        return
    end
    if not sawSource then
        if hadFresh and (prevVia == "guidT" or prevVia == "guidM") then
            st.lootName, st.lootVia = prevName, prevVia
            return
        elseif hadFreshGuidMiss then
            st.lootVia = "guidMiss"
            return
        end
    end

    -- Skip a name fallback whose readable GUID explicitly did not match the loot source.
    local tgtOk = tgt and not (sawSource and tgtGUID ~= nil)
    local overOk = over and not (sawSource and overGUID ~= nil)

    -- Fallback when GetLootSourceInfo is unavailable: prefer a pending target (Interact-with-Target),
    -- otherwise a pending mouseover (right-clicking a boss while targeting trash/nothing).
    if tgtOk and FindPendingByName(tgt) then
        st.lootName = tgt
        st.lootVia = "target"
    elseif overOk and FindPendingByName(over) then
        st.lootName = over
        st.lootVia = "mouseover"
    elseif sawSource and (tgtGUID ~= nil or overGUID ~= nil) then
        st.lootVia = "guidMiss"
    elseif hadFresh then
        -- Auto-loot often fires LOOT_READY before LOOT_OPENED and empties all slots in between;
        -- keep the fresh LOOT_READY identification when LOOT_OPENED has no remaining source info.
        st.lootName = prevName
        st.lootVia = prevVia
    elseif tgtOk then
        st.lootName = tgt
        st.lootVia = "target"
    elseif overOk then
        st.lootName = over
        st.lootVia = "mouseover"
    end
end

local function OnLootReady()
    if #st.pending == 0 then return end
    CaptureLootSource(false)
end

local function OnLootOpened()
    if #st.pending == 0 then return end
    CaptureLootSource(true)
end

local function OnLootClosed()
    st.lootOpen = false
    st.lootAt = ns.Now()
end

local function PickPendingToCredit(nowT)
    if #st.pending == 0 then return nil, nil end
    local freshLoot = st.lootOpen or (nowT - st.lootAt) <= LOOT_MATCH_SECS
    if st.lootName and freshLoot then
        local idx = FindPendingByName(st.lootName)
        if idx then return table.remove(st.pending, idx), st.lootVia or "name" end
    end
    -- Fast auto-loot can deliver CURRENCY_DISPLAY_UPDATE before LOOT_OPENED (or with empty loot slots).
    -- Match live target/mouseover against pending bosses unless an explicit loot-source GUID mismatch said otherwise.
    if not (freshLoot and st.lootVia == "guidMiss") then
        local tgt = ReadUnitName("target")
        local idx = tgt and FindPendingByName(tgt) or nil
        if idx then return table.remove(st.pending, idx), "liveT" end
        local over = ReadUnitName("mouseover")
        idx = over and FindPendingByName(over) or nil
        if idx then return table.remove(st.pending, idx), "liveM" end
    end
    -- Fallback without name match: prefer the oldest still-visible boss in this dungeon;
    -- otherwise the most recent kill in this dungeon.
    for i = 1, #st.pending do
        local e = st.pending[i]
        if SameMap(e) and not e.dismissed and e.expiresAt > nowT then return table.remove(st.pending, i), "vis" end
    end
    for i = #st.pending, 1, -1 do
        if SameMap(st.pending[i]) then return table.remove(st.pending, i), "recent" end
    end
    return nil, nil
end

local function OnEncounterEnd(encounterID, encounterName, success)
    if not (Plain(encounterID) and type(encounterID) == "number" and Plain(success)) then
        S.Note(m, "enc:secret")
        return
    end
    if success ~= 1 then
        S.Note(m, "wipe:" .. encounterID)
        return
    end
    local it, mapID = ReadInstance()
    st.instanceType, st.mapID = it, mapID
    local qty, maxQty = SyncCurrency()
    local nowEpoch = NowEpoch()
    PruneDaily(nowEpoch)

    local lvl = PlayerLevel()
    if lvl ~= nil and lvl < MIN_PLAYER_LEVEL then S.Note(m, "lowlvl:" .. encounterID); return end
    if maxQty and maxQty > 0 and qty and qty >= maxQty then S.Note(m, "cap:" .. encounterID); return end
    if IsLootedToday(encounterID, nowEpoch) then S.Note(m, "done:" .. encounterID); return end

    local okBoss, why = IsEligibleBoss(encounterID)
    if not okBoss then
        if why ~= "nondrop" and Db().realAutoLearn ~= false and (it == "party" or it == "raid") then
            st.untracked[#st.untracked + 1] = { id = encounterID, mapID = mapID, at = ns.Now() }
            if #st.untracked > QUEUE_MAX then table.remove(st.untracked, 1) end
        end
        S.Note(m, (why == "nondrop" and "nondrop:" or "skip:") .. encounterID)
        return
    end

    -- For whitelisted bosses (and learned bosses with a saved dungeon mapID when outside an instance),
    -- bind the reminder to the boss's actual dungeon mapID so releasing spirit before the kill never
    -- traps the pending entry on the outside graveyard mapID.
    local bossDungeon = BOSS_TO_DUNGEON[encounterID]
    local bossMapID = (bossDungeon and bossDungeon.mapID) or mapID
    if not bossDungeon and it ~= "party" and it ~= "raid" then
        local learned = LearnedTable(false)
        local lMap = learned and learned[encounterID]
        if type(lMap) == "number" and lMap > 0 then bossMapID = lMap end
    end
    if PlayerDead() and bossMapID ~= nil and bossMapID ~= mapID then
        st.corpseRun = true
    end

    CancelDemo()
    -- Clear stale auto-learn candidates whenever a real boss dies so an earlier unlisted boss cannot steal its Real.
    st.untracked = {}
    PushPending(encounterID, encounterName, bossMapID)
    S.Note(m, "show:" .. encounterID)
end

local function OnCurrencyUpdate(currencyType, quantity, quantityChange)
    if currencyType ~= nil and (not Plain(currencyType) or currencyType ~= CURRENCY_ID) then return end
    local curQty, maxQty = ReadCurrency()
    if curQty == nil and Plain(quantity) and type(quantity) == "number" then curQty = quantity end

    -- When both curQty and st.lastQty are known, their difference is authoritative (prevents double-credit
    -- if the client fires two events for one loot, e.g. argless refresh + explicit update).
    local delta = 0
    if curQty ~= nil and st.lastQty ~= nil then
        delta = curQty - st.lastQty
    elseif Plain(quantityChange) and type(quantityChange) == "number" then
        delta = quantityChange
    end
    if curQty ~= nil then st.lastQty = curQty end
    if maxQty ~= nil then st.lastMax = maxQty end
    if delta <= 0 then RefreshTodayUI(); return end

    local nowT = ns.Now()
    local nowEpoch = NowEpoch()
    PrunePending(nowT)
    PruneDaily(nowEpoch)

    if st.demo or st.demoEntry then CancelDemo() end

    local credited = 0
    local lastEntry
    -- One CURRENCY_DISPLAY_UPDATE corresponds to looting one boss corpse (dungeon end bosses like
    -- Baron Rivendare drop x2 Reals in a single gain): never let a multi-Real drop consume a second
    -- unlooted boss from st.pending, and show the actual gained delta (+2) on the confirmation card.
    if #st.pending > 0 then
        local entry, via = PickPendingToCredit(nowT)
        if entry then
            st.lastMatch = via or "none"
            MarkLootedToday(entry.id, nowEpoch)
            lastEntry = entry
            credited = 1
            S.Note(m, "loot:" .. entry.id .. "/" .. st.lastMatch)
        end
    end
    if not st.lootOpen then st.lootName = nil end

    -- Once the player hits the Real currency cap, clear any remaining pending reminders immediately.
    if maxQty and maxQty > 0 and curQty and curQty >= maxQty then
        st.pending = {}
    end
    if credited > 0 or #st.pending == 0 then SavePending() end

    if credited == 0 and #st.untracked > 0 then
        local u = table.remove(st.untracked, #st.untracked)
        if not NON_DROP[u.id] then
            MarkLootedToday(u.id, nowEpoch)
            if Db().realAutoLearn ~= false then
                local learned = LearnedTable(true)
                if learned then learned[u.id] = u.mapID or 0 end
                S.Note(m, "learn:" .. u.id)
            else
                S.Note(m, "lootU:" .. u.id)
            end
        end
    elseif credited == 0 then
        S.Note(m, "gain")
    end

    if lastEntry and Db().realConfirm ~= false then
        st.confirm = {
            name = lastEntry.name,
            mapID = lastEntry.mapID,
            qty = curQty,
            maxQty = maxQty,
            delta = delta,
            startedAt = nowT,
            expiresAt = nowT + CONFIRM_SECS,
        }
    end
    RenderCard()
    RefreshTodayUI()
end

local function OnZone()
    if not InCombat() then
        RefreshCharKey()
        if not st.card then EnsureCard() end
    end
    LoadPending()
    PruneLearned()
    local it, mapID = ReadInstance()
    st.instanceType, st.mapID = it, mapID
    SyncCurrency()
    PruneDaily()
    local nowT = ns.Now()
    PrunePending(nowT)

    if PlayerDead() then
        -- Released spirit outside the dungeon: keep pending bosses for the corpse run back in.
        st.corpseRun = true
    else
        -- Keep pending bosses scoped by mapID (cards hide outside the dungeon via VisibleEntries,
        -- and PickPendingToCredit only credits entries for the current mapID) so stepping out and
        -- re-entering the same dungeon alive before looting still preserves daily attribution.
        for i = #st.pending, 1, -1 do
            local e = st.pending[i]
            if e.mapID and e.mapID ~= mapID then
                -- Dismiss visible card when stepping out alive so resetting the instance never re-shows an old card,
                -- while keeping the pending entry for daily attribution if the player re-enters and loots it.
                e.dismissed = true
            elseif st.corpseRun and e.mapID == mapID and not e.dismissed then
                -- Returning from a corpse run into the same dungeon: give a fresh reminder window.
                e.startedAt = nowT
                e.expiresAt = nowT + DurationSecs()
            end
        end
        for i = #st.untracked, 1, -1 do
            if st.untracked[i].mapID and st.untracked[i].mapID ~= mapID then
                table.remove(st.untracked, i)
            end
        end
        st.corpseRun = false
        SavePending()
    end

    RenderCard()
    RefreshTodayUI()
end

local function OnAlive()
    if PlayerDead() then return end
    if st.corpseRun then
        OnZone()
        return
    end
    -- Rez in place after auto-hide expired: restore non-dismissed cards in this dungeon.
    local nowT = ns.Now()
    local refreshed = false
    for i = 1, #st.pending do
        local e = st.pending[i]
        local sameMap = (e.mapID == nil or e.mapID == st.mapID)
        if sameMap and not e.dismissed and e.expiresAt <= nowT then
            e.startedAt = nowT
            e.expiresAt = nowT + DurationSecs()
            refreshed = true
        end
    end
    if refreshed then
        SavePending()
        RenderCard()
    end
end

-- The module switch ends the attribution window, including its saved copy.
-- Warnings Only merely hides the HUD and leaves this window intact.
local function SyncEnabled()
    local off = Off()
    if st.off ~= off then
        st.off = off
        if off then
            st.pending, st.untracked = {}, {}
            st.loadedPending = true
            st.lootName, st.lootVia, st.lastMatch = nil, nil, nil
            st.lootOpen, st.lootAt, st.corpseRun = false, 0, false
            st.confirm, st.lastQty, st.lastMax = nil, nil, nil
            st.mapID, st.instanceType = nil, nil
            InvalidateCardCache()
            SavePending()
            CancelDemo()
            if st.card then st.card:Hide() end
        else
            CancelDemo()
            SyncCurrency()
        end
    end
    return not off
end

function m.WantsEvent() return not Off() end

function m.OnEvent(_, event, a1, a2, a3, _, a5)
    -- The shared listener stays ready for a mid-combat switch. Do not inspect
    -- any boss, corpse or currency while the module is disabled.
    if not SyncEnabled() then
        if event == "PLAYER_REGEN_DISABLED" then CancelDemo() end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        OnZone()
    elseif event == "PLAYER_UNGHOST" or event == "PLAYER_ALIVE" then
        OnAlive()
    elseif event == "PLAYER_REGEN_DISABLED" then
        CancelDemo()
    elseif event == "ENCOUNTER_START" then
        CancelDemo()
        SyncCurrency()
    elseif event == "ENCOUNTER_END" then
        OnEncounterEnd(a1, a2, a5)
    elseif event == "LOOT_READY" then
        OnLootReady()
    elseif event == "LOOT_OPENED" then
        OnLootOpened()
    elseif event == "LOOT_CLOSED" then
        OnLootClosed()
    elseif event == "CURRENCY_DISPLAY_UPDATE" then
        OnCurrencyUpdate(a1, a2, a3)
    end
end

function m.OnProfile()
    local enabled = SyncEnabled()
    if enabled then
        if not InCombat() then
            RefreshCharKey()
            if not st.card then EnsureCard() end
        end
        LoadPending()
        PruneLearned()
        ApplyScale()
    end
    if ns.unlocked and not InCombat() and st.unlocked ~= enabled then
        S.SetUnlocked(true)
    end
    RenderCard()
    RefreshTodayUI()
end
function m.OnOptionCombat()
    if SyncEnabled() and st.card then
        ApplyScale()
        RenderCard()
    end
end

function m.OnCombat(_, entering)
    if not entering and st.pendingSync then
        SyncAnchorSize()
    end
end

function m.State()
    if Off() then return false, "option" end
    if ns.WarningsOnly() then return false, "warningsOnly" end
    return true
end

function m.Check(_, add)
    local qty, maxQty = ReadCurrency()
    local atCap = maxQty and maxQty > 0 and qty and qty >= maxQty
    local _, rstSrc = SecondsUntilReset()
    add(("cur=%s cap=%s vis=%d pend=%d u=%d daily=%d lrn=%d map=%s"):format(
        qty ~= nil and "ok" or "nil",
        atCap and "T" or "F",
        #VisibleEntries(),
        #st.pending,
        #st.untracked,
        CountTotalToday(),
        CountLearned(),
        tostring(st.mapID or "none")
    ))
    -- ui: "-" hidden, otherwise the coin state (now: loot it, run: looted) and hit width, no names.
    local card = st.card
    local shown = card and card:IsShown() and (tostring(card.hpTone or "?") .. "/" .. tostring(card._w or "?")) or "-"
    add(("rst=%s match=%s open=%s cr=%s lo=%s ui=%s"):format(
        rstSrc,
        st.lastMatch or "none",
        st.lootVia or "none",
        st.corpseRun and "T" or "F",
        st.lootOpen and "T" or "F",
        shown
    ))
end

function RL.RefreshFonts()
    if st.card and st.card.RefreshFonts then st.card:RefreshFonts() end
    if st.sampleCard and st.sampleCard.RefreshFonts then st.sampleCard:RefreshFonts() end
    RenderCard()
end

-- ---------------------------------------------------------------------------------------------
-- Options preview sample + ALL CLASSES -> Undermine Real page
-- ---------------------------------------------------------------------------------------------
function RL.Sample(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(CARD_W, CARD_H)
    local card = BuildCardFace(f, false)
    card:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    st.sampleCard = card
    function f.Refresh()
        SetActive(card, L.REAL_SAMPLE_BOSS, "BRD · 4/11", 0, DurationSecs(), false, true)
        f:SetSize(card._w, CARD_H)
    end
    function f.Scale() return CardScale() end
    function f.Extent() return 0, 3, 0, 3 end
    f.Refresh()
    f.card = card
    return f
end

local function SecsLabel(v) return ("%d s"):format(math.floor(v + 0.5)) end

local function BuildLedger(page, kit)
    local L2 = kit.L
    local sec = kit.Heading(page, L2.REAL_SEC_TODAY, "INV_Misc_Coin_16")
    local text = ns.WinKit.Text
    local resetText = text(sec, "META", COL.dim, FormatResetLeft())
    resetText:SetPoint("RIGHT", sec, "BOTTOMRIGHT", -8, 14)

    -- Compact 2-column daily lockout summary box (8 dungeons + full-width today total footer), 8 px aligned.
    local box = CreateFrame("Frame", nil, page)
    local rowsPerCol = math.ceil(#DUNGEONS / 2)
    local gridH = rowsPerCol * 24
    local boxH = gridH + 44
    box:SetHeight(boxH)
    local inner = CreateFrame("Frame", nil, box)
    inner:SetHeight(boxH)
    inner:SetPoint("TOPLEFT", box, "TOPLEFT", 8, 0)
    inner:SetPoint("TOPRIGHT", box, "TOPRIGHT", -8, 0)
    local bg = UI.Fill(inner, "BACKGROUND", COL.inset, 1, 0)
    bg:SetAllPoints()
    UI.Border(inner, COL.line, 1)

    local rows = {}
    local german = German()
    for i = 1, #DUNGEONS do
        local d = DUNGEONS[i]
        local col = i <= rowsPerCol and 0 or 1
        local rIdx = i <= rowsPerCol and i or (i - rowsPerCol)
        local y = -(6 + (rIdx - 1) * 24)
        local row = CreateFrame("Frame", nil, inner)
        row:SetHeight(24)
        if col == 0 then
            row:SetPoint("TOPLEFT", inner, "TOPLEFT", 12, y)
            row:SetPoint("TOPRIGHT", inner, "TOP", -10, y)
        else
            row:SetPoint("TOPLEFT", inner, "TOP", 10, y)
            row:SetPoint("TOPRIGHT", inner, "TOPRIGHT", -12, y)
        end
        local nameFs = text(row, "META", COL.text, german and d.nameDE or d.name)
        nameFs:SetPoint("LEFT", row, "LEFT", 0, 0)
        nameFs:SetJustifyH("LEFT")
        local countFs = text(row, "META", COL.dim, "0 / " .. #d.bosses)
        countFs:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        countFs:SetJustifyH("RIGHT")
        nameFs:SetPoint("RIGHT", countFs, "LEFT", -8, 0)
        nameFs:SetWordWrap(false)
        rows[i] = { name = nameFs, count = countFs }
    end

    -- Divider and full-width boss count.
    local sep = UI.Divider and UI.Divider(inner, COL.line, 0.7, 0) or UI.Fill(inner, "BORDER", COL.line, 0.7, 0)
    sep:SetPoint("TOPLEFT", inner, "TOPLEFT", 10, -(gridH + 8))
    sep:SetPoint("TOPRIGHT", inner, "TOPRIGHT", -10, -(gridH + 8))
    sep:SetHeight(1)

    local totRow = CreateFrame("Frame", nil, inner)
    totRow:SetHeight(24)
    totRow:SetPoint("TOPLEFT", inner, "TOPLEFT", 12, -(gridH + 13))
    totRow:SetPoint("TOPRIGHT", inner, "TOPRIGHT", -12, -(gridH + 13))
    local totLabel = text(totRow, "BUTTON", COL.dim, L2.REAL_TOTAL)
    totLabel:SetPoint("LEFT", totRow, "LEFT", 0, 0)
    local totCount = text(totRow, "BUTTON", COL.text, "0")
    totCount:SetPoint("RIGHT", totRow, "RIGHT", 0, 0)

    kit.Place(page, box, boxH + 4)

    local actions = CreateFrame("Frame", nil, page)
    actions:SetHeight(32)
    -- Clearing today's list takes a second click on the same action, just like
    -- resetting the whole menu. Never keep it armed across page changes.
    local armed
    local function Disarm()
        if not armed then return end
        local b = armed.button
        b.label:SetText(armed.label)
        b:SetPrimary(false)
        ns.UI.Action(b, "restore")
        armed = nil
    end
    local function Confirm(label, clear)
        return function(self)
            local confirmed = armed and armed.button == self
            Disarm()
            if confirmed then clear(); return end
            local token = { button = self, label = label }
            armed = token
            self.label:SetText(label .. "?")
            self:SetPrimary(true, true)
            ns.UI.Action(self, "check")
            ns.After(4, function() if armed == token then Disarm() end end)
        end
    end
    actions:SetScript("OnHide", Disarm)
    page:HookScript("OnHide", Disarm)
    local resetBtn = kit.Button(actions, L2.REAL_RESET_TODAY, 192, false,
        Confirm(L2.REAL_RESET_TODAY, RL.ResetToday), L2.REAL_RESET_TODAY_TIP)
    resetBtn:SetPoint("LEFT", actions, "LEFT", 8, 0)
    ns.UI.Action(resetBtn, "restore")
    kit.Place(page, actions, 36)
    actions.resetToday = resetBtn

    st.todayUI = {
        page = page,
        resetText = resetText,
        rows = rows,
        totalCount = totCount,
    }
    page:HookScript("OnShow", RefreshTodayUI)
    RefreshTodayUI()
end

S.Page({
    key = "realLoot",
    group = "all",
    name = L.REAL_PAGE,
    module = m,
    order = 25,
    icon = "INV_Misc_Coin_16",
    sample = RL.Sample,
    build = function(page, kit)
        local L2 = kit.L
        kit.ToggleRow(page, "realConfirm", L2.REAL_CONFIRM, L2.REAL_CONFIRM_TIP).dimBy = Off
        kit.SliderRow(page, "realDuration", L2.REAL_DURATION, L2.REAL_DURATION_TIP, 30, 180, 10, SecsLabel, true).dimBy = Off

        ns.WinKit.OnVisit(page, function() BuildLedger(page, kit) end)
    end,
})

return RL
