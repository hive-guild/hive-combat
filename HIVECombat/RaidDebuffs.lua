-- RaidDebuffs.lua: configurable target raid debuff bar on Blizzard's AuraContainer
-- for WoW Forever (Interface 16001 / build 1.60.1).
--
-- Architecture (verified against Forever's CustomAuraContainerTemplate & DenyTaintedAccessWhenAurasAreSecret):
--   * No frames are created and no events registered at file load or while rdOn == false (default off).
--   * Modes "dim" and "highlight" share one persistent slot AuraContainer (slotBox, unit = "target"):
--     each active entry gets an addon-owned backdrop cell (outside the AuraContainer, always writable)
--     with a native AddAuraSlot overlaid inside initializeFrame via button:SetAllPoints(cell).
--     Reorder, resize, spacing, and combat pull-grace highlight (rdHighlightCombat) touch only the
--     addon-owned cell frames, never Blizzard's restricted AuraButton in combat.
--   * Mode "hide" uses one persistent FlowLayout AuraContainer (flowBox, unit = "target") with one
--     1-slot AddAuraGroup per active entry so active debuffs compact dynamically in combat with no
--     Lua layout work. Switching dim/highlight <-> hide toggles container SetEnabled OOC and wrapper
--     alpha, never rebuilding containers.
--   * Own-only ("HARMFUL|PLAYER") vs. Any ("HARMFUL") uses immutable add-only variant keys
--     ("<key>:any" / "<key>:own") toggled OOC via SetAuraSlotEnabled / SetAuraGroupEnabled.
--   * All target/group/instance/boss checks are fail-closed via pcall + ns.Plain; no secret value is
--     ever compared, stored or printed.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
local Data = ns.RaidDebuffsData
if not (S and Data) then return end
local Plain = ns.Plain
local L = ns.L
local INK = S.INK

local RD = { data = Data }
ns.RaidDebuffs = RD

-- ---------------------------------------------------------------------------------------------
-- Localized UI & diagnostic texts (EN + deDE).
-- ---------------------------------------------------------------------------------------------
S.Text({
    PAGE_RAID_DEBUFFS = { "Raid Debuffs", "Raid-Debuffs" },
    PAGE_SUB_RAID_DEBUFFS = { "The debuffs you picked, on your target", "Deine gewählten Debuffs am Ziel" },
    RD_ANCHOR = { "Raid Debuffs", "Raid-Debuffs" },
    RD_SEC_GENERAL = { "Where & When", "Wo & wann" },
    RD_SEC_MISSING = { "Missing Debuffs", "Fehlende Debuffs" },
    RD_SEC_LAYOUT = { "Layout", "Layout" },
    RD_SEC_DISPLAY = { "Icons", "Symbole" },
    RD_SEC_DEBUFFS = { "Debuff List", "Debuff-Liste" },
    RD_SHOW = { "Show in", "Zeigen in" },
    RD_SHOW_TIP = { "Party & Raid leaves out solo play and PvP.", "Gruppe & Raid lässt Solo und PvP aus." },
    RD_SHOW_ALWAYS = { "Always", "Immer" },
    RD_SHOW_PARTY = { "Party Only", "Nur Gruppe" },
    RD_SHOW_RAID = { "Raid Only", "Nur Raid" },
    RD_SHOW_PARTY_RAID = { "Party & Raid", "Gruppe & Raid" },
    RD_TARGET = { "Targets", "Ziele" },
    RD_TARGET_TIP = { "", "" },
    RD_TARGET_ALL = { "All Enemies", "Alle Gegner" },
    RD_TARGET_ELITE = { "Elite & Boss", "Elite & Boss" },
    RD_TARGET_BOSS = { "Boss Only", "Nur Bosse" },
    RD_MISSING = { "Missing Debuffs", "Fehlende Debuffs" },
    RD_MISSING_TIP = { "Highlight puts a red border around them.", "Hervorheben rahmt sie rot ein." },
    RD_MISSING_DIM = { "Dimmed", "Gedimmt" },
    RD_MISSING_HIGHLIGHT = { "Highlight", "Hervorheben" },
    RD_MISSING_HIDE = { "Hide", "Ausblenden" },
    RD_HIGHLIGHT_COMBAT = { "Highlight in Combat Only", "Nur im Kampf hervorheben" },
    RD_HIGHLIGHT_COMBAT_TIP = {
        "The red border starts 3 seconds into the fight.",
        "Der rote Rahmen kommt 3 Sekunden nach Kampfbeginn.",
    },
    RD_PER_ROW = { "Icons per Row", "Symbole pro Zeile" },
    RD_PER_ROW_TIP = { "", "" },
    RD_GROW_H = { "Alignment", "Ausrichtung" },
    RD_GROW_H_TIP = { "", "" },
    RD_GROW_LEFT = { "Left", "Links" },
    RD_GROW_CENTER = { "Center", "Mitte" },
    RD_GROW_RIGHT = { "Right", "Rechts" },
    RD_GROW_V = { "New Rows", "Neue Zeilen" },
    RD_GROW_V_TIP = { "", "" },
    RD_GROW_DOWN = { "Down", "Nach unten" },
    RD_GROW_UP = { "Up", "Nach oben" },
    RD_SIZE = { "Icon Size", "Symbolgröße" },
    RD_SIZE_TIP = { "", "" },
    RD_GAP_X = { "Icon Gap", "Symbolabstand" },
    RD_GAP_X_TIP = { "", "" },
    RD_GAP_Y = { "Row Gap", "Zeilenabstand" },
    RD_GAP_Y_TIP = { "", "" },
    RD_SCALE = { "Size", "Größe" },
    RD_SCALE_TIP = { "", "" },
    RD_BG = { "Background", "Hintergrund" },
    RD_BG_TIP = { "Off while missing debuffs are hidden.", "Aus, solange fehlende Debuffs ausgeblendet sind." },
    RD_SWIPE = { "Cooldown Swipe", "Ablauf-Schatten" },
    RD_SWIPE_TIP = { "", "" },
    RD_TIMER = { "Seconds Left", "Restsekunden" },
    RD_TIMER_TIP = { "", "" },
    RD_STACKS = { "Stacks", "Stapel" },
    RD_STACKS_TIP = { "", "" },
    RD_WARN = { "Color before the End", "Farbe vor dem Ende" },
    RD_WARN_TIP = { "The seconds turn amber, then red.", "Die Sekunden werden erst orange, dann rot." },
    RD_WARN_AT = { "Seconds before the End", "Sekunden vor dem Ende" },
    RD_WARN_AT_TIP = { "", "" },
    RD_WARN_BLINK = { "Blink", "Blinken" },
    RD_WARN_BLINK_TIP = { "", "" },
    RD_CLASS_MARK = { "Mark My Debuffs", "Meine Debuffs markieren" },
    RD_CLASS_MARK_TIP = {
        "A gold dot on debuffs your class can cast.",
        "Ein goldener Punkt an Debuffs, die deine Klasse wirken kann.",
    },
    RD_PRESETS = { "Presets", "Vorlagen" },
    RD_PRESET_TANK = { "Tank", "Tank" },
    RD_PRESET_MELEE = { "Melee", "Nahkampf" },
    RD_PRESET_CASTER = { "Caster", "Caster" },
    RD_PRESET_HEALER = { "Healer", "Heiler" },
    RD_PRESET_RAIDLEAD = { "Raid Lead", "Raidlead" },
    RD_CAT_GROUPS = { "Only One Counts", "Nur einer zählt" },
    RD_CAT_RAID = { "Raid Debuffs", "Raid-Debuffs" },
    RD_CAT_PERSONAL = { "Your Own", "Deine eigenen" },
    RD_HINT_PERSONAL = {
        "On Forever these only boost your own spells, so you only see yours.",
        "Auf Forever verstärken sie nur deine eigenen Zauber, deshalb siehst du nur deine.",
    },
    RD_SPLIT = { "Split", "Trennen" },
    RD_GROUP = { "Group", "Bündeln" },
    RD_OWN = { "Own", "Eigen" },
    RD_ANY = { "Any", "Alle" },
    RD_PERSONAL_TAG = { "Own Only", "Nur eigene" },
    RD_PENDING_NOTE = { "Changes apply after combat.", "Änderungen gelten nach dem Kampf." },
})

-- ---------------------------------------------------------------------------------------------
-- Constants, runtime state & UI container handles (kept compact for Lua 5.1 local headroom).
-- ---------------------------------------------------------------------------------------------
local C = {
    DEFAULT_X = 336,
    DEFAULT_Y = 144,
    SIZE_MIN = 28,
    SIZE_MAX = 44,
    GAP_MIN = 0,
    GAP_MAX = 12,
    PER_ROW_MIN = 1,
    PER_ROW_MAX = 16,
    WARN_MIN = 3,
    WARN_MAX = 10,
    PULL_GRACE = 3.0,
    DIM_ALPHA = 0.42,
    PRESENT_VEIL = 0.48,
    CROP = 0.15,
    RUN_H = 2,
    PIP = 4,
    MAX_SAMPLE = 16,
    PVP_KINDS = { pvp = true, arena = true },
    ELITE_CLASSES = { worldboss = true, rareelite = true, elite = true },
    BOSS_UNITS = { "boss1", "boss2", "boss3", "boss4", "boss5" },
    TARGET_EVENTS = { "UNIT_FACTION", "UNIT_FLAGS", "UNIT_HEALTH" },
    WHITE = "Interface\\Buttons\\WHITE8X8",
    DEFAULT_ORDER_CSV = table.concat(Data.DEFAULT_ORDER, ","),
}

local st = {
    pending = false,
    failed = false,
    why = "none",
    slotErr = nil,
    lastReason = "off",
    visible = false,
    unlocked = false,
    inEncounter = false,
    highlightHot = false,
    lastTargetDead = nil,
    combatTok = 0,
    activeSlots = {},
    activeContainer = nil, -- "slot" | "flow" | nil (which container is actually armed OOC)
    lastEnabled = false,
    appliedSig = nil,
    builtSlots = 0,
    builtGroups = 0,
    durTier = "none",
    layoutFallback = false,
    tgtEvRegistered = false,
    listeners = {},
    wholeFmt = nil,
    curveCache = {},
}

local ui = {
    frame = nil,
    slotWrap = nil,
    slotBox = nil,
    flowWrap = nil,
    flowBox = nil,
    bgSpan = nil,
    bgBand = nil,
    tgtEv = nil,
    unlockSample = nil,
    cells = {},     -- variantKey -> addon backdrop cell frame
    slotRecs = {},  -- variantKey -> { button, cell, def, face, swipe, secs, gate, chip, veil, durSig, visSig }
    flowRecs = {},  -- variantKey -> { groupKey, button, def, face, swipe, secs, gate, chip, veil, durSig, visSig, layoutSig, sizeApplied }
}

local function Db() return ns.db or {} end
local function Locked() return S.Locked() end
local function AurasClosed()
    if S.AurasClosed then return S.AurasClosed() end
    return Locked()
end
local function Enabled() return Db().rdOn == true and not ns.WarningsOnly() end
-- Warnings only may span the pull. Keep a prepared bar and its target
-- listeners armed, but never build the bar just because the filter is on.
local function Armed() return Db().rdOn == true and (st.activeContainer ~= nil or not ns.WarningsOnly()) end
local function ClassNow() return ns.PlayerClass and ns.PlayerClass() or S.class end

local function ShortErr(err)
    local raw = Plain(err) and tostring(err) or "err"
    local tail = raw:match(":%s*([^:]+)$") or raw
    return tail:gsub("[%c%s]+", "_"):gsub("^_+", ""):gsub("_+$", ""):sub(1, 24)
end

local function ClampEven(v, lo, hi, fallback)
    v = tonumber(v)
    if not (v and v == v) then v = fallback end
    v = math.max(lo, math.min(hi, v))
    return 2 * math.floor(v / 2 + 0.5)
end

local function ClampInt(v, lo, hi, fallback)
    v = tonumber(v)
    if not (v and v == v) then v = fallback end
    return math.max(lo, math.min(hi, math.floor(v + 0.5)))
end

local function MissingMode()
    local v = Db().rdMissing
    if v == "highlight" or v == "hide" then return v end
    return "dim"
end

local function ShowMode()
    local v = Db().rdShow
    if v == "always" or v == "party" or v == "raid" then return v end
    return "partyRaid"
end

local function TargetMode()
    local v = Db().rdTarget
    if v == "elite" or v == "boss" then return v end
    return "all"
end

local function GrowH()
    local v = Db().rdGrowH
    if v == "left" or v == "right" then return v end
    return "center"
end

local function GrowV()
    return Db().rdGrowV == "up" and "up" or "down"
end

local function IconSize() return ClampEven(Db().rdSize, C.SIZE_MIN, C.SIZE_MAX, 32) end
local function GapX() return ClampEven(Db().rdGapX, C.GAP_MIN, C.GAP_MAX, 4) end
local function GapY() return ClampEven(Db().rdGapY, C.GAP_MIN, C.GAP_MAX, 4) end
local function PerRow() return ClampInt(Db().rdPerRow, C.PER_ROW_MIN, C.PER_ROW_MAX, 8) end
local function WarnAt() return ClampInt(Db().rdWarnAt, C.WARN_MIN, C.WARN_MAX, 5) end

-- ---------------------------------------------------------------------------------------------
-- Module & Anchor registration (zero frames & zero events when rdOn == false).
-- ---------------------------------------------------------------------------------------------
local m = S.Module({
    key = "raidDebuffs",
    classes = nil,
    defaults = {
        rdOn = false,
        rdShow = "partyRaid",
        rdTarget = "all",
        rdMissing = "dim",
        rdHighlightCombat = true,
        rdPerRow = 8,
        rdGrowH = "center",
        rdGrowV = "down",
        rdSize = 32,
        rdGapX = 4,
        rdGapY = 4,
        rdBg = false,
        rdSwipe = true,
        rdTimer = true,
        rdStacks = true,
        rdWarn = true,
        rdWarnAt = 5,
        rdWarnBlink = false,
        rdClassMark = true,
        rdBarScale = 1,
        rdPicked = Data.DEFAULT_PICKED_CSV,
        rdOrder = "",
        rdSplit = "",
        rdOwn = "",
    },
    events = {
        PLAYER_TARGET_CHANGED = true,
        GROUP_ROSTER_UPDATE = true,
        PLAYER_ENTERING_WORLD = true,
        ZONE_CHANGED_NEW_AREA = true,
        ENCOUNTER_START = true,
        ENCOUNTER_END = true,
        ADDON_RESTRICTION_STATE_CHANGED = true,
    },
    WantsEvent = function() return Armed() end,
})
RD.module = m
S.Want(m.events)

local anchor = S.Anchor("rdBar", L.RD_ANCHOR, C.DEFAULT_X, C.DEFAULT_Y, 284, 32)
anchor.module = m
anchor.scaleKey = "rdBarScale"
anchor.enabled = Enabled
RD.anchor = anchor

-- ---------------------------------------------------------------------------------------------
-- CSV / Order / Selection / Split / Own / Preset state helpers (flat scalar DB storage).
-- ---------------------------------------------------------------------------------------------
local function ParseSet(csv)
    local out = {}
    if type(csv) ~= "string" or csv == "" then return out end
    for token in csv:gmatch("[^,%s]+") do
        if Data.BY_KEY[token] then out[token] = true end
    end
    return out
end

local function SerializeSet(set)
    local list = {}
    for i = 1, #Data.ENTRIES do
        local e = Data.ENTRIES[i]
        if set[e.key] then list[#list + 1] = e.key end
        if e.members then
            for j = 1, #e.members do
                local mem = e.members[j]
                if set[mem.key] then list[#list + 1] = mem.key end
            end
        end
    end
    return table.concat(list, ",")
end

local function ActiveOrder()
    local raw = Db().rdOrder
    local out, seen = {}, {}
    if type(raw) == "string" and raw ~= "" then
        for token in raw:gmatch("[^,%s]+") do
            local entry = Data.BY_KEY[token]
            if entry and entry.kind ~= "member" and not seen[token] then
                seen[token] = true
                out[#out + 1] = token
            end
        end
    end
    for i = 1, #Data.DEFAULT_ORDER do
        local k = Data.DEFAULT_ORDER[i]
        if not seen[k] then
            seen[k] = true
            out[#out + 1] = k
        end
    end
    return out
end

local function NotifyListChange()
    for i = 1, #st.listeners do
        pcall(st.listeners[i])
    end
end

function RD.OnListChange(fn)
    if type(fn) ~= "function" then return end
    for i = 1, #st.listeners do
        if st.listeners[i] == fn then return end
    end
    st.listeners[#st.listeners + 1] = fn
end

function RD.Enabled() return Enabled() end
function RD.IsPending() return st.pending == true end

function RD.GetEntries()
    local order = ActiveOrder()
    local out = {}
    for i = 1, #order do
        out[i] = Data.BY_KEY[order[i]]
    end
    return out
end

function RD.IsSplit(groupKey)
    local e = Data.BY_KEY[groupKey]
    if not (e and e.kind == "group") then return false end
    return ParseSet(Db().rdSplit)[groupKey] == true
end

function RD.IsPicked(key)
    if not Data.BY_KEY[key] then return false end
    return ParseSet(Db().rdPicked)[key] == true
end

function RD.IsOwn(key)
    local def = Data.BY_KEY[key]
    if not def then return false end
    if def.personal then return true end
    return ParseSet(Db().rdOwn)[key] == true
end

function RD.ResolveSlots()
    local picked = ParseSet(Db().rdPicked)
    local split = ParseSet(Db().rdSplit)
    local ownSet = ParseSet(Db().rdOwn)
    local order = ActiveOrder()
    local class = ClassNow()
    local out = {}

    local function Push(def, parentKey)
        local own = def.personal == true or ownSet[def.key] == true
        local filter = own and "HARMFUL|PLAYER" or "HARMFUL"
        out[#out + 1] = {
            key = def.key,
            def = def,
            own = own,
            filter = filter,
            variantKey = def.key .. (own and ":own" or ":any"),
            groupKey = parentKey,
            isMember = parentKey ~= nil,
            stackable = def.stackable == true,
            maxStacks = def.maxStacks or 5,
            icon = Data.ResolveIcon(def, class),
        }
    end

    for i = 1, #order do
        local entry = Data.BY_KEY[order[i]]
        if entry then
            if entry.kind == "group" and split[entry.key] and entry.members then
                for j = 1, #entry.members do
                    local mem = entry.members[j]
                    if picked[mem.key] then Push(mem, entry.key) end
                end
            elseif picked[entry.key] then
                Push(entry, nil)
            end
        end
    end
    return out
end

function RD.GridMeasure(countOverride)
    local count = tonumber(countOverride)
    if not count then count = #RD.ResolveSlots() end
    count = math.max(1, math.floor(count))
    local perRow = PerRow()
    local sz, gx, gy = IconSize(), GapX(), GapY()
    local cols = math.min(count, perRow)
    local rows = math.ceil(count / perRow)
    local w = cols * sz + math.max(0, cols - 1) * gx
    local h = rows * sz + math.max(0, rows - 1) * gy
    return w, h, cols, rows, sz, gx, gy
end

local function CommitListChange()
    if RD.Apply then RD.Apply() end
    NotifyListChange()
    if ns.OptionsChanged then pcall(ns.OptionsChanged) end
end

function RD.SetPicked(key, on)
    if not (ns.db and Data.BY_KEY[key]) then return false end
    local set = ParseSet(ns.db.rdPicked)
    local want = on == true
    if (set[key] == true) == want then return false end
    set[key] = want or nil
    ns.db.rdPicked = SerializeSet(set)
    CommitListChange()
    return true
end

function RD.SetSplit(groupKey, on)
    local g = Data.BY_KEY[groupKey]
    if not (ns.db and g and g.kind == "group" and g.members) then return false end
    local split = ParseSet(ns.db.rdSplit)
    local want = on == true
    if (split[groupKey] == true) == want then return false end
    split[groupKey] = want or nil
    ns.db.rdSplit = SerializeSet(split)

    local picked = ParseSet(ns.db.rdPicked)
    if want then
        -- Seed members from a picked group so splitting does not leave the bar suddenly empty.
        if picked[groupKey] then
            local anyMember = false
            for i = 1, #g.members do
                if picked[g.members[i].key] then anyMember = true; break end
            end
            if not anyMember then
                for i = 1, #g.members do picked[g.members[i].key] = true end
                ns.db.rdPicked = SerializeSet(picked)
            end
        end
    else
        -- Re-merging: keep the group picked if any of its members was active.
        for i = 1, #g.members do
            if picked[g.members[i].key] then
                picked[groupKey] = true
                ns.db.rdPicked = SerializeSet(picked)
                break
            end
        end
    end
    CommitListChange()
    return true
end

function RD.SetOwn(key, on)
    local def = Data.BY_KEY[key]
    if not (ns.db and def) then return false end
    if def.personal then return false end
    local set = ParseSet(ns.db.rdOwn)
    local want = on == true
    if (set[key] == true) == want then return false end
    set[key] = want or nil
    ns.db.rdOwn = SerializeSet(set)
    CommitListChange()
    return true
end

function RD.MoveOrder(key, dir, category)
    if not ns.db then return false end
    local entry = Data.BY_KEY[key]
    if not (entry and entry.kind ~= "member") then return false end
    local step = (tonumber(dir) or 0) < 0 and -1 or 1
    local order = ActiveOrder()
    local pos
    for i = 1, #order do
        if order[i] == key then pos = i; break end
    end
    if not pos then return false end
    local dst = pos + step
    -- In a filtered list only swap visible neighbours. Hidden entries retain
    -- their exact places in the full order, including split group headers.
    if category and category ~= "all" then
        if entry.kind ~= category then return false end
        while order[dst] and Data.BY_KEY[order[dst]].kind ~= category do dst = dst + step end
    end
    if dst < 1 or dst > #order then return false end
    order[pos], order[dst] = order[dst], order[pos]
    local csv = table.concat(order, ",")
    ns.db.rdOrder = (csv == C.DEFAULT_ORDER_CSV) and "" or csv
    CommitListChange()
    return true
end

function RD.ActivePreset()
    local split = ParseSet(Db().rdSplit)
    if next(split) ~= nil then return nil end
    local picked = ParseSet(Db().rdPicked)
    local pickedN = 0
    for _ in pairs(picked) do pickedN = pickedN + 1 end
    for i = 1, #Data.PRESETS do
        local p = Data.PRESETS[i]
        if #p.keys == pickedN then
            local all = true
            for j = 1, #p.keys do
                if not picked[p.keys[j]] then all = false; break end
            end
            if all then return p.key end
        end
    end
    return nil
end

function RD.ApplyPreset(presetKey)
    local p = Data.PRESET_BY_KEY[presetKey]
    if not (ns.db and p) then return false end
    ns.db.rdSplit = ""
    ns.db.rdPicked = p.csv
    CommitListChange()
    return true
end

-- ---------------------------------------------------------------------------------------------
-- Safe client predicates (fail-closed on secret / errored values).
-- ---------------------------------------------------------------------------------------------
local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return false, nil end
    return pcall(fn, ...)
end

local function PlainBool(fn, ...)
    local ok, v = SafeCall(fn, ...)
    if ok and Plain(v) and type(v) == "boolean" then return v end
    return nil
end

local function InstanceState()
    local fn = _G.IsInInstance
    if type(fn) ~= "function" then return false, "none", true end
    local ok, inside, kind = pcall(fn)
    if not (ok and Plain(inside) and Plain(kind)) then return nil, nil, false end
    local isIn = inside == true or inside == 1
    return isIn, type(kind) == "string" and kind or "none", true
end

local function IsBossTarget()
    if st.inEncounter == true then return true, true end
    if type(_G.IsEncounterInProgress) == "function" then
        local enc = PlainBool(_G.IsEncounterInProgress)
        if enc == true then return true, true end
    end
    local clsReadable = true
    if type(_G.UnitClassification) == "function" then
        local ok, cls = pcall(_G.UnitClassification, "target")
        if ok and Plain(cls) and type(cls) == "string" then
            if cls == "worldboss" then return true, true end
        else
            clsReadable = false
        end
    else
        clsReadable = false
    end
    if type(_G.UnitIsUnit) == "function" then
        for i = 1, #C.BOSS_UNITS do
            if PlainBool(_G.UnitIsUnit, "target", C.BOSS_UNITS[i]) == true then
                return true, true
            end
        end
    end
    return false, clsReadable
end

local function Wanted()
    if not Enabled() then return false, "off" end
    if st.unlocked == true and not S.inCombat then return true, "unlocked" end
    if st.failed then return false, "failed:" .. tostring(st.why or "err") end
    if #st.activeSlots == 0 then return false, "empty" end

    local db = Db()
    if db.pvpHideTargetChips == true and S.InPvP and S.InPvP() == true then
        return false, "pvp"
    end

    local show = ShowMode()
    if show ~= "always" then
        local inside, kind, instOk = InstanceState()
        if not instOk then return false, "group?" end
        if inside and C.PVP_KINDS[kind] then return false, "pvp" end
        local inGroup, inRaid = false, false
        if type(_G.IsInGroup) == "function" then inGroup = PlainBool(_G.IsInGroup) end
        if type(_G.IsInRaid) == "function" then inRaid = PlainBool(_G.IsInRaid) end
        if inGroup == nil or inRaid == nil then return false, "group?" end
        if show == "party" then
            if inRaid == true or (inside and kind == "raid") then return false, "raid" end
            if not ((inside and kind == "party") or inGroup == true) then return false, "solo" end
        elseif show == "raid" then
            if not ((inside and kind == "raid") or inRaid == true) then return false, "solo" end
        else
            if not ((inside and (kind == "party" or kind == "raid")) or inGroup == true or inRaid == true) then
                return false, "solo"
            end
        end
    end

    -- Target gates (strictly fail-closed when APIs return secret or throw).
    local exists
    if type(_G.UnitExists) == "function" then exists = PlainBool(_G.UnitExists, "target") end
    if exists ~= true then return false, exists == false and "notarget" or "target?" end

    if type(_G.UnitIsDead) == "function" then
        local dead = PlainBool(_G.UnitIsDead, "target")
        st.lastTargetDead = dead
        if dead == true then return false, "dead" end
        if dead == nil then return false, "dead?" end
    end

    local canAttack
    if type(_G.UnitCanAttack) == "function" then canAttack = PlainBool(_G.UnitCanAttack, "player", "target") end
    if canAttack ~= true then return false, canAttack == false and "friendly" or "attack?" end

    if type(_G.UnitCanAssist) == "function" then
        local assist = PlainBool(_G.UnitCanAssist, "player", "target")
        if assist == true then return false, "friendly" end
        if assist == nil then return false, "friendly?" end
    end

    local tMode = TargetMode()
    if tMode == "boss" then
        local boss, readable = IsBossTarget()
        if not boss then return false, readable and "boss" or "boss?" end
    elseif tMode == "elite" then
        local boss = IsBossTarget()
        if not boss then
            if type(_G.UnitClassification) ~= "function" then return false, "elite?" end
            local ok, cls = pcall(_G.UnitClassification, "target")
            if not (ok and Plain(cls) and type(cls) == "string") then return false, "elite?" end
            if not C.ELITE_CLASSES[cls] then return false, "elite" end
        end
    end

    local mode = MissingMode()
    local wantBox = (mode == "hide") and "flow" or "slot"
    local ready = st.activeContainer == wantBox
        and ((wantBox == "flow" and ui.flowBox ~= nil) or (wantBox == "slot" and ui.slotBox ~= nil))
    if not ready then return false, st.pending and "pending" or "none" end
    return true, "ok"
end

-- ---------------------------------------------------------------------------------------------
-- Duration formatter, ColorCurve warning & 3-stage pcall SetDurationText ladder.
-- ---------------------------------------------------------------------------------------------
local function WholeFormatter()
    if st.wholeFmt ~= nil then return st.wholeFmt or nil end
    st.wholeFmt = false
    local su = _G.C_StringUtil
    if not (su and type(su.CreateNumericRuleFormatter) == "function") then return nil end
    local ok, fmt = pcall(su.CreateNumericRuleFormatter)
    if ok and fmt and pcall(fmt.SetBreakpoints, fmt, { { threshold = 0, step = 1, format = "%d" } }) then
        st.wholeFmt = fmt
    end
    return st.wholeFmt or nil
end

local function DurationSig()
    local db = Db()
    if db.rdWarn == false then return "off" end
    return tostring(WarnAt()) .. (db.rdWarnBlink == true and ":b" or ":s")
end

local function ConfigSig()
    local db = Db()
    return table.concat({
        tostring(Armed()),
        ShowMode(), TargetMode(), MissingMode(),
        tostring(db.rdHighlightCombat ~= false),
        tostring(PerRow()), GrowH(), GrowV(),
        tostring(IconSize()), tostring(GapX()), tostring(GapY()),
        tostring(db.rdBg == true),
        tostring(db.rdSwipe ~= false), tostring(db.rdTimer ~= false), tostring(db.rdStacks ~= false),
        DurationSig(),
        tostring(db.rdClassMark ~= false),
        tostring(db.rdBarScale or 1),
        tostring(db.rdPicked or ""), tostring(db.rdOrder or ""),
        tostring(db.rdSplit or ""), tostring(db.rdOwn or ""),
        tostring(db.pvpHideTargetChips == true),
    }, "|")
end

local function WarnColorCurve()
    local db = Db()
    if db.rdWarn == false then return nil, "off" end
    local sig = DurationSig()
    local cached = st.curveCache[sig]
    if cached ~= nil then return cached or nil, sig end
    local util = _G.C_CurveUtil
    local types = _G.Enum and _G.Enum.LuaCurveType
    local makeColor = _G.CreateColor
    if not (util and type(util.CreateColorCurve) == "function" and types and types.Step and type(makeColor) == "function") then
        st.curveCache[sig] = false
        return nil, sig
    end
    local ok, curve = pcall(util.CreateColorCurve)
    if not (ok and curve) then st.curveCache[sig] = false; return nil, sig end
    local UI = ns.UI
    local miss = (UI and UI.SIGNAL and UI.SIGNAL.miss and UI.SIGNAL.miss.text) or { 1.000, 0.620, 0.655 }
    local amber = (UI and UI.SIGNAL and UI.SIGNAL.amber and UI.SIGNAL.amber.text) or { 1.000, 0.825, 0.400 }
    local white = (UI and UI.COLOR and UI.COLOR.white) or { 1, 1, 1 }
    local at = WarnAt()
    local blink = db.rdWarnBlink == true

    local setOk = pcall(function()
        curve:SetType(types.Step)
        if blink then
            local steps = at * 2
            for i = 0, steps - 1 do
                local c = (i % 2 == 0) and miss or amber
                curve:AddPoint(i * 0.5, makeColor(c[1], c[2], c[3], 1))
            end
            curve:AddPoint(at, makeColor(white[1], white[2], white[3], 1))
        else
            curve:AddPoint(0, makeColor(miss[1], miss[2], miss[3], 1))
            if at > 3 then
                curve:AddPoint(3, makeColor(amber[1], amber[2], amber[3], 1))
            end
            curve:AddPoint(at, makeColor(white[1], white[2], white[3], 1))
        end
    end)
    st.curveCache[sig] = setOk and curve or false
    return setOk and curve or nil, sig
end

-- 3-stage pcall ladder: (1) full formatter/binding + ColorCurve, (2) formatter only, (3) bare {}.
-- Explicit nil check on RemainingDuration because the Forever enum value is 0!
local function ApplyDurationText(button, secs)
    if not (button and secs and type(button.SetDurationText) == "function") then return "fail" end
    local fmt = WholeFormatter()
    local curve = WarnColorCurve()
    local opts
    if Db().rdWarn ~= false and Db().rdWarnBlink == true
        and _G.C_DurationUtil and type(_G.C_DurationUtil.CreateDurationTextBinding) == "function" then
        local okB, binding = pcall(_G.C_DurationUtil.CreateDurationTextBinding)
        if okB and binding then
            if fmt and binding.SetFormatter then pcall(binding.SetFormatter, binding, fmt) end
            if binding.SetUpdateInterval then pcall(binding.SetUpdateInterval, binding, 0.25) end
            opts = { binding = binding }
        end
    end
    if not opts then opts = fmt and { textFormatter = fmt } or {} end
    if curve then
        local e = _G.Enum and _G.Enum.DurationTextBindingProperty
        local prop = e and e.RemainingDuration
        if prop == nil then prop = 0 end
        opts.textColor = { curve = curve, property = prop }
    end
    if opts.textColor then
        local ok1, res1 = pcall(button.SetDurationText, button, secs, opts)
        if ok1 and res1 ~= false then return "curve" end
        opts.textColor = nil
        if opts.binding and fmt then opts = { textFormatter = fmt } end
    end
    if opts.textFormatter or opts.binding then
        local ok2, res2 = pcall(button.SetDurationText, button, secs, opts)
        if ok2 and res2 ~= false then return "fmt" end
    end
    local ok3, res3 = pcall(button.SetDurationText, button, secs, {})
    if ok3 and res3 ~= false then return "bare" end
    return "fail"
end

-- ---------------------------------------------------------------------------------------------
-- Grid math & visual building blocks (The Signal design, whole pixels, >= 12 px).
-- ---------------------------------------------------------------------------------------------
local function SlotPos(index, total, perRow, sz, gx, gy, growH, growV, totalW, totalH)
    local row = math.floor((index - 1) / perRow)
    local col = (index - 1) % perRow
    local rows = math.ceil(total / perRow)
    local inRow = (row == rows - 1) and (total - row * perRow) or perRow
    local rowW = inRow * sz + math.max(0, inRow - 1) * gx
    local rowX
    if growH == "left" then
        rowX = totalW - rowW
        col = inRow - 1 - col
    elseif growH == "center" then
        rowX = math.floor((totalW - rowW) / 2)
    else
        rowX = 0
    end
    local x = rowX + col * (sz + gx)
    local y
    if growV == "up" then
        y = totalH - sz - row * (sz + gy)
    else
        y = row * (sz + gy)
    end
    return x, y
end

local function TimerFontSize(sz, stackable)
    if stackable then return math.max(12, S.TILE.TIME_MINI or 13) end
    return sz >= 32 and 14 or 12
end

local function BuildClassPip(parent, level)
    local UI = ns.UI
    local gold = (UI and UI.SIGNAL and UI.SIGNAL.now and UI.SIGNAL.now.line) or { 1.000, 0.812, 0.329 }
    local pip = CreateFrame("Frame", nil, parent)
    pip:SetSize(C.PIP + 2, C.PIP + 2)
    pip:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -1, -1)
    if level then pip:SetFrameLevel(level) end
    local k = pip:CreateTexture(nil, "BACKGROUND")
    k:SetColorTexture(0, 0, 0, 1)
    k:SetAllPoints(pip)
    local dot = pip:CreateTexture(nil, "OVERLAY")
    dot:SetColorTexture(gold[1], gold[2], gold[3], 1)
    dot:SetPoint("TOPLEFT", pip, "TOPLEFT", 1, -1)
    dot:SetPoint("BOTTOMRIGHT", pip, "BOTTOMRIGHT", -1, 1)
    if UI and UI.Unsnap then UI.Unsnap(k); UI.Unsnap(dot) end
    pip:Hide()
    return pip
end

local function HighlightActiveNow()
    if MissingMode() ~= "highlight" then return false end
    if Db().rdHighlightCombat == false then return true end
    return S.inCombat == true and st.highlightHot == true
end

local function PaintCell(cell, def)
    if not cell then return end
    local lit = HighlightActiveNow()
    if rawget(cell, "_lit") ~= lit then
        cell._lit = lit
        if cell.icon then
            if cell.icon.SetDesaturated then cell.icon:SetDesaturated(not lit) end
            cell.icon:SetAlpha(lit and 1 or C.DIM_ALPHA)
        end
        if cell.hlInner then cell.hlInner:SetShown(lit) end
    end
    if cell.pip then
        local showPip = Db().rdClassMark ~= false and Data.CanClassApply(def, ClassNow())
        if rawget(cell, "_pip") ~= showPip then
            cell._pip = showPip
            cell.pip:SetShown(showPip)
        end
    end
end

local function NewCell(parent, def, iconTex)
    local UI = ns.UI
    local cell = CreateFrame("Frame", nil, parent)
    cell:EnableMouse(false)
    local bg = cell:CreateTexture(nil, "BACKGROUND")
    bg:SetColorTexture(0, 0, 0, 1)
    bg:SetAllPoints(cell)
    local icon = cell:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", cell, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(C.CROP, 1 - C.CROP, C.CROP, 1 - C.CROP)
    if iconTex then icon:SetTexture(iconTex) end
    if UI and UI.Unsnap then UI.Unsnap(bg); UI.Unsnap(icon) end

    local rim = UI and UI.Lines and UI.Lines(cell, UI.COLOR.key, 0, "OVERLAY", 1, "tlrb", 1) or nil
    local missCol = (UI and UI.SIGNAL and UI.SIGNAL.miss and UI.SIGNAL.miss.line) or { 0.941, 0.176, 0.294 }
    local hlInner = CreateFrame("Frame", nil, cell)
    hlInner:SetAllPoints(cell)
    hlInner:SetFrameLevel(cell:GetFrameLevel() + 2)
    if UI and UI.Lines then UI.Lines(hlInner, missCol, 1, "OVERLAY", 2, "tlrb", 2) end
    hlInner:Hide()

    cell.bg, cell.icon, cell.rim, cell.hlInner = bg, icon, rim, hlInner
    cell.pip = BuildClassPip(cell, cell:GetFrameLevel() + 3)
    cell.def = def
    PaintCell(cell, def)
    return cell
end

local function RefreshCellLook()
    for _, slot in ipairs(st.activeSlots) do
        local cell = ui.cells[slot.variantKey]
        if cell then PaintCell(cell, slot.def) end
    end
end

-- Build the active-debuff face strictly inside AuraContainer's initializeFrame window.
local function InitAuraButton(button, rec, cell, isSlot)
    local UI = ns.UI
    local sz = IconSize()
    pcall(button.EnableMouse, button, false)
    if button.SetMouseClickEnabled then pcall(button.SetMouseClickEnabled, button, false) end
    if isSlot and cell then
        button:SetAllPoints(cell)
    else
        button:SetSize(sz, sz)
    end

    local def = rec.def
    local stackable = def.stackable == true
    local iconTex = Data.ResolveIcon(def, ClassNow())
    local swipe, secs, face, gate, chip, veil

    if stackable and S.TimedStackFace and S.BindTimedStack then
        face = S.TimedStackFace(button, { fillParent = true, size = sz, tone = "run" })
        if iconTex and face.icon then face.icon:SetTexture(iconTex) end
        veil = face.frame:CreateTexture(nil, "ARTWORK", nil, 1)
        veil:SetAllPoints(face.icon)
        veil:SetColorTexture(INK[1], INK[2], INK[3], C.PRESENT_VEIL)
        veil:Hide()

        if UI and UI.Cooldown then
            swipe = UI.Cooldown(face.frame, { hideNumbers = true, swipe = UI.SWIPE })
        else
            local okC, made = pcall(CreateFrame, "Cooldown", nil, face.frame, "CooldownFrameTemplate")
            if okC and made then
                made.noCooldownCount = true
                if made.SetHideCountdownNumbers then made:SetHideCountdownNumbers(true) end
                swipe = made
            end
        end
        if swipe then
            swipe:SetAllPoints(face.icon)
            swipe:SetFrameLevel(face.frame:GetFrameLevel() + 1)
            if face.bar then face.bar:SetFrameLevel(swipe:GetFrameLevel() + 1) end
            if face.textHolder then face.textHolder:SetFrameLevel(swipe:GetFrameLevel() + 2) end
            if button.SetDurationCooldown then pcall(button.SetDurationCooldown, button, swipe) end
        end

        chip, gate = S.BindTimedStack(button, face, { min = 1, max = def.maxStacks or 5 })
        secs = face.secs
    else
        local frame = CreateFrame("Frame", nil, button)
        frame:SetAllPoints(button)
        local key = frame:CreateTexture(nil, "BACKGROUND")
        key:SetColorTexture(0, 0, 0, 1)
        key:SetAllPoints(frame)
        local icon = frame:CreateTexture(nil, "ARTWORK", nil, 0)
        icon:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        icon:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
        icon:SetTexCoord(C.CROP, 1 - C.CROP, C.CROP, 1 - C.CROP)
        if iconTex then icon:SetTexture(iconTex) end

        veil = frame:CreateTexture(nil, "ARTWORK", nil, 1)
        veil:SetAllPoints(icon)
        veil:SetColorTexture(INK[1], INK[2], INK[3], C.PRESENT_VEIL)
        veil:Hide()

        if UI and UI.Cooldown then
            swipe = UI.Cooldown(frame, { hideNumbers = true, swipe = UI.SWIPE })
        else
            local okC, made = pcall(CreateFrame, "Cooldown", nil, frame, "CooldownFrameTemplate")
            if okC and made then
                made.noCooldownCount = true
                if made.SetHideCountdownNumbers then made:SetHideCountdownNumbers(true) end
                swipe = made
            end
        end
        if swipe then
            swipe:SetAllPoints(icon)
            swipe:SetFrameLevel(frame:GetFrameLevel() + 1)
        end

        local barBack = frame:CreateTexture(nil, "ARTWORK", nil, 2)
        barBack:SetColorTexture(0, 0, 0, 0.90)
        barBack:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        barBack:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
        barBack:SetHeight(C.RUN_H + 1)
        local bar = CreateFrame("StatusBar", nil, frame)
        bar:SetFrameLevel((swipe and swipe:GetFrameLevel() or frame:GetFrameLevel()) + 1)
        bar:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        bar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
        bar:SetHeight(C.RUN_H)
        bar:SetStatusBarTexture(C.WHITE)
        local runCol = (UI and UI.SIGNAL and UI.SIGNAL.run and UI.SIGNAL.run.line) or { 0.227, 0.816, 0.471 }
        bar:SetStatusBarColor(runCol[1], runCol[2], runCol[3])
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(1)

        local over = CreateFrame("Frame", nil, frame)
        over:SetAllPoints(frame)
        over:SetFrameLevel(bar:GetFrameLevel() + 1)
        secs = over:CreateFontString(nil, "OVERLAY")
        local fSize = TimerFontSize(sz, false)
        ns.SetFont(secs, fSize, "OUTLINE")
        secs:SetTextColor(1, 1, 1)
        local drop = UI and UI.FigureDrop and UI.FigureDrop(fSize) or 0
        secs:SetPoint("CENTER", over, "CENTER", 0, drop)

        if UI and UI.Unsnap then UI.Unsnap(key); UI.Unsnap(icon); UI.Unsnap(barBack) end
        if button.SetIcon then pcall(button.SetIcon, button, icon) end
        if swipe and button.SetDurationCooldown then pcall(button.SetDurationCooldown, button, swipe) end
        if button.SetDurationBar then
            local running = _G.Enum and _G.Enum.StatusBarTimerDirection and _G.Enum.StatusBarTimerDirection.RemainingTime
            pcall(button.SetDurationBar, button, bar, running ~= nil and { direction = running } or {})
        end
        face = { frame = frame, icon = icon, bar = bar, textHolder = over, secs = secs }
    end

    local tier = ApplyDurationText(button, secs)
    st.durTier = tier

    -- Apply current OOC display switches while still inside the open creation window.
    local db = Db()
    if swipe then pcall(swipe.SetAlpha, swipe, db.rdSwipe ~= false and 1 or 0) end
    if secs then pcall(secs.SetAlpha, secs, db.rdTimer ~= false and 1 or 0) end
    if gate then pcall(gate.SetAlpha, gate, db.rdStacks ~= false and 1 or 0) end
    local showVeil = isSlot and MissingMode() == "highlight"
    if veil then pcall(veil.SetShown, veil, showVeil) end

    local entry = {
        button = button,
        face = face,
        swipe = swipe,
        secs = secs,
        gate = gate,
        chip = chip,
        veil = veil,
        durSig = DurationSig(),
        sizeApplied = sz,
        visSig = (db.rdSwipe ~= false and "1" or "0")
            .. (db.rdTimer ~= false and "1" or "0")
            .. (db.rdStacks ~= false and "1" or "0")
            .. (showVeil and "1" or "0"),
    }
    -- Forever's AddAuraGroup pre-creates a 10-button batch (CreateFrameBatch): track every button so
    -- OOC updates and RefreshFonts never leave button #1 stale while only updating button #10.
    rec.buttons = rec.buttons or {}
    rec.buttons[#rec.buttons + 1] = entry
    if #rec.buttons == 1 then
        rec.button = button
        rec.face = face
        rec.swipe = swipe
        rec.secs = secs
        rec.gate = gate
        rec.chip = chip
        rec.veil = veil
        rec.durSig = entry.durSig
        rec.sizeApplied = sz
        rec.visSig = entry.visSig
    end
end

-- Strictly OOC, change-guarded update of display toggles & warning ColorCurve on all buttons of a rec.
local function SyncButtonEntryOOC(entry, def, isSlot, visSig, durSig, sz, db, showVeil)
    if not (entry and entry.button) then return end
    if entry.visSig ~= visSig then
        if entry.swipe then pcall(entry.swipe.SetAlpha, entry.swipe, db.rdSwipe ~= false and 1 or 0) end
        if entry.secs then pcall(entry.secs.SetAlpha, entry.secs, db.rdTimer ~= false and 1 or 0) end
        if entry.gate then pcall(entry.gate.SetAlpha, entry.gate, db.rdStacks ~= false and 1 or 0) end
        if entry.veil then pcall(entry.veil.SetShown, entry.veil, showVeil) end
        entry.visSig = visSig
    end

    if entry.durSig ~= durSig and entry.secs then
        local tier = ApplyDurationText(entry.button, entry.secs)
        if tier ~= "fail" then
            entry.durSig = durSig
            st.durTier = tier
        end
    end

    if entry.sizeApplied ~= sz then
        if not isSlot then pcall(entry.button.SetSize, entry.button, sz, sz) end
        if entry.secs and not (def and def.stackable) then
            local fSize = TimerFontSize(sz, false)
            pcall(ns.SetFont, entry.secs, fSize, "OUTLINE")
        end
        entry.sizeApplied = sz
    end
end

local function SyncButtonOOC(rec, isSlot)
    if not rec or AurasClosed() then return end
    local list = rec.buttons
    if not (list and #list > 0) then return end
    local db = Db()
    local showVeil = isSlot and MissingMode() == "highlight"
    local visSig = (db.rdSwipe ~= false and "1" or "0")
        .. (db.rdTimer ~= false and "1" or "0")
        .. (db.rdStacks ~= false and "1" or "0")
        .. (showVeil and "1" or "0")
    local durSig = DurationSig()
    local sz = IconSize()
    for i = 1, #list do
        SyncButtonEntryOOC(list[i], rec.def, isSlot, visSig, durSig, sz, db, showVeil)
    end
    local first = list[1]
    rec.visSig, rec.durSig, rec.sizeApplied = first.visSig, first.durSig, first.sizeApplied
end

-- ---------------------------------------------------------------------------------------------
-- Target unit-event helper frame (managed OOC only; Specs.lua UNIT_EVENTS is player-only).
-- ---------------------------------------------------------------------------------------------
local function RefreshTargetAuras()
    local box = (st.activeContainer == "flow") and ui.flowBox
        or (st.activeContainer == "slot" and ui.slotBox) or nil
    if box and box.UpdateAllAuras then
        -- Blizzard marks the existing container dirty. No group, button or listener changes.
        local ok = pcall(box.UpdateAllAuras, box)
        if ok then st.targetDirty = nil end
    end
end

local function UpdateVisibility()
    st.filtered = ns.WarningsOnly()
    if not ui.frame then
        local _, why = Wanted()
        st.visible, st.lastReason = false, why
        return false, why
    end
    local want, why = Wanted()
    st.lastReason = why
    local showUnlock = st.unlocked == true and not S.inCombat and Enabled()
    local showLive = want and not showUnlock
    if showLive and st.targetDirty then RefreshTargetAuras() end
    st.visible = showLive or showUnlock

    S.Visible(ui.frame, st.visible)
    if ui.slotWrap then S.Visible(ui.slotWrap, showLive and st.activeContainer == "slot") end
    if ui.flowWrap then S.Visible(ui.flowWrap, showLive and st.activeContainer == "flow") end
    if ui.unlockSample then
        if showUnlock and ui.unlockSample.Refresh then pcall(ui.unlockSample.Refresh, ui.unlockSample) end
        S.Visible(ui.unlockSample, showUnlock)
    end
    if showLive and MissingMode() ~= "hide" then RefreshCellLook() end
    return st.visible, why
end
RD.UpdateVisibility = UpdateVisibility

local function SyncTargetEventsOOC()
    if Locked() then st.pending = true; return end
    local want = Armed()
    if want then
        if not ui.tgtEv then
            local ev = CreateFrame("Frame")
            ev:SetScript("OnEvent", function(_, event, unit)
                if unit ~= nil and unit ~= "target" then return end
                if event == "UNIT_HEALTH" and st.lastTargetDead ~= nil and type(_G.UnitIsDead) == "function" then
                    if PlainBool(_G.UnitIsDead, "target") == st.lastTargetDead then return end
                end
                UpdateVisibility()
            end)
            ui.tgtEv = ev
        end
        if not st.tgtEvRegistered then
            local allOk = true
            for i = 1, #C.TARGET_EVENTS do
                local ok = pcall(ui.tgtEv.RegisterUnitEvent, ui.tgtEv, C.TARGET_EVENTS[i], "target")
                if not ok then allOk = false end
            end
            st.tgtEvRegistered = allOk
        end
    elseif ui.tgtEv and st.tgtEvRegistered then
        for i = 1, #C.TARGET_EVENTS do
            pcall(ui.tgtEv.UnregisterEvent, ui.tgtEv, C.TARGET_EVENTS[i])
        end
        st.tgtEvRegistered = false
    end
end

-- ---------------------------------------------------------------------------------------------
-- Root, slotBox (dim/highlight) & flowBox (hide) lazy OOC builders.
-- ---------------------------------------------------------------------------------------------
local function EnsureRoot()
    if ui.frame then return ui.frame end
    if Locked() then st.pending = true; return nil end
    local f = S.AnchorFrame(anchor)
    ui.frame = f
    f:Show()
    S.Visible(f, false)

    local sw = CreateFrame("Frame", nil, f, "DisableUntrustedLayoutScriptsTemplate")
    sw:SetAllPoints(f)
    sw:Show()
    S.Visible(sw, false)
    ui.slotWrap = sw

    local bgSpan = CreateFrame("Frame", nil, sw)
    bgSpan:SetPoint("TOPLEFT", sw, "TOPLEFT", -2, 2)
    bgSpan:SetPoint("BOTTOMRIGHT", sw, "BOTTOMRIGHT", 2, -2)
    ui.bgSpan = bgSpan
    if ns.UI and ns.UI.Band then
        ui.bgBand = ns.UI.Band(sw)
        ui.bgBand:Hide()
    end

    local fw = CreateFrame("Frame", nil, f, "DisableUntrustedLayoutScriptsTemplate")
    fw:SetAllPoints(f)
    fw:Show()
    S.Visible(fw, false)
    ui.flowWrap = fw
    return f
end

local function EnsureSlotBox()
    if ui.slotBox then return ui.slotBox end
    if AurasClosed() then st.pending = true; return nil end
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then
        st.failed, st.why = true, ShortErr(whyA)
        return nil
    end
    local box
    local ok, err = pcall(function()
        box = CreateFrame("AuraContainer", nil, ui.slotWrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        if box:SetUnit("target") == false then error("unit refused", 0) end
        box:SetAllPoints(ui.slotWrap)
        box:SetFrameLevel(ui.slotWrap:GetFrameLevel() + 4)
        box:Show()
    end)
    if not ok then
        if box then pcall(box.Hide, box) end
        st.failed, st.why = true, ShortErr(err)
        return nil
    end
    ui.slotBox = box
    return box
end

local function ConfigureFlowContainer(box, perRow, sz, gx, growH, growV)
    local util = _G.AnchorUtil
    local axis = util and util.FlowLayoutAxis and util.FlowLayoutAxis.Horizontal
    local flow = util and util.FlowDirection
    if not (flow and flow.Right and flow.Left and flow.Down and flow.Up) then
        return false, "no flow layout"
    end
    local hDir = (growH == "left") and flow.Left or flow.Right
    local vDir = (growV == "up") and flow.Up or flow.Down
    local anchorPt
    if growH == "left" then
        anchorPt = (growV == "up") and "BOTTOMRIGHT" or "TOPRIGHT"
    else
        anchorPt = (growV == "up") and "BOTTOMLEFT" or "TOPLEFT"
    end
    local wrapPt = (growH == "center") and ((growV == "up") and "BOTTOM" or "TOP") or anchorPt
    local lineW = perRow * sz + math.max(0, perRow - 1) * gx

    local ok, err = pcall(function()
        if axis and box.SetFlowLayoutAxis then box:SetFlowLayoutAxis(axis) end
        local setAnchor = box.SetFlowLayoutAnchorPoint or box.SetAuraLayoutAnchorPoint
        if setAnchor then setAnchor(box, anchorPt) end
        local setGrowth = box.SetFlowLayoutGrowthDirection or box.SetAuraLayoutGrowthDirection
        if setGrowth then setGrowth(box, hDir, vDir) end
        local setMax = box.SetFlowLayoutMaximumLineSize or box.SetAuraLayoutRowWidth
        if setMax then setMax(box, lineW) end
        box:ClearAllPoints()
        box:SetPoint(wrapPt, ui.flowWrap, wrapPt, 0, 0)
    end)
    if not ok then return false, ShortErr(err) end
    return true
end

local function EnsureFlowBox()
    if ui.flowBox then return ui.flowBox end
    if AurasClosed() then st.pending = true; return nil end
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then
        st.failed, st.why = true, ShortErr(whyA)
        return nil
    end
    local box
    local ok, err = pcall(function()
        box = CreateFrame("AuraContainer", nil, ui.flowWrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        if box:SetUnit("target") == false then error("unit refused", 0) end
        box:SetSize(1, IconSize())
        box:Show()
    end)
    if not ok then
        if box then pcall(box.Hide, box) end
        st.failed, st.why = true, ShortErr(err)
        return nil
    end
    local okCfg, cfgWhy = ConfigureFlowContainer(box, PerRow(), IconSize(), GapX(), GrowH(), GrowV())
    if not okCfg then
        pcall(box.Hide, box)
        st.failed, st.why = true, cfgWhy
        return nil
    end
    ui.flowBox = box
    return box
end

local function BuildGroupLayout(sz, gx, gy, idx, withIndex)
    local t = {
        elementWidth = sz,
        elementHeight = sz,
        elementSpacing = gx,
        lineSpacing = gy,
        groupSpacing = 0,
        groupLineSpacing = gy,
    }
    if withIndex then t.layoutIndex = idx end
    return t
end

local function SyncSlotModeOOC(slots, totalW, totalH, sz, gx, gy, perRow, growH, growV)
    local box = EnsureSlotBox()
    if not box then return false end
    if box.SetEnabled then pcall(box.SetEnabled, box, true) end
    if ui.flowBox and ui.flowBox.SetEnabled then pcall(ui.flowBox.SetEnabled, ui.flowBox, false) end

    local activeSet = {}
    for i = 1, #slots do
        local slot = slots[i]
        local vk = slot.variantKey
        activeSet[vk] = true
        local rec = ui.slotRecs[vk]
        if not rec then
            local cell = ui.cells[vk] or NewCell(ui.slotWrap, slot.def, slot.icon)
            ui.cells[vk] = cell
            rec = { def = slot.def, cell = cell, variantKey = vk }
            local ok, res = pcall(box.AddAuraSlot, box, vk, slot.filter, {
                candidateFilters = { includeSpellIDs = slot.def.ids },
                initializeFrame = function(b) InitAuraButton(b, rec, cell, true) end,
            })
            if not ok or res == false then
                local msg = ShortErr(ok and "slot refused" or res)
                st.slotErr = msg
                st.failed, st.why = true, "slot:" .. msg
                cell:Hide()
                return false
            end
            ui.slotRecs[vk] = rec
            st.builtSlots = st.builtSlots + 1
        end
        local cell = rec.cell
        local x, y = SlotPos(i, #slots, perRow, sz, gx, gy, growH, growV, totalW, totalH)
        cell:SetSize(sz, sz)
        cell:ClearAllPoints()
        cell:SetPoint("TOPLEFT", ui.slotWrap, "TOPLEFT", x, -y)
        if slot.icon and cell.icon then cell.icon:SetTexture(slot.icon) end
        cell:Show()
        PaintCell(cell, slot.def)
        SyncButtonOOC(rec, true)
    end

    for vk, rec in pairs(ui.slotRecs) do
        local on = activeSet[vk] == true
        if box.SetAuraSlotEnabled then pcall(box.SetAuraSlotEnabled, box, vk, on) end
        if not on and rec.cell then rec.cell:Hide() end
    end

    if ui.bgBand then
        if Db().rdBg == true and #slots > 0 then
            ui.bgBand:Span(ui.bgSpan, ui.bgSpan)
        else
            ui.bgBand:Hide()
        end
    end
    st.activeContainer = "slot"
    return true
end

local function SyncFlowModeOOC(slots, sz, gx, gy, perRow, growH, growV)
    local box = EnsureFlowBox()
    if not box then return false end
    if ui.slotBox and ui.slotBox.SetEnabled then pcall(ui.slotBox.SetEnabled, ui.slotBox, false) end
    if ui.bgBand then ui.bgBand:Hide() end
    if box.SetEnabled then pcall(box.SetEnabled, box, true) end

    ConfigureFlowContainer(box, perRow, sz, gx, growH, growV)

    local activeSet = {}
    for i = 1, #slots do
        local slot = slots[i]
        local vk = slot.variantKey
        local gKey = "RD_" .. vk
        activeSet[vk] = true
        local rec = ui.flowRecs[vk]
        local layoutSig = ("%d:%d:%d:%d"):format(sz, gx, gy, i)
        if not rec then
            rec = { def = slot.def, groupKey = gKey, variantKey = vk }
            local ok, res = pcall(box.AddAuraGroup, box, gKey, slot.filter, {
                maxFrameCount = 1,
                candidateFilters = { includeSpellIDs = slot.def.ids },
                layout = BuildGroupLayout(sz, gx, gy, i, true),
                initializeFrame = function(b) InitAuraButton(b, rec, nil, false) end,
            })
            if not ok or res == false then
                st.layoutFallback = true
                ok, res = pcall(box.AddAuraGroup, box, gKey, slot.filter, {
                    maxFrameCount = 1,
                    candidateFilters = { includeSpellIDs = slot.def.ids },
                    layout = BuildGroupLayout(sz, gx, gy, i, false),
                    initializeFrame = function(b) InitAuraButton(b, rec, nil, false) end,
                })
            end
            if not ok or res == false then
                local msg = ShortErr(ok and "group refused" or res)
                st.slotErr = msg
                st.failed, st.why = true, "group:" .. msg
                return false
            end
            rec.layoutSig = layoutSig
            ui.flowRecs[vk] = rec
            st.builtGroups = st.builtGroups + 1
        else
            if rec.layoutSig ~= layoutSig and type(box.SetAuraGroupLayout) == "function" then
                local okL, resL = pcall(box.SetAuraGroupLayout, box, gKey, BuildGroupLayout(sz, gx, gy, i, not st.layoutFallback))
                if not (okL and resL ~= false) and not st.layoutFallback then
                    st.layoutFallback = true
                    pcall(box.SetAuraGroupLayout, box, gKey, BuildGroupLayout(sz, gx, gy, i, false))
                end
                rec.layoutSig = layoutSig
            end
            SyncButtonOOC(rec, false)
        end
    end

    for vk, rec in pairs(ui.flowRecs) do
        local on = activeSet[vk] == true
        if on then
            if box.SetAuraGroupMaxFrameCount then pcall(box.SetAuraGroupMaxFrameCount, box, rec.groupKey, 1) end
            if box.SetAuraGroupEnabled then pcall(box.SetAuraGroupEnabled, box, rec.groupKey, true) end
        else
            if box.SetAuraGroupEnabled then pcall(box.SetAuraGroupEnabled, box, rec.groupKey, false) end
            if box.SetAuraGroupMaxFrameCount then pcall(box.SetAuraGroupMaxFrameCount, box, rec.groupKey, 0) end
        end
    end
    st.activeContainer = "flow"
    return true
end

function RD.Apply()
    local wasPending = st.pending
    if not wasPending and Armed() and not Enabled() and not st.failed and st.appliedSig == ConfigSig() then
        UpdateVisibility()
        return
    end
    st.activeSlots = RD.ResolveSlots()
    local on = Armed()
    if not on then
        local hasLive = st.lastEnabled or st.activeContainer ~= nil
            or ui.slotBox ~= nil or ui.flowBox ~= nil or st.tgtEvRegistered
        if not hasLive then
            st.pending = false
            st.appliedSig = ConfigSig()
            UpdateVisibility()
            if wasPending then
                NotifyListChange()
                if ns.OptionsChanged then pcall(ns.OptionsChanged) end
            end
            return
        end
        if not Locked() and not AurasClosed() then
            local wasOn = st.lastEnabled
            st.lastEnabled = false
            SyncTargetEventsOOC()
            if wasOn and S.RegisterWanted then S.RegisterWanted() end
            if ui.slotBox and ui.slotBox.SetEnabled then pcall(ui.slotBox.SetEnabled, ui.slotBox, false) end
            if ui.flowBox and ui.flowBox.SetEnabled then pcall(ui.flowBox.SetEnabled, ui.flowBox, false) end
            st.activeContainer, st.targetDirty = nil, nil
            st.pending = false
            st.appliedSig = ConfigSig()
        else
            st.pending = true
        end
        UpdateVisibility()
        if wasPending and not st.pending then
            NotifyListChange()
            if ns.OptionsChanged then pcall(ns.OptionsChanged) end
        end
        return
    end

    if Locked() or AurasClosed() then
        st.pending = true
        UpdateVisibility()
        if not wasPending then NotifyListChange() end
        return
    end

    st.pending = false
    st.failed = false
    st.why = "none"
    st.slotErr = nil
    st.lastEnabled = true
    st.appliedSig = ConfigSig()

    SyncTargetEventsOOC()
    if S.RegisterWanted and (not S.Hears or not S.Hears(m)) then S.RegisterWanted() end

    local f = EnsureRoot()
    if not f then
        UpdateVisibility()
        if wasPending and not st.pending then
            NotifyListChange()
            if ns.OptionsChanged then pcall(ns.OptionsChanged) end
        end
        return
    end

    local totalW, totalH, _, _, sz, gx, gy = RD.GridMeasure(#st.activeSlots)
    anchor.w, anchor.h = totalW, totalH
    f:SetSize(totalW, totalH)
    S.PlaceAnchor(anchor)

    local okSync
    if MissingMode() == "hide" then
        okSync = SyncFlowModeOOC(st.activeSlots, sz, gx, gy, PerRow(), GrowH(), GrowV())
    else
        okSync = SyncSlotModeOOC(st.activeSlots, totalW, totalH, sz, gx, gy, PerRow(), GrowH(), GrowV())
    end
    if okSync then RefreshTargetAuras() end
    UpdateVisibility()
    if wasPending and not st.pending then
        NotifyListChange()
        if ns.OptionsChanged then pcall(ns.OptionsChanged) end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Preview stage that reuses its frames (Options RaidDebuffsPage & /hc unlock).
-- ---------------------------------------------------------------------------------------------
local SAMPLE_PRESET = {
    { state = "active", secs = "22", stacks = 5, share = 0.76 },
    { state = "warn",   secs = "4",  stacks = 0, share = 0.22 },
    { state = "miss" },
    { state = "active", secs = "18", stacks = 3, share = 0.62 },
    { state = "miss" },
    { state = "active", secs = "14", stacks = 0, share = 0.48 },
    { state = "warn",   secs = "2",  stacks = 2, share = 0.12 },
    { state = "active", secs = "26", stacks = 0, share = 0.86 },
}

local function BuildSampleCell(parent)
    local UI = ns.UI
    local cell = CreateFrame("Frame", nil, parent)
    cell:SetSize(32, 32)
    cell:EnableMouse(false)

    local key = cell:CreateTexture(nil, "BACKGROUND")
    key:SetColorTexture(0, 0, 0, 1)
    key:SetAllPoints(cell)

    local icon = cell:CreateTexture(nil, "ARTWORK", nil, 0)
    icon:SetPoint("TOPLEFT", cell, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(C.CROP, 1 - C.CROP, C.CROP, 1 - C.CROP)

    local veil = cell:CreateTexture(nil, "ARTWORK", nil, 1)
    veil:SetAllPoints(icon)
    veil:SetColorTexture(INK[1], INK[2], INK[3], C.PRESENT_VEIL)
    veil:Hide()

    local swipeShade = cell:CreateTexture(nil, "ARTWORK", nil, 2)
    swipeShade:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
    swipeShade:SetPoint("TOPRIGHT", icon, "TOPRIGHT", 0, 0)
    swipeShade:SetHeight(12)
    swipeShade:SetColorTexture(0, 0, 0, 0.34)
    swipeShade:Hide()

    local barBack = cell:CreateTexture(nil, "ARTWORK", nil, 3)
    barBack:SetColorTexture(0, 0, 0, 0.90)
    barBack:SetPoint("TOPLEFT", cell, "TOPLEFT", 1, -1)
    barBack:SetPoint("TOPRIGHT", cell, "TOPRIGHT", -1, -1)
    barBack:SetHeight(C.RUN_H + 1)

    local bar = cell:CreateTexture(nil, "ARTWORK", nil, 4)
    local runCol = (UI and UI.SIGNAL and UI.SIGNAL.run and UI.SIGNAL.run.line) or { 0.227, 0.816, 0.471 }
    bar:SetColorTexture(runCol[1], runCol[2], runCol[3], 1)
    bar:SetPoint("TOPLEFT", cell, "TOPLEFT", 1, -1)
    bar:SetHeight(C.RUN_H)

    local rim = UI and UI.Lines and UI.Lines(cell, UI.COLOR.key, 0, "OVERLAY", 1, "tlrb", 1) or nil
    local missCol = (UI and UI.SIGNAL and UI.SIGNAL.miss and UI.SIGNAL.miss.line) or { 0.941, 0.176, 0.294 }
    local hlInner = CreateFrame("Frame", nil, cell)
    hlInner:SetAllPoints(cell)
    hlInner:SetFrameLevel(cell:GetFrameLevel() + 1)
    if UI and UI.Lines then UI.Lines(hlInner, missCol, 1, "OVERLAY", 2, "tlrb", 2) end
    hlInner:Hide()

    local over = CreateFrame("Frame", nil, cell)
    over:SetAllPoints(cell)
    over:SetFrameLevel(cell:GetFrameLevel() + 2)
    local secs = over:CreateFontString(nil, "OVERLAY")
    ns.SetFont(secs, 14, "OUTLINE")
    secs:SetTextColor(1, 1, 1)
    secs:SetPoint("CENTER", over, "CENTER", 0, 0)

    local chip = UI and UI.CountChip and UI.CountChip(over, { field = cell }) or nil
    if chip then chip:Hide() end

    local pip = BuildClassPip(cell, cell:GetFrameLevel() + 4)
    if UI and UI.Unsnap then UI.Unsnap(key); UI.Unsnap(icon); UI.Unsnap(barBack); UI.Unsnap(bar) end

    cell.icon, cell.veil, cell.swipeShade = icon, veil, swipeShade
    cell.barBack, cell.bar, cell.rim, cell.hlInner = barBack, bar, rim, hlInner
    cell.over, cell.secs, cell.chip, cell.pip = over, secs, chip, pip
    cell:Hide()
    return cell
end

function RD.Sample(parent)
    local UI = ns.UI
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(284, 32)
    f:EnableMouse(false)

    local bgSpan = CreateFrame("Frame", nil, f)
    bgSpan:SetPoint("TOPLEFT", f, "TOPLEFT", -2, 2)
    bgSpan:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 2, -2)
    local bgBand = UI and UI.Band and UI.Band(f) or nil
    if bgBand then bgBand:Hide() end

    local pool = {}
    for i = 1, C.MAX_SAMPLE do
        pool[i] = BuildSampleCell(f)
    end
    f.pool = pool

    function f.Scale()
        if ns.RaidDebuffsScale then return ns.RaidDebuffsScale() end
        if ns.ElementScale then return ns.ElementScale("rdBarScale") end
        return 1
    end

    function f.Extent()
        return 2, 2, 2, 2
    end

    function f.Refresh()
        local db = Db()
        local mode = MissingMode()
        local sz, gx, gy = IconSize(), GapX(), GapY()
        local perRow, growH, growV = PerRow(), GrowH(), GrowV()
        local warnOn, warnAt = db.rdWarn ~= false, WarnAt()
        local showSwipe, showTimer, showStacks = db.rdSwipe ~= false, db.rdTimer ~= false, db.rdStacks ~= false
        local classMark, class = db.rdClassMark ~= false, ClassNow()

        local resolved = RD.ResolveSlots()
        if #resolved == 0 then
            for i = 1, 4 do
                local def = Data.ENTRIES[i]
                resolved[i] = { key = def.key, def = def, stackable = def.stackable == true, icon = Data.ResolveIcon(def, class) }
            end
        end

        local shown = {}
        for i = 1, math.min(#resolved, C.MAX_SAMPLE) do
            local preset = SAMPLE_PRESET[((i - 1) % #SAMPLE_PRESET) + 1]
            if not (mode == "hide" and preset.state == "miss") then
                shown[#shown + 1] = { slot = resolved[i], preset = preset }
            end
        end
        if #shown == 0 then
            shown[1] = { slot = resolved[1], preset = SAMPLE_PRESET[1] }
        end

        local totalW, totalH = RD.GridMeasure(#shown)
        f:SetSize(totalW, totalH)

        local missTxt = (UI and UI.SIGNAL and UI.SIGNAL.miss and UI.SIGNAL.miss.text) or { 1.000, 0.620, 0.655 }
        local amberTxt = (UI and UI.SIGNAL and UI.SIGNAL.amber and UI.SIGNAL.amber.text) or { 1.000, 0.825, 0.400 }

        for i = 1, C.MAX_SAMPLE do
            local cell = pool[i]
            local item = shown[i]
            if item then
                local slot, preset = item.slot, item.preset
                local x, y = SlotPos(i, #shown, perRow, sz, gx, gy, growH, growV, totalW, totalH)
                cell:SetSize(sz, sz)
                cell:ClearAllPoints()
                cell:SetPoint("TOPLEFT", f, "TOPLEFT", x, -y)
                if slot.icon then cell.icon:SetTexture(slot.icon) end

                local isMiss = preset.state == "miss"
                local isWarn = preset.state == "warn"
                local litMiss = isMiss and mode == "highlight"

                if cell.icon.SetDesaturated then cell.icon:SetDesaturated(isMiss and not litMiss) end
                cell.icon:SetAlpha((isMiss and not litMiss) and C.DIM_ALPHA or 1)
                cell.veil:SetShown((not isMiss) and mode == "highlight")
                cell.swipeShade:SetShown((not isMiss) and showSwipe)
                if cell.swipeShade:IsShown() then
                    cell.swipeShade:SetHeight(math.max(4, math.floor((sz - 2) * (1 - (preset.share or 0.5)))))
                end
                cell.barBack:SetShown(not isMiss)
                cell.bar:SetShown(not isMiss)
                if not isMiss then
                    cell.bar:SetWidth(math.max(2, math.floor((sz - 2) * (preset.share or 0.7))))
                end
                cell.hlInner:SetShown(litMiss)

                if (not isMiss) and showTimer then
                    local stackable = slot.stackable == true
                    local fSize = TimerFontSize(sz, stackable)
                    ns.SetFont(cell.secs, fSize, "OUTLINE")
                    cell.secs:ClearAllPoints()
                    if stackable then
                        if cell.secs.SetJustifyH then cell.secs:SetJustifyH("LEFT") end
                        cell.secs:SetPoint("TOPLEFT", cell.over, "TOPLEFT", 3, -4)
                    else
                        if cell.secs.SetJustifyH then cell.secs:SetJustifyH("CENTER") end
                        local drop = UI and UI.FigureDrop and UI.FigureDrop(fSize) or 0
                        cell.secs:SetPoint("CENTER", cell.over, "CENTER", 0, drop)
                    end
                    local secNum = isWarn and math.max(1, math.min(tonumber(preset.secs) or 4, warnAt - 1)) or tonumber(preset.secs) or 18
                    cell.secs:SetText(tostring(secNum))
                    if isWarn and warnOn then
                        local col = (secNum < 3) and missTxt or amberTxt
                        cell.secs:SetTextColor(col[1], col[2], col[3])
                    else
                        cell.secs:SetTextColor(1, 1, 1)
                    end
                    cell.secs:Show()
                else
                    cell.secs:Hide()
                end

                if cell.chip then
                    if (not isMiss) and showStacks and slot.stackable and (preset.stacks or 0) >= 1 then
                        cell.chip:SetCount(preset.stacks)
                    else
                        cell.chip:Hide()
                    end
                end
                cell.pip:SetShown(classMark and Data.CanClassApply(slot.def, class))
                cell:Show()
            else
                cell:Hide()
            end
        end

        if bgBand then
            if db.rdBg == true and mode ~= "hide" then
                bgBand:Span(bgSpan, bgSpan)
            else
                bgBand:Hide()
            end
        end
    end

    f.Refresh()
    return f
end

-- ---------------------------------------------------------------------------------------------
-- Anchor unlock/move hooks & module lifecycle callbacks.
-- ---------------------------------------------------------------------------------------------
anchor.OnUnlock = function(on)
    st.unlocked = on == true
    if st.unlocked and Enabled() and not Locked() then
        local f = EnsureRoot()
        if f then
            if not ui.unlockSample then
                ui.unlockSample = RD.Sample(f)
                ui.unlockSample:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
            end
            ui.unlockSample.Refresh()
            local w, h = RD.GridMeasure()
            anchor.w, anchor.h = w, h
            f:SetSize(w, h)
            S.PlaceAnchor(anchor)
        end
    end
    UpdateVisibility()
end

function m.OnCombat(_, entering)
    st.combatTok = st.combatTok + 1
    local tok = st.combatTok
    if entering then
        if st.appliedSig == nil then st.appliedSig = ConfigSig() end
        st.highlightHot = false
        if Armed() and MissingMode() == "highlight" and Db().rdHighlightCombat ~= false then
            if type(ns.After) == "function" and C.PULL_GRACE > 0 then
                ns.After(C.PULL_GRACE, function()
                    if tok ~= st.combatTok or not S.inCombat then return end
                    st.highlightHot = true
                    RefreshCellLook()
                end)
            else
                st.highlightHot = true
            end
        end
        UpdateVisibility()
    else
        st.highlightHot = false
        if st.pending then
            RD.Apply()
        else
            RefreshCellLook()
            UpdateVisibility()
        end
    end
end

function m.OnProfile()
    local hadPending = st.pending
    RD.Apply()
    if not (hadPending and not st.pending) then NotifyListChange() end
end

function m.OnOptionCombat()
    local sig = ConfigSig()
    if st.appliedSig ~= nil and sig == st.appliedSig then
        -- Returning to the original settings can unmute an existing container
        -- without a new target or health event. Never rebuild it in combat.
        if st.pending or st.filtered ~= ns.WarningsOnly() then UpdateVisibility() end
        return
    end
    local hasLive = st.lastEnabled or st.activeContainer ~= nil
        or ui.slotBox ~= nil or ui.flowBox ~= nil or st.tgtEvRegistered
    if not Enabled() and not hasLive then
        st.appliedSig = sig
        return
    end
    local was = st.pending
    st.pending = true
    UpdateVisibility()
    if not was then NotifyListChange() end
end

function m.OnOOCSync()
    if st.pending then
        RD.Apply()
        return
    end
    if not Enabled() then return end
    if st.failed then
        RD.Apply()
    else
        UpdateVisibility()
    end
end

function m.OnEvent(_, event, arg1)
    if event == "ENCOUNTER_START" then
        st.inEncounter = true
        UpdateVisibility()
        return
    end
    if event == "ENCOUNTER_END" then
        st.inEncounter = false
        UpdateVisibility()
        return
    end
    if event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_ENTERING_WORLD" then
        st.inEncounter = false
        if (Enabled() or st.pending) and not Locked() then
            RD.Apply()
        else
            UpdateVisibility()
        end
        return
    end
    if event == "ADDON_RESTRICTION_STATE_CHANGED" then
        if st.pending and not AurasClosed() then RD.Apply() else UpdateVisibility() end
        return
    end
    if event == "PLAYER_TARGET_CHANGED" then
        -- A paused bar keeps its native container through lockdown. Defer the full
        -- refresh until it becomes visible, even if there is no further target event.
        st.lastTargetDead = nil
        if st.activeContainer then st.targetDirty = true end
        if Enabled() then RefreshTargetAuras() end
        UpdateVisibility()
        return
    end
    if event == "GROUP_ROSTER_UPDATE" then
        UpdateVisibility()
        return
    end
    if event == "UNIT_HEALTH" then
        if arg1 ~= nil and arg1 ~= "target" then return end
        if st.lastTargetDead ~= nil and type(_G.UnitIsDead) == "function" then
            if PlainBool(_G.UnitIsDead, "target") == st.lastTargetDead then return end
        end
        UpdateVisibility()
        return
    end
    if event == "UNIT_FACTION" or event == "UNIT_FLAGS" then
        if arg1 == nil or arg1 == "target" then UpdateVisibility() end
    end
end

local function RefreshRecFonts(recs, sz)
    for _, rec in pairs(recs) do
        local list = rec.buttons
        if list then
            local fSize = TimerFontSize(sz, rec.def and rec.def.stackable)
            for i = 1, #list do
                local entry = list[i]
                if entry.secs then pcall(ns.SetFont, entry.secs, fSize, "OUTLINE") end
                if entry.chip and entry.chip.text and ns.UI and ns.UI.COUNT then
                    pcall(ns.SetFont, entry.chip.text, ns.UI.COUNT.SIZE, "")
                end
            end
        end
    end
end

function RD.RefreshFonts()
    if AurasClosed() then return end
    local sz = IconSize()
    RefreshRecFonts(ui.slotRecs, sz)
    RefreshRecFonts(ui.flowRecs, sz)
    if ui.unlockSample and ui.unlockSample.Refresh then pcall(ui.unlockSample.Refresh, ui.unlockSample) end
end

-- ---------------------------------------------------------------------------------------------
-- /hc check diagnostics (<= 80 chars/line, no secrets, names or amounts).
-- ---------------------------------------------------------------------------------------------
function m.State()
    if not Enabled() then return false, "off" end
    if st.failed then return false, "failed:" .. tostring(st.why) end
    return true, nil
end

function m.Check(_, add)
    local db = Db()
    if not Enabled() then
        add("active=no why=off")
        return
    end
    local _, why = Wanted()
    local vis = st.visible and "T" or "F"
    if st.failed then
        add("active=no why=failed:" .. tostring(st.why or "err"))
        add("vis=" .. vis)
    else
        add("active=yes")
        add("vis=" .. vis)
        add("why=" .. tostring(why))
    end
    add("mode=" .. MissingMode())
    add("show=" .. ShowMode())
    add("tgt=" .. TargetMode())
    add("slots=" .. tostring(#st.activeSlots))
    add(("built=%d/%d"):format(st.builtSlots, st.builtGroups))
    add("dur=" .. tostring(st.durTier))
    add(("pos=%.0f,%.0f"):format(tonumber(db.rdBarX) or C.DEFAULT_X, tonumber(db.rdBarY) or C.DEFAULT_Y))
    add(("scale=%.2f"):format(tonumber(db.rdBarScale) or 1))
    if st.pending then add("pending=T") end
    if st.layoutFallback then add("layoutFb=T") end
    if st.slotErr then add("err=" .. tostring(st.slotErr)) end
end

-- ---------------------------------------------------------------------------------------------
-- Test inspection & clean state reset helpers.
-- ---------------------------------------------------------------------------------------------
function RD.State()
    return {
        enabled = Enabled(),
        pending = st.pending,
        failed = st.failed,
        why = st.why,
        slotErr = st.slotErr,
        lastReason = st.lastReason,
        visible = st.visible,
        unlocked = st.unlocked,
        mode = MissingMode(),
        show = ShowMode(),
        targetMode = TargetMode(),
        inCombat = S.inCombat == true,
        inEncounter = st.inEncounter,
        highlightHot = st.highlightHot,
        slotCount = #st.activeSlots,
        activeContainer = st.activeContainer,
        builtSlots = st.builtSlots,
        builtGroups = st.builtGroups,
        durationTier = st.durTier,
        layoutFallback = st.layoutFallback,
        tgtEvRegistered = st.tgtEvRegistered,
        root = ui.frame,
        slotWrap = ui.slotWrap,
        slotBox = ui.slotBox,
        flowWrap = ui.flowWrap,
        flowBox = ui.flowBox,
        tgtEv = ui.tgtEv,
        cells = ui.cells,
        slotRecs = ui.slotRecs,
        flowRecs = ui.flowRecs,
        bgBand = ui.bgBand,
    }
end

function RD.Reset()
    st.pending = false
    st.failed = false
    st.why = "none"
    st.slotErr = nil
    st.lastReason = "off"
    st.visible = false
    st.unlocked = false
    st.inEncounter = false
    st.highlightHot = false
    st.lastTargetDead = nil
    st.combatTok = st.combatTok + 1
    st.activeSlots = {}
    st.activeContainer = nil
    st.lastEnabled, st.targetDirty, st.filtered = false, nil, nil
    st.appliedSig = nil
    st.builtSlots = 0
    st.builtGroups = 0
    st.durTier = "none"
    st.layoutFallback = false
    st.tgtEvRegistered = false
    st.wholeFmt = nil
    st.curveCache = {}

    ui.frame = nil
    ui.slotWrap = nil
    ui.slotBox = nil
    ui.flowWrap = nil
    ui.flowBox = nil
    ui.bgSpan = nil
    ui.bgBand = nil
    ui.tgtEv = nil
    ui.unlockSample = nil
    ui.cells = {}
    ui.slotRecs = {}
    ui.flowRecs = {}
    anchor.frame = nil
    anchor.mover = nil
end
