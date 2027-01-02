-- Trinkets.lua: optional trinket menu for all 9 classes in WoW Forever (16001).
--
-- Features:
--   * Two-slot dock for inventory slots 13 and 14 (horizontal or vertical) on SecureActionButtonTemplate
--     (useOnKeyDown = false, *type1 = "item", *item1 = "13"/"14"), with Quick Bind (/hc kb, /hc tkb) and
--     /hc unlock (anchor "trinkets", free or magnetic docking).
--   * Five states on each slot:
--       - Ready (on-use): plain icon; a small green light at its foot as an option (never on passive trinkets)
--       - Active buff: remaining seconds in green (Forever catalog + out-of-combat learning)
--       - 30 s equip / shared cooldown: amber foot bar (kept apart from long cooldowns)
--       - Cooldown: icon gray under a light radial sweep + HIVE timer numerals
--       - Combat/cast/death queue: the trinket to come as a mini icon, top left (swaps on the first frame OOC)
--   * Flyout (also in combat, to queue swaps):
--       - Left click swaps or queues into the hovered dock slot, right click into the other slot
--       - Compact grid and detail list views, one-click presets (per spec), favorites (Ctrl+click),
--         hidden items (Alt+click; the Hidden toggle shows them again, faded),
--         WoW's own item tooltip with at most two lines of ours (Shift compares, as everywhere).
--   * Auto-queue per slot and spec: priority order, never takes off a trinket whose use is still running
--     (own buff, summoned helper, follow-up buff; + manual delay),
--     stop anchor, 30-second pre-swap rule, pause with Alt+right click on a dock slot.
--   * Optional mount auto-swap (Carrot on a Stick / custom mount trinket), restored on dismount or combat.
--   * Creates no frames and registers no events at load time.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L
local TD = ns.TrinketsData

local TRK = {}
ns.Trinkets = TRK

local C = {
    SLOTS = { 13, 14 },
    GAP_MAX = 20,           -- trinketGap: the room between the two; none unless chosen, then one black line for both
    PAD = 4,
    FOOT_H = 3,
    -- On cooldown half the colour and a lighter sweep: which trinket it is stays plain to see.
    SWIPE_ALPHA = 0.4,
    CD_GRAY = 0.5,          -- the flyout's icons
    DOCK_GRAY = 0.8,        -- the dock's, on cooldown: hardly any colour, still plain to tell which one it is
    DOCK_SHADE = 0.9,
    DOT = 16, DOT_AT = -1,  -- the light of a ready trinket with its glow, and how far from the corner
    PLATE_ALPHA = 0.92,     -- the plate behind both, as the windows'
    DEFAULT_SIZE = 40,
    MIN_SIZE = 36,
    MAX_SIZE = 48,
    DEFAULT_X = -360,       -- left of the tank cooldowns and the shaman's reminders, free for every spec
    DEFAULT_Y = -96,
    TICK_OOC = 0.25,
    TICK_COMBAT = 0.25,
    RETRY_DELAY = 0.35,
    RETRY_MAX = 8,
    RETRY_PAUSE = 5,        -- then a new round of tries this long after the last one
    REFUSED_PAUSE = 30,     -- one single try this often where the client gave the trinket back
    FLYOUT_GRACE = 0.36,
    MAX_FLYOUT = 36,       -- per page of icons
    LIST_ROWS = 12,
    MAX_QUEUE = 12,
    MAX_PRESETS = 4,
    ICON_FALLBACK = "Interface\\Icons\\INV_Jewelry_Talisman_01",
    LEARN_WINDOW = 2.5,
    SPEC_SETTLE = 3,        -- a spec has to stand this long before its list swaps anything
    WORLD_SETTLE = 5,       -- no automatic swap this soon after a loading screen, a login or a /reload
    ZERO_CONFIRM = 10,      -- a cooldown that vanished before its time has to stay gone this long to count as ready
    ZERO_GAP = 2,           -- longer without a look at it (a loading screen, a fight) and that time starts anew
    HOLD_MARGIN = 2,        -- grace after an effect only the clock can follow (helper lands, follow-up buff starts)
    UNKNOWN_HOLD = 90,      -- trinket with a use nobody described yet: as long as the longest combat helper lives
}
TRK.CONST = C

S.Text({
    TRK_PAGE = { "Trinket Menu", "Trinket-Menü" },
    TRK_PAGE_SUB = { "Swap trinkets with a click", "Trinkets per Klick wechseln" },
    TRK_ANCHOR = { "Trinket Menu", "Trinket-Menü" },
    TRK_SEC_MAIN = { "Keys", "Tasten" },
    TRK_KB_BTN = { "Quick Bind", "Tasten belegen" },
    TRK_KB_START = { "Start", "Starten" },
    TRK_KB_TIP = {
        "Hover a trinket and press a key, Mouse 3–5 or the wheel. Right-click clears, ESC exits.",
        "Fahr über ein Trinket und drück eine Taste, Maus 3–5 oder das Mausrad. Rechtsklick löscht, ESC beendet.",
    },
    TRK_KB_TITLE = { "QUICK BIND", "TASTEN BELEGEN" },
    TRK_KB_HINT = {
        "Hover & press a key · Right-click clears · ESC exits",
        "Maus drauf & Taste drücken · Rechtsklick löscht · ESC beendet",
    },
    TRK_KB_ON = {
        "Quick Bind is on. Hover a trinket and press a key. Right-click clears, ESC exits.",
        "Tasten belegen ist an. Fahr über ein Trinket und drück eine Taste. Rechtsklick löscht, ESC beendet.",
    },
    TRK_KB_OFF = { "Quick Bind is off.", "Tasten belegen ist aus." },
    TRK_KB_COMBAT = { "Quick Bind doesn't work in combat.", "Tasten belegen geht nicht im Kampf." },
    TRK_KB_OFF_ERR = {
        "Turn on Trinket Menu first under /hc > Trinket Menu.",
        "Schalte erst das Trinket-Menü unter /hc > Trinket-Menü ein.",
    },
    TRK_KB_BOUND_FMT = { "%s: %s", "%s: %s" },
    TRK_KB_CLEARED_FMT = { "%s: cleared", "%s: gelöscht" },
    TRK_KB_INVALID = { "This key can't be bound", "Diese Taste geht nicht" },
    TRK_HELD = { "Trinkets stay until the fight is over.", "Die Trinkets bleiben, bis der Kampf vorbei ist." },

    TRK_SEC_LOOK = { "Look & List", "Aussehen & Auswahl" },
    TRK_LAYOUT = { "Orientation", "Ausrichtung" },
    TRK_LAYOUT_TIP = { "", "" },
    TRK_LAYOUT_ROW = { "Side by Side", "Nebeneinander" },
    TRK_LAYOUT_COL = { "Stacked", "Übereinander" },
    TRK_SLOT_SIZE = { "Icon Size", "Symbolgröße" },
    TRK_GAP = { "Space Between", "Abstand" },
    TRK_GAP_TIP = { "At 0 both trinkets share one frame.", "Bei 0 teilen sich beide einen Rahmen." },
    TRK_SLOT_SIZE_TIP = { "", "" },
    TRK_BG = { "Background", "Hintergrund" },
    TRK_BG_TIP = { "", "" },
    TRK_TRIGGER = { "Open List", "Öffnen mit" },
    TRK_TRIGGER_TIP = {
        "The list shows the trinkets in your bags. For Shift, hold the key as you move over a slot.",
        "Die Auswahl zeigt die Trinkets aus deinen Taschen. Bei Shift hältst du die Taste beim Drüberfahren gedrückt.",
    },
    TRK_TRIG_HOVER = { "Mouse Over", "Drüberfahren" },
    TRK_TRIG_CLICK = { "Right-click", "Rechtsklick" },
    TRK_TRIG_SHIFT = { "Shift", "Shift" },
    TRK_VIEW = { "List Style", "Auswahl zeigt" },
    TRK_VIEW_TIP = {
        "With names you also see which ones are ready.",
        "Mit Namen siehst du auch, welche bereit sind.",
    },
    TRK_VIEW_GRID = { "Icons Only", "Nur Symbole" },
    TRK_VIEW_LIST = { "With Names", "Mit Namen" },
    TRK_SHOW_BUFF = { "Buff Timer", "Buff-Timer" },
    TRK_SHOW_BUFF_TIP = { "In green, with a bar below.", "In Grün, mit Balken darunter." },
    TRK_SHOW_EQ = { "Mark Short Lockouts", "Kurze Sperren markieren" },
    TRK_SHOW_EQ_TIP = {
        "Amber for the 30 seconds after equipping and for trinkets that lock each other.",
        "Orange für die 30 Sekunden nach dem Anlegen und für Trinkets, die sich gegenseitig sperren.",
    },
    TRK_SHOW_READY = { "Mark Ready Trinkets", "Bereite Trinkets markieren" },
    TRK_SHOW_READY_TIP = {
        "A small green dot, only for trinkets you can click.",
        "Ein kleiner grüner Punkt, nur bei Trinkets zum Anklicken.",
    },
    TRK_SCALE = { "Trinket Menu", "Trinket-Menü" },
    TRK_SCALE_TIP = { "", "" },

    TRK_SEC_AQ = { "Automatic Swaps", "Automatisch wechseln" },
    TRK_SPEC_TAB_ACTIVE = {
        "Your current spec. Lists, saved pairs, favorites and hidden trinkets switch with it.",
        "Dein aktueller Spec. Listen, gespeicherte Paare, Favoriten und versteckte Trinkets wechseln mit.",
    },
    TRK_SPEC_TAB_TIP = { "", "" },
    TRK_COPY = { "Copy from", "Kopieren von" },
    TRK_COPY_TIP = {
        "Takes over lists, saved pairs, favorites and hidden trinkets.",
        "Übernimmt Listen, gespeicherte Paare, Favoriten und versteckte Trinkets.",
    },
    TRK_COPY_SURE = { "Replace %s?", "%s ersetzen?" },
    TRK_COPY_AGAIN = { "Click again to replace.", "Zum Ersetzen noch mal klicken." },
    TRK_AQ_SLOT13 = { "Swap Trinket 1", "Trinket 1 wechseln" },
    TRK_AQ_SLOT14 = { "Swap Trinket 2", "Trinket 2 wechseln" },
    TRK_AQ_TIP = {
        "Equips the first ready trinket out of combat. Waits for active buffs and summons, so your Battle Chicken "
            .. "finishes.",
        "Legt außerhalb des Kampfs das erste bereite Trinket an. Wartet auf Buffs und Helfer wie dein Kampfhuhn.",
    },
    TRK_PRESWAP = { "Swap 30 Seconds Early", "30 Sekunden früher wechseln" },
    TRK_PRESWAP_TIP = {
        "A new trinket is locked for 30 seconds anyway, so you only wait once.",
        "Ein neues Trinket ist sowieso 30 Sekunden gesperrt. So wartest du nur einmal.",
    },
    TRK_AQ_ADD_EQUIP = { "+ Equipped", "+ Angelegtes" },
    TRK_AQ_ADD_BAG = { "+ From Bags", "+ Aus Taschen" },
    TRK_AQ_STOP = { "Stop", "Stopp" },
    TRK_AQ_STOP_LABEL = { "Auto-swap stops here", "Automatik endet hier" },
    TRK_AQ_EMPTY = {
        "Still empty. Put trinkets you click on top and a passive one last.",
        "Noch leer. Trinkets zum Anklicken nach oben, ein passives ans Ende.",
    },
    TRK_AQ_CLEAR = { "Clear List", "Liste leeren" },
    TRK_AQ_CLEAR_NOW = { "Clear Now", "Jetzt leeren" },
    TRK_AQ_LIST = { "Priority List", "Prioritätsliste" },
    TRK_AQ_LIST_TIP = {
        "The first ready one from the top gets equipped. Stop ends the search there.",
        "Von oben wird das erste bereite angelegt. Bei Stopp ist die Suche zu Ende.",
    },

    TRK_PRESET_EMPTY = { "Empty", "Leer" },
    TRK_PRESET_SAVED = { "Trinket pair saved: %s", "Trinket-Paar gespeichert: %s" },

    TRK_SEC_MOUNT = { "Riding", "Beim Reiten" },
    TRK_MOUNT_SWAP = { "Mount Trinket", "Reit-Trinket" },
    TRK_MOUNT_SWAP_TIP = {
        "Swaps in when you mount and back when you dismount. Waits if your current trinket is still active.",
        "Wechselt beim Aufsitzen rein und beim Absitzen zurück. Ist dein aktuelles Trinket noch aktiv, wartet es.",
    },
    TRK_MOUNT_SLOT = { "Replaces", "Ersetzt" },
    TRK_MOUNT_SLOT_TIP = { "", "" },
    TRK_SLOT1 = { "Trinket 1", "Trinket 1" },
    TRK_SLOT2 = { "Trinket 2", "Trinket 2" },
    TRK_MOUNT_NOINST = { "Not in Dungeons & Raids", "Nicht in Dungeons & Raids" },
    TRK_MOUNT_NOINST_TIP = {
        "For Zul'Gurub or AQ40, where you can ride inside.",
        "Für Zul'Gurub oder AQ40, wo du drinnen reiten kannst.",
    },
    TRK_GUARD_NOTE = {
        "The MOUNT TRINKET warning has its own switch under Warnings.",
        "Die Warnung MOUNT TRINKET hat ihren eigenen Schalter unter Warnungen.",
    },
    TRK_HIDDEN = { "Hidden Trinkets", "Versteckte Trinkets" },
    TRK_RESET_HIDDEN = { "Show All Hidden (%d)", "Alle wieder zeigen (%d)" },
    TRK_RESET_HIDDEN_TIP = { "", "" },

    -- Flyout & HUD labels
    TRK_FLY_HIDDEN = { "Hidden (%d)", "Versteckt (%d)" },
    TRK_FLY_PIN = { "Pin", "Pin" },
    TRK_FLY_GRID = { "Icons", "Symbole" },
    TRK_FLY_LIST = { "Names", "Namen" },
    TRK_FLY_EMPTY = { "No other trinkets in your bags", "Keine weiteren Trinkets in den Taschen" },
    TRK_FLY_COMBAT = { "After Combat", "Nach dem Kampf" },
    TRK_FLY_SWAP = { "Swaps Now", "Wechselt sofort" },
    TRK_TIP_PASSIVE = { "Passive", "Passiv" },
    TRK_TIP_READY = { "Ready", "Bereit" },
    TRK_TIP_QUEUED = {
        "Next for Trinket %d (click again to cancel)",
        "Vorgemerkt für Trinket %d (noch mal klicken bricht ab)",
    },
    TRK_TIP_AQ_ON = { "Automatic swaps on (Alt+Right-click pauses)", "Automatik an (Alt+Rechtsklick pausiert)" },
    TRK_TIP_AQ_PAUSED = {
        "Automatic swaps paused (Alt+Right-click resumes)",
        "Automatik pausiert (Alt+Rechtsklick setzt fort)",
    },
    TRK_TIP_AQ_HOLD = {
        "Still working, so automatic swaps wait",
        "Wirkt noch, die Automatik wartet so lange",
    },
    TRK_SLOT_NAME_13 = { "Trinket 1", "Trinket 1" },
    TRK_SLOT_NAME_14 = { "Trinket 2", "Trinket 2" },
    TRK_BIND_13 = { "Trinket 1", "Trinket 1" },
    TRK_BIND_14 = { "Trinket 2", "Trinket 2" },
    TRK_BIND_TIP = { "Uses the trinket, in combat too.", "Benutzt das Trinket, auch im Kampf." },
    TRK_MOUNT_PICK = { "Which One", "Welches" },
    TRK_MOUNT_AUTO = { "Auto (Carrot)", "Auto (Karotte)" },
    TRK_MOUNT_USE_EQ = { "Use Equipped", "Angelegtes nehmen" },
    TRK_MOUNT_RESET = { "Auto", "Auto" },
    TRK_MOUNT_PICK_TIP = {
        "Auto takes Carrot on a Stick from your bags. Use Equipped takes the one you're wearing now.",
        "Auto nimmt die Karotte am Stiel aus deinen Taschen. „Angelegtes nehmen“ nimmt das, was du gerade trägst.",
    },
    TRK_TIP_QUEUE_FMT = { "Next: %s", "Danach: %s" },
    TRK_TIP_CANCEL = { "Shift+Right-click cancels", "Shift+Rechtsklick bricht ab" },
    TRK_TIP_OPEN = { "Right-click for your other trinkets", "Rechtsklick für deine anderen Trinkets" },
    TRK_TIP_FAV_HIDE = { "Ctrl+Click marks a favorite, Alt+Click hides it", "Strg+Klick merkt es als Favorit, Alt+Klick versteckt es" },
    TRK_TIP_PRESET = { "Right-click saves the pair you're wearing", "Rechtsklick speichert dein angelegtes Paar" },
    TRK_FLY_SWAP_BTN = { "1 ↔ 2", "1 ↔ 2" },
    TRK_FLY_SWAP_TIP = {
        "Trinket 1 and 2 trade places. In combat right after the fight.",
        "Trinket 1 und 2 tauschen die Plätze. Im Kampf direkt danach.",
    },
    TRK_PRESET_EMPTY_TIP = {
        "Empty. Right-click saves your two current trinkets.",
        "Leer. Rechtsklick speichert deine zwei aktuellen Trinkets.",
    },
    TRK_AQ_PICK_HINT = { "Add a Trinket", "Trinket hinzufügen" },
})

TRK.BIND_13 = "CLICK HIVECombatTrinketSlot13:LeftButton"
TRK.BIND_14 = "CLICK HIVECombatTrinketSlot14:LeftButton"
_G["BINDING_NAME_" .. TRK.BIND_13] = L.TRK_BIND_13
_G["BINDING_NAME_" .. TRK.BIND_14] = L.TRK_BIND_14

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    PLAYER_EQUIPMENT_CHANGED = true,
    BAG_UPDATE_DELAYED = true,
    BAG_UPDATE_COOLDOWN = true,
    SPELL_UPDATE_COOLDOWN = true,
    UNIT_SPELLCAST_SUCCEEDED = true,
    UNIT_SPELLCAST_STOP = true,
    UNIT_SPELLCAST_CHANNEL_STOP = true,
    UNIT_SPELLCAST_INTERRUPTED = true,
    PLAYER_ALIVE = true,
    PLAYER_UNGHOST = true,
    PLAYER_DEAD = true,
    ITEM_UNLOCKED = true,
    LOOT_OPENED = true,
    LOOT_CLOSED = true,
    EQUIP_BIND_CONFIRM = true,
    EQUIP_BIND_TRADEABLE_CONFIRM = true,
    EQUIP_BIND_REFUNDABLE_CONFIRM = true,
    PLAYER_CONTROL_GAINED = true,
    PLAYER_MOUNT_DISPLAY_CHANGED = true,
    UNIT_AURA = true,
    UPDATE_BINDINGS = true,
}

local DEFAULT_PRESET_NAMES = { "Raid", "Trash", "PvP", "Farm" }

local m = S.Module({
    key = "trinkets",
    classes = nil,
    defaults = {
        trinketMenu = false,
        trinketLayout = "row",
        trinketSlotSize = C.DEFAULT_SIZE,
        trinketGap = 0,
        trinketScale = 1,
        trinketBg = true,
        trinketFlyoutTrigger = "click",
        trinketFlyoutView = "grid",
        trinketShowBuff = true,
        trinketShowEquipCd = true,
        trinketShowReady = false,
        trinketPreSwap30 = true,
        trinketMountSwap = false,
        trinketMountSlot = 14,
        trinketMountNoInst = false,
        trinketsX = C.DEFAULT_X,
        trinketsY = C.DEFAULT_Y,
    },
    events = EVENTS,
})
TRK.module = m
S.Want(EVENTS)

-- Runtime state (zero frames at load).
local st = {
    active = false,
    heldInCombat = false,
    pendingActivate = false,
    unlocked = false,
    quickBind = false,
    inLoot = false,
    hoverSlot = 13,
    flyoutOpen = false,
    flyoutPinned = false,
    showHidden = false,
    wasMounted = false,
    queue = {},            -- [13|14] = itemID
    queueAuto = {},        -- [13|14] = itemID the priority list queued itself (never a pick of the player)
    aqPaused = {},         -- [13|14] = true
    equipAt = {},          -- [13|14] = timestamp
    worldAt = nil,         -- last PLAYER_ENTERING_WORLD
    cdEnd = {},            -- [itemID] = end of its cooldown as last read (aq.Rem)
    zeroSeen = {},         -- [itemID] = last look at that
    retryAt = nil,         -- last quick retry of a queued swap
    waitWhy = nil,         -- why the queued swap has not gone through yet (/hc check)
    asked = {},            -- [itemID] = the client asked whether to bind it: not asked for again unless the player picks it
    ownPick = {},           -- [slot] = itemID the player picked last, not the list or the mount swap
    trying = nil,          -- itemID while PerformSwap has it in hand
    tried = nil,           -- { itemID, at } of the last try
    refused = false,       -- the last try was turned down with the trinket on the cursor, not merely locked
    zeroAt = {},           -- [itemID] = since when the client calls it ready although cdEnd is still ahead
    buffEnd = {},          -- [13|14] = { itemID, start, dur, endAt, spellID }
    buffEndedAt = {},      -- [13|14] = { itemID, start } when early OOC buff cancel confirmed
    castAt = {},           -- [13|14] = { start, itemID, cat, seen = own cast event, dur = item cooldown }
    mountRestore = nil,    -- { slot = 13|14, itemID = id }
    mountHeld = false,     -- itemID of the trinket to replace: mounted, but it is still working
    bagCache = {},         -- array of { itemID, bag, slot, icon, quality, name, isUse, cdStart, cdDur, locked }
    bagDirty = true,
    retryCount = 0,
    retryPending = false,
    ticker = nil,
    closeToken = 0,
    pendingBind = false,
    pendingRebuild = false,
    learnWatch = nil,      -- { itemID, at, before = { [spellID] = true } }
    onListChange = nil,
    spec = nil,            -- the spec whose lists count (SyncSpec)
    specSure = false,      -- the talents said so; otherwise it is the last one known
    specAt = nil,          -- when it last changed
    live = {},             -- [13|14] = { kind, endAt, dur, barCol } (plain Lua table, never mutates SecureActionButton)
    charName = nil,
    charRealm = nil,
    charKey = nil,
    shortKeyCache = {},
    slotStateBuf = { [13] = {}, [14] = {} },
    driverAcc = 0,
    aqWatchAcc = 0,
}

local ui = { cache = { [13] = {}, [14] = {} } } -- dock, slots[13|14], flyout, bindOwner, kbOverlay, kbHoverSlot, driver
local ux = {} -- helpers
local aq = {} -- auto-queue
local fly = {} -- flyout
local mnt = {} -- mount auto-swap

-- ---------------------------------------------------------------------------------------------
-- Helpers: plain-safe WoW API wrappers & profile storage
-- ---------------------------------------------------------------------------------------------
local function Db() return ns.db or ns.DEFAULTS end
local function Now() return ns.Now() end
---@secret-guard v accessible
local function Num(v) return type(v) == "number" and Plain(v) and v == v end
---@secret-guard v accessible
local function Str(v) return type(v) == "string" and Plain(v) and v ~= "" end
---@secret-guard v accessible
local function Bool(v) return type(v) == "boolean" and Plain(v) end

local function Enabled()
    local db = Db()
    return db.trinketMenu == true and not ns.WarningsOnly(db)
end
TRK.Enabled = Enabled
function TRK.HeldInCombat() return st.heldInCombat == true end

local function CharKey()
    local name, realm
    if _G.UnitName then
        local ok, n, r = pcall(_G.UnitName, "player")
        if ok and Str(n) then name = n; if Str(r) then realm = r end end
    end
    if not realm and _G.GetRealmName then
        local ok, r = pcall(_G.GetRealmName)
        if ok and Str(r) then realm = r end
    end
    name, realm = name or "Player", realm or "Forever"
    if st.charName == name and st.charRealm == realm and st.charKey then
        return st.charKey
    end
    local key = name .. "-" .. realm
    st.charName, st.charRealm, st.charKey = name, realm, key
    return key
end

local EMPTY_TBL = {}
local function PeekCharProfile()
    local root = _G.HIVECombatDB
    local tp = type(root) == "table" and type(root.trinketProfiles) == "table" and root.trinketProfiles
    local cp = tp and tp[CharKey()]
    return type(cp) == "table" and cp or nil
end

-- The spec by the talents, as the consumable bar reads it (Consumables.lua). While they cannot be read (login, a /reload
-- in combat) the last known one stays. True where the spec changed.
local CopyProfile
local function SyncSpec()
    local key, sure, why
    local detect = ns.Consumables and ns.Consumables.DetectSpec
    if detect then key, sure, why = detect() end
    local cp = PeekCharProfile()
    -- All points taken back at the trainer: the old spec stays until the first new one, and its lists rest.
    if why == "unspent" and (st.spec or cp and cp.lastSpec or key) ~= key then
        st.spec, st.specSure = st.spec or cp.lastSpec, false
        return false
    end
    if not sure then
        key = st.spec or (cp and Str(cp.lastSpec) and cp.lastSpec) or key or "default"
    end
    local before = st.spec
    st.spec, st.specSure = key, sure == true
    if sure and cp and ns.Consumables.RememberSpec(cp, key) then
        -- Merely opening the old menu created empty queues for other
        -- specs. Apply the same protection as the menu's Copy From.
        local target = cp.bySpec[key]
        if target == nil or (type(target) == "table" and target.queue and not TRK.SpecInUse(key)) then
            cp.bySpec[key] = CopyProfile(cp.bySpec.mageFire, cp)
        end
    end
    if before == nil or before == key then return false end
    st.specAt = Now()
    return true
end

local function SpecKey()
    if not st.spec then SyncSpec() end
    return st.spec
end
TRK.SpecKey = SpecKey

local function PeekSpecProfile(specKey)
    local cp = PeekCharProfile()
    local sk = specKey or SpecKey()
    local sp = cp and type(cp.bySpec) == "table" and type(cp.bySpec[sk]) == "table" and cp.bySpec[sk] or nil
    return sp, cp
end

local function EnsureCharProfile()
    local root = _G.HIVECombatDB
    if type(root) ~= "table" then root = {}; _G.HIVECombatDB = root end
    if type(root.trinketProfiles) ~= "table" then root.trinketProfiles = {} end
    local ck = CharKey()
    local cp = root.trinketProfiles[ck]
    if type(cp) ~= "table" then
        cp = { bindings = {}, hidden = {}, favorites = {}, delays = {}, bySpec = {}, mountItem = 0 }
        root.trinketProfiles[ck] = cp
    end
    if type(cp.bindings) ~= "table" then cp.bindings = {} end
    if type(cp.hidden) ~= "table" then cp.hidden = {} end
    if type(cp.favorites) ~= "table" then cp.favorites = {} end
    if type(cp.delays) ~= "table" then cp.delays = {} end
    if type(cp.bySpec) ~= "table" then cp.bySpec = {} end
    return cp
end

local function CopyMarks(from)
    local out = {}
    for id, on in pairs(type(from) == "table" and from or EMPTY_TBL) do
        if on == true then out[id] = true end
    end
    return out
end

-- A profile of its own from another one (or none): nothing is shared between the two.
CopyProfile = function(from, cp)
    from = type(from) == "table" and from or EMPTY_TBL
    local out = { presets = {}, queue = {}, hidden = CopyMarks(from.hidden or cp.hidden),
        favorites = CopyMarks(from.favorites or cp.favorites) }
    for i = 1, C.MAX_PRESETS do
        local p = type(from.presets) == "table" and type(from.presets[i]) == "table" and from.presets[i] or EMPTY_TBL
        out.presets[i] = { name = Str(p.name) and p.name or DEFAULT_PRESET_NAMES[i] or ("Set " .. i),
            s13 = tonumber(p.s13) or 0, s14 = tonumber(p.s14) or 0 }
    end
    for _, slot in ipairs(C.SLOTS) do
        local q = type(from.queue) == "table" and type(from.queue[slot]) == "table" and from.queue[slot] or EMPTY_TBL
        local items = {}
        for i, id in ipairs(type(q.items) == "table" and q.items or EMPTY_TBL) do items[i] = id end
        out.queue[slot] = { items = items, stopAt = tonumber(q.stopAt) or 0, enabled = q.enabled == true }
    end
    return out
end

-- What a spec starts from: up to 1.4.5 all specs shared one profile under the class's name. Below the first talent point
-- there is only "default". That old profile is only read, never changed.
local function SeedProfile(cp)
    return cp.bySpec[ns.PlayerClass() or "ALL"] or cp.bySpec.default
end

local function EnsureSpecProfile(specKey)
    local cp = EnsureCharProfile()
    local sk = specKey or SpecKey()
    local sp = cp.bySpec[sk]
    if type(sp) ~= "table" then
        sp = CopyProfile(SeedProfile(cp), cp)
        cp.bySpec[sk] = sp
    elseif not (type(sp.presets) == "table" and #sp.presets >= C.MAX_PRESETS and type(sp.queue) == "table"
        and type(sp.queue[13]) == "table" and type(sp.queue[14]) == "table"
        and type(sp.queue[13].items) == "table" and type(sp.queue[14].items) == "table"
        and type(sp.queue[13].stopAt) == "number" and type(sp.queue[14].stopAt) == "number"
        and type(sp.hidden) == "table" and type(sp.favorites) == "table") then
        -- Something is missing: filled in, in the same table.
        for k, v in pairs(CopyProfile(sp, cp)) do sp[k] = v end
    end
    return sp, cp
end
TRK.EnsureSpecProfile = EnsureSpecProfile
TRK.EnsureCharProfile = EnsureCharProfile

local function LearnedTable(create)
    local root = _G.HIVECombatDB
    if type(root) ~= "table" then return nil end
    if type(root.trinketLearned) ~= "table" then
        if not create then return nil end
        root.trinketLearned = {}
    end
    return root.trinketLearned
end

local function LookupTrinketMeta(itemID)
    if not itemID then return nil end
    if TD and TD.Info then
        local info = TD.Info(itemID)
        if info then return info end
    end
    local lt = LearnedTable()
    return lt and lt[itemID] or nil
end

local function EquippedID(invSlot)
    local fn = _G.GetInventoryItemID
    if type(fn) ~= "function" then return nil end
    local ok, id = pcall(fn, "player", invSlot)
    if ok and Num(id) and id > 0 then return id end
    return nil
end
TRK.EquippedID = EquippedID

local function EquippedIcon(invSlot, itemID)
    if _G.GetInventoryItemTexture then
        local ok, tex = pcall(_G.GetInventoryItemTexture, "player", invSlot)
        if ok and Plain(tex) and tex then return tex end
    end
    if itemID then
        local getIcon = (_G.C_Item and _G.C_Item.GetItemIconByID) or _G.GetItemIcon
        if type(getIcon) == "function" then
            local ok, tex = pcall(getIcon, itemID)
            if ok and Plain(tex) and tex then return tex end
        end
    end
    return C.ICON_FALLBACK
end

local function ItemIcon(itemID)
    if not itemID then return C.ICON_FALLBACK end
    local getIcon = (_G.C_Item and _G.C_Item.GetItemIconByID) or _G.GetItemIcon
    if type(getIcon) == "function" then
        local ok, tex = pcall(getIcon, itemID)
        if ok and Plain(tex) and tex then return tex end
    end
    return C.ICON_FALLBACK
end

local function ItemInfo(itemID)
    if not itemID then return nil, 1, nil end
    local fn = (_G.C_Item and _G.C_Item.GetItemInfo) or _G.GetItemInfo
    if type(fn) ~= "function" then return nil, 1, nil end
    local ok, name, _, quality, _, _, _, _, _, equipLoc, icon = pcall(fn, itemID)
    if not ok then return nil, 1, nil end
    return Str(name) and name or nil,
        Num(quality) and quality or 1,
        Plain(icon) and icon or nil,
        Str(equipLoc) and equipLoc or nil
end

-- The character is too low for it: the client says so in red and leaves it in the hand, now and at the next try.
function aq.TooHigh(itemID)
    local fn = (_G.C_Item and _G.C_Item.GetItemInfo) or _G.GetItemInfo
    if type(fn) ~= "function" or type(_G.UnitLevel) ~= "function" then return false end
    local ok, _, _, _, _, need = pcall(fn, itemID)
    local okL, level = pcall(_G.UnitLevel, "player")
    if not (ok and Num(need) and okL and Num(level)) then return false end
    return level > 0 and need > level
end

local function IsItemOnUse(itemID)
    if not itemID then return false end
    if TD and TD.Info and TD.Info(itemID) then return true end
    local fn = (_G.C_Item and _G.C_Item.GetItemSpell) or _G.GetItemSpell
    if type(fn) == "function" then
        local ok, spellName, spellID = pcall(fn, itemID)
        if ok and (Str(spellName) or (Num(spellID) and spellID > 0)) then return true end
    end
    return false
end

local function InventoryCooldown(invSlot)
    local fn = _G.GetInventoryItemCooldown
    if type(fn) ~= "function" then return 0, 0, true end
    local ok, start, dur, enable = pcall(fn, "player", invSlot)
    if ok and Num(start) and Num(dur) then
        local en = (enable == nil or enable == 1 or enable == true)
        if en and start > 0 and dur > 1.5 then
            return start, dur, true
        end
        return 0, 0, en
    end
    return 0, 0, true
end

local function ItemCooldown(itemID, bag, slot)
    if bag and slot and _G.C_Container and _G.C_Container.GetContainerItemCooldown then
        local ok, start, dur, enable = pcall(_G.C_Container.GetContainerItemCooldown, bag, slot)
        if ok and Num(start) and Num(dur) then
            local en = (enable == nil or enable == 1 or enable == true)
            if en and start > 0 and dur > 1.5 then return start, dur end
            return 0, 0
        end
    end
    local fn = (_G.C_Item and _G.C_Item.GetItemCooldown) or _G.GetItemCooldown
    if type(fn) == "function" and itemID then
        local ok, start, dur, enable = pcall(fn, itemID)
        if ok and Num(start) and Num(dur) then
            local en = (enable == nil or enable == 1 or enable == true)
            if en and start > 0 and dur > 1.5 then return start, dur end
        end
    end
    return 0, 0
end

local function Remaining(start, dur, now)
    if not (start and dur and start > 0 and dur > 1.5) then return 0 end
    local r = (start + dur) - (now or Now())
    return r > 0.05 and r or 0
end

local FormatCD
do
    local fmtH, fmtM, fmtMS, fmtS, fmtT = {}, {}, {}, {}, {}
    FormatCD = function(sec)
        if not sec or sec <= 0 then return "" end
        -- (start + duration) - start can fall just below a whole second.
        sec = sec + 1e-7
        if sec >= 3600 then
            local h = math.floor(sec / 3600 + 0.5)
            local s = fmtH[h]
            if not s then s = ("%dh"):format(h); if h <= 48 then fmtH[h] = s end end
            return s
        elseif sec >= 60 then
            local m0 = math.floor(sec / 60)
            if sec >= 600 then
                local s = fmtM[m0]
                if not s then s = ("%dm"):format(m0); if m0 <= 120 then fmtM[m0] = s end end
                return s
            end
            local s0 = math.floor(sec % 60)
            local k = m0 * 60 + s0
            local s = fmtMS[k]
            if not s then s = ("%d:%02d"):format(m0, s0); fmtMS[k] = s end
            return s
        elseif sec >= 10 then
            local sc = math.floor(sec)
            local s = fmtS[sc]
            if not s then s = ("%ds"):format(sc); fmtS[sc] = s end
            return s
        else
            local tenths = math.floor(sec * 10)
            if tenths >= 100 then return "10s" end
            if tenths <= 0 then return "0.1" end
            local s = fmtT[tenths]
            if not s then s = ("%.1f"):format(tenths / 10); fmtT[tenths] = s end
            return s
        end
    end
end
TRK.FormatCD = FormatCD

local function ShortKey(key)
    if not Str(key) then return "" end
    local cached = st.shortKeyCache[key]
    if cached ~= nil then return cached end
    local k = key:upper()
    local mods = ""
    for _, mod in ipairs({ "ALT", "CTRL", "SHIFT" }) do
        local rest, had = k:gsub("^(.*)" .. mod .. "%-", "%1")
        if had > 0 then k, mods = rest, mods .. mod:sub(1, 1) end
    end
    k = k:gsub("BUTTON(%d+)", "M%1"):gsub("MOUSEWHEELUP", "WU"):gsub("MOUSEWHEELDOWN", "WD")
    k = k:gsub("NUMPAD", "N"):gsub("SPACE", "SP"):gsub("TAB", "TB"):sub(1, 4)
    -- With its dash "C-D" is a key; "CD" read as a cooldown. Five letters have room.
    if mods ~= "" then k = mods .. (#mods + #k < 5 and "-" or "") .. k end
    st.shortKeyCache[key] = k
    return k
end

local function IsMountedPlain()
    if type(_G.IsMounted) ~= "function" then return false end
    local ok, v = pcall(_G.IsMounted)
    return ok and Bool(v) and v == true
end

local function IsInInstanceGroup()
    if type(_G.IsInInstance) ~= "function" then return false end
    local ok, inInst, kind = pcall(_G.IsInInstance)
    return ok and Bool(inInst) and inInst == true and Str(kind) and (kind == "party" or kind == "raid")
end

local function IsCasting()
    if type(_G.UnitCastingInfo) == "function" then
        local ok, name = pcall(_G.UnitCastingInfo, "player")
        if ok and Plain(name) and name ~= nil then return true end
    end
    if type(_G.UnitChannelInfo) == "function" then
        local ok, name = pcall(_G.UnitChannelInfo, "player")
        if ok and Plain(name) and name ~= nil then return true end
    end
    return false
end

local function HasControl()
    if type(_G.HasFullControl) ~= "function" then return true end
    local ok, v = pcall(_G.HasFullControl)
    if ok and Bool(v) then return v end
    return true
end

local function CursorBusy()
    if type(_G.CursorHasItem) == "function" then
        local okH, has = pcall(_G.CursorHasItem)
        if okH and Bool(has) and has == true then return true end
    end
    if type(_G.GetCursorInfo) ~= "function" then return false end
    local ok, kind = pcall(_G.GetCursorInfo)
    return ok and Plain(kind) and kind ~= nil
end

local function InvSlotLocked(invSlot)
    if type(_G.IsInventoryItemLocked) ~= "function" then return false end
    local ok, locked = pcall(_G.IsInventoryItemLocked, invSlot)
    return ok and Bool(locked) and locked == true
end

-- LOOT_OPENED without its LOOT_CLOSED (an addon that empties the window at once) held every swap back until the next
-- corpse. A window that is open has something in it or stands on the screen.
local function Looting()
    if not st.inLoot then return false end
    local ok, n = pcall(_G.GetNumLootItems or function() return 1 end)
    local frame = _G.LootFrame
    if ok and Num(n) and n == 0 and not (frame and frame.IsShown and frame:IsShown() == true) then st.inLoot = false end
    return st.inLoot
end

-- Kept for /hc check, noted once per reason.
local function Waits(why)
    if st.waitWhy ~= why then
        st.waitWhy = why
        if why then S.Note(m, "wait:" .. why) end
    end
end

local function CanSwapNow()
    if S.Locked() or S.inCombat then return false, "combat" end
    if S.PlayerDead() then return false, "dead" end
    if IsCasting() then return false, "casting" end
    if Looting() then return false, "loot" end
    if not HasControl() then return false, "cc" end
    if CursorBusy() then return false, "cursor" end
    return true, "ok"
end

-- Only edits to a profile invalidate a pending copy. Background bag
-- updates and ordinary refreshes can leave the question on screen.
local function NotifyList(editedSpec)
    if type(st.onListChange) == "function" then pcall(st.onListChange, editedSpec) end
end
function TRK.OnListChange(fn) st.onListChange = fn end

-- ---------------------------------------------------------------------------------------------
-- Bag scanning (on-demand + BAG_UPDATE_DELAYED; zero idle CPU)
-- ---------------------------------------------------------------------------------------------
local function BagSlot(infoFn, idFn, bag, slot)
    if type(infoFn) == "function" then
        local ok, info = pcall(infoFn, bag, slot)
        if ok and Plain(info) and type(info) == "table" and Num(info.itemID) and info.itemID > 0 then
            return info.itemID, not Plain(info.isLocked) or info.isLocked == true, info
        end
    elseif type(idFn) == "function" then
        local ok, id = pcall(idFn, bag, slot)
        if ok and Num(id) and id > 0 then return id, false end
    end
end

local function ScanBags(force)
    if not force and not st.bagDirty then return st.bagCache end
    st.bagDirty = false
    local list = {}
    local cont = _G.C_Container
    local numSlotsFn = (cont and cont.GetContainerNumSlots) or _G.GetContainerNumSlots
    local infoFn = cont and cont.GetContainerItemInfo
    local idFn = (cont and cont.GetContainerItemID) or _G.GetContainerItemID
    local getEquipLoc = (_G.C_Item and _G.C_Item.GetItemInventoryTypeByID)
    local invTrinket = _G.Enum and _G.Enum.InventoryType and _G.Enum.InventoryType.IndexTrinketType or 12
    local hasIdFn = type(idFn) == "function"
    local hasInfoFn = type(infoFn) == "function"

    if type(numSlotsFn) == "function" then
        for bag = 0, 4 do
            local okN, n = pcall(numSlotsFn, bag)
            if okN and Num(n) and n > 0 then
                for slot = 1, n do
                    local itemID, locked, info
                    if hasIdFn then
                        local okID, id = pcall(idFn, bag, slot)
                        if okID and Num(id) and id > 0 then itemID = id end
                    else
                        itemID, locked, info = BagSlot(infoFn, nil, bag, slot)
                    end
                    if itemID then
                        local isTrinket = false
                        local invKnown = false
                        if type(getEquipLoc) == "function" then
                            local okT, invType = pcall(getEquipLoc, itemID)
                            if okT and Num(invType) then
                                invKnown = true
                                if invType == invTrinket then isTrinket = true end
                            end
                        end
                        if not isTrinket and TD and (TD.Info(itemID) or TD.IsMount(itemID) or TD.WarnKind(itemID) or TD.IsPvP(itemID)) then
                            isTrinket = true
                        end
                        local name, q2, ic2, loc
                        if isTrinket or not invKnown then
                            name, q2, ic2, loc = ItemInfo(itemID)
                            if not isTrinket and loc == "INVTYPE_TRINKET" then isTrinket = true end
                        end
                        if isTrinket and hasIdFn and hasInfoFn then
                            local infoID
                            infoID, locked, info = BagSlot(infoFn, nil, bag, slot)
                            if infoID ~= itemID then isTrinket = false end
                        end
                        if isTrinket then
                            local cdS, cdD = ItemCooldown(itemID, bag, slot)
                            local icon = info and Plain(info.iconFileID) and info.iconFileID or nil
                            local quality = info and Num(info.quality) and info.quality or nil
                            list[#list + 1] = {
                                itemID = itemID,
                                bag = bag,
                                slot = slot,
                                name = name or ("Item " .. itemID),
                                quality = quality or q2 or 1,
                                icon = icon or ic2 or ItemIcon(itemID),
                                isUse = IsItemOnUse(itemID),
                                cdStart = cdS,
                                cdDur = cdD,
                                locked = locked == true,
                            }
                        end
                    end
                end
            end
        end
    end
    st.bagCache = list
    return list
end
TRK.ScanBags = ScanBags

-- Sorting can move an item before BAG_UPDATE_DELAYED. Slot cooldowns and
-- tooltips must follow its ID. Only a pickup needs the full lock state.
local function ConfirmBagSlot(entry, checkLock)
    local cont = _G.C_Container
    local idFn = (cont and cont.GetContainerItemID) or _G.GetContainerItemID
    local infoFn = cont and cont.GetContainerItemInfo
    if not checkLock and type(idFn) == "function" then infoFn = nil end
    local id, locked = BagSlot(infoFn, idFn, entry.bag, entry.slot)
    if id ~= entry.itemID then return false end
    if checkLock then entry.locked = locked end
    return true
end

local function RefreshBagCooldowns()
    if st.bagDirty then return ScanBags(true) end
    local list = st.bagCache
    for i = 1, #list do
        local e = list[i]
        if not ConfirmBagSlot(e) then return ScanBags(true) end
        local cdS, cdD = ItemCooldown(e.itemID, e.bag, e.slot)
        e.cdStart, e.cdDur = cdS, cdD
    end
    return list
end

local function BagMatch(itemID, force)
    local bags = ScanBags(force)
    for i = 1, #bags do
        if bags[i].itemID == itemID then return bags[i] end
    end
end

local function FindInBags(itemID)
    if not itemID or itemID <= 0 then return nil end
    local fresh = st.bagDirty
    local entry = BagMatch(itemID)
    if not entry and not fresh then return BagMatch(itemID, true) end
    return entry
end

local function PickupEntry(itemID)
    local entry = FindInBags(itemID)
    -- Cached locks already defer the pickup to ITEM_UNLOCKED or the slow retry.
    if entry and not entry.locked and not ConfirmBagSlot(entry, true) then return BagMatch(itemID, true) end
    return entry
end

-- ---------------------------------------------------------------------------------------------
-- Combat / Cast / Death Swap Queue & Safe Execution
-- ---------------------------------------------------------------------------------------------
local function ScheduleRetry()
    if st.retryPending or st.retryCount >= C.RETRY_MAX then return end
    st.retryPending = true
    st.retryCount = st.retryCount + 1
    st.retryAt = Now()
    ns.After(C.RETRY_DELAY, function()
        st.retryPending = false
        ux.FlushQueue()
    end)
end

local function TrySwap(invSlot, itemID)
    if EquippedID(invSlot) == itemID then return true, "already" end
    st.refused = false
    if CursorBusy() then Waits("cursor"); return false, "locked" end
    for _, slot in ipairs(C.SLOTS) do
        if InvSlotLocked(slot) then Waits("lock" .. slot); return false, "locked" end
    end
    local otherSlot = invSlot == 13 and 14 or 13
    -- Swapping the trinket currently sitting in the other slot: direct inventory swap.
    if EquippedID(otherSlot) == itemID then
        if type(_G.PickupInventoryItem) == "function" and type(_G.EquipCursorItem) == "function" then
            local ok1 = pcall(_G.PickupInventoryItem, otherSlot)
            local ok2 = ok1 and pcall(_G.EquipCursorItem, invSlot)
            if ok2 and not CursorBusy() then
                st.equipAt[invSlot] = Now()
                st.equipAt[otherSlot] = Now()
                st.bagDirty = true
                return true, "swapSlots"
            end
            st.refused = true
            Waits("refused")
            if _G.ClearCursor then pcall(_G.ClearCursor) end
            return false, "locked"
        end
    end
    local entry = PickupEntry(itemID)
    if not entry then return false, "missing" end
    if entry.locked then Waits("bagLock"); return false, "locked" end

    local pickup = (_G.C_Container and _G.C_Container.PickupContainerItem) or _G.PickupContainerItem
    local equipCur = _G.EquipCursorItem
    local equipInv = _G.PickupInventoryItem
    if type(pickup) == "function" and (type(equipCur) == "function" or type(equipInv) == "function") then
        local okP = pcall(pickup, entry.bag, entry.slot)
        if okP then
            local okE
            if type(equipCur) == "function" then
                okE = pcall(equipCur, invSlot)
            else
                okE = pcall(equipInv, invSlot)
            end
            if okE and not CursorBusy() then
                st.equipAt[invSlot] = Now()
                st.bagDirty = true
                return true, "swapped"
            end
            -- The binding prompt for the player's own pick is theirs to answer. The client closes it as soon as the hand
            -- is empty (CURSOR_CHANGED), so the trinket stays in it.
            if st.asked[itemID] and st.ownPick[invSlot] == itemID then return false, "asked" end
            if _G.ClearCursor then pcall(_G.ClearCursor) end
            if aq.TooHigh(itemID) then return false, "missing" end
            st.refused = true
            Waits("refused")
            return false, "locked"
        end
    end
    -- Clean fallback for environments without cursor pickup APIs.
    local equipByName = (_G.C_Item and _G.C_Item.EquipItemByName) or _G.EquipItemByName
    if type(equipByName) == "function" then
        local ok = pcall(equipByName, itemID, invSlot)
        if ok then
            st.equipAt[invSlot] = Now()
            st.bagDirty = true
            return true, "byName"
        end
    end
    return false, "noApi"
end

-- Putting a trinket the client gave back out of the hand unlocks it, and the client says so (ITEM_UNLOCKED) while we are
-- still in here: without the mark the handler tried again at once, nested, over and over.
local function PerformSwap(invSlot, itemID)
    if st.trying then return false, "locked" end
    st.trying, st.tried = itemID, { itemID = itemID, at = Now() }
    local done, ok, res = pcall(TrySwap, invSlot, itemID)
    st.trying = nil
    if not done then return false, "error" end
    if st.asked[itemID] then return false, "asked" end
    return ok, res
end

function ux.CancelQueue(invSlot)
    if invSlot then
        st.queue[invSlot], st.queueAuto[invSlot] = nil, nil
    else
        st.queue[13], st.queue[14] = nil, nil
        st.queueAuto[13], st.queueAuto[14] = nil, nil
    end
    ux.UpdateSlots()
end
TRK.CancelQueue = ux.CancelQueue

-- The player picked for this slot (nil: for both): no longer an automatic entry, and a mount swap that was still
-- waiting for this slot is off for this ride.
function ux.OwnPick(invSlot)
    if invSlot ~= 14 then st.queueAuto[13] = nil end
    if invSlot ~= 13 then st.queueAuto[14] = nil end
    local mountSlot = (Db().trinketMountSlot == 13) and 13 or 14
    if st.mountHeld and (not invSlot or invSlot == mountSlot) then
        st.mountHeld, st.wasMounted = false, true
    end
end

function ux.RequestSwap(invSlot, itemID, source)
    if invSlot ~= 13 and invSlot ~= 14 then return false end
    if not itemID or itemID <= 0 then return false end
    local own = source ~= "auto" and source ~= "mount" and source ~= "mountRestore" and source ~= "dismount"
    st.ownPick[invSlot] = own and itemID or nil
    if own then
        -- The player's own pick: asked for anew, with its quick tries.
        st.asked[itemID], st.refused, st.retryCount = nil, false, 0
        -- Moving a pending choice to the other slot replaces it. Otherwise
        -- the second swap would undo the first and displace another item.
        local other = invSlot == 13 and 14 or 13
        if st.queue[other] == itemID then
            st.queue[other], st.queueAuto[other], st.ownPick[other] = nil, nil, nil
        end
    elseif st.asked[itemID] then
        return false, "asked"
    end
    if source == "auto" then
        st.queueAuto[invSlot] = itemID
    elseif source ~= "mount" and source ~= "mountRestore" and source ~= "dismount" then
        ux.OwnPick(invSlot)
    else
        st.queueAuto[invSlot] = nil
    end
    if st.mountRestore and st.mountRestore.slot == invSlot
        and source ~= "mount" and source ~= "mountRestore" and source ~= "dismount" then
        st.mountRestore = nil
    end
    if EquippedID(invSlot) == itemID then
        st.queue[invSlot] = nil
        ux.UpdateSlots()
        return true, "already"
    end
    -- Clicking the already-queued item in the flyout cancels the queue.
    if source == "flyout" and st.queue[invSlot] == itemID then
        st.queue[invSlot] = nil
        ux.UpdateSlots()
        S.Note(m, "cancelQ:" .. invSlot)
        return true, "cancelled"
    end
    local can, why = CanSwapNow()
    if not can then
        Waits(why)
        st.queue[invSlot] = itemID
        ux.UpdateSlots()
        S.Note(m, "queue:" .. invSlot .. ":" .. why)
        return true, "queued"
    end
    local ok, res = PerformSwap(invSlot, itemID)
    if ok then
        st.queue[invSlot] = nil
        st.retryCount = 0
        ux.UpdateSlots()
        S.Note(m, "swap:" .. invSlot .. ":" .. (source or "manual"))
        return true, res
    elseif res == "locked" then
        st.queue[invSlot] = itemID
        ScheduleRetry()
        ux.UpdateSlots()
        return true, "retry"
    elseif res == "asked" then
        st.queue[invSlot] = nil
        ux.UpdateSlots()
    end
    return false, res
end
TRK.RequestSwap = ux.RequestSwap

function ux.SwapSlots()
    local id13, id14 = EquippedID(13), EquippedID(14)
    if not (id13 and id14) or id13 == id14 then return false, "same" end
    ux.OwnPick()
    if st.mountRestore then st.mountRestore = nil end
    local can, why = CanSwapNow()
    if not can then
        Waits(why)
        st.queue[13] = id14
        st.queue[14] = id13
        ux.UpdateSlots()
        S.Note(m, "swapSlotsQ:" .. why)
        return true, "queued"
    end
    local ok, res = PerformSwap(13, id14)
    if ok then
        st.queue[13], st.queue[14] = nil, nil
        st.retryCount = 0
        ux.UpdateSlots()
        S.Note(m, "swapSlots")
        return true, res
    elseif res == "locked" then
        st.queue[13], st.queue[14] = id14, id13
        ScheduleRetry()
        ux.UpdateSlots()
        return true, "retry"
    end
    return false, res
end
TRK.SwapSlots = ux.SwapSlots

-- now: also one the client gave back lately (a fight's end, the slow round in aq.Evaluate). Any other event leaves that
-- one alone until its pause is over.
function ux.FlushQueue(now)
    if not (st.queue[13] or st.queue[14]) or st.trying then return end
    if st.refused and now ~= true and st.retryCount >= C.RETRY_MAX and Now() - (st.retryAt or 0) < C.REFUSED_PAUSE then return end
    local can, why = CanSwapNow()
    if not can then
        Waits(why)
        if why == "casting" or why == "cursor" then ScheduleRetry() end
        return
    end
    -- An automatic swap that had to wait (second slot, fight started) must not end a use that began since.
    for _, slot in ipairs(C.SLOTS) do
        if st.queue[slot] and st.queue[slot] == st.queueAuto[slot] and aq.Holds(slot) then
            st.queue[slot], st.queueAuto[slot] = nil, nil
            S.Note(m, "holdQ:" .. slot)
        end
    end
    -- Order crossed 2-slot swaps so an inventory slot-to-slot move always runs before a bag pull.
    local first, second = 13, 14
    if st.queue[14] and st.queue[14] == EquippedID(13) then
        first, second = 14, 13
    end
    local retry = false
    local didRealSwap = false
    for idx = 1, 2 do
        local slot = idx == 1 and first or second
        local want = st.queue[slot]
        if want then
            if didRealSwap then
                if EquippedID(slot) == want then
                    st.queue[slot] = nil
                else
                    -- Wait for ITEM_UNLOCKED / retry before starting a second async server swap.
                    retry = true
                end
                break
            end
            local ok, res = PerformSwap(slot, want)
            if ok then
                st.queue[slot] = nil
                S.Note(m, "flush:" .. slot)
                if res == "swapSlots" then
                    local other = slot == 13 and 14 or 13
                    if st.queue[other] and EquippedID(other) == st.queue[other] then
                        st.queue[other] = nil
                    end
                    didRealSwap = true
                elseif res ~= "already" then
                    didRealSwap = true
                end
            elseif res == "locked" then
                retry = true
            elseif res == "missing" or res == "asked" then
                st.queue[slot] = nil
            end
        end
    end
    if retry then
        ScheduleRetry()
    else
        st.retryCount = 0
        Waits(nil)
    end
    ux.UpdateSlots()
    return true
end
TRK.FlushQueue = ux.FlushQueue

-- ---------------------------------------------------------------------------------------------
-- Active Buff, 30s Equip-CD, Shared-CD & Out-of-Combat Buff Self-Learning
-- ---------------------------------------------------------------------------------------------
local function SnapshotPlayerAurasOOC()
    if S.inCombat or S.Locked() or S.AurasClosed() then return nil end
    local fn = _G.C_UnitAuras and _G.C_UnitAuras.GetAuraDataByIndex
    if type(fn) ~= "function" then return nil end
    local out = {}
    for i = 1, 40 do
        local ok, aura = pcall(fn, "player", i, "HELPFUL|PLAYER")
        if not ok then break end
        if not Plain(aura) then return nil end
        if type(aura) ~= "table" then break end
        if Num(aura.spellId) and aura.spellId > 0 then
            local dur = Num(aura.duration) and aura.duration or 0
            local exp = Num(aura.expirationTime) and aura.expirationTime or 0
            out[aura.spellId] = { dur = dur, start = (exp > 0 and dur > 0) and (exp - dur) or 0 }
        end
    end
    return out
end

local function ItemUseSpellID(itemID)
    if not itemID then return nil end
    local fn = (_G.C_Item and _G.C_Item.GetItemSpell) or _G.GetItemSpell
    if type(fn) ~= "function" then return nil end
    local ok, _, spellID = pcall(fn, itemID)
    return (ok and Num(spellID) and spellID > 0) and spellID or nil
end

local function RecordBuffStart(invSlot, itemID, start, meta, now)
    if not (meta and meta.d and meta.d > 0) or meta.q then return end
    -- Put on again after that use: a helper is gone by then, and no buff could tell us otherwise.
    if meta.n and (st.equipAt[invSlot] or 0) > start + 0.5 then return end
    now = now or Now()
    local endAt = start + meta.d
    if endAt <= now + 0.02 then return end
    local ended = st.buffEndedAt[invSlot]
    if ended and ended.itemID == itemID and math.abs((ended.start or 0) - start) < 0.5 then return end
    local cur = st.buffEnd[invSlot]
    if cur and cur.itemID == itemID and math.abs((cur.start or 0) - start) < 0.5 then return end
    st.buffEnd[invSlot] = {
        itemID = itemID,
        start = start,
        dur = meta.d,
        endAt = endAt,
        spellID = not meta.n and (meta.a or meta.b) or 0, -- 0: nothing on the player to read, the clock decides
    }
end

local function CheckLearnOOC()
    local lw = st.learnWatch
    if not lw then return end
    local now = Now()
    if S.inCombat or S.Locked() or (now - lw.at) > C.LEARN_WINDOW then
        st.learnWatch = nil
        return
    end
    local cur = SnapshotPlayerAurasOOC()
    if not cur then st.learnWatch = nil; return end
    -- Prefer exact GetItemSpell match first so concurrent racials/procs cannot hijack self-learning.
    local wantSpell = ItemUseSpellID(lw.itemID)
    local pickedID, pickedDur
    if wantSpell and cur[wantSpell] then
        local d = cur[wantSpell].dur or 0
        if d >= 3 and d <= 180 then pickedID, pickedDur = wantSpell, d end
    end
    if not pickedID then
        for spellID, info in pairs(cur) do
            local dur = info.dur or 0
            local freshByTime = info.start and info.start > 0 and lw.cdStart and lw.cdStart > 0
                and math.abs(info.start - lw.cdStart) <= 1.5
            local freshByDiff = not lw.before[spellID]
            if dur >= 3 and dur <= 180 and (freshByTime or freshByDiff) then
                pickedID, pickedDur = spellID, dur
                break
            end
        end
    end
    if pickedID then
        local lt = LearnedTable(true)
        local entry = { b = pickedID, d = math.floor(pickedDur + 0.5) }
        if lt then
            lt[lw.itemID] = entry
            S.Note(m, "learned:" .. lw.itemID .. ":" .. pickedID)
        end
        if lw.invSlot and lw.cdStart then
            RecordBuffStart(lw.invSlot, lw.itemID, lw.cdStart, entry, now)
        end
        st.learnWatch = nil
    end
end

local function AuraRemainingOOC(spellID)
    if S.inCombat or S.Locked() or S.AurasClosed() or not spellID or spellID <= 0 then return nil end
    local fn = _G.C_UnitAuras and _G.C_UnitAuras.GetPlayerAuraBySpellID
    if type(fn) ~= "function" then return nil end
    local ok, aura = pcall(fn, spellID)
    if not ok or not Plain(aura) then return nil end
    if aura == nil then return 0 end
    if type(aura) == "table" and Num(aura.expirationTime) and Num(aura.duration) then
        if aura.expirationTime > 0 then
            return math.max(0, aura.expirationTime - Now()), aura.duration
        end
    end
    return nil
end

local function ReadSlotState(invSlot, now)
    now = now or Now()
    local out = st.slotStateBuf[invSlot]
    if not out then out = {}; st.slotStateBuf[invSlot] = out end
    local itemID = EquippedID(invSlot)
    if not itemID then
        st.buffEnd[invSlot] = nil
        st.buffEndedAt[invSlot] = nil
        out.kind, out.itemID, out.isUse, out.meta = "empty", nil, false, nil
        out.rem, out.dur, out.cdStart, out.cdDur, out.cdRem, out.cdEndAt = 0, 0, 0, 0, 0, 0
        out.buffRem, out.buffDur, out.buffEndAt = 0, 0, 0
        out.queued, out.isEquip, out.isShared = st.queue[invSlot], false, false
        return out
    end
    local meta = LookupTrinketMeta(itemID)
    local cdS, cdD = InventoryCooldown(invSlot)
    local cdRem = Remaining(cdS, cdD, now)
    local isUse = IsItemOnUse(itemID)

    -- Distinguish 30s Equip-CD vs Shared-CD vs real Item-CD (order-independent across Slot 13 & 14).
    local isShared = false
    local isEquip = false
    if cdRem > 0 and cdD > 1.5 then
        local otherSlot = invSlot == 13 and 14 or 13
        local otherID = EquippedID(otherSlot)
        local otherMeta = otherID and LookupTrinketMeta(otherID) or nil
        local sharedDur = (otherMeta and otherMeta.s and otherMeta.s > 0) and otherMeta.s
            or (meta and meta.s or 0)
        if meta and meta.g and sharedDur > 0 and cdD <= (sharedDur + 1.5)
            and otherMeta and otherMeta.g == meta.g then
            local oCast = st.castAt[otherSlot]
            if oCast and math.abs((oCast.start or 0) - cdS) < 1.5 then
                isShared = true
            else
                -- Peek the other slot's live cooldown so popping Slot 14 is detected even when Slot 13 runs first.
                local oS, oD = InventoryCooldown(otherSlot)
                if oS > 0 and oD > (cdD + 1.5) and math.abs(oS - cdS) < 1.5 then
                    isShared = true
                end
            end
        end
        if not isShared and cdD <= 31 then
            local sinceEq = now - (st.equipAt[invSlot] or 0)
            local exactEquipDur = cdD >= 29.5 and cdD <= 30.5 and (not meta or not meta.c or meta.c > 35)
            if sinceEq <= 32 or exactEquipDur or (meta and meta.c and meta.c > 35) or (not meta and not isUse) then
                isEquip = true
            end
        end
        -- Real activation detected via plain item CD start -> start active buff tracker!
        -- Shorter than its own cooldown: another item of the category was used (Barov Peasant Caller locks the
        -- Dragonling, a grenade the Dog Whistle), so this trinket did nothing that could still run.
        local foreign = meta and meta.c and cdD < meta.c - 1.5
        if not isShared and not isEquip and not foreign then
            -- Arcanite Dragonling starts its cooldown late, so the observed cast keeps the true start of that use.
            local cast = st.castAt[invSlot]
            local late = cast and cast.seen and cast.itemID == itemID and cdS >= cast.start - 0.5
                and cdS < cast.start + (meta and meta.c or 0)
            local useStart = late and cast.start or cdS
            if late or (cast and cast.itemID == itemID and cast.start == cdS) then
                cast.dur = cdD
            else
                st.castAt[invSlot] = { start = cdS, itemID = itemID, cat = meta and meta.g or 0, dur = cdD }
            end
            if meta and meta.d and meta.d > 0 then
                RecordBuffStart(invSlot, itemID, useStart, meta, now)
            elseif not meta and not S.inCombat and (now - cdS) < 1.2 and not st.learnWatch then
                local snap = SnapshotPlayerAurasOOC()
                if snap then
                    st.learnWatch = { invSlot = invSlot, itemID = itemID, at = now, cdStart = cdS, before = snap }
                    CheckLearnOOC()
                end
            end
        end
    end

    -- Check active buff state (catalog or learned).
    local bf = st.buffEnd[invSlot]
    if bf and bf.itemID ~= itemID then
        st.buffEnd[invSlot] = nil
        bf = nil
    end
    if bf and bf.endAt and (bf.endAt - now) > 0.02 then
        if not S.inCombat and bf.spellID and bf.spellID > 0 then
            local aRem = AuraRemainingOOC(bf.spellID)
            if aRem == 0 and (now - bf.start) > 0.6 then
                st.buffEndedAt[invSlot] = { itemID = itemID, start = bf.start }
                st.buffEnd[invSlot] = nil
                bf = nil
            elseif aRem and aRem > 0 then
                bf.endAt = now + aRem
            end
        end
    elseif bf then
        st.buffEnd[invSlot] = nil
        bf = nil
    end

    local buffRem = (bf and (bf.endAt - now) > 0.02) and (bf.endAt - now) or 0
    local buffDur = (bf and bf.dur) or 0
    local queued = st.queue[invSlot]

    local kind
    if buffRem > 0 then
        kind = "run"
    elseif isEquip then
        kind = "equip"
    elseif isShared then
        kind = "shared"
    elseif cdRem > 0 then
        kind = "cd"
    elseif isUse then
        kind = "ready"
    else
        kind = "passive"
    end

    out.kind = kind
    out.itemID = itemID
    out.isUse = isUse
    out.meta = meta
    out.cdStart = cdS
    out.cdDur = cdD
    out.cdRem = cdRem
    out.cdEndAt = (cdRem > 0 and cdS > 0 and cdD > 0) and (cdS + cdD) or 0
    out.buffRem = buffRem
    out.buffDur = buffDur
    out.buffEndAt = (buffRem > 0 and bf and bf.endAt) or 0
    out.queued = queued
    out.isEquip = isEquip
    out.isShared = isShared
    return out
end
TRK.ReadSlotState = ReadSlotState

-- ---------------------------------------------------------------------------------------------
-- Auto-Queue Engine (per slot 13 & 14, per spec; auto-buff hold, Stop-Anchor, 30s pre-swap)
-- ---------------------------------------------------------------------------------------------
function aq.PeekSlotConfig(invSlot, specKey)
    local sp = PeekSpecProfile(specKey)
    return sp and type(sp.queue) == "table" and sp.queue[invSlot] or nil
end

function aq.SlotConfig(invSlot, specKey)
    local sp = EnsureSpecProfile(specKey)
    return sp.queue[invSlot]
end

-- Only an automatic choice belongs to the list. A manual selection on
-- the same slot must survive a pause, an edit or a profile change.
function aq.Discard(slot)
    if st.queue[slot] and st.queue[slot] == st.queueAuto[slot] then
        st.queue[slot], st.queueAuto[slot] = nil, nil
    end
end

function aq.Changed(slot, specKey, keepPick)
    if not specKey or specKey == SpecKey() then
        if not keepPick then aq.Discard(slot) end
        ux.UpdateSlots()
        local cfg = aq.PeekSlotConfig(slot)
        if cfg and cfg.enabled and #cfg.items > 0 and not st.aqPaused[slot] then aq.Evaluate() end
    end
    NotifyList(specKey or SpecKey())
end

function aq.SetEnabled(invSlot, on, specKey)
    local cfg = aq.SlotConfig(invSlot, specKey)
    cfg.enabled = on == true
    if not specKey or specKey == SpecKey() then st.aqPaused[invSlot] = nil end
    aq.Changed(invSlot, specKey, cfg.enabled)
end
TRK.SetAutoQueueEnabled = aq.SetEnabled

-- Replacing the profile also ends its pause. Loading a zone keeps it.
function aq.Reset(keepPause)
    for _, slot in ipairs(C.SLOTS) do
        if not keepPause then st.aqPaused[slot] = nil end
        aq.Discard(slot)
    end
end

function aq.TogglePause(invSlot)
    local cfg = aq.PeekSlotConfig(invSlot)
    if not (cfg and cfg.enabled) then return false end
    st.aqPaused[invSlot] = not st.aqPaused[invSlot]
    if st.aqPaused[invSlot] then aq.Discard(invSlot) end
    ux.UpdateSlots()
    if not st.aqPaused[invSlot] then aq.Evaluate() end
    S.Note(m, "aqPause:" .. invSlot .. ":" .. (st.aqPaused[invSlot] and "1" or "0"))
    return true
end
TRK.ToggleAutoQueuePause = aq.TogglePause

function aq.AddItem(invSlot, itemID, specKey)
    if not itemID or itemID <= 0 then return false end
    local cfg = aq.SlotConfig(invSlot, specKey)
    if #cfg.items >= C.MAX_QUEUE then return false end
    for i = 1, #cfg.items do
        if cfg.items[i] == itemID then return false end
    end
    cfg.items[#cfg.items + 1] = itemID
    aq.Changed(invSlot, specKey, true)
    return true
end
TRK.AddQueueItem = aq.AddItem

function aq.RemoveItem(invSlot, index, specKey)
    local cfg = aq.SlotConfig(invSlot, specKey)
    if index < 1 or index > #cfg.items then return false end
    table.remove(cfg.items, index)
    if index <= cfg.stopAt then
        cfg.stopAt = cfg.stopAt - 1
        -- Zero means unrestricted. Removing the only allowed choice must
        -- turn this slot off before a waiting swap can be reconsidered.
        if cfg.stopAt == 0 then
            aq.SetEnabled(invSlot, false, specKey)
            return true
        end
    end
    if cfg.stopAt > #cfg.items then cfg.stopAt = #cfg.items end
    aq.Changed(invSlot, specKey)
    return true
end
TRK.RemoveQueueItem = aq.RemoveItem

function aq.MoveItem(invSlot, index, delta, specKey)
    local cfg = aq.SlotConfig(invSlot, specKey)
    local target = index + delta
    if index < 1 or index > #cfg.items or target < 1 or target > #cfg.items then return false end
    cfg.items[index], cfg.items[target] = cfg.items[target], cfg.items[index]
    aq.Changed(invSlot, specKey)
    return true
end
TRK.MoveQueueItem = aq.MoveItem

function aq.SetStopAt(invSlot, index, specKey)
    local cfg = aq.SlotConfig(invSlot, specKey)
    if cfg.stopAt == index then cfg.stopAt = 0 else cfg.stopAt = math.max(0, math.min(index, #cfg.items)) end
    aq.Changed(invSlot, specKey)
end
TRK.SetStopAt = aq.SetStopAt

function aq.ClearSlot(invSlot, specKey)
    local cfg = aq.SlotConfig(invSlot, specKey)
    cfg.items = {}
    cfg.stopAt = 0
    aq.Changed(invSlot, specKey)
end
TRK.ClearQueueSlot = aq.ClearSlot

-- Is the use of the trinket in this slot still doing something that taking it off would end?
-- Only automatic swaps ask this. A swap the player clicks always goes through.
function aq.Holds(invSlot, state, now)
    now = now or Now()
    state = state or ReadSlotState(invSlot, now)
    local id, meta = state.itemID, state.meta
    if not id then return false end
    if state.buffRem > 0.1 then return true end
    -- Follow-up buff on the player (Battle Squawk 240 s, Diamond Flask 60 s): readable out of combat.
    local fRem = meta and meta.f and AuraRemainingOOC(meta.f) or nil
    if fRem and fRem > 0.1 then return true end
    local cast = st.castAt[invSlot]
    if not (cast and cast.itemID == id) or (st.equipAt[invSlot] or 0) > cast.start + 0.5 then return false end
    local hold = 0
    if meta then
        if meta.f and fRem == nil and _G.C_UnitAuras and type(_G.C_UnitAuras.GetPlayerAuraBySpellID) == "function" then
            -- Auras still closed (in combat or briefly after PLAYER_REGEN_ENABLED): stay fail-closed until
            -- an OOC aura read confirms the follow-up buff is absent.
            hold = (meta.d or 0) + (meta.fd or C.UNKNOWN_HOLD) + C.HOLD_MARGIN
        elseif (meta.n or meta.f) and (meta.d or 0) > 0 then
            hold = meta.d + C.HOLD_MARGIN
        elseif meta.n then
            -- A helper that only may come (Six Demon Bag) or whose time the client tables do not name.
            hold = meta.h and meta.h + C.HOLD_MARGIN or C.UNKNOWN_HOLD
        end
    elseif state.isUse and (cast.dur or 0) > 31 then
        hold = C.UNKNOWN_HOLD
    end
    return now - cast.start < hold
end
TRK.HoldsAutoSwap = aq.Holds

-- What is left of a trinket's cooldown, for the automatic swaps. The client can answer 0 for a moment around a loading
-- screen; the list took that for ready and put a Battle Chicken with 13 minutes to go on. A 0
-- before the end last read counts only once it has stood for ZERO_CONFIRM (a cooldown really reset).
function aq.Rem(itemID, start, dur, now)
    local rem = Remaining(start, dur, now)
    if rem > 0 then
        st.cdEnd[itemID], st.zeroAt[itemID] = now + rem, nil
        return rem
    end
    local left = (st.cdEnd[itemID] or 0) - now
    if left > 1 then
        if not st.zeroAt[itemID] then S.Note(m, "cd0:" .. itemID .. ":" .. math.floor(left)) end
        if not st.zeroAt[itemID] or now - (st.zeroSeen[itemID] or 0) > C.ZERO_GAP then st.zeroAt[itemID] = now end
        st.zeroSeen[itemID] = now
        if now - st.zeroAt[itemID] < C.ZERO_CONFIRM then return left end
    end
    st.cdEnd[itemID], st.zeroAt[itemID] = nil, nil
    return 0
end
TRK.cdEnd, TRK.state = st.cdEnd, st

local function ClearSkipped(skipped)
    for id in pairs(skipped) do skipped[id] = nil end
end

-- Reuse the profile for a list-only pass. A queued or mount swap can
-- change the inventory first, so that path reads the profile afterwards.
function aq.HasWork()
    if S.inCombat then return false end
    if st.mountHeld or st.queue[13] or st.queue[14] then return true end
    if not st.specSure or st.mountRestore then return false end
    local sp, cp = PeekSpecProfile()
    if not sp or type(sp.queue) ~= "table" then return false end
    for _, slot in ipairs(C.SLOTS) do
        local cfg = sp.queue[slot]
        if cfg and cfg.enabled and not st.aqPaused[slot] and #cfg.items > 0 then return true, sp, cp end
    end
    return false
end

function aq.Evaluate()
    if not Enabled() then return end
    local work, sp, cp = aq.HasWork()
    if not work or not CanSwapNow() then return end
    -- A swap still queued with no quick try to come (they are used up, or it was queued at a loot window that never said
    -- it closed) goes on being tried here: no event may come to do it. One the client gave back is asked for singly and
    -- seldom.
    if (st.queue[13] or st.queue[14]) and not st.retryPending
        and Now() - math.max(st.retryAt or 0, st.tried and st.tried.at or 0) >= (st.refused and C.REFUSED_PAUSE or C.RETRY_PAUSE) then
        if st.refused then st.retryAt = Now() else st.retryCount = 0 end
        st.bagDirty = true   -- whether the trinket is locked in the bag is asked anew
        ux.FlushQueue(true)
    end
    if st.mountRestore then return end -- Mount Auto-Swap owns the slot while riding: the lists rest.
    if st.mountHeld then
        mnt.Check()
        if st.mountRestore then return end
    end
    local now = Now()
    if st.worldAt and now - st.worldAt < C.WORLD_SETTLE then return end
    -- Another spec's list must not put anything on: every swap costs 30 seconds.
    if not st.specSure or st.specAt and now - st.specAt < C.SPEC_SETTLE then return end
    if not sp then sp, cp = EnsureSpecProfile() end
    local threshold = (Db().trinketPreSwap30 ~= false) and 30 or 0
    -- Both slots use the same readiness threshold. A swap can trigger a
    -- nested evaluation, so lend each pass its own empty set.
    local skipped = aq.spare or {}
    aq.spare = nil
    local didSwap, scanned = false, false

    for _, slot in ipairs(C.SLOTS) do
        local cfg = sp.queue[slot]
        if cfg and cfg.enabled and not st.aqPaused[slot] and not st.queue[slot] and #cfg.items > 0 then
            local curState = ReadSlotState(slot, now)
            local curID = curState.itemID
            -- Respect a use that is still running AND optional manual delay before swapping out!
            local hold = aq.Holds(slot, curState, now)
            if not hold and curID and cp.delays[curID] and cp.delays[curID] > 0 then
                local cast = st.castAt[slot]
                if cast and cast.itemID == curID and (now - cast.start) < cp.delays[curID] then
                    hold = true
                end
            end
            if not hold then
                local other = slot == 13 and 14 or 13
                local otherID, reserved = EquippedID(other), st.queue[other]
                local limit = (cfg.stopAt > 0 and cfg.stopAt < #cfg.items) and cfg.stopAt or #cfg.items
                local best
                for i = 1, limit do
                    local id = cfg.items[i]
                    if id and id ~= otherID and id ~= reserved and not skipped[id]
                        and (id == curID or not (st.asked[id] or aq.TooHigh(id))) then
                        local entry
                        if id ~= curID then
                            -- Both lists share one inventory pass. Missing items
                            -- are common when sets are stored in the bank; trust
                            -- BAG_UPDATE_DELAYED for newly arriving items and only
                            -- rescan when a cached bag slot moved.
                            scanned = scanned or st.bagDirty
                            entry = BagMatch(id)
                            if not scanned and entry and not ConfirmBagSlot(entry) then
                                entry = BagMatch(id, true)
                                scanned = true
                            end
                        end
                        if id == curID or entry then
                            local rem
                            if id == curID then
                                rem = (curState.isEquip or curState.isShared) and 0
                                    or aq.Rem(id, curState.cdStart, curState.cdDur, now)
                            else
                                local s0, d0 = ItemCooldown(id, entry.bag, entry.slot)
                                rem = aq.Rem(id, s0, d0, now)
                            end
                            -- Ready items always qualify. A passive trinket
                            -- can also be worn while its shared timer runs.
                            if rem <= threshold or not (LookupTrinketMeta(id) or IsItemOnUse(id)) then
                                best = id
                                break
                            end
                            if slot == 13 and entry then skipped[id] = true end
                        end
                    end
                end
                if best and best ~= curID then
                    if didSwap then
                        st.queue[slot], st.queueAuto[slot] = best, best
                        ScheduleRetry()
                    else
                        -- Inventory can change here. Only the reservation
                        -- for this item still applies to the second slot.
                        ClearSkipped(skipped)
                        skipped[best], scanned = true, false
                        ux.RequestSwap(slot, best, "auto")
                        didSwap = true
                    end
                end
            end
        end
    end
    ClearSkipped(skipped)
    aq.spare = skipped
end
TRK.EvaluateAutoQueue = aq.Evaluate

-- ---------------------------------------------------------------------------------------------
-- Presets, Favorites & Transparent Hidden Items
-- ---------------------------------------------------------------------------------------------
function TRK.ApplyPreset(index)
    local sp = EnsureSpecProfile()
    local p = sp.presets[index]
    if not p then return false end
    local want13 = (p.s13 and p.s13 > 0) and p.s13 or nil
    local want14 = (p.s14 and p.s14 > 0) and p.s14 or nil
    if not want13 and not want14 then return false end
    if want13 and want14 then
        -- Queue both targets so FlushQueue orders crossed 13<->14 swaps without locking collisions.
        ux.OwnPick()
        if st.mountRestore then st.mountRestore = nil end
        if want13 ~= EquippedID(13) then st.queue[13] = want13 else st.queue[13] = nil end
        if want14 ~= EquippedID(14) then st.queue[14] = want14 else st.queue[14] = nil end
        -- An own pick like one from the menu: asked for anew, with its quick tries.
        st.ownPick[13], st.ownPick[14] = want13, want14
        st.asked[want13], st.asked[want14], st.refused, st.retryCount = nil, nil, false, 0
        if not ux.FlushQueue(true) then ux.UpdateSlots() end
        return true
    end
    if want13 then ux.RequestSwap(13, want13, "preset") end
    if want14 then ux.RequestSwap(14, want14, "preset") end
    return true
end

function TRK.SavePreset(index, name)
    local sp = EnsureSpecProfile()
    local p = sp.presets[index]
    if not p then return false end
    p.s13 = EquippedID(13) or 0
    p.s14 = EquippedID(14) or 0
    if Str(name) then p.name = name end
    NotifyList(SpecKey())
    if st.flyoutOpen then fly.Refresh() end
    return true
end

function TRK.ToggleFavorite(itemID)
    if not itemID or itemID <= 0 then return end
    local sp = EnsureSpecProfile()
    sp.favorites[itemID] = not sp.favorites[itemID] or nil
    if st.flyoutOpen then fly.Refresh() end
    NotifyList(SpecKey())
end

function TRK.ToggleHidden(itemID)
    if not itemID or itemID <= 0 then return end
    local sp = EnsureSpecProfile()
    sp.hidden[itemID] = not sp.hidden[itemID] or nil
    if st.flyoutOpen then fly.Refresh() end
    NotifyList(SpecKey())
end

function TRK.HiddenCount(specKey)
    local n = 0
    for _ in pairs(EnsureSpecProfile(specKey).hidden) do n = n + 1 end
    return n
end

function TRK.ClearHidden(specKey)
    EnsureSpecProfile(specKey).hidden = {}
    st.showHidden = false
    if st.flyoutOpen then fly.Refresh() end
    NotifyList(specKey or SpecKey())
end

-- The class's specs for the options page, with the number of trinkets on their two lists.
function TRK.SpecChoices()
    local active, out = SpecKey(), {}
    local CS, cp = ns.Consumables, PeekCharProfile()
    local function Add(key)
        local sp = PeekSpecProfile(key) or cp and type(cp.bySpec) == "table" and SeedProfile(cp)
        local n = 0
        for _, slot in ipairs(C.SLOTS) do
            local q = sp and type(sp.queue) == "table" and sp.queue[slot]
            n = n + (type(q) == "table" and type(q.items) == "table" and #q.items or 0)
        end
        out[#out + 1] = { key = key, label = CS.SpecLabel(key), active = key == active, count = n }
    end
    for _, spec in ipairs(ns.ConsumablesData.ClassSpecs(ns.PlayerClass()) or EMPTY_TBL) do Add(spec.key) end
    if active == "default" then Add("default") end
    return out
end

-- Whether a spec has anything of its own that a copy would replace.
function TRK.SpecInUse(specKey)
    local sp = EnsureSpecProfile(specKey)
    if next(sp.hidden) or next(sp.favorites) then return true end
    for _, slot in ipairs(C.SLOTS) do
        if sp.queue[slot].enabled or #sp.queue[slot].items > 0 then return true end
    end
    for i, p in ipairs(sp.presets) do
        if p.s13 > 0 or p.s14 > 0 or (p.name and p.name ~= DEFAULT_PRESET_NAMES[i]) then return true end
    end
    return false
end

function TRK.CopySpec(from, to)
    if from == to then return end
    local source, cp = EnsureSpecProfile(from)
    cp.bySpec[to] = CopyProfile(source, cp)
    if to == SpecKey() then
        aq.Reset()
        ux.UpdateSlots()
        aq.Evaluate()
    end
    NotifyList(to)
end

function TRK.GetMountItem()
    local cp = PeekCharProfile()
    return cp and tonumber(cp.mountItem) or 0
end

function TRK.SetMountItem(itemID)
    local cp = EnsureCharProfile()
    cp.mountItem = (Num(itemID) and itemID > 0) and itemID or 0
    NotifyList()
end

-- ---------------------------------------------------------------------------------------------
-- Optional Mount Auto-Swap (Carrot on a Stick or custom mount trinket)
-- ---------------------------------------------------------------------------------------------
local function FindMountTrinket()
    local want = TRK.GetMountItem()
    if want > 0 then
        if EquippedID(13) == want or EquippedID(14) == want or FindInBags(want) then return want end
        return nil
    end
    if TD and TD.MOUNT then
        for id in pairs(TD.MOUNT) do
            if EquippedID(13) == id or EquippedID(14) == id or FindInBags(id) then return id end
        end
    end
    return nil
end

function mnt.Check()
    local db = Db()
    local mounted = IsMountedPlain()
    local held = st.mountHeld
    st.mountHeld = false
    if not db.trinketMountSwap or not Enabled() then
        -- If user turned mount swap off while mounted, restore once OOC.
        if st.mountRestore and not mounted then
            local r = st.mountRestore
            st.mountRestore = nil
            ux.RequestSwap(r.slot, r.itemID, "mountRestore")
        end
        st.wasMounted = mounted
        return
    end
    local slot = (db.trinketMountSlot == 13) and 13 or 14
    if mounted and not st.wasMounted then
        st.wasMounted = true
        if db.trinketMountNoInst and IsInInstanceGroup() then return end
        if S.inCombat or S.Locked() then
            if held then st.wasMounted, st.mountHeld = false, held end -- still owed after the fight
            return
        end
        local mItem = FindMountTrinket()
        if not mItem then return end
        if EquippedID(13) == mItem or EquippedID(14) == mItem then return end
        local prev = EquippedID(slot)
        if prev and aq.Holds(slot) then
            -- Try again once the use has run out (aq.Evaluate asks), as long as the player still rides.
            st.wasMounted, st.mountHeld = false, prev
            if not held then S.Note(m, "holdMount:" .. slot) end -- once, this is asked on every tick
            return
        end
        if prev and prev > 0 then
            st.mountRestore = { slot = slot, itemID = prev }
            ux.RequestSwap(slot, mItem, "mount")
        end
    elseif not mounted and (st.wasMounted or st.mountRestore) then
        st.wasMounted = false
        if st.mountRestore then
            local r = st.mountRestore
            st.mountRestore = nil
            ux.RequestSwap(r.slot, r.itemID, "dismount")
        end
    end
end
TRK.CheckMount = mnt.Check

-- ---------------------------------------------------------------------------------------------
-- HUD Dock, Signal Slots, Flyout & Quick Keybind
-- ---------------------------------------------------------------------------------------------
local anchor = S.Anchor("trinkets", L.TRK_ANCHOR, C.DEFAULT_X, C.DEFAULT_Y, 84, 40)
anchor.module = m
anchor.scaleKey = "trinketScale"
anchor.enabled = function() return Enabled() end

local function SlotSize()
    local sz = math.floor((tonumber(Db().trinketSlotSize) or C.DEFAULT_SIZE) + 0.5)
    return math.max(C.MIN_SIZE, math.min(C.MAX_SIZE, sz))
end

local function SlotGap()
    local gap = math.floor((tonumber(Db().trinketGap) or 0) + 0.5)
    return gap < 1 and -1 or math.min(C.GAP_MAX, gap)
end

local function DockMetrics()
    local sz, gap = SlotSize(), SlotGap()
    local bg = Db().trinketBg == true
    local pad = bg and C.PAD or 0
    local vert = Db().trinketLayout == "col"
    local w = vert and (sz + pad * 2) or (sz * 2 + gap + pad * 2)
    local h = vert and (sz * 2 + gap + pad * 2) or (sz + pad * 2)
    return w, h, sz, pad, vert
end

local QUALITY_COLOR = {
    [2] = { 0.25, 0.90, 0.35 },
    [3] = { 0.35, 0.65, 1.00 },
    [4] = { 0.78, 0.49, 1.00 },
    [5] = { 1.00, 0.55, 0.12 },
}

local function ApplyTopScrim(tex, alpha)
    local ink = ns.UI.COLOR.ink
    if tex.SetGradient and _G.CreateColor then
        tex:SetColorTexture(1, 1, 1, 1)
        pcall(tex.SetGradient, tex, "VERTICAL",
            _G.CreateColor(ink[1], ink[2], ink[3], 0),
            _G.CreateColor(ink[1], ink[2], ink[3], alpha or 0.80))
    else
        tex:SetColorTexture(ink[1], ink[2], ink[3], (alpha or 0.80) * 0.68)
    end
end

local function HideTooltip(owner)
    ns.UI.HideTip(owner)
end

-- What WoW's tooltip cannot know: the swap to come and what the automatic swaps are doing.
local function SlotTipState(invSlot)
    if st.queue[invSlot] then
        return { L.TRK_TIP_QUEUE_FMT:format(ItemInfo(st.queue[invSlot]) or ("Item " .. st.queue[invSlot])), "info" }
    end
    if st.mountHeld and invSlot == ((Db().trinketMountSlot == 13) and 13 or 14) then return { L.TRK_TIP_AQ_HOLD, "hint" } end
    local cfg = aq.PeekSlotConfig(invSlot)
    if not (cfg and cfg.enabled) then return nil end
    if st.aqPaused[invSlot] then return { L.TRK_TIP_AQ_PAUSED, "hint" } end
    return { aq.Holds(invSlot, ReadSlotState(invSlot)) and L.TRK_TIP_AQ_HOLD or L.TRK_TIP_AQ_ON, "hint" }
end

local function ShowSlotTooltip(btn, invSlot)
    local lines = { SlotTipState(invSlot) }
    if st.queue[invSlot] then
        lines[#lines + 1] = { L.TRK_TIP_CANCEL, "hint" }
    elseif (Db().trinketFlyoutTrigger or "click") == "click" then
        lines[#lines + 1] = { L.TRK_TIP_OPEN, "hint" }
    end
    ns.UI.ShowItemTip(btn, invSlot == 13 and L.TRK_SLOT_NAME_13 or L.TRK_SLOT_NAME_14, EquippedID(invSlot) and function(tt)
        return tt:SetInventoryItem("player", invSlot)
    end, lines)
end

-- What stands on a trinket's picture (like the action bars, no frame, no boxes): the time big in the
-- middle, the key at the top right. host carries them, on is the frame they are drawn on.
local function BuildFace(host, on)
    local UI = ns.UI
    host.timeFs = UI.Text(on, UI.TYPE.TIME, UI.COLOR.white, "", "OUTLINE")
    host.keyFs = UI.Text(on, UI.TYPE.MICRO, UI.COLOR.white, "", "OUTLINE")
    for _, fs in ipairs({ host.timeFs, host.keyFs }) do
        if UI.Shadow then UI.Shadow(fs, true) end
        if fs.SetWordWrap then fs:SetWordWrap(false) end
    end
    host.keyFs:SetPoint("TOPRIGHT", on, "TOPRIGHT", -1, -1)
    host.keyFs:Hide()
end
-- The time grows with the picture and stands a little under its middle, clear of the key.
local function LayFace(host, on, sz)
    local size = sz <= C.MIN_SIZE and 16 or (sz <= C.DEFAULT_SIZE and 18 or 20)
    pcall(ns.SetFont, host.timeFs, size, "OUTLINE")
    host.timeFs:ClearAllPoints()
    host.timeFs:SetPoint("CENTER", on, "CENTER", 0, -4 + ns.UI.FigureDrop(size))
end

-- The light of a ready trinket at the bottom left: a small lamp with a black ring and a soft glow, one picture drawn for
-- just this size (tools/ui_shapes.py), so that it stays smooth.
local function ReadyDot(on)
    local dot = CreateFrame("Frame", nil, on)
    dot:SetSize(C.DOT, C.DOT)
    dot:SetPoint("BOTTOMLEFT", on, "BOTTOMLEFT", C.DOT_AT, C.DOT_AT)
    local t = dot:CreateTexture(nil, "OVERLAY")
    if t:SetTexture("Interface\\AddOns\\HIVECombat\\Media\\Shapes\\ready") == false then
        ns.UI.SetShape(t, ns.UI.SHAPE.circle)
        local green = ns.UI.SIGNAL.run.line
        t:SetVertexColor(green[1], green[2], green[3])
        t:SetSize(8, 8)
        t:SetPoint("CENTER")
    else
        t:SetAllPoints()
    end
    ns.UI.Unsnap(t)
    dot:Hide()
    return dot
end

local function BuildDockSlot(parent, invSlot)
    local UI = ns.UI
    local COL, SIG = UI.COLOR, UI.SIGNAL
    local btn = CreateFrame("Button", "HIVECombatTrinketSlot" .. invSlot, parent, "SecureActionButtonTemplate")
    btn:SetSize(C.DEFAULT_SIZE, C.DEFAULT_SIZE)
    if btn.RegisterForClicks then btn:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    if btn.SetAttribute then btn:SetAttribute("useOnKeyDown", false) end
    btn.invSlot = invSlot
    btn.UpdateTooltip = function(self) ShowSlotTooltip(self, invSlot) end

    btn.keyBg = UI.Fill(btn, "BACKGROUND", COL.key, 1, 0)
    btn.keyBg:SetAllPoints()

    btn.inner = CreateFrame("Frame", nil, btn)
    btn.inner:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    btn.inner:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    if UI.AddPop then UI.AddPop(btn.inner, 1.05) end

    btn.icon = btn.inner:CreateTexture(nil, "ARTWORK")
    btn.icon:SetAllPoints()
    btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    UI.Unsnap(btn.icon)
    if UI.IconVignette then btn.iconVignette = UI.IconVignette(btn.inner, btn.icon, 1) end

    btn.cd = CreateFrame("Cooldown", nil, btn.inner, "CooldownFrameTemplate")
    btn.cd:SetAllPoints()
    btn.cd.noCooldownCount = true
    if btn.cd.SetHideCountdownNumbers then pcall(btn.cd.SetHideCountdownNumbers, btn.cd, true) end
    if btn.cd.SetSwipeColor then pcall(btn.cd.SetSwipeColor, btn.cd, 0, 0, 0, C.SWIPE_ALPHA) end
    if btn.cd.SetDrawEdge then pcall(btn.cd.SetDrawEdge, btn.cd, true) end

    -- Dedicated overlay frame ABOVE btn.cd so timer text, borders, progress bar and chips never dim under the sweep
    btn.overlay = CreateFrame("Frame", nil, btn.inner)
    btn.overlay:SetAllPoints(btn.inner)
    btn.overlay:SetFrameLevel((btn.cd:GetFrameLevel() or (btn.inner:GetFrameLevel() or 1) + 1) + 2)

    btn.rim = UI.Lines(btn.overlay, SIG.wait.line, 0, "OVERLAY", 2, "tlrb", 1)
    -- Subtle target-slot indicator bar along top edge while the flyout targets this slot
    btn.flyMark = UI.Fill(btn.overlay, "OVERLAY", COL.lit, 1, 5)
    btn.flyMark:SetPoint("TOPLEFT", btn.overlay, "TOPLEFT", 4, 0)
    btn.flyMark:SetPoint("TOPRIGHT", btn.overlay, "TOPRIGHT", -4, 0)
    btn.flyMark:SetHeight(2)
    btn.flyMark:Hide()

    -- Smooth StatusBar bottom progress bar (3px Signal strip: emerald active buff / amber 30s equip & shared CD)
    btn.footTrack = CreateFrame("Frame", nil, btn.overlay)
    btn.footTrack:SetPoint("BOTTOMLEFT", btn.overlay, "BOTTOMLEFT", 0, 0)
    btn.footTrack:SetPoint("BOTTOMRIGHT", btn.overlay, "BOTTOMRIGHT", 0, 0)
    btn.footTrack:SetHeight(C.FOOT_H)
    btn.footTrack.bg = UI.Fill(btn.footTrack, "BACKGROUND", COL.key, 0.94)
    btn.footTrack.bg:SetAllPoints()
    btn.foot = CreateFrame("StatusBar", nil, btn.footTrack)
    btn.foot:SetAllPoints(btn.footTrack)
    btn.foot:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    btn.foot:SetMinMaxValues(0, 1)
    btn.foot:SetValue(1)
    btn.foot:SetStatusBarColor(SIG.run.line[1], SIG.run.line[2], SIG.run.line[3], 1)

    BuildFace(btn, btn.overlay)
    btn.dot = ReadyDot(btn.overlay)

    -- The trinket to come, small at the bottom left above the foot bar: clear of the keybind at top right.
    btn.qBadge = CreateFrame("Button", nil, btn.overlay)
    btn.qBadge:SetSize(14, 14)
    btn.qBadge:SetPoint("BOTTOMLEFT", btn.overlay, "BOTTOMLEFT", 1, C.FOOT_H + 1)
    btn.qBadge:SetFrameLevel((btn.overlay:GetFrameLevel() or 1) + 2)
    btn.qBadge.bg = UI.Fill(btn.qBadge, "BACKGROUND", COL.key, 1)
    btn.qBadge.bg:SetAllPoints()
    btn.qBadge.icon = btn.qBadge:CreateTexture(nil, "ARTWORK")
    btn.qBadge.icon:SetPoint("TOPLEFT", btn.qBadge, "TOPLEFT", 1, -1)
    btn.qBadge.icon:SetPoint("BOTTOMRIGHT", btn.qBadge, "BOTTOMRIGHT", -1, 1)
    btn.qBadge.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    UI.Border(btn.qBadge, SIG.guard.line, 1, "OVERLAY", 2)
    btn.qBadge:SetScript("OnClick", function() ux.CancelQueue(invSlot) end)
    btn.qBadge:Hide()

    -- PostClick handles non-secure Right-Click actions (pause Auto-Queue, cancel queue, click-flyout)
    btn:SetScript("PostClick", function(_, button)
        if button == "RightButton" then
            if st.quickBind then
                ux.ClearBinding(invSlot)
                return
            end
            if _G.IsAltKeyDown and _G.IsAltKeyDown() == true then
                aq.TogglePause(invSlot)
                return
            end
            if _G.IsShiftKeyDown and _G.IsShiftKeyDown() == true and st.queue[invSlot] then
                ux.CancelQueue(invSlot)
                return
            end
            if (Db().trinketFlyoutTrigger or "click") == "click" then
                if st.flyoutOpen and st.hoverSlot == invSlot then
                    fly.Hide(true)
                else
                    st.hoverSlot = invSlot
                    if st.flyoutOpen then
                        st.closeToken = st.closeToken + 1
                        fly.Refresh()
                        ux.UpdateFlyMarks()
                    else
                        fly.Show(invSlot)
                    end
                end
            end
        end
    end)

    btn:SetScript("OnEnter", function(self)
        local trig = Db().trinketFlyoutTrigger or "click"
        if st.flyoutOpen then st.closeToken = st.closeToken + 1 end
        if trig ~= "click" or not st.flyoutOpen then
            st.hoverSlot = invSlot
        end
        if st.quickBind then
            ui.kbHoverSlot = invSlot
            ux.UpdateKbHighlight()
            return
        end
        if not st.unlocked then
            ShowSlotTooltip(self, invSlot)
            if trig == "hover" or (trig == "shift" and _G.IsShiftKeyDown and _G.IsShiftKeyDown() == true) then
                fly.Show(invSlot)
            elseif st.flyoutOpen and trig ~= "click" then
                fly.Refresh()
                ux.UpdateFlyMarks()
            end
        end
    end)

    btn:SetScript("OnLeave", function(self)
        if ui.kbHoverSlot == invSlot then
            ui.kbHoverSlot = nil
            ux.UpdateKbHighlight()
        end
        HideTooltip(self)
        fly.ScheduleHide()
    end)

    return btn
end

-- ---------------------------------------------------------------------------------------------
-- Flyout (non-secure, so it stays taint-free in combat)
-- ---------------------------------------------------------------------------------------------
local function ShowFlyoutItemTooltip(btn, entry)
    local lines = {}
    local qSlot = (st.queue[13] == entry.itemID and 1) or (st.queue[14] == entry.itemID and 2) or nil
    if qSlot then lines[1] = { L.TRK_TIP_QUEUED:format(qSlot), "info" } end
    lines[#lines + 1] = { L.TRK_TIP_FAV_HIDE, "hint" }
    ns.UI.ShowItemTip(btn, entry.name, function(tt)
        if entry.bag and entry.slot and ConfirmBagSlot(entry) then return tt:SetBagItem(entry.bag, entry.slot) end
        return tt:SetItemByID(entry.itemID)
    end, lines)
end

local function ShowPresetTooltip(btn, idx)
    local pair = EnsureSpecProfile().presets[idx]
    local names = {}
    for _, id in ipairs({ pair and pair.s13 or 0, pair and pair.s14 or 0 }) do
        if id > 0 then names[#names + 1] = ItemInfo(id) or ("Item " .. id) end
    end
    ns.UI.ShowItemTip(btn, (pair and pair.name) or DEFAULT_PRESET_NAMES[idx], nil, #names > 0
        and { { table.concat(names, " + ") }, { L.TRK_TIP_PRESET, "hint" } } or { { L.TRK_PRESET_EMPTY_TIP, "hint" } })
end

function fly.PaintItem(b)
    local UI = ns.UI
    local colors, hover = UI.COLOR, b._hovered
    local id = b.entry and b.entry.itemID
    local queued = id and (st.queue[13] == id or st.queue[14] == id)
    UI.Paint(b.bg, hover and colors.hover or (b.list and colors.box or colors.inset), hover and 0.98 or 0.96)
    UI.PaintBorder(b.rim, hover and colors.menuMark or (queued and UI.SIGNAL.guard.line or colors.line),
        (hover or queued or not b.list) and 1 or 0)
end

local function MakeFlyoutButton(parent, idx)
    local UI = ns.UI
    local COL, SIG = UI.COLOR, UI.SIGNAL
    local b = CreateFrame("Button", nil, parent)
    b._hovered = false
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.bg = UI.Fill(b, "BACKGROUND", COL.inset, 0.96)
    b.bg:SetAllPoints()
    b.rim = UI.Border(b, COL.line, 1, "OVERLAY", 1)

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    UI.Unsnap(b.icon)
    if UI.IconVignette then b.iconVignette = UI.IconVignette(b, b.icon, 1) end

    -- Smooth dark scrim behind Grid cooldown text for instant legibility over bright artwork
    b.timeShade = UI.Fill(b, "ARTWORK", COL.white, 1, 2)
    ApplyTopScrim(b.timeShade, 0.78)
    b.timeShade:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
    b.timeShade:SetPoint("TOPRIGHT", b, "TOPRIGHT", -1, -1)
    b.timeShade:SetHeight(18)
    b.timeShade:Hide()

    b.timeFs = UI.Text(b, UI.TYPE.MICRO, COL.white, "", "OUTLINE")
    if UI.Shadow then UI.Shadow(b.timeFs, true) end
    b.nameFs = UI.Text(b, UI.TYPE.MICRO, COL.text, "")
    b.nameFs:SetJustifyH("LEFT")
    b.nameFs:SetWordWrap(false)
    b.statFs = UI.Text(b, UI.TYPE.MICRO, SIG.run.text, "")
    b.statFs:SetJustifyH("RIGHT")

    -- Crisp Signal favorite accent bar in gold + subtle On-Use ready corner pip
    b.favBar = UI.Fill(b, "OVERLAY", SIG.now.line, 1, 3)
    b.favBar:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
    b.favBar:SetSize(2, 12)
    b.favBar:Hide()

    b.usePip = UI.Fill(b, "OVERLAY", SIG.now.line, 0.92, 3)
    b.usePip:SetPoint("TOPRIGHT", b, "TOPRIGHT", -2, -2)
    b.usePip:SetSize(4, 4)
    b.usePip:Hide()

    UI.ClickEntry(b, "itemID", function(entry, button)
        if _G.IsControlKeyDown and _G.IsControlKeyDown() == true then
            TRK.ToggleFavorite(entry.itemID)
            return
        end
        if _G.IsAltKeyDown and _G.IsAltKeyDown() == true then
            TRK.ToggleHidden(entry.itemID)
            return
        end
        local primary = (st.hoverSlot == 14) and 14 or 13
        local target = (button == "RightButton") and (primary == 13 and 14 or 13) or primary
        ux.RequestSwap(target, entry.itemID, "flyout")
        if not st.flyoutPinned then fly.Hide(true) end
    end)

    b.UpdateTooltip = function(self) if self.entry then ShowFlyoutItemTooltip(self, self.entry) end end
    b:SetScript("OnEnter", function(self)
        self._hovered = true
        st.closeToken = st.closeToken + 1
        fly.PaintItem(self)
        if self.entry then ShowFlyoutItemTooltip(self, self.entry) end
    end)

    b:SetScript("OnLeave", function(self)
        self._hovered = false
        fly.PaintItem(self)
        HideTooltip(self)
        fly.ScheduleHide()
    end)
    b._idx = idx
    return b
end

-- Hover and inventory updates can arrive in either order. Both use the
-- actual slot/preset state and restore the same label when the mouse leaves.
function fly.PaintChip(b)
    local UI, colors = ns.UI, ns.UI.COLOR
    local active, hover = b._active, b._hovered
    UI.Paint(b.bg, active and (hover and colors.menuOn or colors.menuMark)
        or (hover and colors.hover or colors.menuRaised))
    UI.Tint(b.tx, active and colors.inset or (hover and colors.menuOn or b.idle))
end

local function MakeMiniChip(parent, w, text, onClick, onRight, tipFn)
    local UI = ns.UI
    local COL = UI.COLOR
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, 24)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.bg = UI.Fill(b, "BACKGROUND", COL.menuRaised)
    b.bg:SetAllPoints()
    b._active, b._hovered = false, false
    b.idle = COL.navText
    b.tx = UI.Text(b, UI.TYPE.MICRO, b.idle, text)
    b.tx:SetPoint("CENTER", b, "CENTER", 0, 0)
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" and onRight then onRight(self)
        elseif onClick then onClick(self) end
    end)
    b:SetScript("OnEnter", function(self)
        st.closeToken = st.closeToken + 1
        self._hovered = true
        fly.PaintChip(self)
        if type(tipFn) == "function" then
            tipFn(self)
        elseif type(tipFn) == "string" and UI.ShowTip then
            UI.ShowTip(self, self.tx:GetText() or "", tipFn)
        end
    end)
    b:SetScript("OnLeave", function(self)
        self._hovered = false
        fly.PaintChip(self)
        HideTooltip(self)
        fly.ScheduleHide()
    end)
    return b
end

-- Spread a large inventory evenly. Reserve the same row count on the last
-- page so that the controls stay under the pointer in both dock directions.
function TRK.PageItems(total, capacity, current)
    local pages = math.max(1, math.ceil(total / capacity))
    local page = math.max(1, math.min(pages, current or 1))
    local base, extra = math.floor(total / pages), total % pages
    local offset = (page - 1) * base + math.min(page - 1, extra)
    return offset, base + (page <= extra and 1 or 0), page, pages, math.ceil(total / pages)
end

function TRK.PageBar(parent, turn, floating)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(112, 24)
    local UI = ns.UI
    local function Arrow(side, step, icon, fallback)
        local b = UI.Button(bar, fallback, 30, false, function() turn(step) end)
        b:SetHeight(24)
        b:SetPoint(side, bar, side, 0, 0)
        UI.Action(b, icon, "only", 16)
        if floating then
            b:HookScript("OnEnter", function() st.closeToken = st.closeToken + 1 end)
            b:HookScript("OnLeave", function() fly.ScheduleHide() end)
        end
        return b
    end
    bar.prev = Arrow("LEFT", -1, "left", "<")
    bar.next = Arrow("RIGHT", 1, "right", ">")
    bar.label = UI.Text(bar, UI.TYPE.MICRO, UI.COLOR.text, "")
    bar.label:SetPoint("CENTER", bar, "CENTER", 0, 0)
    function bar:Fit(page, pages)
        self.page, self.pages = page, pages
        self.label:SetText(page .. " / " .. pages)
        self.prev:SetEnabled(page > 1)
        self.prev:SetAlpha(page > 1 and 1 or 0.35)
        self.next:SetEnabled(page < pages)
        self.next:SetAlpha(page < pages and 1 or 0.35)
        self:SetShown(pages > 1)
    end
    return bar
end

function fly.Turn(step)
    local f = ui.flyout
    local page = f.page + step
    if not st.flyoutOpen or page < 1 or page > f.pages then return end
    f.page = page
    fly.Refresh()
end

local function EnsureFlyout()
    if ui.flyout then return ui.flyout end
    local UI = ns.UI
    local COL = UI.COLOR
    local f = CreateFrame("Frame", "HIVECombatTrinketFlyout", UIParent)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f.bg = UI.Fill(f, "BACKGROUND", COL.bg, 0.97)
    f.bg:SetAllPoints()
    f.rim = UI.Border(f, COL.edge2, 1, "OVERLAY", 1)

    -- Header and footer bands a shade apart from the list
    f.headBg = UI.Fill(f, "BACKGROUND", COL.inset, 0.92, 1)
    f.headBg:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    f.headBg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    f.headRule = UI.Fill(f, "ARTWORK", COL.rule, 0.85, 0)
    f.headRule:SetHeight(1)

    f.footBg = UI.Fill(f, "BACKGROUND", COL.inset, 0.88, 1)
    f.footBg:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
    f.footBg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    f.footBg:SetHeight(36)
    f.footRule = UI.Fill(f, "ARTWORK", COL.rule, 0.85, 0)
    f.footRule:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 36)
    f.footRule:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 36)
    f.footRule:SetHeight(1)

    f:SetScript("OnEnter", function() st.closeToken = st.closeToken + 1 end)
    f:SetScript("OnLeave", function() fly.ScheduleHide() end)

    -- Header row: 4 presets (with live pair tooltips) + View/Hidden/Pin chips
    f.presets, f.page, f.pages = {}, 1, 1
    for i = 1, C.MAX_PRESETS do
        local idx = i
        local p = MakeMiniChip(f, 44, DEFAULT_PRESET_NAMES[i], function()
            TRK.ApplyPreset(idx)
            if not st.flyoutPinned then fly.Hide(true) end
        end, function()
            TRK.SavePreset(idx)
            local sp = EnsureSpecProfile()
            ns.Print(L.TRK_PRESET_SAVED:format(sp.presets[idx].name))
        end, function(self) ShowPresetTooltip(self, idx) end)
        f.presets[i] = p
    end

    f.viewBtn = MakeMiniChip(f, 58, L.TRK_FLY_GRID, function()
        local db = Db()
        f.page = 1
        db.trinketFlyoutView = (db.trinketFlyoutView == "list") and "grid" or "list"
        fly.Refresh()
    end)
    f.hidBtn = MakeMiniChip(f, 68, "", function()
        st.showHidden = not st.showHidden
        f.page = 1
        fly.Refresh()
    end)
    f.pinBtn = MakeMiniChip(f, 34, L.TRK_FLY_PIN, function()
        st.flyoutPinned = not st.flyoutPinned
        fly.Refresh()
    end)

    -- Slot targets and a direct swap.
    f.slot1Btn = MakeMiniChip(f, 26, "1", function()
        st.hoverSlot = 13
        fly.Refresh()
        ux.UpdateFlyMarks()
    end)
    f.slot2Btn = MakeMiniChip(f, 26, "2", function()
        st.hoverSlot = 14
        fly.Refresh()
        ux.UpdateFlyMarks()
    end)
    f.swapBtn = MakeMiniChip(f, 42, L.TRK_FLY_SWAP_BTN, function()
        ux.SwapSlots()
        if not st.flyoutPinned then fly.Hide(true) end
    end, nil, L.TRK_FLY_SWAP_TIP)
    -- The supplied menu font has the arrow even with a custom combat font.
    ns.SetBodyFont(f.swapBtn.tx, UI.TYPE.MICRO, "", "strong")

    f.emptyFs = UI.Text(f, UI.TYPE.MICRO, COL.muted, L.TRK_FLY_EMPTY)
    f.footRight = UI.Text(f, UI.TYPE.MICRO, UI.SIGNAL.run.text, "")
    f.buttons, f.items = {}, {}
    f:Hide()
    ui.flyout = f
    return f
end

local function Ahead(a, b)
    if a.hidden ~= b.hidden then return not a.hidden end
    if a.fav ~= b.fav then return a.fav end
    if (a.rem <= 0) ~= (b.rem <= 0) then return a.rem <= 0 end
    if a.isUse ~= b.isUse then return a.isUse end
    if a.quality ~= b.quality then return a.quality > b.quality end
    if a.name ~= b.name then return a.name < b.name end
    if a.bag ~= b.bag then return a.bag < b.bag end
    return a.slot < b.slot
end

-- ScanBags visits every physical slot once. Reuse the presentation records
-- without sorting the inventory itself or adding per-spec marks to it.
local function SortedFlyoutItems(out, sp, now)
    local eq13, eq14 = EquippedID(13), EquippedID(14)
    local raw = RefreshBagCooldowns()
    local n, soon = 0, math.huge
    for i = 1, #raw do
        local e = raw[i]
        local hidden = sp.hidden[e.itemID] == true
        if (st.showHidden or not hidden) and e.itemID ~= eq13 and e.itemID ~= eq14 then
            n = n + 1
            local row = out[n] or {}
            row.itemID, row.bag, row.slot, row.name = e.itemID, e.bag, e.slot, e.name
            row.quality, row.icon, row.isUse = e.quality, e.icon, e.isUse
            row.cdStart, row.cdDur, row.locked = e.cdStart, e.cdDur, e.locked
            row.fav, row.hidden = sp.favorites[e.itemID] == true, hidden
            row.rem = Remaining(e.cdStart, e.cdDur, now)
            if row.rem > 0 and row.rem < soon then soon = row.rem end
            out[n] = row
        end
    end
    for i = #out, n + 1, -1 do out[i] = nil end
    table.sort(out, Ahead)
    return soon
end

local function FlyoutTime(b, rem, refresh)
    local txt = FormatCD(rem)
    local near = rem <= 30
    if not refresh and b.timeText == txt and b.near == near then return end
    b.timeText, b.near = txt, near
    local UI, e = ns.UI, b.entry
    local SIG = UI.SIGNAL
    if b.list then
        if rem > 0 then
            b.statFs:SetText(txt)
            UI.Tint(b.statFs, near and SIG.amber.text or UI.COLOR.dim)
        else
            b.statFs:SetText(e.isUse and L.TRK_TIP_READY or L.TRK_TIP_PASSIVE)
            UI.Tint(b.statFs, e.isUse and SIG.run.text or SIG.guard.text)
        end
    else
        b.icon:SetDesaturation(e.hidden and 1 or (not near and C.CD_GRAY or 0))
        b.usePip:SetShown(e.isUse and rem <= 0 and not e.hidden)
        b.timeShade:SetShown(rem > 0)
        b.timeFs:SetShown(rem > 0)
        if rem > 0 then
            b.timeFs:SetText(txt)
            UI.Tint(b.timeFs, near and SIG.amber.text or UI.COLOR.white)
        end
    end
end

-- Bag cooldowns keep counting even when neither equipped slot needs a
-- driver. Only a readiness change can reorder the list between events.
local function TickFlyout(f, elapsed)
    f.wait = f.wait - elapsed
    if f.wait > 0 then return end
    local now = Now()
    local soon = f.readyAt - now
    if soon <= 0.05 then fly.Refresh(); return end
    f.wait = soon < 10.2 and 0.1 or 0.5
    for i = 1, f.visibleCount do
        local b = f.buttons[i]
        local e = b.entry
        if e.rem > 0 then FlyoutTime(b, Remaining(e.cdStart, e.cdDur, now)) end
    end
end

function fly.Refresh()
    if not ui.flyout or not st.flyoutOpen then return end
    local f = ui.flyout
    local UI = ns.UI
    local COL, SIG = UI.COLOR, UI.SIGNAL
    local isList = Db().trinketFlyoutView == "list"
    local sp = EnsureSpecProfile()
    local items, now = f.items, Now()
    local soon = SortedFlyoutItems(items, sp, now)
    local hidN = TRK.HiddenCount()

    -- Header chips
    local hx = 8
    for i = 1, C.MAX_PRESETS do
        local p = f.presets[i]
        local def = sp.presets[i]
        p.tx:SetText(def.name or DEFAULT_PRESET_NAMES[i])
        local hasItems = (def.s13 and def.s13 > 0) or (def.s14 and def.s14 > 0)
        p._active = hasItems and (def.s13 == EquippedID(13) and def.s14 == EquippedID(14))
        p.idle = hasItems and COL.text or COL.muted
        fly.PaintChip(p)
        p:ClearAllPoints()
        p:SetPoint("TOPLEFT", f, "TOPLEFT", hx, -7)
        hx = hx + 48
    end

    f.viewBtn.tx:SetText(isList and L.TRK_FLY_GRID or L.TRK_FLY_LIST)
    f.pinBtn._active = st.flyoutPinned
    fly.PaintChip(f.pinBtn)

    f.hidBtn:SetShown(hidN > 0)
    if hidN > 0 then
        local hTxt = L.TRK_FLY_HIDDEN:format(hidN)
        f.hidBtn.tx:SetText(hTxt)
        f.hidBtn:SetWidth(math.max(92, #hTxt * 7 + 16))
        f.hidBtn._active = st.showHidden
        fly.PaintChip(f.hidBtn)
    end

    local offset, count, page, pages, span = TRK.PageItems(#items, isList and C.LIST_ROWS or C.MAX_FLYOUT, f.page)
    if pages > 1 and not rawget(f, "pager") then
        f.pager = TRK.PageBar(f, fly.Turn, true)
        f.pager:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -35)
        f:SetScript("OnMouseWheel", function(_, delta)
            if delta ~= 0 then fly.Turn(delta < 0 and 1 or -1) end
        end)
    end
    if rawget(f, "pager") then
        f.pager:Fit(page, pages)
        f:EnableMouseWheel(pages > 1)
    end
    f.page, f.pages = page, pages
    local bodyW, bodyH
    local headH = (hidN > 0 or pages > 1) and 66 or 38
    local footH = f.footBg:GetHeight()
    local bodyTop = headH + 8

    f.headBg:SetHeight(headH)
    f.headRule:ClearAllPoints()
    f.headRule:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -headH)
    f.headRule:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -headH)

    if count == 0 then
        bodyW = 296
        bodyH = 30
        f.emptyFs:ClearAllPoints()
        f.emptyFs:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -(bodyTop + 6))
        f.emptyFs:Show()
    else
        f.emptyFs:Hide()
        if isList then
            local rowW, rowH, gap = 336, span > 8 and 28 or 34, 2
            bodyW = rowW
            bodyH = span * rowH + (span - 1) * gap
            for i = 1, count do
                local b = f.buttons[i]
                if not b then b = MakeFlyoutButton(f, i); f.buttons[i] = b end
                local e = items[offset + i]
                b.entry, b.list = e, isList
                b:SetSize(rowW, rowH)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -(bodyTop + (i - 1) * (rowH + gap)))
                b.icon:ClearAllPoints()
                b.icon:SetPoint("LEFT", b, "LEFT", 6, 0)
                b.icon:SetSize(24, 24)
                b.icon:SetTexture(e.icon)
                b.icon:SetDesaturation(e.hidden and 1 or 0)
                b.timeShade:Hide()
                b.usePip:Hide()
                b.favBar:SetShown(e.fav)
                if e.fav then
                    b.favBar:ClearAllPoints()
                    b.favBar:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -2)
                    b.favBar:SetSize(2, rowH - 4)
                end
                b.timeFs:Hide()
                b.nameFs:ClearAllPoints()
                b.nameFs:SetPoint("LEFT", b, "LEFT", 38, 0)
                b.nameFs:SetPoint("RIGHT", b, "RIGHT", -64, 0)
                b.nameFs:SetText(e.name)
                UI.Tint(b.nameFs, QUALITY_COLOR[e.quality] or COL.text)
                b.nameFs:Show()
                b.statFs:ClearAllPoints()
                b.statFs:SetPoint("RIGHT", b, "RIGHT", -7, 0)
                FlyoutTime(b, e.rem, true)
                b.statFs:Show()
                fly.PaintItem(b)
                b:SetAlpha(e.hidden and 0.45 or 1)
                b:Show()
            end
        else
            local tile, gap = 48, 6
            local rows = math.ceil(span / 6)
            local cols = math.ceil(span / rows)
            bodyW = 336
            local left = 8 + math.floor((bodyW - cols * tile - (cols - 1) * gap) / 2)
            bodyH = rows * tile + (rows - 1) * gap
            for i = 1, count do
                local b = f.buttons[i]
                if not b then b = MakeFlyoutButton(f, i); f.buttons[i] = b end
                local e = items[offset + i]
                b.entry, b.list = e, isList
                local col = (i - 1) % cols
                local row = math.floor((i - 1) / cols)
                b:SetSize(tile, tile)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", f, "TOPLEFT", left + col * (tile + gap), -(bodyTop + row * (tile + gap)))
                b.icon:ClearAllPoints()
                b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
                b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
                b.icon:SetTexture(e.icon)
                b.nameFs:Hide()
                b.statFs:Hide()
                b.favBar:SetShown(e.fav)
                if e.fav then
                    b.favBar:ClearAllPoints()
                    b.favBar:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
                    b.favBar:SetSize(2, 12)
                end
                b.timeFs:ClearAllPoints()
                b.timeFs:SetPoint("TOP", b, "TOP", 0, -2)
                FlyoutTime(b, e.rem, true)
                fly.PaintItem(b)
                b:SetAlpha(e.hidden and 0.45 or 1)
                b:Show()
            end
        end
    end
    for i = count + 1, #f.buttons do
        f.buttons[i]._hovered = false
        f.buttons[i].entry = nil
        f.buttons[i]:Hide()
    end

    f.visibleCount = count
    if soon < math.huge then
        f.readyAt, f.wait = now + soon, soon < 10.2 and 0.1 or 0.5
        f:SetScript("OnUpdate", TickFlyout)
    else
        f:SetScript("OnUpdate", nil)
    end

    local totalW = math.max(352, bodyW + 16)
    local totalH = bodyTop + bodyH + footH + 8
    f:SetSize(totalW, totalH)

    -- Right-aligned utility chips in header (never colliding with presets 1..4)
    local rx = -8
    f.pinBtn:ClearAllPoints(); f.pinBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", rx, -7); rx = rx - 38
    f.viewBtn:ClearAllPoints(); f.viewBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", rx, -7)
    if hidN > 0 then
        -- Dedicated second toolbar row keeps presets (left) and view/pin (right) apart in EN & DE.
        f.hidBtn:ClearAllPoints(); f.hidBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -35)
    end

    -- Footer strip: target slots, swap, mouse buttons and live mode.
    f.slot1Btn._active = st.hoverSlot ~= 14
    f.slot2Btn._active = st.hoverSlot == 14
    for idx = 1, 2 do
        local sb = idx == 1 and f.slot1Btn or f.slot2Btn
        fly.PaintChip(sb)
    end
    f.slot1Btn:ClearAllPoints(); f.slot1Btn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 8, 6)
    f.slot2Btn:ClearAllPoints(); f.slot2Btn:SetPoint("LEFT", f.slot1Btn, "RIGHT", 3, 0)
    f.swapBtn:ClearAllPoints(); f.swapBtn:SetPoint("LEFT", f.slot2Btn, "RIGHT", 6, 0)
    f.swapBtn:SetAlpha((EquippedID(13) and EquippedID(14)) and 1 or 0.45)
    f.footRight:ClearAllPoints()
    f.footRight:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 12)
    local inFight = S.inCombat or S.Locked()
    f.footRight:SetText(inFight and L.TRK_FLY_COMBAT or L.TRK_FLY_SWAP)
    UI.Tint(f.footRight, inFight and SIG.guard.text or SIG.run.text)

    -- 4-way screen-aware positioning (supports top/bottom, left/right screen halves & vertical dock)
    if ui.dock then
        f:ClearAllPoints()
        local dockTop = ui.dock.GetTop and ui.dock:GetTop()
        local dockLeft = ui.dock.GetLeft and ui.dock:GetLeft()
        local uiH = UIParent and UIParent.GetHeight and UIParent:GetHeight() or 768
        local uiW = UIParent and UIParent.GetWidth and UIParent:GetWidth() or 1366
        local scale = ns.ElementScale("trinketScale")
        if uiW > 16 and uiH > 16 then scale = math.min(scale, (uiW - 16) / totalW, (uiH - 16) / totalH) end
        f:SetScale(scale)
        local high = Num(dockTop) and dockTop > uiH * 0.68
        local rightHalf = Num(dockLeft) and dockLeft > uiW * 0.55
        if Db().trinketLayout == "col" then
            if rightHalf then
                f:SetPoint(high and "TOPRIGHT" or "BOTTOMRIGHT", ui.dock, high and "TOPLEFT" or "BOTTOMLEFT", -4, 0)
            else
                f:SetPoint(high and "TOPLEFT" or "BOTTOMLEFT", ui.dock, high and "TOPRIGHT" or "BOTTOMRIGHT", 4, 0)
            end
        else
            local hSide = rightHalf and "RIGHT" or "LEFT"
            if high then
                f:SetPoint("TOP" .. hSide, ui.dock, "BOTTOM" .. hSide, 0, -4)
            else
                f:SetPoint("BOTTOM" .. hSide, ui.dock, "TOP" .. hSide, 0, 4)
            end
        end
    end
end

function ux.UpdateFlyMarks()
    if not ui.slots then return end
    for _, slot in ipairs(C.SLOTS) do
        local b = ui.slots[slot]
        if b and b.flyMark then
            b.flyMark:SetShown(st.flyoutOpen and not st.unlocked and not st.quickBind and st.hoverSlot == slot)
        end
    end
end

TRK.RefreshFlyout = fly.Refresh

function fly.Show(invSlot)
    if not ui.dock or st.unlocked or st.quickBind then return end
    st.hoverSlot = (invSlot == 14) and 14 or 13
    st.closeToken = st.closeToken + 1
    EnsureFlyout()
    if not st.flyoutOpen then ui.flyout.page = 1 end
    st.flyoutOpen = true
    fly.Refresh()
    ui.flyout:Show()
    ux.UpdateFlyMarks()
end
TRK.ShowFlyout = fly.Show

function fly.Hide(force)
    if st.flyoutPinned and not force then return end
    st.flyoutOpen = false
    if ui.flyout then
        ui.flyout:SetScript("OnUpdate", nil)
        for i = 1, #ui.flyout.buttons do ui.flyout.buttons[i]._hovered = false end
        ui.flyout:Hide()
    end
    ux.UpdateFlyMarks()
end
TRK.HideFlyout = fly.Hide

function fly.ScheduleHide()
    if st.flyoutPinned or not st.flyoutOpen then return end
    st.closeToken = st.closeToken + 1
    local tok = st.closeToken
    ns.After(C.FLYOUT_GRACE, function()
        if tok == st.closeToken and not st.flyoutPinned then
            fly.Hide(false)
        end
    end)
end

-- ---------------------------------------------------------------------------------------------
-- Quick Keybind Mode (/hc kb & /hc tkb) — Single Source of Truth via WoW Bindings.xml
-- ---------------------------------------------------------------------------------------------
local function HasNativeBindApi()
    return type(_G.GetBindingKey) == "function" and type(_G.SetBinding) == "function"
end

local function SaveNativeBindings()
    if type(_G.SaveBindings) == "function" and type(_G.GetCurrentBindingSet) == "function" then
        local okC, which = pcall(_G.GetCurrentBindingSet)
        if okC and which then pcall(_G.SaveBindings, which) end
    end
end

local function EffectiveKey(invSlot)
    local cmd = invSlot == 13 and TRK.BIND_13 or TRK.BIND_14
    local getFn = _G.GetBindingKey
    if type(getFn) == "function" then
        local ok, b1 = pcall(getFn, cmd)
        if ok and Str(b1) then
            return b1
        elseif HasNativeBindApi() then
            return nil
        end
    end
    local cp = PeekCharProfile()
    local k = cp and type(cp.bindings) == "table" and cp.bindings[invSlot] or nil
    return Str(k) and k or nil
end
TRK.EffectiveKey = EffectiveKey

local function SyncSlotAttributes()
    if not ui.slots then return end
    if S.Locked() then st.pendingBind = true; return end
    st.pendingBind = false
    -- If combat interrupts Quick Bind the overlays close, but secure
    -- attributes cannot change until the fight ends. Arm the combat action
    -- before capture starts, keeping the slots silent while editing.
    local action = st.active and (st.quickBind and "macro" or "item") or nil
    for _, slot in ipairs(C.SLOTS) do
        local btn = ui.slots[slot]
        if btn and btn.SetAttribute then
            btn:SetAttribute("type1", action)
            btn:SetAttribute("*type1", action)
            btn:SetAttribute("*item1", action == "item" and tostring(slot) or nil)
            btn:SetAttribute("*macrotext1", action == "macro" and "/use [combat] " .. slot or nil)
        end
    end
end

function ux.ApplyBindings()
    if S.Locked() then st.pendingBind = true; return end
    st.pendingBind = false
    SyncSlotAttributes()
    -- One-time OOC migration of legacy cp.bindings into WoW's native Bindings.xml (if native key is empty).
    if HasNativeBindApi() then
        local cp = PeekCharProfile()
        local binds = cp and type(cp.bindings) == "table" and cp.bindings or nil
        if binds and (Str(binds[13]) or Str(binds[14])) then
            local changed = false
            for _, slot in ipairs(C.SLOTS) do
                local legacy = binds[slot]
                if Str(legacy) then
                    local cmd = slot == 13 and TRK.BIND_13 or TRK.BIND_14
                    local okG, cur = pcall(_G.GetBindingKey, cmd)
                    if not (okG and Str(cur)) then
                        local okS, res = pcall(_G.SetBinding, legacy, cmd)
                        if okS and res ~= false then changed = true end
                    end
                    binds[slot] = nil
                end
            end
            if changed then SaveNativeBindings() end
        end
    end
end

function ux.SetBinding(invSlot, rawKey)
    if S.Locked() then return false end
    local full = ns.UI.KeyCombo(rawKey)
    if not full then return false end

    if HasNativeBindApi() then
        local cmd = invSlot == 13 and TRK.BIND_13 or TRK.BIND_14
        local okG, old1 = pcall(_G.GetBindingKey, cmd)
        local okS, bound = pcall(_G.SetBinding, full, cmd)
        if not (okS and bound ~= false) then
            ns.Print(L.TRK_KB_INVALID)
            return false
        end
        if okG and Str(old1) and old1 ~= full then pcall(_G.SetBinding, old1) end
        SaveNativeBindings()
        local cp = PeekCharProfile()
        if cp and type(cp.bindings) == "table" then cp.bindings[invSlot] = nil end
    else
        local cp = EnsureCharProfile()
        local other = invSlot == 13 and 14 or 13
        if cp.bindings[other] == full then cp.bindings[other] = nil end
        cp.bindings[invSlot] = full
    end

    ux.UpdateSlots()
    if ns.OptionsChanged then pcall(ns.OptionsChanged) end
    ns.Print(L.TRK_KB_BOUND_FMT:format(invSlot == 13 and L.TRK_SLOT_NAME_13 or L.TRK_SLOT_NAME_14, ShortKey(full)))
    NotifyList()
    return true
end

function ux.ClearBinding(invSlot)
    if S.Locked() then return false end
    local cp = PeekCharProfile()
    if cp and type(cp.bindings) == "table" then cp.bindings[invSlot] = nil end
    local cmd = invSlot == 13 and TRK.BIND_13 or TRK.BIND_14
    if HasNativeBindApi() then
        local ok, k1, k2 = pcall(_G.GetBindingKey, cmd)
        if ok then
            if Str(k1) then pcall(_G.SetBinding, k1) end
            if Str(k2) then pcall(_G.SetBinding, k2) end
        end
        SaveNativeBindings()
    end
    ux.UpdateSlots()
    if ns.OptionsChanged then pcall(ns.OptionsChanged) end
    ns.Print(L.TRK_KB_CLEARED_FMT:format(invSlot == 13 and L.TRK_SLOT_NAME_13 or L.TRK_SLOT_NAME_14))
    NotifyList()
    return true
end

function ux.UpdateKbHighlight()
    if not ui.slots then return end
    local SIG = ns.UI.SIGNAL
    for _, slot in ipairs(C.SLOTS) do
        local btn = ui.slots[slot]
        if btn and st.quickBind then
            local lit = ui.kbHoverSlot == slot
            ns.UI.PaintLines(btn.rim, lit and SIG.now.line or SIG.guard.line, 1)
        end
        local ov = ui.kbSlots and ui.kbSlots[slot]
        if ov and st.quickBind then
            local lit = ui.kbHoverSlot == slot
            ns.UI.PaintBorder(ov.rim, lit and SIG.now.line or SIG.guard.line, 1)
        end
    end
end

local function EnsureKbSlot(invSlot)
    ui.kbSlots = ui.kbSlots or {}
    if ui.kbSlots[invSlot] then return ui.kbSlots[invSlot] end
    local slotBtn = ui.slots and ui.slots[invSlot]
    if not slotBtn then return nil end
    local SIG = ns.UI.SIGNAL
    local kb = CreateFrame("Button", nil, ui.dock)
    kb:SetFrameStrata("DIALOG")
    kb:SetFrameLevel((slotBtn:GetFrameLevel() or 1) + 30)
    kb:SetAllPoints(slotBtn)
    if kb.RegisterForClicks then
        kb:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp", "Button4Up", "Button5Up")
    end
    if kb.EnableMouseWheel then kb:EnableMouseWheel(true) end
    kb.rim = ns.UI.Border(kb, SIG.guard.line, 1, "OVERLAY", 2)
    kb:SetScript("OnEnter", function()
        if not st.quickBind or S.Locked() then return end
        ui.kbHoverSlot = invSlot
        ux.UpdateKbHighlight()
        if ui.kbOverlay and ui.kbOverlay.SetPropagateKeyboardInput then
            pcall(ui.kbOverlay.SetPropagateKeyboardInput, ui.kbOverlay, false)
        end
    end)
    kb:SetScript("OnLeave", function()
        if ui.kbHoverSlot == invSlot then ui.kbHoverSlot = nil end
        ux.UpdateKbHighlight()
        if st.quickBind and not S.Locked() and ui.kbOverlay and ui.kbOverlay.SetPropagateKeyboardInput then
            pcall(ui.kbOverlay.SetPropagateKeyboardInput, ui.kbOverlay, true)
        end
    end)
    kb:SetScript("OnClick", function(_, button)
        if not st.quickBind or S.Locked() then return end
        if button == "RightButton" then
            ux.ClearBinding(invSlot)
        elseif button ~= "LeftButton" then
            ux.SetBinding(invSlot, button)
        end
        -- LeftButton is intentionally swallowed so hovering/clicking a slot in Quick Bind never fires the trinket.
    end)
    kb:SetScript("OnMouseWheel", function(_, delta)
        if not st.quickBind or S.Locked() then return end
        ux.SetBinding(invSlot, (tonumber(delta) or 0) > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
    end)
    kb:Hide()
    ui.kbSlots[invSlot] = kb
    return kb
end

function ux.SetQuickBind(on, silent)
    if on and (S.Locked() or S.inCombat) then
        if not silent then ns.Print(L.TRK_KB_COMBAT) end
        return false
    end
    if on and not Enabled() then
        if not silent then ns.Print(L.TRK_KB_OFF_ERR) end
        return false
    end
    if on and ns.PrepareQuickBind then ns.PrepareQuickBind() end
    local wasOn = st.quickBind
    st.quickBind = on == true
    ui.kbHoverSlot = nil
    if st.quickBind then
        fly.Hide(true)
        ux.EnsureDock()
        if not ui.kbOverlay then
            local ov = CreateFrame("Frame", "HIVECombatTrinketKbCapture", UIParent)
            ov:SetSize(280, 44)
            ov:SetPoint("TOP", UIParent, "TOP", 0, -68)
            ov:SetFrameStrata("DIALOG")
            ov:EnableKeyboard(true)
            ov.bg = ns.UI.Fill(ov, "BACKGROUND", ns.UI.COLOR.bg, 0.96)
            ov.bg:SetAllPoints()
            ns.UI.Border(ov, ns.UI.SIGNAL.now.line, 1, "OVERLAY", 1)
            ov.t1 = ns.UI.Text(ov, ns.UI.TYPE.WORD, ns.UI.SIGNAL.now.text, L.TRK_KB_TITLE)
            ov.t1:SetPoint("TOP", ov, "TOP", 0, -6)
            ov.t2 = ns.UI.Text(ov, ns.UI.TYPE.MICRO, ns.UI.COLOR.dim, L.TRK_KB_HINT)
            ov.t2:SetPoint("BOTTOM", ov, "BOTTOM", 0, 6)
            ov:SetScript("OnKeyDown", function(self, key)
                if not st.quickBind or S.Locked() then return end
                local k = type(key) == "string" and key:upper() or ""
                if k == "ESCAPE" then
                    if self.SetPropagateKeyboardInput then pcall(self.SetPropagateKeyboardInput, self, false) end
                    ns.EndQuickBind(true)
                    return
                end
                if ui.kbHoverSlot then ux.SetBinding(ui.kbHoverSlot, k) end
            end)
            ui.kbOverlay = ov
        end
        -- Keep keyboard propagation ON until the mouse enters Slot 13/14 so Consumables /hc kb receives keys freely.
        if ui.kbOverlay.SetPropagateKeyboardInput then pcall(ui.kbOverlay.SetPropagateKeyboardInput, ui.kbOverlay, true) end
        local consAlso = ns.Consumables and ns.Consumables.IsQuickBind and ns.Consumables.IsQuickBind()
        ui.kbOverlay:ClearAllPoints()
        ui.kbOverlay:SetPoint("TOP", UIParent, "TOP", 0, consAlso and -122 or -68)
        ui.kbOverlay:Show()
        for _, slot in ipairs(C.SLOTS) do
            local kb = EnsureKbSlot(slot)
            if kb then
                kb:SetAllPoints(ui.slots[slot])
                kb:Show()
            end
        end
        ux.ApplyBindings()
        ux.UpdateKbHighlight()
    else
        -- Keep Escape consumed for this key event. The next session
        -- restores propagation before showing the overlay again.
        if ui.kbOverlay then ui.kbOverlay:Hide() end
        if ui.kbSlots then
            for _, slot in ipairs(C.SLOTS) do
                if ui.kbSlots[slot] then ui.kbSlots[slot]:Hide() end
            end
        end
        ux.ApplyBindings()
        ux.UpdateSlots()
    end
    if wasOn ~= st.quickBind then NotifyList() end
    return true
end
TRK.SetQuickBind = ux.SetQuickBind
function TRK.IsQuickBind() return st.quickBind == true end

function TRK.ToggleQuickBind()
    if st.quickBind then
        ns.EndQuickBind()
        ns.Print(L.TRK_KB_OFF)
        return true
    end
    if ux.SetQuickBind(true, false) then
        ns.Print(L.TRK_KB_ON)
        return true
    end
    return false
end

-- ---------------------------------------------------------------------------------------------
-- Dock Construction, Layout & Visual Refresh
-- ---------------------------------------------------------------------------------------------
function ux.EnsureDock()
    if ui.dock then return ui.dock end
    local UI = ns.UI
    local f = CreateFrame("Frame", "HIVECombatTrinketDock", UIParent)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f.bg = UI.Fill(f, "BACKGROUND", UI.COLOR.ink, C.PLATE_ALPHA)
    f.bg:SetAllPoints()
    f.rim = UI.Border(f, UI.COLOR.line, 1, "BORDER", 1)
    ui.dock = f
    ui.slots = {
        [13] = BuildDockSlot(f, 13),
        [14] = BuildDockSlot(f, 14),
    }
    anchor.frame = f
    return f
end

function ux.LayoutDock()
    if not ui.dock then return end
    if S.Locked() then st.pendingRebuild = true; return end
    st.pendingRebuild = false
    local w, h, sz, pad, vert = DockMetrics()
    local f = ui.dock
    local showBg = Db().trinketBg == true
    S.SetAnchorSize(anchor, w, h)
    f.bg:SetShown(showBg)
    for _, e in ipairs(f.rim) do e:SetShown(showBg) end

    local s13, s14 = ui.slots[13], ui.slots[14]
    s13:SetSize(sz, sz)
    s14:SetSize(sz, sz)
    for _, slot in ipairs(C.SLOTS) do
        local b, cc = ui.slots[slot], ui.cache[slot]
        if cc.faceSz ~= sz then cc.faceSz = sz; LayFace(b, b.overlay, sz) end
    end
    s13:ClearAllPoints()
    s14:ClearAllPoints()
    s13:SetPoint("TOPLEFT", f, "TOPLEFT", pad, -pad)
    if vert then
        s14:SetPoint("TOPLEFT", s13, "BOTTOMLEFT", 0, -SlotGap())
    else
        s14:SetPoint("TOPLEFT", s13, "TOPRIGHT", SlotGap(), 0)
    end
    S.PlaceAnchor(anchor)
end

local function SetFootBar(btn, cc, col, ratio)
    if cc.footCol ~= col then
        cc.footCol = col
        btn.foot:SetStatusBarColor(col[1], col[2], col[3], 1)
    end
    local v = math.max(0, math.min(1, ratio or 0))
    if cc.footVal ~= v then
        cc.footVal = v
        btn.foot:SetValue(v)
    end
end

local function SetSlotTime(btn, cc, rem, col)
    if col and cc.timeCol ~= col then
        cc.timeCol = col
        ns.UI.Tint(btn.timeFs, col)
    end
    local key = rem < 10 and math.floor(rem * 10 + 1e-6) or (100 + math.floor(rem + 1e-7))
    if key ~= cc.timeKey then
        cc.timeKey = key
        local txt = FormatCD(rem):gsub("s$", "")   -- seconds are the rule here
        if txt ~= cc.lastTimeTxt then
            cc.lastTimeTxt = txt
            btn.timeFs:SetText(txt)
        end
    end
end

local function SetKey(btn, cc, text)
    if cc.keyTxt == text then return end
    cc.keyTxt = text
    btn.keyFs:SetText(text or "")
    btn.keyFs:SetShown(text ~= nil)
end

local function ClearSlotCooldown(btn, cc)
    if cc.cdActive ~= false then
        cc.cdActive = false
        cc.cdS, cc.cdD = nil, nil
        if btn.cd.Clear then pcall(btn.cd.Clear, btn.cd) end
    end
end

-- The driver only needs the latest end time per slot. Do not retain a
-- borrowed ReadSlotState buffer or allocate a new timer on every refresh.
local function LiveTimer(slot, kind, endAt, dur, color)
    local timer = st.live[slot]
    if not timer then timer = {}; st.live[slot] = timer end
    timer.kind, timer.endAt, timer.dur, timer.barCol = kind, endAt, dur, color
end

local function PaintSlot(btn, invSlot, info)
    local UI = ns.UI
    local COL, SIG = UI.COLOR, UI.SIGNAL
    local cc = ui.cache[invSlot]

    -- Unlock preview displays realistic sample states.
    if st.unlocked then
        local sample13 = invSlot == 13
        local showBuff = sample13
        st.live[invSlot] = nil
        cc.prevKind, cc.idle = nil, false
        ClearSlotCooldown(btn, cc)
        local tex = EquippedIcon(invSlot, info.itemID)
        if cc.tex ~= tex then cc.tex = tex; btn.icon:SetTexture(tex) end
        cc.gray = 0
        btn.icon:SetDesaturation(0)
        btn.icon:SetVertexColor(1, 1, 1)
        cc.rimOff, cc.dot = nil, nil
        UI.PaintLines(btn.rim, SIG.now.line, 0)
        btn.dot:SetShown(false)
        btn.footTrack:SetShown(showBuff)
        btn.timeFs:SetShown(showBuff)
        cc.footVal, cc.footCol, cc.timeKey, cc.lastTimeTxt, cc.timeCol = nil, nil, nil, nil, nil
        if showBuff then
            SetFootBar(btn, cc, SIG.run.line, 0.65)
            btn.timeFs:SetText("14")
            UI.Tint(btn.timeFs, SIG.run.text)
        end
        btn.qBadge:Hide()
        local key = EffectiveKey(invSlot)
        SetKey(btn, cc, Str(key) and ShortKey(key) or (sample13 and "T1" or "T2"))
        if btn.flyMark then btn.flyMark:Hide() end
        return
    end

    local tex = EquippedIcon(invSlot, info.itemID)
    local key = EffectiveKey(invSlot)
    local idle = not (info.queued or st.quickBind or st.flyoutOpen)
        and (info.kind == "empty" or info.kind == "ready" or info.kind == "passive")
    if idle and cc.idle and cc.prevKind == info.kind and cc.tex == tex
        and cc.idleKey == key then return end
    cc.idle = false
    if cc.tex ~= tex then btn.icon:SetTexture(tex); cc.tex = tex end
    local gray = info.kind == "empty" and 1 or (info.kind == "cd" and C.DOCK_GRAY or 0)
    local look = info.kind == "cd" and "cd" or gray   -- an empty slot is gray too, but not dark
    if cc.gray ~= look then
        cc.gray = look
        btn.icon:SetDesaturation(gray)
        local shade = info.kind == "cd" and C.DOCK_SHADE or 1
        btn.icon:SetVertexColor(shade, shade, shade)
    end

    -- Radial cooldown sweep: never cover an active on-use buff (kind == "run"); only re-apply when start/dur changed.
    local showSwipe = info.kind ~= "run" and info.cdRem > 0 and info.cdStart > 0 and info.cdDur > 1.5
    if showSwipe and btn.cd.SetCooldown then
        if cc.cdActive ~= true or cc.cdS ~= info.cdStart or cc.cdD ~= info.cdDur then
            cc.cdActive = true
            cc.cdS, cc.cdD = info.cdStart, info.cdDur
            pcall(btn.cd.SetCooldown, btn.cd, info.cdStart, info.cdDur)
        end
    else
        ClearSlotCooldown(btn, cc)
    end

    -- A buff that starts pops once; green time and bar say the rest.
    if info.kind == "run" and not info.queued and not st.quickBind and cc.prevKind ~= nil and cc.prevKind ~= "run" and UI.Arrive then
        UI.Arrive(btn.inner)
    end
    cc.prevKind = info.kind

    if cc.dot ~= false then
        cc.dot = false
        btn.dot:Hide()
    end
    if st.quickBind then
        cc.rimOff = nil
    elseif not cc.rimOff then
        cc.rimOff = true
        UI.PaintLines(btn.rim, SIG.now.line, 0)
    end

    -- Bottom duration StatusBar + crisp overlay timer + cached live countdown target for smooth OnUpdate
    if info.kind == "run" and info.buffDur > 0 then
        btn.footTrack:Show()
        SetFootBar(btn, cc, SIG.run.line, info.buffRem / info.buffDur)
        SetSlotTime(btn, cc, info.buffRem, SIG.run.text)
        btn.timeFs:Show()
        LiveTimer(invSlot, "run", info.buffEndAt, info.buffDur, SIG.run.line)
    elseif info.kind == "equip" or info.kind == "shared" then
        local denom = info.cdDur > 0 and info.cdDur or 30
        btn.footTrack:Show()
        SetFootBar(btn, cc, SIG.amber.line, info.cdRem / denom)
        SetSlotTime(btn, cc, info.cdRem, COL.white)
        btn.timeFs:Show()
        LiveTimer(invSlot, info.kind, info.cdEndAt, denom, SIG.amber.line)
    elseif info.cdRem > 0 then
        btn.footTrack:Hide()
        cc.footVal, cc.footCol = nil, nil
        SetSlotTime(btn, cc, info.cdRem, COL.white)
        btn.timeFs:Show()
        LiveTimer(invSlot, "cd", info.cdEndAt, 0)
    else
        btn.footTrack:Hide()
        cc.footVal, cc.footCol = nil, nil
        cc.timeKey, cc.lastTimeTxt, cc.timeCol = nil, nil, nil
        btn.timeFs:Hide()
        st.live[invSlot] = nil
    end

    SetKey(btn, cc, Str(key) and ShortKey(key) or nil)
    if cc.keyTxt then
        btn.keyFs:Show()
    end

    -- Combat-Queue mini-icon badge
    if info.queued then
        local qTex = ItemIcon(info.queued)
        if cc.qTex ~= qTex then cc.qTex = qTex; btn.qBadge.icon:SetTexture(qTex) end
        btn.qBadge:Show()
    else
        cc.qTex = nil
        btn.qBadge:Hide()
    end

    if btn.flyMark then
        btn.flyMark:SetShown(st.flyoutOpen and not st.quickBind and st.hoverSlot == invSlot)
    end
    if idle then cc.idle, cc.idleKey = true, key end
end

local function NeedsOocWatch(live)
    return not S.inCombat and (live or st.learnWatch ~= nil or aq.HasWork())
end

local function HasLiveTimer()
    if not (st.active and not st.unlocked and ui.slots) then return false end
    return st.live[13] ~= nil or st.live[14] ~= nil or NeedsOocWatch()
end

local function EnsureDriver()
    if ui.driver then return ui.driver end
    local d = CreateFrame("Frame", "HIVECombatTrinketDriver")
    d:Hide()
    d:SetScript("OnUpdate", function(_, elapsed)
        if not (st.active and not st.unlocked and ui.slots) then
            d:Hide()
            return
        end
        local dt = tonumber(elapsed) or 0
        st.driverAcc = st.driverAcc + dt
        local l13, l14 = st.live[13], st.live[14]
        local step = 0.5
        if l13 or l14 then
            if (l13 and l13.dur > 0) or (l14 and l14.dur > 0) then
                -- Active buff duration bar animates smoothly every frame.
                step = 0
            else
                local now0 = Now()
                if (l13 and (l13.endAt - now0) < 10.2) or (l14 and (l14.endAt - now0) < 10.2) then
                    step = 0.05
                end
            end
        end
        if step > 0 and st.driverAcc < step then return end
        local elapsedStep = st.driverAcc
        st.driverAcc = 0

        local now = Now()
        local anyLive, needsSync = false, false
        for _, slot in ipairs(C.SLOTS) do
            local b = ui.slots[slot]
            local live = st.live[slot]
            if b and live then
                local rem = live.endAt - now
                if rem <= 0.02 then
                    needsSync = true
                else
                    anyLive = true
                    local cc = ui.cache[slot]
                    if live.dur > 0 then
                        SetFootBar(b, cc, live.barCol, rem / live.dur)
                    end
                    SetSlotTime(b, cc, rem, nil)
                end
            end
        end
        -- Smooth buff bars run every frame. Recheck the list only at
        -- the half-second refresh while a live timer keeps us awake.
        local oocWatch = NeedsOocWatch(anyLive)
        if oocWatch then
            st.aqWatchAcc = st.aqWatchAcc + elapsedStep
            if st.aqWatchAcc >= 0.5 then
                st.aqWatchAcc = 0
                if st.learnWatch then CheckLearnOOC() end
                if anyLive then needsSync = true end
                if not needsSync then aq.Evaluate() end
            end
        else
            st.aqWatchAcc = 0
        end
        if needsSync then
            ux.UpdateSlots()
            if not S.inCombat then aq.Evaluate() end
        elseif not anyLive and not oocWatch then
            d:Hide()
        end
    end)
    ui.driver = d
    return d
end

local function SyncDriver()
    if HasLiveTimer() then
        local d = EnsureDriver()
        if not d:IsShown() then
            st.driverAcc, st.aqWatchAcc = 0, 0
            d:Show()
        end
    elseif ui.driver and ui.driver:IsShown() then
        ui.driver:Hide()
    end
end

local function CooldownsUnchanged()
    if st.flyoutOpen or st.learnWatch or st.unlocked or not st.cdSnapReady then return false end
    local now = Now()
    local l13, l14 = st.live[13], st.live[14]
    if (l13 and l13.endAt <= now + 0.02) or (l14 and l14.endAt <= now + 0.02) then return false end
    local id13, id14 = EquippedID(13), EquippedID(14)
    if id13 ~= st.cdId13 or id14 ~= st.cdId14 then return false end
    local s13, d13 = InventoryCooldown(13)
    if s13 ~= st.cdS13 or d13 ~= st.cdD13 then return false end
    local s14, d14 = InventoryCooldown(14)
    if s14 ~= st.cdS14 or d14 ~= st.cdD14 then return false end
    return true
end

function ux.UpdateSlots()
    if not (ui.dock and ui.slots and (st.active or st.unlocked)) then return end
    local now = Now()
    for _, slot in ipairs(C.SLOTS) do
        local info = ReadSlotState(slot, now)
        PaintSlot(ui.slots[slot], slot, info)
        if not st.unlocked then
            if slot == 13 then st.cdId13, st.cdS13, st.cdD13 = info.itemID, info.cdStart, info.cdDur
            else st.cdId14, st.cdS14, st.cdD14 = info.itemID, info.cdStart, info.cdDur end
        end
    end
    st.cdSnapReady = not st.unlocked
    SyncDriver()
    if st.flyoutOpen then fly.Refresh() end
end
TRK.UpdateSlots = ux.UpdateSlots

-- ---------------------------------------------------------------------------------------------
-- Ticker & Module Lifecycle (Combat-Lockdown Safe)
-- ---------------------------------------------------------------------------------------------
local function StopTicker()
    if st.ticker and st.ticker.Cancel then pcall(st.ticker.Cancel, st.ticker) end
    st.ticker = nil
    st.live[13], st.live[14] = nil, nil
    st.cdSnapReady = false
    ui.cache[13], ui.cache[14] = {}, {}
    st.driverAcc, st.aqWatchAcc = 0, 0
    if ui.driver and ui.driver:IsShown() then ui.driver:Hide() end
end


local function Activate()
    -- Never build SecureActionButtonTemplate dock or mutate secure attributes in combat lockdown!
    if S.Locked() and (not ui.dock or not st.active) then
        st.pendingActivate = true
        st.heldInCombat = false
        return
    end
    local wasActive = st.active
    if not wasActive then st.bagDirty = true end
    -- The spec may have changed while the dock was disabled. Seed and
    -- validate its lists before the first timer or cooldown reads them.
    if st.specSure and not S.Locked() then
        local _, cp = EnsureSpecProfile()
        cp.lastSpec = st.spec
    end
    st.worldAt = st.worldAt or Now()   -- on from the login: this runs before PLAYER_ENTERING_WORLD
    st.pendingActivate = false
    ux.EnsureDock()
    st.active = true
    st.heldInCombat = false
    ux.LayoutDock()
    if not S.Locked() then ui.dock:Show() end
    ux.ApplyBindings()
    ux.UpdateSlots()
    if not wasActive then
        S.RegisterWanted()
    end
    mnt.Check()
    aq.Evaluate()
end

local function Deactivate()
    if st.queue[13] or st.queue[14] then aq.Reset(true) end
    if st.quickBind then ux.SetQuickBind(false, true) end
    fly.Hide(true)
    st.pendingActivate = false
    if S.Locked() then
        -- Secure dock stays usable until combat ends; hide immediately on PLAYER_REGEN_ENABLED.
        if st.active then st.heldInCombat = true end
        return
    end
    local wasActive = st.active
    st.active = false
    st.heldInCombat = false
    StopTicker()
    if ui.dock then ui.dock:Hide() end
    SyncSlotAttributes()
    if wasActive then
        S.RegisterWanted()
    end
end

function TRK.Refresh()
    if Enabled() then
        Activate()
    else
        Deactivate()
    end
end

function TRK.RefreshFonts()
    if not ui.slots then return end
    local sz = SlotSize()
    for _, slot in ipairs(C.SLOTS) do
        local b = ui.slots[slot]
        if b then
            LayFace(b, b.overlay, sz)
            -- Without its outline the key drowns in a bright picture.
            pcall(ns.SetFont, b.keyFs, ns.UI.TYPE.MICRO, "OUTLINE")
        end
    end
end

anchor.OnUnlock = function(on)
    st.unlocked = on == true
    if st.unlocked then
        fly.Hide(true)
        if st.quickBind then ux.SetQuickBind(false, true) end
        ux.EnsureDock()
        ux.LayoutDock()
        if not S.Locked() then ui.dock:Show() end
        ux.UpdateSlots()
    else
        if not Enabled() then
            if ui.dock and not S.Locked() then ui.dock:Hide() end
        else
            ux.UpdateSlots()
        end
    end
end

function m.WantsEvent()
    return Enabled() or st.active or st.heldInCombat or st.pendingActivate
        or st.mountRestore ~= nil or st.queue[13] ~= nil or st.queue[14] ~= nil
end

-- A loading screen can straddle the pre-swap deadline. The profile read
-- itself evaluates the list, before the regular world event is dispatched.
function m.BeforeWorld()
    st.bagDirty = true
    for id in pairs(st.zeroAt) do st.zeroAt[id] = nil end
    aq.Reset(true)
    if not (st.active or Enabled()) then return end
    st.worldAt = Now()
    ns.After(C.WORLD_SETTLE + 0.1, aq.Evaluate)
end

-- After every read of the talents, and so after every switch (Specs.lua, S.Refresh).
function m.OnProfile()
    local changed = SyncSpec()
    if changed then
        aq.Reset()
        ns.After(C.SPEC_SETTLE + 0.1, aq.Evaluate)
    elseif not st.specSure then
        aq.Reset(true)
    end
    st.wasMounted = IsMountedPlain()
    if not Enabled() and not st.active and not ui.dock then return end
    TRK.Refresh()
    NotifyList()
end

function m.OnOption(_, key)
    if key == "keybind" then
        ux.UpdateSlots()
        return
    end
    if not key or key == "warningsOnly" or key == "globalScale" or key:sub(1, 7) == "trinket" then
        TRK.Refresh()
        NotifyList()
    end
end
m.OnOptionCombat = m.OnOption

function m.OnCombat(_, entering)
    if entering then
        if st.quickBind then ux.SetQuickBind(false, true) end
        if st.flyoutOpen then fly.Refresh() end
        return
    end
    if st.pendingActivate and Enabled() then
        Activate()
    elseif st.heldInCombat and not Enabled() then
        Deactivate()
        S.RegisterWanted()
        return
    end
    if not st.active and not st.mountRestore and not st.queue[13] and not st.queue[14] then return end
    if st.pendingRebuild then ux.LayoutDock() end
    if st.pendingBind then ux.ApplyBindings() end
    ux.FlushQueue(true)
    mnt.Check()
    aq.Evaluate()
    ux.UpdateSlots()
    if not st.active and not st.mountRestore then S.RegisterWanted() end
end

function m.OnEvent(_, ev, arg1, _, arg3)
    if ev == "ITEM_UNLOCKED" and st.trying then st.bagDirty = true; return end
    local castStop = ev == "UNIT_SPELLCAST_STOP" or ev == "UNIT_SPELLCAST_CHANNEL_STOP" or ev == "UNIT_SPELLCAST_INTERRUPTED"
    if castStop then
        if arg1 ~= "player" or S.inCombat then return end
        if not (st.queue[13] or st.queue[14]) then
            if st.active then aq.Evaluate() end
            return
        end
    end
    if not st.active then
        -- If Trinket Menu was disabled while mounted (or mid-restore), keep finishing the pending mount restore.
        if st.mountRestore or st.queue[13] or st.queue[14] then
            if ev == "PLAYER_EQUIPMENT_CHANGED" and (arg1 == 13 or arg1 == 14) then
                st.bagDirty = true
                local eq = EquippedID(arg1)
                if st.mountRestore and st.mountRestore.slot == arg1
                    and eq and eq ~= st.mountRestore.itemID and eq ~= FindMountTrinket() then
                    st.mountRestore = nil
                end
                if st.queue[arg1] and eq == st.queue[arg1] then st.queue[arg1] = nil end
                ux.FlushQueue()
            elseif ev == "PLAYER_MOUNT_DISPLAY_CHANGED" or (ev == "UNIT_AURA" and arg1 == "player") then
                mnt.Check()
            elseif ev == "LOOT_OPENED" then
                st.inLoot = true
            elseif ev == "LOOT_CLOSED" then
                st.inLoot = false
                ux.FlushQueue()
            elseif ev == "ITEM_UNLOCKED" or ev == "BAG_UPDATE_DELAYED" or ev == "PLAYER_ALIVE"
                or ev == "PLAYER_UNGHOST" or ev == "PLAYER_CONTROL_GAINED"
                or castStop then
                st.bagDirty = true
                ux.FlushQueue()
            end
            if not st.mountRestore and not st.queue[13] and not st.queue[14] then
                S.RegisterWanted()
            end
        end
        return
    end
    if ev == "BAG_UPDATE_DELAYED" then
        st.bagDirty = true
        ux.FlushQueue()
        aq.Evaluate()
        ux.UpdateSlots()
        NotifyList()
    elseif ev == "PLAYER_EQUIPMENT_CHANGED" then
        if arg1 == 13 or arg1 == 14 then
            st.equipAt[arg1] = Now()
            st.bagDirty = true
            local eq = EquippedID(arg1)
            if eq then st.asked[eq] = nil end
            -- Changed in the character window while the mount swap waited: the player's pick as well.
            if st.mountHeld and eq ~= st.mountHeld and arg1 == ((Db().trinketMountSlot == 13) and 13 or 14) then
                ux.OwnPick(arg1)
            end
            if st.mountRestore and st.mountRestore.slot == arg1
                and eq and eq ~= st.mountRestore.itemID and eq ~= FindMountTrinket() then
                st.mountRestore = nil
            end
            if st.queue[arg1] and eq == st.queue[arg1] then
                st.queue[arg1] = nil
            end
            ux.FlushQueue()
            ux.UpdateSlots()
            NotifyList()
        end
    elseif ev == "BAG_UPDATE_COOLDOWN" then
        ux.UpdateSlots()
        if not S.inCombat then aq.Evaluate() end
    elseif ev == "SPELL_UPDATE_COOLDOWN" then
        -- Keep shared cooldowns (e.g. Will of the Forsaken -> Insignia, shared 20s trinket CDs) in sync,
        -- while skipping repaints and queue checks when neither equipped trinket's ID or cooldown changed.
        if not CooldownsUnchanged() then
            ux.UpdateSlots()
            if not S.inCombat then aq.Evaluate() end
        end
    elseif ev == "UNIT_SPELLCAST_SUCCEEDED" and arg1 == "player" then
        local matched = false
        if Num(arg3) and arg3 > 0 then
            for _, slot in ipairs(C.SLOTS) do
                local id = EquippedID(slot)
                local meta = id and LookupTrinketMeta(id) or nil
                if meta and meta.b == arg3 and ((meta.d and meta.d > 0) or (meta.g and meta.g > 0) or meta.n) then
                    local now = Now()
                    st.castAt[slot] = { start = now, itemID = id, cat = meta.g or 0, seen = true }
                    if meta.d and meta.d > 0 then RecordBuffStart(slot, id, now, meta) end
                    matched = true
                elseif id and not meta and ItemUseSpellID(id) == arg3 then
                    matched = true
                end
            end
        end
        if matched or st.learnWatch then ux.UpdateSlots() end
    elseif castStop or ev == "ITEM_UNLOCKED"
        or ev == "PLAYER_ALIVE" or ev == "PLAYER_UNGHOST" or ev == "PLAYER_CONTROL_GAINED" then
        if ev == "ITEM_UNLOCKED" then st.bagDirty = true end
        ux.FlushQueue()
        aq.Evaluate()
        ux.UpdateSlots()
    elseif ev == "LOOT_OPENED" then
        st.inLoot = true
    elseif ev == "LOOT_CLOSED" then
        st.inLoot = false
        ux.FlushQueue()
        aq.Evaluate()
    elseif ev == "PLAYER_MOUNT_DISPLAY_CHANGED" then
        mnt.Check()
    elseif ev == "UNIT_AURA" and arg1 == "player" then
        if not S.inCombat then
            if st.learnWatch then CheckLearnOOC() end
            if Db().trinketMountSwap or st.mountRestore then mnt.Check() end
            if st.live[13] or st.live[14] then
                ux.UpdateSlots()
                aq.Evaluate()
            end
        end
    elseif ev == "EQUIP_BIND_CONFIRM" or ev == "EQUIP_BIND_TRADEABLE_CONFIRM" or ev == "EQUIP_BIND_REFUNDABLE_CONFIRM" then
        -- Only a prompt about our own try: the player may be putting on a new chest at the same time.
        local id = st.trying or (st.tried and Now() - st.tried.at < 1 and st.tried.itemID) or nil
        if id then
            st.asked[id] = true
            for _, slot in ipairs(C.SLOTS) do
                if st.queue[slot] == id then st.queue[slot] = nil end
            end
        end
    elseif ev == "UPDATE_BINDINGS" then
        ux.UpdateSlots()
    elseif ev == "PLAYER_ENTERING_WORLD" and S.refreshPending then
        -- A locked profile waits for combat to end. Only repaint a dock
        -- that was already active when the loading screen started.
        ux.UpdateSlots()
    end
end

function m.State()
    local db = Db()
    if not db.trinketMenu then return false, "option:trinketMenu" end
    if ns.WarningsOnly(db) then return false, "warningsOnly" end
    return true, nil
end

-- /hc check diagnostic lines (strictly read-only, <= 76 chars, zero names/secrets)
function m.Check(_, add)
    local db = Db()
    local s13 = ReadSlotState(13)
    local s14 = ReadSlotState(14)
    local qn = (st.queue[13] and 1 or 0) + (st.queue[14] and 1 or 0)
    local sp = PeekSpecProfile()
    local q13 = sp and sp.queue and sp.queue[13]
    local q14 = sp and sp.queue and sp.queue[14]
    local aq13 = q13 and q13.enabled and (st.aqPaused[13] and "p" or "1") or "0"
    local aq14 = q14 and q14.enabled and (st.aqPaused[14] and "p" or "1") or "0"
    local kb = (EffectiveKey(13) and 1 or 0) + (EffectiveKey(14) and 1 or 0)
    local mntFlag = db.trinketMountSwap and (st.mountRestore and "r" or st.mountHeld and "h" or "1") or "0"
    local flyout = st.flyoutOpen and ui.flyout
    local view = flyout and (" fly=" .. (db.trinketFlyoutView == "list" and "l" or "g")
        .. flyout.page .. "/" .. flyout.pages) or ""
    if TRK.pickPager and TRK.pickPager:IsVisible() then
        view = view .. " pick=" .. TRK.pickPager.page .. "/" .. TRK.pickPager.pages
    end
    add(("spec=%s%s list=%d/%d%s"):format(SpecKey(), st.specSure and "" or "?",
        q13 and q13.items and #q13.items or 0, q14 and q14.items and #q14.items or 0, view))
    add(("s13=%d:%s s14=%d:%s q=%d aq=%s/%s h=%d/%d m=%s kb=%d w=%s"):format(
        s13.itemID or 0, s13.kind, s14.itemID or 0, s14.kind, qn, aq13, aq14,
        aq.Holds(13, s13) and 1 or 0, aq.Holds(14, s14) and 1 or 0, mntFlag, kb, qn > 0 and st.waitWhy or "-"
    ))
end

-- Live preview stage for Options (reuses every frame across Refresh calls)
function TRK.Sample(parent)
    local UI = ns.UI
    local COL, SIG = UI.COLOR, UI.SIGNAL
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(220, 64)
    local shell = CreateFrame("Frame", nil, f)
    shell:SetPoint("CENTER", f, "CENTER", 0, 0)
    shell.bg = UI.Fill(shell, "BACKGROUND", COL.ink, C.PLATE_ALPHA)
    shell.bg:SetAllPoints()
    shell.rim = UI.Border(shell, COL.line, 1, "BORDER", 1)

    local function MakeSample(tex, keyTxt)
        local s = CreateFrame("Frame", nil, shell)
        s.keyBg = UI.Fill(s, "BACKGROUND", COL.key, 1)
        s.keyBg:SetAllPoints()
        s.inner = CreateFrame("Frame", nil, s)
        s.inner:SetPoint("TOPLEFT", s, "TOPLEFT", 1, -1)
        s.inner:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -1, 1)
        s.icon = s.inner:CreateTexture(nil, "ARTWORK")
        s.icon:SetAllPoints()
        s.icon:SetTexture(tex)
        s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        if UI.IconVignette then s.iconVignette = UI.IconVignette(s.inner, s.icon, 1) end
        BuildFace(s, s.inner)
        s.dot = ReadyDot(s.inner)
        s.keyFs:SetText(keyTxt)
        s.keyFs:Show()
        return s
    end

    -- The first one's buff runs, the second one is ready.
    local s1 = MakeSample("Interface\\Icons\\INV_Misc_ArmorKit_09", "T1")
    local s2 = MakeSample("Interface\\Icons\\INV_Jewelry_Talisman_01", "T2")
    s1.timeFs:SetText("14")
    UI.Tint(s1.timeFs, SIG.run.text)
    s1.footTrack = UI.Fill(s1.inner, "OVERLAY", COL.key, 0.94, 3)
    s1.footTrack:SetPoint("BOTTOMLEFT", s1.inner, "BOTTOMLEFT", 0, 0)
    s1.footTrack:SetPoint("BOTTOMRIGHT", s1.inner, "BOTTOMRIGHT", 0, 0)
    s1.footTrack:SetHeight(C.FOOT_H)
    s1.foot = UI.Fill(s1.inner, "OVERLAY", SIG.run.line, 1, 4)
    s1.foot:SetPoint("BOTTOMLEFT", s1.inner, "BOTTOMLEFT", 0, 0)
    s1.foot:SetHeight(C.FOOT_H)

    function f.Refresh()
        local db = Db()
        local sz = math.min(C.MAX_SIZE, math.max(C.MIN_SIZE, tonumber(db.trinketSlotSize) or C.DEFAULT_SIZE))
        local showBg = db.trinketBg == true
        local pad = showBg and C.PAD or 0
        local vert, gap = db.trinketLayout == "col", SlotGap()
        local showBuff = true
        s1:SetSize(sz, sz); s2:SetSize(sz, sz)
        s1.foot:SetWidth(math.floor((sz - 2) * 0.7))
        LayFace(s1, s1.inner, sz)
        s1:ClearAllPoints(); s2:ClearAllPoints()
        if vert then
            shell:SetSize(sz + pad * 2, sz * 2 + gap + pad * 2)
            s1:SetPoint("TOPLEFT", shell, "TOPLEFT", pad, -pad)
            s2:SetPoint("TOPLEFT", s1, "BOTTOMLEFT", 0, -gap)
            f:SetSize(sz + pad * 2 + 24, sz * 2 + gap + 12)
        else
            shell:SetSize(sz * 2 + gap + pad * 2, sz + pad * 2)
            s1:SetPoint("TOPLEFT", shell, "TOPLEFT", pad, -pad)
            s2:SetPoint("TOPLEFT", s1, "TOPRIGHT", gap, 0)
            f:SetSize(sz * 2 + gap + 28, sz + 18)
        end
        s1.footTrack:SetShown(showBuff)
        s1.foot:SetShown(showBuff)
        s1.timeFs:SetShown(showBuff)
        s1.dot:SetShown(false)
        s2.dot:SetShown(false)
        shell.bg:SetShown(showBg)
        for _, e in ipairs(shell.rim) do e:SetShown(showBg) end
    end
    function f.Scale() return ns.TrinketScale() end
    function f.Extent() return 0, 4, 0, 4 end
    f.Refresh()
    return f
end

return TRK
