-- CombatGuard.lua: cross-class Combat Fail Guard for WoW Forever (Interface 16001).
--
-- Catches easily missed combat states that silently cost DPS or cause dungeon/raid wipes,
-- without duplicating existing class reminders (Paladin Blessing/Prot NO RF/Shield, Shaman
-- Imbue/Shield/Totem, Balance Moonkin, Hunter Cheetah/Pack/Pet, Demo Warlock Pet) and without
-- overlapping HIVE Guild Tools (pre-pull raid ready checks):
--   * Plain-API guards via S.Hint:
--       - Rogue MH & OH weapon poisons missing in combat or low (< 3 min / <= 5 charges) OOC
--         (C_Item.GetWeaponEnchantInfo is plain in combat; Reminders.lua).
--         (Temporary weapon oils & sharpening stones: the optional Consumable Bar.)
--       - Instance pet-taunt guard (Hunter Growl / Warlock Torment autocast in dungeons & raids).
--   * Native AuraContainer guards (zero secret reads, docked onto unified Combat Warnings anchor):
--       - Priest: NO SHADOWFORM (when Shadowform talented), NO INNER FIRE
--       - Mage: NO ARMOR (Frost / Ice / Mage / Molten Armor)
--       - Warlock: NO ARMOR (Demon Skin / Demon Armor)
--       - Warrior: NO BATTLE SHOUT (HELPFUL: any warrior's shout clears it)
--       - Paladin: NO AURA (HELPFUL: any paladin aura clears it), RIGHTEOUS FURY ON (Ret/Holy OOC & combat),
--                  NO RIGHTEOUS FURY (Prot with Holy Shield: combat, post-rez OOC, hostile-target pre-pull OOC)
--       - Hunter: VIPER ON (native presence container x UnitPowerPercent Mana >= threshold curve)
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L

local CG = {}
ns.CombatGuard = CG

local C = {
    TICK = 0.5,
    LOW_MS = 180000,   -- 3 minutes OOC low-enchant warning
    LOW_CHARGES = 5,   -- <= 5 remaining poison charges OOC
    -- A pill shares the notice height and spacing. Its width follows the actual word and icon.
    PILL_W = 156,
    PILL_H = ns.UI.NOTICE.H,
    PILL_GAP = 4,
    VIPER_AT = 0.80,
    ICON_POISON = 2818,
    ICON_GROWL = 2649,
    ICON_TORMENT = 3716,
    ICON_SHOUT = 6673,
    ICON_SHADOW = 15473,
    ICON_INNER = 588,
    ICON_MAGE_ARMOR = 6117,
    ICON_DEMON_ARMOR = 706,
    ICON_AURA = 465,
    ICON_RF = 25780,
    ICON_VIPER = 415423,
}

S.Text({
    CG_PAGE = { "Warnings", "Warnungen" },
    CG_PAGE_SUB = {
        "Missing buffs, poisons, pet taunt and melee range",
        "Fehlende Buffs, Gifte, Begleiter-Spott und Nahkampf",
    },
    CG_ANCHOR = { "Class Warnings", "Klassenwarnungen" },
    -- Two switches a player could not tell apart by their names alone: each says under its name what it
    -- covers. The first is the master of every warning the addon shows (class pages and consumables too), the
    -- second this page's own checks.
    CG_ENABLE = { "Class Warnings", "Klassenwarnungen" },
    CG_ENABLE_TIP = {
        "The switch for the buffs, poisons and pet warnings below.",
        "Der Schalter für die Buff-, Gift- und Begleiter-Warnungen darunter.",
    },
    CG_ROGUE_POISON = { "Poisons", "Gifte" },
    CG_LEVEL_POISON = { "level 20", "Stufe 20" },
    CG_ROGUE_POISON_TIP = {
        "Missing or nearly gone, for both weapons. Only in dungeons and raids, and only if you carry some.",
        "Fehlend oder fast leer, für beide Waffen. Nur in Dungeons und Raids und nur, wenn du welche dabeihast.",
    },
    CG_SEC_SELF = { "Buffs", "Buffs" },
    CG_SHADOWFORM = { "No Shadowform", "Keine Schattengestalt" },
    CG_SHADOWFORM_TIP = {
        "In combat, and in dungeons and raids before the pull.",
        "Im Kampf, in Dungeons und Raids auch vor dem Pull.",
    },
    CG_INNER_FIRE = { "No Inner Fire", "Kein Inneres Feuer" },
    CG_INNER_FIRE_TIP = {
        "In combat, and in dungeons and raids before the pull.",
        "Im Kampf, in Dungeons und Raids auch vor dem Pull.",
    },
    CG_MAGE_ARMOR = { "No Armor", "Keine Rüstung" },
    CG_MAGE_ARMOR_TIP = {
        "Frost, Ice, Mage or Molten Armor all count.",
        "Frost-, Eis-, Magische und Glühende Rüstung zählen alle.",
    },
    CG_WL_ARMOR = { "No Demon Armor", "Keine Dämonenrüstung" },
    CG_WL_ARMOR_TIP = { "Demon Skin counts too.", "Dämonenhaut zählt auch." },
    CG_BATTLE_SHOUT = { "No Battle Shout", "Kein Schlachtruf" },
    CG_BATTLE_SHOUT_TIP = {
        "In combat. Another warrior's shout counts too.",
        "Im Kampf. Der Ruf eines anderen Kriegers zählt auch.",
    },
    CG_PALADIN_AURA = { "No Aura", "Keine Aura" },
    CG_PALADIN_AURA_TIP = { "Another paladin's aura counts too.", "Die Aura eines anderen Paladins zählt auch." },
    CG_PALADIN_RF = { "Righteous Fury On", "Righteous Fury an" },
    CG_PALADIN_RF_TIP = {
        "As Retribution or Holy, so you don't pull aggro by mistake.",
        "Als Vergelter oder Heilig, damit du nicht aus Versehen Aggro ziehst.",
    },
    CG_HUNTER_VIPER = { "Viper On", "Viper an" },
    CG_HUNTER_VIPER_TIP = {
        "VIPER ON in combat when you have enough mana again.",
        "VIPER ON im Kampf, wenn du wieder genug Mana hast.",
    },
    CG_VIPER_AT = { "Enough Mana from", "Genug Mana ab" },
    CG_VIPER_AT_TIP = { "", "" },
    CG_PET_TAUNT = { "Pet Taunt On", "Begleiter-Spott an" },
    CG_PET_TAUNT_TIP = {
        "When Growl or Torment is on auto-cast in dungeons and raids.",
        "Wenn Knurren oder Qual in Dungeons und Raids auf Automatik steht.",
    },
    CG_SEC_MORE = { "More", "Weitere" },
    CG_TRINKET_WARN = { "Wrong Trinket", "Falsches Trinket" },
    CG_TRINKET_WARN_TIP = {
        "When you still wear a mount trinket or teleporter in a dungeon or raid. Quiet in combat.",
        "Wenn du im Dungeon oder Raid noch ein Reit-Trinket oder einen Teleporter trägst. Im Kampf still.",
    },
    V1_WARN_ONLY_HINT = { "Pauses class tiles and proc cards", "Pausiert Kacheln und Proc-Karten" },
})

S.WatchKnown("shadowform", "innerFire", "mageArmors", "demonArmor", "battleShout", "paladinAuraBase", "righteousFury", "aspectViper")

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    UNIT_INVENTORY_CHANGED = true,
    PLAYER_EQUIPMENT_CHANGED = true,
    BAG_UPDATE_DELAYED = true,
    UNIT_POWER_FREQUENT = true,
    UNIT_PET = true,
    PET_BAR_UPDATE = true,
    ZONE_CHANGED_NEW_AREA = true,
    LOADING_SCREEN_DISABLED = true,
    PLAYER_MOUNT_DISPLAY_CHANGED = true,
    PLAYER_ALIVE = true,
    PLAYER_UNGHOST = true,
    PLAYER_DEAD = true,
}

local m = S.Module({
    key = "combatGuard",
    classes = nil,
    hints = true,
    defaults = {
        combatGuard = true,
        cgRoguePoison = true,
        cgShadowform = true,
        cgInnerFire = true,
        cgMageArmor = true,
        cgWarlockArmor = true,
        cgBattleShout = true,
        cgPaladinAura = true,
        cgPaladinRF = true,
        cgHunterViper = true,
        cgViperAt = C.VIPER_AT,
        cgPetTaunt = true,
        cgTrinketWarn = true,
    },
    events = EVENTS,
    WantsEvent = function(_, event, class)
        -- Pet autocast can change without another spell or target event. Keep the two
        -- notifications on pet classes so a switch in combat needs no registration.
        if event == "UNIT_PET" or event == "PET_BAR_UPDATE" then return class == "HUNTER" or class == "WARLOCK" end
        if ns.db and ns.db.combatWarnings == false then return false end
        if event == "UNIT_POWER_FREQUENT" then return class == "HUNTER" end
        if event == "UNIT_INVENTORY_CHANGED" or event == "BAG_UPDATE_DELAYED" then
            return class == "ROGUE"
        end
        return true
    end,
})
CG.module = m
S.Want(EVENTS)

local Db = S.Db
local function GuardOn() return Db().combatWarnings ~= false and Db().combatGuard ~= false end
local function Class() return S.class or ns.PlayerClass() end
local Num = S.Num
---@secret-guard v accessible
local function Bool(v) return Plain(v) and type(v) == "boolean" end
local TF = S.TF

local function IsGroupInstance()
    return S.InGroupInstance()
end

local BAG_ITEMS = {
    -- All Classic & Forever Rogue poison vials (Instant VI..I, Deadly V..I [apply Forever debuffs 434312..434316],
    -- Occult II/I, Sebacious, Numbing, Atrophic, Wound IV..I, Crippling II..I, Mind-numbing III..I).
    poisons = {
        8928, 8927, 8926, 6950, 6949, 6947,
        20844, 8985, 8984, 2893, 2892,
        234444, 226374, 217345, 217346, 217347,
        10922, 10921, 10920, 10918,
        3776, 3775, 9186, 6951, 5237,
    },
}

-- Bags only: never count bank, reagent bank, or warband/account bank.
local function ItemCount(itemID)
    local fn = (_G.C_Item and _G.C_Item.GetItemCount) or _G.GetItemCount
    if type(fn) ~= "function" then return nil end
    local ok, n = pcall(fn, itemID, false, false, false, false)
    if ok and Num(n) then return n end
    return nil
end

local function FirstCarried(list)
    for i = 1, #list do
        local id = list[i]
        local n = ItemCount(id)
        if n == nil then return nil end
        if n > 0 then return id end
    end
    return false
end

local WEAPON_LOCS = {
    INVTYPE_WEAPON = true,
    INVTYPE_WEAPONMAINHAND = true,
    INVTYPE_WEAPONOFFHAND = true,
    INVTYPE_2HWEAPON = true,
}

local wpnSlotCache, wpnApiRef, wpnInstApiRef = {}, nil, nil
local function SlotIsWeapon(slot, useCache)
    local getID = _G.GetInventoryItemID
    if type(getID) ~= "function" then return nil end
    local item = _G.C_Item
    local instFn = item and item.GetItemInfoInstant or nil
    if useCache and wpnApiRef == getID and wpnInstApiRef == instFn then
        local cached = wpnSlotCache[slot]
        if cached ~= nil then return cached == true end
    end
    local ok, id = pcall(getID, "player", slot)
    if not (ok and Plain(id)) then return nil end
    local res
    if id == nil or id == 0 then
        res = false
    elseif type(instFn) ~= "function" then
        res = true
    else
        local okI, _, _, _, loc, _, classID, subClassID = pcall(instFn, id)
        if okI and Num(classID) and Num(subClassID) then
            -- Exclude fishing poles (class 2, subclass 20) and non-weapons (shields, held-in-offhand).
            res = classID == 2 and subClassID ~= 20
        elseif okI and Plain(loc) and type(loc) == "string" and loc ~= "" then
            res = WEAPON_LOCS[loc] == true
        else
            return nil
        end
    end
    wpnApiRef, wpnInstApiRef = getID, instFn
    wpnSlotCache[slot] = res
    return res
end

local function PlayerLevel()
    local fn = _G.UnitLevel
    if type(fn) ~= "function" then return nil end
    local ok, lvl = pcall(fn, "player")
    if ok and Num(lvl) and lvl > 0 then return lvl end
    return nil
end

-- A rogue learns poisons at 20: until then none is missed.
local function BeforePoisons()
    local level = PlayerLevel()
    return level ~= nil and level < 20
end

local function AurasSecret()
    local sec = _G.C_Secrets
    if sec and type(sec.ShouldAurasBeSecret) == "function" then
        local ok, res = pcall(sec.ShouldAurasBeSecret)
        if ok and res == true then return true end
    end
    return false
end

local function ReadSlotEnchant(slotEnum, wantType)
    local item = _G.C_Item
    if not (slotEnum and item and type(item.GetWeaponEnchantInfo) == "function") then return nil end
    local ok, list = pcall(item.GetWeaponEnchantInfo, slotEnum)
    if not (ok and Plain(list) and type(list) == "table") then return nil end
    local permType = _G.Enum and _G.Enum.ItemEnchantType and _G.Enum.ItemEnchantType.Permanent
    local found, bestMs, bestCh, bestId, bestIcon, bestType = false, -1, 0, nil, nil, nil
    for i = 1, #list do
        local e = list[i]
        if not (Plain(e) and type(e) == "table" and Plain(e.hasEnchant)) then return nil end
        if e.hasEnchant == true then
            if e.enchantType ~= nil and not Plain(e.enchantType) then return nil end
            local eType = e.enchantType
            local match
            if wantType ~= nil and eType ~= nil then
                match = (eType == wantType)
            else
                match = not (permType and eType == permType)
            end
            if match then
                local ms = Num(e.timeLeft) and e.timeLeft or 0
                local ch = (Num(e.charges) and e.charges) or (Num(e.numCharges) and e.numCharges) or 0
                local eid = (Num(e.enchantID) and e.enchantID > 0) and e.enchantID or nil
                local icon = (Num(e.enchantIconID) and e.enchantIconID > 0) and e.enchantIconID or nil
                if not found or ms > bestMs then
                    found, bestMs, bestCh, bestId, bestIcon, bestType = true, ms, ch, eid, icon, eType
                end
            end
        end
    end
    if found then return true, bestMs, bestCh, bestId, bestIcon, bestType end
    return false, 0, 0, nil, nil, nil
end

local enchantBuf = {}
local function ReadWeaponEnchants(wantType)
    local ws = _G.Enum and _G.Enum.WeaponSlot
    if ws and ws.MainHand and _G.C_Item and type(_G.C_Item.GetWeaponEnchantInfo) == "function" then
        local mh, mhMs, mhCh, mhId, mhIcon, mhType = ReadSlotEnchant(ws.MainHand, wantType)
        if mh ~= nil then
            local oh, ohMs, ohCh, ohId, ohIcon, ohType = false, 0, 0, nil, nil, nil
            if ws.OffHand then
                local rOh, rMs, rCh, rId, rIcon, rType = ReadSlotEnchant(ws.OffHand, wantType)
                if rOh == nil then return nil end
                oh, ohMs, ohCh, ohId, ohIcon, ohType = rOh, rMs, rCh, rId, rIcon, rType
            end
            enchantBuf.mh, enchantBuf.mhMs, enchantBuf.mhCh = mh, mhMs, mhCh
            enchantBuf.mhId, enchantBuf.mhIcon, enchantBuf.mhType = mhId, mhIcon, mhType
            enchantBuf.oh, enchantBuf.ohMs, enchantBuf.ohCh = oh, ohMs, ohCh
            enchantBuf.ohId, enchantBuf.ohIcon, enchantBuf.ohType = ohId, ohIcon, ohType
            return enchantBuf
        end
    end
    local fn = _G.GetWeaponEnchantInfo
    if type(fn) ~= "function" then return nil end
    local ok, hasMH, mhMs, mhCh, mhId, hasOH, ohMs, ohCh, ohId = pcall(fn)
    if not ok then return nil end
    if not (Plain(hasMH) and Plain(hasOH)) then return nil end
    enchantBuf.mh = hasMH == true
    enchantBuf.mhMs = Num(mhMs) and mhMs or 0
    enchantBuf.mhCh = Num(mhCh) and mhCh or 0
    enchantBuf.mhId = (Num(mhId) and mhId > 0) and mhId or nil
    enchantBuf.mhIcon, enchantBuf.mhType = nil, nil
    enchantBuf.oh = hasOH == true
    enchantBuf.ohMs = Num(ohMs) and ohMs or 0
    enchantBuf.ohCh = Num(ohCh) and ohCh or 0
    enchantBuf.ohId = (Num(ohId) and ohId > 0) and ohId or nil
    enchantBuf.ohIcon, enchantBuf.ohType = nil, nil
    return enchantBuf
end

local function ReadPetTaunt(class)
    if class ~= "HUNTER" and class ~= "WARLOCK" then return false, "class" end
    local okE, exists = pcall(_G.UnitExists, "pet")
    if not (okE and Bool(exists) and exists) then return false, "noPet" end
    local okD, dead = pcall(_G.UnitIsDeadOrGhost, "pet")
    if okD and Bool(dead) and dead then return false, "petDead" end
    local ranks = class == "HUNTER" and S.RANKS.petGrowl or S.RANKS.petTorment
    local api = (_G.C_Spell and _G.C_Spell.GetSpellAutoCast) or _G.GetSpellAutocast
    if type(api) ~= "function" then return nil, "noApi" end
    local seenFalse = false
    for i = #ranks, 1, -1 do
        local id = ranks[i]
        local ok, autoable, enabled = pcall(api, id)
        if ok and Bool(autoable) and Bool(enabled) then
            if autoable and enabled then return true, "auto" end
            if autoable then seenFalse = true end
        else
            local name = S.SpellName(id)
            if name then
                local okN, aN, eN = pcall(api, name)
                if okN and Bool(aN) and Bool(eN) then
                    if aN and eN then return true, "auto" end
                    if aN then seenFalse = true end
                end
            end
        end
    end
    if seenFalse then return false, "off" end
    return nil, "unread"
end

-- ---------------------------------------------------------------------------------------------
-- State & /hc check notes.
-- ---------------------------------------------------------------------------------------------
local st = {
    hadTemp = false,
    mh = nil,
    oh = nil,
    weaponWhy = "idle",
    lastKind = nil,
    lastIcon = nil,
    lastItem = nil,
    lastEnchantId = nil,
    bagKind = nil,
    bagIcon = nil,
    bagItem = nil,
    bagDirty = true,
    bagReadable = nil,
    bagClass = nil,
    bagFit = nil,
    bagSub = nil,
    bagPreferOil = nil,
    bagHealer = nil,
    bagLastItem = nil,
    bagLastKind = nil,
    lastDepleted = false,
    petTaunt = nil,
    petWhy = "idle",
    viperWhy = "idle",
    unlocked = false,
    built = {},
    failed = {},
    pending = {},
}
CG.state = st

local function RefreshCarried(class)
    if class ~= "ROGUE" then return end
    if not st.bagDirty and st.bagClass == class then return end
    st.bagClass = class
    local pid = FirstCarried(BAG_ITEMS.poisons)
    st.bagReadable = pid ~= nil
    st.bagDirty = pid == nil
    if pid and pid ~= false then
        st.bagKind, st.bagItem, st.bagIcon = "poison", pid, nil
    else
        st.bagKind, st.bagItem, st.bagIcon = nil, nil, nil
    end
end

local said = {}
local function Say(slot, what)
    if said[slot] == what then return end
    said[slot] = what
    S.Note(m, slot .. "=" .. tostring(what))
end

-- ---------------------------------------------------------------------------------------------
-- Native self-buff & Viper-high-mana pills (dedicated movable combatGuard anchor).
-- ---------------------------------------------------------------------------------------------
local NATIVE_DEFS = {
    PRIEST = {
        { key = "shadowform", opt = "cgShadowform", ranks = "shadowform", filter = "HELPFUL|PLAYER",
            word = "NO SHADOWFORM", icon = C.ICON_SHADOW, mode = "missing", ooc = IsGroupInstance, w = 148, order = 30,
            want = function() return Db().cgShadowform ~= false and S.Has("shadowform") end },
        { key = "innerFire", opt = "cgInnerFire", ranks = "innerFire", filter = "HELPFUL|PLAYER",
            word = "NO INNER FIRE", icon = C.ICON_INNER, mode = "missing", ooc = IsGroupInstance, w = 136, order = 31,
            want = function() return Db().cgInnerFire ~= false and S.Knows("innerFire") == true end },
    },
    MAGE = {
        { key = "mageArmor", opt = "cgMageArmor", ranks = "mageArmors", filter = "HELPFUL|PLAYER",
            word = "NO ARMOR", icon = C.ICON_MAGE_ARMOR, mode = "missing", ooc = IsGroupInstance, w = 114, order = 30,
            want = function() return Db().cgMageArmor ~= false and S.Knows("mageArmors") == true end },
    },
    WARLOCK = {
        { key = "demonArmor", opt = "cgWarlockArmor", ranks = "demonArmor", filter = "HELPFUL|PLAYER",
            word = "NO ARMOR", icon = C.ICON_DEMON_ARMOR, mode = "missing", ooc = IsGroupInstance, w = 114, order = 30,
            want = function() return Db().cgWarlockArmor ~= false and S.Knows("demonArmor") == true end },
    },
    WARRIOR = {
        { key = "battleShout", opt = "cgBattleShout", ranks = "battleShout", filter = "HELPFUL",
            word = "NO BATTLE SHOUT", icon = C.ICON_SHOUT, mode = "missing", w = 158, order = 30,
            want = function() return Db().cgBattleShout ~= false and S.Knows("battleShout") == true end },
    },
    PALADIN = {
        { key = "paladinAura", opt = "cgPaladinAura", ranks = "paladinAuras", filter = "HELPFUL",
            word = "NO AURA", icon = C.ICON_AURA, mode = "missing", ooc = IsGroupInstance, w = 108, slot = 1, order = 30,
            want = function() return Db().cgPaladinAura ~= false and S.Knows("paladinAuraBase") == true end },
        { key = "paladinRF", opt = "cgPaladinRF", ranks = "righteousFury", filter = "HELPFUL|PLAYER",
            word = "RIGHTEOUS FURY ON", icon = C.ICON_RF, mode = "present", ooc = true, w = 172, slot = 2, order = 15,
            want = function()
                return Db().cgPaladinRF ~= false
                    and S.Knows("righteousFury") ~= false
                    and S.Talent("holyShield") == false
            end },
        { key = "protNoRF", opt = "protNoRF", ranks = "righteousFury", filter = "HELPFUL|PLAYER",
            word = "NO RIGHTEOUS FURY", icon = C.ICON_RF, mode = "missing", w = 176, slot = 2, order = 20,
            independent = true,
            ooc = function()
                return ns.Prot ~= nil and ns.Prot.NoRFOOC ~= nil and ns.Prot.NoRFOOC() == true
            end,
            want = function()
                return Db().protNoRF ~= false
                    and S.Has("holyShield")
                    and S.Knows("righteousFury") ~= false
            end },
    },
    HUNTER = {
        { key = "viper", opt = "cgHunterViper", ranks = "aspectViper", filter = "HELPFUL|PLAYER",
            word = "VIPER ON", icon = C.ICON_VIPER, mode = "viper", w = 112, order = 70,
            want = function() return Db().cgHunterViper ~= false and S.Knows("aspectViper") == true end },
    },
}

-- Whether this character can get a native warning at all: its own condition holds with its switch thought on (RIGHTEOUS FURY ON
-- never for a Prot Paladin, NO SHADOWFORM only with Shadowform talented).
local function Eligible(def)
    local db = ns.db
    if not (db and def.want) then return false end
    local saved = db[def.opt]
    db[def.opt] = nil
    local ok, yes = pcall(def.want)
    db[def.opt] = saved
    return ok and yes == true
end
-- The first of its class's checks this character gets with the settings as they are, as an example of the warnings (Specs.lua,
-- their place when unlocked): word and icon.
function CG.Example(class)
    if not GuardOn() then return end
    if class == "ROGUE" and Db().cgRoguePoison ~= false and not BeforePoisons() then return "NO MH POISON", C.ICON_POISON end
    for _, def in ipairs(NATIVE_DEFS[class] or {}) do if def.want() then return def.word, def.icon end end
    if Db().cgPetTaunt == false then return end
    if class == "WARLOCK" then return "PET TAUNT ON", C.ICON_TORMENT end
    if class == "HUNTER" and ns.Hunter.CanHavePet() ~= false then return "PET TAUNT ON", C.ICON_GROWL end
end

local function AnyNativeClass(class)
    return NATIVE_DEFS[class or Class() or ""] ~= nil
end

-- Highest native warning slot (0..2) currently reserved above specHint by CombatGuard for this class.
-- Used by Consumables.lua to stack its own native combat pills above CombatGuard without overlap.
function CG.NativeSlotCount()
    local defs = NATIVE_DEFS[Class() or ""]
    if not defs then return 0 end
    local warnOn = Db().combatWarnings ~= false
    local guardOn = GuardOn()
    local maxSlot = 0
    for i, def in ipairs(defs) do
        if (def.independent and warnOn) or guardOn then
            if def.want and def.want() then
                local s = def.slot or i
                if s > maxSlot then maxSlot = s end
            end
        end
    end
    return maxSlot
end

-- Legacy anchor defaults retained for saved-profile migration; live CombatGuard pills dock directly onto
-- the unified Combat Warnings anchor (Specs.lua specHint) so NO AURA,
-- NO RIGHTEOUS FURY and NO BLESSING move and scale as one consistent column without a second mover.
local guardAnchor = S.Anchor("combatGuard", L.CG_ANCHOR, 343, -67, C.PILL_W, C.PILL_H)
guardAnchor.module = m
guardAnchor.scaleKey = "warningScale"
guardAnchor.enabled = function() return false end
CG.anchor = S.HintAnchor() or guardAnchor

local host = {
    frame = nil,
    pills = {},
    samplePill = nil,
    viperCurve = nil,
    viperCurveAt = nil,
}
CG.host = host

-- A pill: the notice of the kit filling its parent (a pill frame of the game's template, an aura button, a preview
-- box). tone: "miss" for a missing buff, "now" for Viper at high mana (a tip: switch). Returns the notice, its
-- natural width, and for callers its icon box, icon and word.
local function BuildPillVisual(parent, word, iconSpec, tone, key)
    local n = ns.UI.Notice(parent)
    n:SetAllPoints(parent)
    local w = n:SetNotice(word, nil, tone or "miss", S.SpellTexture(iconSpec), S.HINT.URGENT[key])
    return n, n.iconBox, n.icon, n.text, w
end

local function AuraDivider(notice)
    local divider = ns.UI.Fill(notice, "ARTWORK", ns.UI.COLOR.dim, 0.30)
    divider:SetSize(1, 14)
    divider:SetPoint("LEFT", notice, "LEFT", 0, 0)
    divider:Hide()
    return divider
end

local function PillWidth(def)
    local base = def.w or C.PILL_W
    if host.measure then
        local w = host.measure:SetNotice(def.word, nil, def.mode == "viper" and "now" or "miss", S.SpellTexture(def.icon))
        local okW, sw = pcall(host.measure.text.GetStringWidth, host.measure.text)
        if okW and Plain(sw) and type(sw) == "number" and sw > 0 and type(w) == "number" and w > 0 then
            return w
        end
    end
    return base
end

local function RefreshClip(wrap)
    if wrap and type(wrap.SetClipsChildren) == "function" then
        pcall(wrap.SetClipsChildren, wrap, false)
        pcall(wrap.SetClipsChildren, wrap, true)
    end
end

local function PlaceNativeHost()
    if not host.frame or S.Locked() then return end
    S.PlaceWarnStack()
    local stackRoot = S.WarnStackRoot()
    host.frame:ClearAllPoints()
    if stackRoot then
        host.frame:SetScale(1)
        host.frame:SetPoint("TOPLEFT", stackRoot, "TOPLEFT", 0, 0)
    else
        local hintA = S.HintAnchor()
        local hintF = hintA and S.AnchorFrame(hintA)
        local scale = (hintA and S.AnchorScale(hintA)) or ns.WarningScale()
        host.frame:SetScale(scale)
        if hintF then
            host.frame:SetPoint("TOPLEFT", hintF, "TOPLEFT", 0, 0)
        else
            host.frame:SetPoint("CENTER", UIParent, "CENTER", 343, -67)
        end
    end
    S.RelinkWarnStack()
    for _, p in pairs(host.pills) do
        if p and p.def and p.def.mode == "missing" then RefreshClip(p.wrap) end
    end
end
S.OnHintAnchorMove(PlaceNativeHost)

local function ViperThreshold()
    local v = tonumber(Db().cgViperAt) or C.VIPER_AT
    if v < 0.50 then v = 0.50 elseif v > 0.95 then v = 0.95 end
    return v
end

local function ViperCurve(at)
    local util = _G.C_CurveUtil
    local step = _G.Enum and _G.Enum.LuaCurveType and _G.Enum.LuaCurveType.Step
    if not (util and type(util.CreateCurve) == "function" and step) then return nil, "no C_CurveUtil" end
    if host.viperCurve and host.viperCurveAt == at and host.viperCurveUtil == util then return host.viperCurve end
    local ok, cv = pcall(function()
        local c = util.CreateCurve()
        c:SetType(step)
        c:AddPoint(0, 0)
        c:AddPoint(math.max(0, at - 0.001), 0)
        c:AddPoint(at, 1)
        c:AddPoint(1, 1)
        return c
    end)
    if not ok or not cv then return nil, "curve refused" end
    host.viperCurve, host.viperCurveAt, host.viperCurveUtil = cv, at, util
    return cv
end

local function BuildNativePill(parent, def, idx)
    if host.pills[def.key] or st.failed[def.key] then return end
    if S.Locked() then st.pending[def.key] = true; return end
    st.pending[def.key] = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then st.failed[def.key] = whyA; return end
    local util = _G.AnchorUtil
    local axis = util and util.FlowLayoutAxis and util.FlowLayoutAxis.Horizontal
    local flow = util and util.FlowDirection
    if not (axis and flow and flow.Right and flow.Down) then
        st.failed[def.key] = "no flow layout"
        return
    end
    local ids = {}
    for _, id in ipairs(S.RANKS[def.ranks] or {}) do ids[id] = true end
    local pillW = PillWidth(def)
    local step = S.WARN_STEP or (C.PILL_H + C.PILL_GAP)
    local elemH = step + 1

    local ok, err = pcall(function()
        local textObj

        if def.mode == "missing" then
            local wrap = CreateFrame("Frame", nil, parent, "DisableUntrustedLayoutScriptsTemplate")
            wrap:SetSize(pillW, C.PILL_H)
            wrap:SetClipsChildren(true)
            wrap:EnableMouse(false)
            wrap:Show()
            wrap:SetAlpha(0)
            local slideW = math.max(pillW + 24, 240)
            local c = CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
            if c:SetUnit("player") == false then error("unit refused") end
            c:SetFlowLayoutAxis(axis)
            c:SetFlowLayoutAnchorPoint("TOPLEFT")
            c:SetFlowLayoutGrowthDirection(flow.Right, flow.Down)
            c:SetSize(1, 1)
            local added = c:AddAuraGroup("CG_" .. def.key, def.filter, {
                maxFrameCount = 1,
                candidateFilters = { includeSpellIDs = ids },
                layout = { elementWidth = slideW, elementHeight = elemH, elementSpacing = -1 },
                initializeFrame = function(b)
                    b:SetSize(slideW, elemH)
                    b:SetAlpha(0)
                    b:EnableMouse(false)
                end,
            })
            if added == false then error("group refused") end
            c:Show()
            local pill = CreateFrame("Frame", nil, wrap, "DisableUntrustedLayoutScriptsTemplate")
            pill:SetSize(pillW, C.PILL_H)
            local n, _, _, t = BuildPillVisual(pill, def.word, def.icon, "miss", def.key)
            textObj = t
            pill:Show()
            local rec = { wrap = wrap, box = c, pill = pill, notice = n, text = textObj, def = def, width = pillW }
            if def.key == "paladinAura" then rec.divider = AuraDivider(n) end
            host.pills[def.key] = rec
            S.RegisterWarnNode("cg_" .. def.key, {
                order = def.order or (30 + idx),
                mode = "missing",
                container = c,
                clip = wrap,
                pill = pill,
                side = rec.divider and rec,
                active = true,
                deferRelink = true,
            })
        else
            -- Presence container (Hunter VIPER ON with mana-curve gate, or Paladin RIGHTEOUS FURY ON directly).
            local isViper = def.mode == "viper"
            local tone = isViper and "now" or "miss"
            local wrap = CreateFrame("Frame", nil, parent, "DisableUntrustedLayoutScriptsTemplate")
            wrap:SetSize(1, 1)
            wrap:EnableMouse(false)
            wrap:Show()
            wrap:SetAlpha(0)
            local gate = CreateFrame("Frame", nil, wrap, "DisableUntrustedLayoutScriptsTemplate")
            gate:SetAllPoints(wrap)
            gate:Show()
            gate:SetAlpha(isViper and 0 or 1)
            local box = CreateFrame("AuraContainer", nil, gate, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
            if box:SetUnit("player") == false then error("unit refused") end
            box:SetFlowLayoutAxis(axis)
            box:SetFlowLayoutAnchorPoint("TOPLEFT")
            box:SetFlowLayoutGrowthDirection(flow.Right, flow.Down)
            box:SetSize(1, 1)
            local rec = { wrap = wrap, gate = gate, box = box, text = nil, def = def, width = pillW }
            local added = box:AddAuraGroup("CG_" .. def.key, def.filter, {
                maxFrameCount = 1,
                candidateFilters = { includeSpellIDs = ids },
                layout = { elementWidth = pillW, elementHeight = elemH, elementSpacing = 0 },
                initializeFrame = function(b)
                    b:SetSize(pillW, elemH)
                    b:EnableMouse(false)
                    local n, _, _, t = BuildPillVisual(b, def.word, def.icon, tone, def.key)
                    n:ClearAllPoints()
                    n:SetSize(pillW, C.PILL_H)
                    n:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
                    rec.notice, rec.text = n, t
                    S.BindAuraMotion(b, n, rec, "popped")
                end,
            })
            if added == false then error("group refused") end
            box:Show()
            host.pills[def.key] = rec
            S.RegisterWarnNode("cg_" .. def.key, {
                order = def.order or (30 + idx),
                mode = "present",
                container = box,
                wrap = wrap,
                active = true,
                deferRelink = true,
            })
        end
    end)
    if not ok then
        st.failed[def.key] = tostring(err):sub(1, 28)
        return
    end
    st.built[def.key] = true
end

local function NativeHostNeeded(defs)
    if not defs or Db().combatWarnings == false then return false end
    if GuardOn() then return true end
    for i = 1, #defs do
        if defs[i].independent and defs[i].want() then return true end
    end
    return false
end

local function EnsureNativeHost()
    local class = Class()
    local defs = NATIVE_DEFS[class or ""]
    if not NativeHostNeeded(defs) then return end
    local guardOn = GuardOn()
    if S.Locked() then
        for _, def in ipairs(defs) do
            if (guardOn or def.independent) and not host.pills[def.key] and not st.failed[def.key] then
                st.pending[def.key] = true
            end
        end
        return
    end
    if not host.frame then
        local stackRoot = S.WarnStackRoot() or UIParent
        local f = CreateFrame("Frame", "HIVECombatcombatGuard", stackRoot)
        f:SetFrameStrata("MEDIUM")
        f:SetSize(1, 1)
        local measure = ns.UI.Notice(f, { pop = false })
        measure:Hide()
        host.measure = measure
        local sw = PillWidth(defs[1])
        local sample = CreateFrame("Frame", nil, f)
        sample:SetSize(sw, C.PILL_H)
        sample:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, C.PILL_GAP)
        local sn, _, sIcon, sText = BuildPillVisual(sample, defs[1].word, defs[1].icon,
            defs[1].mode == "viper" and "now" or "miss", defs[1].key)
        sample.notice, sample.icon, sample.text = sn, sIcon, sText
        sample.divider = AuraDivider(sn)
        sample:Hide()
        host.frame, host.samplePill = f, sample
        PlaceNativeHost()
        S.Visible(f, false)
    end
    for i, def in ipairs(defs) do
        if guardOn or def.independent then
            BuildNativePill(host.frame, def, i)
        end
    end
    PlaceNativeHost()
end

local function UpdateViperCurve(p, armed)
    if not (p and p.gate) then return end
    if not armed then
        p.gate:SetAlpha(0)
        st.viperWhy = S.inCombat and "off" or "ooc"
        return
    end
    local get = _G.UnitPowerPercent
    local cv, why = ViperCurve(ViperThreshold())
    if type(get) ~= "function" then why = "no UnitPowerPercent" end
    if why then
        p.gate:SetAlpha(0)
        st.viperWhy = why
        return
    end
    local pMana = (_G.Enum and _G.Enum.PowerType and _G.Enum.PowerType.Mana) or 0
    local ok, val = pcall(get, "player", pMana, false, cv)
    if not ok or (Plain(val) and type(val) ~= "number") then
        p.gate:SetAlpha(0)
        st.viperWhy = "power refused"
        return
    end
    local okSet = pcall(p.gate.SetAlpha, p.gate, val)
    if not okSet then
        p.gate:SetAlpha(0)
        st.viperWhy = "alpha refused"
        return
    end
    st.viperWhy = "armed"
end

local activeKeysScratch = {}
local function UpdateNative()
    local class = Class()
    local defs = NATIVE_DEFS[class or ""]
    if not defs then
        host.anyArmed = false
        if not S.Locked() then
            for key, p in pairs(host.pills) do p._warnNodeActive = false; S.SetWarnNodeActive("cg_" .. key, false, true) end
            S.RelinkWarnStack()
        end
        if host.frame then S.Visible(host.frame, false) end
        return
    end
    if st.unlocked then
        host.anyArmed = false
        if not S.Locked() then
            for key, p in pairs(host.pills) do p._warnNodeActive = false; S.SetWarnNodeActive("cg_" .. key, false, true) end
            S.RelinkWarnStack()
        end
        if GuardOn() then
            EnsureNativeHost()
            -- The first this character gets, unless it stands there already (Specs.lua, CG.Example).
            local def
            for _, one in ipairs(defs) do if not def and one.want() then def = one end end
            if def and def.word == S.HintExample() then def = nil end
            if host.frame and host.samplePill and not def then
                for _, p in pairs(host.pills) do p.wrap:SetAlpha(0); p.armed = false end
                host.samplePill:Hide()
            elseif host.frame and host.samplePill then
                for _, p in pairs(host.pills) do p.wrap:SetAlpha(0); p.armed = false end
                local sw = PillWidth(def)
                host.samplePill:SetSize(sw, C.PILL_H)
                host.samplePill.notice:SetNotice(def.word, nil, def.mode == "viper" and "now" or "miss",
                    S.SpellTexture(def.icon), S.HINT.URGENT[def.key])
                -- Keep the sample inside the mover. Beside the blessing if it fits, otherwise below.
                local rows, extra = S.HintSampleRows()
                local x, y
                if def.key == "paladinAura" then x, y = S.BlessingDock(sw) end
                host.samplePill.divider:SetShown(x ~= nil)
                host.samplePill:ClearAllPoints()
                host.samplePill:SetPoint("TOPLEFT", host.frame, "TOPLEFT", x or 0, y or -(rows * S.WARN_STEP + extra))
                if x then S.HintSampleWidth(x + sw) end
                host.samplePill:Show()
                PlaceNativeHost()
                S.Visible(host.frame, true)
            end
        elseif host.frame then
            for _, p in pairs(host.pills) do p.wrap:SetAlpha(0); p.armed = false end
            if host.samplePill then host.samplePill:Hide() end
            S.Visible(host.frame, false)
        end
        return
    end
    if host.samplePill then host.samplePill:Hide() end
    if not host.frame then return end
    local warnOn = Db().combatWarnings ~= false
    local guardOn = GuardOn()
    local alive = not S.PlayerDead()
    local anyArmed = false
    local newlyArmed = false
    for k in pairs(activeKeysScratch) do activeKeysScratch[k] = nil end
    for _, def in ipairs(defs) do
        local p = host.pills[def.key]
        if p then
            local allowed = def.independent and warnOn or guardOn
            local wantNow = allowed and def.want() == true
            -- Other alerts attach to the end of this chain. A global mute
            -- hides the wrappers but must not unlink a prepared row before a pull.
            activeKeysScratch[def.key] = wantNow or (not warnOn and p._warnNodeActive)
            local oocOk = def.ooc == true or (type(def.ooc) == "function" and def.ooc() == true)
            local armed = wantNow and alive and (S.inCombat or oocOk)
            local becameArmed = armed and not p.armed
            S.Visible(p.wrap, armed)
            if becameArmed and def.mode == "missing" and p.notice then
                ns.UI.Arrive(p.notice, nil, S.HINT.URGENT[def.key])
            end
            p.armed = armed and true or false
            if def.mode == "viper" then UpdateViperCurve(p, armed) end
            if armed then anyArmed = true end
            if becameArmed and def.mode == "missing" then newlyArmed = true end
        end
    end
    local relinked = false
    if not S.Locked() then
        local changed = false
        for key, p in pairs(host.pills) do
            local wantActive = activeKeysScratch[key] == true
            if p._warnNodeActive ~= wantActive then
                p._warnNodeActive = wantActive
                S.SetWarnNodeActive("cg_" .. key, wantActive, true)
                changed = true
            end
        end
        if changed then
            S.RelinkWarnStack()
            relinked = true
        end
    end
    local hostWasArmed = host.anyArmed == true
    host.anyArmed = anyArmed
    S.Visible(host.frame, anyArmed)
    -- Refresh SetClipsChildren on our own missing-mode wrapper once visible (also on direct combat pulls
    -- from open world); keep Blizzard AuraContainer UpdateAllAuras strictly OOC.
    if anyArmed and (newlyArmed or not hostWasArmed or relinked) then
        local locked = S.Locked()
        for _, def in ipairs(defs) do
            local p = host.pills[def.key]
            if p and p.armed then
                if def.mode == "missing" then RefreshClip(p.wrap) end
                if not locked and p.box and type(p.box.UpdateAllAuras) == "function" then
                    pcall(p.box.UpdateAllAuras, p.box)
                end
            end
        end
    end
end
CG.UpdateNative = UpdateNative
function CG.ProtRFNative()
    return host.frame ~= nil and host.pills.protNoRF ~= nil and st.built.protNoRF == true
end

-- ---------------------------------------------------------------------------------------------
-- Plain-API Guards (Weapon Poisons / Oils / Stones & Instance Pet Taunt).
-- ---------------------------------------------------------------------------------------------
local hintSig = {}
local function SetHint(key, word, sub, gold, icon)
    local isTbl = type(icon) == "table"
    local iItem = isTbl and icon.item or nil
    local iTex = isTbl and icon.tex or (not isTbl and icon or nil)
    local prev = hintSig[key]
    if prev and S.Hinting(key)
        and prev.word == word and prev.sub == sub and prev.gold == gold
        and prev.iItem == iItem and prev.iTex == iTex and prev.isTbl == isTbl then
        return
    end
    if not prev then prev = {}; hintSig[key] = prev end
    prev.word, prev.sub, prev.gold, prev.iItem, prev.iTex, prev.isTbl = word, sub, gold, iItem, iTex, isTbl
    S.Hint(key, word, sub, gold, nil, nil, icon)
end
local function ClearHint(key)
    local prev = hintSig[key]
    if prev then prev.word = nil end
    if S.Hinting(key) then S.Unhint(key) end
end

local function UpdateWeapons(fromTick)
    local class = Class()
    if not GuardOn() or class ~= "ROGUE" then
        ClearHint("cgWeapon")
        st.weaponWhy = class == "ROGUE" and "off" or "consumablesBar"
        return
    end
    if Db().cgRoguePoison == false then
        ClearHint("cgWeapon")
        st.weaponWhy = "optOff"
        return
    end
    local inInst = IsGroupInstance()
    if not inInst then
        ClearHint("cgWeapon")
        st.weaponWhy = "outside"
        return
    end
    if S.PlayerDead() then
        ClearHint("cgWeapon")
        st.weaponWhy = "dead"
        return
    end
    local et = _G.Enum and _G.Enum.ItemEnchantType
    -- Rogues check poisons strictly via Imbue (so a sharpening stone never masks a missing poison).
    local wantType = et and et.Imbue or nil
    local info = ReadWeaponEnchants(wantType)
    if not info then
        ClearHint("cgWeapon")
        st.mh, st.oh, st.weaponWhy = nil, nil, "unread"
        return
    end
    st.mh, st.oh = info.mh, info.oh
    if info.mh or info.oh then st.hadTemp = true end

    if SlotIsWeapon(16, fromTick) == false then
        ClearHint("cgWeapon")
        st.weaponWhy = "noWeapon"
        return
    end
    if not st.hadTemp and BeforePoisons() then
        ClearHint("cgWeapon")
        st.weaponWhy = "lowLevel"
        return
    end
    RefreshCarried(class)
    local ohWeapon = SlotIsWeapon(17, fromTick) == true
    local mhMiss = not info.mh
    local ohMiss = ohWeapon and not info.oh
    if S.inCombat then
        if mhMiss or ohMiss then
            if not st.bagItem then
                ClearHint("cgWeapon")
                st.weaponWhy = st.bagReadable == false and "bagUnread" or "noSupply"
                st.tickStep = (not st.bagDirty) and 2.0 or C.TICK
                return
            end
            st.tickStep = C.TICK
            if mhMiss and ohMiss then
                SetHint("cgWeapon", "NO POISONS", nil, false, C.ICON_POISON)
                st.weaponWhy = "miss:both"; Say("wpn", st.weaponWhy)
            elseif mhMiss then
                SetHint("cgWeapon", "NO MH POISON", nil, false, C.ICON_POISON)
                st.weaponWhy = "miss:mh"; Say("wpn", st.weaponWhy)
            else
                SetHint("cgWeapon", "NO OH POISON", nil, false, C.ICON_POISON)
                st.weaponWhy = "miss:oh"; Say("wpn", st.weaponWhy)
            end
        else
            ClearHint("cgWeapon")
            st.weaponWhy = "ok"
            local mhSafe = (info.mhMs == 0 or info.mhMs > 10000) and (info.mhCh == 0 or info.mhCh > 3)
            local ohSafe = (not ohWeapon) or ((info.ohMs == 0 or info.ohMs > 10000) and (info.ohCh == 0 or info.ohCh > 3))
            st.tickStep = (mhSafe and ohSafe) and 2.0 or C.TICK
        end
    else
        local mhLow = info.mh and ((info.mhMs > 0 and info.mhMs < C.LOW_MS) or (info.mhCh > 0 and info.mhCh <= C.LOW_CHARGES))
        local ohLow = ohWeapon and info.oh and ((info.ohMs > 0 and info.ohMs < C.LOW_MS) or (info.ohCh > 0 and info.ohCh <= C.LOW_CHARGES))
        if mhMiss or ohMiss or mhLow or ohLow then
            if not st.bagItem then
                ClearHint("cgWeapon")
                st.weaponWhy = st.bagReadable == false and "bagUnread" or "noSupply"
                return
            end
            if mhMiss or ohMiss then
                local word = (mhMiss and ohMiss) and "NO POISONS" or (mhMiss and "NO MH POISON" or "NO OH POISON")
                SetHint("cgWeapon", word, nil, "miss", C.ICON_POISON)
                st.weaponWhy = "oocMiss"; Say("wpn", st.weaponWhy)
            else
                local ch = (mhLow and info.mhCh > 0 and info.mhCh <= C.LOW_CHARGES and info.mhCh)
                    or (ohLow and info.ohCh > 0 and info.ohCh <= C.LOW_CHARGES and info.ohCh)
                local sub = ch and (ch .. " ch") or "<3m"
                SetHint("cgWeapon", "POISON LOW", sub, "amber", C.ICON_POISON)
                st.weaponWhy = "low:" .. sub; Say("wpn", st.weaponWhy)
            end
        else
            ClearHint("cgWeapon")
            st.weaponWhy = "ok"
        end
    end
end

local function UpdatePetTaunt()
    local class = Class()
    if not GuardOn() or Db().cgPetTaunt == false or (class ~= "HUNTER" and class ~= "WARLOCK") then
        ClearHint("cgPetTaunt")
        st.petTaunt, st.petWhy = false, (class ~= "HUNTER" and class ~= "WARLOCK") and "class" or "optOff"
        return
    end
    local inInst = IsGroupInstance()
    if not inInst or S.PlayerDead() then
        ClearHint("cgPetTaunt")
        st.petTaunt, st.petWhy = false, inInst and "dead" or "outside"
        return
    end
    local on, why = ReadPetTaunt(class)
    if on == nil and S.inCombat then
        -- Fail closed in combat if autocast API is unread; keep last OOC reading.
        on = st.petTaunt == true
        why = "combatCached"
    end
    st.petTaunt, st.petWhy = on == true, why or "ok"
    if st.petTaunt then
        SetHint("cgPetTaunt", "PET TAUNT ON", nil, false, class == "HUNTER" and C.ICON_GROWL or C.ICON_TORMENT)
        Say("petTaunt", "on")
    else
        ClearHint("cgPetTaunt")
    end
end

local TRINKET_INSTANCE_EXEMPT = {
    [12846] = { [289] = true, [329] = true }, -- Argent Dawn Commission: intentional in Scholomance & Stratholme
    [13544] = { [289] = true },               -- Spectral Essence: intentional in Scholomance
}

local function CurrentInstanceMapID()
    local fn = _G.GetInstanceInfo
    if type(fn) ~= "function" then return nil end
    local ok, _, _, _, _, _, _, _, mapID = pcall(fn)
    if ok and Num(mapID) and mapID > 0 then return mapID end
    return nil
end

local TRINKET_SLOTS = { 13, 14 }
local function UpdateTrinketWarn()
    local td = ns.TrinketsData
    if not td or Db().combatWarnings == false or Db().cgTrinketWarn == false then
        ClearHint("cgTrinket")
        st.trinketWhy = "off"
        return
    end
    local inInst = IsGroupInstance()
    if not inInst or S.PlayerDead() then
        ClearHint("cgTrinket")
        st.trinketWhy = inInst and "dead" or "outside"
        return
    end
    -- Trinkets cannot be changed in a fight: said before it and again after it.
    if S.inCombat then
        ClearHint("cgTrinket")
        st.trinketWhy = "combat"
        return
    end
    -- Stay quiet while riding between pulls (e.g. ZG / AQ40); warn as soon as dismounted.
    if type(_G.IsMounted) == "function" then
        local okM, mounted = pcall(_G.IsMounted)
        if okM and Plain(mounted) and mounted == true then
            ClearHint("cgTrinket")
            st.trinketWhy = "mounted"
            return
        end
    end
    local getID = _G.GetInventoryItemID
    if type(getID) ~= "function" then
        ClearHint("cgTrinket")
        st.trinketWhy = "noApi"
        return
    end
    local mapID = CurrentInstanceMapID()
    local hitID, hitKind, exemptID
    for _, slot in ipairs(TRINKET_SLOTS) do
        local ok, id = pcall(getID, "player", slot)
        if ok and Num(id) and id > 0 then
            local k = td.WarnKind(id)
            if k then
                local ex = TRINKET_INSTANCE_EXEMPT[id]
                if mapID and ex and ex[mapID] then
                    exemptID = id
                else
                    hitID, hitKind = id, k
                    if k == "mount" then break end
                end
            end
        end
    end
    if hitID then
        local word = hitKind == "mount" and "MOUNT TRINKET" or "UTILITY TRINKET"
        SetHint("cgTrinket", word, nil, true, { item = hitID })
        st.trinketWhy = hitKind .. ":" .. hitID
        Say("trinket", st.trinketWhy)
    else
        ClearHint("cgTrinket")
        st.trinketWhy = exemptID and ("exempt:" .. exemptID) or "ok"
    end
end

local function UpdateAll()
    EnsureNativeHost()
    UpdateNative()
    UpdateWeapons()
    UpdatePetTaunt()
    UpdateTrinketWarn()
    if ns.Consumables and ns.Consumables.PlaceWarnHost and not S.Locked() then
        ns.Consumables.PlaceWarnHost()
    end
end
CG.Update = UpdateAll

function CG.SetUnlocked(on)
    st.unlocked = on == true
    UpdateNative()
    if host.frame and host.frame.SetFrameStrata then
        pcall(host.frame.SetFrameStrata, host.frame, st.unlocked and (ns.unlocked and "DIALOG" or "TOOLTIP") or "MEDIUM")
    end
end
-- Specs.lua's unified hintAnchor.OnUnlock drives CG.SetUnlocked exclusively; never attach it to the
-- disabled legacy guardAnchor (enabled == false) or pairs(S.anchors) immediately turns unlock off again.

function CG.RefreshFonts()
    if S.Locked() or AurasSecret() then return end
    local function RefreshWord(notice)
        if not notice then return end
        pcall(ns.SetFont, notice.text, notice.layout.WORD, "")
        if notice.layout.GAP then pcall(ns.SetFont, notice.prefix, notice.layout.WORD, "") end
    end
    RefreshWord(host.measure)
    local class = Class()
    local defs = NATIVE_DEFS[class or ""]
    if host.samplePill and host.samplePill.text then
        RefreshWord(host.samplePill.notice)
        if defs and defs[1] then
            local sw = PillWidth(defs[1])
            host.samplePill:SetSize(sw, C.PILL_H)
        end
    end
    for key, p in pairs(host.pills) do
        RefreshWord(p.notice)
        if defs then
            for _, def in ipairs(defs) do
                if def.key == key then
                    local pw = PillWidth(def)
                    p.width = pw
                    if p.notice then p.notice:SetSize(pw, C.PILL_H) end
                    if def.mode == "missing" then
                        if p.pill then p.pill:SetSize(pw, C.PILL_H) end
                        if p.wrap then p.wrap:SetSize(pw, C.PILL_H) end
                        if p.box and type(p.box.SetAuraGroupLayout) == "function" then
                            local slideW = math.max(pw + 24, 240)
                            pcall(p.box.SetAuraGroupLayout, p.box, "CG_" .. def.key, {
                                elementWidth = slideW, elementHeight = (S.WARN_STEP or (C.PILL_H + C.PILL_GAP)) + 1, elementSpacing = -1,
                            })
                        end
                    elseif p.box and type(p.box.SetAuraGroupLayout) == "function" then
                        pcall(p.box.SetAuraGroupLayout, p.box, "CG_" .. def.key, {
                            elementWidth = pw, elementHeight = (S.WARN_STEP or (C.PILL_H + C.PILL_GAP)) + 1, elementSpacing = 0,
                        })
                    end
                    break
                end
            end
        end
    end
end

-- Light 0.5 s driver while in combat for plain-API weapon checks & Hunter Viper mana curve.
local driver = CreateFrame("Frame")
driver:Hide()
CG.driver = driver
local acc = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (tonumber(elapsed) or 0)
    local step = st.tickStep or C.TICK
    if acc < step then return end
    acc = 0
    if not S.inCombat or not GuardOn() then driver:Hide(); return end
    if Class() == "HUNTER" then
        UpdateNative()
    else
        UpdateWeapons(true)
    end
end)

local function SyncDriver()
    local cls = Class()
    local need = false
    if S.inCombat and GuardOn() then
        if cls == "ROGUE" then
            need = Db().cgRoguePoison ~= false and IsGroupInstance() == true
        elseif cls == "HUNTER" then
            need = Db().cgHunterViper ~= false and S.Knows("aspectViper") == true
        end
    end
    if need then
        acc = 0
        if cls == "HUNTER" then st.tickStep = C.TICK end
        driver:Show()
    else
        st.tickStep = C.TICK
        driver:Hide()
    end
end

function m.OnEvent(_, event, a1)
    if Db().combatWarnings == false then return end
    if event == "UNIT_POWER_FREQUENT" then
        if Class() == "HUNTER" and Plain(a1) and a1 == "player" and S.inCombat then UpdateNative() end
    elseif event == "UNIT_INVENTORY_CHANGED" then
        if Plain(a1) and a1 == "player" then
            wpnSlotCache[16], wpnSlotCache[17] = nil, nil
            st.tickStep = C.TICK
            UpdateWeapons()
        end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        wpnSlotCache[16], wpnSlotCache[17] = nil, nil
        st.tickStep = C.TICK
        st.bagDirty = true
        UpdateWeapons()
        UpdateTrinketWarn()
    elseif event == "BAG_UPDATE_DELAYED" then
        st.tickStep = C.TICK
        st.bagDirty = true
        UpdateWeapons()
    elseif event == "UNIT_PET" or event == "PET_BAR_UPDATE" then
        UpdatePetTaunt()
    elseif event == "PLAYER_MOUNT_DISPLAY_CHANGED" or event == "PLAYER_ALIVE"
        or event == "PLAYER_UNGHOST" or event == "PLAYER_DEAD" then
        EnsureNativeHost()
        UpdateNative()
        if not S.inCombat then UpdateWeapons() end
        UpdatePetTaunt()
        UpdateTrinketWarn()
        if Class() == "PALADIN" then
            if not S.inCombat and ns.ReadBuffs then pcall(ns.ReadBuffs) end
            if ns.Twist and ns.Twist.SyncBlessingOOC then pcall(ns.Twist.SyncBlessingOOC) end
        end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" or event == "LOADING_SCREEN_DISABLED" then
        wpnSlotCache[16], wpnSlotCache[17] = nil, nil
        st.tickStep = C.TICK
        st.bagDirty = true
        UpdateAll()
        if Class() == "PALADIN" then
            if not S.inCombat and ns.ReadBuffs then pcall(ns.ReadBuffs) end
            if ns.Twist and ns.Twist.SyncBlessingOOC then pcall(ns.Twist.SyncBlessingOOC) end
        end
        SyncDriver()
    end
end

function m.OnOOCSync()
    if S.inCombat or not ns.db then return end
    UpdateAll()
    -- Also reconcile already-armed missing pills after reload/login inside an instance.
    if not S.Locked() then
        local defs = NATIVE_DEFS[Class() or ""]
        if defs then
            for _, def in ipairs(defs) do
                local p = host.pills[def.key]
                if p and p.armed then
                    if def.mode == "missing" then RefreshClip(p.wrap) end
                    if p.box and type(p.box.UpdateAllAuras) == "function" then
                        pcall(p.box.UpdateAllAuras, p.box)
                    end
                end
            end
        end
    end
    SyncDriver()
end

function m.OnCombat(_, entering)
    if not entering then
        said = {}
        st.bagDirty = true
        SyncDriver()
        UpdateAll()
        if Class() == "PALADIN" and ns.Twist and ns.Twist.SyncBlessingOOC then pcall(ns.Twist.SyncBlessingOOC) end
        return
    end
    UpdateAll()
    SyncDriver()
end

function m.OnProfile()
    st.bagDirty = true
    UpdateAll()
    if Class() == "PALADIN" then
        if not S.inCombat and ns.ReadBuffs then pcall(ns.ReadBuffs) end
        if ns.Twist and ns.Twist.SyncBlessingOOC then pcall(ns.Twist.SyncBlessingOOC) end
    end
    SyncDriver()
end

function m.OnOptionCombat()
    UpdateAll()
    SyncDriver()
end

function m.State()
    if Db().combatWarnings == false then return false, "option:combatWarnings" end
    if Db().combatGuard == false then return false, "option:combatGuard" end
    return true, nil
end

function m.Check(_, add)
    local class = Class() or "?"
    local inInst, instKind = IsGroupInstance()
    local alive = not S.PlayerDead()
    local hW, hP = S.Hinting("cgWeapon"), S.Hinting("cgPetTaunt")
    local hTxt = (hW and hP) and "wpn+pet" or (hW and "wpn" or (hP and "pet" or "none"))
    local extra = ""
    if st.lastKind then extra = extra .. " kind=" .. tostring(st.lastKind) end
    if st.lastEnchantId then extra = extra .. " eid=" .. tostring(st.lastEnchantId) end
    if st.bagItem then extra = extra .. " bag=" .. tostring(st.bagItem) end
    add(("wpn=%s mh=%s oh=%s had=%s hint=%s inst=%s/%s trk=%s%s"):format(
        tostring(st.weaponWhy or "-"), TF(st.mh), TF(st.oh), TF(st.hadTemp), hTxt,
        inInst and tostring(instKind) or "no", TF(alive), tostring(st.trinketWhy or "-"), extra))
    if class == "HUNTER" or class == "WARLOCK" then
        add(("petTaunt=%s(%s)"):format(TF(st.petTaunt), tostring(st.petWhy or "-")))
    end
    local defs = NATIVE_DEFS[class]
    if defs then
        for _, def in ipairs(defs) do
            local box = st.built[def.key] and "ok" or (st.failed[def.key] and ("err:" .. st.failed[def.key]) or (st.pending[def.key] and "pend" or "none"))
            local p = host.pills[def.key]
            add(def.key .. "=" .. (def.want() and "on" or "off") .. "/" .. box
                .. ((p and p.armed) and "/armed" or "") .. ((p and p.popped == false) and "/pop=F" or ""))
        end
        if class == "HUNTER" then add("viper=" .. tostring(st.viperWhy)) end
    end
    if Db().pvpHideTargetChips == true then add("pvpDebuffs=off") end
end

-- ---------------------------------------------------------------------------------------------
-- Options page & class-aware live preview (ALL CLASSES -> Combat guard).
-- ---------------------------------------------------------------------------------------------
local function WarnOffNow() return Db().combatWarnings == false end

-- withMelee: the options page's preview, whose page holds OUT OF MELEE too: where the class has fewer than
-- two warnings of its own (a druid, a shaman: none), the melee pill stands beside them instead of an empty stage.
-- The Intro's preview of the warnings leaves it out (the tour has a row of its own for the melee range).
function CG.Sample(parent, withMelee)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(C.PILL_W * 2 + 8, C.PILL_H)
    -- The two pills as notices of their own (the preview needs no host of the game's template).
    local p1 = ns.UI.Notice(f, { pop = false })
    p1:SetSize(C.PILL_W, C.PILL_H)
    p1:SetPoint("LEFT", f, "LEFT", 0, 0)
    local p2 = ns.UI.Notice(f, { pop = false })
    p2:SetSize(C.PILL_W, C.PILL_H)
    p2:SetPoint("LEFT", p1, "RIGHT", 8, 0)

    -- No icon the game hands over: none at all, never the one the pill had before.
    local function SetPill(p, word, iconId, dim, tone, key)
        local w = p:SetNotice(word, nil, tone, S.SpellTexture(iconId), S.HINT.URGENT[key])
        if type(w) == "number" and w > 0 then p:SetWidth(w) end
        p:SetAlpha(dim and 0.4 or 1)
    end

    -- Which pills this class and its talents can really get (Intro and the page's preview); a switch that is off dims its
    -- pill instead.
    function f.Pills()
        local class = Class() or "MAGE"
        local list = {}
        for _, def in ipairs(NATIVE_DEFS[class] or {}) do
            if Eligible(def) then
                list[#list + 1] = { def.word, def.icon, def.opt, def.mode == "viper" and "now" or "miss", def.independent }
            end
        end
        if class == "ROGUE" and not BeforePoisons() then
            list[#list + 1] = { "NO MH POISON", C.ICON_POISON, "cgRoguePoison", "miss" }
            list[#list + 1] = { "POISON LOW", C.ICON_POISON, "cgRoguePoison", "amber" }
        elseif class == "HUNTER" and ns.Hunter.CanHavePet() ~= false or class == "WARLOCK" then
            list[#list + 1] = { "PET TAUNT ON", class == "HUNTER" and C.ICON_GROWL or C.ICON_TORMENT, "cgPetTaunt", "miss" }
        end
        local melee = withMelee and ns.MeleeRange
        if melee and #list < 2 and melee.Supported and melee.Supported() then
            -- Its own mode (auto / on / off): dimmed by that alone, never by the two switches of this page.
            list[#list + 1] = { ns.L.OUT_OF_MELEE or "OUT OF MELEE", 6603, nil, "amber", nil,
                function() return Db().meleeRange == "off" end }
        end
        return list
    end
    function f.Refresh()
        local off = not GuardOn()
        local list = f.Pills()
        local width = 0
        for i, p in ipairs({ p1, p2 }) do
            local pill = list[i]
            p:SetShown(pill ~= nil)
            if pill then
                -- NO RIGHTEOUS FURY answers to the warnings' master switch alone, as in a fight.
                local dim
                if pill[6] then dim = pill[6]() == true
                else dim = (pill[5] and WarnOffNow() or (not pill[5] and off)) or Db()[pill[3]] == false end
                SetPill(p, pill[1], pill[2], dim, pill[4], pill[3])
                local okW, w = pcall(p.GetWidth, p)
                width = width + (i > 1 and 8 or 0) + ((okW and type(w) == "number" and w > 0) and w or C.PILL_W)
            end
        end
        f.count = math.min(#list, 2)
        if width > 0 then f:SetWidth(width) end
    end
    function f.Scale() return ns.WarningScale() end
    function f.Extent() return 0, 2, 0, 2 end
    f.Refresh()
    f.p1, f.p2 = p1, p2
    return f
end

local function WarnOff() return Db().combatWarnings == false end
local function Off() return not GuardOn() end
local function IsPetClass() local c = Class(); return c == "HUNTER" or c == "WARLOCK" end
local function IsRogue() return Class() == "ROGUE" end
-- Whether this page holds a check of its own for the player's class (a druid and a shaman have none): the checks'
-- switch and its hint (armor, stance, poisons, Viper, pet taunt) show only then (the master of all
-- warnings above it stays for everyone).
function CG.HasChecks()
    local class = Class()
    local defs = class and NATIVE_DEFS[class]
    return IsRogue() or IsPetClass() or (type(defs) == "table" and #defs > 0)
end

S.Page({
    key = "combatGuard",
    group = "all",
    name = L.CG_PAGE,
    sub = L.CG_PAGE_SUB,
    module = m,
    order = 12,
    icon = 1161,
    sample = function(parent) return CG.Sample(parent, true) end,
    build = function(page, kit)
        local L2 = kit.L
        local cls = kit.ClassIs
        -- Before its spell is learned a check rests, and its row says what for.
        local function Spell(key) return { learned = function() return S.Knows(key) ~= false end, name = function() return S.Name(key) or key end } end
        kit.ToggleRow(page, "warningsOnly", L2.V1_WARN_ONLY, L2.V1_WARN_ONLY_TIP, L2.V1_WARN_ONLY_HINT)
        -- The page's own switch stands in its head. This one only for who has turned these checks off before 1.4.0.
        kit.ToggleRow(page, "combatGuard", L2.CG_ENABLE, L2.CG_ENABLE_TIP, nil, function()
            return CG.HasChecks() and Db().combatGuard == false
        end).dimBy = WarnOff

        kit.Section(page, L2.CG_SEC_SELF, function() return IsRogue() or IsPetClass() or AnyNativeClass() end)
        kit.Needs(kit.ToggleRow(page, "cgRoguePoison", L2.CG_ROGUE_POISON, L2.CG_ROGUE_POISON_TIP, nil, cls("ROGUE")),
            { learned = function() return not BeforePoisons() end, name = function() return L2.CG_LEVEL_POISON end }).dimBy = Off
        kit.Needs(kit.ToggleRow(page, "cgShadowform", L2.CG_SHADOWFORM, L2.CG_SHADOWFORM_TIP, nil, cls("PRIEST")), "shadowform").dimBy = Off
        kit.Needs(kit.ToggleRow(page, "cgInnerFire", L2.CG_INNER_FIRE, L2.CG_INNER_FIRE_TIP, nil, cls("PRIEST")), Spell("innerFire")).dimBy = Off
        kit.Needs(kit.ToggleRow(page, "cgMageArmor", L2.CG_MAGE_ARMOR, L2.CG_MAGE_ARMOR_TIP, nil, cls("MAGE")), Spell("mageArmors")).dimBy = Off
        kit.Needs(kit.ToggleRow(page, "cgWarlockArmor", L2.CG_WL_ARMOR, L2.CG_WL_ARMOR_TIP, nil, cls("WARLOCK")), Spell("demonArmor")).dimBy = Off
        kit.Needs(kit.ToggleRow(page, "cgBattleShout", L2.CG_BATTLE_SHOUT, L2.CG_BATTLE_SHOUT_TIP, nil, cls("WARRIOR")), Spell("battleShout")).dimBy = Off
        kit.ToggleRow(page, "combatHint", L2.COMBAT_HINT, L2.COMBAT_HINT_TIP, L2.COMBAT_HINT_HINT, cls("PALADIN")).dimBy = WarnOff
        kit.Needs(kit.ToggleRow(page, "cgPaladinAura", L2.CG_PALADIN_AURA, L2.CG_PALADIN_AURA_TIP, nil, cls("PALADIN")), Spell("paladinAuraBase")).dimBy = Off
        kit.Needs(kit.ToggleRow(page, "cgPaladinRF", L2.CG_PALADIN_RF, L2.CG_PALADIN_RF_TIP, nil, cls("PALADIN")), Spell("righteousFury")).dimBy = Off
        kit.Needs(kit.ToggleRow(page, "cgHunterViper", L2.CG_HUNTER_VIPER, L2.CG_HUNTER_VIPER_TIP, nil, cls("HUNTER")), Spell("aspectViper")).dimBy = Off
        kit.SliderRow(page, "cgViperAt", L2.CG_VIPER_AT, L2.CG_VIPER_AT_TIP, 0.50, 0.95, 0.05, kit.Percent, true, nil, cls("HUNTER")).dimBy = function()
            return Off() or Db().cgHunterViper == false
        end
        kit.ToggleRow(page, "cgPetTaunt", L2.CG_PET_TAUNT, L2.CG_PET_TAUNT_TIP, nil, IsPetClass).dimBy = Off

        -- What is no buff. OUT OF MELEE (Hammer.lua, ns.MeleeRange) and failed interrupts/taunts live here.
        kit.Section(page, L2.CG_SEC_MORE)
        kit.ToggleRow(page, "cgTrinketWarn", L2.CG_TRINKET_WARN, L2.CG_TRINKET_WARN_TIP).dimBy = WarnOff
        local melee = ns.MeleeRange and ns.MeleeRange.Supported
        if melee then
            kit.SegmentRow(page, "meleeRange", L2.MELEE_RANGE, L2.MELEE_RANGE_TIP, 180,
                { { "auto", L2.RANGE_AUTO }, { "on", L2.RANGE_ON }, { "off", L2.RANGE_OFF } }, false, L2.MELEE_RANGE_HINT, melee).dimBy = WarnOff
        end
        local function MissOff() return not ns.MissCardsOn() end
        local function HasMiss()
            return (ns.Interrupts and ns.Interrupts.Supported() == true)
                or (Class() == "PALADIN" and (S.Has("holyShield") == true or Db().protTauntCard == false))
                or Class() == "WARRIOR" or Class() == "DRUID"
        end
        kit.ToggleRow(page, "missCards", L2.MOD_MISS_SUB or L2.MOD_MISS, L2.MOD_MISS_DESC, nil, function()
            return HasMiss() and Db().missCards == false
        end).dimBy = WarnOff
        if ns.Interrupts then
            kit.Needs(kit.ToggleRow(page, "interruptCard", L2.INT_CARD, L2.INT_CARD_TIP, L2.INT_CARD_HINT, ns.Interrupts.Supported),
                { learned = function() return ns.Interrupts.Learned() ~= false end, name = function() return S.Name(ns.Interrupts.First()) or "" end }).dimBy = MissOff
        end
        kit.Needs(kit.ToggleRow(page, "protTauntCard", L2.PROT_CARD, L2.PROT_CARD_TIP, nil, function()
            return Class() == "PALADIN" and (S.Has("holyShield") == true or Db().protTauntCard == false)
        end), "holyShield").dimBy = MissOff
        -- A tank's card: without the talents for it none ever comes.
        kit.ToggleRow(page, "warriorTauntCard", L2.TANK_TAUNT_CARD, L2.TANK_TAUNT_CARD_TIP, nil, function()
            return Class() == "WARRIOR" and (ns.Tanks.WarriorProfile() or Db().warriorTauntCard == false)
        end).dimBy = MissOff
        kit.Needs(kit.ToggleRow(page, "bearGrowlCard", L2.TANK_GROWL_CARD, L2.TANK_GROWL_CARD_TIP, nil, cls("DRUID")), Spell("growl")).dimBy = MissOff

        -- Pauses in PvP, for every class (off by default).
        kit.Section(page, L2.SEC_PVP)
        kit.ToggleRow(page, "pvpHideTargetChips", L2.PVP_HIDE_TARGET_CHIPS, L2.PVP_HIDE_TARGET_CHIPS_TIP)
        if melee then
            kit.ToggleRow(page, "meleeRangePvpOff", L2.MELEE_RANGE_PVP_OFF, L2.MELEE_RANGE_PVP_OFF_TIP, nil, melee).dimBy = function()
                return Db().meleeRange == "off"
            end
        end
    end,
})

return CG
