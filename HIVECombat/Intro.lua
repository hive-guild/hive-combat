-- Intro.lua: the first start. A welcome with the player's own tile, the combat log's one reload where it is due, done.
-- With the log set up already it is a single window. /hc intro opens it again and changes no setting. A fight suspends it.
-- Everything that can be set stands in the menu (Options.lua), nothing of it is repeated here.
local _, ns = ...
if ns.legacyPresent or not ns.UI or not ns.Modules then return end
local L = ns.L

local I = {}
ns.Intro = I

-- The window's look is the menu's (ns.WinKit): its type roles, colours, buttons and footer.
local CFG = {
    W = 620, PAD = 20, HEADER_H = 52, HEAD_H = 44, FOOTER_H = 44,
    STAGE_H = 124, STAGE_MAX = 164, NOTICE_W = 536,
    DELAY = 4, AGAIN = 2,
}
-- db.introPage, where a session that ended with the intro open goes on: CLASS on the welcome (12 and 13 were the
-- switch pages until 1.3.3), RESUME after the reload.
local RESUME, CLASS, CLASS_LAST = 5, 11, 13

local CASTER = { MAGE = true, PRIEST = true, WARLOCK = true }
local MELEE = { WARRIOR = true, ROGUE = true, DRUID = true, HUNTER = true }

local ST = {
    window = nil, port = nil,
    pages = {}, at = 1,
    interrupted = false, interruptedPage = nil, resumed = false,
    closingForFight = false, reloading = false,
    quick = false,       -- the combat log's step alone, offered to a player who knows the rest (Events.lua)
    placing = false, browsing = false, deferred = false, dismissed = false,
}

local function Class() return ns.PlayerClass() end
local function Db() return ns.db or {} end

local H = {}
I.H = H

-- Whether the reload that sets up the HIVE combat log is still due: "known", "maybe" or nil.
-- When the player turned off every feature that reads combat log lines (ns.LogWanted() == false),
-- no reload is needed.
function I.ReloadDue()
    if not ns.db then return nil end
    if ns.LogWanted(ns.db) == false then return nil end
    if ns.LogColorsPending then
        local ok, pending = pcall(ns.LogColorsPending)
        if ok and type(pending) == "boolean" then
            if pending then return "known" end
            if ns.LogFilterRepairable then
                local okR, rep, kind = pcall(ns.LogFilterRepairable)
                if okR and rep == true then return kind == "verbose" and "verbose" or "repair" end
            end
            return nil
        end
    end
    if ns.lineTyped == true then return nil end
    if ns.lineTyped == false then return "known" end
    return "maybe"
end

local RELOAD_WORDS = { known = "INTRO_RELOAD", maybe = "INTRO_RELOAD_MAYBE", repair = "INTRO_RELOAD_REPAIR",
    verbose = "INTRO_RELOAD_VERBOSE" }
local FOREIGN = { msbt = "MSBT", nsctr = "NameplateSCT Reforged" }

local function PageList(resume)
    if resume then return { "done" } end
    if I.ReloadDue() then return { "class", "reload", "done" } end
    return { "class" }
end

-- ---------------------------------------------------------------------------------------------
-- The player's spec, from learned talents alone
-- ---------------------------------------------------------------------------------------------
local function IsProt() return ns.Prot and ns.Prot.Active and ns.Prot.Active() == true end

local function HasAnyTalent(list)
    local S = ns.Specs
    if not (list and S and S.Has) then return false end
    for _, key in ipairs(list) do
        if S.Has(key) == true then return true end
    end
    return false
end

local function HealerByTalents(cls)
    local spec = ns.Healers and ns.Healers.CLASS_SPEC and ns.Healers.CLASS_SPEC[cls]
    if not (spec and ns.Specs and ns.Specs.Has) then return false end
    if HasAnyTalent(spec.blockIf) then return false end
    local isDps = HasAnyTalent(spec.dpsTalents)
    for _, key in ipairs(spec.talents or {}) do
        if ns.Specs.Has(key) == true and not (isDps and spec.guarded and spec.guarded[key]) then
            return true
        end
    end
    return false
end

local HEALER_KEY = { PALADIN = "healPaladin", SHAMAN = "healShaman", DRUID = "healDruid", PRIEST = "healPriest" }
local function HealerSpec()
    local cls = Class()
    return cls and ns.Healers and HealerByTalents(cls) and HEALER_KEY[cls] or nil
end

local function IsElemental()
    if Class() ~= "SHAMAN" then return false end
    local S = ns.Specs
    if S and S.Has then
        if S.Has("stormstrike") == true or S.Has("maelstromWeapon") == true then return false end
        if S.Has("lightningMastery") == true or S.Has("elementalFocus") == true then return true end
    end
    return false
end

local function IsBalance()
    return Class() == "DRUID" and ns.Specs and ns.Specs.Has
        and (ns.Specs.Has("moonkinForm") == true or ns.Specs.Has("eclipse") == true)
end

local function FindSpecPage(key)
    local S = ns.Specs
    for _, page in ipairs(S and S.pages or {}) do
        if page.key == key then return page end
    end
end

-- Resolve the example from learned talents alone. An Auto switch, a forced On from
-- another build or a page's generic fallback picture cannot establish a spec.
local function ActiveSpecKey()
    local cls, S = Class(), ns.Specs
    if not (S and S.Has) then return nil end
    local healKey = HealerSpec()
    if healKey then return healKey end
    if cls == "PALADIN" then
        if IsProt() then return "prot" end
        if ns.wrathKnown == true or (ns.wrathKnown == nil and S.Has("unsealedWrath")) then return "ret" end
        local shock = S.Has("holyShock") or (S.Talent("holyShock") == nil and S.Knows("holyShock"))
        if shock and (ns.PaladinRetDps() or S.Has("sealOfCommand")) then return "retShock" end
    elseif cls == "SHAMAN" then
        if IsElemental() then return "elemental" end
        if S.Has("maelstromWeapon") or S.Has("stormstrike") then return "enh" end
    elseif cls == "DRUID" then
        if S.Has("lacerate") or S.Has("primalBite") then return "druidTanking" end
        if S.Has("eclipse") then return "balance" end
        if IsBalance() then return nil end  -- only the Moonkin warning, no Eclipse example
        if S.Has("shiftingPower") or S.Has("omenOfClarity") then return "feral" end
    elseif cls == "WARRIOR" then
        if S.Has("shieldSlam") or (S.Has("defiance") and not S.Has("mortalStrike") and not S.Has("bloodthirst")) then
            return "warriorTanking"
        end
        if S.Has("mortalStrike") or S.Has("bloodthrill") or (S.Has("spearingStrike") and not S.Has("bloodthirst")) then
            return "arms"
        end
        if HasAnyTalent({ "bloodthirst", "recklessSwings", "flurry", "goreDrinker" }) then return "fury" end
    elseif cls == "PRIEST" then
        if S.Has("shadowform") or S.Has("improvedMindFlay") or S.Knows("mindFlay") then return "priestShadow" end
    elseif cls == "MAGE" then
        if S.Has("arcanePower") and not S.Has("fingersOfFrost") then return "mageArcane" end
        if S.Has("heatingUp") then return "mageFire" end
        if S.Has("fingersOfFrost") or S.Has("iceBarrier") then return "mageFrost" end
        if S.Has("arcanePower") or S.Has("missileBarrage") then return "mageArcane" end
    elseif cls == "WARLOCK" then
        if S.Has("conflagrate") or S.Has("baneOfHavoc") then return "wlDestro" end
        if S.Has("demonicBrand") then return "wlDemo" end
        if S.Has("wrack") or S.Has("nightfall") then return "wlAff" end
    elseif cls == "HUNTER" then
        -- With Expose Prey and no melee talent a learned hawk or Sniper Shot has the tile, unless that one is switched off
        -- (Hunter.lua, H.TurretOn).
        local shot = S.Has("summonHawk") or S.Has("sniperShot")
        if S.Has("striderKick") or S.Has("exposePrey") and (S.Talent("laceratingStrikes") ~= false or not shot or ns.Hunter.TurretOn()) then
            return "hunter"
        end
        if S.Has("summonHawk") then return "hunterBM" end
        if S.Has("sniperShot") then return "hunterMM" end
    elseif cls == "ROGUE" and ns.Rogue then
        local keys = { assa = "rogueAssa", combat = "rogueCombat", sub = "rogueSub" }
        return keys[ns.Rogue.AutoSpec()]
    end
    return nil
end

-- A spec's tile: its option(s), its page in the menu and its name.
local SPEC_TILE_MAP = {
    ret            = { opt = "twist",            page = "seals",          nameKey = "PAGE_RET" },
    retShock       = { opt = "retShock",         page = "seals",          nameKey = "RET_SHOCK_SEC" },
    prot           = { opts = { "protShield", "protTaunt" }, page = "prot", nameKey = "PAGE_PROT" },
    healPaladin    = { opt = "healPaladin",      page = "healPaladin",    nameKey = "HEAL_PAL_PAGE" },
    enh            = { opt = "enhTile",          page = "reminders",      nameKey = "PAGE_ENH" },
    elemental      = { opt = "eleTile",          page = "elemental",      nameKey = "ELE_PAGE" },
    healShaman     = { opt = "healShaman",       page = "healShaman",     nameKey = "HEAL_SHA_PAGE" },
    warriorTanking = { opts = { "warriorTauntTile", "warriorBlock" }, page = "warriorTanking", nameKey = "PAGE_WARRIOR_TANKING" },
    arms           = { opt = "armsTile",         page = "arms",           nameKey = "ARMS_PAGE" },
    fury           = { opt = "furyTile",         page = "fury",           nameKey = "FURY_PAGE" },
    druidTanking   = { opt = "bearGrowlTile",    page = "druidTanking",   nameKey = "PAGE_DRUID_TANKING" },
    feral          = { opt = "feralTile",        page = "feral",          nameKey = "FERAL_PAGE" },
    balance        = { opt = "balanceTile",      page = "balance",        nameKey = "BAL_PAGE" },
    healDruid      = { opt = "healDruid",        page = "healDruid",      nameKey = "HEAL_DRU_PAGE" },
    rogueAssa      = { opt = "rogueAssaTile",    page = "rogueAssa",      nameKey = "ROGUE_PAGE_ASSA" },
    rogueCombat    = { opt = "rogueCombatTile",  page = "rogueCombat",    nameKey = "ROGUE_PAGE_COMBAT" },
    rogueSub       = { opt = "rogueSubTile",     page = "rogueSub",       nameKey = "ROGUE_PAGE_SUB" },
    hunter         = { opt = "hunterWeave",      page = "hunter",         nameKey = "HUNTER_PAGE" },
    hunterBM       = { opt = "hunterHawk",       page = "hunterBM",       nameKey = "HUNTER_PAGE_BM" },
    hunterMM       = { opt = "hunterSniper",     page = "hunterMM",       nameKey = "HUNTER_PAGE_MM" },
    mageArcane     = { opt = "mageArcane",       page = "mageArcane",     nameKey = "MAGE_PAGE_ARCANE" },
    mageFire       = { opt = "mageFire",         page = "mageFire",       nameKey = "MAGE_PAGE_FIRE" },
    mageFrost      = { opt = "mageFrost",        page = "mageFrost",      nameKey = "MAGE_PAGE_FROST" },
    wlAff          = { opt = "wlAff",            page = "wlAff",          nameKey = "WL_PAGE_AFF" },
    wlDemo         = { opt = "wlDemo",           page = "wlDemo",         nameKey = "WL_PAGE_DEMO" },
    wlDestro       = { opt = "wlDestro",         page = "wlDestro",       nameKey = "WL_PAGE_DESTRO" },
    priestShadow   = { opt = "priestTile",       page = "priestShadow",   nameKey = "PRIEST_PAGE" },
    healPriest     = { opt = "healPriest",       page = "healPriest",     nameKey = "HEAL_PRI_PAGE" },
}

I.SpecKey = ActiveSpecKey
-- The options page of the player's own spec, or nil (Options.lua: the search's choice among a class's pages).
function I.SpecPage()
    local info = SPEC_TILE_MAP[ActiveSpecKey() or ""]
    return info and info.page or nil
end

-- Whether the player has switched a spec's tile off, both of Protection's two.
local function Off(spec, db)
    local info = SPEC_TILE_MAP[spec or ""]
    for _, opt in ipairs(info and (info.opts or { info.opt }) or {}) do
        if db[opt] ~= "off" and db[opt] ~= false then return false end
    end
    return info ~= nil
end

-- The spec of an example, by the example's name (Options.lua, the stage).
local function SpecOf(key) return key == "seals" and "ret" or key == "enhancement" and "enh" or key end
-- Whether the Ability Card stands in the place of that spec's tile: it leaves the twist tile alone, while that is on.
local function CardInstead(spec) return (spec ~= "ret" or not ns.TwistOn()) and ns.AbilityCard ~= nil and ns.AbilityCard.Chosen(Class()) end

-- Whether its tile rests by the player's choice: switched off, paused with all of the class's displays, or with the Ability
-- Card in its place. Protection's two are dimmed one by one (Prot.lua), and the Ability Card itself on its page (AbilityCard.lua).
function I.Rests(key)
    local spec, db = SpecOf(key), Db()
    if not SPEC_TILE_MAP[spec] then return false end
    return not ns.ClassDisplaysOn(db) or CardInstead(spec) or spec ~= "prot" and Off(spec, db)
end
-- The settings under which a tile that rests would stand: switched on, with nothing paused. Its example is made with them, so
-- that it stays the player's own. Nil where the tile does not rest.
function I.AsOn(key)
    if not I.Rests(key) then return nil end
    local spec, on = SpecOf(key), {}
    for name, v in pairs(Db()) do on[name] = v end
    on.classDisplays, on.warningsOnly = true, false
    if Off(spec, on) then
        local info = SPEC_TILE_MAP[spec]
        for _, opt in ipairs(info.opts or { info.opt }) do on[opt] = ns.DEFAULTS[opt] end
    end
    return on
end

-- Asks an example with these settings in the place of the player's own (AsOn; nil: with those), which are back whatever happens.
function I.Ask(on, fn, ...)
    local db = ns.db
    ns.db = on or db   -- nil or false: as they are
    local ok, res = pcall(fn, ...)
    ns.db = db
    return ok, res
end

local WORDS_KEY = { ret = "seals", enh = "enhancement" }   -- S.WORDS, where they go by another name than the spec

-- Whether the talents do not call for the tile of an example yet: it is the player's own page (S.PlayerPage), but no fight
-- shows its tile, neither with these settings nor with the ones the addon comes with. A healer's that is switched on without
-- anything it speaks of stays away as well.
function I.TooEarly(key)
    local spec, S = SpecOf(key), ns.Specs
    if not S then return false end
    local info = SPEC_TILE_MAP[spec]
    if ns.Healers and ns.Healers.Mute() == spec then return true end
    if not info or info.page ~= S.PlayerPage() then return false end
    for _, db in ipairs({ I.AsOn(key) or Db(), ns.DEFAULTS }) do
        local ok, tile = I.Ask(db, S.PageTile, info.page)
        if not ok or tile then return false end
    end
    return true
end
-- What stands in the place of an example's words where it has none, and whether the tile is there to look at only: too early,
-- with every part of it switched off, or it comes with what the game shows on it alone (Fury's with Flurry).
function I.NoWord(key)
    local info = SPEC_TILE_MAP[SpecOf(key)]
    if I.TooEarly(key) then return L.STATUS_TILE_NONE, true end
    if not info then return "", false end
    local _, tile = I.Ask(I.AsOn(key), ns.Specs.PageTile, info.page)
    if not tile then return L.STATUS_TILE_OFF, true end
    local a = ns.Specs.anchors[tile]
    return a and a.waits and a.waits() and L.STATUS_TILE_DUE:format(a.label) or "", false
end
-- Whether the player's own tile would be there, but for the settings.
function I.OwnOff()
    local key = ActiveSpecKey()
    return key ~= nil and not I.TooEarly(key)
end

-- Whether a fight shows that example's tile with the settings as they are. Retribution has two on one page.
local function TileOn(key)
    if not ns.ClassDisplaysOn(Db()) then return false end
    if key == "abilityCard" then return true end
    if key == "ret" then return ns.TwistOn() end
    if key == "retShock" then return ns.RetShock ~= nil and ns.RetShock.TileOn() end
    return ns.Specs ~= nil and ns.Specs.PageTile(SPEC_TILE_MAP[key].page) ~= nil
end

local CLASS_NAV_KEY = {
    PALADIN = "NAV_PALADIN", SHAMAN = "NAV_SHAMAN", WARRIOR = "NAV_WARRIOR",
    DRUID = "NAV_DRUID", ROGUE = "NAV_ROGUE", HUNTER = "NAV_HUNTER",
    MAGE = "NAV_MAGE", WARLOCK = "NAV_WARLOCK", PRIEST = "NAV_PRIEST",
}

local function HeaderContext()
    local cls = Class()
    local clsName = cls and L[CLASS_NAV_KEY[cls]] or nil
    local info = SPEC_TILE_MAP[ActiveSpecKey() or ""]
    local specName = info and L[info.nameKey] or nil
    if clsName and specName then return clsName .. " · " .. specName end
    return clsName or ""
end
I.HeaderContext = HeaderContext

-- ---------------------------------------------------------------------------------------------
-- The example: the spec's own tile, a proc card where no talent decides on a tile yet
-- ---------------------------------------------------------------------------------------------
-- Whether the spec fights in melee (Hammer.lua's own answer: false for BM/MM hunters, Holy paladins, caster
-- druids and shamans without melee talents; true where nothing can be read).
function H.MeleeSpec()
    local R = ns.MeleeRange
    if R and R.MeleeSpec then
        local ok, yes = pcall(R.MeleeSpec)
        if ok and yes == false then return false end
    end
    return true
end

-- Whether a proc card of the player's own swings is an honest example: not for a caster's or healer's spec.
function H.SwingCards()
    local cls = Class()
    if CASTER[cls] or HealerSpec() or IsElemental() or IsBalance() then return false end
    if cls == "PALADIN" or cls == "SHAMAN" then return true end
    return MELEE[cls] == true and H.MeleeSpec()
end

local function FrameSize(f)
    local ok, w, h = pcall(f.GetSize, f)
    local plainW = ok and type(w) == "number" and ns.Plain(w) and w or nil
    local plainH = ok and type(h) == "number" and ns.Plain(h) and h or nil
    local rw, rh = rawget(f, "width"), rawget(f, "height")
    return plainW or (type(rw) == "number" and rw) or 120, plainH or (type(rh) == "number" and rh) or 40
end

local function BuildSpecSample(parent, specKey)
    if specKey == "retShock" and ns.RetShock and ns.RetShock.Sample then
        return ns.RetShock.Sample(parent, true)
    elseif specKey == "ret" and ns.Twist and ns.Twist.Sample then
        return ns.Twist.Sample(parent, "ready")
    elseif specKey == "prot" and ns.Prot and ns.Prot.PageSample then
        return ns.Prot.PageSample(parent)
    elseif specKey == "enh" and ns.Enhancement and ns.Enhancement.Sample then
        return ns.Enhancement.Sample(parent)
    end
    local page = FindSpecPage(specKey == "abilityCard" and specKey or SPEC_TILE_MAP[specKey].page)
    if page and type(page.sample) == "function" then
        local ok, built = pcall(page.sample, parent)
        if ok and built then return built end
    end
    return nil
end

-- The card's words and figures are Display.lua's own samples. Returns its kind.
function H.FillCard(f)
    local cls, db = Class(), Db()
    if cls == "PALADIN" and ActiveSpecKey() == "ret" and db.seals ~= false then
        local sample = ns.Sample("seal")
        sample.still = true
        ns.FillMessage(f, "seal", sample)
        return "seal"
    elseif cls ~= "PALADIN" and H.SwingCards() and db.windfury ~= false then
        local sample = ns.Sample("windfury")
        sample.still = true
        ns.FillMessage(f, "windfury", sample)
        return "windfury"
    end
    local EP = ns.EndgameProcs
    local school = EP and EP.DAMAGE_SCHOOLS and EP.DAMAGE_SCHOOLS[64]
    ns.FillMessage(f, "spec", {
        title = "HIGHBORNE", color = school and school.color or { 0.55, 0.72, 1.00 },
        icon = ns.UI.SpellTexture(5143), hits = { { amount = 412 } }, still = true,
    })
    return "gear"
end

local function BuildCardSample(parent)
    local f = ns.NewMessage(parent)
    f:SetFrameStrata(parent:GetFrameStrata())
    f:SetFrameLevel(parent:GetFrameLevel() + 4)
    function f.Refresh() f.cardKind = H.FillCard(f) end
    return f
end

-- Built once per spec and look, then reused.
local function SampleFor(stage, specKey)
    local db = Db()
    local key = specKey or "card"
    if specKey == "ret" then
        key = table.concat({ key, ns.Twist.EmptyKey(), tostring(db.sealChip), tostring(db.sealStyle), tostring(db.sealScale),
            tostring(db.twistJudge), tostring(db.retVengeance) }, ":")
    end
    local sample = stage.samples[key]
    if not sample then
        if specKey then sample = BuildSpecSample(stage, specKey) else sample = BuildCardSample(stage) end
        if not sample then return nil end
        stage.samples[key] = sample
    end
    if type(sample.Refresh) == "function" then sample:Refresh() end
    if specKey == "ret" and type(sample.SetGlow) == "function" then sample:SetGlow(ns.Twist.GlowKind(), db.twistGlowColor) end
    return sample
end

-- ---------------------------------------------------------------------------------------------
-- The window
-- ---------------------------------------------------------------------------------------------
-- A button as wide as its word, a symbol before it and 12 on either side need, `least` at least.
local function SizeButton(b, least, text, icon)
    local win = ns.WinKit.WIN
    b.label:SetText(text)
    local width = ns.UI.TextWidth(b.label) + 2 * win.BTN_PAD + (icon and 24 or 0)
    b:SetSize(math.max(least, 4 * math.ceil(width / 4)), win.BTN_H)
    if icon then ns.UI.Action(b, icon) end
end

-- The spec whose tile is the example, or the Ability Card in its place. One no fight shows yet is none.
local function ExampleKey()
    local key = ActiveSpecKey()
    if CardInstead(key) then return "abilityCard" end
    return key and not I.TooEarly(key) and key or nil
end
-- What the example's own sentence (INTRO_CUE_...) speaks of beside its word: talents, and what the settings show.
local CUE_NEEDS = { enh = "maelstromWeapon", healShaman = "riptide", healDruid = "omenOfClarity", fury = "recklessSwings flurry", rogueAssa = "venom",
    rogueCombat = "adrenalineRush bladeFlurry", rogueSub = "deathMark", mageFire = "heatingUp", healPriest = "powerInfusion" }
local CUE_SETTINGS = {
    prot = function(db) return db.protShield ~= "off" and db.protCharges ~= false end,
    -- Gore Drinker takes Flurry's place beside the strike.
    fury = function(db) return db.furyReckless ~= false and db.furyFlurry ~= false and not (db.furyGoreDrinker ~= false and ns.Specs.Has("goreDrinker")) end,
    hunter = function(db) return not ns.Hunter.TurretOn() or db.hunterWeaveView ~= "compact" end,
    mageFrost = function(db) return db.mageFrostFoF ~= "any" end,
}
-- The word a spec's example stands on for this player (S.OwnWord), asked as if its tile stood.
local function OwnWord(key)
    local on = I.AsOn(key)
    return ns.Specs.OwnWord(WORDS_KEY[key] or key, function(d)
        if not d.when then return true end
        local ok, can = I.Ask(on, d.when)
        return ok and can
    end)
end
-- The same and whether that sentence goes with it. Where it does not, the word's own does.
local function ExampleWord(key)
    local d, cue = OwnWord(key)
    for talent in (CUE_NEEDS[key] or ""):gmatch("%S+") do cue = cue and ns.Specs.Talent(talent) ~= false end
    return d, cue and (not CUE_SETTINGS[key] or CUE_SETTINGS[key](I.AsOn(key) or Db()))
end
local function GuideKey(page)
    if page == "seals" then return ActiveSpecKey() == "retShock" and "retShock" or "ret" end
    return page == "reminders" and "enh" or page
end
-- Puts the class guide's tile on such a word where its options page is the player's own; another spec's is an example. Whether the
-- talents do not call for that tile yet: then it is there to look at only, as on its page.
function I.SayOwn(page, sample)
    local key, d, usual = GuideKey(page), nil, nil
    local own = page == ns.Specs.PlayerPage()
    local early = own and I.TooEarly(key)
    if own and not early then d, usual = OwnWord(key) end
    if rawget(sample, "Say") then I.Ask(d and I.AsOn(key), sample.Say, not usual and d or nil) end
    return early
end
-- What the guide writes beside that tile where its description speaks of more than the build has (ClassGuide.lua, needs): the
-- words it says with what each means, three at most, the one in the picture among them. Without any, what its page says instead.
function I.Legend(page)
    local key, S, out = GuideKey(page), ns.Specs, {}
    if not I.TooEarly(key) then
        I.Ask(I.AsOn(key), function()
            local own, room, said = OwnWord(key), 2, {}
            if own then said[S.SaidWord(own)] = true end
            for _, d in ipairs(S.WORDS[WORDS_KEY[key] or key] or {}) do
                local word = S.SaidWord(d)
                if d == own or room > 0 and not said[word] and (not d.when or d.when()) then
                    if d ~= own then room = room - 1 end
                    said[word], out[#out + 1] = true, word .. ": " .. d.text
                end
            end
        end)
    end
    return #out > 0 and table.concat(out, " ") or (I.NoWord(key))
end

-- Whether that tile says all these words with the build and the settings as they are.
function I.Says(page, words)
    local key, S, can = GuideKey(page), ns.Specs, {}
    I.Ask(I.AsOn(key), function()
        for _, d in ipairs(S.WORDS[WORDS_KEY[key] or key] or {}) do if not d.when or d.when() then can[S.SaidWord(d)] = true end end
    end)
    for word in words:gmatch("%S+") do if not can[word] then return false end end
    return true
end

local function BuildStage(f)
    local stage = ns.UI.PreviewStage(f)
    stage:Light(true)
    stage.samples, stage.sample, stage.tile = {}, false, false
    -- Returns the words that go with the example.
    function stage:Refresh()
        if self.sample then self.sample:Hide() end
        local key, word, cue = ExampleKey(), nil, nil
        local sample = key and SampleFor(self, key) or nil
        self.tile = sample or false
        if sample then
            word, cue = ExampleWord(key)
            if rawget(sample, "Say") then I.Ask(I.AsOn(key), sample.Say, not cue and word or nil) end
        end
        sample = sample or SampleFor(self)
        self.sample = sample
        local on
        if self.tile then on = TileOn(key) else on = ns.ProcCardsOn(Db()) end
        local w, h = FrameSize(sample)
        local room = CFG.W - 2 * CFG.PAD
        local height = 4 * math.ceil(math.max(CFG.STAGE_H, math.min(CFG.STAGE_MAX, h + 24)) / 4)
        self:Place(self.tile and ns.Specs.PlayerPage() or "messages")
        self:FitScene(room, height)
        sample:SetScale(math.min(1, (room - 24) / math.max(w, 1), (height - 24) / math.max(h, 1)))
        sample:ClearAllPoints()
        sample:SetPoint("CENTER", self, "CENTER", 0, 0)
        sample:SetAlpha(on and 1 or 0.4)
        sample:Show()
        if not self.tile then return on and L.INTRO_CARD or L.INTRO_CARD_OFF end
        if not on then return L.INTRO_TILE_OFF end
        if cue then return L.INTRO_TILE .. " " .. L["INTRO_CUE_" .. (key == "hunter" and ns.Hunter.TurretOn() and "hunterRanged" or key)] end
        return L.INTRO_TILE .. (word and " " .. word.text or "")
    end
    return stage
end

local function MarkSeen()
    if ns.db then
        ns.db.introSeen, ns.db.introPage = true, 0
        if ns.db.layoutNotice and not ST.reloading then ns.After(CFG.AGAIN, I.LayoutNotice) end
    end
end

-- A small, non-modal upgrade notice for returning players. It shares the existing
-- world/regen listeners with the welcome screen and never opens over a fight.
function I.DismissLayout(defer)
    if ST.port and ST.port:IsShown() then
        ST.port:Hide()
        if defer and ns.db then ns.db.layoutNotice = ns.CanRestoreLayout() end
    end
    if not defer and ns.db then ns.db.layoutNotice = false end
end

local function BuildNotice()
    local UI, WK = ns.UI, ns.WinKit
    local C = UI.COLOR
    local f = CreateFrame("Frame", "HIVECombatLayoutNotice", UIParent)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetPoint("TOP", UIParent, "TOP", 0, -36)
    UI.Fill(f, "BACKGROUND", C.bg, WK.WIN.ALPHA):SetAllPoints()
    f.border = UI.Border(f, C.line)
    UI.MakeDraggable(f, f)
    f.head = WK.Text(f, "TITLE", C.text)
    f.head:SetPoint("LEFT", f, "TOPLEFT", CFG.PAD, -28)
    f.note = WK.Body(f, "BODY", C.text)
    f.note:SetPoint("TOPLEFT", f, "TOPLEFT", CFG.PAD, -48)
    local function Action(text, primary, fn)
        local function click()
            if InCombatLockdown() or not f:IsShown() then return end
            f:Hide()
            if fn then fn() end
        end
        if primary then return WK.Button(f, text, 88, true, click) end
        return WK.Ghost(f, text, 88, click)
    end
    f.keep = Action(L.V1_PORT_KEEP, true)
    f.restore = Action(L.V1_RESTORE, false, ns.RestoreLayout)
    f.review = Action(L.V1_PORT_CHECK, false, function() ns.SetUnlocked(true) end)
    f.keep:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -CFG.PAD, 12)
    f.restore:SetPoint("RIGHT", f.keep, "LEFT", -8, 0)
    f.review:SetPoint("RIGHT", f.restore, "LEFT", -8, 0)
    if UISpecialFrames then table.insert(UISpecialFrames, "HIVECombatLayoutNotice") end
    return f
end

-- Once for a profile from before 1.8.0, in the chat and never in a fight: the row is back, and where it is chosen.
function I.RowHint()
    local db = ns.db
    if not db or not ns.Specs or db.rowHint or InCombatLockdown() then return end
    if db.tileLayout ~= "row" then
        if not ns.ClassDisplaysOn() then return end   -- told once the tiles are on
        ns.Print(L.ROW_HINT)
    end
    db.rowHint = true
end

function I.LayoutNotice()
    local db, UI = ns.db, ns.UI
    if not (db and ns.Specs and db.layoutNotice and ns.CanRestoreLayout()) or InCombatLockdown()
        or (_G.HIVECombatWindow and _G.HIVECombatWindow:IsShown())
        or (ns.CheckWindow and ns.CheckWindow.IsShown and ns.CheckWindow.IsShown())
        or I.IsShown() or ns.unlocked or ST.placing or ST.reloading then return end
    ns.WinKit.SyncType()
    ST.port = ST.port or BuildNotice()
    local f, win = ST.port, ns.WinKit.WIN
    local scale = UI.WindowScale()
    f:SetScale(scale)
    local px = UI.PixelSize(f, scale)
    for _, edges in ipairs({ f.border, f.keep.edges, f.restore.edges, f.review.edges }) do UI.ResizeBorder(edges, px) end
    f.head:SetText(ns.Upper(L.V1_PORT_HEAD))
    f.note:SetText(L.V1_PORT_NOTE:format(L.V1_LAYOUT .. " › " .. L.TAB_POSITION))
    SizeButton(f.keep, 88, L.V1_PORT_KEEP)
    SizeButton(f.restore, 88, L.V1_RESTORE, "restore")
    SizeButton(f.review, 88, L.V1_PORT_CHECK, "move")
    local textH = ns.WinKit.TextHeight(f.note, CFG.NOTICE_W - 2 * CFG.PAD, win.BODY)
    f:SetSize(CFG.NOTICE_W, 4 * math.ceil((48 + textH + 16 + win.BTN_H + 12) / 4))
    f:Show()
    db.layoutNotice = false
end

local function Build()
    local UI, WK = ns.UI, ns.WinKit
    local C = UI.COLOR
    local f = CreateFrame("Frame", "HIVECombatIntro", UIParent)
    f:SetFrameStrata("HIGH")
    if f.SetToplevel then f:SetToplevel(true) end
    local scale = UI.WindowScale()
    f:SetScale(scale)
    local px = UI.PixelSize(f, scale)
    f:SetSize(CFG.W, 320)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
    f:SetClampedToScreen(true); f:SetMovable(true); f:EnableMouse(true)
    UI.Fill(f, "BACKGROUND", C.bg, WK.WIN.ALPHA):SetAllPoints()
    f.outline = UI.Outline(f, px)
    f:Hide()

    -- Head: the mark, and quietly at the right what the example goes by.
    local header = CreateFrame("Frame", nil, f)
    header:SetPoint("TOPLEFT"); header:SetPoint("TOPRIGHT"); header:SetHeight(CFG.HEADER_H)
    UI.MakeDraggable(header, f, { allowInCombat = false })
    WK.Brand(header, { pad = CFG.PAD })
    f.header = header
    f.close = WK.Close(header, CFG.PAD, function() f:Hide() end)
    header.context = WK.Text(header, "META", C.muted)
    header.context:SetPoint("RIGHT", f.close, "LEFT", -8, 0)

    f.head = WK.Text(f, "PAGE_TITLE", C.text)
    f.head:SetPoint("LEFT", f, "TOPLEFT", CFG.PAD, -(CFG.HEADER_H + 18))
    f.steps = {}
    f.body = WK.Body(f, "BODY", C.text)
    f.body:SetPoint("TOPLEFT", f, "TOPLEFT", CFG.PAD, -(CFG.HEADER_H + CFG.HEAD_H))
    f.note = WK.Body(f, "HINT", C.dim)
    f.note:SetPoint("TOPLEFT", f.body, "BOTTOMLEFT", 0, -8)
    f.stage = BuildStage(f)

    -- Foot, as the menu's: the version and /hc, then the ways on. One main action per step, the rest ghosts.
    local rule = UI.Fill(f, "ARTWORK", C.line)
    rule:SetHeight(px)
    rule:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", CFG.PAD, CFG.FOOTER_H)
    rule:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -CFG.PAD, CFG.FOOTER_H)
    f.footRule = rule
    f.wayIn = WK.Text(f, "META", C.muted, ns.VERSION .. " · /hc")
    f.wayIn:SetPoint("LEFT", f, "BOTTOMLEFT", CFG.PAD, CFG.FOOTER_H / 2)
    f.next = WK.Button(f, "", 96, true, function()
        if I.Page() == "reload" then I.Reload() else I.Next() end
    end, nil, px)
    f.next:SetPoint("RIGHT", f, "BOTTOMRIGHT", -CFG.PAD, CFG.FOOTER_H / 2)
    f.later = WK.Ghost(f, "", 72, function() I.Next() end, nil, px)
    f.later:SetPoint("RIGHT", f.next, "LEFT", -8, 0)
    f.open = WK.Ghost(f, "", 96, function()
        f:Hide()
        if not (_G.HIVECombatWindow and _G.HIVECombatWindow:IsShown()) then ns.ToggleOptions() end
    end, nil, px)
    f.open:SetPoint("RIGHT", f.next, "LEFT", -8, 0)
    f.unlock = WK.Ghost(f, "", 96, function() I.Place() end, L.INTRO_PLACE_TIP, px)
    f.unlock:SetPoint("RIGHT", f.open, "LEFT", -8, 0)

    local prevHide = f:GetScript("OnHide")
    f:SetScript("OnHide", function(self, ...)
        if prevHide then prevHide(self, ...) end
        if not ST.closingForFight and not ST.reloading and not ST.placing and not ST.browsing then
            ST.interrupted, ST.interruptedPage, ST.resumed, ST.quick = false, nil, false, false
            ST.dismissed = true
            MarkSeen()
        end
    end)

    f.edges = UI.Border(f, C.line, px)
    local edges = { f.edges, f.next.edges, f.later.edges, f.open.edges, f.unlock.edges }
    UI.WatchScale(function()
        local nextScale = UI.WindowScale()
        f:SetScale(nextScale)
        local nextPx = UI.PixelSize(f, nextScale)
        UI.ApplyBrand(header, nextPx)
        UI.ResizeOutline(f.outline, nextPx)
        for _, e in ipairs(edges) do UI.ResizeBorder(e, nextPx) end
        rule:SetHeight(nextPx)
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "HIVECombatIntro") end
    return f
end

-- The log's step comes and goes with the settings; the page that is up stays up while it has something to say.
local function SyncPages()
    if #ST.pages == 0 then return end
    local cur = ST.pages[ST.at]
    ST.pages, ST.at = PageList(ST.pages[1] == "done"), 1
    for i, page in ipairs(ST.pages) do if page == cur then ST.at = i end end
    if cur == "done" and ST.pages[ST.at] ~= "done" then ST.pages = { "done" } end
end

local function Render()
    local f = ST.window
    local WK = ns.WinKit
    local win = WK.WIN
    local page = ST.pages[ST.at]
    local isReload, isDone = page == "reload", page == "done"
    local last = ST.at == #ST.pages
    local due = I.ReloadDue()
    local room = CFG.W - 2 * CFG.PAD
    f.header.context:SetText(HeaderContext())
    local tour = #ST.pages > 1 and not ST.quick
    for i = 1, 3 do
        local step = f.steps[i]
        if tour then
            if not step then
                step = ns.UI.Fill(f, "ARTWORK", ns.UI.COLOR.line)
                step:SetSize(20, 4)
                step:SetPoint("RIGHT", f, "TOPRIGHT", -CFG.PAD - (3 - i) * 24, -(CFG.HEADER_H + 18))
                f.steps[i] = step
            end
            ns.UI.Paint(step, i == ST.at and ns.UI.COLOR.lit or ns.UI.COLOR.line)
        end
        if step then step:SetShown(tour) end
    end

    -- The words, and under them the example or what else the log's step has to say.
    local head, words, note
    if isReload then
        local foreign = ns.LogForeign and FOREIGN[ns.LogForeign() or ""]
        local undone, lost
        if due == "repair" and ns.LogUndone then undone, lost = ns.LogUndone() end
        head, words = L.INTRO_RELOAD_HEAD, undone and lost or L[RELOAD_WORDS[due or "known"]]
        note = foreign and L.INTRO_RELOAD_FOREIGN:format(foreign)
    elseif isDone then
        head, words = L.INTRO_END_HEAD, L.INTRO_END
    else
        head, words = L.INTRO_WELCOME, f.stage:Refresh()
    end
    f.head:SetText(ns.Upper(head))
    f.body:SetText(words)
    f.note:SetText(note or "")
    f.note:SetShown(note ~= nil)
    f.stage:ShowScene(page == "class")
    local y = CFG.HEADER_H + CFG.HEAD_H + WK.TextHeight(f.body, room, win.BODY)
    if note then y = y + 8 + WK.TextHeight(f.note, room, win.HINT) end
    if page == "class" then
        y = 4 * math.ceil((y + 12) / 4)
        f.stage:ClearAllPoints()
        f.stage:SetPoint("TOPLEFT", f, "TOPLEFT", CFG.PAD, -y)
        y = y + f.stage:GetHeight()
    end
    f:SetSize(CFG.W, 4 * math.ceil((y + 16 + CFG.FOOTER_H) / 4))

    -- Settings and Place where the intro may end: with the log's step still ahead the only way is on.
    local ends = isDone or last
    local repair = due == "repair" or due == "verbose"
    SizeButton(f.next, 96, isReload and (repair and L.LOG_HINT_REPAIR_BTN or L.LOGCOLORS_RELOAD)
        or (last and L.INTRO_DONE or L.INTRO_NEXT))
    SizeButton(f.later, 72, L.LOGCOLORS_LATER)
    SizeButton(f.open, 96, L.INTRO_SETTINGS, "settings")
    SizeButton(f.unlock, 96, L.INTRO_PLACE, "move")
    f.later:SetShown(isReload)
    f.open:SetShown(ends)
    f.unlock:SetShown(not isReload)
    f.unlock:ClearAllPoints()
    f.unlock:SetPoint("RIGHT", ends and f.open or f.next, "LEFT", -8, 0)

    if isReload and ns.db then ns.db.logColorsPrompted = true end
    -- Reaching the last step marks it seen. A single window (nothing due, or the return after the reload) waits until
    -- the player closes it, so that a fight brings it back.
    if last and #ST.pages > 1 then MarkSeen() end
end

-- ---------------------------------------------------------------------------------------------
-- Public API & lifecycle
-- ---------------------------------------------------------------------------------------------
function I.Reload()
    if InCombatLockdown() or ST.reloading or not ReloadUI or not I.ReloadDue() then return false end
    local nextPage = ST.quick and 0 or RESUME
    if ns.LogFilterRepairable and ns.RequestLogFilterRepair then
        local okR, repairable = pcall(ns.LogFilterRepairable)
        if okR and repairable == true then
            local prevPage, prevSeen = ns.db and ns.db.introPage, ns.db and ns.db.introSeen
            ST.reloading = true
            if ns.db then ns.db.introPage, ns.db.introSeen = nextPage, ST.quick end
            if ns.RequestLogFilterRepair() then return true end
            ST.reloading = false
            if ns.db then ns.db.introPage, ns.db.introSeen = prevPage, prevSeen end
            return false
        end
    end
    ST.reloading = true
    if ns.db then ns.db.introPage, ns.db.introSeen = nextPage, ST.quick end
    ReloadUI()
    return true
end

local function HideOldNotice()
    if _G.StaticPopup_Hide then pcall(_G.StaticPopup_Hide, "HIVECOMBAT_LOGCOLORS") end
end

function I.Pages() return ST.pages end
function I.Page() return ST.pages[ST.at] end

function I.Refresh()
    if InCombatLockdown() or not (ST.window and ST.window:IsShown()) then return end
    ns.WinKit.SyncType()
    SyncPages()
    Render()
end

function I.Next()
    if not ST.window or InCombatLockdown() then return end
    if ST.quick and I.Page() == "reload" then ST.window:Hide(); return end
    SyncPages()
    if ST.at >= #ST.pages then
        MarkSeen()
        ST.window:Hide()
        return
    end
    ST.at = ST.at + 1
    Render()
end

function I.Show(resume, targetPage, quick)
    if InCombatLockdown() then return false end
    if not (ns.db and ns.Specs) then return false end
    if ns.unlocked then ns.SetUnlocked(false) end
    ST.browsing, ST.deferred = false, false
    if ns.CheckWindow and ns.CheckWindow.Hide then ns.CheckWindow.Hide() end
    if _G.HIVECombatWindow and _G.HIVECombatWindow:IsShown() then _G.HIVECombatWindow:Hide() end
    I.DismissLayout(true)
    ST.reloading = false
    if not ST.interrupted then ST.quick = quick == true end
    ST.placing = false
    ns.WinKit.SyncType()
    if not ST.window then
        local ok, result = pcall(Build)
        if not ok then
            ns.lastError = ns.ErrorText(result)
            ns.NoteError("intro", result)
            return false
        end
        ST.window = result
    end
    if not resume then ST.resumed = false end
    ST.pages, ST.at = PageList(resume or targetPage == "done" and not I.ReloadDue()), 1
    if targetPage then
        for i, pg in ipairs(ST.pages) do
            if pg == targetPage then ST.at = i; break end
        end
    end
    HideOldNotice()
    Render()
    ST.window:Show()
    if ST.window.Raise then ST.window:Raise() end
    return true
end

-- While dragging, the existing unlock toolbar has the whole screen. Locking
-- reopens this page; combat can also lock the movers, so defer in that case.
function I.Place()
    if not I.IsShown() or InCombatLockdown() then return end
    ns.SetUnlocked(not ns.unlocked)
end

function I.OnLockChange()
    if ns.unlocked then
        I.DismissLayout(true)
        if I.IsShown() then
            ST.placing = true
            ST.window:Hide()
        end
        return
    end
    if ns.db and ns.db.layoutNotice then ns.After(CFG.AGAIN, I.LayoutNotice) end
    if not ST.placing then I.OnWindowClosed(); return end
    ST.placing = false
    if InCombatLockdown() then
        ST.interrupted, ST.interruptedPage = true, I.Page()
        return
    end
    if ns.CheckWindow and ns.CheckWindow.IsShown and ns.CheckWindow.IsShown() then
        ST.browsing = true
        return
    end
    Render()
    ST.window:Show()
end

function I.IsShown() return ST.window ~= nil and ST.window:IsShown() end

local function Busy()
    return ns.unlocked or ST.placing or ST.reloading or ST.browsing or I.IsShown()
        or (_G.HIVECombatWindow and _G.HIVECombatWindow:IsShown())
        or (ns.CheckWindow and ns.CheckWindow.IsShown and ns.CheckWindow.IsShown())
end

-- A paused tour owns the next step. A separate combat log notice must not
-- replace it, or re-open a welcome window the player just dismissed.
function I.CanOfferLog()
    return not (Busy() or ST.interrupted or ST.dismissed or (tonumber(Db().introPage) or 0) > 0)
end

function I.CheckLines()
    local db = ns.db or {}
    local open = I.IsShown()
    local cur = open and ST.pages and ST.pages[ST.at] and tostring(ST.pages[ST.at]) or "-"
    local key = ExampleKey()
    local on
    if key then on = TileOn(key) else on = ns.ProcCardsOn(db) end
    return {
        ("seen=%s shown=%s page=%s open=%s%s%s"):format(
            db.introSeen == true and "T" or "F",
            db.introShown == true and "T" or "F",
            tostring(db.introPage or 0),
            open and "T" or "F",
            open and (" at=" .. cur) or "",
            ST.interrupted and " int=T" or ""),
        ("example=%s on=%s log=%s short=%s place=%s"):format(key or "card", on and "T" or "F", I.ReloadDue() or "ok",
            ST.quick and "T" or "F", ST.placing and "T" or "F"),
    }
end

local function Due()
    local db = ns.db
    if not (db and ns.Specs) or InCombatLockdown() or I.IsShown() or ST.placing or ST.browsing then return end
    if db.introSeen and not ST.interrupted then return end
    local savedPage = tonumber(db.introPage) or 0
    local stepResume = savedPage >= CLASS and savedPage <= CLASS_LAST and "class" or nil
    local resume = (not stepResume) and ((savedPage >= 3 and savedPage <= RESUME) or (ST.interrupted and ST.resumed))
    if db.introShown and not ST.interrupted and not resume and not stepResume then return end
    if Busy() then ST.deferred = true; return end
    if resume then db.introPage = RESUME end
    local backTo = stepResume or (ST.interrupted and not resume and ST.interruptedPage) or nil
    if I.Show(resume, backTo) then
        ST.interrupted, ST.interruptedPage, ST.resumed = false, nil, resume
        db.introShown = true
        if resume or stepResume then db.introPage = 0 end
    end
end

-- Let another HIVE window use the screen until the player closes it.
function I.OnMenuOpen()
    I.DismissLayout(true)
    if not I.IsShown() then return end
    ST.browsing = true
    ST.window:Hide()
end

function I.OnWindowClosed()
    if ns.unlocked or InCombatLockdown() then return end
    if ST.browsing then
        ST.browsing = false
        ST.interrupted, ST.interruptedPage = true, I.Page()
        ST.deferred = true
    end
    if ST.deferred and not Busy() then
        ST.deferred = false
        ns.After(CFG.AGAIN, Due)
    end
end

function I.OnEvent(_, event)
    if not ns.Specs then return end
    if event == "PLAYER_ENTERING_WORLD" then
        -- The teardown guard only applies until we enter the world again.
        ST.reloading = false
        if ns.db and ns.db.layoutNotice then ns.After(CFG.DELAY + 0.5, I.LayoutNotice) end
        if ns.db and not ns.db.rowHint then ns.After(CFG.DELAY + 4, I.RowHint) end
        local pendingResume = ns.db and (tonumber(ns.db.introPage) or 0) > 0
        if not ns.db or not ns.db.introSeen or pendingResume then
            ns.After(pendingResume and 1.5 or CFG.DELAY, Due)
        end
    elseif event == "PLAYER_LOGOUT" then
        -- Keep the tour's exact place across both Reload-button clicks and manual /reload while open:
        -- set ST.reloading so WoW's frame teardown OnHide cannot overwrite introPage or mark seen.
        -- Another HIVE window, a mover or the delay after combat can hide
        -- this page without the player choosing to end the tour.
        if ns.db and (I.IsShown() or ST.browsing or ST.placing or ST.interrupted) then
            ST.reloading = true
            local pg = I.Page()
            if pg == "reload" and ST.quick then
                MarkSeen()
            elseif pg == "reload" then
                ns.db.introPage, ns.db.introSeen = RESUME, false
            elseif pg == "done" then
                MarkSeen()
            elseif pg then
                ns.db.introPage, ns.db.introSeen = CLASS, false
            end
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        I.DismissLayout(true)
        if ST.browsing then
            ST.browsing = false
            ST.interrupted, ST.interruptedPage = true, I.Page()
        end
        if I.IsShown() then
            ST.interrupted = true
            ST.interruptedPage = ST.pages[ST.at]
            ST.closingForFight = true
            ST.window:Hide()
            ST.closingForFight = false
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if ns.db and (ST.interrupted or not ns.db.introSeen) then ns.After(CFG.AGAIN, Due) end
        if ns.db and ns.db.layoutNotice then ns.After(CFG.AGAIN + 0.5, I.LayoutNotice) end
        if ns.db and not ns.db.rowHint then ns.After(CFG.AGAIN + 0.5, I.RowHint) end
    end
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", I.OnEvent)
I.frame = events
ns.Start({
    register = function()
        events:RegisterEvent("PLAYER_ENTERING_WORLD")
        events:RegisterEvent("PLAYER_LOGOUT")
        events:RegisterEvent("PLAYER_REGEN_DISABLED")
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return events:IsEventRegistered("PLAYER_ENTERING_WORLD") and events:IsEventRegistered("PLAYER_LOGOUT")
            and events:IsEventRegistered("PLAYER_REGEN_DISABLED") and events:IsEventRegistered("PLAYER_REGEN_ENABLED")
    end,
    world = function() I.OnEvent(events, "PLAYER_ENTERING_WORLD") end,
})
