-- Events.lua: the client events behind Detect.lua, the seal table and the /hc command.
local ADDON, ns = ...
if ns.legacyPresent then return end -- Migration.lua owns the paused upgrade session.
local Plain = ns.Plain
local check = ns.Check
local D = ns.Detect

-- Seals by their first rank; every rank shares the name, which is what a cast is matched by.
local C = {}
C.SEAL_IDS = { 20154, 21082, 20375, 20164, 20165, 20166, 1311649, 407798 }
C.PREVIEW_SEAL = 20375
C.CHANCE_SEAL = 20375   -- Seal of Command: the one damage seal that procs by chance
C.COMMAND_PROC = 20424  -- ... and its proc, a spell of the seal's name for every rank (wowsims/forever)
-- Seals whose damage comes with every swing: Righteousness, Fury, Martyrdom.
C.ALWAYS_SEALS = { [20154] = true, [1311649] = true, [407798] = true }
C.SEAL_ECHO = { [20375] = 1311703, [20154] = 1311704, [1311649] = 1311701,
    [20164] = 1311705, [20165] = 1328198, [20166] = 1328206 }
C.PREVIEW_REST = 20154
-- Windfury's proc is a spell the player casts: Windfury Totem's 10610 (handed out by the totem's
-- party aura 10612) and Windfury Weapon's "Windfury Attack" 16361 (top rank 16362), as in
-- wowsims/forever. The weapon's lower ranks share that name, so it is matched by name too; the
-- totem's proc only by its ID, since its name may be the totem's own, which is cast to put it down.
-- None of this hangs on the game's own combat text, which is off for anyone who switched it off.
-- On Forever, though, every spell of the weapon's is called "Windfury Weapon" (ForeverAuras'
-- SpellNameData: 8232 ... 16361 ... 439440), the imbue's own casts as well, which put it on the
-- weapon (8235 and 10486 in server logs). Taken by that name, putting it on was
-- a proc with no amount: its sound and nothing else (seen in a shaman's test). A shaman's own
-- spell is no proc (WindfuryCast). Forever Totems found no cast for the weapon's proc at all.
C.TOTEM_IDS = { [8516] = true, [10608] = true, [10610] = true }
C.WINDFURY_IDS = { [16361] = true }
-- Consecration's tick as SPELL_UPDATE_COOLDOWN names it: one ID per
-- rank, 1280345 to 1280349 (ForeverAuras' SpellNameData lists them as "Consecration"). Server logs:
-- 1280347 for rank 20922, 1280348 for rank 20923, 1280345 for the first.
-- Delivery is not a hit identity: a capture has CD after UC in the
-- same frame and 103ms before it. An own cast supplies the ground lifetime.
-- With only 1280347 taken, the next rank's tick a moment after a release counts as a
-- copy of Command (a clip: "280 + 39, 2/3" where one copy went off).
C.CONS_TICKS = { [1280345] = true, [1280346] = true, [1280347] = true, [1280348] = true, [1280349] = true }
C.CONS_CASTS = { [26573]=true, [20116]=true, [20922]=true, [20923]=true, [20924]=true }
-- Forever spelldata e855db5: Restore Mana effects with only E_ENERGIZE on self.
-- Explicit IDs, never a name-based exception for an unknown consumable.
C.MANA_ONLY_CASTS = { [437]=true, [438]=true, [2023]=true, [11903]=true,
    [17530]=true, [17531]=true, [21395]=true, [21396]=true, [1309726]=true }
-- The imbue's ranks (ForeverAuras' SecretAuraRanks): its casts, never a proc, whatever the client says.
C.IMBUE_IDS = { [8232] = true, [8235] = true, [10486] = true, [16362] = true }
-- Spells that come of a hit, not of the player: no attack that a Holy hit could belong to. Taken
-- for one, Strength of Stone with the hits of a release cut it off from its swing (seen in game).
-- Windfury Weapon's strikes (439440), should the client send a cast for them, and Rumination's
-- physical strike procs (1306683 MH / 1306684 OH, Effect 58) so OnProcCast marks their own line.
C.PROC_IDS = { [12731] = true, [439440] = true, [1306683] = true, [1306684] = true }
-- These notifications do not make a Holy or physical attack and must not veto
-- Paladin seals or Windfury Totem when Forever delivers UNIT_SPELLCAST_SUCCEEDED.
-- Proven in Forever dungeon logs plus passive self-buff Gear Procs:
-- Self-buff / self-energize passive procs that never emit hostile SPELL_DAMAGE or SPELL_MISSED.
-- Exported as ns.PASSIVE_PROCS for spec modules (Enhancement, Interrupts, Prot, Tanks).
-- Damaging/summon procs (Flame Wrath 16559/16560, Touch of the Grave 1260198, Fist of Shahram 16601,
-- and Rumination's non-damaging equip/ICD aura 1306682) stay exclusively in C.PASSIVE_PROCS.
ns.PASSIVE_PROCS = {
    [17152]   = "Destiny",
    [408501]  = "Maelstrom Ready",
    [408505]  = "Maelstrom Weapon",
    [1311077] = "Sanctified Judgement",
    [20268]   = "Judgement of Wisdom",
    [20352]   = "Judgement of Wisdom",
    [20353]   = "Judgement of Wisdom",
    [12964]   = "Unbridled Wrath",
    [12966]   = "Flurry",
    [12967]   = "Flurry",
    [12968]   = "Flurry",
    [12969]   = "Flurry",
    [12970]   = "Flurry",
    [16257]   = "Flurry",
    [23885]   = "Bloodthirst",
    [1282733] = "Bloodthrill",
    [12880]   = "Enrage",
    [14201]   = "Enrage",
    [14202]   = "Enrage",
    [14203]   = "Enrage",
    [14204]   = "Enrage",
    [14181]   = "Relentless Strikes",
    [16870]   = "Clearcasting",
    [17057]   = "Furor",
    [16959]   = "Primal Fury",
    -- Extra-attack procs emit SPELL_EXTRA_ATTACKS + white SWING_DAMAGE, never hostile SPELL_DAMAGE.
    [21919]   = "Thrash",
    [15601]   = "Hand of Justice",
    [16459]   = "Sword Specialization",
    [1290261] = "Weaponmaster",
    [20178]   = "Reckoning",
    [20050]   = "Vengeance",
    [20052]   = "Vengeance",
    [20053]   = "Vengeance",
    [20054]   = "Vengeance",
    [20055]   = "Vengeance",
    [1310077] = "Holy Power",
    [1318944] = "Blackhand's Breadth",
    [20007]   = "Holy Strength",
    [1299796] = "Insight",
    [16916]   = "Strength of the Champion",
    [16551]   = "Felstriker",
    [22640]   = "Eskhandar's Rage",
    [1308843] = "Hexcalibur",
    [22850]   = "Sanctuary",
    [1248808] = "Revelation",
    [1323377] = "Revelation",
    [1323392] = "Revelation",
    [1323400] = "Revelation",
    [1323410] = "Revelation",
    [1323418] = "Revelation",
    [1323419] = "Revelation",
    -- Tier 0 & Tier 0.5 dungeon set bonus self-buff procs (Forever 1.60.1.71139):
    [27499]   = "Crusader's Wrath",
    [27775]   = "The Furious Storm",
    [27779]   = "Divine Protection",
    [27784]   = "Nature's Bounty",
    [1302707] = "Wild Heart",
}
C.PASSIVE_PROCS = {
    [16559]   = "Flame Wrath",
    [16560]   = "Flame Wrath",
    [1260198] = "Touch of the Grave",
    [16601]   = "Fist of Shahram",
    [1306682] = "Rumination",
    -- Built-in non-physical item damage proc casts (EndgameProcs.lua TRINKET_DAMAGE_PROCS):
    -- still recorded in castAtId[] before this early return so DamageProcObserved works,
    -- without disturbing Paladin seals or Windfury Totem attribution.
    [27655]   = "Heart of Wyrmthalak",
    [27656]   = "Heart of Wyrmthalak",
    [350026]  = "Shadow Oil",
    [1265634] = "Highborne Research Tablet",
    [23686]   = "Darkmoon Card: Maelstrom",
    [23687]   = "Darkmoon Card: Maelstrom",
    [1295633] = "Everlook Delivery Bot",
    [1315996] = "Bolt's Charged Eyeball",
    [1318324] = "Scented Runewood Brooch",
    [1308131] = "Prism of Duality",
    [1308132] = "Prism of Duality",
    [1318069] = "Satchel of Iron Bombs",
    [1318123] = "Satchel of Dark Iron Bombs",
    [1306765] = "Featherstorm Longbow",
    [1309005] = "Buriza-Do Kyanon",
    [21992]   = "Thunderfury",
    [23267]   = "Perdition's Blade",
    [21162]   = "Sulfuras, Hand of Ragnaros",
    [21978]   = "Blade of Eternal Darkness",
    [1319378] = "Claymore of Two Moons",
    [1309321] = "Left Tusk of Umbrinoth",
    [1309323] = "Right Tusk of Umbrinoth",
    [1290950] = "Brain Damage",
    [18815]   = "Skullflame Shield",
    [18816]   = "Skullflame Shield",
    [18817]   = "Skullflame Shield",
    [18818]   = "Skullflame Shield",
    [1305398] = "Deathbringer",
    [1306622] = "Wyr'raendor, the Rotcleaver",
    [1307696] = "Secare'alas",
    [1306933] = "Yjn'raathma",
    [1306934] = "Yjn'raathma",
    [1307288] = "Soulrip Staff",
    [1309191] = "Riftbite",
    [13897]   = "Fiery Weapon",
    [20006]   = "Lifestealing",
}
for k, v in pairs(ns.PASSIVE_PROCS) do C.PASSIVE_PROCS[k] = v end
-- Lightning Bolt and Chain Lightning, every rank (WoWHead classic/TBC ranks): spells with a cast
-- time and a flight, whose hit can land among a later swing's Windfury strikes (Detect.lua).
C.FLIGHT_IDS = {}
for _, id in ipairs({ 403, 529, 548, 915, 943, 6041, 10391, 10392, 15207, 15208, 25448, 25449,
    421, 930, 2860, 10605, 25439, 25442 }) do C.FLIGHT_IDS[id] = true end
-- Windfury's proc as SPELL_UPDATE_COOLDOWN names it on Forever, in the frame of the swing: the
-- weapon's 439440 (no addon found to rely on it: its
-- strikes are logged under it, wowsims/forever #937), the totem's 10608 for a member of the
-- shaman's group (in recordings: at 19 of 19 procs, 17 to 32 ms after the
-- swing and before the extra attack's own, and at no other time), and the totem's and the weapon's proc
-- spells, in case the cooldown is told by those. Taken only with the swing (D.OnWindfuryCooldown).
-- Not 16362: that is the imbue's own top rank (ForeverAuras' SecretAuraRanks), its cast and no proc.
C.WINDFURY_CD = { [439440] = true, [8516] = true, [10608] = true, [10610] = true, [10612] = true, [16361] = true }
C.WINDFURY_NAMED = 16361
C.WEAPON_PROC = 439440   -- Windfury Weapon's proc as every rank logged it (WeaponProc)
local windfuryName
-- Windfury Totem's proc of any rank, the ones to come too: the client names it after the totem
-- (8516 rank 1, 10608 rank 2, 10610 rank 3 in server logs; with only 10608 known,
-- nothing shows with rank 3). So a cooldown event is the totem's proc by its name,
-- read from the client in its own language through a proc known to be one, unless it is a spell
-- of the player's own: the shaman's cast that puts the totem down has that name as well (8512,
-- 10613, 10614), and comes with a cast of the player's in its frame (castAtId) besides.
C.TOTEM_NAMED = 10610
local totemName
local totemNamed = {}   -- spell ID -> whether its name is the totem's (names do not change)
local castAtId = {}     -- spell ID -> when the player last cast it (UNIT_SPELLCAST_SUCCEEDED)
C.CAST_SAME = 0.5   -- a cooldown event this soon after a cast of that spell is the cast's
C.CD_FRESH = 0.3   -- a cooldown that began this long ago at most began with this swing
local cdTold = {}      -- readable cooldowns per spell; weapon state cannot veto a Totem event

-- How long ago a cooldown of the player's began, and how long it runs, where the client says:
-- nil where it has no such call or answers with a secret. A duration of 0: none is running.
---@return number?, number?
local function CooldownSince(id, now)
    local start, duration
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = pcall(C_Spell.GetSpellCooldown, id)
        if not ok or not Plain(info) or type(info) ~= "table" then return nil end
        start, duration = info.startTime, info.duration
    elseif _G.GetSpellCooldown then
        local ok, s, d = pcall(_G.GetSpellCooldown, id)
        if not ok then return nil end
        start, duration = s, d
    end
    if not Plain(start) or not Plain(duration) or type(start) ~= "number" or type(duration) ~= "number" then return nil end
    return now - start, duration
end

ns.sealByName = {}

local frame = CreateFrame("Frame")
local inCombat = false
local entered = false   -- PLAYER_ENTERING_WORLD has come: the class and the settings are known
local lastAmount   -- for the diagnostic log only: whether an amount can be read once the fight is over
C.MAIN_HAND = Enum and Enum.PlayerSwingType and Enum.PlayerSwingType.MainHand or 0

function ns.InGroup()
    local grouped = IsInGroup()
    return Plain(grouped) and grouped == true
end

-- Whether a shaman is in the player's group, who can put Windfury Totem down. What cannot be read
-- (a client without these calls, a secret answer) is taken for yes, as before this was asked.
do
    local classes = { [1] = "WARRIOR", [2] = "PALADIN", [3] = "HUNTER", [4] = "ROGUE",
        [5] = "PRIEST", [7] = "SHAMAN", [8] = "MAGE", [9] = "WARLOCK", [11] = "DRUID" }
    local ids = {}
    for id, class in pairs(classes) do ids[class] = id end
    function ns.HojClass(token, id)
        local byID = Plain(id) and type(id) == "number" and classes[id]
        if Plain(token) and type(token) == "string" and ids[token] then
            if byID and byID ~= token then return nil end
            return token
        end
        return byID or nil
    end
end

C.RAID_UNITS = {}
for i = 1, 40 do C.RAID_UNITS[i] = "raid" .. i end
C.PARTY_UNITS = { "party1", "party2", "party3", "party4" }
C.HOJ_EVENTS = {
    PLAYER_SWING = true, PLAYER_EQUIPMENT_CHANGED = true, PLAYER_ENTERING_WORLD = true,
    UNIT_SPELLCAST_SUCCEEDED = true, SPELL_UPDATE_COOLDOWN = true,
}
C.SPELL_MISS_EVENTS = {
    SPELL_MISSED = true, SPELL_MISSED_DODGE = true, SPELL_MISSED_PARRY = true, SPELL_MISSED_MISS = true,
    SPELL_MISSED_BLOCK = true, SPELL_MISSED_IMMUNE = true, SPELL_MISSED_EVADE = true,
    SPELL_MISSED_DEFLECT = true, SPELL_MISSED_ABSORB = true, SPELL_MISSED_RESIST = true, SPELL_MISSED_REFLECT = true,
}

local GroupHasShaman, ForgetShamanCache
do
    local sRev, sUnitApi, sNumApi, sRaidApi = 0, nil, nil, nil
    local sKnownTrue, sKnownFalse
    function ForgetShamanCache()
        sRev = sRev + 1
        sKnownTrue, sKnownFalse = nil, nil
    end
    function GroupHasShaman(unknownIsPossible)
        if not (GetNumGroupMembers and IsInRaid) then return true end
        local uFn, nFn, rFn = UnitClass, GetNumGroupMembers, IsInRaid
        if uFn ~= sUnitApi or nFn ~= sNumApi or rFn ~= sRaidApi then
            sUnitApi, sNumApi, sRaidApi = uFn, nFn, rFn
            sKnownTrue, sKnownFalse = nil, nil
        end
        local cached = unknownIsPossible and sKnownTrue or sKnownFalse
        if cached ~= nil then return cached end
        local okCount, count = pcall(nFn)
        local okRaid, raid = pcall(rFn)
        if not (okCount and okRaid and Plain(count) and Plain(raid) and type(count) == "number") then return true end
        if unknownIsPossible and (type(raid) ~= "boolean" or count ~= math.floor(count) or count < 1 or count > 40
            or (not raid and (count < 2 or count > 5))) then return true end
        local units = raid == true and C.RAID_UNITS or C.PARTY_UNITS
        local res = false
        for i = 1, raid == true and count or count - 1 do
            local ok, _, class, id = pcall(uFn, units[i])
            if unknownIsPossible then class = ns.HojClass(class, id) end
            if not (ok and Plain(class)) or (unknownIsPossible and (type(class) ~= "string" or class == "")) then
                res = true; break
            end
            if class == "SHAMAN" then res = true; break end
        end
        if unknownIsPossible then sKnownTrue = res else sKnownFalse = res end
        return res
    end
end

-- Whether the main hand carries an imbue. On Forever a shaman's imbues and a rogue's poisons are
-- Enum.ItemEnchantType.Imbue, oils and stones Temporary, and a weapon can carry one of each
-- (EllesmereUI's EUI_UnitFrames_ForeverImbues.lua). What cannot be read counts as yes.
local function MainHandImbued()
    local imbue = Enum and Enum.ItemEnchantType and Enum.ItemEnchantType.Imbue
    if not (imbue and ns.ReadWeaponEnchants) then return true end
    local w = ns.ReadWeaponEnchants(nil, true)
    if not w or w.legacy then return true end
    return w.mh.imbue.has == true
end

-- Safe class token helper; keeps archive-overlay tests working even when an older Core.lua is loaded.
local function PlayerClass()
    return ns.PlayerClass()
end

-- Whether an extra attack is most likely Windfury: the totem needs a group with a shaman, the
-- imbue a shaman.
function ns.WindfuryLikely(unknownIsPossible)
    local ok, _, class, id = pcall(UnitClass, "player")
    if not ok then
        if unknownIsPossible then return true end
        class, id = nil, nil
    end
    if unknownIsPossible then class = ns.HojClass(class, id) end
    -- The shaman can use their own totem without a weapon imbue or a group. This only
    -- prepares the event/line path; the actual proc still has to authorize an amount.
    if not Plain(class) or type(class) ~= "string" or class == "" then
        if unknownIsPossible then return true end
    elseif class == "SHAMAN" then return true end
    local gok, grouped = pcall(IsInGroup)
    if not gok or not Plain(grouped) or type(grouped) ~= "boolean" then return unknownIsPossible == true end
    return grouped and GroupHasShaman(unknownIsPossible)
end

-- Either the signals or the absence of a source must cover the whole strike.
-- Leaving a shaman's group never fills a gap in the earlier signal history.
local hojCoverage = {}
function ns.HojCoveredSince()
    if hojCoverage.loading or not ns.registered.LOADING_SCREEN_ENABLED or not ns.registered.LOADING_SCREEN_DISABLED
        or not ns.registered.PLAYER_SWING or not ns.registered.PLAYER_EQUIPMENT_CHANGED then
        hojCoverage.listeningSince, hojCoverage.sourceAbsentSince = nil, nil
        return D.HojCoverage(ns.Now(), nil)
    end
    local now, reg = ns.Now(), ns.registered
    local readable, possible = pcall(ns.WindfuryLikely, true)
    if possible then hojCoverage.hadSource = true end
    local absent = reg.GROUP_ROSTER_UPDATE and readable and not possible
    if absent and hojCoverage.hadSource then
        absent = ns.HojTotemGone()
        if absent then hojCoverage.hadSource = nil end
    end
    if absent then
        hojCoverage.sourceAbsentSince = hojCoverage.sourceAbsentSince or now
    else
        hojCoverage.sourceAbsentSince = nil
    end
    if ns.eventsReady and ns.db and ns.ProcListening("windfury") and reg.SPELL_UPDATE_COOLDOWN and reg.UNIT_SPELLCAST_SUCCEEDED then
        -- Starting to listen before a shaman joins covers the formerly source-free period too.
        hojCoverage.listeningSince = hojCoverage.listeningSince or hojCoverage.sourceAbsentSince or now
    else
        hojCoverage.listeningSince = nil
    end
    local since = hojCoverage.listeningSince or hojCoverage.sourceAbsentSince
    if hojCoverage.listeningSince and hojCoverage.sourceAbsentSince then
        since = math.min(hojCoverage.listeningSince, hojCoverage.sourceAbsentSince)
    end
    return D.HojCoverage(now, since)
end

-- Whether a shaman's main hand can have Windfury Weapon on it (Detect.lua, WeaponStrike).
function ns.WeaponImbued()
    return ns.wfAmounts == true and MainHandImbued()
end

-- A spell's name in the client's language. Asked on every cast and cooldown callback, often for the
-- same few dozen IDs (AttackKind alone compares a cast with some seventy of them), so a readable name
-- is kept per ID: names do not change in a session. Kept only for the client call that told it (a test's
-- pretend client may name spells otherwise); after world entry missing IDs are negatively cached as false
-- until API swap or world re-entry so nonexistent spell IDs never re-pcall on every event.
local SpellName, ClearSpellNameMisses
do
    local spellNames, spellNamesBy = {}, nil
    function ClearSpellNameMisses()
        for id, v in pairs(spellNames) do
            if v == false then spellNames[id] = nil end
        end
    end
    function SpellName(id)
        local get = C_Spell.GetSpellName
        local cacheable = Plain(id) and type(id) == "number"
        if cacheable then
            if spellNamesBy ~= get then spellNames, spellNamesBy = {}, get end
            local known = spellNames[id]
            if known ~= nil then return known or nil end
        end
        local ok, name = pcall(get, id)
        if ok and Plain(name) then
            if type(name) == "string" then
                if cacheable then spellNames[id] = name end
                return name
            elseif cacheable and entered then
                spellNames[id] = false
            end
        end
    end
end

-- These attacks replace the next white swing. Match all ranks in the client's
-- language; an arbitrary instant physical spell must never claim the extra line.
local AttackKind
do
    local NEXT_SWING_IDS = { 78, 845, 6807, 2973 } -- Heroic Strike, Cleave, Maul, Raptor Strike
    local INSTANT_MELEE_IDS = { 1752, 16511, 6572, 2098 } -- Sinister Strike, Hemorrhage, Revenge, Eviscerate
    -- Melee abilities and paladin strikes/Judgement that can trigger Windfury Totem.
    -- Matching by spell ID or localized name covers all ranks while ensuring non-melee casts
    -- (heals, blessings, dispels, auras, racials, Charge, trinkets, potions) never re-arm
    -- duplicate Windfury Totem callbacks.
    -- Forever's own melee strikes trigger it too (Blizzard's November 2026 hotfix: "activated by all
    -- melee abilities"; wowsims/forever c83d90c, each a ProcMaskMeleeMHSpecial with a defense type):
    -- Spearing Strike 1310222, Mutilate 399956, Primal Bite 407995, Lacerate 1328617, Strider Kick 1317257,
    -- and Shank 1329283/1329549 (since Forever hotfix push 114281; wowsims/forever PR #1273:
    -- triggers Windfury Totem like a main-hand melee ability). Shield Slam (23922) and Shield Bash (72)
    -- were removed as Windfury Totem triggers by a November 2026 hotfix.
    local TOTEM_TRIGGER_IDS = {
        -- Paladin
        5569, 35395, 20271,
        -- Warrior (includes Slam, Pummel, Rend, Mocking Blow, Disarm, Intercept, Devastate, Spearing Strike)
        23881, 23892, 23893, 23894, 12294, 1680, 7384, 5308, 7386, 1715, 1464, 6552, 772, 694, 676, 20252,
        12809, 20243, 34428, 1310222,
        -- Rogue (includes Kick, Expose Armor, Shiv, Mutilate, Envenom, Shank)
        53, 8676, 1776, 408, 1943, 703, 14278, 14251, 1833, 1766, 8647, 5938, 1329, 32645, 399956,
        1329283, 1329549,
        -- Hunter (includes Counterattack, Strider Kick)
        2974, 1495, 19306, 1317257,
        -- Druid (includes Rip, Ravage, Pounce, Bash, Mangle, Lacerate, Maim, Primal Bite)
        1082, 5221, 1822, 1079, 22568, 779, 6785, 9005, 5211, 33876, 33878, 33745, 22570, 1328617, 407995,
    }
    local BY_ID = { [17364] = { "stormstrike", nil, true } }
    local ALL_IDS = { 17364 }
    for _, first in ipairs(NEXT_SWING_IDS) do
        BY_ID[first] = { "nextswing", first ~= 2973 and "replacement" or nil, true }
        ALL_IDS[#ALL_IDS + 1] = first
    end
    for _, first in ipairs(INSTANT_MELEE_IDS) do
        BY_ID[first] = { "instant", "instant", true }
        ALL_IDS[#ALL_IDS + 1] = first
    end
    for _, first in ipairs(TOTEM_TRIGGER_IDS) do
        if not BY_ID[first] then
            BY_ID[first] = { nil, nil, true }
            ALL_IDS[#ALL_IDS + 1] = first
        end
    end
    local byName, byNameApi, byNameDone, byNameEntered = {}, nil, false, false
    local function EnsureNames()
        local get = C_Spell and C_Spell.GetSpellName
        if get ~= byNameApi then byName, byNameApi, byNameDone, byNameEntered = {}, get, false, false end
        if byNameDone and (byNameEntered or not entered) then return end
        local all = true
        for i = 1, #ALL_IDS do
            local first = ALL_IDS[i]
            local n = SpellName(first)
            if n then
                if not byName[n] then byName[n] = BY_ID[first] end
            else
                all = false
            end
        end
        byNameEntered = entered
        byNameDone = all or entered
    end
    function AttackKind(id, name)
        local hit = BY_ID[id]
        if hit then return hit[1], hit[2], hit[3] end
        if name then
            EnsureNames()
            local nh = byName[name]
            if nh then return nh[1], nh[2], nh[3] end
        end
    end
end

-- The Totem trigger catalog includes the melee strikes of these classes.
-- Judgement also triggers Windfury on Forever, but can be cast at range.
local function NoteMeleeCast(id, name, trigger)
    if trigger and ns.MeleeRange and id ~= 20271 and (not name or name ~= SpellName(20271)) then
        ns.MeleeRange.OnSwing()
    end
end

-- wowsims/forever, generated proto/paladin.proto: unsealed_wrath's talent_spell_id is 1310735.
-- Forever exposes the active talents through C_ClassTalents/C_Traits (also used by
-- EllesmereUI's ClassicTalents). Resolve its active definition/rank, with its localized name
-- as a fallback for another rank. Only a found, readable rank of zero proves absence; missing
-- APIs, secret values, or an unresolved localized name leave it unknown and keep Echo required.
C.WRATH_TALENT = 1310735
local function TalentTable(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, value = pcall(f, ...)
    if ok and Plain(value) and type(value) == "table" then return value end
end

-- Forever (Camelot, Blizzard_PlayerSpells/Camelot/ClassTalents/Blizzard_ClassTalentsFrame.lua:111-121, 183)
-- binds each Dual-Spec group to its own CamelotCombat config via C_SpecializationInfo.GetCombatConfigIDForSpecGroup;
-- C_ClassTalents.GetActiveConfigID can be nil or lag on spec-group switches. Resolve the active spec group first,
-- then fall back to C_ClassTalents.GetActiveConfigID.
local function ActiveTalentConfigID()
    local cs = _G.C_SpecializationInfo
    if cs and type(cs.GetActiveSpecGroup) == "function" and type(cs.GetCombatConfigIDForSpecGroup) == "function" then
        local okG, grp = pcall(cs.GetActiveSpecGroup)
        if okG and Plain(grp) and type(grp) == "number" and grp >= 1 then
            local okS, cid = pcall(cs.GetCombatConfigIDForSpecGroup, grp)
            if okS and Plain(cid) and type(cid) == "number" and cid > 0 then
                return cid, "sg" .. tostring(grp)
            end
        end
    end
    local ct = _G.C_ClassTalents
    if ct and type(ct.GetActiveConfigID) == "function" then
        local okC, cid = pcall(ct.GetActiveConfigID)
        if okC and Plain(cid) and type(cid) == "number" and cid > 0 then
            return cid, "ct"
        end
    end
    return nil, nil
end
ns.ActiveTalentConfigID = ActiveTalentConfigID

-- Zero is a readable absence. An undecided choice, a protected field or
-- a mismatch with the committed rank cannot prove that a talent is absent.
local function EntryRank(node, entryID, committed)
    if not (Plain(node.activeRank) and type(node.activeRank) == "number" and Plain(node.activeEntry)) then return nil end
    local active, rank = node.activeEntry, node.activeRank
    if rank < 0 then return nil end
    if committed and active ~= nil then
        if type(active) ~= "table" or not Plain(active.rank) then return nil end
        if active.rank ~= nil and (type(active.rank) ~= "number" or active.rank ~= rank) then return nil end
    end
    if rank > 0 then
        if not (type(active) == "table" and Plain(active.entryID)) then return nil end
        if active.entryID == entryID then return rank end
        if committed then return nil end
    end
    return 0
end

-- A single query stops at its first conclusive match. A profile instead
-- reads one ordered list of (id, localized name, rank) triples. Nothing
-- survives the call to Refresh, including a failed or partial tree read.
local function ReadTalentTree(committed, scan, talentID, name)
    local traits = _G.C_Traits
    if not traits then return nil end
    local configID = ActiveTalentConfigID()
    if not configID then return nil end
    if committed then
        if type(traits.ConfigHasStagedChanges) ~= "function" then return nil end
        local read, staged = pcall(traits.ConfigHasStagedChanges, configID)
        if not (read and Plain(staged) and staged == false) then return nil end
    end
    local config = TalentTable(traits.GetConfigInfo, configID)
    if not (config and Plain(config.treeIDs) and type(config.treeIDs) == "table") then return nil end
    local found = false
    for _, treeID in ipairs(config.treeIDs) do
        if not Plain(treeID) then return nil end
        local nodes = TalentTable(traits.GetTreeNodes, treeID)
        if not nodes then return nil end
        for _, nodeID in ipairs(nodes) do
            if not Plain(nodeID) then return nil end
            local node = TalentTable(traits.GetNodeInfo, configID, nodeID)
            if not (node and Plain(node.entryIDs) and type(node.entryIDs) == "table") then return nil end
            for _, entryID in ipairs(node.entryIDs) do
                if not Plain(entryID) then return nil end
                local entry = TalentTable(traits.GetEntryInfo, configID, entryID)
                if not (entry and Plain(entry.definitionID)) then return nil end
                local def = TalentTable(traits.GetDefinitionInfo, entry.definitionID)
                if not (def and Plain(def.spellID)) then return nil end
                if scan then
                    local i = #scan
                    scan[i + 1] = def.spellID or false
                    scan[i + 2] = SpellName(def.spellID) or false
                    scan[i + 3] = EntryRank(node, entryID, committed) or false
                elseif def.spellID == talentID or (name and SpellName(def.spellID) == name) then
                    local rank = EntryRank(node, entryID, committed)
                    if not rank then return nil end
                    if rank > 0 then return true, rank end
                    found = true
                end
            end
        end
    end
    if scan then scan.complete = true end
    if found then return false end
end

local function TalentKnown(talentID, fallbackName, committed, scan)
    if scan and not scan.read then
        scan.read = true
        ReadTalentTree(committed, scan)
    end
    if scan and #scan == 0 then return nil end
    local name = SpellName(talentID)
    if not name and fallbackName then
        local spell = TalentTable(C_Spell.GetSpellInfo, fallbackName)
        if spell and Plain(spell.name) and type(spell.name) == "string" then name = spell.name
        elseif GetLocale() == "enUS" or GetLocale() == "enGB" then name = fallbackName end
    end
    if not scan then return ReadTalentTree(committed, nil, talentID, name) end
    local found = false
    for i = 1, #scan, 3 do
        if scan[i] == talentID or (name and scan[i + 1] == name) then
            local rank = scan[i + 2]
            if not rank then return nil end
            if rank > 0 then return true, rank end
            found = true
        end
    end
    -- If a later node was unavailable the original visitor would already
    -- have returned a learned rank, but never a tentative negative.
    if found and scan.complete then return false end
end

local eyeKnown
-- Eye for an Eye on Forever (wowsims/forever e855db5, talents_retribution.go): every critical strike
-- taken reflects Holy damage to the attacker at once, nothing else does. Learned, it is a risk only
-- around such a hit, or around one of the player's own hits that cannot be read, and throughout
-- where those hits are not heard (with the talent no seal cards showed).
C.EYE_LAG = 0.4
C.EYE_FRAME = 0.02 -- its hit and the strike's report: the same frame (Detect's SAME_FRAME)
local eye = { at = { false, false, false, false }, why = {}, used = {}, next = 1 }
local playerHitsHeard = false
local function EyeTaken(why)
    local i = eye.next
    eye.at[i], eye.why[i], eye.used[i] = ns.Now(), why, false
    eye.next = i % #eye.at + 1
    return i
end
-- A Holy hit now: Eye for an Eye's, by a strike taken in its frame that has not had its hit yet.
function ns.EyeTake(now)
    if eyeKnown == false then return false end
    local at, used = eye.at, eye.used
    for i = 1, #at do
        local t = at[i]
        if t and not used[i] and math.abs(now - t) <= C.EYE_FRAME then
            used[i] = true
            return true
        end
    end
    return false
end
-- Why Eye for an Eye can have put a Holy hit between from and to (times; both default to now):
-- "eye?" talent unknown, "eye-" the player's own hits not heard, "eye" a critical strike taken,
-- "eye~" an unreadable hit taken; nil where it cannot.
local function EyeWhy(from, to)
    if eyeKnown == false then return nil end
    if eyeKnown == nil then return "eye?" end
    if not playerHitsHeard then return "eye-" end
    local now = ns.Now()
    from, to = (from or now) - C.EYE_LAG, (to or now) + C.EYE_LAG
    local at, why = eye.at, eye.why
    for i = 1, #at do
        local t = at[i]
        if t and t >= from and t <= to then return why[i] end
    end
    return nil
end
ns.EyeWhy = EyeWhy
local function ReadWrath(scan)
    if inCombat or InCombatLockdown() then return end
    local was = ns.wrathKnown
    if ns.sealClass then
        -- A complete committed profile can answer both questions here.
        -- Wrath also accepts uncommitted choices, so keep its own reader
        -- when the stricter profile does not give a definite answer.
        if not (scan and scan.complete) then scan = nil end
        local w
        if scan then w = TalentKnown(C.WRATH_TALENT, "Unsealed Wrath", true, scan) end
        if w == nil then w = TalentKnown(C.WRATH_TALENT, "Unsealed Wrath") end
        ns.wrathKnown = w
        D.OnWrathKnown(w)
        eyeKnown = TalentKnown(9799, "Eye for an Eye", true, scan)
    else ns.wrathKnown = false; D.OnWrathKnown(false); eyeKnown = nil end
    -- The twist tile is Unsealed Wrath's (Core.lua ns.TwistOn): a respec into or out of it shows or hides the tile, its
    -- seal display and mover at once, whichever of the talent events came first (Specs.lua S.Refresh does the same).
    if ns.sealClass and was ~= ns.wrathKnown and ns.db then
        if ns.Twist and ns.Twist.Apply then pcall(ns.Twist.Apply) end
        if ns.unlocked and ns.Twist and ns.Twist.SetUnlocked then pcall(ns.Twist.SetUnlocked, true) end
        if ns.Hammer and ns.Hammer.Update then pcall(ns.Hammer.Update) end
        if ns.OptionsChanged then pcall(ns.OptionsChanged) end
    end
end
ns.ReadWrath = ReadWrath

local PlayerKnows = ns.PlayerKnows
-- The spec features (Specs.lua) read talents the same way, out of combat (known spells: ns.PlayerKnows, Core.lua).
ns.TalentKnown = TalentKnown

-- The totem's name in the client's language, from the procs known to be its (never the weapon's own
-- name, never an empty one).
C.TOTEM_NAME_IDS = { C.TOTEM_NAMED, 10608, 8516 }
local function TotemName()
    if totemName then return totemName end
    windfuryName = windfuryName or SpellName(C.WINDFURY_NAMED)
    for i = 1, #C.TOTEM_NAME_IDS do
        local name = SpellName(C.TOTEM_NAME_IDS[i])
        if name and name ~= "" and name ~= windfuryName then
            totemName = name
            return name
        end
    end
end

-- The Forever totem grants a raid aura. After a possible source leaves, a
-- readable absent aura can establish a new source-free interval. If the
-- client conceals it, HoJ still has the independent callback observation.
function ns.HojTotemGone()
    local read = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    local name = TotemName()
    if not read or not name then return false end
    local ok, aura = pcall(read, "player", name, "HELPFUL")
    return ok and Plain(aura) and aura == nil
end

-- Whether a cooldown event names Windfury Totem's proc, of any rank (TOTEM_NAMED above). Assumed:
-- a proc comes with no cast of the player's of its own ID (none in the recordings: 57 events of
-- 10608 and 10610, no spellcast); one that did would never count here.
local function TotemProc(id, now)
    local cast = castAtId[id]
    if cast and now - cast >= 0 and now - cast <= C.CAST_SAME then return false end
    local named = totemNamed[id]
    if named == nil then
        local name, totem = SpellName(id), TotemName()
        -- Names not to be had (yet): the known ranks, and asked again next time.
        if not (totem and name) then return C.TOTEM_IDS[id] == true end
        named = name == totem
        totemNamed[id] = named
    end
    if not named then return false end
    -- Only a shaman can put the totem down, and only a shaman's spells are asked after: the client
    -- may count a granted proc among a player's spells (C_SpellBook.IsSpellKnown's own notes).
    if PlayerClass() ~= "SHAMAN" then return true end
    local known = PlayerKnows(id)
    if known == nil then return C.TOTEM_IDS[id] == true end
    return not known
end
ns.TotemProc = TotemProc

-- Whether a cooldown event names Windfury Weapon's proc by its name, of an ID not known yet (a rank
-- to come, one of Forever's own): every spell of the weapon's is called "Windfury Weapon" on
-- Forever, its known proc 439440 too (WINDFURY_CD), and every proc in the server logs
-- was 439440, whatever the rank. Never the imbue's ranks or a spell of the shaman's own (putting the
-- imbue on, TotemProc above), nor one just cast; a shaman's only, and where the client cannot say
-- what the shaman has, none. Taken only with a main hand swing in its frame (D.OnWindfuryCooldown).
local weaponNamed = {}   -- spell ID -> whether its name is the weapon's
local function WeaponProc(id, now)
    if (check.class and check.class ~= "SHAMAN") or (not check.class and PlayerClass() ~= "SHAMAN") then return false end
    if id == 439441 or C.WINDFURY_CD[id] or C.IMBUE_IDS[id] then return false end -- no off-hand imbue on Forever
    local cast = castAtId[id]
    if cast and now - cast >= 0 and now - cast <= C.CAST_SAME then return false end
    local named = weaponNamed[id]
    if named == nil then
        windfuryName = windfuryName or SpellName(C.WINDFURY_NAMED)
        local name = SpellName(id)
        if not (windfuryName and name) then return false end
        named = name == windfuryName
        weaponNamed[id] = named
    end
    if not named then return false end
    return PlayerKnows(id) == false
end

local function SpellIcon(id)
    local ok, icon = pcall(C_Spell.GetSpellTexture, id)
    if ok and Plain(icon) and icon then return icon end
end

local function BuildSeals()
    for i = 1, #C.SEAL_IDS do
        local id = C.SEAL_IDS[i]
        local name = SpellName(id)
        if name and not ns.sealByName[name] then
            ns.sealByName[name] = { name = name, icon = SpellIcon(id), chance = id == C.CHANCE_SEAL, always = C.ALWAYS_SEALS[id], echo = C.SEAL_ECHO[id] }
        end
    end
    windfuryName = windfuryName or SpellName(C.WINDFURY_NAMED)
    ns.previewIcon, ns.previewRest = SpellIcon(C.PREVIEW_SEAL), SpellIcon(C.PREVIEW_REST)
end

-- Out of combat the player's auras can be read: the seal that is up, before any is cast in combat.
local function ReadSeal()
    if inCombat or not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return end
    for name, seal in pairs(ns.sealByName) do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
        if ok and aura and Plain(aura) then
            D.OnSpellcast(ns.Now(), seal, false, false)
            return
        end
    end
end

-- What the reminder at the start of a fight needs (Twist.CombatHint): whether a seal and a blessing
-- are on the player. Read out of combat, and the moment a fight starts while auras can still be
-- read; in a fight they are secret and the last reading stands. nil: not known, which warns of
-- nothing. Any blessing counts, whoever cast it. Blessings by their first rank and their greater
-- form, matched by name as the seals are, so that every rank is one; a blessing this client has no
-- name for is left out.
C.BLESSING_IDS = { 19740, 19742, 20217, 1038, 19977, 20911, 25782, 25894, 25898, 25895, 25890, 25899 }
ns.buffs = {}

-- Whether the player's auras can be read now: the client says so, and the first one is no secret.
local function AurasReadable()
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, secret = pcall(C_Secrets.ShouldAurasBeSecret)
        if not ok or not Plain(secret) or secret ~= false then return false end
    end
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", 1, "HELPFUL")
        if not ok or not Plain(aura) then return false end
        if type(aura) == "table" and not Plain(aura.spellId) then return false end
    end
    return true
end

local ReadBuffs
do
    local blessingNames = {}
    -- true or false, or nil when there is nothing to look for or an answer could not be read.
    local function HasAnyOf(names)
        if not next(names) then return nil end
        for name in pairs(names) do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
            if not ok or not Plain(aura) then return nil end
            if aura then return true end
        end
        return false
    end

    function ReadBuffs()
        if not (ns.sealClass and ns.db.combatHint and C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return end
        if not AurasReadable() then return end
        -- The names may not be there yet in the first moments after login: asked again until they are.
        if not next(blessingNames) then
            for i = 1, #C.BLESSING_IDS do
                local name = SpellName(C.BLESSING_IDS[i])
                if name then blessingNames[name] = true end
            end
        end
        local seal, blessing = HasAnyOf(ns.sealByName), HasAnyOf(blessingNames)
        if seal ~= nil then ns.buffs.seal = seal end
        if blessing ~= nil then ns.buffs.blessing = blessing end
        if not inCombat and ns.Twist and ns.Twist.SyncBlessingOOC then pcall(ns.Twist.SyncBlessingOOC) end
    end
    ns.ReadBuffs = ReadBuffs
end

-- The spells whose cooldown event names a seal's hit, by what they are: "C" (Command), "R"
-- (Righteousness), false (anything else). A rank has a spell of its own for its hit (25741 came
-- after 25736 in one session), so another is told by its name, unless it was cast:
-- the seal being cast has the seal's name too, and its event comes after its spellcast.
local sealHit = { [20424] = "C", [25736] = "R" }

local function SealHit(id)
    local kind = sealHit[id]
    if kind ~= nil then return kind end
    local name = SpellName(id)
    if not name then return false end   -- not kept: the name may come later
    local seal = ns.sealByName[name]
    kind = (seal and seal.chance and "C") or (seal and seal.always and "R") or false
    -- A spell of the seal's name that the player has in the spellbook is the seal to be cast, not its
    -- hit: its callback can come before its spellcast the first time.
    if kind and PlayerKnows(id) == true then kind = false end
    sealHit[id] = kind
    return kind
end
ns.SealHitKind = SealHit
function ns.SealHitSource(id)
    -- Preserve the concrete seal too: Righteousness, Fury and Martyrdom
    -- share a broad family but cannot exchange their damage amounts.
    local name = SpellName(id == 20424 and 20375 or id == 25736 and 20154 or id)
    return name and ns.sealByName[name] or nil
end

-- Whether a cast of the player's is Windfury's proc (WINDFURY_IDS above). The imbue's ranks never
-- are; the known proc IDs always, as before. By the weapon's name, for a shaman, only a spell the
-- client says for certain the player does not have, with a main hand swing in its moment: another
-- spell of the name (461636, 439431: what they are is not known) put on the weapon is no proc
-- either. Other classes have no Windfury Weapon to put on, and their
-- spellbook is not asked (TotemProc: a granted proc may be listed as known there).
local function WindfuryCast(id, name)
    if C.IMBUE_IDS[id] or id == 439441 then return false end -- no off-hand weapon on Forever
    if C.WINDFURY_IDS[id] or C.TOTEM_IDS[id] then return true end
    if not (name ~= nil and name == windfuryName) then return false end
    if PlayerClass() ~= "SHAMAN" then return true end
    return PlayerKnows(id) == false and D.MainSwingNear(ns.Now())
end
ns.WindfuryCast = WindfuryCast

-- A paladin's spells whose own Holy hit comes at once with the cast, by name (every rank shares it):
-- Holy Strike, Judgement, Exorcism, Hammer of Wrath, Holy Shock, Holy Wrath (Detect.lua, holyCastAt).
-- A name the client cannot give yet is asked again; a spell not among them (Cleanse) is none.
C.HOLY_HIT_IDS = { 5569, 35395, 20271, 879, 24275, 20473, 2812 }
-- A nonmatching name is not evidence of harmlessness. Only these non-damaging
-- families may bypass the unknown-cast guard (all ranks share their localized name).
C.HARMLESS_IDS = { 853, 4987, 1152, 1044, 1022, 6940, 19740, 19742, 20216, 20217,
    25782, 25894, 25898, 635, 19750, 633, 20066 }
local HolyHitNamed
do
    local holyHitNames, holyHitDone, holyHitEntered
    function HolyHitNamed(name)
        local get = C_Spell and C_Spell.GetSpellName
        if not holyHitNames or holyHitNames._api ~= get or (not holyHitDone and entered and not holyHitEntered) then
            local names = (holyHitNames and holyHitNames._api == get) and holyHitNames or { _api = get, _harmless = {} }
            local harmless = names._harmless
            local complete = true
            for i = 1, #C.HOLY_HIT_IDS do
                local n = SpellName(C.HOLY_HIT_IDS[i])
                if n then names[n] = true else complete = false end
            end
            for i = 1, #C.HARMLESS_IDS do
                local n = SpellName(C.HARMLESS_IDS[i])
                if n then harmless[n] = true else complete = false end
            end
            holyHitNames = names
            holyHitEntered = entered
            holyHitDone = complete or entered
        end
        if holyHitNames[name] then return true end
        if holyHitNames._harmless[name] then return false end
        return nil
    end
end

C.HOLY_SHIELD_IDS = { [20925]=true, [20927]=true, [20928]=true, [1239570]=true }
C.REACTIVE_AURAS = { 20925, 20911, 25899 }
local reactiveEquipmentAt, reactiveClearAt
-- Public Forever spelldata at 1.60.1.71346 / wowsims/forever 362ce26: pure Holy proc items,
-- a mixed-school pair (also rejected by the seal school check), and the Scarlet four-piece.
-- A proc need not have a cast event. Never infer absence from missing procs.
C.HOLY_ITEMS = { [754]=true,[867]=true,[3416]=true,[5028]=true,[6953]=true,
    [7726]=true,[10758]=true,[13382]=true,[267369]=true,[276419]=true,[280206]=true }
C.SCARLET_ITEMS = { [10328]=true,[10329]=true,[10330]=true,[10331]=true,[10332]=true,[10333]=true }
local gear = { pending = false, rTries = 0, tTries = 0, seq = 0 }
local EquipSignature, HolyGearClear
do
    -- What is worn, as plain numbers: every slot's item and both weapons' permanent enchant; nil where
    -- any of it cannot be read. Equal to the one taken with the last gear proof: that proof still holds.
    function EquipSignature()
        local inventory, link = _G.GetInventoryItemID, _G.GetInventoryItemLink
        if type(inventory) ~= "function" or type(link) ~= "function" then return nil end
        local parts = {}
        for slot = 1, 18 do
            local ok, id = pcall(inventory, "player", slot)
            if not ok or not Plain(id) or (id ~= nil and type(id) ~= "number") then return nil end
            parts[#parts + 1] = tostring(id or 0)
            if (slot == 16 or slot == 17) and id then
                local read, text = pcall(link, "player", slot)
                if not read or not Plain(text) or type(text) ~= "string" then return nil end
                local item, enchant = text:match("|Hitem:(%d+):(%d*):")
                if tonumber(item) ~= id then return nil end
                parts[#parts + 1] = enchant ~= "" and enchant or "0"
            end
        end
        return table.concat(parts, ",")
    end

    local function HolyGearRead()
        if gear.clear ~= nil then return gear.clear end
        if inCombat or InCombatLockdown() then return nil, "c" end
        local now = ns.Now()
        if gear.checked and now - gear.checked < 0.5 then return nil, gear.why end
        gear.checked = now
        local inventory, link = _G.GetInventoryItemID, _G.GetInventoryItemLink
        if type(inventory) ~= "function" then return nil, "r" end
        local scarlet = 0
        for slot = 1, 18 do
            local ok, id = pcall(inventory, "player", slot)
            if not ok or not Plain(id) then return nil, "r" end
            if id ~= nil and id ~= 0 then
                if type(id) ~= "number" or id <= 0 then return nil, "r" end
                if C.HOLY_ITEMS[id] then gear.clear = false; return false end
                if C.SCARLET_ITEMS[id] then scarlet = scarlet + 1 end
                if slot == 16 or slot == 17 then
                    if type(link) ~= "function" then return nil, "r" end
                    local read, text = pcall(link, "player", slot)
                    if not read or not Plain(text) or type(text) ~= "string" then return nil, "r" end
                    local item, enchant = text:match("|Hitem:(%d+):(%d*):")
                    if tonumber(item) ~= id then return nil, "r" end
                    if enchant == "912" then gear.clear = false; return false end
                end
            end
        end
        if scarlet >= 4 then gear.clear = false; return false end
        -- Removing the set stops new procs, not its ten-second on-hit buff.
        -- At an unknown startup/change wait its full lifetime unless current
        -- readable aura absence proves that it has already gone.
        local absent = false
        local auraName = SpellName(1293673)
        if auraName and AurasReadable() and C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
            local read, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", auraName, "HELPFUL")
            if read and Plain(aura) and aura ~= nil then return nil, "t" end
            absent = read and Plain(aura) and aura == nil
        end
        gear.changedAt = gear.changedAt or now
        if not absent and now - gear.changedAt <= 10.4 then return nil, "t" end
        gear.clear = true
        return gear.clear
    end

    -- Out-of-combat retry when the proof stays unresolved right after combat ends (for example,
    -- transient inventory read errors, aura secrecy outlasting PLAYER_REGEN_ENABLED, or a recent
    -- gear change still inside the 10.4 s Scarlet set-buff window). Inventory errors retry shortly
    -- (rTries, up to 6x) independently of the 10.4 s Scarlet window (tTries). Generation seq lets
    -- fresh resets supersede older timers.
    local function ScheduleGearCheck()
        if gear.pending or gear.clear ~= nil or not ns.sealClass or not ns.After then return end
        if inCombat or InCombatLockdown() then return end
        local delay
        if gear.why == "r" then
            if gear.rTries >= 6 then return end
            gear.rTries = gear.rTries + 1
            delay = 0.6
        elseif gear.why == "t" and gear.changedAt then
            local rem = 10.45 - (ns.Now() - gear.changedAt)
            if gear.tTries == 0 or gear.tTries == 1 then
                -- Short retries (0.6 s, 1.2 s) catch combat-end aura secrecy before a quick next pull.
                delay = 0.6
            elseif gear.tTries == 2 then
                delay = 1.2
            elseif gear.tTries == 3 then
                delay = math.max(0.6, rem)
            else
                return
            end
            if rem > 0 and gear.tTries < 3 then delay = math.min(delay, math.max(0.6, rem)) end
            gear.tTries = gear.tTries + 1
        else
            return
        end
        local seq = gear.seq
        gear.pending = true
        ns.After(delay, function()
            if gear.seq ~= seq then return end
            gear.pending = false
            if gear.clear ~= nil or not ns.sealClass or inCombat or InCombatLockdown() then return end
            gear.checked = nil
            HolyGearClear()
        end)
    end

    function HolyGearClear()
        if gear.clear ~= nil then return gear.clear end
        local read, why = HolyGearRead()
        if read ~= nil then
            gear.sig, gear.why, gear.rTries, gear.tTries, gear.pending = EquipSignature(), nil, 0, 0, false
        elseif why == "c" or inCombat or InCombatLockdown() then
            gear.why = "c"
        elseif why == "r" then
            gear.why = "r"
            ScheduleGearCheck()
        elseif why == "t" or (gear.changedAt and ns.Now() - gear.changedAt <= 10.4) then
            gear.why = "t"
            ScheduleGearCheck()
        else
            gear.why = "r"
            ScheduleGearCheck()
        end
        return read
    end
end
-- No shield is a direct equipment fact, not an inference from class/build.
-- With a shield (or unreadable equipment), only readable absence of all known
-- reactive auras is safe. An old precombat aura snapshot cannot prove that.
-- ReactiveHolyWhy: the same, and what made it a risk, for /hc check (short, no amounts):
-- eye/eye? Eye for an Eye learned or not known, gear/gear?c|t|r a Holy item or gear not proven
-- (in a fight, just changed, unreadable), swap equipment just changed, shield? a shield with
-- auras unreadable, aura a reactive aura up, fade one just gone.
local function ReactiveHolyWhy()
    -- Eye for an Eye holds no card: its hit is taken out by its frame
    -- (ns.EyeTake, D.OnEyeStrike); a Holy projectile's settlement still minds it (EyeWhy).
    local clear = HolyGearClear()
    if clear ~= true then return true, clear == false and "gear" or ("gear?" .. (gear.why or "")) end
    if reactiveEquipmentAt and ns.Now() - reactiveEquipmentAt <= 0.4 then return true, "swap" end
    local inventory = _G.GetInventoryItemID
    if type(inventory) == "function" then
        local ok, id = pcall(inventory, "player", 17)
        if ok and Plain(id) then
            if id == nil or id == 0 then return false, nil end
            if C_Item and type(C_Item.GetItemInfoInstant) == "function" then
                local got, _, _, _, loc = pcall(C_Item.GetItemInfoInstant, id)
                if got and Plain(loc) and type(loc) == "string" and loc ~= "" and loc ~= "INVTYPE_SHIELD" then
                    return false, nil
                end
            end
        end
    end
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName and AurasReadable()) then
        reactiveClearAt = nil
        return true, "shield?"
    end
    for i = 1, #C.REACTIVE_AURAS do
        local name = SpellName(C.REACTIVE_AURAS[i])
        if not name then reactiveClearAt = nil; return true, "shield?" end
        local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
        if not ok or not Plain(aura) or aura ~= nil then reactiveClearAt = nil; return true, (ok and Plain(aura) and aura ~= nil) and "aura" or "shield?" end
    end
    -- An aura that just faded can still have an in-flight damage result. The
    -- player's aura listener invalidates this absence proof on every change.
    reactiveClearAt = reactiveClearAt or ns.Now()
    if ns.Now() - reactiveClearAt <= 0.4 then return true, "fade" end
    return false, nil
end
-- Hand of Justice: a guess by exclusion, as
-- the game tells an extra attack and how many, never its source (the log line is
-- protected in a fight, no recording has a cooldown or cast of 15601). So it is Hand of Justice only
-- where the trinket is worn and nothing else of the player's can give one: no Thrash Blade, Ironfoe or
-- Flurry Axe in hand, and Reckoning (paladin) or Sword Specialization (warrior, rogue) proven unlearned.
-- Windfury is told apart by its own signal (Detect.lua, D.HojSound). Unreadable: no.
-- Forever's names for the warrior's and rogue's talent (as Extra.lua asks them): Weaponmaster 1290261
-- (wowsims/forever proto/warrior.proto; Forever has no 12281, so the warrior's sound never came) and
-- Hack and Slash 13960.
do
    local HOJ_ITEM = 11815
    local OTHER_ITEMS = { [17705] = true, [11684] = true, [871] = true }
    local OTHER_TALENTS = { PALADIN = { 20177, "Reckoning" }, WARRIOR = { 1290261, "Weaponmaster" },
        ROGUE = { 13960, "Hack and Slash" } }
    local gearSlots = { 13, 14, 16, 17 }
    local function ReadItemName(id)
        if C_Item and type(C_Item.GetItemInfo) == "function" then
            local ok, n = pcall(C_Item.GetItemInfo, id)
            if ok and Plain(n) and type(n) == "string" and n ~= "" then return n end
        elseif type(_G.GetItemInfo) == "function" then
            local ok, n = pcall(_G.GetItemInfo, id)
            if ok and Plain(n) and type(n) == "string" and n ~= "" then return n end
        end
    end
    local function IsHojItem(id)
        if not id or id == 0 then return false end
        if id == HOJ_ITEM then return true end
        local getSpell = C_Spell and C_Spell.GetSpellName
        if type(getSpell) ~= "function" then return false end
        local ok, hojName = pcall(getSpell, 15601)
        if not (ok and Plain(hojName) and type(hojName) == "string" and hojName ~= "") then return false end
        local name = ReadItemName(id)
        return name ~= nil and name == hojName
    end
    local function EligibleGear()
        local inventory = _G.GetInventoryItemID
        if type(inventory) ~= "function" then return false end
        local worn = false
        for i = 1, #gearSlots do
            local slot = gearSlots[i]
            local ok, id = pcall(inventory, "player", slot)
            if not ok or not Plain(id) or (id ~= nil and type(id) ~= "number") then return false end
            if slot <= 14 and IsHojItem(id) then worn = true end
            if (slot == 14 and not worn) or (id and OTHER_ITEMS[id]) then return false end
        end
        return worn
    end
    local eligibleGear
    function ns.RefreshHojGear(changed)
        local eligible = EligibleGear()
        -- A swap can follow an instant attack without any reported PLAYER_SWING.
        -- Remember when competing gear was last present, also if sound was then off.
        if not eligible or (changed and eligibleGear ~= true) then ns.hojOtherSwing = ns.Now() end
        eligibleGear = eligible
        return eligible
    end
    function ns.ObserveHoj(event, first, base, spell)
        local paused = ns.eventsReady == false
        if event == "PLAYER_SWING" then
            if eligibleGear == nil then ns.RefreshHojGear()
            elseif eligibleGear == false then ns.hojOtherSwing = ns.Now() end
            return
        elseif event == "PLAYER_EQUIPMENT_CHANGED" then
            if not Plain(first) or type(first) ~= "number" or first == 13 or first == 14 or first == 16 or first == 17 then
                ns.RefreshHojGear(true)
            end
            return
        elseif event == "PLAYER_ENTERING_WORLD" then
            ns.RefreshHojGear()
            return
        end
        local id
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            id = spell
            -- A delivered weapon-proc cast vetoes HoJ even without a white swing.
            -- The independent public card still needs its normal confirmation.
            if Plain(id) and id == C.WEAPON_PROC then D.HojWindfury(ns.Now()); return end
        elseif event == "SPELL_UPDATE_COOLDOWN" then
            id = first
            -- Blizzard defines a plain nil spellID as a refresh of all cooldowns.
            if Plain(id) and id == nil then return end
            if Plain(base) and type(base) == "number" and C.WINDFURY_CD[base] then
                D.HojWindfury(ns.Now())
                return
            end
        else return end
        if not Plain(id) or type(id) ~= "number" then
            -- The callbacks arrived, but their identity cannot exclude Windfury. A group
            -- known to have no source keeps its independent evidence.
            local now = ns.Now()
            if hojCoverage.listeningSince then hojCoverage.listeningSince = now end
            if ns.db and ns.db.sndHoJ ~= "none" then ns.HojCoveredSince() end
        elseif paused then
            local now = ns.Now()
            local windfury
            if event == "SPELL_UPDATE_COOLDOWN" then
                windfury = C.WINDFURY_CD[id] or TotemProc(id, now) or WeaponProc(id, now)
            else
                windfury = WindfuryCast(id, SpellName(id))
            end
            if windfury then D.HojWindfury(now) end
        end
    end
    function ns.HojOnly()
        if not ns.RefreshHojGear() then return false end
        local ok, _, token, id = pcall(UnitClass, "player")
        local class = ok and ns.HojClass(token, id)
        if not class then return false end
        local talent = OTHER_TALENTS[class]
        if talent and TalentKnown(talent[1], talent[2], true) ~= false then return false end
        return true
    end
end
function ns.ReactiveHolyRisk()
    return (ReactiveHolyWhy())
end
-- What is worn may have changed (OnEvent; on its own for Lua's upvalue limit there).
local function GearChanged(event)
    -- Bags, loot and durability fire UNIT_INVENTORY_CHANGED too. With the same gear and the same
    -- weapon enchants worn, the gear proof still holds; in a fight it could not be taken again
    -- until its end (seal cards were held as reactive holy, none of its sources worn).
    if event == "UNIT_INVENTORY_CHANGED" and gear.clear ~= nil and gear.sig ~= nil and EquipSignature() == gear.sig then return end
    -- A shield's last reactive hit can trail the equipment swap. Do not
    -- let the newly empty hand certify that pending hit as a seal.
    reactiveEquipmentAt, reactiveClearAt = ns.Now(), nil
    gear.clear, gear.checked, gear.changedAt, gear.sig = nil, nil, ns.Now(), nil
    gear.seq, gear.rTries, gear.tTries, gear.pending = gear.seq + 1, 0, 0, false
    if ns.sealClass then HolyGearClear() end
end
function ns.ReactiveHolyWhy()
    local risk, why = ReactiveHolyWhy()
    return risk and why or nil
end

local JudgementHit
do
    local judgeCache, judgeApi, j1, j2, jEntered = {}, nil, nil, nil, false
    function JudgementHit(id)
        local get = C_Spell and C_Spell.GetSpellName
        if judgeApi ~= get then judgeCache, judgeApi, j1, j2, jEntered = {}, get, nil, nil, false end
        if entered and not jEntered then
            jEntered = true
            j1, j2 = nil, nil
            for k in pairs(judgeCache) do judgeCache[k] = nil end
        end
        local cacheable = Plain(id) and type(id) == "number"
        if cacheable then
            local hit = judgeCache[id]
            if hit ~= nil then return hit end
        end
        local name = SpellName(id)
        if not name then return false end
        if j1 == nil then j1 = SpellName(20187) or (entered and false or nil) end
        if j2 == nil then j2 = SpellName(20467) or (entered and false or nil) end
        local hit = (j1 and name == j1) or (j2 and name == j2) or false
        if cacheable and (j1 ~= nil or j2 ~= nil or entered) then judgeCache[id] = hit end
        return hit
    end
end

-- What a cooldown callback names, for the seals' frames (OnEvent; on its own for Lua's upvalue limit
-- there): "C" or "R" a seal's hit (kind, from SealHit); another spell of the player's that hits with
-- Holy at once by a key of its own, "J" Judgement's hit, "T" a tick of the ground, "o:<name>" Holy
-- Strike and its like; "j" is the cast name and cannot name a Judgement hit.
-- False means anything else. One spell's name is never taken for another's (a tick's name
-- once passed for Hammer of Wrath's and let its hit in among the seals').
do
    local holyNamed = {}
    function ns.HolyNamed(id, kind)
        local named = holyNamed[id]
        if named == nil then
            local name = SpellName(id)
            named = kind or (JudgementHit(id) and "J") or (id == 20271 and "j") or (C.CONS_TICKS[id] and "T")
                or (name ~= nil and HolyHitNamed(name) == true and ("o:" .. name)) or false
            if name then holyNamed[id] = named end   -- a name still to come is asked again
        end
        return named
    end
end

local function OnSpellcast(spellID)
    local now = ns.Now()
    if not Plain(spellID) then
        ns.Trace("SC", spellID)
        if ns.winOn then D.WinCast(now, false) end
        D.OnSpellcast(now, nil, true)
        return
    end
    if type(spellID) == "number" then
        castAtId[spellID] = now
        if inCombat and ns.WindfuryLedger then ns.WindfuryLedger.Cast(now, spellID) end
    end
    -- Server SPELL_CAST_SUCCESS 408501 is a passive Maelstrom Ready notification,
    -- not a player attack. Its delivery as UNIT_SPELLCAST_SUCCEEDED is not yet measured.
    -- If delivered, it must neither veto Windfury nor confirm a proc of its own.
    if C.PASSIVE_PROCS[spellID]
        or (check.class ~= "WARLOCK" and (spellID == 705 or (ns.Specs and ns.Specs.Is and ns.Specs.Is("shadowBolt", spellID))))
        or (check.class ~= "MAGE" and (spellID == 205 or (ns.Specs and ns.Specs.Is and ns.Specs.Is("frostbolt", spellID)))) then
        if inCombat then
            ns.Trace("SC", spellID, C.PASSIVE_PROCS[spellID] or "oil", "passive")
            if spellID == 17152 and ns.sealClass then
                D.RecNote(now, "S17152")
                D.RecMark(now, "seal")
            end
        end
        return "passive"
    end
    local name = SpellName(spellID)
    local seal
    if ns.sealClass then
        if C.HOLY_SHIELD_IDS[spellID] or (name and name == SpellName(20925)) then
            D.OnReactiveHolyCast(now)
        end
        if C.CONS_CASTS[spellID] or C.CONS_TICKS[spellID]
            or (name ~= nil and name == SpellName(26573)) then
            D.OnConsecrationCast(now, C.CONS_CASTS[spellID] and spellID)
        end
        seal = name and ns.sealByName[name]
        -- The seal cast, not a hit of it (but Command's proc, which comes as a spellcast as well).
        if seal and spellID ~= 20424 then sealHit[spellID] = false end
        if name and name == ns.Hammer.Name() then ns.Hammer.OnCast() end
    end
    -- A seal cast between fights is logged too: without it a replay of the log would not know the seal.
    local windfury = WindfuryCast(spellID, name)
    -- Casts that begin combat already reach Detect before PLAYER_REGEN_DISABLED.
    -- Keep the same context in DEV traces; never synthesize it from a later CD.
    ns.Trace("SC", spellID, name, seal and "seal" or (windfury and "wf") or nil)
    -- For the lines of a swing's window: a line after a proc is no cast's own (Windfury's may be
    -- the extra attack's), one after a cast of the player's is.
    local attack, totemAttack, totemTrigger = AttackKind(spellID, name)
    NoteMeleeCast(spellID, name, totemTrigger)
    -- Lightning Bolt and Chain Lightning: a cast time and a flight (Detect.lua, OnFlightCast).
    if check.class == "SHAMAN" and (C.FLIGHT_IDS[spellID] or (name ~= nil and (name == SpellName(403) or name == SpellName(421)))) then
        D.OnFlightCast(now)
    end
    if ns.winOn then D.WinCast(now, windfury or C.PROC_IDS[spellID] or seal ~= nil, spellID, attack, totemAttack) end
    if windfury then
        D.HojWindfury(now)
        -- Only the proc: it is no attack of the player's that a Holy hit could belong to, and taken
        -- for one it would claim a release's hits (seen in a replay: "x1" instead of "1/3").
        D.OnWindfuryCast(now, spellID, not C.TOTEM_IDS[spellID])
        return "passive"
    end
    if C.PROC_IDS[spellID] then
        -- A proc's own blows (Strength of Stone, Rumination) may fall in a swing's moment like the weapon's strikes.
        D.OnProcCast(now, spellID)
        return "passive"
    end
    local hammer, wrath, holyHit, isJudge = false, false, false, false
    if ns.sealClass then
        hammer = spellID == 24275 or spellID == 24274 or spellID == 24239 or (name ~= nil and name == SpellName(24275))
        wrath = spellID == 2812 or spellID == 10318 or (name ~= nil and name == SpellName(2812))
        holyHit = name and HolyHitNamed(name)
        -- Ground ticks have their own lifetime and callback evidence. The cast
        -- must not also invent an unidentified direct Holy spell in flight.
        -- Known mana-only consumables do not hit either, even without a name.
        if C.CONS_CASTS[spellID] or C.MANA_ONLY_CASTS[spellID] then holyHit = false end
        isJudge = name ~= nil and name == SpellName(20271)
        if ns.Ledger then
            ns.Ledger.Cast(now, spellID == C.COMMAND_PROC and "C" or isJudge and "J" or holyHit and name and ("o:" .. name) or nil,
                holyHit and (name == SpellName(5569) or name == SpellName(35395)))
        end
    end
    D.OnSpellcast(now, seal, not seal, spellID == C.COMMAND_PROC, holyHit, isJudge, spellID,
        hammer and 30 / 35 or wrath and 20 / 20 or nil, wrath, totemTrigger)
    return attack
end

-- Fires for everything in the player's own combat text; only one kind is of use, so only that one
-- (or, with the diagnostic log on, a fight's) has its details asked for.
local function OnCombatText(kind, hojOnly)
    local data
    local wanted = (Plain(kind) and kind == "EXTRA_ATTACKS") or (inCombat and ns.db.trace)
    if not wanted then return end
    if C_CombatText and C_CombatText.GetCurrentEventInfo then
        local ok, first = pcall(C_CombatText.GetCurrentEventInfo)
        if ok then data = first end
    end
    if hojOnly then
        D.HojSound(ns.Now(), Plain(data) and tonumber(data) or nil)
        return
    end
    -- Reputation from a kill comes six lines at a time and tells nothing about a fight.
    if inCombat and not (Plain(kind) and kind == "FACTION") then ns.Trace("CT", kind, data) end
    if ns.winOn and Plain(kind) and kind == "EXTRA_ATTACKS" then D.WinNote(ns.Now(), "CT") end
    D.OnCombatText(ns.Now(), kind, data)
end

local OnAura
do
    local function TraceAuras(info)
        local added = info.addedAuras
        if not Plain(added) or type(added) ~= "table" then return end
        for i = 1, #added do
            local aura = added[i]
            ns.Trace("AU", aura.spellId, aura.name, aura.duration)
        end
    end

    -- Only for the trace: which auras come up in combat (a Windfury proc buff would show here). In a
    -- fight what changed is secret, but that something did is not: AUX is the moment of each change.
    function OnAura(info)
        if not (inCombat and ns.db.trace) then return end
        ns.Trace("AUX")
        if not Plain(info) or type(info) ~= "table" then return end
        pcall(TraceAuras, info)
    end
end

-- Only for the trace, not yet a sign of anything shown: the moment the player's attack power
-- changes, never its value. Windfury's proc gives attack power for a second (the totem's; the
-- weapon's for one and a half), so a proc would show as two of these that far apart. Whether it
-- does is for a recording to tell.
local function OnAttackPower()
    if inCombat then ns.Trace("AP") end
end

-- The lines of the game's own combat log window. The game makes them only while that window is
-- shown: a docked tab that is not the selected one turns them off (Blizzard_CombatLog, COMBATLOG
-- OnHide). Two things keep them on wherever the chat stands: the diagnostic log, and in a fight
-- the player's own lines below (ns.linesOn, ns.wfLinesOn). Either only while Blizzard_CombatLog is
-- loaded: without it there are no filter settings to make lines from. Neither turns them off
-- while the other still wants them.
local logLinesForced = false
ns.linesOn = false      -- the player's own lines are taken in this fight
ns.linesWhy = "nofight" -- ... or why not, as the last fight began
ns.linesFailed = false  -- legacy diagnostic flag; missing own lines no longer disable classification
ns.wfLinesOn = false    -- Windfury's extra attacks are told by the player's own lines, and shown by them (HIVE log required)
ns.strikeLinesOn = false -- a shaman's own lines tell which hits in a swing's moment are the weapon's strikes
ns.fwLinesOn = false     -- Flame Wrath (item 11809, EndgameProcs.lua) own SPELL_DAMAGE lines for all polearm classes
ns.wfLinesWhy = "nofight"
ns.digitsOn = false     -- an amount can be shown from a line (Display.lua, SetLine)
ns.winOn = false        -- the window of each swing is kept (Detect.lua, at its bottom)

local function LogLinesReady()
    local addons = C_AddOns
    return C_CombatLog and C_CombatLog.SetFilteredEventsEnabled and addons and addons.IsAddOnLoaded
        and addons.IsAddOnLoaded("Blizzard_CombatLog") == true
end

-- Turns the lines on where something wants them. true: they had been off, so what came in the
-- meantime cannot be told from a line that did not come.
local function KeepLogLines()
    if not ((ns.db.trace or ns.linesOn or ns.wfLinesOn or ns.strikeLinesOn or ns.fwLinesOn or ns.specLinesOn) and LogLinesReady()) then return false end
    local ok, enabled = pcall(C_CombatLog.AreFilteredEventsEnabled)
    if ok and enabled == true then return false end
    if pcall(C_CombatLog.SetFilteredEventsEnabled, true) then
        logLinesForced = true
        if inCombat then ns.Trace("CLON") end
    end
    return true
end

-- Back to what the game itself would have, once nothing wants them: lines while its combat log
-- window is shown.
local function ReleaseLogLines()
    if not logLinesForced or ns.db.trace or ns.linesOn or ns.wfLinesOn or ns.strikeLinesOn or ns.fwLinesOn or ns.specLinesOn then return end
    logLinesForced = false
    if not LogLinesReady() then return end
    local window = _G.COMBATLOG
    pcall(C_CombatLog.SetFilteredEventsEnabled, window and window:IsShown() == true or false)
end

-- The player's own lines: whether a hit on the target is the player's, and whether a swing
-- landed, told by when the player's lines come (Detect.lua, at its top). Only their colour is
-- looked at, never their text. For a paladin's seals, with the setting on.
local function OwnLinesWanted()
    return ns.SealLinesWanted() and ns.ProcListening("seals") and LogLinesReady() and true or false
end

-- The test of Windfury's amount from the player's own lines: listened for by every class with the
-- setting on, and taken in a fight only where Windfury can be had then (WfLinesWhy).
local function WfLinesWanted()
    local db = ns.db
    return ns.ProcCardsOn(db) and ns.ProcListening("windfury") and (not ns.DEV or db.wfLines) and LogLinesReady() and true or false
end

-- A shaman's own lines: in a group, which physical hits in the moment of a swing are the player's
-- own Windfury Weapon strikes (Detect.lua, WeaponStrike). Only who a line is from, by its colour,
-- as for a paladin's seals: no amount from a line, so any language and the game's text formats.
local function StrikeLinesWanted()
    return ns.ProcCardsOn() and ns.wfAmounts and ns.ProcListening("windfury") and LogLinesReady() and true or false
end
function ns.FlameWrathActive(wantLines)
    local ep = ns.EndgameProcs
    local active = false
    if ep then
        if ep.DamageProcActive then active = ep.DamageProcActive() == true
        elseif ep.FlameWrathActive then active = ep.FlameWrathActive() == true end
    end
    if wantLines then return active and LogLinesReady() and true or false end
    return active
end
-- The spec features' own lines (Specs.lua): a card's amount or a miss told by its colour, for every
-- class, only where a feature of the player's wants them in the fight beginning (SpecLinesWhy).
local function SpecLinesWanted()
    if not (ns.Specs and LogLinesReady()) then return false end
    local ok, want = pcall(ns.Specs.LinesWanted)
    return ok and want == true
end
ns.specLinesOn = false
ns.specDigitsOn = false
-- The swing whose own line may come next (a shaman's, ns.strikeLinesOn): it is no strike's.

-- HIVE event colors identify each line kind only while the effective source
-- union belongs to the player. Revalidate the public filter before using it.
local eventColors
local PublicTable = ns.PublicTable

-- Blizzard_CombatLogProcessor:ApplyFilterSettings uses the FIRST event list for
-- every subfilter. Empty flag tables disable a subfilter; absent tables do not.
-- String keys are GUID filters even when their value is false. Never accept one
-- as proof of the player, or let an incoming-only/pet subfilter bypass this check.
-- The second value says why not, for /hc check: "src?" unreadable, "src:guid" a unit's own filter,
-- "src:none" a live row without a source, "src:other" a source besides the player's own (pets
-- included), "src:mine" no live row with the player's own source.
local function OwnSources(filters, mine, pet)
    local petOk = Plain(pet) and type(pet) == "number"
    local found = false
    for key, filter in pairs(filters) do
        if not Plain(key) or not PublicTable(filter) then return false, "src?" end
        local source, dest = filter.sourceFlags, filter.destFlags
        if not Plain(source) or not Plain(dest) then return false, "src?" end
        local hasSource, hasDest, foreign, hasMine = false, false, false, false
        if source ~= nil then
            if not PublicTable(source) then return false, "src?" end
            for flag, on in pairs(source) do
                if not (Plain(flag) and Plain(on)) then return false, "src?" end
                if type(flag) ~= "number" then return false, "src:guid" end
                if on then
                    hasSource = true
                    if flag == mine then hasMine = true
                    elseif not (petOk and flag == pet) then foreign = true end
                end
            end
        end
        if dest ~= nil then
            if not PublicTable(dest) then return false, "src?" end
            for flag, on in pairs(dest) do
                if not (Plain(flag) and Plain(on)) then return false, "src?" end
                if type(flag) ~= "number" then return false, "src:guid" end
                if on then hasDest = true end
            end
        end
        local disabled = (source ~= nil and not hasSource) or (dest ~= nil and not hasDest)
        if not disabled then
            if not hasSource then return false, "src:none" end
            if foreign then return false, "src:other" end
            found = found or hasMine
        end
    end
    if not found then return false, "src:mine" end
    return true
end

C.TYPED_EVENTS = {
    SWING_DAMAGE = true, SPELL_DAMAGE = true, RANGE_DAMAGE = true,
    SPELL_HEAL = true, SPELL_PERIODIC_HEAL = true, SPELL_PERIODIC_DAMAGE = true,
    DAMAGE_SHIELD = true, DAMAGE_SPLIT = true, PARTY_KILL = true,
    UNIT_DESTROYED = true, UNIT_DISSIPATES = true, SPELL_CAST_SUCCESS = true,
    SPELL_EXTRA_ATTACKS = true, SWING_MISSED = true, SPELL_MISSED = true,
    RANGE_MISSED = true, SPELL_PERIODIC_MISSED = true, DAMAGE_SHIELD_MISSED = true,
}
-- Known combat-log categories; the HIVE plan still requires a palette entry
-- for every enabled variant. Unsupported categories never fall back to source colors.
C.FOREIGN_KINDS = {
    SPELL_LEECH = "SPELL_DAMAGE", SPELL_BUILDING_DAMAGE = "SPELL_DAMAGE", SPELL_BUILDING_HEAL = "SPELL_HEAL",
    SPELL_PERIODIC_LEECH = "SPELL_PERIODIC_DAMAGE", SWING_MISSED = "SWING_MISSED",
    SPELL_MISSED = "OTHER_MISSED", SPELL_PERIODIC_MISSED = "OTHER_MISSED",
    RANGE_MISSED = "OTHER_MISSED", DAMAGE_SHIELD_MISSED = "OTHER_MISSED",
    SPELL_INTERRUPT = "IGNORE", SPELL_DISPEL = "IGNORE", SPELL_STOLEN = "IGNORE",
    SPELL_DISPEL_FAILED = "IGNORE", SPELL_AURA_BROKEN = "IGNORE", SPELL_AURA_BROKEN_SPELL = "IGNORE",
}
C.MISSES = { "ABSORB", "BLOCK", "DEFLECT", "DODGE", "EVADE", "IMMUNE", "MISS", "PARRY", "REFLECT", "RESIST" }
local function PublicColor(color)
    if not PublicTable(color) then return false end
    local r, g, b = color.r, color.g, color.b
    if not Plain(r) or type(r) ~= "number" or not (r >= 0 and r <= 1) then return false end
    if not Plain(g) or type(g) ~= "number" or not (g >= 0 and g <= 1) then return false end
    if not Plain(b) or type(b) ~= "number" or not (b >= 0 and b <= 1) then return false end
    return true
end

-- Only the saved, first My actions filter is ours to mark. The selected filter and
-- the unit menu's temporary CurrentSettings copy are never write destinations.
-- The second value says why not, for /hc check ("saved:..." steps).
local function MyActions()
    local saved, mine, name = _G.Blizzard_CombatLog_Filters, _G.COMBATLOG_FILTER_MINE, _G.QUICKBUTTON_NAME_MY_ACTIONS
    if not PublicTable(saved) or not PublicTable(saved.filters) or not Plain(name) or type(name) ~= "string"
        or not Plain(mine) or type(mine) ~= "number" then return nil, "saved:tables" end
    local f = saved.filters[1]
    if not PublicTable(f) then return nil, "saved:first" end
    if not Plain(f.name) or f.name ~= name then return nil, "saved:name" end
    if not Plain(f.quickButtonName) or f.quickButtonName ~= name then return nil, "saved:button" end
    if not PublicTable(f.filters) then return nil, "saved:rows" end
    local own, why = OwnSources(f.filters, mine)
    if not own then return nil, "saved:" .. tostring(why) end
    if not PublicTable(f.filters[1]) or not PublicTable(f.filters[1].eventList) then return nil, "saved:events" end
    if not PublicTable(f.settings) or not PublicTable(f.colors) or not PublicTable(f.colors.eventColoring) then
        return nil, "saved:colors"
    end
    return f
end

local function CopySetting(value)
    if not Plain(value) then error("restricted log setting") end
    if type(value) ~= "table" then return value end
    local copy = {}
    for k, v in pairs(value) do copy[CopySetting(k)] = CopySetting(v) end
    return copy
end

local function SameSetting(a, b)
    if not (Plain(a) and Plain(b)) or type(a) ~= type(b) then return false end
    if type(a) == "number" then return math.abs(a - b) < 1e-4 end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not SameSetting(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

-- Blizzard_CombatLogProcessor chooses suffixes for spell misses even in its
-- compact format; other miss families only use suffixes in fullText mode.
-- foreign: another addon's filter (Foreign.FILTERS), whose spell misses share one colour: each is
-- read as a spell miss of no known kind, shown as "Avoided" (Detect.lua, SpellMiss).
local function LogVariants(list, full, foreign)
    local out = {}
    for event, on in pairs(list) do
        if not Plain(event) or not Plain(on) or type(event) ~= "string" then return nil end
        if on then
            local kind = C.TYPED_EVENTS[event] and event or C.FOREIGN_KINDS[event]
            if not kind then return nil end
            if event == "SPELL_MISSED" or (full and event:match("_MISSED$")) then
                for _, miss in ipairs(C.MISSES) do
                    out[event .. "_" .. miss] = event == "SPELL_MISSED"
                        and (foreign and event or (event .. "_" .. miss)) or kind
                end
            else
                out[event] = kind
            end
            if event == "SPELL_DISPEL" or event == "SPELL_STOLEN" or event == "SPELL_AURA_BROKEN"
                or event == "SPELL_AURA_BROKEN_SPELL" then
                out[event .. "_BUFF"], out[event .. "_DEBUFF"] = kind, kind
            end
        end
    end
    return out
end

-- Exact k/255 values. The closest
-- kinds differ by 14/255, including highlighted colors. Highlighted melee is
-- pure white, direct spell damage ivory; the text remains Blizzard's own.
C.LOG_PALETTE = {
    SWING_DAMAGE={188,198,214}, SPELL_DAMAGE={222,204,150}, SPELL_PERIODIC_DAMAGE={198,170,128},
    RANGE_DAMAGE={220,164,138}, DAMAGE_SHIELD={200,154,210}, DAMAGE_SPLIT={150,170,150},
    SPELL_HEAL={110,206,196}, SPELL_PERIODIC_HEAL={118,176,150}, PARTY_KILL={226,150,60},
    UNIT_DESTROYED={160,152,136}, UNIT_DISSIPATES={130,154,190}, SPELL_EXTRA_ATTACKS={126,196,246},
    SPELL_CAST_SUCCESS={150,150,170}, SWING_MISSED={238,146,120}, RANGE_MISSED={222,100,110},
    SPELL_PERIODIC_MISSED={222,114,166}, DAMAGE_SHIELD_MISSED={222,128,166},
}
do
    for i, miss in ipairs({ "DODGE", "PARRY", "MISS", "RESIST", "IMMUNE", "BLOCK", "ABSORB", "EVADE", "DEFLECT", "REFLECT" }) do
        C.LOG_PALETTE["SPELL_MISSED_" .. miss] = { 222, 100 + ((i-1)%3)*14, 124 + math.floor((i-1)/3)*14 }
    end
end
C.LOG_PARTS = { "settings", "colors", "events" }
local function LogParts(f)
    return { settings=f.settings, colors=f.colors.eventColoring, events=f.filters[1].eventList }
end

-- The lines the HIVE log adds to "My actions", each behind its own switch.
-- Blizzard's "My actions" has the first three false and DAMAGE_SHIELD not at all. Off means: that
-- line as the player had it, never removed where the player had it on, never added.
C.LOG_EXTRAS = {
    { event = "SWING_MISSED", key = "logSwingMisses" },
    { event = "SPELL_MISSED", key = "logSpellMisses" },
    { event = "SPELL_EXTRA_ATTACKS", key = "logExtraAttacks" },
    -- Retribution Aura's hits. Added for a paladin only; one added at a paladin's logout stays for the
    -- account's other characters (Blizzard's filters are the account's), so no class asks for a reload.
    { event = "DAMAGE_SHIELD", key = "logShieldHits", paladin = true },
}
-- Extra combat-log lines stay on; old saved false values no longer turn them off.
local function ExtraWanted()
    return true
end

-- Plan on private copies. Only SaveLogColors applies it, at PLAYER_LOGOUT.
-- Per-field ownership preserves user edits and accepts Defaults as a new base.
-- v1 backups are migrated in memory, so existing installations also restore.
local function LogColorPlan(f)
    local parts, base = LogParts(f), {}
    for _, part in ipairs(C.LOG_PARTS) do base[part] = CopySetting(parts[part]) end
    local saved = ns.db.logColorsBackup
    -- The extra lines HIVE added: still on (owned), or unticked since in Blizzard's own filter. An
    -- untick is the player's choice while the rest of what HIVE wrote still stands (its priority or
    -- one of its colours: no Blizzard default has them); Blizzard's Defaults reset all of it, and
    -- then every line is marked again. A choice is kept, and its switch follows it at logout.
    local owned, unticked = {}, {}
    if PublicTable(saved) and saved.version == 2 and PublicTable(saved.events) then
        local intact = false
        local priority = PublicTable(saved.settings) and saved.settings.lineColorPriority
        if PublicTable(priority) and SameSetting(base.settings.lineColorPriority, priority.applied) then intact = true end
        if PublicTable(saved.colors) then
            for key, item in pairs(saved.colors) do
                if PublicTable(item) and SameSetting(base.colors[key], item.applied) then intact = true end
            end
        end
        for _, extra in ipairs(C.LOG_EXTRAS) do
            local item = saved.events[extra.event]
            if PublicTable(item) and item.applied == true then
                if base.events[extra.event] == true then
                    owned[extra.event] = true
                elseif intact then
                    unticked[extra.event] = true
                end
            elseif PublicTable(item) and item.unticked == true and intact and base.events[extra.event] ~= true then
                unticked[extra.event] = true
            elseif PublicTable(saved.seen) and saved.seen[extra.event] == true and intact and base.events[extra.event] ~= true then
                unticked[extra.event] = true
            end
        end
    end
    if PublicTable(saved) then
        if saved.version == 2 then
            for _, part in ipairs(C.LOG_PARTS) do
                if PublicTable(saved[part]) then
                    for key, item in pairs(saved[part]) do
                        if PublicTable(item) and SameSetting(base[part][key], item.applied) then
                            base[part][key] = CopySetting(item.value)
                        end
                    end
                end
            end
        elseif PublicTable(saved.previous) and PublicTable(saved.applied) then
            if base.settings.lineColoring == true then base.settings.lineColoring = saved.lineColoring end
            if base.settings.lineColorPriority == 3 then base.settings.lineColorPriority = saved.lineColorPriority end
            for event, previous in pairs(saved.previous) do
                if SameSetting(base.colors[event], saved.applied[event]) then base.colors[event] = CopySetting(previous.value) end
            end
        end
    end
    local desired = CopySetting(base)
    for _, extra in ipairs(C.LOG_EXTRAS) do
        if ExtraWanted() and not unticked[extra.event]
            and (not extra.paladin or ns.sealClass or owned[extra.event]) then
            desired.events[extra.event] = true
        end
    end
    desired.settings.fullText = false -- Blizzard's "Use Verbose Mode" checkbox.
    local variants = LogVariants(desired.events, false)
    -- What stands in the way, by its event, for /hc check.
    if not variants then
        for event, on in pairs(desired.events) do
            if on and type(event) == "string" and not (C.TYPED_EVENTS[event] or C.FOREIGN_KINDS[event]) then return nil, "+" .. event end
        end
        return nil, "events"
    end
    for _, event in ipairs({ "SWING_DAMAGE", "SPELL_DAMAGE" }) do
        if not desired.events[event] then return nil, "-" .. event end
    end
    for name in pairs(variants) do
        local rgb = C.LOG_PALETTE[name]
        if not rgb then return nil, "+" .. name end
        desired.colors[name] = {r=rgb[1]/255,g=rgb[2]/255,b=rgb[3]/255,a=1}
    end
    desired.settings.lineColoring, desired.settings.lineColorPriority = true, 3
    -- Inactive colors do not affect reading or warrant another reload. Keep
    -- their field ownership so later player edits are still respected.
    for name, value in pairs(parts.colors) do
        if not variants[name] and not SameSetting(desired.colors[name], value) then
            desired.colors[name] = CopySetting(value)
        end
    end
    local backup = {version=2,settings={},colors={},events={},seen={}}
    for _, part in ipairs(C.LOG_PARTS) do
        for key, value in pairs(desired[part]) do
            if not SameSetting(value, base[part][key]) then
                backup[part][key] = {value=CopySetting(base[part][key]),applied=CopySetting(value)}
            end
        end
    end
    for _, extra in ipairs(C.LOG_EXTRAS) do
        if unticked[extra.event] then
            backup.events[extra.event] = { unticked = true }
        elseif desired.events[extra.event] == true then
            backup.seen[extra.event] = true
        end
    end
    return desired, backup, not SameSetting(parts, desired), unticked
end

-- The combat log back on My actions at logout: a shaman's cards did not show while the
-- log stood on "What happened to me?".
-- The game makes the lines of one filter only, the selected one, and an addon may not apply one
-- itself: C_CombatLog.ApplyFilterSettings has restrictions, and called from an addon it stopped
-- the lines until a reload. So the choice is set
-- back where the colours are written, in the saved settings at logout; the game applies it itself
-- as its combat log loads (Blizzard_CombatLog.lua, ADDON_LOADED: QuickButton_OnClick(currentFilter)).
-- Also a choice made on purpose. Not while HIVE is switched off, and not
-- where the selected filter names the player's own source itself: such a filter is likely another
-- addon's (Forever Floating Text keeps its own), and taking it away would
-- switch that addon off. "What happened to me?", "Everything" without a source table, or a unit's
-- saved GUID filter name none and are set back (a choice made on purpose too).
local SaveLogColors, OwnShownElsewhere, Foreign
do
-- true where the selected saved filter has a live row with the player's own source named in it
-- (others beside it or not); nil where it cannot be read, which changes nothing either. A row
-- without a source table ("What happened to me?": the player as target) or with every source
-- off names no own actions; a row is live unless its target table has every flag off.
function OwnShownElsewhere(saved, mine)
    if not PublicTable(saved) or not Plain(mine) or type(mine) ~= "number" then return nil end
    local list, index = saved.filters, saved.currentFilter
    if not PublicTable(list) or not Plain(index) then return nil end
    local f = list[index]
    if not PublicTable(f) or not PublicTable(f.filters) then return nil end
    for key, row in pairs(f.filters) do
        if not Plain(key) or not PublicTable(row) then return nil end
        local source, dest = row.sourceFlags, row.destFlags
        if not Plain(source) or not Plain(dest) then return nil end
        if source ~= nil and not PublicTable(source) then return nil end
        if dest ~= nil and not PublicTable(dest) then return nil end
        local own = source ~= nil and Plain(source[mine]) and source[mine] == true
        local live = dest == nil
        if dest ~= nil then
            for flag, on in pairs(dest) do
                if not (Plain(flag) and Plain(on)) then return nil end
                if on then live = true end
            end
        end
        if own and live then return true end
    end
    return false
end
local function SelectMyActions()
    if not ns.LogWanted() then return end
    local saved, mine = _G.Blizzard_CombatLog_Filters, _G.COMBATLOG_FILTER_MINE
    if not PublicTable(saved) or not Plain(saved.currentFilter) or type(saved.currentFilter) ~= "number"
        or saved.currentFilter == 1 or not Plain(mine) or type(mine) ~= "number" then return end
    -- A choice that points at no filter (one deleted beside the game's own code) is set back too:
    -- the game would find no settings for it as its combat log loads.
    local list = saved.filters
    local gone = PublicTable(list) and Plain(list[saved.currentFilter]) and list[saved.currentFilter] == nil
    if not gone and OwnShownElsewhere(saved, mine) ~= false then return end
    saved.currentFilter = 1
end

local repairRequested = false
local function PlainEntries(map)
    if not PublicTable(map) then return false end
    for k, v in pairs(map) do
        if not (Plain(k) and Plain(v)) then return false end
    end
    return true
end
local function PlainFilterRows(filters)
    if not PublicTable(filters) or not PublicTable(filters[1]) then return false end
    for k, row in pairs(filters) do
        if not Plain(k) or not PublicTable(row) then return false end
        if not Plain(row.sourceFlags) or (row.sourceFlags ~= nil and not PlainEntries(row.sourceFlags)) then return false end
        if not Plain(row.destFlags) or (row.destFlags ~= nil and not PlainEntries(row.destFlags)) then return false end
    end
    return PlainEntries(filters[1].eventList)
end
local function PlainColors(colors)
    if not PublicTable(colors) or not PublicTable(colors.eventColoring) then return false end
    for k, v in pairs(colors.eventColoring) do
        if not Plain(k) or not Plain(v) then return false end
        if type(v) == "table" and not PlainEntries(v) then return false end
    end
    local h = colors.highlightedEvents
    if not Plain(h) or (h ~= nil and not PlainEntries(h)) then return false end
    return true
end
-- Finds highlighted events whose 1.5x brightened LOG_PALETTE colour would clash with another
-- active variant after repair. Matches LogState's active-variants check and checks PARTY_KILL
-- first so Blizzard's default kill highlight is preserved deterministically.
local function HighlightClashes(f)
    if not (PublicTable(f.settings) and f.settings.lineHighlighting == true) then return nil end
    local h = PublicTable(f.colors) and f.colors.highlightedEvents
    if not PublicTable(h) then return nil end
    local list = PublicTable(f.filters) and PublicTable(f.filters[1]) and f.filters[1].eventList
    if not PublicTable(list) then return nil end
    local active = { SWING_DAMAGE = true, SPELL_DAMAGE = true }
    for ev, on in pairs(list) do
        if on and C.TYPED_EVENTS[ev] then active[ev] = true end
    end
    if ns.db then
        for _, extra in ipairs(C.LOG_EXTRAS) do
            if ExtraWanted() and (not extra.paladin or ns.sealClass) then active[extra.event] = true end
        end
    end
    local variants = LogVariants(active, false)
    if not variants then return nil end
    local kept, bad = {}, nil
    local function CheckEvent(ev)
        local kind = variants[ev]
        local rgb = kind and C.LOG_PALETTE[ev]
        if not rgb or h[ev] ~= true then return end
        local hr, hg, hb = math.min(1, rgb[1] / 255 * 1.5), math.min(1, rgb[2] / 255 * 1.5), math.min(1, rgb[3] / 255 * 1.5)
        local clash = false
        for oev, okind in pairs(variants) do
            if okind ~= kind then
                local orgb = C.LOG_PALETTE[oev]
                if orgb and math.abs(hr - orgb[1] / 255) <= .02 and math.abs(hg - orgb[2] / 255) <= .02
                    and math.abs(hb - orgb[3] / 255) <= .02 then
                    clash = true; break
                end
            end
        end
        if not clash then
            for i = 1, #kept do
                local prev = kept[i]
                if prev[4] ~= kind and math.abs(hr - prev[1]) <= .02 and math.abs(hg - prev[2]) <= .02
                    and math.abs(hb - prev[3]) <= .02 then
                    clash = true; break
                end
            end
        end
        if clash then bad = bad or {}; bad[ev] = true
        else kept[#kept + 1] = { hr, hg, hb, kind } end
    end
    CheckEvent("PARTY_KILL")
    for ev in pairs(variants) do
        if ev ~= "PARTY_KILL" then CheckEvent(ev) end
    end
    return bad
end
-- Returns (filter, kind) ONLY when saved.filters[1] is recognizably the player's "My actions"
-- filter AND needs explicit repair (never for healthy filters, never for a replaced filter such
-- as "What happened to me?" or a known foreign addon filter on slot 1, and never stripping MY_PET
-- while NameplateSCT Reforged is actively loaded).
local function RepairableMyActions()
    local saved, mine, name = _G.Blizzard_CombatLog_Filters, _G.COMBATLOG_FILTER_MINE, _G.QUICKBUTTON_NAME_MY_ACTIONS
    if not PublicTable(saved) or not PublicTable(saved.filters) or not Plain(name) or type(name) ~= "string"
        or not Plain(mine) or type(mine) ~= "number" then return nil end
    local f = saved.filters[1]
    if not PublicTable(f) or not Plain(f.name) or not Plain(f.quickButtonName) then return nil end
    if Foreign and Foreign.FILTERS and type(f.name) == "string" and Foreign.FILTERS[f.name] then return nil end
    if not PlainFilterRows(f.filters) or not PublicTable(f.settings) or not PlainEntries(f.settings)
        or not PlainColors(f.colors) then return nil end
    for i = 1, #C.LOG_STATE_KEYS do
        local key = C.LOG_STATE_KEYS[i]
        local val = f.settings[key]
        if key ~= "lineColorPriority" and val ~= nil and type(val) ~= "boolean" then return nil end
    end
    -- While NameplateSCT Reforged is loaded and filter 1 carries MY_PET, never offer to strip MY_PET.
    -- Exception: if the filter is already a valid nsctr filter except Blizzard's "Use Verbose Mode"
    -- (fullText == true), offer a surgical "verbose" fix that clears ONLY settings.fullText = false
    -- while keeping MY_PET and NameplateSCT Reforged's palette completely intact.
    local pet = _G.COMBATLOG_FILTER_MY_PET
    local row1Src = f.filters[1].sourceFlags
    if Foreign and Foreign.NsctrLoaded and Foreign.NsctrLoaded()
        and Plain(pet) and type(pet) == "number" and PublicTable(row1Src) and row1Src[pet] == true then
        if f.name == name and f.quickButtonName == name and f.settings.fullText == true
            and Foreign.Sources(f.filters, mine, pet, "nsctr") == true
            and ns.LogStatus and ns.LogStep and ns.LogStatus() == "unsupported" and ns.LogStep() == "verbose" then
            return f, "verbose"
        end
        return nil
    end
    local own = OwnSources(f.filters, mine)
    local namedMine = (f.name == name or f.quickButtonName == name)
    if not namedMine and not own and not OwnSources(f.filters, mine, pet) then
        return nil
    end
    local badSources = not own
    local badName = (f.name ~= name or f.quickButtonName ~= name)
    local list = f.filters[1].eventList
    local badEvents = (list.SWING_DAMAGE ~= true or list.SPELL_DAMAGE ~= true)
    if not badEvents then
        for ev, on in pairs(list) do
            if type(ev) ~= "string" then return nil end
            if on and not C.TYPED_EVENTS[ev] then badEvents = true; break end
        end
    end
    local s = f.settings
    local badSettings = (s.timestamp == true or s.unitColoring == true or s.amountColoring == true or s.amountHighlighting ~= true)
    local badHighlights = HighlightClashes(f) ~= nil
    if not (badSources or badName or badEvents or badSettings or badHighlights) then return nil end
    local kind = badSources and "sources"
        or ((badEvents or badSettings or badHighlights) and "changed")
        or "renamed"
    return f, kind
end
local function ApplyFilterRepair(f)
    local saved, mine, name = _G.Blizzard_CombatLog_Filters, _G.COMBATLOG_FILTER_MINE, _G.QUICKBUTTON_NAME_MY_ACTIONS
    if not (PublicTable(saved) and PublicTable(f) and Plain(name) and type(name) == "string"
        and Plain(mine) and type(mine) == "number") then return false end
    f.name = name
    f.quickButtonName = name
    f.isTemp = nil
    local row1 = f.filters[1]
    row1.sourceFlags = { [mine] = true }
    row1.destFlags = nil
    for key, row in pairs(f.filters) do
        if key ~= 1 then
            if type(key) ~= "number" or not PublicTable(row) then
                f.filters[key] = nil
            else
                row.sourceFlags = nil
                row.destFlags = {}
            end
        end
    end
    local list = row1.eventList
    for ev, on in pairs(list) do
        if on and not C.TYPED_EVENTS[ev] then list[ev] = nil end
    end
    -- Reset LOG_EXTRAS to Blizzard's "My actions" defaults before LogColorPlan runs so HIVE records
    -- ownership in logColorsBackup and later toggling an extra-line switch off still takes effect.
    for _, extra in ipairs(C.LOG_EXTRAS) do
        list[extra.event] = extra.paladin and nil or false
    end
    list.SWING_DAMAGE = true
    list.SPELL_DAMAGE = true
    f.settings.unitColoring = false
    f.settings.amountColoring = false
    f.settings.amountHighlighting = true
    f.settings.fullText = false
    f.settings.timestamp = false
    local badH = HighlightClashes(f)
    if badH and PublicTable(f.colors) and PublicTable(f.colors.highlightedEvents) then
        for ev in pairs(badH) do f.colors.highlightedEvents[ev] = nil end
    end
    if ns.db then ns.db.logColorsBackup = false end
    if not ns.ForeignOwnSelected(saved) then saved.currentFilter = 1 end
    return true
end
function ns.ForeignOwnSelected(saved)
    local mine = _G.COMBATLOG_FILTER_MINE
    if not (PublicTable(saved) and Plain(saved.currentFilter) and type(saved.currentFilter) == "number"
        and saved.currentFilter ~= 1 and Plain(mine) and type(mine) == "number") then return false end
    local list = saved.filters
    local gone = PublicTable(list) and Plain(list[saved.currentFilter]) and list[saved.currentFilter] == nil
    return not gone and OwnShownElsewhere(saved, mine) ~= false
end
function ns.LogFilterRepairable()
    if not ns.LogStatus then return false, nil end
    local ok, st = pcall(ns.LogStatus)
    if not ok or (st ~= "filter" and st ~= "unsupported" and st ~= "timestamps") then return false, nil end
    if ns.ForeignOwnSelected(_G.Blizzard_CombatLog_Filters) then return false, nil end
    local f, kind = RepairableMyActions()
    return f ~= nil, kind
end
-- For /hc check: everything in "My actions" the repair would change, whichever filter is selected.
function ns.LogRepairFacts()
    local f, kind = RepairableMyActions()
    if not f then return nil end
    local out, list, s = {}, f.filters[1].eventList, f.settings
    local name = _G.QUICKBUTTON_NAME_MY_ACTIONS
    if f.name ~= name or f.quickButtonName ~= name then out[#out + 1] = "renamed" end
    local own, ownWhy = OwnSources(f.filters, _G.COMBATLOG_FILTER_MINE)
    if not own then out[#out + 1] = tostring(ownWhy) end
    if s.fullText == true then out[#out + 1] = "verbose" end
    if s.timestamp == true then out[#out + 1] = "timestamp" end
    for _, event in ipairs({ "SWING_DAMAGE", "SPELL_DAMAGE" }) do
        if list[event] ~= true then out[#out + 1] = "-" .. event end
    end
    for event, on in pairs(list) do
        if on and not C.TYPED_EVENTS[event] then out[#out + 1] = "+" .. event end
    end
    if s.unitColoring == true then out[#out + 1] = "unitColoring" end
    if s.amountColoring == true then out[#out + 1] = "amountColoring" end
    if s.amountHighlighting ~= true then out[#out + 1] = "amountHighlighting" end
    for event in pairs(HighlightClashes(f) or {}) do out[#out + 1] = "light:" .. event end
    if #out == 0 then out[1] = kind end
    table.sort(out)
    return out
end
function ns.RequestLogFilterRepair()
    if InCombatLockdown() or type(_G.ReloadUI) ~= "function" then return false end
    local repairable, kind = ns.LogFilterRepairable()
    if not repairable then return false end
    repairRequested = true
    -- Kept over the reload, for /hc check: asked for, then what the logout made of it (SaveLogColors).
    if ns.db then ns.db.logRepair = "asked:" .. tostring(kind) end
    local ok = pcall(_G.ReloadUI)
    if not ok then
        repairRequested = false
        return false
    end
    return true
end
function SaveLogColors()
    if not ns.db then repairRequested = false; return end
    local repaired = false
    local f = MyActions()
    if repairRequested then
        -- Asked for while "My actions" was the one to mend. Another addon may have chosen its own filter since, at this very
        -- logout (MSBT does): the first filter is mended all the same, and the choice is left to it (ApplyFilterRepair).
        local candidate, repKind = RepairableMyActions()
        if candidate then
            if repKind == "verbose" then
                -- Surgical nsctr-compatible fix: turn off Verbose Mode only, leaving MY_PET and
                -- NameplateSCT Reforged's palette completely untouched.
                candidate.settings.fullText = false
                repairRequested = false
                ns.db.logRepair = "done:verbose"
                return
            elseif ApplyFilterRepair(candidate) then
                local why
                f, why = MyActions()
                repaired = f ~= nil
                ns.db.logRepair = repaired and "done:" .. tostring(repKind) or "failed:" .. tostring(why)
            end
        else
            ns.db.logRepair = "notNeeded"
        end
    end
    repairRequested = false
    if not f then return end
    local desired, backup, changed = LogColorPlan(f)
    if not desired then return end
    if not repaired then SelectMyActions() end
    if changed then
        local parts = LogParts(f)
        for _, part in ipairs(C.LOG_PARTS) do
            for key in pairs(parts[part]) do
                if desired[part][key] == nil then parts[part][key] = nil end
            end
            for key, value in pairs(desired[part]) do
                if not SameSetting(parts[part][key], value) then parts[part][key] = CopySetting(value) end
            end
        end
    end
    if not SameSetting(ns.db.logColorsBackup, backup) then ns.db.logColorsBackup = backup end
end

-- Whether what the logout left is what the next start finds. A filter in order at PLAYER_LOGOUT and broken at the
-- start was not changed by the player: another addon wrote over it (after this one at the logout, or at the start),
-- or the game could not save its file. Then the same repair again mends nothing, and the card says what does.
local judged, lostAtLoad = false, nil
-- No other addon loaded (the development addon aside): nobody else can have written the filter.
local function RunsAlone()
    local addons = _G.C_AddOns
    if not (addons and type(addons.GetNumAddOns) == "function" and type(addons.IsAddOnLoaded) == "function"
        and type(addons.GetAddOnInfo) == "function") then return false end
    for i = 1, addons.GetNumAddOns() do
        if addons.IsAddOnLoaded(i) then
            local name = addons.GetAddOnInfo(i)
            if name ~= ADDON and name ~= "HIVECombatDev" then return false end
        end
    end
    return true
end
local function MineBroken()
    if RepairableMyActions() ~= nil then return true end
    return MyActions() == nil and not Foreign.NsctrSaved(_G.Blizzard_CombatLog_Filters)
end
function ns.NoteLogLeft()
    judged, lostAtLoad = false, nil -- the session ends here
    if not ns.db then return end
    ns.db.logLeft = ""
    -- HIVE's own filter only: one shared with NameplateSCT Reforged looks broken as soon as that addon is gone.
    if not LogLinesReady() or MyActions() == nil or RepairableMyActions() ~= nil then return end
    local ok, alone = pcall(RunsAlone)
    ns.db.logLeft = ok and alone and "alone" or "shared"
end
-- Looked at twice: as the game's combat log loads its file, and once the other addons have started (final).
-- true where a filter lost before stands again and only HIVE's colours are still missing.
function ns.JudgeLogLeft(final)
    if judged or not ns.db or not LogLinesReady() then return false end
    if not final then
        if lostAtLoad == nil then lostAtLoad = MineBroken() end
        return false
    end
    judged = true
    local left, before = ns.db.logLeft, ns.db.logUndone
    if not MineBroken() then
        ns.db.logUndone = ""
        return before ~= "" and ns.LogColorsPending()
    end
    -- Only its name differs: the game runs in another language now, nobody lost anything.
    local _, kind = RepairableMyActions()
    if kind == "renamed" then ns.db.logUndone = ""; return false end
    -- Broken at the logout already: nothing new was lost, an earlier finding stands.
    if left == "shared" or left == "alone" then
        -- Alone at the logout and at this start: addons turned back on in between are the likely ones, not the file.
        local ok, alone = pcall(RunsAlone)
        if not (ok and alone) then left = "shared" end
        ns.db.logUndone = (lostAtLoad == false and "login" or "load") .. ":" .. left
    end
    return false
end
-- "shared" or "alone" where the last start found the filter lost, nil otherwise. And the words for the options and the intro.
function ns.LogUndone()
    local undone = ns.db and ns.db.logUndone
    local who = Plain(undone) and type(undone) == "string" and undone:match("^%a+:(%a+)$") or nil
    return who, who and ns.L[who == "alone" and "LOG_STATUS_REPAIR_UNSAVED" or "LOG_STATUS_REPAIR_UNDONE"]
end
end

-- The status query is read-only. It never enables events, changes a filter,
-- or imports a previous mode choice. Runtime readers use the same validation.
-- Every refusal also names its step (third value), for /hc check: which condition failed, never
-- only the kind (a shaman saw "select My actions" with My actions on).
local readCurrent, readProof

-- Another addon's own filter that HIVE reads as it stands, never writes (MSBT and HIVE side by
-- side; extended to NameplateSCT Reforged alongside HIVE).
-- MikScrollingBattleText (New API) writes "MSBT combat" at every logout and selects it
-- (Components/CombatLogFilter.lua, WriteSettings, v12.053+): row 1 has sources "Me" and "My pet"
-- with no target table (and optional disabled extra rows such as Blizzard's Done To row ->0),
-- lines coloured by event type. NameplateSCT Reforged (src/LogFilter.lua) sets "My actions" (slot 1)
-- to "Me" + "My pet" with a disabled Done To row and its own distinct palette, reading any non-clashing
-- palette (ADR 0005). While NameplateSCT_Reforged is loaded and filter 1 carries me+pet, HIVE reads it
-- read-only under the same pet-free guarantee as MSBT; once NameplateSCT_Reforged is uninstalled, HIVE
-- refuses me+pet and offers 1-click Repair & /reload to restore pure own-source HIVE colours.
Foreign = {
    FILTERS = { ["MSBT combat"] = "msbt" },
    NSCTR_ADDON = "NameplateSCT_Reforged",
    GREY_OK = {
        DAMAGE_SPLIT = true, UNIT_DESTROYED = true, UNIT_DISSIPATES = true,
        SPELL_CAST_SUCCESS = true, SPELL_EXTRA_ATTACKS = true,
    },
    GREY = { r = 0.5, g = 0.5, b = 0.5 },
}
function Foreign.NsctrLoaded()
    local addons = _G.C_AddOns
    if not (addons and type(addons.IsAddOnLoaded) == "function") then return false end
    local ok, loaded = pcall(addons.IsAddOnLoaded, Foreign.NSCTR_ADDON)
    return ok and Plain(loaded) and loaded == true
end
function Foreign.Filter(saved, current)
    local list, index = saved.filters, saved.currentFilter
    if not Plain(index) or type(index) ~= "number" or not PublicTable(list) then return nil end
    local f = list[index]
    if not PublicTable(f) or not Plain(f.name) or type(f.name) ~= "string" then return nil end
    local kind = Foreign.FILTERS[f.name]
    if kind then
        if not Plain(current.name) or current.name ~= f.name then return nil end
        return kind
    end
    if index == 1 then
        if not Foreign.NsctrLoaded() then return nil end
        local myName, mine = _G.QUICKBUTTON_NAME_MY_ACTIONS, _G.COMBATLOG_FILTER_MINE
        if not Plain(myName) or type(myName) ~= "string" or f.name ~= myName then return nil end
        if not Plain(current.name) or current.name ~= myName then return nil end
        if not Plain(mine) or type(mine) ~= "number" or not PublicTable(current.filters) then return nil end
        -- Pure own-only "My actions" stays on native HIVE mode; only me+pet enters read-only nsctr mode.
        if OwnSources(current.filters, mine) then return nil end
        return "nsctr"
    end
    return nil
end
-- The rows of such a filter: row 1 is Me (+ My pet, required for nsctr) with no target table, and any
-- extra rows (such as Blizzard's default Done To row ->0) must be disabled with no GUID keys. A pet's
-- lines look like the player's own, so lines are read only while UnitExists("pet") is plainly false
-- (Foreign.PetOut). Totems and guardians fall under MY_PET too (accepted).
function Foreign.Sources(filters, mine, pet, kind)
    if not Plain(pet) or type(pet) ~= "number" then return false, "src:pet?" end
    local row = filters[1]
    if not PublicTable(row) then return false, "src:rows" end
    local source, dest = row.sourceFlags, row.destFlags
    if not Plain(source) or not Plain(dest) or dest ~= nil or not PublicTable(source) then return false, "src?" end
    local hasMine, hasPet = false, false
    for flag, on in pairs(source) do
        if not (Plain(flag) and Plain(on)) or type(flag) ~= "number" then return false, "src?" end
        if on then
            if flag == mine then hasMine = true
            elseif flag == pet then hasPet = true
            else return false, "src:other" end
        end
    end
    if not hasMine then return false, "src:mine" end
    if kind == "nsctr" and not hasPet then return false, "src:pet" end
    for key, extra in pairs(filters) do
        if not Plain(key) or not PublicTable(extra) then return false, "src:rows" end
        if key ~= 1 then
            local es, ed = extra.sourceFlags, extra.destFlags
            if not Plain(es) or not Plain(ed) then return false, "src?" end
            local hasS, hasD = false, false
            if es ~= nil then
                if not PublicTable(es) then return false, "src?" end
                for flag, on in pairs(es) do
                    if not (Plain(flag) and Plain(on)) then return false, "src?" end
                    if type(flag) ~= "number" then return false, "src:guid" end
                    if on then hasS = true end
                end
            end
            if ed ~= nil then
                if not PublicTable(ed) then return false, "src?" end
                for flag, on in pairs(ed) do
                    if not (Plain(flag) and Plain(on)) then return false, "src?" end
                    if type(flag) ~= "number" then return false, "src:guid" end
                    if on then hasD = true end
                end
            end
            local disabled = (es ~= nil and not hasS) or (ed ~= nil and not hasD)
            if not disabled then return false, "src:rows" end
        end
    end
    return true
end
function Foreign.NsctrSaved(saved)
    if not Foreign.NsctrLoaded() or not PublicTable(saved) or not PublicTable(saved.filters) then return false end
    local myName, mine = _G.QUICKBUTTON_NAME_MY_ACTIONS, _G.COMBATLOG_FILTER_MINE
    local f = saved.filters[1]
    if not (PublicTable(f) and Plain(myName) and type(myName) == "string" and Plain(f.name) and f.name == myName
        and Plain(f.quickButtonName) and f.quickButtonName == myName and Plain(mine) and type(mine) == "number"
        and PublicTable(f.filters)) then return false end
    return Foreign.Sources(f.filters, mine, _G.COMBATLOG_FILTER_MY_PET, "nsctr") == true
end
-- true where the player has a pet out, false where the game says plainly there is none, nil unread.
function Foreign.PetOut()
    if type(_G.UnitExists) ~= "function" then return nil end
    local ok, out = pcall(_G.UnitExists, "pet")
    if not ok or not Plain(out) then return nil end
    return out and true or false
end

C.LOG_STATE_KEYS = { "timestamp", "lineColoring", "lineColorPriority", "lineHighlighting",
    "fullText", "unitColoring", "amountColoring", "amountHighlighting" }

local function LogState()
    if not LogLinesReady() then return "noaddon", nil, "addon" end
    local current, mine, saved = _G.Blizzard_CombatLog_CurrentSettings, _G.COMBATLOG_FILTER_MINE,
        _G.Blizzard_CombatLog_Filters
    local name = _G.QUICKBUTTON_NAME_MY_ACTIONS
    if not PublicTable(current) or not PublicTable(saved) then return "filter", nil, "tables" end
    if not Plain(name) or type(name) ~= "string" or not Plain(mine) or type(mine) ~= "number" then
        return "filter", nil, "globals"
    end
    local foreign = Foreign.Filter(saved, current)
    if not foreign and (not Plain(saved.currentFilter) or saved.currentFilter ~= 1) then return "filter", nil, "selected" end
    if not Plain(current.isTemp) or current.isTemp then return "filter", nil, "temp" end
    local shown = foreign and current.name or name
    if not Plain(current.name) or current.name ~= shown then return "filter", nil, "name" end
    if not Plain(current.quickButtonName) or current.quickButtonName ~= shown then return "filter", nil, "button" end
    local filters, colors, settings = current.filters, current.colors, current.settings
    if not PublicTable(filters) or not PublicTable(filters[1]) then return "filter", nil, "rows" end
    local own, ownWhy
    if foreign then own, ownWhy = Foreign.Sources(filters, mine, _G.COMBATLOG_FILTER_MY_PET, foreign)
    else own, ownWhy = OwnSources(filters, mine) end
    if not own then return "filter", nil, ownWhy end
    if not PublicTable(filters[1].eventList) then return "filter", nil, "events" end
    if not PublicTable(settings) or not PublicTable(colors) then return "unsupported", nil, "settings" end
    for i = 1, #C.LOG_STATE_KEYS do
        local key = C.LOG_STATE_KEYS[i]
        local value=settings[key]
        if not Plain(value) or (key ~= "lineColorPriority" and value ~= nil and type(value) ~= "boolean") then
            return "unsupported", nil, "setting:" .. key
        end
    end
    if settings.timestamp == true then return "timestamps", nil, "timestamp" end
    if not foreign then
        local f, savedWhy = MyActions()
        if not f then return "filter", nil, savedWhy end
        local plan, stop = LogColorPlan(f)
        if not plan then return "unsupported", nil, "plan" .. tostring(stop) end
    end
    local list = filters[1].eventList
    if list.SWING_DAMAGE ~= true then return "unsupported", nil, "off:SWING_DAMAGE" end
    if list.SPELL_DAMAGE ~= true then return "unsupported", nil, "off:SPELL_DAMAGE" end
    local variants = LogVariants(list, settings.fullText, foreign)
    if not variants then return "unsupported", nil, "event kinds" end
    if settings.unitColoring == true then return "unsupported", nil, "unit colors" end
    if settings.amountColoring == true then return "unsupported", nil, "amount colors" end
    if settings.amountHighlighting ~= true then return "unsupported", nil, "amount highlight" end
    -- Another addon's filter is not HIVE's to set up: where it is not as read, a reload mends nothing.
    local unset = foreign and "unsupported" or "reload"
    if settings.fullText == true then return unset, nil, "verbose" end
    if settings.lineColoring ~= true then return unset, nil, "line colors" end
    if settings.lineColorPriority ~= 3 then return unset, nil, "priority" end
    local palette, highlighted = colors.eventColoring, colors.highlightedEvents
    if not PublicTable(palette) or not Plain(highlighted)
        or (highlighted ~= nil and not PublicTable(highlighted)) then return "unsupported", nil, "palette" end
    local entries = {}
    for event, kind in pairs(variants) do
        local expected, c = C.LOG_PALETTE[event], palette[event]
        if foreign then
            if kind == "IGNORE" or Foreign.GREY_OK[event] then
                -- Foreign filters (MSBT, NameplateSCT Reforged) may leave non-combat/optional events
                -- (e.g. UNIT_DESTROYED, UNIT_DISSIPATES, DAMAGE_SPLIT, SPELL_EXTRA_ATTACKS) uncoloured
                -- in Blizzard grey (0.5). Map them to IGNORE and still check their displayed colour
                -- against every real kind below.
                if c == nil then
                    c = Foreign.GREY
                    kind = "IGNORE"
                else
                    if not PublicColor(c) then return "unsupported", nil, "color:" .. event end
                    if math.abs(c.r-.5) <= .02 and math.abs(c.g-.5) <= .02 and math.abs(c.b-.5) <= .02 then
                        kind = "IGNORE"
                    end
                end
            else
                -- Its own colour, whatever it is; Blizzard's grey for an uncoloured event is no kind's.
                if not PublicColor(c) then return "unsupported", nil, "color:" .. event end
                if math.abs(c.r-.5) <= .02 and math.abs(c.g-.5) <= .02 and math.abs(c.b-.5) <= .02 then
                    return "unsupported", nil, "grey:" .. event
                end
            end
        else
            if not expected then return "unsupported", nil, "kind:" .. event end
            if not PublicColor(c) then return "reload", nil, "color:" .. event end
            if math.abs(c.r-expected[1]/255) > .000001 or math.abs(c.g-expected[2]/255) > .000001
                or math.abs(c.b-expected[3]/255) > .000001 then return "reload", nil, "color:" .. event end
        end
        local h = highlighted and highlighted[event]
        if not Plain(h) then return "unsupported", nil, "highlight:" .. event end
        local r, g, b = c.r, c.g, c.b
        if settings.lineHighlighting and h then r, g, b = math.min(1,r*1.5),math.min(1,g*1.5),math.min(1,b*1.5) end
        for _, previous in ipairs(entries) do
            if math.abs(r-previous.r) <= .02 and math.abs(g-previous.g) <= .02
                and math.abs(b-previous.b) <= .02 and previous.event ~= kind then
                return "unsupported", nil, "overlap:" .. event
            end
        end
        entries[#entries+1] = {event=kind,r=r,g=g,b=b}
    end
    if foreign and Foreign.PetOut() ~= false then return "pet", nil, "pet", foreign end
    return nil, entries, nil, foreign
end
-- Cache the expensive plan and collision validation. The watch contains only
-- public settings that can affect this reader, never combat text or amounts.
-- Every use checks values, table replacements and added filter/event keys;
-- no elapsed-time cache or unobserved mutation can authorize publication.
local LogWatch = {cache=nil, secret=_G.issecretvalue, cdAtId={}, dmSummary=nil}
function LogWatch.InvalidateProof()
    LogWatch.proofAt, LogWatch.proofRef = nil, nil
    LogWatch.proofCur, LogWatch.proofSaved, LogWatch.proofIdx = nil, nil, nil
end
-- Fixed groups can compare named fields directly. Capture the same public
-- values once, including nils. Variable filter rows and event maps still
-- take the general path below. Both paths run on every check.
function LogWatch.Values(w, ...)
    for i = 1, select("#", ...) do
        if not Plain((select(i, ...))) then w.unsafe = true end
    end
    return ...
end
function LogWatch.Header(w)
    local db, seal, mine, pet, name, current, saved = LogWatch.Values(w, ns.db, ns.sealClass,
        _G.COMBATLOG_FILTER_MINE, _G.COMBATLOG_FILTER_MY_PET, _G.QUICKBUTTON_NAME_MY_ACTIONS,
        _G.Blizzard_CombatLog_CurrentSettings, _G.Blizzard_CombatLog_Filters)
    if not PublicTable(db) then w.unsafe = true; return end
    local backup = LogWatch.Values(w, db.logColorsBackup)
    w.sameHeader = function()
        return ns.db == db and ns.sealClass == seal and _G.COMBATLOG_FILTER_MINE == mine and _G.COMBATLOG_FILTER_MY_PET == pet
            and _G.QUICKBUTTON_NAME_MY_ACTIONS == name and _G.Blizzard_CombatLog_CurrentSettings == current
            and _G.Blizzard_CombatLog_Filters == saved and db.logColorsBackup == backup
    end
    return PublicTable(current) and current or nil, PublicTable(saved) and saved or nil
end
function LogWatch.Appearance(w, filter)
    local name, quick, temp, style, rows, colors = LogWatch.Values(w, filter.name, filter.quickButtonName,
        filter.isTemp, filter.settings, filter.filters, filter.colors)
    local settings = PublicTable(style) and style or {}
    local stamp, line, order, mark, full, unit, amount, emphasis, icons = LogWatch.Values(w, settings.timestamp,
        settings.lineColoring, settings.lineColorPriority, settings.lineHighlighting, settings.fullText,
        settings.unitColoring, settings.amountColoring, settings.amountHighlighting, settings.unitIcons)
    local function unchanged()
        return filter.name == name and filter.quickButtonName == quick and filter.isTemp == temp
            and filter.settings == style and filter.filters == rows and filter.colors == colors
            and settings.timestamp == stamp and settings.lineColoring == line and settings.lineColorPriority == order
            and settings.lineHighlighting == mark and settings.fullText == full and settings.unitColoring == unit
            and settings.amountColoring == amount and settings.amountHighlighting == emphasis and settings.unitIcons == icons
    end
    -- Only the current and first saved filters supply display settings.
    if w.sameFilter then w.sameOther = unchanged else w.sameFilter = unchanged end
    return PublicTable(style) and style or nil, PublicTable(rows) and rows or nil, PublicTable(colors) and colors or nil
end
function LogWatch.Field(w, object, key)
    local v = object[key]
    if not Plain(v) then w.unsafe = true end
    local i=#w.keys+1
    w.objects[i], w.keys[i], w.values[i] = object, key, v
    return v
end
function LogWatch.Table(w, object, key)
    local v = LogWatch.Field(w, object, key)
    if PublicTable(v) then return v end
end
function LogWatch.Map(w, map)
    if not PublicTable(map) then return end
    if w.seenMaps[map] then return end
    w.seenMaps[map] = true
    local known = {}
    local idx = #w.maps + 1
    w.maps[idx], w.known[idx] = map, known
    local n, k1, v1 = 0, nil, nil
    for k, v in pairs(map) do
        if not Plain(k) or not Plain(v) then w.unsafe = true; return end
        known[k] = v; n = n + 1
        if n == 1 then k1, v1 = k, v end
    end
    w.sizes[idx] = n
    if n == 1 then w.mK1[idx], w.mV1[idx] = k1, v1 end
end
function LogWatch.Filter(w, f)
    if not PublicTable(f) then return end
    local settings, filters, colors = LogWatch.Appearance(w, f)
    LogWatch.Map(w,filters)
    if filters then
        for _,filter in pairs(filters) do
            if PublicTable(filter) then
                LogWatch.Map(w,LogWatch.Table(w,filter,"sourceFlags"))
                LogWatch.Map(w,LogWatch.Table(w,filter,"destFlags"))
            end
        end
        if PublicTable(filters[1]) then LogWatch.Map(w,LogWatch.Table(w,filters[1],"eventList")) end
    end
    if colors then
        local palette=LogWatch.Table(w,colors,"eventColoring")
        local highlights=LogWatch.Table(w,colors,"highlightedEvents")
        local wantP = palette and not w.seenPalettes[palette]
        local wantH = highlights and not w.seenHighlights[highlights]
        -- Blizzard normally highlights only PARTY_KILL. Checking that sparse map
        -- catches additions and removals without probing every possible event.
        -- Keep the individual lookups for defaults supplied by a metatable.
        if wantH and not getmetatable(highlights) then
            LogWatch.Map(w,highlights)
            w.seenHighlights[highlights], wantH = true, false
        end
        if wantP or wantH then
            if wantP then w.seenPalettes[palette] = true end
            if wantH then w.seenHighlights[highlights] = true end
            -- Only declared event colors affect the current plan; adding an
            -- active event changes the watched eventList first.
            local variants=filters and PublicTable(filters[1]) and PublicTable(filters[1].eventList)
                and settings and LogVariants(filters[1].eventList,settings.fullText)
            local cPal, cKey, cObj, cR, cG, cB = w.cPal, w.cKey, w.cObj, w.cR, w.cG, w.cB
            local ci = #cObj
            for key in pairs(variants or C.LOG_PALETTE) do
                if wantP then
                    local c=palette[key]
                    if PublicTable(c) then
                        local r, g, b = c.r, c.g, c.b
                        if not (Plain(r) and Plain(g) and Plain(b)) then w.unsafe = true end
                        ci = ci + 1
                        cPal[ci], cKey[ci], cObj[ci], cR[ci], cG[ci], cB[ci] = palette, key, c, r, g, b
                    else
                        LogWatch.Field(w,palette,key)
                    end
                end
                if wantH then LogWatch.Field(w,highlights,key) end
            end
        end
    end
end
function LogWatch.Capture(why, entries, step, foreign)
    local w={objects={},keys={},values={},maps={},known={},sizes={},mK1={},mV1={},
        cPal={},cKey={},cObj={},cR={},cG={},cB={},why=why,entries=entries,step=step,
        foreign=foreign, seenMaps={}, seenPalettes={}, seenHighlights={}}
    -- A foreign filter's lines hold while the pet stays as it was (LogState: none out).
    if foreign then w.pet = Foreign.PetOut() end
    -- A valid, player-only filter stays native whether NameplateSCT loads
    -- or not. Its sources, like the MSBT rows, are checked on every event.
    if why or foreign == "nsctr" then w.nsctr = Foreign.NsctrLoaded() end
    local current, saved = LogWatch.Header(w)
    LogWatch.Filter(w,current)
    if saved then
        LogWatch.Field(w,saved,"currentFilter")
        local filters=LogWatch.Table(w,saved,"filters")
        local first=filters and LogWatch.Table(w,filters,1)
        if first~=current then LogWatch.Filter(w,first) end
        -- The selected filter by its place, where it is another (a foreign filter is told by its name).
        local index=saved.currentFilter
        if filters and Plain(index) and type(index)=="number" and index~=1 then
            local chosen=LogWatch.Table(w,filters,index)
            if chosen and chosen~=current and chosen~=first then LogWatch.Field(w,chosen,"name") end
        end
    end
    -- Detect the common single-palette case so ValidInner skips cPal[i] indirection per color.
    local cPal = w.cPal
    local single = cPal[1]
    if single then
        for i = 2, #cPal do
            if cPal[i] ~= single then single = nil; break end
        end
    end
    w.cPalSingle = single
    w.seenMaps, w.seenPalettes, w.seenHighlights = nil, nil, nil
    w.loaded=LogLinesReady() and true or false
    return w
end
-- All captured reference values are guaranteed plain (w.unsafe rejects any secret at capture).
-- Comparing a mutated secret against a plain reference raises in Forever (caught by pcall) or
-- evaluates ~= true in Lua 5.1 mocks — eliminating ~161 per-call issecretvalue checks.
function LogWatch.ValidInner(w)
    if not w.sameHeader() or w.sameFilter and not w.sameFilter() or w.sameOther and not w.sameOther() then return false end
    -- Check the variable fields too, even where a captured value was nil.
    local objects, keys, values = w.objects, w.keys, w.values
    for i = 1, #keys do
        if objects[i][keys[i]] ~= values[i] then return false end
    end
    local cObj = w.cObj
    local nC = #cObj
    if nC > 0 then
        local cKey, cR, cG, cB = w.cKey, w.cR, w.cG, w.cB
        local pal = w.cPalSingle
        if pal then
            for i = 1, nC do
                local c = pal[cKey[i]]
                if c ~= cObj[i] or c.r ~= cR[i] or c.g ~= cG[i] or c.b ~= cB[i] then return false end
            end
        else
            local cPal = w.cPal
            for i = 1, nC do
                local c = cPal[i][cKey[i]]
                if c ~= cObj[i] or c.r ~= cR[i] or c.g ~= cG[i] or c.b ~= cB[i] then return false end
            end
        end
    end
    local next = next
    local maps, knownList, sizes, mK1, mV1 = w.maps, w.known, w.sizes, w.mK1, w.mV1
    for i = 1, #maps do
        local map, sz = maps[i], sizes[i]
        if sz == 0 then
            if next(map) ~= nil then return false end
        elseif sz == 1 then
            local k, v = next(map)
            if k ~= mK1[i] or v ~= mV1[i] or next(map, k) ~= nil then return false end
        else
            local known = knownList[i]
            local n = 0
            for key, value in next, map do
                if value ~= known[key] then return false end
                n = n + 1
            end
            if n ~= sz then return false end
        end
    end
    return true
end
local function QuickSameInner(w)
    return w.sameHeader() and (not w.sameFilter or w.sameFilter()) and (not w.sameOther or w.sameOther())
end
function LogWatch.QuickSame(w)
    if not w or w.unsafe then return false end
    if LogWatch.secret then
        local ok, valid = pcall(QuickSameInner, w)
        return ok and valid == true
    end
    return QuickSameInner(w)
end
function LogWatch.Valid(w)
    if not w or w.unsafe then return false end
    local cl, ca = _G.C_CombatLog, _G.C_AddOns
    local loaded = cl ~= nil and cl.SetFilteredEventsEnabled ~= nil and ca ~= nil and ca.IsAddOnLoaded ~= nil
        and ca.IsAddOnLoaded("Blizzard_CombatLog") == true
    if w.loaded ~= loaded then return false end
    if w.nsctr ~= nil and w.nsctr ~= Foreign.NsctrLoaded() then return false end
    if w.foreign and Foreign.PetOut()~=w.pet then return false end
    if LogWatch.secret then
        local ok, valid = pcall(LogWatch.ValidInner, w)
        return ok and valid == true
    end
    return LogWatch.ValidInner(w)
end
function LogWatch.Read()
    local w=LogWatch.cache
    if LogWatch.Valid(w) then return w end
    local ok,why,entries,step,foreign=pcall(LogState)
    if not ok then why,entries,step,foreign="unsupported",nil,"error",nil end
    w=LogWatch.Capture(why,entries,step,foreign)
    LogWatch.cache=w
    return w
end
-- For /hc check: the combat log filter as plain facts, so a refusal can be read from one report.
-- sel the selected filter's number, temp a unit's temporary copy, my whether the shown and the saved
-- first filter are My actions, same whether they are one table, then each row's sources>targets:
-- "-" no table (all), "0" none on, else the flags on (me, pet, friend, foe, hostile, neutral,
-- unknown, all, "#" another number, "g" a unit's own GUID filter), "?" unreadable.
do
local FLAG_NAMES = { { "COMBATLOG_FILTER_MINE", "me" }, { "COMBATLOG_FILTER_MY_PET", "pet" },
    { "COMBATLOG_FILTER_FRIENDLY_UNITS", "friend" }, { "COMBATLOG_FILTER_HOSTILE_PLAYERS", "foe" },
    { "COMBATLOG_FILTER_HOSTILE_UNITS", "hostile" }, { "COMBATLOG_FILTER_NEUTRAL_UNITS", "neutral" },
    { "COMBATLOG_FILTER_UNKNOWN_UNITS", "unknown" }, { "COMBATLOG_FILTER_EVERYTHING", "all" } }
local function FlagText(flags)
    if not Plain(flags) then return "?" end
    if flags == nil then return "-" end
    if not PublicTable(flags) then return "?" end
    local known = {}
    for _, pair in ipairs(FLAG_NAMES) do
        local value = _G[pair[1]]
        if Plain(value) and type(value) == "number" and known[value] == nil then known[value] = pair[2] end
    end
    local on, n = {}, 0
    for flag, value in pairs(flags) do
        if not (Plain(flag) and Plain(value)) then return "?" end
        n = n + 1
        if n > 16 then return "?" end
        if type(flag) ~= "number" then on["g"] = true
        elseif value then on[known[flag] or "#"] = true end
    end
    local out = {}
    for _, pair in ipairs(FLAG_NAMES) do if on[pair[2]] then out[#out + 1] = pair[2] end end
    if on["#"] then out[#out + 1] = "#" end
    if on["g"] then out[#out + 1] = "g" end
    return #out > 0 and table.concat(out, "+") or "0"
end
function ns.LogFacts()
    local current, saved, name = _G.Blizzard_CombatLog_CurrentSettings, _G.Blizzard_CombatLog_Filters,
        _G.QUICKBUTTON_NAME_MY_ACTIONS
    local function yes(v) return v == true and "yes" or (v == false and "no" or "?") end
    local sel, temp, myShown, mySaved, same = "?", "?", "?", "?", "?"
    local list = PublicTable(saved) and saved.filters or nil
    local first = nil
    if PublicTable(list) then
        local value = list[1]
        if PublicTable(value) then first = value end
    end
    if PublicTable(saved) and Plain(saved.currentFilter) and type(saved.currentFilter) == "number" then
        sel = string.format("%d", saved.currentFilter)
    end
    local named = Plain(name) and type(name) == "string"
    if PublicTable(current) then
        if Plain(current.isTemp) then temp = current.isTemp and "yes" or "no" end
        if named and Plain(current.name) then myShown = yes(current.name == name) end
        if PublicTable(first) then same = yes(current == first) end
    end
    if named and PublicTable(first) and Plain(first.name) then mySaved = yes(first.name == name) end
    local rows, filters = {}, PublicTable(current) and current.filters
    local count = 0
    if PublicTable(filters) then
        for key, filter in pairs(filters) do
            count = count + 1
            if count > 4 then rows[#rows + 1] = "+"; break end
            if not Plain(key) or not PublicTable(filter) then rows[#rows + 1] = "?"
            else rows[#rows + 1] = FlagText(filter.sourceFlags) .. ">" .. FlagText(filter.destFlags) end
        end
    end
    return "sel=" .. sel .. " temp=" .. temp .. " my=" .. myShown .. "/" .. mySaved .. " same=" .. same
        .. " rows=" .. (PublicTable(filters) and table.concat(rows, " ") or "?")
end
end
-- A card normally carries the very snapshot Read just checked. Only an older
-- snapshot needs a second validation against the current settings.
function ns.LogStatus(proof)
    local current = LogWatch.Read()
    if proof and proof ~= current and not ns.LogProofValid(proof) then return "filter" end
    return current.why
end
-- The other addon's filter the lines are read from ("msbt"), nil for the HIVE combat log.
function ns.LogForeign()
    local w = LogWatch.Read()
    return w.why == nil and w.foreign or nil
end
-- For /hc check: the step a refusal stopped at (LogState), nil where the log is ready.
function ns.LogStep() return LogWatch.Read().step end
function ns.LogProofValid(proof)
    return proof~=nil and proof.why==nil and LogWatch.Valid(proof)
end
function ns.CaptureLogProof() return readProof end
local function ReadLogSettings()
    LogWatch.InvalidateProof()
    ns.lineTyped, eventColors, ns.swingMissLines, ns.spellMissLines = false, nil, false, false
    readCurrent = _G.Blizzard_CombatLog_CurrentSettings
    local w=LogWatch.Read()
    if w.why then readProof=nil; return w.why end
    ns.lineTyped, eventColors = true, w.entries
    ns.swingMissLines = readCurrent.filters[1].eventList.SWING_MISSED == true
    ns.spellMissLines = readCurrent.filters[1].eventList.SPELL_MISSED == true
    readProof = w
end

function ns.LogEventOff(event)
    if ns.LogStatus and ns.LogStatus() ~= nil then return false end
    local cur = _G.Blizzard_CombatLog_CurrentSettings
    if not PublicTable(cur) or not PublicTable(cur.filters) or not PublicTable(cur.filters[1]) then return false end
    local list = cur.filters[1].eventList
    if not PublicTable(list) then return false end
    local v = list[event]
    return Plain(v) and v ~= true
end

-- Whether what this character has cards for is left out by the filter that is read: misses, extra attacks. A warrior's Overpower
-- goes by the misses of his swings as well.
function ns.LogGaps(db)
    return ns.LogEventOff("SPELL_MISSED") and ns.MissCardsOn(db) and ns.Specs ~= nil and ns.Specs.LinesIndependentWanted("miss")
        or (ns.LogEventOff("SWING_MISSED") or ns.LogEventOff("SPELL_MISSED")) and ns.Plates ~= nil and ns.Plates.OverpowerWanted() == true
        or ns.LogEventOff("SPELL_EXTRA_ATTACKS") and ns.ExtraAttacks ~= nil and ns.ExtraAttacks.Wanted() or false
end
-- The name of the player's own filter where it is gone and only the game's own reset brings it back (the hint in the game says so).
local HintWanted
function ns.LogFilterGone()
    local want, reset = HintWanted()
    if not (want and reset) or ns.LogFilterRepairable() then return nil end
    local name = _G.QUICKBUTTON_NAME_MY_ACTIONS
    return Plain(name) and type(name) == "string" and name ~= "" and name or ns.L.LOG_HINT_MINE
end

function ns.LogColorsPending()
    if not ns.db then return false end
    local f = MyActions()
    if not f then return false end
    local ok, plan, _, changed = pcall(LogColorPlan, f)
    return ok and plan ~= nil and changed == true
end

local function LogColorsPopup()
    -- After the tour, or once it came up on its own and that session ended without closing it (introShown):
    -- the reload's page is still owed once, else the HIVE combat log would never be set up.
    if not entered or inCombat or InCombatLockdown() or not (ns.db.introSeen or ns.db.introShown)
        or ns.db.logColorsPrompted then return end
    if ns.Intro and ns.Intro.CanOfferLog and not ns.Intro.CanOfferLog() then return end
    if ns.Intro and ns.Intro.Show and ns.LogWanted(ns.db) and ns.LogColorsPending() then
        if ns.Intro.Show(false, "reload", true) then ns.db.logColorsPrompted = true end
    end
end

-- The hint above the chat: within a session the log can only be put back
-- by the player, so where one click mends it a small card says so and is that click. It is a
-- secure button that clicks the game's own My actions quick button (SecureTemplates.lua,
-- SECURE_ACTIONS.click): the game's code switches the filter, as on a click of its own button;
-- the addon never calls the switch or writes the choice itself (SelectMyActions above).
-- Shown only where that click mends it: refused because another filter is selected or a unit's
-- temporary copy is shown, HIVE's own filter first among the saved ones, and the first quick
-- button the one for it. A secure button is shown, hidden and given its target out of a fight
-- only; in a fight a click still works, the card then only fades until the fight is over.
-- Right-click hides it until the log is right again.
do
-- Prominent Signal popup (UI.Banner + clear primary action button): 312 wide, ember edge + 1px perimeter,
-- icon 24, head 12 in ember, wrapped body 14, full-width 24px action button, right-click sub-line 12 dim.
local HINT_W, HINT_BTN_H, HINT_BTN_GAP, HINT_GAP, HINT_FOOT, HINT_LIFT = 312, 24, 8, 6, 8, 34
local logHint, resetHint, hintDismissed, hintQueued, hintHooked = nil, nil, false, false, false
local function QuickButtonForMine()
    local b = _G.CombatLogQuickButtonFrameButton1
    if not PublicTable(b) or type(b.GetID) ~= "function" then return nil end
    local ok, id = pcall(b.GetID, b)
    if not (ok and Plain(id) and id == 1) then return nil end
    -- The secure click reaches only a button without access constraints (SecureTemplates.lua,
    -- SECURE_ACTIONS.click): else the card would promise a click that does nothing.
    if type(b.HasAccessConstraints) == "function" then
        local okC, constrained = pcall(b.HasAccessConstraints, b)
        if not okC or not Plain(constrained) or constrained then return nil end
    end
    local aspects = _G.Enum and _G.Enum.ForbiddenAspect
    if type(b.HasAnyForbiddenAspects) == "function" and aspects and aspects.ScriptedInput ~= nil then
        local okF, forbidden = pcall(b.HasAnyForbiddenAspects, b, aspects.ScriptedInput)
        if not okF or not Plain(forbidden) or forbidden then return nil end
    end
    return b
end
function ns.MyActionsWhy()
    local _, why = MyActions()
    return why
end
function HintWanted()
    if not entered or not ns.db or not ns.LogWanted() then return false, false end
    local status = ns.LogStatus()
    local step = ns.LogStep()
    if status == "unsupported" or status == "timestamps" then
        if ns.LogFilterRepairable and ns.LogFilterRepairable() then return true, true end
        return false, false
    end
    if status ~= "filter" then return false, false end
    local saved = _G.Blizzard_CombatLog_Filters
    if MyActions() ~= nil or Foreign.NsctrSaved(saved) then
        if step ~= "selected" and step ~= "temp" then return false, false end
        -- Another filter of the player's own actions is left to whoever chose it (SelectMyActions).
        if step == "selected" and ns.ForeignOwnSelected(saved) then return false, false end
        -- The switch alone would end on a filter HIVE cannot read: the repair mends it and selects it too.
        if ns.LogFilterRepairable() then return true, true end
        return QuickButtonForMine() ~= nil, false
    end
    -- While NameplateSCT Reforged is actively loaded and filter 1 carries MY_PET with a broken
    -- structure, leave it to NameplateSCT Reforged's own setup rather than showing "missing/replaced".
    if Foreign.NsctrLoaded() and PublicTable(saved) and PublicTable(saved.filters) and PublicTable(saved.filters[1]) then
        local f1 = saved.filters[1]
        local r1 = PublicTable(f1.filters) and PublicTable(f1.filters[1]) and f1.filters[1]
        local pet = _G.COMBATLOG_FILTER_MY_PET
        if r1 and PublicTable(r1.sourceFlags) and Plain(pet) and type(pet) == "number"
            and Plain(r1.sourceFlags[pet]) and r1.sourceFlags[pet] == true then
            return false, false
        end
    end
    -- Filter 1 is missing, renamed, or altered (e.g. me+pet left behind after NameplateSCT Reforged):
    -- a one-click switch cannot mend it, so offer 1-click Fix & /reload (when repairable) or Defaults reset.
    if step == "selected" or step == "temp" then
        if step == "selected" and ns.ForeignOwnSelected(saved) then return false, false end
        return true, true
    end
    if type(step) == "string" and (step == "name" or step == "button" or step == "rows" or step == "events"
        or step:sub(1, 4) == "src:" or step == "src?" or step:sub(1, 6) == "saved:") then
        return true, true
    end
    return false, false
end
local function PlaceHint(target)
    local f = target or logHint
    if not f then return end
    f:ClearAllPoints()
    -- Above the chat's tabs, where the combat log lives. Placed by the numbers, never anchored to
    -- the chat: a secure button's anchor would make the chat frame protected in a fight. Docked, the
    -- combat log shares the main chat frame's place, moved down inside it by its quick buttons
    -- (Blizzard_CombatLog.lua, AdjustCombatLogHeight): the main frame's top is the place, hidden as it
    -- is with the combat log's tab selected. A combat log window of its own and shown: above its
    -- quick buttons, which stand on top of it.
    local parent = UIParent
    local log, main = _G.COMBATLOG, _G.DEFAULT_CHAT_FRAME
    local okOwn, own = pcall(function() return log and not log.isDocked and log:IsVisible() end)
    local base, extra = main, 0
    if okOwn and Plain(own) and own == true then
        base = log
        local bar = _G.CombatLogQuickButtonFrame_Custom
        local okBar, h = pcall(function() return bar and bar:GetHeight() end)
        extra = (okBar and Plain(h) and type(h) == "number" and h > 0 and h or 24) + 3
    end
    local ok, left, top, scale = pcall(function()
        return base:GetLeft(), base:GetTop(), base:GetEffectiveScale() / parent:GetEffectiveScale()
    end)
    if ok and Plain(left) and Plain(top) and Plain(scale) and type(left) == "number" and type(top) == "number"
        and type(scale) == "number" and scale > 0 then
        f:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", left * scale, (top + extra) * scale + HINT_LIFT)
        return
    end
    f:SetPoint("TOP", parent, "TOP", 0, -160)
end
local function BuildResetHint()
    if resetHint then return resetHint end
    local L, UI = ns.L, ns.UI
    local b = CreateFrame("Button", "HIVECombatLogResetHint", UIParent)
    b:Hide()
    b:SetFrameStrata("DIALOG")
    b:SetClampedToScreen(true)
    b:RegisterForClicks("RightButtonUp")
    local face = UI.Banner(b, { compact = true, tone = "miss", w = HINT_W, brandIcon = true })
    face:SetAllPoints(b)
    face.frameEdges = UI.Border(face, UI.SIGNAL.miss.line, 1, "BORDER", 0.65)
    b.face = face
    local B = UI.BANNER_COMPACT
    local bodyW = HINT_W - B.TEXT_X - B.PAD_R
    local title, body = face.head, face.line
    body:SetWidth(bodyW)
    if body.SetWordWrap then body:SetWordWrap(true) end
    local actionBtn = UI.Button(face, L.LOG_HINT_OK, bodyW, false, function()
        if b.repairMode then
            if ns.RequestLogFilterRepair then ns.RequestLogFilterRepair() end
        else
            hintDismissed = true
            b:Hide()
        end
    end)
    actionBtn:SetHeight(HINT_BTN_H)
    if face.GetFrameLevel and actionBtn.SetFrameLevel then
        actionBtn:SetFrameLevel((face:GetFrameLevel() or 0) + 2)
    end
    actionBtn:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            hintDismissed = true
            b:Hide()
        end
    end)
    actionBtn:SetPoint("TOPLEFT", body, "BOTTOMLEFT", 0, -HINT_BTN_GAP)
    actionBtn:SetPoint("TOPRIGHT", body, "BOTTOMRIGHT", 0, -HINT_BTN_GAP)
    local sub = face:CreateFontString(nil, "OVERLAY")
    ns.SetFont(sub, UI.TYPE.MICRO, "")
    UI.Shadow(sub, true)
    UI.Tint(sub, UI.COLOR.dim)
    sub:SetPoint("TOPLEFT", actionBtn, "BOTTOMLEFT", 0, -HINT_GAP)
    sub:SetJustifyH("LEFT")
    sub:SetText(L.LOG_HINT_SUB)
    b.title, b.body, b.actionBtn, b.sub = title, body, actionBtn, sub
    b:SetSize(HINT_W, 104)
    b:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            hintDismissed = true
            b:Hide()
        end
    end)
    resetHint = b
    return b
end
local function BuildHint()
    if logHint then return logHint end
    local L = ns.L
    local b = CreateFrame("Button", "HIVECombatLogHint", UIParent, "SecureActionButtonTemplate")
    b:Hide()
    b:SetFrameStrata("DIALOG")
    b:SetClampedToScreen(true)
    -- A mouse click acts as it is let go (SecureTemplates.lua:808, isSecureMousePress). Left: the
    -- game's button ("*type1"); right: no action, only hidden. Either click hides the card in the
    -- restricted environment, in a fight too, so no unseen area keeps catching clicks.
    -- Acting on release whatever "ActionButtonUseKeyDown" says: an addon's button gets no isSecureAction
    -- (SecureTemplates.xml), so without this the game's default (on press) would leave a click
    -- released over it without the switch, the card hidden all the same.
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("*type1", "click")
    if type(_G.SecureHandlerWrapScript) == "function" then
        pcall(_G.SecureHandlerWrapScript, b, "OnClick", b, "return nil, button", "self:Hide()")
    end
    -- The face on a frame of its own over the secure button (no mouse: the button takes every click).
    local UI = ns.UI
    local face = UI.Banner(b, { compact = true, tone = "miss", w = HINT_W, brandIcon = true })
    face:SetAllPoints(b)
    face.frameEdges = UI.Border(face, UI.SIGNAL.miss.line, 1, "BORDER", 0.65)
    local hover = UI.Fill(face, "BORDER", UI.COLOR.white, 1)   -- one hover strength (0.05), as the windows'
    hover:SetAlpha(0)
    hover:SetPoint("TOPLEFT", 1, -1)
    hover:SetPoint("BOTTOMRIGHT", -1, 1)
    b.hover, b.face = hover, face
    local B = UI.BANNER_COMPACT
    local title = face.head
    local body = face.line
    body:SetWidth(HINT_W - B.TEXT_X - B.PAD_R)
    if body.SetWordWrap then body:SetWordWrap(true) end
    -- Visual primary CTA bar inside the non-mouse face: clicking anywhere on the card (including this button)
    -- fires the secure one-click switch, out of combat and in combat alike.
    local cta = CreateFrame("Frame", nil, face)
    cta:SetHeight(HINT_BTN_H)
    cta:SetPoint("TOPLEFT", body, "BOTTOMLEFT", 0, -HINT_BTN_GAP)
    cta:SetPoint("TOPRIGHT", body, "BOTTOMRIGHT", 0, -HINT_BTN_GAP)
    local ctaBg = UI.Fill(cta, "ARTWORK", UI.COLOR.solid, 1)
    ctaBg:SetAllPoints()
    cta.edges = UI.Border(cta, UI.COLOR.solid, 1, "ARTWORK", 1)
    local ctaGlow = UI.Fill(cta, "OVERLAY", UI.COLOR.white, 0)
    ctaGlow:SetAllPoints()
    local ctaLabel = UI.Text(cta, 12, UI.COLOR.onAccent, "")
    ctaLabel:SetAllPoints(cta)
    ctaLabel:SetJustifyH("CENTER")
    ctaLabel:SetJustifyV("MIDDLE")
    -- Visual hover only via HookScript: zero protected calls so SecureActionButtonTemplate stays taint-free.
    if b.HookScript then
        b:HookScript("OnEnter", function() hover:SetAlpha(0.05); ctaGlow:SetAlpha(0.14) end)
        b:HookScript("OnLeave", function() hover:SetAlpha(0); ctaGlow:SetAlpha(0) end)
    end
    local sub = face:CreateFontString(nil, "OVERLAY")
    ns.SetFont(sub, UI.TYPE.MICRO, "")
    UI.Shadow(sub, true)
    UI.Tint(sub, UI.COLOR.dim)
    sub:SetPoint("TOPLEFT", cta, "BOTTOMLEFT", 0, -HINT_GAP)
    sub:SetJustifyH("LEFT")
    sub:SetText(L.LOG_HINT_SUB)
    b.title, b.body, b.cta, b.ctaLabel, b.sub = title, body, cta, ctaLabel, sub
    b:SetSize(HINT_W, 104)
    b:HookScript("OnMouseUp", function(_, button)
        if button == "RightButton" then hintDismissed = true end
        -- Asked anew after any click (later, out of a fight only): a left click that switched nothing
        -- brings the card back at once instead of at the next switch.
        ns.RefreshLogHint()
    end)
    -- Joining or leaving a group can lay the game's quick buttons out anew (ShowQuickButton): its own
    -- updates come from a local, which no hook reaches. Pointed anew out of a fight.
    b:RegisterEvent("GROUP_ROSTER_UPDATE")
    b:SetScript("OnEvent", function() if b:IsShown() then ns.RefreshLogHint() end end)
    logHint = b
    return b
end
local function RefreshHint()
    hintQueued = false
    if not InCombatLockdown() and ns.RefreshLogStatus then pcall(ns.RefreshLogStatus) end
    local okWant, want, resetOnly = pcall(HintWanted)
    want = okWant and want == true
    resetOnly = okWant and resetOnly == true
    local okStatus, status = pcall(ns.LogStatus)
    if not want and okStatus and status == nil then hintDismissed = false end
    want = want and not hintDismissed
    if not logHint and not resetHint and not want then return end
    -- Only the label can change in combat for the secure one-click button.
    local title = want and (ns.ProcCardsOn() and ns.L.LOG_HINT_TITLE
        or (not ns.sealClass and ns.Plates and ns.Plates.OverpowerWanted and ns.Plates.OverpowerWanted()
            and ns.L.LOG_HINT_OVERPOWER)
        or (ns.Specs and ns.Specs.LinesIndependentWanted("miss") and ns.L.V1_MISSES)
        or ns.L.LOG_HINT_SEALS)
    if InCombatLockdown() then
        if title and logHint then logHint.title:SetText(title) end
        if title and resetHint then resetHint.title:SetText(title) end
        return
    end
    if not want then
        if logHint then logHint:Hide() end
        if resetHint then resetHint:Hide() end
        return
    end
    if resetOnly then
        if logHint then logHint:Hide() end
        local ok, err = pcall(function()
            local b = BuildResetHint()
            local canRepair, repairKind = false, nil
            if ns.LogFilterRepairable then
                local okR, rep, kind = pcall(ns.LogFilterRepairable)
                if okR and rep == true then canRepair, repairKind = true, kind end
            end
            b.repairMode = canRepair
            b.repairKind = repairKind
            b.title:SetText(title)
            local mineName = Plain(_G.QUICKBUTTON_NAME_MY_ACTIONS) and type(_G.QUICKBUTTON_NAME_MY_ACTIONS) == "string"
                and _G.QUICKBUTTON_NAME_MY_ACTIONS ~= "" and _G.QUICKBUTTON_NAME_MY_ACTIONS or ns.L.LOG_HINT_MINE
            if canRepair then
                local undone = ns.LogUndone()
                local tpl = undone and (undone == "alone" and ns.L.LOG_HINT_REPAIR_UNSAVED or ns.L.LOG_HINT_REPAIR_UNDONE)
                    or repairKind == "renamed" and ns.L.LOG_HINT_REPAIR
                    or (repairKind == "verbose" and ns.L.LOG_HINT_REPAIR_VERBOSE or ns.L.LOG_HINT_REPAIR_CHANGED)
                b.body:SetText(tpl:format(mineName))
                b.actionBtn.label:SetText(ns.L.LOG_HINT_REPAIR_BTN)
                b.actionBtn:SetPrimary(true)
            else
                b.body:SetText(ns.L.LOG_HINT_RESET:format(mineName))
                b.actionBtn.label:SetText(ns.L.LOG_HINT_OK)
                b.actionBtn:SetPrimary(false)
            end
            local h = b.body:GetStringHeight()
            if Plain(h) and type(h) == "number" and h > 0 then
                local tall = ns.UI.BANNER_COMPACT.LINE_Y + math.ceil(h) + HINT_BTN_GAP + HINT_BTN_H
                    + HINT_GAP + ns.UI.TYPE.MICRO + HINT_FOOT
                b:SetHeight(tall + (tall % 2))
            end
            PlaceHint(b)
            local fresh = not b:IsShown()
            b:Show()
            if fresh then ns.UI.Arrive(b.face) end
        end)
        if not ok then ns.lastError = tostring(err); ns.NoteError("logHint", err); if resetHint then resetHint:Hide() end end
        return
    end
    if resetHint then resetHint:Hide() end
    local ok, err = pcall(function()
        local b = BuildHint()
        b.title:SetText(title)
        local f = MyActions()
        local saved = _G.Blizzard_CombatLog_Filters
        if not f and PublicTable(saved) and PublicTable(saved.filters) and PublicTable(saved.filters[1]) then
            f = saved.filters[1]
        end
        local name = f and Plain(f.name) and type(f.name) == "string" and f.name ~= "" and f.name or ns.L.LOG_HINT_MINE
        b.body:SetText(ns.L.LOG_HINT:format(name))
        b.ctaLabel:SetText(ns.L.LOG_HINT_BTN:format(name))
        local h = b.body:GetStringHeight()
        if Plain(h) and type(h) == "number" and h > 0 then
            -- The line's top, its height, button gap+height, sub-line gap+12 and the foot; even, for whole pixels.
            local tall = ns.UI.BANNER_COMPACT.LINE_Y + math.ceil(h) + HINT_BTN_GAP + HINT_BTN_H
                + HINT_GAP + ns.UI.TYPE.MICRO + HINT_FOOT
            b:SetHeight(tall + (tall % 2))
        end
        b:SetAttribute("*clickbutton1", QuickButtonForMine())
        PlaceHint(b)
        local fresh = not b:IsShown()
        b:Show()
        if fresh then ns.UI.Arrive(b.face) end   -- the pop and two pulses of the edge as it comes
    end)
    if not ok then ns.lastError = tostring(err); ns.NoteError("logHint", err); if logHint then logHint:Hide() end end
end
local function QueueHint()
    LogWatch.InvalidateProof()
    if hintQueued then return end
    hintQueued = true
    ns.After(0, RefreshHint)
end
ns.RefreshLogHint = QueueHint
-- Told at once when the filter changes: the quick buttons, a unit's menu, the chat settings,
-- and passive observation of ApplyFilterSettings (never called by addon code).
local function HookLogFilter()
    if type(hooksecurefunc) ~= "function" then return end
    if not LogWatch.applyHooked then
        local cl = _G.C_CombatLog
        if type(cl) == "table" and type(cl.ApplyFilterSettings) == "function" then
            local ok = pcall(hooksecurefunc, cl, "ApplyFilterSettings", LogWatch.InvalidateProof)
            if ok then LogWatch.applyHooked = true end
        end
    end
    if hintHooked then return end
    if type(_G.Blizzard_CombatLog_QuickButton_OnClick) ~= "function" then return end
    hintHooked = true
    hooksecurefunc("Blizzard_CombatLog_QuickButton_OnClick", QueueHint)
    if type(_G.Blizzard_CombatLog_UnitMenuClick) == "function" then
        hooksecurefunc("Blizzard_CombatLog_UnitMenuClick", QueueHint)
    end
    if type(_G.Blizzard_CombatLog_Update_QuickButtons) == "function" then
        hooksecurefunc("Blizzard_CombatLog_Update_QuickButtons", QueueHint)
    end
end
ns.HookLogFilter = function() if LogLinesReady() then HookLogFilter() end end
end

-- nil when the lines tell the player's own now, or why not.
local function LogWhy()
    if not LogLinesReady() then return "noaddon" end
    if not frame:IsEventRegistered("COMBAT_LOG_MESSAGE") then return "later" end
    local ok, why = pcall(ReadLogSettings)
    if not ok then return "unsupported" end
    return why
end

-- nil when the player's own lines can be taken now, or why not.
local function LinesWhy()
    if not ns.SealLinesWanted() or not ns.ProcListening("seals") then return "setting" end
    local why = LogWhy()
    if why then return why end
end

-- The line the check is made with (Media.lua) is an English one, and English lines are all that
-- was seen. Where another language puts the amount before the target, the target's raid marker
-- would move the field into the amount, and the check would not tell.
local function LineLocaleWhy()
    return ns.LocaleLinesWhy()
end

-- nil when an amount can be shown from a line, or why not. These are runtime guards,
-- independent of diagnostics.
local function DigitsWhy()
    return ns.LogStatus() or LineLocaleWhy() or ns.LineAmountsWhy(ns.LinePx())
end
ns.DigitsWhy = DigitsWhy

-- nil when Windfury's extra attacks are taken from the player's own lines in a fight now, or why not.
-- Only where Windfury can be had as the fight begins ("nowf": no shaman in the group, nor an imbue
-- of the player's own), so that not every class runs the window in every fight. Asked at the start
-- of each fight, not where the events are registered: the group can change between fights, and
-- registering is not done in one.
local function WfLinesWhy()
    local db = ns.db
    if not (ns.ProcCardsOn(db) and ns.ProcListening("windfury") and (not ns.DEV or db.wfLines)) then return "setting" end
    if not ns.WindfuryLikely() then return "nowf" end
    return LogWhy() or DigitsWhy()
end

-- Where the lines stand against the swings and hits of a fight.
C.LINE_TOLERANCE = 2 / 255 + 0.000001 -- quantization plus one channel step of rounding
C.LINE_LAG = 0.25        -- an own line this recent, of a frame before the hit, tells nothing either way
                         -- (Hammer of Wrath's hit trails its line by up to a tenth of a second)
C.PRE_COMBAT_SWING = 0.12 -- that long before: still the fight's first (Detect.lua WF_TAIL)
C.WEAPON_PROBE_DELAYS = { .025, .075, .15, .20 }
local ln = {} -- lineAt, lineKind, swingLineAt, linesFrom, lineSeen, killingLineAt, swingRequest, mainSwingAt, mainSwingDuration

-- Blizzard_CombatLog turns off filtered events when its tab is hidden.
-- An interrupt can land before the next swing, or without any swings at all.
-- Install this only outside combat, after Blizzard has set up its scripts.
function LogWatch.FollowTab()
    local window = _G.COMBATLOG
    if not window or window == LogWatch.tab or not LogLinesReady() or type(window.HookScript) ~= "function" then return end
    local ok, hooked = pcall(window.HookScript, window, "OnHide", function(self)
        if self == _G.COMBATLOG and inCombat then KeepLogLines() end
    end)
    if ok and hooked == true then LogWatch.tab = window end
end

function LogWatch.ResetFw()
    LogWatch.fwSpellAt, LogWatch.fwSpellCredits, LogWatch.fwSpellLines, LogWatch.fwInterleaved = nil, 0, 0, false
    LogWatch.lastPlateUnit, LogWatch.lastPlateAt, LogWatch.lastPlateSchool = nil, nil, nil
end
-- Other effects can already supply all the item reader's inputs. Turning
-- off their displays in combat does not remove any of these registrations.
function LogWatch.ItemListeners()
    local r = ns.registered
    return r and r.UNIT_COMBAT and r.UNIT_SPELLCAST_SUCCEEDED and r.SPELL_UPDATE_COOLDOWN and r.COMBAT_LOG_MESSAGE
end
function LogWatch.FwLive()
    if ns.fwLinesOn then return true end
    local ep = ns.EndgameProcs
    if ep and ep.state and not ep.state.itemsPaused then
        local ap = ep.state.activeProcs
        if ap and next(ap) == nil then return false end
    end
    if not LogWatch.ItemListeners() then return false end
    return ns.FlameWrathActive(true) and LogWhy() == nil
end

-- A verified own event type suffices for interrupts, taunts and Overpower. A failed
-- font/locale check only disables numeric readers, including in a mixed profile.
function LogWatch.SpecLines()
    local S = ns.Specs
    local why = not SpecLinesWanted() and "setting" or LogWhy()
    ns.specDigitsOn = false
    if not why and S and S.LinesNeedDigits() then
        local digitsWhy = DigitsWhy()
        ns.specDigitsOn = digitsWhy == nil
        if digitsWhy and not S.LinesIndependentWanted() then why = digitsWhy end
    end
    ns.specLinesOn = why == nil
    if S then S.linesWhy = why end
end

local function StartLines(now, resuming)
    readProof = nil
    ns.lineTyped, eventColors, ns.swingMissLines, ns.spellMissLines = false, nil, false, false
    ln.lineAt, ln.swingLineAt, ln.linesFrom = nil, nil, now
    LogWatch.ResetFw()
    ln.lineSeen = false
    ln.killingLineAt = nil
    ln.swingRequest = nil
    ns.linesWhy, ns.linesFailed, ns.linesSuspect = LinesWhy(), false, nil
    ns.linesOn = ns.linesWhy == nil
    ns.wfLinesWhy = WfLinesWhy()
    ns.wfLinesOn = ns.wfLinesWhy == nil
    ns.strikeLinesOn = StrikeLinesWanted() and LogWhy() == nil
    ns.fwLinesOn = ns.FlameWrathActive(true) and LogWatch.ItemListeners() == true and LogWhy() == nil
    LogWatch.SpecLines()
    -- The public line window belongs to Windfury. DEV may also keep its event
    -- sequence for seal diagnostics; it no longer reconstructs missing copies.
    ns.digitsOn = ((ns.DEV and ns.linesOn) or ns.wfLinesOn) and DigitsWhy() == nil
    ns.winOn = ns.digitsOn and (ns.linesOn or ns.wfLinesOn)
    D.WinReset()
    -- The swing that began the fight came in this frame, before it did:
    -- its window opens now, or its Windfury's extra attack has none.
    -- Or a frame before it: the extra attack's swing came
    -- after the fight began and took the window for its own, so its line was the swing's.
    if not resuming and ns.winOn and ln.mainSwingAt and now - ln.mainSwingAt >= 0 and now - ln.mainSwingAt <= C.PRE_COMBAT_SWING then
        D.WinSwing(ln.mainSwingAt, true, ln.mainSwingDuration)
    end
    if check.active then
        check.logWhy = LogWhy()
        check.mode = not check.logWhy and "events" or nil
        check.numbers = ns.wfLinesWhy
    end
end

local OnLine, OwnHit
local guidState = {}
do
-- Whether a colour is the player's own, c the own colour's channel: as it is, or as the game
-- highlights the player's killing blow (PARTY_KILL: times 1.5, at most 1; CombatLogUtil.lua).
local function Near(v, c, highlight)
    if highlight then c = math.min(1, c * 1.5) end
    return math.abs(v - c) <= C.LINE_TOLERANCE
end

-- COMBAT_LOG_MESSAGE normally carries a protected |K wrapper: never inspect
-- its contents, render them back, or derive identity from glyph metrics.
-- If an ordinary unprotected hyperlink is actually supplied, its spell ID
-- and destination are explicit evidence. This is a capability, not an
-- assumption about the current Forever combat client or historical traces.
-- Native format: Ketho/BlizzardInterfaceResources f3b334b (live),
-- Resources/GlobalStrings/enUS.lua:21845/21868/21869; filled by Blizzard's
-- CombatLogProcessor.lua:1332/1339/1348 with sourceGUID, spellId/0/originalEvent,
-- destGUID. Public format evidence does not prove nonsecret availability.
local function ReadLineSpell(text)
    if not (Plain(text) and type(text) == "string") or text:find("|K", 1, true) then return nil end
    local s1 = text:find("|Hspell:", 1, true)
    local id, event
    if s1 then
        if text:find("|Hspell:", s1 + 8, true) then return nil, nil, false end
        id, event = text:match("^|Hspell:(%d+):%d+:(%u[%u_]+)|h", s1)
    end
    local uPos = text:find("|Hunit:", 1, true)
    if not uPos then return (id and tonumber(id)), event end
    local u1, u2, n, pos = nil, nil, 0, uPos
    while true do
        local _, e, guid = text:find("|Hunit:([^:|]+):[^|]*|h", pos)
        if not e then break end
        n = n + 1
        if n == 1 then u1 = guid
        elseif n == 2 then u2 = guid
        else break end
        pos = e + 1
    end
    if n ~= 2 or type(_G.UnitGUID) ~= "function" then return (id and tonumber(id)), event end
    local ok, target = pcall(_G.UnitGUID, "target")
    local own, player = pcall(_G.UnitGUID, "player")
    local playerGuid
    if own and Plain(player) and type(player) == "string" then playerGuid = player end
    local playerOk = playerGuid ~= nil
    if playerGuid and playerGuid ~= u1 then return (id and tonumber(id)), event, false end
    local targetGuid
    if ok and Plain(target) and type(target) == "string" then targetGuid = target end
    local targetOk = targetGuid ~= nil
    if targetGuid and targetGuid ~= u2 then
        return (id and tonumber(id)), event, false, (playerOk and guidState.prev == u2) or nil
    end
    if not targetOk and playerOk and guidState.prev and guidState.prev == u2 then
        return (id and tonumber(id)), event, false, true
    end
    local identity = targetOk and playerOk
    local prevMatch = identity and guidState.prev == u2 or nil
    return (id and tonumber(id)), event, identity or nil, prevMatch
end

-- A line of the combat log window, by its colour. text: the line as the game wrapped it, handed
-- on for the window (Detect.lua) to keep, never read.
local lineSpell, lineIdentity, lineRejected
function OnLine(now, text, r, g, b)
    ln.lineKind, ln.lineRejected = nil, nil
    lineSpell, lineIdentity, lineRejected = nil, nil, nil
    if not readProof then return end
    local coreLines = ns.eventsReady and (ns.linesOn or ns.winOn or ns.strikeLinesOn or LogWatch.FwLive())
    if not (coreLines or ns.specLinesOn) then return end
    -- A pet out since the lines were taken up: under a foreign filter its lines look like the player's
    -- own. Start over as on any changed proof (OnEvent): no line is read while it is out.
    if readProof.foreign and Foreign.PetOut() ~= readProof.pet then
        D.Reset("log"); StartLines(now); return
    end
    local plain = Plain(r) and Plain(g) and Plain(b) and type(r) == "number" and type(g) == "number" and type(b) == "number"
    local spellID, spellEvent, identity, prevTargetMatch = ReadLineSpell(text)
    if ns.lineTyped then
        local event
    if plain and eventColors then
        local cc = readProof._colorCache
        local cr = cc and cc[r]
        local cg = cr and cr[g]
        local hit = cg and cg[b]
        if hit ~= nil then
            if hit then event = hit end
        else
            for i = 1, #eventColors do
                local color = eventColors[i]
                if Near(r, color.r) and Near(g, color.g) and Near(b, color.b) then event = color.event; break end
            end
            if not cc then cc = {}; readProof._colorCache = cc; readProof._colorCacheN = 0 end
            if (readProof._colorCacheN or 0) < 64 then
                if not cr then cr = {}; cc[r] = cr end
                if not cg then cg = {}; cr[g] = cg end
                cg[b] = event or false
                readProof._colorCacheN = (readProof._colorCacheN or 0) + 1
            end
        end
    end
        local isSpellMiss = event ~= nil and (C.SPELL_MISS_EVENTS[event] == true or (type(event) == "string" and event:sub(1, 12) == "SPELL_MISSED"))
        -- Only the spec features take lines in this fight: the detection's state stays as it was.
        if not coreLines then
            if event then
                local linked = spellEvent == event or (isSpellMiss and spellEvent == "SPELL_MISSED")
                -- The readable spell of the line too, whatever its target: enough to rule a line out.
                ns.Specs.OnLine(now, event, text, identity, (identity and linked) and spellID or nil, linked and spellID or nil)
            end
            return
        end
        if ns.sealClass and not event then D.LoseMissCoverage() end
        if ns.sealClass and ns.Ledger and identity ~= false then ns.Ledger.Line(now, event) end
        if ns.WindfuryLedger and identity ~= false then ns.WindfuryLedger.Line(now, event, text) end
        if ns.sealClass and event == "PARTY_KILL" and identity~=false then
            D.OnOwnKill(now)
            if ln.killingLineAt == now then D.OnSwingKilled(now) end
        end
        ln.killingLineAt = event == "SWING_DAMAGE" and identity ~= false and ln.swingLineAt == now and now or nil
        local linked = spellEvent == event or (isSpellMiss and spellEvent == "SPELL_MISSED")
        if ns.winOn then
            local kind = event and identity ~= false and "own" or "other"
            if event == "PARTY_KILL" and identity ~= false then kind = "kill" end
            local rawSpell = spellID
            if spellEvent and not linked then rawSpell = false end
            D.WinLine(now, text, kind, event, nil, identity and linked and spellID or nil,
                rawSpell, identity == true, (event and prevTargetMatch == true and linked) or nil)
        end
        ln.lineAt = nil
        if event == "SWING_DAMAGE" then
            local fw = ns.EndgameProcs and ns.EndgameProcs.flameWrathState
            if identity ~= false and fw and fw.shield then fw.shield.swing = now end
            if LogWatch.fwSpellAt == now then
                LogWatch.fwInterleaved = true
            elseif LogWatch.fwSpellAt ~= nil then
                LogWatch.ResetFw()
            end
            if ln.swingLineAt == now and identity~=false then D.OnSwingLanded(now, true); ln.swingLineAt, ln.swingRequest = nil, nil end
        elseif event == "SWING_MISSED" and ln.swingLineAt == now and identity ~= false then
            -- Preserve the known miss before a same-frame target change can
            -- cancel the deferred missing-line callback. A matching Echo may
            -- still correct this provisional result through the normal path.
            D.OnSwingLanded(now, false)
            ln.swingLineAt, ln.swingRequest = nil, nil
        elseif event == "SPELL_DAMAGE" or event == "RANGE_DAMAGE" or event == "DAMAGE_SHIELD"
            or event == "SPELL_PERIODIC_DAMAGE" then
            ln.lineAt, ln.lineKind = now, event
            -- An own damage line, on whatever unit: the frame it came in (Detect.lua, NameFrame).
            if ns.sealClass and identity ~= false then D.OnOwnSpellLine(now, event, spellID) end
            lineSpell, lineIdentity = spellID, identity
            lineRejected = identity == false or (spellID and spellEvent ~= event)
            ln.lineRejected = lineRejected
            if event == "SPELL_DAMAGE" and not lineRejected then
                if LogWatch.fwSpellAt == now then
                    LogWatch.fwSpellCredits = (LogWatch.fwSpellCredits or 0) + 1
                    LogWatch.fwSpellLines = (LogWatch.fwSpellLines or 0) + 1
                else
                    LogWatch.fwSpellAt, LogWatch.fwSpellCredits, LogWatch.fwSpellLines, LogWatch.fwInterleaved = now, 1, 1, false
                end
            elseif event == "SPELL_PERIODIC_DAMAGE" and LogWatch.fwSpellAt == now then
                LogWatch.fwInterleaved = true
            elseif LogWatch.fwSpellAt ~= nil then
                LogWatch.ResetFw()
            end
        elseif isSpellMiss and (identity ~= false or prevTargetMatch) then
            if identity ~= false and linked and spellID and (C.TOTEM_IDS[spellID] or TotemProc(spellID, now)) then
                D.OnTotemMiss(now, event)
            end
            -- A spell of the player's that did not land, in this frame (Detect.lua, NamedSeal).
            if ns.sealClass then
                local destination = identity == true and "target" or (prevTargetMatch and "previous")
                local verified = destination and linked and spellID
                D.OnOwnSpellMiss(now, verified and (JudgementHit(spellID) and 20271 or spellID), destination)
            end
        end
        if event then ln.lineSeen = true end
        -- The spec features' share: the typed own line, its text only to be drawn (Specs.lua).
        if ns.specLinesOn and event then
            ns.Specs.OnLine(now, event, text, identity, (identity and linked) and spellID or nil, linked and spellID or nil)
        end
        return
    end

end

-- A color credit is single-use, same-frame and only for a typed damage line.
-- It proves own-source rendering, not the spell or destination inside |K.
-- A readable contrary source/target/event/spell is a veto, never "unknown".
-- A confirmed ordinary seal link can resolve identity; protected adjacency
-- remains provisional: Detect rejects a conflicting direct-proc result or
-- a tick/extra-hit context before publication. No credit crosses a new line.
function OwnHit(now, action, school)
    local at = ln.lineAt
    local spell, identity, rejected = lineSpell, lineIdentity, lineRejected
    ln.lineAt, lineSpell, lineIdentity, lineRejected = nil, nil, nil, nil
    if not (Plain(action) and action == "WOUND") then return false end
    if at == now then
        if rejected then return false, ln.lineKind, "other" end
        local proof
        if spell then
            if C.CONS_TICKS[spell] then proof = "consecration"
            elseif SealHit(spell) then proof = identity and "seal" or nil
            else proof = "other" end
        end
        return true, ln.lineKind, proof, identity and (JudgementHit(spell) and 20271 or spell) or nil
    end
    -- Starting mid-frame hides earlier lines, not lines after the first one we received.
    -- In particular a lineless aura after two own hits is still lineless at combat entry.
    if (at and now - at <= C.LINE_LAG) or (now == ln.linesFrom and not ln.lineSeen) then return nil end
    -- No line for a Holy hit: were the lines turned off since (a tab switched), that tells nothing.
    if Plain(school) and type(school) == "number" and school % 4 >= 2 and KeepLogLines() then return nil end
    return false
end
end

-- A frame after a swing: no own line came for it, so it did not land, unless the lines were
-- turned off since. Each swing carries its own callback so a late timer from an earlier swing
-- never closes a newer one.
local function SwingUnheard(request)
    if ln.swingRequest ~= request then return end
    ln.swingRequest = nil
    local at = ln.swingLineAt
    ln.swingLineAt = nil
    if at and ns.linesOn and ns.LogProofValid(readProof) and not KeepLogLines() then D.OnSwingLanded(at, false) end
end

-- reopened: the lines had been off until this swing, which therefore cannot be told.
local function WaitForLine(now, reopened)
    ln.lineAt = nil
    if reopened or now == ln.linesFrom then
        ln.swingLineAt = nil
        return
    end
    ln.swingLineAt = now
    local request
    request = function() SwingUnheard(request) end
    ln.swingRequest = request
    ns.After(0, request)
end

-- The settings that make a line the player's own, as they stand at the start of the fight, and
-- what came of them ("own"); a replay of the log goes by them.
local function TraceLogSettings()
    if not LogLinesReady() then
        ns.Trace("CLCFG", "noaddon")
        return
    end
    local current, filters = _G.Blizzard_CombatLog_CurrentSettings, _G.Blizzard_CombatLog_Filters
    local s = current and current.settings or {}
    local mine = _G.COMBATLOG_FILTER_MINE
    local color = current and current.colors and current.colors.unitColoring and mine and current.colors.unitColoring[mine]
    local list = current and current.filters and current.filters[1] and current.filters[1].eventList
    local source = current and current.filters and current.filters[1] and current.filters[1].sourceFlags
    local _, enabled = pcall(C_CombatLog.AreFilteredEventsEnabled)
    ns.Trace("CLCFG", filters and filters.currentFilter, enabled and "on" or "off",
        string.format("line=%s/%s", tostring(s.lineColoring), tostring(s.lineColorPriority)),
        color and string.format("mine=%.2f,%.2f,%.2f", color.r, color.g, color.b) or "mine=?",
        string.format("swing=%s src=%s spell=%s own=%s ts=%s wfl=%s digits=%s icons=%s", tostring(list and list.SWING_DAMAGE),
            tostring(source and mine and source[mine]), tostring(list and list.SPELL_DAMAGE), ns.linesWhy or "on",
            tostring(s.timestamp), ns.wfLinesWhy or "on", ns.digitsOn and "on" or "off", tostring(s.unitIcons)))
end

-- For the trace only: the main hand's temporary enchant as the client tells it, field by field
-- (C_Item's list, and the older call's enchant ID where there is one), so that a recording shows
-- whether Windfury Weapon can be told from a shaman's other imbues. Nothing uses it yet: as it
-- stands, any imbue counts as Windfury that can be had (ns.WindfuryLikely).
local function TraceImbue()
    local slot = Enum and Enum.WeaponSlot and Enum.WeaponSlot.MainHand
    if slot and C_Item and C_Item.GetWeaponEnchantInfo then
        local ok, list = pcall(C_Item.GetWeaponEnchantInfo, slot)
        if ok and Plain(list) and type(list) == "table" then
            if #list == 0 then ns.Trace("IMB", "list", 0) end
            for i = 1, math.min(#list, 2) do
                local e, parts = list[i], {}
                if Plain(e) and type(e) == "table" then
                    for k, v in pairs(e) do
                        local t = type(v)
                        if Plain(k) and Plain(v) and (t == "number" or t == "boolean" or t == "string") then
                            parts[#parts + 1] = tostring(k) .. "=" .. tostring(v)
                        end
                    end
                    table.sort(parts)
                end
                ns.Trace("IMB", "list", i, #parts > 0 and table.concat(parts, ",") or "S")
            end
        else
            ns.Trace("IMB", "list", ok and "S" or "err")
        end
    end
    if _G.GetWeaponEnchantInfo then
        local ok, has, expires, _, id = pcall(_G.GetWeaponEnchantInfo)
        if ok then ns.Trace("IMB", "mh", has, id, (Plain(expires) and type(expires) == "number") and math.floor(expires / 1000) or nil) end
    end
end

-- trusted.weapon: the client has once reported the weapon's cooldown active, under any of its IDs
-- (439440, 16361, a name-matched rank: one weapon, one cooldown). Forever's
-- client reported 439440 inactive at every proc of a shaman's test ("CD439440=2 ... active=0"); for an
-- ID never seen active, inactive tells nothing.
local weaponAPI = { serial=0, spells={}, trusted={} }
local function ReadGUID(unit)
    if type(_G.UnitGUID) ~= "function" then return nil end
    local ok, guid = pcall(_G.UnitGUID, unit)
    if ok and Plain(guid) and type(guid) == "string" then return guid end
end

-- Strictly out-of-combat C_DamageMeter diagnostic cross-check for /hc check (counts only: never reads amounts,
-- player names or secret values; zero impact during combat or on clients without C_DamageMeter).
function LogWatch.SampleDM()
    local dm = _G.C_DamageMeter
    if not (Plain(dm) and type(dm) == "table") then
        LogWatch.dmSummary = "off"
        return
    end
    if inCombat or InCombatLockdown() then return end
    local ok, summary = pcall(function()
        local getSess = dm.GetCombatSessionFromType
        local getSrc = dm.GetCombatSessionSourceFromType
        if type(getSess) ~= "function" and type(getSrc) ~= "function" then return "off" end
        local e = _G.Enum
        local sessEnum = e and (e.DamageMeterSessionType or e.DamageMeterCombatSessionType)
        local sessType = (sessEnum and Plain(sessEnum.Current) and sessEnum.Current) or 1
        local metricEnum = e and e.DamageMeterType
        local metric = (metricEnum and Plain(metricEnum.DamageDone) and metricEnum.DamageDone) or 0
        local pGuid = ReadGUID("player")
        local spells
        if type(getSrc) == "function" and pGuid then
            local okS, src = pcall(getSrc, sessType, metric, pGuid)
            if okS and PublicTable(src) then
                local list = src.combatSpells or src.spells
                if PublicTable(list) then spells = list end
            end
        end
        if not spells and type(getSess) == "function" then
            local okC, sess = pcall(getSess, sessType, metric)
            if okC and PublicTable(sess) and PublicTable(sess.combatSources) then
                local sources = sess.combatSources
                for i = 1, #sources do
                    local s = sources[i]
                    if PublicTable(s) and ((Plain(s.isLocalPlayer) and s.isLocalPlayer == true)
                        or (pGuid and Plain(s.sourceGUID) and s.sourceGUID == pGuid)) then
                        local list = s.combatSpells or s.spells
                        if PublicTable(list) then spells = list end
                        break
                    end
                end
            end
        end
        if not PublicTable(spells) then return "none" end
        local totHits, wpnHits, sealHits = 0, 0, 0
        local totSeen, wpnSeen, sealSeen = false, false, false
        for i = 1, #spells do
            local sp = spells[i]
            if PublicTable(sp) then
                local sid = sp.spellID or sp.spellId
                if Plain(sid) and type(sid) == "number" then
                    local rawCnt = sp.hitCount or sp.totalHits or sp.castCount or sp.count
                    local cnt = (Plain(rawCnt) and type(rawCnt) == "number" and rawCnt >= 0 and rawCnt < 10000) and math.floor(rawCnt) or nil
                    if C.TOTEM_IDS[sid] or sid == 10612 then
                        totSeen = true
                        if cnt then totHits = totHits + cnt end
                    elseif sid == C.WEAPON_PROC or sid == 16361 then
                        wpnSeen = true
                        if cnt then wpnHits = wpnHits + cnt end
                    elseif ns.sealClass and (sid == 20424 or sid == 25736 or sid == 25742 or SealHit(sid) ~= false) then
                        sealSeen = true
                        if cnt then sealHits = sealHits + cnt end
                    end
                end
            end
        end
        local parts = {}
        if totSeen then
            local shown = (check.totem.one or 0) + (check.totem.two or 0)
            parts[#parts + 1] = "tot=" .. (totHits > 0 and tostring(totHits) or "y") .. "/" .. tostring(shown)
        end
        if wpnSeen then
            local shown = (check.weapon.one or 0) + (check.weapon.two or 0)
            parts[#parts + 1] = "wpn=" .. (wpnHits > 0 and tostring(wpnHits) or "y") .. "/" .. tostring(shown)
        end
        if sealSeen then
            parts[#parts + 1] = "seal=" .. (sealHits > 0 and tostring(sealHits) or "y") .. "/" .. tostring(check.seals or 0)
        end
        return #parts > 0 and table.concat(parts, ",") or "none"
    end)
    LogWatch.dmSummary = (ok and type(summary) == "string") and summary or "none"
end

local function OnCombatState(entering)
    inCombat = entering
    LogWatch.InvalidateProof()
    ns.inCombat = entering
    if entering then
        ns.ForgetClass()
        ns.ForgetKnown()
    end
    ForgetShamanCache()
    weaponAPI.serial = weaponAPI.serial + 1
    if next(weaponAPI.spells) ~= nil then weaponAPI.spells = {} end
    if entering then
        if ns.sealClass and not (ns.registered and ns.registered.PLAYER_TALENT_UPDATE
            and ns.registered.TRAIT_CONFIG_UPDATED and ns.registered.ACTIVE_COMBAT_CONFIG_CHANGED) then
            D.OnWrathKnown(nil, true)
            eyeKnown = nil
        end
        guidState.player, guidState.target, guidState.prev = ReadGUID("player"), ReadGUID("target"), nil
        local now = ns.Now()
        check.Begin(now, ln.mainSwingAt and now - ln.mainSwingAt >= 0 and now - ln.mainSwingAt <= C.PRE_COMBAT_SWING)
        local ok, grouped = pcall(IsInGroup)
        if ok and Plain(grouped) and type(grouped) == "boolean" then check.grouped = grouped else check.grouped = nil end
        StartLines(ns.Now())
    else
        guidState.prev = nil
        D.LoseMissCoverage()
        check.active = false
        ns.linesOn, ln.lineAt, ln.swingLineAt = false, nil, nil
        castAtId[16559], castAtId[16560] = nil, nil
        castAtId[1306682], castAtId[1306683], castAtId[1306684] = nil, nil, nil
        for k in pairs(LogWatch.cdAtId) do LogWatch.cdAtId[k] = nil end
        LogWatch.ResetFw()
        LogWatch.SampleDM()
        ns.wfLinesOn, ns.winOn, ns.strikeLinesOn, ns.fwLinesOn = false, false, false, false
        ns.specLinesOn, ns.specDigitsOn = false, false
        if ns.Specs then ns.Specs.linesWhy = "nofight" end
        -- The addon's own font came in the fight: what was set before it takes it now.
        ns.HouseFontRefresh()
    end
    if ns.db.trace then
        local _, instance = IsInInstance()
        ns.Trace("COMBAT", entering and 1 or 0, ns.InGroup() and "group" or "solo", ns.WindfuryLikely() and "wf" or "nowf",
            ns.TargetPlate() and "plate" or "noplate", Plain(instance) and instance or "?")
        pcall(TraceImbue)
        -- Whether an amount can be shown from a line, and what the check of the fonts found.
        if entering then ns.Trace("AMTF", DigitsWhy() or "ok", ns.amountCheck) end
        if entering then pcall(TraceLogSettings) end
    end
    if entering then KeepLogLines() else ReleaseLogLines() end
    ns.Twist.OnCombat(entering)
    if ns.MeleeRange then ns.MeleeRange.OnCombat(entering, C.PRE_COMBAT_SWING) end
    if entering then
        if ns.unlocked then ns.SetUnlocked(false) end
    else
        if ns.eventsPending or LogWatch.linesPending then ns.ApplyEvents() end
        ns.Twist.OnCombatEnd()
        ReadWrath()
        gear.checked = nil
        gear.seq, gear.rTries, gear.tTries, gear.pending = gear.seq + 1, 0, 0, false
        if ns.sealClass then HolyGearClear() end
        ReadSeal()
        if ns.db.trace and lastAmount ~= nil then
            ns.After(1, function() ns.Trace("AMT", Plain(lastAmount) and "plain" or "secret") end)
        end
    end
end

-- SpellSharedDocumentation.lua:26/30: isActive is NeverSecret; isOnGCD is
-- trusted only in a cooldown-event response. Read each flag independently,
-- through pcall. Public zero start/duration can independently veto an unknown
-- active response; no protected timing value is inspected or calculated.
-- Totem has no evidenced ICD (WCL B5: 101 ms minimum), so its isActive flag
-- cannot safely name a new proc and is deliberately not used as a proc anchor.
local function ReadWeaponActive(id, eventResponse)
    local get = C_Spell and C_Spell.GetSpellCooldown
    if type(get) ~= "function" then return nil end
    local info = get(id)
    if not PublicTable(info) then return nil end
    local value = info.isActive
    if not Plain(value) or type(value) ~= "boolean" then value = nil end
    if value == nil and Plain(info.startTime) and Plain(info.duration)
        and info.startTime == 0 and info.duration == 0 then value = false end
    -- Each field has its own readability: a public GCD-only flag still vetoes
    -- a named candidate when isActive is missing or protected.
    return value, eventResponse and Plain(info.isOnGCD) and info.isOnGCD == false,
        eventResponse and Plain(info.isOnGCD) and info.isOnGCD == true
end
local function SampleWeapon(at, count, observeOnly, eventResponse, id)
    id = id or C.WEAPON_PROC
    local sample = weaponAPI.spells[id]
    if not sample then sample = {}; weaponAPI.spells[id] = sample end
    local ok, active, noGCD, gcdOnly = pcall(ReadWeaponActive, id, eventResponse)
    if count then check.cdAsked = check.cdAsked + 1 end
    if not ok or active == nil then
        sample.falseAt = nil
        return false, nil, nil, ok and gcdOnly
    end
    if count then
        check.cdRead = check.cdRead + 1
        if active then check.cdActive = check.cdActive + 1 end
    end
    local now = ns.Now()
    -- isOnGCD is trustworthy only in SPELL_UPDATE_COOLDOWN (Blizzard's
    -- SpellSharedDocumentation.lua:30). Timers may observe a baseline but
    -- cannot confirm a proc, even if a mock/client returns isOnGCD=false.
    -- Cooldown responses and inactive baselines belong to the queried ID.
    -- 16361 and name-matched ranks need not share 439440's state. Only the
    -- generic notification/timer path probes the canonical strike spell.
    local edge = eventResponse and noGCD and sample.falseAt and now-sample.falseAt <= .20 and active
    if active == true then weaponAPI.trusted.weapon = true end
    if active == false then
        sample.falseAt = now
        -- Inactive is a veto only where the client tracks this cooldown at all.
        if weaponAPI.trusted.weapon then D.ObserveWeaponInactive(now) end
    elseif eventResponse then sample.falseAt = nil end
    if edge then
        check.cdEdges = check.cdEdges + 1
        if not observeOnly and ns.ProcsOn() and ns.ProcListening("windfury") then D.OnWeaponActive(now, at) end
    end
    return true, active, edge, gcdOnly
end
local function CheckWeaponCooldown(now, extra, storm)
    if not check.active or check.class ~= "SHAMAN" then return end
    weaponAPI.serial = weaponAPI.serial + 1
    local serial = weaponAPI.serial
    -- An intervening extra could itself have procced the weapon. Do not sign
    -- its parent's context from a later edge. The named event remains usable.
    if extra and next(weaponAPI.spells) ~= nil then weaponAPI.spells = {} end
    if not extra then D.PrepareWeaponProbe(now, storm) end
    local readable = SampleWeapon(now, true)
    if extra or not readable or not ns.wfAmounts then return end
    local delays = C.WEAPON_PROBE_DELAYS
    for i = 1, #delays do
        ns.After(delays[i], function()
            if not check.active or weaponAPI.serial ~= serial or ns.Now()-now > .200001 then return end
            SampleWeapon(now, false)
        end)
    end
end

-- What happened to the player, listened to for the test of Windfury's lines only: a heal tells
-- that the line before it was a heal's, and no extra attack's.
local function OnPlayerCombat(action, flag)
    -- A hit taken that can be a critical strike (Eye for an Eye): a crit's own flag, and those a
    -- crit may carry instead (absorbed, blocked, resisted in part). Unreadable is no proof.
    local why
    if not (Plain(action) and Plain(flag)) then why = "eye~"
    elseif (action == "WOUND" and flag ~= nil and flag ~= "" and flag ~= "CRUSHING" and flag ~= "GLANCING")
        or action == "ABSORB" then
        why = "eye"
    end
    if why then
        local i = EyeTaken(why)
        if eyeKnown ~= false and inCombat and ns.sealClass and D.OnEyeStrike(ns.Now()) then eye.used[i] = true end
    end
    if why == "eye~" then return end
    if action ~= "HEAL" then return end
    if inCombat then ns.Trace("UCP", action) end
    if ns.winOn then D.WinHeal(ns.Now()) end
end

-- Keep one timer while the addon's own font is pending, including unusually slow client starts: the shipped house
-- font HIVE Highway and Overpass (the client loads a file only once a text asks for it), and a chosen Expressway,
-- which HouseFont stops waiting for after a while (Media.lua).
local houseTimer = false
local function CheckHouseFont()
    houseTimer = false
    if not ns.HouseFontOpen() then return end
    ns.HouseFont()
    if ns.HouseFontOpen() then
        houseTimer = true
        ns.After(1, CheckHouseFont)
    end
end

-- Lua 5.1 allows a function 60 upvalues and this file's main chunk 200 locals (luac5.1 -l -l): OnEvent's
-- longest branches are functions of their own, kept with it in one block so the main chunk gains no local.
local OnEvent
do
    -- SPELL_UPDATE_COOLDOWN, on its own for the upvalue limit.
    local function OnCooldownEvent(a1, a2)
        if a1 == nil and check.active and check.class == "SHAMAN" then SampleWeapon(nil, false, false, true) end
        -- Fires for the player's own spells only, and names the spell of a proc in the frame of
        -- its hit (Forever Simple Combat Text's records: Consecration, Touch of the Grave, a seal's
        -- hit). Windfury Weapon's proc (439440) comes in the frame of the swing it gave extra
        -- attacks to: a sign of the player's own Windfury, in a group too, though only in a fight
        -- and with that swing, since the same event comes again as the cooldown ends. The rest
        -- only for the trace, to learn which hits name their spells.
        if Plain(a1) and type(a1) == "number" then
            local now, since, duration = ns.Now(), nil, nil
            local procsOn = ns.ProcsOn()
            if inCombat then
                local ep = ns.EndgameProcs
                local ap = ep and ep.state and not ep.state.itemsPaused and ep.state.activeProcs
                if not ap or next(ap) ~= nil then LogWatch.cdAtId[a1] = now end
                if ep then
                    if ep.NoteObservedProc then ep.NoteObservedProc(now, a1, true) end
                    if ep.NoteShieldSpell then ep.NoteShieldSpell(now, a1) end
                    if ep.NoteShadowName then ep.NoteShadowName(now, a1) end
                    if a1 == 1260198 and ep.NoteShadowProcVeto then ep.NoteShadowProcVeto(now) end
                end
            end
            -- Every weapon callback, in a fight or not: a later one may be its end.
            if a1 == C.WEAPON_PROC or a1 == 16361 then D.WeaponRaw(now) end
            -- Windfury's: how its cooldown stands, where the client says (the trace keeps it, to
            -- learn how long it runs and whether its end comes as an event too).
            -- Windfury Totem's proc of any rank, by its name (TotemProc), besides the known IDs.
            local totem = inCombat and TotemProc(a1, now) or false
            -- Windfury Weapon's proc of an ID not known yet, by its name: taken as its known one.
            local weapon = inCombat and not C.WINDFURY_CD[a1] and not totem and WeaponProc(a1, now) or false
            if weapon then D.WeaponRaw(now) end
            if check.active then
                if a1 == 17152 and ns.sealClass then
                    D.RecNote(now, "C17152")
                    D.RecMark(now, "seal")
                end
                if a1 == 439440 then check.weaponCD = check.weaponCD + 1 end
                if check.cd[a1] ~= nil then check.cd[a1] = check.cd[a1] + 1
                elseif totem then check.cd.other = check.cd.other + 1 end
            end
            local windfury = C.WINDFURY_CD[a1] or totem or weapon
            -- Remember raw signals even when the HoJ sound is first enabled just after the callback.
            if windfury or (not inCombat and (TotemProc(a1, now) or WeaponProc(a1, now))) then
                D.HojWindfury(now)
            end
            if windfury and inCombat and D.RecNote then D.RecNote(now, "C", a1); D.RecMark(now) end
            -- A named foreign callback cannot consume a weapon baseline or
            -- positively sign its swing. Unnamed callbacks still probe 439440.
            if windfury and inCombat then since, duration = CooldownSince(a1, now) end
            if inCombat and ns.db.trace then
                ns.Trace("CD", a1, Plain(a2) and a2 or nil, since and string.format("%.3f", since), duration)
            end
            -- Between a line and a hit: that hit is not the line's own (Detect.lua, D.WinBreak).
            if ns.winOn then
                D.WinBreak(now, a1 == C.WEAPON_PROC or a1 == 16361 or weapon,
                    totem or C.TOTEM_IDS[a1] or a1 == 10612)
            end
            -- Echo also establishes the capability if talent data were unavailable, even when
            -- the combat-log renderer is off. The window itself still checks its age.
            if inCombat and ns.sealClass then D.WinEcho(now, a1) end
            -- A seal's hit: which seal's came first in the frame (Detect.lua, SealFirst).
            if inCombat and ns.sealClass and procsOn then
                local kind = SealHit(a1)
                if kind then ns.Detect.OnSealCooldown(now, kind) end
                if ns.wfLinesOn then
                    if a1 == 1260198 then D.OnTouchCooldown(now)
                    elseif C.CONS_CASTS[a1] then D.OnGroundCooldown(now, a1) end
                end
                if JudgementHit(a1) then D.OnJudgementCooldown(now) end
                -- Which of the player's Holy spells this frame names (Detect.lua, NameFrame): a seal's hit
                -- by its family, anything else that hits with Holy at once as "other".
                local named = ns.HolyNamed(a1, kind)
                if named then D.OnHolyNamed(now, named) end
                if ns.Ledger and (named or totem) then ns.Ledger.Name(now, named or "W") end
            end
            if C.CONS_TICKS[a1] and inCombat and ns.sealClass then D.OnConsecrationCooldown(now) end
            -- Windfury Totem's proc, a paladin's: its extra attack hits with the seal that is up once more
            -- (Detect.lua, TotemPosition). For the seals' count, whatever the Windfury setting is.
            if totem and ns.sealClass and procsOn then D.OnTotemExtra(now) end
            if windfury and inCombat and ns.ProcListening("windfury") and procsOn then
                -- Not begun now: a cooldown the client says has run for a while already, or none
                -- running where the client has told one before (its end; a client that never tells
                -- one may not know the spell, and the event is judged by its time as before).
                -- Begun now, by the client's word: a proc, whatever its time since the last.
                local old, fresh = false, false
                if since ~= nil then
                    if duration > 0 then
                        cdTold[a1], old = true, since > C.CD_FRESH
                        fresh = not old
                    else
                        old = cdTold[a1] == true
                    end
                end
                local active, edge, untracked
                if a1 == C.WEAPON_PROC or a1 == 16361 or weapon then
                    -- isActive is independently readable even when the timing
                    -- fields are secret. An end seeds the next rising edge;
                    -- observing false must never itself confirm a proc.
                    local _, value, rose, gcdOnly = SampleWeapon(now, false, true, true, a1)
                    active, edge = value, rose
                    -- Public zero timing is also negative evidence when the
                    -- active flag is unavailable; it needs no earlier public
                    -- duration. A readable true flag keeps its own contract.
                    if active == nil and since ~= nil and duration == 0 then active = false end
                    -- A client that never reported this cooldown active (Forever)
                    -- does not track it: its inactive is no end.
                    if active == false and not weaponAPI.trusted.weapon then active, untracked = nil, value == false end
                    -- An explicitly GCD-only response is not this weapon's
                    -- cooldown. Revoke any unresolved candidate as for an end.
                    if gcdOnly then active = false end
                    if active == false then old = true end
                end
                D.OnWindfuryCooldown(now, old, fresh, weapon and C.WEAPON_PROC or a1, totem, active, edge, untracked)
            end
            if inCombat and ns.WindfuryLedger and ns.ProcListening("windfury") and procsOn then
                ns.WindfuryLedger.Named(now, a1, (totem or C.TOTEM_IDS[a1]) and true or false)
            end
        end
    end

    -- A moment after the start: was the filter kept? Where a lost one stands again, the reload its colours need is offered anew.
    local function StartLogHint()
        local ok, again = pcall(ns.JudgeLogLeft, true)
        if ok and again then
            ns.db.logColorsPrompted = false
            LogColorsPopup()
        end
        ns.RefreshLogHint()
    end
    -- PLAYER_ENTERING_WORLD, on its own for the upvalue limit.
    local function OnEnterWorld()
        LogWatch.InvalidateProof()
        entered = true
        ClearSpellNameMisses()
        ForgetShamanCache()
        ns.ForgetClass()
        ns.ForgetKnown()
        gear.clear, gear.checked, gear.changedAt, gear.sig, eyeKnown = nil, nil, ns.Now(), nil, nil
        gear.seq, gear.rTries, gear.tTries, gear.pending = gear.seq + 1, 0, 0, false
        cdTold = {}
        -- A loading screen or a reload: what the client told of the weapon's cooldown
        -- starts anew, and so does the history of its callbacks (Detect.lua, WeaponRaw).
        weaponAPI.trusted = {}
        D.WeaponListening(nil, false)
        D.ClearHoj()
        hojCoverage = { loading = hojCoverage.loading, hadSource = hojCoverage.hadSource }
        inCombat = UnitAffectingCombat("player") == true
        ns.inCombat = inCombat
        ns.ApplyEvents()
        ns.HojCoveredSince()
        -- In a fight ApplyEvents may stop early; the events stay registered across a loading
        -- screen, so listening starts anew from here.
        D.WeaponListening(ns.Now(), ns.eventsReady and ns.registered.SPELL_UPDATE_COOLDOWN == true)
        if inCombat and not check.active then OnCombatState(true)
        elseif not inCombat and ns.MeleeRange then ns.MeleeRange.OnCombat(false) end
        LogColorsPopup()
        ns.After(1, ns.Twist.Apply)
        -- The combat log may have loaded before the world was entered; its quick buttons stand a moment later.
        ns.HookLogFilter()
        ns.After(1, StartLogHint)
        BuildSeals()
        ReadSeal()
        if not inCombat then ReadBuffs() end
        if ns.RegisterOptions then
            local ok, err = pcall(ns.RegisterOptions)
            if not ok then ns.lastError = ns.ErrorText(err); ns.NoteError("options", err) end
        end
        -- A /reload after an update loads no file that is new. Said once, and only until WoW is started again.
        if not ns.RuntimeComplete() and not ns.restartNoted then
            ns.restartNoted = true
            ns.Print(ns.L.RESTART_AFTER_UPDATE)
        end
        -- The addon's own font stands a moment after a fresh start of the game (Media.lua,
        -- HouseFont): asked for until it does, so that nothing waits for a /reload.
        if not houseTimer and ns.HouseFontOpen() then
            houseTimer = true
            ns.After(0.5, CheckHouseFont)
        end
        -- The amount fonts are loaded by the client once their own texts are laid out (Media.lua):
        -- when they stand is kept in the diagnostic log.
        if ns.db.trace then
            for _, delay in ipairs({ 0, 5, 30 }) do
                ns.After(delay, function() ns.Trace("AMTF", ns.LineAmountsWhy(ns.LinePx()) or "ok", ns.amountCheck, "world+" .. delay) end)
            end
        end
    end

    local function AloneWithoutPet()
        return (not ns.InGroup()) and Foreign.PetOut() == false
    end

    local function CheckLogProof()
        if not inCombat then return end
        local now = ns.Now()
        if readProof then
            if LogWatch.proofAt == now and LogWatch.proofRef == readProof then
                local cur, saved = _G.Blizzard_CombatLog_CurrentSettings, _G.Blizzard_CombatLog_Filters
                if Plain(cur) and cur == LogWatch.proofCur and Plain(saved) and saved == LogWatch.proofSaved then
                    local idx = (type(saved) == "table" and Plain(saved.currentFilter)) and saved.currentFilter or nil
                    if idx == LogWatch.proofIdx and LogWatch.QuickSame(readProof) then
                        return
                    end
                end
            end
            if ns.LogProofValid(readProof) then
                local cur, saved = _G.Blizzard_CombatLog_CurrentSettings, _G.Blizzard_CombatLog_Filters
                if Plain(cur) and Plain(saved) then
                    local idx = (type(saved) == "table" and Plain(saved.currentFilter)) and saved.currentFilter or nil
                    LogWatch.proofAt, LogWatch.proofRef = now, readProof
                    LogWatch.proofCur, LogWatch.proofSaved, LogWatch.proofIdx = cur, saved, idx
                end
                return
            end
            LogWatch.InvalidateProof()
        else
            if not ns.registered.COMBAT_LOG_MESSAGE then return end
            -- Skip probing LogStatus when no combat-log reader wants lines in this fight.
            local ep = ns.EndgameProcs
            local noDp = ep and ep.state and not ep.state.itemsPaused and ep.state.activeProcs and next(ep.state.activeProcs) == nil
            if ns.linesWhy == "setting" and (ns.wfLinesWhy == "setting" or ns.wfLinesWhy == "nowf")
                and noDp and not (ns.Specs and ns.Specs.linesWhy ~= "setting") then
                return
            end
            if LogWatch.proofAt == now and LogWatch.proofRef == false then
                local cur, saved = _G.Blizzard_CombatLog_CurrentSettings, _G.Blizzard_CombatLog_Filters
                if Plain(cur) and cur == LogWatch.proofCur and Plain(saved) and saved == LogWatch.proofSaved then
                    local idx = (type(saved) == "table" and Plain(saved.currentFilter)) and saved.currentFilter or nil
                    if idx == LogWatch.proofIdx and LogWatch.QuickSame(LogWatch.cache) then
                        return
                    end
                end
            end
            if ns.LogStatus() ~= nil then
                local cur, saved = _G.Blizzard_CombatLog_CurrentSettings, _G.Blizzard_CombatLog_Filters
                if Plain(cur) and Plain(saved) then
                    local idx = (type(saved) == "table" and Plain(saved.currentFilter)) and saved.currentFilter or nil
                    LogWatch.proofAt, LogWatch.proofRef = now, false
                    LogWatch.proofCur, LogWatch.proofSaved, LogWatch.proofIdx = cur, saved, idx
                end
                return
            end
            LogWatch.InvalidateProof()
        end
        -- A changed proof discards old assignment contexts, while future
        -- independent proc confirmations still work with the log unavailable.
        D.Reset("log")
        StartLines(now)
        if ns.HideLogMessages then ns.HideLogMessages() end
    end

    local function OnUnitCombat(a1, a2, a3, a4, a5)
        if not Plain(a1) then
            if ns.winOn and not ns.wfAmounts then D.DropTotemLine() end
            return
        end
        if a1 == "player" then
            ln.lineAt, ln.killingLineAt = nil, nil
            if LogWatch.fwSpellAt ~= nil then LogWatch.ResetFw() end
            local fw = ns.EndgameProcs and ns.EndgameProcs.flameWrathState
            if fw and fw.shield and Plain(a2) and a2 == "WOUND" and Plain(a5) and a5 == 1 then
                fw.shield.taken = ns.Now()
            end
            OnPlayerCombat(a2, a3)
            return
        end
        if a1 ~= "target" then
            -- Nothing waits on another unit's report (no own line to keep or drop, no Windfury
            -- window): everything below would leave the state as it is, so the identity is not asked.
            if ln.lineAt == nil and ln.killingLineAt == nil and LogWatch.fwSpellAt == nil and not ns.winOn then return end
            -- A heal on another unit can never be the destination of our own hostile damage line
            -- (nor a foreign hostile report), so bypass UnitIsUnit/UnitCanAttack immediately.
            if Plain(a2) and a2 == "HEAL" then return end
            -- Generic UNIT_COMBAT also delivers target aliases. Only a proven
            -- identical alias can retain the preceding own line; never ingest
            -- this report's protected amount or call OnTargetHit for it.
            local ok, same
            if _G.UnitIsUnit then ok, same = pcall(_G.UnitIsUnit, a1, "target") end
            if not (ok and Plain(same) and same == true) then
                -- A report on a provably friendly unit (party/raid/pet) can never be
                -- the destination of our own hostile SPELL_DAMAGE line. Keep lineAt, Flame Wrath
                -- credits and Windfury Totem physPending intact across friendly group combat.
                local friendly, hostile = false, false
                if _G.UnitCanAttack then
                    local okA, can = pcall(_G.UnitCanAttack, "player", a1)
                    if okA and Plain(can) then
                        if can == false then friendly = true
                        elseif can == true then hostile = true end
                    end
                end
                if not friendly then
                    local now = ns.Now()
                    -- Ignore same-frame non-nameplate aliases (mouseover/focus/bossN and dungeon/raid compound
                    -- *target tokens whose UnitIsUnit comparison returns a secret bool) for an already-handled
                    -- off-target nameplate so they never wipe remaining batched AoE credits in the same frame.
                    if type(a1) == "string" and a1:sub(1, 9) ~= "nameplate"
                        and LogWatch.lastPlateAt == now and LogWatch.lastPlateUnit then
                        local okAlias, samePlate
                        if _G.UnitIsUnit then okAlias, samePlate = pcall(_G.UnitIsUnit, a1, LogWatch.lastPlateUnit) end
                        local restrictedAlias = (a1:sub(1, 4) == "boss" or (okAlias and not Plain(samePlate)))
                            and Plain(a2) and a2 == "WOUND"
                            and Plain(a5) and a5 == LogWatch.lastPlateSchool
                            and LogWatch.fwSpellAt == now and (LogWatch.fwSpellCredits or 0) > 0
                        if (okAlias and Plain(samePlate) and samePlate == true) or restrictedAlias then return end
                    end
                    local keepBatch = false
                    if hostile and ok and Plain(same) and same == false
                        and type(a1) == "string" and a1:sub(1, 9) == "nameplate"
                        and Plain(a2) and a2 == "WOUND"
                        and Plain(a5) and type(a5) == "number" and a5 ~= 1 then
                        CheckLogProof()
                        if LogWatch.fwSpellAt ~= nil and LogWatch.fwSpellAt ~= now then LogWatch.ResetFw() end
                        local directLine = ln.lineAt == now and ln.lineKind == "SPELL_DAMAGE" and not ln.lineRejected
                        local hasCredit = LogWatch.fwSpellAt == now and (LogWatch.fwSpellCredits or 0) > 0
                        if (directLine or hasCredit) and LogWatch.FwLive() then
                            local ep = ns.EndgameProcs
                            local procDef = ep and ep.state and ep.state.activeProcs and ep.state.activeProcs[a5]
                            if procDef and not procDef.requireObserved
                                and ep.HasActiveDamageProcSchool and ep.HasActiveDamageProcSchool(a5)
                                and ep.OnPlateSpellHit then
                                local observed = ep.DamageProcObserved
                                    and ep.DamageProcObserved(a5, now, castAtId, LogWatch.cdAtId) == true
                                local soloSafe = AloneWithoutPet() and (directLine or not procDef.isFlameWrath)
                                if observed or soloSafe then
                                    local consumed = ep.OnPlateSpellHit(a1, now, a2, a3, a4, a5, true, "SPELL_DAMAGE", nil, observed) == true
                                    if consumed then
                                        LogWatch.lastPlateUnit, LogWatch.lastPlateAt, LogWatch.lastPlateSchool = a1, now, a5
                                    end
                                    if LogWatch.fwSpellAt == now and (LogWatch.fwSpellCredits or 0) > 0 then
                                        LogWatch.fwSpellCredits = LogWatch.fwSpellCredits - 1
                                        keepBatch = consumed or LogWatch.fwSpellCredits > 0
                                    end
                                elseif directLine and ep.HoldPlateHit then
                                    -- In a group, not named yet: the name may still come with this frame's end.
                                    ep.HoldPlateHit(a1, now, a2, a3, a4, a5, castAtId, LogWatch.cdAtId)
                                    LogWatch.lastPlateUnit, LogWatch.lastPlateAt, LogWatch.lastPlateSchool = a1, now, a5
                                    if LogWatch.fwSpellAt == now and (LogWatch.fwSpellCredits or 0) > 0 then
                                        LogWatch.fwSpellCredits = LogWatch.fwSpellCredits - 1
                                        keepBatch = LogWatch.fwSpellCredits > 0
                                    end
                                end
                            end
                        end
                    end
                    -- A seal credit is independent of DEV, digit fonts and the
                    -- optional Windfury collector. Unknown aliases are no proof.
                    ln.lineAt, ln.killingLineAt, ln.lineRejected = nil, nil, nil
                    if not keepBatch and LogWatch.fwSpellAt ~= nil then LogWatch.ResetFw() end
                    if ns.winOn and not ns.wfAmounts then D.DropTotemLine() end
                    if ns.winOn and ok and Plain(same) and same == false and Plain(a2) then
                        D.WinForeign(now, a2)
                    end
                end
            end
            return
        end
        local plainA2 = Plain(a2)
        local needOwn = ns.linesOn or ns.strikeLinesOn or (ns.sealClass and ns.winOn and ns.wfLinesOn)
        local fwLineReady
        if not needOwn then
            fwLineReady = LogWatch.FwLive()
            needOwn = fwLineReady
        end
        if not readProof or needOwn or ns.winOn or not (plainA2 and a2 == "WOUND") then
            CheckLogProof()
        end
        ln.killingLineAt = nil
        if ns.DEV then
            if not Plain(a4) then ns.count.secretAmount = ns.count.secretAmount + 1 end
            if ns.db and ns.db.trace then
                lastAmount = a4
                ns.Trace("UC", a2, a3, a4, a5)
            end
        end
        local now, own, kind, spellProof, hitSpell = ns.Now(), nil, nil, nil, nil
        -- Totem attribution needs to account for neighbouring Holy hits
        -- even when the paladin disabled seal cards and their sounds.
        if needOwn then
            own, kind, spellProof, hitSpell = OwnHit(now, a2, a5)
        end
        if LogWatch.fwSpellAt ~= nil and LogWatch.fwSpellAt ~= now then LogWatch.ResetFw() end
        if plainA2 and a2 == "WOUND" and LogWatch.fwSpellAt == now then
            if own == true and kind == "SPELL_DAMAGE" then
                LogWatch.fwSpellCredits = math.max(0, (LogWatch.fwSpellCredits or 0) - 1)
            elseif own ~= true and (LogWatch.fwSpellCredits or 0) > 0
                and ((LogWatch.fwSpellLines or 0) >= 2 or LogWatch.fwInterleaved) then
                if fwLineReady == nil then fwLineReady = LogWatch.FwLive() end
                local ep = ns.EndgameProcs
                local procDef = Plain(a5) and type(a5) == "number" and ep and ep.state and ep.state.activeProcs and ep.state.activeProcs[a5]
                local reqObs = procDef and procDef.requireObserved == true
                local obsProc = reqObs and ep.DamageProcObserved
                    and ep.DamageProcObserved(a5, now, castAtId, LogWatch.cdAtId) == true
                if Plain(a5) and type(a5) == "number" and fwLineReady and ep
                    and ep.HasActiveDamageProcSchool and ep.HasActiveDamageProcSchool(a5)
                    and (not reqObs or obsProc) then
                    -- Consume one remaining same-frame own SPELL_DAMAGE credit so a later foreign hit cannot reuse it.
                    -- In groups (or for Flame Wrath which emits 16559/16560), require an observed proc cast/CD signal
                    -- within 50 ms so AoE off-target lines never promote a foreign party spell hit.
                    -- Solo non-Flame-Wrath active damage procs rescue safely without solo pet/party-hit risk,
                    -- except observed-only procs (e.g. Physical Rumination) which always require a matching proc signal.
                    LogWatch.fwSpellCredits = LogWatch.fwSpellCredits - 1
                    local isFW = procDef and procDef.isFlameWrath == true
                    local observed = obsProc
                    if not reqObs then
                        observed = ep.DamageProcObserved
                            and ep.DamageProcObserved(a5, now, castAtId, LogWatch.cdAtId) == true
                    end
                    local soloSafe = (not isFW) and (not reqObs) and AloneWithoutPet()
                    if observed or soloSafe then
                        own, kind = true, "SPELL_DAMAGE"
                        if ep.flameWrathState then
                            ep.flameWrathState.batched = (ep.flameWrathState.batched or 0) + 1
                        end
                    elseif ep.flameWrathState then
                        if isFW then
                            ep.flameWrathState.drop = (ep.flameWrathState.drop or 0) + 1
                        else
                            ep.flameWrathState.dpDropBatched = (ep.flameWrathState.dpDropBatched or 0) + 1
                        end
                    end
                elseif Plain(a5) and a5 == 1 and ns.sealClass and ns.winOn then
                    -- Paladin physical (a5 == 1) stays safe: a competing physical hit only sets totemAmbiguous (silence).
                    -- Holy (a5 == 2) stays strictly single-use via OwnHit.
                    LogWatch.fwSpellCredits = LogWatch.fwSpellCredits - 1
                    own, kind = true, "SPELL_DAMAGE"
                end
            end
        end
        if ns.winOn then
            local plainA5 = Plain(a5)
            if plainA2 and plainA5 then D.WinHit(now, a2, a5, a4, a3)
            elseif not ns.wfAmounts and (not plainA2 or a2 == "WOUND")
                and (not plainA5 or (type(a5) == "number" and a5 % 2 == 1)) then
                D.UnknownTotemSchool(now)
            elseif not ns.wfAmounts and not (plainA2 and a2 == "HEAL") then D.DropTotemLine() end
        end
        if ns.Plates and ns.Plates.OnTargetResult and plainA2 then
            ns.Plates.OnTargetResult(now, a2)
        end
        if own == true and ns.WindfuryLedger and plainA2 and a2 == "WOUND" and Plain(a5) then
            ns.WindfuryLedger.Hit(now, "target", a3, a4, a5)
        end
        if own == true and ns.sealClass and ns.Ledger and kind == "SPELL_DAMAGE" and plainA2 and a2 == "WOUND" and Plain(a5) then
            ns.Ledger.Hit(now, a3, a4, a5)
        end
        D.OnTargetHit(now, a2, a3, a4, a5, own, kind, spellProof, hitSpell)
    end

    local function OnPlayerSwing(a1, a2)
        if not (Plain(a1) and Plain(a2)) then return end
        ns.Trace("SW", a1, a2)
        -- A tab switched in the fight turns the combat log's lines off again.
        local now = ns.Now()
        local reopened = inCombat and KeepLogLines()
        -- Close the previous swing's line request while Detect still owns
        -- that record. A same-frame extra is a new attack, not confirmation
        -- of the root or permission for its timer to undo the extra later.
        if ln.swingRequest then SwingUnheard(ln.swingRequest) end
        local extra = D.OnSwing(now, a1, a2 == C.MAIN_HAND)
        if extra and ns.Plates and ns.Plates.OnExtraSwing then ns.Plates.OnExtraSwing(now) end
        if a2 == C.MAIN_HAND then ln.mainSwingAt, ln.mainSwingDuration = now, a1 end
        if ns.linesOn then WaitForLine(now, reopened) end
        -- An extra swing (Windfury's) has no line of its own: the server logs no swing for it, and
        -- the own lines in its frame are its strikes'. A strike's line already in
        -- the frame stays for its hit.
        if ns.winOn then D.WinSwing(now, a2 == C.MAIN_HAND, a1) end
        if a2 == C.MAIN_HAND then CheckWeaponCooldown(now, extra) end
    end

    local function OnSpellcastSucceeded(a3)
        local attack = OnSpellcast(a3)
        if attack == "stormstrike" then CheckWeaponCooldown(ns.Now(), false, true)
        elseif attack ~= "passive" then
            weaponAPI.serial = weaponAPI.serial + 1
            if next(weaponAPI.spells) ~= nil then weaponAPI.spells = {} end
        end
    end

    local function OnCombatLogMessage(a1, a2, a3, a4, a5)
        -- Lines filled in at the top of the window (order "Oldest") are history, not this moment.
        if not Plain(a5) then
            if inCombat and ns.sealClass then D.LoseMissCoverage() end
            ln.lineAt, ln.killingLineAt = nil, nil
            LogWatch.ResetFw()
            -- It also cannot prove the absence of a fresh hit in the extra frame.
            if inCombat and ns.winOn then D.WinLine(ns.Now(), nil, "other") end
            return
        end
        local backfill = a5 == 1
        if inCombat and not backfill and ns.db.trace then
            -- The text is the game's, wrapped so that it can be shown but not read: only what
            -- kind of string it is and its colour are kept (the wrapper's length is always the same).
            local kind, more = "S", nil
            if Plain(a1) and type(a1) == "string" then
                kind = a1:sub(1, 2) == "|K" and "K" or "plain"
                if kind == "plain" then more = a1:sub(1, 60) end
            end
            local color = "?"
            if Plain(a2) and Plain(a3) and Plain(a4) and type(a2) == "number" then
                color = string.format("%.2f,%.2f,%.2f", a2, a3, a4)
            end
            ns.Trace("CL", kind, color, more)
        end
        if inCombat and not backfill then OnLine(ns.Now(), a1, a2, a3, a4) end
    end

    local function OnTargetChanged()
        local oldTargetGUID = guidState.target
        guidState.target = ReadGUID("target")
        -- The struck enemy became the target right after a swing without one (Detect.lua,
        -- AdoptTarget): the same fight at the same enemy, nothing of the swing is reset.
        if inCombat and ns.winOn and D.AdoptTarget(ns.Now()) then
            ns.Trace("TG", "adopt")
        else
            guidState.prev = oldTargetGUID
            weaponAPI.serial = weaponAPI.serial + 1
            if next(weaponAPI.spells) ~= nil then weaponAPI.spells = {} end
            if inCombat then ns.Trace("TG") end
            if ns.winOn then D.WinTarget(ns.Now()) end
            D.OnTargetChanged()
            if ns.Ledger then ns.Ledger.Target(ns.Now()) end
            ln.mainSwingAt, ln.mainSwingDuration = nil, nil
            ln.lineAt, ln.swingLineAt = nil, nil
            LogWatch.ResetFw()
            ln.swingRequest = nil
        end
    end

    local function OnLifecycleEvent(event, a1)
        if event == "PLAYER_REGEN_DISABLED" then
            if ns.EndMenuInput then pcall(ns.EndMenuInput) end
            if ns.HidePreviewMessages then pcall(ns.HidePreviewMessages) end
            ReadBuffs()
            OnCombatState(true)
        elseif event == "PLAYER_REGEN_ENABLED" then
            OnCombatState(false)
            if ns.RestoreKeybindCapture then pcall(ns.RestoreKeybindCapture) end
            pcall(ns.UI.Unlock.RestoreKeyboard)
            ReadBuffs()
            LogColorsPopup()
            ns.RefreshLogHint()
        elseif event == "PLAYER_ENTERING_WORLD" then
            OnEnterWorld()
        elseif event == "PLAYER_TALENT_UPDATE" or event == "TRAIT_CONFIG_UPDATED" or event == "ACTIVE_COMBAT_CONFIG_CHANGED" then
            ns.ForgetKnown()
            D.OnWrathKnown(nil, true)
            eyeKnown = nil
            ReadWrath()
        elseif event == "ADDON_LOADED" then
            if a1 == ADDON then
                ns.InitDB()
                ns.ApplyTrace()
                if ns.MinimapButton then pcall(ns.MinimapButton.Refresh) end
                pcall(ns.JudgeLogLeft)
            elseif a1 == "Blizzard_CombatLog" then
                pcall(ns.JudgeLogLeft)
                if not entered then return end
                -- The game loads its combat log window on demand: its lines can be listened to now.
                ns.ApplyEvents()
                LogColorsPopup()
                ns.HookLogFilter()
                ns.After(1, StartLogHint)
                ns.RefreshLogHint()
            end
        elseif event == "PLAYER_LOGOUT" then
            local okSave, saveErr = pcall(SaveLogColors)
            -- The session ends here: a fault is told by the next one's /hc check.
            if not okSave and ns.db then ns.db.logRepair = "error:" .. ns.ErrorText(saveErr):sub(-48) end
            pcall(ns.NoteLogLeft)
            weaponAPI.trusted = {}
            D.WeaponListening(nil, false)
        end
    end

    function OnEvent(_, event, a1, a2, a3, a4, a5)
        -- These frequent events do not carry HoJ or melee-range evidence.
        if event == "UNIT_COMBAT" then
            if ns.eventsReady ~= false then
                OnUnitCombat(a1, a2, a3, a4, a5)
            elseif LogWatch.paused and ns.specLinesOn and ns.Plates and ns.Plates.OnTargetResult
                and Plain(a1) and a1 == "target" and Plain(a2) then
                -- The warrior's own miss line and its target result are a pair.
                -- No damage or other unit's report enters the paused detector.
                CheckLogProof()
                ns.Plates.OnTargetResult(ns.Now(), a2)
            end
            return
        elseif event == "COMBAT_LOG_MESSAGE" then
            if ns.eventsReady == false and not ns.specLinesOn then return end
            if Plain(a5) and a5 == 1 then return end
            CheckLogProof()
            OnCombatLogMessage(a1, a2, a3, a4, a5)
            return
        elseif event == "UNIT_HEALTH" then
            if inCombat and ns.sealClass and Plain(a1) and a1 == "target" then D.ObserveTargetDeath() end
            return
        end
        if C.HOJ_EVENTS[event] then ns.ObserveHoj(event, a1, a2, a3) end
        if ns.MeleeRange then
            if event == "PLAYER_SWING" and Plain(a2) and a2 == C.MAIN_HAND then ns.MeleeRange.OnSwing()
            elseif event == "PLAYER_TARGET_CHANGED" or event == "UNIT_DIED" then pcall(ns.MeleeRange.Update) end
        end
        if ns.eventsReady == false and (event == "PLAYER_SWING" or event == "UNIT_SPELLCAST_SUCCEEDED"
            or event == "COMBAT_TEXT_UPDATE" or event == "SPELL_UPDATE_COOLDOWN") then
            -- Only a settings pause has previously established class listeners.
            -- Leave partial registrations gated during startup and repair.
            if LogWatch.paused and inCombat and ns.specLinesOn and event == "PLAYER_SWING" then KeepLogLines() end
            if LogWatch.paused and event == "PLAYER_SWING" and Plain(a1) and Plain(a2)
                and (ns.sealClass or (ns.specLinesOn and ns.Plates and ns.Plates.WantTargetDodge and ns.Plates.WantTargetDodge())) then
                local now = ns.Now()
                local extra = D.OnSwing(now, a1, a2 == C.MAIN_HAND, true)
                if extra and ns.Plates and ns.Plates.OnExtraSwing then ns.Plates.OnExtraSwing(now) end
            elseif LogWatch.paused and ns.sealClass and inCombat and event == "SPELL_UPDATE_COOLDOWN"
                and Plain(a1) and type(a1) == "number" then
                D.WinEcho(ns.Now(), a1)
            elseif event == "UNIT_SPELLCAST_SUCCEEDED" and Plain(a1) and a1 == "player" and Plain(a3) and type(a3) == "number" then
                local name = SpellName(a3)
                NoteMeleeCast(a3, name, select(3, AttackKind(a3, name)))
                if LogWatch.paused and ns.sealClass and name then
                    local seal = ns.sealByName[name]
                    if seal and a3 ~= C.COMMAND_PROC then
                        sealHit[a3] = false
                        D.OnSpellcast(ns.Now(), seal, false, false)
                    end
                    if name == ns.Hammer.Name() then ns.Hammer.OnCast() end
                end
            end
            if event == "COMBAT_TEXT_UPDATE" and ns.db and ns.db.sndHoJ ~= "none" and Plain(a1) and a1 == "EXTRA_ATTACKS" then
                OnCombatText(a1, true)
            end
            return
        end
        if event == "NAME_PLATE_UNIT_ADDED" then
            if ns.OnPlateAdded then ns.OnPlateAdded(a1) end
            return
        elseif event == "NAME_PLATE_UNIT_REMOVED" then
            ns.OnPlateRemoved(a1)
            return
        elseif event == "LOADING_SCREEN_ENABLED" then
            D.ClearHoj()
            hojCoverage = { loading = true, hadSource = hojCoverage.hadSource }
            return
        elseif event == "GROUP_ROSTER_UPDATE" or event == "LOADING_SCREEN_DISABLED" then
            ForgetShamanCache()
            if event == "LOADING_SCREEN_DISABLED" then
                hojCoverage.loading = nil
                if ns.MeleeRange then
                    local okL, locked = pcall(InCombatLockdown)
                    local okC, combat = pcall(UnitAffectingCombat, "player")
                    ns.MeleeRange.OnCombat((okL and Plain(locked) and locked == true)
                        or (okC and Plain(combat) and combat == true))
                end
                if not inCombat then ReadBuffs() end
            end
            ns.HojCoveredSince()
            return
        end
        if event ~= "UNIT_AURA" and event ~= "UNIT_ATTACK_POWER" then
            CheckLogProof()
        end
        if event == "PLAYER_SWING" then
            ln.killingLineAt = nil
            OnPlayerSwing(a1, a2)
        elseif event == "COMBAT_TEXT_UPDATE" then
            ln.killingLineAt = nil
            OnCombatText(a1)
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            ln.killingLineAt = nil
            OnSpellcastSucceeded(a3)
        elseif event == "SPELL_UPDATE_COOLDOWN" then
            ln.killingLineAt = nil
            OnCooldownEvent(a1, a2)
        elseif event == "UNIT_AURA" then
            reactiveClearAt = nil
            if ns.sealClass then ns.ReactiveHolyRisk() end
            OnAura(a2)
            if not inCombat then ReadBuffs() end
        elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "UNIT_INVENTORY_CHANGED" then
            if event == "UNIT_INVENTORY_CHANGED" or ns.registered.UNIT_INVENTORY_CHANGED
                or (ns.sealClass and ns.ProcsOn() and ns.db.seals) then GearChanged(event) end
        elseif event == "UNIT_ATTACK_POWER" then
            OnAttackPower()
        elseif event == "PARTY_KILL" then
            -- UnitDocumentation:3724. Neither GUID may be compared while secret.
            if inCombat and guidState.player and guidState.target and Plain(a1) and Plain(a2)
                and type(a1) == "string" and type(a2) == "string" and a1 == guidState.player and a2 == guidState.target then
                local now = ns.Now()
                if ln.killingLineAt == now then D.OnSwingKilled(now) end
                D.OnTargetDeath(now, true)
            end
            -- The player's kill of another unit: the line before its kill line is no strike here.
            if inCombat and guidState.player and Plain(a1) and Plain(a2) and type(a1) == "string" and type(a2) == "string"
                and a1 == guidState.player and a2 ~= guidState.target then D.OnOtherKill(ns.Now()) end
            ln.killingLineAt = nil
        elseif event == "UNIT_DIED" then
            -- Death alone names no killer: it can explain a missing extra attack,
            -- but never marks an amount KILL or claims a silent seal release.
            if inCombat and guidState.target and Plain(a1) and type(a1) == "string" and a1 == guidState.target then
                D.OnTargetDeath(ns.Now(), false)
            end
        elseif event == "PLAYER_TARGET_CHANGED" then
            ln.killingLineAt = nil
            OnTargetChanged()
        else
            OnLifecycleEvent(event, a1)
        end
    end
end

-- Registered one by one: an event this client does not have must not take the others with it.
local requests, retryTimer = {}, false
C.RETRIES = 8
local function Registered(event)
    local ok, value = pcall(frame.IsEventRegistered, frame, event)
    return ok and Plain(value) and value == true
end
local function Register(event, unit, unit2)
    if InCombatLockdown() then return false end
    ns.registered = ns.registered or {}
    local key = (unit or "") .. "," .. (unit2 or "")
    local r = requests[event]
    if not r or r.key ~= key then r = {key=key, attempts=0}; requests[event] = r end
    if r.applied ~= key or not Registered(event) then
        if r.attempts < C.RETRIES then
            r.attempts = r.attempts + 1
            if Registered(event) then pcall(frame.UnregisterEvent, frame, event) end
            local ok, answer
            if unit2 then ok, answer = pcall(frame.RegisterUnitEvent, frame, event, unit, unit2)
            elseif unit then ok, answer = pcall(frame.RegisterUnitEvent, frame, event, unit)
            else ok, answer = pcall(frame.RegisterEvent, frame, event) end
            if ok and Plain(answer) and answer ~= false and Registered(event) then r.applied = key end
        end
    end
    ns.registered[event] = r.applied == key and Registered(event)
    return ns.registered[event]
end

local function Retry()
    if retryTimer then return end
    retryTimer = true
    ns.After(1, function()
        retryTimer = false
        if not ns.db then return end -- Core's start queue owns this wait.
        if InCombatLockdown() then ns.eventsPending = true; return end
        ns.ApplyEvents()
    end)
end

-- A fault in here must not repeat on every hit of a fight: it is kept for /hc status instead.
local start
local function Handle(self, event, a1, a2, a3, a4, a5)
    if not start.live then return end
    local ok, err = pcall(OnEvent, self, event, a1, a2, a3, a4, a5)
    if not ok then
        ns.lastError = ns.ErrorText(err)
        ns.NoteError("events", err)
        if ns.DEV and ns.db and ns.db.trace then ns.Trace("ERR", ns.lastError) end
    end
end
-- Lifecycle events start the module. Detection has its own complete readiness
-- gate below; optional talent notifications cannot block settings/other modules.
C.BOOT = { "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "PLAYER_TARGET_CHANGED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_SWING", "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED",
    "ACTIVE_COMBAT_CONFIG_CHANGED", "NAME_PLATE_UNIT_ADDED" }
start = {
    register = function()
        for _, event in ipairs(C.BOOT) do Register(event) end
        local ready, stalled = true, false
        for i = 1, 5 do
            local event = C.BOOT[i]
            if not ns.registered[event] then
                ready = false
                local request = requests[event]
                stalled = stalled or (request and request.attempts >= C.RETRIES)
            end
        end
        -- Core leaves this start and its dependent queue closed without
        -- another bootstrap timer after a required BOOT budget is exhausted.
        if not ready then return false, stalled and "stalled" or nil end
        return true
    end,
    loaded = function() Handle(frame, "ADDON_LOADED", ADDON) end,
    world = function() Handle(frame, "PLAYER_ENTERING_WORLD") end,
}
frame:SetScript("OnEvent", Handle)
ns.Start(start)

-- unit2: a second unit; an event is registered anew when its units change.
local function Listen(wanted, event, unit, unit2)
    if wanted then
        Register(event, unit, unit2)
    else
        if Registered(event) then pcall(frame.UnregisterEvent, frame, event) end
        requests[event] = nil
        ns.registered[event] = false
    end
end

-- Only what the settings and the class can use is listened to. The hits on the target, by far the
-- busiest of these events in a raid, are a paladin's seals' and Windfury's: an extra attack is told
-- by its result, which follows the swing's own right away (no swing event comes for it). The
-- combat text is Windfury's too. The diagnostic log, off unless switched on, listens to everything
-- and keeps nothing once it is off.
ns.eventsPending = false
ns.eventsReady = false
-- Only registration/detection wishes can invalidate an in-flight detector.
-- Display controls call this same API; their values are intentionally absent.
-- "enabled" is the cards' switch only: what is watched follows ns.ProcsOn (saved apart below), so
-- switching the cards in a fight leaves detection and its sounds alone.
LogWatch.eventKeys={"seals","windfury","wfLines","trace","combatHint"}
function LogWatch.TextWanted()
    local db=ns.db
    return (ns.ProcsOn(db) and (db.windfury or db.sndHoJ~="none")) and true or false
end
function LogWatch.SameEvents()
    local saved=LogWatch.eventSettings
    if not saved or saved.logReady~=(LogLinesReady() and true or false) then return false end
    -- A proc sound alone keeps detection on (Core.lua, ns.ProcsOn): its first or last one counts too.
    if saved.procsOn~=ns.ProcsOn() then return false end
    local db = ns.db
    if saved.trace ~= db.trace or saved.wfLines ~= db.wfLines then return false end
    -- Update the registered options at combat end. Missing item inputs only
    -- defer that reader. A Windfury sound needs no log lines at all.
    local damage = ns.FlameWrathActive()
    if saved.fwActive ~= damage then ns.eventsPending = true end
    -- The blessing hint needs UNIT_AURA only outside combat.
    if saved.combatHint ~= db.combatHint and ns.sealClass and not db.trace
        and not (saved.procsOn and saved.seals) then ns.eventsPending = true end
    if saved.seals ~= db.seals or saved.windfury ~= db.windfury or saved.hoj ~= LogWatch.TextWanted() then
        ns.eventsPending = true
        -- A seal change must not interrupt a party's totem. Likewise, keep
        -- observing seals and equipped items across a Windfury change.
        local keepSeals = ns.sealClass and ns.ProcListening("seals")
        local keepWindfury = ns.ProcListening("windfury") and ns.WindfuryLikely(true)
        if not (saved.procsOn and (keepSeals or keepWindfury or (damage and LogWatch.ItemListeners()))) then return false end
    end
    return true
end
function LogWatch.SaveEvents()
    local saved={logReady=LogLinesReady() and true or false, procsOn=ns.ProcsOn(),
        hoj=LogWatch.TextWanted(), fwActive=ns.FlameWrathActive()}
    for _,key in ipairs(LogWatch.eventKeys) do saved[key]=ns.db[key] end
    LogWatch.eventSettings=saved
end
function ns.ApplyEvents(scan)
    LogWatch.InvalidateProof()
    if not ns.db then return end
    if not ns.DEV then ns.db.trace = false end
    local saved = InCombatLockdown() and LogWatch.eventSettings
    ns.lockedReaders = saved and (saved.seals ~= ns.db.seals or saved.windfury ~= ns.db.windfury) and saved or nil
    if ns.HideDisabledMessages then ns.HideDisabledMessages() end
    -- A settings change can leave proc listeners untouched while starting or stopping a
    -- miss reader. Reuse an existing log listener in combat, defer registrations as usual.
    if InCombatLockdown() and inCombat then
        LogWatch.SpecLines()
        local wantLog = ns.db.trace or OwnLinesWanted() or WfLinesWanted() or StrikeLinesWanted()
            or ns.FlameWrathActive(true) or SpecLinesWanted()
        -- A miss reader may already have the log, but sound-only Windfury
        -- listens to target hits only. Widen that subscription after combat.
        if (wantLog and not ns.registered.COMBAT_LOG_MESSAGE)
            or (not playerHitsHeard and (WfLinesWanted() or OwnLinesWanted() or ns.FlameWrathActive(true))) then ns.eventsPending = true end
        -- Removing an unused listener at combat end must not reset a sound-only detector.
        LogWatch.linesPending = not wantLog and ns.registered.COMBAT_LOG_MESSAGE == true
        if ns.specLinesOn then KeepLogLines() else ReleaseLogLines() end
    end
    -- The player's own lines switched off in a fight: not taken from here on, and the combat log's
    -- lines go back to the game's own state (that is no registration).
    if ns.linesOn and not OwnLinesWanted() then
        ns.linesOn, ns.linesWhy = false, "setting"
        ReleaseLogLines()
    end
    if ns.wfLinesOn and not WfLinesWanted() then
        ns.wfLinesOn, ns.wfLinesWhy = false, "setting"
        ReleaseLogLines()
    end
    ns.winOn = ns.winOn and (ns.linesOn or ns.wfLinesOn)
    if ns.strikeLinesOn and not StrikeLinesWanted() then
        ns.strikeLinesOn = false
        ReleaseLogLines()
    end
    if ns.fwLinesOn and not ns.FlameWrathActive(true) then
        ns.fwLinesOn = false
        LogWatch.ResetFw()
        ReleaseLogLines()
    end
    -- Refresh both cues when their settings change, even with unchanged proc listeners.
    if InCombatLockdown() and LogWatch.SameEvents() then
        -- Returning to the registered configuration needs no registration.
        -- Keep only continuously observed class state. Proc windows start fresh.
        local resume = LogWatch.paused
        if resume then
            D.Reset(ns.sealClass and "resume" or nil)
            ns.eventsReady, LogWatch.paused = true, nil
            ns.HojCoveredSince()
            D.WeaponListening(ns.Now(), ns.registered.SPELL_UPDATE_COOLDOWN == true)
        end
        -- Sound-only mode can suspend just the numeric readers. A later
        -- request in the same fight must check the log proof afresh.
        if inCombat and ns.eventsReady and ns.registered.COMBAT_LOG_MESSAGE then
            if resume or (ns.linesWhy == "setting" and OwnLinesWanted())
                or (ns.wfLinesWhy == "setting" and WfLinesWanted())
                or (not ns.strikeLinesOn and StrikeLinesWanted()) then
                StartLines(ns.Now(), true)
                KeepLogLines()
            elseif not ns.fwLinesOn and ns.FlameWrathActive(true) and LogWatch.ItemListeners() then
                -- Start just the item reader. StartLines resets an in-flight
                -- Windfury swing, even when its listeners never changed.
                LogWatch.ResetFw()
                ns.fwLinesOn = LogWhy() == nil
                if ns.fwLinesOn then KeepLogLines() end
            end
        end
        ns.Hammer.Update()
        if ns.MeleeRange then ns.MeleeRange.Update() end
        return
    end
    -- Not in a fight: the client can refuse an addon's event registrations there (seen in game on
    -- an earlier build of this addon as a "protected function" report). Done when it is over.
    if InCombatLockdown() then
        ns.eventsPending = true
        -- An option can request events not yet listened to. Invalidate all
        -- in-flight detection before deferring registrations to combat end.
        if ns.eventsReady then
            LogWatch.paused = true
            D.Reset("log")
            D.WeaponListening(nil, false)
        end
        ns.eventsReady = false
        ns.HojCoveredSince()
        ns.Hammer.Update()
        if ns.MeleeRange then ns.MeleeRange.Update() end
        return
    end
    ns.eventsPending = false
    LogWatch.paused = nil
    LogWatch.linesPending = false
    LogWatch.FollowTab()
    for _, event in ipairs(C.BOOT) do Register(event) end
    -- Optional for HoJ's solo proof. Wait until settings load, like the other proc listeners.
    Register("GROUP_ROSTER_UPDATE")
    Register("LOADING_SCREEN_ENABLED")
    Register("LOADING_SCREEN_DISABLED")
    local db = ns.db
    ns.ForgetClass()
    ForgetShamanCache()
    local class = PlayerClass()
    check.class = class
    ns.sealClass = class == "PALADIN"
    ReadWrath(scan)
    LogWatch.SaveEvents()
    if ns.Specs and ns.Specs.SyncClassEvents then ns.Specs.SyncClassEvents(class) end
    local seals = ns.sealClass and ns.ProcsOn(db) and db.seals
    gear.clear, gear.checked, gear.sig = nil, nil, nil
    gear.seq, gear.rTries, gear.tTries, gear.pending = gear.seq + 1, 0, 0, false
    if not (ns.registered.PLAYER_EQUIPMENT_CHANGED and ns.registered.UNIT_INVENTORY_CHANGED) then
        -- Equipment may have changed while detection was off. A surviving set
        -- buff needs a fresh absence proof or its full lifetime from this gap.
        gear.changedAt = ns.Now()
    end
    if seals then HolyGearClear() end
    Register("PLAYER_EQUIPMENT_CHANGED")
    ns.RefreshHojGear()
    Listen(seals, "UNIT_INVENTORY_CHANGED", "player")
    -- What Windfury did is read from the target's hits, which only works alone: for a shaman,
    -- whose own Windfury needs no group.
    ns.wfAmounts = ns.ProcsOn(db) and db.windfury and class == "SHAMAN" or false
    if ns.strikeLinesOn and not StrikeLinesWanted() then
        ns.strikeLinesOn = false
        ReleaseLogLines()
    end
    local fwActive = ns.FlameWrathActive()
    local fwLines = ns.FlameWrathActive(true)
    -- The test of Windfury's lines listens to the player's heals too: a line with one right after
    -- it was a heal's, and no extra attack's.
    local wfLines = WfLinesWanted()
    local needCombat = seals or (ns.ProcsOn(db) and db.windfury) or fwActive
        or (ns.Plates and ns.Plates.WantTargetDodge and ns.Plates.WantTargetDodge()) or db.trace
    if wfLines or OwnLinesWanted() or fwActive then
        Listen(needCombat, "UNIT_COMBAT")
        playerHitsHeard = ns.registered.UNIT_COMBAT == true and requests.UNIT_COMBAT ~= nil
            and requests.UNIT_COMBAT.applied == ","
    else
        Listen(needCombat, "UNIT_COMBAT", "target")
        playerHitsHeard = false
    end
    Listen(ns.ProcsOn(db) and (seals or db.windfury), "PARTY_KILL")
    Listen(seals, "UNIT_HEALTH", "target")
    Listen(ns.ProcsOn(db) and (seals or db.windfury), "UNIT_DIED")
    Listen(ns.sealClass or class == "SHAMAN" or class == "DRUID" or class == "HUNTER"
        or (ns.ProcsOn(db) and db.windfury) or fwActive or db.trace, "UNIT_SPELLCAST_SUCCEEDED", "player")
    Listen((ns.ProcsOn(db) and (db.windfury or db.sndHoJ ~= "none")) or db.trace, "COMBAT_TEXT_UPDATE")
    -- The player's auras: for the trace, and out of combat for the reminder at the start of a fight.
    Listen(db.trace or seals or (ns.sealClass and db.combatHint), "UNIT_AURA", "player")
    -- The player's attack power: for the trace only, as it can change often.
    Listen(db.trace, "UNIT_ATTACK_POWER", "player")

    -- The lines of the game's own combat log window: a paladin's own lines, Windfury's test, and
    -- the trace's. Whether they tell the player's own hits is read as each fight begins (StartLines).
    Listen(db.trace or OwnLinesWanted() or wfLines or StrikeLinesWanted() or fwLines or SpecLinesWanted(), "COMBAT_LOG_MESSAGE")
    if db.trace then KeepLogLines() else ReleaseLogLines() end
    -- The Hammer of Wrath tile registers its own events in Hammer.lua.
    -- Windfury's proc, and for a paladin which seal's hits came first in a frame (Detect.lua, SealFirst).
    -- Paladin Echoes also confirm the independent Twist sound when damage
    -- cards are disabled. Set up this listener outside combat like spellcasts.
    Listen(ns.sealClass or (ns.ProcsOn(db) and db.windfury) or fwActive or db.trace, "SPELL_UPDATE_COOLDOWN")
    local ready = Plain(class) and type(class) == "string"
    for i=1,8 do ready = ready and ns.registered[C.BOOT[i]] == true end
    if seals or (ns.ProcsOn(db) and db.windfury) then
        for _, event in ipairs({"UNIT_COMBAT", "UNIT_SPELLCAST_SUCCEEDED", "SPELL_UPDATE_COOLDOWN"}) do
            ready = ready and ns.registered[event] == true
        end
        if OwnLinesWanted() or wfLines or StrikeLinesWanted() then ready = ready and ns.registered.COMBAT_LOG_MESSAGE == true end
    end
    if seals then ready = ready and ns.registered.PLAYER_EQUIPMENT_CHANGED == true
        and ns.registered.UNIT_INVENTORY_CHANGED == true and ns.registered.UNIT_AURA == true end
    if not ready and ns.eventsReady then D.Reset() end
    ns.eventsReady = ready == true
    ns.HojCoveredSince()
    -- The weapon's raw callbacks are complete only while they are heard (Detect.lua, WeaponRaw).
    D.WeaponListening(ns.Now(), ns.eventsReady and ns.registered.SPELL_UPDATE_COOLDOWN == true)
    for event, r in pairs(requests) do
        if not ns.registered[event] and r.attempts < C.RETRIES then Retry(); break end
    end
    -- Unknown class at load is temporary; world entry also calls ApplyEvents.
    if not class then
        ns.classRetries = (ns.classRetries or 0) + 1
        if ns.classRetries < C.RETRIES then Retry() end
    else ns.classRetries = nil end
    ns.Hammer.Update()
    if ns.MeleeRange then ns.MeleeRange.Update() end
    if not db.trace then ns.ClearTrace() end
end
ns.ApplyTrace = ns.ApplyEvents

local L = ns.L

-- Observe only our own renderer's public shown/hidden state, never text, alpha,
-- dimensions or protected amounts. The check command itself makes no UI probes.
do
local function CheckShown(region)
    if not Plain(region) or not region or type(region.IsShown) ~= "function" then return false end
    local ok, shown = pcall(region.IsShown, region)
    return ok and Plain(shown) and shown == true
end
local emit = ns.Emit
ns.Emit = function(kind, payload)
    if check.active and PublicTable(payload) and payload._checkFight == nil then payload._checkFight = check.id end
    emit(kind, payload)
    if not check.active or not PublicTable(payload) or payload.preview or payload.still then return end
    local f, numbers, shown = payload.frame, 0, false
    if f and Plain(f) and f.payload == payload then
        shown = CheckShown(f)
        if shown then
            local fLines, fAmounts = f.lines, f.amounts
            for i = 1, 4 do
                local line = fLines and fLines[i]
                if line and CheckShown(line.field) then numbers = numbers + 1 end
                if fAmounts and CheckShown(fAmounts[i]) then numbers = numbers + 1 end
            end
        end
    end
    -- Cards switched off (sound only): nothing was drawn, and none was turned down.
    local why = not ns.CardOn(payload) and "setting"
        or PublicTable(payload.lines) and #payload.lines > 0 and numbers == 0 and "renderer" or nil
    check.Observe(kind, payload, numbers, shown, why)
end
end

local CheckReport
do
local CHECK_WORDS = {
    reload="reload pending", timestamps="timestamps on", unsupported="unsupported settings",
    setting="disabled", nowf="no Windfury source", noaddon="combat log not loaded", later="log event unavailable",
    settings="unreadable settings", coloring="unsupported coloring", filter="select My actions / own source", events="unsupported events",
    source="other sources or pet", pet="pet out (foreign filter)", colour="unreadable colors", collision="colors overlap", format="log text format",
    timestamp="timestamps on", locale="locale check failed", font="font not ready", widths="font layout failed",
    renderer="line render rejected", pending="waiting for result", ["no safe line"]="no safe extra line",
    error="settings check failed", push="extra layout failed", selftest="line self-test failed",
    ["no strike line"]="no strike line", ["no trigger line"]="no trigger line", cast="competing cast",
    ambiguous="ambiguous lines", ["target lost"]="target changed", unknown="unknown",
}
local EMPTY_CHECK = {}
local function CheckTable(value) return PublicTable(value) and value or EMPTY_CHECK end
local function CheckNumber(value)
    if Plain(value) and type(value) == "number" and value >= 0 and value < math.huge then return value end
end
local function CheckN(value)
    local n = CheckNumber(value)
    return n and (n >= 1000 and "999+" or string.format("%.0f", n)) or "?"
end
local function CheckText(value, limit)
    return Plain(value) and type(value) == "string" and value:sub(1, limit or 20) or "?"
end
local function CheckWhy(why)
    if not Plain(why) then return "unknown" end
    if why == nil then return "ready" end
    return type(why) == "string" and CHECK_WORDS[why] or "unknown"
end
local function CheckTop(family)
    local top, most = "none", 0
    for why, value in pairs(CheckTable(family.why)) do
        local n = CheckNumber(value)
        if Plain(why) and type(why) == "string" and CHECK_WORDS[why] and n
            and (n > most or (n == most and n > 0 and why < top)) then top, most = why, n end
    end
    return CHECK_WORDS[top] or "none"
end
-- The kern's lines of /hc check ("HC ": a copy names the client, the specs, every module on
-- or off with its reason, the pieces apart from the specs and the last errors). Wrapped as the spec block is, within
-- 80 characters; words, counts and keys only.
local HC = {}
function HC.Wrap(out, label, parts)
    if ns.Specs and ns.Specs.Wrap then return ns.Specs.Wrap(out, label, parts, "HC") end
    out[#out + 1] = ("HC " .. label .. ": " .. table.concat(parts, " ")):sub(1, 80)
end
function HC.Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok and Plain(a) and Plain(b) then return a, b end
end
function HC.Head(add)
    local out = {}
    local version, build = HC.Call(_G.GetBuildInfo)
    local class = ns.PlayerClass() or "?"
    local spec = ns.Specs and ns.Specs.SpecLabel and HC.Call(ns.Specs.SpecLabel, class) or "?"
    HC.Wrap(out, "head", { "client=" .. CheckText(version, 12) .. "/" .. CheckText(build, 10),
        "locale=" .. CheckText(HC.Call(_G.GetLocale), 5), "class=" .. CheckText(class, 12),
        "spec=" .. CheckText(spec, 40) })
    local group = "solo"
    local raid, n = HC.Call(_G.IsInRaid), HC.Call(_G.GetNumGroupMembers)
    if type(n) == "number" and n > 0 then group = (raid == true and "raid" or "party") .. string.format("%.0f", math.min(n, 99)) end
    local inside, kind = HC.Call(_G.IsInInstance)
    HC.Wrap(out, "state", { "group=" .. group, "instance=" .. (inside == true and CheckText(kind, 10) or "no"),
        "combat=" .. (inCombat and "yes" or "no"), "unlocked=" .. (ns.unlocked and "yes" or "no"),
        "cards=" .. (ns.ProcCardsOn() and "on" or "off"), "dev=" .. (ns.DEV and "yes" or "no") })
    local db = ns.db or {}
    HC.Wrap(out, "signals", { "warningsOnly=" .. (ns.WarningsOnly() and "on" or "off"),
        "procCards=" .. (db.enabled and "on" or "off"), "missCards=" .. (ns.MissCardsOn() and "on" or "off"),
        "holyCues=" .. (db.holyCues and "on" or "off") })
    HC.Wrap(out, "menu", { "text=" .. (db.largeText and "large" or "normal"),
        "layout=" .. (db.layoutV3 and "1.0" or "legacy"), "undo=" .. (ns.CanRestoreLayout() and "yes" or "no"),
        "motion=" .. (db.softMotion and "on" or "off"), ns.Modules and ns.Modules.Check() or "modules=restart",
        ns.Share and ns.Share.Word() or "share=restart",
        "movedIn=" .. (ns.Specs and ns.Specs.MovedIn and CheckText(ns.Specs.MovedIn(), 60) or "?") })
    -- Which modules of the class run, which do not (their reasons stand in the spec block, "SP <key>:").
    local S = ns.Specs
    if S and S.MyModules then
        local on, off = {}, {}
        for _, m in ipairs(S.MyModules()) do
            local state = HC.Call(S.ModuleState, m)
            if state == true then on[#on + 1] = m.key else off[#off + 1] = m.key end
        end
        local parts = {}
        local function AddList(tag, list)
            if #list == 0 then parts[#parts + 1] = tag .. "=none"; return end
            local cur = tag .. "=" .. list[1]
            for i = 2, #list do
                if #cur + 1 + #list[i] <= 62 then
                    cur = cur .. "," .. list[i]
                else
                    parts[#parts + 1] = cur
                    cur = tag .. "+=" .. list[i]
                end
            end
            parts[#parts + 1] = cur
        end
        AddList("on", on); AddList("off", off)
        HC.Wrap(out, "modules", parts)
    end
    -- Core runtime & CVar health: start/events/logPending/FCT/sound channel (without touching any protected API).
    local miss = {}
    for ev in pairs(requests or {}) do
        if ns.registered[ev] ~= true then miss[#miss + 1] = ev end
    end
    table.sort(miss)
    local evState = ns.eventsPending and "pending"
        or (ns.eventsReady and (#miss > 0 and "miss" or "ready") or "notReady")
    local coreParts = { "live=" .. (start.live and "T" or "F") }
    if #miss == 0 then
        coreParts[#coreParts + 1] = "ev=" .. evState
    else
        coreParts[#coreParts + 1] = "ev=" .. evState .. ":" .. miss[1]
        for i = 2, #miss do coreParts[#coreParts + 1] = "ev+=" .. miss[i] end
    end
    local cvar = _G.C_CVar and _G.C_CVar.GetCVarBool
    local fct = cvar and HC.Call(cvar, "enableFloatingCombatText")
    local ch = ns.SoundChannel()
    local chCvar = ch == "SFX" and "Sound_EnableSFX"
        or ch == "Music" and "Sound_EnableMusic"
        or ch == "Ambience" and "Sound_EnableAmbience"
        or ch == "Dialog" and "Sound_EnableDialog" or nil
    local sndAll = cvar and HC.Call(cvar, "Sound_EnableAllSound")
    local sndCh = cvar and chCvar and HC.Call(cvar, chCvar)
    local snd = ch .. ((sndAll == false or sndCh == false) and "(muted)" or "")
    local logPend = ns.LogColorsPending and HC.Call(ns.LogColorsPending)
    coreParts[#coreParts + 1] = "logPend=" .. (logPend == true and "T" or "F")
    if ns.LogFilterRepairable then
        local okR, rep, repKind = pcall(ns.LogFilterRepairable)
        if okR and rep == true then
            coreParts[#coreParts + 1] = "logRep=" .. (type(repKind) == "string" and repKind or "T")
        end
    end
    local logFix = ns.db and ns.db.logRepair
    if Plain(logFix) and type(logFix) == "string" and logFix ~= "" then coreParts[#coreParts + 1] = "logFix=" .. logFix:gsub("%s", "_") end
    local undone = ns.db and ns.db.logUndone
    if Plain(undone) and type(undone) == "string" and undone ~= "" then coreParts[#coreParts + 1] = "logUndone=" .. undone end
    coreParts[#coreParts + 1] = "fct=" .. (fct == true and "T" or (fct == false and "F" or "?"))
    coreParts[#coreParts + 1] = "snd=" .. snd
    local customSnd = #ns.GetCustomSounds()
    if customSnd > 0 then coreParts[#coreParts + 1] = "customSnd=" .. customSnd end
    coreParts[#coreParts + 1] = "dm=" .. (LogWatch.dmSummary or (_G.C_DamageMeter and "none" or "off"))
    HC.Wrap(out, "core", coreParts)
    if class == "PALADIN" then
        local g = gear.clear == true and "clear" or (gear.clear == false and "unsafe" or "?")
        local efe = eyeKnown == true and "T" or (eyeKnown == false and "F" or "?")
        local uw = ns.wrathKnown == true and "T" or (ns.wrathKnown == false and "F" or "?")
        HC.Wrap(out, "paladin", {
            "allSeals=" .. (db.allSeals ~= false and "T" or "F"),
            "seals=" .. (db.seals ~= false and "T" or "F"),
            "wf=" .. (db.windfury ~= false and "T" or "F"),
            "gear=" .. g,
            "uw=" .. uw,
            "efe=" .. efe,
        })
    end
    for i = 1, #out do add(out[i]) end
end
-- The pieces apart from the spec features, each through its own CheckLines (a list of lines) where it has one.
HC.PIECES = { { "twist", "Twist" }, { "hammer", "Hammer" }, { "range", "MeleeRange" }, { "tankCDs", "TankCDs" },
    { "plates", "Plates" }, { "creature", "CreatureDisplay" }, { "minimap", "MinimapButton" }, { "fonts", "Fonts" },
    { "cards", "Cards" }, { "seals", "Ledger" }, { "windfury", "WindfuryLedger" }, { "ui", "UI" },
    { "intro", "Intro" }, { "options", "Options" }, { "reminders", "RemindersMore" } }
-- The shaman's reminders: the first three lines stand in the shaman's block above (their fixed place), the rest here.
ns.RemindersMore = { CheckLines = function()
    local all = ns.Reminders and ns.Reminders.CheckLines and ns.Reminders.CheckLines() or {}
    local rest = {}
    for i = 4, #all do rest[#rest + 1] = all[i] end
    return rest
end }
function HC.Pieces(add)
    local out = {}
    for _, piece in ipairs(HC.PIECES) do
        local t = ns[piece[2]]
        local fn = type(t) == "table" and rawget(t, "CheckLines")
        if type(fn) == "function" then
            local ok, list = pcall(fn)
            if not ok then
                ns.NoteError(piece[1], list)
                HC.Wrap(out, piece[1], { "check failed " .. ns.ErrorText(list):sub(1, 50) })
            elseif type(list) == "table" then
                -- Each of its lines wrapped anew (a piece's line may be long): its words as parts.
                for _, line in ipairs(list) do
                    local parts = {}
                    for word in tostring(line):gmatch("%S+") do parts[#parts + 1] = word end
                    if #parts > 0 then HC.Wrap(out, piece[1], parts) end
                end
            end
        end
    end
    -- The errors kept outside the spec block (Core.lua, ns.NoteError): every place but the class's own modules.
    local mine = {}
    if ns.Specs and ns.Specs.MyModules then for _, m in ipairs(ns.Specs.MyModules()) do mine[m.key] = true end end
    local places = {}
    for where in pairs(ns.errors or {}) do if not mine[where] then places[#places + 1] = where end end
    table.sort(places)
    for _, where in ipairs(places) do
        local e = ns.errors[where]
        HC.Wrap(out, "err " .. where, { "n=" .. e.n, string.format("%.0fs", math.min(9999, ns.Now() - e.at)),
            tostring(e.msg):sub(1, 60) })
    end
    -- The twist tile keeps its own (Twist.lua, T.error; /hc status names it too).
    local twistError = ns.Twist and rawget(ns.Twist, "error")
    if twistError then HC.Wrap(out, "err twist", { ns.ErrorText(twistError):sub(1, 64) }) end
    if #places == 0 and not ns.lastError and not twistError then HC.Wrap(out, "errors", { "none" }) end
    for i = 1, #out do add(out[i]) end
end
function CheckReport()
    local lines = {}
    local function add(line) lines[#lines+1] = line end
    local c = CheckTable(ns.Check)
    local t, w, cd = CheckTable(c.totem), CheckTable(c.weapon), CheckTable(c.cd)
    local class = CheckText(c.class, 12)
    local ok, locale = pcall(_G.GetLocale or function() end)
    local grouped = Plain(c.grouped) and type(c.grouped) == "boolean" and (c.grouped and "yes" or "no") or "?"
    add(CheckText(ns.TITLE, 24) .. " " .. CheckText(ns.VERSION, 12) .. " " .. class .. " "
        .. (ok and CheckText(locale, 5) or "?") .. " group=" .. grouped)
    local okHead, headErr = pcall(HC.Head, add)
    if not okHead then add("HC head: check failed " .. ns.ErrorText(headErr):sub(1, 50)) end
    local logStatus=ns.LogStatus()
    -- The step a refusal stopped at, and the filter as it stands (ns.LogFacts): one report tells why.
    local okStep, step = pcall(ns.LogStep)
    if not okStep then step = "error"
    elseif Plain(step) and type(step) == "string" then step = step:sub(1, 32)
    else step = nil end
    if logStatus == "filter" and (step == "selected" or step == "temp") and ns.MyActionsWhy then
        local okSaved, savedWhy = pcall(ns.MyActionsWhy)
        if okSaved and Plain(savedWhy) and type(savedWhy) == "string" and savedWhy ~= "" then
            step = (step .. ", " .. savedWhy):sub(1, 36)
        end
    end
    local foreign = logStatus == nil and ns.LogForeign() or nil
    add("Log: " .. (logStatus == nil and (foreign and ("ready on " .. foreign .. " filter") or "HIVE ready") or CheckWhy(logStatus)) .. (step and (" (" .. step .. ")") or ""))
    local okFacts, facts = pcall(ns.LogFacts)
    add("Log filter: " .. (okFacts and CheckText(facts, 68) or "check failed"))
    local okBad, bad = pcall(ns.LogRepairFacts)
    if okBad and bad then
        local out = {}
        HC.Wrap(out, "log broken", bad)
        for _, line in ipairs(out) do add(line) end
    elseif not okBad then add("HC log broken: check failed") end
    add("Numbers: " .. ((CheckNumber(c.id) or 0) == 0 and "no fight sample" or CheckWhy(c.numbers))
        .. "; blank: " .. CheckTop(t))
    -- Where the fonts' check says no: what failed and what it measured (widths of made-up lines, no value
    -- of the game's), in one line, so that a tester's copy tells which width it was.
    local okFonts, fontsWhy = pcall(function() return ns.LineAmountsWhy(ns.LinePx()) end)
    if okFonts and Plain(fontsWhy) and fontsWhy ~= nil then
        add("Fonts: " .. CheckText(ns.amountMissed, 72))
    end
    -- Where a line was refused: how the last eight were counted (Display.lua, SetLine), counts only.
    local set = type(ns.linesSet) == "table" and ns.linesSet or {}
    local refused = false
    for _, entry in ipairs(set) do if type(entry) == "string" and entry:sub(1, 3) == "no:" then refused = true end end
    -- The newest are kept where the line would be too long (80 with its name).
    if refused then
        local text = table.concat(set, " ")
        if #text > 69 then text = text:sub(-69):gsub("^%S*%s", "") end
        add("Lines set: " .. CheckText(text, 69))
    end
    local fighting = inCombat or (Plain(c.active) and c.active == true)
    local okPush, push = pcall(function() return ns.PushWhy(ns.LinePx()) or nil end)
    local pushWhy = not okPush and "check failed" or (not ns.PushWhy and "unavailable"
        or (not Plain(push) and "unknown" or (push == nil and "ok" or CheckWhy(push))))
    add((fighting and "In combat" or "Last fight") .. ": melee=" .. CheckN(c.swings) .. " extra=" .. CheckN(c.extras)
        .. "; amounts with extras: " .. pushWhy)
    -- A paladin gets the totem's lines only in a group with a shaman; alone they say nothing.
    local totemLines = class ~= "PALADIN" or grouped == "yes"
    if totemLines then
        add("Totem CD 8516/10608/10610/10612/other: " .. CheckN(cd[8516]) .. "/" .. CheckN(cd[10608])
            .. "/" .. CheckN(cd[10610]) .. "/" .. CheckN(cd[10612]) .. "/" .. CheckN(cd.other) .. "; line=" .. CheckN(c.totemLines))
        local one, two = CheckNumber(t.one), CheckNumber(t.two)
        add("Totem number/avoid/D/P/M/dead/blank: " .. CheckN(one and two and one + two) .. "/" .. CheckN(t.avoided)
            .. "/" .. CheckN(t.DODGE) .. "/" .. CheckN(t.PARRY) .. "/" .. CheckN(t.MISS) .. "/" .. CheckN(t.died) .. "/" .. CheckN(t.none))
    end
    if class == "SHAMAN" then
        local gap = CheckNumber(c.gap)
        local zero = 0
        for _, key in ipairs({ "none", "avoided", "DODGE", "PARRY", "MISS", "died" }) do
            local count = CheckNumber(w[key])
            if not count then zero = nil; break end
            zero = zero + count
        end
        add("Weapon CD439440=" .. CheckN(c.weaponCD) .. " white/Storm=" .. CheckN(c.white) .. "/" .. CheckN(c.storm)
            .. " min=" .. (gap and gap > 0 and string.format("%.3fs", math.min(gap, 9999)) or "n/a"))
        add("Weapon 2/1/0 numbers: " .. CheckN(w.two) .. "/" .. CheckN(w.one) .. "/" .. CheckN(zero) .. "; blank: " .. CheckTop(w))
        add("CD439440 API read=" .. CheckN(c.cdRead) .. "/" .. CheckN(c.cdAsked)
            .. " active=" .. CheckN(c.cdActive) .. " edges=" .. CheckN(c.cdEdges) .. " procs=" .. CheckN(c.apiProcs))
        if ns.Reminders and ns.Reminders.CheckLines then
            local reminders = ns.Reminders.CheckLines()
            for i = 1, math.min(3, #reminders) do add(reminders[i]) end
        end
    elseif class == "PALADIN" then
        add("Seal cards=" .. CheckN(c.seals) .. " Command=" .. CheckN(c.command) .. " silent=" .. CheckN(c.silent)
            .. " kill=" .. CheckN(c.kills) .. " plain=" .. CheckN(c.plain) .. " generic=" .. CheckN(c.generic)
            .. " single=" .. CheckN(c.singles))
        add("Releases seen=" .. CheckN(c.releases) .. " ticks out=" .. CheckN(c.ticks) .. " eye out=" .. CheckN(c.eyes))
        local okHolds, holds = pcall(D.CheckHolds)
        add("Held: " .. (okHolds and CheckText(holds, 160) or "check failed"))
        local okSeal, seal = pcall(D.CheckSeal)
        if not okSeal then
            add("Seal: check failed")
        elseif #seal <= 80 then
            add(CheckText(seal, 80))
        else
            local parts, cur = {}, nil
            for _, tag in ipairs({ " before=", " stored=" }) do
                local pos = seal:find(tag, 1, true)
                if pos then
                    parts[#parts + 1] = seal:sub(1, pos - 1)
                    seal = seal:sub(pos + 1)
                end
            end
            parts[#parts + 1] = seal
            for _, p in ipairs(parts) do
                if not cur then cur = p
                elseif #cur + 1 + #p <= 80 then cur = cur .. " " .. p
                else add(CheckText(cur, 80)); cur = "Seal " .. p end
            end
            if cur then add(CheckText(cur, 80)) end
        end
    end
    -- The Windfury record of the last fight: per swing with Windfury,
    -- what followed it in ms. SW swing, XS extra swing, C<id> callback, L<kind> own line
    -- (k protected, #<id> readable link), cast<id>, =<rule>:<decision>, hold:<reason>.
    local okRec, rec = pcall(D.RecLines, 8)
    if okRec and type(rec) == "table" then
        for i = 1, #rec do add(rec[i]) end
    end
    -- A paladin's: per swing with a seal step, the step (REL release, TICK a Consecration tick
    -- left out, SEALHOLD a card held and why, =card the card shown), U<h> a Holy result.
    if class == "PALADIN" then
        local okSeal, seal = pcall(D.RecLines, 8, "seal", "SL")
        if okSeal and type(seal) == "table" then
            for i = 1, #seal do add(seal[i]) end
        end
    end
    -- The spec features (Specs.lua): profiles, talents, states, last decisions, probes.
    if ns.Specs and ns.Specs.CheckLines then
        local okSpecs, specs = pcall(ns.Specs.CheckLines)
        if okSpecs and type(specs) == "table" then
            for i = 1, #specs do add(CheckText(specs[i], 80)) end
        else add("Specs: check failed") end
    end
    local okPieces, piecesErr = pcall(HC.Pieces, add)
    if not okPieces then add("HC pieces: check failed " .. ns.ErrorText(piecesErr):sub(1, 50)) end
    -- The last error of all, as /hc status names it (a caller that keeps no place of its own).
    if ns.lastError then add("HC last error: " .. ns.ErrorText(ns.lastError):sub(1, 64)) end
    if ns.CheckWindow then ns.CheckWindow.Show(lines)
    elseif not ns.UI and L.RESTART_AFTER_UPDATE then ns.Print(L.RESTART_AFTER_UPDATE) end
end
end

do
local function Help()
    ns.Print(ns.DEV and L.HELP_DEV or L.HELP)
end

local function OnOff(v)
    return v and L.ON or L.OFF
end

local function Status()
    local c, r, db = ns.count, ns.registered, ns.db
    ns.Print(L.STATUS_1:format(ns.VERSION, OnOff(ns.ProcCardsOn(db)), OnOff(db.windfury), OnOff(db.seals), db.minProcs,
        db.pos, db.ox, db.oy, math.floor(db.scale * 100 + 0.5)))
    -- The game's "extra attacks" text only comes while its floating combat text is on.
    local fct = C_CVar and C_CVar.GetCVarBool and C_CVar.GetCVarBool("enableFloatingCombatText")
    ns.Print(L.STATUS_2:format(OnOff(r.PLAYER_SWING), OnOff(r.UNIT_COMBAT), OnOff(r.COMBAT_TEXT_UPDATE),
        fct == nil and "?" or OnOff(fct)))
    ns.Print(L.STATUS_3:format(c.swing, c.targetHit, c.holyHit, c.secretAmount, c.burst, c.extraSwing, c.extraText,
        c.extraSpell, c.shown))
    -- The player's own lines: whether the next fight takes them, or why not, and the last fight's check.
    if ns.sealClass then
        local why = LinesWhy()
        ns.Print(L.STATUS_LINES:format(why and L.LINES_OFF:format(why) or L.LINES_READY)
            .. (ns.linesFailed and L.LINES_FAILED or ""))
    end
    -- The test of Windfury's amount from the combat log: whether the next fight takes it, or why not
    -- ("timestamp": the combat log shows times, whose figures would stand beside the amount).
    if not ns.DEV or db.wfLines then
        local why = WfLinesWhy()
        local told = why and L["LINES_" .. why:upper()]
        ns.Print(L.STATUS_WFLINES:format(told or (why and L.LINES_OFF:format(why)) or L.LINES_READY))
        -- What the check of the fonts found: for a report, where an amount does not show.
        if (why == "font" or why == "widths") and ns.amountCheck then ns.Print("  " .. ns.amountCheck) end
    end
    ns.Print(L.STATUS_4:format(ns.TargetPlate() and L.PLATE_YES or L.PLATE_NO, tostring(ns.font or "?")))
    if ns.DEV then ns.Print(L.STATUS_TRACE:format(OnOff(db.trace), #db.traceLines)) end
    if ns.lastError then ns.Print(L.LAST_ERROR:format(ns.lastError)) end
    if ns.Twist.error then ns.Print(L.LAST_ERROR:format("Twist: " .. ns.Twist.error)) end
end

-- /hc alone opens the settings window; the rest is for a quick look or for troubleshooting. The
-- old command of HIVE Procs is gone.
SLASH_HIVECOMBAT1 = "/hc"
SLASH_HIVECOMBAT2 = "/hivecombat"
SlashCmdList.HIVECOMBAT = function(msg)
    -- Loaded in a fight: nothing is set up until it is over (Core.lua, ns.Start).
    if not (start.live and ns.db) then
        ns.Print(L.NOT_READY)
        return
    end
    local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(%S*)")
    local coreReady = ns.UI ~= nil and ns.Modules ~= nil and ns.Specs ~= nil
    if cmd == "" then
        if coreReady and ns.ToggleOptions then ns.ToggleOptions()
        elseif L.RESTART_AFTER_UPDATE then ns.Print(L.RESTART_AFTER_UPDATE) end
    elseif cmd == "guide" then
        if coreReady and ns.ShowClassGuide then ns.ShowClassGuide()
        elseif coreReady and ns.ToggleOptions then ns.ToggleOptions()
        elseif L.RESTART_AFTER_UPDATE then ns.Print(L.RESTART_AFTER_UPDATE) end
    elseif cmd == "check" then
        CheckReport()
    elseif cmd == "intro" then
        if coreReady and ns.Intro and ns.Intro.Show then ns.Intro.Show()
        elseif L.RESTART_AFTER_UPDATE then ns.Print(L.RESTART_AFTER_UPDATE) end
    elseif cmd == "preview" then
        if not coreReady then
            if L.RESTART_AFTER_UPDATE then ns.Print(L.RESTART_AFTER_UPDATE) end
        else
            ns.Preview()
        end
    elseif ns.DEV and cmd == "test" then
        if not coreReady then
            if L.RESTART_AFTER_UPDATE then ns.Print(L.RESTART_AFTER_UPDATE) end
        else
            ns.Preview(true)
        end
    elseif cmd == "tkb" then
        if not coreReady then
            if L.RESTART_AFTER_UPDATE then ns.Print(L.RESTART_AFTER_UPDATE) end
        elseif ns.Trinkets and ns.Trinkets.ToggleQuickBind then
            ns.Trinkets.ToggleQuickBind()
        else
            Help()
        end
    elseif cmd == "kb" or cmd == "bind" then
        if not coreReady then
            if L.RESTART_AFTER_UPDATE then ns.Print(L.RESTART_AFTER_UPDATE) end
            return
        end
        local cOn = ns.Consumables and ns.Consumables.Enabled and ns.Consumables.Enabled()
        local tOn = ns.Trinkets and ns.Trinkets.Enabled and ns.Trinkets.Enabled()
        if tOn and not cOn and ns.Trinkets.ToggleQuickBind then
            ns.Trinkets.ToggleQuickBind()
        elseif cOn and tOn and ns.Consumables.ToggleQuickBind and ns.Trinkets.ToggleQuickBind then
            local want = not (ns.Consumables.IsQuickBind() or ns.Trinkets.IsQuickBind())
            local okC = ns.Consumables.SetQuickBind(want, true)
            local okT = ns.Trinkets.SetQuickBind(want, true)
            if want then
                if okC and okT then
                    ns.Print(L.KB_BOTH_ON or L.CONS_KB_ON)
                elseif okT then
                    ns.Print(L.TRK_KB_ON or L.CONS_KB_ON)
                elseif okC then
                    ns.Print(L.CONS_KB_ON)
                elseif ns.Print then
                    ns.Print(L.TRK_KB_COMBAT or L.IN_COMBAT)
                end
            elseif ns.Print then
                ns.Print(L.CONS_KB_OFF)
            end
        elseif ns.Consumables and ns.Consumables.ToggleQuickBind then
            ns.Consumables.ToggleQuickBind()
        else
            Help()
        end
    elseif cmd == "unlock" or cmd == "lock" or cmd == "move" then
        if not coreReady then
            if L.RESTART_AFTER_UPDATE then ns.Print(L.RESTART_AFTER_UPDATE) end
            return
        end
        local want = cmd == "unlock" or (cmd == "move" and not ns.unlocked)
        local locked = ns.UI.CombatLocked()
            or (InCombatLockdown and InCombatLockdown() == true)
        if want and locked then
            ns.Print(L.UNLOCK_COMBAT)
        elseif ns.SetUnlocked(want) ~= false then
            ns.Print(ns.unlocked and L.MOVE_ON or L.MOVE_OFF)
        end
    elseif ns.DEV and cmd == "status" then
        Status()
    elseif not ns.DEV and cmd == "trace" then
        -- The diagnostic log is the author's: a release has no such command.
        Help()
    elseif cmd == "trace" and (arg == "on" or arg == "off") then
        ns.db.trace = arg == "on"
        ns.ApplyTrace()
        ns.Print(ns.db.trace and L.TRACE_ON or L.TRACE_OFF)
        if ns.OptionsChanged then ns.OptionsChanged() end
    elseif cmd == "trace" and arg == "clear" then
        ns.ClearTrace()
        ns.Print(L.TRACE_CLEARED)
    else
        Help()
    end
end
end
