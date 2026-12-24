-- RaidDebuffsData.lua: WoW Forever (Interface 16001 / build 1.60.1) raid debuff catalog,
-- non-stacking groups, role presets and icon/name resolvers for RaidDebuffs.lua.
--
-- Based on WoW Forever DBC spell data (wowsims/forever sim/core/buffs/debuffs_auto_gen.go,
-- debuffs_generated_test.go, spells_auto_gen.go), ForeverAuras/SpellNameData.lua, and
-- NaowhForever_Combat/RaidDebuffs/Data/Spells.lua:
--   * Curse of the Elements covers all 6 magic schools in Forever (Curse of Shadow is removed).
--   * Minor Armor Reduction does not stack in Forever: Faerie Fire (usable in Bear/Cat as one spell),
--     Curse of Recklessness, Dust Cloud (Tallstrider), Armor Shatter (Annihilator) and Puncture Armor
--     all share MinorArmorReduction.
--   * Attack Power Reduction (Demoralizing) groups Demo Shout, Demo Roar, Demo Screech, Vindication
--     and Hex of Weakness; Curse of Weakness stacks separately in Forever.
--   * Thunderfury applies two distinct debuffs: 27648 (attack speed slow, non-stacking with Thunder
--     Clap) and 21992 (-25 Nature Resist, independent).
--   * Hit Chance Reduction groups Insect Swarm and Scorpid Sting (non-stacking in Forever).
--   * Stormstrike, Fire Vulnerability, Winter's Chill, Shadow Weaving and Shadow Vulnerability are
--     personal (FromCaster) debuffs in Forever: all start OFF by default and track HARMFUL|PLAYER.
--
-- Creates no frames at load time. Every spell ID appears in at most one entry.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end

local Data = {}
ns.RaidDebuffsData = Data

local function ToSet(list)
    local out = {}
    for i = 1, #list do out[list[i]] = true end
    return out
end

local function UnionLists(members)
    local seen, out = {}, {}
    for i = 1, #members do
        local src = members[i].idList
        for j = 1, #src do
            local id = src[j]
            if not seen[id] then
                seen[id] = true
                out[#out + 1] = id
            end
        end
    end
    return out
end

local function UnionClasses(members)
    local out = {}
    for i = 1, #members do
        local cls = members[i].classes
        if cls then
            for k in pairs(cls) do out[k] = true end
        end
    end
    return next(out) and out or nil
end

-- ---------------------------------------------------------------------------------------------
-- Lightweight defaults available immediately at load (full catalog built lazily on first access).
-- ---------------------------------------------------------------------------------------------
Data.DEFAULT_ORDER = {
    "majorArmor", "minorArmor", "attackPower", "attackSpeed", "hitReduction",
    "curseOfElements", "curseOfWeakness", "huntersMark", "judgementOfWisdom", "judgementOfLight",
    "judgementOfCrusader", "spellVulnerability", "thunderfuryNature", "vampiricEmbrace",
    "giftOfArthas", "annihilator", "bloodFrenzy",
    "stormstrike", "fireVulnerability", "wintersChill", "shadowWeaving", "shadowVulnerability",
}
Data.DEFAULT_PICKED_CSV = "majorArmor,minorArmor,attackPower,attackSpeed,curseOfElements,huntersMark,judgementOfWisdom,judgementOfLight"

local loaded = false
local function EnsureLoaded()
    if loaded then return end
    loaded = true
-- ---------------------------------------------------------------------------------------------
-- Catalog: 5 non-stacking groups + 12 independent raid debuffs + 5 personal Forever debuffs = 22
-- ---------------------------------------------------------------------------------------------
local RAW_ENTRIES = {
    -- A. 5 Non-Stacking Groups (each renders as 1 slot by default, optionally splittable)
    {
        key = "majorArmor", kind = "group", default = true,
        nameEn = "Major Armor", nameDe = "Rüstung (Groß)",
        subEn = "Sunder · Expose Armor", subDe = "Zerreißen · Rüstung schwächen",
        spell = 7386, icon = 132363, stackable = true, maxStacks = 5,
        classSpell = { WARRIOR = 7386, ROGUE = 8647 },
        -- From 1.60.2 on (PTR 71567) Sunder and Expose Armor carry no aura of their own: both set one shared debuff,
        -- Sundered Armor (1334481-1334485, 30 s, 5 stacks), Expose by its combo points. It stands in both lists, so that
        -- split up neither slot calls the other's armor missing. Unknown to the live client (71542) and without effect.
        members = {
            {
                key = "sunderArmor", kind = "member", parentKey = "majorArmor",
                nameEn = "Sunder Armor", nameDe = "Rüstung zerreißen",
                spell = 7386, icon = 132363, stackable = true, maxStacks = 5,
                classes = { WARRIOR = true },
                idList = {
                    7386, 7405, 8380, 11596, 11597, 11971, 13444, 15502,
                    15572, 16145, 21081, 24317, 25051, 27991, 365663,
                    1334481, 1334482, 1334483, 1334484, 1334485,
                },
            },
            {
                key = "exposeArmor", kind = "member", parentKey = "majorArmor",
                nameEn = "Expose Armor", nameDe = "Rüstung schwächen",
                spell = 8647, icon = 132354, stackable = false,
                classes = { ROGUE = true },
                idList = {
                    8647, 8648, 8649, 8650, 8651, 8652, 11197, 11198,
                    1334481, 1334482, 1334483, 1334484, 1334485,
                },
            },
        },
    },
    {
        key = "minorArmor", kind = "group", default = true,
        nameEn = "Minor Armor", nameDe = "Rüstung (Klein)",
        subEn = "Faerie Fire · CoR · Dust · Procs",
        subDe = "Feenfeuer · CoR · Staub · Procs",
        spell = 770, icon = 136033, stackable = true, maxStacks = 3,
        classSpell = { DRUID = 770, WARLOCK = 704, HUNTER = 1265904 },
        members = {
            {
                key = "faerieFire", kind = "member", parentKey = "minorArmor",
                nameEn = "Faerie Fire", nameDe = "Feenfeuer",
                spell = 770, icon = 136033, stackable = false,
                classes = { DRUID = true },
                idList = {
                    770, 778, 784, 1070, 6950, 9749, 9907, 13424, 13752, 16498,
                    16857, 17390, 17391, 17392, 20656, 21670, 1286041, 1288561, 1289452,
                },
            },
            {
                key = "curseOfRecklessness", kind = "member", parentKey = "minorArmor",
                nameEn = "Curse of Recklessness", nameDe = "Fluch der Tollkühnheit",
                spell = 704, icon = 136225, stackable = false,
                classes = { WARLOCK = true },
                idList = { 704, 7658, 7659, 11717, 16231, 1225841 },
            },
            {
                key = "dustCloud", kind = "member", parentKey = "minorArmor",
                nameEn = "Dust Cloud", nameDe = "Staubwolke (Begleiter)",
                spell = 1265904, icon = 136018, stackable = false,
                classes = { HUNTER = true },
                idList = { 1265899, 1265901, 1265902, 1265903, 1265904 },
            },
            {
                key = "armorShatter", kind = "member", parentKey = "minorArmor",
                nameEn = "Armor Shatter (Annihilator)", nameDe = "Rüstungszersplitterung (Annihilator)",
                spell = 16928, icon = 132357, stackable = true, maxStacks = 3,
                idList = { 16928 },
            },
            {
                key = "punctureArmor", kind = "member", parentKey = "minorArmor",
                nameEn = "Puncture Armor", nameDe = "Rüstung durchbohren",
                spell = 17315, icon = 132340, stackable = true, maxStacks = 3,
                idList = { 11791, 17315, 434837, 1293005 },
            },
        },
    },
    {
        key = "attackPower", kind = "group", default = true,
        nameEn = "Attack Power", nameDe = "Angriffskraft",
        subEn = "Demo Shout · Roar · Screech +2",
        subDe = "Demo-Ruf · Gebrüll · Kreischen +2",
        spell = 1160, icon = 132366, stackable = false,
        classSpell = { WARRIOR = 1160, DRUID = 99, HUNTER = 24579, PALADIN = 440667, PRIEST = 19285 },
        members = {
            {
                key = "demoralizingShout", kind = "member", parentKey = "attackPower",
                nameEn = "Demoralizing Shout", nameDe = "Demoralisierender Ruf",
                spell = 1160, icon = 132366, stackable = false,
                classes = { WARRIOR = true },
                idList = { 1160, 6190, 11554, 11555, 11556, 13730, 16244, 19778, 23511, 27579 },
            },
            {
                key = "demoralizingRoar", kind = "member", parentKey = "attackPower",
                nameEn = "Demoralizing Roar", nameDe = "Demoralisierendes Gebrüll",
                spell = 99, icon = 132121, stackable = false,
                classes = { DRUID = true },
                idList = { 99, 1735, 9490, 9747, 9898, 10968, 15727, 15971, 20753, 27551 },
            },
            {
                key = "demoralizingScreech", kind = "member", parentKey = "attackPower",
                nameEn = "Demoralizing Screech", nameDe = "Demoralisierendes Kreischen",
                spell = 24579, icon = 132182, stackable = false,
                classes = { HUNTER = true },
                idList = { 24423, 24424, 24577, 24578, 24579, 24580, 24581, 24582 },
            },
            {
                key = "vindication", kind = "member", parentKey = "attackPower",
                nameEn = "Vindication", nameDe = "Rechtschaffene Schwächung",
                spell = 440667, icon = 135985, stackable = false,
                classes = { PALADIN = true },
                idList = { 440667, 440668 },
            },
            {
                key = "hexOfWeakness", kind = "member", parentKey = "attackPower",
                nameEn = "Hex of Weakness", nameDe = "Verhexung der Schwäche",
                spell = 19285, icon = 136153, stackable = false,
                classes = { PRIEST = true },
                idList = { 9035, 19281, 19282, 19283, 19284, 19285, 19325, 25816, 459710 },
            },
        },
    },
    {
        key = "attackSpeed", kind = "group", default = true,
        nameEn = "Attack Speed", nameDe = "Angriffstempo",
        subEn = "Thunder Clap · Thunderfury",
        subDe = "Donnerknall · Donnerzorn",
        spell = 6343, icon = 136105, stackable = false,
        classSpell = { WARRIOR = 6343 },
        members = {
            {
                key = "thunderClap", kind = "member", parentKey = "attackSpeed",
                nameEn = "Thunder Clap", nameDe = "Donnerknall",
                spell = 6343, icon = 136105, stackable = false,
                classes = { WARRIOR = true },
                idList = {
                    6343, 8198, 8204, 8205, 11580, 11581, 11582, 13532,
                    413589, 461810, 461826, 461827, 461828, 461829, 461830,
                },
            },
            {
                key = "thunderfurySlow", kind = "member", parentKey = "attackSpeed",
                nameEn = "Thunderfury (Attack Speed)", nameDe = "Donnerzorn (Angriffstempo)",
                spell = 27648, icon = 136018, stackable = false,
                idList = { 27648, 468156, 468157 },
            },
        },
    },
    {
        key = "hitReduction", kind = "group", default = false,
        nameEn = "Hit Reduction", nameDe = "Trefferchance",
        subEn = "Insect Swarm · Scorpid Sting", subDe = "Insektenschwarm · Skorpidstich",
        spell = 5570, icon = 136045, stackable = false,
        classSpell = { DRUID = 5570, HUNTER = 3043 },
        members = {
            {
                key = "insectSwarm", kind = "member", parentKey = "hitReduction",
                nameEn = "Insect Swarm", nameDe = "Insektenschwarm",
                spell = 5570, icon = 136045, stackable = false,
                classes = { DRUID = true },
                idList = { 5570, 24974, 24975, 24976, 24977 },
            },
            {
                key = "scorpidSting", kind = "member", parentKey = "hitReduction",
                nameEn = "Scorpid Sting", nameDe = "Skorpidstich",
                spell = 3043, icon = 132169, stackable = false,
                classes = { HUNTER = true },
                idList = { 3043, 18545 },
            },
        },
    },

    -- B. 12 Independent Raid Debuffs
    {
        key = "curseOfElements", kind = "raid", default = true,
        nameEn = "Curse of the Elements", nameDe = "Fluch der Elemente",
        subEn = "All 6 magic schools in Forever", subDe = "Alle 6 Magieschulen in Forever",
        spell = 1311680, icon = 136130, stackable = false,
        classes = { WARLOCK = true },
        idList = { 11723, 11724, 402792, 440892, 1311676, 1311677, 1311680 },
    },
    {
        key = "huntersMark", kind = "raid", default = true,
        nameEn = "Hunter's Mark", nameDe = "Mal des Jägers",
        subEn = "Ranged attack power", subDe = "Distanzangriffskraft",
        spell = 1130, icon = 132212, stackable = false,
        classes = { HUNTER = true },
        idList = { 1130, 14323, 14324, 14325, 1213268 },
    },
    {
        key = "judgementOfWisdom", kind = "raid", default = true,
        nameEn = "Judgement of Wisdom", nameDe = "Richturteil der Weisheit",
        subEn = "Mana restore on hit", subDe = "Mana-Rückgewinn bei Treffern",
        spell = 20186, icon = 135960, stackable = false,
        classes = { PALADIN = true },
        idList = { 20186, 20354, 20355, 25757 },
    },
    {
        key = "judgementOfLight", kind = "raid", default = true,
        nameEn = "Judgement of Light", nameDe = "Richturteil des Lichts",
        subEn = "Healing on melee hits", subDe = "Heilung bei Nahkampftreffern",
        spell = 20185, icon = 135917, stackable = false,
        classes = { PALADIN = true },
        idList = { 20185, 20344, 20345, 20346, 25752, 28775 },
    },
    {
        key = "judgementOfCrusader", kind = "raid", default = false,
        nameEn = "Judgement of the Crusader", nameDe = "Richturteil des Kreuzfahrers",
        subEn = "Holy damage taken", subDe = "Erhöhter Heiligschaden",
        spell = 20188, icon = 135924, stackable = false,
        classes = { PALADIN = true },
        idList = { 20188, 20300, 20301, 20302, 20303, 21183, 25942, 456496 },
    },
    {
        key = "curseOfWeakness", kind = "raid", default = false,
        nameEn = "Curse of Weakness", nameDe = "Fluch der Schwäche",
        subEn = "Stacks with Demo Shout in Forever", subDe = "Stapelt in Forever mit Demo-Ruf",
        spell = 702, icon = 136138, stackable = false,
        classes = { WARLOCK = true },
        idList = { 702, 1108, 1109, 6205, 7646, 8552, 11707, 11708, 11980, 12493, 12741, 17227, 18267, 21007 },
    },
    {
        key = "curseOfTongues", kind = "raid", default = false,
        nameEn = "Curse of Tongues", nameDe = "Fluch der Sprachen",
        subEn = "Slower enemy spell casts", subDe = "Verlangsamt gegnerische Zauber",
        spell = 1714, icon = 136140, stackable = false,
        classes = { WARLOCK = true },
        idList = { 1714, 11719, 12889, 13338, 15470, 25195, 402794, 444046 },
    },
    {
        key = "spellVulnerability", kind = "raid", default = false,
        nameEn = "Spell Vulnerability (Nightfall)", nameDe = "Zauberverwundbarkeit (Nachtlauer)",
        subEn = "+15% spell damage taken", subDe = "+15 % erlittener Zauberschaden",
        spell = 23605, icon = 135900, stackable = false,
        idList = { 23605 },
    },
    {
        key = "giftOfArthas", kind = "raid", default = false,
        nameEn = "Gift of Arthas", nameDe = "Gabe von Arthas",
        subEn = "+8 physical damage taken", subDe = "+8 körperlicher Schaden erlitten",
        spell = 11374, icon = 136066, stackable = false,
        idList = { 11374 },
    },
    {
        key = "vampiricEmbrace", kind = "raid", default = false,
        nameEn = "Vampiric Embrace", nameDe = "Vampirumarmung",
        subEn = "Party healing from shadow damage", subDe = "Gruppenheilung (Schattenschaden)",
        spell = 15286, icon = 136230, stackable = false,
        classes = { PRIEST = true },
        idList = { 15286, 15290, 461966, 1237618 },
    },
    {
        key = "thunderfuryNR", kind = "raid", default = false,
        nameEn = "Thunderfury (Nature Resist)", nameDe = "Donnerzorn (Naturwiderstand)",
        subEn = "-25 Nature Resist (independent)", subDe = "-25 Naturwiderstand (einzeln)",
        spell = 21992, icon = 135358, stackable = false,
        idList = { 21992 },
    },
    {
        key = "judgementOfJustice", kind = "raid", default = false,
        nameEn = "Judgement of Justice", nameDe = "Richturteil der Gerechtigkeit",
        subEn = "Prevents fleeing / limits speed", subDe = "Verhindert Fliehen / Tempo-Limit",
        spell = 20184, icon = 135971, stackable = false,
        classes = { PALADIN = true },
        idList = { 20184, 25944, 25945 },
    },

    -- C. 5 Personal (FromCaster in Forever) Debuffs — all default off and HARMFUL|PLAYER
    {
        key = "stormstrike", kind = "personal", default = false, personal = true,
        nameEn = "Stormstrike", nameDe = "Sturmschlag",
        subEn = "Personal (own Nature spells)", subDe = "Persönlich (eigene Naturzauber)",
        spell = 17364, icon = 132314, stackable = false,
        classes = { SHAMAN = true },
        idList = { 17364, 410156 },
    },
    {
        key = "fireVulnerability", kind = "personal", default = false, personal = true,
        nameEn = "Fire Vulnerability", nameDe = "Feuerverwundbarkeit",
        subEn = "Personal (Improved Scorch)", subDe = "Persönlich (Verb. Versengen)",
        spell = 22959, icon = 135827, stackable = true, maxStacks = 5,
        classes = { MAGE = true },
        idList = { 22959 },
    },
    {
        key = "wintersChill", kind = "personal", default = false, personal = true,
        nameEn = "Winter's Chill", nameDe = "Winterkälte",
        subEn = "Personal (Cone of Cold stacks)", subDe = "Persönlich (Kältekegel-Stapel)",
        spell = 12579, icon = 135836, stackable = true, maxStacks = 5,
        classes = { MAGE = true },
        idList = { 11180, 12579 },
    },
    {
        key = "shadowWeaving", kind = "personal", default = false, personal = true,
        nameEn = "Shadow Weaving", nameDe = "Schattenwirken",
        subEn = "Personal (5 Shadow stacks)", subDe = "Persönlich (5 Schatten-Stapel)",
        spell = 15258, icon = 136123, stackable = true, maxStacks = 5,
        classes = { PRIEST = true },
        idList = { 15257, 15258 },
    },
    {
        key = "shadowVulnerability", kind = "personal", default = false, personal = true,
        nameEn = "Shadow Vulnerability", nameDe = "Schattenverwundbarkeit",
        subEn = "Personal (Improved Shadow Bolt)", subDe = "Persönlich (Verb. Schattenblitz)",
        spell = 17794, icon = 136197, stackable = false,
        classes = { WARLOCK = true },
        idList = { 17794 },
    },
}

-- Build normalized lookup tables lazily on first catalog access.
local byKey, groups, defaultOrder, defaultPicked = {}, {}, {}, {}
for i = 1, #RAW_ENTRIES do
    local e = RAW_ENTRIES[i]
    e.index = i
    defaultOrder[i] = e.key
    byKey[e.key] = e
    if e.default then defaultPicked[#defaultPicked + 1] = e.key end
    if e.kind == "group" and e.members then
        groups[#groups + 1] = e
        for j = 1, #e.members do
            local mem = e.members[j]
            mem.ids = ToSet(mem.idList)
            byKey[mem.key] = mem
        end
        e.idList = UnionLists(e.members)
        e.ids = ToSet(e.idList)
        e.classes = UnionClasses(e.members)
    else
        e.ids = ToSet(e.idList)
    end
end

rawset(Data, "ENTRIES", RAW_ENTRIES)
rawset(Data, "BY_KEY", byKey)
rawset(Data, "GROUPS", groups)
rawset(Data, "DEFAULT_ORDER", defaultOrder)
rawset(Data, "DEFAULT_PICKED_CSV", table.concat(defaultPicked, ","))

-- ---------------------------------------------------------------------------------------------
-- Role Presets (1-click selections, editable afterwards; Stormstrike always stays OFF in presets)
-- ---------------------------------------------------------------------------------------------
local presets = {
    {
        key = "tank", nameEn = "Tank", nameDe = "Tank",
        keys = { "majorArmor", "attackPower", "attackSpeed", "minorArmor", "judgementOfLight", "hitReduction" },
    },
    {
        key = "melee", nameEn = "Melee", nameDe = "Nahkampf",
        keys = { "majorArmor", "minorArmor", "huntersMark", "judgementOfLight", "judgementOfWisdom" },
    },
    {
        key = "caster", nameEn = "Caster", nameDe = "Zauber",
        keys = { "curseOfElements", "judgementOfWisdom", "judgementOfCrusader", "spellVulnerability", "vampiricEmbrace" },
    },
    {
        key = "healer", nameEn = "Healer", nameDe = "Heiler",
        keys = { "attackPower", "attackSpeed", "hitReduction", "judgementOfWisdom", "judgementOfLight", "vampiricEmbrace" },
    },
    {
        key = "raidlead", nameEn = "Raid Lead", nameDe = "Raidlead",
        keys = {
            "majorArmor", "minorArmor", "attackPower", "attackSpeed", "hitReduction",
            "curseOfElements", "huntersMark", "judgementOfWisdom", "judgementOfLight", "judgementOfCrusader",
        },
    },
}

local presetByKey = {}
for i = 1, #presets do
    local p = presets[i]
    p.csv = table.concat(p.keys, ",")
    p.set = ToSet(p.keys)
    presetByKey[p.key] = p
end
rawset(Data, "PRESETS", presets)
rawset(Data, "PRESET_BY_KEY", presetByKey)
end

setmetatable(Data, {
    __index = function(self, key)
        if key == "ENTRIES" or key == "BY_KEY" or key == "GROUPS" or key == "PRESETS" or key == "PRESET_BY_KEY" then
            EnsureLoaded()
            return rawget(self, key)
        end
    end,
})

-- ---------------------------------------------------------------------------------------------
-- Name & icon helpers (runtime texture via S.SpellTexture, static FileID fallback)
-- ---------------------------------------------------------------------------------------------
local german = (GetLocale and GetLocale() == "deDE") or false

function Data.EntryName(entry)
    if not entry then return "" end
    return german and (entry.nameDe or entry.nameEn) or (entry.nameEn or entry.nameDe or entry.key)
end

function Data.EntrySub(entry)
    if not entry then return "" end
    return german and (entry.subDe or entry.subEn or "") or (entry.subEn or entry.subDe or "")
end

function Data.FallbackSpell(entry, class)
    if not entry then return nil end
    if class and entry.classSpell and entry.classSpell[class] then
        return entry.classSpell[class]
    end
    return entry.spell
end

function Data.ResolveIcon(entry, class)
    if not entry then return nil end
    local sid = Data.FallbackSpell(entry, class)
    if sid and S.SpellTexture then
        local tex = S.SpellTexture(sid)
        if tex then return tex end
    end
    if class and entry.members then
        for i = 1, #entry.members do
            local mem = entry.members[i]
            if mem.classes and mem.classes[class] and mem.icon then
                return mem.icon
            end
        end
    end
    return entry.icon
end

function Data.CanClassApply(entry, class)
    if not (entry and class and entry.classes) then return false end
    return entry.classes[class] == true
end
