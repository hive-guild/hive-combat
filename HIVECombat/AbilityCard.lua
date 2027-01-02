-- AbilityCard.lua: unified picklist card block for any class.
--
-- Replaces stacked spec tiles with one centered horizontal block built from the player's
-- chosen abilities: up to three priority cards (66x50) side by side, with smaller 34x34
-- side fields balanced evenly on left and right. Reuses existing charge counters, taunt
-- state, active tank timers and combat-safe AuraContainers without duplicating logic.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L

local AC = {}
ns.AbilityCard = AC

local MAX_MAIN, MAX_SIDE = 3, 6
local FACE = ns.UI.CARD
local CARD_W, CARD_H, CARD_F, HEAD_H = FACE.W, FACE.H, FACE.FIELD, FACE.HEAD
local SIDE_W = 34
local HEAD_KINDS = { "twist", "run", "wait", "warn" }
local BLOCK_SECONDS = 7
local RECKLESS_SECONDS = 8
local HOLY_SHIELD_SECONDS = 10
local LM_SECONDS = 15
local FLURRY_BUFF, GORE_DRINKER_BUFF, GORE_DRINKER_ICON = 12966, 1323969, 135727

AC.MAX_MAIN, AC.MAX_SIDE = MAX_MAIN, MAX_SIDE
AC.CARD_W, AC.CARD_H, AC.SIDE_W = CARD_W, CARD_H, SIDE_W

S.Text({
    AC_PAGE = { "Ability Card", "Eigene Kachel" },
    AC_SUB = { "Combine abilities into one card block", "Fähigkeiten in einer Kachel bündeln" },
    AC_ANCHOR = { "Ability Card", "Eigene Kachel" },
    AC_ON = { "Use Ability Card", "Eigene Kachel nutzen" },
    AC_ON_TIP = {
        "Replaces stacked spec tiles for this class with one card block built from your picklist.",
        "Ersetzt gestapelte Spec-Kacheln dieser Klasse durch eine Kachel aus deiner Auswahl.",
    },
    AC_SEC = { "Abilities", "Fähigkeiten" },
    AC_COUNT = { "%d / %d priority cards", "%d / %d Hauptkarten" },
    AC_OFF = { "Off", "Aus" },
    AC_SIDE = { "Side", "Seite" },
    AC_MAIN = { "Card", "Karte" },
    AC_RESET = { "Reset", "Zurücksetzen" },
    AC_EMPTY = { "Pick at least one ability you have learned.", "Wähle mindestens eine gelernte Fähigkeit." },
    AC_UNLEARNED = { "Not learned", "Nicht gelernt" },
    AC_MAX_MAIN = { "Up to 3 priority cards at once.", "Höchstens 3 Hauptkarten gleichzeitig." },
    AC_MAX_SIDE = { "Up to 6 side icons at once.", "Höchstens 6 Seitenfelder gleichzeitig." },
})

-- Known-spell checks run out of combat only (zero GCD or combat cost).
S.WatchKnown("shieldSlam", "holyStrike", "primalBite", "shred", "wrath", "starfire", "lightningBolt",
    "pyroblast", "arcaneBlast", "arcaneMissiles", "presenceOfMind",
    "garrote", "mutilate", "deathMark", "ghostlyStrike", "multiShot", "wrack", "deathCoil", "shadowBolt")

-- Extra cooldown watches for abilities not watched by any spec module.
-- Registered lazily only once Ability Card is active for that class so turning it off adds zero GCD queries.
local EXTRA_WATCHES = {
    WARRIOR = { { "shieldSlam", 6 } },
    DRUID   = { { "primalBite", 6 } },
    MAGE    = { { "presenceOfMind", 180 } },
    ROGUE   = { { "deathMark", 10 }, { "ghostlyStrike", 20 } },
    HUNTER  = { { "multiShot", 6 } },
    WARLOCK = { { "deathCoil", 120 } },
}
local watchedClass = {}
local function EnsureWatches(class)
    if not class or watchedClass[class] then return end
    watchedClass[class] = true
    local list = EXTRA_WATCHES[class]
    if not list then return end
    for i = 1, #list do S.Watch(list[i][1], list[i][2]) end
end

-- Declarative ability catalog per class. Every key maps to S.RANKS (or a native aura buff).
-- kind: "spell" (default), "shieldBlock", "recklessSwings", "taunt", "massTaunt", "overpower", "execute", "spear", "aura".
-- friendly: true when the ability does not require a hostile target to be ready.
local CLASS_ABILITIES = {
    WARRIOR = {
        { key = "shieldBlock",      word = "BLOCK",    label = "Shield Block",      de = "Schildblock",          kind = "shieldBlock", friendly = true, icon = 2565 },
        { key = "bloodthirst",      word = "BLOOD",    label = "Bloodthirst",       de = "Blutdurst",            talent = "bloodthirst" },
        { key = "whirlwind",        word = "WHIRL",    label = "Whirlwind",         de = "Wirbelwind",           friendly = true },
        { key = "revenge",          word = "REVENGE",  label = "Revenge",           de = "Rache" },
        { key = "mortalStrike",     word = "MORTAL",   label = "Mortal Strike",     de = "Tödlicher Stoß",       talent = "mortalStrike" },
        { key = "overpower",        word = "OP",       label = "Overpower",         de = "Überwältigen",         kind = "overpower" },
        { key = "execute",          word = "EXECUTE",  label = "Execute",           de = "Hinrichten",           kind = "execute" },
        { key = "spearingStrike",   word = "SPEAR",    label = "Spearing Strike",   de = "Spearing Strike",      talent = "spearingStrike", kind = "spear" },
        { key = "shieldSlam",       word = "SLAM",     label = "Shield Slam",       de = "Schildschlag",         talent = "shieldSlam", needShield = true },
        { key = "taunt",            word = "TAUNT",    label = "Taunt",             de = "Spott",                kind = "taunt" },
        { key = "challengingShout", word = "SHOUT",    label = "Challenging Shout", de = "Herausforderungsruf",  kind = "massTaunt", friendly = true },
        { key = "recklessSwings",   word = "RECKLESS", label = "Reckless Swings",   de = "Reckless Swings",
            talent = "recklessSwings", kind = "recklessSwings", friendly = true },
        { key = "flurry",           word = "FLURRY",   label = "Flurry",            de = "Schlaghagel",
            talent = "flurry", kind = "aura", sideOnly = true, buffID = FLURRY_BUFF,
            min = 2, max = 3, unit = "player", filter = "HELPFUL", icon = FLURRY_BUFF },
        { key = "goreDrinker",      word = "GORE",     label = "Gore Drinker",      de = "Gore Drinker",
            talent = "goreDrinker", kind = "aura", sideOnly = true, buffID = GORE_DRINKER_BUFF,
            fallbackIcon = GORE_DRINKER_ICON, min = 1, max = 3, timed = true,
            unit = "player", filter = "HELPFUL", icon = GORE_DRINKER_BUFF },
    },
    PALADIN = {
        { key = "holyShield",     word = "SHIELD", label = "Holy Shield",     de = "Heiliger Schild",   talent = "holyShield", kind = "holyShield", friendly = true },
        { key = "holyStrike",     word = "STRIKE", label = "Holy Strike",     de = "Heiliger Stoß" },
        { key = "judgement",      word = "JUDGE",  label = "Judgement",       de = "Richturteil",       kind = "judgement" },
        { key = "swiftJudgement", word = "SWIFT",  label = "Swift Judgement", de = "Schnelles Urteil",  talent = "swiftJudgement", kind = "judgement" },
        { key = "holyShock",      word = "SHOCK",  label = "Holy Shock",      de = "Heiliger Schock",   talent = "holyShock", kind = "holyShock", friendly = true },
        { key = "divineFavor",    word = "FAVOR",  label = "Divine Favor",    de = "Göttliche Gunst",   talent = "divineFavor", kind = "divineFavor", friendly = true },
        { key = "lightsVigil",    word = "VIGIL",  label = "Light's Vigil",   de = "Wacht des Lichts",  talent = "lightsVigil", friendly = true },
    },
    DRUID = {
        { key = "growl",           word = "TAUNT",     label = "Growl",            de = "Knurren",              kind = "taunt" },
        { key = "challengingRoar", word = "ROAR",      label = "Challenging Roar", de = "Herausforderndes Gebrüll", kind = "massTaunt", friendly = true },
        { key = "primalBite",      word = "BITE",      label = "Primal Bite",      de = "Urzeitlicher Biss",    talent = "primalBite" },
        { key = "shiftingPower",   word = "SHIFT",     label = "Shifting Power",   de = "Wandelnde Macht",      talent = "shiftingPower", friendly = true, calmReady = true },
        { key = "shred",           word = "SHRED",     label = "Shred",            de = "Schreddern",           noCd = true },
        { key = "wrath",           word = "WRATH",     label = "Wrath",            de = "Zorn",                 noCd = true },
        { key = "starfire",        word = "STARFIRE",  label = "Starfire",         de = "Sternenfeuer",         noCd = true },
        { key = "swiftmend",       word = "SWIFT",     label = "Swiftmend",        de = "Rasche Heilung",       talent = "swiftmend", friendly = true, checkRange = true },
        { key = "wildGrowth",      word = "GROWTH",    label = "Wild Growth",      de = "Wildwuchs",            talent = "wildGrowth", friendly = true, checkRange = true },
        { key = "innervate",       word = "INNERVATE", label = "Innervate",        de = "Anregen",              friendly = true, calmReady = true },
        { key = "lacerate",        word = "LACERATE",  label = "Lacerate",         de = "Aufschlitzen",
            talent = "lacerate", kind = "aura", sideOnly = true, rankKey = "lacerate",
            min = 1, max = 5, timed = true, unit = "target", filter = "HARMFUL|PLAYER", icon = 1328617 },
    },
    SHAMAN = {
        { key = "stormstrike",      word = "STORM",   label = "Stormstrike",       de = "Sturmschlag",        talent = "stormstrike" },
        { key = "flameShock",       word = "FLAME",   label = "Flame Shock",       de = "Flammenschock",      noFireImmune = true, calmReady = true },
        { key = "earthShock",       word = "SHOCK",   label = "Earth Shock",       de = "Erdschock" },
        { key = "fireNova",         word = "NOVA",    label = "Fire Nova",         de = "Feuernova",          friendly = true, needFireTotem = true },
        { key = "chainLightning",   word = "CHAIN",   label = "Chain Lightning",   de = "Kettenblitzschlag" },
        { key = "lightningBolt",    word = "BOLT",    label = "Lightning Bolt",    de = "Blitzschlag",        noCd = true },
        { key = "lightningMastery", word = "MASTERY", label = "Lightning Mastery", de = "Blitzbeherrschung",  talent = "lightningMastery", friendly = true, calmReady = true },
        { key = "manaTideTotem",    word = "TIDE",    label = "Mana Tide Totem",   de = "Totem der Manaflut", talent = "manaTideTotem", friendly = true, calmReady = true },
        { key = "riptide",          word = "RIPTIDE", label = "Riptide",           de = "Springflut",         talent = "riptide", friendly = true, checkRange = true },
    },
    MAGE = {
        { key = "fireBlast",      word = "BLAST",    label = "Fire Blast",       de = "Feuerschlag" },
        { key = "pyroblast",      word = "PYRO",     label = "Pyroblast",        de = "Pyroschlag",         noCd = true },
        { key = "arcaneBlast",    word = "ARCANE",   label = "Arcane Blast",     de = "Arkanschlag",        noCd = true },
        { key = "arcaneMissiles", word = "MISSILES", label = "Arcane Missiles",  de = "Arkane Geschosse",   noCd = true, channeled = true },
        { key = "iceLance",       word = "LANCE",    label = "Ice Lance",        de = "Eislanze",           calmReady = true },
        { key = "coneOfCold",     word = "CONE",     label = "Cone of Cold",     de = "Kältekegel",         friendly = true },
        { key = "iceBarrier",     word = "BARRIER",  label = "Ice Barrier",      de = "Eisbarriere",        talent = "iceBarrier", friendly = true, calmReady = true },
        { key = "coldSnap",       word = "SNAP",     label = "Cold Snap",        de = "Kälteeinbruch",      talent = "coldSnap", kind = "coldSnap", friendly = true },
        { key = "presenceOfMind", word = "POM",      label = "Presence of Mind", de = "Geistesgegenwart",   talent = "presenceOfMind", friendly = true, calmReady = true },
    },
    ROGUE = {
        { key = "riposte",        word = "RIPOSTE",  label = "Riposte",          de = "Riposte",            talent = "riposte" },
        { key = "garrote",        word = "GARROTE",  label = "Garrote",          de = "Erdrosseln",         noCd = true },
        { key = "shank",          word = "SHANK",    label = "Shank",            de = "Shank",              calmReady = true },
        { key = "mutilate",       word = "MUTILATE", label = "Mutilate",         de = "Verstümmeln",        talent = "mutilate", noCd = true },
        { key = "deathMark",      word = "MARK",     label = "Death Mark",       de = "Todesmal",           talent = "deathMark" },
        { key = "adrenalineRush", word = "RUSH",     label = "Adrenaline Rush",  de = "Adrenalinrausch",    talent = "adrenalineRush", friendly = true, calmReady = true },
        { key = "bladeFlurry",    word = "FLURRY",   label = "Blade Flurry",     de = "Klingenwirbel",      talent = "bladeFlurry", friendly = true, calmReady = true },
        { key = "ghostlyStrike",  word = "GHOST",    label = "Ghostly Strike",   de = "Geisterhafter Stoß", talent = "ghostlyStrike" },
    },
    HUNTER = {
        { key = "raptorStrike",   word = "RAPTOR",   label = "Raptor Strike",   de = "Raptorstoß",         nextMelee = true },
        { key = "mongooseBite",   word = "MONGOOSE", label = "Mongoose Bite",   de = "Mungobiss" },
        { key = "arcaneShot",     word = "ARCANE",   label = "Arcane Shot",     de = "Arkaner Schuss",    kind = "arcaneShot" },
        { key = "aimedShot",      word = "AIMED",    label = "Aimed Shot",      de = "Gezielter Schuss" },
        { key = "sniperShot",     word = "SNIPER",   label = "Sniper Shot",     de = "Scharfschützenschuss", talent = "sniperShot" },
        { key = "multiShot",      word = "MULTI",    label = "Multi-Shot",      de = "Mehrfachschuss" },
        { key = "summonHawk",     word = "HAWK",     label = "Summon Hawk",     de = "Falke rufen",        talent = "summonHawk", kind = "summonHawk" },
        { key = "immolationTrap", word = "TRAP",     label = "Immolation Trap", de = "Feuerbrandfalle",    friendly = true },
    },
    PRIEST = {
        { key = "mindBlast",       word = "BLAST",     label = "Mind Blast",         de = "Gedankenschlag" },
        { key = "shadowWordDeath", word = "DEATH",     label = "Shadow Word: Death", de = "Schattenwort: Tod", kind = "swd", calmReady = true },
        { key = "darkSacrifice",   word = "SACRIFICE", label = "Dark Sacrifice",     de = "Dunkles Opfer",     friendly = true, calmReady = true },
        { key = "innerFocus",      word = "FOCUS",     label = "Inner Focus",        de = "Innerer Fokus",     talent = "innerFocus", friendly = true, calmReady = true },
        { key = "powerInfusion",   word = "PI",        label = "Power Infusion",     de = "Seele der Macht",   talent = "powerInfusion", friendly = true, calmReady = true },
        { key = "penance",         word = "PENANCE",   label = "Penance",            de = "Sühne",
            talent = "penance", friendly = true, checkRange = true, channeled = true },
        { key = "prayerOfMending", word = "MEND",      label = "Prayer of Mending",  de = "Gebet der Besserung",
            talent = "prayerOfMending", friendly = true, checkRange = true },
    },
    WARLOCK = {
        { key = "wrack",       word = "WRACK",   label = "Wrack",       de = "Pein",          talent = "wrack", noCd = true, channeled = true },
        { key = "conflagrate", word = "CONFLAG", label = "Conflagrate", de = "Feuersbrunst",  talent = "conflagrate" },
        { key = "shadowburn",  word = "BURN",    label = "Shadowburn",  de = "Schattenbrand", calmReady = true },
        { key = "soulFire",    word = "SOUL",    label = "Soul Fire",   de = "Seelenfeuer",   calmReady = true },
        { key = "deathCoil",   word = "COIL",    label = "Death Coil",  de = "Todesmantel",   calmReady = true },
        { key = "shadowBolt",  word = "BOLT",    label = "Shadow Bolt", de = "Schattenblitz", noCd = true },
    },
}
AC.CLASS_ABILITIES = CLASS_ABILITIES

local BY_CLASS_KEY = {}
for cls, list in pairs(CLASS_ABILITIES) do
    local map = {}
    for _, def in ipairs(list) do map[def.key] = def end
    BY_CLASS_KEY[cls] = map
end

local ALL_CLASSES = {}
for cls in pairs(CLASS_ABILITIES) do ALL_CLASSES[cls] = true end

local m = S.Module({
    key = "abilityCard",
    classes = ALL_CLASSES,
    tile = true,
    defaults = { abilityCard = false },
    events = {
        UNIT_SPELLCAST_SUCCEEDED = true,
        SPELL_UPDATE_COOLDOWN = true,
        PLAYER_TARGET_CHANGED = true,
        UPDATE_SHAPESHIFT_FORM = true,
        PLAYER_EQUIPMENT_CHANGED = true,
        PLAYER_SWING = true,
        UNIT_COMBAT = true,
        UNIT_HEALTH = true,
        PLAYER_DEAD = true,
    },
})
AC.module = m
S.Want(m.events)

local function MyClass() return S.class or ns.PlayerClass() or "WARRIOR" end
local Db = S.Db
local function Kit() return S.Kit() end
local function DefOf(class, key)
    local map = BY_CLASS_KEY[class]
    return map and map[key] or nil
end

local function AbilityLabel(def)
    local id = def.icon or (S.RANKS[def.key] and S.RANKS[def.key][1])
    if id and _G.C_Spell and type(_G.C_Spell.GetSpellName) == "function" then
        local ok, name = pcall(_G.C_Spell.GetSpellName, id)
        if ok and Plain(name) and type(name) == "string" and name ~= "" then return name end
    end
    if _G.GetLocale and _G.GetLocale() == "deDE" and def.de then return def.de end
    return def.label or def.key
end
AC.AbilityLabel = AbilityLabel

local function AbilityIcon(def)
    local id = def.icon or (S.RANKS[def.key] and S.RANKS[def.key][1])
    return (id and S.SpellTexture and S.SpellTexture(id)) or def.fallbackIcon
end

-- Smart talent-aware defaults when the player has not customized their picklist for this class.
local function DefaultPick(class)
    if class == "WARRIOR" then
        local tank = S.Has("defiance") or S.Has("shieldSlam")
        local bt = S.Has("bloodthirst")
        if bt and tank then
            local side = { "taunt" }
            if S.Has("recklessSwings") then side[#side + 1] = "recklessSwings" end
            if S.Has("goreDrinker") then side[#side + 1] = "goreDrinker"
            elseif S.Has("flurry") then side[#side + 1] = "flurry" end
            side[#side + 1] = "challengingShout"
            return { main = { "shieldBlock", "bloodthirst", "revenge" }, side = side }
        elseif bt then
            local side = {}
            if S.Has("recklessSwings") then side[#side + 1] = "recklessSwings" end
            if S.Has("goreDrinker") then side[#side + 1] = "goreDrinker"
            elseif S.Has("flurry") then side[#side + 1] = "flurry" end
            if S.Has("spearingStrike") then side[#side + 1] = "spearingStrike" end
            return { main = { "bloodthirst", "whirlwind", "execute" }, side = side }
        elseif S.Has("mortalStrike") then
            local side = { "execute" }
            if S.Has("recklessSwings") then side[#side + 1] = "recklessSwings" end
            if S.Has("spearingStrike") then side[#side + 1] = "spearingStrike" end
            return { main = { "mortalStrike", "overpower" }, side = side }
        elseif tank then
            local main = { "shieldBlock", "revenge" }
            if S.Has("shieldSlam") then main[#main + 1] = "shieldSlam" end
            return { main = main, side = { "taunt", "challengingShout" } }
        end
        return { main = { "shieldBlock", "overpower" }, side = { "taunt", "revenge" } }
    elseif class == "PALADIN" then
        if S.Has("holyShield") then
            local side = { "judgement" }
            if S.Has("swiftJudgement") then side[#side + 1] = "swiftJudgement" end
            return { main = { "holyShield", "holyStrike" }, side = side }
        elseif ns.TwistOn() then
            -- Unsealed Wrath Twist tile already owns Judgement (TwistJudge.lua); avoid duplicating it by default.
            local main = { "holyStrike" }
            if S.Has("holyShock") then main[#main + 1] = "holyShock" end
            local side = {}
            if S.Has("divineFavor") then side[#side + 1] = "divineFavor" end
            return { main = main, side = side }
        elseif S.Has("holyShock") then
            local main = { "holyShock" }
            if S.Has("divineFavor") then main[#main + 1] = "divineFavor" end
            return { main = main, side = { "judgement", "holyStrike" } }
        end
        return { main = { "judgement", "holyStrike" }, side = {} }
    elseif class == "DRUID" then
        if S.Has("lacerate") or S.Has("primalBite") then
            local main = { "growl" }
            if S.Has("primalBite") then main[#main + 1] = "primalBite" end
            local side = {}
            if S.Has("lacerate") then side[#side + 1] = "lacerate" end
            side[#side + 1] = "challengingRoar"
            return { main = main, side = side }
        elseif S.Has("shiftingPower") then
            return { main = { "shiftingPower" }, side = { "shred", "innervate" } }
        elseif S.Has("eclipse") then
            return { main = { "wrath", "starfire" }, side = { "innervate" } }
        elseif S.Has("swiftmend") or S.Has("wildGrowth") then
            local main = {}
            if S.Has("swiftmend") then main[#main + 1] = "swiftmend" end
            if S.Has("wildGrowth") then main[#main + 1] = "wildGrowth" end
            return { main = main, side = { "innervate" } }
        end
        return { main = { "growl" }, side = { "challengingRoar", "innervate" } }
    elseif class == "SHAMAN" then
        if S.Has("stormstrike") then return { main = { "stormstrike", "flameShock", "fireNova" }, side = { "chainLightning", "earthShock" } } end
        if S.Has("lightningMastery") then return { main = { "chainLightning", "flameShock" }, side = { "lightningMastery", "earthShock" } } end
        if S.Has("manaTideTotem") or S.Has("riptide") then
            local main = {}
            if S.Has("riptide") then main[#main + 1] = "riptide" end
            if S.Has("manaTideTotem") then main[#main + 1] = "manaTideTotem" end
            if #main == 0 then main[1] = "flameShock" end
            return { main = main, side = { "flameShock", "earthShock" } }
        end
        return { main = { "flameShock", "fireNova" }, side = { "earthShock", "chainLightning" } }
    elseif class == "MAGE" then
        -- Frostfire spends Fingers of Frost on Frostfire Bolt, not Ice Lance.
        if S.Has("iceBarrier") or (S.Has("fingersOfFrost") and not S.Has("heatingUp")) then
            local side = {}
            if S.Has("iceBarrier") then side[#side + 1] = "iceBarrier" end
            if S.Has("coldSnap") then side[#side + 1] = "coldSnap" end
            return { main = { "iceLance", "coneOfCold" }, side = side }
        elseif S.Has("heatingUp") then
            local main = { "fireBlast" }
            if S.Has("presenceOfMind") then main[#main + 1] = "presenceOfMind" end
            return { main = main, side = { "coneOfCold", "pyroblast" } }
        end
        local main = { "fireBlast" }
        if S.Has("presenceOfMind") then main[#main + 1] = "presenceOfMind" end
        return { main = main, side = { "coneOfCold", "arcaneBlast" } }
    elseif class == "ROGUE" then
        local main = {}
        if S.Has("riposte") then main[#main + 1] = "riposte" end
        main[#main + 1] = "shank"
        if S.Has("deathMark") and #main < 2 then main[#main + 1] = "deathMark" end
        if S.Has("ghostlyStrike") and #main < 2 then main[#main + 1] = "ghostlyStrike" end
        local side = {}
        if S.Has("adrenalineRush") then side[#side + 1] = "adrenalineRush" end
        if S.Has("bladeFlurry") then side[#side + 1] = "bladeFlurry" end
        if S.Has("deathMark") and main[1] ~= "deathMark" and main[2] ~= "deathMark" then side[#side + 1] = "deathMark" end
        if S.Has("mutilate") then side[#side + 1] = "mutilate" end
        return { main = main, side = side }
    elseif class == "HUNTER" then
        local main = { "arcaneShot" }
        if S.Has("summonHawk") then main[#main + 1] = "summonHawk" end
        if S.Knows("aimedShot") == true then main[#main + 1] = "aimedShot" end
        if S.Has("sniperShot") and #main < MAX_MAIN then main[#main + 1] = "sniperShot" end
        if #main < 2 then main[#main + 1] = "multiShot" end
        local side = { "raptorStrike" }
        if main[2] ~= "multiShot" then side[#side + 1] = "multiShot" end
        if S.Has("sniperShot") and main[1] ~= "sniperShot" and main[2] ~= "sniperShot" and main[3] ~= "sniperShot" then
            side[#side + 1] = "sniperShot"
        end
        return { main = main, side = side }
    elseif class == "PRIEST" then
        if S.Has("penance") or S.Has("prayerOfMending") then
            local main = {}
            if S.Has("penance") then main[#main + 1] = "penance" end
            if S.Has("prayerOfMending") then main[#main + 1] = "prayerOfMending" end
            local side = {}
            if S.Has("innerFocus") then side[#side + 1] = "innerFocus" end
            if S.Has("powerInfusion") then side[#side + 1] = "powerInfusion" end
            return { main = main, side = side }
        end
        local side = { "darkSacrifice" }
        if S.Has("innerFocus") then table.insert(side, 1, "innerFocus") end
        return { main = { "mindBlast" }, side = side }
    elseif class == "WARLOCK" then
        local main = {}
        if S.Has("conflagrate") then main[#main + 1] = "conflagrate" end
        if S.Knows("shadowburn") == true then main[#main + 1] = "shadowburn" end
        main[#main + 1] = "soulFire"
        if #main < 2 then main[#main + 1] = "deathCoil" end
        while #main > MAX_MAIN do main[#main] = nil end
        local side = {}
        if main[1] ~= "deathCoil" and main[2] ~= "deathCoil" and main[3] ~= "deathCoil" then side[#side + 1] = "deathCoil" end
        if S.Has("wrack") then side[#side + 1] = "wrack" end
        return { main = main, side = side }
    end
    return { main = {}, side = {} }
end
AC.DefaultPick = DefaultPick

local function SanitizePick(class, raw)
    local main, side, seen = {}, {}, {}
    local map = BY_CLASS_KEY[class]
    if not (map and type(raw) == "table") then return { main = main, side = side } end
    if type(raw.main) == "table" then
        for i = 1, #raw.main do
            local k = raw.main[i]
            local def = map[k]
            if def and not def.sideOnly and not seen[k] and #main < MAX_MAIN then
                seen[k] = true
                main[#main + 1] = k
            end
        end
    end
    if type(raw.side) == "table" then
        for i = 1, #raw.side do
            local k = raw.side[i]
            local def = map[k]
            if def and not seen[k] and #side < MAX_SIDE then
                seen[k] = true
                side[#side + 1] = k
            end
        end
    end
    return { main = main, side = side }
end

-- Profile reads and option changes advance profileGen. A menu edit
-- replaces the saved table, so a pick can be shared until either changes.
local pickCache = {}
local function InvalidatePickCache()
    pickCache.generation = nil
end

function AC.GetPick(class)
    class = class or MyClass()
    local saved = ns.db and type(ns.db.abilityCardPick) == "table" and ns.db.abilityCardPick[class] or nil
    if pickCache.generation == S.profileGen and pickCache.class == class and pickCache.saved == saved then
        return pickCache.pick, pickCache.custom
    end
    local custom = type(saved) == "table"
    local pick = SanitizePick(class, custom and saved or DefaultPick(class))
    pickCache.generation, pickCache.live = S.profileGen, nil
    pickCache.class, pickCache.saved, pickCache.pick, pickCache.custom = class, saved, pick, custom
    return pick, custom
end

-- Whether this character plainly has not learned it: another spec's talent or a later level's spell.
local function Unlearned(def)
    local known
    if def.kind ~= "aura" then known = S.Knows(def.key) end
    if known == nil and def.talent then known = S.Talent(def.talent) end
    return known == false
end

-- What the card is made of: the picks without those not learned (out), which stay picked for the spec or the level that has
-- them. any: whether one is left; where none is, the class's own tiles stand.
function AC.LivePick(class)
    class = class or MyClass()
    local pick, custom = AC.GetPick(class)
    local live = pickCache.live
    if not live then
        live = { main = {}, side = {}, out = {} }
        for _, role in ipairs({ "main", "side" }) do
            for _, key in ipairs(pick[role]) do
                local to = Unlearned(DefOf(class, key)) and live.out or live[role]
                to[#to + 1] = key
            end
        end
        live.any = #live.main + #live.side > 0
        pickCache.live = live
    end
    return live, custom
end

local function RoleOfPick(pick, key)
    for i = 1, #pick.main do if pick.main[i] == key then return "main" end end
    for i = 1, #pick.side do if pick.side[i] == key then return "side" end end
    return "off"
end

function AC.RoleOf(class, key)
    return RoleOfPick(AC.GetPick(class), key)
end

local function SelectionChanged()
    InvalidatePickCache()
    -- OnOption also places the player's main tiles, or defers until combat ends.
    pcall(S.OnOption)
    if ns.OptionsChanged then ns.OptionsChanged() end
end

function AC.SetAbilityRole(class, key, role)
    class = class or MyClass()
    local def = DefOf(class, key)
    if not (ns.db and def) then return false, "invalid" end
    if role == "main" and def.sideOnly then return false, "sideOnly" end
    if role ~= "off" and role ~= "side" and role ~= "main" then return false, "invalid" end
    local pick = AC.GetPick(class)
    if RoleOfPick(pick, key) == role then return true end
    if role == "main" and #pick.main >= MAX_MAIN then return false, "maxMain" end
    if role == "side" and #pick.side >= MAX_SIDE then return false, "maxSide" end

    local newMain, newSide = {}, {}
    for i = 1, #pick.main do if pick.main[i] ~= key then newMain[#newMain + 1] = pick.main[i] end end
    for i = 1, #pick.side do if pick.side[i] ~= key then newSide[#newSide + 1] = pick.side[i] end end
    if role == "main" then newMain[#newMain + 1] = key
    elseif role == "side" then newSide[#newSide + 1] = key end

    if type(ns.db.abilityCardPick) ~= "table" then ns.db.abilityCardPick = {} end
    ns.db.abilityCardPick[class] = { main = newMain, side = newSide }
    SelectionChanged()
    return true
end

function AC.ResetPick(class)
    class = class or MyClass()
    if ns.db and type(ns.db.abilityCardPick) == "table" then
        ns.db.abilityCardPick[class] = nil
        if not next(ns.db.abilityCardPick) then ns.db.abilityCardPick = nil end
    end
    SelectionChanged()
end

local tile, liveBlock, unlocked = nil, nil, false
local laid, laySig, layGlow, pageRefresh = false, nil, nil, nil
local lastActive, lastShamanW = false, 0
local combatPick, combatCustom
local lmUntil = nil
local execPhase = false
local unlockSeals = nil
local auraPending = false
local auraRetry = {}

local function LiveGlowKind()
    local k = S.GlowKind()
    -- Switching to proc glow mid-combat cannot lift the frame until lockdown ends: stay inside the card with rim.
    if k == "proc" and S.Locked() and layGlow ~= "proc" then return "rim" end
    return k
end

local function PickSig(class, pick)
    return class .. "|" .. table.concat(pick.main, ",") .. "|" .. table.concat(pick.side, ",") .. "|" .. tostring(S.GlowKind())
end

local function LayoutFresh()
    if not (tile and laid and laySig) then return false end
    local class = MyClass()
    return laySig == PickSig(class, AC.LivePick(class))
end

function AC.IsEnabled(class)
    class = class or MyClass()
    local db = ns.db
    if not db then return false end
    return type(db.abilityCardByClass) == "table" and db.abilityCardByClass[class] == true
end

function AC.SetEnabled(class, on)
    class = class or MyClass()
    if not ns.db then return end
    if type(ns.db.abilityCardByClass) ~= "table" then ns.db.abilityCardByClass = {} end
    ns.db.abilityCardByClass[class] = (on == true) or nil
    if not next(ns.db.abilityCardByClass) then ns.db.abilityCardByClass = nil end
    ns.db.abilityCard = false
    SelectionChanged()
end

-- Whether it is the player's tile: on, and something of it is learned.
function AC.Chosen(class)
    class = class or MyClass()
    return AC.IsEnabled(class) and AC.LivePick(class).any
end
-- The same with none of the class's displays paused.
function AC.Active(class) return ns.ClassDisplaysOn() and AC.Chosen(class) end

local function InUse()
    return (combatPick ~= nil and S.Locked()) or AC.Active()
end

-- True when the unified card is both active and ready to stand (not waiting for combat end to build or relayout).
function AC.ReadyToStand(class)
    class = class or MyClass()
    if MyClass() ~= class then return false end
    if combatPick and S.Locked() then return true end
    if not AC.Active(class) then return false end
    if S.Locked() and not LayoutFresh() then return false end
    return true
end

-- Track the icons that are actually on screen. Menu edits during
-- lockdown belong to the next layout and must not interrupt charge counts.
function AC.Tracks(class, key)
    if not key or MyClass() ~= class then return false end
    if combatPick and S.Locked() then return RoleOfPick(combatPick, key) ~= "off" end
    return AC.Active(class) and RoleOfPick(AC.LivePick(class), key) ~= "off"
end

-- Replaces stacked main spec tiles of the player's current class once the unified card is ready to stand.
-- Mid-combat enable/disable defers handover until combat ends so stacked tiles never vanish, overlap, or show stale picks.
-- Paladin's Unsealed Wrath twist tile stays independent so seal twisting never breaks.
function AC.OwnsAnchor(anchorKey)
    if not combatPick and not (ns.db and ns.db.abilityCardByClass) then return false end
    if not anchorKey or anchorKey == "@twist" or anchorKey == "abilityCardTile" then return false end
    local class = MyClass()
    if not AC.ReadyToStand(class) then return false end
    if class == "PALADIN" and anchorKey == "protTaunt" then return true end
    local list = S.MAIN_TILES and S.MAIN_TILES[class]
    if not list then return false end
    for i = 1, #list do
        if list[i] == anchorKey then return true end
    end
    return false
end

-- ---------------------------------------------------------------------------------------------
-- Rendering primitives: standalone 66x50 priority card & 34x34 side field, safe in Card & Row.
-- ---------------------------------------------------------------------------------------------
-- On a row the brackets at a picture's corners are a highlight of their own. Returns what shows them.
local function Brackets(on, at)
    local lines = ns.tileRow and S.RowBrackets(on, at) or {}
    local function Show(shown, c)
        for i = 1, #lines do
            lines[i]:SetShown(shown)
            if shown then lines[i]:SetVertexColor(c[1], c[2], c[3]) end
        end
    end
    Show(false)
    return Show
end
local function GlowTone(color)
    local golds = ns.Twist and ns.Twist.GLOW_COLORS or {}
    return golds[color] or golds.gold or { 1, 0.85, 0.30 }
end

local function BuildPriorityCard(parent)
    local K = Kit()
    local slot = CreateFrame("Frame", nil, parent)
    slot:SetSize(CARD_W, CARD_H)
    slot.hpCard, slot.hpF = slot, CARD_F
    slot.hpCell = K.Cell(slot)

    local field = S.Field(slot, CARD_F, nil, FACE.TIME)
    field:SetSize(CARD_W, CARD_F)
    field:ClearAllPoints()
    field:SetPoint("BOTTOM", slot, "BOTTOM", 0, 0)
    field.hpCard, field.hpCardW, field.hpCardH, field.hpCardFace = slot, CARD_W, CARD_F, true
    if field.hpCell then
        K.Join(field.hpCell, field, nil)
        field.hpCell.ground:Hide()
        field.hpCell.sides:Hide()
        field.hpCell.dots[1]:Hide()
        field.hpCell.dots[2]:Hide()
    end
    K.Crop(field.icon, CARD_W - 2, CARD_F - 2, S.CARD.ZOOM, S.CARD.MID)
    if field.cooldown then ns.UI.CountdownFont(field.cooldown, FACE.TIME) end
    S.FieldCount(field)
    S.FieldRun(field, "run")
    S.FieldTime(field)

    local heads = {}
    for _, kind in ipairs(HEAD_KINDS) do
        local pal = K.PLAQUES[kind]
        local plate = CreateFrame("Frame", nil, slot)
        plate:SetSize(CARD_W, HEAD_H)
        plate:SetPoint("TOP", slot, "TOP", 0, 0)
        plate:SetFrameLevel(slot:GetFrameLevel() + 6)
        K.PlaqueFill(plate, pal)
        for _, p in ipairs({ { "TOPLEFT", 1 }, { "TOPRIGHT", -1 } }) do
            local dot = K.Solid(plate, "OVERLAY", { 0, 0, 0 })
            dot:SetPoint(p[1], p[2], -1); dot:SetSize(1, 1)
        end
        local text = K.PlaqueText(plate, "", pal, kind == "wait" and FACE.REST or FACE.SIZE)
        text:SetPoint("CENTER", K.TEXT_NUDGE, K.TEXT_DROP)
        text.hpRoom = CARD_W - 2
        plate:Hide()
        heads[kind] = { plate = plate, text = text }
    end

    -- A rim round the whole card; the game's own glow, where that is chosen, shines out from behind it.
    local rimFrame = CreateFrame("Frame", nil, slot)
    rimFrame:SetAllPoints(slot)
    rimFrame:SetFrameLevel(slot:GetFrameLevel() + 7)
    local rimLines = {}
    local edges = {
        { "TOPLEFT", 1, -1, "TOPRIGHT", -1, -1 },
        { "BOTTOMLEFT", 1, 1, "BOTTOMRIGHT", -1, 1 },
        { "TOPLEFT", 1, -1, "BOTTOMLEFT", 1, 1 },
        { "TOPRIGHT", -1, -1, "BOTTOMRIGHT", -1, 1 },
    }
    for i, e in ipairs(edges) do
        local line = K.Solid(rimFrame, "OVERLAY", { 1, 1, 1 })
        ns.UI.Unsnap(line)
        line:SetPoint(e[1], rimFrame, e[1], e[2], e[3])
        line:SetPoint(e[4], rimFrame, e[4], e[5], e[6])
        if i <= 2 then line:SetHeight(1) else line:SetWidth(1) end
        line:Hide()
        rimLines[i] = line
    end
    local brackets = Brackets(rimFrame, field)

    local glowHost = CreateFrame("Frame", nil, slot)
    glowHost:SetAllPoints(slot)
    glowHost:SetFrameLevel(slot:GetFrameLevel() + 6)
    local _, procPick = K.Glow(glowHost, nil, CARD_W, CARD_H, nil, nil, slot:GetFrameLevel() - 1)
    procPick("none")

    function slot.PaintHead(word, kind)
        local fk = ns.FontKey and ns.FontKey() or nil
        if slot.hWord == word and slot.hKind == kind and slot.hFont == fk then return end
        for _, k in ipairs(HEAD_KINDS) do
            local h = heads[k]
            if k == kind then
                h.text:SetText(S.HeadWord(word or ""))
                K.FitPlaque(h.text)
            end
            h.plate:SetShown(k == kind)
        end
        slot.hWord, slot.hKind, slot.hFont = word, kind, fk
    end

    function slot.SetGlow(on, overrideColor)
        on = on == true
        local kind = on and LiveGlowKind() or "none"
        local color = overrideColor or S.GlowColor()
        if slot.gOn == on and slot.gKind == kind and slot.gCol == color then return end
        local c = GlowTone(color)
        local corners = kind == "corners" and overrideColor ~= "ember"
        local showRim = on and (overrideColor == "ember" or kind ~= "none") and not corners
        brackets(corners, c)
        for i = 1, 4 do
            rimLines[i]:SetShown(showRim)
            if showRim then rimLines[i]:SetVertexColor(c[1], c[2], c[3]) end
        end
        pcall(procPick, (on and kind == "proc" and overrideColor ~= "ember") and "proc" or "none", color)
        slot.gOn, slot.gKind, slot.gCol = on, kind, color
    end

    slot.field, slot.heads = field, heads
    slot:Hide()
    return slot
end

local function BuildSideSlot(parent)
    local K = Kit()
    local f = S.Field(parent, SIDE_W)
    f:SetSize(SIDE_W, SIDE_W)
    f.hpCard, f.hpCardW, f.hpCardH, f.hpCardFace = nil, SIDE_W, SIDE_W, true
    f.icon:SetTexCoord(0.15, 0.85, 0.15, 0.85)
    S.FieldCount(f)
    S.FieldRun(f, "run")
    S.FieldTime(f)
    local wrap = CreateFrame("Frame", nil, f)
    wrap:SetAllPoints(f)
    wrap:SetFrameLevel(f:GetFrameLevel() + 6)
    local _, pick = K.Glow(wrap, nil, SIDE_W, SIDE_W)
    local brackets = Brackets(wrap, f)
    pick("none")
    function f.SetGlow(on, overrideColor)
        on = on == true
        local kind = on and LiveGlowKind() or "none"
        if on and overrideColor == "ember" then kind = "rim" end
        local color = overrideColor or S.GlowColor()
        if f.gOn == on and f.gKind == kind and f.gCol == color then return end
        brackets(kind == "corners", GlowTone(color))
        pcall(pick, kind == "corners" and "none" or kind, color)
        f.gOn, f.gKind, f.gCol = on, kind, color
    end
    f:Hide()
    return f
end

local function BuildBlankSlot(parent)
    local f = S.Field(parent, SIDE_W)
    f:SetSize(SIDE_W, SIDE_W)
    f.hpCardW, f.hpCardH = SIDE_W, SIDE_W
    f.icon:SetColorTexture(1, 1, 1, 1)
    ns.UI.Blend(f.icon, Kit().TRACK, Kit().RAISED)
    f.hpBlank = true
    f:Hide()
    return f
end

-- Native AuraContainer host for passive side trackers (Flurry, Gore Drinker, Lacerate).
-- Created and enabled out of combat only; in combat only parent alpha changes.
local function EnsureAuraOverlay(slot, def)
    if not (slot and def and def.kind == "aura") then return end
    local auras = rawget(slot, "acAuras")
    if not auras then auras = {}; slot.acAuras = auras end
    local entry = auras[def.key]
    if entry and (entry.box or entry.failed) then return entry end
    if S.Locked() or S.AurasClosed() then
        auraPending = true
        return entry
    end
    entry = entry or {}
    auras[def.key] = entry
    local made
    local ok, err = pcall(function()
        local okA, whyA = S.EnsureAuraContainer()
        if not okA then error(whyA, 0) end
        local ids = {}
        if def.rankKey and S.RANKS[def.rankKey] then
            for _, id in ipairs(S.RANKS[def.rankKey]) do ids[id] = true end
        elseif def.buffID then
            ids[def.buffID] = true
        end
        local c = CreateFrame("AuraContainer", nil, slot, "CustomAuraContainerTemplate")
        made = c
        c:SetAllPoints(slot)
        c:SetFrameLevel(slot:GetFrameLevel() + 3)
        c:SetEnabled(false)
        c:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None)
        local button = c:AddAuraSlot("AC_" .. def.key, def.filter or "HELPFUL", {
            candidateFilters = { includeSpellIDs = ids },
            initializeFrame = function(b)
                b:SetFrameLevel(c:GetFrameLevel() + 1)
                b:SetAllPoints(c)
                b:EnableMouse(false)
                if def.timed then
                    local obj = S.TimedStackFace(b, { size = SIDE_W, fillParent = true, foot = true, keepFoot = true, icon = def.icon, tone = "run" })
                    if def.fallbackIcon and obj.icon and (not obj.icon.GetTexture or not obj.icon:GetTexture()) then
                        obj.icon:SetTexture(def.fallbackIcon)
                    end
                    entry.cell = obj
                    S.BindTimedStack(b, obj, { min = def.min or 1, max = def.max or 3 })
                else
                    local icon = b:CreateTexture(nil, "ARTWORK")
                    icon:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
                    icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
                    icon:SetTexCoord(0.15, 0.85, 0.15, 0.85)
                    ns.UI.IconVignette(b, icon, 1)
                    if Kit() then entry.dots = Kit().Corners(b) end
                    b:SetIcon(icon)
                    b.hpCardW, b.hpCardFace = SIDE_W, true
                    local _, gate, took = S.NativeCount(b, b, { min = def.min or 2, max = def.max or 3, plain = true, up = S.CARD.COUNT })
                    if not took then
                        if gate then gate:Hide() end
                        local count = b:CreateFontString(nil, "OVERLAY")
                        ns.SetFont(count, S.TILE.COUNT_SIZE, "OUTLINE")
                        count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
                        if not pcall(b.SetApplicationCount, b, count, {}) then b:SetApplicationCount(count) end
                    end
                end
            end,
        })
        if button == false then error("slot refused", 0) end
        if c:SetUnit(def.unit or "player") == false then error("unit refused", 0) end
        entry.box = c
        entry.unit = def.unit or "player"
        entry.enabled = false
    end)
    if not ok then
        if made then pcall(made.SetEnabled, made, false); pcall(made.Hide, made) end
        entry.failed = tostring(err):sub(1, 30)
    end
    return entry
end

local function SyncSlotAuras(slot, activeKey, joinSide, outer)
    local auras = slot and rawget(slot, "acAuras")
    if type(auras) ~= "table" then return end
    local needChange = false
    for k, entry in pairs(auras) do
        local on = (k == activeKey)
        if entry.box and entry.enabled ~= on then needChange = true; break end
    end
    if S.Locked() or S.AurasClosed() then
        if needChange then auraPending = true end
        return
    end
    for k, entry in pairs(auras) do
        local on = (k == activeKey)
        if entry.box and entry.enabled ~= on then
            local ok1, r1 = pcall(entry.box.SetEnabled, entry.box, on)
            local ok2 = pcall(entry.box.SetShown, entry.box, on)
            if ok1 and r1 ~= false and ok2 then entry.enabled = on end
        end
        if on then
            if entry.cell then pcall(Kit().Join, entry.cell.cell, entry.cell.frame, joinSide, outer) end
            for i, dot in ipairs(entry.dots or {}) do pcall(dot.SetShown, dot, joinSide ~= (i % 2 == 1 and "left" or "right")) end
        end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Layout: centered block of 1..3 priority cards with balanced left/right side fields.
-- ---------------------------------------------------------------------------------------------
-- Between two cards, and from a card to a field beside it: one black line for both, whatever the highlight is.
local CARD_GAP, SIDE_GAP = 4, -1

local function BuildBlock(parent)
    local block = { parent = parent, mains = {}, sides = {} }
    for i = 1, MAX_MAIN do block.mains[i] = BuildPriorityCard(parent) end
    for i = 1, MAX_SIDE do block.sides[i] = BuildSideSlot(parent) end
    block.blank = BuildBlankSlot(parent)
    return block
end

local EnsureDeathDanger

local function LayBlock(block, class, pick, live)
    local K = Kit()
    local mainList, sideList = pick.main or {}, pick.side or {}
    local nMain, nSide = math.min(MAX_MAIN, #mainList), math.min(MAX_SIDE, #sideList)
    local nLeft = math.ceil(nSide / 2)
    local nRight = nSide - nLeft
    local needBlank = nMain > 0 and nLeft > nRight

    for i = 1, MAX_MAIN do
        local slot = block.mains[i]
        slot:SetShown(i <= nMain)
        slot._key = i <= nMain and mainList[i] or nil
        if live and slot._key == "shadowWordDeath" then EnsureDeathDanger(slot, true) end
    end
    for i = 1, MAX_SIDE do
        local slot = block.sides[i]
        slot:SetShown(i <= nSide)
        slot._key = i <= nSide and sideList[i] or nil
        if i > nSide and live then SyncSlotAuras(slot, nil, nil) end
        if live and slot._key == "shadowWordDeath" then EnsureDeathDanger(slot, false) end
    end
    block.blank:SetShown(needBlank)

    local centerW = nMain > 0 and (nMain * CARD_W + (nMain - 1) * CARD_GAP) or 0
    local sidePerSide = nMain > 0 and nLeft or 0
    local totalW, totalH
    if nMain > 0 then
        totalW = centerW + 2 * sidePerSide * (SIDE_W + SIDE_GAP)
        totalH = CARD_H
        local x0 = -centerW / 2
        for i = 1, nMain do
            local slot = block.mains[i]
            slot:ClearAllPoints()
            slot:SetPoint("BOTTOMLEFT", block.parent, "BOTTOM", x0 + (i - 1) * (CARD_W + CARD_GAP), 0)
        end
        -- Left side fields grow outward from the leftmost priority card.
        local anchorL = block.mains[1]
        for idx = nLeft, 1, -1 do
            local f = block.sides[idx]
            local outer = (idx < nLeft)
            f:ClearAllPoints()
            f:SetPoint("BOTTOMRIGHT", anchorL, "BOTTOMLEFT", -SIDE_GAP, 0)
            local join = "right"
            if rawget(f, "hpCell") then K.Join(f.hpCell, f, join, outer) end
            if live then
                local def = DefOf(class, f._key)
                if def and def.kind == "aura" then EnsureAuraOverlay(f, def) end
                SyncSlotAuras(f, def and def.kind == "aura" and def.key or nil, join, outer)
            end
            anchorL = f
        end
        -- Right side fields grow outward from the rightmost priority card.
        local anchorR = block.mains[nMain]
        for idx = nLeft + 1, nSide do
            local f = block.sides[idx]
            local outer = (idx > nLeft + 1)
            f:ClearAllPoints()
            f:SetPoint("BOTTOMLEFT", anchorR, "BOTTOMRIGHT", SIDE_GAP, 0)
            local join = "left"
            if rawget(f, "hpCell") then K.Join(f.hpCell, f, join, outer) end
            if live then
                local def = DefOf(class, f._key)
                if def and def.kind == "aura" then EnsureAuraOverlay(f, def) end
                SyncSlotAuras(f, def and def.kind == "aura" and def.key or nil, join, outer)
            end
            anchorR = f
        end
        if needBlank then
            local b = block.blank
            b:ClearAllPoints()
            b:SetPoint("BOTTOMLEFT", anchorR, "BOTTOMRIGHT", SIDE_GAP, 0)
            if rawget(b, "hpCell") then K.Join(b.hpCell, b, "left", nRight > 0) end
        end
    else
        local step = SIDE_W + SIDE_GAP
        totalW = nSide > 0 and (nSide * SIDE_W + (nSide - 1) * SIDE_GAP) or CARD_W
        totalH = SIDE_W
        local x0 = -totalW / 2
        for i = 1, nSide do
            local f = block.sides[i]
            f:ClearAllPoints()
            f:SetPoint("BOTTOMLEFT", block.parent, "BOTTOM", x0 + (i - 1) * step, 0)
            local join = i > 1 and "left" or nil
            if rawget(f, "hpCell") then K.Join(f.hpCell, f, join, i > 1) end
            if live then
                local def = DefOf(class, f._key)
                if def and def.kind == "aura" then EnsureAuraOverlay(f, def) end
                SyncSlotAuras(f, def and def.kind == "aura" and def.key or nil, join, i > 1)
            end
        end
    end

    block.parent:SetSize(totalW, totalH)
    block.width, block.height, block.nMain, block.nSide = totalW, totalH, nMain, nSide
    block.layKind = S.GlowKind()
    return totalW, totalH
end

local function PickDimensions(class)
    local pick = AC.LivePick(class)
    local nMain = math.min(MAX_MAIN, #(pick.main or {}))
    local nSide = math.min(MAX_SIDE, #(pick.side or {}))
    if nMain > 0 then
        local centerW = nMain * CARD_W + (nMain - 1) * CARD_GAP
        local sidePerSide = math.ceil(nSide / 2)
        return centerW + 2 * sidePerSide * (SIDE_W + SIDE_GAP), CARD_H
    end
    local totalW = nSide > 0 and (nSide * SIDE_W + (nSide - 1) * SIDE_GAP) or CARD_W
    return totalW, SIDE_W
end

function AC.Size(class)
    class = class or MyClass()
    if liveBlock and liveBlock.width and liveBlock.height and laid and class == MyClass() then
        return liveBlock.width, liveBlock.height
    end
    return PickDimensions(class)
end

-- ---------------------------------------------------------------------------------------------
-- State evaluation & painting for each ability slot (live combat or preview sample).
-- ---------------------------------------------------------------------------------------------
local function SetSlotIcon(field, spellKey, def)
    local key = spellKey or (def and def.key)
    if field._iconKey == key then return end
    field._iconKey = key
    if def and def.kind == "aura" then
        local tex = AbilityIcon(def)
        if tex then field.icon:SetTexture(tex) else S.Picture(field.icon, def.icon or key) end
    else
        S.SetIcon(field, key)
    end
end

local cdRev = 0
local function SetSlotSweep(field, spellKey, sweep)
    if not field.cooldown then return end
    if sweep then
        if field._acSweepOn == true and field._acSweepSpell == spellKey and field._acSweepRev == cdRev then return end
        field._acSweepOn, field._acSweepSpell, field._acSweepRev = true, spellKey, cdRev
        S.Sweep(field.cooldown, spellKey)
    else
        if field._acSweepOn == false then return end
        field._acSweepOn, field._acSweepSpell, field._acSweepRev = false, nil, nil
        pcall(field.cooldown.Clear, field.cooldown)
    end
end

local evalBuf = {}
local function SetEval(spell, word, head, lit, glow, count, share, tone, time, sweep, hideCd, unsure, glowColor, swdDanger)
    evalBuf.spell, evalBuf.word, evalBuf.head = spell, word, head
    evalBuf.lit, evalBuf.glow, evalBuf.count = lit, glow, count
    evalBuf.share, evalBuf.tone, evalBuf.time = share, tone, time
    evalBuf.sweep, evalBuf.hideCd, evalBuf.unsure = sweep, hideCd, unsure
    evalBuf.glowColor, evalBuf.swdDanger = glowColor, swdDanger
    return evalBuf
end

-- Native LOW HP warning overlay for Shadow Word: Death (mirrors Priest.lua's UnitHealthPercent step curve).
local hpLoCurve, hpLoShare
local function LowHpCurve(minHp)
    if hpLoCurve and hpLoShare == minHp then return hpLoCurve end
    local util = _G.C_CurveUtil
    local step = _G.Enum and _G.Enum.LuaCurveType and _G.Enum.LuaCurveType.Step
    if not (util and type(util.CreateCurve) == "function" and step) then return nil end
    local ok, cv = pcall(function()
        local c = util.CreateCurve()
        c:SetType(step)
        c:AddPoint(0, 1)
        c:AddPoint(minHp, 1)
        c:AddPoint(math.min(1, minHp + 0.001), 0)
        c:AddPoint(1, 0)
        return c
    end)
    if not ok then return nil end
    hpLoCurve, hpLoShare = cv, minHp
    return cv
end

EnsureDeathDanger = function(host, isCard)
    local wrap = rawget(host, "acDeathDanger")
    if wrap or S.Locked() then return wrap end
    local K = Kit()
    if not K then return nil end
    wrap = CreateFrame("Frame", nil, host)
    wrap:SetAllPoints(host)
    wrap:SetFrameLevel(host:GetFrameLevel() + 8)
    wrap:EnableMouse(false)
    local c = ns.Twist.GLOW_COLORS.ember
    local edges = {
        { "TOPLEFT", 1, -1, "TOPRIGHT", -1, -1 },
        { "BOTTOMLEFT", 1, 1, "BOTTOMRIGHT", -1, 1 },
        { "TOPLEFT", 1, -1, "BOTTOMLEFT", 1, 1 },
        { "TOPRIGHT", -1, -1, "BOTTOMRIGHT", -1, 1 },
    }
    for i, e in ipairs(edges) do
        local line = K.Solid(wrap, "OVERLAY", c)
        ns.UI.Unsnap(line)
        line:SetPoint(e[1], wrap, e[1], e[2], e[3])
        line:SetPoint(e[4], wrap, e[4], e[5], e[6])
        if i <= 2 then line:SetHeight(1) else line:SetWidth(1) end
    end
    if isCard then
        local pal = K.PLAQUES.warn
        local plate = CreateFrame("Frame", nil, wrap)
        plate:SetSize(CARD_W, HEAD_H)
        plate:SetPoint("TOP", wrap, "TOP", 0, 0)
        plate:SetFrameLevel(wrap:GetFrameLevel() + 1)
        K.PlaqueFill(plate, pal)
        local text = K.PlaqueText(plate, S.HeadWord("LOW HP"), pal, FACE.SIZE)
        text:SetPoint("CENTER", K.TEXT_NUDGE, K.TEXT_DROP)
        text.hpRoom = CARD_W - 2
        K.FitPlaque(text)
    end
    wrap:Show()
    wrap:SetAlpha(0)
    host.acDeathDanger = wrap
    return wrap
end

local function SyncDeathDanger(host, isCard, active)
    local wrap = rawget(host, "acDeathDanger")
    if not active then
        if wrap then wrap:SetAlpha(0) end
        return
    end
    local minHp = tonumber(Db().priestDeathHpMin) or 0.35
    if minHp <= 0 then
        if wrap then wrap:SetAlpha(0) end
        return
    end
    wrap = wrap or EnsureDeathDanger(host, isCard)
    if not wrap then return end
    local get = _G.UnitHealthPercent
    local cv = type(get) == "function" and LowHpCurve(minHp) or nil
    if not cv then wrap:SetAlpha(0); return end
    local ok, val = pcall(get, "player", false, cv)
    if not (ok and pcall(wrap.SetAlpha, wrap, val)) then wrap:SetAlpha(0) end
end

local function IsQueued(key)
    local fn = _G.C_Spell and _G.C_Spell.IsCurrentSpell
    if type(fn) ~= "function" then return false end
    local id = S.Rank(key)
    if not id then return false end
    local ok, v = pcall(fn, id)
    return ok and Plain(v) and v == true
end

-- Tracks target Execute phase locally so Ability Card remembers it even when Fury/Arms tiles are off.
local function InExecutePhase()
    if S.Knows("execute") == true then
        local u, noPow = S.Usable("execute")
        if u == true then execPhase = true
        elseif u == false and noPow ~= true then execPhase = false end
    end
    return execPhase
        or (ns.Arms and ns.Arms.state and ns.Arms.state.execPhase == true)
        or (ns.Fury and ns.Fury.state and ns.Fury.state.execPhase == true)
end

-- Returns (lit, gold): gold only in Battle Stance (no rage-dumping stance swap);
-- in Berserker Stance, rage ceiling (<=35) is secret without Fury's native swap curve -> calm lit only, never gold.
local function EvalSpear(enemy)
    if enemy == false or S.Knows("spearingStrike") ~= true then return false, false end
    local stance = ns.Arms and ns.Arms.Stance and ns.Arms.Stance() or nil
    if stance == "defensive" then return false, false end
    if S.Ready("spearingStrike") ~= "ready" or S.InRange("spearingStrike") == false then return false, false end
    local usable, noPower = S.Usable("spearingStrike")
    if noPower == true then return false, false end
    if stance == "battle" or stance == nil then
        local ready = usable == true
        return ready, ready
    end
    -- Berserker Stance: respect Execute phase (both active usable & sticky post-Execute phase) and swap lock.
    if InExecutePhase() then return false, false end
    if S.Has("bloodthirst") and ns.Fury and ns.Fury.SpearReady then
        return ns.Fury.SpearReady(enemy) == true, false
    end
    if ns.Arms and ns.Arms.StanceLocked and ns.Arms.StanceLocked() then return false, false end
    if S.Has("mortalStrike") and S.Knows("mortalStrike") == true then
        local left = S.CooldownLeft("mortalStrike")
        if not (left and left >= 1.5) then return false, false end
    end
    return (usable == true or usable == false), false
end

local function EvalAbility(def, now, enemy, sample, index)
    if sample then
        if def.kind == "shieldBlock" then
            return SetEval("shieldBlock", "BLOCK", "run", true, false, 2, 0.65, "run")
        elseif def.kind == "holyShield" then
            return SetEval("holyShield", "SHIELD", "run", true, false, 4, 0.70, "run")
        elseif def.kind == "recklessSwings" then
            return SetEval("recklessSwings", "RECKLESS", "run", true, false, 3, 0.75, "run")
        elseif def.kind == "aura" then
            return SetEval(def.key, def.word, "wait", true, false, def.max or 3, def.timed and 0.7 or nil, "run")
        end
        if def.noCd or def.calmReady or def.kind == "massTaunt" then
            return SetEval(def.key, def.word, "wait", index == 1, false)
        end
        local ready = (index == 1)
        return SetEval(def.key, def.word, ready and "twist" or "wait", ready, ready)
    end

    local kind = def.kind or "spell"
    if kind == "aura" then
        return SetEval(def.key, def.word, "wait", false, false)
    end
    -- Never interrupt a Hunter Volley channel with gold shot cues (mirrors Hunter.lua).
    if MyClass() == "HUNTER" and ns.Hunter and ns.Hunter.VolleyActive and ns.Hunter.VolleyActive(now) == true then
        return SetEval(def.key, def.word, "wait", false, false, nil, nil, nil, nil, true)
    end

    if kind == "shieldBlock" then
        local b = ns.Tanks and ns.Tanks.warrior and ns.Tanks.warrior.block
        local castable = S.Ready("shieldBlock") == "ready" and S.ShieldOn() == true and S.Usable("shieldBlock") == true
        local charges = b and b.charges or 0
        local maybe = b and b.maybe or 0
        if charges > 0 and not (b.unsure or S.registered.UNIT_COMBAT ~= true or charges - maybe <= 0) then
            local left = BLOCK_SECONDS - (now - (b.at or now))
            local share = math.max(0, math.min(1, left / BLOCK_SECONDS))
            return SetEval("shieldBlock", "BLOCK", "run", true, false, charges - maybe, share, "run", nil, true)
        elseif castable then
            return SetEval("shieldBlock", "BLOCK", "twist", true, true, nil, nil, nil, nil, true)
        end
        local unsure = (charges > 0 and not (b and b.unsure) and S.registered.UNIT_COMBAT == true) and math.min(maybe, charges) or 0
        return SetEval("shieldBlock", "BLOCK", "wait", false, false, unsure, nil, nil, nil, true, nil, unsure > 0)
    end

    if kind == "recklessSwings" then
        local left = ns.Fury and ns.Fury.Left and ns.Fury.Left(now) or 0
        local fst = ns.Fury and ns.Fury.state
        local heard = S.registered.PLAYER_SWING == true
        if left > 0 and heard and not (fst and fst.unsure) then
            local share = math.max(0, math.min(1, (RECKLESS_SECONDS - (now - (fst and fst.castAt or now))) / RECKLESS_SECONDS))
            return SetEval("recklessSwings", "RECKLESS", "run", true, false, left, share, "run", nil, false)
        end
        local ready = S.Castable("recklessSwings")
        return SetEval("recklessSwings", "RECKLESS", ready and "twist" or "wait", ready, ready, nil, nil, nil, nil, not ready)
    end

    if kind == "taunt" then
        local mod = (def.key == "growl") and (ns.Tanks and ns.Tanks.bear) or (ns.Tanks and ns.Tanks.warrior)
        local tState = mod and ns.Tanks and ns.Tanks.State and ns.Tanks.State(mod)
        if tState then
            local single = tState.single or def.key
            local ready = tState.taunt == "ready"
            local word = single == "mockingBlow" and "MOCKING" or "TAUNT"
            return SetEval(single, word, ready and "twist" or "wait", ready or tState.taunt == "held", ready, nil, nil, nil, nil, true)
        end
    end

    if kind == "holyShield" then
        local up, left, charges, maybe, hsUnsure
        if ns.Prot and ns.Prot.ActiveShield then up, left, charges, maybe, hsUnsure = ns.Prot.ActiveShield(now) end
        if up and not hsUnsure and S.registered.UNIT_COMBAT == true and charges > 0 then
            local share = math.max(0, math.min(1, left / HOLY_SHIELD_SECONDS))
            return SetEval("holyShield", "SHIELD", "run", true, false, charges, share, "run", left, true, true)
        end
        local castable = S.Ready("holyShield") == "ready" and S.ShieldOn() == true and S.Usable("holyShield") == true
        if castable then
            return SetEval("holyShield", "SHIELD", "twist", true, true, nil, nil, nil, nil, true)
        end
        if up then
            local share = math.max(0, math.min(1, (left or 0) / HOLY_SHIELD_SECONDS))
            local u = (not hsUnsure and S.registered.UNIT_COMBAT == true) and (maybe or 0) or 0
            return SetEval("holyShield", "SHIELD", "run", true, false, u, share, "run", left, true, true, u > 0)
        end
        return SetEval("holyShield", "SHIELD", "wait", false, false, nil, nil, nil, nil, true)
    end

    if kind == "massTaunt" then
        local activeLeft, total
        if ns.TankCDs and ns.TankCDs.ActiveLeft then activeLeft, total = ns.TankCDs.ActiveLeft(def.key) end
        if activeLeft and activeLeft > 0 then
            local share = (total and total > 0) and (activeLeft / total) or nil
            return SetEval(def.key, def.word, "run", true, false, nil, share, "amber", activeLeft, true, true)
        end
        -- Long emergency AoE taunt lights up calmly when available without permanent gold glow.
        local ready = S.Castable(def.key)
        return SetEval(def.key, def.word, "wait", ready, false, nil, nil, nil, nil, true)
    end

    if kind == "judgement" then
        -- Off-tank under Seal of Fury: red warning plaque & red ember rim on side fields instead of gold.
        if ns.Prot and ns.Prot.OffTankFury and ns.Prot.OffTankFury(now) then
            return SetEval(def.key, "TAUNTS", "warn", true, true, nil, nil, nil, nil, true, nil, nil, "ember")
        end
        -- Unsealed Wrath Twist tile: mirror TwistJudge (dark when blocked, gold only when TwistJudge says "judge").
        if ns.TwistOn() and ns.TwistJudge and ns.TwistJudge.Shows and ns.TwistJudge.Shows() then
            if ns.TwistJudge.Blocked and ns.TwistJudge.Blocked() then
                return SetEval(def.key, def.word, "wait", false, false, nil, nil, nil, nil, true)
            end
            if def.key == "judgement" and ns.TwistJudge.Ready then
                local castable = enemy ~= false and S.Castable(def.key) and S.InRange(def.key) ~= false
                local judgeNow = castable and ns.TwistJudge.Ready() == true
                return SetEval(def.key, def.word, judgeNow and "twist" or "wait", castable, judgeNow, nil, nil, nil, nil, true)
            end
        end
        local castable = enemy ~= false and S.Castable(def.key) and S.InRange(def.key) ~= false
        -- Under Seal of Fury, Judgement is a taunt: keep calm when a tank already holds the target.
        if ns.Prot and ns.Prot.FuryUp and ns.Prot.FuryUp() == true then
            local sit = ns.Plates and ns.Plates.TauntSituation and ns.Plates.TauntSituation() or "unknown"
            if sit == "held" or sit == "inactive" then
                return SetEval(def.key, def.word, "wait", castable, false, nil, nil, nil, nil, true)
            end
        end
        return SetEval(def.key, def.word, castable and "twist" or "wait", castable, castable, nil, nil, nil, nil, true)
    end

    if kind == "swd" then
        local ready = enemy ~= false and S.Castable("shadowWordDeath") and S.InRange("shadowWordDeath") ~= false
        return SetEval("shadowWordDeath", "DEATH", "wait", ready, false, nil, nil, nil, nil, true, nil, nil, nil, ready)
    end

    if kind == "coldSnap" then
        local ready = S.Castable("coldSnap")
        local cocLeft = S.CooldownLeft("coneOfCold")
        local worth = ready and cocLeft ~= nil and cocLeft >= 7
        return SetEval("coldSnap", "SNAP", worth and "twist" or "wait", ready, worth, nil, nil, nil, nil, true)
    end

    if kind == "holyShock" then
        local healer = ns.PaladinHolyHealer() == true
        local castable = S.Castable("holyShock")
        local ok = castable and S.InRange("holyShock") ~= false and (healer or enemy == true)
        return SetEval("holyShock", "SHOCK", ok and "twist" or "wait", ok, ok, nil, nil, nil, nil, true)
    end

    if kind == "divineFavor" then
        local dfReady = S.Castable("divineFavor")
        if S.Has("holyShock") then
            local healer = ns.PaladinHolyHealer() == true
            local hsOk = S.Castable("holyShock") and S.InRange("holyShock") ~= false and (healer or enemy == true)
            local pair = dfReady and hsOk
            return SetEval("divineFavor", "FAVOR", pair and "twist" or "wait", dfReady, pair, nil, nil, nil, nil, true)
        end
        return SetEval("divineFavor", "FAVOR", "wait", dfReady, false, nil, nil, nil, nil, true)
    end

    if kind == "summonHawk" then
        local castable = enemy ~= false and S.Castable("summonHawk") and S.InRange("summonHawk") ~= false
        local need, count = true, 0
        if ns.Hunter and ns.Hunter.NeedHawk then need, count = ns.Hunter.NeedHawk(now) end
        local go = castable and need == true
        return SetEval("summonHawk", "HAWK", go and "twist" or "wait", castable or (count or 0) > 0, go, count, nil, nil, nil, true)
    end

    if kind == "arcaneShot" then
        local castable = enemy ~= false and S.Castable("arcaneShot") and S.InRange("arcaneShot") ~= false
        local hawkFirst = S.Has("summonHawk") and S.Knows("summonHawk") == true and S.Castable("summonHawk")
            and S.InRange("summonHawk") ~= false and ns.Hunter and ns.Hunter.NeedHawk and ns.Hunter.NeedHawk(now) == true
        local go = castable and not hawkFirst
        return SetEval("arcaneShot", "ARCANE", go and "twist" or "wait", castable, go, nil, nil, nil, nil, true)
    end

    if kind == "overpower" then
        local stance = ns.Arms and ns.Arms.Stance and ns.Arms.Stance() or nil
        if stance == "defensive" then
            return SetEval("overpower", "OP", "wait", false, false, nil, nil, nil, nil, true)
        end
        local usable, noPower = S.Usable("overpower")
        local window = ns.Plates and ns.Plates.OverpowerWindow and ns.Plates.OverpowerWindow() == true
        if stance == "battle" or stance == nil then
            local ready = enemy ~= false and S.Knows("overpower") == true and S.Ready("overpower") == "ready"
                and S.InRange("overpower") ~= false and noPower ~= true and (usable == true or window)
            return SetEval("overpower", "OP", ready and "twist" or "wait", ready, ready, nil, nil, nil, nil, true)
        end
        -- Berserker Stance: rage ceiling (30/35/70) is secret without Arms/Fury native swap curves -> calm lit only, never gold.
        local locked = ns.Arms and ns.Arms.StanceLocked and ns.Arms.StanceLocked() == true
        local swapOpen = enemy ~= false and not locked and not InExecutePhase() and S.Knows("overpower") == true
            and S.Ready("overpower") == "ready" and S.InRange("overpower") ~= false and noPower ~= true
            and (usable == true or window)
        return SetEval("overpower", "OP", "wait", swapOpen, false, nil, nil, nil, nil, true)
    end

    if kind == "execute" then
        local ready = enemy ~= false and S.Knows("execute") == true and S.Usable("execute") == true and S.InRange("execute") ~= false
        return SetEval("execute", "EXECUTE", ready and "twist" or "wait", ready, ready, nil, nil, nil, nil, false)
    end

    if kind == "spear" then
        local lit, gold = EvalSpear(enemy)
        return SetEval("spearingStrike", "SPEAR", gold and "twist" or "wait", lit, gold, nil, nil, nil, nil, true)
    end

    local needEnemy = not def.friendly
    local moving = def.channeled and S.Moving() or S.Moving(def.key)
    if def.noCd then
        -- Filler spells without a cooldown light up calmly when castable instead of glowing gold all fight.
        local ready = (not needEnemy or enemy ~= false) and not moving and S.Knows(def.key) == true
            and S.Usable(def.key) == true and (def.friendly or S.InRange(def.key) ~= false)
        return SetEval(def.key, def.word, "wait", ready, false, nil, nil, nil, nil, false)
    end

    local queued = def.nextMelee and S.inCombat and IsQueued(def.key)
    local totemOk = not def.needFireTotem
        or (ns.Enhancement and ns.Enhancement.FireTotemUp and ns.Enhancement.FireTotemUp() == true)
    local fireOk = not def.noFireImmune
        or not (ns.Enhancement and ns.Enhancement.FlameImmune and ns.Enhancement.FlameImmune() == true)
    local shieldOk = not def.needShield or S.ShieldOn() == true
    local rangeOk = (def.friendly and not def.checkRange) or S.InRange(def.key) ~= false
    local ready = (not needEnemy or enemy ~= false) and not moving and not queued and totemOk and fireOk and shieldOk
        and S.Castable(def.key) and rangeOk
    if def.calmReady then
        return SetEval(def.key, def.word, "wait", ready, false, nil, nil, nil, nil, true)
    end
    return SetEval(def.key, def.word, ready and "twist" or "wait", ready, ready, nil, nil, nil, nil, true)
end

local DIM_TEXT = S.DIM
local LIGHT_TEXT = ns.UI.COLOR.text

local function PaintSlot(field, slotOrNil, def, state, sample)
    SetSlotIcon(field, state.spell, def)
    S.Lit(field, state.lit == true)
    if slotOrNil then
        slotOrNil.PaintHead(state.word, state.head)
        slotOrNil.SetGlow(state.glow == true, state.glowColor)
        SyncDeathDanger(slotOrNil, true, (not sample) and S.inCombat and state.swdDanger == true)
    else
        field.SetGlow(state.glow == true, state.glowColor)
        SyncDeathDanger(field, false, (not sample) and S.inCombat and state.swdDanger == true)
    end
    local chip = S.SetCount(field, state.count or 0)
    if chip then
        local isUnsure = state.unsure == true
        if chip.hpUnsure ~= isUnsure then
            local c = isUnsure and DIM_TEXT or LIGHT_TEXT
            chip.text:SetTextColor(c[1], c[2], c[3])
            chip.hpUnsure = isUnsure
        end
    end
    S.SetTime(field, state.time)
    S.SetRun(field, state.share, state.tone or "run")
    if field.cooldown and field.cooldown.SetHideCountdownNumbers then
        local hide = state.hideCd == true
        if field._hideCd ~= hide then
            if pcall(field.cooldown.SetHideCountdownNumbers, field.cooldown, hide) then field._hideCd = hide end
        end
    end
    SetSlotSweep(field, state.spell, (not sample) and state.sweep == true)
end

local function PaintBlock(block, class, now, sample)
    local enemy = true
    if not sample then enemy = S.TargetEnemy() end
    for i = 1, block.nMain or 0 do
        local slot = block.mains[i]
        local def = DefOf(class, slot._key)
        if def then
            PaintSlot(slot.field, slot, def, EvalAbility(def, now, enemy, sample, i), sample)
        end
    end
    for i = 1, block.nSide or 0 do
        local f = block.sides[i]
        local def = DefOf(class, f._key)
        if def then
            PaintSlot(f, nil, def, EvalAbility(def, now, enemy, sample, i + 10), sample)
        end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Live tile, anchor, events, tick & /hc check.
-- ---------------------------------------------------------------------------------------------
local anchor = S.Anchor("abilityCardTile", L.AC_ANCHOR, 0, -190, CARD_W, CARD_H)
anchor.module = m
anchor.mainAllClasses = true
anchor.routine = true
anchor.enabled = function() return AC.Active() end
anchor.sideOver = function()
    if MyClass() == "PALADIN" and not ns.TwistOn() and ns.SealChipOn()
        and ns.Twist and ns.Twist.SealLeftWidth then
        return ns.Twist.SealLeftWidth() or 0, 0
    end
    return 0, 0
end
anchor.over = function()
    if MyClass() == "PALADIN" and not ns.TwistOn() and ns.SealChipOn()
        and ns.Twist and ns.Twist.SealTopHeight then
        return ns.Twist.SealTopHeight(anchor.w) or 0
    end
    return 0
end
AC.anchor = anchor

local function SyncUnlockSeal(show)
    if not (tile and ns.Twist and ns.Twist.UpdateSampleSeal) then return end
    local pal = MyClass() == "PALADIN" and not ns.TwistOn()
    local want = show == true and pal and ns.SealChipOn() == true
    if want or unlockSeals then
        unlockSeals = unlockSeals or {}
        local w, h = AC.Size("PALADIN")
        ns.Twist.UpdateSampleSeal(unlockSeals, tile, tile, want, false, w, h)
    end
end

local function Build()
    if tile then return tile end
    EnsureWatches(MyClass())
    local f = S.AnchorFrame(anchor)
    S.Visible(f, false)
    f:SetSize(CARD_W, CARD_H)
    liveBlock = BuildBlock(f)
    f:Show()
    f:SetAlpha(0)
    tile = f
    return f
end

local function Lay()
    if not tile or S.Locked() then return end
    local class = MyClass()
    local pick = AC.LivePick(class)
    auraPending = false
    local w, h = LayBlock(liveBlock, class, pick, true)
    anchor.w, anchor.h = w, h
    laid = true
    layGlow = S.GlowKind()
    cdRev = cdRev + 1
    if auraPending then
        laySig = nil
        S.RetryAura(auraRetry, function()
            if tile and AC.Active() and not S.Locked() then Lay(); AC.Refresh() end
        end)
    else
        laySig = PickSig(class, pick)
    end
end

local driver = CreateFrame("Frame")
driver:Hide()
local elapsed = 0
driver:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + (tonumber(dt) or 0)
    local fast = (ns.Fury and ns.Fury.state and (ns.Fury.state.charges or 0) > 0)
        or (ns.Tanks and ns.Tanks.warrior and ns.Tanks.warrior.block and (ns.Tanks.warrior.block.charges or 0) > 0)
    if elapsed < (fast and 0.1 or 0.2) then return end
    elapsed = 0
    if not (tile and InUse() and (S.inCombat or unlocked)) then driver:Hide(); return end
    pcall(AC.Refresh)
end)

local function Drive()
    if tile and InUse() and (unlocked or S.inCombat) then driver:Show() else driver:Hide() end
end

function AC.Refresh(now)
    now = now or ns.Now()
    if not InUse() then
        if tile then S.Visible(tile, false) end
        if liveBlock and not S.Locked() then
            for i = 1, MAX_SIDE do SyncSlotAuras(liveBlock.sides[i], nil, nil) end
            laySig = nil
        end
        driver:Hide()
        return
    end
    local class = MyClass()
    EnsureWatches(class)
    local show = S.inCombat or unlocked
    -- First enable or stale relayout during combat lockdown: defer takeover until combat ends.
    local locked = S.Locked()
    if locked and not combatPick and not LayoutFresh() then return end
    if not tile then Build() end
    if not locked and not LayoutFresh() then
        Lay()
        S.PlaceAnchor(anchor)
    end
    S.Visible(tile, show)
    SyncUnlockSeal(unlocked and not S.inCombat)
    if show then
        if S.WithSnap then
            S.WithSnap(PaintBlock, liveBlock, class, now, unlocked and not S.inCombat)
        else
            PaintBlock(liveBlock, class, now, unlocked and not S.inCombat)
        end
    end
    Drive()
end

anchor.OnUnlock = function(on)
    unlocked = on == true
    if unlocked and AC.Active() then
        Build()
        Lay()
    end
    AC.Refresh()
end

function m.WantsEvent(_, event)
    if not InUse() then return false end
    if event == "PLAYER_SWING" then return MyClass() == "WARRIOR" end
    if event == "UNIT_COMBAT" then return MyClass() == "WARRIOR" or MyClass() == "PALADIN" end
    if event == "UNIT_HEALTH" then return AC.Tracks("PRIEST", "shadowWordDeath") end
    return true
end

function m.OnEvent(_, event, a1, a2, a3, a4)
    -- Other modules can subscribe to swings or health on the same frame.
    if not m.WantsEvent(m, event) then return end
    if event == "UNIT_HEALTH" then
        if Plain(a1) and a1 == "player" and S.inCombat then AC.Refresh() end
        return
    elseif event == "PLAYER_DEAD" then
        lmUntil, execPhase = nil, false
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if a1 == "player" and Plain(a3) and type(a3) == "number" then
            local cls = MyClass()
            local now = ns.Now()
            if cls == "SHAMAN" and S.Is("lightningMastery", a3) then
                lmUntil = now + LM_SECONDS
            end
            local list = CLASS_ABILITIES[cls] or {}
            local hit
            for i = 1, #list do
                local def = list[i]
                if def.kind ~= "aura" and not def.noCd and S.Is(def.key, a3) then
                    hit = def.key
                    break
                end
            end
            if not hit and cls == "WARRIOR" and S.Is("mockingBlow", a3) then hit = "mockingBlow" end
            if hit then
                -- Preserve spec-specific cast guards (Lightning Mastery instant CL, Prot Holy Shield echo).
                if hit == "chainLightning" and ((lmUntil and lmUntil > now)
                    or (ns.Elemental and ns.Elemental.LMActive and ns.Elemental.LMActive(now))) then
                    hit = nil
                elseif hit == "holyShield" and ((ns.Prot and ns.Prot.HolyShieldEcho and ns.Prot.HolyShieldEcho(now))
                    or (S.CooldownLeft("holyShield") or 0) > 1) then
                    hit = nil
                end
                if hit then
                    if hit == "coldSnap" then
                        S.ResetCooldown("coneOfCold")
                        S.ResetCooldown("iceBarrier")
                    elseif hit == "soulFire" and ns.Warlock and ns.Warlock.SyncSoulFireBase then
                        ns.Warlock.SyncSoulFireBase()
                    end
                    S.Cast(hit); cdRev = cdRev + 1
                end
            end
        end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        if S.CooldownEvent(a1, a2, a3, a4) == false then return end
        cdRev = cdRev + 1
    elseif event == "PLAYER_TARGET_CHANGED" then
        execPhase = false
        if liveBlock then
            for i = 1, MAX_SIDE do
                local s = liveBlock.sides[i]
                local auras = s and rawget(s, "acAuras")
                if type(auras) == "table" then
                    for _, entry in pairs(auras) do
                        if entry.box and entry.enabled and entry.unit == "target" then
                            pcall(entry.box.UpdateAllAuras, entry.box)
                        end
                    end
                end
            end
        end
    end
    AC.Refresh()
end

function m.OnCombat(_, entering)
    InvalidatePickCache()
    cdRev = cdRev + 1
    if entering then
        local active = AC.Active()
        if active and not S.Locked() then
            Build()
            if not LayoutFresh() then Lay() end
        end
        if not combatPick and active and LayoutFresh() then combatPick, combatCustom = AC.LivePick() end
    else
        local wasInCombat = combatPick ~= nil
        combatPick, combatCustom = nil, nil
        execPhase = false
        local nowOn = AC.Active()
        local wasDeferred = nowOn and not LayoutFresh()
        if nowOn then
            Build()
            Lay()
        end
        if wasDeferred or (wasInCombat and not nowOn) then
            pcall(S.OnOption)
            pcall(S.PlaceMains, MyClass())
        end
    end
    AC.Refresh()
end

function m.OnProfile()
    if not S.inCombat then combatPick, combatCustom = nil, nil end
    InvalidatePickCache()
    cdRev = cdRev + 1
    local on = AC.Active()
    if on and not S.Locked() then
        Build()
        Lay()
    end
    if lastActive ~= on then
        lastActive = on
        if not S.Locked() then
            pcall(S.PlaceMains, MyClass())
            if ns.unlocked then pcall(S.SetUnlocked, true) end
        end
    end
    if MyClass() == "SHAMAN" and not S.Locked() then
        local sw = on and (AC.Size("SHAMAN") or 0) or 0
        if sw ~= lastShamanW then
            lastShamanW = sw
            if ns.Reminders and ns.Reminders.Refresh then pcall(ns.Reminders.Refresh) end
        end
    end
    AC.Refresh()
    if pageRefresh then pcall(pageRefresh) end
end

function m.OnOptionCombat()
    InvalidatePickCache()
    AC.Refresh()
    if pageRefresh then pcall(pageRefresh) end
end

function m.Check(_, add)
    local class = MyClass()
    if not AC.ReadyToStand(class) then
        local out = AC.LivePick(class).out
        local reason = AC.Active(class) and "pending" or not AC.IsEnabled(class) and "option"
            or #out > 0 and "unlearned:" .. table.concat(out, ",") or "empty"
        add("active=no why=" .. reason)
        return
    end
    local pick, custom = AC.LivePick(class)
    if combatPick and S.Locked() then
        pick, custom = combatPick, combatCustom
        if not AC.Active(class) or not LayoutFresh() then add("pending=yes") end
    end
    add("active=yes custom=" .. (custom and "T" or "F") .. " main=" .. (#pick.main > 0 and table.concat(pick.main, ",") or "-"))
    local sideText = #pick.side > 0 and table.concat(pick.side, ",") or "-"
    if #sideText <= 55 then
        add("side=" .. sideText)
    else
        add("side:")
        for i = 1, #pick.side do add(pick.side[i]) end
    end
    if tile and liveBlock then
        local states = {}
        for i = 1, liveBlock.nMain or 0 do
            local sl = liveBlock.mains[i]
            if sl._key then states[#states + 1] = sl._key .. ":" .. tostring(sl.hKind or "?") end
        end
        for i = 1, liveBlock.nSide or 0 do
            local sf = liveBlock.sides[i]
            if sf._key then
                local def = DefOf(class, sf._key)
                states[#states + 1] = sf._key .. ":" .. (def and def.kind == "aura" and "aura" or (sf.gOn and "go" or (sf._lit and "lit" or "wait")))
            end
        end
        add("frame=" .. (tile:GetAlpha() > 0 and "shown" or "a0") .. " w=" .. tostring(liveBlock.width or 0))
        if #states > 0 then
            add("slots:")
            for i = 1, #states do add(states[i]) end
        end
    else
        add("frame=none")
    end
end

-- ---------------------------------------------------------------------------------------------
-- Options Page: Class Tile -> Ability Card (with live preview stage & picklist).
-- ---------------------------------------------------------------------------------------------
local function BuildPicklistPage(page, kit)
    local L2, WK, UI = kit.L, ns.WinKit, ns.UI
    local COLOR = UI.COLOR
    local win = WK and WK.WIN or {}

    local onRow = kit.ToggleRow(page, "abilityCard", L2.AC_ON, L2.AC_ON_TIP)
    onRow.wide = true

    local sec = kit.Heading(page, L2.AC_SEC, 132355)
    local noteMsg
    local resetBtn = WK.Ghost(sec, L2.AC_RESET, 136, function()
        noteMsg = nil
        AC.ResetPick(MyClass())
    end)
    UI.Action(resetBtn, "restore")
    resetBtn:SetPoint("RIGHT", sec, "RIGHT", -4, 0)

    local wrap = CreateFrame("Frame", nil, page)
    wrap.wide = true
    local meta = kit.Text and kit.Text(wrap, "HINT", COLOR.dim, "") or wrap:CreateFontString(nil, "OVERLAY")
    if not kit.Text then ns.SetBodyFont(meta, win.HINT or 12, ""); meta:SetTextColor(COLOR.dim[1], COLOR.dim[2], COLOR.dim[3]) end
    meta:SetPoint("TOPLEFT", wrap, "TOPLEFT", 8, -4)
    meta:SetJustifyH("LEFT")

    local notice = wrap:CreateFontString(nil, "OVERLAY")
    ns.SetBodyFont(notice, win.HINT or 12, "")
    WK.Track(notice, "HINT")
    notice:SetTextColor((COLOR.warn or COLOR.text)[1], (COLOR.warn or COLOR.text)[2], (COLOR.warn or COLOR.text)[3])
    notice:SetPoint("TOPRIGHT", wrap, "TOPRIGHT", -8, -4)
    notice:SetJustifyH("RIGHT")
    notice:Hide()

    local rows = {}
    local RefreshList

    local function MakePickRow(i)
        if rows[i] then return rows[i] end
        local r = CreateFrame("Frame", nil, wrap)
        r:SetHeight(36)
        r.bg = UI.Fill(r, "BACKGROUND", COLOR.menuRaised, 0.45)
        r.bg:SetAllPoints()

        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(22, 22)
        r.icon:SetPoint("LEFT", r, "LEFT", 8, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

        r.name = r:CreateFontString(nil, "OVERLAY")
        ns.SetBodyFont(r.name, win.ROW or 14, "")
        WK.Track(r.name, "ROW")
        r.name:SetTextColor(COLOR.text[1], COLOR.text[2], COLOR.text[3])
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.name:SetJustifyH("LEFT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end

        r.need = r:CreateFontString(nil, "OVERLAY")
        ns.SetBodyFont(r.need, win.HINT or 12, "")
        WK.Track(r.need, "HINT")
        r.need:SetTextColor(COLOR.dim[1], COLOR.dim[2], COLOR.dim[3])
        r.need:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -1)
        r.need:SetJustifyH("LEFT")
        if r.need.SetWordWrap then r.need:SetWordWrap(false) end
        r.need:SetText(L2.AC_UNLEARNED)
        r.need:Hide()

        -- Segmented role buttons: Off | Side | Card (Card hidden for sideOnly aura trackers).
        local seg = CreateFrame("Frame", nil, r)
        seg:SetHeight(win.BTN_H or 28)
        seg:SetPoint("RIGHT", r, "RIGHT", -6, 0)
        seg.bg = UI.Fill(seg, "BACKGROUND", COLOR.inset, 0.8)
        seg.bg:SetAllPoints()
        UI.Border(seg, COLOR.line, 1, "BORDER", 1)
        seg.btns = {}
        local choices = { { "off", L2.AC_OFF }, { "side", L2.AC_SIDE }, { "main", L2.AC_MAIN } }
        for ci, ch in ipairs(choices) do
            local b = CreateFrame("Button", nil, seg)
            b.roleKey = ch[1]
            b.fill = UI.Fill(b, "ARTWORK", COLOR.selected, 0)
            b.fill:SetPoint("TOPLEFT", win.SEG_INSET or 3, -(win.SEG_INSET or 3))
            b.fill:SetPoint("BOTTOMRIGHT", -(win.SEG_INSET or 3), win.SEG_INSET or 3)
            b.label = b:CreateFontString(nil, "OVERLAY")
            ns.SetBodyFont(b.label, win.BUTTON or 13, "", "strong")
            WK.Track(b.label, "BUTTON")
            b.label:SetAllPoints(b)
            b.label:SetJustifyH("CENTER")
            b.label:SetJustifyV("MIDDLE")
            if b.label.SetWordWrap then b.label:SetWordWrap(false) end
            b.label:SetText(ch[2])
            if UI.SetupChoice then UI.SetupChoice(b) end
            b:SetScript("OnClick", function()
                if not r._def then return end
                local ok, why = AC.SetAbilityRole(MyClass(), r._def.key, b.roleKey)
                if not ok then
                    noteMsg = why == "maxMain" and L2.AC_MAX_MAIN or why == "maxSide" and L2.AC_MAX_SIDE or nil
                else
                    noteMsg = nil
                end
                RefreshList()
            end)
            seg.btns[ci] = b
        end
        r.seg = seg
        r:Hide()
        rows[i] = r
        return r
    end

    local lastH = 0
    RefreshList = function(fitting)
        local class = MyClass()
        local list = CLASS_ABILITIES[class] or {}
        local pick, custom = AC.GetPick(class)
        resetBtn:SetShown(custom)
        meta:SetText(L2.AC_COUNT:format(#pick.main, MAX_MAIN))
        if noteMsg or not AC.LivePick(class).any then
            notice:SetText(noteMsg or L2.AC_EMPTY); notice:Show()
        else
            notice:Hide()
        end

        local y = 26
        for i = 1, #list do
            local def = list[i]
            local r = MakePickRow(i)
            r._def = def
            local tex = AbilityIcon(def)
            if tex then r.icon:SetTexture(tex) end
            r.name:SetText(AbilityLabel(def))
            local missing = Unlearned(def)
            if missing then
                r.need:Show()
                r.name:ClearAllPoints()
                r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 2)
                r:SetHeight(42)
            else
                r.need:Hide()
                r.name:ClearAllPoints()
                r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
                r:SetHeight(34)
            end

            local role = RoleOfPick(pick, def.key)
            local nBtns = def.sideOnly and 2 or 3
            local bw = 58
            local btnH = win.BTN_H or 28
            r.seg:SetSize(nBtns * bw, btnH)
            for ci = 1, 3 do
                local b = r.seg.btns[ci]
                local showBtn = ci <= nBtns
                b:SetShown(showBtn)
                if showBtn then
                    b:SetSize(bw, btnH)
                    b:ClearAllPoints()
                    b:SetPoint("LEFT", r.seg, "LEFT", (ci - 1) * bw, 0)
                    local sel = b.roleKey == role
                    local capped = (not sel) and ((b.roleKey == "main" and #pick.main >= MAX_MAIN)
                        or (b.roleKey == "side" and #pick.side >= MAX_SIDE))
                    if UI.PaintChoice then
                        UI.PaintChoice(b, sel)
                    else
                        UI.Paint(b.fill, COLOR.selected, sel and 1 or 0)
                    end
                    b:SetAlpha(capped and 0.45 or 1)
                end
            end
            r.name:SetPoint("RIGHT", r.seg, "LEFT", -8, 0)
            r.need:SetPoint("RIGHT", r.seg, "LEFT", -8, 0)
            r:SetAlpha((AC.IsEnabled(class) and not missing) and 1 or 0.65)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", wrap, "TOPLEFT", 8, -y)
            r:SetPoint("TOPRIGHT", wrap, "TOPRIGHT", -8, -y)
            r:Show()
            y = y + r:GetHeight() + 4
        end
        for i = #list + 1, #rows do rows[i]._def = nil; rows[i]:Hide() end
        y = y + 4
        if y ~= lastH then
            lastH = y
            wrap.dynamicHeight = y
            wrap:SetHeight(y)
            if kit.Relayout and not fitting then kit.Relayout(page) end
        end
    end

    kit.Place(page, wrap, 220)
    page.acRefresh = RefreshList
    pageRefresh = function() if page:IsVisible() then RefreshList() end end
    page.FitContents = function() RefreshList(true) end
    page:HookScript("OnShow", function() noteMsg = nil; RefreshList() end)
    RefreshList(true)
end

S.Page({
    key = "abilityCard",
    group = "all",
    name = L.AC_PAGE,
    sub = L.AC_SUB,
    module = m,
    order = 18,
    icon = 132355,
    build = BuildPicklistPage,
    sample = function(parent)
        local f = CreateFrame("Frame", nil, parent)
        local holder = CreateFrame("Frame", nil, f)
        holder:SetPoint("CENTER", f, "CENTER", 0, 0)
        local sBlock = BuildBlock(holder)
        function f.Refresh()
            local class = MyClass()
            local live = AC.LivePick(class)
            local w, h = LayBlock(sBlock, class, live.any and live or AC.GetPick(class), false)
            f:SetSize(w, h)
            PaintBlock(sBlock, class, ns.Now(), true)
            holder:SetAlpha(AC.Active(class) and 1 or 0.35)
        end
        f.Refresh()
        f.block = sBlock
        return f
    end,
})

-- Exposed for tests to inspect live painted state and verify mid-combat first-enable.
function AC._ResetTileForTest()
    tile, liveBlock, laid, laySig, auraPending, lmUntil, unlockSeals = nil, nil, false, nil, false, nil, nil
    combatPick, combatCustom = nil, nil
    anchor.frame = nil
    InvalidatePickCache()
end
function AC._Block() return liveBlock end

return AC
