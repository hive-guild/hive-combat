-- Core.lua: namespace, settings, secret helpers and the event trace.
--
-- WoW Forever keeps the combat log from addons. What is left in combat, and what this addon is
-- built on: PLAYER_SWING (own swings), UNIT_COMBAT for the target (every hit it takes, with its
-- kind, crit flag and school; only the amount is secret) and COMBAT_TEXT_UPDATE, and the lines of
-- the game's combat log window by their colour and order (their text is wrapped). A secret value may
-- be stored and handed to the engine's formatters and FontString setters, never compared or added.
local ADDON, ns = ...

ns.TITLE = "HIVE Combat"
ns.SUBTITLE = "Proc alerts, rotation cues & reminders for melee, hunters, casters and healers"
ns.BRAND_LABEL = "COMBAT" -- what stands beside the HIVE wordmark, after its gold stroke
ns.VERSION = "1.13.1"
-- The class tiles as a row: known before their files run, since the client loads the settings first (the TOC's
-- LoadSavedVariablesFirst). Another choice stands after a reload.
ns.tileRow = type(_G.HIVECombatDB) == "table" and _G.HIVECombatDB.tileLayout == "row"

-- Diagnostics belong to the local development addon. Windfury damage is a normal feature;
-- its renderer validates the client's fonts and combat-log format before showing any line.
local addons = _G.C_AddOns
ns.DEV = (addons and addons.DoesAddOnExist and addons.DoesAddOnExist("HIVECombatDev") == true) or false

local type = type
local issecret = _G.issecretvalue
local canaccess = _G.canaccessvalue
-- True when the value may be compared, added or saved. Chosen once as the file loads: issecret and
-- canaccess are read only then, and this is called on every event.
if issecret then
    ---@secret-guard v accessible
    function ns.Plain(v)
        if issecret(v) then return false end
        if canaccess and not canaccess(v) then return false end
        if type(v) ~= "table" then return true end
        local ist = _G.issecrettable
        if ist and ist(v) then return false end
        local cat = _G.canaccesstable
        if cat and not cat(v) then return false end
        return true
    end
elseif canaccess then
    ---@secret-guard v accessible
    function ns.Plain(v)
        if not canaccess(v) then return false end
        if type(v) ~= "table" then return true end
        local ist = _G.issecrettable
        if ist and ist(v) then return false end
        local cat = _G.canaccesstable
        if cat and not cat(v) then return false end
        return true
    end
else
    function ns.Plain(v)
        if type(v) ~= "table" then return true end
        local ist = _G.issecrettable
        if ist and ist(v) then return false end
        local cat = _G.canaccesstable
        if cat and not cat(v) then return false end
        return true
    end
end
local Plain = ns.Plain

-- True when v is a non-secret, accessible Lua table safe to index.
---@secret-guard v accessible
function ns.PublicTable(v)
    if type(v) ~= "table" then return false end
    if issecret and issecret(v) then return false end
    if canaccess and not canaccess(v) then return false end
    local ist = _G.issecrettable
    if type(ist) == "function" then
        local ok, sec = pcall(ist, v)
        if not ok or sec then return false end
    end
    local cat = _G.canaccesstable
    if type(cat) == "function" then
        local ok, can = pcall(cat, v)
        if not ok or not can then return false end
    end
    return true
end
local PublicTable = ns.PublicTable

-- Reads active non-Permanent MainHand and OffHand weapon enchants (both Imbue and Temporary
-- simultaneously). Returns nil when the API is absent, throws, or yields secret data.
-- Reuses one scratch table by default; callers that retain snapshots must copy fields.
do
    ---@secret-guard v accessible
    local function PlainNum(v)
        return Plain(v) and type(v) == "number"
    end

    local function MakeKind()
        return { has = false, ms = 0, charges = 0, id = nil, icon = nil, noId = false, noIdMs = 0 }
    end

    local function MakeHand()
        return {
            has = false, ms = 0, charges = 0, id = nil, icon = nil, kind = nil,
            imbue = MakeKind(), temp = MakeKind(), byId = {}, list = {}, n = 0,
        }
    end

    local function ResetKind(k)
        k.has, k.ms, k.charges, k.id, k.icon, k.noId, k.noIdMs = false, 0, 0, nil, nil, false, 0
    end

    local function ResetHand(h)
        h.has, h.ms, h.charges, h.id, h.icon, h.kind, h.n = false, 0, 0, nil, nil, nil, 0
        ResetKind(h.imbue)
        ResetKind(h.temp)
        for k in pairs(h.byId) do h.byId[k] = nil end
    end

    local function RecordKind(dst, ms, ch, eid, icon)
        if not dst.has or ms > dst.ms then
            dst.has, dst.ms, dst.charges, dst.id, dst.icon = true, ms, ch, eid, icon
        end
        if not eid and (not dst.noId or ms > dst.noIdMs) then
            dst.noId, dst.noIdMs = true, ms
        end
    end

    local function ReadSlot(slotEnum, out)
        local item = _G.C_Item
        if not (slotEnum ~= nil and item and type(item.GetWeaponEnchantInfo) == "function") then return false end
        local ok, list = pcall(item.GetWeaponEnchantInfo, slotEnum)
        if not (ok and PublicTable(list)) then return false end
        local et = _G.Enum and _G.Enum.ItemEnchantType
        local permType = et and et.Permanent
        local tempType = et and et.Temporary
        local imbueType = et and et.Imbue
        ResetHand(out)
        for _, e in pairs(list) do
            if not (PublicTable(e) and Plain(e.hasEnchant)) then return false end
            if e.enchantType ~= nil and not Plain(e.enchantType) then return false end
            if e.hasEnchant == true then
                local eType = e.enchantType
                if not (permType and eType == permType) then
                    local ms = (PlainNum(e.timeLeft) and e.timeLeft > 0) and e.timeLeft or 0
                    local ch = (PlainNum(e.charges) and e.charges) or (PlainNum(e.numCharges) and e.numCharges) or 0
                    local eid = (PlainNum(e.enchantID) and e.enchantID > 0) and e.enchantID or nil
                    local icon = (PlainNum(e.enchantIconID) and e.enchantIconID > 0) and e.enchantIconID or nil
                    local idx = out.n + 1
                    local rec = out.list[idx]
                    if not rec then rec = {}; out.list[idx] = rec end
                    rec.id, rec.ms, rec.charges, rec.icon, rec.kind = eid, ms, ch, icon, eType
                    out.n = idx
                    if eid and (out.byId[eid] == nil or ms > out.byId[eid]) then
                        out.byId[eid] = ms
                    end
                    if not out.has or ms > out.ms then
                        out.has, out.ms, out.charges, out.id, out.icon, out.kind = true, ms, ch, eid, icon, eType
                    end
                    if imbueType and eType == imbueType then
                        RecordKind(out.imbue, ms, ch, eid, icon)
                    elseif not tempType or eType == tempType or eType == nil then
                        RecordKind(out.temp, ms, ch, eid, icon)
                    end
                end
            end
        end
        return true
    end

    local enchantBuf = { mh = MakeHand(), oh = MakeHand(), legacy = false }
    function ns.ReadWeaponEnchants(out, mainOnly)
        local buf = out or enchantBuf
        if not buf.mh then buf.mh = MakeHand() end
        if not buf.oh then buf.oh = MakeHand() end
        local ws = _G.Enum and _G.Enum.WeaponSlot
        if ws and ws.MainHand ~= nil and _G.C_Item and type(_G.C_Item.GetWeaponEnchantInfo) == "function" then
            if not ReadSlot(ws.MainHand, buf.mh) then return nil end
            ResetHand(buf.oh)
            if not mainOnly and ws.OffHand ~= nil then
                if not ReadSlot(ws.OffHand, buf.oh) then return nil end
            end
            buf.legacy = false
            return buf
        end
        local fn = _G.GetWeaponEnchantInfo
        if type(fn) ~= "function" then return nil end
        local ok, hasMH, mhMs, mhCh, mhId, hasOH, ohMs, ohCh, ohId = pcall(fn)
        if not (ok and Plain(hasMH) and (mainOnly or Plain(hasOH))) then return nil end
        ResetHand(buf.mh)
        ResetHand(buf.oh)
        local function FillLegacy(hand, has, rawMs, rawCh, rawId)
            if has ~= true then return end
            local ms = (PlainNum(rawMs) and rawMs > 0) and rawMs or 0
            local ch = PlainNum(rawCh) and rawCh or 0
            local eid = (PlainNum(rawId) and rawId > 0) and rawId or nil
            local rec = hand.list[1]
            if not rec then rec = {}; hand.list[1] = rec end
            rec.id, rec.ms, rec.charges, rec.icon, rec.kind = eid, ms, ch, nil, nil
            hand.n = 1
            if eid then hand.byId[eid] = ms end
            hand.has, hand.ms, hand.charges, hand.id, hand.icon, hand.kind = true, ms, ch, eid, nil, nil
            RecordKind(hand.temp, ms, ch, eid, nil)
        end
        FillLegacy(buf.mh, hasMH, mhMs, mhCh, mhId)
        if not mainOnly then FillLegacy(buf.oh, hasOH, ohMs, ohCh, ohId) end
        buf.legacy = true
        return buf
    end
end

-- Either spellbook API may confirm a learned rank. Return nil when neither
-- provides a readable boolean answer. Cached during combat lockdown (spells/talents cannot
-- change in combat) and invalidated on API reference change or ns.ForgetKnown().
local knowsCache, knowsIsApi, knowsBookApi = {}, nil, nil
function ns.ForgetKnown()
    for k in pairs(knowsCache) do knowsCache[k] = nil end
end
function ns.PlayerKnows(id)
    local f = _G.IsPlayerSpell
    local book = _G.C_SpellBook
    local bookFn = book and book.IsSpellKnown or nil
    local lockFn = _G.InCombatLockdown
    local cacheable = lockFn ~= nil and lockFn() == true and Plain(id) and type(id) == "number"
    if cacheable then
        if f ~= knowsIsApi or bookFn ~= knowsBookApi then
            knowsCache, knowsIsApi, knowsBookApi = {}, f, bookFn
        else
            local cached = knowsCache[id]
            if cached ~= nil then return cached end
        end
    end
    local answered = false
    if f then
        local ok, known = pcall(f, id)
        if ok and Plain(known) and type(known) == "boolean" then
            if known then
                if cacheable then knowsCache[id] = true end
                return true
            end
            answered = true
        end
    end
    if bookFn then
        local ok, known = pcall(bookFn, id)
        if ok and Plain(known) and type(known) == "boolean" then
            if known then
                if cacheable then knowsCache[id] = true end
                return true
            end
            answered = true
        end
    end
    if answered then
        if cacheable then knowsCache[id] = false end
        return false
    end
end

-- The player's English class token ("PALADIN", "SHAMAN", ...), or nil if unavailable or secret.
-- Reuses ns._passClass only while a single pass (e.g. Specs.RegisterWanted) already queried it.
function ns.ForgetClass()
    ns._passClass = nil
end
---@return string?
function ns.PlayerClass()
    local pc = ns._passClass
    if pc then return pc end
    local fn = _G.UnitClass
    if type(fn) ~= "function" then return nil end
    local ok, _, class = pcall(fn, "player")
    if not ok or not Plain(class) or type(class) ~= "string" then return nil end
    if class ~= "" then return class end
    return nil
end

-- Capitals for a heading. Lua's upper knows only ASCII: a seal's name in the game's language would
-- keep its accented letters small ("SABIDURíA"). The Latin letters of UTF-8 (U+00E0 to U+00FE,
-- not the division sign) become their capitals; ß and anything else stay as they are.
local function Capital(letter)
    local byte = letter:byte()
    if byte == 0xB7 then return "\195" .. letter end
    return "\195" .. string.char(byte - 32)
end
function ns.Upper(text)
    if type(text) ~= "string" then return text end
    return (text:upper():gsub("\195([\160-\190])", Capital))
end

-- Any remaining old folder may contain a working runtime. Pause ours even when it is
-- disabled or its state is unreadable: it could load later. Never inspect its saved data.
-- Migration.lua only tells the player which folder to remove; it imports nothing.
ns.LEGACY_ADDON = "HIVEProcs"
local function LegacyExists()
    if not addons then return false end
    if addons.DoesAddOnExist then
        local ok, exists = pcall(addons.DoesAddOnExist, ns.LEGACY_ADDON)
        return not ok or not Plain(exists) or exists ~= false
    end
    if addons.GetAddOnInfo then
        local ok, name = pcall(addons.GetAddOnInfo, ns.LEGACY_ADDON)
        return not ok or not Plain(name) or name ~= nil
    end
    -- Older API fallback; the supported Forever client has DoesAddOnExist.
    if addons.IsAddOnLoaded then
        local ok, loaded = pcall(addons.IsAddOnLoaded, ns.LEGACY_ADDON)
        return not ok or not Plain(loaded) or loaded == true
    end
    return false
end
ns.legacyPresent = LegacyExists()

ns.DEFAULTS = {
    -- Module power is independent of each stored preference, including sound-only profiles.
    classDisplays = true, procModule = true, gearTimers = true,
    pullResume = "auto",
    enabled = true,       -- Visual proc cards within the proc module
    missCards = true,     -- Failed interrupts and taunts
    holyCues = true,      -- Paladin holy spell row
    warningsOnly = false, -- Temporary filter, preserving each individual setting
    pullHorn = true,
    largeText = false,
    softMotion = false,
    layoutV3 = true,
    layoutNotice = false,
    windfury = true,
    meleeRange = "auto", -- "auto", "on", or "off" (Hammer.lua)
    meleeRangePvpOff = false, -- optional: pause Out of melee range in PvP (all melee classes; battlegrounds/arenas/hostile players)
    pvpHideTargetChips = false, -- optional: pause target debuff reminder chips in PvP (all classes via S.ChipAnchor)
    clearcastOoc = false, -- optional: keep Clearcasting badge & timer visible out of combat (all Clearcasting specs)
    rx = 0, ry = -90,  -- its saved position from screen center (-96 until 0.68.2; over the paladin's holy row)
    seals = true,
    minProcs = 1,      -- procs of Command a swing needs before it is shown
    whiff = true,      -- three stored copies of Command that all stay silent get a quiet message
    allSeals = true,   -- every seal hit a card, releases marked with Unsealed Wrath (AllSeals.lua)
    flameWrath = true, -- Flame Wrath (11809) fire damage proc card at the target's nameplate
    trinketDamageProcs = true, -- Trinket & custom damage proc cards (Heart of Wyrmthalak, Highborne Research Tablet, Maelstrom, custom IDs)
    combatWarnings = true, -- master toggle for standard combat warnings (S.Hint + CombatGuard)
    globalScale = 1,   -- master HUD scale multiplier applied across all HUD elements (slider 0.6..1.6, clamped 0.5..2.0)
    scale = 1,
    gearProcScale = 1, -- Gear Procs signet scale (EndgameProcs.lua)
    tankCdScale = 1,   -- Tank cooldown timers signet scale (TankCDs.lua)
    warningScale = 1,  -- Combat warnings, Combat Guard, Out of Melee and mana chip scale
    bannerScale = 1,   -- Pre-Cast Timer banner scale (PullOpener.lua)
    unlockGrid = 32,   -- Unlock grid spacing in pixels (0 = off, 8, 16, 32, 64)
    unlockSnap = true, -- Snap to grid and center axes while dragging unlocked frames
    unlockDock = true, -- Magnetic edge snap & optional parent docking between unlocked frames
    unlockDockGap = 4, -- Gap in pixels when magnetically docking two frames (0, 4, 8)
    hold = 1.6,        -- seconds a message stays before it fades
    font = "own:House",
    -- Sounds, by key (Media.lua); "none" is silence. Seals by how many procs of Command a swing had.
    sndWindfury = "none", sndSeal1 = "none", sndSeal2 = "none", sndSeal3 = "none",
    sndHoJ = "none",   -- Hand of Justice's extra attack, by what is worn (Events.lua, ns.HojOnly; Detect.lua, D.HojSound)
    -- The game's sound channel every HIVE sound plays through (Media.lua): its volume slider sets how loud
    -- they are, since the game gives an addon no volume of its own.
    soundChannel = "Master",
    pos = "right",     -- right | left | top of the target's nameplate
    ox = 0, oy = 0,    -- moved from there by this much
    wx = -360, wy = 0, -- the settings window, from the middle of the screen
    -- The twist tile (Twist.lua): two seals, and at how many stored copies each is twisted away from.
    -- 3 / 1 for new installations; a pattern saved before stays.
    -- "auto" runs for Retribution / leveling Paladins and auto-hides for Protection / Holy (legacy true -> "on").
    twist = "auto", twistA = "command", twistB = "righteousness", twistAtA = 3, twistAtB = 1,
    twistJudge = true,   -- Judgement on the twist tile: JUDGE, or struck out under this seal (TwistJudge.lua)
    -- A paladin's main place (Specs.lua, S.MAIN_TILES) and the shaman's reminders: -190, as every class's
    -- main tile, so that the holy spells and the spell block strip have room over it under the melee cue (-90).
    tx = 0, ty = -190, twistScale = 1,
    -- A shaman's reminders (Reminders.lua): their own place (until then the twist tile's tx/ty).
    -- Since 0.75.0 a column left of the shaman's main tile (Reminders.lua): the warnings, the coverage under them.
    remX = -210, remY = -85,    -- 12 left of the main tile; with the coverage under it, its foot at -207
    twistGlow = "corners", -- the highlight when it is time to twist (Twist.GLOWS); corner brackets for new installations
    twistGlowColor = "gold",
    -- The tile's look (Twist.STYLES): the card ("panel"), the only one since 1.5.2.
    twistStyle = "panel",
    tileSideDock = "balanced", -- "balanced" | "left" | "right" | "free" (class tile auxiliary placement, Specs.lua)
    v = 25,              -- the settings' own version: what InitDB has already carried over
    sealChip = true,     -- the seal that is up, with its time, at the tile; a warning in a fight without one
    hammer = true,       -- Hammer of Wrath beside the tile while the target is low enough (Hammer.lua)
    exorcism = true,
    holyWrath = true,
    sealStyle = "label", -- its shape: "label" or "caption"
    sealScale = 1,       -- and its size
    sndTwist = "none",   -- played when it is time to twist
    sndHammer = "none",  -- played as Hammer of Wrath's tile comes up (Hammer.lua)
    combatHint = true,   -- a reminder beside the tile when a fight starts without a blessing (Twist.CombatHint)
    wfLines = true,      -- Windfury damage from the extra swing's own line, with renderer/format guards.
    -- The combat log for exact damage numbers is the HIVE log, the only way:
    -- Events.lua writes it at logout. No style to choose and no switch for the own lines any more; what an
    -- earlier version saved of them (logStyle, ownLines, the older logColors) is dropped by InitDB below.
    -- The extra lines the HIVE log adds to "My Actions", each its own switch;
    -- off leaves that line as the player had it. The shield line is added for a paladin only.
    logSwingMisses = true, logSpellMisses = true, logExtraAttacks = true, logShieldHits = true,
    logColorsBackup = false, -- saved fields and the exact values we installed; restored only while still ours
    logRepair = "", -- what became of the last repair of "My actions" (Events.lua), kept over the reload for /hc check
    logLeft = "",   -- "My actions" as this logout left it: "shared" or "alone" where it was in order, "" where not (Events.lua)
    logUndone = "", -- and what the next start found of it: "" kept, else when it was lost and whether HIVE ran alone
    logColorsPrompted = false, -- the one installation reload notice, also retained across Blizzard resets
    totemHint = true,    -- a shaman's reminder in a fight: Windfury Totem not down or out of range (Reminders.lua)
    imbueHint = true,    -- a shaman's reminder in a fight: a weapon without its imbue (Reminders.lua)
    imbueSoon = true,    -- ... and about a minute before the imbue runs out (Reminders.lua)
    totemCoverage = true, -- ... who in the group is out of the Windfury Totem's range (Reminders.lua)
    coverStyle = "card",  -- "card" (full obsidian header + names) | "compact" (slim icon strip)
    totemCoverSelf = true, -- include the shaman (YOU) in Windfury coverage & show solo (false = group melees only)
    coverX = -210, coverY = -175, -- the coverage under the reminders, its foot over the player frame
    shieldX = -210, shieldY = -127, -- shaman shield reminder (follows row 3 of Shaman reminders until dragged on its own)
    sndTotem = "none", sndImbue = "none", -- the sounds of those warnings
    totemBuff = 0,       -- Windfury Totem's buff on the shaman, its spell ID as learned out of combat; 0: not yet (Reminders.lua)
    introSeen = false,   -- the short tour at the first start was paged through or skipped (Intro.lua)
    introShown = false,  -- the tour came up on its own once (Intro.lua): never again by itself, whatever ended the session
    introPage = 0,       -- where the intro goes on (Intro.lua: 5 after its reload, 11 on the welcome); 0: from the start

    minimap = true,      -- the minimap button (Minimap.lua)
    minimapAngle = 200,  -- ... where it sits on the minimap's edge, in degrees

    tileLayout = "card", -- the class tiles: the word over the picture, or beside it ("row"); read as the addon loads (ns.tileRow)
    critScale = 1.15,  -- how much larger a critical hit's figure stands
    critStyle = "star", -- what else sets it apart (Display.lua, ns.CRIT_STYLES)
    trace = false,     -- diagnostic log, only with ns.DEV: bounded event trace in the saved variables, read after a /reload
    x = 260, y = 40,   -- the stand-in anchor, used when the target has no nameplate: where a message beside
                       -- the target's plate mostly stands, so that one whose target died moves but a little
    layoutV2 = true,   -- the zones' one move of places still at their old defaults is done (Upgrade below)
    scaleV2 = true,    -- the 0.81.0 per-element scale decoupling migration is done once (Upgrade below)
    introV2 = true,    -- the 0.82.0 interactive onboarding tour was offered once to existing profiles (Upgrade below)
    rowHint = true,    -- a profile from before 1.8.0 was told once that the tiles can be a row again (Intro.lua)
    combatTimerSavedStart = 0, -- monotonic GetTime() fight start saved for mid-combat /reload recovery (0 = none; CombatTimer.lua)
    combatTimerSavedWall = 0,  -- wall-clock time() paired with combatTimerSavedStart to reject stale reboots (0 = none)
}

-- What the addon keeps for itself, with no control in the window: going back to the defaults
-- (Options.lua) leaves these alone. logColorsBackup holds what the player's combat log had before the
-- HIVE log was written (Events.lua); lost, it could not be had again. One list, here.
ns.INTERNAL_KEYS = { pullResume = true, introSeen = true, introShown = true, introPage = true, logColorsBackup = true, logRepair = true,
    logLeft = true, logUndone = true, logColorsPrompted = true,
    totemBuff = true, minimapAngle = true, layoutV2 = true, scaleV2 = true, introV2 = true, rowHint = true,
    combatTimerSavedStart = true, combatTimerSavedWall = true }

-- A tile is drawn at 95% of its old size. Places are in local frame units,
-- stored to the same precision as shared setups.
ns.TILE_BASE = 0.95
local function TileOffset(v)
    return math.floor(v / ns.TILE_BASE * 1000 + 0.5) / 1000
end

-- What a new installation starts with where that is not the default above (or a module's): a set of places and choices
-- that has been played with. Kept apart, because an earlier profile holds every default as its own and what still stands
-- at one follows the automatic row (ns.LayoutAuto): changed above, it would move on everyone's screen. Going back to the
-- defaults and "default positions" take these too (ns.FreshOf).
ns.FRESH = {
    critScale = 1.2, softMotion = true, sndSeal2 = "own:Chime2", sndSeal3 = "own:Saber",
    x = 206, y = 32, rx = 0, ry = 2, tx = 0, ty = TileOffset(-140),
    specHintX = 335, specHintY = -150, endgameProcX = 160, endgameProcY = -96,
    coverStyle = "compact",
    holySpellsDockLink = "free", holySpellsDockX = TileOffset(-156), holySpellsDockY = TileOffset(-184),
    trinketMenu = true, trinketBg = false, trinketsX = -269, trinketsY = -309,
    pullLight = "off", pullLightX = -469, pullLightY = 191,
    -- Off, and as they stand once switched on.
    consumableStyle = "compact", consumableLayout = "grid3", consumableRowAlign = "center", consumablesX = 0, consumablesY = -479,
    rdPerRow = 5, rdBarX = 0, rdBarY = -363,
    rdPicked = "majorArmor,minorArmor,attackPower,attackSpeed,hitReduction,curseOfElements,huntersMark,judgementOfWisdom,judgementOfLight,judgementOfCrusader",
}
function ns.FreshOf(key)
    local v = ns.FRESH[key]
    if v == nil then return ns.DEFAULTS[key] end
    return v
end

-- Keep the screen centres of placed tiles and free side fields. Untouched
-- defaults still follow the automatic layout. Shared codes omit default axes.
function ns.ResizeTilePlaces(places, mode)
    if type(places) ~= "table" then return end
    local S = ns.Specs
    local function Keep(kx, ky)
        local x, y = places[kx], places[ky]
        if x == nil and y == nil then return end
        local dx, dy = ns.DEFAULTS[kx], ns.DEFAULTS[ky]
        if x == nil then x = dx end
        if y == nil then y = dy end
        -- An HC1 code omits an automatic place altogether. An explicit
        -- pair can land on the old default at the new size.
        if type(x) ~= "number" or type(y) ~= "number" or (mode ~= "import" and x == dx and y == dy) then return end
        -- HC1 always uses the original units. Keep full precision on the
        -- way out so a round trip loses nothing at the third decimal.
        if mode == "export" then
            places[kx], places[ky] = x * ns.TILE_BASE, y * ns.TILE_BASE
        else
            -- Match the precision of the old setup signature on upgrade.
            if not mode then
                x, y = math.floor(x * 1000 + 0.5) / 1000, math.floor(y * 1000 + 0.5) / 1000
            end
            places[kx], places[ky] = TileOffset(x), TileOffset(y)
        end
    end
    Keep("tx", "ty")
    for class in pairs(S and S.MAIN_TILES or {}) do
        if class ~= "PALADIN" then Keep(S.MainKeys(class)) end
    end
    for key, a in pairs(S and S.anchors or {}) do
        if not a.scaleKey then
            Keep(key .. "X", key .. "Y")
            if a.relClass then Keep(key .. "DX", key .. "DY") end
        end
    end
end

local TRACE_MAX = 3000

-- A saved value does not say whether it was a default or a deliberate choice.
-- Preserve valid display, sound and position choices across schema versions.
local function Upgrade(db)
    local had = next(db) ~= nil and (tonumber(db.v) or 1) or nil
    -- 5: the Windfury test from the combat log's lines was on for a while before a release; off again.
    if had and had < 5 then db.wfLines = nil end
    -- 6: Windfury damage is public; earlier versions forced this development setting off.
    if had and had < 6 then db.wfLines = true end
    -- 8: Feral's legacy single-debuff choices ("faerie"/"rake"/"rip") map onto the segmented control.
    if had and had < 8 then
        if db.feralMissing == "faerie" then db.feralMissing = "all"
        elseif db.feralMissing == "rake" or db.feralMissing == "rip" then db.feralMissing = "bleeds" end
    end
    -- 9: existing profiles preserve pre-0.61.0 behavior for Frost FoF ("any") and Fury priority ("bt");
    -- fresh installations get the new defaults ("shatter" and "ww").
    if had and had < 9 then
        if db.mageFrostFoF == nil then db.mageFrostFoF = "any" end
        if db.furyPrio == nil then db.furyPrio = "bt" end
    end
    -- 10: Rogue split into Assassination, Combat and Subtlety (0.67.0). Carry over legacy tile switch,
    -- Rupture chip choice and saved tile position before unknown-key cleanup.
    -- Legacy rogueTile="on" maps to "auto" on all three specs (AutoSpec covers every build + Shank leveling
    -- fallback) so Assassination/Subtlety upgraders never get a second duplicate Combat tile.
    if had and had < 10 then
        if db.rogueTile == "off" then
            if db.rogueAssaTile == nil then db.rogueAssaTile = "off" end
            if db.rogueCombatTile == nil then db.rogueCombatTile = "off" end
            if db.rogueSubTile == nil then db.rogueSubTile = "off" end
        end
        if db.rogueRupture == true or db.rogueRupture == false then
            if db.rogueAssaRupture == nil then db.rogueAssaRupture = db.rogueRupture end
            if db.rogueCombatRupture == nil then db.rogueCombatRupture = db.rogueRupture end
            if db.rogueSubRupture == nil then db.rogueSubRupture = db.rogueRupture end
        end
        if type(db.rogueTileX) == "number" and type(db.rogueTileY) == "number" then
            if db.rogueAssaTileX == nil then db.rogueAssaTileX, db.rogueAssaTileY = db.rogueTileX, db.rogueTileY end
            if db.rogueCombatTileX == nil then db.rogueCombatTileX, db.rogueCombatTileY = db.rogueTileX, db.rogueTileY end
            if db.rogueSubTileX == nil then db.rogueSubTileX, db.rogueSubTileY = db.rogueTileX, db.rogueTileY end
        end
    end
    -- 11: Elemental Chain Lightning defaults to Clearcasting / Lightning Mastery ("clearcast", wowsims/forever PR #1234)
    -- on fresh installations; existing profiles (v <= 10) preserve their pre-0.67.3 mana-gated CL mode ("mana") and
    -- saved eleClMana threshold.
    if had and had < 11 then
        if db.eleClMode == nil then db.eleClMode = "mana" end
    end
    -- 12: two movers got a new default place (Gear Procs right of centre as small signets, the wider tank
    -- cooldown bars grown to the left only). A profile still at the old default (never dragged: the defaults are saved
    -- with it) takes the new one; a place chosen by hand stays.
    if had and had < 12 then
        if db.endgameProcX == 0 and db.endgameProcY == -96 then db.endgameProcX, db.endgameProcY = nil, nil end
        if db.tankCDsX == -260 and db.tankCDsY == -140 then db.tankCDsX, db.tankCDsY = nil, nil end
    end
    -- 13: one main place per class (Specs.lua, S.MAIN_TILES). A paladin's (the twist tile's place) at the old
    -- default 0/-135 takes the new -190, every class's main tile's height; the tank cooldowns, now signets, at an old
    -- default take their new place beside the Gear Procs. A place chosen by hand stays.
    if had and had < 13 then
        -- The shaman's reminders keep where they stood: their place was the twist tile's until now.
        if db.remX == nil and type(db.tx) == "number" and type(db.ty) == "number" then db.remX, db.remY = db.tx, db.ty end
        -- At their old defaults: the shaman's new column left of the main tile (Reminders.lua).
        if db.remX == 0 and db.remY == -135 then db.remX, db.remY = nil, nil end
        if db.coverX == 0 and db.coverY == -199 then db.coverX, db.coverY = nil, nil end
        if db.tx == 0 and db.ty == -135 then db.ty = nil end
        if db.rx == 0 and db.ry == -96 then db.ry = nil end
        if db.pullOpenerX == 0 and db.pullOpenerY == -44 then db.pullOpenerX, db.pullOpenerY = nil, nil end
        if (db.tankCDsX == -260 or db.tankCDsX == -274) and db.tankCDsY == -140 then db.tankCDsX, db.tankCDsY = nil, nil end
    end
    -- 14: Forever Build 1.60.1.71309 (Call of Thunder -50% mana cost, wowsims/forever PR #1425) makes
    -- mana-gated Chain Lightning on cooldown ("mana", >= 20%) the default on fresh installations; existing
    -- profiles keep their saved eleClMode and eleClMana (and preserve pre-0.88.2 defaults if either field was nil).
    if had and had < 14 then
        if db.eleClMode == nil then db.eleClMode = "clearcast" end
        if db.eleClMana == nil then db.eleClMana = 0.40 end
    end
    -- 15: Rogue NO SLICE reminder is decoupled onto its own movable anchor (rogueSliceX/Y, default 0/-225).
    -- Existing profiles that already moved their Rogue tile start NO SLICE right beneath it once, then stay independent.
    if had and had < 15 then
        if db.rogueSliceX == nil and db.rogueSliceY == nil then
            local rx, ry
            if type(db.mainROGUEX) == "number" and type(db.mainROGUEY) == "number" then
                if db.mainROGUEX ~= 0 or db.mainROGUEY ~= -190 then
                    rx, ry = db.mainROGUEX, db.mainROGUEY
                end
            elseif db.mainSetROGUE ~= true then
                local legacy = {
                    { "rogueAssaTile", 0, -190 },
                    { "rogueCombatTile", 0, -252 },
                    { "rogueSubTile", 0, -314 },
                }
                for _, entry in ipairs(legacy) do
                    local lx, ly = db[entry[1] .. "X"], db[entry[1] .. "Y"]
                    if type(lx) == "number" and type(ly) == "number" and (lx ~= entry[2] or ly ~= entry[3]) then
                        rx, ry = lx, ly
                        break
                    end
                end
            end
            if rx and ry then
                db.rogueSliceX, db.rogueSliceY = rx, ry - 35
            end
        end
    end
    -- 16: All class reminder chips are decoupled onto their own independent movable anchors.
    -- Profiles that already moved a class's main tile carry that offset over once onto each newly decoupled
    -- chip of that class (skipping rogueSlice which migrated in v15) and remain independent afterwards.
    if had and had < 16 then
        local CLASSES_V16 = {
            {
                class = "ROGUE",
                legacy = { { "rogueAssaTile", 0, -190 }, { "rogueCombatTile", 0, -252 }, { "rogueSubTile", 0, -314 } },
                chips = { { "roguePoison", -54, -247 }, { "rogueRupture", 54, -247 }, { "rogueHemo", -54, -247 } },
            },
            {
                class = "WARRIOR",
                legacy = { { "armsTile", 0, -190 }, { "furyTile", 0, -245 }, { "warriorTankTile", 0, -170 } },
                chips = { { "armsRend", 0, -225 } },
            },
            {
                class = "DRUID",
                legacy = { { "feralTile", 0, -245 }, { "bearTankTile", 0, -170 }, { "balanceTile", 0, -295 }, { "healDruidTile", 0, -345 } },
                chips = {
                    { "balanceMoonfire", -29, -225 }, { "balanceSwarm", 29, -225 },
                    { "feralFaerie", -90, -225 }, { "feralRake", -30, -225 }, { "feralRip", 30, -225 },
                },
            },
            {
                class = "SHAMAN",
                legacy = { { "enhTile", 0, -248 }, { "eleTile", 0, -296 }, { "healShamanTile", 0, -384 } },
                chips = { { "eleFlame", 0, -225 } },
            },
            {
                class = "HUNTER",
                legacy = { { "hunterWeave", 0, -190 }, { "hunterHawk", 0, -238 }, { "hunterSniper", 0, -286 } },
                chips = { { "hunterMark", -46, -225 }, { "hunterSting", 44, -225 } },
            },
            {
                class = "MAGE",
                legacy = { { "mageArcane", 0, -190 }, { "mageFire", 0, -252 }, { "mageFrost", 0, -324 } },
                chips = { { "mageScorch", 0, -225 } },
            },
            {
                class = "PRIEST",
                legacy = { { "priestShadowTile", 0, -190 }, { "healPriestTile", 0, -242 } },
                chips = { { "priestPain", -48, -225 }, { "priestPlague", 48, -225 } },
            },
            {
                class = "WARLOCK",
                legacy = { { "wlAffTile", 0, -190 }, { "wlDemoTile", 0, -252 }, { "wlDestroTile", 0, -314 } },
                chips = {
                    { "wlCor", -56, -225 }, { "wlBoa", 0, -225 }, { "wlSl", 56, -225 },
                    { "wlBrand", 0, -225 },
                    { "wlSfShadow", -98, -225 }, { "wlImmo", 0, -225 }, { "wlSfFire", 98, -225 },
                },
            },
        }
        for _, cfg in ipairs(CLASSES_V16) do
            local mx, my
            local kx, ky = "main" .. cfg.class .. "X", "main" .. cfg.class .. "Y"
            if type(db[kx]) == "number" and type(db[ky]) == "number" then
                if db[kx] ~= 0 or db[ky] ~= -190 then mx, my = db[kx], db[ky] end
            elseif db["mainSet" .. cfg.class] ~= true then
                for _, entry in ipairs(cfg.legacy) do
                    local lx, ly = db[entry[1] .. "X"], db[entry[1] .. "Y"]
                    if type(lx) == "number" and type(ly) == "number" and (lx ~= entry[2] or ly ~= entry[3]) then
                        mx, my = lx, ly
                        break
                    end
                end
            end
            local sliceX, sliceY
            if cfg.class == "ROGUE" then
                sliceX = type(db.rogueSliceX) == "number" and db.rogueSliceX or 0
                sliceY = type(db.rogueSliceY) == "number" and db.rogueSliceY or -225
            end
            if mx and my then
                local dx, dy = mx, my - (-190)
                for _, ch in ipairs(cfg.chips) do
                    local ckx, cky = ch[1] .. "X", ch[1] .. "Y"
                    if db[ckx] == nil and db[cky] == nil then
                        local nx, ny = ch[2] + dx, ch[3] + dy
                        if sliceX and math.abs(nx - sliceX) < 92 and math.abs(ny - sliceY) < 22 then
                            ny = sliceY - 22
                        end
                        db[ckx], db[cky] = nx, ny
                        if type(db.chipAutoDrop) ~= "table" then db.chipAutoDrop = {} end
                        db.chipAutoDrop[ch[1]] = true
                    end
                end
            elseif sliceX then
                for _, ch in ipairs(cfg.chips) do
                    local ckx, cky = ch[1] .. "X", ch[1] .. "Y"
                    if db[ckx] == nil and db[cky] == nil then
                        local nx, ny = ch[2], ch[3]
                        if math.abs(nx - sliceX) < 92 and math.abs(ny - sliceY) < 22 then
                            db[ckx], db[cky] = nx, sliceY - 22
                            if type(db.chipAutoDrop) ~= "table" then db.chipAutoDrop = {} end
                            db.chipAutoDrop[ch[1]] = true
                        end
                    end
                end
            end
        end
    end
    -- 17: preserve the old shared switch once. The individual choices underneath it stay intact.
    -- A disabled pull card used to silence its horn too. Keep the chosen sound for later.
    if had and had < 17 then
        if db.missCards == nil then db.missCards = db.enabled ~= false end
        if db.holyCues == nil then db.holyCues = db.enabled ~= false end
        if db.pullRoast == nil then db.pullRoast = true end
        if db.pullFlash == nil then db.pullFlash = true end
        if db.pullRoast == false then
            if db.pullHorn == nil then db.pullHorn = false end
            db.pullFlash = false
        end
        if db.softMotion == nil then db.softMotion = true end
        if db.layoutV3 == nil then db.layoutV3 = false end
    end
    -- 18 (1.0.3): Pre-Cast Timer is opt-in (default false) on fresh installations;
    -- existing profiles keep their saved choice (and preserve pre-1.0.3 true if nil).
    if had and had < 18 then
        if db.pullOpener == nil then db.pullOpener = true end
    end
    -- 19 (1.3.1): Arcane Wrath's stack count has an Auto (-1): 4 with Heating Up, as the old default, 0+ for Pure
    -- Arcane, whose rotation asks for no stacks (wowsims arcane.apl.json). The old default 4 was saved with every
    -- profile, so it moves to Auto once (nothing changes for Arcane-Fire); a chosen 0+ or 3+ stays, and so does a 4
    -- picked from here on.
    if had and had < 19 and db.mageWrathAt == 4 then db.mageWrathAt = -1 end
    -- 20: fewer looks for the twist tile and its highlight. One that is gone
    -- takes its nearest kin; every look that is left, its place and its size stay as saved.
    if had and had < 20 then
        local GONE = {
            twistStyle = { pips = "card", fill = "card", tile = "card", below = "card" },
            twistGlow = { ants = "proc", pulse = "corners", pixel = "corners", sweep = "corners" },
            twistGlowColor = { emerald = "gold", ember = "gold" },
        }
        for key, to in pairs(GONE) do
            local new = to[db[key]]
            if new then db[key] = new end
        end
    end
    -- 21: a hunter's weave style goes by the talents. The old default "normal" was saved
    -- with every profile, "max" is gone, and "melee" was set by hand for one of two builds: all of them to Auto once.
    if had and had < 21 then db.hunterWeaveMode = "auto" end
    -- zones (0.80.0; marker layoutV2, once): a place still at its old default takes the new one, a place
    -- moved by hand stays. The pull light leaves the cards' corridor for the screen's edge (300/150 -> -460/140), Combat
    -- Guard and the mana chip leave the belt under the player frame for the warnings' column right of the main tile
    -- (0/-356 and 0/-416 -> 343/-67 and 343/-39), the warnings move 40 right (295 -> 335), the Pre-Cast Timer 12 up
    -- (0/-34 -> 0/-22). The new places are the anchors' own defaults (S.Anchor), which InitDB fills in.
    if had and db.layoutV2 ~= true then
        if db.pullLightX == 300 and db.pullLightY == 150 then db.pullLightX, db.pullLightY = nil, nil end
        if db.combatGuardX == 0 and db.combatGuardY == -356 then db.combatGuardX, db.combatGuardY = nil, nil end
        if db.raidManaX == 0 and db.raidManaY == -416 then db.raidManaX, db.raidManaY = nil, nil end
        if db.specHintX == 295 and db.specHintY == -150 then db.specHintX, db.specHintY = nil, nil end
        if db.pullOpenerX == 0 and db.pullOpenerY == -34 then db.pullOpenerX, db.pullOpenerY = nil, nil end
        -- The shaman's column: its coverage card is 64 high now; at the old defaults its foot stood at -222, under -207.
        if db.remX == -210 and db.remY == -100 then db.remX, db.remY = nil, nil end
        if db.coverX == -210 and db.coverY == -177 then db.coverX, db.coverY = nil, nil end
        -- The cards' nudge from the plate was in their units at 1.1: the same
        -- place on the screen at 1.0.
        for _, k in ipairs({ "ox", "oy" }) do
            if type(db[k]) == "number" and db[k] ~= 0 then db[k] = math.floor(db[k] * 1.1 + 0.5) end
        end
    end
    if had then db.layoutV2 = true end
    -- Scale decoupling migration (0.81.0, marker scaleV2, once): up to 0.80.0 every S.Anchor scaled by twistScale.
    -- Existing profiles with a custom twistScale or custom pullScale/realScale keep their exact on-screen sizes
    -- and pixel positions when upgrading to per-element scale keys.
    if had and db.scaleV2 ~= true then
        local oldTwist = tonumber(db.twistScale) or 1
        if oldTwist <= 0 then oldTwist = 1 end
        if oldTwist ~= 1 then
            for _, sk in ipairs({ "gearProcScale", "tankCdScale", "warningScale", "bannerScale" }) do
                if db[sk] == nil then db[sk] = oldTwist end
            end
        end
        local function RescalePos(xk, yk, newScale)
            if type(db[xk]) == "number" and type(db[yk]) == "number" and newScale > 0 and math.abs(oldTwist - newScale) > 0.001 then
                local ratio = oldTwist / newScale
                db[xk] = math.floor(db[xk] * ratio + 0.5)
                db[yk] = math.floor(db[yk] * ratio + 0.5)
            end
        end
        RescalePos("pullLightX", "pullLightY", tonumber(db.pullScale) or 1)
        RescalePos("realLootX", "realLootY", tonumber(db.realScale) or 1)
        db.scaleV2 = true
    elseif not had then
        db.scaleV2 = true
    end
    -- 22: the bar (seal, tile, Judgement, Vengeance) stands in one look and size for everyone, once: its measures are
    -- new, and a size or a look saved for the old ones no longer fits. Which seals, the pattern, the places and every
    -- other choice stay. What was saved is kept in barBackup. After the scales' own step above, which reads the old size.
    if had and had < 22 then
        local BAR = { twistStyle = "panel", twistScale = 1, twistGlow = "corners", twistGlowColor = "gold", twistJudge = true,
            sealChip = true, sealStyle = "label", sealScale = 1, retVengeance = true,
            holySpellsDockLink = "auto", retShockVengLink = "auto" }
        local by = tonumber(db.twistScale) or 1
        -- A place is saved in the tiles' own units: one chosen by hand is turned into the new size's, so that every
        -- class's tile stays where it stands. At its default place a tile takes the new size's default.
        if by > 0 then by = math.max(0.5, math.min(2.5, by)) end
        if by > 0 and by ~= 1 then
            local function Turn(places, kx, ky)
                local x, y = places[kx], places[ky]
                if type(x) ~= "number" or type(y) ~= "number" or (x == ns.DEFAULTS[kx] and y == ns.DEFAULTS[ky]) then return end
                places[kx], places[ky] = math.floor(x * by + 0.5), math.floor(y * by + 0.5)
            end
            -- The places kept for "restore the old layout" as well.
            local function Keep(kx, ky)
                Turn(db, kx, ky)
                if type(db.layoutBackup) == "table" then Turn(db.layoutBackup, kx, ky) end
            end
            Keep("tx", "ty")
            local S = ns.Specs
            for class in pairs(S and S.MAIN_TILES or {}) do
                if class ~= "PALADIN" then Keep(S.MainKeys(class)) end
            end
            for key, a in pairs(S and S.anchors or {}) do
                if not a.scaleKey then
                    Keep(key .. "X", key .. "Y")
                    if a.relClass then Keep(key .. "DX", key .. "DY") end
                end
            end
        end
        local backup = {}
        for key, new in pairs(BAR) do
            if db[key] ~= nil and db[key] ~= new then backup[key] = db[key] end
            db[key] = new
        end
        if next(backup) ~= nil then db.barBackup = backup end
    end
    -- 23: Arcane Fire used the Fire lists. Each character's first confirmed
    -- talents decide whether it needs a separate Arcane copy.
    if had and had < 23 then
        for _, name in ipairs({ "consumableSlots", "trinketProfiles" }) do
            if type(db[name]) == "table" then
                for _, rec in pairs(db[name]) do
                    local lists = type(rec) == "table" and rec.bySpec
                    if type(lists) == "table" and rec.lastSpec == "mageFire" and type(lists.mageFire) == "table" then
                        rec.pendingArcane = true
                    end
                end
            end
        end
    end
    -- 24: the card's plaque is 4 higher. A saved place is a tile's middle: lifted by half of that, its foot stays where it was
    -- and it grows upward. What the player docked on top of a tile is laid to its new edge at the login (Specs.lua), what is docked
    -- beside one stays as high as it was. The row is as high as before.
    if had and had < 24 and db.tileLayout ~= "row" then
        local LIFT, S = 2, ns.Specs
        local function Lift(places)
            local up = {}
            local function Up(class, kx, ky)
                local x, y = places[kx], places[ky]
                if type(y) == "number" and not (x == ns.DEFAULTS[kx] and y == ns.DEFAULTS[ky]) then places[ky], up[class] = y + LIFT, true end
            end
            Up("PALADIN", "tx", "ty")
            for class in pairs(places.layoutV3 ~= false and S and S.MAIN_TILES or {}) do
                if class ~= "PALADIN" then Up(class, S.MainKeys(class)) end
            end
            return up
        end
        local up, scale = Lift(db), (tonumber(db.globalScale) or 1) * (tonumber(db.twistScale) or 1)
        if type(db.layoutBackup) == "table" then Lift(db.layoutBackup) end
        for _, dock in pairs(S and type(db.anchorDocks) == "table" and db.anchorDocks or {}) do
            if type(dock) == "table" and type(dock.target) == "string" and (dock.side == "left" or dock.side == "right") and up[S.DockClass(dock.target)] then
                dock.offset = (tonumber(dock.offset) or 0) - LIFT * scale
            end
        end
    end
    if had and had < 25 then
        ns.ResizeTilePlaces(db)
        ns.ResizeTilePlaces(db.layoutBackup)
        if type(db.setupBackup) == "table" then
            ns.ResizeTilePlaces(db.setupBackup.set)
            ns.ResizeTilePlaces(db.setupBackup.put)
        end
    end
    -- 0.82.0: offer the interactive onboarding tour once to existing profiles
    -- from before 0.82.0 while keeping every saved setting intact; once seen or skipped, never again.
    if had and db.introV2 ~= true then
        if (tonumber(db.introPage) or 0) < 3 then
            db.introSeen = false
            db.introShown = false
            db.introPage = 0
        end
        db.introV2 = true
    elseif not had then
        db.introV2 = true
    end
    if had and db.rowHint == nil then db.rowHint = false end
    if not had then for key, v in pairs(ns.FRESH) do db[key] = v end end
    db.v = ns.DEFAULTS.v
end

-- All controls use the same setter; no import bookkeeping is needed.
-- Keep saved coordinates in their original units, including those of non-tile anchors.
ns.TWIST_BASE = 1.0
function ns.GlobalScale()
    local db = ns.db
    local v = db and tonumber(db.globalScale) or 1
    if v < 0.5 then v = 0.5 elseif v > 2 then v = 2 end
    return v
end
function ns.ElementScale(key)
    local db = ns.db
    local elem = (key and db and tonumber(db[key])) or 1
    if elem < 0.5 then elem = 0.5 elseif elem > 2.5 then elem = 2.5 end
    return ns.GlobalScale() * elem * (key == "twistScale" and ns.TILE_BASE or 1)
end
function ns.TwistScale()
    return ns.ElementScale("twistScale")
end
function ns.WarningScale()
    return ns.ElementScale("warningScale")
end
function ns.GearProcScale()
    return ns.ElementScale("gearProcScale")
end
function ns.TankCdScale()
    return ns.ElementScale("tankCdScale")
end
function ns.BannerScale()
    return ns.ElementScale("bannerScale")
end
function ns.CombatTimerScale()
    return ns.ElementScale("combatTimerScale")
end
function ns.ConsumableScale()
    return ns.ElementScale("consumableScale")
end
function ns.TrinketScale()
    return ns.ElementScale("trinketScale")
end
function ns.RaidDebuffsScale()
    return ns.ElementScale("rdBarScale")
end
function ns.TwistUnits(v)
    return v / ns.TWIST_BASE
end
-- Snap the requested screen position once. A 1 px move at 200% is half
-- a frame unit. Keep that fraction through reloads and chained docks.
function ns.TwistSaved(screen, scale)
    return math.floor(screen + 0.5) * ns.TWIST_BASE / (scale or 1)
end

-- Consistent Auto / On / Off mode for the Retribution Twist tile (legacy saved true -> "on", false -> "off").
function ns.TwistMode(v)
    if v == nil and ns.db then v = ns.db.twist end
    if v == false or v == "off" then return "off" end
    if v == true or v == "on" then return "on" end
    return "auto"
end
-- Deep Retribution DPS talents (20+ points in Ret): separates 21/0/30 Holy Shock Ret (which often takes 1/2
-- Infusion of Light as filler to reach Holy Shock) from Holy Paladin healers.
function ns.PaladinRetDps()
    local S = ns.Specs
    local Has = S and S.Has
    if not Has then return false end
    return Has("championOfTheLight") or Has("vengeance") or Has("sacredArbiter")
end

-- True for Holy Paladin healers (Light's Vigil, or Infusion of Light without deep Retribution DPS talents).
function ns.PaladinHolyHealer()
    local S = ns.Specs
    local Has = S and S.Has
    if not Has then return false end
    if Has("lightsVigil") then return true end
    if not Has("infusionOfLight") then return false end
    return not (Has("championOfTheLight") or Has("vengeance") or Has("sacredArbiter"))
end

-- Twisting is Unsealed Wrath's, Retribution's 31-point talent (Events.lua ReadWrath, ns.wrathKnown): without it no
-- seal leaves copies, so a Protection or Holy paladin never gets the tile, whatever is chosen
-- (0.62.0 had turned the old default true into "on" for
-- everyone, and the Protection preview and unlock showed Retribution's tile over the shield tile). "On" keeps it
-- up wherever the talent is not proven missing; Auto also hides it for the other specs' talents, as before.
function ns.TwistOn(mode)
    if mode == nil then
        local db = ns.db
        mode = db and db.twist
    end
    if mode == false or mode == "off" then return false end
    if ns.wrathKnown == false then return false end
    if mode == true or mode == "on" then return true end
    local S = ns.Specs
    local tal = S and S.talent
    if not tal then return true end
    if tal.holyShield == true or tal.lightsVigil == true then return false end
    if tal.infusionOfLight == true and not (tal.championOfTheLight == true or tal.vengeance == true or tal.sacredArbiter == true) then
        return false
    end
    return true
end

-- Whether this Paladin plays a seal-using spec (Unsealed Wrath Ret, 21/0/30 Holy Shock Ret, or leveling/non-UW Ret)
-- rather than Protection (which has its own built-in seal field on the Shield tile) or Holy Healer.
function ns.PaladinSealUser()
    if ns.TwistOn() then return true end
    local S = ns.Specs
    local protOwned = S and S.UnifiedCardOwns and S.UnifiedCardOwns("protShield") == true
    if not protOwned then
        if S and S.Has and S.Has("holyShield") then return false end
        if ns.Prot and ns.Prot.TilesOn and ns.Prot.TilesOn() == true then return false end
    end
    if ns.PaladinHolyHealer() then return false end
    if ns.Healers and ns.Healers.SpecOn and ns.Healers.SpecOn("PALADIN") == true then return false end
    if ns.RetShock and ns.RetShock.TileOn and ns.RetShock.TileOn() == true then return true end
    -- Pure Holy leveling paladin with Holy Shock and no Ret DPS talents: stay quiet.
    if S and S.Has and S.Has("holyShock") and not ns.PaladinRetDps() and not S.Has("sealOfCommand") then
        return false
    end
    return true
end

-- Whether Twist.lua's active seal display (and its combat NO SEAL backing) should be shown.
-- Decoupled from Unsealed Wrath so 21/0/30 Holy Shock Ret and leveling/non-UW Ret builds keep the seal timer.
function ns.SealChipOn()
    local db = ns.db
    if not (db and db.sealChip == true) then return false end
    if ns.TwistOn() then return true end
    if ns.RetShock and ns.RetShock.TileOn and ns.RetShock.TileOn() == true then return true end
    return ns.PaladinSealUser()
end

function ns.SetOption(key, value)
    if not ns.db then return end
    if key == "abilityCard" then
        local class = (ns.Specs and ns.Specs.class) or (ns.PlayerClass and ns.PlayerClass())
        if class then
            if type(ns.db.abilityCardByClass) ~= "table" then ns.db.abilityCardByClass = {} end
            ns.db.abilityCardByClass[class] = (value == true) or nil
            if not next(ns.db.abilityCardByClass) then ns.db.abilityCardByClass = nil end
        end
        ns.db.abilityCard = false
        return
    end
    if key == "pullLight" and value == "off" and ns.db.pullLight ~= "off" then
        ns.db.pullResume = ns.db.pullLight == "always" and "always" or "auto"
    end
    ns.db[key] = value
end

-- The game's sound channels, in the order of its sound options; the first is the default.
ns.SOUND_CHANNELS = { "Master", "SFX", "Music", "Ambience", "Dialog" }
local SOUND_CHANNEL_SET = { Master = true, SFX = true, Music = true, Ambience = true, Dialog = true }
function ns.SoundChannel(db)
    db = db or ns.db
    local v = db and db.soundChannel
    if v and SOUND_CHANNEL_SET[v] then return v end
    return ns.SOUND_CHANNELS[1]
end

function ns.WarningsOnly(db)
    db = db or ns.db
    return db ~= nil and db.warningsOnly == true
end
-- Talent and spellbook lookups stay available for the guide, alerts and independent modules.
function ns.ClassDisplaysEnabled(db)
    db = db or ns.db
    -- Class-specific reminders such as NO PAIN may still need the target while
    -- Warnings Only hides the main tile. With warnings off they can sleep too.
    return db ~= nil and db.classDisplays ~= false and (db.warningsOnly ~= true or db.combatWarnings ~= false)
end
function ns.ClassDisplaysOn(db)
    db = db or ns.db
    return db ~= nil and db.classDisplays ~= false and db.warningsOnly ~= true
end
function ns.GearTimersOn(db)
    db = db or ns.db
    return db ~= nil and db.gearTimers ~= false and db.warningsOnly ~= true
end
function ns.ProcCardsOn(db)
    db = db or ns.db
    return db ~= nil and db.procModule ~= false and db.enabled == true and db.warningsOnly ~= true
end
function ns.MissCardsOn(db)
    db = db or ns.db
    return db ~= nil and db.combatWarnings ~= false and db.missCards ~= false
end
function ns.HolyCuesOn(db)
    db = db or ns.db
    return ns.ClassDisplaysOn(db) and db.holyCues ~= false
end

-- A failed interrupt or taunt shares the message pool, never the proc switch or sound queue.
function ns.CardOn(payload)
    if payload.missCard then return ns.MissCardsOn() end
    return ns.ProcCardsOn()
end

-- Whether procs are watched at all: for their cards ("Proc messages", db.enabled) or for a proc sound
-- alone (many players use it mainly for the sound). db.enabled stays the cards' own
-- switch (Display.lua, ns.Emit); everything that detects asks this instead.
local PROC_SOUNDS = { "sndWindfury", "sndHoJ", "sndSeal1", "sndSeal2", "sndSeal3" }
local SEAL_SOUNDS = { "sndSeal1", "sndSeal2", "sndSeal3" }
ns.PROC_SOUNDS = PROC_SOUNDS
local function SealSoundSelected(db)
    if not ns.sealClass or not db.seals then return false end
    for i = 1, #SEAL_SOUNDS do
        local v = db[SEAL_SOUNDS[i]]
        if v and v ~= "none" then return true end
    end
    return false
end

-- Only stable exclusions belong in the menu. Gear, party changes and a
-- particular swing's attribution still go through HojOnly and HojCoveredSince.
local HOJ_TALENT = { PALADIN = "reckoning", WARRIOR = "weaponmaster", ROGUE = "hackAndSlash" }
function ns.HojSoundPause(db)
    local class = ns.PlayerClass()
    if class == "SHAMAN" and not db.windfury then return "windfury" end
    local talent = HOJ_TALENT[class]
    if talent and ns.Specs and ns.Specs.Has and ns.Specs.Has(talent) then return "otherTalent" end
end

-- A saved choice can become usable again after a respec. One remaining
-- source is sufficient, even when another one cannot currently sound.
function ns.ProcSoundPause(db)
    if db.windfury and db.sndWindfury and db.sndWindfury ~= "none" then return end
    local copies = SealSoundSelected(db)
    if copies and ns.wrathKnown ~= false then return end
    if db.sndHoJ and db.sndHoJ ~= "none" then return ns.HojSoundPause(db) end
    return copies and "copies" or "off"
end

function ns.ProcsOn(db)
    db = db or ns.db
    if not db or db.procModule == false or ns.WarningsOnly(db) then return false end
    return db.enabled == true or ns.ProcSoundPause(db) == nil
end
-- A new seal or Windfury listener can only be installed after combat.
-- While another reader continues, never publish from partial coverage.
function ns.ProcListening(key)
    return ns.db and ns.db[key] and (not ns.lockedReaders or ns.lockedReaders[key])
end
-- Whether the combat log's own lines are wanted: with the cards on, and for a seal sound, which needs
-- the player's own lines to tell a release. With the cards off, a Windfury or Hand of Justice sound
-- alone goes by the game's cooldown and combat text and leaves the log's filter alone.
function ns.SealLinesWanted(db)
    db = db or ns.db
    if not (db and db.procModule ~= false and ns.sealClass and db.seals) or ns.WarningsOnly(db) then return false end
    -- Single Command hits still have cards without Unsealed Wrath.
    return db.enabled == true or (ns.wrathKnown ~= false and SealSoundSelected(db))
end

function ns.LogWanted(db)
    db = db or ns.db
    if not db then return false end
    if ns.ProcCardsOn(db) or ns.SealLinesWanted(db) then return true end
    -- Overpower and missed abilities need verified own event types even with numeric cards off.
    if ns.Plates and ns.Plates.OverpowerWanted and ns.Plates.OverpowerWanted() then return true end
    return ns.MissCardsOn(db) and ns.Specs ~= nil and ns.Specs.LinesIndependentWanted("miss")
end

-- Up to 1.11.5 each of a class's tiles had a dock of its own for the one place they share, and all classes' Ability Cards one together
-- (Specs.lua, S.DockName). cards: the classes that have the card on; it goes before the tiles whose place it takes. What was docked
-- to "the" card now hangs on one class's place: the played one's, or the first that has the card, among those that see the frame.
local function DocksByPlace(docks, cards)
    if type(docks) ~= "table" then return end
    local mine = ns.PlayerClass and ns.PlayerClass()
    for key, dock in pairs(docks) do
        if type(dock) == "table" and dock.target == "abilityCardTile" then
            local to
            for class, on in pairs(cards or {}) do
                if on == true and (not ns.Specs or ns.Specs.SeenBy(key, class)) and (to == nil or class == mine or to ~= mine and class < to) then to = class end
            end
            if to then dock.target = "main" .. to else docks[key] = nil end
        end
    end
    for class, tiles in pairs(ns.Specs and ns.Specs.MAIN_TILES or {}) do
        local tile = type(docks.abilityCardTile) == "table" and cards and cards[class] == true and "abilityCardTile" or nil
        for _, key in ipairs(tiles) do tile = tile or type(docks[key]) == "table" and key or nil end
        if tile and docks["main" .. class] == nil then
            local own = { tile = tile }
            for field, v in pairs(docks[tile]) do own[field] = v end
            docks["main" .. class] = own
        end
        for _, key in ipairs(tiles) do docks[key] = nil end
    end
    if ns.Specs then docks.abilityCardTile = nil end
end

-- True once all required runtime files (including TOC additions) loaded in this session.
-- A /reload after updating without restarting WoW leaves new TOC files unloaded.
function ns.RuntimeComplete()
    return ns.UI ~= nil and ns.Modules ~= nil and ns.Share ~= nil and ns.Specs ~= nil
end

-- Called after our SavedVariables have loaded. Only this addon's table is used, even
-- when empty. Existing settings and restoration backups remain in that same table.
function ns.InitDB()
    local db = _G.HIVECombatDB
    if type(db) ~= "table" then db = {} end
    -- In a full addon session (ns.L loaded), an incomplete /reload missed newly added TOC files:
    -- skip upgrades, unknown-key pruning and dock migration so saved settings stay untouched until restart.
    local complete = ns.L == nil or ns.RuntimeComplete()
    -- Absence of the layout choice distinguishes a pre-1.0 profile from someone who
    -- explicitly went back to the old layout. Never replace an existing restore point.
    local port = complete and next(db) ~= nil and (tonumber(db.v) or 1) < 17 and db.layoutV3 == nil and db.layoutBackup == nil
    if complete then Upgrade(db) end
    if type(db.meleeRange) == "boolean" then db.meleeRange = db.meleeRange and "on" or "off" end
    if db.meleeRange ~= "on" and db.meleeRange ~= "off" then db.meleeRange = "auto" end
    -- Consistent Auto / On / Off tile modes (0.62.0): migrate saved booleans before the type-check loop.
    if type(db.twist) == "boolean" then db.twist = db.twist and "on" or "off" end
    if db.twist ~= nil and db.twist ~= "auto" and db.twist ~= "on" and db.twist ~= "off" then db.twist = "auto" end
    for _, k in ipairs({ "protShield", "protTaunt", "warriorTauntTile", "bearGrowlTile", "furyTile" }) do
        if type(db[k]) == "boolean" then db[k] = db[k] and "auto" or "off" end
        if db[k] ~= nil and db[k] ~= "auto" and db[k] ~= "on" and db[k] ~= "off" then db[k] = "auto" end
    end
    if db.eleClMode ~= nil and db.eleClMode ~= "clearcast" and db.eleClMode ~= "mana" and db.eleClMode ~= "off" then
        db.eleClMode = "mana"
    end
    if db.tileLayout ~= nil and db.tileLayout ~= "row" and db.tileLayout ~= "card" then db.tileLayout = "card" end
    if db.critStyle ~= nil and ns.CRIT_STYLES then
        local known = false
        for _, style in ipairs(ns.CRIT_STYLES) do known = known or style == db.critStyle end
        if not known then db.critStyle = nil end
    end
    db.protAuras = false      -- Redoubt and Reckoning are passive and have no switch any more
    db.twistStyle = "panel"   -- the row ("card") and the compact look are gone (1.5.2)
    if db.coverStyle ~= nil and db.coverStyle ~= "card" and db.coverStyle ~= "compact" then
        db.coverStyle = "card"
    end
    for k, v in pairs(ns.DEFAULTS) do
        if db[k] == nil or (k ~= "logColorsBackup" and type(db[k]) ~= type(v)) then db[k] = v end
    end
    -- Retire the unpublished import markers. They can never authorize an import again.
    db.importPending, db.importChoices = nil, nil
    -- Settings this version does not know (an earlier prototype's, the combat log's old choice) are dropped.
    -- Skip pruning and dock migration when a /reload missed newly added TOC files so saved settings stay intact.
    if complete then
        for k in pairs(db) do
            -- pullRoles / real* / tileOrder / anchorDocks / chipAutoDrop / consumable* / trinket* / customDamageProcs / customSounds / abilityCard*: kept across restarts.
            if ns.DEFAULTS[k] == nil and k ~= "traceLines" and k ~= "tracePos" and k ~= "pullRoles"
                and k ~= "realDaily" and k ~= "realLearned" and k ~= "realPending" and k ~= "tileOrder"
                and k ~= "anchorDocks" and k ~= "chipAutoDrop" and k ~= "consumableSlots" and k ~= "consumableLearned"
                and k ~= "trinketProfiles" and k ~= "trinketLearned"
                and k ~= "customDamageProcs" and k ~= "customSounds"
                and k ~= "abilityCardPick" and k ~= "abilityCardByClass"
                and k ~= "layoutBackup" and k ~= "barBackup" and k ~= "setupBackup" then db[k] = nil end
        end
    end
    if db.layoutBackup ~= nil and type(db.layoutBackup) ~= "table" then db.layoutBackup = nil end
    if db.setupBackup ~= nil and type(db.setupBackup) ~= "table" then db.setupBackup = nil end
    if db.tileOrder ~= nil and type(db.tileOrder) ~= "table" then db.tileOrder = nil end
    if db.anchorDocks ~= nil and type(db.anchorDocks) ~= "table" then db.anchorDocks = nil end
    if db.chipAutoDrop ~= nil and type(db.chipAutoDrop) ~= "table" then db.chipAutoDrop = nil end
    if db.consumableSlots ~= nil and type(db.consumableSlots) ~= "table" then db.consumableSlots = nil end
    if db.consumableLearned ~= nil and type(db.consumableLearned) ~= "table" then db.consumableLearned = nil end
    if db.trinketProfiles ~= nil and type(db.trinketProfiles) ~= "table" then db.trinketProfiles = nil end
    if db.trinketLearned ~= nil and type(db.trinketLearned) ~= "table" then db.trinketLearned = nil end
    if db.customDamageProcs ~= nil and type(db.customDamageProcs) ~= "table" then db.customDamageProcs = nil end
    if db.customSounds ~= nil and type(db.customSounds) ~= "table" then db.customSounds = nil end
    if db.abilityCardPick ~= nil and type(db.abilityCardPick) ~= "table" then db.abilityCardPick = nil end
    if db.abilityCardByClass ~= nil and type(db.abilityCardByClass) ~= "table" then db.abilityCardByClass = nil end
    if complete then
        DocksByPlace(db.anchorDocks, db.abilityCardByClass)
        if db.layoutBackup then DocksByPlace(db.layoutBackup.anchorDocks, db.abilityCardByClass) end
    end
    -- What is the author's alone is off in a release, whatever an earlier version saved.
    if not ns.DEV then
        db.trace = false
        db.traceLines, db.tracePos = {}, 0
    end
    -- Before 0.9.0 the addon's font was named for the file it shipped.
    if type(db.font) == "string" and db.font:match("^own:") and db.font ~= "own:Overpass" then db.font = ns.DEFAULTS.font end
    -- 0.80.0: HIVE Highway, the house font, becomes everyone's font once, whatever
    -- was chosen before (Overpass, Expressway, a game or a shared font); a choice made after that stays.
    -- The marker is registered by Media.lua (ns.DEFAULTS.fontV2, an internal key the reset leaves alone).
    if db.fontV2 ~= true then db.font, db.fontV2 = "own:House", true end
    -- A channel the game does not have (edited by hand) is the master volume again.
    db.soundChannel = ns.SoundChannel(db)
    if type(db.traceLines) ~= "table" then db.traceLines = {} end
    db.tracePos = tonumber(db.tracePos) or 0
    _G.HIVECombatDB = db
    ns.db = db
    if port then ns.PortLayout() end
    if not ns.CanRestoreLayout() then db.layoutNotice = false end
    return db
end

-- A value as trace text; a secret is written as "S", never read.
local function T(v)
    if v == nil then return "-" end
    if not Plain(v) then return "S" end
    return tostring(v)
end

-- One line in the ring: seconds since the UI loaded, a tag, then the values.
function ns.Trace(tag, a, b, c, d, e)
    if not ns.DEV then return end
    local db = ns.db
    if not (db and db.trace) then return end
    local now = ns.Now()
    local line = string.format("%.3f %s %s %s %s %s %s", now, tag, T(a), T(b), T(c), T(d), T(e))
    local pos = (db.tracePos % TRACE_MAX) + 1
    db.traceLines[pos] = line
    db.tracePos = pos
end

function ns.ClearTrace()
    local db = ns.db
    if not db or db.tracePos == 0 then return end
    db.traceLines = {}
    db.tracePos = 0
end

function ns.Now()
    return GetTime()
end

-- A wait worked out from a moment already past (a slow frame: its timers come late) is no wait: the
-- next frame. The client's own timer is never handed a negative duration.
function ns.After(seconds, fn)
    if seconds < 0 then seconds = 0 end
    C_Timer.After(seconds, fn)
end

-- The addon's start. The rule: in a fight nothing is registered or unregistered, not even
-- as the addon loads (a /reload in a fight, a login into one). Each module that listens hands its
-- start over here: register (its events; false or an error where they did not all go in;
-- false, "stalled" when its retry budget is exhausted until reload), loaded
-- (what it does at our ADDON_LOADED) and world (at the world entry). Out of a fight it runs at once,
-- as its file loads: the events and their order as they always were. Loaded in a fight, or refused
-- by the client, the module waits, and every module after it as well, so that the order holds. The
-- wait is a timer, which registers nothing. Out of the fight each waiting module registers in the
-- TOC's order; once all are in, what was missed follows in the order the client tells it: our saved
-- settings (ADDON_LOADED, long since loaded), then the world entry. Until then a waiting module is
-- not live and handles nothing (start.live), so that the fight it missed stays silent.
local WAIT = 1
local queue, token = {}, 0

local function Locked()
    local f = _G.InCombatLockdown
    if not f then return false end
    local ok, v = pcall(f)
    return ok and Plain(v) and v == true
end

local function Registered(start)
    local ok, done, reason = pcall(start.register)
    -- A module may exhaust its own registration budget. Keep its place in the
    -- queue, but do not poll a terminal refusal until the next UI load.
    start.stalled = ok and done == false and Plain(reason) and reason == "stalled"
    return ok and done ~= false
end

-- Whether a frame listens to an event, as the client says. Where it cannot say (no such call, an error,
-- an answer that cannot be read) what the registration answered counts (taken).
local function Listening(frame, event, taken)
    local ask = frame.IsEventRegistered
    if type(ask) == "function" then
        local ok, on = pcall(ask, frame, event)
        if ok and Plain(on) then return on == true end
    end
    return taken == true
end

-- A start's registrations (register above), out of a fight only: what of the list the frame does not
-- listen to yet is registered, and the answer is whether it now listens to all of it. A registration
-- that threw or answered false is none, and the start waits and tries again (else a required event
-- once refused would stay out for good). An entry is an event, or { event, unit }.
function ns.Listen(frame, list)
    if Locked() then return false end
    local all = true
    for _, item in ipairs(list) do
        local event, unit = item, nil
        if type(item) == "table" then event, unit = item[1], item[2] end
        if not Listening(frame, event) then
            local ok, answer
            if unit then
                ok, answer = pcall(frame.RegisterUnitEvent, frame, event, unit)
            else
                ok, answer = pcall(frame.RegisterEvent, frame, event)
            end
            if not Listening(frame, event, ok and answer ~= false) then all = false end
        end
    end
    return all
end

local function OwnLoaded()
    if not (addons and addons.IsAddOnLoaded) then return true end
    local ok, loading, loaded = pcall(addons.IsAddOnLoaded, ADDON)
    if not ok or not Plain(loading) or not Plain(loaded) then return false end
    return loaded == true or (loaded == nil and loading == true)
end

local function Entered()
    local f = _G.IsLoggedIn
    if not f then return true end   -- a fight to wait for is a fight in the world
    local ok, v = pcall(f)
    return ok and Plain(v) and v == true
end

local Resume
local function Wait()
    token = token + 1
    for _, start in ipairs(queue) do if start.stalled then return end end
    local mine = token
    ns.After(WAIT, function() if mine == token then Resume() end end)
end

Resume = function()
    if #queue == 0 then return end
    for _, start in ipairs(queue) do if start.stalled then return end end
    if Locked() then
        if OwnLoaded() and ns.CombatTimer and ns.CombatTimer.ResumeLocked then
            pcall(ns.CombatTimer.ResumeLocked)
        end
        Wait()
        return
    end
    for _, start in ipairs(queue) do
        if not start.registered then start.registered = Registered(start) end
        if not start.registered then Wait(); return end
    end
    local list = queue
    queue = {}
    for _, start in ipairs(list) do start.live = true end
    if OwnLoaded() then
        for _, start in ipairs(list) do if start.loaded then pcall(start.loaded) end end
    end
    if Entered() then
        for _, start in ipairs(list) do if start.world then pcall(start.world) end end
    end
end

function ns.Start(start)
    if #queue == 0 and not Locked() and Registered(start) then
        start.registered, start.live = true, true
        return start
    end
    start.registered, start.live = false, false
    queue[#queue + 1] = start
    Wait()
    return start
end

-- Errors, kept per place for /hc check (a copy of the check names the last Lua error of every
-- module): how often, the last message (file:line and its words, the path cut off) and when. Any caller may note one;
-- ns.lastError stays as each caller kept it. A secret message is never read: "?" stands for it.
ns.errors = {}
local ERROR_PLACES = 24
function ns.ErrorText(err)
    if not Plain(err) then return "?" end
    local text = tostring(err)
    -- "Interface/AddOns/HIVECombat/Fury.lua:12: boom" -> "Fury.lua:12: boom"; a stack's first line only.
    text = text:match("^[^\n]*") or text
    text = text:gsub("^[^:]-([%w_]+%.lua:%d+:)", "%1")
    return text:sub(1, 120)
end
function ns.NoteError(where, err)
    where = Plain(where) and type(where) == "string" and where:sub(1, 20) or "?"
    local text = ns.ErrorText(err)
    local e = ns.errors[where]
    if not e then
        local n = 0
        for _ in pairs(ns.errors) do n = n + 1 end
        if n >= ERROR_PLACES then where = "other"; e = ns.errors.other end
    end
    if not e then e = { n = 0 }; ns.errors[where] = e end
    e.n, e.msg, e.at = e.n + 1, text, ns.Now()
    return text
end

-- Counters shown by /hc status.
ns.count = { swing = 0, targetHit = 0, holyHit = 0, burst = 0, shown = 0, combatText = 0, extraText = 0, extraSwing = 0, extraSpell = 0, secretAmount = 0 }

-- Everything that can be dragged (the twist tile, the spot for messages without a nameplate) is
-- locked unless unlocked here, and locks itself again when a fight starts. Unlocking in combat
-- is refused centrally so no UI button or shortcut can enable movers or overwrite live fight tiles.
ns.unlocked = false
function ns.SetUnlocked(unlock)
    if ns.legacyPresent then return false end
    if unlock == true and Locked() then return false end
    ns.unlocked = unlock == true
    if ns.SetAnchorUnlocked then ns.SetAnchorUnlocked(ns.unlocked) end
    if ns.Twist and ns.Twist.SetUnlocked then ns.Twist.SetUnlocked(ns.unlocked) end
    if ns.Reminders then ns.Reminders.SetUnlocked(ns.unlocked) end
    if ns.MeleeRange then ns.MeleeRange.SetUnlocked(ns.unlocked) end
    if ns.Specs then ns.Specs.SetUnlocked(ns.unlocked) end
    if ns.RetShock and ns.RetShock.SetUnlocked then pcall(ns.RetShock.SetUnlocked, ns.unlocked) end
    if ns.Mage and ns.Mage.SetUnlocked then pcall(ns.Mage.SetUnlocked, ns.unlocked) end
    -- The holy row's sample over the paladin's main place (Hammer.lua), after the main tiles stand where they are.
    if ns.Hammer and ns.Hammer.SetUnlocked then pcall(ns.Hammer.SetUnlocked, ns.unlocked) end
    if ns.UI and ns.UI.Unlock and ns.UI.Unlock.SetUnlocked then
        local ok, err = pcall(ns.UI.Unlock.SetUnlocked, ns.unlocked)
        if not ok then ns.NoteError("unlock", err) end
    end
    if ns.OnPlacementChange then ns.OnPlacementChange(ns.unlocked) end
    if ns.OptionsChanged then ns.OptionsChanged() end
    if ns.Intro and ns.Intro.OnLockChange then pcall(ns.Intro.OnLockChange, ns.unlocked) end
    return true
end

-- An otherwise untouched main tile may itself have a user-placed child. Moving either
-- endpoint on upgrade would change the gap between them.
function ns.LayoutDocked(key)
    local docks, S = ns.db and ns.db.anchorDocks, ns.Specs
    if not (key and S and type(docks) == "table") then return false end
    local name = S.DockName(key)
    if docks[name] then return true end
    for _, dock in pairs(docks) do
        if type(dock) == "table" and type(dock.target) == "string" and S.DockName(dock.target) == name then return true end
    end
    return false
end

-- Keep saved coordinates meaningful across scales. Only untouched defaults follow the automatic row.
function ns.LayoutAuto(kx, ky, anchor)
    local db = ns.db
    if not (db and db.layoutV3 and db[kx] == ns.DEFAULTS[kx] and db[ky] == ns.DEFAULTS[ky]) then return false end
    return not ns.LayoutDocked(anchor)
end

function ns.LayoutY(scale)
    return math.max(-187, math.ceil(-207 / scale + 20))
end

do
    -- Derive the allowlist from the registered anchors. The options window, scales, tile order and
    -- individual switches are deliberately independent of the layout trial.
    local function PositionKeys()
        local S = ns.Specs
        if S and S.positionKeys then return S.positionKeys, S.positionCount end
        local keys = { "layoutV3", "x", "y", "pos", "ox", "oy", "rx", "ry", "tx", "ty", "tileSideDock",
            "remX", "remY", "coverX", "coverY", "shieldX", "shieldY", "consumablesWrap" }
        if not (S and S.MAIN_TILES and S.anchors) then return keys, #keys end
        for class in pairs(S.MAIN_TILES) do
            local x, y = S.MainKeys(class)
            if class ~= "PALADIN" then keys[#keys + 1], keys[#keys + 2] = x, y end
        end
        for key, a in pairs(S.anchors) do
            keys[#keys + 1], keys[#keys + 2] = key .. "X", key .. "Y"
            if a.side then keys[#keys + 1] = key .. "Link" end
            if a.relClass then keys[#keys + 1], keys[#keys + 2] = key .. "DX", key .. "DY" end
        end
        -- Compare only actual positions. Backups also include the trailing
        -- first-visit flags. S.Anchor invalidates this list on registration.
        local count = #keys
        for class in pairs(S.MAIN_TILES) do keys[#keys + 1] = "mainSet" .. class end
        S.positionKeys, S.positionCount = keys, count
        return keys, count
    end
    ns.PositionKeys = PositionKeys

    local function ApplyPositions()
        if ns.Intro and ns.Intro.DismissLayout then ns.Intro.DismissLayout() end
        ns.PlaceAnchor()
        if ns.Specs and ns.Specs.OnOption then ns.Specs.OnOption() end
        if ns.Twist then ns.Twist.Apply() end
        if ns.Reminders then ns.Reminders.Refresh() end
        if ns.MeleeRange and ns.MeleeRange.Place then ns.MeleeRange.Place() end
        if ns.unlocked then ns.SetUnlocked(true)
        elseif ns.OptionsChanged then ns.OptionsChanged() end
    end

    function ns.CanRestoreLayout()
        local backup = ns.db and ns.db.layoutBackup
        return type(backup) == "table" and type(backup.layoutV3) == "boolean"
    end

    -- AdoptMain records the first visit to a class even when no tile moved.
    -- Those bookkeeping flags alone must never create a restore point.
    function ns.IsDefaultLayout()
        local db = ns.db
        if not db or not db.layoutV3 then return false end
        if type(db.anchorDocks) == "table" and next(db.anchorDocks) then return false end
        if type(db.chipAutoDrop) == "table" and next(db.chipAutoDrop) then return false end
        local old, new = true, true   -- an earlier profile's defaults are defaults as well
        local keys, count = PositionKeys()
        for i = 1, count do
            local key = keys[i]
            old, new = old and db[key] == ns.DEFAULTS[key], new and db[key] == ns.FreshOf(key)
            if not (old or new) then return false end
        end
        return old or new
    end

    -- The port only enables automatic positioning. Keep every stored coordinate,
    -- per-group choice and scale. The backup must not share mutable dock entries.
    function ns.PortLayout()
        local db = ns.db
        if not db or db.layoutV3 or db.layoutBackup then return false end
        local backup = {}
        for _, k in ipairs(PositionKeys()) do backup[k] = db[k] end
        for _, k in ipairs({ "anchorDocks", "chipAutoDrop" }) do
            if type(db[k]) == "table" then
                local copy = {}
                for key, v in pairs(db[k]) do
                    if type(v) == "table" then
                        local entry = {}
                        for field, value in pairs(v) do entry[field] = value end
                        copy[key] = entry
                    else
                        copy[key] = v
                    end
                end
                backup[k] = copy
            end
        end
        db.layoutBackup, db.layoutV3, db.layoutNotice = backup, true, true
        return true
    end

    function ns.TryLayout()
        local db = ns.db
        if not db or not ns.Specs or Locked() or ns.IsDefaultLayout() then return false end
        local backup = { anchorDocks = db.anchorDocks, chipAutoDrop = db.chipAutoDrop }
        for _, key in ipairs(PositionKeys()) do
            backup[key] = db[key]
            db[key] = ns.FreshOf(key)
        end
        -- Detach both tables outright. No later drag should write through to the saved docks.
        db.anchorDocks, db.chipAutoDrop = nil, nil
        if not ns.CanRestoreLayout() then db.layoutBackup = backup end
        ApplyPositions()
        return true
    end

    function ns.RestoreLayout()
        if not ns.CanRestoreLayout() or not ns.Specs or Locked() then return false end
        local db, backup = ns.db, ns.db.layoutBackup
        for _, key in ipairs(PositionKeys()) do
            if type(backup[key]) == type(ns.DEFAULTS[key]) then db[key] = backup[key] end
        end
        -- Earlier 1.0 trial snapshots predate per-group placements.
        for _, a in ipairs(ns.Specs.sideAnchors or {}) do
            if backup[a.linkKey] == nil then db[a.linkKey] = ns.DEFAULTS[a.linkKey] end
        end
        if backup.consumablesWrap == nil then db.consumablesWrap = ns.DEFAULTS.consumablesWrap end
        db.anchorDocks = type(backup.anchorDocks) == "table" and backup.anchorDocks or nil
        db.chipAutoDrop = type(backup.chipAutoDrop) == "table" and backup.chipAutoDrop or nil
        db.layoutBackup, db.layoutNotice = nil, false
        ApplyPositions()
        return true
    end
end

-- A chat line of the addon: its icon, its name, the message.
local CHAT_ICON = "|TInterface\\AddOns\\HIVECombat\\Media\\Brand\\icon:14:14:0:0|t "
function ns.Print(msg)
    print(CHAT_ICON .. "|cffff6b7a" .. ns.TITLE .. "|r  " .. msg)
end
