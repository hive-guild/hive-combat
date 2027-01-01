-- Specs.lua: the frame every spec feature stands on.
--
-- What lives here, and nothing else:
--   * the rank lists of every spell a feature watches, told apart by ID or, for a rank
--     Blizzard adds later, by the localized name of a known rank, as Windfury does (Events.lua). No
--     logic hangs on a single rank; Forever's own IDs (12xxxxx/13xxxxx) are never asked of C_Secrets.
--   * talents and known spells, read out of combat only (Events.lua, TalentKnown and PlayerKnows):
--     true, false or nil, and nil counts as off.
--   * the features themselves register as modules: their defaults, their texts, their option page,
--     their lines for /hc check. Each feature hangs on its own talents.
--   * one event frame for all of them. Events are registered out of combat only, one by one, and a
--     refused one is tried again later; what a module needs and did not get keeps it silent and is
--     named in /hc check.
--   * the player's own combat log lines by their HIVE colour (Events.lua hands them over, only while
--     a module wants them in this fight): never read, only handed on to a card (Display.lua, "spec").
--   * the shared pieces of the look: movable anchors, the warning plates in NO BLESSING's style, a
--     spell's readiness as Hammer.lua tells it, and the tile kit taken from the twist tile.
-- Nothing secret is compared, added or kept; amounts reach the screen only as the game's own lines.
local _, ns = ...
if ns.legacyPresent then return end
local Plain = ns.Plain
local L = ns.L

local S = { modules = {}, talent = {}, known = {}, probes = {}, missing = {}, pages = {}, sounds = {}, anchors = {},
    SPEC_ICON = ns.UI.SPEC_ICON, profileGen = 1, _evDirty = true, _form = {}, _pvp = {} }
ns.Specs = S

-- The last error of any feature, for /hc check ("SP error:"), and each one kept per module (ns.NoteError, Core.lua).
-- A feature's own pcall may still write S.lastError = "<key>: <message>": it lands in the module's place too. Never
-- stored in S itself, so that every write passes here.
local lastError
setmetatable(S, {
    __index = function(_, k) if k == "lastError" then return lastError end end,
    __newindex = function(t, k, v)
        if k ~= "lastError" then rawset(t, k, v); return end
        if v == nil then lastError = nil; return end
        local text = Plain(v) and tostring(v) or "?"
        local where, rest = text:match("^([%w_]+): (.*)$")
        lastError = text
        ns.NoteError(where or "specs", rest or text)
    end,
})
-- A module's fault, from the frame's own pcalls (Dispatch, OnLine, OnCombat, OnProfile and the like).
local function Fail(m, err)
    local key = type(m) == "table" and type(m.key) == "string" and m.key or "specs"
    local text = ns.NoteError(key, err) or (Plain(err) and tostring(err) or "?")
    lastError = key .. ": " .. text
    return text
end
S.Fail = Fail

-- ---------------------------------------------------------------------------------------------
-- Ranks: every rank of a spell, from Forever's game data (wowsims/forever 2bdcfc4, proto/*.proto and
-- sim/<class>/spell_data_auto_gen.go) and four Warcraft Logs reports. A rank that is
-- never seen costs nothing. names: a key whose name stands for every rank (S.Is); its first ID names it.
-- ---------------------------------------------------------------------------------------------
S.RANKS = {
    -- Paladin
    holyShield = { 20925, 20927, 20928, 1239570 },
    holyStrike = { 679, 678, 1866, 680, 2495, 5569, 10332, 10333 },
    holyShock = { 1311606, 20473, 20929, 20930 },
    divineFavor = { 20216 },
    vengeanceBuff = { 20050 },
    infusionOfLightBuff = { 437063 },
    lightsVigil = { 1310911, 1311590, 1311595 },
    judgement = { 20271 },
    swiftJudgement = { 1310994 },
    sealOfFury = { 1311649, 1311656, 20163, 20419, 20421, 20422, 20423 },
    righteousFury = { 25780 },
    redoubtBuff = { 20128 },
    reckoningBuff = { 1326084 },
    reckoningProc = { 20178 },
    templarsBulwark = { 1311015 },
    -- Warrior
    taunt = { 355 },
    mockingBlow = { 694, 7400, 7402, 20559, 20560 },
    challengingShout = { 1161 },
    shieldBlock = { 2565 },
    revenge = { 6572, 6574, 7379, 11600, 11601, 25288 },
    -- Shield Slam ranks 1-4, levels 40/48/54/60, 6 s cooldown (wago.tools wowf 1.60.1.71037: SpellName, SpellLevels,
    -- SpellCooldowns CategoryRecoveryTime 6000); field on the warrior's tank tile (Tanks.lua).
    shieldSlam = { 23922, 23923, 23924, 23925 },
    shieldWall = { 871 },
    lastStand = { 12975, 12976 },
    heroicStrike = { 78, 284, 285, 1608, 11564, 11565, 11566, 11567, 25286 },
    cleave = { 845, 7369, 11608, 11609, 20569 },
    recklessSwings = { 1329555 },
    flurryWarrior = { 12966 },
    goreDrinkerBuff = { 1323969 },
    defensiveStance = { 71 },
    battleStance = { 2457 },
    berserkerStance = { 2458 },
    mortalStrike = { 12294, 21551, 21552, 21553 },
    overpower = { 7384, 7887, 11584, 11585 },
    bloodthrillBuff = { 1282733 },
    spearingStrike = { 1310222 },
    rend = { 772, 6546, 6547, 6548, 11572, 11573, 11574 },
    bloodthirst = { 23881, 23892, 23893, 23894 },
    whirlwind = { 1680 },
    execute = { 5308, 20658, 20660, 20661, 20662 },
    -- Druid
    growl = { 6795 },
    challengingRoar = { 5209 },
    barkskin = { 22812, 428713 },
    frenziedRegen = { 22842, 428708 },
    lacerate = { 1328617, 1328616, 414644, 1235826, 1235827 },
    -- Primal Bite's ranks (wowsims/forever c83d90c sim/druid/spell_data_auto_gen.go; 6 s category cooldown).
    primalBite = { 407995, 1238069, 1238070 },
    bearForm = { 5487 },
    direBearForm = { 9634 },
    catForm = { 768 },
    moonkinForm = { 24858 },
    shiftingPower = { 1322605 },
    clearcastingBuff = { 16870 },
    shred = { 5221, 6800, 8992, 9829, 9830 },
    faerieFire = { 770, 778, 9749, 9907, 16857, 17390, 17391, 17392 },
    rake = { 1822, 1823, 1824, 9904 },
    rip = { 1079, 9492, 9493, 9752, 9894, 9896 },
    ferociousBite = { 22568, 22827, 22828, 22829, 31018, 1328618 },
    eclipseBuff = { 408255 },
    wrath = { 5176, 5177, 5178, 5179, 5180, 6780, 8905, 9912 },
    starfire = { 2912, 8949, 8950, 8951, 9875, 9876, 25298 },
    moonfire = { 8921, 8924, 8925, 8926, 8927, 8928, 8929, 9833, 9834, 9835 },
    insectSwarm = { 5570, 24974, 24975, 24976, 24977 },
    wildGrowth = { 408120, 1238214, 1238215 },
    hurricane = { 16914, 17401, 17402 },
    swiftmend = { 18562 },
    innervate = { 29166 },
    -- Warlock (wowsims/forever 2b90c0c)
    wrack = { 1316697 },
    nightfallBuff = { 17941 },
    corruption = { 172, 6222, 6223, 7648, 11671, 11672, 25311 },
    baneOfAgony = { 980, 1014, 6217, 11711, 11712, 11713 },
    baneOfDoom = { 603 },
    siphonLife = { 18265, 18879, 18880, 18881 },
    shadowBolt = { 686, 695, 705, 1088, 1106, 7641, 11659, 11660, 11661, 25307 },
    demonicBrandDebuff = { 1293696 },
    searingPain = { 5676, 17919, 17920, 17921, 17922, 17923 },
    decimationBuff = { 440873 },
    soulFire = { 6353, 17924 },
    immolate = { 348, 707, 1094, 2941, 11665, 11667, 11668, 25309 },
    conflagrate = { 1293817, 1293818, 17962, 18930, 18931, 18932 },
    shadowburn = { 17877, 18867, 18868, 18869, 18870, 18871 },
    deathCoil = { 6789, 17925, 17926 },
    rainOfFire = { 5740, 6219, 11677, 11678 },
    hellfire = { 1949, 11683, 11684 },
    incinerate = { 412758, 1293812, 1293813 },
    shadowAndFlameFireBuff = { 426311 },
    shadowAndFlameShadowBuff = { 1293816 },
    -- Priest (wowsims/forever 2b90c0c)
    shadowform = { 15473 },
    mindFlay = { 15407, 17311, 17312, 17313, 17314, 18807 },
    mindBlast = { 8092, 8102, 8103, 8104, 8105, 8106, 10945, 10946, 10947 },
    shadowWordDeath = { 1309595, 1309633, 1309635, 1309636 },
    shadowWordPain = { 589, 594, 970, 992, 2767, 10892, 10893, 10894 },
    devouringPlague = { 2944, 19276, 19277, 19278, 19279, 19280 },
    darkSacrifice = { 1277324, 1277325, 1277326, 1277327, 1277328 },
    prayerOfMending = { 401859, 1240826, 1240827 },
    penance = { 402174, 1240720, 1240721, 1316995 },
    innerFocus = { 14751 },
    powerInfusion = { 10060 },
    -- Rogue (Forever 1.60.1.71091 & wowsims/forever)
    deathMark = { 1316709, 1325756, 1325757, 1325758 },
    shank = { 1329283, 1329549 },
    venomBuff = { 1310703 },
    mutilate = { 399956, 1241582, 1241584 },
    -- All Rogue poison debuffs on target (Deadly I-V classic + Forever, Wound I-IV, Crippling, Mind-numbing,
    -- Sebacious, Numbing, Atrophic, Occult I-II) for Mutilate's +20% poisoned-target bonus.
    poisonDebuffs = {
        2818, 2819, 11353, 11354, 25349, 434312, 434313, 434314, 434315, 434316,
        13218, 13222, 13223, 13224,
        3409, 11201, 25809,
        5760, 8692, 11398, 25810,
        439471, 439472, 439473,
        458820, 462286, 1214170,
    },
    adrenalineRush = { 13750 },
    bladeFlurry = { 13877 },
    riposte = { 14251 },
    sliceAndDice = { 5171, 6774 },
    rupture = { 1943, 8639, 8640, 11273, 11274, 11275 },
    garrote = { 703, 8631, 8632, 8633, 11289, 11290 },
    ghostlyStrike = { 14278 },
    ghostlyStrikeBuff = { 1329326 },
    hemorrhage = { 16511 },
    premeditation = { 14183 },
    preparation = { 14185 },
    -- Interrupts across classes (Interrupts.lua, Forever 1.60.1 spell ranks)
    kick = { 1766, 1767, 1768, 1769 },
    pummel = { 6552, 6554 },
    shieldBash = { 72, 1671, 1672 },
    counterspell = { 2139 },
    feralCharge = { 16979 },
    silence = { 15487 },
    -- Hunter combat aspect warnings (Hunter.lua)
    aspectCheetah = { 5118 },
    aspectPack = { 13159 },
    -- Hunter
    autoShot = { 75 },
    callPet = { 883 },
    tameBeast = { 1515 },
    raptorStrike = { 2973, 14260, 14261, 14262, 14263, 14264, 14265, 14266 },
    mongooseBite = { 1495, 14269, 14270, 14271 },
    striderKick = { 1317257 },
    exposePreyWindow = { 1310726 },
    defensiveState = { 5302 },
    huntersMark = { 1130, 14323, 14324, 14325 },
    trackBeasts = { 1494 },
    trackDemons = { 19878 },
    trackDragonkin = { 19879 },
    trackElementals = { 19880 },
    trackGiants = { 19882 },
    trackHumanoids = { 19883 },
    trackUndead = { 19884 },
    arcaneShot = { 3044, 14281, 14282, 14283, 14284, 14285, 14286, 14287 },
    multiShot = { 2643 },
    volley = { 1510, 14294, 14295 },
    aimedShot = { 19434, 20900, 20901, 20902, 20903, 20904 },
    scatterShot = { 19503 },
    concussiveShot = { 5116 },
    summonHawk = { 1293241, 1293525, 1293526, 1293527 },
    sniperShot = { 1310687, 1310785, 1310786 },
    immolationTrap = { 13795, 14302, 14303, 14304, 14305 },
    explosiveTrap = { 13813, 14316, 14317 },
    freezingTrap = { 1499, 14310, 14311 },
    frostTrap = { 13809 },
    serpentSting = { 1978, 13549, 13550, 13551, 13552, 13553, 13554, 13555, 25295 },
    rapidKillingAura = { 415407 },
    -- Haste the hunter casts: the Auto Shot's rhythm is measured anew (Hunter.lua; Forever's data, build
    -- 1.60.1.70959: Rapid Fire 3045 and 1227772, Berserking 20554 and 1286304; other ranks by name).
    rapidFire = { 3045, 1227772 },
    berserking = { 20554, 1286304 },
    -- Shaman (wowsims/forever 2b90c0c)
    stormstrike = { 17364 },
    maelstromBuff = { 408505 },
    flameShock = { 8050, 8052, 8053, 10447, 10448, 29228 },
    earthShock = { 8042, 8044, 8045, 8046, 10412, 10413, 10414 },
    frostShock = { 8056, 8058, 10472, 10473 },
    fireNova = { 408341, 408342, 408343, 408344, 408345 },
    lightningBolt = { 403, 529, 548, 915, 943, 6041, 10391, 10392, 15207, 15208 },
    chainLightning = { 421, 930, 2860, 10605 },
    lightningMastery = { 16166 },
    elementalFocusBuff = { 16246 },
    waterShield = { 408510 },
    lightningShield = { 324, 325, 905, 945, 8134, 10431, 10432 },
    manaTideTotem = { 16190, 17354, 17359, 1325256 },
    riptide = { 408521, 1239242, 1239243 },
    searingTotem = { 3599, 6363, 6364, 6365, 10437, 10438 },
    magmaTotem = { 8190, 10585, 10586, 10587 },
    flametongueTotem = { 8227, 8249, 10526, 16387 },
    frostResistanceTotem = { 8181, 10478, 10479 },
    totemicRecall = { 36936 },
    -- Mage (wowsims/forever 2b90c0c)
    arcaneBlast = { 400574, 1239696, 1239697, 1239699, 1239700 },
    arcaneCharges = { 400573 },
    arcaneWrath = { 1326079, 1326080, 1326081, 1326082 },
    arcaneMissiles = { 5143, 5144, 5145, 8416, 8417, 10211, 10212, 25345 },
    arcaneExplosion = { 1449, 8437, 8438, 8439, 10201, 10202 },
    missileBarrageBuff = { 400589 },
    arcanePower = { 12042 },
    presenceOfMind = { 12043 },
    evocation = { 12051 },
    heatingUpBuff = { 400625 },
    fireBlast = { 2136, 2137, 2138, 8412, 8413, 10197, 10199 },
    blastWave = { 11113, 13018, 13019, 13020, 13021 },
    fireball = { 133, 143, 145, 3140, 8400, 8401, 8402, 10148, 10149, 10150, 10151, 25306 },
    frostbolt = { 116, 205, 837, 7322, 8406, 8407, 8408, 10179, 10180, 10181, 25304 },
    frostNova = { 122, 865, 6131, 10230 },
    blizzard = { 10, 6141, 8427, 10185, 10186, 10187 },
    scorch = { 2948, 8444, 8445, 8446, 10205, 10206, 10207 },
    flamestrike = { 2120, 2121, 8422, 8423, 10215, 10216 },
    polymorph = { 118, 12824, 12825, 12826, 28271, 28272 },
    pyroblast = { 11366, 12505, 12522, 12523, 12524, 12525, 12526, 18809 },
    fingersOfFrostBuff = { 400669 },
    iceLance = { 1312002, 400640, 1240044, 1240045, 1240046, 1240047 },
    iceBarrier = { 11426, 13031, 13032, 13033 },
    frigidPowerBuff = { 1326891 },
    frostfireBolt = { 401502, 1237312, 1237313 },
    coldSnap = { 12472 },
    -- Level 60 (wowsims/forever c83d90c, sim/mage/spell_data_auto_gen.go): Cone of Cold, Winter's Chill (Frost) and
    -- Fire Vulnerability (Improved Scorch), each mage's own debuff on the target.
    coneOfCold = { 120, 8492, 10159, 10160, 10161 },
    wintersChillDebuff = { 12579 },
    fireVulnerability = { 22959 },
    -- Combat Guard: self-buffs, hunter Viper, paladin auras, pet taunt (Forever 1.60.1.71139)
    aspectViper = { 415423, 415718 },
    mageArmors = { 168, 7300, 7301, 7302, 7320, 10219, 10220, 6117, 22782, 22783, 428741, 428743, 429307 },
    demonArmor = { 687, 696, 706, 1086, 11733, 11734, 11735 },
    innerFire = { 588, 7128, 602, 1006, 10951, 10952 },
    battleShout = { 6673, 5242, 6192, 11549, 11550, 11551, 25289 },
    paladinAuras = { 465, 10290, 643, 10291, 1032, 10292, 10293, 7294, 10298, 10299, 10300, 10301,
        19746, 19876, 19895, 19896, 19888, 19897, 19898, 19891, 19899, 19900, 20218 },
    paladinAuraBase = { 465, 10290, 643, 10291, 7294, 19746 },
    petGrowl = { 2649, 14916, 14917, 14918, 14919, 14920, 14921 },
    petTorment = { 3716, 7809, 7810, 7811, 11774, 11775 },
    -- Pull Opener & Pre-Cast spells
    powerWordShield = { 17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901 },
    rejuvenation = { 774, 1058, 1430, 2090, 2091, 3627, 8910, 9839, 9840, 9841, 25299 },
    bloodrage = { 2687 },
    stealth = { 1784, 1785, 1786, 1787 },
    sealOfCommand = { 20375, 20915, 20918, 20919, 20920 },
    sealOfRighteousness = { 21084, 20287, 20288, 20289, 20290, 20291, 20292, 20293 },
    -- Gear Procs (EndgameProcs.lua): Revelation (8217)
    revelationMage = { 1248808 },
    revelationPriest = { 1323377 },
    revelationWarlock = { 1323392 },
    revelationDruid = { 1323400 },
    revelationHunter = { 1323410 },
    revelationShaman = { 1323418 },
    revelationPaladin = { 1323419 },
}

-- Talents: the talent's spell ID for TalentKnown and its English name, the fallback in
-- an English client where the ID has no name yet.
S.TALENTS = {
    holyShield = { 20925, "Holy Shield" },
    holyShock = { 20473, "Holy Shock" },
    divineFavor = { 20216, "Divine Favor" },
    infusionOfLight = { 426065, "Infusion of Light" },
    lightsVigil = { 1310911, "Light's Vigil" },
    shieldsworn = { 1328544, "Shieldsworn" },
    reckoning = { 20177, "Reckoning" },
    redoubt = { 20127, "Redoubt" },
    swiftJudgement = { 1310994, "Swift Judgement" },
    templarsBulwark = { 1311015, "Templar's Bulwark" },
    sealOfCommand = { 20375, "Seal of Command" },
    sacredArbiter = { 1311087, "Sacred Arbiter" },
    vengeance = { 20049, "Vengeance" },
    championOfTheLight = { 1311084, "Champion of the Light" },
    unsealedWrath = { 1310735, "Unsealed Wrath" },
    improvedJudgement = { 25956, "Improved Judgement" },
    shieldSlam = { 23922, "Shield Slam" },
    defiance = { 12792, "Defiance" },
    lastStand = { 12975, "Last Stand" },
    recklessSwings = { 1329555, "Reckless Swings" },
    flurry = { 12319, "Flurry" },
    goreDrinker = { 1323967, "Gore Drinker" },
    improvedWhirlwind = { 1310315, "Improved Whirlwind" },
    mortalStrike = { 12294, "Mortal Strike" },
    bloodthrill = { 1289682, "Bloodthrill" },
    spearingStrike = { 1310222, "Spearing Strike" },
    tacticalMastery = { 1310185, "Tactical Mastery" },
    bloodthirst = { 23881, "Bloodthirst" },
    lacerate = { 1328617, "Lacerate" },
    primalBite = { 407995, "Primal Bite" },
    shiftingPower = { 1322605, "Shifting Power" },
    omenOfClarity = { 16864, "Omen of Clarity" },
    eclipse = { 408248, "Eclipse" },
    moonkinForm = { 24858, "Moonkin Form" },
    dreamstate = { 408258, "Dreamstate" },
    wildGrowth = { 408120, "Wild Growth" },
    swiftmend = { 18562, "Swiftmend" },
    deathMark = { 1316709, "Death Mark" },
    venom = { 1329328, "Venom" },
    mutilate = { 399956, "Mutilate" },
    bloodSplatter = { 1329256, "Blood Splatter" },
    adrenalineRush = { 13750, "Adrenaline Rush" },
    bladeFlurry = { 13877, "Blade Flurry" },
    riposte = { 14251, "Riposte" },
    hackAndSlash = { 13960, "Hack and Slash" },
    flashOfSteel = { 1329284, "Flash of Steel" },
    bootKnife = { 1329286, "Boot Knife" },
    improvedSliceAndDice = { 14165, "Improved Slice and Dice" },
    ghostlyStrike = { 14278, "Ghostly Strike" },
    hemorrhage = { 16511, "Hemorrhage" },
    premeditation = { 14183, "Premeditation" },
    wrack = { 1316697, "Wrack" },
    nightfall = { 18094, "Nightfall" },
    demonicPact = { 425464, "Demonic Pact" },
    demonicBrand = { 1293695, "Demonic Brand" },
    conflagrate = { 1293817, "Conflagrate" },
    baneOfHavoc = { 1225228, "Bane of Havoc" },
    decimation = { 440870, "Decimation" },
    shadowAndFlame = { 426316, "Shadow and Flame" },
    shadowform = { 15473, "Shadowform" },
    improvedMindFlay = { 1225139, "Improved Mind Flay" },
    earlyDemise = { 1310076, "Early Demise" },
    prayerOfMending = { 401859, "Prayer of Mending" },
    penance = { 402174, "Penance" },
    innerFocus = { 14751, "Inner Focus" },
    powerInfusion = { 10060, "Power Infusion" },
    weaponmaster = { 1290261, "Weaponmaster" },
    exposePrey = { 1310532, "Expose Prey" },
    striderKick = { 1317257, "Strider Kick" },
    laceratingStrikes = { 1310533, "Lacerating Strikes" },
    loneWolf = { 415370, "Lone Wolf" },
    improvedTracking = { 24293, "Improved Tracking" },
    rapidKilling = { 415405, "Rapid Killing" },
    summonHawk = { 1293241, "Summon Hawk" },
    sniperShot = { 1310687, "Sniper Shot" },
    maelstromWeapon = { 408498, "Maelstrom Weapon" },
    stormstrike = { 17364, "Stormstrike" },
    trialByFire = { 16086, "Trial by Fire" },
    lightningMastery = { 16166, "Lightning Mastery" },
    elementalFocus = { 16164, "Elemental Focus" },
    waterShield = { 408510, "Water Shield" },
    manaTideTotem = { 16190, "Mana Tide Totem" },
    riptide = { 408521, "Riptide" },
    missileBarrage = { 400588, "Missile Barrage" },
    heatingUp = { 400624, "Heating Up" },
    fingersOfFrost = { 400647, "Fingers of Frost" },
    iceBarrier = { 11426, "Ice Barrier" },
    coldSnap = { 12472, "Cold Snap" },
    arcanePower = { 12042, "Arcane Power" },
    presenceOfMind = { 12043, "Presence of Mind" },
    wintersChill = { 11180, "Winter's Chill" },
    improvedScorch = { 11095, "Improved Scorch" },
}

local spellNameCache, spellNameApi = {}, nil
local cdNameMaps = {}
local function SpellName(id)
    if type(id) ~= "number" then return nil end
    local cSpell = _G.C_Spell
    local get = cSpell and cSpell.GetSpellName
    if not get then return nil end
    if get ~= spellNameApi then
        if type(get) ~= "function" then return nil end
        spellNameCache, spellNameApi = {}, get
        cdNameMaps = {}
        if S._resetNames then S._resetNames() end
    end
    local cached = spellNameCache[id]
    if cached ~= nil then
        if type(cached) == "string" then return cached end
        if S.inCombat then return nil end
        local now = ns.Now()
        if now < -cached then return nil end
    end
    local ok, name = pcall(get, id)
    if ok and Plain(name) and type(name) == "string" and name ~= "" then
        spellNameCache[id] = name
        return name
    end
    local now = ns.Now()
    spellNameCache[id] = -(now + (cached ~= nil and 15 or 1.5))
end
S.SpellName = SpellName

-- The localized name of a rank list: that of its first rank the client names, asked again until one
-- is there (a name can come a moment after login).
local names = {}
function S.Name(key)
    local name = names[key]
    if name ~= nil then
        if type(name) == "string" then return name end
        if S.inCombat then return nil end
        local now = ns.Now()
        if now < -name then return nil end
    end
    local list = S.RANKS[key]
    if not list then return nil end
    for i = 1, #list do
        local found = SpellName(list[i])
        if found then names[key] = found; return found end
    end
    local now = ns.Now()
    names[key] = -(now + (name ~= nil and 15 or 1.5))
end

-- Whether a spell ID is one of the list's ranks: by its ID, or by its name being that of a known rank
-- (a rank not in the list yet). An unreadable ID is none. Answers by name are kept per
-- ID once the client named it; an ID without a name yet is asked again.
local byId, matched = {}, {}
-- Remember which rank families are matchable. A spec that never checks
-- another class's abilities needs neither their ID sets nor their misses.
for key in pairs(S.RANKS) do byId[key] = false end
-- The rank S.Rank found per key, kept until the spellbook changes (S.ForgetRanks: SPELLS_CHANGED and the
-- other reads below, a rank told by its name, another IsPlayerSpell). Every tile asks it several times a
-- tenth of a second, each answer up to a dozen IsPlayerSpell calls.
local rankOf, rankAsk = {}, nil
function S.ForgetRanks() rankOf = {} end
function S.Is(key, id)
    if type(id) ~= "number" or not Plain(id) then return false end
    local set = byId[key]
    if set == nil then return false end
    if not set then
        set = {}
        for _, rank in ipairs(S.RANKS[key]) do set[rank] = true end
        byId[key], matched[key] = set, {}
    end
    if set[id] then return true end
    local seen = matched[key][id]
    if seen ~= nil then return seen end
    local name = SpellName(id)
    if not name then return false end
    local own = S.Name(key)
    if not own then return false end
    if name == own then
        matched[key][id] = true
        -- A rank newer than the list: S.Rank looks for it first.
        rankOf[key] = nil
        return true
    end
    matched[key][id] = false
    return false
end

-- What was learnt of names, asked anew (the tests' pretend clients name spells differently).
function S.ForgetNames()
    names = {}
    spellNameCache = {}
    cdNameMaps = {}
    for key in pairs(matched) do matched[key] = {} end
    rankOf = {}
    if S._resetNames then S._resetNames() end
end

-- Which of a set of keys a spell ID is, or nil.
function S.Which(id, keys)
    for _, key in ipairs(keys) do
        if S.Is(key, id) then return key end
    end
end

-- The talent as last read out of combat: true, false or nil (nil counts as off).
function S.Talent(key) return S.talent[key] end
function S.Has(key) return S.talent[key] == true end
-- The points in it: 0 without the talent, nil where the rank was not told (a caller takes the full one then).
local talentRank = {}
function S.TalentRank(key)
    if S.talent[key] == false then return 0 end
    return S.talent[key] == true and talentRank[key] or nil
end
-- A spell of the list known by the player: true where any rank is, false where every rank was answered
-- no, nil where it cannot be told.
function S.Knows(key) return S.known[key] end

-- Whether the player can cast spell ID id right now (shared internal helper to avoid duplicate S.Rank calls).
local function UsableById(id)
    local cSpell = _G.C_Spell
    local api = cSpell and cSpell.IsSpellUsable
    if type(api) ~= "function" then return nil end
    if not id then return nil end
    local ok, usable, noPower = pcall(api, id)
    if not (ok and Plain(usable) and type(usable) == "boolean" and Plain(noPower)) then return nil end
    return usable, noPower == true
end

-- Whether a spell can be cast now as C_Spell.IsSpellUsable says it (rage, stance, the like; Hammer.lua,
-- Usability): true, false, or nil where unread. Advice asks for true (never a shout with no rage).
function S.Usable(key, rankId)
    return UsableById(rankId or S.Rank(key))
end

-- A missing range answer alone says nothing about the target. An absent,
-- friendly or dead target rules out an attack. An unreadable reaction or
-- life state is not a confirmed rejection.
function S.TargetEnemy()
    local okE, exists = pcall(_G.UnitExists, "target")
    if not (okE and Plain(exists) and type(exists) == "boolean") then return nil end
    if not exists then return false end
    local okA, attack = pcall(_G.UnitCanAttack, "player", "target")
    local knownAttack = okA and Plain(attack) and type(attack) == "boolean"
    if knownAttack and not attack then return false end
    local okD, dead = pcall(_G.UnitIsDead, "target")
    if not (okD and Plain(dead) and type(dead) == "boolean") then return nil end
    if dead then return false end
    if knownAttack then return true end
    return nil
end

-- Whether the target is in the spell's range, as C_Spell.IsSpellInRange answers it (Hammer.lua: plain in a fight):
-- true, false, or nil where unread or no answer. A recommendation at a target asks for true.
function S.InRange(key)
    local cSpell = _G.C_Spell
    local api = cSpell and cSpell.IsSpellInRange
    if type(api) ~= "function" then return nil end
    -- The name first, then the rank's ID, as the melee range cue asks (Hammer.lua).
    local name = S.Name(key)
    if name then
        local ok, v = pcall(api, name, "target")
        if ok and Plain(v) then
            if v == true or v == 1 then return true end
            if v == false or v == 0 then return false end
        end
    end
    local id = S.Rank(key)
    if id then
        local ok, v = pcall(api, id, "target")
        if ok and Plain(v) then
            if v == true or v == 1 then return true end
            if v == false or v == 0 then return false end
        end
    end
    return nil
end

-- The target stands out of the spell's own range, told in so many words: unread or without a target it does not.
function S.Far(key) return S.InRange(key) == false end

-- Zero is an instant (including a proc). An unread duration is not.
function S.CastSeconds(key)
    local get = key and C_Spell and C_Spell.GetSpellInfo
    if type(get) == "function" then
        local id = S.Rank(key)
        if id then
            local read, info = pcall(get, id)
            if read and Plain(info) and type(info) == "table" then
                local ms = info.castTime
                if Plain(ms) and type(ms) == "number" and ms >= 0 then return ms / 1000 end
            end
        end
    end
end

-- A follow-up cannot finish before both the current cast and the next spell
-- have completed. Read the player's own times only, including any pushback.
do
    local function Remaining(get, now)
        if type(get) ~= "function" then return end
        local ok, _, _, _, start, finish = pcall(get, "player")
        if not (ok and Plain(start) and Plain(finish) and type(start) == "number" and type(finish) == "number") then return end
        if start <= now * 1000 and finish > now * 1000 then return finish / 1000 - now end
    end
    function S.CastRemaining(now)
        now = now or ns.Now()
        return Remaining(_G.UnitCastingInfo, now) or Remaining(_G.UnitChannelInfo, now) or 0
    end
end

-- Only a confirmed run takes a cast out of the way. Channels that need the
-- player to stand still ask without a key (their cast time is zero).
function S.Moving(key)
    local moving = _G.IsPlayerMoving
    if type(moving) ~= "function" then return false end
    local ok, value = pcall(moving)
    return ok and Plain(value) and value == true and (not key or S.CastSeconds(key) ~= 0)
end

-- The game leaves out the figure of a single stack; this formatter keeps it.
local keepOne
function S.KeepOne()
    if keepOne then return keepOne end
    local su = _G.C_StringUtil
    if not (su and type(su.CreateNumericRuleFormatter) == "function") then return nil end
    local ok, fmt = pcall(su.CreateNumericRuleFormatter)
    if ok and fmt and pcall(fmt.SetBreakpoints, fmt, { { threshold = 0, format = "" }, { threshold = 1, format = "%d" } }) then keepOne = fmt end
    return keepOne
end

-- Ready and readably castable now: every recommendation of a tile, a plate or a card asks this (else the gold advice
-- stands for spells without the mana or rage for them). Consistent across every class.
function S.Castable(key)
    local id = S.Rank(key)
    if not id then return false end
    return S.Ready(key, nil, id) == "ready" and UsableById(id) == true
end

-- Event-cached shapeshift form spell ID (0 = humanoid/no form, nil = unread).
-- Invalidated on UPDATE_SHAPESHIFT_FORM, PLAYER_ENTERING_WORLD, SPELLS_CHANGED and API ref swaps.
function S.Form()
    local fFn, iFn = _G.GetShapeshiftForm, _G.GetShapeshiftFormInfo
    if type(fFn) ~= "function" then return nil end
    local fc = S._form
    if fc.valid and fc.fApi == fFn and fc.iApi == iFn and S.registered.UPDATE_SHAPESHIFT_FORM then
        return fc.val
    end
    local ok, idx = pcall(fFn)
    if not (ok and Plain(idx) and type(idx) == "number") then return nil end
    local val
    if idx == 0 then
        val = 0
    elseif type(iFn) == "function" then
        local okI, _, _, _, spellID = pcall(iFn, idx)
        if okI and Plain(spellID) and type(spellID) == "number" then val = spellID end
    end
    if val ~= nil then
        fc.valid, fc.val, fc.fApi, fc.iApi = true, val, fFn, iFn
    else
        fc.valid = false
    end
    return val
end

-- A shield in the off hand: true, false, or nil where it cannot be read (GetInventoryItemID 17 and its equip
-- location, as Events.lua reads the hands). Holy Shield and Shield Block want one.
function S.ShieldOn()
    local inventory = _G.GetInventoryItemID
    if type(inventory) ~= "function" then return nil end
    local ok, id = pcall(inventory, "player", 17)
    if not (ok and Plain(id)) then return nil end
    if id == nil or id == 0 then return false end
    local item = _G.C_Item
    local fn = item and item.GetItemInfoInstant
    if type(fn) ~= "function" then return nil end
    if S._shieldApi ~= fn then S._shieldApi, S._shieldLoc = fn, {} end
    local cached = S._shieldLoc[id]
    if cached ~= nil then return cached end
    local got, _, _, _, loc = pcall(fn, id)
    if got and Plain(loc) and type(loc) == "string" and loc ~= "" then
        local isShield = loc == "INVTYPE_SHIELD"
        S._shieldLoc[id] = isShield
        return isShield
    end
    return nil
end

-- The talent's name for "Needs <Talent>": the client's, else the English one.
function S.TalentName(key)
    local t = S.TALENTS[key]
    if not t then return key end
    return SpellName(t[1]) or t[2]
end

local function Locked()
    local ok, locked = pcall(InCombatLockdown)
    return not ok or not Plain(locked) or locked == true
end
S.Locked = Locked

-- Whether the player is inside a dungeon ("party") or raid ("raid") instance. Fail-closed on secret/missing API.
function S.InGroupInstance()
    local fn = _G.IsInInstance
    if type(fn) ~= "function" then return false, "none" end
    local ok, inside, kind = pcall(fn)
    if ok and Plain(inside) and (inside == true or inside == 1) and Plain(kind) and type(kind) == "string" then
        return (kind == "party" or kind == "raid"), kind
    end
    return false, "none"
end

-- Duels and PvP flags can change without PLAYER_TARGET_CHANGED. Cache
-- the instance and target kind, but check a world player's hostility live.
local function PlayerHostility(attack)
    local ok, hostile = pcall(attack, "player", "target")
    if ok and Plain(hostile) and hostile == true then return true, "target" end
    return false, "none"
end

-- Whether the player is in PvP: battleground ("pvp") or arena ("arena") instance, or targeting a hostile player
-- outside PvE dungeons/raids. Fail-closed on secret/missing APIs; never triggers inside party/raid instances.
function S.InPvP()
    local fn, uE, uP, uA = _G.IsInInstance, _G.UnitExists, _G.UnitIsPlayer, _G.UnitCanAttack
    local pc = S._pvp
    if pc.valid and pc.fn == fn and pc.uE == uE and pc.uP == uP and pc.uA == uA
        and S.registered.PLAYER_TARGET_CHANGED then
        if pc.worldPlayer then return PlayerHostility(uA) end
        return pc.val, pc.kind
    end
    local val, kind = false, "none"
    local decided = false
    if type(fn) == "function" then
        local ok, inside, k = pcall(fn)
        if ok and Plain(inside) and (inside == true or inside == 1) and Plain(k) and type(k) == "string" then
            if k == "pvp" or k == "arena" then val, kind, decided = true, k, true
            elseif k == "party" or k == "raid" then val, kind, decided = false, k, true end
        end
    end
    pc.worldPlayer = false
    if not decided then
        local okE, exists = pcall(uE, "target")
        if okE and Plain(exists) and exists == true then
            local okP, isPlayer = pcall(uP, "target")
            pc.worldPlayer = okP and Plain(isPlayer) and isPlayer == true
        end
    end
    pc.valid, pc.val, pc.kind, pc.fn, pc.uE, pc.uP, pc.uA = true, val, kind, fn, uE, uP, uA
    if pc.worldPlayer then return PlayerHostility(uA) end
    return val, kind
end

-- Suppress preparation warnings only for a confirmed death or ghost. Riding never
-- changes which buffs or equipment are required for the next pull.
function S.PlayerDead()
    local dFn = _G.UnitIsDeadOrGhost
    if type(dFn) == "function" then
        local okD, d = pcall(dFn, "player")
        if okD and Plain(d) and d == true then return true end
    end
    return false
end

-- Hunter pull openers (unlike warnings) still require being on foot. Their update
-- driver can be asleep if a portal strips the mount without sending a mount event.
local function WaitingForDismount()
    if S.class ~= "HUNTER" or type(_G.IsMounted) ~= "function" then return false end
    local ok, mounted = pcall(_G.IsMounted)
    return ok and Plain(mounted) and mounted == true
end

local function NeedsOOCWatch()
    return S.InGroupInstance() == true and (S.PlayerDead() or WaitingForDismount())
end

local oocSyncTok = 0
local oocZonePending = false
local oocWatchTok = 0
local oocWatchPending = false
local ScheduleOOCWatch

-- S.Active with the class read once for a whole event or registration pass (else SPELL_UPDATE_COOLDOWN and
-- RegisterWanted would ask UnitClass once per listening module). class false: unread.
local function ActiveFor(m, class)
    if not m.classes then return true end
    return class ~= false and m.classes[class] == true
end

local function ClassNow()
    if S.inCombat and S.class then return S.class end
    return ns.PlayerClass() or S.class or false
end

-- Native aura buttons play their own entrance animations, bypassing UI.Arrive.
-- Track only the groups we hand over. Never query an aura's visibility, alpha
-- or animation progress, and never clear someone else's display elements.
local auraMotion = setmetatable({}, { __mode = "k" })
local function MotionGroup(button, group, bound, on)
    if not group or bound == on then return bound end
    local change = button[on and "AddAuraShownAnimation" or "RemoveAuraShownAnimation"]
    if change and pcall(change, button, group) then return on end
    return bound
end
local function ApplyMotion(button, rec, on)
    rec.popOn = MotionGroup(button, rec.pop, rec.popOn, on)
    rec.pulseOn = MotionGroup(button, rec.pulse, rec.pulseOn, on)
    if rec.report then
        local ok = rec.popOn == on and (not rec.pulse or rec.pulseOn == on)
        if not ok then rec.report[rec.key] = false
        elseif on then rec.report[rec.key] = true
        else rec.report[rec.key] = nil end
    end
end

function S.BindAuraMotion(button, face, report, key)
    local edge = rawget(face, "hpEdgePulse")
    local rec = { pop = rawget(face, "hpPop"), pulse = edge and rawget(edge, "hpPulse"),
        popOn = false, pulseOn = false, report = report, key = key }
    auraMotion[button] = rec
    if ns.db and ns.db.softMotion ~= false and not S.inCombat and not S.AurasClosed() then
        ApplyMotion(button, rec, true)
    end
end

local function SyncAuraMotion(retry)
    if not ns.db then return end
    local on = ns.db.softMotion ~= false
    for button, rec in pairs(auraMotion) do
        if rec.popOn ~= on or (rec.pulse and rec.pulseOn ~= on) then
            if S.inCombat or S.AurasClosed() then
                if retry then S.ScheduleOOCSync("motion", 0.5) end
                return
            end
            ApplyMotion(button, rec, on)
        end
    end
end

local function DispatchOOCSync(reason)
    if S.inCombat then return end
    SyncAuraMotion(false)
    local class = ClassNow()
    for i = 1, #S.modules do
        local m = S.modules[i]
        if m.OnOOCSync and ActiveFor(m, class) then
            local ok, err = pcall(m.OnOOCSync, m, reason)
            if not ok then Fail(m, err) end
        end
    end
    if ns.sealClass and ns.ReadBuffs then pcall(ns.ReadBuffs) end
    if ns.sealClass and ns.Twist and ns.Twist.SyncBlessingOOC then pcall(ns.Twist.SyncBlessingOOC) end
    if NeedsOOCWatch() then
        ScheduleOOCWatch()
    else
        oocWatchTok = oocWatchTok + 1
        oocWatchPending = false
    end
end
S.DispatchOOCSync = DispatchOOCSync

-- A missed resurrection or hunter dismount must still wake the relevant modules.
ScheduleOOCWatch = function()
    if S.inCombat or oocWatchPending or type(ns.After) ~= "function" then return end
    if not NeedsOOCWatch() then return end
    oocWatchPending = true
    oocWatchTok = oocWatchTok + 1
    local tok = oocWatchTok
    ns.After(1.0, function()
        if tok ~= oocWatchTok then return end
        oocWatchPending = false
        if S.inCombat then return end
        if NeedsOOCWatch() then
            ScheduleOOCWatch()
            return
        end
        DispatchOOCSync("oocWatch")
    end)
end

-- A coalesced OOC pass after zone, loading screen or mount events catches delayed IsInInstance()
-- and delayed C_UnitAuras readability without polling in combat.
function S.ScheduleOOCSync(reason, delay)
    if S.inCombat or type(ns.After) ~= "function" then return end
    oocSyncTok = oocSyncTok + 1
    local tok = oocSyncTok
    local first = tonumber(delay) or 0.5
    if first >= 0.4 then oocZonePending = true end
    ns.After(first, function()
        if tok ~= oocSyncTok or S.inCombat then return end
        DispatchOOCSync(reason or "settle1")
        if tok ~= oocSyncTok or S.inCombat then return end
        -- Preserve a pending zone/loading follow-up even if a shorter 0.25s mount/state event fired in between.
        if oocZonePending and (S.InGroupInstance() ~= true or S.PlayerDead() or WaitingForDismount() or S.AurasClosed()) then
            ns.After(1.0, function()
                if tok ~= oocSyncTok or S.inCombat then return end
                oocZonePending = false
                DispatchOOCSync("settle2")
            end)
        else
            oocZonePending = false
        end
    end)
end

local KNOWN_KEYS = {}
local watches = {}
local lastRefreshClass
-- Class ownership for watched, shared, and WatchKnown spell keys so S.Refresh() and S.CooldownEvent()
-- only query the player's own class instead of all 9 classes (unlisted/test keys stay global).
local SPELL_CLASS = {
    -- PALADIN
    holyShield = "PALADIN", holyStrike = "PALADIN", judgement = "PALADIN", swiftJudgement = "PALADIN",
    holyShock = "PALADIN", divineFavor = "PALADIN", lightsVigil = "PALADIN", paladinAuras = "PALADIN", paladinAuraBase = "PALADIN",
    righteousFury = "PALADIN", sealOfCommand = "PALADIN", sealOfRighteousness = "PALADIN",
    -- WARRIOR
    mortalStrike = "WARRIOR", overpower = "WARRIOR", spearingStrike = "WARRIOR", execute = "WARRIOR", rend = "WARRIOR",
    bloodthirst = "WARRIOR", whirlwind = "WARRIOR", recklessSwings = "WARRIOR",
    taunt = "WARRIOR", mockingBlow = "WARRIOR", challengingShout = "WARRIOR", shieldBlock = "WARRIOR", revenge = "WARRIOR",
    shieldSlam = "WARRIOR", pummel = "WARRIOR", shieldBash = "WARRIOR", battleShout = "WARRIOR", bloodrage = "WARRIOR",
    -- DRUID
    growl = "DRUID", challengingRoar = "DRUID", lacerate = "DRUID", primalBite = "DRUID", shiftingPower = "DRUID", wildGrowth = "DRUID", swiftmend = "DRUID",
    innervate = "DRUID", wrath = "DRUID", starfire = "DRUID", moonfire = "DRUID", insectSwarm = "DRUID",
    shred = "DRUID", faerieFire = "DRUID", rake = "DRUID", rip = "DRUID", feralCharge = "DRUID", moonkinForm = "DRUID",
    rejuvenation = "DRUID", hurricane = "DRUID",
    -- ROGUE
    shank = "ROGUE", deathMark = "ROGUE", mutilate = "ROGUE", adrenalineRush = "ROGUE", bladeFlurry = "ROGUE",
    riposte = "ROGUE", rupture = "ROGUE", sliceAndDice = "ROGUE", ghostlyStrike = "ROGUE", garrote = "ROGUE",
    hemorrhage = "ROGUE", kick = "ROGUE", stealth = "ROGUE",
    -- HUNTER
    callPet = "HUNTER", tameBeast = "HUNTER",
    raptorStrike = "HUNTER", mongooseBite = "HUNTER", striderKick = "HUNTER", aimedShot = "HUNTER", arcaneShot = "HUNTER",
    summonHawk = "HUNTER", sniperShot = "HUNTER", immolationTrap = "HUNTER", explosiveTrap = "HUNTER",
    freezingTrap = "HUNTER", frostTrap = "HUNTER", multiShot = "HUNTER", volley = "HUNTER", serpentSting = "HUNTER",
    trackBeasts = "HUNTER", trackDragonkin = "HUNTER", trackDemons = "HUNTER", trackElementals = "HUNTER",
    trackGiants = "HUNTER", trackUndead = "HUNTER", trackHumanoids = "HUNTER", aspectViper = "HUNTER",
    huntersMark = "HUNTER",
    -- SHAMAN
    stormstrike = "SHAMAN", fireNova = "SHAMAN", flameShock = "SHAMAN", earthShock = "SHAMAN", frostShock = "SHAMAN",
    lightningBolt = "SHAMAN", chainLightning = "SHAMAN", lightningMastery = "SHAMAN",
    waterShield = "SHAMAN", lightningShield = "SHAMAN", manaTideTotem = "SHAMAN", riptide = "SHAMAN", chainHeal = "SHAMAN",
    searingTotem = "SHAMAN", magmaTotem = "SHAMAN",
    -- MAGE
    arcaneBlast = "MAGE", arcaneWrath = "MAGE", arcaneMissiles = "MAGE", arcaneExplosion = "MAGE",
    fireBlast = "MAGE", blastWave = "MAGE", pyroblast = "MAGE",
    iceLance = "MAGE", iceBarrier = "MAGE", frostfireBolt = "MAGE", coneOfCold = "MAGE", scorch = "MAGE",
    coldSnap = "MAGE", evocation = "MAGE", counterspell = "MAGE", mageArmors = "MAGE", fireball = "MAGE",
    presenceOfMind = "MAGE", frostbolt = "MAGE", frostNova = "MAGE", blizzard = "MAGE",
    -- WARLOCK
    wrack = "WARLOCK", corruption = "WARLOCK", baneOfAgony = "WARLOCK", siphonLife = "WARLOCK",
    shadowBolt = "WARLOCK", searingPain = "WARLOCK", soulFire = "WARLOCK", conflagrate = "WARLOCK",
    shadowburn = "WARLOCK", deathCoil = "WARLOCK", rainOfFire = "WARLOCK", hellfire = "WARLOCK", immolate = "WARLOCK", demonArmor = "WARLOCK",
    -- PRIEST
    mindBlast = "PRIEST", shadowWordDeath = "PRIEST", mindFlay = "PRIEST", shadowWordPain = "PRIEST",
    devouringPlague = "PRIEST", darkSacrifice = "PRIEST", prayerOfMending = "PRIEST", penance = "PRIEST",
    innerFocus = "PRIEST", powerInfusion = "PRIEST", silence = "PRIEST", innerFire = "PRIEST",
    shadowform = "PRIEST", powerWordShield = "PRIEST",
}
S.SPELL_CLASS = SPELL_CLASS
S.KNOWN_KEYS = KNOWN_KEYS
S.WATCHES = watches
-- A newly created config can already list the nodes with rank zero while
-- the game is still filling it. Only a definite false warrants another look.
local function ConfigLoading()
    local check = _G.C_ClassTalents and _G.C_ClassTalents.IsConfigPopulated
    if not (check and ns.ActiveTalentConfigID) then return false end
    local id = ns.ActiveTalentConfigID()
    if not id then return false end
    local ok, ready = pcall(check, id)
    return ok and Plain(ready) and ready == false
end
-- Talents and known spells, out of combat only. In a fight it is remembered and done
-- as the fight ends.
function S.Refresh()
    -- The spellbook may have changed: the ranks are looked up anew, in a fight too (a plain lookup, nothing registered).
    S.ForgetRanks()
    ns.ForgetKnown()
    S.profileGen = S.profileGen + 1
    S._evDirty = true
    S._form.valid = false
    if S._bumpCdSnap then S._bumpCdSnap() end
    if Locked() then S.refreshPending = true; return false end
    S.refreshPending = false
    local newClass = ns.PlayerClass()
    local treeRead, bookRead, scan = false, false, {}
    if type(ns.TalentKnown) == "function" then
        -- Another class's talent is not learned: its tree is not searched (at login and on every
        -- spellbook change).
        local owner = S.TALENT_CLASS or {}
        for key, t in pairs(S.TALENTS) do
            if newClass and owner[key] and owner[key] ~= newClass then
                S.talent[key], talentRank[key] = false, nil
            else
                local ok, known, rank = pcall(ns.TalentKnown, t[1], t[2], true, scan)
                if ok and (known == true or known == false) then S.talent[key] = known else S.talent[key] = nil end
                if owner[key] == newClass and S.talent[key] ~= nil then treeRead = true end
                talentRank[key] = ok and known == true and type(rank) == "number" and rank or nil
            end
        end
    end
    for key in pairs(KNOWN_KEYS) do
        local owner = SPELL_CLASS[key]
        if newClass and owner and owner ~= newClass then
            S.known[key] = false
        else
            local answer, answered = nil, false
            for _, id in ipairs(S.RANKS[key]) do
                local ok, known = pcall(ns.PlayerKnows, id)
                if ok and known == true then answer = true; break end
                if ok and known == false then answered = true end
            end
            if answer == nil and answered then answer = false end
            S.known[key] = answer
            if owner == newClass and answer == true then bookRead = true end
        end
    end
    if lastRefreshClass and newClass and lastRefreshClass ~= newClass then
        for _, w in pairs(watches) do w.castAt, w.castDur, w.castPending, w.cd = nil, nil, nil, nil end
    end
    if newClass then lastRefreshClass = newClass end
    S.class = newClass
    S.profileMissing = not newClass and "class" or ConfigLoading() and "config" or not treeRead and "tree"
        or not bookRead and "book" or nil
    S.refreshedAt = ns.Now()
    -- A dual-spec change can finish after the initial talent event. Let
    -- RetShock and Twist pick the same profile before creating native frames.
    if newClass == "PALADIN" and ns.sealClass and ns.ReadWrath and S.talent.unsealedWrath ~= ns.wrathKnown then
        ns.ReadWrath(scan)
    end
    SyncAuraMotion(true)
    -- The warnings' anchor made and placed out of combat, where a feature of the class has warnings.
    local hints = S.anchors.specHint
    if hints and hints.enabled and hints.enabled() then S.AnchorFrame(hints) end
    -- What the features want of the events (the player's own lines above all) follows the talents just
    -- read: listened to anew, out of combat as here (else a warrior with Windfury's cards off has no lines for the
    -- taunt until a setting changes).
    -- The features first (what they read of gear and talents decides whether they want lines), then the
    -- events (the other way round, a feature's first read would come after the events are applied).
    local activeClass = newClass or false
    for i = 1, #S.modules do
        local m = S.modules[i]
        if m.OnProfile and ActiveFor(m, activeClass) then
            local ok, err = pcall(m.OnProfile, m)
            if not ok then Fail(m, err); S.profileMissing = "build" end
        end
    end
    -- A player's own places taken over before anything is drawn at the main place (S.AdoptMain).
    if newClass and ns.db then pcall(S.AdoptMain, newClass) end
    -- Retribution Twist tile "auto" depends on Holy Shield / Infusion of Light / Light's Vigil:
    -- re-apply out of combat whenever talents refresh so respecs toggle the tile without /reload.
    if ns.sealClass and ns.db then
        if ns.Twist and ns.Twist.Apply then pcall(ns.Twist.Apply) end
        if ns.Hammer and ns.Hammer.Update then pcall(ns.Hammer.Update) end
        if ns.MeleeRange and ns.MeleeRange.Place then pcall(ns.MeleeRange.Place) end
    end
    -- The class's main tiles anew: which of them stand decides which stands under which (S.MainDrop).
    if newClass and ns.db then pcall(S.PlaceMains, newClass) end
    if ns.ApplyEvents and ns.db then pcall(ns.ApplyEvents, scan) end
    -- A respec can add or remove the last need for the player's own log
    -- lines. Refresh the prompt before the next pull, leaving the filter alone.
    if ns.db and ns.RefreshLogHint then ns.RefreshLogHint() end
    if S.RegisterWanted then S.RegisterWanted() end
    -- A respec while unlocked: the new spec's movers and samples at once, the old one's gone.
    if ns.unlocked == true and ns.db then
        if ns.sealClass and ns.Twist and ns.Twist.SetUnlocked then pcall(ns.Twist.SetUnlocked, true) end
        pcall(S.SetUnlocked, true)
        if ns.RetShock and ns.RetShock.SetUnlocked then pcall(ns.RetShock.SetUnlocked, true) end
        if ns.Mage and ns.Mage.SetUnlocked then pcall(ns.Mage.SetUnlocked, true) end
        if ns.MeleeRange and ns.MeleeRange.SetUnlocked then pcall(ns.MeleeRange.SetUnlocked, true) end
        if ns.Hammer and ns.Hammer.SetUnlocked then pcall(ns.Hammer.SetUnlocked, true) end
        ns.UI.Unlock.SyncSides()
    end
    if ns.OptionsChanged then pcall(ns.OptionsChanged) end
    return true
end

-- A feature's own read changed what it wants (gear, Extra.lua): the events again, out of combat or as it ends.
function S.Wants()
    if Locked() then ns.eventsPending = true; return end
    if ns.ApplyEvents and ns.db then pcall(ns.ApplyEvents) end
end

-- A setting changed in the window (Options.lua, Bind and Reset): the anchors take the size and places at once,
-- and every feature of the player's class reads its settings anew (builds what a switch now wants), out of
-- combat; in a fight as it ends (no switch or size waits for a reload).
function S.OnOption(key)
    S.profileGen = S.profileGen + 1
    S._evDirty = true
    -- The addon's parent frames alone may change alpha during lockdown. Keep each module's intended
    -- visibility so switching back never reveals a tile it already dismissed.
    for _, a in pairs(S.anchors) do
        if a.frame and a.routine then
            local owned = S.UnifiedCardOwns and S.UnifiedCardOwns(a.key)
            a.frame:SetAlpha((ns.ClassDisplaysOn() and not owned) and a.frame.hcRoutineAlpha or 0)
        end
    end
    if ns.db and ns.db.combatWarnings == false and S.ClearLiveHints then S.ClearLiveHints() end
    if Locked() then
        S.refreshPending = true
        for _, a in pairs(S.anchors) do a.pending = true end
        local class = ClassNow()
        if S.RebuildActiveEvents then S.RebuildActiveEvents(class) end
        for i = 1, #S.modules do
            local m = S.modules[i]
            if m.OnOptionCombat and ActiveFor(m, class) then
                local ok, err = pcall(m.OnOptionCombat, m, key)
                if not ok then Fail(m, err) end
            end
        end
        return
    end
    SyncAuraMotion(true)
    for _, a in pairs(S.anchors) do S.PlaceAnchor(a) end
    local class = ns.PlayerClass() or S.class or false
    if class then S.class = class end
    for i = 1, #S.modules do
        local m = S.modules[i]
        -- A single edit can be cheaper than a full profile read. Resets
        -- and changes that affect several settings still take the full path.
        local apply = key and m.OnOption or m.OnProfile
        if apply and ActiveFor(m, class) then
            local ok, err = pcall(apply, m, key)
            if not ok then Fail(m, err) end
        end
    end
    -- A Holy or Protection option can move the common cues to or from the fallback handle.
    if S.class and ns.db then pcall(S.PlaceMains, S.class) end
    if ns.sealClass and ns.Twist and ns.Twist.ApplySeal then pcall(ns.Twist.ApplySeal) end
    if ns.sealClass and ns.Twist and ns.Twist.ApplyTauntGuard then pcall(ns.Twist.ApplyTauntGuard) end
    if ns.unlocked then
        if ns.sealClass and ns.Twist and ns.Twist.SetUnlocked then ns.Twist.SetUnlocked(true) end
        S.SetUnlocked(true)
        if ns.RetShock and ns.RetShock.SetUnlocked then pcall(ns.RetShock.SetUnlocked, true) end
        if ns.Mage and ns.Mage.SetUnlocked then pcall(ns.Mage.SetUnlocked, true) end
        if ns.sealClass and ns.Hammer and ns.Hammer.SetUnlocked then pcall(ns.Hammer.SetUnlocked, true) end
        ns.UI.Unlock.SyncSides()
        pcall(ns.UI.LayMoverTabs)
    end
    if ns.Hammer and ns.Hammer.Update then pcall(ns.Hammer.Update) end
    if S.RegisterWanted then S.RegisterWanted() end
    if S.RelinkWarnStack then pcall(S.RelinkWarnStack) end
end

-- Shown or not, for a frame of the addon's that holds a container of the game's (aura containers register
-- their events as they show and hide, Blizzard_AuraContainer.lua:71-79): out of a fight shown and its alpha
-- set; in a fight only its alpha. A frame hidden out of a fight that is wanted in one
-- stays hidden until the fight ends; callers keep such frames shown out of combat (alpha 0).
function S.Visible(frame, on)
    if not frame then return end
    if on and frame.Show then
        local needShow = true
        local isShown = frame.IsShown
        if isShown then
            local s = isShown(frame)
            -- Children of Blizzard's native AuraContainer buttons can return a secret boolean from IsShown().
            -- Never perform a boolean test on a secret value, and avoid calling Show() on protected aura children.
            if not Plain(s) or s == true then needShow = false end
        end
        if needShow and not Locked() then pcall(frame.Show, frame) end
    end
    local a = on and 1 or 0
    if rawget(frame, "hcRoutineAlpha") then
        frame.hcRoutineAlpha = a
        if not ns.ClassDisplaysOn() or (frame.hcAnchorKey and S.UnifiedCardOwns and S.UnifiedCardOwns(frame.hcAnchorKey)) then
            a = 0
        end
    end
    local getAlpha = frame.GetAlpha
    local cur
    if getAlpha then cur = getAlpha(frame) end
    if not (Plain(cur) and cur == a) and frame.SetAlpha then pcall(frame.SetAlpha, frame, a) end
end

-- Blizzard's aura containers, loaded where nothing else has (a warrior, druid or hunter has no twist tile to load
-- them): true, or false and why. Out of combat only, as everything that builds them.
function S.EnsureAuraContainer()
    local addons = _G.C_AddOns
    if not (addons and addons.LoadAddOn and addons.IsAddOnLoaded) then return false, "no C_AddOns" end
    local ok, loaded = pcall(addons.IsAddOnLoaded, "Blizzard_AuraContainer")
    if ok and loaded then return true end
    if Locked() then return false, "in a fight" end
    local okL, done, reason = pcall(addons.LoadAddOn, "Blizzard_AuraContainer")
    if okL and done then return true end
    return false, "Blizzard_AuraContainer: " .. tostring(okL and reason or done)
end

-- Whether native AuraContainer mutations must currently be deferred (combat lockdown, active combat addon restriction,
-- or secret auras out of combat).
function S.AurasClosed()
    if Locked() then return true end
    local actions = _G.C_RestrictedActions
    if actions and actions.IsAddOnRestrictionActive and Enum and Enum.AddOnRestrictionType then
        local ok, active = pcall(actions.IsAddOnRestrictionActive, Enum.AddOnRestrictionType.Combat)
        if not ok or not Plain(active) or active == true then return true end
    end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, secret = pcall(C_Secrets.ShouldAurasBeSecret)
        return not ok or not Plain(secret) or secret ~= false
    end
    return false
end

-- A native aura field whose building was refused (auras still closed behind a loading screen) is built anew, out of a
-- fight and a few times only. state: the field's own table; build: builds it once more. Without this one refusal left
-- the field dark until the next /reload.
S.AURA_TRIES = 6
function S.RetryAura(state, build)
    if state.auraWait or (state.auraTries or 0) >= S.AURA_TRIES or type(ns.After) ~= "function" then return false end
    state.auraWait = true
    ns.After((state.auraTries or 0) < 3 and 1 or 5, function()
        state.auraWait = nil
        -- Still closed: waits on without using up a try.
        if S.AurasClosed() then S.RetryAura(state, build) return end
        state.auraTries = (state.auraTries or 0) + 1
        build()
    end)
    return true
end

-- The same for a tile's field: t[field .. "Built"] and t[field .. "Failed"] tell how its building went.
function S.RetryField(t, field, build)
    local all = t.auraRetry or {}
    t.auraRetry = all
    all[field] = all[field] or {}
    return S.RetryAura(all[field], function()
        if t[field .. "Built"] or not t[field .. "Failed"] then return end
        t[field .. "Failed"] = nil
        build()
    end)
end

-- A frame of the addon's that may be moved now: any out of a fight; in one only where the client plainly says
-- it is not protected (one holding the game's container may be).
function S.Movable(f)
    if not Locked() then return true end
    local ok, protected = pcall(f.IsProtected, f)
    return ok and Plain(protected) and protected == false
end

-- Spells whose known state a module asks for (S.Knows).
function S.WatchKnown(...)
    for i = 1, select("#", ...) do KNOWN_KEYS[select(i, ...)] = true end
end

-- ---------------------------------------------------------------------------------------------
-- Texts: { KEY = { english, german } }. The words on the warnings and plaques stay English in every
-- language, as NO BLESSING does; the window's texts are translated.
-- ---------------------------------------------------------------------------------------------
local german = (GetLocale and GetLocale() == "deDE") or false
function S.Text(list)
    for key, pair in pairs(list) do
        if L[key] == nil then
            local text = german and pair[2] or pair[1]
            L[key] = S.ROW_WORDS and text:gsub("%f[%w]%u+%f[%W]", S.ROW_WORDS) or text
        end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Modules. A module is a table:
--   key       its name, also in /hc check
--   classes   { PALADIN = true, ... } or nil for every class
--   defaults  its settings, added to ns.DEFAULTS as the file loads (before the saved variables do)
--   events    { EVENT = true, ... } it is handed (OnEvent(m, event, ...)); "unit" events are the player's
--   lines     a function: whether it wants the player's own lines in the fight beginning now
--   OnLine(m, now, event, text, identity, spellID)  a typed line of the player's own (Events.lua)
--   OnCombat(m, entering), OnProfile(m) after a read of the talents, Check(m, add) for /hc check,
--   SetUnlocked(m, unlock), Preview(m)
-- ---------------------------------------------------------------------------------------------
local byEvent, byEventActive, byEventActiveClass = {}, {}, nil
local function InvalidateActiveEvents()
    byEventActiveClass = nil
    S._evDirty = true
end

-- Registration is shared. Each class listener may use an event that
-- another module requested. Only the registration pass asks who needs it.
local function CollectListeners(event, list, class, registering)
    local active = class and byEventActive[event]
    if class and not active then active = {}; byEventActive[event] = active end
    local n, needed = 0, false
    for i = 1, #list do
        local m = list[i]
        if ActiveFor(m, class) then
            if active and m.OnEvent then
                n = n + 1
                active[n] = m
            end
            -- A paused module may resume before registration is possible again.
            if registering and (not m.WantsEvent or m.WantsEvent(m, event, class)
                or (m.resumeEvents and m.resumeEvents[event])) then
                needed = true
            end
        end
    end
    if active then
        for i = n + 1, #active do active[i] = nil end
    end
    return needed
end

function S.RebuildActiveEvents(class)
    if not class then InvalidateActiveEvents(); return end
    if not S._evDirty and byEventActiveClass == class then return end
    for event, list in pairs(byEvent) do
        CollectListeners(event, list, class)
    end
    byEventActiveClass = class
    S._evDirty = false
end

local lineModules, lineModulesDirty, lineModulesClass = {}, true, nil
local function RebuildLineModules(class)
    local n = 0
    for i = 1, #S.modules do
        local m = S.modules[i]
        if m.OnLine and m.lines and ActiveFor(m, class) then n = n + 1; lineModules[n] = m end
    end
    for i = n + 1, #lineModules do lineModules[i] = nil end
    lineModulesDirty, lineModulesClass = false, class
end
local function IndexModuleEvents(m)
    if not m.events then return end
    for event in pairs(m.events) do
        local list = byEvent[event]
        if not list then list = {}; byEvent[event] = list end
        list[#list + 1] = m
    end
    InvalidateActiveEvents()
end
function S.Module(m)
    S.modules[#S.modules + 1] = m
    lineModulesDirty = true
    if m.defaults then
        for k, v in pairs(m.defaults) do
            if ns.DEFAULTS[k] == nil then ns.DEFAULTS[k] = v end
        end
    end
    m.recent, m.next = {}, 1
    IndexModuleEvents(m)
    return m
end

-- A module taken out again (the tests' own probes; nothing in the addon removes one).
function S.Remove(m)
    for i = #S.modules, 1, -1 do
        if S.modules[i] == m then table.remove(S.modules, i) end
    end
    lineModulesDirty = true
    for _, list in pairs(byEvent) do
        for i = #list, 1, -1 do
            if list[i] == m then table.remove(list, i) end
        end
    end
    InvalidateActiveEvents()
end

function S.Active(m)
    if not m.classes then return true end
    -- In combat the player's class cannot change; out of combat read live (login/tests).
    local class = (S.inCombat and S.class) and S.class or (ns.PlayerClass() or S.class)
    return class ~= nil and m.classes[class] == true
end
-- Whether a module's tile can be this character's at all. The settings are the account's: another class's can be on as well,
-- and its card in the class guide stays the whole example then.
function S.Stands(m) return ns.ClassDisplaysEnabled() and S.Active(m) end

-- What happened, for /hc check: the last few decisions of a module, each with its reason. No amount,
-- no name, no secret: words the module chose and the time since.
local RECENT = 8
function S.Note(m, what)
    if type(what) ~= "string" then return end
    local slot = m.recent[m.next]
    if slot then
        slot.at = ns.Now()
        slot.what = what:sub(1, 60)
    else
        m.recent[m.next] = { at = ns.Now(), what = what:sub(1, 60) }
    end
    m.next = m.next % RECENT + 1
end

-- The fire totem as both shaman cards follow it. st: the module's own state (fireTotemUntil, fireTotemRecalled).
-- In a fight GetTotemInfo(1) is secret, but GetTotemDuration(1) is nil for an empty place and else an object whose IsZero
-- answers, plain or secret. Out of a fight GetTotemInfo(1) must have time left: a duration of 0 is no totem.
function S.FireTotem(st)
    local PLACE, PER_CALL = _G.FIRE_TOTEM_SLOT or 1, 4
    local CALLS = { [66842] = 1, [66843] = 2, [66844] = 3 }   -- Call of the Elements, of the Ancestors, of the Spirits
    local T, onCall, askDuration = {}, {}, true
    local function Kind(id)
        if S.Is("searingTotem", id) then return "searing" end
        if S.Is("magmaTotem", id) then return "magma" end
        if S.Is("flametongueTotem", id) or S.Is("frostResistanceTotem", id) then return "long" end
    end
    local function Lasts(kind)
        if kind == "searing" then return 55 end
        if kind == "magma" then return S.Has("trialByFire") and 40 or 20 end
        if kind == "long" then return 300 end
    end
    local function Set(untilWhen, recalled) st.fireTotemUntil, st.fireTotemRecalled = untilWhen, recalled end
    -- The fire totem each call sets, read out of a fight: its kind, false where there is none, nil where it could not be read.
    function T.ReadCalls()
        if S.Locked() then return end
        local bar = _G.C_ActionBar
        local okI, index = pcall(bar and bar.GetMultiCastBarIndex)
        onCall = {}
        if not (okI and S.Num(index) and index >= 1) then return end
        local per = S.Num(_G.NUM_ACTIONBAR_BUTTONS) and _G.NUM_ACTIONBAR_BUTTONS or 12
        for page = 1, 3 do
            local ok, kind, id = pcall(_G.GetActionInfo, (index - 1) * per + (page - 1) * PER_CALL + PLACE)
            if ok and Plain(kind) and Plain(id) then
                if kind == nil then onCall[page] = false
                elseif kind == "spell" and S.Num(id) then onCall[page] = Kind(id) or "other" end
            end
        end
    end
    function T.Sync(now)
        local get = _G.GetTotemInfo
        if S.Locked() or type(get) ~= "function" then return end
        local ok, have, _, start, dur = pcall(get, PLACE)
        if not ok or not Plain(have) or type(have) ~= "boolean" then return end
        if have and S.Num(start) and S.Num(dur) and dur > 0 and start + dur > now then Set(start + dur, false)
        else st.fireTotemUntil = nil end
    end
    function T.Up()
        local now, get = ns.Now(), _G.GetTotemDuration
        if askDuration and type(get) == "function" then
            local ok, d = pcall(get, PLACE)
            local object = ok and d ~= nil and Plain(d) and type(d) == "table"
            local okZ, zero = false, nil
            if object and type(d.IsZero) == "function" then okZ, zero = pcall(d.IsZero, d) end
            if not ok or (object and not okZ) then askDuration = false
            elseif d == nil then return false
            elseif okZ and not Plain(zero) then
                return not st.fireTotemRecalled and not (st.fireTotemUntil and now > st.fireTotemUntil + 2)
            elseif okZ and type(zero) == "boolean" then return not zero end
        end
        get = _G.GetTotemInfo
        if type(get) == "function" then
            local ok, have, _, start, dur = pcall(get, PLACE)
            if ok and Plain(have) and type(have) == "boolean" then
                return have and S.Num(start) and S.Num(dur) and dur > 0 and start + dur > now
            end
        end
        return not st.fireTotemRecalled and st.fireTotemUntil ~= nil and st.fireTotemUntil > now
    end
    -- One of the player's casts; true where it set a fire totem or took it back.
    function T.Cast(id, now)
        local page = CALLS[id]
        local kind = page == nil and Kind(id) or page and onCall[page]
        if page and kind == false then return true end
        if page or kind then
            local lasts = Lasts(kind)
            Set(lasts and now + lasts or nil, false)
            return true
        end
        if S.Is("totemicRecall", id) then Set(nil, true); return true end
        return false
    end
    return T
end

-- What a class's card can say, in the order a fight brings it (key: its page's). An entry is what the module's own paint
-- takes, with what it tells the player as [1] in English and [2] in German. The menu plays them on the page's example. on:
-- whether the page's tile is the one this player sees in a fight; a spell not learned yet has no word there. usual: the word
-- the module's own example stands on. cools: the spell at a row's other end that is on cooldown then.
S.WORDS = {}
function S.Words(key, list, on)
    for _, d in ipairs(list) do
        d.text = german and d[2] or d[1]
        local spell, when = d.spell, d.when
        if on and type(spell) == "string" then
            d.when = function() return (not when or when()) and not (on() and S.Knows(spell) == false) end
        end
    end
    S.WORDS[key] = list
end
-- Which of them a build has (d.when). on: as above; another spec's page is an example and says them all. The maker it returns
-- takes the talents, any of them, and what else must hold.
function S.WordsOf(on)
    return function(talents, also)
        return function()
            if also and not also() then return false end
            if not talents or not on() then return true end
            for key in talents:gmatch("%S+") do if S.Has(key) then return true end end
            return false
        end
    end
end

-- Whether a word is framed, nil where its palette says so. glow can be a question: not in every build is it.
function S.Framed(d)
    if type(d.glow) == "function" then return d.glow() end
    return d.glow
end
-- The word that shows a card at its best: the first gold one with a frame, else another with a frame, else one that is no
-- waiting, else the first there is. can: whether the build has a word (d.when).
function S.BestWord(key, can)
    local glows, lit, first
    for _, d in ipairs(S.WORDS[key] or {}) do
        if can(d) then
            local framed = S.Framed(d)
            if d.palette == "twist" and framed ~= false then return d end
            glows, lit, first = glows or framed and d or nil, lit or d.palette ~= "wait" and d or nil, first or d
        end
    end
    return glows or lit or first
end
-- The word an own tile stands on where nothing plays it, and whether that is the usual one: the build has it, and the module's
-- example shows it with all that belongs to it (usual can be a question: a setting may say which). Else the best of the build's
-- own; nil where it has none.
function S.OwnWord(key, can)
    can = can or function(d) return not d.when or d.when() end
    for _, d in ipairs(S.WORDS[key] or {}) do
        local usual = d.usual
        if type(usual) == "function" then usual = usual() end
        if usual and can(d) then return d, true end
    end
    return S.BestWord(key, can), false
end
-- What the card writes for one of them.
function S.SaidWord(d)
    local word = d.word or d.state
    return type(word) == "function" and word() or S.HeadWord(word, d.spell)
end
-- The same for a module's paint, unlocked and in the preview of a fight. sample: its example.
function S.Example(key, sample)
    local d, usual = S.OwnWord(key)
    return not usual and d or sample
end

-- A module's journal: Say(slot, a, b) notes each change once, not every tick; Unsay() lets a new fight say it all again;
-- Fail(err) counts a fault of its driver.
function S.Journal(m)
    local j, also = { said = {}, errors = 0 }, {}
    function j.Say(slot, a, b)
        if j.said[slot] == a and also[slot] == b then return end
        j.said[slot], also[slot] = a, b
        S.Note(m, slot .. "=" .. tostring(a) .. (b ~= nil and " " .. tostring(b) or ""))
    end
    function j.Unsay()
        for slot in pairs(j.said) do j.said[slot], also[slot] = nil, nil end
    end
    function j.Fail(err)
        j.errors = j.errors + 1
        ns.NoteError(m.key, err)
    end
    return j
end

-- The words the modules' lines in /hc check are made of.
function S.Db() return ns.db or {} end
---@secret-guard v accessible
function S.Num(v) return Plain(v) and type(v) == "number" end
function S.TF(v) return v == true and "T" or v == false and "F" or "?" end
function S.Coord(v) return type(v) == "number" and ("%.0f"):format(v) or "-" end
-- A frame: "-" there is none, "F" hidden or clear, "T" to be seen, "?" the game does not say.
function S.Vis(f)
    if not f then return "-" end
    local okS, shown = pcall(f.IsShown, f)
    local okA, alpha = pcall(f.GetAlpha, f)
    if not (okS and Plain(shown)) then return "?" end
    if shown ~= true then return "F" end
    if okA and S.Num(alpha) then return alpha > 0 and "T" or "F" end
    return "T"
end
-- The same in full: whether a curve of the game's steers it ("native").
function S.Seen(f)
    if not f then return "none" end
    if not f:IsShown() then return "hidden" end
    local get = f.GetAlpha
    local a = type(get) == "function" and get(f) or nil
    if a == nil then return "shown" end
    if not Plain(a) then return "native" end
    return a > 0 and "shown" or "a0"
end
-- What a tile keeps of the game's own (t[key .. "Built"], "Failed", "Pending").
function S.BuiltWord(t, key, why)
    if not t then return "-" end
    if t[key .. "Built"] then return "built" end
    if t[key .. "Failed"] then return "failed:" .. tostring(why):sub(1, 24) end
    return t[key .. "Pending"] and "pending" or "none"
end
-- Where an anchor stands (units from the screen's middle), and its width.
function S.PlaceWord(a)
    local db = S.Db()
    local x, y = db[a.key .. "X"], db[a.key .. "Y"]
    local moved = x ~= ns.DEFAULTS[a.key .. "X"] or y ~= ns.DEFAULTS[a.key .. "Y"]
    return ("%s(%s,%s) w=%s%s"):format(moved and "moved" or "default", tostring(x), tostring(y),
        tostring(a.w), a.pending and " pending" or "")
end
-- Whether a spell can be pressed, or what is in its way.
function S.CastWord(key, noCooldown)
    local known = S.Knows(key)
    if known ~= true then return known == false and "unknown" or "known?" end
    local ready = not noCooldown and S.Ready(key) or nil
    if ready == "cooling" then return "cd" end
    local usable, noPower = S.Usable(key)
    if usable == false then return noPower and "nopower" or "unusable" end
    if S.InRange(key) == false then return "range" end
    if usable == nil then return "usable?" end
    return (noCooldown or ready == "ready") and "ready" or "cd?"
end
-- The settings that are not as delivered: of a list of keys, or of a module's own defaults.
function S.OptsLine(add, keys)
    local list = {}
    for k, v in pairs(keys) do list[#list + 1] = type(k) == "number" and v or k end
    if #keys == 0 then table.sort(list) end
    local any = false
    for _, key in ipairs(list) do
        local v = S.Db()[key]
        if v ~= nil and v ~= ns.DEFAULTS[key] then
            any = true
            add("opt:" .. key .. "=" .. (type(v) == "number" and ("%.2f"):format(v) or ns.SafeSoundCheck(v):sub(1, 12)))
        end
    end
    if not any then add("opts=default") end
end

-- A probe: what this client showed of a signal, as far as it can tell at
-- runtime. result: "ok", "no", "?" with a short reason.
function S.Probe(n, result, why)
    local p = S.probes[n]
    if not p then
        p = {}
        S.probes[n] = p
    end
    p.result, p.why, p.at = result, why, ns.Now()
end

-- ---------------------------------------------------------------------------------------------
-- Events: one frame, registered out of combat only; each event on its own (an event this client does
-- not have must not take the others with it), tried again where refused.
-- ---------------------------------------------------------------------------------------------
local frame = CreateFrame("Frame", "HIVECombatSpecs")
local wanted = {}
local BOOT = { "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }
S.registered = {}

do
    local UNIT_EVENTS = { UNIT_SPELLCAST_SUCCEEDED = "player", UNIT_SPELLCAST_START = "player", UNIT_SPELLCAST_SENT = "player",
        UNIT_SPELLCAST_STOP = "player", UNIT_SPELLCAST_INTERRUPTED = "player", UNIT_SPELLCAST_FAILED = "player",
        UNIT_SPELLCAST_CHANNEL_START = "player", UNIT_SPELLCAST_CHANNEL_STOP = "player",
        UNIT_SPELLCAST_CHANNEL_UPDATE = "player", UNIT_HEALTH = "player",
        UNIT_COMBAT = "player", UNIT_AURA = "player", UNIT_PET = "player", UNIT_POWER_FREQUENT = "player",
        UNIT_INVENTORY_CHANGED = "player" }

    local function IsRegistered(event)
        local ok, v = pcall(frame.IsEventRegistered, frame, event)
        return ok and Plain(v) and v == true
    end

    local BOOT_SET = {}
    for _, event in ipairs(BOOT) do BOOT_SET[event] = true end
    local tries = {}
    local REGISTER_TRIES = 8

    local function EnsureRegistered(event)
        if IsRegistered(event) then return true end
        local count = tries[event] or 0
        if count >= REGISTER_TRIES then return false end
        tries[event] = count + 1
        local unit = UNIT_EVENTS[event]
        if unit then pcall(frame.RegisterUnitEvent, frame, event, unit)
        else pcall(frame.RegisterEvent, frame, event) end
        return IsRegistered(event)
    end

    function S.RegisterWanted()
        if Locked() then S.registerPending = true; return false end
        S.registerPending = false
        local class = ns.PlayerClass() or false
        S._evDirty = true
        local prevPassClass = ns._passClass
        ns._passClass = class or nil
        local all, retry = true, false
        for event in pairs(wanted) do
            -- Talent and gear events with no module listeners are shared by all classes.
            local list = byEvent[event]
            if not list or CollectListeners(event, list, class, true) or #list == 0 then
                if not S.registered[event] then
                    S.registered[event] = EnsureRegistered(event)
                    if not S.registered[event] then
                        all = false
                        if tries[event] < REGISTER_TRIES then retry = true end
                    end
                end
            elseif not BOOT_SET[event] and (S.registered[event] ~= nil or IsRegistered(event)) then
                pcall(frame.UnregisterEvent, frame, event)
                S.registered[event] = nil
                tries[event] = nil
            end
        end
        ns._passClass = prevPassClass
        if class then
            for event, list in pairs(byEvent) do
                if not wanted[event] then CollectListeners(event, list, class) end
            end
            byEventActiveClass = class
            S._evDirty = false
        else
            byEventActiveClass = nil
        end
        if retry and not S.retryTimer then
            S.retryTimer = true
            ns.After(1, function() S.retryTimer = false; S.RegisterWanted() end)
        end
        return all
    end
end

function S.SyncClassEvents(class)
    if byEventActiveClass == nil or Locked() then return end
    class = class or ns.PlayerClass() or false
    if class ~= byEventActiveClass then S.RegisterWanted() end
end

-- Whether every event a module needs is heard; else the missing one, for its silence and /hc check.
function S.Hears(m)
    local class = ClassNow()
    for event in pairs(m.events or {}) do
        if (not m.WantsEvent or m.WantsEvent(m, event, class)) and not S.registered[event] then
            return false, event
        end
    end
    return true
end

S.inCombat = false

-- Which event is being handed out now (S.CooldownEvent: one event, read once however many modules pass it on).
local serial, dispatching = 0, nil
local function Dispatch(event, ...)
    local list = byEvent[event]
    if not list then return end
    local class = ClassNow()
    local useActive = class == byEventActiveClass and not S._evDirty and byEventActive[event]
    local iter = useActive or list
    local n = #iter
    if n == 0 then return end
    local outer = dispatching
    serial = serial + 1
    dispatching = serial
    for i = 1, n do
        local m = iter[i]
        if m.OnEvent and (useActive or (m.events and m.events[event] and ActiveFor(m, class))) then
            local ok, err = pcall(m.OnEvent, m, event, ...)
            if not ok then
                ns.lastError = ns.ErrorText(err)
                Fail(m, err)
            end
        end
    end
    dispatching = outer
end

-- The config may still be staged, or the spellbook empty, when the last
-- login/spec event arrives. Re-read only an incomplete profile. A switch
-- also gets one read after the old, still populated config has gone away.
local function ProfileChanged()
    local missing = S.profileMissing
    if not missing then return false end
    local class = ns.PlayerClass()
    if not class then return false end
    if missing == "build" or missing == "class" then return true end
    if missing == "config" then return not ConfigLoading() end
    -- Probing an empty book or tree must not reinitialise timers, apply
    -- saved settings or switch a consumable set until data really arrived.
    if missing == "tree" and ns.TalentKnown then
        local scan = {}
        for key, t in pairs(S.TALENTS) do
            if S.TALENT_CLASS[key] == class then
                local ok, known = pcall(ns.TalentKnown, t[1], t[2], true, scan)
                if ok and (known == true or known == false) then return true end
            end
        end
    elseif missing == "book" then
        for key in pairs(KNOWN_KEYS) do
            if SPELL_CLASS[key] == class then
                for _, id in ipairs(S.RANKS[key]) do
                    local ok, known = pcall(ns.PlayerKnows, id)
                    if ok and known == true then return true end
                end
            end
        end
    end
    return false
end

local function SettleProfile(force, attempt)
    local token = (S._specSettleTok or 0) + 1
    S._specSettleTok = token
    S.profileWaiting = nil
    if not (force or S.profileMissing) or not ns.After then return end
    if S.inCombat or Locked() then S.refreshPending = true; return end
    attempt = attempt or 1
    if attempt > 3 then return end
    S.profileWaiting = force and "switch" or "probe"
    ns.After(attempt == 1 and 0.25 or attempt == 2 and 0.75 or 2, function()
        if token ~= S._specSettleTok then return end
        S.profileWaiting = nil
        if S.inCombat or Locked() then S.refreshPending = true; return end
        if force or ProfileChanged() then S.Refresh() end
        SettleProfile(false, attempt + 1)
    end)
end

local function CombatChange(entering, world)
    -- One transient boundary for a running encounter. Enabling the timer in a
    -- fight can still show its elapsed time without saving disabled fights.
    -- Entering the world mid-fight is not an observed pull. A timestamp
    -- from an earlier zone must never become the next encounter's start.
    S.combatSince = entering and not world and (S.combatSince or ns.Now()) or nil
    S.inCombat = entering
    ns.inCombat = entering
    if entering then
        S.class = ns.PlayerClass() or S.class
        ns.ForgetClass()
        ns.ForgetKnown()
    end
    oocSyncTok = oocSyncTok + 1
    oocZonePending = false
    oocWatchTok = oocWatchTok + 1
    oocWatchPending = false
    S._specSettleTok = (S._specSettleTok or 0) + 1
    if S.profileWaiting then S.profileDeferred, S.profileWaiting = S.profileWaiting, nil end
    if entering then
        if S.HidePreview then S.HidePreview() end
    end
    local class = ClassNow()
    for i = 1, #S.modules do
        local m = S.modules[i]
        if m.OnCombat and ActiveFor(m, class) then
            local ok, err = pcall(m.OnCombat, m, entering)
            if not ok then Fail(m, err) end
        end
    end
    if not entering then
        if S.registerPending then S.RegisterWanted() end
        local deferred = S.profileDeferred
        S.profileDeferred = nil
        if S.refreshPending or deferred == "switch" or (deferred and not Locked() and ProfileChanged()) then
            S.Refresh()
            SettleProfile()
        elseif deferred then
            SettleProfile()
        end
        for _, a in pairs(S.anchors) do if a.pending then S.PlaceAnchor(a) end end
        if ns.UI.Unlock.docksPending then ns.UI.Unlock.ReflowDocks() end
        if ns.db then ns.UI.WatchScale(S._reflowViewport) end
        if S.warnStack then
            if S.warnStack.pendingPlace and S.PlaceWarnStack then pcall(S.PlaceWarnStack) end
            if S.warnStack.pendingRelink and S.RelinkWarnStack then pcall(S.RelinkWarnStack) end
        end
        if NeedsOOCWatch() then ScheduleOOCWatch() end
    end
end

local REFRESH_EVENTS = { TRAIT_CONFIG_UPDATED = true, TRAIT_CONFIG_CREATED = true, TRAIT_CONFIG_LIST_UPDATED = true,
    PLAYER_TALENT_UPDATE = true, SPELLS_CHANGED = true,
    ACTIVE_COMBAT_CONFIG_CHANGED = true, ACTIVE_TALENT_GROUP_CHANGED = true, PLAYER_EQUIPMENT_CHANGED = true }
local OOC_SETTLE_ZONE = { ZONE_CHANGED_NEW_AREA = true, LOADING_SCREEN_DISABLED = true }
local OOC_SETTLE_FAST = { PLAYER_MOUNT_DISPLAY_CHANGED = true, PLAYER_ALIVE = true, PLAYER_UNGHOST = true, PLAYER_DEAD = true }
frame:SetScript("OnEvent", function(_, event, ...)
    if not ns.db then return end
    if event == "UPDATE_SHAPESHIFT_FORM" then S._form.valid = false
    elseif event == "PLAYER_TARGET_CHANGED" or event == "ZONE_CHANGED_NEW_AREA" or event == "LOADING_SCREEN_DISABLED" then
        S._pvp.valid = false
    end
    if event == "PLAYER_ENTERING_WORLD" then
        S._form.valid = false
        S._pvp.valid = false
        if S._bumpCdSnap then S._bumpCdSnap() end
        local okC, combat = pcall(UnitAffectingCombat, "player")
        S.combatSince = nil
        S.inCombat = okC and Plain(combat) and combat == true or false
        ns.inCombat = S.inCombat
        -- Invalidate zone-specific state before the profile can act on it.
        -- This phase runs even when a fight defers the actual profile read.
        for i = 1, #S.modules do
            local m = S.modules[i]
            if m.BeforeWorld and ActiveFor(m, ClassNow()) then
                local ok, err = pcall(m.BeforeWorld, m)
                if not ok then Fail(m, err) end
            end
        end
        S.RegisterWanted()
        S.Refresh()
        for _, a in pairs(S.anchors) do S.PlaceAnchor(a) end
        Dispatch(event, ...)
        if S.inCombat then
            CombatChange(true, true)
        else
            -- After an update a tile may have another size, and another character may have moved what this one's hangs on.
            ns.UI.Unlock.ReflowDocks()
            ns.UI.WatchScale(S._reflowViewport)
            S.ScheduleOOCSync("world", 0.5)
            SettleProfile()
            if NeedsOOCWatch() then ScheduleOOCWatch() end
        end
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then CombatChange(true); Dispatch(event, ...); return end
    if event == "PLAYER_REGEN_ENABLED" then CombatChange(false); Dispatch(event, ...); return end
    if REFRESH_EVENTS[event] then
        -- A talent saved, a spell learned, gear changed: read again, now or as the fight ends.
        if event ~= "PLAYER_EQUIPMENT_CHANGED" and S.Refresh() then
            local switched = event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "ACTIVE_COMBAT_CONFIG_CHANGED"
                or event == "TRAIT_CONFIG_CREATED"
            if switched or (S.profileMissing and not S.profileWaiting) then SettleProfile(switched) end
        end
    end
    Dispatch(event, ...)
    if not S.inCombat then
        if OOC_SETTLE_ZONE[event] then
            S.ScheduleOOCSync(event == "LOADING_SCREEN_DISABLED" and "loading" or "zone", 0.5)
            if NeedsOOCWatch() then ScheduleOOCWatch() end
        elseif OOC_SETTLE_FAST[event] then
            if event ~= "PLAYER_DEAD" then S.ScheduleOOCSync("state", 0.25) end
            if NeedsOOCWatch() then ScheduleOOCWatch() end
        end
    end
end)

-- The frame's start, as every module's (Core.lua, ns.Start): the lifecycle events must go in; every
-- other event is optional and its absence named where it matters.
ns.Start({
    register = function() return ns.Listen(frame, BOOT) end,
    world = function()
        local handler = frame:GetScript("OnEvent")
        if handler then handler(frame, "PLAYER_ENTERING_WORLD") end
    end,
})
for _, event in ipairs(BOOT) do S.registered[event] = true end

-- Called by each module file as it loads: its events join what is registered, out of combat.
function S.Want(list)
    for event in pairs(list) do wanted[event] = true end
    for _, e in ipairs({ "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE", "SPELLS_CHANGED" }) do wanted[e] = true end
    -- Not as the files load: the start keeps the events and order it always had; they go
    -- in at the world's entry (PLAYER_ENTERING_WORLD above), or at once where the settings stand already and no
    -- fight runs, else as the fight ends.
    if not ns.db then return end
    if Locked() then S.registerPending = true else S.RegisterWanted() end
end

-- ---------------------------------------------------------------------------------------------
-- The player's own lines (Events.lua). Asked as each fight begins: whether any module wants them now.
-- ---------------------------------------------------------------------------------------------
function S.LinesWanted()
    if not ns.db then return false end
    local cards = ns.ProcCardsOn()
    local class = ClassNow()
    for i = 1, #S.modules do
        local m = S.modules[i]
        if m.lines and (cards or m.linesIndependent) and ActiveFor(m, class) then
            local ok, want = pcall(m.lines, m)
            if ok and want then return true end
        end
    end
    return false
end

-- Whether any active line-reading module renders numeric proc cards (and therefore requires DigitsWhy() == nil).
-- Independent modules (Overpower and miss cards) only read event types, never amounts.
function S.LinesNeedDigits()
    if not ns.ProcCardsOn() then return false end
    local class = ClassNow()
    for i = 1, #S.modules do
        local m = S.modules[i]
        if m.lines and not m.linesIndependent and ActiveFor(m, class) then
            local ok, want = pcall(m.lines, m)
            if ok and want then return true end
        end
    end
    return false
end

-- Whether any active independent module wants own combat-log event types
-- (works even with proc cards off or on non-English clients where amount-font reading is off).
function S.LinesIndependentWanted(group)
    if not ns.db then return false end
    local class = ClassNow()
    for i = 1, #S.modules do
        local m = S.modules[i]
        if m.lines and m.linesIndependent and (not group or m.linesIndependent == group) and ActiveFor(m, class) then
            local ok, want = pcall(m.lines, m)
            if ok and want then return true end
        end
    end
    return false
end

-- A typed own line, in a fight: handed to every module that wants lines. text is the game's wrapped
-- line, kept only to be drawn on a card; identity false: readably not the player's own (never passed).
-- spellID: the line's spell where the line is proved the player's at the target; readable: its spell as the
-- line names it, the target unproved, good only to rule the line out.
function S.OnLine(now, event, text, identity, spellID, readable)
    if identity == false or not event then return end
    local class = ClassNow()
    if lineModulesDirty or class ~= lineModulesClass then RebuildLineModules(class) end
    if #lineModules == 0 then return end
    local cards = ns.ProcCardsOn() and ns.specDigitsOn ~= false
    local misses = ns.MissCardsOn()
    for i = 1, #lineModules do
        local m = lineModules[i]
        if (cards or m.linesIndependent) and (misses or m.linesIndependent ~= "miss") then
            local raw
            if not m.linesIndependent then raw = text end
            local ok, err = pcall(m.OnLine, m, now, event, raw, identity, spellID, readable)
            if not ok then Fail(m, err) end
        end
    end
end

-- Why there are no own lines in this fight (Events.lua sets it as the fight begins), nil when there are.
S.linesWhy = "nofight"

-- ---------------------------------------------------------------------------------------------
-- Cards: one more kind beside Windfury's and the seals' (Display.lua, "spec"). payload:
--   title    the caption's word in capitals (English, as the cards' captions are)
--   sub      a short grey text after it
--   color    { r, g, b } of the caption and the edge
--   icon     a texture
--   lines    the player's own lines whose amounts are drawn, each alone ("412 + 287"), never added
--   text     a plain main text where there is no amount ("RESISTED", "+0.9 s")
--   noLog    true where the card says nothing taken from the log, so that it stands without it
--   missCard true for failed interrupts and taunts, independent of proc cards and numeric rendering
-- ---------------------------------------------------------------------------------------------
function S.Card(payload)
    if not ns.CardOn(payload) then return false end
    if payload.lines and #payload.lines > 0 and ns.CaptureLogProof then payload.logProof = ns.CaptureLogProof() end
    ns.Emit("spec", payload)
    -- Whether a card stands now: Display.lua drops one with nothing it can draw (else a sound and "shown" in /hc
    -- check without a card). The addon's own frame, its own shown state.
    local f = payload.frame
    if not (f and f.payload == payload) then return false end
    local ok, shown = pcall(f.IsShown, f)
    return ok and shown == true
end

function S.Sound(key)
    if not ns.db then return end
    if (key == "sndMaelstrom" or key == "sndDeathMark" or key == "sndExtraAttack") and not ns.ProcCardsOn() then return end
    if (key == "sndTankCDExpiring" or key == "sndShieldDown") and not ns.ClassDisplaysOn() then return end
    if key == "sndPull" and ns.db.pullLight == "off" then return end
    if key == "sndPullOpener" and (not ns.db.pullOpener or ns.WarningsOnly()) then return end
    local db = ns.db
    local v = db and db[key]
    if v and v ~= "none" then ns.PlaySoundKey(v) end
end

-- Sounds of the features, on the Sounds page under the class's own section (Options.lua). group: the
-- class's page group ("paladin", "warrior", ...).
function S.SoundRow(row)
    S.sounds[#S.sounds + 1] = row
    if ns.DEFAULTS[row.key] == nil then ns.DEFAULTS[row.key] = "none" end
end

-- Option pages of the features (Options.lua builds them with its own rows). page: { key, group, name,
-- tile, build = function(page, kit) end, sample = function(parent) return frame end, order }.
function S.Page(page)
    S.pages[#S.pages + 1] = page
end

-- Whether the player's class has a tile of a spec feature (module.tile): the Tile look page is then theirs
-- too (Options.lua), and its preview shows the first such page's sample.
function S.HasTiles()
    local class = ClassNow()
    for i = 1, #S.modules do
        local m = S.modules[i]
        if m.tile and ActiveFor(m, class) then return true end
    end
    return false
end
local function SamplePage(key)
    for _, page in ipairs(S.pages) do
        if page.key == key and page.sample then return page end
    end
end
-- The page of the spec the talents say (Intro.lua), or of a tile that is of use before its main talent is learned. The menu, the
-- guide and the search go by it: changing a display must never change which spec the menu says the player has. Only a ranged
-- hunter with Expose Prey picks between two tiles that way (Intro.lua).
function S.PlayerPage()
    local own = ns.Intro and ns.Intro.SpecPage and ns.Intro.SpecPage()
    if own then return own end
    local class = ns.PlayerClass() or S.class
    if class == "DRUID" and S.Has("moonkinForm") then return "balance" end
    if class == "PALADIN" and (ns.PaladinRetDps() or S.Has("sealOfCommand")) then return "seals" end
    if class == "MAGE" and S.Has("improvedScorch") then return "mageFire" end
end
-- The player's own tile, for the Tile look page: that of all abilities where it is on, else the played spec's, switched on or
-- off, else the first of the class that a fight shows, else the first there is.
local TILE_PAGE = { armsTile = "arms", furyTile = "fury", warriorTankTile = "warriorTanking", feralTile = "feral",
    bearTankTile = "druidTanking", balanceTile = "balance", healDruidTile = "healDruid", ["@twist"] = "seals", retShockTile = "seals",
    protShield = "prot", protTaunt = "prot", healPaladinTile = "healPaladin",
    enhTile = "reminders", eleTile = "elemental", healShamanTile = "healShaman", priestShadowTile = "priestShadow", healPriestTile = "healPriest",
    rogueAssaTile = "rogueAssa", rogueCombatTile = "rogueCombat", rogueSubTile = "rogueSub", hunterWeave = "hunter", hunterHawk = "hunterBM",
    hunterSniper = "hunterMM", mageArcane = "mageArcane", mageFire = "mageFire", mageFrost = "mageFrost", wlAffTile = "wlAff",
    wlDemoTile = "wlDemo", wlDestroTile = "wlDestro" }
function S.TilePage()
    local class = ns.PlayerClass() or S.class
    if ns.AbilityCard and ns.AbilityCard.Chosen(class) then
        local page = SamplePage("abilityCard")
        if page then return page end
    end
    local key = S.PlayerPage()
    for _, tile in ipairs(not key and S.MAIN_TILES[class] or {}) do
        if not key and S.MainStands(tile) then key = TILE_PAGE[tile] end
    end
    if class == "SHAMAN" and (not key or key == "reminders") then return { key = "enhancement", sample = ns.Enhancement.Sample } end
    local own = SamplePage(key)
    if own then return own end
    local group = type(class) == "string" and class:lower() or nil
    local first   -- in the menu's order
    for _, page in ipairs(S.pages) do
        if page.sample and page.module and page.module.tile and S.Active(page.module)
            and (not group or not page.group or page.group == group) and (not first or (page.order or 50) < (first.order or 50)) then
            first = page
        end
    end
    return first
end

-- ---------------------------------------------------------------------------------------------
-- Movable anchors: every tile and the warnings have one, saved as <key>X/<key>Y from the screen's
-- middle in the tile look's units (as the twist tile, Core.lua ns.TwistUnits), scaled with the tile
-- look's size, dragged while the frames are unlocked (Core.lua, ns.SetUnlocked).
-- ---------------------------------------------------------------------------------------------
-- One main place per class, so that a change of spec never suddenly lays something over something else.
-- The main tile of every spec of a class stands at the class's one place: moved in one spec, it stands there in all,
-- and what a class shows in every spec keeps its place by it. A paladin's main place is the twist tile's own (tx/ty);
-- every other class has main<CLASS>X/Y. Where two main tiles of a class stand at once (a hybrid's talents), each
-- later one stands under the ones before it, in the order listed here. A tile that belongs with a main tile (the
-- Protection taunt tile, LOW MANA) is kept as an offset from the main place (<key>DX/DY)
-- and moves with it.
S.MAIN_TILES = {
    PALADIN = { "@twist", "retShockTile", "protShield", "healPaladinTile" },
    WARRIOR = { "armsTile", "furyTile", "warriorTankTile" },
    DRUID   = { "feralTile", "bearTankTile", "balanceTile", "healDruidTile" },
    ROGUE   = { "rogueAssaTile", "rogueCombatTile", "rogueSubTile" },
    HUNTER  = { "hunterWeave", "hunterHawk", "hunterSniper" },
    SHAMAN  = { "enhTile", "eleTile", "healShamanTile" },
    MAGE    = { "mageArcane", "mageFire", "mageFrost" },
    WARLOCK = { "wlAffTile", "wlDemoTile", "wlDestroTile" },
    PRIEST  = { "priestShadowTile", "healPriestTile" },
}
-- The tiles kept by their main tile: class, and their default offset from the main place.
-- Nothing under the main row (under it players keep their own frames, the Cooldown Manager among them): the
-- Protection taunt tile left of the shield row, at its height (seal and taunt tile left,
-- Redoubt and Reckoning right), LOW MANA right of Redoubt and Reckoning.
S.REL_TILES = {
    -- [4]: the offset across where the side tiles stand left of the main tile (tileSideDock "left": Redoubt and
    -- Reckoning, 72 wide, where the seal stood), while the player has not moved the tile himself.
    protTaunt = { "PALADIN", -212, 0, -228 },   -- its right edge 12 left of the seal's (-158 at 100 %)
    protMana  = { "PALADIN", 236, -10 },  -- right of Redoubt and Reckoning (their edge 174), over the target frame
}
S.MAIN_X, S.MAIN_Y = 0, -190     -- a class's main place where none is saved (a paladin's: the twist tile's tx/ty, 0/-190)
-- Every class's main tile at one height (a shaman's reminders stand in a column left of it, Reminders.lua).
S.MAIN_Y_OF = {}
S.MAIN_GAP = 10                  -- between two main tiles of one class standing at once
local mainOf = {}                -- anchor key -> { class, order }
for class, list in pairs(S.MAIN_TILES) do
    for i, key in ipairs(list) do mainOf[key] = { class = class, order = i } end
    if class ~= "PALADIN" then
        ns.DEFAULTS["main" .. class .. "X"], ns.DEFAULTS["main" .. class .. "Y"] = S.MAIN_X, S.MAIN_Y_OF[class] or S.MAIN_Y
    end
    ns.DEFAULTS["mainSet" .. class] = false   -- the one move of a player's own places onto the main place, done
end

function S.MainKeys(class)
    if class == "PALADIN" then return "tx", "ty" end
    return "main" .. class .. "X", "main" .. class .. "Y"
end
-- Whether an anchor is the tile of a class (the twist tile and the ability card as well).
function S.IsMainTile(key) return key == "abilityCardTile" or mainOf[key] ~= nil end
-- What a frame hangs on (db.anchorDocks) is saved by its key. A class's tiles and its Ability Card stand at one place, which hangs
-- on one thing, whichever of them is there: saved by the place's name, with the tile that was put there (tile).
function S.DockName(key)
    local class = mainOf[key] and mainOf[key].class or key == "abilityCardTile" and (S.class or ns.PlayerClass())
    return class and "main" .. class or key
end
function S.DockClass(name) return S.DockName(name):match("^main(%u+)$") end

function S.Anchor(key, label, x, y, w, h)
    ns.DEFAULTS[key .. "X"] = ns.DEFAULTS[key .. "X"] or x
    ns.DEFAULTS[key .. "Y"] = ns.DEFAULTS[key .. "Y"] or y
    local a = { key = key, label = label, w = w or 120, h = h or 40 }
    local main, rel = mainOf[key], S.REL_TILES[key]
    if main then a.mainClass, a.mainOrder = main.class, main.order end
    a.routine = main ~= nil or key == "protTaunt"
    if rel then
        a.relClass = rel[1]
        ns.DEFAULTS[key .. "DX"], ns.DEFAULTS[key .. "DY"] = rel[2], rel[3]
    end
    S.anchors[key] = a
    S.positionKeys, S.positionCount = nil, nil
    return a
end

local function MainClassOf(a)
    if not a then return nil end
    return a.mainClass or (a.mainAllClasses and S.class or nil)
end

function S.UnifiedCardOwns(key)
    if not key or key == "abilityCardTile" then return false end
    return ns.AbilityCard ~= nil and ns.AbilityCard.OwnsAnchor ~= nil and ns.AbilityCard.OwnsAnchor(key) == true
end

-- Whether a class's main tile is on: its module of the player's class and active, and the tile switched on. "@twist" is the
-- paladin's twist tile (Core.lua ns.TwistOn).
local function MainOn(key)
    if not ns.ClassDisplaysOn() then return false end
    if key == "@twist" then return ns.sealClass == true and ns.TwistOn ~= nil and ns.TwistOn() == true end
    local a = S.anchors[key]
    if not a then return false end
    local mine = a.module == nil or S.Active(a.module)
    if not mine then return false end
    if a.enabled == nil then return true end
    local ok, on = pcall(a.enabled)
    return ok and on == true
end
-- Whether it stands now, shown in a fight or as the unlocked sample: the Ability Card may have its place.
local function MainStands(key) return not S.UnifiedCardOwns(key) and MainOn(key) end
S.MainStands = MainStands
-- Saved under one name for all, but only these classes ever see it. The last four are no anchors (Hammer.lua, Reminders.lua).
S.SEEN_BY = { pullOpener = "DRUID HUNTER MAGE PRIEST SHAMAN WARLOCK", raidMana = "DRUID MAGE SHAMAN",
    meleeRange = "DRUID HUNTER PALADIN ROGUE SHAMAN WARRIOR", shamanReminders = "SHAMAN", wfCoverage = "SHAMAN", shamanShield = "SHAMAN" }
function S.SeenBy(name, class)
    local a, by = S.anchors[name], S.SEEN_BY[name]
    if by then return by:find(class, 1, true) ~= nil end
    local of = a and (a.relClass or a.module and a.module.classes)
    if type(of) == "table" then return of[class] == true end
    return of == nil or of == class
end
-- The frame there is for a dock's name or its target: of a class's place the tile asked for (tile, or the target itself) while it
-- stands, else the one that does. None for what is another class's, and none for a card that is off: nothing hangs on that.
function S.DockedFrame(name, tile)
    local class = S.DockClass(name)
    if not class then return S.SeenBy(name, ns.PlayerClass() or S.class or "-") and name or nil end
    local card = ns.AbilityCard ~= nil and ns.AbilityCard.Chosen()
    if class ~= S.class or name == "abilityCardTile" and not card then return nil end
    local want = tile or name
    if want == "abilityCardTile" and card or MainStands(want) then return want end
    if card then return "abilityCardTile" end
    for _, key in ipairs(S.MAIN_TILES[class]) do if MainStands(key) then return key end end
    return mainOf[want] and want or S.MAIN_TILES[class][1]   -- paused, none of them does
end
-- The tile of that options page that is on, also with the Ability Card in its place; nil where none is.
function S.PageTile(page)
    for key, at in pairs(TILE_PAGE) do if at == page and MainOn(key) then return key end end
end

local function MainHeight(key)
    if key == "@twist" then
        local okS, _, h = pcall(function() return ns.Twist.Size() end)
        return (okS and type(h) == "number" and h > 0) and h or S.TILE.H
    end
    local a = S.anchors[key]
    return a and a.h or S.TILE.H
end

-- A player's own place, moved before there was a main place, becomes the class's main place once: the first main tile
-- of the class (in the list's order) the player had moved; a paladin's twist place where it was moved stays.
function S.AdoptMain(class)
    local db = ns.db
    if not (db and class and S.MAIN_TILES[class]) or db["mainSet" .. class] == true then return end
    db["mainSet" .. class] = true
    local kx, ky = S.MainKeys(class)
    -- A paladin's twist place moved by hand is the main place already: no other tile's place is taken for it, but the
    -- kept tiles' own places below still are.
    local twistMoved = class == "PALADIN" and (db.tx ~= ns.DEFAULTS.tx or db.ty ~= ns.DEFAULTS.ty)
    local mx, my
    for _, key in ipairs(twistMoved and {} or S.MAIN_TILES[class]) do
        local x, y = db[key .. "X"], db[key .. "Y"]
        -- A paladin's tile drawn onto the twist tile's old place (0/-135, give or take a few) was put there to stand with
        -- the twist tile: it follows the main place as the twist tile does.
        local byTwist = class == "PALADIN" and type(x) == "number" and type(y) == "number"
            and math.abs(x - 0) <= 12 and math.abs(y - (-135)) <= 12
        if key ~= "@twist" and type(x) == "number" and type(y) == "number" and not byTwist
            and (x ~= ns.DEFAULTS[key .. "X"] or y ~= ns.DEFAULTS[key .. "Y"]) then
            mx, my = x, y
            break
        end
    end
    -- The tiles kept by a main tile: where the player had moved them, the same place as an offset.
    local bx, by = mx or db[kx] or 0, my or db[ky] or 0
    for key, rel in pairs(S.REL_TILES) do
        if rel[1] == class then
            local x, y = db[key .. "X"], db[key .. "Y"]
            if type(x) == "number" and type(y) == "number" and (x ~= ns.DEFAULTS[key .. "X"] or y ~= ns.DEFAULTS[key .. "Y"]) then
                local ax, ay = S.RelativeOrigin(S.anchors[key], bx, by)
                db[key .. "DX"], db[key .. "DY"] = x - ax, y - ay
            end
        end
    end
    if mx then db[kx], db[ky] = mx, my end
end

local function TwistDepth()
    -- SampleExtent counts the entire footer, including the TWIST / SWING plaque.
    if not (ns.Twist and ns.Twist.SampleExtent) then return 0 end
    local _, _, _, bottom = ns.Twist.SampleExtent("build", true)
    return bottom
end

-- Reserve attached rows even before they light up. Avoid bottomExtra here:
-- the position of an independent chip is derived from this very stack.
local function LayoutMainY(class)
    local y = ns.LayoutY(ns.TwistScale())
    local previous
    for _, key in ipairs(S.MAIN_TILES[class] or {}) do
        if MainStands(key) then
            local a, h = S.anchors[key], MainHeight(key)
            if previous then
                y = y + (previous + h) / 2 + S.MAIN_GAP
            end
            if key == "@twist" then y = y + TwistDepth()
            elseif a and a.attachedDepth then y = y + a.attachedDepth() end
            previous = h
        end
    end
    if class == S.class and MainStands("abilityCardTile") then
        local h = MainHeight("abilityCardTile")
        if previous then y = y + (previous + h) / 2 + S.MAIN_GAP end
        if S.GlowKind and S.GlowKind() == "proc" then
            y = y + math.ceil(0.2 * h)
        end
        previous = h
    end
    return y + math.max(0, (previous or 0) / 2 - 20)
end

local function UntouchedPos(kx, ky, key)
    if ns.LayoutAuto(kx, ky, key) then return true end
    local db = ns.db
    if not (db and ns.FRESH and not ns.LayoutDocked(key)) then return false end
    local x, y = ns.FRESH[kx], ns.FRESH[ky]
    if not (x and y and db[kx] and db[ky]) then return false end
    if db[kx] == x and db[ky] == y then return true end
    -- A size edit changes the saved units of a fresh position. It must
    -- still leave room for the Ability Card, also after a setup import.
    local a = S.anchors[key]
    local size = ns.GlobalScale() * (db[a and a.scaleKey or "twistScale"] or 1)
    return math.abs(db[kx] * size - x) < .005 and math.abs(db[ky] * size - y) < .005
end

-- What was put somewhere by hand is drawn wholly on the screen, with all that hangs on it, wherever its numbers say: bigger than it
-- was, from a wider screen's setup or with more fields. The numbers stay, so that it goes back as soon as there is room.
-- name: a dock's (S.DockName); x, y: its middle; l, r, t, b: how far it reaches from there. All of it in screen units.
-- fits: it makes itself small enough to be on the screen where it stands (S.FitsItself).
S.moved = {}
function S.KeepIn(name, x, y, l, r, t, b, fits)
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    if not (Plain(w) and Plain(h) and type(w) == "number" and type(h) == "number" and w >= 480 and h >= 320) then return x, y end
    l, r, t, b = ns.UI.Unlock.Reach(name, l, r, t, b, fits)
    local toX, toY = math.max(l - w / 2, math.min(w / 2 - r, x)), math.max(b - h / 2, math.min(h / 2 - t, y))
    if l + r > w then toX = (l - r) / 2 end
    if t + b > h then toY = (b - t) / 2 end
    S.moved[name] = toX ~= x or toY ~= y   -- for /hc check
    return toX, toY
end
-- For /hc check: the frames that stand elsewhere than they were put.
function S.MovedIn()
    local out = {}
    for name, on in pairs(S.moved) do if on then out[#out + 1] = name end end
    table.sort(out)
    return #out > 0 and table.concat(out, ",") or "none"
end
-- What stands at a class's place, one tile under the other and those at their side, or one tile there: its box from the place's
-- middle, and its scale.
function S.MainBox(class, tile)
    local x0, y0, x1, y1, scale, was = 0, 0, 0, 0, ns.TwistScale(), S.keeping
    local function Box(x, y, w, h)
        if y0 == y1 then x0, y0, x1, y1 = x - w, y - h, x + w, y + h
        else x0, y0, x1, y1 = math.min(x0, x - w), math.min(y0, y - h), math.max(x1, x + w), math.max(y1, y + h) end
    end
    local function Take(key)
        local a, drop = S.anchors[key], 0
        local w, h = ns.Twist.Size()   -- the twist tile's, which is no anchor
        if a then w, h, scale, drop = a.w, a.h, S.AnchorScale(a), S.PlaceDrop(a) end
        local left, right, top = 0, 0, 0
        if class == "PALADIN" then left, right, top = ns.Twist.Beside(key) end
        Box((right - left) / 2 * scale, (top / 2 - drop) * scale, (w + left + right) / 2 * scale, (h + top) / 2 * scale)
    end
    S.keeping = true   -- what a tile drops asks for the place itself
    local ok, err = pcall(function()
        if tile then return Take(tile) end
        for _, key in ipairs(S.MAIN_TILES[class]) do if MainStands(key) then Take(key) end end
        if MainStands("abilityCardTile") then Take("abilityCardTile") end
        if y0 == y1 then for _, key in ipairs(S.MAIN_TILES[class]) do Take(key) end end   -- none for now
        local atX, atY = S.MainPlace(class)
        for key, rel in pairs(S.REL_TILES) do
            local a = S.anchors[key]
            -- One the player has moved is for itself.
            if rel[1] == class and MainStands(key) and ns.LayoutAuto(key .. "DX", key .. "DY", key) then
                local x, y = S.SavedPlace(a)
                local size = S.AnchorScale(a)
                Box(ns.TwistUnits(x) * size - ns.TwistUnits(atX) * scale, ns.TwistUnits(y) * size - ns.TwistUnits(atY) * scale, a.w / 2 * size, a.h / 2 * size)
            end
        end
    end)
    S.keeping = was
    if not ok then Fail({ key = "anchor" }, err) end
    return x0, y0, x1, y1, scale
end
-- In saved units.
function S.KeepMain(class, x, y)
    if S.keeping or ns.LayoutAuto(S.MainKeys(class)) and not ns.LayoutDocked(S.MAIN_TILES[class][1]) then return x, y end
    local x0, y0, x1, y1, scale = S.MainBox(class)
    local atX, atY = ns.TwistUnits(x) * scale, ns.TwistUnits(y) * scale
    local toX, toY = S.KeepIn("main" .. class, atX, atY, -x0, x1, y1, -y0)
    if toX ~= atX then x = toX / scale * ns.TWIST_BASE end
    if toY ~= atY then y = toY / scale * ns.TWIST_BASE end
    return x, y
end

-- The class's main place, in saved units. Whoever asks first after an update takes the player's own place over first
-- (S.AdoptMain): the twist tile and the holy row as well as the anchors.
-- readOnly: /hc check's look, which writes nothing.
function S.MainPlace(class, readOnly)
    if not (readOnly or S.keeping) and ns.db and class and ns.db["mainSet" .. class] ~= true then S.AdoptMain(class) end
    local db = ns.db or {}
    local kx, ky = S.MainKeys(class)
    local x, y = db[kx], db[ky]
    if type(x) ~= "number" then x = (class == "PALADIN") and (ns.DEFAULTS.tx or 0) or S.MAIN_X end
    if type(y) ~= "number" then y = (class == "PALADIN") and (ns.DEFAULTS.ty or -190) or (S.MAIN_Y_OF[class] or S.MAIN_Y) end
    local first = (S.MAIN_TILES[class] or {})[1]
    if ns.LayoutAuto(kx, ky) then
        local docked = ns.LayoutDocked(first)
        for key, rel in pairs(S.REL_TILES) do
            if rel[1] == class and ns.LayoutDocked(key) then docked = true; break end
        end
        if not docked then y = LayoutMainY(class) end
    elseif class == "PALADIN" and S.class == "PALADIN" and MainStands("abilityCardTile")
        and UntouchedPos(kx, ky, "abilityCardTile") then
        y = math.max(y, LayoutMainY(class))
    end
    if class == S.class then return S.KeepMain(class, x, y) end
    return x, y
end

-- How far under the main place a main tile's middle stands, in the tiles' units: none for the first that stands, under
-- the ones before it for a later one.
function S.MainDrop(key)
    if key == "abilityCardTile" then
        if S.class == "PALADIN" and MainStands("@twist") then
            local h = MainHeight("@twist")
            local drop = h / 2 + S.MAIN_GAP + (UntouchedPos("tx", "ty", "@twist") and TwistDepth() or 0)
            return drop + MainHeight("abilityCardTile") / 2
        end
        return 0
    end
    local m = mainOf[key]
    if not m then return 0 end
    local list = S.MAIN_TILES[m.class]
    local drop, before = 0, nil
    for i = 1, m.order - 1 do
        local k = list[i]
        if MainStands(k) then
            local h = MainHeight(k)
            if before == nil then drop = h / 2 else drop = drop + h end
            drop = drop + S.MAIN_GAP
            local ba = S.anchors[k]
            if k == "@twist" and ns.LayoutAuto("tx", "ty", k) then
                drop = drop + TwistDepth()
            elseif ba and ba.bottomExtra then
                local ok, v = pcall(ba.bottomExtra)
                if ok and type(v) == "number" and v > 0 then drop = drop + v end
            end
            before = k
        end
    end
    if before == nil then return 0 end
    return drop + MainHeight(key) / 2
end

-- A warning row can remain active when its main tile is muted.
local function HasChipRow(class, owner)
    for _, chip in ipairs(S.chipAnchors[class] or {}) do
        local a = chip.anchor
        if a and a.chipOwnerKey == owner and (not a.enabled or a.enabled()) then
            return true
        end
    end
    return false
end

-- Leave 4 units under the placement toolbar (108 high).
-- Use the same positions while playing so entering the editor never moves a cue.
function S.AutoTop(height)
    if Plain(height) and type(height) == "number" and height >= 320 then
        return height / 2 - ns.UI.ToolbarInset(height) - 112
    end
end

local function RealCeiling(card)
    local top = S.AutoTop(UIParent:GetHeight())
    if top then return math.floor(top / S.AnchorScale(card) - card.h / 2) end
end

-- What a main tile drops from its place. In the older layout its foot stays where it was: the card is taller than the row
-- those places were made for, and grows upward, not onto the hints under it. (Holy Shock's stands where the
-- seal's display does, at the twist tile's place; the automatic layout counts the height itself.)
function S.PlaceDrop(a)
    local lift = (ns.db and ns.db.layoutV3 or a.key == "retShockTile") and 0 or (S.CARD.H - S.TILE.H) / 2
    return S.MainDrop(a.key) - lift
end

-- Where an anchor's middle stands, in saved units (x, y) and the extra drop in the tiles' units.
local AnchorPlace
-- LOW MANA uses the warning scale. Its origin stays in the original
-- units even when the main tile is drawn at a different base size.
function S.RelativeOrigin(a, x, y)
    if a and a.scaleKey then return x * ns.TILE_BASE, y * ns.TILE_BASE end
    return x, y
end

function S.SavedPlace(a)
    local db = ns.db or {}
    local mc = MainClassOf(a)
    if mc then
        local x, y = S.MainPlace(mc)
        return x, y, S.PlaceDrop(a)
    end
    if a.relClass then
        local x, y = S.RelativeOrigin(a, S.MainPlace(a.relClass))
        local dx = db[a.key .. "DX"] or 0
        local rel = S.REL_TILES[a.key]
        if rel and rel[4] and dx == rel[2] and S.SideDockMode("protAurasDock") == "left" then dx = rel[4] end
        if a.key == "protMana" and rel and dx == rel[2] and S.class == "PALADIN" and MainStands("abilityCardTile") then
            local acRow = S.anchors.abilityCardTile
            local acW = ns.AbilityCard and ns.AbilityCard.Size and ns.AbilityCard.Size("PALADIN") or (acRow and acRow.w) or 0
            local glowPad = S.GlowRoom and S.GlowRoom(S.CARD.FIELD) or 0
            local acScale = acRow and S.AnchorScale(acRow) or ns.TwistScale()
            local manaScale = S.AnchorScale(a)
            local need = (acW / 2 + glowPad) * (acScale / manaScale) + (a.w or 104) / 2 + 12 / manaScale
            dx = math.max(dx, math.ceil(need))
        end
        return x + dx, y + (db[a.key .. "DY"] or 0), 0
    end
    local x, y = db[a.key .. "X"] or 0, db[a.key .. "Y"] or 0
    if ns.LayoutAuto(a.key .. "X", a.key .. "Y", a.key) then
        if a.chipClass then
            y = LayoutMainY(a.chipClass) + 44
            -- Hybrid builds can explicitly enable several owners sharing the same
            -- horizontal chip positions. Keep each owner's hints in a separate row.
            if a.chipOwnerKey then
                for _, owner in ipairs(S.MAIN_TILES[a.chipClass] or {}) do
                    if owner == a.chipOwnerKey then break end
                    if HasChipRow(a.chipClass, owner) then y = y + S.TILE.TAG_H + S.CHIP_GAP end
                end
            end
            if a.key == "roguePoison" or a.key == "rogueHemo" then x = -92
            elseif a.key == "rogueRupture" then x = 92 end
            return x, y, 0
        elseif a.key == "tankCDs" then
            local tankScale = S.AnchorScale(a)
            y = math.max(y, ns.LayoutY(tankScale) + 68)
            if MainStands("abilityCardTile") then
                local acRow = S.anchors.abilityCardTile
                local kx, ky = S.MainKeys(S.class)
                if acRow and UntouchedPos(kx, ky, "abilityCardTile") then
                    local _, acH = acRow.w, acRow.h
                    if ns.AbilityCard and ns.AbilityCard.Size then _, acH = ns.AbilityCard.Size(S.class) end
                    local acScale = S.AnchorScale(acRow)
                    local glowPad = (S.GlowKind and S.GlowKind() == "proc") and math.ceil(0.2 * acH) or 0
                    local _, sy, drop = AnchorPlace(acRow)
                    local acTop = (sy - drop + acH / 2 + glowPad) * acScale
                    y = math.max(y, math.ceil((acTop + 8) / tankScale + a.h / 2))
                end
            end
        elseif a.key == "pullOpener" then
            local scale, timer, card = S.AnchorScale(a), S.anchors.combatTimer, S.anchors.realLoot
            y = math.max(y, ns.LayoutY(scale) + 160)
            local ceiling = S.AutoTop(UIParent:GetHeight())
            if timer and db.combatTimer and ns.LayoutAuto("combatTimerX", "combatTimerY", timer.key) then
                local _, timerY = AnchorPlace(timer)
                ceiling = (timerY - timer.h / 2) * S.AnchorScale(timer) - 4
            elseif card and db.realLoot ~= false and ns.LayoutAuto("realLootX", "realLootY", card.key) then
                local _, cardY = AnchorPlace(card)
                ceiling = (cardY - card.h / 2) * S.AnchorScale(card) - 4
            end
            if ceiling then y = math.min(y, math.floor(ceiling / scale - a.h / 2)) end
        elseif a.key == "endgameProc" and S.MAIN_TILES[S.class] then
            -- The shield auras and the scorch timer reach the gear column when the CDM floor
            -- pushes the main row up. Only untouched defaults can follow that row.
            local gearScale = S.AnchorScale(a)
            local gearLeft = (x - a.w / 2) * gearScale - 4
            local kx, ky = S.MainKeys(S.class)
            for _, key in ipairs(S.MAIN_TILES[S.class]) do
                local row = S.anchors[key]
                if (key == "protShield"
                    or (row and row.w / 2 * S.AnchorScale(row) > gearLeft)
                    or (row and row.gearReach and row.gearReach(row) * S.AnchorScale(row) > gearLeft))
                    and ns.LayoutAuto(kx, ky, key) and MainStands(key) then
                    local _, sy, drop = AnchorPlace(row)
                    local top = (sy - drop + row.h / 2) * S.AnchorScale(row)
                    y = math.max(y, math.ceil((top + 8) / gearScale + a.h / 2))
                end
            end
            -- The twist tile's row: Vengeance at its right.
            if S.class == "PALADIN" and ns.TwistJudge and ns.RetShock and ns.RetShock.TwistDocked() then
                local reach, top = ns.TwistJudge.Reach()
                if reach > gearLeft then y = math.max(y, math.ceil((top + 8) / gearScale + a.h / 2)) end
            end
            -- A free side field can also reach the gear column at large HUD sizes.
            for _, side in ipairs(S.sideAnchors) do
                if S.Active(side.module) and (S.SideDockMode(side) == "free"
                    or (side.key == "mageScorchDock" and side.noHost()))
                    and ns.LayoutAuto(side.key .. "X", side.key .. "Y", side.key) and side.sideWanted() then
                    local sx, sy = AnchorPlace(side)
                    local scale = S.AnchorScale(side)
                    if (sx + side.w / 2) * scale > gearLeft then
                        y = math.max(y, math.ceil(((sy + side.h / 2) * scale + 8) / gearScale + a.h / 2))
                    end
                end
            end
            -- Gear can stay visible while the class row is muted. Keep its
            -- clearance, including free side fields, across gear scale changes.
            if not ns.ClassDisplaysOn() and a._classClearance then
                y = math.max(y, math.ceil(a._classClearance / gearScale + a.h / 2))
            end
        elseif a.AutoPlace then
            x, y = a.AutoPlace(x, y)
        elseif a.key == "combatTimer" then
            local scale, card = S.AnchorScale(a), S.anchors.realLoot
            y = math.floor(y / scale)
            if card and db.realLoot ~= false and ns.LayoutAuto("realLootX", "realLootY", card.key) then
                local ceiling = RealCeiling(card)
                if ceiling then
                    local bottom = (ceiling - card.h / 2) * S.AnchorScale(card)
                    y = math.min(y, math.floor((bottom - 10) / scale - a.h / 2))
                end
            end
        elseif a.key == "realLoot" then
            y = math.min(y, math.ceil(y / S.AnchorScale(a)), RealCeiling(a) or y)
            local timer, opener = S.anchors.combatTimer, S.anchors.pullOpener
            if timer and db.combatTimer and ns.LayoutAuto("combatTimerX", "combatTimerY", timer.key) then
                local _, timerY = AnchorPlace(timer)
                local timerTop = (timerY + timer.h / 2) * S.AnchorScale(timer)
                y = math.max(y, math.ceil((timerTop + 10) / S.AnchorScale(a) + a.h / 2))
            elseif opener and ns.LayoutAuto("pullOpenerX", "pullOpenerY", opener.key) and opener.enabled() then
                -- Without a clock between them the card is the only ceiling for the banner.
                local bottom = opener.h * S.AnchorScale(opener) + 8
                y = math.max(y, math.ceil(bottom / S.AnchorScale(a) + a.h / 2))
            end
        elseif a.key == "specHint" or a.key == "raidMana" then
            -- The longest active notice sets the right clearance; keep four units beside the gear procs.
            local scale, width = S.AnchorScale(a), UIParent:GetWidth()
            local hint = S.anchors.specHint
            local maxW = S.WarnStackWidth and S.WarnStackWidth() or 176
            if Plain(width) and type(width) == "number" and width >= 480 then
                -- Room for three signets where the screen has it, for two in any case.
                local fit, unit = math.floor((width / 2 - 4) / scale - maxW), ns.GlobalScale() / scale
                x = x + math.max(math.min(265, fit), math.min(math.ceil(259 * unit), fit), math.ceil(221 * unit)) - 265
            end
            if a == hint then
                local minY = math.ceil(-207 / scale + a.h / 2 + S.HintExtra())
                local ceilY = S.WarnCeiling and S.WarnCeiling()
                local units = S.WarnColumnUnits and S.WarnColumnUnits() or (a.h + S.HINT.GAP + S.HINT.H)
                if ceilY and (y + units - a.h / 2) * scale > ceilY then
                    y = minY
                else
                    y = math.max(y, minY)
                end
            elseif hint and ns.LayoutAuto("specHintX", "specHintY", hint.key) then
                local _, hy = AnchorPlace(hint)
                y = math.max(y, hy + hint.h / 2 + S.HINT.GAP + a.h / 2)
            end
        end
    end
    -- Wide Ability Card clearance for untouched Buff Timers (DEFAULTS & FRESH) and free Paladin Holy Spells.
    if a.key == "endgameProc" and UntouchedPos("endgameProcX", "endgameProcY", "endgameProc") then
        local gearScale = S.AnchorScale(a)
        local gearLeft = (x - a.w / 2) * gearScale - 4
        if MainStands("abilityCardTile") then
            local acRow = S.anchors.abilityCardTile
            local kx, ky = S.MainKeys(S.class)
            if acRow and UntouchedPos(kx, ky, "abilityCardTile") then
                local acW, acH = acRow.w, acRow.h
                if ns.AbilityCard and ns.AbilityCard.Size then acW, acH = ns.AbilityCard.Size(S.class) end
                local glowPad = S.GlowRoom and S.GlowRoom(S.CARD.FIELD) or 0
                if (acW / 2 + glowPad) * S.AnchorScale(acRow) > gearLeft then
                    local _, sy, drop = AnchorPlace(acRow)
                    local top = (sy - drop + acH / 2 + glowPad) * S.AnchorScale(acRow)
                    y = math.max(y, math.ceil((top + 8) / gearScale + a.h / 2))
                end
            end
        end
        -- Also clear right-reaching class hint chips (e.g. wlSfFire, rogueRupture) at 110-150% scale.
        local chips = S.chipAnchors and S.chipAnchors[S.class]
        if chips then
            for i = 1, #chips do
                local ca = chips[i].anchor
                if ca and ca.chipClass == S.class and (not ca.module or S.Active(ca.module)) then
                    local cx, cy, cdrop = AnchorPlace(ca)
                    local cScale = S.AnchorScale(ca)
                    local cRight = (cx + (ca.w or 80) / 2) * cScale
                    if cRight > gearLeft then
                        local cTop = (cy - (cdrop or 0) + (ca.h or 24) / 2) * cScale
                        local cBot = (cy - (cdrop or 0) - (ca.h or 24) / 2) * cScale
                        local gBot = (y - a.h / 2) * gearScale
                        local gTop = (y + a.h / 2) * gearScale
                        if gBot < cTop + 6 and gTop > cBot - 6 then
                            y = math.max(y, math.ceil((cTop + 6) / gearScale + a.h / 2))
                        end
                    end
                end
            end
        end
    elseif a.key == "holySpellsDock" and S.class == "PALADIN" and MainStands("abilityCardTile")
        and UntouchedPos("holySpellsDockX", "holySpellsDockY", "holySpellsDock") then
        local acRow = S.anchors.abilityCardTile
        if acRow then
            local acW, acH = acRow.w, acRow.h
            if ns.AbilityCard and ns.AbilityCard.Size then acW, acH = ns.AbilityCard.Size("PALADIN") end
            local _, acY, acDrop = AnchorPlace(acRow)
            local acScale, hScale = S.AnchorScale(acRow), S.AnchorScale(a)
            local glowPad = S.GlowRoom and S.GlowRoom(S.CARD.FIELD) or 0
            local acTop = (acY - acDrop + acH / 2 + glowPad) * acScale
            local acBot = (acY - acDrop - acH / 2 - glowPad) * acScale
            local hTop = (y + a.h / 2) * hScale
            local hBot = (y - a.h / 2) * hScale
            if hBot < acTop + 4 and hTop > acBot - 4 then
                local acLeft = -(acW / 2 + glowPad) * acScale
                if ns.Twist and ns.Twist.SealLeftWidth and not ns.TwistOn() then
                    acLeft = acLeft - (ns.Twist.SealLeftWidth() or 0) * acScale
                end
                local hRight = (x + a.w / 2) * hScale
                if hRight > acLeft - 8 then
                    x = math.min(x, math.floor((acLeft - 8) / hScale - a.w / 2))
                end
            end
        end
    elseif (a.key == "specHint" or a.key == "raidMana") and UntouchedPos(a.key .. "X", a.key .. "Y", a.key)
        and MainStands("abilityCardTile") then
        local acRow = S.anchors.abilityCardTile
        local kx, ky = S.MainKeys(S.class)
        if acRow and UntouchedPos(kx, ky, "abilityCardTile") then
            local acW, acH = acRow.w, acRow.h
            if ns.AbilityCard and ns.AbilityCard.Size then acW, acH = ns.AbilityCard.Size(S.class) end
            local glowPad = S.GlowRoom and S.GlowRoom(S.CARD.FIELD) or 0
            local acScale = S.AnchorScale(acRow)
            local acRight = (acW / 2 + glowPad) * acScale
            local wScale = S.AnchorScale(a)
            local warnLeft = (x - a.w / 2) * wScale - 4
            if acRight > warnLeft then
                local wantX = math.ceil((acRight + 8) / wScale + a.w / 2)
                local width = UIParent:GetWidth()
                local maxW = S.WarnStackWidth and S.WarnStackWidth() or a.w
                local maxX = (Plain(width) and type(width) == "number" and width >= 480)
                    and math.floor((width / 2 - 4) / wScale - maxW + a.w / 2) or wantX
                if wantX <= maxX then
                    x = math.max(x, wantX)
                elseif a.key == "specHint" then
                    local _, sy, drop = AnchorPlace(acRow)
                    local acTop = (sy - drop + acH / 2 + glowPad) * acScale
                    y = math.max(y, math.ceil((acTop + 8) / wScale + a.h / 2))
                end
            end
        end
    end
    local drop = 0
    if a.chipOwnerKey then
        local defX, defY = ns.DEFAULTS[a.key .. "X"], ns.DEFAULTS[a.key .. "Y"]
        local autoDrop = type(db.chipAutoDrop) == "table" and db.chipAutoDrop[a.key] == true
        if (x == defX and y == defY) or autoDrop then
            drop = S.MainDrop(a.chipOwnerKey)
        end
    end
    return x, y, drop
end
-- The same as it is drawn: on the screen (KeepIn). An automatic place has room by itself, a class's has been seen to (S.KeepMain).
function AnchorPlace(a)
    local x, y, drop = S.SavedPlace(a)
    if MainClassOf(a) or not a.relClass and ns.LayoutAuto(a.key .. "X", a.key .. "Y", a.key) then return x, y, drop end
    local scale = S.AnchorScale(a)
    local w, h = a.w / 2 * scale, a.h / 2 * scale
    local atX, atY = ns.TwistUnits(x) * scale, (ns.TwistUnits(y) - drop) * scale
    local toX, toY = S.KeepIn(a.key, atX, atY, w, w + S.DockExtra(a), h, h + S.DockFoot(a), S.FitsItself(a.key))
    if toX ~= atX then x = toX / scale * ns.TWIST_BASE end
    if toY ~= atY then y = (toY / scale + drop) * ns.TWIST_BASE end
    return x, y, drop
end
S.AnchorPlace = AnchorPlace

-- Drop in screen units. A fitted automatic neighbour can return to its
-- chosen scale on a free part of the screen. Solve for the same centre
-- when saving the anchor and when reading its scale back after a reload.
local centreFrames = { combatTimer = true, realLoot = true, pullLight = true, pullOpener = true }
local function FreeScale(a, sx, sy, requested)
    local scale = requested or ns.ElementScale(a.scaleKey)
    if not S.FitsItself(a.key) then return scale end   -- with another one beside it: they make room together (S.KeepIn)
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    if not (Plain(w) and type(w) == "number" and w >= 480 and Plain(h) and type(h) == "number" and h >= 320) then return scale end
    local left, right, top, bottom = (a.maxWidth or a.w) / 2, (a.maxWidth or a.w) / 2, a.h / 2, a.h / 2
    if a.captionExtra then right = right + a.captionExtra() end
    if a.key == "pullLight" then bottom = bottom + 36 end
    local hw, hh = w / 2 - 4, h / 2 - 4
    if sx then
        scale = math.min(scale, (hw + sx) / left, (hw - sx) / right, (hh + sy) / bottom, (hh - sy) / top)
    else
        local x, y = ns.TwistUnits(ns.db[a.key .. "X"]), ns.TwistUnits(ns.db[a.key .. "Y"])
        scale = math.min(scale, hw / math.max(left - x, right + x), hh / math.max(bottom - y, top + y))
    end
    return math.max(0.25, scale)
end

-- Whether a frame is drawn as small as it takes to be on the screen where it stands: the four of the middle while they stand alone,
-- and the item bar with its rows, also beside another one.
function S.FitsItself(key) return key == "consumables" or centreFrames[key] == true and not ns.LayoutDocked(key) end

-- Only interactive size edits keep the existing screen centres. A setup or
-- full reset already carries coordinates in the units of its own scales.
function S.SetHUDScale(key, value)
    local db = ns.db
    local old = db[key]
    if old == value then return end
    if not key:match("Scale$") then return ns.SetOption(key, value) end
    local all, ratio = key == "globalScale", old / value
    local tiles = all or key == "twistScale"
    local function placed(t, x, y)
        if not (t[x] and t[y]) or t.layoutV3 and t[x] == ns.DEFAULTS[x] and t[y] == ns.DEFAULTS[y] then return false end
        -- With an Ability Card the start layout reserves space for the
        -- extra row. A reset can select it at any combination of sizes.
        if t[x] == ns.FRESH[x] and t[y] == ns.FRESH[y] and ns.AbilityCard then
            if (x == "tx" or x == "holySpellsDockX") and ns.AbilityCard.IsEnabled("PALADIN") then return false end
            if (x == "specHintX" or x == "endgameProcX") and ns.AbilityCard.IsEnabled() then return false end
        end
        return true
    end
    local function resize(t)
        local function keep(x, y, a, factor)
            if not placed(t, x, y) then return end
            local by = factor or ratio
            if a and a.ResizeRatio and t == db and db.layoutV3 then
                by = a.ResizeRatio(ratio)
            elseif a and centreFrames[a.key] and t == db and db.layoutV3 then
                -- A free timer near the edge may fit at less than the requested size.
                local was = FreeScale(a)
                local want = ns.ElementScale(a.scaleKey) / ratio
                by = was / FreeScale(a, t[x] * was, t[y] * was, want)
            end
            t[x], t[y] = t[x] * by, t[y] * by
            if ns.FRESH[x] and ns.FRESH[y] and math.abs(t[x] - ns.FRESH[x]) < 1e-8 and math.abs(t[y] - ns.FRESH[y]) < 1e-8 then
                t[x], t[y] = ns.FRESH[x], ns.FRESH[y]
            end
        end
        local column = t == db and ns.ShamanColumnScale
        local was = column and (tiles or key == "warningScale") and column()
        local px, py = t.tx, t.ty
        local auto = t == db and not placed(t, "tx", "ty") and (tiles or key == "warningScale")
        if auto then px, py = S.MainPlace("PALADIN", true) end
        if tiles then
            for class in pairs(S.MAIN_TILES) do
                local x, y = S.MainKeys(class)
                keep(x, y)
            end
        end
        for name, a in pairs(S.anchors) do
            local affected = all or key == (a.scaleKey or "twistScale")
            if affected and not S.IsMainTile(name) then keep(name .. "X", name .. "Y", a) end
        end
        if t == db then ns.SetOption(key, value) end
        if was or all or key == "warningScale" then
            local by = was and was / column() or ratio
            keep("remX", "remY", nil, by)
            keep("coverX", "coverY", nil, by)
            keep("shieldX", "shieldY", nil, by)
        end
        local tx, ty = t.tx, t.ty
        if auto then tx, ty = S.MainPlace("PALADIN", true) end
        for name in pairs(S.REL_TILES) do
            local a = S.anchors[name]
            local affected = a and (all or key == (a.scaleKey or "twistScale"))
            if a and (tiles or affected) and px and py then
                local x, y = name .. "DX", name .. "DY"
                -- The two Protection fields use offsets from the Paladin.
                -- LOW MANA has its own size, independent of the tile.
                if placed(t, x, y) or a.scaleKey and t[x] and t[y] and placed(t, "tx", "ty") then
                    local ox, oy = S.RelativeOrigin(a, px, py)
                    local nx, ny = S.RelativeOrigin(a, tx, ty)
                    local by = affected and ratio or 1
                    t[x], t[y] = (ox + t[x]) * by - nx, (oy + t[y]) * by - ny
                end
            end
        end
    end
    resize(db)
    if ns.CanRestoreLayout() then resize(db.layoutBackup) end
end

-- Moving an automatic warning out of the column restores its chosen size.
-- Convert the destination with that size, even before writing either axis.
local function DetachedScale(a, sx, sy)
    if not ns.db.layoutV3 then return end
    if centreFrames[a.key] then return FreeScale(a, sx, sy) end
    if a.key == "specHint" or a.key == "raidMana" then return ns.WarningScale() end
end

-- A magnetic link freezes an automatic destination at its current position. Read
-- it before the new link makes LayoutDocked true, in the owner's saved units.
function S.PinDockTarget(key)
    if not (key and ns.db and ns.db.layoutV3) then return end
    local db, a = ns.db, S.anchors[key]
    local class = key == "@twist" and "PALADIN" or (a and (MainClassOf(a) or a.relClass))
    if class then
        local kx, ky = S.MainKeys(class)
        if ns.LayoutAuto(kx, ky) then db[kx], db[ky] = S.MainPlace(class) end
    elseif a then
        local kx, ky = key .. "X", key .. "Y"
        if ns.LayoutAuto(kx, ky, key) then
            if a.OnPin then a.OnPin() end
            local x, y = AnchorPlace(a)
            local scale = S.AnchorScale(a)
            local sx, sy = ns.TwistUnits(x) * scale, ns.TwistUnits(y) * scale
            local free = DetachedScale(a, sx, sy)
            if free then x, y = ns.TwistSaved(sx, free), ns.TwistSaved(sy, free) end
            db[kx], db[ky] = x, y
            if free then S.PlaceAnchor(a) end
        end
    end
end

-- Measure after the module has resized its frame. The pull roster can
-- change the right edge even when the light itself stays the same size.
-- Keep measuring between a layout reset and the next magnetic link.
local function DockSizeChanged(a)
    local extra = a.captionExtra and a.captionExtra()
    if a._dockWidth == a.w and a._dockHeight == a.h and a._dockExtra == extra then return false end
    a._dockWidth, a._dockHeight, a._dockExtra = a.w, a.h, extra
    return true
end

-- Every main and kept tile of a class placed anew (its main place moved, a tile of it switched on or off).
local placingMains = {}
function S.PlaceMains(class)
    if not class or placingMains[class] then return end
    placingMains[class] = true
    local reflow = false
    local ok, err = pcall(function()
        if class == S.class then
            -- Another tile at the same place has another width: what hangs beside it is laid anew.
            local at, stands = table.concat({ S.MainPlace(class) }, "/"), S.DockedFrame("main" .. class)
            reflow, S.drawnAt, S.drawnTile = S.drawnTile ~= stands, at, stands
        end
        for _, a in pairs(S.anchors) do
            if (MainClassOf(a) == class or a.relClass == class) and a.frame then
                S.PlaceAnchor(a)
                reflow = DockSizeChanged(a) or reflow
            end
        end
        local chips = S.chipAnchors and S.chipAnchors[class]
        if chips then
            for i = 1, #chips do
                local ca = chips[i].anchor
                if ca and (ca.chipOwnerKey or ns.db.layoutV3) and ca.frame then S.PlaceAnchor(ca) end
            end
        end
        if class == "PALADIN" and not Locked() and ns.sealClass and ns.Twist and ns.Twist.PlaceSealRoot then
            pcall(ns.Twist.PlaceSealRoot)
        end
        if class == "PALADIN" and S.anchors.holySpellsDock and S.anchors.holySpellsDock.frame then
            S.PlaceAnchor(S.anchors.holySpellsDock)
        end
        if S.anchors.endgameProc and S.anchors.endgameProc.frame then
            S.PlaceAnchor(S.anchors.endgameProc)
        end
        if S.anchors.tankCDs and S.anchors.tankCDs.frame then
            S.PlaceAnchor(S.anchors.tankCDs)
        end
        if S.anchors.specHint and S.anchors.specHint.frame then
            S.PlaceAnchor(S.anchors.specHint)
        end
        if S.anchors.raidMana and S.anchors.raidMana.frame then
            S.PlaceAnchor(S.anchors.raidMana)
        end
    end)
    placingMains[class] = nil
    if not ok then Fail({ key = "anchor" }, err) end
    -- A class tile may itself be the child and need placing again.
    if reflow then ns.UI.Unlock.ReflowDocks() end
end

local viewportAnchors = { combatTimer = true, realLoot = true, pullLight = true, pullOpener = true,
    specHint = true, raidMana = true, multiDotList = true }
local function ReflowViewport(all)
    if not (ns.db and (all or ns.db.layoutV3)) then return end
    for key, a in pairs(S.anchors) do if a.frame and (all or viewportAnchors[key]) then S.PlaceAnchor(a) end end
    if ns.MeleeRange and ns.MeleeRange.Place then pcall(ns.MeleeRange.Place) end
    if S.class == "SHAMAN" and ns.Reminders and ns.Reminders.Refresh then pcall(ns.Reminders.Refresh) end
end
-- The screen has another size: what was put near its edge by hand has to be on this one too (S.KeepIn).
S._reflowViewport = function()
    ReflowViewport(true)
    if S.class then S.MoveMains(S.class) end
    ns.PlaceAnchor()
end

-- Layout edits geometry. Reposition the already prepared frames
-- without rereading talents, gear, bags or chat subscriptions on every tick.
-- Global, class and warning scales affect native children and still go
-- through the full option path, as does any change during lockdown.
function S.Resize(key)
    if not ns.db or ns.unlocked or Locked() or S.inCombat or S.refreshPending or ns.eventsPending then return false end
    if key == "plateSignetSize" or key == "plateDockSide" or key == "plateTargetGap" or key == "plateDockGap" then
        ns.Plates.UpdateAll()
    elseif key == "trinketScale" then
        S.PlaceAnchor(S.anchors.trinkets)
        ns.Trinkets.RefreshFlyout()
    elseif key == "rdBarScale" then
        -- This scale also belongs to the native container's applied settings.
        ns.RaidDebuffs.Apply()
    elseif key == "gearProcScale" then
        S.PlaceAnchor(S.anchors.endgameProc)
    elseif key == "lootFeedScale" then
        S.PlaceAnchor(S.anchors.lootFeed)
    elseif key == "dotScale" then
        S.PlaceAnchor(S.anchors.multiDotList)
    elseif key == "scale" or key == "pullScale" or key == "bannerScale" or key == "realScale"
        or key == "combatTimerScale" or key == "tankCdScale" or key == "consumableScale" then
        -- The timer, loot card, banner and light share their space. Their
        -- edges and the tank cooldowns can also change the item bar's wrap.
        if key == "scale" then ns.PlaceAnchor() end
        if key == "tankCdScale" then S.PlaceAnchor(S.anchors.tankCDs) end
        if ns.db.layoutV3 then
            ReflowViewport()
        else
            for name in pairs(centreFrames) do
                local a = S.anchors[name]
                if a and a.frame then S.PlaceAnchor(a) end
            end
        end
        if ns.CombatTimer then ns.CombatTimer.Sync(false, true) end
        local bar = S.anchors.consumables
        if bar and bar.frame and bar.enabled() then ns.Consumables.Resize() end
    else
        return false
    end
    ns.UI.Unlock.ReflowDocks()
    return true
end

function S.AnchorFrame(a)
    if a.frame then return a.frame end
    local f = CreateFrame("Frame", "HIVECombat" .. a.key, UIParent)
    f:SetFrameStrata("MEDIUM")
    f:SetSize(a.w, a.h)
    a.frame, a._appliedScale = f, nil
    if viewportAnchors[a.key] then
        ns.UI.WatchScale(S._reflowViewport)
    end
    if a.routine then
        f.hcRoutineAlpha = 1
        f.hcAnchorKey = a.key
        if not ns.ClassDisplaysOn() or S.UnifiedCardOwns(a.key) then f:SetAlpha(0) end
    end
    S.PlaceAnchor(a)
    return f
end

function S.SetAnchorSize(a, w, h)
    local other = a.w ~= w or a.h ~= h
    a.w, a.h = w, h
    if a.frame then a.frame:SetSize(w, h) end
    if other and a.frame and a._appliedScale then S.PlaceAnchor(a) end   -- on the screen in this size
    if DockSizeChanged(a) then ns.UI.Unlock.ReflowDocks() end
end

-- The automatic centre column shares height between three independently
-- sized frames. Leave the gaps and a few units for rounding their centres.
-- Measure from settings only, never from another frame's position.
local function FitCentre(a, scale)
    local db = ns.db
    if not (db and db.layoutV3) then return scale end
    if not ns.LayoutAuto(a.key .. "X", a.key .. "Y", a.key) then return FreeScale(a) end
    local light, card, timer, opener = S.anchors.pullLight, S.anchors.realLoot, S.anchors.combatTimer, S.anchors.pullOpener
    local width, top = UIParent:GetWidth(), S.AutoTop(UIParent:GetHeight())
    if not (Plain(width) and type(width) == "number" and width >= 480 and top and top > 32) then return scale end
    local half = width / 2 - 12
    if a == light then
        -- Allow for the lamp, its list and one unit of horizontal rounding.
        local side = half - 156 * ns.GlobalScale() - 2
        return math.min(scale, math.max(0.5, side / (light.w + light.captionExtra() + 1)), top / (light.h + 36))
    end
    if light and db.pullLight ~= "off" and ns.LayoutAuto("pullLightX", "pullLightY", light.key) then
        half = half - (light.w + light.captionExtra() + 1) * S.AnchorScale(light) - 2
    end
    local ch = card and db.realLoot ~= false and ns.LayoutAuto("realLootX", "realLootY", card.key) and card.h or 0
    local th = timer and db.combatTimer and ns.LayoutAuto("combatTimerX", "combatTimerY", timer.key) and timer.h or 0
    local oh = opener and ns.LayoutAuto("pullOpenerX", "pullOpenerY", opener.key) and opener.enabled() and opener.h or 0
    local room, total = top - 24, ch + th + oh
    local cs = ch > 0 and math.min(ns.ElementScale(card.scaleKey), 2 * half / card.w) or 0
    local ts = th > 0 and ns.ElementScale(timer.scaleKey) or 0
    if th > 0 and db.pos ~= "top" and db.ox == 0 and (ns.ProcCardsOn() or ns.MissCardsOn()) then
        -- Use the widest time format so crossing an hour cannot change scale mid-fight.
        ts = math.min(ts, 2 * (ns.SideCardInset() - 4) / timer.maxWidth)
        if a == timer then scale = math.min(scale, ts) end
    end
    -- The reminder column is on the other side of the banner. Use the same
    -- available banner width in each neighbour's share of the centre stack.
    local bannerHalf = half
    if oh > 0 and S.class == "SHAMAN" and ns.ShamanColumnWidth then
        local column = ns.ShamanColumnWidth()
        if column then bannerHalf = math.min(half, width / 2 - column - 24) end
    end
    local oscale = oh > 0 and math.min(ns.ElementScale(opener.scaleKey), 2 * bannerHalf / opener.w) or 0
    if ch * cs + th * ts + oh * oscale > room then
        -- Share unused space once. Two large neighbours must never both
        -- spend the space saved by a third, smaller one.
        local shared = room / total
        if cs < shared then room, total = room - ch * cs, total - ch end
        if ts < shared then room, total = room - th * ts, total - th end
        if oscale < shared then room, total = room - oh * oscale, total - oh end
        scale = math.min(scale, math.max(0.5, room / total))
    end
    if a == opener and th > 0 then
        scale = math.min(scale, math.max(0.5, (ns.DEFAULTS.combatTimerY - ts * th / 2 - 8) / opener.h))
    end
    return math.min(scale, math.max(0.5, 2 * (a == opener and bannerHalf or half) / a.w))
end

function S.WarnStackWidth()
    local ws = S.warnStack
    local w = ws and ws.maxWidth
    return (type(w) == "number" and w > 176) and w or 176
end

function S.HintExtra()
    -- Leave room for a third row when a missing seal takes the first.
    return S.class == "PALADIN" and ns.db and ns.db.sealChip ~= true and S.HINT.SEAL_EXTRA or 0
end

function S.WarnColumnUnits()
    local ws = S.warnStack
    local extra = (ws and ws.activeCount) or 0
    local db = ns.db or {}
    local mana = S.anchors.raidMana
    if mana and mana.enabled and mana.enabled() and ns.LayoutAuto("raidManaX", "raidManaY", mana.key) then
        extra = extra + 1
    end
    if S.class == "HUNTER" and db.combatWarnings ~= false and db.hunterPetLow ~= false then
        extra = extra + 1
    end
    if extra < 1 then extra = 1 end
    local hint = S.anchors.specHint
    return (hint and hint.h or 80) + extra * (S.WARN_STEP or 28)
end

-- Upper screen-Y ceiling for the automatic right warning column. Only constrains
-- against PullLight when PullLight is actually positioned over the right column.
function S.WarnCeiling()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if not (Plain(height) and type(height) == "number" and height >= 320) then return nil end
    local ceilY = height / 2 - 12
    local top = S.AutoTop(height)
    local db = ns.db
    if Plain(width) and type(width) == "number" and width >= 480 and top then
        local toolbar = (db and db.largeText) and 384 or 360
        if 221 * ns.GlobalScale() < toolbar then ceilY = math.min(ceilY, top) end
    end
    -- Keep the automatic right warning column below the standard right-side nameplate card corridor.
    if db and (db.pos == nil or db.pos == "right") and (tonumber(db.ox) or 0) == 0
        and (ns.ProcCardsOn() or ns.MissCardsOn()) then
        local cardScale = ns.ElementScale("scale")
        ceilY = math.min(ceilY, 120 - 32 * cardScale - 8)
    end
    local light = S.anchors.pullLight
    if light and db and db.pullLight ~= "off" and ns.LayoutAuto("pullLightX", "pullLightY", light.key) then
        local plScale = S.AnchorScale(light)
        local plX, plY = AnchorPlace(light)
        local plW, plH = light.w, light.h
        if light.dockSize then
            local okS, sw, sh = pcall(light.dockSize)
            if okS and Plain(sw) and type(sw) == "number" and sw > 0 then plW = sw end
            if okS and Plain(sh) and type(sh) == "number" and sh > 0 then plH = sh end
        end
        local extraR = light.captionExtra and light.captionExtra() or 0
        local plRight = (plX + plW / 2 + extraR) * plScale
        if plRight > 221 * ns.GlobalScale() - 4 then
            local plTop = (plY + plH / 2) * plScale
            local lampBot = (plY - plH / 2 - 36) * plScale
            if db.pullStyle == "list" then
                local maxH = (ns.PullLight and ns.PullLight.maxListHeight) or 250
                local listBot = plTop - maxH * 0.5 * plScale
                local lampRight = (plX + math.max(plW, 72) / 2) * plScale
                local obsBot = lampRight > 221 * ns.GlobalScale() - 4 and math.min(listBot, lampBot) or listBot
                ceilY = math.min(ceilY, obsBot - 8)
            else
                ceilY = math.min(ceilY, lampBot - 8)
            end
        end
    end
    return ceilY
end

function S.WarnColumnTop(light)
    local db = ns.db
    local hint = S.anchors.specHint
    if not (db and db.layoutV3 and hint and ns.LayoutAuto("specHintX", "specHintY", hint.key)) then return nil end
    local plScale = S.AnchorScale(light)
    local plX = AnchorPlace(light)
    local plW = light.w
    if light.dockSize then
        local okS, sw = pcall(light.dockSize)
        if okS and Plain(sw) and type(sw) == "number" and sw > 0 then plW = sw end
    end
    local extraR = light.captionExtra and light.captionExtra() or 0
    if (plX + plW / 2 + extraR) * plScale <= 221 * ns.GlobalScale() - 4 then return nil end
    local scale = S.AnchorScale(hint)
    local _, hy = AnchorPlace(hint)
    return (hy + S.WarnColumnUnits() - hint.h / 2) * scale
end

local function FitWarning(a, scale)
    local db = ns.db
    if not (db and db.layoutV3) then return scale end
    local hint = S.anchors.specHint
    if not (hint and ns.LayoutAuto("specHintX", "specHintY", hint.key)) then return scale end
    if a.key == "raidMana" and not ns.LayoutAuto("raidManaX", "raidManaY", a.key) then return scale end
    local width = UIParent:GetWidth()
    local maxW = S.WarnStackWidth()
    if Plain(width) and type(width) == "number" and width >= 480 then
        local availW = width / 2 - 4 - 221 * ns.GlobalScale()
        scale = math.min(scale, math.max(0.5, availW / (maxW + 1)))
    end
    local ceilY = S.WarnCeiling()
    if ceilY then
        -- Add 1 unit to cover math.ceil rounding of specHint's saved Y.
        scale = math.min(scale, math.max(0.5, (ceilY + 207) / (S.WarnColumnUnits() + S.HintExtra() + 1)))
    end
    return scale
end

function S.AnchorScale(a)
    if a and a.scaleKey then
        local scale = a.scaleKey == "warningScale" and ns.WarningScale() or ns.ElementScale(a.scaleKey)
        if centreFrames[a.key] then scale = FitCentre(a, scale)
        elseif a.FitScale and ns.LayoutAuto(a.key .. "X", a.key .. "Y", a.key) then scale = a.FitScale(scale)
        elseif a.key == "specHint" or a.key == "raidMana" then scale = FitWarning(a, scale) end
        return a.scaleCap and math.min(scale, a.scaleCap) or scale
    end
    return ns.TwistScale()
end

local function FitMover(a)
    if not a.mover then return end
    -- A main anchor can reserve transparent space opposite a spell. Keep side groups clickable there.
    local m, f = a.mover, a.moverTarget or a.frame
    m:ClearAllPoints()
    if a.rightExtra and a.rightExtra > 0 then
        m:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        m:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", a.rightExtra, 0)
    else
        m:SetAllPoints(f)
    end
end

function S.PlaceAnchor(a)
    local f = a.frame
    if not (f and ns.db) then return end
    -- A frame may hold the game's aura containers (a bear's Lacerate): nothing is moved in a fight; it
    -- is placed as the fight ends. An anchor that holds none (a.free: the warnings') is placed at once, so a
    -- first warning in a fight stands where it should.
    if Locked() and not a.free then a.pending = true; return end
    -- A paused spec has no visible main row. Reflowing its prepared frames now
    -- would stack every hybrid tile at zero drop until the end of the next fight.
    if a._appliedScale and not ns.ClassDisplaysOn() then
        -- Warnings Only still allows moving individual warning chips.
        local chip = a.chipClass and (not ns.ClassDisplaysEnabled()
            or ns.LayoutAuto(a.key .. "X", a.key .. "Y", a.key))
        if MainClassOf(a) or a.relClass or a.side or chip then a.pending = true; return end
    end
    -- A frame of the addon's own; still, nothing is moved in a fight that need not be.
    local scale = S.AnchorScale(a)
    a._appliedScale = scale
    f:SetScale(scale)
    f:ClearAllPoints()
    local mc = MainClassOf(a)
    if mc then S.AdoptMain(mc) elseif a.relClass then S.AdoptMain(a.relClass) end
    local x, y, drop = AnchorPlace(a)
    if a.key == "specHint" then a._appliedX = x end
    if a.key == "endgameProc" and ns.ClassDisplaysOn() then
        a._classClearance = UntouchedPos("endgameProcX", "endgameProcY", a.key) and (y - a.h / 2) * scale or nil
    end
    f:SetPoint("CENTER", UIParent, "CENTER", ns.TwistUnits(x), ns.TwistUnits(y) - drop)
    a.pending = false
    if a.mover then
        a.mover:SetScale(scale)
        FitMover(a)
    end
    if a.OnMove then
        local ok, err = pcall(a.OnMove)
        if not ok then Fail(a.module or { key = "anchor" }, err) end
    end
end

local MOVER_EDGE = ns.UI.MOVER_EDGE
-- Where an anchor's own content stands beyond its frame, for its name's tab, until its module says so
-- itself (a.over, a.under, a.tabSide; the Protection taunt tile says its TAUNT's room itself, Prot.lua): the shield
-- tile under the paladin's holy row, which is no mover, so its name hangs at its foot.
S.MOVER_TABS = {
    protShield = { side = "below" },
}
-- A class's place drawn anew, the paladin's twist tile and holy row with it.
function S.MoveMains(class)
    S.PlaceMains(class)
    if class == "PALADIN" then
        if ns.Twist and ns.Twist.Apply then pcall(ns.Twist.Apply) end
        if ns.Hammer and ns.Hammer.Update then pcall(ns.Hammer.Update) end
    end
end
-- Draws the frame others hang on where it belongs together with them.
function S.PlaceRoot(name)
    local class, a, item = S.DockClass(name), S.anchors[name], ns.UI.Unlock.items[name]
    if not class then
        if a and a.frame then S.PlaceAnchor(a) elseif item and item.place then pcall(item.place) end
        return
    end
    if class ~= S.class then return end
    local x, y = S.MainPlace(class)
    if S.drawnAt ~= x .. "/" .. y then S.MoveMains(class) end
end
-- Reuse the editor's exact edges for docked groups after a resize, including
-- a fresh login where no drag handles or lazy frames have been created yet.
function S.DockExtra(a) return (a.captionExtra and a.captionExtra() or a.rightExtra or 0) * S.AnchorScale(a) end
function S.DockFoot(a) return a.key == "pullLight" and a.under() * S.AnchorScale(a) or 0 end   -- the lines under the lamp
function S.DockItem(key)
    local a = S.anchors[key]
    if key == "@twist" then return ns.sealClass and ns.Twist.DockItem() or nil end
    if not a then return end
    local function ExtraRight() return S.DockExtra(a) end
    -- Beside these of a paladin's tiles stand the seal and Vengeance (Twist.lua, T.Beside). The others have their own in their frame.
    local flanked = key == "retShockTile" or key == "abilityCardTile"
    local function Sides()
        if not ns.sealClass then return 0, 0, 0 end
        local left, right, top = ns.Twist.Beside(key)
        local scale = S.AnchorScale(a)
        return left * scale, right * scale, top * scale
    end
    -- Its width with what is drawn at the right of it, its height and its scale.
    local function Measure()
        local f, scale = a.frame, S.AnchorScale(a)
        local okW, w, okH, h
        if f then
            okW, w = pcall(f.GetWidth, f)
            okH, h = pcall(f.GetHeight, f)
        end
        local dw, dh = a.w, a.h
        if a.dockSize then
            local okS, sw, sh = pcall(a.dockSize)
            if okS and Plain(sw) and type(sw) == "number" and sw > 0 then dw = sw end
            if okS and Plain(sh) and type(sh) == "number" and sh > 0 then dh = sh end
        end
        w = ((okW and Plain(w) and type(w) == "number" and w > 0) and w or dw) * scale
        h = ((okH and Plain(h) and type(h) == "number" and h > 0) and h or dh) * scale
        return w, h, scale
    end
    local function Size()
        local w, h, scale = Measure()
        local left, right, top = 0, ExtraRight(), 0
        if flanked then left, right, top = Sides() end
        return w + left + right, h + top, scale
    end
    -- The frame alone, as its name goes by it, and all that stands there.
    local function FrameRect()
        local w, h, scale = Measure()
        local x, y, drop = AnchorPlace(a)
        local cx, cy = ns.TwistUnits(x) * scale, (ns.TwistUnits(y) - drop) * scale
        return cx - w / 2, cy - h / 2, cx + w / 2 + ExtraRight(), cy + h / 2, scale
    end
    local function Rect()
        local x0, y0, x1, y1, scale = FrameRect()
        if not flanked then return x0, y0, x1, y1, scale end
        local left, right, top = Sides()
        return x0 - left, y0, x1 + right, y1 + top, scale
    end
    local function SaveScreenPos(sx, sy, skipPropagate, dragged)
        local scale, refit
        if a.OnPin then scale, refit = a.OnPin(sx, sy, dragged) end
        scale = scale or DetachedScale(a, sx, sy) or S.AnchorScale(a)
        if not (type(scale) == "number" and scale > 0) then scale = 1 end
        local x, y = ns.TwistSaved(sx, scale), ns.TwistSaved(sy, scale)
        local mc = MainClassOf(a)
        if mc then
            local kx, ky = S.MainKeys(mc)
            ns.SetOption(kx, x)
            ns.SetOption(ky, y + S.PlaceDrop(a) * ns.TWIST_BASE)
        elseif a.relClass then
            local mx, my = S.RelativeOrigin(a, S.MainPlace(a.relClass))
            ns.SetOption(a.key .. "DX", x - mx)
            ns.SetOption(a.key .. "DY", y - my)
        else
            ns.SetOption(a.key .. "X", x)
            ns.SetOption(a.key .. "Y", y)
            if a.chipOwnerKey and ns.db and type(ns.db.chipAutoDrop) == "table" then
                ns.db.chipAutoDrop[a.key] = nil
            end
        end
        if refit then refit() elseif mc then S.MoveMains(mc) else S.PlaceAnchor(a) end
        if not skipPropagate then pcall(ns.UI.Unlock.PropagateDocks, a.key) end
        if ns.unlocked then pcall(ns.UI.LayMoverTabs) end
    end
    local function GetScreenPos()
        local scale = S.AnchorScale(a)
        local x, y, drop = AnchorPlace(a)
        return math.floor(ns.TwistUnits(x) * scale + 0.5), math.floor((ns.TwistUnits(y) - drop) * scale + 0.5)
    end
    local function ResetPos()
        local mc = MainClassOf(a)
        if mc then
            local kx, ky = S.MainKeys(mc)
            ns.SetOption(kx, ns.FreshOf(kx))
            ns.SetOption(ky, ns.FreshOf(ky))
        elseif a.relClass then
            ns.SetOption(a.key .. "DX", ns.FreshOf(a.key .. "DX"))
            ns.SetOption(a.key .. "DY", ns.FreshOf(a.key .. "DY"))
        else
            ns.SetOption(a.key .. "X", ns.FreshOf(a.key .. "X"))
            ns.SetOption(a.key .. "Y", ns.FreshOf(a.key .. "Y"))
            if a.side and a.linkKey then
                ns.SetOption(a.linkKey, ns.FreshOf(a.linkKey))
            end
            if a.key == "consumables" then
                ns.SetOption("consumablesWrap", ns.FreshOf("consumablesWrap"))
            end
            if a.chipOwnerKey and ns.db and type(ns.db.chipAutoDrop) == "table" then
                ns.db.chipAutoDrop[a.key] = nil
            end
        end
        local sk = a.scaleKey or "twistScale"
        ns.SetOption(sk, ns.FreshOf(sk))
        if mc then
            S.MoveMains(mc)
            S.OnOption(sk)
        else
            S.OnOption()
        end
    end
    return {
        key = key, frame = a.frame, scaleKey = a.scaleKey or "twistScale",
        getScale = function() return S.AnchorScale(a) end,
        getRect = Rect, frameRect = FrameRect, getSize = Size, extraRight = ExtraRight, sides = flanked and Sides or nil, foot = function() return S.DockFoot(a) end,
        getScreenPos = GetScreenPos, setScreenPos = SaveScreenPos,
        resetPos = ResetPos,
        onParentMove = a.OnDockParent,
    }
end

local function Mover(a)
    local f = S.AnchorFrame(a)
    local m = CreateFrame("Frame", nil, UIParent)
    m:SetFrameStrata("DIALOG")
    m:SetAllPoints(a.moverTarget or f)
    m:SetMovable(true)
    m:EnableMouse(true)
    m:RegisterForDrag("LeftButton")
    local caption = a.label or (a.key == "specHint" and ns.L and ns.L.SPEC_HINT_ANCHOR) or a.key
    -- The unlock look of every mover (UI.MoverChrome): the name in a tab over the frame's top left,
    -- under it where another mover stands there (UI.LayMoverTabs). Its place read from the anchor's own numbers (what
    -- S.PlaceAnchor sets), in UIParent's units from its middle; the client's measure of a frame need not be ready.
    local item = S.DockItem(a.key)
    local SaveScreenPos = item.setScreenPos
    -- What a tile keeps over its frame (its tab clears it): a.over where the module names it (a label, a strip), else
    -- S.MOVER_TABS' word for it, else for a class's tiles the highlight's room over its fields.
    local known = S.MOVER_TABS[a.key] or {}
    local function Over()
        local v = a.over
        if v == nil then v = known.over end
        if v ~= nil then
            if type(v) == "function" then
                local ok, got = pcall(v)
                v = ok and got or 0
            end
            return tonumber(v) or 0
        end
        if not (MainClassOf(a) or a.relClass or a.side) then return 0 end
        local _, up = S.GlowRoom(S.TILE.ICON_W, S.TILE.H)
        return up
    end
    local function Under()
        local v = a.under
        if v == nil then v = known.under end
        if v == nil and (MainClassOf(a) or a.relClass or a.side) then
            local _, glow = S.GlowRoom(S.TILE.ICON_W, S.TILE.H)
            return math.max(glow or 0, a.attachedDepth and a.attachedDepth() or 0)
        end
        if type(v) == "function" then
            local ok, got = pcall(v)
            v = ok and got or 0
        end
        return tonumber(v) or 0
    end
    local function Side()
        local v = a.sideOver
        if v == nil then v = known.sideOver end
        if v == nil and (MainClassOf(a) or a.relClass or a.side) then
            local side = S.GlowRoom(S.TILE.ICON_W, S.TILE.H)
            return side or 0
        end
        if type(v) == "function" then
            local ok, got = pcall(v)
            v = ok and got or 0
        end
        return tonumber(v) or 0
    end
    local chrome = ns.UI.MoverChrome(m, { label = caption, color = MOVER_EDGE, px = 1, rect = item.frameRect, over = Over,
        under = Under, side = Side, tabSide = a.tabSide or known.side })
    m.bg, m.edges, m.label, m.moverChrome = chrome.bg, chrome.edges, chrome.label, chrome
    item.label, item.mover = caption, m
    ns.UI.Unlock.Register(item)
    local dragging = false
    m:SetScript("OnMouseDown", function()
        ns.UI.Unlock.Select(a.key)
    end)
    m:SetScript("OnDragStart", function()
        -- The frame moves; the mover follows it (SetAllPoints). Never start a drag in combat.
        if Locked() then return end
        dragging = true
        f:SetMovable(true)
        if f.StartMoving then f:StartMoving() end
        ns.UI.Unlock.BeginDrag(a.key)
    end)
    m:SetScript("OnHide", function()
        local was = dragging
        dragging = false
        if f.StopMovingOrSizing then f:StopMovingOrSizing() end
        if was then
            ns.UI.Unlock.EndDrag(true)
            if Locked() then a.pending = true else S.PlaceAnchor(a) end
        end
    end)
    m:SetScript("OnDragStop", function()
        local was = dragging
        dragging = false
        if f.StopMovingOrSizing then f:StopMovingOrSizing() end
        if not was or Locked() then
            ns.UI.Unlock.EndDrag(true)
            return
        end
        local snappedX, snappedY
        snappedX, snappedY = ns.UI.Unlock.EndDrag(false)
        if Plain(snappedX) and Plain(snappedY) and type(snappedX) == "number" and type(snappedY) == "number" then
            SaveScreenPos(snappedX, snappedY, false, true)
            ns.UI.Unlock.RefreshToolbar()
            return
        end
        local scale = f:GetScale() or 1
        local cx, cy = f:GetCenter()
        local ux, uy = UIParent:GetCenter()
        if Plain(scale) and Plain(cx) and Plain(cy) and Plain(ux) and Plain(uy)
            and type(scale) == "number" and scale > 0 and type(cx) == "number" and type(ux) == "number" then
            SaveScreenPos(cx * scale - ux, cy * scale - uy, false, true)
        else
            local mc = MainClassOf(a)
            if mc then S.PlaceMains(mc) else S.PlaceAnchor(a) end
            pcall(ns.UI.LayMoverTabs)
        end
        ns.UI.Unlock.RefreshToolbar()
    end)
    m:Hide()
    a.mover = m
    return m
end

-- Which anchors may be dragged now: those a module of the player's class shows (a.shown, set by the
-- module where its frame is meant to show at all).
local PREVIEW_SECS = 6
local previewActive, previewToken, previewUntil, previewGuard = {}, 0, 0, nil

-- Lift anchor content above HIGH windows (Intro, Options) during out-of-combat preview ("TOOLTIP")
-- and unlock ("DIALOG", keeping movers above their frame), restoring the anchor's resting strata afterwards.
local function LiftAnchorStrata(a, strata)
    local f = a and a.frame
    if not (f and f.SetFrameStrata) then return end
    if a._restStrata == nil then
        local cur = f.GetFrameStrata and f:GetFrameStrata() or "MEDIUM"
        a._restStrata = (cur == "DIALOG" or cur == "TOOLTIP") and "MEDIUM" or cur
    end
    pcall(f.SetFrameStrata, f, strata)
end

local function RestoreAnchorStrata(a)
    local f = a and a.frame
    local rest = a and a._restStrata
    if not rest then return end
    a._restStrata = nil
    if f and f.SetFrameStrata then pcall(f.SetFrameStrata, f, rest) end
end

function S.HidePreview(keepUnlock)
    previewToken = previewToken + 1
    previewUntil = 0
    if previewGuard then
        previewGuard:SetScript("OnUpdate", nil)
        previewGuard:Hide()
    end
    local list = previewActive
    previewActive = {}
    for i = 1, #list do RestoreAnchorStrata(list[i]) end
    if keepUnlock or ns.unlocked then return end
    for i = 1, #list do
        local a = list[i]
        if a.OnUnlock then
            local ok, err = pcall(a.OnUnlock, false)
            if not ok then Fail(a.module or { key = "anchor" }, err) end
        end
    end
end

local function Filtered(a)
    return ((a.routine or a.key == "tankCDs" or a.key == "raidMana") and not ns.ClassDisplaysOn())
        or (a.chipClass and not ns.ClassDisplaysEnabled())
        or (a.key == "endgameProc" and not ns.GearTimersOn())
        or (ns.WarningsOnly() and (a.key == "pullOpener" or a.key == "realLoot"))
end

local previewPhase = { pullLight = "before", pullOpener = "before", realLoot = "after", lootFeed = "after" }
-- Show the selected phase at the real anchors for 6 s. Only an empty phase returns false: the
-- menu can give feedback there without mistaking a lockdown or unlocked frames for empty settings.
function S.Preview(phase)
    phase = phase or "combat"
    if Locked() or S.inCombat or ns.unlocked then return end
    S.HidePreview()
    local shown = {}
    local class = ClassNow()
    for _, a in pairs(S.anchors) do
        local mine = a.module == nil or ActiveFor(a.module, class)
        local owned = S.UnifiedCardOwns(a.key)
        local wantedNow = mine and not owned and not Filtered(a) and (previewPhase[a.key] or "combat") == phase
            and (a.enabled == nil or a.enabled())
            and (a.previewWanted == nil or a.previewWanted())
        if wantedNow and a.OnUnlock then
            S.PlaceAnchor(a)
            local ok, err = pcall(a.OnUnlock, true, true)
            if ok then
                LiftAnchorStrata(a, "TOOLTIP")
                shown[#shown + 1] = a
            else
                Fail(a.module or { key = "anchor" }, err)
                pcall(a.OnUnlock, false)
            end
        end
    end
    if phase == "combat" and ns.ClassDisplaysOn() and ns.RetShock and ns.RetShock.VengeanceWanted
        and ns.RetShock.VengeanceWanted() and ns.RetShock.SetUnlocked then
        pcall(ns.RetShock.SetUnlocked, true)
        shown[#shown + 1] = {
            OnUnlock = function(on)
                if not on and ns.RetShock and ns.RetShock.SetUnlocked then pcall(ns.RetShock.SetUnlocked, false) end
            end,
        }
    end
    if phase == "combat" and ns.ClassDisplaysOn() and ns.Mage and ns.Mage.ScorchTimerOn
        and ns.Mage.ScorchTimerOn() and ns.Mage.SetUnlocked then
        pcall(ns.Mage.SetUnlocked, true)
        shown[#shown + 1] = {
            OnUnlock = function(on)
                if not on and ns.Mage and ns.Mage.SetUnlocked then pcall(ns.Mage.SetUnlocked, false) end
            end,
        }
    end
    if #shown == 0 then return false end
    previewActive = shown
    previewToken = previewToken + 1
    local token = previewToken
    previewUntil = ns.Now() + PREVIEW_SECS
    if not previewGuard then
        previewGuard = CreateFrame("Frame", "HIVECombatSpecsPreview", UIParent)
    end
    previewGuard:Show()
    previewGuard:SetScript("OnUpdate", function()
        if Locked() or S.inCombat or ns.unlocked or ns.Now() >= previewUntil then
            S.HidePreview(ns.unlocked)
        end
    end)
    ns.After(PREVIEW_SECS, function()
        if token == previewToken then S.HidePreview() end
    end)
    return true
end

function S.PreviewObstacles()
    local boxes = {}
    local function addBox(l, b, r, t)
        if type(l) == "number" and type(b) == "number" and type(r) == "number" and type(t) == "number"
            and Plain(l) and Plain(b) and Plain(r) and Plain(t) and r > l and t > b then
            boxes[#boxes + 1] = { l, b, r, t }
        end
    end
    for i = 1, #previewActive do
        local a = previewActive[i]
        if a and a.key then
            local scale = S.AnchorScale(a)
            local x, y, drop = AnchorPlace(a)
            local cx, cy = ns.TwistUnits(x) * scale, (ns.TwistUnits(y) - drop) * scale
            local w, h = a.w or 120, a.h or 40
            if a.frame then
                local okW, fw = pcall(a.frame.GetWidth, a.frame)
                local okH, fh = pcall(a.frame.GetHeight, a.frame)
                if okW and Plain(fw) and type(fw) == "number" and fw > 0 then w = fw end
                if okH and Plain(fh) and type(fh) == "number" and fh > 0 then h = fh end
            end
            if a.key == "specHint" then
                local maxW = math.max(w, S.WarnStackWidth and S.WarnStackWidth() or 176, 176)
                local colH = math.max(h + S.HINT.GAP + S.HINT.H, S.WarnColumnUnits and S.WarnColumnUnits() or h)
                local l = cx - (w / 2) * scale
                local b = cy - (h / 2) * scale
                addBox(l, b, l + maxW * scale, b + colH * scale)
            else
                local over, under = 0, 0
                if a.over then
                    local okO, v = pcall(a.over)
                    if okO and Plain(v) and type(v) == "number" and v > 0 then over = v end
                end
                if a.under then
                    local okU, v = pcall(a.under)
                    if okU and Plain(v) and type(v) == "number" and v > 0 then under = v end
                end
                local extraR = 0
                if a.captionExtra then
                    local okE, v = pcall(a.captionExtra)
                    if okE and Plain(v) and type(v) == "number" and v > 0 then extraR = v end
                elseif type(a.rightExtra) == "number" and a.rightExtra > 0 then
                    extraR = a.rightExtra
                end
                addBox(cx - (w / 2) * scale, cy - (h / 2 + under) * scale, cx + (w / 2 + extraR) * scale, cy + (h / 2 + over) * scale)
            end
        end
    end
    local ux, uy
    if UIParent and UIParent.GetCenter then
        local okC, cx, cy = pcall(UIParent.GetCenter, UIParent)
        if okC then ux, uy = cx, cy end
    end
    if Plain(ux) and Plain(uy) and type(ux) == "number" and type(uy) == "number" then
        for _, name in ipairs({ "HIVECombatWindow", "HIVECombatIntro" }) do
            local win = _G[name]
            if win and win.IsShown and win.GetLeft then
                local okS, shown = pcall(win.IsShown, win)
                if okS and Plain(shown) and shown == true then
                    local okR, l, b, r, t = pcall(function() return win:GetLeft(), win:GetBottom(), win:GetRight(), win:GetTop() end)
                    if okR and Plain(l) and Plain(b) and Plain(r) and Plain(t)
                        and type(l) == "number" and type(b) == "number" and type(r) == "number" and type(t) == "number" then
                        addBox(l - ux, b - uy, r - ux, t - uy)
                    end
                end
            end
        end
    end
    return boxes
end

function S.SetUnlocked(unlock)
    S.HidePreview(unlock == true)
    local class = ClassNow()
    for _, a in pairs(S.anchors) do
        local mine = a.module == nil or ActiveFor(a.module, class)
        local owned = S.UnifiedCardOwns(a.key)
        local wantedNow = unlock and mine and not owned and not Filtered(a) and (a.enabled == nil or a.enabled())
        if wantedNow then
            local m = a.mover or Mover(a)
            S.PlaceAnchor(a)
            m:Show()
        elseif a.mover then
            a.mover:Hide()
        end
        if a.OnUnlock then
            local ok, err = pcall(a.OnUnlock, unlock and wantedNow)
            if not ok then Fail(a.module or { key = "anchor" }, err) end
        end
        if unlock and wantedNow then
            LiftAnchorStrata(a, "DIALOG")
            if a.mover and a.frame and a.mover.SetFrameLevel and a.frame.GetFrameLevel then
                local wantLvl = (a.frame:GetFrameLevel() or 0) + 20
                if (a.mover:GetFrameLevel() or 0) < wantLvl then a.mover:SetFrameLevel(wantLvl) end
            end
        else
            RestoreAnchorStrata(a)
        end
    end
    -- Every mover shown: each name's tab over its frame, or under it where another mover stands.
    -- Locked, whatever finds its own place goes by where the others stand now.
    if unlock then pcall(ns.UI.LayMoverTabs) elseif not Locked() then S._reflowViewport() end
end

-- ---------------------------------------------------------------------------------------------
-- Three notices at most. A missing seal goes first, blessing and aura can share one quiet row.
-- All other reminders keep their order and use their own width.
-- ---------------------------------------------------------------------------------------------
local UIK = ns.UI
local SIGNAL, NOTICE = UIK.SIGNAL, UIK.NOTICE
-- The ground and the dim text of every spec module and of the coverage names.
S.INK, S.DIM = UIK.COLOR.ink, UIK.COLOR.dim
-- The warnings' colours as the modules that draw their own read them (CombatGuard, RaidAssist, Hunter, Prot): the
-- tokens (ink, miss, now), so that they look as the notices do.
local WARN_INK, WARN_EDGE, WARN_TEXT = S.INK, SIGNAL.miss.line, SIGNAL.miss.text
local GOLD_TEXT, GOLD_EDGE = SIGNAL.now.text, SIGNAL.now.line
--
local HINT_H, HINT_GAP, HINT_SIZE, SUB_SIZE = NOTICE.H, 4, NOTICE.WORD, NOTICE.SUB
S.WARN = { ink = WARN_INK, edge = WARN_EDGE, text = WARN_TEXT, gold = GOLD_TEXT, goldEdge = GOLD_EDGE }
S.HINT = { H = HINT_H, GAP = HINT_GAP, SIZE = HINT_SIZE, SUB = SUB_SIZE, MAX = 3,
    SEAL_EXTRA = UIK.NOTICE_SEAL.H - HINT_H }
-- Threat, a wrong shield or a missing seal can affect the very next hit.
-- Tracking, party buffs and refresh reminders can stay still.
S.HINT.URGENT = { protNoShield = true, warriorShield = true, protNoRF = true, cgPetTaunt = true, palSeal = true }

-- Zone D: 335/-150, unified Combat Warnings anchor for both S.Hint and
-- native CombatGuard buff alerts (NO AURA, NO RIGHTEOUS FURY and NO BLESSING share one consistent anchor and
-- one scale).
local hintAnchor = S.Anchor("specHint", ns.L and ns.L.SPEC_HINT_ANCHOR or "Warnings", 335, -150, 140, HINT_H * 3 + HINT_GAP * 2)
hintAnchor.free = true   -- plates of the addon's own, no container of the game's
hintAnchor.scaleKey = "warningScale"
hintAnchor.h = HINT_H * S.HINT.MAX + HINT_GAP * (S.HINT.MAX - 1)   -- three notices and their gaps
local hintMoveListeners = {}
function S.OnHintAnchorMove(fn)
    if type(fn) == "function" then hintMoveListeners[#hintMoveListeners + 1] = fn end
end
hintAnchor.OnMove = function()
    for i = 1, #hintMoveListeners do pcall(hintMoveListeners[i]) end
end
function S.HintAnchor() return hintAnchor end
local hints = { plates = {}, words = {}, byId = {}, shownA = {}, shownB = {} }

-- Unified self-collapsing vertical warning stack above specHint.TOPLEFT.
-- Chains native AuraContainer warnings ("missing" and "present") via Forever's FlowLayout
-- (AnchorUtil.lua:746: empty container = 1x1, 1 aura with elementHeight = STEP+1 = 29 -> 29 px)
-- so satisfied/absent alerts collapse to 0 px in combat with zero secret reads and zero gaps.
-- Curve-only leaves (Hunter PET LOW, unmoved RaidAssist raidMana) dock to S.WarnStackTop().
local warnStack = {
    root = nil,
    top = nil,
    nodes = {},
    ordered = {},
    activeCount = 0,
    pendingRelink = false,
    pendingPlace = false,
}
S.warnStack = warnStack
S.WARN_STEP = HINT_H + HINT_GAP

local function SortWarnNodes(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.key < b.key
end

local function RefreshWarnClips()
    for _, node in pairs(warnStack.nodes) do
        if node.active and node.mode == "missing" and node.clip
            and type(node.clip.SetClipsChildren) == "function" then
            pcall(node.clip.SetClipsChildren, node.clip, false)
            pcall(node.clip.SetClipsChildren, node.clip, true)
        end
    end
end

function S.PlaceWarnStack()
    if not warnStack.root then return end
    if Locked() then warnStack.pendingPlace = true; return end
    warnStack.pendingPlace = false
    local hintF = S.AnchorFrame(hintAnchor)
    local sc = (S.AnchorScale and S.AnchorScale(hintAnchor)) or ns.WarningScale()
    warnStack.root:SetScale(sc)
    warnStack.root:ClearAllPoints()
    if hintF then
        warnStack.root:SetPoint("TOPLEFT", hintF, "TOPLEFT", 0, 0)
    else
        warnStack.root:SetPoint("CENTER", UIParent, "CENTER", 335, -110)
    end
    RefreshWarnClips()
end
S.OnHintAnchorMove(S.PlaceWarnStack)

local function EnsureWarnStack()
    if warnStack.root and warnStack.top then return warnStack.root, warnStack.top end
    if Locked() then warnStack.pendingPlace = true; return nil, nil end
    local root = CreateFrame("Frame", "HIVECombatWarnStack", UIParent)
    root:SetFrameStrata("MEDIUM")
    root:SetSize(1, 1)
    root:Show()
    local top = CreateFrame("Frame", nil, root, "DisableUntrustedLayoutScriptsTemplate")
    top:SetSize(1, 1)
    top:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
    top:Show()
    warnStack.root, warnStack.top = root, top
    S.PlaceWarnStack()
    return root, top
end

function S.WarnStackRoot()
    local root = EnsureWarnStack()
    return root
end

function S.WarnStackTop()
    local _, top = EnsureWarnStack()
    return top
end

-- A missing aura has its own native clip. Only move our two anchor frames:
-- the clip and container follow dock together, and the next node follows out.
-- When beside the blessing, the aura costs no vertical space in the native stack.
-- A satisfied aura takes the separator with it, without reading any native sizes.
function S.BlessingDock(width)
    local plate = hints.blessing
    if not plate then return end
    local x = plate.hintWidth
    if hintAnchor.noticeRoom and x + width > hintAnchor.noticeRoom then return end
    if plate.SetJoinRight then plate:SetJoinRight(true) end
    return x, plate.hintY
end

local function DockAura(node)
    if not (node and node.active and node.side and node.dock and node.previous) then
        if hints.blessing and hints.blessing.SetJoinRight then hints.blessing:SetJoinRight(false) end
        return
    end
    local x, y = S.BlessingDock(node.side.width)
    local paired = x ~= nil
    if hints.blessing and hints.blessing.SetJoinRight then hints.blessing:SetJoinRight(paired) end
    -- On a narrow screen, or when the seal is the only hint, use the next free
    -- row below. A full hint column leaves the aura in the native column above.
    if not paired and (hints.seal or hints.blessing) and hints.shownCount < S.HINT.MAX then
        x, y = 0, -hints.shownCount * S.WARN_STEP - (hints.seal and S.HINT.SEAL_EXTRA or 0)
    end
    if node.dockX == x and node.dockY == y and node.docked then return end
    node.dockX, node.dockY, node.docked = x, y, true
    node.side.divider:SetShown(paired)
    node.dock:ClearAllPoints()
    node.out:ClearAllPoints()
    if x then
        node.dock:SetPoint("TOPLEFT", warnStack.root, "TOPLEFT", x, y - S.WARN_STEP)
        node.out:SetPoint("TOPLEFT", node.previous, "TOPLEFT", 0, 0)
    else
        node.dock:SetPoint("TOPLEFT", node.previous, "TOPLEFT", 0, 0)
        node.out:SetPoint("TOPLEFT", node.container, "BOTTOMRIGHT", -1, 0)
    end
end

function S.RelinkWarnStack()
    if Locked() then warnStack.pendingRelink = true; return end
    local root, top = EnsureWarnStack()
    if not (root and top) then warnStack.pendingRelink = true; return end
    warnStack.pendingRelink = false
    local list = warnStack.ordered
    local n = 0
    for _, node in pairs(warnStack.nodes) do
        n = n + 1
        list[n] = node
    end
    for i = n + 1, #list do list[i] = nil end
    if n > 1 then table.sort(list, SortWarnNodes) end

    local step = HINT_H + HINT_GAP
    local prev = root
    local activeN, maxW = 0, 176
    for i = 1, n do
        local node = list[i]
        if node.active and node.container then
            if not node.out then
                local out = CreateFrame("Frame", nil, root, "DisableUntrustedLayoutScriptsTemplate")
                out:SetSize(1, 1)
                out:Show()
                node.out = out
            end
            local ok = pcall(function()
                if node.mode == "missing" then
                    -- Empty (buff missing): c is 1x1 -> TOPLEFT=(X, Y+step+1), BOTTOMRIGHT=(X+1, Y+step) -> out=(X, Y+step), pill visible in clip.
                    -- Active (buff present): c is (W+pad)x(step+1) -> TOPLEFT=(X-W-pad+1, Y+step+1) (pill clipped), BOTTOMRIGHT=(X+1, Y) -> out=(X, Y).
                    if node.side then
                        if not node.dock then
                            node.dock = CreateFrame("Frame", nil, root, "DisableUntrustedLayoutScriptsTemplate")
                            node.dock:SetSize(1, 1)
                        end
                        node.previous, node.docked = prev, false
                        DockAura(node)
                    end
                    local origin = node.side and node.dock or prev
                    node.container:ClearAllPoints()
                    node.container:SetPoint("TOPRIGHT", origin, "TOPLEFT", 1, step + 1)
                    if node.clip then
                        node.clip:ClearAllPoints()
                        node.clip:SetPoint("BOTTOMLEFT", origin, "TOPLEFT", 0, HINT_GAP)
                        if type(node.clip.SetClipsChildren) == "function" then
                            node.clip:SetClipsChildren(false)
                            node.clip:SetClipsChildren(true)
                        end
                    end
                    if node.pill then
                        node.pill:ClearAllPoints()
                        node.pill:SetPoint("TOPLEFT", node.container, "TOPLEFT", 0, -1)
                    end
                    if not node.side then
                        node.out:ClearAllPoints()
                        node.out:SetPoint("TOPLEFT", node.container, "BOTTOMRIGHT", -1, 0)
                    end
                else
                    -- Empty (buff absent): c is 1x1, BOTTOM=(Y-1) -> TOP=Y -> out=(X, Y).
                    -- Active (buff present): c is Wx(step+1), BOTTOM=(Y-1) -> TOP=Y+step -> Notice [Y+4..Y+28], out=(X, Y+step).
                    local hostFrame = node.wrap or node.container
                    hostFrame:ClearAllPoints()
                    hostFrame:SetPoint("BOTTOMLEFT", prev, "TOPLEFT", 0, -1)
                    if node.wrap and node.container ~= node.wrap then
                        node.container:ClearAllPoints()
                        node.container:SetPoint("BOTTOMLEFT", node.wrap, "BOTTOMLEFT", 0, 0)
                    end
                    node.out:ClearAllPoints()
                    node.out:SetPoint("TOPLEFT", node.container, "TOPLEFT", 0, 0)
                end
            end)
            if ok then
                activeN = activeN + 1
                local src = node.clip or node.pill
                if src and src.GetWidth then
                    local okW, nw = pcall(src.GetWidth, src)
                    if okW and Plain(nw) and type(nw) == "number" and nw > maxW then maxW = nw end
                end
                prev = node.out
            end
        end
    end
    warnStack.activeCount = activeN
    warnStack.maxWidth = maxW
    pcall(function()
        top:ClearAllPoints()
        top:SetPoint("TOPLEFT", prev, "TOPLEFT", 0, 0)
    end)
    S.SyncWarnBudget()
end

function S.SyncWarnBudget()
    if Locked() or warnStack._reflowing or not (ns.db and ns.db.layoutV3) then return end
    local wantScale = hintAnchor and S.AnchorScale(hintAnchor)
    local sig = tostring(S.WarnColumnUnits()) .. ":" .. tostring(S.WarnStackWidth())
    local scaleDiff = hintAnchor and hintAnchor.frame and hintAnchor._appliedScale ~= wantScale
    if warnStack._budgetSig == sig and not scaleDiff then return end
    warnStack._budgetSig = sig
    warnStack._reflowing = true
    pcall(function()
        if hintAnchor and hintAnchor.frame and ns.LayoutAuto("specHintX", "specHintY", hintAnchor.key) then
            S.PlaceAnchor(hintAnchor)
        end
        local mana = S.anchors.raidMana
        if mana and mana.frame and ns.LayoutAuto("raidManaX", "raidManaY", mana.key) then
            S.PlaceAnchor(mana)
        end
        local light = S.anchors.pullLight
        if light and light.frame and ns.db.pullStyle == "list"
            and ns.LayoutAuto("pullLightX", "pullLightY", light.key) then
            S.PlaceAnchor(light)
        end
    end)
    warnStack._reflowing = false
end

function S.RegisterWarnNode(key, spec)
    if type(key) ~= "string" or type(spec) ~= "table" then return end
    local existing = warnStack.nodes[key]
    local node = existing or { key = key }
    node.order = tonumber(spec.order) or 50
    node.mode = spec.mode == "present" and "present" or "missing"
    node.container = spec.container
    node.clip = spec.clip
    node.pill = spec.pill
    node.wrap = spec.wrap
    node.side = spec.side
    node.active = spec.active ~= false
    warnStack.nodes[key] = node
    if not spec.deferRelink then S.RelinkWarnStack() end
end

function S.SetWarnNodeActive(key, active, deferRelink)
    local node = warnStack.nodes[key]
    if not node then return end
    local want = active == true
    if node.active == want then return end
    node.active = want
    if not deferRelink then S.RelinkWarnStack() end
end

function S.UnregisterWarnNode(key, deferRelink)
    if not warnStack.nodes[key] then return end
    warnStack.nodes[key] = nil
    if not deferRelink then S.RelinkWarnStack() end
end

-- Icons the game would not hand over (/hc check, "icons"): what was asked for, why, how often. A missing icon is drawn as
-- none, never as a stand-in: better no icon than a wrong one.
S.iconMisses = {}
local function IconMiss(spec, why)
    local key = type(spec) == "table" and ("item:" .. tostring(spec.item)) or tostring(spec)
    local e = S.iconMisses[key]
    if not e then
        local n = 0
        for _ in pairs(S.iconMisses) do n = n + 1 end
        if n >= 12 then return end   -- a report, not a log
        e = { n = 0 }
        S.iconMisses[key] = e
    end
    e.n, e.why = e.n + 1, why
end
S.IconMiss = IconMiss

-- An item's icon (weapon oils and stones, which have no spell of their own with a real icon: Brilliant Wizard Oil's
-- 25122 carries Forever's placeholder TEMP, SpellMisc build 1.60.1.70959), as RaidAssist.lua and Extra.lua read it.
local function ItemTexture(itemID)
    if type(itemID) ~= "number" then return nil, "noId" end
    local api = C_Item and C_Item.GetItemIconByID
    local get = type(api) == "function" and api or _G.GetItemIcon
    if type(get) ~= "function" then return nil, "noApi" end
    local ok, tex = pcall(get, itemID)
    if ok and tex ~= nil and Plain(tex) then return tex end
    return nil, ok and "noTexture" or "error"
end
S.ItemTexture = ItemTexture

-- Resolves a real WoW runtime texture for a spell ID, an S.RANKS key, { item = itemID } or { tex = fileID };
-- never returns a placeholder. What cannot be resolved is noted for /hc check (S.iconMisses) and drawn as no icon.
---@secret-guard v accessible
local function PlainTex(v)
    return v ~= nil and Plain(v) and (type(v) == "number" or (type(v) == "string" and v ~= ""))
end

local function SpellTexture(spec)
    if spec == nil then return nil end
    if type(spec) == "table" then
        if spec.item ~= nil then
            local tex, why = ItemTexture(spec.item)
            if tex then return tex end
            if PlainTex(spec.tex) then return spec.tex end
            IconMiss(spec, why)
            return nil
        end
        if PlainTex(spec.tex) then return spec.tex end
        IconMiss(spec, "noId")
        return nil
    end
    local id = spec
    if type(spec) == "string" then
        local list = S.RANKS and S.RANKS[spec]
        id = (S.Rank and S.Rank(spec)) or (list and list[1]) or nil
    end
    if type(id) ~= "number" then IconMiss(spec, "noId"); return nil end
    local get = C_Spell and C_Spell.GetSpellTexture
    if type(get) ~= "function" then IconMiss(spec, "noApi"); return nil end
    local ok, tex = pcall(get, id)
    if ok and tex ~= nil and Plain(tex) then return tex end
    IconMiss(spec, ok and "noTexture" or "error")
    return nil
end
S.SpellTexture = SpellTexture

-- A chip of the kit's hollow plaques turned into the chip (UI.CHIP): the tone's line only as an edge of
-- two at the left, the icon 14 (an 18 chip; 12 in a 16 one) at 4, the word 12 after it, left-aligned. What a module
-- built as PlaqueFill(tag, PLAQUES.warn) + PlaqueText + S.DecoratePlaque looks so with no change of its own.
local function ChipLook(tag, word, tex, h, centered)
    local UI, K = ns.UI, S.Kit()
    local C = UI.CHIP
    local ic = math.max(8, math.min(C.ICON, h - 4))
    -- The edge on warnings only, the icon two further in without it (UI.IsWarning).
    local bare = not UI.IsWarning(UI.SIGNAL[rawget(tag, "hpTone")] or UI.SIGNAL.miss)
    local iconX = bare and C.ICON_X_BARE or C.ICON_X
    local icon = rawget(tag, "icon") or tag:CreateTexture(nil, "OVERLAY")
    icon:ClearAllPoints()
    icon:SetSize(ic, ic)
    icon:SetPoint("TOPLEFT", tag, "TOPLEFT", iconX, -math.floor((h - ic) / 2))
    icon:SetTexture(tex)
    icon:SetTexCoord(C.CROP, 1 - C.CROP, C.CROP, 1 - C.CROP)
    UI.Unsnap(icon)
    icon:Show()
    local sep = rawget(tag, "iconSep")
    if sep then sep:Hide() end
    local rim = rawget(tag, "hpRim")
    if rim then
        if rim.top then rim.top:Hide() end
        if rim.right then rim.right:Hide() end
        if rim.bottom then rim.bottom:Hide() end
        if rim.left and not rawget(tag, "hpChip") then
            local key, ink = rawget(tag, "hpPlaqueKey"), rawget(tag, "hpInk")
            if key and ink then
                key:Hide()
                local _, _, tail = UI.SignalStrip(tag, C, UI.INK_ALPHA.chip, false, ink, rim.left)
                tag.hpChipTail = tail
            else
                rim.left:SetWidth(C.EDGE)
            end
            rim.left:SetShown(not bare)
        end
    end
    tag.icon, tag.hpChip = icon, true
    if word then
        local x = iconX + ic + 3
        word:ClearAllPoints()
        local anchor = centered and "CENTER" or "LEFT"
        word:SetPoint(anchor, tag, anchor, centered and 0 or x, UI.FigureDrop(C.SIZE))
        if word.SetJustifyH then word:SetJustifyH(anchor) end
        local tw = tag.GetWidth and tag:GetWidth()
        word.hpSize = C.SIZE
        word.hpIconRoom = true
        if Plain(tw) and type(tw) == "number" and tw > x then
            word.hpRoom = math.max(16, tw - x - (centered and x or 4))
        end
        K.FitPlaque(word)
    end
    return true
end

-- A spell's icon on a plaque (NO REND, NO SLICE, RAKE, MARK, CHEETAH ON, BARRIER ...): on a hollow plaque the chip of
-- (ChipLook); on a filled one at its left with a black line beside it, the word moved over by as much.
-- Does nothing (no empty box, no placeholder) when the client has no texture for the spell.
function S.DecoratePlaque(tag, word, spec, centered)
    local tex = SpellTexture(spec)
    if not (tag and tex) then return false end
    local h = (tag.GetHeight and tag:GetHeight()) or 16
    if not (Plain(h) and type(h) == "number" and h >= 10) then h = 16 end
    if rawget(tag, "hpHollow") then return ChipLook(tag, word, tex, h, centered) end
    -- Main calls keep the same centre as an undecorated word. Leave room for the emblem on both sides.
    local ic = h - (centered and 4 or 2)
    local icon = rawget(tag, "icon") or tag:CreateTexture(nil, "OVERLAY")
    icon:ClearAllPoints()
    icon:SetSize(ic, ic)
    icon:SetPoint("TOPLEFT", tag, "TOPLEFT", 1, centered and -2 or -1)
    icon:SetTexture(tex)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:Show()
    local sep = rawget(tag, "iconSep") or tag:CreateTexture(nil, "OVERLAY")
    sep:ClearAllPoints()
    sep:SetPoint("TOPLEFT", tag, "TOPLEFT", ic + 1, -1)
    sep:SetPoint("BOTTOMLEFT", tag, "BOTTOMLEFT", ic + 1, 1)
    sep:SetWidth(1)
    sep:SetColorTexture(0, 0, 0, 1)
    sep:Show()
    tag.icon, tag.iconSep = icon, sep
    if word then
        local K = S.Kit()
        local drop = K.TEXT_DROP
        word:ClearAllPoints()
        word:SetPoint("CENTER", tag, "CENTER", centered and 0 or math.floor((ic + 2) / 2), drop)
        local room = rawget(word, "hpRoom")
        if type(room) ~= "number" then
            local tw = tag.GetWidth and tag:GetWidth()
            if type(tw) == "number" and tw > 6 then room = tw - 6 end
        end
        local size = rawget(word, "hpSize") or K.BADGE_SIZE
        if type(room) == "number" and not rawget(word, "hpIconRoom") then
            word.hpIconRoom = true
            word.hpIconTrim = centered and 2 * (ic + 1) or (ic + 2)
            word.hpSize = size
            word.hpRoom = math.max(16, room - word.hpIconTrim)
            K.FitPlaque(word)
        end
    end
    return true
end

-- A warning's signal: true a tip, a signal's name (UI.SIGNAL: now, miss, guard, amber, run)
-- itself; anything else a warning (miss).
local function HintTone(tone)
    if tone == true then return "now" end
    if type(tone) == "string" then
        local _, key = ns.UI.Tone(tone)
        if key then return key end
    end
    return "miss"
end

-- One notice of the column (UI.Notice), clickable where a hint asks for it.
-- Stacks top-down from TOPLEFT so native CombatGuard pills docking directly above TOPLEFT leave zero gap.
local function HintPlate(parent, index)
    local plate = ns.UI.Notice(parent, { button = true })
    plate:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -((index - 1) * (HINT_H + HINT_GAP)))
    plate:EnableMouse(false)
    if plate.RegisterForClicks then plate:RegisterForClicks("LeftButtonUp") end
    local hover = ns.UI.Fill(plate, "ARTWORK", ns.UI.COLOR.menuHover, 0.08, 2)
    hover:SetPoint("TOPLEFT", plate.ink, "TOPLEFT")
    hover:SetPoint("BOTTOMRIGHT", plate.ink, "BOTTOMRIGHT")
    hover:Hide()
    plate.hover = hover
    plate:SetScript("OnClick", function(self)
        if self.onClick and not ns.unlocked then pcall(self.onClick) end
    end)
    plate:SetScript("OnEnter", function(self)
        if not (self.onClick and not ns.unlocked) then return end
        hover:Show()
        if self.onTip then pcall(self.onTip, self) end
    end)
    plate:SetScript("OnLeave", function()
        hover:Hide()
        if GameTooltip then GameTooltip:Hide() end
    end)
    return plate
end

local hintList = {}
local function SortHints(a, b)
    if a.priority ~= b.priority then return a.priority > b.priority end
    if a.at ~= b.at then return a.at > b.at end
    return (a.order or 0) < (b.order or 0)
end

-- Only shrink the notice that would cross the right edge. Its anchor and the
-- native stack above it stay put, including when a new hint appears in combat.
local function FitHint(plate, i, w)
    local room = hintAnchor.noticeRoom
    local scale = room and math.min(1, room / w) or 1
    local y = -(i - 1) * S.WARN_STEP - (i > 1 and hints.seal and S.HINT.SEAL_EXTRA or 0)
    plate.hintWidth = w * scale
    if scale ~= rawget(plate, "hintScale") or y ~= rawget(plate, "hintY") then
        plate.hintScale, plate.hintY = scale, y
        plate:SetScale(scale)
        plate:ClearAllPoints()
        plate:SetPoint("TOPLEFT", hintAnchor.frame, "TOPLEFT", 0, y / scale)
    end
    return plate.hintWidth
end

S.OnHintAnchorMove(function()
    local a, width = hintAnchor, UIParent:GetWidth()
    a.noticeRoom = nil
    if ns.LayoutAuto("specHintX", "specHintY", a.key) and Plain(width) and type(width) == "number" and width >= 480 then
        a.noticeRoom = math.max(1, (width / 2 - 4) / a._appliedScale - ns.TwistUnits(a._appliedX) + a.w / 2)
    end
    for i, plate in ipairs(hints.plates) do FitHint(plate, i, plate:GetWidth()) end
    DockAura(warnStack.nodes.cg_paladinAura)
end)

local function Lay()
    local f = S.AnchorFrame(hintAnchor)
    local shown, widest = 0, 0
    local before = hints.shownIds or hints.shownA
    local now = (before == hints.shownA) and hints.shownB or hints.shownA
    for k in pairs(now) do now[k] = nil end
    local hintById = hints.byId
    for k in pairs(hintById) do hintById[k] = nil end
    -- The seal and blessing stay together, then newest first (ties by insertion order).
    hints.seal, hints.blessing = false, nil
    local n, lead = 0, nil
    -- The preview should show just one blessing, even with a live dungeon reminder.
    local sample = hints.words.__sample2 or hints.words.__sample
    for id, h in pairs(hints.words) do
        if not (id == "palBlessing" and sample and sample.word == h.word) then
            n = n + 1
            hintList[n] = h
            h.id = id
            if h.pair then lead = h end
            h.priority = id == "palSeal" and 2 or id == "palBlessing" and 1 or 0
            if h.word == "NO SEAL" then hints.seal = true end
        end
    end
    for i = n + 1, #hintList do hintList[i] = nil end
    if n > 1 then table.sort(hintList, SortHints) end
    -- Keep the two consumables in bar order within the places they won.
    -- A class warning can hide or restore the second one between bag updates.
    local solo
    if lead then
        local first, second
        for i = 1, n do
            if hintList[i] == lead then first = i end
            if hintList[i].id == lead.pair.partner then second = i end
        end
        if second and second < first then
            hintList[first], hintList[second] = hintList[second], lead
            second = first
        end
        if not second or second > S.HINT.MAX then solo = lead end
    end
    for i = 1, S.HINT.MAX do
        local h = hintList[i]
        local plate = hints.plates[i]
        if h then
            if not plate then plate = HintPlate(f, i); hints.plates[i] = plate end
            local sub = h == solo and h.pair.solo or h.sub
            local pw = plate:SetNotice(h.word, sub, HintTone(h.gold), SpellTexture(h.icon), S.HINT.URGENT[h.id])
            -- Dynamic width per warning: left-aligned, each bar sized cleanly
            -- to its own text + right padding so short alerts like NO AURA / NO BLESSING never carry empty space.
            plate:SetWidth(pw)
            widest = math.max(widest, FitHint(plate, i, pw))
            if plate.SetJoinRight then plate:SetJoinRight(false) end
            if h.word == "NO BLESSING" then hints.blessing = plate end
            local click = h.action and h.action.onClick or nil
            plate.onClick = click
            plate.onTip = h.action and h.action.onTip or nil
            plate:EnableMouse(click ~= nil and not ns.unlocked)
            if not click or ns.unlocked then plate.hover:Hide() end
            plate:Show()
            if not before[h.id] then
                ns.UI.Arrive(plate, nil, S.HINT.URGENT[h.id])
            elseif before[h.id] ~= i then
                ns.UI.StopArrival(plate)
            end
            now[h.id] = i
            hintById[h.id] = plate
            shown = shown + 1
        elseif plate then
            plate.onClick, plate.onTip = nil, nil
            plate:EnableMouse(false)
            plate.hover:Hide()
            plate:Hide()
        end
    end
    hints.shownIds, hints.width, hints.shownCount = now, widest, shown
    f:SetShown(shown > 0)
    DockAura(warnStack.nodes.cg_paladinAura)
    S.HintSampleWidth(widest)
end

-- Grow the editor outline only, preserving the left edge of the live notices.
function S.HintSampleWidth(width)
    if ns.unlocked and not Locked() then
        hintAnchor.rightExtra = math.max(0, width - hintAnchor.w, (hints.width or 0) - hintAnchor.w)
        FitMover(hintAnchor)
    end
end

-- The word that stands there as the example.
function S.HintExample()
    local sample = hints.words.__sample
    return sample and sample.word
end
function S.HintSampleRows()
    return hints.shownCount or 0, hints.seal and S.HINT.SEAL_EXTRA or 0
end

function S.RefreshFonts()
    if Locked() then return end
    for i = 0, S.HINT.MAX do
        local plate = i == 0 and hints.measure or hints.plates[i]
        if plate then
            if plate.text then ns.SetFont(plate.text, plate.layout.WORD, "") end
            if plate.layout.GAP then ns.SetFont(plate.prefix, plate.layout.WORD, "") end
            if plate.sub then ns.SetFont(plate.sub, SUB_SIZE, "") end
        end
    end
    if next(hints.words) then Lay() end
end

function S.HintPlate(id) return hints.byId[id] end

-- A warning: id keeps one per reason; word in capitals (English); sub a short grey line beside it;
-- tone its signal: true or "now" a tip (TRACK HUMANOIDS), "guard" a
-- resource, "amber" a situation, anything else a warning (miss); tone may also be
-- true, as now. seconds how long, nil until S.Unhint;
-- action optional { onClick = fn, onTip = fn } for clickable non-secure hints (e.g. C_Minimap.SetTracking);
-- icon optional spell ID or S.RANKS key resolved live via C_Spell.GetSpellTexture (never a placeholder).
-- The first of the two consumables can name its partner and supply a solo subtext if only one fits.
-- Hints follow their own switches (each module asks its own setting), as the twist tile's NO BLESSING; the
-- messages' switch is the cards'.
function S.Hint(id, word, sub, tone, seconds, action, icon, pair)
    if not ns.db then return end
    if ns.db.combatWarnings == false and id ~= "__sample" then return end
    local prev = hints.words[id]
    local same = prev and prev.word == word
    -- One count for every hint ever shown: a timer of a hint taken away and shown anew must not end the new one
    -- (else TRACK is gone a second after it comes back). Preserve original at/order when updating the same hint
    -- (e.g. ticking countdown subtext) so two warnings never swap rows or evict older alerts.
    hints.seq = (hints.seq or 0) + 1
    local h = prev or {}
    h.word, h.sub, h.gold, h.run = word, sub, tone, hints.seq
    if not same then h.at, h.order = ns.Now(), hints.seq end
    h.action, h.icon, h.pair = action, icon, pair
    hints.words[id] = h
    Lay()
    if seconds then
        local run = h.run
        ns.After(seconds, function()
            local now = hints.words[id]
            if now and now.run == run then hints.words[id] = nil; Lay() end
        end)
    end
end

function S.Unhint(id)
    if hints.words[id] then hints.words[id] = nil; Lay() end
end

function S.ClearLiveHints()
    local cleared = false
    for id in pairs(hints.words) do
        if id ~= "__sample" then hints.words[id] = nil; cleared = true end
    end
    if cleared then Lay() end
end

function S.Hinting(id) return hints.words[id] ~= nil end

-- A warning as a preview draws it (the class guide's scenes, Options.lua): the same notice, painted as Lay paints it,
-- on a parent of the caller's; no anchor, no timer, no click, nothing of the live warnings touched.
function S.SampleHint(parent, word, sub, tone, icon, reuse)
    local holder = reuse or CreateFrame("Frame", nil, parent)
    local plate = rawget(holder, "plate") or HintPlate(holder, 1)
    local pw = plate:SetNotice(word, sub, HintTone(tone), SpellTexture(icon))
    plate:SetWidth(pw)
    plate:EnableMouse(false)
    holder:SetSize(pw, plate.layout.H)
    holder.plate = plate
    return holder
end

-- The chips under a tile as a preview draws them (the class guide's scenes): what the game's own aura containers show
-- live (RAKE/RIP, MF/IS, COR/BOA/SL, NO REND, NO FLAME ...), here as the same chip (UI.Chip), side by side
-- with the tiles' gap. words: { { word, width, spellIcon, tone }, ... } (width: without the icon; the icon adds its
-- room, the word's own width at 12 is the least); no container, nothing read, nothing registered.
function S.SampleTags(parent, words, reuse)
    local UI = ns.UI
    local holder = reuse or CreateFrame("Frame", nil, parent)
    local chips = rawget(holder, "chips") or {}
    holder.chips = chips
    local C = UI.CHIP
    local gap, x = S.TILE.GAP, 0
    for i, def in ipairs(words) do
        local tex = def[3] ~= nil and SpellTexture(def[3]) or nil
        local chip = chips[i] or UI.Chip(holder, { tone = def[4] or "miss" })
        chips[i] = chip
        local natural = chip:SetChip(def[1], def[4] or "miss", tex)
        local w = math.max((def[2] or 36) + (tex and (C.TEXT_X - C.TEXT_BARE) or 0), natural)
        chip:SetWidth(w)
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", holder, "TOPLEFT", x, 0)
        chip:Show()
        x = x + w + (i < #words and gap or 0)
    end
    for i = #words + 1, #chips do chips[i]:Hide() end
    holder:SetSize(x, C.H)
    return holder
end

hintAnchor.enabled = function()
    if ns.db and ns.db.combatWarnings == false then return false end
    -- A shaman's class warnings stand in the reminders' column (Reminders.lua); only show this mover
    -- for Shaman when the optional Consumable Bar is enabled with warning pills active.
    local cls = ns.PlayerClass() or S.class
    if cls == "SHAMAN" then
        return ns.Consumables and ns.Consumables.Enabled() and ns.db.consumableWarnPills ~= false
    end
    if cls == "PALADIN" then return true end
    for _, m in ipairs(S.modules) do
        if m.hints and S.Active(m) then return true end
    end
    return false
end
-- One this character gets with the settings as they are: the spec's own, else one of the class's checks (CombatGuard.lua), else
-- what the consumables' bar asks for, else the trinket for riding, which every class can forget to change. That one keeps quiet
-- in a fight, and so in its preview, as food does. Word, icon, tone.
function hintAnchor.Pick(class, preview)
    local db = ns.db
    if class == "DRUID" and db.balanceNoMoonkin ~= false and S.Has("moonkinForm") then return "NO MOONKIN", 24858 end
    if class == "HUNTER" and S.Has("loneWolf") then
        if db.hunterPetOut ~= false then return "PET OUT", 883 end
    elseif class == "HUNTER" and db.hunterNoPet ~= false and ns.Hunter.CanHavePet() ~= false then return "NO PET", 883 end
    if class == "WARLOCK" and db.wlDemoNoPet ~= false and (S.Has("demonicBrand") or S.Has("demonicPact")) then return "NO PET", 688 end
    if class == "PALADIN" and db.protNoRF ~= false and S.Has("holyShield") and S.Knows("righteousFury") ~= false then return "NO RIGHTEOUS FURY", 25780 end
    if class == "PALADIN" and db.combatHint and not ns.PaladinHolyHealer() then return "NO BLESSING", 19740 end
    if class == "SHAMAN" and not hintAnchor.enabled() then return end
    local word, icon = ns.CombatGuard.Example(class)
    if word then return word, icon end
    word, icon = ns.Consumables.Example(preview)
    if word then return word, icon end
    if not preview and db.cgTrinketWarn ~= false then return "MOUNT TRINKET", { item = 11122 }, true end
end
function hintAnchor.previewWanted() return hintAnchor.Pick(ns.PlayerClass() or S.class, true) ~= nil end
function hints.Width(word, icon)
    if not hints.measure then hints.measure = ns.UI.Notice(UIParent, { pop = false }); hints.measure:Hide() end
    return hints.measure:SetNotice(word, nil, "miss", SpellTexture(icon))
end
-- How far its examples reach past it, whether or not they stand there now: what hangs beside it keeps clear of them.
function hintAnchor.captionExtra()
    local class, db = ns.PlayerClass() or S.class, ns.db
    local word, icon = hintAnchor.Pick(class)
    local width = word and hints.Width(word, icon) or 0
    if class == "PALADIN" and db.combatHint and (word == "NO RIGHTEOUS FURY" or word == "NO BLESSING") then
        -- The missing aura stands at the blessing's right.
        local aura, sign = ns.CombatGuard.Example(class)
        width = math.max(width, hints.Width("NO BLESSING", 19740) + (aura == "NO AURA" and hints.Width(aura, sign) or 0))
    end
    return math.max(0, width - hintAnchor.w)
end
hintAnchor.OnUnlock = function(on, preview)
    if on then
        local class = ns.PlayerClass() or S.class or "PALADIN"
        local word, icon, tone = hintAnchor.Pick(class, preview)
        hints.words.__sample = word and { word = word, at = 1e12, icon = icon, gold = tone } or nil
        if class == "PALADIN" and ns.db.combatHint and ns.PaladinSealUser()
            and not ns.SealChipOn() and not hints.words.palSeal then
            hints.words.__sampleSeal = { word = "NO SEAL", at = 1e12 + 1, icon = 20375 }
        else
            hints.words.__sampleSeal = nil
        end
        if word == "NO RIGHTEOUS FURY" and ns.db.combatHint then
            hints.words.__sample2 = { word = "NO BLESSING", at = 1e12 - 1, icon = 19740 }
        else
            hints.words.__sample2 = nil
        end
    else
        hints.words.__sample = nil
        hints.words.__sample2 = nil
        hints.words.__sampleSeal = nil
    end
    Lay()
    if ns.CombatGuard and ns.CombatGuard.SetUnlocked then pcall(ns.CombatGuard.SetUnlocked, on == true) end
    if not on then hintAnchor.rightExtra = nil end
end

-- ---------------------------------------------------------------------------------------------
-- A spell's readiness, as Hammer.lua tells it (its comments hold the measurements): isActive is plain
-- in a fight; isOnGCD only in the answer to SPELL_UPDATE_COOLDOWN; a cast seen without a readable
-- answer counts down from the spell's longest cooldown. "ready", "cooling" or nil (not known).
-- ---------------------------------------------------------------------------------------------
local WATCH_CLASS = SPELL_CLASS
local cdIdx = { byClass = {}, any = {}, byId = {}, shareGroup = {}, shareByClass = {}, shareAny = {}, shareById = {},
    nonMatch = {}, snap = {}, snapGen = 0, snapApi = nil }
S._resetNames = function()
    names = {}
    cdIdx.nonMatch = {}
end
S._bumpCdSnap = function()
    cdIdx.snapGen = cdIdx.snapGen + 1
end
local function AddKeyToIdMap(map, id, key)
    local cur = map[id]
    if cur == nil then
        map[id] = key
    elseif type(cur) == "table" then
        for i = 1, #cur do if cur[i] == key then return end end
        cur[#cur + 1] = key
    elseif cur ~= key then
        map[id] = { cur, key }
    end
end
function S.Watch(key, base)
    local w = watches[key]
    if not w then
        w = { key = key, base = base or 0 }
        watches[key] = w
        local owner = WATCH_CLASS[key]
        if owner then
            local bucket = cdIdx.byClass[owner]
            if not bucket then bucket = {}; cdIdx.byClass[owner] = bucket end
            bucket[#bucket + 1] = key
        else
            cdIdx.any[#cdIdx.any + 1] = key
        end
        local list = S.RANKS[key]
        if list then
            for i = 1, #list do AddKeyToIdMap(cdIdx.byId, list[i], key) end
        end
        cdNameMaps = {}
        cdIdx.nonMatch = {}
    end
    return w
end

-- ---------------------------------------------------------------------------------------------
-- Casts that restart the melee swing. The client sends no PLAYER_SWING for it: from the cast on the main hand waits
-- one full swing. The spell data states it: SpellInterrupts.InterruptFlags 0x8, not with Attributes[2] 0x20000, and
-- with Attributes[6] 0x2000000 only where the cast took time. Measured in wowsims/forever, EV-0334, and in recordings
-- of this client (Repentance, Healing Potion). Listed from build 1.60.1.71619 for the classes with a swing clock:
-- their own spells, the races', and what can be used from the bags in a fight. Channels are not measured and left out.
-- ---------------------------------------------------------------------------------------------
do
    local ALWAYS, TIMED = {}, {}
    local function Add(set, ids) for i = 1, #ids do set[ids[i]] = true end end
    -- Paladin: Holy Light, Divine Light, Flash of Light, Light's Vigil, Holy Wrath, Turn Undead, Repentance
    Add(ALWAYS, { 635, 639, 647, 1026, 1042, 3472, 10328, 10329, 25292, 458856,
        19750, 19939, 19940, 19941, 19942, 19943, 1310911, 1311590, 1311595, 2812, 10318, 2878, 5627, 10326, 20066 })
    -- Hammer of Wrath
    Add(TIMED, { 24239, 24274, 24275 })
    -- Shaman: Riptide, Healing Rain, Ghost Wolf, Totemic Call, Lightning Mastery, the three Calls
    Add(ALWAYS, { 408521, 1239242, 1239243, 415236, 2645, 1238640, 437009, 16166, 66842, 66843, 66844 })
    -- Lightning Bolt, Chain Lightning, Healing Wave, Lesser Healing Wave, Chain Heal
    Add(TIMED, { 403, 529, 548, 915, 943, 6041, 10391, 10392, 15207, 15208, 421, 930, 2860, 10605,
        331, 332, 547, 913, 939, 959, 8005, 10395, 10396, 25357, 8004, 8008, 8010, 10466, 10467, 10468, 1064, 10622, 10623 })
    -- Hunter: Feign Death, Trueshot Aura, Scare Beast, Dismiss Pet, Revive Pet
    Add(ALWAYS, { 5384, 1299346, 1299348, 19506, 20905, 20906, 1513, 14326, 14327, 2641, 982 })
    -- Races: War Stomp, Shadowmeld, Escape Artist, Read Leyline, Skysight
    Add(ALWAYS, { 20549, 20580, 20589, 1259705, 1259686 })
    -- Potions: healing, discolored, restored, the draughts, Restorative, Wildvine, sleep, Gift of Arthas, Noggenfogger
    Add(ALWAYS, { 439, 440, 441, 2024, 4042, 17534, 450106, 450107, 1244863, 1244864, 1244865, 1244866, 1244867, 1231578,
        1312698, 1312702, 21393, 21394, 11359, 11387, 15822, 24360, 6512, 11371, 16589 })
    -- Scrolls: Protection, Intellect, Stamina, Spirit, Agility, Strength; Cryoblast, Confuse Beast, Rebuke Elemental
    Add(ALWAYS, { 8091, 8094, 8095, 12175, 8096, 8097, 8098, 12176, 8099, 8100, 8101, 12178, 8112, 8113, 8114, 12177,
        8115, 8116, 8117, 12174, 8118, 8119, 8120, 12179, 440212, 1302309, 1309788, 1302301, 434754, 460928 })
    -- Oil of Immolation, Juju, crystals, anti-venom, Whipper Root Tuber, Lily Root, Magic Candle, Brimstone, sleep dusts
    Add(ALWAYS, { 11350, 16323, 16327, 16329, 15229, 15231, 15279, 7932, 7933, 23786, 1259326, 15700, 18832, 1337177, 143,
        700, 1090, 1337178 })
    -- Drinks and sweets; not 11008 and 11009, which the rums set off without being the cast
    Add(ALWAYS, { 5020, 5021, 5909, 11007, 11629, 26389, 19199, 24930, 29041, 27720, 27721, 27722, 27723,
        29332, 29333, 29334, 29335, 30018 })
    -- Gear and gadgets: cloaking devices, Goblin Mortar, Magnetic Displacer, Poultryizer, Ultra-Shrinker, Alarm-O-Bot,
    -- Burst of Knowledge, Eidolon Talisman, Abyss Shard, the transporters and the like
    Add(ALWAYS, { 4079, 13237, 1226001, 1270941, 23359, 23004, 15712, 443265, 29443, 1287768, 1289866, 6084, 8277, 21332,
        15646, 1302362, 1322303, 25112, 23442, 23453, 1269339 })
    -- Weapon and shield: oils, sharpening stones and weightstones, imbues; the familiars
    Add(ALWAYS, { 3594, 3595, 25117, 25118, 25119, 25120, 25121, 25122, 25123, 28898, 28891, 469647, 2828, 2829, 2830,
        9900, 16138, 22756, 430392, 3112, 3113, 3114, 9903, 16622, 463868, 471401, 6296, 1295720, 1296225, 1302217, 1302219,
        1302227, 1302283, 1302284, 1302304, 1302305, 1302306, 1302307, 1302308, 1302310, 1302311, 1302312,
        1296202, 1302285, 1302303 })
    S.SWING_RESTART = { always = ALWAYS, timed = TIMED }

    local MIN_CAST = 0.1    -- a cast that took time: begun at least this long before it went off
    local begun = {}        -- the cast that runs: guid, id, at
    local last = {}         -- the last restart, for /hc check: id, at
    local function Guid(v) return Plain(v) and type(v) == "string" and v ~= "" and v or nil end

    -- The player's UNIT_SPELLCAST_START, from a module whose class has spells of the second kind.
    function S.CastBegan(guid, id)
        begun.guid, begun.id, begun.at = Guid(guid), Plain(id) and id or nil, ns.Now()
    end

    -- Whether this UNIT_SPELLCAST_SUCCEEDED of the player's restarts the melee swing; a yes is kept for /hc check.
    -- Unread, or not known to have taken time where that decides: no. It is no swing: a clock takes it, nothing that
    -- counts or matches swings does.
    function S.RestartsSwing(guid, id)
        if not (Plain(id) and type(id) == "number") then return false end
        local now = ns.Now()
        if not ALWAYS[id] then
            if not TIMED[id] then return false end
            guid = Guid(guid)
            if not (guid and begun.guid == guid and begun.id == id and now - begun.at >= MIN_CAST) then return false end
        end
        last.id, last.at = id, now
        return true
    end

    function S.SwingRestartText()
        return last.id and ("%d/%.1fs"):format(last.id, ns.Now() - last.at) or "none"
    end
end

-- Spells that share one cooldown category in Forever's spell data (traps, shocks, Fire Blast and Ice Lance): name a
-- word of our own, then their rank keys, watched or not. A cooldown answer named for one of them answers for the
-- others too (S.CooldownEvent, scope "shared"), so a category that talents shorten (Survivalist's Discipline,
-- Reverberation, Improved Fire Blast) frees the partner as the client says, not at the untalented maximum.
local shareOf = {}
function S.Share(name, ...)
    local group = cdIdx.shareGroup[name]
    if not group then group = {}; cdIdx.shareGroup[name] = group end
    for i = 1, select("#", ...) do
        local key = select(i, ...)
        if shareOf[key] ~= name then
            shareOf[key] = name
            group[#group + 1] = key
            local owner = WATCH_CLASS[key]
            if owner then
                local bucket = cdIdx.shareByClass[owner]
                if not bucket then bucket = {}; cdIdx.shareByClass[owner] = bucket end
                bucket[#bucket + 1] = key
            else
                cdIdx.shareAny[#cdIdx.shareAny + 1] = key
            end
            local list = S.RANKS[key]
            if list then
                for j = 1, #list do cdIdx.shareById[list[j]] = name end
            end
            cdNameMaps = {}
            cdIdx.nonMatch = {}
        end
    end
end

-- The highest rank the player knows, else the first.
-- A rank matched by its name (S.Is) that the player has learned comes first: it is newer than the list
-- (else a new Raptor Strike rank is told by its name, yet its cooldown is asked of rank 1).
function S.Rank(key)
    local f = _G.IsPlayerSpell
    if f == rankAsk then
        local kept = rankOf[key]
        if kept then return kept end
    else
        rankOf, rankAsk = {}, f
    end
    local list = S.RANKS[key]
    if not list then return nil end
    local sure = true
    if f then
        local named = matched[key]
        if named then
            for id, yes in pairs(named) do
                if yes then
                    local ok, known = pcall(f, id)
                    if ok and Plain(known) and known == true then rankOf[key] = id; return id end
                    if not (ok and Plain(known)) then sure = false end
                end
            end
        end
        for i = #list, 1, -1 do
            local ok, known = pcall(f, list[i])
            if ok and Plain(known) and known == true then rankOf[key] = list[i]; return list[i] end
            if not (ok and Plain(known)) then sure = false end
        end
    end
    if sure and f then rankOf[key] = list[1] end
    return list[1]
end

local function CooldownInfo(id)
    local cSpell = _G.C_Spell
    local get = cSpell and cSpell.GetSpellCooldown
    if type(get) ~= "function" then return nil, nil end
    local ok, info = pcall(get, id)
    if ok and Plain(info) and type(info) == "table" then return info, get end
    return nil, get
end

-- scope: "full" in the answer to SPELL_UPDATE_COOLDOWN for this spell (or all), "shared" in one for a spell of its
-- shared category (S.Share), "gcd" in one for the global cooldown's category; nil a look in between. As Hammer.lua
-- (CooldownScope, Cooldown): isOnGCD is believed in any answer, a cast is acknowledged by a full one; a shared one
-- acknowledges it only on positive evidence, its own cooldown active and not the global one (a foreign event never
-- makes a pending cast ready on an inactive answer).
-- A spell off the global cooldown (watch.offGCD: Judgement) gets no isOnGCD from the client at all: active is its own.
function S.Ready(key, scope, rankId)
    if scope == true then scope = "full" end
    local scoped = scope ~= nil
    local w = watches[key]
    if not w then return nil end
    local id = rankId or S.Rank(key)
    local active
    local info = id and CooldownInfo(id) or nil
    if info then
        local a = info.isActive
        if Plain(a) and type(a) == "boolean" then active = a end
        if active == true and scoped then
            local gcd = info.isOnGCD
            if Plain(gcd) and gcd == true then w.cd = "gcd"
            elseif Plain(gcd) and gcd == false then w.cd = "cooling"
            else w.cd = w.offGCD and "cooling" or nil end
        end
    end
    local dur = w.castDur or w.base
    if w.castPending then
        local now = ns.Now()
        if (scope == "full" and (active == true or (active ~= nil and now > w.castAt)))
            or (scope == "shared" and active == true and w.cd == "cooling")
            or now >= w.castAt + dur then
            w.castPending = nil
        else
            w.cd = "cooling"
            return "cooling"
        end
    end
    if active == false then w.cd = "ready"; return "ready" end
    if active == true then
        if w.cd == "gcd" then return "ready" end
        if w.cd == "cooling" or w.offGCD then return "cooling" end
        return nil
    end
    if w.castAt then return ns.Now() < w.castAt + dur and "cooling" or "ready" end
    if w.cd == "ready" then return "ready" end
    return nil
end

-- The player cast a rank of it (optional dur overrides w.base for an asymmetric shared-category cooldown).
function S.Cast(key, dur)
    local w = watches[key]
    if not w then return end
    w.castAt = ns.Now()
    w.castDur = (type(dur) == "number" and dur > 0) and dur or nil
    w.castPending = true
    w.cd = "cooling"
    local snap = cdIdx.snap[key]
    if snap then snap.gen = -1 end
end

-- Clear a watch's local cast/cooldown state immediately (e.g. Rogue Preparation resetting Shank).
function S.ResetCooldown(key)
    local w = watches[key]
    if not w then return end
    w.castAt, w.castDur, w.castPending = nil, nil, nil
    w.cd = "ready"
    local snap = cdIdx.snap[key]
    if snap then snap.gen = -1 end
    local id = S.Rank(key)
    local info = id and CooldownInfo(id)
    if info then
        local a, gcd = info.isActive, info.isOnGCD
        if Plain(a) and a == true and Plain(gcd) and gcd == true then
            w.cd = "gcd"
        end
    end
end

-- Remaining seconds from an observed cast while cooling, or nil when ready or unknown.
function S.CooldownLeft(key, now, knownReady)
    if (knownReady or S.Ready(key)) ~= "cooling" then return nil end
    local w = watches[key]
    local dur = w and (w.castDur or w.base)
    if not (w and w.castAt and dur and dur > 0) then return nil end
    local left = w.castAt + dur - (now or ns.Now())
    if left < 0 then return nil end
    return left
end

-- A cooldown event: which watches it may answer for (its spell's ranks, or all where it names none).
-- SPELL_UPDATE_COOLDOWN's spellID, baseSpellID, category and startRecoveryCategory (not only the first: the base ID
-- and the global cooldown's category answer for a spell too, Hammer.lua CooldownScope).
-- A spell of a shared category (S.Share) answers for its partners too, as "shared".
local cooldownRead
local function MatchIdBucket(hit, key)
    if hit == nil then return false end
    if hit == key then return true end
    if type(hit) == "table" then
        for i = 1, #hit do if hit[i] == key then return true end end
    end
    return false
end
local function ReadyList(list, all, gcd, shared, id, base, directHit, directBase, needName)
    if not list then return end
    if not directHit and not directBase and not shared and not needName then
        if all or gcd then
            local scope = all and "full" or "gcd"
            for i = 1, #list do S.Ready(list[i], scope) end
        end
        return
    end
    for i = 1, #list do
        local key = list[i]
        if all or MatchIdBucket(directHit, key) or MatchIdBucket(directBase, key)
            or (needName and (S.Is(key, id) or S.Is(key, base))) then
            S.Ready(key, "full")
        elseif shared and shareOf[key] == shared then
            S.Ready(key, "shared")
        elseif gcd then
            S.Ready(key, "gcd")
        end
    end
end
-- Unrelated cooldowns are common. Only scan ranks for a localized name that
-- belongs to a watch or one of its partners. Leave late names on the retry
-- list until the client supplies them. A hit still takes the normal S.Is path,
-- including learning a new rank and resolving a shared cooldown in list order.
local function IndexNames(index, list)
    if not list then return end
    for i = 1, #list do
        local key = list[i]
        local name = S.Name(key)
        if name then index.names[name] = true
        else index.pending[key] = true; index.hasPending = true end
    end
end
local function WatchesName(class, first, second)
    if not (first or second) then return false, true end
    if not class then return true, false end
    local index = cdNameMaps[class]
    if not index then
        index = { names = {}, pending = {}, hasPending = false, retryAt = 0 }
        IndexNames(index, cdIdx.byClass[class])
        IndexNames(index, cdIdx.any)
        IndexNames(index, cdIdx.shareByClass[class])
        IndexNames(index, cdIdx.shareAny)
        cdNameMaps[class] = index
    elseif index.hasPending then
        local now = ns.Now()
        if now >= index.retryAt then
            index.retryAt = now + 1.5
            local still = false
            for key in pairs(index.pending) do
                local name = S.Name(key)
                if name then index.names[name], index.pending[key] = true, nil
                else still = true end
            end
            index.hasPending = still
        end
    end
    return index.names[first] or index.names[second], not index.hasPending
end
local function FindSharedIn(list, id, base)
    if not list then return nil end
    for i = 1, #list do
        local key = list[i]
        if S.Is(key, id) or S.Is(key, base) then return shareOf[key] end
    end
end
local function ReadyDirectHit(hit)
    if type(hit) == "string" then
        S.Ready(hit, "full")
    elseif type(hit) == "table" then
        for i = 1, #hit do S.Ready(hit[i], "full") end
    end
end
local function ReadyForeignHit(hit, class)
    if type(hit) == "string" then
        if WATCH_CLASS[hit] and WATCH_CLASS[hit] ~= class then S.Ready(hit, "full") end
    elseif type(hit) == "table" then
        for i = 1, #hit do
            local k = hit[i]
            if WATCH_CLASS[k] and WATCH_CLASS[k] ~= class then S.Ready(k, "full") end
        end
    end
end
function S.CooldownHandled()
    return dispatching ~= nil and cooldownRead == dispatching
end
function S.CooldownEvent(id, base, _, recovery)
    -- The same event handed to several modules of a class (a warrior's Arms, Fury and tank tile): its answers are read
    -- once (else every watch's cooldown is asked three times an event). Outside a hand-out, every call reads.
    if dispatching then
        if cooldownRead == dispatching then return end
        cooldownRead = dispatching
    end
    -- No table or closure per event (a fight's steady events allocate nothing).
    local plainId = Plain(id) and type(id) == "number" and id or nil
    local plainBase = Plain(base) and type(base) == "number" and base or nil
    local all = Plain(id) and id == nil
    local constants = _G.Constants
    local consts = constants and constants.SpellCooldownConsts
    local gcdCategory = consts and consts.GLOBAL_RECOVERY_CATEGORY
    local gcd = type(gcdCategory) == "number" and Plain(gcdCategory) and type(recovery) == "number" and Plain(recovery) and recovery == gcdCategory
    local class = ClassNow()
    if all then
        cdIdx.snapGen = cdIdx.snapGen + 1
        if class then
            ReadyList(cdIdx.byClass[class], true)
            ReadyList(cdIdx.any, true)
        else
            for key in pairs(watches) do S.Ready(key, "full") end
        end
        return
    end
    if plainBase == plainId then plainBase = nil end
    local directHit = plainId and cdIdx.byId[plainId] or nil
    local directBase = plainBase and cdIdx.byId[plainBase] or nil
    local shared = (plainId and cdIdx.shareById[plainId]) or (plainBase and cdIdx.shareById[plainBase]) or nil
    local needName = false
    if not directHit and not directBase and not shared then
        -- O(1) negative cache for known unrelated foreign spell IDs (invalidated on ForgetNames / Watch / Share / API swap).
        local nm = cdIdx.nonMatch
        local cSpell = _G.C_Spell
        local get = cSpell and cSpell.GetSpellName
        if get == spellNameApi and (not plainId or nm[plainId]) and (not plainBase or nm[plainBase]) then
            if not gcd then return end
        else
            local n1 = plainId and SpellName(plainId) or nil
            local n2 = plainBase and SpellName(plainBase) or nil
            local matchedName, complete = WatchesName(class, n1, n2)
            needName = matchedName == true
            if not needName and complete and class then
                if plainId and n1 then nm[plainId] = true end
                if plainBase and n2 then nm[plainBase] = true end
            end
        end
    end
    if not (needName or directHit or directBase or shared or gcd) then return end
    cdIdx.snapGen = cdIdx.snapGen + 1
    -- O(1) direct fast-path: single known watched spell without GCD or shared category.
    if not gcd and not shared and not needName then
        if directHit then ReadyDirectHit(directHit) end
        if directBase then ReadyDirectHit(directBase) end
        return
    end
    if needName then
        -- Unknown ID (e.g. a future rank matched by localized name): check only the player's class shares.
        if class then
            shared = FindSharedIn(cdIdx.shareByClass[class], id, base) or FindSharedIn(cdIdx.shareAny, id, base)
        else
            for key, name in pairs(shareOf) do
                if S.Is(key, id) or S.Is(key, base) then shared = name; break end
            end
        end
    end
    if class then
        ReadyList(cdIdx.byClass[class], false, gcd, shared, id, base, directHit, directBase, needName)
        ReadyList(cdIdx.any, false, gcd, shared, id, base, directHit, directBase, needName)
        -- If a direct ID hit belongs to another class (e.g. direct unit test call), still honor that O(1) hit.
        if directHit then ReadyForeignHit(directHit, class) end
        if directBase then ReadyForeignHit(directBase, class) end
        if shared then
            local grp = cdIdx.shareGroup[shared]
            if grp then
                for i = 1, #grp do
                    local k = grp[i]
                    if watches[k] and WATCH_CLASS[k] and WATCH_CLASS[k] ~= class
                        and not MatchIdBucket(directHit, k) and not MatchIdBucket(directBase, k) then
                        S.Ready(k, "shared")
                    end
                end
            end
        end
    else
        for key in pairs(watches) do
            if MatchIdBucket(directHit, key) or MatchIdBucket(directBase, key)
                or (needName and (S.Is(key, id) or S.Is(key, base))) then
                S.Ready(key, "full")
            elseif shared and shareOf[key] == shared then
                S.Ready(key, "shared")
            elseif gcd then
                S.Ready(key, "gcd")
            end
        end
    end
end

-- The game's sweep and seconds on a Cooldown frame (Hammer.lua, Sweep): its duration object, never read.
function S.Sweep(cooldown, key)
    if not (cooldown and C_Spell and C_Spell.GetSpellCooldownDuration) then return false end
    local id = S.Rank(key)
    if not id then return false end
    local ok, duration = pcall(C_Spell.GetSpellCooldownDuration, id, true)
    if not ok or not duration then return false end
    local okSet = pcall(cooldown.SetCooldownFromDurationObject, cooldown, duration, true)
    return okSet
end

-- ---------------------------------------------------------------------------------------------
-- /hc check: one block for the specs. Profiles and talents, events, the lines, every module's state
-- and last decisions, and the probes. Words and counts only.
-- ---------------------------------------------------------------------------------------------
local TF = S.TF

-- The probes' names, for the reader of a report.
local PROBES = {
    "BLOCK flags", "aura bars", "threat state", "enemy auras", "extra-attack colour", "Judgement miss colour",
    "power curve", "stance/form", "Death Mark lines", "Hunter's Mark aura", "pet in combat", "tracking/creature",
    "own kill colour", "weave timing",
}

-- Lines of at most 80 characters (CheckWindow sizes itself by them), each "SP " first: a label, then
-- its parts, carried on to further lines where they do not fit.
local CHECK_W = 80
-- prefix: "SP" for this block; Events.lua's own block ("HC") takes the same way.
local function Wrap(out, label, parts, prefix)
    prefix = prefix or "SP"
    local line = prefix .. " " .. label .. ":"
    for _, part in ipairs(parts) do
        part = tostring(part):sub(1, CHECK_W - 6)
        if #line + 1 + #part > CHECK_W then
            out[#out + 1] = line
            line = prefix .. "  " .. part
        else
            line = line .. " " .. part
        end
    end
    out[#out + 1] = line
end
S.Wrap = Wrap

-- Seconds since a moment of ns.Now(), for the report ("12s"); "?" where there is none.
function S.Ago(at)
    if type(at) ~= "number" then return "?" end
    return string.format("%.0fs", math.max(0, math.min(9999, ns.Now() - at)))
end

-- A setting's value in a few plain characters: T/F, a short number, a short word.
-- Custom sound file paths are redacted so /hc check never exposes player filenames.
function S.Short(v)
    if v == true then return "T" elseif v == false then return "F" end
    if type(v) == "number" then return (string.format("%.2f", v):gsub("0+$", ""):gsub("%.$", "")) end
    if type(v) == "string" then
        if v:sub(1, 5) == "file:" then return "file:custom" end
        return v:sub(1, 16)
    end
    return "?"
end

-- A module's settings that differ from their defaults (only keys of its own defaults; places and the addon's
-- own keys left out): "armsDance=F".
function S.ChangedOptions(keys)
    local db, out = ns.db, {}
    if not db then return out end
    local list = {}
    for key in pairs(keys) do list[#list + 1] = key end
    table.sort(list)
    for _, key in ipairs(list) do
        local default, v = ns.DEFAULTS[key], db[key]
        if v ~= nil and v ~= default and not (ns.INTERNAL_KEYS and ns.INTERNAL_KEYS[key]) then
            out[#out + 1] = key .. "=" .. S.Short(v)
        end
    end
    return out
end

-- Each talent's class, for the report.
local TALENT_CLASS = {
    holyShield = "PALADIN", holyShock = "PALADIN", divineFavor = "PALADIN", infusionOfLight = "PALADIN", lightsVigil = "PALADIN",
    shieldsworn = "PALADIN", reckoning = "PALADIN", redoubt = "PALADIN", swiftJudgement = "PALADIN", templarsBulwark = "PALADIN",
    sealOfCommand = "PALADIN", sacredArbiter = "PALADIN", vengeance = "PALADIN", championOfTheLight = "PALADIN",
    unsealedWrath = "PALADIN", improvedJudgement = "PALADIN",
    shieldSlam = "WARRIOR", defiance = "WARRIOR", lastStand = "WARRIOR", recklessSwings = "WARRIOR", flurry = "WARRIOR",
    goreDrinker = "WARRIOR", improvedWhirlwind = "WARRIOR", weaponmaster = "WARRIOR",
    mortalStrike = "WARRIOR", bloodthrill = "WARRIOR", spearingStrike = "WARRIOR", tacticalMastery = "WARRIOR", bloodthirst = "WARRIOR",
    lacerate = "DRUID", primalBite = "DRUID", shiftingPower = "DRUID", omenOfClarity = "DRUID", eclipse = "DRUID",
    moonkinForm = "DRUID", dreamstate = "DRUID", wildGrowth = "DRUID", swiftmend = "DRUID",
    deathMark = "ROGUE", venom = "ROGUE", mutilate = "ROGUE", bloodSplatter = "ROGUE",
    adrenalineRush = "ROGUE", bladeFlurry = "ROGUE", riposte = "ROGUE", hackAndSlash = "ROGUE",
    flashOfSteel = "ROGUE", bootKnife = "ROGUE", ghostlyStrike = "ROGUE", hemorrhage = "ROGUE", premeditation = "ROGUE",
    improvedSliceAndDice = "ROGUE",
    exposePrey = "HUNTER", striderKick = "HUNTER", laceratingStrikes = "HUNTER",
    loneWolf = "HUNTER", improvedTracking = "HUNTER", rapidKilling = "HUNTER", summonHawk = "HUNTER", sniperShot = "HUNTER",
    maelstromWeapon = "SHAMAN", stormstrike = "SHAMAN", trialByFire = "SHAMAN",
    lightningMastery = "SHAMAN", elementalFocus = "SHAMAN", waterShield = "SHAMAN", manaTideTotem = "SHAMAN", riptide = "SHAMAN",
    missileBarrage = "MAGE", heatingUp = "MAGE", fingersOfFrost = "MAGE", iceBarrier = "MAGE", coldSnap = "MAGE",
    arcanePower = "MAGE", presenceOfMind = "MAGE", wintersChill = "MAGE", improvedScorch = "MAGE",
    wrack = "WARLOCK", nightfall = "WARLOCK", demonicPact = "WARLOCK", demonicBrand = "WARLOCK",
    conflagrate = "WARLOCK", baneOfHavoc = "WARLOCK", decimation = "WARLOCK", shadowAndFlame = "WARLOCK",
    shadowform = "PRIEST", improvedMindFlay = "PRIEST", earlyDemise = "PRIEST",
    prayerOfMending = "PRIEST", penance = "PRIEST", innerFocus = "PRIEST", powerInfusion = "PRIEST",
}
S.TALENT_CLASS = TALENT_CLASS

-- ---------------------------------------------------------------------------------------------
-- What each feature of the class does, as far as its switch and the talents tell it (a copy of /hc check says for
-- every module whether it is on, and why not). Each entry: { part, switch, talents, but }:
--   switch    the setting, "auto"/"on"/"off" or true/false; nil where the feature has none
--   talents   any one of them makes "auto" (or a switch that is on) live; "known:<key>" a known spell (S.Knows);
--             nil: no talent asked (the role or the form decide, the module's own check says which)
--   but       why "auto" leaves it off although a talent speaks for it (a build it is not for), else nil
-- Mirrors the modules' own TileOn/…On (Arms.lua, Mage.lua, …); a module may say it better through m.State(m) ->
-- on, why. Not a second decision: nothing shown depends on it, the report only.
-- ---------------------------------------------------------------------------------------------
S.FEATURES = {
    arms = { { "tile", "armsTile", { "mortalStrike", "bloodthrill", "spearingStrike" } } },
    fury = { { "tile", "furyTile", { "recklessSwings", "flurry", "goreDrinker", "bloodthirst" } },
        { "rotation", "furyRotation", { "bloodthirst" } }, { "reckless", "furyReckless", { "recklessSwings" } },
        { "flurry", "furyFlurry", { "flurry" } }, { "goreDrinker", "furyGoreDrinker", { "goreDrinker" } },
        { "spear", "furySpear", { "spearingStrike" } } },
    warriorTank = { { "tile", "warriorTauntTile", { "shieldSlam", "defiance" } },
        { "card", "warriorTauntCard", { "shieldSlam", "defiance" } }, { "block", "warriorBlock", { "shieldSlam", "defiance" } } },
    prot = { { "shield", "protShield", { "holyShield" } }, { "taunt", "protTaunt", { "holyShield" } } },
    bearTank = { { "tile", "bearGrowlTile" }, { "card", "bearGrowlCard" }, { "loose", "bearLoose" } },
    feral = { { "tile", "feralTile", { "shiftingPower", "omenOfClarity" } } },
    balance = { { "tile", "balanceTile", { "eclipse" } }, { "noMoonkin", "balanceNoMoonkin", { "moonkinForm" } } },
    rogue = {
        { "assa", "rogueAssaTile", { "mutilate", "venom", "bloodSplatter" } },
        { "combat", "rogueCombatTile", { "adrenalineRush", "bladeFlurry", "flashOfSteel", "hackAndSlash", "riposte", "known:shank" } },
        { "sub", "rogueSubTile", { "deathMark", "hemorrhage", "ghostlyStrike" } },
        { "mark", "rogueDeathMark", { "deathMark" } },
    },
    hunter = { { "weave", "hunterWeave", { "striderKick", "exposePrey" }, function()
            local on, why = ns.Hunter.WeaveWhy()
            return on == false and why or nil
        end }, { "hawk", "hunterHawk", { "summonHawk" } },
        { "sniper", "hunterSniper", { "sniperShot" } }, { "petOut", "hunterPetOut", { "loneWolf" } },
        { "noPet", "hunterNoPet", { "known:callPet", "known:tameBeast" } }, { "track", "hunterTrack", { "improvedTracking" } } },
    enhancement = { { "tile", "enhTile", { "maelstromWeapon", "stormstrike" } } },
    elemental = { { "tile", "eleTile", { "lightningMastery", "elementalFocus" } } },
    healers = {
        { "holyPaladin", "healPaladin", { "infusionOfLight", "lightsVigil" } },
        { "restoShaman", "healShaman", { "riptide" } },
        { "restoDruid", "healDruid", { "wildGrowth", "swiftmend" } },
        { "healerPriest", "healPriest", { "prayerOfMending", "penance", "powerInfusion" } },
    },
    raidAssist = { { "mana", "raidMana" } },
    mage = { { "arcane", "mageArcane", { "arcanePower", "missileBarrage" } }, { "fire", "mageFire", { "heatingUp" } },
        { "frost", "mageFrost", { "fingersOfFrost", "iceBarrier" }, function()
            local on, why = ns.Mage.FrostWhy()
            return on == false and why or nil
        end },
        { "scorch", "mageScorch", { "improvedScorch" } }, { "scorchTimer", "mageScorchTimer", { "improvedScorch" } } },
    warlock = { { "aff", "wlAff", { "wrack", "nightfall" } }, { "demo", "wlDemo", { "demonicBrand" } },
        { "destro", "wlDestro", { "conflagrate", "baneOfHavoc" } } },
    priest = { { "tile", "priestTile", { "shadowform", "improvedMindFlay", "known:mindFlay" } } },
    extra = { { "cards", "xaShow" } },
    interrupts = { { "cards", "interruptCard" } },
    pull = { { "light", "pullLight" } },
    realLoot = { { "reminder", "realLoot" } },
    lootFeed = { { "lines", "lootFeed" } },
    combatGuard = { { "guard", "combatGuard" } },
    endgameProcs = { { "procs", "endgameProcs" }, { "potions", "combatPotions" }, { "ward", "fearWard" } },
    pullOpener = { { "opener", "pullOpener" } },
    combatTimer = { { "timer", "combatTimer" } },
    consumables = { { "bar", "consumables" } },
    trinkets = { { "dock", "trinkets" } },
    tankCDs = { { "timers", "tankCDTimers" } },
}

-- The specs of each class by their talents (the head of /hc check): { short name, talents }.
S.SPECS = {
    WARRIOR = { { "arms", { "mortalStrike", "bloodthrill", "spearingStrike" } },
        { "fury", { "bloodthirst", "recklessSwings", "flurry", "goreDrinker" } }, { "prot", { "shieldSlam", "defiance" } } },
    PALADIN = { { "prot", { "holyShield" } },
        { "ret", { "unsealedWrath", "championOfTheLight", "vengeance", "sacredArbiter" } },
        { "holy", { "holyShock", "infusionOfLight", "lightsVigil" } } },
    DRUID = { { "bear", { "lacerate", "primalBite" } }, { "feral", { "shiftingPower", "omenOfClarity" } },
        { "balance", { "eclipse", "moonkinForm" } }, { "resto", { "wildGrowth", "swiftmend" } } },
    ROGUE = {
        { "assa", { "mutilate", "venom", "bloodSplatter" } },
        { "combat", { "adrenalineRush", "bladeFlurry", "flashOfSteel", "hackAndSlash", "riposte" } },
        { "sub", { "deathMark", "hemorrhage", "ghostlyStrike" } },
    },
    HUNTER = { { "surv", { "striderKick", "exposePrey" } }, { "bm", { "summonHawk" } }, { "mm", { "sniperShot" } } },
    SHAMAN = { { "enh", { "maelstromWeapon", "stormstrike" } }, { "ele", { "lightningMastery", "elementalFocus" } },
        { "resto", { "riptide", "manaTideTotem" } } },
    MAGE = { { "arcane", { "arcanePower", "missileBarrage" } }, { "fire", { "heatingUp" } },
        { "frost", { "fingersOfFrost", "iceBarrier" } } },
    WARLOCK = { { "aff", { "wrack", "nightfall" } }, { "demo", { "demonicBrand", "demonicPact" } },
        { "destro", { "conflagrate", "baneOfHavoc" } } },
    PRIEST = { { "shadow", { "shadowform", "improvedMindFlay" } }, { "holy", { "prayerOfMending" } },
        { "disc", { "penance", "powerInfusion" } } },
}

-- Whether any of the talents is there: true, false (all read, none), nil (none there, one or more unread).
local function AnyTalent(list)
    local unread = false
    for _, key in ipairs(list) do
        local known = key:match("^known:(.+)$")
        local v
        if known then v = S.known[known] else v = S.talent[key] end
        if v == true then return true end
        if v == nil then unread = true end
    end
    if unread then return nil end
    return false
end

-- The specs the talents show, "arms+prot", or "none" ("?" where nothing could be read).
local WARRIOR_ARMS_DEEP = { "mortalStrike", "bloodthrill" }
function S.SpecLabel(class)
    class = class or ns.PlayerClass() or S.class
    local list, unread = {}, false
    for _, spec in ipairs(S.SPECS[class] or {}) do
        -- 17/34/0 Fury takes Spearing Strike alongside Bloodthirst: count Spearing Strike as Arms only without Bloodthirst.
        local talents = (class == "WARRIOR" and spec[1] == "arms" and S.Has("bloodthirst")) and WARRIOR_ARMS_DEEP or spec[2]
        local any = AnyTalent(talents)
        if any == true then list[#list + 1] = spec[1] elseif any == nil then unread = true end
    end
    if #list > 0 then
        local label = table.concat(list, "+")
        if #label > 20 then label = label:gsub("balance", "bal") end
        return label
    end
    -- A paladin without Holy Shield plays Retribution's twist (no talent of its own decides it).
    if class == "PALADIN" and not unread then return "ret" end
    return unread and "?" or "none"
end

-- One feature's state: "on", "off(option)", "off(noTalent)", "?(unread)".
local function FeatureState(f)
    local db = ns.db or {}
    local v = f[2] and db[f[2]]
    if f[2] and (v == false or v == "off") then return false, "option:" .. f[2] end
    if v == "on" or not f[3] then return true end
    local any = AnyTalent(f[3])
    if any == true then
        local own = f[4] and f[4]()
        if own then return false, own end
        return true
    end
    local first = f[3][1]:gsub("^known:", "")
    if any == nil then return nil, "unread:" .. first end
    return false, "noTalent:" .. first
end

-- A module's state for the report: on (true/false/nil), why, and its features' parts ("arcane=on").
function S.ModuleState(m)
    local parts = {}
    if not (ns.db and ns.db.enabled ~= nil) then return nil, "noSettings", parts end
    if m.State then
        local ok, on, why, extra = pcall(m.State, m)
        if ok then return on, why, type(extra) == "table" and extra or parts end
        Fail(m, on)
    end
    -- A module that says its own state in its check ("active=yes" / "active=no why=…"): that answer, so that the head's
    -- "HC modules" and the module's own line agree.
    if m.Check then
        local said
        pcall(m.Check, m, function(part)
            if said == nil then
                local yes, rest = tostring(part):match("^active=(%a+)%s*(.*)$")
                if yes == "yes" or yes == "no" then said = { yes == "yes", rest:match("why=(%S+)") } end
            end
        end)
        if said then return said[1], (not said[1]) and said[2] or nil, parts end
    end
    local list = S.FEATURES[m.key]
    if not list then return true, nil, parts end
    local anyOn, firstWhy, unread = false, nil, false
    for _, f in ipairs(list) do
        local on, why = FeatureState(f)
        if #list > 1 then parts[#parts + 1] = f[1] .. "=" .. (on == true and "on" or (on == false and "off" or "?")) end
        if on == true then anyOn = true elseif on == nil then unread = true end
        firstWhy = firstWhy or why
    end
    if anyOn then return true, nil, parts end
    if unread then return nil, firstWhy, parts end
    return false, firstWhy, parts
end

-- The modules of the player's class (and those of every class), in their order.
function S.MyModules()
    local list = {}
    for _, m in ipairs(S.modules) do if S.Active(m) then list[#list + 1] = m end end
    return list
end

function S.CheckLines()
    local out = {}
    local class = ns.PlayerClass() or S.class or "?"
    -- Only the player's own class's talents: a report a player can read, not every class's list (/hc check is usable
    -- for every spec).
    local keys = {}
    for key in pairs(S.TALENTS) do
        if TALENT_CLASS[key] == class then keys[#keys + 1] = key end
    end
    table.sort(keys)
    local talents = {}
    for _, key in ipairs(keys) do talents[#talents + 1] = key .. "=" .. TF(S.talent[key]) end
    if #talents == 0 then talents[1] = "none of this class" end
    Wrap(out, "talents " .. tostring(class):sub(1, 12) .. (S.refreshPending and " (pending)" or ""), talents)
    local missing = {}
    for event in pairs(wanted) do if S.registered[event] == false then missing[#missing + 1] = event end end
    table.sort(missing)
    if #missing == 0 then missing[1] = "all heard" end
    if S.profileMissing then missing[#missing + 1] = "profile=" .. S.profileMissing end
    Wrap(out, "events", missing)
    Wrap(out, "own lines", { S.linesWhy == nil and "on" or tostring(S.linesWhy),
        "digits=" .. (ns.specDigitsOn and "on" or "off") })
    -- Icons the game did not hand over (S.IconMiss): drawn as none; the spell ID, rank key or item and why.
    local misses = {}
    for key, e in pairs(S.iconMisses) do misses[#misses + 1] = key:sub(1, 24) .. "=" .. tostring(e.why) .. "x" .. e.n end
    table.sort(misses)
    Wrap(out, "icons", #misses == 0 and { "all resolved" } or misses)
    -- The warnings' column (notices), while one shows: each by its reason and signal, and the column's one
    -- width (no line without one: the spec block keeps its length).
    local warned = {}
    for id, plate in pairs(hints.byId) do
        warned[#warned + 1] = tostring(id):sub(1, 18) .. "=" .. tostring(rawget(plate, "hpTone") or "?")
    end
    table.sort(warned)
    if #warned > 0 then
        warned[#warned + 1] = "w=" .. tostring(hints.width or 0)
        Wrap(out, "warnings", warned)
    end
    if next(warnStack.nodes) then
        local wsParts = { "active=" .. tostring(warnStack.activeCount or 0) }
        local activeKeys = {}
        for i = 1, #warnStack.ordered do
            local node = warnStack.ordered[i]
            if node and node.active then activeKeys[#activeKeys + 1] = tostring(node.key):sub(1, 20) end
        end
        if #activeKeys > 0 then wsParts[#wsParts + 1] = "order=" .. table.concat(activeKeys, ",") end
        local aura = warnStack.nodes.cg_paladinAura
        if aura and aura.active and aura.side and aura.dockX then
            wsParts[#wsParts + 1] = aura.dockX > 0 and "aura=paired" or "aura=below"
        end
        if warnStack.pendingRelink then wsParts[#wsParts + 1] = "relink=pending" end
        Wrap(out, "warn stack", wsParts)
    end
    local layoutParts = {}
    local dockMode = S.SideDockMode()
    if dockMode ~= "balanced" then layoutParts[#layoutParts + 1] = "dock=" .. dockMode end
    for _, a in ipairs(S.sideAnchors) do
        local link = ns.db and ns.db[a.key .. "Link"]
        if (link == "free" or link == "main") and S.Active(a.module) then
            layoutParts[#layoutParts + 1] = a.key .. "=" .. link
        end
    end
    if ns.db and type(ns.db.tileOrder) == "table" then
        local oKeys = {}
        for k in pairs(ns.db.tileOrder) do oKeys[#oKeys + 1] = k end
        table.sort(oKeys)
        for _, k in ipairs(oKeys) do
            local list = ns.db.tileOrder[k]
            if type(list) == "table" and #list > 0 then
                layoutParts[#layoutParts + 1] = "order:" .. tostring(k) .. "=" .. table.concat(list, ",")
            end
        end
    end
    if #layoutParts > 0 then Wrap(out, "tile layout", layoutParts) end
    -- The class's main place (S.MAIN_TILES): where it is, and which main tiles stand there now, each with how far under
    -- the place it stands (a hybrid's second tile). Places only, nothing of a fight.
    if S.MAIN_TILES[class] then
        local mx, my = S.MainPlace(class, true)
        local stands = {}
        for _, key in ipairs(S.MAIN_TILES[class]) do
            if MainStands(key) then
                local drop = key ~= "@twist" and S.MainDrop(key) or 0
                stands[#stands + 1] = key:gsub("^@", "") .. (drop > 0 and ("-" .. math.floor(drop + 0.5)) or "")
            end
        end
        if MainStands("abilityCardTile") then
            local drop = S.MainDrop("abilityCardTile")
            stands[#stands + 1] = "abilityCardTile" .. (drop > 0 and ("-" .. math.floor(drop + 0.5)) or "")
        end
        Wrap(out, "main place", { ("%s=%d,%d"):format(class:sub(1, 3), math.floor(mx + 0.5), math.floor(my + 0.5)),
            "stands=" .. (#stands > 0 and table.concat(stands, ",") or "none"),
            "adopted=" .. TF(ns.db and ns.db["mainSet" .. class]) })
    end
    -- Every module of the class, on or off with its reason, then its own check, its settings
    -- that differ from the defaults, its last decisions and its last error.
    for _, m in ipairs(S.MyModules()) do
        local on, why, parts = S.ModuleState(m)
        local head = on == true and "on" or (on == false and "off" or "?")
        table.insert(parts, 1, head .. (why and (" why=" .. tostring(why):sub(1, 40)) or ""))
        local hears, event = S.Hears(m)
        if not hears then parts[#parts + 1] = "noEvent=" .. tostring(event) end
        if m.Check then
            local ok, err = pcall(m.Check, m, function(part) parts[#parts + 1] = tostring(part) end)
            if not ok then
                Fail(m, err)
                parts[#parts + 1] = "check failed " .. ns.ErrorText(err):sub(1, 40)
            end
        end
        -- A module that knows its own state better says so in its check ("active=yes", "active=no why=form"): that
        -- answer stands in the head, once (else two heads can disagree for the tank modules).
        for i = 2, #parts do
            local yes, rest = tostring(parts[i]):match("^active=(%a+)%s*(.*)$")
            if yes == "yes" or yes == "no" then
                local own = rest:match("why=(%S+)")
                parts[1] = yes == "yes" and "on" or ("off" .. (own and (" why=" .. own:sub(1, 40)) or ""))
                rest = rest:gsub("why=%S+%s*", "", 1)
                if rest ~= "" then parts[i] = rest else table.remove(parts, i) end
                break
            end
        end
        if m.defaults then
            local changed = S.ChangedOptions(m.defaults)
            if #changed > 0 then parts[#parts + 1] = "opt " .. table.concat(changed, " ") end
        end
        Wrap(out, m.key, parts)
        -- Newest first; the same decision again and again (a module that notes each tick) stands once, with its count
        -- and the newest time.
        local list, prev, count = {}, nil, 0
        local function flush()
            if prev then
                list[#list + 1] = string.format("%.0fs:%s%s;", math.min(9999, ns.Now() - prev.at), prev.what,
                    count > 1 and (" x" .. count) or "")
            end
        end
        for i = 0, RECENT - 1 do
            local e = m.recent[((m.next - 1 - i - 1) % RECENT) + 1]
            if e then
                if prev and e.what == prev.what then count = count + 1
                else flush(); prev, count = e, 1 end
            end
        end
        flush()
        if #list > 0 then Wrap(out, m.key .. " last", list) end
        local e = ns.errors and ns.errors[m.key]
        if e then Wrap(out, m.key .. " err", { "n=" .. e.n, S.Ago(e.at), tostring(e.msg):sub(1, 60) }) end
    end
    local probes = {}
    for n = 1, #PROBES do
        local p = S.probes[n]
        if p then probes[#probes + 1] = n .. "=" .. p.result .. (p.why and ("(" .. p.why .. ")") or "") end
    end
    Wrap(out, "probes", #probes > 0 and probes or { "none seen yet" })
    if lastError then Wrap(out, "error", { tostring(lastError):sub(1, 70) }) end
    return out
end

-- ---------------------------------------------------------------------------------------------
-- The tile kit: the twist tile's pieces (Twist.lua, T.Kit) for the features' tiles, so that they look
-- as it does. Built on demand: Twist.lua loads before this file.
-- ---------------------------------------------------------------------------------------------
-- Shared tile geometry across every spec and class (32 px row height,
-- 44 x 32 wide icons, 32 x 32 square fields, 34 x 34 HUD signets), keeping every edge on whole pixels at 1.0.
S.TILE = { H = 32, ICON_W = 44, FIELD = 32, SMALL = 26, MID = 80, GAP = 4, GROUP_GAP = 10, PLAQUE_H = 18, PLAQUE_SIZE = 14,
    PLAQUE_MIN = 12,                         -- FitPlaque shrinks a plaque's word to 12 at most, then shortens it
    -- One measure for the same piece in every spec (the same building blocks, sizes and gaps for every class).
    LABEL_H = 16, LABEL_SIZE = 13,           -- LABEL_H: the height of a label's row
    LABEL_ROW = 14, LABEL_GAP = 6,           -- A state's word over a field (S.Label): 13 OUTLINE in a row of 14, 6 over it
    TAUNT_W = 58,                            -- the room TAUNT / TAUNTS takes (warrior, bear, Protection paladin)
    PLATE_W = 84, PLATE_SMALL_W = 56,        -- the plaque in a tile's middle (84 x 18; the small one 56 x 18)
    TIME_ROOM = 16,                          -- two digits of seconds at a head's right
    -- One figure one place: the time in the middle of its field (16 in a 32, 14 in a 26 or beside a corner chip, 16
    -- in a 34 HUD signet), the count in the corner chip at the bottom right (13 on raised, 16 high, 13 / 19 wide).
    TIME_SIZE = 16, TIME_SMALL = 14, TIME_CHIP = 14, TIME_SIGNET = 16, TIME_MINI = 13,
    COUNT_SIZE = 13, COUNT_H = 16, COUNT_W = 13, COUNT_WIDE = 19,
    WAIT_SHADE = 0.56,                       -- Waiting: drained and darkened to 0.56, opaque
    SWIPE = 0.45,                            -- the sweep at most this dark
    RUN_H = 2,                               -- Running: the foot line in the signal, inside the key line
    SEC_W = 30, SEC_H = 16, SEC_SIZE = 14,   -- the seconds' shaded field (top left); v2: TIME_* in the middle
    STACK_SIZE = 16,                         -- the stack count (top right); v2: COUNT_* in the corner chip
    TAG_H = 18, TAG_SIZE = 12,               -- Chips under a tile
    MARK_H = 18, MARK_SIZE = 12,             -- the MARK chip beside the target's nameplate
    MARKS_H = 3, MARKS_GAP = 2,              -- Marks under a plaque (UI.Marks)
    HINT_H = 24,                             -- A notice
    SIGNET = 34, PLATE_SIGNET = 26,          -- A signet in the HUD, at a nameplate (26)
    BAR_H = 32, BAR_TITLE_SIZE = 13,         -- HUD bars; title as a blade's head
    BAR_ICON = 26, BAR_TAG_SIZE = 12,        -- the bar's icon and its small tag left of the timer
}

-- A blade, the banner (UI.Banner): the floating HUD card with an icon at the left, a head
-- over a status line, a meta at the right on the head's line and a foot that counts down (the Pre-Cast Timer, the Loot
-- Real card, the ticket). 46 high; the icon 34 at LEAD 10, the text at LEAD + ICON + GAP (53), PAD 10 to the right; the
-- head 13 in the signal, the status 18, the meta and second line 12 dim, the foot 2. The compact one (OUT OF RANGE, the
-- combat log's hint): 32 high, the icon 24 at 8, the head 12, the line 14. (LEAD/GAP/PAD 9, MAIN 17, SUB 11,
-- CLOCK 13, BAR 3.)
S.BLADE = {
    H = 46, ICON = 34, EDGE = 3, LEAD = 10, GAP = 9, PAD = 10,
    HEAD = 13, MAIN = 18, SUB = 12, CLOCK = 12,
    BAR = 2,
    COMPACT_H = 32, COMPACT_ICON = 24, COMPACT_LEAD = 8, COMPACT_HEAD = 12, COMPACT_LINE = 14,
}

function S.Kit() return ns.Twist and ns.Twist.Kit end

-- The time's size in a field h high: 16 in a 32+, 14 in a 26 or beside a corner chip, 13 smaller.
function S.TimeSize(h, besideChip)
    local T = S.TILE
    if besideChip then return T.TIME_CHIP end
    if not (Plain(h) and type(h) == "number") or h >= T.FIELD then return T.TIME_SIZE end
    if h >= T.SMALL then return T.TIME_SMALL end
    return T.TIME_MINI
end

local function Measure(region, fallbackW, fallbackH)
    local okW, w = pcall(region.GetWidth, region)
    local okH, h = pcall(region.GetHeight, region)
    w = (okW and Plain(w) and type(w) == "number" and w > 0) and w or fallbackW
    h = (okH and Plain(h) and type(h) == "number" and h > 0) and h or fallbackH
    return w, h
end

-- A field: the key line round an icon cut to 0.15-0.85, on whole pixels; the game's sweep over
-- it at most 0.45 dark and, where it shows, the game's own countdown in the house font (16 in a 34, 14 in a 28, 13
-- smaller), with noCooldownCount so that OmniCC, EllesmereUI or ElvUI lay no second figure over it (UI.Cooldown). Its
-- states and figures come on demand: S.Lit / S.FieldState (ready, running, waiting, missing), S.SetTime (the time in the
-- middle), S.SetCount / S.NativeCount (the count in the corner chip), S.SetRun (the running foot line), S.SetMiss.
function S.Field(parent, size, iconKey, timeSize)
    local UI = ns.UI
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    -- Black round the icon, its corners cut by a step (the twist tile's ground).
    f.hpCell = S.Kit().Cell(f)
    local key = f.hpCell.ground
    f.hpKey = key
    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.15, 0.85, 0.15, 0.85)
    UI.Unsnap(key); UI.Unsnap(icon)
    f.icon = icon
    UI.IconVignette(f, icon, 1)
    if iconKey then S.SetIcon(f, iconKey) end
    local cooldown = UI.Cooldown(f, { size = timeSize or S.TimeSize(size), swipe = S.TILE.SWIPE })
    if cooldown then
        cooldown:SetAllPoints(icon)
        f.cooldown = cooldown
    end
    return f
end

-- What stands over a field's icon and sweep (time, count, foot line, missing frame): one frame a few levels over it.
local function Over(field)
    local over = rawget(field, "hpOver")
    if over then return over end
    over = CreateFrame("Frame", nil, field)
    over:SetAllPoints(field)
    over:SetFrameLevel(field:GetFrameLevel() + 4)
    field.hpOver = over
    return over
end

-- The time in the middle of the field, white, OUTLINE, the figures' drop (UI.FigureDrop); in a field 40 and wider
-- with a corner chip, in the middle of the room left of the chip and at 14, so that "3.8" keeps air to it (Holy Shield,
-- Maelstrom); a 34 field with a count shows its time as the running foot line instead (S.SetRun). opts: { size, chip }.
local Drop, SpecTone = ns.UI.FigureDrop, ns.UI.Tone

function S.FieldTime(field, opts)
    opts = opts or {}
    local fs = rawget(field, "hpTime")
    if not fs then
        fs = Over(field):CreateFontString(nil, "OVERLAY")
        fs:SetTextColor(1, 1, 1)
        field.hpTime = fs
    end
    local w, h = Measure(field, S.TILE.FIELD, S.TILE.FIELD)
    local chip = opts.chip
    if chip == nil then chip = rawget(field, "hpCount") ~= nil end
    -- A card's own picture is wide enough for both; its square field has the time at the top left then, as Vengeance has.
    local card = rawget(field, "hpCardW")
    local beside = chip and w >= 40 and not card
    local corner = chip and card == S.CARD.FIELD
    local nudge = S.Kit().TEXT_NUDGE
    local size = opts.size or (corner and S.TILE.TIME_CHIP) or (rawget(field, "hpCard") and S.CARD.TIME) or S.TimeSize(h, beside)
    ns.SetFont(fs, size, "OUTLINE")
    fs:ClearAllPoints()
    if corner then
        fs:SetPoint("TOPLEFT", field, "TOPLEFT", 4, -3)
    elseif beside then
        local room = w - (S.TILE.COUNT_W + 2)
        fs:SetPoint("CENTER", field, "LEFT", math.floor(room / 2 + 0.5) + nudge, Drop(size))
    else
        fs:SetPoint("CENTER", field, "CENTER", nudge, Drop(size) + S.CardUp(field))
    end
    fs.hpSize, fs.hpBeside = size, beside
    return fs
end

-- seconds: a plain number (UI.TimeText: whole from 10 on, one decimal under it), a text as it is, nil to clear.
function S.SetTime(field, value)
    local fs = rawget(field, "hpTime") or S.FieldTime(field)
    if value == nil or value == false then
        if field._timeKey ~= false then
            fs:SetText(""); fs:Hide()
            field._timeKey = false
        end
        return fs
    end
    local nextKey
    if type(value) == "number" then
        if Plain(value) then
            local key = value >= 10 and (1000 + math.floor(value)) or math.floor(math.max(0, value) * 10 + 1e-6)
            if field._timeKey == key then return fs end
            fs:SetText(ns.UI.TimeText(value))
            nextKey = key
        else
            fs:SetText("")
            nextKey = nil
        end
    else
        local s = tostring(value)
        if field._timeKey == s then return fs end
        fs:SetText(s)
        nextKey = s
    end
    fs:Show()
    field._timeKey = nextKey
    return fs
end

-- The count of the addon's own (charges of Shield Block, Holy Shield, Reckless Swings) in the corner chip, shown
-- from 1: the last charge is the most important figure. opts: { wide }.
function S.FieldCount(field, opts)
    local chip = rawget(field, "hpCount")
    if chip then return chip end
    chip = ns.UI.CountChip(Over(field), { field = field, wide = opts and opts.wide, up = S.CardFoot(field), plain = not S.CARD.ROW })
    if rawget(field, "hpCardW") then S.CardCount(chip) end
    chip:Hide()
    field.hpCount = chip
    -- A time already there moves beside the chip (a field 40 and wider).
    if rawget(field, "hpTime") then S.FieldTime(field) end
    return chip
end

function S.SetCount(field, count)
    local chip = S.FieldCount(field)
    if chip then chip:SetCount(count) end
    return chip
end

-- The figure of a count the game writes from its first stack on (Maelstrom, Heating Up), at the place of every count: a
-- plain one, so nothing stands there while it is empty. The field alone: hpCardW says it is one of a card.
function S.CountFigure(field)
    local chip = S.FieldCount(field)
    if not chip then return S.FieldTime(field) end
    chip:Show()
    return chip.text
end

-- The game's stack count of a native aura container's button (Redoubt, Flurry, Lacerate, Eclipse, Demonic Brand,
-- Maelstrom ...) in a corner chip of the field `host`. Called in the container's initializeFrame. The chip stands on a
-- bar the game shows from `min` (2) stacks on, as Reckoning's (Prot.lua): the game hides its figure at 1, and an empty
-- chip would stand there. Returns the chip, the bar, and whether the game took both. opts.formatter: the game's count
-- formatter, handed to SetApplicationCount with the chip in the one call (Fingers of Frost keeps its last stack's "1").
function S.NativeCount(button, host, opts)
    opts = opts or {}
    local gate = CreateFrame("StatusBar", nil, opts.parent or button)
    gate:SetAllPoints(host or button)
    local chip = ns.UI.CountChip(gate, {
        field = gate,
        wide = opts.wide,
        up = not S.CARD.ROW and opts.up or host and S.CardFoot(host) or S.TILE.RUN_H,
        plain = opts.plain or not S.CARD.ROW,
    })
    if not S.CARD.ROW and opts.up == S.CARD.COUNT or host and rawget(host, "hpCardW") then S.CardCount(chip) end
    local okCount = pcall(button.SetApplicationCount, button, chip.text, opts.formatter and { formatter = opts.formatter } or {})
        or (opts.formatter and pcall(button.SetApplicationCount, button, chip.text, {}))
        or pcall(button.SetApplicationCount, button, chip.text)
    local okBar = pcall(button.SetApplicationBar, button, gate,
        { minApplications = opts.min or 2, maxApplications = opts.max or 9 })
    return chip, gate, okCount and okBar
end

-- Compact 32x32 stack+timer aura face (Redoubt, Vengeance):
-- full-width 2 px top duration bar over a dark track + 1 px black divider, subtle top contrast shade over the icon,
-- 13 px OUTLINE remaining seconds at top-left (completely clear of the 15x16 corner chip at bottom-right).
-- opts.foot: Vengeance, a field of the twist row and the same wherever else it stands: rounded, the bar at the foot, the seconds 14 and the count a plain figure over it.
-- Works identically for live AuraContainer buttons (via S.BindTimedStack) and static unlock/options samples.
S.VENGEANCE_ART = 132275 -- Forever spell 20050, shared by the live aura and movable samples
function S.TimedStackFace(parent, opts)
    opts = opts or {}
    if S.CARD.ROW and opts.foot then
        -- As these fields stood beside the row: the line along the top, the time under it, the count in a box.
        local plain = {}
        for k, v in pairs(opts) do plain[k] = v end
        plain.foot = nil
        opts = plain
    end
    local UI = ns.UI
    local size = opts.size or S.TILE.FIELD
    local runH = S.TILE.RUN_H
    local face = CreateFrame("Frame", nil, parent)
    if opts.fillParent then
        face:SetAllPoints(parent)
    else
        local align = opts.align or "TOPLEFT"
        face:SetSize(size, size)
        face:SetPoint(align, parent, align, 0, 0)
    end
    local kit = opts.foot and S.Kit() or nil
    if opts.foot then face.hpCardW = size end   -- one of the fields beside a card
    local key, cell
    if kit then
        cell = kit.Cell(face)
        key = cell.ground
    else
        key = face:CreateTexture(nil, "BACKGROUND")
        key:SetColorTexture(0, 0, 0, 1)
        key:SetAllPoints(face)
    end
    local icon = face:CreateTexture(nil, "ARTWORK", nil, 0)
    icon:SetPoint("TOPLEFT", face, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.15, 0.85, 0.15, 0.85)
    if opts.art then
        icon:SetTexture(opts.art)
    elseif opts.icon and C_Spell and type(C_Spell.GetSpellTexture) == "function" then
        local okTex, tex = pcall(C_Spell.GetSpellTexture, opts.icon)
        if okTex and Plain(tex) and tex then icon:SetTexture(tex) end
    end
    local shade = face:CreateTexture(nil, "ARTWORK", nil, 1)
    shade:SetPoint("TOPLEFT", face, "TOPLEFT", 1, -1)
    shade:SetPoint("TOPRIGHT", face, "TOPRIGHT", -1, -1)
    shade:SetHeight(math.floor(size * 0.56))
    shade:SetColorTexture(1, 1, 1, 1)
    local okGrad = type(_G.CreateColor) == "function" and shade.SetGradient
        and pcall(shade.SetGradient, shade, "VERTICAL", _G.CreateColor(0, 0, 0, 0), _G.CreateColor(0, 0, 0, 0.52))
    if not okGrad then shade:SetColorTexture(0, 0, 0, 0.28) end
    local barBack, barTrack
    -- Both ends of the bar: along the top, along the bottom (opts.bottom), or on the card's strip at the foot.
    local edge, up, inset, high = "TOP", -1, cell and 2 or 1, runH
    if opts.foot then
        edge, up, inset, high = "BOTTOM", S.CARD.LINE, S.CARD.IN, UI.MARKS.H
        barBack = S.CardStrip(face, face)
        barTrack = barBack[3]
        icon:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", -1, 8)
    elseif opts.bottom then
        edge, up, inset, high = "BOTTOM", 1, 1, runH
    end
    local function Along(region, by)
        region:SetPoint(edge .. "LEFT", face, edge .. "LEFT", by, up)
        region:SetPoint(edge .. "RIGHT", face, edge .. "RIGHT", -by, up)
    end
    if not barBack then
        barBack = face:CreateTexture(nil, "ARTWORK", nil, 2)
        barBack:SetColorTexture(0, 0, 0, 0.90)
        Along(barBack, 1)
        barBack:SetHeight(runH + 1)
        local trackCol = UI.COLOR.track
        barTrack = face:CreateTexture(nil, "ARTWORK", nil, 3)
        barTrack:SetColorTexture(trackCol[1], trackCol[2], trackCol[3], 1)
        Along(barTrack, inset)
        barTrack:SetHeight(runH)
        UI.Unsnap(barBack); UI.Unsnap(barTrack)
    end
    UI.Unsnap(key); UI.Unsnap(shade)
    local bar = CreateFrame("StatusBar", nil, face)
    bar:SetFrameLevel(face:GetFrameLevel() + 1)
    Along(bar, inset)
    bar:SetHeight(high)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    local tone = SpecTone(opts.tone, "run")
    local col = tone.line
    bar:SetStatusBarColor(col[1], col[2], col[3])
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(opts.barShare or 1)
    local textHolder = CreateFrame("Frame", nil, face)
    textHolder:SetAllPoints(face)
    textHolder:SetFrameLevel(bar:GetFrameLevel() + 2)
    local secs = textHolder:CreateFontString(nil, "OVERLAY")
    ns.SetFont(secs, opts.foot and S.TILE.TIME_CHIP or S.TILE.TIME_MINI, "OUTLINE")
    secs:SetTextColor(1, 1, 1)
    -- Seconds at the top left, stacks at the bottom right. In a field beside a card both stand in its corners, a few pixels apart:
    -- one over the other, they are read as two numbers and not as "24.5".
    secs:SetJustifyH("LEFT")
    secs:SetPoint("TOPLEFT", textHolder, "TOPLEFT", 3, opts.foot and -1 or opts.bottom and -2 or -4)
    if opts.secs ~= nil then secs:SetText(tostring(opts.secs)) end
    local chipPlain = opts.foot == true or opts.bottom == true
    local chipUp = opts.foot and S.CARD.COUNT or (opts.bottom and (runH + 1) or nil)
    local chip
    if opts.stacks ~= nil then
        chip = UI.CountChip(textHolder, { field = face, up = chipUp, plain = chipPlain })
        chip:SetFrameLevel(textHolder:GetFrameLevel() + 1)
        if opts.foot then S.CardCount(chip) end
        chip:SetCount(opts.stacks)
    end
    face.hpBar, face.hpChip = bar, chip   -- as measured by the tests with every other field's
    return {
        frame = face, cell = cell, icon = icon, fixedIcon = opts.art ~= nil, shade = shade, barBack = barBack, barTrack = barTrack,
        bar = bar, textHolder = textHolder, secs = secs, chip = chip, chipUp = chipUp, plain = chipPlain,
    }
end

-- Binds a native AuraContainer button to a S.TimedStackFace (icon, top duration bar, top-left whole seconds,
-- bottom-right corner chip from opts.min to opts.max).
function S.BindTimedStack(button, faceObj, opts)
    opts = opts or {}
    if not faceObj.fixedIcon then pcall(button.SetIcon, button, faceObj.icon) end
    local running = _G.Enum and _G.Enum.StatusBarTimerDirection and _G.Enum.StatusBarTimerDirection.RemainingTime
    local okBar = pcall(button.SetDurationBar, button, faceObj.bar, running ~= nil and { direction = running } or {})
    local secFmt, stackFmt
    local su = _G.C_StringUtil
    if su and type(su.CreateNumericRuleFormatter) == "function" then
        local ok1, f1 = pcall(su.CreateNumericRuleFormatter)
        if ok1 and f1 and pcall(f1.SetBreakpoints, f1, { { threshold = 0, step = 1, format = "%d" } }) then
            secFmt = f1
        end
        local ok2, f2 = pcall(su.CreateNumericRuleFormatter)
        if ok2 and f2 and pcall(f2.SetBreakpoints, f2, { { threshold = 0, format = "" }, { threshold = 1, format = "%d" } }) then
            stackFmt = f2
        end
    end
    local okTime = (secFmt and pcall(button.SetDurationText, button, faceObj.secs, { textFormatter = secFmt }))
        or pcall(button.SetDurationText, button, faceObj.secs, {})
    local chip, gate, okCount = S.NativeCount(button, faceObj.frame, {
        parent = faceObj.frame,
        min = opts.min or 1,
        max = opts.max or 5,
        formatter = stackFmt,
        up = faceObj.chipUp,
        plain = faceObj.plain,
    })
    if gate and gate.SetFrameLevel then
        gate:SetFrameLevel(faceObj.textHolder:GetFrameLevel() + 1)
        if chip and chip.SetFrameLevel then chip:SetFrameLevel(gate:GetFrameLevel() + 1) end
    end
    return chip, gate, okCount == true, okTime == true, okBar == true
end

-- ---------------------------------------------------------------------------------------------
-- The card: every class's tile, built as the twist tile is. One picture under a head: both name the same spell, the one to press
-- next. Beside it stands only what the action bar does not tell (stacks, procs, windows, the swing), as wide at the left as at the right,
-- all of it flush on one line at the foot. A filled head (gold: now, green: it runs) brings the frame round the whole card with it,
-- also where the game draws it.
-- ---------------------------------------------------------------------------------------------
-- One size for every spec, the twist tile's: 66 wide. LINE: where every foot line and every mark stands, over the field's foot,
-- and IN from its sides. A time stands in the middle of the picture that is seen (UP over the field's own middle where a line or marks
-- stand at the foot), a count clear over them (COUNT), at the same height on every field, also on one without a line.
S.CARD = { LINE = 3, IN = 4, UP = 3, COUNT = 5, ZOOM = 0.18, MID = 0.45, WORD_ROOM = 4 }
for k, v in pairs(ns.UI.CARD) do S.CARD[k] = v end
-- PIC: how wide the picture is, ROOM: what the word has, WX: how far right of its head's middle it stands.
S.CARD.PIC, S.CARD.ROOM, S.CARD.WX = S.CARD.W, S.CARD.W - 2, 0
-- The row (tileLayout, chosen before the tiles are built: Core.lua, ns.tileRow), as the tiles stood until 1.5.1: a picture at
-- either end with a place of its own, the word on its plaque between them (PLATE wide in a middle of MID_W), brackets
-- round the picture that is meant. All of it 32 high. A head is as large as the whole row and draws its plaque in the middle.
if ns.tileRow then
    local D = S.CARD
    D.ROW, D.PIC, D.MID_W, D.PLATE, D.GAP = true, 44, 96, 84, 4
    D.W, D.H, D.HEAD, D.FIELD, D.SIZE, D.REST, D.TIME = 2 * D.PIC + D.MID_W, 32, 32, 32, 14, 14, 16
    D.ROOM, D.LINE, D.IN, D.UP = D.PLATE - 6, 1, 2, 0
end
S.CARD.T = S.CARD.W + 2 * (S.CARD.FIELD - 1)
do
    local D = S.CARD
    local rims = setmetatable({}, { __mode = "k" })   -- the frames the heads bring: in the colour chosen, or none
    local seen = {}
    local function Golds() return ns.Twist and ns.Twist.GLOW_COLORS or {} end
    -- As on the twist tile nothing reaches out of its field but the game's own glow: that one shines out from behind the card and
    -- under the fields beside it, and the card has its frame as well.
    local function DressRim(rim)
        local on = S.GlowKind() ~= "none" and (rim.row or rim.over or rawget(rim.host, "hpMeant") ~= nil)
        local c = rim.now and Golds()[rawget(rim.host, "hpMeant") or S.GlowColor()] or rim.color
        rim.on, rim.c = on, c
        for i = 1, #rim do
            rim[i]:SetShown(on)
            rim[i]:SetVertexColor(c[1], c[2], c[3])
        end
    end
    function S.SyncCardRims()
        local kind, color = S.GlowKind(), S.GlowColor()
        if (seen.kind == kind and seen.color == color) or Locked() then return end
        local all = true
        for _, rim in pairs(rims) do if not pcall(DressRim, rim) then all = false end end
        if all then seen.kind, seen.color = kind, color end
    end

    -- Every head stands at the same place, the addon's own as those the game shows.
    function S.PlacePlaque(plate, row) plate:SetPoint("TOP", row, "TOP", 0, 0) end

    -- Whether the picture itself is what the head means now, and in which colour (nil: it is not). One of the addon's own heads
    -- frames the card only then; a head that points to a field beside it leaves the frame to that field.
    local function Mean(host, color)
        if rawget(host, "hpMeant") == color then return end
        host.hpMeant = color
        for _, rim in ipairs(rawget(host, "hpHeadRims") or {}) do DressRim(rim) end
    end

    -- What does not fit over the picture says the same in one short word.
    S.HEAD_WORDS = {
        ["OVERPOWER"] = "OP", ["INNER FOCUS"] = "FOCUS", ["HOLY LIGHT"] = "LIGHT", ["CRIT SHOCK"] = "CRIT",
        ["FREE CAST"] = "FREE", ["HOLD BLAST"] = "HOLD", ["ARCANE BLAST"] = "ARCANE", ["SHADOWBURN"] = "BURN",
        ["COOL"] = "SNIPER", ["BUILD"] = "FIRE BLAST", ["BLOODTHIRST"] = "BLOOD", ["WHIRLWIND"] = "WHIRL",
    }
    -- While nothing is due a card names the spell it waits for, in gray.
    S.WAIT_WORDS = {
        shank = "SHANK", holyShock = "SHOCK", riptide = "RIPTIDE", manaTideTotem = "MANA TIDE", wildGrowth = "GROWTH", swiftmend = "MEND",
        innervate = "INNERVATE", penance = "PENANCE", prayerOfMending = "MENDING", powerInfusion = "INFUSION", innerFocus = "INNER FOCUS",
        mortalStrike = "MORTAL", spearingStrike = "SPEAR", overpower = "OVERPOWER", stormstrike = "STORM", earthShock = "SHOCK", shred = "SHRED",
        wrack = "WRACK", shadowBolt = "BOLT", shiftingPower = "SHIFT", summonHawk = "HAWK", mindBlast = "BLAST", conflagrate = "CONFLAG",
        shadowburn = "BURN", divineFavor = "FAVOR", riposte = "RIPOSTE", rupture = "RUPTURE",
        arcaneMissiles = "MISSILES", [635] = "HOLY LIGHT",
    }
    -- Beside the picture there is room for these as they are, and the texts call them so (S.Text).
    if D.ROW then
        S.ROW_WORDS = { OP = "OVERPOWER", BLOOD = "BLOODTHIRST", WHIRL = "WHIRLWIND", FREE = "FREE CAST", FOCUS = "INNER FOCUS",
            CRIT = "CRIT SHOCK" }
        for _, word in pairs(S.ROW_WORDS) do S.HEAD_WORDS[word] = nil end
    end
    function S.HeadWord(word, spell)
        if word == "WAIT" or word == "DOTS" then word = S.WAIT_WORDS[spell] or word end
        return S.HEAD_WORDS[word] or word
    end

    -- The foot of a field on which something runs down, the same as under the marks: a ground of ink that closes the picture off
    -- with a black line, and on it the track of what is gone. layer: over what it is drawn. Returns its pieces.
    function S.CardStrip(parent, field, layer)
        local K, T = S.Kit(), {}
        for i, p in ipairs({ { K.INK, 1, 1, 6 }, { { 0, 0, 0 }, 1, 7, 1 }, { K.TRACK, D.IN, D.LINE, ns.UI.MARKS.H } }) do
            local t = K.Solid(parent, layer or "ARTWORK", p[1])
            t:SetDrawLayer(layer or "ARTWORK", 1 + i)
            t:SetPoint("BOTTOMLEFT", field, "BOTTOMLEFT", p[2], p[3])
            t:SetPoint("BOTTOMRIGHT", field, "BOTTOMRIGHT", -p[2], p[3])
            t:SetHeight(p[4])
            T[i] = t
        end
        function T.Show(_, on)
            for i = 1, 3 do T[i]:SetShown(on ~= false) end
        end
        function T.Hide() T.Show(T, false) end
        return T
    end

    -- The row's card a frame belongs to: its own tile's, or that of the tile it hangs in.
    local function RowCard(part)
        for _ = 1, 8 do
            if not part then return nil end
            local card = rawget(part, "hpRowCard")
            if card then return card end
            part = part.GetParent and part:GetParent() or nil
        end
    end
    -- The plaque in the row's middle, a little higher where marks stand under it; its word with it.
    local function LayRowHead(plate, lift)
        plate.hpFill:SetPoint("CENTER", 0, lift)
        plate.hpEdge:SetPoint("CENTER", 0, lift)
        if plate.word then plate.word:SetPoint("CENTER", S.Kit().TEXT_NUDGE, S.Kit().TEXT_DROP + lift) end
    end
    local function RowHeadFill(plate, palette, word, over, host)
        local K, card = S.Kit(), RowCard(host or plate)
        plate.hpPlaque, plate.hpHead, plate.hpAlone = palette.name, true, over == "alone"
        if over ~= "alone" and card then
            -- Its own dark ground, so that a head over another one covers all of it.
            plate.hpBand = K.Solid(plate, "BORDER", K.INK)
            plate.hpBand:SetPoint("CENTER")
            plate.hpBand:SetSize(D.MID_W - 2, D.H - 2)
        end
        plate.hpEdge = K.Solid(plate, "ARTWORK", palette.hollow and palette.line or { 0, 0, 0 })
        plate.hpEdge:SetSize(D.PLATE, 18)
        plate.hpFill = K.Solid(plate, "ARTWORK", palette.hollow and K.INK or palette.fill)
        plate.hpFill:SetDrawLayer("ARTWORK", 1)
        plate.hpFill:SetSize(D.PLATE - 2, 16)
        if palette.hollow then plate.hpHollow, plate.hpTone = true, palette.tone end
        local text = K.PlaqueText(plate, S.HeadWord(word or ""), palette, D.SIZE)
        text.hpRoom = D.ROOM
        if K.FitPlaque then K.FitPlaque(text) end
        plate.word = text
        LayRowHead(plate, card and card.hpLift or 0)
        if card and over ~= "alone" then card.hpHeads[#card.hpHeads + 1] = plate end
        return text
    end
    local function RowLift(card, lift)
        if not card or card.hpLift == lift then return end
        card.hpLift = lift
        for _, plate in ipairs(card.hpHeads) do pcall(LayRowHead, plate, lift) end
    end
    -- The brackets inside a picture's corners: what lies over the picture covers them with it.
    local function RowBrackets(on, at)
        local rim = {}
        for i, c in ipairs({ { "TOPLEFT", 1, -1 }, { "TOPRIGHT", -1, -1 }, { "BOTTOMLEFT", 1, 1 }, { "BOTTOMRIGHT", -1, 1 } }) do
            for j, size in ipairs({ { 11, 2 }, { 2, 11 } }) do
                local line = on:CreateTexture(nil, "OVERLAY", nil, 2)
                line:SetTexture("Interface\\Buttons\\WHITE8X8")
                ns.UI.Unsnap(line)
                line:SetPoint(c[1], at, c[1], 0, 0)
                line:SetSize(size[1], size[2])
                rim[2 * i - 2 + j] = line
            end
        end
        return rim
    end
    S.RowBrackets = RowBrackets
    -- A head's colours and its word. over: it lies over the others (the game's or a curve's) and covers their frame too:
    -- "picture", where its word is the picture's spell, brings one of its own, "beside" none. "alone": it stands without its
    -- card (out of a fight), in a box of its own. host: the tile, for a head of the addon's own.
    function S.HeadFill(plate, palette, word, over, host)
        if D.ROW then return RowHeadFill(plate, palette, word, over, host) end
        local K = S.Kit()
        plate.hpPlaque, plate.hpHead = palette.name, true
        if over == "alone" then K.Cell(plate) end
        local fill, light = K.Solid(plate, "ARTWORK", { 1, 1, 1 }), K.Solid(plate, "ARTWORK", { 1, 1, 1 }, palette.hollow and K.LIGHT or K.SHINE)
        fill:SetPoint("TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMRIGHT", -1, 1)
        light:SetDrawLayer("ARTWORK", 1)
        light:SetPoint("TOPLEFT", 1, -1)
        light:SetPoint("TOPRIGHT", -1, -1)
        light:SetHeight(1)
        plate.hpFill, plate.hpLight = fill, light
        if palette.hollow then
            plate.hpHollow, plate.hpTone = true, palette.tone
            K.Blend(fill, K.TRACK, K.RAISED)
        else
            K.Blend(fill, K.Lit(palette.fill))
        end
        if over ~= "alone" then
            -- On the head itself, so that what lies over what stays the heads' own order.
            local framed = over == "picture" and not palette.hollow
            local rim = { plate = plate, over = over ~= nil, host = host or {}, now = framed and palette.name == "twist" or not over and palette.name ~= "swing",
                color = over and not framed and { 0, 0, 0 } or palette.fill or palette.line }
            if host and not over then
                host.hpHeadRims = rawget(host, "hpHeadRims") or {}
                host.hpHeadRims[#host.hpHeadRims + 1] = rim
            end
            local foot = D.HEAD - (host and rawget(host, "hpCardTall") or D.H)
            for i, p in ipairs({ { "TOPLEFT", 1, -1, "TOPRIGHT", -1, -1 }, { "BOTTOMLEFT", 1, foot + 1, "BOTTOMRIGHT", -1, foot + 1 },
                { "TOPLEFT", 1, -1, "BOTTOMLEFT", 1, foot + 1 }, { "TOPRIGHT", -1, -1, "BOTTOMRIGHT", -1, foot + 1 } }) do
                local line = plate:CreateTexture(nil, "ARTWORK", nil, 3)
                line:SetTexture("Interface\\Buttons\\WHITE8X8")
                ns.UI.Unsnap(line)
                line:SetPoint(p[1], plate, p[1], p[2], p[3])
                line:SetPoint(p[4], plate, p[4], p[5], p[6])
                if i <= 2 then line:SetHeight(1) else line:SetWidth(1) end
                rim[i] = line
            end
            plate.hpCardRim = rim
            rims[plate] = rim
            DressRim(rim)
            for _, p in ipairs({ { "BOTTOMLEFT", 1 }, { "BOTTOMRIGHT", -1 } }) do
                local dot = K.Solid(plate, "OVERLAY", { 0, 0, 0 })
                dot:SetPoint(p[1], plate, p[1], p[2], foot + 1)
                dot:SetSize(1, 1)
            end
        end
        for _, p in ipairs({ { "TOPLEFT", 1 }, { "TOPRIGHT", -1 } }) do
            local dot = K.Solid(plate, "OVERLAY", { 0, 0, 0 })
            dot:SetPoint(p[1], p[2], -1)
            dot:SetSize(1, 1)
        end
        local text = K.PlaqueText(plate, S.HeadWord(word or ""), palette, palette.name == "wait" and D.REST or D.SIZE)
        text:SetPoint("CENTER", K.TEXT_NUDGE, K.TEXT_DROP)
        text.hpRoom = (host and rawget(host, "hpCardWide") or D.W) - D.WORD_ROOM
        if K.FitPlaque then K.FitPlaque(text) end
        plate.word = text
        return text
    end
    -- One of the addon's own heads, or one that a frame of the addon's own shows over them (over).
    function S.Head(parent, palette, word, over)
        local plate = CreateFrame("Frame", nil, parent)
        if D.ROW and not RowCard(parent) then plate:SetSize(D.PLATE, 18) else plate:SetSize(rawget(parent, "hpCardWide") or D.W, D.HEAD) end
        S.PlacePlaque(plate, parent)
        return plate, S.HeadFill(plate, palette, word, over, parent)
    end

    function S.CardCrop(texture, field)
        local w = rawget(field, "hpCardW") or D.FIELD
        if rawget(field, "hpCard") then S.Kit().Crop(texture, w - 2, (rawget(field, "hpCardH") or D.FIELD) - 2 - (rawget(field, "hpMarks") or 0), D.ZOOM, D.MID)
        else texture:SetTexCoord(0.15, 0.85, 0.15, 0.85) end
    end
    -- The highlight of one of its fields in the host's frame (button: the game's, which plays it). The picture has its frame
    -- from the head; a field beside it one of its own.
    -- own: the module's own highlight of it, which says too whether the heads frame the card.
    function S.CardGlow(host, button, field, own)
        local K, smallPick, bigPick = S.Kit(), nil, nil
        if D.ROW then
            -- What the game lights over the picture brings its brackets with its own (S.HeadPicture).
            if not own and (rawget(field, "hpCore") or rawget(field, "hpCard")) then return nil, function() end end
            local at = CreateFrame("Frame", nil, host, button and "DisableUntrustedLayoutScriptsTemplate" or nil)
            at:SetAllPoints(field)
            at:SetFrameLevel(host:GetFrameLevel())
            local wide = rawget(field, "hpRowW") or D.FIELD
            local lit, pick = K.Glow(at, button, wide, math.min(wide, D.H))
            local marks = RowBrackets(at, at)
            return lit, function(kind, color)
                local corners = kind ~= nil and kind ~= "none" and kind ~= "proc" and kind ~= "rim"
                local c = Golds()[color] or Golds().gold or { 1, 1, 1 }
                for i = 1, #marks do marks[i]:SetShown(corners); marks[i]:SetVertexColor(c[1], c[2], c[3]) end
                pick(corners and "none" or kind or "none", color)
            end
        end
        local function Build(card)
            local at = CreateFrame("Frame", nil, host, button and "DisableUntrustedLayoutScriptsTemplate" or nil)
            at:SetAllPoints(card or field)
            at:SetFrameLevel(host:GetFrameLevel())
            return K.Glow(at, button, card and card.hpW or rawget(field, "hpCardH") or D.FIELD,
                card and card.hpF + D.H - D.FIELD or rawget(field, "hpCardH") or D.FIELD, nil, nil, card and card:GetFrameLevel() - 1)
        end
        -- What it is as it is built; a field that changes its place later (S.CardShape) gets the other then.
        local top
        if rawget(field, "hpCard") then top, bigPick = Build(field.hpCard) else top, smallPick = Build() end
        return top, function(kind, color)
            S.SyncCardRims()
            local card = rawget(field, "hpCard")
            if card and own then Mean(card:GetParent(), kind ~= nil and kind ~= "none" and (color or "gold") or nil) end
            if kind ~= "proc" and kind ~= "none" then kind = card and "none" or "rim" end
            if card and not bigPick then bigPick = select(2, Build(card))
            elseif not card and not smallPick then smallPick = select(2, Build()) end
            if bigPick then bigPick(card and kind or "none", color) end
            if smallPick then smallPick(card and "none" or kind, color) end
        end
    end
    -- What every class's card does alike.
    -- Its words: one plaque per colour the class uses, hidden until S.HeadSay shows one.
    local function HeadPlate(t, kind)
        local plate, text = S.Head(t.headOn, S.Kit().PLAQUES[kind], "")
        plate:SetFrameLevel(t.headOn:GetFrameLevel() + 6)
        plate:Hide()
        t.plates[kind] = { plate = plate, text = text }
    end
    function S.HeadPlates(t, parent, kinds)
        t.plates, t.headOn = {}, parent
        for _, kind in ipairs(kinds) do HeadPlate(t, kind) end
    end
    -- The word now, in its colour. spell: the one a waiting card names.
    function S.HeadSay(t, word, kind, spell)
        kind = kind or "wait"
        if t.kind ~= kind then
            if not t.plates[kind] then HeadPlate(t, kind) end   -- a head the game draws in a fight, here in a picture
            for k, p in pairs(t.plates) do p.plate:SetShown(k == kind) end
            t.kind, t.word = kind, nil
        end
        if t.word == word and t.wordSpell == spell then return end
        local text = t.plates[kind].text
        text.hpFull = nil
        text:SetText(S.HeadWord(word, spell))
        S.Kit().FitPlaque(text)
        t.word, t.wordSpell = word, spell
    end
    -- Its highlight on or off, in the kind and colour chosen (kind: another one). Returns whether that changed anything.
    function S.GlowOn(t, on, kind)
        local color = S.GlowColor()
        on, kind = on and true or false, kind or S.GlowKind()
        if t.glowOn == on and t.glowKind == kind and t.glowColor == color then return false end
        t.glowOn, t.glowKind, t.glowColor = on, kind, color
        t.glow = on and kind or "none"
        t.main.glow(t.glow, color)
        if t.stackGlow then S.Visible(t.stackGlow, t.glow ~= "proc") end
        return true
    end
    -- A card as a picture of itself, for a page's example, the guide and the welcome: build(holder) makes it, paint(t, d) puts
    -- a state into it, its sample where d is nil. f.Say(d): another of its states (S.Words) until f.Say(nil); d.secs: the
    -- seconds the game writes into that head. mine: tells whether it is the tile this player has.
    local function Never() return false end
    function S.CardSample(parent, build, paint, w, h, mine)
        local f = CreateFrame("Frame", nil, parent)
        local holder = CreateFrame("Frame", nil, f)
        holder:SetSize(w or D.W, h or D.H)
        holder:SetPoint("CENTER", f, "CENTER", 0, 0)
        local t, said = build(holder), nil
        if not t then return nil end
        t.mine = mine or Never
        function f.Refresh()
            t.glowOn, t.layKind, t.sampled = nil, nil, nil   -- a talent or a setting may have changed under the same word
            paint(t, said)
            S.HeadSeconds(t, said and said.secs, 15)
            f:SetSize(t.width, h or D.H)
        end
        function f.Say(d) said = d; f.Refresh() end
        f.tile = t
        f.Refresh()
        return f
    end
    -- A highlight on a field that comes and goes with what the game shows (owner: its frame; button: the game's own, which
    -- plays it), at a level of its own. as: the field as S.CardGlow takes it, where that is not the frame itself.
    function S.GateGlow(t, owner, button, field, level, as)
        local host = CreateFrame("Frame", nil, owner, "DisableUntrustedLayoutScriptsTemplate")
        host:SetAllPoints(field)
        host:SetFrameLevel(level)
        local _, pick = S.CardGlow(host, button and button.AddAuraShownAnimation and button or nil, as or field)
        local kind, color = S.GlowKind(), S.GlowColor()
        pick(kind, color)
        t.gateGlows = t.gateGlows or {}
        t.gateGlows[#t.gateGlows + 1] = pick
        t.gateGlowKind, t.gateGlowColor = kind, color
    end
    -- An instant cast can cover another ready spell. Its picture always follows the
    -- native stack gate. Its outer light is needed only when the base is dark.
    -- Mirror the threshold under our own wrapper so combat changes only its alpha.
    function S.AuraGlow(t, parent, ids, stacks)
        if D.ROW then return end   -- the picture already owns the row's brackets
        local wrap = CreateFrame("Frame", nil, parent)
        wrap:SetAllPoints(parent)
        wrap:SetAlpha(0)
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetSize(1, 1)
        box:SetPoint("TOPLEFT")
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraGroup("StackGlow", "HELPFUL|PLAYER", {
            maxFrameCount = 1, candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(button)
                button:SetSize(1, 1)
                button:EnableMouse(false)
                if not stacks then
                    S.GateGlow(t, button, button, t.main, parent:GetFrameLevel() + 3)
                    return
                end
                local gate = CreateFrame("StatusBar", nil, button)
                gate:SetAllPoints(wrap)
                button:SetApplicationBar(gate, { minApplications = stacks, maxApplications = stacks })
                S.GateGlow(t, gate, button, t.main, parent:GetFrameLevel() + 3)
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        return wrap
    end
    function S.StackGlow(t, parent, ids, stacks)
        t.stackGlow = S.AuraGlow(t, parent, ids, stacks)
        if t.stackGlow then t.stackGlow:SetAlpha(t.glow == "proc" and 0 or 1) end
    end
    -- Their kind and colour as chosen now, picked out of a fight only.
    function S.SyncGateGlows(t)
        if not (t and t.gateGlows) or S.Locked() then return end
        local kind, color = S.GlowKind(), S.GlowColor()
        if t.gateGlowKind == kind and t.gateGlowColor == color then return end
        local all = true
        for _, pick in ipairs(t.gateGlows) do if not pcall(pick, kind, color) then all = false end end
        if all then t.gateGlowKind, t.gateGlowColor = kind, color end
    end
    -- w: how wide, S.CARD.W unless given (S.CardWide changes it later, the heads with it).
    function S.CardWide(parent, card, w)
        card.hpW, parent.hpCardWide = w, w
        card:SetWidth(w)
        for _, rim in ipairs(rawget(parent, "hpHeadRims") or {}) do
            rim.plate:SetWidth(w)
            rim.plate.word.hpRoom = w - D.WORD_ROOM
        end
    end
    -- field: how high its picture and what stands there is, S.CARD.FIELD unless given.
    function S.CardFrame(parent, w, field)
        local card = CreateFrame("Frame", nil, parent)
        card.hpF = field or D.FIELD
        parent.hpCardTall = card.hpF + (D.ROW and w and w ~= D.W and 20 or D.H - D.FIELD)
        card:SetFrameLevel(parent:GetFrameLevel())
        card:SetSize(D.W, parent.hpCardTall)
        S.CardWide(parent, card, w or D.W)
        card:SetPoint("TOP", parent, "TOP", 0, 0)
        card.hpCell = S.Kit().Cell(card)
        if D.ROW and (w or D.W) == D.W then
            local band = S.Kit().Solid(card, "BORDER", S.Kit().INK)
            band:SetPoint("TOPLEFT", 1, -1)
            band:SetPoint("BOTTOMRIGHT", -1, 1)
            parent.hpRowCard, card.hpHeads, card.hpLift, card.hpPair = card, {}, 0, {}
            card.hpMate, card.hpMain = false, false
        end
        return card
    end
    -- What stands at the two ends of a row (nothing of it in a card). home: the end of the card's main picture, "left" unless
    -- said. own: the spells that picture keeps, its first one (keep) also while another is meant; any other is shown at the
    -- other end, where mate waits. take: a field beside the card has that end instead ("left" or "right": which one first).
    local function RowSide(card, home) return ((card.hpPair.home or "left") == "left") == home and "LEFT" or "RIGHT" end
    local function RowShape(f, w)
        local h = math.min(w, D.H)
        f.hpRowW = w
        f:SetSize(w, h)
        S.Kit().Crop(f.icon, w - 2, h - 2)
        if rawget(f, "hpTime") then S.FieldTime(f) end
    end
    local function RowPut(card, f, home)
        RowShape(f, D.PIC)
        f:ClearAllPoints()
        f:SetPoint("BOTTOM" .. RowSide(card, home), card, "BOTTOM" .. RowSide(card, home), 0, 0)
    end
    function S.CardPair(parent, card, pair)
        if not D.ROW then return end
        card.hpPair = pair or {}
        if not card.hpPair.mate then return end
        local mate = S.Field(parent, D.FIELD)
        RowPut(card, mate, false)
        S.CardLights(mate)
        card.hpMate = mate
        if mate.cooldown then ns.UI.CountdownFont(mate.cooldown, D.TIME) end
        S.CardSpell(mate, card.hpPair.mate, false)
        S.Lit(mate, false)
        return mate
    end
    -- Whether a spell is shown at the other end; the field that shows it now.
    local function AtMate(card, key)
        local pair = card.hpPair
        return card.hpMate and pair.own ~= nil and key ~= nil and not pair.own[key]
    end
    function S.CardMeant(f)
        local card = rawget(f, "hpCore")
        return card and card.hpMate and rawget(f, "hpAway") and card.hpMate or f
    end
    -- A field made the card's picture, or (no card) one that stands beside it. Out of a fight only.
    function S.CardShape(f, card, size)
        if D.ROW then
            -- Before the way out: a field that is the picture again after another one had its place is itself unchanged.
            if card and rawget(card, "hpMate") and card.hpMain then card.hpMate:SetShown(card.hpMain == f) end
            if rawget(f, "hpCore") == card and rawget(f, "hpRowW") == (card and D.PIC or size or D.FIELD) then return end
            f.hpCore = card
            if not card then RowShape(f, size or D.FIELD); return end
            if not rawget(card, "hpPair") then
                -- A small tile of its own (the off-tank's taunt): one field under its word.
                RowShape(f, size or D.FIELD)
                f:ClearAllPoints()
                f:SetPoint("BOTTOM", card, "BOTTOM", 0, 0)
                return
            end
            RowPut(card, f, true)
            -- The other end waits only for the picture it was made for.
            card.hpMain = card.hpMain or f
            if card.hpMate then card.hpMate:SetShown(card.hpMain == f) end
            return
        end
        local h = card and card.hpF or size or D.FIELD
        local w = card and card.hpW or h
        if rawget(f, "hpCardW") == w and rawget(f, "hpCard") == card then return end
        f.hpCard, f.hpCardW, f.hpCardH = card, w, h
        f:SetSize(w, h)
        local cell = f.hpCell
        S.Kit().Join(cell, f, nil)
        -- The black under the picture and its cut corners are the card's.
        cell.ground:SetShown(card == nil); cell.sides:SetShown(card == nil)
        if card then
            cell.dots[1]:Hide(); cell.dots[2]:Hide()
            f:ClearAllPoints()
            f:SetPoint("BOTTOM", card, "BOTTOM", 0, 0)
        end
        S.CardCrop(f.icon, f)
        if rawget(f, "hpTime") then S.FieldTime(f) end
        if rawget(f, "cooldown") then ns.UI.CountdownFont(f.cooldown, card and D.TIME or S.TimeSize(h)) end
    end
    -- Its highlight in a frame over it (host: what it hangs in, the field unless given; hung in the game's curves it frames
    -- nothing by itself, the head those show does).
    function S.CardLights(f, host)
        local wrap = CreateFrame("Frame", nil, host or f)
        wrap:SetAllPoints(f)
        wrap:SetFrameLevel(f:GetFrameLevel() + 6)   -- over what stands at the foot: the frame is closed there too
        local _, pick = S.CardGlow(wrap, nil, f, host == nil)
        f.glowTop, f.glow = wrap, pick
        pick("none")
        if D.ROW then
            -- The brackets go to whichever of the two pictures is meant, also when that changes under them.
            f.hpPick = pick
            function f.glow(kind, color)
                f.hpGlow, f.hpGlowColor = kind, color
                local to = S.CardMeant(f)
                if to ~= f then to.hpPick(kind, color); pick("none") else
                    local card = rawget(f, "hpCore")
                    if card and card.hpMate and card.hpMain == f then card.hpMate.hpPick("none") end
                    pick(kind, color)
                end
            end
            return wrap, f.glow
        end
        return wrap, pick
    end
    -- t.left and t.right, one of them the card's picture (main), the other the field at its left. nested: "left" or
    -- "right", whose highlight hangs in two frames for the game's curves (open: shown until they are set).
    function S.CardFields(t, main, nested, open)
        local parent = t.parent
        t.card = S.CardFrame(parent)
        for _, name in ipairs({ "left", "right" }) do
            local big = name == main
            local f = S.Field(parent, D.FIELD, nil, big and D.TIME or nil)
            S.CardShape(f, big and t.card or nil)
            if big then t.main, t.mainKey = f, name else t.side, t.sideKey = f, name end
            local host
            if nested == name then
                f.glowReady = CreateFrame("Frame", nil, f)
                f.glowReady:SetAllPoints(f)
                f.glowMana = CreateFrame("Frame", nil, f.glowReady)
                f.glowMana:SetAllPoints(f)
                if not open then f.glowReady:SetAlpha(0); f.glowMana:SetAlpha(0) end
                host = f.glowMana
            end
            S.CardLights(f, host)
            t[name] = f
        end
        S.CardLay(t)
    end
    -- The card alone: one picture, always the spell the head names. t.main, its highlight, t.Lay's S.CardLay.
    function S.CardOnly(t, pair)
        t.card = S.CardFrame(t.parent)
        S.CardPair(t.parent, t.card, pair)
        t.main = S.Field(t.parent, D.FIELD, nil, D.TIME)
        S.CardShape(t.main, t.card)
        S.CardLights(t.main)
        S.CardLay(t)
        return t.main
    end
    -- The picture's spell. A card shows no cooldown, the action bar does; allowCooldown: tanks and the fixed weave fields run theirs
    -- (sweep false: not now). Anew only where it changed; S.CardSpell(f) after a cast or SPELL_UPDATE_COOLDOWN sets the
    -- sweep of the same spell again.
    function S.CardSpell(f, key, sweep, allowCooldown)
        if key == nil and rawget(f, "hpFlankL") then
            S.CardSpell(f.hpFlankL)
            S.CardSpell(f.hpFlankR)
        end
        if D.ROW then
            local card = rawget(f, "hpCore")
            local mate = card and card.hpMain == f and card.hpMate or nil
            local function Put(field, spell, run)
                if spell == nil then spell, run = rawget(field, "hpShown"), rawget(field, "hpRuns") end
                if spell == nil then return end
                if field.hpShown ~= spell then S.Picture(field.icon, spell) end
                field.hpShown, field.hpRuns = spell, run
                if not field.cooldown then return end
                if run then S.Sweep(field.cooldown, spell) else pcall(field.cooldown.Clear, field.cooldown) end
            end
            if key == nil then
                if rawget(f, "hpRuns") then Put(f) end
                if mate and rawget(mate, "hpRuns") then Put(mate) end
                return
            end
            sweep = sweep ~= false
            if f.hpSpell == key and f.hpSweep == sweep then return end
            f.hpSpell, f.hpSweep = key, sweep
            if not mate then Put(f, key, sweep); return end
            local away, pair = AtMate(card, key), card.hpPair
            f.hpAway = away
            Put(away and mate or f, key, sweep)
            local rest = away and pair.keep or not away and pair.mate
            if rest then Put(away and f or mate, rest, sweep) end
            if rawget(f, "hpGlow") then f.glow(f.hpGlow, f.hpGlowColor) end
            S.Lit(f, true)   -- whoever paints says otherwise
            return
        end
        if key == nil then
            if f.hpSpell and f.hpSweep and f.cooldown then S.Sweep(f.cooldown, f.hpSpell) end
            return
        end
        sweep = allowCooldown == true and sweep ~= false
        if f.hpSpell == key and f.hpSweep == sweep then return end
        if f.hpSpell ~= key then S.SetIcon(f, key) end
        f.hpSpell, f.hpSweep = key, sweep
        if not f.cooldown then return end
        if sweep then S.Sweep(f.cooldown, key) else pcall(f.cooldown.Clear, f.cooldown) end
    end
    -- The picture that goes with a head the game or a curve shows over the card (face: that head's frame, over = "picture" in
    -- S.HeadFill): it covers the card's own picture and all that stands on it. spell: a key of S.RANKS or a spell's ID;
    -- strip: closed off at the foot for a line of its own. Returns the frame that measures it (nothing is drawn on it).
    function S.HeadPicture(face, spell, strip)
        local K = S.Kit()
        -- The measuring frames and the textures anchored to them must inherit the same
        -- layout restrictions from face, whether it belongs to an aura button or a plain tile.
        local at = CreateFrame("Frame", nil, face)
        local function Draw(place, key, foot)
            local ground = K.Solid(face, "BACKGROUND", { 0, 0, 0 })
            ground:SetPoint("TOPLEFT", place, "TOPLEFT", D.ROW and 0 or 1, 0)
            ground:SetPoint("BOTTOMRIGHT", place, "BOTTOMRIGHT", D.ROW and 0 or -1, D.ROW and 0 or 1)
            local icon = face:CreateTexture(nil, "BORDER")
            icon:SetPoint("TOPLEFT", place, "TOPLEFT", 1, -1)
            icon:SetPoint("BOTTOMRIGHT", place, "BOTTOMRIGHT", -1, foot and 8 or 1)
            ns.UI.Unsnap(icon)
            if D.ROW then K.Crop(icon, D.PIC - 2, D.H - 2) else K.Crop(icon, D.W - 2, D.FIELD - 2 - (foot and 7 or 0), D.ZOOM, D.MID) end
            S.Picture(icon, key, nil, true)
            ns.UI.IconVignette(face, icon, 0):SetDrawLayer("BORDER", 1)
            return icon
        end
        if D.ROW then
            local card = RowCard(face)
            local away = card ~= nil and AtMate(card, spell)
            local x = (D.MID_W + D.PIC) / 2
            if (card and RowSide(card, not away) or "LEFT") == "LEFT" then x = -x end
            at:SetSize(D.PIC, D.H)
            at:SetPoint("CENTER", face, "CENTER", x, 0)
            face.hpPicture, face.hpPictureAt = Draw(at, spell), at
            -- The other end as it waits, over the brackets that may stand there.
            local rest = card and card.hpMate and (away and card.hpPair.keep or not away and card.hpPair.mate)
            if rest or (card and rawget(card, "hpSideClocks")) then
                local other = CreateFrame("Frame", nil, face)
                other:SetSize(D.PIC, D.H)
                other:SetPoint("CENTER", face, "CENTER", -x, 0)
                if rawget(card, "hpSideClocks") then
                    at.hpOther = other
                    -- Cover the old brackets and inner rim, leaving the live
                    -- spell, time and sweep underneath this native head.
                    for _, edge in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
                        local line = K.Solid(face, "OVERLAY", { 0, 0, 0 })
                        line:SetPoint(edge, other, edge, 0, 0)
                        if edge == "TOP" or edge == "BOTTOM" then line:SetSize(D.PIC, 2)
                        else line:SetSize(2, D.H) end
                    end
                else
                    Draw(other, rest)
                end
            end
            -- A waiting or informational head covers the old brackets without lighting new ones.
            if rawget(face, "hpHollow") then return at end
            local rim = RowBrackets(face, at)
            rim.row, rim.over, rim.now, rim.host, rim.color = true, true, true, {}, { 1, 1, 1 }
            rims[at] = rim
            DressRim(rim)
            return at
        end
        at:SetPoint("TOPLEFT", face, "TOPLEFT", 0, D.FIELD - D.H)
        at:SetSize(D.W, D.FIELD)
        at.hpCardW = D.W
        local icon = Draw(at, spell, strip)
        if strip then S.CardStrip(face, at, "BORDER") end
        face.hpPicture, face.hpPictureAt = icon, at
        return at
    end
    -- A third field (Fire Nova, a trap, Cold Snap ...), at the card's right.
    function S.CardThird(parent)
        local f = S.Field(parent, D.FIELD)
        S.CardShape(f)
        S.CardLights(f)
        return f
    end
    -- A leveling character may have learned only one of the two spells: a plain field stands beside the card then, so that
    -- there is no hole, and with neither of them nothing does (gone). In a row the one end stays empty.
    -- A preview or a different action taking the same end restores it.
    local function Missing(f, missing, gone)
        if missing or rawget(f, "hpMissing") then
            local plain = rawget(f, "hpPlain")
            if plain then plain:SetShown(missing) end
            S.Visible(f, not missing or plain ~= nil and not gone)
            f.hpMissing = missing
        end
        return not missing
    end
    local function SideKnown(f, key, live, gone) return Missing(f, live and S.Knows(key) == false, gone) end
    -- What is not learned is missing on the player's own tile, in a fight, unlocked and in its example (t.mine: whether a
    -- sample's page is the player's own).
    local function Own(t) return t.mine == nil or t.mine() end
    -- Over the picture of what is not learned: the plain field of S.CardFill.
    local function PlainField(f)
        local plain = S.Kit().Solid(f, "ARTWORK", { 1, 1, 1 })
        plain:SetDrawLayer("ARTWORK", 2)
        plain:SetAllPoints(f.icon)
        ns.UI.Blend(plain, S.Kit().TRACK, S.Kit().RAISED)
        plain:Hide()
        f.hpPlain = plain
    end
    -- The same for a field a tile has beside its card on its own. learned: whether the build has what it is for.
    function S.SideLearned(t, f, learned)
        if not (D.ROW or rawget(f, "hpPlain")) then PlainField(f) end
        return Missing(f, Own(t) and not learned)
    end
    -- The two ends of a row, whatever spells they show now.
    local function RowKnown(t)
        for i = 1, 2 do
            local f = i == 1 and t.main or t.card.hpMate
            if f then SideKnown(f, rawget(f, "hpShown"), Own(t)) end
        end
    end
    -- In a row these are already the two spell pictures. Only change the
    -- sweep on a matching spell, never replace an active window or its time.
    local function RowClock(f, left, right, runL, runR)
        if not f then return end
        local key = rawget(f, "hpShown")
        if not key or key ~= left and key ~= right then return end
        local run = not rawget(f, "hpMissing") and ((key == left and runL == true) or (key == right and runR == true))
        if f.hpRuns == run then return end
        f.hpRuns = run
        if not f.cooldown then return end
        if run then S.Sweep(f.cooldown, key) else pcall(f.cooldown.Clear, f.cooldown) end
    end
    function S.SideSpells(t, left, right, runL, runR)
        if D.ROW then
            RowKnown(t)
            RowClock(t.main, left, right, runL, runR)
            RowClock(t.card.hpMate, left, right, runL, runR)
        else
            local live = Own(t)
            local none = live and S.Knows(left) == false and S.Knows(right) == false
            S.CardSpell(t.flankL, left, SideKnown(t.flankL, left, live, none) and runL == true, true)
            S.CardSpell(t.flankR, right, SideKnown(t.flankR, right, live, none) and runR == true, true)
        end
    end
    -- Laid anew only where the highlight's kind changed, and out of a fight: a card holds the game's aura containers.
    function S.CardRelay(t)
        if D.ROW and t.card then RowKnown(t) end
        if not t.Lay or t.layKind == S.GlowKind() or S.Locked() then return false end
        local w = t.Lay()
        if t.anchor then t.anchor.w = w end
        return true
    end
    function S.CheckSides(t, add)
        if not (t and t.main and t.card) then return end
        local a, b = t.flankL, t.flankR
        if D.ROW then
            a, b = t.main, t.card.hpMate
            if t.card.hpPair.home == "right" then a, b = b, a end
        end
        if not (a and b) then return end
        local key, run = D.ROW and "hpShown" or "hpSpell", D.ROW and "hpRuns" or "hpSweep"
        local function Side(f) return tostring(rawget(f, key) or "-") .. "/" .. (rawget(f, "hpMissing") and "none" or TF(rawget(f, run))) end
        add("sides=" .. Side(a) .. "," .. Side(b))
    end
    function S.CardSides(t, left, right)
        if D.ROW then t.card.hpSideClocks = true; return end
        t.flankL, t.flankR = S.CardThird(t.parent), S.CardThird(t.parent)
        t.main.hpFlankL, t.main.hpFlankR = t.flankL, t.flankR
        PlainField(t.flankL)
        PlainField(t.flankR)
        S.SideSpells(t, left, right, false, false)
        S.CardLay(t)
    end
    -- Plain fields where a side has fewer than the other (a talent not learned): a row is as wide at the left as at the
    -- right. owner keeps them; S.CardFill(owner, parent, left, right) fills the shorter list at its end.
    function S.CardFill(owner, parent, left, right)
        if D.ROW then owner.hpBlanks = rawget(owner, "hpBlanks") or {}; return end
        local blanks = rawget(owner, "hpBlanks") or {}
        owner.hpBlanks = blanks
        local short, miss = #left < #right and left or right, math.abs(#left - #right)
        for i = 1, math.max(miss, #blanks) do
            local f = blanks[i]
            if not f and i <= miss then
                f = S.Field(parent, D.FIELD)
                f.icon:SetColorTexture(1, 1, 1, 1)
                ns.UI.Blend(f.icon, S.Kit().TRACK, S.Kit().RAISED)
                S.CardShape(f)
                f.hpBlank, blanks[i] = true, f
            end
            f:SetShown(i <= miss)
            if i <= miss then short[#short + 1] = f end
        end
    end
    -- Any number of fields beside the card, both lists from it outwards; the card in the middle of the parent, which
    -- is as wide on both sides. Returns the width.
    function S.CardRow(parent, card, left, right)
        local gap, K = S.CardRoom(), S.Kit()
        S.CardFill(parent, parent, left, right)
        if D.ROW and rawget(card, "hpPair") and card.hpPair.take then
            -- One of them has the open end of the row.
            local first, second = left, right
            if card.hpPair.take == "right" then first, second = right, left end
            local f, only = nil, card.hpPair.only
            if only then
                for _, list in ipairs({ left, right }) do for i, one in ipairs(list) do if one == only then f = table.remove(list, i); break end end end
            else
                f = table.remove(first, 1) or table.remove(second, 1)
            end
            for _, list in ipairs({ left, right }) do for _, side in ipairs(list) do RowShape(side, D.FIELD) end end
            if f then RowPut(card, f, false); f:SetFrameLevel(card:GetFrameLevel() + 2) end
        end
        for _, side in ipairs({ { left, "BOTTOMRIGHT", "BOTTOMLEFT", -gap, "right" }, { right, "BOTTOMLEFT", "BOTTOMRIGHT", gap, "left" } }) do
            local to = card
            for i, f in ipairs(side[1]) do
                f:ClearAllPoints()
                f:SetPoint(side[2], to, side[3], side[4], 0)
                if rawget(f, "hpCell") then K.Join(f.hpCell, f, gap < 0 and side[5] or nil, i > 1) end
                to = f
            end
        end
        local w = card.hpW + 2 * math.max(#left, #right) * (D.FIELD + gap)
        parent:SetSize(w, D.H)
        S.SyncCardRims()
        return w
    end
    -- What the picture counts (charges, copies): marks along its foot, as the twist tile's. most: LayMarks may set up to
    -- so many later. m.On(on) shows them or gives the picture its whole height again.
    function S.CardMarks(f, n, most)
        local row = D.ROW and RowCard(f)
        if row then
            -- Under the plaque, in the middle of the row.
            local m = ns.UI.Marks(row, n, { max = most })
            m:SetPoint("BOTTOM", row, "BOTTOM", 0, 3)
            m:SetFrameLevel(row:GetFrameLevel() + 12)
            function m.On(on)
                if m.on == on then return end
                m.on = on
                RowLift(row, on and 4 or 0)
                m:SetShown(on)
            end
            m.On(true)
            return m
        end
        local strip = S.CardStrip(f, f)
        strip[3]:SetAlpha(0)   -- the marks bring their own
        local m = ns.UI.Marks(f, n, { max = most })
        -- However many, they fill the foot as far as a line does, 2 apart, on whole points: where that leaves one over it goes to
        -- the outer ones.
        local lay, all = m.LayMarks, (rawget(f, "hpCardW") or D.PIC) - 2 * D.IN
        function m:LayMarks(count)
            lay(self, count)
            local function Edge(i)
                local at = i * (all + 2) / count
                return at < (all + 2) / 2 and math.ceil(at) or math.floor(at)
            end
            for i = 1, count do
                local x = Edge(i - 1)
                self.segs[i]:SetSize(Edge(i) - 2 - x, ns.UI.MARKS.H)
                self.segs[i]:SetPoint("TOPLEFT", self, "TOPLEFT", 1 + x, -1)
            end
            self:SetSize(all + 2, ns.UI.MARKS.H + 2)
        end
        m:LayMarks(n)
        m.carrier:SetAlpha(0)
        m:SetPoint("BOTTOM", f, "BOTTOM", 0, D.LINE - 1)
        m:SetFrameLevel(f:GetFrameLevel() + 3)
        function m.On(on)
            if m.on == on then return end
            m.on, f.hpMarks = on, on and 7 or nil
            if rawget(f, "hpTime") then S.FieldTime(f) end
            f.icon:SetPoint("BOTTOMRIGHT", -1, on and 8 or 1)
            S.CardCrop(f.icon, f)
            strip:Show(on)
            m:SetShown(on)
        end
        m.On(true)
        return m
    end
    -- How far over a field's middle its time stands: in the middle of the picture that is seen, so over the middle where marks or a
    -- line stand at the foot, else right in it.
    function S.CardUp(f) return (rawget(f, "hpMarks") or rawget(f, "hpCardW") and rawget(f, "hpRun")) and D.UP or 0 end
    -- A count on a card: as large as the time at the other corner, and as far from its sides.
    function S.CardCount(chip)
        ns.SetFont(chip.text, S.TILE.TIME_CHIP, "OUTLINE")
        chip.text:ClearAllPoints()
        chip.text:SetPoint("BOTTOMRIGHT", chip, "BOTTOMRIGHT", -4, 2)
        chip.text:SetJustifyH("RIGHT")
        return chip
    end
    -- How far over a field's foot its count stands: over the line or the marks there, at one height on every field of a tile.
    function S.CardFoot(f) return rawget(f, "hpCardW") and D.COUNT or S.TILE.RUN_H end
    -- The seal's display keeps its cut corners beside the card, as it stands alone out of a fight: a seam over both closes them
    -- (the twist tile's own, T.Seam; mirrored: the steps alone).
    function S.CardSeam(card, side, on)
        card.hpSeams = rawget(card, "hpSeams") or {}
        local seam = card.hpSeams[side]
        if not seam then
            if not on then return end
            if side == "LEFT" and ns.Twist and ns.Twist.Seam then
                seam = ns.Twist.Seam(card)
                seam:SetSize(3, D.FIELD)
                seam:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", -1, 0)
                for i, part in ipairs(seam.parts) do part.across:SetSize(i == 2 and 3 or 2, 1) end
            else
                seam = CreateFrame("Frame", nil, card)
                for _, y in ipairs({ 0, D.FIELD - 2 }) do
                    local step = S.Kit().Solid(seam, "ARTWORK", { 0, 0, 0 })
                    step:SetSize(2, 2)
                    step:SetPoint("BOTTOM" .. side, card, "BOTTOM" .. side, side == "LEFT" and -1 or 1, y)
                end
            end
            seam:SetFrameLevel(card:GetFrameLevel() + 20)
            card.hpSeams[side] = seam
        end
        seam:SetShown(on == true)
    end
    -- From the card to a field beside it: one black line for both, on a row a gap, whatever the highlight is.
    function S.CardRoom() return D.ROW and D.GAP or -1 end
    -- A field as high as the side ones (or its frame), docked at the card or placed freely. Returns where it stands.
    function S.CardDock(t, child, anchor, field)
        local gap, mode = S.CardRoom(), S.SideDockMode(anchor)
        if mode == "left" then S.AttachSide(child, t.side, gap, anchor)
        else S.AttachSide(child, t.card, gap, anchor, (D.FIELD - D.H) / 2) end
        field = field or child
        t.over = mode == "left" and D.FIELD + gap or 0   -- how far it reaches out of the tile's frame
        local free = gap >= 0 or (mode == "free" and anchor ~= nil)
        S.Kit().Join(field.hpCell, field, not free and (mode == "left" and "right" or "left") or nil, mode == "left")
        return mode
    end
    -- The tile's size and where its fields stand, from the highlight chosen. It holds the game's aura containers: laid out
    -- of a fight only. Returns the width and the room under it.
    -- t.sealed: the seal's display stands at the left (Holy Shock): t.side goes to the right, and the tile is the card alone as the
    -- twist tile's is, what is beside it hangs on it.
    function S.CardLay(t)
        if t.heldProc then S.PlaceAuraSide(t.heldProc, t.parent) end
        local gap = S.CardRoom()
        local w = D.W + ((t.sealed or not t.side) and 0 or 2 * (D.FIELD + gap))
        if t.flankL then
            w = S.CardRow(t.parent, t.card, { t.flankL }, { t.flankR })
        else
            t.parent:SetSize(w, D.H)
        end
        if t.side then
            t.side:ClearAllPoints()
            if D.ROW and not t.sealed then
                -- Its window has the other end of the row while it runs.
                RowPut(t.card, t.side, false)
                t.side:SetFrameLevel(t.card:GetFrameLevel() + 4)
                w = D.W
                t.parent:SetSize(w, D.H)
            elseif t.sealed then t.side:SetPoint("BOTTOMLEFT", t.card, "BOTTOMRIGHT", gap, 0)
            else t.side:SetPoint("BOTTOMRIGHT", t.card, "BOTTOMLEFT", -gap, 0) end
            S.Kit().Join(t.side.hpCell, t.side, gap < 0 and (t.sealed and "left" or "right") or nil)
        end
        t.width, t.layKind = w, S.GlowKind()
        local _, up = S.GlowRoom(D.W, D.H)
        t.belowGap = math.max(4, up)
        S.SyncCardRims()
        return w, up
    end
    -- Where a field with a frame of its own (the scorch timer, Vengeance) stands from the tile's edge: x and y for its
    -- LEFT at the tile's RIGHT, or its RIGHT at the tile's LEFT.
    function S.CardEdge(side)
        local y = (D.FIELD - D.H) / 2
        if side == "left" then return -S.CardRoom(), y end
        return -D.FIELD, y
    end
end

-- Only the game knows which aura is up. Prepare a square beside the main
-- picture before combat. While it runs the caller changes only its own wrapper.
function S.PlaceAuraSide(wrap, host)
    if not wrap or S.Locked() then return end
    local gap = S.CardRoom()
    if wrap.gap == gap then return end
    wrap:ClearAllPoints()
    wrap:SetPoint("BOTTOMLEFT", host, "BOTTOMRIGHT", gap, 0)
    wrap.gap = gap
    local field = rawget(wrap, "field")
    if field and not S.AurasClosed() then S.Kit().Join(field.hpCell, field, gap < 0 and "left" or nil) end
end

function S.NumberRules(rules)
    local make = _G.C_StringUtil and _G.C_StringUtil.CreateNumericRuleFormatter
    if type(make) ~= "function" then return end
    local ok, fmt = pcall(make)
    if not ok or not fmt then return end
    local bound, accepted = pcall(fmt.SetBreakpoints, fmt, rules)
    if bound and accepted ~= false then return fmt end
end

function S.AuraClockOptions(amberAt)
    local opts = { textFormatter = S.NumberRules({
        { threshold = 0, step = 0.1, min = 0.1, format = "%.1f" },
        { threshold = 3, step = 1, format = "%d" },
    }) }
    if amberAt then
        local ok, color = pcall(function()
            local curve, warm, white = _G.C_CurveUtil.CreateColorCurve(), ns.UI.SIGNAL.amber.text, ns.UI.COLOR.white
            curve:SetType(Enum.LuaCurveType.Step)
            curve:AddPoint(0, CreateColor(warm[1], warm[2], warm[3], 1))
            curve:AddPoint(amberAt, CreateColor(white[1], white[2], white[3], 1))
            return { curve = curve, property = Enum.DurationTextBindingProperty.RemainingDuration }
        end)
        if ok then opts.textColor = color end
    end
    return opts
end

function S.BindFieldTimer(b, f, opts)
    local fmt = S.WholeSecFormatter()
    local basic = fmt and { textFormatter = fmt } or {}
    local ok, took = pcall(b.SetDurationText, b, f.hpTime, opts or basic)
    if opts and (not ok or took == false) then ok, took = pcall(b.SetDurationText, b, f.hpTime, basic) end
    if not ok or took == false then ok, took = pcall(b.SetDurationText, b, f.hpTime, {}) end
    if not ok or took == false then f.hpTime:Hide() end
    local dir = Enum and Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.RemainingTime
    local bar = S.SetRun(f, 1, "run")
    local bound, accepted = pcall(b.SetDurationBar, b, bar, dir ~= nil and { direction = dir } or {})
    if not bound or accepted == false then S.SetRun(f, nil) end
    return ok and took ~= false, bound and accepted ~= false
end

function S.AuraSide(host, group, rankKey, spell, target, opts)
    if S.AurasClosed() then return end
    local size = S.CARD.FIELD
    local wrap = CreateFrame("Frame", nil, host)
    wrap:SetSize(size, size)
    wrap:SetAlpha(0)
    S.PlaceAuraSide(wrap, host)
    local ok = pcall(function()
        local ids = {}
        for _, id in ipairs(S.RANKS[rankKey]) do ids[id] = true end
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetAllPoints(wrap)
        if box:SetUnit(target and "target" or "player") == false then error("unit refused") end
        local spec = {
            candidateFilters = { includeSpellIDs = ids },
            initializeFrame = function(b)
                b:SetSize(size, size)
                if target then b:SetPoint("TOPLEFT", box, "TOPLEFT") end
                b:EnableMouse(false)
                local f = S.Field(b, size)
                S.CardShape(f)
                f:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
                S.Kit().Join(f.hpCell, f, rawget(wrap, "gap") < 0 and "left" or nil)
                if target then
                    if b:SetIcon(f.icon) == false then error("icon refused") end
                else
                    S.Picture(f.icon, spell, nil, true)
                end
                S.FieldRun(f, "run")
                S.FieldTime(f)
                wrap.time, wrap.bar = S.BindFieldTimer(b, f, opts)
                wrap.field = f
            end,
        }
        local added
        if target then
            added = box:AddAuraSlot(group .. "Side", "HARMFUL|PLAYER", spec)
        else
            spec.maxFrameCount = 1
            spec.layout = { elementWidth = size, elementHeight = size, elementSpacing = 0 }
            added = box:AddAuraGroup(group .. "Side", "HELPFUL|PLAYER", spec)
        end
        if added == false then error("group refused") end
        box:Show()
        wrap.box = box
    end)
    if ok then return wrap end
    wrap:Hide()
end


-- Native timed plaque face inside an AuraContainer button (e.g. Clearcasting FREE CAST on Enhancement/Elemental):
-- stays inside the plaque bounds shared with higher-priority BOLT/MASTERY overlays, adds
-- a 2 px native SetDurationBar foot line over a dark contrast track and native whole-second SetDurationText on the
-- right. The word always shares the tile's axis, even if the client declines SetDurationText.
do
    local wholeSecFmt
    local function WholeSecFormatter()
        if wholeSecFmt ~= nil then return wholeSecFmt or nil end
        wholeSecFmt = false
        local su = _G.C_StringUtil
        if su and type(su.CreateNumericRuleFormatter) == "function" then
            local ok, f = pcall(su.CreateNumericRuleFormatter)
            if ok and f and pcall(f.SetBreakpoints, f, { { threshold = 0, step = 1, format = "%d" } }) then
                wholeSecFmt = f
            end
        end
        return wholeSecFmt or nil
    end

    S.WholeSecFormatter = WholeSecFormatter

    -- The line at a head's foot, its ground and the seconds at its right; Room(timed, text) puts the word beside them.
    local function HeadClock(face, word, pal)
        local K, runH = S.Kit(), S.TILE.RUN_H
        local barBack = face:CreateTexture(nil, "ARTWORK", nil, 3)
        barBack:SetColorTexture(0, 0, 0, 0.85)
        ns.UI.Unsnap(barBack)
        -- The plaque the line and the seconds stand on: all of the head, in a row only what is filled of it.
        local on = S.CARD.ROW and rawget(face, "hpFill") or face
        local barIn = on == face and 2 or 1
        barBack:SetPoint("BOTTOMLEFT", on, "BOTTOMLEFT", barIn, 1)
        barBack:SetPoint("BOTTOMRIGHT", on, "BOTTOMRIGHT", -barIn, 1)
        barBack:SetHeight(runH + 1)

        local bar = CreateFrame("StatusBar", nil, face)
        bar:SetFrameLevel(face:GetFrameLevel() + 1)
        bar:SetPoint("BOTTOMLEFT", on, "BOTTOMLEFT", barIn, 1)
        bar:SetPoint("BOTTOMRIGHT", on, "BOTTOMRIGHT", -barIn, 1)
        bar:SetHeight(runH)
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        bar:SetStatusBarColor(0.800, 1.000, 0.878)
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(1)

        local yOff = K.TEXT_DROP   -- in the middle of what the line leaves
        local secs = face:CreateFontString(nil, "OVERLAY")
        ns.SetFont(secs, S.TILE.PLAQUE_MIN, "")
        local ink = pal.text
        secs:SetTextColor(ink[1], ink[2], ink[3])
        secs:SetShadowOffset(0, 0)
        secs:SetWordWrap(false)
        if secs.SetMaxLines then secs:SetMaxLines(1) end
        secs:SetJustifyH("RIGHT")
        secs:SetPoint("RIGHT", on, "RIGHT", -3, yOff)
        return bar, barBack, secs, function(timed, text)
            -- In the middle; a word too long to stand there beside its seconds in the middle of what they leave.
            local time = timed and S.TILE.TIME_ROOM or 0
            local long = timed and #text > 6
            word:ClearAllPoints()
            word:SetPoint("CENTER", on, "CENTER", long and -math.floor(time / 2) or K.TEXT_NUDGE, yOff)
            word.hpRoom, word.hpFull = S.CARD.ROOM - (long and time or 2 * time), text
            K.FitPlaque(word)
        end
    end

    -- The same on a preview's head, for a word the game writes with its buff's seconds; left: nil without them.
    function S.HeadSeconds(t, left, dur)
        local p = t.plates[t.kind]
        local clock = rawget(p, "clock")
        if not clock then
            if not left then return end
            clock = { HeadClock(p.plate, p.text, S.Kit().PLAQUES[t.kind]) }
            clock.room, p.clock = p.text.hpRoom, clock
        end
        for i = 1, 3 do clock[i]:SetShown(left ~= nil) end
        if left then clock[1]:SetValue(left / dur); clock[3]:SetText(tostring(left)) end
        clock[4](left ~= nil, S.HeadWord(t.word, t.wordSpell))
        if not left then p.text.hpRoom = clock.room; S.Kit().FitPlaque(p.text) end
    end

    -- The seconds beside the word of an own tile's example (d.secs) while it is unlocked. Without any they go again: first of all, as
    -- the word they stand beside is still on the tile then.
    function S.TileSeconds(t, secs)
        if rawget(t, "hpSecs") == secs then return end
        t.hpSecs = secs
        S.HeadSeconds(t, secs, 15)
    end

    function S.BindTimedPlaque(button, wrap, wordText, paletteKey, opts)
        local K = S.Kit()
        local pal = K.PLAQUES[paletteKey or "swing"] or K.PLAQUES.swing
        local face = CreateFrame("Frame", nil, button, "DisableUntrustedLayoutScriptsTemplate")
        face:SetAllPoints(wrap)
        face:SetFrameLevel(wrap:GetFrameLevel() + 1)
        wordText = S.HeadWord(wordText)
        local word = S.HeadFill(face, pal, wordText, opts and opts.over or "beside")
        if opts and opts.picture then return S.TimedPicture(button, face, word, pal, opts) end

        local bar, barBack, secs, Room = HeadClock(face, word, pal)
        local okBar = false
        if type(button.SetDurationBar) == "function" then
            local running = _G.Enum and _G.Enum.StatusBarTimerDirection and _G.Enum.StatusBarTimerDirection.RemainingTime
            local ok, res = pcall(button.SetDurationBar, button, bar, running ~= nil and { direction = running } or {})
            okBar = ok and res ~= false
        end
        if not okBar then
            bar:Hide()
            barBack:Hide()
        end
        local okTime = false
        if type(button.SetDurationText) == "function" then
            local fmt = WholeSecFormatter()
            local ok, res
            if fmt then ok, res = pcall(button.SetDurationText, button, secs, { textFormatter = fmt }) end
            if not (ok and res ~= false) then ok, res = pcall(button.SetDurationText, button, secs, {}) end
            okTime = ok and res ~= false
        end
        if not okTime then secs:Hide() end
        Room(okTime, wordText)
        face.bar, face.barBack, face.secs, face.word = bar, barBack, secs, word
        return face, okTime, okBar
    end

    -- The same with its own picture (opts.picture: its spell): the word alone in the head, its seconds in the middle of the
    -- picture and its line at the foot, as on every field.
    function S.TimedPicture(button, face, word, pal, opts)
        local at = S.HeadPicture(face, opts.picture, true)
        local bar = CreateFrame("StatusBar", nil, face)
        bar:SetFrameLevel(face:GetFrameLevel() + 1)
        bar:SetPoint("BOTTOMLEFT", at, "BOTTOMLEFT", S.CARD.IN, S.CARD.LINE)
        bar:SetPoint("BOTTOMRIGHT", at, "BOTTOMRIGHT", -S.CARD.IN, S.CARD.LINE)
        bar:SetHeight(ns.UI.MARKS.H)
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        local tone = pal and pal.fill or { 1, 1, 1 }
        bar:SetStatusBarColor(tone[1], tone[2], tone[3])
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(1)
        local running = _G.Enum and _G.Enum.StatusBarTimerDirection and _G.Enum.StatusBarTimerDirection.RemainingTime
        local okBar, took = pcall(button.SetDurationBar, button, bar, running ~= nil and { direction = running } or {})
        okBar = okBar and took ~= false
        if not okBar then bar:Hide() end
        local over = CreateFrame("Frame", nil, face, "DisableUntrustedLayoutScriptsTemplate")
        over:SetAllPoints(at)
        over:SetFrameLevel(face:GetFrameLevel() + 2)
        local secs = over:CreateFontString(nil, "OVERLAY")
        ns.SetFont(secs, S.CARD.TIME, "OUTLINE")
        secs:SetTextColor(1, 1, 1)
        local drop = ns.UI.FigureDrop(S.CARD.TIME)
        secs:SetPoint("CENTER", at, "CENTER", S.Kit().TEXT_NUDGE, drop + S.CARD.UP)
        local fmt, okTime, res = WholeSecFormatter(), false, nil
        if fmt then okTime, res = pcall(button.SetDurationText, button, secs, { textFormatter = fmt }) end
        if not (okTime and res ~= false) then okTime, res = pcall(button.SetDurationText, button, secs, {}) end
        okTime = okTime and res ~= false
        if not okTime then secs:Hide() end
        face.bar, face.secs, face.word = bar, secs, word
        return face, okTime, okBar
    end

    -- Reusable lazy OOC timed plaque sibling frame on UIParent, centred on the tile so it
    -- shares the exact tile plaque spot while the tile sits at alpha 0 out of combat. Used consistently across
    -- every Clearcasting spec (Shaman Enhancement/Elemental, Druid Balance/Feral/Restoration).
    function S.OocPlaque(opts)
        local p = {
            built = false, failed = false, pending = false, retry = false,
            why = "none", arm = "idle", time = nil, bar = nil,
            wrap = nil, box = nil, scale = nil, scalePending = false,
        }

        function p.SyncScale()
            if not p.wrap then return end
            local scale = ns.TwistScale()
            if p.scale == scale then return end
            if Locked() then p.scalePending = true; return end
            p.scalePending = false
            p.scale = scale
            p.wrap:SetScale(scale)
        end

        function p.Attach(parent)
            if not parent or p.built or p.failed then return end
            if Locked() or (S.AurasClosed and S.AurasClosed()) then
                p.pending = true
                if not Locked() and not p.retry then
                    p.retry = true
                    ns.After(1, function()
                        p.retry = false
                        if p.pending then
                            p.Attach(parent)
                            if opts.onRetry then pcall(opts.onRetry) end
                        end
                    end)
                end
                return
            end
            p.pending = false
            local okA, whyA = S.EnsureAuraContainer()
            if not okA then p.failed, p.why = true, whyA; return end
            local ids = {}
            for _, id in ipairs(S.RANKS[opts.rankKey] or {}) do ids[id] = true end
            local ok, err = pcall(function()
                local wrap = CreateFrame("Frame", nil, UIParent)
                wrap:SetFrameStrata("MEDIUM")
                wrap:SetSize(S.CARD.W, S.CARD.HEAD)
                local scale = ns.TwistScale()
                wrap:SetScale(scale)
                S.PlacePlaque(wrap, parent)
                wrap:SetFrameLevel(parent:GetFrameLevel() + (opts.level or 8))
                wrap:Show()
                wrap:SetAlpha(0)
                local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
                box:SetSize(1, 1)
                box:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
                if box:SetUnit("player") == false then error("unit refused") end
                local added = box:AddAuraGroup(opts.group, "HELPFUL|PLAYER", {
                    maxFrameCount = 1,
                    candidateFilters = { includeSpellIDs = ids },
                    layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
                    initializeFrame = function(b)
                        b:SetSize(1, 1)
                        b:EnableMouse(false)
                        local _, okTime, okBar = S.BindTimedPlaque(b, wrap, opts.word or "FREE CAST", opts.palette or "swing", { over = "alone" })
                        p.time, p.bar = okTime, okBar
                    end,
                })
                if added == false then error("group refused") end
                box:Show()
                p.wrap, p.box, p.scale = wrap, box, scale
            end)
            if not ok then
                p.failed, p.why = true, tostring(err):sub(1, 32)
                S.RetryAura(p, function()
                    if p.built or not p.failed then return end
                    p.failed = false
                    p.Attach(parent)
                    if p.built and opts.onRetry then pcall(opts.onRetry) end
                end)
                return
            end
            p.built, p.why = true, "built"
        end

        function p.Sync(parent, on, optOn, unlocked, skipWhy)
            local owned = parent and parent.hcAnchorKey and S.UnifiedCardOwns and S.UnifiedCardOwns(parent.hcAnchorKey)
            local wantOoc = on == true and optOn == true and not owned and not S.inCombat and not unlocked and ns.ClassDisplaysOn()
            if wantOoc and parent and not p.built and not p.failed then
                p.Attach(parent)
            elseif on == true and optOn == true and S.inCombat and parent and not p.built and not p.failed then
                p.pending = true
            elseif not (on == true and optOn == true) then
                p.pending = false
            end
            p.SyncScale()
            if p.wrap then S.Visible(p.wrap, wantOoc) end
            local arm
            if not optOn then arm = "option"
            elseif not on then arm = skipWhy or "tileOff"
            elseif S.inCombat then arm = "fight"
            elseif unlocked then arm = "unlocked"
            elseif p.built then arm = "armed"
            elseif p.failed then arm = "failed"
            elseif p.pending then arm = "pending"
            else arm = "idle" end
            p.arm = arm
            return arm
        end

        function p.Status()
            if p.built then return "built" end
            if p.failed then return "failed:" .. tostring(p.why):sub(1, 24) end
            if p.pending then return "pending" end
            return "none"
        end

        function p.Reset()
            p.built, p.failed, p.pending, p.retry = false, false, false, false
            p.why, p.arm, p.time, p.bar = "none", "idle", nil, nil
            p.wrap, p.box, p.scale, p.scalePending = nil, nil, nil, false
        end

        return p
    end
end

-- Running: a foot line of 2 in the signal (run by default) inside the key line, a black line over it; a StatusBar
-- the module (or the game: SetDurationBar) runs from 1 to 0. It is no count: counts are figures (S.SetCount).
function S.FieldRun(field, tone)
    local bar = rawget(field, "hpRun")
    if not bar then
        local over = Over(field)
        local card = rawget(field, "hpCardW") ~= nil
        local inset, up, high = card and S.CARD.IN or 2, card and S.CARD.LINE or 1, card and ns.UI.MARKS.H or S.TILE.RUN_H
        local back
        if card then
            back = S.CardStrip(over, field)
        else
            back = over:CreateTexture(nil, "ARTWORK")
            back:SetColorTexture(0, 0, 0, 0.85)
            ns.UI.Unsnap(back)
            back:SetPoint("BOTTOMLEFT", field, "BOTTOMLEFT", 1, 1)
            back:SetPoint("BOTTOMRIGHT", field, "BOTTOMRIGHT", -1, 1)
            back:SetHeight(S.TILE.RUN_H + 1)
        end
        bar = CreateFrame("StatusBar", nil, over)
        -- Clear of the points that cut the field's corners.
        bar:SetPoint("BOTTOMLEFT", field, "BOTTOMLEFT", inset, up)
        bar:SetPoint("BOTTOMRIGHT", field, "BOTTOMRIGHT", -inset, up)
        bar:SetHeight(high)
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(1)
        bar.back = back
        bar:Hide(); back:Hide()
        field.hpRun = bar
        if card and rawget(field, "hpTime") then S.FieldTime(field) end   -- the middle over it
        tone = tone or "run"
    end
    if tone and bar.hpTone ~= tone then
        local t, keyName = SpecTone(tone, "run")
        if bar._runCol ~= t.line then
            bar._runCol = t.line
            bar:SetStatusBarColor(t.line[1], t.line[2], t.line[3])
        end
        bar.hpTone = keyName
    end
    return bar
end

-- share: what is left (0..1), nil hides the line.
function S.SetRun(field, share, tone)
    local bar = S.FieldRun(field, tone)
    if not (Plain(share) and type(share) == "number") then
        if bar._runShown ~= false then
            bar:Hide(); bar.back:Hide()
            bar._runShown, bar._runVal = false, nil
        end
        return bar
    end
    if rawget(field, "hpMarks") then return bar end   -- its foot is the marks': the time stands as a figure
    local v = math.max(0, math.min(1, share))
    if bar._runVal ~= v then
        bar:SetValue(v)
        bar._runVal = v
    end
    if bar._runShown ~= true then
        bar:Show(); bar.back:Show()
        bar._runShown = true
    end
    return bar
end

-- Missing: a frame of one unit in ember on the key line (and a notice says what is missing).
local MISS_EDGE_KEYS = { "top", "left", "right", "bottom" }
function S.SetMiss(field, on)
    local want = on == true
    local lines = rawget(field, "hpMiss")
    if not lines then
        if not (want and ns.UI.Lines) then return end
        lines = ns.UI.Lines(Over(field), SIGNAL.miss.line, 0, "OVERLAY", 7)
        -- Along the key line, whose corners are cut.
        if rawget(field, "hpCell") then
            for _, side in ipairs({ { "top", "TOPLEFT", "TOPRIGHT", 2, 0 }, { "bottom", "BOTTOMLEFT", "BOTTOMRIGHT", 2, 0 },
                { "left", "TOPLEFT", "BOTTOMLEFT", 0, 2 }, { "right", "TOPRIGHT", "BOTTOMRIGHT", 0, 2 } }) do
                local line, x, y = lines[side[1]], side[4], side[5]
                line:SetPoint(side[2], field, side[2], x, -y)
                line:SetPoint(side[3], field, side[3], -x, y)
            end
        end
        field.hpMiss = lines
    elseif field.hpMissing == want then
        return
    end
    for i = 1, 4 do lines[MISS_EDGE_KEYS[i]]:SetShown(want) end
    field.hpMissing = want
end

-- In one call: "ready" (lit; the module shows its glow), "run" (lit, the foot line at share in tone), "wait"
-- (drained and darkened, opaque), "miss" (lit, the ember frame), "off" or nil (lit, nothing more).
function S.FieldState(field, state, share, tone)
    S.Lit(field, state ~= "wait")
    if state == "miss" or rawget(field, "hpMiss") then S.SetMiss(field, state == "miss") end
    if state == "run" then
        S.SetRun(field, share or 1, tone)
    elseif rawget(field, "hpRun") then
        S.SetRun(field, nil)
    end
    field.hpState = state
end

-- A word over a field only where it tells a state (TAUNT under Seal of Fury, TAUNTS, x2): 13 OUTLINE, its foot
-- 6 over the field or the highlight's room (S.GlowRoom), whichever is more; gold for ready (now), light ember for a
-- warning (miss), dim otherwise. Static names (SWIFT, TRAP, NOVA, SPEAR, SNAP) are none. nil or "" hides it.
function S.Label(field, word, tone)
    local fs = rawget(field, "hpLabel")
    if not fs then
        fs = field:CreateFontString(nil, "OVERLAY")
        ns.SetFont(fs, S.TILE.LABEL_SIZE, "OUTLINE")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        field.hpLabel = fs
    end
    if word == nil or word == "" then
        if fs._lblWord ~= "" then
            fs._lblWord, fs._lblTone, fs._lblGlow = "", nil, nil
            fs:SetText(""); fs:Hide()
        end
        return fs
    end
    local gk = S.GlowKind()
    if fs._lblWord == word and fs._lblTone == tone and fs._lblGlow == gk then return fs end
    local w, h = Measure(field, S.TILE.FIELD, S.TILE.FIELD)
    local _, up = S.GlowRoom(w, h)
    fs:ClearAllPoints()
    fs:SetPoint("BOTTOM", field, "TOP", 0, math.max(S.TILE.LABEL_GAP, up or 0))
    local _, name = SpecTone(tone)
    local c = name == "now" and SIGNAL.now.line or (name == "miss" and SIGNAL.miss.text) or S.DIM
    fs:SetTextColor(c[1], c[2], c[3])
    fs:SetText(word)
    fs:Show()
    fs.hpTone = name
    fs._lblWord, fs._lblTone, fs._lblGlow = word, tone, gk
    return fs
end

-- A spell's picture on a texture (specs: spell IDs or keys of S.RANKS, the first the client tells). None told, which
-- happens for a moment after a login: the question mark, never the bare black ground or the last spell's picture, and it
-- is asked for again every second. calm: only out of a fight, for what hangs in the game's own frames.
S.NO_ICON = 134400   -- Interface\\Icons\\INV_Misc_QuestionMark
do
    local untold, waiting = {}, false
    -- Auto Shot is a hunter's whole card between two strikes: its icon from the game's data, whatever the client tells.
    local ART = { autoShot = 132369 }
    local function Told(a, b)
        local texture = ART[a] or S.SpellTexture(a)
        if texture == nil and b ~= nil then texture = S.SpellTexture(b) end
        if texture == 0 then return nil end   -- no file: drawn as nothing
        return texture
    end
    local Ask
    local function Again()
        if waiting then return end
        waiting = true
        ns.After(1, Ask)
    end
    function Ask()
        waiting = false
        local locked = Locked()
        for texture, want in pairs(untold) do
            if not (locked and want.calm) then
                local got = Told(want.a, want.b)
                if got then untold[texture] = nil; texture:SetTexture(got) else want.left = want.left - 1 end
                if want.left <= 0 then untold[texture] = nil end   -- a minute: the client does not know it
            end
        end
        if next(untold) then Again() end
    end
    function S.Picture(texture, a, b, calm)
        local got = Told(a, b)
        texture:SetTexture(got or S.NO_ICON)
        if got then untold[texture] = nil; return end
        untold[texture] = { a = a, b = b, calm = calm, left = 60 }
        Again()
    end
    -- The texture shows something else now.
    function S.PictureDone(texture) untold[texture] = nil end
end
-- Of a row's two pictures it is the one that shows this spell, wherever the frame around them points.
function S.SetIcon(field, key)
    local card = S.CARD.ROW and rawget(field, "hpCore")
    local mate = card and card.hpMain == field and card.hpMate
    S.Picture((mate and rawget(mate, "hpShown") == key and mate or field).icon, key)
end

-- Bright and lit, or waiting: drained and darkened to S.TILE.WAIT_SHADE, opaque, so the world does not
-- show through it (transparent it looks milky on a bright world). field.hpShade: the shade it has.
local function Shade(field, on)
    local lit = on == true
    if field._lit == lit then return end
    field._lit = lit
    local v = lit and 1 or S.TILE.WAIT_SHADE
    field.icon:SetDesaturated(not lit)
    field.icon:SetVertexColor(v, v, v)
    field.icon:SetAlpha(1)
    field.hpShade = v
end
function S.Lit(field, on)
    local card = S.CARD.ROW and rawget(field, "hpCore")
    if card and card.hpMate and card.hpMain == field then
        -- Of a row's two pictures the one that is meant takes it; the other is dark only while its spell cools, in an example
        -- where its word says so (S.Words, cools).
        local to = S.CardMeant(field)
        local rest = to == field and card.hpMate or field
        local key = rawget(rest, "hpShown")
        Shade(rest, not (key and (key == rawget(card, "hpCools") or S.Ready and S.Ready(key) == "cooling")))
        return Shade(to, on)
    end
    return Shade(field, on)
end

-- Settings the tile kit follows: the tile look's highlight (Tile look page).
function S.GlowKind() return ns.Twist.GlowKind() end
function S.GlowColor() return ns.db and ns.db.twistGlowColor or "gold" end
-- The room the chosen highlight wants beside a lit field of w x h (h defaults to w), and over it for a
-- label: every tile keeps its neighbours that far, so a highlight never lies on another field (Twist.lua,
-- GlowRoomFor).
function S.GlowRoom(w, h) return S.Kit().GlowRoom(S.GlowKind(), w, h or w) end

-- ---------------------------------------------------------------------------------------------
-- Dynamic balanced side-tile docking & manual slot ordering.
-- Keeps auxiliary tiles balanced left/right (max 2 per side in "balanced" mode), lets players
-- pick Left / Right / Free (independent movable anchor in /hc unlock), and lets multi-slot
-- classes reorder their fields manually out of combat.
-- ---------------------------------------------------------------------------------------------
-- Unedited groups inherit the user's original setting. Only an explicit move in the
-- editor overrides it, even on an existing all-free profile. No migration of coordinates.
S.sideAnchors = {}
function S.SideDockMode(key)
    local db = ns.db
    local v = db and db.tileSideDock
    if key and db then
        local a = type(key) == "table" and key or S.anchors[key]
        local link = a and db[a.linkKey]
        if link == "free" then return "free" end
        if link == "main" and v == "free" then return "balanced" end
    end
    if v == "left" or v == "right" or v == "free" then return v end
    return "balanced"
end

-- What the setting moves now (Tile look page): this build's groups, but for those the player has put somewhere by hand.
function S.SideGroups()
    local out = {}
    for _, a in ipairs(S.sideAnchors) do
        local link = ns.db and ns.db[a.linkKey]
        if link ~= "free" and link ~= "main" and S.Active(a.module) and a.sideWanted() == true and not (a.noHost and a.noHost()) then
            out[#out + 1] = a.label
        end
    end
    return out
end

-- Half a card with a field beside it, including its glow clearance,
-- then the room around a single side field.
function S.SideRoom()
    return S.CARD.W / 2 + S.CARD.FIELD + math.max(0, S.CardRoom()) + S.GlowRoom(S.CARD.FIELD), S.GlowRoom(S.CARD.FIELD)
end

-- Give simultaneously available groups separate places even before the first
-- drag. Use fixed slots so talent changes never shift the other free group.
local secondSide = { mageScorchDock = true }
function S.SideAnchor(key, label, x, y, w, h, mod, enabledFn)
    local a = S.Anchor(key, label, x, y, w, h)
    a.module, a.routine, a.side, a.linkKey = mod, true, true, key .. "Link"
    ns.DEFAULTS[a.linkKey] = "auto"
    S.sideAnchors[#S.sideAnchors + 1] = a
    a.AutoPlace = function(defaultX)
        local base = ns.LayoutY(S.AnchorScale(a))
        if key == "holySpellsDock" then
            local _, _, lift = ns.Hammer.RowPlace(true)
            return 0, LayoutMainY("PALADIN") + lift + h / 2
        end
        if key == "retShockVeng" then return 120, base + h + S.MAIN_GAP end
        local reach, gap = S.SideRoom()
        local first = math.max(defaultX, reach + gap + w / 2)
        if secondSide[key] then first = first + S.CARD.FIELD + 2 * gap end
        return first, base
    end
    a.sideWanted = enabledFn or function() return true end
    a.enabled = function()
        return a.sideWanted() == true and (S.SideDockMode(a) == "free" or (a.noHost and a.noHost()) or false)
    end
    return a
end

-- Anchors a single side attachment (SPEAR, TRAP, NOVA, SNAP, SACRIFICE) according to tileSideDock.
-- Returns the effective dock mode so callers can track layout invalidation cleanly.
function S.AttachSide(child, host, gap, freeAnchor, yOff)
    local mode = S.SideDockMode(freeAnchor)
    if not (child and host) then return mode end
    if freeAnchor then freeAnchor.sideTarget = child end
    child:ClearAllPoints()
    if mode == "free" and freeAnchor then
        local holder = S.AnchorFrame(freeAnchor)
        child:SetPoint("CENTER", holder, "CENTER", 0, 0)
    elseif mode == "left" then
        child:SetPoint("RIGHT", host, "LEFT", -(gap or 6), yOff or 0)
    else
        child:SetPoint("LEFT", host, "RIGHT", gap or 6, yOff or 0)
    end
    return mode
end

S.TileOrders = {}
local tileOrderCache = {}
function S.RegisterTileOrder(def)
    if type(def) ~= "table" or not def.key then return end
    tileOrderCache[def.key] = nil
    for i = 1, #S.TileOrders do
        if S.TileOrders[i].key == def.key then S.TileOrders[i] = def; return end
    end
    S.TileOrders[#S.TileOrders + 1] = def
end

function S.TileOrder(groupKey, defaults)
    local saved = ns.db and type(ns.db.tileOrder) == "table" and ns.db.tileOrder[groupKey] or false
    local cached = tileOrderCache[groupKey]
    if cached and cached.saved == saved and cached.defaults == defaults then
        return cached.list
    end
    local out, seen = {}, {}
    local allowed = {}
    for i = 1, #defaults do allowed[defaults[i]] = true end
    if type(saved) == "table" then
        for i = 1, #saved do
            local k = saved[i]
            if allowed[k] and not seen[k] then
                seen[k] = true
                out[#out + 1] = k
            end
        end
    end
    for i = 1, #defaults do
        local k = defaults[i]
        if not seen[k] then
            seen[k] = true
            out[#out + 1] = k
        end
    end
    tileOrderCache[groupKey] = { saved = saved, defaults = defaults, list = out, sig = table.concat(out, ",") }
    return out
end

function S.TileOrderSig(groupKey, defaults)
    S.TileOrder(groupKey, defaults)
    return tileOrderCache[groupKey].sig
end

function S.SwapTileOrder(groupKey, defaults, i, j)
    if not ns.db then return end
    local cur = S.TileOrder(groupKey, defaults)
    if not (cur[i] and cur[j]) then return end
    local list = {}
    for k = 1, #cur do list[k] = cur[k] end
    list[i], list[j] = list[j], list[i]
    if type(ns.db.tileOrder) ~= "table" then ns.db.tileOrder = {} end
    ns.db.tileOrder[groupKey] = list
    tileOrderCache[groupKey] = nil
    S.OnOption()
end

function S.ResetTileOrder(groupKey)
    if not ns.db or type(ns.db.tileOrder) ~= "table" then return end
    ns.db.tileOrder[groupKey] = nil
    if not next(ns.db.tileOrder) then ns.db.tileOrder = nil end
    tileOrderCache[groupKey] = nil
    S.OnOption()
end

-- ---------------------------------------------------------------------------------------------
-- Independent movable reminder chip anchors: every class's missing-buff / missing-debuff
-- reminder chip sits on its own UIParent anchor (scaled with twistScale), with a static sample
-- for /hc unlock & Preview, alpha-only toggling in combat and through global pauses, OOC retirement
-- of individually disabled chips, and automatic SetClipsChildren refresh after OOC moves.
-- ---------------------------------------------------------------------------------------------
do
    S.CHIP_Y = -225       -- right below default main tile (foot at -206, S.PlaceDrop) with 10 px glow clearance
    S.CHIP_ROW2_Y = -247  -- row 2 beneath S.CHIP_Y (18 px chip + 4 px gap)
    S.CHIP_GAP = 6
    S.chipAnchors = {}

    function S.SyncMains(class)
        if not class or Locked() then return end
        S.PlaceMains(class)
    end

    -- A chip under a tile (UI.Chip). fixedW = true preserves the exact configured chip width (used by compact fixed-width chips like COR/BOA/SL
    -- or NO REND/NO IMMOLATE/NO PAIN); otherwise measures the rendered word (even width, fallbackW minimum).
    function S.NativeChip(parent, word, decor, fallbackW, opts)
        local h = (opts and opts.h) or S.TILE.TAG_H
        local tone = (opts and opts.tone) or "miss"
        local plaqueKind = (opts and opts.plaqueKind) or (tone == "now" and "now" or "warn")
        local fixedW = opts and opts.fixedW == true
        local UI = ns.UI
        if not fixedW then
            local tag = CreateFrame("Frame", nil, parent, "DisableUntrustedLayoutScriptsTemplate")
            local chip = UI.Chip(tag, { tone = tone })
            chip:SetAllPoints(tag)
            local natural = chip:SetChip(word, tone, S.SpellTexture and S.SpellTexture(decor) or nil)
            local least = UI.CHIP.TEXT_X + UI.CHIP.PAD_R
            local w = natural > least and 2 * math.ceil(natural / 2) or fallbackW
            tag:SetSize(w, h)
            tag.chip, tag.word, tag.hpTone = chip, chip.word, chip.hpTone
            tag.hpChip, tag.hpHollow = chip.hpChip, chip.hpHollow
            return tag, w
        end
        local K = S.Kit()
        local palette = K.PLAQUES[plaqueKind] or K.PLAQUES.warn
        local tag = CreateFrame("Frame", nil, parent, "DisableUntrustedLayoutScriptsTemplate")
        tag:SetSize(fallbackW, h)
        K.PlaqueFill(tag, palette)
        local text = K.PlaqueText(tag, word, palette, S.TILE.TAG_SIZE)
        text:SetPoint("CENTER", K.TEXT_NUDGE, K.TEXT_DROP)
        S.DecoratePlaque(tag, text, decor)
        tag.word = text
        return tag, fallbackW
    end

    -- Reserve vertical room below a standing class tile for any enabled chip anchor sitting directly beneath it
    -- so a second simultaneously active main tile (manual hybrid) never overlaps the chips.
    function S.ChipBottomExtra(tileAnchor, class)
        local list = class and S.chipAnchors[class]
        if not (tileAnchor and list and #list > 0) then return 0 end
        local tx, ty, tDrop = AnchorPlace(tileAnchor)
        local tileX = ns.TwistUnits(tx or 0)
        local tileY = ns.TwistUnits(ty or 0) - (tDrop or 0)
        local tileH = tileAnchor.h or S.TILE.H
        local tileW = math.max(tileAnchor.w or 148, 148)
        local tileBottom = tileY - tileH / 2
        local gap = S.MAIN_GAP or 10
        local reach = 0
        for i = 1, #list do
            local ch = list[i]
            local a = ch.anchor
            if a and not ch.failed and (a.enabled == nil or a.enabled() == true)
                and (not a.chipOwnerKey or a.chipOwnerKey == tileAnchor.key) then
                local sx, sy, sDrop = AnchorPlace(a)
                local chipX, chipY = ns.TwistUnits(sx or 0), ns.TwistUnits(sy or 0) - (sDrop or 0)
                local chipW = ch.w or a.w or 60
                local chipH = ch.h or a.h or S.TILE.TAG_H
                local chipTop, chipBot = chipY + chipH / 2, chipY - chipH / 2
                local nextBot = tileBottom - reach - gap - tileH
                local overlapX = math.abs(tileX - chipX) < (tileW + chipW) / 2 + 4
                if overlapX and chipBot < tileBottom and chipTop > nextBot - 4 then
                    local below = tileBottom - chipBot
                    if below > reach then reach = below end
                end
            end
        end
        return reach
    end

    -- Extra vertical drop for non-chip indicators still docked under a tile (e.g. Arms DUMP RAGE, Ele
    -- NO FIRE TOTEM / LOW MANA, Shadow LOW HP) so they step below any enabled independent chip anchor
    -- sitting directly underneath (iteratively across stacked rows), and snap flush back once moved away.
    function S.ChipClearDrop(tileAnchor, totalW, up, class)
        local drop = math.max(4, up or 0)
        local list = class and S.chipAnchors[class]
        if not (tileAnchor and totalW and totalW > 0 and list and #list > 0) then return drop end
        local tx, ty, tDrop = AnchorPlace(tileAnchor)
        local tileX = ns.TwistUnits(tx or 0)
        local tileY = ns.TwistUnits(ty or 0) - (tDrop or 0)
        local tileH = tileAnchor.h or S.TILE.H
        local tileBottom = tileY - tileH / 2
        local tagH = S.TILE.TAG_H
        for _ = 1, 6 do
            local rowTop = tileBottom - drop
            local rowBot = rowTop - tagH
            local bumped = false
            for i = 1, #list do
                local ch = list[i]
                local a = ch.anchor
                if a and not ch.failed and (a.enabled == nil or a.enabled() == true) then
                    local sx, sy, sDrop = AnchorPlace(a)
                    local chipX, chipY = ns.TwistUnits(sx or 0), ns.TwistUnits(sy or 0) - (sDrop or 0)
                    local chipW = ch.w or a.w or 60
                    local chipH = ch.h or a.h or tagH
                    local chipTop, chipBot = chipY + chipH / 2, chipY - chipH / 2
                    local overlapX = math.abs(tileX - chipX) < (totalW + chipW) / 2 + 4
                    local overlapY = rowTop + 4 > chipBot and rowBot - 4 < chipTop
                    if overlapX and overlapY then
                        local below = tileBottom - (chipBot - 4)
                        if below > drop then
                            drop = below
                            bumped = true
                        end
                    end
                end
            end
            if not bumped then break end
        end
        return drop
    end

    local function Coord(v) return type(v) == "number" and ("%.0f"):format(v) or "-" end
    local function Vis(f)
        if not f then return "-" end
        local okS, shown = pcall(f.IsShown, f)
        local okA, alpha = pcall(f.GetAlpha, f)
        if not (okS and Plain(shown)) then return "?" end
        if shown ~= true then return "F" end
        if okA and Plain(alpha) and type(alpha) == "number" then return alpha > 0 and "T" or "F" end
        return "T"
    end

    -- Whether a fight of this build has a chip with that word, with the player's settings or those the addon comes with; nil where
    -- none is called so.
    function S.HasChip(word)
        local has
        for _, ch in ipairs(S.chipAnchors[S.class] or {}) do
            for _, db in ipairs(ch.word == word and { ns.db, ns.DEFAULTS } or {}) do
                local ok, on = ns.Intro.Ask(db, ch.anchor.enabled)
                has = has or ok and on == true
            end
        end
        return has
    end
    function S.ChipAnchor(opts)
        local h = opts.h or S.TILE.TAG_H
        local a = S.Anchor(opts.key, opts.label, opts.x, opts.y, opts.w, h)
        a.module = opts.module
        a.enabled = function() return ns.ClassDisplaysEnabled() and (not opts.enabled or opts.enabled()) end
        a.chipClass = opts.class
        a.chipOwnerKey = opts.ownerKey
        a.tabSide = opts.tabSide or "below"
        local ch = {
            key = opts.key,
            word = opts.word,
            anchor = a,
            class = opts.class,
            w = opts.w,
            h = h,
            built = false,
            failed = false,
            pending = false,
            unlocked = false,
            why = "none",
            armWhy = "none",
        }
        if opts.class then
            local bucket = S.chipAnchors[opts.class]
            if not bucket then bucket = {}; S.chipAnchors[opts.class] = bucket end
            bucket[#bucket + 1] = ch
        end

        function ch.RefreshClip()
            if Locked() then return end
            if ch.win and type(ch.win.SetClipsChildren) == "function" then
                pcall(ch.win.SetClipsChildren, ch.win, false)
                pcall(ch.win.SetClipsChildren, ch.win, true)
            end
        end

        local function ResolveIDs()
            if type(opts.idsFn) == "function" then return opts.idsFn() end
            local ids = {}
            local ranks = opts.ranks
            if type(ranks) == "table" then
                for i = 1, #ranks do
                    for _, id in ipairs(S.RANKS[ranks[i]] or {}) do ids[id] = true end
                end
            elseif type(ranks) == "string" then
                for _, id in ipairs(S.RANKS[ranks] or {}) do ids[id] = true end
            end
            return ids
        end

        function ch.Ensure()
            if ch.built or ch.failed then return ch.frame end
            if opts.module and not S.Active(opts.module) then return nil end
            if Locked() then ch.pending = true; return nil end
            ch.pending = false
            local f = S.AnchorFrame(a)
            ch.frame = f
            local faceOpts = { h = h, tone = opts.tone, plaqueKind = opts.plaqueKind, fixedW = opts.fixedW }
            if not ch.sample then
                local sample, sw = S.NativeChip(f, opts.word, opts.decor, opts.w, faceOpts)
                sample:ClearAllPoints()
                sample:SetPoint("CENTER", f, "CENTER", 0, 0)
                sample:Show()
                S.Visible(sample, false)
                ch.sample = sample
                ch.w = sw
                a.w, a.h = sw, h
                f:SetSize(sw, h)
            end
            local util = _G.AnchorUtil
            local axis = util and util.FlowLayoutAxis and util.FlowLayoutAxis.Horizontal
            local flow = util and util.FlowDirection
            if not (axis and flow and flow.Right and flow.Down) then
                ch.failed, ch.why = true, "no flow layout"
                S.Visible(f, false)
                return f
            end
            local okA, whyA = S.EnsureAuraContainer()
            if not okA then
                ch.failed, ch.why = true, whyA
                S.Visible(f, false)
                return f
            end
            local ids = ResolveIDs()
            local half
            local ok, err = pcall(function()
                local win = CreateFrame("Frame", nil, f, "DisableUntrustedLayoutScriptsTemplate")
                half = win
                win:SetPoint("CENTER", f, "CENTER", 0, 0)
                win:SetClipsChildren(true)
                win:Show()
                win:SetAlpha(0)
                local tagParent = win
                local hpWrap
                if opts.hpWrap then
                    hpWrap = CreateFrame("Frame", nil, win, "DisableUntrustedLayoutScriptsTemplate")
                    hpWrap:SetAllPoints(win)
                    hpWrap:Show()
                    hpWrap:SetAlpha(1)
                    tagParent = hpWrap
                end
                local tag, w = S.NativeChip(tagParent, opts.word, opts.decor, opts.w, faceOpts)
                win:SetSize(w, h)
                f:SetSize(w, h)
                a.w, a.h = w, h
                if ch.sample then ch.sample:SetSize(w, h) end
                local c = CreateFrame("AuraContainer", nil, win, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
                if c:SetUnit(opts.unit or "target") == false then error("unit refused") end
                c:SetFlowLayoutAxis(axis)
                c:SetFlowLayoutAnchorPoint("TOPLEFT")
                c:SetFlowLayoutGrowthDirection(flow.Right, flow.Down)
                c:SetSize(1, h)
                c:SetPoint("TOPRIGHT", win, "TOPLEFT", 1, 0)
                local added = c:AddAuraGroup(opts.group, opts.filter or "HARMFUL|PLAYER", {
                    maxFrameCount = 1,
                    candidateFilters = { includeSpellIDs = ids },
                    layout = { elementWidth = w + 1, elementHeight = h, elementSpacing = -1 },
                    initializeFrame = function(b)
                        b:SetSize(w + 1, h)
                        b:SetAlpha(0)
                        b:EnableMouse(false)
                    end,
                })
                if added == false then error("group refused") end
                c:Show()
                tag:SetPoint("TOP", c, "TOPLEFT", w / 2, 0)
                ch.win, ch.container, ch.tag, ch.hpWrap, ch.w = win, c, tag, hpWrap, w
                ch.filtered = ids
            end)
            S.Visible(f, false)
            if not ok then
                local msg = tostring(err):match(":%s*([^:]+)$") or tostring(err)
                ch.failed, ch.why = true, msg:sub(1, 32)
                if half then half:Hide() end
                S.RetryAura(ch, function()
                    if ch.built or not ch.failed then return end
                    ch.failed = false
                    ch.Ensure()
                    if opts.onRetry then pcall(opts.onRetry) end
                end)
                return f
            end
            ch.built, ch.why = true, "built"
            ch.RefreshClip()
            if opts.class then S.SyncMains(opts.class) end
            return f
        end

        local isTargetChip = (opts.unit or "target") == "target"
        function ch.Apply(isWanted, liveReady)
            local want = isWanted == true
            if want and not (ch.built or ch.failed) then ch.Ensure() end
            local win = ch.win
            local winShown = win ~= nil and win:IsShown() == true
            local inCombat = S.inCombat == true
            local pvpPaused = isTargetChip
                and want and inCombat and liveReady == true
                and ns.db ~= nil and ns.db.pvpHideTargetChips == true
                and S.InPvP() == true
            ch.pvpPaused = pvpPaused
            local showLive = want and inCombat and winShown and liveReady == true and not pvpPaused
            local sample = ch.sample
            local f = ch.frame
            if inCombat and (not f or f:IsShown() == true) and (not win or winShown == want)
                and (not sample or sample:IsShown() == false) then
                -- Fast-path in combat: addon-owned frames only change alpha (zero Show/Hide/InCombatLockdown calls).
                local alpha = showLive and 1 or 0
                if f then
                    if rawget(f, "hcRoutineAlpha") then
                        f.hcRoutineAlpha = alpha
                        if not ns.ClassDisplaysOn() then alpha = 0 end
                    end
                    local cur = f:GetAlpha()
                    if not (Plain(cur) and cur == alpha) then f:SetAlpha(alpha) end
                end
                if win then
                    local wa = showLive and 1 or 0
                    if rawget(win, "hcRoutineAlpha") then
                        win.hcRoutineAlpha = wa
                        if not ns.ClassDisplaysOn() then wa = 0 end
                    end
                    local cur = win:GetAlpha()
                    if not (Plain(cur) and cur == wa) then win:SetAlpha(wa) end
                end
                if sample then
                    local cur = sample:GetAlpha()
                    if not (Plain(cur) and cur == 0) then sample:SetAlpha(0) end
                end
                return showLive, winShown, pvpPaused
            end
            local showUnlock = (not inCombat) and ch.unlocked == true and want and sample ~= nil
            if ch.frame then
                S.Visible(ch.frame, showLive or showUnlock)
            end
            if win then
                S.Visible(win, showLive)
            end
            if sample then
                S.Visible(sample, showUnlock)
            end
            -- A global pause only mutes a prepared native window. Retire
            -- individual choices out of combat when the module is active.
            local winNeed = win ~= nil and winShown ~= want and (want or ns.ClassDisplaysEnabled())
            local sampleNeed = sample ~= nil and (sample:IsShown() == true) ~= showUnlock
            if (winNeed or sampleNeed) and not Locked() then
                if winNeed then
                    win:SetShown(want)
                    if want then ch.RefreshClip() end
                end
                if sampleNeed then sample:SetShown(showUnlock) end
            end
            return showLive, winShown, pvpPaused
        end

        function ch.RefreshTarget()
            if ch.container and ch.container.UpdateAllAuras then
                local ok = pcall(ch.container.UpdateAllAuras, ch.container)
                return ok
            end
            return true
        end

        function ch.Refilter(ids)
            if not ch.container or Locked() then return false end
            ids = ids or ResolveIDs()
            local ok = pcall(ch.container.SetAuraGroupCandidateFilters, ch.container, opts.group, { includeSpellIDs = ids })
            if ok then ch.filtered = ids end
            return ok
        end

        function ch.Status()
            if ch.built then return "built" end
            if ch.failed then return "failed:" .. tostring(ch.why):sub(1, 16) end
            if ch.pending then return "pending" end
            return "none"
        end

        function ch.CheckLine(name, armWhy)
            local db = ns.db or {}
            local why = ch.pvpPaused and "pvp" or armWhy or ch.armWhy or "none"
            return ("%s=%s vis=%s pos=%s,%s w=%s why=%s"):format(
                name or opts.key, ch.Status(), Vis(ch.win),
                Coord(db[opts.key .. "X"]), Coord(db[opts.key .. "Y"]),
                Coord(ch.w), tostring(why))
        end

        function ch.PosTag(name)
            local db = ns.db or {}
            return ("%s:%s,%s"):format(name or opts.key, Coord(db[opts.key .. "X"]), Coord(db[opts.key .. "Y"]))
        end

        function ch.Reset()
            ch.built, ch.failed, ch.pending, ch.unlocked = false, false, false, false
            ch.why, ch.armWhy = "none", "none"
            ch.win, ch.container, ch.tag, ch.hpWrap, ch.sample, ch.filtered = nil, nil, nil, nil, nil, nil
            ch.frame = nil
            a.frame = nil
        end

        a.OnUnlock = function(on)
            ch.unlocked = on == true
            if opts.onUnlock then
                opts.onUnlock(on == true)
            elseif on or ch.frame then
                local want = opts.enabled == nil or opts.enabled() == true
                ch.Apply(want, false)
            end
        end
        a.OnMove = function()
            ch.RefreshClip()
            if opts.class then S.SyncMains(opts.class) end
            if opts.onMove then opts.onMove() end
        end

        return ch
    end
end

-- The talents and gear are read again whenever they change, with or without a feature.
S.Want({ PLAYER_EQUIPMENT_CHANGED = true, ACTIVE_COMBAT_CONFIG_CHANGED = true, ACTIVE_TALENT_GROUP_CHANGED = true,
    TRAIT_CONFIG_CREATED = true, TRAIT_CONFIG_LIST_UPDATED = true })

return S
