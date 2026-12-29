-- Hammer.lua: beside the twist tile, the paladin's spells that wait for the right target: Hammer of
-- Wrath, Exorcism and Holy Wrath. Each shows while its target suits it,
-- bright with a gold edge when it is ready, dimmed with the game's own cooldown sweep while it is not.
-- No rotation and no order: the group says what is ready, nothing more. TWIST stays the loudest.
--
-- What the client tells an addon in a fight, measured in the client (a paladin,
-- in combat):
--   * C_Spell.IsSpellUsable is true for Exorcism and Holy Wrath whatever the target: it does not ask
--     the creature type. For Hammer of Wrath it is true only while the target is low enough (the
--     game's own condition on the caster), so it stands for that.
--   * UnitCreatureType("target") can be plain outdoors or restricted in a dungeon; its second value is the type, 6 for an undead
--     target, 1 for a beast. Both spells take undead and demon targets: TargetCreatureType 36 in the
--     game's data (wowsims/forever sim/core/spelldata/spells_auto_gen.go: 10313, 2812), the bits of
--     type 3 (demon) and 6 (undead). A demon was not measured in the client.
--   * C_Spell.IsSpellInRange(Exorcism, "target") is true on an undead target in range and nil on an
--     unsuitable one: a second sign for Exorcism, which has to agree.
--   * C_Spell.GetSpellCooldown(Exorcism).isActive is plain in a fight (startTime and duration are
--     secret); isOnGCD tells the global cooldown apart, but only as SPELL_UPDATE_COOLDOWN is answered
--     (SpellSharedDocumentation: "do not trust this field unless responding to a SPELL_UPDATE_COOLDOWN
--     event"; the weapon's cooldown in Events.lua keeps to that too). What that answer said is kept;
--     a look in between (the tick, a cast, the target) takes it and makes nothing ready of its own.
--   * C_Spell.GetSpellCooldownDuration(Exorcism, true) gives a duration object without the global
--     cooldown (its second argument, ignoreGCD) that a Cooldown frame takes in a fight
--     (SetCooldownFromDurationObject): the sweep and its seconds are the game's, never read here. The
--     object's own answers (IsZero and the rest) are not declared plain, so it tells no readiness.
-- Talents shorten Exorcism's and Holy Wrath's cooldowns (Purifying Power, 17/33 %). The untalented
-- maximum is only a conservative fallback after the player's own cast where the client will not say;
-- a readable current cooldown takes precedence. Whatever cannot be read shows nothing (the target) or not ready (the cooldown), and
-- a readiness not shown for sure plays no sound.
-- Every frame here is the addon's own; events are registered out of combat only, checked as the client
-- says and tried again where refused (Core.lua, ns.Listen and ns.Start). Until all are in, the group
-- shows nothing: a spell that missed an event could stand ready at a dead target, or while it cools.
local _, ns = ...
if ns.legacyPresent then return end -- Migration.lua owns the paused upgrade session.
local Plain = ns.Plain

local M = {}
ns.Hammer = M

local DARK     = { 0, 0, 0 }
local WAIT_SHADE = 0.56 -- a spell that waits: drained and darkened, opaque
local GAP      = 4      -- before the twist tile's own room is known (Twist.SideGap)
local SPACING  = 3      -- between the spells of the group
local SIZE_MAX = 40     -- the spells' size: the tile's height, no more than this
local TICK     = 0.25   -- how often a spell that cools down is looked at, while it shows
local UNDEAD, DEMON = 6, 3

-- The spells, in their fixed order: their ranks, the setting that switches each, and how their target
-- is told. base: the cooldown without talents, the longest it can be.
local SPELLS = {
    { key = "hammer", setting = "hammer", ranks = { 24275, 24274, 24239 }, base = 6, frameName = "HIVECombatHammer" },
    { key = "exorcism", setting = "exorcism", ranks = { 879, 5614, 5615, 10312, 10313, 10314 }, base = 15,
        frameName = "HIVECombatExorcism", creature = true, range = true },
    { key = "holyWrath", setting = "holyWrath", ranks = { 2812, 10318 }, base = 60, frameName = "HIVECombatHolyWrath",
        creature = true },
}
local byKey = {}
local byRank = {}
for i = 1, #SPELLS do
    local s = SPELLS[i]
    byKey[s.key] = s
    local ranks = s.ranks
    for j = 1, #ranks do byRank[ranks[j]] = s end
end
local hammerSpell = byKey.hammer

local ticking = false
local events, listening, pending
local registerAttempts, stalled = 0, false
local REGISTER_TRIES = 8 -- a permanently refused listener stays hidden until the UI reloads
local SWEEP_AGAIN = 0.5   -- a sweep the client did not take is asked for again after this long
local NAME_AGAIN = 0.5    -- missing spell data is retried, at most twice a second

local function Call(f, ...)
    if type(f) ~= "function" then return false end
    return pcall(f, ...)
end

local function Name(spell)
    if spell.name then return spell.name end
    local now = ns.Now()
    if not spell.nameRetryAt or now >= spell.nameRetryAt then
        local get = C_Spell and C_Spell.GetSpellName
        local ok, found
        if type(get) == "function" then ok, found = pcall(get, spell.ranks[1]) end
        spell.name = ok and Plain(found) and type(found) == "string" and found ~= "" and found or nil
        spell.nameRetryAt = not spell.name and now + NAME_AGAIN or nil
    end
    return spell.name
end

-- Hammer of Wrath's name in the client's language (Events.lua tells its cast by it).
function M.Name() return hammerSpell.name or Name(hammerSpell) end

-- The highest rank the player knows, or nil.
local function Known(spell, playerKnows)
    playerKnows = playerKnows or ns.PlayerKnows
    local ranks = spell.ranks
    for i = #ranks, 1, -1 do
        local rank = ranks[i]
        if playerKnows(rank) then return rank end
    end
    return nil
end

local function Plainly(f, a, b)
    if type(f) ~= "function" then return nil end
    local ok, v
    if b ~= nil then ok, v = pcall(f, a, b) else ok, v = pcall(f, a) end
    if not ok or not Plain(v) then return nil end
    return v
end

local issecret = _G.issecretvalue
-- Returns true when target is a living enemy, false when definitely not, or nil if unreadable/secret.
local function TargetHostileState()
    local fEx = _G.UnitExists
    local exists
    if type(fEx) == "function" then
        local ok, v = pcall(fEx, "target")
        if ok and (not issecret or not issecret(v)) then exists = v end
    end
    if exists == false then return false end
    local fDead = _G.UnitIsDead
    local dead
    if type(fDead) == "function" then
        local ok, v = pcall(fDead, "target")
        if ok and (not issecret or not issecret(v)) then dead = v end
    end
    if dead == true then return false end
    local fAtk = _G.UnitCanAttack
    local attack
    if type(fAtk) == "function" then
        local ok, v = pcall(fAtk, "player", "target")
        if ok and (not issecret or not issecret(v)) then attack = v end
    end
    if attack == false then return false end
    if exists == true and dead == false and attack == true then return true end
    return nil
end

local function TargetHostileAlive()
    return TargetHostileState() == true
end

-- Returns plain (usable, insufficientPower, known) from C_Spell.IsSpellUsable.
-- A positive primary answer is sufficient. An unusable spell needs a readable reason.
local function Usability(arg)
    local fn = arg and C_Spell and C_Spell.IsSpellUsable
    if not fn then return false, false, false end
    local ok, usable, noPower = pcall(fn, arg)
    if not ok or not Plain(usable) or type(usable) ~= "boolean" then return false, false, false end
    if not Plain(noPower) or type(noPower) ~= "boolean" then return usable, false, usable end
    return usable, noPower, true
end

-- Hammer of Wrath's target condition: hostile living target and either usable, or unambiguously
-- out of mana (false, true). Third return is true when hidden solely because target or usability state was unreadable.
local function HammerState(spell, target)
    if target ~= true then return false, false, target == nil end
    local usable, noPower, known = Usability(spell.name or Name(spell))
    if not known then return false, false, true end
    if usable then return true, noPower, false end
    if noPower then
        local hp = Plainly(_G.UnitHealth, "target")
        local maxHP = Plainly(_G.UnitHealthMax, "target")
        if type(hp) ~= "number" or type(maxHP) ~= "number" or maxHP <= 0 then return false, false, true end
        if hp <= 0 or hp > maxHP * 0.2 then
            return false, false, false
        end
        return true, true, false
    end
    return false, false, false
end

-- An undead or demon target that may be fought, read plain or not at all. Fourth return: why not, for /hc check
-- (the creature type itself is never told: "native" where only the game's own display may show it).
local function TargetSuits(spell, id, creatureOk, kind)
    if not creatureOk then return false, nil, nil, "type:unknown" end
    if not Plain(kind) then return false, true, kind, "type:native" end
    if type(kind) ~= "number" then return false, nil, nil, "type:unknown" end
    if kind ~= UNDEAD and kind ~= DEMON then return false, nil, nil, "type:unsuited" end
    -- Exorcism's own range check has to agree: nil where the target does not suit it.
    if spell.range then
        local inRangeFn = C_Spell and C_Spell.IsSpellInRange
        if inRangeFn then
            local okR, inRange = pcall(inRangeFn, id, "target")
            if not okR or not Plain(inRange) or inRange == nil then return false, nil, nil, "range:no" end
        end
    end
    return true, nil, nil, "type:plain"
end

-- A specific cooldown event refreshes its spell/ranks or base ID, not every spell. Only an actual
-- nil spellID means all cooldowns; an unreadable ID must not turn into a global update. A separate
-- GCD category refreshes the global cooldown, without acknowledging a pending cast's own cooldown.
local function ParseCooldownUpdate(id, base, recovery)
    local plainId = Plain(id)
    if plainId and id == nil then return true, nil, nil, false end
    local hit1 = (plainId and type(id) == "number") and byRank[id] or nil
    local hit2 = (Plain(base) and type(base) == "number") and byRank[base] or nil
    local isGcd = false
    if Plain(recovery) and type(recovery) == "number" then
        local constants = _G.Constants
        local category = constants and constants.SpellCooldownConsts
        local gcd = category and category.GLOBAL_RECOVERY_CATEGORY
        isGcd = Plain(gcd) and type(gcd) == "number" and recovery == gcd
    end
    return false, hit1, hit2, isGcd
end

-- The spell's cooldown: "ready", "cooling", or nil where it cannot be told for sure (shown dimmed, and
-- no sound). scope: a matching/global SPELL_UPDATE_COOLDOWN or an explicit GCD update, the only time
-- isOnGCD may be believed (a stale isOnGCD from
-- the tick showed Exorcism ready while it cooled down). spell.cd keeps
-- what that answer said: "gcd" (only the global cooldown, so ready), "cooling", or "ready".
local function Cooldown(spell, id, scope, now)
    local active
    local getCd = C_Spell and C_Spell.GetSpellCooldown
    if type(getCd) == "function" then
        local ok, info = pcall(getCd, id)
        if ok and Plain(info) and type(info) == "table" then
            local a = info.isActive
            if Plain(a) and type(a) == "boolean" then active = a end
            if active == true and scope and (not spell.unknownCastAt or scope == "full") then
                local gcd = info.isOnGCD
                if Plain(gcd) and gcd == true then spell.cd = "gcd"
                elseif Plain(gcd) and gcd == false then spell.cd = "cooling"
                else spell.cd = nil end
            end
        end
    end
    -- An unreadable own cast identifies none of these spells. It invalidates old ready/GCD evidence,
    -- but cannot start any particular maximum-cooldown timer. Only a fresh matching/global answer
    -- can resolve it; a foreign spell's event or a GCD category alone cannot do that.
    if spell.unknownCastAt then
        if scope == "full" and (active == true or (active == false and now > spell.unknownCastAt)) then
            spell.unknownCastAt = nil
        else
            if spell.castAt and now < spell.castAt + spell.base then return "cooling" end
            return spell.cd == "cooling" and "cooling" or nil
        end
    end
    -- The cast can arrive before the API's new cooldown. Do not undo that
    -- positive evidence with the old inactive answer in the same callback.
    -- A matching/global CD event acknowledges the cast. An active state in between can still be
    -- the previous GCD; neither it nor a GCD-only event certifies the cast's own cooldown. Where
    -- that event never comes, keep the existing maximum-cooldown fallback from the observed cast.
    if spell.castPending then
        if (scope == "full" and (active == true or (active ~= nil and now > spell.castAt)))
            or now >= spell.castAt + spell.base then
            spell.castPending = nil
        else
            spell.cd = "cooling"
            return "cooling"
        end
    end
    -- Not active with no outstanding cast: ready.
    if active == false then spell.cd = "ready"; return "ready" end
    if active == true then
        if spell.cd == "gcd" then return "ready" end
        if spell.cd == "cooling" then return "cooling" end
        return nil   -- active, and no answer to the event said whether only the global cooldown
    end
    -- isActive not to be read: counted from the player's own cast, its longest cooldown (talents only
    -- shorten it). Without a cast seen, nothing is known.
    if spell.castAt then return now < spell.castAt + spell.base and "cooling" or "ready" end
    return nil
end

-- Edge and icon are laid out exactly, not each rounded to the pixel grid on its own: rounded apart,
-- the icon came out a pixel wider than the edge left of it and covered it (the gold
-- edge was missing at Hammer of Wrath's left). With the edge a whole pixel wide, one
-- column of it always shows on either side, wherever the tile stands.
local function Unsnapped(texture)
    if texture.SetSnapToPixelGrid then pcall(texture.SetSnapToPixelGrid, texture, false) end
    if texture.SetTexelSnappingBias then pcall(texture.SetTexelSnappingBias, texture, 0) end
end

-- The spells' size: a tile's field, the same in every spec (what a class shows in every spec
-- keeps its place and size).
local function Size()
    local specs = ns.Specs
    return math.min(specs and specs.TILE and specs.TILE.FIELD or 34, SIZE_MAX)
end

-- A spell's tile: its icon, the black key line round it, the game's cooldown sweep over it (UI.Cooldown,
-- noCooldownCount so that OmniCC, EllesmereUI or ElvUI lay no second figure over the game's, which stands in the middle
-- in the house font, 16), and its highlight: the kind "rim", a line of gold one unit inside the black key
-- line, so it holds on a golden icon too (Holy Wrath).
local function Face(tile, spell)
    tile.edge = tile:CreateTexture(nil, "BACKGROUND")
    tile.edge:SetAllPoints()
    tile.edge:SetColorTexture(DARK[1], DARK[2], DARK[3], 1)
    Unsnapped(tile.edge)
    tile.icon = tile:CreateTexture(nil, "ARTWORK")
    Unsnapped(tile.icon)
    tile.icon:SetPoint("TOPLEFT", 1, -1)
    tile.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    tile.icon:SetTexCoord(0.15, 0.85, 0.15, 0.85)
    ns.Specs.Picture(tile.icon, spell.ranks[1])
    Unsnapped(tile.icon)
    local UI = ns.UI
    local cooldown
    if UI and UI.Cooldown then
        cooldown = UI.Cooldown(tile, { size = 16 })
    else
        local okC, made = pcall(CreateFrame, "Cooldown", nil, tile, "CooldownFrameTemplate")
        if okC and made then
            made.noCooldownCount = true
            if made.SetHideCountdownNumbers then made:SetHideCountdownNumbers(false) end
            cooldown = made
        end
    end
    if cooldown then
        cooldown:SetAllPoints(tile.icon)
        tile.cooldown = cooldown
    end
    -- Over the sweep, so that a cooling spell's rim would never lie under it (only a ready one is lit).
    local kit = ns.Twist and ns.Twist.Kit
    if kit and kit.Glow then
        local holder = CreateFrame("Frame", nil, tile)
        holder:SetAllPoints(tile)
        holder:SetFrameLevel((cooldown and cooldown:GetFrameLevel() or tile:GetFrameLevel()) + 1)
        local s = Size()
        local _, pick = kit.Glow(holder, nil, s, s, nil, true)
        pick("none", "gold")
        tile.rim = pick
    end
    tile:Hide()
end

-- The edge as wide as one unit, but never under one whole screen pixel: at a small UI scale a unit is
-- less than a pixel, and the client rounded the left edge away.
local function PhysicalHeight()
    if not GetPhysicalScreenSize then return false end
    local ok, _, h = pcall(GetPhysicalScreenSize)
    if ok and Plain(h) and type(h) == "number" and h > 0 then return h end
    return false
end

local function Inset(tile, physical)
    local inset = 1
    local okE, effective = pcall(tile.GetEffectiveScale, tile)
    if physical == nil then physical = PhysicalHeight() end
    if okE and Plain(effective) and type(effective) == "number" and effective > 0
        and type(physical) == "number" and physical > 0 then
        local px = 768 / physical / effective
        if px > 0 then
            -- Whole pixels, at least one unit.
            inset = math.ceil(1 / px - 1e-6) * px
            if inset < 1 then inset = 1 end
        end
    end
    if tile.hpInset ~= inset then
        tile.hpInset = inset
        tile.icon:ClearAllPoints()
        tile.icon:SetPoint("TOPLEFT", inset, -inset)
        tile.icon:SetPoint("BOTTOMRIGHT", -inset, inset)
    end
end

-- Ready: bright, the gold rim inside the key line. Not ready: drained and darkened to 0.56, opaque (on a
-- bright world no longer milky), the key line black, the sweep the game runs.
local function Look(tile, ready)
    tile.edge:SetColorTexture(DARK[1], DARK[2], DARK[3], 1)
    Unsnapped(tile.edge)
    tile.icon:SetDesaturated(not ready)
    local v = ready and 1 or WAIT_SHADE
    tile.icon:SetVertexColor(v, v, v)
    tile.icon:SetAlpha(1)
    if tile.rim then tile.rim(ready and "rim" or "none", "gold") end
    tile.hpReady, tile.hpShade, tile.hpLit = ready, v, (ready and tile.rim) and "rim" or "none"
end

-- The holy row on one obsidian band (the key line round it, obsidian 0.88), exactly as high as the spells,
-- under the spells that surely stand (their 3 units between filled); a frame of the addon's own under them. The spells
-- only the game's native display may show (an instance's creature type) stand at the row's ends beside it: the band
-- does not reach under them, so that it never stands under an empty place.
local band = { n = 0 }
local function BandHost()
    if band.host then return band.host end
    local host = CreateFrame("Frame", "HIVECombatHolyBand", UIParent)
    host:SetFrameStrata("MEDIUM")
    host:SetSize(1, 1)
    host:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    band.host = host
    if ns.UI and ns.UI.Band then band.band = ns.UI.Band(host, { plain = true }) end
    return host
end
-- The band from the first to the last of the spells standing (by their places), or none.
local function SpanBand(first, last, n, sc)
    local host = BandHost()
    sc = sc or ns.TwistScale()
    n = n or 0
    if band._first == first and band._last == last and band.n == n and band._scale == sc then return end
    band._first, band._last, band.n, band._scale = first, last, n, sc
    host:SetScale(sc)
    if not band.band then return end
    if first and last then band.band:Span(first, last) else band.band:Hide() end
end
M.band = band

local function Build(spell)
    local tile = CreateFrame("Frame", spell.frameName, UIParent)
    tile:SetFrameStrata("MEDIUM")
    tile:SetFrameLevel(BandHost():GetFrameLevel() + 2)
    Face(tile, spell)
    if tile.cooldown then
        tile.cooldown:SetScript("OnCooldownDone", function()
            local ok, err = pcall(M.Update)
            if not ok then M.Fault("sweep", err) end
        end)
    end
    spell.tile = tile
    return tile
end

-- The paladin's main tile that stands now, other than the twist tile: the Protection shield tile or the Holy healer
-- tile (Specs.lua, S.MAIN_TILES; all of them at the one main place). Its frame and "prot" / "holy"; nil and "twist"
-- where none does (the twist tile, or no tile at all: the main place still holds the row and the reminder).
local HOST_TILES = { { "abilityCardTile", "abilityCard" }, { "retShockTile", "retShock" }, { "protShield", "prot" }, { "healPaladinTile", "holy" } }
local function Host()
    local specs = ns.Specs
    if specs and specs.MainStands and specs.anchors then
        for i = 1, #HOST_TILES do
            local pair = HOST_TILES[i]
            local a = specs.anchors[pair[1]]
            if a and a.frame and specs.MainStands(pair[1]) then return a.frame, pair[2], a.frame end
        end
    end
    return nil, "twist", nil
end
M.Host = Host

-- The holy row: one gapless row, centred over the paladin's main place
-- (Specs.lua, S.MAIN_TILES: the twist tile's tx/ty, where the Protection shield tile and the Holy healer tile stand too),
-- at one height for every spec. That height clears the tallest a paladin's main tile reaches up: the twist tile with
-- its highlight and seal caption (in any spec), the shield tile with the chosen highlight's room and its spell block
-- strip. In the tiles' units, from the screen's middle: the main place, and the row's foot over it.
M.ROW_GAP, M.ROW_MAX = 4, 3
-- readOnly: /hc check's look (Specs.lua, S.MainPlace).
function M.RowPlace(readOnly)
    local specs = ns.Specs
    local mx, my = 0, ns.DEFAULTS and ns.DEFAULTS.ty or -190
    if specs and specs.MainPlace then mx, my = specs.MainPlace("PALADIN", readOnly) end
    local tileH = specs and specs.TILE and specs.TILE.H or 34
    local up = 2
    if specs and specs.GlowRoom then
        local _, u = specs.GlowRoom(specs.TILE.ICON_W, tileH)
        up = math.max(2, u or 2)
    end
    local prot = tileH / 2 + up + 18   -- as high over a tile as it always stood
    local twist = prot
    if ns.Twist and ns.Twist.Size and ns.Twist.SampleExtent then
        local okS, _, th = pcall(ns.Twist.Size)
        local okE, _, _, top = pcall(ns.Twist.SampleExtent, "ready", true, true)
        if okS and okE and type(th) == "number" and type(top) == "number" then twist = th / 2 + top end
    end
    return ns.TwistUnits(mx), ns.TwistUnits(my), math.max(prot, twist) + M.ROW_GAP
end

-- The row's width for n spells, and the widest it can be.
function M.RowWidth(n)
    n = n or M.ROW_MAX
    if n <= 0 then return 0 end
    local s = Size()
    return n * s + (n - 1) * SPACING
end

local function Gap()
    -- Beside the taunt tile as Swift Judgement stands beside Judgement: the chosen highlight's room
    -- (Specs.lua, S.GlowRoom), never less than before.
    local host, kind = Host()
    if host then
        local specs = ns.Specs
        if specs and specs.GlowRoom then
            local h = Size()
            local w = (kind == "holy" or kind == "retShock") and specs.TILE.ICON_W or h
            return math.max(SPACING + 1, (specs.GlowRoom(w, h)))
        end
        return SPACING + 1
    end
    return ns.Twist.SideGap and ns.Twist.SideGap() or GAP
end

-- Which spells take part: switched on and known (Hammer of Wrath by its use, as before). Into out,
-- emptied first. known: the spells' Known as this look already asked it (false: none), else asked here.
local function Wanted(db, out, known)
    local n = 0
    if ns.HolyCuesOn(db) and ns.sealClass == true then
        local playerKnows = ns.PlayerKnows
        for i = 1, #SPELLS do
            local spell = SPELLS[i]
            if db[spell.setting] ~= false and (spell.key == "hammer" or (known and known[spell]) or (not known and Known(spell, playerKnows))) then
                n = n + 1
                out[n] = spell
            end
        end
    end
    for i = #out, n + 1, -1 do out[i] = nil end
    return out
end
-- The list for the callers that only count it. Nothing is called while it is filled and counted.
local counted = {}

-- The spells stand in the holy row over the main place, none beside a tile: nothing to keep free beside it.
function M.PullHintDock()
    local host, kind = Host()
    return host, Gap(), 0, kind
end
function M.Width() return 0 end

-- Where the pull reminder (NO BLESSING, NO SEAL; Twist.lua, CombatHint) stands: right of the widest holy row, its foot
-- on the row's foot, in every spec the same (what a class shows in every spec keeps its place).
M.HINT_GAP = 8
function M.HintPlace(readOnly)
    local mx, my, lift = M.RowPlace(readOnly)
    return mx + M.RowWidth(M.ROW_MAX) / 2 + M.HINT_GAP, my + lift
end

-- What the group listens to, as soon as any of its three spells is switched on (else,
-- with Hammer of Wrath off, Exorcism and Holy Wrath stand at a dead target). The target's health and
-- death, a new target and the fight's end take a spell away that no longer suits; the cooldowns and the
-- player's own casts tell it ready or not.
local EVENTS = { "PLAYER_ENTERING_WORLD", "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_USABLE", "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_ENABLED",
    "UNIT_DIED", { "UNIT_HEALTH", "target" }, { "UNIT_SPELLCAST_SUCCEEDED", "player" } }

local function Locked()
    local fn = _G.InCombatLockdown
    if type(fn) ~= "function" then return true end
    local ok, v = pcall(fn)
    return not ok or not Plain(v) or v == true
end

-- Looks running (M.Update), and the tables of the outermost one.
local depth = 0
local looks = { known = {}, inWanted = {} }
local cooldownUpdate = {}
local targetRevision = 0
local function OnEvent(_, event, first, second, third, fourth)
    if event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_ENTERING_WORLD" then targetRevision = targetRevision + 1 end
    -- Preserve the registration through a pre-pull pause, but do no spell
    -- work while muted. The first look after resume asks for fresh evidence.
    if event ~= "PLAYER_REGEN_ENABLED" and not ns.ClassDisplaysOn() then return end
    local update
    if event == "UNIT_HEALTH" then
        local db = ns.db
        if not (db and db.holyCues ~= false and ns.sealClass == true) then return end
        if db.hammer == false and TargetHostileAlive() then return end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local spellID = third
        if not Plain(spellID) or type(spellID) ~= "number" or spellID <= 0 then
            local now = ns.Now()
            for i = 1, #SPELLS do
                local spell = SPELLS[i]
                spell.unknownCastAt = now
                if spell.cd ~= "cooling" then spell.cd = nil end
            end
        else
            local spell = byRank[spellID]
            if spell then
                spell.castAt, spell.cd, spell.castPending, spell.unknownCastAt = ns.Now(), "cooling", true, nil
            elseif listening then
                return
            end
        end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        local all, hit1, hit2, isGcd = ParseCooldownUpdate(first, second, fourth)
        -- Only skip a positively identified unrelated spell. A missing ID
        -- refreshes every cooldown. An unreadable payload still gets a look,
        -- without authorizing the global-cooldown flag for the wrong spell.
        if listening and not (all or hit1 or hit2 or isGcd) and Plain(first)
            and type(first) == "number" and first > 0 and Plain(second) and Plain(fourth) then return end
        -- One table for every answer, kept by nothing after the look; a new one while a look runs.
        update = depth > 0 and {} or cooldownUpdate
        update.parsed, update.all, update.hit1, update.hit2, update.isGcd = true, all, hit1, hit2, isGcd
    end
    M.Update(update)
end

local function Register(knownWanted)
    if not knownWanted and #Wanted(ns.db, counted) == 0 then pending = nil; return true end
    if Locked() then return false end
    if registerAttempts >= REGISTER_TRIES then stalled = true; return false, "stalled" end
    registerAttempts = registerAttempts + 1
    if not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", OnEvent)
    end
    listening = ns.Listen(events, EVENTS)
    if listening then pending, registerAttempts = nil, 0
    elseif registerAttempts >= REGISTER_TRIES then stalled = true; return false, "stalled" end
    return listening
end

local function OnPendingWorld()
    M.Update()
end

-- The group's events, out of a fight only: registered where wanted, and whether the client now listens
-- to all of them (ns.Listen asks it). What it refused is tried again by the addon's start (Core.lua,
-- ns.Start), which waits for the fight's end and registers nothing itself, and here at the next look
-- out of a fight. Retire a disabled row but keep a prepared listener on a
-- global pause: the player can undo that pause under lockdown.
local function Ensure(want, paused)
    if not want then
        if events and not (paused and listening) and (listening or pending == nil) and not Locked() then
            for i = 1, #EVENTS do
                local item = EVENTS[i]
                pcall(events.UnregisterEvent, events, type(item) == "table" and item[1] or item)
            end
            listening = false
        end
        if events and (not listening or not ns.ClassDisplaysOn()) then
            -- Events can be missed while disabled. Old GCD/cast evidence and
            -- an old native sweep cannot describe the next observation period.
            for i = 1, #SPELLS do
                local spell = SPELLS[i]
                spell.cd, spell.castAt, spell.castPending, spell.wasReady = nil, nil, nil, nil
                -- An already unidentified cast is still unresolved after a listener gap; losing
                -- observation cannot certify readiness. Its marker needs a fresh answer too.
                if spell.tile then spell.tile.hpSwept, spell.tile.hpSweptTry = false, nil end
            end
        end
        return false
    end
    if listening then return true end
    if stalled then return false end
    if not Locked() then Register(true) end
    if listening or pending then return listening end
    pending = {
        register = Register,
        world = OnPendingWorld,
    }
    if ns.Start(pending).live then pending = nil end
    return listening
end

-- A sparse look while a spell that shows cools down: no event comes when it ends.
local function OnTick()
    ticking = false
    -- A fault in a timer's look is kept for /hc check, not lost in the timer.
    local ok, err = pcall(M.Update)
    if not ok then M.Fault("tick", err) end
end
local function Tick()
    if ticking then return end
    ticking = true
    ns.After(TICK, OnTick)
end

-- The sweep over a spell that is not ready: the game's duration without the global cooldown. Asked for
-- again on every answer to SPELL_UPDATE_COOLDOWN, and where the client gave none, now and then until it
-- does.
local function Sweep(tile, id, now, force)
    if not tile.cooldown or not (C_Spell and C_Spell.GetSpellCooldownDuration) then return end
    if tile.hpSwept == true and not force then return end
    local tried = tile.hpSweptTry
    if not force and type(tried) == "number" and now - tried < SWEEP_AGAIN then return end
    tile.hpSweptTry = now
    local ok, duration = pcall(C_Spell.GetSpellCooldownDuration, id, true)
    local taken = false
    if ok and duration then
        local okSet, accepted = pcall(tile.cooldown.SetCooldownFromDurationObject, tile.cooldown, duration, true)
        taken = okSet and accepted ~= false
    end
    tile.hpSwept = taken
    if taken then tile.hpSweepActive = true end
end

local DEFAULT_ORDER = { "hammer", "exorcism", "holyWrath" }
local orderedBuf = {}
local function OrderedSpells(fresh)
    local S = ns.Specs
    local saved = ns.db and type(ns.db.tileOrder) == "table" and ns.db.tileOrder.holy
    if not (type(saved) == "table" and S and S.TileOrder) then return SPELLS end
    local keys = S.TileOrder("holy", DEFAULT_ORDER)
    local buf = fresh and {} or orderedBuf
    local n = 0
    for i = 1, #keys do
        local sp = byKey[keys[i]]
        if sp then n = n + 1; buf[n] = sp end
    end
    if not fresh then
        for i = n + 1, #buf do buf[i] = nil end
    end
    return buf
end

-- Where the idx-th of total spells that stand goes: its own movable anchor in the free mode, else the holy row.
local function SlotPos(idx, total, s, mode)
    if mode == nil then
        local S = ns.Specs
        mode = S and S.SideDockMode and S.SideDockMode("holySpellsDock") or "balanced"
    end
    -- From the middle outward in either.
    if mode == "free" and ns.Prot and ns.Prot.holyAnchor then
        return "free", -(total * s + (total - 1) * SPACING) / 2 + s / 2 + (idx - 1) * (s + SPACING), 0
    end
    -- Every other mode: the holy row over the main place, the spells that stand side by side without a gap, the row
    -- centred (M.RowPlace). Left, right and balanced decide what stands beside a tile; the row stands over it.
    local width = total * s + (total - 1) * SPACING
    return "above", -width / 2 + s / 2 + (idx - 1) * (s + SPACING), 0
end

local function Place(tile, s, side, offset, yOff, scale, freeAnchor, rowMx, rowMy, rowLift, detachView)
    local anchor, myPoint, relPoint, x, y, mx, my, lift
    scale = scale or ns.TwistScale()
    yOff = yOff or 0
    if side == "free" and (freeAnchor or (ns.Prot and ns.Prot.holyAnchor and ns.Specs and ns.Specs.AnchorFrame)) then
        anchor, myPoint, relPoint = freeAnchor or ns.Specs.AnchorFrame(ns.Prot.holyAnchor), "CENTER", "CENTER"
        x, y = offset, yOff
    else
        mx, my, lift = rowMx, rowMy, rowLift
        if mx == nil then mx, my, lift = M.RowPlace() end
        anchor, myPoint, relPoint = UIParent, "CENTER", "CENTER"
        x, y = mx + offset, my + lift + s / 2 + yOff
    end
    if rawget(tile, "hpHost") == anchor and tile.hpSide == side and tile.hpX == x and tile.hpY == y
        and tile.hpSize == s and tile.hpScale == scale then return mx, my, lift, false end
    -- Detach native CreatureDisplay cells from any secret fill BEFORE scaling/re-anchoring the viewport.
    if detachView then ns.CreatureDisplay.Detach(detachView) end
    tile:SetScale(scale)
    tile:SetSize(s, s)
    tile:ClearAllPoints()
    tile:SetPoint(myPoint, anchor, relPoint, x, y)
    tile.hpHost, tile.hpSide, tile.hpX, tile.hpY, tile.hpSize, tile.hpScale = anchor, side, x, y, s, scale
    return mx, my, lift, true
end

-- Reusable buffers for MaskedSpell and Refresh to keep cooldown/target ticks allocation-free.
local maskState, maskOom, maskRank, maskNow, maskForce, maskAllSwept
local function PrepareMaskedFace(face)
    local ready = maskState == "ready" and not maskOom
    if face.hpReady ~= ready then
        Look(face, ready)
        face.hpSwept, face.hpSweptTry = false, nil
    end
    if maskState == "ready" then
        if rawget(face, "hpSweepActive") == true then
            face.cooldown:Clear()
            face.hpSweepActive = false
        end
        face.hpSwept, face.hpSweptTry = false, nil
    else
        Sweep(face, maskRank, maskNow, maskForce)
        if face.hpSwept ~= true then maskAllSwept = false end
    end
    -- Dim without a sweep where the client gives none: its place in the row is kept, and an empty one stood the row
    -- off its middle.
    face:SetShown(maskState ~= nil)
end

local planBuf, slotOfBuf, sureBuf, maskedBuf, leftBuf, rightBuf = {}, {}, {}, {}, {}, {}

-- The two public cells have the same artwork. Only the native viewport knows
-- which one, if either, is visible to the player. Each spell owns its own sweep.
local function MaskedSpell(spell, kind, rank, state, oom, now, force, s, side, offset, yOff, scale, freeAnchor, rowMx, rowMy, rowLift)
    if not state then return false end
    if not (C_Spell and type(C_Spell.GetSpellCooldownDuration) == "function") then return false end
    if spell.mask == nil then
        spell.mask = ns.CreatureDisplay.Create(UIParent, { DEMON, UNDEAD }, function(face)
            Face(face, spell)
            if not (face.cooldown and type(face.cooldown.SetCooldownFromDurationObject) == "function") then
                error("cooldown receiver unavailable")
            end
            face:Show()
        end) or false
    end
    local view = spell.mask
    if not view then return false end
    local rMx, rMy, rLift, moved = Place(view.frame, s, side, offset, yOff, scale, freeAnchor, rowMx, rowMy, rowLift, view)
    if not moved and not force and view.fed and view.revision == targetRevision and view.w == s and view.h == s
        and spell._maskState == state and spell._maskOom == oom and spell._maskRank == rank
        and (state == "ready" or spell._maskAllSwept == true) then
        return true, rMx, rMy, rLift
    end
    maskState, maskOom, maskRank, maskNow, maskForce, maskAllSwept = state, oom, rank, now, force, true
    spell._maskSwept = true
    local drawn = ns.CreatureDisplay.Draw(view, kind, s, s, targetRevision, PrepareMaskedFace)
    local allSwept = maskAllSwept
    maskState, maskOom, maskRank, maskNow, maskForce, maskAllSwept = nil, nil, nil, nil, nil, nil
    if drawn then
        spell._maskState, spell._maskOom, spell._maskRank, spell._maskAllSwept = state, oom, rank, allSwept
    else
        spell._maskState = nil
    end
    return drawn, rMx, rMy, rLift
end

-- update: SPELL_UPDATE_COOLDOWN's payload, scoped separately for each spell.
local Refresh
function Refresh(update, fresh)
    local db = ns.db
    local known = fresh and {} or looks.known
    local inWanted = fresh and {} or looks.inWanted
    local configured = db and db.holyCues ~= false and ns.sealClass == true
    local active = ns.ClassDisplaysOn(db)
    local playerKnows = ns.PlayerKnows
    local anyConfigured = false
    -- The game's answer for each spell, asked once a look (it cannot change within one).
    for i = 1, #SPELLS do
        local spell = SPELLS[i]
        local k = Known(spell, playerKnows) or false
        known[spell] = k
        local w = configured and db[spell.setting] ~= false and (spell.key == "hammer" or k ~= false)
        inWanted[spell] = active and w
        if w then anyConfigured = true end
    end
    -- Restoring the current row is not a new ready notification.
    local resuming = looks.paused
    looks.paused = not active and anyConfigured and listening
    local heard = Ensure(active and anyConfigured, not active and anyConfigured)
    if not heard then
        for i = 1, #SPELLS do inWanted[SPELLS[i]] = false end
    end
    local now = ns.Now()
    local s = Size()
    local anyCooling = false
    local cdAll, cdHit1, cdHit2, cdGcd = false, nil, nil, false
    if update then
        if update.parsed then
            cdAll, cdHit1, cdHit2, cdGcd = update.all, update.hit1, update.hit2, update.isGcd
        else
            cdAll, cdHit1, cdHit2, cdGcd = ParseCooldownUpdate(update.id, update.base, update.recovery)
        end
    end
    local ordered = OrderedSpells(fresh)
    local plan = fresh and {} or planBuf
    local visibleTotal = 0
    local nOrdered = #ordered
    if not fresh then
        for i = nOrdered + 1, #plan do plan[i] = nil end
    end
    local targetChecked, targetState = false, nil
    local creatureChecked, creatureOk, creatureKind = false, false, nil
    for i = 1, nOrdered do
        local spell = ordered[i]
        local spellKnown = known[spell]
        local id = spell.key == "hammer" and spell.ranks[1] or spellKnown or nil
        local rank = spellKnown or id or spell.ranks[1]
        local show, oom, stateUnknown = false, false, false
        local masked, kind, why
        local wantedNow = inWanted[spell]
        if wantedNow then
            if not targetChecked then
                targetChecked = true
                targetState = TargetHostileState()
            end
            if spell.key == "hammer" then
                show, oom, stateUnknown = HammerState(spell, targetState)
                if not show then why = stateUnknown and "unread" or "notLow" end
            else
                if not id then
                    why = "notKnown"
                elseif targetState ~= true then
                    why = "target:none"
                else
                    if not creatureChecked then
                        creatureChecked = true
                        local fn = _G.UnitCreatureType
                        if type(fn) == "function" then
                            local ok, _, k = pcall(fn, "target")
                            creatureOk, creatureKind = ok, k
                        end
                    end
                    show, masked, kind, why = TargetSuits(spell, id, creatureOk, creatureKind)
                end
                if show or masked then
                    local _, noPower, usableKnown = Usability(rank)
                    if not usableKnown then _, noPower, usableKnown = Usability(spell.name or Name(spell)) end
                    oom = (not usableKnown) or noPower
                end
            end
        end
        local scope
        if update then
            if cdAll or spell == cdHit1 or spell == cdHit2 then scope = "full"
            elseif cdGcd then scope = "gcd" end
        end
        local state
        if heard then state = Cooldown(spell, rank, scope, now) end
        if not wantedNow then
            why = (db and db[spell.setting] == false) and "option" or ((not spellKnown and spell.key ~= "hammer") and "notKnown"
                or (active and configured and (heard and "notWanted" or "events") or "class/off"))
        end
        spell.why, spell.state, spell.oom = why, state, oom
        -- What could not be drawn at this target takes no place in the row.
        local left = masked and spell.undrawn == targetRevision
        if left then masked = nil end
        if not (masked or left) then spell.native = nil end   -- why it was not drawn stays, for /hc check
        M.NoteSpell(spell, show)
        if wantedNow and spell.key == "hammer" and not spell.name then anyCooling = true end
        if show or (masked and state ~= nil) then visibleTotal = visibleTotal + 1 end
        local p = plan[i]
        if not p then p = {}; plan[i] = p end
        p.spell, p.rank, p.show, p.oom, p.stateUnknown = spell, rank, show, oom, stateUnknown
        p.masked, p.kind, p.state, p.scope = masked, kind, state, scope
    end
    -- The places in the row: the spells that surely stand in the middle, in the chosen order; those only the game's
    -- native display may show (an instance's creature type: Exorcism, Holy Wrath) at the row's ends, by turns left and
    -- right. Hammer of Wrath alone stands in the middle while the native ones stay hidden at a humanoid boss, and the
    -- row stays gapless at an undead one.
    local slotOf = fresh and {} or slotOfBuf
    if not fresh and next(slotOf) ~= nil then
        for k in pairs(slotOf) do slotOf[k] = nil end
    end
    if visibleTotal > 0 then
        local sure = fresh and {} or sureBuf
        local maskedList = fresh and {} or maskedBuf
        local nSure, nMasked = 0, 0
        for i = 1, nOrdered do
            local p = plan[i]
            if p.show then nSure = nSure + 1; sure[nSure] = i
            elseif p.masked and p.state ~= nil then nMasked = nMasked + 1; maskedList[nMasked] = i end
        end
        if nMasked == 0 then
            for k = 1, nSure do slotOf[sure[k]] = k end
        else
            local left = fresh and {} or leftBuf
            local right = fresh and {} or rightBuf
            local nLeft, nRight = 0, 0
            for k = 1, nMasked do
                local i = maskedList[k]
                if k % 2 == 1 then nLeft = nLeft + 1; left[nLeft] = i else nRight = nRight + 1; right[nRight] = i end
            end
            local n = 0
            for k = nLeft, 1, -1 do n = n + 1; slotOf[left[k]] = n end
            for k = 1, nSure do n = n + 1; slotOf[sure[k]] = n end
            for k = 1, nRight do n = n + 1; slotOf[right[k]] = n end
        end
    end
    M.slotOf = slotOf
    local scale, dockMode, freeAnchor, rowMx, rowMy, rowLift, physH
    local hasRowPlace = false
    if visibleTotal > 0 then
        scale = ns.TwistScale()
        local S = ns.Specs
        dockMode = S and S.SideDockMode and S.SideDockMode("holySpellsDock") or "balanced"
        if dockMode == "free" and ns.Prot and ns.Prot.holyAnchor and S and S.AnchorFrame then
            freeAnchor = S.AnchorFrame(ns.Prot.holyAnchor)
        end
    end
    local slotIdx = 0
    local bandFirst, bandLast, firstSlot, lastSlot, banded = nil, nil, nil, nil, 0
    local undrawn = false
    for i = 1, nOrdered do
        local p = plan[i]
        local spell, rank, show, oom, stateUnknown = p.spell, p.rank, p.show, p.oom, p.stateUnknown
        local masked, kind, state, scope = p.masked, p.kind, p.state, p.scope
        local tile = spell.tile
        if show and not tile then tile = Build(spell) end
        if masked then
            local side, offset, yOff = SlotPos(slotOf[i] or (slotIdx + 1), visibleTotal, s, dockMode)
            local ok, drawn, rMx, rMy, rLift = pcall(MaskedSpell, spell, kind, rank, state, oom, now, scope ~= nil,
                s, side, offset, yOff, scale, freeAnchor, rowMx, rowMy, rowLift)
            if ok and rMx ~= nil then hasRowPlace, rowMx, rowMy, rowLift = true, rMx, rMy, rLift end
            spell.native = ok and (drawn and "drawn" or "hidden") or ("refused:" .. tostring(drawn):sub(1, 20))
            if ok and drawn then
                slotIdx = slotIdx + 1
                if state ~= "ready" then anyCooling = true end
            else
                if spell.mask then ns.CreatureDisplay.Hide(spell.mask) end
                if state ~= nil then undrawn, spell.undrawn = true, targetRevision end
            end
        elseif spell.mask then
            ns.CreatureDisplay.Hide(spell.mask)
            spell._maskState = nil
            if spell._maskSwept then
                spell._maskSwept = nil
                local list = spell.mask.cellList
                if list then
                    for j = 1, #list do
                        local face = list[j].cell
                        if face then face.hpSwept, face.hpSweptTry = false, nil end
                    end
                else
                    for _, face in pairs(spell.mask.cells) do face.hpSwept, face.hpSweptTry = false, nil end
                end
            end
        end
        if tile then
            local ready = false
            if state == "ready" then
                if rawget(tile, "hpSweepActive") == true and tile.cooldown then
                    tile.hpSweepActive = false
                    pcall(tile.cooldown.Clear, tile.cooldown)
                end
                tile.hpSwept, tile.hpSweptTry = false, nil
            end
            if show then
                slotIdx = slotIdx + 1
                local side, offset, yOff = SlotPos(slotOf[i] or slotIdx, visibleTotal, s, dockMode)
                ready = state == "ready" and not oom
                if not ready then anyCooling = true end
                if side ~= "free" and not hasRowPlace then
                    hasRowPlace = true
                    rowMx, rowMy, rowLift = M.RowPlace()
                end
                Place(tile, s, side, offset, yOff, scale, freeAnchor, rowMx, rowMy, rowLift)
                if physH == nil then physH = PhysicalHeight() end
                Inset(tile, physH)
                local slot = slotOf[i] or slotIdx
                banded = banded + 1
                if not firstSlot or slot < firstSlot then firstSlot, bandFirst = slot, tile end
                if not lastSlot or slot > lastSlot then lastSlot, bandLast = slot, tile end
                if tile.hpReady ~= ready then
                    Look(tile, ready)
                    tile.hpSwept, tile.hpSweptTry = false, nil
                end
                if state ~= "ready" then
                    Sweep(tile, rank, now, scope ~= nil)
                end
            end
            -- Hammer of Wrath's sound (sndHammer, off unless chosen) as it comes up ready, and again as it
            -- is ready after its cooldown or missing mana; not while it stays ready, and not for a moment it
            -- could not be told (state nil or unreadable target/usability), which only dims/hides it.
            local readyNow = show and ready
            if spell.key == "hammer" and readyNow and not spell.wasReady and not resuming
                and db.sndHammer and db.sndHammer ~= "none" then
                ns.PlaySoundKey(db.sndHammer)
            end
            if readyNow then spell.wasReady = true
            elseif not stateUnknown and (not show or state ~= nil or oom) then spell.wasReady = false end
            if show then
                if not tile:IsShown() then tile:Show() end
            else
                if tile:IsShown() then tile:Hide() end
                tile.hpReady = nil
                if rawget(tile, "hpSweepActive") == true and tile.cooldown then
                    tile.hpSweepActive = false
                    pcall(tile.cooldown.Clear, tile.cooldown)
                end
                tile.hpSwept, tile.hpSweptTry = false, nil
            end
        end
    end
    if undrawn then return Refresh(nil, fresh) end   -- once: it is left out now
    if banded > 0 or band.host then SpanBand(bandFirst, bandLast, banded, scale) end
    if ns.MeleeRange and ns.MeleeRange.Place then
        if hasRowPlace then ns.MeleeRange.Place(rowMx, rowMy, rowLift, scale)
        else ns.MeleeRange.Place() end
    end
    if M.PlaceUnlockSample then M.PlaceUnlockSample() end
    if anyCooling then Tick() end
end

-- A look's own tables, used again by the next one; a look started while one runs (Ensure can start
-- one) takes new ones. A look that breaks off hands its error on as it was.
function M.Update(update)
    local fresh = depth > 0
    depth = depth + 1
    local ok, err = pcall(Refresh, update, fresh)
    depth = depth - 1
    if not ok then error(err, 0) end
end

-- /hc check. Per spell: on/off with why, the cooldown as told (ready, cooling, gcd, or
-- unread), mana, the native display where the target's type is only the game's to draw. No amount, no name,
-- never the creature type itself.
local recent, recentNext = {}, 1
local function Note(what)
    local slot = recent[recentNext]
    if not slot then slot = {}; recent[recentNext] = slot end
    slot.at, slot.what = ns.Now(), tostring(what):sub(1, 40)
    recentNext = recentNext % 8 + 1
end
-- A spell's decision, only as it changes (a look runs four times a second while one cools).
function M.NoteSpell(spell, show)
    local sShow = show == true
    local sState = sShow and (spell.state or "unread") or false
    local sOom = sShow and (spell.oom == true) or false
    local sWhy = not sShow and (spell.why or "?") or false
    if spell._nShow == sShow and spell._nState == sState and spell._nOom == sOom and spell._nWhy == sWhy then return end
    spell._nShow, spell._nState, spell._nOom, spell._nWhy = sShow, sState, sOom, sWhy
    local word = spell.key .. (sShow and (" shown " .. tostring(sState) .. (sOom and "/oom" or ""))
        or (" silent " .. tostring(sWhy)))
    if spell.noted ~= word then spell.noted = word; Note(word) end
end
function M.Fault(where, err)
    local msg = ns.ErrorText and ns.ErrorText(err) or (Plain(err) and tostring(err) or "?")
    local text = where .. ": " .. msg
    if ns.NoteError then ns.NoteError("hammer " .. where, err)
    elseif ns.Specs then ns.Specs.lastError = text:sub(1, 70) end
    M.error = text:sub(1, 70)
end

-- The holy row's samples while unlocked (M.SetUnlocked, below), one per set of spells switched on, and the one shown.
local unlockSamples, unlockShown = {}, nil

function M.CheckLines()
    local out, db = {}, ns.db or {}
    -- Plain lines, no "SP " and no wrapping: /hc check (Events.lua) wraps each under this piece's name; a line's
    -- own label names its part.
    local function Line(label, parts)
        out[#out + 1] = (label and (label .. ": ") or "") .. table.concat(parts, " ")
    end
    local _, hostName = Host()
    local head = { "class=" .. (ns.sealClass == true and "paladin" or (ns.sealClass == false and "other" or "unread")),
        "events=" .. (listening and "heard" or (stalled and "stalled" or (pending and "pending" or "none"))),
        "host=" .. hostName, "holyCues=" .. (ns.HolyCuesOn(db) and "on" or "off"), "sound=" .. ((db.sndHammer and db.sndHammer ~= "none") and "on" or "off") }
    Line(nil, head)
    -- Where the holy row and the pull reminder stand (over the main place, the same in every spec), in the
    -- tiles' units from the screen's middle; the mode (free: their own anchor).
    local okP, mx, my, lift = pcall(M.RowPlace, true)
    if okP then
        local hx, hy = M.HintPlace(true)
        Line("place", { ("row=%d,%d"):format(math.floor(mx + 0.5), math.floor(my + lift + 0.5)),
            ("hint=%d,%d"):format(math.floor(hx + 0.5), math.floor(hy + 0.5)),
            "mode=" .. tostring(ns.Specs and ns.Specs.SideDockMode and ns.Specs.SideDockMode("holySpellsDock") or "?"),
            "unlockSample=" .. tostring(unlockShown ~= nil and unlockShown:IsShown() == true) })
    end
    -- The row's band under the spells that surely stand, their highlight the rim, their sweep's figure the
    -- game's alone (noCooldownCount), a waiting spell drained to 0.56.
    local cdv2, rims = 0, 0
    for _, spell in ipairs(SPELLS) do
        local tile = spell.tile
        if tile and tile.cooldown and rawget(tile.cooldown, "noCooldownCount") then cdv2 = cdv2 + 1 end
        if tile and rawget(tile, "rim") then rims = rims + 1 end
    end
    Line("look", { "band=" .. (band.band and (band.n > 0 and ("span" .. band.n) or "off") or (band.host and "noUI" or "none")),
        "rim=" .. rims, "cdFigure=" .. cdv2, "wait=" .. WAIT_SHADE })
    for _, spell in ipairs(SPELLS) do
        local known = Known(spell)
        local parts = { "opt=" .. (db[spell.setting] ~= false and "on" or "off"), "rank=" .. tostring(known or "-"),
            "shown=" .. tostring((spell.tile and spell.tile:IsShown() == true) or (spell.mask and spell.mask.frame and spell.mask.frame:IsShown() == true) or false),
            "why=" .. tostring(spell.why or "-"), "cd=" .. tostring(spell.state or "unread") .. "/" .. tostring(spell.cd or "-"),
            "oom=" .. tostring(spell.oom == true), "lit=" .. tostring(spell.tile ~= nil and spell.tile.hpReady == true) }
        if spell.castAt then parts[#parts + 1] = string.format("cast=%.0fs", math.min(9999, ns.Now() - spell.castAt)) end
        if spell.unknownCastAt then parts[#parts + 1] = "unidentifiedCast" end
        if spell.native then parts[#parts + 1] = "native=" .. spell.native end
        Line(spell.key, parts)
    end
    if M.error then Line("error", { M.error }) end
    local list = {}
    for i = 0, 7 do
        local e = recent[((recentNext - 1 - i - 1) % 8) + 1]
        if e then list[#list + 1] = string.format("%.0fs:%s;", math.min(9999, ns.Now() - e.at), e.what) end
    end
    if #list > 0 then Line("last", list) end
    return out
end

-- The successful own cast confirms cooling even if its separate cooldown event has not arrived.
-- Hammer of Wrath's cast is also told by Events.lua; duplicate delivery is harmless.
function M.OnCast(key)
    if not ns.ClassDisplaysOn() then return end
    local spell = byKey[key or "hammer"]
    if not spell then return end
    spell.castAt, spell.cd, spell.castPending, spell.unknownCastAt = ns.Now(), "cooling", true, nil
    M.Update()
end

-- The width of the group as a sample shows it: the spells switched on.
function M.SampleWidth()
    if not ns.HolyCuesOn() then return 0 end
    local db = ns.db or {}
    local n = 0
    for i = 1, #SPELLS do if db[SPELLS[i].setting] ~= false then n = n + 1 end end
    if n == 0 then return 0 end
    return n * Size() + (n - 1) * SPACING
end

-- Whether a real spell of the group stands now: then the preview leaves its own out.
function M.Showing()
    for i = 1, #SPELLS do
        local spell = SPELLS[i]
        if spell.tile and spell.tile:IsShown() then return true end
        if spell.mask and spell.mask.frame and spell.mask.frame:IsShown() then return true end
    end
    return false
end

-- A sample group's edges for the scale it stands at now (Twist.lua, after scaling its preview or the
-- unlocked tile): the edge stays a whole pixel there.
function M.Refit(group)
    if not group then return end
    local physH
    for i = 1, #SPELLS do
        local tile = rawget(group, SPELLS[i].key)
        if type(tile) == "table" and rawget(tile, "icon") then
            if physH == nil then physH = PhysicalHeight() end
            Inset(tile, physH)
        end
    end
end

-- The group as plain frames, for the preview and the unlocked tile: Hammer of Wrath ready, Exorcism
-- cooling down, Holy Wrath ready; the spells switched off left out. Hidden until shown.
function M.SampleKey()
    local db, key = ns.db or {}, 0
    for _, spell in ipairs(SPELLS) do key = key * 2 + (db[spell.setting] ~= false and 1 or 0) end
    return key
end

function M.Sample(parent)
    local db = ns.db or {}
    local group = CreateFrame("Frame", nil, parent)
    local s = Size()
    local x, n = 0, 0
    for _, spell in ipairs(SPELLS) do
        if db[spell.setting] ~= false then
            local tile = CreateFrame("Frame", nil, group)
            Face(tile, spell)
            tile:SetSize(s, s)
            tile:SetPoint("LEFT", group, "LEFT", x, 0)
            Inset(tile)
            local ready = spell.key ~= "exorcism"
            Look(tile, ready)
            if not ready and tile.cooldown then pcall(tile.cooldown.SetCooldown, tile.cooldown, GetTime() - 5, 15) end
            tile:Show()
            group[spell.key] = tile
            x, n = x + s + SPACING, n + 1
        end
    end
    group:SetSize(math.max(1, x - SPACING), s)
    -- On its band, as in a fight.
    if n > 0 and ns.UI and ns.UI.Band then
        local first, last
        for _, spell in ipairs(SPELLS) do
            local tile = rawget(group, spell.key)
            if tile then first = first or tile; last = tile end
        end
        group.band = ns.UI.Band(group, { plain = true })
        group.band:Span(first, last)
    end
    -- Its edges again whenever it shows: the frame around it may take its scale only after this.
    group:SetScript("OnShow", M.Refit)
    group.count, group.hpWidth = n, n > 0 and x - SPACING or 0
    group:Hide()
    return group
end

-- One sample for both positions. The free mover owns the border when the row is detached.
local function PlaceUnlockSample()
    local holder = unlockShown
    if not holder then return end
    holder:SetScale(ns.TwistScale())
    holder:ClearAllPoints()
    local a = ns.Prot and ns.Prot.holyAnchor
    if a and ns.Specs.SideDockMode(a) == "free" then
        holder:SetPoint("CENTER", ns.Specs.AnchorFrame(a), "CENTER", 0, 0)
    else
        local mx, my, lift = M.RowPlace()
        holder:SetPoint("BOTTOM", UIParent, "CENTER", mx, my + lift)
    end
    if holder.group then M.Refit(holder.group) end
end
function M.SetUnlocked(unlock)
    local specs = ns.Specs
    local free = specs and specs.SideDockMode and specs.SideDockMode("holySpellsDock") == "free"
    local show = unlock == true and ns.sealClass == true and M.SampleWidth() > 0
    local key = M.SampleKey()
    for k, holder in pairs(unlockSamples) do
        if not (show and k == key) then
            if holder.chromeFrame then holder.chromeFrame:Hide() end
            holder:Hide()
        end
    end
    unlockShown = nil
    if not show then return end
    local holder = unlockSamples[key]
    if not holder then
        holder = CreateFrame("Frame", nil, UIParent)
        holder:SetFrameStrata("DIALOG")
        holder.group = M.Sample(holder)
        holder:SetSize(math.max(1, holder.group.hpWidth or 1), Size())
        holder.group:SetPoint("BOTTOM", holder, "BOTTOM", 0, 0)
        holder.group:Show()
        if ns.UI and ns.UI.MoverChrome then
            local cf = CreateFrame("Frame", nil, holder)
            cf:SetAllPoints(holder)
            cf:SetFrameLevel(holder:GetFrameLevel() + 4)
            cf:EnableMouse(true)
            holder.chromeFrame = cf
            holder.chrome = ns.UI.MoverChrome(cf, {
                label = (ns.L and ns.L.ANCHOR_SIDE_HOLY) or "Holy spells",
                color = ns.UI.MOVER_EDGE,
                tabSide = "above",
                tip = ns.L and ns.L.MOVER_DOCKED_TIP,
            })
        end
        unlockSamples[key] = holder
    end
    unlockShown = holder
    local a = ns.Prot and ns.Prot.holyAnchor
    if a then
        a.sideTarget, a.sideChrome = holder, holder.chrome
        if not a.linkedPos then
            a.linkedPos = function()
                local mx, my, lift = M.RowPlace()
                local scale = ns.TwistScale()
                return mx * scale, (my + lift + Size() / 2) * scale
            end
        end
        a.w = holder.group.hpWidth
        if a.frame then a.frame:SetWidth(a.w) end
    end
    if holder.chromeFrame then
        local showChrome = ns.unlocked == true and not free
        holder.chromeFrame:SetShown(showChrome)
        holder.chromeFrame:EnableMouse(showChrome)
    end
    PlaceUnlockSample()
    holder:Show()
    if ns.unlocked == true and ns.UI and ns.UI.LayMoverTabs then pcall(ns.UI.LayMoverTabs) end
end
M.PlaceUnlockSample = PlaceUnlockSample
-- The attached sample alone has its own hit area. Detached, the anchor handles all input.
M.UnlockSample = function()
    if unlockShown and unlockShown.chromeFrame and unlockShown.chromeFrame:IsShown() then return unlockShown end
end

M.GAP = GAP
M.SPELLS = SPELLS

-- Subtle out-of-melee-range indicator for melee classes in combat.
-- Uses C_Spell.IsSpellInRange with each class's 5-yard melee abilities (plain in combat on Forever,
-- verified in client for Exorcism above). Nil or secret answers stay quiet rather than guessing.
do
    local R = {}
    ns.MeleeRange = R

    local RANGE_TICK = 0.15
    -- A notice (UI.Notice) in amber, the signal for a situation (knapp): 24 high, the key line, obsidian,
    -- an amber edge of 3, the weapon's icon 16 in its box of 18, the word 14 light amber; as wide as its text. It does
    -- not breathe; as it comes, a pop and two pulses of the edge.
    local PILL_H = ns.UI and ns.UI.NOTICE and ns.UI.NOTICE.H or 24
    local PILL_TONE = "amber"
    local TOK_C, TOK_S = ns.UI and ns.UI.COLOR, ns.UI and ns.UI.SIGNAL   -- the tokens; literals only without UI.lua
    local BG = TOK_C and TOK_C.ink or { 0.055, 0.067, 0.086 }
    local ACCENT = TOK_S and TOK_S.amber.line or { 0.961, 0.620, 0.141 }
    local LABEL_COLOR = TOK_S and TOK_S.amber.text or { 1.000, 0.780, 0.302 }

    -- 5-yard melee abilities per class (base IDs resolved via GetSpellName, with ID fallback).
    -- Paladin includes rank 6 (5569), rank 7 (10332) and rank 8 (10333) in case a client checks rank-specific IDs.
    local MELEE_SPELLS = {
        PALADIN = { 5569, 10332, 10333, 35395 },
        WARRIOR = { 23881, 12294, 7386, 1715, 772, 78 },
        ROGUE   = { 1752, 1766, 53, 1329 },
        SHAMAN  = { 17364 },
        DRUID   = { 33876, 33878, 1082, 6807, 1822, 5211 },
        HUNTER  = { 2974, 2973 },
    }
    local AUTO_ATTACK = 6603
    local swungInCombat, pendingSwingAt = false, nil
    local pill
    local rTicking, inFight, unlocked, dragging = false, false, false, false
    local nameCache, nameCacheApi = {}, nil

    local function SpellNameOf(id)
        local get = C_Spell and C_Spell.GetSpellName
        if type(get) ~= "function" then return nil end
        if get ~= nameCacheApi then nameCache, nameCacheApi = {}, get end
        local cached = nameCache[id]
        if cached then return cached end
        local ok, found = pcall(get, id)
        if ok and Plain(found) and type(found) == "string" and found ~= "" then
            nameCache[id] = found
            return found
        end
        return nil
    end

    local function QuerySpell(id, inRangeFn)
        inRangeFn = inRangeFn or (C_Spell and C_Spell.IsSpellInRange)
        if not inRangeFn then return nil, nil end
        local name = SpellNameOf(id)
        if name then
            local ok, inRange = pcall(inRangeFn, name, "target")
            if ok and Plain(inRange) then
                if inRange == true or inRange == 1 then return true, name end
                if inRange == false or inRange == 0 then return false, name end
            end
        end
        local ok, inRange = pcall(inRangeFn, id, "target")
        if ok and Plain(inRange) then
            if inRange == true or inRange == 1 then return true, id end
            if inRange == false or inRange == 0 then return false, id end
        end
        return nil, nil
    end

    local function QueryArg(arg, inRangeFn)
        local ok, inRange = pcall(inRangeFn, arg, "target")
        if ok and Plain(inRange) then
            if inRange == true or inRange == 1 then return true end
            if inRange == false or inRange == 0 then return false end
        end
        return nil
    end

    local function InCombatNow()
        if inFight then return true end
        if Locked() then return true end
        return Plainly(_G.UnitAffectingCombat, "player") == true
    end

    local lastPlainClass
    local function CurrentClass()
        local specs = ns.Specs
        local class = inFight and specs and specs.inCombat and specs.class
        if not class then class = ns.PlayerClass and ns.PlayerClass() end
        if class then lastPlainClass = class end
        return class or lastPlainClass
    end

    function R.Supported()
        local class = CurrentClass()
        return class ~= nil and MELEE_SPELLS[class] ~= nil
    end

    -- Whether the player's spec fights in melee, by its talents (Specs.lua, S.SPECS): false for a Holy paladin, an
    -- Elemental or Restoration shaman, a Balance or Restoration druid, a Beast Mastery or Marksmanship hunter, while
    -- none of the class's melee talents is learned; true where nothing can be read. Unlocked, only a melee spec sees
    -- the cue's sample (unlocked, what this spec would show).
    local CASTER_TALENTS = {
        PALADIN = { "holyShock", "infusionOfLight", "lightsVigil" },
        SHAMAN = { "lightningMastery", "elementalFocus", "riptide", "manaTideTotem" },
        DRUID = { "eclipse", "moonkinForm", "wildGrowth", "swiftmend" },
        HUNTER = { "summonHawk", "sniperShot" },
    }
    local MELEE_TALENTS = {
        PALADIN = { "holyShield", "championOfTheLight", "vengeance", "sacredArbiter", "sealOfCommand" },   -- plus Unsealed Wrath (ns.wrathKnown)
        SHAMAN = { "maelstromWeapon", "stormstrike" },
        DRUID = { "lacerate", "primalBite", "shiftingPower", "omenOfClarity" },
    }   -- HUNTER: HunterMelee below
    -- As Hunter.lua's weave tile tells it (WeaveWhy): Expose Prey without Lacerating Strikes is the Survival turret,
    -- which never swings (wowsims sv.siml), unless weaving is switched on by hand. Unread counts as melee.
    local function HunterMelee(S)
        if ns.db and ns.db.hunterWeave == "on" then return true end
        if S.Has("striderKick") then return true end
        if S.Has("exposePrey") then return not (S.Talent and S.Talent("laceratingStrikes") == false) end
        return nil
    end
    local specCacheClass, specCacheGen, specCacheWrath, specCacheWeave, specCacheVal
    function R.MeleeSpec(class)
        class = class or CurrentClass()
        local S = ns.Specs
        local casters = class and CASTER_TALENTS[class]
        if not (casters and S and S.Has) then return true end
        local pGen = S.profileGen
        local weave = ns.db and ns.db.hunterWeave
        if inFight and Locked() and specCacheClass == class and specCacheGen == pGen and specCacheWrath == ns.wrathKnown
            and specCacheWeave == weave then
            return specCacheVal
        end
        local res = true
        local hunter
        if class == "HUNTER" then hunter = HunterMelee(S) end
        if hunter ~= nil then
            res = hunter
        elseif class == "PALADIN" and ns.wrathKnown == true then
            res = true
        else
            local found = false
            local melees = MELEE_TALENTS[class]
            if melees then
                for i = 1, #melees do if S.Has(melees[i]) then found = true; break end end
            end
            if not found then
                for i = 1, #casters do if S.Has(casters[i]) then res = false; break end end
            end
        end
        if inFight and Locked() then
            specCacheClass, specCacheGen, specCacheWrath, specCacheWeave, specCacheVal = class, pGen, ns.wrathKnown, weave, res
        end
        return res
    end

    local rCheck = { why = "ooc", spell = nil }
    local lastGoodSpell, lastGoodClass, lastGoodArg, lastGoodApi

    local function OutOfMelee(class)
        if not TargetHostileAlive() then rCheck.why, rCheck.spell = "noTarget", nil; return false end
        if ns.db and ns.db.meleeRangePvpOff == true and ns.Specs and ns.Specs.InPvP and ns.Specs.InPvP() == true then
            rCheck.why, rCheck.spell = "pvp", nil
            return false
        end
        class = class or CurrentClass()
        if ns.db.meleeRange == "auto" and class ~= "WARRIOR" and class ~= "ROGUE" and not swungInCombat then
            local current = C_Spell and C_Spell.IsCurrentSpell or _G.IsCurrentSpell
            local attacking = Plainly(current, AUTO_ATTACK)
            if attacking ~= true and attacking ~= 1 then rCheck.why, rCheck.spell = "noSwing", nil; return false end
        end
        local list = class and MELEE_SPELLS[class]
        if not list then rCheck.why, rCheck.spell = "noList", nil; return false end
        local inRangeFn = C_Spell and C_Spell.IsSpellInRange
        if not inRangeFn then rCheck.why, rCheck.spell = "unread", nil; return false end
        if lastGoodApi ~= inRangeFn then
            lastGoodApi, lastGoodArg = inRangeFn, nil
        end
        -- Fast path: test the last spell that answered on this class (1 pcall in steady combat instead of 4+).
        if lastGoodClass == class and lastGoodSpell then
            local fast
            if lastGoodArg ~= nil then
                fast = QueryArg(lastGoodArg, inRangeFn)
                if fast == nil then lastGoodArg = nil end
            end
            if fast == nil then
                local arg
                fast, arg = QuerySpell(lastGoodSpell, inRangeFn)
                if fast ~= nil then lastGoodArg = arg end
            end
            if fast == true then
                rCheck.why, rCheck.spell = "inRange", lastGoodSpell
                return false
            end
            if fast == false then
                if lastGoodSpell == AUTO_ATTACK then
                    rCheck.why, rCheck.spell = "outOfRange", AUTO_ATTACK
                    return true
                end
                local hitSpell = lastGoodSpell
                for i = 1, #list do
                    local sid = list[i]
                    if sid ~= lastGoodSpell then
                        local inside, arg = QuerySpell(sid, inRangeFn)
                        if inside == true then
                            lastGoodClass, lastGoodSpell, lastGoodArg = class, sid, arg
                            rCheck.why, rCheck.spell = "inRange", sid
                            return false
                        end
                    end
                end
                rCheck.why, rCheck.spell = "outOfRange", hitSpell
                return true
            end
        end
        local auto, autoArg = QuerySpell(AUTO_ATTACK, inRangeFn)
        if auto ~= nil then
            lastGoodClass, lastGoodSpell, lastGoodArg = class, AUTO_ATTACK, autoArg
            rCheck.why, rCheck.spell = auto and "inRange" or "outOfRange", AUTO_ATTACK
            return not auto
        end
        local out, hitSpell, hitArg = false, nil, nil
        for i = 1, #list do
            local sid = list[i]
            if sid ~= lastGoodSpell or lastGoodClass ~= class then
                local inside, arg = QuerySpell(sid, inRangeFn)
                if inside == true then
                    lastGoodClass, lastGoodSpell, lastGoodArg = class, sid, arg
                    rCheck.why, rCheck.spell = "inRange", sid
                    return false
                end
                if inside == false and not out then out, hitSpell, hitArg = true, sid, arg end
            end
        end
        if out and hitSpell then lastGoodClass, lastGoodSpell, lastGoodArg = class, hitSpell, hitArg end
        rCheck.why, rCheck.spell = out and "outOfRange" or "unread", hitSpell
        return out
    end

    local function RangeWanted()
        local db = ns.db
        return db ~= nil and db.combatWarnings ~= false and db.meleeRange ~= "off" and R.Supported()
    end

    local function PlacePill(rowMx, rowMy, rowLift, twistScale)
        if not pill or dragging then return end
        local db = ns.db
        local defX = ns.DEFAULTS and ns.DEFAULTS.rx or 0
        local defY = ns.DEFAULTS and ns.DEFAULTS.ry or -90
        local rx = (db and tonumber(db.rx)) or defX
        local ry = (db and tonumber(db.ry)) or defY
        local scale = twistScale
        if ns.LayoutAuto("rx", "ry", "meleeRange") then
            scale = scale or ns.TwistScale()
            ry = math.ceil((ns.LayoutY(scale) + 100) * scale)
        end
        if db and rx == defX and (ns.sealClass == true or CurrentClass() == "PALADIN") then
            if ry == defY and ns.Twist and ns.Twist.Size and ns.Twist.SampleExtent then
                local twistOn = ns.TwistOn and ns.TwistOn() or (ns.TwistOn == nil and db.twist ~= false and db.twist ~= "off")
                if twistOn then
                    local tw, th = ns.Twist.Size()
                    local extL, extR, extTop, extBot = ns.Twist.SampleExtent("ready", true)
                    scale = scale or (ns.TwistScale and ns.TwistScale() or 1)
                    local units = ns.TwistUnits
                    local tx, ty = tonumber(db.tx) or 0, tonumber(db.ty) or -190
                    if ns.Specs then tx, ty = ns.Specs.MainPlace("PALADIN") end
                    local cx = (units and units(tx) or tx) * scale
                    local cy = (units and units(ty) or ty) * scale
                    local left = cx - ((tw or 0) / 2 + (extL or 0)) * scale
                    local right = cx + ((tw or 0) / 2 + (extR or 0)) * scale
                    local bottom = cy - ((th or 0) / 2 + (extBot or 0)) * scale
                    local top = cy + ((th or 0) / 2 + (extTop or 0)) * scale
                    local pillW = pill.w or 96
                    if rx + pillW / 2 > left - 7 and rx - pillW / 2 < right + 7
                        and ry + PILL_H / 2 > bottom - 7 and ry - PILL_H / 2 < top + 7 then
                        ry = math.ceil(top + PILL_H / 2 + 7)
                    end
                end
            end
            -- Nor on a paladin's holy row over the main place, whichever spec: over it where they would meet.
            if M.RowPlace then
                scale = scale or (ns.TwistScale and ns.TwistScale() or 1)
                local mx, my, lift = rowMx, rowMy, rowLift
                if mx == nil then mx, my, lift = M.RowPlace() end
                local half = M.RowWidth(M.ROW_MAX) / 2
                local rowBot, rowTop = (my + lift) * scale, (my + lift + Size()) * scale
                local pillW = pill.w or 96
                if rx + pillW / 2 > (mx - half) * scale - 7 and rx - pillW / 2 < (mx + half) * scale + 7
                    and ry + PILL_H / 2 > rowBot - 7 and ry - PILL_H / 2 < rowTop + 7 then
                    ry = math.ceil(rowTop + PILL_H / 2 + 7)
                end
            end
        end
        local ws = ns.WarningScale and ns.WarningScale() or 1
        if db and db.layoutV3 and ns.LayoutAuto("rx", "ry", "meleeRange") and pill.w and pill.w > 0 then
            -- The automatic tank and gear columns start 145 units either side.
            ws = math.min(ws, 2 * (145 * ns.GlobalScale() - 4) / pill.w)
            local width = UIParent and UIParent:GetWidth()
            if ns.Plain and ns.Plain(width) and type(width) == "number" and width >= 480 then
                ws = math.min(ws, math.max(0.5, (width / 2 - 4) / (221 + 176)))
            end
            -- Grown by the warnings' size it still stands over a paladin's holy row.
            if CurrentClass() == "PALADIN" and M.RowPlace then
                local rs = scale or (ns.TwistScale and ns.TwistScale() or 1)
                local mx, my, lift = M.RowPlace()
                local half, foot, top = M.RowWidth(M.ROW_MAX) / 2, (my + lift) * rs, (my + lift + Size()) * rs
                local halfW, halfH = pill.w * ws / 2, PILL_H * ws / 2
                if rx + halfW > (mx - half) * rs - 4 and rx - halfW < (mx + half) * rs + 4 and ry + halfH > foot and ry - halfH < top + 4 then
                    ry = math.ceil(top + halfH + 4)
                end
            end
            -- Keep OUT OF MELEE clear of active class chips above tall multi-tile stacks (e.g. Fury-Prot + NO REND).
            local sp, cls = ns.Specs, CurrentClass()
            if sp and sp.chipAnchors and sp.chipAnchors[cls] and sp.AnchorPlace then
                local halfW, halfH = pill.w * ws / 2, PILL_H * ws / 2
                for _, ch in ipairs(sp.chipAnchors[cls]) do
                    local a = ch.anchor
                    if a and (not a.enabled or a.enabled()) then
                        local ax, ay, adrop = sp.AnchorPlace(a)
                        local as = sp.AnchorScale and sp.AnchorScale(a) or (scale or 1)
                        local cx, cy = ax * as, (ay - (adrop or 0)) * as
                        local cw, chH = (a.w or ch.w or 82) * as / 2, (a.h or ch.h or 18) * as / 2
                        if rx + halfW > cx - cw - 6 and rx - halfW < cx + cw + 6
                            and ry + halfH > cy - chH - 6 and ry - halfH < cy + chH + 6 then
                            ry = math.ceil(cy + chH + halfH + 6)
                        end
                    end
                end
            end
            -- A Survival hunter can see the countdown and range notice together.
            if ns.Specs and ns.Specs.class == "HUNTER" then ry = math.min(ry, -math.ceil(PILL_H * ws / 2 + 6)) end
        end
        if pill.rx == rx and pill.ry == ry and pill.wScale == ws then return end
        pill.rx, pill.ry, pill.wScale = rx, ry, ws
        pill:SetScale(ws)
        pill:ClearAllPoints()
        pill:SetPoint("CENTER", UIParent, "CENTER", rx / ws, ry / ws)
    end

    -- The pill's icon: the main hand's weapon, as the game's Attack button shows it (Extra.lua, Icon). Attack's own icon
    -- (6603) is Forever's placeholder TEMP (SpellMisc build 1.60.1.70959), so it is never used. No weapon: no icon in a
    -- fight; unlocked, the class's first melee strike (MELEE_SPELLS) stands in so the mover shows a real game icon.
    local function ItemIcon(id)
        local specs = ns.Specs
        if specs and specs.ItemTexture then return (specs.ItemTexture(id)) end
        local ok, tex = Call(C_Item and C_Item.GetItemIconByID, id)
        return (ok and tex ~= nil and Plain(tex)) and tex or nil
    end
    local function SpellIcon(id)
        local ok, tex = Call(C_Spell and C_Spell.GetSpellTexture, id)
        return (ok and tex ~= nil and Plain(tex)) and tex or nil
    end
    local iconWhy = "-"
    local function MeleeIconTex()
        local id = Plainly(_G.GetInventoryItemID, "player", 16)
        if type(id) == "number" then
            local tex = ItemIcon(id)
            if tex then iconWhy = "weapon"; return tex end
            iconWhy = "weapon:noTexture"
        else
            iconWhy = "noWeapon"
        end
        if unlocked then
            local list = MELEE_SPELLS[CurrentClass() or ""]
            if list then
                for i = 1, #list do
                    local tex = SpellIcon(list[i])
                    if tex then iconWhy = iconWhy .. ":sample"; return tex end
                end
            end
        end
        local specs = ns.Specs
        if specs and specs.IconMiss and iconWhy:find("^weapon:") then specs.IconMiss("meleeRange:weapon", iconWhy) end
        return nil
    end

    local function FitPill()
        if not pill then return end
        local text = (ns.L and ns.L.OUT_OF_MELEE) or "OUT OF MELEE"
        -- Asked anew each time the pill is fitted (shown, or unlocked): a swapped weapon brings its own icon.
        local tex = MeleeIconTex()
        local texState = tex or false
        -- The font actually drawn is part of the key: a font that loads late (a fresh start) widens the word, and the
        -- notice follows without a /reload. A width not yet measurable (0) is fitted again next time.
        local okF, actualFont, actualSize = pcall(pill.label.GetFont, pill.label)
        local hasFont = okF and Plain(actualFont) and type(actualFont) == "string" and actualFont ~= ""
            and Plain(actualSize) and type(actualSize) == "number"
        if hasFont and pill.fontPath == actualFont and pill.fontSize == actualSize
            and pill.textKey == text and pill.iconTexApplied == texState then return end
        local w, measured
        if pill.SetNotice then
            w = pill:SetNotice(text, nil, PILL_TONE, tex)
        else
            -- Without UI.lua (an update without a restart): the word alone on the plain plate.
            pill.label:SetText(text)
            w = 96
        end
        local okW, sw = pcall(pill.label.GetStringWidth, pill.label)
        measured = okW and Plain(sw) and type(sw) == "number" and sw > 0
        pill.iconTexApplied, pill.textKey = texState, text
        if hasFont and measured then pill.fontPath, pill.fontSize = actualFont, actualSize
        else pill.fontPath, pill.fontSize = nil, nil end
        if not pill.SetNotice and measured then w = math.max(96, math.ceil(sw) + 22) end
        pill.w = w
        pill:SetSize(w, PILL_H)
    end

    local function BuildPill()
        local UI = ns.UI
        local f
        if UI and UI.Notice then
            f = UI.Notice(UIParent, { name = "HIVECombatMeleeRange" })
            f.hpNotice = true
            f.label, f.accent = f.text, f.edge
        else
            f = CreateFrame("Frame", "HIVECombatMeleeRange", UIParent)
            local bg = f:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            bg:SetColorTexture(BG[1], BG[2], BG[3], 0.94)
            local accent = f:CreateTexture(nil, "ARTWORK")
            accent:SetPoint("TOPLEFT", 1, -1)
            accent:SetPoint("BOTTOMLEFT", 1, 1)
            accent:SetWidth(3)
            accent:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
            local label = f:CreateFontString(nil, "OVERLAY")
            if ns.SetFont then ns.SetFont(label, 14, "") end
            label:SetPoint("LEFT", f, "LEFT", 11, -1)
            label:SetTextColor(LABEL_COLOR[1], LABEL_COLOR[2], LABEL_COLOR[3])
            f.label, f.accent = label, accent
        end
        f:SetFrameStrata("MEDIUM")
        f:SetClampedToScreen(true)
        f:SetHeight(PILL_H)
        -- Unlocked: the mover's look (UI.MoverChrome) on a frame of its own over the pill, its name in a tab.
        local chromeFrame = CreateFrame("Frame", nil, f)
        chromeFrame:SetAllPoints(f)
        chromeFrame:Hide()
        f.chromeFrame = chromeFrame
        local name = (ns.L and ns.L.RANGE_ANCHOR) or "Melee range"
        if UI and UI.MoverChrome then
            local chrome = UI.MoverChrome(chromeFrame, { label = name, color = UI.MOVER_EDGE, handle = f, px = 1, hover = false })
            f.chrome, f.moverLabel = chrome, chrome.label
        else
            local moverLabel = chromeFrame:CreateFontString(nil, "OVERLAY")
            if ns.SetFont then ns.SetFont(moverLabel, 12, "OUTLINE") end
            moverLabel:SetTextColor(0.933, 0.941, 0.953)
            moverLabel:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, 2)
            moverLabel:SetText(name)
            f.moverLabel = moverLabel
        end
        f:SetScript("OnEnter", function(self)
            if not self.showUnlock then return end
            if self.chrome and self.chrome.SetHover then self.chrome.SetHover(true) end
        end)
        f:SetScript("OnLeave", function(self)
            if self.chrome and self.chrome.SetHover then self.chrome.SetHover(false) end
        end)
        local function SaveMeleePos(sx, sy, skipPropagate)
            ns.SetOption("rx", math.floor(sx + 0.5))
            ns.SetOption("ry", math.floor(sy + 0.5))
            f.rx, f.ry = nil, nil
            PlacePill()
            if not skipPropagate and ns.UI and ns.UI.Unlock and ns.UI.Unlock.PropagateDocks then
                pcall(ns.UI.Unlock.PropagateDocks, "meleeRange")
            end
            if ns.UI and ns.UI.LayMoverTabs then pcall(ns.UI.LayMoverTabs) end
        end
        if UI and UI.Unlock and UI.Unlock.Register then
            UI.Unlock.Register({
                key = "meleeRange", label = name, frame = f, mover = f,
                pinTarget = function()
                    if pill.rx and pill.ry and ns.LayoutAuto("rx", "ry", "meleeRange") then
                        ns.SetOption("rx", pill.rx)
                        ns.SetOption("ry", pill.ry)
                    end
                end,
                scaleKey = "warningScale",
                getScale = function() return (pill and pill.wScale) or (ns.WarningScale and ns.WarningScale()) or 1 end,
                getScreenPos = function()
                    local db = ns.db or {}
                    return math.floor((pill.rx or tonumber(db.rx) or 0) + 0.5), math.floor((pill.ry or tonumber(db.ry) or -90) + 0.5)
                end,
                setScreenPos = SaveMeleePos,
                resetPos = function()
                    ns.SetOption("rx", ns.FreshOf("rx"))
                    ns.SetOption("ry", ns.FreshOf("ry"))
                    ns.SetOption("warningScale", ns.FreshOf("warningScale"))
                    f.rx, f.ry, f.wScale = nil, nil, nil
                    PlacePill()
                end,
            })
        end
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnMouseDown", function()
            if unlocked and ns.UI and ns.UI.Unlock then ns.UI.Unlock.Select("meleeRange") end
        end)
        f:SetScript("OnDragStart", function(self)
            if unlocked and not Locked() then
                dragging = true
                if self.StartMoving then pcall(self.StartMoving, self) end
                if ns.UI and ns.UI.Unlock then ns.UI.Unlock.BeginDrag("meleeRange") end
            end
        end)
        f:SetScript("OnDragStop", function(self)
            local wasDragging = dragging
            dragging = false
            if self.StopMovingOrSizing then pcall(self.StopMovingOrSizing, self) end
            if not wasDragging or not unlocked or Locked() then
                if ns.UI and ns.UI.Unlock then ns.UI.Unlock.EndDrag(true) end
                return
            end
            local sx, sy
            if ns.UI and ns.UI.Unlock then sx, sy = ns.UI.Unlock.EndDrag(false) end
            if type(sx) == "number" and type(sy) == "number" and (not ns.Plain or (ns.Plain(sx) and ns.Plain(sy))) then
                SaveMeleePos(sx, sy)
                if ns.UI and ns.UI.Unlock then ns.UI.Unlock.RefreshToolbar() end
                return
            end
            local okC, cx, cy = pcall(self.GetCenter, self)
            local okU, ux, uy = pcall(UIParent.GetCenter, UIParent)
            if okC and okU and type(cx) == "number" and type(cy) == "number"
                and type(ux) == "number" and type(uy) == "number"
                and (not ns.Plain or (ns.Plain(cx) and ns.Plain(cy) and ns.Plain(ux) and ns.Plain(uy))) then
                local ws = (self.GetScale and self:GetScale()) or (ns.WarningScale and ns.WarningScale()) or 1
                if not (type(ws) == "number" and ws > 0) then ws = 1 end
                SaveMeleePos(cx * ws - ux, cy * ws - uy)
            end
            if ns.UI and ns.UI.Unlock then ns.UI.Unlock.RefreshToolbar() end
        end)
        f:SetScript("OnHide", function(self)
            if dragging then
                dragging = false
                if self.StopMovingOrSizing then pcall(self.StopMovingOrSizing, self) end
                if ns.UI and ns.UI.Unlock then ns.UI.Unlock.EndDrag(true) end
                self.rx, self.ry = nil, nil
            end
        end)
        f:Hide()
        pill = f
        FitPill()
        PlacePill()
        return f
    end

    local rDue, rSlow, rPending = 0, false, 0
    local function OnRangeTimer()
        rPending = rPending > 0 and (rPending - 1) or 0
        if not rTicking then return end
        local now = ns.Now()
        if now + 0.001 < rDue then
            if rPending == 0 then
                rPending = 1
                ns.After(math.max(0.01, rDue - now), OnRangeTimer)
            end
            return
        end
        rTicking = false
        local ok, err = pcall(R.Update, true)
        if not ok then M.Fault("range", err) end
    end
    local function RangeTick(slow)
        slow = slow == true
        if rTicking and (slow or not rSlow) then return end
        rTicking = true
        rSlow = slow
        local delay = slow and 1.0 or RANGE_TICK
        rDue = ns.Now() + delay
        rPending = rPending + 1
        ns.After(delay, OnRangeTimer)
    end

    function R.Update(poll)
        local db = ns.db
        local class = (db ~= nil and db.combatWarnings ~= false and db.meleeRange ~= "off") and CurrentClass() or nil
        local want = class ~= nil and MELEE_SPELLS[class] ~= nil
        local combat = want and InCombatNow() or false
        local showUnlock = unlocked and want and not combat
            and ((db and db.meleeRange == "on") or R.MeleeSpec(class))
        local showOut = want and combat and OutOfMelee(class)
        if not want then rCheck.why, rCheck.spell = (db and (db.combatWarnings == false or db.meleeRange == "off")) and "off" or "unsupported", nil
        elseif showUnlock then rCheck.why, rCheck.spell = "unlocked", nil
        elseif not combat then rCheck.why, rCheck.spell = "ooc", nil end
        local show = showUnlock or showOut
        if show and not pill then BuildPill() end
        if pill then
            if dragging and not showUnlock then
                dragging = false
                pill:StopMovingOrSizing()
                pill.rx, pill.ry = nil, nil
            end
            if show and (not poll or pill.shownState ~= show) then FitPill() end
            if (show and (not poll or pill.shownState ~= show)) or not poll or rawget(pill, "rx") == nil then PlacePill() end
            if pill.mouseOn ~= showUnlock then
                pill.mouseOn = showUnlock
                pill:EnableMouse(showUnlock)
            end
            if pill.showUnlock ~= showUnlock then
                pill.showUnlock = showUnlock
                if pill.SetFrameStrata then pill:SetFrameStrata(showUnlock and "DIALOG" or "MEDIUM") end
                if pill.chromeFrame then pill.chromeFrame:SetShown(showUnlock) end
                if showUnlock and pill.chrome and pill.chrome.SetLabel then
                    pill.chrome.SetLabel((ns.L and ns.L.RANGE_ANCHOR) or "Melee range")
                end
            end
            if pill.shownState ~= show then
                pill.shownState = show
                pill:SetShown(show)
                -- Coming in a fight: a pop and two pulses of its edge; nothing breathes.
                if show and not showUnlock and ns.UI and ns.UI.Arrive then ns.UI.Arrive(pill, nil, true) end
                if show and showUnlock and ns.UI and ns.UI.LayMoverTabs then pcall(ns.UI.LayMoverTabs) end
            end
        end
        if want and combat then
            -- Caster/healer specs on "auto" that haven't swung yet only need a 1s fallback check
            -- (an actual melee swing via R.OnSwing immediately wakes the fast 0.15s loop).
            local slow = (db and db.meleeRange == "auto") and not swungInCombat and not R.MeleeSpec(class)
            RangeTick(slow)
        end
    end

    -- Events.lua already observes main-hand swings and combat boundaries,
    -- including the pull swing delivered just before PLAYER_REGEN_DISABLED.
    function R.OnSwing()
        if InCombatNow() then
            local was = swungInCombat
            swungInCombat = true
            if not was and RangeWanted() then R.Update() end
        else
            pendingSwingAt = ns.Now()
        end
    end

    function R.OnCombat(entering, pullWindow)
        inFight = entering == true
        specCacheClass = nil
        local age = pullWindow and pendingSwingAt and ns.Now() - pendingSwingAt
        swungInCombat = inFight and (swungInCombat or (age ~= nil and age >= 0 and age <= pullWindow))
        pendingSwingAt = nil
        R.Update()
    end

    function R.SetUnlocked(on)
        unlocked = on == true
        R.Update()
    end

    function R.CheckLines()
        local db = ns.db or {}
        local mode = db.meleeRange or "auto"
        local supported = R.Supported()
        local shown = pill ~= nil and pill:IsShown() == true
        local moved = db.rx ~= (ns.DEFAULTS and ns.DEFAULTS.rx) or db.ry ~= (ns.DEFAULTS and ns.DEFAULTS.ry)
        return {
            "mode=" .. tostring(mode) .. (db.meleeRangePvpOff == true and " pvpOff=T" or "")
                .. " supported=" .. tostring(supported) .. " meleeSpec=" .. tostring(R.MeleeSpec())
                .. " shown=" .. tostring(shown) .. " fight=" .. tostring(inFight)
                .. " swung=" .. tostring(swungInCombat) .. " why=" .. tostring(rCheck.why) .. " icon=" .. iconWhy
                .. (rCheck.spell and (" sp=" .. tostring(rCheck.spell)) or "")
                .. (moved and (" pos=" .. tostring(db.rx) .. "," .. tostring(db.ry)) or ""),
            "face=" .. ((pill and pill.hpNotice) and ("notice:" .. PILL_TONE) or (pill and "plain" or "notBuilt"))
                .. " w=" .. tostring(pill and rawget(pill, "w") or 0) .. " h=" .. PILL_H,
        }
    end

    R.Place = PlacePill
    R.MELEE_SPELLS = MELEE_SPELLS
end
