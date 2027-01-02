-- Consumables.lua: optional drag-and-drop consumable bar for all 9 classes in WoW Forever (16001).
--
-- Features:
--   * Slots kept per character and spec (HIVECombatDB.consumableSlots[charKey].bySpec[specKey]),
--     switched on spec/talent changes (arrays from v0.84.0 are migrated without loss).
--     Clickable in and out of combat via SecureActionButtonTemplate (useOnKeyDown = false so clicks
--     fire regardless of ActionButtonUseKeyDown; type="item", or macro /use item + /use 16|17
--     for weapon enchants).
--   * Two styles:
--       - "bar" (default): bindings on the icons; a fixed timer line below rows with buffs or oils.
--       - "compact": time on the icons; bindings below.
--   * Layouts: single row ("row"), two or three rows ("grid2", "grid3"), or vertical column ("col"); unlockable and
--     movable via /hc unlock (anchor "consumables", above player frame).
--   * An empty slot keeps its count and any running timer without a buy warning, pill or sound.
--   * Instance rules: global scope (Raid only / Raid & 5-man / 5-man only / Off) plus per-slot mode
--     ("req" required buff vs "track" count/timer/CD only), per-slot scope override and weapon hand
--     selector (MH / OH / MH+OH).
--   * Combat: no secret values are read; weapon enchants, bag counts and item cooldowns are plain in
--     combat; player buff timers and in-combat missing alerts use Blizzard's AuraContainers
--     (CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate) built out of combat.
--   * Out-of-combat self-learning (HIVECombatDB.consumableLearned) records only the player's own new
--     buffs (HELPFUL|PLAYER / sourceUnit == player) or weapon enchants on first use out of combat.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L
local Data = ns.ConsumablesData

local CS = {}
ns.Consumables = CS

local C = {
    MAX_SLOTS = 24,
    GAP = 4,
    PAD = 4,
    UNDER_H = 16,
    CHIP_H = 16,
    DEFAULT_SIZE = 36,
    MIN_SIZE = 28,
    MAX_SIZE = 44,
    TICK_OOC = 0.5,
    TICK_COMBAT = 0.5,
    RETRY_FAST = 10,
    RETRY_SLOW = 5,
    RETRY_FAST_DELAY = 1.0,
    RETRY_SLOW_DELAY = 5.0,
    DEFAULT_X = -280,
    DEFAULT_Y = -36,
    AUTO_FLOOR = -58,
    CENTER_CLEARANCE = 164,
    PILL_H = ns.UI.NOTICE.H,
    PILL_GAP = 4,
    MAX_COMBAT_PILLS = 4,
    MAX_HINTS = 2,          -- named out of combat, the last one counts the rest
    ICON_FALLBACK = "Interface\\Icons\\INV_Potion_41",
    LEARN_WINDOW = 3.5,
    LEARN_FOOD_WINDOW = 15.0,
}
CS.CONST = C

S.Text({
    CONS_PAGE = { "Consumables", "Verbrauchsgüter" },
    CONS_PAGE_SUB = { "Your flasks, food and oils in one bar", "Fläschchen, Essen und Öle in einer Leiste" },
    CONS_ANCHOR = { "Consumables", "Verbrauchsgüter" },
    CONS_ENABLE = { "Consumables Bar", "Verbrauchsgüter-Leiste" },
    CONS_ENABLE_TIP = {
        "Drag items from your bags onto the bar, a click uses them. Hold Shift for details, Shift-drag to sort.",
        "Zieh Items aus deinen Taschen auf die Leiste, ein Klick benutzt sie. Shift zeigt Details, Shift+Ziehen sortiert.",
    },
    CONS_CHECKS = { "Warnings", "Warnungen" },
    CONS_SCOPE = { "Warn in", "Warnen in" },
    CONS_MORE_FMT = { "+%d more", "+%d weitere" },
    CONS_SCOPE_TIP = {
        "You can change it for each item in its details.",
        "In den Details lässt es sich für jedes Item einzeln ändern.",
    },
    CONS_SCOPE_RAID = { "Raid", "Raid" },
    CONS_SCOPE_BOTH = { "Raid + 5", "Raid + 5er" },
    CONS_SCOPE_PARTY = { "5-man", "5er" },
    CONS_SCOPE_OFF = { "Off", "Aus" },
    CONS_SCOPE_DEF = { "Default", "Standard" },
    CONS_SHOW = { "Show Bar", "Leiste zeigen" },
    CONS_SHOW_TIP = {
        "It always shows while you unlock it or drag an item.",
        "Beim Entsperren und wenn du ein Item ziehst, ist sie immer da.",
    },
    CONS_SHOW_ALWAYS = { "Always", "Immer" },
    CONS_SHOW_INST = { "Raid + 5", "Raid + 5er" },
    CONS_SHOW_RAID = { "Raid", "Raid" },
    CONS_PILLS = { "Missing Buffs", "Fehlende Buffs" },
    CONS_PILLS_TIP = {
        "Missing or expiring required buffs, like NO FOOD. In combat only what you have and can still use, up to 4.",
        "Pflichtbuffs, die fehlen oder bald auslaufen, etwa NO FOOD. Im Kampf nur, was du dabeihast und noch nehmen kannst, höchstens 4.",
    },
    CONS_WARN_MIN = { "Warn below", "Warnen unter" },
    CONS_WARN_MIN_TIP = { "", "" },
    CONS_SEC_LOOK = { "Look", "Aussehen" },
    CONS_STYLE = { "Buff Timer", "Buff-Timer" },
    CONS_STYLE_TIP = {
        "With the timer below, your key moves to the top left of the icon. Rows without timers stay short.",
        "Steht die Zeit unten, siehst du die Taste oben links im Symbol. Reihen ohne Timer brauchen keine zusätzliche Zeile.",
    },
    CONS_STYLE_COMPACT = { "On the Icon", "Im Symbol" },
    CONS_STYLE_BAR = { "Below", "Darunter" },
    CONS_LAYOUT = { "Rows", "Reihen" },
    CONS_LAYOUT_TIP = {
        "Shift-drag moves an item to another row, right on the bar.",
        "Shift+Ziehen schiebt ein Item in eine andere Reihe, direkt auf der Leiste.",
    },
    CONS_LAYOUT_ROW = { "1 Row", "1 Reihe" },
    CONS_LAYOUT_GRID2 = { "2 Rows", "2 Reihen" },
    CONS_LAYOUT_GRID3 = { "3 Rows", "3 Reihen" },
    CONS_LAYOUT_COL = { "Vertical", "Vertikal" },
    CONS_ROW_ALIGN = { "Alignment", "Ausrichtung" },
    CONS_ROW_ALIGN_TIP = { "", "" },
    CONS_ALIGN_LEFT = { "Left", "Links" },
    CONS_ALIGN_CENTER = { "Center", "Zentriert" },
    CONS_ALIGN_RIGHT = { "Right", "Rechts" },
    CONS_BG = { "Background", "Hintergrund" },
    CONS_BG_TIP = { "", "" },
    CONS_SLOT_SIZE = { "Icon Size", "Symbolgröße" },
    CONS_SLOT_SIZE_TIP = { "", "" },
    CONS_SCALE = { "Consumables", "Verbrauchsgüter" },
    CONS_SCALE_TIP = {
        "If the bar gets too wide, it shrinks until everything fits.",
        "Wird die Leiste zu breit, schrumpft sie, bis alles passt.",
    },
    CONS_SCALE_FIT_TAG = { "(now %d%%)", "(jetzt %d%%)" },
    CONS_SCALE_FIT_NOTE = {
        "Set to %d%%, now at %d%% so everything fits.",
        "Auf %d%% gestellt, gerade %d%%, damit alles passt.",
    },
    CONS_ACTIONS = { "Position & Keys", "Position & Tasten" },
    CONS_KB_BTN = { "Quick Bind", "Tasten belegen" },
    CONS_KB_STOP = { "Done", "Fertig" },
    CONS_KB_TIP = {
        "Hover an item and press a key, Mouse 3–5 or the wheel. Right-click clears, ESC exits.",
        "Fahr über ein Item und drück eine Taste, Maus 3–5 oder das Mausrad. Rechtsklick löscht, ESC beendet.",
    },
    CONS_KB_TITLE = { "QUICK BIND", "TASTEN BELEGEN" },
    CONS_KB_HINT = {
        "Hover & press a key · Right-click clears · ESC exits",
        "Maus drauf & Taste drücken · Rechtsklick löscht · ESC beendet",
    },
    CONS_KB_BOUND_FMT = { "%s: %s", "%s: %s" },
    CONS_KB_OVERRIDE_FMT = { "%s: %s (replaces another binding)", "%s: %s (ersetzt eine andere Belegung)" },
    CONS_KB_INVALID = { "This key can't be bound", "Diese Taste geht nicht" },
    CONS_KB_CLEARED_FMT = { "%s: cleared", "%s: gelöscht" },
    CONS_KB_ON = {
        "Quick Bind is on. Hover an item on the bar and press a key. Right-click clears, ESC exits.",
        "Tasten belegen ist an. Fahr über ein Item der Leiste und drück eine Taste. Rechtsklick löscht, ESC "
            .. "beendet.",
    },
    CONS_KB_OFF = { "Quick Bind is off.", "Tasten belegen ist aus." },
    CONS_KB_COMBAT = {
        "Quick Bind doesn't work in combat. Try again after the fight.",
        "Tasten belegen geht nicht im Kampf. Probier es danach noch mal.",
    },
    CONS_KB_DISABLED = {
        "Turn on the bar first under /hc > Consumables.",
        "Schalte erst die Leiste unter /hc > Verbrauchsgüter ein.",
    },
    CONS_KB_EMPTY = { "Put an item on the bar first.", "Zieh erst ein Item auf die Leiste." },
    CONS_SEC_SLOTS = { "Your Items", "Deine Items" },
    CONS_DROP_PROMPT = { "Drop item or enter Item ID…", "Item reinziehen oder Item-ID…" },
    CONS_DROP_FULL = { "%d / %d full, remove one first", "%d / %d voll, erst eins entfernen" },
    CONS_DROP_DUP = { "Already on the bar", "Liegt schon auf der Leiste" },
    CONS_ADD_BTN = { "+ Add", "+ Hinzu" },
    CONS_SPEC_COUNT_FMT = { "%d / %d", "%d / %d" },
    CONS_SPEC_INACTIVE_FMT = { "Not active · %d / %d", "Nicht aktiv · %d / %d" },
    CONS_SPEC_TAB_ACTIVE = {
        "Your current spec. The bar switches with it.",
        "Dein aktueller Spec. Die Leiste wechselt mit.",
    },
    CONS_ADD_TIP = { "", "" },
    CONS_CLEAR_BTN = { "Clear Spec", "Spec leeren" },
    CONS_CLEAR_TIP = { "", "" },
    CONS_CONFIRM_CLEAR = { "Clear All", "Alles leeren" },
    CONS_CONFIRM_COPY = { "Replace All", "Alle ersetzen" },
    CONS_CLEAR_TARGET = { "Remove every item from %s?", "Alle Items aus %s entfernen?" },
    CONS_COPY_TARGET = { "Replace every item in %s?", "Alle Items in %s ersetzen?" },
    CONS_CANCEL = { "Cancel", "Abbrechen" },
    CONS_ROW_FMT = { "Row %d", "Reihe %d" },
    CONS_EDIT_TIP = { "Click for details and keybind.", "Klick für Details und Taste." },
    CONS_FOLD_TIP = { "Click to close.", "Klick zum Schließen." },
    CONS_HELD = { "The bar stays until the fight is over.", "Die Leiste bleibt, bis der Kampf vorbei ist." },
    CONS_MOVE_UP = { "Move Up", "Nach oben" },
    CONS_MOVE_DOWN = { "Move Down", "Nach unten" },
    CONS_DELETE_TIP = { "Remove Item", "Item entfernen" },
    CONS_MODE_REQ = { "Required", "Pflichtbuff" },
    CONS_MODE_TRACK = { "Track Only", "Nur anzeigen" },
    CONS_MODE_TIP = {
        "Required items warn you when their buff is missing.",
        "Bei einem Pflichtbuff wirst du gewarnt, wenn er fehlt.",
    },
    CONS_NO_REQ_TIP = { "HIVE can't check a buff for this item.", "Für dieses Item kann HIVE keinen Buff prüfen." },
    CONS_SLOT_SCOPE_TIP = {
        "Where this item warns you. Default follows the setting for the whole bar.",
        "Wo dich dieses Item warnt. Standard nimmt die Einstellung der ganzen Leiste.",
    },
    CONS_HAND_TIP = { "MH+OH fills missing buffs first. Select MH or OH to switch poisons.", "MH+OH ergänzt zuerst fehlende Buffs. Zum Giftwechsel MH oder OH wählen." },
    CONS_EMPTY_LIST = {
        "Nothing here yet. Drag items in or copy another spec.",
        "Noch nichts da. Zieh Items rein oder kopiere einen anderen Spec.",
    },
    CONS_SPEC_GENERAL = { "General", "Allgemein" },
    CONS_SPEC_TAB_TIP = { "", "" },
    CONS_COPY_BTN = { "Copy from…", "Kopieren von…" },
    CONS_COPY_TIP = {
        "Takes the items of another spec on this character.",
        "Übernimmt die Items eines anderen Specs von diesem Charakter.",
    },
    CONS_COPY_EMPTY_TIP = { "Your other specs have no items yet.", "Deine anderen Specs haben noch keine Items." },
    CONS_COPY_ITEM_FMT = { "%s (%d)", "%s (%d)" },
    CONS_SND = { "Required Buff Gone", "Pflichtbuff weg" },
    CONS_SND_TIP = { "", "" },
    CONS_ROW_TIP = { "", "" },
    CONS_KEY_TIP = {
        "Click and press a key. Right-click clears, ESC cancels.",
        "Klick und drück eine Taste. Rechtsklick löscht, ESC bricht ab.",
    },
    CONS_KEY_NONE = { "Key", "Taste" },
    CONS_KEY_WAIT = { "...", "..." },
    CONS_TIP_DROP = { "Drop an item from your bags here", "Item aus der Tasche hier ablegen" },
    CONS_TIP_ZERO = { "None in your bags", "Keins in den Taschen" },
    CONS_TIP_HANDS = { "Click for the main hand, right-click for the off hand", "Klick für die Haupthand, Rechtsklick für die Nebenhand" },
    CONS_TIP_HANDS_OH = { "Click for the off hand, right-click for the main hand", "Klick für die Nebenhand, Rechtsklick für die Haupthand" },
    CONS_TIP_HANDS_BOTH = { "One click per weapon. Refreshes when the timer turns yellow.", "Ein Klick pro Waffe. Bei gelber Restzeit kannst du nachlegen." },
    CONS_TIP_HANDS_COMBAT = { "In combat, select the weapon yourself.", "Im Kampf wählst du die Waffe selbst." },
    CONS_TIP_EDIT = { "Alt+Right-click binds a key, Shift+Right-click removes the item", "Alt+Rechtsklick belegt eine Taste, Shift+Rechtsklick entfernt das Item" },
    CONS_TIP_KEY_FMT = { "Key: %s", "Taste: %s" },
    CONS_TIP_KEY_NONE = { "Press a key, mouse button or turn the wheel", "Drück eine Taste, Maustaste oder dreh am Rad" },
    CONS_TIP_KEY_CLEAR = { "Right-click clears, ESC exits", "Rechtsklick löscht, ESC beendet" },
    CONS_MIN_FMT = { "%d min", "%d Min." },
    CONS_TIP_ADD_TITLE = { "Add Item", "Item hinzufügen" },
})

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    ZONE_CHANGED_NEW_AREA = true,
    BAG_UPDATE_DELAYED = true,
    BAG_UPDATE_COOLDOWN = true,
    UNIT_AURA = true,
    UNIT_INVENTORY_CHANGED = true,
    PLAYER_EQUIPMENT_CHANGED = true,
    UNIT_SPELLCAST_SUCCEEDED = true,
    CURSOR_CHANGED = true,
    GET_ITEM_INFO_RECEIVED = true,
    PLAYER_MOUNT_DISPLAY_CHANGED = true,
    PLAYER_ALIVE = true,
    PLAYER_UNGHOST = true,
    PLAYER_DEAD = true,
}

local needItemInfo = {}

local m = S.Module({
    key = "consumables",
    classes = nil,
    hints = true,
    defaults = {
        consumables = false,
        consumableStyle = "bar",
        consumableLayout = "row",
        consumablesWrap = "", -- orientation already wrapped when this position was saved
        consumableRowAlign = "left",
        consumableBg = true,
        consumableSlotSize = C.DEFAULT_SIZE,
        consumableScale = 1,
        consumableScope = "raid",
        consumableShow = "always",
        consumableWarnPills = true,
        consumableWarnMin = 5,
        sndConsumable = "none",
    },
    events = EVENTS,
    WantsEvent = function(_, event)
        if event == "BAG_UPDATE_DELAYED" and CS.listOpen then return true end
        local on = ns.db ~= nil and ns.db.consumables == true and not ns.WarningsOnly()
        if event == "GET_ITEM_INFO_RECEIVED" then
            return (on or CS.listOpen == true) and next(needItemInfo) ~= nil
        end
        return on
    end,
})
CS.module = m
S.Want(EVENTS)
S.WatchKnown("lacerate", "primalBite", "shiftingPower")

S.SoundRow({
    key = "sndConsumable",
    label = L.CONS_SND,
    tip = L.CONS_SND_TIP,
    section = "MOD_FOOD",
    group = "all",
})

local function Db() return ns.db or ns.DEFAULTS end
---@secret-guard v accessible
local function Num(v) return Plain(v) and type(v) == "number" end
---@secret-guard v accessible
local function Bool(v) return Plain(v) and type(v) == "boolean" end
---@secret-guard v accessible
local function Str(v) return Plain(v) and type(v) == "string" end
local TF = S.TF

local function Wanted()
    return Db().consumables == true and not ns.WarningsOnly()
end
local function Enabled()
    return Wanted() or CS.HeldInCombat()
end
local function BarStyle() return Db().consumableStyle == "bar" and "bar" or "compact" end
local function BarLayout()
    local v = Db().consumableLayout
    if v == "grid2" or v == "grid3" or v == "col" then return v end
    return "row"
end
local function RowAlign()
    local v = Db().consumableRowAlign
    if v == "center" or v == "right" then return v end
    return "left"
end
local function BarBg()
    return Db().consumableBg ~= false
end
local function MaxRowsForLayout(layout)
    layout = layout or BarLayout()
    if layout == "grid3" then return 3 end
    if layout == "grid2" then return 2 end
    return 1
end
local function SlotSize()
    local v = tonumber(Db().consumableSlotSize) or C.DEFAULT_SIZE
    v = math.floor(v / 4 + 0.5) * 4
    if v < C.MIN_SIZE then v = C.MIN_SIZE elseif v > C.MAX_SIZE then v = C.MAX_SIZE end
    return v
end
local function WarnSecs()
    local v = math.floor((tonumber(Db().consumableWarnMin) or 5) + 0.5)
    if v < 1 then v = 1 elseif v > 15 then v = 15 end
    return v * 60
end
CS.WarnSecs = WarnSecs
local function GlobalScope()
    local v = Db().consumableScope
    if v == "raid" or v == "both" or v == "party" or v == "off" then return v end
    return "raid"
end
local function ShowRule()
    local v = Db().consumableShow
    if v == "always" or v == "instances" or v == "raid" then return v end
    return "always"
end
local function Scale()
    return S.AnchorScale(CS.anchor)
end

-- ---------------------------------------------------------------------------------------------
-- Per-character, per-spec slot persistence, spec detection, migration & OOC learned map
-- ---------------------------------------------------------------------------------------------
local st = {
    unlocked = false,
    wasEnabled = nil,
    wasPills = nil,
    cursorItem = false,
    instKind = "none",
    instApiRef = nil,
    wpnSlotCache = {},
    wpnApiRef = nil,
    wpnInstApiRef = nil,
    oocTickStep = C.TICK_OOC,
    pendingRebuild = false,
    pendingSpecSync = false,
    activeSpec = nil,
    specSource = nil,
    specConfident = false,
    specCharKey = nil,
    specClass = nil,
    charName = nil,
    charRealm = nil,
    charKey = nil,
    bagDirty = true,
    auraDirty = true,
    counts = {},
    aurasClosed = false,
    retryCount = 0,
    retryScheduled = false,
    dragSlotIdx = nil,
    dragTarget = nil,
    layoutInfo = nil,
    noDropBandRects = nil,
    quickBind = false,
    kbHoverIdx = nil,
    pendingKbRestore = false,
    nativeBuilt = {},
    nativeFailed = {},
    pillZeroState = {},
    lastMissIds = {},
    soundFired = {},
    learnPending = nil,
    missCount = 0,
    lowCount = 0,
    zeroCount = 0,
    driver = nil,
    onListChange = nil,
    onCombatStart = nil,
    slotsCache = nil,
    slotsCacheChar = nil,
    slotsCacheSpec = nil,
    idSetCache = {},
    idKeyCache = {},
    shortCache = {},
    missWordCache = {},
    iconSpecCache = {},
    hintKeyCache = {},
    hintSig = {},
    unknownCache = {},
    unknownSpellApi = nil,
    unknownInstantApi = nil,
    unknownSubEnum = nil,
    needItemInfo = needItemInfo,
    pendingItemInfoEvent = false,
    nativeFmt = nil,
    nativeFmtApi = nil,
}
CS.state = st

local function MigrateLegacyCharKey(key, name, realm, fromUnit)
    local db = ns.db
    local slots = db and type(db.consumableSlots) == "table" and db.consumableSlots
    if not slots or slots[key] ~= nil then return end
    if realm == "Realm" then return end
    local old = name .. "-Realm"
    if slots[old] ~= nil then
        slots[key] = slots[old]
        slots[old] = nil
        return
    end
    if realm == "Forever" then return end
    old = name .. "-Forever"
    if slots[old] ~= nil then
        slots[key] = slots[old]
        slots[old] = nil
        return
    end
    if fromUnit and type(_G.GetRealmName) == "function" then
        local okR, r = pcall(_G.GetRealmName)
        if okR and Str(r) and r ~= "" and r ~= realm then
            old = name .. "-" .. r
            if slots[old] ~= nil then
                slots[key] = slots[old]
                slots[old] = nil
            end
        end
    end
end

---@return string
local function CharKey()
    local n, r, fromUnit = "Player", nil, false
    if type(_G.UnitName) == "function" then
        local okN, name, sub = pcall(_G.UnitName, "player")
        if okN and Str(name) and name ~= "" and name ~= "Unknown" then
            n = name
            if Str(sub) and sub ~= "" then r, fromUnit = sub, true end
        end
    end
    if not r and type(_G.GetRealmName) == "function" then
        local okR, realm = pcall(_G.GetRealmName)
        if okR and Str(realm) and realm ~= "" then r = realm end
    end
    r = r or "Forever"
    local key
    if st.charName == n and st.charRealm == r and st.charKey then
        key = st.charKey
    else
        key = n .. "-" .. r
        st.charName, st.charRealm, st.charKey = n, r, key
    end
    MigrateLegacyCharKey(key, n, r, fromUnit)
    return key
end
CS.CharKey = CharKey

local EMPTY = {}
local keepHintsBuf = {}
local auraMapBuf = {}
local auraPool = {}
local matchBuf = {}
local VALID_SCOPE = { default = true, raid = true, both = true, party = true, off = true }

local RebuildBar, UpdateAll, NotifyList, ClearOldHints, PlaceWarnHost
local ux = {}

local function InvalidateCaches()
    st.slotsCache = nil
    st.slotsCacheChar = nil
    st.slotsCacheSpec = nil
    for k in pairs(st.idSetCache) do st.idSetCache[k] = nil end
    for k in pairs(st.idKeyCache) do st.idKeyCache[k] = nil end
    for k in pairs(st.shortCache) do st.shortCache[k] = nil end
    for k in pairs(st.missWordCache) do st.missWordCache[k] = nil end
    for k in pairs(st.unknownCache) do st.unknownCache[k] = nil end
    st.wpnSlotCache[16], st.wpnSlotCache[17] = nil, nil
end
CS.InvalidateCaches = InvalidateCaches

local function LearnedMap(create)
    local db = ns.db
    if not db then return nil end
    if type(db.consumableLearned) ~= "table" then
        if not create then return nil end
        db.consumableLearned = {}
    end
    return db.consumableLearned
end

local function PlayerClass()
    return S.class or ns.PlayerClass()
end

local function SpecValidForClass(specKey, cls)
    if specKey == "default" then return true end
    if not Str(specKey) then return false end
    local meta = Data and Data.SpecMeta and Data.SpecMeta(specKey)
    if not meta then return false end
    return (not cls) or meta.class == cls
end

local function IsLegacyCharRecord(rec)
    return type(rec) == "table" and type(rec.bySpec) ~= "table"
end

local function SavedLastSpec(ck, cls)
    local db = ns.db
    local rec = db and type(db.consumableSlots) == "table" and db.consumableSlots[ck]
    if type(rec) == "table" and type(rec.bySpec) == "table" and SpecValidForClass(rec.lastSpec, cls) then
        return rec.lastSpec
    end
    return nil
end

-- Stage 1: unambiguous primary / capstone spec talents (cross-tree 11-pt talents like elementalFocus,
-- omenOfClarity, defiance, flurry and nightfall are deferred to Stage 3 after C_Traits tree points).
local function DetectByPrimaryTalents(cls)
    if cls == "PALADIN" then
        if S.Has("holyShield") then return "prot" end
        if S.Has("lightsVigil") then return "healPaladin" end
        if S.Has("championOfTheLight") or S.Has("vengeance") or S.Has("sacredArbiter") then return "ret" end
        if S.Has("holyShock") or S.Has("infusionOfLight") then return "healPaladin" end
        if S.Has("unsealedWrath") or ns.wrathKnown == true then return "ret" end
    elseif cls == "SHAMAN" then
        local deepDps = S.Has("lightningMastery") or S.Has("maelstromWeapon") or S.Has("stormstrike")
        if S.Has("riptide") or (S.Has("manaTideTotem") and not deepDps) then return "healShaman" end
        if S.Has("lightningMastery") then return "elemental" end
        if S.Has("maelstromWeapon") or S.Has("stormstrike") then return "enh" end
    elseif cls == "WARRIOR" then
        if S.Has("shieldSlam") then return "warriorTank" end
        if S.Has("mortalStrike") or S.Has("bloodthrill") or (S.Has("spearingStrike") and not S.Has("bloodthirst")) then return "arms" end
        if S.Has("bloodthirst") or S.Has("recklessSwings") then return "fury" end
    elseif cls == "DRUID" then
        if S.Has("wildGrowth") or S.Has("swiftmend") then return "healDruid" end
        if S.Has("eclipse") or S.Has("moonkinForm") then return "balance" end
        -- Bear vs Cat: Lacerate / Primal Bite identify Bear (including Bear+Shifting Power hybrids);
        -- Shifting Power without Bear capstones identifies Cat. When C_Traits is briefly unread
        -- (staged talent edits or delayed Dual-Spec hydration), fall back to the spellbook (S.Knows)
        -- because all three are talent-granted spells in Forever 1.60.1.
        local hasLac, hasPB, hasSP = S.Talent("lacerate"), S.Talent("primalBite"), S.Talent("shiftingPower")
        if hasLac == true or hasPB == true
            or (hasLac == nil and S.Knows("lacerate") == true)
            or (hasPB == nil and S.Knows("primalBite") == true) then
            return "bear"
        end
        if hasSP == true or (hasSP == nil and S.Knows("shiftingPower") == true) then
            return "feral"
        end
    elseif cls == "ROGUE" then
        -- Follows Rogue.lua:AutoSpec priority so Combat Venom resolves to Combat instead of Assassination.
        if S.Has("deathMark") then return "rogueSub" end
        if S.Has("mutilate") then return "rogueAssa" end
        if S.Has("adrenalineRush") or S.Has("bladeFlurry") then return "rogueCombat" end
        if S.Has("hemorrhage") or S.Has("ghostlyStrike") then return "rogueSub" end
        if S.Has("venom") then return "rogueAssa" end
        if S.Has("flashOfSteel") or S.Has("hackAndSlash") or S.Has("riposte") then return "rogueCombat" end
        if S.Has("bloodSplatter") then return "rogueAssa" end
    elseif cls == "HUNTER" then
        -- Survival (Strider Kick / Expose Prey) before Summon Hawk so 16/0/35 or 20/0/31 SV melee builds stay Survival.
        if S.Has("striderKick") or S.Has("exposePrey") then return "hunter" end
        if S.Has("summonHawk") then return "hunterBM" end
        if S.Has("sniperShot") then return "hunterMM" end
    elseif cls == "MAGE" then
        -- Arcane Fire uses the Arcane tile. Missile Barrage alone also
        -- appears in Deep Fire and does not take priority over Heating Up.
        if S.Has("arcanePower") then return "mageArcane" end
        if S.Has("heatingUp") then return "mageFire" end
        if S.Has("fingersOfFrost") or S.Has("iceBarrier") then return "mageFrost" end
        if S.Has("missileBarrage") then return "mageArcane" end
    elseif cls == "WARLOCK" then
        if S.Has("conflagrate") or S.Has("baneOfHavoc") then return "wlDestro" end
        if S.Has("demonicBrand") or S.Has("demonicPact") then return "wlDemo" end
        if S.Has("wrack") then return "wlAff" end
    elseif cls == "PRIEST" then
        if S.Has("shadowform") or S.Has("improvedMindFlay") then return "priestShadow" end
        if S.Has("prayerOfMending") or S.Has("penance") or S.Has("powerInfusion") then return "healPriest" end
    end
    return nil
end

-- Stage 3 fallback: cross-tree / lower-tier talents used only if C_Traits cannot resolve a clear tree majority.
local function DetectBySecondaryTalents(cls)
    if cls == "SHAMAN" then
        if S.Has("elementalFocus") then return "elemental" end
    elseif cls == "WARRIOR" then
        if S.Has("defiance") then return "warriorTank" end
        if S.Has("flurry") or S.Has("goreDrinker") then return "fury" end
    elseif cls == "DRUID" then
        if S.Has("omenOfClarity") then return "feral" end
    elseif cls == "WARLOCK" then
        if S.Has("nightfall") then return "wlAff" end
    end
    return nil
end

local function ReadPlainTable(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if ok and Plain(v) and type(v) == "table" then return v end
    return nil
end

-- Forever 1.60.1 Druid Feral Combat (Tree 1089) node classification when C_Traits tree points resolve to Feral.
-- Keeps Bear and Cat separate even when primary C_Traits talent checks were unread or on pre-capstone builds.
local FERAL_NODE_ROLE = {
    [1328617] = "bear",    -- Lacerate
    [407995]  = "bear",    -- Primal Bite
    [1322605] = "cat",     -- Shifting Power
    [16958]   = "cat",     -- Blood Frenzy
    [16929]   = "bearDef", -- Thick Hide
    [16947]   = "bearDef", -- Feral Instinct
    [417051]  = "bearDef", -- Natural Reaction
}

local function ClassifyFeralTree(traits, configID, treeID)
    if type(traits.GetTreeNodes) ~= "function" or type(traits.GetNodeInfo) ~= "function"
        or type(traits.GetEntryInfo) ~= "function" or type(traits.GetDefinitionInfo) ~= "function" then
        return "feral"
    end
    local nodes = ReadPlainTable(traits.GetTreeNodes, treeID)
    if not nodes then return "feral" end
    local hasCat, hasBearDef = false, false
    for i = 1, #nodes do
        local nid = nodes[i]
        if Num(nid) then
            local node = ReadPlainTable(traits.GetNodeInfo, configID, nid)
            local active = node and Num(node.activeRank) and node.activeRank or 0
            local bought = node and Num(node.ranksPurchased) and node.ranksPurchased or 0
            local rank = active > 0 and active or bought
            if rank > 0 then
                local ae = Plain(node.activeEntry) and type(node.activeEntry) == "table" and node.activeEntry or nil
                local eid = (ae and Num(ae.entryID) and ae.entryID)
                    or (Plain(node.entryIDs) and type(node.entryIDs) == "table" and Num(node.entryIDs[1]) and node.entryIDs[1])
                    or nil
                local entry = eid and ReadPlainTable(traits.GetEntryInfo, configID, eid)
                local did = entry and Num(entry.definitionID) and entry.definitionID or nil
                local def = did and ReadPlainTable(traits.GetDefinitionInfo, did)
                local sid = def and Num(def.spellID) and def.spellID or nil
                local role = sid and FERAL_NODE_ROLE[sid] or nil
                if role == "bear" then return "bear" end
                if role == "cat" then hasCat = true
                elseif role == "bearDef" then hasBearDef = true end
            end
        end
    end
    if hasCat then return "feral" end
    if hasBearDef then return "bear" end
    return "feral"
end

-- Secondary OOC detection via Forever's C_Traits tree points (covers leveling / pre-60 / hybrid specs).
local function DetectByTraits(cls)
    if S.Locked() then return nil, false, nil end
    local specTree = Data and Data.TREE_LINES and Data.TREE_LINES[cls]
    local traits = _G.C_Traits
    if not (specTree and traits and type(traits.GetConfigInfo) == "function") then return nil, false, nil end

    local configID
    if type(ns.ActiveTalentConfigID) == "function" then
        configID = ns.ActiveTalentConfigID()
    else
        local cs = _G.C_SpecializationInfo
        if cs and type(cs.GetActiveSpecGroup) == "function" and type(cs.GetCombatConfigIDForSpecGroup) == "function" then
            local okG, active = pcall(cs.GetActiveSpecGroup)
            if okG and Num(active) and active >= 1 then
                local okS, v = pcall(cs.GetCombatConfigIDForSpecGroup, active)
                if okS and Num(v) and v > 0 then configID = v end
            end
        end
        if not configID then
            local ct = _G.C_ClassTalents
            if ct and type(ct.GetActiveConfigID) == "function" then
                local ok, v = pcall(ct.GetActiveConfigID)
                if ok and Num(v) and v > 0 then configID = v end
            end
        end
    end
    if not configID then return nil, false, nil end

    local cfg = ReadPlainTable(traits.GetConfigInfo, configID)
    local treeID = cfg and Plain(cfg.treeIDs) and type(cfg.treeIDs) == "table" and Num(cfg.treeIDs[1]) and cfg.treeIDs[1] or nil
    if not treeID then return nil, false, nil end

    local groups = ReadPlainTable(traits.GetGroupDisplayInfoByTreeID, treeID)
    if not (groups and #groups > 0) then return nil, false, nil end
    local sorted = {}
    for i = 1, #groups do
        local g = groups[i]
        if Plain(g) and type(g) == "table" then sorted[#sorted + 1] = { g = g, idx = i } end
    end
    if #sorted == 0 then return nil, false, nil end
    table.sort(sorted, function(a, b)
        local oa = Num(a.g.orderIndex) and a.g.orderIndex or a.idx
        local ob = Num(b.g.orderIndex) and b.g.orderIndex or b.idx
        if oa ~= ob then return oa < ob end
        return a.idx < b.idx
    end)

    local byGroupId, groupIds = {}, {}
    for i = 1, #sorted do
        local g = sorted[i].g
        local gid = Num(g.groupID) and g.groupID or nil
        local line = Num(g.skillLineID) and g.skillLineID or nil
        local specKey = line ~= nil and specTree.byLine[line] or specTree.order[i]
        if gid and specKey then
            byGroupId[gid] = specKey
            groupIds[#groupIds + 1] = gid
        end
    end
    if #groupIds == 0 then return nil, false, nil end

    local pts, total = {}, 0
    local infos = ReadPlainTable(traits.GetGroupCurrencyInfo, configID, groupIds)
    if infos then
        for i = 1, #infos do
            local info = infos[i]
            local gid = Plain(info) and type(info) == "table" and Num(info.traitNodeGroupID) and info.traitNodeGroupID or nil
            local sk = gid and byGroupId[gid]
            local cur = sk and Plain(info.currencyInfos) and type(info.currencyInfos) == "table" and info.currencyInfos[1]
            local spent = Plain(cur) and type(cur) == "table" and Num(cur.spent) and cur.spent or 0
            if sk and spent > 0 then
                pts[sk] = (pts[sk] or 0) + spent
                total = total + spent
            end
        end
    end
    if total == 0 and type(traits.GetTreeNodes) == "function" and type(traits.GetNodeInfo) == "function" then
        local nodes = ReadPlainTable(traits.GetTreeNodes, treeID)
        if nodes then
            for i = 1, #nodes do
                local nid = nodes[i]
                if Num(nid) then
                    local node = ReadPlainTable(traits.GetNodeInfo, configID, nid)
                    local active = node and Num(node.activeRank) and node.activeRank or 0
                    local bought = node and Num(node.ranksPurchased) and node.ranksPurchased or 0
                    local rank = active > 0 and active or bought
                    if rank > 0 and Plain(node.groupIDs) and type(node.groupIDs) == "table" then
                        for j = 1, #node.groupIDs do
                            local gid = node.groupIDs[j]
                            local sk = Num(gid) and byGroupId[gid]
                            if sk then
                                pts[sk] = (pts[sk] or 0) + rank
                                total = total + rank
                                break
                            end
                        end
                    end
                end
            end
        end
    end
    if total == 0 then return "default", true, "unspent" end
    local bestSpec, bestPts, secondPts = nil, 0, 0
    for sk, p in pairs(pts) do
        if p > bestPts then
            secondPts = bestPts
            bestPts = p
            bestSpec = sk
        elseif p > secondPts then
            secondPts = p
        end
    end
    if bestSpec and bestPts > secondPts then
        if cls == "DRUID" and bestSpec == "feral" then
            bestSpec = ClassifyFeralTree(traits, configID, treeID)
        end
        return bestSpec, true, "traits"
    end
    return "default", true, "tie"
end

local function AnyClassTalentRead(cls)
    local specs = S.SPECS and S.SPECS[cls]
    if specs then
        for i = 1, #specs do
            local list = specs[i][2]
            if list then
                for j = 1, #list do
                    local key = list[j]
                    if S.talent[key] ~= nil then return true end
                end
            end
        end
    end
    if cls == "PALADIN" and (S.talent.unsealedWrath ~= nil or ns.wrathKnown ~= nil) then
        return true
    end
    return false
end

local function DetectSpec()
    local cls = PlayerClass()
    local ck = CharKey()
    if not cls then
        local saved = SavedLastSpec(ck, nil)
        return saved or "default", false, saved and "saved" or "noClass"
    end
    local byPrimary = DetectByPrimaryTalents(cls)
    if byPrimary then return byPrimary, true, "talent" end
    local trSpec, trConf, trSrc = DetectByTraits(cls)
    if trSpec and trSpec ~= "default" then return trSpec, trConf, trSrc end
    local bySecondary = DetectBySecondaryTalents(cls)
    if bySecondary then return bySecondary, true, "talent" end
    -- Only treat "default" ("unspent"/"tie"/"none") as migration-confident once at least one class talent was read
    -- (prevents premature legacy migration if C_Traits briefly reports 0 spent points before login hydration).
    local hasTalentRead = AnyClassTalentRead(cls)
    if trSpec then return trSpec, hasTalentRead, trSrc end
    if hasTalentRead then
        return "default", true, "none"
    end
    local saved = SavedLastSpec(ck, cls)
    if saved then return saved, false, "saved" end
    return "default", false, "unread"
end
CS.DetectSpec = DetectSpec

local function CleanHand(v)
    if v == "both" then return "both" end
    if v == 17 then return 17 end
    if v == 16 then return 16 end
    return nil
end

local function CleanRow(v)
    if v == 1 or v == 2 or v == 3 then return v end
    return nil
end

local function CleanKey(v)
    if not Str(v) then return nil end
    local k = v:upper():gsub("^%s+", ""):gsub("%s+$", "")
    if k == "" or #k > 40 then return nil end
    if k == "ESCAPE" or k == "UNKNOWN" or k == "LEFTBUTTON" or k == "RIGHTBUTTON" then return nil end
    return k
end

function CS.BuildKeyCombo(rawKey)
    if rawKey == "PRINTSCREEN" then return nil end
    return CleanKey(ns.UI.KeyCombo(rawKey))
end

-- Keep a divider before the actual button even on a narrow key row.
local function CompactKey(text)
    local mods, button = text:match("^([SCA%-]+)%-(.+)$")
    if not mods then return text end
    return mods:gsub("%-", "") .. "-" .. button
end

local SHORT_ARROW = {
    LEFT = "LT", RIGHT = "RT", UP = "UP", DOWN = "DN",
    HOME = "HM", END = "EN", ESCAPE = "ES",
}

local function FormatShortKey(key)
    if not Str(key) or key == "" then return "" end
    local s = key:upper()
    s = s:gsub("SHIFT%-", "S-")
    s = s:gsub("CTRL%-", "C-")
    s = s:gsub("ALT%-", "A-")
    s = s:gsub("NUMPAD", "N")
    s = s:gsub("BUTTON(%d+)", "M%1")
    s = s:gsub("MOUSEWHEELUP", "WU")
    s = s:gsub("MOUSEWHEELDOWN", "WD")
    s = s:gsub("BACKSPACE", "BS")
    s = s:gsub("SPACE", "SP")
    s = s:gsub("DELETE", "DEL")
    s = s:gsub("INSERT", "INS")
    s = s:gsub("PAGEUP", "PU")
    s = s:gsub("PAGEDOWN", "PD")
    -- Retain the actual key, even with all three modifiers. A six-character
    -- prefix on its own used to make e.g. Button4 and Button5 look identical.
    if #s > 6 then s = CompactKey(s) end
    if #s > 7 then
        local mods, btn = s:match("^([SCA]+)%-(.+)$")
        if mods and SHORT_ARROW[btn] then s = mods .. "-" .. SHORT_ARROW[btn] end
    end
    if #s > 7 then s = s:sub(1, 3) .. "…" .. s:sub(-3) end
    return s
end
CS.FormatShortKey = FormatShortKey

local function CleanSlot(entry)
    if type(entry) ~= "table" then return nil end
    local id = tonumber(entry.id)
    if not (id and id > 0 and id == math.floor(id)) then return nil end
    local mode = entry.mode == "track" and "track" or "req"
    local scope = VALID_SCOPE[entry.scope] and entry.scope or "default"
    return {
        id = id,
        mode = mode,
        scope = scope,
        hand = CleanHand(entry.hand),
        row = CleanRow(entry.row),
        key = CleanKey(entry.key),
    }
end

local function HasExplicitRows(slots)
    for i = 1, #slots do
        if slots[i] and (slots[i].row == 1 or slots[i].row == 2 or slots[i].row == 3) then return true end
    end
    return false
end

local function EffectiveSlotRow(slots, idx, layout)
    local s = slots and slots[idx]
    if not s then return 1 end
    local maxR = MaxRowsForLayout(layout)
    if maxR <= 1 then return 1 end
    if HasExplicitRows(slots) then
        local r = s.row or 1
        return r > maxR and maxR or r
    end
    local cols = math.max(1, math.ceil(#slots / maxR))
    local r = math.floor((idx - 1) / cols) + 1
    return r > maxR and maxR or r
end
CS.EffectiveSlotRow = EffectiveSlotRow

local function CopySlots(raw)
    local cleaned = {}
    for i = 1, math.min(#raw, C.MAX_SLOTS) do
        local c = CleanSlot(raw[i])
        if c then cleaned[#cleaned + 1] = c end
    end
    return cleaned
end

local function MigrateCharRecord(ck, targetSpec)
    local db = ns.db
    if not (db and type(db.consumableSlots) == "table") then return false end
    local raw = db.consumableSlots[ck]
    if not IsLegacyCharRecord(raw) then return false end
    local cleaned = CopySlots(raw)
    if #cleaned > 0 then
        db.consumableSlots[ck] = {
            bySpec = { [targetSpec] = cleaned },
            lastSpec = targetSpec,
        }
    else
        db.consumableSlots[ck] = nil
        if next(db.consumableSlots) == nil then db.consumableSlots = nil end
    end
    return true
end

-- Each bar checks its own destination before inheriting the Fire list.
-- Only the first confirmed spec of an upgraded character is eligible.
function CS.RememberSpec(rec, key)
    rec.lastSpec = key
    if not rec.pendingArcane then return false end
    rec.pendingArcane = nil
    return key == "mageArcane" and S.Has("arcanePower") and S.Has("heatingUp")
        and type(rec.bySpec.mageFire) == "table"
end

local function SyncSpec(allowRebuild)
    local ck = CharKey()
    local cls = PlayerClass()
    if S.Locked() and st.activeSpec and st.specCharKey == ck then
        st.pendingSpecSync = true
        st.pendingRebuild = true
        return false
    end
    local prevSpec = st.activeSpec
    local prevChar = st.specCharKey
    local specKey, confident, source = DetectSpec()
    local migrated = false
    if confident and not S.Locked() then
        migrated = MigrateCharRecord(ck, specKey)
    end
    if confident and ns.db and type(ns.db.consumableSlots) == "table" then
        local rec = ns.db.consumableSlots[ck]
        if type(rec) == "table" and type(rec.bySpec) == "table" then
            if CS.RememberSpec(rec, specKey) and rec.bySpec[specKey] == nil then
                rec.bySpec[specKey] = CopySlots(rec.bySpec.mageFire)
                migrated = true
            end
        end
    end
    local changed = (prevSpec ~= nil and prevSpec ~= specKey)
        or (prevChar ~= nil and prevChar ~= ck)
        or migrated
    st.activeSpec = specKey
    st.specConfident = confident
    st.specSource = source
    st.specCharKey = ck
    st.specClass = cls
    st.pendingSpecSync = false
    if changed then
        st.learnPending = nil
        if ux.CancelDrag then ux.CancelDrag() end
        for k in pairs(st.soundFired) do st.soundFired[k] = nil end
        if ClearOldHints then ClearOldHints(EMPTY) end
        InvalidateCaches()
        st.bagDirty = true
        st.auraDirty = true
        if allowRebuild then
            if S.Locked() then
                st.pendingRebuild = true
            else
                if RebuildBar then RebuildBar() end
                if PlaceWarnHost then PlaceWarnHost() end
            end
            if UpdateAll then UpdateAll() end
            if NotifyList then NotifyList() end
        end
    end
    return changed
end
CS.SyncSpec = SyncSpec

local function ActiveSpec(ck)
    ck = ck or CharKey()
    local cls = PlayerClass()
    if not st.activeSpec or ((st.specCharKey ~= ck or st.specClass ~= cls) and not S.Locked()) then
        SyncSpec(false)
    end
    return st.activeSpec or "default"
end
CS.ActiveSpec = function() return ActiveSpec() end

local function SpecLabel(specKey)
    if not specKey or specKey == "default" then
        return L.CONS_SPEC_GENERAL or "General"
    end
    local meta = Data and Data.SpecMeta and Data.SpecMeta(specKey)
    if meta then
        return (meta.nameKey and L[meta.nameKey]) or meta.fallback or specKey
    end
    return tostring(specKey)
end
CS.SpecLabel = SpecLabel
-- A spec's short name (English, German) for its tab on the options page, where the full one does not fit beside
-- three others (ConsumablesPage.lua); every other place shows SpecLabel.
CS.TAB_SHORT = {
    bear = { "Bear", "Bär" }, feral = { "Cat", "Katze" }, balance = { "Balance", "Gleichgew." },
    healDruid = { "Resto", "Resto" }, healShaman = { "Resto", "Resto" }, hunterMM = { "Marksman", "Treffsich." },
    hunterBM = { "Beasts", "Tierherr." }, healPriest = { "Holy & Disc", "Heilig & Diszi" },
}

local function SpecIcon(specKey)
    local UI = ns.UI
    if specKey and specKey ~= "default" and UI.SPEC_ICON[specKey] then
        return "Interface\\Icons\\" .. UI.SPEC_ICON[specKey]
    end
    local cls = PlayerClass()
    if cls and UI.CLASS_ICON[cls] then
        return "Interface\\Icons\\" .. UI.CLASS_ICON[cls]
    end
    return C.ICON_FALLBACK
end
CS.SpecIcon = SpecIcon

local function ReadRawSlotList(specKey)
    local db = ns.db
    if not (db and type(db.consumableSlots) == "table") then return EMPTY end
    local ck = CharKey()
    local rec = db.consumableSlots[ck]
    if type(rec) ~= "table" then return EMPTY end
    local active = ActiveSpec()
    local target = specKey or active
    if IsLegacyCharRecord(rec) then
        return target == active and rec or EMPTY
    end
    local list = rec.bySpec[target]
    return type(list) == "table" and list or EMPTY
end

local function WriteSlotTable(specKey, create)
    local db = ns.db
    if not db then return nil end
    local ck = CharKey()
    local active = ActiveSpec()
    local target = specKey or active
    if type(db.consumableSlots) ~= "table" then
        if not create then return nil end
        db.consumableSlots = {}
    end
    local rec = db.consumableSlots[ck]
    if IsLegacyCharRecord(rec) then
        if not create then return target == active and rec or nil end
        MigrateCharRecord(ck, active)
        if type(db.consumableSlots) ~= "table" then db.consumableSlots = {} end
        rec = db.consumableSlots[ck]
    end
    if type(rec) ~= "table" then
        if not create then return nil end
        rec = { bySpec = {}, lastSpec = active }
        db.consumableSlots[ck] = rec
    elseif type(rec.bySpec) ~= "table" then
        if not create then return nil end
        rec.bySpec = {}
    end
    rec.lastSpec = active
    if type(rec.bySpec[target]) ~= "table" then
        if not create then return nil end
        rec.bySpec[target] = {}
    end
    return rec.bySpec[target]
end

local function PruneCharSpec(specKey)
    local db = ns.db
    if not (db and type(db.consumableSlots) == "table") then return end
    local ck = CharKey()
    local rec = db.consumableSlots[ck]
    if type(rec) ~= "table" then return end
    if IsLegacyCharRecord(rec) then
        if #rec == 0 then
            db.consumableSlots[ck] = nil
            if next(db.consumableSlots) == nil then db.consumableSlots = nil end
        end
        return
    end
    local target = specKey or ActiveSpec()
    local list = rec.bySpec[target]
    if type(list) == "table" and #list == 0 then
        rec.bySpec[target] = nil
    end
    if next(rec.bySpec) == nil then
        db.consumableSlots[ck] = nil
        if next(db.consumableSlots) == nil then db.consumableSlots = nil end
    end
end

local function ItemStillReferenced(itemID)
    local db = ns.db
    if not (db and type(db.consumableSlots) == "table") then return false end
    for _, rec in pairs(db.consumableSlots) do
        if type(rec) == "table" then
            if type(rec.bySpec) == "table" then
                for _, list in pairs(rec.bySpec) do
                    if type(list) == "table" then
                        for i = 1, #list do
                            if list[i] and list[i].id == itemID then return true end
                        end
                    end
                end
            else
                for i = 1, #rec do
                    if rec[i] and rec[i].id == itemID then return true end
                end
            end
        end
    end
    return false
end

local function CountCleanSlots(raw)
    if type(raw) ~= "table" then return 0 end
    local n = 0
    for i = 1, math.min(#raw, C.MAX_SLOTS) do
        if CleanSlot(raw[i]) then n = n + 1 end
    end
    return n
end

local function SavedSetCount()
    local db = ns.db
    local rec = db and type(db.consumableSlots) == "table" and db.consumableSlots[CharKey()]
    if type(rec) ~= "table" then return 0 end
    if IsLegacyCharRecord(rec) then
        return CountCleanSlots(rec) > 0 and 1 or 0
    end
    local n = 0
    for _, list in pairs(rec.bySpec) do
        if CountCleanSlots(list) > 0 then n = n + 1 end
    end
    return n
end

function CS.SpecSlotCount(specKey)
    return CountCleanSlots(ReadRawSlotList(specKey))
end

-- Ordered list of spec tabs for the current class (plus "default" whenever active or populated).
function CS.ClassSpecChoices()
    local cls = PlayerClass()
    local active = ActiveSpec()
    local out, seen = {}, {}
    local list = Data and Data.ClassSpecs and Data.ClassSpecs(cls)
    if list then
        for i = 1, #list do
            local key = list[i].key
            seen[key] = true
            out[#out + 1] = { key = key, label = SpecLabel(key), active = key == active, count = CS.SpecSlotCount(key) }
        end
    end
    local defCount = CS.SpecSlotCount("default")
    if active == "default" or defCount > 0 or #out == 0 then
        seen.default = true
        out[#out + 1] = { key = "default", label = SpecLabel("default"), active = active == "default", count = defCount }
    end
    local db = ns.db
    local rec = db and type(db.consumableSlots) == "table" and db.consumableSlots[CharKey()]
    if type(rec) == "table" and type(rec.bySpec) == "table" then
        local extras = {}
        for k, raw in pairs(rec.bySpec) do
            if not seen[k] and CountCleanSlots(raw) > 0 then extras[#extras + 1] = k end
        end
        table.sort(extras)
        for i = 1, #extras do
            local k = extras[i]
            out[#out + 1] = { key = k, label = SpecLabel(k), active = k == active, count = CS.SpecSlotCount(k) }
        end
    end
    return out
end

function CS.AvailableCopySources(targetSpec)
    local target = targetSpec or ActiveSpec()
    local choices = CS.ClassSpecChoices()
    local out = {}
    for i = 1, #choices do
        local c = choices[i]
        if c.key ~= target and c.count > 0 then
            out[#out + 1] = c
        end
    end
    return out
end

function CS.GetSlots(specKey)
    local ck = CharKey()
    local active = ActiveSpec(ck)
    local target = specKey or active
    if target == active and st.slotsCache and st.slotsCacheChar == ck and st.slotsCacheSpec == target then
        return st.slotsCache
    end
    local out = CopySlots(ReadRawSlotList(target))
    if target == active then
        st.slotsCache = out
        st.slotsCacheChar = ck
        st.slotsCacheSpec = target
    end
    return out
end

-- GetSlots returns normalized copies, never the editable SavedVariables entries.
-- Keep the exact set last applied to the secure buttons until a rebuild can
-- replace buttons, keys and HUD information together. The menu may edit ahead.
function ux.BarSlots()
    return st.barSlots or CS.GetSlots()
end

local function HasSlotId(itemID)
    local slots = CS.GetSlots()
    for i = 1, #slots do
        if slots[i].id == itemID then return true end
    end
    return false
end

local function HintKey(itemID)
    local k = st.hintKeyCache[itemID]
    if not k then
        k = "cons_" .. tostring(itemID)
        st.hintKeyCache[itemID] = k
    end
    return k
end

local function IconSpec(itemID)
    local spec = st.iconSpecCache[itemID]
    if not spec then
        spec = { item = itemID }
        st.iconSpecCache[itemID] = spec
    end
    return spec
end

local function ReadItemNameAndIcon(itemID, deferRequest)
    local name, icon
    local cItem = _G.C_Item
    if cItem and type(cItem.GetItemInfo) == "function" then
        local ok, n, _, _, _, _, _, _, _, _, tex = pcall(cItem.GetItemInfo, itemID)
        if ok then
            if Str(n) and n ~= "" then name = n end
            if (Num(tex) or Str(tex)) and tex ~= "" then icon = tex end
        end
    elseif type(_G.GetItemInfo) == "function" then
        local ok, n, _, _, _, _, _, _, _, _, tex = pcall(_G.GetItemInfo, itemID)
        if ok then
            if Str(n) and n ~= "" then name = n end
            if (Num(tex) or Str(tex)) and tex ~= "" then icon = tex end
        end
    end
    if not icon and cItem and type(cItem.GetItemIconByID) == "function" then
        local ok, tex = pcall(cItem.GetItemIconByID, itemID)
        if ok and (Num(tex) or Str(tex)) and tex ~= "" then icon = tex end
    elseif not icon and type(_G.GetItemIcon) == "function" then
        local ok, tex = pcall(_G.GetItemIcon, itemID)
        if ok and (Num(tex) or Str(tex)) and tex ~= "" then icon = tex end
    end
    if name then
        if needItemInfo[itemID] then
            needItemInfo[itemID] = nil
            if next(needItemInfo) == nil then
                if S.Locked() then
                    st.pendingItemInfoEvent = true
                elseif S.registered and S.registered.GET_ITEM_INFO_RECEIVED and S.RegisterWanted then
                    S.RegisterWanted()
                end
            end
        end
    else
        local had = next(needItemInfo) ~= nil
        needItemInfo[itemID] = true
        if not had then
            if S.Locked() then
                S._evDirty = true
                st.pendingItemInfoEvent = true
            elseif S.RegisterWanted then
                S.RegisterWanted()
            end
        end
        if not deferRequest and cItem and type(cItem.RequestLoadItemDataByID) == "function" then
            pcall(cItem.RequestLoadItemDataByID, itemID)
        end
    end
    return name, icon or C.ICON_FALLBACK
end
CS.ItemMeta = ReadItemNameAndIcon

local function ShortWord(itemID)
    local cached = st.shortCache[itemID]
    if cached then return cached end
    local name = ReadItemNameAndIcon(itemID)
    local w = Data and Data.ShortName and Data.ShortName(itemID, name) or "ITEM"
    if name or (Data and Data.Lookup and Data.Lookup(itemID)) then
        st.shortCache[itemID] = w
    end
    return w
end

local function MissWord(itemID)
    local cached = st.missWordCache[itemID]
    if cached then return cached end
    local w = "NO " .. ShortWord(itemID)
    if st.shortCache[itemID] then st.missWordCache[itemID] = w end
    return w
end

local function ReadItemSpell(itemID)
    local cItem = _G.C_Item
    if cItem and type(cItem.GetItemSpell) == "function" then
        local ok, sName, sID = pcall(cItem.GetItemSpell, itemID)
        if ok and not Plain(sID) then return nil, nil, true end
        if ok and Num(sID) and sID > 0 then return sID, Str(sName) and sName or nil end
    elseif type(_G.GetItemSpell) == "function" then
        local ok, sName, sID = pcall(_G.GetItemSpell, itemID)
        if ok and not Plain(sID) then return nil, nil, true end
        if ok and Num(sID) and sID > 0 then return sID, Str(sName) and sName or nil end
    end
    return nil, nil
end

local function ConsumableSubclasses()
    local sc = _G.Enum and _G.Enum.ItemConsumableSubclass
    return (sc and sc.Potion) or 1,
        (sc and sc.Elixir) or 2,
        (sc and sc.Flask) or 3,
        (sc and sc.Fooddrink) or 5,
        (sc and sc.ItemEnhancement) or 6
end

local function ReadConsumableSub(itemID)
    local cItem = _G.C_Item
    if cItem and type(cItem.GetItemInfoInstant) == "function" then
        local ok, _, _, _, _, _, classID, subClassID = pcall(cItem.GetItemInfoInstant, itemID)
        if ok and Num(classID) and Num(subClassID) then
            return classID, subClassID
        end
    end
    return nil, nil
end

local function IsFoodSubclass(itemID)
    local classID, subClassID = ReadConsumableSub(itemID)
    if classID ~= 0 then return false end
    local _, _, _, subFood = ConsumableSubclasses()
    return subClassID == subFood
end

local function ClassifyUnknownItem(itemID)
    local cItem = _G.C_Item
    local spellApi = (cItem and cItem.GetItemSpell) or _G.GetItemSpell
    local instantApi = cItem and cItem.GetItemInfoInstant
    local subEnum = _G.Enum and _G.Enum.ItemConsumableSubclass
    if st.unknownSpellApi ~= spellApi or st.unknownInstantApi ~= instantApi or st.unknownSubEnum ~= subEnum then
        for k in pairs(st.unknownCache) do st.unknownCache[k] = nil end
        st.unknownSpellApi, st.unknownInstantApi, st.unknownSubEnum = spellApi, instantApi, subEnum
    end
    local cached = st.unknownCache[itemID]
    if cached then return cached.kind, cached.meta end

    local sID = ReadItemSpell(itemID)
    -- Known Forever 30s combat potions from EndgameProcs always default to track-only.
    if sID and ns.EndgameProcs and ns.EndgameProcs.POTION_IDS and ns.EndgameProcs.POTION_IDS[sID] then
        local meta = { kind = "track", buff = sID, dur = 30 }
        st.unknownCache[itemID] = { kind = "track", meta = meta }
        return "track", meta
    end
    local classID, subClassID = ReadConsumableSub(itemID)
    local kind, meta, cacheable = "track", nil, false
    if classID == 0 and subClassID then
        local _, subElixir, subFlask, subFood, subEnh = ConsumableSubclasses()
        -- Unlisted Food & Drink (incl. plain water) stays track-only without WELL_FED_IDS until learned or set Required.
        if subClassID == subFood then
            kind, cacheable = "track", true
        elseif subClassID == subEnh then
            kind, cacheable = "weapon", true
        elseif subClassID == subElixir or subClassID == subFlask then
            kind = "buff"
            if sID then meta, cacheable = { kind = "buff", buff = sID }, true end
        elseif sID then
            meta, cacheable = { kind = "track", buff = sID }, true
        end
    elseif sID then
        -- A spell can arrive before GetItemInfoInstant knows the class.
        -- Do not freeze an oil or elixir as track-only on that partial read.
        meta = { kind = "track", buff = sID }
        cacheable = classID ~= nil and subClassID ~= nil
    end
    if cacheable then
        st.unknownCache[itemID] = { kind = kind, meta = meta }
    end
    return kind, meta
end

local function ResolveKind(itemID)
    local meta = Data and Data.Lookup and Data.Lookup(itemID) or nil
    if meta then return meta.kind, meta end
    local lrn = LearnedMap(false)
    local l = (lrn and lrn[itemID]) or (st.barLearned and st.barLearned[itemID])
    if type(l) == "table" and (l.kind == "weapon" or l.kind == "buff" or l.kind == "food" or l.kind == "track") then
        return l.kind, l
    end
    return ClassifyUnknownItem(itemID)
end
CS.ResolveKind = ResolveKind

local function CanRequire(itemID)
    local kind, meta = ResolveKind(itemID)
    if kind == "weapon" or kind == "food" or kind == "buff" then return true end
    if Data and Data.Lookup and Data.Lookup(itemID) then
        return meta ~= nil and (Num(meta.buff) or type(meta.buffs) == "table")
    end
    if IsFoodSubclass(itemID) then return true end
    return ReadItemSpell(itemID) ~= nil
end
CS.CanRequire = CanRequire

local function BuffIdSet(itemID, slotMode)
    local kind, meta = ResolveKind(itemID)
    if kind == "weapon" then return nil, "weapon", "" end
    local foodSub
    local forceFood = false
    if kind == "track" and slotMode == "req" then
        foodSub = IsFoodSubclass(itemID)
        forceFood = foodSub
    end
    local cacheKey = forceFood and -itemID or itemID
    local cached = st.idSetCache[cacheKey]
    if cached ~= nil then
        return cached or nil, forceFood and "food" or kind, st.idKeyCache[cacheKey] or ""
    end
    local ids, list = {}, {}
    local function add(id)
        if Num(id) and id > 0 and not ids[id] then
            ids[id] = true
            list[#list + 1] = id
        end
    end
    if (kind == "food" or forceFood) and Data and Data.WELL_FED_IDS then
        for i = 1, #Data.WELL_FED_IDS do add(Data.WELL_FED_IDS[i]) end
    end
    if meta then
        if Num(meta.buff) then add(meta.buff) end
        if type(meta.buffs) == "table" then
            for i = 1, #meta.buffs do add(meta.buffs[i]) end
        end
    end
    local lrn = LearnedMap(false)
    local l = lrn and lrn[itemID]
    if type(l) == "table" and Num(l.buff) then add(l.buff) end
    local sID = ReadItemSpell(itemID)
    -- Never attach the Food/Drink eating use-spell as a buff ID, and trust known catalog entries
    -- (so 13813 Blessed Sunfruit Juice ignores its 30s sit-drink spell and instant-use catalog potions skip unused containers).
    if sID and kind ~= "food" and meta == nil then
        if foodSub == nil then foodSub = IsFoodSubclass(itemID) end
        if not foodSub then add(sID) end
    end
    if #list == 0 then
        st.idSetCache[cacheKey] = false
        st.idKeyCache[cacheKey] = ""
        return nil, forceFood and "food" or kind, ""
    end
    table.sort(list)
    local key = table.concat(list, ",")
    st.idSetCache[cacheKey] = ids
    st.idKeyCache[cacheKey] = key
    return ids, forceFood and "food" or kind, key
end
CS.BuffIdSet = BuffIdSet

local function DefaultSlotEntry(itemID)
    local meta = Data and Data.Lookup and Data.Lookup(itemID) or nil
    if meta then
        local mode = meta.mode or (meta.kind == "track" and "track" or "req")
        local scope = meta.scope or "default"
        local hand = meta.kind == "weapon" and 16 or nil
        return { id = itemID, mode = mode, scope = scope, hand = hand }
    end
    local lrn = LearnedMap(false)
    local l = lrn and lrn[itemID]
    if type(l) == "table" then
        local isLong = (l.kind == "weapon" or l.kind == "food" or (l.kind == "buff" and (l.dur or 0) >= 300))
        return { id = itemID, mode = isLong and "req" or "track", scope = "default", hand = l.kind == "weapon" and 16 or nil }
    end
    -- Unknown items always start safely in "track" mode so unlisted potions, healthstones or tea never false-nag.
    local kind = ClassifyUnknownItem(itemID)
    return { id = itemID, mode = "track", scope = "default", hand = kind == "weapon" and 16 or nil }
end

local function AfterSpecMutate(target, refreshBags)
    if target == ActiveSpec() then
        InvalidateCaches()
        if refreshBags then st.bagDirty = true end
        if S.Locked() then
            st.pendingRebuild = true
            st.listPending = st.barSlots ~= nil
        else
            RebuildBar()
        end
        UpdateAll()
    end
    NotifyList()
end

function CS.AddSlot(itemID, specKey, row)
    itemID = tonumber(itemID)
    if not (itemID and itemID > 0 and itemID == math.floor(itemID)) then return false, "invalid" end
    local target = specKey or ActiveSpec()
    local list = WriteSlotTable(target, true)
    if not list then return false, "nodb" end
    for i = 1, #list do
        if list[i] and list[i].id == itemID then return false, "duplicate" end
    end
    if #list >= C.MAX_SLOTS then return false, "full" end
    local entry = DefaultSlotEntry(itemID)
    local r = CleanRow(row)
    if r and HasExplicitRows(list) then
        entry.row = r
    end
    list[#list + 1] = entry
    AfterSpecMutate(target, true)
    S.Note(m, "add=" .. tostring(itemID) .. ":" .. tostring(target))
    return true
end

function ux.MaterializeRows(list, maxR)
    if not (list and #list > 0) then return end
    local lim = maxR or math.max(2, MaxRowsForLayout())
    if not HasExplicitRows(list) then
        local cols = math.max(1, math.ceil(#list / lim))
        for i = 1, #list do
            if list[i] then
                local autoR = math.floor((i - 1) / cols) + 1
                list[i].row = autoR > lim and lim or autoR
            end
        end
    else
        for i = 1, #list do
            if list[i] then
                local r = list[i].row or 1
                if maxR and r > maxR then r = maxR end
                list[i].row = r
            end
        end
    end
end

function ux.CompactRows(list)
    if not (list and #list > 0 and HasExplicitRows(list)) then return end
    local seen = {}
    for i = 1, #list do
        if list[i] then
            local r = list[i].row or 1
            seen[r] = true
        end
    end
    local ordered = {}
    for r = 1, 3 do
        if seen[r] then ordered[#ordered + 1] = r end
    end
    local map = {}
    for idx = 1, #ordered do map[ordered[idx]] = idx end
    for i = 1, #list do
        if list[i] then
            local r = list[i].row or 1
            list[i].row = map[r] or 1
        end
    end
end

-- Keep the effect of a removed custom item on its still-clickable combat
-- button. Forget it in SavedVariables immediately, just as out of combat.
function ux.ForgetLearned(learned, id)
    if not (learned and learned[id]) or ItemStillReferenced(id) then return end
    if st.barSlots and S.Locked() then
        for i = 1, #st.barSlots do
            if st.barSlots[i].id == id then
                st.barLearned = st.barLearned or {}
                st.barLearned[id] = learned[id]
                break
            end
        end
    end
    learned[id] = nil
    if next(learned) == nil then ns.db.consumableLearned = nil end
end

function CS.RemoveSlot(index, specKey)
    local target = specKey or ActiveSpec()
    local list = WriteSlotTable(target, false)
    if not (list and index and list[index]) then return false end
    local removed = list[index].id
    table.remove(list, index)
    if #list > 0 then ux.CompactRows(list) end
    PruneCharSpec(target)
    -- Allow resetting a mislearned custom item when no other spec/character still tracks it.
    if target == ActiveSpec() and st.learnPending and st.learnPending.id == removed then st.learnPending = nil end
    ux.ForgetLearned(LearnedMap(false), removed)
    AfterSpecMutate(target, true)
    S.Note(m, "rm=" .. tostring(removed) .. ":" .. tostring(target))
    return true
end

function CS.MoveSlot(index, delta, specKey)
    local target = specKey or ActiveSpec()
    local list = WriteSlotTable(target, false)
    local dst = index + delta
    if not (list and list[index] and list[dst]) then return false end
    list[index], list[dst] = list[dst], list[index]
    AfterSpecMutate(target, false)
    return true
end

function CS.MoveSlotTo(fromIdx, toIdx, specKey)
    local target = specKey or ActiveSpec()
    local list = WriteSlotTable(target, false)
    if not (list and fromIdx and toIdx and list[fromIdx] and list[toIdx]) then return false end
    if fromIdx == toIdx then return false end
    local maxR = MaxRowsForLayout()
    local multiRow = maxR >= 2
    local targetRow = multiRow and EffectiveSlotRow(list, toIdx) or (list[toIdx].row or (HasExplicitRows(list) and EffectiveSlotRow(list, toIdx) or nil))
    if multiRow then ux.MaterializeRows(list, maxR) end
    local item = table.remove(list, fromIdx)
    if multiRow or HasExplicitRows(list) or item.row ~= nil then
        if targetRow == 1 or targetRow == 2 or targetRow == 3 then
            item.row = targetRow
        end
    end
    table.insert(list, toIdx, item)
    if multiRow or HasExplicitRows(list) then ux.CompactRows(list) end
    AfterSpecMutate(target, false)
    return true
end

-- Dynamic bar drag-and-drop placement: supports 1D row/col insertion, exact intra-row column insertion
-- (including appending at the end of a row so empty rows collapse away) and spawning a new row above/below.
function CS.MoveSlotToRowPos(srcIdx, targetKind, targetRow, insertCol, specKey)
    local target = specKey or ActiveSpec()
    local list = WriteSlotTable(target, false)
    if not (list and srcIdx and list[srcIdx]) then return false end
    local n = #list
    if n <= 1 then return false end

    if targetKind == "row" or targetKind == "col" then
        local col = tonumber(insertCol) or 1
        if col < 1 then col = 1 elseif col > n + 1 then col = n + 1 end
        if col == srcIdx or col == srcIdx + 1 then return false end
        local dst = col > srcIdx and (col - 1) or col
        if dst < 1 then dst = 1 elseif dst > n then dst = n end
        local item = table.remove(list, srcIdx)
        table.insert(list, dst, item)
        AfterSpecMutate(target, false)
        return true
    end

    local maxR = MaxRowsForLayout()
    if maxR < 2 then return false end
    ux.MaterializeRows(list, maxR)

    if targetKind == "new_above" or targetKind == "new_below" then
        local item = table.remove(list, srcIdx)
        ux.CompactRows(list)
        local usedMax = 0
        for i = 1, #list do
            local r = list[i].row or 1
            if r > usedMax then usedMax = r end
        end
        if usedMax >= maxR then
            table.insert(list, srcIdx, item)
            return false
        end
        if targetKind == "new_above" then
            for i = 1, #list do
                list[i].row = (list[i].row or 1) + 1
            end
            item.row = 1
            table.insert(list, 1, item)
        else
            item.row = usedMax + 1
            list[#list + 1] = item
        end
        ux.CompactRows(list)
        AfterSpecMutate(target, false)
        return true
    end

    if targetKind == "row_pos" then
        local tRow = CleanRow(targetRow)
        if not tRow or tRow > maxR then return false end
        local rowItems = {}
        local srcPosInRow = nil
        for i = 1, #list do
            if (list[i].row or 1) == tRow then
                rowItems[#rowItems + 1] = i
                if i == srcIdx then srcPosInRow = #rowItems end
            end
        end
        local col = tonumber(insertCol) or (#rowItems + 1)
        if col < 1 then col = 1 elseif col > #rowItems + 1 then col = #rowItems + 1 end
        if srcPosInRow and (col == srcPosInRow or col == srcPosInRow + 1) then
            return false
        end
        local anchorObj, afterObj = nil, nil
        if col <= #rowItems then
            local anchorIdx = rowItems[col]
            if anchorIdx == srcIdx then return false end
            anchorObj = list[anchorIdx]
        elseif #rowItems > 0 then
            local lastIdx = rowItems[#rowItems]
            if lastIdx ~= srcIdx then afterObj = list[lastIdx] end
        end
        local item = table.remove(list, srcIdx)
        item.row = tRow
        local placed = false
        if anchorObj then
            for i = 1, #list do
                if list[i] == anchorObj then
                    table.insert(list, i, item)
                    placed = true
                    break
                end
            end
        elseif afterObj then
            for i = 1, #list do
                if list[i] == afterObj then
                    table.insert(list, i + 1, item)
                    placed = true
                    break
                end
            end
        end
        if not placed then list[#list + 1] = item end
        ux.CompactRows(list)
        AfterSpecMutate(target, false)
        return true
    end

    return false
end

function CS.SetSlotField(index, field, value, specKey)
    local target = specKey or ActiveSpec()
    local list = WriteSlotTable(target, false)
    local entry = list and list[index]
    if not entry then return false end
    if field == "mode" then
        if value == "req" and not CanRequire(entry.id) then return false end
        entry.mode = value == "track" and "track" or "req"
    elseif field == "scope" then
        entry.scope = VALID_SCOPE[value] and value or "default"
    elseif field == "hand" then
        entry.hand = CleanHand(value) or 16
    elseif field == "row" then
        local r = CleanRow(value)
        if not r then return false end
        -- Materialize current auto split once so toggling one slot's row never jumps untouched slots.
        if not HasExplicitRows(list) then
            ux.MaterializeRows(list, math.max(2, MaxRowsForLayout()))
        end
        entry.row = r
    elseif field == "key" then
        if value == nil or value == "" then
            entry.key = nil
        else
            local k = CleanKey(value)
            if not k then return false end
            -- Keep bindings unique within the same spec so pressing a key never conflicts across two slots.
            for i = 1, #list do
                if i ~= index and list[i] and list[i].key == k then list[i].key = nil end
            end
            entry.key = k
        end
    else
        return false
    end
    AfterSpecMutate(target, false)
    return true
end

function CS.ClearSlots(specKey)
    local target = specKey or ActiveSpec()
    local active = ActiveSpec()
    if target == active then
        st.learnPending = nil
        if next(needItemInfo) ~= nil then
            for k in pairs(needItemInfo) do needItemInfo[k] = nil end
            if S.Locked() then
                st.pendingItemInfoEvent = true
            elseif S.registered and S.registered.GET_ITEM_INFO_RECEIVED and S.RegisterWanted then
                S.RegisterWanted()
            end
        end
    end
    local list = WriteSlotTable(target, false)
    local removedIds
    if list and #list > 0 then
        removedIds = {}
        for i = 1, #list do
            if list[i] and list[i].id then removedIds[#removedIds + 1] = list[i].id end
        end
        for i = #list, 1, -1 do list[i] = nil end
    end
    PruneCharSpec(target)
    local lrn = LearnedMap(false)
    if lrn and removedIds then
        for i = 1, #removedIds do ux.ForgetLearned(lrn, removedIds[i]) end
    end
    AfterSpecMutate(target, true)
    return true
end

function CS.CopySlots(fromSpec, toSpec)
    local target = toSpec or ActiveSpec()
    if not Str(fromSpec) or fromSpec == target then return false, "same" end
    local src = CS.GetSlots(fromSpec)
    if #src == 0 then return false, "empty" end
    local dst = WriteSlotTable(target, true)
    if not dst then return false, "nodb" end
    for i = #dst, 1, -1 do dst[i] = nil end
    for i = 1, math.min(#src, C.MAX_SLOTS) do
        local s = src[i]
        dst[i] = { id = s.id, mode = s.mode, scope = s.scope, hand = s.hand, row = s.row, key = s.key }
    end
    if target == ActiveSpec() then
        st.learnPending = nil
        if ux.CancelDrag then ux.CancelDrag() end
        st.auraDirty = true
    end
    AfterSpecMutate(target, true)
    S.Note(m, "copy=" .. tostring(fromSpec) .. "->" .. tostring(target))
    return true, #dst
end

-- ---------------------------------------------------------------------------------------------
-- Context, bag count, cooldown, weapon enchant & OOC aura readers (all Secret-safe)
-- ---------------------------------------------------------------------------------------------
local function InstanceKind(fromTick)
    local fn = _G.IsInInstance
    if fromTick and st.instApiRef == fn and st.instKind ~= nil then
        return st.instKind
    end
    st.instApiRef = fn
    if type(fn) ~= "function" then return "none" end
    local ok, inside, kind = pcall(fn)
    if ok and Bool(inside) and inside and Str(kind) then return kind end
    return "none"
end

local function EffectiveScope(slot)
    if slot and slot.scope and slot.scope ~= "default" then return slot.scope end
    return GlobalScope()
end
CS.EffectiveScope = EffectiveScope

local function ScopeMatches(scope, instKind)
    if scope == "raid" then return instKind == "raid" end
    if scope == "party" then return instKind == "party" end
    if scope == "both" then return instKind == "raid" or instKind == "party" end
    return false
end

local function SlotChecksHere(slot, instKind)
    if not (slot and slot.mode == "req") then return false end
    return ScopeMatches(EffectiveScope(slot), instKind or st.instKind)
end
CS.SlotChecksHere = SlotChecksHere

-- What is taken sitting down, food and Sunfruit Juice, is not missed in a fight. Before and after one it is, as all else.
local function Seated(slot)
    local _, meta = ResolveKind(slot.id)
    return meta and meta.seated or select(2, BuffIdSet(slot.id, slot.mode)) == "food"
end
-- The first buff the player's own bar asks for, as an example of its warnings (Specs.lua, their place when unlocked): word and
-- picture. fight: the first that it asks for in a fight as well.
function CS.Example(fight)
    if not Enabled() or Db().consumableWarnPills == false then return end
    for _, slot in ipairs(CS.GetSlots()) do
        if (SlotChecksHere(slot, "raid") or SlotChecksHere(slot, "party")) and not (fight and Seated(slot)) then return MissWord(slot.id), IconSpec(slot.id) end
    end
end

local function BarVisibleInContext(instKind, slotCount)
    if st.unlocked or st.quickBind or (st.cursorItem and not S.inCombat) then
        return true
    end
    if S.inCombat and (slotCount or #ux.BarSlots()) == 0 then
        return false
    end
    local rule = ShowRule()
    if rule == "always" then return true end
    if rule == "instances" then return instKind == "raid" or instKind == "party" end
    if rule == "raid" then return instKind == "raid" end
    return true
end

-- Strict bag-only count (never bank, reagent bank, or warband bank).
local function BagCount(itemID)
    local fn = (_G.C_Item and _G.C_Item.GetItemCount) or _G.GetItemCount
    if type(fn) ~= "function" then return nil end
    local ok, n = pcall(fn, itemID, false, false, false, false)
    if ok and Num(n) then return math.max(0, math.floor(n)) end
    return nil
end

function CS.SlotCount(itemID)
    -- The HUD cache tracks the active spec only. Menu rows can belong to
    -- any spec, including one whose last stack was sold since switching.
    return BagCount(itemID)
end

local function ItemCooldown(itemID)
    local fn = (_G.C_Item and _G.C_Item.GetItemCooldown) or _G.GetItemCooldown
    if type(fn) ~= "function" then return 0, 0 end
    local ok, start, dur, enable = pcall(fn, itemID)
    if ok and Num(start) and Num(dur) and (enable == nil or enable == 1 or enable == true) then
        if start > 0 and dur > 1.5 then
            return start, dur
        end
    end
    return 0, 0
end

local function SlotIsWeapon(invSlot, useCache)
    local getID = _G.GetInventoryItemID
    if type(getID) ~= "function" then return nil end
    local item = _G.C_Item
    local instFn = item and item.GetItemInfoInstant or nil
    if useCache and st.wpnApiRef == getID and st.wpnInstApiRef == instFn then
        local cached = st.wpnSlotCache[invSlot]
        if cached ~= nil then return cached == true end
    end
    local ok, id = pcall(getID, "player", invSlot)
    if not (ok and Plain(id)) then return nil end
    local res
    if id == nil or id == 0 then
        res = false
    elseif type(instFn) == "function" then
        local okI, _, _, _, _, _, classID = pcall(instFn, id)
        if okI and Num(classID) then res = (classID == 2) else res = true end
    else
        res = true
    end
    st.wpnApiRef, st.wpnInstApiRef = getID, instFn
    st.wpnSlotCache[invSlot] = res
    return res
end

local function CopyKind(k)
    return { has = k.has, ms = k.ms, id = k.id, noId = k.noId, noIdMs = k.noIdMs }
end

local function CopyHand(h)
    local byId = {}
    if h.byId then
        for k, v in pairs(h.byId) do byId[k] = v end
    end
    return {
        has = h.has, ms = h.ms, id = h.id,
        temp = CopyKind(h.temp),
        imbue = CopyKind(h.imbue),
        byId = byId,
    }
end

local function CopyWeaponSnapshot(w)
    if not w then return nil end
    return { mh = CopyHand(w.mh), oh = CopyHand(w.oh), legacy = w.legacy }
end

local function AurasSecret()
    if S.inCombat then return true end
    if S.AurasClosed() then return true end
    local cu = _G.C_UnitAuras
    if cu and type(cu.ShouldAurasBeSecret) == "function" then
        local ok, sec = pcall(cu.ShouldAurasBeSecret)
        if ok and Bool(sec) then return sec end
    end
    return false
end

---@return boolean
local function IsPlayerSource(src)
    if src == nil then return true end
    if Str(src) then
        if src == "player" then return true end
        if type(_G.UnitIsUnit) == "function" then
            local ok, same = pcall(_G.UnitIsUnit, src, "player")
            if ok and Bool(same) then return same == true end
        end
        return false
    end
    return false
end

local function PutAuraEntry(map, fresh, poolN, sid, rem, dur, exp)
    if fresh then
        map[sid] = { rem = rem, dur = dur, exp = exp }
        return poolN
    end
    poolN = poolN + 1
    local rec = auraPool[poolN]
    if not rec then rec = {}; auraPool[poolN] = rec end
    rec.rem, rec.dur, rec.exp = rem, dur, exp
    map[sid] = rec
    return poolN
end

-- Out-of-combat snapshot of plain player helpful auras (reuses auraMapBuf + auraPool when fresh ~= true -> 0 alloc).
local function ScanPlayerAurasOOC(ownOnly, fresh)
    if AurasSecret() then return nil end
    local map = fresh and {} or auraMapBuf
    if not fresh then
        for k in pairs(map) do map[k] = nil end
    end
    local poolN = 0
    local now = ns.Now()
    local filter = ownOnly and "HELPFUL|PLAYER" or "HELPFUL"
    local cu = _G.C_UnitAuras
    if cu and type(cu.GetAuraDataByIndex) == "function" then
        st.auraMapComplete = true
        for i = 1, 64 do
            local ok, data = pcall(cu.GetAuraDataByIndex, "player", i, filter)
            if not ok or type(data) ~= "table" then break end
            local sid = data.spellId
            if Num(sid) and sid > 0 and (not ownOnly or IsPlayerSource(data.sourceUnit)) then
                local dur = Num(data.duration) and data.duration or 0
                local exp = Num(data.expirationTime) and data.expirationTime or 0
                local rem = (exp > 0) and math.max(0, exp - now) or 0
                poolN = PutAuraEntry(map, fresh, poolN, sid, rem, dur, exp)
            end
        end
        return map
    end
    if type(_G.UnitBuff) == "function" then
        st.auraMapComplete = true
        for i = 1, 64 do
            local ok, name, _, _, _, dur, exp, src, _, _, sid = pcall(_G.UnitBuff, "player", i)
            if not ok or not name then break end
            if Num(sid) and sid > 0 and (not ownOnly or IsPlayerSource(src)) then
                local d = Num(dur) and dur or 0
                local e = Num(exp) and exp or 0
                local rem = (e > 0) and math.max(0, e - now) or 0
                poolN = PutAuraEntry(map, fresh, poolN, sid, rem, d, e)
            end
        end
        return map
    end
    st.auraMapComplete = false
    return map
end

local function RefreshAuraRemOOC(map)
    local now = ns.Now()
    for _, rec in pairs(map) do
        rec.rem = (rec.exp and rec.exp > 0) and math.max(0, rec.exp - now) or 0
    end
    return map
end

local function PlayerAurasOOC()
    if AurasSecret() then return nil end
    if not st.auraDirty then
        return RefreshAuraRemOOC(auraMapBuf)
    end
    st.auraDirty = false
    return ScanPlayerAurasOOC(false, false)
end

local function MatchBuffOOC(ids, auraMap)
    if not ids then return nil end
    if auraMap then
        for sid in pairs(ids) do
            if auraMap[sid] then return auraMap[sid] end
        end
        if st.auraMapComplete then return nil end
    end
    local cu = _G.C_UnitAuras
    if cu and type(cu.GetPlayerAuraBySpellID) == "function" and not AurasSecret() then
        local now = ns.Now()
        for sid in pairs(ids) do
            local ok, data = pcall(cu.GetPlayerAuraBySpellID, sid)
            if ok and type(data) == "table" and Num(data.spellId) then
                local dur = Num(data.duration) and data.duration or 0
                local exp = Num(data.expirationTime) and data.expirationTime or 0
                local rem = (exp > 0) and math.max(0, exp - now) or 0
                matchBuf.rem, matchBuf.dur, matchBuf.exp = rem, dur, exp
                return matchBuf
            end
        end
    end
    return nil
end

local FormatTime
do
    local fmtH, fmtM, fmtMS, fmtS = {}, {}, {}, {}
    FormatTime = function(secs)
        if not (Num(secs) and secs > 0) then return "" end
        if secs >= 5400 then
            local h = math.floor(secs / 3600 + 0.5)
            if h <= 48 then
                local s = fmtH[h]
                if not s then s = ("%dh"):format(h); fmtH[h] = s end
                return s
            end
            return ("%dh"):format(h)
        elseif secs >= 300 then
            local mins = math.ceil(secs / 60)
            local s = fmtM[mins]
            if not s then s = ("%dm"):format(mins); fmtM[mins] = s end
            return s
        elseif secs >= 60 then
            local mPart = math.floor(secs / 60)
            local sPart = math.floor(secs % 60)
            local k = mPart * 60 + sPart
            local s = fmtMS[k]
            if not s then s = ("%d:%02d"):format(mPart, sPart); fmtMS[k] = s end
            return s
        else
            local sc = math.ceil(secs)
            local s = fmtS[sc]
            if not s then s = ("%ds"):format(sc); fmtS[sc] = s end
            return s
        end
    end
end
CS.FormatTime = FormatTime

-- ---------------------------------------------------------------------------------------------
-- Anchor, Bar UI, Slots & Native Combat AuraContainers
-- ---------------------------------------------------------------------------------------------
local anchor = S.Anchor("consumables", L.CONS_ANCHOR, C.DEFAULT_X, C.DEFAULT_Y, 240, 44)
anchor.module = m
anchor.scaleKey = "consumableScale"
anchor.enabled = function() return Enabled() end
-- The bar can wrap or fit at a different scale on either side of a
-- resize. Keep its actual centre until the new rows have been measured.
function anchor.ResizeRatio(ratio)
    if not Enabled() or ns.LayoutDocked(anchor.key) then return ratio end
    st.resizing = true
    return ratio * S.AnchorScale(anchor) / ns.ConsumableScale()
end

anchor.OnPin = function(sx, sy, dragged)
    local info, db = st.layoutInfo, Db()
    if not (info and db.layoutV3 and (info.flow or anchor.scaleCap)) then return end
    -- A nudge or a dock should keep the existing shape. On a free drop, only
    -- restore the preferred scale if the entire bar fits around the new centre.
    if dragged and anchor.scaleCap and not ns.LayoutDocked(anchor.key) then
        local w, h, wanted = UIParent:GetWidth(), UIParent:GetHeight(), ns.ConsumableScale()
        if Num(w) and Num(h)
            and (2 * math.abs(ns.TwistSaved(sx, wanted)) + anchor.w) * wanted <= w - 8
            and (2 * math.abs(ns.TwistSaved(sy, wanted)) + anchor.h) * wanted <= h - 8 then
            db.consumablesWrap = ""
            return wanted, RebuildBar
        end
    end
    if db.consumablesX == C.DEFAULT_X and db.consumablesY == C.DEFAULT_Y then
        db.consumablesWrap = info.layout
    end
end

-- What the frame it hangs on leaves free beside it at the edge of the screen: one slot in the size the player chose, for it wraps.
-- Rows sorted by hand keep their shape and get smaller, down to half size.
function anchor.Least()
    local scale, w, h = ns.ConsumableScale(), anchor.slotW or anchor.w, anchor.slotH or anchor.h
    if anchor.sorted then scale, w, h = math.min(scale, ns.GlobalScale() / 2), anchor.w, anchor.h end
    return w * scale + 8, h * scale + 8   -- with the rim U.DockRoom keeps free
end

-- Refit a magnetically docked bar whenever its parent moves, scales or changes width.
anchor.OnDockParent = function()
    local db = Db()
    local u = ns.UI.Unlock
    if not (Enabled() and db.layoutV3 and ns.LayoutDocked(anchor.key)) then return end
    if st.inDockRefit or (u and u.dragging) then return end
    if S.Locked() then st.pendingRebuild = true; return end
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    if not (Num(w) and w >= 480 and Num(h) and h >= 320) then return end
    local dw, dh
    if u and u.DockRoom then dw, dh = u.DockRoom(anchor.key, w, h) end
    local req = ns.ConsumableScale()
    if dw == st.dockRoomW and dh == st.dockRoomH and req == st.dockRoomReq then return end
    st.inDockRefit = true
    local ok, err = pcall(RebuildBar)
    st.inDockRefit = false
    if not ok then ns.NoteError("consumablesDockRefit", err) end
end

-- Leave room for tank cooldowns and the shaman's reminder column. Both the
-- visible bar and its row/column limit need the same bottom edge.
function anchor.Floor(scale)
    scale = scale or Scale()
    local floor = C.AUTO_FLOOR
    if S.class == "SHAMAN" and ns.ShamanColumnTop then
        local top = ns.ShamanColumnTop()
        if top then floor = math.max(floor, (top + 8) / scale) end
    elseif S.class == "PALADIN" or S.class == "WARRIOR" or S.class == "DRUID" then
        local tank = S.anchors.tankCDs
        if tank and ns.LayoutAuto("tankCDsX", "tankCDsY", tank.key) then
            local _, ty = S.AnchorPlace(tank)
            floor = math.max(floor, ((ty + tank.h / 2) * S.AnchorScale(tank) + 8) / scale)
        end
    end
    return floor
end

function anchor.AutoPlace(x, y)
    local scale, width = Scale(), UIParent:GetWidth()
    local floor = anchor.Floor(scale)
    -- Use the same free rectangle that won the size calculation. Lifting a
    -- fitted bar over a tall pre-cast banner afterwards can lose an entire row.
    local area = anchor.fitArea
    local clearance = area and area.clear or C.CENTER_CLEARANCE * ns.GlobalScale()
    if area and area.lift then floor = math.max(floor, area.lift / scale) end
    x = math.min(x, math.floor(-clearance / scale - anchor.w / 2))
    if Num(width) and width >= 480 then
        local margin = math.max(2, math.min(16, width / 2 - clearance - anchor.w * scale))
        x = math.max(x, math.ceil((-width / 2 + margin) / scale + anchor.w / 2))
    end
    return x, math.max(y, math.ceil(floor + anchor.h / 2))
end
CS.anchor = anchor

-- Both the slider and the placement toolbar display percentages before Overall scale.
function CS.FittedPercent()
    if not (anchor.scaleCap and st.layoutInfo and Enabled()) or st.pendingRebuild then return end
    local global = ns.GlobalScale()
    local saved = math.floor(ns.ConsumableScale() * 100 / global + 0.5)
    local fitted = math.floor(Scale() * 100 / global + 0.5)
    if fitted < saved then return fitted, saved end
end

local ui = {
    bar = nil,
    band = nil,
    bindOwner = nil,
    slots = {},
    dropBtn = nil,
    warnHost = nil,
    measure = nil,
    warnPills = {},
    dragLine = nil,
    dragRowBox = nil,
    dragGhost = nil,
    dragDriver = nil,
    kbCatcher = nil,
    kbBanner = nil,
    kbSlots = {},
}
CS.ui = ui

-- A secure item button can still be clicked and its override key still fires
-- when alpha is zero. Keep the actual, populated bar visible and updating
-- until we can change its visibility and bindings together.
function CS.HeldInCombat()
    return ui.bar ~= nil and ui.bar:IsShown()
        and ui.slots[1] ~= nil and ui.slots[1]:IsShown() and rawget(ui.slots[1], "_itemID") ~= nil
        and S.Locked()
end

local function Paint(tex, col, alpha)
    if tex and col then tex:SetColorTexture(col[1], col[2], col[3], alpha ~= nil and alpha or (col[4] or 1)) end
end

local function HookOrSet(frame, script, fn)
    if frame.HookScript then
        local ok = pcall(frame.HookScript, frame, script, fn)
        if ok then return end
    end
    frame:SetScript(script, fn)
end

local COUNT_STR = {}
for i = 0, 99 do COUNT_STR[i] = tostring(i) end

local function SetCountStyle(chip, count, empty)
    if not chip then return end
    local h = rawget(chip, "_h") or C.CHIP_H
    local countKey = count == nil and -1 or count
    if chip._visCount == countKey and chip._visH == h and chip._empty == empty then return end
    chip._visCount, chip._visH, chip._empty = countKey, h, empty
    local COL, SIG = ns.UI.COLOR, ns.UI.SIGNAL
    if count == nil then
        chip.text:SetText("")
        chip:Hide()
        return
    end
    chip:Show()
    local txt = count > 99 and "99+" or (COUNT_STR[count] or tostring(count))
    chip.text:SetText(txt)
    local w = #txt >= 3 and 24 or (#txt == 2 and 18 or 12)
    chip:SetSize(w, h)
    ns.UI.Tint(chip.text, empty and SIG.miss.text or COL.text)
end

local function CompactChipMetrics(sz)
    if sz <= 28 then return 12, 0 end
    if sz <= 32 then return 12, 3 end
    return C.CHIP_H, 3
end
CS.CompactChipMetrics = CompactChipMetrics

local function BuildCountChip(parent)
    local chip = CreateFrame("Frame", nil, parent)
    chip:SetSize(16, C.CHIP_H)
    -- Keep bag-count figure above nativeRunWrap (+5) -> AuraContainer -> StatusBar (+9) in combat.
    chip:SetFrameLevel(parent:GetFrameLevel() + 12)
    chip.text = ns.UI.Text(chip, ns.UI.TYPE.MICRO, ns.UI.COLOR.text, "0", "OUTLINE")
    ns.UI.Shadow(chip.text, true)
    chip.text:SetJustifyH("RIGHT")
    chip.text:SetWordWrap(false)
    chip.text:SetPoint("BOTTOMRIGHT", chip, "BOTTOMRIGHT", -1, ns.UI.FigureDrop(ns.UI.TYPE.MICRO))
    chip:EnableMouse(false)
    return chip
end

local function ClearNativeSlot(btn)
    if not btn then return end
    local rb, mb, mo = rawget(btn, "_runBox"), rawget(btn, "_missBox"), rawget(btn, "_missOverlay")
    if rb then pcall(function() rb:Hide() end) end
    if mb then pcall(function() mb:Hide() end) end
    if mo then pcall(function() mo:Hide() end) end
    btn._runBox = nil
    btn._missBox = nil
    btn._missOverlay = nil
    btn._nativeSig = nil
    if btn.nativeRunWrap then S.Visible(btn.nativeRunWrap, false) end
    if btn.nativeMissWrap then S.Visible(btn.nativeMissWrap, false) end
end

local function SetWeaponAction(btn, suffix, id, hand)
    local text
    if hand == "both" then
        -- Lockdown prevents choosing a hand. Leave targeting to the player.
        text = ("/use [combat] item:%d"):format(id)
    elseif hand then
        text = ("/use item:%d\n/use %d"):format(id, hand)
    end
    btn:SetAttribute("*type" .. suffix, text and "macro" or nil)
    btn:SetAttribute("*macrotext" .. suffix, text)
end

local function ApplySlotAttributes(btn, entry)
    if not (btn and entry) or S.Locked() then return end
    local kind = ResolveKind(entry.id)
    if kind == "weapon" then
        -- Never leave a stale hand armed in MH+OH mode, including during combat.
        -- Empty stacks must not trigger the weapon's own Use effect either.
        local enabled = st.counts[entry.id] ~= 0
        local primary = entry.hand or 16
        local secondary = primary == "both" and "both" or primary == 16 and 17 or 16
        SetWeaponAction(btn, "1", entry.id, enabled and primary)
        SetWeaponAction(btn, "2", entry.id, enabled and secondary)
        btn:SetAttribute("shift-type2", "")
        btn:SetAttribute("alt-type2", "")
        btn:SetAttribute("*item1", nil)
        btn._zeroAttrCleared = st.counts[entry.id] == 0
    else
        btn:SetAttribute("*type1", "item")
        btn:SetAttribute("*item1", "item:" .. tostring(entry.id))
        btn:SetAttribute("*macrotext1", nil)
        btn:SetAttribute("*type2", nil)
        btn:SetAttribute("*macrotext2", nil)
        btn:SetAttribute("shift-type2", "")
        btn:SetAttribute("alt-type2", "")
        btn._zeroAttrCleared = false
    end
end

local function KeyDown(fnName)
    local fn = _G[fnName]
    if type(fn) ~= "function" then return false end
    local ok, down = pcall(fn)
    return ok and Plain(down) and down and true or false
end

-- The menu preview uses the same face without any secure actions or aura containers.
function CS.BuildFace(btn, live)
    btn.keyBg = ns.UI.Fill(btn, "BACKGROUND", ns.UI.COLOR.key, 1, 0)
    btn.keyBg:SetAllPoints()
    btn.inner = CreateFrame("Frame", nil, btn)
    btn.inner:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    btn.inner:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    btn.inner:EnableMouse(false)

    btn.icon = btn.inner:CreateTexture(nil, "ARTWORK")
    btn.icon:SetAllPoints()
    btn.icon:SetTexCoord(0.12, 0.88, 0.12, 0.88)
    ns.UI.Unsnap(btn.icon)
    btn.iconVignette = ns.UI.IconVignette(btn.inner, btn.icon, 1)

    if live then
        btn.cd = ns.UI.Cooldown(btn.inner)
        btn.cd:SetAllPoints()
    end

    btn.rim = ns.UI.Border(btn.inner, ns.UI.SIGNAL.miss.line, 1, "OVERLAY", 1)
    for _, edge in ipairs(btn.rim) do edge:Hide() end

    btn.footTrack = CreateFrame("Frame", nil, btn.inner)
    btn.footTrack:SetPoint("BOTTOMLEFT", btn.inner, "BOTTOMLEFT", 0, 0)
    btn.footTrack:SetPoint("BOTTOMRIGHT", btn.inner, "BOTTOMRIGHT", 0, 0)
    btn.footTrack:SetHeight(3)
    btn.footTrack:SetFrameLevel(btn.inner:GetFrameLevel() + 4)
    btn.footTrack.bg = ns.UI.Fill(btn.footTrack, "BACKGROUND", ns.UI.COLOR.key, 1)
    btn.footTrack.bg:SetAllPoints()
    btn.foot = CreateFrame("StatusBar", nil, btn.footTrack)
    btn.foot:SetPoint("BOTTOMLEFT", btn.footTrack, "BOTTOMLEFT", 0, 0)
    btn.foot:SetPoint("BOTTOMRIGHT", btn.footTrack, "BOTTOMRIGHT", 0, 0)
    btn.foot:SetHeight(2)
    btn.foot:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    btn.foot:SetMinMaxValues(0, 1)
    btn.foot:SetValue(1)
    btn.footTrack:Hide()

    btn.timeFs = ns.UI.Text(btn.inner, ns.UI.TYPE.MICRO, ns.UI.COLOR.white, "", "OUTLINE")
    btn.timeFs:SetPoint("TOP", btn.inner, "TOP", 0, -2)
    btn.timeFs:Hide()

    btn.countChip = BuildCountChip(btn.inner)

    -- Freestanding outline keybind; secure hitbox always stays at icon size.
    btn.keyWrap = CreateFrame("Frame", nil, btn)
    btn.keyWrap:SetFrameLevel(btn.inner:GetFrameLevel() + 12)
    btn.keyWrap:EnableMouse(false)
    btn.keyFs = ns.UI.Text(btn.keyWrap, ns.UI.TYPE.MICRO, ns.UI.COLOR.white, "", "OUTLINE")
    ns.UI.Shadow(btn.keyFs, true)
    btn.keyFs:SetPoint("CENTER", btn.keyWrap, "CENTER", 0, ns.UI.FigureDrop(ns.UI.TYPE.MICRO))
    btn.keyFs:SetWordWrap(false)
    btn.keyFs:Hide()

    btn.under = CreateFrame("Frame", nil, btn)
    btn.under:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, 0)
    btn.under:SetPoint("TOPRIGHT", btn, "BOTTOMRIGHT", 0, 0)
    btn.under:SetHeight(C.UNDER_H)
    btn.under.text = ns.UI.Text(btn.under, ns.UI.TYPE.TIME, ns.UI.COLOR.white, "", "OUTLINE")
    btn.under.text:SetPoint("CENTER")
    btn.under.text:SetWordWrap(false)
    btn.under:EnableMouse(false)
    btn.under:Hide()
end

local function TimerSize(sz)
    local T = ns.UI.TYPE
    return sz <= 28 and T.LABEL or sz <= 32 and T.WORD or T.TIME
end

local TIGHT_KEY = {
    WU = "^", WD = "v", DEL = "DL", INS = "IN",
    LEFT = "LT", RIGHT = "RT", UP = "UP", DOWN = "DN",
    HOME = "HM", END = "EN", SPACE = "SP", ESCAPE = "ES",
}

local function TightButton(button)
    local short = TIGHT_KEY[button]
    if short then return short end
    local mnum = button and button:match("^M(%d+)$")
    if mnum then return "B" .. mnum end
    return nil
end

-- Fits a keybind label strictly within maxW pixels without ever bleeding into adjacent slots.
local function FitKeyLabel(fs, text, maxW)
    if not text or text == "" then return "" end
    fs:SetWidth(0)
    fs:SetText(text)
    if ns.UI.TextWidth(fs) <= maxW then return text end
    local compact = CompactKey(text)
    if compact ~= text then
        fs:SetText(compact)
        if ns.UI.TextWidth(fs) <= maxW then return compact end
    end
    local noDash = compact:gsub("%-", "")
    if noDash ~= compact then
        fs:SetText(noDash)
        if ns.UI.TextWidth(fs) <= maxW then return noDash end
    end
    -- Shorten wide multi-letter keys (WU/WD, arrow keys, M4->B4) while keeping every modifier intact before trimming modifiers.
    local mods, button = compact:match("^([SCA]+)%-(.+)$")
    if mods and button then
        local short = TightButton(button)
        if short then
            local candidate = mods .. "-" .. short
            fs:SetText(candidate)
            if ns.UI.TextWidth(fs) <= maxW then return candidate end
            candidate = mods .. short
            fs:SetText(candidate)
            if ns.UI.TextWidth(fs) <= maxW then return candidate end
        end
        for keep = #mods - 1, 1, -1 do
            local head = mods:sub(1, keep)
            local candidate = head .. "-" .. button
            fs:SetText(candidate)
            if ns.UI.TextWidth(fs) <= maxW then return candidate end
            candidate = head .. button
            fs:SetText(candidate)
            if ns.UI.TextWidth(fs) <= maxW then return candidate end
            if short then
                candidate = head .. "-" .. short
                fs:SetText(candidate)
                if ns.UI.TextWidth(fs) <= maxW then return candidate end
                candidate = head .. short
                fs:SetText(candidate)
                if ns.UI.TextWidth(fs) <= maxW then return candidate end
            end
        end
        fs:SetText(button)
        if ns.UI.TextWidth(fs) <= maxW then return button end
        noDash = button
    else
        local short = TightButton(compact)
        if short then
            fs:SetText(short)
            if ns.UI.TextWidth(fs) <= maxW then return short end
        end
    end
    for len = #noDash - 1, 1, -1 do
        local b = noDash:byte(len + 1)
        if not b or b < 128 or b >= 192 then
            local candidate = noDash:sub(1, len)
            fs:SetText(candidate)
            if ns.UI.TextWidth(fs) <= maxW then return candidate end
        end
    end
    return noDash:sub(1, 1)
end

local function GaugeHeight(sz, style)
    if sz <= 28 then return 0 end
    return style == "bar" and sz >= 36 and 3 or 2
end

function CS.LayoutFace(btn, style, sz, width, label, timed)
    local bar = style == "bar"
    btn:SetSize(sz, sz)
    btn._iconSize = sz
    -- Keep both corners fixed even when the last item is used or the native timer expires.
    local gauge = GaugeHeight(sz, style)
    local chipH, chipY = CompactChipMetrics(sz)
    if bar then
        chipH, chipY = 12, timed and gauge > 0 and gauge + 1 or 0
    end
    if gauge > 0 then
        btn.footTrack:SetHeight(gauge + 1)
        btn.foot:SetHeight(gauge)
    end
    btn.countChip._h = chipH
    btn.countChip:SetHeight(chipH)
    btn.countChip:ClearAllPoints()
    btn.countChip:SetPoint("BOTTOMRIGHT", btn.inner, "BOTTOMRIGHT", 0, chipY)
    btn.timeFs:ClearAllPoints()
    btn.timeFs:SetPoint("TOP", btn.inner, "TOP", 0, sz <= 28 and -1 or -2)
    btn.keyWrap:ClearAllPoints()
    btn.keyFs:ClearAllPoints()
    if bar then
        local maxW = math.max(12, sz - 4)
        local fitted = label and FitKeyLabel(btn.keyFs, label, maxW) or ""
        btn.keyWrap:SetSize(maxW, 13)
        btn.keyWrap:SetPoint("TOPLEFT", btn.inner, "TOPLEFT", 1, -1)
        btn.keyFs:SetPoint("TOPLEFT", btn.keyWrap, "TOPLEFT", 0, 0)
        btn.keyFs:SetWidth(maxW)
        btn.keyFs:SetJustifyH("LEFT")
        btn.keyFs:SetText(fitted)
    else
        local maxW = math.max(12, width - 2)
        local fitted = label and FitKeyLabel(btn.keyFs, label, maxW) or ""
        btn.keyWrap:SetSize(width, C.UNDER_H)
        btn.keyWrap:SetPoint("TOP", btn, "BOTTOM", 0, 0)
        btn.keyFs:SetPoint("CENTER", btn.keyWrap, "CENTER", 0, ns.UI.FigureDrop(ns.UI.TYPE.MICRO))
        btn.keyFs:SetWidth(maxW)
        btn.keyFs:SetJustifyH("CENTER")
        btn.keyFs:SetText(fitted)
    end
    btn.keyFs:SetShown(label ~= nil)
    btn.keyWrap:SetShown(label ~= nil)
    ns.UI.Tint(btn.keyFs, bar and ns.UI.COLOR.text or ns.UI.COLOR.goldText)
end

local function BuildSlotFrame(parent, idx)
    local btn = CreateFrame("Button", "HIVECombatConsSlot" .. idx, parent, "SecureActionButtonTemplate")
    btn:SetSize(C.DEFAULT_SIZE, C.DEFAULT_SIZE)
    if btn.RegisterForClicks then btn:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    if btn.SetAttribute then btn:SetAttribute("useOnKeyDown", false) end
    if btn.RegisterForDrag then btn:RegisterForDrag("LeftButton") end

    CS.BuildFace(btn, true)

    -- Native combat wrappers MUST start shown with alpha 0 (S.Visible contract, Specs.lua:707).
    btn.nativeRunWrap = CreateFrame("Frame", nil, btn.inner)
    btn.nativeRunWrap:SetAllPoints()
    btn.nativeRunWrap:SetFrameLevel(btn.inner:GetFrameLevel() + 5)
    btn.nativeRunWrap:EnableMouse(false)
    btn.nativeRunWrap:Show()
    btn.nativeRunWrap:SetAlpha(0)

    btn.nativeMissWrap = CreateFrame("Frame", nil, btn.inner)
    btn.nativeMissWrap:SetAllPoints()
    btn.nativeMissWrap:SetFrameLevel(btn.inner:GetFrameLevel() + 4)
    btn.nativeMissWrap:EnableMouse(false)
    btn.nativeMissWrap:Show()
    btn.nativeMissWrap:SetAlpha(0)

    local function HandleDrop()
        if S.Locked() then return end
        if type(_G.GetCursorInfo) ~= "function" then return end
        local ok, kind, itemID = pcall(_G.GetCursorInfo)
        if ok and kind == "item" and Num(itemID) and itemID > 0 then
            if type(_G.ClearCursor) == "function" then pcall(_G.ClearCursor) end
            CS.AddSlot(itemID)
        end
    end
    btn:SetScript("OnReceiveDrag", HandleDrop)
    HookOrSet(btn, "OnDragStart", function(self)
        if S.Locked() or st.quickBind or not self._slotIdx then return end
        if type(_G.IsShiftKeyDown) ~= "function" then return end
        local okS, shift = pcall(_G.IsShiftKeyDown)
        if not (okS and shift) then return end
        ux.StartDrag(self._slotIdx)
    end)
    HookOrSet(btn, "OnDragStop", function()
        ux.FinishDrag()
    end)
    HookOrSet(btn, "PreClick", function(self, button)
        if S.Locked() then return end
        if type(_G.GetCursorInfo) == "function" then
            local okC, cKind, cID = pcall(_G.GetCursorInfo)
            if okC and cKind == "item" and Num(cID) and cID > 0 then
                -- Prevent SecureAction from consuming this slot's item while dropping another item onto it.
                self._dropIntercept = cID
                self:SetAttribute("*type1", nil)
                self:SetAttribute("*type2", nil)
                return
            end
        end
        if S.inCombat then return end
        if not (button == "LeftButton" or button == "RightButton") or not self._itemID then return end
        if button == "RightButton" then
            local shift, ctrl, alt = KeyDown("IsShiftKeyDown"), KeyDown("IsControlKeyDown"), KeyDown("IsAltKeyDown")
            if (shift and not ctrl and not alt) or (alt and not ctrl and not shift) then return end
            if ResolveKind(self._itemID) ~= "weapon" then return end
        end
        local entry = ux.BarSlots()[self._slotIdx]
        if entry and entry.hand == "both" and entry.id == self._itemID then
            local kind, meta = ResolveKind(entry.id)
            if kind == "weapon" then
                local hand = ux.NextWeaponHand(entry.id, meta, button)
                if not hand then return end
                self._armedHand = button == "LeftButton" and "1" or "2"
                SetWeaponAction(self, self._armedHand, entry.id, hand)
            end
        end
        if Data and Data.Lookup and Data.Lookup(self._itemID) then return end
        if AurasSecret() then return end
        if st.counts[self._itemID] == 0 then return end
        local cdStart, cdDur = ItemCooldown(self._itemID)
        if cdStart > 0 and cdDur > 1.5 then return end
        local itemSpell = ReadItemSpell(self._itemID)
        local classID, subClassID = ReadConsumableSub(self._itemID)
        local subPot, subElixir, subFlask, subFood = ConsumableSubclasses()
        local isFood = (classID == 0 and subClassID == subFood)
        local canBeWeapon = not (classID == 0 and (subClassID == subPot or subClassID == subElixir or subClassID == subFlask or subClassID == subFood))
        -- Ignore non-consumable reagents/junk with no Use spell so clicking them never learns a later class buff.
        if not itemSpell and classID ~= nil and classID ~= 0 and classID ~= 7 then return end
        st.learnPending = {
            id = self._itemID,
            at = ns.Now(),
            window = isFood and C.LEARN_FOOD_WINDOW or C.LEARN_WINDOW,
            itemSpell = itemSpell,
            isFood = isFood,
            canBeWeapon = canBeWeapon,
            extended = false,
            auras = ScanPlayerAurasOOC(true, true),
            wpn = CopyWeaponSnapshot(ns.ReadWeaponEnchants()),
        }
    end)
    HookOrSet(btn, "PostClick", function(self, button)
        if S.Locked() then return end
        local armed = rawget(self, "_armedHand")
        if armed then
            SetWeaponAction(self, armed, self._itemID, st.counts[self._itemID] ~= 0 and "both")
            self._armedHand = nil
        end
        local dropID = rawget(self, "_dropIntercept")
        if dropID then
            self._dropIntercept = nil
            if type(_G.ClearCursor) == "function" then pcall(_G.ClearCursor) end
            local added = CS.AddSlot(dropID)
            if not added then
                local slots = CS.GetSlots()
                local entry = self._slotIdx and slots[self._slotIdx]
                if entry then ApplySlotAttributes(self, entry) end
            end
            return
        end
        if button == "RightButton" and self._slotIdx then
            local shift, ctrl, alt = KeyDown("IsShiftKeyDown"), KeyDown("IsControlKeyDown"), KeyDown("IsAltKeyDown")
            if shift and not ctrl and not alt then
                st.learnPending = nil
                CS.RemoveSlot(self._slotIdx)
                return
            end
            if alt and not ctrl and not shift then
                st.learnPending = nil
                ux.SetQuickBind(true, false, self._slotIdx)
            end
        end
    end)
    btn.UpdateTooltip = function(self) ux.ShowSlotTip(self) end
    HookOrSet(btn, "OnEnter", function(self) ux.ShowSlotTip(self) end)
    HookOrSet(btn, "OnLeave", function(self) ns.UI.HideTip(self) end)
    return btn
end

local function BuildDropButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(C.DEFAULT_SIZE, C.DEFAULT_SIZE)
    b.bg = ns.UI.Fill(b, "BACKGROUND", ns.UI.SIGNAL.now.line, 0.10)
    b.bg:SetAllPoints()
    b.rim = ns.UI.Border(b, ns.UI.SIGNAL.now.line, 1, "BORDER", 0.9)
    b.plus = ns.UI.Text(b, ns.UI.TYPE.STATUS, ns.UI.SIGNAL.now.text, "+")
    b.plus:SetPoint("CENTER", b, "CENTER", 0, 0)
    local function DropHere(self)
        if S.Locked() or type(_G.GetCursorInfo) ~= "function" then return end
        local ok, kind, itemID = pcall(_G.GetCursorInfo)
        if ok and kind == "item" and Num(itemID) and itemID > 0 then
            if type(_G.ClearCursor) == "function" then pcall(_G.ClearCursor) end
            CS.AddSlot(itemID, nil, self and rawget(self, "_targetRow") or nil)
        end
    end
    b:SetScript("OnReceiveDrag", DropHere)
    b:SetScript("OnClick", DropHere)
    b:SetScript("OnEnter", function(self) ux.ShowDropTip(self) end)
    b:SetScript("OnLeave", function(self) ns.UI.HideTip(self) end)
    b:Hide()
    return b
end

-- Compact in-combat duration formatter without spaces ("45s", "4:30", "41m", "2h") so 36 px icons never clip.
local function NativeDurationFormatter()
    local su = _G.C_StringUtil
    if st.nativeFmtApi == su and st.nativeFmt ~= nil then return st.nativeFmt or nil end
    st.nativeFmtApi, st.nativeFmt = su, false
    if not su then return nil end
    local enum = _G.Enum
    if type(su.CreateNumericRuleFormatter) == "function" then
        local ok, fmt = pcall(su.CreateNumericRuleFormatter)
        local rounding = enum and enum.NumericRuleFormatRounding
        local up = rounding and rounding.Up or 1
        local down = rounding and rounding.Down or 2
        local nearest = rounding and rounding.Nearest or 0
        if ok and fmt and type(fmt.SetBreakpoints) == "function" then
            local okSet = pcall(fmt.SetBreakpoints, fmt, {
                { threshold = 0, step = 1, rounding = up, format = "%ds" },
                {
                    threshold = 60,
                    components = {
                        { div = 60, step = 1, rounding = down },
                        { mod = 60, step = 1, rounding = down },
                    },
                    format = "%d:%02d",
                },
                {
                    threshold = 300,
                    components = { { div = 60, step = 1, rounding = up } },
                    format = "%dm",
                },
                {
                    threshold = 5400,
                    components = { { div = 3600, step = 1, rounding = nearest } },
                    format = "%dh",
                },
            })
            if okSet then
                st.nativeFmt = fmt
                return fmt
            end
        end
    end
    if type(su.CreateSecondsFormatter) == "function" and enum
        and enum.SecondsFormatterAbbreviation and enum.SecondsFormatterInterval
        and enum.SecondsFormatterRounding and enum.SecondsFormatterIntervalWhitespace then
        local ok, fmt = pcall(function()
            local f = su.CreateSecondsFormatter()
            f:SetDefaultAbbreviation(enum.SecondsFormatterAbbreviation.OneLetter)
            f:SetRounding(enum.SecondsFormatterRounding.Truncate)
            f:SetCanRoundUpLastUnit(true)
            f:SetMinInterval(enum.SecondsFormatterInterval.Seconds)
            f:SetDesiredUnitCount(1)
            f:SetStripIntervalWhitespace(enum.SecondsFormatterIntervalWhitespace.StripIgnoreLocale)
            local util = _G.C_CurveUtil
            if util and util.CreateCurve and enum.LuaCurveType then
                local curve = util.CreateCurve()
                curve:SetType(enum.LuaCurveType.Step)
                curve:AddPoint(0, enum.SecondsFormatterInterval.Seconds)
                curve:AddPoint(91, enum.SecondsFormatterInterval.Minutes)
                curve:AddPoint(5401, enum.SecondsFormatterInterval.Hours)
                curve:AddPoint(129601, enum.SecondsFormatterInterval.Days)
                f:SetMaxIntervalCurve(curve)
            end
            return f
        end)
        if ok and fmt then st.nativeFmt = fmt end
    end
    return st.nativeFmt or nil
end

-- Blizzard evaluates the threshold directly on the protected duration.
local function NativeTextOptions(warnAt)
    local opts = {}
    local fmt = NativeDurationFormatter()
    if fmt then opts.textFormatter = fmt end
    local util, enum = _G.C_CurveUtil, _G.Enum
    if warnAt and util and util.CreateColorCurve and enum and enum.LuaCurveType
        and enum.DurationTextBindingProperty and _G.CreateColor then
        local ok, curve = pcall(function()
            local c = util.CreateColorCurve()
            local amber, white = ns.UI.SIGNAL.amber.text, ns.UI.COLOR.white
            c:SetType(enum.LuaCurveType.Step)
            c:AddPoint(0, _G.CreateColor(amber[1], amber[2], amber[3], 1))
            c:AddPoint(warnAt + 0.001, _G.CreateColor(white[1], white[2], white[3], 1))
            return c
        end)
        if ok and curve then
            opts.textColor = { curve = curve, property = enum.DurationTextBindingProperty.RemainingDuration }
        end
    end
    return opts
end

local function BindNativeDuration(b, foot, timeFs, options)
    if timeFs and b.SetDurationText then
        local ok, result = pcall(b.SetDurationText, b, timeFs, options)
        if options.textColor and (not ok or result == false) then
            local plain = options.textFormatter and { textFormatter = options.textFormatter } or {}
            ok, result = pcall(b.SetDurationText, b, timeFs, plain)
        end
        if options.textFormatter and (not ok or result == false) then
            pcall(b.SetDurationText, b, timeFs, {})
        end
    end
    if foot and b.SetDurationBar then
        local dir = _G.Enum and _G.Enum.StatusBarTimerDirection and _G.Enum.StatusBarTimerDirection.RemainingTime
        pcall(b.SetDurationBar, b, foot, dir ~= nil and { direction = dir } or {})
    end
end

local function RefreshClip(wrap)
    if wrap and type(wrap.SetClipsChildren) == "function" then
        pcall(wrap.SetClipsChildren, wrap, false)
        pcall(wrap.SetClipsChildren, wrap, true)
    end
end

local function EnsureNativeSlotAuras(btn, slot, meta)
    if S.Locked() then st.pendingRebuild = true; return end
    local ids, kind, idKey = BuffIdSet(slot.id, slot.mode)
    if not ids or kind == "weapon" then
        ClearNativeSlot(btn)
        return
    end
    local sz = SlotSize() - 2
    local style = BarStyle()
    local dur = (meta and Num(meta.dur) and meta.dur) or (kind == "food" and 900 or 3600)
    local warnAt = SlotChecksHere(slot, st.instKind) and math.min(WarnSecs(), math.floor(dur * 0.5))
    local sig = tostring(slot.id) .. ":" .. idKey .. ":" .. style .. ":" .. sz .. ":" .. tostring(warnAt)
    if rawget(btn, "_nativeSig") == sig then
        st.nativeBuilt[slot.id] = true
        st.nativeFailed[slot.id] = nil
        RefreshClip(btn.nativeMissWrap)
        return
    end
    ClearNativeSlot(btn)
    if S.AurasClosed() then
        st.aurasClosed = true
        return
    end
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then
        st.nativeFailed[slot.id] = tostring(whyA)
        return
    end
    local util = _G.AnchorUtil
    local axis = util and util.FlowLayoutAxis and util.FlowLayoutAxis.Horizontal
    local flow = util and util.FlowDirection
    if not (axis and flow and flow.Right and flow.Down) then
        st.nativeFailed[slot.id] = "noFlow"
        return
    end

    local ok, err = pcall(function()
        -- Both native overlays use the exact same baseline as the plain timer.
        local options = NativeTextOptions(warnAt)
        local baseline = -1 - C.UNDER_H / 2
        local gauge = GaugeHeight(sz + 2, style)
        local rc = CreateFrame("AuraContainer", nil, btn.nativeRunWrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        if rc:SetUnit("player") == false then error("unit refused", 0) end
        rc:SetFlowLayoutAxis(axis)
        rc:SetFlowLayoutAnchorPoint("TOPLEFT")
        rc:SetFlowLayoutGrowthDirection(flow.Right, flow.Down)
        rc:SetSize(sz, sz)
        rc:SetPoint("TOPLEFT", btn.nativeRunWrap, "TOPLEFT", 0, 0)
        local addedR = rc:AddAuraGroup("CS_run_" .. tostring(slot.id) .. "_" .. tostring(btn._slotIdx or 0), "HELPFUL", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = sz, elementHeight = sz, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(sz, sz)
                b:EnableMouse(false)
                local sb
                if gauge > 0 then
                    local rl = ns.UI.SIGNAL.run.line
                    local track = ns.UI.Fill(b, "BACKGROUND", ns.UI.COLOR.key, 1)
                    track:SetPoint("BOTTOMLEFT")
                    track:SetPoint("BOTTOMRIGHT")
                    track:SetHeight(gauge + 1)
                    sb = CreateFrame("StatusBar", nil, b)
                    sb:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
                    sb:SetStatusBarColor(rl[1], rl[2], rl[3], 1)
                    sb:SetPoint("BOTTOMLEFT")
                    sb:SetPoint("BOTTOMRIGHT")
                    sb:SetHeight(gauge)
                end
                local font = style == "bar" and TimerSize(sz + 2) or ns.UI.TYPE.MICRO
                local tfs = ns.UI.Text(b, font, ns.UI.COLOR.white, "", "OUTLINE")
                tfs:SetWordWrap(false)
                if style == "bar" then
                    tfs:SetPoint("CENTER", b, "BOTTOM", 0, baseline)
                else
                    tfs:SetPoint("TOP", b, "TOP", 0, sz <= 26 and -1 or -2)
                end
                BindNativeDuration(b, sb, tfs, options)
            end,
        })
        if addedR == false then error("run group refused", 0) end
        rc:Show()
        btn._runBox = rc

        -- 2. Missing buff native gate: TOP anchored to moving TOPLEFT edge (CombatGuard.lua).
        -- Crisp 1 px ember border only (no red wash, no exclamation badge, no MISS text).
        btn.nativeMissWrap:ClearAllPoints()
        btn.nativeMissWrap:SetPoint("TOPLEFT", btn.inner, "TOPLEFT", 0, 0)
        btn.nativeMissWrap:SetPoint("BOTTOMRIGHT", btn.inner, "BOTTOMRIGHT", 0, 0)
        btn.nativeMissWrap:SetClipsChildren(true)
        local mc = CreateFrame("AuraContainer", nil, btn.nativeMissWrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        if mc:SetUnit("player") == false then error("miss unit refused", 0) end
        mc:SetFlowLayoutAxis(axis)
        mc:SetFlowLayoutAnchorPoint("TOPLEFT")
        mc:SetFlowLayoutGrowthDirection(flow.Right, flow.Down)
        mc:SetSize(1, sz)
        mc:SetPoint("TOPRIGHT", btn.nativeMissWrap, "TOPLEFT", 1, 0)
        local addedM = mc:AddAuraGroup("CS_miss_" .. tostring(slot.id) .. "_" .. tostring(btn._slotIdx or 0), "HELPFUL", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = sz + 1, elementHeight = sz, elementSpacing = -1 },
            initializeFrame = function(b)
                b:SetSize(sz + 1, sz)
                b:SetAlpha(0)
                b:EnableMouse(false)
            end,
        })
        if addedM == false then error("miss group refused", 0) end
        mc:Show()
        local overlay = CreateFrame("Frame", nil, btn.nativeMissWrap, "DisableUntrustedLayoutScriptsTemplate")
        overlay:SetSize(sz, sz)
        overlay:SetPoint("TOP", mc, "TOPLEFT", sz / 2, 0)
        overlay:EnableMouse(false)
        ns.UI.Border(overlay, ns.UI.SIGNAL.miss.line, 1, "OVERLAY", 1)
        overlay:Show()
        btn._missBox = mc
        btn._missOverlay = overlay
        RefreshClip(btn.nativeMissWrap)
    end)

    if ok then
        btn._nativeSig = sig
        st.nativeBuilt[slot.id] = true
        st.nativeFailed[slot.id] = nil
    else
        st.nativeFailed[slot.id] = tostring(err)
    end
end

-- Count native warning slots above specHint already reserved by CombatGuard, Paladin TAUNTS,
-- Hunter CHEETAH/PACK aspect banner, and RaidAssist's raidMana chip (via real S.AnchorPlace geometry).
local function ReservedWarnSlots()
    local cgSlots = 0
    if ns.CombatGuard and ns.CombatGuard.NativeSlotCount then
        local ok, n = pcall(ns.CombatGuard.NativeSlotCount)
        if ok and Num(n) and n > cgSlots then cgSlots = n end
    end
    local slots = cgSlots
    local cls = S.class or ns.PlayerClass()
    local db = Db()
    -- Paladin TAUNTS (Twist.lua:1592-1629) sits directly above CombatGuard's native Paladin slots.
    if cls == "PALADIN" and ns.Twist and ns.Twist.TauntGuardWanted and ns.Twist.TauntGuardWanted() then
        if cgSlots + 1 > slots then slots = cgSlots + 1 end
    end
    -- Hunter CHEETAH ON / PACK ON (Hunter.lua) sits on slot 2 (+32 px), PET LOW on slot 3 (+60 px).
    if cls == "HUNTER" and db.combatWarnings ~= false then
        local lw = S.Talent("loneWolf") == true
        if db.hunterPetLow ~= false and not lw then
            slots = math.max(slots, 3)
        elseif db.hunterAspectWarn ~= false then
            slots = math.max(slots, 2)
        end
    end
    -- RaidAssist mana chip (RaidAssist.lua:161): use real S.AnchorPlace coordinates against specHint.
    local ra = ns.RaidAssist
    local ma = ra and ra.manaAnchor
    local hintA = S.HintAnchor()
    if ma and hintA and S.AnchorPlace and ma.enabled and ma.enabled() then
        local mx, my = S.AnchorPlace(ma)
        local hx, hy = S.AnchorPlace(hintA)
        if Num(mx) and Num(my) and Num(hx) and Num(hy) then
            local manaLeft = mx - (ma.w or 156) / 2
            local hintLeft = hx - (hintA.w or 140) / 2
            if math.abs(manaLeft - hintLeft) < 164 then
                local manaTop = my + (ma.h or C.PILL_H) / 2
                local hintTop = hy + (hintA.h or 80) / 2
                local relTop = manaTop - hintTop
                if relTop > 0 and relTop <= 240 then
                    local need = math.ceil(relTop / (C.PILL_H + C.PILL_GAP))
                    if need > slots then slots = need end
                end
            end
        end
    end
    return slots
end

-- Native in-combat missing warning pills chained into S.WarnStack above specHint.TOPLEFT:
-- satisfied buffs and inactive slots collapse natively to 0 px in combat with zero gap above S.Hint.
PlaceWarnHost = function()
    if S.Locked() then return end
    S.PlaceWarnStack()
    if not ui.warnHost then return end
    local stackRoot = S.WarnStackRoot()
    ui.warnHost:ClearAllPoints()
    if stackRoot then
        ui.warnHost:SetScale(1)
        ui.warnHost:SetPoint("TOPLEFT", stackRoot, "TOPLEFT", 0, 0)
    else
        local hintA = S.HintAnchor()
        local hintF = hintA and S.AnchorFrame(hintA)
        local sc = (hintA and S.AnchorScale(hintA)) or ns.WarningScale()
        ui.warnHost:SetScale(sc)
        if hintF then
            ui.warnHost:SetPoint("TOPLEFT", hintF, "TOPLEFT", 0, 0)
        else
            ui.warnHost:SetPoint("CENTER", UIParent, "CENTER", 343, -67)
        end
    end
    S.RelinkWarnStack()
    for _, p in pairs(ui.warnPills) do RefreshClip(p.wrap) end
end
S.OnHintAnchorMove(PlaceWarnHost)
if ns.RaidAssist and ns.RaidAssist.manaAnchor then
    local ma = ns.RaidAssist.manaAnchor
    local prevManaMove = ma.OnMove
    ma.OnMove = function()
        if prevManaMove then prevManaMove() end
        PlaceWarnHost()
    end
end
CS.PlaceWarnHost = PlaceWarnHost
CS.ReservedWarnSlots = ReservedWarnSlots

local function MeasurePillWidth(word, tex)
    local base = 156
    if ui.measure and ui.measure.SetNotice then
        local nw = ui.measure:SetNotice(word, nil, "miss", tex)
        local okW, sw = pcall(ui.measure.text.GetStringWidth, ui.measure.text)
        if okW and Plain(sw) and type(sw) == "number" and sw > 0 and Num(nw) and nw > base then
            return math.ceil(nw)
        elseif Num(nw) and nw > base then
            return math.ceil(nw)
        end
    end
    -- Conservative width estimate when FontString width isn't populated yet (e.g. headless harness).
    local est = (#word * 9) + 46
    return est > base and est or base
end

local function EnsureNativeWarnPill(slot, pillIdx)
    if S.Locked() then st.pendingRebuild = true; return end
    local ids, kind, idKey = BuffIdSet(slot.id, slot.mode)
    if not ids or kind == "weapon" then return end
    if S.AurasClosed() then st.aurasClosed = true; return end
    local stackRoot = S.WarnStackRoot()
    if not ui.warnHost then
        ui.warnHost = CreateFrame("Frame", "HIVECombatConsWarnHost", stackRoot or UIParent)
        ui.warnHost:SetSize(1, 1)
        ui.warnHost:SetFrameStrata("MEDIUM")
        ui.warnHost:Show()
        ui.warnHost:SetAlpha(0)
        local meas = ns.UI.Notice(ui.warnHost, { pop = false })
        meas:Hide()
        ui.measure = meas
        PlaceWarnHost()
    end
    local step = S.WARN_STEP or (C.PILL_H + C.PILL_GAP)
    local elemH = step + 1
    local word = "NO " .. ShortWord(slot.id)
    local tex = S.ItemTexture and S.ItemTexture(slot.id) or nil
    local pillW = MeasurePillWidth(word, tex)
    local nodeKey = "cons_" .. tostring(slot.id)
    local existing = ui.warnPills[slot.id]
    if existing and existing.idKey == idKey and existing.pillW == pillW then
        if existing.notice then
            existing.notice:SetNotice(word, nil, "miss", tex)
        end
        S.RegisterWarnNode(nodeKey, {
            order = 50 + pillIdx,
            mode = "missing",
            container = existing.box,
            clip = existing.wrap,
            pill = existing.pill,
            active = true,
            deferRelink = true,
        })
        RefreshClip(existing.wrap)
        return
    elseif existing then
        S.UnregisterWarnNode(nodeKey, true)
        S.Visible(existing.wrap, false)
        if existing.box then pcall(function() existing.box:Hide() end) end
        pcall(function() existing.wrap:Hide() end)
        ui.warnPills[slot.id] = nil
    end

    local okA = S.EnsureAuraContainer()
    if not okA then return end
    local util = _G.AnchorUtil
    local axis = util and util.FlowLayoutAxis and util.FlowLayoutAxis.Horizontal
    local flow = util and util.FlowDirection
    if not (axis and flow and flow.Right and flow.Down) then return end

    pcall(function()
        local wrap = CreateFrame("Frame", nil, ui.warnHost, "DisableUntrustedLayoutScriptsTemplate")
        wrap:SetSize(pillW, C.PILL_H)
        wrap:SetClipsChildren(true)
        wrap:EnableMouse(false)
        wrap:Show()
        wrap:SetAlpha(0)
        local slideW = math.max(pillW + 24, 240)
        local c = CreateFrame("AuraContainer", nil, ui.warnHost, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        if c:SetUnit("player") == false then error("unit refused", 0) end
        c:SetFlowLayoutAxis(axis)
        c:SetFlowLayoutAnchorPoint("TOPLEFT")
        c:SetFlowLayoutGrowthDirection(flow.Right, flow.Down)
        c:SetSize(1, 1)
        local added = c:AddAuraGroup("CS_pill_" .. tostring(slot.id), "HELPFUL", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = slideW, elementHeight = elemH, elementSpacing = -1 },
            initializeFrame = function(b)
                b:SetSize(slideW, elemH)
                b:SetAlpha(0)
                b:EnableMouse(false)
            end,
        })
        if added == false then error("pill group refused", 0) end
        c:Show()
        local pill = CreateFrame("Frame", nil, wrap, "DisableUntrustedLayoutScriptsTemplate")
        pill:SetSize(pillW, C.PILL_H)
        local n = ns.UI.Notice(pill)
        n:SetAllPoints(pill)
        n:SetNotice(word, nil, "miss", tex)
        pill:Show()
        RefreshClip(wrap)
        ui.warnPills[slot.id] = { wrap = wrap, box = c, pill = pill, notice = n, id = slot.id, idKey = idKey, pillW = pillW }
        S.RegisterWarnNode(nodeKey, {
            order = 50 + pillIdx,
            mode = "missing",
            container = c,
            clip = wrap,
            pill = pill,
            active = true,
            deferRelink = true,
        })
    end)
end

local function PlaceRect(tex, parent, x, y, w, h)
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    tex:SetSize(w, h)
end

-- Stepped obsidian backdrop hugging up to 3 active button bands with opaque key backing
-- (matching UI.Slab's 0.88 ink over 1.0 black key), zero overlap between bands, and a
-- continuous 1 px outer key border (plus top hairline rule on exposed top edges).
-- Pre-allocated once so RebuildBar / Sample.Refresh allocate nothing and toggling
-- consumableBg during combat only flips :SetShown() on non-secure textures.
function ux.BuildSteppedBand(parent)
    local COL = ns.UI.COLOR
    local band = { parent = parent, rows = {}, joins = {}, shown = false, rowCount = 0 }
    for r = 1, 3 do
        local row = {
            back = ns.UI.Fill(parent, "BACKGROUND", COL.key, 1, 0),
            ink = ns.UI.Fill(parent, "BACKGROUND", COL.ink, ns.UI.INK_ALPHA.band, 1),
            left = ns.UI.Fill(parent, "BACKGROUND", COL.key, 1, 2),
            right = ns.UI.Fill(parent, "BACKGROUND", COL.key, 1, 2),
            top = ns.UI.Fill(parent, "BACKGROUND", COL.key, 1, 2),
            bot = ns.UI.Fill(parent, "BACKGROUND", COL.key, 1, 2),
            rule = ns.UI.Fill(parent, "BACKGROUND", COL.rule, 1, 3),
            active = false,
            hasTop = false,
            hasBot = false,
            hasRule = false,
        }
        row.back:Hide(); row.ink:Hide(); row.left:Hide(); row.right:Hide()
        row.top:Hide(); row.bot:Hide(); row.rule:Hide()
        band.rows[r] = row
    end
    for j = 1, 2 do
        local join = {
            capL = ns.UI.Fill(parent, "BACKGROUND", COL.key, 1, 2),
            capR = ns.UI.Fill(parent, "BACKGROUND", COL.key, 1, 2),
            ruleL = ns.UI.Fill(parent, "BACKGROUND", COL.rule, 1, 3),
            ruleR = ns.UI.Fill(parent, "BACKGROUND", COL.rule, 1, 3),
            hasCapL = false,
            hasCapR = false,
            hasRuleL = false,
            hasRuleR = false,
        }
        join.capL:Hide(); join.capR:Hide(); join.ruleL:Hide(); join.ruleR:Hide()
        band.joins[j] = join
    end

    function band:SetShown(vis)
        local on = vis == true
        self.shown = on
        for r = 1, 3 do
            local row = self.rows[r]
            local act = on and row.active
            row.back:SetShown(act)
            row.ink:SetShown(act)
            row.left:SetShown(act)
            row.right:SetShown(act)
            row.top:SetShown(act and row.hasTop)
            row.bot:SetShown(act and row.hasBot)
            row.rule:SetShown(act and row.hasRule)
        end
        for j = 1, 2 do
            local join = self.joins[j]
            join.capL:SetShown(on and join.hasCapL)
            join.capR:SetShown(on and join.hasCapR)
            join.ruleL:SetShown(on and join.hasRuleL)
            join.ruleR:SetShown(on and join.hasRuleR)
        end
    end

    function band:Layout(rowRects, vis, pad)
        local p = pad or C.PAD
        local n = rowRects and math.min(#rowRects, 3) or 0
        self.rowCount = n
        local host = self.parent
        local Ls, Rs, Ts, Bs = {}, {}, {}, {}
        for r = 1, n do
            local rr = rowRects[r]
            Ls[r] = rr.xLeft - p
            Rs[r] = rr.xRight + p
        end
        if n > 0 then
            Ts[1] = rowRects[1].yTop - p
            Bs[n] = rowRects[n].yBot + p
            for r = 1, n - 1 do
                local Lu, Ru, Ll, Rl = Ls[r], Rs[r], Ls[r + 1], Rs[r + 1]
                local yBot, yTop = rowRects[r].yBot, rowRects[r + 1].yTop
                local ySplit
                if Lu <= Ll and Ru >= Rl and (Lu < Ll or Ru > Rl) then
                    ySplit = math.min(yBot + p, yTop)
                elseif Ll <= Lu and Rl >= Ru and (Ll < Lu or Rl > Ru) then
                    ySplit = math.max(yTop - p, yBot)
                else
                    ySplit = math.floor((yBot + yTop) / 2)
                end
                Bs[r] = ySplit
                Ts[r + 1] = ySplit
            end
        end

        for r = 1, 3 do
            local row = self.rows[r]
            if r <= n and (Rs[r] - Ls[r]) >= 2 and (Bs[r] - Ts[r]) >= 2 then
                local Lr, Rr, Tr, Br = Ls[r], Rs[r], Ts[r], Bs[r]
                local rw, rh = Rr - Lr, Br - Tr
                local iy = (r == 1) and (Tr + 1) or Tr
                local ib = (r == n) and (Br - 1) or Br
                local ih = math.max(1, ib - iy)
                PlaceRect(row.back, host, Lr + 1, iy, rw - 2, ih)
                PlaceRect(row.ink, host, Lr + 1, iy, rw - 2, ih)
                PlaceRect(row.left, host, Lr, Tr, 1, rh)
                PlaceRect(row.right, host, Rr - 1, Tr, 1, rh)
                row.active = true
                row.hasTop = (r == 1)
                row.hasBot = (r == n)
                row.hasRule = (r == 1) and (rw > 2)
                if row.hasTop then PlaceRect(row.top, host, Lr, Tr, rw, 1) end
                if row.hasBot then PlaceRect(row.bot, host, Lr, Br - 1, rw, 1) end
                if row.hasRule then PlaceRect(row.rule, host, Lr + 1, Tr + 1, rw - 2, 1) end
            else
                row.active, row.hasTop, row.hasBot, row.hasRule = false, false, false, false
            end
        end

        for j = 1, 2 do
            local join = self.joins[j]
            join.hasCapL, join.hasCapR, join.hasRuleL, join.hasRuleR = false, false, false, false
            if j < n and self.rows[j].active and self.rows[j + 1].active then
                local Lu, Ru, Ll, Rl = Ls[j], Rs[j], Ls[j + 1], Rs[j + 1]
                local yMid = Bs[j]
                if Ru <= Ll or Rl <= Lu then
                    PlaceRect(join.capL, host, Lu, yMid - 1, Ru - Lu, 1)
                    PlaceRect(join.capR, host, Ll, yMid, Rl - Ll, 1)
                    join.hasCapL, join.hasCapR = true, true
                    if (Rl - Ll) > 2 then
                        PlaceRect(join.ruleR, host, Ll + 1, yMid + 1, (Rl - Ll) - 2, 1)
                        join.hasRuleR = true
                    end
                else
                    if Lu < Ll then
                        PlaceRect(join.capL, host, Lu, yMid - 1, (Ll - Lu) + 1, 1)
                        join.hasCapL = true
                    elseif Ll < Lu then
                        PlaceRect(join.capL, host, Ll, yMid, (Lu - Ll) + 1, 1)
                        join.hasCapL = true
                        if (Lu - Ll) > 1 then
                            PlaceRect(join.ruleL, host, Ll + 1, yMid + 1, (Lu - Ll) - 1, 1)
                            join.hasRuleL = true
                        end
                    end
                    if Ru > Rl then
                        PlaceRect(join.capR, host, Rl - 1, yMid - 1, (Ru - Rl) + 1, 1)
                        join.hasCapR = true
                    elseif Rl > Ru then
                        PlaceRect(join.capR, host, Ru - 1, yMid, (Rl - Ru) + 1, 1)
                        join.hasCapR = true
                        if (Rl - Ru) > 1 then
                            PlaceRect(join.ruleR, host, Ru, yMid + 1, (Rl - Ru) - 1, 1)
                            join.hasRuleR = true
                        end
                    end
                end
            end
        end

        self:SetShown(vis)
    end

    return band
end
CS.BuildSteppedBand = ux.BuildSteppedBand

local function EnsureBar()
    if ui.bar then return ui.bar end
    local af = S.AnchorFrame(anchor)
    ui.bar = CreateFrame("Frame", "HIVECombatConsBar", af)
    ui.bar:SetPoint("TOPLEFT", af, "TOPLEFT", 0, 0)
    ui.band = ux.BuildSteppedBand(ui.bar)
    ui.dropBtn = BuildDropButton(ui.bar)
    ns.UI.WatchScale(function()
        if Enabled() and Db().layoutV3 then
            RebuildBar()
        end
    end)
    return ui.bar
end

local function ScheduleOocRetry()
    if st.retryScheduled or S.Locked() or not Enabled() then return end
    if st.retryCount >= C.RETRY_FAST + C.RETRY_SLOW then return end
    st.retryScheduled = true
    st.retryCount = st.retryCount + 1
    local delay = st.retryCount <= C.RETRY_FAST and C.RETRY_FAST_DELAY or C.RETRY_SLOW_DELAY
    ns.After(delay, function()
        st.retryScheduled = false
        if not Enabled() or S.Locked() then return end
        st.aurasClosed = false
        RebuildBar()
        UpdateAll()
    end)
end

local function ApplySlotBindings(slots)
    if S.Locked() then st.pendingRebuild = true; return end
    local clearFn = _G.ClearOverrideBindings
    local setFn = _G.SetOverrideBindingClick
    if ui.bindOwner and type(clearFn) == "function" then
        pcall(clearFn, ui.bindOwner)
    end
    -- Pause override bindings while Quick Keybind Mode is open so pressing an already-bound key rebinds instead of using the item.
    if st.quickBind then return end
    local show = slots and #slots > 0 and BarVisibleInContext(InstanceKind(), #slots)
    if not (Enabled() and show and type(setFn) == "function") then return end
    local anyKey = false
    for i = 1, #slots do
        if slots[i] and slots[i].key then anyKey = true; break end
    end
    if not anyKey then return end
    if not ui.bindOwner then
        ui.bindOwner = CreateFrame("Frame", "HIVECombatConsBindOwner", UIParent)
    end
    for i = 1, #slots do
        local s = slots[i]
        if s and s.key and ui.slots[i] then
            pcall(setFn, ui.bindOwner, true, s.key, "HIVECombatConsSlot" .. i, "LeftButton")
        end
    end
end
CS.ApplySlotBindings = ApplySlotBindings

-- ---------------------------------------------------------------------------------------------
-- Dynamic bar drag-and-drop (up/down/left/right, new rows & empty-row collapse) & Quick Keybind
-- ---------------------------------------------------------------------------------------------
function ux.ResolveDragTarget(lx, ly, srcIdx)
    local info = st.layoutInfo
    if not (info and srcIdx) then return nil end
    local slots = CS.GetSlots()
    if #slots <= 1 then return nil end
    local sz, cellH, barW, barH = info.sz, info.cellH, info.barW, info.barH
    local marginX, marginY = sz + 32, cellH + 32
    if lx < -marginX or lx > barW + marginX or ly < -marginY or ly > barH + marginY then
        return nil
    end

    -- A long automatic single row or column wraps at the screen boundary.
    -- The indicator still inserts in the single, saved slot sequence.
    if info.flow or info.layout == "col" then
        local vertical = info.layout == "col"
        local tops, limit, step = info.rowTops, info.flow or #slots, sz + C.GAP
        local run, i = 0, 0
        if vertical then
            run = math.floor((lx - C.PAD + C.GAP / 2) / step)
        else
            while run + 2 < #tops and ly >= tops[run + 2] - C.GAP / 2 do run = run + 1 end
        end
        run = math.max(0, math.min(math.floor((#slots - 1) / limit), run))
        local first = run * limit
        local n = math.min(#slots - first, limit)
        if vertical then
            while i < n and ly >= (tops[i + 1] + tops[i + 2] - C.GAP) / 2 do i = i + 1 end
            return { kind = "col", insertCol = first + i + 1, indKind = "hline",
                x = C.PAD + run * step, y = tops[i + 1] - 3, w = sz, h = 2 }
        end
        i = math.floor((lx - C.PAD + C.GAP / 2) / step + 0.5)
        i = math.max(0, math.min(n, i))
        return { kind = "row", insertCol = first + i + 1, indKind = "vline",
            x = C.PAD + i * step - 3, y = tops[run + 1], w = 2, h = tops[run + 2] - tops[run + 1] - C.GAP }
    end

    local visRows = info.visRows
    if not (visRows and #visRows > 0) then return nil end

    if info.maxR <= 1 then
        local vr = visRows[1]
        local items = vr.items
        if not (items and #items > 0) then return nil end
        local pos = #items + 1
        for k = 1, #items do
            if lx < (items[k].xLeft + items[k].xRight) / 2 then pos = k; break end
        end
        local indX
        if pos == 1 then
            indX = items[1].xLeft - 2
        elseif pos > #items then
            indX = items[#items].xRight + 1
        else
            indX = math.floor((items[pos - 1].xRight + items[pos].xLeft) / 2) - 1
        end
        return { kind = "row", insertCol = pos, indKind = "vline", x = indX, y = vr.yTop, w = 2, h = vr.yBot - vr.yTop }
    end

    -- Multi-row dynamic drag (grid2 / grid3): allow spawning a new row above/below whenever < maxR rows remain.
    local otherRows = 0
    for r = 1, #visRows do
        local items = visRows[r].items
        for k = 1, #items do
            if items[k].slotIdx ~= srcIdx then otherRows = otherRows + 1; break end
        end
    end
    local canAddRow = otherRows < info.maxR
    local ghostX = C.PAD
    if info.align == "center" then
        ghostX = math.floor((barW - sz) / 2)
    elseif info.align == "right" then
        ghostX = barW - C.PAD - sz
    end
    if canAddRow and ly > barH - 2 then
        local nextR = otherRows + 1
        return {
            kind = "new_below", targetRow = nextR,
            indKind = "rowbox", x = ghostX, y = barH + 2, w = sz, h = sz, label = "R" .. tostring(nextR),
        }
    end
    if canAddRow and ly < 2 then
        return {
            kind = "new_above", targetRow = 1,
            indKind = "rowbox", x = ghostX, y = -(sz + 2), w = sz, h = sz, label = "R1",
        }
    end

    local vr = visRows[1]
    local bestDist = math.huge
    for r = 1, #visRows do
        local row = visRows[r]
        local mid = (row.yTop + row.yBot) / 2
        local dist = math.abs(ly - mid)
        if dist < bestDist then bestDist = dist; vr = row end
    end
    local items = vr.items
    if not (items and #items > 0) then return nil end
    local pos = #items + 1
    for k = 1, #items do
        if lx < (items[k].xLeft + items[k].xRight) / 2 then pos = k; break end
    end
    local indX
    if pos == 1 then
        indX = items[1].xLeft - 2
    elseif pos > #items then
        indX = items[#items].xRight + 1
    else
        indX = math.floor((items[pos - 1].xRight + items[pos].xLeft) / 2) - 1
    end
    return {
        kind = "row_pos", targetRow = vr.rowNum, insertCol = pos,
        indKind = "vline", x = indX, y = vr.yTop, w = 2, h = vr.yBot - vr.yTop,
    }
end
CS.ResolveDragTarget = ux.ResolveDragTarget

function ux.EnsureDragUI()
    if not ui.bar then return end
    local SIG, COL = ns.UI.SIGNAL, ns.UI.COLOR
    if not ui.dragLine then
        local ln = CreateFrame("Frame", nil, ui.bar)
        ln:SetFrameStrata("DIALOG")
        ln:SetFrameLevel(ui.bar:GetFrameLevel() + 40)
        ln.tex = ns.UI.Fill(ln, "OVERLAY", SIG.now.line, 1)
        ln.tex:SetAllPoints()
        ln:EnableMouse(false)
        ln:Hide()
        ui.dragLine = ln
    end
    if not ui.dragRowBox then
        local rb = CreateFrame("Frame", nil, ui.bar)
        rb:SetFrameStrata("DIALOG")
        rb:SetFrameLevel(ui.bar:GetFrameLevel() + 40)
        rb.bg = ns.UI.Fill(rb, "BACKGROUND", SIG.now.line, 0.16)
        rb.bg:SetAllPoints()
        rb.rim = ns.UI.Border(rb, SIG.now.line, 1, "OVERLAY", 1)
        rb.label = ns.UI.Text(rb, ns.UI.TYPE.MICRO, SIG.now.text, "R2", "OUTLINE")
        rb.label:SetPoint("CENTER", rb, "CENTER", 0, 0)
        rb:EnableMouse(false)
        rb:Hide()
        ui.dragRowBox = rb
    end
    if not ui.dragGhost then
        local g = CreateFrame("Frame", nil, UIParent)
        g:SetSize(32, 32)
        g:SetFrameStrata("TOOLTIP")
        g.bg = ns.UI.Fill(g, "BACKGROUND", COL.ink, 0.92)
        g.bg:SetAllPoints()
        g.icon = g:CreateTexture(nil, "ARTWORK")
        g.icon:SetPoint("TOPLEFT", g, "TOPLEFT", 1, -1)
        g.icon:SetPoint("BOTTOMRIGHT", g, "BOTTOMRIGHT", -1, 1)
        g.icon:SetTexCoord(0.12, 0.88, 0.12, 0.88)
        g.rim = ns.UI.Border(g, SIG.now.line, 1, "OVERLAY", 1)
        g:EnableMouse(false)
        g:Hide()
        ui.dragGhost = g
    end
    if not ui.dragDriver then
        local drv = CreateFrame("Frame", nil, UIParent)
        drv:Hide()
        drv:SetScript("OnUpdate", function()
            if not st.dragSlotIdx or S.Locked() or not ui.bar then ux.CancelDrag(); return end
            if type(_G.GetCursorPosition) ~= "function" then return end
            local okP, cx, cy = pcall(_G.GetCursorPosition)
            if not (okP and Num(cx) and Num(cy)) then return end
            local uiSc = (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
            if not (Num(uiSc) and uiSc > 0) then uiSc = 1 end
            if ui.dragGhost then
                ui.dragGhost:ClearAllPoints()
                ui.dragGhost:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx / uiSc, cy / uiSc)
            end
            local bSc = (ui.bar.GetEffectiveScale and ui.bar:GetEffectiveScale()) or uiSc
            if not (Num(bSc) and bSc > 0) then bSc = 1 end
            local left = ui.bar.GetLeft and ui.bar:GetLeft()
            local top = ui.bar.GetTop and ui.bar:GetTop()
            if not (Num(left) and Num(top)) then return end
            local lx = (cx / bSc) - left
            local ly = top - (cy / bSc)
            local tgt = ux.ResolveDragTarget(lx, ly, st.dragSlotIdx)
            st.dragTarget = tgt
            if not tgt then
                if ui.dragLine then ui.dragLine:Hide() end
                if ui.dragRowBox then ui.dragRowBox:Hide() end
                return
            end
            if tgt.indKind == "rowbox" then
                if ui.dragLine then ui.dragLine:Hide() end
                if ui.dragRowBox then
                    ui.dragRowBox:SetSize(tgt.w, tgt.h)
                    ui.dragRowBox:ClearAllPoints()
                    ui.dragRowBox:SetPoint("TOPLEFT", ui.bar, "TOPLEFT", tgt.x, -tgt.y)
                    ui.dragRowBox.label:SetText(tgt.label or "R2")
                    ui.dragRowBox:Show()
                end
            else
                if ui.dragRowBox then ui.dragRowBox:Hide() end
                if ui.dragLine then
                    ui.dragLine:SetSize(tgt.w, tgt.h)
                    ui.dragLine:ClearAllPoints()
                    ui.dragLine:SetPoint("TOPLEFT", ui.bar, "TOPLEFT", tgt.x, -tgt.y)
                    ui.dragLine:Show()
                end
            end
        end)
        ui.dragDriver = drv
    end
end

function ux.CancelDrag()
    local prev = st.dragSlotIdx
    st.dragSlotIdx = nil
    st.dragTarget = nil
    if prev and ui.slots[prev] then ui.slots[prev]:SetAlpha(1) end
    if ui.dragDriver then ui.dragDriver:Hide() end
    if ui.dragGhost then ui.dragGhost:Hide() end
    if ui.dragLine then ui.dragLine:Hide() end
    if ui.dragRowBox then ui.dragRowBox:Hide() end
end

function ux.StartDrag(slotIdx)
    if S.Locked() or st.quickBind or not slotIdx then return end
    local slots = CS.GetSlots()
    if #slots <= 1 or not slots[slotIdx] then return end
    ux.CancelDrag()
    ux.EnsureDragUI()
    st.dragSlotIdx = slotIdx
    if ui.slots[slotIdx] then ui.slots[slotIdx]:SetAlpha(0.45) end
    if ui.dragGhost then
        local _, tex = ReadItemNameAndIcon(slots[slotIdx].id)
        ui.dragGhost.icon:SetTexture(tex)
        ui.dragGhost:Show()
    end
    if ui.dragDriver then ui.dragDriver:Show() end
end

function ux.FinishDrag()
    local srcIdx = st.dragSlotIdx
    local tgt = st.dragTarget
    ux.CancelDrag()
    if not srcIdx or S.Locked() then return end
    if tgt then
        CS.MoveSlotToRowPos(srcIdx, tgt.kind, tgt.targetRow, tgt.insertCol)
        return
    end
    -- Fallback when cursor coordinates aren't available (e.g. headless test harnesses using IsMouseOver).
    for j = 1, #ui.slots do
        local targetBtn = ui.slots[j]
        if targetBtn and targetBtn._slotIdx and targetBtn:IsShown()
            and targetBtn.IsMouseOver and targetBtn:IsMouseOver() then
            if targetBtn._slotIdx ~= srcIdx then
                CS.MoveSlotTo(srcIdx, targetBtn._slotIdx)
            end
            return
        end
    end
end

function ux.SetKbBannerStatus(msg, col)
    if not (ui.kbBanner and ui.kbBanner.sub) then return end
    ui.kbBanner.sub:SetText(msg or L.CONS_KB_HINT)
    ns.UI.Tint(ui.kbBanner.sub, col or ns.UI.COLOR.dim)
end

do
    ---@secret-guard v accessible
    local function PublicTableOrNil(v)
        return Plain(v) and (v == nil or (type(v) == "table"
            and (not _G.issecrettable or not _G.issecrettable(v))
            and (not _G.canaccesstable or _G.canaccesstable(v))))
    end

    local german = GetLocale() == "deDE"

    local function PluralForm(numStr, spec)
        local a, b, c = spec:match("^([^:]*):([^:]*):([^:]*)$")
        if not a then
            a, b = spec:match("^([^:]*):([^:]*)$")
        end
        if not a then return nil end
        if c then
            local n = numStr and tonumber((numStr:gsub("[^%d%.]", "")))
            if n and n == math.floor(n) then
                local m10, m100 = n % 10, n % 100
                if m10 == 1 and m100 ~= 11 then return a end
                if m10 >= 2 and m10 <= 4 and (m100 < 12 or m100 > 14) then return b end
            end
            return c
        end
        return (numStr == "1") and a or b
    end

    local function ResolvePlurals(text)
        if not text:find("|4", 1, true) then return text end
        local pos = 1
        while true do
            local s, e, spec = text:find("|4([^|;]+);", pos)
            if not s then break end
            local lastNum
            for n in text:sub(1, s - 1):gmatch("%d[%d%.,]*") do lastNum = n end
            local word = PluralForm(lastNum, spec)
            if not word then break end
            text = text:sub(1, s - 1) .. word .. text:sub(e + 1)
            pos = s + #word
        end
        return text
    end

    local function EffectText(text, requirePrefix)
        if not Str(text) then return nil end
        local strip = _G.C_StringUtil and _G.C_StringUtil.StripHyperlinks
        if strip and text:find("|H", 1, true) then
            text = strip(text)
            if not Str(text) then return nil end
        end
        -- Localized item lines can carry inline atlases, named colors and WoW plural escapes
        -- (e.g. "1 |4hour:hrs;" / "1 |4Stunde:Stunden;" on >= 1 h elixirs, flasks and Zanzas).
        text = text:gsub("|n", " "):gsub("|T.-|t", " "):gsub("|A.-|a", " ")
        text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", "")
        text = ResolvePlurals(text)
        if text:find("|", 1, true) then return nil end
        text = text:gsub("%s+", " "):match("^ *(.-) *$")
        local use = text:match("^Use: *(.*)") or text:match("^Benutzen: *(.*)")
        if requirePrefix and not use then return nil end
        text = use or text
        return text ~= "" and text or nil
    end

    local function CompactEffect(text)
        -- Match the complete food clause. Several dishes share one Well Fed
        -- aura but the values come from the individual item's use spell.
        local bonus, time = text:match("[Ww]ell [Ff]ed and gain (%d.-) for (%d[%d%.,]* %a+)")
        if not bonus then
            time, bonus = text:match("satt und erhaltet (%d[%d%.,]* %a+%.?) lang (%d.-)%.")
        end
        if bonus and time then
            bonus = bonus:gsub(" Punkt%(e%) ", " "):gsub(" Punkte ", " ")
            return "+" .. bonus .. " · " .. time
        end
        -- Some fruit and drinks put the bonus after the seating instruction.
        local stat, value, span = text:match("Must remain seated while %a+%. Also increases your (%a+) by (%d+) for (%d[%d%.,]* %a+)")
        if not stat then
            stat, value, span = text:match("Ihr müsst beim %a+ sitzen bleiben%. Erhöht (%S+) auch um (%d+) Punkt%(e%) für (%d[%d%.,]* %a+%.?)")
        end
        if stat then return "+" .. value .. " " .. stat .. " · " .. span end

        -- Keep the live duration and the distinction between a fixed stat and
        -- a damage cap. The base data and hotfixes can use different times.
        local school, amount, duration = text:match("^Increases spell (%a+) damage by up to (%d+) for (%d[%d%.,]* %a+)%.?$")
        if school then return "Up to " .. amount .. " " .. school:gsub("^%l", string.upper) .. " damage · " .. duration end
        duration, amount = text:match("^Erhöht den Heiligzauberschaden (.-) lang um bis zu (%d+)%.?$")
        if amount then return "Bis zu " .. amount .. " Heiligschaden · " .. duration end
        school, duration, amount = text:match("^Erhöht die Schadenswirkung von (%S+)zaubern (.-) lang um bis zu (%d+)%.?$")
        if amount then return "Bis zu " .. amount .. " " .. school .. "schaden · " .. duration end

        -- Drop shared instructions only. Keep both benefits and costs of
        -- multi-effect items, e.g. health spent to gain mana from a rune.
        text = text:gsub(" You can only have the effect of one flask at a time%.", "")
            :gsub(" You can only have the effect of one Zanza potion at a time%.", "")
            :gsub(" Es kann immer nur der Effekt von jeweils einem Fläschchen aktiv sein%.", "")
            :gsub(" Es kann immer nur der Effekt von jeweils einem Zanzatrank aktiv sein%.", "")
            :gsub(" This effect persists through death%.", ""):gsub(" Dieser Effekt hält über den Tod hinaus an%.", "")
            :gsub(" Must remain seated while %a+%.", ""):gsub(" Ihr müsst beim %a+ sitzen bleiben%.", "")
        return text
    end

    -- A protected result ends the lookup. Only absent public data permits
    -- trying another source. Never inspect a tooltip frame or tracked aura.
    local function TooltipEffect(get, id)
        if not get then return nil end
        local data = get(id)
        if not PublicTableOrNil(data) then return nil, true end
        local lines = data and data.lines
        if not PublicTableOrNil(lines) then return nil, true end
        if not lines then return nil end
        local types = _G.Enum and _G.Enum.TooltipDataLineType
        local onUse = (types and types.ItemSpellTriggerOnUse) or 44
        local description = (types and types.SpellDescription) or 34
        for i = 1, #lines do
            local line = lines[i]
            if not PublicTableOrNil(line) or not line or not Plain(line.type) then return nil, true end
            local typed = line.type == onUse or line.type == description
            if typed or line.type == 0 or line.type == nil then
                if not Plain(line.leftText) then return nil, true end
                local text = EffectText(line.leftText, not typed)
                if text then return text end
            end
        end
    end

    local requestedSpell
    local function ReadEffect(id)
        local tips, spells = _G.C_TooltipInfo, _G.C_Spell
        local text, blocked = TooltipEffect(tips and tips.GetItemByID, id)
        if blocked then return nil end
        if text then return CompactEffect(text) end

        local spellID, _, hidden = ReadItemSpell(id)
        if hidden then return nil end
        spellID = spellID or Data.UseSpell(id)
        if spellID then
            if spells and spells.GetSpellDescription then
                local desc = spells.GetSpellDescription(spellID)
                if not Plain(desc) then return nil end
                text = EffectText(desc)
            end
            if not text then
                text, blocked = TooltipEffect(tips and tips.GetSpellByID, spellID)
                if blocked then return nil end
            end
            if text then return CompactEffect(text) end
            if requestedSpell ~= spellID and spells and spells.RequestLoadSpellData then
                requestedSpell = spellID
                pcall(spells.RequestLoadSpellData, spellID)
            end
        end
        if spellID and spellID == Data.UseSpell(id) then return Data.EffectFallback(id, german), true end
        return nil, true
    end

    -- Only one tooltip is active. Check sparse data at most once per second,
    -- even when a catalog bonus is already visible while the spell loads.
    local itemID, effect, retryAt
    function ux.SlotEffect(id, entering, needsName)
        local first = entering or itemID ~= id
        if first or (retryAt and ns.Now() >= retryAt) then
            if first then requestedSpell = nil end
            local ok, text, retry = pcall(ReadEffect, id)
            itemID, effect = id, ok and text or nil
            retryAt = (not ok or retry or not effect) and ns.Now() + 1 or nil
            -- One request covers both a missing name and a missing effect.
            if first and (retry or needsName) and _G.C_Item and _G.C_Item.RequestLoadItemDataByID then
                local had = next(needItemInfo) ~= nil
                needItemInfo[id] = true
                if not had then
                    if S.Locked() then
                        S._evDirty = true
                        st.pendingItemInfoEvent = true
                    elseif S.RegisterWanted then
                        S.RegisterWanted()
                    end
                end
                pcall(_G.C_Item.RequestLoadItemDataByID, id)
            end
        end
        return effect
    end
end

-- Options may show items from another spec. Share only the public item effect,
-- never the active bar's key, action, cooldown or aura state.
CS.ItemEffect = ux.SlotEffect

function ux.ShowSlotTip(btn)
    local id = btn and btn._itemID
    if not Num(id) then return end
    local entry = btn._slotIdx and ux.BarSlots()[btn._slotIdx]
    local lines = {}
    if st.counts[id] == 0 then
        lines[1] = { L.CONS_TIP_ZERO, "warn" }
    elseif ResolveKind(id) == "weapon" then
        local hand = entry and entry.hand
        local tip = hand == 17 and L.CONS_TIP_HANDS_OH or L.CONS_TIP_HANDS
        if hand == "both" then tip = S.Locked() and L.CONS_TIP_HANDS_COMBAT or L.CONS_TIP_HANDS_BOTH end
        lines[1] = { tip, "hint" }
    end
    -- Editing is only possible out of combat.
    if S.inCombat ~= true and not S.Locked() then lines[#lines + 1] = { L.CONS_TIP_EDIT, "hint" } end
    ns.UI.ShowItemTip(btn, (ReadItemNameAndIcon(id, true)) or ("Item #" .. id), function(tt) return tt:SetItemByID(id) end, lines)
end

function ux.ShowDropTip(btn)
    ns.UI.ShowTip(btn, L.CONS_TIP_ADD_TITLE, L.CONS_TIP_DROP)
end

function ux.ShowKbSlotTip(slotBtn)
    local entry = slotBtn and slotBtn._slotIdx and CS.GetSlots()[slotBtn._slotIdx]
    if not entry then return end
    local bound = Str(entry.key) and entry.key ~= ""
    ns.UI.ShowItemTip(slotBtn, (ReadItemNameAndIcon(entry.id)) or ("Item #" .. entry.id), nil, bound
        and { { L.CONS_TIP_KEY_FMT:format(entry.key), "ok" }, { L.CONS_TIP_KEY_CLEAR, "hint" } } or { { L.CONS_TIP_KEY_NONE } })
end

function ux.FlashKbSlot(idx, okCol)
    local kb = ui.kbSlots[idx]
    if not kb then return end
    ns.UI.PaintBorder(kb.rim, okCol or ns.UI.SIGNAL.run.line, 1)
    Paint(kb.wash, okCol or ns.UI.SIGNAL.run.line, 0.24)
    kb.wash:Show()
    ns.After(0.35, function()
        if not st.quickBind or not kb:IsShown() then return end
        local hovered = st.kbHoverIdx == idx
        ns.UI.PaintBorder(kb.rim, ns.UI.SIGNAL.now.line, hovered and 1 or 0.55)
        if hovered then
            Paint(kb.wash, ns.UI.SIGNAL.now.line, 0.18)
            kb.wash:Show()
        else
            kb.wash:Hide()
        end
    end)
end

function ux.BindHoveredSlot(idx, combo)
    if S.Locked() or not (st.quickBind and idx) then return false end
    local slots = CS.GetSlots()
    local entry = slots[idx]
    if not entry then return false end
    local name = ReadItemNameAndIcon(entry.id) or ("Item #" .. tostring(entry.id))
    if combo == nil then
        if CS.SetSlotField(idx, "key", nil) then
            ux.SetKbBannerStatus(L.CONS_KB_CLEARED_FMT:format(name), ns.UI.COLOR.dim)
            ux.FlashKbSlot(idx, ns.UI.COLOR.dim)
            if st.kbHoverIdx == idx and ui.kbSlots[idx] then ux.ShowKbSlotTip(ui.kbSlots[idx]) end
            return true
        end
        return false
    end
    if CS.SetSlotField(idx, "key", combo) then
        local existing = nil
        if type(_G.GetBindingAction) == "function" then
            local okB, act = pcall(_G.GetBindingAction, combo, false)
            if okB and Str(act) and act ~= "" and not act:find("HIVECombatConsSlot", 1, true) then
                existing = act
            end
        end
        if existing then
            ux.SetKbBannerStatus(L.CONS_KB_OVERRIDE_FMT:format(name, combo), ns.UI.SIGNAL.amber.text)
            ux.FlashKbSlot(idx, ns.UI.SIGNAL.amber.line)
        else
            ux.SetKbBannerStatus(L.CONS_KB_BOUND_FMT:format(name, combo), ns.UI.SIGNAL.run.text)
            ux.FlashKbSlot(idx, ns.UI.SIGNAL.run.line)
        end
        if st.kbHoverIdx == idx and ui.kbSlots[idx] then ux.ShowKbSlotTip(ui.kbSlots[idx]) end
        return true
    end
    ux.SetKbBannerStatus(L.CONS_KB_INVALID, ns.UI.SIGNAL.amber.text)
    return false
end

function ux.EnsureQuickBindUI()
    local COL, SIG = ns.UI.COLOR, ns.UI.SIGNAL
    if not ui.kbCatcher then
        local c = CreateFrame("Frame", "HIVECombatConsKeyCatcher", UIParent)
        c:SetSize(1, 1)
        c:SetPoint("CENTER")
        if c.SetFrameStrata then c:SetFrameStrata("DIALOG") end
        c:Hide()
        c:SetScript("OnKeyDown", function(self, key)
            if not st.quickBind or S.Locked() then return end
            local k = type(key) == "string" and key:upper() or ""
            if k == "ESCAPE" then
                if not S.Locked() and self.SetPropagateKeyboardInput then
                    pcall(self.SetPropagateKeyboardInput, self, false)
                end
                ns.EndQuickBind(true)
                return
            end
            if not st.kbHoverIdx then return end
            local combo = CS.BuildKeyCombo(k)
            if combo then ux.BindHoveredSlot(st.kbHoverIdx, combo) end
        end)
        ui.kbCatcher = c
    end
    if not ui.kbBanner then
        local b = CreateFrame("Frame", "HIVECombatConsKeybindBanner", UIParent)
        b:SetSize(396, 48)
        b:SetFrameStrata("DIALOG")
        if b.SetClampedToScreen then b:SetClampedToScreen(true) end
        b.slab = ns.UI.Slab(b, {
            alpha = 0.96,
            rule = true,
            sheen = true,
        })
        b.outline = ns.UI.Outline(b, 1, 0.94)
        b.title = ns.UI.Text(b, ns.UI.TYPE.MICRO, SIG.now.text, L.CONS_KB_TITLE)
        b.title:SetPoint("TOPLEFT", b, "TOPLEFT", 12, -8)
        b.sub = ns.UI.Text(b, ns.UI.TYPE.MICRO, COL.dim, L.CONS_KB_HINT)
        b.sub:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 12, 8)
        b.sub:SetPoint("RIGHT", b, "RIGHT", -80, 0)
        b.sub:SetJustifyH("LEFT")
        if b.sub.SetWordWrap then b.sub:SetWordWrap(false) end

        local done = CreateFrame("Button", nil, b)
        done:SetSize(64, 24)
        done:SetPoint("RIGHT", b, "RIGHT", -10, 0)
        done.bg = ns.UI.Fill(done, "BACKGROUND", SIG.now.line, 0.16)
        done.bg:SetAllPoints()
        done.rim = ns.UI.Border(done, SIG.now.line, 1, "BORDER", 0.95)
        done.lbl = ns.UI.Text(done, ns.UI.TYPE.MICRO, SIG.now.text, L.CONS_KB_STOP)
        done.lbl:SetPoint("CENTER", done, "CENTER", 0, 0)
        done:SetScript("OnEnter", function(self) Paint(self.bg, SIG.now.line, 0.28) end)
        done:SetScript("OnLeave", function(self) Paint(self.bg, SIG.now.line, 0.16) end)
        done:SetScript("OnClick", function() ns.EndQuickBind() end)
        b.done = done
        b:Hide()
        ui.kbBanner = b
    end
end

function ux.EnsureKbSlot(idx)
    if ui.kbSlots[idx] then return ui.kbSlots[idx] end
    local SIG = ns.UI.SIGNAL
    local kb = CreateFrame("Button", nil, ui.bar)
    kb:SetFrameStrata("DIALOG")
    kb:SetFrameLevel(ui.bar:GetFrameLevel() + 30)
    if kb.RegisterForClicks then
        kb:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp", "Button4Up", "Button5Up")
    end
    if kb.EnableMouseWheel then kb:EnableMouseWheel(true) end
    kb.wash = ns.UI.Fill(kb, "OVERLAY", SIG.now.line, 0.18, 0)
    kb.wash:SetAllPoints()
    kb.wash:Hide()
    kb.rim = ns.UI.Border(kb, SIG.now.line, 1, "OVERLAY", 0.55)
    kb:SetScript("OnEnter", function(self)
        if not st.quickBind or S.Locked() or not self._slotIdx then return end
        st.kbHoverIdx = self._slotIdx
        ns.UI.PaintBorder(self.rim, SIG.now.line, 1)
        Paint(self.wash, SIG.now.line, 0.18)
        self.wash:Show()
        if ui.kbCatcher and ui.kbCatcher.SetPropagateKeyboardInput then
            pcall(ui.kbCatcher.SetPropagateKeyboardInput, ui.kbCatcher, false)
        end
        ux.ShowKbSlotTip(self)
    end)
    kb:SetScript("OnLeave", function(self)
        if st.kbHoverIdx == self._slotIdx then st.kbHoverIdx = nil end
        ns.UI.PaintBorder(self.rim, SIG.now.line, 0.55)
        self.wash:Hide()
        if st.quickBind and not S.Locked() and ui.kbCatcher and ui.kbCatcher.SetPropagateKeyboardInput then
            pcall(ui.kbCatcher.SetPropagateKeyboardInput, ui.kbCatcher, true)
        end
        ns.UI.HideTip(self)
    end)
    kb:SetScript("OnClick", function(self, button)
        if not st.quickBind or S.Locked() or not self._slotIdx then return end
        if button == "RightButton" then
            ux.BindHoveredSlot(self._slotIdx, nil)
        elseif button == "MiddleButton" or button == "Button4" or button == "Button5" then
            local combo = CS.BuildKeyCombo(button)
            if combo then ux.BindHoveredSlot(self._slotIdx, combo) end
        end
    end)
    kb:SetScript("OnMouseWheel", function(self, delta)
        if not st.quickBind or S.Locked() or not self._slotIdx then return end
        local raw = (tonumber(delta) or 0) > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN"
        local combo = CS.BuildKeyCombo(raw)
        if combo then ux.BindHoveredSlot(self._slotIdx, combo) end
    end)
    kb:Hide()
    ui.kbSlots[idx] = kb
    return kb
end

function ux.SyncQuickBindSlots()
    if not st.quickBind then
        for i = 1, #ui.kbSlots do
            if ui.kbSlots[i] then ui.kbSlots[i]:Hide() end
        end
        if ui.kbBanner then ui.kbBanner:Hide() end
        return
    end
    local slots = CS.GetSlots()
    if not (Enabled() and #slots > 0 and ui.bar) then
        ux.SetQuickBind(false, false)
        return
    end
    ux.EnsureQuickBindUI()
    local sz = SlotSize()
    for i = 1, C.MAX_SLOTS do
        local entry = slots[i]
        local btn = ui.slots[i]
        local kb = ui.kbSlots[i]
        if entry and btn and btn:IsShown() then
            kb = kb or ux.EnsureKbSlot(i)
            kb._slotIdx = i
            kb:SetParent(ui.bar)
            kb:SetFrameStrata("DIALOG")
            kb:SetFrameLevel(ui.bar:GetFrameLevel() + 30)
            kb:SetSize(sz, sz)
            kb:ClearAllPoints()
            kb:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
            local hovered = st.kbHoverIdx == i
            ns.UI.PaintBorder(kb.rim, ns.UI.SIGNAL.now.line, hovered and 1 or 0.55)
            kb.wash:SetShown(hovered)
            kb:Show()
        elseif kb then
            kb._slotIdx = nil
            kb:Hide()
        end
    end
    if ui.kbBanner then
        ui.kbBanner:ClearAllPoints()
        ui.kbBanner:SetPoint("BOTTOM", ui.bar, "TOP", 0, 10)
        ui.kbBanner:Show()
    end
end

function ux.ReleaseQuickBindKeyboard()
    if not st.pendingKbRestore or S.Locked() then return end
    st.pendingKbRestore = false
    local c = ui.kbCatcher
    if not c then return end
    if c.EnableKeyboard then pcall(c.EnableKeyboard, c, false) end
    if c.SetPropagateKeyboardInput then pcall(c.SetPropagateKeyboardInput, c, true) end
    c:Hide()
end

function ux.SetQuickBind(on, fromKey, initialIdx)
    on = on == true
    if on then
        if S.Locked() then return false, "combat" end
        if not Enabled() then return false, "disabled" end
        local slots = CS.GetSlots()
        if #slots == 0 then return false, "empty" end
        ux.CancelDrag()
        if ns.PrepareQuickBind then ns.PrepareQuickBind() end
        if ns.unlocked then ns.SetUnlocked(false) end
        st.quickBind = true
        st.kbHoverIdx = (initialIdx and slots[initialIdx]) and initialIdx or nil
        ux.EnsureQuickBindUI()
        ux.SetKbBannerStatus(L.CONS_KB_HINT, ns.UI.COLOR.dim)
        RebuildBar()
        UpdateAll()
        ux.SyncQuickBindSlots()
        local c = ui.kbCatcher
        if c then
            c:Show()
            if c.EnableKeyboard then pcall(c.EnableKeyboard, c, true) end
            if c.SetPropagateKeyboardInput then
                pcall(c.SetPropagateKeyboardInput, c, st.kbHoverIdx == nil)
            end
        end
        if st.kbHoverIdx and ui.kbSlots[st.kbHoverIdx] then
            ux.ShowKbSlotTip(ui.kbSlots[st.kbHoverIdx])
        end
        NotifyList()
        return true
    end

    local wasOn = st.quickBind
    st.quickBind = false
    if st.kbHoverIdx and ui.kbSlots[st.kbHoverIdx] then ns.UI.HideTip(ui.kbSlots[st.kbHoverIdx]) end
    st.kbHoverIdx = nil
    for i = 1, #ui.kbSlots do
        if ui.kbSlots[i] then ui.kbSlots[i]:Hide() end
    end
    if ui.kbBanner then ui.kbBanner:Hide() end
    local c = ui.kbCatcher
    if c then
        if S.Locked() then
            -- Never mutate keyboard flags under combat lockdown; hiding stops key events immediately.
            st.pendingKbRestore = true
            st.pendingRebuild = true
            -- The overrides were paused for rebinding. When the lock beat
            -- PLAYER_REGEN_DISABLED the buttons still work by click, but
            -- advertising their keys would point at a different WoW action.
            if wasOn then
                for _, btn in ipairs(ui.slots) do btn.keyFs:SetText("") end
            end
            c:Hide()
        else
            if c.SetPropagateKeyboardInput and fromKey == true then
                pcall(c.SetPropagateKeyboardInput, c, false)
            end
            if c.EnableKeyboard then pcall(c.EnableKeyboard, c, false) end
            if c.SetPropagateKeyboardInput then
                if fromKey == true then
                    ns.After(0, function()
                        if not st.quickBind and not S.Locked() and ui.kbCatcher then
                            pcall(ui.kbCatcher.SetPropagateKeyboardInput, ui.kbCatcher, true)
                        end
                    end)
                else
                    pcall(c.SetPropagateKeyboardInput, c, true)
                end
            end
            c:Hide()
        end
    end
    if wasOn and not S.Locked() then
        ApplySlotBindings(CS.GetSlots())
        UpdateAll()
    end
    if wasOn then NotifyList() end
    return true
end
CS.SetQuickBind = ux.SetQuickBind
function CS.IsQuickBind() return st.quickBind == true end
function CS.ToggleQuickBind()
    if st.quickBind then
        ns.EndQuickBind()
        ns.Print(L.CONS_KB_OFF)
        return true
    end
    local ok, why = ux.SetQuickBind(true, false)
    if ok then ns.Print(L.CONS_KB_ON)
    elseif why == "combat" then ns.Print(L.CONS_KB_COMBAT)
    elseif why == "disabled" then ns.Print(L.CONS_KB_DISABLED)
    elseif why == "empty" then ns.Print(L.CONS_KB_EMPTY) end
    return ok, why
end

-- Compare the space to the left of the central cues with the space
-- above the opener and below the loot card. Never move a secure button
-- just because a boss dies or a countdown starts.
function ux.FitBounds(layout, scale)
    local db = Db()
    if not db.layoutV3 then return end
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    if not (Num(w) and w >= 480 and Num(h) and h >= 320) then return end
    local bounds = {}
    local auto = ns.LayoutAuto("consumablesX", "consumablesY", anchor.key)
    if not auto then
        -- Even a pinned wrap grows around its saved centre when the
        -- viewport changes. Its full extent must stay on screen.
        bounds.width, bounds.height = w - 8, h - 8
        bounds.dx = 2 * math.abs(ns.TwistUnits(db.consumablesX or 0))
        bounds.dy = 2 * math.abs(ns.TwistUnits(db.consumablesY or 0))
        local u = ns.UI.Unlock
        if u and u.DockRoom then
            local dw, dh = u.DockRoom(anchor.key, w, h)
            if dw then
                bounds.width, bounds.height, bounds.dx, bounds.dy = dw, dh, 0, 0
                return bounds
            end
        end
        if st.resizing and bounds.dx * scale < bounds.width and bounds.dy * scale < bounds.height then
            -- Reserve the fixed screen offset before fitting the buttons.
            bounds.width, bounds.height = bounds.width - bounds.dx * scale, bounds.height - bounds.dy * scale
            bounds.dx, bounds.dy = 0, 0
            bounds.resizing = true
        end
        if db.consumablesWrap ~= layout then return bounds end
    end
    local top = h / 2 - math.min(144, h / 4)
    local floor = anchor.Floor(scale) * scale
    local clear = math.min(C.CENTER_CLEARANCE * ns.GlobalScale(), w / 2 - 32)
    local opener, card = S.anchors.pullOpener, S.anchors.realLoot
    local castLeft, lootLeft, castTop, lootBottom = clear, clear
    if opener and opener.enabled() and ns.LayoutAuto("pullOpenerX", "pullOpenerY", opener.key) then
        local ox, oy = S.AnchorPlace(opener)
        local k = S.AnchorScale(opener)
        castLeft = math.max(clear, (opener.w / 2 - ox) * k + 8)
        if castLeft > clear then castTop = (oy + opener.h / 2) * k + 8 end
    end
    if card and db.realLoot ~= false and ns.LayoutAuto("realLootX", "realLootY", card.key) then
        local cx, cy = S.AnchorPlace(card)
        local k = S.AnchorScale(card)
        lootLeft = math.max(clear, (card.w / 2 - cx) * k + 8)
        if lootLeft > clear then lootBottom = (cy - card.h / 2) * k - 8 end
    end
    local function area(edge, lift, ceiling)
        local high = math.min(top, ceiling or top)
        local low = math.max(floor, lift or floor)
        -- Round the actual centre upwards in AutoPlace. Leave one unit
        -- for that rounding when a neighbour supplies the lower edge.
        local height = high - low - (low > C.AUTO_FLOOR * scale and scale or 0)
        if w / 2 - 16 > edge and height > 0 and high > 0 then
            bounds[#bounds + 1] = { clear = edge, lift = lift, top = high, width = w / 2 - 16 - edge, height = height }
        end
    end
    area(math.max(castLeft, lootLeft))
    if lootBottom then area(castLeft, nil, lootBottom) end
    if castTop then area(lootLeft, castTop) end
    if castTop and lootBottom then area(clear, castTop, lootBottom) end
    if #bounds == 0 then
        -- Extremely small UI surfaces can leave no complete lane.
        bounds[1] = { clear = clear, top = top, width = w / 2 - 16 - clear, height = math.max(1, top - floor) }
    end
    return bounds
end

function ux.ScaleLimit(w, h, bounds)
    local limit = math.huge
    if bounds.width then
        limit = math.min(bounds.width / (w + bounds.dx), bounds.height / (h + bounds.dy))
        if #bounds == 0 then return limit end
    end
    local best, fit = 0
    for i = 1, #bounds do
        local area = bounds[i]
        local cap = math.min(limit, area.width / w, area.height / h)
        -- The default bottom offset scales with the bar itself.
        if h + C.AUTO_FLOOR > 0 then cap = math.min(cap, area.top / (h + C.AUTO_FLOOR)) end
        if cap > best then best, fit = cap, area end
    end
    return best, fit
end

-- Slot assignments, never the current aura or bag state, reserve the timer lines.
-- The extra top after the last row is the bar height, including the bottom pad.
function CS.RowTops(rows, cellH, timed, vertical, limit, buckets)
    local tops, count = { C.PAD }, 0
    for r = 1, rows do
        local hasTimer = false
        if timed then
            local bucket = buckets and buckets[r]
            for i = 1, bucket and #bucket or limit do
                local idx = bucket and bucket[i] or (vertical and (i - 1) * rows + r or (r - 1) * limit + i)
                if timed[idx] then hasTimer = true; break end
            end
        end
        if hasTimer then count = count + 1 end
        tops[r + 1] = tops[r] + cellH + (hasTimer and C.UNDER_H or 0) + C.GAP
    end
    return tops, count
end

function ux.FlowLimit(layout, n, sz, cellH, scale, bounds, timed)
    if (layout ~= "row" and layout ~= "col") or not bounds then return end
    local vert = layout == "col"
    -- Include the optional drop target so picking up an item never shifts
    -- the real buttons. Try the fewest wraps first, balancing the last run.
    local count = math.min(C.MAX_SLOTS, n + 1)
    -- Keep the chosen scale whenever possible. Only if nothing fits, prefer
    -- the fewest wraps within 10% of the best fit. Never shrink below a
    -- slider step that would fit with more wraps.
    local best, target = 0, scale
    for pass = 1, 2 do
        for runs = 1, count do
            local along = math.ceil(count / runs)
            local cols, rows = along, math.ceil(count / along)
            if vert then cols, rows = rows, cols end
            local w = 2 * C.PAD + cols * (sz + C.GAP) - C.GAP
            local h = CS.RowTops(rows, cellH, timed, vert, cols)[rows + 1]
            local cap, area = ux.ScaleLimit(w, h, bounds)
            if cap >= target then return along < count and along or nil, pass == 2 and cap or nil, area end
            best = math.max(best, cap)
        end
        local step = ns.GlobalScale() / 20
        target = math.min(best, math.max(best * 0.9, math.floor(best / step) * step))
    end
end

-- A sequence filled across or down has at most one step in its outline.
function ux.FlowBands(vertical, n, limit, sz, tops)
    local bands = {}
    local cols, rows = math.min(n, limit), math.ceil(n / limit)
    if vertical then cols, rows = rows, cols end
    local last = n % limit
    local step = last > 0 and n > limit
    local function band(start, finish, width)
        bands[#bands + 1] = { xLeft = C.PAD, xRight = C.PAD + width * (sz + C.GAP) - C.GAP,
            yTop = tops[start + 1], yBot = tops[finish + 1] - C.GAP }
    end
    if step then
        local split = vertical and last or rows - 1
        band(0, split, cols)
        band(split, rows, vertical and cols - 1 or last)
    else
        band(0, rows, cols)
    end
    return bands
end

function CS.FlowCell(i, limit, vertical)
    local across, down = (i - 1) % limit, math.floor((i - 1) / limit)
    if vertical then return down, across end
    return across, down
end
CS.FlowBands = ux.FlowBands

-- Measure once per rebuild. Bag changes never move the bar. Keep short
-- chords readable and only increase column spacing for genuinely wide keys.
function ux.KeyLayout(slots, iconSize, bar, style)
    local labels, width = nil, iconSize
    local inSlot = style == "bar"
    for i, entry in ipairs(slots) do
        if entry.key then
            labels = labels or {}
            if not ui.keyProbe then
                ui.keyProbe = bar:CreateFontString(nil, "OVERLAY")
                ui.keyProbe:Hide()
            end
            local fs = ui.keyProbe
            ns.SetFont(fs, ns.UI.TYPE.MICRO, "OUTLINE")
            local text = FormatShortKey(entry.key)
            if inSlot then
                text = FitKeyLabel(fs, text, math.max(12, iconSize - 4))
            else
                fs:SetText(text)
                local needed = ns.UI.TextWidth(fs)
                if needed + 4 > iconSize then
                    text = CompactKey(text)
                    fs:SetText(text)
                    needed = ns.UI.TextWidth(fs)
                end
                if needed == 0 then needed = #text * ns.UI.TYPE.MICRO end
                width = math.max(width, math.min(iconSize + 12, 4 * math.ceil((needed + 4) / 4)))
            end
            labels[i] = text
        end
    end
    return labels, width
end

-- Only the geometry depends on the available room. Secure actions, native
-- aura containers and key bindings live until the loadout itself changes.
function ux.LayoutBar(bar, slots)
    local iconSize = SlotSize()
    local style = BarStyle()
    local labels, sz = ux.KeyLayout(slots, iconSize, bar, style)
    local inset = (sz - iconSize) / 2
    local layout = BarLayout()
    local align = RowAlign()
    local cellH = iconSize + (style == "compact" and labels and C.UNDER_H or 0)
    local timed
    if style == "bar" then
        timed = {}
        for i, slot in ipairs(slots) do
            local ids, kind = BuffIdSet(slot.id, slot.mode)
            timed[i] = ids ~= nil or kind == "weapon" or slot.mode == "req"
        end
    end
    local showDrop = #slots < C.MAX_SLOTS and (not S.inCombat) and (not st.quickBind) and (
        #slots == 0 or st.unlocked or st.cursorItem
    )
    local total = #slots + (showDrop and 1 or 0)
    if total == 0 then total = 1 end

    local maxR = MaxRowsForLayout(layout)
    local slotXY, rowOrder = {}, nil
    local dropX, dropY, dropRow
    local cols, rows
    local visRows, bandRects, noDropRects = {}, {}, nil
    local requested = ns.ConsumableScale()
    local bounds = ux.FitBounds(layout, requested)
    do
        local u = ns.UI.Unlock
        local w, h = UIParent:GetWidth(), UIParent:GetHeight()
        if u and u.DockRoom and ns.LayoutDocked(anchor.key) and Num(w) and w >= 480 and Num(h) and h >= 320 then
            st.dockRoomW, st.dockRoomH = u.DockRoom(anchor.key, w, h)
        else
            st.dockRoomW, st.dockRoomH = nil, nil
        end
        st.dockRoomReq = requested
    end
    local flow, cap, area = ux.FlowLimit(layout, #slots, sz, cellH, requested, bounds, timed)
    local rowTops, timedRows
    if flow or layout == "col" then
        local vertical = layout == "col"
        local limit = flow or total
        local runs = math.ceil(total / limit)
        cols, rows = vertical and runs or limit, vertical and limit or runs
        rowTops, timedRows = CS.RowTops(rows, cellH, timed, vertical, cols)
        for i = 1, total do
            local across, down = CS.FlowCell(i, limit, vertical)
            local x, y = C.PAD + across * (sz + C.GAP), -rowTops[down + 1]
            if i > #slots then dropX, dropY = x, y else slotXY[i] = { x, y } end
        end
        bandRects = ux.FlowBands(vertical, total, limit, sz, rowTops)
        if showDrop then noDropRects = #slots > 0 and ux.FlowBands(vertical, #slots, limit, sz, rowTops) or {} end
    elseif maxR >= 2 and total > 1 then
        -- A row edit can move a button above an earlier list entry. Keep
        -- the drawn order separate from the secure button indices.
        if HasExplicitRows(slots) then rowOrder = {} end
        local buckets = {}
        for r = 1, maxR do buckets[r] = {} end
        for i = 1, #slots do
            local r = EffectiveSlotRow(slots, i, layout)
            buckets[r][#buckets[r] + 1] = i
        end
        if showDrop then
            -- Never force a collapsed empty row open just for the '+' drop target.
            local pickR = 1
            local anyActive = false
            for r = 1, maxR do
                if #buckets[r] > 0 then
                    if not anyActive or #buckets[r] < #buckets[pickR] then
                        pickR = r
                        anyActive = true
                    end
                end
            end
            buckets[pickR][#buckets[pickR] + 1] = "drop"
            dropRow = pickR
        end
        local activeRows, activeRowNums = {}, {}
        local maxCols = 1
        for r = 1, maxR do
            if #buckets[r] > 0 then
                activeRows[#activeRows + 1] = buckets[r]
                activeRowNums[#activeRowNums + 1] = r
                if #buckets[r] > maxCols then maxCols = #buckets[r] end
            end
        end
        if #activeRows == 0 then activeRows[1] = {}; activeRowNums[1] = 1 end
        cols = maxCols
        rows = #activeRows
        rowTops, timedRows = CS.RowTops(rows, cellH, timed, false, cols, activeRows)
        local innerW = cols * sz + math.max(0, cols - 1) * C.GAP
        if showDrop then noDropRects = {} end
        for visR = 1, rows do
            local b = activeRows[visR]
            local rowW = #b * sz + math.max(0, #b - 1) * C.GAP
            local x0 = C.PAD
            if align == "center" then
                x0 = C.PAD + math.floor((innerW - rowW) / 2)
            elseif align == "right" then
                x0 = C.PAD + (innerW - rowW)
            end
            local yTop, yBot = rowTops[visR], rowTops[visR + 1] - C.GAP
            local y = -yTop
            local rowItems = {}
            for cIdx = 1, #b do
                local x = x0 + (cIdx - 1) * (sz + C.GAP)
                if b[cIdx] == "drop" then
                    dropX, dropY = x, y
                else
                    slotXY[b[cIdx]] = { x, y }
                    if rowOrder then rowOrder[#rowOrder + 1] = b[cIdx] end
                    rowItems[#rowItems + 1] = { slotIdx = b[cIdx], xLeft = x, xRight = x + sz }
                end
            end
            if #b > 0 then
                bandRects[#bandRects + 1] = { xLeft = x0, xRight = x0 + rowW, yTop = yTop, yBot = yBot }
            end
            if #rowItems > 0 then
                visRows[#visRows + 1] = {
                    rowNum = activeRowNums[visR], yTop = yTop, yBot = yBot, x0 = x0, items = rowItems,
                }
                if noDropRects then
                    noDropRects[#noDropRects + 1] = {
                        xLeft = rowItems[1].xLeft, xRight = rowItems[#rowItems].xRight,
                        yTop = yTop, yBot = yBot,
                    }
                end
            end
        end
    else
        cols, rows = total, 1
        rowTops, timedRows = CS.RowTops(rows, cellH, timed, false, cols)
        local rowItems = {}
        for i = 1, #slots do
            local x = C.PAD + (i - 1) * (sz + C.GAP)
            slotXY[i] = { x, -C.PAD }
            rowItems[i] = { slotIdx = i, xLeft = x, xRight = x + sz }
        end
        if #rowItems > 0 then
            visRows[1] = { rowNum = 1, yTop = C.PAD, yBot = rowTops[2] - C.GAP, x0 = C.PAD, items = rowItems }
        end
        dropX, dropY = C.PAD + #slots * (sz + C.GAP), -C.PAD
        local rowW = total * sz + math.max(0, total - 1) * C.GAP
        bandRects[1] = { xLeft = C.PAD, xRight = C.PAD + rowW, yTop = C.PAD, yBot = rowTops[2] - C.GAP }
        if showDrop then
            noDropRects = {}
            if #slots > 0 then
                local realW = #slots * sz + math.max(0, #slots - 1) * C.GAP
                noDropRects[1] = { xLeft = C.PAD, xRight = C.PAD + realW, yTop = C.PAD, yBot = rowTops[2] - C.GAP }
            end
        end
    end

    local barW = C.PAD * 2 + cols * sz + math.max(0, cols - 1) * C.GAP
    local barH = rowTops[rows + 1]
    anchor.sorted, anchor.slotW, anchor.slotH = maxR >= 2, 2 * C.PAD + sz, rowTops[2]
    st.layoutInfo = {
        layout = layout, maxR = maxR, sz = sz, cellH = cellH, flow = flow, style = style, iconSize = iconSize,
        barW = barW, barH = barH, align = align, visRows = visRows, rowTops = rowTops, timedRows = timedRows,
        rowOrder = rowOrder,
    }
    st.noDropBandRects = noDropRects
    bar:SetSize(barW, barH)
    if ui.band and ui.band.Layout then
        ui.band:Layout(bandRects, BarBg(), C.PAD)
    end
    -- Keep existing slots pixel-locked when the transient '+' drop target appears while dragging an item.
    local transientDropOnly = showDrop and st.cursorItem and (not st.unlocked) and (#slots > 0)
    if not transientDropOnly then
        if maxR >= 2 and bounds then
            -- Keep hand-sorted rows intact inside the same space as an even grid.
            local gridCap
            gridCap, area = ux.ScaleLimit(barW, barH, bounds)
            if gridCap < requested then cap = gridCap end
        end
        if bounds and bounds.resizing and cap and cap > 0 and cap < requested then
            local db = Db()
            db.consumablesX, db.consumablesY = db.consumablesX * requested / cap, db.consumablesY * requested / cap
        end
        st.resizing = nil
        anchor.scaleCap, anchor.fitArea = cap, area
        anchor.w, anchor.h = barW, barH
        if anchor.frame then anchor.frame:SetSize(barW, barH) end
        S.PlaceAnchor(anchor)
        local u = ns.UI.Unlock
        if u and not u.dragging and not st.inDockRefit and ns.LayoutDocked(anchor.key) then
            local dock = Db().anchorDocks[anchor.key]
            u.PropagateDocks(dock and dock.target or anchor.key)
        end
        local light = S.anchors.pullLight
        if light and light.frame and ns.LayoutAuto("pullLightX", "pullLightY", light.key) then S.PlaceAnchor(light) end
        local dots = S.anchors.multiDotList
        if dots and dots.frame and ns.LayoutAuto("multiDotListX", "multiDotListY", dots.key) then S.PlaceAnchor(dots) end
    end
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", anchor.frame, "TOPLEFT", 0, 0)

    if showDrop and ui.dropBtn then
        ui.dropBtn._targetRow = dropRow
        ui.dropBtn:ClearAllPoints()
        ui.dropBtn:SetPoint("TOPLEFT", bar, "TOPLEFT", (dropX or C.PAD) + inset, dropY or -C.PAD)
        ui.dropBtn:SetSize(iconSize, iconSize)
        local addIcon = ns.UI.Control(ui.dropBtn, "plus", math.floor(iconSize / 2), nil, ns.UI.SIGNAL.now.text)
        ui.dropBtn.plus:SetAlpha(addIcon and 0 or 1)
        ui.dropBtn:Show()
    elseif ui.dropBtn then
        ui.dropBtn._targetRow = nil
        ui.dropBtn:Hide()
    end

    return slotXY, inset, labels, timed
end

function ux.PlaceSlot(btn, bar, pos, inset)
    local x = pos and pos[1] or C.PAD
    local y = pos and pos[2] or -C.PAD
    btn:ClearAllPoints()
    btn:SetPoint("TOPLEFT", bar, "TOPLEFT", x + inset, y)
end

function ux.UpdateFitLabel()
    local fitted = CS.FittedPercent()
    if fitted ~= st.shownFit then
        st.shownFit = fitted
        if CS.RefreshScaleLabel then CS.RefreshScaleLabel() end
        if ns.unlocked then ns.UI.Unlock.RefreshToolbar() end
    end
end

function CS.Resize()
    if S.Locked() then st.pendingRebuild = true; return end
    local slots, info = st.barSlots, st.layoutInfo
    if not (ui.bar and slots and info and Enabled()) or st.pendingRebuild or st.dragSlotIdx
        or info.style ~= BarStyle() or info.iconSize ~= SlotSize()
        or st.cursorItem or st.quickBind or slots ~= CS.GetSlots() then return RebuildBar() end
    for i, entry in ipairs(slots) do
        if not ui.slots[i] or ui.slots[i]._itemID ~= entry.id then return RebuildBar() end
    end
    local slotXY, inset = ux.LayoutBar(ui.bar, slots)
    for i = 1, #slots do ux.PlaceSlot(ui.slots[i], ui.bar, slotXY[i], inset) end
    ux.UpdateFitLabel()
end

RebuildBar = function()
    if S.Locked() then st.pendingRebuild = true; return end
    -- Keep warnings tied to the live buttons during combat. UpdateAll retires
    -- their hints, and only items leaving the bar may sound again when readded.
    for id in pairs(st.soundFired) do
        if not HasSlotId(id) then st.soundFired[id] = nil end
    end
    st.pendingRebuild, st.listPending, st.barLearned = false, false, nil
    if st.dragSlotIdx then ux.CancelDrag() end
    if not Enabled() then
        if st.quickBind then ux.SetQuickBind(false, false) end
        ApplySlotBindings(nil)
        st.barSlots = nil
        anchor.scaleCap, anchor.fitArea, st.resizing = nil, nil, nil
        st.layoutInfo = nil
        st.noDropBandRects = nil
        if ui.bar then ui.bar:Hide() end
        return
    end
    local bar = EnsureBar()
    local slots = CS.GetSlots()
    local slotXY, inset, labels, timed = ux.LayoutBar(bar, slots)
    local info = st.layoutInfo
    st.instKind = InstanceKind()
    for k in pairs(st.nativeBuilt) do st.nativeBuilt[k] = nil end
    for k in pairs(st.nativeFailed) do st.nativeFailed[k] = nil end
    local activeIds = {}
    local slotIdSet = {}
    local pillCandidates = {}
    for i = 1, C.MAX_SLOTS do
        local entry = slots[i]
        local btn = ui.slots[i]
        if entry then
            slotIdSet[entry.id] = true
            if not btn then
                btn = BuildSlotFrame(bar, i)
                ui.slots[i] = btn
            end
            btn._slotIdx = i
            btn._itemID = entry.id
            ux.PlaceSlot(btn, bar, slotXY[i], inset)
            CS.LayoutFace(btn, info.style, info.iconSize, info.sz, labels and labels[i], timed and timed[i])

            -- Configure SecureActionButton click attributes (OOC only)
            local kind, meta = ResolveKind(entry.id)
            ApplySlotAttributes(btn, entry)

            local _, tex = ReadItemNameAndIcon(entry.id)
            btn.icon:SetTexture(tex)
            btn:Show()

            btn._seated = Seated(entry)
            if kind ~= "weapon" then
                EnsureNativeSlotAuras(btn, entry, meta)
                if entry.mode == "req" and SlotChecksHere(entry, st.instKind) then
                    local cnt = BagCount(entry.id)
                    if cnt ~= nil then st.counts[entry.id] = cnt end
                    local isZero = st.counts[entry.id] == 0
                    st.pillZeroState[entry.id] = isZero
                    -- Skip parked 0-stock slots so they never eat a native combat pill slot or leave an empty gap.
                    if not isZero and not btn._seated and #pillCandidates < C.MAX_COMBAT_PILLS then
                        local nomDur = (meta and Num(meta.dur) and meta.dur) or 3600
                        pillCandidates[#pillCandidates + 1] = { entry = entry, dur = nomDur, idx = i }
                        activeIds[entry.id] = true
                    end
                else
                    st.pillZeroState[entry.id] = nil
                end
            else
                ClearNativeSlot(btn)
                st.pillZeroState[entry.id] = nil
            end
        elseif btn then
            btn._itemID = nil
            btn._slotIdx = nil
            btn._zeroAttrCleared = nil
            ClearNativeSlot(btn)
            btn:Hide()
        end
    end
    for id in pairs(st.pillZeroState) do
        if not slotIdSet[id] then st.pillZeroState[id] = nil end
    end

    -- Place shortest-duration buffs (e.g. an elixir's 10 min) at the bottom and long flasks (2h) at the top
    -- in S.WarnStack so satisfied buffs collapse to 0 px in combat and missing ones hug specHint.
    local configured = Enabled() and Db().consumableWarnPills ~= false
    local pillsAllowed = configured and Db().combatWarnings ~= false
    if pillsAllowed then
        if #pillCandidates > 1 then
            table.sort(pillCandidates, function(a, b)
                if a.dur ~= b.dur then return a.dur < b.dur end
                return a.idx < b.idx
            end)
        end
        for pIdx = 1, #pillCandidates do
            EnsureNativeWarnPill(pillCandidates[pIdx].entry, pIdx)
        end
    end

    -- Hide stale, disabled or over-cap (> 4) native warn pills and detach them from S.WarnStack.
    for id, p in pairs(ui.warnPills) do
        -- A prepared warning can resume during lockdown. Keep its slot during
        -- a global mute, still respecting stock, scope and the four-item limit.
        local keep = configured and activeIds[id] == true and (pillsAllowed or p.capped == false)
        p.capped = not keep
        S.SetWarnNodeActive("cons_" .. tostring(id), keep, true)
        if not keep or not pillsAllowed then S.Visible(p.wrap, false) end
    end
    S.RelinkWarnStack()

    st.barSlots = slots
    ApplySlotBindings(slots)
    if st.quickBind then ux.SyncQuickBindSlots() end
    if st.aurasClosed then ScheduleOocRetry() end
    ux.UpdateFitLabel()
end

-- ---------------------------------------------------------------------------------------------
-- Live state evaluation & rendering (OOC plain + Combat native, 0-alloc steady state)
-- ---------------------------------------------------------------------------------------------
local function SetConsHint(id, word, sub, tone, partner, solo)
    local key = HintKey(id)
    local prev = st.hintSig[id]
    if prev and prev.word == word and prev.sub == sub and prev.tone == tone
        and prev.partner == partner and prev.solo == solo and S.Hinting(key) then
        return
    end
    if not prev then prev = {}; st.hintSig[id] = prev end
    prev.word, prev.sub, prev.tone = word, sub, tone
    prev.partner, prev.solo = partner, solo
    S.Hint(key, word, sub, tone, nil, nil, IconSpec(id), partner and prev)
end

ClearOldHints = function(keep)
    if next(st.lastMissIds) == nil then return end
    for id in pairs(st.lastMissIds) do
        if not keep[id] then
            local prev = st.hintSig[id]
            if prev then prev.word = nil end
            S.Unhint(HintKey(id))
            st.lastMissIds[id] = nil
        end
    end
end

function CS.PaintFace(btn, stateTag, timeTxt, footRatio, count, style)
    btn._stateTag = stateTag
    local sz = btn._iconSize
    local ratioQ = (stateTag == "run" or stateTag == "amber") and math.floor((footRatio or 1) * 100 + 0.5) or -1
    local countKey = count == nil and -1 or count
    local txtKey = timeTxt or ""
    if btn._visTag == stateTag and btn._visTxt == txtKey and btn._visRatioQ == ratioQ
        and btn._visCount == countKey and btn._visStyle == style and btn._visSz == sz
        and btn._visItem == btn._itemID then
        return
    end
    btn._visTag, btn._visTxt, btn._visRatioQ = stateTag, txtKey, ratioQ
    btn._visCount, btn._visStyle, btn._visSz, btn._visItem = countKey, style, sz, btn._itemID
    local COL, SIG = ns.UI.COLOR, ns.UI.SIGNAL
    local hasRun = stateTag == "run" or stateTag == "amber"
    local empty = count == 0 and not hasRun
    local miss = stateTag == "miss" and count ~= 0
    local iconMode = empty and "empty" or (miss and "miss" or "lit")
    if btn._iconMode ~= iconMode then
        btn._iconMode = iconMode
        btn._empty = empty
        local desat = empty or miss
        btn.icon:SetDesaturated(desat)
        if empty then
            btn.icon:SetVertexColor(COL.muted[1], COL.muted[2], COL.muted[3], 1)
        elseif miss then
            btn.icon:SetVertexColor(0.72, 0.72, 0.72, 1)
        else
            btn.icon:SetVertexColor(1, 1, 1, 1)
        end
    end
    SetCountStyle(btn.countChip, count, empty)

    local compact = style == "compact"
    local showRunRim = stateTag == "run" and compact and count ~= 0
    local showRim = miss or showRunRim or (stateTag == "amber" and count ~= 0)
    local rimCol = stateTag == "amber" and SIG.amber.line or (showRunRim and SIG.run.line or SIG.miss.line)
    local rimAlpha = showRunRim and 0.45 or 1
    for _, edge in ipairs(btn.rim) do
        edge:SetShown(showRim)
        if showRim then Paint(edge, rimCol, rimAlpha) end
    end

    btn.footTrack:SetShown(hasRun and sz > 28)
    if hasRun and sz > 28 then
        local fc = stateTag == "amber" and SIG.amber.line or SIG.run.line
        btn.foot:SetStatusBarColor(fc[1], fc[2], fc[3], 1)
        btn.foot:SetValue(math.max(0.05, math.min(1, footRatio or 1)))
    end
    local color = stateTag == "amber" and SIG.amber.text or COL.white
    btn.timeFs:SetShown(compact and txtKey ~= "")
    if compact then
        btn.under:Hide()
        if txtKey ~= "" then
            btn.timeFs:SetText(txtKey)
            ns.UI.Tint(btn.timeFs, color)
        end
    else
        local text = btn.under.text
        ns.SetFont(text, TimerSize(sz), "OUTLINE")
        text:SetText(txtKey)
        ns.UI.Tint(text, color)
        btn.under:SetShown(txtKey ~= "")
    end
end

local function SyncDriver(need)
    if not need then
        if st.driver and st.driver:IsShown() then st.driver:Hide() end
        return
    end
    if not st.driver then
        local d = CreateFrame("Frame")
        d:Hide()
        local acc = 0
        d:SetScript("OnUpdate", function(_, elapsed)
            acc = acc + (tonumber(elapsed) or 0)
            local step = S.inCombat and C.TICK_COMBAT or (st.oocTickStep or C.TICK_OOC)
            if acc < step then return end
            acc = 0
            UpdateAll(true)
        end)
        st.driver = d
    end
    if not st.driver:IsShown() then st.driver:Show() end
end

local function EvalHandWeapon(h, meta, legacy)
    if not h then return false, 0 end
    local wantId = meta and meta.enchant or nil
    if wantId then
        if h.byId and h.byId[wantId] ~= nil then return true, h.byId[wantId] end
        if h.temp.has and h.temp.id == wantId then return true, h.temp.ms or 0 end
        if h.imbue.has and h.imbue.id == wantId then return true, h.imbue.ms or 0 end
    end
    local wantType = (meta and meta.enchantType) or "temp"
    if not legacy then
        if wantType == "imbue" then
            if wantId then
                -- Known Imbue ID (e.g. Mage Scroll of Imbue or learned imbue): never let a different
                -- known Imbue such as Shaman Windfury mask it once the tracked item expires.
                if h.imbue.noId then return true, h.imbue.noIdMs or 0 end
                return false, 0
            end
            return h.imbue.has == true, h.imbue.ms or 0
        end
        if wantId then
            -- Known Temporary ID (e.g. Shadow/Frost Oil, Wizard Oil, Sharpening Stone): never let a
            -- different known Temporary enchant mask the tracked item once it expires.
            if h.temp.noId then return true, h.temp.noIdMs or 0 end
            return false, 0
        end
        return h.temp.has == true, h.temp.ms or 0
    end
    if wantId and h.id then
        return false, 0
    end
    return h.has == true, h.ms or 0
end

local function WeaponWarnLimit(meta, warnSec)
    return math.min(warnSec, math.floor(((meta and meta.dur) or 1800) * 0.5))
end

-- A bare weapon takes priority over an expiring buff, then refresh the shorter one.
local function HandPriority(slot, h, meta, legacy, limit)
    if not SlotIsWeapon(slot) then return end
    local active, ms = EvalHandWeapon(h, meta, legacy)
    if not active then return 0 end
    if ms > 0 and ms <= limit then return ms end
end

-- Read both weapons at click time, before the next bag event or HUD tick.
function ux.NextWeaponHand(id, meta, button)
    if (BagCount(id) or 0) == 0 then return end
    local wpn = ns.ReadWeaponEnchants()
    if not wpn then return end
    local limit = WeaponWarnLimit(meta, WarnSecs()) * 1000
    local mh = HandPriority(16, wpn.mh, meta, wpn.legacy, limit)
    local oh = HandPriority(17, wpn.oh, meta, wpn.legacy, limit)
    if oh and (not mh or oh < mh or (oh == mh and button == "RightButton")) then return 17 end
    if mh then return 16 end
end

local function EvalHandExactId(h, meta)
    local wantId = meta and meta.enchant or nil
    if not (h and wantId) then return false, 0 end
    if h.byId and h.byId[wantId] ~= nil then return true, h.byId[wantId] end
    if h.temp.has and h.temp.id == wantId then return true, h.temp.ms or 0 end
    if h.imbue.has and h.imbue.id == wantId then return true, h.imbue.ms or 0 end
    return false, 0
end

local function EvalWeaponState(slot, meta, wpn, useCache)
    if not wpn then return "unread", 0 end
    local hand = slot.hand
    if hand == "both" then
        if SlotIsWeapon(16, useCache) == false then return "unread", 0 end
        local needOH = SlotIsWeapon(17, useCache) == true
        local mhOk, mhMs = EvalHandWeapon(wpn.mh, meta, wpn.legacy)
        local ohOk, ohMs = true, 0
        if needOH then ohOk, ohMs = EvalHandWeapon(wpn.oh, meta, wpn.legacy) end
        if not (mhOk and ohOk) then return "miss", 0 end
        local rem = (mhMs or 0) / 1000
        if needOH and ohMs and ohMs > 0 then
            local ohRem = ohMs / 1000
            if rem <= 0 or ohRem < rem then rem = ohRem end
        end
        return "active", rem
    end
    local ok, remMs
    if hand == 17 then
        if SlotIsWeapon(17, useCache) == false then return "unread", 0 end
        ok, remMs = EvalHandWeapon(wpn.oh, meta, wpn.legacy)
    else
        local mhWpn = SlotIsWeapon(16, useCache)
        if mhWpn ~= false then
            ok, remMs = EvalHandWeapon(wpn.mh, meta, wpn.legacy)
        end
        -- Default single-hand slots (hand=16) also accept an exact enchantID match on the off-hand
        -- (e.g. Weightstone on MH + Sharpening Stone right-clicked onto OH, or Windfury MH + OH stone).
        -- Generic enchant-less items (e.g. Rogue poisons) stay strictly on their configured hand.
        if not ok and meta and meta.enchant and SlotIsWeapon(17, useCache) ~= false then
            local ohOk, ohMs = EvalHandExactId(wpn.oh, meta)
            if ohOk then return "active", (ohMs or 0) / 1000 end
        end
        if not ok and mhWpn == false then return "unread", 0 end
    end
    if not ok then return "miss", 0 end
    return "active", (remMs or 0) / 1000
end

ux._updCtx = { hints = {} }
for i = 1, C.MAX_HINTS do ux._updCtx.hints[i] = {} end

-- The bar can miss more than the warning column has room for. Name the first
-- ones in bar order and count the others behind the last name.
function ux.QueueHint(ctx, id, word, sub, tone)
    if not ctx.pillsOn then return end
    ctx.consHintN = ctx.consHintN + 1
    local h = ctx.hints[ctx.consHintN]
    if h then h.id, h.word, h.sub, h.tone = id, word, sub, tone end
end

function ux.HintCount(sub, more)
    if more <= 0 then return sub end
    local rest = L.CONS_MORE_FMT:format(more)
    return sub and (sub .. "  " .. rest) or rest
end

function ux.ShowHints(ctx)
    local shown = math.min(ctx.consHintN, C.MAX_HINTS)
    for i = 1, shown do
        local h = ctx.hints[i]
        local sub, partner, solo = h.sub
        if not ctx.inCombat then
            if i == shown then
                sub = ux.HintCount(sub, ctx.consHintN - shown)
            else
                partner = HintKey(ctx.hints[2].id)
                solo = ux.HintCount(sub, ctx.consHintN - 1)
            end
        end
        SetConsHint(h.id, h.word, sub, h.tone, partner, solo)
        st.lastMissIds[h.id] = true
        keepHintsBuf[h.id] = true
    end
end

function ux.FireExpireSound(ctx, slotId)
    if not st.soundFired[slotId] and Db().sndConsumable and Db().sndConsumable ~= "none" then
        st.soundFired[slotId] = true
        if not ctx.playedSound then
            ctx.playedSound = true
            ns.PlaySoundKey(Db().sndConsumable)
        end
    end
end

function ux.UpdateWeaponSlot(ctx, slot, btn, count, meta, checksHere, hasStock)
    local locked = ctx.locked
    if locked == nil then locked = S.Locked() end
    if not locked and ((count == 0) ~= (rawget(btn, "_zeroAttrCleared") == true)) then
        ApplySlotAttributes(btn, slot)
    end
    S.Visible(btn.nativeRunWrap, false)
    S.Visible(btn.nativeMissWrap, false)
    local wState, rem = EvalWeaponState(slot, meta, ctx.wpn, ctx.fromTick)
    local nomDur = (meta and meta.dur) or 1800
    btn._remSec = (wState == "active" and rem > 0) and rem or nil

    if wState == "unread" then
        CS.PaintFace(btn, "ready", "", 0, count, ctx.style)
    elseif wState == "active" then
        local lowLim = WeaponWarnLimit(meta, ctx.warnSec)
        local isLow = checksHere and rem > 0 and rem <= lowLim
        local tag = isLow and "amber" or "run"
        local timeTxt = FormatTime(rem)
        CS.PaintFace(btn, tag, timeTxt, rem > 0 and (rem / nomDur) or 1, count, ctx.style)
        st.soundFired[slot.id] = nil
        if isLow and hasStock and ctx.alive then
            ctx.lowN = ctx.lowN + 1
            ux.QueueHint(ctx, slot.id, ShortWord(slot.id), timeTxt, "amber")
        end
    elseif checksHere and hasStock and ctx.alive then
        ctx.missN = ctx.missN + 1
        CS.PaintFace(btn, "miss", "", 0, count, ctx.style)
        ux.QueueHint(ctx, slot.id, MissWord(slot.id), nil, "miss")
        ux.FireExpireSound(ctx, slot.id)
    else
        CS.PaintFace(btn, "ready", "", 0, count, ctx.style)
    end
end

function ux.UpdateAuraSlotOOC(ctx, slot, btn, count, meta, checksHere, hasStock)
    local locked = ctx.locked
    if locked == nil then locked = S.Locked() end
    if not locked and checksHere then
        local isZero = (count == 0)
        if st.pillZeroState[slot.id] ~= nil and st.pillZeroState[slot.id] ~= isZero then
            ctx.needPillRebuild = true
        end
    end
    S.Visible(btn.nativeRunWrap, false)
    S.Visible(btn.nativeMissWrap, false)
    local p = ui.warnPills[slot.id]
    if p then S.Visible(p.wrap, false) end

    local ids = BuffIdSet(slot.id, slot.mode)
    local aura = MatchBuffOOC(ids, ctx.auraMap)
    if aura then
        local rem = aura.rem or 0
        local dur = (aura.dur and aura.dur > 0) and aura.dur or ((meta and meta.dur) or 3600)
        local lowLim = math.min(ctx.warnSec, math.floor(dur * 0.5))
        local isLow = checksHere and rem > 0 and rem <= lowLim
        local tag = isLow and "amber" or "run"
        btn._remSec = rem > 0 and rem or nil
        local timeTxt = rem > 0 and FormatTime(rem) or ""
        CS.PaintFace(btn, tag, timeTxt, rem > 0 and (rem / dur) or 1, count, ctx.style)
        st.soundFired[slot.id] = nil
        if isLow and hasStock and ctx.alive then
            ctx.lowN = ctx.lowN + 1
            ux.QueueHint(ctx, slot.id, ShortWord(slot.id), timeTxt, "amber")
        end
    elseif checksHere and hasStock and ctx.alive then
        ctx.missN = ctx.missN + 1
        btn._remSec = nil
        CS.PaintFace(btn, "miss", "", 0, count, ctx.style)
        ux.QueueHint(ctx, slot.id, MissWord(slot.id), nil, "miss")
        ux.FireExpireSound(ctx, slot.id)
    else
        btn._remSec = nil
        CS.PaintFace(btn, "ready", "", 0, count, ctx.style)
    end
end

function ux.UpdateCombatSlot(ctx, slot, btn, count, checksHere, hasStock)
    -- In-combat secret auras: delegate to native Blizzard AuraContainers (zero secret reads)
    btn._remSec = nil
    local hasNative = rawget(btn, "_runBox") ~= nil
    CS.PaintFace(btn, "ready", "", 0, count, ctx.style)
    S.Visible(btn.nativeRunWrap, hasNative)
    local armMiss = hasNative and checksHere and hasStock and ctx.alive and not (ctx.inCombat and btn._seated)
    S.Visible(btn.nativeMissWrap, armMiss)
    local p = ui.warnPills[slot.id]
    if p then
        local showPill = armMiss and ctx.pillsOn and ctx.inCombat and p.capped ~= true
        S.Visible(p.wrap, showPill)
        if showPill then ctx.anyNativePill = true end
    end
end

local function SyncSlotCooldown(btn, itemID)
    local cdStart, cdDur = ItemCooldown(itemID)
    if cdStart > 0 and cdDur > 1.5 then
        if btn._cdStart ~= cdStart or btn._cdDur ~= cdDur then
            btn._cdStart, btn._cdDur, btn._cdActive = cdStart, cdDur, true
            btn.cd:SetCooldown(cdStart, cdDur)
        end
    elseif btn._cdActive ~= false then
        btn._cdStart, btn._cdDur, btn._cdActive = nil, nil, false
        if btn.cd.Clear then btn.cd:Clear() end
    end
end

local function UpdateSlotCooldowns()
    if not (Enabled() and ui.bar) then return end
    local slots = ux.BarSlots()
    for i = 1, #slots do
        local slot = slots[i]
        local btn = ui.slots[i]
        if btn and (btn._itemID == slot.id or not S.Locked()) then
            SyncSlotCooldown(btn, slot.id)
        end
    end
end

UpdateAll = function(fromTick)
    local en = Enabled()
    local locked = S.Locked()
    if st._eventsWanted ~= en and not locked then
        st._eventsWanted = en
        S.RegisterWanted()
    end
    if not en then
        if not locked then ApplySlotBindings(nil) end
        if ui.bar then
            if locked then
                S.Visible(ui.bar, false)
                st.pendingRebuild = true
            elseif ui.bar:IsShown() then
                ui.bar:Hide()
            end
        end
        if ui.warnHost then S.Visible(ui.warnHost, false) end
        if not locked then
            for id, p in pairs(ui.warnPills) do
                p.capped = true
                S.SetWarnNodeActive("cons_" .. tostring(id), false, true)
                S.Visible(p.wrap, false)
            end
            S.RelinkWarnStack()
        end
        ClearOldHints(EMPTY)
        if st.driver and st.driver:IsShown() then st.driver:Hide() end
        return
    end
    if not ui.bar and not locked then RebuildBar() end
    if not ui.bar then return end

    st.instKind = InstanceKind(fromTick)
    local slots = ux.BarSlots()
    local barShown = BarVisibleInContext(st.instKind, #slots)
    if not locked then
        ui.bar:SetShown(barShown)
        if barShown then ui.bar:SetAlpha(1) end
        if ui.bar.SetFrameStrata then
            pcall(ui.bar.SetFrameStrata, ui.bar, (st.unlocked or st.quickBind) and "DIALOG" or "MEDIUM")
        end
        if st.lastBarShown ~= barShown then
            st.lastBarShown = barShown
            ApplySlotBindings(slots)
        end
    else
        S.Visible(ui.bar, barShown or CS.HeldInCombat())
    end

    local secret = AurasSecret()
    local readBags = st.bagDirty
    local combatTick = (fromTick == true and secret and not readBags)
    local ctx = ux._updCtx
    ctx.style = st.layoutInfo and st.layoutInfo.style or BarStyle()
    ctx.warnSec = WarnSecs()
    ctx.alive = not S.PlayerDead()
    -- Lockdown can keep a bound button live. Only stock, timers and cooldowns
    -- follow it through a pause. Missing-buff checks (including sounds) stop now.
    local checkBuffs = Wanted()
    ctx.pillsOn = checkBuffs and Db().consumableWarnPills ~= false and Db().combatWarnings ~= false
    ctx.inCombat, ctx.locked, ctx.fromTick = S.inCombat, locked, fromTick == true
    ctx.wpn = nil
    ctx.auraMap = (not secret) and PlayerAurasOOC() or nil
    ctx.missN, ctx.lowN, ctx.consHintN = 0, 0, 0
    ctx.anyNativePill, ctx.needPillRebuild, ctx.playedSound = false, false, false

    for k in pairs(keepHintsBuf) do keepHintsBuf[k] = nil end
    local zeroN = 0
    local allBagsOk = true
    local hasWeapon = false
    local anyChecksHere = false
    local minRem, anyCd = nil, false

    local order = not ctx.inCombat and st.layoutInfo and st.layoutInfo.rowOrder
    for pos = 1, #slots do
        local i = order and order[pos] or pos
        local slot = slots[i]
        local btn = ui.slots[i]
        local kind, meta = ResolveKind(slot.id)
        if kind == "weapon" then
            if not hasWeapon then
                hasWeapon = true
                ctx.wpn = ns.ReadWeaponEnchants()
            end
        elseif combatTick then
            -- In-combat secret buff slots are driven natively by Blizzard AuraContainers;
            -- periodic combat ticks only need to poll weapon enchant slots.
            btn = nil
        end
        local checksHere = checkBuffs and SlotChecksHere(slot, st.instKind)
        if checksHere then anyChecksHere = true end
        if btn and (btn._itemID == slot.id or not locked) then
            local count = st.counts[slot.id]
            if readBags or count == nil then
                count = BagCount(slot.id)
                st.counts[slot.id] = count
                if count == nil then allBagsOk = false end
            end
            if count == 0 then zeroN = zeroN + 1 end

            if not fromTick or rawget(btn, "_cdActive") == true then
                SyncSlotCooldown(btn, slot.id)
            end
            if rawget(btn, "_cdActive") == true then anyCd = true end

            local hasStock = (count == nil or count > 0)

            if kind == "weapon" then
                ux.UpdateWeaponSlot(ctx, slot, btn, count, meta, checksHere, hasStock)
            elseif not secret then
                ux.UpdateAuraSlotOOC(ctx, slot, btn, count, meta, checksHere, hasStock)
            else
                ux.UpdateCombatSlot(ctx, slot, btn, count, checksHere, hasStock)
            end
            local rem = rawget(btn, "_remSec")
            if type(rem) == "number" and (not minRem or rem < minRem) then minRem = rem end
        end
    end

    if readBags and allBagsOk then st.bagDirty = false end
    if ctx.needPillRebuild and not locked then
        RebuildBar()
    end
    if not combatTick and ui.warnHost then S.Visible(ui.warnHost, ctx.anyNativePill) end
    ux.ShowHints(ctx)
    ClearOldHints(keepHintsBuf)
    st.missCount, st.lowCount = ctx.missN, ctx.lowN
    if not combatTick then st.zeroCount = zeroN end
    if not S.inCombat then
        local slowLim = math.max(305, (ctx.warnSec or 60) + 10)
        st.oocTickStep = (not anyCd and not st.learnPending and (minRem == nil or minRem > slowLim)) and 2.0 or C.TICK_OOC
    end
    SyncDriver(#slots > 0 and (S.inCombat and hasWeapon or (not S.inCombat and (barShown or anyChecksHere))))
end
-- Direct external CS.Update() calls mark auras dirty; the 0.5s OOC OnUpdate ticker calls UpdateAll() using the cached aura map.
CS.Update = function()
    st.auraDirty = true
    return UpdateAll()
end

-- ---------------------------------------------------------------------------------------------
-- OOC Self-Learning for custom/unlisted items (strictly player-owned auras or weapon enchants)
-- ---------------------------------------------------------------------------------------------
local function HandDiff(cur, prev)
    if cur.temp.has and (not prev.temp.has or cur.temp.id ~= prev.temp.id or (cur.temp.ms or 0) > (prev.temp.ms or 0) + 5000) then
        return "temp", cur.temp.id, cur.temp.ms or 0
    end
    if cur.imbue.has and (not prev.imbue.has or cur.imbue.id ~= prev.imbue.id or (cur.imbue.ms or 0) > (prev.imbue.ms or 0) + 5000) then
        return "imbue", cur.imbue.id, cur.imbue.ms or 0
    end
    return nil, nil, 0
end

local function TryLearnFromPending()
    local pend = st.learnPending
    if not pend or S.inCombat or AurasSecret() then return end
    if ns.Now() - pend.at > (pend.window or C.LEARN_WINDOW) then st.learnPending = nil; return end
    if Data and Data.Lookup and Data.Lookup(pend.id) then st.learnPending = nil; return end

    -- 1. Check if a new Temporary or Imbue weapon enchant appeared on MH or OH (separated by enchantType).
    if pend.canBeWeapon ~= false then
        local wNow = ns.ReadWeaponEnchants()
        if wNow and pend.wpn then
            local etype, eid, ms = HandDiff(wNow.mh, pend.wpn.mh)
            if not etype then etype, eid, ms = HandDiff(wNow.oh, pend.wpn.oh) end
            if etype then
                local lrn = LearnedMap(true)
                if lrn then
                    lrn[pend.id] = {
                        kind = "weapon",
                        enchantType = etype,
                        enchant = eid,
                        dur = math.max(60, math.floor(ms / 1000)),
                    }
                end
                st.learnPending = nil
                InvalidateCaches()
                RebuildBar()
                UpdateAll()
                NotifyList()
                return
            end
        end
    end

    -- 2. Check if a new timed player-owned aura appeared OOC (prefer pend.itemSpell if present; never learn dur==0 or Food eating aura).
    local aNow = ScanPlayerAurasOOC(true, true)
    if aNow and pend.auras then
        local function acceptAura(sid, info)
            if not (info and info.dur and info.dur > 0) then return false end
            local prev = pend.auras[sid]
            if prev and info.exp <= (prev.exp or 0) + 1 then return false end
            local inWellFed = Data and Data.WELL_FED_SET and Data.WELL_FED_SET[sid] == true
            if pend.isFood then
                if not (inWellFed or info.dur >= 300) then return false end
                local lrn = LearnedMap(true)
                if lrn then lrn[pend.id] = { kind = "food", buff = sid, dur = math.floor(info.dur) } end
            else
                local lrn = LearnedMap(true)
                if lrn then
                    lrn[pend.id] = { kind = inWellFed and "food" or "buff", buff = sid, dur = math.floor(info.dur) }
                end
            end
            st.learnPending = nil
            InvalidateCaches()
            st.auraDirty = true
            RebuildBar()
            UpdateAll()
            NotifyList()
            return true
        end
        if pend.itemSpell and aNow[pend.itemSpell] and acceptAura(pend.itemSpell, aNow[pend.itemSpell]) then
            return
        end
        for sid, info in pairs(aNow) do
            if acceptAura(sid, info) then return end
        end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Unlock, Font Refresh, Scale, Module Callbacks & /hc check
-- ---------------------------------------------------------------------------------------------
anchor.OnUnlock = function(on)
    st.unlocked = on == true
    if st.unlocked then
        ux.CancelDrag()
        if st.quickBind then ux.SetQuickBind(false, false) end
    end
    st.wasEnabled = Enabled()
    st.wasPills = Db().consumableWarnPills ~= false
    if Enabled() then
        if not S.Locked() then
            RebuildBar()
        else
            st.pendingRebuild = true
            if not st.unlocked then
                if ui.dropBtn then ui.dropBtn:Hide() end
                if st.noDropBandRects and ui.band and ui.band.Layout then
                    ui.band:Layout(st.noDropBandRects, BarBg(), C.PAD)
                end
            end
        end
    end
    UpdateAll()
end

anchor.OnMove = function()
    if ui.bar and anchor.frame and not S.Locked() then
        ui.bar:ClearAllPoints()
        ui.bar:SetPoint("TOPLEFT", anchor.frame, "TOPLEFT", 0, 0)
    end
end

function CS.RefreshFonts()
    if S.Locked() then return end
    for i = 1, #ui.slots do
        local b = ui.slots[i]
        if b then
            if b.timeFs then pcall(ns.SetFont, b.timeFs, ns.UI.TYPE.MICRO, "OUTLINE") end
            if b.keyFs then pcall(ns.SetFont, b.keyFs, ns.UI.TYPE.MICRO, "OUTLINE") end
            if b.countChip and b.countChip.text then pcall(ns.SetFont, b.countChip.text, ns.UI.TYPE.MICRO, "OUTLINE") end
            if b.under and b.under.text then
                pcall(ns.SetFont, b.under.text, TimerSize(b._iconSize), "OUTLINE")
            end
        end
    end
    if ui.dropBtn and ui.dropBtn.plus then pcall(ns.SetFont, ui.dropBtn.plus, ns.UI.TYPE.STATUS, "") end
    if ui.dragRowBox and ui.dragRowBox.label then pcall(ns.SetFont, ui.dragRowBox.label, ns.UI.TYPE.MICRO, "OUTLINE") end
    if ui.kbBanner then
        if ui.kbBanner.title then pcall(ns.SetFont, ui.kbBanner.title, ns.UI.TYPE.MICRO, "") end
        if ui.kbBanner.sub then pcall(ns.SetFont, ui.kbBanner.sub, ns.UI.TYPE.MICRO, "") end
        if ui.kbBanner.done and ui.kbBanner.done.lbl then pcall(ns.SetFont, ui.kbBanner.done.lbl, ns.UI.TYPE.MICRO, "") end
    end
    if ui.keyProbe and ui.bar and Enabled() then RebuildBar(); UpdateAll() end
end

function CS.OnListChange(fn) st.onListChange = fn end
function CS.OnCombatStart(fn) st.onCombatStart = fn end
NotifyList = function()
    if type(st.onListChange) == "function" then pcall(st.onListChange) end
end

local function CheckCursorItem()
    if S.inCombat or type(_G.GetCursorInfo) ~= "function" then return end
    local ok, kind = pcall(_G.GetCursorInfo)
    local has = ok and kind == "item" or false
    if has ~= st.cursorItem then
        st.cursorItem = has
        if Enabled() and not S.Locked() then
            if not st.unlocked and #ux.BarSlots() >= C.MAX_SLOTS then
                UpdateAll()
            else
                RebuildBar()
                UpdateAll()
            end
        end
    end
end

function m.OnEvent(_, event, a1, _, a3)
    if event == "UNIT_AURA" then
        if S.inCombat or not (Plain(a1) and a1 == "player") then return end
        if not Enabled() then return end
        st.auraDirty = true
        if st.learnPending then TryLearnFromPending() end
        UpdateAll()
        return
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local pend = st.learnPending
        if not pend or not (Plain(a1) and a1 == "player") or not Enabled() then return end
        local sid = Num(a3) and a3 or nil
        if pend.itemSpell and sid and sid ~= pend.itemSpell then
            -- Unrelated player cast (class buff, mount, imbue): cancel learning immediately.
            st.learnPending = nil
        else
            if not pend.extended then
                pend.extended = true
                pend.at = ns.Now()
            end
            ns.After(0.25, TryLearnFromPending)
        end
        return
    elseif event == "BAG_UPDATE_COOLDOWN" then
        UpdateSlotCooldowns()
        return
    end
    if event == "BAG_UPDATE_DELAYED" and CS.listOpen then NotifyList() end
    if event == "GET_ITEM_INFO_RECEIVED" then
        if not (Enabled() or CS.listOpen) then return end
        if Num(a1) then
            st.unknownCache[a1] = nil
            local hadNeed = needItemInfo[a1] ~= nil
            needItemInfo[a1] = nil
            if not S.Locked() then
                if Enabled() and HasSlotId(a1) then
                    st.shortCache[a1] = nil
                    st.missWordCache[a1] = nil
                    st.idSetCache[a1] = nil
                    st.idSetCache[-a1] = nil
                    st.idKeyCache[a1] = nil
                    st.idKeyCache[-a1] = nil
                    RebuildBar()
                    UpdateAll()
                    NotifyList()
                elseif CS.listOpen and (hadNeed or ItemStillReferenced(a1)) then
                    st.shortCache[a1] = nil
                    st.missWordCache[a1] = nil
                    NotifyList()
                elseif Enabled() and ItemStillReferenced(a1) then
                    NotifyList()
                end
                if hadNeed and next(needItemInfo) == nil and S.registered and S.registered.GET_ITEM_INFO_RECEIVED and S.RegisterWanted then
                    S.RegisterWanted()
                end
            elseif hadNeed and next(needItemInfo) == nil then
                st.pendingItemInfoEvent = true
            end
        end
        return
    end
    if not Enabled() then return end
    if event == "CURSOR_CHANGED" then
        CheckCursorItem()
    elseif event == "BAG_UPDATE_DELAYED" then
        st.bagDirty = true
        UpdateAll()
    elseif event == "UNIT_INVENTORY_CHANGED" then
        if Plain(a1) and a1 == "player" then
            st.wpnSlotCache[16], st.wpnSlotCache[17] = nil, nil
            if st.learnPending then TryLearnFromPending() end
            UpdateAll()
        end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        for k in pairs(st.soundFired) do st.soundFired[k] = nil end
        st.bagDirty = true
        st.auraDirty = true
        if not S.Locked() then
            RebuildBar()
            PlaceWarnHost()
        else
            st.pendingRebuild = true
        end
        UpdateAll()
    elseif event == "PLAYER_MOUNT_DISPLAY_CHANGED" or event == "PLAYER_ALIVE"
        or event == "PLAYER_UNGHOST" or event == "PLAYER_DEAD" then
        st.auraDirty = true
        UpdateAll()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_EQUIPMENT_CHANGED" then
        if event == "PLAYER_ENTERING_WORLD" then SyncSpec(false) end
        st.wpnSlotCache[16], st.wpnSlotCache[17] = nil, nil
        st.bagDirty = true
        st.auraDirty = true
        if not S.Locked() then
            RebuildBar()
            PlaceWarnHost()
        else
            st.pendingRebuild = true
        end
        UpdateAll()
        if event == "PLAYER_ENTERING_WORLD" then NotifyList() end
    end
end

function m.OnCombat(_, entering)
    if not Enabled() and not ui.bar and not (st.driver and st.driver:IsShown()) then
        if not entering then
            ux.ReleaseQuickBindKeyboard()
            if st.pendingSpecSync then SyncSpec(false) end
            if st.pendingItemInfoEvent then
                st.pendingItemInfoEvent = false
                if S.RegisterWanted then S.RegisterWanted() end
            end
            NotifyList()
        else
            if st.quickBind then ux.SetQuickBind(false, false) end
            if type(st.onCombatStart) == "function" then pcall(st.onCombatStart) end
        end
        return
    end
    if not entering then
        ux.ReleaseQuickBindKeyboard()
        st.bagDirty = true
        st.auraDirty = true
        st.retryCount = 0
        if st.pendingSpecSync then SyncSpec(false) end
        if st.pendingRebuild then RebuildBar() end
        if st.pendingItemInfoEvent then
            st.pendingItemInfoEvent = false
            if S.RegisterWanted then S.RegisterWanted() end
        end
        PlaceWarnHost()
        UpdateAll()
        NotifyList()
        return
    end
    st.learnPending = nil
    ux.CancelDrag()
    if st.quickBind then ux.SetQuickBind(false, false) end
    if type(st.onCombatStart) == "function" then pcall(st.onCombatStart) end
    if st.cursorItem or (ui.dropBtn and ui.dropBtn:IsShown()) then
        st.cursorItem = false
        st.pendingRebuild = true
        if ui.dropBtn then ui.dropBtn:Hide() end
        if st.noDropBandRects and ui.band and ui.band.Layout then
            ui.band:Layout(st.noDropBandRects, BarBg(), C.PAD)
        end
    end
    UpdateAll()
end

function m.OnSpec()
    if not S.Locked() then PlaceWarnHost() end
end

local function SyncOption(inCombat)
    local nowOn = Enabled()
    local nowPills = Db().consumableWarnPills ~= false
    local toggled = (st.wasEnabled ~= nil and st.wasEnabled ~= nowOn)
        or (st.wasPills ~= nil and st.wasPills ~= nowPills)
    st.wasEnabled, st.wasPills = nowOn, nowPills
    InvalidateCaches()
    st.bagDirty = true
    st.auraDirty = true
    st.retryCount = 0
    if not inCombat and not S.Locked() then
        RebuildBar()
        PlaceWarnHost()
        if toggled and ns.unlocked then
            pcall(S.SetUnlocked, true)
        end
    else
        if ui.band and ui.band.SetShown then ui.band:SetShown(BarBg()) end
        st.pendingRebuild = true
    end
    UpdateAll()
    NotifyList()
end

function m.OnProfile()
    if not Enabled() and not st.wasEnabled and not ui.bar then
        -- The menu can edit a disabled bar. Keep its saved sets on the
        -- current spec without creating or updating any dock buttons.
        if (st.activeSpec or Db().consumableSlots) and SyncSpec(false) and CS.listOpen then NotifyList() end
        return
    end
    SyncSpec(false)
    SyncOption(S.Locked())
end

function m.OnOption(_, key)
    if not S.Locked() then
        -- Other bars can change how much space is available. Keep the
        -- layout pass unless the edit only affects sounds or an independent list.
        if key and (key:sub(1, 3) == "snd" or key:sub(1, 2) == "rd" or key:sub(1, 7) == "trinket"
            or key == "keybind" or key == "soundChannel") then return end
        return m.OnProfile()
    end
    if not key or key == "warningsOnly" or key:sub(1, 10) == "consumable" or key == "globalScale" or key == "combatWarnings"
        or key == "warningScale" or key:sub(1, 2) == "cg" or key == "combatGuard" or key == "protNoRF"
        or key == "raidMana" or key == "protOffTank" or key == "hunterAspectWarn" or key == "hunterPetLow" then
        SyncOption(true)
    end
end
m.OnOptionCombat = m.OnOption

function m.State()
    if not Enabled() then return false, "option:consumables" end
    return true, nil
end

function m.Check(_, add)
    local slots = ux.BarSlots()
    local reqN, wpnN, keyN = 0, 0, 0
    local diag = {}
    for i = 1, #slots do
        local s = slots[i]
        local k = ResolveKind(s.id)
        if s.mode == "req" then reqN = reqN + 1 end
        if k == "weapon" then wpnN = wpnN + 1 end
        if s.key then keyN = keyN + 1 end
        if i <= 12 then
            local b = ui.slots[i]
            local err = st.nativeFailed[s.id]
            local handTag = k == "weapon" and ("/" .. tostring(s.hand or 16)) or ""
            diag[#diag + 1] = ("%d:%s/%s/%s%s:%s:%s%s"):format(
                s.id, k:sub(1, 1), s.mode:sub(1, 1), EffectiveScope(s):sub(1, 1), handTag,
                tostring(st.counts[s.id] or "?"),
                tostring(b and b._stateTag or "-"),
                err and ("!" .. tostring(err):sub(1, 20)) or ""
            )
        end
    end
    local builtN, failN, lrnN = 0, 0, 0
    for _ in pairs(st.nativeBuilt) do builtN = builtN + 1 end
    for _ in pairs(st.nativeFailed) do failN = failN + 1 end
    local lrn = LearnedMap(false)
    if lrn then for _ in pairs(lrn) do lrnN = lrnN + 1 end end
    local cfgSrc = "-"
    if type(ns.ActiveTalentConfigID) == "function" then
        local _, src = ns.ActiveTalentConfigID()
        if src then cfgSrc = src end
    end
    add("on=" .. TF(Enabled()))
    add(("%s/%s/%s"):format(BarStyle(), BarLayout(), RowAlign()))
    add(("bg=%s sz=%d sc=%.2f"):format(TF(BarBg()), SlotSize(), Scale()))
    local info = st.layoutInfo
    if info then add(("bar=%dx%d timers=%d"):format(info.barW, info.barH, info.timedRows)) end
    local fitted, saved = CS.FittedPercent()
    if fitted then add(("fit=%d/%d"):format(fitted, saved)) end
    add(("spec=%s(%s) sets=%d"):format(ActiveSpec(), tostring(st.specSource or "-"), SavedSetCount()))
    add(("keys=%d kb=%s cfg=%s"):format(keyN, TF(st.quickBind), cfgSrc))
    if st.pendingKbRestore then add("bindings=paused") end
    add(("scope=%s show=%s inst=%s"):format(GlobalScope(), ShowRule(), tostring(st.instKind)))
    add(("pills=%s wm=%d"):format(TF(Db().consumableWarnPills ~= false), math.floor(WarnSecs() / 60)))
    add(("slots=%d req=%d wpn=%d zero=%d miss=%d low=%d"):format(
        #slots, reqN, wpnN, st.zeroCount, st.missCount, st.lowCount
    ))
    add(("nat=%d/%d cls=%s rty=%d lrn=%d pnd=%s"):format(
        builtN, failN, TF(st.aurasClosed), st.retryCount, lrnN, TF(st.pendingRebuild)
    ))
    if wpnN > 0 then
        local w = ns.ReadWeaponEnchants()
        if not w then
            add("wpn=unread")
        else
            local function fmtHand(h)
                if w.legacy then
                    return h.has and ("a" .. tostring(h.id or "*")) or "-"
                end
                local p = {}
                if h.temp.has then p[#p + 1] = "t" .. tostring(h.temp.id or "*") end
                if h.imbue.has then p[#p + 1] = "i" .. tostring(h.imbue.id or "*") end
                return #p > 0 and table.concat(p, ",") or "-"
            end
            local tag = "mh:" .. fmtHand(w.mh)
            if w.oh.has or w.oh.temp.has or w.oh.imbue.has then tag = tag .. " oh:" .. fmtHand(w.oh) end
            if w.legacy then tag = tag .. "/leg" end
            add("wpn=" .. tag)
        end
    end
    if #diag > 0 then
        add("list:")
        for i = 1, #diag do add(diag[i]) end
    end
end

CS.RebuildBar = RebuildBar
CS.BarStyle = BarStyle
CS.BarLayout = BarLayout
CS.RowAlign = RowAlign
CS.BarBg = BarBg
CS.MaxRowsForLayout = MaxRowsForLayout
CS.SlotSize = SlotSize
CS.GlobalScope = GlobalScope
CS.ShowRule = ShowRule
CS.Scale = Scale
CS.Enabled = Enabled

return CS
