-- Share.lua: a setup as a line of text (HC1:...; with its end marked, so that half a line is seen as such).
--
-- It carries what the menu can set for this class and where its frames and everybody's stand. The settings are the
-- account's: what belongs to other classes is neither told nor touched. The window, the reading size, the sound channel,
-- item lists and the paths of own sounds stay with the player. Only what differs from the defaults (ns.DEFAULTS, which
-- never change) goes in, so a setup means the same in every later version.
-- What comes in is somebody else's text: each value is held against the very control that sets it (Options.lua,
-- WK.Controls) before anything is touched. A setup of another class brings what all classes share. The settings of before
-- are kept, so that one click takes everything back.
local _, ns = ...
if ns.legacyPresent or not ns.Specs then return end
local L, Plain = ns.L, ns.Plain

local Share = {}
ns.Share = Share

local FORMAT, LONGEST, FAR = 1, 12000, 4000
local OWN = { wx = true, wy = true, minimap = true, largeText = true, soundChannel = true, trace = true, abilityCard = true,
    unlockGrid = true, unlockSnap = true, unlockDock = true, unlockDockGap = true, consumablesWrap = true }
local TABLES = { "tileOrder", "anchorDocks", "chipAutoDrop", "abilityCardPick", "abilityCardByClass" }
-- Rows that hide while something else is off. Every class has these settings; any other row that hides belongs to some
-- classes or talents and counts only where it shows.
local ANY_CLASS = {}
for name in ("enabled missCards combatGuard twistScale sndPull sndConsumable sndRealLoot trinketMountSlot trinketMountNoInst")
    :gmatch("%S+") do ANY_CLASS[name] = true end
local ONE_OF = { pos = { left = true, right = true, top = true },
    tileSideDock = { balanced = true, left = true, right = true, free = true } }
local LINK = { auto = true, main = true, free = true }

ns.Specs.Text({
    SHARE_MINE = { "Your Setup", "Dein Setup" },
    SHARE_MINE_HINT = {
        "Click the field and press Ctrl+C. It holds your class's settings, sizes and positions, no names or item lists.",
        "Klick ins Feld und drück Strg+C. Drin sind Einstellungen, Größen und Plätze deiner Klasse, keine Namen oder Item-Listen.",
    },
    SHARE_THEIRS = { "Use a Setup", "Setup übernehmen" },
    SHARE_THEIRS_HINT = { "Click the field and paste a code with Ctrl+V.", "Klick ins Feld und füg einen Code mit Strg+V ein." },
    SHARE_FOUND = { "%s. Changes from what you have now: %d.", "%s. Änderungen gegenüber jetzt: %d." },
    SHARE_OTHER = { "%s, not your class. Changes that fit every class: %d.", "%s, nicht deine Klasse. Änderungen, die für alle passen: %d." },
    SHARE_SAME = { "That's the setup you have now.", "Das ist genau dein jetziges Setup." },
    SHARE_NONE = { "No HIVE Combat code in there. It starts with HC1:", "Darin steckt kein Code von HIVE Combat. Er beginnt mit HC1:" },
    SHARE_BROKEN = { "This code is incomplete. Copy all of it again.", "Der Code ist unvollständig. Kopier ihn noch mal ganz." },
    SHARE_NEWER = { "This code is from a newer version. Update HIVE Combat first.",
        "Der Code kommt aus einer neueren Version. Aktualisier zuerst HIVE Combat." },
    SHARE_TAKE = { "Use It", "Übernehmen" },
    SHARE_MARK = { "Select", "Markieren" },
    SHARE_KEPT = { "Undo brings back the settings you had before.", "Rückgängig holt deine vorherigen Einstellungen zurück." },
    SHARE_RELOAD = { "Done. Your tile's new shape needs a /reload.", "Erledigt. Die neue Form deiner Kachel braucht ein /reload." },
    SHARE_BACK = { "Undo", "Rückgängig" },
    SHARE_RETURNED = { "Your old settings are back.", "Deine alten Einstellungen sind wieder da." },
    SHARE_AGAIN = { "Redo", "Wiederholen" },
})

function Share.Available()
    local E = _G.C_EncodingUtil
    return type(E) == "table" and type(E.SerializeCBOR) == "function" and type(E.CompressString) == "function"
end

-- ---------------------------------------------------------------------------------------------
-- What may be in it. Each rule: whether a value is one the menu could have set, and whether every class shares it.
-- ---------------------------------------------------------------------------------------------
local function Bool(v) return type(v) == "boolean" end
local function Within(low, high) return function(v) return type(v) == "number" and v >= low and v <= high end end
local function Among(set) return function(v) return type(v) == "string" and set[v] == true end end

-- The bar's raid debuffs: names out of its own list (RaidDebuffsData.lua), one after the other.
local function Debuffs(v)
    if type(v) ~= "string" or #v > 2000 or v:find("[^%w,]") then return false end
    for name in v:gmatch("[^,]+") do if not ns.RaidDebuffsData.BY_KEY[name] then return false end end
    return true
end

-- One of the menu's rows (Options.lua, the search item each control has).
local function Takes(item)
    if item.toggle then return Bool end
    if item.range then return Within(item.range[1], item.range[2]) end
    return function(v)
        if item.sound then
            -- The addon's, the game's and other addons'. A file of one's own is nobody else's.
            for _, sound in ipairs(type(v) == "string" and not v:find("^file:") and ns.SoundList() or {}) do
                if sound.key == v then return true end
            end
        elseif item.choices then
            for _, choice in ipairs(item.choices) do if choice[1] == v then return true end end
        else
            -- A font of another addon's may not be there: the player's own stays then.
            for _, entry in ipairs(item.font and ns.FontList() or item.entries()) do if entry.key == v then return true end end
        end
        return false
    end
end

-- Whose a frame is, by the name its place, its dock or its tiles' order goes by: a class's, several ones' (a list),
-- everybody's (""), or nil for no frame at all.
local BASE = { t = "PALADIN", ["@twist"] = "PALADIN", rem = "SHAMAN", shamanReminders = "SHAMAN", cover = "SHAMAN",
    wfCoverage = "SHAMAN", shield = "SHAMAN", shamanShield = "SHAMAN", standIn = "", meleeRange = "" }
local function Owner(name)
    local S = ns.Specs
    local a = S.anchors[name]
    if a then return a.mainClass or a.relClass or a.module and a.module.classes or "" end
    for _, order in ipairs(S.TileOrders) do if order.key == name then return order.class end end
    return name:match("^main(%u+)$") or BASE[name]
end
-- What only some classes ever see (Specs.lua, S.SEEN_BY) is left alone by the setups of the others and for them.
local function Seen(name, class)
    local by = ns.Specs.SEEN_BY[name == "r" and "meleeRange" or name]
    return not by or by:find(class, 1, true) ~= nil
end
local function Fits(name, class, owner)
    owner = owner or Owner(name)
    if type(owner) == "table" then return owner[class] == true end
    return (owner == "" or owner == class) and Seen(name, class)
end
-- "protTauntDX" (counted from the main tile), "tx", "holySpellsDockLink": the name of the frame.
local function Frame(key)
    local name = key:match("^(.*)Link$") or key:match("^(.*)[XYxy]$") or key
    local short = name:match("^(.+)D$")
    return short and ns.Specs.anchors[short] and short or name
end
-- What one step of its place is worth on the screen: places are counted in units of the frame's size (Specs.lua,
-- S.PlaceAnchor), but for the messages' and OUT OF MELEE's. of: reads a setting.
local SIZE = { [""] = false, r = false, rem = "warningScale", cover = "warningScale", shield = "warningScale" }
local function Unit(name, of)
    local a = ns.Specs.anchors[name]
    local key = a and a.scaleKey or SIZE[name]
    if key == false then return 1 end
    key = key or "twistScale"
    return of("globalScale") * of(key) * (key == "twistScale" and ns.TILE_BASE or 1)
end

-- What a setup of this class may set. The second list: rows of the menu that do not show now.
function Share.Rules()
    local rules, hidden, class = {}, {}, ns.PlayerClass()
    for key, control in pairs(ns.WinKit.Controls()) do
        local visible = control.item.visible
        if ANY_CLASS[key] or not visible or visible() == true then
            rules[key] = { ok = Takes(control.item), common = control.common and (ANY_CLASS[key] or not visible) or false }
        else
            hidden[key] = true
        end
    end
    for _, def in ipairs(ns.Modules.list) do
        if Bool(ns.DEFAULTS[def.key]) and Seen(def.key, class) then rules[def.key] = { ok = Bool, common = true } end
    end
    for one, other in pairs(ns.WinKit.TWINS) do rules[other] = rules[one] end
    for _, key in ipairs({ "rdPicked", "rdOrder", "rdSplit", "rdOwn" }) do rules[key] = { ok = Debuffs, common = true } end
    -- The pull light's own switch is a value beside its choices.
    local modes = rules.pullLight and rules.pullLight.ok
    if modes then rules.pullLight.ok = function(v) return v == "off" or modes(v) end end
    -- The brackets are a choice of the row alone, and a card's rim as well (Twist.lua, T.GlowKind).
    local kinds = rules.twistGlow and rules.twistGlow.ok
    if kinds then rules.twistGlow.ok = function(v) return v == "corners" or kinds(v) end end
    if class == "PALADIN" then
        local seals = {}
        for _, seal in ipairs(ns.Twist.SEALS) do seals[seal.key] = true end
        for _, key in ipairs({ "twistA", "twistB" }) do rules[key] = { ok = Among(seals) } end
        for _, key in ipairs({ "twistAtA", "twistAtB" }) do
            rules[key] = { ok = function(v) return v == 1 or v == 2 or v == 3 end }
        end
    end
    -- The places. One that has a control of its own keeps that one's measure.
    for _, key in ipairs((ns.PositionKeys())) do
        local name, kind = Frame(key), type(ns.DEFAULTS[key])
        local owner = Owner(name) or ""   -- the cards' own numbers and the switches among them are everybody's
        if not rules[key] and not hidden[key] and Fits(name, class, owner) then
            rules[key] = { common = owner == "", frame = kind == "number" and name or nil,
                ok = kind == "number" and Within(-FAR, FAR) or kind == "boolean" and Bool or Among(ONE_OF[key] or LINK) }
        end
    end
    for key in pairs(rules) do
        -- mainSet...: the addon's own note that a class was here once.
        if OWN[key] or ns.INTERNAL_KEYS[key] or ns.DEFAULTS[key] == nil or key:find("^mainSet") then rules[key] = nil end
    end
    return rules, hidden
end

-- Plain words, numbers and lists only, no more than a setup has. The modules read these tables against their own lists.
local function Clean(v, depth)
    local kind = type(v)
    if kind == "boolean" then return v end
    if kind == "number" then return v == v and v >= -FAR and v <= FAR and v or nil end
    if kind == "string" then return #v <= 48 and v:find("^[%w_@%.%-:]+$") and v or nil end
    if kind ~= "table" or depth > 3 then return nil end
    if next(v) == nil then return depth > 0 and {} or nil end   -- the ability card's fields, each switched off
    local out, count = {}, 0
    for key, value in pairs(v) do
        local fits = type(key) == "string" and #key <= 48 or type(key) == "number" and key >= 1 and key <= 64 and key % 1 == 0
        local clean
        if fits then clean = Clean(value, depth + 1) end
        if clean ~= nil then
            out[key], count = clean, count + 1
            if count >= 64 then break end
        end
    end
    return next(out) ~= nil and out or nil
end

-- The frames docked to another one, by the names their places go by (Frame). That one puts them where they stand: their
-- numbers follow it and are no change of their own.
local KEPT_AS = { standIn = "", meleeRange = "r", shamanReminders = "rem", wfCoverage = "cover", shamanShield = "shield" }
local function PlaceOf(key)
    local class = ns.Specs.DockClass(key)
    return class and Frame((ns.Specs.MainKeys(class))) or KEPT_AS[key] or key
end
local function Docked(docks)
    local out = {}
    for key in pairs(type(docks) == "table" and docks or {}) do out[PlaceOf(key)] = true end
    return out
end

-- A frame docked to itself, over however many others, has no place at all.
local function Loose(docks)
    local Name = ns.Specs.DockName
    for key, dock in pairs(docks or {}) do
        local at, steps = type(dock) == "table" and dock.target, 0
        while type(at) == "string" and Name(at) ~= key and steps < 64 do
            local on = docks[Name(at)]
            at, steps = type(on) == "table" and on.target, steps + 1
        end
        if type(at) == "string" or type(dock) ~= "table" or type(dock.target) ~= "string" then docks[key] = nil end
    end
    return docks and next(docks) ~= nil and docks or nil
end

local function Same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for key, value in pairs(a) do if not Same(value, b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end

-- ---------------------------------------------------------------------------------------------
-- Out and in.
-- ---------------------------------------------------------------------------------------------
-- The entries of a list that this class can use: its ability card, its tiles' order, its frames and everybody's. rest: the
-- others, which stay as they are.
local function Part(name, list, class, rest)
    local out = {}
    for key, v in pairs(type(list) == "table" and list or {}) do
        local mine
        if name:find("^abilityCard") then mine = key == class else mine = type(key) == "string" and Fits(key, class) end
        if mine ~= (rest == true) then out[key] = v end
    end
    return next(out) ~= nil and out or nil
end

-- A frame of everybody's that hangs on another class's has nothing to hang on elsewhere: its place is told, the dock is not.
local function Told(docks, class)
    local out = {}
    for key, dock in pairs(docks or {}) do
        if type(dock) == "table" and type(dock.target) == "string" and Fits(dock.target, class) then out[key] = dock end
    end
    return next(out) ~= nil and out or nil
end

-- The third: what differs from its default and is not told (a sound file, a row that hides).
local function Collect(rules, hidden)
    local db, set, lists, kept, class = ns.db, {}, {}, {}, ns.PlayerClass()
    if not rules then rules, hidden = Share.Rules() end
    for key, rule in pairs(rules) do
        local v = db[key]
        if type(v) == "number" then v = math.floor(v * 1000 + 0.5) / 1000 end
        if v ~= ns.DEFAULTS[key] then
            if rule.ok(v) then set[key] = v else kept[#kept + 1] = key end
        end
    end
    for key in pairs(hidden or {}) do if db[key] ~= ns.DEFAULTS[key] then kept[#kept + 1] = key end end
    for _, name in ipairs(TABLES) do lists[name] = Clean(Part(name, db[name], class), 0) end
    lists.anchorDocks = Told(lists.anchorDocks, class)
    return set, lists, kept
end

-- The same settings give the same words, in whatever order the client goes through them (the encoder's order is its own).
local function Stamp(rules, hidden)
    local set, lists = Collect(rules, hidden)
    local out, docked = {}, Docked(lists.anchorDocks)
    -- Keep the signature of a setup taken before the tile resize.
    ns.ResizeTilePlaces(set, "export")
    for key, v in pairs(set) do
        if type(v) == "number" then v = math.floor(v * 1000 + 0.5) / 1000; set[key] = v end
        if v == ns.DEFAULTS[key] or docked[Frame(key)] then set[key] = nil end
    end
    local function Add(name, v)
        if type(v) == "table" then for key, e in pairs(v) do Add(name .. "." .. tostring(key), e) end
        else out[#out + 1] = name .. "=" .. tostring(v) end
    end
    Add("s", set); Add("t", lists)
    table.sort(out)
    return table.concat(out, " ")
end

function Share.Code()
    local E = _G.C_EncodingUtil
    local set, lists, kept = Collect()
    ns.ResizeTilePlaces(set, "export")
    local ok, code = pcall(function()
        return E.EncodeBase64(E.CompressString(E.SerializeCBOR({ c = ns.PlayerClass(), s = set, t = lists, k = kept })))
    end)
    return ok and Plain(code) and type(code) == "string" and ("HC%d:%s;"):format(FORMAT, code) or nil
end

-- The two settings of every frame's place, by its name. Left out: what is counted from the main tile, which goes with it, and
-- the cards' shift, which has a slider of its own.
local function Places(rules)
    local out = {}
    for _, key in ipairs((ns.PositionKeys())) do
        local name, axis = Frame(key), key:match("[XYxy]$")
        local a = ns.Specs.anchors[name]
        if type(ns.DEFAULTS[key]) == "number" and axis and not (a and a.relClass) and not (rules[key] and not rules[key].frame) then
            out[name] = out[name] or {}
            out[name][axis:lower()] = key
        end
    end
    return out
end

-- The places that stay where the player sees them: of frames the setup says nothing of, those of the account's other classes too, though
-- their size may be another now, and of one whose middle would be off this screen, as from a wider one. What only sticks out at the
-- rim is drawn on the screen anyway (Specs.lua, KeepIn).
local function Stay(set, places)
    local db, stay = ns.db, {}
    local half = { x = UIParent:GetWidth() / 2, y = UIParent:GetHeight() / 2 }
    local function Was(key) return tonumber(db[key]) or 1 end
    local function Will(key) return tonumber(set[key] == nil and db[key] or set[key]) or 1 end
    -- Moved by hand: neither at its automatic place nor where a new installation has it.
    local function Moved(x, y)
        return not (db[x] == ns.DEFAULTS[x] and db[y] == ns.DEFAULTS[y] or db[x] == ns.FreshOf(x) and db[y] == ns.FreshOf(y))
    end
    for name, keys in pairs(places) do
        local was, will = Unit(name, Was), Unit(name, Will)
        local told, off, own = false, false, false
        for axis, key in pairs(keys) do
            local v = set[key]
            told, own = told or v ~= nil, own or db[key] ~= ns.DEFAULTS[key]
            off = off or v ~= nil and v ~= db[key] and math.abs(v) * will > half[axis]
        end
        if name == "t" then own = Moved("tx", "ty") end   -- the paladin's tile has rules of its own for a new installation's place too
        if off or not told and was ~= will then
            -- One that never was moved has its automatic place in every size.
            for _, key in pairs(keys) do stay[key] = own and db[key] * was / will or db[key] end
        end
    end
    -- What is counted from the main tile goes with it. It stays where it is seen where the setup would have it off the screen, and where
    -- it says nothing of one that the player has moved, or whose size is another than that of a tile the player has moved.
    local function New(key) return stay[key] or set[key] or db[key] end
    local function Later(class, x, y)   -- the tile's place with the setup's sizes: its automatic one goes by them
        local now = { globalScale = db.globalScale, twistScale = db.twistScale, [x] = db[x], [y] = db[y] }
        db.globalScale, db.twistScale, db[x], db[y] = Will("globalScale"), Will("twistScale"), New(x), New(y)
        local ok, toX, toY = pcall(ns.Specs.MainPlace, class, true)
        for key, v in pairs(now) do db[key] = v end
        if ok then return toX, toY end
        return New(x), New(y)
    end
    for name, a in pairs(ns.Specs.anchors) do
        local dx, dy = name .. "DX", name .. "DY"
        if a.relClass then
            local x, y = ns.Specs.MainKeys(a.relClass)
            local was, will, mainX, mainY = Unit(name, Was), Unit(name, Will), ns.Specs.MainPlace(a.relClass, true)
            mainX, mainY = ns.Specs.RelativeOrigin(a, mainX, mainY)
            local toX, toY = ns.Specs.RelativeOrigin(a, Later(a.relClass, x, y))
            local told, new = set[dx] ~= nil and set[dy] ~= nil, was ~= will or toX ~= mainX or toY ~= mainY
            local off = told and (new or set[dx] ~= db[dx] or set[dy] ~= db[dy])
                and (math.abs(toX + set[dx]) * will > half.x or math.abs(toY + set[dy]) * will > half.y)
            if off or not told and new and (Moved(dx, dy) or a.scaleKey and Moved(x, y)) then
                stay[dx], stay[dy] = (mainX + db[dx]) * was / will - toX, (mainY + db[dy]) * was / will - toY
            end
        end
    end
    return stay
end

-- A list's entries by what the player sets on its own: a frame's place with what it hangs on, one tile's order, one ability.
local function Entries(name, list, class)
    local out = {}
    if name == "abilityCardPick" then
        local pick = list and list[class]
        if type(pick) ~= "table" then pick = ns.AbilityCard.DefaultPick(class) end
        for _, role in ipairs({ "main", "side" }) do
            for _, key in ipairs(type(pick[role]) == "table" and pick[role] or {}) do out["ability " .. tostring(key)] = role end
        end
        return out
    end
    local frames = name == "anchorDocks" or name == "chipAutoDrop"
    for key, v in pairs(list or {}) do out[frames and PlaceOf(key) .. " place" or name .. " " .. key] = v end
    return out
end

-- What a code's content changes here and now, each value held against the rules.
local function Fit(data, rules)
    local db, class = ns.db, ns.PlayerClass()
    local setup = { data = data, class = data.c, own = data.c == class, set = {}, lists = {}, count = 0 }
    if setup.own then
        for _, name in ipairs(TABLES) do
            local list
            if type(data.t) == "table" then list = Clean(Part(name, data.t[name], class), 0) end
            if name == "anchorDocks" then list = Loose(Told(list, class)) end
            setup.lists[name] = list or false
        end
    end
    local untold = {}
    for _, key in ipairs(type(data.k) == "table" and data.k or {}) do if type(key) == "string" then untold[key] = true end end
    -- Another class's leaves alone what is docked here.
    rules = rules or Share.Rules()
    local docked = Docked(setup.own and setup.lists.anchorDocks or not setup.own and db.anchorDocks)
    for key, rule in pairs(rules) do
        if setup.own or rule.common and not docked[Frame(key)] and Seen(Frame(key), data.c) then
            local v = data.s[key]
            if v == nil and not untold[key] then v = ns.DEFAULTS[key] elseif v == nil or not rule.ok(v) then v = db[key] end
            -- A code has three digits behind the point; a frame dragged at an odd size has more.
            local mine = db[key]
            setup.set[key] = type(v) == "number" and type(mine) == "number" and math.abs(v - mine) < 0.001 and mine or v
        end
    end
    local places = Places(rules)
    if setup.own then
        -- One of everybody's that hangs on another class's frame here is told by its place alone. Where that is the one it has,
        -- it goes on hanging.
        local told = setup.lists.anchorDocks or {}
        for key, dock in pairs(Part("anchorDocks", db.anchorDocks, class) or {}) do
            local at = places[PlaceOf(key)]
            if told[key] == nil and not Told({ dock }, class) and at and setup.set[at.x] == db[at.x] and setup.set[at.y] == db[at.y] then told[key] = dock end
        end
        setup.lists.anchorDocks = next(told) ~= nil and told or false
    end
    -- Counted as the player would: a control that sets two is one change, a frame moved across and up, off its dock or onto one as well.
    local stay, of, changed = Stay(setup.set, places), {}, {}
    for _, name in ipairs(setup.own and TABLES or {}) do
        local mine, theirs = Clean(Part(name, db[name], class), 0), setup.lists[name] or nil
        if not Same(theirs, mine) then
            local a, b, any = Entries(name, mine, class), Entries(name, theirs, class), false
            for id, v in pairs(a) do if not Same(v, b[id]) then changed[id], any = true, true end end
            for id in pairs(b) do if a[id] == nil then changed[id], any = true, true end end
            if not any then changed[name] = true end   -- the order alone
        end
    end
    for one, other in pairs(ns.WinKit.TWINS) do of[other] = one end
    for key, v in pairs(setup.set) do
        local name = (type(v) == "number" or key:find("Link$")) and Frame(key) or key
        if stay[key] == nil and v ~= db[key] and not docked[name] then changed[of[key] or name ~= key and name .. " place" or key] = true end
    end
    for _ in pairs(changed) do setup.count = setup.count + 1 end
    for key, v in pairs(stay) do setup.set[key] = v end
    return setup
end

-- The lists of a class put into some settings; what other classes have in them stays.
local function PutLists(db, lists, class)
    for name, list in pairs(lists) do
        local all = Part(name, db[name], class, true) or {}
        for key, v in pairs(list or {}) do all[key] = v end
        if name == "anchorDocks" then all = Loose(all) or {} end
        db[name] = next(all) ~= nil and all or nil
    end
end

-- What only counts with something the setup switches on, such as the sound of its interrupts, comes in a second look (Share.Take)
-- and is counted here with the settings as they are then.
local function CountRest(setup)
    if setup.count == 0 then return setup end
    local db, after = ns.db, {}
    for key, v in pairs(db) do after[key] = v end
    for key, v in pairs(setup.set) do after[key] = v end
    PutLists(after, setup.lists, ns.PlayerClass())
    ns.db = after
    local ok, rest = pcall(Fit, setup.data)
    ns.db = db
    if ok then setup.count = setup.count + rest.count end
    return setup
end

-- The setup in a text, or nil and why there is none: "none", "broken", "newer". Nothing is changed yet.
function Share.Read(text)
    text = type(text) == "string" and text:gsub("[%s`]+", "") or ""
    local format, body = text:match("HC(%d+):"), text:match("HC%d+:([%w+/]+=*);")
    if not format then return nil, "none" end
    if tonumber(format) > FORMAT then return nil, "newer" end
    if not body or #body > LONGEST then return nil, "broken" end
    local E = _G.C_EncodingUtil
    local ok, data = pcall(function()
        return E.DeserializeCBOR(E.DecompressString(E.DecodeBase64(body)))
    end)
    if not (ok and type(data) == "table" and type(data.s) == "table" and type(data.c) == "string"
        and L["NAV_" .. data.c:upper()]) then return nil, "broken" end
    ns.ResizeTilePlaces(data.s, "import")
    return CountRest(Fit(data))
end

-- kept: what is changed for the first time since then is noted there as it was.
local function Put(set, lists, class, kept)
    local db, resume = ns.db, ns.db.pullResume
    for key, v in pairs(set) do
        if kept and kept.set[key] == nil then kept.set[key] = db[key] end
        ns.SetOption(key, v)
    end
    db.pullResume = resume   -- the pull light's own note of the mode it was in (Core.lua, ns.SetOption)
    PutLists(db, lists, class)
    ns.WinKit.Settle()
end

-- Where the frames of other classes stand after a setup, and whether one of them has been moved since, by the character who has it.
local function Others(kept)
    kept.put = {}
    for key in pairs(kept.set) do
        local name = Frame(key)
        if type(ns.DEFAULTS[key]) == "number" and Owner(name) and not Fits(name, kept.class) then kept.put[key] = ns.db[key] end
    end
end
local function Moved(kept)
    local out = {}
    for key, v in pairs(type(kept.put) == "table" and kept.put or {}) do if ns.db[key] ~= v then out[Frame(key)] = true end end
    return out
end

-- All a setup of this class can change, as it stands now. old: what an earlier one kept instead, whatever class is played.
local function Keep(old, rules)
    local db, class = ns.db, old and old.class or ns.PlayerClass()
    local kept = { class = class, set = {}, lists = {} }
    for key in pairs(old and old.set or rules or (Share.Rules())) do kept.set[key] = db[key] end
    for _, name in ipairs(TABLES) do kept.lists[name] = Clean(Part(name, db[name], class), 0) or false end
    return kept
end

-- Takes a setup over. The settings of before stay on hand; trying one setup after the other without a change of one's own
-- in between keeps the first ones.
function Share.Take(setup)
    if InCombatLockdown() or not setup then return false end
    local db, kept, class = ns.db, ns.db.setupBackup, ns.PlayerClass()
    local rules, hidden = Share.Rules()
    if not (type(kept) == "table" and kept.class == class and kept.after == Stamp(rules, hidden) and not next(Moved(kept))) then
        kept = Keep(nil, rules)
    end
    Put(setup.set, setup.lists, class, kept)
    -- What only counts with something the setup has just switched on, such as the sound of its interrupts.
    if setup.count > 0 then
        rules, hidden = Share.Rules()
        local rest = Fit(setup.data, rules)
        if rest.count > 0 then
            Put(rest.set, rest.lists, class, kept)
            rules, hidden = Share.Rules()
        end
    end
    kept.after = Stamp(rules, hidden)
    Others(kept)
    db.setupBackup = kept
    Share.last = ("%s:%d"):format(setup.class, setup.count)
    return true
end

function Share.CanGoBack()
    local kept = ns.db and ns.db.setupBackup
    return type(kept) == "table" and type(kept.set) == "table" and type(kept.lists) == "table" and type(kept.class) == "string"
end

-- Whether the way there is leads on to a setup that was given up (Back), not back to one's own.
function Share.Undone() return Share.CanGoBack() and ns.db.setupBackup.undone == true end
-- That one is offered for as long as the page is open: whoever comes back later has settings of their own.
function Share.Settled() if Share.Undone() then ns.db.setupBackup = nil end end

-- All that was kept comes back, also what belongs to the class that took the setup. What is left behind stays on hand in its
-- place, with everything changed since: a second click leads there again. Another character's frame that was moved since stays where
-- it is seen, in whatever size it has then.
function Share.Back()
    if InCombatLockdown() or not Share.CanGoBack() then return false end
    local kept, set, lists = ns.db.setupBackup, {}, {}
    for key, v in pairs(kept.set) do if ns.DEFAULTS[key] ~= nil and type(v) == type(ns.DEFAULTS[key]) then set[key] = v end end
    for _, name in ipairs(TABLES) do lists[name] = type(kept.lists[name]) == "table" and kept.lists[name] or false end
    local left, moved = Keep(kept), Moved(kept)
    if next(moved) then
        for key in pairs(set) do if moved[Frame(key)] then set[key] = nil end end
        for key, v in pairs(Stay(set, Places((Share.Rules())))) do if moved[Frame(key)] then set[key] = v end end
    end
    left.undone = not kept.undone or nil
    ns.db.setupBackup = left
    Put(set, lists, kept.class)
    Others(left)
    Share.last = left.undone and "back" or "again"
    return true
end

-- For /hc check: whether the client has the encoder, what was last taken over, whether there is a way back.
function Share.Word()
    return ("share=%s last=%s undo=%s"):format(Share.Available() and "ok" or "noEncoder", Share.last or "-", Share.Undone() and "again" or Share.CanGoBack() and "T" or "F")
end
