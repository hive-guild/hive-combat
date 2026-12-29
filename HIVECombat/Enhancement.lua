-- Enhancement.lua: 2H Maelstrom Weapon & Shock/Stormstrike/Fire Nova rhythm tile for Enhancement shamans.
--
-- Grounded in WoW Forever game data (wowsims/forever a73af71451):
--   * Maelstrom Weapon: talent 408498, buff 408505 (up to 5 stacks, 30 s, -20% cast time/mana, +1-9% spell hit
--     & +3-15% Lightning Bolt damage per stack in Build 1.60.1.71309).
--     Drawn natively via Blizzard's AuraContainer (SetApplicationCount + SetApplicationBar gate at 5 stacks),
--     never read in Lua.
--   * Stormstrike: 17364 (8 s cooldown since November 2026 hotfix).
--   * Fire Nova: 408341..408345 (10 s category cooldown, pulses from an active Fire totem without destroying it).
--     Single target: a missing Flame Shock, Stormstrike (+20 % on the Lightning Bolt after it), a 5-stack Lightning Bolt,
--     Earth Shock, then Fire Nova. Cleave/AoE mode: Fire Nova, a missing Flame Shock, Stormstrike, Earth Shock, the
--     Lightning Bolt last (wowsims/forever, ui/specs/shaman/enhancement/defaults.siml). The game's BOLT stands back for
--     what comes before it (BoltHeld).
--     Active Fire totem checked via GetTotemDuration(1) in combat (matching Reminders.lua) with strict OOC
--     GetTotemInfo(1) and Searing/Magma/Totemic-Recall fallback.
--   * Flame Shock: 8050..29228, two native HARMFUL|PLAYER containers on the target: SHOCK in gold over the card while it is
--     missing and can be cast, and its time left in the field at the right.
--   * The card names the next button and shows its picture: STORM, SHOCK (the shock that is ready), NOVA, the game's BOLT at
--     5 stacks; WAIT is Stormstrike dimmed with its cooldown. At its left the Maelstrom stacks, at its right Flame Shock.
--   * No swing timer: the client has one and no step of the rotation waits for it. The swing is heard only for the card below.
--     Saves drop enhMode/enhWeaveWindow as unknown settings (Core.lua, ns.InitDB).
--   * Instant Maelstrom card: on Forever, Maelstrom Weapon (408505) reduces only Lightning Bolt (ClassFlags
--     Mask[0]=1, not Chain Lightning). A 5-stack Lightning Bolt is instant — UNIT_SPELLCAST_SUCCEEDED arrives
--     without a preceding UNIT_SPELLCAST_START for that spell. Paired with the player's own SPELL_DAMAGE line
--     (HIVE combat log colour) to show a clean MAELSTROM card at the target.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L

local E = {}
ns.Enhancement = E

local MAIN_HAND = Enum and Enum.PlayerSwingType and Enum.PlayerSwingType.MainHand or 0
local FIRE_TOTEM_SLOT = _G.FIRE_TOTEM_SLOT or 1
local SHAMAN_COLOR = { 0.00, 0.56, 1.00 }

local C = {
    IMMUNE_GAP = 0.1,   -- a Flame Shock's cast and the line that calls its target immune
    TICK = 0.2,
    STORM_CD = 8,
    NOVA_CD = 10,
    SHOCK_CD = 6,
    LB_TAIL = 1.5,         -- Lightning Bolt projectile flight (20 yd/s -> up to ~30 yd)
    LB_SETTLE = 0.08,      -- short settle after first unnamed LB line to spot a competing hit
    CONFLICT_LEAD = 0.25,  -- recent swing/spell window that makes an unnamed SPELL_DAMAGE ambiguous
    SAME_FRAME = 0.05,     -- combat-log line arriving in the same frame before UNIT_SPELLCAST_SUCCEEDED
    W = S.CARD.T,
    H = S.CARD.H,
    ICON = S.CARD.W,
    GATE_ROOM = 16,        -- round the card in the window of the SHOCK gate, for the game's own glow
    MAELSTROM_ICON = 408498,
    PLATE_W = S.CARD.W,
}

S.Text({
    ENH_SEC_TILE = { "Class Tile", "Klassenkachel" },
    ENH_TILE_NAME = { "Enhancement Tile", "Verstärker-Kachel" },
    ENH_TILE = { "Enhancement Tile", "Verstärker-Kachel" },
    ENH_TILE_TIP = {
        "STORM, SHOCK, NOVA, or BOLT at 5 stacks. Maelstrom stacks and your Flame Shock timer sit beside it.",
        "STORM, SHOCK, NOVA oder BOLT bei 5 Stacks. Daneben Mahlstrom-Stacks und die Restzeit deines Flammenschocks.",
    },
    ENH_CC = { "Clearcasting", "Freizaubern" },
    ENH_CC_TIP = {
        "FREE with time left, on a shock or Fire Nova. BOLT comes first at 5 stacks.",
        "FREE mit Restzeit, bei Schocks und Feuernova. Bei 5 Stacks geht BOLT vor.",
    },
    ENH_AUTO = { "Auto", "Auto" },
    ENH_ON = { "On", "An" },
    ENH_OFF = { "Off", "Aus" },
    ENH_AOE = { "AoE Mode", "AoE-Modus" },
    ENH_AOE_TIP = {
        "Fire Nova comes first while a Fire totem is up, BOLT last.",
        "Feuernova kommt zuerst, solange ein Feuertotem steht, BOLT zuletzt.",
    },
    ENH_FLAME = { "Flame Shock First", "Flammenschock zuerst" },
    ENH_FLAME_TIP = {
        "SHOCK turns gold while your target is missing your Flame Shock.",
        "SHOCK wird golden, solange dein Flammenschock auf dem Ziel fehlt.",
    },
    ENH_CARD = { "Maelstrom Cards", "Mahlstrom-Karten" },
    ENH_CARD_TIP = {
        "The damage of your instant Lightning Bolt at 5 stacks. Needs the HIVE combat log.",
        "Der Schaden deines sofortigen Blitzschlags bei 5 Stacks. Braucht den HIVE-Kampflog.",
    },
    ENH_SND_MW = { "Maelstrom Bolt", "Mahlstrom-Blitzschlag" },
    ENH_SND_MW_TIP = { "When your instant Lightning Bolt hits.", "Wenn dein sofortiger Blitzschlag trifft." },
    ENH_SND_SEC = { "Shaman · Enhancement", "Schamane · Verstärkung" },
    ENH_SHIELD = { "No Shield", "Kein Schild" },
    ENH_SHIELD_TIP = {
        "In combat, and pre-pull in dungeons and raids. Auto picks Water Shield if learned, else Lightning Shield.",
        "Im Kampf, in Dungeons und Raids auch vor dem Pull. Auto nimmt Wasserschild, wenn gelernt, sonst "
            .. "Blitzschlagschild.",
    },
    ENH_SHIELD_WATER = { "Water", "Wasser" },
    ENH_SHIELD_LIGHTNING = { "Lightning", "Blitz" },
    ENH_REDROP_TIP = {
        "RE-DROP TOTEM when your Windfury Totem still stands but no longer reaches you or another melee.",
        "RE-DROP TOTEM, wenn dein Windfury Totem noch steht, aber dich oder einen Nahkämpfer nicht mehr erreicht.",
    },
})

S.WatchKnown("stormstrike", "fireNova", "flameShock", "earthShock", "lightningBolt", "chainLightning", "waterShield", "lightningShield")
S.Watch("stormstrike", C.STORM_CD)
S.Watch("fireNova", C.NOVA_CD)
S.Watch("flameShock", C.SHOCK_CD)
S.Watch("earthShock", C.SHOCK_CD)
-- The shocks share category 19: an answer for one frees the others as the client tells it, Reverberation's shorter
-- cooldown included (Specs.lua S.Share, #15).
S.Share("shock", "flameShock", "earthShock", "frostShock")
S.SoundRow({ key = "sndMaelstrom", label = "ENH_SND_MW", tip = "ENH_SND_MW_TIP", group = "shaman", section = "ENH_SND_SEC" })

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    UNIT_SPELLCAST_START = true,
    UNIT_SPELLCAST_INTERRUPTED = true,
    UNIT_SPELLCAST_FAILED = true,
    UNIT_SPELLCAST_SUCCEEDED = true,
    UNIT_COMBAT = true,
    PLAYER_SWING = true,
    SPELL_UPDATE_COOLDOWN = true,
    PLAYER_TARGET_CHANGED = true,
    PLAYER_TOTEM_UPDATE = true,
    UPDATE_MULTI_CAST_ACTIONBAR = true,
    ACTIONBAR_SLOT_CHANGED = true,
}

local m = S.Module({
    key = "enhancement",
    classes = { SHAMAN = true },
    tile = true,
    defaults = {
        enhTile = "auto",
        enhAoe = false,
        enhFlameShock = true,        -- SHOCK in gold while Flame Shock is missing: first in wowsims' single-target list
        enhClearcast = true,         -- Elemental Focus Clearcasting (16246) FREE CAST overlay for 11/40/0 & 16/35/0 builds
        enhCard = true,
        shamanShield = "auto",
        totemRedrop = true,
    },
    events = EVENTS,
})
E.module = m
S.Want(EVENTS)

local function Db() return ns.db or {} end
---@secret-guard v accessible
local function Num(v) return Plain(v) and type(v) == "number" end

local function TF(v)
    if v == true then return "T" elseif v == false then return "F" end
    return "?"
end

-- Whether the tile is wanted, and why (for /hc check): the setting, else what is learned.
local function TileWhy()
    local v = Db().enhTile
    if v == "on" then return true, "option:on" end
    if v == "off" then return false, "option:off" end
    if S.Has("maelstromWeapon") then return true, "auto:maelstromWeapon" end
    if S.Has("stormstrike") then return true, "auto:stormstrike" end
    return false, "noTalent:maelstromWeapon+stormstrike"
end
function E.TileOn() return (TileWhy()) end
E.TileWhy = TileWhy
local function TileOn() return ns.ClassDisplaysEnabled() and E.TileOn() end

-- ---------------------------------------------------------------------------------------------
-- /hc check: a note on each change only (not every tick), and the driver's errors where the report shows them.
-- ---------------------------------------------------------------------------------------------
local said = {}
local function Say(key, value)
    if said[key] == value then return end
    said[key] = value
    S.Note(m, key .. "=" .. tostring(value))
end
E.said = said
local errors = 0
local function Fail(err)
    errors = errors + 1
    if ns.NoteError then ns.NoteError("enhancement", err) else S.lastError = "enhancement: " .. tostring(err) end
end

local TargetEnemy = S.TargetEnemy

-- Fire totem presence (matching Reminders.lua's proven AirSlot pattern):
-- In combat GetTotemInfo(1) returns secret values, whereas GetTotemDuration(1) returns nil when empty or a
-- DurationObject when occupied (IsZero() plain boolean or secret boolean on an active slot). Out of combat,
-- GetTotemInfo(1) requires a strictly positive remaining duration (never treating dur == 0 as active).
local hasTotemDuration = true
-- Multicast Call spells (Call of the Elements/Ancestors/Spirits; Reminders.lua:90, 316-335).
local CALLS = { [66842] = 1, [66843] = 2, [66844] = 3 }
local callFire = {} -- page (1..3) -> "searing" | "magma" | "long" | false (empty) | nil (unreadable)
local MAX_TOTEMS = 4
local st = {
    swingAt = nil,
    otherCastAt = nil,
    hitMeAt = nil,
    fireTotemUntil = nil,
    fireTotemRecalled = false,
    casting = {},          -- spellID -> start timestamp (cleared on INTERRUPTED/FAILED/SUCCEEDED, never STOP)
    castingGuid = {},      -- castGUID -> start timestamp (order-independent START vs. STOP vs. SUCCEEDED)
    pendingCard = nil,     -- { at, tail, key, rank, lines = {}, unnamed = 0, ambiguous = false, anchor }
    frameLines = { at = nil, list = {} },
    state = "WAIT",
    shown = false,
    mwWhy = "none",
    ccWhy = "none",
    ccArm = "idle",
    ccTime = nil,
    ccBar = nil,
    flameWhy = "none",
    flameArm = "idle",
    cards = 0,
}
E.state = st

local function FireTotemDuration(kind)
    if kind == "searing" then return 55 end
    if kind == "magma" then return S.Has("trialByFire") and 40 or 20 end
    if kind == "long" then return 300 end
    return nil
end

local function FireTotemKind(id)
    if S.Is("searingTotem", id) then return "searing" end
    if S.Is("magmaTotem", id) then return "magma" end
    if S.Is("flametongueTotem", id) or S.Is("frostResistanceTotem", id) then return "long" end
    return nil
end

local function ReadCallPages()
    if S.Locked() then return end
    local bar = _G.C_ActionBar
    local okI, index = pcall(bar and bar.GetMultiCastBarIndex)
    callFire = {}
    if not (okI and Num(index) and index >= 1) then return end
    local per = Num(_G.NUM_ACTIONBAR_BUTTONS) and _G.NUM_ACTIONBAR_BUTTONS or 12
    local base = (index - 1) * per
    for page = 1, 3 do
        local ok, kind, id = pcall(_G.GetActionInfo, base + (page - 1) * MAX_TOTEMS + FIRE_TOTEM_SLOT)
        if ok and Plain(kind) and Plain(id) then
            if kind == nil then
                callFire[page] = false
            elseif kind == "spell" and Num(id) then
                callFire[page] = FireTotemKind(id) or "other"
            end
        end
    end
end

local function SyncFireTotemOOC(now)
    if S.Locked() then return end
    local get = _G.GetTotemInfo
    if type(get) ~= "function" then return end
    local ok, have, _, start, dur = pcall(get, FIRE_TOTEM_SLOT)
    if not ok or not Plain(have) or type(have) ~= "boolean" then return end
    if not have then
        st.fireTotemUntil = nil
        return
    end
    if Plain(start) and Plain(dur) and type(start) == "number" and type(dur) == "number" and dur > 0 and (start + dur) > now then
        st.fireTotemUntil = start + dur
        st.fireTotemRecalled = false
    else
        st.fireTotemUntil = nil
    end
end

local function FireTotemUp()
    local now = ns.Now()
    local getDur = _G.GetTotemDuration
    if hasTotemDuration and type(getDur) == "function" then
        local ok, d = pcall(getDur, FIRE_TOTEM_SLOT)
        local okZ, zero = false, nil
        if ok and d ~= nil and Plain(d) and type(d) == "table" and type(d.IsZero) == "function" then
            okZ, zero = pcall(d.IsZero, d)
        end
        if not ok or (d ~= nil and Plain(d) and type(d) == "table" and not okZ) then
            hasTotemDuration = false
        elseif d == nil then
            return false
        elseif okZ and not Plain(zero) then
            if st.fireTotemRecalled then return false end
            if st.fireTotemUntil and now > st.fireTotemUntil + 2 then return false end
            return true
        elseif okZ and type(zero) == "boolean" then
            return not zero
        end
    end
    local get = _G.GetTotemInfo
    if type(get) == "function" then
        local ok, have, _, start, dur = pcall(get, FIRE_TOTEM_SLOT)
        if ok and Plain(have) and type(have) == "boolean" then
            if not have then return false end
            if Plain(start) and Plain(dur) and type(start) == "number" and type(dur) == "number" and dur > 0 then
                return (start + dur) > now
            end
            return false
        end
    end
    return not st.fireTotemRecalled and st.fireTotemUntil ~= nil and st.fireTotemUntil > now
end
E.FireTotemUp = FireTotemUp

-- Decide base-layer state (when Maelstrom 5-stack native overlay is not covering the tile).
local dec = {}
local function Decide()
    local db = Db()
    local aoe = db.enhAoe == true
    local enemy = TargetEnemy() == true
    local stormReady = enemy and S.Knows("stormstrike") == true and S.Castable("stormstrike")
    local stormInRange = S.InRange("stormstrike") ~= false
    local novaKnown = S.Knows("fireNova") == true
    -- The totem is asked only where Fire Nova is learned (GetTotemDuration each tick otherwise).
    local totemUp = novaKnown and FireTotemUp()
    local novaReady = totemUp and S.Castable("fireNova")
    local earthOk = enemy and S.Knows("earthShock") == true and S.Castable("earthShock") and S.InRange("earthShock") ~= false
    local flameOk = enemy and not st.flameImmune and S.Knows("flameShock") == true and S.Castable("flameShock") and S.InRange("flameShock") ~= false
    local shockReady = earthOk or flameOk

    local d = dec
    d.state = "WAIT"
    d.palette = "wait"
    -- With Clearcasting to come (FREE over the word) the card waits for a shock, which that makes free.
    d.spell = S.Knows("stormstrike") ~= false and not S.Has("elementalFocus") and "stormstrike" or "earthShock"
    d.lit = false          -- the picture is the button to press now
    d.flameOk, d.enemy = flameOk == true, enemy
    d.why = nil

    -- d.why: the reason in a word or two, for /hc check (own casts and the totem slot only).
    if aoe and novaReady then
        -- Cleave/AoE: Fire Nova first (wowsims "AOE Rotation": Fire Nova, Flame Shock, then Stormstrike).
        d.state, d.palette, d.spell, d.lit, d.why = "NOVA", "twist", "fireNova", true, "aoe+totem"
    elseif stormReady and stormInRange then
        d.state, d.palette, d.spell, d.lit, d.why = "STORM", "twist", "stormstrike", true, "storm:ready"
    elseif shockReady then
        d.state, d.palette, d.lit = "SHOCK", "twist", true
        d.spell, d.why = earthOk and "earthShock" or "flameShock", earthOk and "earth:ready" or "flame:ready"
    elseif novaReady then
        -- Single target: Fire Nova closes the rotation (wowsims "Single Target Rotation").
        d.state, d.palette, d.spell, d.lit, d.why = "NOVA", "twist", "fireNova", true, "nova:last"
    elseif not enemy then
        d.why = "noEnemy"
    else
        d.why = "storm:" .. (S.Knows("stormstrike") ~= true and "noSpell" or (not stormReady and "cd") or "range")
    end
    d.novaFirst = aoe and novaReady == true
    -- Fire Nova's own state, for /hc check.
    d.novaWhy = not novaKnown and "noSpell" or (novaReady and "ready") or (not totemUp and "noTotem") or "cd"
    return d
end
E.Decide = Decide

-- What comes before a 5-stack Lightning Bolt (defaults.siml): Stormstrike, and in Cleave/AoE mode all the rest. The
-- game's BOLT would stand over the card's word; its stacks stay in the field at the left.
local function BoltHeld(d, aoe)
    if d.state == "STORM" then return true end
    return aoe == true and (d.state == "NOVA" or d.state == "SHOCK")
end
E.BoltHeld = BoltHeld

-- ---------------------------------------------------------------------------------------------
-- Native Maelstrom Weapon (408505) display: stack count + 5-stack overlay gate via AuraContainer.
-- Built out of combat only; in combat only alpha changes (S.Visible).
-- ---------------------------------------------------------------------------------------------
local function MaelstromIDs()
    local ids = {}
    for _, id in ipairs(S.RANKS.maelstromBuff) do ids[id] = true end
    return ids
end

local function FlameShockIDs()
    local ids = {}
    for _, id in ipairs(S.RANKS.flameShock) do ids[id] = true end
    return ids
end

-- The game's own glow round the card while a head of the game's stands on it; every other highlight comes with the head.
-- at: the frame it stands round where the head moves (the SHOCK gate), the card's own unless given.
local function GateGlow(t, face, b, at)
    local host = CreateFrame("Frame", nil, face, "DisableUntrustedLayoutScriptsTemplate")
    host:SetAllPoints(at or t.main)
    host:SetFrameLevel(face:GetFrameLevel() + 1)
    local _, pick = S.CardGlow(host, b and b.AddAuraShownAnimation and b or nil, at and { hpCard = at } or t.main)
    t.gateKind, t.gateColor = S.GlowKind(), S.GlowColor()
    pick(t.gateKind, t.gateColor)
    t.gateGlows = t.gateGlows or {}
    t.gateGlows[#t.gateGlows + 1] = pick
end

local function SyncGateGlow(t)
    if not t.gateGlows or S.Locked() then return end
    local kind, color = S.GlowKind(), S.GlowColor()
    if t.gateKind == kind and t.gateColor == color then return end
    for _, pick in ipairs(t.gateGlows) do pcall(pick, kind, color) end
    t.gateKind, t.gateColor = kind, color
end

local function Formatter(points)
    local su = _G.C_StringUtil
    if not (su and type(su.CreateNumericRuleFormatter) == "function") then return nil end
    local ok, f = pcall(su.CreateNumericRuleFormatter)
    if ok and f and pcall(f.SetBreakpoints, f, points) then return f end
end
-- A stack count from 1 on (the game leaves a single stack out by itself), and whole seconds.
local COUNT_RULES = { { threshold = 0, format = "" }, { threshold = 1, format = "%d" } }
local SECOND_RULES = { { threshold = 0, step = 1, format = "%d" } }

local function BuildMaelstromGate(t, groupName, wordText, ids)
    local K = S.Kit()
    local wrap = CreateFrame("Frame", nil, t.parent)
    S.PlacePlaque(wrap, t.parent)
    wrap:SetSize(C.PLATE_W, S.CARD.HEAD)
    wrap:SetFrameLevel(t.parent:GetFrameLevel() + 10)
    wrap:Show()
    local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
    box:SetSize(1, 1)
    box:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
    if box:SetUnit("player") == false then error("unit refused") end
    local added = box:AddAuraGroup(groupName, "HELPFUL|PLAYER", {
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
                S.HeadFill(face, K.PLAQUES.twist, wordText, "picture")
                S.HeadPicture(face, "lightningBolt")
                GateGlow(t, face, b)
                b:SetApplicationBar(gate, { minApplications = 5, maxApplications = 5 })
            end
        end,
    })
    if added == false then error("group refused") end
    box:Show()
    return wrap, box
end

local function AttachMaelstrom(t)
    if t.mwBuilt or t.mwFailed then return end
    if S.Locked() then t.mwPending = true; return end
    t.mwPending = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t.mwFailed, st.mwWhy = true, whyA; return end
    local ids = MaelstromIDs()
    local ok, err = pcall(function()
        -- The game's stack count in the corner of the left field, as every count; never mutated after init.
        local box = CreateFrame("AuraContainer", nil, t.left, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetAllPoints(t.left)
        box:SetFrameLevel(t.left:GetFrameLevel() + 5)
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraGroup("Maelstrom", "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = t.left.hpCardW or S.CARD.PIC, elementHeight = S.CARD.FIELD, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(t.left.hpCardW or S.CARD.PIC, S.CARD.FIELD)
                b:EnableMouse(false)
                local face = CreateFrame("Frame", nil, b, "DisableUntrustedLayoutScriptsTemplate")
                face:SetAllPoints(t.left)
                face.hpCardW = t.left.hpCardW
                local count, fmt = S.CountFigure(face), Formatter(COUNT_RULES)
                local took = b.SetApplicationCount and ((fmt and pcall(b.SetApplicationCount, b, count, { formatter = fmt }))
                    or pcall(b.SetApplicationCount, b, count, {}) or pcall(b.SetApplicationCount, b, count))
                t.mwCount, st.mwCount = count, took and "ok" or "refused"
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        t.mwBox = box
        -- Native 5-stack BOLT gate: on Forever, Maelstrom Weapon (408505) only reduces Lightning Bolt cast time.
        t.mwBoltWrap, t.mwBoltBox = BuildMaelstromGate(t, "MaelstromBolt", "BOLT", ids)
    end)
    if not ok then
        t.mwFailed, st.mwWhy = true, tostring(err):sub(1, 32)
        S.RetryField(t, "mw", function() AttachMaelstrom(t) end)
        return
    end
    t.mwBuilt, st.mwWhy = true, "built"
end

-- Native Clearcasting (16246, Elemental Focus) FREE CAST overlay with remaining timer on level +8
-- (above base plaque +6, strictly inside 84x18 below 5-stack BOLT +10).
local Update -- forward declaration for retries and chip callbacks
local ccRetry = false
local oocCc = S.OocPlaque({
    group = "EnhClearcastOOC", rankKey = "elementalFocusBuff", word = "FREE CAST", palette = "swing",
    level = 8, width = C.PLATE_W,
    onRetry = function() Update(ns.Now()) end,
})
E.oocCc = oocCc
local function AttachClearcasting(t)
    if t.ccBuilt or t.ccFailed then return end
    if S.Locked() or (S.AurasClosed and S.AurasClosed()) then
        t.ccPending = true
        if not S.Locked() and not ccRetry and ns.After then
            ccRetry = true
            ns.After(1, function()
                ccRetry = false
                if t.ccPending then AttachClearcasting(t) end
            end)
        end
        return
    end
    t.ccPending = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t.ccFailed, st.ccWhy = true, whyA; return end
    local K = S.Kit()
    local ids = {}
    for _, id in ipairs(S.RANKS.elementalFocusBuff) do ids[id] = true end
    local ok, err = pcall(function()
        local wrap = CreateFrame("Frame", nil, t.parent)
        S.PlacePlaque(wrap, t.parent)
        wrap:SetSize(C.PLATE_W, S.CARD.HEAD)
        wrap:SetFrameLevel(t.parent:GetFrameLevel() + 8)
        wrap:Show()
        wrap:SetAlpha(0)
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetSize(1, 1)
        box:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraGroup("EnhClearcast", "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                if S.BindTimedPlaque then
                    local _, okTime, okBar = S.BindTimedPlaque(b, wrap, "FREE CAST", "swing")
                    st.ccTime, st.ccBar = okTime, okBar
                else
                    local face = CreateFrame("Frame", nil, b, "DisableUntrustedLayoutScriptsTemplate")
                    face:SetAllPoints(wrap)
                    face:SetFrameLevel(wrap:GetFrameLevel() + 1)
                    S.HeadFill(face, K.PLAQUES.swing, "FREE CAST", "beside")
                end
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        t.ccWrap, t.ccBox = wrap, box
    end)
    if not ok then
        t.ccFailed, st.ccWhy = true, tostring(err):sub(1, 32)
        S.RetryField(t, "cc", function() AttachClearcasting(t) end)
        return
    end
    t.ccBuilt, st.ccWhy = true, "built"
end

-- ---------------------------------------------------------------------------------------------
-- Flame Shock on the target, both told by the game alone. Its time left stands in the field at the right. SHOCK in gold over
-- the card hangs on a second container whose size only the game knows: empty it is a point wide and the head stands in the
-- window over the card; with the debuff it grows by the window's width and the head leaves the clip.
-- The window is built as every chip of a missing debuff is (Specs.lua, S.ChipAnchor).
-- ---------------------------------------------------------------------------------------------
local function BuildFlameTime(t, ids)
    local size = S.CARD.FIELD
    local box = CreateFrame("AuraContainer", nil, t.right, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
    box:SetAllPoints(t.right)
    box:SetFrameLevel(t.right:GetFrameLevel() + 5)
    if box:SetUnit("target") == false then error("unit refused") end
    local added = box:AddAuraGroup("EnhFlameTime", "HARMFUL|PLAYER", {
        maxFrameCount = 1,
        candidateFilters = { includeSpellIDs = ids },
        layout = { elementWidth = size, elementHeight = size, elementSpacing = 0 },
        initializeFrame = function(b)
            b:SetSize(size, size)
            b:EnableMouse(false)
            local f = S.Field(b, size, "flameShock")
            S.CardShape(f)
            f:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
            local secs = S.FieldTime(f)
            S.SetRun(f, 1, "run")
            local running = _G.Enum and _G.Enum.StatusBarTimerDirection and _G.Enum.StatusBarTimerDirection.RemainingTime
            local fmt = Formatter(SECOND_RULES)
            st.flameTime = (fmt and pcall(b.SetDurationText, b, secs, { textFormatter = fmt })) or pcall(b.SetDurationText, b, secs, {})
            st.flameBar = pcall(b.SetDurationBar, b, S.FieldRun(f), running ~= nil and { direction = running } or {})
            if not st.flameBar then S.SetRun(f, nil) end
            t.flameFace = f
        end,
    })
    if added == false then error("group refused") end
    box:Show()
    t.flameBox = box
end

local function BuildFlameGate(t, ids)
    local util = _G.AnchorUtil
    local axis = util and util.FlowLayoutAxis and util.FlowLayoutAxis.Horizontal
    local flow = util and util.FlowDirection
    if not (axis and flow and flow.Right and flow.Down) then error("no flow layout") end
    local room = C.GATE_ROOM
    local w, h = S.CARD.W + 2 * room, S.CARD.H + 2 * room
    local win = CreateFrame("Frame", nil, t.parent, "DisableUntrustedLayoutScriptsTemplate")
    win:SetPoint("TOPLEFT", t.card, "TOPLEFT", -room, room)
    win:SetSize(w, h)
    win:SetFrameLevel(t.parent:GetFrameLevel() + 14)   -- over BOLT: it goes first
    win:SetClipsChildren(true)
    win:Show()
    win:SetAlpha(0)
    local box = CreateFrame("AuraContainer", nil, win, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
    if box:SetUnit("target") == false then error("unit refused") end
    box:SetFlowLayoutAxis(axis)
    box:SetFlowLayoutAnchorPoint("TOPLEFT")
    box:SetFlowLayoutGrowthDirection(flow.Right, flow.Down)
    box:SetSize(1, h)
    box:SetPoint("TOPRIGHT", win, "TOPLEFT", 1, 0)
    local added = box:AddAuraGroup("EnhFlameGate", "HARMFUL|PLAYER", {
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
    box:Show()
    local face = CreateFrame("Frame", nil, win, "DisableUntrustedLayoutScriptsTemplate")
    face:SetPoint("TOPLEFT", box, "TOPLEFT", room, -room)
    face:SetSize(S.CARD.W, S.CARD.HEAD)
    S.HeadFill(face, S.Kit().PLAQUES.twist, "SHOCK", "picture")
    S.HeadPicture(face, "flameShock")
    local at = CreateFrame("Frame", nil, face, "DisableUntrustedLayoutScriptsTemplate")
    at:SetPoint("TOPLEFT", face, "TOPLEFT", 0, 0)
    at:SetSize(S.CARD.W, S.CARD.H)
    at.hpW, at.hpF = S.CARD.W, S.CARD.FIELD
    GateGlow(t, face, nil, at)
    t.flameWin, t.flameGate, t.flameHead = win, box, face
end

-- The clip is taken anew where the window was moved or scaled.
local function RefreshClip(t)
    if not t.flameWin or S.Locked() then return end
    pcall(t.flameWin.SetClipsChildren, t.flameWin, false)
    pcall(t.flameWin.SetClipsChildren, t.flameWin, true)
end

-- The time and the gate each for itself: a client that refuses one keeps the other.
local FLAME_PARTS = { flameT = BuildFlameTime, flame = BuildFlameGate }
local function AttachFlame(t, key)
    if t[key .. "Built"] or t[key .. "Failed"] then return end
    if S.Locked() then t[key .. "Pending"] = true; return end
    t[key .. "Pending"] = false
    local ok, err = S.EnsureAuraContainer()
    if not ok then t[key .. "Failed"], st[key .. "Why"] = true, err; return end
    ok, err = pcall(FLAME_PARTS[key], t, FlameShockIDs())
    if not ok then
        t[key .. "Failed"], st[key .. "Why"] = true, (tostring(err):match(":%s*([^:]+)$") or tostring(err)):sub(1, 32)
        S.RetryField(t, key, function() AttachFlame(t, key) end)
        return
    end
    t[key .. "Built"], st[key .. "Why"] = true, "built"
    RefreshClip(t)
end

-- A container listens to no change of target by itself.
local function RefreshTarget(t)
    for _, box in ipairs({ t.flameBox or false, t.flameGate or false }) do
        if box and box.UpdateAllAuras then pcall(box.UpdateAllAuras, box) end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Tile construction (shared Row geometry with Twist.lua / Hunter.lua / Prot.lua).
-- ---------------------------------------------------------------------------------------------
local function BuildTile(parent, isSample)
    local K = S.Kit()
    if not K then return nil end
    local t = { parent = parent, isSample = isSample }
    S.CardOnly(t, { home = "right", take = "left" })
    -- At its left the Maelstrom stacks, at its right Flame Shock's time on the target: a dimmed place until the game draws it.
    t.left, t.right = S.Field(parent, S.CARD.FIELD), S.Field(parent, S.CARD.FIELD)
    S.CardShape(t.left)
    S.CardShape(t.right)
    S.Lit(t.right, false)

    t.plates = {}
    for _, kind in ipairs({ "wait", "twist", "swing" }) do
        local plate, text = S.Head(parent, K.PLAQUES[kind], "WAIT")
        plate:SetFrameLevel(parent:GetFrameLevel() + 6)
        plate:Hide()
        t.plates[kind] = { plate = plate, text = text }
    end

    -- Laid out from the highlight's kind (S.CardRoom). The tile holds the game's aura containers: laid out of a fight only
    -- (Relay).
    function t.Lay()
        S.CardLay(t)
        t.width = S.CardRow(parent, t.card, { t.left }, { t.right })
        local face = t.flameFace
        if face then pcall(S.Kit().Join, face.hpCell, face, S.CardRoom() < 0 and "left" or nil) end
        RefreshClip(t)
        return t.width
    end
    t.Lay()

    if not isSample then
        AttachMaelstrom(t)
        AttachClearcasting(t)
        AttachFlame(t, "flameT")
        AttachFlame(t, "flame")
        t.Lay()
    end
    return t
end
E.BuildTile = BuildTile

-- Laid anew only where the highlight's kind changed, and out of a fight.
local function Relay(t)
    if t.Lay and t.layKind ~= S.GlowKind() and not S.Locked() then
        local w = t.Lay()
        if t.anchor then t.anchor.w = w end
    end
    SyncGateGlow(t)
end

-- The pictures beside the card.
local function SideIcons(t)
    S.Picture(t.left.icon, C.MAELSTROM_ICON, "lightningBolt")
    S.SetIcon(t.right, "flameShock")
end

local function Paint(t, d)
    local K = S.Kit()
    local kind = d.palette or "wait"
    if t.kind ~= kind then
        for k, p in pairs(t.plates) do p.plate:SetShown(k == kind) end
        t.kind = kind
        t.word = nil
    end
    if t.word ~= d.state or t.wordSpell ~= d.spell then
        local p = t.plates[kind]
        p.text.hpFull = nil
        p.text:SetText(S.HeadWord(d.state, d.spell))
        if K and K.FitPlaque then K.FitPlaque(p.text) end
        t.word, t.wordSpell = d.state, d.spell
    end
    -- The word's own spell; its cooldown runs over it only while there is nothing to press.
    S.CardSpell(t.main, d.spell, not (t.isSample or d.sample))
    S.Lit(t.main, d.lit == true)
    Relay(t)
    local gk, gc = S.GlowKind(), S.GlowColor()
    if t.glowPrev ~= d.lit or t.glowPrevK ~= gk or t.glowPrevC ~= gc then
        t.glow = d.lit and gk or "none"
        t.main.glow(t.glow, gc)
        t.glowPrev, t.glowPrevK, t.glowPrevC = d.lit, gk, gc
    end
    -- Beside the card the game draws its figures itself; a sample has some of its own.
    if t.sampled ~= d.sample then
        t.sampled = d.sample
        S.SetCount(t.left, d.sample and 4 or nil)
        S.Lit(t.right, d.sample == true)
        S.SetTime(t.right, d.sample and "9" or nil)
        S.SetRun(t.right, d.sample and 0.75 or nil, "run")
    end
end
E.Paint = Paint

-- Placed below WINDFURY COVERAGE (0, -199, height 42 -> ends at -220) so default anchors never collide.
local anchor = S.Anchor("enhTile", L.ENH_TILE_NAME, 0, -248, C.W, C.H)
anchor.module = m
anchor.enabled = TileOn
anchor.OnMove = function() if E._tile then RefreshClip(E._tile) end end
E.anchor = anchor

local tile, unlocked

local function Tile()
    if tile then return tile end
    if not (S.Active(m) and TileOn()) then return nil end
    if S.Locked() then return nil end
    local f = S.AnchorFrame(anchor)
    S.Visible(f, false)   -- unseen until it is built: a build that breaks off leaves no black field
    tile = BuildTile(f, false)
    if tile then
        E._tile = tile
        tile.frame = f
        tile.anchor = anchor
        anchor.w = tile.width
        SideIcons(tile)
        S.Visible(f, false)
    end
    return tile
end
E.Tile = Tile

local function Sweeps()
    if tile and ns.ClassDisplaysEnabled() then S.CardSpell(tile.main) end
end

local SAMPLE = {
    state = "STORM", palette = "twist", spell = "stormstrike", lit = true, sample = true,
}

-- SHOCK in gold: in a fight, at a living enemy, while Flame Shock can be cast (ready, paid for, in range). Whether it is
-- missing is the game's to show. In Cleave/AoE mode a ready Fire Nova goes before it.
-- The target takes no fire: the own Flame Shock was answered with an immune line. SHOCK in gold rests until the target
-- changes. The cast and its line come in either order. A module of its own: it asks for the lines' types alone, so that it
-- works beside any setting of the cards.
local immune = S.Module({ key = "enhFlameImmune", classes = { SHAMAN = true } })
E.immune = immune
immune.linesIndependent = true
function immune.State()
    local cardTracks = ns.AbilityCard and ns.AbilityCard.Tracks and ns.AbilityCard.Tracks("SHAMAN", "flameShock") == true
    local on = (TileOn() and Db().enhFlameShock == true) or cardTracks
    return on, not on and "option" or nil
end
immune.lines = function() return (immune.State()) end
local function FlameAnswer(kind, now)
    if kind == "target" then st.flameImmune, st.flameCastAt, st.immuneAt = nil, nil, nil; return end
    if kind == "cast" then st.flameCastAt = now else st.immuneAt = now end
    if st.flameCastAt and st.immuneAt and math.abs(st.flameCastAt - st.immuneAt) <= C.IMMUNE_GAP then st.flameImmune = true end
end
E.FlameAnswer = FlameAnswer
E.FlameImmune = function() return st.flameImmune == true end
function immune.OnLine(_, now, event)
    if event == "SPELL_MISSED_IMMUNE" and S.inCombat then FlameAnswer("immune", now) end
end
function immune.Check(_, add) add("immune=" .. TF(st.flameImmune == true)) end

local function UpdateFlame(t, d)
    local db, why = Db(), nil
    if db.enhFlameShock ~= true then why = "option"
    elseif not d then why = "ooc"
    elseif not t.flameWin then why = t.flamePending and "fight" or (t.flameFailed and "failed" or "unbuilt")
    elseif not d.enemy then why = "noEnemy"
    elseif db.pvpHideTargetChips == true and S.InPvP() == true then why = "pvp"
    elseif st.flameImmune then why = "immune"
    elseif not d.flameOk then why = "cd"
    elseif d.novaFirst then why = "after:NOVA" end
    if t.flameWin then S.Visible(t.flameWin, why == nil) end
    st.flameArm = why or "armed"
    Say("flame", st.flameArm)
end

local function SyncOocClearcast(t, on)
    local db = Db()
    local optOn = db.enhClearcast ~= false and db.clearcastOoc == true
    local arm = oocCc.Sync(t and t.parent, on, optOn, unlocked, "tileOff")
    Say("oocCc", arm)
end

Update = function()
    if not S.Active(m) then return end
    local on = TileOn()
    if on and st.disabled then
        if tile then RefreshTarget(tile) end
        Sweeps()
    end
    st.disabled = not ns.ClassDisplaysEnabled()
    local t = tile or (on and Tile()) or nil
    if t then
        local show = on and S.inCombat
        st.shown = show
        if show then
            local d = Decide()
            if E.said.tile == nil or d.state ~= st.state or d.why ~= st.why then
                st.state, st.why = d.state, d.why
                Say("tile", d.state .. " " .. tostring(d.why))
            end
            st.novaWhy = d.novaWhy
            Paint(t, d)
            -- Only the wrapper's alpha, as the other gates: nothing of the game's is touched in a fight.
            local held = BoltHeld(d, Db().enhAoe == true)
            st.boltArm = not d.enemy and "noEnemy" or held and ("after:" .. d.state)
                or S.Far("lightningBolt") and "range" or "armed"
            if t.mwBoltWrap then S.Visible(t.mwBoltWrap, st.boltArm == "armed") end
            if t.ccWrap then
                -- FREE says so of a spell: over STORM, which Clearcasting makes no cheaper, it would hide the word. While nothing
                -- is due it stands.
                local wantCc, spell = Db().enhClearcast ~= false, d.state ~= "STORM"
                S.Visible(t.ccWrap, wantCc and spell)
                st.ccArm = not wantCc and "option" or spell and "armed" or "storm"
                Say("cc", st.ccArm)
            end
            UpdateFlame(t, d)
            S.Visible(t.frame, true)
        else
            if t.ccWrap then
                S.Visible(t.ccWrap, false)
                st.ccArm = Db().enhClearcast == false and "option" or "ooc"
            end
            UpdateFlame(t, nil)
            if unlocked and on then
                Paint(t, SAMPLE)
                S.Visible(t.frame, true)
            else
                S.Visible(t.frame, false)
                -- A highlight kind changed while the tile was hidden or in a fight: laid anew out of it.
                Relay(t)
            end
        end
    else
        st.shown = false
    end
    SyncOocClearcast(t, on)
end
E.Update = Update

anchor.OnUnlock = function(on)
    unlocked = on == true
    if S.inCombat then return end
    Update(ns.Now())
end

-- ---------------------------------------------------------------------------------------------
-- Instant 5-stack Maelstrom damage card (via HIVE combat log SPELL_DAMAGE line).
-- Holds on ambiguity when a competing melee/spell event or MSBT fire totem could have emitted an unnamed line.
-- ---------------------------------------------------------------------------------------------
local function FlushCard(card)
    if st.pendingCard == card then st.pendingCard = nil end
    local held = card.ambiguous or ((card.unnamed or 0) > 0 and card.competing)
    if held or not (Db().enhCard ~= false and E.TileOn() and #card.lines > 0) then
        local why = held and "ambiguous" or (Db().enhCard == false and "option") or (not E.TileOn() and "tileOff") or "no line"
        S.Note(m, "maelstrom card held: " .. why)
        st.cardHeld = (st.cardHeld or 0) + 1
        return
    end
    local icon
    local get = C_Spell and C_Spell.GetSpellTexture
    if type(get) == "function" then
        local ok, tex = pcall(get, card.rank)
        if ok and Plain(tex) then icon = tex end
    end
    if S.Card({ title = "Maelstrom", sub = "BOLT",
        color = SHAMAN_COLOR, icon = icon, lines = card.lines, anchor = card.anchor }) then
        st.cards = st.cards + 1
        S.Sound("sndMaelstrom")
        S.Note(m, "maelstrom card " .. card.key .. " lines=" .. #card.lines)
    else
        st.cardHeld = (st.cardHeld or 0) + 1
        S.Note(m, "maelstrom card held: cards off")
    end
end

local function UnnamedUnsafe(card, now)
    if card.competing then return true end
    if st.swingAt and math.abs(now - st.swingAt) <= C.CONFLICT_LEAD then return true end
    if st.otherCastAt and math.abs(now - st.otherCastAt) <= C.CONFLICT_LEAD then return true end
    if st.hitMeAt and math.abs(now - st.hitMeAt) <= C.CONFLICT_LEAD then return true end
    if ns.LogForeign and ns.LogForeign() and FireTotemUp() then return true end
    return false
end

local function TakeMaelstromLine(card, now, text, spellID, readable)
    if card.ambiguous or now - card.at > card.tail then return end
    local named = (spellID and S.Is(card.key, spellID)) or (spellID == nil and readable ~= nil and S.Is(card.key, readable))
    local unnamed = spellID == nil and readable == nil
    if not (named or unnamed) then return end
    if unnamed and UnnamedUnsafe(card, now) then
        card.ambiguous = true
        return
    end
    if #card.lines < 3 then
        card.lines[#card.lines + 1] = text
        if unnamed then card.unnamed = (card.unnamed or 0) + 1 end
        if card.key == "lightningBolt" then
            if named then
                FlushCard(card)
            elseif card.unnamed > 1 then
                card.ambiguous = true
                FlushCard(card)
            elseif not card.settling then
                card.settling = true
                ns.After(C.LB_SETTLE, function()
                    if st.pendingCard == card then FlushCard(card) end
                end)
            end
        end
    end
end

-- The proc card still needs the build and cast history while the class display is paused.
function m.lines()
    return Db().enhCard ~= false and E.TileOn() and S.Has("maelstromWeapon")
end

function m.OnLine(_, now, event, text, identity, spellID, readable)
    if identity == false or event ~= "SPELL_DAMAGE" then return end
    local card = st.pendingCard
    if card and now - card.at <= card.tail then
        TakeMaelstromLine(card, now, text, spellID, readable)
        return
    end
    -- Buffer same-frame lines in case the combat-log line arrives before UNIT_SPELLCAST_SUCCEEDED.
    local fl = st.frameLines
    if fl.at ~= now then fl.at, fl.n = now, 0 end
    local n = fl.n or 0
    if n < 3 then
        n = n + 1
        fl.n = n
        local e = fl.list[n]
        if e then e.text, e.spellID, e.readable = text, spellID, readable
        else fl.list[n] = { text = text, spellID = spellID, readable = readable } end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Lifecycle & events.
-- ---------------------------------------------------------------------------------------------
local driver = CreateFrame("Frame")
driver:Hide()
E.driver = driver
local acc = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc < C.TICK then return end
    acc = 0
    if not (ns.db and S.Active(m) and S.inCombat) then driver:Hide(); return end
    local on = TileOn()
    local ok, err = pcall(Update, ns.Now())
    if not ok then Fail(err) end
    if not on then driver:Hide() end
end)
local function Drive(on) if on and TileOn() then driver:Show() else driver:Hide() end end
function m.OnOptionCombat()
    if not (ns.ProcCardsOn() and m.lines()) then
        st.pendingCard = nil
        if st.frameLines.at then st.frameLines.at, st.frameLines.n = nil, 0 end
    end
    Drive(S.inCombat)
    local ok, err = pcall(Update, ns.Now())
    if not ok then Fail(err) end
end

local function CardTracksNova()
    return ns.AbilityCard and ns.AbilityCard.Tracks and ns.AbilityCard.Tracks("SHAMAN", "fireNova") == true
end

local function CardTracksFlame()
    return ns.AbilityCard and ns.AbilityCard.Tracks and ns.AbilityCard.Tracks("SHAMAN", "flameShock") == true
end

local function WantsEnh()
    if E.TileOn() or st.pendingCard ~= nil then return true end
    if CardTracksNova() or CardTracksFlame() then return true end
    local db = Db()
    if S.Has("maelstromWeapon") and db.enhCard ~= false then return true end
    -- Keep timing active across a global pause (warningsOnly / classDisplays=false) for Enhancement builds.
    return db.enhTile ~= "off" and (db.enhTile == "on" or S.Has("maelstromWeapon") or S.Has("stormstrike"))
end

function m.WantsEvent(_, event)
    if event == "PLAYER_ENTERING_WORLD" then return true end
    return WantsEnh()
end

function m.OnEvent(_, event, a1, a2, a3, a4)
    -- A hardcast, fire totem or two-handed swing may span the pause. Keep its original timing
    -- from the shared events, even with both the tile and proc cards off.
    if event ~= "PLAYER_ENTERING_WORLD" and not WantsEnh() then return end
    local now = ns.Now()
    -- A Call may be cast in lockdown before displays are turned on. Cache its fire slot
    -- outside combat even when the tile is paused and the bar has not changed since login.
    if event == "PLAYER_ENTERING_WORLD" or event == "UPDATE_MULTI_CAST_ACTIONBAR" or event == "ACTIONBAR_SLOT_CHANGED" then
        if E.TileOn() or CardTracksNova() then ReadCallPages() end
        if event ~= "PLAYER_ENTERING_WORLD" then return end
    end
    if event == "UNIT_SPELLCAST_START" then
        if Plain(a1) and a1 == "player" then S.CastBegan(a2, a3) end
        if Plain(a1) and a1 == "player" and Num(a3) and S.Is("lightningBolt", a3) then
            st.casting[a3] = now
            if Plain(a2) and type(a2) == "string" and a2 ~= "" then st.castingGuid[a2] = now end
        end
    elseif event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED" then
        -- Never clear on UNIT_SPELLCAST_STOP: WoW often fires STOP right before SUCCEEDED on normal casts!
        -- On FAILED, only clear st.casting[a3] when no mismatched GUID exists (prevents button-mashing from
        -- clearing an in-progress hardcast).
        if Plain(a1) and a1 == "player" and Num(a3) and S.Is("lightningBolt", a3) then
            local guid = (Plain(a2) and type(a2) == "string" and a2 ~= "") and a2 or nil
            local matched = event == "UNIT_SPELLCAST_INTERRUPTED" or not guid or st.castingGuid[guid] ~= nil
            if matched then st.casting[a3] = nil end
            if guid then st.castingGuid[guid] = nil end
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not (Plain(a1) and a1 == "player" and Num(a3)) then return end
        local id = a3
        -- Keep the clock separate from real swings used for Maelstrom attribution.
        if st.swingAt and S.RestartsSwing(a2, id) then st.restartAt = now end
        local page = CALLS[id]
        if page then
            local slot = callFire[page]
            if slot ~= false then
                local dur = FireTotemDuration(slot)
                st.fireTotemUntil = dur and (now + dur) or nil
                st.fireTotemRecalled = false
            end
            return
        end
        local fireKind = FireTotemKind(id)
        if fireKind then
            st.fireTotemUntil = now + FireTotemDuration(fireKind)
            st.fireTotemRecalled = false
            return
        end
        if S.Is("totemicRecall", id) then st.fireTotemUntil = nil; st.fireTotemRecalled = true; return end
        if S.Is("stormstrike", id) then
            S.Cast("stormstrike"); st.otherCastAt = now
            if st.pendingCard then st.pendingCard.competing = true end
            Sweeps(); return
        end
        if S.Is("fireNova", id) then
            S.Cast("fireNova"); st.otherCastAt = now
            if st.pendingCard then st.pendingCard.competing = true end
            Sweeps(); return
        end
        -- Frost Shock shares the shocks' 6 s category (19): it starts theirs too.
        if S.Is("frostShock", id) then
            S.Cast("earthShock"); S.Cast("flameShock"); st.otherCastAt = now
            if st.pendingCard then st.pendingCard.competing = true end
            return
        end
        if S.Is("flameShock", id) then
            S.Cast("flameShock"); S.Cast("earthShock"); st.otherCastAt = now
            if S.inCombat then FlameAnswer("cast", now) end
            if st.pendingCard then st.pendingCard.competing = true end
            return
        end
        if S.Is("earthShock", id) then
            S.Cast("earthShock"); S.Cast("flameShock"); st.otherCastAt = now
            if st.pendingCard then st.pendingCard.competing = true end
            return
        end
        if S.Is("lightningBolt", id) then
            local guid = (Plain(a2) and type(a2) == "string" and a2 ~= "") and a2 or nil
            local started = (guid and st.castingGuid[guid]) or st.casting[id]
            st.casting[id] = nil
            if guid then st.castingGuid[guid] = nil end
            -- Instant cast (no matching UNIT_SPELLCAST_START within 10 s): 5-stack Maelstrom spend!
            local instant = not started or (now - started > 10)
            -- A hardcast Lightning Bolt is no Maelstrom spend: no card, said once as it changes.
            Say("bolt", instant and "instant" or "hardcast")
            if instant and S.inCombat and ns.ProcCardsOn() and m.lines() then
                local tail = C.LB_TAIL
                local card = { at = now, tail = tail, key = "lightningBolt", rank = id, lines = {}, unnamed = 0,
                    anchor = ns.CaptureMessageAnchor and ns.CaptureMessageAnchor() or nil }
                st.pendingCard = card
                if st.frameLines.at and (now - st.frameLines.at) <= C.SAME_FRAME then
                    local list = st.frameLines.list
                    local n = st.frameLines.n or #list
                    for i = 1, n do
                        local entry = list[i]
                        TakeMaelstromLine(card, now, entry.text, entry.spellID, entry.readable)
                    end
                    st.frameLines.at, st.frameLines.n = nil, 0
                end
                if st.pendingCard == card then
                    ns.After(tail, function()
                        if st.pendingCard == card then FlushCard(card) end
                    end)
                end
            end
        else
            -- Passive self-buff/energize procs (e.g. Maelstrom Ready 408501, The Furious Storm 27775,
            -- Crusader 20007, Destiny 17152) never emit hostile SPELL_DAMAGE lines.
            if ns.PASSIVE_PROCS and ns.PASSIVE_PROCS[id] then return end
            -- Any other own spell cast (e.g. Frost Shock, Chain Lightning) marks an open unnamed Maelstrom window as competing.
            st.otherCastAt = now
            if st.pendingCard then st.pendingCard.competing = true end
        end
    elseif event == "UNIT_COMBAT" then
        -- Only wounds (not HoT ticks) on the player can trigger Lightning Shield (unnamed SPELL_DAMAGE line).
        if (st.pendingCard or S.Has("maelstromWeapon")) and Plain(a1) and a1 == "player" and (not Plain(a2) or a2 == "WOUND") then
            st.hitMeAt = now
            if st.pendingCard then st.pendingCard.competing = true end
        end
    elseif event == "PLAYER_SWING" then
        if (E.TileOn() or st.pendingCard or (S.Has("maelstromWeapon") and Db().enhCard ~= false))
            and Plain(a1) and Plain(a2) and a2 == MAIN_HAND and type(a1) == "number" and a1 > 0 then
            st.swingAt, st.swingDur, st.restartAt = now, a1, nil
            if st.pendingCard then st.pendingCard.competing = true end
        end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        S.CooldownEvent(a1, a2, a3, a4)
        if TileOn() then Sweeps() end
    elseif not ns.ClassDisplaysEnabled() and not (ns.ProcCardsOn() and m.lines()) then
        return
    elseif event == "PLAYER_TARGET_CHANGED" then
        FlameAnswer("target")
        if tile then RefreshTarget(tile) end
        if S.inCombat then Update(now) end
    elseif event == "PLAYER_TOTEM_UPDATE" then
        if not S.inCombat then SyncFireTotemOOC(now) end
        if S.inCombat then Update(now) end
    elseif event == "PLAYER_ENTERING_WORLD" then
        Drive(S.inCombat)
        SyncFireTotemOOC(now)
        if Tile() then SideIcons(tile) end
        Update(now)
    end
end

function m.OnCombat(_, entering)
    local now = ns.Now()
    Drive(entering)
    st.pendingCard = nil
    if entering then
        -- Keep in-progress hardcast tracking across PLAYER_REGEN_DISABLED (a hardcast Lightning Bolt pull
        -- can enter combat before SUCCEEDED and must not be mistaken for a 5-stack instant cast).
        st.swingAt, st.swingDur, st.restartAt = nil, nil, nil
        if tile then RefreshTarget(tile) end
        Update(now)
        return
    end
    st.casting = {}
    st.castingGuid = {}
    if E.TileOn() or CardTracksNova() then ReadCallPages() end
    SyncFireTotemOOC(now)
    if tile then
        if tile.mwPending then AttachMaelstrom(tile) end
        if tile.ccPending then AttachClearcasting(tile) end
        for key in pairs(FLAME_PARTS) do if tile[key .. "Pending"] then AttachFlame(tile, key) end end
        if oocCc.pending then oocCc.Attach(tile.parent) end
        oocCc.SyncScale()
    end
    Update(now)
end

function m.OnOOCSync()
    if not S.Active(m) then return end
    if tile then
        if tile.ccPending then AttachClearcasting(tile) end
        if oocCc.pending then oocCc.Attach(tile.parent) end
        oocCc.SyncScale()
    end
    Update(ns.Now())
end

local lastShield, lastRedrop
function m.OnProfile()
    if not S.Active(m) then return end
    if st.disabled and TileOn() then ReadCallPages() end
    local db = Db()
    if lastShield ~= nil and (db.shamanShield ~= lastShield or db.totemRedrop ~= lastRedrop) then
        if ns.Reminders and ns.Reminders.Refresh then pcall(ns.Reminders.Refresh) end
    end
    lastShield, lastRedrop = db.shamanShield, db.totemRedrop
    Drive(S.inCombat)
    local t = Tile()
    if t then
        if t.mwPending then AttachMaelstrom(t) end
        if t.ccPending then AttachClearcasting(t) end
        for key in pairs(FLAME_PARTS) do if t[key .. "Pending"] then AttachFlame(t, key) end end
        RefreshClip(t)
        if oocCc.pending then oocCc.Attach(t.parent) end
        oocCc.SyncScale()
        SideIcons(t)
        if t.main.hpSpell then S.SetIcon(t.main, t.main.hpSpell) end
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
local function Coord(v) return type(v) == "number" and ("%.0f"):format(v) or "-" end
local OPTS = { "enhTile", "enhAoe", "enhFlameShock", "enhClearcast", "clearcastOoc", "enhCard",
    "sndMaelstrom", "shamanShield", "totemRedrop" }
local function Opts(add)
    local db, any = Db(), false
    for _, key in ipairs(OPTS) do
        local v, d = db[key], ns.DEFAULTS[key]
        if v ~= nil and v ~= d then
            any = true
            add("opt:" .. key .. "=" .. (type(v) == "number" and ("%.2f"):format(v) or (ns.SafeSoundCheck and ns.SafeSoundCheck(v) or tostring(v)):sub(1, 12)))
        end
    end
    if not any then add("opts=default") end
end

-- Why the card is on or off (m.lines' own terms).
local function CardWhy()
    if Db().enhCard == false then return false, "option" end
    if not E.TileOn() then return false, "tileOff" end
    if not S.Has("maelstromWeapon") then return false, S.Talent("maelstromWeapon") == nil and "talent?" or "noTalent:maelstromWeapon" end
    return true, "on"
end

-- A report a developer can read without the game: the tile's word and why, what the game draws natively (the stacks,
-- BOLT at 5, SHOCK for a missing Flame Shock and its time), Fire Nova and the totem, the damage card.
function m.Check(_, add)
    local start = st.restartAt or st.swingAt
    if S.inCombat and start and st.swingDur then
        add(("melee=%.1f/%.1f restart=%s"):format(math.max(0, start + st.swingDur - ns.Now()), st.swingDur,
            st.restartAt and S.SwingRestartText() or "none"))
    end
    local db = Db()
    add(("talents mw=%s ss=%s ef=%s tbf=%s"):format(TF(S.Talent("maelstromWeapon")), TF(S.Talent("stormstrike")),
        TF(S.Talent("elementalFocus")), TF(S.Talent("trialByFire"))))
    add(("known ss=%s nova=%s fs=%s es=%s lb=%s"):format(TF(S.Knows("stormstrike")), TF(S.Knows("fireNova")),
        TF(S.Knows("flameShock")), TF(S.Knows("earthShock")), TF(S.Knows("lightningBolt"))))
    local on, why = TileWhy()
    add("tile=" .. tostring(db.enhTile) .. "/" .. (on and "on" or "off") .. " why=" .. why)
    local t = tile
    if not t then
        local whyNot = not S.Active(m) and "class" or (not on and "tileOff") or (not S.Kit() and "noKit")
            or (S.Locked() and "fight") or "notBuilt"
        add("built=F why=" .. whyNot)
    else
        add(("built=T vis=%s fight=%s plaque=%s/%s"):format(Vis(t.frame), TF(st.shown), tostring(t.word or "-"), tostring(t.kind or "-")))
        add(("spell=%s glow=%s"):format(tostring(t.main.hpSpell or "-"), tostring(t.glow or "none")))
        add(("anchor=%s,%s w=%s"):format(Coord(db[anchor.key .. "X"]), Coord(db[anchor.key .. "Y"]), Coord(t.width))
            .. (anchor.pending and " pending" or ""))
    end
    if on then
        add(("state=%s why=%s aoe=%s"):format(tostring(st.state), tostring(st.why or "-"), TF(db.enhAoe == true)))
        -- The stacks are only drawn by the game: what is built for them.
        add(("mw=%s boltGate=%s cc=%s/%s(%s%s)"):format(Box(t, "mw", st.mwWhy),
            t and (t.mwBoltBox and "built" or "none") .. "/" .. tostring(st.boltArm or "idle") or "-",
            Box(t, "cc", st.ccWhy), db.enhClearcast == false and "option" or tostring(st.ccArm or "idle"),
            TF(st.ccTime), TF(st.ccBar)))
        add(("oocCc=%s/%s count=%s"):format(oocCc.Status(), tostring(oocCc.arm or "idle"),
            tostring(st.mwCount or "-")))
        add(("nova=%s fireTotem=%s"):format(tostring(st.novaWhy or "-"), TF(FireTotemUp())))
        add(("flame=%s box=%s vis=%s"):format(tostring(st.flameArm), Box(t, "flame", st.flameWhy), Vis(t and t.flameWin)))
        add(("flameTime=%s(%s%s)"):format(Box(t, "flameT", st.flameTWhy), TF(st.flameTime), TF(st.flameBar)))
        add(("cd=ss:%s/fs:%s/es:%s/nv:%s"):format(
            tostring(S.Ready("stormstrike") or "?"):sub(1, 4), tostring(S.Ready("flameShock") or "?"):sub(1, 4),
            tostring(S.Ready("earthShock") or "?"):sub(1, 4), tostring(S.Ready("fireNova") or "?"):sub(1, 4)))
    end
    local cardOn, cardWhy = CardWhy()
    add(("card=%s why=%s cards=%d held=%d"):format(cardOn and "on" or "off", cardWhy, st.cards, st.cardHeld or 0))
    Opts(add)
    if errors > 0 then add("errors=" .. errors) end
end
E.CardWhy = CardWhy

-- ---------------------------------------------------------------------------------------------
-- Options & Preview (integrated into Shaman -> Enhancement page in Options.lua).
-- ---------------------------------------------------------------------------------------------
function E.Sample(parent)
    local K = S.Kit()
    if not K then return nil end
    local f = CreateFrame("Frame", nil, parent)
    local holder = CreateFrame("Frame", nil, f)
    holder:SetSize(C.W, C.H)
    holder:SetPoint("CENTER", f, "CENTER", 0, 0)
    local t = BuildTile(holder, true)
    if not t then return nil end
    SideIcons(t)
    local function Refresh()
        t.glowPrevK, t.layKind = nil, nil
        Paint(t, SAMPLE)
        f:SetSize(t.width, C.H)
    end
    Refresh()
    f.tile = t
    f.Refresh = Refresh
    return f
end

function E.BuildOptions(page, kit)
    local Lk = kit.L
    kit.Heading(page, Lk.ENH_SEC_TILE, 408498)
    kit.SegmentRow(page, "enhTile", Lk.ENH_TILE, Lk.ENH_TILE_TIP, 180,
        { { "auto", Lk.ENH_AUTO }, { "on", Lk.ENH_ON }, { "off", Lk.ENH_OFF } })
    kit.ToggleRow(page, "enhAoe", Lk.ENH_AOE, Lk.ENH_AOE_TIP)
    kit.ToggleRow(page, "enhFlameShock", Lk.ENH_FLAME, Lk.ENH_FLAME_TIP)
    kit.Needs(kit.ToggleRow(page, "enhClearcast", Lk.ENH_CC, Lk.ENH_CC_TIP), "elementalFocus")
    local oocRow = kit.Needs(kit.ToggleRow(page, "clearcastOoc", Lk.CLEARCAST_OOC, Lk.CLEARCAST_OOC_TIP), "elementalFocus")
    oocRow.dimBy = function() return Db().enhClearcast == false end
    kit.Needs(kit.ToggleRow(page, "enhCard", Lk.ENH_CARD, Lk.ENH_CARD_TIP), "maelstromWeapon")
    -- The shield and RE-DROP TOTEM are every shaman spec's: Options.lua's SpecKit.ShamanCues, under this section.
end
