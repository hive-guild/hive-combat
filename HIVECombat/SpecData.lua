-- SpecData.lua: static spell rank lists, talent descriptors, class maps, swing-restart sets and spec definitions.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns._specs
if not S then return end
local Plain = ns.Plain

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


-- Maps each main tile anchor key to its Options page key.
S.TILE_PAGE = { armsTile = "arms", furyTile = "fury", warriorTankTile = "warriorTanking", feralTile = "feral",
    bearTankTile = "druidTanking", balanceTile = "balance", healDruidTile = "healDruid", ["@twist"] = "seals", retShockTile = "seals",
    protShield = "prot", protTaunt = "prot", healPaladinTile = "healPaladin",
    enhTile = "reminders", eleTile = "elemental", healShamanTile = "healShaman", priestShadowTile = "priestShadow", healPriestTile = "healPriest",
    rogueAssaTile = "rogueAssa", rogueCombatTile = "rogueCombat", rogueSubTile = "rogueSub", hunterWeave = "hunter", hunterHawk = "hunterBM",
    hunterSniper = "hunterMM", mageArcane = "mageArcane", mageFire = "mageFire", mageFrost = "mageFrost", wlAffTile = "wlAff",
    wlDemoTile = "wlDemo", wlDestroTile = "wlDestro" }

-- The probes' names, for /hc check.
S.PROBES = {
    "BLOCK flags", "aura bars", "threat state", "enemy auras", "extra-attack colour", "Judgement miss colour",
    "power curve", "stance/form", "Death Mark lines", "Hunter's Mark aura", "pet in combat", "tracking/creature",
    "own kill colour", "weave timing",
}
