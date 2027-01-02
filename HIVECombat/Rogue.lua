-- Rogue.lua: three-spec Rogue support for WoW Forever (1.60.1.71091 & wowsims/forever).
--
-- Each card keeps the spell to press in the middle. Running windows have their own fields, so a native
-- SHANK, RUSH or GARROTE covering the card never covers their time or their running line.
--   * Assassination (rogueAssa): Shank anti-overcap (SHANK), the 6 s Venom window (VENOM), native NO SLICE, native
--     NO POISON on target for Mutilate's +50% poisoned-target bonus, and NO RUPTURE when Blood Splatter is talented.
--   * Combat (rogueCombat): Shank anti-overcap (auto 60% with Flash of Steel / 80% without) + Adrenaline Rush
--     (15 s window + native Slice and Dice and <= 50% Energy RUSH gate, falling back to Venom for Combat Venom hybrids),
--     Blade Flurry (15 s), reactive off-GCD RIPOSTE proc cue, NO SLICE, optional NO RUPTURE.
--     Also covers leveling Rogues who know Shank without deep spec talents yet.
--   * Subtlety (rogueSub): Shank anti-overcap (Boot Knife <= 3 CP note) + Death Mark (31-pt capstone: the 6 s
--     storage window, MARK; falls back to Venom for Hemo Seal Fate hybrids), Ghostly Strike 7 s GARROTE overlay,
--     NO SLICE, NO HEMO, NO RUPTURE, and the tick-aware Death Mark payout damage card at the target (with Deadly
--     Poison OOC gate and bleed tick-phase grid).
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
    H = S.CARD.H,
    -- The chips' least widths, while the client has no width of the word yet (NativeChip).
    SLICE_W = 78,
    SLICE_Y = -225, -- sits right below the default Rogue tile (-190, h 32 -> bottom -206) with 10 px clearance for all 8 glow styles
    POISON_W = 82,
    RUP_W = 86,
    HEMO_W = 74,
    TAG_H = S.TILE.TAG_H,
}

local SPEC_ORDER = { "assa", "combat", "sub" }
local SPEC_META = {
    assa = {
        words = "rogueAssa",
        tileOpt = "rogueAssaTile",
        rupOpt = "rogueAssaRupture",
        anchorKey = "rogueAssaTile",
        anchorY = -190,
        sample = "venom",
    },
    combat = {
        words = "rogueCombat",
        tileOpt = "rogueCombatTile",
        rupOpt = "rogueCombatRupture",
        anchorKey = "rogueCombatTile",
        anchorY = -252,
        sample = "ar",
    },
    sub = {
        words = "rogueSub",
        tileOpt = "rogueSubTile",
        rupOpt = "rogueSubRupture",
        anchorKey = "rogueSubTile",
        anchorY = -314,
        sample = "mark",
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
        "SHANK turns gold when you have room for the Energy. Your Venom timer stays beside it.",
        "SHANK wird gold, wenn du Platz für die Energie hast. Daneben siehst du, wie lange Venom noch läuft.",
    },
    ROGUE_SHOW_COMBAT = { "Combat Tile", "Kampf-Kachel" },
    ROGUE_SHOW_COMBAT_TIP = {
        "Look for SHANK, RUSH or RIPOSTE. Your Adrenaline Rush and Blade Flurry timers stay beside it.",
        "Achte auf SHANK, RUSH oder RIPOSTE. Daneben laufen Adrenalinrausch und Klingenwirbel.",
    },
    ROGUE_SHOW_SUB = { "Subtlety Tile", "Täuschungs-Kachel" },
    ROGUE_SHOW_SUB_TIP = {
        "GARROTE can follow Ghostly Strike. Your Death Mark timer stays in view even when SHANK lights up.",
        "Nach „Geisterhafter Stoß“ kannst du Erdrosseln einsetzen. Den Countdown von Death Mark siehst du auch "
            .. "dann, wenn SHANK aufleuchtet.",
    },
    ROGUE_SHANK_AT = { "Shank below Energy", "Shank unter Energie" },
    ROGUE_SHANK_AT_TIP = {
        "Auto takes 60% with Flash of Steel, otherwise 80%. With Boot Knife, use it at 3 combo points or fewer.",
        "Auto nimmt 60 % mit Flash of Steel, sonst 80 %. Mit Boot Knife bis 3 Combopunkte nutzen.",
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
        "RUSH lights up during Slice and Dice at 50% Energy or less. If Shank is ready too, use it first.",
        "RUSH leuchtet bei höchstens 50 % Energie, solange Zerhäckseln läuft. Ist Shank auch bereit, kommt es "
            .. "zuerst.",
    },
    ROGUE_RIPOSTE = { "Riposte", "Riposte" },
    ROGUE_RIPOSTE_TIP = { "RIPOSTE after a parry.", "RIPOSTE nach dem Parieren." },
    ROGUE_RUPTURE = { "No Rupture", "Keine Blutung" },
    ROGUE_RUPTURE_TIP = { "NO RUPTURE in combat.", "NO RUPTURE im Kampf." },
    ROGUE_GHOSTLY = { "Garrote after Ghostly Strike", "Erdrosseln nach „Geisterhafter Stoß“" },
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

local Db = S.Db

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

-- What the card waits with: Shank, and below 24, before one learns it, what the build came for.
local function Waiting(spec)
    if S.Knows("shank") ~= false then return "shank" end
    if spec == "combat" and S.Has("riposte") then return "riposte" end
    return spec == "assa" and S.Has("bloodSplatter") and S.Knows("rupture") ~= false and "rupture" or "shank"
end
function R.SpecOn(spec, autoPicked)
    local meta = SPEC_META[spec]
    if not meta then return false end
    local v = Db()[meta.tileOpt]
    -- Switched on by hand as well, a card has nothing to say before the first of them is learned.
    if v == "on" then return S.Knows("shank") ~= false or Waiting(spec) ~= "shank" end
    if v == "off" then return false end
    local picked = autoPicked
    if picked == nil then picked = AutoSpec() end
    return picked == spec
end
local function SpecOn(spec, autoPicked) return S.Stands(m) and R.SpecOn(spec, autoPicked) end

local function AnyTileOn()
    local picked = AutoSpec()
    return SpecOn("assa", picked) or SpecOn("combat", picked) or SpecOn("sub", picked)
end
R.TileOn = AnyTileOn

-- Whose window each spec's card counts down (re-evaluated when talents change).
local function WindowMode(spec)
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
R.WindowMode = WindowMode

local function On()
    local db = ns.db
    return ns.ProcCardsOn(db) and db.rogueDeathMark ~= false and S.Has("deathMark")
end
m.lines = function() return On() end

local journal = S.Journal(m)
local Say, Fail = journal.Say, journal.Fail
R.said = journal.said
local marks = {}
local periodic = {}
local bleeds = {}
local DEADLY_ENCHANTS = { [7] = true, [8] = true, [626] = true, [627] = true, [2630] = true }
local st = {
    shown = 0, held = 0,
    shankWhy = "none", arWhy = "none", riposteWhy = "none",
    ghostWhy = "none",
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

local function FormatHandEnchants(h)
    local ids, deadly = nil, false
    for i = 1, h.n do
        local eid = h.list[i] and h.list[i].id
        if eid then
            ids = ids and (ids .. "," .. tostring(eid)) or tostring(eid)
            if DEADLY_ENCHANTS[eid] == true then deadly = true end
        end
    end
    return ids or "-", deadly
end

local function ReadEnchants()
    if S.Locked() then return end
    local ws = _G.Enum and _G.Enum.WeaponSlot
    local item = _G.C_Item
    if not (ws and ws.MainHand ~= nil and item and type(item.GetWeaponEnchantInfo) == "function") then
        st.enchants, st.deadlyPoison = "noApi", false
        return
    end
    local w = ns.ReadWeaponEnchants()
    if not w or w.legacy then
        st.enchants, st.deadlyPoison = "err", false
        return
    end
    local mhText, mhDeadly = FormatHandEnchants(w.mh)
    local ohText, ohDeadly = FormatHandEnchants(w.oh)
    st.enchants = mhText .. "/" .. ohText
    st.deadlyPoison = mhDeadly or ohDeadly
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

local TargetEnemy = S.TargetEnemy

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

-- A curve's head: the wrapper is open while the spell can be cast, the frame in it as visible as the Energy says.
local function Shut(t, key)
    if t[key .. "Open"] ~= false then
        t[key .. "ReadyWrap"]:SetAlpha(0)
        t[key .. "Open"] = false
    end
end
local function OpenAt(t, key, cap)
    local val, why = 1, nil
    if cap < 1 then val, why = EvalEnergyCurve(cap) end
    if not why and not pcall(t[key .. "EnergyWrap"].SetAlpha, t[key .. "EnergyWrap"], val) then why = "alpha refused" end
    if why then
        Shut(t, key)
        Say(key .. "Gate", why)
        return why
    end
    t[key .. "ReadyWrap"]:SetAlpha(1)
    t[key .. "Open"] = true
    return cap < 1 and "on" or "always"
end

local function ApplyShankGate(t, suppress, ready)
    if suppress or not ready then
        Shut(t, "shank")
        st.shankWhy = suppress and "suppressed" or "cd"
        return
    end
    st.shankWhy = OpenAt(t, "shank", (EffectiveShankCap()))
end

local function ApplyRushGate(t, now, riposte, shank, enemy)
    local why
    if t.window ~= "ar" then why = "mode:" .. t.window
    elseif (st.arUntil or 0) > now then why = "active"
    elseif riposte then why = "riposte"
    elseif Db().rogueAdrenalineGate == false then why = "option"
    elseif not t.rushBuilt then why = "noGate"
    elseif enemy ~= true then why = "noEnemy"
    elseif S.Far("shank") then why = "range"
    -- Every Shank setting covers the whole Rush range. Spend the instant refill first.
    elseif shank and EffectiveShankCap() >= C.AR_CAP then why = "shank"
    elseif not S.Castable("adrenalineRush") then why = "cd" end
    if why then Shut(t, "rush") else why = OpenAt(t, "rush", C.AR_CAP) end
    st.arWhy = why
end

-- ---------------------------------------------------------------------------------------------
-- Native AuraContainers (built OOC only; in combat only alpha changes).
-- ---------------------------------------------------------------------------------------------
-- The game draws RUSH only during Slice and Dice, GARROTE only after Ghostly Strike.
-- The corresponding wrapper gates the recommendation without reading either aura.
local function AttachHead(t)
    local rush = t.spec == "combat"
    if rush and t.window ~= "ar" or not rush and t.spec ~= "sub" then return end
    local key = rush and "rush" or "ghost"
    if t[key .. "Built"] or t[key .. "Failed"] then return end
    if S.Locked() then t[key .. "Pending"] = true; return end
    t[key .. "Pending"] = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t[key .. "Failed"], st[key .. "Why"] = true, whyA; return end
    local K = S.Kit()
    local ids = {}
    for _, id in ipairs(S.RANKS[rush and "sliceAndDice" or "ghostlyStrikeBuff"]) do ids[id] = true end
    local ok, err = pcall(function()
        local wrap = t.rushEnergyWrap
        if not rush then
            wrap = CreateFrame("Frame", nil, t.parent)
            wrap:SetSize(S.CARD.W, S.CARD.HEAD)
            S.PlacePlaque(wrap, t.parent)
            wrap:SetFrameLevel(t.parent:GetFrameLevel() + 16)
            wrap:Show()
            wrap:SetAlpha(0)
        end
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetSize(1, 1)
        box:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraGroup(rush and "SliceRush" or "GhostlyStrike", "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                local face = CreateFrame("Frame", nil, b, "DisableUntrustedLayoutScriptsTemplate")
                face:SetAllPoints(wrap)
                face:SetFrameLevel(wrap:GetFrameLevel() + 1)
                S.HeadFill(face, K.PLAQUES.twist, rush and "RUSH" or "GARROTE", "picture")
                S.HeadPicture(face, rush and "adrenalineRush" or "garrote")
                local host = CreateFrame("Frame", nil, face, "DisableUntrustedLayoutScriptsTemplate")
                host:SetAllPoints(t.main)
                host:SetFrameLevel(face:GetFrameLevel() + 1)
                local _, pick = S.CardGlow(host, b.AddAuraShownAnimation and b or nil, t.main)
                pick(S.GlowKind(), S.GlowColor())
                t.auraGlow = pick
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        if not rush then t.ghostWrap = wrap end
        t[key .. "Box"] = box
    end)
    if not ok then
        t[key .. "Failed"], st[key .. "Why"] = true, tostring(err):sub(1, 32)
        S.RetryField(t, key, function() AttachHead(t) end)
        return
    end
    t[key .. "Built"], st[key .. "Why"] = true, "built"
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
-- Tile construction: one card for Assassination, Combat and Subtlety.
-- ---------------------------------------------------------------------------------------------
-- A head and its picture over the card, as visible as an Energy curve says (ApplyShankGate, ApplyRushGate), the
-- highlight with them.
local function CurveHead(t, key, level, word, spell)
    local ready = CreateFrame("Frame", nil, t.parent)
    ready:SetSize(S.CARD.W, S.CARD.HEAD)
    S.PlacePlaque(ready, t.parent)
    ready:SetFrameLevel(t.parent:GetFrameLevel() + level)
    ready:Show(); ready:SetAlpha(0)
    local energy = CreateFrame("Frame", nil, ready)
    energy:SetAllPoints(ready)
    energy:Show(); energy:SetAlpha(0)
    t[key .. "ReadyWrap"], t[key .. "EnergyWrap"] = ready, energy
    if key == "rush" then return end
    local plate = S.Head(energy, S.Kit().PLAQUES.twist, word, "picture")
    plate:SetAllPoints(energy)
    plate:Show()
    S.HeadPicture(plate, spell)
    local host = CreateFrame("Frame", nil, energy)
    host:SetAllPoints(t.main)
    host:SetFrameLevel(plate:GetFrameLevel() + 1)
    local _, pick = S.CardGlow(host, nil, t.main)
    t.shankGlow = pick
end

local function MarkLeft(now)
    local best = 0
    for _, mark in ipairs(marks) do
        local left = not mark.lostTarget and mark.due - now or 0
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
-- A window: its picture's spell, how long it lasts, what is left of it, a preview's rest.
local WINDOWS = {
    venom = { spell = "venomBuff", dur = C.VENOM_DUR, Left = VenomLeft, sample = 4.2 },
    ar = { spell = "adrenalineRush", dur = C.AR_DUR, Left = ArLeft, sample = 11.4 },
    flurry = { spell = "bladeFlurry", dur = C.BF_DUR, Left = BfLeft, sample = 8.6 },
    mark = { spell = "deathMark", dur = DURATION, Left = MarkLeft, sample = 3.8 },
}

-- Blade Flurry stays at the right. The other window stays at the left.
local function WindowField(parent)
    local f = S.Field(parent, S.CARD.FIELD)
    S.CardShape(f)
    S.FieldRun(f, "run")
    S.FieldTime(f)
    f.rests = false   -- of a picture: its spell is ready, not running
    f:SetAlpha(0)
    return f
end

local function SetWindow(f, mode)
    local win = WINDOWS[mode]
    f:SetShown(win ~= nil)
    f.window = win or false
    if not win then return end
    S.CardSpell(f, win.spell, false)
end

-- A running window takes precedence over its cooldown. Venom is a buff,
-- so only keep its idle picture when it fills the other end of a row.
local function PaintWindow(f, now, preview, stays)
    local win = f.window
    if not win then return end
    stays = stays or win ~= WINDOWS.venom
    local left = preview and (f.rests and 0 or win.sample) or win.Left(now)
    local active = left > 0
    if active ~= f._lit or f.stays ~= stays then
        f.stays = stays
        S.Lit(f, active)
        f:SetAlpha((active or stays) and 1 or 0)
    end
    S.CardSpell(f, win.spell, stays and not active, true)
    S.SetTime(f, active and left or nil)
    S.SetRun(f, active and left / win.dur or nil, "run")
end

local function BuildTile(parent, spec, isSample, anchor)
    local K = S.Kit()
    if not K then return nil end
    local t = { parent = parent, spec = spec, isSample = isSample, anchor = anchor }
    S.CardOnly(t, { take = "left" })
    t.left, t.right = WindowField(parent), WindowField(parent)

    S.HeadPlates(t, parent, { "wait", "twist" })
    function t.Lay()
        S.CardLay(t)
        local example = isSample and not SpecOn(spec)   -- another spec's page: its usual windows
        t.window = example and SPEC_META[spec].sample or WindowMode(spec)
        t.flurry = spec == "combat" and (example or S.Has("bladeFlurry"))
        SetWindow(t.left, t.window ~= "flurry" and t.window or nil)
        SetWindow(t.right, t.flurry and "flurry" or nil)
        t.rowEnd = S.CARD.ROW and (t.left.window and t.left or t.right.window and t.right) or nil
        t.width = S.CardRow(parent, t.card, { t.left.window and t.left or nil }, { t.right.window and t.right or nil })
        for _, blank in ipairs(parent.hpBlanks) do blank:SetAlpha(0) end
        return t.width
    end
    t.Lay()

    if not isSample then
        -- The instant refill takes precedence over Rush at low Energy.
        CurveHead(t, "shank", 12, "SHANK", "shank")
        if spec == "combat" then CurveHead(t, "rush", 8) end
        AttachHead(t)
    end
    return t
end
R.BuildTile = BuildTile

local function Paint(t, now, isPreview, shankReady, riposteReady, enemy)
    S.CardRelay(t)
    PaintWindow(t.left, now, isPreview, t.rowEnd == t.left)
    PaintWindow(t.right, now, isPreview, t.rowEnd == t.right)

    local word, kind, spell, lit, why = "WAIT", "wait", Waiting(t.spec), false, nil
    if riposteReady then
        word, kind, spell, lit, why = "RIPOSTE", "twist", "riposte", true, "riposte"
    elseif isPreview or shankReady then
        -- Ready, but there is still Energy to spend: gray, until the game's own SHANK in gold covers it.
        word, lit, why = "SHANK", isPreview == true, "shank:ready"
        if isPreview then kind = "twist" end
    end

    S.HeadSay(t, word, kind, spell)
    S.CardSpell(t.main, spell, not isPreview and not t.isSample and word == "WAIT", true)
    S.Lit(t.main, lit)
    if S.GlowOn(t, lit) and t.shankGlow then t.shankGlow(t.glowKind, t.glowColor) end

    if not (isPreview or t.isSample) then
        why = why or (S.Knows("shank") ~= true and "shank:unknown") or (S.Castable("shank") and "shank:range") or "shank:cd"
        if t.saidWord ~= word or t.saidWhy ~= why then
            t.saidWord, t.saidWhy = word, why
            Say(PLAQUE_SAY_KEY[t.spec], word .. " " .. why)
        end
        if t.spec == "combat" then
            st.riposteWhy = riposteReady and "ready"
                or (Db().rogueRiposte == false and "option")
                or (not S.Has("riposte") and "noTalent") or "idle"
        end
    end

    if t.ghostWrap then
        local _, noPower = S.Usable("garrote")
        local gate
        if isPreview or not S.inCombat then gate = "idle"
        elseif Db().rogueGhostly == false or not S.Has("ghostlyStrike") then gate = "off"
        elseif enemy == false then gate = "noEnemy"
        elseif noPower then gate = "energy"
        elseif S.Far("garrote") then gate = "range" end
        st.ghostArm = gate or "armed"
        S.Visible(t.ghostWrap, not gate)
    end
end
R.Paint = Paint

-- An example of the tile: a word of its page (S.Words), nil: the usual one.
local function PaintExample(t, d, now)
    t.left.rests = d and d.rests or false
    Paint(t, now, true)
    if d then
        S.HeadSay(t, d.state, d.palette, d.spell)
        S.CardSpell(t.main, d.spell, false, true)
        if d.palette == "wait" then S.Lit(t.main, false); S.GlowOn(t, false) end
        S.CardRelay(t)
    end
end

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
    local a = S.Anchor(meta.anchorKey, ANCHOR_NAMES[spec], 0, meta.anchorY, S.CARD.W, C.H)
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

local function Sweeps()
    if not ns.ClassDisplaysEnabled() then return end
    for _, t in pairs(tiles) do
        S.CardSpell(t.main)
        if t.left.window then S.CardSpell(t.left) end
        if t.right.window then S.CardSpell(t.right) end
    end
end

local function EnsureTile(spec)
    if tiles[spec] then return tiles[spec] end
    if not (S.Active(m) and SpecOn(spec)) then return nil end
    if S.Locked() then return nil end
    local a = anchors[spec]
    local f = S.AnchorFrame(a)
    S.Visible(f, false)   -- unseen until it is built: a build that breaks off leaves no black field
    local t = BuildTile(f, spec, false, a)
    if t then
        t.frame = f
        t.anchor = a
        a.w = t.width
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

local function UpdateSpec(spec, now, on)
    local t = tiles[spec] or (on and EnsureTile(spec)) or nil
    if not t then return end
    local show = on and S.inCombat
    t.tileShown = show
    if show then
        local enemy = TargetEnemy()
        local shankReady = enemy ~= false and S.Knows("shank") == true and S.Castable("shank") and S.InRange("shank") ~= false
        local riposte = spec == "combat" and enemy ~= false and RiposteReady() or false
        Paint(t, now, false, shankReady, riposte, enemy)
        ApplyShankGate(t, riposte, shankReady)
        if spec == "combat" then ApplyRushGate(t, now, riposte, shankReady, enemy) end
        S.Visible(t.frame, true)
    elseif unlocked[spec] and on then
        PaintExample(t, S.Example(SPEC_META[spec].words), now)
        Shut(t, "shank")
        if t.rushReadyWrap then Shut(t, "rush") end
        S.Visible(t.frame, true)
    else
        S.Visible(t.frame, false)
        Shut(t, "shank")
        if t.rushReadyWrap then Shut(t, "rush") end
        if t.ghostWrap then S.Visible(t.ghostWrap, false) end
    end
    if not S.Locked() then
        -- The parent mutes the tile. The native overlays follow its saved spec
        -- so a pre-pull pause need not change their hierarchy in combat.
        local configured = on or (not ns.ClassDisplaysEnabled() and R.SpecOn(spec))
        if t.auraGlow and (t.auraKind ~= S.GlowKind() or t.auraColor ~= S.GlowColor()) then
            t.auraKind, t.auraColor = S.GlowKind(), S.GlowColor()
            t.auraGlow(t.auraKind, t.auraColor)
        end
        if t.ghostWrap then t.ghostWrap:SetShown(configured and Db().rogueGhostly ~= false and S.Has("ghostlyStrike")) end
        S.CardRelay(t)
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
    local showLive, winShown, pvpPaused = ch.Apply(want, enemy == true)
    local reason
    if showLive then
        reason = "armed"
    elseif not want then
        reason = ChipOffReason(key, assaOn, combatOn, subOn)
    elseif not S.inCombat then
        reason = "ooc"
    elseif pvpPaused then
        reason = "pvp"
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
        for _, mark in ipairs(marks) do
            mark.lostTarget = true
            mark.why = mark.why or "target changed"
        end
        RefreshTargetContainers()
        if S.inCombat then Update(now) end
        return
    end
    if event == "SPELL_UPDATE_COOLDOWN" then
        if not ns.ClassDisplaysEnabled() then return end
        if S.CooldownEvent(a1, a2, a3, a4) == false then return end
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
    if tiles.sub then AttachHead(tiles.sub) end
    if tiles.combat then AttachHead(tiles.combat) end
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
            if not S.Locked() and (t.window ~= WindowMode(spec) or (spec == "combat" and t.flurry ~= S.Has("bladeFlurry"))) then
                t.anchor.w = t.Lay()
            end
            AttachHead(t)
            -- The ranks may have changed, and a picture can come a moment after the login.
            local spell = rawget(t.main, "hpSpell")
            if spell then S.SetIcon(t.main, spell) end
        end
    end
    Update(ns.Now())
    S.SyncMains("ROGUE")
end

-- ---------------------------------------------------------------------------------------------
-- /hc check diagnostic report (every part <= 74 chars, every wrapped line <= 80 chars).
-- ---------------------------------------------------------------------------------------------
local TF, Vis, Box, Coord = S.TF, S.Vis, S.BuiltWord, S.Coord

local OPTS = {
    "rogueAssaTile", "rogueCombatTile", "rogueSubTile", "rogueShankAt", "rogueSlice",
    "roguePoison", "rogueAssaRupture", "rogueAdrenalineGate", "rogueRiposte", "rogueCombatRupture",
    "rogueGhostly", "rogueHemo", "rogueSubRupture", "rogueDeathMark", "sndDeathMark",
}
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
            local mode = t and t.window or WindowMode(spec)
            local a = anchors[spec]
            add(spec .. "Tile=" .. (t and "built" or (S.Locked() and "fight" or "unbuilt")) .. " window=" .. mode)
            if t then
                add(("%s:vis=%s plaque=%s/%s pic=%s glow=%s"):format(spec, Vis(t.frame), tostring(t.word or "-"),
                    tostring(t.kind or "-"), tostring(rawget(t.main, "hpSpell") or "-"), tostring(t.glow or "none")))
                add(("%s:pos=%s,%s w=%s"):format(spec, Coord(db[a.key .. "X"]), Coord(db[a.key .. "Y"]), Coord(t.width)))
                local function Timer(field)
                    local win = field.window
                    return win and (win.spell .. "/" .. TF(field._lit)) or "-"
                end
                add(spec .. ":left=" .. Timer(t.left) .. " right=" .. Timer(t.right))
                add(spec .. ":sideCD=" .. TF(t.left.window and t.left.hpSweep) .. "/" .. TF(t.right.window and t.right.hpSweep))
                if spec == "combat" then
                    add("combatGate:ar=" .. st.arWhy .. " rip=" .. st.riposteWhy)
                    if mode == "ar" then add("rushSlice=" .. Box(t, "rush", st.rushWhy)) end
                elseif spec == "sub" then
                    add("subBox:g=" .. Box(t, "ghost", st.ghostWhy) .. " arm=" .. (st.ghostArm or "-"))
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
    S.OptsLine(add, OPTS)
    if st.last then add("last=" .. st.last) end
end

-- ---------------------------------------------------------------------------------------------
-- Per-spec samples (Options pages, ClassGuide previews and Tile look).
-- ---------------------------------------------------------------------------------------------
local function SpecSample(spec)
    return function(parent)
        return S.CardSample(parent, function(holder) return BuildTile(holder, spec, true) end, function(t, d) PaintExample(t, d, ns.Now()) end,
            S.CARD.W, C.H, function() return SpecOn(spec) end)
    end
end
-- With the limit on Always it is told as soon as it is ready, whatever the Energy.
local function Always() return Db().rogueShankAt == 1 end
local function Shank() return { usual = true, state = "SHANK", palette = "twist", spell = "shank", when = function() return not Always() end,
    "Shank is ready and there's room for the Energy it gives back.", "Shank ist bereit, und du hast Platz für die Energie, die es zurückgibt." } end
local function ShankAlways() return { usual = true, state = "SHANK", palette = "twist", spell = "shank", when = Always, "Shank is ready.", "Shank ist bereit." } end
local function OnCombat() return SpecOn("combat") end
local function OnSub() return SpecOn("sub") end
local Combat, Sub = S.WordsOf(OnCombat), S.WordsOf(OnSub)
S.Words("rogueAssa", { Shank(), ShankAlways(),
    { state = "WAIT", palette = "wait", spell = "rupture", when = function()
        return SpecOn("assa") and Waiting("assa") == "rupture" and Db().rogueAssaRupture ~= false
    end, "Keep Rupture up. While it's missing, NO RUPTURE shows under the tile.",
        "Halte Blutung aufrecht. Solange sie fehlt, steht NO RUPTURE unter der Kachel." },
}, function() return SpecOn("assa") end)
S.Words("rogueCombat", {
    Shank(), ShankAlways(),
    { state = "RUSH", palette = "twist", spell = "adrenalineRush", rests = true,
        when = Combat("adrenalineRush", function() return Db().rogueAdrenalineGate ~= false end), "Adrenaline Rush is ready. Shank goes first if both are.",
        "Adrenalinrausch ist bereit. Sind es beide, kommt Shank zuerst." },
    { state = "RIPOSTE", palette = "twist", spell = "riposte", when = Combat("riposte", function() return Db().rogueRiposte ~= false end),
        "You parried. Riposte is ready.", "Du hast pariert. Riposte ist bereit." },
}, OnCombat)
S.Words("rogueSub", {
    Shank(), ShankAlways(),
    { state = "GARROTE", palette = "twist", spell = "garrote", when = Sub("ghostlyStrike", function() return Db().rogueGhostly ~= false end),
        "After Ghostly Strike you can Garrote without stealth.",
        "Nach „Geisterhafter Stoß“ geht Erdrosseln auch ohne Verstohlenheit." },
}, OnSub)

R.SampleAssa = SpecSample("assa")
R.SampleCombat = SpecSample("combat")
R.SampleSub = SpecSample("sub")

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
