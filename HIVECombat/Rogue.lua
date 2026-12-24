-- Rogue.lua: three-spec Rogue support for WoW Forever (1.60.1.71091 & wowsims/forever).
--
--   * Assassination (rogueAssa): Shank anti-overcap (SHANK) + Venom 6 s buff window (native Venom face, its time in
--     the middle and a running foot line),
--     native NO SLICE, native NO POISON on target for Mutilate's +50% poisoned-target bonus, and NO RUPTURE
--     when Blood Splatter is talented.
--   * Combat (rogueCombat): Shank anti-overcap (auto 60% with Flash of Steel / 80% without) + Adrenaline Rush
--     (15 s active bar & cooldown + native <= 50% Energy RUSH gate, falling back to Venom for Combat Venom
--     hybrids or Blade Flurry 15 s bar), reactive off-GCD RIPOSTE proc cue, NO SLICE, optional NO RUPTURE.
--     Also covers leveling Rogues who know Shank without deep spec talents yet.
--   * Subtlety (rogueSub): Shank anti-overcap (Boot Knife <= 3 CP note) + Death Mark (31-pt capstone: 6 s
--     storage window, then 10 s cooldown; falls back to Venom for Hemo Seal Fate hybrids), Ghostly Strike
--     7 s GARROTE overlay, NO SLICE, NO HEMO, NO RUPTURE, and the tick-aware Death Mark payout damage card
--     at the target (with Deadly Poison OOC gate and bleed tick-phase grid).
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L
local X = ns.ExtraAttacks

local R = {}
ns.Rogue = R

local DURATION = 6
local EARLY, LATE = 0.4, 0.6    -- window around Death Mark cast + 6 s
local GUARD = 4                 -- own periodic lines this long before the window: another dot is ticking
local COLLIDE_BEFORE, COLLIDE_AFTER = 0.45, 0.65
local TICK_MATCH = 0.35
local FRAME_LATER = 0.001

local BLEEDS = {
    rupture = { ids = { 1943, 8639, 8640, 11273, 11274, 11275 }, period = 2, last = 22 },
    garrote = { ids = { 703, 8631, 8632, 8633, 11289, 11290 }, period = 3, last = 27 },
}
local BLEED_KEYS = { "rupture", "garrote" }

local ROGUE_COLOR = (X and X.CLASS_COLOR and X.CLASS_COLOR.ROGUE) or { 1.00, 0.96, 0.41 }
local INK = S.INK   -- obsidian (UI.COLOR.ink; its fallback in Specs.lua)

local C = {
    TICK = 0.1,
    SHANK_CD = 10,
    SHANK_CD_FOS = 7.5,
    SHANK_AT_FOS = 0.60,
    SHANK_AT_BASE = 0.80,
    VENOM_DUR = 6,
    AR_DUR = 15,
    AR_CD = 300,
    AR_CAP = 0.50,
    BF_DUR = 15,
    BF_CD = 120,
    RIPOSTE_CD = 6,
    W = S.TILE.ICON_W * 2 + S.TILE.MID,
    H = S.TILE.H,
    ICON = S.TILE.ICON_W,
    PLATE_W = S.TILE.PLATE_W or 72,
    -- The chips' widths of 0.75.0, the least while the client has no width of the word yet (NativeChip).
    SLICE_W = 78,
    SLICE_Y = -225, -- sits right below the default Rogue tile (-190, h 32 -> bottom -206) with 10 px clearance for all 8 glow styles
    POISON_W = 82,
    RUP_W = 86,
    HEMO_W = 74,
    CHIP_GAP = 4,
    TAG_H = S.TILE.TAG_H or 18,
}

local SPEC_ORDER = { "assa", "combat", "sub" }
local SPEC_META = {
    assa = {
        pageKey = "rogueAssa",
        tileOpt = "rogueAssaTile",
        rupOpt = "rogueAssaRupture",
        anchorKey = "rogueAssaTile",
        anchorY = -190,
        sampleRight = 1310703,
    },
    combat = {
        pageKey = "rogueCombat",
        tileOpt = "rogueCombatTile",
        rupOpt = "rogueCombatRupture",
        anchorKey = "rogueCombatTile",
        anchorY = -252,
        sampleRight = 13750,
    },
    sub = {
        pageKey = "rogueSub",
        tileOpt = "rogueSubTile",
        rupOpt = "rogueSubRupture",
        anchorKey = "rogueSubTile",
        anchorY = -314,
        sampleRight = 1316709,
    },
}

S.Text({
    -- Spec page titles & anchor labels
    ROGUE_PAGE_ASSA = { "Assassination", "Meucheln" },
    ROGUE_PAGE_COMBAT = { "Combat", "Kampf" },
    ROGUE_PAGE_SUB = { "Subtlety", "Täuschung" },
    ROGUE_TILE_ASSA = { "Assassination Tile", "Meucheln-Kachel" },
    ROGUE_TILE_COMBAT = { "Combat Tile", "Kampf-Kachel" },
    ROGUE_TILE_SUB = { "Subtlety Tile", "Täuschungs-Kachel" },
    ROGUE_SLICE_ANCHOR = { "Slice and Dice", "Zerhäckseln" },
    ROGUE_POISON_ANCHOR = { "Poison", "Gift" },
    ROGUE_RUP_ANCHOR = { "Rupture", "Blutung" },
    ROGUE_HEMO_ANCHOR = { "Hemorrhage", "Blutsturz" },
    -- Section headings
    ROGUE_SEC_ASSA = { "Class Tile", "Klassenkachel" },
    ROGUE_SEC_COMBAT = { "Class Tile", "Klassenkachel" },
    ROGUE_SEC_SUB = { "Class Tile", "Klassenkachel" },
    ROGUE_PAGE_SUB_ASSA = { "Shank, Venom and what's missing", "Shank, Venom und was gerade fehlt" },
    ROGUE_PAGE_SUB_COMBAT = { "Shank, Adrenaline Rush and Riposte", "Shank, Adrenalinrausch und Riposte" },
    ROGUE_PAGE_SUB_SUB = { "Shank, Death Mark and what's missing", "Shank, Death Mark und was gerade fehlt" },
    -- Shared labels
    ROGUE_AUTO = { "Auto", "Auto" },
    ROGUE_ON = { "On", "An" },
    ROGUE_OFF = { "Off", "Aus" },
    ROGUE_ALWAYS = { "Always", "Immer" },
    ROGUE_SHOW_ASSA = { "Assassination Tile", "Meucheln-Kachel" },
    ROGUE_SHOW_ASSA_TIP = {
        "SHANK when you have room for the Energy, next to your 6 seconds of Venom.",
        "SHANK, wenn Platz für die Energie ist, daneben deine 6 Sekunden Venom.",
    },
    ROGUE_SHOW_COMBAT = { "Combat Tile", "Kampf-Kachel" },
    ROGUE_SHOW_COMBAT_TIP = {
        "SHANK when you have room for the Energy, next to Adrenaline Rush, Blade Flurry or Venom.",
        "SHANK, wenn Platz für die Energie ist, daneben Adrenalinrausch, Klingenwirbel oder Venom.",
    },
    ROGUE_SHOW_SUB = { "Subtlety Tile", "Täuschungs-Kachel" },
    ROGUE_SHOW_SUB_TIP = {
        "SHANK when you have room for the Energy, next to Death Mark or Venom.",
        "SHANK, wenn Platz für die Energie ist, daneben Death Mark oder Venom.",
    },
    ROGUE_SHANK_AT = { "Shank below Energy", "Shank unter Energie" },
    ROGUE_SHANK_AT_TIP = {
        "Auto takes 60% with Flash of Steel, otherwise 80%. With Boot Knife, use it at 3 combo points or fewer.",
        "Auto nimmt 60 % mit Flash of Steel, sonst 80 %. Mit Boot Knife am besten bei höchstens 3 Combopunkten "
            .. "drücken.",
    },
    ROGUE_SLICE = { "No Slice and Dice", "Kein Zerhäckseln" },
    ROGUE_SLICE_TIP = {
        "NO SLICE in combat. Stays quiet with Death Mark, unless you have all 3 points in Improved Slice and Dice.",
        "NO SLICE im Kampf. Mit Death Mark bleibt es still, außer du hast alle 3 Punkte in Verbessertes Zerhäckseln.",
    },
    ROGUE_POISON = { "No Poison", "Kein Gift" },
    ROGUE_POISON_TIP = {
        "NO POISON when nothing is poisoning your target. Mutilate does 50% more damage with it.",
        "NO POISON, wenn kein Gift auf dem Ziel liegt. Mit Gift macht Verstümmeln 50 % mehr Schaden.",
    },
    ROGUE_ASSA_RUP = { "No Rupture", "Keine Blutung" },
    ROGUE_ASSA_RUP_TIP = {
        "NO RUPTURE in combat, only with Blood Splatter.",
        "NO RUPTURE im Kampf, nur mit Blood Splatter.",
    },
    ROGUE_AR_GATE = { "Adrenaline Rush", "Adrenalinrausch" },
    ROGUE_AR_GATE_TIP = {
        "RUSH when it's ready and you're at 50% Energy or below.",
        "RUSH, wenn er bereit ist und du höchstens 50 % Energie hast.",
    },
    ROGUE_RIPOSTE = { "Riposte", "Riposte" },
    ROGUE_RIPOSTE_TIP = { "RIPOSTE after a parry.", "RIPOSTE nach dem Parieren." },
    ROGUE_RUPTURE = { "No Rupture", "Keine Blutung" },
    ROGUE_RUPTURE_TIP = { "NO RUPTURE in combat.", "NO RUPTURE im Kampf." },
    ROGUE_GHOSTLY = { "Garrote after Ghostly Strike", "Erdrosseln nach Geisterhafter Stoß" },
    ROGUE_GHOSTLY_TIP = {
        "GARROTE for the 7 seconds in which you can use it without stealth.",
        "GARROTE für die 7 Sekunden, in denen es ohne Verstohlenheit geht.",
    },
    ROGUE_HEMO = { "No Hemorrhage", "Kein Blutsturz" },
    ROGUE_HEMO_TIP = {
        "NO HEMO in combat. Your bleeds do 40% more damage with it.",
        "NO HEMO im Kampf. Damit machen deine Blutungen 40 % mehr Schaden.",
    },
    ROGUE_DM = { "Death Mark Cards", "Death-Mark-Karten" },
    ROGUE_DM_TIP = {
        "The burst after 6 seconds. No card with Deadly Poison, or if a bleed ticks at the same moment.",
        "Der Burst nach 6 Sekunden. Keine Karte mit Tödlichem Gift oder wenn im selben Moment eine Blutung tickt.",
    },
    ROGUE_SND = { "Death Mark", "Death Mark" },
    ROGUE_SND_TIP = { "", "" },
    ROGUE_SND_SEC = { "Rogue · Subtlety", "Schurke · Täuschung" },
})

S.WatchKnown("shank", "deathMark", "mutilate", "adrenalineRush", "bladeFlurry", "riposte",
    "rupture", "sliceAndDice", "ghostlyStrike", "hemorrhage")
S.Watch("shank", C.SHANK_CD)
S.Watch("adrenalineRush", C.AR_CD)
S.Watch("bladeFlurry", C.BF_CD)
S.Watch("riposte", C.RIPOSTE_CD)

local EVENTS = {
    UNIT_SPELLCAST_SUCCEEDED = true,
    PLAYER_TARGET_CHANGED = true,
    SPELL_UPDATE_COOLDOWN = true,
    SPELL_UPDATE_USABLE = true,
    UNIT_INVENTORY_CHANGED = true,
    PLAYER_ENTERING_WORLD = true,
    PLAYER_DEAD = true,
}

local m = S.Module({
    key = "rogue",
    classes = { ROGUE = true },
    tile = true,
    defaults = {
        rogueAssaTile = "auto",
        rogueCombatTile = "auto",
        rogueSubTile = "auto",
        rogueShankAt = 0,
        rogueSlice = true,
        roguePoison = true,
        rogueAssaRupture = true,
        rogueAdrenalineGate = true,
        rogueRiposte = true,
        rogueCombatRupture = false,
        rogueGhostly = true,
        rogueHemo = true,
        rogueSubRupture = true,
        rogueDeathMark = true,
    },
    events = EVENTS,
})
R.module = m
S.Want(EVENTS)
S.SoundRow({ key = "sndDeathMark", label = "ROGUE_SND", tip = "ROGUE_SND_TIP", group = "rogue", section = "ROGUE_SND_SEC" })

local function Db() return ns.db or {} end

-- ---------------------------------------------------------------------------------------------
-- Exclusive spec detection (Auto mode never stacks two Rogue tiles on hybrid builds like
-- Combat Venom or Hemo Seal Fate; manual "on" still lets any player show any tile explicitly).
-- ---------------------------------------------------------------------------------------------
local function AutoSpec()
    if S.Has("deathMark") then return "sub", "talent:deathMark" end
    if S.Has("mutilate") then return "assa", "talent:mutilate" end
    if S.Has("adrenalineRush") then return "combat", "talent:adrenalineRush" end
    if S.Has("bladeFlurry") then return "combat", "talent:bladeFlurry" end
    if S.Has("hemorrhage") then return "sub", "talent:hemorrhage" end
    if S.Has("ghostlyStrike") then return "sub", "talent:ghostlyStrike" end
    if S.Has("venom") then return "assa", "talent:venom" end
    if S.Has("flashOfSteel") then return "combat", "talent:flashOfSteel" end
    if S.Has("hackAndSlash") then return "combat", "talent:hackAndSlash" end
    if S.Has("riposte") then return "combat", "talent:riposte" end
    if S.Has("bloodSplatter") then return "assa", "talent:bloodSplatter" end
    if S.Knows("shank") == true then return "combat", "spell:shank" end
    return nil, "noSpecTalent"
end
R.AutoSpec = AutoSpec

local function SpecWhy(spec, autoPicked, autoWhy)
    local meta = SPEC_META[spec]
    if not meta then return false, "unknown" end
    local v = Db()[meta.tileOpt]
    if v == "on" then return true, "option:on" end
    if v == "off" then return false, "option:off" end
    local picked, why = autoPicked, autoWhy
    if picked == nil and why == nil then picked, why = AutoSpec() end
    if picked == spec then return true, "auto:" .. why end
    return false, picked and ("otherSpec:" .. picked) or why
end
R.SpecWhy = SpecWhy

function R.SpecOn(spec, autoPicked)
    local meta = SPEC_META[spec]
    if not meta then return false end
    local v = Db()[meta.tileOpt]
    if v == "on" then return true end
    if v == "off" then return false end
    local picked = autoPicked
    if picked == nil then picked = AutoSpec() end
    return picked == spec
end
local function SpecOn(spec, autoPicked) return ns.ClassDisplaysEnabled() and R.SpecOn(spec, autoPicked) end

local function AnyTileOn()
    local picked, why = AutoSpec()
    return SpecOn("assa", picked, why) or SpecOn("combat", picked, why) or SpecOn("sub", picked, why)
end
R.TileOn = AnyTileOn

function R.SpecKey()
    local picked = AutoSpec()
    if picked and R.SpecOn(picked) then return SPEC_META[picked].pageKey end
    for _, spec in ipairs(SPEC_ORDER) do
        if R.SpecOn(spec) then return SPEC_META[spec].pageKey end
    end
    if picked then return SPEC_META[picked].pageKey end
    return "rogueCombat"
end

-- What sits in the right icon field of each spec's tile (re-evaluated OOC when talents change).
local function RightMode(spec)
    if spec == "assa" then
        return S.Has("venom") and "venom" or "none"
    elseif spec == "combat" then
        if S.Has("adrenalineRush") then return "ar" end
        if S.Has("venom") then return "venom" end
        if S.Has("bladeFlurry") then return "flurry" end
        return "none"
    else
        if S.Has("deathMark") then return "mark" end
        if S.Has("venom") then return "venom" end
        return "none"
    end
end
R.RightMode = RightMode

local function On()
    local db = ns.db
    return ns.ProcCardsOn(db) and db.rogueDeathMark ~= false and S.Has("deathMark")
end
m.lines = function() return On() end

-- ---------------------------------------------------------------------------------------------
-- /hc check notes & error tracking
-- ---------------------------------------------------------------------------------------------
local said = {}
local function Say(key, value)
    if said[key] == value then return end
    said[key] = value
    S.Note(m, key .. "=" .. tostring(value))
end
R.said = said
local function Fail(err)
    if ns.NoteError then ns.NoteError("rogue", err) else S.lastError = "rogue: " .. tostring(err) end
end

local marks = {}
local periodic = {}
local bleeds = {}
local DEADLY_ENCHANTS = { [7] = true, [8] = true, [626] = true, [627] = true, [2630] = true }
local st = {
    shown = 0, held = 0,
    shankWhy = "none", arWhy = "none", riposteWhy = "none",
    venomWhy = "none", ghostWhy = "none",
    sliceWhy = "none", poisonWhy = "none", rupWhy = "none", hemoWhy = "none",
    enchants = "none", deadlyPoison = false,
    venomUntil = 0, arUntil = 0, bfUntil = 0,
}
R.state, R.marks, R.DEADLY_ENCHANTS = st, marks, DEADLY_ENCHANTS

local function EffectiveShankCap()
    local raw = tonumber(Db().rogueShankAt)
    if raw == nil or raw <= 0 then
        return S.Has("flashOfSteel") and C.SHANK_AT_FOS or C.SHANK_AT_BASE, true
    end
    return raw, false
end
R.EffectiveShankCap = EffectiveShankCap

local function ReadEnchants()
    if S.Locked() then return end
    local fn = _G.GetWeaponEnchantInfo
    if type(fn) ~= "function" then st.enchants, st.deadlyPoison = "noApi", false; return end
    local ok, hasMH, _, _, mhID, hasOH, _, _, ohID = pcall(fn)
    if not ok then st.enchants, st.deadlyPoison = "err", false; return end
    local mhPlain = Plain(hasMH) and hasMH and Plain(mhID) and mhID or nil
    local ohPlain = Plain(hasOH) and hasOH and Plain(ohID) and ohID or nil
    st.enchants = (mhPlain and tostring(mhPlain) or "-") .. "/" .. (ohPlain and tostring(ohPlain) or "-")
    st.deadlyPoison = (mhPlain ~= nil and DEADLY_ENCHANTS[mhPlain] == true)
        or (ohPlain ~= nil and DEADLY_ENCHANTS[ohPlain] == true)
end
R.ReadEnchants = ReadEnchants

-- ---------------------------------------------------------------------------------------------
-- Death Mark (Subtlety) tick-phase grid & payout card
-- ---------------------------------------------------------------------------------------------
-- Returns true only when an active Rupture (2.0 s) or Garrote (3.0 s) tick falls inside
-- [due - COLLIDE_BEFORE, due + COLLIDE_AFTER], so Death Mark shows cleanly in tick-free gaps.
local function BleedCollides(key, at, due)
    local spec = BLEEDS[key]
    if not spec or at == nil or due == nil then return false end
    if at > due + COLLIDE_AFTER or due - COLLIDE_BEFORE > at + spec.last then return false end
    local kMin = math.max(1, math.ceil((due - COLLIDE_BEFORE - at) / spec.period - 1e-9))
    local kMax = math.min(math.floor(spec.last / spec.period),
        math.floor((due + COLLIDE_AFTER - at) / spec.period + 1e-9))
    return kMin <= kMax
end
R.BleedCollides = BleedCollides

local function PruneBleeds(now)
    for i = #bleeds, 1, -1 do
        local b = bleeds[i]
        local spec = BLEEDS[b.key]
        if not spec or now - b.at > spec.last + TICK_MATCH then table.remove(bleeds, i) end
    end
end

-- Consume at most ONE periodic line per (bleedCast, tickIndex k) slot so a second tick (e.g. poison or another
-- target's bleed) landing inside the same +-0.35 s window is never silently swallowed as explained.
local function MatchesBleedTick(now)
    PruneBleeds(now)
    for _, b in ipairs(bleeds) do
        local spec = BLEEDS[b.key]
        if spec and now > b.at and now - b.at <= spec.last + TICK_MATCH then
            local k = math.floor((now - b.at) / spec.period + 0.5)
            if k >= 1 and k * spec.period <= spec.last
                and not b.consumed[k]
                and math.abs((now - b.at) - k * spec.period) <= TICK_MATCH then
                b.consumed[k] = true
                return true
            end
        end
    end
    return false
end

local function Bleed(id) return S.Which(id, BLEED_KEYS) end

local function TargetEnemy()
    local okE, exists = pcall(_G.UnitExists, "target")
    if not (okE and Plain(exists) and exists == true) then return false end
    local okA, attack = pcall(_G.UnitCanAttack, "player", "target")
    local okD, dead = pcall(_G.UnitIsDead, "target")
    if not (okA and Plain(attack) and okD and Plain(dead)) then return nil end
    return attack == true and dead ~= true
end

local function Decision(what, why, n)
    st.last = what .. (why and ("(" .. why .. ")") or "") .. (n and (" " .. n) or "")
    S.Note(m, st.last)
    if what == "shown" then st.shown = st.shown + 1 else st.held = st.held + 1 end
end

local function Decide(mark)
    for i = #marks, 1, -1 do if marks[i] == mark then table.remove(marks, i) end end
    local n = #mark.lines
    st.lastLines = n
    if not On() then Decision("held", "off"); return end
    if mark.why then Decision("held", mark.why); return end
    if mark.foreign then Decision("held", "other spell"); return end
    if st.deadlyPoison then Decision("held", "deadlyPoison"); return end
    PruneBleeds(mark.due)
    for _, b in ipairs(bleeds) do
        if BleedCollides(b.key, b.at, mark.due) then Decision("held", b.key); return end
    end
    for _, p in ipairs(periodic) do
        if not p.explained and p.at >= mark.due - EARLY - GUARD and p.at < mark.due - EARLY then
            Decision("held", "dot")
            return
        end
    end
    -- Probe 9: only from a clean window no other spell's line could share; no line at all is inconclusive.
    if mark.why == nil then
        S.Probe(9, n > 0 and "ok" or "?", n > 0 and (n .. " line" .. (n > 1 and "s" or "")) or "no line")
    end
    if n == 0 then Decision("held", "no line"); return end
    if #bleeds > 0 and n > 1 then Decision("held", "multiLines", n); return end
    local icon
    local get = C_Spell and C_Spell.GetSpellTexture
    if type(get) == "function" then
        local ok, tex = pcall(get, mark.rank)
        if ok and Plain(tex) then icon = tex end
    end
    if not S.Card({ title = "Death Mark", color = ROGUE_COLOR, icon = icon, lines = mark.lines, anchor = mark.anchor }) then
        Decision("held", "cards off"); return
    end
    S.Sound("sndDeathMark")
    Decision("shown", nil, n)
end
R.Decide = Decide

-- ---------------------------------------------------------------------------------------------
-- Native Energy step curves (cached per threshold for Shank 60/70/80% and Adrenaline Rush 50%)
-- ---------------------------------------------------------------------------------------------
local curves = {}
local function EnergyCurve(cap)
    if curves[cap] then return curves[cap] end
    local util = _G.C_CurveUtil
    local step = _G.Enum and _G.Enum.LuaCurveType and _G.Enum.LuaCurveType.Step
    if not (util and type(util.CreateCurve) == "function" and step) then return nil, "no C_CurveUtil" end
    local ok, cv = pcall(function()
        local c = util.CreateCurve()
        c:SetType(step)
        c:AddPoint(0, 1)
        c:AddPoint(cap, 1)
        c:AddPoint(math.min(1, cap + 0.001), 0)
        c:AddPoint(1, 0)
        return c
    end)
    if not ok then return nil, "curve refused" end
    curves[cap] = cv
    return cv
end

local function EvalEnergyCurve(cap)
    local get = _G.UnitPowerPercent
    local cv, why = EnergyCurve(cap)
    if type(get) ~= "function" then why = "no UnitPowerPercent" end
    if why then return nil, why end
    local power = _G.Enum and _G.Enum.PowerType and _G.Enum.PowerType.Energy or 3
    local okVal, val = pcall(get, "player", power, false, cv)
    if not okVal then return nil, "power refused" end
    return val, nil
end

local function ApplyShankGate(t, suppress, preShankReady)
    if not (t and t.shankReadyWrap and t.shankEnergyWrap) then return end
    local ready
    if preShankReady ~= nil then
        ready = (not suppress) and S.inCombat and preShankReady
    else
        ready = (not suppress) and S.inCombat and S.Knows("shank") == true
            and S.Castable("shank") and S.InRange("shank") ~= false
    end
    if not ready then
        if not t._shankZero then
            t.shankReadyWrap:SetAlpha(0)
            if t.left and t.left.glowTop then t.left.glowTop:SetAlpha(0) end
            t._shankZero = true
        end
        st.shankWhy = suppress and "suppressed" or (not S.inCombat and "ooc" or "cd")
        return
    end
    local cap = EffectiveShankCap()
    if cap >= 1 then
        if t._shankZero ~= "full" then
            t.shankEnergyWrap:SetAlpha(1)
            t.shankReadyWrap:SetAlpha(1)
            if t.left and t.left.glowTop then t.left.glowTop:SetAlpha(1) end
            t._shankZero = "full"
        end
        st.shankWhy = "always"
        return
    end
    local val, why = EvalEnergyCurve(cap)
    if why then
        if not t._shankZero then
            t.shankReadyWrap:SetAlpha(0)
            if t.left and t.left.glowTop then t.left.glowTop:SetAlpha(0) end
            t._shankZero = true
        end
        st.shankWhy = why
        Say("shankGate", why)
        return
    end
    local okSet = pcall(t.shankEnergyWrap.SetAlpha, t.shankEnergyWrap, val)
    if not okSet then
        if not t._shankZero then
            t.shankReadyWrap:SetAlpha(0)
            if t.left and t.left.glowTop then t.left.glowTop:SetAlpha(0) end
            t._shankZero = true
        end
        st.shankWhy = "alpha refused"
        Say("shankGate", st.shankWhy)
        return
    end
    t._shankZero = false
    t.shankReadyWrap:SetAlpha(1)
    if t.left and t.left.glowTop then pcall(t.left.glowTop.SetAlpha, t.left.glowTop, val) end
    st.shankWhy = "on"
end

local function ApplyRushGate(t, now, suppress, preArCastable)
    if not (t and t.rushReadyWrap and t.rushEnergyWrap) then return end
    -- Only control the right glow in Adrenaline Rush mode; Venom and Blade Flurry own their own right glow.
    if t.rightMode ~= "ar" then
        if t._rushState ~= "other" then
            t.rushReadyWrap:SetAlpha(0)
            if t.right and t.right.glowTop then t.right.glowTop:SetAlpha(1) end
            t._rushState = "other"
        end
        st.arWhy = "mode:" .. tostring(t.rightMode)
        return
    end
    local arActive = (st.arUntil or 0) > now
    local arCast = preArCastable
    if arCast == nil and (not suppress) and (not arActive) and S.inCombat
        and Db().rogueAdrenalineGate ~= false and S.Has("adrenalineRush") then
        arCast = S.Castable("adrenalineRush")
    end
    local want = (not suppress) and (not arActive)
        and S.inCombat and Db().rogueAdrenalineGate ~= false
        and S.Has("adrenalineRush") and arCast == true
    if not want then
        local stKey = arActive and "active" or "zero"
        if t._rushState ~= stKey then
            t.rushReadyWrap:SetAlpha(0)
            if t.right and t.right.glowTop then t.right.glowTop:SetAlpha(arActive and 1 or 0) end
            t._rushState = stKey
        end
        st.arWhy = arActive and "active" or (suppress and "suppressed"
            or (Db().rogueAdrenalineGate == false and "option")
            or (not S.Has("adrenalineRush") and "noTalent")
            or (not S.inCombat and "ooc") or "cd")
        return
    end
    local val, why = EvalEnergyCurve(C.AR_CAP)
    if why then
        if t._rushState ~= "zero" then
            t.rushReadyWrap:SetAlpha(0)
            if t.right and t.right.glowTop then t.right.glowTop:SetAlpha(0) end
            t._rushState = "zero"
        end
        st.arWhy = why
        Say("arGate", why)
        return
    end
    local okSet = pcall(t.rushEnergyWrap.SetAlpha, t.rushEnergyWrap, val)
    if not okSet then
        if t._rushState ~= "zero" then
            t.rushReadyWrap:SetAlpha(0)
            if t.right and t.right.glowTop then t.right.glowTop:SetAlpha(0) end
            t._rushState = "zero"
        end
        st.arWhy = "alpha refused"
        Say("arGate", st.arWhy)
        return
    end
    t._rushState = "curve"
    t.rushReadyWrap:SetAlpha(1)
    if t.right and t.right.glowTop then pcall(t.right.glowTop.SetAlpha, t.right.glowTop, val) end
    st.arWhy = "on"
end

-- ---------------------------------------------------------------------------------------------
-- Native AuraContainers (built OOC only; in combat only alpha changes).
-- ---------------------------------------------------------------------------------------------
local function AttachVenom(t)
    if t.venomBuilt or t.venomFailed then return end
    if S.Locked() then t.venomPending = true; return end
    t.venomPending = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t.venomFailed, st.venomWhy = true, whyA; return end
    local K = S.Kit()
    local ids = {}
    for _, id in ipairs(S.RANKS.venomBuff) do ids[id] = true end
    local ok, err = pcall(function()
        local wrap = CreateFrame("Frame", nil, t.right)
        wrap:SetAllPoints(t.right)
        -- Sit below the countdown overlay (+8) so the time and the foot line stay legible over the lit Venom texture.
        wrap:SetFrameLevel(t.right:GetFrameLevel() + 4)
        wrap:Show()
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetSize(1, 1)
        box:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraGroup("Venom", "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                local face = b:CreateTexture(nil, "ARTWORK")
                face:SetPoint("TOPLEFT", wrap, "TOPLEFT", 1, -1)
                face:SetPoint("BOTTOMRIGHT", wrap, "BOTTOMRIGHT", -1, 1)
                K.Crop(face, C.ICON - 2, C.H - 2)
                local get = C_Spell and C_Spell.GetSpellTexture
                if type(get) == "function" then
                    local okT, tex = pcall(get, S.RANKS.venomBuff[1])
                    if okT and tex then face:SetTexture(tex) end
                end
                face:SetShown(t.rightMode == "venom")
                t.venomFaces = t.venomFaces or {}
                t.venomFaces[#t.venomFaces + 1] = face
                -- No VNM plaque on the icon (no plaque over an icon; the lit Venom face, its
                -- time in the middle and the running foot line tell the window).
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        t.venomWrap, t.venomBox = wrap, box
    end)
    if not ok then
        t.venomFailed, st.venomWhy = true, tostring(err):sub(1, 32)
        S.RetryField(t, "venom", function() AttachVenom(t) end)
        return
    end
    t.venomBuilt, st.venomWhy = true, "built"
end

local function AttachGhostly(t)
    if t.ghostBuilt or t.ghostFailed then return end
    if S.Locked() then t.ghostPending = true; return end
    t.ghostPending = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t.ghostFailed, st.ghostWhy = true, whyA; return end
    local K = S.Kit()
    local ids = {}
    for _, id in ipairs(S.RANKS.ghostlyStrikeBuff or { 1329326 }) do ids[id] = true end
    local ok, err = pcall(function()
        local wrap = CreateFrame("Frame", nil, t.parent)
        wrap:SetSize(C.PLATE_W, K.BADGE_H)
        S.PlacePlaque(wrap, t.parent)
        wrap:SetFrameLevel(t.parent:GetFrameLevel() + 11)
        wrap:Show()
        wrap:SetAlpha(0)
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetSize(1, 1)
        box:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraGroup("GhostlyStrike", "HELPFUL|PLAYER", {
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
                -- Garrote, not Ambush (default.apl.json: Ghostly Strike is cast for it, and Ambush asks for a dagger).
                local word = K.PlaqueText(face, "GARROTE", K.PLAQUES.twist, K.BADGE_SIZE)
                word:SetPoint("CENTER", 0, K.TEXT_DROP)
                if K.FitPlaque then K.FitPlaque(word) end
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        t.ghostWrap, t.ghostBox = wrap, box
    end)
    if not ok then
        t.ghostFailed, st.ghostWhy = true, tostring(err):sub(1, 32)
        S.RetryField(t, "ghost", function() AttachGhostly(t) end)
        return
    end
    t.ghostBuilt, st.ghostWhy = true, "built"
end

-- Independent movable missing-aura chips (NO SLICE, NO POISON, NO RUPTURE, NO HEMO; Specs.lua S.ChipAnchor).
local CHIP_ORDER = { "slice", "poison", "rup", "hemo" }
R.NativeChip = S.NativeChip

-- A Death Mark build spends its combo points on Death Mark and Rupture; Slice and Dice only with all three points in
-- Improved Slice and Dice (wowsims rogue spec.ts useSliceAndDice). A rank not told counts as before.
local function SliceSkipped()
    if not S.Has("deathMark") then return false end
    local rank = S.TalentRank("improvedSliceAndDice")
    return rank ~= nil and rank < 3
end
local function SliceOn(anyTile)
    if anyTile == nil then anyTile = AnyTileOn() end
    return anyTile == true and Db().rogueSlice ~= false and S.Knows("sliceAndDice") ~= false and not SliceSkipped()
end
R.SliceOn = SliceOn

local function PoisonOn(assaOn)
    if assaOn == nil then assaOn = SpecOn("assa") end
    return assaOn == true and Db().roguePoison ~= false and S.Has("mutilate")
end
R.PoisonOn = PoisonOn

local function RuptureOn(assaOn, combatOn, subOn)
    if S.Knows("rupture") ~= true then return false end
    local db = Db()
    if assaOn == nil then
        local picked = AutoSpec()
        assaOn = SpecOn("assa", picked)
        combatOn = SpecOn("combat", picked)
        subOn = SpecOn("sub", picked)
    end
    if assaOn and db.rogueAssaRupture ~= false and S.Has("bloodSplatter") then return true end
    if combatOn and db.rogueCombatRupture == true then return true end
    if subOn and db.rogueSubRupture ~= false then return true end
    return false
end
R.RuptureOn = RuptureOn

local function HemoOn(subOn)
    if subOn == nil then subOn = SpecOn("sub") end
    return subOn == true and Db().rogueHemo ~= false and S.Has("hemorrhage")
end
R.HemoOn = HemoOn

local Update -- forward declaration for chip OnUnlock callbacks
local function OnChipUnlock(ch, on)
    if on or ch.frame then Update(ns.Now()) end
end

local chips = {}
chips.slice = S.ChipAnchor({
    key = "rogueSlice", label = L.ROGUE_SLICE_ANCHOR, class = "ROGUE", module = m,
    x = 0, y = C.SLICE_Y, w = C.SLICE_W, h = C.TAG_H,
    word = "NO SLICE", decor = "sliceAndDice",
    group = "Slice", unit = "player", filter = "HELPFUL|PLAYER", ranks = "sliceAndDice",
    enabled = function() return SliceOn() end,
    onUnlock = function(on) OnChipUnlock(chips.slice, on) end,
})
chips.poison = S.ChipAnchor({
    key = "roguePoison", label = L.ROGUE_POISON_ANCHOR, class = "ROGUE", ownerKey = "rogueAssaTile", module = m,
    x = -54, y = S.CHIP_ROW2_Y, w = C.POISON_W, h = C.TAG_H,
    word = "NO POISON", decor = 2818,
    group = "Poison", unit = "target", filter = "HARMFUL", ranks = "poisonDebuffs",
    enabled = function() return PoisonOn() end,
    onUnlock = function(on) OnChipUnlock(chips.poison, on) end,
})
chips.rup = S.ChipAnchor({
    key = "rogueRupture", label = L.ROGUE_RUP_ANCHOR, class = "ROGUE", module = m,
    x = 54, y = S.CHIP_ROW2_Y, w = C.RUP_W, h = C.TAG_H,
    word = "NO RUPTURE", decor = "rupture",
    group = "Rupture", unit = "target", filter = "HARMFUL|PLAYER", ranks = "rupture",
    enabled = function() return RuptureOn() end,
    onUnlock = function(on) OnChipUnlock(chips.rup, on) end,
})
chips.hemo = S.ChipAnchor({
    key = "rogueHemo", label = L.ROGUE_HEMO_ANCHOR, class = "ROGUE", ownerKey = "rogueSubTile", module = m,
    x = -54, y = S.CHIP_ROW2_Y, w = C.HEMO_W, h = C.TAG_H,
    word = "NO HEMO", decor = "hemorrhage",
    group = "Hemorrhage", unit = "target", filter = "HARMFUL|PLAYER", ranks = "hemorrhage",
    enabled = function() return HemoOn() end,
    onUnlock = function(on) OnChipUnlock(chips.hemo, on) end,
})
R.chips = chips
R.slice, R.sliceAnchor, R.EnsureSlice = chips.slice, chips.slice.anchor, chips.slice.Ensure
R.poison, R.poisonAnchor = chips.poison, chips.poison.anchor
R.rup, R.rupAnchor = chips.rup, chips.rup.anchor
R.hemo, R.hemoAnchor = chips.hemo, chips.hemo.anchor

-- ---------------------------------------------------------------------------------------------
-- Tile construction (shared Row layout across Assassination, Combat and Subtlety).
-- ---------------------------------------------------------------------------------------------
local function Field(parent, point, x)
    local K = S.Kit()
    local f = S.Field(parent, C.H)
    f:SetSize(C.ICON, C.H)
    f:SetPoint(point, parent, point, x, 0)
    K.Crop(f.icon, C.ICON - 2, C.H - 2)
    local glowWrap = CreateFrame("Frame", nil, f)
    glowWrap:SetAllPoints(f)
    local _, pick = K.Glow(glowWrap, nil, C.ICON, C.H)
    f.glowTop, f.glow = glowWrap, pick
    pick("none")
    return f
end

local function BuildTile(parent, spec, isSample, anchor)
    local K = S.Kit()
    if not K then return nil end
    local t = { parent = parent, spec = spec, isSample = isSample, anchor = anchor }
    K.Solid(parent, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
    local middle = K.Solid(parent, "BORDER", INK)
    middle:SetPoint("TOPLEFT", C.ICON + 1, -1)
    middle:SetPoint("BOTTOMRIGHT", -(C.ICON + 1), 1)
    t.left = Field(parent, "TOPLEFT", 0)
    t.right = Field(parent, "TOPRIGHT", 0)

    -- The right window's time in the middle and its running foot line (no shaded box at the top left,
    -- no bar over the icon), on one layer over the native Venom face (+4) and the sweep.
    local over = CreateFrame("Frame", nil, t.right)
    over:SetAllPoints(t.right)
    over:SetFrameLevel(t.right:GetFrameLevel() + 8)
    t.over = over
    t.right.hpOver = over
    t.seconds = S.FieldTime(t.right)
    t.run = S.FieldRun(t.right, "run")
    S.SetTime(t.right, nil)

    t.plates = {}
    for _, kind in ipairs({ "wait", "twist", "swing" }) do
        local plate, text = K.Plate(parent, K.PLAQUES[kind], "", C.PLATE_W, K.BADGE_H, K.BADGE_SIZE)
        S.PlacePlaque(plate, parent)
        plate:SetFrameLevel(parent:GetFrameLevel() + 6)
        plate:Hide()
        t.plates[kind] = { plate = plate, text = text }
    end

    -- No marks under the plaque (two marks that only doubled "ready" and the window).

    -- Combat: native <= 50% Energy RUSH plaque (level +10, above SHANK at +9 so the 5 min CD wins at <= 50%).
    if spec == "combat" then
        local rReady = CreateFrame("Frame", nil, parent)
        rReady:SetSize(C.PLATE_W, K.BADGE_H)
        S.PlacePlaque(rReady, parent)
        rReady:SetFrameLevel(parent:GetFrameLevel() + 10)
        local rEnergy = CreateFrame("Frame", nil, rReady)
        rEnergy:SetAllPoints(rReady)
        local rPlate = K.Plate(rEnergy, K.PLAQUES.twist, "RUSH", C.PLATE_W, K.BADGE_H, K.BADGE_SIZE)
        rPlate:SetAllPoints(rEnergy)
        rPlate:Show()
        if isSample then
            rReady:Hide()
        else
            rReady:Show(); rReady:SetAlpha(0)
            rEnergy:Show(); rEnergy:SetAlpha(0)
        end
        t.rushReadyWrap, t.rushEnergyWrap = rReady, rEnergy
    end

    -- Native Energy-gated SHANK plaque overlay (level +9, below Ghostly Strike GARROTE at +11).
    local readyWrap = CreateFrame("Frame", nil, parent)
    readyWrap:SetSize(C.PLATE_W, K.BADGE_H)
    S.PlacePlaque(readyWrap, parent)
    readyWrap:SetFrameLevel(parent:GetFrameLevel() + 9)
    local energyWrap = CreateFrame("Frame", nil, readyWrap)
    energyWrap:SetAllPoints(readyWrap)
    local shankPlate = K.Plate(energyWrap, K.PLAQUES.twist, "SHANK", C.PLATE_W, K.BADGE_H, K.BADGE_SIZE)
    shankPlate:SetAllPoints(energyWrap)
    shankPlate:Show()
    if isSample then
        readyWrap:Hide()
    else
        readyWrap:Show(); readyWrap:SetAlpha(0)
        energyWrap:Show(); energyWrap:SetAlpha(0)
    end
    t.shankReadyWrap, t.shankEnergyWrap = readyWrap, energyWrap

    function t.Lay()
        local side = S.GlowRoom(C.ICON, C.H)
        local w = math.max(C.W, 2 * C.ICON + C.PLATE_W + 2 * side)
        parent:SetSize(w, C.H)
        t.width = w
        t.layKind = S.GlowKind()
        return w
    end
    t.Lay()

    if not isSample then
        AttachVenom(t)
        if spec == "sub" then AttachGhostly(t) end
        if t.Lay and not S.Locked() then t.Lay() end
    end
    return t
end
R.BuildTile = BuildTile

local function MarkLeft(now)
    local best = 0
    for _, mark in ipairs(marks) do
        local left = mark.due - now
        if left > best then best = left end
    end
    return best
end
R.MarkLeft = MarkLeft

local function VenomLeft(now) return math.max(0, (st.venomUntil or 0) - now) end
local function ArLeft(now) return math.max(0, (st.arUntil or 0) - now) end
local function BfLeft(now) return math.max(0, (st.bfUntil or 0) - now) end
R.VenomLeft, R.ArLeft, R.BfLeft = VenomLeft, ArLeft, BfLeft

local function RiposteReady()
    if Db().rogueRiposte == false or not S.Has("riposte") then return false end
    return S.Castable("riposte") and S.InRange("riposte") ~= false
end

local PLAQUE_SAY_KEY = { assa = "plaque:assa", combat = "plaque:combat", sub = "plaque:sub" }
local WINDOW_WHY = { venom = "window:venom", ar = "window:ar", flurry = "window:flurry", dm = "window:dm", none = "window:none" }

local function Paint(t, now, isPreview, preShankReady, preRiposteReady, preArCastable)
    local K = S.Kit()
    local spec = t.spec or "sub"
    local mode = t.rightMode or RightMode(spec)
    local shankReady = isPreview
        or (preShankReady ~= nil and preShankReady)
        or (preShankReady == nil and S.Knows("shank") == true and S.Castable("shank") and S.InRange("shank") ~= false)
    local riposteReady
    if isPreview or spec ~= "combat" or not S.inCombat then
        riposteReady = false
    elseif preRiposteReady ~= nil then
        riposteReady = preRiposteReady
    else
        riposteReady = RiposteReady()
    end

    -- A window on the right field runs (its time in the middle and a foot line in "läuft"; it does
    -- not light, nothing on it is to be pressed then). Venom, Death Mark, Adrenaline Rush and Blade Flurry alike.
    local rightLeft, rightDur, rightWord = 0, 1, nil
    if isPreview then
        -- Live HUD preview / unlock with rightMode == "none" stays honest (no fake timer over an empty slot).
        if t.isSample or mode ~= "none" then
            if mode == "venom" or (t.isSample and spec == "assa") then
                rightLeft, rightDur, rightWord = 4.2, C.VENOM_DUR, "VENOM"
            elseif mode == "flurry" then
                rightLeft, rightDur, rightWord = 11.4, C.BF_DUR, "FLURRY"
            elseif mode == "ar" or (t.isSample and spec == "combat") then
                rightLeft, rightDur, rightWord = 11.4, C.AR_DUR, "ADRENALINE"
            else
                rightLeft, rightDur, rightWord = 3.8, DURATION, "DEATH MARK"
            end
        end
    elseif mode == "mark" then
        rightLeft, rightDur, rightWord = MarkLeft(now), DURATION, "DEATH MARK"
    elseif mode == "ar" then
        rightLeft, rightDur, rightWord = ArLeft(now), C.AR_DUR, "ADRENALINE"
    elseif mode == "flurry" then
        rightLeft, rightDur, rightWord = BfLeft(now), C.BF_DUR, "FLURRY"
    elseif mode == "venom" then
        rightLeft, rightDur, rightWord = VenomLeft(now), C.VENOM_DUR, "VENOM"
    end

    local word, kind
    if riposteReady then
        word, kind = "RIPOSTE", "twist"
    elseif rightLeft > 0 then
        -- An open window (filled green, "Fenster offen"); gold is for pressing now (RIPOSTE, SHANK, RUSH).
        word, kind = rightWord, "swing"
    elseif shankReady then
        word, kind = "READY", "wait"
    else
        word, kind = "WAIT", "wait"
    end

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

    local arGateLit = (not isPreview) and mode == "ar" and rightLeft <= 0 and S.inCombat
        and Db().rogueAdrenalineGate ~= false and S.Has("adrenalineRush")
        and (preArCastable ~= nil and preArCastable or (preArCastable == nil and S.Castable("adrenalineRush")))
    S.Lit(t.left, shankReady)
    S.Lit(t.right, rightLeft > 0 or arGateLit)
    t.fieldR = rightLeft > 0 and "run" or (arGateLit and "ready" or "wait")

    if t.Lay and t.layKind ~= S.GlowKind() and not S.Locked() then
        local w = t.Lay()
        if t.anchor then t.anchor.w = w end
    end

    -- The glow follows the word that says now: Shank, or Adrenaline Rush to be cast; a running window
    -- shows its foot line instead.
    local glowLOn = (shankReady and not isPreview and not riposteReady)
    local glowROn = arGateLit and not riposteReady and rightLeft <= 0
    local gk, gc = S.GlowKind(), S.GlowColor()
    if t.glowPrevL ~= glowLOn or t.glowPrevR ~= glowROn or t.glowPrevK ~= gk or t.glowPrevC ~= gc then
        t.glowL = glowLOn and gk or "none"
        t.glowR = glowROn and gk or "none"
        t.left.glow(t.glowL, gc)
        t.right.glow(t.glowR, gc)
        t.glowPrevL, t.glowPrevR, t.glowPrevK, t.glowPrevC = glowLOn, glowROn, gk, gc
    end

    if not (isPreview or t.isSample) then
        local why = riposteReady and "riposte"
            or (rightLeft > 0 and (WINDOW_WHY[mode] or ("window:" .. mode)))
            or (shankReady and "shank:ready")
            or (S.Knows("shank") ~= true and "shank:unknown")
            or (not S.Castable("shank") and "shank:cd")
            or (S.InRange("shank") == false and "shank:range")
            or "shank:ready"
        if t.saidWord ~= word or t.saidWhy ~= why then
            t.saidWord, t.saidWhy = word, why
            Say(PLAQUE_SAY_KEY[spec] or ("plaque:" .. spec), word .. " " .. why)
        end
        if spec == "combat" then
            st.riposteWhy = riposteReady and "ready"
                or (Db().rogueRiposte == false and "option")
                or (not S.Has("riposte") and "noTalent")
                or (not S.inCombat and "ooc") or "idle"
        end
    end

    local sweep = rightLeft <= 0
    if t.right.cooldown and t.sweepShown ~= sweep then
        t.right.cooldown:SetAlpha(sweep and 1 or 0)
        t.sweepShown = sweep
    end
    if rightLeft > 0 then
        S.SetTime(t.right, rightLeft)
        S.SetRun(t.right, rightLeft / rightDur, "run")
    else
        S.SetTime(t.right, nil)
        S.SetRun(t.right, nil)
    end

    if t.ghostWrap then
        local showGhost = (not isPreview) and S.inCombat and Db().rogueGhostly ~= false and S.Has("ghostlyStrike")
        S.Visible(t.ghostWrap, showGhost)
    end
end
R.Paint = Paint

-- ---------------------------------------------------------------------------------------------
-- Anchors & tile instances (one per spec; only enabled spec(s) build & show).
-- ---------------------------------------------------------------------------------------------
local tiles = {}
local anchors = {}
local unlocked = {}
R.tiles, R.anchors = tiles, anchors

local ANCHOR_NAMES = { assa = L.ROGUE_TILE_ASSA, combat = L.ROGUE_TILE_COMBAT, sub = L.ROGUE_TILE_SUB }
for _, spec in ipairs(SPEC_ORDER) do
    local meta = SPEC_META[spec]
    local a = S.Anchor(meta.anchorKey, ANCHOR_NAMES[spec], 0, meta.anchorY, C.W, C.H)
    a.module = m
    a.enabled = function() return SpecOn(spec) end
    a.bottomExtra = function() return S.ChipBottomExtra(a, "ROGUE") end
    a.OnUnlock = function(on)
        unlocked[spec] = on == true
        if not S.inCombat then Update(ns.Now()) end
    end
    anchors[spec] = a
end
R.anchor = anchors.sub

local function SetRight(t)
    local mode = RightMode(t.spec)
    t.rightMode = mode
    if mode == "mark" then
        S.SetIcon(t.right, "deathMark")
    elseif mode == "ar" then
        S.SetIcon(t.right, "adrenalineRush")
    elseif mode == "flurry" then
        S.SetIcon(t.right, "bladeFlurry")
    elseif mode == "venom" then
        S.SetIcon(t.right, "venomBuff")
    else
        t.right.icon:SetTexture(nil)
    end
    if t.venomFaces then
        for _, face in ipairs(t.venomFaces) do face:SetShown(mode == "venom") end
    end
    if mode ~= "mark" and mode ~= "ar" and mode ~= "flurry" and t.right.cooldown and t.right.cooldown.Clear then
        pcall(t.right.cooldown.Clear, t.right.cooldown)
    end
end
R.SetRight = SetRight

local function SweepTile(t)
    if not t then return end
    if t.left and t.left.cooldown then t.sweepL = S.Sweep(t.left.cooldown, "shank") end
    if t.right and t.right.cooldown then
        if t.rightMode == "mark" then t.sweepR = S.Sweep(t.right.cooldown, "deathMark")
        elseif t.rightMode == "ar" then t.sweepR = S.Sweep(t.right.cooldown, "adrenalineRush")
        elseif t.rightMode == "flurry" then t.sweepR = S.Sweep(t.right.cooldown, "bladeFlurry")
        else t.sweepR = nil end
    end
end

local function Sweeps()
    if not ns.ClassDisplaysEnabled() then return end
    for _, spec in ipairs(SPEC_ORDER) do SweepTile(tiles[spec]) end
end

local function EnsureTile(spec)
    if tiles[spec] then return tiles[spec] end
    if not (S.Active(m) and SpecOn(spec)) then return nil end
    if S.Locked() then return nil end
    local a = anchors[spec]
    local f = S.AnchorFrame(a)
    local t = BuildTile(f, spec, false, a)
    if t then
        t.frame = f
        t.anchor = a
        a.w = t.width
        S.SetIcon(t.left, "shank")
        SetRight(t)
        SweepTile(t)
        S.Visible(f, false)
        tiles[spec] = t
    end
    return t
end

local function Tile(spec)
    if spec then return EnsureTile(spec) end
    local picked = AutoSpec()
    if picked and SpecOn(picked) then return EnsureTile(picked) end
    for _, k in ipairs(SPEC_ORDER) do
        if SpecOn(k) then return EnsureTile(k) end
    end
    return nil
end
R.Tile = Tile

local function FlushPending(t)
    if not t or S.Locked() then return end
    if t.venomPending then AttachVenom(t) end
    if t.ghostPending then AttachGhostly(t) end
end

local function UpdateSpec(spec, now, on)
    local t = tiles[spec] or (on and EnsureTile(spec)) or nil
    if not t then return end
    local show = on and S.inCombat
    t.tileShown = show
    if show then
        local shankReady = S.Knows("shank") == true and S.Castable("shank") and S.InRange("shank") ~= false
        local riposte = spec == "combat" and RiposteReady() or false
        local arCast = nil
        if spec == "combat" and (t.rightMode or RightMode(spec)) == "ar"
            and Db().rogueAdrenalineGate ~= false and S.Has("adrenalineRush") then
            arCast = S.Castable("adrenalineRush")
        end
        Paint(t, now, false, shankReady, riposte, arCast)
        ApplyShankGate(t, riposte, shankReady)
        if spec == "combat" then ApplyRushGate(t, now, riposte, arCast) end
        S.Visible(t.frame, true)
    elseif unlocked[spec] and on then
        t._shankZero, t._rushState = nil, nil
        Paint(t, now, true)
        if t.shankReadyWrap then t.shankReadyWrap:SetAlpha(0) end
        if t.rushReadyWrap then t.rushReadyWrap:SetAlpha(0) end
        if t.ghostWrap then S.Visible(t.ghostWrap, false) end
        if t.left and t.left.glowTop then t.left.glowTop:SetAlpha(1) end
        if t.right and t.right.glowTop then t.right.glowTop:SetAlpha(1) end
        S.Visible(t.frame, true)
    else
        t._shankZero, t._rushState = nil, nil
        S.Visible(t.frame, false)
        if t.shankReadyWrap then t.shankReadyWrap:SetAlpha(0) end
        if t.rushReadyWrap then t.rushReadyWrap:SetAlpha(0) end
        if t.ghostWrap then S.Visible(t.ghostWrap, false) end
    end
    if not S.Locked() then
        -- The parent mutes the tile. The native overlays follow its saved spec
        -- so a pre-pull pause need not change their hierarchy in combat.
        local configured = on or (not ns.ClassDisplaysEnabled() and R.SpecOn(spec))
        if t.venomWrap then t.venomWrap:SetShown(configured and S.Has("venom")) end
        if t.ghostWrap then t.ghostWrap:SetShown(configured and Db().rogueGhostly ~= false and S.Has("ghostlyStrike")) end
        if t.Lay and t.layKind ~= S.GlowKind() then
            local w = t.Lay()
            if t.anchor then t.anchor.w = w end
        end
    end
end

local function ChipOffReason(key, assaOn, combatOn, subOn)
    local db = Db()
    if key == "slice" then
        if db.rogueSlice == false then return "option" end
        if S.Knows("sliceAndDice") == false then return "noSpell:sliceAndDice" end
        if (assaOn or combatOn or subOn) and SliceSkipped() then return "deathMark:noImpSlice" end
        return "noTile"
    elseif key == "poison" then
        if not assaOn then return "spec" end
        if db.roguePoison == false then return "option" end
        return "noTalent:mutilate"
    elseif key == "rup" then
        if S.Knows("rupture") ~= true then return "noSpell:rupture" end
        if assaOn and db.rogueAssaRupture ~= false and not S.Has("bloodSplatter") then return "noTalent:bloodSplatter" end
        if not (assaOn or combatOn or subOn) then return "noTile" end
        return "option"
    else
        if not subOn then return "spec" end
        if db.rogueHemo == false then return "option" end
        return "noTalent:hemorrhage"
    end
end

local CHIP_ARM_KEY = { slice = "sliceArmWhy", poison = "poisonArmWhy", rup = "rupArmWhy", hemo = "hemoArmWhy" }
local CHIP_SAY_KEY = { slice = "chip:slice", poison = "chip:poison", rup = "chip:rup", hemo = "chip:hemo" }

local function ApplyOneChip(key, want, enemy, assaOn, combatOn, subOn)
    local ch = chips[key]
    local showLive, winShown = ch.Apply(want, enemy == true)
    local reason
    if showLive then
        reason = "armed"
    elseif not want then
        reason = ChipOffReason(key, assaOn, combatOn, subOn)
    elseif not S.inCombat then
        reason = "ooc"
    elseif ch.win == nil then
        reason = ch.pending and "fight" or (ch.failed and "failed" or "unbuilt")
    elseif not winShown then
        reason = "fight"
    elseif enemy == nil then
        reason = "target?"
    else
        reason = "noEnemy"
    end
    ch.armWhy = reason
    local armKey = CHIP_ARM_KEY[key]
    if st[armKey] ~= reason then
        st[armKey] = reason
        Say(CHIP_SAY_KEY[key], reason)
    end
end

local function UpdateChips(assaOn, combatOn, subOn)
    local anyOn = assaOn or combatOn or subOn
    local wSlice = SliceOn(anyOn)
    local wPoison = PoisonOn(assaOn)
    local wRup = RuptureOn(assaOn, combatOn, subOn)
    local wHemo = HemoOn(subOn)
    local enemy = (S.inCombat and (wSlice or wPoison or wRup or wHemo)) and TargetEnemy() or nil
    ApplyOneChip("slice", wSlice, enemy, assaOn, combatOn, subOn)
    ApplyOneChip("poison", wPoison, enemy, assaOn, combatOn, subOn)
    ApplyOneChip("rup", wRup, enemy, assaOn, combatOn, subOn)
    ApplyOneChip("hemo", wHemo, enemy, assaOn, combatOn, subOn)
end

Update = function(now)
    now = now or ns.Now()
    if not S.Active(m) then return end
    local picked = AutoSpec()
    local assaOn = SpecOn("assa", picked)
    local combatOn = SpecOn("combat", picked)
    local subOn = SpecOn("sub", picked)
    UpdateSpec("assa", now, assaOn)
    UpdateSpec("combat", now, combatOn)
    UpdateSpec("sub", now, subOn)
    UpdateChips(assaOn, combatOn, subOn)
end
R.Update = Update

local driver = CreateFrame("Frame")
driver:Hide()
R.driver = driver
local acc = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc < C.TICK then return end
    if acc < 0.2 then
        local now = ns.Now()
        if not (#marks > 0 or (st.venomUntil or 0) > now or (st.arUntil or 0) > now or (st.bfUntil or 0) > now) then
            return
        end
    end
    acc = 0
    if not (ns.db and S.Active(m) and S.inCombat) then driver:Hide(); return end
    local on = AnyTileOn()
    local ok, err = pcall(Update, ns.Now())
    if not ok then Fail(err) end
    if not on then driver:Hide() end
end)
local function Drive(on) if on and AnyTileOn() then driver:Show() else driver:Hide() end end

local function RefreshTargetContainers()
    st.targetPending = not ns.ClassDisplaysEnabled()
    if st.targetPending then return end
    if PoisonOn() then chips.poison.RefreshTarget() end
    if RuptureOn() then chips.rup.RefreshTarget() end
    if HemoOn() then chips.hemo.RefreshTarget() end
end

function m.OnOptionCombat()
    Drive(S.inCombat)
    if st.targetPending then RefreshTargetContainers() end
    if ns.ClassDisplaysOn() then Sweeps() end
    local ok, err = pcall(Update, ns.Now())
    if not ok then Fail(err) end
end

function m.OnEvent(_, event, a1, a2, a3, a4)
    local now = ns.Now()
    if event == "PLAYER_DEAD" then
        st.venomUntil, st.arUntil, st.bfUntil = 0, 0, 0
        if S.inCombat and ns.ClassDisplaysOn() then Update(now) end
        return
    end
    if event == "PLAYER_TARGET_CHANGED" then
        for _, mark in ipairs(marks) do mark.why = mark.why or "target changed" end
        RefreshTargetContainers()
        if S.inCombat then Update(now) end
        return
    end
    if event == "SPELL_UPDATE_COOLDOWN" then
        if not ns.ClassDisplaysEnabled() then return end
        S.CooldownEvent(a1, a2, a3, a4)
        Sweeps()
        return
    end
    if event == "SPELL_UPDATE_USABLE" then
        if S.inCombat and S.Has("riposte") and SpecOn("combat") then UpdateSpec("combat", now, true) end
        return
    end
    if event == "UNIT_INVENTORY_CHANGED" then
        if Plain(a1) and a1 == "player" then ReadEnchants() end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        Drive(S.inCombat)
        ReadEnchants()
        for _, spec in ipairs(SPEC_ORDER) do if SpecOn(spec) then EnsureTile(spec) end end
        Update(now)
        return
    end
    if event ~= "UNIT_SPELLCAST_SUCCEEDED" or not (Plain(a3) and type(a3) == "number") then return end
    local spell = a3
    -- Keep absolute cast deadlines even with the tile hidden. Never restart a
    -- window on resume, and leave the separate Death Mark payout to On().
    if S.Is("shank", spell) then
        local w = S.Watch("shank")
        if w then w.base = S.Has("flashOfSteel") and C.SHANK_CD_FOS or C.SHANK_CD end
        S.Cast("shank")
        if S.Has("venom") then st.venomUntil = now + C.VENOM_DUR end
    elseif S.Is("preparation", spell) then
        -- Forever hotfix (wowsims/forever PR #1431).
        S.ResetCooldown("shank")
        S.Note(m, "prep: shank reset")
    elseif S.Is("adrenalineRush", spell) then
        S.Cast("adrenalineRush")
        st.arUntil = now + C.AR_DUR
    elseif S.Is("bladeFlurry", spell) then
        S.Cast("bladeFlurry")
        st.bfUntil = now + C.BF_DUR
    elseif S.Is("riposte", spell) then
        S.Cast("riposte")
        if ns.ClassDisplaysOn() and S.inCombat then Update(now) end
        return
    elseif S.Is("deathMark", spell) then
        st.rank = spell
        for _, other in ipairs(marks) do other.why = "recast" end
        local mark = { at = now, due = now + DURATION, lines = {}, rank = spell }
        if #marks > 0 then mark.why = "recast" end
        marks[#marks + 1] = mark
        S.Note(m, "cast " .. spell)
        ns.After(DURATION + LATE + FRAME_LATER, function() Decide(mark) end)
    else
        local bleed = Bleed(spell)
        if not bleed then return end
        PruneBleeds(now)
        bleeds[#bleeds + 1] = { key = bleed, at = now, consumed = {} }
        if #bleeds > 12 then table.remove(bleeds, 1) end
        return
    end
    if not ns.ClassDisplaysOn() then return end
    Sweeps()
    if S.inCombat then Update(now) end
end

function m.OnLine(_, now, event, text, identity, spellID, readable)
    if identity == false or event ~= "SPELL_PERIODIC_DAMAGE" then return end
    local named = spellID or readable
    local foreign = named ~= nil and not S.Is("deathMark", named)
    periodic[#periodic + 1] = { at = now, explained = MatchesBleedTick(now) }
    while periodic[1] and now - periodic[1].at > GUARD + DURATION do table.remove(periodic, 1) end
    for _, mark in ipairs(marks) do
        if now >= mark.due - EARLY and now <= mark.due + LATE then
            if foreign then mark.foreign = true end
            mark.lines[#mark.lines + 1] = text
            mark.anchor = mark.anchor or (ns.CaptureMessageAnchor and ns.CaptureMessageAnchor()) or nil
        end
    end
end

function m.OnCombat(_, entering)
    Drive(entering)
    if entering then
        -- Keep bleeds cast just before combat entry (e.g. Garrote opener from Stealth, <= 2 s ago).
        local now = ns.Now()
        for i = #bleeds, 1, -1 do
            if now - bleeds[i].at > 2 then table.remove(bleeds, i) end
        end
        RefreshTargetContainers()
        Update(now)
        return
    end
    ReadEnchants()
    for _, spec in ipairs(SPEC_ORDER) do FlushPending(tiles[spec]) end
    Update(ns.Now())
end

function m.OnProfile()
    if not S.Active(m) then return end
    Drive(S.inCombat)
    ReadEnchants()
    for _, spec in ipairs(SPEC_ORDER) do
        if SpecOn(spec) then EnsureTile(spec) end
        local t = tiles[spec]
        if t then
            FlushPending(t)
            S.SetIcon(t.left, "shank")
            SetRight(t)
            SweepTile(t)
        end
    end
    Update(ns.Now())
    S.SyncMains("ROGUE")
end

-- ---------------------------------------------------------------------------------------------
-- /hc check diagnostic report (every part <= 74 chars, every wrapped line <= 80 chars).
-- ---------------------------------------------------------------------------------------------
local function TF(v) return v == true and "T" or (v == false and "F" or "?") end
local function Vis(f)
    if not f then return "-" end
    local okS, shown = pcall(f.IsShown, f)
    local okA, alpha = pcall(f.GetAlpha, f)
    if not (okS and Plain(shown)) then return "?" end
    if shown ~= true then return "F" end
    if okA and Plain(alpha) and type(alpha) == "number" then return alpha > 0 and "T" or "F" end
    return "T"
end
local function Box(t, key, why)
    if not t then return "-" end
    if t[key .. "Built"] then return "built" end
    if t[key .. "Failed"] then return "failed:" .. tostring(why):sub(1, 20) end
    if t[key .. "Pending"] then return "pending" end
    return "none"
end
local function Sw(v) return v == nil and "-" or TF(v) end
local function Coord(v) return type(v) == "number" and ("%.0f"):format(v) or "-" end

local OPTS = {
    "rogueAssaTile", "rogueCombatTile", "rogueSubTile", "rogueShankAt", "rogueSlice",
    "roguePoison", "rogueAssaRupture", "rogueAdrenalineGate", "rogueRiposte", "rogueCombatRupture",
    "rogueGhostly", "rogueHemo", "rogueSubRupture", "rogueDeathMark", "sndDeathMark",
}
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

local function CardWhy()
    local db = ns.db
    if not db then return false, "noDb" end
    if not ns.ProcCardsOn(db) then return false, "addonOff" end
    if db.rogueDeathMark == false then return false, "option" end
    if not S.Has("deathMark") then return false, S.Talent("deathMark") == nil and "talent?" or "noTalent:deathMark" end
    return true, "on"
end
R.CardWhy = CardWhy

-- Consistent with SpecWhy / AutoSpec so the /hc check header (HC modules / SP rogue:) matches the detail block.
function m.State()
    if AnyTileOn() or (CardWhy()) then return true, nil end
    local db = Db()
    if db.rogueAssaTile == "off" and db.rogueCombatTile == "off" and db.rogueSubTile == "off" then
        return false, "option:allOff"
    end
    local _, why = AutoSpec()
    return false, why or "noSpecTalent"
end

function m.Check(_, add)
    local auto, autoWhy = AutoSpec()
    add("spec=" .. tostring(auto or "none") .. " why=" .. autoWhy)
    add("mut=" .. TF(S.Talent("mutilate")) .. " venom=" .. TF(S.Talent("venom"))
        .. " bs=" .. TF(S.Talent("bloodSplatter")) .. " shank=" .. TF(S.Knows("shank")))
    add("ar=" .. TF(S.Talent("adrenalineRush")) .. " bf=" .. TF(S.Talent("bladeFlurry"))
        .. " rip=" .. TF(S.Talent("riposte")) .. " fos=" .. TF(S.Talent("flashOfSteel")))
    add("dm=" .. TF(S.Talent("deathMark")) .. " gs=" .. TF(S.Talent("ghostlyStrike"))
        .. " hemo=" .. TF(S.Talent("hemorrhage")) .. " bk=" .. TF(S.Talent("bootKnife"))
        .. " isnd=" .. tostring(S.TalentRank("improvedSliceAndDice") or "?"))
    local db = Db()
    for _, spec in ipairs(SPEC_ORDER) do
        local on, why = SpecWhy(spec)
        add(spec .. "=" .. tostring(db[SPEC_META[spec].tileOpt]) .. "/" .. (on and "on" or "off") .. " why=" .. why)
    end
    local effCap, isAuto = EffectiveShankCap()
    if AnyTileOn() then
        add(("shank=%s cap=%s%d%%"):format(st.shankWhy, isAuto and "auto:" or "", math.floor(effCap * 100 + 0.5)))
    end
    local wantChip = {
        slice = SliceOn(),
        poison = PoisonOn(),
        rup = RuptureOn(),
        hemo = HemoOn(),
    }
    for _, key in ipairs(CHIP_ORDER) do
        local ch = chips[key]
        -- A NO SLICE left out for the talents says so, even where it was never built.
        if wantChip[key] or ch.built or ch.failed or ch.pending or (key == "slice" and SliceSkipped()) then
            add(ch.CheckLine(key, st[key .. "ArmWhy"]))
        end
    end
    for _, spec in ipairs(SPEC_ORDER) do
        local on = SpecOn(spec)
        local t = tiles[spec]
        if on or t then
            local mode = t and t.rightMode or RightMode(spec)
            local a = anchors[spec]
            add(spec .. "Tile=" .. (t and "built" or (S.Locked() and "fight" or "unbuilt")) .. " right=" .. mode)
            if t then
                add(("%s:vis=%s plaque=%s/%s glow=%s/%s R=%s"):format(spec, Vis(t.frame), tostring(t.word or "-"),
                    tostring(t.kind or "-"), tostring(t.glowL or "none"), tostring(t.glowR or "none"),
                    tostring(t.fieldR or "-")))
                add(("%s:pos=%s,%s w=%s sw=%s/%s"):format(spec, Coord(db[a.key .. "X"]), Coord(db[a.key .. "Y"]),
                    Coord(t.width), Sw(t.sweepL), Sw(t.sweepR)))
                if spec == "assa" then
                    add("assaBox:v=" .. Box(t, "venom", st.venomWhy))
                elseif spec == "combat" then
                    add("combatGate:ar=" .. st.arWhy .. " rip=" .. st.riposteWhy)
                    add("combatBox:v=" .. Box(t, "venom", st.venomWhy))
                else
                    add("subBox:v=" .. Box(t, "venom", st.venomWhy) .. " g=" .. Box(t, "ghost", st.ghostWhy))
                end
            end
        end
    end
    local cardOn, cardWhy = CardWhy()
    add("card=" .. (cardOn and "on" or "off") .. " why=" .. cardWhy)
    if st.rank then add("rank=" .. st.rank) end
    if st.enchants and st.enchants ~= "none" then add("ench=" .. st.enchants) end
    local now = ns.Now()
    if #marks > 0 then
        local mark = marks[#marks]
        add(string.format("window=%.1fs", mark.due - now) .. (mark.why and (" " .. mark.why) or ""))
    else
        add("window=none")
    end
    if st.lastLines then add("lines=" .. st.lastLines) end
    add("shown=" .. st.shown .. " held=" .. st.held)
    Opts(add)
    if st.last then add("last=" .. st.last) end
end

-- ---------------------------------------------------------------------------------------------
-- Per-spec samples (Options pages, ClassGuide previews and Tile look).
-- ---------------------------------------------------------------------------------------------
local function SpecSample(spec)
    return function(parent)
        local K = S.Kit()
        if not K then return nil end
        local f = CreateFrame("Frame", nil, parent)
        local holder = CreateFrame("Frame", nil, f)
        holder:SetSize(C.W, C.H)
        holder:SetPoint("LEFT", f, "LEFT", 0, 0)
        local t = BuildTile(holder, spec, true)
        if not t then return nil end
        t.rightMode = spec == "assa" and "venom" or (spec == "combat" and "ar" or "mark")
        local get = C_Spell and C_Spell.GetSpellTexture
        if type(get) == "function" then
            local ok1, tex1 = pcall(get, 1329283)
            if ok1 and tex1 then t.left.icon:SetTexture(tex1) end
            local ok2, tex2 = pcall(get, SPEC_META[spec].sampleRight)
            if ok2 and tex2 then t.right.icon:SetTexture(tex2) end
        end
        local function Refresh()
            t.glowPrevK, t.layKind = nil, nil
            Paint(t, ns.Now(), true)
            f:SetSize(t.width, C.H)
        end
        Refresh()
        f.tile, f.Refresh = t, Refresh
        return f
    end
end

R.SampleAssa = SpecSample("assa")
R.SampleCombat = SpecSample("combat")
R.SampleSub = SpecSample("sub")

function R.Sample(parent)
    local key = R.SpecKey()
    if key == "rogueAssa" then return R.SampleAssa(parent) end
    if key == "rogueSub" then return R.SampleSub(parent) end
    return R.SampleCombat(parent)
end

-- ---------------------------------------------------------------------------------------------
-- Three spec pages under ROGUE (Assassination, Combat, Subtlety).
-- ---------------------------------------------------------------------------------------------
local function CommonShankRows(page, kit)
    local L2 = kit.L
    kit.SegmentRow(page, "rogueShankAt", L2.ROGUE_SHANK_AT, L2.ROGUE_SHANK_AT_TIP, 280, {
        { 0, L2.ROGUE_AUTO }, { 0.60, kit.Percent(0.60) }, { 0.70, kit.Percent(0.70) },
        { 0.80, kit.Percent(0.80) }, { 1, L2.ROGUE_ALWAYS },
    })
    kit.ToggleRow(page, "rogueSlice", L2.ROGUE_SLICE, L2.ROGUE_SLICE_TIP)
end

S.Page({
    key = "rogueAssa", group = "rogue", name = ns.L.ROGUE_PAGE_ASSA, module = m, order = 40, icon = S.SPEC_ICON.rogueAssa,
    sub = ns.L.ROGUE_PAGE_SUB_ASSA, segW = 288,
    build = function(page, kit)
        local L2 = kit.L
        kit.Heading(page, L2.ROGUE_SEC_ASSA, 1329328)
        kit.SegmentRow(page, "rogueAssaTile", L2.ROGUE_SHOW_ASSA, L2.ROGUE_SHOW_ASSA_TIP, 180,
            { { "auto", L2.ROGUE_AUTO }, { "on", L2.ROGUE_ON }, { "off", L2.ROGUE_OFF } })
        CommonShankRows(page, kit)
        kit.Needs(kit.ToggleRow(page, "roguePoison", L2.ROGUE_POISON, L2.ROGUE_POISON_TIP), "mutilate")
        kit.Needs(kit.ToggleRow(page, "rogueAssaRupture", L2.ROGUE_ASSA_RUP, L2.ROGUE_ASSA_RUP_TIP), "bloodSplatter")
    end,
    sample = R.SampleAssa,
})

S.Page({
    key = "rogueCombat", group = "rogue", name = ns.L.ROGUE_PAGE_COMBAT, module = m, order = 41, icon = S.SPEC_ICON.rogueCombat,
    sub = ns.L.ROGUE_PAGE_SUB_COMBAT, segW = 288,
    build = function(page, kit)
        local L2 = kit.L
        kit.Heading(page, L2.ROGUE_SEC_COMBAT, 13750)
        kit.SegmentRow(page, "rogueCombatTile", L2.ROGUE_SHOW_COMBAT, L2.ROGUE_SHOW_COMBAT_TIP, 180,
            { { "auto", L2.ROGUE_AUTO }, { "on", L2.ROGUE_ON }, { "off", L2.ROGUE_OFF } })
        CommonShankRows(page, kit)
        kit.Needs(kit.ToggleRow(page, "rogueAdrenalineGate", L2.ROGUE_AR_GATE, L2.ROGUE_AR_GATE_TIP), "adrenalineRush")
        kit.Needs(kit.ToggleRow(page, "rogueRiposte", L2.ROGUE_RIPOSTE, L2.ROGUE_RIPOSTE_TIP), "riposte")
        kit.ToggleRow(page, "rogueCombatRupture", L2.ROGUE_RUPTURE, L2.ROGUE_RUPTURE_TIP)
    end,
    sample = R.SampleCombat,
})

S.Page({
    key = "rogueSub", group = "rogue", name = ns.L.ROGUE_PAGE_SUB, module = m, order = 42, icon = S.SPEC_ICON.rogueSub,
    sub = ns.L.ROGUE_PAGE_SUB_SUB, segW = 288,
    build = function(page, kit)
        local L2 = kit.L
        kit.Heading(page, L2.ROGUE_SEC_SUB, 1316709)
        kit.SegmentRow(page, "rogueSubTile", L2.ROGUE_SHOW_SUB, L2.ROGUE_SHOW_SUB_TIP, 180,
            { { "auto", L2.ROGUE_AUTO }, { "on", L2.ROGUE_ON }, { "off", L2.ROGUE_OFF } })
        CommonShankRows(page, kit)
        kit.Needs(kit.ToggleRow(page, "rogueGhostly", L2.ROGUE_GHOSTLY, L2.ROGUE_GHOSTLY_TIP), "ghostlyStrike")
        kit.Needs(kit.ToggleRow(page, "rogueHemo", L2.ROGUE_HEMO, L2.ROGUE_HEMO_TIP), "hemorrhage")
        kit.ToggleRow(page, "rogueSubRupture", L2.ROGUE_RUPTURE, L2.ROGUE_RUPTURE_TIP)
        kit.Needs(kit.ToggleRow(page, "rogueDeathMark", L2.ROGUE_DM, L2.ROGUE_DM_TIP), "deathMark")
    end,
    sample = R.SampleSub,
})

return R
