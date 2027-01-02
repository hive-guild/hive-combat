local _, ns = ...
if ns.legacyPresent or not ns.Specs then return end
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
    CLASS_GUIDE_ALL = { "All classes", "Alle Klassen" },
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
        "NO BATTLE SHOUT im Kampf, OUT OF MELEE und Karten für Extra-Angriffe.",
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
        "Cards for your seal hits. TWIST: switch. JUDGE: judge before you switch, crossed out: wait. Holy Shock builds get FAVOR "
            .. "and CRIT instead.",
        "Karten für deine Siegel-Treffer. TWIST: wechseln. JUDGE: vor dem Wechsel richten, durchgestrichen: noch warten. Mit "
            .. "Holy Shock kommen stattdessen FAVOR und CRIT.",
    },
    CLASS_GUIDE_PROT = {
        "SHIELD x2 leaves time for two Holy Strikes. Look for STRIKE in gold and the blue spell block timer on "
            .. "Holy Strike.",
        "Bei SHIELD x2 ist Zeit für zwei Holy Strikes. STRIKE wird gold, sobald einer passt. Die blaue Linie "
            .. "auf Holy Strike zeigt deinen Zauberblock.",
    },
    CLASS_GUIDE_HEAL_PAL = {
        "Use Light's Vigil on VIGIL, then Holy Shock on SHOCK. LIGHT shows your Infusion of Light, with its "
            .. "time beside the next spell if both are up.",
        "Bei VIGIL kommt Wacht des Lichts, dann SHOCK für Heiligen Schock. Läuft Lichtinfusion noch, siehst du "
            .. "die Restzeit daneben.",
    },
    CLASS_GUIDE_ENH = {
        "Look for BOLT at 5 Maelstrom stacks and FREE on Clearcasting. Your stacks and your Flame Shock timer sit "
            .. "beside it.",
        "Bei 5 Mahlstrom-Stacks siehst du BOLT, bei Freizaubern FREE. Daneben stehen deine Stacks und die Restzeit "
            .. "von Flammenschock.",
    },
    CLASS_GUIDE_ELE = {
        "MASTERY for your 15 seconds of Lightning Mastery, CHAIN for Chain Lightning, FREE on Clearcasting. Plus "
            .. "warnings for Flame Shock, Fire totem and mana.",
        "MASTERY für deine 15 Sekunden Blitzschlagbeherrschung, CHAIN für Kettenblitz, FREE bei Freizaubern. Dazu "
            .. "Warnungen für Flammenschock, Feuertotem und Mana.",
    },
    CLASS_GUIDE_HEAL_SHA = {
        "CH +50% means Chain Heal can still land in time on your Riptide target. MANA TIDE takes the middle at "
            .. "low mana.",
        "Bei CH +50% reicht die Zeit für Kettenheilung auf dein Springflut-Ziel. Bei wenig Mana rückt MANA TIDE "
            .. "in die Mitte.",
    },
    CLASS_GUIDE_WARRIOR_TANKING = {
        "BLOCK when Shield Block is due. During REVENGE you can still see the blocks left, unless you need that "
            .. "spot for a taunt.",
        "BLOCK, wenn Schildblock fällig ist. Bei REVENGE siehst du daneben die übrigen Ladungen. Bricht dein Ziel "
            .. "aus, hat dort der Spott Vorrang.",
    },
    CLASS_GUIDE_ARMS = {
        "OP is Overpower. Your Reckless Swings charges and Rend sit beside it. Rend turns amber at 1.5 s, NO REND means "
            .. "it's missing.",
        "OP ist Überwältigen. Daneben stehen die Ladungen von Reckless Swings und dein Verwunden, das bei 1,5 s orange "
            .. "wird. Fehlt die Blutung, siehst du NO REND.",
    },
    CLASS_GUIDE_FURY = {
        "For OP, the tile checks your Rage and when you can change stance. Beside it: Reckless Swings and Flurry or "
            .. "Gore Drinker.",
        "Für OP prüft die Kachel deine Wut und die Zeit bis zum Haltungswechsel. Daneben stehen Reckless Swings und "
            .. "Schlaghagel oder Gore Drinker.",
    },
    CLASS_GUIDE_DRUID_TANKING = {
        "TAUNT for Growl. Beside it: Lacerate with stacks and time, and Challenging Roar. Nameplates mark loose enemies.",
        "TAUNT für Knurren. Daneben stehen Aufschlitzen mit Stacks und Restzeit und Herausforderndes Gebrüll. Die "
            .. "Namensplaketten markieren lose Gegner.",
    },
    CLASS_GUIDE_FERAL = {
        "SHIFT when you can trade mana for Energy. If Clearcasting is up, its timer stays beside SHIFT until "
            .. "you can use SHRED.",
        "Bei SHIFT kannst du Mana gegen Energie tauschen. Läuft Freizaubern, bleibt die Restzeit neben SHIFT "
            .. "sichtbar, bis SHRED dran ist.",
    },
    CLASS_GUIDE_BALANCE = {
        "WRATH until Eclipse is up, then STARFIRE with the charges left. FREE on Clearcasting, MF and IS for "
            .. "missing DoTs, NO MOONKIN without your form.",
        "WRATH, bis Finsternis da ist, dann STARFIRE mit den Ladungen, die noch übrig sind. FREE bei Freizaubern, "
            .. "MF und IS bei fehlenden DoTs, NO MOONKIN ohne deine Gestalt.",
    },
    CLASS_GUIDE_HEAL_DRU = {
        "FREE on Clearcasting. If INNERVATE comes up at low mana, your free heal's timer moves to the side.",
        "FREE bei Freizaubern. Wird das Mana knapp und Anregen ist bereit, siehst du INNERVATE mit der Restzeit "
            .. "von Freizaubern daneben.",
    },
    CLASS_GUIDE_ROGUE_ASSA = {
        "SHANK turns gold when you have room for the Energy. Keep an eye on Venom beside it and NO POISON "
            .. "before Mutilate.",
        "SHANK wird gold, wenn du Platz für die Energie hast. Daneben läuft Venom. Achte vor Verstümmeln auf NO "
            .. "POISON.",
    },
    CLASS_GUIDE_ROGUE_COMBAT = {
        "SHANK before RUSH when both are ready. Adrenaline Rush and Blade Flurry count down beside it. RIPOSTE "
            .. "after a parry.",
        "Sind beide bereit, kommt SHANK vor RUSH. Daneben laufen Adrenalinrausch und Klingenwirbel. Nach einer Parade "
            .. "erscheint RIPOSTE.",
    },
    CLASS_GUIDE_ROGUE_SUB = {
        "Death Mark counts down beside SHANK. After Ghostly Strike, look for GARROTE while you can use it out "
            .. "of stealth.",
        "Neben SHANK siehst du die Zeit, bis Death Mark platzt. GARROTE zeigt, wann Erdrosseln nach "
            .. "„Geisterhafter Stoß“ ohne Verstohlenheit geht.",
    },
    CLASS_GUIDE_HUNTER = {
        "Auto Shot, Raptor Strike and your trap in one tile. WEAVE to go in, BACK to get out. At range you see your next "
            .. "shot and the Auto Shot timer.",
        "Auto Shot, Raptorstoß und Falle in einer Kachel. Bei WEAVE rein, bei BACK wieder raus. Im Fernkampf siehst du den "
            .. "nächsten Schuss und den Auto-Shot-Timer.",
    },
    CLASS_GUIDE_HUNTER_BM = {
        "HAWK if a hawk is missing or the older one is about to leave. Its timer stays beside ARCANE or AIMED.",
        "HAWK, wenn ein Falke fehlt oder der ältere bald verschwindet. Seine Restzeit siehst du auch neben "
            .. "ARCANE und AIMED.",
    },
    CLASS_GUIDE_HUNTER_MM = {
        "After SNIPER, look for the time and shots left at extra range beside ARCANE or AIMED.",
        "Nach SNIPER siehst du neben ARCANE oder AIMED, wie lange die höhere Reichweite gilt und für wie viele "
            .. "Schüsse sie noch reicht.",
    },
    CLASS_GUIDE_MAGE_ARCANE = {
        "WRATH or TOO LATE depends on the time left on your cast and Arcane Wrath's cast time. HOLD during "
            .. "Arcane Missiles. With Heating Up, look for PYRO at three stacks.",
        "Für WRATH oder TOO LATE zählt auch, wie lange du noch am aktuellen Zauber wirkst. Während Arkane "
            .. "Geschosse laufen, steht dort HOLD. Bei drei Stacks Aufheizen erscheint PYRO.",
    },
    CLASS_GUIDE_MAGE_FIRE = {
        "FIRE BLAST, PYRO 1.5s at 3 Heating Up stacks and MISSILES on Missile Barrage. Beside it: your stacks and the "
            .. "Scorch timer for your Fire Vulnerability.",
        "FIRE BLAST, PYRO 1.5s bei 3 Stacks Aufheizen und MISSILES bei Geschosssalve. Daneben stehen deine Stacks und "
            .. "der Versengen-Timer für deine Feuerverwundbarkeit.",
    },
    CLASS_GUIDE_MAGE_FROST = {
        "SHATTER, then LANCE for your last Fingers of Frost, CONE at 5 stacks of Winter's Chill, BARRIER when "
            .. "it's missing.",
        "SHATTER, dann LANCE für deine letzten Eisigen Finger, CONE bei 5 Stacks Winterkälte, BARRIER, wenn sie "
            .. "fehlt.",
    },
    CLASS_GUIDE_WL_AFF = {
        "WRACK counts down your channel. If Nightfall procs, it waits beside WRACK until you can cast your "
            .. "instant BOLT.",
        "WRACK zählt deinen Kanal herunter. Löst Einbruch der Nacht aus, siehst du es daneben, bis du mit BOLT "
            .. "sofort Schattenblitz wirken kannst.",
    },
    CLASS_GUIDE_WL_DEMO = {
        "BRAND shows charges on your target. Watch for the last 2.5 seconds in amber to refresh with Searing "
            .. "Pain. SOUL FIRE on Decimation.",
        "BRAND zeigt die Ladungen am Ziel. Orange gibt dir 2,5 s fürs Erneuern mit Sengender Schmerz. SOUL FIRE bei "
            .. "Dezimierung.",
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
        "FOCUS when mana is low and Inner Focus is ready. If Power Infusion is on you, its timer stays beside "
            .. "FOCUS.",
        "FOCUS bei wenig Mana, wenn Innerer Fokus bereit ist. Läuft Seele der Macht auf dir, bleibt die "
            .. "Restzeit daneben sichtbar.",
    },

    -- The welcome's line for each of Intro.lua's 28 tiles, after "This is your tile." (INTRO_CUE_<specKey>). A side is named
    -- only where a row has it there as well.
    INTRO_CUE_ret = {
        "Switch seals when TWIST turns gold.",
        "Sobald TWIST gold wird, wechselst du das Siegel.",
    },
    INTRO_CUE_retShock = {
        "FAVOR lights up when Divine Favor and Holy Shock are both ready.",
        "Bei FAVOR sind Göttliche Gunst und Heiliger Schock bereit.",
    },
    INTRO_CUE_prot = {
        "SHIELD shows how long Holy Shield lasts and how many blocks are left.",
        "SHIELD zeigt die Restzeit und die übrigen Blockladungen.",
    },
    INTRO_CUE_healPaladin = {
        "Use Holy Shock while Light's Vigil is up.",
        "Wirke Heiligen Schock, solange Wacht des Lichts läuft.",
    },
    INTRO_CUE_enh = {
        "STORM lights up for Stormstrike, with your Maelstrom stacks beside it.",
        "Bei STORM ist Sturmschlag bereit, daneben siehst du deine Mahlstrom-Stacks.",
    },
    INTRO_CUE_elemental = {
        "MASTERY counts down your Lightning Mastery.",
        "MASTERY zählt deine Blitzschlagbeherrschung herunter.",
    },
    INTRO_CUE_healShaman = {
        "MANA TIDE is ready, with your Riptide timer beside it.",
        "MANA TIDE ist bereit, daneben siehst du die Restzeit von Springflut.",
    },
    INTRO_CUE_warriorTanking = {
        "REVENGE is ready, with your Shield Block charges beside it.",
        "REVENGE ist bereit, daneben siehst du die Schildblock-Ladungen.",
    },
    INTRO_CUE_arms = {
        "Use Mortal Strike when MORTAL turns gold.",
        "Bei MORTAL ist Tödlicher Stoß bereit.",
    },
    INTRO_CUE_fury = {
        "Your next hit sits between Reckless Swings and Flurry.",
        "Dein nächster Schlag steht zwischen Reckless Swings und Schlaghagel.",
    },
    INTRO_CUE_druidTanking = {
        "TAUNT shows when you can use Growl.",
        "TAUNT zeigt dir, wann Knurren bereit ist.",
    },
    INTRO_CUE_feral = {
        "At low Energy, SHIFT checks if you have the mana for Shifting Power.",
        "Bei wenig Energie prüft SHIFT, ob dein Mana für Shifting Power reicht.",
    },
    INTRO_CUE_balance = {
        "STARFIRE shows how many Eclipse charges you have left.",
        "Bei STARFIRE siehst du die übrigen Ladungen von Finsternis.",
    },
    INTRO_CUE_healDruid = {
        "Innervate is ready and Clearcasting is still up beside it.",
        "Anregen ist bereit, daneben siehst du die Restzeit von Freizaubern.",
    },
    INTRO_CUE_rogueAssa = {
        "The timer beside SHANK shows how long your Venom lasts.",
        "Neben SHANK siehst du, wie lange Venom noch läuft.",
    },
    INTRO_CUE_rogueCombat = {
        "SHANK is ready while Adrenaline Rush and Blade Flurry are up.",
        "SHANK ist bereit, Adrenalinrausch und Klingenwirbel laufen noch.",
    },
    INTRO_CUE_rogueSub = {
        "The timer beside SHANK counts down until Death Mark bursts.",
        "Neben SHANK siehst du, wann Death Mark platzt.",
    },
    INTRO_CUE_hunter = {
        "WEAVE lights up when a melee hit fits between Auto Shots.",
        "Bei WEAVE passt ein Nahkampfschlag zwischen zwei Auto Shots.",
    },
    INTRO_CUE_hunterRanged = {
        "The timer beside ARCANE or AIMED counts down to your next Auto Shot.",
        "Neben ARCANE oder AIMED siehst du, wie lange es bis zum nächsten Auto Shot dauert.",
    },
    INTRO_CUE_hunterBM = {
        "HAWK reminds you to summon another hawk.",
        "HAWK erinnert dich daran, den nächsten Falken zu rufen.",
    },
    INTRO_CUE_hunterMM = {
        "See your next shot and how many Sniper shots you have left.",
        "Neben dem nächsten Schuss siehst du die übrigen Sniper-Schüsse.",
    },
    INTRO_CUE_mageArcane = {
        "Cast Arcane Wrath when WRATH turns gold.",
        "Bei WRATH ist Arkaner Zorn dran.",
    },
    INTRO_CUE_mageFire = {
        "Fire Blast gives you the third Heating Up stack.",
        "Feuerschlag gibt dir hier den dritten Stack Aufheizen.",
    },
    INTRO_CUE_mageFrost = {
        "Start Frostbolt on SHATTER, then queue Ice Lance.",
        "Bei SHATTER wirkst du Frostblitz und direkt danach Eislanze.",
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
        "Use Conflagrate when CONFLAG turns gold.",
        "Bei CONFLAG ist Feuersbrunst bereit.",
    },
    INTRO_CUE_priestShadow = {
        "HOLD FLAY stays up until the last tick of Mind Flay.",
        "HOLD FLAY bleibt bis zum letzten Tick von Gedankenschinden stehen.",
    },
    INTRO_CUE_healPriest = {
        "Inner Focus is ready, with Power Infusion beside it.",
        "Innerer Fokus ist bereit, daneben läuft Seele der Macht.",
    },
})

-- ---------------------------------------------------------------------------------------------
-- Scenes: beside each spec's words, what a fight shows of it, built from the very pieces the
-- game draws (Options.lua, BuildClassGuide): the spec page's own sample tile (S.Page sample, the same as its page's
-- preview), its cards through Display.lua's own card (ns.NewMessage, ns.FillMessage "spec"/"seal"/"windfury", still),
-- and its warnings through Specs.lua's own plate (S.SampleHint). Fixed sample values only; no module is asked whether
-- it is active, none is switched on, nothing registers: a priest may look at a warrior's tank tile.
--   tile   a function(parent) returning the sample frame, nil where there is none
--   cards  { "seal" | "windfury" | { title, sub, text, color ("class" for the class's own), icon (spell ID),
--            on = function(db): the switches in front of it in a fight (its module's), for the menu's scene } }
--   below  { { word, width } }: the chips and tags the game draws under the tile from its own containers
--   hints  { { word, sub, gold } }
--   needs  the talents and spells one of them hangs on, where no container of the game's tells (Lacks). A spec's own: what its
--          description speaks of; a build without one of them reads its tile's words instead (Intro.lua, I.Legend)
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
    local UIK = ns.UI
    local EMBER = UIK.COLOR.cardEmber
    local GREEN = UIK.SIGNAL.run.line
    -- MARK and PET OUT have their own places in the guide.
    local function HunterTile(parent)
        return ns.Hunter and ns.Hunter.Sample and ns.Hunter.Sample(parent)
    end
    local function Missed(option) return function(db) return ns.MissCardsOn(db) and db[option] ~= false end end
    local function Hit(option) return function(db) return ns.ProcCardsOn(db) and db[option] ~= false end end
    -- The weave's card needs the tile it counts for, the strike's does not (Hunter.lua, RaptorWanted). As below, another spec's
    -- page is an example.
    local function HunterCard()
        local function On(option) return function(db) return ns.ClassDisplaysOn(db) and Hit(option)(db) end end
        if ns.db and ns.db.hunterWeaveCard and (ns.Specs.PlayerPage() ~= "hunter" or ns.Hunter.WeaveOn()) then
            return { title = "Weave", sub = "AUTO", text = "+0.3 s", color = GREEN, icon = 2973, on = On("hunterWeaveCard") }
        end
        return { title = "Raptor Strike", text = "486", color = "class", icon = 2973, on = On("hunterRaptorCard") }
    end
    local NO_SLICE, NO_STING = { "NO SLICE", 64, 5171 }, { "NO STING", 78, 1978 }
    local SCENES = {
    ret = { tile = function(parent, which)
            if which == "retShock" then return ns.RetShock.Sample(parent, true) end
            return ns.Twist.Sample(parent, "ready", { reusable = true })
        end,
        which = function() return ns.Intro.SpecKey() == "retShock" and "retShock" or "ret" end,
        cards = { "seal" } },
    prot = { tile = function(parent)
            if ns.Prot and ns.Prot.GuideSample then return ns.Prot.GuideSample(parent) end
            return PageSample("prot")(parent)
        end,
        cards = { { title = "Taunt", text = L.MISS_MISSED or "Missed", color = EMBER, icon = 20271, on = Missed("protTauntCard") } },
        hints = { { "NO RIGHTEOUS FURY", nil, false, 25780, needs = "righteousFury" } } },
    healPaladin = { tile = PageSample("healPaladin") },
    enh = { tile = function(parent) return ns.Enhancement and ns.Enhancement.Sample and ns.Enhancement.Sample(parent) end,
        cards = { "windfury", { title = "Maelstrom", sub = "BOLT", text = "412", color = { 0.00, 0.56, 1.00 }, icon = 403, needs = "maelstromWeapon" } },
        hints = { { L.NO_WF_TOTEM, nil, false, 8512, needs = "windfuryTotem" } } },
    elemental = { tile = PageSample("elemental"), below = { { "NO FLAME", 64, 8050 }, { "LOW MANA", 68, 403 } } },
    healShaman = { tile = PageSample("healShaman") },
    warriorTank = { tile = TankSample("WARRIOR"),
        cards = { { title = "MOCKING BLOW", text = L.MISS_RESISTED or "Resisted", color = EMBER, icon = 694, on = Missed("warriorTauntCard"), needs = "mockingBlow" } } },
    arms = { tile = PageSample("arms"), below = { { "NO REND", 68, 772, needs = "rend" } } },
    fury = { tile = PageSample("fury") },
    bear = { tile = TankSample("DRUID"),
        cards = { { title = "GROWL", text = L.MISS_RESISTED or "Resisted", color = EMBER, icon = 6795, on = Missed("bearGrowlCard"), needs = "growl" } } },
    feral = { tile = PageSample("feral"), below = { { "RAKE", 36, 1822 }, { "RIP", 36, 1079 } } },
    balance = { tile = PageSample("balance"), below = { { "MF", 36, 8921 }, { "IS", 36, 5570 } },
        hints = { { "NO MOONKIN", nil, false, 24858, needs = "moonkinForm" } } },
    healDruid = { tile = PageSample("healDruid") },
    rogueAssa = { tile = PageSample("rogueAssa"), below = { NO_SLICE, { "NO POISON", 70, 2818 } } },
    rogueCombat = { tile = PageSample("rogueCombat"), below = { NO_SLICE },
        cards = { { title = L.CARD_EXTRA or "Extra Attack", text = "312", color = "class", icon = 13960, on = Hit("xaShow"), needs = "hackAndSlash" } } },
    rogueSub = { tile = PageSample("rogueSub"), below = { NO_SLICE, { "NO HEMO", 62, 16511 } },
        cards = { { title = "Death Mark", text = "412", color = "class", icon = 1316709, on = Hit("rogueDeathMark"), needs = "deathMark" } } },
    hunter = { tile = HunterTile, below = { { "MARK", 33, 1130, needs = "exposePrey" }, NO_STING },
        cards = { HunterCard },
        hints = { { "PET OUT", nil, false, 883, needs = "loneWolf" } } },
    hunterBM = { tile = PageSample("hunterBM"), below = { NO_STING } },
    hunterMM = { tile = PageSample("hunterMM"), below = { NO_STING } },
    mageArcane = { tile = PageSample("mageArcane") },
    mageFire = { tile = PageSample("mageFire"), below = { { "NO SCORCH", 78, 2948 } } },
    mageFrost = { tile = PageSample("mageFrost") },
    wlAff = { tile = PageSample("wlAff"),
        below = { { "COR", 36, 172 }, { "BOA", 36, 980 }, { "SL", 36, 18265 } } },
    -- The sample's brand carries its charges: no NO BRAND beside it (both at once cannot be).
    wlDemo = { tile = PageSample("wlDemo") },
    wlDestro = { tile = PageSample("wlDestro"), below = { { "NO IMMOLATE", 78, 348 } } },
    priestShadow = { tile = PageSample("priestShadow"), below = { { "NO PAIN", 68, 589 }, { "NO PLAGUE", 68, 2944 } },
        hints = { { "NO SHADOWFORM", nil, false, 15473, needs = "shadowform" } } },
    healPriest = { tile = PageSample("healPriest") },
}

    local SI = ns.UI.SPEC_ICON
    return {
        { group = "paladin", shared = L.CLASS_GUIDE_PALADIN, specs = {
            { key = "ret", scene = SCENES.ret, name = L.PAGE_RET, icon = SI.ret, text = L.CLASS_GUIDE_RET,
                needs = "unsealedWrath" },
            { key = "prot", scene = SCENES.prot, name = L.PAGE_PROT, icon = SI.prot, text = L.CLASS_GUIDE_PROT,
                needs = "holyShield holyStrike shieldsworn" },
            { key = "healPaladin", scene = SCENES.healPaladin, name = L.HEAL_PAL_PAGE, icon = SI.healPaladin, text = L.CLASS_GUIDE_HEAL_PAL,
                needs = "lightsVigil holyShock infusionOfLight" },
        } },
        { group = "shaman", shared = L.CLASS_GUIDE_SHAMAN_SHARED, specs = {
            { key = "enh", scene = SCENES.enh, name = L.PAGE_ENH, icon = SI.enh, text = L.CLASS_GUIDE_ENH,
                needs = "maelstromWeapon elementalFocus flameShock" },
            { key = "elemental", scene = SCENES.elemental, name = L.ELE_PAGE, icon = SI.elemental, text = L.CLASS_GUIDE_ELE,
                needs = "lightningMastery chainLightning elementalFocus flameShock" },
            { key = "healShaman", scene = SCENES.healShaman, name = L.HEAL_SHA_PAGE, icon = SI.healShaman, text = L.CLASS_GUIDE_HEAL_SHA,
                needs = "chainHeal riptide manaTideTotem" },
        } },
        { group = "warrior", shared = L.CLASS_GUIDE_WARRIOR_SHARED, specs = {
            { key = "warriorTank", scene = SCENES.warriorTank, name = L.PAGE_WARRIOR_TANKING, icon = SI.warriorTank, text = L.CLASS_GUIDE_WARRIOR_TANKING,
                needs = "shieldBlock revenge taunt" },
            { key = "arms", scene = SCENES.arms, name = L.ARMS_PAGE, icon = SI.arms, text = L.CLASS_GUIDE_ARMS,
                needs = "overpower recklessSwings rend" },
            { key = "fury", scene = SCENES.fury, name = L.FURY_PAGE, icon = SI.fury, text = L.CLASS_GUIDE_FURY,
                needs = "overpower recklessSwings flurry goreDrinker" },
        } },
        { group = "druid", specs = {
            { key = "bear", scene = SCENES.bear, name = L.PAGE_DRUID_TANKING, icon = SI.bear, text = L.CLASS_GUIDE_DRUID_TANKING,
                needs = "growl lacerate challengingRoar" },
            { key = "feral", scene = SCENES.feral, name = L.FERAL_PAGE, icon = SI.feral, text = L.CLASS_GUIDE_FERAL,
                needs = "shiftingPower omenOfClarity shred" },
            { key = "balance", scene = SCENES.balance, name = L.BAL_PAGE, icon = SI.balance, text = L.CLASS_GUIDE_BALANCE,
                needs = "wrath eclipse starfire omenOfClarity moonfire insectSwarm moonkinForm" },
            { key = "healDruid", scene = SCENES.healDruid, name = L.HEAL_DRU_PAGE, icon = SI.healDruid, text = L.CLASS_GUIDE_HEAL_DRU,
                needs = "omenOfClarity innervate" },
        } },
        { group = "rogue", shared = L.CLASS_GUIDE_ROGUE_SHARED, specs = {
            { key = "rogueAssa", scene = SCENES.rogueAssa, name = L.ROGUE_PAGE_ASSA, icon = SI.rogueAssa, text = L.CLASS_GUIDE_ROGUE_ASSA,
                needs = "shank venom mutilate" },
            { key = "rogueCombat", scene = SCENES.rogueCombat, name = L.ROGUE_PAGE_COMBAT, icon = SI.rogueCombat, text = L.CLASS_GUIDE_ROGUE_COMBAT,
                needs = "shank adrenalineRush bladeFlurry riposte" },
            { key = "rogueSub", scene = SCENES.rogueSub, name = L.ROGUE_PAGE_SUB, icon = SI.rogueSub, text = L.CLASS_GUIDE_ROGUE_SUB,
                needs = "shank deathMark ghostlyStrike garrote" },
        } },
        { group = "hunter", shared = L.CLASS_GUIDE_HUNTER_SHARED, specs = {
            { key = "hunter", scene = SCENES.hunter, name = L.HUNTER_PAGE, icon = SI.hunter, text = L.CLASS_GUIDE_HUNTER,
                needs = "raptorStrike immolationTrap", says = "WEAVE BACK" },
            { key = "hunterBM", scene = SCENES.hunterBM, name = L.HUNTER_PAGE_BM, icon = SI.hunterBM, text = L.CLASS_GUIDE_HUNTER_BM,
                needs = "summonHawk arcaneShot aimedShot" },
            { key = "hunterMM", scene = SCENES.hunterMM, name = L.HUNTER_PAGE_MM, icon = SI.hunterMM, text = L.CLASS_GUIDE_HUNTER_MM,
                needs = "sniperShot arcaneShot aimedShot" },
        } },
        { group = "mage", shared = L.CLASS_GUIDE_MAGE_SHARED, specs = {
            { key = "mageArcane", scene = SCENES.mageArcane, name = L.MAGE_PAGE_ARCANE, icon = SI.mageArcane, text = L.CLASS_GUIDE_MAGE_ARCANE,
                needs = "arcaneWrath arcaneMissiles heatingUp pyroblast" },
            { key = "mageFire", scene = SCENES.mageFire, name = L.MAGE_PAGE_FIRE, icon = SI.mageFire, text = L.CLASS_GUIDE_MAGE_FIRE,
                needs = "fireBlast heatingUp pyroblast missileBarrage arcaneMissiles improvedScorch scorch" },
            { key = "mageFrost", scene = SCENES.mageFrost, name = L.MAGE_PAGE_FROST, icon = SI.mageFrost, text = L.CLASS_GUIDE_MAGE_FROST,
                needs = "fingersOfFrost iceLance wintersChill coneOfCold iceBarrier", says = "SHATTER" },
        } },
        { group = "warlock", shared = L.CLASS_GUIDE_WARLOCK_SHARED, specs = {
            { key = "wlAff", scene = SCENES.wlAff, name = L.WL_PAGE_AFF, icon = SI.wlAff, text = L.CLASS_GUIDE_WL_AFF,
                needs = "wrack nightfall shadowBolt" },
            { key = "wlDemo", scene = SCENES.wlDemo, name = L.WL_PAGE_DEMO, icon = SI.wlDemo, text = L.CLASS_GUIDE_WL_DEMO,
                needs = "demonicBrand searingPain decimation soulFire" },
            { key = "wlDestro", scene = SCENES.wlDestro, name = L.WL_PAGE_DESTRO, icon = SI.wlDestro, text = L.CLASS_GUIDE_WL_DESTRO,
                needs = "conflagrate shadowburn shadowAndFlame immolate" },
        } },
        { group = "priest", shared = L.CLASS_GUIDE_PRIEST_SHARED, specs = {
            { key = "priestShadow", scene = SCENES.priestShadow, name = L.PRIEST_PAGE, icon = SI.priestShadow, text = L.CLASS_GUIDE_PRIEST_SHADOW,
                needs = "mindFlay mindBlast shadowWordDeath" },
            { key = "healPriest", scene = SCENES.healPriest, name = L.HEAL_PRI_PAGE, icon = SI.healPriest, text = L.CLASS_GUIDE_HEAL_PRI,
                needs = "innerFocus" },
        } },
    }
end

ns.ClassGuide = setmetatable({
    title = L.CLASS_GUIDE_TITLE,
    sceneLater = L.CLASS_GUIDE_SCENE_LATER,
    subtitle = L.CLASS_GUIDE_SUBTITLE,
    totalSpecs = 27,
    -- Whether a card, a chip or a warning of a scene is none of this player's: on the page of the spec that is played, without
    -- what it needs, a chip where no fight has it. Another spec's page is an example.
    Lacks = function(def, page)
        local S = ns.Specs
        if page ~= S.PlayerPage() then return false end
        if def == "windfury" then
            -- Windfury Weapon comes at 30, the tile of Stormstrike before it.
            for _, id in ipairs({ 8232, 8235, 10486, 16362 }) do if ns.PlayerKnows(id) ~= false then return false end end
            return true
        end
        if type(def) ~= "table" then return false end
        if not def.needs then return def[1] ~= nil and S.HasChip(def[1]) == false end
        if def.says and not ns.Intro.Says(page, def.says) then return true end
        for key in def.needs:gmatch("%S+") do
            local has
            if key == "windfuryTotem" then has = ns.Reminders.HasTotem() elseif S.TALENTS[key] then has = S.Has(key) else has = S.Knows(key) end
            if has == false then return true end
        end
        return false
    end,
}, {
    __index = function(t, k)
        if k == "classes" then
            local c = BuildClasses()
            rawset(t, "classes", c)
            return c
        end
    end,
})
