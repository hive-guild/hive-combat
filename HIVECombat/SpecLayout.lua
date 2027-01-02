-- SpecLayout.lua: movable anchors, screen clamping, docking, movers, preview/unlock, warning stack,
-- combat hints, icon texture resolution, side-tile docking, tile order and independent reminder chips.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns._specs
if not (S and S.RANKS) then return end
local Plain = ns.Plain
local Locked, Fail, ActiveFor, ClassNow = S.Locked, S.Fail, S._ActiveFor, S._ClassNow

-- ---------------------------------------------------------------------------------------------
-- Movable anchors: every tile and the warnings have one, saved as <key>X/<key>Y from the screen's
-- middle in the tile look's units (as the twist tile, Core.lua ns.TwistUnits), scaled with the tile
-- look's size, dragged while the frames are unlocked (Core.lua, ns.SetUnlocked).
-- ---------------------------------------------------------------------------------------------
-- One main place per class, so that a change of spec never suddenly lays something over something else.
-- The main tile of every spec of a class stands at the class's one place: moved in one spec, it stands there in all,
-- and what a class shows in every spec keeps its place by it. A paladin's main place is the twist tile's own (tx/ty);
-- every other class has main<CLASS>X/Y. Where two main tiles of a class stand at once (a hybrid's talents), each
-- later one stands under the ones before it, in the order listed here. A tile that belongs with a main tile (the
-- Protection taunt tile, LOW MANA) is kept as an offset from the main place (<key>DX/DY)
-- and moves with it.
S.MAIN_TILES = {
    PALADIN = { "@twist", "retShockTile", "protShield", "healPaladinTile" },
    WARRIOR = { "armsTile", "furyTile", "warriorTankTile" },
    DRUID   = { "feralTile", "bearTankTile", "balanceTile", "healDruidTile" },
    ROGUE   = { "rogueAssaTile", "rogueCombatTile", "rogueSubTile" },
    HUNTER  = { "hunterWeave", "hunterHawk", "hunterSniper" },
    SHAMAN  = { "enhTile", "eleTile", "healShamanTile" },
    MAGE    = { "mageArcane", "mageFire", "mageFrost" },
    WARLOCK = { "wlAffTile", "wlDemoTile", "wlDestroTile" },
    PRIEST  = { "priestShadowTile", "healPriestTile" },
}
-- The tiles kept by their main tile: class, and their default offset from the main place.
-- Nothing under the main row (under it players keep their own frames, the Cooldown Manager among them): the
-- Protection taunt tile left of the shield row, at its height (seal and taunt tile left,
-- Redoubt and Reckoning right), LOW MANA right of Redoubt and Reckoning.
S.REL_TILES = {
    -- [4]: the offset across where the side tiles stand left of the main tile (tileSideDock "left": Redoubt and
    -- Reckoning, 72 wide, where the seal stood), while the player has not moved the tile himself.
    protTaunt = { "PALADIN", -212, 0, -228 },   -- its right edge 12 left of the seal's (-158 at 100 %)
    protMana  = { "PALADIN", 236, -10 },  -- right of Redoubt and Reckoning (their edge 174), over the target frame
}
S.MAIN_X, S.MAIN_Y = 0, -190     -- a class's main place where none is saved (a paladin's: the twist tile's tx/ty, 0/-190)
-- Every class's main tile at one height (a shaman's reminders stand in a column left of it, Reminders.lua).
S.MAIN_Y_OF = {}
S.MAIN_GAP = 10                  -- between two main tiles of one class standing at once
local mainOf = {}                -- anchor key -> { class, order }
for class, list in pairs(S.MAIN_TILES) do
    for i, key in ipairs(list) do mainOf[key] = { class = class, order = i } end
    if class ~= "PALADIN" then
        ns.DEFAULTS["main" .. class .. "X"], ns.DEFAULTS["main" .. class .. "Y"] = S.MAIN_X, S.MAIN_Y_OF[class] or S.MAIN_Y
    end
    ns.DEFAULTS["mainSet" .. class] = false   -- the one move of a player's own places onto the main place, done
end

function S.MainKeys(class)
    if class == "PALADIN" then return "tx", "ty" end
    return "main" .. class .. "X", "main" .. class .. "Y"
end
-- Whether an anchor is the tile of a class (the twist tile and the ability card as well).
function S.IsMainTile(key) return key == "abilityCardTile" or mainOf[key] ~= nil end
-- What a frame hangs on (db.anchorDocks) is saved by its key. A class's tiles and its Ability Card stand at one place, which hangs
-- on one thing, whichever of them is there: saved by the place's name, with the tile that was put there (tile).
function S.DockName(key)
    local class = mainOf[key] and mainOf[key].class or key == "abilityCardTile" and (S.class or ns.PlayerClass())
    return class and "main" .. class or key
end
function S.DockClass(name) return S.DockName(name):match("^main(%u+)$") end

function S.Anchor(key, label, x, y, w, h)
    ns.DEFAULTS[key .. "X"] = ns.DEFAULTS[key .. "X"] or x
    ns.DEFAULTS[key .. "Y"] = ns.DEFAULTS[key .. "Y"] or y
    local a = { key = key, label = label, w = w or 120, h = h or 40 }
    local main, rel = mainOf[key], S.REL_TILES[key]
    if main then a.mainClass, a.mainOrder = main.class, main.order end
    a.routine = main ~= nil or key == "protTaunt"
    if rel then
        a.relClass = rel[1]
        ns.DEFAULTS[key .. "DX"], ns.DEFAULTS[key .. "DY"] = rel[2], rel[3]
    end
    S.anchors[key] = a
    S.positionKeys, S.positionCount = nil, nil
    return a
end

local function MainClassOf(a)
    if not a then return nil end
    return a.mainClass or (a.mainAllClasses and S.class or nil)
end

function S.UnifiedCardOwns(key)
    if not key or key == "abilityCardTile" then return false end
    return ns.AbilityCard ~= nil and ns.AbilityCard.OwnsAnchor ~= nil and ns.AbilityCard.OwnsAnchor(key) == true
end

-- Whether a class's main tile is on: its module of the player's class and active, and the tile switched on. "@twist" is the
-- paladin's twist tile (Core.lua ns.TwistOn).
local function MainOn(key)
    if not ns.ClassDisplaysOn() then return false end
    if key == "@twist" then return ns.sealClass == true and ns.TwistOn ~= nil and ns.TwistOn() == true end
    local a = S.anchors[key]
    if not a then return false end
    local mine = a.module == nil or S.Active(a.module)
    if not mine then return false end
    if a.enabled == nil then return true end
    local ok, on = pcall(a.enabled)
    return ok and on == true
end
-- Whether it stands now, shown in a fight or as the unlocked sample: the Ability Card may have its place.
local function MainStands(key) return not S.UnifiedCardOwns(key) and MainOn(key) end
S.MainStands = MainStands
-- Saved under one name for all, but only these classes ever see it. The last four are no anchors (Hammer.lua, Reminders.lua).
S.SEEN_BY = { pullOpener = "DRUID HUNTER MAGE PRIEST SHAMAN WARLOCK", raidMana = "DRUID MAGE SHAMAN",
    meleeRange = "DRUID HUNTER PALADIN ROGUE SHAMAN WARRIOR", shamanReminders = "SHAMAN", wfCoverage = "SHAMAN", shamanShield = "SHAMAN" }
function S.SeenBy(name, class)
    local a, by = S.anchors[name], S.SEEN_BY[name]
    if by then return by:find(class, 1, true) ~= nil end
    local of = a and (a.relClass or a.module and a.module.classes)
    if type(of) == "table" then return of[class] == true end
    return of == nil or of == class
end
-- The frame there is for a dock's name or its target: of a class's place the tile asked for (tile, or the target itself) while it
-- stands, else the one that does. None for what is another class's, and none for a card that is off: nothing hangs on that.
function S.DockedFrame(name, tile)
    local class = S.DockClass(name)
    if not class then return S.SeenBy(name, ns.PlayerClass() or S.class or "-") and name or nil end
    local card = ns.AbilityCard ~= nil and ns.AbilityCard.Chosen()
    if class ~= S.class or name == "abilityCardTile" and not card then return nil end
    local want = tile or name
    if want == "abilityCardTile" and card or MainStands(want) then return want end
    if card then return "abilityCardTile" end
    for _, key in ipairs(S.MAIN_TILES[class]) do if MainStands(key) then return key end end
    return mainOf[want] and want or S.MAIN_TILES[class][1]   -- paused, none of them does
end
-- The tile of that options page that is on, also with the Ability Card in its place; nil where none is.
function S.PageTile(page)
    for key, at in pairs(S.TILE_PAGE) do if at == page and MainOn(key) then return key end end
end

local function MainHeight(key)
    if key == "@twist" then
        local okS, _, h = pcall(function() return ns.Twist.Size() end)
        return (okS and type(h) == "number" and h > 0) and h or S.TILE.H
    end
    local a = S.anchors[key]
    return a and a.h or S.TILE.H
end

-- A player's own place, moved before there was a main place, becomes the class's main place once: the first main tile
-- of the class (in the list's order) the player had moved; a paladin's twist place where it was moved stays.
function S.AdoptMain(class)
    local db = ns.db
    if not (db and class and S.MAIN_TILES[class]) or db["mainSet" .. class] == true then return end
    db["mainSet" .. class] = true
    local kx, ky = S.MainKeys(class)
    -- A paladin's twist place moved by hand is the main place already: no other tile's place is taken for it, but the
    -- kept tiles' own places below still are.
    local twistMoved = class == "PALADIN" and (db.tx ~= ns.DEFAULTS.tx or db.ty ~= ns.DEFAULTS.ty)
    local mx, my
    for _, key in ipairs(twistMoved and {} or S.MAIN_TILES[class]) do
        local x, y = db[key .. "X"], db[key .. "Y"]
        -- A paladin's tile drawn onto the twist tile's old place (0/-135, give or take a few) was put there to stand with
        -- the twist tile: it follows the main place as the twist tile does.
        local byTwist = class == "PALADIN" and type(x) == "number" and type(y) == "number"
            and math.abs(x - 0) <= 12 and math.abs(y - (-135)) <= 12
        if key ~= "@twist" and type(x) == "number" and type(y) == "number" and not byTwist
            and (x ~= ns.DEFAULTS[key .. "X"] or y ~= ns.DEFAULTS[key .. "Y"]) then
            mx, my = x, y
            break
        end
    end
    -- The tiles kept by a main tile: where the player had moved them, the same place as an offset.
    local bx, by = mx or db[kx] or 0, my or db[ky] or 0
    for key, rel in pairs(S.REL_TILES) do
        if rel[1] == class then
            local x, y = db[key .. "X"], db[key .. "Y"]
            if type(x) == "number" and type(y) == "number" and (x ~= ns.DEFAULTS[key .. "X"] or y ~= ns.DEFAULTS[key .. "Y"]) then
                local ax, ay = S.RelativeOrigin(S.anchors[key], bx, by)
                db[key .. "DX"], db[key .. "DY"] = x - ax, y - ay
            end
        end
    end
    if mx then db[kx], db[ky] = mx, my end
end

local function TwistDepth()
    -- SampleExtent counts the entire footer, including the TWIST / SWING plaque.
    if not (ns.Twist and ns.Twist.SampleExtent) then return 0 end
    local _, _, _, bottom = ns.Twist.SampleExtent("build", true)
    return bottom
end

-- Reserve attached rows even before they light up. Avoid bottomExtra here:
-- the position of an independent chip is derived from this very stack.
local function LayoutMainY(class)
    local y = ns.LayoutY(ns.TwistScale())
    local previous
    for _, key in ipairs(S.MAIN_TILES[class] or {}) do
        if MainStands(key) then
            local a, h = S.anchors[key], MainHeight(key)
            if previous then
                y = y + (previous + h) / 2 + S.MAIN_GAP
            end
            if key == "@twist" then y = y + TwistDepth()
            elseif a and a.attachedDepth then y = y + a.attachedDepth() end
            previous = h
        end
    end
    if class == S.class and MainStands("abilityCardTile") then
        local h = MainHeight("abilityCardTile")
        if previous then y = y + (previous + h) / 2 + S.MAIN_GAP end
        if S.GlowKind and S.GlowKind() == "proc" then
            y = y + math.ceil(0.2 * h)
        end
        previous = h
    end
    return y + math.max(0, (previous or 0) / 2 - 20)
end

local function UntouchedPos(kx, ky, key)
    if ns.LayoutAuto(kx, ky, key) then return true end
    local db = ns.db
    if not (db and ns.FRESH and not ns.LayoutDocked(key)) then return false end
    local x, y = ns.FRESH[kx], ns.FRESH[ky]
    if not (x and y and db[kx] and db[ky]) then return false end
    if db[kx] == x and db[ky] == y then return true end
    -- A size edit changes the saved units of a fresh position. It must
    -- still leave room for the Ability Card, also after a setup import.
    local a = S.anchors[key]
    local size = ns.GlobalScale() * (db[a and a.scaleKey or "twistScale"] or 1)
    return math.abs(db[kx] * size - x) < .005 and math.abs(db[ky] * size - y) < .005
end

-- What was put somewhere by hand is drawn wholly on the screen, with all that hangs on it, wherever its numbers say: bigger than it
-- was, from a wider screen's setup or with more fields. The numbers stay, so that it goes back as soon as there is room.
-- name: a dock's (S.DockName); x, y: its middle; l, r, t, b: how far it reaches from there. All of it in screen units.
-- fits: it makes itself small enough to be on the screen where it stands (S.FitsItself).
S.moved = {}
function S.KeepIn(name, x, y, l, r, t, b, fits)
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    if not (Plain(w) and Plain(h) and type(w) == "number" and type(h) == "number" and w >= 480 and h >= 320) then return x, y end
    l, r, t, b = ns.UI.Unlock.Reach(name, l, r, t, b, fits)
    local toX, toY = math.max(l - w / 2, math.min(w / 2 - r, x)), math.max(b - h / 2, math.min(h / 2 - t, y))
    if l + r > w then toX = (l - r) / 2 end
    if t + b > h then toY = (b - t) / 2 end
    S.moved[name] = toX ~= x or toY ~= y   -- for /hc check
    return toX, toY
end
-- For /hc check: the frames that stand elsewhere than they were put.
function S.MovedIn()
    local out = {}
    for name, on in pairs(S.moved) do if on then out[#out + 1] = name end end
    table.sort(out)
    return #out > 0 and table.concat(out, ",") or "none"
end
-- What stands at a class's place, one tile under the other and those at their side, or one tile there: its box from the place's
-- middle, and its scale.
function S.MainBox(class, tile)
    local x0, y0, x1, y1, scale, was = 0, 0, 0, 0, ns.TwistScale(), S.keeping
    local function Box(x, y, w, h)
        if y0 == y1 then x0, y0, x1, y1 = x - w, y - h, x + w, y + h
        else x0, y0, x1, y1 = math.min(x0, x - w), math.min(y0, y - h), math.max(x1, x + w), math.max(y1, y + h) end
    end
    local function Take(key)
        local a, drop = S.anchors[key], 0
        local w, h = ns.Twist.Size()   -- the twist tile's, which is no anchor
        if a then w, h, scale, drop = a.w, a.h, S.AnchorScale(a), S.PlaceDrop(a) end
        local left, right, top = 0, 0, 0
        if class == "PALADIN" then left, right, top = ns.Twist.Beside(key) end
        Box((right - left) / 2 * scale, (top / 2 - drop) * scale, (w + left + right) / 2 * scale, (h + top) / 2 * scale)
    end
    S.keeping = true   -- what a tile drops asks for the place itself
    local ok, err = pcall(function()
        if tile then return Take(tile) end
        for _, key in ipairs(S.MAIN_TILES[class]) do if MainStands(key) then Take(key) end end
        if MainStands("abilityCardTile") then Take("abilityCardTile") end
        if y0 == y1 then for _, key in ipairs(S.MAIN_TILES[class]) do Take(key) end end   -- none for now
        local atX, atY = S.MainPlace(class)
        for key, rel in pairs(S.REL_TILES) do
            local a = S.anchors[key]
            -- One the player has moved is for itself.
            if rel[1] == class and MainStands(key) and ns.LayoutAuto(key .. "DX", key .. "DY", key) then
                local x, y = S.SavedPlace(a)
                local size = S.AnchorScale(a)
                Box(ns.TwistUnits(x) * size - ns.TwistUnits(atX) * scale, ns.TwistUnits(y) * size - ns.TwistUnits(atY) * scale, a.w / 2 * size, a.h / 2 * size)
            end
        end
    end)
    S.keeping = was
    if not ok then Fail({ key = "anchor" }, err) end
    return x0, y0, x1, y1, scale
end
-- In saved units.
function S.KeepMain(class, x, y)
    if S.keeping or ns.LayoutAuto(S.MainKeys(class)) and not ns.LayoutDocked(S.MAIN_TILES[class][1]) then return x, y end
    local x0, y0, x1, y1, scale = S.MainBox(class)
    local atX, atY = ns.TwistUnits(x) * scale, ns.TwistUnits(y) * scale
    local toX, toY = S.KeepIn("main" .. class, atX, atY, -x0, x1, y1, -y0)
    if toX ~= atX then x = toX / scale * ns.TWIST_BASE end
    if toY ~= atY then y = toY / scale * ns.TWIST_BASE end
    return x, y
end

-- The class's main place, in saved units. Whoever asks first after an update takes the player's own place over first
-- (S.AdoptMain): the twist tile and the holy row as well as the anchors.
-- readOnly: /hc check's look, which writes nothing.
function S.MainPlace(class, readOnly)
    if not (readOnly or S.keeping) and ns.db and class and ns.db["mainSet" .. class] ~= true then S.AdoptMain(class) end
    local db = ns.db or {}
    local kx, ky = S.MainKeys(class)
    local x, y = db[kx], db[ky]
    if type(x) ~= "number" then x = (class == "PALADIN") and (ns.DEFAULTS.tx or 0) or S.MAIN_X end
    if type(y) ~= "number" then y = (class == "PALADIN") and (ns.DEFAULTS.ty or -190) or (S.MAIN_Y_OF[class] or S.MAIN_Y) end
    local first = (S.MAIN_TILES[class] or {})[1]
    if ns.LayoutAuto(kx, ky) then
        local docked = ns.LayoutDocked(first)
        for key, rel in pairs(S.REL_TILES) do
            if rel[1] == class and ns.LayoutDocked(key) then docked = true; break end
        end
        if not docked then y = LayoutMainY(class) end
    elseif class == "PALADIN" and S.class == "PALADIN" and MainStands("abilityCardTile")
        and UntouchedPos(kx, ky, "abilityCardTile") then
        y = math.max(y, LayoutMainY(class))
    end
    if class == S.class then return S.KeepMain(class, x, y) end
    return x, y
end

-- How far under the main place a main tile's middle stands, in the tiles' units: none for the first that stands, under
-- the ones before it for a later one.
function S.MainDrop(key)
    if key == "abilityCardTile" then
        if S.class == "PALADIN" and MainStands("@twist") then
            local h = MainHeight("@twist")
            local drop = h / 2 + S.MAIN_GAP + (UntouchedPos("tx", "ty", "@twist") and TwistDepth() or 0)
            return drop + MainHeight("abilityCardTile") / 2
        end
        return 0
    end
    local m = mainOf[key]
    if not m then return 0 end
    local list = S.MAIN_TILES[m.class]
    local drop, before = 0, nil
    for i = 1, m.order - 1 do
        local k = list[i]
        if MainStands(k) then
            local h = MainHeight(k)
            if before == nil then drop = h / 2 else drop = drop + h end
            drop = drop + S.MAIN_GAP
            local ba = S.anchors[k]
            if k == "@twist" and ns.LayoutAuto("tx", "ty", k) then
                drop = drop + TwistDepth()
            elseif ba and ba.bottomExtra then
                local ok, v = pcall(ba.bottomExtra)
                if ok and type(v) == "number" and v > 0 then drop = drop + v end
            end
            before = k
        end
    end
    if before == nil then return 0 end
    return drop + MainHeight(key) / 2
end

-- A warning row can remain active when its main tile is muted.
local function HasChipRow(class, owner)
    for _, chip in ipairs(S.chipAnchors[class] or {}) do
        local a = chip.anchor
        if a and a.chipOwnerKey == owner and (not a.enabled or a.enabled()) then
            return true
        end
    end
    return false
end

-- Leave 4 units under the placement toolbar (108 high).
-- Use the same positions while playing so entering the editor never moves a cue.
function S.AutoTop(height)
    if Plain(height) and type(height) == "number" and height >= 320 then
        return height / 2 - ns.UI.ToolbarInset(height) - 112
    end
end

local function RealCeiling(card)
    local top = S.AutoTop(UIParent:GetHeight())
    if top then return math.floor(top / S.AnchorScale(card) - card.h / 2) end
end

-- What a main tile drops from its place. In the older layout its foot stays where it was: the card is taller than the row
-- those places were made for, and grows upward, not onto the hints under it. (Holy Shock's stands where the
-- seal's display does, at the twist tile's place; the automatic layout counts the height itself.)
function S.PlaceDrop(a)
    local lift = (ns.db and ns.db.layoutV3 or a.key == "retShockTile") and 0 or (S.CARD.H - S.TILE.H) / 2
    return S.MainDrop(a.key) - lift
end

-- Where an anchor's middle stands, in saved units (x, y) and the extra drop in the tiles' units.
local AnchorPlace
-- LOW MANA uses the warning scale. Its origin stays in the original
-- units even when the main tile is drawn at a different base size.
function S.RelativeOrigin(a, x, y)
    if a and a.scaleKey then return x * ns.TILE_BASE, y * ns.TILE_BASE end
    return x, y
end

function S.SavedPlace(a)
    local db = ns.db or {}
    local mc = MainClassOf(a)
    if mc then
        local x, y = S.MainPlace(mc)
        return x, y, S.PlaceDrop(a)
    end
    if a.relClass then
        local x, y = S.RelativeOrigin(a, S.MainPlace(a.relClass))
        local dx = db[a.key .. "DX"] or 0
        local rel = S.REL_TILES[a.key]
        if rel and rel[4] and dx == rel[2] and S.SideDockMode("protAurasDock") == "left" then dx = rel[4] end
        if a.key == "protMana" and rel and dx == rel[2] and S.class == "PALADIN" and MainStands("abilityCardTile") then
            local acRow = S.anchors.abilityCardTile
            local acW = ns.AbilityCard and ns.AbilityCard.Size and ns.AbilityCard.Size("PALADIN") or (acRow and acRow.w) or 0
            local glowPad = S.GlowRoom and S.GlowRoom(S.CARD.FIELD) or 0
            local acScale = acRow and S.AnchorScale(acRow) or ns.TwistScale()
            local manaScale = S.AnchorScale(a)
            local need = (acW / 2 + glowPad) * (acScale / manaScale) + (a.w or 104) / 2 + 12 / manaScale
            dx = math.max(dx, math.ceil(need))
        end
        return x + dx, y + (db[a.key .. "DY"] or 0), 0
    end
    local x, y = db[a.key .. "X"] or 0, db[a.key .. "Y"] or 0
    if ns.LayoutAuto(a.key .. "X", a.key .. "Y", a.key) then
        if a.chipClass then
            y = LayoutMainY(a.chipClass) + 44
            -- Hybrid builds can explicitly enable several owners sharing the same
            -- horizontal chip positions. Keep each owner's hints in a separate row.
            if a.chipOwnerKey then
                for _, owner in ipairs(S.MAIN_TILES[a.chipClass] or {}) do
                    if owner == a.chipOwnerKey then break end
                    if HasChipRow(a.chipClass, owner) then y = y + S.TILE.TAG_H + S.CHIP_GAP end
                end
            end
            if a.key == "roguePoison" or a.key == "rogueHemo" then x = -92
            elseif a.key == "rogueRupture" then x = 92 end
            return x, y, 0
        elseif a.key == "tankCDs" then
            local tankScale = S.AnchorScale(a)
            y = math.max(y, ns.LayoutY(tankScale) + 68)
            if MainStands("abilityCardTile") then
                local acRow = S.anchors.abilityCardTile
                local kx, ky = S.MainKeys(S.class)
                if acRow and UntouchedPos(kx, ky, "abilityCardTile") then
                    local _, acH = acRow.w, acRow.h
                    if ns.AbilityCard and ns.AbilityCard.Size then _, acH = ns.AbilityCard.Size(S.class) end
                    local acScale = S.AnchorScale(acRow)
                    local glowPad = (S.GlowKind and S.GlowKind() == "proc") and math.ceil(0.2 * acH) or 0
                    local _, sy, drop = AnchorPlace(acRow)
                    local acTop = (sy - drop + acH / 2 + glowPad) * acScale
                    y = math.max(y, math.ceil((acTop + 8) / tankScale + a.h / 2))
                end
            end
        elseif a.key == "pullOpener" then
            local scale, timer, card = S.AnchorScale(a), S.anchors.combatTimer, S.anchors.realLoot
            y = math.max(y, ns.LayoutY(scale) + 160)
            local ceiling = S.AutoTop(UIParent:GetHeight())
            if timer and db.combatTimer and ns.LayoutAuto("combatTimerX", "combatTimerY", timer.key) then
                local _, timerY = AnchorPlace(timer)
                ceiling = (timerY - timer.h / 2) * S.AnchorScale(timer) - 4
            elseif card and db.realLoot ~= false and ns.LayoutAuto("realLootX", "realLootY", card.key) then
                local _, cardY = AnchorPlace(card)
                ceiling = (cardY - card.h / 2) * S.AnchorScale(card) - 4
            end
            if ceiling then y = math.min(y, math.floor(ceiling / scale - a.h / 2)) end
        elseif a.key == "endgameProc" and S.MAIN_TILES[S.class] then
            -- The shield auras and the scorch timer reach the gear column when the CDM floor
            -- pushes the main row up. Only untouched defaults can follow that row.
            local gearScale = S.AnchorScale(a)
            local gearLeft = (x - a.w / 2) * gearScale - 4
            local kx, ky = S.MainKeys(S.class)
            for _, key in ipairs(S.MAIN_TILES[S.class]) do
                local row = S.anchors[key]
                if (key == "protShield"
                    or (row and row.w / 2 * S.AnchorScale(row) > gearLeft)
                    or (row and row.gearReach and row.gearReach(row) * S.AnchorScale(row) > gearLeft))
                    and ns.LayoutAuto(kx, ky, key) and MainStands(key) then
                    local _, sy, drop = AnchorPlace(row)
                    local top = (sy - drop + row.h / 2) * S.AnchorScale(row)
                    y = math.max(y, math.ceil((top + 8) / gearScale + a.h / 2))
                end
            end
            -- The twist tile's row: Vengeance at its right.
            if S.class == "PALADIN" and ns.TwistJudge and ns.RetShock and ns.RetShock.TwistDocked() then
                local reach, top = ns.TwistJudge.Reach()
                if reach > gearLeft then y = math.max(y, math.ceil((top + 8) / gearScale + a.h / 2)) end
            end
            -- A free side field can also reach the gear column at large HUD sizes.
            for _, side in ipairs(S.sideAnchors) do
                if S.Active(side.module) and (S.SideDockMode(side) == "free"
                    or (side.key == "mageScorchDock" and side.noHost()))
                    and ns.LayoutAuto(side.key .. "X", side.key .. "Y", side.key) and side.sideWanted() then
                    local sx, sy = AnchorPlace(side)
                    local scale = S.AnchorScale(side)
                    if (sx + side.w / 2) * scale > gearLeft then
                        y = math.max(y, math.ceil(((sy + side.h / 2) * scale + 8) / gearScale + a.h / 2))
                    end
                end
            end
            -- Gear can stay visible while the class row is muted. Keep its
            -- clearance, including free side fields, across gear scale changes.
            if not ns.ClassDisplaysOn() and a._classClearance then
                y = math.max(y, math.ceil(a._classClearance / gearScale + a.h / 2))
            end
        elseif a.AutoPlace then
            x, y = a.AutoPlace(x, y)
        elseif a.key == "combatTimer" then
            local scale, card = S.AnchorScale(a), S.anchors.realLoot
            y = math.floor(y / scale)
            if card and db.realLoot ~= false and ns.LayoutAuto("realLootX", "realLootY", card.key) then
                local ceiling = RealCeiling(card)
                if ceiling then
                    local bottom = (ceiling - card.h / 2) * S.AnchorScale(card)
                    y = math.min(y, math.floor((bottom - 10) / scale - a.h / 2))
                end
            end
        elseif a.key == "realLoot" then
            y = math.min(y, math.ceil(y / S.AnchorScale(a)), RealCeiling(a) or y)
            local timer, opener = S.anchors.combatTimer, S.anchors.pullOpener
            if timer and db.combatTimer and ns.LayoutAuto("combatTimerX", "combatTimerY", timer.key) then
                local _, timerY = AnchorPlace(timer)
                local timerTop = (timerY + timer.h / 2) * S.AnchorScale(timer)
                y = math.max(y, math.ceil((timerTop + 10) / S.AnchorScale(a) + a.h / 2))
            elseif opener and ns.LayoutAuto("pullOpenerX", "pullOpenerY", opener.key) and opener.enabled() then
                -- Without a clock between them the card is the only ceiling for the banner.
                local bottom = opener.h * S.AnchorScale(opener) + 8
                y = math.max(y, math.ceil(bottom / S.AnchorScale(a) + a.h / 2))
            end
        elseif a.key == "specHint" or a.key == "raidMana" then
            -- The longest active notice sets the right clearance; keep four units beside the gear procs.
            local scale, width = S.AnchorScale(a), UIParent:GetWidth()
            local hint = S.anchors.specHint
            local maxW = S.WarnStackWidth and S.WarnStackWidth() or 176
            if Plain(width) and type(width) == "number" and width >= 480 then
                -- Room for three signets where the screen has it, for two in any case.
                local fit, unit = math.floor((width / 2 - 4) / scale - maxW), ns.GlobalScale() / scale
                x = x + math.max(math.min(265, fit), math.min(math.ceil(259 * unit), fit), math.ceil(221 * unit)) - 265
            end
            if a == hint then
                local minY = math.ceil(-207 / scale + a.h / 2 + S.HintExtra())
                local ceilY = S.WarnCeiling and S.WarnCeiling()
                local units = S.WarnColumnUnits and S.WarnColumnUnits() or (a.h + S.HINT.GAP + S.HINT.H)
                if ceilY and (y + units - a.h / 2) * scale > ceilY then
                    y = minY
                else
                    y = math.max(y, minY)
                end
            elseif hint and ns.LayoutAuto("specHintX", "specHintY", hint.key) then
                local _, hy = AnchorPlace(hint)
                y = math.max(y, hy + hint.h / 2 + S.HINT.GAP + a.h / 2)
            end
        end
    end
    -- Wide Ability Card clearance for untouched Buff Timers (DEFAULTS & FRESH) and free Paladin Holy Spells.
    if a.key == "endgameProc" and UntouchedPos("endgameProcX", "endgameProcY", "endgameProc") then
        local gearScale = S.AnchorScale(a)
        local gearLeft = (x - a.w / 2) * gearScale - 4
        if MainStands("abilityCardTile") then
            local acRow = S.anchors.abilityCardTile
            local kx, ky = S.MainKeys(S.class)
            if acRow and UntouchedPos(kx, ky, "abilityCardTile") then
                local acW, acH = acRow.w, acRow.h
                if ns.AbilityCard and ns.AbilityCard.Size then acW, acH = ns.AbilityCard.Size(S.class) end
                local glowPad = S.GlowRoom and S.GlowRoom(S.CARD.FIELD) or 0
                if (acW / 2 + glowPad) * S.AnchorScale(acRow) > gearLeft then
                    local _, sy, drop = AnchorPlace(acRow)
                    local top = (sy - drop + acH / 2 + glowPad) * S.AnchorScale(acRow)
                    y = math.max(y, math.ceil((top + 8) / gearScale + a.h / 2))
                end
            end
        end
        -- Also clear right-reaching class hint chips (e.g. wlSfFire, rogueRupture) at 110-150% scale.
        local chips = S.chipAnchors and S.chipAnchors[S.class]
        if chips then
            for i = 1, #chips do
                local ca = chips[i].anchor
                if ca and ca.chipClass == S.class and (not ca.module or S.Active(ca.module)) then
                    local cx, cy, cdrop = AnchorPlace(ca)
                    local cScale = S.AnchorScale(ca)
                    local cRight = (cx + (ca.w or 80) / 2) * cScale
                    if cRight > gearLeft then
                        local cTop = (cy - (cdrop or 0) + (ca.h or 24) / 2) * cScale
                        local cBot = (cy - (cdrop or 0) - (ca.h or 24) / 2) * cScale
                        local gBot = (y - a.h / 2) * gearScale
                        local gTop = (y + a.h / 2) * gearScale
                        if gBot < cTop + 6 and gTop > cBot - 6 then
                            y = math.max(y, math.ceil((cTop + 6) / gearScale + a.h / 2))
                        end
                    end
                end
            end
        end
    elseif a.key == "holySpellsDock" and S.class == "PALADIN" and MainStands("abilityCardTile")
        and UntouchedPos("holySpellsDockX", "holySpellsDockY", "holySpellsDock") then
        local acRow = S.anchors.abilityCardTile
        if acRow then
            local acW, acH = acRow.w, acRow.h
            if ns.AbilityCard and ns.AbilityCard.Size then acW, acH = ns.AbilityCard.Size("PALADIN") end
            local _, acY, acDrop = AnchorPlace(acRow)
            local acScale, hScale = S.AnchorScale(acRow), S.AnchorScale(a)
            local glowPad = S.GlowRoom and S.GlowRoom(S.CARD.FIELD) or 0
            local acTop = (acY - acDrop + acH / 2 + glowPad) * acScale
            local acBot = (acY - acDrop - acH / 2 - glowPad) * acScale
            local hTop = (y + a.h / 2) * hScale
            local hBot = (y - a.h / 2) * hScale
            if hBot < acTop + 4 and hTop > acBot - 4 then
                local acLeft = -(acW / 2 + glowPad) * acScale
                if ns.Twist and ns.Twist.SealLeftWidth and not ns.TwistOn() then
                    acLeft = acLeft - (ns.Twist.SealLeftWidth() or 0) * acScale
                end
                local hRight = (x + a.w / 2) * hScale
                if hRight > acLeft - 8 then
                    x = math.min(x, math.floor((acLeft - 8) / hScale - a.w / 2))
                end
            end
        end
    elseif (a.key == "specHint" or a.key == "raidMana") and UntouchedPos(a.key .. "X", a.key .. "Y", a.key)
        and MainStands("abilityCardTile") then
        local acRow = S.anchors.abilityCardTile
        local kx, ky = S.MainKeys(S.class)
        if acRow and UntouchedPos(kx, ky, "abilityCardTile") then
            local acW, acH = acRow.w, acRow.h
            if ns.AbilityCard and ns.AbilityCard.Size then acW, acH = ns.AbilityCard.Size(S.class) end
            local glowPad = S.GlowRoom and S.GlowRoom(S.CARD.FIELD) or 0
            local acScale = S.AnchorScale(acRow)
            local acRight = (acW / 2 + glowPad) * acScale
            local wScale = S.AnchorScale(a)
            local warnLeft = (x - a.w / 2) * wScale - 4
            if acRight > warnLeft then
                local wantX = math.ceil((acRight + 8) / wScale + a.w / 2)
                local width = UIParent:GetWidth()
                local maxW = S.WarnStackWidth and S.WarnStackWidth() or a.w
                local maxX = (Plain(width) and type(width) == "number" and width >= 480)
                    and math.floor((width / 2 - 4) / wScale - maxW + a.w / 2) or wantX
                if wantX <= maxX then
                    x = math.max(x, wantX)
                elseif a.key == "specHint" then
                    local _, sy, drop = AnchorPlace(acRow)
                    local acTop = (sy - drop + acH / 2 + glowPad) * acScale
                    y = math.max(y, math.ceil((acTop + 8) / wScale + a.h / 2))
                end
            end
        end
    end
    local drop = 0
    if a.chipOwnerKey then
        local defX, defY = ns.DEFAULTS[a.key .. "X"], ns.DEFAULTS[a.key .. "Y"]
        local autoDrop = type(db.chipAutoDrop) == "table" and db.chipAutoDrop[a.key] == true
        if (x == defX and y == defY) or autoDrop then
            drop = S.MainDrop(a.chipOwnerKey)
        end
    end
    return x, y, drop
end
-- The same as it is drawn: on the screen (KeepIn). An automatic place has room by itself, a class's has been seen to (S.KeepMain).
function AnchorPlace(a)
    local x, y, drop = S.SavedPlace(a)
    if MainClassOf(a) or not a.relClass and ns.LayoutAuto(a.key .. "X", a.key .. "Y", a.key) then return x, y, drop end
    local scale = S.AnchorScale(a)
    local w, h = a.w / 2 * scale, a.h / 2 * scale
    local atX, atY = ns.TwistUnits(x) * scale, (ns.TwistUnits(y) - drop) * scale
    local toX, toY = S.KeepIn(a.key, atX, atY, w, w + S.DockExtra(a), h, h + S.DockFoot(a), S.FitsItself(a.key))
    if toX ~= atX then x = toX / scale * ns.TWIST_BASE end
    if toY ~= atY then y = (toY / scale + drop) * ns.TWIST_BASE end
    return x, y, drop
end
S.AnchorPlace = AnchorPlace

-- Drop in screen units. A fitted automatic neighbour can return to its
-- chosen scale on a free part of the screen. Solve for the same centre
-- when saving the anchor and when reading its scale back after a reload.
local centreFrames = { combatTimer = true, realLoot = true, pullLight = true, pullOpener = true }
local function FreeScale(a, sx, sy, requested)
    local scale = requested or ns.ElementScale(a.scaleKey)
    if not S.FitsItself(a.key) then return scale end   -- with another one beside it: they make room together (S.KeepIn)
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    if not (Plain(w) and type(w) == "number" and w >= 480 and Plain(h) and type(h) == "number" and h >= 320) then return scale end
    local left, right, top, bottom = (a.maxWidth or a.w) / 2, (a.maxWidth or a.w) / 2, a.h / 2, a.h / 2
    if a.captionExtra then right = right + a.captionExtra() end
    if a.key == "pullLight" then bottom = bottom + 36 end
    local hw, hh = w / 2 - 4, h / 2 - 4
    if sx then
        scale = math.min(scale, (hw + sx) / left, (hw - sx) / right, (hh + sy) / bottom, (hh - sy) / top)
    else
        local x, y = ns.TwistUnits(ns.db[a.key .. "X"]), ns.TwistUnits(ns.db[a.key .. "Y"])
        scale = math.min(scale, hw / math.max(left - x, right + x), hh / math.max(bottom - y, top + y))
    end
    return math.max(0.25, scale)
end

-- Whether a frame is drawn as small as it takes to be on the screen where it stands: the four of the middle while they stand alone,
-- and the item bar with its rows, also beside another one.
function S.FitsItself(key) return key == "consumables" or centreFrames[key] == true and not ns.LayoutDocked(key) end

-- Only interactive size edits keep the existing screen centres. A setup or
-- full reset already carries coordinates in the units of its own scales.
function S.SetHUDScale(key, value)
    local db = ns.db
    local old = db[key]
    if old == value then return end
    if not key:match("Scale$") then return ns.SetOption(key, value) end
    local all, ratio = key == "globalScale", old / value
    local tiles = all or key == "twistScale"
    local function placed(t, x, y)
        if not (t[x] and t[y]) or t.layoutV3 and t[x] == ns.DEFAULTS[x] and t[y] == ns.DEFAULTS[y] then return false end
        -- With an Ability Card the start layout reserves space for the
        -- extra row. A reset can select it at any combination of sizes.
        if t[x] == ns.FRESH[x] and t[y] == ns.FRESH[y] and ns.AbilityCard then
            if (x == "tx" or x == "holySpellsDockX") and ns.AbilityCard.IsEnabled("PALADIN") then return false end
            if (x == "specHintX" or x == "endgameProcX") and ns.AbilityCard.IsEnabled() then return false end
        end
        return true
    end
    local function resize(t)
        local function keep(x, y, a, factor)
            if not placed(t, x, y) then return end
            local by = factor or ratio
            if a and a.ResizeRatio and t == db and db.layoutV3 then
                by = a.ResizeRatio(ratio)
            elseif a and centreFrames[a.key] and t == db and db.layoutV3 then
                -- A free timer near the edge may fit at less than the requested size.
                local was = FreeScale(a)
                local want = ns.ElementScale(a.scaleKey) / ratio
                by = was / FreeScale(a, t[x] * was, t[y] * was, want)
            end
            t[x], t[y] = t[x] * by, t[y] * by
            if ns.FRESH[x] and ns.FRESH[y] and math.abs(t[x] - ns.FRESH[x]) < 1e-8 and math.abs(t[y] - ns.FRESH[y]) < 1e-8 then
                t[x], t[y] = ns.FRESH[x], ns.FRESH[y]
            end
        end
        local column = t == db and ns.ShamanColumnScale
        local was = column and (tiles or key == "warningScale") and column()
        local px, py = t.tx, t.ty
        local auto = t == db and not placed(t, "tx", "ty") and (tiles or key == "warningScale")
        if auto then px, py = S.MainPlace("PALADIN", true) end
        if tiles then
            for class in pairs(S.MAIN_TILES) do
                local x, y = S.MainKeys(class)
                keep(x, y)
            end
        end
        for name, a in pairs(S.anchors) do
            local affected = all or key == (a.scaleKey or "twistScale")
            if affected and not S.IsMainTile(name) then keep(name .. "X", name .. "Y", a) end
        end
        if t == db then ns.SetOption(key, value) end
        if was or all or key == "warningScale" then
            local by = was and was / column() or ratio
            keep("remX", "remY", nil, by)
            keep("coverX", "coverY", nil, by)
            keep("shieldX", "shieldY", nil, by)
        end
        local tx, ty = t.tx, t.ty
        if auto then tx, ty = S.MainPlace("PALADIN", true) end
        for name in pairs(S.REL_TILES) do
            local a = S.anchors[name]
            local affected = a and (all or key == (a.scaleKey or "twistScale"))
            if a and (tiles or affected) and px and py then
                local x, y = name .. "DX", name .. "DY"
                -- The two Protection fields use offsets from the Paladin.
                -- LOW MANA has its own size, independent of the tile.
                if placed(t, x, y) or a.scaleKey and t[x] and t[y] and placed(t, "tx", "ty") then
                    local ox, oy = S.RelativeOrigin(a, px, py)
                    local nx, ny = S.RelativeOrigin(a, tx, ty)
                    local by = affected and ratio or 1
                    t[x], t[y] = (ox + t[x]) * by - nx, (oy + t[y]) * by - ny
                end
            end
        end
    end
    resize(db)
    if ns.CanRestoreLayout() then resize(db.layoutBackup) end
end

-- Moving an automatic warning out of the column restores its chosen size.
-- Convert the destination with that size, even before writing either axis.
local function DetachedScale(a, sx, sy)
    if not ns.db.layoutV3 then return end
    if centreFrames[a.key] then return FreeScale(a, sx, sy) end
    if a.key == "specHint" or a.key == "raidMana" then return ns.WarningScale() end
end

-- A magnetic link freezes an automatic destination at its current position. Read
-- it before the new link makes LayoutDocked true, in the owner's saved units.
function S.PinDockTarget(key)
    if not (key and ns.db and ns.db.layoutV3) then return end
    local db, a = ns.db, S.anchors[key]
    local class = key == "@twist" and "PALADIN" or (a and (MainClassOf(a) or a.relClass))
    if class then
        local kx, ky = S.MainKeys(class)
        if ns.LayoutAuto(kx, ky) then db[kx], db[ky] = S.MainPlace(class) end
    elseif a then
        local kx, ky = key .. "X", key .. "Y"
        if ns.LayoutAuto(kx, ky, key) then
            if a.OnPin then a.OnPin() end
            local x, y = AnchorPlace(a)
            local scale = S.AnchorScale(a)
            local sx, sy = ns.TwistUnits(x) * scale, ns.TwistUnits(y) * scale
            local free = DetachedScale(a, sx, sy)
            if free then x, y = ns.TwistSaved(sx, free), ns.TwistSaved(sy, free) end
            db[kx], db[ky] = x, y
            if free then S.PlaceAnchor(a) end
        end
    end
end

-- Measure after the module has resized its frame. The pull roster can
-- change the right edge even when the light itself stays the same size.
-- Keep measuring between a layout reset and the next magnetic link.
local function DockSizeChanged(a)
    local extra = a.captionExtra and a.captionExtra()
    if a._dockWidth == a.w and a._dockHeight == a.h and a._dockExtra == extra then return false end
    a._dockWidth, a._dockHeight, a._dockExtra = a.w, a.h, extra
    return true
end

-- Every main and kept tile of a class placed anew (its main place moved, a tile of it switched on or off).
local placingMains = {}
function S.PlaceMains(class)
    if not class or placingMains[class] then return end
    placingMains[class] = true
    local reflow = false
    local ok, err = pcall(function()
        if class == S.class then
            -- Another tile at the same place has another width: what hangs beside it is laid anew.
            local at, stands = table.concat({ S.MainPlace(class) }, "/"), S.DockedFrame("main" .. class)
            reflow, S.drawnAt, S.drawnTile = S.drawnTile ~= stands, at, stands
        end
        for _, a in pairs(S.anchors) do
            if (MainClassOf(a) == class or a.relClass == class) and a.frame then
                S.PlaceAnchor(a)
                reflow = DockSizeChanged(a) or reflow
            end
        end
        local chips = S.chipAnchors and S.chipAnchors[class]
        if chips then
            for i = 1, #chips do
                local ca = chips[i].anchor
                if ca and (ca.chipOwnerKey or ns.db.layoutV3) and ca.frame then S.PlaceAnchor(ca) end
            end
        end
        if class == "PALADIN" and not Locked() and ns.sealClass and ns.Twist and ns.Twist.PlaceSealRoot then
            pcall(ns.Twist.PlaceSealRoot)
        end
        if class == "PALADIN" and S.anchors.holySpellsDock and S.anchors.holySpellsDock.frame then
            S.PlaceAnchor(S.anchors.holySpellsDock)
        end
        if S.anchors.endgameProc and S.anchors.endgameProc.frame then
            S.PlaceAnchor(S.anchors.endgameProc)
        end
        if S.anchors.tankCDs and S.anchors.tankCDs.frame then
            S.PlaceAnchor(S.anchors.tankCDs)
        end
        if S.anchors.specHint and S.anchors.specHint.frame then
            S.PlaceAnchor(S.anchors.specHint)
        end
        if S.anchors.raidMana and S.anchors.raidMana.frame then
            S.PlaceAnchor(S.anchors.raidMana)
        end
    end)
    placingMains[class] = nil
    if not ok then Fail({ key = "anchor" }, err) end
    -- A class tile may itself be the child and need placing again.
    if reflow then ns.UI.Unlock.ReflowDocks() end
end

local viewportAnchors = { combatTimer = true, realLoot = true, pullLight = true, pullOpener = true,
    specHint = true, raidMana = true, multiDotList = true }
local function ReflowViewport(all)
    if not (ns.db and (all or ns.db.layoutV3)) then return end
    for key, a in pairs(S.anchors) do if a.frame and (all or viewportAnchors[key]) then S.PlaceAnchor(a) end end
    if ns.MeleeRange and ns.MeleeRange.Place then pcall(ns.MeleeRange.Place) end
    if S.class == "SHAMAN" and ns.Reminders and ns.Reminders.Refresh then pcall(ns.Reminders.Refresh) end
end
-- The screen has another size: what was put near its edge by hand has to be on this one too (S.KeepIn).
S._reflowViewport = function()
    ReflowViewport(true)
    if S.class then S.MoveMains(S.class) end
    ns.PlaceAnchor()
end

-- Layout edits geometry. Reposition the already prepared frames
-- without rereading talents, gear, bags or chat subscriptions on every tick.
-- Global, class and warning scales affect native children and still go
-- through the full option path, as does any change during lockdown.
function S.Resize(key)
    if not ns.db or ns.unlocked or Locked() or S.inCombat or S.refreshPending or ns.eventsPending then return false end
    if key == "plateSignetSize" or key == "plateDockSide" or key == "plateTargetGap" or key == "plateDockGap" then
        ns.Plates.UpdateAll()
    elseif key == "trinketScale" then
        S.PlaceAnchor(S.anchors.trinkets)
        ns.Trinkets.RefreshFlyout()
    elseif key == "rdBarScale" then
        -- This scale also belongs to the native container's applied settings.
        ns.RaidDebuffs.Apply()
    elseif key == "gearProcScale" then
        S.PlaceAnchor(S.anchors.endgameProc)
    elseif key == "lootFeedScale" then
        S.PlaceAnchor(S.anchors.lootFeed)
    elseif key == "dotScale" then
        S.PlaceAnchor(S.anchors.multiDotList)
    elseif key == "scale" or key == "pullScale" or key == "bannerScale" or key == "realScale"
        or key == "combatTimerScale" or key == "tankCdScale" or key == "consumableScale" then
        -- The timer, loot card, banner and light share their space. Their
        -- edges and the tank cooldowns can also change the item bar's wrap.
        if key == "scale" then ns.PlaceAnchor() end
        if key == "tankCdScale" then S.PlaceAnchor(S.anchors.tankCDs) end
        if ns.db.layoutV3 then
            ReflowViewport()
        else
            for name in pairs(centreFrames) do
                local a = S.anchors[name]
                if a and a.frame then S.PlaceAnchor(a) end
            end
        end
        if ns.CombatTimer then ns.CombatTimer.Sync(false, true) end
        local bar = S.anchors.consumables
        if bar and bar.frame and bar.enabled() then ns.Consumables.Resize() end
    else
        return false
    end
    ns.UI.Unlock.ReflowDocks()
    return true
end

function S.AnchorFrame(a)
    if a.frame then return a.frame end
    local f = CreateFrame("Frame", "HIVECombat" .. a.key, UIParent)
    f:SetFrameStrata("MEDIUM")
    f:SetSize(a.w, a.h)
    a.frame, a._appliedScale = f, nil
    if viewportAnchors[a.key] then
        ns.UI.WatchScale(S._reflowViewport)
    end
    if a.routine then
        f.hcRoutineAlpha = 1
        f.hcAnchorKey = a.key
        if not ns.ClassDisplaysOn() or S.UnifiedCardOwns(a.key) then f:SetAlpha(0) end
    end
    S.PlaceAnchor(a)
    return f
end

function S.SetAnchorSize(a, w, h)
    local other = a.w ~= w or a.h ~= h
    a.w, a.h = w, h
    if a.frame then a.frame:SetSize(w, h) end
    if other and a.frame and a._appliedScale then S.PlaceAnchor(a) end   -- on the screen in this size
    if DockSizeChanged(a) then ns.UI.Unlock.ReflowDocks() end
end

-- The automatic centre column shares height between three independently
-- sized frames. Leave the gaps and a few units for rounding their centres.
-- Measure from settings only, never from another frame's position.
local function FitCentre(a, scale)
    local db = ns.db
    if not (db and db.layoutV3) then return scale end
    if not ns.LayoutAuto(a.key .. "X", a.key .. "Y", a.key) then return FreeScale(a) end
    local light, card, timer, opener = S.anchors.pullLight, S.anchors.realLoot, S.anchors.combatTimer, S.anchors.pullOpener
    local width, top = UIParent:GetWidth(), S.AutoTop(UIParent:GetHeight())
    if not (Plain(width) and type(width) == "number" and width >= 480 and top and top > 32) then return scale end
    local half = width / 2 - 12
    if a == light then
        -- Allow for the lamp, its list and one unit of horizontal rounding.
        local side = half - 156 * ns.GlobalScale() - 2
        return math.min(scale, math.max(0.5, side / (light.w + light.captionExtra() + 1)), top / (light.h + 36))
    end
    if light and db.pullLight ~= "off" and ns.LayoutAuto("pullLightX", "pullLightY", light.key) then
        half = half - (light.w + light.captionExtra() + 1) * S.AnchorScale(light) - 2
    end
    local ch = card and db.realLoot ~= false and ns.LayoutAuto("realLootX", "realLootY", card.key) and card.h or 0
    local th = timer and db.combatTimer and ns.LayoutAuto("combatTimerX", "combatTimerY", timer.key) and timer.h or 0
    local oh = opener and ns.LayoutAuto("pullOpenerX", "pullOpenerY", opener.key) and opener.enabled() and opener.h or 0
    local room, total = top - 24, ch + th + oh
    local cs = ch > 0 and math.min(ns.ElementScale(card.scaleKey), 2 * half / card.w) or 0
    local ts = th > 0 and ns.ElementScale(timer.scaleKey) or 0
    if th > 0 and db.pos ~= "top" and db.ox == 0 and (ns.ProcCardsOn() or ns.MissCardsOn()) then
        -- Use the widest time format so crossing an hour cannot change scale mid-fight.
        ts = math.min(ts, 2 * (ns.SideCardInset() - 4) / timer.maxWidth)
        if a == timer then scale = math.min(scale, ts) end
    end
    -- The reminder column is on the other side of the banner. Use the same
    -- available banner width in each neighbour's share of the centre stack.
    local bannerHalf = half
    if oh > 0 and S.class == "SHAMAN" and ns.ShamanColumnWidth then
        local column = ns.ShamanColumnWidth()
        if column then bannerHalf = math.min(half, width / 2 - column - 24) end
    end
    local oscale = oh > 0 and math.min(ns.ElementScale(opener.scaleKey), 2 * bannerHalf / opener.w) or 0
    if ch * cs + th * ts + oh * oscale > room then
        -- Share unused space once. Two large neighbours must never both
        -- spend the space saved by a third, smaller one.
        local shared = room / total
        if cs < shared then room, total = room - ch * cs, total - ch end
        if ts < shared then room, total = room - th * ts, total - th end
        if oscale < shared then room, total = room - oh * oscale, total - oh end
        scale = math.min(scale, math.max(0.5, room / total))
    end
    if a == opener and th > 0 then
        scale = math.min(scale, math.max(0.5, (ns.DEFAULTS.combatTimerY - ts * th / 2 - 8) / opener.h))
    end
    return math.min(scale, math.max(0.5, 2 * (a == opener and bannerHalf or half) / a.w))
end

function S.WarnStackWidth()
    local ws = S.warnStack
    local w = ws and ws.maxWidth
    return (type(w) == "number" and w > 176) and w or 176
end

function S.HintExtra()
    -- Leave room for a third row when a missing seal takes the first.
    return S.class == "PALADIN" and ns.db and ns.db.sealChip ~= true and S.HINT.SEAL_EXTRA or 0
end

function S.WarnColumnUnits()
    local ws = S.warnStack
    local extra = (ws and ws.activeCount) or 0
    local db = ns.db or {}
    local mana = S.anchors.raidMana
    if mana and mana.enabled and mana.enabled() and ns.LayoutAuto("raidManaX", "raidManaY", mana.key) then
        extra = extra + 1
    end
    if S.class == "HUNTER" and db.combatWarnings ~= false and db.hunterPetLow ~= false then
        extra = extra + 1
    end
    if extra < 1 then extra = 1 end
    local hint = S.anchors.specHint
    return (hint and hint.h or 80) + extra * (S.WARN_STEP or 28)
end

-- Upper screen-Y ceiling for the automatic right warning column. Only constrains
-- against PullLight when PullLight is actually positioned over the right column.
function S.WarnCeiling()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if not (Plain(height) and type(height) == "number" and height >= 320) then return nil end
    local ceilY = height / 2 - 12
    local top = S.AutoTop(height)
    local db = ns.db
    if Plain(width) and type(width) == "number" and width >= 480 and top then
        local toolbar = (db and db.largeText) and 384 or 360
        if 221 * ns.GlobalScale() < toolbar then ceilY = math.min(ceilY, top) end
    end
    -- Keep the automatic right warning column below the standard right-side nameplate card corridor.
    if db and (db.pos == nil or db.pos == "right") and (tonumber(db.ox) or 0) == 0
        and (ns.ProcCardsOn() or ns.MissCardsOn()) then
        local cardScale = ns.ElementScale("scale")
        ceilY = math.min(ceilY, 120 - 32 * cardScale - 8)
    end
    local light = S.anchors.pullLight
    if light and db and db.pullLight ~= "off" and ns.LayoutAuto("pullLightX", "pullLightY", light.key) then
        local plScale = S.AnchorScale(light)
        local plX, plY = AnchorPlace(light)
        local plW, plH = light.w, light.h
        if light.dockSize then
            local okS, sw, sh = pcall(light.dockSize)
            if okS and Plain(sw) and type(sw) == "number" and sw > 0 then plW = sw end
            if okS and Plain(sh) and type(sh) == "number" and sh > 0 then plH = sh end
        end
        local extraR = light.captionExtra and light.captionExtra() or 0
        local plRight = (plX + plW / 2 + extraR) * plScale
        if plRight > 221 * ns.GlobalScale() - 4 then
            local plTop = (plY + plH / 2) * plScale
            local lampBot = (plY - plH / 2 - 36) * plScale
            if db.pullStyle == "list" then
                local maxH = (ns.PullLight and ns.PullLight.maxListHeight) or 250
                local listBot = plTop - maxH * 0.5 * plScale
                local lampRight = (plX + math.max(plW, 72) / 2) * plScale
                local obsBot = lampRight > 221 * ns.GlobalScale() - 4 and math.min(listBot, lampBot) or listBot
                ceilY = math.min(ceilY, obsBot - 8)
            else
                ceilY = math.min(ceilY, lampBot - 8)
            end
        end
    end
    return ceilY
end

function S.WarnColumnTop(light)
    local db = ns.db
    local hint = S.anchors.specHint
    if not (db and db.layoutV3 and hint and ns.LayoutAuto("specHintX", "specHintY", hint.key)) then return nil end
    local plScale = S.AnchorScale(light)
    local plX = AnchorPlace(light)
    local plW = light.w
    if light.dockSize then
        local okS, sw = pcall(light.dockSize)
        if okS and Plain(sw) and type(sw) == "number" and sw > 0 then plW = sw end
    end
    local extraR = light.captionExtra and light.captionExtra() or 0
    if (plX + plW / 2 + extraR) * plScale <= 221 * ns.GlobalScale() - 4 then return nil end
    local scale = S.AnchorScale(hint)
    local _, hy = AnchorPlace(hint)
    return (hy + S.WarnColumnUnits() - hint.h / 2) * scale
end

local function FitWarning(a, scale)
    local db = ns.db
    if not (db and db.layoutV3) then return scale end
    local hint = S.anchors.specHint
    if not (hint and ns.LayoutAuto("specHintX", "specHintY", hint.key)) then return scale end
    if a.key == "raidMana" and not ns.LayoutAuto("raidManaX", "raidManaY", a.key) then return scale end
    local width = UIParent:GetWidth()
    local maxW = S.WarnStackWidth()
    if Plain(width) and type(width) == "number" and width >= 480 then
        local availW = width / 2 - 4 - 221 * ns.GlobalScale()
        scale = math.min(scale, math.max(0.5, availW / (maxW + 1)))
    end
    local ceilY = S.WarnCeiling()
    if ceilY then
        -- Add 1 unit to cover math.ceil rounding of specHint's saved Y.
        scale = math.min(scale, math.max(0.5, (ceilY + 207) / (S.WarnColumnUnits() + S.HintExtra() + 1)))
    end
    return scale
end

function S.AnchorScale(a)
    if a and a.scaleKey then
        local scale = a.scaleKey == "warningScale" and ns.WarningScale() or ns.ElementScale(a.scaleKey)
        if centreFrames[a.key] then scale = FitCentre(a, scale)
        elseif a.FitScale and ns.LayoutAuto(a.key .. "X", a.key .. "Y", a.key) then scale = a.FitScale(scale)
        elseif a.key == "specHint" or a.key == "raidMana" then scale = FitWarning(a, scale) end
        return a.scaleCap and math.min(scale, a.scaleCap) or scale
    end
    return ns.TwistScale()
end

local function FitMover(a)
    if not a.mover then return end
    -- A main anchor can reserve transparent space opposite a spell. Keep side groups clickable there.
    local m, f = a.mover, a.moverTarget or a.frame
    m:ClearAllPoints()
    if a.rightExtra and a.rightExtra > 0 then
        m:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        m:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", a.rightExtra, 0)
    else
        m:SetAllPoints(f)
    end
end

function S.PlaceAnchor(a)
    local f = a.frame
    if not (f and ns.db) then return end
    -- A frame may hold the game's aura containers (a bear's Lacerate): nothing is moved in a fight; it
    -- is placed as the fight ends. An anchor that holds none (a.free: the warnings') is placed at once, so a
    -- first warning in a fight stands where it should.
    if Locked() and not a.free then a.pending = true; return end
    -- A paused spec has no visible main row. Reflowing its prepared frames now
    -- would stack every hybrid tile at zero drop until the end of the next fight.
    if a._appliedScale and not ns.ClassDisplaysOn() then
        -- Warnings Only still allows moving individual warning chips.
        local chip = a.chipClass and (not ns.ClassDisplaysEnabled()
            or ns.LayoutAuto(a.key .. "X", a.key .. "Y", a.key))
        if MainClassOf(a) or a.relClass or a.side or chip then a.pending = true; return end
    end
    -- A frame of the addon's own; still, nothing is moved in a fight that need not be.
    local scale = S.AnchorScale(a)
    a._appliedScale = scale
    f:SetScale(scale)
    f:ClearAllPoints()
    local mc = MainClassOf(a)
    if mc then S.AdoptMain(mc) elseif a.relClass then S.AdoptMain(a.relClass) end
    local x, y, drop = AnchorPlace(a)
    if a.key == "specHint" then a._appliedX = x end
    if a.key == "endgameProc" and ns.ClassDisplaysOn() then
        a._classClearance = UntouchedPos("endgameProcX", "endgameProcY", a.key) and (y - a.h / 2) * scale or nil
    end
    f:SetPoint("CENTER", UIParent, "CENTER", ns.TwistUnits(x), ns.TwistUnits(y) - drop)
    a.pending = false
    if a.mover then
        a.mover:SetScale(scale)
        FitMover(a)
    end
    if a.OnMove then
        local ok, err = pcall(a.OnMove)
        if not ok then Fail(a.module or { key = "anchor" }, err) end
    end
end

local MOVER_EDGE = ns.UI.MOVER_EDGE
-- Where an anchor's own content stands beyond its frame, for its name's tab, until its module says so
-- itself (a.over, a.under, a.tabSide; the Protection taunt tile says its TAUNT's room itself, Prot.lua): the shield
-- tile under the paladin's holy row, which is no mover, so its name hangs at its foot.
S.MOVER_TABS = {
    protShield = { side = "below" },
}
-- A class's place drawn anew, the paladin's twist tile and holy row with it.
function S.MoveMains(class)
    S.PlaceMains(class)
    if class == "PALADIN" then
        if ns.Twist and ns.Twist.Apply then pcall(ns.Twist.Apply) end
        if ns.Hammer and ns.Hammer.Update then pcall(ns.Hammer.Update) end
    end
end
-- Draws the frame others hang on where it belongs together with them.
function S.PlaceRoot(name)
    local class, a, item = S.DockClass(name), S.anchors[name], ns.UI.Unlock.items[name]
    if not class then
        if a and a.frame then S.PlaceAnchor(a) elseif item and item.place then pcall(item.place) end
        return
    end
    if class ~= S.class then return end
    local x, y = S.MainPlace(class)
    if S.drawnAt ~= x .. "/" .. y then S.MoveMains(class) end
end
-- Reuse the editor's exact edges for docked groups after a resize, including
-- a fresh login where no drag handles or lazy frames have been created yet.
function S.DockExtra(a) return (a.captionExtra and a.captionExtra() or a.rightExtra or 0) * S.AnchorScale(a) end
function S.DockFoot(a) return a.key == "pullLight" and a.under() * S.AnchorScale(a) or 0 end   -- the lines under the lamp
function S.DockItem(key)
    local a = S.anchors[key]
    if key == "@twist" then return ns.sealClass and ns.Twist.DockItem() or nil end
    if not a then return end
    local function ExtraRight() return S.DockExtra(a) end
    -- Beside these of a paladin's tiles stand the seal and Vengeance (Twist.lua, T.Beside). The others have their own in their frame.
    local flanked = key == "retShockTile" or key == "abilityCardTile"
    local function Sides()
        if not ns.sealClass then return 0, 0, 0 end
        local left, right, top = ns.Twist.Beside(key)
        local scale = S.AnchorScale(a)
        return left * scale, right * scale, top * scale
    end
    -- Its width with what is drawn at the right of it, its height and its scale.
    local function Measure()
        local f, scale = a.frame, S.AnchorScale(a)
        local okW, w, okH, h
        if f then
            okW, w = pcall(f.GetWidth, f)
            okH, h = pcall(f.GetHeight, f)
        end
        local dw, dh = a.w, a.h
        if a.dockSize then
            local okS, sw, sh = pcall(a.dockSize)
            if okS and Plain(sw) and type(sw) == "number" and sw > 0 then dw = sw end
            if okS and Plain(sh) and type(sh) == "number" and sh > 0 then dh = sh end
        end
        w = ((okW and Plain(w) and type(w) == "number" and w > 0) and w or dw) * scale
        h = ((okH and Plain(h) and type(h) == "number" and h > 0) and h or dh) * scale
        return w, h, scale
    end
    local function Size()
        local w, h, scale = Measure()
        local left, right, top = 0, ExtraRight(), 0
        if flanked then left, right, top = Sides() end
        return w + left + right, h + top, scale
    end
    -- The frame alone, as its name goes by it, and all that stands there.
    local function FrameRect()
        local w, h, scale = Measure()
        local x, y, drop = AnchorPlace(a)
        local cx, cy = ns.TwistUnits(x) * scale, (ns.TwistUnits(y) - drop) * scale
        return cx - w / 2, cy - h / 2, cx + w / 2 + ExtraRight(), cy + h / 2, scale
    end
    local function Rect()
        local x0, y0, x1, y1, scale = FrameRect()
        if not flanked then return x0, y0, x1, y1, scale end
        local left, right, top = Sides()
        return x0 - left, y0, x1 + right, y1 + top, scale
    end
    local function SaveScreenPos(sx, sy, skipPropagate, dragged)
        local scale, refit
        if a.OnPin then scale, refit = a.OnPin(sx, sy, dragged) end
        scale = scale or DetachedScale(a, sx, sy) or S.AnchorScale(a)
        if not (type(scale) == "number" and scale > 0) then scale = 1 end
        local x, y = ns.TwistSaved(sx, scale), ns.TwistSaved(sy, scale)
        local mc = MainClassOf(a)
        if mc then
            local kx, ky = S.MainKeys(mc)
            ns.SetOption(kx, x)
            ns.SetOption(ky, y + S.PlaceDrop(a) * ns.TWIST_BASE)
        elseif a.relClass then
            local mx, my = S.RelativeOrigin(a, S.MainPlace(a.relClass))
            ns.SetOption(a.key .. "DX", x - mx)
            ns.SetOption(a.key .. "DY", y - my)
        else
            ns.SetOption(a.key .. "X", x)
            ns.SetOption(a.key .. "Y", y)
            if a.chipOwnerKey and ns.db and type(ns.db.chipAutoDrop) == "table" then
                ns.db.chipAutoDrop[a.key] = nil
            end
        end
        if refit then refit() elseif mc then S.MoveMains(mc) else S.PlaceAnchor(a) end
        if not skipPropagate then pcall(ns.UI.Unlock.PropagateDocks, a.key) end
        if ns.unlocked then pcall(ns.UI.LayMoverTabs) end
    end
    local function GetScreenPos()
        local scale = S.AnchorScale(a)
        local x, y, drop = AnchorPlace(a)
        return math.floor(ns.TwistUnits(x) * scale + 0.5), math.floor((ns.TwistUnits(y) - drop) * scale + 0.5)
    end
    local function ResetPos()
        local mc = MainClassOf(a)
        if mc then
            local kx, ky = S.MainKeys(mc)
            ns.SetOption(kx, ns.FreshOf(kx))
            ns.SetOption(ky, ns.FreshOf(ky))
        elseif a.relClass then
            ns.SetOption(a.key .. "DX", ns.FreshOf(a.key .. "DX"))
            ns.SetOption(a.key .. "DY", ns.FreshOf(a.key .. "DY"))
        else
            ns.SetOption(a.key .. "X", ns.FreshOf(a.key .. "X"))
            ns.SetOption(a.key .. "Y", ns.FreshOf(a.key .. "Y"))
            if a.side and a.linkKey then
                ns.SetOption(a.linkKey, ns.FreshOf(a.linkKey))
            end
            if a.key == "consumables" then
                ns.SetOption("consumablesWrap", ns.FreshOf("consumablesWrap"))
            end
            if a.chipOwnerKey and ns.db and type(ns.db.chipAutoDrop) == "table" then
                ns.db.chipAutoDrop[a.key] = nil
            end
        end
        local sk = a.scaleKey or "twistScale"
        ns.SetOption(sk, ns.FreshOf(sk))
        if mc then
            S.MoveMains(mc)
            S.OnOption(sk)
        else
            S.OnOption()
        end
    end
    return {
        key = key, frame = a.frame, scaleKey = a.scaleKey or "twistScale",
        getScale = function() return S.AnchorScale(a) end,
        getRect = Rect, frameRect = FrameRect, getSize = Size, extraRight = ExtraRight, sides = flanked and Sides or nil, foot = function() return S.DockFoot(a) end,
        getScreenPos = GetScreenPos, setScreenPos = SaveScreenPos,
        resetPos = ResetPos,
        onParentMove = a.OnDockParent,
    }
end

local function Mover(a)
    local f = S.AnchorFrame(a)
    local m = CreateFrame("Frame", nil, UIParent)
    m:SetFrameStrata("DIALOG")
    m:SetAllPoints(a.moverTarget or f)
    m:SetMovable(true)
    m:EnableMouse(true)
    m:RegisterForDrag("LeftButton")
    local caption = a.label or (a.key == "specHint" and ns.L and ns.L.SPEC_HINT_ANCHOR) or a.key
    -- The unlock look of every mover (UI.MoverChrome): the name in a tab over the frame's top left,
    -- under it where another mover stands there (UI.LayMoverTabs). Its place read from the anchor's own numbers (what
    -- S.PlaceAnchor sets), in UIParent's units from its middle; the client's measure of a frame need not be ready.
    local item = S.DockItem(a.key)
    local SaveScreenPos = item.setScreenPos
    -- What a tile keeps over its frame (its tab clears it): a.over where the module names it (a label, a strip), else
    -- S.MOVER_TABS' word for it, else for a class's tiles the highlight's room over its fields.
    local known = S.MOVER_TABS[a.key] or {}
    local function Over()
        local v = a.over
        if v == nil then v = known.over end
        if v ~= nil then
            if type(v) == "function" then
                local ok, got = pcall(v)
                v = ok and got or 0
            end
            return tonumber(v) or 0
        end
        if not (MainClassOf(a) or a.relClass or a.side) then return 0 end
        local _, up = S.GlowRoom(S.TILE.ICON_W, S.TILE.H)
        return up
    end
    local function Under()
        local v = a.under
        if v == nil then v = known.under end
        if v == nil and (MainClassOf(a) or a.relClass or a.side) then
            local _, glow = S.GlowRoom(S.TILE.ICON_W, S.TILE.H)
            return math.max(glow or 0, a.attachedDepth and a.attachedDepth() or 0)
        end
        if type(v) == "function" then
            local ok, got = pcall(v)
            v = ok and got or 0
        end
        return tonumber(v) or 0
    end
    local function Side()
        local v = a.sideOver
        if v == nil then v = known.sideOver end
        if v == nil and (MainClassOf(a) or a.relClass or a.side) then
            local side = S.GlowRoom(S.TILE.ICON_W, S.TILE.H)
            return side or 0
        end
        if type(v) == "function" then
            local ok, got = pcall(v)
            v = ok and got or 0
        end
        return tonumber(v) or 0
    end
    local chrome = ns.UI.MoverChrome(m, { label = caption, color = MOVER_EDGE, px = 1, rect = item.frameRect, over = Over,
        under = Under, side = Side, tabSide = a.tabSide or known.side })
    m.bg, m.edges, m.label, m.moverChrome = chrome.bg, chrome.edges, chrome.label, chrome
    item.label, item.mover = caption, m
    ns.UI.Unlock.Register(item)
    local dragging = false
    m:SetScript("OnMouseDown", function()
        ns.UI.Unlock.Select(a.key)
    end)
    m:SetScript("OnDragStart", function()
        -- The frame moves; the mover follows it (SetAllPoints). Never start a drag in combat.
        if Locked() then return end
        dragging = true
        f:SetMovable(true)
        if f.StartMoving then f:StartMoving() end
        ns.UI.Unlock.BeginDrag(a.key)
    end)
    m:SetScript("OnHide", function()
        local was = dragging
        dragging = false
        if was then
            if S.Movable(f) and f.StopMovingOrSizing then f:StopMovingOrSizing() end
            ns.UI.Unlock.EndDrag(true)
            if Locked() then a.pending = true else S.PlaceAnchor(a) end
        end
    end)
    m:SetScript("OnDragStop", function()
        local was = dragging
        dragging = false
        if not was or Locked() then
            if was and S.Movable(f) and f.StopMovingOrSizing then f:StopMovingOrSizing() end
            ns.UI.Unlock.EndDrag(true)
            if was and Locked() then a.pending = true end
            return
        end
        if f.StopMovingOrSizing then f:StopMovingOrSizing() end
        local snappedX, snappedY
        snappedX, snappedY = ns.UI.Unlock.EndDrag(false)
        if Plain(snappedX) and Plain(snappedY) and type(snappedX) == "number" and type(snappedY) == "number" then
            SaveScreenPos(snappedX, snappedY, false, true)
            ns.UI.Unlock.RefreshToolbar()
            return
        end
        local scale = f:GetScale() or 1
        local cx, cy = f:GetCenter()
        local ux, uy = UIParent:GetCenter()
        if Plain(scale) and Plain(cx) and Plain(cy) and Plain(ux) and Plain(uy)
            and type(scale) == "number" and scale > 0 and type(cx) == "number" and type(ux) == "number" then
            SaveScreenPos(cx * scale - ux, cy * scale - uy, false, true)
        else
            local mc = MainClassOf(a)
            if mc then S.PlaceMains(mc) else S.PlaceAnchor(a) end
            pcall(ns.UI.LayMoverTabs)
        end
        ns.UI.Unlock.RefreshToolbar()
    end)
    m:Hide()
    a.mover = m
    return m
end

-- Which anchors may be dragged now: those a module of the player's class shows (a.shown, set by the
-- module where its frame is meant to show at all).
local PREVIEW_SECS = 6
local previewActive, previewToken, previewUntil, previewGuard = {}, 0, 0, nil

-- Lift anchor content above HIGH windows (Intro, Options) during out-of-combat preview ("TOOLTIP")
-- and unlock ("DIALOG", keeping movers above their frame), restoring the anchor's resting strata afterwards.
local function LiftAnchorStrata(a, strata)
    local f = a and a.frame
    if not (f and f.SetFrameStrata) or Locked() then return end
    if a._restStrata == nil then
        local cur = f.GetFrameStrata and f:GetFrameStrata() or "MEDIUM"
        a._restStrata = (cur == "DIALOG" or cur == "TOOLTIP") and "MEDIUM" or cur
    end
    a._pendingStrata = nil
    pcall(f.SetFrameStrata, f, strata)
end

local function RestoreAnchorStrata(a)
    local f = a and a.frame
    local rest = a and a._restStrata
    if not rest then return end
    if Locked() and (not f or not S.Movable(f)) then
        a._pendingStrata = true
        return
    end
    a._restStrata = nil
    a._pendingStrata = nil
    if f and f.SetFrameStrata then pcall(f.SetFrameStrata, f, rest) end
end

function S.RestorePendingStrata()
    if Locked() then return end
    for _, a in pairs(S.anchors) do
        if a._pendingStrata then RestoreAnchorStrata(a) end
    end
end

function S.HidePreview(keepUnlock)
    previewToken = previewToken + 1
    previewUntil = 0
    if previewGuard then
        previewGuard:SetScript("OnUpdate", nil)
        previewGuard:Hide()
    end
    local list = previewActive
    previewActive = {}
    for i = 1, #list do RestoreAnchorStrata(list[i]) end
    if keepUnlock or ns.unlocked then return end
    for i = 1, #list do
        local a = list[i]
        if a.OnUnlock then
            local ok, err = pcall(a.OnUnlock, false)
            if not ok then Fail(a.module or { key = "anchor" }, err) end
        end
    end
end

local function Filtered(a)
    return ((a.routine or a.key == "tankCDs" or a.key == "raidMana") and not ns.ClassDisplaysOn())
        or (a.chipClass and not ns.ClassDisplaysEnabled())
        or (a.key == "endgameProc" and not ns.GearTimersOn())
        or (ns.WarningsOnly() and (a.key == "pullOpener" or a.key == "realLoot"))
end

local previewPhase = { pullLight = "before", pullOpener = "before", realLoot = "after", lootFeed = "after" }
-- Show the selected phase at the real anchors for 6 s. Only an empty phase returns false: the
-- menu can give feedback there without mistaking a lockdown or unlocked frames for empty settings.
function S.Preview(phase)
    phase = phase or "combat"
    if Locked() or S.inCombat or ns.unlocked then return end
    S.HidePreview()
    local shown = {}
    local class = ClassNow()
    for _, a in pairs(S.anchors) do
        local mine = a.module == nil or ActiveFor(a.module, class)
        local owned = S.UnifiedCardOwns(a.key)
        local wantedNow = mine and not owned and not Filtered(a) and (previewPhase[a.key] or "combat") == phase
            and (a.enabled == nil or a.enabled())
            and (a.previewWanted == nil or a.previewWanted())
        if wantedNow and a.OnUnlock then
            S.PlaceAnchor(a)
            local ok, err = pcall(a.OnUnlock, true, true)
            if ok then
                LiftAnchorStrata(a, "TOOLTIP")
                shown[#shown + 1] = a
            else
                Fail(a.module or { key = "anchor" }, err)
                pcall(a.OnUnlock, false)
            end
        end
    end
    if phase == "combat" and ns.ClassDisplaysOn() and ns.RetShock and ns.RetShock.VengeanceWanted
        and ns.RetShock.VengeanceWanted() and ns.RetShock.SetUnlocked then
        pcall(ns.RetShock.SetUnlocked, true)
        shown[#shown + 1] = {
            OnUnlock = function(on)
                if not on and ns.RetShock and ns.RetShock.SetUnlocked then pcall(ns.RetShock.SetUnlocked, false) end
            end,
        }
    end
    if phase == "combat" and ns.ClassDisplaysOn() and ns.Mage and ns.Mage.ScorchTimerOn
        and ns.Mage.ScorchTimerOn() and ns.Mage.SetUnlocked then
        pcall(ns.Mage.SetUnlocked, true)
        shown[#shown + 1] = {
            OnUnlock = function(on)
                if not on and ns.Mage and ns.Mage.SetUnlocked then pcall(ns.Mage.SetUnlocked, false) end
            end,
        }
    end
    if #shown == 0 then return false end
    previewActive = shown
    previewToken = previewToken + 1
    local token = previewToken
    previewUntil = ns.Now() + PREVIEW_SECS
    if not previewGuard then
        previewGuard = CreateFrame("Frame", "HIVECombatSpecsPreview", UIParent)
    end
    previewGuard:Show()
    previewGuard:SetScript("OnUpdate", function()
        if Locked() or S.inCombat or ns.unlocked or ns.Now() >= previewUntil then
            S.HidePreview(ns.unlocked)
        end
    end)
    ns.After(PREVIEW_SECS, function()
        if token == previewToken then S.HidePreview() end
    end)
    return true
end

function S.PreviewObstacles()
    local boxes = {}
    local function addBox(l, b, r, t)
        if type(l) == "number" and type(b) == "number" and type(r) == "number" and type(t) == "number"
            and Plain(l) and Plain(b) and Plain(r) and Plain(t) and r > l and t > b then
            boxes[#boxes + 1] = { l, b, r, t }
        end
    end
    for i = 1, #previewActive do
        local a = previewActive[i]
        if a and a.key then
            local scale = S.AnchorScale(a)
            local x, y, drop = AnchorPlace(a)
            local cx, cy = ns.TwistUnits(x) * scale, (ns.TwistUnits(y) - drop) * scale
            local w, h = a.w or 120, a.h or 40
            if a.frame then
                local okW, fw = pcall(a.frame.GetWidth, a.frame)
                local okH, fh = pcall(a.frame.GetHeight, a.frame)
                if okW and Plain(fw) and type(fw) == "number" and fw > 0 then w = fw end
                if okH and Plain(fh) and type(fh) == "number" and fh > 0 then h = fh end
            end
            if a.key == "specHint" then
                local maxW = math.max(w, S.WarnStackWidth and S.WarnStackWidth() or 176, 176)
                local colH = math.max(h + S.HINT.GAP + S.HINT.H, S.WarnColumnUnits and S.WarnColumnUnits() or h)
                local l = cx - (w / 2) * scale
                local b = cy - (h / 2) * scale
                addBox(l, b, l + maxW * scale, b + colH * scale)
            else
                local over, under = 0, 0
                if a.over then
                    local okO, v = pcall(a.over)
                    if okO and Plain(v) and type(v) == "number" and v > 0 then over = v end
                end
                if a.under then
                    local okU, v = pcall(a.under)
                    if okU and Plain(v) and type(v) == "number" and v > 0 then under = v end
                end
                local extraR = 0
                if a.captionExtra then
                    local okE, v = pcall(a.captionExtra)
                    if okE and Plain(v) and type(v) == "number" and v > 0 then extraR = v end
                elseif type(a.rightExtra) == "number" and a.rightExtra > 0 then
                    extraR = a.rightExtra
                end
                addBox(cx - (w / 2) * scale, cy - (h / 2 + under) * scale, cx + (w / 2 + extraR) * scale, cy + (h / 2 + over) * scale)
            end
        end
    end
    local ux, uy
    if UIParent and UIParent.GetCenter then
        local okC, cx, cy = pcall(UIParent.GetCenter, UIParent)
        if okC then ux, uy = cx, cy end
    end
    if Plain(ux) and Plain(uy) and type(ux) == "number" and type(uy) == "number" then
        for _, name in ipairs({ "HIVECombatWindow", "HIVECombatIntro" }) do
            local win = _G[name]
            if win and win.IsShown and win.GetLeft then
                local okS, shown = pcall(win.IsShown, win)
                if okS and Plain(shown) and shown == true then
                    local okR, l, b, r, t = pcall(function() return win:GetLeft(), win:GetBottom(), win:GetRight(), win:GetTop() end)
                    if okR and Plain(l) and Plain(b) and Plain(r) and Plain(t)
                        and type(l) == "number" and type(b) == "number" and type(r) == "number" and type(t) == "number" then
                        addBox(l - ux, b - uy, r - ux, t - uy)
                    end
                end
            end
        end
    end
    return boxes
end

function S.SetUnlocked(unlock)
    S.HidePreview(unlock == true)
    local class = ClassNow()
    for _, a in pairs(S.anchors) do
        local mine = a.module == nil or ActiveFor(a.module, class)
        local owned = S.UnifiedCardOwns(a.key)
        local wantedNow = unlock and mine and not owned and not Filtered(a) and (a.enabled == nil or a.enabled())
        if wantedNow then
            local m = a.mover or Mover(a)
            S.PlaceAnchor(a)
            m:Show()
        elseif a.mover then
            a.mover:Hide()
        end
        if a.OnUnlock then
            local ok, err = pcall(a.OnUnlock, unlock and wantedNow)
            if not ok then Fail(a.module or { key = "anchor" }, err) end
        end
        if unlock and wantedNow then
            LiftAnchorStrata(a, "DIALOG")
            if a.mover and a.frame and a.mover.SetFrameLevel and a.frame.GetFrameLevel then
                local wantLvl = (a.frame:GetFrameLevel() or 0) + 20
                if (a.mover:GetFrameLevel() or 0) < wantLvl then a.mover:SetFrameLevel(wantLvl) end
            end
        else
            RestoreAnchorStrata(a)
        end
    end
    -- Every mover shown: each name's tab over its frame, or under it where another mover stands.
    -- Locked, whatever finds its own place goes by where the others stand now.
    if unlock then pcall(ns.UI.LayMoverTabs) elseif not Locked() then S._reflowViewport() end
end


-- ---------------------------------------------------------------------------------------------
-- Three notices at most. A missing seal goes first, blessing and aura can share one quiet row.
-- All other reminders keep their order and use their own width.
-- ---------------------------------------------------------------------------------------------
local UIK = ns.UI
local SIGNAL, NOTICE = UIK.SIGNAL, UIK.NOTICE
-- The warnings' colours as the modules that draw their own read them (CombatGuard, RaidAssist, Hunter, Prot): the
-- tokens (ink, miss, now), so that they look as the notices do.
local WARN_INK, WARN_EDGE, WARN_TEXT = S.INK, SIGNAL.miss.line, SIGNAL.miss.text
local GOLD_TEXT, GOLD_EDGE = SIGNAL.now.text, SIGNAL.now.line
--
local HINT_H, HINT_GAP, HINT_SIZE, SUB_SIZE = NOTICE.H, 4, NOTICE.WORD, NOTICE.SUB
S.WARN = { ink = WARN_INK, edge = WARN_EDGE, text = WARN_TEXT, gold = GOLD_TEXT, goldEdge = GOLD_EDGE }
S.HINT = { H = HINT_H, GAP = HINT_GAP, SIZE = HINT_SIZE, SUB = SUB_SIZE, MAX = 3,
    SEAL_EXTRA = UIK.NOTICE_SEAL.H - HINT_H }
-- Threat, a wrong shield or a missing seal can affect the very next hit.
-- Tracking, party buffs and refresh reminders can stay still.
S.HINT.URGENT = { protNoShield = true, warriorShield = true, protNoRF = true, cgPetTaunt = true, palSeal = true }

-- Zone D: 335/-150, unified Combat Warnings anchor for both S.Hint and
-- native CombatGuard buff alerts (NO AURA, NO RIGHTEOUS FURY and NO BLESSING share one consistent anchor and
-- one scale).
local hintAnchor = S.Anchor("specHint", ns.L and ns.L.SPEC_HINT_ANCHOR or "Warnings", 335, -150, 140, HINT_H * 3 + HINT_GAP * 2)
hintAnchor.free = true   -- plates of the addon's own, no container of the game's
hintAnchor.scaleKey = "warningScale"
hintAnchor.h = HINT_H * S.HINT.MAX + HINT_GAP * (S.HINT.MAX - 1)   -- three notices and their gaps
local hintMoveListeners = {}
function S.OnHintAnchorMove(fn)
    if type(fn) == "function" then hintMoveListeners[#hintMoveListeners + 1] = fn end
end
hintAnchor.OnMove = function()
    for i = 1, #hintMoveListeners do pcall(hintMoveListeners[i]) end
end
function S.HintAnchor() return hintAnchor end
local hints = { plates = {}, words = {}, byId = {}, shownA = {}, shownB = {} }
S._hints = hints

-- Unified self-collapsing vertical warning stack above specHint.TOPLEFT.
-- Chains native AuraContainer warnings ("missing" and "present") via Forever's FlowLayout
-- (AnchorUtil.lua:746: empty container = 1x1, 1 aura with elementHeight = STEP+1 = 29 -> 29 px)
-- so satisfied/absent alerts collapse to 0 px in combat with zero secret reads and zero gaps.
-- Curve-only leaves (Hunter PET LOW, unmoved RaidAssist raidMana) dock to S.WarnStackTop().
local warnStack = {
    root = nil,
    top = nil,
    nodes = {},
    ordered = {},
    activeCount = 0,
    pendingRelink = false,
    pendingPlace = false,
}
S.warnStack = warnStack
S.WARN_STEP = HINT_H + HINT_GAP

local function SortWarnNodes(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.key < b.key
end

local function RefreshWarnClips()
    for _, node in pairs(warnStack.nodes) do
        if node.active and node.mode == "missing" and node.clip
            and type(node.clip.SetClipsChildren) == "function" then
            pcall(node.clip.SetClipsChildren, node.clip, false)
            pcall(node.clip.SetClipsChildren, node.clip, true)
        end
    end
end

function S.PlaceWarnStack()
    if not warnStack.root then return end
    if Locked() then warnStack.pendingPlace = true; return end
    warnStack.pendingPlace = false
    local hintF = S.AnchorFrame(hintAnchor)
    local sc = (S.AnchorScale and S.AnchorScale(hintAnchor)) or ns.WarningScale()
    warnStack.root:SetScale(sc)
    warnStack.root:ClearAllPoints()
    if hintF then
        warnStack.root:SetPoint("TOPLEFT", hintF, "TOPLEFT", 0, 0)
    else
        warnStack.root:SetPoint("CENTER", UIParent, "CENTER", 335, -110)
    end
    RefreshWarnClips()
end
S.OnHintAnchorMove(S.PlaceWarnStack)

local function EnsureWarnStack()
    if warnStack.root and warnStack.top then return warnStack.root, warnStack.top end
    if Locked() then warnStack.pendingPlace = true; return nil, nil end
    local root = CreateFrame("Frame", "HIVECombatWarnStack", UIParent)
    root:SetFrameStrata("MEDIUM")
    root:SetSize(1, 1)
    root:Show()
    local top = CreateFrame("Frame", nil, root, "DisableUntrustedLayoutScriptsTemplate")
    top:SetSize(1, 1)
    top:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
    top:Show()
    warnStack.root, warnStack.top = root, top
    S.PlaceWarnStack()
    return root, top
end

function S.WarnStackRoot()
    local root = EnsureWarnStack()
    return root
end

function S.WarnStackTop()
    local _, top = EnsureWarnStack()
    return top
end

-- A missing aura has its own native clip. Only move our two anchor frames:
-- the clip and container follow dock together, and the next node follows out.
-- When beside the blessing, the aura costs no vertical space in the native stack.
-- A satisfied aura takes the separator with it, without reading any native sizes.
function S.BlessingDock(width)
    local plate = hints.blessing
    if not plate then return end
    local x = plate.hintWidth
    if hintAnchor.noticeRoom and x + width > hintAnchor.noticeRoom then return end
    if plate.SetJoinRight then plate:SetJoinRight(true) end
    return x, plate.hintY
end

local function DockAura(node)
    if not (node and node.active and node.side and node.dock and node.previous) then
        if hints.blessing and hints.blessing.SetJoinRight then hints.blessing:SetJoinRight(false) end
        return
    end
    local x, y = S.BlessingDock(node.side.width)
    local paired = x ~= nil
    if hints.blessing and hints.blessing.SetJoinRight then hints.blessing:SetJoinRight(paired) end
    -- On a narrow screen, or when the seal is the only hint, use the next free
    -- row below. A full hint column leaves the aura in the native column above.
    if not paired and (hints.seal or hints.blessing) and hints.shownCount < S.HINT.MAX then
        x, y = 0, -hints.shownCount * S.WARN_STEP - (hints.seal and S.HINT.SEAL_EXTRA or 0)
    end
    if node.dockX == x and node.dockY == y and node.docked then return end
    node.dockX, node.dockY, node.docked = x, y, true
    node.side.divider:SetShown(paired)
    node.dock:ClearAllPoints()
    node.out:ClearAllPoints()
    if x then
        node.dock:SetPoint("TOPLEFT", warnStack.root, "TOPLEFT", x, y - S.WARN_STEP)
        node.out:SetPoint("TOPLEFT", node.previous, "TOPLEFT", 0, 0)
    else
        node.dock:SetPoint("TOPLEFT", node.previous, "TOPLEFT", 0, 0)
        node.out:SetPoint("TOPLEFT", node.container, "BOTTOMRIGHT", -1, 0)
    end
end

function S.RelinkWarnStack()
    if Locked() then warnStack.pendingRelink = true; return end
    local root, top = EnsureWarnStack()
    if not (root and top) then warnStack.pendingRelink = true; return end
    warnStack.pendingRelink = false
    local list = warnStack.ordered
    local n = 0
    for _, node in pairs(warnStack.nodes) do
        n = n + 1
        list[n] = node
    end
    for i = n + 1, #list do list[i] = nil end
    if n > 1 then table.sort(list, SortWarnNodes) end

    local step = HINT_H + HINT_GAP
    local prev = root
    local activeN, maxW = 0, 176
    for i = 1, n do
        local node = list[i]
        if node.active and node.container then
            if not node.out then
                local out = CreateFrame("Frame", nil, root, "DisableUntrustedLayoutScriptsTemplate")
                out:SetSize(1, 1)
                out:Show()
                node.out = out
            end
            local ok = pcall(function()
                if node.mode == "missing" then
                    -- Empty (buff missing): c is 1x1 -> TOPLEFT=(X, Y+step+1), BOTTOMRIGHT=(X+1, Y+step) -> out=(X, Y+step), pill visible in clip.
                    -- Active (buff present): c is (W+pad)x(step+1) -> TOPLEFT=(X-W-pad+1, Y+step+1) (pill clipped), BOTTOMRIGHT=(X+1, Y) -> out=(X, Y).
                    if node.side then
                        if not node.dock then
                            node.dock = CreateFrame("Frame", nil, root, "DisableUntrustedLayoutScriptsTemplate")
                            node.dock:SetSize(1, 1)
                        end
                        node.previous, node.docked = prev, false
                        DockAura(node)
                    end
                    local origin = node.side and node.dock or prev
                    node.container:ClearAllPoints()
                    node.container:SetPoint("TOPRIGHT", origin, "TOPLEFT", 1, step + 1)
                    if node.clip then
                        node.clip:ClearAllPoints()
                        node.clip:SetPoint("BOTTOMLEFT", origin, "TOPLEFT", 0, HINT_GAP)
                        if type(node.clip.SetClipsChildren) == "function" then
                            node.clip:SetClipsChildren(false)
                            node.clip:SetClipsChildren(true)
                        end
                    end
                    if node.pill then
                        node.pill:ClearAllPoints()
                        node.pill:SetPoint("TOPLEFT", node.container, "TOPLEFT", 0, -1)
                    end
                    if not node.side then
                        node.out:ClearAllPoints()
                        node.out:SetPoint("TOPLEFT", node.container, "BOTTOMRIGHT", -1, 0)
                    end
                else
                    -- Empty (buff absent): c is 1x1, BOTTOM=(Y-1) -> TOP=Y -> out=(X, Y).
                    -- Active (buff present): c is Wx(step+1), BOTTOM=(Y-1) -> TOP=Y+step -> Notice [Y+4..Y+28], out=(X, Y+step).
                    local hostFrame = node.wrap or node.container
                    hostFrame:ClearAllPoints()
                    hostFrame:SetPoint("BOTTOMLEFT", prev, "TOPLEFT", 0, -1)
                    if node.wrap and node.container ~= node.wrap then
                        node.container:ClearAllPoints()
                        node.container:SetPoint("BOTTOMLEFT", node.wrap, "BOTTOMLEFT", 0, 0)
                    end
                    node.out:ClearAllPoints()
                    node.out:SetPoint("TOPLEFT", node.container, "TOPLEFT", 0, 0)
                end
            end)
            if ok then
                activeN = activeN + 1
                local src = node.clip or node.pill
                if src and src.GetWidth then
                    local okW, nw = pcall(src.GetWidth, src)
                    if okW and Plain(nw) and type(nw) == "number" and nw > maxW then maxW = nw end
                end
                prev = node.out
            end
        end
    end
    warnStack.activeCount = activeN
    warnStack.maxWidth = maxW
    pcall(function()
        top:ClearAllPoints()
        top:SetPoint("TOPLEFT", prev, "TOPLEFT", 0, 0)
    end)
    S.SyncWarnBudget()
end

function S.SyncWarnBudget()
    if Locked() or warnStack._reflowing or not (ns.db and ns.db.layoutV3) then return end
    local wantScale = hintAnchor and S.AnchorScale(hintAnchor)
    local sig = tostring(S.WarnColumnUnits()) .. ":" .. tostring(S.WarnStackWidth())
    local scaleDiff = hintAnchor and hintAnchor.frame and hintAnchor._appliedScale ~= wantScale
    if warnStack._budgetSig == sig and not scaleDiff then return end
    warnStack._budgetSig = sig
    warnStack._reflowing = true
    pcall(function()
        if hintAnchor and hintAnchor.frame and ns.LayoutAuto("specHintX", "specHintY", hintAnchor.key) then
            S.PlaceAnchor(hintAnchor)
        end
        local mana = S.anchors.raidMana
        if mana and mana.frame and ns.LayoutAuto("raidManaX", "raidManaY", mana.key) then
            S.PlaceAnchor(mana)
        end
        local light = S.anchors.pullLight
        if light and light.frame and ns.db.pullStyle == "list"
            and ns.LayoutAuto("pullLightX", "pullLightY", light.key) then
            S.PlaceAnchor(light)
        end
    end)
    warnStack._reflowing = false
end

function S.RegisterWarnNode(key, spec)
    if type(key) ~= "string" or type(spec) ~= "table" then return end
    local existing = warnStack.nodes[key]
    local node = existing or { key = key }
    node.order = tonumber(spec.order) or 50
    node.mode = spec.mode == "present" and "present" or "missing"
    node.container = spec.container
    node.clip = spec.clip
    node.pill = spec.pill
    node.wrap = spec.wrap
    node.side = spec.side
    node.active = spec.active ~= false
    warnStack.nodes[key] = node
    if not spec.deferRelink then S.RelinkWarnStack() end
end

function S.SetWarnNodeActive(key, active, deferRelink)
    local node = warnStack.nodes[key]
    if not node then return end
    local want = active == true
    if node.active == want then return end
    node.active = want
    if not deferRelink then S.RelinkWarnStack() end
end

function S.UnregisterWarnNode(key, deferRelink)
    if not warnStack.nodes[key] then return end
    warnStack.nodes[key] = nil
    if not deferRelink then S.RelinkWarnStack() end
end

-- Icons the game would not hand over (/hc check, "icons"): what was asked for, why, how often. A missing icon is drawn as
-- none, never as a stand-in: better no icon than a wrong one.
S.iconMisses = {}
local function IconMiss(spec, why)
    local key = type(spec) == "table" and ("item:" .. tostring(spec.item)) or tostring(spec)
    local e = S.iconMisses[key]
    if not e then
        local n = 0
        for _ in pairs(S.iconMisses) do n = n + 1 end
        if n >= 12 then return end   -- a report, not a log
        e = { n = 0 }
        S.iconMisses[key] = e
    end
    e.n, e.why = e.n + 1, why
end
S.IconMiss = IconMiss

-- An item's icon (weapon oils and stones, which have no spell of their own with a real icon: Brilliant Wizard Oil's
-- 25122 carries Forever's placeholder TEMP, SpellMisc build 1.60.1.70959), as RaidAssist.lua and Extra.lua read it.
local function ItemTexture(itemID)
    if type(itemID) ~= "number" then return nil, "noId" end
    local api = C_Item and C_Item.GetItemIconByID
    local get = type(api) == "function" and api or _G.GetItemIcon
    if type(get) ~= "function" then return nil, "noApi" end
    local ok, tex = pcall(get, itemID)
    if ok and tex ~= nil and Plain(tex) then return tex end
    return nil, ok and "noTexture" or "error"
end
S.ItemTexture = ItemTexture

-- Resolves a real WoW runtime texture for a spell ID, an S.RANKS key, { item = itemID } or { tex = fileID };
-- never returns a placeholder. What cannot be resolved is noted for /hc check (S.iconMisses) and drawn as no icon.
---@secret-guard v accessible
local function PlainTex(v)
    return v ~= nil and Plain(v) and (type(v) == "number" or (type(v) == "string" and v ~= ""))
end

local function SpellTexture(spec)
    if spec == nil then return nil end
    if type(spec) == "table" then
        if spec.item ~= nil then
            local tex, why = ItemTexture(spec.item)
            if tex then return tex end
            if PlainTex(spec.tex) then return spec.tex end
            IconMiss(spec, why)
            return nil
        end
        if PlainTex(spec.tex) then return spec.tex end
        IconMiss(spec, "noId")
        return nil
    end
    local id = spec
    if type(spec) == "string" then
        local list = S.RANKS and S.RANKS[spec]
        id = (S.Rank and S.Rank(spec)) or (list and list[1]) or nil
    end
    if type(id) ~= "number" then IconMiss(spec, "noId"); return nil end
    local get = C_Spell and C_Spell.GetSpellTexture
    if type(get) ~= "function" then IconMiss(spec, "noApi"); return nil end
    local ok, tex = pcall(get, id)
    if ok and tex ~= nil and Plain(tex) then return tex end
    IconMiss(spec, ok and "noTexture" or "error")
    return nil
end
S.SpellTexture = SpellTexture

-- A chip of the kit's hollow plaques turned into the chip (UI.CHIP): the tone's line only as an edge of
-- two at the left, the icon 14 (an 18 chip; 12 in a 16 one) at 4, the word 12 after it, left-aligned. What a module
-- built as PlaqueFill(tag, PLAQUES.warn) + PlaqueText + S.DecoratePlaque looks so with no change of its own.
local function ChipLook(tag, word, tex, h, centered)
    local UI, K = ns.UI, S.Kit()
    local C = UI.CHIP
    local ic = math.max(8, math.min(C.ICON, h - 4))
    -- The edge on warnings only, the icon two further in without it (UI.IsWarning).
    local bare = not UI.IsWarning(UI.SIGNAL[rawget(tag, "hpTone")] or UI.SIGNAL.miss)
    local iconX = bare and C.ICON_X_BARE or C.ICON_X
    local icon = rawget(tag, "icon") or tag:CreateTexture(nil, "OVERLAY")
    icon:ClearAllPoints()
    icon:SetSize(ic, ic)
    icon:SetPoint("TOPLEFT", tag, "TOPLEFT", iconX, -math.floor((h - ic) / 2))
    icon:SetTexture(tex)
    icon:SetTexCoord(C.CROP, 1 - C.CROP, C.CROP, 1 - C.CROP)
    UI.Unsnap(icon)
    icon:Show()
    local sep = rawget(tag, "iconSep")
    if sep then sep:Hide() end
    local rim = rawget(tag, "hpRim")
    if rim then
        if rim.top then rim.top:Hide() end
        if rim.right then rim.right:Hide() end
        if rim.bottom then rim.bottom:Hide() end
        if rim.left and not rawget(tag, "hpChip") then
            local key, ink = rawget(tag, "hpPlaqueKey"), rawget(tag, "hpInk")
            if key and ink then
                key:Hide()
                local _, _, tail = UI.SignalStrip(tag, C, UI.INK_ALPHA.chip, false, ink, rim.left)
                tag.hpChipTail = tail
            else
                rim.left:SetWidth(C.EDGE)
            end
            rim.left:SetShown(not bare)
        end
    end
    tag.icon, tag.hpChip = icon, true
    if word then
        local x = iconX + ic + 3
        word:ClearAllPoints()
        local anchor = centered and "CENTER" or "LEFT"
        word:SetPoint(anchor, tag, anchor, centered and 0 or x, UI.FigureDrop(C.SIZE))
        if word.SetJustifyH then word:SetJustifyH(anchor) end
        local tw = tag.GetWidth and tag:GetWidth()
        word.hpSize = C.SIZE
        word.hpIconRoom = true
        if Plain(tw) and type(tw) == "number" and tw > x then
            word.hpRoom = math.max(16, tw - x - (centered and x or 4))
        end
        K.FitPlaque(word)
    end
    return true
end

-- A spell's icon on a plaque (NO REND, NO SLICE, RAKE, MARK, CHEETAH ON, BARRIER ...): on a hollow plaque the chip of
-- (ChipLook); on a filled one at its left with a black line beside it, the word moved over by as much.
-- Does nothing (no empty box, no placeholder) when the client has no texture for the spell.
function S.DecoratePlaque(tag, word, spec, centered)
    local tex = SpellTexture(spec)
    if not (tag and tex) then return false end
    local h = (tag.GetHeight and tag:GetHeight()) or 16
    if not (Plain(h) and type(h) == "number" and h >= 10) then h = 16 end
    if rawget(tag, "hpHollow") then return ChipLook(tag, word, tex, h, centered) end
    -- Main calls keep the same centre as an undecorated word. Leave room for the emblem on both sides.
    local ic = h - (centered and 4 or 2)
    local icon = rawget(tag, "icon") or tag:CreateTexture(nil, "OVERLAY")
    icon:ClearAllPoints()
    icon:SetSize(ic, ic)
    icon:SetPoint("TOPLEFT", tag, "TOPLEFT", 1, centered and -2 or -1)
    icon:SetTexture(tex)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:Show()
    local sep = rawget(tag, "iconSep") or tag:CreateTexture(nil, "OVERLAY")
    sep:ClearAllPoints()
    sep:SetPoint("TOPLEFT", tag, "TOPLEFT", ic + 1, -1)
    sep:SetPoint("BOTTOMLEFT", tag, "BOTTOMLEFT", ic + 1, 1)
    sep:SetWidth(1)
    sep:SetColorTexture(0, 0, 0, 1)
    sep:Show()
    tag.icon, tag.iconSep = icon, sep
    if word then
        local K = S.Kit()
        local drop = K.TEXT_DROP
        word:ClearAllPoints()
        word:SetPoint("CENTER", tag, "CENTER", centered and 0 or math.floor((ic + 2) / 2), drop)
        local room = rawget(word, "hpRoom")
        if type(room) ~= "number" then
            local tw = tag.GetWidth and tag:GetWidth()
            if type(tw) == "number" and tw > 6 then room = tw - 6 end
        end
        local size = rawget(word, "hpSize") or K.BADGE_SIZE
        if type(room) == "number" and not rawget(word, "hpIconRoom") then
            word.hpIconRoom = true
            word.hpIconTrim = centered and 2 * (ic + 1) or (ic + 2)
            word.hpSize = size
            word.hpRoom = math.max(16, room - word.hpIconTrim)
            K.FitPlaque(word)
        end
    end
    return true
end

-- A warning's signal: true a tip, a signal's name (UI.SIGNAL: now, miss, guard, amber, run)
-- itself; anything else a warning (miss).
local function HintTone(tone)
    if tone == true then return "now" end
    if type(tone) == "string" then
        local _, key = ns.UI.Tone(tone)
        if key then return key end
    end
    return "miss"
end

-- One notice of the column (UI.Notice), clickable where a hint asks for it.
-- Stacks top-down from TOPLEFT so native CombatGuard pills docking directly above TOPLEFT leave zero gap.
local function HintPlate(parent, index)
    local plate = ns.UI.Notice(parent, { button = true })
    plate:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -((index - 1) * (HINT_H + HINT_GAP)))
    plate:EnableMouse(false)
    if plate.RegisterForClicks then plate:RegisterForClicks("LeftButtonUp") end
    local hover = ns.UI.Fill(plate, "ARTWORK", ns.UI.COLOR.menuHover, 0.08, 2)
    hover:SetPoint("TOPLEFT", plate.ink, "TOPLEFT")
    hover:SetPoint("BOTTOMRIGHT", plate.ink, "BOTTOMRIGHT")
    hover:Hide()
    plate.hover = hover
    plate:SetScript("OnClick", function(self)
        if self.onClick and not ns.unlocked then pcall(self.onClick) end
    end)
    plate:SetScript("OnEnter", function(self)
        if not (self.onClick and not ns.unlocked) then return end
        hover:Show()
        if self.onTip then pcall(self.onTip, self) end
    end)
    plate:SetScript("OnLeave", function()
        hover:Hide()
        if GameTooltip then GameTooltip:Hide() end
    end)
    return plate
end

local hintList = {}
local function SortHints(a, b)
    if a.priority ~= b.priority then return a.priority > b.priority end
    if a.at ~= b.at then return a.at > b.at end
    return (a.order or 0) < (b.order or 0)
end

-- Only shrink the notice that would cross the right edge. Its anchor and the
-- native stack above it stay put, including when a new hint appears in combat.
local function FitHint(plate, i, w)
    local room = hintAnchor.noticeRoom
    local scale = room and math.min(1, room / w) or 1
    local y = -(i - 1) * S.WARN_STEP - (i > 1 and hints.seal and S.HINT.SEAL_EXTRA or 0)
    plate.hintWidth = w * scale
    if scale ~= rawget(plate, "hintScale") or y ~= rawget(plate, "hintY") then
        plate.hintScale, plate.hintY = scale, y
        plate:SetScale(scale)
        plate:ClearAllPoints()
        plate:SetPoint("TOPLEFT", hintAnchor.frame, "TOPLEFT", 0, y / scale)
    end
    return plate.hintWidth
end

S.OnHintAnchorMove(function()
    local a, width = hintAnchor, UIParent:GetWidth()
    a.noticeRoom = nil
    if ns.LayoutAuto("specHintX", "specHintY", a.key) and Plain(width) and type(width) == "number" and width >= 480 then
        a.noticeRoom = math.max(1, (width / 2 - 4) / a._appliedScale - ns.TwistUnits(a._appliedX) + a.w / 2)
    end
    for i, plate in ipairs(hints.plates) do FitHint(plate, i, plate:GetWidth()) end
    DockAura(warnStack.nodes.cg_paladinAura)
end)

local function Lay()
    local f = S.AnchorFrame(hintAnchor)
    local shown, widest = 0, 0
    local before = hints.shownIds or hints.shownA
    local now = (before == hints.shownA) and hints.shownB or hints.shownA
    for k in pairs(now) do now[k] = nil end
    local hintById = hints.byId
    for k in pairs(hintById) do hintById[k] = nil end
    -- The seal and blessing stay together, then newest first (ties by insertion order).
    hints.seal, hints.blessing = false, nil
    local n, lead = 0, nil
    -- The preview should show just one blessing, even with a live dungeon reminder.
    local sample = hints.words.__sample2 or hints.words.__sample
    for id, h in pairs(hints.words) do
        if not (id == "palBlessing" and sample and sample.word == h.word) then
            n = n + 1
            hintList[n] = h
            h.id = id
            if h.pair then lead = h end
            h.priority = id == "palSeal" and 2 or id == "palBlessing" and 1 or 0
            if h.word == "NO SEAL" then hints.seal = true end
        end
    end
    for i = n + 1, #hintList do hintList[i] = nil end
    if n > 1 then table.sort(hintList, SortHints) end
    -- Keep the two consumables in bar order within the places they won.
    -- A class warning can hide or restore the second one between bag updates.
    local solo
    if lead then
        local first, second
        for i = 1, n do
            if hintList[i] == lead then first = i end
            if hintList[i].id == lead.pair.partner then second = i end
        end
        if second and second < first then
            hintList[first], hintList[second] = hintList[second], lead
            second = first
        end
        if not second or second > S.HINT.MAX then solo = lead end
    end
    for i = 1, S.HINT.MAX do
        local h = hintList[i]
        local plate = hints.plates[i]
        if h then
            if not plate then plate = HintPlate(f, i); hints.plates[i] = plate end
            local sub = h == solo and h.pair.solo or h.sub
            local pw = plate:SetNotice(h.word, sub, HintTone(h.gold), SpellTexture(h.icon), S.HINT.URGENT[h.id])
            -- Dynamic width per warning: left-aligned, each bar sized cleanly
            -- to its own text + right padding so short alerts like NO AURA / NO BLESSING never carry empty space.
            plate:SetWidth(pw)
            widest = math.max(widest, FitHint(plate, i, pw))
            if plate.SetJoinRight then plate:SetJoinRight(false) end
            if h.word == "NO BLESSING" then hints.blessing = plate end
            local click = h.action and h.action.onClick or nil
            plate.onClick = click
            plate.onTip = h.action and h.action.onTip or nil
            plate:EnableMouse(click ~= nil and not ns.unlocked)
            if not click or ns.unlocked then plate.hover:Hide() end
            plate:Show()
            if not before[h.id] then
                ns.UI.Arrive(plate, nil, S.HINT.URGENT[h.id])
            elseif before[h.id] ~= i then
                ns.UI.StopArrival(plate)
            end
            now[h.id] = i
            hintById[h.id] = plate
            shown = shown + 1
        elseif plate then
            plate.onClick, plate.onTip = nil, nil
            plate:EnableMouse(false)
            plate.hover:Hide()
            plate:Hide()
        end
    end
    hints.shownIds, hints.width, hints.shownCount = now, widest, shown
    f:SetShown(shown > 0)
    DockAura(warnStack.nodes.cg_paladinAura)
    S.HintSampleWidth(widest)
end

-- Grow the editor outline only, preserving the left edge of the live notices.
function S.HintSampleWidth(width)
    if ns.unlocked and not Locked() then
        hintAnchor.rightExtra = math.max(0, width - hintAnchor.w, (hints.width or 0) - hintAnchor.w)
        FitMover(hintAnchor)
    end
end

-- The word that stands there as the example.
function S.HintExample()
    local sample = hints.words.__sample
    return sample and sample.word
end
function S.HintSampleRows()
    return hints.shownCount or 0, hints.seal and S.HINT.SEAL_EXTRA or 0
end

function S.RefreshFonts()
    if Locked() then return end
    for i = 0, S.HINT.MAX do
        local plate = i == 0 and hints.measure or hints.plates[i]
        if plate then
            if plate.text then ns.SetFont(plate.text, plate.layout.WORD, "") end
            if plate.layout.GAP then ns.SetFont(plate.prefix, plate.layout.WORD, "") end
            if plate.sub then ns.SetFont(plate.sub, SUB_SIZE, "") end
        end
    end
    if next(hints.words) then Lay() end
end

function S.HintPlate(id) return hints.byId[id] end

-- A warning: id keeps one per reason; word in capitals (English); sub a short grey line beside it;
-- tone its signal: true or "now" a tip (TRACK HUMANOIDS), "guard" a
-- resource, "amber" a situation, anything else a warning (miss); tone may also be
-- true, as now. seconds how long, nil until S.Unhint;
-- action optional { onClick = fn, onTip = fn } for clickable non-secure hints (e.g. C_Minimap.SetTracking);
-- icon optional spell ID or S.RANKS key resolved live via C_Spell.GetSpellTexture (never a placeholder).
-- The first of the two consumables can name its partner and supply a solo subtext if only one fits.
-- Hints follow their own switches (each module asks its own setting), as the twist tile's NO BLESSING; the
-- messages' switch is the cards'.
function S.Hint(id, word, sub, tone, seconds, action, icon, pair)
    if not ns.db then return end
    if ns.db.combatWarnings == false and id ~= "__sample" then return end
    local prev = hints.words[id]
    local same = prev and prev.word == word
    -- One count for every hint ever shown: a timer of a hint taken away and shown anew must not end the new one
    -- (else TRACK is gone a second after it comes back). Preserve original at/order when updating the same hint
    -- (e.g. ticking countdown subtext) so two warnings never swap rows or evict older alerts.
    hints.seq = (hints.seq or 0) + 1
    local h = prev or {}
    h.word, h.sub, h.gold, h.run = word, sub, tone, hints.seq
    if not same then h.at, h.order = ns.Now(), hints.seq end
    h.action, h.icon, h.pair = action, icon, pair
    hints.words[id] = h
    Lay()
    if seconds then
        local run = h.run
        ns.After(seconds, function()
            local now = hints.words[id]
            if now and now.run == run then hints.words[id] = nil; Lay() end
        end)
    end
end

function S.Unhint(id)
    if hints.words[id] then hints.words[id] = nil; Lay() end
end

function S.ClearLiveHints()
    local cleared = false
    for id in pairs(hints.words) do
        if id ~= "__sample" then hints.words[id] = nil; cleared = true end
    end
    if cleared then Lay() end
end

function S.Hinting(id) return hints.words[id] ~= nil end

-- A warning as a preview draws it (the class guide's scenes, Options.lua): the same notice, painted as Lay paints it,
-- on a parent of the caller's; no anchor, no timer, no click, nothing of the live warnings touched.
function S.SampleHint(parent, word, sub, tone, icon, reuse)
    local holder = reuse or CreateFrame("Frame", nil, parent)
    local plate = rawget(holder, "plate") or HintPlate(holder, 1)
    local pw = plate:SetNotice(word, sub, HintTone(tone), SpellTexture(icon))
    plate:SetWidth(pw)
    plate:EnableMouse(false)
    holder:SetSize(pw, plate.layout.H)
    holder.plate = plate
    return holder
end

-- The chips under a tile as a preview draws them (the class guide's scenes): what the game's own aura containers show
-- live (RAKE/RIP, MF/IS, COR/BOA/SL, NO REND, NO FLAME ...), here as the same chip (UI.Chip), side by side
-- with the tiles' gap. words: { { word, width, spellIcon, tone }, ... } (width: without the icon; the icon adds its
-- room, the word's own width at 12 is the least); no container, nothing read, nothing registered.
function S.SampleTags(parent, words, reuse)
    local UI = ns.UI
    local holder = reuse or CreateFrame("Frame", nil, parent)
    local chips = rawget(holder, "chips") or {}
    holder.chips = chips
    local C = UI.CHIP
    local gap, x = S.TILE.GAP, 0
    for i, def in ipairs(words) do
        local tex = def[3] ~= nil and SpellTexture(def[3]) or nil
        local chip = chips[i] or UI.Chip(holder, { tone = def[4] or "miss" })
        chips[i] = chip
        local natural = chip:SetChip(def[1], def[4] or "miss", tex)
        local w = math.max((def[2] or 36) + (tex and (C.TEXT_X - C.TEXT_BARE) or 0), natural)
        chip:SetWidth(w)
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", holder, "TOPLEFT", x, 0)
        chip:Show()
        x = x + w + (i < #words and gap or 0)
    end
    for i = #words + 1, #chips do chips[i]:Hide() end
    holder:SetSize(x, C.H)
    return holder
end

hintAnchor.enabled = function()
    if ns.db and ns.db.combatWarnings == false then return false end
    -- A shaman's class warnings stand in the reminders' column (Reminders.lua); only show this mover
    -- for Shaman when the optional Consumable Bar is enabled with warning pills active.
    local cls = ns.PlayerClass() or S.class
    if cls == "SHAMAN" then
        return ns.Consumables and ns.Consumables.Enabled() and ns.db.consumableWarnPills ~= false
    end
    if cls == "PALADIN" then return true end
    for _, m in ipairs(S.modules) do
        if m.hints and S.Active(m) then return true end
    end
    return false
end
-- One this character gets with the settings as they are: the spec's own, else one of the class's checks (CombatGuard.lua), else
-- what the consumables' bar asks for, else the trinket for riding, which every class can forget to change. That one keeps quiet
-- in a fight, and so in its preview, as food does. Word, icon, tone.
function hintAnchor.Pick(class, preview)
    local db = ns.db
    if class == "DRUID" and db.balanceNoMoonkin ~= false and S.Has("moonkinForm") then return "NO MOONKIN", 24858 end
    if class == "HUNTER" and S.Has("loneWolf") then
        if db.hunterPetOut ~= false then return "PET OUT", 883 end
    elseif class == "HUNTER" and db.hunterNoPet ~= false and ns.Hunter.CanHavePet() ~= false then return "NO PET", 883 end
    if class == "WARLOCK" and db.wlDemoNoPet ~= false and (S.Has("demonicBrand") or S.Has("demonicPact")) then return "NO PET", 688 end
    if class == "PALADIN" and db.protNoRF ~= false and S.Has("holyShield") and S.Knows("righteousFury") ~= false then return "NO RIGHTEOUS FURY", 25780 end
    if class == "PALADIN" and db.combatHint and not ns.PaladinHolyHealer() then return "NO BLESSING", 19740 end
    if class == "SHAMAN" and not hintAnchor.enabled() then return end
    local word, icon = ns.CombatGuard.Example(class)
    if word then return word, icon end
    word, icon = ns.Consumables.Example(preview)
    if word then return word, icon end
    if not preview and db.cgTrinketWarn ~= false then return "MOUNT TRINKET", { item = 11122 }, true end
end
function hintAnchor.previewWanted() return hintAnchor.Pick(ns.PlayerClass() or S.class, true) ~= nil end
function hints.Width(word, icon)
    if not hints.measure then hints.measure = ns.UI.Notice(UIParent, { pop = false }); hints.measure:Hide() end
    return hints.measure:SetNotice(word, nil, "miss", SpellTexture(icon))
end
-- How far its examples reach past it, whether or not they stand there now: what hangs beside it keeps clear of them.
function hintAnchor.captionExtra()
    local class, db = ns.PlayerClass() or S.class, ns.db
    local word, icon = hintAnchor.Pick(class)
    local width = word and hints.Width(word, icon) or 0
    if class == "PALADIN" and db.combatHint and (word == "NO RIGHTEOUS FURY" or word == "NO BLESSING") then
        -- The missing aura stands at the blessing's right.
        local aura, sign = ns.CombatGuard.Example(class)
        width = math.max(width, hints.Width("NO BLESSING", 19740) + (aura == "NO AURA" and hints.Width(aura, sign) or 0))
    end
    return math.max(0, width - hintAnchor.w)
end
hintAnchor.OnUnlock = function(on, preview)
    if on then
        local class = ns.PlayerClass() or S.class or "PALADIN"
        local word, icon, tone = hintAnchor.Pick(class, preview)
        hints.words.__sample = word and { word = word, at = 1e12, icon = icon, gold = tone } or nil
        if class == "PALADIN" and ns.db.combatHint and ns.PaladinSealUser()
            and not ns.SealChipOn() and not hints.words.palSeal then
            hints.words.__sampleSeal = { word = "NO SEAL", at = 1e12 + 1, icon = 20375 }
        else
            hints.words.__sampleSeal = nil
        end
        if word == "NO RIGHTEOUS FURY" and ns.db.combatHint then
            hints.words.__sample2 = { word = "NO BLESSING", at = 1e12 - 1, icon = 19740 }
        else
            hints.words.__sample2 = nil
        end
    else
        hints.words.__sample = nil
        hints.words.__sample2 = nil
        hints.words.__sampleSeal = nil
    end
    Lay()
    if ns.CombatGuard and ns.CombatGuard.SetUnlocked then pcall(ns.CombatGuard.SetUnlocked, on == true) end
    if not on then hintAnchor.rightExtra = nil end
end


-- ---------------------------------------------------------------------------------------------
-- Dynamic balanced side-tile docking & manual slot ordering.
-- Keeps auxiliary tiles balanced left/right (max 2 per side in "balanced" mode), lets players
-- pick Left / Right / Free (independent movable anchor in /hc unlock), and lets multi-slot
-- classes reorder their fields manually out of combat.
-- ---------------------------------------------------------------------------------------------
-- Unedited groups inherit the user's original setting. Only an explicit move in the
-- editor overrides it, even on an existing all-free profile. No migration of coordinates.
S.sideAnchors = {}
function S.SideDockMode(key)
    local db = ns.db
    local v = db and db.tileSideDock
    if key and db then
        local a = type(key) == "table" and key or S.anchors[key]
        local link = a and db[a.linkKey]
        if link == "free" then return "free" end
        if link == "main" and v == "free" then return "balanced" end
    end
    if v == "left" or v == "right" or v == "free" then return v end
    return "balanced"
end

-- What the setting moves now (Tile look page): this build's groups, but for those the player has put somewhere by hand.
function S.SideGroups()
    local out = {}
    for _, a in ipairs(S.sideAnchors) do
        local link = ns.db and ns.db[a.linkKey]
        if link ~= "free" and link ~= "main" and S.Active(a.module) and a.sideWanted() == true and not (a.noHost and a.noHost()) then
            out[#out + 1] = a.label
        end
    end
    return out
end

-- Half a card with a field beside it, including its glow clearance,
-- then the room around a single side field.
function S.SideRoom()
    return S.CARD.W / 2 + S.CARD.FIELD + math.max(0, S.CardRoom()) + S.GlowRoom(S.CARD.FIELD), S.GlowRoom(S.CARD.FIELD)
end

-- Give simultaneously available groups separate places even before the first
-- drag. Use fixed slots so talent changes never shift the other free group.
local secondSide = { mageScorchDock = true }
function S.SideAnchor(key, label, x, y, w, h, mod, enabledFn)
    local a = S.Anchor(key, label, x, y, w, h)
    a.module, a.routine, a.side, a.linkKey = mod, true, true, key .. "Link"
    ns.DEFAULTS[a.linkKey] = "auto"
    S.sideAnchors[#S.sideAnchors + 1] = a
    a.AutoPlace = function(defaultX)
        local base = ns.LayoutY(S.AnchorScale(a))
        if key == "holySpellsDock" then
            local _, _, lift = ns.Hammer.RowPlace(true)
            return 0, LayoutMainY("PALADIN") + lift + h / 2
        end
        if key == "retShockVeng" then return 120, base + h + S.MAIN_GAP end
        local reach, gap = S.SideRoom()
        local first = math.max(defaultX, reach + gap + w / 2)
        if secondSide[key] then first = first + S.CARD.FIELD + 2 * gap end
        return first, base
    end
    a.sideWanted = enabledFn or function() return true end
    a.enabled = function()
        return a.sideWanted() == true and (S.SideDockMode(a) == "free" or (a.noHost and a.noHost()) or false)
    end
    return a
end

-- Anchors a single side attachment (SPEAR, TRAP, NOVA, SNAP, SACRIFICE) according to tileSideDock.
-- Returns the effective dock mode so callers can track layout invalidation cleanly.
function S.AttachSide(child, host, gap, freeAnchor, yOff)
    local mode = S.SideDockMode(freeAnchor)
    if not (child and host) then return mode end
    if freeAnchor then freeAnchor.sideTarget = child end
    child:ClearAllPoints()
    if mode == "free" and freeAnchor then
        local holder = S.AnchorFrame(freeAnchor)
        child:SetPoint("CENTER", holder, "CENTER", 0, 0)
    elseif mode == "left" then
        child:SetPoint("RIGHT", host, "LEFT", -(gap or 6), yOff or 0)
    else
        child:SetPoint("LEFT", host, "RIGHT", gap or 6, yOff or 0)
    end
    return mode
end

S.TileOrders = {}
local tileOrderCache = {}
function S.RegisterTileOrder(def)
    if type(def) ~= "table" or not def.key then return end
    tileOrderCache[def.key] = nil
    for i = 1, #S.TileOrders do
        if S.TileOrders[i].key == def.key then S.TileOrders[i] = def; return end
    end
    S.TileOrders[#S.TileOrders + 1] = def
end

function S.TileOrder(groupKey, defaults)
    local saved = ns.db and type(ns.db.tileOrder) == "table" and ns.db.tileOrder[groupKey] or false
    local cached = tileOrderCache[groupKey]
    if cached and cached.saved == saved and cached.defaults == defaults then
        return cached.list
    end
    local out, seen = {}, {}
    local allowed = {}
    for i = 1, #defaults do allowed[defaults[i]] = true end
    if type(saved) == "table" then
        for i = 1, #saved do
            local k = saved[i]
            if allowed[k] and not seen[k] then
                seen[k] = true
                out[#out + 1] = k
            end
        end
    end
    for i = 1, #defaults do
        local k = defaults[i]
        if not seen[k] then
            seen[k] = true
            out[#out + 1] = k
        end
    end
    tileOrderCache[groupKey] = { saved = saved, defaults = defaults, list = out, sig = table.concat(out, ",") }
    return out
end

function S.TileOrderSig(groupKey, defaults)
    S.TileOrder(groupKey, defaults)
    return tileOrderCache[groupKey].sig
end

function S.SwapTileOrder(groupKey, defaults, i, j)
    if not ns.db then return end
    local cur = S.TileOrder(groupKey, defaults)
    if not (cur[i] and cur[j]) then return end
    local list = {}
    for k = 1, #cur do list[k] = cur[k] end
    list[i], list[j] = list[j], list[i]
    if type(ns.db.tileOrder) ~= "table" then ns.db.tileOrder = {} end
    ns.db.tileOrder[groupKey] = list
    tileOrderCache[groupKey] = nil
    S.OnOption()
end

function S.ResetTileOrder(groupKey)
    if not ns.db or type(ns.db.tileOrder) ~= "table" then return end
    ns.db.tileOrder[groupKey] = nil
    if not next(ns.db.tileOrder) then ns.db.tileOrder = nil end
    tileOrderCache[groupKey] = nil
    S.OnOption()
end

-- ---------------------------------------------------------------------------------------------
-- Independent movable reminder chip anchors: every class's missing-buff / missing-debuff
-- reminder chip sits on its own UIParent anchor (scaled with twistScale), with a static sample
-- for /hc unlock & Preview, alpha-only toggling in combat and through global pauses, OOC retirement
-- of individually disabled chips, and automatic SetClipsChildren refresh after OOC moves.
-- ---------------------------------------------------------------------------------------------
do
    S.CHIP_Y = -225       -- right below default main tile (foot at -206, S.PlaceDrop) with 10 px glow clearance
    S.CHIP_ROW2_Y = -247  -- row 2 beneath S.CHIP_Y (18 px chip + 4 px gap)
    S.CHIP_GAP = 6
    S.chipAnchors = {}

    function S.SyncMains(class)
        if not class or Locked() then return end
        S.PlaceMains(class)
    end

    -- A chip under a tile (UI.Chip). fixedW = true preserves the exact configured chip width (used by compact fixed-width chips like COR/BOA/SL
    -- or NO REND/NO IMMOLATE/NO PAIN); otherwise measures the rendered word (even width, fallbackW minimum).
    function S.NativeChip(parent, word, decor, fallbackW, opts)
        local h = (opts and opts.h) or S.TILE.TAG_H
        local tone = (opts and opts.tone) or "miss"
        local plaqueKind = (opts and opts.plaqueKind) or (tone == "now" and "now" or "warn")
        local fixedW = opts and opts.fixedW == true
        local UI = ns.UI
        if not fixedW then
            local tag = CreateFrame("Frame", nil, parent, "DisableUntrustedLayoutScriptsTemplate")
            local chip = UI.Chip(tag, { tone = tone })
            chip:SetAllPoints(tag)
            local natural = chip:SetChip(word, tone, S.SpellTexture and S.SpellTexture(decor) or nil)
            local least = UI.CHIP.TEXT_X + UI.CHIP.PAD_R
            local w = natural > least and 2 * math.ceil(natural / 2) or fallbackW
            tag:SetSize(w, h)
            tag.chip, tag.word, tag.hpTone = chip, chip.word, chip.hpTone
            tag.hpChip, tag.hpHollow = chip.hpChip, chip.hpHollow
            return tag, w
        end
        local K = S.Kit()
        local palette = K.PLAQUES[plaqueKind] or K.PLAQUES.warn
        local tag = CreateFrame("Frame", nil, parent, "DisableUntrustedLayoutScriptsTemplate")
        tag:SetSize(fallbackW, h)
        K.PlaqueFill(tag, palette)
        local text = K.PlaqueText(tag, word, palette, S.TILE.TAG_SIZE)
        text:SetPoint("CENTER", K.TEXT_NUDGE, K.TEXT_DROP)
        S.DecoratePlaque(tag, text, decor)
        tag.word = text
        return tag, fallbackW
    end

    -- Reserve vertical room below a standing class tile for any enabled chip anchor sitting directly beneath it
    -- so a second simultaneously active main tile (manual hybrid) never overlaps the chips.
    function S.ChipBottomExtra(tileAnchor, class)
        local list = class and S.chipAnchors[class]
        if not (tileAnchor and list and #list > 0) then return 0 end
        local tx, ty, tDrop = AnchorPlace(tileAnchor)
        local tileX = ns.TwistUnits(tx or 0)
        local tileY = ns.TwistUnits(ty or 0) - (tDrop or 0)
        local tileH = tileAnchor.h or S.TILE.H
        local tileW = math.max(tileAnchor.w or 148, 148)
        local tileBottom = tileY - tileH / 2
        local gap = S.MAIN_GAP or 10
        local reach = 0
        for i = 1, #list do
            local ch = list[i]
            local a = ch.anchor
            if a and not ch.failed and (a.enabled == nil or a.enabled() == true)
                and (not a.chipOwnerKey or a.chipOwnerKey == tileAnchor.key) then
                local sx, sy, sDrop = AnchorPlace(a)
                local chipX, chipY = ns.TwistUnits(sx or 0), ns.TwistUnits(sy or 0) - (sDrop or 0)
                local chipW = ch.w or a.w or 60
                local chipH = ch.h or a.h or S.TILE.TAG_H
                local chipTop, chipBot = chipY + chipH / 2, chipY - chipH / 2
                local nextBot = tileBottom - reach - gap - tileH
                local overlapX = math.abs(tileX - chipX) < (tileW + chipW) / 2 + 4
                if overlapX and chipBot < tileBottom and chipTop > nextBot - 4 then
                    local below = tileBottom - chipBot
                    if below > reach then reach = below end
                end
            end
        end
        return reach
    end

    -- Extra vertical drop for non-chip indicators still docked under a tile (e.g. Arms DUMP RAGE, Ele
    -- NO FIRE TOTEM / LOW MANA, Shadow LOW HP) so they step below any enabled independent chip anchor
    -- sitting directly underneath (iteratively across stacked rows), and snap flush back once moved away.
    function S.ChipClearDrop(tileAnchor, totalW, up, class)
        local drop = math.max(4, up or 0)
        local list = class and S.chipAnchors[class]
        if not (tileAnchor and totalW and totalW > 0 and list and #list > 0) then return drop end
        local tx, ty, tDrop = AnchorPlace(tileAnchor)
        local tileX = ns.TwistUnits(tx or 0)
        local tileY = ns.TwistUnits(ty or 0) - (tDrop or 0)
        local tileH = tileAnchor.h or S.TILE.H
        local tileBottom = tileY - tileH / 2
        local tagH = S.TILE.TAG_H
        for _ = 1, 6 do
            local rowTop = tileBottom - drop
            local rowBot = rowTop - tagH
            local bumped = false
            for i = 1, #list do
                local ch = list[i]
                local a = ch.anchor
                if a and not ch.failed and (a.enabled == nil or a.enabled() == true) then
                    local sx, sy, sDrop = AnchorPlace(a)
                    local chipX, chipY = ns.TwistUnits(sx or 0), ns.TwistUnits(sy or 0) - (sDrop or 0)
                    local chipW = ch.w or a.w or 60
                    local chipH = ch.h or a.h or tagH
                    local chipTop, chipBot = chipY + chipH / 2, chipY - chipH / 2
                    local overlapX = math.abs(tileX - chipX) < (totalW + chipW) / 2 + 4
                    local overlapY = rowTop + 4 > chipBot and rowBot - 4 < chipTop
                    if overlapX and overlapY then
                        local below = tileBottom - (chipBot - 4)
                        if below > drop then
                            drop = below
                            bumped = true
                        end
                    end
                end
            end
            if not bumped then break end
        end
        return drop
    end

    local function Coord(v) return type(v) == "number" and ("%.0f"):format(v) or "-" end
    local function Vis(f)
        if not f then return "-" end
        local okS, shown = pcall(f.IsShown, f)
        local okA, alpha = pcall(f.GetAlpha, f)
        if not (okS and Plain(shown)) then return "?" end
        if shown ~= true then return "F" end
        if okA and Plain(alpha) and type(alpha) == "number" then return alpha > 0 and "T" or "F" end
        return "T"
    end

    -- Whether a fight of this build has a chip with that word, with the player's settings or those the addon comes with; nil where
    -- none is called so.
    function S.HasChip(word)
        local has
        for _, ch in ipairs(S.chipAnchors[S.class] or {}) do
            for _, db in ipairs(ch.word == word and { ns.db, ns.DEFAULTS } or {}) do
                local ok, on = ns.Intro.Ask(db, ch.anchor.enabled)
                has = has or ok and on == true
            end
        end
        return has
    end
    function S.ChipAnchor(opts)
        local h = opts.h or S.TILE.TAG_H
        local a = S.Anchor(opts.key, opts.label, opts.x, opts.y, opts.w, h)
        a.module = opts.module
        a.enabled = function() return ns.ClassDisplaysEnabled() and (not opts.enabled or opts.enabled()) end
        a.chipClass = opts.class
        a.chipOwnerKey = opts.ownerKey
        a.tabSide = opts.tabSide or "below"
        local ch = {
            key = opts.key,
            word = opts.word,
            anchor = a,
            class = opts.class,
            w = opts.w,
            h = h,
            built = false,
            failed = false,
            pending = false,
            unlocked = false,
            why = "none",
            armWhy = "none",
        }
        if opts.class then
            local bucket = S.chipAnchors[opts.class]
            if not bucket then bucket = {}; S.chipAnchors[opts.class] = bucket end
            bucket[#bucket + 1] = ch
        end

        function ch.RefreshClip()
            if Locked() then return end
            if ch.win and type(ch.win.SetClipsChildren) == "function" then
                pcall(ch.win.SetClipsChildren, ch.win, false)
                pcall(ch.win.SetClipsChildren, ch.win, true)
            end
        end

        local function ResolveIDs()
            if type(opts.idsFn) == "function" then return opts.idsFn() end
            local ids = {}
            local ranks = opts.ranks
            if type(ranks) == "table" then
                for i = 1, #ranks do
                    for _, id in ipairs(S.RANKS[ranks[i]] or {}) do ids[id] = true end
                end
            elseif type(ranks) == "string" then
                for _, id in ipairs(S.RANKS[ranks] or {}) do ids[id] = true end
            end
            return ids
        end

        function ch.Ensure()
            if ch.built or ch.failed then return ch.frame end
            if opts.module and not S.Active(opts.module) then return nil end
            if Locked() then ch.pending = true; return nil end
            ch.pending = false
            local f = S.AnchorFrame(a)
            ch.frame = f
            local faceOpts = { h = h, tone = opts.tone, plaqueKind = opts.plaqueKind, fixedW = opts.fixedW }
            if not ch.sample then
                local sample, sw = S.NativeChip(f, opts.word, opts.decor, opts.w, faceOpts)
                sample:ClearAllPoints()
                sample:SetPoint("CENTER", f, "CENTER", 0, 0)
                sample:Show()
                S.Visible(sample, false)
                ch.sample = sample
                ch.w = sw
                a.w, a.h = sw, h
                f:SetSize(sw, h)
            end
            local util = _G.AnchorUtil
            local axis = util and util.FlowLayoutAxis and util.FlowLayoutAxis.Horizontal
            local flow = util and util.FlowDirection
            if not (axis and flow and flow.Right and flow.Down) then
                ch.failed, ch.why = true, "no flow layout"
                S.Visible(f, false)
                return f
            end
            local okA, whyA = S.EnsureAuraContainer()
            if not okA then
                ch.failed, ch.why = true, whyA
                S.Visible(f, false)
                return f
            end
            local ids = ResolveIDs()
            local half
            local ok, err = pcall(function()
                local win = CreateFrame("Frame", nil, f, "DisableUntrustedLayoutScriptsTemplate")
                half = win
                win:SetPoint("CENTER", f, "CENTER", 0, 0)
                win:SetClipsChildren(true)
                win:Show()
                win:SetAlpha(0)
                local tagParent = win
                local hpWrap
                if opts.hpWrap then
                    hpWrap = CreateFrame("Frame", nil, win, "DisableUntrustedLayoutScriptsTemplate")
                    hpWrap:SetAllPoints(win)
                    hpWrap:Show()
                    hpWrap:SetAlpha(1)
                    tagParent = hpWrap
                end
                local tag, w = S.NativeChip(tagParent, opts.word, opts.decor, opts.w, faceOpts)
                win:SetSize(w, h)
                f:SetSize(w, h)
                a.w, a.h = w, h
                if ch.sample then ch.sample:SetSize(w, h) end
                local c = CreateFrame("AuraContainer", nil, win, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
                if c:SetUnit(opts.unit or "target") == false then error("unit refused") end
                c:SetFlowLayoutAxis(axis)
                c:SetFlowLayoutAnchorPoint("TOPLEFT")
                c:SetFlowLayoutGrowthDirection(flow.Right, flow.Down)
                c:SetSize(1, h)
                c:SetPoint("TOPRIGHT", win, "TOPLEFT", 1, 0)
                local added = c:AddAuraGroup(opts.group, opts.filter or "HARMFUL|PLAYER", {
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
                c:Show()
                tag:SetPoint("TOP", c, "TOPLEFT", w / 2, 0)
                ch.win, ch.container, ch.tag, ch.hpWrap, ch.w = win, c, tag, hpWrap, w
                ch.filtered = ids
            end)
            S.Visible(f, false)
            if not ok then
                local msg = tostring(err):match(":%s*([^:]+)$") or tostring(err)
                ch.failed, ch.why = true, msg:sub(1, 32)
                if half then half:Hide() end
                S.RetryAura(ch, function()
                    if ch.built or not ch.failed then return end
                    ch.failed = false
                    ch.Ensure()
                    if opts.onRetry then pcall(opts.onRetry) end
                end)
                return f
            end
            ch.built, ch.why = true, "built"
            ch.RefreshClip()
            if opts.class then S.SyncMains(opts.class) end
            return f
        end

        local isTargetChip = (opts.unit or "target") == "target"
        function ch.Apply(isWanted, liveReady)
            local want = isWanted == true
            if want and not (ch.built or ch.failed) then ch.Ensure() end
            local win = ch.win
            local winShown = win ~= nil and win:IsShown() == true
            local inCombat = S.inCombat == true
            local pvpPaused = isTargetChip
                and want and inCombat and liveReady == true
                and ns.db ~= nil and ns.db.pvpHideTargetChips == true
                and S.InPvP() == true
            ch.pvpPaused = pvpPaused
            local showLive = want and inCombat and winShown and liveReady == true and not pvpPaused
            local sample = ch.sample
            local f = ch.frame
            if inCombat and (not f or f:IsShown() == true) and (not win or winShown == want)
                and (not sample or sample:IsShown() == false) then
                -- Fast-path in combat: addon-owned frames only change alpha (zero Show/Hide/InCombatLockdown calls).
                local alpha = showLive and 1 or 0
                if f then
                    if rawget(f, "hcRoutineAlpha") then
                        f.hcRoutineAlpha = alpha
                        if not ns.ClassDisplaysOn() then alpha = 0 end
                    end
                    local cur = f:GetAlpha()
                    if not (Plain(cur) and cur == alpha) then f:SetAlpha(alpha) end
                end
                if win then
                    local wa = showLive and 1 or 0
                    if rawget(win, "hcRoutineAlpha") then
                        win.hcRoutineAlpha = wa
                        if not ns.ClassDisplaysOn() then wa = 0 end
                    end
                    local cur = win:GetAlpha()
                    if not (Plain(cur) and cur == wa) then win:SetAlpha(wa) end
                end
                if sample then
                    local cur = sample:GetAlpha()
                    if not (Plain(cur) and cur == 0) then sample:SetAlpha(0) end
                end
                return showLive, winShown, pvpPaused
            end
            local showUnlock = (not inCombat) and ch.unlocked == true and want and sample ~= nil
            if ch.frame then
                S.Visible(ch.frame, showLive or showUnlock)
            end
            if win then
                S.Visible(win, showLive)
            end
            if sample then
                S.Visible(sample, showUnlock)
            end
            -- A global pause only mutes a prepared native window. Retire
            -- individual choices out of combat when the module is active.
            local winNeed = win ~= nil and winShown ~= want and (want or ns.ClassDisplaysEnabled())
            local sampleNeed = sample ~= nil and (sample:IsShown() == true) ~= showUnlock
            if (winNeed or sampleNeed) and not Locked() then
                if winNeed then
                    win:SetShown(want)
                    if want then ch.RefreshClip() end
                end
                if sampleNeed then sample:SetShown(showUnlock) end
            end
            return showLive, winShown, pvpPaused
        end

        function ch.RefreshTarget()
            if ch.container and ch.container.UpdateAllAuras then
                local ok = pcall(ch.container.UpdateAllAuras, ch.container)
                return ok
            end
            return true
        end

        function ch.Refilter(ids)
            if not ch.container or Locked() then return false end
            ids = ids or ResolveIDs()
            local ok = pcall(ch.container.SetAuraGroupCandidateFilters, ch.container, opts.group, { includeSpellIDs = ids })
            if ok then ch.filtered = ids end
            return ok
        end

        function ch.Status()
            if ch.built then return "built" end
            if ch.failed then return "failed:" .. tostring(ch.why):sub(1, 16) end
            if ch.pending then return "pending" end
            return "none"
        end

        function ch.CheckLine(name, armWhy)
            local db = ns.db or {}
            local why = ch.pvpPaused and "pvp" or armWhy or ch.armWhy or "none"
            return ("%s=%s vis=%s pos=%s,%s w=%s why=%s"):format(
                name or opts.key, ch.Status(), Vis(ch.win),
                Coord(db[opts.key .. "X"]), Coord(db[opts.key .. "Y"]),
                Coord(ch.w), tostring(why))
        end

        function ch.PosTag(name)
            local db = ns.db or {}
            return ("%s:%s,%s"):format(name or opts.key, Coord(db[opts.key .. "X"]), Coord(db[opts.key .. "Y"]))
        end

        function ch.Reset()
            ch.built, ch.failed, ch.pending, ch.unlocked = false, false, false, false
            ch.why, ch.armWhy = "none", "none"
            ch.win, ch.container, ch.tag, ch.hpWrap, ch.sample, ch.filtered = nil, nil, nil, nil, nil, nil
            ch.frame = nil
            a.frame = nil
        end

        a.OnUnlock = function(on)
            ch.unlocked = on == true
            if opts.onUnlock then
                opts.onUnlock(on == true)
            elseif on or ch.frame then
                local want = opts.enabled == nil or opts.enabled() == true
                ch.Apply(want, false)
            end
        end
        a.OnMove = function()
            ch.RefreshClip()
            if opts.class then S.SyncMains(opts.class) end
            if opts.onMove then opts.onMove() end
        end

        return ch
    end
end
