local _, ns = ...
if ns.legacyPresent then return end
local L = ns.L

ns.Specs.Text({
    CLASS_GUIDE_TITLE = { "Class Guide", "Klassenübersicht" },
    CLASS_GUIDE_SUBTITLE = {
        "What you'll see for each class in combat.",
        "Was du bei jeder Klasse im Kampf siehst.",
    },
    CLASS_GUIDE_SCENE_LATER = {
        "You'll see the preview after this fight.",
        "Die Vorschau siehst du nach diesem Kampf.",
    },
    CLASS_GUIDE_ACTIVE = { "Active", "Aktiv" },
    CLASS_GUIDE_PALADIN = {
        "Hammer of Wrath at low target health, Exorcism and Holy Wrath against undead and demons. NO BLESSING and "
            .. "NO AURA when one is missing.",
        "Hammer des Zorns bei wenig Zielleben, Exorzismus und Heiliger Zorn gegen Untote und Dämonen. NO BLESSING "
            .. "und NO AURA, wenn etwas fehlt.",
    },
    CLASS_GUIDE_SHAMAN_SHARED = {
        "Warnings for your shield, weapon imbue and Windfury Totem. The coverage shows which melees it reaches.",
        "Warnungen für Schild, Waffenverzauberung und Windfury Totem. Die Abdeckung zeigt, welche Nahkämpfer es "
            .. "erreicht.",
    },
    CLASS_GUIDE_WARRIOR_SHARED = {
        "NO BATTLE SHOUT in combat, OUT OF MELEE, and cards for extra attacks.",
        "NO BATTLE SHOUT im Kampf, AUSSER NAHKAMPF und Karten für Extra-Angriffe.",
    },
    CLASS_GUIDE_ROGUE_SHARED = {
        "Warnings for missing or nearly empty poisons in dungeons and raids. Cards for missed Kicks.",
        "Warnungen bei fehlenden oder fast leeren Giften in Dungeons und Raids. Karten für verfehlte Tritte.",
    },
    CLASS_GUIDE_HUNTER_SHARED = {
        "Warnings for the wrong aspect, missing or dying pets, PET TAUNT ON in dungeons and the wrong tracking.",
        "Warnungen bei falschem Aspekt, fehlendem oder sterbendem Begleiter, PET TAUNT ON in Dungeons und falschem "
            .. "Aufspüren.",
    },
    CLASS_GUIDE_MAGE_SHARED = {
        "NO ARMOR in combat, cards for missed Counterspells and Pre-Cast for pull timers.",
        "NO ARMOR im Kampf, Karten für verfehlte Gegenzauber und Pre-Cast für Pull-Timer.",
    },
    CLASS_GUIDE_WARLOCK_SHARED = {
        "NO ARMOR in combat, PET TAUNT ON in dungeons and raids, and Pre-Cast for pull timers.",
        "NO ARMOR im Kampf, PET TAUNT ON in Dungeons und Raids, dazu Pre-Cast für Pull-Timer.",
    },
    CLASS_GUIDE_PRIEST_SHARED = {
        "NO INNER FIRE in combat, and cards for missed Silences.",
        "NO INNER FIRE im Kampf und Karten, wenn Stille verfehlt.",
    },
    CLASS_GUIDE_RET = {
        "Cards for your seal hits. TWIST: switch. JUDGE: judge before you switch, struck out: wait. Holy Shock builds get FAVOR "
            .. "and CRIT instead.",
        "Karten für deine Siegel-Treffer. TWIST: wechseln. JUDGE: vor dem Wechsel richten, durchgestrichen: noch warten. Mit "
            .. "Holy Shock kommen stattdessen FAVOR und CRIT.",
    },
    CLASS_GUIDE_PROT = {
        "Holy Shield with its charges, your spell block above it, Holy Strike in gold when it's time, and TAUNT for "
            .. "Judgement.",
        "Heiliger Schild mit Ladungen, darüber dein Zauberblock, Holy Strike in Gold, wenn es Zeit ist, und TAUNT für "
            .. "Richturteil.",
    },
    CLASS_GUIDE_HEAL_PAL = {
        "LIGHT on Infusion of Light. VIGIL in gold: set up Light's Vigil, then SHOCK in its 30 seconds.",
        "LIGHT bei Lichtinfusion. VIGIL in Gold heißt: Wacht des Lichts wirken, dann SHOCK in ihren 30 Sekunden.",
    },
    CLASS_GUIDE_ENH = {
        "Your next button in the middle: STORM, SHOCK, NOVA or BOLT at 5 stacks. Maelstrom stacks on the left, "
            .. "your Flame Shock's time on the right. FREE on Clearcasting.",
        "In der Mitte dein nächster Knopf: STORM, SHOCK, NOVA oder BOLT bei 5 Stapeln. Links deine "
            .. "Mahlstrom-Stapel, rechts die Restzeit von Flammenschock. FREE bei Freizaubern.",
    },
    CLASS_GUIDE_ELE = {
        "MASTERY for your 15 seconds of Lightning Mastery, CHAIN for Chain Lightning, FREE on Clearcasting. Plus "
            .. "warnings for Flame Shock, Fire totem and mana.",
        "MASTERY für deine 15 Sekunden Blitzschlagbeherrschung, CHAIN für Kettenblitz, FREE bei Freizaubern. Dazu "
            .. "Warnungen für Flammenschock, Feuertotem und Mana.",
    },
    CLASS_GUIDE_HEAL_SHA = {
        "CH +50% while Chain Heal on your Riptide target heals more, and MANA TIDE when you're low on mana.",
        "CH +50%, solange Kettenheilung auf dein Springflut-Ziel stärker heilt, und MANA TIDE bei wenig Mana.",
    },
    CLASS_GUIDE_WARRIOR_TANKING = {
        "BLOCK when Shield Block is due, REVENGE when it lights up. Your next free taunt on the left, Challenging "
            .. "Shout on the right. Nameplates mark loose enemies.",
        "BLOCK, wenn Schildblock fällig ist, REVENGE, sobald Rache geht. Links dein nächster freier Spott, rechts "
            .. "Herausforderungsruf. Die Namensplaketten markieren lose Gegner.",
    },
    CLASS_GUIDE_ARMS = {
        "MORTAL, OP, EXECUTE or SPEAR: always the next hit, with x2 on giants and dragonkin. DUMP RAGE before a "
            .. "stance swap, NO REND without Rend.",
        "MORTAL, OP, EXECUTE oder SPEAR: immer der nächste Schlag, mit x2 bei Riesen und Drachkin. DUMP RAGE vor "
            .. "dem Haltungswechsel, NO REND ohne Verwunden.",
    },
    CLASS_GUIDE_FURY = {
        "BLOOD, WHIRL, OP, EXECUTE or SPEAR: always the next hit. Reckless Swings on the left, Flurry or Gore "
            .. "Drinker on the right.",
        "BLOOD, WHIRL, OP, EXECUTE oder SPEAR: immer der nächste Schlag. Links Reckless Swings, rechts "
            .. "Schlaghagel oder Gore Drinker.",
    },
    CLASS_GUIDE_DRUID_TANKING = {
        "TAUNT for Growl, Lacerate with stacks and time on the left, Challenging Roar on the right. Nameplates "
            .. "mark loose enemies.",
        "TAUNT für Knurren, links Aufschlitzen mit Stapeln und Restzeit, rechts Herausforderndes Gebrüll. Die "
            .. "Namensplaketten markieren lose Gegner.",
    },
    CLASS_GUIDE_FERAL = {
        "SHIFT when Shifting Power is worth it, SHRED on Clearcasting. RAKE and RIP when your bleeds are missing.",
        "SHIFT, wenn sich Shifting Power lohnt, SHRED bei Freizaubern. RAKE und RIP, wenn deine Blutungen fehlen.",
    },
    CLASS_GUIDE_BALANCE = {
        "WRATH until Eclipse is up, then STARFIRE with the charges left. FREE on Clearcasting, MF and IS for "
            .. "missing DoTs, NO MOONKIN without your form.",
        "WRATH, bis Finsternis da ist, dann STARFIRE mit den Ladungen, die noch übrig sind. FREE bei Freizaubern, "
            .. "MF und IS bei fehlenden DoTs, NO MOONKIN ohne deine Gestalt.",
    },
    CLASS_GUIDE_HEAL_DRU = {
        "FREE on Clearcasting and INNERVATE when you're low on mana. Hidden in Bear and Cat Form.",
        "FREE bei Freizaubern und INNERVATE bei wenig Mana. In Bären- und Katzengestalt ausgeblendet.",
    },
    CLASS_GUIDE_ROGUE_ASSA = {
        "SHANK when you have room for the Energy, VENOM with its seconds while it runs. Warnings for Slice and "
            .. "Dice, poison and Rupture.",
        "SHANK, wenn Platz für die Energie ist, VENOM mit seinen Sekunden, solange es läuft. Warnungen für "
            .. "Zerhäckseln, Gift und Blutung.",
    },
    CLASS_GUIDE_ROGUE_COMBAT = {
        "SHANK when you have room for the Energy, RUSH for Adrenaline Rush and RIPOSTE after a parry. NO SLICE "
            .. "without Slice and Dice.",
        "SHANK, wenn Platz für die Energie ist, RUSH für Adrenalinrausch und RIPOSTE nach dem Parieren. NO SLICE "
            .. "ohne Zerhäckseln.",
    },
    CLASS_GUIDE_ROGUE_SUB = {
        "SHANK when you have room for the Energy, MARK with the seconds to the burst, GARROTE after Ghostly "
            .. "Strike. Plus a card for the Death Mark burst.",
        "SHANK, wenn Platz für die Energie ist, MARK mit den Sekunden bis zum Platzen, GARROTE nach Geisterhafter "
            .. "Stoß. Dazu eine Karte für den Schaden von Death Mark.",
    },
    CLASS_GUIDE_HUNTER = {
        "WEAVE, HIT, STAY and BACK time your melee hits between Auto Shots, TRAP when no hit is ready. MARK and "
            .. "NO STING when something's missing.",
        "WEAVE, HIT, STAY und BACK für deine Nahkampfschläge zwischen den Auto Shots, TRAP, wenn gerade kein "
            .. "Schlag geht. MARK und NO STING, wenn etwas fehlt.",
    },
    CLASS_GUIDE_HUNTER_BM = {
        "HAWK when a hawk is missing or about to end, ARCANE when both are fresh, then AIMED. NO STING without "
            .. "Serpent Sting.",
        "HAWK, wenn ein Falke fehlt oder bald ausläuft, ARCANE bei zwei frischen, danach AIMED. NO STING ohne "
            .. "Schlangenbiss.",
    },
    CLASS_GUIDE_HUNTER_MM = {
        "ARCANE, AIMED or SNIPER: always the next shot. In the Sniper window you see its seconds and the shots "
            .. "left. NO STING without Serpent Sting.",
        "ARCANE, AIMED oder SNIPER: immer der nächste Schuss. Im Sniper-Fenster siehst du die Sekunden und die "
            .. "Schüsse, die noch bleiben. NO STING ohne Schlangenbiss.",
    },
    CLASS_GUIDE_MAGE_ARCANE = {
        "Arcane Blast stacks and their 18 seconds. WRATH when Arcane Wrath fits in, TOO LATE when it doesn't, then "
            .. "FIRE BLAST. CONSERVE on low mana.",
        "Arkanschlag-Stapel und ihre 18 Sekunden. WRATH, wenn Arkaner Zorn noch reinpasst, sonst TOO LATE, danach "
            .. "FIRE BLAST. CONSERVE bei wenig Mana.",
    },
    CLASS_GUIDE_MAGE_FIRE = {
        "FIRE BLAST, PYRO 1.5s at 3 Heating Up stacks and MISSILES on Missile Barrage. Heating Up on the left, "
            .. "the Scorch timer for your Fire Vulnerability on the right.",
        "FIRE BLAST, PYRO 1.5s bei 3 Stapeln Aufheizen und MISSILES bei Geschosssalve. Links deine Stapel, rechts "
            .. "der Versengen-Timer für deine Feuerverwundbarkeit.",
    },
    CLASS_GUIDE_MAGE_FROST = {
        "SHATTER, then LANCE for your last Fingers of Frost, CONE at 5 stacks of Winter's Chill, BARRIER when "
            .. "it's missing.",
        "SHATTER, dann LANCE für deine letzten Eisigen Finger, CONE bei 5 Stapeln Winterkälte, BARRIER, wenn sie "
            .. "fehlt.",
    },
    CLASS_GUIDE_WL_AFF = {
        "WRACK shows how long your channel still runs, BOLT comes on Nightfall. COR, BOA and SL for missing DoTs.",
        "WRACK zeigt, wie lange dein Kanal noch läuft, BOLT kommt bei Einbruch der Nacht. COR, BOA und SL bei "
            .. "fehlenden DoTs.",
    },
    CLASS_GUIDE_WL_DEMO = {
        "BRAND with the charges on your target, SOUL FIRE on Decimation. NO BRAND and NO PET when one is missing.",
        "BRAND mit den Ladungen am Ziel, SOUL FIRE bei Dezimierung. NO BRAND und NO PET, wenn etwas fehlt.",
    },
    CLASS_GUIDE_WL_DESTRO = {
        "CONFLAG for Conflagrate, BURN for Shadowburn. +SHADOW and +FIRE for Shadow and Flame, NO IMMOLATE "
            .. "without Immolate.",
        "CONFLAG für Feuersbrunst, BURN für Schattenbrand. +SHADOW und +FIRE für Schatten und Flamme, NO IMMOLATE "
            .. "ohne Feuerbrand.",
    },
    CLASS_GUIDE_PRIEST_SHADOW = {
        "HOLD FLAY until Mind Flay is done, then BLAST and DEATH. LOW HP when Shadow Word: Death would hurt too "
            .. "much.",
        "HOLD FLAY, bis Gedankenschinden durch ist, dann BLAST und DEATH. LOW HP, wenn Schattenwort: Tod zu weh tun "
            .. "würde.",
    },
    CLASS_GUIDE_HEAL_PRI = {
        "FOCUS when you're low on mana. PI +20% counts down Power Infusion on yourself.",
        "FOCUS bei wenig Mana. PI +20% zählt Seele der Macht auf dir selbst runter.",
    },

    -- The welcome's line for each of Intro.lua's 28 tiles, after "This is your tile." (INTRO_CUE_<specKey>).
    INTRO_CUE_ret = {
        "TWIST means: switch seals now.",
        "TWIST heißt: jetzt Siegel wechseln.",
    },
    INTRO_CUE_retShock = {
        "FAVOR means: Divine Favor and Holy Shock are ready.",
        "FAVOR heißt: Göttliche Gunst und Heiliger Schock sind bereit.",
    },
    INTRO_CUE_prot = {
        "Holy Shield is on top, below it you see when Judgement taunts.",
        "Oben läuft Heiliger Schild, unten siehst du, wann Richturteil spottet.",
    },
    INTRO_CUE_healPaladin = {
        "SHOCK means: Holy Shock is ready for Light's Vigil.",
        "SHOCK heißt: Heiliger Schock ist bereit für Wacht des Lichts.",
    },
    INTRO_CUE_enh = {
        "STORM means: Stormstrike is ready.",
        "STORM heißt: Sturmschlag ist bereit.",
    },
    INTRO_CUE_elemental = {
        "MASTERY counts down your Lightning Mastery.",
        "MASTERY zählt deine Blitzschlagbeherrschung herunter.",
    },
    INTRO_CUE_healShaman = {
        "CH +50% means: Chain Heal on your Riptide target heals for more.",
        "CH +50% heißt: Kettenheilung auf dein Springflut-Ziel heilt mehr.",
    },
    INTRO_CUE_warriorTanking = {
        "BLOCK in gold means: press Shield Block now.",
        "BLOCK in Gold heißt: jetzt Schildblock drücken.",
    },
    INTRO_CUE_arms = {
        "MORTAL means: Mortal Strike is ready.",
        "MORTAL heißt: Tödlicher Stoß ist bereit.",
    },
    INTRO_CUE_fury = {
        "In the middle stands your next hit, beside it Reckless Swings and Flurry.",
        "In der Mitte steht dein nächster Schlag, daneben Reckless Swings und Schlaghagel.",
    },
    INTRO_CUE_druidTanking = {
        "TAUNT means: Growl is ready.",
        "TAUNT heißt: Knurren ist bereit.",
    },
    INTRO_CUE_feral = {
        "SHIFT means: low Energy, enough Mana, use Shifting Power.",
        "SHIFT heißt: wenig Energie, genug Mana, also Shifting Power.",
    },
    INTRO_CUE_balance = {
        "STARFIRE means: Eclipse is running, cast Starfire.",
        "STARFIRE heißt: Finsternis läuft, also Sternenfeuer.",
    },
    INTRO_CUE_healDruid = {
        "FREE means: your next heal costs nothing.",
        "FREE heißt: Deine nächste Heilung kostet nichts.",
    },
    INTRO_CUE_rogueAssa = {
        "VENOM shows how long your Venom lasts.",
        "VENOM zeigt, wie lange dein Venom noch läuft.",
    },
    INTRO_CUE_rogueCombat = {
        "RUSH counts down Adrenaline Rush.",
        "RUSH zählt deinen Adrenalinrausch herunter.",
    },
    INTRO_CUE_rogueSub = {
        "MARK counts down until the mark bursts.",
        "MARK zählt herunter, bis das Mal platzt.",
    },
    INTRO_CUE_hunter = {
        "WEAVE means: time for a melee hit between two Auto Shots.",
        "WEAVE heißt: Zeit für einen Nahkampfschlag zwischen zwei Auto Shots.",
    },
    INTRO_CUE_hunterBM = {
        "HAWK means: your next hawk is ready.",
        "HAWK heißt: Dein nächster Falke ist bereit.",
    },
    INTRO_CUE_hunterMM = {
        "It names your next shot and counts the Sniper shots you have left.",
        "Sie nennt deinen nächsten Schuss und zählt, wie viele Sniper-Schüsse dir bleiben.",
    },
    INTRO_CUE_mageArcane = {
        "WRATH means: there's still time for Arcane Wrath.",
        "WRATH heißt: Für Arkanen Zorn reicht die Zeit noch.",
    },
    INTRO_CUE_mageFire = {
        "FIRE BLAST means: press Fire Blast, your Heating Up stacks are on the left.",
        "FIRE BLAST heißt: Feuerschlag drücken, links stehen deine Stapel Aufheizen.",
    },
    INTRO_CUE_mageFrost = {
        "SHATTER means: Frostbolt into your Fingers of Frost, then LANCE.",
        "SHATTER heißt: Frostblitz auf deine Eisigen Finger, danach LANCE.",
    },
    INTRO_CUE_wlAff = {
        "WRACK shows how long to keep channeling.",
        "WRACK zeigt, wie lange du noch kanalisierst.",
    },
    INTRO_CUE_wlDemo = {
        "BRAND shows the Demonic Brand charges left on your target.",
        "BRAND zeigt, wie viele Ladungen Demonic Brand am Ziel noch hat.",
    },
    INTRO_CUE_wlDestro = {
        "CONFLAG means: Conflagrate is ready.",
        "CONFLAG heißt: Feuersbrunst ist bereit.",
    },
    INTRO_CUE_priestShadow = {
        "HOLD FLAY means: keep channeling Mind Flay.",
        "HOLD FLAY heißt: Gedankenschinden weiterlaufen lassen.",
    },
    INTRO_CUE_healPriest = {
        "FOCUS means: mana is low and Inner Focus is ready.",
        "FOCUS heißt: wenig Mana, und Innerer Fokus ist bereit.",
    },
})

-- ---------------------------------------------------------------------------------------------
-- Scenes: beside each spec's words, what a fight shows of it, built from the very pieces the
-- game draws (Options.lua, BuildClassGuide): the spec page's own sample tile (S.Page sample, the same as its page's
-- preview), its cards through Display.lua's own card (ns.NewMessage, ns.FillMessage "spec"/"seal"/"windfury", still),
-- and its warnings through Specs.lua's own plate (S.SampleHint). Fixed sample values only; no module is asked whether
-- it is active, none is switched on, nothing registers: a priest may look at a warrior's tank tile.
--   tile   a function(parent) returning the sample frame, nil where there is none
--   cards  { "seal" | "windfury" | { title, sub, text, color ("class" for the class's own), icon (spell ID) } }
--   below  { { word, width } }: the chips and tags the game draws under the tile from its own containers
--   hints  { { word, sub, gold } }
-- The cards' words as the modules write them now (the head what was pressed, the line what
-- happened: TAUNT / Missed, MOCKING BLOW / Resisted, GROWL / Resisted, EXTRA ATTACK), their one ember (UI.COLOR.cardEmber)
-- and the hunter's scene as a fight lays it out: MARK and NO STING under the tile, PET OUT in the column.
-- ---------------------------------------------------------------------------------------------
local function BuildClasses()
    local function PageSample(key)
        return function(parent)
            local S = ns.Specs
            for _, page in ipairs(S and S.pages or {}) do
                if page.key == key and page.sample then return page.sample(parent) end
            end
        end
    end
    local function TankSample(class)
        return function(parent)
            local tanks = ns.Tanks
            if tanks and tanks.SampleFull then return tanks.SampleFull(parent, class) end
        end
    end
    local UIK = ns.UI or {}
    local EMBER = UIK.COLOR and UIK.COLOR.cardEmber or { 1.000, 0.420, 0.478 }
    local GREEN = UIK.SIGNAL and UIK.SIGNAL.run.line or { 0.227, 0.816, 0.471 }
    -- MARK and PET OUT have their own places in the guide.
    local function HunterTile(parent)
        return ns.Hunter and ns.Hunter.Sample and ns.Hunter.Sample(parent, true)
    end
    local SCENES = {
    ret = { tile = function(parent) return ns.Twist and ns.Twist.Sample and ns.Twist.Sample(parent, "ready") end,
        cards = { "seal" } },
    prot = { tile = function(parent)
            if ns.Prot and ns.Prot.GuideSample then return ns.Prot.GuideSample(parent) end
            return PageSample("prot")(parent)
        end,
        cards = { { title = "Taunt", text = L.MISS_MISSED or "Missed", color = EMBER, icon = 20271 } },
        hints = { { "NO RIGHTEOUS FURY", nil, false, 25780 } } },
    healPaladin = { tile = PageSample("healPaladin") },
    enh = { tile = function(parent) return ns.Enhancement and ns.Enhancement.Sample and ns.Enhancement.Sample(parent) end,
        cards = { "windfury", { title = "Maelstrom", sub = "BOLT", text = "412", color = { 0.00, 0.56, 1.00 }, icon = 403 } },
        below = { { "NO FLAME", 64, 8050 } }, hints = { { L.NO_WF_TOTEM, nil, false, 8512 } } },
    elemental = { tile = PageSample("elemental"), below = { { "NO FLAME", 64, 8050 }, { "LOW MANA", 68, 403 } } },
    healShaman = { tile = PageSample("healShaman") },
    warriorTank = { tile = TankSample("WARRIOR"),
        cards = { { title = "MOCKING BLOW", text = L.MISS_RESISTED or "Resisted", color = EMBER, icon = 694 } } },
    arms = { tile = PageSample("arms"), below = { { "NO REND", 68, 772 } } },
    fury = { tile = PageSample("fury") },
    bear = { tile = TankSample("DRUID"),
        cards = { { title = "GROWL", text = L.MISS_RESISTED or "Resisted", color = EMBER, icon = 6795 } } },
    feral = { tile = PageSample("feral"), below = { { "RAKE", 36, 1822 }, { "RIP", 36, 1079 } } },
    balance = { tile = PageSample("balance"), below = { { "MF", 36, 8921 }, { "IS", 36, 5570 } },
        hints = { { "NO MOONKIN", nil, false, 24858 } } },
    healDruid = { tile = PageSample("healDruid") },
    rogueAssa = { tile = PageSample("rogueAssa"), below = { { "NO SLICE", 64, 5171 }, { "NO POISON", 70, 2818 } } },
    rogueCombat = { tile = PageSample("rogueCombat"), below = { { "NO SLICE", 64, 5171 } },
        cards = { { title = L.CARD_EXTRA or "Extra Attack", text = "312", color = "class", icon = 13960 } } },
    rogueSub = { tile = PageSample("rogueSub"), below = { { "NO SLICE", 64, 5171 }, { "NO HEMO", 62, 16511 } },
        cards = { { title = "Death Mark", text = "412", color = "class", icon = 1316709 } } },
    hunter = { tile = HunterTile, below = { { "MARK", 33, 1130 }, { "NO STING", 78, 1978 } },
        -- A trip without damage lines, as Hunter.lua draws it: AUTO under the word, the delay as the main text.
        cards = { { title = "Weave", sub = "AUTO", text = "+0.3 s", color = GREEN, icon = 2973 } },
        hints = { { "PET OUT", nil, false, 883 } } },
    hunterBM = { tile = PageSample("hunterBM"), below = { { "NO STING", 78, 1978 } } },
    hunterMM = { tile = PageSample("hunterMM"), below = { { "NO STING", 78, 1978 } } },
    mageArcane = { tile = PageSample("mageArcane") },
    mageFire = { tile = PageSample("mageFire"), below = { { "NO SCORCH", 78, 2948 } } },
    mageFrost = { tile = PageSample("mageFrost") },
    wlAff = { tile = PageSample("wlAff"), below = { { "COR", 36, 172 }, { "BOA", 36, 980 }, { "SL", 36, 18265 } } },
    -- The sample's brand carries its charges: no NO BRAND beside it (both at once cannot be).
    wlDemo = { tile = PageSample("wlDemo") },
    wlDestro = { tile = PageSample("wlDestro"), below = { { "NO IMMOLATE", 78, 348 } } },
    priestShadow = { tile = PageSample("priestShadow"), below = { { "NO PAIN", 68, 589 }, { "NO PLAGUE", 68, 2944 } },
        hints = { { "NO SHADOWFORM", nil, false, 15473 } } },
    healPriest = { tile = PageSample("healPriest") },
}

    local SI = ns.UI and ns.UI.SPEC_ICON or {}
    return {
        { group = "paladin", shared = L.CLASS_GUIDE_PALADIN, specs = {
            { key = "ret", scene = SCENES.ret, name = L.PAGE_RET, icon = SI.ret, text = L.CLASS_GUIDE_RET },
            { key = "prot", scene = SCENES.prot, name = L.PAGE_PROT, icon = SI.prot, text = L.CLASS_GUIDE_PROT },
            { key = "healPaladin", scene = SCENES.healPaladin, name = L.HEAL_PAL_PAGE, icon = SI.healPaladin, text = L.CLASS_GUIDE_HEAL_PAL },
        } },
        { group = "shaman", shared = L.CLASS_GUIDE_SHAMAN_SHARED, specs = {
            { key = "enh", scene = SCENES.enh, name = L.PAGE_ENH, icon = SI.enh, text = L.CLASS_GUIDE_ENH },
            { key = "elemental", scene = SCENES.elemental, name = L.ELE_PAGE, icon = SI.elemental, text = L.CLASS_GUIDE_ELE },
            { key = "healShaman", scene = SCENES.healShaman, name = L.HEAL_SHA_PAGE, icon = SI.healShaman, text = L.CLASS_GUIDE_HEAL_SHA },
        } },
        { group = "warrior", shared = L.CLASS_GUIDE_WARRIOR_SHARED, specs = {
            { key = "warriorTank", scene = SCENES.warriorTank, name = L.PAGE_WARRIOR_TANKING, icon = SI.warriorTank, text = L.CLASS_GUIDE_WARRIOR_TANKING },
            { key = "arms", scene = SCENES.arms, name = L.ARMS_PAGE, icon = SI.arms, text = L.CLASS_GUIDE_ARMS },
            { key = "fury", scene = SCENES.fury, name = L.FURY_PAGE, icon = SI.fury, text = L.CLASS_GUIDE_FURY },
        } },
        { group = "druid", specs = {
            { key = "bear", scene = SCENES.bear, name = L.PAGE_DRUID_TANKING, icon = SI.bear, text = L.CLASS_GUIDE_DRUID_TANKING },
            { key = "feral", scene = SCENES.feral, name = L.FERAL_PAGE, icon = SI.feral, text = L.CLASS_GUIDE_FERAL },
            { key = "balance", scene = SCENES.balance, name = L.BAL_PAGE, icon = SI.balance, text = L.CLASS_GUIDE_BALANCE },
            { key = "healDruid", scene = SCENES.healDruid, name = L.HEAL_DRU_PAGE, icon = SI.healDruid, text = L.CLASS_GUIDE_HEAL_DRU },
        } },
        { group = "rogue", shared = L.CLASS_GUIDE_ROGUE_SHARED, specs = {
            { key = "rogueAssa", scene = SCENES.rogueAssa, name = L.ROGUE_PAGE_ASSA, icon = SI.rogueAssa, text = L.CLASS_GUIDE_ROGUE_ASSA },
            { key = "rogueCombat", scene = SCENES.rogueCombat, name = L.ROGUE_PAGE_COMBAT, icon = SI.rogueCombat, text = L.CLASS_GUIDE_ROGUE_COMBAT },
            { key = "rogueSub", scene = SCENES.rogueSub, name = L.ROGUE_PAGE_SUB, icon = SI.rogueSub, text = L.CLASS_GUIDE_ROGUE_SUB },
        } },
        { group = "hunter", shared = L.CLASS_GUIDE_HUNTER_SHARED, specs = {
            { key = "hunter", scene = SCENES.hunter, name = L.HUNTER_PAGE, icon = SI.hunter, text = L.CLASS_GUIDE_HUNTER },
            { key = "hunterBM", scene = SCENES.hunterBM, name = L.HUNTER_PAGE_BM, icon = SI.hunterBM, text = L.CLASS_GUIDE_HUNTER_BM },
            { key = "hunterMM", scene = SCENES.hunterMM, name = L.HUNTER_PAGE_MM, icon = SI.hunterMM, text = L.CLASS_GUIDE_HUNTER_MM },
        } },
        { group = "mage", shared = L.CLASS_GUIDE_MAGE_SHARED, specs = {
            { key = "mageArcane", scene = SCENES.mageArcane, name = L.MAGE_PAGE_ARCANE, icon = SI.mageArcane, text = L.CLASS_GUIDE_MAGE_ARCANE },
            { key = "mageFire", scene = SCENES.mageFire, name = L.MAGE_PAGE_FIRE, icon = SI.mageFire, text = L.CLASS_GUIDE_MAGE_FIRE },
            { key = "mageFrost", scene = SCENES.mageFrost, name = L.MAGE_PAGE_FROST, icon = SI.mageFrost, text = L.CLASS_GUIDE_MAGE_FROST },
        } },
        { group = "warlock", shared = L.CLASS_GUIDE_WARLOCK_SHARED, specs = {
            { key = "wlAff", scene = SCENES.wlAff, name = L.WL_PAGE_AFF, icon = SI.wlAff, text = L.CLASS_GUIDE_WL_AFF },
            { key = "wlDemo", scene = SCENES.wlDemo, name = L.WL_PAGE_DEMO, icon = SI.wlDemo, text = L.CLASS_GUIDE_WL_DEMO },
            { key = "wlDestro", scene = SCENES.wlDestro, name = L.WL_PAGE_DESTRO, icon = SI.wlDestro, text = L.CLASS_GUIDE_WL_DESTRO },
        } },
        { group = "priest", shared = L.CLASS_GUIDE_PRIEST_SHARED, specs = {
            { key = "priestShadow", scene = SCENES.priestShadow, name = L.PRIEST_PAGE, icon = SI.priestShadow, text = L.CLASS_GUIDE_PRIEST_SHADOW },
            { key = "healPriest", scene = SCENES.healPriest, name = L.HEAL_PRI_PAGE, icon = SI.healPriest, text = L.CLASS_GUIDE_HEAL_PRI },
        } },
    }
end

ns.ClassGuide = setmetatable({
    title = L.CLASS_GUIDE_TITLE,
    sceneLater = L.CLASS_GUIDE_SCENE_LATER,
    subtitle = L.CLASS_GUIDE_SUBTITLE,
    totalSpecs = 27,
}, {
    __index = function(t, k)
        if k == "classes" then
            local c = BuildClasses()
            rawset(t, "classes", c)
            return c
        end
    end,
})
