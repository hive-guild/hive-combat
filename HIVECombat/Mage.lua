-- Mage.lua: Arcane, Fire and Frost/Frostfire tiles for WoW Forever mages.
--
-- Each tile is one card, its head and its picture the spell to press next:
--   * Arcane: BLAST, WRATH / TOO LATE, FIRE BLAST, CONSERVE, MISSILES, with the Arcane Charges as marks and their 18 s as its time.
--   * Fire: FIRE BLAST, ARCANE, PYRO 1.5s, MISSILES, HOLD or BUILD. At its left Heating Up's stacks, at its right the Scorch
--     timer or Fire Blast's cooldown. A row keeps the stacks on Fire Blast.
--   * Frost: SHATTER (Frostbolt), then LANCE, or LANCE x4, with Fingers of Frost's charges, CONE, BARRIER, SNAP or FROST.
--
-- Grounded in WoW Forever game data (wowsims/forever a73af71451):
--   * Arcane:
--     - Arcane Blast (400574..1239700, 1.5 s cast) stacks Arcane Charges (400573) up to 4, lasting 18 s from
--       the FIRST stack; nothing spends them (arcane_charge.go). Tracked cleanly from own casts!
--     - Arcane Wrath (1326079..1326082, 3.5 s cast, 6 s CD): HIVE checks whether the 18 s Arcane Charges window
--       still has enough time left (>= 3.8 s, or instant under Presence of Mind) so you never drop 4 stacks
--       mid-cast ("WRATH" vs. "TOO LATE").
--     - Burn / Conserve mode: in Auto mode, a native UnitPowerPercent(player, Mana, false, stepCurve) layer
--       (same proven mechanism as Prot.lua LowMana and PullLight.lua) overlays CONSERVE below the chosen mana %
--       without ever reading a secret mana value. CONSERVE replaces the Arcane Blast filler only: a due Arcane
--       Wrath stays WRATH and the stacks are built whatever the mana (arcaneFireFill.apl.json casts both without a
--       mana condition; only the Arcane Blast beyond them asks for mana, with Scorch in its place).
--     - Arcane Wrath from stacks, Auto: 4 with Heating Up (arcaneFireFill.apl.json builds them first), else 0, on
--       cooldown at any stack count (Pure Arcane, arcane.apl.json). Under Presence of Mind always Wrath (both files).
--     - Without Arcane Wrath (Deep Fire): one Arcane Blast stack is the point (deepFire.apl.json): AB UP while it runs,
--       BLAST once it is gone or about to go. In Auto that build has the Fire tile alone, which calls AB itself
--       between its Fire Blasts, before Missile Barrage (the file's order).
--     - A ready Fire Blast in range goes before every Arcane Blast (arcane.apl.json): FIRE BLAST, unless the Fire tile says it.
--     - Missile Barrage (talent 400588, buff 400589, 15 s): native HELPFUL|PLAYER AuraContainer overlay ("MISSILES").
--   * Fire (and Arcane-Fire / Frostfire hybrids):
--     - Heating Up (talent 400624, buff 400625, 20 s, max 3 stacks): Fire Blast (8 s CD) always grants +1 stack
--       on hit (+2 on crit), and 3 stacks cut Pyroblast from 6 s to 1.5 s (talents_fire.go).
--     - Native AuraContainer draws the exact stack count and drives a native SetApplicationBar gate:
--       3 stacks -> "PYRO 1.5s". FIRE BLAST whenever Fire Blast is ready and in range.
--   * Frost (and Frostfire):
--     - Fingers of Frost (talent 400647, buff 400669, 15 s): native AuraContainer highlights Ice Lance ("LANCE x4":
--       +300 % on a frozen target, 1240047; measured x4.05), only while Ice Lance is off its 8 s cooldown
--       (category 19, shared with Fire Blast; ice_lance.go:17-19).
--       By default SHATTER on the last charge: Frostbolt, and LANCE while that is cast (frost.apl.json: both use the charge).
--     - Winter's Chill (talent 11180, debuff 12579 on the target, up to 5 stacks, 15 s, spent by Cone of Cold):
--       native SetApplicationBar gate at exactly 5 stacks -> "CONE" while Cone of Cold is ready (frost.apl.json).
--     - SNAP only while Cone of Cold has at least 7 s left (frost.apl.json), by the own cast's time.
--     - Frostfire (Heating Up + Fingers of Frost, no Ice Barrier): no Frost tile in Auto. ffb.apl.json never casts Ice
--       Lance: it would take the proc from Frostfire Bolt and Fire Blast's shared cooldown with it.
--   * Improved Scorch (talent 11095): Fire Vulnerability (22959, 30 s, 1-5 stacks, each mage's own)
--     -> native NO SCORCH chip while missing on the enemy target, plus a native HARMFUL|PLAYER timer
--     (S.TimedStackFace + S.BindTimedStack + warning ColorCurve) showing remaining seconds and 1-5 stacks while
--     active: beside the Fire card, or on an anchor of its own (builds with Improved Scorch but no Fire tile).
--     - Ice Barrier (11426..13033, 30 s CD): native inverted missing-buff AuraContainer gate ("BARRIER") whenever
--       off cooldown and the shield is absent (including after an early break from damage).
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L

local M = {}
ns.Mage = M


local C = {
    TICK = 0.1,
    AB_WINDOW = 18.0,      -- Arcane Charges duration from first stack (spells_auto_gen.go 400573)
    AB_MAX = 4,
    WRATH_CAST = 3.5,      -- Arcane Wrath cast time (1326082 CastTimeMs 3500)
    WRATH_MARGIN = 0.3,    -- safety margin so 4 stacks do not expire before cast finishes
    WRATH_CD = 6,
    FB_CD = 8,
    BARRIER_CD = 30,
    LANCE_CD = 8,          -- Ice Lance (1240047 CategoryCooldownMs 8000, category 19 with Fire Blast)
    CONE_CD = 10,          -- Cone of Cold (10161 CategoryCooldownMs 10000)
    SNAP_LEFT = 7,         -- Cold Snap only while Cone of Cold still has this long to go (frost.apl.json)
    SNAP_CD = 600,         -- Cold Snap (12472, 10 min base CD; live CD read via GetSpellCooldown)
    AB_CAST = 1.5,         -- Arcane Blast cast time (400574..1239700): Deep Fire recasts once the stack ends sooner
    AB_CAST_MAX = 6,       -- safety timeout for a slowed or delayed Blast
    MISSILES_MAX = 6,      -- no readable clock: wait for the channel's end, never print a guessed duration
    WRATH_MAX = 10,        -- even a slowed Wrath must let go if the cast's end was missed
    FROSTBOLT_MAX = 10,    -- the same for a Frostbolt, slowed and pushed back
    PYRO_MAX = 15,         -- the same for a Pyroblast
    CHARGE_LAG = 0.15,     -- Fingers of Frost's charge goes a moment after the cast that used it
    TAG_W = 92,            -- missing-debuff chip under the tile (Warlock.lua NO IMMOLATE)
    TAG_H = S.TILE.TAG_H,
    SCORCH_ICON = 22959,   -- Fire Vulnerability (22959, Improved Scorch debuff icon)
    SCORCH_FALLBACK = 135827,   -- its icon by file, where the client does not tell it yet
    SCORCH_WARN_AT = 5,    -- warn below 6 s (amber at 3-5 s, ember red below 3 s)
    H = S.CARD.H,
}

S.Text({
    MAGE_PAGE_ARCANE = { "Arcane", "Arkan" },
    MAGE_PAGE_SUB_ARCANE = { "Arcane Blast, Arcane Wrath and mana", "Arkanschlag, Arkaner Zorn und Mana" },
    MAGE_PAGE_SUB_FIRE = { "Heating Up, Pyroblast and Scorch", "Aufheizen, Pyroschlag und Versengen" },
    MAGE_PAGE_SUB_FROST = {
        "Fingers of Frost, Ice Barrier and Cold Snap",
        "Eisige Finger, Eisbarriere und Kälteeinbruch",
    },
    MAGE_PAGE_FIRE = { "Fire", "Feuer" },
    MAGE_PAGE_FROST = { "Frost", "Frost" },
    MAGE_SEC_ARCANE = { "Arcane Blast & Wrath", "Arkanschlag & Arkaner Zorn" },
    MAGE_SEC_FIRE = { "Heating Up", "Aufheizen" },
    MAGE_SEC_FROST = { "Fingers of Frost & Barrier", "Eisige Finger & Barriere" },
    MAGE_AUTO = { "Auto", "Auto" },
    MAGE_ON = { "On", "An" },
    MAGE_OFF = { "Off", "Aus" },
    MAGE_ARCANE_TILE = { "Arcane Tile", "Arkan-Kachel" },
    MAGE_ARCANE = { "Arcane Tile", "Arkan-Kachel" },
    MAGE_ARCANE_TIP = {
        "Your Arcane Blast stacks and their 18 seconds. TOO LATE when there's no time left for Arcane Wrath.",
        "Deine Arkanschlag-Stacks und ihre 18 Sekunden. TOO LATE, wenn die Zeit für Arkanen Zorn nicht mehr reicht.",
    },
    MAGE_ARCANE_MODE = { "Show CONSERVE", "CONSERVE zeigen" },
    MAGE_ARCANE_MODE_TIP = {
        "CONSERVE asks for a cheap filler like Scorch. Auto does that on low mana.",
        "CONSERVE heißt: lieber ein günstiger Füller wie Versengen. Auto meldet das bei wenig Mana.",
    },
    MAGE_MODE_BURN = { "Never", "Nie" },
    MAGE_MODE_CONSERVE = { "Always", "Immer" },
    MAGE_CONSERVE_AT = { "CONSERVE below", "CONSERVE unter" },
    MAGE_CONSERVE_TIP = { "Mana below which Auto shows CONSERVE.", "Unter diesem Mana zeigt Auto CONSERVE." },
    MAGE_WRATH_AT = { "Arcane Wrath from", "Arkaner Zorn ab" },
    MAGE_WRATH_AT_TIP = {
        "Stacks you need for WRATH. Auto takes 4 with Heating Up, otherwise any.",
        "So viele Stacks braucht WRATH. Auto nimmt 4 mit Aufheizen, sonst jeden Stand.",
    },
    MAGE_FIRE_TILE = { "Fire Tile", "Feuer-Kachel" },
    MAGE_SCORCH_ANCHOR = { "Scorch", "Versengen" },
    MAGE_SCORCH_TIMER_ANCHOR = { "Scorch Timer", "Versengen-Timer" },
    MAGE_FIRE = { "Fire Tile", "Feuer-Kachel" },
    MAGE_FIRE_TIP = {
        "FIRE BLAST when it's ready, PYRO 1.5s at 3 stacks of Heating Up. ARCANE when that buff needs renewing.",
        "FIRE BLAST, wenn er bereit ist, PYRO 1.5s bei 3 Stacks Aufheizen. ARCANE, wenn dieser Buff erneuert "
            .. "werden muss.",
    },
    MAGE_FROST_TILE = { "Frost Tile", "Frost-Kachel" },
    MAGE_FROST = { "Frost Tile", "Frost-Kachel" },
    MAGE_FROST_TIP = {
        "SHATTER for Frostbolt on your last Fingers of Frost, then LANCE mid-cast. CONE at 5 Winter's Chill.",
        "SHATTER heißt Frostblitz auf den letzten Stack Eisige Finger, LANCE im Cast. CONE bei 5 Stacks Winterkälte.",
    },
    MAGE_FOF_MODE = { "Fingers of Frost", "Eisige Finger" },
    MAGE_FOF_MODE_TIP = {
        "1 stack: SHATTER on the last one, then LANCE. 1-2 stacks: LANCE x4 on both, good for packs.",
        "1 Stack: SHATTER beim letzten, danach LANCE. 1–2 Stacks: LANCE x4 bei beiden, gut für Gruppen.",
    },
    MAGE_FOF_SHATTER = { "1 Stack (Shatter)", "1 Stack (Shatter)" },
    MAGE_FOF_ANY = { "1-2 Stacks", "1–2 Stacks" },
    MAGE_COLD_SNAP = { "Cold Snap", "Kälteeinbruch" },
    MAGE_COLD_SNAP_TIP = {
        "SNAP for 3 seconds after Cone of Cold, when the reset is worth the most.",
        "SNAP für 3 Sekunden nach Kältekegel. Dann bringt das Zurücksetzen am meisten.",
    },
    MAGE_WRATH_ANY = { "0+", "0+" },
    MAGE_SCORCH = { "No Scorch", "Kein Versengen" },
    MAGE_SCORCH_TIP = {
        "NO SCORCH in combat when your Fire Vulnerability is missing.",
        "NO SCORCH im Kampf, wenn deine Feuerverwundbarkeit fehlt.",
    },
    MAGE_SCORCH_TIMER = { "Scorch Timer", "Versengen-Timer" },
    MAGE_SCORCH_TIMER_TIP = {
        "Stacks and time left of your Fire Vulnerability. Amber under 5 s, red under 3 s.",
        "Stacks und Restzeit deiner Feuerverwundbarkeit. Unter 5 s orange, unter 3 s rot.",
    },
    MAGE_BARRIER = { "Ice Barrier", "Eisbarriere" },
    MAGE_BARRIER_TIP = {
        "BARRIER when it's ready and you don't have it up.",
        "BARRIER, wenn sie bereit ist und gerade fehlt.",
    },
    MAGE_BARRIER_MODE = { "Renew Barrier", "Barriere erneuern" },
    MAGE_BARRIER_MODE_TIP = {
        "Shield: as soon as it breaks. Frigid Power: only when its 60-second damage buff runs out.",
        "Schild: sobald er bricht. Frigid Power: erst wenn der 60-Sekunden-Schadensbuff ausläuft.",
    },
    MAGE_BARRIER_SHIELD = { "Shield (+20%)", "Schild (+20 %)" },
    MAGE_BARRIER_FRIGID = { "Frigid Power (60 s)", "Frigid Power (60 s)" },
})

S.WatchKnown("arcaneBlast", "arcaneWrath", "arcaneMissiles", "fireBlast", "pyroblast", "iceLance", "iceBarrier", "frostfireBolt",
    "coneOfCold", "scorch", "coldSnap")
S.Watch("arcaneWrath", C.WRATH_CD)
S.Watch("fireBlast", C.FB_CD)
S.Watch("iceBarrier", C.BARRIER_CD)
S.Watch("iceLance", C.LANCE_CD)
S.Watch("coneOfCold", C.CONE_CD)
S.Watch("coldSnap", C.SNAP_CD)
-- Fire Blast and Ice Lance share category 19: an answer for one frees the other as the client tells it, Improved
-- Fire Blast's shorter cooldown included (Specs.lua S.Share).
S.Share("fireLance", "fireBlast", "iceLance")

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    PLAYER_DEAD = true,
    UNIT_SPELLCAST_START = true,
    UNIT_SPELLCAST_STOP = true,
    UNIT_SPELLCAST_CHANNEL_START = true,
    UNIT_SPELLCAST_CHANNEL_UPDATE = true,
    UNIT_SPELLCAST_CHANNEL_STOP = true,
    UNIT_SPELLCAST_INTERRUPTED = true,
    UNIT_SPELLCAST_FAILED = true,
    UNIT_SPELLCAST_SUCCEEDED = true,
    SPELL_UPDATE_COOLDOWN = true,
    -- The target's own containers (Winter's Chill, Fire Vulnerability) listen to no target change: asked anew.
    PLAYER_TARGET_CHANGED = true,
    -- No UNIT_POWER_FREQUENT: the tile's own tick (0.1 s) sets the CONSERVE curve already; the event added the same
    -- work on every change of mana.
}

local m = S.Module({
    key = "mage",
    classes = { MAGE = true },
    tile = true,
    defaults = {
        mageArcane = "auto",
        mageArcaneMode = "auto",
        mageConserveAt = 0.35,
        mageWrathAt = -1,      -- Auto (a number, as the choices saved before 1.3.1 are; WrathNeed)
        mageFire = "auto",
        mageFrost = "auto",
        mageFrostFoF = "shatter",
        mageColdSnap = true,
        mageBarrier = true,
        mageBarrierMode = "shield",
        mageScorch = true,
        mageScorchTimer = true,
    },
    events = EVENTS,
})
M.module = m
S.Want(EVENTS)

local Db, Num, TF = S.Db, S.Num, S.TF

local TargetEnemy = S.TargetEnemy

-- Whether a tile is wanted, and why (for /hc check): the setting, else what is learned.
local function Want(v, keys)
    if v == "on" then return true, "option:on" end
    if v == "off" then return false, "option:off" end
    for _, key in ipairs(keys) do
        if S.Has(key) then return true, "auto:" .. key end
    end
    return false, "noTalent:" .. table.concat(keys, "+")
end
local ARCANE_KEYS, FIRE_KEYS, FROST_KEYS = { "arcanePower", "missileBarrage" }, { "heatingUp" }, { "fingersOfFrost", "iceBarrier" }
-- Deep Fire (16/32/3) takes Missile Barrage alongside Heating Up without Arcane Power:
-- show MISSILES right on the Fire tile instead of forcing a second Arcane tile in Auto mode.
local function ArcaneWhy()
    local v = Db().mageArcane
    if v == "on" then return true, "option:on" end
    if v == "off" then return false, "option:off" end
    if S.Has("arcanePower") then return true, "auto:arcanePower" end
    if S.Has("missileBarrage") then
        if S.Has("heatingUp") or S.Has("fingersOfFrost") then return false, "hybrid:fire/frost" end
        return true, "auto:missileBarrage"
    end
    return false, "noTalent:" .. table.concat(ARCANE_KEYS, "+")
end
-- Arcane Fire spends Heating Up on Pyroblast inside the Arcane cycle.
-- Frostfire keeps its own two-stack HOLD BLAST gate on the Fire card.
local function ArcaneFire()
    local db = Db()
    return db.mageFire == "auto" and db.mageArcane ~= "off" and S.Has("arcanePower")
        and S.Has("heatingUp") and not S.Has("fingersOfFrost")
end
local function FireWhy()
    if ArcaneFire() then return false, "hybrid:arcaneTile" end
    return Want(Db().mageFire, FIRE_KEYS)
end
local function FrostWhy()
    local v = Db().mageFrost
    -- Frostfire (0/29/22): Fingers of Frost go to Frostfire Bolt, never to Ice Lance (ffb.apl.json); the Fire tile
    -- has its HOLD BLAST.
    if v ~= "on" and v ~= "off" and S.Has("heatingUp") and S.Has("fingersOfFrost") and not S.Has("iceBarrier") then
        return false, "frostfire:fireTile"
    end
    return Want(v, FROST_KEYS)
end
local function ArcaneOn() return S.Stands(m) and (ArcaneWhy()) end
local function FireOn() return S.Stands(m) and (FireWhy()) end
local function FrostOn() return S.Stands(m) and (FrostWhy()) end
M.ArcaneOn, M.FireOn, M.FrostOn = ArcaneOn, FireOn, FrostOn

local journal = S.Journal(m)
local Say, Fail = journal.Say, journal.Fail
M.said = journal.said
-- ---------------------------------------------------------------------------------------------
-- State: plain timestamps and counts from the mage's own casts.
-- ---------------------------------------------------------------------------------------------
local st = {
    abStart = nil, abStacks = 0,
    pomActive = false,
    wrathCasting = false,
    abCastUntil = nil,
    frostboltUntil = nil, settleUntil = nil,
    arcaneState = "BLAST",
    fireState = "BUILD",
    manaWhy = "off",
    mbWhy = "none", huWhy = "none", huStackWhy = "none", fofWhy = "none", barrierWhy = "none",
    coneWhy = "none", scorchWhy = "none", snapWhy = "none",
    lanceReady = false, coneArmed = false, scorchArmed = false, conserveHeld = false, snapOn = false,
}
M.state = st

local function ClearMissiles()
    st.missilesUntil, st.missilesGuid, st.missilesTimed = nil, nil, nil
end

local function Channeling(now)
    if st.missilesUntil and now >= st.missilesUntil then ClearMissiles() end
    return st.missilesUntil ~= nil
end

local function BlastTime(now)
    return S.CastRemaining(now) + (S.CastSeconds("arcaneBlast") or C.AB_CAST)
end

-- From how many stacks Arcane Wrath is due: the player's choice, or Auto by the build (Arcane-Fire has Heating Up).
local function WrathNeed()
    local v = tonumber(Db().mageWrathAt) or -1
    if v >= 0 then return v end
    return S.Has("heatingUp") and C.AB_MAX or 0
end

local arcaneDec = {}
local STACKS_GE = { [0] = "stacks>=0", "stacks>=1", "stacks>=2", "stacks>=3", "stacks>=4", "stacks>=5" }
local STACKS_LT = { [0] = "stacks<0", "stacks<1", "stacks<2", "stacks<3", "stacks<4", "stacks<5" }
local function ArcaneState(now, enemy)
    if st.wrathUntil and now >= st.wrathUntil then
        st.wrathCasting, st.wrathGuid, st.wrathUntil = false, nil, nil
    end
    local stacks = 0
    local left = 0
    if st.abStart then
        left = st.abStart + C.AB_WINDOW - now
        if left > 0 then
            stacks = math.min(C.AB_MAX, st.abStacks)
        else
            st.abStart, st.abStacks, left = nil, 0, 0
        end
    end
    local pom = st.pomActive == true
    local db = Db()
    local wrathKnown = S.Knows("arcaneWrath") == true
    local wrathReady = wrathKnown and S.Castable("arcaneWrath")
    local wrathNeed = WrathNeed()
    local mode = db.mageArcaneMode or "auto"
    -- 0+: Wrath on cooldown at any stack count (arcane.apl.json), no stack window to guard.
    local anyStacks = wrathNeed <= 0

    local d = arcaneDec
    d.wrathReady = wrathReady
    d.stacks = stacks
    d.left = left
    d.state = "BLAST"
    d.palette = "wait"
    d.glow = false
    d.mode = mode
    d.why = nil
    -- The Arcane Blast beyond the stacks, which gives way to CONSERVE; building them does not. Pure Arcane (0+) has no
    -- number of its own to reach: the full four.
    -- Every other state keeps its word: TOO LATE says what CONSERVE would hide.
    d.filler = false
    if Channeling(now) then
        d.state, d.palette, d.why, d.far = "HOLD", "swing", "missiles", false
        d.left = st.missilesTimed and st.missilesUntil - now or 0
        return d
    end
    if S.Knows("arcaneBlast") == false then
        -- Missile Barrage comes before Arcane Blast on the way to 60: the card waits for its proc.
        d.state, d.why, d.far = "WAIT", "noSpell:arcaneBlast", false
        return d
    end
    if enemy == nil then enemy = TargetEnemy() end
    if enemy == false and not st.wrathCasting then
        d.far, d.why = true, "noEnemy"
        return d
    end
    -- Look one cast ahead only while a confirmed Blast is still running. Its mark
    -- and the charge clock belong to SUCCEEDED, even if the player queues Wrath.
    local remaining = wrathKnown and not anyStacks and S.CastRemaining(now) or 0
    local pending = st.abCastUntil and now < st.abCastUntil and remaining > 0 and left > remaining
    local nextStacks = pending and math.min(C.AB_MAX, stacks + 1) or stacks
    -- d.why: the reason in a word or two, for /hc check (never a number the game protects: own casts and timers only).
    if st.wrathCasting then
        -- Already casting an Arcane Wrath that started in time: hold WRATH instead of flashing TOO LATE mid-cast.
        d.state, d.palette, d.why = "WRATH", "twist", "casting"
    elseif pom and wrathReady then
        -- The next cast takes Presence of Mind: Arcane Wrath, whatever the stacks (arcane/arcaneFireFill.apl.json).
        d.state, d.palette, d.glow, d.why = "WRATH", "twist", true, "pom"
    elseif nextStacks >= wrathNeed and wrathKnown then
        if wrathReady then
            local enoughTime = anyStacks or left >= remaining + (S.CastSeconds("arcaneWrath") or C.WRATH_CAST) + C.WRATH_MARGIN
            if enoughTime then
                d.state, d.palette, d.glow, d.why = "WRATH", "twist", true, STACKS_GE[wrathNeed] or ("stacks>=" .. wrathNeed)
                if stacks < wrathNeed then d.why = "afterBlast" end
            elseif left > 0 then
                d.state, d.palette, d.why = "TOO LATE", "warn", "left<cast"
            else
                d.state, d.palette, d.why = "BLAST", "swing", "wrath:cd"
            end
        else
            d.state, d.palette, d.why = "BLAST", "swing", "wrath:cd"
        end
    elseif S.Knows("arcaneWrath") == false then
        -- No Arcane Wrath (Deep Fire with Missile Barrage): one stack is the point; recast once it ends before a cast.
        if stacks > 0 and left > BlastTime(now) then
            d.state, d.palette, d.why = "AB UP", "wait", "noWrath:stack up"
        else
            d.state, d.palette, d.glow, d.why = "BLAST", "twist", true, "noWrath:recast"
        end
    else
        -- No stack yet: start the window now, filled and lit; a stack up: the window runs.
        d.state, d.palette, d.glow = "BLAST", stacks > 0 and "swing" or "twist", stacks == 0
        d.why = wrathKnown and (STACKS_LT[wrathNeed] or ("stacks<" .. wrathNeed)) or "wrath?"
    end
    if d.state == "BLAST" then
        -- Too few stacks, or a window that ends before another cast lands in it: this one is worth its mana.
        local full = wrathKnown and (anyStacks and C.AB_MAX or wrathNeed) or 1
        d.filler = stacks >= full and left > BlastTime(now)
        -- One that builds the stacks is to be pressed; over the full stacks the window just runs.
        if d.palette == "swing" and not d.filler then d.palette = "twist" end
    end
    -- A ready Fire Blast in range goes before every Arcane Blast, also before those that build the stacks (arcane.apl.json,
    -- arcaneFireFill.apl.json); a due Arcane Wrath goes first. With the Fire tile on, that one says so.
    local blocked = not pom and not st.wrathCasting and S.Moving(d.state == "WRATH" and "arcaneWrath" or "arcaneBlast")
    -- The Fire filler can spend a global before Wrath if the window
    -- will still cover the whole cast. Never take Presence of Mind.
    local spare = d.state == "WRATH" and ArcaneFire() and not (pom or st.wrathCasting)
        and left >= remaining + 1.5 + (S.CastSeconds("arcaneWrath") or C.WRATH_CAST) + C.WRATH_MARGIN
    if (d.state == "BLAST" or d.state == "AB UP" or blocked or spare) and not FireOn() and S.Castable("fireBlast")
        and enemy == true and S.InRange("fireBlast") == true then
        d.state, d.palette, d.glow, d.why, d.filler = "FIRE BLAST", "twist", true, "fb:ready", false
    elseif blocked and d.state ~= "TOO LATE" then
        d.palette, d.glow, d.why, d.filler = "wait", false, "moving", false
    end
    -- Conserve by hand: the Arcane Blast filler gives way, a due Arcane Wrath and the stacks do not.
    if mode == "conserve" and d.filler then
        d.state, d.palette, d.glow, d.why = "CONSERVE", "wait", false, "mode:conserve"
    end
    -- Out of its range the word stays, dark.
    d.far = d.why ~= "casting" and (d.state == "WRATH" and S.Far("arcaneWrath") or d.state == "BLAST" and S.Far("arcaneBlast"))
    if d.far then d.palette, d.glow = "wait", false end
    return d
end
M.ArcaneState = ArcaneState

-- Deep Fire (Arcane Blast learned, no Arcane Wrath) keeps one Arcane Blast stack up, 12 % of Intellect as spell damage
-- (deepFire.apl.json): due once the window is gone or ends before another cast, and not while that cast runs. With the
-- Arcane tile on, that one says so.
local function BlastDue(now)
    if not (S.Knows("arcaneBlast") == true and S.Knows("arcaneWrath") == false) then return false, "off" end
    if ArcaneOn() then return false, "arcaneTile" end
    if st.abCastUntil and now < st.abCastUntil then return false, "casting" end
    if st.abStart and st.abStart + C.AB_WINDOW - now > BlastTime(now) then return false, "up" end
    if not st.pomActive and S.Moving("arcaneBlast") then return false, "moving" end
    if S.Usable("arcaneBlast") ~= true then return false, "oom" end
    return true, "due"
end
M.BlastDue = BlastDue

-- ---------------------------------------------------------------------------------------------
-- The card: one picture under a head, both the spell to press next.
-- ---------------------------------------------------------------------------------------------
local function BaseTile(parent, isSample, pair)
    local K = S.Kit()
    if not K then return nil end
    local t = { parent = parent, isSample = isSample }
    S.CardOnly(t, pair)
    S.HeadPlates(t, parent, { "wait", "twist", "swing", "warn" })
    -- The tile holds the game's aura containers: laid out of a fight only (Relay).
    function t.Lay() return (S.CardLay(t)) end
    return t
end



-- Laid anew only where the highlight's kind or the side of the Scorch timer changed, and out of a fight.
local function Relay(t)
    if (t.layKind ~= S.GlowKind() or (t.Side and t.Side() ~= t.timerSide)) and not S.Locked() then
        local w = t.Lay()
        if t.anchor then t.anchor.w = w end
    end
    S.SyncGateGlows(t)
end

-- The word, its spell's picture (lit or waiting; sweep false: without its cooldown) and whether it is highlighted.
local function Paint(t, word, palette, spell, lit, glow, sweep, mayCover)
    S.HeadSay(t, word, palette, spell)
    S.CardSpell(t.main, spell, sweep)
    S.Lit(t.main, lit)
    Relay(t)
    local kind = S.GlowKind()
    -- A native PYRO can take over while Fire Blast is still ready. Only
    -- an inset highlight can be covered by the game's head in that case.
    if S.CARD.ROW and kind == "proc" and t.huWrap and spell == "fireBlast" then kind = "corners" end
    -- At two charges the native FROST head must also cover SNAP's highlight.
    if mayCover and kind == "proc" then kind = S.CARD.ROW and "corners" or "rim" end
    S.GlowOn(t, glow, kind)
end

-- ---------------------------------------------------------------------------------------------
-- What the game or a curve draws over the card: the mana step curve (CONSERVE), Missile Barrage, Heating Up,
-- Fingers of Frost, Winter's Chill, the missing Ice Barrier. Each brings its own picture and covers all under it.
-- ---------------------------------------------------------------------------------------------
local manaCurve, manaCurveFor
local function ManaCurve(share)
    if manaCurve and manaCurveFor == share then return manaCurve end
    local util = _G.C_CurveUtil
    local types = Enum and Enum.LuaCurveType
    if not (util and type(util.CreateCurve) == "function" and types and types.Step) then return nil, "no curve" end
    local ok, low = pcall(util.CreateCurve)
    if not (ok and low and pcall(low.SetType, low, types.Step) and pcall(low.AddPoint, low, 0, 1)
        and pcall(low.AddPoint, low, share, 0)) then
        return nil, "curve refused"
    end
    manaCurve, manaCurveFor = low, share
    return low
end

-- One native part of a tile: built once, out of a fight only (pending until then), a refusal noted and tried again.
local function Attach(t, key, why, build)
    if t[key .. "Built"] or t[key .. "Failed"] then return end
    if S.Locked() then t[key .. "Pending"] = true; return end
    t[key .. "Pending"] = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t[key .. "Failed"], st[why] = true, whyA; return end
    local ok, err = pcall(build)
    if not ok then
        t[key .. "Failed"], st[why] = true, tostring(err):sub(1, 28)
        S.RetryField(t, key, function() Attach(t, key, why, build) end)
        return
    end
    t[key .. "Built"], st[why] = true, "built"
end

local function Ids(rankKey)
    local ids = {}
    for _, id in ipairs(S.RANKS[rankKey]) do ids[id] = true end
    return ids
end

-- The game's container for one aura; init(button) hangs in the button what it shows with it.
local function Auras(host, unit, filter, key, rankKey, init)
    local box = CreateFrame("AuraContainer", nil, host, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
    box:SetSize(1, 1)
    box:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    if box:SetUnit(unit) == false then error("unit refused", 0) end
    local added = box:AddAuraGroup(key, filter, {
        maxFrameCount = 1,
        candidateFilters = { includeSpellIDs = Ids(rankKey) },
        layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
        initializeFrame = function(b)
            b:SetSize(1, 1)
            b:EnableMouse(false)
            init(b)
        end,
    })
    if added == false then error("group refused", 0) end
    box:Show()
    return box
end

-- A frame of the addon's own over the head, whose alpha a fight may set without touching the game's button.
local function Wrap(t, level, on)
    local wrap = CreateFrame("Frame", nil, t.parent)
    S.PlacePlaque(wrap, t.parent)
    wrap:SetSize(S.CARD.W, S.CARD.HEAD)
    wrap:SetFrameLevel(t.parent:GetFrameLevel() + level)
    wrap:Show()
    wrap:SetAlpha(on and 1 or 0)
    return wrap
end

-- A head with the picture of the spell it names (hold: that spell waits).
local function Cover(owner, at, level, palette, word, spell, hold)
    local face = CreateFrame("Frame", nil, owner, "DisableUntrustedLayoutScriptsTemplate")
    face:SetAllPoints(at)
    face:SetFrameLevel(level)
    S.HeadFill(face, S.Kit().PLAQUES[palette], word, "picture")
    S.HeadPicture(face, spell)
    if hold then
        local v = S.TILE.WAIT_SHADE
        face.hpPicture:SetDesaturated(true)
        face.hpPicture:SetVertexColor(v, v, v)
    end
    return face
end

-- The same shown by the game while the button's aura has min stacks and more (never hidden again over max).
local function Gate(b, wrap, up, min, max, ...)
    if not b.SetApplicationBar then return end
    local gate = CreateFrame("StatusBar", nil, b)
    gate:SetAllPoints(wrap)
    gate:SetFrameLevel(wrap:GetFrameLevel() + up)
    local face = Cover(gate, gate, wrap:GetFrameLevel() + up + 1, ...)
    b:SetApplicationBar(gate, { minApplications = min, maxApplications = max })
    return gate, face
end

-- The game hides its figure at one stack; this formatter keeps the last one's "1".
local countFormat
local function CountFormatter()
    if countFormat then return countFormat end
    local su = _G.C_StringUtil
    if not (su and type(su.CreateNumericRuleFormatter) == "function") then return nil end
    local ok, fmt = pcall(su.CreateNumericRuleFormatter)
    if ok and fmt and pcall(fmt.SetBreakpoints, fmt, { { threshold = 0, format = "" }, { threshold = 1, format = "%d" } }) then
        countFormat = fmt
    end
    return countFormat
end

-- The game's stacks as the picture's count, `level` over the tile, in the frame host. Returns the frame that shows or
-- hides it.
local function PictureCount(t, host, level, key, rankKey, max)
    local wrap = CreateFrame("Frame", nil, host)
    wrap:SetAllPoints(t.main)
    wrap:SetFrameLevel(t.parent:GetFrameLevel() + level)
    local chip
    local box = Auras(wrap, "player", "HELPFUL|PLAYER", key, rankKey, function(b)
        if b.SetApplicationCount then
            chip = S.NativeCount(b, t.main, { min = 1, max = max, formatter = CountFormatter() })
        end
    end)
    return wrap, box, chip
end

-- MISSILES while Missile Barrage is up.
local function AttachMissiles(t, key, why, on)
    Attach(t, key, why, function()
        local wrap = Wrap(t, 10, on)
        t[key .. "Box"] = Auras(wrap, "player", "HELPFUL|PLAYER", key, "missileBarrageBuff", function(b)
            Cover(b, wrap, wrap:GetFrameLevel() + 2, "twist", "MISSILES", "arcaneMissiles")
        end)
        t[key .. "Wrap"] = wrap
        t[key .. "Side"] = S.AuraSide(t.parent, key, "missileBarrageBuff", "arcaneMissiles")
        t.heldProc = t[key .. "Side"]
    end)
end

-- Heating Up (400625, up to 3 stacks). PYRO 1.5s from the third one on; before it the stacks themselves (AttachStacks).
local function AttachPyro(t)
    Attach(t, "hu", "huWhy", function()
        local wrap = Wrap(t, 14, true)
        t.huBox = Auras(wrap, "player", "HELPFUL|PLAYER", "HeatingUp3", "heatingUpBuff", function(b)
            Gate(b, wrap, 1, 3, 3, "twist", "PYRO 1.5s", "pyroblast")
        end)
        S.StackGlow(t, wrap, Ids("heatingUpBuff"), 3)
        t.huWrap = wrap
    end)
end

-- Its corners only. The field lies in the game's own aura button, which can still be closed to addons right after a fight.
local function JoinStacks(t)
    if t.huFace then pcall(S.Kit().Join, t.huFace.hpCell, t.huFace, S.CardRoom() < 0 and (t.timerSide == "left" and "left" or "right") or nil) end
end

-- Fire's row keeps the count on Fire Blast. The card and the Arcane hybrid have a separate field for it.
local function AttachStacks(t)
    if S.CARD.ROW and t.Side then
        Attach(t, "huPic", "huStackWhy", function()
            t.huPicWrap, t.huPicBox, t.huChip = PictureCount(t, t.main, 2, "HeatingUp", "heatingUpBuff", 3)
        end)
        return
    end
    Attach(t, "huSide", "huStackWhy", function()
        t.huSideBox = Auras(t.hu, "player", "HELPFUL|PLAYER", "HeatingUp", "heatingUpBuff", function(b)
            local face = CreateFrame("Frame", nil, b, "DisableUntrustedLayoutScriptsTemplate")
            face:SetSize(S.CARD.FIELD, S.CARD.FIELD)   -- of its own size: the figure is measured by it
            face:SetPoint("CENTER", t.hu, "CENTER", 0, 0)
            face:SetFrameLevel(t.hu:GetFrameLevel() + 5)
            face.hpCardW, face.hpCell = S.CARD.FIELD, S.Kit().Cell(face)
            local icon = face:CreateTexture(nil, "ARTWORK")
            icon:SetPoint("TOPLEFT", 1, -1)
            icon:SetPoint("BOTTOMRIGHT", -1, 1)
            face.icon = icon
            S.CardCrop(icon, face)
            pcall(b.SetIcon, b, icon)
            ns.UI.Unsnap(icon)
            ns.UI.IconVignette(face, icon, 1)
            local count, fmt = S.CountFigure(face), CountFormatter()
            if not (fmt and pcall(b.SetApplicationCount, b, count, { formatter = fmt })) then
                pcall(b.SetApplicationCount, b, count, {})
            end
            t.huFace, t.huCount = face, count
            JoinStacks(t)
        end)
    end)
end

-- Frostfire (0/28/23, ffb.apl.json step 5): HOLD BLAST whenever 2 Fingers of Frost stacks are banked, so that no Shatter
-- window goes to Fire Blast; under MISSILES and PYRO 1.5s.
local function AttachFfbHold(t)
    if not S.Has("fingersOfFrost") then return end
    Attach(t, "ffbHold", "ffbHoldWhy", function()
        local wrap = Wrap(t, 8)
        t.ffbHoldBox = Auras(wrap, "player", "HELPFUL|PLAYER", "FfbHoldFb", "fingersOfFrostBuff", function(b)
            Gate(b, wrap, 1, 2, 2, "wait", "HOLD BLAST", "fireBlast", true)
        end)
        t.ffbHoldWrap = wrap
    end)
end

-- Native inverted missing-buff gate for Ice Barrier (11426..13033, same proven sliding-clip pattern as MARK / NO FLAME):
-- shows BARRIER immediately whenever the shield is absent (even if broken early by damage) and Ice Barrier is castable.
local function AttachMissingBarrier(t)
    local function MissingWindow(groupKey, rankKey)
        local util = _G.AnchorUtil
        local axis = util and util.FlowLayoutAxis and util.FlowLayoutAxis.Horizontal
        local flow = util and util.FlowDirection
        if not (axis and flow and flow.Right and flow.Down) then error("no flow layout", 0) end
        -- Over the card and its count, under what Fingers of Frost shows: a charge runs out, the shield waits (the window
        -- is empty whenever the watched buff is active).
        local win = Wrap(t, 8)
        win:SetHeight(S.CARD.H)   -- as high as the card: the head brings the picture and the frame round it
        win:SetClipsChildren(true)
        local c = CreateFrame("AuraContainer", nil, win, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        if c:SetUnit("player") == false then error("unit refused", 0) end
        c:SetFlowLayoutAxis(axis)
        c:SetFlowLayoutAnchorPoint("TOPLEFT")
        c:SetFlowLayoutGrowthDirection(flow.Right, flow.Down)
        c:SetSize(1, S.CARD.HEAD)
        c:SetPoint("TOPRIGHT", win, "TOPLEFT", 1, 0)
        local added = c:AddAuraGroup(groupKey, "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = Ids(rankKey) },
            layout = { elementWidth = S.CARD.W + 1, elementHeight = S.CARD.HEAD, elementSpacing = -1 },
            initializeFrame = function(b)
                b:SetSize(S.CARD.W + 1, S.CARD.HEAD)
                b:SetAlpha(0)
                b:EnableMouse(false)
            end,
        })
        if added == false then error("group refused", 0) end
        c:Show()
        local tag = CreateFrame("Frame", nil, win, "DisableUntrustedLayoutScriptsTemplate")
        tag:SetSize(S.CARD.W, S.CARD.HEAD)
        tag:SetPoint("TOP", c, "TOPLEFT", S.CARD.W / 2, 0)
        tag.hpWord = S.HeadFill(tag, S.Kit().PLAQUES.twist, "BARRIER", "picture")
        S.HeadPicture(tag, "iceBarrier")
        return win, c, tag
    end
    Attach(t, "barrier", "barrierWhy", function()
        t.barrierWrap, t.barrierContainer, t.barrierTag = MissingWindow("IceBarrierMissing", "iceBarrier")
        t.frigidWrap, t.frigidContainer, t.frigidTag = MissingWindow("FrigidPowerMissing", "frigidPowerBuff")
    end)
end

-- Fingers of Frost (400669, up to 2 charges): the native count and two modes inside FingersOfFrostWrap (whose alpha
-- follows Ice Lance's 8 s cooldown):
--   * "shatter" (default): on the last charge Frostbolt, then Ice Lance (frost.apl.json: Ice Lance at 1 charge while an own
--     Frostbolt is cast, so that both use it). SHATTER and LANCE both stand from 1 charge on, the cast's start and end
--     changes between them (PaintFrost); FROST covers them at 2 (SetApplicationBar shows from minApplications on).
--   * "any": LANCE x4 on 1-2 charges (frost.apl.json, its group for three targets and more).
local function AttachFingersOfFrost(t)
    Attach(t, "FingersOfFrost", "fofWhy", function()
        local rank = "fingersOfFrostBuff"
        local wrap = Wrap(t, 10)
        local function Switch(parent)
            local frame = CreateFrame("Frame", nil, parent)
            frame:SetAllPoints(wrap)
            frame:SetFrameLevel(wrap:GetFrameLevel())
            frame:Show()
            frame:SetAlpha(0)
            return frame
        end
        local shatter, any = Switch(wrap), Switch(wrap)
        local bolt, lance = Switch(shatter), Switch(shatter)
        t.fofShatterBox = Auras(bolt, "player", "HELPFUL|PLAYER", "FingersOfFrostShatter", rank, function(b)
            t.fofShatterGate = Gate(b, wrap, 1, 1, 1, "twist", "SHATTER", "frostbolt")
        end)
        t.fofLanceBox = Auras(lance, "player", "HELPFUL|PLAYER", "FingersOfFrostLance", rank, function(b)
            t.fofLanceGate = Gate(b, wrap, 1, 1, 1, "twist", "LANCE", "iceLance")
        end)
        t.fofCoverBox = Auras(shatter, "player", "HELPFUL|PLAYER", "FingersOfFrostCover", rank, function(b)
            t.fofCoverGate = Gate(b, wrap, 3, 2, 2, "wait", "FROST", "frostbolt", true)
        end)
        t.fofAnyBox = Auras(any, "player", "HELPFUL|PLAYER", "FingersOfFrostAny", rank, function(b)
            Cover(b, wrap, wrap:GetFrameLevel() + 2, "twist", "LANCE x4", "iceLance")
        end)
        -- The charges on those pictures, and on the card's own while Ice Lance cools: there under BARRIER.
        local _
        _, t.FingersOfFrostBox, t.fofChip = PictureCount(t, wrap, 10, "FingersOfFrostStacks", rank, 2)
        _, t.fofBaseBox, t.fofBaseChip = PictureCount(t, t.main, 2, "FingersOfFrostWaiting", rank, 2)
        t.FingersOfFrostWrap, t.fofShatterWrap, t.fofAnyWrap = wrap, shatter, any
        t.fofBoltHead, t.fofLanceHead = bolt, lance
    end)
end

-- Winter's Chill (12579, own debuff on the target, max 5): a native gate at exactly 5 stacks -> CONE, inside a wrapper
-- whose alpha follows Cone of Cold's readiness. Nothing is read: the game draws it.
local function AttachWintersChill(t)
    if not S.Has("wintersChill") then return end
    Attach(t, "cone", "coneWhy", function()
        -- A state, not an order: how near the target stands nobody tells, and the cone reaches 10 yards. So its head is dark, and
        -- what Fingers of Frost asks for stands over it.
        local wrap = Wrap(t, 5)
        t.coneBox = Auras(wrap, "target", "HARMFUL|PLAYER", "WintersChill", "wintersChillDebuff", function(b)
            Gate(b, wrap, 1, 5, 5, "run", "CONE", "coneOfCold")
        end)
        t.coneWrap = wrap
    end)
end

-- Fire Vulnerability (22959, Improved Scorch):
--   * missing on the enemy target -> independent movable NO SCORCH chip (Specs.lua S.ChipAnchor);
--   * active on the enemy target -> native HARMFUL|PLAYER side timer (S.TimedStackFace + S.BindTimedStack + warning
--     ColorCurve) with its seconds and 1-5 stacks, at the right of the Fire card or on an anchor of its own.
-- Both depend on Improved Scorch + knowing Scorch (not Heating Up), so Deep Fire, Frostfire (0/29/22),
-- Arcane-Fire (31/20/0) and leveling Fire mages all get them automatically.
local function ScorchKnown()
    return S.Active(m) and S.Has("improvedScorch") and S.Knows("scorch") ~= false
end
local function ScorchOn()
    return ns.ClassDisplaysEnabled() and Db().mageScorch ~= false and ScorchKnown()
end
local function ScorchTimerConfigured() return Db().mageScorchTimer ~= false and ScorchKnown() end
local function ScorchTimerOn()
    return ns.ClassDisplaysOn() and ScorchTimerConfigured()
        and not S.UnifiedCardOwns("mageFire")
end
M.ScorchOn = ScorchOn
M.ScorchTimerOn = ScorchTimerOn

local Update -- forward declaration for chip callbacks
local scorchChip
scorchChip = S.ChipAnchor({
    key = "mageScorch", label = L.MAGE_SCORCH_ANCHOR, class = "MAGE", ownerKey = "mageFire", module = m,
    x = 0, y = S.CHIP_Y, w = C.TAG_W, h = C.TAG_H, fixedW = true,
    word = "NO SCORCH", decor = 2948,
    group = "FireVulnerability", unit = "target", filter = "HARMFUL|PLAYER", ranks = "fireVulnerability",
    enabled = ScorchOn,
    onUnlock = function(on)
        if on or scorchChip.frame then Update(ns.Now()) end
    end,
})
M.scorch, M.scorchAnchor = scorchChip, scorchChip.anchor

local scorchTimer = {
    wrap = nil, box = nil, unlock = nil,
    built = false, failed = false, pending = false, enabled = false,
    hostKind = "none", dockMode = nil, glowKind = nil,
    why = "none", armWhy = "none", warnTier = "none",
    warnCurve = nil, wholeFmt = nil,
}
M.scorchTimer = scorchTimer

local function ScorchTimerStatus()
    if scorchTimer.built then return "built" end
    if scorchTimer.failed then return "failed:" .. tostring(scorchTimer.why):sub(1, 12) end
    if scorchTimer.pending then return "pending" end
    return "none"
end

local function ApplyScorchWarnColor(b, secs)
    if not (b and secs and type(b.SetDurationText) == "function") then return "plain" end
    local util, types, makeColor = _G.C_CurveUtil, _G.Enum and _G.Enum.LuaCurveType, _G.CreateColor
    if scorchTimer.warnCurve == nil then
        scorchTimer.warnCurve = false
        if util and type(util.CreateColorCurve) == "function" and types and types.Step and type(makeColor) == "function" then
            local okC, curve = pcall(util.CreateColorCurve)
            if okC and curve then
                local UI = ns.UI
                local miss = UI.SIGNAL.miss.text
                local amber = UI.SIGNAL.amber.text
                local white = UI.COLOR.white
                local okSet = pcall(function()
                    curve:SetType(types.Step)
                    curve:AddPoint(0, makeColor(miss[1], miss[2], miss[3], 1))
                    curve:AddPoint(3, makeColor(amber[1], amber[2], amber[3], 1))
                    curve:AddPoint(C.SCORCH_WARN_AT + 1, makeColor(white[1], white[2], white[3], 1))
                end)
                if okSet then scorchTimer.warnCurve = curve end
            end
        end
    end
    local curve = scorchTimer.warnCurve
    if not curve then return "plain" end
    if scorchTimer.wholeFmt == nil then
        scorchTimer.wholeFmt = false
        local su = _G.C_StringUtil
        if su and type(su.CreateNumericRuleFormatter) == "function" then
            local okF, fmt = pcall(su.CreateNumericRuleFormatter)
            if okF and fmt and pcall(fmt.SetBreakpoints, fmt, { { threshold = 0, step = 1, format = "%d" } }) then
                scorchTimer.wholeFmt = fmt
            end
        end
    end
    local e = _G.Enum and _G.Enum.DurationTextBindingProperty
    local prop = e and e.RemainingDuration
    if prop == nil then prop = 0 end
    local opts = { textColor = { curve = curve, property = prop } }
    if scorchTimer.wholeFmt then opts.textFormatter = scorchTimer.wholeFmt end
    local ok1, res1 = pcall(b.SetDurationText, b, secs, opts)
    if ok1 and res1 ~= false then return "curve" end
    return "plain"
end

-- Fire Vulnerability's field: stacks, seconds and the line at its foot, the game's or a sample's.
local function ScorchFace(button, opts)
    opts = opts or {}
    opts.size, opts.fillParent, opts.foot, opts.icon = S.CARD.FIELD, true, true, C.SCORCH_ICON
    local face = S.TimedStackFace(button, opts)
    face.icon:SetTexture(S.SpellTexture(C.SCORCH_ICON) or C.SCORCH_FALLBACK)
    return face
end
local function AttachScorchTimer()
    if scorchTimer.built or scorchTimer.failed then return end
    if S.Locked() then scorchTimer.pending = true; return end
    scorchTimer.pending = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then scorchTimer.failed, scorchTimer.why = true, tostring(whyA):sub(1, 28); return end
    local ids = {}
    for _, id in ipairs(S.RANKS.fireVulnerability) do ids[id] = true end
    local ok, err = pcall(function()
        local wrap = CreateFrame("Frame", "HIVECombatMageScorchTimer", UIParent)
        wrap:SetFrameStrata("MEDIUM")
        wrap:SetSize(S.CARD.FIELD, S.CARD.FIELD)
        wrap:SetFrameLevel(S.AnchorFrame(M.anchors.fire):GetFrameLevel() + 6)   -- over its gray place
        wrap:Show()
        wrap:SetAlpha(0)
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetAllPoints(wrap)
        box:SetFrameLevel(wrap:GetFrameLevel() + 1)
        box:SetEnabled(false)
        if CustomAuraContainerAuraProcessingPolicy and box.SetAuraProcessingPolicy then
            box:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None)
        end
        if box:SetUnit("target") == false then error("unit refused") end
        local added = box:AddAuraSlot("MageFireVulnerability", "HARMFUL|PLAYER", {
            candidateFilters = { includeSpellIDs = ids },
            initializeFrame = function(b)
                b:SetFrameLevel(box:GetFrameLevel() + 1)
                b:SetAllPoints(box)
                b:EnableMouse(false)
                local obj = ScorchFace(b)
                S.BindTimedStack(b, obj, { min = 1, max = 5 })
                scorchTimer.face = obj
                scorchTimer.warnTier = ApplyScorchWarnColor(b, obj.secs)
            end,
        })
        if added == false then error("slot refused") end
        local enabled = ScorchTimerOn()
        box:SetEnabled(enabled)
        box:SetShown(enabled)
        wrap:SetShown(enabled)
        scorchTimer.wrap, scorchTimer.box, scorchTimer.enabled = wrap, box, enabled
    end)
    if not ok then
        scorchTimer.failed, scorchTimer.why = true, tostring(err):sub(1, 28)
        S.RetryAura(scorchTimer, function() if scorchTimer.failed and not scorchTimer.built then scorchTimer.failed = false; AttachScorchTimer() end end)
        return
    end
    scorchTimer.built, scorchTimer.why = true, "built"
end

function scorchTimer.Reset()
    if scorchTimer.wrap then pcall(scorchTimer.wrap.Hide, scorchTimer.wrap) end
    if scorchTimer.unlock then pcall(scorchTimer.unlock.Hide, scorchTimer.unlock) end
    scorchTimer.wrap, scorchTimer.box, scorchTimer.unlock = nil, nil, nil
    scorchTimer.built, scorchTimer.failed, scorchTimer.pending, scorchTimer.enabled = false, false, false, false
    scorchTimer.hostKind, scorchTimer.dockMode, scorchTimer.glowKind = "none", nil, nil
    scorchTimer.why, scorchTimer.armWhy, scorchTimer.warnTier = "none", "none", "none"
    scorchTimer.warnCurve, scorchTimer.wholeFmt = nil, nil
end

local function RefreshTargetAuras(tiles)
    local cone = tiles.frost and tiles.frost.coneBox
    if cone and cone.UpdateAllAuras then pcall(cone.UpdateAllAuras, cone) end
    if ScorchOn() then scorchChip.RefreshTarget() end
    if ScorchTimerOn() and scorchTimer.box and scorchTimer.box.UpdateAllAuras then
        pcall(scorchTimer.box.UpdateAllAuras, scorchTimer.box)
    end
end

-- ---------------------------------------------------------------------------------------------
-- Anchors & tiles: Arcane, Fire, Frost (staggered default Y positions so that hybrid pairs, with NO SCORCH below Fire
-- and every highlight's S.GlowRoom, never overlap).
-- ---------------------------------------------------------------------------------------------
local arcaneAnchor = S.Anchor("mageArcane", L.MAGE_ARCANE_TILE, 0, -190, S.CARD.W, C.H)
local fireAnchor = S.Anchor("mageFire", L.MAGE_FIRE_TILE, 0, -252, S.CARD.T, C.H)
local frostAnchor = S.Anchor("mageFrost", L.MAGE_FROST_TILE, 0, -324, S.CARD.W, C.H)
local scorchTimerAnchor = S.SideAnchor("mageScorchDock", L.MAGE_SCORCH_TIMER_ANCHOR or "Scorch timer", 120, -190, S.CARD.FIELD, S.CARD.FIELD, m, ScorchTimerOn)
M.scorchTimerAnchor = scorchTimerAnchor
arcaneAnchor.module, arcaneAnchor.enabled = m, ArcaneOn
fireAnchor.module, fireAnchor.enabled = m, FireOn
fireAnchor.bottomExtra = function() return S.ChipBottomExtra(fireAnchor, "MAGE") end
frostAnchor.module, frostAnchor.enabled = m, FrostOn
M.anchors = { arcane = arcaneAnchor, fire = fireAnchor, frost = frostAnchor }

local tiles = {}
local unlocked = {}

-- Where the Scorch timer stands beside the Fire card: "left", "right" (balanced), or nil for a free or disabled timer.
-- Use settings so pausing displays never changes the row's shape mid-fight.
local function ScorchSide()
    local mode = S.SideDockMode(scorchTimerAnchor)
    if mode == "free" or not ((FireWhy()) and ScorchTimerConfigured()) then return nil end
    return mode == "left" and "left" or "right"
end
scorchTimerAnchor.noHost = function() return not (FireWhy()) end

-- How far a card reaches to the side, for the gear procs beside it.
local function CardReach()
    if not S.CARD.ROW then return S.SideRoom() end
    return S.CARD.W / 2 + (S.GlowRoom(S.CARD.W, C.H))
end
arcaneAnchor.gearReach, frostAnchor.gearReach = CardReach, CardReach
fireAnchor.gearReach = function()
    if ScorchSide() then return (S.SideRoom()) end
    return CardReach()
end

-- One piece with the field beside it, at the side where that stands (nil: alone).
local function JoinFace(face, side)
    if not (face and face.cell) or face.joint == (side or "none") then return end
    if pcall(S.Kit().Join, face.cell, face.frame, side, side == "right") then face.joint = side or "none" end
end

-- A frame of the timer over its place in the Fire row, or on its own anchor.
local function PlaceTimerFrame(frame, face)
    if S.Locked() then return "none" end
    local side = ScorchSide()
    if frame.SetScale then frame:SetScale(ns.TwistScale()) end
    frame:ClearAllPoints()
    if side then
        local host = S.AnchorFrame(fireAnchor)
        local x, y = S.CardEdge(side)
        if side == "left" then frame:SetPoint("RIGHT", host, "LEFT", x, y) else frame:SetPoint("LEFT", host, "RIGHT", x, y) end
    else
        frame:SetPoint("CENTER", S.AnchorFrame(scorchTimerAnchor), "CENTER", 0, 0)
    end
    JoinFace(face, side and S.CardRoom() < 0 and (side == "left" and "right" or "left") or nil)
    return side and "fire" or "free"
end

local function SyncChrome(u, kind)
    if not u.chromeFrame then return end
    local docked = kind ~= "free" and ns.unlocked == true
    u.chromeFrame:SetShown(docked)
    u.chromeFrame:EnableMouse(docked)
end

local function PlaceScorchTimer()
    if S.Locked() or not ns.ClassDisplaysOn() then return end
    scorchTimer.dockMode = S.SideDockMode(scorchTimerAnchor)
    scorchTimer.glowKind = S.GlowKind()
    if scorchTimer.wrap then scorchTimer.hostKind = PlaceTimerFrame(scorchTimer.wrap, scorchTimer.face) end
    local u = scorchTimer.unlock
    if u and u:IsShown() then SyncChrome(u, PlaceTimerFrame(u, u.face)) end
end
M.PlaceScorchTimer = PlaceScorchTimer

local function BuildScorchTimerSample(parent, withChrome)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(S.CARD.FIELD, S.CARD.FIELD)
    f:SetFrameLevel((withChrome and S.AnchorFrame(fireAnchor) or parent):GetFrameLevel() + 6)
    f.face = ScorchFace(f, { secs = "24", stacks = 5, barShare = 0.8 })
    if withChrome then
        local cf = CreateFrame("Frame", nil, f)
        cf:SetAllPoints(f)
        cf:SetFrameLevel(f:GetFrameLevel() + 4)
        cf:EnableMouse(true)
        f.chromeFrame = cf
        f.chrome = ns.UI.MoverChrome(cf, {
            label = L.MAGE_SCORCH_TIMER_ANCHOR or "Scorch timer",
            tabSide = "above",
            tip = L.MOVER_DOCKED_TIP,
        })
    end
    return f
end

local function SyncUnlockScorchTimer(show)
    if show and not S.inCombat and ScorchTimerOn() then
        if not scorchTimer.unlock then
            local u = BuildScorchTimerSample(UIParent, true)
            scorchTimer.unlock = u
            scorchTimerAnchor.sideTarget, scorchTimerAnchor.sideChrome = u, u.chrome
        end
        local u = scorchTimer.unlock
        local host = S.AnchorFrame(ScorchSide() and fireAnchor or scorchTimerAnchor)
        local strata = host.GetFrameStrata and host:GetFrameStrata() or "DIALOG"
        if strata ~= "TOOLTIP" then strata = "DIALOG" end
        if u.SetFrameStrata then u:SetFrameStrata(strata) end
        SyncChrome(u, PlaceTimerFrame(u, u.face))
        u:Show()
        if ns.unlocked == true then pcall(ns.UI.LayMoverTabs) end
    elseif scorchTimer.unlock then
        if scorchTimer.unlock.chromeFrame then scorchTimer.unlock.chromeFrame:Hide() end
        scorchTimer.unlock:Hide()
    end
end

function M.SetUnlocked(on)
    local active = on == true and S.Active(m) and not S.inCombat
    SyncUnlockScorchTimer(active)
end

local function AttachArcaneFire(t)
    if not ArcaneFire() then return end
    if not t.hu then
        t.hu = CreateFrame("Frame", nil, t.parent)
        t.hu:SetSize(S.CARD.FIELD, S.CARD.FIELD)
        t.timerSide = "right"
        function t.Lay()
            local w = S.CardLay(t)
            t.hu:ClearAllPoints()
            t.hu:SetPoint("BOTTOMRIGHT", t.card, "BOTTOMLEFT", -S.CardRoom(), 0)
            JoinStacks(t)
            return w
        end
        t.Lay()
    end
    AttachPyro(t)
    AttachStacks(t)
end

local function BuildArcane(parent, isSample)
    local t = BaseTile(parent, isSample, { own = { arcaneBlast = true }, keep = "arcaneBlast", mate = "arcaneWrath" })
    if not t then return nil end
    S.CardSides(t, "fireBlast", "arcaneWrath")
    -- The Arcane charges as marks along the foot, the window's time over them.
    t.marks = S.CardMarks(t.main, C.AB_MAX)
    t.seconds = S.FieldTime(t.main)
    if not isSample then
        -- The wrapper hides CONSERVE while another word is due; the cover's own alpha is the game's mana curve.
        t.conserveWrap = Wrap(t, 7, true)
        t.conserve = Cover(t.conserveWrap, t.conserveWrap, parent:GetFrameLevel() + 8, "wait", "CONSERVE", "scorch")
        t.conserve:SetAlpha(0)
        AttachMissiles(t, "MissileBarrage", "mbWhy", true)
        AttachArcaneFire(t)
    end
    return t
end

local function AttachFireParts(t)
    AttachPyro(t)
    AttachStacks(t)
    if S.Has("missileBarrage") then AttachMissiles(t, "FireMissiles", "fireMbWhy") end
    AttachFfbHold(t)
end

-- The docked Scorch timer takes the place of Fire Blast's clock.
local function BuildFire(parent, isSample)
    local t = BaseTile(parent, isSample, { own = { fireBlast = true }, keep = "fireBlast", mate = "pyroblast" })
    if not t then return nil end
    S.CardSides(t, "heatingUpBuff", "fireBlast")
    t.hu, t.scorch = t.flankL or S.Field(parent, S.CARD.FIELD, "heatingUpBuff"), S.Field(parent, S.CARD.FIELD)
    t.scorch.icon:SetTexture(S.SpellTexture(C.SCORCH_ICON) or C.SCORCH_FALLBACK)
    for _, f in ipairs({ t.hu, t.scorch }) do
        S.CardShape(f)
        S.Lit(f, false)
    end
    if isSample then
        t.timer = BuildScorchTimerSample(t.scorch)
        t.timer:SetAllPoints(t.scorch)
        -- Another spec's page: as a Fire mage with Improved Scorch has it.
        t.Side = function()
            if S.Active(m) and (FireWhy()) then return ScorchSide() end
            return Db().mageScorchTimer ~= false and "right" or nil
        end
    else
        t.Side = ScorchSide
    end
    function t.Lay()
        S.CardLay(t)
        local side = t.Side()
        t.timerSide = side
        -- A row has the stacks on Fire Blast itself.
        t.hu:SetShown(not S.CARD.ROW)
        if t.flankR then t.flankR:SetShown(not side) end
        t.scorch:SetShown(side ~= nil)
        if side then
            local left, right = t.hu, t.scorch
            if side == "left" then left, right = right, left end
            if S.CARD.ROW then
                t.width = S.CardRow(parent, t.card, side == "left" and { left } or {}, side ~= "left" and { right } or {})
            else
                t.width = S.CardRow(parent, t.card, { left }, { right })
            end
        end
        if not isSample then AttachStacks(t) end
        local at = S.CardRoom() < 0 and side or nil
        JoinStacks(t)
        if t.timer then JoinFace(t.timer.face, at and (at == "left" and "right" or "left")) end
        return t.width
    end
    if not isSample then AttachFireParts(t) end
    t.Lay()
    return t
end

local function AttachFrostParts(t)
    AttachMissingBarrier(t)
    AttachFingersOfFrost(t)
    AttachWintersChill(t)
end

local function BuildFrost(parent, isSample)
    local t = BaseTile(parent, isSample, { own = { iceLance = true }, keep = "iceLance", mate = "frostbolt" })
    if not t then return nil end
    S.CardSides(t, "iceLance", "iceBarrier")
    if not isSample then AttachFrostParts(t) end
    return t
end

local function EnsureTile(key, on, a, build)
    if tiles[key] or not on() then return end
    local f = S.AnchorFrame(a)
    S.Visible(f, false)   -- unseen until it is built: a build that breaks off leaves no black field
    local t = build(f, false)
    if not t then return end
    t.frame, t.anchor, a.w, tiles[key] = f, a, t.width, t
    S.Visible(f, false)
end

local function EnsureTiles()
    if not S.Active(m) or S.Locked() then return end
    EnsureTile("arcane", ArcaneOn, arcaneAnchor, BuildArcane)
    if tiles.arcane and tiles.arcane.marks then tiles.arcane.marks.On(S.Knows("arcaneBlast") ~= false) end
    EnsureTile("fire", FireOn, fireAnchor, BuildFire)
    EnsureTile("frost", FrostOn, frostAnchor, BuildFrost)
    if ScorchOn() then
        scorchChip.Ensure()
    end
    if ScorchTimerOn() and not (scorchTimer.built or scorchTimer.failed) then
        AttachScorchTimer()
    end
end
M.EnsureTiles = EnsureTiles
M.tiles = tiles

local HELD = { WRATH = "held:wrath", ["TOO LATE"] = "held:late", ["AB UP"] = "held:stack up", ["FIRE BLAST"] = "held:fireBlast",
    HOLD = "held:missiles" }
local function ApplyManaGate(t, d)
    if not t.conserve then return end
    -- A due Arcane Wrath and the stacks themselves are cast whatever the mana (arcaneFireFill.apl.json): no CONSERVE
    -- over them. Nor over TOO LATE, AB UP and FIRE BLAST, which advise no Arcane Blast to save.
    local held = d.filler == false and (HELD[d.state] or "held:stacks") or nil
    st.conserveHeld = held
    S.Visible(t.conserveWrap, not held)
    local db = Db()
    local mode, share = db.mageArcaneMode or "auto", tonumber(db.mageConserveAt) or 0.35
    local why = mode ~= "auto" and mode or (share <= 0 and "off") or (not S.inCombat and "ooc") or nil
    if not why then
        local get = _G.UnitPowerPercent
        local curve, refused = ManaCurve(share)
        why = type(get) ~= "function" and "no UnitPowerPercent" or refused
        if curve and not why then
            local power = Enum and Enum.PowerType and Enum.PowerType.Mana or 0
            local ok, value = pcall(get, "player", power, false, curve)
            if not ok then why = "power refused"
            elseif not pcall(t.conserve.SetAlpha, t.conserve, value) then why = "alpha refused" end
        end
    end
    if why and not t.manaGateOff then t.conserve:SetAlpha(0) end
    t.manaGateOff = why ~= nil
    st.manaWhy = why or "on"
end

-- CONSERVE wants a cheap filler: Scorch.
local ARCANE_SPELL = { WRATH = "arcaneWrath", ["TOO LATE"] = "arcaneWrath", CONSERVE = "scorch", ["FIRE BLAST"] = "fireBlast",
    HOLD = "arcaneMissiles", WAIT = "arcaneMissiles" }
-- Deep Fire's Arcane Blast has no Arcane Wrath to build for.
local function NoWrath() return S.Knows("arcaneWrath") == false and ArcaneOn() end
-- Below 20 there is no Arcane Blast yet, and no charges of it to count.
local function Blast() return S.Knows("arcaneBlast") ~= false or not ArcaneOn() end
local function PaintArcane(t, d)
    -- The window's time stands in the picture, so none of a cooldown's.
    Paint(t, d.state, d.palette, ARCANE_SPELL[d.state] or "arcaneBlast", d.state ~= "TOO LATE" and d.state ~= "AB UP" and d.state ~= "WAIT" and not d.far
        and d.why ~= "moving", d.glow == true, false)
    -- In the hybrid the game's Heating Up stacks have the left field to themselves.
    local live = S.inCombat and not t.isSample
    local hybrid = t.flankL and ArcaneFire()
    S.SideSpells(t, hybrid and "heatingUpBuff" or "fireBlast", "arcaneWrath", live and not hybrid, live)
    if t.flankL then
        local stacks = hybrid and not live and 2 or nil   -- an example's: in a fight the game counts
        if stacks or rawget(t.flankL, "hpCount") then S.SetCount(t.flankL, stacks) end
        S.Lit(t.flankL, live and not hybrid and S.Castable("fireBlast") or not live and (hybrid or d.state == "FIRE BLAST"))
        S.Lit(t.flankR, d.wrathReady)
    end
    -- The charges in guard (a resource), in miss once it is too late.
    if t.marks then
        t.marks.On(Blast())
        t.marks:FillMarks(d.stacks, d.state == "TOO LATE" and "miss" or "guard")
    end
    -- In a row the charges' window stands on Arcane Blast; the channel that is held for has its own picture there.
    local held = S.CARD.ROW and d.state == "HOLD" and t.card.hpMate or nil
    if S.CARD.ROW then S.SetTime(t.card.hpMate, held and d.left > 0 and d.left or nil) end
    S.SetTime(t.main, not held and d.left > 0 and d.left or nil)
end

-- The preview's own count of Heating Up, where the game's stands in a fight (nil: none). Without the talent there never is one.
local function PreviewStacks(t, n)
    if FireOn() and not S.Has("heatingUp") then n = nil end
    S.Lit(t.hu, n ~= nil)
    if n or rawget(t.hu, "hpCount") then S.SetCount(t.hu, n) end
    if not S.CARD.ROW then n = nil end
    if n or rawget(t.main, "hpCount") then S.SetCount(t.main, n) end
end

local function CanPyro(now, enemy)
    return enemy ~= false and not (st.pyroUntil and now < st.pyroUntil or st.pyroSettle and now < st.pyroSettle)
        and not S.Far("pyroblast") and (st.pomActive or not S.Moving("pyroblast"))
end

local function FireSides(t, live, ready)
    S.SideSpells(t, "heatingUpBuff", "fireBlast", false, live and (S.CARD.ROW or not t.timerSide))
    if t.flankR then S.Lit(t.flankR, ready) end
end

-- A Frostfire build's HOLD BLAST (the game's, two Fingers of Frost) would stand over a highlighted Fire Blast: there it stays
-- dark (in doubt, silent).
local function NoFrostfire() return not (FireOn() and S.Has("fingersOfFrost")) end

local function PaintFire(t, fbReady, abDue, enemy)
    -- Fire Blast first, then the Arcane Blast stack, then Missile Barrage (deepFire.apl.json).
    local ab = abDue == true and not fbReady
    PreviewStacks(t, nil)
    -- PYRO is told while it is to be begun, not while it is cast, nor in the moment the stacks take to go after it.
    if t.huWrap then S.Visible(t.huWrap, CanPyro(ns.Now(), enemy)) end
    if ab then
        local far = S.Far("arcaneBlast")
        Paint(t, "ARCANE BLAST", far and "wait" or "twist", "arcaneBlast", not far, not far, false)
    elseif fbReady then
        Paint(t, "FIRE BLAST", "twist", "fireBlast", true, NoFrostfire(), false)
    else
        Paint(t, "BUILD", "wait", "fireBlast", false, false, false)
    end
    FireSides(t, true, fbReady)
    if t.ffbHoldWrap then S.Visible(t.ffbHoldWrap, S.inCombat and fbReady and S.Has("fingersOfFrost")) end
    if t.FireMissilesWrap then
        local enabled = S.inCombat and S.Has("missileBarrage") and not ArcaneOn()
        local held = enemy == false or ab or fbReady or S.Moving() or S.Far("arcaneMissiles")
        S.Visible(t.FireMissilesWrap, enabled and not held)
        S.Visible(t.FireMissilesSide, enabled and held)
    end
end

-- As in a fight at two Heating Up stacks.
local function PreviewFire(t)
    Paint(t, "FIRE BLAST", "twist", "fireBlast", true, NoFrostfire(), false)
    FireSides(t, false, true)
    PreviewStacks(t, 2)
end

local function FrostSides(t, spell, live, lance, ready)
    S.SideSpells(t, "iceLance", spell, live, live)
    if t.flankL then
        S.Lit(t.flankL, lance)
        S.Lit(t.flankR, ready)
    end
end

local function PaintFrost(t, enemy)
    local db = Db()
    if rawget(t.main, "hpCount") then S.SetCount(t.main, nil) end   -- the preview's; the game counts in a fight
    local barrierWanted = db.mageBarrier ~= false and S.Has("iceBarrier")
    local barrierReady = barrierWanted and S.Castable("iceBarrier")
    -- Ice Lance shares its 8 s cooldown with Fire Blast (category 19): SHATTER, LANCE and LANCE x4 open only while ready.
    local lanceReady = enemy ~= false and S.Knows("iceLance") == true and S.Castable("iceLance") and not S.Far("iceLance")
    local fofMode = db.mageFrostFoF == "any" and "any" or "shatter"
    local coneArmed = S.inCombat and S.Has("wintersChill") and S.Knows("coneOfCold") == true and S.Castable("coneOfCold")
    -- Cold Snap only with the talent, while Cone of Cold has at least 7 s left and Cold Snap is ready.
    -- A Cone of Cold cast before the tile heard it (a /reload) has no time to go by: silent.
    local snapWanted = db.mageColdSnap ~= false and S.Has("coldSnap")
    local cocLeft = S.CooldownLeft("coneOfCold")
    local cocCooling = cocLeft ~= nil and cocLeft >= C.SNAP_LEFT
    local snapOn = S.inCombat and snapWanted and cocCooling and S.Castable("coldSnap")
    st.lanceReady, st.coneArmed, st.snapOn = lanceReady, coneArmed, snapOn
    local right = barrierWanted and "iceBarrier" or "coneOfCold"
    -- The lowest of all: whatever the game draws stands over it.
    if snapOn then
        Paint(t, "SNAP", "twist", "coldSnap", true, true, nil, lanceReady and fofMode == "shatter" and t.fofCoverGate)
    else Paint(t, "FROST", "wait", S.CARD.ROW and right or "frostbolt", false, false, false) end
    FrostSides(t, right, true, lanceReady, barrierReady or (not barrierWanted and S.Castable("coneOfCold")))
    local barrierMode = db.mageBarrierMode == "frigid" and "frigid" or "shield"
    if t.barrierWrap then S.Visible(t.barrierWrap, S.inCombat and barrierReady and barrierMode == "shield") end
    if t.frigidWrap then S.Visible(t.frigidWrap, S.inCombat and barrierReady and barrierMode == "frigid") end
    if t.FingersOfFrostWrap then S.Visible(t.FingersOfFrostWrap, lanceReady) end
    if t.fofShatterWrap then S.Visible(t.fofShatterWrap, fofMode == "shatter") end
    if t.fofAnyWrap then S.Visible(t.fofAnyWrap, fofMode == "any") end
    -- LANCE for as long as an own Frostbolt is cast. For a moment after it neither: the charge it used is still there, and
    -- the card's own FROST looks as the cover of two did.
    local now = ns.Now()
    st.fofHead = enemy == false and "noEnemy" or (st.frostboltUntil and now < st.frostboltUntil and "lance") or (st.settleUntil and now < st.settleUntil and "settle")
        or (S.Far("frostbolt") and "range") or (not st.pomActive and S.Moving("frostbolt") and "moving") or "shatter"
    if t.fofBoltHead then
        S.Visible(t.fofBoltHead, st.fofHead == "shatter")
        S.Visible(t.fofLanceHead, st.fofHead == "lance")
    end
    if t.coneWrap then S.Visible(t.coneWrap, coneArmed) end
    -- Why each gate is open or shut: the game's container draws the rest (Fingers of Frost, Winter's Chill at 5).
    st.lanceWhy = lanceReady and "open" or enemy == false and "noEnemy" or (S.Knows("iceLance") ~= true and "noSpell:iceLance")
        or (S.Far("iceLance") and "lance:range") or (S.Ready("iceLance") and S.Usable("iceLance") == false and "lance:oom") or "lance:cd"
    st.coneArm = coneArmed and "armed" or (not S.inCombat and "ooc") or (not S.Has("wintersChill") and "noTalent:wintersChill")
        or (S.Knows("coneOfCold") ~= true and "noSpell:coneOfCold") or "cone:cd"
    st.barrierArm = (S.inCombat and barrierReady) and "armed" or (db.mageBarrier == false and "option")
        or (not S.Has("iceBarrier") and "noTalent:iceBarrier") or (not barrierReady and "barrier:cd") or "ooc"
    st.snapWhy = snapOn and "ready" or (not S.Has("coldSnap") and "noTalent")
        or (db.mageColdSnap == false and "option") or (not S.inCombat and "ooc")
        or (S.Ready("coldSnap") == "cooling" and "snap:cd")
        or (not cocCooling and (S.Ready("coneOfCold") == "cooling" and "coc:soon" or "coc:ready"))
        or (S.Usable("coldSnap") == false and "snap:oom") or "snap:cd?"
    Say("lance", st.lanceWhy)
    Say("cone", st.coneArm)
    Say("barrier", st.barrierArm)
    Say("coldSnap", st.snapWhy)
end

-- SHATTER stands on the last Fingers of Frost stack: its 1 on the picture.
-- Where Ice Barrier is off or not learned, Cone of Cold has its place.
local function FrostRight()
    return Db().mageBarrier ~= false and (S.Has("iceBarrier") or not FrostOn()) and "iceBarrier" or "coneOfCold"
end
local function PreviewFrost(t)
    local any = Db().mageFrostFoF == "any"
    Paint(t, any and "LANCE x4" or "SHATTER", "twist", any and "iceLance" or "frostbolt", true, true, false)
    FrostSides(t, FrostRight(), false, true, false)
    S.SetCount(t.main, 1)
    for _, key in ipairs({ "FingersOfFrostWrap", "barrierWrap", "frigidWrap", "coneWrap" }) do S.Visible(t[key], false) end
end

local SayArcane, SayFire, SayFrost   -- a word on that card as its page's example has it, or the usual example (below)
local ARCANE_SAMPLE = { stacks = 4, left = 9.4, state = "WRATH", palette = "twist", glow = true, wrathReady = true }
local ARCANE_BARE = { stacks = 0, left = 0, state = "WAIT", palette = "wait" }   -- before Arcane Blast

local function Sweeps()
    if not ns.ClassDisplaysOn() then return end
    for _, t in pairs(tiles) do S.CardSpell(t.main) end
end

local function UpdateScorch(preEnemy, hasPreEnemy)
    local db = Db()
    local want = ScorchOn()
    local enemy
    if want and S.inCombat and S.Knows("scorch") == true then
        enemy = hasPreEnemy and preEnemy or TargetEnemy()
    end
    local showLive, winShown, pvpPaused = scorchChip.Apply(want, S.Knows("scorch") == true and enemy == true)
    st.scorchWhy = scorchChip.why
    st.scorchArmed = showLive
    local reason
    if showLive then
        reason = "armed"
    elseif not want then
        if db.mageScorch == false then reason = "option"
        elseif not S.Has("improvedScorch") then reason = "noTalent:improvedScorch"
        elseif S.Knows("scorch") == false then reason = "noSpell:scorch"
        else reason = "tileOff" end
    elseif not S.inCombat then
        reason = "ooc"
    elseif pvpPaused then
        reason = "pvp"
    elseif S.Knows("scorch") ~= true then
        reason = "noSpell:scorch"
    elseif scorchChip.win == nil then
        reason = scorchChip.pending and "fight" or (scorchChip.failed and "failed" or "unbuilt")
    elseif not winShown then
        reason = "fight"
    elseif enemy == nil then
        reason = "target?"
    else
        reason = "noEnemy"
    end
    st.scorchArm = reason
    scorchChip.armWhy = reason

    -- The timer of an active Fire Vulnerability.
    local tWant = ScorchTimerOn()
    if tWant and not (scorchTimer.built or scorchTimer.failed) then
        AttachScorchTimer()
    end
    if scorchTimer.wrap and not S.Locked() then
        PlaceScorchTimer()
        -- Keep a configured native timer armed at its original dock during a
        -- global pause. Visibility still follows the effective choice below.
        local configured = ScorchTimerConfigured()
        if scorchTimer.enabled ~= configured then
            local ok = pcall(function()
                scorchTimer.box:SetEnabled(configured)
                scorchTimer.box:SetShown(configured)
                scorchTimer.wrap:SetShown(configured)
            end)
            if ok then scorchTimer.enabled = configured end
        elseif configured and not scorchTimer.wrap:IsShown() then
            scorchTimer.wrap:Show()
        end
    end
    local tEnemy
    if want and S.inCombat and S.Knows("scorch") == true then
        tEnemy = enemy
    elseif tWant and S.inCombat and S.Knows("scorch") == true then
        tEnemy = hasPreEnemy and preEnemy or TargetEnemy()
    end
    local tLive = tWant and S.inCombat and scorchTimer.enabled == true and tEnemy == true
    if scorchTimer.wrap then S.Visible(scorchTimer.wrap, tLive) end
    if S.inCombat and scorchTimer.unlock and scorchTimer.unlock:IsShown() then SyncUnlockScorchTimer(false) end
    local tReason
    if tLive then
        tReason = "armed"
    elseif not tWant then
        if db.mageScorchTimer == false then tReason = "option"
        elseif not ns.ClassDisplaysEnabled(db) then tReason = "classDisplays"
        elseif ns.WarningsOnly(db) then tReason = "warningsOnly"
        elseif not S.Has("improvedScorch") then tReason = "noTalent:improvedScorch"
        elseif S.Knows("scorch") == false then tReason = "noSpell:scorch"
        else tReason = "off" end
    elseif not S.inCombat then
        tReason = "ooc"
    elseif S.Knows("scorch") ~= true then
        tReason = "noSpell:scorch"
    elseif not scorchTimer.wrap then
        tReason = scorchTimer.pending and "fight" or (scorchTimer.failed and "failed" or "unbuilt")
    elseif not scorchTimer.enabled then
        tReason = "fight"
    elseif tEnemy == nil then
        tReason = "target?"
    else
        tReason = "noEnemy"
    end
    scorchTimer.armWhy = tReason
    Say("noScorch", reason == tReason and reason or (reason .. " timer=" .. tReason))
end

Update = function(now)
    now = now or ns.Now()
    if not S.Active(m) then
        if scorchTimer.wrap and not S.Locked() then
            pcall(function()
                scorchTimer.box:SetEnabled(false)
                scorchTimer.box:SetShown(false)
                scorchTimer.wrap:SetShown(false)
                scorchTimer.enabled = false
            end)
        end
        SyncUnlockScorchTimer(false)
        return
    end
    EnsureTiles()
    -- NO SCORCH can resume before the timer if Warnings only is still on.
    local enabled, routine = ns.ClassDisplaysEnabled(), ns.ClassDisplaysOn()
    if (enabled and st.disabled) or (routine and st.paused) then
        RefreshTargetAuras(tiles)
        Sweeps()
    end
    st.disabled, st.paused = not enabled, not routine
    local missiles = Channeling(now)
    local cachedEnemy
    if S.inCombat then cachedEnemy = TargetEnemy() end
    local arcaneOn = ArcaneOn()
    if tiles.arcane then
        local on = arcaneOn
        local show = on and S.inCombat
        if not show then S.Visible(tiles.arcane.MissileBarrageSide, false) end
        local hybrid = show and ArcaneFire()
        S.Visible(tiles.arcane.hu, hybrid)
        S.Visible(tiles.arcane.huWrap, hybrid and not missiles and CanPyro(now, cachedEnemy))
        if show then
            local d = ArcaneState(now, cachedEnemy)
            st.arcaneState, st.arcaneWhy = d.state, d.why
            Say("arcane", d.state .. " " .. tostring(d.why))
            PaintArcane(tiles.arcane, d)
            if tiles.arcane.MissileBarrageWrap then
                local held = cachedEnemy == false or S.Moving() or S.Far("arcaneMissiles") or hybrid and d.state == "FIRE BLAST"
                S.Visible(tiles.arcane.MissileBarrageWrap, not missiles and not held)
                S.Visible(tiles.arcane.MissileBarrageSide, not missiles and held)
            end
            ApplyManaGate(tiles.arcane, d)
            Say("conserve", st.conserveHeld or st.manaWhy)
            S.Visible(tiles.arcane.frame, true)
        elseif unlocked.arcane and on then
            SayArcane(tiles.arcane, S.Example("mageArcane"))
            tiles.arcane.conserve:SetAlpha(0)
            S.Visible(tiles.arcane.frame, true)
        else
            S.Visible(tiles.arcane.frame, false)
            tiles.arcane.conserve:SetAlpha(0)
        end
    end
    local fireOn = FireOn()
    if tiles.fire then
        local show = fireOn and S.inCombat
        if show then tiles.fire.card.hpCools = nil   -- an example's
        else S.Visible(tiles.fire.FireMissilesSide, false) end
        if show and missiles then
            local f = tiles.fire
            st.fireState, st.fireWhy, st.fireAb = arcaneOn and "BUILD" or "HOLD", "missiles", "channel"
            Say("fire", st.fireState .. " missiles")
            PreviewStacks(f, nil)
            S.Visible(f.huWrap, false)
            S.Visible(f.ffbHoldWrap, false)
            S.Visible(f.FireMissilesWrap, false)
            S.Visible(f.FireMissilesSide, false)
            if arcaneOn then Paint(f, "BUILD", "wait", "fireBlast", false, false, false)
            else Paint(f, "HOLD", "swing", "arcaneMissiles", true, false, false) end
            FireSides(f, true, false)
            S.Visible(f.frame, true)
        elseif show then
            -- FIRE BLAST only at a living enemy in Fire Blast's range (else a Fireball from 30 yards out is told to
            -- Fire Blast, which reaches 20).
            local enemy = cachedEnemy == true
            local fbCastable = S.Castable("fireBlast")
            local inRange = enemy and S.InRange("fireBlast") == true
            local fb = fbCastable and inRange
            local due, abWhy = BlastDue(now)
            local abDue = due and enemy
            st.fireAb = due and not enemy and "noEnemy" or abWhy
            if st.fireAb ~= "off" then Say("fireAb", st.fireAb) end
            local fireState = fb and "FB" or (abDue and "AB" or "BUILD")
            local fireWhy
            if fb then
                fireWhy = "fb:ready"
            elseif S.Knows("fireBlast") ~= true then
                fireWhy = "noSpell:fireBlast"
            elseif not fbCastable then
                fireWhy = (S.Ready("fireBlast") and S.Usable("fireBlast") == false) and "fb:oom" or "fb:cd"
            elseif not enemy then
                fireWhy = "noEnemy"
            else
                fireWhy = "fb:range"
            end
            if M.said.fire == nil or st.fireState ~= fireState or st.fireWhy ~= fireWhy then
                st.fireState, st.fireWhy = fireState, fireWhy
                Say("fire", fireState .. " " .. fireWhy)
            end
            PaintFire(tiles.fire, fb, abDue, cachedEnemy)
            S.Visible(tiles.fire.frame, true)
        elseif unlocked.fire and fireOn then
            SayFire(tiles.fire, S.Example("mageFire"))
            S.Visible(tiles.fire.frame, true)
        else
            S.Visible(tiles.fire.frame, false)
        end
    end
    UpdateScorch(cachedEnemy, S.inCombat)
    if tiles.frost then
        local on = FrostOn()
        local show = on and S.inCombat
        if show and missiles then
            local f = tiles.frost
            st.lanceReady, st.coneArmed, st.snapOn = false, false, false
            st.lanceWhy, st.fofHead, st.snapWhy, st.coneArm, st.barrierArm = "channel", "channel", "channel", "channel", "channel"
            S.Visible(f.FingersOfFrostWrap, false)
            S.Visible(f.barrierWrap, false)
            S.Visible(f.frigidWrap, false)
            S.Visible(f.coneWrap, false)
            if rawget(f.main, "hpCount") then S.SetCount(f.main, nil) end
            if arcaneOn or fireOn then Paint(f, "FROST", "wait", "frostbolt", false, false, false)
            else Paint(f, "HOLD", "swing", "arcaneMissiles", true, false, false) end
            FrostSides(f, Db().mageBarrier ~= false and S.Has("iceBarrier") and "iceBarrier" or "coneOfCold", true, false, false)
            S.Visible(f.frame, true)
        elseif show then
            PaintFrost(tiles.frost, cachedEnemy)
            S.Visible(tiles.frost.frame, true)
        elseif unlocked.frost and on then
            SayFrost(tiles.frost, S.Example("mageFrost"))
            S.Visible(tiles.frost.frame, true)
        else
            S.Visible(tiles.frost.frame, false)
            if tiles.frost.barrierWrap then S.Visible(tiles.frost.barrierWrap, false) end
            if tiles.frost.coneWrap then S.Visible(tiles.frost.coneWrap, false) end
        end
    end
    -- A highlight kind changed while the tiles were hidden or in a fight: laid anew out of it.
    if not S.Locked() then
        for _, t in pairs(tiles) do Relay(t) end
        if scorchTimer.wrap or (scorchTimer.unlock and scorchTimer.unlock:IsShown()) then
            if scorchTimer.glowKind ~= S.GlowKind() or scorchTimer.dockMode ~= S.SideDockMode(scorchTimerAnchor) then
                PlaceScorchTimer()
            end
        end
    end
end
M.Update = Update

arcaneAnchor.OnUnlock = function(on)
    unlocked.arcane = on == true
    if not S.inCombat then
        Update(ns.Now())
    end
end
fireAnchor.OnUnlock = function(on)
    unlocked.fire = on == true
    if not S.inCombat then
        Update(ns.Now())
        SyncUnlockScorchTimer(on == true or ns.unlocked == true)
    end
end
frostAnchor.OnUnlock = function(on)
    unlocked.frost = on == true
    if not S.inCombat then
        Update(ns.Now())
    end
end
scorchTimerAnchor.OnUnlock = function(on)
    if not S.inCombat then SyncUnlockScorchTimer(on == true or ns.unlocked == true) end
end

-- Presence of Mind (12043) is consumed only by eligible Mage spells with a cast time < 10 s
-- (wowsims/forever sim/mage/presence_of_mind.go:28). Instant spells (Arcane Explosion, Blink, Fire Blast,
-- Ice Lance, Cone of Cold, trinkets, mana gems, racials) never consume PoM.
local POM_CAST_KEYS = {
    "arcaneBlast", "arcaneWrath", "pyroblast", "frostfireBolt",
    "fireball", "frostbolt", "scorch", "flamestrike", "polymorph",
}

local pomCastCache, pomCastApi = {}, nil
local function ConsumesPoM(id)
    if S.Which(id, POM_CAST_KEYS) then return true end
    local api = C_Spell and C_Spell.GetSpellInfo
    if type(api) ~= "function" then return false end
    if pomCastApi ~= api then pomCastCache, pomCastApi = {}, api end
    local cached = pomCastCache[id]
    if cached ~= nil then return cached end
    local info = select(2, pcall(api, id))
    local res = false
    if type(info) == "table" and Plain(info.castTime) and type(info.castTime) == "number" then
        res = info.castTime > 0 and info.castTime < 10000
    end
    pomCastCache[id] = res
    return res
end

-- ---------------------------------------------------------------------------------------------
-- Lifecycle & events.
-- ---------------------------------------------------------------------------------------------
local function AnySpecOn() return ArcaneOn() or FireOn() or FrostOn() or ScorchOn() or ScorchTimerOn() end
local driver = CreateFrame("Frame")
driver:Hide()
M.driver = driver
local acc = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    local step = (st.abStart or st.missilesUntil) and C.TICK or 0.2
    if acc < step then return end
    acc = 0
    if not (ns.db and S.Active(m) and S.inCombat) then driver:Hide(); return end
    local on = AnySpecOn()
    local ok, err = pcall(Update, ns.Now())
    if not ok then Fail(err) end
    if not on then driver:Hide() end
end)
local function Drive(on) if on and AnySpecOn() then driver:Show() else driver:Hide() end end
function m.OnOptionCombat()
    Drive(S.inCombat)
    local ok, err = pcall(Update, ns.Now())
    if not ok then Fail(err) end
end

local function Guid(v) return Plain(v) and type(v) == "string" and v ~= "" and v or nil end
-- Whether it ends the cast begun as `mine`: pressing the button again while it runs sends UNIT_SPELLCAST_FAILED under another
-- GUID, and the cast goes on.
local function EndsCast(event, mine, guid)
    if event == "UNIT_SPELLCAST_FAILED" then return mine ~= nil and guid == mine end
    return not mine or not guid or guid == mine
end

-- Missile Barrage is spent at the start. The channel itself protects all its
-- ticks, including a normal cast without the proc. Pushback can shorten it.
local function TrackMissiles(now, guid)
    st.missilesGuid = guid
    local get = _G.UnitChannelInfo
    if type(get) == "function" then
        local ok, _, _, _, start, finish = pcall(get, "player")
        if ok and Num(start) and Num(finish) then
            if start <= now * 1000 and finish > now * 1000 then
                st.missilesUntil, st.missilesTimed = finish / 1000, true
                return
            end
        end
    end
    st.missilesUntil, st.missilesTimed = now + C.MISSILES_MAX, false
end

function m.OnEvent(_, event, a1, a2, a3, a4)
    -- Muting the tiles does not restart the mage's 18 s window. Keep own cast
    -- timestamps, PoM consumption and Wrath interrupts without running the HUD.
    local enabled = ns.ClassDisplaysEnabled()
    local live = enabled and S.inCombat
    local now = ns.Now()
    if event == "UNIT_SPELLCAST_CHANNEL_START" then
        if not (Plain(a1) and a1 == "player") then return end
        local missiles = S.Is("arcaneMissiles", a3)
        local change = missiles or st.missilesUntil or st.abCastUntil or st.wrathCasting
        st.abCastUntil, st.abGuid = nil, nil
        st.wrathCasting, st.wrathUntil, st.wrathGuid = false, nil, nil
        st.frostboltUntil, st.frostboltGuid, st.pyroUntil, st.pyroGuid = nil, nil, nil, nil
        if missiles then TrackMissiles(now, Guid(a2)) else ClearMissiles() end
        if change and live then Update(now) end
    elseif event == "UNIT_SPELLCAST_CHANNEL_UPDATE" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if not (st.missilesUntil and Plain(a1) and a1 == "player" and EndsCast(event, st.missilesGuid, Guid(a2))) then return end
        if Num(a3) and not S.Is("arcaneMissiles", a3) then return end
        if event == "UNIT_SPELLCAST_CHANNEL_STOP" then ClearMissiles()
        else TrackMissiles(now, st.missilesGuid or Guid(a2)) end
        if live then Update(now) end
    elseif event == "UNIT_SPELLCAST_START" then
        if not (Plain(a1) and a1 == "player" and Num(a3)) then return end
        -- Another cast under way: no Frostbolt is.
        local bolt = S.Is("frostbolt", a3)
        local change = bolt or st.frostboltUntil ~= nil
        st.frostboltUntil, st.frostboltGuid, st.settleUntil = bolt and now + C.FROSTBOLT_MAX or nil, bolt and Guid(a2) or nil, nil
        local pyro = S.Is("pyroblast", a3)
        change = change or pyro or st.pyroUntil ~= nil
        st.pyroUntil, st.pyroGuid, st.pyroSettle = pyro and now + C.PYRO_MAX or nil, pyro and Guid(a2) or nil, nil
        local wrath = S.Is("arcaneWrath", a3)
        change = change or wrath or st.wrathCasting
        st.wrathCasting, st.wrathGuid, st.wrathUntil = wrath, wrath and Guid(a2) or nil, wrath and now + C.WRATH_MAX or nil
        local blast = S.Is("arcaneBlast", a3)
        change = change or blast or st.abCastUntil or st.missilesUntil
        st.abCastUntil, st.abGuid = blast and now + C.AB_CAST_MAX or nil, blast and Guid(a2) or nil
        ClearMissiles()
        if change and live then Update(now) end
    elseif event == "UNIT_SPELLCAST_STOP" then
        -- STOP may precede SUCCEEDED. Allow the real result to settle before the next tick.
        if not (Plain(a1) and a1 == "player") then return end
        if st.abCastUntil and S.Is("arcaneBlast", a3) and EndsCast(event, st.abGuid, Guid(a2)) then
            st.abCastUntil, st.abGuid = nil, nil
            if live then Update(now) end
        elseif st.wrathCasting and S.Is("arcaneWrath", a3)
            and EndsCast(event, st.wrathGuid, Guid(a2)) then
            st.wrathUntil = now + C.CHARGE_LAG
        end
    elseif event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED" then
        if not (Plain(a1) and a1 == "player") then return end
        local function Of(key) return not Num(a3) or S.Is(key, a3) end
        local change = false
        if st.abCastUntil and Of("arcaneBlast") and EndsCast(event, st.abGuid, Guid(a2)) then
            st.abCastUntil, st.abGuid, change = nil, nil, true
        end
        if st.missilesUntil and Of("arcaneMissiles") and EndsCast(event, st.missilesGuid, Guid(a2)) then
            ClearMissiles()
            change = true
        end
        if st.wrathCasting and Of("arcaneWrath") and EndsCast(event, st.wrathGuid, Guid(a2)) then
            st.wrathCasting, st.wrathGuid, st.wrathUntil, change = false, nil, nil, true
        end
        if st.frostboltUntil and Of("frostbolt") and EndsCast(event, st.frostboltGuid, Guid(a2)) then
            st.frostboltUntil, st.frostboltGuid, change = nil, nil, true
        end
        if st.pyroUntil and Of("pyroblast") and EndsCast(event, st.pyroGuid, Guid(a2)) then
            st.pyroUntil, st.pyroGuid, change = nil, nil, true
        end
        if change and live then Update(now) end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not (Plain(a1) and a1 == "player" and Num(a3)) then return end
        local id = a3
        if S.Is("presenceOfMind", id) then
            st.pomActive = true
            if live then Update(now) end
            return
        end
        if st.pomActive and ConsumesPoM(id) then
            st.pomActive = false
        end
        if S.Is("arcaneBlast", id) then
            if EndsCast(event, st.abGuid, Guid(a2)) then st.abCastUntil, st.abGuid = nil, nil end
            -- Arcane Charges lasts 18 s from the FIRST stack; nothing refreshes or spends it.
            if not st.abStart or now >= st.abStart + C.AB_WINDOW then
                st.abStart = now
                st.abStacks = 1
            else
                st.abStacks = math.min(C.AB_MAX, st.abStacks + 1)
            end
            if enabled then S.Note(m, "AB " .. st.abStacks .. "/4") end
            if live then Update(now) end
            return
        end
        if S.Is("pyroblast", id) then
            st.pyroUntil, st.pyroGuid, st.pyroSettle = nil, nil, now + C.CHARGE_LAG
        end
        if S.Is("frostbolt", id) then
            st.frostboltUntil, st.frostboltGuid, st.settleUntil = nil, nil, now + C.CHARGE_LAG
            if live then Update(now) end
            return
        end
        if S.Is("arcaneWrath", id) then
            st.wrathCasting = false
            st.wrathGuid, st.wrathUntil = nil, nil
            S.Cast("arcaneWrath")
            Sweeps()
            if live then Update(now) end
            return
        end
        -- Fire Blast and Ice Lance share one 8 s category (19, Forever spell data).
        if S.Is("fireBlast", id) then
            S.Cast("fireBlast"); S.Cast("iceLance")
            Sweeps()
            if live then Update(now) end
            return
        end
        if S.Is("iceBarrier", id) then
            S.Cast("iceBarrier")
            Sweeps()
            return
        end
        if S.Is("iceLance", id) then
            S.Cast("iceLance"); S.Cast("fireBlast")
            Sweeps()
            if live then Update(now) end
            return
        end
        if S.Is("coneOfCold", id) then
            S.Cast("coneOfCold")
            Sweeps()
            if live then Update(now) end
            return
        end
        if S.Is("coldSnap", id) then
            S.Cast("coldSnap")
            S.ResetCooldown("coneOfCold")
            S.ResetCooldown("iceBarrier")
            Sweeps()
            if live then Update(now) end
            return
        end
    elseif enabled and event == "PLAYER_TARGET_CHANGED" then
        RefreshTargetAuras(tiles)
        if live then Update(now) end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        if S.CooldownEvent(a1, a2, a3, a4) == false then return end
        Sweeps()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_DEAD" then
        st.pomActive = false
        st.wrathCasting = false
        st.wrathGuid, st.wrathUntil = nil, nil
        st.abCastUntil, st.abGuid = nil, nil
        ClearMissiles()
        st.frostboltUntil, st.frostboltGuid, st.settleUntil = nil, nil, nil
        st.pyroUntil, st.pyroGuid, st.pyroSettle = nil, nil, nil
        if event == "PLAYER_DEAD" then st.abStart, st.abStacks = nil, 0 end
        if not enabled then return end
        if event == "PLAYER_ENTERING_WORLD" then Drive(S.inCombat) end
        EnsureTiles()
        Update(now)
    end
end

local function AttachParts()
    if tiles.arcane then
        AttachMissiles(tiles.arcane, "MissileBarrage", "mbWhy", true)
        AttachArcaneFire(tiles.arcane)
    end
    if tiles.fire then AttachFireParts(tiles.fire) end
    if tiles.frost then AttachFrostParts(tiles.frost) end
end

function m.OnCombat(_, entering)
    local now = ns.Now()
    Drive(entering)
    if entering then
        Update(now)
        return
    end
    -- Keep Arcane Charges window and Presence of Mind across brief OOC gaps between chain pulls;
    -- ArcaneState expires the 18 s window naturally by timestamp.
    EnsureTiles()
    -- Builds left for the fight's end, and talents learned since the tiles were built.
    AttachParts()
    if scorchTimer.pending and ScorchTimerOn() then AttachScorchTimer() end
    Update(now)
end

function m.OnProfile()
    if not S.Active(m) then return end
    Drive(S.inCombat)
    EnsureTiles()
    if not S.Locked() then AttachParts() end
    -- The ranks may have changed, and a picture can come a moment after the login.
    for _, t in pairs(tiles) do
        local spell = rawget(t.main, "hpSpell")
        if spell then S.SetIcon(t.main, spell) end
    end
    Update(ns.Now())
end

local Vis, Box, Coord = S.Vis, S.BuiltWord, S.Coord
local OPTS = { "mageArcane", "mageArcaneMode", "mageConserveAt", "mageWrathAt", "mageFire", "mageFrost", "mageFrostFoF",
    "mageColdSnap", "mageBarrier", "mageBarrierMode", "mageScorch", "mageScorchTimer" }
-- One tile's part: wanted and why, built or why not, shown, its word, the picture's spell, highlight, anchor.
local function TilePart(add, name, on, why, t, a)
    add(name .. "=" .. tostring(Db()[a.key]) .. "/" .. (on and "on" or "off") .. " why=" .. why)
    if not t then
        local whyNot = not S.Active(m) and "class" or (not on and "tileOff") or (not S.Kit() and "noKit")
            or (S.Locked() and "fight") or "notBuilt"
        add(name .. "Built=F why=" .. whyNot)
        return
    end
    add(("%sVis=%s plaque=%s/%s pic=%s glow=%s"):format(name, Vis(t.frame), tostring(t.word or "-"),
        tostring(t.kind or "-"), tostring(rawget(t.main, "hpSpell") or "-"), tostring(t.glow or "none")))
    if name ~= "fire" or S.CARD.ROW or not t.timerSide then S.CheckSides(t, add) end
    add(("%sAnchor=%s,%s w=%s"):format(name, Coord(Db()[a.key .. "X"]), Coord(Db()[a.key .. "Y"]), Coord(t.width))
        .. (a.pending and " pending" or ""))
end

-- A report a developer can read without the game: each gate says whether it is open and why.
function m.Check(_, add)
    local db = Db()
    local now = ns.Now()
    if Channeling(now) then
        add("missiles=channel left=" .. (st.missilesTimed and ("%.1fs"):format(st.missilesUntil - now) or "?"))
    end
    add(("talents mb=%s hu=%s fof=%s ib=%s ap=%s pom=%s"):format(TF(S.Talent("missileBarrage")), TF(S.Talent("heatingUp")),
        TF(S.Talent("fingersOfFrost")), TF(S.Talent("iceBarrier")), TF(S.Talent("arcanePower")), TF(S.Talent("presenceOfMind"))))
    add(("talents wc=%s is=%s cs=%s known ab=%s aw=%s fb=%s il=%s coc=%s sc=%s"):format(TF(S.Talent("wintersChill")),
        TF(S.Talent("improvedScorch")), TF(S.Talent("coldSnap")), TF(S.Knows("arcaneBlast")), TF(S.Knows("arcaneWrath")),
        TF(S.Knows("fireBlast")), TF(S.Knows("iceLance")), TF(S.Knows("coneOfCold")), TF(S.Knows("scorch"))))
    local t = tiles
    -- Arcane: the plaque's word and why (WRATH / TOO LATE / AB UP / BLAST / CONSERVE), the stacks and the native gates.
    local aOn, aWhy = ArcaneWhy()
    TilePart(add, "arcane", aOn, aWhy, t.arcane, arcaneAnchor)
    -- A tile not wanted says only why (its gates' last words would be another spec's, long ago).
    if aOn then
        local left = st.abStart and math.max(0, st.abStart + C.AB_WINDOW - ns.Now()) or 0
        add(("ab=%d left=%.1fs state=%s why=%s"):format(st.abStacks, left, st.arcaneState, tostring(st.arcaneWhy or "-")))
        -- The window's time in the picture, the charges' marks at its foot.
        local a = t.arcane
        local time = a and a.seconds
        add(("look time=%s marks=%s"):format(time and time:IsShown() and (rawget(time, "text") or time:GetText() or "") or "-",
            tostring(a and a.marks and a.marks.hpCount or "none")))
        local at = (tonumber(db.mageWrathAt) or -1) < 0 and "auto:" .. WrathNeed() or tostring(db.mageWrathAt)
        add(("wrathAt=%s mode=%s casting=%s pom=%s"):format(at, tostring(db.mageArcaneMode),
            TF(st.wrathCasting), TF(st.pomActive)))
        if st.arcaneWhy == "afterBlast" or st.arcaneWhy == "left<cast" then
            add(("follow=%.2fs wrath=%.2fs margin=%.2fs"):format(S.CastRemaining(now),
                S.CastSeconds("arcaneWrath") or C.WRATH_CAST, C.WRATH_MARGIN))
        end
        add("conserve=" .. tostring(st.conserveHeld or st.manaWhy))
        add("missilesBox=" .. Box(t.arcane, "MissileBarrage", st.mbWhy))
        add("missilesSide=" .. Vis(a and a.MissileBarrageSide))
        if ArcaneFire() then
            add("arcaneFire=on pyro=" .. Box(a, "hu", st.huWhy) .. " stacks=" .. Box(a, "huSide", st.huStackWhy))
        end
    end
    -- Fire: Fire Blast's readiness opens FIRE BLAST; the game draws the stacks; NO SCORCH under the tile.
    local fOn, fWhy = FireWhy()
    TilePart(add, "fire", fOn, fWhy, t.fire, fireAnchor)
    if fOn then
        local f = t.fire
        add(("fireState=%s why=%s pyroBox=%s"):format(st.fireState, tostring(st.fireWhy or "-"), Box(f, "hu", st.huWhy)))
        -- Where Heating Up's stacks stand (beside the card or as the picture's count), the highlight inside PYRO 1.5s.
        add(("look stacks=%s box=%s pyroGlow=%d"):format(S.CARD.ROW and "picture" or "beside",
            Box(f, S.CARD.ROW and "huPic" or "huSide", st.huStackWhy), f and f.gateGlows and #f.gateGlows or 0))
        add("fireAb=" .. tostring(st.fireAb or "-"))
        if st.fireMbWhy and st.fireMbWhy ~= "off" then add("fireMb=" .. tostring(st.fireMbWhy)) end
        if f and f.FireMissilesWrap then add("fireMbSide=" .. Vis(f.FireMissilesSide)) end
        if st.ffbHoldWhy and st.ffbHoldWhy ~= "off" then add("ffbHold=" .. tostring(st.ffbHoldWhy)) end
    end
    if fOn or S.Has("improvedScorch") then
        add(("noScorch=%s box=%s"):format(db.mageScorch == false and "option" or tostring(st.scorchArm or "idle"),
            scorchChip.Status()))
        if ScorchOn() or scorchChip.built or scorchChip.failed or scorchChip.pending then
            add(scorchChip.CheckLine("scorch", st.scorchArm))
        end
        local tWhy = db.mageScorchTimer == false and "option" or tostring(scorchTimer.armWhy or "idle")
        if tWhy == "noTalent:improvedScorch" then tWhy = "noTalent:is" end
        add(("scorchTimer=%s box=%s host=%s"):format(tWhy, ScorchTimerStatus(), tostring(scorchTimer.hostKind or "none")))
    end
    -- Frost: LANCE x4 open while Ice Lance is ready, CONE armed with Winter's Chill, BARRIER while it is missing.
    local rOn, rWhy = FrostWhy()
    TilePart(add, "frost", rOn, rWhy, t.frost, frostAnchor)
    if rOn then
        add(("lance=%s fofBox=%s"):format(tostring(st.lanceWhy or "-"), Box(t.frost, "FingersOfFrost", st.fofWhy)))
        -- Fingers of Frost's stacks as the picture's count (the game's, from 1); its head by the own Frostbolt.
        add(("look fofCount=%s fofHead=%s"):format(t.frost and t.frost.fofChip and "native" or "none", tostring(st.fofHead or "-")))
        add(("fofMode=%s coldSnap=%s"):format(tostring(db.mageFrostFoF or "shatter"), tostring(st.snapWhy or "-")))
        add(("cone=%s box=%s"):format(tostring(st.coneArm or "-"), Box(t.frost, "cone", st.coneWhy)))
        add(("barrier=%s box=%s%s"):format(tostring(st.barrierArm or "-"),
            Box(t.frost, "barrier", st.barrierWhy),
            db.mageBarrierMode == "frigid" and " mode=frigid" or ""))
        add(("cd=il:%s/cc:%s/cs:%s"):format(
            tostring(S.Ready("iceLance") or "?"):sub(1, 4), tostring(S.Ready("coneOfCold") or "?"):sub(1, 4),
            tostring(S.Ready("coldSnap") or "?"):sub(1, 4)))
    end
    S.OptsLine(add, OPTS)
    if journal.errors > 0 then add("errors=" .. journal.errors) end
end
M.ArcaneWhy, M.FireWhy, M.FrostWhy = ArcaneWhy, FireWhy, FrostWhy

-- ---------------------------------------------------------------------------------------------
-- Spec option pages (Arcane, Fire, Frost) and stage previews.
-- ---------------------------------------------------------------------------------------------
-- sides: what stands beside the card under a word that is the game's own in a fight.
local function Sayer(paint, sides)
    return function(t, d)
        t.card.hpCools = d and d.cools
        if not d or d.own then paint(t, d); return end
        paint(t)
        local lit = d.lit
        if lit == nil then lit = d.palette ~= "wait" end
        Paint(t, d.state, d.palette, d.spell, lit, d.palette == "twist" and S.Framed(d) ~= false, false)
        if t.main and rawget(t.main, "hpCount") then S.SetCount(t.main, d.count) end
        if sides then sides(t, d) end
    end
end
local function Sample(build, mine, say)
    return function(parent)
        return S.CardSample(parent, function(holder) return build(holder, true) end, say, S.CARD.W, C.H, mine)
    end
end
SayArcane = Sayer(function(t, d)
    PaintArcane(t, d or Blast() and ARCANE_SAMPLE or ARCANE_BARE)
end, function(t, d)
    -- The word may have brought another picture to the other end of the row.
    if S.CARD.ROW then S.SideSpells(t, "fireBlast", "arcaneWrath"); return end
    -- On the card the head's own picture covers the stacks and their time.
    if d.spell == "pyroblast" then S.SetCount(t.flankL, 3) end
    S.Lit(t.flankR, false)
    S.SetTime(t.main, nil)
    if t.marks then t.marks.On(false) end
end)
local ArcaneSample = Sample(BuildArcane, ArcaneOn, SayArcane)
SayFire = Sayer(PreviewFire, function(t, d)
    PreviewStacks(t, d.stacks)
    FireSides(t, false, d.spell == "fireBlast")
end)
local FireSample = Sample(BuildFire, FireOn, SayFire)
SayFrost = Sayer(PreviewFrost, function(t, d)
    local right, rests = FrostRight(), d.state == "FROST"
    if S.CARD.ROW and rests then S.CardSpell(t.main, right, false); S.Lit(t.main, false) end
    FrostSides(t, right, false, rests or d.state == "SHATTER" or d.spell == "iceLance", d.spell == right)
end)
local FrostSample = Sample(BuildFrost, FrostOn, SayFrost)
-- What a build or a setting never shows has no word there; a page looked at by another spec's mage shows the usual ones.
local function Wrath() return not NoWrath() end
-- Whether Arcane Wrath waits for stacks, which can run out under it, or is cast as soon as it is ready (WrathNeed).
local function Stacked() return Wrath() and (not ArcaneOn() or WrathNeed() > 0) end
local function AtOnce() return Wrath() and not Stacked() end
local Arcane, Fire, Frost = S.WordsOf(ArcaneOn), S.WordsOf(FireOn), S.WordsOf(FrostOn)
local function Lance() return not FrostOn() or S.Knows("iceLance") ~= false end
local function AnyLance() return Lance() and Db().mageFrostFoF == "any" end
local function Shatter() return Lance() and Db().mageFrostFoF ~= "any" end
-- CONSERVE: asked for by hand, or by the mana once it is low.
local function Saving() return Wrath() and Db().mageArcaneMode == "conserve" end
local function LowMana() return Wrath() and (Db().mageArcaneMode or "auto") == "auto" and (tonumber(Db().mageConserveAt) or 0.35) > 0 end
-- A channel is told by the arcane card where that one stands as well.
local function Alone() return not ArcaneOn() end
local function OneStack() return NoWrath() and Blast() end
-- own: painted by the spec's own paint (its charges and their time); the others are heads the game draws in a fight.
S.Words("mageArcane", {
    { own = true, state = "BLAST", palette = "twist", glow = false, stacks = 2, left = 5.6, cools = "arcaneWrath", when = function() return Wrath() and Blast() end,
        "Cast Arcane Blast. The marks count your stacks.", "Wirke Arkanschlag. Die Striche zählen deine Stacks." },
    { own = true, state = "BLAST", palette = "twist", glow = true, stacks = 0, left = 0, when = OneStack, "Your Arcane Blast stack is gone. Cast one again.",
        "Dein Stack Arkanschlag ist weg. Wirke ihn wieder." },
    { own = true, state = "AB UP", palette = "wait", stacks = 1, left = 5.6, when = OneStack, "Your one Arcane Blast stack is up. Cast something else.",
        "Dein einer Stack Arkanschlag steht. Wirke etwas anderes." },
    { own = true, state = "FIRE BLAST", palette = "twist", glow = true, stacks = 2, left = 5.6, when = function() return Blast() and not (ArcaneOn() and FireOn()) end,
        "Fire Blast is ready. It goes before Arcane Blast.",
        "Feuerschlag ist bereit. Er kommt vor Arkanschlag." },
    { usual = true, own = true, state = "WRATH", palette = "twist", glow = true, stacks = 4, left = 9.4, wrathReady = true, when = Stacked,
        "Cast Arcane Wrath now. It still lands before your stacks run out.", "Wirke jetzt Arkanen Zorn. Er kommt noch an, bevor deine Stacks auslaufen." },
    { usual = true, own = true, state = "WRATH", palette = "twist", glow = true, stacks = 2, left = 5.6, wrathReady = true, when = AtOnce,
        "Arcane Wrath is ready. Cast it now, whatever your stacks.", "Arkaner Zorn ist bereit. Wirke ihn jetzt, egal wie viele Stacks stehen." },
    { own = true, state = "TOO LATE", palette = "warn", stacks = 4, left = 1.2, wrathReady = true, when = Stacked, "Arcane Wrath would come too late for these stacks.",
        "Für diese Stacks käme Arkaner Zorn zu spät." },
    { own = true, state = "HOLD", palette = "swing", stacks = 4, left = 1.8, "Finish your Arcane Missiles first.", "Lass deine Arkanen Geschosse erst durchlaufen." },
    { state = "MISSILES", palette = "twist", spell = "arcaneMissiles", when = Arcane("missileBarrage"), "Missile Barrage procced. Cast Arcane Missiles.",
        "Geschosssalve hat ausgelöst. Wirke Arkane Geschosse." },
    { state = "PYRO 1.5s", palette = "twist", spell = "pyroblast", when = ArcaneFire, "3 Heating Up stacks. Pyroblast takes only 1.5 seconds.",
        "3 Stacks Aufheizen. Pyroschlag dauert nur noch 1,5 Sekunden." },
    { state = "CONSERVE", palette = "wait", spell = "scorch", lit = true, when = LowMana,
        "Low on mana with full stacks, and Arcane Wrath isn't ready. Save mana with Scorch.",
        "Wenig Mana, volle Stacks, und Arkaner Zorn ist nicht bereit. Spar Mana mit Versengen." },
    { own = true, state = "CONSERVE", palette = "wait", stacks = 4, left = 5.6, when = Saving,
        "Your stacks are full and Arcane Wrath isn't ready. Save mana with Scorch.", "Deine Stacks sind voll, und Arkaner Zorn ist nicht bereit. Spar Mana mit Versengen." },
    { own = true, state = "WAIT", palette = "wait", spell = "arcaneMissiles", stacks = 0, left = 0, when = function() return not Blast() end,
        "Nothing is due. Once Missile Barrage procs, the word turns gold.", "Gerade ist nichts fällig. Löst Geschosssalve aus, wird das Wort gold." },
}, ArcaneOn)
S.Words("mageFire", {
    { usual = true, state = "FIRE BLAST", palette = "twist", spell = "fireBlast", glow = NoFrostfire, stacks = 2, when = Fire("heatingUp"),
        "Fire Blast is ready and adds a Heating Up stack.", "Feuerschlag ist bereit und gibt dir einen Stack Aufheizen." },
    { state = "FIRE BLAST", palette = "twist", spell = "fireBlast", glow = NoFrostfire, when = function() return FireOn() and not S.Has("heatingUp") end,
        "Fire Blast is ready.", "Feuerschlag ist bereit." },
    { state = "PYRO 1.5s", palette = "twist", spell = "pyroblast", stacks = 3, cools = "fireBlast", when = Fire("heatingUp"),
        "3 Heating Up stacks. Pyroblast takes only 1.5 seconds.", "3 Stacks Aufheizen. Pyroschlag dauert nur noch 1,5 Sekunden." },
    { state = "MISSILES", palette = "twist", spell = "arcaneMissiles", stacks = 1, cools = "fireBlast", when = Fire("missileBarrage", Alone),
        "Missile Barrage procced. Cast Arcane Missiles.", "Geschosssalve hat ausgelöst. Wirke Arkane Geschosse." },
    { state = "ARCANE BLAST", palette = "twist", spell = "arcaneBlast", stacks = 1, cools = "fireBlast",
        when = function() return FireOn() and not ArcaneOn() and S.Knows("arcaneBlast") == true and S.Knows("arcaneWrath") == false end,
        "Your Arcane Blast stack is gone. Cast one again.", "Dein Stack Arkanschlag ist weg. Wirke ihn wieder." },
    { state = "HOLD BLAST", palette = "wait", spell = "fireBlast", stacks = 2, when = function() return FireOn() and S.Has("fingersOfFrost") end,
        "Two Fingers of Frost charges are up. Keep Fire Blast for later.", "Zwei Ladungen Eisige Finger stehen. Heb dir Feuerschlag auf." },
    { state = "HOLD", palette = "swing", spell = "arcaneMissiles", cools = "fireBlast", when = Alone, "Finish your Arcane Missiles first.",
        "Lass deine Arkanen Geschosse erst durchlaufen." },
}, FireOn)
S.Words("mageFrost", {
    { usual = true, state = "SHATTER", palette = "twist", spell = "frostbolt", count = 1, when = Frost("fingersOfFrost", Shatter),
        "Last Fingers of Frost charge. Start Frostbolt, Ice Lance comes right after.",
        "Letzte Ladung Eisige Finger. Beginne Frostblitz, direkt danach kommt Eislanze." },
    { state = "LANCE", palette = "twist", spell = "iceLance", count = 1, when = Frost("fingersOfFrost", Shatter), "Your Frostbolt is on its way. Send Ice Lance after it.",
        "Dein Frostblitz ist unterwegs. Schick Eislanze hinterher." },
    { usual = true, state = "LANCE x4", palette = "twist", spell = "iceLance", count = 2, when = Frost("fingersOfFrost", AnyLance),
        "Fingers of Frost is up. Ice Lance hits four times as hard.",
        "Eisige Finger ist da. Eislanze trifft viermal so hart." },
    { state = "CONE", palette = "run", spell = "coneOfCold", when = Frost("wintersChill"),
        "5 stacks of Winter's Chill. Cone of Cold is due.", "5 Stacks Winterkälte. Jetzt Kältekegel." },
    { state = "SNAP", palette = "twist", spell = "coldSnap", when = Frost("coldSnap", function() return Db().mageColdSnap ~= false end),
        "Cone of Cold is on cooldown. Cold Snap resets it.", "Kältekegel hat noch Abklingzeit. Kälteeinbruch setzt sie zurück." },
    { state = "BARRIER", palette = "twist", spell = "iceBarrier",
        when = Frost("iceBarrier", function() return Db().mageBarrier ~= false and Db().mageBarrierMode ~= "frigid" end),
        "Your Ice Barrier is gone and ready again.", "Deine Eisbarriere fehlt und ist wieder bereit." },
    { state = "BARRIER", palette = "twist", spell = "iceBarrier",
        when = Frost("iceBarrier", function() return Db().mageBarrier ~= false and Db().mageBarrierMode == "frigid" end),
        "Frigid Power has run out, and Ice Barrier is ready to bring it back.", "Frigid Power ist ausgelaufen, und Eisbarriere ist bereit, um es zurückzuholen." },
    { state = "HOLD", palette = "swing", spell = "arcaneMissiles", when = function() return Alone() and not FireOn() end,
        "Finish your Arcane Missiles first.", "Lass deine Arkanen Geschosse erst durchlaufen." },
    { state = "FROST", palette = "wait", spell = "frostbolt", "Cast Frostbolt until something better is ready.", "Wirke Frostblitz, bis etwas Besseres bereit ist." },
}, FrostOn)

S.Page({
    key = "mageArcane", group = "mage", name = L.MAGE_PAGE_ARCANE, module = m, order = 60, icon = S.SPEC_ICON.mageArcane,
    sample = ArcaneSample, sub = L.MAGE_PAGE_SUB_ARCANE, segW = 240,
    build = function(page, kit)
        local Lk = kit.L
        kit.Heading(page, Lk.MAGE_SEC_ARCANE, 400574)
        kit.SegmentRow(page, "mageArcane", Lk.MAGE_ARCANE, Lk.MAGE_ARCANE_TIP, 180,
            { { "auto", Lk.MAGE_AUTO }, { "on", Lk.MAGE_ON }, { "off", Lk.MAGE_OFF } })
        kit.SegmentRow(page, "mageArcaneMode", Lk.MAGE_ARCANE_MODE, Lk.MAGE_ARCANE_MODE_TIP, 198,
            { { "auto", Lk.MAGE_AUTO }, { "burn", Lk.MAGE_MODE_BURN }, { "conserve", Lk.MAGE_MODE_CONSERVE } })
        -- The threshold is Auto's alone: dimmed while Burn or Conserve is chosen.
        kit.SliderRow(page, "mageConserveAt", Lk.MAGE_CONSERVE_AT, Lk.MAGE_CONSERVE_TIP, 0, 0.7, 0.05, kit.Percent, true).dimBy = function()
            local mode = Db().mageArcaneMode
            return mode ~= nil and mode ~= "auto"
        end
        kit.SegmentRow(page, "mageWrathAt", Lk.MAGE_WRATH_AT, Lk.MAGE_WRATH_AT_TIP, 200,
            { { -1, Lk.MAGE_AUTO }, { 0, Lk.MAGE_WRATH_ANY }, { 3, "3+" }, { 4, "4" } })
    end,
})

S.Page({
    key = "mageFire", group = "mage", name = L.MAGE_PAGE_FIRE, module = m, order = 61, icon = S.SPEC_ICON.mageFire,
    sample = FireSample, sub = L.MAGE_PAGE_SUB_FIRE,
    build = function(page, kit)
        local Lk = kit.L
        kit.Heading(page, Lk.MAGE_SEC_FIRE, 11366)
        kit.Needs(kit.SegmentRow(page, "mageFire", Lk.MAGE_FIRE, Lk.MAGE_FIRE_TIP, 180,
            { { "auto", Lk.MAGE_AUTO }, { "on", Lk.MAGE_ON }, { "off", Lk.MAGE_OFF } }), "heatingUp")
        kit.Needs(kit.ToggleRow(page, "mageScorchTimer", Lk.MAGE_SCORCH_TIMER, Lk.MAGE_SCORCH_TIMER_TIP), "improvedScorch")
        kit.Needs(kit.ToggleRow(page, "mageScorch", Lk.MAGE_SCORCH, Lk.MAGE_SCORCH_TIP), "improvedScorch")
    end,
})

S.Page({
    key = "mageFrost", group = "mage", name = L.MAGE_PAGE_FROST, module = m, order = 62, icon = S.SPEC_ICON.mageFrost,
    sample = FrostSample, sub = L.MAGE_PAGE_SUB_FROST, segW = 288,
    build = function(page, kit)
        local Lk = kit.L
        kit.Heading(page, Lk.MAGE_SEC_FROST, 400640)
        kit.Needs(kit.SegmentRow(page, "mageFrost", Lk.MAGE_FROST, Lk.MAGE_FROST_TIP, 180,
            { { "auto", Lk.MAGE_AUTO }, { "on", Lk.MAGE_ON }, { "off", Lk.MAGE_OFF } }), { "fingersOfFrost", "iceBarrier" })
        kit.Needs(kit.SegmentRow(page, "mageFrostFoF", Lk.MAGE_FOF_MODE, Lk.MAGE_FOF_MODE_TIP, 224,
            { { "shatter", Lk.MAGE_FOF_SHATTER }, { "any", Lk.MAGE_FOF_ANY } }), "fingersOfFrost")
        kit.Needs(kit.ToggleRow(page, "mageColdSnap", Lk.MAGE_COLD_SNAP, Lk.MAGE_COLD_SNAP_TIP), "coldSnap")
        kit.Needs(kit.ToggleRow(page, "mageBarrier", Lk.MAGE_BARRIER, Lk.MAGE_BARRIER_TIP), "iceBarrier")
        kit.Needs(kit.SegmentRow(page, "mageBarrierMode", Lk.MAGE_BARRIER_MODE, Lk.MAGE_BARRIER_MODE_TIP, 240,
            { { "shield", Lk.MAGE_BARRIER_SHIELD }, { "frigid", Lk.MAGE_BARRIER_FRIGID } }), "iceBarrier").dimBy = function()
            return Db().mageBarrier == false
        end
    end,
})
