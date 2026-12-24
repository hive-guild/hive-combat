-- TrinketsData.lua: WoW Forever 1.60.1 trinket catalog (on-use buffs, shared cooldowns,
-- mount speed trinkets, PvP insignias, and non-combat instance warnings).
--
-- Derived from wowsims/forever (db.json & leftover_db.json, 297 Forever trinkets) and checked against the
-- client tables of build 1.60.1.71542 (ItemEffect, SpellEffect, SpellMisc, SpellDuration). Unknown or
-- future hotfix trinkets still work via live WoW APIs and out-of-combat buff self-learning.
-- Creates no frames and registers no events at load time.
local _, ns = ...
if ns.legacyPresent then return end

local TD = {}
ns.TrinketsData = TD

-- Timed / on-use Forever trinkets: [itemID] = { b = useSpellID, d = effectSec, c = cdSec, g = sharedCat, s = sharedSec }
-- Taking a trinket off ends what its use is still doing, so automatic swaps wait for it. Optional fields
-- describe effects the use spell itself does not show as a buff on the player:
--   n = true    no readable buff on the player (summoned helper, pet buff, enemy debuff/mark, hidden aura): only the clock counts
--               (with d = 0 no timer is shown; held for h seconds, without h like an unknown trinket)
--   a = spellID the buff on the player has another spell ID than the use (the use's own aura is hidden or absent)
--   f = spellID a further buff that comes out of the use and may outlast d (Battle Squawk, Diamond Flask), up to fd seconds
--   q = true    d is held but not shown: with the chicken only Battle Squawk matters to the player
-- Abyss Shard (d = -1) calls a permanent pet: nothing runs out, so nothing is held.
local function BuildOnUse()
    return {
    [744] = { b = 12257, d = 5, c = 300 }, -- Thunderbrew's Boot Flask
    [833] = { b = 17712, d = 0, c = 480, g = 2554, s = 20 }, -- Lifestone
    [1404] = { b = 835, d = 3, c = 900, g = 2584, s = 900, n = true }, -- Tidal Charm
    [1490] = { b = 1300364, d = 15, c = 900, g = 2465, s = 60 }, -- Guardian Talisman
    [1713] = { b = 1317424, d = 0, c = 300, g = 1153, s = 120 }, -- Ankh of Life
    [2802] = { b = 13744, d = 15, c = 600 }, -- Blazing Emblem
    [2820] = { b = 14530, d = 10, c = 360, g = 2609, s = 10 }, -- Nifty Stopwatch
    [3456] = { b = 9515, d = 180, c = 600, g = 24, s = 60, n = true }, -- Dog Whistle
    [4130] = { b = 1317740, d = 0, c = 180 }, -- Smotts' Compass
    [4381] = { b = 18805, d = 0, c = 300, g = 1153, s = 120 }, -- Minor Recombobulator
    [4396] = { b = 4073, d = 60, c = 3600, g = 94, s = 60, n = true }, -- Mechanical Dragonling
    [4397] = { b = 4079, d = 10, c = 3600, g = 2465, s = 3600 }, -- Gnomish Cloaking Device
    [5079] = { b = 1139, d = 15, c = 420, n = true }, -- Cold Basilisk Eye
    [7148] = { b = 8342, d = 0, c = 1800, g = 1051, s = 1800 }, -- Goblin Jumper Cables
    [7506] = { b = 8344, d = 0, c = 180, n = true, h = 60 }, -- Gnomish Universal Remote
    [7734] = { b = 14537, d = 0, c = 1800, g = 1141, s = 10, n = true, h = 30 }, -- Six Demon Bag
    [10418] = { b = 12733, d = 30, c = 600 }, -- Glimmering Mithril Insignia
    [10455] = { b = 12766, d = 20, c = 600, g = 1141, s = 20 }, -- Chained Essence of Eranikus
    [10576] = { b = 23075, d = 60, c = 3600, g = 94, s = 60, n = true }, -- Mithril Mechanical Dragonling
    [10577] = { b = 13237, d = 3, c = 600, g = 1141, s = 10, n = true }, -- Goblin Mortar
    [10587] = { b = 23134, d = 60, c = 600, n = true }, -- Goblin Bomb Dispenser
    [10645] = { b = 13278, d = 4, c = 300, g = 1141, s = 10 }, -- Gnomish Death Ray
    [10716] = { b = 13006, d = 0, c = 300, n = true, h = 30 }, -- Gnomish Shrink Ray
    [10720] = { b = 13120, d = 0, c = 600, n = true, h = 20 }, -- Gnomish Net-o-Matic Projector
    [10725] = { b = 23133, d = 90, c = 1800, g = 2267, s = 1800, n = true, f = 23060, fd = 240, q = true }, -- Gnomish Battle Chicken
    [10727] = { b = 13183, d = 10, c = 300, g = 1141, s = 10 }, -- Goblin Dragon Gun
    [11811] = { b = 1300752, d = 20, c = 360 }, -- Smoking Heart of the Mountain
    [11819] = { b = 15604, d = 10, c = 900, g = 2554, s = 10 }, -- Second Wind
    [11832] = { b = 15646, d = 10, c = 360, g = 2554, s = 10 }, -- Burst of Knowledge
    [11905] = { b = 15712, d = 0, c = 180, g = 1141, s = 10 }, -- Linken's Boomerang
    [13164] = { b = 17275, d = 300, c = 1800 }, -- Heart of the Scale
    [13171] = { b = 17283, d = 0, c = 90, g = 1141, s = 10 }, -- Smokey's Lighter
    [13213] = { b = 1308917, d = 0, c = 480, g = 2554, s = 20 }, -- Smolderweb's Eye
    [13382] = { b = 6251, d = 10, c = 300, g = 1141, s = 10, n = true }, -- Cannonball Runner
    [13515] = { b = 1299443, d = 2, c = 300, g = 1141, s = 10, n = true }, -- Ramstein's Lightning Bolts
    [13544] = { b = 1298497, d = 0, c = 300, g = 2554, s = 60 }, -- Spectral Essence
    [13965] = { b = 1318944, d = 20, c = 300, g = 1141, s = 20, n = true }, -- Blackhand's Breadth
    [13966] = { b = 1287842, d = 15, c = 300, g = 2554, s = 15 }, -- Mark of Tyranny
    [13968] = { b = 1287840, d = 20, c = 300, g = 1141, s = 20 }, -- Eye of the Beast
    [14022] = { b = 18307, d = 20, c = 360, g = 94, s = 60, n = true }, -- Barov Peasant Caller
    [14023] = { b = 18308, d = 20, c = 360, g = 94, s = 20, n = true }, -- Barov Peasant Caller
    [15867] = { b = 19638, d = 30, c = 300, g = 2554, s = 30 }, -- Prismcharm
    [15873] = { b = 20587, d = 125, c = 600 }, -- Ragged John's Neverending Cup
    [16022] = { b = 19804, d = 60, c = 3600, g = 94, s = 60, n = true }, -- Arcanite Dragonling
    [17744] = { b = 21954, d = 0, c = 300 }, -- Heart of Noxxion
    [17759] = { b = 21956, d = 10, c = 300, g = 2554, s = 10 }, -- Mark of Resolution
    [18370] = { b = 1302264, d = 20, c = 360, g = 2554, s = 20 }, -- Vigilance Charm
    [18371] = { b = 1302205, d = 10, c = 420, g = 2554, s = 10 }, -- Mindtap Talisman
    [18438] = { b = 22891, d = 0, c = 180 }, -- Undo Crowd Control (use effect; item name not in the client tables)
    [18537] = { b = 1302356, d = 10, c = 480, g = 109, s = 30 }, -- Counterattack Lodestone
    [18587] = { b = 22999, d = 0, c = 1800, g = 1051, s = 1800 }, -- Goblin Jumper Cables XL
    [18634] = { b = 23131, d = 5, c = 300 }, -- Gyrofreeze Ice Reflector
    [18637] = { b = 23064, d = 0, c = 300, g = 1153, s = 120 }, -- Major Recombobulator
    [18638] = { b = 23097, d = 5, c = 300 }, -- Hyper-Radiant Flame Reflector
    [18639] = { b = 23132, d = 5, c = 300 }, -- Ultra-Flash Shadow Reflector
    [18820] = { b = 23271, d = 15, c = 90, g = 1141, s = 15 }, -- Talisman of Ephemeral Power
    [18834] = { b = 5579, d = 0, c = 300 }, -- Insignia of the Horde
    [18845] = { b = 5579, d = 0, c = 300 }, -- Insignia of the Horde
    [18846] = { b = 5579, d = 0, c = 300 }, -- Insignia of the Horde
    [18849] = { b = 23273, d = 0, c = 300 }, -- Insignia of the Horde
    [18850] = { b = 23274, d = 0, c = 300 }, -- Insignia of the Horde
    [18851] = { b = 23276, d = 0, c = 300 }, -- Insignia of the Horde
    [18852] = { b = 23273, d = 0, c = 300 }, -- Insignia of the Horde
    [18853] = { b = 23277, d = 0, c = 300 }, -- Insignia of the Horde
    [18854] = { b = 5579, d = 0, c = 300 }, -- Insignia of the Alliance
    [18856] = { b = 5579, d = 0, c = 300 }, -- Insignia of the Alliance
    [18857] = { b = 23273, d = 0, c = 300 }, -- Insignia of the Alliance
    [18858] = { b = 23273, d = 0, c = 300 }, -- Insignia of the Alliance
    [18859] = { b = 23274, d = 0, c = 300 }, -- Insignia of the Alliance
    [18862] = { b = 23276, d = 0, c = 300 }, -- Insignia of the Alliance
    [18863] = { b = 23277, d = 0, c = 300 }, -- Insignia of the Alliance
    [18864] = { b = 23276, d = 0, c = 300 }, -- Insignia of the Alliance
    [19024] = { b = 23506, d = 20, c = 540, g = 2554, s = 20 }, -- Arena Grand Master
    [19141] = { b = 23595, d = 0, c = 300 }, -- Luffa
    [19336] = { b = 23721, d = 10, c = 120, g = 1141, s = 10 }, -- Arcane Infused Gem
    [19337] = { b = 23720, d = 30, c = 300, g = 1141, s = 30, n = true }, -- The Black Book
    [19339] = { b = 23723, d = 20, c = 300, g = 1141, s = 20 }, -- Mind Quickening Gem
    [19340] = { b = 23724, d = 20, c = 300 }, -- Rune of Metamorphosis
    [19341] = { b = 23725, d = 20, c = 300, a = 23782 }, -- Lifegiving Gem
    [19342] = { b = 23726, d = 20, c = 300, g = 1141, s = 20 }, -- Venomous Totem
    [19343] = { b = 23733, d = 20, c = 300, g = 1141, s = 20 }, -- Scrolls of Blinding Light
    [19344] = { b = 23734, d = 20, c = 300, g = 1141, s = 20 }, -- Natural Alignment Crystal
    [19345] = { b = 23780, d = 20, c = 300 }, -- Aegis of Preservation
    [19930] = { b = 24268, d = 30, c = 180 }, -- Mar'li's Eye
    [19947] = { b = 24610, d = 15, c = 75 }, -- Nat Pagle's Broken Reel
    [19948] = { b = 24574, d = 20, c = 120, a = 24575 }, -- Zandalarian Hero Badge
    [19949] = { b = 24661, d = 20, c = 120, g = 1141, s = 20, a = 24662 }, -- Zandalarian Hero Medallion
    [19950] = { b = 24658, d = 20, c = 120, g = 1141, s = 20, a = 24659 }, -- Zandalarian Hero Charm
    [19951] = { b = 24571, d = 0, c = 180, g = 1141, s = 10 }, -- Gri'lek's Charm of Might
    [19952] = { b = 24498, d = 15, c = 180, g = 1141, s = 20 }, -- Gri'lek's Charm of Valor
    [19953] = { b = 24531, d = 0, c = 180, g = 1141, s = 10 }, -- Renataki's Charm of Beasts
    [19954] = { b = 24532, d = 0, c = 180, g = 1141, s = 10 }, -- Renataki's Charm of Trickery
    [19955] = { b = 24542, d = 15, c = 180 }, -- Wushoolay's Charm of Nature
    [19956] = { b = 24499, d = 20, c = 180, g = 1141, s = 20 }, -- Wushoolay's Charm of Spirits
    [19957] = { b = 24543, d = 20, c = 180, g = 1141, s = 20 }, -- Hazza'rah's Charm of Destruction
    [19958] = { b = 24546, d = 15, c = 180 }, -- Hazza'rah's Charm of Healing
    [19959] = { b = 24544, d = 20, c = 180, g = 1141, s = 20 }, -- Hazza'rah's Charm of Magic
    [19990] = { b = 24354, d = 0, c = 300 }, -- Blessed Prayer Beads
    [19991] = { b = 24352, d = 10, c = 300 }, -- Devilsaur Eye
    [19992] = { b = 24353, d = 30, c = 600 }, -- Devilsaur Tooth
    [20036] = { b = 24389, d = 60, c = 300, g = 1141, s = 10 }, -- Fire Ruby
    [20071] = { b = 23991, d = 15, c = 180, g = 1155, s = 180 }, -- Talisman of Arathor
    [20072] = { b = 23991, d = 15, c = 180, g = 1155, s = 180 }, -- Defiler's Talisman
    [20084] = { b = 8312, d = 10, c = 180, n = true }, -- Hunting Net
    [20130] = { b = 363881, d = 5, c = 360, g = 1153, s = 60, f = 1318070, fd = 60 }, -- Diamond Flask
    [20503] = { b = 24854, d = 24, c = 600, n = true }, -- Enamored Water Spirit
    [20512] = { b = 24865, d = 0, c = 300 }, -- Sanctified Orb
    [20525] = { b = 24884, d = 10, c = 180 }, -- Earthen Sigil
    [20534] = { b = 25112, d = -1, c = 900 }, -- Abyss Shard
    [20636] = { b = 24998, d = 15, c = 90 }, -- Hibernation Crystal
    [21115] = { b = 25746, d = 15, c = 180, g = 1155, s = 180 }, -- Defiler's Talisman
    [21116] = { b = 25747, d = 15, c = 180, g = 1155, s = 180 }, -- Defiler's Talisman
    [21117] = { b = 25746, d = 15, c = 180, g = 1155, s = 180 }, -- Talisman of Arathor
    [21118] = { b = 25747, d = 15, c = 180, g = 1155, s = 180 }, -- Talisman of Arathor
    [21119] = { b = 25750, d = 15, c = 180, g = 1155, s = 180 }, -- Talisman of Arathor
    [21120] = { b = 25750, d = 15, c = 180, g = 1155, s = 180 }, -- Defiler's Talisman
    [21180] = { b = 25891, d = 20, c = 120, g = 1141, s = 20 }, -- Earthstrike
    [21181] = { b = 25892, d = 0, c = 300 }, -- Grace of Earth
    [21326] = { b = 26066, d = 20, c = 300, g = 94, s = 20, n = true }, -- Defender of the Timbermaw
    [21473] = { b = 26166, d = 30, c = 180, g = 1141, s = 30 }, -- Eye of Moam
    [21488] = { b = 26168, d = 30, c = 180 }, -- Fetish of Chitinous Spikes
    [21579] = { b = 26391, d = 30, c = 180, n = true }, -- Vanquished Tentacle of C'Thun
    [21625] = { b = 26467, d = 30, c = 180 }, -- Scarab Brooch
    [21647] = { b = 26400, d = 20, c = 180 }, -- Fetish of the Sand Reaver
    [21670] = { b = 26480, d = 30, c = 180 }, -- Badge of the Swarmguard
    [21685] = { b = 26463, d = 60, c = 180, a = 26464 }, -- Petrified Scarab
    [21891] = { b = 26789, d = 0, c = 180 }, -- Shard of the Fallen Star
    [22678] = { b = 28200, d = 20, c = 60, g = 1141, s = 20 }, -- Talisman of Ascendance
    [22954] = { b = 28866, d = 15, c = 120, g = 1141, s = 15 }, -- Kiss of the Spider
    [23001] = { b = 28862, d = 20, c = 120 }, -- Eye of Diminution
    [23027] = { b = 28760, d = 0, c = 180 }, -- Warmth of Forgiveness
    [23040] = { b = 28773, d = 20, c = 120 }, -- Glyph of Deflection
    [23041] = { b = 28777, d = 20, c = 120, g = 1141, s = 20 }, -- Slayer's Crest
    [23042] = { b = 28778, d = 20, c = 120 }, -- Loatheb's Reflection
    [23046] = { b = 28779, d = 20, c = 120, g = 1141, s = 20 }, -- The Restrained Essence of Sapphiron
    [23047] = { b = 28780, d = 30, c = 120 }, -- Eye of the Dead
    [23558] = { b = 29506, d = 20, c = 120 }, -- The Burrower's Shell
    [23570] = { b = 29602, d = 20, c = 120, g = 1141, s = 20, n = true }, -- Jom Gabbar
    [23716] = { b = 30167, d = 600, c = 3600 }, -- Carved Ogre Idol
    [209611] = { b = 5579, d = 0, c = 300 }, -- Insignia of the Alliance
    [209612] = { b = 23273, d = 0, c = 300 }, -- Insignia of the Alliance
    [209613] = { b = 23276, d = 0, c = 300 }, -- Insignia of the Alliance
    [209614] = { b = 23276, d = 0, c = 300 }, -- Insignia of the Alliance
    [209615] = { b = 23273, d = 0, c = 300 }, -- Insignia of the Alliance
    [209616] = { b = 5579, d = 0, c = 300 }, -- Insignia of the Alliance
    [209617] = { b = 23277, d = 0, c = 300 }, -- Insignia of the Alliance
    [209618] = { b = 23274, d = 0, c = 300 }, -- Insignia of the Alliance
    [209619] = { b = 5579, d = 0, c = 300 }, -- Insignia of the Horde
    [209620] = { b = 23273, d = 0, c = 300 }, -- Insignia of the Horde
    [209621] = { b = 23276, d = 0, c = 300 }, -- Insignia of the Horde
    [209622] = { b = 23273, d = 0, c = 300 }, -- Insignia of the Horde
    [209623] = { b = 23274, d = 0, c = 300 }, -- Insignia of the Horde
    [209624] = { b = 23277, d = 0, c = 300 }, -- Insignia of the Horde
    [209625] = { b = 5579, d = 0, c = 300 }, -- Insignia of the Horde
    [209626] = { b = 5579, d = 0, c = 300 }, -- Insignia of the Horde
    [219345] = { b = 443265, d = 12, c = 300, g = 1141, s = 12, n = true }, -- Infernal Lasso
    [249469] = { b = 1249110, d = 15, c = 300, g = 1141, s = 15 }, -- Frozen Heart of the Mountain
    [249470] = { b = 1249113, d = 15, c = 300, g = 1141, s = 15 }, -- Molten Heart of the Mountain
    [260802] = { b = 1269268, d = 2, c = 600, n = true }, -- EZ-Thro Bronze Mortar
    [260806] = { b = 4079, d = 10, c = 3600, g = 2465, s = 3600 }, -- Emergency Field Cloak
    [260819] = { b = 23453, d = 0, c = 14400, g = 2467, s = 14400 }, -- EZ-Thro Field Transporter: Gadgetzan
    [260820] = { b = 23442, d = 0, c = 14400, g = 2467, s = 14400 }, -- SAF-T Emergency Ripper: Everlook
    [260821] = { b = 1269339, d = 0, c = 14400, g = 2467, s = 14400 }, -- EZ and SAF Field Transporter: Mt. Hyjal
    [260824] = { b = 1270941, d = 0, c = 300, n = true, h = 15 }, -- Gnomish Poultryizer
    [268873] = { b = 1294063, d = 20, c = 300, g = 94, s = 20, n = true }, -- Defender of the Barkskin
    [269741] = { b = 1296664, d = 20, c = 300, n = true }, -- Scented Runewood Brooch
    [270226] = { b = 1287571, d = 15, c = 300, g = 1141, s = 15 }, -- Golden Banana
    [272437] = { b = 1291097, d = 15, c = 300, g = 1141, s = 15 }, -- Adaptive Combat Assistant
    [272438] = { b = 1291101, d = 20, c = 360, g = 1141, s = 20 }, -- Weakness Analyzer
    [272439] = { b = 1291103, d = 15, c = 360, g = 1141, s = 15 }, -- Serenity Field
    [272440] = { b = 1291105, d = 15, c = 360, g = 1141, s = 15 }, -- Defender's Grip Stabilizer
    [272586] = { b = 22891, d = 0, c = 180 }, -- Undo Crowd Control (use effect; item name not in the client tables)
    [273643] = { b = 1292252, d = 4, c = 300, n = true }, -- Worgenbane Talisman
    [274152] = { b = 1293306, d = 5, c = 300, n = true }, -- Roogug's Severed Head
    [274386] = { b = 1293820, d = 20, c = 300, g = 2554, s = 20 }, -- Toy Soldier
    [274444] = { b = 438273, d = 0, c = 300 }, -- Greater Insignia of the Horde
    [274445] = { b = 438273, d = 0, c = 300 }, -- Greater Insignia of the Alliance
    [274615] = { b = 1295233, d = 30, c = 360 }, -- Heart of the Primeval (use effect; item name not in the client tables)
    [274641] = { b = 1294617, d = 10, c = 420, n = true }, -- Theka's Last Breath
    [274759] = { b = 1295270, d = 0, c = 300, g = 1141, s = 15 }, -- Everlook Pathcarver
    [274760] = { b = 1295271, d = 20, c = 300, g = 1141, s = 20, n = true }, -- Everlook Delivery Bot
    [274761] = { b = 1295272, d = 15, c = 300, g = 2554, s = 15, n = true }, -- Parachute-Priest Pager
    [275009] = { b = 1315972, d = 3, c = 900, g = 2585, s = 900 }, -- Emblem of Slamming
    [275347] = { b = 1296564, d = 6, c = 300, n = true }, -- Lichbane
    [276337] = { b = 1299440, d = 6, c = 300, n = true }, -- Thaelemaches' Talisman
    [276744] = { b = 1315190, d = 15, c = 900, g = 94, s = 15, n = true }, -- Zarla's Snack Pouch
    [276895] = { b = 1301167, d = 5, c = 300, f = 1301168, fd = 8 }, -- Transformative Cocoon
    [277559] = { b = 1302359, d = 8, c = 420, n = true }, -- Shen'dralar Relic
    [277844] = { b = 1302833, d = 10, c = 600, g = 2609, s = 10 }, -- Mirage Mirror
    [277910] = { b = 1302874, d = 8, c = 600, f = 1302875, fd = 600 }, -- Mysticbloom Seed
    [278208] = { b = 1308118, d = 20, c = 360 }, -- Seed of Eternity
    [278419] = { b = 1307014, d = 10, c = 300 }, -- Old Gloomlurker Eye
    [278939] = { b = 17330, d = 10, c = 180, g = 2554, s = 10 }, -- The Hanging Thread
    [278975] = { b = 1309283, d = 12, c = 300, g = 2609, s = 10 }, -- Inverted Stopwatch
    [280060] = { b = 1315844, d = 15, c = 300, g = 2554, s = 15 }, -- Lucky Shovelnose Tuft
    [280065] = { b = 1315849, d = 0, c = 300, g = 2554, s = 20 }, -- Behemoth Bones
    [280071] = { b = 1315878, d = 30, c = 300, g = 1141, s = 30 }, -- Flamebreak Talisman
    [280074] = { b = 1309551, d = 20, c = 300, g = 2609, s = 20 }, -- Scalding Flamehoof
    [280766] = { b = 1309685, d = 15, c = 600, a = 1309728 }, -- Satchel of Potions
    [282778] = { b = 1314412, d = 10, c = 300, g = 1153, s = 120 }, -- Mark of the Red Flight
    [284231] = { b = 1315557, d = 15, c = 900, n = true }, -- Sayaad Charm
    [286014] = { b = 1319256, d = 0, c = 300, n = true }, -- Ravenlock's War Horn
    [286556] = { b = 1320579, d = 10, c = 300, g = 2554, s = 10, n = true }, -- Winds of Tanaris
    }
end

-- Known Forever mount-speed trinkets (used as auto-detected default for optional Mount Auto-Swap).
TD.MOUNT = {
    [11122] = true, -- Carrot on a Stick
}

-- Non-combat travel, mount and fun trinkets flagged in dungeons and raids by CombatGuard.
-- Values: "mount" -> MOUNT TRINKET, "util" -> UTILITY TRINKET.
TD.WARN = {
    [1973] = "util", -- Orb of Deception
    [2820] = "util", -- Nifty Stopwatch
    [4130] = "util", -- Smotts' Compass
    [7148] = "util", -- Goblin Jumper Cables
    [11122] = "mount", -- Carrot on a Stick
    [12846] = "util", -- Argent Dawn Commission
    [13379] = "util", -- Piccolo of the Flaming Fire
    [13544] = "util", -- Spectral Essence
    [18587] = "util", -- Goblin Jumper Cables XL
    [18984] = "util", -- Dimensional Ripper - Everlook
    [18986] = "util", -- Ultrasafe Transporter: Gadgetzan
    [260819] = "util", -- EZ-Thro Field Transporter: Gadgetzan
    [260820] = "util", -- SAF-T Emergency Ripper: Everlook
    [260821] = "util", -- EZ and SAF Field Transporter: Mt. Hyjal
}

-- PvP CC-break trinkets (Classic + Forever Greater Insignias), built lazily on first access.
local function BuildPvp()
    return {
    [18834] = true, -- Insignia of the Horde
    [18845] = true, -- Insignia of the Horde
    [18846] = true, -- Insignia of the Horde
    [18849] = true, -- Insignia of the Horde
    [18850] = true, -- Insignia of the Horde
    [18851] = true, -- Insignia of the Horde
    [18852] = true, -- Insignia of the Horde
    [18853] = true, -- Insignia of the Horde
    [18854] = true, -- Insignia of the Alliance
    [18856] = true, -- Insignia of the Alliance
    [18857] = true, -- Insignia of the Alliance
    [18858] = true, -- Insignia of the Alliance
    [18859] = true, -- Insignia of the Alliance
    [18862] = true, -- Insignia of the Alliance
    [18863] = true, -- Insignia of the Alliance
    [18864] = true, -- Insignia of the Alliance
    [209611] = true, -- Insignia of the Alliance
    [209612] = true, -- Insignia of the Alliance
    [209613] = true, -- Insignia of the Alliance
    [209614] = true, -- Insignia of the Alliance
    [209615] = true, -- Insignia of the Alliance
    [209616] = true, -- Insignia of the Alliance
    [209617] = true, -- Insignia of the Alliance
    [209618] = true, -- Insignia of the Alliance
    [209619] = true, -- Insignia of the Horde
    [209620] = true, -- Insignia of the Horde
    [209621] = true, -- Insignia of the Horde
    [209622] = true, -- Insignia of the Horde
    [209623] = true, -- Insignia of the Horde
    [209624] = true, -- Insignia of the Horde
    [209625] = true, -- Insignia of the Horde
    [209626] = true, -- Insignia of the Horde
    [274444] = true, -- Greater Insignia of the Horde
    [274445] = true, -- Greater Insignia of the Alliance
    }
end

setmetatable(TD, {
    __index = function(self, key)
        if key == "ON_USE" and BuildOnUse then
            local t = BuildOnUse()
            BuildOnUse = nil
            rawset(self, "ON_USE", t)
            return t
        elseif key == "PVP" and BuildPvp then
            local t = BuildPvp()
            BuildPvp = nil
            rawset(self, "PVP", t)
            return t
        end
    end,
})

-- Lookup helpers (plain values only).
function TD.Info(itemID) return itemID and TD.ON_USE[itemID] or nil end
function TD.WarnKind(itemID) return itemID and TD.WARN[itemID] or nil end
function TD.IsMount(itemID) return itemID ~= nil and TD.MOUNT[itemID] == true end
function TD.IsPvP(itemID) return itemID ~= nil and TD.PVP[itemID] == true end

return TD
