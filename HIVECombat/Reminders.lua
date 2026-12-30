-- Reminders.lua: a shaman's warnings in a fight, in the look of the paladin's reminder (Twist.CombatHint):
-- missing Windfury Totem (solo shaman directly, or buff-gated when a co-shaman is present and your own
-- Windfury Totem dropped/expired), combined multi-shaman & group/raid out-of-range warnings (setting
-- totemHint, counting any shaman's Windfury Totem across confirmed living melees in party or raid),
-- raid-wide Windfury coverage (setting totemCoverage), and a main hand weapon without an imbue (setting
-- imbueHint). Shamans on Forever carry no second weapon, so only the main hand is asked. Nothing for any
-- other class: it registers no event at all.
--
-- What the client gives in a fight, and who has seen it so:
--   * In game on Forever (Shaman-tracker #9, build 1.60.1.70862, a level 27 shaman): GetNumTotemSlots is 8,
--     slots 1 to 3 are Fire, Earth, Water (Air as 4 inferred: no air totem yet); GetTotemInfo and
--     GetTotemTimeLeft are secret in a fight; haveTotem stays true for an emptied slot (name "", duration 0);
--     GetTotemDuration answers nil, not secret, for an empty slot, else a duration object the client's widgets
--     take; GetMultiCastTotemSpells works in a fight; C_Item.GetWeaponEnchantInfo is plain in a fight, an imbue
--     is enchantType 3; reading the player's buffs in a fight errors ("Auras cannot be accessed when secret").
--   * In game (Farseer 0.5.2, level 15): native aura containers work in the real client. Forever Totems:
--     "Totem data is hidden in combat". Farseer: a cast and its PLAYER_TOTEM_UPDATE come in no fixed order.
--   * From Blizzard's UI source (wow-ui-source 4cd0ab7, branch "forever"): GetTotemDuration has no secret
--     predicate (TotemDocumentation.lua:44), IsZero (LuaDurationObjectAPIDocumentation.lua:398) may be secret,
--     SetAlphaFromBoolean takes secrets from addons (SimpleFrameAPIDocumentation.lua:1145); an aura button may
--     not be touched by addon code while auras are secret (Blizzard_AuraContainerFrameProviders.lua:77-86;
--     every call is "forbidden"), so nothing here asks one anything.
--   * From the game's data (wowsims/forever e855db5, sim/core/spelldata/spells_auto_gen.go): the totem's buff
--     is a raid area aura, 8515 / 10609 / 10612 by rank, 30 yards, no duration of its own; the totem lasts
--     300 s. Patch notes (Sep 24, Oct 15 2026, by fan sites): shown as "Windfury Totem", raid wide, 30 yards.
--     Not yet seen in game by anyone: that the buff stands on the player's own buff bar, and how soon it goes.
-- So the slot is read whenever it can be; in a fight its duration says whether a totem stands, and a secret
-- answer goes unread to SetAlphaFromBoolean (as Yata, Timer.lua:448-458). Who stands there comes from the
-- player's own casts. Out of reach is told by the game's own layout of the buff (icons for a missing buff),
-- never by distance alone: another shaman may still cover the player.
--
-- Whatever cannot be read for certain warns of nothing: a warning that stands in every fight for a
-- client that will not tell is worse than none. Nothing here reads back the alpha, the visibility or the
-- size of a frame the engine steers from a secret.
local _, ns = ...
if ns.legacyPresent then return end -- Migration.lua owns the paused upgrade session.
local Plain = ns.Plain

local R = {}
ns.Reminders = R
function R.SetUnlocked() end
function R.Refresh() end
if ns.DEFAULTS then
    if ns.DEFAULTS.shamanShield == nil then ns.DEFAULTS.shamanShield = "auto" end
    if ns.DEFAULTS.totemRedrop == nil then ns.DEFAULTS.totemRedrop = true end
end

-- Public /hc check: fixed aggregates, no history, probes, or timer of its own.
local check = { active=false, duration="unqueried", position="unqueried", imbue="unqueried",
    missing={ n=0 }, far={ n=0 }, weapon={ n=0 }, soon={ n=0 } }
local CFG = {}
CFG.CHECK_WARNINGS = { "missing", "far", "weapon", "soon" }
CFG.WIN_W = 312   -- the longest line with its margins, in every font of the addon
CFG.SHOW_KEYS = { "missing", "far", "imbue", "soon" }
CFG.CODE_CH = { [0] = "-", [1] = "S", [2] = "L", [3] = "+" }
-- The last decisions (a warning shown or gone, with the key of what stands) and a fault, for /hc check. Kept
-- here, not on R: a release's module has no entries beyond its window's.
local st = {
    notes = { n = 1 },
    otherAt = nil, otherWas = true,
    totemName = nil, canTotem = nil, airNames = {},
    ident = "UNKNOWN", expires = nil, wfCastAt = -1e9, wfDropped = false,
    airSlot = 4, airKnown = false, procAt = -1e9, callAir = {},
    hasDuration = true, sessionBuff = nil, learnedBuffs = {}, buffSig = nil,
    shownCode = nil, shownKey = nil,
    perfBuf = { state = {}, miss = {}, gate = {}, missGate = {}, shown = {} },
    active = false, ready = false, fighting = false, fightAt = 0, run = 0,
    since = {}, loading = false, was = {}, quietOnce = false, unlocked = false, frame = nil,
}
local ui = {
    slideHost = nil, groupHost = nil, slideScalePending = false,
    slide = nil, slideFor = nil, slideSig = nil, slideCandidate = nil, rows = nil,
    slideRetryAt = 0, slideAllocated = false,
    groupSlides = {}, groupRangeCount = 0, groupRangeLive = 0, groupRangeSig = nil, groupRangeRetryAt = 0,
    holder = nil, cover = nil, coverSlots = {}, coverFor = nil, coverSig = nil,
    coverShown = false, coverStale = false, coverCount = 0, coverRows = 1, coverInRaid = false, coverCompact = false,
    coverPlacePending = false, coverSample = nil, coverRetryAt = 0,
    preview = nil, previewRun = 0,
}
local H = {}

function H.Note(what)
    local notes = st.notes
    local slot = notes[notes.n]
    if not slot then slot = {}; notes[notes.n] = slot end
    slot.at = ns.Now and ns.Now() or GetTime()
    slot.what = tostring(what):sub(1, 40)
    notes.n = notes.n % 6 + 1
end
function H.Fault(where, err)
    local text = "reminders " .. where .. ": " .. tostring(err)
    check.error = text:sub(1, 60)
    if ns.NoteError then ns.NoteError("reminders " .. where, err)
    elseif ns.Specs then ns.Specs.lastError = text end
end
function H.CheckBegin()
    check.active = true
    check.duration, check.position, check.imbue = "unqueried", "unqueried", "unqueried"
    for _, key in ipairs(CFG.CHECK_WARNINGS) do
        local warning = check[key]
        warning.n, warning.on, warning.unknown = 0, false, false
    end
end

function H.CheckWarning(key, value, gate)
    local warning = check[key]
    -- A secret alpha or the aura container's layout does not tell Lua whether
    -- the warning was visible. Mark that uncertainty without probing the frame.
    local unknown = type(value) == "table" or value == "slide" or (value == true and type(gate) == "table")
    local on = value == true and not unknown
    if on and not warning.on then warning.n = warning.n + 1 end
    warning.on, warning.unknown = on, warning.unknown or unknown
end
CFG.GRACE = 5         -- seconds into a fight before the totem is asked for: totems go down in the first GCDs
CFG.SETTLE = 1        -- a plain state must hold this long before it is shown: a recast or a swap does not flicker
CFG.PLACED = 2        -- out of reach is told no sooner than this after the totem was put down
CFG.TICK = 0.25       -- how often a fight is looked at
CFG.PROC_QUIET = 10   -- a Windfury Totem proc of the player's own: both totem warnings keep quiet this long
-- The imbue running out: told this many seconds before (an imbue lasts 60 min, Shaman-tracker #9; a minute is
-- one recast's notice with the GCD to spare). Out of a fight only when one is about to start (PrePull).
CFG.SOON = 60
CFG.IDLE_TICK = 1     -- out of a fight: how often the imbue's time is looked at

-- The plates are the notices of every class's warnings (UI.Notice; Specs.lua specHint): 24 high, the
-- word 15, its addition 12, 4 apart.
CFG.LABEL_H, CFG.SIZE, CFG.SUB_SIZE, CFG.PLATE_GAP = 24, 15, 12, 4
CFG.TEXT_DROP = (ns.UI and ns.UI.FigureDrop) and ns.UI.FigureDrop(CFG.SIZE) or -1   -- as UI.Notice's word (house font's middle)
-- A shaman's column over the main place (the same places in every spec, nothing over anything,
-- the same widths): its three warnings one row each (totem, imbue, shield), then the Windfury coverage under them. Every
-- plate and the coverage are as wide as a spec's tile (ColW, from Specs.lua S.TILE as the tiles take it), so that their
-- edges stand in one line; a longer word widens its plate. 192 where Specs.lua is not there (it loads after this file).
CFG.COL_W = 192
CFG.ROWS = 3
CFG.ROW = CFG.LABEL_H + CFG.PLATE_GAP
-- The saved place (remX/remY) is the middle of the first two rows (totem & imbue); holder spans those two rows
-- (CFG.PAIR_H = 52), while the shield warning is its own mover docked cleanly in row 3 (CFG.SHIELD_DROP = 42 below)
-- until dragged individually (shieldX/shieldY).
CFG.PAIR_H = 2 * CFG.LABEL_H + CFG.PLATE_GAP
CFG.SPAN_H = CFG.ROWS * CFG.LABEL_H + (CFG.ROWS - 1) * CFG.PLATE_GAP
CFG.SPAN_DROP = (CFG.SPAN_H - CFG.PAIR_H) / 2
CFG.SHIELD_DROP = CFG.PAIR_H / 2 + CFG.PLATE_GAP + CFG.LABEL_H / 2   -- the third row's middle under the saved place
CFG.SELF_OVER = 10    -- levels the player's own range warning stands over the group's stack
CFG.LEVEL_COVER, CFG.LEVEL_REM, CFG.LEVEL_SHIELD = 4, 8, 10          -- shield & reminders always render above Windfury coverage
CFG.MOVER_SIZE = 12   -- a mover's name: as large on screen as every other mover's (UI.MoverChrome)
CFG.MAX_TOTEMS = 4    -- Blizzard_FrameXMLBase/Constants.lua:224; Forever reports 8 slots, 1 to 4 are used
CFG.AIR = 4           -- AIR_TOTEM_SLOT

-- Windfury Totem's casts by rank (server logs: 8512, 10613, 10614) and what the
-- totem itself does (its buff 8515/10609/10612, its proc 8516/10608/10610): those are never a cast of it.
CFG.TOTEM_CASTS = { [8512] = true, [10613] = true, [10614] = true }
CFG.TOTEM_EFFECTS = { [8515] = true, [8516] = true, [10608] = true, [10609] = true, [10610] = true, [10612] = true }
CFG.TOTEM_PROCS = { [8516] = true, [10608] = true, [10610] = true }
CFG.TOTEM_BUFFS = { 8515, 10609, 10612 }   -- unconfirmed in the client; the learned ID is what counts
-- The other air totems by their first rank (Grace of Air, Grounding, Nature Resistance, Windwall, Tranquil
-- Air, Sentry, Wrath of Air): matched by name, so every rank is one. GetMultiCastTotemSpells adds the client's.
CFG.AIR_TOTEMS = { 8835, 8177, 10595, 15107, 25908, 6495, 3738 }
CFG.RECALL = 36936                                         -- Totemic Recall: the totems are gone
CFG.MOVE = 437009                                          -- Totemic Call: moves them, who they are stays
CFG.CALLS = { [66842] = 1, [66843] = 2, [66844] = 3 }      -- TOTEM_MULTI_CAST_SUMMON_SPELLS, by page
CFG.MAIN_HAND_SLOT = 16   -- INVSLOT_MAINHAND

local FALLBACK = {
    NO_WF_TOTEM = "NO WINDFURY TOTEM", WF_TOTEM_FAR = "TOTEM OUT OF RANGE",
    WF_TOTEM_REDROP = "RE-DROP TOTEM",
    NO_WATER_SHIELD = "NO WATER SHIELD", NO_SHIELD = "NO SHIELD",
    NO_IMBUE = "NO WEAPON IMBUE", IMBUE_SOON = "IMBUE ENDS SOON", COVERAGE_TITLE = "WINDFURY",
    COVER_SELF = (GetLocale and GetLocale() == "deDE") and "DU" or "YOU",
}
function H.Text(key)
    local L = ns.L
    local v = L and L[key]
    if type(v) == "string" and v ~= "" then return v end
    return FALLBACK[key]
end

-- Settings exist only after the main start initialized the saved DB.
function H.On(key)
    local db = ns.db
    return db ~= nil and db[key] ~= false and (key ~= "totemCoverage" or ns.ClassDisplaysOn(db))
end

function H.Trace(...)
    if ns.DEV and ns.Trace then ns.Trace(...) end
end

function H.Call(f, ...)
    if type(f) ~= "function" then return false end
    return pcall(f, ...)
end

---@secret-guard v accessible
---@param v any
function H.Num(v) return Plain(v) and type(v) == "number" end

function H.PlayerClass() return ns.PlayerClass and ns.PlayerClass() or nil end

-- The column's width: that of two icons with a plaque between them and the highlight's room (Specs.lua S.TILE), a little
-- wider than the card in every spec.
function H.ColW()
    local S = ns.Specs
    local T = S and S.TILE
    if not (T and type(T.ICON_W) == "number" and type(T.MID) == "number") then return CFG.COL_W end
    local side = 0
    if S.GlowRoom then
        local ok, room = pcall(S.GlowRoom, T.ICON_W, T.H)
        if ok and type(room) == "number" then side = room end
    end
    return math.max(2 * T.ICON_W + T.MID, 2 * T.ICON_W + (T.PLATE_W or T.MID) + 2 * side)
end

function H.Fighting()
    local ok, v = H.Call(_G.InCombatLockdown)
    return ok and Plain(v) and v == true
end

-- Aura protection may outlast combat. Do not even look up methods on native
-- aura frames until the client explicitly permits access.
function H.AuraMutable()
    if H.Fighting() then return false end
    local secrets = _G.C_Secrets
    local ok, secret = H.Call(secrets and secrets.ShouldAurasBeSecret)
    return ok and Plain(secret) and secret == false
end

function H.InGroup()
    if ns.InGroup then return ns.InGroup() end
    local ok, v = H.Call(_G.IsInGroup)
    return ok and Plain(v) and v == true
end

CFG.OTHER_EVERY = 1
CFG.RAID_UNITS = {}
for i = 1, 40 do CFG.RAID_UNITS[i] = "raid" .. i end
CFG.PARTY_UNITS = { "party1", "party2", "party3", "party4" }
function H.OtherShaman(now)
    if st.otherAt and now >= st.otherAt and now - st.otherAt < CFG.OTHER_EVERY then return st.otherWas end
    st.otherAt, st.otherWas = now, true
    local okC, count = H.Call(_G.GetNumGroupMembers)
    local okR, raid = H.Call(_G.IsInRaid)
    if not (okC and okR and H.Num(count) and Plain(raid) and type(raid) == "boolean") then return true end
    local units = raid and CFG.RAID_UNITS or CFG.PARTY_UNITS
    local fnClass, fnSame = _G.UnitClass, _G.UnitIsUnit
    local unsure, mine = 0, false
    for i = 1, raid and count or count - 1 do
        local unit = units[i]
        local ok, _, class
        if type(fnClass) == "function" then ok, _, class = pcall(fnClass, unit) end
        if not ok or not Plain(class) or type(class) ~= "string" then return true end
        if class == "" then return true end
        if class == "SHAMAN" then
            if not raid then return true end   -- party1 to 4 are the others
            local okS, same
            if type(fnSame) == "function" then okS, same = pcall(fnSame, unit, "player") end
            if okS and Plain(same) and type(same) == "boolean" then
                if not same then return true end
                mine = true
            else
                unsure = unsure + 1
            end
        end
    end
    -- Shamans whose token could not be told from the player's: one of them may be the player.
    st.otherWas = unsure > (mine and 0 or 1)
    return st.otherWas
end

function H.InRaid()
    local ok, raid = H.Call(_G.IsInRaid)
    return ok and Plain(raid) and raid == true
end

-- Elemental and Restoration shamans stand at range in groups/raids: their own missing Windfury buff
-- must not trigger false RE-DROP TOTEM or co-shaman NO WINDFURY TOTEM alerts while melees are covered.
function H.PlayerIsRangedSpec()
    local S = ns.Specs
    local pGen = S and S.profileGen
    if st.fighting and st.rangedCacheGen == pGen and st.rangedCache ~= nil then return st.rangedCache end
    local db = ns.db or {}
    local res = false
    -- Enhancement melee takes precedence: e.g. 11/40/0 Enhancement builds with Elemental Focus stay melee.
    if db.enhTile == "on" then
        res = false
    elseif S and type(S.Has) == "function" and (S.Has("maelstromWeapon") or S.Has("stormstrike")) then
        res = false
    elseif ns.Elemental and type(ns.Elemental.TileOn) == "function" and ns.Elemental.TileOn() == true then
        res = true
    elseif ns.Healers and type(ns.Healers.SpecOn) == "function" and ns.Healers.SpecOn("SHAMAN") == true then
        res = true
    elseif S and type(S.Has) == "function" and (S.Has("lightningMastery") or S.Has("elementalFocus")
        or S.Has("riptide") or S.Has("manaTideTotem")) then
        res = true
    else
        local okR, role = H.Call(_G.UnitGroupRolesAssigned, "player")
        if okR and Plain(role) and role == "HEALER" then res = true end
    end
    if st.fighting then st.rangedCache, st.rangedCacheGen = res, pGen end
    return res
end

function H.IsAssignedTank(unit, inRaid)
    local okR, role = H.Call(_G.UnitGroupRolesAssigned, unit)
    if okR and Plain(role) and role == "TANK" then return true end
    if inRaid and type(_G.GetPartyAssignment) == "function" then
        local okMT, mt = H.Call(_G.GetPartyAssignment, "MAINTANK", unit)
        if okMT and Plain(mt) and mt == true then return true end
    end
    return false
end

function H.FullName(unit)
    local ok, name, realm = H.Call(_G.UnitName, unit)
    if not (ok and Plain(name) and type(name) == "string" and name ~= "") then return nil, nil end
    if Plain(realm) and type(realm) == "string" and realm ~= "" then return name, name .. "-" .. realm end
    return name, name
end

-- OOC aura helper for hybrid role classification (never called in combat or while auras are secret).
function H.HasSpecAura(unit, spellID)
    if not H.AuraMutable() then return false end
    local auras = _G.C_UnitAuras
    if not (auras and type(auras.GetAuraDataBySpellName) == "function") then return false end
    local name = H.SpellName(spellID)
    if not name then return false end
    local ok, aura = H.Call(auras.GetAuraDataBySpellName, unit, name, "HELPFUL")
    return ok and Plain(aura) and aura ~= nil
end

-- Best-effort OOC classification of hybrid group/raid members ("melee" | "nonmelee" | "unknown").
-- Never guesses melee for an unconfirmed hybrid when driving active RE-DROP alarms.
function H.UnitRoleHint(unit, class, inRaid)
    local okR, role = H.Call(_G.UnitGroupRolesAssigned, unit)
    if okR and Plain(role) and type(role) == "string" then
        if role == "TANK" then return "melee" end
        if role == "HEALER" then return "nonmelee" end
    end
    if inRaid and type(_G.GetPartyAssignment) == "function" then
        local okMT, mt = H.Call(_G.GetPartyAssignment, "MAINTANK", unit)
        if okMT and Plain(mt) and mt == true then return "melee" end
        local okMA, ma = H.Call(_G.GetPartyAssignment, "MAINASSIST", unit)
        if okMA and Plain(ma) and ma == true then return "melee" end
    end
    local _, full = H.FullName(unit)
    local saved = ns.db and type(ns.db.pullRoles) == "table" and full and ns.db.pullRoles[full] or nil
    if saved == "healer" then return "nonmelee" end
    local PL = ns.PullLight
    if PL and PL.Roles and type(PL.Roles.KeyOf) == "function" and type(PL.Roles.Entry) == "function" then
        local key = PL.Roles.KeyOf(unit, full)
        local entry = key and PL.Roles.Entry(key, false) or nil
        if entry and type(entry.pts) == "table" then
            local p1, p2, p3 = entry.pts[1] or 0, entry.pts[2] or 0, entry.pts[3] or 0
            if p1 + p2 + p3 > 0 then
                if class == "PALADIN" then
                    if p1 > p2 and p1 > p3 then return "nonmelee" end
                    if p2 > p1 or p3 > p1 then return "melee" end
                elseif class == "DRUID" or class == "SHAMAN" then
                    if p2 > p1 and p2 > p3 then return "melee" end
                    if (p1 > p2 and p1 > p3) or (p3 > p1 and p3 > p2) then return "nonmelee" end
                end
            end
        end
    end
    if PL and type(PL.ResolvedRole) == "function" then
        local okP, resolved = pcall(PL.ResolvedRole, unit)
        if okP and Plain(resolved) then
            if resolved == "healer" then return "nonmelee" end
            if resolved == "dps" and class == "PALADIN" then return "melee" end
        end
    end
    if class == "PALADIN" then
        if H.HasSpecAura(unit, 25780) then return "melee" end -- Righteous Fury
    elseif class == "DRUID" then
        if H.HasSpecAura(unit, 24858) or H.HasSpecAura(unit, 33891) then return "nonmelee" end -- Moonkin / Tree
        if H.HasSpecAura(unit, 5487) or H.HasSpecAura(unit, 9634) or H.HasSpecAura(unit, 768) then return "melee" end -- Bear / Cat
    end
    return "unknown"
end

-- Returns (inCoverage, alarmKind, priority):
--   inCoverage : shown in the Windfury coverage card/strip (party or raid)
--   alarmKind  : "dps" (confirmed melee DPS), "tank" (assigned tank), or false
--   priority   : lower sorts first when capping large 40-man raids at CFG.MAX_COVER
function H.ClassifyUnit(unit, class, inRaid)
    if class == "WARRIOR" then
        return true, H.IsAssignedTank(unit, inRaid) and "tank" or "dps", 1
    end
    if class == "ROGUE" then return true, "dps", 1 end
    if class == "HUNTER" then return not inRaid, false, 4 end
    if class == "PALADIN" or class == "DRUID" or class == "SHAMAN" then
        if H.IsAssignedTank(unit, inRaid) then return true, "tank", 2 end
        local hint = H.UnitRoleHint(unit, class, inRaid)
        if hint == "nonmelee" then return false, false, 9 end
        if hint == "melee" then return true, "dps", 2 end
        return true, false, 3
    end
    return false, false, 9
end

-- Plain-only in-combat liveness/presence check for a teammate token.
-- Exists/Connected/Dead are proven plain in combat (PullLight.lua) and stay fail-closed;
-- UnitIsVisible is unmeasured in Forever combat, so only a plain false mutes the watcher
-- (never a secret, which would otherwise silence the entire raid RE-DROP alert).
function H.UnitAliveHere(unit)
    local fnEx = _G.UnitExists
    if type(fnEx) ~= "function" then return false end
    local okE, exists = pcall(fnEx, unit)
    if not (okE and Plain(exists) and exists == true) then return false end
    local passId = ui.alivePass
    local cached = passId and ui.aliveCache and ui.aliveCache[unit]
    if cached == -passId then return false end
    if cached ~= passId then
        local fnConn = _G.UnitIsConnected
        if type(fnConn) == "function" then
            local okC, conn = pcall(fnConn, unit)
            if not (okC and Plain(conn) and conn == true) then return false end
        end
        local fnDead = _G.UnitIsDeadOrGhost
        if type(fnDead) == "function" then
            local okD, dead = pcall(fnDead, unit)
            if not (okD and Plain(dead) and dead == false) then return false end
        end
    end
    local fnVis = _G.UnitIsVisible
    if type(fnVis) == "function" then
        local okV, vis = pcall(fnVis, unit)
        if okV and Plain(vis) and vis == false then return false end
    end
    return true
end

function H.SpellName(id)
    local spell = _G.C_Spell
    local fn = spell and spell.GetSpellName
    if type(fn) ~= "function" then return nil end
    if st.spellNamesApi ~= fn then st.spellNames, st.spellNamesApi = {}, fn end
    local cached = st.spellNames[id]
    if cached ~= nil then return cached or nil end
    local ok, name = pcall(fn, id)
    if ok and Plain(name) and type(name) == "string" and name ~= "" then
        st.spellNames[id] = name
        return name
    end
    return nil
end

-- The totem's name, in the client's language, from its first rank; asked again until it is there.
function H.TotemName()
    st.totemName = st.totemName or H.SpellName(8512) or H.SpellName(10614)
    return st.totemName
end

-- Whether a spell puts Windfury Totem down: a known rank, or a spell of the totem's name the player
-- knows (a rank to come), never one of the totem's own effects.
function H.TotemCast(id)
    if not H.Num(id) then return false end
    if CFG.TOTEM_CASTS[id] then return true end
    if CFG.TOTEM_EFFECTS[id] then return false end
    local name = H.TotemName()
    if not (name and H.SpellName(id) == name) then return false end
    local ok, known = H.Call(_G.IsPlayerSpell, id)
    return ok and Plain(known) and known == true
end

-- Cache capability outside combat. A missing or unreadable answer cannot ask
-- the player to cast a spell they may not have learned yet.
function H.LearnTotemCapability()
    if H.Fighting() then return end
    local allKnown = true
    for id in pairs(CFG.TOTEM_CASTS) do
        local ok, known = H.Call(_G.IsPlayerSpell, id)
        if ok and Plain(known) and known == true then st.canTotem = true; return end
        if not (ok and Plain(known) and known == false) then allKnown = false end
    end
    if allKnown then st.canTotem = false else st.canTotem = nil end
end

-- The other air totems' names, from the list above and the client's own multicast list (read out of combat).
function H.LearnAirTotems()
    for i = 1, #CFG.AIR_TOTEMS do
        local name = H.SpellName(CFG.AIR_TOTEMS[i])
        if name then st.airNames[name] = true end
    end
    local ok, a, b, c, d, e, f, g, h = H.Call(_G.GetMultiCastTotemSpells, CFG.AIR)
    if not ok then return end
    for _, id in ipairs({ a, b, c, d, e, f, g, h }) do
        if H.Num(id) and not H.TotemCast(id) then
            local name = H.SpellName(id)
            if name and name ~= H.TotemName() then st.airNames[name] = true end
        end
    end
end

function H.OtherAirTotem(id)
    if not H.Num(id) or H.TotemCast(id) then return false end
    local name = H.SpellName(id)
    return name ~= nil and st.airNames[name] == true
end

-- A standing totem's name with its rank ("Grace of Air Totem II", Shaman-tracker #9) is another air totem's.
function H.AirNamed(tname)
    for name in pairs(st.airNames) do
        if tname:sub(1, #name) == name then return true end
    end
    return false
end

function H.SetIdent(who, now)
    if who ~= st.ident then H.Trace("RMT", "ident", who, now) end
    st.ident = who
    if who == "WF" then
        st.canTotem = true
        st.wfDropped = true
    else
        st.expires = nil
        if who == "OTHER" or (who == "NONE" and not st.fighting) then st.wfDropped = false end
    end
end

-- Reads slots 1 to 4. A slot without an answer is empty; four without one are no reading.
-- true: who stands in the air slot is now known from the client itself.
function H.ReadTotems(now)
    local get = _G.GetTotemInfo
    if type(get) ~= "function" then return false end
    local fighting = H.Fighting()
    local secrets = _G.C_Secrets
    local ask = secrets and secrets.ShouldTotemSlotBeSecret
    local name = H.TotemName()
    local wf, air, answered, until_, seenSlot = false, false, 0, nil, nil
    for s = 1, CFG.MAX_TOTEMS do
        if type(ask) == "function" then
            local ok, secret = pcall(ask, s)
            if not (ok and Plain(secret) and secret == false) then return false end
        elseif fighting then
            return false
        end
        local ok, have, tname, start, duration, _, _, spellID = pcall(get, s)
        if not ok then return false end
        if not Plain(have) or not Plain(tname) or not Plain(start) or not Plain(duration) or not Plain(spellID) then return false end
        if have ~= nil or tname ~= nil then
            answered = answered + 1
            -- haveTotem says the slot can hold one, not that one stands: the duration does (Yata).
            local stands = type(duration) == "number" and duration > 0
            if stands then
                local isWf = (type(spellID) == "number" and CFG.TOTEM_CASTS[spellID])
                    or (name and type(tname) == "string" and tname:sub(1, #name) == name)
                if isWf then
                    wf = true
                    if type(start) == "number" then until_ = start + duration end
                elseif type(tname) == "string" and H.AirNamed(tname) then
                    air = true
                end
                if isWf or (type(tname) == "string" and H.AirNamed(tname)) then
                    -- Do not partially commit a read that later fails, or replace a known mapping
                    -- with a contradictory snapshot. The element's slot does not change on recast.
                    if (seenSlot and seenSlot ~= s) or (st.airKnown and st.airSlot ~= s) then return false end
                    seenSlot = s
                end
            end
        end
    end
    if answered == 0 then return false end
    if seenSlot then st.airSlot, st.airKnown = seenSlot, true end
    H.SetIdent(wf and "WF" or (air and "OTHER" or "NONE"), now)
    st.expires = wf and until_ or nil
    return true
end

-- The air slot's totem on each Call spell's page of the multicast bar (Blizzard: MultiCastActionBarFrame.lua:285,
-- Yata Timer.lua:379-384), read out of combat; a page that cannot be read is forgotten.
function H.ReadCallPages()
    if H.Fighting() then return end
    local bar = _G.C_ActionBar
    local okI, index = H.Call(bar and bar.GetMultiCastBarIndex)
    st.callAir = {}
    if not (okI and H.Num(index) and index >= 1) then return end
    local per = H.Num(_G.NUM_ACTIONBAR_BUTTONS) and _G.NUM_ACTIONBAR_BUTTONS or 12
    local base = (index - 1) * per
    for page = 1, 3 do
        local ok, kind, id = H.Call(_G.GetActionInfo, base + (page - 1) * CFG.MAX_TOTEMS + CFG.AIR)
        if ok and Plain(kind) and Plain(id) then
            if kind == nil then
                st.callAir[page] = false
            elseif kind == "spell" and H.Num(id) then
                if H.TotemCast(id) then st.callAir[page] = "WF"
                elseif H.OtherAirTotem(id) then st.callAir[page] = "OTHER" end
            end
        end
    end
end

-- Where the player stands, where the client says: x, y and the map. nil in an instance.
function H.Position()
    local ok, y, x, _, map = H.Call(_G.UnitPosition, "player")
    local readable = ok and H.Num(x) and H.Num(y) and H.Num(map)
    if readable then return { x = x, y = y, map = map } end
end

-- Only a previously readable lifetime proves expiry; unreadable slot updates prove neither
-- identity nor removal, regardless of their timing relative to the player's casts.
function H.ExpireTotem(now)
    if st.ident == "WF" and st.expires and now >= st.expires then H.SetIdent("NONE", now) end
end

-- ---------------------------------------------------------------------------------------------
-- Whether the air slot holds a totem: "empty", "filled", { secret = v } (an answer only the engine may
-- look at), or nil (not known). By GetTotemDuration where the client has it, else by what was seen.
function H.AirSlot()
    local get = _G.GetTotemDuration
    if st.hasDuration and st.airKnown and type(get) == "function" then
        local ok, d = pcall(get, st.airSlot)
        if check.active then
            check.duration = not ok and "error" or (not Plain(d) and "secret"
                or (d == nil and "nil" or (type(d) == "table" and "object" or type(d))))
        end
        local okZ, zero = false, nil
        if ok and d ~= nil and Plain(d) and type(d) == "table" and type(d.IsZero) == "function" then
            okZ, zero = pcall(d.IsZero, d)
        end
        if not ok or (d ~= nil and Plain(d) and type(d) == "table" and not okZ) then
            -- The call or its object fails: this way stays shut for the session, what was seen counts.
            st.hasDuration = false
            H.Trace("RMT", "noduration")
        elseif d == nil then
            return "empty"
        elseif okZ and not Plain(zero) then
            if check.active then check.duration = "object/secret" end
            local buf = st.perfBuf.airSecret
            if not buf then buf = {}; st.perfBuf.airSecret = buf end
            buf.secret = zero
            return buf
        elseif okZ and type(zero) == "boolean" then
            return zero and "empty" or "filled"
        end
        -- An answer of another kind: not this time.
    end
    if st.ident == "NONE" then return "empty" end
    if st.ident == "WF" or st.ident == "OTHER" then return "filled" end
    return nil
end

-- ---------------------------------------------------------------------------------------------
-- The totem's buff on the shaman. Its spell ID is learned out of combat, by the totem's name, and kept in the
-- settings where they have a place for it (ns.DEFAULTS.totemBuff), else for this session. Any additional rank
-- or Forever buff ID seen from a co-shaman out of combat is kept alongside it in st.learnedBuffs.
function H.Keep(id)
    if ns.db and ns.DEFAULTS and ns.DEFAULTS.totemBuff ~= nil then ns.db.totemBuff = id end
    st.sessionBuff = id
    st.learnedBuffs[id] = true
    st.buffSig = nil
end

function H.LearnedBuff()
    local id = st.sessionBuff
    if ns.db and ns.DEFAULTS and ns.DEFAULTS.totemBuff ~= nil then id = ns.db.totemBuff end
    if H.Num(id) and id > 0 then
        if not st.learnedBuffs[id] then
            st.learnedBuffs[id] = true
            st.buffSig = nil
        end
        return id
    end
end

function H.BuffSig()
    if st.buffSig then return st.buffSig end
    local ids = H.BuffIDs()
    local list = {}
    for k in pairs(ids) do list[#list + 1] = k end
    table.sort(list)
    st.buffSig = table.concat(list, ",")
    return st.buffSig
end

function H.LearnBuff()
    if not H.AuraMutable() then return end
    local auras = _G.C_UnitAuras
    local name = H.TotemName()
    if not name then return end
    local ok, aura = H.Call(auras and auras.GetAuraDataBySpellName, "player", name, "HELPFUL")
    if not (ok and Plain(aura) and type(aura) == "table") then return end
    local id = aura.spellId
    if not (H.Num(id) and id > 0) or H.TotemCast(id) then return end
    if H.LearnedBuff() ~= id or not st.learnedBuffs[id] then
        H.Keep(id)
        H.Trace("RMT", "buff", id)
    end
end

-- Shared always-shown host for native range AuraContainers (ui.slide and groupSlides):
-- matches ui.holder's warningScale so Buff-slide offsets stay pixel-exact when scaled > 100%,
-- while staying permanently shown so ui.holder:SetShown(false) in combat never triggers
-- Blizzard AuraContainer OnHide/OnShow event churn under Combat Lockdown.
function H.EnsureSlideHost()
    if not ui.slideHost then
        local host = CreateFrame("Frame", "HIVECombatRangeHost", UIParent)
        host:SetSize(1, 1)
        host:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        host:SetScale(H.RemScale())
        host:Show()
        ui.slideHost = host
    end
    return ui.slideHost
end

function H.EnsureGroupHost()
    local root = H.EnsureSlideHost()
    if not ui.groupHost then
        local ghost = CreateFrame("Frame", "HIVECombatGroupRangeHost", root)
        ghost:SetSize(1, 1)
        ghost:SetAllPoints(root)
        ghost:Show()
        ui.groupHost = ghost
    end
    return ui.groupHost
end

function H.PlaceSlideHost()
    if not ui.slideHost then return end
    if not H.AuraMutable() then ui.slideScalePending = true; return end
    ui.slideScalePending = false
    local scale = H.RemScale()
    ui.slideHost:SetScale(scale)
    if ui.holder then ui.holder:SetScale(scale) end
end

function H.RefreshAuraContainersOOC()
    if not H.AuraMutable() then return end
    if ui.slide and ui.slide.UpdateAllAuras then pcall(ui.slide.UpdateAllAuras, ui.slide) end
    for i = 1, ui.groupRangeCount do
        local gs = ui.groupSlides[i]
        if gs and gs.active and gs.ready and gs.container and gs.container.UpdateAllAuras then
            pcall(gs.container.UpdateAllAuras, gs.container)
        end
    end
    for i = 1, #ui.coverSlots do
        local s = ui.coverSlots[i]
        if s and s.active and s.ready and s.container and s.container.UpdateAllAuras then
            pcall(s.container.UpdateAllAuras, s.container)
        end
    end
end

function H.BuildBuffWatch()
    local id = H.LearnedBuff()
    local now = ns.Now and ns.Now() or GetTime()
    if not id or now < ui.slideRetryAt or not H.AuraMutable() or not ui.rows then return end
    local sig = H.BuffSig()
    if ui.slideFor == id and ui.slideSig == sig then H.PlaceSlideHost(); return end
    local ids = H.BuffIDs()
    if ui.slide then
        H.PlaceSlideHost()
        local ok, accepted = pcall(function()
            return ui.slide:SetAuraGroupCandidateFilters("Totem", { includeSpellIDs = ids })
        end)
        if ok and Plain(accepted) and accepted ~= false then
            ui.slideFor, ui.slideSig = id, sig
        else
            ui.slideFor, ui.slideSig = nil, nil
        end
        return
    end
    local util = _G.AnchorUtil
    local axis = util and util.FlowLayoutAxis and util.FlowLayoutAxis.Horizontal
    local flow = util and util.FlowDirection
    if not (axis and flow and flow.Right and flow.Down) then return end
    local host = H.EnsureSlideHost()
    H.PlaceSlideHost()
    local made = ui.slideCandidate
    local ok = pcall(function()
        made = made or CreateFrame("AuraContainer", nil, host, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        ui.slideCandidate = made
        if made:SetUnit("player") == false then error("aura unit refused") end
        made:SetFlowLayoutAxis(axis)
        made:SetFlowLayoutAnchorPoint("TOPLEFT")
        made:SetFlowLayoutGrowthDirection(flow.Right, flow.Down)
        -- Its far corner held one pixel into the window: empty, it begins where the window does.
        made:SetPoint("TOPRIGHT", ui.rows.window, "TOPLEFT", 1, 0)
        local hasGroup = made:HasAuraGroup("Totem")
        if Plain(hasGroup) and hasGroup == true then
            -- Registration precedes layout in AddAuraGroup. A failed native setup can leave
            -- a group without its layout; restore it before filters trigger another update.
            if made:SetAuraGroupLayout("Totem", {
                elementWidth = CFG.WIN_W + 1, elementHeight = CFG.LABEL_H, elementSpacing = -1,
            }) == false then error("aura layout refused") end
            -- An interrupted owner callback may also have skipped its parser rebuild.
            -- Public state transitions replay the complete callback before accepting setup.
            if made:SetAuraGroupEnabled("Totem", false) == false then error("aura group disable refused") end
            if made:SetAuraGroupEnabled("Totem", true) == false then error("aura group enable refused") end
            if made:SetAuraGroupCandidateFilters("Totem", { includeSpellIDs = ids }) == false then error("aura filter refused") end
        else
            -- The native batch is allocated before registration. An orphan batch has no
            -- public reattachment API: keep it hidden until reload instead of allocating again.
            if ui.slideAllocated then error("aura group not registered") end
            local added = made:AddAuraGroup("Totem", "HELPFUL", {
                maxFrameCount = 1,
                candidateFilters = { includeSpellIDs = ids },
                layout = { elementWidth = CFG.WIN_W + 1, elementHeight = CFG.LABEL_H, elementSpacing = -1 },
                initializeFrame = function(b)
                    ui.slideAllocated = true
                    b:SetSize(CFG.WIN_W + 1, CFG.LABEL_H)
                    b:SetAlpha(0)
                    b:EnableMouse(false)
                end,
            })
            if added == false then error("aura group refused") end
        end
        made:Show()
    end)
    if not ok then
        -- Reuse the candidate and back off; a transient refusal must recover
        -- without allocating an unbounded series of native frames.
        if made then pcall(function() made:Hide() end) end
        ui.slideRetryAt = now + 5
        H.Trace("RMT", "noslide")
        return
    end
    ui.slide, ui.slideCandidate = made, nil
    ui.slideRetryAt = 0
    ui.rows.slideFar:ClearAllPoints()
    ui.rows.slideFar:SetPoint("TOP", ui.slide, "TOPLEFT", CFG.WIN_W / 2, 0)
    if ui.rows.slideMiss then
        ui.rows.slideMiss:ClearAllPoints()
        ui.rows.slideMiss:SetPoint("TOP", ui.slide, "TOPLEFT", CFG.WIN_W / 2, 0)
    end
    ui.slideFor, ui.slideSig = id, sig
end


-- ---------------------------------------------------------------------------------------------
-- The main hand: true (imbued), false (a weapon without), nil (no weapon, or not to be read).
-- A fishing pole is no weapon to imbue (as ShamanForever's canImbue, ShamanForever_Imbue.lua:96-103); where its
-- class cannot be read the main hand slot holds a weapon, which is all it can hold.
function H.MainHandWeapon()
    local ok, id = H.Call(_G.GetInventoryItemID, "player", CFG.MAIN_HAND_SLOT)
    if not (ok and Plain(id)) then return nil end
    if not (type(id) == "number" and id > 0) then return false end
    local item = _G.C_Item
    local okI, _, _, _, _, _, class, subclass = H.Call(item and item.GetItemInfoInstant, id)
    if okI and H.Num(class) and H.Num(subclass) then return class == 2 and subclass ~= 20 end
    return true
end

function H.MainHandImbued()
    if check.active then check.imbue = "no" end
    local slot = Enum and Enum.WeaponSlot and Enum.WeaponSlot.MainHand
    local imbue = Enum and Enum.ItemEnchantType and Enum.ItemEnchantType.Imbue
    local item = _G.C_Item
    if slot and imbue and item and type(item.GetWeaponEnchantInfo) == "function" then
        local ok, list = pcall(item.GetWeaponEnchantInfo, slot)
        if not (ok and Plain(list) and type(list) == "table") then return nil end
        for i = 1, #list do
            local e = list[i]
            if not (Plain(e) and type(e) == "table") then return nil end
            if not (Plain(e.hasEnchant) and Plain(e.enchantType)) then return nil end
            if e.hasEnchant == true and e.enchantType == imbue then
                if check.active then check.imbue = "yes" end
                -- Its time left in ms (Shaman-tracker #9), where it is a plain number; else none to tell.
                local left = e.timeLeft
                return true, (H.Num(left) and left > 0) and left / 1000 or nil
            end
        end
        if check.active then check.imbue = "yes" end
        return false
    end
    -- The older call cannot tell an imbue from a stone: only "nothing on it" is an answer.
    local ok, has = H.Call(_G.GetWeaponEnchantInfo)
    if ok and Plain(has) and has == false then
        if check.active then check.imbue = "yes" end
        return false
    end
    return nil
end

-- ---------------------------------------------------------------------------------------------
-- The display: plates in the warning's look where a paladin's tile would stand (tx, ty). Fixed places:
-- the totem's two warnings share the top one, the far one behind a gate that is open only while the air
-- slot holds a totem (the engine multiplies the two alphas), the imbue below. A plate's alpha may be
-- steered by a secret and is never moved by what it shows.
-- Notices keep a steady word, a short coloured line and an icon.
-- Missing (NO WINDFURY TOTEM, NO WEAPON IMBUE, NO SHIELD): ember; a situation (the totem out of reach, the imbue
-- running out): amber (§7). Dark red on ember was hardly readable.
-- The tokens (UI.lua loads before this file; the literals only where it is missing until a restart, Specs.lua S.INK).
do
    local TOK_C, TOK_S = ns.UI and ns.UI.COLOR, ns.UI and ns.UI.SIGNAL
    CFG.EMBER = TOK_S and TOK_S.miss.line or { 0.941, 0.176, 0.294 }
    CFG.WARN_INK = TOK_C and TOK_C.ink or { 0.055, 0.067, 0.086 }
    CFG.WARN_TEXT = TOK_S and TOK_S.miss.text or { 1.000, 0.561, 0.600 }
    CFG.DIM = TOK_C and TOK_C.dim or { 0.580, 0.616, 0.675 }
end
CFG.AMBER_WORDS = { WF_TOTEM_FAR = true, WF_TOTEM_REDROP = true, IMBUE_SOON = true }
function H.WordTone(word) return CFG.AMBER_WORDS[word] and "amber" or "miss" end

function H.Solid(parent, layer, color)
    if ns.UI and ns.UI.Fill then return ns.UI.Fill(parent, layer, color, 1) end
    local t = parent:CreateTexture(nil, layer)
    t:SetColorTexture(color[1], color[2], color[3], 1)
    return t
end

-- A member Windfury does not reach: framed dark-recessed desaturated class icon with an ember
-- rim and crisp corner alert badge (zero secret reads: Blizzard's native AuraContainer button
-- paints the full-colour class icon with an emerald active rim directly on top while covered).
-- (the signet of 24): the key line outside, a line of one in its signal inside it, the class icon 2 in.
-- Missing: the ember line and the icon drained and darkened (0.56, opaque); covered: the game's button lays the
-- "läuft" line, the class icon in full colour and the foot of 2 over it.
CFG.MISS_RING = 1
CFG.COVER_OK = { 0.227, 0.816, 0.471 }   -- UI.SIGNAL.run.line
CFG.MISS_LINE = { 0.941, 0.176, 0.294 }  -- UI.SIGNAL.miss.line
CFG.DIM = 0.56                           -- UI.SIGNET.DIM, S.TILE.WAIT_SHADE
function H.MissDot(dot, class)
    local key = dot:CreateTexture(nil, "ARTWORK", nil, 0)
    key:SetAllPoints()
    key:SetColorTexture(0, 0, 0, 1)
    local ring = dot:CreateTexture(nil, "ARTWORK", nil, 1)
    ring:SetPoint("TOPLEFT", 1, -1)
    ring:SetPoint("BOTTOMRIGHT", -1, 1)
    ring:SetColorTexture(CFG.MISS_LINE[1], CFG.MISS_LINE[2], CFG.MISS_LINE[3], 1)
    local core = dot:CreateTexture(nil, "ARTWORK", nil, 2)
    core:SetPoint("TOPLEFT", 2, -2)
    core:SetPoint("BOTTOMRIGHT", -2, 2)
    core:SetColorTexture(CFG.WARN_INK[1], CFG.WARN_INK[2], CFG.WARN_INK[3], 1)
    local icon = dot:CreateTexture(nil, "ARTWORK", nil, 3)
    icon:SetPoint("TOPLEFT", 2, -2)
    icon:SetPoint("BOTTOMRIGHT", -2, 2)
    icon:SetTexCoord(0.15, 0.85, 0.15, 0.85)
    if icon.SetDesaturated then pcall(icon.SetDesaturated, icon, true) end
    icon:SetVertexColor(CFG.DIM, CFG.DIM, CFG.DIM)
    icon:SetAlpha(1)
    local path = class and ns.UI and ns.UI.ClassIconPath and ns.UI.ClassIconPath(class) or nil
    if path then icon:SetTexture(path) else icon:Hide() end
    if ns.UI and ns.UI.Unsnap then ns.UI.Unsnap(key); ns.UI.Unsnap(ring); ns.UI.Unsnap(core); ns.UI.Unsnap(icon) end
    dot.missIcon, dot.missRing, dot.missKey = icon, ring, key
    return ring, core
end

function H.ReminderSpellTex(spellID)
    if ns.UI and ns.UI.SpellTexture then return ns.UI.SpellTexture(spellID) end
    if type(spellID) ~= "number" or not (C_Spell and C_Spell.GetSpellTexture) then return nil end
    local ok, tex = pcall(C_Spell.GetSpellTexture, spellID)
    return (ok and tex ~= nil and Plain(tex)) and tex or nil
end

-- A plate: a frame of the caller's template (DisableUntrustedLayoutScriptsTemplate where it hangs on the game's
-- container) holding a notice (UI.Notice) as its face; its tone from its word (WordTone).
function H.Plate(parent, row, word, template, anchor, spellID, opaque)
    local plate = CreateFrame("Frame", nil, parent, template)
    plate:SetHeight(CFG.LABEL_H)
    plate:SetPoint("TOP", anchor or ui.holder, "TOP", 0, -(row - 1) * (CFG.LABEL_H + CFG.PLATE_GAP))
    local tex = H.ReminderSpellTex(spellID)
    local UI = ns.UI
    if UI and UI.Notice then
        local face = UI.Notice(plate, opaque and { pop = false, opaque = true } or nil)
        face:SetAllPoints(plate)
        face:SetNotice("", nil, H.WordTone(word), tex)
        plate.face, plate.text, plate.sub = face, face.text, face.sub
        if tex then plate.iconBox, plate.icon = face.iconBox, face.icon end
        plate.word, plate.iconExtra, plate.hpTone = word, tex and (UI.NOTICE.PAD_ICON - UI.NOTICE.PAD) or 0, face.hpTone
        -- The entrance follows soft motion. The colour and edge stay steady.
        if not opaque then face:SetScript("OnShow", function(self) UI.Arrive(self) end) end
        plate:Hide()
        return plate
    end
    -- UI.lua missing until the game restarts: a plain look, steady.
    local face = CreateFrame("Frame", nil, plate, template)
    face:SetAllPoints(plate)
    H.Solid(face, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
    local inner = H.Solid(face, "BORDER", CFG.WARN_INK)
    inner:SetPoint("TOPLEFT", 1, -1)
    inner:SetPoint("BOTTOMRIGHT", -1, 1)
    local edge = H.Solid(face, "ARTWORK", CFG.EMBER)
    edge:SetPoint("TOPLEFT", 1, -1)
    edge:SetPoint("BOTTOMLEFT", 1, 1)
    edge:SetWidth(3)
    local text = face:CreateFontString(nil, "OVERLAY")
    if ns.SetFont then ns.SetFont(text, CFG.SIZE, "") else text:SetFontObject(GameFontNormalLarge) end
    text:SetPoint("LEFT", face, "LEFT", 11, CFG.TEXT_DROP)
    text:SetTextColor(CFG.WARN_TEXT[1], CFG.WARN_TEXT[2], CFG.WARN_TEXT[3])
    local sub = face:CreateFontString(nil, "OVERLAY")
    if ns.SetFont then ns.SetFont(sub, CFG.SUB_SIZE, "") else sub:SetFontObject(GameFontNormalLarge) end
    sub:SetPoint("LEFT", text, "RIGHT", 7, 0)
    sub:SetTextColor(CFG.DIM[1], CFG.DIM[2], CFG.DIM[3])
    sub:SetText("")
    plate.face, plate.text, plate.sub, plate.word, plate.iconExtra = face, text, sub, word, 0
    plate:Hide()
    return plate
end

-- A plate's word (a key of Text) and the tone it takes: ember for missing, amber for a situation.
function H.SetWord(plate, word, text)
    plate.text:SetText(text or H.Text(word))
    local tone = H.WordTone(word)
    if plate.hpTone == tone or not (plate.face and plate.face.SetSignal) then return end
    plate.face:SetSignal(tone)
    plate.hpTone = tone
end

-- Reserve the widest automatic card before the roster fills. The main tile
-- and the column have independent scales, so compare their edges on screen.
function H.RemRoom()
    local width, edge = H.ColW(), 112 * ns.GlobalScale()
    local S = ns.Specs
    if not (S and S.SideRoom and ns.LayoutAuto("mainSHAMANX", "mainSHAMANY")) then return width, edge end
    local reach = S.SideRoom()
    if ns.AbilityCard and ns.AbilityCard.ReadyToStand and ns.AbilityCard.ReadyToStand("SHAMAN") and ns.AbilityCard.Size then
        local acW = ns.AbilityCard.Size("SHAMAN")
        if type(acW) == "number" then
            reach = math.max(reach, acW / 2 + (S.GlowRoom and S.GlowRoom(S.CARD.FIELD) or 0) + 8)
        end
    end
    -- All three movers share this scale. Moving the card on its own must
    -- not resize it mid-drop or change the positions of the other two.
    if H.On("totemCoverage") then
        local full = math.max(width, H.CoverWidth(nil, CFG.COVER_COLS_CARD, false),
            H.CoverWidth(nil, CFG.COVER_COLS_COMPACT, true))
        -- Keep the original warning centre where today's card already fits.
        edge = edge - (full - width) / 2 * ns.WarningScale()
        width = full
    end
    return width, math.max(edge, reach * ns.TwistScale())
end

-- The column's three rows, in the frames' units: the saved place's middle of the first two, and the holder's middle.
function H.RemAt()
    local db = ns.db or {}
    local x, y = db.remX or 0, db.remY or -135
    if ns.LayoutAuto("remX", "remY", "shamanReminders")
        and not (H.IsDefaultPos("coverX", "coverY") and ns.LayoutDocked("wfCoverage"))
        and not (H.IsDefaultPos("shieldX", "shieldY") and ns.LayoutDocked("shamanShield")) then
        local width, edge = H.RemRoom()
        local scale = H.FitRemScale(ns.WarningScale(), width, edge)
        y = math.max(y, math.ceil(-207 / scale + 122))
        -- Small warning sizes still have to clear the main row. A cast
        -- banner is sized independently and may extend below the centre.
        local opener = ns.Specs and ns.Specs.anchors and ns.Specs.anchors.pullOpener
        if opener and ns.LayoutAuto("pullOpenerX", "pullOpenerY", opener.key) and opener.enabled() then
            local k = ns.Specs.AnchorScale(opener)
            local _, oy = ns.Specs.AnchorPlace(opener)
            if (y + CFG.PAIR_H / 2) * scale > (oy - opener.h / 2) * k - 4 then
                edge = math.max(edge, opener.w / 2 * k + 16)
            end
        end
        local screen = UIParent:GetWidth()
        if H.Num(screen) and screen >= 480 then
            x = math.max(x, math.ceil((4 - screen / 2) / scale + width / 2))
        end
        x = math.min(x, math.floor(-width / 2 - edge / scale))
    end
    return ns.TwistUnits(x), ns.TwistUnits(y)
end

function H.FitRemScale(scale, column, edge)
    local width = UIParent and UIParent:GetWidth()
    if H.Num(width) and width >= 480 then
        local avail = width / 2 - 4 - edge
        scale = math.min(scale, math.max(0.5, avail / (column + 1)))
    end
    -- Leave vertical headroom above the automatic column when upper left widgets compete for space.
    if (ns.db.pullStyle == "list" and ns.db.pullLight ~= "off" and ns.LayoutAuto("pullLightX", "pullLightY", "pullLight"))
        or (ns.db.consumables and not ns.WarningsOnly() and ns.LayoutAuto("consumablesX", "consumablesY", "consumables")) then
        scale = math.min(scale, (207 - 14) / (80 + 4 + 24))
    end
    return scale
end

function H.RemScale()
    local scale = (ns.WarningScale and ns.WarningScale()) or (ns.TwistScale and ns.TwistScale()) or 1
    if not ns.LayoutAuto("remX", "remY", "shamanReminders") then return scale end
    return H.FitRemScale(scale, H.RemRoom())
end

function ns.ShamanColumnWidth()
    if not ns.LayoutAuto("remX", "remY", "shamanReminders") then return end
    local width, edge = H.RemRoom()
    return width * H.FitRemScale(ns.WarningScale(), width, edge)
end

function ns.ShamanColumnTop()
    if not H.IsDefaultPos("remX", "remY") then return end
    local _, y = H.RemAt()
    return (y + CFG.PAIR_H / 2) * H.RemScale()
end

function H.Place()
    local x, y = H.RemAt()
    if ui.slideHost and not H.AuraMutable() then
        ui.slideScalePending = true
    else
        ui.holder:SetScale(H.RemScale())
        H.PlaceSlideHost()
    end
    ui.holder:ClearAllPoints()
    ui.holder:SetPoint("CENTER", UIParent, "CENTER", x, y)
end

function H.IsDefaultPos(xk, yk)
    local db, d = ns.db or {}, ns.DEFAULTS or {}
    local x, y = db[xk], db[yk]
    return not (H.Num(x) and H.Num(y) and not (x == d[xk] and y == d[yk]))
end

local function PlaceReminders()
    H.Place()
    H.PlaceShield()
    H.ShieldSamplePlace()
    H.PlaceCoverFollow()
end

local function PinReminders(key)
    -- A magnet pins its own target. Pinning a follower must not unfit
    -- the entire column and change the spacing between its rows.
    if key == "wfCoverage" and H.IsDefaultPos("coverX", "coverY") then
        local x, y = H.CoverAt()
        ns.SetOption("coverX", x * ns.TWIST_BASE)
        ns.SetOption("coverY", y * ns.TWIST_BASE)
    elseif key == "shamanShield" and H.IsDefaultPos("shieldX", "shieldY") then
        local x, y = H.ShieldAt()
        ns.SetOption("shieldX", x * ns.TWIST_BASE)
        ns.SetOption("shieldY", y * ns.TWIST_BASE)
    elseif key == "shamanReminders" and ns.LayoutAuto("remX", "remY", key) then
        local x, y = H.RemAt()
        local scale = H.RemScale()
        ns.SetOption("remX", ns.TwistSaved(x * scale, ns.WarningScale()))
        ns.SetOption("remY", ns.TwistSaved(y * scale, ns.WarningScale()))
        PlaceReminders()
    end
end
function H.Build()
    if ui.holder then return end
    local holder = CreateFrame("Frame", "HIVECombatReminders", UIParent)
    ui.holder = holder
    holder:SetFrameStrata("MEDIUM")
    holder:SetFrameLevel(CFG.LEVEL_REM)
    holder:SetSize(H.ColW(), CFG.PAIR_H)
    holder:SetMovable(true)
    holder:SetClampedToScreen(true)
    holder:RegisterForDrag("LeftButton")
    local draggingHolder = false
    local function SaveRemScreen(sx, sy, skipPropagate)
        local sc = ns.WarningScale()
        if not (type(sc) == "number" and sc > 0) then sc = 1 end
        if ns.db then
            ns.SetOption("remX", ns.TwistSaved(sx, sc))
            ns.SetOption("remY", ns.TwistSaved(sy, sc))
        end
        PlaceReminders()
        if not skipPropagate and ns.UI and ns.UI.Unlock and ns.UI.Unlock.PropagateDocks then
            pcall(ns.UI.Unlock.PropagateDocks, "shamanReminders")
        end
        if ns.UI and ns.UI.LayMoverTabs then pcall(ns.UI.LayMoverTabs) end
    end
    if ns.UI and ns.UI.Unlock and ns.UI.Unlock.Register then
        ns.UI.Unlock.Register({
            key = "shamanReminders",
            pinTarget = PinReminders,
            label = (ns.L and ns.L.REMINDERS_ANCHOR) or "Shaman Warnings",
            frame = holder, mover = holder,
            scaleKey = "warningScale",
            getScale = H.RemScale,
            getScreenPos = function()
                local rx, ry = H.RemAt()
                local sc = H.RemScale()
                return math.floor(rx * sc + 0.5), math.floor(ry * sc + 0.5)
            end,
            setScreenPos = SaveRemScreen,
            resetPos = function()
                ns.SetOption("remX", ns.FreshOf("remX"))
                ns.SetOption("remY", ns.FreshOf("remY"))
                ns.SetOption("warningScale", ns.FreshOf("warningScale"))
                if ns.Reminders and ns.Reminders.Refresh then pcall(ns.Reminders.Refresh) end
            end,
            -- Untouched followers track Shaman reminders automatically; never let dragging Shaman reminders
            -- magnetically dock back onto its own still-default shield or coverage movers.
            ignoreTarget = function(otherKey)
                return (otherKey == "shamanShield" and H.IsDefaultPos("shieldX", "shieldY"))
                    or (otherKey == "wfCoverage" and H.IsDefaultPos("coverX", "coverY"))
            end,
        })
    end
    holder:SetScript("OnMouseDown", function()
        if st.unlocked and ns.UI and ns.UI.Unlock then ns.UI.Unlock.Select("shamanReminders") end
    end)
    holder:SetScript("OnDragStart", function(self)
        if not (st.unlocked and not H.Fighting()) then return end
        draggingHolder = true
        if self.StartMoving then self:StartMoving() end
        if ns.UI and ns.UI.Unlock then ns.UI.Unlock.BeginDrag("shamanReminders") end
    end)
    holder:SetScript("OnHide", function(self)
        local was = draggingHolder
        draggingHolder = false
        if was and ns.UI and ns.UI.Unlock then ns.UI.Unlock.EndDrag(true) end
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
        if was and not H.Fighting() then
            H.Place()
            if H.PlaceShield then H.PlaceShield() end
            if H.ShieldSamplePlace then H.ShieldSamplePlace() end
            if H.PlaceCoverFollow then H.PlaceCoverFollow() end
        end
    end)
    holder:SetScript("OnDragStop", function(self)
        local was = draggingHolder
        draggingHolder = false
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
        if not was or not st.unlocked or H.Fighting() then
            if ns.UI and ns.UI.Unlock then ns.UI.Unlock.EndDrag(true) end
            return
        end
        local sx, sy
        if ns.UI and ns.UI.Unlock then sx, sy = ns.UI.Unlock.EndDrag(false) end
        if type(sx) == "number" and type(sy) == "number" and Plain(sx) and Plain(sy) then
            SaveRemScreen(sx, sy)
            if ns.UI and ns.UI.Unlock then ns.UI.Unlock.RefreshToolbar() end
            return
        end
        local scale = self:GetScale() or 1
        local cx, cy = self:GetCenter()
        local ux, uy = UIParent:GetCenter()
        if Plain(scale) and Plain(cx) and Plain(cy) and Plain(ux) and Plain(uy)
            and type(scale) == "number" and scale > 0 and type(cx) == "number" and type(ux) == "number" and ns.db then
            SaveRemScreen(cx * scale - ux, cy * scale - uy)
        else
            PlaceReminders()
        end
        if ns.UI and ns.UI.Unlock then ns.UI.Unlock.RefreshToolbar() end
    end)
    holder:EnableMouse(false)
    local gate = CreateFrame("Frame", nil, holder)
    gate:SetAllPoints(holder)
    -- The window the player buff's range warning shows through (BuildBuffWatch), in the top place, over the
    -- group's: with the player and a teammate out of reach it is the player who is told.
    local window = CreateFrame("Frame", nil, gate)
    window:SetFrameLevel(gate:GetFrameLevel() + CFG.SELF_OVER)
    window:SetSize(CFG.WIN_W, CFG.LABEL_H)
    window:SetPoint("TOP", holder, "TOP", 0, 0)
    window:SetClipsChildren(true)
    window:Hide()
    -- Combined multi-shaman & group/raid melee range watchers (one opaque clip-window per confirmed melee,
    -- stacked at the exact same pixel rect under gate so any shaman's Windfury hides that unit's plate).
    local groupRange = CreateFrame("Frame", nil, gate)
    groupRange:SetAllPoints(holder)
    groupRange.slots = ui.groupSlides
    groupRange:SetAlpha(0)
    groupRange:Show()
    -- Buff-gated NO WINDFURY TOTEM for 2+ shamans when the player's own WF totem expired/died:
    -- reuses ui.slide (HELPFUL, any shaman's WF) behind its own inverse IsZero gate.
    local missGate = CreateFrame("Frame", nil, holder)
    missGate:SetAllPoints(holder)
    local missWindow = CreateFrame("Frame", nil, missGate)
    missWindow:SetSize(CFG.WIN_W, CFG.LABEL_H)
    missWindow:SetPoint("TOP", holder, "TOP", 0, 0)
    missWindow:SetClipsChildren(true)
    missWindow:Hide()
    local rows = {
        missing = H.Plate(holder, 1, "NO_WF_TOTEM", nil, nil, 8512),
        gate = gate,
        far = H.Plate(gate, 1, "WF_TOTEM_FAR", nil, nil, 8512),
        window = window,
        slideFar = H.Plate(window, 1, "WF_TOTEM_FAR", "DisableUntrustedLayoutScriptsTemplate", nil, 8512, true),
        groupRange = groupRange,
        missGate = missGate,
        missWindow = missWindow,
        slideMiss = H.Plate(missWindow, 1, "NO_WF_TOTEM", "DisableUntrustedLayoutScriptsTemplate", nil, 8512, true),
        imbue = H.Plate(holder, 2, "NO_IMBUE", nil, nil, 8232),
        soon = H.Plate(holder, 2, "IMBUE_SOON", nil, nil, 8232),   -- the same place: an imbue that runs out is no missing one
    }
    ui.rows = rows
    holder.rows = rows
    holder.plates = { rows.missing, rows.slideMiss, rows.far, rows.slideFar, rows.imbue, rows.soon }
    holder:Hide()
end

-- Alpha by a value as it is: plain true or false, or a secret the engine alone reads.
function H.Steer(frame, value, ifTrue, ifFalse)
    if type(frame.SetAlphaFromBoolean) == "function" and pcall(frame.SetAlphaFromBoolean, frame, value, ifTrue, ifFalse) then
        return true
    end
    if not Plain(value) then return false end
    frame:SetAlpha(value and ifTrue or ifFalse)
    return true
end

-- How wide a plate's text stands. On a plate that hangs on the game's container the client keeps that secret
-- in a fight (SimpleFontStringAPIDocumentation.lua: SecretWhenAnchoringSecret; it raised a Lua error for a shaman
-- once), and these plates come up in a fight first: the same text is then measured on a line of the addon's own,
-- of the same font and size, that hangs on nothing of the game's. nil: not to be read there either.
function H.TextWidth(fs, size)
    local w = fs:GetStringWidth()
    if H.Num(w) then return w end
    local text = fs:GetText()
    if not (Plain(text) and type(text) == "string" and ns.SetFont) then return nil end
    local ruler = ui.ruler
    if not ruler then
        local host = CreateFrame("Frame", nil, UIParent)
        host:SetSize(1, 1)
        host:SetPoint("CENTER")
        host:SetAlpha(0)
        ruler = host:CreateFontString(nil, "OVERLAY")
        ruler:SetPoint("LEFT")
        ui.ruler = ruler
    end
    ns.SetFont(ruler, size, "")
    ruler:SetText(text)
    w = ruler:GetStringWidth()
    return H.Num(w) and w or nil
end

-- A plate as wide as its text, or as it was where that cannot be read.
-- Keep the whole word on the solid ground before the fade.
CFG.PAD, CFG.SUB_GAP, CFG.PAD_R = 11, 7, 12
function H.Fit(plate, maxW)
    local w = H.TextWidth(plate.text, CFG.SIZE)
    local sw = plate.sub and H.TextWidth(plate.sub, CFG.SUB_SIZE) or 0
    if sw > 0 then sw = sw + CFG.SUB_GAP end
    local minW = H.ColW()
    if w then plate.fitW = math.max(minW, math.ceil(CFG.PAD + (plate.iconExtra or 0) + w + sw + CFG.PAD_R))
    elseif not rawget(plate, "fitW") then plate.fitW = minW end
    if maxW then plate.fitW = math.min(plate.fitW, maxW) end
    plate:SetWidth(plate.fitW)
end

-- ---------------------------------------------------------------------------------------------
-- Shaman shield warning (shamanShield: "auto" / "water" / "lightning" / "off", default "auto").
-- Native inverted HELPFUL|PLAYER AuraContainer on its own UIScale-matched holder (follows row 3
-- of Shaman reminders until dragged independently via shieldX/shieldY): built and moved out of
-- combat only (AuraMutable); in combat only alpha & addon-frame clip refresh change.
-- ---------------------------------------------------------------------------------------------
local shield = {
    waterIDs = { [408510] = true },
    lightningIDs = { [324] = true, [325] = true, [905] = true, [945] = true, [8134] = true, [10431] = true, [10432] = true },
    knowsWater = nil, knowsLightning = nil,
    holder = nil, window = nil, container = nil, plate = nil, sample = nil,
    builtFor = nil, filterDirty = false, learnedId = nil,
    retryAt = 0, allocated = false, placePending = false, shown = false,
}

-- Learn any extra Forever shield buff ID by localized spell name out of combat so custom ranks
-- or modified buff IDs never leave NO SHIELD stuck on while the buff is actually active.
function H.LearnShieldBuff()
    if not H.AuraMutable() then return end
    local auras = _G.C_UnitAuras
    if not (auras and type(auras.GetAuraDataBySpellName) == "function") then return end
    for _, spec in ipairs({ { 324, shield.lightningIDs }, { 408510, shield.waterIDs } }) do
        local name = H.SpellName(spec[1])
        if name then
            local ok, aura = H.Call(auras.GetAuraDataBySpellName, "player", name, "HELPFUL")
            local id = ok and Plain(aura) and type(aura) == "table" and aura.spellId or nil
            if H.Num(id) and id > 0 and not spec[2][id] then
                spec[2][id] = true
                shield.filterDirty = true
                shield.learnedId = id
                H.Trace("RMT", "shieldBuff", id)
            end
        end
    end
end

function H.LearnShieldCapability()
    if H.Fighting() then return end
    local S = ns.Specs
    local water = (S and S.Has and S.Has("waterShield") == true) or (S and S.Knows and S.Knows("waterShield") == true)
    if not water then
        local ok, known = H.Call(_G.IsPlayerSpell, 408510)
        if ok and Plain(known) and known == true then water = true
        elseif ok and Plain(known) and known == false then water = false
        else water = nil end
    end
    shield.knowsWater = water
    local light = S and S.Knows and S.Knows("lightningShield") == true
    if not light then
        local allFalse = true
        for id in pairs(shield.lightningIDs) do
            local ok, known = H.Call(_G.IsPlayerSpell, id)
            if ok and Plain(known) and known == true then light = true; break end
            if not (ok and Plain(known) and known == false) then allFalse = false end
        end
        if not light then light = allFalse and false or nil end
    end
    shield.knowsLightning = light
end

function H.ChosenShield()
    local mode = ns.db and ns.db.shamanShield or "auto"
    if mode == "off" then return nil end
    if mode == "water" then return "water" end
    if mode == "lightning" then return "lightning" end
    if shield.knowsWater == true then return "water" end
    if shield.knowsLightning == true then return "lightning" end
    return nil
end

-- Where the shield warning stands, in frame units: placed by the player (shieldX/shieldY), or row 3 under Shaman reminders.
function H.ShieldAt()
    local db, d = ns.db or {}, ns.DEFAULTS or {}
    local x, y = db.shieldX, db.shieldY
    if H.Num(x) and H.Num(y) and not (x == d.shieldX and y == d.shieldY) then return ns.TwistUnits(x), ns.TwistUnits(y) end
    local rx, ry = H.RemAt()
    return rx, ry - CFG.SHIELD_DROP
end

-- Refresh ClipsChildren on our own addon wrapper after layout/show (a clip
-- set before the frame has its screen rect can clip to zero and hide NO SHIELD even when missing).
function H.RefreshShieldClip()
    if shield.window and type(shield.window.SetClipsChildren) == "function" then
        pcall(shield.window.SetClipsChildren, shield.window, false)
        pcall(shield.window.SetClipsChildren, shield.window, true)
    end
end

function H.PlaceShield()
    if not shield.holder then return end
    if not H.AuraMutable() then shield.placePending = true; return end
    shield.placePending = false
    shield.holder:SetFrameLevel(CFG.LEVEL_SHIELD)
    shield.holder:SetScale(H.RemScale())
    shield.holder:ClearAllPoints()
    local x, y = H.ShieldAt()
    shield.holder:SetPoint("CENTER", UIParent, "CENTER", x, y)
    H.RefreshShieldClip()
end

function H.BuildShieldWatch()
    local kind = H.ChosenShield()
    local now = ns.Now and ns.Now() or GetTime()
    if not kind or (shield.builtFor == kind and not shield.filterDirty) or now < shield.retryAt or not H.AuraMutable() then return end
    local ids = kind == "water" and shield.waterIDs or shield.lightningIDs
    local wordKey = kind == "water" and "NO_WATER_SHIELD" or "NO_SHIELD"
    local iconID = kind == "water" and 408510 or 324
    if shield.container then
        local ok, accepted = pcall(function()
            return shield.container:SetAuraGroupCandidateFilters("ShamanShield", { includeSpellIDs = ids })
        end)
        if ok and Plain(accepted) and accepted ~= false then
            shield.builtFor = kind
            shield.filterDirty = false
            shield.plate.word = wordKey
            shield.plate.text:SetText(H.Text(wordKey))
            if shield.plate.icon then
                local tex = H.ReminderSpellTex(iconID)
                if tex then shield.plate.icon:SetTexture(tex) end
            end
            H.Fit(shield.plate, CFG.WIN_W)
            H.RefreshShieldClip()
        end
        return
    end
    local util = _G.AnchorUtil
    local axis = util and util.FlowLayoutAxis and util.FlowLayoutAxis.Horizontal
    local flow = util and util.FlowDirection
    if not (axis and flow and flow.Right and flow.Down) then return end
    local h, win, c, plate = shield.holder, shield.window, shield.candidate, shield.plate
    local ok = pcall(function()
        if not h then
            h = CreateFrame("Frame", "HIVECombatShieldReminder", UIParent)
            h:SetFrameStrata("MEDIUM")
            h:SetFrameLevel(CFG.LEVEL_SHIELD)
            h:SetSize(CFG.WIN_W, CFG.LABEL_H)
            h:EnableMouse(false)
            h:SetAlpha(0)
            h:Show()
            shield.holder = h
        end
        if not win then
            win = CreateFrame("Frame", nil, h)
            win:SetSize(CFG.WIN_W, CFG.LABEL_H)
            win:SetAllPoints(h)
            win:SetClipsChildren(true)
            win:Show()
            shield.window = win
        end
        c = c or CreateFrame("AuraContainer", nil, win, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        shield.candidate = c
        if c:SetUnit("player") == false then error("shield unit refused") end
        c:SetFlowLayoutAxis(axis)
        c:SetFlowLayoutAnchorPoint("TOPLEFT")
        c:SetFlowLayoutGrowthDirection(flow.Right, flow.Down)
        c:SetSize(1, CFG.LABEL_H)
        c:SetPoint("TOPRIGHT", win, "TOPLEFT", 1, 0)
        local hasGroup = c.HasAuraGroup and c:HasAuraGroup("ShamanShield")
        if Plain(hasGroup) and hasGroup == true then
            if c.SetAuraGroupLayout and c:SetAuraGroupLayout("ShamanShield", {
                elementWidth = CFG.WIN_W + 1, elementHeight = CFG.LABEL_H, elementSpacing = -1,
            }) == false then error("shield layout refused") end
            if c.SetAuraGroupEnabled then
                if c:SetAuraGroupEnabled("ShamanShield", false) == false then error("shield disable refused") end
                if c:SetAuraGroupEnabled("ShamanShield", true) == false then error("shield enable refused") end
            end
            if c.SetAuraGroupCandidateFilters and c:SetAuraGroupCandidateFilters("ShamanShield", { includeSpellIDs = ids }) == false then
                error("shield filter refused")
            end
        else
            if shield.allocated then error("shield group not registered") end
            local added = c:AddAuraGroup("ShamanShield", "HELPFUL|PLAYER", {
                maxFrameCount = 1,
                candidateFilters = { includeSpellIDs = ids },
                layout = { elementWidth = CFG.WIN_W + 1, elementHeight = CFG.LABEL_H, elementSpacing = -1 },
                initializeFrame = function(b)
                    shield.allocated = true
                    b:SetSize(CFG.WIN_W + 1, CFG.LABEL_H)
                    b:SetAlpha(0)
                    b:EnableMouse(false)
                end,
            })
            if added == false then error("shield group refused") end
        end
        c:Show()
        if not plate then
            plate = H.Plate(win, 1, wordKey, "DisableUntrustedLayoutScriptsTemplate", win, iconID)
            shield.plate = plate
        end
        plate.word = wordKey
        plate.text:SetText(H.Text(wordKey))
        if plate.icon then
            local tex = H.ReminderSpellTex(iconID)
            if tex then plate.icon:SetTexture(tex) end
        end
        H.Fit(plate, CFG.WIN_W)
        plate:ClearAllPoints()
        plate:SetPoint("TOP", c, "TOPLEFT", CFG.WIN_W / 2, 0)
        plate:Show()
        h.plate, h.window, h.container = plate, win, c
    end)
    if not ok then
        if c then pcall(function() c:Hide() end) end
        shield.retryAt = now + 5
        H.Trace("RMT", "noshield")
        return
    end
    shield.container, shield.candidate = c, nil
    shield.retryAt = 0
    shield.builtFor = kind
    shield.filterDirty = false
    H.PlaceShield()
end

function H.UpdateShield(fightingNow, deadNow, loadingNow)
    if not shield.holder then return end
    local kind = H.ChosenShield()
    local warnOn = not (ns.db and ns.db.combatWarnings == false)
    local inInst = (not fightingNow) and (ns.Specs and ns.Specs.InGroupInstance and ns.Specs.InGroupInstance() == true) or false
    local on = warnOn and (fightingNow or inInst) and not loadingNow and not st.unlocked and not deadNow
        and kind ~= nil and shield.builtFor == kind
    if on ~= shield.shown then
        if on then H.RefreshShieldClip() end
        shield.holder:SetAlpha(on and 1 or 0)
        shield.shown = on
    end
end

-- state: per plate nil (hidden), true (shown), or { secret = v, on = alpha if true, off = alpha if false };
-- gate / missGate: true, or a secret as the air slot's IsZero.
function H.RefreshWindowClip(win)
    if win and type(win.SetClipsChildren) == "function" then
        pcall(win.SetClipsChildren, win, false)
        pcall(win.SetClipsChildren, win, true)
    end
end

-- who: "SELF" or "MELEE", whom the totem does not reach. TOTEM OUT OF RANGE already says the rest.
function H.ApplyFarWord(plate, who)
    local redrop = H.On("totemRedrop")
    H.SetWord(plate, redrop and "WF_TOTEM_REDROP" or "WF_TOTEM_FAR")
    if plate.sub then
        plate.sub:SetText(H.Text((redrop and "WF_FAR_" or "WF_WHO_") .. who))
    end
    H.Fit(plate, CFG.WIN_W)
end

function H.UpdateGroupRangeAlpha(groupOn)
    local rows = ui.rows
    if not (rows and rows.groupRange) then ui.groupRangeLive = 0; return end
    if not groupOn or ui.coverStale or ui.groupRangeCount == 0 then
        if rows.groupRange._alpha ~= 0 then
            rows.groupRange._alpha = 0
            rows.groupRange:SetAlpha(0)
        end
        ui.groupRangeLive = 0
        return
    end
    if rows.groupRange._alpha ~= 1 then
        rows.groupRange._alpha = 1
        rows.groupRange:SetAlpha(1)
    end
    local live = 0
    for i = 1, ui.groupRangeCount do
        local gs = ui.groupSlides[i]
        if gs and gs.wrap then
            local alive = gs.active and gs.ready and gs.unit and H.UnitAliveHere(gs.unit) or false
            if alive then live = live + 1 end
            local a = alive and 1 or 0
            if gs._alpha ~= a then
                gs._alpha = a
                gs.wrap:SetAlpha(a)
                if a == 1 and gs.window then H.RefreshWindowClip(gs.window) end
            end
        end
    end
    ui.groupRangeLive = live
end

function H.Show(state, sameLayout)
    local rows = ui.rows
    if sameLayout and ui.holder then
        local gate, missGate = state.gate, state.missGate
        local okGate, okMissGate = true, true
        if type(gate) == "table" then
            okGate = H.Steer(rows.gate, gate.secret, gate.on, gate.off)
        else
            H.Steer(rows.gate, true, 1, 0)
        end
        if rows.missGate then
            if type(missGate) == "table" then
                okMissGate = H.Steer(rows.missGate, missGate.secret, missGate.on, missGate.off)
            else
                H.Steer(rows.missGate, true, 1, 0)
            end
        end
        if okGate and okMissGate then
            local slideOn = state.far == "slide"
            local fallback = false
            for i = 1, 4 do
                local key = CFG.SHOW_KEYS[i]
                local s = state[key]
                if key == "far" and slideOn then s = nil end
                if type(s) == "table" then
                    if not H.Steer(rows[key], s.secret, s.on, s.off) then
                        fallback = true
                        break
                    end
                end
            end
            if not fallback then
                H.UpdateGroupRangeAlpha(state.groupFar == "slide")
                return
            end
        else
            if not okGate then state.far, state.groupFar = nil, nil end
            if not okMissGate then state.missSlide = nil end
        end
    end
    H.Build()
    H.Place()
    rows = ui.rows
    local gate = state.gate
    if type(gate) == "table" then
        if not H.Steer(rows.gate, gate.secret, gate.on, gate.off) then state.far, state.groupFar = nil, nil end
    else
        H.Steer(rows.gate, true, 1, 0)
    end
    local missGate = state.missGate
    if rows.missGate then
        if type(missGate) == "table" then
            if not H.Steer(rows.missGate, missGate.secret, missGate.on, missGate.off) then state.missSlide = nil end
        else
            H.Steer(rows.missGate, true, 1, 0)
        end
    end
    -- Player buff range warning (ui.slide) and 2+ shaman buff-gated NO WINDFURY TOTEM (sharing ui.slide).
    local slideOn = state.far == "slide"
    local missSlideOn = state.missSlide == "slide" and rows.missWindow ~= nil and rows.slideMiss ~= nil
    local groupOn = state.groupFar == "slide" and rows.groupRange ~= nil and ui.groupRangeCount > 0 and not ui.coverStale
    local wasHolder = ui.holder:IsShown()
    local wasSlide = rows.window:IsShown()
    local wasMissSlide = rows.missWindow and rows.missWindow:IsShown() or false
    local wasGroup = (rows.groupRange and rows.groupRange.GetAlpha and rows.groupRange:GetAlpha() or 0) > 0
    -- rows.window anchors ui.slide, so keep it shown whenever either slideFar or slideMiss uses ui.slide.
    rows.window:SetShown(slideOn or missSlideOn)
    rows.slideFar:SetShown(slideOn)
    if slideOn then
        H.ApplyFarWord(rows.slideFar, "SELF")
        H.Steer(rows.slideFar, true, 1, 0)
    end
    if rows.missWindow and rows.slideMiss then
        rows.missWindow:SetShown(missSlideOn)
        rows.slideMiss:SetShown(missSlideOn)
        if missSlideOn then
            H.SetWord(rows.slideMiss, "NO_WF_TOTEM")
            H.Fit(rows.slideMiss, CFG.WIN_W)
            H.Steer(rows.slideMiss, true, 1, 0)
        end
    end
    local any = slideOn or missSlideOn or groupOn
    local slideW = slideOn and rawget(rows.slideFar, "fitW") or nil
    local widest = type(slideW) == "number" and slideW or 0
    if missSlideOn and rows.slideMiss then
        local mw = rawget(rows.slideMiss, "fitW")
        if type(mw) == "number" and mw > widest then widest = mw end
    end
    if groupOn then
        for i = 1, ui.groupRangeCount do
            local gs = ui.groupSlides[i]
            if gs and gs.active and gs.ready and gs.plate then
                H.ApplyFarWord(gs.plate, "MELEE")
                H.Steer(gs.plate, true, 1, 0)
                local gw = rawget(gs.plate, "fitW")
                if type(gw) == "number" and gw > widest then widest = gw end
            end
        end
    end
    H.UpdateGroupRangeAlpha(groupOn)
    local shown, nShown = st.perfBuf.shown, 0
    for i = 1, 4 do
        local key = CFG.SHOW_KEYS[i]
        local plate = rows[key]
        local s = state[key]
        if key == "far" and slideOn then s = nil end
        local on = s ~= nil
        if on then
            H.SetWord(plate, plate.word)
            H.Fit(plate)
            if type(s) == "table" then on = H.Steer(plate, s.secret, s.on, s.off) else H.Steer(plate, true, 1, 0) end
        end
        plate:SetShown(on)
        if on then
            nShown = nShown + 1
            shown[nShown] = plate
            if type(plate.fitW) == "number" and plate.fitW > widest then widest = plate.fitW end
        end
        any = any or on
    end
    -- One column, one width (§7): every warning standing as wide as the widest (the window's never wider
    -- than the window). Stacked group range plates share the exact same width so they align pixel-for-pixel.
    if widest > 0 then
        local winW = math.min(widest, CFG.WIN_W)
        for i = 1, nShown do shown[i]:SetWidth(widest) end
        if slideOn then rows.slideFar:SetWidth(winW) end
        if missSlideOn and rows.slideMiss then rows.slideMiss:SetWidth(winW) end
        if groupOn then
            for i = 1, ui.groupRangeCount do
                local gs = ui.groupSlides[i]
                if gs and gs.active and gs.ready and gs.plate then gs.plate:SetWidth(winW) end
            end
        end
    end
    for i = nShown, 1, -1 do shown[i] = nil end
    ui.holder:SetShown(any)
    -- Refresh SetClipsChildren AFTER ui.holder is shown so each clip window already has a valid screen rect
    -- (also covers holder hidden -> shown transitions where child IsShown stayed true).
    if any then
        if slideOn and (not wasHolder or not wasSlide) then H.RefreshWindowClip(rows.window) end
        if missSlideOn and rows.missWindow and (not wasHolder or not wasMissSlide) then H.RefreshWindowClip(rows.missWindow) end
        if groupOn and (not wasHolder or not wasGroup) then
            for i = 1, ui.groupRangeCount do
                local gs = ui.groupSlides[i]
                if gs and gs.active and gs.ready and gs.window then H.RefreshWindowClip(gs.window) end
            end
        end
    end
end

-- ---------------------------------------------------------------------------------------------
function H.Held(key, on, now, need)
    if not on then
        st.since[key] = nil
        return false
    end
    st.since[key] = st.since[key] or now
    return now - st.since[key] >= need
end

-- Out of a fight the imbue's end is told only as one is about to start: an enemy targeted that lives, and
-- not in a resting place (a town, an inn). Standing in a city with a minute left tells nothing.
function H.PrePull()
    local okR, resting = H.Call(_G.IsResting)
    if okR and Plain(resting) and resting == true then return false end
    local okE, enemy = H.Call(_G.UnitCanAttack, "player", "target")
    local okD, dead = H.Call(_G.UnitIsDead, "target")
    return okE and Plain(enemy) and enemy == true and okD and Plain(dead) and dead == false
end

-- What stands now, plate by plate (Show). Plain states settle first; a secret goes straight to the engine.
function H.State(now, deadNow)
    local state = st.perfBuf.state
    state.missing, state.far, state.groupFar, state.missSlide = nil, nil, nil, nil
    state.imbue, state.soon, state.gate, state.missGate, state._slot = nil, nil, nil, nil, nil
    if st.unlocked or st.loading or (ns.db and ns.db.combatWarnings == false) then return state end
    -- The imbue: missing in a fight or OOC in dungeons & raids; running out in a fight, in instances, or just before a pull.
    local bare, soon = false, false
    local imbueOn, soonOn = H.On("imbueHint"), H.On("imbueSoon")
    local inInst = (not st.fighting) and (ns.Specs and ns.Specs.InGroupInstance and ns.Specs.InGroupInstance() == true)
        and not ns.Specs.PlayerDead() or false
    if (imbueOn or soonOn) and (st.fighting or inInst or soonOn) and H.MainHandWeapon() == true then
        local imbued, left = H.MainHandImbued()
        bare = (st.fighting or inInst) and imbueOn and imbued == false
        soon = soonOn and imbued == true and left ~= nil and left <= CFG.SOON and (st.fighting or inInst or H.PrePull())
    end
    if H.Held("bare", bare, now, CFG.SETTLE) then state.imbue = true end
    if H.Held("soon", soon, now, CFG.SETTLE) then state.soon = true end
    if not st.fighting then return state end
    H.ExpireTotem(now)
    local isDead = deadNow
    if isDead == nil then
        local okD, dead = H.Call(_G.UnitIsDeadOrGhost, "player")
        isDead = okD and Plain(dead) and dead == true
    end
    local totemBase = st.canTotem == true and H.On("totemHint") and H.InGroup()
        and now - st.fightAt >= CFG.GRACE and not isDead
    local procQuiet = now - st.procAt < CFG.PROC_QUIET
    local totemOn = totemBase and not procQuiet
    local slot = totemBase and H.AirSlot() or nil
    state._slot = slot
    local secret = type(slot) == "table"
    local otherShaman = totemBase and H.OtherShaman(now) or false
    local ranged = H.PlayerIsRangedSpec()
    local slideReady = ui.slide ~= nil and ui.slideFor ~= nil and H.LearnedBuff() == ui.slideFor
    -- Missing:
    --   * Solo shaman: empty slot or another air totem warns directly.
    --   * 2+ shamans: stay silent unless the player was the one running Windfury (st.wfDropped) and did
    --     not swap to Grace of Air / Recall — and even then gate behind ui.slide (HELPFUL) so another
    --     shaman's Windfury Totem keeps it silent! (Skipped for ranged Ele/Resto self-check.)
    local missOn = totemOn and not otherShaman
    local missing = missOn and (st.ident == "OTHER" or slot == "empty")
    if H.Held("missing", missing, now, CFG.SETTLE) then
        state.missing = true
    elseif missOn and secret and st.ident ~= "OTHER" then
        local mb = st.perfBuf.miss
        mb.secret, mb.on, mb.off = slot.secret, 1, 0
        state.missing = mb
    end
    local coMissOn = totemOn and otherShaman and st.wfDropped and not ranged and slideReady and st.ident ~= "OTHER"
    local coMissing = coMissOn and slot == "empty"
    if H.Held("coMissing", coMissing, now, CFG.SETTLE) then
        state.missSlide = "slide"
    elseif coMissOn and secret and st.ident == "WF" then
        state.missSlide = "slide"
        local mg = st.perfBuf.missGate
        mg.secret, mg.on, mg.off = slot.secret, 1, 0
        state.missGate = mg
    end
    -- Out of reach (RE-DROP TOTEM): while the player's own Windfury Totem stands, watch both self (if melee
    -- and not proc-quiet) AND confirmed living melee teammates in party or raid via HELPFUL AuraContainers.
    -- Any shaman's Windfury Totem hides a covered unit's plate; warning appears only if someone truly lacks WF.
    local farBase = totemBase and st.ident == "WF" and now - st.wfCastAt >= CFG.PLACED and slot ~= "empty"
    if farBase then
        if not procQuiet and not ranged and slideReady then
            state.far = "slide"
        end
        if not ui.coverStale and ui.groupRangeCount > 0 then
            state.groupFar = "slide"
        end
        if secret and (state.far ~= nil or state.groupFar ~= nil) then
            local gb = st.perfBuf.gate
            gb.secret, gb.on, gb.off = slot.secret, 0, 1
            state.gate = gb
        end
    end
    return state
end

-- ---------------------------------------------------------------------------------------------
-- Sounds are emitted only for plain, verified warning transitions. Native
-- Removed triggers cannot express our group/death/recast gates and stay unused.
function H.SoundSetting(key)
    local db = ns.db
    local v = db and db[key]
    if type(v) == "string" and v ~= "none" and v ~= "" then return v end
end

function H.BuffIDs()
    local ids = {}
    for i = 1, #CFG.TOTEM_BUFFS do ids[CFG.TOTEM_BUFFS[i]] = true end
    local id = H.LearnedBuff()
    if id then ids[id] = true end
    for extra in pairs(st.learnedBuffs) do ids[extra] = true end
    return ids
end

-- Native per-melee-teammate inverted range watcher (OOC only). Stacked at the exact same pixel rect
-- inside rows.groupRange so any living confirmed melee lacking Windfury from ALL shamans shows one
-- crisp RE-DROP TOTEM banner without reading any secret values.
function H.BindGroupSlide(gs, unit, sig)
    local util = _G.AnchorUtil
    local axis = util and util.FlowLayoutAxis and util.FlowLayoutAxis.Horizontal
    local flow = util and util.FlowDirection
    if not (axis and flow and flow.Right and flow.Down) then error("no layout constants") end
    local ids = H.BuffIDs()
    local host = H.EnsureGroupHost()
    H.PlaceSlideHost()
    local c = gs.container or gs.candidate
    if not c then
        c = CreateFrame("AuraContainer", nil, host, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        gs.candidate = c
    end
    if gs.boundUnit ~= unit then
        if c:SetUnit(unit) == false then error("group range unit refused") end
        gs.boundUnit = unit
    end
    if not gs.layoutSet then
        c:SetFlowLayoutAxis(axis)
        c:SetFlowLayoutAnchorPoint("TOPLEFT")
        c:SetFlowLayoutGrowthDirection(flow.Right, flow.Down)
        c:SetPoint("TOPRIGHT", gs.window, "TOPLEFT", 1, 0)
        gs.layoutSet = true
    end
    local hasGroup = c.HasAuraGroup and c:HasAuraGroup("TotemGroup")
    if Plain(hasGroup) and hasGroup == true then
        if not gs.ready then
            if c.SetAuraGroupLayout and c:SetAuraGroupLayout("TotemGroup", {
                elementWidth = CFG.WIN_W + 1, elementHeight = CFG.LABEL_H, elementSpacing = -1,
            }) == false then error("group range layout refused") end
            if c.SetAuraGroupEnabled then
                if c:SetAuraGroupEnabled("TotemGroup", false) == false then error("group range disable refused") end
                if c:SetAuraGroupEnabled("TotemGroup", true) == false then error("group range enable refused") end
            end
        end
        if gs.filtersSig ~= sig or not gs.ready then
            if c.SetAuraGroupCandidateFilters and c:SetAuraGroupCandidateFilters("TotemGroup", { includeSpellIDs = ids }) == false then
                error("group range filter refused")
            end
            gs.filtersSig = sig
        end
    else
        if gs.allocated then error("group range group not registered") end
        local added = c:AddAuraGroup("TotemGroup", "HELPFUL", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = CFG.WIN_W + 1, elementHeight = CFG.LABEL_H, elementSpacing = -1 },
            initializeFrame = function(b)
                gs.allocated = true
                b:SetSize(CFG.WIN_W + 1, CFG.LABEL_H)
                b:SetAlpha(0)
                b:EnableMouse(false)
            end,
        })
        if added == false then error("group range group refused") end
        gs.filtersSig = sig
    end
    if c.SetEnabled and not gs.enabled then
        if c:SetEnabled(true) == false then error("group range enable refused") end
        gs.enabled = true
    elseif c.SetAuraGroupEnabled and not gs.enabled then
        if c:SetAuraGroupEnabled("TotemGroup", true) == false then error("group range group enable refused") end
        gs.enabled = true
    end
    c:Show()
    gs.container, gs.candidate = c, nil
    gs.plate:ClearAllPoints()
    gs.plate:SetPoint("TOP", c, "TOPLEFT", CFG.WIN_W / 2, 0)
    gs.window:Show()
    gs.plate:Show()
    gs.unit, gs.ready, gs.active, gs.retryAt = unit, true, true, nil
end

function H.EnsureGroupSlide(idx)
    local gs = ui.groupSlides[idx]
    if gs then return gs end
    local wrap = CreateFrame("Frame", nil, ui.rows.groupRange)
    wrap:SetSize(CFG.WIN_W, CFG.LABEL_H)
    wrap:SetPoint("TOP", ui.holder, "TOP", 0, 0)
    wrap:SetAlpha(0)
    wrap:Show()
    local win = CreateFrame("Frame", nil, wrap)
    win:SetSize(CFG.WIN_W, CFG.LABEL_H)
    win:SetAllPoints(wrap)
    win:SetClipsChildren(true)
    win:Hide()
    local plate = H.Plate(win, 1, "WF_TOTEM_FAR", "DisableUntrustedLayoutScriptsTemplate", win, 8512, true)
    gs = { wrap = wrap, window = win, plate = plate, active = false, ready = false }
    ui.groupSlides[idx] = gs
    return gs
end

function H.LayoutGroupRange(alarmUnits)
    if not H.AuraMutable() then return end
    local id = H.LearnedBuff()
    if not id or not alarmUnits or #alarmUnits == 0 then
        ui.groupRangeCount = 0
        for _, gs in ipairs(ui.groupSlides) do
            gs.active = false
            gs.unit = nil
            gs.wrap:SetAlpha(0)
            gs._alpha = 0
            gs.window:Hide()
            gs.plate:Hide()
            if gs.container then
                if gs.container.SetEnabled then pcall(gs.container.SetEnabled, gs.container, false)
                elseif gs.container.SetAuraGroupEnabled then pcall(gs.container.SetAuraGroupEnabled, gs.container, "TotemGroup", false) end
                gs.enabled = false
                pcall(gs.container.Hide, gs.container)
            end
        end
        return
    end
    if not ui.rows then H.Build() end
    local sig = H.BuffSig()
    local now = ns.Now and ns.Now() or GetTime()
    local activeCount = 0
    ui.groupRangeRetryAt = 0
    for i = 1, math.min(#alarmUnits, CFG.MAX_COVER) do
        local unit = alarmUnits[i]
        local gs = H.EnsureGroupSlide(i)
        if not gs.ready or gs.boundUnit ~= unit or gs.filtersSig ~= sig or not gs.enabled then
            if not gs.retryAt or now >= gs.retryAt then
                local ok = pcall(H.BindGroupSlide, gs, unit, sig)
                if not ok then
                    gs.ready, gs.active = false, false
                    gs.wrap:SetAlpha(0)
                    gs._alpha = 0
                    gs.window:Hide()
                    gs.plate:Hide()
                    if gs.container then pcall(gs.container.Hide, gs.container) end
                    gs.retryAt = now + CFG.COVER_RETRY
                end
            end
        else
            gs.unit, gs.active = unit, true
            gs.window:Show()
            gs.plate:Show()
        end
        if gs.ready and gs.active then
            activeCount = i
        elseif gs.retryAt then
            ui.groupRangeRetryAt = ui.groupRangeRetryAt == 0 and gs.retryAt or math.min(ui.groupRangeRetryAt, gs.retryAt)
        end
    end
    for i = #alarmUnits + 1, #ui.groupSlides do
        local gs = ui.groupSlides[i]
        gs.active, gs.unit = false, nil
        gs.wrap:SetAlpha(0)
        gs._alpha = 0
        gs.window:Hide()
        gs.plate:Hide()
        if gs.container then
            if gs.container.SetEnabled then pcall(gs.container.SetEnabled, gs.container, false)
            elseif gs.container.SetAuraGroupEnabled then pcall(gs.container.SetAuraGroupEnabled, gs.container, "TotemGroup", false) end
            gs.enabled = false
            pcall(gs.container.Hide, gs.container)
        end
    end
    ui.groupRangeCount = activeCount
    ui.groupRangeSig = sig
end

-- Plays the sound for warnings that came up in this update: plain ones only, each once as it appears.
function H.Sounds(state)
    local nm, nf, ni, ns_ = state.missing == true, state.far == true, state.imbue == true, state.soon == true
    if not st.quietOnce then
        local totemKey, imbueKey = H.SoundSetting("sndTotem"), H.SoundSetting("sndImbue")
        local totem = (nm and not st.was.missing) or (nf and not st.was.far)
        if totem and totemKey then ns.PlaySoundKey(totemKey) end
        if ((ni and not st.was.imbue) or (ns_ and not st.was.soon)) and imbueKey then ns.PlaySoundKey(imbueKey) end
    end
    st.quietOnce = false
    st.was.missing, st.was.far, st.was.imbue, st.was.soon = nm, nf, ni, ns_
end


-- ---------------------------------------------------------------------------------------------
-- Who in the group the totem reaches (setting totemCoverage): a dot per member who fights in melee, lit in
-- the member's class colour while the game itself finds the Windfury buff on that member, dark while it does
-- not. As ShamanPower's party dots (ShamanPower_PartyRange.lua:505-590, measured there with
-- Stoneskin on party1: shows, and goes blank out of range, in combat and in instances): per member token one
-- aura container of the game's own, whose slot's button draws the lit dot over the addon's dark one. Nothing
-- of it is read. Built and laid out out of combat only; in a fight only the addon's own frame's alpha changes
-- (ShamanPower: containers may not be shown or hidden in a fight). Any shaman's Windfury counts: the member
-- has it. Casters are left out: Windfury does nothing for them, and a dark dot would only move the totem.
CFG.MELEE = { WARRIOR = true, ROGUE = true, PALADIN = true, SHAMAN = true, DRUID = true, HUNTER = true }
-- The card, as wide as the warnings over it (ColW) and readable: a header row of 14 with the Windfury Totem's icon
-- and the title in the warnings' size, the members' class icons (20) under it from y -19, each member's name under
-- its icon in a label's size (Specs.lua S.TILE.LABEL_SIZE 12). A name of five letters is about as wide as a stride,
-- so no two meet.
-- The anatomy of a notice (key, ink 0.94, the rule's hairline, an edge of 3 in Windfury's own
-- colour), the title 13 beside the icon 16 in its 18 box, the members as signets of 24 (stride 38), their names 12
-- under them inside the card, 64 high.
CFG.DOT, CFG.DOT_GAP, CFG.COVER_H = 24, 14, 64
CFG.COVER_STRIDE = CFG.DOT + CFG.DOT_GAP
CFG.COVER_X0, CFG.COVER_Y0 = 14, -26       -- the first member's signet, from the card's top left
CFG.COVER_TITLE, CFG.COVER_NAME = 13, 12
-- Compact style: slim icon-only strip (no header, no names) sized tightly to active slots.
CFG.CDOT, CFG.CDOT_GAP, CFG.CCOVER_H = 20, 4, 28
CFG.CCOVER_STRIDE = CFG.CDOT + CFG.CDOT_GAP
CFG.CCOVER_X0, CFG.CCOVER_Y0, CFG.CCOVER_PAD_R = 7, -4, 5
-- Where the card stands unless it was placed: under the column's three rows with a tile's gap (Specs.lua S.TILE.GAP),
-- in the frames' units from the saved place of the warnings (CFG.PAIR_H / 2 + a row + the gap + half the card).
CFG.COVER_GAP = 4
CFG.COVER_DROP = CFG.SPAN_H - CFG.PAIR_H / 2 + CFG.COVER_GAP + CFG.COVER_H / 2
CFG.AIR_EDGE = { 0.549, 0.859, 1.000 }   -- Windfury's identity
CFG.COVER_RETRY = 5
CFG.COVER_UNITS = { "player", "party1", "party2", "party3", "party4" }
CFG.MAX_COVER = 20
CFG.COVER_COLS_CARD, CFG.COVER_COLS_COMPACT = 5, 8
CFG.COVER_ROW_H, CFG.CCOVER_ROW_H = 42, 24
CFG.SAMPLE_MEMBERS = { { "SHAMAN", true }, { "WARRIOR", true }, { "PALADIN", false } }

function H.CoverCompact() return ns.db and ns.db.coverStyle == "compact" end
function H.CoverSelfOn() return not (ns.db and ns.db.totemCoverSelf == false) end
function H.CoverCustomPos()
    local db, d = ns.db or {}, ns.DEFAULTS or {}
    local x, y = db.coverX, db.coverY
    return H.Num(x) and H.Num(y) and not (x == d.coverX and y == d.coverY)
end
-- Compact style explicitly chosen, OR multi-row raid at the default dock (keeps the bottom at
-- y -195 >= -207 above the player frame / CDM zone and width <= 200 px clear of the main tile).
function H.CoverEffectiveCompact(inRaid, count, customPos)
    if H.CoverCompact() then return true end
    local moved = customPos ~= nil and customPos or H.CoverCustomPos()
    if inRaid and not moved and (count or 0) > CFG.COVER_COLS_CARD then return true end
    return false
end
function H.CoverHeight(rows, compact)
    local r = (type(rows) == "number" and rows > 1) and rows or 1
    local isCompact = compact ~= nil and compact or H.CoverCompact()
    if isCompact then return CFG.CCOVER_H + (r - 1) * CFG.CCOVER_ROW_H end
    return CFG.COVER_H + (r - 1) * CFG.COVER_ROW_H
end

-- Where the coverage stands, in the frames' units: placed by the player, or under the warnings' column.
-- The shipped place (Core.lua DEFAULTS) is no place of the player's: there the card follows the column (the
-- rows 24 high and 4 apart and the card 64 high; compact & multi-row raid cards dock their top at the exact same gap).
function H.CoverAt(rows, compact)
    local db, d = ns.db or {}, ns.DEFAULTS or {}
    local x, y = db.coverX, db.coverY
    if H.Num(x) and H.Num(y) and not (x == d.coverX and y == d.coverY) then return ns.TwistUnits(x), ns.TwistUnits(y) end
    local rx, ry = H.RemAt()
    local drop = CFG.SPAN_H - CFG.PAIR_H / 2 + CFG.COVER_GAP + H.CoverHeight(rows, compact) / 2
    return rx, ry - drop
end

-- Tight dynamic width fitting the actual active slots (plus header width in Card style) instead of stretching
-- an empty 192 px box when only 1-2 slots are active.
function H.CoverWidth(frame, count, compact)
    local n = (type(count) == "number" and count > 0) and count or 3
    local isCompact = compact ~= nil and compact or H.CoverCompact()
    if isCompact then
        return CFG.CCOVER_X0 + (n - 1) * CFG.CCOVER_STRIDE + CFG.CDOT + CFG.CCOVER_PAD_R
    end
    local slotsW = 2 * CFG.COVER_X0 + (n - 1) * CFG.COVER_STRIDE + CFG.DOT
    local title = type(frame) == "table" and rawget(frame, "title") or nil
    local tw = type(title) == "table" and title.GetStringWidth and title:GetStringWidth()
    local headExtra = (type(frame) == "table" and rawget(frame, "headIcon")) and 43 or 21
    local titleW = (Plain(tw) and type(tw) == "number" and tw > 0) and (math.ceil(tw) + headExtra) or 96
    local w = math.max(slotsW, titleW)
    if w % 2 == 1 then w = w + 1 end
    return w
end

function H.StyleCoverHeader(frame, rows, compact)
    local isCompact = compact ~= nil and compact or H.CoverCompact()
    local title = type(frame) == "table" and rawget(frame, "title") or nil
    local headIcon = type(frame) == "table" and rawget(frame, "headIcon") or nil
    if title then title:SetShown(not isCompact) end
    if headIcon then headIcon:SetShown(not isCompact) end
    local height = H.CoverHeight(rows, isCompact)
    frame:SetHeight(height)
    return height
end

function H.StyleCoverSample(frame)
    local compact, selfOn = H.CoverCompact(), H.CoverSelfOn()
    local dotSize = compact and CFG.CDOT or CFG.DOT
    local x0 = compact and CFG.CCOVER_X0 or CFG.COVER_X0
    local y0 = compact and CFG.CCOVER_Y0 or CFG.COVER_Y0
    local stride = compact and CFG.CCOVER_STRIDE or CFG.COVER_STRIDE
    if frame.title then frame.title:SetText(H.Text("COVERAGE_TITLE")) end
    local height = H.StyleCoverHeader(frame)
    for i, dot in ipairs(frame.dots or {}) do
        dot:SetSize(dotSize, dotSize)
        dot:ClearAllPoints()
        dot:SetPoint("TOPLEFT", frame, "TOPLEFT", x0 + (i - 1) * stride, y0)
        if dot.name then
            dot.name:SetText((i == 1 and selfOn) and H.Text("COVER_SELF") or tostring(i))
            dot.name:SetShown(not compact)
        end
    end
    local width = H.CoverWidth(frame, #(frame.dots or {}))
    frame:SetWidth(width)
    return width, height
end

-- The real coverage holds the game's aura containers: it is moved only while auras may be touched
-- (whether moving their parent alone is allowed while they are secret is not measured). Until then the
-- new place waits (Tick retries it).
function H.CoverPlace()
    if not H.AuraMutable() then ui.coverPlacePending = true; return end
    ui.coverPlacePending = false
    local x, y = H.CoverAt(ui.coverRows, ui.coverCompact)
    ui.cover:SetScale(H.RemScale())
    ui.cover:ClearAllPoints()
    ui.cover:SetPoint("CENTER", UIParent, "CENTER", x, y)
end

-- The coverage's look without its members: crisp obsidian card, 1 px black frame, Windfury icon + title.
function H.CoverFace(frame)
    local UI = ns.UI
    if UI and UI.Slab then
        UI.Slab(frame, { alpha = UI.INK_ALPHA.hud, rule = true })
    else
        H.Solid(frame, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
        local fill = H.Solid(frame, "BACKGROUND", CFG.WARN_INK)
        fill:SetDrawLayer("BACKGROUND", 1)
        fill:SetPoint("TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMRIGHT", -1, 1)
    end
    local tex = H.ReminderSpellTex(8512)
    local title = frame:CreateFontString(nil, "OVERLAY")
    if ns.SetFont then ns.SetFont(title, CFG.COVER_TITLE, "") else title:SetFontObject(GameFontNormalLarge) end
    if UI and UI.Shadow then UI.Shadow(title, true) end
    local drop = UI and UI.FigureDrop and UI.FigureDrop(CFG.COVER_TITLE) or CFG.TEXT_DROP
    if tex then
        local ib = CreateFrame("Frame", nil, frame)
        ib:SetSize(18, 18)
        ib:SetPoint("TOPLEFT", frame, "TOPLEFT", 5, -4)
        H.Solid(ib, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
        local ic = ib:CreateTexture(nil, "ARTWORK")
        ic:SetPoint("TOPLEFT", 1, -1)
        ic:SetPoint("BOTTOMRIGHT", -1, 1)
        ic:SetTexture(tex)
        ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        title:SetPoint("LEFT", ib, "RIGHT", 6, drop)
        frame.headIcon = ib
    else
        title:SetPoint("LEFT", frame, "TOPLEFT", 8, -13 + drop)
    end
    title:SetTextColor(CFG.AIR_EDGE[1], CFG.AIR_EDGE[2], CFG.AIR_EDGE[3])
    title:SetText(H.Text("COVERAGE_TITLE"))
    frame.title = title
end

-- A member's name under their class icon.
function H.CoverName(frame, dot)
    local name = frame:CreateFontString(nil, "OVERLAY")
    if ns.SetFont then ns.SetFont(name, CFG.COVER_NAME, "") else name:SetFontObject(GameFontNormalLarge) end
    if ns.UI and ns.UI.Shadow then ns.UI.Shadow(name, true) end
    name:SetPoint("TOP", dot, "BOTTOM", 0, -1)
    -- Until its member's class colours it: the design's dim text (UI.COLOR.dim, its fallback in Specs.lua S.DIM, which
    -- loads after this file but long before a coverage is drawn); without Specs.lua the game's colour stays.
    local dim = ns.Specs and ns.Specs.DIM
    if dim then name:SetTextColor(dim[1], dim[2], dim[3]) end
    return name
end

function H.ClassColour(class)
    if ns.UI and ns.UI.ClassColorRGB then return ns.UI.ClassColorRGB(class) end
    local okC, c = H.Call(_G.C_ClassColor and _G.C_ClassColor.GetClassColor, class)
    if okC and type(c) == "table" and H.Num(c.r) then return c.r, c.g, c.b end
    local t = _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[class]
    if type(t) == "table" and H.Num(t.r) then return t.r, t.g, t.b end
    return 0.8, 0.8, 0.8
end

-- The frame and its four places, the addon's own; the game's containers come in later (BuildCoverEngine).
-- It takes no mouse: unlocked, the sample below is dragged instead.
function H.EnsureCoverSlot(i, unit)
    local slot = ui.coverSlots[i]
    if slot then
        if unit then slot.unit = unit end
        return slot
    end
    local cover = ui.cover
    local f = CreateFrame("Frame", nil, cover)
    f:SetSize(CFG.DOT, CFG.DOT)
    H.MissDot(f)
    local name = H.CoverName(cover, f)
    f:Hide()
    slot = { frame = f, name = name, unit = unit or ("raid" .. i) }
    ui.coverSlots[i] = slot
    return slot
end

function H.BuildCoverFrame()
    if ui.cover then return end
    local cover = CreateFrame("Frame", "HIVECombatCoverage", UIParent)
    ui.cover = cover
    cover:SetFrameStrata("MEDIUM")
    if cover.SetFrameLevel then cover:SetFrameLevel(CFG.LEVEL_COVER) end
    cover:EnableMouse(false)
    H.CoverFace(cover)
    cover:SetSize(H.CoverWidth(cover, 3), H.CoverHeight(1))
    H.StyleCoverHeader(cover, 1)
    for i, unit in ipairs(CFG.COVER_UNITS) do
        H.EnsureCoverSlot(i, unit)
    end
    cover.slots = ui.coverSlots
    cover:SetAlpha(0)
    cover:Hide()
end

-- The editor has three placeholders. Once locked, use the actual roster
-- dimensions without asking the game's aura containers for their geometry.
function H.SizeCoverDock(w, h)
    if ui.dockW == w and ui.dockH == h then return end
    ui.dockW, ui.dockH = w, h
    if ns.LayoutDocked("wfCoverage") then
        H.BuildCoverSample()
        ns.UI.Unlock.ReflowDocks()
    end
end

-- Unlocked, the coverage to place: a frame of the addon's own alone, with three sample places (YOU/1, 2, 3)
-- where the real one stands, in its look and size. Nothing of the game's is in it, so it shows and moves
-- whether auras are secret or not (everything has to unlock and drag; the real coverage, a parent of the game's
-- containers, has to wait for the aura protection to end). Dragged, it writes coverX/coverY; the real coverage
-- follows once it may be moved.
function H.CoverSamplePlace()
    local s = ui.coverSample
    local w, h = H.StyleCoverSample(s)
    local x, y = H.CoverAt()
    s:SetScale(H.RemScale())
    s:ClearAllPoints()
    s:SetPoint("CENTER", UIParent, "CENTER", x, y)
    if st.unlocked then H.SizeCoverDock(w, h) end
end

function H.PlaceCoverFollow()
    if ui.cover then H.CoverPlace() end
    if ui.coverSample and ui.coverSample:IsShown() then H.CoverSamplePlace() end
end

function H.FillCoverSampleDots(frame, members)
    frame.dots = {}
    for i, member in ipairs(members) do
        local cls, ok = member[1], member[2]
        local dot = CreateFrame("Frame", nil, frame)
        dot:SetSize(CFG.DOT, CFG.DOT)
        dot:SetPoint("TOPLEFT", frame, "TOPLEFT", CFG.COVER_X0 + (i - 1) * CFG.COVER_STRIDE, CFG.COVER_Y0)
        dot.fill, dot.core = H.MissDot(dot, cls)
        if ok then
            -- Covered, as the game's button lays it (BindCoverSlot): the "läuft" line inside the key line, the class icon
            -- in full colour 2 in, the foot of 2 between the side lines.
            local okRim = dot:CreateTexture(nil, "OVERLAY", nil, 3)
            okRim:SetPoint("TOPLEFT", 1, -1); okRim:SetPoint("BOTTOMRIGHT", -1, 1)
            okRim:SetColorTexture(CFG.COVER_OK[1], CFG.COVER_OK[2], CFG.COVER_OK[3], 1)
            local okIc = dot:CreateTexture(nil, "OVERLAY", nil, 4)
            okIc:SetPoint("TOPLEFT", 2, -2)
            okIc:SetPoint("BOTTOMRIGHT", -2, 2)
            okIc:SetTexCoord(0.15, 0.85, 0.15, 0.85)
            local path = ns.UI and ns.UI.ClassIconPath and ns.UI.ClassIconPath(cls) or nil
            if path then okIc:SetTexture(path) else okIc:SetColorTexture(H.ClassColour(cls)) end
            local bar = dot:CreateTexture(nil, "OVERLAY", nil, 5)
            bar:SetPoint("BOTTOMLEFT", 2, 1); bar:SetPoint("BOTTOMRIGHT", -2, 1); bar:SetHeight(2)
            bar:SetColorTexture(CFG.COVER_OK[1], CFG.COVER_OK[2], CFG.COVER_OK[3], 1)
            dot.litRim, dot.lit, dot.litBar = okRim, okIc, bar
        end
        dot.name = H.CoverName(frame, dot)
        dot.name:SetText(i == 1 and H.Text("COVER_SELF") or tostring(i))
        local r, g, b = H.ClassColour(cls)
        dot.name:SetTextColor(r, g, b)
        frame.dots[i] = dot
    end
end

function H.BuildCoverSample()
    if ui.coverSample then return end
    local s = CreateFrame("Frame", "HIVECombatCoverageSample", UIParent)
    s:SetFrameStrata("MEDIUM")
    s:SetSize(H.ColW(), CFG.COVER_H)
    s:SetMovable(true)
    s:SetClampedToScreen(true)
    s:RegisterForDrag("LeftButton")
    local draggingCover = false
    local function SaveCoverScreen(sx, sy, skipPropagate)
        local sc = H.RemScale()
        if not (type(sc) == "number" and sc > 0) then sc = 1 end
        if ns.db then
            ns.SetOption("coverX", ns.TwistSaved(sx, sc))
            ns.SetOption("coverY", ns.TwistSaved(sy, sc))
            if type(ns.db.anchorDocks) == "table" and type(ns.db.anchorDocks.shamanReminders) == "table"
                and ns.db.anchorDocks.shamanReminders.target == "wfCoverage" then
                ns.db.anchorDocks.shamanReminders = nil
            end
        end
        H.CoverSamplePlace()
        if ui.cover then
            if ui.coverInRaid and H.AuraMutable() then H.LayoutCover() else H.CoverPlace() end
        end
        if not skipPropagate and ns.UI and ns.UI.Unlock and ns.UI.Unlock.PropagateDocks then
            pcall(ns.UI.Unlock.PropagateDocks, "wfCoverage")
        end
        if ns.UI and ns.UI.LayMoverTabs then pcall(ns.UI.LayMoverTabs) end
    end
    if ns.UI and ns.UI.Unlock and ns.UI.Unlock.Register then
        ns.UI.Unlock.Register({
            key = "wfCoverage",
            pinTarget = PinReminders,
            label = (ns.L and ns.L.COVERAGE_ANCHOR) or "WF coverage",
            frame = s, mover = s,
            scaleKey = "warningScale",
            getScale = H.RemScale,
            getRect = function()
                if not ui.dockW then return end
                local x, y = H.CoverAt()
                local sc = H.RemScale()
                local w, h = ui.dockW / 2, ui.dockH / 2
                return (x - w) * sc, (y - h) * sc, (x + w) * sc, (y + h) * sc, sc
            end,
            getScreenPos = function()
                local cx, cy = H.CoverAt()
                local sc = H.RemScale()
                return math.floor(cx * sc + 0.5), math.floor(cy * sc + 0.5)
            end,
            setScreenPos = SaveCoverScreen,
            resetPos = function()
                ns.SetOption("coverX", ns.FreshOf("coverX"))
                ns.SetOption("coverY", ns.FreshOf("coverY"))
                ns.SetOption("warningScale", ns.FreshOf("warningScale"))
                if ns.Reminders and ns.Reminders.Refresh then pcall(ns.Reminders.Refresh) end
            end,
        })
    end
    s:SetScript("OnMouseDown", function()
        if st.unlocked and ns.UI and ns.UI.Unlock then ns.UI.Unlock.Select("wfCoverage") end
    end)
    s:SetScript("OnDragStart", function(self)
        if not (st.unlocked and not H.Fighting()) then return end
        draggingCover = true
        if self.StartMoving then self:StartMoving() end
        if ns.UI and ns.UI.Unlock then ns.UI.Unlock.BeginDrag("wfCoverage") end
    end)
    s:SetScript("OnHide", function(self)
        local hadDrag = draggingCover
        draggingCover = false
        if hadDrag and ns.UI and ns.UI.Unlock then ns.UI.Unlock.EndDrag(true) end
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
        if hadDrag and not H.Fighting() then H.CoverSamplePlace() end
    end)
    s:SetScript("OnDragStop", function(self)
        local hadDrag = draggingCover
        draggingCover = false
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
        if not hadDrag or not st.unlocked or H.Fighting() then
            if ns.UI and ns.UI.Unlock then ns.UI.Unlock.EndDrag(true) end
            return
        end
        local sx, sy
        if ns.UI and ns.UI.Unlock then sx, sy = ns.UI.Unlock.EndDrag(false) end
        if type(sx) == "number" and type(sy) == "number" and Plain(sx) and Plain(sy) then
            SaveCoverScreen(sx, sy)
            if ns.UI and ns.UI.Unlock then ns.UI.Unlock.RefreshToolbar() end
            return
        end
        local scale = self:GetScale() or 1
        local cx, cy = self:GetCenter()
        local ux, uy = UIParent:GetCenter()
        if Plain(scale) and Plain(cx) and Plain(cy) and Plain(ux) and Plain(uy)
            and type(scale) == "number" and scale > 0 and type(cx) == "number" and type(ux) == "number" and ns.db then
            ns.SetOption("coverX", ns.TwistSaved(cx * scale - ux, scale))
            ns.SetOption("coverY", ns.TwistSaved(cy * scale - uy, scale))
        end
        H.CoverSamplePlace()
        if ui.cover then
            if ui.coverInRaid and H.AuraMutable() then H.LayoutCover() else H.CoverPlace() end
        end
        if ns.UI and ns.UI.Unlock and ns.UI.Unlock.PropagateDocks then
            pcall(ns.UI.Unlock.PropagateDocks, "wfCoverage")
        end
        -- The names' tabs anew (UI.LayMoverTabs, out of combat): see the column's mover above.
        if ns.UI and ns.UI.LayMoverTabs then pcall(ns.UI.LayMoverTabs) end
        if ns.UI and ns.UI.Unlock then ns.UI.Unlock.RefreshToolbar() end
    end)
    s:EnableMouse(false)
    H.CoverFace(s)
    H.FillCoverSampleDots(s, CFG.SAMPLE_MEMBERS)
    s:Hide()
    ui.coverSample = s
end

-- Resume native setup without discarding completed work. AddAuraSlot returns a button, unlike the
-- nil-returning setters (Blizzard_CustomAuraContainer.lua:417-477). If it errors after registration,
-- GetAuraSlotFrame recovers that same button. The initializer only retains the reference: decoration
-- happens afterwards, so a failed setter cannot cause another native button or texture allocation.
function H.BindCoverSlot(slot, id)
    local c = slot.container
    if not c then
        c = CreateFrame("AuraContainer", nil, slot.frame, "CustomAuraContainerTemplate")
        slot.container = c
    end
    if not slot.button then
        local button = c:GetAuraSlotFrame("wf")
        slot.rebindPending = button ~= nil
        if button == nil then
            -- Native creation may have failed between allocating and registering its button. There
            -- is no public API to attach that orphan: retain it and stay silent, never allocate more.
            if slot.createdButton then error("aura slot not registered") end
            button = c:AddAuraSlot("wf", "HELPFUL", {
                candidateFilters = { includeSpellIDs = H.BuffIDs() },
                initializeFrame = function(b) slot.createdButton = b end,
            })
        end
        if not Plain(button) or (type(button) ~= "table" and type(button) ~= "userdata") then
            error("aura slot refused")
        end
        slot.button = button
    end
    if slot.rebindPending then
        -- A registered button can precede the native parser setup. Keep the recovery pending
        -- across failures of either transition; existence alone never marks this slot ready.
        if c:SetAuraSlotEnabled("wf", false) == false then error("aura slot disable refused") end
        if c:SetAuraSlotEnabled("wf", true) == false then error("aura slot enable refused") end
        slot.rebindPending = nil
    end
    if not slot.decorated then
        local b = slot.button
        b:SetAllPoints(slot.frame)
        b:EnableMouse(false)
        slot.litRim = slot.litRim or b:CreateTexture(nil, "OVERLAY", nil, 3)
        slot.lit = slot.lit or b:CreateTexture(nil, "OVERLAY", nil, 4)
        slot.litBar = slot.litBar or b:CreateTexture(nil, "OVERLAY", nil, 5)
        -- (the signet of 24): the "läuft" line inside the addon's key line, the class icon 2 in, the foot.
        slot.litRim:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
        slot.litRim:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
        slot.litRim:SetColorTexture(CFG.COVER_OK[1], CFG.COVER_OK[2], CFG.COVER_OK[3], 1)
        slot.lit:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
        slot.lit:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
        slot.lit:SetTexCoord(0.15, 0.85, 0.15, 0.85)
        slot.lit:SetColorTexture(1, 1, 1, 1)
        slot.litBar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 2, 1)
        slot.litBar:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 1)
        slot.litBar:SetHeight(2)
        slot.litBar:SetColorTexture(CFG.COVER_OK[1], CFG.COVER_OK[2], CFG.COVER_OK[3], 1)
        c:SetAllPoints(slot.frame)
        slot.decorated = true
    end
    if slot.filtersFor ~= id or slot.filtersSig ~= H.BuffSig() then
        if c:SetAuraSlotCandidateFilters("wf", { includeSpellIDs = H.BuffIDs() }) == false then error("aura filter refused") end
        slot.filtersFor, slot.filtersSig = id, H.BuffSig()
    end
    if not slot.unitBound or slot.boundUnit ~= slot.unit then
        if c:SetUnit(slot.unit) == false then error("aura unit refused") end
        slot.unitBound, slot.boundUnit = true, slot.unit
    end
    if not slot.enabled then
        if c:SetEnabled(true) == false then error("aura binding refused") end
        slot.enabled = true
    end
    c:Show()
    slot.ready, slot.boundFor, slot.retryAt = true, id, nil
end

-- Collects the OOC party or raid roster for Windfury coverage and combined multi-shaman RE-DROP alarms.
-- Returns (coverList, alarmUnits, inRaid).
function H.CollectRoster()
    local grouped = H.InGroup()
    local inRaid = grouped and H.InRaid()
    local coverList, alarmUnits = {}, {}
    if not grouped then
        if H.CoverSelfOn() then coverList[1] = { unit = "player", class = "SHAMAN", isSelf = true } end
        return coverList, alarmUnits, false
    end
    if not inRaid then
        if H.CoverSelfOn() then coverList[#coverList + 1] = { unit = "player", class = "SHAMAN", isSelf = true } end
        for i = 2, #CFG.COVER_UNITS do
            local unit = CFG.COVER_UNITS[i]
            local okE, exists = H.Call(_G.UnitExists, unit)
            local okC, _, cls = H.Call(_G.UnitClass, unit)
            if okE and Plain(exists) and exists == true and okC and Plain(cls) and type(cls) == "string" then
                local inCover, alarmKind = H.ClassifyUnit(unit, cls, false)
                if inCover then coverList[#coverList + 1] = { unit = unit, class = cls } end
                if alarmKind then alarmUnits[#alarmUnits + 1] = unit end
            end
        end
        return coverList, alarmUnits, false
    end
    -- Raid (10/20/40): Windfury Totem is raid-wide (30 yd) on Forever. Collect melee across all subgroups.
    -- Tanks stay visible on the coverage strip, but in raids only melee DPS drive RE-DROP TOTEM when any
    -- melee DPS are present (so an off-tank holding an add across the room never causes false spam).
    local okN, count = H.Call(_G.GetNumGroupMembers)
    local total = (okN and H.Num(count) and count > 0) and math.min(count, 40) or 0
    local found = {}
    for i = 1, total do
        local unit = "raid" .. i
        local okE, exists = H.Call(_G.UnitExists, unit)
        if okE and Plain(exists) and exists == true then
            local okS, same = H.Call(_G.UnitIsUnit, unit, "player")
            if not (okS and Plain(same) and same == true) then
                local okC, _, cls = H.Call(_G.UnitClass, unit)
                if okC and Plain(cls) and type(cls) == "string" then
                    local inCover, alarmKind, prio = H.ClassifyUnit(unit, cls, true)
                    if inCover or alarmKind then
                        found[#found + 1] = { unit = unit, class = cls, inCover = inCover, alarmKind = alarmKind, prio = prio, idx = i }
                    end
                end
            end
        end
    end
    table.sort(found, function(a, b)
        if a.prio ~= b.prio then return a.prio < b.prio end
        return a.idx < b.idx
    end)
    local selfInRaid = H.CoverSelfOn() and (not H.PlayerIsRangedSpec() or #found == 0)
    if selfInRaid then coverList[#coverList + 1] = { unit = "player", class = "SHAMAN", isSelf = true } end
    local dpsAlarms, tankAlarms = {}, {}
    for _, item in ipairs(found) do
        if item.inCover and #coverList < CFG.MAX_COVER then
            coverList[#coverList + 1] = { unit = item.unit, class = item.class }
        end
        if item.alarmKind == "dps" and #dpsAlarms < CFG.MAX_COVER then
            dpsAlarms[#dpsAlarms + 1] = item.unit
        elseif item.alarmKind == "tank" and #tankAlarms < CFG.MAX_COVER then
            tankAlarms[#tankAlarms + 1] = item.unit
        end
    end
    alarmUnits = #dpsAlarms > 0 and dpsAlarms or tankAlarms
    return coverList, alarmUnits, true
end

-- The game's own containers, one per active slot (player + party1..4 in party; up to 20 raid melees in raid),
-- once the buff was seen on the player (as the slide).
function H.BuildCoverEngine(slotCount)
    local id = H.LearnedBuff()
    if not id or not H.AuraMutable() or not ui.cover then return end
    local sig = H.BuffSig()
    local targetN = slotCount or (ui.coverInRaid and #ui.coverSlots or #CFG.COVER_UNITS)
    local needBind = ui.coverFor ~= id or ui.coverSig ~= sig
    if not needBind then
        for i = 1, targetN do
            local s = ui.coverSlots[i]
            if s and (not s.ready or s.boundUnit ~= s.unit or not s.enabled) then needBind = true; break end
        end
    end
    if not needBind then return end
    local now = ns.Now and ns.Now() or GetTime()
    local allReady = true
    ui.coverRetryAt = math.huge
    for i = 1, targetN do
        local slot = ui.coverSlots[i]
        if slot then
            if slot.boundFor ~= id or slot.filtersSig ~= sig or slot.boundUnit ~= slot.unit or not slot.enabled or not slot.ready then
                slot.ready = false
                if not slot.retryAt or now >= slot.retryAt then
                    local ok = pcall(H.BindCoverSlot, slot, id)
                    if not ok then
                        if slot.container then pcall(function() slot.container:Hide() end) end
                        slot.retryAt = now + CFG.COVER_RETRY
                    end
                end
            end
            if not slot.ready then
                allReady = false
                ui.coverRetryAt = math.min(ui.coverRetryAt, slot.retryAt or now)
            end
        end
    end
    ui.coverFor = allReady and id or nil
    ui.coverSig = allReady and sig or nil
    if allReady then ui.coverRetryAt = 0 end
end

-- Who stands in the places: melee members in party or raid, by their token, out of combat only. The lit
-- class icon takes the member's class icon then, while auras can be touched.
function H.LayoutCover()
    local cover = ui.cover
    if not cover then return end
    if not H.AuraMutable() then ui.coverStale = true; return end
    ui.coverStale = false
    ui.coverCount = 0
    local coverList, alarmUnits, inRaid = H.CollectRoster()
    ui.coverInRaid = inRaid
    local customPos = H.CoverCustomPos()
    local compact = H.CoverEffectiveCompact(inRaid, #coverList, customPos)
    ui.coverCompact = compact
    -- At the default dock in a raid, cap display to 2 compact rows (16 slots, bottom y -195 >= -207,
    -- width <= 200 px clear of the main tile); custom dragged positions show all CFG.MAX_COVER (20) slots.
    local maxDisplay = (inRaid and not customPos) and (2 * CFG.COVER_COLS_COMPACT) or CFG.MAX_COVER
    if #coverList > maxDisplay then
        local trimmed = {}
        for i = 1, maxDisplay do trimmed[i] = coverList[i] end
        coverList = trimmed
    end
    local dotSize = compact and CFG.CDOT or CFG.DOT
    local x0 = compact and CFG.CCOVER_X0 or CFG.COVER_X0
    local y0 = compact and CFG.CCOVER_Y0 or CFG.COVER_Y0
    local stride = compact and CFG.CCOVER_STRIDE or CFG.COVER_STRIDE
    local cols = compact and CFG.COVER_COLS_COMPACT or CFG.COVER_COLS_CARD
    local rowStride = compact and CFG.CCOVER_ROW_H or CFG.COVER_ROW_H
    local activeTarget = {}
    if inRaid then
        for i, item in ipairs(coverList) do
            H.EnsureCoverSlot(i, item.unit)
            activeTarget[i] = item
        end
        for i = #coverList + 1, #ui.coverSlots do
            local s = ui.coverSlots[i]
            if s.container and s.enabled then
                pcall(s.container.SetEnabled, s.container, false)
                s.enabled = false
                pcall(s.container.Hide, s.container)
            end
        end
        H.BuildCoverEngine(#coverList)
    else
        for i, unit in ipairs(CFG.COVER_UNITS) do
            H.EnsureCoverSlot(i, unit)
        end
        for i = #CFG.COVER_UNITS + 1, #ui.coverSlots do
            local s = ui.coverSlots[i]
            if s.container and s.enabled then
                pcall(s.container.SetEnabled, s.container, false)
                s.enabled = false
                pcall(s.container.Hide, s.container)
            end
        end
        H.BuildCoverEngine(#CFG.COVER_UNITS)
        local byUnit = {}
        for _, item in ipairs(coverList) do byUnit[item.unit] = item end
        for i = 1, #CFG.COVER_UNITS do
            activeTarget[i] = byUnit[CFG.COVER_UNITS[i]]
        end
    end
    for i, slot in ipairs(ui.coverSlots) do
        local item = activeTarget[i]
        local member = item ~= nil and slot.ready == true
        if member then
            ui.coverCount = ui.coverCount + 1
            local col = (ui.coverCount - 1) % cols
            local row = math.floor((ui.coverCount - 1) / cols)
            slot.frame:SetSize(dotSize, dotSize)
            slot.frame:SetAlpha(1)
            slot.name:SetAlpha(1)
            slot._alpha = 1
            slot.frame:ClearAllPoints()
            slot.frame:SetPoint("TOPLEFT", cover, "TOPLEFT", x0 + col * stride, y0 - row * rowStride)
            if item.isSelf then
                slot.name:SetText(H.Text("COVER_SELF"))
            else
                local okN, name = H.Call(_G.UnitName, slot.unit)
                slot.name:SetText((okN and Plain(name) and type(name) == "string") and name:sub(1, 5) or "")
            end
            local r, g, b = H.ClassColour(item.class)
            slot.name:SetTextColor(r, g, b)
            local iconPath = ns.UI and ns.UI.ClassIconPath and ns.UI.ClassIconPath(item.class) or nil
            if slot.frame.missIcon then
                if iconPath then
                    slot.frame.missIcon:SetTexture(iconPath)
                    slot.frame.missIcon:Show()
                else
                    slot.frame.missIcon:Hide()
                end
            end
            if slot.lit then
                if iconPath then
                    H.Call(slot.lit.SetTexture, slot.lit, iconPath)
                    H.Call(slot.lit.SetVertexColor, slot.lit, 1, 1, 1, 1)
                else
                    H.Call(slot.lit.SetColorTexture, slot.lit, r, g, b)
                end
            end
        end
        slot.active = member
        slot.frame:SetShown(member)
        slot.name:SetShown(member and not compact)
    end
    local rows = math.max(1, math.ceil(math.max(ui.coverCount, 1) / cols))
    local usedCols = ui.coverCount > 0 and math.min(ui.coverCount, cols) or 3
    ui.coverRows = rows
    local height = H.StyleCoverHeader(cover, rows, compact)
    local width = H.CoverWidth(cover, usedCols, compact)
    cover:SetWidth(width)
    H.CoverPlace()
    -- Prepare visibility regardless of the setting. In combat only the addon's parent alpha may
    -- change; Show/Hide would also change the native children's event registrations (AuraContainer.lua:73-80).
    cover:SetShown(ui.coverCount > 0)
    H.LayoutGroupRange(alarmUnits)
    if not st.unlocked then H.SizeCoverDock(width, height) end
end

-- Seen only in a fight, while the player's own Windfury Totem stands (solo when totemCoverSelf is on, else in group).
function H.CoverUpdate(slot)
    if not ui.cover then return end
    local on = st.fighting and not st.loading and not st.unlocked and H.On("totemCoverage") and (H.CoverSelfOn() or H.InGroup())
        and ui.coverCount > 0 and not ui.coverStale and ui.coverFor ~= nil and st.ident == "WF"
    if on then
        local cur = slot ~= nil and slot or H.AirSlot()
        on = cur ~= "empty"
    end
    if on ~= ui.coverShown then
        ui.cover:SetAlpha(on and 1 or 0)
        ui.coverShown = on
    end
    -- Dim dead or disconnected teammates in combat (addon wrapper alpha only, never touching AuraContainer children).
    if on then
        local passId = ui.alivePass
        local aliveCache = passId and ui.aliveCache or nil
        if passId and not aliveCache then aliveCache = {}; ui.aliveCache = aliveCache end
        local fnConn, fnDead = _G.UnitIsConnected, _G.UnitIsDeadOrGhost
        local hasConn, hasDead = type(fnConn) == "function", type(fnDead) == "function"
        for i = 1, #ui.coverSlots do
            local s = ui.coverSlots[i]
            if s.active and s.unit ~= "player" then
                local deadOrOff, knownAlive = false, true
                if hasConn then
                    local okC, conn = pcall(fnConn, s.unit)
                    if okC and Plain(conn) then
                        if conn == false then deadOrOff, knownAlive = true, false end
                    else
                        knownAlive = false
                    end
                end
                if not deadOrOff and hasDead then
                    local okD, dead = pcall(fnDead, s.unit)
                    if okD and Plain(dead) then
                        if dead == true then deadOrOff, knownAlive = true, false end
                    else
                        knownAlive = false
                    end
                end
                if aliveCache then
                    aliveCache[s.unit] = deadOrOff and -passId or (knownAlive and passId or nil)
                end
                local a = deadOrOff and 0.35 or 1
                if s._alpha ~= a then
                    s._alpha = a
                    s.frame:SetAlpha(a)
                    s.name:SetAlpha(a)
                end
            end
        end
    end
end

-- The mover (UI.MoverChrome) shown ONLY while frames are unlocked (never in a fight): gold at 0.10,
-- a gold and a black line, the name in a gold tab over its top left corner (or under it, where another mover stands:
-- UI.LayMoverTabs).
function H.ChromeParts(chrome)
    local parts = { chrome.bg, chrome.tab }
    for i = 1, 4 do parts[#parts + 1] = chrome.edges and chrome.edges[i] end
    for _, k in ipairs({ "top", "left", "right", "bottom" }) do parts[#parts + 1] = chrome.inner and chrome.inner[k] end
    return parts
end
-- place: fn -> x, y (the frame's middle in its own units from UIParent's middle; ns.TwistScale is its scale), read from
-- the saved numbers as the frame is placed (the client's measure of a frame need not be ready).
function H.SetMoverChrome(frame, on, caption, place)
    if not frame then return end
    frame:SetFrameStrata(on and "DIALOG" or "MEDIUM")
    local chrome = rawget(frame, "moverChrome")
    if not chrome then
        if not on then return end
        if not (ns.UI and ns.UI.MoverChrome) then return end
        local function Rect()
            local scale = H.RemScale()
            local x, y = place()
            local okW, w = pcall(frame.GetWidth, frame)
            local okH, h = pcall(frame.GetHeight, frame)
            w = ((okW and Plain(w) and type(w) == "number" and w > 0) and w or H.ColW()) * scale
            h = ((okH and Plain(h) and type(h) == "number" and h > 0) and h or CFG.PAIR_H) * scale
            return x * scale - w / 2, y * scale - h / 2, x * scale + w / 2, y * scale + h / 2, scale
        end
        chrome = ns.UI.MoverChrome(frame, { label = caption or "", color = ns.UI.MOVER_EDGE, rect = place and Rect or nil })
        frame.moverChrome = chrome
    end
    for _, part in ipairs(H.ChromeParts(chrome)) do if part then part:SetShown(on) end end
    if chrome.label then chrome.label:SetShown(on) end
    if on and chrome.SetLabel then chrome.SetLabel(caption or "") end
    if chrome.SetHover then chrome.SetHover(false) end
end

-- Use the same learned choice in both previews. The position handle alone
-- can still be placed before the player learns a shield.
function R.ShieldExample(mover)
    local kind = H.ChosenShield()
    if not kind and (not mover or ns.db.shamanShield == "off") then return end
    local word = kind == "water" and "NO_WATER_SHIELD" or "NO_SHIELD"
    return H.Text(word), kind == "water" and 408510 or 324, word
end

function H.ShieldSample(plate, mover)
    local text, icon, word = R.ShieldExample(mover)
    if not word then return nil end
    plate.word = word
    plate.text:SetText(text)
    if plate.icon then
        plate.icon:SetTexture(H.ReminderSpellTex(icon))
    end
    H.Fit(plate, CFG.WIN_W)
    return word
end

-- Unlocked shield mover: its own draggable frame (shieldX/shieldY) so the player can place
-- NO SHIELD / NO WATER SHIELD anywhere independently; untouched, it sits in row 3 under Shaman reminders.
function H.ShieldSamplePlace()
    local s = shield.sample
    if not s then return end
    local word = H.ShieldSample(s.plate, true)
    local w = math.min(s.plate.fitW or H.ColW(), CFG.WIN_W)
    s.plate:SetWidth(w)
    s:SetSize(w, CFG.LABEL_H)
    local x, y = H.ShieldAt()
    s:SetScale(H.RemScale())
    s:ClearAllPoints()
    s:SetPoint("CENTER", UIParent, "CENTER", x, y)
    return word ~= nil
end

function H.BuildShieldSample()
    if shield.sample then return end
    local s = CreateFrame("Frame", "HIVECombatShieldSample", UIParent)
    s:SetFrameStrata("MEDIUM")
    s:SetFrameLevel(CFG.LEVEL_SHIELD)
    s:SetSize(H.ColW(), CFG.LABEL_H)
    s:SetMovable(true)
    s:SetClampedToScreen(true)
    s:RegisterForDrag("LeftButton")
    local draggingShield = false
    local function SaveShieldScreen(sx, sy, skipPropagate)
        local sc = H.RemScale()
        if not (type(sc) == "number" and sc > 0) then sc = 1 end
        if ns.db then
            ns.SetOption("shieldX", ns.TwistSaved(sx, sc))
            ns.SetOption("shieldY", ns.TwistSaved(sy, sc))
            if type(ns.db.anchorDocks) == "table" and type(ns.db.anchorDocks.shamanReminders) == "table"
                and ns.db.anchorDocks.shamanReminders.target == "shamanShield" then
                ns.db.anchorDocks.shamanReminders = nil
            end
        end
        H.ShieldSamplePlace()
        H.PlaceShield()
        if not skipPropagate and ns.UI and ns.UI.Unlock and ns.UI.Unlock.PropagateDocks then
            pcall(ns.UI.Unlock.PropagateDocks, "shamanShield")
        end
        if ns.UI and ns.UI.LayMoverTabs then pcall(ns.UI.LayMoverTabs) end
    end
    if ns.UI and ns.UI.Unlock and ns.UI.Unlock.Register then
        ns.UI.Unlock.Register({
            key = "shamanShield",
            pinTarget = PinReminders,
            label = (ns.L and ns.L.SHIELD_ANCHOR) or "Shaman shield",
            frame = s, mover = s,
            scaleKey = "warningScale",
            getScale = H.RemScale,
            getScreenPos = function()
                local sx, sy = H.ShieldAt()
                local sc = H.RemScale()
                return math.floor(sx * sc + 0.5), math.floor(sy * sc + 0.5)
            end,
            setScreenPos = SaveShieldScreen,
            resetPos = function()
                ns.SetOption("shieldX", ns.FreshOf("shieldX"))
                ns.SetOption("shieldY", ns.FreshOf("shieldY"))
                ns.SetOption("warningScale", ns.FreshOf("warningScale"))
                if ns.Reminders and ns.Reminders.Refresh then pcall(ns.Reminders.Refresh) end
            end,
        })
    end
    s:SetScript("OnMouseDown", function()
        if st.unlocked and ns.UI and ns.UI.Unlock then ns.UI.Unlock.Select("shamanShield") end
    end)
    s:SetScript("OnDragStart", function(self)
        if not (st.unlocked and not H.Fighting()) then return end
        draggingShield = true
        if self.StartMoving then self:StartMoving() end
        if ns.UI and ns.UI.Unlock then ns.UI.Unlock.BeginDrag("shamanShield") end
    end)
    s:SetScript("OnHide", function(self)
        local hadDrag = draggingShield
        draggingShield = false
        if hadDrag and ns.UI and ns.UI.Unlock then ns.UI.Unlock.EndDrag(true) end
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
        if hadDrag and not H.Fighting() then H.ShieldSamplePlace() end
    end)
    s:SetScript("OnDragStop", function(self)
        local hadDrag = draggingShield
        draggingShield = false
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
        if not hadDrag or not st.unlocked or H.Fighting() then
            if ns.UI and ns.UI.Unlock then ns.UI.Unlock.EndDrag(true) end
            return
        end
        local sx, sy
        if ns.UI and ns.UI.Unlock then sx, sy = ns.UI.Unlock.EndDrag(false) end
        if type(sx) == "number" and type(sy) == "number" and Plain(sx) and Plain(sy) then
            SaveShieldScreen(sx, sy)
            if ns.UI and ns.UI.Unlock then ns.UI.Unlock.RefreshToolbar() end
            return
        end
        local scale = self:GetScale() or 1
        local cx, cy = self:GetCenter()
        local ux, uy = UIParent:GetCenter()
        if Plain(scale) and Plain(cx) and Plain(cy) and Plain(ux) and Plain(uy)
            and type(scale) == "number" and scale > 0 and type(cx) == "number" and type(ux) == "number" and ns.db then
            ns.SetOption("shieldX", ns.TwistSaved(cx * scale - ux, scale))
            ns.SetOption("shieldY", ns.TwistSaved(cy * scale - uy, scale))
        end
        H.ShieldSamplePlace()
        H.PlaceShield()
        if ns.UI and ns.UI.Unlock and ns.UI.Unlock.PropagateDocks then
            pcall(ns.UI.Unlock.PropagateDocks, "shamanShield")
        end
        if ns.UI and ns.UI.LayMoverTabs then pcall(ns.UI.LayMoverTabs) end
        if ns.UI and ns.UI.Unlock then ns.UI.Unlock.RefreshToolbar() end
    end)
    s:EnableMouse(false)
    local plate = H.Plate(s, 1, "NO_SHIELD", nil, s, 324)
    plate:Show()
    s.plate = plate
    s:Hide()
    shield.sample = s
end

function H.ShieldUnlock(on)
    H.BuildShieldSample()
    local s = shield.sample
    local show = on == true and ns.db.combatWarnings ~= false and H.ShieldSamplePlace() == true
    if not show then s:StopMovingOrSizing() end
    H.SetMoverChrome(s, show, (ns.L and ns.L.SHIELD_ANCHOR) or "Shaman shield", H.ShieldAt)
    s:EnableMouse(show)
    s:SetShown(show)
end

-- Only the addon's own sample is shown, moved or hidden here; the real coverage keeps its alpha (0 out of
-- a fight) and is never shown, hidden or moved for it.
function H.CoverUnlock(on)
    H.BuildCoverSample()
    on = on and H.On("totemCoverage")
    if on then H.CoverSamplePlace() else ui.coverSample:StopMovingOrSizing() end
    H.SetMoverChrome(ui.coverSample, on, (ns.L and ns.L.COVERAGE_ANCHOR) or "WF coverage", H.CoverAt)
    ui.coverSample:EnableMouse(on)
    ui.coverSample:SetShown(on)
    H.CoverUpdate()
end

function H.SlotBit(s)
    if s == nil then return 0, false end
    if type(s) == "table" then return 1, true end
    if s == "slide" then return 2, false end
    return 3, false
end
function H.KeyCode(state)
    local a, sa = H.SlotBit(state.missing)
    local b, sb = H.SlotBit(state.far)
    local c, sc = H.SlotBit(state.imbue)
    local d, sd = H.SlotBit(state.soon)
    local e, se = H.SlotBit(state.gate)
    local f, sf = H.SlotBit(state.groupFar)
    local g, sg = H.SlotBit(state.missSlide)
    local _, sm = H.SlotBit(state.missGate)
    local code = (((((a * 4 + b) * 4 + c) * 4 + d) * 4 + e) * 4 + f) * 4 + g
    return code, (sa or sb or sc or sd or se or sf or sg or sm)
end
function H.KeyStr(state)
    local a = H.SlotBit(state.missing)
    local b = H.SlotBit(state.far)
    local c = H.SlotBit(state.imbue)
    local d = H.SlotBit(state.soon)
    local e = H.SlotBit(state.gate)
    local f = H.SlotBit(state.groupFar)
    local g = H.SlotBit(state.missSlide)
    local base = CFG.CODE_CH[a] .. CFG.CODE_CH[b] .. CFG.CODE_CH[c] .. CFG.CODE_CH[d] .. CFG.CODE_CH[e]
    if f == 0 and g == 0 then return base end
    return base .. CFG.CODE_CH[f] .. CFG.CODE_CH[g]
end

function H.Update()
    local okD, dead = H.Call(_G.UnitIsDeadOrGhost, "player")
    local deadNow = okD and Plain(dead) and dead == true
    local ok, state = pcall(H.State, ns.Now and ns.Now() or GetTime(), deadNow)
    if not ok then
        H.Trace("RMT", "err", state)
        state = st.perfBuf.state
        state.missing, state.far, state.groupFar, state.missSlide = nil, nil, nil, nil
        state.imbue, state.soon, state.gate, state.missGate, state._slot = nil, nil, nil, nil, nil
    end
    -- A secret is handed on every time: the engine's answer may have changed.
    local code, hasSecret = H.KeyCode(state)
    if ns.PlaySoundKey then H.Sounds(state) end
    ui.aliveSeq = (ui.aliveSeq or 0) + 1
    ui.alivePass = ui.aliveSeq
    H.CoverUpdate(state._slot)
    H.UpdateShield(st.fighting, deadNow, st.loading)
    -- Unlocked, the sample to drag stands (R.SetUnlocked) until it is locked again; the idle tick
    -- must not put the empty state over it (else it vanishes and cannot be moved).
    if st.unlocked then ui.alivePass = nil; return end
    local changed = code ~= st.shownCode
    if changed or hasSecret then
        if not ui.holder and code == 0 then ui.alivePass = nil; return end
        H.Show(state, (not changed) and (ui.holder and ui.holder:IsShown()))
        if check.active then
            H.CheckWarning("missing", state.missing or state.missSlide, state.missGate)
            H.CheckWarning("far", state.far or state.groupFar, state.gate)
            H.CheckWarning("weapon", state.imbue)
            H.CheckWarning("soon", state.soon)
        end
        if changed then
            local key = H.KeyStr(state)
            H.Trace("RMT", "show", key)
            H.Note("show " .. key)
            st.shownKey = key
            st.shownCode = code
        end
    elseif state.groupFar == "slide" then
        -- Refresh per-unit liveness/connection alpha every tick even when layout code is unchanged.
        H.UpdateGroupRangeAlpha(true)
    end
    ui.alivePass = nil
end

-- ---------------------------------------------------------------------------------------------
-- The development addon's self-test: what the open assumptions of this file find in this client, into the
-- diagnostic log. Never a secret read: only whether a value is one, and how many values came.
if ns.DEV then
    H.SelfTest = function(when)
        local okN, n = H.Call(_G.GetNumTotemSlots)
        local function count(...) return select("#", ...) end
        local okI, info = pcall(function() return count(_G.GetTotemInfo(5)) end)
        local okD, d = H.Call(_G.GetTotemDuration, st.airSlot)
        local dur = not okD and "err" or (d == nil and "nil" or (Plain(d) and type(d) or "S"))
        local zero = "-"
        if okD and Plain(d) and type(d) == "table" and type(d.IsZero) == "function" then
            local okZ, z = pcall(d.IsZero, d)
            zero = not okZ and "err" or (Plain(z) and "plain" or "secret")
        end
        local pos = type(_G.UnitPosition) ~= "function" and "nofn" or (H.Position() and "yes" or "nil")
        H.Trace("RMS", when, (okN and Plain(n)) and n or "?", okI and info or "err", dur .. "/" .. zero,
            string.format("air=%d%s buff=%s slide=%s pos=%s", st.airSlot, st.airKnown and "" or "?", tostring(H.LearnedBuff() or "-"),
                ui.slide and "yes" or "no", pos))
    end
    R.SelfTest = H.SelfTest
end

-- A fight is looked at four times a second; out of one, once a second, and only for the imbue's time.
-- false: this run of ticks (id) has ended.
local function Tick(id)
    if id ~= st.run or not st.ready or not ns.db then return false end
    local buff = H.LearnedBuff()
    local now = ns.Now and ns.Now() or GetTime()
    local chosenShield = H.ChosenShield()
    local sig = buff and H.BuffSig() or nil
    local retry = (not buff and (st.ident == "WF" or (st.canTotem == true and H.InGroup())))
        or ui.coverStale or ui.coverPlacePending or ui.slideScalePending
        or (buff and (ui.coverFor ~= buff or ui.coverSig ~= sig) and now >= ui.coverRetryAt)
        or (buff and (ui.slideFor ~= buff or ui.slideSig ~= sig) and now >= ui.slideRetryAt)
        or (buff and ui.groupRangeRetryAt > 0 and now >= ui.groupRangeRetryAt)
        or shield.placePending or (chosenShield ~= nil and (shield.builtFor ~= chosenShield or shield.filterDirty) and now >= shield.retryAt)
    if not st.fighting and not st.loading and retry and H.AuraMutable() then H.OutOfCombat(now) end
    local inInst = (not st.fighting) and (ns.Specs and ns.Specs.InGroupInstance and ns.Specs.InGroupInstance() == true) or false
    if st.fighting or H.On("imbueSoon") or shield.shown or (st.shownCode and st.shownCode ~= 0)
        or (inInst and (H.On("imbueHint") or H.ChosenShield() ~= nil)) then
        H.Update()
    end
    return true
end
-- A run of ticks: its one callback is made as the run starts and handed to every timer of it.
function H.Ticker(id)
    local tick
    tick = function()
        -- A fault in a tick is kept for /hc check; the run goes on (the next tick may succeed).
        local ok, again = pcall(Tick, id)
        if not ok then H.Fault("tick", again); again = id == st.run end
        if again then ns.After(st.fighting and CFG.TICK or CFG.IDLE_TICK, tick) end
    end
    return tick
end

function H.OutOfCombat(now)
    H.LearnTotemCapability()
    H.LearnShieldCapability()
    H.LearnShieldBuff()
    H.LearnAirTotems()
    H.ReadTotems(now)
    H.ReadCallPages()
    H.LearnBuff()
    H.Build()
    H.Place()
    H.BuildBuffWatch()
    H.BuildShieldWatch()
    H.PlaceShield()
    H.BuildCoverFrame()
    H.BuildCoverEngine()
    H.LayoutCover()
end

function H.OnCombat(entering, now)
    if entering and R.HidePreview then R.HidePreview() end
    st.run = st.run + 1
    st.since = {}
    st.otherAt, st.otherClean = nil, false
    st.rangedCache = nil
    if entering then
        st.fighting = true
        H.CheckBegin()
        check.sound = false
        st.fightAt = now
        if st.unlocked then R.SetUnlocked(false) end
        -- The moment a fight begins the slots may still be plain; otherwise what was seen stands.
        H.ReadTotems(now)
    else
        st.fighting = false
        check.active = false
        H.OutOfCombat(now)
    end
    local id = st.run
    ns.After(st.fighting and CFG.TICK or CFG.IDLE_TICK, H.Ticker(id))
    if H.SelfTest then H.SelfTest(entering and "fight" or "out") end
    H.Update()
end

function H.ScheduleTotemSettle()
    if st.fighting then return end
    local seq = (st.settleSeq or 0) + 1
    st.settleSeq = seq
    ns.After(1, function()
        if seq ~= st.settleSeq or st.fighting or st.loading then return end
        local tNow = ns.Now and ns.Now() or GetTime()
        H.ReadTotems(tNow)
        H.LearnBuff()
        H.BuildBuffWatch()
        H.BuildCoverEngine()
        H.LayoutCover()
        H.RefreshAuraContainersOOC()
        H.Update()
    end)
end

function H.OnCast(id, now)
    if not H.Num(id) then return false end
    if H.TotemCast(id) then
        st.wfCastAt = now
        H.SetIdent("WF", now)
        st.expires = nil
        st.since.far = nil
        H.ScheduleTotemSettle()
        return true
    elseif H.OtherAirTotem(id) then
        H.SetIdent("OTHER", now)
        return true
    elseif id == CFG.RECALL then
        st.wfDropped = false
        H.SetIdent("NONE", now)
        return true
    elseif CFG.CALLS[id] then
        local page = st.callAir[CFG.CALLS[id]]
        if page == "WF" then
            st.wfCastAt = now
            H.SetIdent("WF", now)
            st.expires = nil
            st.since.far = nil
            H.ScheduleTotemSettle()
        elseif page == "OTHER" then
            H.SetIdent("OTHER", now)
        elseif page == nil then
            H.SetIdent("UNKNOWN", now)
        end
        return true
    elseif id == CFG.MOVE then
        -- Totemic Call relocates active totems: clear stale pre-move procQuiet so range is re-checked honestly,
        -- and give an active Windfury Totem the standard PLACED settle window (2 s) for the server's next pulse.
        st.since.far = nil
        st.procAt = -1e9
        if st.ident == "WF" then st.wfCastAt = now end
        H.ScheduleTotemSettle()
        return true
    elseif not st.fighting and (shield.lightningIDs[id] or shield.waterIDs[id]
        or (H.SpellName(id) and (H.SpellName(id) == H.SpellName(324) or H.SpellName(id) == H.SpellName(408510)))) then
        ns.After(0.5, function() if not st.fighting and not st.loading then H.LearnShieldBuff(); H.BuildShieldWatch() end end)
        return true
    end
    -- Weapon imbue casts clear NO IMBUE right away instead of waiting for the next tick.
    local castName = H.SpellName(id)
    if castName and (castName == H.SpellName(8232) or castName == H.SpellName(8024)
        or castName == H.SpellName(8017) or castName == H.SpellName(8033)) then
        return true
    end
    -- Anything else (a shock, a heal, Stormstrike) tells nothing of the air slot.
    return false
end

function H.OnEvent(_, event, a1, _, a3)
    local now = ns.Now and ns.Now() or GetTime()
    if event == "PLAYER_REGEN_DISABLED" then
        H.OnCombat(true, now)
    elseif event == "PLAYER_REGEN_ENABLED" then
        H.OnCombat(false, now)
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        if H.Num(a1) and CFG.TOTEM_PROCS[a1] then
            st.procAt = now
            H.Update()
        end
    elseif event == "PLAYER_TOTEM_UPDATE" then
        H.ReadTotems(now)
        if not st.fighting then H.LearnBuff(); H.BuildBuffWatch(); H.BuildCoverEngine(); H.LayoutCover() end
        H.Update()
    elseif event == "UPDATE_MULTI_CAST_ACTIONBAR" or event == "ACTIONBAR_SLOT_CHANGED" then
        -- A changed bar invalidates old Call knowledge even under lockdown.
        st.callAir = {}
        if not H.Fighting() then H.ReadCallPages() end
    elseif event == "SPELLS_CHANGED" then
        st.rangedCache = nil
        if not H.Fighting() then
            H.LearnTotemCapability()
            H.LearnShieldCapability()
            H.BuildShieldWatch()
            H.LayoutCover()
        end
        H.Update()
    elseif event == "GROUP_ROSTER_UPDATE" then
        st.otherAt, st.otherClean = nil, false
        st.rangedCache = nil
        if not H.InGroup() then st.wfDropped = false end
        -- A member's token may now be someone else's: in a fight nothing is shown until it can be laid out.
        if st.fighting or H.Fighting() then ui.coverStale = true else H.LayoutCover() end
        H.Update()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not (Plain(a1) and a1 == "player") then return end
        if H.OnCast(a3, now) then H.Update() end
    elseif event == "LOADING_SCREEN_ENABLED" then
        st.loading = true
        st.since = {}
        st.wfDropped = false
        H.SetIdent("UNKNOWN", now)
        ui.coverStale = true
        H.Update()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "LOADING_SCREEN_DISABLED" then
        st.loading = false
        -- A loading screen: where the totem was is no longer a place to measure from.
        st.since.far = nil
        st.fighting = H.Fighting()
        if st.fighting then
            if not check.active then H.CheckBegin() end
            st.fightAt = now
        else check.active = false; H.OutOfCombat(now) end
        if H.SelfTest then H.SelfTest("world") end
        st.run = st.run + 1
        local id = st.run
        ns.After(st.fighting and CFG.TICK or CFG.IDLE_TICK, H.Ticker(id))
        H.Update()
    end
end

-- The sample of the two reminder rows (totem & imbue), and a mouse area over both: a plate is as wide as its
-- text and may be wider than the holder (a long word, a wide font). The shield row is its own mover (ShieldUnlock).
function H.ShowUnlocked()
    local missing = H.On("totemHint")
    local imbue = H.On("imbueHint")
    local soon = not imbue and H.On("imbueSoon")
    local on = ns.db.combatWarnings ~= false and (missing or imbue or soon)
    ui.holder:EnableMouse(on)
    H.SetMoverChrome(ui.holder, on, (ns.L and ns.L.REMINDERS_ANCHOR) or "Shaman Warnings", H.RemAt)
    if not on then H.Show({}); return end
    H.Show({ missing = missing or nil, imbue = imbue or nil, soon = soon or nil })
    local w = H.ColW()
    for _, plate in ipairs({ ui.rows.missing, ui.rows.imbue, ui.rows.soon }) do
        if plate:IsShown() and plate.fitW and plate.fitW > w then w = plate.fitW end
    end
    ui.rows.missing:SetWidth(w); ui.rows.imbue:SetWidth(w); ui.rows.soon:SetWidth(w)
    ui.holder:SetWidth(w)
    ui.holder:Show()
    st.shownCode, st.shownKey = -1, "unlocked"
end

-- Unlocked: a sample of the two reminder rows (remX/remY), the independent shield mover (shieldX/shieldY),
-- and the coverage sample (coverX/coverY). Never in a fight: a fight's start locks them.
function R.SetUnlocked(on)
    if not st.ready or not ns.db then return end
    on = on == true and not H.Fighting()
    if on and R.HidePreview then R.HidePreview() end
    st.unlocked = on
    H.Build()
    H.ShieldUnlock(on)
    H.CoverUnlock(on)
    st.shownCode, st.shownKey = nil, nil
    if on then
        H.ShowUnlocked()
        -- Every name's tab over its frame, or under it where another mover stands (the column over the coverage).
        if ns.UI and ns.UI.LayMoverTabs then pcall(ns.UI.LayMoverTabs) end
    else
        ui.holder:EnableMouse(false)
        H.SetMoverChrome(ui.holder, false)
        ui.holder:StopMovingOrSizing()
        H.Show({})
        st.shownCode, st.shownKey = 0, "-----"
        st.quietOnce = true   -- what stands as it is locked again was there before: no sound for it
        if ui.cover and not st.fighting then H.LayoutCover() end
        H.Update()
    end
end

function R.Refresh(reason)
    if not st.ready or not ns.db then return end
    if reason == "roles" then
        if st.fighting or H.Fighting() then
            ui.coverStale = true
        else
            H.LayoutCover()
        end
        H.Update()
        return
    end
    if ui.holder then H.Place() end
    if not st.fighting then H.LearnShieldCapability(); H.LearnShieldBuff(); H.BuildShieldWatch(); H.PlaceShield() end
    if ui.cover then
        if st.fighting then ui.coverPlacePending = true else H.LayoutCover() end
    end
    if st.unlocked then
        -- A new size, font, style or language: the samples measured and placed anew.
        H.ShowUnlocked()
        H.ShieldUnlock(true)
        H.CoverUnlock(true)
        if ns.UI and ns.UI.LayMoverTabs then pcall(ns.UI.LayMoverTabs) end
        return
    end
    st.shownCode, st.shownKey = nil, nil
    H.Update()
end

-- The preview of the window's Preview button: a shaman's warnings and the group's
-- coverage as plain frames of the addon's own where the real ones stand, with sample members (YOU/1, 2, 3)
-- and no real names. First no totem and no imbue, then the totem out of range and the imbue running out;
-- each only where it is switched on. Nothing of the game's is touched, nothing registered, no sound;
-- gone after a few seconds and at once as a fight starts. What stands for real is not covered: its
-- preview is left out.
CFG.PREVIEW_STEP = 3
CFG.PREVIEW_RESERVE = 1   -- the hard end: the whole run and this much more, whatever became of its steps

-- A display-only sample shared by the introductory picker and the HUD preview.
function R.CoverSample(parent, name)
    local sample = CreateFrame("Frame", name, parent)
    sample:SetSize(H.ColW(), CFG.COVER_H)
    H.CoverFace(sample)
    H.FillCoverSampleDots(sample, CFG.SAMPLE_MEMBERS)
    sample.Refresh = H.StyleCoverSample
    sample:Refresh()
    return sample
end

function H.BuildPreview()
    local preview = CreateFrame("Frame", "HIVECombatRemindersPreview", UIParent)
    ui.preview = preview
    preview:SetFrameStrata("TOOLTIP")
    preview:SetFrameLevel(CFG.LEVEL_REM)
    preview:SetSize(H.ColW(), CFG.PAIR_H)
    preview.totem = H.Plate(preview, 1, "NO_WF_TOTEM", nil, preview, 8512)
    preview.imbue = H.Plate(preview, 2, "NO_IMBUE", nil, preview, 8232)
    local sh = CreateFrame("Frame", "HIVECombatShieldPreview", UIParent)
    sh:SetFrameStrata("TOOLTIP")
    sh:SetFrameLevel(CFG.LEVEL_SHIELD)
    sh:SetSize(H.ColW(), CFG.LABEL_H)
    sh:Hide()
    preview.shieldHolder = sh
    preview.shield = H.Plate(sh, 1, "NO_SHIELD", nil, sh, 324)
    local sample = R.CoverSample(UIParent, "HIVECombatCoveragePreview")
    sample:SetFrameStrata("TOOLTIP")
    sample:SetFrameLevel(CFG.LEVEL_COVER)
    sample:Hide()
    preview.cover = sample
    local function Due(frame)
        frame:SetScript("OnUpdate", function()
            local now = ns.Now and ns.Now() or GetTime()
            if not preview.hpUntil or now >= preview.hpUntil then R.HidePreview() end
        end)
    end
    Due(preview)
    Due(sh)
    Due(sample)
end

function H.PreviewStep(id, second)
    local preview = ui.preview
    if id ~= ui.previewRun or not preview then return end
    if H.Fighting() then preview:Hide(); preview.shieldHolder:Hide(); preview.cover:Hide(); return end
    local real = ui.holder and ui.holder:IsShown()
    local warnOn = not (ns.db and ns.db.combatWarnings == false)
    local totem = warnOn and H.On("totemHint") and not real
    if second then
        H.ApplyFarWord(preview.totem, "SELF")
    else
        H.SetWord(preview.totem, "NO_WF_TOTEM")
        preview.totem.sub:SetText("")
        H.Fit(preview.totem)
    end
    preview.totem:SetShown(totem)
    -- If only the expiry warning is enabled, show it from the first step.
    -- The preview button reports whether the first step has anything to show.
    local missing, soon = warnOn and H.On("imbueHint"), warnOn and H.On("imbueSoon")
    local imbueWord = (second or not missing) and soon and "IMBUE_SOON" or (missing and "NO_IMBUE") or nil
    H.SetWord(preview.imbue, imbueWord or "NO_IMBUE")
    H.Fit(preview.imbue)
    preview.imbue:SetShown(imbueWord ~= nil and not real)
    local shieldOn = warnOn and H.ShieldSample(preview.shield) ~= nil and not real and not st.unlocked
    if shieldOn then preview.shieldHolder:SetSize(math.min(preview.shield.fitW or H.ColW(), CFG.WIN_W), CFG.LABEL_H) end
    preview.shield:SetShown(shieldOn)
    preview.shieldHolder:SetShown(shieldOn)
    H.StyleCoverSample(preview.cover)
    -- Unlocked, the coverage's sample stands there already (CoverUnlock).
    preview.cover:SetShown(H.On("totemCoverage") and ui.coverShown ~= true and not st.unlocked)
end

function R.HidePreview()
    ui.previewRun = ui.previewRun + 1
    if ui.preview then
        ui.preview.hpUntil = nil
        ui.preview:Hide()
        if ui.preview.shieldHolder then ui.preview.shieldHolder:Hide() end
        ui.preview.cover:Hide()
    end
end

-- One step of the current run; one that fails ends the preview, warnings and coverage alike.
function H.PreviewGuard(id, second)
    if id ~= ui.previewRun then return end
    local ok, err = pcall(H.PreviewStep, id, second)
    if not ok then
        if ns.DEV and ns.Trace then ns.Trace("PRV", "step", tostring(second), tostring(err)) end
        if id == ui.previewRun then R.HidePreview() end
    end
end

function R.Preview()
    if not st.ready or not ns.db or H.PlayerClass() ~= "SHAMAN" or H.Fighting() then return end
    R.HidePreview()
    local id = ui.previewRun
    if not ui.preview then H.BuildPreview() end
    local preview = ui.preview
    preview:SetScale(H.RemScale())
    preview:ClearAllPoints()
    local rx, ry = H.RemAt()
    preview:SetPoint("CENTER", UIParent, "CENTER", rx, ry)
    local sx, sy = H.ShieldAt()
    preview.shieldHolder:SetScale(H.RemScale())
    preview.shieldHolder:ClearAllPoints()
    preview.shieldHolder:SetPoint("CENTER", UIParent, "CENTER", sx, sy)
    -- Where the real coverage stands: placed by the player, or under the warnings' column.
    local x, y = H.CoverAt()
    preview.cover:SetScale(H.RemScale())
    preview.cover:ClearAllPoints()
    preview.cover:SetPoint("CENTER", UIParent, "CENTER", x, y)
    -- The hard end, kept by the frames themselves while they show (the coverage stands apart).
    preview.hpUntil = (ns.Now and ns.Now() or GetTime()) + 2 * CFG.PREVIEW_STEP + CFG.PREVIEW_RESERVE
    preview:Show()
    H.PreviewGuard(id, false)
    ns.After(CFG.PREVIEW_STEP, function() H.PreviewGuard(id, true) end)
    ns.After(2 * CFG.PREVIEW_STEP, function() if id == ui.previewRun then R.HidePreview() end end)
    ns.After(2 * CFG.PREVIEW_STEP + CFG.PREVIEW_RESERVE, function() if id == ui.previewRun then R.HidePreview() end end)
    return preview:IsShown() and (preview.totem:IsShown() or preview.imbue:IsShown()
        or preview.shieldHolder:IsShown() or preview.cover:IsShown())
end

-- Called only on demand; the readings above were already needed by the module.
-- A +? means the engine controlled visibility: the known count is a lower bound.
-- The first three lines as before (Events.lua shows them); then why each warning is quiet, the settings
-- not at their default, what stands, the last decisions. Never an amount, a name or a secret.
local function TF(v) return v == true and "T" or (v == false and "F" or "?") end

local function AddTotemCheck(out, now)
    -- Why the totem's warnings are quiet now: the first gate that holds them, as State asks them.
    local okD, dead = H.Call(_G.UnitIsDeadOrGhost, "player")
    local ranged = H.PlayerIsRangedSpec()
    local otherShaman = H.OtherShaman(now)
    local groupActive = (ui.groupRangeLive or 0) > 0
    local coMissActive = otherShaman and st.wfDropped and not ranged and st.ident ~= "OTHER" and ui.slide ~= nil
    local totemWhy = st.canTotem ~= true and (st.canTotem == false and "noTotem" or "totem?")
        or (not H.On("totemHint") and "option") or (not H.InGroup() and "solo") or (not st.fighting and "noFight")
        or (now - st.fightAt < CFG.GRACE and "grace")
        or ((okD and Plain(dead) and dead == true) and "dead")
        or ((now - st.procAt < CFG.PROC_QUIET) and not groupActive and "procQuiet")
        or (otherShaman and not groupActive and not coMissActive and "otherShaman") or "-"
    out[#out + 1] = "Totem ident=" .. tostring(st.ident) .. " quiet=" .. totemWhy
        .. (st.wfCastAt > 0 and string.format(" cast=%.0fs", math.min(9999, now - st.wfCastAt)) or "")
        .. (st.procAt > 0 and string.format(" proc=%.0fs", math.min(9999, now - st.procAt)) or "")
        .. " g=" .. (ui.coverInRaid and "R" or "P") .. tostring(ui.groupRangeLive or 0) .. "/" .. tostring(ui.groupRangeCount)
        .. " r=" .. TF(ranged) .. " o=" .. TF(st.wfDropped)
    -- The weapon: a main hand weapon, imbued or not (read as State reads it; a fight's counter is left as it was).
    local imbueBefore = check.imbue
    local weapon = H.MainHandWeapon()
    local imbued, left
    if weapon == true then imbued, left = H.MainHandImbued() end
    check.imbue = imbueBefore
    out[#out + 1] = "Weapon main=" .. TF(weapon) .. " imbued=" .. TF(imbued) .. " soon=" .. TF(left ~= nil and left <= CFG.SOON)
        .. " prePull=" .. TF(H.PrePull()) .. " hint=" .. TF(H.On("imbueHint")) .. " soonHint=" .. TF(H.On("imbueSoon"))
end

local function AddShieldCheck(out, db, changed)
    local shieldMoved = db.shieldX ~= (ns.DEFAULTS and ns.DEFAULTS.shieldX) or db.shieldY ~= (ns.DEFAULTS and ns.DEFAULTS.shieldY)
    out[#out + 1] = "Shield mode=" .. tostring(db.shamanShield or "auto") .. " watch=" .. tostring(H.ChosenShield() or "none")
        .. " box=" .. tostring(shield.builtFor or "none") .. " shown=" .. TF(shield.shown)
        .. " kW=" .. TF(shield.knowsWater) .. " kL=" .. TF(shield.knowsLightning) .. " redrop=" .. TF(H.On("totemRedrop"))
        .. (shield.filterDirty and " fd=T" or "")
        .. (shield.learnedId and (" lid=" .. tostring(shield.learnedId)) or "")
        .. (shieldMoved and (" pos=" .. tostring(db.shieldX) .. "," .. tostring(db.shieldY)) or "")
    out[#out + 1] = "Reminders changed=" .. (#changed > 0 and table.concat(changed, ","):sub(1, 60) or "none")
end

function R.CheckLines()
    local function Count(w)
        return (w.n >= 1000 and "999+" or tostring(w.n)) .. (w.unknown and "+?" or "")
    end
    local id = H.LearnedBuff()
    -- dots: members the group's coverage shows (the game draws them; whether it does in a fight, a test shows);
    -- sound: the engine's sound for the buff going was taken in the last fight.
    local out = {
        "Air slot=" .. (st.airKnown and tostring(st.airSlot) or "unknown") .. " buff=" .. (id and tostring(id) or "unknown")
            .. " dots=" .. (ui.coverFor and tostring(ui.coverCount) or "off") .. " sound=" .. (check.sound and "engine" or "no"),
        "Duration=" .. check.duration .. " coords=" .. check.position .. " imbue readable=" .. check.imbue,
        "Warnings totem=" .. Count(check.missing) .. " range=" .. Count(check.far) .. " imbue=" .. Count(check.weapon)
            .. " soon=" .. Count(check.soon) .. " (?=unknown)",
    }
    local class = H.PlayerClass()
    if class ~= "SHAMAN" then
        out[#out + 1] = "Reminders active=no why=class"
        return out
    end
    local now = ns.Now and ns.Now() or GetTime()
    out[#out + 1] = "Reminders active=" .. (st.active and "yes" or "no why=events") .. " ready=" .. TF(st.ready)
        .. " fight=" .. TF(st.fighting) .. " unlocked=" .. TF(st.unlocked) .. " loading=" .. TF(st.loading)
    AddTotemCheck(out, now)
    -- Settings not at their default, the sounds among them (names only).
    local db, changed = ns.db or {}, {}
    for _, k in ipairs({ "totemHint", "totemRedrop", "shamanShield", "imbueHint", "imbueSoon", "totemCoverage", "coverStyle", "totemCoverSelf", "sndTotem", "sndImbue" }) do
        if db[k] ~= nil and ns.DEFAULTS and db[k] ~= ns.DEFAULTS[k] then changed[#changed + 1] = k .. "=" .. (ns.SafeSoundCheck and ns.SafeSoundCheck(db[k]) or tostring(db[k])) end
    end
    AddShieldCheck(out, db, changed)
    -- What stands: the shown key (missing, far, imbue, soon, gate: - none, + plain, S secret, L the buff's slide).
    local coverMoved = db.coverX ~= (ns.DEFAULTS and ns.DEFAULTS.coverX) or db.coverY ~= (ns.DEFAULTS and ns.DEFAULTS.coverY)
    out[#out + 1] = "Shown key=" .. tostring(st.shownKey or "-----") .. " plates=" .. (ui.holder and (ui.holder:IsShown() and "shown" or "hidden") or "notBuilt")
        .. " cover=" .. (ui.cover and (ui.coverShown and "shown" or "hidden") or "notBuilt") .. (ui.coverStale and " stale" or "")
        .. " style=" .. (H.CoverCompact() and "compact" or "card") .. " self=" .. TF(H.CoverSelfOn())
        .. (coverMoved and (" pos=" .. tostring(db.coverX) .. "," .. tostring(db.coverY)) or "")
    local list = {}
    for i = 0, 5 do
        local e = st.notes[((st.notes.n - 1 - i - 1) % 6) + 1]
        if e then list[#list + 1] = string.format("%.0fs:%s;", math.min(9999, now - e.at), e.what) end
    end
    if #list > 0 then
        local line = "Reminders last:"
        for _, part in ipairs(list) do
            if #line + 1 + #part > 80 then out[#out + 1] = line; line = " " .. part else line = line .. " " .. part end
        end
        out[#out + 1] = line
    end
    if check.error then out[#out + 1] = "Reminders error=" .. check.error end
    return out
end

-- Only a shaman listens. A class not known yet as the addon loads is asked again as the world is entered.
-- What a shaman's reminders need, every one of them, in this order: the module is active, and handles
-- anything, only once the client listens to all (else a refused PLAYER_REGEN_ENABLED leaves NO WEAPON IMBUE standing
-- after the fight). What is missing is tried again out of a fight by the addon's
-- start (Core.lua, ns.Start), which registers nothing itself, and nothing is registered twice.
CFG.EVENTS = { "SPELLS_CHANGED", "UPDATE_MULTI_CAST_ACTIONBAR", "ACTIONBAR_SLOT_CHANGED", "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED", "PLAYER_TOTEM_UPDATE", "SPELL_UPDATE_COOLDOWN", "GROUP_ROSTER_UPDATE",
    "LOADING_SCREEN_ENABLED", "LOADING_SCREEN_DISABLED", { "UNIT_SPELLCAST_SUCCEEDED", "player" } }

function H.Activate()
    if st.active then return true end
    if H.Fighting() then return false end
    st.active = ns.Listen(st.frame, CFG.EVENTS)
    if not st.active then H.Trace("RMT", "partial") end
    return st.active
end

do
    local class = H.PlayerClass()
    if class == nil or class == "SHAMAN" then
        local frame = CreateFrame("Frame")
        st.frame = frame
        R.events = frame   -- for the tests: the module's own event frame
        local start, repair, Dispatch
        local waiting = false
        local function WaitForSettings()
            if waiting then return end
            waiting = true
            ns.After(1, function()
                waiting = false
                if not st.ready then Dispatch(frame, "PLAYER_ENTERING_WORLD") end
            end)
        end
        -- A class known only at the world entry, and an event refused then: the start's way again, with the
        -- world entry passed on once all are in. In at once, the event at hand goes on.
        local function Repair()
            if repair then return false end
            repair = { register = H.Activate, world = function() repair = nil; Dispatch(frame, "PLAYER_ENTERING_WORLD") end }
            if ns.Start(repair).live then repair = nil end
            return st.active
        end
        Dispatch = function(self, event, ...)
            if start and not start.live then return end
            if not st.active then
                -- Not in a fight: an addon's registrations wait for its end there.
                if H.PlayerClass() ~= "SHAMAN" or H.Fighting() then return end
                if not H.Activate() and not Repair() then return end
            end
            if not st.ready then
                -- Our event registrations can succeed before Events.lua's start. SavedVariables alone
                -- are not initialized settings. Wait without publishing defaults or registering anything.
                -- Recovery starts outside combat; AuraMutable still guards every native binding.
                if not ns.db or H.Fighting() then WaitForSettings(); return end
                local ok, err = pcall(H.OnEvent, self, "PLAYER_ENTERING_WORLD")
                if not ok then H.Trace("RMT", "err", err); WaitForSettings(); return end
                st.ready = true
                if event == "PLAYER_ENTERING_WORLD" then return end
            end
            local ok, err = pcall(H.OnEvent, self, event, ...)
            if not ok then H.Trace("RMT", "err", err) end
        end
        frame:SetScript("OnEvent", Dispatch)
        -- Taken as the file loads; loaded in a fight, once it is over (Core.lua, ns.Start), and the world
        -- entry it missed is passed on then, after the settings. Live only with every event it needs.
        start = {
            register = function()
                local world = ns.Listen(frame, { "PLAYER_ENTERING_WORLD" })
                local rest
                if H.PlayerClass() == "SHAMAN" then rest = H.Activate() else rest = ns.Listen(frame, { "PLAYER_REGEN_ENABLED" }) end
                return world and rest
            end,
            world = function() Dispatch(frame, "PLAYER_ENTERING_WORLD") end,
        }
        ns.Start(start)
    end
end
