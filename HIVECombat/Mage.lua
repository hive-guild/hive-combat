-- Mage.lua: Arcane, Fire and Frost/Frostfire tiles for WoW Forever mages.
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
--     - Missile Barrage (talent 400588, buff 400589, 15 s): native HELPFUL|PLAYER AuraContainer overlay ("MISSILES").
--   * Fire (and Arcane-Fire / Frostfire hybrids):
--     - Heating Up (talent 400624, buff 400625, 20 s, max 3 stacks): Fire Blast (8 s CD) always grants +1 stack
--       on hit (+2 on crit), and 3 stacks cut Pyroblast from 6 s to 1.5 s (talents_fire.go).
--     - Native AuraContainer draws the exact stack count and drives two native SetApplicationBar gates:
--       >= 2 stacks + Fire Blast ready -> "FIRE BLAST"; >= 3 stacks -> "PYRO 1.5s".
--   * Frost (and Frostfire):
--     - Fingers of Frost (talent 400647, buff 400669, 15 s): native AuraContainer highlights Ice Lance ("LANCE x4":
--       +300 % on a frozen target, 1240047; measured x4.05), only while Ice Lance is off its 8 s cooldown
--       (category 19, shared with Fire Blast; ice_lance.go:17-19).
--     - Winter's Chill (talent 11180, debuff 12579 on the target, up to 5 stacks, 15 s, spent by Cone of Cold):
--       native SetApplicationBar gate at exactly 5 stacks -> "CONE" while Cone of Cold is ready (frost.apl.json).
--     - Cold Snap lights only while Cone of Cold has at least 7 s left (frost.apl.json), by the own cast's time.
--     - Frostfire (Heating Up + Fingers of Frost, no Ice Barrier): no Frost tile in Auto. ffb.apl.json never casts Ice
--       Lance: it would take the proc from Frostfire Bolt and Fire Blast's shared cooldown with it.
--   * Improved Scorch (talent 11095): Fire Vulnerability (22959, 30 s, 1-5 stacks, each mage's own)
--     -> native NO SCORCH chip while missing on the enemy target, plus a compact 32x32 native
--     HARMFUL|PLAYER side timer (S.TimedStackFace + S.BindTimedStack + warning ColorCurve) showing
--     remaining seconds and 1-5 stacks while active (works for Deep Fire, Frostfire 0/29/22 and
--     Arcane-Fire / leveling builds with Improved Scorch even without Heating Up).
--     - Ice Barrier (11426..13033, 30 s CD): native inverted missing-buff AuraContainer gate ("BARRIER") whenever
--       off cooldown and the shield is absent (including after an early break from damage).
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L

local M = {}
ns.Mage = M

local INK = S.INK   -- obsidian (UI.COLOR.ink; its fallback in Specs.lua)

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
    AB_CAST_MAX = 2.0,     -- an Arcane Blast in progress is over by then, whatever became of it
    TAG_W = 92,            -- missing-debuff chip under the tile (Warlock.lua NO IMMOLATE)
    -- The shared measures (Specs.lua, S.TILE; the fallbacks are the same values). The chip 18
    -- high with its word at 12, the Arcane window's time in the middle of its field with a foot line, the
    -- stacks in the corner chip, the Arcane charges as marks under the plaque (UI.Marks: 12 wide, 2 apart).
    TAG_H = S.TILE.TAG_H or 18,
    TAG_SIZE = S.TILE.TAG_SIZE or 12,
    SCORCH_ICON = 22959,   -- Fire Vulnerability (22959, Improved Scorch debuff icon)
    SCORCH_WARN_AT = 5,    -- warn below 6 s (amber at 3-5 s, ember red below 3 s)
    W = S.TILE.ICON_W * 2 + S.TILE.MID,
    H = S.TILE.H,
    ICON = S.TILE.ICON_W,
    PLATE_W = S.TILE.PLATE_W or 72,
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
        "Deine Arkanschlag-Stapel und ihre 18 Sekunden. TOO LATE, wenn die Zeit für Arkanen Zorn nicht mehr reicht.",
    },
    MAGE_ARCANE_MODE = { "Mana Mode", "Mana-Modus" },
    MAGE_ARCANE_MODE_TIP = {
        "CONSERVE asks for a cheap filler like Scorch. Auto does that on low mana, Burn never, Conserve always.",
        "CONSERVE heißt: lieber ein günstiger Füller wie Versengen. Auto meldet das bei wenig Mana, Burn nie, "
            .. "Sparen immer.",
    },
    MAGE_MODE_BURN = { "Burn", "Burn" },
    MAGE_MODE_CONSERVE = { "Conserve", "Sparen" },
    MAGE_CONSERVE_AT = { "Conserve below", "Sparen unter" },
    MAGE_CONSERVE_TIP = { "Mana below which Auto shows CONSERVE.", "Unter diesem Mana zeigt Auto CONSERVE." },
    MAGE_WRATH_AT = { "Arcane Wrath from", "Arkaner Zorn ab" },
    MAGE_WRATH_AT_TIP = {
        "Stacks you need for WRATH. Auto takes 4 with Heating Up, otherwise any.",
        "So viele Stapel braucht WRATH. Auto nimmt 4 mit Aufheizen, sonst jeden Stand.",
    },
    MAGE_FIRE_TILE = { "Fire Tile", "Feuer-Kachel" },
    MAGE_SCORCH_ANCHOR = { "Scorch", "Versengen" },
    MAGE_SCORCH_TIMER_ANCHOR = { "Scorch Timer", "Versengen-Timer" },
    MAGE_FIRE = { "Fire Tile", "Feuer-Kachel" },
    MAGE_FIRE_TIP = {
        "FIRE BLAST at 2 Heating Up stacks, PYRO 1.5s at 3. ARCANE BLAST when that buff needs renewing.",
        "FIRE BLAST bei 2 Stapeln Aufheizen, PYRO 1.5s bei 3. ARCANE BLAST, wenn dieser Buff erneuert werden muss.",
    },
    MAGE_FROST_TILE = { "Frost Tile", "Frost-Kachel" },
    MAGE_FROST = { "Frost Tile", "Frost-Kachel" },
    MAGE_FROST_TIP = {
        "Fingers of Frost with SHATTER or LANCE x4, and CONE at 5 stacks of Winter's Chill.",
        "Eisige Finger mit SHATTER oder LANCE x4, dazu CONE bei 5 Stapeln Winterkälte.",
    },
    MAGE_FOF_MODE = { "Fingers of Frost", "Eisige Finger" },
    MAGE_FOF_MODE_TIP = {
        "1 stack: SHATTER on the last one, for Frostbolt into Ice Lance. 1-2 stacks: LANCE x4 on both.",
        "1 Stapel: SHATTER beim letzten, für Frostblitz mit Eislanze. 1–2 Stapel: LANCE x4 bei beiden.",
    },
    MAGE_FOF_SHATTER = { "1 Stack (Shatter)", "1 Stapel (Shatter)" },
    MAGE_FOF_ANY = { "1-2 Stacks", "1–2 Stapel" },
    MAGE_COLD_SNAP = { "Cold Snap", "Kälteeinbruch" },
    MAGE_COLD_SNAP_TIP = {
        "Lights up for 3 seconds after Cone of Cold, when the reset is worth the most.",
        "Leuchtet 3 Sekunden lang nach Kältekegel. Dann bringt das Zurücksetzen am meisten.",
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
        "Stapel und Restzeit deiner Feuerverwundbarkeit. Unter 5 s orange, unter 3 s rot.",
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
-- Fire Blast's shorter cooldown included (Specs.lua S.Share, #15).
S.Share("fireLance", "fireBlast", "iceLance")

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    PLAYER_DEAD = true,
    UNIT_SPELLCAST_START = true,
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

local function Db() return ns.db or {} end
local function Num(v) return Plain(v) and type(v) == "number" end
local function TF(v)
    if v == true then return "T" elseif v == false then return "F" end
    return "?"
end

local function TargetEnemy()
    local okE, exists = pcall(_G.UnitExists, "target")
    if not (okE and Plain(exists) and exists == true) then return false end
    local okA, attack = pcall(_G.UnitCanAttack, "player", "target")
    local okD, dead = pcall(_G.UnitIsDead, "target")
    if not (okA and Plain(attack) and okD and Plain(dead)) then return nil end
    return attack == true and dead ~= true
end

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
local function FireWhy() return Want(Db().mageFire, FIRE_KEYS) end
local function FrostWhy()
    local v = Db().mageFrost
    -- Frostfire (0/29/22): Fingers of Frost go to Frostfire Bolt, never to Ice Lance (ffb.apl.json); the Fire tile
    -- has its HOLD BLAST.
    if v ~= "on" and v ~= "off" and S.Has("heatingUp") and S.Has("fingersOfFrost") and not S.Has("iceBarrier") then
        return false, "frostfire:fireTile"
    end
    return Want(v, FROST_KEYS)
end
local function ArcaneOn() return ns.ClassDisplaysEnabled() and (ArcaneWhy()) end
local function FireOn() return ns.ClassDisplaysEnabled() and (FireWhy()) end
local function FrostOn() return ns.ClassDisplaysEnabled() and (FrostWhy()) end
M.ArcaneOn, M.FireOn, M.FrostOn = ArcaneOn, FireOn, FrostOn

-- ---------------------------------------------------------------------------------------------
-- /hc check: a note on each change only (not every tick), and the driver's errors where the report shows them.
-- ---------------------------------------------------------------------------------------------
local said = {}
local function Say(key, value)
    if said[key] == value then return end
    said[key] = value
    S.Note(m, key .. "=" .. tostring(value))
end
M.said = said
local errors = 0
local function Fail(err)
    errors = errors + 1
    if ns.NoteError then ns.NoteError("mage", err) else S.lastError = "mage: " .. tostring(err) end
end

-- ---------------------------------------------------------------------------------------------
-- State: plain timestamps and counts from the mage's own casts.
-- ---------------------------------------------------------------------------------------------
local st = {
    abStart = nil, abStacks = 0,
    pomActive = false,
    wrathCasting = false,
    abCastUntil = nil,
    arcaneState = "BLAST",
    fireState = "BUILD",
    frostState = "CAST",
    manaWhy = "off",
    mbWhy = "none", huWhy = "none", fofWhy = "none", barrierWhy = "none",
    coneWhy = "none", scorchWhy = "none", snapWhy = "none",
    lanceReady = false, coneArmed = false, scorchArmed = false, conserveHeld = false, snapOn = false,
}
M.state = st

local function WrathCastTime()
    local id = S.Rank("arcaneWrath")
    local info = id and C_Spell and type(C_Spell.GetSpellInfo) == "function" and select(2, pcall(C_Spell.GetSpellInfo, id))
    if type(info) == "table" and Plain(info.castTime) and type(info.castTime) == "number" and info.castTime > 0 then
        return info.castTime / 1000
    end
    return C.WRATH_CAST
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
local function ArcaneState(now)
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
    d.stacks = stacks
    d.left = left
    d.state = "BLAST"
    d.palette = "wait"
    d.glow = nil
    d.wrathLit = wrathReady
    d.mode = mode
    d.why = nil
    -- The Arcane Blast beyond the stacks, which gives way to CONSERVE; building them does not. Pure Arcane (0+) has no
    -- number of its own to reach: the full four.
    -- Every other state keeps its word: TOO LATE says what CONSERVE would hide.
    d.filler = false
    -- d.why: the reason in a word or two, for /hc check (never a number the game protects: own casts and timers only).
    if st.wrathCasting then
        -- Already casting an Arcane Wrath that started in time: hold WRATH instead of flashing TOO LATE mid-cast.
        d.state, d.palette, d.wrathLit, d.why = "WRATH", "twist", true, "casting"
    elseif pom and wrathReady then
        -- The next cast takes Presence of Mind: Arcane Wrath, whatever the stacks (arcane/arcaneFireFill.apl.json).
        d.state, d.palette, d.glow, d.why = "WRATH", "twist", "right", "pom"
    elseif stacks >= wrathNeed and wrathKnown then
        if wrathReady then
            -- The cast time only where Wrath is actually ready and left <= 4 s (avoids a C_Spell.GetSpellInfo table per tick).
            local enoughTime = anyStacks or (left >= 4.0) or (left >= (WrathCastTime() + C.WRATH_MARGIN))
            if enoughTime then
                d.state, d.palette, d.glow, d.why = "WRATH", "twist", "right", STACKS_GE[wrathNeed] or ("stacks>=" .. wrathNeed)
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
        if stacks > 0 and left > C.AB_CAST then
            d.state, d.palette, d.why = "AB UP", "wait", "noWrath:stack up"
        else
            -- Recast now: the filled word and the glow on the field it names.
            d.state, d.palette, d.glow, d.why = "BLAST", "twist", "left", "noWrath:recast"
        end
    else
        -- No stack yet: start the window now, filled and lit; a stack up: the window runs.
        d.state, d.palette, d.glow = "BLAST", stacks > 0 and "swing" or "twist", stacks == 0 and "left" or nil
        d.why = wrathKnown and (STACKS_LT[wrathNeed] or ("stacks<" .. wrathNeed)) or "wrath?"
    end
    if d.state == "BLAST" then
        -- Too few stacks, or a window that ends before another cast lands in it: this one is worth its mana.
        local full = wrathKnown and (anyStacks and C.AB_MAX or wrathNeed) or 1
        d.filler = stacks >= full and left > C.AB_CAST
    end
    -- Conserve by hand: the Arcane Blast filler gives way, a due Arcane Wrath and the stacks do not.
    if mode == "conserve" and d.filler then
        d.state, d.palette, d.glow, d.why = "CONSERVE", "wait", nil, "mode:conserve"
    end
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
    if st.abStart and st.abStart + C.AB_WINDOW - now > C.AB_CAST then return false, "up" end
    if S.Usable("arcaneBlast") ~= true then return false, "oom" end
    return true, "due"
end
M.BlastDue = BlastDue

-- ---------------------------------------------------------------------------------------------
-- Shared tile building helper (Row look matching Twist.lua / Hunter.lua / Prot.lua).
-- ---------------------------------------------------------------------------------------------
local function Field(parent, point, x)
    local K = S.Kit()
    local f = S.Field(parent, C.H)
    f:SetSize(C.ICON, C.H)
    f:SetPoint(point, parent, point, x, 0)
    K.Crop(f.icon, C.ICON - 2, C.H - 2)
    -- Wrap K.Glow in a dedicated parent frame so ApplyManaGate dims ALL highlight styles (corners, rim,
    -- proc, ants, pulse, pixel, sweep) cleanly when CONSERVE activates.
    local glowWrap = CreateFrame("Frame", nil, f)
    glowWrap:SetAllPoints(f)
    local _, pick = K.Glow(glowWrap, nil, C.ICON, C.H)
    f.glowTop, f.glow = glowWrap, pick
    pick("none")
    return f
end

local function BaseTile(parent, pipCount)
    local K = S.Kit()
    if not K then return nil end
    local t = { parent = parent }
    K.Solid(parent, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
    local middle = K.Solid(parent, "BORDER", INK)
    middle:SetPoint("TOPLEFT", C.ICON + 1, -1)
    middle:SetPoint("BOTTOMRIGHT", -(C.ICON + 1), 1)
    t.left = Field(parent, "TOPLEFT", 0)
    t.right = Field(parent, "TOPRIGHT", 0)

    -- The Arcane window's time in the middle of the left field, the time left as its foot line.
    t.seconds = S.FieldTime(t.left)
    t.bar = S.FieldRun(t.left, "guard")
    S.SetTime(t.left, nil)

    t.plates = {}
    for _, kind in ipairs({ "wait", "twist", "swing", "warn" }) do
        local plate, text = K.Plate(parent, K.PLAQUES[kind], "", C.PLATE_W, K.BADGE_H, K.BADGE_SIZE)
        S.PlacePlaque(plate, parent, pipCount and pipCount > 0)
        plate:SetFrameLevel(parent:GetFrameLevel() + 6)
        plate:Hide()
        t.plates[kind] = { plate = plate, text = text }
    end

    -- The Arcane charges: marks under the plaque, as they count something (12 wide, 2 apart on a black carrier).
    if pipCount and pipCount > 0 then t.marks = S.MarksUnder(t.plates.wait.plate, pipCount) end

    -- The tile's size and the chip under it follow the highlight's kind (S.GlowRoom). The tile holds the game's aura
    -- containers: laid out of a fight only (Relay; as Rogue.lua).
    function t.Lay()
        local side, up = S.GlowRoom(C.ICON, C.H)
        local w = math.max(C.W, 2 * C.ICON + C.PLATE_W + 2 * side)
        parent:SetSize(w, C.H)
        t.width = w
        t.layKind = S.GlowKind()
        t.belowGap = math.max(4, up)
        if t.snap then
            local snapSide = S.GlowRoom(C.H, C.H)
            t.snapGap = side + snapSide
            t.dockMode = S.AttachSide(t.snap, parent, t.snapGap, t.snapAnchor)
            -- The band joins Cold Snap to the tile: its piece lies in Cold Snap's frame, so that it
            -- comes and goes with it, one unit onto the tile and the field (the band's key lines lie on theirs).
            if t.snapBand then
                local bridge = t.snapBridge
                bridge:ClearAllPoints()
                if t.dockMode == "free" then
                    t.snapBand:Hide()
                else
                    local a, b = parent, t.snap
                    if t.dockMode == "left" then a, b = t.snap, parent end
                    bridge:SetPoint("TOPLEFT", a, "TOPRIGHT", -1, 0)
                    bridge:SetPoint("BOTTOMRIGHT", b, "BOTTOMLEFT", 1, 0)
                    t.snapBand:Span(bridge, bridge)
                end
            end
        end
        return w
    end
    t.Lay()
    return t
end

-- The highlight on the field the game's word points to (Pyroblast under PYRO 1.5s), drawn inside the
-- game's gate so that it comes and goes with the word; its kind picked anew out of a fight only (SyncGateGlows).
local function GateGlow(t, owner, b, field)
    local K = S.Kit()
    local host = CreateFrame("Frame", nil, owner, "DisableUntrustedLayoutScriptsTemplate")
    host:SetAllPoints(field)
    host:SetFrameLevel(field:GetFrameLevel() + 3)
    local _, pick = K.Glow(host, b and b.AddAuraShownAnimation and b or nil, C.ICON, C.H)
    local kind, color = S.GlowKind(), S.GlowColor()
    pick(kind, color)
    t.gateGlows = t.gateGlows or {}
    t.gateGlows[#t.gateGlows + 1] = pick
    t.gateGlowKind, t.gateGlowColor, t.gateGlowKey = kind, color, kind .. color
    return host
end

local function SyncGateGlows(t)
    if not (t and t.gateGlows) or S.Locked() then return end
    local kind, color = S.GlowKind(), S.GlowColor()
    if t.gateGlowKind == kind and t.gateGlowColor == color then return end   -- no string per tick
    for _, pick in ipairs(t.gateGlows) do pcall(pick, kind, color) end
    t.gateGlowKind, t.gateGlowColor, t.gateGlowKey = kind, color, kind .. color
end

-- Laid anew only where the highlight's kind or side-dock mode changed, and out of a fight.
local function Relay(t)
    if t.Lay and (t.layKind ~= S.GlowKind() or (t.snap and t.dockMode ~= S.SideDockMode(t.snapAnchor))) and not S.Locked() then
        local w = t.Lay()
        if t.anchor then t.anchor.w = w end
    end
    if t.gateGlows then SyncGateGlows(t) end
end

local function SetPlaque(t, word, palette)
    local K = S.Kit()
    local kind = palette or "wait"
    if t.kind ~= kind then
        for k, p in pairs(t.plates) do p.plate:SetShown(k == kind) end
        t.kind = kind
        t.word = nil
    end
    if t.word ~= word then
        local p = t.plates[kind]
        p.text.hpFull = nil
        p.text:SetText(word)
        if K and K.FitPlaque then K.FitPlaque(p.text) end
        t.word = word
    end
end

-- ---------------------------------------------------------------------------------------------
-- Native overlays: Mana step curve (CONSERVE), Missile Barrage, Heating Up (2 & 3 stacks), FoF.
-- ---------------------------------------------------------------------------------------------
local manaLowCurve, manaHighCurve, manaCurveFor
local function ManaCurves(share)
    if manaLowCurve and manaHighCurve and manaCurveFor == share then return manaLowCurve, manaHighCurve end
    local util = _G.C_CurveUtil
    local types = Enum and Enum.LuaCurveType
    if not (util and type(util.CreateCurve) == "function" and types and types.Step) then return nil, nil, "no curve" end
    local ok1, low = pcall(util.CreateCurve)
    local ok2, high = pcall(util.CreateCurve)
    if not (ok1 and low and ok2 and high) then return nil, nil, "curve refused" end
    local okSet = pcall(low.SetType, low, types.Step)
        and pcall(low.AddPoint, low, 0, 1) and pcall(low.AddPoint, low, share, 0)
        and pcall(high.SetType, high, types.Step)
        and pcall(high.AddPoint, high, 0, 0) and pcall(high.AddPoint, high, share, 1)
    if not okSet then return nil, nil, "curve refused" end
    manaLowCurve, manaHighCurve, manaCurveFor = low, high, share
    return low, high
end

-- wrapped: the container sits in a wrapper of the addon's own, whose alpha a fight may set (FoF only while Ice Lance
-- is ready) without touching the aura button.
local function AttachPresenceOverlay(t, groupKey, spellIDs, wordText, plaqueKind, level, whyField, wrapped)
    if t[groupKey .. "Built"] or t[groupKey .. "Failed"] then return end
    if S.Locked() then t[groupKey .. "Pending"] = true; return end
    t[groupKey .. "Pending"] = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t[groupKey .. "Failed"] = true; st[whyField] = whyA; return end
    local K = S.Kit()
    local ids = {}
    for _, id in ipairs(spellIDs) do ids[id] = true end
    local ok, err = pcall(function()
        local host = t.parent
        if wrapped then
            local wrap = CreateFrame("Frame", nil, t.parent)
            wrap:SetAllPoints(t.parent)
            wrap:SetFrameLevel(t.parent:GetFrameLevel() + level - 1)
            wrap:Show()
            wrap:SetAlpha(0)
            t[groupKey .. "Wrap"] = wrap
            host = wrap
        end
        local box = CreateFrame("AuraContainer", nil, host, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        S.PlacePlaque(box, t.parent, t.marks)
        box:SetSize(C.PLATE_W, K.BADGE_H)
        box:SetFrameLevel(t.parent:GetFrameLevel() + level)
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraGroup(groupKey, "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = C.PLATE_W, elementHeight = K.BADGE_H, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(C.PLATE_W, K.BADGE_H)
                b:EnableMouse(false)
                K.PlaqueFill(b, K.PLAQUES[plaqueKind])
                local word = K.PlaqueText(b, wordText, K.PLAQUES[plaqueKind], K.BADGE_SIZE)
                word:SetPoint("CENTER", 0, K.TEXT_DROP)
                if K.FitPlaque then K.FitPlaque(word) end
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        t[groupKey .. "Box"] = box
    end)
    if not ok then
        t[groupKey .. "Failed"] = true
        S.RetryField(t, groupKey, function() AttachPresenceOverlay(t, groupKey, spellIDs, wordText, plaqueKind, level, whyField, wrapped) end)
        st[whyField] = tostring(err):sub(1, 28)
        return
    end
    t[groupKey .. "Built"] = true
    st[whyField] = "built"
end

-- Heating Up (400625, max 3 stacks): stack count on left icon + native ready gates via SetApplicationBar options
-- (Twist.lua / Prot.lua pattern): >= 2 stacks + Fire Blast ready -> FIRE BLAST (green); >= 3 stacks -> PYRO 1.5s (gold).
local function AttachHeatingUp(t)
    if t.huBuilt or t.huFailed then return end
    if S.Locked() then t.huPending = true; return end
    t.huPending = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t.huFailed, st.huWhy = true, whyA; return end
    local K = S.Kit()
    local ids = {}
    for _, id in ipairs(S.RANKS.heatingUpBuff) do ids[id] = true end
    local ok, err = pcall(function()
        local box = CreateFrame("AuraContainer", nil, t.left, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetAllPoints(t.left)
        box:SetFrameLevel(t.left:GetFrameLevel() + 5)
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraGroup("HeatingUp", "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = C.ICON, elementHeight = C.H, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(C.ICON, C.H)
                b:EnableMouse(false)
                -- The game's stacks in the corner chip from 2 on (the game hides its figure at 1). The chip
                -- holds the button's own bar; the 3-stack gate below is a second button's (Heating Up 3).
                if b.SetApplicationCount then
                    local chip = S.NativeCount(b, t.left, { min = 2, max = 3 })
                    t.huChip = chip or t.huChip
                end
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        t.huBox = box

        -- The 3-stack gate on a container of its own (one bar per button: the chip above holds the stacks' one).
        local box3 = CreateFrame("AuraContainer", nil, t.parent, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box3:SetSize(1, 1)
        box3:SetPoint("TOPLEFT", t.parent, "TOPLEFT", 0, 0)
        if box3:SetUnit("player") == false then error("unit3 refused") end
        local added3 = box3:AddAuraGroup("HeatingUp3", "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                if b.SetApplicationBar then
                    -- Native 3-stack gate: gold TWIST plaque for the positive 1.5 s Pyroblast proc.
                    local gate3 = CreateFrame("StatusBar", nil, b)
                    S.PlacePlaque(gate3, t.parent)
                    gate3:SetSize(C.PLATE_W, K.BADGE_H)
                    gate3:SetFrameLevel(t.parent:GetFrameLevel() + 12)
                    local f3 = CreateFrame("Frame", nil, gate3, "DisableUntrustedLayoutScriptsTemplate")
                    f3:SetAllPoints(gate3)
                    K.PlaqueFill(f3, K.PLAQUES.twist)
                    local w3 = K.PlaqueText(f3, "PYRO 1.5s", K.PLAQUES.twist, K.BADGE_SIZE)
                    w3:SetPoint("CENTER", 0, K.TEXT_DROP)
                    if K.FitPlaque then K.FitPlaque(w3) end
                    -- PYRO 1.5s points to Pyroblast: its field lights with the word.
                    GateGlow(t, f3, b, t.right)
                    b:SetApplicationBar(gate3, { minApplications = 3, maxApplications = 3 })
                end
            end,
        })
        if added3 == false then error("group3 refused") end
        box3:Show()
        t.hu3Box = box3

        -- Second AuraContainer strictly for the 2-stack FB->PYRO gate (green SWING plaque), hosted inside our own
        -- wrapper frame so combat only toggles alpha on hu2Wrap without touching the aura button.
        local wrap2 = CreateFrame("Frame", nil, t.parent)
        S.PlacePlaque(wrap2, t.parent)
        wrap2:SetSize(C.PLATE_W, K.BADGE_H)
        wrap2:SetFrameLevel(t.parent:GetFrameLevel() + 10)
        wrap2:Show()
        wrap2:SetAlpha(0)
        t.hu2Wrap = wrap2
        local box2 = CreateFrame("AuraContainer", nil, wrap2, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box2:SetSize(1, 1)
        box2:SetPoint("TOPLEFT", wrap2, "TOPLEFT", 0, 0)
        if box2:SetUnit("player") == false then error("unit2 refused") end
        local added2 = box2:AddAuraGroup("HeatingUp2", "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                if b.SetApplicationBar then
                    local gate2 = CreateFrame("StatusBar", nil, b)
                    gate2:SetAllPoints(wrap2)
                    gate2:SetFrameLevel(wrap2:GetFrameLevel() + 1)
                    local f2 = CreateFrame("Frame", nil, gate2, "DisableUntrustedLayoutScriptsTemplate")
                    f2:SetAllPoints(gate2)
                    K.PlaqueFill(f2, K.PLAQUES.swing)
                    local w2 = K.PlaqueText(f2, "FIRE BLAST", K.PLAQUES.swing, K.BADGE_SIZE)
                    w2:SetPoint("CENTER", 0, K.TEXT_DROP)
                    if K.FitPlaque then K.FitPlaque(w2) end
                    b:SetApplicationBar(gate2, { minApplications = 2, maxApplications = 3 })
                end
            end,
        })
        if added2 == false then error("group2 refused") end
        box2:Show()
        t.hu2Box = box2
    end)
    if not ok then
        t.huFailed, st.huWhy = true, tostring(err):sub(1, 28)
        S.RetryField(t, "hu", function() AttachHeatingUp(t) end)
        return
    end
    t.huBuilt, st.huWhy = true, "built"
end

-- Native inverted missing-buff gate for Ice Barrier (11426..13033, same proven sliding-clip pattern as MARK / NO FLAME):
-- shows BARRIER immediately whenever the shield is absent (even if broken early by damage) and Ice Barrier is castable.
local function AttachMissingBarrier(t)
    if t.barrierBuilt or t.barrierFailed then return end
    if S.Locked() then t.barrierPending = true; return end
    t.barrierPending = false
    local util = _G.AnchorUtil
    local axis = util and util.FlowLayoutAxis and util.FlowLayoutAxis.Horizontal
    local flow = util and util.FlowDirection
    if not (axis and flow and flow.Right and flow.Down) then
        t.barrierFailed, st.barrierWhy = true, "no flow layout"
        return
    end
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t.barrierFailed, st.barrierWhy = true, whyA; return end
    local K = S.Kit()
    local function MakeMissingWin(groupKey, rankKey, word)
        local ids = {}
        for _, id in ipairs(S.RANKS[rankKey]) do ids[id] = true end
        local win = CreateFrame("Frame", nil, t.parent)
        S.PlacePlaque(win, t.parent)
        win:SetSize(C.PLATE_W, K.BADGE_H)
        -- Strictly above the 2-stack FROST cover (parent+13/face+14) so BARRIER is never masked when the buff drops
        -- while 2 FoF stacks are up (win clips to empty/transparent whenever the watched buff is active).
        win:SetFrameLevel(t.parent:GetFrameLevel() + 16)
        win:SetClipsChildren(true)
        win:Show()
        win:SetAlpha(0)
        local c = CreateFrame("AuraContainer", nil, win, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        if c:SetUnit("player") == false then error("unit refused") end
        c:SetFlowLayoutAxis(axis)
        c:SetFlowLayoutAnchorPoint("TOPLEFT")
        c:SetFlowLayoutGrowthDirection(flow.Right, flow.Down)
        c:SetSize(1, K.BADGE_H)
        c:SetPoint("TOPRIGHT", win, "TOPLEFT", 1, 0)
        local added = c:AddAuraGroup(groupKey, "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = C.PLATE_W + 1, elementHeight = K.BADGE_H, elementSpacing = -1 },
            initializeFrame = function(b)
                b:SetSize(C.PLATE_W + 1, K.BADGE_H)
                b:SetAlpha(0)
                b:EnableMouse(false)
            end,
        })
        if added == false then error("group refused") end
        c:Show()
        local tag = CreateFrame("Frame", nil, win, "DisableUntrustedLayoutScriptsTemplate")
        tag:SetSize(C.PLATE_W, K.BADGE_H)
        K.PlaqueFill(tag, K.PLAQUES.twist)
        local label = K.PlaqueText(tag, word, K.PLAQUES.twist, K.BADGE_SIZE)
        label:SetPoint("CENTER", 0, K.TEXT_DROP)
        if K.FitPlaque then K.FitPlaque(label) end
        S.DecoratePlaque(tag, label, "iceBarrier", true)
        tag.hpWord = label
        tag:SetPoint("TOP", c, "TOPLEFT", C.PLATE_W / 2, 0)
        return win, c, tag
    end
    local ok, err = pcall(function()
        t.barrierWrap, t.barrierContainer, t.barrierTag = MakeMissingWin("IceBarrierMissing", "iceBarrier", "BARRIER")
        t.frigidWrap, t.frigidContainer, t.frigidTag = MakeMissingWin("FrigidPowerMissing", "frigidPowerBuff", "BARRIER")
    end)
    if not ok then
        t.barrierFailed, st.barrierWhy = true, tostring(err):sub(1, 28)
        S.RetryField(t, "barrier", function() AttachMissingBarrier(t) end)
        return
    end
    t.barrierBuilt, st.barrierWhy = true, "built"
end

local function FofCountFormatter()
    local su = _G.C_StringUtil
    if not (su and type(su.CreateNumericRuleFormatter) == "function") then return nil end
    local ok, fmt = pcall(su.CreateNumericRuleFormatter)
    if not ok or not fmt then return nil end
    if not pcall(fmt.SetBreakpoints, fmt, { { threshold = 0, format = "" }, { threshold = 1, format = "%d" } }) then
        return nil
    end
    return fmt
end

-- Fingers of Frost (400669, up to 2 charges): native stack count (2 -> 1 via numeric formatter so "1" never vanishes)
-- on the Ice Lance icon + two mode wrappers inside FingersOfFrostWrap (whose alpha follows Ice Lance's 8 s cooldown):
--   * "shatter" (default): native SetApplicationBar(min=1) draws SHATTER at level +1 while a sibling native
--     SetApplicationBar(min=2) cover plaque at level +3 opaquely masks it with FROST at 2 stacks (Blizzard's
--     SetApplicationBar shows whenever applications >= minApplications, so the 2-stack cover guarantees SHATTER appears
--     only on the final 1-stack for Frostbolt + Ice Lance double-shattering).
--   * "any": presence overlay flashes LANCE x4 on 1-2 stacks.
local function AttachFingersOfFrost(t)
    if t.FingersOfFrostBuilt or t.FingersOfFrostFailed then return end
    if S.Locked() then t.FingersOfFrostPending = true; return end
    t.FingersOfFrostPending = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t.FingersOfFrostFailed, st.fofWhy = true, whyA; return end
    local K = S.Kit()
    local ids = {}
    for _, id in ipairs(S.RANKS.fingersOfFrostBuff) do ids[id] = true end
    local countFmt = FofCountFormatter()
    local ok, err = pcall(function()
        -- Native stack counter (2 -> 1) on t.left, visible even while Ice Lance cools.
        local stackBox = CreateFrame("AuraContainer", nil, t.left, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        stackBox:SetAllPoints(t.left)
        stackBox:SetFrameLevel(t.left:GetFrameLevel() + 5)
        if stackBox:SetUnit("player") == false then error("unit refused") end
        local addedStack = stackBox:AddAuraGroup("FingersOfFrostStacks", "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = C.ICON, elementHeight = C.H, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(C.ICON, C.H)
                b:EnableMouse(false)
                -- The game's stacks in the corner chip, here from 1 on: the formatter keeps the last
                -- stack's "1" (the SHATTER stack), which the game would hide.
                if b.SetApplicationCount then
                    local chip = S.NativeCount(b, t.left, { min = 1, max = 2, formatter = countFmt })
                    t.fofChip = chip or t.fofChip
                end
            end,
        })
        if addedStack == false then error("group refused") end
        stackBox:Show()

        -- Outer wrapper gated by Ice Lance 8 s readiness (alpha 1 when ready, 0 on CD).
        local wrap = CreateFrame("Frame", nil, t.parent)
        S.PlacePlaque(wrap, t.parent)
        wrap:SetSize(C.PLATE_W, K.BADGE_H)
        wrap:SetFrameLevel(t.parent:GetFrameLevel() + 10)
        wrap:Show()
        wrap:SetAlpha(0)

        -- 1-stack Double-Shatter gate: SHATTER at >= 1 stack (level +1), covered opaquely by FROST at >= 2 stacks (level +3).
        local shatterWrap = CreateFrame("Frame", nil, wrap)
        shatterWrap:SetAllPoints(wrap)
        shatterWrap:Show()
        shatterWrap:SetAlpha(0)
        local shatterGate, coverGate
        local shatterBox = CreateFrame("AuraContainer", nil, shatterWrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        shatterBox:SetSize(1, 1)
        shatterBox:SetPoint("TOPLEFT", shatterWrap, "TOPLEFT", 0, 0)
        if shatterBox:SetUnit("player") == false then error("shatter unit refused") end
        local addedShatter = shatterBox:AddAuraGroup("FingersOfFrostShatter", "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                if b.SetApplicationBar then
                    local gate = CreateFrame("StatusBar", nil, b)
                    gate:SetAllPoints(wrap)
                    gate:SetFrameLevel(wrap:GetFrameLevel() + 1)
                    local face = CreateFrame("Frame", nil, gate, "DisableUntrustedLayoutScriptsTemplate")
                    face:SetAllPoints(gate)
                    K.PlaqueFill(face, K.PLAQUES.twist)
                    local word = K.PlaqueText(face, "SHATTER", K.PLAQUES.twist, K.BADGE_SIZE)
                    word:SetPoint("CENTER", 0, K.TEXT_DROP)
                    if K.FitPlaque then K.FitPlaque(word) end
                    b:SetApplicationBar(gate, { minApplications = 1, maxApplications = 1 })
                    shatterGate = gate
                end
            end,
        })
        if addedShatter == false then error("shatter group refused") end
        shatterBox:Show()

        local coverBox = CreateFrame("AuraContainer", nil, shatterWrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        coverBox:SetSize(1, 1)
        coverBox:SetPoint("TOPLEFT", shatterWrap, "TOPLEFT", 0, 0)
        if coverBox:SetUnit("player") == false then error("cover unit refused") end
        local addedCover = coverBox:AddAuraGroup("FingersOfFrostCover", "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                if b.SetApplicationBar then
                    local gate = CreateFrame("StatusBar", nil, b)
                    gate:SetAllPoints(wrap)
                    gate:SetFrameLevel(wrap:GetFrameLevel() + 3)
                    local face = CreateFrame("Frame", nil, gate, "DisableUntrustedLayoutScriptsTemplate")
                    face:SetAllPoints(gate)
                    K.PlaqueFill(face, K.PLAQUES.wait)
                    local word = K.PlaqueText(face, "FROST", K.PLAQUES.wait, K.BADGE_SIZE)
                    word:SetPoint("CENTER", 0, K.TEXT_DROP)
                    if K.FitPlaque then K.FitPlaque(word) end
                    b:SetApplicationBar(gate, { minApplications = 2, maxApplications = 2 })
                    coverGate = gate
                end
            end,
        })
        if addedCover == false then error("cover group refused") end
        coverBox:Show()

        -- Any-stack (1-2 stacks) presence overlay -> LANCE x4.
        local anyWrap = CreateFrame("Frame", nil, wrap)
        anyWrap:SetAllPoints(wrap)
        anyWrap:Show()
        anyWrap:SetAlpha(0)
        local anyBox = CreateFrame("AuraContainer", nil, anyWrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        anyBox:SetSize(1, 1)
        anyBox:SetPoint("TOPLEFT", anyWrap, "TOPLEFT", 0, 0)
        if anyBox:SetUnit("player") == false then error("any unit refused") end
        local addedAny = anyBox:AddAuraGroup("FingersOfFrostAny", "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                local face = CreateFrame("Frame", nil, b, "DisableUntrustedLayoutScriptsTemplate")
                face:SetAllPoints(wrap)
                face:SetFrameLevel(wrap:GetFrameLevel() + 1)
                K.PlaqueFill(face, K.PLAQUES.twist)
                local word = K.PlaqueText(face, "LANCE x4", K.PLAQUES.twist, K.BADGE_SIZE)
                word:SetPoint("CENTER", 0, K.TEXT_DROP)
                if K.FitPlaque then K.FitPlaque(word) end
            end,
        })
        if addedAny == false then error("any group refused") end
        anyBox:Show()

        t.FingersOfFrostBox = stackBox
        t.FingersOfFrostWrap = wrap
        t.fofShatterWrap, t.fofShatterBox, t.fofCoverBox = shatterWrap, shatterBox, coverBox
        t.fofShatterGate, t.fofCoverGate = shatterGate, coverGate
        t.fofAnyWrap, t.fofAnyBox = anyWrap, anyBox
    end)
    if not ok then
        t.FingersOfFrostFailed, st.fofWhy = true, tostring(err):sub(1, 28)
        S.RetryField(t, "FingersOfFrost", function() AttachFingersOfFrost(t) end)
        return
    end
    t.FingersOfFrostBuilt, st.fofWhy = true, "built"
end

-- Winter's Chill (12579, own debuff on the target, max 5): a native gate at exactly 5 stacks -> CONE, inside a wrapper
-- whose alpha follows Cone of Cold's readiness (the Heating Up 2-stack pattern). Nothing is read: the game draws it.
local function AttachWintersChill(t)
    if t.coneBuilt or t.coneFailed then return end
    if not S.Has("wintersChill") then return end
    if S.Locked() then t.conePending = true; return end
    t.conePending = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t.coneFailed, st.coneWhy = true, whyA; return end
    local K = S.Kit()
    local ids = {}
    for _, id in ipairs(S.RANKS.wintersChillDebuff) do ids[id] = true end
    local ok, err = pcall(function()
        local wrap = CreateFrame("Frame", nil, t.parent)
        S.PlacePlaque(wrap, t.parent)
        wrap:SetSize(C.PLATE_W, K.BADGE_H)
        -- Strictly above BARRIER (parent+16/tag+17) and the 2-stack FROST cover (parent+13/face+14) so CONE always wins.
        wrap:SetFrameLevel(t.parent:GetFrameLevel() + 19)
        wrap:Show()
        wrap:SetAlpha(0)
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetSize(1, 1)
        box:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
        if box:SetUnit("target") == false then error("unit refused") end
        local added = box:AddAuraGroup("WintersChill", "HARMFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                if b.SetApplicationBar then
                    local gate = CreateFrame("StatusBar", nil, b)
                    gate:SetAllPoints(wrap)
                    gate:SetFrameLevel(wrap:GetFrameLevel() + 1)
                    local face = CreateFrame("Frame", nil, gate, "DisableUntrustedLayoutScriptsTemplate")
                    face:SetAllPoints(gate)
                    K.PlaqueFill(face, K.PLAQUES.twist)
                    local word = K.PlaqueText(face, "CONE", K.PLAQUES.twist, K.BADGE_SIZE)
                    word:SetPoint("CENTER", 0, K.TEXT_DROP)
                    if K.FitPlaque then K.FitPlaque(word) end
                    b:SetApplicationBar(gate, { minApplications = 5, maxApplications = 5 })
                end
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        t.coneWrap, t.coneBox = wrap, box
    end)
    if not ok then
        t.coneFailed, st.coneWhy = true, tostring(err):sub(1, 28)
        S.RetryField(t, "cone", function() AttachWintersChill(t) end)
        return
    end
    t.coneBuilt, st.coneWhy = true, "built"
end

-- Fire Vulnerability (22959, Improved Scorch):
--   * missing on the enemy target -> independent movable NO SCORCH chip (Specs.lua S.ChipAnchor);
--   * active on the enemy target -> compact 32x32 native HARMFUL|PLAYER side timer (S.TimedStackFace +
--     S.BindTimedStack + warning ColorCurve) showing remaining seconds and 1-5 stacks.
-- Both depend on Improved Scorch + knowing Scorch (not Heating Up), so Deep Fire, Frostfire (0/29/22),
-- Arcane-Fire (31/20/0) and leveling Fire mages all get them automatically.
local function ScorchKnown()
    return S.Active(m) and S.Has("improvedScorch") and S.Knows("scorch") ~= false
end
local function ScorchOn()
    return ns.ClassDisplaysEnabled() and Db().mageScorch ~= false and ScorchKnown()
end
local function ScorchTimerConfigured() return Db().mageScorchTimer ~= false and ScorchKnown() end
local function ScorchTimerOn() return ns.ClassDisplaysOn() and ScorchTimerConfigured() end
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
                local miss = (UI and UI.SIGNAL and UI.SIGNAL.miss and UI.SIGNAL.miss.text) or { 1.000, 0.620, 0.655 }
                local amber = (UI and UI.SIGNAL and UI.SIGNAL.amber and UI.SIGNAL.amber.text) or { 1.000, 0.825, 0.400 }
                local white = (UI and UI.COLOR and UI.COLOR.white) or { 1, 1, 1 }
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
        wrap:SetSize(C.H, C.H)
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
                local obj = S.TimedStackFace(b, { size = C.H, fillParent = true, icon = C.SCORCH_ICON })
                if obj and obj.icon and not obj.icon:GetTexture() then obj.icon:SetTexture(135827) end
                S.BindTimedStack(b, obj, { min = 1, max = 5 })
                scorchTimer.warnTier = ApplyScorchWarnColor(b, obj and obj.secs)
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
-- Anchors & tiles: Arcane, Fire, Frost (staggered default Y positions so hybrid pairs including
-- Frostfire 0/28/22 never overlap even with NO SCORCH below Fire and every highlight's S.GlowRoom).
-- ---------------------------------------------------------------------------------------------
local arcaneAnchor = S.Anchor("mageArcane", L.MAGE_ARCANE_TILE, 0, -190, C.W, C.H)
local fireAnchor = S.Anchor("mageFire", L.MAGE_FIRE_TILE, 0, -252, C.W, C.H)
local frostAnchor = S.Anchor("mageFrost", L.MAGE_FROST_TILE, 0, -324, C.W, C.H)
local snapAnchor = S.SideAnchor("mageSnapDock", L.ANCHOR_SIDE_SNAP or "Cold Snap", 120, -324, C.H, C.H, m, FrostOn)
local scorchTimerAnchor = S.SideAnchor("mageScorchDock", L.MAGE_SCORCH_TIMER_ANCHOR or "Scorch timer", 120, -190, C.H, C.H, m, ScorchTimerOn)
M.snapAnchor = snapAnchor
M.scorchTimerAnchor = scorchTimerAnchor
arcaneAnchor.module, arcaneAnchor.enabled = m, ArcaneOn
fireAnchor.module, fireAnchor.enabled = m, FireOn
fireAnchor.bottomExtra = function() return S.ChipBottomExtra(fireAnchor, "MAGE") end
frostAnchor.module, frostAnchor.enabled = m, FrostOn
M.anchors = { arcane = arcaneAnchor, fire = fireAnchor, frost = frostAnchor }

local tiles = {}
local unlocked = {}

local function SnapSide()
    if S.Has("coldSnap") and Db().mageColdSnap ~= false then return S.SideDockMode(snapAnchor) end
end

-- Resolve the side without creating frames. Gear procs need the same geometry
-- before the first target or Cone of Cold, while both cues may still be hidden.
local function ScorchDock()
    local side = S.SideDockMode(scorchTimerAnchor)
    if FireOn() then return fireAnchor, "fire", side end
    if ArcaneOn() then return arcaneAnchor, "arcane", side end
    if FrostOn() then
        local snap = SnapSide()
        if side ~= "free" and snap and snap ~= "free" then side = snap == "left" and "right" or "left" end
        return frostAnchor, "frost", side
    end
    return scorchTimerAnchor, "free", "free"
end

local function GearReach(a)
    local gap = S.GlowRoom(C.ICON, C.H)
    local right = math.max(C.W / 2, C.ICON + C.PLATE_W / 2 + gap) + gap
    local snap = a == frostAnchor and SnapSide()
    if snap == "right" or snap == "balanced" then return right + C.H + 2 * S.GlowRoom(C.H, C.H) end
    if ScorchTimerOn() then
        local host, _, side = ScorchDock()
        if host == a and (side == "right" or side == "balanced") then return right + C.H end
    end
    return right
end
arcaneAnchor.gearReach, fireAnchor.gearReach, frostAnchor.gearReach = GearReach, GearReach, GearReach

local function ScorchTimerHost()
    local a, kind, side = ScorchDock()
    return (tiles[kind] and tiles[kind].frame) or S.AnchorFrame(a), kind, S.GlowRoom(C.ICON, C.H), side
end

scorchTimerAnchor.noHost = function()
    return ScorchDock() == scorchTimerAnchor
end

local function PlaceScorchTimerFrame(frame, forUnlock)
    if not frame or S.Locked() then return "none" end
    local sc = (ns.TwistScale and ns.TwistScale()) or 1
    if frame.SetScale then frame:SetScale(sc) end
    local host, kind, gap, side = ScorchTimerHost()
    frame:ClearAllPoints()
    if side == "free" or kind == "free" or not host then
        local sf = S.AnchorFrame(scorchTimerAnchor)
        frame:SetPoint("CENTER", sf, "CENTER", 0, 0)
        return "free"
    end
    local room = forUnlock and type(rawget(host, "hpRoom")) == "table" and rawget(host, "hpRoom") or nil
    if side == "left" then
        local roomL = (room and room[1]) or 0
        local leftOff = roomL > 0 and math.max(gap, roomL + 6) or gap
        frame:SetPoint("RIGHT", host, "LEFT", -leftOff, 0)
        return kind
    end
    local roomR = (room and room[2]) or 0
    local rightOff = roomR > 0 and math.max(gap, roomR + 6) or gap
    frame:SetPoint("LEFT", host, "RIGHT", rightOff, 0)
    return kind
end

local function PlaceScorchTimer()
    if S.Locked() or not ns.ClassDisplaysOn() then return end
    scorchTimer.dockMode = S.SideDockMode and S.SideDockMode(scorchTimerAnchor) or "balanced"
    scorchTimer.glowKind = S.GlowKind()
    if scorchTimer.wrap then
        scorchTimer.hostKind = PlaceScorchTimerFrame(scorchTimer.wrap, false)
    end
    local u = scorchTimer.unlock
    if u and u:IsShown() then
        local uKind = PlaceScorchTimerFrame(u, true)
        if u.chromeFrame then
            local docked = uKind ~= "free" and ns.unlocked == true
            u.chromeFrame:SetShown(docked)
            u.chromeFrame:EnableMouse(docked)
        end
    end
end
M.PlaceScorchTimer = PlaceScorchTimer

local function BuildScorchTimerSample(parent, withChrome)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(C.H, C.H)
    if S.TimedStackFace then
        f.face = S.TimedStackFace(f, {
            size = C.H, fillParent = true, icon = C.SCORCH_ICON, secs = "24", stacks = 5, barShare = 0.8,
        })
        if f.face and f.face.icon and not f.face.icon:GetTexture() then
            f.face.icon:SetTexture(135827)
        end
    end
    if withChrome and ns.UI and ns.UI.MoverChrome then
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
        if u then
            local host = ScorchTimerHost()
            local strata = (host and host.GetFrameStrata and host:GetFrameStrata()) or "DIALOG"
            if strata ~= "TOOLTIP" then strata = "DIALOG" end
            if u.SetFrameStrata then u:SetFrameStrata(strata) end
            local kind = PlaceScorchTimerFrame(u, true)
            if u.chromeFrame then
                local docked = kind ~= "free" and ns.unlocked == true
                u.chromeFrame:SetShown(docked)
                u.chromeFrame:EnableMouse(docked)
            end
            u:Show()
            if ns.unlocked == true and ns.UI and ns.UI.LayMoverTabs then pcall(ns.UI.LayMoverTabs) end
        end
    elseif scorchTimer.unlock then
        if scorchTimer.unlock.chromeFrame then scorchTimer.unlock.chromeFrame:Hide() end
        scorchTimer.unlock:Hide()
    end
end

function M.SetUnlocked(on)
    local active = on == true and S.Active(m) and not S.inCombat
    SyncUnlockScorchTimer(active)
end

local function BuildArcane(parent, isSample)
    local t = BaseTile(parent, C.AB_MAX)
    if not t then return nil end
    t.isSample = isSample
    S.SetIcon(t.left, "arcaneBlast")
    S.SetIcon(t.right, "arcaneWrath")
    if not isSample then
        -- Native CONSERVE overlay driven by UnitPowerPercent(Mana, stepCurve) in Auto mode.
        local K = S.Kit()
        -- The wrapper hides CONSERVE while WRATH is due; the overlay's own alpha is the game's mana curve.
        local hold = CreateFrame("Frame", nil, parent)
        hold:SetAllPoints(parent)
        hold:SetFrameLevel(parent:GetFrameLevel() + 7)
        t.conserveWrap = hold
        local overlay = CreateFrame("Frame", nil, hold)
        S.PlacePlaque(overlay, parent, true)
        overlay:SetSize(C.PLATE_W, K.BADGE_H)
        overlay:SetFrameLevel(parent:GetFrameLevel() + 8)
        K.PlaqueFill(overlay, K.PLAQUES.wait)
        local word = K.PlaqueText(overlay, "CONSERVE", K.PLAQUES.wait, K.BADGE_SIZE)
        word:SetPoint("CENTER", 0, K.TEXT_DROP)
        if K.FitPlaque then K.FitPlaque(word) end
        overlay:SetAlpha(0)
        t.conserve = overlay
        AttachPresenceOverlay(t, "MissileBarrage", S.RANKS.missileBarrageBuff, "MISSILES", "swing", 11, "mbWhy")
    end
    return t
end

-- Frostfire (0/28/23, ffb.apl.json step 5): holds Fire Blast whenever 2 Fingers of Frost stacks are banked so
-- you don't spend a Shatter window on Fire Blast; sits at level +11 over FIRE BLAST (+10), under PYRO 1.5s (+12).
local function AttachFfbHold(t)
    if t.ffbHoldBuilt or t.ffbHoldFailed then return end
    if not S.Has("fingersOfFrost") then return end
    if S.Locked() then t.ffbHoldPending = true; return end
    t.ffbHoldPending = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t.ffbHoldFailed, st.ffbHoldWhy = true, whyA; return end
    local K = S.Kit()
    local ids = {}
    for _, id in ipairs(S.RANKS.fingersOfFrostBuff) do ids[id] = true end
    local ok, err = pcall(function()
        local wrap = CreateFrame("Frame", nil, t.parent)
        S.PlacePlaque(wrap, t.parent)
        wrap:SetSize(C.PLATE_W, K.BADGE_H)
        wrap:SetFrameLevel(t.parent:GetFrameLevel() + 11)
        wrap:Show()
        wrap:SetAlpha(0)
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetSize(1, 1)
        box:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraGroup("FfbHoldFb", "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                if b.SetApplicationBar then
                    local gate = CreateFrame("StatusBar", nil, b)
                    gate:SetAllPoints(wrap)
                    gate:SetFrameLevel(wrap:GetFrameLevel() + 1)
                    local face = CreateFrame("Frame", nil, gate, "DisableUntrustedLayoutScriptsTemplate")
                    face:SetAllPoints(gate)
                    K.PlaqueFill(face, K.PLAQUES.wait)
                    -- Which spell is held, without doubt (FB read as Fireball or Frostbolt): Fire Blast, the
                    -- left field, whose word on this tile is FIRE BLAST ("HOLD FIRE BLAST" fits no plaque of 88).
                    local word = K.PlaqueText(face, "HOLD BLAST", K.PLAQUES.wait, K.BADGE_SIZE)
                    word:SetPoint("CENTER", 0, K.TEXT_DROP)
                    if K.FitPlaque then K.FitPlaque(word) end
                    b:SetApplicationBar(gate, { minApplications = 2, maxApplications = 2 })
                end
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        t.ffbHoldWrap, t.ffbHoldBox = wrap, box
    end)
    if not ok then
        t.ffbHoldFailed, st.ffbHoldWhy = true, tostring(err):sub(1, 28)
        S.RetryField(t, "ffbHold", function() AttachFfbHold(t) end)
        return
    end
    t.ffbHoldBuilt, st.ffbHoldWhy = true, "built"
end

local function BuildFire(parent, isSample)
    local t = BaseTile(parent, 0)
    if not t then return nil end
    t.isSample = isSample
    S.SetIcon(t.left, "fireBlast")
    S.SetIcon(t.right, "pyroblast")
    if not isSample then
        AttachHeatingUp(t)
        if S.Has("missileBarrage") then
            AttachPresenceOverlay(t, "FireMissiles", S.RANKS.missileBarrageBuff, "MISSILES", "swing", 11, "fireMbWhy", true)
        end
        AttachFfbHold(t)
    end
    return t
end

local function BuildFrost(parent, isSample)
    local t = BaseTile(parent, 0)
    if not t then return nil end
    t.isSample = isSample
    S.SetIcon(t.left, "iceLance")
    S.SetIcon(t.right, "iceBarrier")
    if not isSample then
        -- Dynamic Cold Snap cue beside the Frost tile (shown via alpha only while Cone of Cold cools and Cold Snap is ready).
        local K = S.Kit()
        -- No static word over it (SNAP named the field; its icon does), on the band beside the tile.
        local snap = S.Field(parent, C.H)
        local sTop, sPick = K.Glow(snap, nil, C.H, C.H)
        snap.glowTop, snap.glow = sTop, sPick
        sPick("none")
        S.SetIcon(snap, "coldSnap")
        if ns.UI and ns.UI.Band then
            local bridge = CreateFrame("Frame", nil, snap)
            bridge:SetFrameLevel(parent:GetFrameLevel())
            t.snapBridge, t.snapBand = bridge, ns.UI.Band(bridge)
        end
        snap:Show()
        snap:SetAlpha(0)
        t.snap = snap
        t.Lay()
        AttachMissingBarrier(t)
        AttachFingersOfFrost(t)
        AttachWintersChill(t)
    end
    return t
end

local function EnsureTiles()
    if not S.Active(m) or S.Locked() then return end
    if ArcaneOn() and not tiles.arcane then
        local f = S.AnchorFrame(arcaneAnchor)
        tiles.arcane = BuildArcane(f, false)
        if tiles.arcane then tiles.arcane.frame, tiles.arcane.anchor = f, arcaneAnchor; arcaneAnchor.w = tiles.arcane.width; S.Visible(f, false) end
    end
    if FireOn() and not tiles.fire then
        local f = S.AnchorFrame(fireAnchor)
        tiles.fire = BuildFire(f, false)
        if tiles.fire then tiles.fire.frame, tiles.fire.anchor = f, fireAnchor; fireAnchor.w = tiles.fire.width; S.Visible(f, false) end
    end
    if ScorchOn() then
        scorchChip.Ensure()
    end
    if ScorchTimerOn() and not (scorchTimer.built or scorchTimer.failed) then
        AttachScorchTimer()
    end
    if FrostOn() and not tiles.frost then
        local f = S.AnchorFrame(frostAnchor)
        tiles.frost = BuildFrost(f, false)
        if tiles.frost then
            tiles.frost.frame, tiles.frost.anchor, tiles.frost.snapAnchor = f, frostAnchor, snapAnchor
            tiles.frost.Lay()
            frostAnchor.w = tiles.frost.width
            S.Visible(f, false)
        end
    end
end
M.EnsureTiles = EnsureTiles
M.tiles = tiles

local function ResetArcaneGlowAlpha(t)
    if t.left and t.left.glowTop then t.left.glowTop:SetAlpha(1) end
    if t.right and t.right.glowTop then t.right.glowTop:SetAlpha(1) end
end

local HELD = { WRATH = "held:wrath", ["TOO LATE"] = "held:late", ["AB UP"] = "held:stack up" }
local function ApplyManaGate(t, d)
    if not (t and t.conserve) then return end
    -- A due Arcane Wrath and the stacks themselves are cast whatever the mana (arcaneFireFill.apl.json): no CONSERVE
    -- over them, their glow kept. Nor over TOO LATE and AB UP, which advise no Arcane Blast to save.
    local held = d.filler == false and (HELD[d.state] or "held:stacks") or nil
    st.conserveHeld = held
    if t.conserveWrap then S.Visible(t.conserveWrap, not held) end
    local db = Db()
    local share = tonumber(db.mageConserveAt) or 0.35
    if db.mageArcaneMode ~= "auto" or share <= 0 or not S.inCombat then
        if not t.manaGateOff then
            t.conserve:SetAlpha(0)
            ResetArcaneGlowAlpha(t)
            t.manaGateOff = true
        end
        st.manaWhy = db.mageArcaneMode ~= "auto" and db.mageArcaneMode or (share <= 0 and "off" or "ooc")
        return
    end
    local get = _G.UnitPowerPercent
    local lowCurve, highCurve, why = ManaCurves(share)
    if type(get) ~= "function" then why = "no UnitPowerPercent" end
    if why then
        if not t.manaGateOff then t.conserve:SetAlpha(0); ResetArcaneGlowAlpha(t); t.manaGateOff = true end
        st.manaWhy = why
        return
    end
    local power = Enum and Enum.PowerType and Enum.PowerType.Mana or 0
    local okLow, lowVal = pcall(get, "player", power, false, lowCurve)
    if not okLow then
        if not t.manaGateOff then t.conserve:SetAlpha(0); ResetArcaneGlowAlpha(t); t.manaGateOff = true end
        st.manaWhy = "power refused"
        return
    end
    local okSet = pcall(t.conserve.SetAlpha, t.conserve, lowVal)
    if not okSet then
        if not t.manaGateOff then t.conserve:SetAlpha(0); ResetArcaneGlowAlpha(t); t.manaGateOff = true end
        st.manaWhy = "alpha refused"
        return
    end
    t.manaGateOff = false
    -- Synchronize the Arcane Blast glow with the inverse curve so it fades out when CONSERVE takes over; Arcane
    -- Wrath's stays (it is cast under CONSERVE too), and so does Arcane Blast's while it builds the stacks.
    local okHigh, highVal = pcall(get, "player", power, false, highCurve)
    if held then
        if t.left and t.left.glowTop then t.left.glowTop:SetAlpha(1) end
    elseif okHigh then
        if t.left and t.left.glowTop then pcall(t.left.glowTop.SetAlpha, t.left.glowTop, highVal) end
    end
    if t.right and t.right.glowTop then t.right.glowTop:SetAlpha(1) end
    st.manaWhy = "on"
end

local function PaintArcane(t, d)
    SetPlaque(t, d.state, d.palette)
    -- The charges in guard (a resource), in miss once it is too late.
    if t.marks then t.marks:FillMarks(d.stacks, d.state == "TOO LATE" and "miss" or "guard") end
    S.Lit(t.right, d.wrathLit == true)
    Relay(t)
    local gk, gc = S.GlowKind(), S.GlowColor()
    if t.glowPrevD ~= d.glow or t.glowPrevK ~= gk or t.glowPrevC ~= gc then
        t.glowL = d.glow == "left" and gk or "none"
        t.glowR = d.glow == "right" and gk or "none"
        t.left.glow(t.glowL, gc)
        t.right.glow(t.glowR, gc)
        t.glowPrevD, t.glowPrevK, t.glowPrevC = d.glow, gk, gc
    end
    -- The window's time in the middle of Arcane Blast's field, the foot line in the plaque's signal: now under WRATH,
    -- miss once too late, guard while the charges build.
    if d.left and d.left > 0 then
        local tenths = math.floor(d.left * 10 + 1e-6)
        if t.tenths ~= tenths then S.SetTime(t.left, d.left); t.tenths = tenths end
        local tone = d.state == "TOO LATE" and "miss" or (d.state == "WRATH" and "now" or "guard")
        S.SetRun(t.left, math.min(1, math.max(0, d.left / C.AB_WINDOW)), tone)
    elseif t.tenths ~= false then
        S.SetTime(t.left, nil)
        S.SetRun(t.left, nil)
        t.tenths = false
    end
end

local function PaintFire(t, fbReady, pyroReady, abDue)
    -- Fire Blast first, then the Arcane Blast stack, then Missile Barrage (deepFire.apl.json).
    local ab = abDue == true and not fbReady
    if ab then SetPlaque(t, "ARCANE BLAST", "twist")
    else SetPlaque(t, fbReady and "FIRE BLAST" or "BUILD", fbReady and "swing" or "wait") end
    S.Lit(t.left, fbReady)
    S.Lit(t.right, pyroReady)
    if t.hu2Wrap then S.Visible(t.hu2Wrap, fbReady) end
    if t.ffbHoldWrap then S.Visible(t.ffbHoldWrap, S.inCombat and fbReady and S.Has("fingersOfFrost")) end
    if t.FireMissilesWrap then S.Visible(t.FireMissilesWrap, S.inCombat and S.Has("missileBarrage") and not ArcaneOn() and not ab) end
    Relay(t)
    -- FIRE BLAST (one word below and at two Heating Up stacks) lights Fire Blast; PYRO 1.5s lights Pyroblast
    -- from the game's gate. A Frostfire build's HOLD BLAST (the game's, two Fingers of Frost) would stand over a lit
    -- Fire Blast: there it stays dark (in doubt, silent).
    local fbLit = fbReady and not S.Has("fingersOfFrost")
    local gk, gc = S.GlowKind(), S.GlowColor()
    if t.glowPrevL ~= fbLit or t.glowPrevK ~= gk or t.glowPrevC ~= gc then
        t.glowL, t.glowR = fbLit and gk or "none", "none"
        t.left.glow(t.glowL, gc)
        t.right.glow("none", gc)
        t.glowPrevL, t.glowPrevK, t.glowPrevC = fbLit, gk, gc
    end
end

local function PaintFrost(t)
    local db = Db()
    local barrierWanted = db.mageBarrier ~= false and S.Has("iceBarrier")
    local barrierReady = barrierWanted and S.Castable("iceBarrier")
    st.frostState = barrierReady and "ARMED" or "CAST"
    -- Ice Lance shares its 8 s cooldown with Fire Blast (category 19): lit, and SHATTER / LANCE x4 open, only while ready.
    local lanceReady = S.Knows("iceLance") == true and S.Castable("iceLance")
    local fofMode = db.mageFrostFoF == "any" and "any" or "shatter"
    local coneArmed = S.inCombat and S.Has("wintersChill") and S.Knows("coneOfCold") == true and S.Castable("coneOfCold")
    -- Dynamic Cold Snap cue: only with talent learned, while Cone of Cold has at least 7 s left and Cold Snap is ready.
    -- A Cone of Cold cast before the tile heard it (a /reload) has no time to go by: silent.
    local snapWanted = db.mageColdSnap ~= false and S.Has("coldSnap")
    local cocLeft = S.CooldownLeft("coneOfCold")
    local cocCooling = cocLeft ~= nil and cocLeft >= C.SNAP_LEFT
    local snapReady = snapWanted and cocCooling and S.Castable("coldSnap")
    local snapOn = S.inCombat and snapReady
    st.lanceReady, st.coneArmed, st.snapOn = lanceReady, coneArmed, snapOn
    SetPlaque(t, "FROST", "wait")
    S.Lit(t.left, lanceReady)
    S.Lit(t.right, barrierReady)
    local barrierMode = db.mageBarrierMode == "frigid" and "frigid" or "shield"
    if t.barrierWrap then S.Visible(t.barrierWrap, S.inCombat and barrierReady and barrierMode == "shield") end
    if t.frigidWrap then S.Visible(t.frigidWrap, S.inCombat and barrierReady and barrierMode == "frigid") end
    if t.FingersOfFrostWrap then S.Visible(t.FingersOfFrostWrap, lanceReady) end
    if t.fofShatterWrap then S.Visible(t.fofShatterWrap, fofMode == "shatter") end
    if t.fofAnyWrap then S.Visible(t.fofAnyWrap, fofMode == "any") end
    if t.coneWrap then S.Visible(t.coneWrap, coneArmed) end
    if t.snap then
        S.Visible(t.snap, snapOn)
        S.Lit(t.snap, snapOn)
    end
    if not t.isSample then
        -- Why each gate is open or shut: the game's container draws the rest (Fingers of Frost, Winter's Chill at 5).
        st.lanceWhy = lanceReady and "open" or (S.Knows("iceLance") ~= true and "noSpell:iceLance")
            or (S.Ready("iceLance") and S.Usable("iceLance") == false and "lance:oom") or "lance:cd"
        st.coneArm = coneArmed and "armed" or (not S.inCombat and "ooc") or (not S.Has("wintersChill") and "noTalent:wintersChill")
            or (S.Knows("coneOfCold") ~= true and "noSpell:coneOfCold") or "cone:cd"
        st.barrierArm = (S.inCombat and barrierReady) and "armed" or (db.mageBarrier == false and "option")
            or (not S.Has("iceBarrier") and "noTalent:iceBarrier") or (not barrierReady and "barrier:cd") or "ooc"
        st.snapWhy = snapOn and "ready" or (not S.Has("coldSnap") and "noTalent")
            or (db.mageColdSnap == false and "option") or (not S.inCombat and "ooc")
            or (not cocCooling and (S.Ready("coneOfCold") == "cooling" and "coc:soon" or "coc:ready"))
            or (S.Ready("coldSnap") == "cooling" and "snap:cd")
            or (S.Usable("coldSnap") == false and "snap:oom") or "snap:cd?"
        Say("lance", st.lanceWhy)
        Say("cone", st.coneArm)
        Say("barrier", st.barrierArm)
        Say("coldSnap", st.snapWhy)
    end
    Relay(t)
    local glowKind, glowColor = S.GlowKind(), S.GlowColor()
    if t.glowPrevB ~= barrierReady or t.glowPrevS ~= snapOn or t.glowPrevK ~= glowKind or t.glowPrevC ~= glowColor then
        t.glowL, t.glowR = "none", "none"
        t.left.glow("none", glowColor)
        t.right.glow("none", glowColor)
        if t.snap then t.snap.glow(snapOn and glowKind or "none", glowColor) end
        t.glowPrevB, t.glowPrevS, t.glowPrevK, t.glowPrevC = barrierReady, snapOn, glowKind, glowColor
    end
end

local function Sweeps()
    if not ns.ClassDisplaysOn() then return end
    local a, f, r = tiles.arcane, tiles.fire, tiles.frost
    if a and a.right.cooldown then a.sweepR = S.Sweep(a.right.cooldown, "arcaneWrath") end
    if f and f.left.cooldown then f.sweepL = S.Sweep(f.left.cooldown, "fireBlast") end
    if r and r.right.cooldown then r.sweepR = S.Sweep(r.right.cooldown, "iceBarrier") end
    if r and r.left.cooldown then r.sweepL = S.Sweep(r.left.cooldown, "iceLance") end
    if r and r.snap and r.snap.cooldown then r.sweepSnap = S.Sweep(r.snap.cooldown, "coldSnap") end
end

local function UpdateScorch(preEnemy, hasPreEnemy)
    local db = Db()
    local want = ScorchOn()
    local enemy
    if want and S.inCombat and S.Knows("scorch") == true then
        enemy = hasPreEnemy and preEnemy or TargetEnemy()
    end
    local showLive, winShown = scorchChip.Apply(want, S.Knows("scorch") == true and enemy == true)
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

    -- Active Fire Vulnerability timer & 1-5 stacks (32x32 native HARMFUL|PLAYER side field).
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
    if tiles.arcane then
        local on = ArcaneOn()
        local show = on and S.inCombat
        if show then
            local d = ArcaneState(now)
            st.arcaneState, st.arcaneWhy = d.state, d.why
            Say("arcane", d.state .. " " .. tostring(d.why))
            PaintArcane(tiles.arcane, d)
            ApplyManaGate(tiles.arcane, d)
            Say("conserve", st.conserveHeld or st.manaWhy)
            S.Visible(tiles.arcane.frame, true)
        elseif unlocked.arcane and on then
            PaintArcane(tiles.arcane, { stacks = 4, left = 9.4, state = "WRATH", palette = "twist", glow = "right", wrathLit = true })
            if tiles.arcane.conserve then tiles.arcane.conserve:SetAlpha(0) end
            ResetArcaneGlowAlpha(tiles.arcane)
            S.Visible(tiles.arcane.frame, true)
        else
            S.Visible(tiles.arcane.frame, false)
            if tiles.arcane.conserve then tiles.arcane.conserve:SetAlpha(0) end
            ResetArcaneGlowAlpha(tiles.arcane)
        end
    end
    local fireOn = FireOn()
    local cachedEnemy, hasEnemy = nil, false
    if tiles.fire then
        local show = fireOn and S.inCombat
        if show then
            -- FIRE BLAST only at a living enemy in Fire Blast's range (else a Fireball from 30 yards out is told to
            -- Fire Blast, which reaches 20).
            cachedEnemy, hasEnemy = TargetEnemy(), true
            local enemy = cachedEnemy == true
            local fbCastable = S.Castable("fireBlast")
            local inRange = enemy and S.InRange("fireBlast") == true
            local fb = fbCastable and inRange
            local pyro = S.Knows("pyroblast") == true and S.Usable("pyroblast") ~= false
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
            -- The stacks are the game's (the native chip); the preview's count of its own stands down.
            if rawget(tiles.fire.left, "hpCount") then S.SetCount(tiles.fire.left, nil) end
            PaintFire(tiles.fire, fb, pyro, abDue)
            S.Visible(tiles.fire.frame, true)
        elseif unlocked.fire and fireOn then
            PaintFire(tiles.fire, true, true)
            -- As in a fight at two Heating Up stacks: FIRE BLAST filled green (as the game draws it), the stacks in the
            -- corner chip, Fire Blast lit.
            SetPlaque(tiles.fire, "FIRE BLAST", "swing")
            S.SetCount(tiles.fire.left, 2)
            tiles.fire.left.glow(S.GlowKind(), S.GlowColor())
            tiles.fire.glowPrevL = nil
            S.Visible(tiles.fire.frame, true)
        else
            S.Visible(tiles.fire.frame, false)
        end
    end
    UpdateScorch(cachedEnemy, hasEnemy)
    if tiles.frost then
        local on = FrostOn()
        local show = on and S.inCombat
        if show then
            if rawget(tiles.frost.left, "hpCount") then S.SetCount(tiles.frost.left, nil) end
            PaintFrost(tiles.frost)
            S.Visible(tiles.frost.frame, true)
        elseif unlocked.frost and on then
            PaintFrost(tiles.frost)
            SetPlaque(tiles.frost, Db().mageFrostFoF == "any" and "LANCE x4" or "SHATTER", "twist")
            -- SHATTER stands on the last Fingers of Frost stack: its 1 in the corner chip.
            S.SetCount(tiles.frost.left, 1)
            S.Lit(tiles.frost.left, true)
            if tiles.frost.barrierWrap then S.Visible(tiles.frost.barrierWrap, false) end
            if tiles.frost.snap then S.Visible(tiles.frost.snap, false); tiles.frost.snap.glow("none", S.GlowColor()); tiles.frost.glowPrevS = nil end
            S.Visible(tiles.frost.frame, true)
        else
            S.Visible(tiles.frost.frame, false)
            if tiles.frost.barrierWrap then S.Visible(tiles.frost.barrierWrap, false) end
            if tiles.frost.coneWrap then S.Visible(tiles.frost.coneWrap, false) end
            if tiles.frost.snap then S.Visible(tiles.frost.snap, false); tiles.frost.snap.glow("none", S.GlowColor()); tiles.frost.glowPrevS = nil end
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
        if not FireOn() then SyncUnlockScorchTimer(on == true or ns.unlocked == true) end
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
        if not FireOn() and not ArcaneOn() then SyncUnlockScorchTimer(on == true or ns.unlocked == true) end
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
    local step = st.abStart ~= nil and C.TICK or 0.2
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

function m.OnEvent(_, event, a1, a2, a3, a4)
    -- Muting the tiles does not restart the mage's 18 s window. Keep own cast
    -- timestamps, PoM consumption and Wrath interrupts without running the HUD.
    local enabled = ns.ClassDisplaysEnabled()
    local live = enabled and S.inCombat
    local now = ns.Now()
    if event == "UNIT_SPELLCAST_START" then
        if Plain(a1) and a1 == "player" and Num(a3) and S.Is("arcaneWrath", a3) then
            st.wrathCasting = true
            st.wrathGuid = (Plain(a2) and type(a2) == "string" and a2 ~= "") and a2 or nil
            if live then Update(now) end
        elseif Plain(a1) and a1 == "player" and Num(a3) and S.Is("arcaneBlast", a3) then
            st.abCastUntil = now + C.AB_CAST_MAX
            if live then Update(now) end
        end
    elseif event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED" then
        if event == "UNIT_SPELLCAST_INTERRUPTED" and st.abCastUntil and Plain(a1) and a1 == "player"
            and (not Num(a3) or S.Is("arcaneBlast", a3)) then
            st.abCastUntil = nil
            if live then Update(now) end
        end
        -- Match castGUID so button-mashing (which emits UNIT_SPELLCAST_FAILED with a new GUID while the
        -- original Arcane Wrath cast continues) never drops st.wrathCasting into a false TOO LATE.
        if Plain(a1) and a1 == "player" and st.wrathCasting and (not Num(a3) or S.Is("arcaneWrath", a3)) then
            local guid = (Plain(a2) and type(a2) == "string" and a2 ~= "") and a2 or nil
            local matches = (event == "UNIT_SPELLCAST_INTERRUPTED" and (not st.wrathGuid or not guid or guid == st.wrathGuid))
                or (event == "UNIT_SPELLCAST_FAILED" and st.wrathGuid ~= nil and guid == st.wrathGuid)
            if matches then
                st.wrathCasting = false
                st.wrathGuid = nil
                if live then Update(now) end
            end
        end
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
            st.abCastUntil = nil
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
        if S.Is("arcaneWrath", id) then
            st.wrathCasting = false
            st.wrathGuid = nil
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
            if live then Update(now) end
            return
        end
        if S.Is("coldSnap", id) then
            S.Cast("coldSnap")
            Sweeps()
            if live then Update(now) end
            return
        end
    elseif enabled and event == "PLAYER_TARGET_CHANGED" then
        RefreshTargetAuras(tiles)
        if live then Update(now) end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        S.CooldownEvent(a1, a2, a3, a4)
        Sweeps()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_DEAD" then
        st.pomActive = false
        st.wrathCasting = false
        st.wrathGuid = nil
        st.abCastUntil = nil
        if event == "PLAYER_DEAD" then st.abStart, st.abStacks = nil, 0 end
        if not enabled then return end
        if event == "PLAYER_ENTERING_WORLD" then Drive(S.inCombat) end
        EnsureTiles()
        Update(now)
    end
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
    if tiles.arcane and tiles.arcane.MissileBarragePending then
        AttachPresenceOverlay(tiles.arcane, "MissileBarrage", S.RANKS.missileBarrageBuff, "MISSILES", "swing", 11, "mbWhy")
    end
    if tiles.fire and tiles.fire.huPending then AttachHeatingUp(tiles.fire) end
    if tiles.frost then
        if tiles.frost.barrierPending then AttachMissingBarrier(tiles.frost) end
        if tiles.frost.FingersOfFrostPending then AttachFingersOfFrost(tiles.frost) end
    end
    -- Talents learned since the tiles were built (or a build left for the fight's end): attached out of combat.
    if tiles.frost then AttachWintersChill(tiles.frost) end
    if tiles.fire then
        if S.Has("missileBarrage") then
            AttachPresenceOverlay(tiles.fire, "FireMissiles", S.RANKS.missileBarrageBuff, "MISSILES", "swing", 11, "fireMbWhy", true)
        end
        AttachFfbHold(tiles.fire)
    end
    if scorchTimer.pending and ScorchTimerOn() then AttachScorchTimer() end
    Update(now)
end

function m.OnProfile()
    if not S.Active(m) then return end
    Drive(S.inCombat)
    EnsureTiles()
    if tiles.frost then
        AttachWintersChill(tiles.frost)
        if tiles.frost.snap then S.SetIcon(tiles.frost.snap, "coldSnap") end
    end
    if tiles.fire then
        if S.Has("missileBarrage") then
            AttachPresenceOverlay(tiles.fire, "FireMissiles", S.RANKS.missileBarrageBuff, "MISSILES", "swing", 11, "fireMbWhy", true)
        end
        AttachFfbHold(tiles.fire)
    end
    Update(ns.Now())
end

-- Shown and not faded (S.Visible: a fight changes only the alpha): T/F, "-" where the frame is not built.
local function Vis(f)
    if not f then return "-" end
    local okS, shown = pcall(f.IsShown, f)
    local okA, alpha = pcall(f.GetAlpha, f)
    if not (okS and Plain(shown)) then return "?" end
    if shown ~= true then return "F" end
    if okA and Plain(alpha) and type(alpha) == "number" then return alpha > 0 and "T" or "F" end
    return "T"
end
-- A native container's state: built, pending (a fight), failed with its reason, or none.
local function Box(t, key, why)
    if not t then return "-" end
    if t[key .. "Built"] then return "built" end
    if t[key .. "Failed"] then return "failed:" .. tostring(why):sub(1, 24) end
    if t[key .. "Pending"] then return "pending" end
    return "none"
end
local function Sw(v) return v == nil and "-" or TF(v) end
local function Coord(v) return type(v) == "number" and ("%.0f"):format(v) or "-" end
local OPTS = { "mageArcane", "mageArcaneMode", "mageConserveAt", "mageWrathAt", "mageFire", "mageFrost", "mageFrostFoF",
    "mageColdSnap", "mageBarrier", "mageBarrierMode", "mageScorch", "mageScorchTimer" }
local function Opts(add)
    local db, any = Db(), false
    for _, key in ipairs(OPTS) do
        local v, d = db[key], ns.DEFAULTS[key]
        if v ~= nil and v ~= d then
            any = true
            add("opt:" .. key .. "=" .. (type(v) == "number" and ("%.2f"):format(v) or tostring(v):sub(1, 12)))
        end
    end
    if not any then add("opts=default") end
end

-- One tile's part: wanted and why, built or why not, shown, plaque, highlights, sweeps, anchor.
local function TilePart(add, name, on, why, t, a)
    add(name .. "=" .. tostring(Db()[a.key]) .. "/" .. (on and "on" or "off") .. " why=" .. why)
    if not t then
        local whyNot = not S.Active(m) and "class" or (not on and "tileOff") or (not S.Kit() and "noKit")
            or (S.Locked() and "fight") or "notBuilt"
        add(name .. "Built=F why=" .. whyNot)
        return
    end
    add(("%sVis=%s plaque=%s/%s glow=%s/%s sweep=%s/%s"):format(name, Vis(t.frame), tostring(t.word or "-"),
        tostring(t.kind or "-"), tostring(t.glowL or "none"), tostring(t.glowR or "none"), Sw(t.sweepL), Sw(t.sweepR)))
    add(("%sAnchor=%s,%s w=%s"):format(name, Coord(Db()[a.key .. "X"]), Coord(Db()[a.key .. "Y"]), Coord(t.width))
        .. (a.pending and " pending" or ""))
end

-- A report a developer can read without the game: each gate says whether it is open and why.
function m.Check(_, add)
    local db = Db()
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
        -- The window's time in its field, its foot line's signal, the charges' marks.
        local a = t.arcane
        local time = a and rawget(a.left, "hpTime")
        add(("look time=%s run=%s marks=%s"):format(time and time:IsShown() and (rawget(time, "text") or time:GetText() or "") or "-",
            tostring(a and a.bar and a.bar:IsShown() and a.bar.hpTone or "-"), tostring(a and a.marks and a.marks.hpCount or "none")))
        local at = (tonumber(db.mageWrathAt) or -1) < 0 and "auto:" .. WrathNeed() or tostring(db.mageWrathAt)
        add(("wrathAt=%s mode=%s casting=%s pom=%s"):format(at, tostring(db.mageArcaneMode),
            TF(st.wrathCasting), TF(st.pomActive)))
        add("conserve=" .. tostring(st.conserveHeld or st.manaWhy))
        add("missilesBox=" .. Box(t.arcane, "MissileBarrage", st.mbWhy))
    end
    -- Fire: Fire Blast's readiness opens FIRE BLAST; the game draws the stacks; NO SCORCH under the tile.
    local fOn, fWhy = FireWhy()
    TilePart(add, "fire", fOn, fWhy, t.fire, fireAnchor)
    if fOn then
        add(("fireState=%s why=%s huBox=%s"):format(st.fireState, tostring(st.fireWhy or "-"), Box(t.fire, "hu", st.huWhy)))
        -- The stacks in the game's corner chip, Fire Blast's highlight, Pyroblast's inside PYRO 1.5s.
        add(("look huChip=%s fbGlow=%s pyroGlow=%d"):format(t.fire and t.fire.huChip and "native" or "none",
            tostring(t.fire and t.fire.glowL or "none"), t.fire and t.fire.gateGlows and #t.fire.gateGlows or 0))
        add("fireAb=" .. tostring(st.fireAb or "-"))
        if st.fireMbWhy and st.fireMbWhy ~= "off" then add("fireMb=" .. tostring(st.fireMbWhy)) end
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
        -- Fingers of Frost's stacks in the game's corner chip (from 1), Cold Snap's band.
        add(("look fofChip=%s snapBand=%s"):format(t.frost and t.frost.fofChip and "native" or "none",
            t.frost and t.frost.snapBand and (t.frost.snapBand.first and "on" or "off") or "none"))
        add(("fofMode=%s coldSnap=%s"):format(tostring(db.mageFrostFoF or "shatter"), tostring(st.snapWhy or "-")))
        add(("cone=%s box=%s"):format(tostring(st.coneArm or "-"), Box(t.frost, "cone", st.coneWhy)))
        add(("barrier=%s box=%s%s"):format(tostring(st.barrierArm or "-"),
            Box(t.frost, "barrier", st.barrierWhy),
            db.mageBarrierMode == "frigid" and " mode=frigid" or ""))
        add(("cd=il:%s/cc:%s/cs:%s"):format(
            tostring(S.Ready("iceLance") or "?"):sub(1, 4), tostring(S.Ready("coneOfCold") or "?"):sub(1, 4),
            tostring(S.Ready("coldSnap") or "?"):sub(1, 4)))
    end
    Opts(add)
    if errors > 0 then add("errors=" .. errors) end
end
M.ArcaneWhy, M.FireWhy, M.FrostWhy = ArcaneWhy, FireWhy, FrostWhy

-- ---------------------------------------------------------------------------------------------
-- Spec option pages (Arcane, Fire, Frost) and stage previews.
-- ---------------------------------------------------------------------------------------------
local function ArcaneSample(parent)
    local f = CreateFrame("Frame", nil, parent)
    local holder = CreateFrame("Frame", nil, f)
    holder:SetSize(C.W, C.H)
    holder:SetPoint("LEFT", f, "LEFT", 0, 0)
    local t = BuildArcane(holder, true)
    if not t then return nil end
    local function Refresh()
        t.glowPrevK, t.layKind = nil, nil
        PaintArcane(t, { stacks = 4, left = 9.4, state = "WRATH", palette = "twist", glow = "right", wrathLit = true })
        f:SetSize(t.width, C.H)
    end
    Refresh()
    f.tile, f.Refresh = t, Refresh
    return f
end

local function FireSample(parent)
    local f = CreateFrame("Frame", nil, parent)
    local holder = CreateFrame("Frame", nil, f)
    holder:SetSize(C.W, C.H)
    holder:SetPoint("LEFT", f, "LEFT", 0, 0)
    local t = BuildFire(holder, true)
    if not t then return nil end
    -- The stacks as the game draws them in a fight: the corner chip.
    S.SetCount(t.left, 2)
    local function Refresh()
        t.glowPrevK, t.layKind = nil, nil
        PaintFire(t, true, true)
        SetPlaque(t, "FIRE BLAST", "swing")
        t.left.glow(S.GlowKind(), S.GlowColor())
        f:SetSize(t.width, C.H)
    end
    Refresh()
    f.tile, f.Refresh = t, Refresh
    return f
end

local function FrostSample(parent)
    local f = CreateFrame("Frame", nil, parent)
    local holder = CreateFrame("Frame", nil, f)
    holder:SetSize(C.W, C.H)
    holder:SetPoint("LEFT", f, "LEFT", 0, 0)
    local t = BuildFrost(holder, true)
    if not t then return nil end
    S.SetCount(t.left, 1)
    local function Refresh()
        t.glowPrevK = nil
        t.Lay()
        SetPlaque(t, Db().mageFrostFoF == "any" and "LANCE x4" or "SHATTER", "twist")
        S.Lit(t.left, true)
        S.Lit(t.right, true)
        t.left.glow("none", S.GlowColor())
        t.right.glow("none", S.GlowColor())
        f:SetSize(t.width, C.H)
    end
    Refresh()
    f.tile, f.Refresh = t, Refresh
    return f
end

-- The page of the spec the player plays, by the same choice as the sample (Intro.lua, Specs.lua S.TilePage).
function M.SpecKey()
    if ArcaneWhy() then return "mageArcane" end
    if FireWhy() then return "mageFire" end
    if FrostWhy() then return "mageFrost" end
    if ScorchKnown() and (Db().mageScorch ~= false or Db().mageScorchTimer ~= false) then return "mageFire" end
    return "mageArcane"
end

function M.Sample(parent)
    local key = M.SpecKey()
    if key == "mageFire" then return FireSample(parent) end
    if key == "mageFrost" then return FrostSample(parent) end
    return ArcaneSample(parent)
end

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
