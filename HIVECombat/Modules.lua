-- Modules.lua: the same switches, destinations and effective states for the
-- menu, a page's head, search results and /hc check. No frames at load.
local _, ns = ...
if ns.legacyPresent or not ns.UI then return end
local M, UI, L = {}, ns.UI, ns.L
ns.Modules = M

-- desc: the tooltip in the menu, for who does not know the module yet.
local TEXTS = {
    MOD_GRP_COMBAT   = { "Fight", "Kampf" },
    MOD_GRP_GROUP    = { "Group", "Gruppe" },
    MOD_GRP_ITEMS    = { "Items", "Items" },

    MOD_SPEC         = { "Class Tile", "Klassenkachel" },
    MOD_SPEC_DESC    = { "Your spec's buffs, timers and next step.", "Buffs, Timer und nächster Schritt deines Specs." },
    MOD_WARN         = { "Warnings", "Warnungen" },
    MOD_WARN_DESC    = { "Missing buffs, stances and poisons.", "Fehlende Buffs, Haltungen und Gifte." },
    MOD_PROC         = { "Proc Cards", "Proc-Karten" },
    MOD_PROC_DESC    = { "Every proc's damage, right at your target.", "Der Schaden jedes Procs, direkt am Ziel." },
    MOD_MISS         = { "Misses", "Fehlschläge" },
    MOD_MISS_SUB     = { "Interrupts & Taunts", "Unterbrecher & Spott" },
    MOD_MISS_DESC    = { "A card when your interrupt or taunt fails.", "Eine Karte, wenn dein Unterbrecher oder Spott danebengeht." },
    MOD_TIMER        = { "Combat Timer", "Kampftimer" },
    MOD_TIMER_DESC   = { "How long the fight has been going.", "Wie lange der Kampf schon läuft." },
    MOD_PRECAST      = { "Pre-Cast", "Pre-Cast" },
    MOD_PRECAST_DESC = { "When to start your first cast in a pull countdown.", "Wann du beim Pull-Countdown loszaubern musst." },
    MOD_PULL         = { "Pull Light", "Pull-Ampel" },
    MOD_PULL_TOOLS   = { "Pull Tools", "Pull-Hilfen" },
    MOD_PULL_DESC    = { "Healer mana and range before the pull.", "Mana und Reichweite der Heiler vor dem Pull." },
    MOD_DEBUFF       = { "Raid Debuffs", "Raid-Debuffs" },
    MOD_DEBUFF_DESC  = { "Debuffs on your target, with stacks and time left.", "Debuffs auf deinem Ziel mit Stacks und Restzeit." },
    MOD_FOOD         = { "Consumables", "Verbrauchsgüter" },
    MOD_FOOD_DESC    = { "A bar for flasks, elixirs, food and oils.", "Eine Leiste für Fläschchen, Elixiere, Essen und Öle." },
    MOD_TRINKET      = { "Trinket Menu", "Trinket-Menü" },
    MOD_TRINKET_DESC = { "Your two trinkets on screen, swapped with a click.", "Deine zwei Trinkets auf dem Schirm, per Klick gewechselt." },
    MOD_GEAR         = { "Buff Timers", "Buff-Timer" },
    MOD_GEAR_DESC    = { "Time left on item procs, combat potions and Fear Ward.", "Restzeit von Item-Procs, Kampftränken und Furchtzauberschutz." },
    MOD_REAL         = { "Undermine Reals", "Undermine Reals" },
    MOD_REAL_DESC    = { "A coin after bosses that still owe you a Real today.", "Eine Münze nach Bossen, die dir heute noch einen Real schulden." },

    MOD_LOOT         = { "Loot", "Beute" },
    MOD_LOOT_DESC    = { "What you just looted and what a vendor pays for it.", "Was du gerade gelootet hast und was ein Händler dafür zahlt." },

    MOD_ON           = { "On", "An" },
    MOD_OFF          = { "Off", "Aus" },
    MOD_PAUSED       = { "Paused", "Pausiert" },
    MOD_REAL_OFF     = { "Bosses and loot are not counted while this is off.", "Solange das aus ist, zählt HIVE Bosse und Beute nicht mit." },
    MOD_PAUSED_WARN  = { "Paused by Warnings only.", "Durch „Nur Warnungen“ pausiert." },
    MOD_PAUSED_SPEC  = { "Your talents don't use this.", "Deine Talente nutzen das nicht." },

    MOD_AREA_SOUNDS  = { "Sounds", "Töne" },

    PO_TEST_6S       = { "Show", "Zeigen" },
    PO_TEST_SILENT   = { "6 seconds, without sound.", "6 Sekunden, ohne Ton." },
    MOD_INTERRUPT    = { "Interrupts", "Unterbrecher" },
    MOD_TAUNT        = { "Taunt", "Spott" },
    MOD_TEST         = { "Try it", "Ausprobieren" },
    MOD_NO_CAST      = { "Your spec has no opener with a cast time.", "Dein Spec hat keinen Zauber für Pre-Cast." },
    MOD_COPY_SOUND   = { "This sound needs Unsealed Wrath.", "Dieser Ton braucht Unsealed Wrath." },
    MOD_HOJ_SOUND    = { "This sound needs Windfury cards.", "Dieser Ton braucht Windfury-Karten." },
    MOD_HOJ_TALENT   = { "An extra-attack talent hides Hand of Justice, so this stays quiet.",
        "Ein Talent mit Zusatzangriffen überdeckt Hand der Gerechtigkeit, darum bleibt das stumm." },
    MOD_PROC_QUIET   = { "Nothing is turned on here.", "Hier ist nichts eingeschaltet." },
    MOD_DAMAGE       = { "Item Damage", "Item-Schaden" },
    MOD_PAUSED_PREFS = { "Nothing is turned on here.", "Hier ist nichts eingeschaltet." },
}
local language = GetLocale() == "deDE" and 2 or 1
for key, words in pairs(TEXTS) do L[key] = words[language] end

-- A module is a player-facing group, not a single Specs.lua event receiver.
-- Reuse existing switches whenever they already control the whole feature.
M.groups = { L.MOD_GRP_COMBAT, L.MOD_GRP_GROUP, L.MOD_GRP_ITEMS }
local list = {
    { key = "classDisplays", page = "class", group = 1, title = "SPEC", icon = "blades", terms = "class spec klasse skillung talents kacheln tiles" },
    { key = "combatWarnings", page = "combatGuard", group = 1, title = "WARN", icon = "alert",
        terms = "standard combat warnings warnungen kampfwarnungen guard buff fehlende buffs", alert = true },
    { key = "procModule", page = "messages", group = 1, title = "PROC", icon = "card",
        terms = "proc cards procs karten meldungen combat feed kampfmeldungen messages" },
    { key = "missCards", page = "combatGuard", subOf = "combatWarnings", group = 1, title = "MISS", icon = "ban",
        terms = "interrupt unterbrecher unterbrechen kick taunt spott growl knurren misses fehlschläge", alert = true },
    { key = "combatTimer", page = "combatTimer", group = 1, title = "TIMER", icon = "timer",
        terms = "kampfzeit combat timer stopwatch kampftimer kampf timer" },
    { key = "pullOpener", page = "pullOpener", subOf = "pullLight", group = 2, title = "PRECAST", icon = "hourglass",
        terms = "precast pre cast precasting opener countdown pulltimer dbm bigwigs zeitlinie raid tools timer" },
    { key = "pullLight", page = "pull", group = 2, title = "PULL", icon = "light",
        terms = "ampel pull light pull tools pull-hilfen pull hilfen tank", alert = true },
    { key = "rdOn", page = "raidDebuffs", group = 2, title = "DEBUFF", icon = "skull", terms = "debuffs raiddebuffs schwächungszauber" },
    { key = "consumables", page = "consumables", group = 3, title = "FOOD", icon = "food",
        terms = "food flask essen fläschchen verbrauchsgüter consumes" },
    { key = "trinketMenu", page = "trinkets", group = 3, title = "TRINKET", icon = "gem",
        terms = "trinket trinkets schmuck schmuckstueck swap queue autoqueue flyout mount carrot" },
    { key = "gearTimers", page = "raidAssist", group = 3, title = "GEAR", icon = "potion",
        terms = "procs potions & buffs ausrüstung gear equipment tränke & buffs trank raid assist raid tools" },
    { key = "realLoot", page = "realLoot", group = 3, title = "REAL", icon = "coins",
        terms = "undermine real reals reel reels coin münze loot beute" },
    { key = "lootFeed", page = "lootFeed", group = 3, title = "LOOT", icon = "bag",
        terms = "loot beute feed gold händler vendor preis price münzen coins items toast" },
}
M.list, M.byKey, M.byPage = list, {}, {}
for _, def in ipairs(list) do
    def.name, def.desc = L["MOD_" .. def.title], L["MOD_" .. def.title .. "_DESC"]
    M.byKey[def.key] = def
    if not def.subOf or not M.byPage[def.page] then M.byPage[def.page] = def end
end
M.byPage.itemProcs = M.byKey.procModule
M.byPage.classExtras = M.byKey.classDisplays
M.byPage.abilityCard = M.byKey.classDisplays

function M.ForPage(page)
    if not page then return end
    if page.group ~= "all" then return M.byKey.classDisplays end
    return M.byPage[page.key]
end

function M.Name(def)
    if def.key ~= "missCards" then return def.name end
    local class = ns.PlayerClass()
    if class == "PALADIN" then return L.MOD_TAUNT end
    if class == "WARRIOR" or class == "DRUID" then return L.MOD_MISS_SUB end
    if ns.Interrupts and ns.Interrupts.Supported() then return L.MOD_INTERRUPT end
    return def.name
end

function M.NavName(def)
    if def.key == "pullLight" and ns.PullOpener and ns.PullOpener.Supported() then return L.MOD_PULL_TOOLS end
    return M.Name(def)
end

function M.On(def)
    local db = ns.db or ns.DEFAULTS
    if def.key == "pullLight" then return db.pullLight ~= "off" end
    if def.key == "missCards" then return ns.MissCardsOn(db) end
    return db[def.key] == true
end

function M.HasMissCards()
    return ns.PlayerClass() == "PALADIN" or ns.Interrupts.Supported()
end

function M.Pause(def)
    local db, key = ns.db or ns.DEFAULTS, def.key
    if not M.On(def) then return end
    if not def.alert and ns.WarningsOnly(db) then return L.MOD_PAUSED_WARN end
    if key == "pullOpener" and not ns.PullOpener.Supported() then return L.MOD_NO_CAST end
    if key == "missCards" then
        local class = ns.PlayerClass()
        local interrupt = ns.Interrupts.Supported() and db.interruptCard ~= false
        local taunt = class == "PALADIN" and db.protTauntCard ~= false
            or class == "WARRIOR" and db.warriorTauntCard ~= false
            or class == "DRUID" and db.bearGrowlCard ~= false
        if not (interrupt or taunt) then return L.MOD_PAUSED_PREFS end
        if not (ns.Specs and ns.Specs.LinesIndependentWanted("miss")) then return L.MOD_PAUSED_SPEC end
    elseif key == "gearTimers" and db.endgameProcs == "off" and not db.combatPotions and not db.fearWard then
        return L.MOD_PAUSED_PREFS
    elseif key == "procModule" and not db.enabled then
        local why = ns.ProcSoundPause(db)
        if why == "copies" then return L.MOD_COPY_SOUND end
        if why == "windfury" then return L.MOD_HOJ_SOUND end
        if why == "otherTalent" then return L.MOD_HOJ_TALENT end
        if why then return L.MOD_PROC_QUIET end
    end
end

-- Whether the menu names it: not where this class or these talents have nothing of it.
function M.Available(def)
    if def.key == "classDisplays" then return ns.WinKit.ForClass() ~= nil end
    if def.key == "pullOpener" then return ns.PullOpener.Supported() == true end
    -- What can fail, not what is switched on: with every card off the entry has to stay, or nobody finds the way back.
    if def.key == "missCards" then
        return (ns.PlayerClass() == "PALADIN" and ns.Specs ~= nil and ns.Specs.Has("holyShield") == true)
            or (ns.Interrupts ~= nil and ns.Interrupts.Supported() == true)
    end
    return true
end

function M.Status(def)
    if not M.On(def) then return L.MOD_OFF end
    return M.Pause(def) and L.MOD_PAUSED or L.MOD_ON
end

function M.AnyActive()
    for _, def in ipairs(list) do
        if M.On(def) and not M.Pause(def) then return true end
    end
    return false
end

-- Only the three new switches need a separate diagnostic. The other
-- eight settings and reasons already have an HC or SP section of their own.
function M.Check()
    local function status(key)
        local def = M.byKey[key]
        return not M.On(def) and "-" or M.Pause(def) and "~" or "+"
    end
    return "class=" .. status("classDisplays") .. " procs=" .. status("procModule") .. " gear=" .. status("gearTimers")
end

function M.Destination(def)
    local WK = ns.WinKit
    if def.key == "classDisplays" then return WK.ForClass() end
    if def.key == "missCards" and not M.HasMissCards() then return end
    return WK.IndexOf(def.page)
end

-- The switch in a page's head. current: the module shown (Refresh).
function M.BuildPower(parent, kit)
    local def = list[1]
    local t
    t = kit.Toggle(parent, function() return M.On(def) end, function(on)
        UI.HideTip()
        local _, set = kit.Bind(def.key)
        if def.key == "pullLight" then
            set(on and (ns.db.pullResume == "always" and "always" or "auto") or "off")
        else
            set(on)
        end
    end)
    local enter, leave = t:GetScript("OnEnter"), t:GetScript("OnLeave")
    t:SetScript("OnEnter", function(self)
        enter(self)
        UI.ShowTip(self, M.Name(def), def.desc, M.Pause(def))
    end)
    t:SetScript("OnLeave", function(self) leave(self); UI.HideTip() end)
    t:SetScript("OnHide", leave)
    local paint = t.Refresh
    function t:Refresh(shown)
        if shown ~= nil then def = shown or def; self:SetShown(shown ~= false) end
        self.setting = def.key
        paint(self)
        self:SetAlpha(M.Pause(def) and 0.6 or 1)
    end
    return t
end

-- What a page says under its title: why its module rests, and nothing while it does not.
function M.Summary(def)
    if def.key == "consumables" and ns.Consumables.HeldInCombat() and (not M.On(def) or ns.WarningsOnly()) then
        return L.CONS_HELD
    end
    if def.key == "trinketMenu" and ns.Trinkets and ns.Trinkets.HeldInCombat() and (not M.On(def) or ns.WarningsOnly()) then
        return L.TRK_HELD
    end
    if not M.On(def) then return def.key == "realLoot" and L.MOD_REAL_OFF or nil end
    return M.Pause(def)
end
