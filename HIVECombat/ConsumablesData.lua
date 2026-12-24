-- ConsumablesData.lua: Classic & WoW Forever (1.60.1) consumable catalog for the optional
-- Consumable Bar (Consumables.lua).
--
-- Maps known itemIDs to their tracking kind ("buff", "food", "weapon", "track"), buff spellID(s) or
-- temporary weapon enchant ID(s), concise warning label, default mode ("req" vs "track") and default
-- scope ("default" vs "raid"). Unknown items start safely in "track" mode (no false warnings for
-- instant potions or healthstones) and can learn their buff/weapon enchant OOC on first own use.
-- Registers no events and creates no frames at load time.
local _, ns = ...
if ns.legacyPresent then return end

local D = {}
ns.ConsumablesData = D

-- Classic & WoW Forever (1.60.1.71139) Well Fed / food buff player-aura spell IDs shared strictly across
-- mutually exclusive combat food buffs (never the 10-30 s Food/Drink/Nutritious Food eat-cast spells, and
-- never Fishing/Herbalism/zone-speed Well Fed so non-combat food cannot mask missing raid food).
-- Alcohol (Rumsey/Grog/Kreeg's), Blessed Sunfruit Juice and Dragonbreath Chili stack with Well Fed and are
-- not listed here.
-- Built lazily on first lookup so default-OFF installations skip allocating ~180 KB of catalog tables at login.
local ITEMS, USE_SPELL, FOOD_AMOUNT, FOOD_STAT, FOOD_COMBO, WELL_FED_IDS, WELL_FED_SET

local function EnsureCatalog()
    if ITEMS then return end
    WELL_FED_IDS = {
    -- Classic Well Fed / food buff auras (kept for Classic compatibility)
    19705, 19706, 19708, 19709, 19710, 19711, -- Well Fed (classic tiers)
    22730, -- Increased Intellect (Classic Runn Tum Tuber Surprise)
    24799, -- Well Fed (+20 Str, Classic Smoked Desert Dumplings)
    25661, -- Increased Stamina (Dirge's Kickin' Chimaerok Chops)
    25941, -- Well Fed (Classic Sagefish Delight / Smoked Sagefish)
    18125, -- Blessed Sunfruit (+10 Str, food buff)
    18191, -- Increased Stamina (Classic food / Windblossom Berries)
    18192, -- Increased Agility (Classic Grilled Squid)
    18193, -- Increased Spirit (Classic Hot Smoked Bass)
    18194, -- Mana Regeneration (Classic Nightfin Soup)
    18222, -- Well Fed (Classic Winter Squid)
    24870, -- Well Fed (generic)
    25694, -- Well Fed (+Stam/Spirit)
    -- WoW Forever (1.60.1.71139) Well Fed player-aura spell IDs (triggered by Nutritious Food / Drink)
    1225778, -- Well Fed (+Strength & Stamina, Prowler Steak)
    1225779, -- Well Fed (+Agility & Stamina, Filet o' Flank)
    1225780, -- Well Fed (+Spell Damage, Healing Power & Stamina, Sunrise Omelette)
    1225782, -- Well Fed (+AP, Spell Damage, Healing Power & Stamina, 45m Feast)
    1248406, -- Well Fed (+Stamina: Monster Omelet, Savory Turtle Stew, Clam Linguine, etc.)
    1248420, -- Well Fed (+Agility: Tender Wolf Steak, Flank au Poivre, Swiftstrike Steak, etc.)
    1248421, -- Well Fed (+Intellect: Runn Tum Tuber Surprise, Soaring Pamplona, Bat Hachee, etc.)
    1248422, -- Well Fed (+Strength: Smoked Desert Dumplings, Bear Bruscitti, Steaming Stag Steak, etc.)
    1249519, -- Well Fed (+Attack Power: Cooked Glossy Mightfish, Poached Sunscale Salmon, Mightfish Steak)
    1249520, -- Well Fed (+Spell Damage: Nightfin Soup, Sagefish Delight, Lobster Stew, Baked Salmon, Briny Seafood Stew)
    1249523, -- Well Fed (+Critical Strike: Grilled Squid, Hot Smoked Bass)
    1249926, -- Well Fed (+Spirit: Venomous..Wicked Smoothie)
    1249927, -- Well Fed (+Healing Power: Peace..Sage's Tea)
    1302064, -- Well Fed (+Strength, Forever special)
    1319310, -- Well Fed (+Armor: Plated Armorfish)
}
    WELL_FED_SET = {}
    for i = 1, #WELL_FED_IDS do WELL_FED_SET[WELL_FED_IDS[i]] = true end

-- Item catalog: itemID -> { kind, buff, buffs, enchant, short, mode, scope, dur }
--   kind:  "buff" (player aura), "food" (Well Fed aura set), "weapon" (MH/OH weapon enchant), "track" (on-demand)
--   mode:  default slot mode ("req" = warn when missing/low in scope, "track" = count/timer/CD only)
--   scope: default per-slot scope ("default" = follow global setting, "raid" = raid-only by default e.g. flasks)
--   dur:   nominal duration in seconds (buff, food and track verified against Forever 1.60.1.71542 SpellDuration)
    ITEMS = {
    -- Flasks (default scope "raid" so 5-man runs do not scream for a flask unless overridden)
    [13510]  = { kind = "buff",  buff = 17626,   short = "TITANS",     mode = "req",   scope = "raid",    dur = 7200 },
    [13511]  = { kind = "buff",  buff = 17627,   short = "WISDOM",     mode = "req",   scope = "raid",    dur = 7200 },
    [13512]  = { kind = "buff",  buff = 17628,   short = "SUPREME",    mode = "req",   scope = "raid",    dur = 7200 },
    [13513]  = { kind = "buff",  buff = 17629,   short = "CHROMATIC",  mode = "req",   scope = "raid",    dur = 7200 },
    [13506]  = { kind = "track", buff = 17624,   short = "PETRI",      mode = "track", scope = "default", dur = 60   },
    -- WoW Forever Natural Flasks (1.60.1.71139)
    [274273] = { kind = "buff",  buff = 1293740, short = "ACCURACY",   mode = "req",   scope = "raid",    dur = 7200 }, -- Flask of Natural Accuracy
    [274274] = { kind = "buff",  buff = 1293741, short = "AGGRESSION", mode = "req",   scope = "raid",    dur = 7200 }, -- Flask of Natural Aggression
    [274275] = { kind = "buff",  buff = 1293742, short = "PRECISION",  mode = "req",   scope = "raid",    dur = 7200 }, -- Flask of Natural Precision
    [274276] = { kind = "buff",  buff = 1293743, short = "SWIFTNESS",  mode = "req",   scope = "raid",    dur = 7200 }, -- Flask of Natural Swiftness

    -- Classic Elixirs & long buffs (durations & buffs verified against Forever 1.60.1.71542)
    [13452]  = { kind = "buff", buff = 17538,   short = "MONGOOSE",   mode = "req", scope = "default", dur = 3600 }, -- Elixir of the Mongoose (1h in Forever)
    [9206]   = { kind = "buff", buff = 11405,   short = "GIANTS",     mode = "req", scope = "default", dur = 3600 }, -- Elixir of Greater Strength
    [9187]   = { kind = "buff", buff = 11334,   short = "AGILITY",    mode = "req", scope = "default", dur = 3600 }, -- Elixir of Greater Agility
    [13454]  = { kind = "buff", buff = 17539,   short = "ARCANE",     mode = "req", scope = "default", dur = 3600 }, -- Greater Arcane Elixir
    [9155]   = { kind = "buff", buff = 11390,   short = "ARCANE",     mode = "req", scope = "default", dur = 3600 }, -- Arcane Elixir
    [21546]  = { kind = "buff", buff = 1310077, short = "HOLY PWR",   mode = "req", scope = "default", dur = 3600 }, -- Elixir of Holy Power (Forever rework)
    [6373]   = { kind = "buff", buff = 7844,    short = "FIREPOWER",  mode = "req", scope = "default", dur = 3600 }, -- Elixir of Fire Power
    [9264]   = { kind = "buff", buff = 11474,   short = "SHADOW",     mode = "req", scope = "default", dur = 3600 }, -- Elixir of Shadow Power
    [17708]  = { kind = "buff", buff = 21920,   short = "FROST",      mode = "req", scope = "default", dur = 3600 }, -- Elixir of Frost Power
    [20007]  = { kind = "buff", buff = 24363,   short = "MAGEBLOOD",  mode = "req", scope = "default", dur = 3600 }, -- Mageblood Elixir
    [3825]   = { kind = "buff", buff = 3593,    short = "FORTITUDE",  mode = "req", scope = "default", dur = 3600 }, -- Elixir of Lesser Fortitude
    [13445]  = { kind = "buff", buff = 11348,   short = "DEFENSE",    mode = "req", scope = "default", dur = 3600 }, -- Elixir of Greater Defense
    [13447]  = { kind = "buff", buff = 17535,   short = "SAGES",      mode = "req", scope = "default", dur = 3600 }, -- Elixir of the Sages
    [13453]  = { kind = "buff", buff = 17537,   short = "BRUTE",      mode = "req", scope = "default", dur = 3600 }, -- Elixir of Brute Force
    [9224]   = { kind = "buff", buff = 11406,   short = "DEMONSLAY",  mode = "req", scope = "default", dur = 300  }, -- Potion of Demon Slaying
    [9179]   = { kind = "buff", buff = 11396,   short = "INTELLECT",  mode = "req", scope = "default", dur = 3600 }, -- Elixir of Greater Intellect
    [20004]  = { kind = "buff", buff = 24361,   short = "TROLLBLOOD", mode = "req", scope = "default", dur = 3600 }, -- Major Troll's Blood Elixir
    [9088]   = { kind = "buff", buff = 11371,   short = "ARTHAS",     mode = "req", scope = "default", dur = 3600 }, -- Gift of Arthas

    -- WoW Forever Elixirs (durations verified against 1.60.1.71542)
    [246948] = { kind = "buff", buff = 17038,   short = "FIREWATER",  mode = "req", scope = "default", dur = 1800 }, -- Distilled Firewater
    [247754] = { kind = "buff", buff = 1245244, short = "ARCANE",     mode = "req", scope = "default", dur = 3600 }, -- Minor Arcane Elixir
    [247755] = { kind = "buff", buff = 1245249, short = "FORCE",      mode = "req", scope = "default", dur = 3600 }, -- Elixir of Minor Force
    [250328] = { kind = "buff", buff = 1250918, short = "CUNNING",    mode = "req", scope = "default", dur = 3600 }, -- Elixir of Cunning
    [250329] = { kind = "buff", buff = 1250920, short = "PHALANX",    mode = "req", scope = "default", dur = 3600 }, -- Elixir of the Phalanx
    [250330] = { kind = "buff", buff = 1250922, short = "CLERICS",    mode = "req", scope = "default", dur = 3600 }, -- Minor Cleric's Elixir
    [250331] = { kind = "buff", buff = 1250924, short = "CLERICS",    mode = "req", scope = "default", dur = 3600 }, -- Lesser Cleric's Elixir
    [250332] = { kind = "buff", buff = 1250925, short = "CLERICS",    mode = "req", scope = "default", dur = 3600 }, -- Cleric's Elixir
    [250333] = { kind = "buff", buff = 1250926, short = "CLERICS",    mode = "req", scope = "default", dur = 3600 }, -- Greater Cleric's Elixir
    [250334] = { kind = "buff", buff = 1250928, short = "FORTITUDE",  mode = "req", scope = "default", dur = 3600 }, -- Elixir of Fortitude
    [250335] = { kind = "buff", buff = 1250931, short = "FORTITUDE",  mode = "req", scope = "default", dur = 3600 }, -- Elixir of Greater Fortitude
    [250336] = { kind = "buff", buff = 1250932, short = "WICKED REG", mode = "req", scope = "default", dur = 3600 }, -- Elixir of Wicked Regeneration
    [250337] = { kind = "buff", buff = 1250940, short = "OWL",        mode = "req", scope = "default", dur = 3600 }, -- Elixir of the Owl
    [250338] = { kind = "buff", buff = 1250941, short = "SAGES",      mode = "req", scope = "default", dur = 3600 }, -- Elixir of Sages
    [250339] = { kind = "buff", buff = 1250942, short = "MAGEBLOOD",  mode = "req", scope = "default", dur = 3600 }, -- Minor Mageblood Elixir
    [250340] = { kind = "buff", buff = 1250944, short = "MAGEBLOOD",  mode = "req", scope = "default", dur = 3600 }, -- Lesser Mageblood Elixir
    [250341] = { kind = "buff", buff = 1250948, short = "MAGEBLOOD",  mode = "req", scope = "default", dur = 3600 }, -- Greater Mageblood Elixir
    [250342] = { kind = "buff", buff = 1250971, short = "ARCANE",     mode = "req", scope = "default", dur = 3600 }, -- Lesser Arcane Elixir
    [250343] = { kind = "buff", buff = 1250972, short = "NATURE",     mode = "req", scope = "default", dur = 3600 }, -- Elixir of Nature Power
    [250344] = { kind = "buff", buff = 1250974, short = "SPIRIT",     mode = "req", scope = "default", dur = 3600 }, -- Elixir of Minor Spirit
    [250345] = { kind = "buff", buff = 1250976, short = "SPIRIT",     mode = "req", scope = "default", dur = 3600 }, -- Elixir of Lesser Spirit
    [250346] = { kind = "buff", buff = 1250978, short = "SPIRIT",     mode = "req", scope = "default", dur = 3600 }, -- Elixir of Spirit
    [250347] = { kind = "buff", buff = 1250979, short = "SPIRIT",     mode = "req", scope = "default", dur = 3600 }, -- Elixir of Greater Spirit
    [250348] = { kind = "buff", buff = 1250981, short = "WHALE",      mode = "req", scope = "default", dur = 3600 }, -- Elixir of the Whale
    [250349] = { kind = "buff", buff = 1250984, short = "STRENGTH",   mode = "req", scope = "default", dur = 3600 }, -- Elixir of Strength
    [250350] = { kind = "buff", buff = 1250985, short = "FEROCITY",   mode = "req", scope = "default", dur = 3600 }, -- Elixir of Ferocity
    [250351] = { kind = "buff", buff = 1250986, short = "GRIZZLY",    mode = "req", scope = "default", dur = 3600 }, -- Elixir of the Grizzly
    [250353] = { kind = "buff", buff = 1250988, short = "INTELLECT",  mode = "req", scope = "default", dur = 3600 }, -- Elixir of Lesser Intellect
    [250354] = { kind = "buff", buff = 1250989, short = "INTELLECT",  mode = "req", scope = "default", dur = 3600 }, -- Elixir of Intellect

    -- Familiar scroll (verified 1.60.1.71542): 1 h, +12 Intellect, its own aura beside elixirs.
    [277493] = { kind = "buff", buff = 1302303, short = "FAMILIAR",   mode = "req", scope = "default", dur = 3600 }, -- Scroll of Cat Familiar

    -- Juju, Firewater, Zanza, Blasted Lands, Alcohol, Juice & Chili (all stack with Well Fed -> kind = "buff")
    [12451]  = { kind = "buff",  buff = 16323, short = "JUJU PWR",   mode = "req",   scope = "default", dur = 1800 },
    [12460]  = { kind = "buff",  buff = 16329, short = "JUJU MGT",   mode = "req",   scope = "default", dur = 600  },
    [12450]  = { kind = "track", buff = 16322, short = "FLURRY",     mode = "track", scope = "default", dur = 20   },
    [12820]  = { kind = "buff",  buff = 17038, short = "FIREWATER",  mode = "req",   scope = "default", dur = 1800 },
    [20079]  = { kind = "buff",  buff = 24382, short = "ZANZA",      mode = "req",   scope = "raid",    dur = 7200 },
    [20081]  = { kind = "buff",  buff = 24383, short = "ZANZA",      mode = "req",   scope = "raid",    dur = 7200 },
    [20080]  = { kind = "buff",  buff = 24417, short = "ZANZA",      mode = "req",   scope = "raid",    dur = 7200 },
    [8410]   = { kind = "buff",  buff = 10667, short = "R.O.I.D.S",  mode = "req",   scope = "raid",    dur = 3600 },
    [8412]   = { kind = "buff",  buff = 10669, short = "SCORPOK",    mode = "req",   scope = "raid",    dur = 3600 },
    [8411]   = { kind = "buff",  buff = 10668, short = "LUNG JUICE", mode = "req",   scope = "raid",    dur = 3600 },
    [8423]   = { kind = "buff",  buff = 10692, short = "CEREBRAL",   mode = "req",   scope = "raid",    dur = 3600 },
    [8424]   = { kind = "buff",  buff = 10693, short = "GIZZARD",    mode = "req",   scope = "raid",    dur = 3600 },
    [21151]  = { kind = "buff",  buff = 25804, short = "RUMSEY",     mode = "req",   scope = "default", dur = 900  },
    [20709]  = { kind = "buff",  buff = 25037, short = "RUMSEY",     mode = "req",   scope = "default", dur = 900  }, -- Rumsey Rum Light
    [21114]  = { kind = "buff",  buff = 25722, short = "RUMSEY",     mode = "req",   scope = "default", dur = 900  }, -- Rumsey Rum Dark
    [287972] = { kind = "buff",  buff = 25722, short = "RUMSEY",     mode = "req",   scope = "default", dur = 900  }, -- Rumsey Rum Dark (Forever)
    [18269]  = { kind = "buff",  buff = 22789, short = "GROG",       mode = "req",   scope = "default", dur = 900  },
    [18284]  = { kind = "buff",  buff = 22790, short = "KREEGS",     mode = "req",   scope = "default", dur = 900  },
    [13813]  = { kind = "buff",  buff = 18141, short = "SUNFRUIT",   mode = "req",   scope = "default", dur = 600  }, -- Blessed Sunfruit Juice
    [12217]  = { kind = "buff",  buff = 15852, short = "CHILI",      mode = "req",   scope = "default", dur = 600  }, -- Dragonbreath Chili
    [5206]   = { kind = "buff",  buff = 5665,  short = "BOGLING",    mode = "req",   scope = "default", dur = 600  }, -- Bogling Root (+1 physical dmg, 10m; counts with elixirs)

    -- Protection & resistance potions (trackable buffs, on-demand default so they do not nag on trash; verified 1.60.1.71346)
    [13457]  = { kind = "buff", buff = 17543, short = "FIRE PROT",   mode = "track", scope = "raid", dur = 120 },
    [13456]  = { kind = "buff", buff = 17544, short = "FROST PROT",  mode = "track", scope = "raid", dur = 120 },
    [13458]  = { kind = "buff", buff = 17546, short = "NATURE PROT", mode = "track", scope = "raid", dur = 120 },
    [13459]  = { kind = "buff", buff = 17548, short = "SHADOW PROT", mode = "track", scope = "raid", dur = 120 },
    [13460]  = { kind = "buff", buff = 17545, short = "HOLY PROT",   mode = "track", scope = "raid", dur = 120 },
    [13461]  = { kind = "buff", buff = 17549, short = "ARCANE PROT", mode = "track", scope = "raid", dur = 120 },
    [9036]   = { kind = "buff", buff = 11364, short = "MAGIC RES",   mode = "track", scope = "raid", dur = 180 }, -- Magic Resistance Potion

    -- Raid & Dungeon Foods, Teas & Smoothies (mutually exclusive Well Fed player-aura family in Forever 1.60.1.71139)
    [20452]  = { kind = "food", buff = 1248422, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Smoked Desert Dumplings (+Str)
    [13810]  = { kind = "food", buff = 18125,   short = "FOOD", mode = "req", scope = "default", dur = 600 }, -- Blessed Sunfruit (+Str)
    [13928]  = { kind = "food", buff = 1249523, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Grilled Squid (+Crit%)
    [13931]  = { kind = "food", buff = 1249520, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Nightfin Soup (+Spell Dmg)
    [18254]  = { kind = "food", buff = 1248421, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Runn Tum Tuber Surprise (+Int)
    [21023]  = { kind = "food", buff = 25661,   short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Dirge's Kickin' Chimaerok Chops (+Stam)
    [18045]  = { kind = "food", buff = 1248420, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Tender Wolf Steak (+Agi)
    [21217]  = { kind = "food", buff = 1249520, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Sagefish Delight (+Spell Dmg)
    [21072]  = { kind = "food", buff = 1249520, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Smoked Sagefish (+Spell Dmg)
    [12218]  = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Monster Omelet (+Stam)
    [13927]  = { kind = "food", buff = 1249519, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Cooked Glossy Mightfish (+AP)
    [13929]  = { kind = "food", buff = 1249523, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Hot Smoked Bass (+Crit%)
    [13932]  = { kind = "food", buff = 1249519, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Poached Sunscale Salmon (+AP)
    [13933]  = { kind = "food", buff = 1249520, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Lobster Stew (+Spell Dmg)
    [13934]  = { kind = "food", buff = 1249519, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Mightfish Steak (+AP)
    [13935]  = { kind = "food", buff = 1249520, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Baked Salmon (+Spell Dmg)
    [16766]  = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Undermine Clam Chowder (+Stam)
    [16971]  = { kind = "food", buff = 19710,   short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Clamlette Surprise (+Stam/Spi)
    [17222]  = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Spider Sausage (+Stam)
    [13851]  = { kind = "food", buff = 1248420, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Hot Wolf Ribs (+Agi)
    [20074]  = { kind = "food", buff = 1248420, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Heavy Crocolisk Stew (+Agi)
    [238637] = { kind = "food", buff = 1225778, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Prowler Steak (+Str/Stam)
    [238638] = { kind = "food", buff = 1225779, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Filet o' Flank (+Agi/Stam)
    [238639] = { kind = "food", buff = 1225780, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Sunrise Omelette (+SP/Heal/Stam)
    -- WoW Forever Teas & Smoothies (Nutritious Drink -> Well Fed 1249927 Healing / 1249926 Spirit)
    [249865] = { kind = "food", buff = 1249927, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Peace Tea
    [249866] = { kind = "food", buff = 1249927, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Royal Tea
    [249867] = { kind = "food", buff = 1249927, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Root Tea
    [249868] = { kind = "food", buff = 1249927, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Triage Tea
    [249869] = { kind = "food", buff = 1249927, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Sunny Tea
    [249870] = { kind = "food", buff = 1249927, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Sage's Tea
    [249871] = { kind = "food", buff = 1249926, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Venomous Smoothie
    [249872] = { kind = "food", buff = 1249926, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Slimy Smoothie
    [249873] = { kind = "food", buff = 1249926, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Mrrggl Smrrthle
    [249874] = { kind = "food", buff = 1249926, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Calcified Smoothie
    [249875] = { kind = "food", buff = 1249926, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Spicy Smoothie
    [249876] = { kind = "food", buff = 1249926, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Wicked Smoothie
    -- WoW Forever Cooking (1.60.1.71139)
    [250065] = { kind = "food", buff = 1248422, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Savory Stag Sliders (+Str)
    [250066] = { kind = "food", buff = 1248421, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Soaring Pamplona (+Int)
    [250067] = { kind = "food", buff = 1248421, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Bat Hachee (+Int)
    [250068] = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Savory Turtle Stew (+Stam)
    [250069] = { kind = "food", buff = 1248420, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Flank au Poivre (+Agi)
    [250070] = { kind = "food", buff = 1248422, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Bear Bruscitti (+Str)
    [250071] = { kind = "food", buff = 1248422, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Steaming Stag Steak (+Str)
    [250072] = { kind = "food", buff = 1248420, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Swiftstrike Steak (+Agi)
    [250073] = { kind = "food", buff = 1248421, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Raging Raptor Ribs (+Int)
    [250074] = { kind = "food", buff = 1248422, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Bear Brisket (+Str)
    [250075] = { kind = "food", buff = 1248421, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Prehistoric Pulled Raptor (+Int)
    [250076] = { kind = "food", buff = 1248421, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Raptor Rouladen (+Int)
    [250077] = { kind = "food", buff = 1248421, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Twice-Spiced Raptor Slice (+Int)
    [250078] = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Giant Scrambled Eggs (+Stam)
    [250079] = { kind = "food", buff = 1248421, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Tasty Raptor Bites (+Int)
    [250080] = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Breakfast Omelette (+Stam)
    [250081] = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Clam Linguine (+Stam)
    [263509] = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Skywall Souffle (+Stam)
    [263512] = { kind = "food", buff = 1248421, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Pincer Bites (+Int)
    [274971] = { kind = "food", buff = 1249520, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Briny Seafood Stew (+Spell Dmg)
    [274976] = { kind = "food", buff = 1248422, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Plain Ol' Paletusk (+Str)
    [286152] = { kind = "food", buff = 1319310, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Plated Armorfish (+Armor)
    [287973] = { kind = "food", buff = 1248420, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Tender Wolf Steak (Forever, +Agi)
    [287974] = { kind = "food", buff = 1249523, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Grilled Squid (Forever, +Crit%)
    -- Leveling, Fish & Classic Well Fed Foods (verified 1.60.1.71542)
    [724]    = { kind = "food", buff = 1248422, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Goretusk Liver Pie (+Str)
    [787]    = { kind = "food", buff = 1249519, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Slitherskin Mackerel (+AP)
    [1017]   = { kind = "food", buff = 1248420, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Seasoned Wolf Kabob (+Agi)
    [1082]   = { kind = "food", buff = 1248421, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Redridge Goulash (+Int)
    [2680]   = { kind = "food", buff = 1248420, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Spiced Wolf Meat (+Agi)
    [2681]   = { kind = "food", buff = 1248422, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Roasted Boar Meat (+Str)
    [2682]   = { kind = "food", buff = 1248421, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Cooked Crab Claw (+Int)
    [2683]   = { kind = "food", buff = 1248421, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Crab Cake (+Int)
    [2684]   = { kind = "food", buff = 1248420, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Coyote Steak (+Agi)
    [2685]   = { kind = "food", buff = 1248422, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Succulent Pork Ribs (+Str)
    [2687]   = { kind = "food", buff = 1248422, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Dry Pork Ribs (+Str)
    [2888]   = { kind = "food", buff = 1248422, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Beer Basted Boar Ribs (+Str)
    [3220]   = { kind = "food", buff = 1248422, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Blood Sausage (+Str)
    [3662]   = { kind = "food", buff = 1248420, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Crocolisk Steak (+Agi)
    [3663]   = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Murloc Fin Soup (+Stam)
    [3664]   = { kind = "food", buff = 1248420, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Crocolisk Gumbo (+Agi)
    [3665]   = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Curiously Tasty Omelet (+Stam)
    [3666]   = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Gooey Spider Cake (+Stam)
    [3726]   = { kind = "food", buff = 1248422, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Big Bear Steak (+Str)
    [3727]   = { kind = "food", buff = 1248420, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Hot Lion Chops (+Agi)
    [3728]   = { kind = "food", buff = 1248420, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Tasty Lion Steak (+Agi)
    [3729]   = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Soothing Turtle Bisque (+Stam)
    [4457]   = { kind = "food", buff = 1248421, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Barbecued Buzzard Wing (+Int)
    [4592]   = { kind = "food", buff = 1249519, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Longjaw Mud Snapper (+AP)
    [5095]   = { kind = "food", buff = 1249520, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Rainbow Fin Albacore (+Spell Dmg)
    [5472]   = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Kaldorei Spider Kabob (+Stam)
    [5474]   = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Roasted Kodo Meat (+Stam)
    [5477]   = { kind = "food", buff = 1248421, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Strider Stew (+Int)
    [5479]   = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Crispy Lizard Tail (+Stam)
    [5480]   = { kind = "food", buff = 1248422, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Lean Venison (+Str)
    [5525]   = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Boiled Clams (+Stam)
    [5526]   = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Clam Chowder (+Stam)
    [5527]   = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Goblin Deviled Clams (+Stam)
    [6038]   = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Giant Clam Scorcho (+Stam)
    [6290]   = { kind = "food", buff = 1249519, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Brilliant Smallfish (+AP)
    [6887]   = { kind = "food", buff = 1249520, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Spotted Yellowtail (+Spell Dmg)
    [6888]   = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Herb Baked Egg (+Stam)
    [6890]   = { kind = "food", buff = 1248422, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Smoked Bear Meat (+Str)
    [7806]   = { kind = "food", buff = 19705,   short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Lollipop (+Stam/Spi)
    [7807]   = { kind = "food", buff = 19705,   short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Candy Bar (+Stam/Spi)
    [7808]   = { kind = "food", buff = 19705,   short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Chocolate Square (+Stam/Spi)
    [8364]   = { kind = "food", buff = 1249519, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Mithril Head Trout (+AP)
    [11584]  = { kind = "food", buff = 19705,   short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Cactus Apple Surprise (+Stam/Spi)
    [11950]  = { kind = "food", buff = 18191,   short = "FOOD", mode = "req", scope = "default", dur = 600 }, -- Windblossom Berries (+Stam)
    [12209]  = { kind = "food", buff = 1248420, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Lean Wolf Steak (+Agi)
    [12210]  = { kind = "food", buff = 1248421, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Roast Raptor (+Int)
    [12212]  = { kind = "food", buff = 1248420, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Jungle Stew (+Agi)
    [12213]  = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Carrion Surprise (+Stam)
    [12214]  = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Mystery Stew (+Stam)
    [12215]  = { kind = "food", buff = 1248406, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Heavy Kodo Stew (+Stam)
    [12216]  = { kind = "food", buff = 1248421, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Spiced Chili Crab (+Int)
    [12224]  = { kind = "food", buff = 1248421, short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Crispy Bat Wing (+Int)
    [17197]  = { kind = "food", buff = 19705,   short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Gingerbread Cookie (+Stam/Spi)
    [17198]  = { kind = "food", buff = 19705,   short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Egg Nog (+Stam/Spi)
    [206177] = { kind = "food", buff = 19705,   short = "FOOD", mode = "req", scope = "default", dur = 900 }, -- Pine Nut Butter (+Stam/Spi)

    -- Weapon oils, sharpening stones, weightstones, Warlock stones & Mage Scrolls of Imbue
    -- On Forever, Mage Imbue scrolls and Rogue poisons (plus Shaman class imbues) are Enum.ItemEnchantType.Imbue,
    -- while Weapon Oils (incl. Shadow/Frost Oil), Sharpening/Weightstones and Warlock stones are Enum.ItemEnchantType.Temporary.
    [3824]   = { kind = "weapon", enchant = 25,   short = "OIL",   mode = "req", scope = "default", dur = 1800 },
    [3829]   = { kind = "weapon", enchant = 26,   short = "OIL",   mode = "req", scope = "default", dur = 1800 },
    [20744]  = { kind = "weapon", enchant = 2623, short = "OIL",   mode = "req", scope = "default", dur = 1800 },
    [20745]  = { kind = "weapon", enchant = 2624, short = "OIL",   mode = "req", scope = "default", dur = 1800 },
    [20746]  = { kind = "weapon", enchant = 2626, short = "OIL",   mode = "req", scope = "default", dur = 1800 },
    [20747]  = { kind = "weapon", enchant = 2625, short = "OIL",   mode = "req", scope = "default", dur = 1800 },
    [20748]  = { kind = "weapon", enchant = 2629, short = "OIL",   mode = "req", scope = "default", dur = 1800 },
    [20749]  = { kind = "weapon", enchant = 2628, short = "OIL",   mode = "req", scope = "default", dur = 1800 },
    [20750]  = { kind = "weapon", enchant = 2627, short = "OIL",   mode = "req", scope = "default", dur = 1800 },
    [23123]  = { kind = "weapon", enchant = 2685, short = "OIL",   mode = "req", scope = "default", dur = 3600 },
    [287979] = { kind = "weapon", enchant = 2626, short = "OIL",   mode = "req", scope = "default", dur = 1800 },
    [2862]   = { kind = "weapon", enchant = 40,   short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [2863]   = { kind = "weapon", enchant = 13,   short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [2871]   = { kind = "weapon", enchant = 14,   short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [7964]   = { kind = "weapon", enchant = 483,  short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [12404]  = { kind = "weapon", enchant = 1643, short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [18262]  = { kind = "weapon", enchant = 2506, short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [23122]  = { kind = "weapon", enchant = 2684, short = "STONE", mode = "req", scope = "default", dur = 3600 },
    [211845] = { kind = "weapon", enchant = 7098, short = "STONE", mode = "req", scope = "default", dur = 1800 }, -- Blackfathom Sharpening Stone
    [287978] = { kind = "weapon", enchant = 40,   short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [287980] = { kind = "weapon", enchant = 2506, short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [3239]   = { kind = "weapon", enchant = 19,   short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [3240]   = { kind = "weapon", enchant = 20,   short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [3241]   = { kind = "weapon", enchant = 21,   short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [7965]   = { kind = "weapon", enchant = 484,  short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [12643]  = { kind = "weapon", enchant = 1703, short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [1254]   = { kind = "weapon", enchant = 1803, short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [13699]  = { kind = "weapon", enchant = 1823, short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [13700]  = { kind = "weapon", enchant = 1824, short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [13701]  = { kind = "weapon", enchant = 1825, short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [5522]   = { kind = "weapon", enchant = 8059, short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [13602]  = { kind = "weapon", enchant = 8060, short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [13603]  = { kind = "weapon", enchant = 8061, short = "STONE", mode = "req", scope = "default", dur = 1800 },
    [275067] = { kind = "weapon", enchant = 8698, enchantType = "imbue", short = "IMBUE", mode = "req", scope = "default", dur = 1800 },
    [274947] = { kind = "weapon", enchant = 8700, enchantType = "imbue", short = "IMBUE", mode = "req", scope = "default", dur = 1800 },
    [277503] = { kind = "weapon", enchant = 8700, enchantType = "imbue", short = "IMBUE", mode = "req", scope = "default", dur = 1800 },
    [277487] = { kind = "weapon", enchant = 8706, enchantType = "imbue", short = "IMBUE", mode = "req", scope = "default", dur = 1800 },
    [277489] = { kind = "weapon", enchant = 8707, enchantType = "imbue", short = "IMBUE", mode = "req", scope = "default", dur = 1800 },
    [277486] = { kind = "weapon", enchant = 8708, enchantType = "imbue", short = "IMBUE", mode = "req", scope = "default", dur = 1800 },
    [277485] = { kind = "weapon", enchant = 8709, enchantType = "imbue", short = "IMBUE", mode = "req", scope = "default", dur = 1800 },
    [277488] = { kind = "weapon", enchant = 8710, enchantType = "imbue", short = "IMBUE", mode = "req", scope = "default", dur = 1800 },
    [277494] = { kind = "weapon", enchant = 8711, enchantType = "imbue", short = "IMBUE", mode = "req", scope = "default", dur = 1800 },
    [277495] = { kind = "weapon", enchant = 8712, enchantType = "imbue", short = "IMBUE", mode = "req", scope = "default", dur = 1800 },
    [277497] = { kind = "weapon", enchant = 8713, enchantType = "imbue", short = "IMBUE", mode = "req", scope = "default", dur = 1800 },
    [277496] = { kind = "weapon", enchant = 8714, enchantType = "imbue", short = "IMBUE", mode = "req", scope = "default", dur = 1800 },
    [277498] = { kind = "weapon", enchant = 8715, enchantType = "imbue", short = "IMBUE", mode = "req", scope = "default", dur = 1800 },
    [277500] = { kind = "weapon", enchant = 8716, enchantType = "imbue", short = "IMBUE", mode = "req", scope = "default", dur = 1800 },
    [277501] = { kind = "weapon", enchant = 8717, enchantType = "imbue", short = "IMBUE", mode = "req", scope = "default", dur = 1800 },
    [277502] = { kind = "weapon", enchant = 8718, enchantType = "imbue", short = "IMBUE", mode = "req", scope = "default", dur = 1800 },

    -- Rogue poisons (Enum.ItemEnchantType.Imbue — Classic leveling + 60 + Forever ranks)
    [8928]   = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [8927]   = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [8926]   = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [6950]   = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [6949]   = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [6947]   = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [20844]  = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [8985]   = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [8984]   = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [2893]   = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [2892]   = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [234444] = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [226374] = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [217345] = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [217346] = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [217347] = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [10922]  = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [10921]  = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [10920]  = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [10918]  = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [3776]   = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [3775]   = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [9186]   = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [6951]   = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },
    [5237]   = { kind = "weapon", enchantType = "imbue", short = "POISON", mode = "req", scope = "default", dur = 1800 },

    -- On-demand combat potions, healing/mana potions, healthstones, tea, runes, gems, explosives & bandages
    -- WoW Forever Combat Potions & On-Demand Potions (1.60.1.71139; aligned with EndgameProcs.POTION_IDS)
    [250932] = { kind = "track", buff = 1251919, short = "SPELLBLAST", mode = "track", scope = "default", dur = 30  }, -- Minor Spellblasting Potion
    [250933] = { kind = "track", buff = 1251922, short = "SPELLBLAST", mode = "track", scope = "default", dur = 30  }, -- Lesser Spellblasting Potion
    [250934] = { kind = "track", buff = 1251923, short = "SPELLBLAST", mode = "track", scope = "default", dur = 30  }, -- Spellblasting Potion
    [250935] = { kind = "track", buff = 1251924, short = "SPELLBLAST", mode = "track", scope = "default", dur = 30  }, -- Greater Spellblasting Potion
    [250936] = { kind = "track", buff = 1251931, short = "SPELLBLAST", mode = "track", scope = "default", dur = 30  }, -- Superior Spellblasting Potion
    [250937] = { kind = "track", buff = 1251932, short = "SPELLBLAST", mode = "track", scope = "default", dur = 30  }, -- Major Spellblasting Potion
    [250938] = { kind = "track", buff = 1251933, short = "FRENZY",     mode = "track", scope = "default", dur = 30  }, -- Minor Frenzy Potion
    [250939] = { kind = "track", buff = 1251935, short = "FRENZY",     mode = "track", scope = "default", dur = 30  }, -- Lesser Frenzy Potion
    [250940] = { kind = "track", buff = 1251936, short = "FRENZY",     mode = "track", scope = "default", dur = 30  }, -- Frenzy Potion
    [250941] = { kind = "track", buff = 1251937, short = "FRENZY",     mode = "track", scope = "default", dur = 30  }, -- Greater Frenzy Potion
    [250942] = { kind = "track", buff = 1251938, short = "FRENZY",     mode = "track", scope = "default", dur = 30  }, -- Superior Frenzy Potion
    [250943] = { kind = "track", buff = 1251940, short = "FRENZY",     mode = "track", scope = "default", dur = 30  }, -- Major Frenzy Potion
    [250944] = { kind = "track", buff = 1251942, short = "MENDERS",    mode = "track", scope = "default", dur = 30  }, -- Minor Mender's Potion
    [250945] = { kind = "track", buff = 1251944, short = "MENDERS",    mode = "track", scope = "default", dur = 30  }, -- Lesser Mender's Potion
    [250946] = { kind = "track", buff = 1251945, short = "MENDERS",    mode = "track", scope = "default", dur = 30  }, -- Mender's Potion
    [250947] = { kind = "track", buff = 1251946, short = "MENDERS",    mode = "track", scope = "default", dur = 30  }, -- Greater Mender's Potion
    [250948] = { kind = "track", buff = 1251947, short = "MENDERS",    mode = "track", scope = "default", dur = 30  }, -- Superior Mender's Potion
    [250949] = { kind = "track", buff = 1251948, short = "MENDERS",    mode = "track", scope = "default", dur = 30  }, -- Major Mender's Potion
    [250950] = { kind = "track", buff = 1251986, short = "VENOM BLD",  mode = "track", scope = "default", dur = 20  }, -- Potion of Venomous Blood
    [250951] = { kind = "track",                 short = "SMOG",       mode = "track", scope = "default"           }, -- Caustic Smog Potion (ground cloud, no player buff)
    [250953] = { kind = "track",                 short = "DRAGONFIRE", mode = "track", scope = "default"           }, -- Dragonfire Potion (enemy cone DoT, no player buff)
    [250954] = { kind = "track", buff = 1252558, short = "ELEM PURGE", mode = "track", scope = "default", dur = 300 }, -- Potion of Elemental Purging
    [250955] = { kind = "track", buff = 1252559, short = "BEAST SLAY", mode = "track", scope = "default", dur = 300 }, -- Potion of Beast Slaying
    [255663] = { kind = "track",                 short = "WINDSTONE",  mode = "track", scope = "default"           }, -- Windstone (Skywall HP/MP restore)
    [274935] = { kind = "track",                 short = "TONIC",      mode = "track", scope = "default"           }, -- Tessa's Tonic (HP/MP restore)
    [282011] = { kind = "track",                 short = "HP POT",     mode = "track", scope = "default"           }, -- Restored Healing Potion
    [282013] = { kind = "track",                 short = "MP POT",     mode = "track", scope = "default"           }, -- Restored Mana Potion

    -- Classic on-demand combat potions, healing/mana potions, healthstones, tea, runes, gems, explosives & bandages
    [13442]  = { kind = "track", buff = 17528, short = "RAGE",     mode = "track", scope = "default", dur = 20  },
    [5634]  = { kind = "track", buff = 6615,  short = "FAP",      mode = "track", scope = "default", dur = 30  },
    [20008] = { kind = "track", buff = 24364, short = "LAP",      mode = "track", scope = "default", dur = 5   },
    [3387]  = { kind = "track", buff = 3169,  short = "LIP",      mode = "track", scope = "default", dur = 6   },
    [9030]  = { kind = "track", buff = 11359, short = "RESTORE",  mode = "track", scope = "default", dur = 30  },
    [2459]  = { kind = "track", buff = 2379,  short = "SWIFT",    mode = "track", scope = "default", dur = 15  },
    [13455] = { kind = "track", buff = 17540, short = "STONE",    mode = "track", scope = "default", dur = 120 },
    [4623]  = { kind = "track", buff = 4941,  short = "STONE",    mode = "track", scope = "default", dur = 90  },
    [8956]  = { kind = "track", buff = 11350, short = "IMMOLATION", mode = "track", scope = "default", dur = 15 }, -- Oil of Immolation (50 Fire AoE every 3s for 15s)
    [118]   = { kind = "track",               short = "HP POT",   mode = "track", scope = "default" },
    [858]   = { kind = "track",               short = "HP POT",   mode = "track", scope = "default" },
    [929]   = { kind = "track",               short = "HP POT",   mode = "track", scope = "default" },
    [1710]  = { kind = "track",               short = "HP POT",   mode = "track", scope = "default" },
    [3928]  = { kind = "track",               short = "HP POT",   mode = "track", scope = "default" },
    [13446] = { kind = "track",               short = "HP POT",   mode = "track", scope = "default" },
    [18839] = { kind = "track",               short = "HP POT",   mode = "track", scope = "default" },
    [2455]  = { kind = "track",               short = "MP POT",   mode = "track", scope = "default" },
    [3385]  = { kind = "track",               short = "MP POT",   mode = "track", scope = "default" },
    [3827]  = { kind = "track",               short = "MP POT",   mode = "track", scope = "default" },
    [6149]  = { kind = "track",               short = "MP POT",   mode = "track", scope = "default" },
    [13443] = { kind = "track",               short = "MP POT",   mode = "track", scope = "default" }, -- Superior Mana Potion
    [13444] = { kind = "track",               short = "MP POT",   mode = "track", scope = "default" }, -- Major Mana Potion
    [18841] = { kind = "track",               short = "MP POT",   mode = "track", scope = "default" },
    [18253] = { kind = "track",               short = "REJUV",    mode = "track", scope = "default" },
    [7676]  = { kind = "track",               short = "TEA",      mode = "track", scope = "default" }, -- Thistle Tea
    [5512]  = { kind = "track",               short = "HSTONE",   mode = "track", scope = "default" }, -- Healthstones (Minor..Major + talent ranks)
    [19004] = { kind = "track",               short = "HSTONE",   mode = "track", scope = "default" },
    [19005] = { kind = "track",               short = "HSTONE",   mode = "track", scope = "default" },
    [5511]  = { kind = "track",               short = "HSTONE",   mode = "track", scope = "default" },
    [19006] = { kind = "track",               short = "HSTONE",   mode = "track", scope = "default" },
    [19007] = { kind = "track",               short = "HSTONE",   mode = "track", scope = "default" },
    [5509]  = { kind = "track",               short = "HSTONE",   mode = "track", scope = "default" },
    [19008] = { kind = "track",               short = "HSTONE",   mode = "track", scope = "default" },
    [19009] = { kind = "track",               short = "HSTONE",   mode = "track", scope = "default" },
    [5510]  = { kind = "track",               short = "HSTONE",   mode = "track", scope = "default" },
    [19010] = { kind = "track",               short = "HSTONE",   mode = "track", scope = "default" },
    [19011] = { kind = "track",               short = "HSTONE",   mode = "track", scope = "default" },
    [9421]  = { kind = "track",               short = "HSTONE",   mode = "track", scope = "default" },
    [19012] = { kind = "track",               short = "HSTONE",   mode = "track", scope = "default" },
    [19013] = { kind = "track",               short = "HSTONE",   mode = "track", scope = "default" },
    [20520] = { kind = "track",               short = "RUNE",     mode = "track", scope = "default" },
    [12662] = { kind = "track",               short = "RUNE",     mode = "track", scope = "default" },
    [11951] = { kind = "track",               short = "TUBER",    mode = "track", scope = "default" },
    [11952] = { kind = "track",               short = "BREATH",   mode = "track", scope = "default" },
    [10646] = { kind = "track",               short = "SAPPER",   mode = "track", scope = "default" },
    [18641] = { kind = "track",               short = "DYNAMITE", mode = "track", scope = "default" },
    [15993] = { kind = "track",               short = "GRENADE",  mode = "track", scope = "default" },
    [14530] = { kind = "track",               short = "BANDAGE",  mode = "track", scope = "default" },
    [8008]  = { kind = "track",               short = "GEM",      mode = "track", scope = "default" },
    [8007]  = { kind = "track",               short = "GEM",      mode = "track", scope = "default" },
    [5513]  = { kind = "track",               short = "GEM",      mode = "track", scope = "default" },
    [5514]  = { kind = "track",               short = "GEM",      mode = "track", scope = "default" },
}

-- Forever 1.60.1.71427, ItemXItemEffect -> ItemEffect (TriggerType 0).
-- All 292 entries have one use spell. Only store differences from the buff ID.
-- In particular, food uses its own cast (not the shared Well Fed aura), and
-- a temporary enchant ID is never a spell ID. This is display data only.
    USE_SPELL = {
    [13813] = 18140, [20452] = 1248401, [13810] = 18124, [13928] = 1249522, [13931] = 1249513, [18254] = 1248396,
    [21023] = 25660, [18045] = 1248395, [21217] = 1249507, [21072] = 1249504, [12218] = 1248394, [13927] = 1249512,
    [13929] = 1249522, [13932] = 1249515, [13933] = 1249516, [13934] = 1249515, [13935] = 1249516, [16766] = 1248394,
    [16971] = 10256, [17222] = 1248394, [13851] = 1248391, [20074] = 1248391, [238637] = 1225769, [238638] = 1225771,
    [238639] = 1225772, [249865] = 1249920, [249866] = 1249921, [249867] = 1249922, [249868] = 1249923, [249869] = 1249924,
    [249870] = 1249925, [249871] = 1249914, [249872] = 1249915, [249873] = 1249916, [249874] = 1249917, [249875] = 1249918,
    [249876] = 1249919, [250065] = 1248397, [250066] = 1248400, [250067] = 1248400, [250068] = 1248398, [250069] = 1248399,
    [250070] = 1248401, [250071] = 1248401, [250072] = 1248399, [250073] = 1248392, [250074] = 1248393, [250075] = 1248400,
    [250076] = 1248396, [250077] = 1248383, [250078] = 1248390, [250079] = 1248379, [250080] = 1248381, [250081] = 1248398,
    [263509] = 1248377, [263512] = 1248379, [274971] = 1249510, [274976] = 1248393, [286152] = 1319311,
    [287973] = 1248395, [287974] = 1249522,
    [724] = 1248384, [787] = 1249503, [1017] = 1248387, [1082] = 1248383, [2680] = 1248378, [2681] = 1248380,
    [2682] = 1248379, [2683] = 1248383, [2684] = 1248382, [2685] = 1248389, [2687] = 1248384, [2888] = 1248380,
    [3220] = 1248384, [3662] = 1248382, [3663] = 1248381, [3664] = 1248387, [3665] = 1248386, [3666] = 1248386,
    [3726] = 1248384, [3727] = 1248387, [3728] = 1248391, [3729] = 1248386, [4457] = 1248392, [4592] = 1249506,
    [5095] = 1249501, [5472] = 1248377, [5474] = 1248377, [5477] = 1248379, [5479] = 1248381, [5480] = 1248389,
    [5525] = 1248377, [5526] = 1248381, [5527] = 1248386, [6038] = 1248390, [6290] = 1249500, [6887] = 1249513,
    [6888] = 1248377, [6890] = 1248380, [7806] = 5004, [7807] = 5004, [7808] = 5004, [8364] = 1249509,
    [11584] = 5004, [11950] = 26030, [12209] = 1248387, [12210] = 1248388, [12212] = 1248395, [12213] = 1248381,
    [12214] = 1248386, [12215] = 1248390, [12216] = 1248392, [12224] = 1248379, [17197] = 5004, [17198] = 21149,
    [206177] = 5004, [211845] = 430392, [3824] = 3594,
    [3829] = 3595, [20744] = 25117, [20745] = 25118, [20746] = 25119, [20747] = 25120, [20748] = 25123,
    [20749] = 25122, [20750] = 25121, [23123] = 28898, [287979] = 25119, [2862] = 2828, [2863] = 2829,
    [2871] = 2830, [7964] = 9900, [12404] = 16138, [18262] = 22756, [23122] = 28891, [287978] = 2828,
    [287980] = 22756, [3239] = 3112, [3240] = 3113, [3241] = 3114, [7965] = 9903, [12643] = 16622,
    [1254] = 758, [13699] = 17945, [13700] = 17947, [13701] = 17949, [5522] = 1237152, [13602] = 1237156,
    [13603] = 1237159, [275067] = 1296225, [274947] = 1295720, [277503] = 1295720, [277487] = 1302219, [277489] = 1302227,
    [277486] = 1302217, [277485] = 1302283, [277488] = 1302284, [277494] = 1302306, [277495] = 1302307, [277497] = 1302304,
    [277496] = 1302305, [277498] = 1302308, [277500] = 1302311, [277501] = 1302312, [277502] = 1302310, [8928] = 11340,
    [8927] = 11339, [8926] = 11338, [6950] = 8688, [6949] = 8686, [6947] = 8679, [20844] = 25351,
    [8985] = 11356, [8984] = 11355, [2893] = 2824, [2892] = 2823, [234444] = 1214171, [226374] = 458821,
    [217345] = 439462, [217346] = 439464, [217347] = 439465, [10922] = 13227, [10921] = 13226, [10920] = 13225,
    [10918] = 13219, [3776] = 11202, [3775] = 3408, [9186] = 11399, [6951] = 8693, [5237] = 5761,
    [250951] = 1252525, [250953] = 1252554, [255663] = 1259231, [274935] = 1295688, [282011] = 1312698, [282013] = 1312702,
    [118] = 439, [858] = 440, [929] = 441, [1710] = 2024, [3928] = 4042, [13446] = 17534,
    [18839] = 4042, [2455] = 437, [3385] = 438, [3827] = 2023, [6149] = 11903, [13443] = 17530,
    [13444] = 17531, [18841] = 17530, [18253] = 22729, [7676] = 9512, [5512] = 6262, [19004] = 23468,
    [19005] = 23469, [5511] = 6263, [19006] = 23470, [19007] = 23471, [5509] = 5720, [19008] = 23472,
    [19009] = 23473, [5510] = 5723, [19010] = 23474, [19011] = 23475, [9421] = 11732, [19012] = 23476,
    [19013] = 23477, [20520] = 27869, [12662] = 16666, [11951] = 15700, [11952] = 15701, [10646] = 13241,
    [18641] = 23063, [15993] = 19769, [14530] = 18610, [8008] = 10058, [8007] = 10057, [5513] = 10052,
    [5514] = 5405,
}
    rawset(D, "ITEMS", ITEMS)
    rawset(D, "WELL_FED_IDS", WELL_FED_IDS)
    rawset(D, "WELL_FED_SET", WELL_FED_SET)
end

local function EnsureFoodDetails()
    if FOOD_AMOUNT then return end
    -- If neither tooltip nor cast has loaded, show verified values while waiting.
    -- Food potency is tied to the dish, not the shared aura. Values come from
    -- SpellEffect and the localized Spell descriptions, build 1.60.1.71427.
    FOOD_AMOUNT = {
    [20452] = 20, [13810] = 10, [13928] = 1, [13931] = 22, [18254] = 15, [21023] = 25,
    [18045] = 15, [21217] = 7, [21072] = 4, [12218] = 15, [13927] = 30, [13929] = 1,
    [13932] = 40, [13933] = 28, [13934] = 40, [13935] = 28, [16766] = 15, [17222] = 15,
    [13851] = 10, [20074] = 10, [249865] = 2, [249866] = 7, [249867] = 11, [249868] = 22,
    [249869] = 33, [249870] = 44, [249871] = 1, [249872] = 3, [249873] = 5, [249874] = 10,
    [249875] = 15, [249876] = 20, [250065] = 15, [250066] = 20, [250067] = 20, [250068] = 20,
    [250069] = 20, [250070] = 20, [250071] = 20, [250072] = 20, [250073] = 10, [250074] = 10,
    [250075] = 20, [250076] = 15, [250077] = 3, [250078] = 10, [250079] = 1, [250080] = 3,
    [250081] = 20, [263509] = 1, [263512] = 1, [274971] = 14, [274976] = 10, [286152] = 150,
    [287973] = 15, [287974] = 1,
    [724] = 3, [787] = 6, [1017] = 5, [1082] = 3, [2680] = 1, [2681] = 1, [2682] = 1, [2683] = 3,
    [2684] = 3, [2685] = 5, [2687] = 3, [2888] = 1, [3220] = 3, [3662] = 3, [3663] = 3, [3664] = 5,
    [3665] = 5, [3666] = 5, [3726] = 3, [3727] = 5, [3728] = 10, [3729] = 5, [4457] = 10, [4592] = 10,
    [5095] = 1, [5472] = 1, [5474] = 1, [5477] = 1, [5479] = 3, [5480] = 5, [5525] = 1, [5526] = 3,
    [5527] = 5, [6038] = 10, [6290] = 2, [6887] = 22, [6888] = 1, [6890] = 1, [7806] = 2, [7807] = 2,
    [7808] = 2, [8364] = 20, [11584] = 2, [11950] = 10, [12209] = 5, [12210] = 5, [12212] = 15,
    [12213] = 3, [12214] = 5, [12215] = 10, [12216] = 10, [12224] = 1, [17197] = 2, [17198] = 2,
    [206177] = 2,
}
    FOOD_STAT = {
    [1248422] = { "Strength", "Stärke" }, [18125] = { "Strength", "Stärke" },
    [1248406] = { "Stamina", "Ausdauer" }, [25661] = { "Stamina", "Ausdauer" }, [18191] = { "Stamina", "Ausdauer" },
    [19705] = { "Stamina and Spirit", "Ausdauer und Willenskraft" },
    [1249523] = { "% Critical Strike chance", "% kritische Trefferchance" },
    [1248421] = { "Intellect", "Intelligenz" }, [1248420] = { "Agility", "Beweglichkeit" },
    [1249520] = { "Spell Damage", "Zauberschaden" }, [1249519] = { "Attack Power", "Angriffskraft" },
    [1249927] = { "Healing Power", "Heilkraft" }, [1249926] = { "Spirit", "Willenskraft" },
    [1319310] = { "Armor", "Rüstung" },
}
    FOOD_COMBO = {
    [16971] = { "+12 Stamina and Spirit", "+12 Ausdauer und Willenskraft" },
    [238637] = { "+25 Strength, +10 Stamina", "+25 Stärke, +10 Ausdauer" },
    [238638] = { "+25 Agility, +10 Stamina", "+25 Beweglichkeit, +10 Ausdauer" },
    [238639] = { "+25 Spell Damage, +55 Healing Power, +10 Stamina", "+25 Zauberschaden, +55 Heilkraft, +10 Ausdauer" },
}
end

setmetatable(D, {
    __index = function(self, key)
        if key == "ITEMS" or key == "WELL_FED_IDS" or key == "WELL_FED_SET" then
            EnsureCatalog()
            return rawget(self, key)
        end
    end,
})

function D.UseSpell(itemID)
    if not ITEMS then EnsureCatalog() end
    local item = ITEMS[itemID]
    return item and (USE_SPELL[itemID] or (item.kind ~= "food" and item.buff or nil))
end

function D.EffectFallback(itemID, german)
    -- Base and hotfixed durations differ for this elixir. Only show a time
    -- if provided by the running client.
    if itemID == 21546 then return german and "Bis zu 40 Heiligschaden" or "Up to 40 Holy damage" end
    if not ITEMS then EnsureCatalog() end
    local item = ITEMS[itemID]
    if not item or item.kind ~= "food" then return nil end
    if not FOOD_AMOUNT then EnsureFoodDetails() end
    local lang = german and 2 or 1
    local combo = FOOD_COMBO[itemID]
    local bonus = combo and combo[lang]
    local amount, stat = FOOD_AMOUNT[itemID], FOOD_STAT[item.buff]
    if amount and stat then
        local label = stat[lang]
        bonus = "+" .. amount .. (label:sub(1, 1) == "%" and "" or " ") .. label
    end
    if bonus then return bonus .. " · " .. (item.dur / 60) .. (german and " Min." or " min") end
end

function D.Lookup(itemID)
    if type(itemID) ~= "number" then return nil end
    if not ITEMS then EnsureCatalog() end
    return ITEMS[itemID]
end

function D.ShortName(itemID, itemName)
    if not ITEMS then EnsureCatalog() end
    local meta = ITEMS[itemID]
    if meta and meta.short then return meta.short end
    if type(itemName) == "string" and itemName ~= "" then
        local s = itemName
        s = s:gsub("^[Ee]lixir of the%s+", "")
        s = s:gsub("^[Ee]lixir of%s+", "")
        s = s:gsub("^[Ff]lask of the%s+", "")
        s = s:gsub("^[Ff]lask of%s+", "")
        s = s:gsub("^[Ee]lixier de[rs]%s+", "")
        s = s:gsub("^[Ff]läschchen de[rs]%s+", "")
        s = s:gsub("^[Gg]reater%s+", "")
        s = s:gsub("^[Mm]ajor%s+", "")
        s = s:gsub("^[Bb]rilliant%s+", "")
        s = s:gsub("^[Dd]ense%s+", "")
        s = s:gsub("^[Gg]roßes%s+", "")
        s = s:gsub("^[Ee]rhabenes%s+", "")
        s = s:gsub("%s+[Pp]otion$", "")
        s = s:gsub("%s+[Tt]rank$", "")
        -- UTF-8-safe truncation to at most 12 characters (never split German umlauts mid-sequence).
        local chars, cut = 0, #s
        local i = 1
        while i <= #s do
            local b = s:byte(i)
            if b < 128 or b >= 192 then
                chars = chars + 1
                if chars > 12 then cut = i - 1; break end
            end
            i = i + 1
        end
        if cut < #s then s = s:sub(1, cut) end
        s = s:gsub("%s+$", "")
        if s ~= "" then
            return ns.Upper and ns.Upper(s) or s:upper()
        end
    end
    return "ITEM"
end

-- Canonical per-class specs for spec-specific consumable sets (aligned with ClassGuide.lua & UI.SPEC_ICON).
D.CLASS_SPECS = {
    PALADIN = {
        { key = "ret",         nameKey = "PAGE_RET",             fallback = "Retribution" },
        { key = "prot",        nameKey = "PAGE_PROT",            fallback = "Protection" },
        { key = "healPaladin", nameKey = "HEAL_PAL_PAGE",        fallback = "Holy" },
    },
    SHAMAN = {
        { key = "enh",         nameKey = "PAGE_ENH",             fallback = "Enhancement" },
        { key = "elemental",   nameKey = "ELE_PAGE",             fallback = "Elemental" },
        { key = "healShaman",  nameKey = "HEAL_SHA_PAGE",        fallback = "Restoration" },
    },
    WARRIOR = {
        { key = "warriorTank", nameKey = "PAGE_WARRIOR_TANKING", fallback = "Protection" },
        { key = "arms",        nameKey = "ARMS_PAGE",            fallback = "Arms" },
        { key = "fury",        nameKey = "FURY_PAGE",            fallback = "Fury" },
    },
    DRUID = {
        { key = "bear",        nameKey = "PAGE_DRUID_TANKING",   fallback = "Bear" },
        { key = "feral",       nameKey = "FERAL_PAGE",           fallback = "Feral (Cat)" },
        { key = "balance",     nameKey = "BAL_PAGE",             fallback = "Balance" },
        { key = "healDruid",   nameKey = "HEAL_DRU_PAGE",        fallback = "Restoration" },
    },
    ROGUE = {
        { key = "rogueAssa",   nameKey = "ROGUE_PAGE_ASSA",      fallback = "Assassination" },
        { key = "rogueCombat", nameKey = "ROGUE_PAGE_COMBAT",    fallback = "Combat" },
        { key = "rogueSub",    nameKey = "ROGUE_PAGE_SUB",       fallback = "Subtlety" },
    },
    HUNTER = {
        { key = "hunterBM",    nameKey = "HUNTER_PAGE_BM",       fallback = "Beast Mastery" },
        { key = "hunterMM",    nameKey = "HUNTER_PAGE_MM",       fallback = "Marksmanship" },
        { key = "hunter",      nameKey = "HUNTER_PAGE",          fallback = "Survival" },
    },
    MAGE = {
        { key = "mageArcane",  nameKey = "MAGE_PAGE_ARCANE",     fallback = "Arcane" },
        { key = "mageFire",    nameKey = "MAGE_PAGE_FIRE",       fallback = "Fire" },
        { key = "mageFrost",   nameKey = "MAGE_PAGE_FROST",      fallback = "Frost" },
    },
    WARLOCK = {
        { key = "wlAff",       nameKey = "WL_PAGE_AFF",          fallback = "Affliction" },
        { key = "wlDemo",      nameKey = "WL_PAGE_DEMO",         fallback = "Demonology" },
        { key = "wlDestro",    nameKey = "WL_PAGE_DESTRO",       fallback = "Destruction" },
    },
    PRIEST = {
        { key = "priestShadow", nameKey = "PRIEST_PAGE",         fallback = "Shadow" },
        { key = "healPriest",   nameKey = "HEAL_PRI_PAGE",       fallback = "Holy & Discipline" },
    },
}

D.SPEC_BY_KEY = {}
for cls, list in pairs(D.CLASS_SPECS) do
    for i = 1, #list do
        local item = list[i]
        item.class = cls
        D.SPEC_BY_KEY[item.key] = item
    end
end

-- Forever 1.60.1 TraitNodeGroupDisplayInfo SkillLine IDs -> canonical spec key (UI.lua:105-133, PullLight.lua:485-488).
-- Used as secondary detection for leveling / hybrid builds that have spent tree points without a 31-pt capstone talent.
D.TREE_LINES = {
    PALADIN = { byLine = { [594] = "healPaladin", [267] = "prot",        [184] = "ret" },          order = { "healPaladin", "prot", "ret" } },
    SHAMAN  = { byLine = { [375] = "elemental",   [373] = "enh",         [374] = "healShaman" },   order = { "elemental", "enh", "healShaman" } },
    WARRIOR = { byLine = { [26]  = "arms",        [256] = "fury",        [257] = "warriorTank" },  order = { "arms", "fury", "warriorTank" } },
    DRUID   = { byLine = { [574] = "balance",     [134] = "feral",       [573] = "healDruid" },    order = { "balance", "feral", "healDruid" } },
    ROGUE   = { byLine = { [253] = "rogueAssa",   [38]  = "rogueCombat", [39]  = "rogueSub" },     order = { "rogueAssa", "rogueCombat", "rogueSub" } },
    HUNTER  = { byLine = { [50]  = "hunterBM",    [163] = "hunterMM",    [51]  = "hunter" },       order = { "hunterBM", "hunterMM", "hunter" } },
    MAGE    = { byLine = { [237] = "mageArcane",  [8]   = "mageFire",    [6]   = "mageFrost" },    order = { "mageArcane", "mageFire", "mageFrost" } },
    WARLOCK = { byLine = { [355] = "wlAff",       [354] = "wlDemo",      [593] = "wlDestro" },     order = { "wlAff", "wlDemo", "wlDestro" } },
    PRIEST  = { byLine = { [613] = "healPriest",  [56]  = "healPriest",  [78]  = "priestShadow" }, order = { "healPriest", "healPriest", "priestShadow" } },
}

function D.ClassSpecs(class)
    return (class and D.CLASS_SPECS[class]) or nil
end

function D.SpecMeta(specKey)
    return specKey and D.SPEC_BY_KEY[specKey] or nil
end

return D
