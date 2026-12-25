-- Prot.lua: the Protection paladin.
--
-- Three things, all hanging on the talent Holy Shield (the profile's mark):
--   P1 the shield tile: Holy Shield with how long it still stands and its four charges, Holy Strike, a
--      plaque that says which of the two is due (SHIELD, STRIKE, COVERED), two dots for the Holy Strikes
--      since the last Holy Shield, Shieldsworn's spell block window at the head's right, Redoubt and
--      Reckoning drawn by the game itself.
--   P2 the taunt tile: Judgement, which taunts while Seal of Fury is up, and Swift Judgement beside it;
--      red for an off-tank; a TAUNT card (Missed, Dodged, Parried) when the player's own Judgement did not land.
--   P3 reminders: NO RIGHTEOUS FURY as a fight starts and after a death, RIGHTEOUS FURY n MIN before a
--      pull, LOW MANA through the game's own curve.
--
-- What the client gives in a fight, and where that is known from:
--   * the player's own casts (UNIT_SPELLCAST_SUCCEEDED, spell ID of the rank cast): plain (measured, NyteLyte combat
--     probe #2, Lightbound). Holy Shield, Holy Strike, the seals, Judgement and
--     Righteous Fury are taken from them. A cast event of an ID that is no listed rank counts only where
--     its name is that of a listed rank and the player has the spell (IsPlayerSpell): a proc that
--     carries the spell's name (as Seal of Command's 20424 does, Events.lua SealHit) is none.
--   * cooldowns: isActive plain, the time only as a duration object for the game's sweep (Specs.lua
--     S.Ready and S.Sweep, as Hammer.lua measured them).
--   * UNIT_COMBAT on the player: the flags BLOCK and BLOCK_REDUCED plain, 0.2-0.9 s late (measured);
--     the amount is never looked at. Holy Shield's charges are counted from them: four less every block
--     since the cast, at most four (wowsims/forever 2bdcfc4 sim/paladin/holy_shield.go#L18: 4 charges,
--     10 s, 10 s cooldown). Holy Strike under Shieldsworn takes none (talents_protection.go#L317).
--   * the player's buffs: secret in a fight (measured, NyteLyte, build 69977). Redoubt (20128) and Reckoning
--     (1326084) are therefore only drawn, by the game's aura container (Twist.lua's way: AddAuraSlot,
--     SetApplicationBar); nothing here reads them. Righteous Fury is read out of combat only, as Events.lua
--     reads the blessings (C_UnitAuras.GetAuraDataBySpellName), and its later state comes from casts and death.
--   * mana: secret, even out of combat (measured, charles-hood build 70338). UnitPowerPercent with a curve gives
--     the curve's value, which SetAlpha takes as a secret (UnitDocumentation.lua: UnitPowerPercent,
--     SecretWhenCurveSecret; SimpleRegionAPIDocumentation.lua: SetAlpha, SecretArguments
--     "AllowedWhenTainted"; wow-ui-source 3d8abb1). The value is handed on and never compared.
--   * the player's own combat log lines by their HIVE colour (Specs.lua, OnLine): a Judgement that did not
--     land is a spell miss line in the frame of its cast (Detect.lua: "Judgement's own hit comes in the frame
--     of its cast"). What else of the player's could stand in that frame keeps the card away.
--
-- Nothing secret is compared, added or kept. Frames and the game's aura containers are made out of
-- combat only; in a fight only the addon's own frames are shown, hidden and written to.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain = ns.Plain
local L = ns.L

local P = {}
ns.Prot = P

-- ---------------------------------------------------------------------------------------------
-- Measures and times.
-- ---------------------------------------------------------------------------------------------
local C = {
    BLOCK_LAG_MIN = 0.15, -- a block's report comes 0.2-0.9 s late (measured): sooner after a cast
    BLOCK_LAG_MAX = 0.9,  -- it was a hit from before it; up to 0.9 s it may be either
    HS_TIME = 10,         -- Holy Shield stands this long from its cast (holy_shield.go)
    HS_CHARGES = 4,       -- ... for this many blocks
    HS_RECAST = 9,        -- its cooldown is 10 s: a "cast" sooner than this after the last is its own proc
    STRIKE_CD = 10,       -- Holy Strike's cooldown (patch notes)
    STRIKE_CD_SW = 6,     -- ... with Shieldsworn (talents_protection.go#L317)
    BLOCK_TIME = 6,       -- Shieldsworn's spell block window from each Holy Strike
    SEAL_TIME = 30,       -- a seal runs this long from its cast (Detect.lua SEAL_TIME)
    FURY_AURA_LAG = 0.3,  -- Seal of Fury's aura may follow its cast by a moment
    SEAL_SLACK = 0.1,
    JUDGE_CD = 10, SWIFT_CD = 60,
    CONS_TIME = 8.5,      -- Consecration's ticks run 8 s from its cast (consecration.go#L37), and a little
    RF_TIME = 1800,       -- Righteous Fury: 30 min (spells_auto_gen.go#L21809)
    RF_AURA_LAG = 0.3,    -- Righteous Fury's aura may follow its cast by a moment (as FURY_AURA_LAG)
    RF_RETRY = 0.5,       -- one OOC retry when auras or spell names are not settled yet at zone/combat end
    TAUNT_TAIL = 0.25,    -- a Judgement's result line: in its frame, or this soon after (Detect.lua TYPED_TAIL 0.23)
    TAUNT_LEAD = 0.3,     -- another own cast this soon before it may still have its line in that frame
    SAME_FRAME = 0.01,
    TICK = 0.1,
    RF_AGAIN = 10,        -- the minutes before a pull are looked at again this often while they show
    -- The card's measures (Specs.lua, S.CARD); the fields beside it share one black line (GAP).
    H = S.CARD.H, ICON_W = S.CARD.W, FIELD = S.CARD.FIELD, GAP = -1,
    SEAL_W = S.CARD.FIELD,
    BLOCK_W = 23,            -- its part of the head: the shield, 10 wide, and one figure
    -- Figures on the fields as large as the twist tile's (its seconds, Twist.lua M.TIME_SIZE) and every tile's stacks.
    TIME_SIZE = 16, STACK_SIZE = S.TILE.STACK_SIZE or 16,
    LABEL_H = S.TILE.LABEL_H, LABEL_SIZE = S.TILE.LABEL_SIZE,
}
C.BODY_W = S.CARD.T
-- The taunt tile, smaller than the shield tile: Judgement and Swift Judgement side by side, both 28, under one head; without Swift
-- Judgement the one a little wider, so that TAUNTS has its room.
C.TAUNT_F = 28
C.TAUNT_W, C.TAUNT_ONE, C.TAUNT_H = 2 * C.TAUNT_F, 48, C.TAUNT_F + S.CARD.H - S.CARD.FIELD

-- The tokens (UI.COLOR, UI.SIGNAL), the old values where UI.lua is missing.
local UI = ns.UI
local INK = S.INK   -- a notice's ground, obsidian (UI.COLOR.ink; its fallback in Specs.lua)
local BLUE = UI and UI.SIGNAL and UI.SIGNAL.guard.line or { 0.30, 0.64, 1.00 }       -- spell block: the guard signal
local SIGN_OFF = { { 0.42, 0.45, 0.52 }, { 0.30, 0.33, 0.39 } }   -- its sign while none runs
local BLUE_TEXT = UI and UI.SIGNAL and UI.SIGNAL.guard.text or { 0.62, 0.84, 1.00 }  -- the low mana notice
local CARD_EMBER = (ns.UI and ns.UI.COLOR and ns.UI.COLOR.cardEmber) or { 1.000, 0.420, 0.478 }   -- the one card ember

-- The buffs of every seal, every rank (as Twist.lua's SEAL_FAMILIES, which is local there): the seal
-- field draws whichever is up, and a cast of any other seal than Fury ends Fury's taunt.
local SEAL_FAMILIES = {
    { 20154, 21084, 20287, 20288, 20289, 20290, 20291, 20292, 20293 },   -- Righteousness
    { 20375, 20915, 20918, 20919, 20920 },                               -- Command
    S.RANKS.sealOfFury,                                                  -- Fury
    { 20164 },                                                           -- Justice
    { 20165, 20347, 20348, 20349 },                                      -- Light
    { 20166, 20356, 20357 },                                             -- Wisdom
    { 21082, 20162, 20305, 20306, 20307, 20308 },                        -- Crusader
    { 407798 },                                                          -- Martyrdom
}
-- Judgement of Fury's own spells by rank, and its taunt: should the
-- client send a cast event for them, it is the Judgement's, no other spell of the frame.
local JUDGEMENT_OF_FURY = { 1311650, 1311655, 20183, 20411, 20412, 20413, 20414, 20232 }
-- Consecration by rank (consecration.go): while its ticks run, a miss in Judgement's frame may be theirs.
local CONSECRATION = { 26573, 20116, 20922, 20923, 20924 }
-- Friendly/self-only Paladin casts that never produce a hostile miss line: explicit Seal buff casts
-- (by exact ID only, so Seal of Command's proc 20424 stays hostile) plus Blessings/Hands/Auras/Dispels/Heals.
local HARMLESS = { ids = {}, bases = {
    4987, 1152, 1044, 1022, 6940, 19740, 19742, 20217, 25782, 25894, 25898,
    20911, 25899, 1038, 25895, 635, 19750, 633, 465, 7294, 19746, 19876, 19888, 19891, 20218,
} }
for _, family in ipairs(SEAL_FAMILIES) do
    if type(family) == "table" then
        for _, sid in ipairs(family) do HARMLESS.ids[sid] = true end
    end
end
for _, sid in ipairs(HARMLESS.bases) do HARMLESS.ids[sid] = true end
-- The results of a ranged attack that did not land: the taunt did not take. A spell's resist, immune,
-- absorb, block, evade or reflect is not counted: a tick or a Holy Shield hit in the same frame would
-- read the same, and an immune or evading enemy is no reason to judge again.
local MISSED = { MISS = true, DODGE = true, PARRY = true, DEFLECT = true }

-- ---------------------------------------------------------------------------------------------
-- Texts (Specs.lua, S.Text). The words on plaques, warnings and cards stay English in every language.
-- ---------------------------------------------------------------------------------------------
S.Text({
    PAGE_PROT = { "Protection", "Schutz" },
    SEC_PROT = { "Paladin · Protection", "Paladin · Schutz" },
    PAGE_SUB_PROT = { "Shield, taunts and warnings", "Schild, Spott und Warnungen" },
    SEC_PROT_SHIELD = { "Shield Tile", "Schild-Kachel" },
    SEC_PROT_TAUNT = { "Taunt", "Spott" },
    SEC_PROT_REMIND = { "Warnings", "Warnungen" },
    PROT_SHIELD = { "Shield Tile", "Schild-Kachel" },
    PROT_SHIELD_TIP = {
        "Holy Shield with time left and blocks. With Shieldsworn it also tells you when to use Holy Strike.",
        "Heiliger Schild mit Restzeit und Blocks. Mit Shieldsworn siehst du auch, wann Holy Strike dran ist.",
    },
    PROT_STRIKES = { "Holy Strikes per Shield", "Holy Strikes pro Schild" },
    PROT_STRIKES_HINT = { "", "" },
    PROT_STRIKES_TIP = {
        "Auto fits in two with Shieldsworn, otherwise one.",
        "Auto nimmt zwei mit Shieldsworn, sonst einen.",
    },
    PROT_AUTO = { "Auto", "Auto" },
    PROT_CHARGES = { "Block Charges", "Blockladungen" },
    PROT_CHARGES_TIP = {
        "In the icon's corner. WoW can be up to a second late here.",
        "In der Ecke des Symbols. WoW hängt hier manchmal bis zu einer Sekunde nach.",
    },
    PROT_AURAS = { "Redoubt & Reckoning", "Redoubt & Reckoning" },
    PROT_AURAS_TIP = {
        "Stacks next to the shield tile, Reckoning from 2 up.",
        "Stapel neben der Schild-Kachel, Reckoning ab 2.",
    },
    PROT_BLOCK = { "Spell Block", "Zauberblock" },
    PROT_BLOCK_TIP = {
        "A bar for the 6 seconds after Holy Strike in which Shieldsworn blocks spells.",
        "Ein Balken für die 6 Sekunden nach Holy Strike, in denen Shieldsworn Zauber blockt.",
    },
    PROT_TAUNT = { "Taunt Tile", "Spott-Kachel" },
    PROT_TAUNT_TIP = {
        "TAUNT when Judgement would taunt with Seal of Fury.",
        "TAUNT, wenn Judgement mit Seal of Fury spotten würde.",
    },
    PROT_SWIFT = { "Swift Judgement", "Swift Judgement" },
    PROT_SWIFT_TIP = { "Your backup taunt, next to Judgement.", "Dein Reserve-Spott, direkt neben Judgement." },
    PROT_OFFTANK = { "I'm the Off-Tank", "Ich bin Off-Tank" },
    PROT_OFFTANK_HINT = { "", "" },
    PROT_OFFTANK_TIP = {
        "A red TAUNTS while Seal of Fury is up, so you don't take the boss off the main tank.",
        "Ein rotes TAUNTS, solange Seal of Fury läuft, damit du dem Maintank nicht den Boss wegspottest.",
    },
    PROT_CARD = { "Failed Taunts", "Verfehlter Spott" },
    PROT_CARD_TIP = {
        "A card with the reason when Judgement misses under Seal of Fury. Needs the HIVE combat log.",
        "Eine Karte mit dem Grund, wenn Judgement unter Seal of Fury danebengeht. Braucht den HIVE-Kampflog.",
    },
    PROT_LOOSE_TIP = {
        "A small ! on enemies that left you for someone else. In groups without tank roles it can mark the other "
            .. "tank's targets too.",
        "Ein kleines ! an Gegnern, die von dir zu jemand anderem gelaufen sind. Ohne Tankrollen trifft es auch mal "
            .. "Ziele vom zweiten Tank.",
    },
    PROT_NO_RF = { "No Righteous Fury", "Kein Righteous Fury" },
    PROT_NO_RF_TIP = {
        "In combat, in dungeons and raids, after a res and with an enemy targeted.",
        "Im Kampf, in Dungeons und Raids, nach dem Wiederbeleben und mit einem Gegner im Ziel.",
    },
    PROT_SHIELD_WARN = { "No Shield", "Kein Schild" },
    PROT_SHIELD_WARN_TIP = {
        "When you fight as Protection without a shield.",
        "Wenn du als Schutz ohne Schild kämpfst.",
    },
    PROT_RF_MIN = { "Righteous Fury below", "Righteous Fury unter" },
    PROT_RF_MIN_TIP = {
        "Warns before the pull when it's about to run out. 0 turns it off.",
        "Warnt vor dem Pull, wenn es bald ausläuft. 0 schaltet die Warnung aus.",
    },
    PROT_MANA = { "Low Mana below", "Wenig Mana unter" },
    PROT_MANA_TIP = {
        "LOW MANA in combat. 0% turns it off, 25% is a good start.",
        "LOW MANA im Kampf. 0 % schaltet die Warnung aus, 25 % sind ein guter Anfang.",
    },
    PROT_MINUTES = { "%d min", "%d min" },
    PROT_ON = { "On", "An" },
    PROT_OFF = { "Off", "Aus" },
    PROT_SHIELD_ANCHOR = { "Shield Tile", "Schild-Kachel" },
    PROT_TAUNT_ANCHOR = { "Taunt Tile", "Spott-Kachel" },
    PROT_MANA_ANCHOR = { "Low Mana", "Wenig Mana" },
    SND_SHIELD_DOWN = { "Shield Down", "Schild weg" },
    SND_SHIELD_DOWN_TIP = { "When Holy Shield ends in combat.", "Wenn Heiliger Schild im Kampf endet." },
    SND_TAUNT_MISSED = { "Failed Taunts", "Verfehlter Spott" },
    SND_TAUNT_MISSED_TIP = { "", "" },
})

-- ---------------------------------------------------------------------------------------------
-- The module.
-- ---------------------------------------------------------------------------------------------
local EVENTS = { UNIT_SPELLCAST_SUCCEEDED = true, UNIT_COMBAT = true, SPELL_UPDATE_COOLDOWN = true, UNIT_AURA = true,
    PLAYER_ENTERING_WORLD = true, ZONE_CHANGED_NEW_AREA = true, LOADING_SCREEN_DISABLED = true, PLAYER_MOUNT_DISPLAY_CHANGED = true,
    PLAYER_DEAD = true, PLAYER_ALIVE = true, PLAYER_UNGHOST = true,
    PLAYER_TARGET_CHANGED = true, UNIT_POWER_FREQUENT = true, PLAYER_EQUIPMENT_CHANGED = true }

local m = S.Module({
    key = "prot",
    classes = { PALADIN = true },
    tile = true,
    hints = true,
    events = EVENTS,
    defaults = {
        protShield = "auto", protStrikes = "auto", protCharges = true, protAuras = true, protBlock = true,
        protTaunt = "auto", protSwift = true, protOffTank = false, protTauntCard = true, protLoose = true,
        protThreatWarn = true, protShieldWarn = true,
        -- LOW MANA off on a new installation until probe 7 is seen in a fight, as MARK.
        protNoRF = true, protRFMin = 5, protLowMana = 0,
    },
})
P.module = m
S.Want(EVENTS)
S.Watch("holyShield", C.HS_TIME)
S.Watch("holyStrike", C.STRIKE_CD)
S.Watch("judgement", C.JUDGE_CD).offGCD = true
S.Watch("swiftJudgement", C.SWIFT_CD).offGCD = true

S.SoundRow({ key = "sndShieldDown", label = "SND_SHIELD_DOWN", tip = "SND_SHIELD_DOWN_TIP", group = "paladin", section = "SEC_PROT" })
S.SoundRow({ key = "sndTauntMissed", label = "SND_TAUNT_MISSED", tip = "SND_TAUNT_MISSED_TIP", group = "paladin", section = "SEC_PROT" })
S.SoundRow({ key = "sndThreatWarn", label = "TANK_SND_THREAT", tip = "TANK_SND_THREAT_TIP", group = "paladin", section = "SEC_PROT" })

local function Db() return ns.db or {} end

-- Consistent Auto / On / Off tile mode (legacy true -> "auto", false -> "off").
local function TileMode(v)
    if v == false or v == "off" then return "off" end
    if v == "on" then return "on" end
    return "auto"
end

-- The profile: a paladin with Holy Shield learned (nil, unreadable, counts as not).
local function Active()
    return S.Active(m) and S.talent.holyShield == true
end
P.Active = Active

local function HasShieldsworn()
    return S.talent.shieldsworn == true
end
P.HasShieldsworn = HasShieldsworn

local function TileWanted(option)
    if not S.Active(m) then return false end
    local db = ns.db
    local v = db and db[option]
    if v == false or v == "off" then return false end
    return v == "on" or S.talent.holyShield == true
end
local function ShieldOn() return ns.ClassDisplaysOn() and TileWanted("protShield") end
local function TauntOn() return ns.ClassDisplaysOn() and TileWanted("protTaunt") end
P.ShieldOn = ShieldOn
-- The independent NO SEAL reminder uses the configured build even while tiles are paused.
P.TilesOn = function() return TileWanted("protShield") or TileWanted("protTaunt") end

-- ---------------------------------------------------------------------------------------------
-- Ranks: the lists of Specs.lua by ID; another rank by its name only where the player has that spell.
-- ---------------------------------------------------------------------------------------------
local function Listed(list, id)
    for i = 1, #list do if list[i] == id then return true end end
    return false
end

local function Knows(id)
    local f = _G.IsPlayerSpell
    if type(f) ~= "function" then return false end
    local ok, known = pcall(f, id)
    return ok and Plain(known) and known == true
end

-- A cast of a rank of S.RANKS[key].
local function Own(key, id)
    if not S.Is(key, id) then return false end
    if Listed(S.RANKS[key], id) then return true end
    return Knows(id)
end

-- A cast of a rank of a list of this file's: by ID, or by its first rank's name where the player has it.
local listName = {}
local function OwnOf(list, id)
    if not (Plain(id) and type(id) == "number") then return false end
    if Listed(list, id) then return true end
    local name = S.SpellName(id)
    if not name then return false end
    local own = listName[list]
    if not own then
        own = S.SpellName(list[1])
        listName[list] = own
    end
    return own ~= nil and name == own and Knows(id)
end

local function Texture(id)
    local get = C_Spell and C_Spell.GetSpellTexture
    if not (id and type(get) == "function") then return nil end
    local ok, texture = pcall(get, id)
    return ok and texture or nil
end

-- ---------------------------------------------------------------------------------------------
-- State, from the player's own casts and blocks: plain times and counts of the addon's own.
-- ---------------------------------------------------------------------------------------------
local st = {
    hs = { at = nil, blocks = 0, maybe = 0, sounded = false, rank = nil, echoes = 0 },
    strikes = 0, strikeAt = nil, strikeRank = nil,
    furyAt = nil, furyRank = nil, sealRank = nil,
    judgeRank = nil, consAt = nil,
    casts = {}, results = {}, guid = {},
    rf = nil, rfUntil = nil, rfAt = nil, rfWhy = "unread", died = false, rfRezPending = false,
    tile = "-", taunt = "-", block = "-",
    lowMana = "off",
}
P.state = st

local function Now() return ns.Now() end

local function ShieldUp(now)
    local hs = st.hs
    if not hs.at or now - hs.at >= C.HS_TIME then return false end
    -- The fourth block ends the shield, the bars shown or not (else, with them off, STRIKE stands on a shield four
    -- blocks have spent).
    if hs.blocks >= C.HS_CHARGES then return false end
    return true
end

local function Target()
    local v = Db().protStrikes
    if v == 1 or v == 2 then return v end
    return S.Has("shieldsworn") and 2 or 1
end

local function StrikeCD() return S.Has("shieldsworn") and C.STRIKE_CD_SW or C.STRIKE_CD end

local function FuryUp(now)
    return st.furyAt ~= nil and now - st.furyAt < C.SEAL_TIME + C.SEAL_SLACK
end
P.FuryUp = function() return FuryUp(Now()) end

-- How many Holy Strikes a Holy Shield cast now would still hold, where two are aimed at (protStrikes 2 or Shieldsworn):
-- 2 or 1; nil where it cannot be told (one strike aimed at, Holy Strike's cooldown unknown). The cast's global cooldown
-- comes first, the second strike one cooldown after the first, both before the shield's end with a little room.
C.GCD, C.FIT_ROOM = 1.5, 0.5
function P.StrikesFit(now)
    if not HasShieldsworn() or Target() < 2 then return nil end
    local ready = S.Ready("holyStrike")
    local inSecs
    if ready == "ready" then
        inSecs = 0
    elseif st.strikeAt then
        inSecs = math.max(0, st.strikeAt + StrikeCD() - now)
    else
        return nil
    end
    local first = math.max(C.GCD, inSecs)
    return (first + StrikeCD() <= C.HS_TIME - C.FIT_ROOM) and 2 or 1
end

-- What there is to do now: word, palette, the field to light ("hs", "strike" or nil).
local SHIELD_SEC, STRIKE_SEC = {}, {}
for i = 1, 20 do
    SHIELD_SEC[i] = "SHIELD " .. i
    STRIKE_SEC[i] = "STRIKE " .. i
end
-- What the head says of it, nothing twice: with a field for Holy Strike it speaks of Holy Shield alone, "SHIELD" while that is to be
-- cast. While the shield stands the head is the spell block's (nil), without that part a green SHIELD. Seconds stand in the field they
-- are of, and charges that are not known as "?" where their count does.
local function HeadSays(face, word, palette)
    if not face.hasStrike then return word, palette end
    if word:find("^SHIELD") and word ~= "SHIELD ?" then return "SHIELD", palette end
    if face.blockPart then return nil, "wait" end
    return "SHIELD", word == "SHIELD ?" and "wait" or "run"
end

local function ShieldState(now, preHsReady, preHsUsable, preStrikeReady, preStrikeUsable)
    local hs = st.hs
    -- Without the hits on the player heard, the charges cannot be counted: no advice that hangs on them
    -- (with UNIT_COMBAT refused, STRIKE would stand on a shield that four blocks had spent).
    if hs.at and now - hs.at < C.HS_TIME and S.registered.UNIT_COMBAT ~= true then
        return "SHIELD ?", "wait", nil, "SHIELD ?"
    end
    -- Charges unknown since an unread hit: no advice until the next cast tells again.
    if hs.unsure and hs.at and now - hs.at < C.HS_TIME then return "SHIELD ?", "wait", nil, "SHIELD ?" end
    -- Blocks reported just after the cast may have been hits from before it: where they decide whether the last
    -- charge is gone, no advice.
    if ShieldUp(now) and hs.maybe > 0 and hs.blocks + hs.maybe >= C.HS_CHARGES then return "SHIELD ?", "wait", nil, "SHIELD ?" end
    if not ShieldUp(now) then
        -- No shield on the arm, or none readable: Holy Shield cannot be cast, no gold frame; nor
        -- without the mana for it (an empty bar after a Consecration pull).
        if S.ShieldOn() ~= true then return "SHIELD", "wait", nil, "SHIELD" end
        local ready = preHsReady
        if ready == nil then ready = S.Ready("holyShield") end
        if ready == "ready" then
            local usable = preHsUsable
            if usable == nil then usable = S.Usable("holyShield") == true end
            if not usable then return "SHIELD", "wait", nil, "SHIELD" end
            -- Whether a shield cast now still holds two Holy Strikes, marked for the moment it is pressed: SHIELD x2
            -- in gold where both fit, SHIELD in amber where only one will, the plain SHIELD where Holy Strike's time
            -- is unknown.
            -- Pressing it stays right either way; the tile only tells the timing.
            local fits = P.StrikesFit(now)
            if fits == 2 then return "SHIELD x2", "twist", "hs", "SHIELD x2" end
            if fits == 1 then return "SHIELD", "amber", "hs", "SHIELD" end
            return "SHIELD", "twist", "hs", "SHIELD"
        end
        if ready == "cooling" and hs.at then
            local left = math.ceil(hs.at + C.HS_TIME - now)
            if left > 0 then return SHIELD_SEC[left] or ("SHIELD " .. left), "wait", nil, "SHIELD" end
        end
        return "SHIELD", "wait", nil, "SHIELD"
    end
    -- Without Shieldsworn, Holy Strike has no 6 s cooldown or shield/spell-block synergy (e.g. 0/21/30):
    -- stay compact on Holy Shield alone (hollow emerald SHIELD while active, like Warrior's Shield Block).
    if not HasShieldsworn() then return "SHIELD", "run", nil, "SHIELD_UP" end
    if st.strikes >= Target() then return "COVERED", "run", nil, "COVERED" end
    local ready = preStrikeReady
    if ready == nil then ready = S.Ready("holyStrike") end
    local usable = preStrikeUsable
    if usable == nil then usable = (ready == "ready" and S.Usable("holyStrike") == true) end
    if ready == "ready" and usable then return "STRIKE", "twist", "strike", "STRIKE" end
    local readyAt = st.strikeAt and st.strikeAt + StrikeCD()
    if readyAt and readyAt >= hs.at + C.HS_TIME then return "COVERED", "run", nil, "COVERED" end
    if readyAt and readyAt > now then
        local left = math.ceil(readyAt - now)
        return STRIKE_SEC[left] or ("STRIKE " .. left), "wait", nil, "STRIKE"
    end
    return "STRIKE", "wait", nil, "STRIKE"
end
P.ShieldState = function()
    local word, palette, lit = ShieldState(Now())
    return word, palette, lit
end

-- ---------------------------------------------------------------------------------------------
-- The faces: built once each, for the real tiles and for samples. Plain frames of the addon's own.
-- ---------------------------------------------------------------------------------------------
local function Kit() return S.Kit() end

local function Solid(parent, layer, color, alpha)
    local t = parent:CreateTexture(nil, layer)
    t:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    return t
end

local function Text(parent, size, color, flags)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    ns.SetFont(fs, size, flags or "OUTLINE")
    fs:SetTextColor(color[1], color[2], color[3])
    return fs
end

-- The card's head in each colour it can take, one shown at a time.
local function Heads(parent, palettes)
    local kit = Kit()
    local set = { plates = {} }
    for _, name in ipairs(palettes) do
        local plate, text = S.Head(parent, kit.PLAQUES[name], "")
        plate:SetFrameLevel(parent:GetFrameLevel() + 6)
        plate:Hide()
        set.plates[name] = { plate = plate, text = text }
    end
    function set.Show(word, palette)
        if set.activePalette == palette and set.activeWord == word then return end
        for name, p in pairs(set.plates) do
            if name == palette then
                if p.word ~= word then
                    p.text:SetText(word)
                    if kit.FitPlaque then kit.FitPlaque(p.text) end
                    p.word = word
                end
                p.plate:Show()
            else
                p.plate:Hide()
            end
        end
        set.activePalette, set.activeWord = palette, word
    end
    return set
end

local function Glow(field)
    local _, pick = S.CardLights(field)
    pick("none", "gold")
    return pick
end
-- The spell block's sign: a shield of 10 by 11, lit from the left. Drawn from whole points, those on its edge as strong as it covers
-- them: the spell's own icon is a blur at that size.
local function ShieldSign(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(10, 11)
    local parts = {}
    local function Part(left, x, y, w, h, alpha)
        local p = Kit().Solid(f, "ARTWORK", { 1, 1, 1 })
        p:SetDrawLayer("ARTWORK", 6)
        p:SetSize(w, h)
        p:SetPoint(left and "TOPRIGHT" or "TOPLEFT", f, "TOP", left and -x or x, -y)
        parts[#parts + 1] = { p, left, alpha }
    end
    for _, left in ipairs({ true, false }) do
        Part(left, 0, 0, 5, 4, 1)
        for y = 4, 10 do
            -- Half its width in the middle of this row, straight above and running to a point at the foot.
            local half = 5 * (1 - ((y - 3.5) / 7) ^ 1.8)
            local whole = math.floor(half)
            if whole > 0 then Part(left, 0, y, whole, 1, 1) end
            if half - whole > 0.05 then Part(left, whole, y, 1, 1, half - whole) end
        end
    end
    function f.Paint(light, dark)
        for _, part in ipairs(parts) do
            local c = part[2] and light or dark
            part[1]:SetVertexColor(c[1], c[2], c[3], part[3])
        end
    end
    return f
end

-- One field flush beside another at the foot. side: which side of `to` it stands at.
local function Beside(part, side, to, gap)
    if side == "left" then part:SetPoint("BOTTOMRIGHT", to, "BOTTOMLEFT", -gap, 0)
    else part:SetPoint("BOTTOMLEFT", to, "BOTTOMRIGHT", gap, 0) end
end

-- The shield tile's face, the card (Specs.lua), as wide on either side: [Reckoning] [seal] [Holy Shield under the head]
-- [Holy Strike] [Redoubt], the outer two gray until they are up, with unlearned fields left transparent. The head is Shieldsworn's spell block while the shield stands.
-- Holy Shield's charges are a count in the picture's corner, from 1, its time stands in the middle; the Holy Strikes since the
-- shield are marks at its foot.
local ProtVengeanceWant   -- defined below with FlowLayout helpers; reused by ShieldFace:Lay()
-- Redoubt's place, not beside Vengeance where Reckoning has none at the other side: the row then is Retribution's, the seal |
-- the card | Vengeance, instead of one with an empty field.
local function RedoubtWanted(mode)
    return S.Has("redoubt") and (S.Has("reckoning") or not ProtVengeanceWant(mode))
end
local JoinReckoning       -- the game's own field of it, one piece with what stands beside it

local function ShieldFace(parent, sealParent, isPageSample)
    local kit = Kit()
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(C.BODY_W, C.H)
    local face = { frame = f, isPageSample = isPageSample == true }
    face.card = S.CardFrame(f)
    face.hs = S.Field(f, C.FIELD, "holyShield", S.CARD.TIME)
    S.CardShape(face.hs, face.card)
    -- One figure on Holy Shield: the shield's own seconds. The game's cooldown figure stood beside it, nearly the same
    -- ("7 7"); its sweep stays, and the head says SHIELD n once the shield is gone.
    if face.hs.cooldown and face.hs.cooldown.SetHideCountdownNumbers then pcall(face.hs.cooldown.SetHideCountdownNumbers, face.hs.cooldown, true) end
    face.strike = S.Field(f, C.FIELD, "holyStrike")
    S.CardShape(face.strike)
    face.charges = S.FieldCount(face.hs)
    face.hsTime = S.FieldTime(face.hs)
    face.hsGlow, face.strikeGlow = Glow(face.hs), Glow(face.strike)
    face.plaque = Heads(f, { "twist", "wait", "run", "amber" })
    -- The Holy Strikes since the last shield: one or two marks, as many as aimed at, emerald as they are done.
    face.marks = S.CardMarks(face.hs, 2, 2)
    function face.SetDots(n, done)
        local marks = face.marks
        if not marks then return end
        n = math.max(1, math.min(2, n or 1))
        done = done or 0
        if face.marksFor == n and face.done == done then return end
        if face.marksFor ~= n then
            marks:LayMarks(n)
            face.marksFor = n
        end
        marks:FillMarks(done, "run")
        face.done = done
    end

    -- Shieldsworn's spell block window: the whole head while the shield stands, a part at its right while SHIELD is to be said.
    -- While the window runs its ground is sky, with the shield, the whole seconds and a line under the whole head that runs
    -- out; else the shield stands there gray.
    local part = CreateFrame("Frame", nil, f)
    part:SetSize(S.CARD.W, S.CARD.HEAD)
    S.PlacePlaque(part, f)
    part:SetFrameLevel(f:GetFrameLevel() + 7)   -- over the heads
    local function Piece(sub, color, w, h, point, x, y)
        local p = kit.Solid(part, "ARTWORK", color)
        p:SetDrawLayer("ARTWORK", sub)
        p:SetSize(w, h)
        p:SetPoint(point, part, point, x, y)
        return p
    end
    local white, high = { 1, 1, 1 }, S.CARD.HEAD - 2
    local off, on = Piece(4, white, C.BLOCK_W, high, "TOPRIGHT", -1, -1), Piece(4, white, C.BLOCK_W, high, "TOPRIGHT", -1, -1)
    kit.Blend(off, kit.TRACK, kit.RAISED)
    kit.Blend(on, { BLUE[1] * 0.28, BLUE[2] * 0.28, BLUE[3] * 0.34 }, { BLUE[1] * 0.42, BLUE[2] * 0.42, BLUE[3] * 0.50 })
    local shine = Piece(5, white, C.BLOCK_W, 1, "TOPRIGHT", -1, -1)
    shine:SetAlpha(kit.LIGHT)
    local edge = Piece(5, { 0, 0, 0 }, 1, high, "TOPRIGHT", -1 - C.BLOCK_W, -1)
    local corner = Piece(7, { 0, 0, 0 }, 1, 1, "TOPLEFT", 1, -1)
    -- The frame round the card runs over this part too; at the corner its cut.
    part.rim = { Piece(6, white, C.BLOCK_W, 1, "TOPRIGHT", -1, -1), Piece(6, white, 1, high + 1, "TOPRIGHT", -1, -1) }
    Piece(7, { 0, 0, 0 }, 1, 1, "TOPRIGHT", -1, -1)
    local icon = ShieldSign(part)
    Piece(5, { 0, 0, 0 }, S.CARD.W - 4, 2, "BOTTOM", 0, 1):SetAlpha(0.6)
    local foot = CreateFrame("StatusBar", nil, part)
    foot:SetPoint("BOTTOMLEFT", 2, 1)
    foot:SetPoint("BOTTOMRIGHT", -2, 1)
    foot:SetHeight(2)
    foot:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    foot:SetStatusBarColor(BLUE[1], BLUE[2], BLUE[3])
    foot:SetMinMaxValues(0, C.BLOCK_TIME)
    local secs = Text(part, S.CARD.SIZE, BLUE_TEXT, "")
    for _, line in ipairs(part.rim) do line:Hide() end
    part.on, part.off, part.icon, part.foot, part.secs = on, off, icon, foot, secs
    face.block = part
    -- left: the window's seconds, nil where none runs. The figure anew only as a whole second turns.
    function face.SetBlock(left)
        local running, whole = left ~= nil, face.headWord == nil
        if face.blockOn ~= running or face.blockWhole ~= whole then
            face.blockOn, face.blockWhole = running, whole
            local w = whole and S.CARD.W - 2 or C.BLOCK_W
            on:SetWidth(w); off:SetWidth(w); shine:SetWidth(w)
            edge:SetShown(not whole); corner:SetShown(whole)
            on:SetShown(running); off:SetShown(not running)
            foot:SetShown(running)
            icon.Paint(running and BLUE_TEXT or SIGN_OFF[1], running and BLUE or SIGN_OFF[2])
            -- Sign and figure, or the sign alone, in the middle of the part, on whole points.
            local mid = whole and -20 or 0
            icon:ClearAllPoints()
            icon:SetPoint("RIGHT", part, "RIGHT", mid + (running and -13 or -8), 1)
            secs:ClearAllPoints()
            secs:SetPoint("CENTER", part, "RIGHT", mid - 8 + kit.TEXT_NUDGE, kit.TEXT_DROP)
        end
        if running then foot:SetValue(left) end
        local n = running and math.max(0, math.ceil(left)) or nil
        if face.blockSecs ~= n then face.blockSecs = n; secs:SetText(n or "") end
    end
    face.SetBlock(nil)
    -- The head: its word (HeadSays), and the spell block beside it or in its place.
    function face.SetHead(word, palette, left)
        local says, tone = HeadSays(face, word, palette)
        face.headWord = says
        face.plaque.Show(says or "", tone)
        face.SetBlock(left)
        face.FrameBlock()
    end
    -- The frame's colour there: the head's own (gold on SHIELD), none on a head without one.
    function face.FrameBlock()
        local rim = face.plaque.activePalette and rawget(face.plaque.plates[face.plaque.activePalette].plate, "hpCardRim")
        for _, line in ipairs(part.rim) do
            line:SetShown(rim ~= nil and rim.on == true)
            if rim and rim.on then line:SetVertexColor(rim.c[1], rim.c[2], rim.c[3]) end
        end
    end

    -- Beside it: the seal, Redoubt and Reckoning. Holders of the addon's
    -- own; what is in them is a sample's or the game's (Natives). On the live tile the seal
    -- holder is parented directly to the shield anchor (sealParent) so an active seal stays
    -- visible out of combat while the combat-only shield tile body fades to alpha 0.
    face.seal = CreateFrame("Frame", nil, sealParent or f)
    face.seal:SetSize(C.SEAL_W, C.FIELD)
    -- In-combat NO SEAL warning right behind the native seal container (matching Twist.lua's seal.warn):
    -- hidden out of combat and while unlocked; in combat an active seal's opaque native button covers it
    -- completely, and when the seal expires or is missing at pull the gray one in red shines through at once.
    if sealParent and kit.MissingSeal then
        local warn = CreateFrame("Frame", nil, face.seal)
        warn:SetAllPoints(face.seal)
        warn:SetSize(C.SEAL_W, C.FIELD)
        warn:SetFrameLevel(face.seal:GetFrameLevel() + 1)
        kit.MissingSeal(warn, 20423)
        warn:Hide()
        face.sealWarn = warn
    end
    -- Redoubt and Vengeance (on Prot/Ret hybrids) at one side of the shield tile, Reckoning at the other.
    -- On live tiles with Forever's FlowLayout + AddAuraGroup, face.auraFlow hosts the first two
    -- in one container so empty groups take 0 px (Vengeance sits flush against what is there
    -- whenever Redoubt is down and slides cleanly outwards when Redoubt procs).
    -- face.redoubt serves unlock/options samples and the no-FlowLayout fallback.
    face.redoubt = CreateFrame("Frame", nil, f)
    face.redoubt:SetSize(C.FIELD, C.FIELD)
    face.reck = CreateFrame("Frame", nil, f)
    face.reck:SetSize(C.FIELD, C.FIELD)
    if sealParent then
        -- Their places, gray until the game draws the buff over them, as Vengeance's beside the twist tile.
        face.places = { redoubt = S.Field(f, C.FIELD), veng = S.Field(f, C.FIELD), reck = S.Field(f, C.FIELD) }
        for _, key in ipairs({ "redoubt", "veng", "reck" }) do
            S.CardShape(face.places[key])
            S.Lit(face.places[key], false)
        end
        local flowHost = CreateFrame("Frame", nil, f, "DisableUntrustedLayoutScriptsTemplate")
        flowHost:SetSize(1, C.FIELD)
        flowHost:Show()
        face.auraFlow = flowHost
    end
    face.kit = kit
    -- Respects tileSideDock (balanced/right: seal left, auras right; left: mirrored; free: independent anchor)
    -- with fixed Redoubt -> Vengeance order matching the live FlowLayout.
    function face.Lay()
        -- Show the full kit to players browsing another build. A Holy Shield player sees their own layout.
        local sw = HasShieldsworn() or (face.isPageSample and not S.Has("holyShield"))
        face.hasStrike = sw
        local side = S.CardRoom()
        -- The card on the anchor's middle, so on the class's main axis, whatever stands beside it.
        local w = S.CARD.W + 2 * (C.FIELD + side)
        face.anchorWidth = w
        f:SetSize(w, C.H)
        face.strike:SetShown(sw)
        if not sw then face.strikeGlow("none", "gold") end
        if face.marks then face.marks.On(sw) end
        local db = Db()
        local aurasOn = face.isPageSample or db.protAuras ~= false
        local redoubtShow = aurasOn and (face.isPageSample or RedoubtWanted())
        local reckShow = aurasOn and ((face.isPageSample and sw) or (not face.isPageSample and S.Has("reckoning")))
        local activeList, inactiveList = {}, {}
        if redoubtShow then activeList[#activeList + 1] = face.redoubt else inactiveList[#inactiveList + 1] = face.redoubt end
        if reckShow then activeList[#activeList + 1] = face.reck else inactiveList[#inactiveList + 1] = face.reck end
        face.auraCount = #activeList
        local first = activeList[1] or inactiveList[1]
        local second = activeList[2] or (activeList[1] and inactiveList[1]) or inactiveList[2]
        local mode = S.SideDockMode("protAurasDock")
        if face.aurasAnchor and not face.auraFlow then
            -- Vengeance can be between the two shields. Give each visible shield a hit area
            -- of its own for the same group, leaving the middle clickable independently.
            local a = face.aurasAnchor
            a.sideTarget, a.sideSecond = activeList[1], activeList[2]
            a.w = #activeList > 1 and C.FIELD * 2 + C.GAP or C.FIELD
            if a.frame then a.frame:SetWidth(a.w) end
        end
        face.seal:ClearAllPoints()
        first:ClearAllPoints()
        second:ClearAllPoints()
        if face.auraFlow then face.auraFlow:ClearAllPoints() end
        -- The spell block's part of the head, and the words in the middle of what it leaves.
        local blockPart = sw and db.protBlock ~= false
        face.blockPart = blockPart
        face.block:SetShown(blockPart)
        for _, head in pairs(face.plaque.plates) do
            head.text:SetPoint("CENTER", head.plate, "CENTER", kit.TEXT_NUDGE - (blockPart and (C.BLOCK_W + 1) / 2 or 0), kit.TEXT_DROP)
            head.text.hpRoom = S.CARD.W - 2 - (blockPart and C.BLOCK_W + 1 or 0)
        end
        local sealSide = "left"
        if mode == "left" or (mode == "free" and face.aurasAnchor and S.SideDockMode("retShockVeng") == "left") then sealSide = "right" end
        local sealOn = face.isPageSample or face.sealShown ~= false and (P.SealShown == nil or P.SealShown())
        -- The seal at one side, Holy Strike at the other. Without a seal here Holy Strike and Redoubt share the two sides.
        local aurasSide = mode == "left" and "left" or "right"
        local strikeSide = sealOn and (sealSide == "left" and "right" or "left") or (aurasSide == "left" and "right" or "left")
        face.strikeSide = sw and strikeSide or nil
        if sw then
            face.strike:ClearAllPoints()
            Beside(face.strike, strikeSide, face.card, side)
        end
        Beside(face.seal, sealSide, face.card, side)
        -- What stands at that side of the card already.
        local function At(at) return sealOn and sealSide == at and face.seal or sw and strikeSide == at and face.strike or nil end
        face.innerAt = { left = At("left") ~= nil, right = At("right") ~= nil }
        local docked = not (mode == "free" and face.aurasAnchor)
        local vengShow = face.places ~= nil and ProtVengeanceWant(mode)
        face.vengLaid = ProtVengeanceWant() == true
        -- Beside each other the game moves Vengeance into Redoubt's place while that is down: both places plain then, so that
        -- Vengeance does not stand there twice.
        for key, spell in pairs(face.places and { redoubt = 20128, veng = 20050, reck = 20177 } or {}) do
            local pic = face.places[key].icon
            if key ~= "reck" and vengShow and redoubtShow then
                S.PictureDone(pic)
                pic:SetColorTexture(1, 1, 1, 1)
                if ns.UI and ns.UI.Blend then ns.UI.Blend(pic, kit.TRACK, kit.RAISED) end
            elseif key == "veng" then
                pic:SetTexture(S.VENGEANCE_ART)
            else
                S.Picture(pic, spell)
            end
        end
        for key, shown in pairs({ redoubt = redoubtShow, veng = vengShow, reck = reckShow }) do
            if face.places then face.places[key]:SetShown(docked and shown == true) end
        end
        if not docked then
            local holder = S.AnchorFrame(face.aurasAnchor)
            first:SetPoint("LEFT", holder, "LEFT", 0, 0)
            second:SetPoint("LEFT", first, "RIGHT", C.GAP, 0)
            if face.auraFlow then face.auraFlow:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0) end
        else
            local function Outer(aura, at)
                local to = At(at)
                Beside(aura, at, to or face.card, side)
            end
            Outer(face.redoubt, aurasSide)
            Outer(face.reck, aurasSide == "left" and "right" or "left")
            if face.auraFlow then Outer(face.auraFlow, aurasSide) end
            if face.places then
                face.places.redoubt:ClearAllPoints()
                face.places.reck:ClearAllPoints()
                Outer(face.places.redoubt, aurasSide)
                Outer(face.places.reck, aurasSide == "left" and "right" or "left")
                -- Vengeance outside Redoubt, or in its place where that is not learned (as the flow lays them out).
                face.places.veng:ClearAllPoints()
                Beside(face.places.veng, aurasSide, redoubtShow and face.places.redoubt or At(aurasSide) or face.card, side)
            end
        end
        -- Keep the two wings equal for layout only. The movable Vengeance preview is a separate
        -- frame at this very position; an opaque spacer would cover its icon but not its text.
        local row = { left = { At("left") or nil }, right = { At("right") or nil } }
        if docked and redoubtShow then table.insert(row[aurasSide], face.redoubt) end
        if docked and vengShow then table.insert(row[aurasSide], face.places.veng) end
        if docked and reckShow then table.insert(row[aurasSide == "left" and "right" or "left"], face.reck) end
        S.CardFill(face, f, row.left, row.right)
        for at, list in pairs(row) do
            for i, blank in ipairs(list) do
                if rawget(blank, "hpBlank") then
                    blank:ClearAllPoints()
                    Beside(blank, at, list[i - 1] or face.card, side)
                    blank:SetAlpha(0)
                end
            end
        end
        local flush = side < 0 and sealOn
        kit.Join(face.strike.hpCell, face.strike, side < 0 and (strikeSide == "left" and "right" or "left") or nil)
        S.CardSeam(face.card, "LEFT", flush and sealSide == "left")
        S.CardSeam(face.card, "RIGHT", flush and sealSide == "right")
        for key, place in pairs(face.places or {}) do
            local at = (key ~= "reck") == (aurasSide == "left") and "right" or "left"
            kit.Join(place.hpCell, place, side < 0 and at or nil, true)
        end
        if face.auraJoin then face.auraJoin(aurasSide) end
        if face.auraFlow then JoinReckoning(aurasSide) end
        face.width = w
        S.SyncCardRims()
        return face.anchorWidth
    end
    face.Lay()
    return face
end

-- The seal field's face: the seal's icon and its seconds on it, as Twist.lua's label.
local function SealFace(parent)
    Kit().Cell(parent)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.15, 0.85, 0.15, 0.85)
    if ns.UI and ns.UI.IconVignette then ns.UI.IconVignette(parent, icon, 1) end
    -- The seconds in the middle, by the figures' own middle (UI.FigureDrop).
    local time = Text(parent, S.CARD.TIME, { 1, 1, 1 })
    time:SetPoint("CENTER", parent, "CENTER", 0, ns.UI and ns.UI.FigureDrop and ns.UI.FigureDrop(S.CARD.TIME) or 0)
    time:SetJustifyH("CENTER")
    return icon, time
end

-- Redoubt's and Reckoning's face: the key line round the icon (cut to 0.15-0.85). Their stacks stand in the corner chip
-- at the foot's right: a native stack from 2 (S.NativeCount, the game
-- hides its figure at 1), set where the game's button is made (Natives); a sample's chip of its own.
local function ReckFace(parent)
    local cell = Kit().Cell(parent)
    parent.hpCardW = C.FIELD
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.15, 0.85, 0.15, 0.85)
    if ns.UI and ns.UI.IconVignette then ns.UI.IconVignette(parent, icon, 1) end
    return icon, cell
end

-- A sample's stack in its corner chip (UI.CountChip), or the figure alone where UI.lua is missing.
local function SampleCount(parent, n)
    if ns.UI and ns.UI.CountChip then
        local chip = ns.UI.CountChip(parent, { field = parent, up = S.CARD.COUNT, plain = true })
        S.CardCount(chip)
        chip:SetCount(n)
        return chip.text, chip
    end
    local count = Text(parent, C.STACK_SIZE, { 1, 1, 1 })
    count:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -2, 2)
    count:SetText(tostring(n))
    return count
end

-- The taunt tile's face, a small card: Judgement and Swift Judgement, equal, under one TAUNT (gold: ready; under the off-tank's
-- TAUNTS an ember frame; slate: it does not taunt now). The frame is Judgement's alone, as the word is.
local function TauntFace(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(C.TAUNT_W, C.TAUNT_H)
    local face = { frame = f, card = S.CardFrame(f, C.TAUNT_W, C.TAUNT_F) }
    face.judge, face.swift = S.Field(f, C.TAUNT_F, "judgement"), S.Field(f, C.TAUNT_F, "swiftJudgement")
    S.CardShape(face.judge, nil, C.TAUNT_F)
    S.CardShape(face.swift, nil, C.TAUNT_F)
    face.glow = Glow(face.judge)
    face.label = Heads(f, { "twist", "warn", "wait" })
    -- Out of a fight, or while it is unlocked: which of the two there are.
    function face.Lay()
        local two = face.swiftOn ~= false
        -- Apart only for the game's own glow, which reaches out of its field.
        local room = S.CardRoom() < 0 and C.GAP or 2 * math.ceil(S.GlowRoom(C.TAUNT_F) / 2)
        local w = two and 2 * C.TAUNT_F + room or C.TAUNT_ONE
        -- Two fields with one line between them are an odd number wide: held at the left of an even frame, on whole pixels.
        f:SetSize(w + w % 2, C.TAUNT_H)
        S.CardWide(f, face.card, w)
        face.card:ClearAllPoints()
        face.card:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        for _, head in pairs(face.label.plates) do
            head.plate:ClearAllPoints()
            head.plate:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        end
        face.swift:SetShown(two)
        S.CardShape(face.judge, not two and face.card or nil, C.TAUNT_F)
        for i, field in ipairs({ face.judge, face.swift }) do
            local cell = field.hpCell
            -- Their black is the card's, and its cut corners at the foot.
            cell.ground:Hide(); cell.sides:Hide()
            if two then
                field:ClearAllPoints()
                field:SetPoint(i == 1 and "BOTTOMLEFT" or "BOTTOMRIGHT", face.card, i == 1 and "BOTTOMLEFT" or "BOTTOMRIGHT", 0, 0)
                for n, dot in ipairs(cell.dots) do dot:SetShown(n == i + 2) end
            end
        end
        for _, head in pairs(face.label.plates) do Kit().FitPlaque(head.text) end
        face.width, face.two = w + w % 2, two
        return face.width
    end
    face.Lay()
    return face
end

-- ---------------------------------------------------------------------------------------------
-- The game's own drawing: the seal, Redoubt and Reckoning in aura containers on the player, made out
-- of combat once and never touched again (Twist.lua, NewContainer; Blizzard_CustomAuraContainer).
-- ---------------------------------------------------------------------------------------------
local function AurasClosed()
    if S.Locked() then return true end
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
P.AurasClosed = AurasClosed

local function SecondsFormatter()
    if not (C_StringUtil and C_StringUtil.CreateNumericRuleFormatter) then return nil end
    local ok, formatter = pcall(C_StringUtil.CreateNumericRuleFormatter)
    if not ok or not formatter then return nil end
    if not pcall(formatter.SetBreakpoints, formatter, { { threshold = 0, step = 1, format = "%d" } }) then return nil end
    return formatter
end

local function Container(holder, ids, init)
    local set = {}
    for _, id in ipairs(ids) do set[id] = true end
    local container = CreateFrame("AuraContainer", nil, holder, "CustomAuraContainerTemplate")
    container:SetAllPoints(holder)
    container:SetFrameLevel(holder:GetFrameLevel() + 2)
    container:SetEnabled(false)
    container:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None)
    container:AddAuraSlot("Aura", "HELPFUL", {
        candidateFilters = { includeSpellIDs = set },
        initializeFrame = function(button)
            button:SetFrameLevel(container:GetFrameLevel() + 1)
            button:SetAllPoints(container)
            button:EnableMouse(false)
            init(button)
        end,
    })
    container:SetUnit("player")
    container:SetEnabled(true)
    container:SetShown(true)
    return container
end

-- A container the game took is kept and never made again; one it refused is tried again a few times only: the
-- game's frames cannot be taken back, and every try left one behind (OnProfile runs on every SPELLS_CHANGED, so a
-- client that refuses them would gather a container per spellbook change).
local NATIVE_TRIES = 5
local natives = { built = false, why = "not yet", tries = 0 }

local function FlowSupport(mode)
    local util = _G.AnchorUtil
    local axis = util and util.FlowLayoutAxis and util.FlowLayoutAxis.Horizontal
    local flow = util and util.FlowDirection
    if not (axis and flow and flow.Right and flow.Down) then return nil end
    if mode == "left" then
        if not flow.Left then return nil end
        return axis, flow.Left, flow.Down, "TOPRIGHT"
    end
    return axis, flow.Right, flow.Down, "TOPLEFT"
end

local function SetOf(ids)
    local set = {}
    if ids then for _, id in ipairs(ids) do set[id] = true end end
    return set
end

ProtVengeanceWant = function(mode)
    if (mode or S.SideDockMode("protAurasDock")) == "free" or S.SideDockMode("retShockVeng") == "free" then return false end
    if not TileWanted("protShield") then return false end
    -- Mirror RetShock.VengeanceHost priority: RetShock tile and Unsealed Wrath Twist tile take precedence
    -- over Prot even when a Ret player manually forces protShield = "on".
    if ns.TwistOn and ns.TwistOn() then return false end
    if ns.RetShock and type(ns.RetShock.TileOn) == "function" and ns.RetShock.TileOn() then return false end
    return ns.RetShock ~= nil and type(ns.RetShock.VengeanceConfigured) == "function"
        and ns.RetShock.VengeanceConfigured() == true
end

local function SyncFlowFacesAlign(align)
    if natives.flowAlign == align then return end
    natives.flowAlign = align
    if not natives.flowFaces then return end
    for i = 1, #natives.flowFaces do
        local entry = natives.flowFaces[i]
        entry.frame:ClearAllPoints()
        entry.frame:SetPoint(align, entry.parent, align, 0, 0)
        if entry.cell then pcall(Kit().Join, entry.cell, entry.frame, align == "TOPRIGHT" and "right" or "left", true) end
    end
end

-- Redoubt's own container only where the flow is not, Reckoning's always.
local function SyncOwnContainers(wantRedoubt)
    if S.Locked() then return end
    local on = TileWanted("protShield") and Db().protAuras ~= false
    for key, want in pairs({ redoubt = wantRedoubt and on, reck = on }) do
        local c = natives[key]
        if c then
            pcall(c.SetEnabled, c, want)
            pcall(c.SetShown, c, want)
        end
    end
end

-- aurasSide: Redoubt's; Reckoning stands at the other, so its neighbour is at this one.
JoinReckoning = function(aurasSide)
    natives.reckSide = aurasSide or natives.reckSide or "right"
    local at = S.CardRoom() < 0 and S.SideDockMode("protAurasDock") ~= "free" and natives.reckSide or "none"
    if not natives.reckJoin or natives.reckAt == at or S.Locked() then return end
    if pcall(Kit().Join, natives.reckJoin[1], natives.reckJoin[2], at ~= "none" and at or nil, true) then natives.reckAt = at end
end

local function SyncAuraFlow()
    local box = natives.auraFlow
    if not box or S.Locked() then return end
    local mode = S.SideDockMode("protAurasDock")
    local axis, hDir, vDir, align = FlowSupport(mode)
    local active = axis ~= nil
    natives.flowActive = active
    if not active then
        if natives.flowEnabled ~= false then
            pcall(box.SetEnabled, box, false)
            pcall(box.Hide, box)
            natives.flowEnabled = false
        end
        SyncOwnContainers(true)
        return
    end
    SyncOwnContainers(false)
    if natives.flowDir ~= align then
        pcall(box.SetFlowLayoutAxis, box, axis)
        pcall(box.SetFlowLayoutAnchorPoint, box, align)
        pcall(box.SetFlowLayoutGrowthDirection, box, hDir, vDir)
        box:ClearAllPoints()
        box:SetPoint(align, natives.auraFlowHost, align, 0, 0)
        natives.flowDir = align
        SyncFlowFacesAlign(align)
    end
    local db = Db()
    -- Keep native stacks current behind the hidden shield row during a pause.
    local aurasOn = TileWanted("protShield") and db.protAuras ~= false
    local wantRedoubt = aurasOn and RedoubtWanted(mode)
    local wantVeng = ProtVengeanceWant(mode)
    local en = natives.flowGroupEn
    if type(box.SetAuraGroupEnabled) == "function" then
        if en.redoubt ~= wantRedoubt then
            local ok, res = pcall(box.SetAuraGroupEnabled, box, "ProtRedoubt", wantRedoubt)
            if ok and res ~= false then en.redoubt = wantRedoubt end
        end
        if en.veng ~= wantVeng then
            local ok, res = pcall(box.SetAuraGroupEnabled, box, "ProtVengeance", wantVeng)
            if ok and res ~= false then en.veng = wantVeng end
        end
    end
    local any = wantRedoubt or wantVeng
    if natives.flowEnabled ~= any then
        local okE, resE = pcall(box.SetEnabled, box, any)
        pcall(box.SetShown, box, any)
        if okE and resE ~= false then natives.flowEnabled = any end
    end
end

local function BuildAuraFlow(host)
    if natives.auraFlow then return true end
    if natives.flowFailed or not host then return false end
    local mode = S.SideDockMode("protAurasDock")
    local axis, hDir, vDir, align = FlowSupport(mode)
    if not axis then return false end
    local box
    local ok = pcall(function()
        box = CreateFrame("AuraContainer", nil, host, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        if type(box.AddAuraGroup) ~= "function" or type(box.SetFlowLayoutAxis) ~= "function" then
            error("no flow api", 0)
        end
        if box:SetUnit("player") == false then error("unit refused", 0) end
        box:SetFrameLevel(host:GetFrameLevel() + 2)
        box:SetEnabled(false)
        if CustomAuraContainerAuraProcessingPolicy and box.SetAuraProcessingPolicy then
            box:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None)
        end
        box:SetFlowLayoutAxis(axis)
        box:SetFlowLayoutAnchorPoint(align)
        box:SetFlowLayoutGrowthDirection(hDir, vDir)
        box:SetSize(1, C.FIELD)
        box:SetPoint(align, host, align, 0, 0)
        local step = C.FIELD + C.GAP
        local rIdx, vIdx = 1, 2
        local faces, rFaces, vFaces = {}, {}, {}
        local function RegFace(list, f, parent, cell)
            faces[#faces + 1] = { frame = f, parent = parent, cell = cell }
            if cell then Kit().Join(cell, f, (natives.flowAlign or align) == "TOPRIGHT" and "right" or "left", true) end
            list[#list + 1] = f
        end
        local addedR = box:AddAuraGroup("ProtRedoubt", "HELPFUL", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = SetOf(S.RANKS.redoubtBuff) },
            layout = { elementWidth = step, elementHeight = C.FIELD, elementSpacing = 0, groupSpacing = 0, layoutIndex = rIdx },
            initializeFrame = function(b)
                b:SetFrameLevel(box:GetFrameLevel() + 1)
                b:SetSize(step, C.FIELD)
                b:EnableMouse(false)
                local curAlign = natives.flowAlign or align
                local obj = S.TimedStackFace(b, { size = C.FIELD, align = curAlign, foot = true, clockAbove = true })
                local chip, _, took = S.BindTimedStack(b, obj, { min = 1, max = 5 })
                RegFace(rFaces, obj.frame, b, obj.cell)
                natives.redoubtChip = chip and (took and "native" or "refused") or "none"
            end,
        })
        if addedR == false then error("redoubt group refused", 0) end
        local addedV = box:AddAuraGroup("ProtVengeance", "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = SetOf(S.RANKS.vengeanceBuff) },
            layout = { elementWidth = step, elementHeight = C.FIELD, elementSpacing = 0, groupSpacing = 0, layoutIndex = vIdx },
            initializeFrame = function(b)
                b:SetFrameLevel(box:GetFrameLevel() + 1)
                b:SetSize(step, C.FIELD)
                b:EnableMouse(false)
                local curAlign = natives.flowAlign or align
                local obj = S.TimedStackFace(b, { size = C.FIELD, align = curAlign, foot = true, clockAbove = true, art = S.VENGEANCE_ART })
                local chip, _, took = S.BindTimedStack(b, obj, { min = 1, max = 5 })
                RegFace(vFaces, obj.frame, b, obj.cell)
                natives.vengChip = chip and (took and "native" or "refused") or "none"
            end,
        })
        if addedV == false then error("vengeance group refused", 0) end
        natives.auraFlow = box
        natives.auraFlowHost = host
        natives.flowAlign = align
        natives.flowDir = align
        natives.flowFaces = faces
        natives.flowRedoubtFaces = rFaces
        natives.flowVengFaces = vFaces
        natives.flowGroupEn = {}
        natives.flowVengGroup = true
    end)
    if not ok then
        if box then pcall(box.SetEnabled, box, false); pcall(box.Hide, box) end
        natives.flowFailed = true
        return false
    end
    SyncAuraFlow()
    return true
end

local function Natives(face)
    if natives.built then
        SyncAuraFlow()
        if natives.auraFlow and natives.flowActive == false and not natives.redoubt then
            -- Fallback if switched to a dock mode without FlowDirection support (e.g. left without flow.Left).
            natives.built = false
        elseif not natives.auraFlow and not natives.flowFailed and face and face.auraFlow and FlowSupport(S.SideDockMode("protAurasDock")) then
            -- Upgrade from an earlier fallback (e.g. started in left dock without flow.Left) once FlowLayout is available.
            natives.built = false
        else
            return true
        end
    end
    if not face then natives.why = "no tile"; return false end
    if natives.tries >= NATIVE_TRIES then return false end
    if AurasClosed() then natives.why = "auras closed"; return false end
    natives.tries = natives.tries + 1
    local ok, err = pcall(function()
        if not (C_AddOns and C_AddOns.LoadAddOn) then error("C_AddOns is missing") end
        if not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
            local loaded, reason = C_AddOns.LoadAddOn("Blizzard_AuraContainer")
            if not loaded then error("Blizzard_AuraContainer: " .. tostring(reason)) end
        end
        local formatter = SecondsFormatter()
        local seals = {}
        for _, family in ipairs(SEAL_FAMILIES) do for _, id in ipairs(family) do seals[#seals + 1] = id end end
        natives.seal = natives.seal or Container(face.seal, seals, function(button)
            local icon, time = SealFace(button)
            button:SetIcon(icon)
            if not (formatter and pcall(button.SetDurationText, button, time, { textFormatter = formatter })) then
                button:SetDurationText(time, {})
            end
        end)
        local flowOk = face.auraFlow and BuildAuraFlow(face.auraFlow) and natives.flowActive == true
        if not flowOk then
            natives.redoubt = natives.redoubt or Container(face.redoubt, S.RANKS.redoubtBuff, function(button)
                if S.TimedStackFace and S.BindTimedStack then
                    local obj = S.TimedStackFace(button, { size = C.FIELD, fillParent = true, foot = true, clockAbove = true })
                    local chip, _, took = S.BindTimedStack(button, obj, { min = 1, max = 5 })
                    natives.redoubtChip = chip and (took and "native" or "refused") or "none"
                else
                    local icon = ReckFace(button)
                    button:SetIcon(icon)
                    local chip, _, took = S.NativeCount(button, button, { min = 1, max = 5 })
                    natives.redoubtChip = chip and (took and "native" or "refused") or "none"
                end
            end)
        end
        natives.reck = natives.reck or Container(face.reck, S.RANKS.reckoningBuff, function(button)
            -- The gate: a bar with nothing to draw, which the game shows from two stacks on; the face is
            -- its child and shows with it (Twist.lua, the ready face). Its stacks in the corner chip on the same gate.
            local gate = CreateFrame("StatusBar", nil, button)
            gate:SetAllPoints(button)
            local icon, cell = ReckFace(gate)
            natives.reckJoin = { cell, gate }
            JoinReckoning()
            button:SetIcon(icon)
            local count
            if ns.UI and ns.UI.CountChip then
                local chip = ns.UI.CountChip(gate, { field = gate, up = S.CARD.COUNT, plain = true })
                count = S.CardCount(chip).text
                natives.reckChip = "native"
            else
                count = Text(gate, C.STACK_SIZE, { 1, 1, 1 })
                count:SetPoint("BOTTOMRIGHT", gate, "BOTTOMRIGHT", -2, 2)
            end
            if not pcall(button.SetApplicationCount, button, count, {}) then button:SetApplicationCount(count) end
            button:SetApplicationBar(gate, { minApplications = 2, maxApplications = 4 })
        end)
    end)
    if ok then
        natives.built, natives.why = true, nil
        S.Probe(2, "?", "built, drawn unread")
    else
        natives.why = tostring(err):sub(1, 40)
        S.Probe(2, "no", natives.why)
    end
    return ok
end
P.NATIVE_TRIES = NATIVE_TRIES

-- True when Prot's shared FlowLayout AuraContainer is actively hosting Vengeance (so RetShock keeps its
-- standalone HIVECombatRetVengeance container off and never draws a duplicate Vengeance icon).
function P.VengeanceHosted()
    return natives.auraFlow ~= nil
        and natives.flowActive == true
        and natives.flowVengGroup == true
        and natives.flowEnabled == true
        and (not natives.flowGroupEn or natives.flowGroupEn.veng ~= false)
        and ProtVengeanceWant()
end

-- ---------------------------------------------------------------------------------------------
-- The tiles: movable anchors, the real faces in them, a sample while unlocked.
-- ---------------------------------------------------------------------------------------------
local shieldAnchor = S.Anchor("protShield", L.PROT_SHIELD_ANCHOR, 0, -205, C.BODY_W, C.H)
shieldAnchor.module = m
shieldAnchor.enabled = function() return ShieldOn() end
-- Side dock geometry for Vengeance (RetShock.lua) on offensive Prot/Ret builds such as 0/21/30:
-- returns the visible shield face, the gap past preceding side-aura slots, and the dock mode.
-- Matches live FlowLayout order (Redoubt -> Vengeance). Last: "left" or "right" where the seal or Holy Strike stands there.
function P.VengeanceDock(forUnlock)
    if not ShieldOn() then return nil end
    local shield = (forUnlock and P.unlocked.shield) or P.tiles.shield
    local f = shield and shield.frame or S.AnchorFrame(shieldAnchor)
    local side = S.CardRoom()
    local mode = S.SideDockMode("protAurasDock")
    local count = 0
    if mode ~= "free" and Db().protAuras ~= false then
        if RedoubtWanted(mode) then count = count + 1 end
    end
    local extra = count > 0 and (count * (C.FIELD + C.GAP)) or 0
    local at = mode == "left" and "left" or "right"
    return f, side + extra, mode, shield and shield.innerAt and shield.innerAt[at] and at or nil
end
local tauntAnchor = S.Anchor("protTaunt", L.PROT_TAUNT_ANCHOR, 0, -275, C.TAUNT_W, C.TAUNT_H)
tauntAnchor.module = m
tauntAnchor.enabled = function() return TauntOn() end
local manaAnchor = S.Anchor("protMana", L.PROT_MANA_ANCHOR, 200, -215, 104, 24)   -- LOW MANA: a notice, 24 high
manaAnchor.module = m
manaAnchor.scaleKey = "warningScale"
local function ManaShare()
    local db = Db()
    return db.combatWarnings ~= false and tonumber(db.protLowMana) or 0
end
manaAnchor.enabled = function() return Active() and ManaShare() > 0 end
local aurasAnchor = S.SideAnchor("protAurasDock", L.ANCHOR_SIDE_PROTAURAS or "Redoubt & Reckoning", 150, -205, C.FIELD * 2 + C.GAP, C.FIELD, m, function()
    return ShieldOn() and Db().protAuras ~= false and (S.Has("redoubt") or S.Has("reckoning"))
end)
aurasAnchor.topExtra = function() return S.CARD.HEAD end
P.aurasAnchor = aurasAnchor
local holyAnchor = S.SideAnchor("holySpellsDock", L.ANCHOR_SIDE_HOLY or "Holy spells", 150, -275, C.FIELD * 3 + 6, C.FIELD, m, function()
    return ns.sealClass == true and ns.Hammer.SampleWidth() > 0
end)
P.holyAnchor = holyAnchor

S.RegisterTileOrder({
    key = "holy", class = "PALADIN", labelKey = "TILE_ORDER_HOLY", default = { "hammer", "exorcism", "holyWrath" },
    items = {
        { key = "hammer",    label = "Hammer",     de = "Hammer",          icon = 24275 },
        { key = "exorcism",  label = "Exorcism",   de = "Exorzismus",      icon = 879 },
        { key = "holyWrath", label = "Holy Wrath", de = "Heiliger Zorn",   icon = 2812 },
    },
})

local tiles = {}   -- shield, taunt: the real faces; samples while unlocked
P.tiles = tiles
local unlocked = { on = {} }
P.unlocked = unlocked

function P.SyncVengeanceHost()
    if S.Locked() then return end
    SyncAuraFlow()
end

-- Real visibility of the Prot-hosted Vengeance flow face for /hc check (reflects mid-combat option alpha).
function P.VengeanceVisible()
    if not (P.VengeanceHosted() and tiles.shieldShown == true) then return false end
    local faces = natives.flowVengFaces
    if faces and faces[1] then
        local okA, alpha = pcall(faces[1].GetAlpha, faces[1])
        if okA and Plain(alpha) and type(alpha) == "number" then return alpha > 0 end
    end
    return true
end

local Update, NoRF   -- defined below

-- The tiles laid out anew for the chosen highlight (S.GlowRoom), their anchors as wide as they now are.
function P.Relay()
    for kind, anchor in pairs({ shield = shieldAnchor, taunt = tauntAnchor }) do
        local face = tiles[kind]
        if face then
            anchor.w = face.Lay()
            if kind == "shield" then
                anchor.moverTarget = face.frame
                anchor.rightExtra = face.width - anchor.w
            end
            if anchor.frame then anchor.frame:SetSize(anchor.w, anchor.h) end
        end
    end
    for _, kind in ipairs({ "shield", "taunt" }) do
        local face = unlocked[kind]
        if face then
            face.Lay()
            if face.Refresh then face.Refresh() end
            if face.host then face.host:SetSize(face.anchorWidth or face.width, C.H) end
        end
    end
    if not S.Locked() then
        SyncAuraFlow()
        if ns.RetShock and ns.RetShock.PlaceVengeance then
            pcall(ns.RetShock.PlaceVengeance)
        end
    end
end

local function Build()
    if tiles.shield then return end
    local f = S.AnchorFrame(shieldAnchor)
    S.Visible(f, false)   -- unseen until it is built: a build that breaks off leaves no black field
    tiles.shield = ShieldFace(f, f)
    tiles.shield.aurasAnchor = aurasAnchor
    tiles.shield.frame:SetPoint("LEFT", f, "LEFT", 0, 0)
    local t = S.AnchorFrame(tauntAnchor)
    S.Visible(t, false)
    tiles.taunt = TauntFace(t)
    tiles.taunt.frame:SetAllPoints(t)
    P.Relay()
    -- Shown from the start at alpha 0 (S.Visible): the shield tile holds the game's containers.
    f:Show(); f:SetAlpha(0); t:Show(); t:SetAlpha(0)
    P.frames = { tiles.shield.frame, tiles.shield.seal, tiles.taunt.frame, f, t }
    -- The countdowns between events: a dedicated driver frame, hidden out of combat so alpha-0 aura
    -- holders burn zero FPS when idle.
    local driver = CreateFrame("Frame")
    driver:Hide()
    tiles.driver = driver
    P.driver = driver
    local elapsed = 0
    driver:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + (tonumber(dt) or 0)
        if elapsed < C.TICK then return end
        if elapsed < 0.2 then
            local running = false
            if st.hs.at or st.strikeAt then
                local now = Now()
                running = ShieldUp(now) or (st.strikeAt ~= nil and now - st.strikeAt < 12)
            end
            if not running then return end
        end
        elapsed = 0
        if not (S.inCombat or unlocked.on.shield or unlocked.on.taunt) then
            driver:Hide()
            return
        end
        -- A fault in the ticker is kept for /hc check, the next tick tries again.
        local ok, err = pcall(Update)
        if not ok then P.Fault("tick", err) end
    end)
end

-- The sample laid into an unlocked anchor: the faces with fixed values (PaintSample).
local PaintShieldSample, PaintTauntSample
local function Sample(anchor, kind)
    local f = S.AnchorFrame(anchor)
    if not unlocked[kind] then
        local face = kind == "shield" and ShieldFace(f) or TauntFace(f)
        face.host = f
        if kind == "shield" then
            face.frame:SetPoint("LEFT", f, "LEFT", 0, 0)
            face.aurasAnchor = aurasAnchor
            face.Lay()
        else
            face.frame:SetAllPoints(f)
        end
        f:SetSize(face.anchorWidth or face.width, C.H)
        if kind == "shield" then PaintShieldSample(face) else PaintTauntSample(face) end
        unlocked[kind] = face
    elseif kind == "shield" and unlocked[kind] and unlocked[kind].Lay and not S.Locked() then
        unlocked[kind].Lay()
        if unlocked[kind].Refresh then unlocked[kind].Refresh() end
        f:SetSize(unlocked[kind].anchorWidth, C.H)
    end
    return unlocked[kind]
end

-- Called for every anchor as the frames are locked or unlocked, whatever the class: nothing is made
-- unless it is to be shown.
local function OnUnlock(anchor, kind, on)
    unlocked.on[kind] = on == true
    if on then Sample(anchor, kind).frame:Show() elseif unlocked[kind] then unlocked[kind].frame:Hide() end
    if on or tiles.shield then Update() end
end
shieldAnchor.OnUnlock = function(on) OnUnlock(shieldAnchor, "shield", on) end
tauntAnchor.OnUnlock = function(on) OnUnlock(tauntAnchor, "taunt", on) end

-- The low mana notice (UI.Notice in the guard signal, a resource): 24 high, obsidian, no
-- edge (no warning), the mana icon 16 in its box, LOW MANA 14 light sky; faded in by the game (LowMana), so no pop.
local mana = { frame = nil, curve = nil, curveFor = nil, why = "off" }
local function ManaPlate()
    if mana.frame then return mana.frame end
    local holder = S.AnchorFrame(manaAnchor)
    local tex = Texture(20186)
    local plate
    if ns.UI and ns.UI.Notice then
        plate = ns.UI.Notice(holder, { pop = false, alone = true })
        local w = plate:SetNotice("LOW MANA", nil, "guard", tex)
        plate:SetWidth(w)
        plate:SetPoint("CENTER", holder, "CENTER", 0, 0)
        plate.hpNotice = true
        -- The anchor as large as the notice: its mover frames exactly what stands.
        manaAnchor.w, manaAnchor.h = w, ns.UI.NOTICE.H
        holder:SetSize(w, ns.UI.NOTICE.H)
    else
        plate = CreateFrame("Frame", nil, holder)
        plate:SetAllPoints(holder)
        Solid(plate, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
        local inner = Solid(plate, "BORDER", INK)
        inner:SetPoint("TOPLEFT", 1, -1)
        inner:SetPoint("BOTTOMRIGHT", -1, 1)
        local word = Text(plate, 14, BLUE_TEXT, "")
        if tex then
            local ib = CreateFrame("Frame", nil, plate)
            ib:SetSize(18, 18)
            ib:SetPoint("LEFT", plate, "LEFT", 3, 0)
            Solid(ib, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
            local ic = ib:CreateTexture(nil, "ARTWORK")
            ic:SetPoint("TOPLEFT", 1, -1)
            ic:SetPoint("BOTTOMRIGHT", -1, 1)
            ic:SetTexture(tex)
            ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            plate.iconBox, plate.icon = ib, ic
            word:SetPoint("LEFT", ib, "RIGHT", 6, -1)
        else
            word:SetPoint("LEFT", plate, "LEFT", 8, -1)
        end
        -- The word alone (no advice on Consecration beside it).
        word:SetText("LOW MANA")
        plate.text = word
    end
    plate:SetAlpha(0)
    holder:Hide()
    mana.frame = plate
    return plate
end

local function ManaCurve(share)
    if mana.curve and mana.curveFor == share then return mana.curve end
    local util = _G.C_CurveUtil
    local types = Enum and Enum.LuaCurveType
    if not (util and type(util.CreateCurve) == "function" and types and types.Step) then return nil, "no curve" end
    local ok, curve = pcall(util.CreateCurve)
    if not ok or not curve then return nil, "curve refused" end
    -- A step: 1 from empty up to the share, 0 from there on (warcraft.wiki.gg Enum.LuaCurveType;
    -- TylerAkins/forever-mana-tick ForeverManaTick.lua does the same for Forever).
    local okSet = pcall(curve.SetType, curve, types.Step)
        and pcall(curve.AddPoint, curve, 0, 1) and pcall(curve.AddPoint, curve, share, 0)
    if not okSet then return nil, "curve refused" end
    mana.curve, mana.curveFor = curve, share
    return curve
end

-- In a fight: the plate's alpha is whatever the game's curve gives for the player's mana. Nothing of
-- it is read; a client that will not give it shows nothing.
local function LowMana()
    local share = ManaShare()
    local want = Active() and share > 0 and S.inCombat
    if not want then
        if mana.frame then
            if mana.alphaZero ~= true then
                mana.frame:SetAlpha(0)
                mana.alphaZero = true
            end
            local wantShown = unlocked.mana == true
            if mana.holderShown ~= wantShown then
                S.AnchorFrame(manaAnchor):SetShown(wantShown)
                mana.holderShown = wantShown
            end
        end
        mana.why = share > 0 and "out of combat" or "off"
        return
    end
    local get = _G.UnitPowerPercent
    local curve, why = ManaCurve(share)
    if type(get) ~= "function" then why = "no UnitPowerPercent" end
    if why then
        mana.why = why
        S.Probe(7, "no", why)
        return
    end
    local plate = mana.frame
    if not plate then
        mana.why = "not built"
        return
    end
    local power = Enum and Enum.PowerType and Enum.PowerType.Mana or 0
    local ok, value = pcall(get, "player", power, false, curve)
    if not ok then
        if mana.alphaZero ~= true then plate:SetAlpha(0); mana.alphaZero = true end
        mana.why = "power refused"
        S.Probe(7, "no", mana.why)
        return
    end
    local set = pcall(plate.SetAlpha, plate, value)
    if not set then
        if mana.alphaZero ~= true then plate:SetAlpha(0); mana.alphaZero = true end
        mana.why = "alpha refused"
        S.Probe(7, "no", mana.why)
        return
    end
    mana.alphaZero = false
    if not mana.holderShown then
        S.AnchorFrame(manaAnchor):Show()
        mana.holderShown = true
    end
    mana.why = "on"
    if not mana.probed then
        mana.probed = true
        S.Probe(7, "ok", Plain(value) and "plain" or "secret")
    end
end
P.LowMana = LowMana
P.mana = mana

manaAnchor.OnUnlock = function(on)
    unlocked.mana = on == true
    if not (on or mana.frame) then return end
    local plate = ManaPlate()
    plate:SetAlpha(on and 1 or 0)
    mana.alphaZero = not on
    S.AnchorFrame(manaAnchor):SetShown(on == true)
    mana.holderShown = on == true
    if not on then LowMana() end
end

-- ---------------------------------------------------------------------------------------------
-- Painting: the real faces from the state, the samples from fixed values.
-- ---------------------------------------------------------------------------------------------
local function SealShown()
    -- The twist tile's seal display shows the same seal from the same buff (Twist.lua, ApplySeal): while
    -- it is on, the shield tile has no field of its own, so the seal does not stand twice.
    local db = Db()
    local twistOn = ns.TwistOn and ns.TwistOn() or (db.twist == true)
    return not (twistOn and db.sealChip == true)
end
P.SealShown = SealShown

local glowOn, glowKind, glowColor = {}, {}, {}
local function Glowing(pick, on, color)
    local k = on and S.GlowKind() or "none"
    local c = on and (color or S.GlowColor()) or "gold"
    if glowOn[pick] == on and glowKind[pick] == k and glowColor[pick] == c then return end
    glowOn[pick], glowKind[pick], glowColor[pick] = on, k, c
    pick(k, c)
end

local function PaintShield(face, now)
    local db = Db()
    local hs = st.hs
    local up = ShieldUp(now)
    local hsId = S.Rank("holyShield")
    local hsReady = S.Ready("holyShield", nil, hsId)
    local hsUsable = hsReady == "ready" and S.Usable("holyShield", hsId) == true or false
    local strikeId = S.Rank("holyStrike")
    local strikeReady = S.Ready("holyStrike", nil, strikeId)
    local strikeUsable = strikeReady == "ready" and S.Usable("holyStrike", strikeId) == true or false
    local word, palette, lit, kind = ShieldState(now, hsReady, hsUsable, strikeReady, strikeUsable)
    -- A decision only as the plaque's word changes, its seconds left out (they change every second).
    kind = kind or word
    if kind ~= st.tileKind then st.tileKind = kind; S.Note(m, "shield tile " .. kind .. (lit and (" lit:" .. lit) or "")) end
    local sw = HasShieldsworn()
    st.tile, st.tileLit = word, lit
    Glowing(face.hsGlow, lit == "hs")
    local strikeFar = S.Far("holyStrike")
    Glowing(face.strikeGlow, sw and lit == "strike" and not strikeFar)
    -- The shield's time in the middle of the room left of the chip (whole seconds from 10, one decimal under it), and
    -- the charges surely left in the chip (from 1; unsure ones not counted: the plaque says SHIELD ? where they matter).
    -- Once it is gone, the seconds until it can stand again.
    local wait = not up and sw and word:match("^SHIELD (%d+)$") or nil
    S.SetTime(face.hs, up and (hs.at + C.HS_TIME - now) or wait)
    local sure = up and not hs.unsure and S.registered.UNIT_COMBAT == true
    local left = sure and math.max(0, C.HS_CHARGES - hs.blocks - hs.maybe) or 0
    st.chip = (db.protCharges ~= false and sure) and left or nil
    S.SetCount(face.hs, st.chip)
    local unknown = sw and word == "SHIELD ?" and st.chip == nil
    if unknown ~= (face.unknown == true) then
        face.unknown = unknown
        if unknown then
            face.charges._countVal = "?"
            face.charges.text:SetText("?")
            face.charges:Show()
        elseif st.chip == nil then face.charges:Hide(); face.charges._countVal = 0 end
    end
    if sw then
        face.SetDots(Target(), up and math.min(st.strikes, 2) or 0)
    end
    -- Bright only where castable now, as the tank tiles' fields (consistent across classes).
    S.Lit(face.hs, up or hsUsable)   -- bright while the shield stands, as Shield Block with its charges
    if sw then S.Lit(face.strike, strikeUsable and not strikeFar) end
    local block = sw and db.protBlock ~= false and st.strikeAt and st.strikeShield
        and now - st.strikeAt < C.BLOCK_TIME
    st.block = block and "on" or (sw and "off" or "no talent")
    -- Switched on or off: the words move to the middle that is left.
    -- So does the row as Vengeance comes to it or goes.
    if (face.blockPart ~= (sw and db.protBlock ~= false) or face.vengLaid ~= (ProtVengeanceWant() == true)) and not S.Locked() then face.Lay() end
    face.SetHead(word, palette, block and C.BLOCK_TIME - (now - st.strikeAt) or nil)
    -- They hold the game's containers: in a fight only their alpha changes (S.Visible).
    -- face.seal lives directly on the shield anchor and its visibility is driven in Update() so it also shows OOC.
    local redoubtOn = db.protAuras ~= false and S.talent.redoubt == true and RedoubtWanted()
    local reckOn = db.protAuras ~= false and S.talent.reckoning == true
    local vengOn = ProtVengeanceWant()
    local flowOn = natives.auraFlow ~= nil and natives.flowActive == true
    local dispOn = ns.ClassDisplaysOn(db)
    if not S.inCombat or face._vFlow ~= flowOn or face._vRed ~= redoubtOn
        or face._vReck ~= reckOn or face._vVeng ~= vengOn or face._vDisp ~= dispOn then
        face._vFlow, face._vRed, face._vReck, face._vVeng, face._vDisp = flowOn, redoubtOn, reckOn, vengOn, dispOn
        if face.auraFlow then
            S.Visible(face.auraFlow, flowOn and (redoubtOn or vengOn))
        end
        if flowOn then
            S.Visible(face.redoubt, false)
            if natives.flowRedoubtFaces then
                for i = 1, #natives.flowRedoubtFaces do S.Visible(natives.flowRedoubtFaces[i], redoubtOn) end
            end
            if natives.flowVengFaces then
                for i = 1, #natives.flowVengFaces do S.Visible(natives.flowVengFaces[i], vengOn) end
            end
        else
            S.Visible(face.redoubt, redoubtOn)
        end
        S.Visible(face.reck, reckOn)
    end
end

local function PaintTaunt(face, now)
    local db = Db()
    local fury = FuryUp(now)
    local off = db.protOffTank == true
    -- Gold only where Judgement is ready and castable (the mana); dim while it cools.
    local jId = S.Rank("judgement")
    local jReady = S.Ready("judgement", nil, jId)
    local castable = jReady == "ready" and S.Usable("judgement", jId) == true
    local ready = castable and "ready" or (jReady == "cooling" and "cooling" or "wait")
    if fury then
        face.label.Show(off and "TAUNTS" or "TAUNT", off and "warn" or (ready == "ready" and "twist" or "wait"))
        st.taunt = off and "TAUNTS" or "TAUNT"
    else
        face.label.Show("TAUNT", "wait")
        st.taunt = "no fury"
    end
    st.tauntLit = S.inCombat and fury and (off or ready == "ready") or false   -- as it shows: in a fight
    Glowing(face.glow, st.tauntLit, off and "ember" or nil)
    S.Lit(face.judge, castable)
    local swift = db.protSwift ~= false and S.Has("swiftJudgement")
    if face.swiftOn ~= swift then
        face.swiftOn = swift
        if not S.Locked() then P.Relay() else face.swift:SetShown(swift) end
    end
    if swift then S.Lit(face.swift, S.Castable("swiftJudgement")) end
end

-- The sweeps: the game's duration objects, asked again whenever a cooldown may have changed.
local function Sweeps()
    if not ns.ClassDisplaysOn() then return end
    if tiles.shield then
        S.Sweep(tiles.shield.hs.cooldown, "holyShield")
        S.Sweep(tiles.shield.strike.cooldown, "holyStrike")
    end
    if tiles.taunt then
        S.Sweep(tiles.taunt.judge.cooldown, "judgement")
        S.Sweep(tiles.taunt.swift.cooldown, "swiftJudgement")
    end
end

local function ShieldWarn(active, now)
    local db = Db()
    if active and S.inCombat and db.combatWarnings ~= false and db.protShieldWarn ~= false and S.ShieldOn() == false then
        st.noShieldAt = st.noShieldAt or now
        if now - st.noShieldAt >= 1.5 and not S.Hinting("protNoShield") then
            S.Hint("protNoShield", "NO SHIELD", nil, false, nil, nil, 2565)
            S.Note(m, "no shield")
        end
    else
        st.noShieldAt = nil
        if S.Hinting("protNoShield") then S.Unhint("protNoShield") end
    end
end

Update = function()
    local now = Now()
    -- The tiles follow their own switches, not the messages' one (as the twist tile).
    local active = Active()
    ShieldWarn(active, now)
    if st.rf == true then P.RFDown() end
    if st.rfJustExpired then
        st.rfJustExpired = nil
        if S.inCombat and NoRF then NoRF("expired") end
        if ns.Plates and ns.Plates.UpdateAll then pcall(ns.Plates.UpdateAll) end
    end
    -- Keep charges and strike timing through a pause. An expiry first seen
    -- on the very frame that unmutes the tile must not replay its chime.
    local hs = st.hs
    local muted = not ns.ClassDisplaysOn()
    if hs.at and not hs.sounded and not ShieldUp(now) then
        hs.sounded = true
        if S.inCombat and active and not muted and not hs.muted then S.Sound("sndShieldDown") end
        S.Note(m, hs.blocks >= C.HS_CHARGES and "shield down: blocked" or "shield down: time")
    end
    hs.muted = muted
    local shieldOn = ShieldOn()
    local tauntOn = TauntOn()
    if not tiles.shield then
        -- Made out of combat only (OnProfile, or unlocked): a fight shows what is there.
        if (active or shieldOn or tauntOn) and not S.Locked() then Build() else return end
    end
    local unlockedShield = unlocked.on.shield == true
    local unlockedTaunt = unlocked.on.taunt == true
    if tiles.driver then
        local watch = active and (not muted or Db().combatWarnings ~= false)
        local wantDriver = (S.inCombat and (watch or shieldOn or tauntOn)) or unlockedShield or unlockedTaunt
        if tiles._driverShown ~= wantDriver then
            tiles._driverShown = wantDriver
            if wantDriver then tiles.driver:Show() else tiles.driver:Hide() end
        end
    end
    -- The shield tile holds the game's containers (seal, Redoubt, Reckoning): kept shown out of a fight at
    -- alpha 0, so that a fight only changes alphas (S.Visible). The active seal container
    -- sits directly on the shield anchor so active seals also show out of combat.
    local shieldShow = shieldOn and S.inCombat and not unlockedShield
    local sealShow = shieldOn and SealShown() and not unlockedShield
    local sealWarnShow = sealShow and S.inCombat
    local tauntShow = tauntOn and S.inCombat and not unlockedTaunt
    local sAnchorShow = shieldShow or sealShow or unlockedShield or false
    local tAnchorShow = (tauntOn and S.inCombat) or unlockedTaunt or false
    tiles.shieldShown, tiles.sealShown, tiles.tauntShown = shieldShow, sealShow, tauntShow
    if not S.inCombat or tiles._vShield ~= shieldShow or tiles._vSeal ~= sealShow
        or tiles._vTaunt ~= tauntShow or tiles._vSAnchor ~= sAnchorShow
        or tiles._vTAnchor ~= tAnchorShow or tiles._vMuted ~= muted then
        tiles._vShield, tiles._vSeal, tiles._vTaunt = shieldShow, sealShow, tauntShow
        tiles._vSAnchor, tiles._vTAnchor, tiles._vMuted = sAnchorShow, tAnchorShow, muted
        S.Visible(tiles.shield.frame, shieldShow)
        S.Visible(tiles.shield.seal, sealShow)
        if tiles.shield.sealWarn and tiles.shield.sealWarnShown ~= sealWarnShow then
            tiles.shield.sealWarn:SetShown(sealWarnShow)
            tiles.shield.sealWarnShown = sealWarnShow
        end
        S.Visible(tiles.taunt.frame, tauntShow)
        S.Visible(S.AnchorFrame(shieldAnchor), sAnchorShow)
        S.Visible(S.AnchorFrame(tauntAnchor), tAnchorShow)
    end
    if not S.Locked() then
        -- Out of a fight every frame of the tiles stands, unseen where not wanted: a fight may show it.
        for _, f in ipairs(P.frames) do f:Show() end
    end
    if shieldOn then PaintShield(tiles.shield, now) else st.tile, st.tileLit, st.tileKind = "off", nil, nil end
    if tauntOn then PaintTaunt(tiles.taunt, now) else st.taunt, st.tauntLit = "off", false end
    local sVis, tVis = (shieldOn and S.inCombat) == true, (tauntOn and S.inCombat) == true
    if sVis ~= st._lastSVis or tVis ~= st._lastTVis then
        st._lastSVis, st._lastTVis = sVis, tVis
        local shown = (sVis and "shield" or "") .. (tVis and "+taunt" or "")
        if shown ~= st.shownNoted then
            st.shownNoted = shown
            S.Note(m, shown ~= "" and ("tiles shown " .. shown) or ("tiles hidden: " .. (not active and "profile"
                or (not S.inCombat and "no fight" or "option"))))
        end
    end
end
P.Update = function() Update() end

-- A state that can stand: with Shieldsworn the spell block and Holy Strike's cooldown run from the same strike
-- (STRIKE lit beside SPELL BLOCK 3 cannot be).
PaintShieldSample = function(face)
    face.SetHead("STRIKE 3", "wait", 3)
    Glowing(face.strikeGlow, false)
    S.SetTime(face.hs, "6")
    S.SetCount(face.hs, 3)
    face.SetDots(2, 1)
    -- Holy Strike waits: drained, darkened, its time in the middle.
    S.Lit(face.strike, false)
    S.SetTime(face.strike, "3")
    local icon, time = SealFace(face.seal)
    face.seal.hpCardW = C.FIELD
    icon:SetTexture(Texture(20423))
    time:SetText("21")
    if S.TimedStackFace then
        local rFace = S.TimedStackFace(face.redoubt, { foot = true, clockAbove = true,
            size = C.FIELD, fillParent = true, icon = 20128, secs = "8", stacks = 4, barShare = 0.8,
        })
        face.redoubtFace = rFace
        face.redoubtCount = rFace.chip and rFace.chip.text or nil
    else
        local dIcon = ReckFace(face.redoubt)
        dIcon:SetTexture(Texture(20128))
        face.redoubtCount = SampleCount(face.redoubt, 4)
    end
    local rIcon, rCell = ReckFace(face.reck)
    rIcon:SetTexture(Texture(20177))
    face.reckCount = SampleCount(face.reck, 2)
    -- Which side Redoubt stands at (Lay), Reckoning at the other: one piece with what is there.
    function face.auraJoin(side)
        local alone = S.CardRoom() >= 0 or S.SideDockMode("protAurasDock") == "free"
        local r = face.redoubtFace
        if r and r.cell then Kit().Join(r.cell, r.frame, not alone and (side == "left" and "right" or "left") or nil, true) end
        Kit().Join(rCell, face.reck, not alone and side or nil, true)
    end
    face.Lay()
    face.Refresh = function()
        local db = Db()
        local sw = face.hasStrike
        Glowing(face.strikeGlow, false)
        if sw then
            face.SetDots(2, 1)
            S.Lit(face.strike, false)
            S.SetTime(face.strike, "3")
        end
        local sealOn, aurasOn = face.isPageSample or SealShown(), db.protAuras ~= false
        face.seal:SetShown(sealOn)
        if face.sealShown ~= sealOn or face.blockPart ~= (sw and db.protBlock ~= false) then face.sealShown = sealOn; face.Lay() end
        if sw then face.SetHead("STRIKE 3", "wait", 3) else face.SetHead("SHIELD", "run") end
        face.redoubt:SetShown(face.isPageSample or (aurasOn and RedoubtWanted()))
        face.reck:SetShown((face.isPageSample and sw) or (not face.isPageSample and aurasOn and S.Has("reckoning")))
        if face.isPageSample and face.redoubtFace then
            local hybrid = not sw and S.Has("vengeance")
            face.redoubtFace.icon:SetTexture(hybrid and S.VENGEANCE_ART or Texture(20128))
            face.redoubtFace.secs:SetText(hybrid and "24" or "8")
            face.redoubtFace.chip:SetCount(hybrid and 5 or 4)
        end
        S.SetCount(face.hs, db.protCharges ~= false and 3 or nil)
    end
    face.Refresh()
end

PaintTauntSample = function(face)
    face.Refresh = function()
        local off = Db().protOffTank == true
        face.label.Show(off and "TAUNTS" or "TAUNT", off and "warn" or "twist")
        Glowing(face.glow, true, off and "ember" or nil)
        -- As the tile will stand: Swift Judgement only where learned, as the spell group's anchor; it
        -- waits (its 60 s), its time in the middle.
        local swift = Db().protSwift ~= false and (face.isPageSample or S.Has("swiftJudgement"))
        if face.swiftOn ~= swift then face.swiftOn = swift; face.Lay() end
        S.Lit(face.swift, false)
        S.SetTime(face.swift, "6")
    end
    face.Refresh()
end

-- ---------------------------------------------------------------------------------------------
-- TAUNT MISSED: the player's own Judgement under Seal of Fury, and a miss line of the player's own in
-- its frame or just after. Silent wherever anything else of the player's could have made that line.
-- ---------------------------------------------------------------------------------------------
local function Prune(list, now, keep)
    local n = 0
    for i = 1, #list do
        if now - list[i].at <= keep then n = n + 1; list[n] = list[i] end
    end
    for i = #list, n + 1, -1 do list[i] = nil end
end

-- The card's main word for a miss: what happened, as the combat log names it (Locale.lua MISS_*:
-- TAUNT / Missed, as a warrior's or a bear's taunt card); a ranged line's miss a miss.
local MISS_WORD = { MISS = L.MISS_MISSED, DODGE = L.MISS_DODGED, PARRY = L.MISS_PARRIED, DEFLECT = L.MISS_DEFLECTED,
    RANGE = L.MISS_MISSED }

local function MissKind(event)
    if event == "RANGE_MISSED" then return "RANGE" end
    local kind = type(event) == "string" and event:match("^SPELL_MISSED_(%u+)$")
    return kind
end

local tauntMissesBuf = {}
local function DecideTaunt(w)
    local db = Db()
    local misses, others = tauntMissesBuf, 0
    for i = #misses, 1, -1 do misses[i] = nil end
    local results = st.results
    for i = 1, #results do
        local r = results[i]
        if r.at >= w.at - C.SAME_FRAME and r.at <= w.at + C.TAUNT_TAIL and not r.used then
            local kind = MissKind(r.event)
            if kind and (MISSED[kind] or kind == "RANGE") then misses[#misses + 1] = r
            else others = others + 1; w.otherKind = kind or r.event end
        end
    end
    local foreign = false
    local casts = st.casts
    for i = 1, #casts do
        local c = casts[i]
        if not c.judge and c.at >= w.at - C.TAUNT_LEAD and c.at <= w.at + C.TAUNT_TAIL then foreign = true; break end
    end
    if #misses == 0 then
        S.Note(m, others > 0 and "taunt landed" or "taunt: no line")
        return
    end
    local why
    if foreign then why = "other cast"
    elseif st.consAt and w.at - st.consAt < C.CONS_TIME then why = "consecration"
    elseif #misses > 1 or others > 0 then why = "ambiguous " .. tostring(w.otherKind or "2 misses"):sub(1, 20)
    elseif misses[1].spellID and not (Own("judgement", misses[1].spellID) or Own("swiftJudgement", misses[1].spellID)
        or OwnOf(JUDGEMENT_OF_FURY, misses[1].spellID)) then why = "other spell"
    elseif not (ns.MissCardsOn(db) and db.protTauntCard ~= false and Active()) then why = "off" end
    if why then
        S.Note(m, "taunt miss silent: " .. why)
        return
    end
    local r = misses[1]
    r.used = true
    local kind = MissKind(r.event)
    S.Probe(6, "ok", kind)
    -- What did not land and why, no call to act: the heading what
    -- was pressed for the taunt (TAUNT, as a warrior's), the line the miss's own word.
    local shown = S.Card({ missCard = true, title = "Taunt", text = MISS_WORD[kind] or L.MISS_AVOIDED, color = CARD_EMBER,
        icon = Texture(w.rank or S.Rank("judgement")), anchor = w.anchor })
    if shown then S.Sound("sndTauntMissed") end
    S.Note(m, (shown and "taunt missed shown " or "taunt missed, no card ") .. kind)
end

local function OpenTaunt(now, rank)
    local db = Db()
    if not (db.protTauntCard ~= false and ns.MissCardsOn(db)) then return end
    if not FuryUp(now) then S.Note(m, "judgement without fury"); return end
    if S.linesWhy ~= nil then
        S.Note(m, "taunt unseen: lines " .. tostring(S.linesWhy))
        return
    end
    if ns.spellMissLines == false then S.Probe(6, "no", "spell misses not in log") end
    -- The card goes to the enemy judged, not to one tabbed to while its line was on the way.
    local w = { at = now, rank = rank, anchor = ns.CaptureMessageAnchor and ns.CaptureMessageAnchor() or nil }
    ns.After(C.TAUNT_TAIL + C.SAME_FRAME, function()
        local ok, err = pcall(DecideTaunt, w)
        if not ok then P.Fault("taunt", err) end
    end)
end

-- ---------------------------------------------------------------------------------------------
-- Righteous Fury: live native AuraContainer via CombatGuard (protNoRF, 25780) whenever available;
-- OOC aura reads + cast/death tracking drive RIGHTEOUS FURY n MIN, Plates.RFDown() and the fallback.
-- ---------------------------------------------------------------------------------------------
local function HostileTarget()
    local exists, attack, dead = _G.UnitExists, _G.UnitCanAttack, _G.UnitIsDead
    if type(exists) ~= "function" or type(attack) ~= "function" then return false end
    local okE, e = pcall(exists, "target")
    if not (okE and Plain(e) and e == true) then return false end
    local okA, a = pcall(attack, "player", "target")
    if not (okA and Plain(a) and a == true) then return false end
    if type(dead) == "function" then
        local okD, d = pcall(dead, "target")
        if not (okD and Plain(d) and d == false) then return false end
    end
    return true
end
P.HostileTarget = HostileTarget

local function IsDeadOrGhost()
    local f = _G.UnitIsDeadOrGhost
    if type(f) ~= "function" then return nil end
    local ok, dead = pcall(f, "player")
    if ok and Plain(dead) and type(dead) == "boolean" then return dead end
    return nil
end

local function NativeRF()
    local cg = ns.CombatGuard
    return cg ~= nil and type(cg.ProtRFNative) == "function" and cg.ProtRFNative() == true
end

local function SyncNativeRF()
    local cg = ns.CombatGuard
    if cg and type(cg.UpdateNative) == "function" then pcall(cg.UpdateNative) end
end

function P.NoRFOOC()
    return Active() and (st.rfRezPending == true or S.InGroupInstance() or HostileTarget())
end

local function SyncFallbackNoRF(why)
    local db = Db()
    if NativeRF() or not (Active() and db.protNoRF ~= false and db.combatWarnings ~= false) then
        if S.Hinting("protNoRF") then S.Unhint("protNoRF") end
        return
    end
    P.RFDown()
    local want = IsDeadOrGhost() ~= true and st.rf == false
        and (S.inCombat or st.rfRezPending == true or S.InGroupInstance() or HostileTarget())
    if want then
        if not S.Hinting("protNoRF") then
            S.Hint("protNoRF", "NO RIGHTEOUS FURY", nil, false, nil, nil, 25780)
            S.Note(m, "no rf: " .. tostring(why or "ooc"))
        end
    elseif S.Hinting("protNoRF") then
        S.Unhint("protNoRF")
    end
end

local rfTimer = false
local rfTimerTok = 0
local function RFLow()
    local db = Db()
    local limit = (tonumber(db.protRFMin) or 0) * 60
    local now = Now()
    local expired = (st.rf == true and P.RFDown()) or st.rfJustExpired == true
    if expired then st.rfJustExpired = nil end
    local left = st.rf == true and st.rfUntil and st.rfUntil - now
    local want = Active() and limit > 0 and not S.inCombat and left and left > 0
        and left < limit and HostileTarget()
    if want then
        local minutes = math.max(1, math.ceil(left / 60))
        if st.rfShown ~= minutes or not S.Hinting("protRFLow") then
            S.Hint("protRFLow", "RIGHTEOUS FURY", minutes .. " MIN", true, nil, nil, 25780)
            st.rfShown = minutes
            S.Note(m, "rf low " .. minutes .. " min")
        end
        if not rfTimer then
            rfTimer = true
            rfTimerTok = rfTimerTok + 1
            local tok = rfTimerTok
            ns.After(math.min(C.RF_AGAIN, math.max(0.2, left + 0.05)), function()
                if tok ~= rfTimerTok then return end
                rfTimer = false
                local ok, err = pcall(RFLow)
                if not ok then P.Fault("rf", err) end
            end)
        end
    else
        st.rfShown = nil
        if S.Hinting("protRFLow") then S.Unhint("protRFLow") end
        -- Still above the threshold with its end known: looked at again as it falls under it, out of combat,
        -- whatever happens meanwhile (else, with the same target kept, the hint never comes).
        -- Its own wake, apart from the countdown's timer: the latest end known sets it, an older one does nothing.
        if not S.inCombat and limit > 0 and left and left >= limit then
            st.rfWake = (st.rfWake or 0) + 1
            local wake = st.rfWake
            ns.After(math.max(1, left - limit + 1), function()
                if st.rfWake ~= wake then return end
                local ok, err = pcall(RFLow)
                if not ok then P.Fault("rf", err) end
            end)
        end
    end
    if expired and not S.inCombat then
        SyncFallbackNoRF("expired")
        SyncNativeRF()
    end
end

local function ReadRF()
    if AurasClosed() then return false end
    local ua = C_UnitAuras
    local aura, answered = nil, false
    if ua and type(ua.GetPlayerAuraBySpellID) == "function" then
        local ok, got = pcall(ua.GetPlayerAuraBySpellID, 25780)
        -- Unreadable: what was known before is no longer known (else an older "missing" warns at the pull).
        if not ok or not Plain(got) then st.rfWhy, st.rf, st.rfUntil = "unreadable", nil, nil; return false end
        aura, answered = got, true
    end
    if aura == nil then
        local get = ua and ua.GetAuraDataBySpellName
        local name = S.Name("righteousFury")
        if type(get) == "function" and name then
            local ok, got = pcall(get, "player", name, "HELPFUL")
            if not ok or not Plain(got) then st.rfWhy, st.rf, st.rfUntil = "unreadable", nil, nil; return false end
            aura = got
        elseif not answered then
            st.rfWhy = "no name"
            return false
        end
    end
    if aura == nil then
        local dt = st.rfAt and (Now() - st.rfAt)
        if dt and dt >= 0 and dt <= C.RF_AURA_LAG then return false end
        st.rf, st.rfUntil = false, nil
    elseif type(aura) == "table" then
        local at = aura.expirationTime
        st.rf = true
        st.rfUntil = (Plain(at) and type(at) == "number" and at > 0) and at or nil
        if st.rfRezPending then
            st.rfRezPending = false
            SyncNativeRF()
        end
        if S.Hinting("protNoRF") then S.Unhint("protNoRF") end
    else
        st.rfWhy = "unreadable"
        return false
    end
    st.rfWhy = nil
    return true
end
P.ReadRF = ReadRF

local function RetryRF()
    if S.inCombat or not Active() or st.rfWhy == "unreadable" then return end
    st.rfRetry = (st.rfRetry or 0) + 1
    local tok = st.rfRetry
    ns.After(C.RF_RETRY, function()
        if st.rfRetry ~= tok or S.inCombat or not Active() then return end
        local ok, err = pcall(function()
            if ReadRF() then RFLow() end
            SyncFallbackNoRF("retry")
            SyncNativeRF()
        end)
        if not ok then P.Fault("rf", err) end
    end)
end

-- Seal of Fury out of a fight, as its aura readably says: taken off by a right click, it ends at
-- once (not in the moment of its own cast: the aura may come a moment after it); still up after a
-- /reload, its time is taken from the aura (else TAUNTS is missing at the next pull).
local function ReadFury()
    if AurasClosed() then return end
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    local name = S.Name("sealOfFury")
    if type(get) ~= "function" or not name then return end
    local ok, aura = pcall(get, "player", name, "HELPFUL")
    if not (ok and Plain(aura)) then return end
    local now = Now()
    if aura == nil then
        if st.furyAt and now - st.furyAt > C.FURY_AURA_LAG then
            st.furyAt = nil
            S.Note(m, "fury: aura gone")
            Update()
        end
    elseif type(aura) == "table" and not FuryUp(now) then
        local ends = aura.expirationTime
        if Plain(ends) and type(ends) == "number" and ends > now and ends - now <= C.SEAL_TIME then
            st.furyAt = ends - C.SEAL_TIME
            S.Note(m, "fury: aura up")
            Update()
        end
    end
end

NoRF = function(why)
    local db = Db()
    if not (Active() and db.protNoRF ~= false and db.combatWarnings ~= false) then
        if S.Hinting("protNoRF") then S.Unhint("protNoRF") end
        return
    end
    -- Run out since it was read (its own aura event would have said so; this is the second net): P.RFDown.
    P.RFDown()
    st.rfJustExpired = nil
    if NativeRF() then
        if S.Hinting("protNoRF") then S.Unhint("protNoRF") end
        SyncNativeRF()
        return
    end
    if st.rf == false then
        if IsDeadOrGhost() ~= true then
            S.Hint("protNoRF", "NO RIGHTEOUS FURY", nil, false, nil, nil, 25780)
            S.Note(m, "no rf: " .. why)
        end
    elseif st.rf == nil then
        S.Note(m, "rf unknown: " .. tostring(st.rfWhy))
    end
end

-- ---------------------------------------------------------------------------------------------
-- Events.
-- ---------------------------------------------------------------------------------------------
local function OnCast(id, guid)
    if not (Plain(id) and type(id) == "number") then return end
    if Plain(guid) and type(guid) == "string" then
        if st.guid[guid] then return end
        st.guid[guid] = true
        st.guidN = (st.guidN or 0) + 1
        if st.guidN > 64 then st.guid, st.guidN = { [guid] = true }, 1 end
    end
    local now = Now()
    local judge = Own("judgement", id) or Own("swiftJudgement", id) or OwnOf(JUDGEMENT_OF_FURY, id)
    local harmless = (ns.PASSIVE_PROCS and ns.PASSIVE_PROCS[id])
        or HARMLESS.ids[id] or Own("righteousFury", id)
    if not harmless and not judge then
        local name = S.SpellName(id)
        if name then
            local api = C_Spell and C_Spell.GetSpellName
            if HARMLESS.api ~= api then HARMLESS.names, HARMLESS.api, HARMLESS.done = {}, api, false end
            if not HARMLESS.done then
                local all = true
                for i = 1, #HARMLESS.bases do
                    local n = S.SpellName(HARMLESS.bases[i])
                    if n then HARMLESS.names[n] = true else all = false end
                end
                HARMLESS.done = all
            end
            harmless = HARMLESS.names[name] == true
        end
    end
    if judge or not harmless then
        Prune(st.casts, now, 2)
        st.casts[#st.casts + 1] = { at = now, judge = judge }
    end
    if Own("holyShield", id) then
        local hs = st.hs
        if hs.at and now - hs.at < C.HS_RECAST then
            -- Its cooldown has not run: the shield's own hit, not a new shield.
            hs.echoes = hs.echoes + 1
            S.Note(m, "hs echo ignored")
        else
            hs.at, hs.blocks, hs.maybe, hs.sounded, hs.rank, hs.unsure = now, 0, 0, false, id, false
            st.strikes = 0
            S.Cast("holyShield")
            S.Note(m, "shield up")
        end
    elseif Own("holyStrike", id) then
        st.strikes, st.strikeAt, st.strikeRank = st.strikes + 1, now, id
        -- Shieldsworn blocks spells only with a shield on the arm (wowsims/forever talents_protection.go):
        -- the window only for a strike made with one.
        st.strikeShield = S.ShieldOn() == true
        S.Cast("holyStrike")
    elseif Own("sealOfFury", id) then
        st.furyAt, st.furyRank, st.sealRank = now, id, id
    elseif Own("judgement", id) or Own("swiftJudgement", id) then
        local key = Own("judgement", id) and "judgement" or "swiftJudgement"
        S.Cast(key)
        st.judgeRank = id
        OpenTaunt(now, id)
    elseif Own("righteousFury", id) then
        st.rf, st.rfUntil, st.rfAt, st.rfWhy, st.died, st.rfRezPending = true, now + C.RF_TIME, now, nil, false, false
        S.Unhint("protNoRF")
        RFLow()
        SyncNativeRF()
    elseif OwnOf(CONSECRATION, id) then
        st.consAt = now
    else
        for _, family in ipairs(SEAL_FAMILIES) do
            if family ~= S.RANKS.sealOfFury and OwnOf(family, id) then
                -- Another seal: Fury is gone (Detect.lua, a seal's cast replaces the one before).
                st.furyAt, st.sealRank = nil, id
                break
            end
        end
    end
    Update()
end

local function OnBlock(action, flag)
    if not (Plain(action) and Plain(flag)) then
        S.Probe(1, "no", "secret flag")
        -- A hit that may have been a block, unread: the charges left cannot be told until the next cast
        -- (else four unread blocks leave STRIKE standing on a shield that is gone).
        local hs = st.hs
        if hs.at and Now() - hs.at < C.HS_TIME and not hs.unsure then
            hs.unsure = true
            S.Note(m, "charges unsure: unread hit")
            Update()
        end
        return
    end
    -- A block whole comes as the action BLOCK or its flag BLOCK, in part as BLOCK_REDUCED (Blizzard's
    -- CombatFeedback knows both forms).
    if not (action == "BLOCK" or flag == "BLOCK" or flag == "BLOCK_REDUCED") then return end
    S.Probe(1, "ok")
    local now = Now()
    if ShieldUp(now) then
        local since = now - st.hs.at
        if since < C.BLOCK_LAG_MIN then
            -- Too soon to be a hit on this shield: one from before its cast (reports come 0.2-0.9 s late).
            S.Note(m, "block before the cast")
            return
        elseif since < C.BLOCK_LAG_MAX then
            st.hs.maybe = math.min(C.HS_CHARGES, st.hs.maybe + 1)
        else
            st.hs.blocks = math.min(C.HS_CHARGES, st.hs.blocks + 1)
        end
        Update()
    end
end

function m.WantsEvent(_, event)
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_DEAD"
        or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST"
        or event == "PLAYER_TARGET_CHANGED"
        or event == "ZONE_CHANGED_NEW_AREA" or event == "LOADING_SCREEN_DISABLED"
        or event == "PLAYER_MOUNT_DISPLAY_CHANGED" then
        return true
    end
    if event == "UNIT_POWER_FREQUENT" then
        return Active() and ManaShare() > 0
    end
    return Active() or ShieldOn() or TauntOn()
end

function m.OnEvent(_, event, a1, a2, a3, a4)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if Plain(a1) and a1 == "player" and (Active() or ShieldOn() or TauntOn()) then OnCast(a3, a2) end
    elseif event == "UNIT_COMBAT" then
        if Plain(a1) and a1 == "player" and (Active() or ShieldOn()) then OnBlock(a2, a3) end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        if Active() or ShieldOn() or TauntOn() then
            S.CooldownEvent(a1, a2, a3, a4)
            Sweeps()
            Update()
        end
    elseif event == "UNIT_AURA" then
        if Plain(a1) and a1 == "player" and not S.inCombat and (Active() or ShieldOn() or TauntOn()) then
            ReadFury()
            if ReadRF() then RFLow() end
            SyncFallbackNoRF("aura")
            SyncNativeRF()
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        local dead = IsDeadOrGhost()
        if dead == true then
            st.died, st.rfRezPending = true, true
            if S.Hinting("protNoRF") then S.Unhint("protNoRF") end
        elseif st.died and dead == false then
            st.died, st.rfRezPending = false, true
        elseif dead == false then
            st.rfRezPending = false
        end
        if not S.inCombat then
            ReadFury()
            if ReadRF() then RFLow() else RetryRF() end
            if st.rfRezPending and dead ~= true then NoRF("after death") else SyncFallbackNoRF("world") end
        end
        SyncNativeRF()
    elseif event == "PLAYER_TARGET_CHANGED" or event == "ZONE_CHANGED_NEW_AREA"
        or event == "LOADING_SCREEN_DISABLED" or event == "PLAYER_MOUNT_DISPLAY_CHANGED" then
        if not S.inCombat then
            if Active() and not ReadRF() then RetryRF() end
            RFLow()
            SyncFallbackNoRF(event == "PLAYER_TARGET_CHANGED" and "target" or "ooc")
            SyncNativeRF()
        end
    elseif event == "PLAYER_DEAD" then
        -- A death takes every buff: Righteous Fury, the seal and Holy Shield are gone until cast again (else after a
        -- quick rez the seal and the shield still count).
        st.rf, st.rfUntil, st.rfAt, st.died, st.rfRezPending = false, nil, nil, true, true
        st.furyAt = nil
        st.hs.at, st.hs.blocks, st.hs.maybe, st.hs.unsure = nil, 0, 0, false
        st.strikes, st.strikeAt = 0, nil
        Update()
        S.Unhint("protRFLow")
        S.Unhint("protNoRF")
        SyncNativeRF()
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        local dead = IsDeadOrGhost()
        if st.died and dead == false then
            st.died = false
            if not S.inCombat then
                if ReadRF() then RFLow() else RetryRF() end
            end
            st.rfRezPending = (st.rf ~= true)
            NoRF("after death")
            SyncNativeRF()
        elseif not S.inCombat then
            if Active() and not ReadRF() then RetryRF() end
            RFLow()
            SyncFallbackNoRF("rez")
            SyncNativeRF()
        end
    elseif event == "UNIT_POWER_FREQUENT" then
        if S.inCombat and Plain(a1) and a1 == "player" and Active() and ManaShare() > 0 then LowMana() end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        if Active() or ShieldOn() then Update() end
    end
end

m.linesIndependent = "miss"
function m.lines()
    local db = Db()
    return Active() and ns.MissCardsOn(db) and db.protTauntCard ~= false
end

-- The own lines that can stand for a spell's result in Judgement's frame: damage and misses. A cast, a
-- heal or an extra attack says nothing of whether the Judgement landed.
local RESULTS = { SPELL_DAMAGE = true, SPELL_PERIODIC_DAMAGE = true, SPELL_PERIODIC_MISSED = true,
    RANGE_DAMAGE = true, RANGE_MISSED = true }
function m.OnLine(_, now, event, _text, identity, spellID, readable)
    if identity == false or type(event) ~= "string" then return end
    if not (RESULTS[event] or event:sub(1, 12) == "SPELL_MISSED") or not m.lines() then return end
    Prune(st.results, now, 2)
    -- The spell the line names, its target proved or not: another spell's miss is no taunt's.
    local named = spellID or readable
    st.results[#st.results + 1] = { at = now, event = event, spellID = Plain(named) and named or nil }
end

function m.OnCombat(_, entering)
    if entering then
        st.casts, st.results = {}, {}
        S.Unhint("protRFLow")
        st.rfShown = nil
        NoRF("pull")
        Sweeps()
    else
        local active = Active()
        if active or ShieldOn() or TauntOn() then
            if not tiles.shield then Build() end
            if active then ManaPlate() end
            if active or ShieldOn() then Natives(tiles.shield) else SyncAuraFlow() end
            if ns.RetShock and ns.RetShock.Update then pcall(ns.RetShock.Update) end
            if active then
                if ReadRF() then RFLow() else RetryRF() end
            end
        end
        SyncFallbackNoRF("ooc")
        SyncNativeRF()
    end
    LowMana()
    Update()
    if entering and tiles.shield and tiles.shield.sealWarn and tiles.shield.sealWarnShown and ns.UI and ns.UI.Arrive then
        ns.UI.Arrive(tiles.shield.sealWarn, nil, true)
    end
end

function m.OnProfile()
    -- Holy Strike's cooldown as the talents make it: the fallback after a cast where the client says nothing.
    S.Watch("holyStrike").base = StrikeCD()
    local active = Active()
    if not active then
        st.rfShown = nil
        if S.Hinting("protRFLow") then S.Unhint("protRFLow") end
        if S.Hinting("protNoRF") then S.Unhint("protNoRF") end
        SyncNativeRF()
    end
    if not active and not ShieldOn() and not TauntOn() then
        st.tile, st.taunt = "-", "-"
        SyncAuraFlow()
        if ns.RetShock and ns.RetShock.Update then pcall(ns.RetShock.Update) end
        Update()
        return
    end
    if S.Locked() then return end
    Build()
    P.Relay()
    if active then ManaPlate() end
    if active or ShieldOn() then Natives(tiles.shield) else SyncAuraFlow() end
    if ns.RetShock and ns.RetShock.Update then pcall(ns.RetShock.Update) end
    -- Unlocked samples take a changed look at once without recreating textures (Specs.lua, S.OnOption).
    if unlocked.shield and unlocked.shield.Refresh then unlocked.shield.Refresh() end
    if unlocked.taunt and unlocked.taunt.Refresh then unlocked.taunt.Refresh() end
    if active then
        if ReadRF() then RFLow() else RetryRF() end
        SyncFallbackNoRF("profile")
        SyncNativeRF()
    end
    Update()
end

function m.OnOOCSync()
    if S.inCombat then return end
    if Active() then
        if ReadRF() then RFLow() else RetryRF() end
    end
    SyncFallbackNoRF("oocSync")
    SyncNativeRF()
end

function m.OnOptionCombat()
    SyncFallbackNoRF("option")
    SyncNativeRF()
    Sweeps()
    LowMana()
    Update()
end

-- A fault in a ticker or timer, kept for /hc check (Specs.lua; Events.lua's ns.NoteError where there).
function P.Fault(where, err)
    local text = "prot " .. where .. ": " .. (ns.ErrorText and ns.ErrorText(err) or tostring(err))
    P.error = text:sub(1, 60)
    if ns.NoteError then ns.NoteError("prot " .. where, err) else S.lastError = text end
end

-- ---------------------------------------------------------------------------------------------
-- /hc check: talents, ranks, states, and why something is silent. Words and counts only.
-- ---------------------------------------------------------------------------------------------
local function TF(v) if v == true then return "T" elseif v == false then return "F" end return "?" end

-- Options not at their default, each as key=value (no amount: settings only).
local function Changed(add)
    local db, list = Db(), {}
    for k, v in pairs(m.defaults) do
        if db[k] ~= nil and db[k] ~= v then list[#list + 1] = k:gsub("^prot", "") .. "=" .. tostring(db[k]) end
    end
    table.sort(list)
    add("changed=" .. (list[1] or "none"))
    for i = 2, #list do add(list[i]) end
end

-- Where the faces stand and whether they show: built, seen (alpha), the anchor moved or not.
local function FrameSeen(f, fallback)
    if not f then return false end
    if f.IsShown then
        local okS, shown = pcall(f.IsShown, f)
        if okS and Plain(shown) and shown == false then return false end
    end
    local okA, alpha = pcall(function() return f:GetAlpha() end)
    if okA and Plain(alpha) and type(alpha) == "number" then return alpha > 0 end
    if fallback ~= nil then return fallback == true end
    return true
end

local function FaceState(kind, anchor, on)
    local face = tiles[kind]
    if not face then return kind .. "=notBuilt" end
    local faceUp = kind == "shield" and tiles.shieldShown or tiles.tauntShown
    local anchorUp = faceUp or unlocked.on[kind] == true or (kind == "shield" and tiles.sealShown == true)
    local seen = FrameSeen(anchor.frame, anchorUp) and (FrameSeen(face.frame, faceUp) or unlocked.on[kind] == true)
    local db = Db()
    local moved = db[anchor.key .. "X"] ~= ns.DEFAULTS[anchor.key .. "X"] or db[anchor.key .. "Y"] ~= ns.DEFAULTS[anchor.key .. "Y"]
    return kind .. "=" .. (seen and "seen" or "unseen") .. "(" .. (on and "on" or "off") .. ")" .. (moved and "/moved" or "")
end

function m.Check(_, add)
    local db = Db()
    -- Called for an inactive module too (Specs.lua, S.CheckLines): no frame needed, the reason first.
    -- Another class: the reason alone (its talents are none of this class's).
    if not S.Active(m) then
        add("active=no why=class")
        add("tiles=off why=class")
        return
    end
    local active = Active()
    local forced = not active and (ShieldOn() or TauntOn())
    local why = (S.Talent("holyShield") == false and "noTalent:holyShield"
        or (S.Talent("holyShield") == nil and "talent:unread" or nil))
    add("active=" .. ((active or forced) and "yes" or "no") .. (forced and " why=forced" or (why and (" why=" .. why) or "")))
    add("hs=" .. TF(S.Talent("holyShield")))
    add("sw=" .. TF(S.Talent("shieldsworn")))
    add("reck=" .. TF(S.Talent("reckoning")))
    add("redoubt=" .. TF(S.Talent("redoubt")))
    add("swift=" .. TF(S.Talent("swiftJudgement")))
    add("bulwark=" .. TF(S.Talent("templarsBulwark")))
    Changed(add)
    if not active and not forced then
        add("tiles=off why=" .. tostring(why))
        if P.error then add("error=" .. P.error) end
        return
    end
    -- TAUNT MISSED starts from the HIVE log's spell miss line.
    if ns.db and ns.db.logSpellMisses == false then add("card silent: spell miss line off (Combat log page)") end
    local hears, missing = S.Hears(m)
    if not hears then add("missing " .. tostring(missing)) end
    local now = Now()
    add("rank hs=" .. tostring(st.hs.rank or "-") .. " strike=" .. tostring(st.strikeRank or "-")
        .. " judge=" .. tostring(st.judgeRank or "-") .. " seal=" .. tostring(st.sealRank or "-"))
    add(FaceState("shield", shieldAnchor, ShieldOn()))
    add(FaceState("taunt", tauntAnchor, TauntOn()))
    add("fight=" .. TF(S.inCombat) .. " unlocked=" .. TF(unlocked.on.shield == true or unlocked.on.taunt == true))
    add("mode=" .. (HasShieldsworn() and "full" or "compact"))
    add("tile=" .. tostring(st.tile):gsub(" ", "") .. " lit=" .. tostring(st.tileLit or "none") .. " charges="
        .. ((st.hs.unsure or S.registered.UNIT_COMBAT ~= true) and "?" or ((ShieldUp(now) and (C.HS_CHARGES - st.hs.blocks)) or 0))
        .. (st.hs.maybe > 0 and ("(" .. st.hs.maybe .. "?)") or "")
        .. (S.registered.UNIT_COMBAT ~= true and "(no UNIT_COMBAT)" or "")
        .. " strikes=" .. (HasShieldsworn() and (st.strikes .. "/" .. Target()) or "off(noSw)"))
    -- Holy Shield and Holy Strike as the tile reads them: ready, cooling, usable, a shield on the arm.
    local hu = S.Usable("holyShield")
    add("hsCd=" .. tostring(S.Ready("holyShield") or "?") .. "/" .. TF(hu) .. " strikeCd=" .. tostring(S.Ready("holyStrike") or "?")
        .. "/" .. TF(S.Usable("holyStrike")) .. " fit=" .. tostring(P.StrikesFit(Now()) or "-"))
    local noTal = S.Talent("holyShield") == nil and "off(talent?)" or "off(noTalent)"
    add("block=" .. tostring(st.block):gsub(" ", "_") .. " shield=" .. TF(S.ShieldOn())
        .. " noShield=" .. (db.protShieldWarn == false and "off"
            or (not active and noTal or (S.Hinting("protNoShield") and "shown" or "ready"))))
    add("echo=" .. st.hs.echoes)
    -- Redoubt and Reckoning: the game's containers; shown as the switch and the talents say, drawn unread.
    local auras = db.protAuras ~= false
    add("redoubtField=" .. ((auras and RedoubtWanted()) and "on" or (auras and (S.Has("redoubt") and "vengeance" or "noTalent") or "option"))
        .. " reckField=" .. ((auras and S.Has("reckoning")) and "on(from2)" or (auras and "noTalent" or "option")))
    -- Why the taunt tile's Judgement is gold or not: ready, cooling, no mana (usable false) or unread.
    local jr = S.Ready("judgement")
    local ju, noPower = S.Usable("judgement")
    add("judge=" .. tostring(jr) .. (ju == false and (noPower and "/nomana" or "/unusable") or (ju == nil and "/usable?" or ""))
        .. " lit=" .. TF(st.tauntLit))
    add("fury=" .. (FuryUp(now) and "on" or "off") .. " taunt=" .. tostring(st.taunt):gsub(" ", "_")
        .. " offtank=" .. (db.protOffTank == true and "on" or "off"))
    add("swiftField=" .. ((db.protSwift ~= false and S.Has("swiftJudgement")) and "on" or "off")
        .. " swiftCd=" .. tostring(S.Ready("swiftJudgement") or "?"))
    add("card=" .. (not ns.MissCardsOn(db) and "off(missCards)" or db.protTauntCard == false and "off"
        or (not active and noTal or (S.linesWhy == nil and "on" or ("nolines:" .. tostring(S.linesWhy))))))
    local rf = st.rf == true and "up" or (st.rf == false and "none" or "?")
    if st.rf == true and st.rfUntil then rf = rf .. ":" .. math.max(0, math.floor((st.rfUntil - now) / 60)) .. "m" end
    local noRFState = db.combatWarnings == false and "off(warnings)"
        or (db.protNoRF == false and "off"
            or (not active and noTal or (NativeRF() and "on(native)" or "on(fallback)")))
    add("rf=" .. rf .. (st.rfWhy and ("(" .. st.rfWhy .. ")") or "")
        .. (st.rfRezPending and "/rez" or "") .. " noRF=" .. noRFState)
    add("mana=" .. tostring(mana.why):gsub(" ", "_"))
    add("natives=" .. (natives.built and "built" or tostring(natives.why):gsub(" ", "_")) .. " tries=" .. natives.tries)
    local sealFieldState = not SealShown() and "twist"
        or ((tiles.shield and FrameSeen(shieldAnchor.frame, tiles.shieldShown or tiles.sealShown or unlocked.on.shield)
            and FrameSeen(tiles.shield.seal, tiles.sealShown)) and "own(seen)" or "own(unseen)")
    add("sealfield=" .. sealFieldState .. " sealWarn=" .. (tiles.shield and tiles.shield.sealWarnShown and "on" or "off"))
    -- What the tiles draw now (the charges' chip, the strikes' marks, the taunt's head, the notice).
    local sh, ta = tiles.shield, tiles.taunt
    add("chip=" .. tostring(st.chip or "-") .. " marks=" .. tostring(sh and sh.done or "-") .. "/" .. Target()
        .. " head=" .. tostring(sh and sh.plaque.activeWord or "-"):gsub(" ", "_") .. "/" .. tostring(sh and sh.plaque.activePalette or "-"))
    add("label=" .. tostring(ta and ta.label.activeWord or "none"):gsub(" ", "_") .. "/" .. tostring(ta and ta.label.activePalette or "-")
        .. " redoubtChip=" .. tostring(natives.redoubtChip or "-") .. " reckChip=" .. tostring(natives.reckChip or "-")
        .. " manaFace=" .. ((mana.frame and mana.frame.hpNotice) and "notice:guard" or (mana.frame and "plate" or "notBuilt")))
    add("auraFlow=" .. (natives.auraFlow and (natives.flowActive and ("flow:" .. tostring(natives.flowDir or "-")) or "paused") or "fallback")
        .. " protVeng=" .. (P.VengeanceHosted() and "hosted" or "off"))
    if P.error then add("error=" .. P.error) end
end

-- ---------------------------------------------------------------------------------------------
-- The option page PALADIN > Protection and its sample.
-- ---------------------------------------------------------------------------------------------
local function BuildPage(page, kit)
    local LL = kit.L
    local function ModeGet(key) return function() return TileMode(Db()[key]) end end
    local function ModeSet(key)
        return function(v)
            ns.SetOption(key, v)
            if ns.Specs and ns.Specs.OnOption then pcall(ns.Specs.OnOption) end
            if key == "protTaunt" and ns.Hammer and ns.Hammer.Update then pcall(ns.Hammer.Update) end
            if ns.OptionsChanged then ns.OptionsChanged() end
        end
    end
    local modeChoices = { { "auto", LL.PROT_AUTO }, { "on", LL.PROT_ON }, { "off", LL.PROT_OFF } }
    local function ShieldAuto() return TileMode(Db().protShield) ~= "on" end
    local function TauntAuto() return TileMode(Db().protTaunt) ~= "on" end
    kit.Heading(page, LL.SEC_PROT_SHIELD, 20925)
    kit.SegmentRow(page, "protShield", LL.PROT_SHIELD, LL.PROT_SHIELD_TIP, 180, modeChoices, nil, nil, nil,
        ModeGet("protShield"), ModeSet("protShield"))
    kit.Needs(kit.SegmentRow(page, "protStrikes", LL.PROT_STRIKES, LL.PROT_STRIKES_TIP, 180,
        { { "auto", LL.PROT_AUTO }, { 1, "1" }, { 2, "2" } }, nil, LL.PROT_STRIKES_HINT), "holyShield", "shieldsworn")
    kit.Needs(kit.ToggleRow(page, "protCharges", LL.PROT_CHARGES, LL.PROT_CHARGES_TIP), { "holyShield", when = ShieldAuto })
    kit.Needs(kit.ToggleRow(page, "protAuras", LL.PROT_AURAS, LL.PROT_AURAS_TIP), { "holyShield", when = ShieldAuto }, { "redoubt", "reckoning" })
    if ns.RetShock and LL.RET_VENG_OPT then
        kit.Needs(kit.ToggleRow(page, "retVengeance", LL.RET_VENG_OPT, LL.RET_VENG_TIP), "vengeance")
    end
    kit.Needs(kit.ToggleRow(page, "protBlock", LL.PROT_BLOCK, LL.PROT_BLOCK_TIP), "holyShield", "shieldsworn")
    kit.Heading(page, LL.SEC_PROT_TAUNT, 20271)
    kit.SegmentRow(page, "protTaunt", LL.PROT_TAUNT, LL.PROT_TAUNT_TIP, 180, modeChoices, nil, nil, nil,
        ModeGet("protTaunt"), ModeSet("protTaunt"))
    kit.Needs(kit.ToggleRow(page, "protSwift", LL.PROT_SWIFT, LL.PROT_SWIFT_TIP), { "holyShield", when = TauntAuto }, "swiftJudgement")
    kit.Needs(kit.ToggleRow(page, "protOffTank", LL.PROT_OFFTANK, LL.PROT_OFFTANK_TIP, LL.PROT_OFFTANK_HINT), { "holyShield", when = TauntAuto })
    local function NeedHS(row) return kit.Needs(row, "holyShield") end
    local function NeedTB(row) return kit.Needs(row, "holyShield", "templarsBulwark") end
    if ns.TankCDs and ns.TankCDs.BuildOptions then ns.TankCDs.BuildOptions(page, kit, "PALADIN", NeedTB) end
    -- At the nameplates: the same section, the same rows as the warrior's and the bear's (Plates.lua).
    if ns.Plates and ns.Plates.BuildThreatOptions then ns.Plates.BuildThreatOptions(page, kit, "PALADIN", NeedHS) end
    kit.Heading(page, LL.SEC_PROT_REMIND, 25780)
    kit.Needs(kit.ToggleRow(page, "protNoRF", LL.PROT_NO_RF, LL.PROT_NO_RF_TIP), "holyShield")
    kit.Needs(kit.ToggleRow(page, "protShieldWarn", LL.PROT_SHIELD_WARN, LL.PROT_SHIELD_WARN_TIP), "holyShield")
    -- 0 turns both off, and they say "Off" there (SpecKit.OffAtZero).
    local Off = kit.OffAtZero or function(format) return format end
    kit.Needs(kit.SliderRow(page, "protRFMin", LL.PROT_RF_MIN, LL.PROT_RF_MIN_TIP, 0, 15, 1,
        Off(function(v) return LL.PROT_MINUTES:format(v) end), true), "holyShield")
    kit.Needs(kit.SliderRow(page, "protLowMana", LL.PROT_MANA, LL.PROT_MANA_TIP, 0, 0.5, 0.05, Off(kit.Percent), true), "holyShield")
    kit.PaladinCues(page)
end

local function PageSample(parent)
    local f = CreateFrame("Frame", nil, parent)
    local shield = ShieldFace(f, nil, true)
    PaintShieldSample(shield)
    local taunt = TauntFace(f)
    taunt.isPageSample = true
    PaintTauntSample(taunt)
    f.shield, f.taunt = shield, taunt
    -- The shield and taunt rows share a centre line in both the menu and the guide.
    -- Either side can carry the two aura fields when the player mirrors the dock.
    local function Lay()
        local sw, tw = shield.Lay(), taunt.Lay()
        -- Reckoning and Redoubt are what reaches out furthest.
        local wing, gap = C.SEAL_W, S.CardRoom() < 0 and 10 or 24
        local shieldH = C.H
        f:SetSize(math.max(sw + 2 * wing, tw), shieldH + gap + C.TAUNT_H)
        shield.frame:ClearAllPoints()
        shield.frame:SetPoint("BOTTOM", f, "BOTTOM", 0, C.TAUNT_H + gap)
        taunt.frame:ClearAllPoints()
        taunt.frame:SetPoint("BOTTOM", f, "BOTTOM", 0, 0)
    end
    function f:Extent() return 0, 0, 0, 0 end
    function f:Refresh()
        local db = Db()
        Lay()
        shield.Refresh()
        taunt.Refresh()
        shield.frame:SetAlpha(TileMode(db.protShield) ~= "off" and 1 or 0.3)
        taunt.frame:SetAlpha(TileMode(db.protTaunt) ~= "off" and 1 or 0.3)
    end
    f:Refresh()
    return f
end
P.PageSample = PageSample
P.GuideSample = PageSample

S.Page({ key = "prot", group = "paladin", name = L.PAGE_PROT, module = m, order = 10, build = BuildPage, sample = PageSample,
    icon = S.SPEC_ICON.prot, sub = L.PAGE_SUB_PROT })

-- Everything counted so far forgotten (a new character's session; the tests between their cases).
-- Where Hammer of Wrath, Exorcism and Holy Wrath stand for a Protection paladin (Hammer.lua, Host): right of
-- the taunt tile, while that tile is up for this player; nil leaves them at the twist tile.
-- Righteous Fury as known: false once it is gone, also once its known end has passed in a fight, where its aura is
-- not read (else TAUNT stands at a plate after it ran out mid-pull).
function P.RFDown()
    if st.rf == true and st.rfUntil and st.rfUntil <= Now() then
        st.rf, st.rfUntil, st.rfJustExpired = false, nil, true
    end
    return st.rf == false
end

function P.HostFrame()
    if not (TauntOn() and tiles.taunt and tiles.taunt.frame) then return nil end
    -- Beside the last field that stands: without Swift Judgement (not learned, or switched off) right of Judgement,
    -- no empty slot between.
    if Db().protSwift ~= false and S.Has("swiftJudgement") then return tiles.taunt.swift end
    return tiles.taunt.judge
end

-- Left edge of the taunt tile (always Judgement, even when Swift Judgement stands beside it).
function P.LeftHostFrame()
    if not (TauntOn() and tiles.taunt and tiles.taunt.frame) then return nil end
    return tiles.taunt.judge
end

function P.Reset()
    st.hs = { at = nil, blocks = 0, maybe = 0, sounded = false, rank = nil, echoes = 0 }
    st.strikes, st.strikeAt, st.strikeRank = 0, nil, nil
    st.furyAt, st.furyRank, st.sealRank, st.judgeRank, st.consAt = nil, nil, nil, nil, nil
    st.casts, st.results, st.guid, st.guidN = {}, {}, {}, 0
    st.rf, st.rfUntil, st.rfAt, st.rfWhy, st.died, st.rfRezPending, st.rfShown, st.rfRetry, st.rfJustExpired =
        nil, nil, nil, "unread", false, false, nil, nil, nil
    rfTimer = false
    rfTimerTok = rfTimerTok + 1
    st.tile, st.taunt, st.block = "-", "-", "-"
    st.tileKind, st.tileLit, st.shownNoted, st.noShieldAt, st.chip = nil, nil, nil, nil, nil
    if S.Hinting("protNoShield") then S.Unhint("protNoShield") end
    if S.Hinting("protNoRF") then S.Unhint("protNoRF") end
    if S.Hinting("protRFLow") then S.Unhint("protRFLow") end
    P.error = nil
    mana.probed, mana.why = nil, "off"
end

-- For the tests: the faces and what they were built from.
P.C = C
P.Natives = function() return natives end

return P
