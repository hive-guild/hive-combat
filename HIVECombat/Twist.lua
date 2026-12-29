-- Twist.lua: the twist tile, a paladin's rotation helper for Unsealed Wrath.
--
-- One tile in the HUD. While copies of a seal are stored (its "echo" buff) it shows that seal with a gold mark for each and
-- how long they keep. Once as many are stored as the player set for that seal, the tile turns into the seal to switch to,
-- in a thin gold frame under a gold plaque that says TWIST. The seconds still belong to the stored copies.
-- After the switch, SWING or the new seal's own display covers them.
--
-- The echo buffs cannot be read in combat. The game draws them itself: Blizzard_AuraContainer gives
-- addons an aura button that the client fills (icon, stack count, a status bar by stacks) without
-- handing the values to Lua, and shows such a bar only from a set number of stacks. Everything on
-- the tile hangs on those, so what it shows is exact. Nothing here counts along, and nothing runs
-- in a fight; the buttons are made and changed out of combat only.
--
-- How to twist is the player's: two seals and, for each, at how many stored copies to switch to
-- the other. 3 and 3 swaps between both in turn; 3 and 1 builds on one seal and comes straight back.
local _, ns = ...
if ns.legacyPresent then return end -- Migration.lua owns the paused upgrade session.
local L = ns.L

local T = {}
ns.Twist = T

local M = {}
M.W, M.H = 58, 44
M.ZOOM = 0.30           -- how much of an icon's edge is cut away
M.BADGE_H, M.BADGE_SIZE = 18, 14   -- the plaque: room above and below its word

local SILVER   = { 0.80, 0.80, 0.83 }
local EMPTY    = { 0.16, 0.16, 0.16 }
local EMERALD  = { 0.30, 0.86, 0.52 }
local YELLOW   = { 1.00, 0.80, 0.30 }   -- time to twist: the plaque and, with the pips, the marks under it
local BADGE_TEXT = { 0.055, 0.063, 0.055 }
-- The signals' colours (UI.SIGNAL; the old ones without UI.lua). What waits: slate's light (wait), the copies stored and
-- time to twist: gold (now), the seal up: emerald (run). The kit keeps its YELLOW/EMERALD/SILVER/EMPTY.
local UIX = ns.UI
local MARK_WAIT = UIX and UIX.SIGNAL and UIX.SIGNAL.wait.text or SILVER
local MARK_NOW = UIX and UIX.SIGNAL and UIX.SIGNAL.now.line or YELLOW
local MARK_RUN = UIX and UIX.SIGNAL and UIX.SIGNAL.run.line or EMERALD
local MARK_TRACK = UIX and UIX.COLOR and UIX.COLOR.track or EMPTY
local INK = UIX and UIX.COLOR and UIX.COLOR.ink or { 0.055, 0.067, 0.086 }   -- the obsidian of every part

-- The seals that leave an echo, by their first rank, and the echo each leaves.
T.SEALS = {
    { key = "command",       seal = 20375,   echo = 1311703 },
    { key = "righteousness", seal = 20154,   echo = 1311704 },
    { key = "fury",          seal = 1311649, echo = 1311701 },
    { key = "justice",       seal = 20164,   echo = 1311705 },
    { key = "light",         seal = 20165,   echo = 1328198 },
    { key = "wisdom",        seal = 20166,   echo = 1328206 },
}
-- The buff of each seal, every rank, and the colour that stands for it where no icon does.
local SEAL_FAMILIES = {
    { color = { 0.66, 0.78, 0.95 }, 20154, 21084, 20287, 20288, 20289, 20290, 20291, 20292, 20293 },   -- Righteousness
    { color = { 0.94, 0.44, 0.23 }, 20375, 20915, 20918, 20919, 20920 },                               -- Command
    { color = { 0.86, 0.30, 0.42 }, 1311649, 1311656, 20163, 20419, 20421, 20422, 20423 },             -- Fury
    { color = { 0.80, 0.72, 0.52 }, 20164 },                                                           -- Justice
    { color = { 0.96, 0.92, 0.66 }, 20165, 20347, 20348, 20349 },                                      -- Light
    { color = { 0.42, 0.62, 0.96 }, 20166, 20356, 20357 },                                             -- Wisdom
    { color = { 0.74, 0.56, 0.92 }, 21082, 20162, 20305, 20306, 20307, 20308 },                        -- Crusader
    { color = { 0.78, 0.28, 0.30 }, 407798 },                                                          -- Martyrdom
}

-- Asked for as the addon loads, so the font is there when the tile is built a moment after login.
local warm = UIParent:CreateFontString(nil, "BACKGROUND")
ns.SetFont(warm, M.BADGE_SIZE, "")
warm:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", -50, -50)
warm:SetText("TWIST")

local sealByKey = {}
for i = 1, #T.SEALS do sealByKey[T.SEALS[i].key] = T.SEALS[i] end

local root, mover
M.TIME_SIZE = 16     -- how long the stored copies keep, in the middle of the icon
-- Words on a plaque, by the house font's own middle as figures are (UI.FigureDrop at the word's 14: HIVE Highway 0,
-- Overpass -1, the -1 once measured in the client), so that a word and a figure stand alike.
M.TEXT_DROP = (ns.UI and ns.UI.FigureDrop) and ns.UI.FigureDrop(M.BADGE_SIZE) or -1
-- The client rounds every letter's advance up to a whole unit, so that a word's own field ends one or two after its last
-- letter and a centred one stands that much too far left (measured in the client at 12 to 16).
M.TEXT_NUDGE = 1
local moverTiles = {}   -- a tile and a standalone seal for the mover
local rules = {}        -- the two halves of the pattern: { from, to, at, base = {...}, ready = {...} }
local pending = false   -- settings changed in combat: applied when it ends

-- The game's aura buttons can be made and changed only while auras are open to addons.
local function Restricted()
    if InCombatLockdown() then return true end
    -- The game's own word that addons are held back as in a fight (as Events.lua asks it).
    local actions = _G.C_RestrictedActions
    if actions and actions.IsAddOnRestrictionActive and Enum and Enum.AddOnRestrictionType then
        local ok, active = pcall(actions.IsAddOnRestrictionActive, Enum.AddOnRestrictionType.Combat)
        if ok and active == true then return true end
    end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, secret = pcall(C_Secrets.ShouldAurasBeSecret)
        return not ok or secret == true
    end
    return false
end

local function Icon(seal)
    local ok, icon = pcall(C_Spell.GetSpellTexture, seal.seal)
    return ok and icon or nil
end

local function Name(seal)
    local ok, name = pcall(C_Spell.GetSpellName, seal.seal)
    return ok and name or seal.key
end

-- A seal's name in capitals, without its "Seal of" ("Siegel des" in German, "Sello de" in Spanish):
-- the card's header.
function T.ShortName(seal)
    local name = Name(seal)
    if type(name) ~= "string" then return "" end
    name = name:gsub("^Seal of the ", ""):gsub("^Seal of ", ""):gsub("^Siegel de[rsn] ", "")
        :gsub("^Sello del ", ""):gsub("^Sello de la ", ""):gsub("^Sello de ", "")
    return (ns.Upper(name))
end

-- The seals as a picker lists them.
function T.SealList()
    local list = {}
    for i = 1, #T.SEALS do list[i] = { key = T.SEALS[i].key, label = Name(T.SEALS[i]), icon = Icon(T.SEALS[i]) } end
    return list
end

local function Solid(parent, layer, color, alpha)
    if ns.UI and ns.UI.Fill then return ns.UI.Fill(parent, layer, color, alpha) end
    local t = parent:CreateTexture(nil, layer)
    t:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    return t
end

-- An icon cut to a shape of w by h, its edge zoomed away (zoom: how much of it, M.ZOOM unless given; mid: which height of
-- the picture stands in the middle, from its top).
local function Crop(texture, w, h, zoom, mid)
    w, h, zoom, mid = w or M.W, h or M.H, zoom or M.ZOOM, mid or 0.5
    local wide, tall = 1 - zoom, (1 - zoom) * h / w
    if tall > wide then wide, tall = (1 - zoom) * w / h, 1 - zoom end
    mid = math.max(tall / 2, math.min(1 - tall / 2, mid))
    texture:SetTexCoord(0.5 - wide / 2, 0.5 + wide / 2, mid - tall / 2, mid + tall / 2)
end

-- A piece running from one colour at its foot to another at its top (UI.Blend; without UI.lua one colour, the mean).
local function Blend(texture, foot, top)
    if ns.UI and ns.UI.Blend then return ns.UI.Blend(texture, foot, top) end
    texture:SetColorTexture((foot[1] + top[1]) / 2, (foot[2] + top[2]) / 2, (foot[3] + top[3]) / 2, 1)
end
local function Piece(parent, layer, sub, x, y, w, h)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture("Interface\\Buttons\\WHITE8X8")
    if ns.UI and ns.UI.Unsnap then ns.UI.Unsnap(t) end
    t:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", x, y)
    t:SetSize(w, h)
    return t
end

-- Every field's ground: black, its corners cut by a step so that it looks rounded, and a black point in each corner of
-- the picture. No mask is needed for it.
local function Corners(frame)
    local dots = {}
    if ns.tileRow then   -- square, as the row's fields always were: the places are kept for what joins them
        for i = 1, 4 do dots[i] = Solid(frame, "BACKGROUND", { 0, 0, 0 }); dots[i]:SetPoint("CENTER"); dots[i]:SetSize(1, 1) end
        return dots
    end
    for i, c in ipairs({ { "TOPLEFT", 1, -1 }, { "TOPRIGHT", -1, -1 }, { "BOTTOMLEFT", 1, 1 }, { "BOTTOMRIGHT", -1, 1 } }) do
        local dot = Solid(frame, "OVERLAY", { 0, 0, 0 })
        dot:SetPoint(c[1], c[2], c[3])
        dot:SetSize(1, 1)
        dots[i] = dot
    end
    return dots
end
local function Cell(frame)
    local a, b = Solid(frame, "BACKGROUND", { 0, 0, 0 }), Solid(frame, "BACKGROUND", { 0, 0, 0 })
    local cut = ns.tileRow and 0 or 2
    a:SetPoint("TOPLEFT", cut, 0)
    a:SetPoint("BOTTOMRIGHT", -cut, 0)
    b:SetPoint("TOPLEFT", 0, -cut)
    b:SetPoint("BOTTOMRIGHT", 0, cut)
    return { ground = a, sides = b, dots = Corners(frame), open = {} }
end
-- Which sides of a field have cut corners: a field at an end of a row is square where the row goes on.
local function Ends(cell, left, right)
    if ns.tileRow then return end
    cell.ground:SetPoint("TOPLEFT", left and 2 or 0, 0)
    cell.ground:SetPoint("BOTTOMRIGHT", right and -2 or 0, 0)
    cell.dots[1]:SetShown(left); cell.dots[3]:SetShown(left)
    cell.dots[2]:SetShown(right); cell.dots[4]:SetShown(right)
end
-- Two fields that stand flush run on into each other: one black line for both, no cut corners between them.
-- The seal's display with the tile at its right: its line lies on the tile's (cell.open: what fills it, up to there). Its
-- corners stay cut: out of a fight it stands alone. While the tile is there, a seam of the addon's own closes them (Seam).
local function Join(cell, on)
    if ns.tileRow then return end   -- nothing of a row runs on into its neighbour
    local x = on and 1 or 0
    cell.ground:SetPoint("BOTTOMRIGHT", x - 2, 0)
    cell.sides:SetPoint("BOTTOMRIGHT", x, 2)
    for _, part in ipairs(cell.open) do part:SetPoint("BOTTOMRIGHT", x - 1, 1) end
    cell.dots[2]:SetPoint("TOPRIGHT", x - 1, -1)
    cell.dots[4]:SetPoint("BOTTOMRIGHT", x - 1, 1)
end
-- A field with its neighbour at its left, which stands whenever it does: its frame reaches over that one's line (the
-- caller's to place), and it fills the steps that one's corners leave, at the top only where both are as high (level).
local function JoinLeft(cell, frame, on, level)
    if ns.tileRow then return end
    cell.ground:SetPoint("TOPLEFT", on and 0 or 2, 0)
    cell.dots[1]:SetShown(not on)
    cell.dots[3]:SetShown(not on)
    if not cell.foot then
        cell.foot, cell.head = Solid(frame, "BACKGROUND", { 0, 0, 0 }), Solid(frame, "BACKGROUND", { 0, 0, 0 })
        cell.foot:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", 0, 0)
        cell.head:SetPoint("TOPRIGHT", frame, "TOPLEFT", 0, 0)
        cell.foot:SetSize(1, 1)
        cell.head:SetSize(1, 1)
    end
    cell.foot:SetShown(on)
    cell.head:SetShown(on and level)
end
-- The frame round a field, inside its black line. thick: 2 unless given.
M.RIM = 2
local function Rim(frame, thick)
    local n, rim = thick or M.RIM, {}
    for i, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local line = frame:CreateTexture(nil, "BORDER")
        line:SetTexture("Interface\\Buttons\\WHITE8X8")
        if ns.UI and ns.UI.Unsnap then ns.UI.Unsnap(line) end
        for _, point in ipairs(side) do
            line:SetPoint(point, frame, point, point:find("LEFT") and 1 or -1, point:find("TOP") and -1 or 1)
        end
        if i <= 2 then line:SetHeight(n) else line:SetWidth(n) end
        rim[i] = line
    end
    function rim.Paint(c)
        for i = 1, 4 do rim[i]:SetVertexColor(c[1], c[2], c[3]) end
    end
    return rim
end

-- The copies stored: a slim mark for each, gold as TWIST is. box: left, bottom, width and height, in the tile's units from
-- its lower left corner. The game fills them; once it is time all of them are full, green as the seal is up.
local function LayMarks(bar, n)
    n = math.max(1, math.min(3, n or 3))
    for i = 1, 2 do
        local gap = bar.hpGaps[i]
        gap:SetShown(i < n)
        if i < n then
            gap:ClearAllPoints()
            gap:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", math.floor(bar.hpBox[3] * i / n + 0.5) - 1, 0)
        end
    end
end
local function Marks(parent, bar, box, c)
    Piece(parent, "ARTWORK", 6, box[1], box[2], box[3], box[4]):SetColorTexture(MARK_TRACK[1], MARK_TRACK[2], MARK_TRACK[3], 1)
    bar:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", box[1], box[2])
    bar:SetSize(box[3], box[4])
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(c[1], c[2], c[3])
    -- The gaps between the marks lie over the fill.
    local over = CreateFrame("Frame", nil, bar)
    over:SetAllPoints(bar)
    bar.hpBox, bar.hpGaps = box, {}
    for i = 1, 2 do
        bar.hpGaps[i] = Solid(over, "OVERLAY", INK)
        bar.hpGaps[i]:SetSize(2, box[4])
    end
    LayMarks(bar, 3)
end

-- The highlight around the tile when it is time. Which one, and in which colour, is the player's:
--   corners  four brackets at the corners, breathing; nothing else in colour round the icon
--   proc     the game's own proc glow from the action bars
--   rim      a thin rim and nothing that moves
--   none     nothing
-- (A saved kind that no longer exists is carried over by Core.lua.)
-- Every one of them is built once, since nothing of the game's aura buttons can be taken apart
-- again, and only the chosen one is shown. Inside such a button addon code cannot run anything
-- while the aura shows, so there the animations are handed to the button, which plays them itself;
-- on a sample they simply play. Returns the frame on top and the function that picks one.
T.GLOWS = { "corners", "proc", "rim", "none" }
-- Green and red have a meaning of their own in the addon: no highlight can be set to them. "ember" is the addon's
-- own warning, for the off-tank's TAUNTS alone (Prot.lua).
T.GLOW_COLORS = {
    ember = { 0.94, 0.18, 0.29 },
    gold  = { 1.00, 0.81, 0.33 },
    white = { 1.00, 1.00, 1.00 },
}
T.GLOW_COLOR_ORDER = { "gold", "white" }
M.WHITE = "Interface\\Buttons\\WHITE8X8"
M.PROC_ATLAS = "UI-HUD-ActionBar-Proc-Loop-Flipbook"
M.BRACKET, M.BRACKET_THICK, M.BRACKET_OUT = 11, 2, 4

local function HasAtlas(name)
    if not (C_Texture and C_Texture.GetAtlasInfo) then return false end
    local ok, info = pcall(C_Texture.GetAtlasInfo, name)
    return ok and info ~= nil
end

-- thick: the rim's line, 1 unless given.
-- square: the field has no cut corners (the holy spells).
local function Glow(parent, button, gw, gh, thick, square)
    gw, gh, thick = gw or M.W, gh or M.H, thick or 1
    local plain, art = {}, {}    -- what takes the colour: flat pieces, and the game's golden artwork
    local function Flat(owner, layer)
        local t = owner:CreateTexture(nil, layer or "OVERLAY")
        t:SetTexture(M.WHITE)
        -- On whole pixels as every flat piece of the HUD (UI.Unsnap).
        if ns.UI and ns.UI.Unsnap then ns.UI.Unsnap(t) end
        plain[#plain + 1] = t
        return t
    end
    -- The kind "rim" (the holy row): the black key line stays outside, the colour one unit inside it, so
    -- it holds on a golden icon too (Holy Wrath). No other kind draws a line round the icon: only its key line stands.
    local inner = {}
    for i = 1, 4 do inner[i] = Flat(parent) end
    inner[1]:SetPoint("TOPLEFT", 1, -1); inner[1]:SetPoint("TOPRIGHT", -1, -1); inner[1]:SetHeight(thick)
    inner[2]:SetPoint("BOTTOMLEFT", 1, 1); inner[2]:SetPoint("BOTTOMRIGHT", -1, 1); inner[2]:SetHeight(thick)
    inner[3]:SetPoint("TOPLEFT", 1, -1); inner[3]:SetPoint("BOTTOMLEFT", 1, 1); inner[3]:SetWidth(thick)
    inner[4]:SetPoint("TOPRIGHT", -1, -1); inner[4]:SetPoint("BOTTOMRIGHT", -1, 1); inner[4]:SetWidth(thick)
    -- The points that cut the field's corners stand over the rim too.
    local cuts = square and {} or Corners(parent)
    for _, dot in ipairs(cuts) do dot:SetDrawLayer("OVERLAY", 7); dot:Hide() end
    for i = 1, 4 do inner[i]:Hide() end

    local kinds, top = {}, nil
    local function Holder()
        local holder = CreateFrame("Frame", nil, parent)
        holder:SetPoint("CENTER", parent, "CENTER")
        holder:SetSize(gw, gh)
        holder:Hide()
        top = holder
        return holder
    end
    -- groups: animations that loop; the button plays them, or on a sample the holder does.
    local function Run(holder, ...)
        local groups = { ... }
        if button then
            for i = 1, #groups do button:AddAuraShownAnimation(groups[i]) end
        else
            holder:SetScript("OnShow", function()
                for i = 1, #groups do groups[i]:Play() end
            end)
        end
    end
    local function Loop(owner, looping)
        local group = owner:CreateAnimationGroup()
        group:SetLooping(looping or "REPEAT")
        return group
    end
    local function Breathe(owner, low, seconds)
        local group = Loop(owner, "BOUNCE")
        local a = group:CreateAnimation("Alpha")
        a:SetFromAlpha(1)
        a:SetToAlpha(low)
        a:SetDuration(seconds)
        a:SetSmoothing("IN_OUT")
        return group
    end
    local function FlipBook(texture, rows, columns, frames, seconds, frameSize)
        local group = Loop(texture)
        local flip = group:CreateAnimation("FlipBook")
        flip:SetDuration(seconds)
        flip:SetFlipBookRows(rows)
        flip:SetFlipBookColumns(columns)
        flip:SetFlipBookFrames(frames)
        flip:SetFlipBookFrameWidth(frameSize)
        flip:SetFlipBookFrameHeight(frameSize)
        return group
    end
    if HasAtlas(M.PROC_ATLAS) then
        local holder = Holder()
        local texture = holder:CreateTexture(nil, "OVERLAY")
        texture:SetPoint("CENTER", holder, "CENTER")
        texture:SetSize(gw * 1.4, gh * 1.4)
        texture:SetAtlas(M.PROC_ATLAS)
        art[#art + 1] = texture
        Run(holder, FlipBook(texture, 6, 5, 30, 1, 0))
        kinds.proc = holder
    end

    -- Brackets at the four corners, a little outside the tile, breathing together.
    do
        local holder = Holder()
        for _, corner in ipairs({ { "TOPLEFT", -1, 1 }, { "TOPRIGHT", 1, 1 }, { "BOTTOMLEFT", -1, -1 }, { "BOTTOMRIGHT", 1, -1 } }) do
            local point, sx, sy = corner[1], corner[2], corner[3]
            local across = Flat(holder)
            across:SetSize(M.BRACKET, M.BRACKET_THICK)
            across:SetPoint(point, holder, point, sx * M.BRACKET_OUT, sy * M.BRACKET_OUT)
            local down = Flat(holder)
            down:SetSize(M.BRACKET_THICK, M.BRACKET)
            down:SetPoint(point, holder, point, sx * M.BRACKET_OUT, sy * M.BRACKET_OUT)
        end
        Run(holder, Breathe(holder, 0.35, 0.5))
        kinds.corners = holder
    end

    for kind, holder in pairs(kinds) do holder.hpGlow = kind end
    -- A client without the proc artwork shows the brackets for it.
    kinds.proc = kinds.proc or kinds.corners
    -- Only the chosen holder is shown. Its animations stay handed to the button with all others:
    -- the button plays every one of them as its aura shows (Blizzard_CustomAuraButton.lua,
    -- ApplyVisibility), whatever is chosen, but what a hidden holder holds is not drawn; and taking
    -- them back would be one more change to the game's button, which it may refuse for a while.
    local lastKind, lastColor
    local function Pick(kind, colorKey)
        if not kinds[kind] and kind ~= "rim" and kind ~= "none" then kind = "corners" end
        local c = T.GLOW_COLORS[colorKey] or T.GLOW_COLORS.gold
        if kind == lastKind and c == lastColor then return end
        local chosen = kinds[kind]
        for _, holder in pairs(kinds) do
            if holder ~= chosen then holder:Hide() end
        end
        if chosen then chosen:Show() end
        for i = 1, 4 do inner[i]:SetShown(kind == "rim") end
        for _, dot in ipairs(cuts) do dot:SetShown(kind == "rim") end
        -- The colour: flat pieces take it as it is; the game's artwork is golden already, and is
        -- drained of that first for any other colour.
        local golden = c == T.GLOW_COLORS.gold
        for i = 1, #plain do plain[i]:SetVertexColor(c[1], c[2], c[3]) end
        for i = 1, #art do
            art[i]:SetDesaturated(not golden)
            if golden then art[i]:SetVertexColor(1, 1, 1) else art[i]:SetVertexColor(c[1], c[2], c[3]) end
        end
        lastKind, lastColor = kind, c
    end
    return top, Pick
end

-- What a plaque is filled with ("filled means now"): only TWIST (gold: act now; EXECUTE too) and the
-- seal that is up after it (green) are filled, each one calm field of its signal's colour with the word dark on it (flat
-- on every spec's tile; the twist tile's own is a little lighter at the top, DueFace). Every other plaque is hollow
-- (PLAQUES.wait, warn, amber, block, run, now at the kit's end): obsidian, a line in its tone, the word light in that
-- tone.
local PLAQUES = {
    twist = { name = "twist", fill = MARK_NOW, text = { 0.071, 0.055, 0.016 } },   -- #FFCF54, #120E04
    swing = { name = "swing", fill = MARK_RUN, text = { 0.016, 0.071, 0.039 } },   -- #3AD078, #04120A
}
M.PLAQUE_INK_ALPHA = 0.96    -- a hollow plaque's obsidian
M.SHINE = 0.38
-- A plaque's colour at its foot and at its top.
local function Lit(c)
    return { c[1] * 0.80, c[2] * 0.74, c[3] * 0.68 }, { c[1] + (1 - c[1]) * 0.18, c[2] + (1 - c[2]) * 0.18, c[3] + (1 - c[3]) * 0.18 }
end
local function PlaqueFill(plate, palette)
    plate.hpPlaque = palette.name
    local key = Solid(plate, "BACKGROUND", { 0, 0, 0 })
    key:SetAllPoints()
    if palette.hollow then
        plate.hpPlaqueKey = key
        -- Hollow: the key line outside, the ink inside it, a one-unit line in the tone inside that (top, bottom, left,
        -- right; S.DecoratePlaque turns a chip's into an edge of two at the left).
        local UI = ns.UI
        plate.hpHollow, plate.hpTone = true, palette.tone
        local ink = Solid(plate, "BORDER", UI and UI.COLOR.ink or { 0.055, 0.067, 0.086 }, M.PLAQUE_INK_ALPHA)
        ink:SetPoint("TOPLEFT", 1, -1)
        ink:SetPoint("BOTTOMRIGHT", -1, 1)
        plate.hpInk = ink
        if UI and UI.Lines then
            plate.hpRim = UI.Lines(plate, palette.line, 1, "ARTWORK", 1, "tlrb", 1)
        end
        return
    end
    -- Lit as the twist tile's: the signal's colour, a little lighter at the top, and a fine light on its upper edge.
    local fill, light = Solid(plate, "ARTWORK", palette.fill), Solid(plate, "ARTWORK", { 1, 1, 1 }, M.SHINE)
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    Blend(fill, Lit(palette.fill))
    light:SetDrawLayer("ARTWORK", 1)
    light:SetPoint("TOPLEFT", 1, -1)
    light:SetPoint("TOPRIGHT", -1, -1)
    light:SetHeight(1)
    plate.hpFill, plate.hpLight = fill, light
end

-- Resolves the hosting plaque's width even inside an AuraContainer button (where face is SetAllPoints(wrap)
-- inside a 1x1 button/container) by walking up to four parents for a plain width > 6.
local function PlaqueWidth(frame)
    local cur = frame
    for _ = 1, 4 do
        if not cur then break end
        if cur.GetWidth then
            local ok, pw = pcall(cur.GetWidth, cur)
            if ok and ns.Plain(pw) and type(pw) == "number" and pw > 6 then return pw end
        end
        cur = cur.GetParent and cur:GetParent() or nil
    end
    return nil
end

-- A word on a plaque: on a filled one dark and plain; on a hollow one light in the plaque's tone with the client's
-- drop shadow. Never under 12
-- (UI.TYPE.MICRO).
-- Sets hpRoom/hpSize from the hosting plate (or sized wrapper) so FitPlaque always keeps native overlays inside their plaque.
local function PlaqueText(plate, word, palette, size)
    local text = plate:CreateFontString(nil, "OVERLAY")
    local fontSize = math.max(M.FIT_MIN, size or M.BADGE_SIZE)
    ns.SetFont(text, fontSize, "")
    if palette.hollow then
        text:SetTextColor(palette.text[1], palette.text[2], palette.text[3])
        text:SetShadowColor(0, 0, 0, 1)
        text:SetShadowOffset(1, -1)
    else
        local ink = palette.text or BADGE_TEXT
        text:SetTextColor(ink[1], ink[2], ink[3])
        text:SetShadowOffset(0, 0)
    end
    text:SetWordWrap(false)
    if text.SetMaxLines then text:SetMaxLines(1) end
    text.hpSize = fontSize
    local pw = PlaqueWidth(plate)
    if pw then text.hpRoom = pw - 6 end
    text:SetText(word)
    return text
end

-- A word kept inside its plaque: a size smaller at a time until it fits the room it has. Its
-- width is only known once the font has loaded, so this is done again when the word is set.
-- hpFull: a name that may be shortened. Where it does not fit at the smallest size either, a short form a player would
-- use stands there (M.SHORT, "RIGHTEOUS"); one that has none, as many of its letters as fit with a period.
-- 12 at the least (the word 14, shrunk to 12 at most, then shortened).
M.FIT_MIN = 12
M.SHORT = {
    RIGHTEOUSNESS = { "RIGHTEOUS", "RIGHT." }, RECHTSCHAFFENHEIT = { "RECHTSCH.", "RECHT." }, GERECHTIGKEIT = { "GERECHT." },
}
-- The word's own width: a name held to its bar (SetWidth) would be measured no wider than that.
local function Wide(text)
    if UIX and UIX.TextWidth then return UIX.TextWidth(text) end
    return text:GetStringWidth() or 0
end
local function FitPlaque(text)
    local room, size = text.hpRoom, text.hpSize
    if type(room) ~= "number" then
        local parent = text.GetParent and text:GetParent()
        local pw = PlaqueWidth(parent)
        if pw then
            room = math.max(16, pw - 6 - (rawget(text, "hpIconTrim") or 0))
            text.hpRoom = room
        end
    end
    if type(room) ~= "number" then return end
    if type(size) ~= "number" then
        size = M.BADGE_SIZE
        text.hpSize = size
    end
    local least = M.FIT_MIN
    if size < least then
        size = least
        text.hpSize = size
    end
    local full = text.hpFull
    if type(full) ~= "string" then full = nil end
    if full then text:SetText(full) end
    ns.SetFont(text, size, "")
    while size > least and Wide(text) > room do
        size = size - 1
        ns.SetFont(text, size, "")
    end
    if not full or Wide(text) <= room then return end
    for _, short in ipairs(M.SHORT[full] or {}) do
        text:SetText(short)
        if Wide(text) <= room then return end
    end
    local letters = {}
    for letter in full:gmatch("[%z\1-\127\194-\244][\128-\191]*") do letters[#letters + 1] = letter end
    for n = #letters - 1, 1, -1 do
        text:SetText(table.concat(letters, "", 1, n) .. ".")
        if Wide(text) <= room then return end
    end
end

-- How far a figure of that size is moved, so that it stands in the middle (UI.FigureDrop).
local function Drop(size)
    return UIX and UIX.FigureDrop and UIX.FigureDrop(size) or 0
end

-- A plaque of its own size, its word in the middle; kept inside it.
local function Plate(parent, palette, word, width, height, size)
    local plate = CreateFrame("Frame", nil, parent)
    plate:SetSize(width, height)
    PlaqueFill(plate, palette)
    local text = PlaqueText(plate, word, palette, size)
    text:SetPoint("CENTER", M.TEXT_NUDGE, M.TEXT_DROP)
    text.hpRoom, text.hpSize = width - 6, size or M.BADGE_SIZE
    FitPlaque(text)
    plate.word = text
    return plate, text
end

-- The look: the plaque as the tile's head, the seal under it, the marks at the foot.
M.PANEL_W, M.PANEL_H, M.PANEL_FIELD = 66, 50, 34
if ns.tileRow then M.PANEL_W, M.PANEL_H, M.PANEL_FIELD = 184, 32, 32 end   -- the row (Specs.lua, S.CARD)
M.WAIT_SHADE = 0.56                     -- a field that waits: drained and darkened, opaque
M.RAISED = UIX and UIX.COLOR and UIX.COLOR.raised or { 0.098, 0.118, 0.153 }

-- A dark ground, a little lighter at the top, with a fine light on its upper edge.
M.LIGHT = UIX and UIX.LIGHT or 0.09
local function Slate(parent, x, y, w, h, top, foot)
    Blend(Piece(parent, "ARTWORK", 0, x, y, w, h), foot, top)
    Piece(parent, "ARTWORK", 1, x, y + h - 1, w, 1):SetVertexColor(1, 1, 1, M.LIGHT)
end
-- A picture with some depth: light on its upper edge, shade at the sides and the foot.
local function Picture(parent, x, y, w, h, zoom, mid)
    -- Empty until it has its picture: a seal the client knows no icon of leaves the dark ground.
    local icon = parent:CreateTexture(nil, "ARTWORK", nil, 1)
    if ns.UI and ns.UI.Unsnap then ns.UI.Unsnap(icon) end
    icon:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", x, y)
    icon:SetSize(w, h)
    Crop(icon, w, h, zoom, mid)
    if UIX and UIX.IconVignette then UIX.IconVignette(parent, icon, 2) end
    return icon
end
-- A word's place in the middle of its plaque: nudged only where it has the room.
local function Settle(text)
    local tile, x, y = unpack(text.hpMid)
    local wide = Wide(text)   -- nothing before the font stands
    text:SetPoint("CENTER", tile, "BOTTOMLEFT", x + (wide > 0 and wide <= text.hpRoom - 6 and M.TEXT_NUDGE or 0), y + Drop(text.hpSize))
end
-- A word in the plaque's field.
local function Word(parent, tile, box, size)
    local text = parent:CreateFontString(nil, "OVERLAY")
    ns.SetFont(text, size, "")
    text.hpSize, text.hpRoom = size, box[3]
    text.hpMid = { tile, box[1] + box[3] / 2, box[2] + box[4] / 2 }
    Settle(text)
    -- One line whatever is measured: a name set before its font stood is measured as nothing.
    -- As wide as the whole plaque: the client draws a word a few units wider than it measures it (M.TEXT_NUDGE), and in a
    -- field two units narrower it cut RIGHTEOUS to "RIGHTEO...".
    text:SetWidth(text.hpRoom)
    text:SetJustifyH("CENTER")
    text:SetWordWrap(false)
    if text.SetMaxLines then text:SetMaxLines(1) end
    return text
end

M.KEEPS = { 0.62, 0.67, 0.75 }   -- the line that runs out: none of the signals' colours, it asks for nothing
-- The same place while building and on TWIST. Each Echo button needs its own native duration binding.
local function EchoTime(parent, style)
    local time = parent:CreateFontString(nil, "OVERLAY")
    ns.SetFont(time, style.time[3], "OUTLINE")
    time:SetPoint("CENTER", parent, "BOTTOMLEFT", style.time[1] + M.TEXT_NUDGE, style.time[2] + Drop(style.time[3]))
    time:SetJustifyH("CENTER")
    time:SetTextColor(1, 1, 1, 1)
    time.hpTimeMid = true
    return time
end
-- The seconds of the copies that wait for the blow, on a frame of their own. to: the tile. Under TWIST they stand on the
-- picture of the seal to switch to; raised, over SWING and over Judgement struck out as well, since the same copies are still
-- to be let go. JUDGE and its countdown cover them (T.JudgeFace).
local function EchoClock(body, style, to)
    local f = CreateFrame("Frame", nil, body)
    f:SetAllPoints(body)
    f.time = EchoTime(f, style)
    function f.Raise(on)
        f:SetFrameLevel(on and T.SeamLevel(to) + M.CLOCK or body:GetFrameLevel() + 1)
    end
    f.Raise(false)
    return f
end

-- Behind those seconds while the blow is waited for: a soft dark middle, so that they read over the red line through
-- Judgement as well. A child of the green face, so it is there with SWING alone.
local function ClockShade(up, style, to)
    local f = CreateFrame("Frame", nil, up)
    f:SetAllPoints(up)
    f:SetFrameLevel(T.SeamLevel(to) + M.CLOCK - 1)
    local mid, y, high = style.time[1], style.pic[2], style.pic[4]
    local solid, soft = 8, 9
    Piece(f, "ARTWORK", 0, mid - solid, y, 2 * solid, high):SetVertexColor(0, 0, 0, M.SHADE)
    if type(_G.CreateColor) ~= "function" then return f end
    local clear, dark = _G.CreateColor(0, 0, 0, 0), _G.CreateColor(0, 0, 0, M.SHADE)
    for i, x in ipairs({ mid - solid - soft, mid + solid }) do
        local side = Piece(f, "ARTWORK", 0, x, y, soft, high)
        if not pcall(side.SetGradient, side, "HORIZONTAL", i == 1 and clear or dark, i == 1 and dark or clear) then side:Hide() end
    end
    return f
end

-- The brackets of a row, inside the picture's corners. Painted as a rim is.
local function Brackets(frame)
    local rim, parts = {}, {}
    for _, c in ipairs({ { "TOPLEFT" }, { "TOPRIGHT" }, { "BOTTOMLEFT" }, { "BOTTOMRIGHT" } }) do
        for _, size in ipairs({ { M.BRACKET, M.BRACKET_THICK }, { M.BRACKET_THICK, M.BRACKET } }) do
            local line = Solid(frame, "OVERLAY", { 1, 1, 1 })
            line:SetPoint(c[1], frame, c[1], 0, 0)
            line:SetSize(size[1], size[2])
            parts[#parts + 1] = line
        end
    end
    function rim.Paint(c) for i = 1, #parts do parts[i]:SetVertexColor(c[1], c[2], c[3]) end end
    return rim
end

-- What stands while copies are stored: the seal, its marks, how long they keep, its name.
local function BaseFace(parent, bar, style)
    local f = {}
    Cell(parent)
    local box, pic, band = style.plaque, style.pic, style.band
    if band then Piece(parent, "BORDER", 0, band[1], band[2], band[3], band[4]):SetVertexColor(INK[1], INK[2], INK[3]) end
    if band then
        -- Hollow, in the tone of what waits.
        Piece(parent, "ARTWORK", 0, box[1], box[2], box[3], box[4]):SetVertexColor(0.36, 0.40, 0.47)
        Piece(parent, "ARTWORK", 1, box[1] + 1, box[2] + 1, box[3] - 2, box[4] - 2):SetVertexColor(INK[1], INK[2], INK[3])
    else
        Slate(parent, box[1], box[2], box[3], box[4], MARK_TRACK, M.RAISED)
    end
    f.icon = Picture(parent, pic[1], pic[2], pic[3], pic[4], 0.18, 0.45)
    -- A row has the seal to switch to at its other end, waiting.
    if style.right then
        local to = style.right
        f.target = Picture(parent, to[1], to[2], to[3], to[4])
        f.target:SetDesaturated(true)
        f.target:SetVertexColor(M.WAIT_SHADE, M.WAIT_SHADE, M.WAIT_SHADE)
    end
    if not band then Piece(parent, "ARTWORK", 0, 1, 1, style.w - 2, 6):SetVertexColor(INK[1], INK[2], INK[3]) end
    Marks(parent, bar, style.box, MARK_NOW)
    local over = CreateFrame("Frame", nil, parent)
    over:SetAllPoints(parent)
    over:SetFrameLevel(bar:GetFrameLevel() + 2)
    f.name = Word(over, over, style.plaque, style.name)
    f.name:SetTextColor(0.90, 0.92, 0.95)
    f.name:SetShadowColor(0, 0, 0, 1)
    f.name:SetShadowOffset(1, -1)
    f.time = EchoTime(over, style)
    return f
end

-- What stands once it is time, over the base: the seal to switch to in full colour, all marks full, and the plaque with its
-- word: a calm field of its signal's colour, a little lighter at the top. kind: "twist" gold, "swing" green.
local function DueFace(parent, kind, style, open)
    local palette, w, h = PLAQUES[kind], style.w, style.h
    local c = palette.fill
    local face = CreateFrame("Frame", nil, parent)
    face:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0)
    face:SetSize(w, h)
    local hug = style.hug
    local pic = style.right or style.pic
    face.icon = Picture(face, pic[1], pic[2], pic[3], pic[4], 0.18, 0.45)
    -- open: the copies under it stay to be seen (T.JudgeFace).
    if not open then
        local full = CreateFrame("StatusBar", nil, face)
        Marks(face, full, style.box, c)
        full:SetMinMaxValues(0, 1)
        full:SetValue(1)
        face.full = full
    end
    -- The plaque: the black line round it is the tile's own.
    local x, y, pw, ph = unpack(style.plaque)
    local sign = CreateFrame("Frame", nil, face)
    sign:SetPoint("BOTTOMLEFT", face, "BOTTOMLEFT", x, y)
    sign:SetSize(pw, ph)
    sign:SetFrameLevel(face:GetFrameLevel() + 4)   -- over the base's word and seconds, whatever stands under it
    sign.hpPlaque = kind
    local text = Word(sign, face, style.plaque, style.due)
    if style.right then
        Piece(sign, "ARTWORK", 0, 0, 0, pw, ph):SetVertexColor(c[1], c[2], c[3])   -- one calm field of its colour
    else
        Blend(Piece(sign, "ARTWORK", 0, 0, 0, pw, ph), Lit(c))
        Piece(sign, "ARTWORK", 1, 0, ph - 1, pw, 1):SetVertexColor(1, 1, 1, M.SHINE)
    end
    text:SetTextColor(palette.text[1], palette.text[2], palette.text[3])
    -- SWING: the seal is up, and only the blow is waited for.
    text:SetText(kind == "twist" and "TWIST" or "SWING")
    Settle(text)
    sign.word = text
    -- The frame round the seal to switch to.
    local frame = CreateFrame("Frame", nil, sign)
    frame:SetPoint("BOTTOMLEFT", face, "BOTTOMLEFT", hug[1], hug[2])
    frame:SetSize(hug[3], hug[4])
    frame.rim = style.right and Brackets(frame) or Rim(frame, hug[5])
    frame.rim.Paint(c)
    -- The corners stay cut whatever the highlight is.
    local cut = CreateFrame("Frame", nil, sign)
    cut:SetAllPoints(face)
    cut:SetFrameLevel(frame:GetFrameLevel() + 3)
    Corners(cut)
    return face, text, frame, sign
end
-- A seal's picture on the pieces that show it. They can hang in the game's own frames: asked again out of a fight only.
local function Dress(pieces, seal)
    for _, piece in pairs(pieces) do ns.Specs.Picture(piece, seal.seal, nil, true) end
end

-- When it is time: the face in gold, and the highlight chosen.
local function ReadyFace(parent, button, style, open)
    local face, text, frame, sign = DueFace(parent, "twist", style, open)
    local hug = style.hug
    local spot = CreateFrame("Frame", nil, parent)
    spot:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", hug[1], hug[2])
    spot:SetSize(hug[3], hug[4])
    spot:SetFrameLevel(face:GetFrameLevel() + 1)
    local top, pick = Glow(spot, button, hug[3], hug[4], M.RIM)
    sign:SetFrameLevel(math.max(sign:GetFrameLevel(), top:GetFrameLevel() + 1))
    frame:SetFrameLevel(sign:GetFrameLevel() + 1)
    -- On the row nothing reaches out of its field: the brackets become the frame.
    local function Choose(kind, color)
        kind = T.RowGlow(kind)
        pick(kind == "rim" and "none" or kind, color)
        frame.rim.Paint(T.GLOW_COLORS[color] or T.GLOW_COLORS.gold)
        frame:SetShown(kind == "rim")
    end
    return { body = face, icon = rawget(face, "icon"), full = rawget(face, "full"), badge = text, glow = Choose, plate = sign, top = frame }
end

-- A seal's name: kept to be fitted again whenever it is set (FitPlaque).
local function SetName(text, name)
    text.hpFull = name
    text:SetText(name)
    FitPlaque(text)
    if rawget(text, "hpMid") then Settle(text) end
end

-- The tile's measures. box: the marks; plaque: its field; name, due: the size of the stored seal's name and of TWIST and
-- SWING; time: the seconds' middle and size; hug: the field of the seal to switch to, and how thick its frame is. It is the
-- only look there is since 1.5.2 ("panel", as it was saved).
T.STYLES = { "panel" }
local STYLE = {
    panel = { w = M.PANEL_W, h = M.PANEL_H, box = { 4, 3, 58, 3 }, plaque = { 1, 34, 64, 15 },
        name = 12, due = 12, time = { 33, 20, 18 }, hug = { 0, 0, M.PANEL_W, M.PANEL_H, 1 },
        pic = { 1, 8, M.PANEL_W - 2, 25 }, slash = { 14, 10, M.PANEL_W - 14, 31 }, sides = { 1, M.PANEL_W - 2 } },
}
-- The row, as it stood until 1.5.1: the seal stored at the left with its time, the seal to switch to at the right, the plaque
-- between them with the marks under it.
if ns.tileRow then
    STYLE.panel = { w = M.PANEL_W, h = M.PANEL_H, box = { 69, 4, 46, 3 }, plaque = { 50, 10, 84, 18 },
        name = 14, due = 14, time = { 22, 16, 16 }, hug = { 140, 0, 44, 32, 1 },
        pic = { 1, 1, 43, 30 }, right = { 140, 1, 43, 30 }, slash = { 149, 6, 175, 26 }, sides = {}, band = { 45, 1, 94, 30 } }
end
local function Style() return STYLE.panel end

-- How far the chosen highlight reaches past the tile, left, right, top and bottom (Glow): the game's
-- proc artwork is drawn at 1.4 times what it lights, the brackets BRACKET_OUT outside it; the rim and none
-- stay within the tile. It lights the seal to switch to alone (hug). What stands beside the tile keeps clear of it
-- (else the highlight lay on Hammer of Wrath's tile).
M.GLOW_OVER = 0.2
local GLOW_REACH = { proc = "art", corners = M.BRACKET_OUT, rim = 0, none = 0 }
-- How far a highlight of the given kind, lighting gw x gh, reaches past it: across, then up and down.
function T.GlowReachFor(kind, gw, gh)
    local reach = GLOW_REACH[kind or ns.db.twistGlow]
    if reach == nil then reach = M.BRACKET_OUT end   -- an unknown kind is drawn as the brackets (Pick)
    if reach == "art" then return math.max(M.GLOW_OVER * gw, M.BRACKET_OUT), math.max(M.GLOW_OVER * gh, M.BRACKET_OUT) end
    return reach, reach
end
-- The seal's display, the tile and Vengeance are one piece: flush, whichever of them are switched on, and as wide on either
-- side of the tile. h: the fields' height; v: their width; y: how far under the tile's middle (it stands higher by its
-- head, all of them on one line at the foot).
local FIELDS = { h = M.PANEL_FIELD, v = M.PANEL_FIELD, y = -(M.PANEL_H - M.PANEL_FIELD) / 2 }
function T.Fields() return FIELDS end
function T.Whole()
    if ns.ClassDisplaysOn() ~= true then return false end
    -- The card of Holy Shock (RetShock.lua) and Ability Card are built alike, their samples too (M.other).
    if M.other or (ns.RetShock ~= nil and ns.RetShock.TileOn ~= nil and ns.RetShock.TileOn() == true) then return true end
    if ns.AbilityCard ~= nil and ns.AbilityCard.ReadyToStand ~= nil and ns.AbilityCard.ReadyToStand("PALADIN") == true then return true end
    return ns.TwistOn ~= nil and ns.TwistOn() == true
end
function T.RowGlow(kind)
    return T.Whole() and kind ~= "proc" and kind ~= "none" and "rim" or kind
end
function T.RowGap()
    if ns.tileRow then return 4 end
    return T.Whole() and T.RowGlow(ns.db.twistGlow) ~= "proc" and 0 or T.SideGap()
end
-- Whether what stands at the tile's right runs on into it, and whether the two are as high.
function T.JoinsRight()
    if not T.Whole() then return false, false end
    return T.RowGap() == 0, T.Fields().h == Style().h
end
-- Vengeance's field at the right of the tile (or of a sample of it), one unit over its line where they join.
function T.PlaceVengeance(frame, to)
    local on, level = T.JoinsRight()
    local fields, over = T.Fields(), on and 1 or 0
    frame:ClearAllPoints()
    frame:SetSize(fields.v + over, fields.h)
    frame:SetPoint("LEFT", to, "RIGHT", T.RowGap() - over, fields.y)
    return on, level
end
local function HugReach(style, x, y)
    local hug = style.hug
    return hug[1] == 0 and x or 0, hug[1] + hug[3] == style.w and x or 0,
        math.max(0, y - (style.h - hug[2] - hug[4])), math.max(0, y - hug[2])
end
function T.GlowReach(kind)
    local style = Style()
    if T.Whole() then kind = T.RowGlow(kind or ns.db.twistGlow) end
    return HugReach(style, T.GlowReachFor(kind, style.hug[3], style.hug[4]))
end
-- The room beside a lit field of gw x gh for the given highlight, as T.SideGap keeps it beside the tile: its
-- reach and two units of air, three at the least (else the bear's highlight lay on
-- Challenging Roar). The second value: the room over it for a label, its reach and two units, the same air.
function T.GlowRoomFor(kind, gw, gh)
    local x, y = T.GlowReachFor(kind, gw, gh)
    return math.max(3, math.ceil(x) + 2), math.max(3, math.ceil(y) + 2)
end
-- The room between the tile and what stands beside it, the same on both sides (Hammer of Wrath
-- as near as the seal's time): the chosen highlight's reach on either side and two units
-- of air, three at the least, as the seal's label always stood.
M.SIDE_MIN = 3
function T.SideGap()
    local l, r = T.GlowReach()
    return math.max(M.SIDE_MIN, math.ceil(math.max(l, r)) + 2)
end
-- The room under the seal's caption over the tile: past the highlight.
local function CaptionGap()
    local _, _, t = T.GlowReach()
    return math.ceil(t) + 1
end
-- A look's measures, as plain numbers.
function T.Measures(key)
    local style = STYLE[key]
    if not style then return nil end
    return { w = style.w, h = style.h, box = { unpack(style.box) }, plaque = { unpack(style.plaque) } }
end

local function Filters(seal)
    return { includeSpellIDs = { [seal.echo] = true } }
end

-- Every look stands on a frame of the addon's own, between the tile and the game's containers, and
-- choosing a look shows that frame and hides the others'. The game's buttons cannot be taken
-- apart, and for a while (after a fight, while the auras on them are secret) the game closes them
-- and everything in them to addon code (Blizzard_AuraContainer: the buttons are made with
-- DenyTaintedAccessWhenAurasAreSecret); a frame of the addon's own can always be hidden. A
-- container switched off is no help on its own either: it keeps showing the aura it had, since it
-- assigns nothing while it is off (ManagedAuraContainer: RefreshFrameAssignments).
-- A look hidden through its containers, after the parts inside the buttons were set, fails
-- where a part is refused: that stops the rest, and the looks chosen before stand over the new one
-- (seen as three TWIST plaques at once).
local looks = {}
-- No copy stored: all of it waiting.
local function Unlit(face)
    if face.icon then
        face.icon:SetDesaturated(true)
        face.icon:SetVertexColor(M.WAIT_SHADE, M.WAIT_SHADE, M.WAIT_SHADE)
    end
    face.name:SetTextColor(MARK_WAIT[1], MARK_WAIT[2], MARK_WAIT[3])
end
-- What stands once the seal to switch to is up and is stayed on: that seal with no copy yet, since from here on its own
-- are stored. SWING is for a seal that only one blow is taken with.
local function FreshFace(parent, style)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    local bar = CreateFrame("StatusBar", nil, f)
    local face = BaseFace(f, bar, style)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    Unlit(face)
    function f.Dress(seal, at)
        Dress({ face.icon }, seal)
        -- The row's other end: the seal this one is left for again.
        if face.target then Dress({ face.target }, sealByKey[ns.db.twistA == seal.key and ns.db.twistB or ns.db.twistA] or seal) end
        LayMarks(bar, at)
        SetName(face.name, T.ShortName(seal))
    end
    f.name, f.target = face.name, face.target
    return f
end
-- The levels of one half of the pattern, from the tile's: its base, its ready face over it,
-- and over all of the ready face the seal to switch to with SWING on green (BuildRule).
M.BAND = 40
-- Over T.SeamLevel, in this order: Judgement struck out, the seconds until the blow, JUDGE.
M.STRUCK, M.CLOCK, M.SAY = 5, 7, 9
M.SHADE = 0.72

local function NewContainer(parent, level)
    local container = CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate")
    container:SetAllPoints(root)
    container:SetFrameLevel(root:GetFrameLevel() + level)
    container:SetEnabled(false)
    container:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None)
    return container
end

-- One half of the pattern: a button the game shows while the echo is up, and over it one whose
-- face the game shows from the set number of stacks.
-- Whole seconds, "26" and not "26 s": the figure on a buff icon.
local function SecondsFormatter()
    if not (C_StringUtil and C_StringUtil.CreateNumericRuleFormatter) then return nil end
    local ok, formatter = pcall(C_StringUtil.CreateNumericRuleFormatter)
    if not ok or not formatter then return nil end
    if not pcall(formatter.SetBreakpoints, formatter, { { threshold = 0, step = 1, format = "%d" } }) then return nil end
    return formatter
end

-- The buffs of a seal of the pattern: its family in SEAL_FAMILIES.
local function SealIDs(seal)
    local ids = {}
    for i = 1, #SEAL_FAMILIES do
        local family = SEAL_FAMILIES[i]
        if family[1] == seal.seal then
            for j = 1, #family do ids[family[j]] = true end
        end
    end
    return ids
end

-- The face that says the seal to switch to is already up: the same seal under a green plaque, SWING, as only the blow is
-- waited for.
-- It lies exactly over TWIST and is the game's to show, from that seal's buff; its container
-- is a child of the ready face, so it is only there while it is time to twist.
-- It stands higher than everything of the ready face (BuildRule).
local function BuildRule(index, style, look)
    -- done: what each part was last set for (ApplyRule); the ready face is built for three.
    local rule = { base = {}, ready = {}, done = { at = 3 }, style = style }
    local base, ready = rule.base, rule.ready
    local seconds = SecondsFormatter()
    local function Time(button, text)
        if seconds and pcall(button.SetDurationText, button, text, { textFormatter = seconds }) then return "sec" end
        return pcall(button.SetDurationText, button, text, {}) and "default" or "off"
    end

    base.container = NewContainer(look, index * M.BAND)
    base.container:AddAuraSlot("Echo", "HELPFUL", {
        candidateFilters = { includeSpellIDs = {} },
        initializeFrame = function(button)
            base.button = button
            button:SetFrameLevel(base.container:GetFrameLevel() + 1)
            button:SetAllPoints(base.container)
            button:EnableMouse(false)
            base.bar = CreateFrame("StatusBar", nil, button)
            local face = BaseFace(button, base.bar, style)
            base.icon, base.name, base.target = face.icon, face.name, face.target
            if base.icon then button:SetIcon(base.icon) end
            button:SetApplicationBar(base.bar, { maxApplications = 3 })
            Time(button, face.time)
        end,
    })

    ready.container = NewContainer(look, index * M.BAND + 5)
    ready.container:AddAuraSlot("Echo", "HELPFUL", {
        candidateFilters = { includeSpellIDs = {} },
        initializeFrame = function(button)
            ready.button = button
            button:SetFrameLevel(ready.container:GetFrameLevel() + 1)
            button:SetAllPoints(ready.container)
            button:EnableMouse(false)
            -- The gate: a bar with nothing to draw, which the game shows from the set stacks on.
            -- The ready face is its child and shows with it.
            ready.gate = CreateFrame("StatusBar", nil, button)
            ready.gate:SetAllPoints(button)
            local face = ReadyFace(ready.gate, button, style)
            ready.icon, ready.full, ready.badge, ready.light = face.icon, face.full, face.badge, face.glow
            -- A row keeps the copies' seconds on the seal they are of, at its left end.
            if not style.right then
                ready.echo = EchoClock(face.body, style, root)
                ready.clock = Time(button, ready.echo.time)
            else
                ready.clock = "base"
            end
            button:SetApplicationBar(ready.gate, { minApplications = 3, maxApplications = 3 })
            -- The seal to switch to, inside this button: made while the button is still being made,
            -- before the game closes it to addon code. Whether a container may live inside a button
            -- of the game's is not known before it is tried.
            pcall(function()
                local armed = CreateFrame("AuraContainer", nil, ready.gate, "CustomAuraContainerTemplate")
                -- Held at its corners, so that the game's layout cannot close it.
                armed:SetPoint("BOTTOMLEFT", ready.gate, "BOTTOMLEFT", 0, 0)
                armed:SetPoint("TOPRIGHT", ready.gate, "TOPRIGHT", 0, 0)
                -- Over everything of the ready face, whatever levels the game gave it.
                armed:SetFrameLevel(math.max(root:GetFrameLevel() + index * M.BAND + 20, face.top:GetFrameLevel() + 2))
                armed:SetEnabled(false)
                armed:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None)
                armed:AddAuraSlot("Seal", "HELPFUL", {
                    candidateFilters = { includeSpellIDs = {} },
                    initializeFrame = function(seal)
                        seal:SetFrameLevel(armed:GetFrameLevel() + 1)
                        seal:SetAllPoints(armed)
                        seal:EnableMouse(false)
                        local up, _, hug = DueFace(seal, "swing", style)
                        ready.armedHug = hug
                        if not style.right then ClockShade(up, style, root) end
                        ready.armedIcon, ready.armedFull = rawget(up, "icon"), rawget(up, "full")
                        ready.armedFace, ready.fresh = up, FreshFace(seal, style)
                        ready.fresh:Hide()
                    end,
                })
                ready.armed = armed
            end)
        end,
    })

    return rule
end

-- One part of applying a rule, done again until it has gone through: the game may refuse a part
-- for a while, and what it refused is tried again (T.Apply) while the other parts go on. key: what
-- the part was last done for; nil, done every time. The first refusal is kept in rule.failed.
local function Step(rule, name, key, fn, ...)
    if key ~= nil and rule.done[name] == key then return true end
    local ok, err = pcall(fn, ...)
    if ok then
        rule.done[name] = key
    else
        rule.done[name] = nil
        rule.failed = rule.failed or (name .. ": " .. tostring(err))
    end
    return ok
end

-- A container told which aura to listen to: off while that changes, switched again after (Switch).
-- Whether it is on is no longer known once this is tried: the switch may have gone through and the
-- filter been refused. So that is forgotten first, and the half stays off (ApplyRule) until the filter
-- is the one wanted. A container switched on again with the filter of before would show that seal's
-- copies: the slot keeps its old filter where the new one is refused, and the container parses by it
-- as it is enabled (Blizzard_CustomAuraContainer.lua:470-478, Blizzard_AuraContainerSlots.lua:298;
-- else twist off and on brings the old filter back).
local function Listen(rule, name, container, slot, filters, key)
    if rule.done[name] == key then return end
    rule.done[name .. ":on"] = nil
    Step(rule, name, key, function()
        container:SetEnabled(false)
        container:SetAuraSlotCandidateFilters(slot, filters)
        container:SetUnit("player")
    end)
end

-- Off: hidden first, then not listening, each tried on its own, so that a refusal of one still lets
-- the other through. Done only once both are.
local function Switch(rule, name, container, on)
    local key = name .. ":on"
    if rule.done[key] == on then return end
    local shown, err1 = pcall(container.SetShown, container, on)
    local enabled, err2 = pcall(container.SetEnabled, container, on)
    if on and shown and not enabled then pcall(container.SetShown, container, false) end
    if shown and enabled then
        rule.done[key] = on
    else
        rule.done[key] = nil
        rule.failed = rule.failed or (key .. ": " .. tostring(shown and err2 or err1))
    end
end

-- Sets what a rule's buttons listen to and show; only what has changed is touched. Returns what the
-- game refused, if anything: tried again later.
-- toAt: how many copies are stored on the seal switched to before it is left again: with one, SWING; with more it is
-- stayed on, and its own count begins.
local function ApplyRule(rule, from, to, at, enabled, toAt)
    rule.failed = nil
    local ready, armed = rule.ready, rule.ready.armed
    local echo = Filters(from)
    Listen(rule, "base", rule.base.container, "Echo", echo, from.key)
    Listen(rule, "ready", ready.container, "Echo", echo, from.key)
    Step(rule, "icon", to.key, function()
        Dress({ ready.icon, ready.armedIcon, rule.base.target }, to)
    end)
    if armed then Listen(rule, "armed", armed, "Seal", { includeSpellIDs = SealIDs(to) }, to.key) end
    Step(rule, "marks", at, function()
        LayMarks(rule.base.bar, at)
        if ready.full then LayMarks(ready.full, at) end
        if ready.armedFull then LayMarks(ready.armedFull, at) end
    end)
    -- Set again every time, as the plaques' words: one written before its font stood stays empty.
    Step(rule, "badge", nil, function()
        ready.badge:SetText("TWIST")
        FitPlaque(ready.badge)
    end)
    local stays = (toAt or 3) .. to.key
    if ready.fresh then
        Step(rule, "stays", nil, function()
            local on = (toAt or 3) > 1
            ready.fresh.Dress(to, toAt or 3)
            ready.fresh:SetShown(on)
            ready.armedFace:SetShown(not on)
            rule.done.staysFor = stays
        end)
    end
    -- A seal that is stayed on counts its own copies from none: the old ones' seconds would read as its own.
    Step(rule, "clock", stays, function() if ready.echo then ready.echo.Raise((toAt or 3) <= 1) end end)
    if rule.base.name then
        Step(rule, "name", nil, function()
            SetName(rule.base.name, T.ShortName(from))
            rule.done.nameFor = from.key
        end)
    end
    Step(rule, "glow", tostring(T.RowGlow(ns.db.twistGlow)) .. tostring(ns.db.twistGlowColor), function()
        ready.light(ns.db.twistGlow, ns.db.twistGlowColor)
        if ready.armedHug then ready.armedHug:SetShown(T.RowGlow(ns.db.twistGlow) == "rim") end
    end)
    Step(rule, "at", at, function() ready.button:SetApplicationBar(ready.gate, { minApplications = at, maxApplications = at }) end)
    Step(rule, "baseAt", at, function() rule.base.button:SetApplicationBar(rule.base.bar, { maxApplications = at }) end)
    -- A half whose parts for the seals set now could not be set yet (the game kept its buttons
    -- closed) stays off until they are: it would show the seal of before, its name, or SWING for the
    -- wrong seal. Rather nothing for a moment than something wrong. Its container is no part of a
    -- button and can always be switched.
    local done = rule.done
    local baseStale = rule.base.name and done.nameFor ~= from.key
    local readyStale = done.icon ~= to.key or (armed and done.armed ~= to.key) or done.at ~= at
        or done.marks ~= at or done.baseAt ~= at or (ready.fresh and done.staysFor ~= stays)
    -- Every container of the half listening to the echo of the seal set now, or none of it shows.
    for _, part in ipairs({ "base", "ready" }) do
        if done[part] ~= from.key then baseStale = true end
    end
    -- One half shows whole or not at all: its copies without the plaque would say it is not time yet.
    enabled = enabled and not (baseStale or readyStale)
    -- The green plaque first: a half that cannot show it when its seal is up would say TWIST when it is done.
    if armed then
        Switch(rule, "armed", armed, enabled)
        if done["armed:on"] ~= enabled then enabled = false end
    end
    Switch(rule, "base", rule.base.container, enabled)
    Switch(rule, "ready", ready.container, enabled)
    rule.enabled = enabled
    return rule.failed
end

function T.MainPlace(scale)
    local x, y = ns.db.tx or 0, ns.db.ty or -190
    if ns.Specs then x, y = ns.Specs.MainPlace("PALADIN") end
    return ns.TwistUnits(x) * (scale or 1), ns.TwistUnits(y) * (scale or 1)
end

local function Place()
    local style = Style()
    root:SetSize(style.w, style.h)
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "CENTER", T.MainPlace())
    root:SetScale(ns.TwistScale())
end

local function Build()
    if not (C_AddOns and C_AddOns.LoadAddOn) then error("C_AddOns is missing") end
    if not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
        local loaded, reason = C_AddOns.LoadAddOn("Blizzard_AuraContainer")
        if not loaded then error("Blizzard_AuraContainer: " .. tostring(reason)) end
    end
    root = CreateFrame("Frame", "HIVECombatTwist", UIParent)
    root:SetFrameStrata("MEDIUM")
    Place()
end

-- The two halves of the pattern in one look. A look is built when it is first chosen and kept:
-- the game's buttons cannot be taken apart, only switched off.
local function Rules(key)
    if not rules[key] then
        local look = CreateFrame("Frame", nil, root)
        look:SetAllPoints(root)
        look.hpLook = key
        looks[key] = look
        -- Only one look is ever shown (its own frame): every look's levels may be the same.
        rules[key] = { BuildRule(1, STYLE[key], look), BuildRule(2, STYLE[key], look) }
    end
    return rules[key]
end

-- A setting changed while the game keeps auras secret is applied once they are not: in combat at
-- its end (OnCombatEnd), and out of it, or where they are still secret as the fight ends, at the
-- next try a second on. Taken once at the end of a fight only, a pattern set then (3 / 1) could
-- stay at the old numbers until the end of a later fight (the tile stayed
-- at 3 / 3).
-- A part the game refused is tried again: every second for a while, then every five seconds, until
-- it has gone through. Tries that stop after a set number leave a change made while
-- the game keeps the buttons closed longer undone until a /reload (seen with the highlight).
M.RETRY, M.RETRY_SLOW, M.SLOW_AFTER = 1, 5, 30
local retryDue, refused = false, 0
local function RetrySoon()
    if retryDue then return end
    retryDue = true
    ns.After(refused < M.SLOW_AFTER and M.RETRY or M.RETRY_SLOW, function()
        retryDue = false
        if pending and not InCombatLockdown() then T.Apply() end
    end)
end

-- One rule's failure (a look built before and its buttons, refused by the game) does not keep the
-- others from taking the settings, the one shown last of all. The first error is kept, as is the
-- first part a rule reported refused.
local applyError
local function Try(fn, ...)
    local ok, res = pcall(fn, ...)
    local err = (not ok and tostring(res)) or (type(res) == "string" and res) or nil
    if err and not applyError then applyError = err end
end

-- One table, not locals: the file's main block stands near Lua's limit of 200 locals.
local check = { recent = {}, next = 1 }

-- Ret / Holy / Prot off-tank Seal of Fury Taunt Guard (in Combat Warnings): when a
-- Paladin is NOT in Prot main-tank mode (no Holy Shield, or protOffTank enabled), shows a red SEAL OF FURY
-- UI.Notice with the Seal of Fury icon in the Combat Warnings column whenever Seal of Fury is active.
local function TwistOn()
    if not ns.ClassDisplaysOn() then return false end
    if ns.TwistOn then return ns.TwistOn() end
    return ns.db ~= nil and ns.db.twist == true
end

-- Pausing a built row must not disarm its native rules. A pull can start
-- before the player unmutes it, when only wrapper alpha may change.
function check.TwistArmed()
    if M.other then return false end
    return TwistOn() or (root ~= nil and ns.TwistOn ~= nil and ns.TwistOn())
end

function check.SealChipOn()
    if not ns.ClassDisplaysOn() then return false end
    if ns.SealChipOn then return ns.SealChipOn() end
    return TwistOn() and ns.db ~= nil and ns.db.sealChip == true
end

function check.RetShockOn()
    return not TwistOn() and ns.RetShock ~= nil and ns.RetShock.TileOn ~= nil and ns.RetShock.TileOn() == true
end

function check.AbilityCardOn()
    return not TwistOn() and ns.AbilityCard ~= nil and ns.AbilityCard.ReadyToStand ~= nil
        and ns.AbilityCard.ReadyToStand("PALADIN") == true
end

-- Host size for the active seal display: the Twist tile, Ability Card, the 21/0/30 Holy Shock Ret tile, or nil when standalone.
function check.SealHostSize()
    if M.other then return unpack(M.other) end
    if check.TwistArmed() then
        local st = Style()
        return st.w, st.h, T.Fields().h
    end
    if check.AbilityCardOn() and ns.AbilityCard.Size then
        local w, h = ns.AbilityCard.Size("PALADIN")
        return w, h, h >= 50 and T.Fields().h or h
    end
    if check.RetShockOn() and ns.RetShock.Size then
        local w, h = ns.RetShock.Size()
        return w, h, T.Fields().h
    end
    return nil, nil, nil
end

function check.EnsureSealRoot()
    if check.sealRoot then return check.sealRoot end
    if not (C_AddOns and C_AddOns.LoadAddOn) then error("C_AddOns is missing") end
    if not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
        local loaded, reason = C_AddOns.LoadAddOn("Blizzard_AuraContainer")
        if not loaded then error("Blizzard_AuraContainer: " .. tostring(reason)) end
    end
    local f = CreateFrame("Frame", "HIVECombatSealRoot", UIParent)
    f:SetFrameStrata("MEDIUM")
    check.sealRoot = f
    return f
end

function check.PlaceSealRoot()
    local f = check.sealRoot
    if not f then return end
    local w, h = check.SealHostSize()
    f:SetSize(w or M.LABEL_W, h or M.LABEL_H)
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", T.MainPlace())
    f:SetScale(ns.TwistScale())
end
T.PlaceSealRoot = check.PlaceSealRoot

function check.TauntGuardConfigured()
    local db = ns.db
    if not (db and ns.sealClass) then return false end
    local S = ns.Specs
    local protTank = S and S.Has and S.Has("holyShield") == true and db.protOffTank ~= true
    return not protTank
end
function check.TauntGuardWanted()
    return check.TauntGuardConfigured() and ns.db.combatWarnings ~= false
end
T.TauntGuardWanted = function() return check.TauntGuardWanted() end
T.TauntGuard = function() return check.tauntGuard end

-- SEAL OF FURY: lives in the unified self-collapsing
-- Combat Warnings stack above specHint.TOPLEFT so absent Seal of Fury takes 0 px and never pushes
-- Consumables or NO AURA away from the anchor.
M.GUARD_W = 104
function check.PlaceTauntGuard(frame)
    if not frame or InCombatLockdown() then return end
    local S = ns.Specs
    if S and S.PlaceWarnStack then S.PlaceWarnStack() end
    local guard = check.tauntGuard
    if guard and guard.stacked and S and S.RelinkWarnStack then
        frame:SetScale(1)
        S.RelinkWarnStack()
        return
    end
    local hintA = S and S.HintAnchor and S.HintAnchor()
    local hintF = hintA and S.AnchorFrame and S.AnchorFrame(hintA)
    local scale = (hintA and S.AnchorScale and S.AnchorScale(hintA)) or (ns.WarningScale and ns.WarningScale()) or 1
    local gap = 4
    frame:SetScale(scale)
    frame:ClearAllPoints()
    local top = S and S.WarnStackTop and S.WarnStackTop()
    if top then
        frame:SetScale(1)
        frame:SetPoint("BOTTOMLEFT", top, "TOPLEFT", 0, gap)
    elseif hintF then
        frame:SetPoint("BOTTOMLEFT", hintF, "TOPLEFT", 0, gap)
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 335, -150 + gap)
    end
end

function check.BuildTauntGuard()
    local S = ns.Specs
    if S and S.EnsureAuraContainer then S.EnsureAuraContainer() end
    local h = (ns.UI and ns.UI.NOTICE and ns.UI.NOTICE.H) or 24
    local step = (S and S.WARN_STEP) or (h + 4)
    local elemH = step + 1
    local ids = SealIDs(sealByKey.fury)
    local guard = { on = false, standalone = true, ids = ids }
    local stackRoot = S and S.WarnStackRoot and S.WarnStackRoot()
    local holder = CreateFrame("Frame", "HIVECombatTauntGuard", stackRoot or UIParent, "DisableUntrustedLayoutScriptsTemplate")
    holder:SetFrameStrata("MEDIUM")
    holder:SetSize(1, 1)
    holder:EnableMouse(false)
    guard.holder = holder

    local util = _G.AnchorUtil
    local axis = util and util.FlowLayoutAxis and util.FlowLayoutAxis.Horizontal
    local flow = util and util.FlowDirection
    local container = CreateFrame("AuraContainer", nil, holder, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
    container:SetFrameLevel(holder:GetFrameLevel() + 1)
    container:SetEnabled(false)
    if CustomAuraContainerAuraProcessingPolicy and container.SetAuraProcessingPolicy then
        container:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None)
    end

    container:SetUnit("player")
    local useGroup = axis and flow and flow.Right and flow.Down
        and type(container.AddAuraGroup) == "function"
        and type(container.SetFlowLayoutAxis) == "function"
    local pillW = M.GUARD_W
    if useGroup then
        container:SetFlowLayoutAxis(axis)
        container:SetFlowLayoutAnchorPoint("TOPLEFT")
        container:SetFlowLayoutGrowthDirection(flow.Right, flow.Down)
        container:SetSize(1, 1)
        container:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, 0)
        container:AddAuraGroup("FuryGuard", "HELPFUL", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = pillW, elementHeight = elemH, elementSpacing = 0 },
            initializeFrame = function(button)
                button:SetFrameLevel(container:GetFrameLevel() + 1)
                button:SetSize(pillW, elemH)
                button:EnableMouse(false)
                if ns.UI and ns.UI.Notice then
                    local notice = ns.UI.Notice(button, { urgent = true })
                    local tex = Icon(sealByKey.fury) or (S and S.SpellTexture and S.SpellTexture("sealOfFury"))
                    local w = notice:SetNotice("SEAL OF FURY", nil, "miss", tex)
                    local nw = (type(w) == "number" and w > 0) and w or pillW
                    notice:SetSize(nw, h)
                    notice:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
                    button:SetSize(nw, elemH)
                    local pop = rawget(notice, "hpPop")
                    if pop and button.AddAuraShownAnimation then pcall(button.AddAuraShownAnimation, button, pop) end
                    guard.plate, guard.text, guard.notice, guard.pillW = notice, notice.text, notice, nw
                else
                    local plate, text = Plate(button, PLAQUES.warn, "SEAL OF FURY", M.GUARD_W, M.BADGE_H, M.BADGE_SIZE)
                    plate:SetSize(M.GUARD_W, h)
                    plate:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
                    guard.plate, guard.text, guard.pillW = plate, text, M.GUARD_W
                end
            end,
        })
        guard.stacked = true
        if S and S.RegisterWarnNode then
            S.RegisterWarnNode("twist_taunt", {
                order = 10,
                mode = "present",
                container = container,
                wrap = holder,
                active = true,
                deferRelink = true,
            })
        end
    else
        holder:SetSize(M.GUARD_W, h)
        container:SetAllPoints(holder)
        container:AddAuraSlot("FuryGuard", "HELPFUL", {
            candidateFilters = { includeSpellIDs = ids },
            initializeFrame = function(button)
                button:SetFrameLevel(container:GetFrameLevel() + 1)
                button:SetAllPoints(container)
                button:EnableMouse(false)
                if ns.UI and ns.UI.Notice then
                    local notice = ns.UI.Notice(button, { urgent = true })
                    notice:SetAllPoints(button)
                    local tex = Icon(sealByKey.fury) or (S and S.SpellTexture and S.SpellTexture("sealOfFury"))
                    local w = notice:SetNotice("SEAL OF FURY", nil, "miss", tex)
                    if type(w) == "number" and w > 0 then holder:SetSize(w, h) end
                    local pop = rawget(notice, "hpPop")
                    if pop and button.AddAuraShownAnimation then pcall(button.AddAuraShownAnimation, button, pop) end
                    guard.plate, guard.text, guard.notice = notice, notice.text, notice
                else
                    local plate, text = Plate(button, PLAQUES.warn, "SEAL OF FURY", M.GUARD_W, M.BADGE_H, M.BADGE_SIZE)
                    plate:SetAllPoints(button)
                    guard.plate, guard.text = plate, text
                end
            end,
        })
    end
    guard.container = container
    if not check.tauntHooked and S and S.OnHintAnchorMove then
        check.tauntHooked = true
        S.OnHintAnchorMove(function()
            if check.tauntGuard and check.tauntGuard.holder then
                check.PlaceTauntGuard(check.tauntGuard.holder)
            end
        end)
    end
    return guard
end

-- Takes the settings: which two seals, and at how many copies each is twisted away from.
-- In combat only the addon's wrappers may change alpha. Native changes wait until the fight is over.
function T.Apply()
    if ns.db and (ns.db.combatHint == false or ns.db.combatWarnings == false) and ns.Specs and ns.Specs.Unhint then
        ns.Specs.Unhint("palBlessing")
        ns.Specs.Unhint("palSeal")
        check.oocBlessing = false
    end
    -- Logged in or reloaded in a fight: the class is taken when it is over, and the tile with it.
    if ns.sealClass == nil then
        pending = true
        return
    end
    if not ns.sealClass then return end
    if root then root:SetAlpha(TwistOn() and 1 or 0) end
    if Restricted() then
        local showSeal = check.SealChipOn()
        if check.sealRoot then check.sealRoot:SetAlpha(showSeal and 1 or 0) end
        if check.activeSeal then
            check.activeSeal.holder:SetAlpha(showSeal and 1 or 0)
            if showSeal and check.activeSeal.on and ns.Specs and ns.Specs.Unhint then
                ns.Specs.Unhint("palSeal")
            end
        end
        check.ApplyTauntGuard(true)
        pending = true
        if T.NoteState then T.NoteState("held: auras secret") end
        if not InCombatLockdown() then RetrySoon() end
        return
    end
    pending = false
    local db = ns.db
    local twistOn = check.TwistArmed()
    applyError = nil
    if not root then
        if not twistOn then
            Try(T.ApplySeal)
            Try(check.ApplyTauntGuard)
            T.error = applyError
            if T.NoteState then
                T.NoteState(T.error and ("refused: " .. tostring(T.error):sub(1, 28))
                    or (check.SealChipOn() and "applied seal" or "applied off"))
            end
            if mover and mover:IsShown() then pcall(T.SetUnlocked, true) end
            if ns.MeleeRange and ns.MeleeRange.Place then pcall(ns.MeleeRange.Place) end
            if ns.RetShock and ns.RetShock.PlaceVengeance then pcall(ns.RetShock.PlaceVengeance) end
            if T.error then
                refused = refused + 1
                pending = true
                RetrySoon()
            else
                refused = 0
            end
            return
        end
        local ok, err = pcall(Build)
        if not ok then
            T.error = tostring(err)
            root = nil
            return
        end
    end
    local a, b = sealByKey[db.twistA] or T.SEALS[1], sealByKey[db.twistB] or T.SEALS[2]
    local ok, err = pcall(function()
        Place()
        root:SetShown(twistOn)
        local chosen = "panel"
        local on = twistOn and a ~= b
        local now = Rules(chosen)
        -- First what is the addon's own and can always be done: the chosen look shown, the others not.
        for key, look in pairs(looks) do look:SetShown(key == chosen) end
        for key, pair in pairs(rules) do
            if key ~= chosen then
                Try(ApplyRule, pair[1], a, b, db.twistAtA or 3, false, db.twistAtB or 3)
                Try(ApplyRule, pair[2], b, a, db.twistAtB or 3, false, db.twistAtA or 3)
            end
        end
        Try(ApplyRule, now[1], a, b, db.twistAtA or 3, on, db.twistAtB or 3)
        Try(ApplyRule, now[2], b, a, db.twistAtB or 3, on, db.twistAtA or 3)
        Try(T.ApplySeal)
        Try(check.ApplyTauntGuard)
    end)
    T.error = (not ok and tostring(err)) or applyError
    if T.NoteState then
        T.NoteState(T.error and ("refused: " .. tostring(T.error):sub(1, 28))
            or ((twistOn and a ~= b) and "applied on" or (twistOn and "same seal" or "applied off")))
    end
    -- The sample that stands for the tile while it is unlocked takes the look and highlight too.
    if mover and mover:IsShown() then pcall(T.SetUnlocked, true) end
    if ns.MeleeRange and ns.MeleeRange.Place then pcall(ns.MeleeRange.Place) end
    if ns.RetShock and ns.RetShock.PlaceVengeance then pcall(ns.RetShock.PlaceVengeance) end
    if ns.TwistJudge then pcall(ns.TwistJudge.Place) end
    -- A part the game refused (its settings not taken): tried again until it has gone through.
    if T.error then
        refused = refused + 1
        pending = true
        RetrySoon()
    else
        refused = 0
    end
end

function T.OnCombatEnd()
    if pending then T.Apply() end
end

-- A tile that is not the game's: its faces as plain frames, for the settings, for moving it and for
-- the preview. "swing": the ready face with SWING in green over TWIST, as once it
-- is up. "empty": no copy stored, all of it waiting. With it stands the row as it is set: the seal's display, Judgement's
-- field (TwistJudge.lua) and Vengeance. opts.seal, opts.veng: false leaves that one to the caller, whose own stands there.
function T.Sample(parent, state, opts)
    opts = opts or {}
    local style = Style()
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(style.w, style.h)
    local db = ns.db
    local a, b = sealByKey[db.twistA] or T.SEALS[1], sealByKey[db.twistB] or T.SEALS[2]
    local at = db.twistAtA or 3
    local due, empty = state == "ready" or state == "swing", state == "empty"
    -- The ready face lies over the base, as in the game.
    local bar = CreateFrame("StatusBar", nil, f)
    local base = BaseFace(f, bar, style)
    if empty then Unlit(base) end
    base.time:SetText((empty or due) and "" or "12")
    f.parts = { time = base.time, bar = bar, name = not due and base.name or nil }
    -- The name measured anew: a font can stand only a moment after the addon loads.
    function f.Refit() if f.parts.name then SetName(base.name, T.ShortName(a)) end end
    local ready, swing
    local function PaintPattern()
        LayMarks(bar, at)
        Dress({ base.icon }, a)
        if base.target then Dress({ base.target }, b) end
        -- Copies being stored: one short of the side's number.
        bar:SetMinMaxValues(0, at)
        bar:SetValue(due and at or empty and 0 or math.max(at - 1, 0))
        f.Refit()
        if ready then
            Dress({ ready.icon }, b)
            if ready.full then LayMarks(ready.full, at) end
        end
        if swing then
            Dress({ rawget(swing, "icon") }, b)
            if rawget(swing, "full") then LayMarks(swing.full, at) end
            if f.parts.fresh then f.parts.fresh.Dress(b, db.twistAtB or 3) end
            if ns.TwistJudge and ns.TwistJudge.Shows() then
                ns.TwistJudge.Sample(f, state)
            elseif rawget(f, "judge") then
                f.judge:Hide()
            end
        end
    end
    if due then
        -- Over the base's own parts, whatever levels they have.
        local face = CreateFrame("Frame", nil, f)
        face:SetAllPoints(f)
        face:SetFrameLevel(f:GetFrameLevel() + 6)
        ready = ReadyFace(face, nil, style)
        f.parts.badge, f.parts.target = ready.badge, ready.icon
        local fresh = state == "swing" and (db.twistAtB or 3) > 1
        if style.right then
            base.time:SetText(fresh and "" or state == "swing" and "7" or "9")
        elseif not fresh then
            local clock = EchoClock(ready.body, style, f)
            clock.Raise(state == "swing")
            f.parts.time = clock.time
            f.parts.time:SetText(state == "swing" and "7" or "9")
        end
        local armed
        if state == "swing" then
            local over = CreateFrame("Frame", nil, face)
            over:SetAllPoints(face)
            over:SetFrameLevel(face:GetFrameLevel() + 20)
            local up, word, frame = DueFace(over, "swing", style)
            swing = up
            f.parts.swing, armed = word, frame
            if not style.right then ClockShade(up, style, f) end
            if fresh then
                -- Stayed on: its own count begins.
                up:Hide()
                f.parts.fresh = FreshFace(over, style)
            end
        end
        f.SetGlow = function(_, kind, color)
            ready.glow(kind, color)
            if armed then armed:SetShown(T.RowGlow(kind) == "rim") end
        end
        f:SetGlow(db.twistGlow, db.twistGlowColor)
    end
    local withSeal, veng
    local seals = opts.reusable and {} or nil
    local function PaintSides()
        withSeal = opts.seal ~= false and check.SealChipOn()
        if seals then
            f.seal = T.UpdateSampleSeal(seals, f, f, withSeal)
        elseif withSeal then
            f.seal = T.SealSample(f, f, nil, nil, nil, state == "swing" and b or nil)
        end
        if opts.veng ~= false and ns.RetShock and ns.RetShock.TwistDocked() then
            veng = veng or ns.RetShock.VengeanceFace(f)
            f.veng = veng
            local face = veng.face
            local on, level = T.PlaceVengeance(veng, f)
            if face and face.cell then JoinLeft(face.cell, face.frame, on, level) end
            veng:Show()
        elseif veng then
            veng:Hide()
            f.veng = nil
        end
    end
    PaintPattern()
    PaintSides()
    -- One sample per face. The preview keeps separate swing and fresh
    -- faces, as only the former has an echo clock.
    if opts.reusable then
        function f:RefreshTile()
            db = ns.db
            a, b = sealByKey[db.twistA] or T.SEALS[1], sealByKey[db.twistB] or T.SEALS[2]
            at = db.twistAtA or 3
            PaintPattern()
            PaintSides()
        end
    end
    function f.Extent()
        local l, r, t, bb = T.SampleExtent(state == "swing" and "ready" or state, withSeal)
        return l, f.veng and T.RowGap() + T.Fields().v or r, t, bb
    end
    return f
end
-- What Judgement says on the tile, in a frame of the addon's own over whatever the game shows there (TwistJudge.lua shows
-- one of the two by its alpha). say: a gold head and its picture, JUDGE or the seal to put up now; the copies stay to be
-- seen under it. no: the picture alone, Judgement in its colours and struck out, under the head that stands there.
function T.JudgeFace(parent, to)
    local style = Style()
    local f = CreateFrame("Frame", nil, parent)
    f:SetFrameLevel(T.SeamLevel(to) + 4)   -- first: what stands in it is set by this
    f:SetSize(style.w, style.h)
    f:EnableMouse(false)
    f.say = CreateFrame("Frame", nil, f)
    f.say:SetAllPoints(f)
    f.say:SetFrameLevel(T.SeamLevel(to) + M.SAY)
    f.say.ready = ReadyFace(f.say, nil, style, true)
    local no = CreateFrame("Frame", nil, f)
    no:SetAllPoints(f)
    no:SetFrameLevel(T.SeamLevel(to) + M.STRUCK)
    local pic, slash = style.right or style.pic, style.slash
    no.icon = Picture(no, pic[1], pic[2], pic[3], pic[4], 0.18, 0.45)
    -- Under the green head its frame runs on at both sides.
    no.sides = {}
    for i, x in ipairs(style.sides) do
        no.sides[i] = Piece(no, "ARTWORK", 3, x, pic[2], 1, pic[4])
        no.sides[i]:SetVertexColor(MARK_RUN[1], MARK_RUN[2], MARK_RUN[3])
    end
    no.slash = {}
    for i, wide in ipairs({ 6, 3 }) do
        local line = no:CreateLine(nil, "OVERLAY", nil, i)
        line:SetThickness(wide)
        line:SetStartPoint("BOTTOMLEFT", no, slash[1], slash[2])
        line:SetEndPoint("TOPRIGHT", no, slash[3] - style.w, slash[4] - style.h)
        if i == 1 then line:SetColorTexture(0, 0, 0, 1) else line:SetColorTexture(M.EMBER[1], M.EMBER[2], M.EMBER[3], 1) end
        no.slash[i] = line
    end
    f.no = no
    -- Ready in a moment: the head dark, the picture gray, how long still in its middle.
    local soon = CreateFrame("Frame", nil, f)
    soon:SetAllPoints(f)
    soon:SetFrameLevel(T.SeamLevel(to) + M.SAY)
    local box = style.plaque
    if style.right then
        Piece(soon, "ARTWORK", 0, box[1], box[2], box[3], box[4]):SetVertexColor(0.36, 0.40, 0.47)
        Piece(soon, "ARTWORK", 1, box[1] + 1, box[2] + 1, box[3] - 2, box[4] - 2):SetVertexColor(INK[1], INK[2], INK[3])
    else
        Slate(soon, box[1], box[2], box[3], box[4], MARK_TRACK, M.RAISED)
    end
    soon.icon = Picture(soon, pic[1], pic[2], pic[3], pic[4], 0.18, 0.45)
    soon.icon:SetDesaturated(true)
    soon.icon:SetVertexColor(0.56, 0.56, 0.56)
    -- The gold frame of TWIST under it, dark while it waits.
    local dark = CreateFrame("Frame", nil, soon)
    if style.right then
        dark:SetPoint("BOTTOMLEFT", soon, "BOTTOMLEFT", style.hug[1], style.hug[2])
        dark:SetSize(style.hug[3], style.hug[4])
        Brackets(dark).Paint({ 0, 0, 0 })
    else
        dark:SetAllPoints(soon)
        Rim(dark, 1).Paint(MARK_TRACK)
    end
    local over = CreateFrame("Frame", nil, soon)
    over:SetAllPoints(soon)
    over:SetFrameLevel(dark:GetFrameLevel() + 2)
    Corners(over)
    local word = Word(over, over, box, style.due)
    word:SetTextColor(0.90, 0.92, 0.95)
    SetName(word, "JUDGE")
    soon.word = word
    soon.time = over:CreateFontString(nil, "OVERLAY")
    ns.SetFont(soon.time, style.time[3], "OUTLINE")
    soon.time:SetPoint("CENTER", over, "BOTTOMLEFT", (style.right and style.right[1] + 21 or style.time[1]) + M.TEXT_NUDGE, style.time[2] + Drop(style.time[3]))
    soon.time:SetTextColor(1, 1, 1)
    soon:SetAlpha(0)
    f.soon = soon
    f.say:SetAlpha(0)
    no:SetAlpha(0)
    return f
end
-- On the empty tile, so under all the game draws: TWIST back to the seal given. The blow under the other seal takes the old
-- copies, and the game draws the new one a frame later; without it the empty tile stood in that gap for a blink.
function T.GapFace(ground, key)
    local face = CreateFrame("Frame", nil, ground)
    face:SetAllPoints(ground)
    face:SetFrameLevel(ground:GetFrameLevel() + 6)
    local ready = ReadyFace(face, nil, Style())
    Dress({ ready.icon }, sealByKey[key])
    if ready.full then LayMarks(ready.full, key == ns.db.twistA and ns.db.twistAtB or ns.db.twistAtA or 3) end
    face:SetAlpha(0)
    face.ready = ready
    return face
end
function T.DressJudgeFace(f, to, swing)
    f:ClearAllPoints()
    f:SetPoint("CENTER", to, "CENTER", 0, 0)
    -- A highlight that reaches out is the game's own tile's already.
    local rim = T.RowGlow(ns.db.twistGlow) == "rim"
    f.say.ready.glow(rim and "rim" or "none", ns.db.twistGlowColor)
    for _, side in ipairs(f.no.sides) do side:SetShown(rim and swing == true) end
end
-- mode: "judge", "soon" (left: the seconds until it is ready), "no", a seal's key (that one is to be put up now), or nil.
function T.PaintJudgeFace(f, mode, judgement, left)
    if mode == "soon" then
        local time = ("%.1f"):format(left or 0)
        if f.soon.said ~= time then f.soon.said = time; f.soon.time:SetText(time) end
    end
    if f.mode == mode then return end
    f.mode = mode
    local seal = mode and sealByKey[mode]
    if seal then
        Dress({ f.say.ready.icon }, seal)
        SetName(f.say.ready.badge, T.ShortName(seal))
    elseif mode == "judge" then
        SetName(f.say.ready.badge, "JUDGE")
        if judgement then f.say.ready.icon:SetTexture(judgement) end
    elseif mode == "no" and judgement then
        f.no.icon:SetTexture(judgement)
    elseif mode == "soon" and judgement then
        f.soon.icon:SetTexture(judgement)
    end
    f.say:SetAlpha(mode and mode ~= "no" and mode ~= "soon" and 1 or 0)
    f.soon:SetAlpha(mode == "soon" and 1 or 0)
    f.no:SetAlpha(mode == "no" and 1 or 0)
end

-- Everything a sample tile is made from, as one key: a sample built for other settings is built
-- anew. Its look, its seals, the number each side twists at, the seal's display and whether it is
-- shown. The highlight is set on it every time it shows (else the settings'
-- samples keep the numbers of before until a /reload).
function T.SampleKey()
    local db = ns.db
    return table.concat({ tostring(db.twistA), tostring(db.twistB), tostring(db.twistAtA),
        tostring(db.twistAtB), tostring(db.sealStyle), tostring(db.sealScale), tostring(db.sealChip), tostring(db.twist), tostring(db.twistJudge),
        tostring(ns.RetShock ~= nil and ns.RetShock.TwistDocked()),
        tostring(db.retShock), tostring(ns.HolyCuesOn(db)), tostring(db.hammer), tostring(db.exorcism), tostring(db.holyWrath),
        tostring(T.SideGap()), tostring(T.Whole()), tostring(CaptionGap()), tostring(check.TauntGuardWanted()),
        -- With Auto selected, learning Unsealed Wrath swaps a seal-only holder for a complete tile.
        tostring(TwistOn()), tostring(check.SealChipOn()), tostring(check.RetShockOn()) }, " ")
end

-- Width and height of the tile in the look that is chosen.
function T.Size()
    local style = Style()
    return style.w, style.h
end

-- Unlocked, a sample tile stands where the real one sits and can be dragged to its place.
-- A paladin's alone: no other class has the tile, and its place (tx, ty) may be another's mover's.
function T.SetUnlocked(unlock)
    if unlock and T.HidePreview then T.HidePreview() end
    if not ns.sealClass then
        if mover then
            mover:EnableMouse(false)
            mover:Hide()
        end
        return
    end
    if not (unlock or mover) then return end
    if not mover then
        mover = CreateFrame("Frame", nil, UIParent)
        mover.twistMover = true
        mover:SetFrameStrata("DIALOG")
        mover:SetMovable(true)
        mover:SetClampedToScreen(true)
        mover:RegisterForDrag("LeftButton")
        local function SaveTwistScreen(sx, sy, skipPropagate)
            local scale = ns.TwistScale()
            if not (type(scale) == "number" and scale > 0) then scale = 1 end
            ns.SetOption("tx", ns.TwistSaved(sx, scale))
            ns.SetOption("ty", ns.TwistSaved(sy, scale))
            T.Apply()
            if ns.Hammer and ns.Hammer.Update then pcall(ns.Hammer.Update) end
            if ns.Specs and ns.Specs.PlaceMains then pcall(ns.Specs.PlaceMains, "PALADIN") end
            if mover and mover:IsShown() then
                mover:ClearAllPoints()
                mover:SetPoint("CENTER", UIParent, "CENTER", T.MainPlace())
            end
            if not skipPropagate and ns.UI and ns.UI.Unlock and ns.UI.Unlock.PropagateDocks then
                pcall(ns.UI.Unlock.PropagateDocks, "@twist")
            end
            if ns.UI and ns.UI.LayMoverTabs then pcall(ns.UI.LayMoverTabs) end
        end
        mover:SetScript("OnMouseDown", function()
            if ns.UI and ns.UI.Unlock then ns.UI.Unlock.Select("@twist") end
        end)
        mover:SetScript("OnDragStart", function(self)
            local locked = ns.UI and ns.UI.CombatLocked and ns.UI.CombatLocked() or (InCombatLockdown and InCombatLockdown() == true)
            if not ns.unlocked or locked then self.dragBlocked = true; return end
            self.dragBlocked = false
            self.dragging = true
            if self.StartMoving then self:StartMoving() end
            if ns.UI and ns.UI.Unlock then ns.UI.Unlock.BeginDrag("@twist") end
        end)
        mover:SetScript("OnHide", function(self)
            if self.dragging then
                self.dragBlocked = true
                if ns.UI and ns.UI.Unlock then ns.UI.Unlock.EndDrag(true) end
            end
            self.dragging = false
            if self.StopMovingOrSizing then self:StopMovingOrSizing() end
        end)
        mover:SetScript("OnDragStop", function(self)
            self.dragging = false
            if self.StopMovingOrSizing then self:StopMovingOrSizing() end
            local locked = ns.UI and ns.UI.CombatLocked and ns.UI.CombatLocked() or (InCombatLockdown and InCombatLockdown() == true)
            if self.dragBlocked or not ns.unlocked or locked then
                self.dragBlocked = false
                if ns.UI and ns.UI.Unlock then ns.UI.Unlock.EndDrag(true) end
                return
            end
            local sx, sy
            if ns.UI and ns.UI.Unlock then sx, sy = ns.UI.Unlock.EndDrag(false) end
            if type(sx) == "number" and type(sy) == "number" and (not ns.Plain or (ns.Plain(sx) and ns.Plain(sy))) then
                SaveTwistScreen(sx, sy)
                if ns.UI and ns.UI.Unlock then ns.UI.Unlock.RefreshToolbar() end
                return
            end
            local scale = self:GetScale() or 1
            local cx, cy = self:GetCenter()
            local ux, uy = UIParent:GetCenter()
            local P = ns.Plain
            if (not P or (P(scale) and P(cx) and P(cy) and P(ux) and P(uy)))
                and type(scale) == "number" and scale > 0 and type(cx) == "number" and type(ux) == "number" then
                SaveTwistScreen(cx * scale - ux, cy * scale - uy)
            end
            if ns.UI and ns.UI.Unlock then ns.UI.Unlock.RefreshToolbar() end
        end)
        mover.saveTwistScreen = SaveTwistScreen
        -- The unlock look of every mover (UI.MoverChrome): gold 0.10, a gold and a black line, the name in
        -- a tab. It stands on a frame of its own around everything the look takes (plaque, seal display, highlight:
        -- hpRoom), the mover itself as large as the tile, so that the samples lie on it as on the real one.
        local chromeFrame = CreateFrame("Frame", nil, mover)
        chromeFrame:SetAllPoints(mover)
        chromeFrame:SetFrameLevel(mover:GetFrameLevel())   -- under the samples, as the mover's own edges were
        mover.chromeFrame = chromeFrame
        -- Its place in UIParent's units from the middle, for the tabs (UI.LayMoverTabs): the frame's own numbers.
        local function Rect()
            local scale = ns.TwistScale()
            local w = (mover.GetWidth and mover:GetWidth()) or Style().w
            local h = (mover.GetHeight and mover:GetHeight()) or Style().h
            local l, r, t, b = unpack(mover.hpRoom or { 0, 0, 0, 0 })
            local cx, cy = T.MainPlace(scale)
            return cx - (w / 2 + l) * scale, cy - (h / 2 + b) * scale, cx + (w / 2 + r) * scale, cy + (h / 2 + t) * scale, scale
        end
        if ns.UI and ns.UI.MoverChrome then
            -- Its tab at the foot: over the tile stands the holy row, which is no mover (Specs.lua, S.MOVER_TABS).
            local chrome = ns.UI.MoverChrome(chromeFrame, { label = L.TWIST_TILE, color = ns.UI.MOVER_EDGE, handle = mover, px = 1, hover = false, rect = Rect,
                tabSide = "below" })
            mover.chrome, mover.bg, mover.edges, mover.label = chrome, chrome.bg, chrome.edges, chrome.label
        else
            -- UI.lua missing until the game restarts: a plain gold ground, its name at 12 over it.
            mover.bg = chromeFrame:CreateTexture(nil, "BACKGROUND")
            mover.bg:SetAllPoints(chromeFrame)
            mover.bg:SetColorTexture(1.000, 0.812, 0.329, 0.10)
            mover.edges = {}
            for i = 1, 4 do
                mover.edges[i] = chromeFrame:CreateTexture(nil, "OVERLAY")
                mover.edges[i]:SetColorTexture(1.000, 0.812, 0.329, 0.85)
            end
            local e = mover.edges
            e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT"); e[1]:SetHeight(1)
            e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT"); e[2]:SetHeight(1)
            e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT"); e[3]:SetWidth(1)
            e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT"); e[4]:SetWidth(1)
            local label = chromeFrame:CreateFontString(nil, "OVERLAY")
            ns.SetFont(label, 12, "OUTLINE")
            label:SetTextColor(0.933, 0.941, 0.953)
            label:SetPoint("BOTTOMLEFT", chromeFrame, "TOPLEFT", 0, 2)
            label:SetText(L.TWIST_TILE)
            mover.label = label
        end
        if ns.UI and ns.UI.Unlock and ns.UI.Unlock.Register then
            local function TileRect()
                local scale = ns.TwistScale()
                local w = (mover.GetWidth and mover:GetWidth()) or Style().w
                local h = (mover.GetHeight and mover:GetHeight()) or Style().h
                local cx, cy = T.MainPlace(scale)
                return cx - (w / 2) * scale, cy - (h / 2) * scale, cx + (w / 2) * scale, cy + (h / 2) * scale, scale
            end
            ns.UI.Unlock.Register({
                key = "@twist", label = L.TWIST_TILE, frame = mover, mover = mover,
                scaleKey = "twistScale",
                getScale = function() return ns.TwistScale() end,
                getRect = TileRect,
                getScreenPos = function()
                    local x, y = T.MainPlace(ns.TwistScale())
                    return math.floor(x + 0.5), math.floor(y + 0.5)
                end,
                setScreenPos = mover.saveTwistScreen,
                resetPos = function()
                    ns.SetOption("tx", ns.FreshOf("tx"))
                    ns.SetOption("ty", ns.FreshOf("ty"))
                    ns.SetOption("twistScale", ns.FreshOf("twistScale"))
                    T.Apply()
                    if ns.Specs and ns.Specs.PlaceMains then pcall(ns.Specs.PlaceMains, "PALADIN") end
                    if ns.Hammer and ns.Hammer.Update then pcall(ns.Hammer.Update) end
                end,
            })
        end
        mover:SetScript("OnEnter", function(self)
            if self.chrome and self.chrome.SetHover then self.chrome.SetHover(true) end
        end)
        mover:SetScript("OnLeave", function(self)
            if self.chrome and self.chrome.SetHover then self.chrome.SetHover(false) end
        end)
        mover:Hide()
    end
    local twistOn = TwistOn()
    local hosted = check.RetShockOn() or check.AbilityCardOn()
    local soloSeal = not twistOn and not hosted and check.SealChipOn()
    local fallback = false
    if unlock and ns.ClassDisplaysOn() and not twistOn and not soloSeal then
        -- No main tile of the paladin stands (twist tile off, no Holy Shock, Protection or Holy tile): this mover
        -- holds the main place for the holy row and the pull reminder.
        local host = ns.Hammer.PullHintDock()
        fallback = not host and (ns.db.combatHint or (ns.Hammer.SampleWidth and ns.Hammer.SampleWidth() or 0) > 0)
    end
    local show = unlock and (twistOn or soloSeal or fallback)
    if check.sealRoot then
        -- Keep sealRoot shown and hide via alpha during unlock so pulling straight from unlock
        -- never calls Show() on an AuraContainer parent under InCombatLockdown().
        check.sealRoot:SetAlpha((check.SealChipOn() and not (unlock and not twistOn)) and 1 or 0)
    end
    if show then
        mover.dragBlocked = false
        mover:ClearAllPoints()
        mover:SetPoint("CENTER", UIParent, "CENTER", T.MainPlace())
        mover:SetScale(ns.TwistScale())
        -- A sample in the look that is chosen now, with the seal's display as it is set; an earlier
        -- one is put away.
        local style = Style()
        local db = ns.db
        if soloSeal then
            local _, sealKey = check.SealStyle()
            local k = check.ShapeScale(M.CAPTION_W)
            local sw = sealKey == "caption" and M.CAPTION_W or M.LABEL_W * k
            local sh = (sealKey == "caption" and M.CAPTION_H or M.LABEL_H) * k
            mover:SetSize(sw, sh)
        else
            mover:SetSize(style.w, style.h)
        end
        local l, r, t, b = 0, 0, 0, 0
        if twistOn then
            local tile = moverTiles.tile
            if tile then
                tile:RefreshTile()
            else
                -- Vengeance has a frame and a mover of its own (RetShock.lua).
                tile = T.Sample(mover, "ready", { veng = false, reusable = true })
                tile:SetAllPoints()
                moverTiles.tile = tile
            end
            tile:SetGlow(db.twistGlow, db.twistGlowColor)
            l, r, t, b = T.SampleExtent("ready", true)
        elseif soloSeal then
            local holder = moverTiles.holder
            if not holder then
                holder = CreateFrame("Frame", nil, mover)
                holder:SetAllPoints()
                holder.shapes = {}
                moverTiles.holder = holder
            end
            holder.seal = T.UpdateSampleSeal(holder.shapes, holder, holder, true, true)
        end
        if moverTiles.tile then moverTiles.tile:SetShown(twistOn) end
        if moverTiles.holder then moverTiles.holder:SetShown(soloSeal) end
        local name = twistOn and L.TWIST_TILE or (soloSeal and (L.SEC_ACTIVE_SEAL or "Active seal") or L.PALADIN_CUES)
        if mover.chrome and mover.chrome.SetLabel then mover.chrome.SetLabel(name) else mover.label:SetText(name) end
        mover.chromeFrame:ClearAllPoints()
        mover.chromeFrame:SetPoint("TOPLEFT", mover, "TOPLEFT", -l, t)
        mover.chromeFrame:SetPoint("BOTTOMRIGHT", mover, "BOTTOMRIGHT", r, -b)
        if mover.SetHitRectInsets then mover:SetHitRectInsets(-l, -r, -t, -b) end
        mover.hpRoom = { l, r, t, b }
    end
    mover:EnableMouse(show)
    mover:SetShown(show)
    -- The names' tabs anew (over their frames, or under where another stands there).
    if show and ns.UI and ns.UI.LayMoverTabs then pcall(ns.UI.LayMoverTabs) end
end

function T.MoverFrame()
    return mover
end

-- The seal that is up, with the tile: how long it still lasts, drawn by the game from the seal
-- buff itself, in one of three shapes that are no second tile. Behind it lies the warning, the
-- same shape in ember, which a fight shows; a seal that is up covers it exactly, so what remains
-- to see in a fight without a seal is the warning. Nothing of the warning may reach beyond the
-- seal's own rectangle.
--
-- The game's container sets its own size to what its layout holds, and a slot is none of that: it
-- collapses to nothing unless two of its corners are held, as the tile's are by SetAllPoints.
--
-- Each seal has a slot of its own, so that its colour can be part of its face: which seal is up
-- is not for the addon to know in a fight.
-- The seal's display and its warning on obsidian with the key line round it; the warning's edge and
-- word in the miss signal (UI.SIGNAL.miss), its word light on dark (8.7 : 1).
M.SEAL_INK = INK
M.EMBER = UIX and UIX.SIGNAL and UIX.SIGNAL.miss.line or { 0.94, 0.18, 0.29 }
-- A warning's word: light ember on the seal's dark ground, as the message cards (dark
-- red on red, "NO SEAL" is hardly readable).
M.WARN_TEXT = UIX and UIX.SIGNAL and UIX.SIGNAL.miss.text or { 1.00, 0.56, 0.60 }
T.SEAL_STYLES = { "label", "caption" }
M.CAPTION_H = 22
-- The label: a field as every other beside a tile (34 square, its seconds in the middle of the picture), the same at the
-- Protection paladin's (Prot.lua), at factor 1.0.
M.LABEL_W, M.LABEL_H = ns.tileRow and 32 or 34, ns.tileRow and 32 or 34
M.LABEL_TIME = 18      -- its seconds, as large as every field's
M.CAPTION_W = 112      -- the caption where it stands alone
local seals = {}       -- by shape: { warn, container, on }
local inFight = false

-- The grounds of the seal's faces, by their frame: kept here, nothing is written on the game's buttons.
check.cells = setmetatable({}, { __mode = "k" })
local function Ground(parent, fill)
    check.cells[parent] = Cell(parent)
    local inner = Solid(parent, "BORDER", fill)
    inner:SetPoint("TOPLEFT", 1, -1)
    inner:SetPoint("BOTTOMRIGHT", -1, 1)
    check.cells[parent].open[1] = inner
end

local function TimeBar(parent, color, vertical)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(color[1], color[2], color[3])
    if vertical then bar:SetOrientation("VERTICAL") end
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    return bar
end

-- A figure above a bar: on a frame of its own, over the bar's.
local function Figure(parent, bar, size)
    local holder = parent
    if bar then
        holder = CreateFrame("Frame", nil, parent)
        holder:SetAllPoints(parent)
        holder:SetFrameLevel(bar:GetFrameLevel() + 2)
    end
    local text = holder:CreateFontString(nil, "OVERLAY")
    ns.SetFont(text, size, "OUTLINE")
    text:SetTextColor(1, 1, 1)
    return text
end

local function MiniIcon(parent, size)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetSize(size, size)
    Crop(icon, size, size)
    return icon
end

-- The warning: the shape on the seal's dark ground with an ember edge, its word in light ember.
-- Returns the word.
local function WarnSpellTex(spellID)
    if ns.UI and ns.UI.SpellTexture then return ns.UI.SpellTexture(spellID) end
    if type(spellID) ~= "number" or not (C_Spell and C_Spell.GetSpellTexture) then return nil end
    local ok, tex = pcall(C_Spell.GetSpellTexture, spellID)
    return (ok and tex ~= nil and (not ns.Plain or ns.Plain(tex))) and tex or nil
end

local function SetWarnIcon(warn, spellID)
    local tex = WarnSpellTex(spellID)
    local box, ic = rawget(warn, "hpIconBox"), rawget(warn, "hpIcon")
    if not box then
        box = CreateFrame("Frame", nil, warn)
        box:SetSize(16, 16)
        box:SetPoint("LEFT", warn, "LEFT", 6, 0)
        Solid(box, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
        ic = box:CreateTexture(nil, "ARTWORK")
        ic:SetPoint("TOPLEFT", 1, -1)
        ic:SetPoint("BOTTOMRIGHT", -1, 1)
        ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        box:Hide()
        warn.hpIconBox, warn.hpIcon = box, ic
    end
    warn.hpWord:ClearAllPoints()
    if tex then
        ic:SetTexture(tex)
        box:Show()
        warn.hpWord:SetPoint("LEFT", box, "RIGHT", 5, M.TEXT_DROP)
        return 20
    end
    ic:SetTexture(nil)
    box:Hide()
    warn.hpWord:SetPoint("CENTER", 1, M.TEXT_DROP)
    return 0
end

-- The warning behind the seal's display: the shape on obsidian with the key line round it, an
-- ember edge of 3 at the left, its word light ember with the client's shadow, kept inside its shape (12 at the least,
-- FitPlaque). The word and the edge stay steady.
M.WARN_EDGE = 3
local function WarnFace(warn, word, size, spellID)
    Ground(warn, M.SEAL_INK)
    local edge = Solid(warn, "ARTWORK", M.EMBER)
    edge:SetPoint("TOPLEFT", 1, -1)
    edge:SetPoint("BOTTOMLEFT", 1, 1)
    edge:SetWidth(M.WARN_EDGE)
    warn.hpEdge = edge
    local text = warn:CreateFontString(nil, "OVERLAY")
    ns.SetFont(text, size, "")
    text:SetPoint("CENTER", (M.WARN_EDGE + 1) / 2 + M.TEXT_NUDGE, Drop(size))
    text:SetTextColor(M.WARN_TEXT[1], M.WARN_TEXT[2], M.WARN_TEXT[3])
    text:SetShadowColor(0, 0, 0, 1)
    text:SetShadowOffset(1, -1)
    text:SetWordWrap(false)
    text.hpSize = math.max(M.FIT_MIN, size)
    warn.hpGround, warn.hpWord = M.SEAL_INK, text
    text:SetText(word)
    if spellID then SetWarnIcon(warn, spellID) end
    return text
end

-- The seal that is missing: the pattern's first; without the twist Command, or Righteousness where that is not known.
function check.MissingSeal()
    local first = TwistOn() and sealByKey[ns.db.twistA]
    if first then return first.seal end
    local known = ns.Specs and ns.Specs.Knows and ns.Specs.Knows("sealOfCommand")
    return known == false and 20154 or 20375
end

-- The seal's field while none is up: the seal's own picture, gray as every place that waits, in a red frame. No word: on
-- one line NO SEAL is wider than the field, and of two lines the client shows the first and dots.
local function MissingSeal(warn, spellID)
    check.cells[warn] = Cell(warn)
    local icon = warn:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    Crop(icon, M.LABEL_W - 2, M.LABEL_H - 2)
    icon:SetTexture(WarnSpellTex(spellID))
    icon:SetDesaturated(true)
    local shade = ns.Specs and ns.Specs.TILE and ns.Specs.TILE.WAIT_SHADE or 0.56
    icon:SetVertexColor(shade, shade, shade)
    check.cells[warn].open[1] = icon
    if UIX and UIX.IconVignette then UIX.IconVignette(warn, icon, 1) end
    local ring = CreateFrame("Frame", nil, warn)
    ring:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
    ring:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
    Rim(ring, 2).Paint(M.EMBER)
    warn.hpMissing, warn.hpRing = icon, ring
end

-- The label's height in its own units (k: its scale). Where the tile is a row (labelH), the label is
-- as high as the row on screen at any seal size (in every style at one
-- height); otherwise its own height, centred on the tile.
local function LabelHeight(k)
    local _, _, row = check.SealHostSize()
    return row and row / (k or 1) or M.LABEL_H
end

-- Whether the seal's display and the twist tile are one piece now: flush beside each other.
function check.Joined(standalone)
    return not standalone and ns.db.sealStyle ~= "caption" and T.Whole() and T.RowGap() == 0
end
function check.Join(frames)
    local on = check.Joined()
    for _, frame in ipairs(frames) do Join(check.cells[frame], on) end
end
-- The seam between the two, over both, where the tile stands: the corners closed in black. Each part lies a point beside the
-- line they share; at the top it reaches into the tile only where both are as high.
function T.Seam(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:EnableMouse(false)
    f.parts = {}
    for i, edge in ipairs({ "TOP", "BOTTOM" }) do
        local down = i == 1 and -1 or 1
        local part = { across = Solid(f, "ARTWORK", { 0, 0, 0 }), under = Solid(f, "ARTWORK", { 0, 0, 0 }) }
        part.across:SetPoint(edge .. "LEFT", f, edge .. "LEFT", 0, 0)
        part.under:SetPoint(edge .. "LEFT", f, edge .. "LEFT", 1, down)
        part.under:SetSize(1, 1)
        f.parts[i] = part
    end
    return f
end
-- to: the tile, or a sample of it.
function T.PlaceSeam(f, to)
    local fields = T.Fields()
    f:SetShown(check.SealChipOn() and check.Joined())
    f:ClearAllPoints()
    f:SetSize(3, fields.h)
    f:SetPoint("LEFT", to, "LEFT", -1, fields.y)
    for i, part in ipairs(f.parts) do
        part.across:SetSize((i == 2 or fields.h == Style().h) and 3 or 2, 1)
    end
end
-- Over the seal's display, whatever level that has (BuildSeal).
function T.SeamLevel(to) return to:GetFrameLevel() + 4 * M.BAND + 8 end

-- place: size and place of the shape's holder against the tile (or a sample of it). The holder
-- carries the size set for the seal as its scale, so k divides what must not grow with it: the
-- gap to the tile, and the side that follows the tile. face: what stands while a seal is up; it
-- returns the icon, the figure and the bar, whichever it has, for the game to fill.
local SEAL_STYLE = {
    -- A field at the tile's left side, as Vengeance's at the other.
    label = {
        place = function(f, to, k, _, _, standalone)
            f:SetSize(M.LABEL_W, standalone and M.LABEL_H or LabelHeight(k))
            if standalone then
                f:SetPoint("CENTER", to, "CENTER", 0, 0)
            else
                local _, hh = check.SealHostSize()
                local yOff = (T.Whole() and (not hh or hh >= 50)) and T.Fields().y or 0
                f:SetPoint("RIGHT", to, "LEFT", -T.RowGap() / k, yOff / k)
            end
        end,
        face = function(parent)
            check.cells[parent] = Cell(parent)
            local icon = parent:CreateTexture(nil, "ARTWORK")
            icon:SetPoint("TOPLEFT", 1, -1)
            icon:SetPoint("BOTTOMRIGHT", -1, 1)
            Crop(icon, M.LABEL_W - 2, M.LABEL_H - 2)
            check.cells[parent].open[1] = icon
            if UIX and UIX.IconVignette then UIX.IconVignette(parent, icon, 1) end
            local time = Figure(parent, nil, M.LABEL_TIME)
            time:SetPoint("CENTER", parent, "CENTER", 0, Drop(M.LABEL_TIME))
            time:SetJustifyH("CENTER")
            time.hpTimeMid = true
            return icon, time, nil
        end,
        warn = function(warn) MissingSeal(warn, 20375) end,
    },
    -- A caption on top of the tile, as wide as it: mini icon, seconds, a line that runs out. A choice
    -- besides the others.
    caption = {
        place = function(f, to, k, _, width, standalone)
            if standalone then
                f:SetSize((M.CAPTION_W) / k, M.CAPTION_H)
                f:SetPoint("CENTER", to, "CENTER", 0, 0)
            else
                f:SetSize(width / k, M.CAPTION_H)
                f:SetPoint("BOTTOMLEFT", to, "TOPLEFT", 0, CaptionGap() / k)
            end
        end,
        face = function(parent, color)
            Ground(parent, M.SEAL_INK)
            local bar = TimeBar(parent, color, false)
            bar:SetPoint("BOTTOMLEFT", M.CAPTION_H + 1, 2)
            bar:SetPoint("BOTTOMRIGHT", -3, 2)
            bar:SetHeight(3)
            local icon = MiniIcon(parent, M.CAPTION_H - 2)
            local time = Figure(parent, bar, 16)
            -- Over the line, not on it.
            local drop = 2 + (ns.UI and ns.UI.FigureDrop and ns.UI.FigureDrop(16) or 0)
            time:SetPoint("LEFT", icon, "RIGHT", 0, drop)
            time:SetPoint("RIGHT", parent, "RIGHT", -1, drop)
            time:SetJustifyH("CENTER")
            return icon, time, bar
        end,
        warn = function(warn) WarnFace(warn, "NO SEAL", M.BADGE_SIZE) end,
    },
}

local function SealStyle()
    local key = SEAL_STYLE[ns.db.sealStyle] and ns.db.sealStyle or "label"
    return SEAL_STYLE[key], key
end
check.SealStyle = SealStyle

-- What 100 % of the Seal size setting stands for.
-- The measures are today's size at 1.0 (the label 56 x 34), the
-- setting itself and what is saved stay.
M.SEAL_BASE = 1
local function SealScale()
    -- On the bar it is one of the fields; its size is the bar's.
    if ns.db.sealStyle ~= "caption" and T.Whole() then return M.SEAL_BASE end
    return math.max(0.6, math.min(2.5, tonumber(ns.db.sealScale) or 1)) * M.SEAL_BASE
end
check.SealScale = SealScale
-- The scale the chosen shape stands at. The caption is as wide as its host, so on a narrow one it grows only as far as
-- NO SEAL and two figures still have room in it. hostW: the host's width, else the one now.
M.CAPTION_MIN = 54      -- the caption's least width in its own units: "NO SEAL" at 12 (44), its edge and air
local function ShapeScale(hostW)
    local k = SealScale()
    if ns.db.sealStyle ~= "caption" then return k end
    return math.min(k, (hostW or check.SealHostSize() or M.CAPTION_W) / M.CAPTION_MIN)
end
check.ShapeScale = ShapeScale

-- A standalone seal keeps its own preference. The icon in a joined row
-- follows the tile, while a caption can only grow to the host's width.
function T.SealSizeLimit()
    if ns.db.sealStyle ~= "caption" then return T.Whole() and 1 or nil end
    local limit = (check.SealHostSize() or M.CAPTION_W) / M.CAPTION_MIN
    if limit < 2.5 then return limit end
end

-- Width occupied on the Twist / Holy Shock tile's left edge by the active seal indicator (in tile units),
-- so Hammer.lua in tileSideDock="left" mode clears the seal cleanly without overlapping.
function T.SealLeftWidth()
    local db = ns.db or {}
    if not check.SealChipOn() or db.sealStyle == "caption" then return 0 end
    local w = check.SealHostSize()
    if not w then return 0 end
    local k = SealScale()
    return M.LABEL_W * k + T.RowGap()
end
-- What the seal's caption takes over the tile, its gap with it (0 for the shapes beside it).
function T.SealTopHeight(hostW)
    if (ns.db or {}).sealStyle ~= "caption" then return 0 end
    return CaptionGap() + M.CAPTION_H * ShapeScale(hostW)
end

local function PlaceSeal(holder, style, to, standalone, hostW, hostH)
    local k = ShapeScale(standalone and M.CAPTION_W or hostW or Style().w)
    holder:ClearAllPoints()
    holder:SetScale(k)
    -- Beside the tile no display is higher than the row's fields.
    local row = hostH == nil or hostH == Style().h
    if row and T.Whole() then hostH = T.Fields().h end
    style.place(holder, to, k, hostH or Style().h, hostW or Style().w, standalone == true)
end

-- The holder is the addon's own frame and takes size, place and scale; warning and container
-- fill it, the container held at its corners so that the game's layout cannot close it.
local function BuildSeal(style, anchorFrame)
    local sRoot = anchorFrame or (TwistOn() and root) or check.EnsureSealRoot()
    local seal = { on = false, host = sRoot, faces = {}, joint = "none" }
    local holder = CreateFrame("Frame", nil, sRoot)
    seal.holder = holder
    local warn = CreateFrame("Frame", nil, holder)
    warn:SetAllPoints(holder)
    style.warn(warn)
    warn:Hide()
    seal.warn, seal.faces[1] = warn, warn

    local container = CreateFrame("AuraContainer", nil, holder, "CustomAuraContainerTemplate")
    container:SetAllPoints(holder)
    container:SetFrameLevel(sRoot:GetFrameLevel() + 4 * M.BAND)
    container:SetEnabled(false)
    container:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None)
    local formatter = SecondsFormatter()
    local running = Enum and Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.RemainingTime
    for i = 1, #SEAL_FAMILIES do
        local family, ids = SEAL_FAMILIES[i], {}
        for j = 1, #family do ids[family[j]] = true end
        container:AddAuraSlot("Seal" .. i, "HELPFUL", {
            candidateFilters = { includeSpellIDs = ids },
            initializeFrame = function(button)
                button:SetFrameLevel(container:GetFrameLevel() + 1)
                button:SetAllPoints(container)
                button:EnableMouse(false)
                local icon, time, bar = style.face(button, family.color, family[1])
                seal.faces[#seal.faces + 1] = button
                if seal.joint ~= "none" then pcall(check.Join, { button }) end
                if icon then
                    button:SetIcon(icon)
                end
                -- A bar the game will not run stays full: the seconds beside it still count.
                if bar then pcall(button.SetDurationBar, button, bar, { direction = running }) end
                if not (formatter and pcall(button.SetDurationText, button, time, { textFormatter = formatter })) then
                    button:SetDurationText(time, {})
                end
            end,
        })
    end
    container:SetUnit("player")
    seal.container = container
    return seal
end

-- Switches the seal's display on or off, in the shape that is chosen. Out of combat only, with
-- T.Apply. A shape is built when it is first chosen and kept, as the tile's looks are.
function T.ApplySeal()
    local visible = check.SealChipOn()
    local style, chosen = SealStyle()
    local on = visible or (seals[chosen] ~= nil and ns.SealChipOn ~= nil and ns.SealChipOn())
    local twistOn = check.TwistArmed()
    local hostW, hostH = check.SealHostSize()
    local standalone = hostW == nil
    local anchorFrame
    if on then
        if twistOn and root then
            anchorFrame = root
            if check.sealRoot then check.sealRoot:Hide() end
        else
            anchorFrame = check.EnsureSealRoot()
            check.PlaceSealRoot()
            anchorFrame:Show()
            anchorFrame:SetAlpha(visible and not ns.unlocked and 1 or 0)
        end
        if not seals[chosen] then seals[chosen] = BuildSeal(style, anchorFrame) end
        local gray = rawget(seals[chosen].warn, "hpMissing")
        if gray then gray:SetTexture(WarnSpellTex(check.MissingSeal())) end
    elseif check.sealRoot then
        check.sealRoot:Hide()
    end
    check.activeSeal = on and seals[chosen] or nil
    local failed
    for key, seal in pairs(seals) do
        local show = on and key == chosen
        -- The holder is the addon's own: shown or hidden whatever the game allows of its buttons.
        if show and anchorFrame and seal.host ~= anchorFrame then
            local okP, errP = pcall(function()
                seal.holder:SetParent(anchorFrame)
                seal.container:SetFrameLevel(anchorFrame:GetFrameLevel() + 4 * M.BAND)
            end)
            if okP then seal.host = anchorFrame else failed = failed or tostring(errP) end
        end
        seal.holder:SetShown(show)
        if show then
            seal.holder:SetAlpha(visible and 1 or 0)
            PlaceSeal(seal.holder, style, anchorFrame, standalone, hostW, hostH)
            -- One piece with the twist tile, or a field of its own.
            local joint = check.Joined(standalone) and "one" or "none"
            if seal.joint ~= joint then
                local ok, err = pcall(check.Join, seal.faces)
                if ok then seal.joint = joint else failed = failed or tostring(err) end
            end
            if rawget(seal.warn, "hpWord") then
                -- Measured anew: the shape's width follows its host and its size.
                seal.warn.hpWord.hpRoom = math.max(16, (PlaqueWidth(seal.holder) or M.LABEL_W) - 6)
                FitPlaque(seal.warn.hpWord)
            end
        end
        if seal.on ~= show then
            local ok, err = pcall(function()
                seal.container:SetEnabled(show)
                seal.container:SetShown(show)
            end)
            if ok then seal.on = show else failed = failed or tostring(err) end
        end
        seal.warn:SetShown(show and inFight)
    end
    return failed
end

function check.ApplyTauntGuard(alphaOnly)
    local on = check.TauntGuardWanted()
    local guard = check.tauntGuard
    if guard then guard.holder:SetAlpha(on and 1 or 0) end
    if alphaOnly or Restricted() then return end
    local failed
    if on and not guard then
        guard = check.BuildTauntGuard()
        check.tauntGuard = guard
    end
    if guard then
        local S = ns.Specs
        -- Keep the existing Fury watcher attached through a global mute.
        -- A Protection main tank still retires it out of combat.
        local armed = on or (guard.on and check.TauntGuardConfigured())
        if guard.stacked and S and S.SetWarnNodeActive then
            S.SetWarnNodeActive("twist_taunt", armed, true)
        end
        guard.holder:SetShown(armed)
        if armed then
            check.PlaceTauntGuard(guard.holder)
            if guard.notice then
                local tex = Icon(sealByKey.fury) or (S and S.SpellTexture and S.SpellTexture("sealOfFury"))
                local okW, w = pcall(guard.notice.SetNotice, guard.notice, "SEAL OF FURY", nil, "miss", tex)
                local h = (ns.UI and ns.UI.NOTICE and ns.UI.NOTICE.H) or 24
                if okW and type(w) == "number" and w > 0 then
                    if guard.stacked then
                        guard.notice:SetSize(w, h)
                    else
                        guard.holder:SetSize(w, h)
                    end
                end
            elseif guard.text then
                pcall(function()
                    guard.text:SetText("SEAL OF FURY")
                    FitPlaque(guard.text)
                end)
            end
        elseif guard.stacked and S and S.RelinkWarnStack then
            S.RelinkWarnStack()
        end
        if guard.on ~= armed then
            local ok, err = pcall(function()
                guard.container:SetEnabled(armed)
                guard.container:SetShown(armed)
            end)
            if ok then guard.on = armed else failed = tostring(err) end
        end
    end
    return failed
end
T.ApplyTauntGuard = function() return check.ApplyTauntGuard() end

-- The reminder at the start of a fight: a paladin who goes in without a blessing, or without a seal
-- where nothing else says so. With the seal's display on, its warning stands behind it for the
-- whole fight, and the reminder does not say it again. Auras are secret in a fight; what is used
-- is what Events.lua read the moment before (ns.buffs), and what it could not read warns of
-- nothing. The reminder stands right of the tile, foot to foot with it as the seal's label on the
-- left (under the tile it lay on the game's buffs), in the warning's look for
-- a few seconds, and goes.
-- It is the addon's own frame, apart from the game's buttons, and is there with the tile off too.
-- NO SEAL takes priority in the warning column. NO BLESSING shares its line with NO AURA.
M.HINT_TIME, M.HINT_GAP, M.HINT_SIZE = 6, 4, 14
M.HINT_H = UIX and UIX.NOTICE and UIX.NOTICE.H or 24
M.HINT_ICON = { ["NO BLESSING"] = 19740, ["NO SEAL"] = 20375 }
local hint
local hintRun = 0

-- A notice: UI.Notice, or without UI.lua (an update without a restart) the warning's face with an icon.
local function NoticePlate(parent)
    if UIX and UIX.Notice then
        local n = UIX.Notice(parent)
        n.hpNotice = true
        return n
    end
    local plate = CreateFrame("Frame", nil, parent)
    plate:SetHeight(M.HINT_H)
    plate.text = WarnFace(plate, "", M.HINT_SIZE)
    function plate:SetNotice(word, _, _, texture)
        self.text:SetText(word or "")
        local extra = texture and SetWarnIcon(self, texture) or 0
        local ok, width = pcall(self.text.GetStringWidth, self.text)
        width = ok and ns.Plain(width) and type(width) == "number" and width or 0
        return math.max(M.W, math.ceil(width) + 14 + extra)
    end
    return plate
end

-- Paints a notice with its word and icon; returns its width.
local function PaintNotice(plate, word)
    local tex = WarnSpellTex(M.HINT_ICON[word] or 19740)
    if plate.hpNotice then return plate:SetNotice(word, nil, "miss", tex, word == "NO SEAL") end
    return plate:SetNotice(word, nil, "miss", M.HINT_ICON[word] or 19740)
end

-- Out-of-combat NO BLESSING reminder inside dungeons & raids (party/raid): stays live while alive,
-- including on a mount, and clears immediately when buffed or leaving the instance.
function T.SyncBlessingOOC()
    local S = ns.Specs
    if not (S and S.Hint and S.Unhint) then return end
    if S.inCombat or InCombatLockdown() then return end
    local db = ns.db
    local want = ns.sealClass == true and db ~= nil and db.combatHint == true and db.combatWarnings ~= false
        and S.InGroupInstance ~= nil and S.InGroupInstance() == true
        and not S.PlayerDead()
    if want and ns.buffs and ns.buffs.blessing == false then
        if not check.oocBlessing or not S.Hinting("palBlessing") then
            S.Hint("palBlessing", "NO BLESSING", nil, "miss", nil, nil, M.HINT_ICON["NO BLESSING"] or 19740)
            check.oocBlessing = true
        end
    elseif check.oocBlessing then
        S.Unhint("palBlessing")
        check.oocBlessing = false
    end
end

function T.CombatHint(entering)
    hintRun = hintRun + 1
    if hint then hint:Hide() end
    local S = ns.Specs
    check.oocBlessing = false
    if S and S.Unhint then
        S.Unhint("palBlessing")
        S.Unhint("palSeal")
    end
    local db = ns.db
    if not entering then
        if T.SyncBlessingOOC then T.SyncBlessingOOC() end
        return
    end
    if not (ns.sealClass and db.combatHint and db.combatWarnings ~= false) then
        T.hintWhy = not ns.sealClass and "class" or "option"
        return
    end
    local buffs = ns.buffs or {}
    local words = {}
    -- A healer or tank using Auto needs only the blessing reminder. Keep the seal reminder for
    -- Ret (Unsealed Wrath, 21/0/30 Holy Shock, or leveling Ret) whenever the persistent seal display is off.
    local twistOn = TwistOn()
    local sealUser
    if ns.PaladinSealUser then
        sealUser = ns.PaladinSealUser()
    else
        sealUser = twistOn or ns.TwistOn("auto")
    end
    if buffs.seal == false and sealUser and not check.SealChipOn() then
        words[#words + 1] = "NO SEAL"
    end
    if buffs.blessing == false then words[#words + 1] = "NO BLESSING" end
    -- For /hc check: what the last fight's start found (unread counts as present: nothing is warned of).
    T.hintWhy = #words > 0 and table.concat(words, "+"):gsub(" ", "_")
        or ("ok:seal=" .. tostring(buffs.seal) .. ",bless=" .. tostring(buffs.blessing))
    if #words == 0 then return end
    -- NO BLESSING and NO SEAL live in the unified Combat Warnings
    -- column (Specs.lua S.Hint) together with NO RIGHTEOUS FURY and NO AURA, apart from the tile.
    if S and S.Hint then
        for i = 1, #words do
            local word = words[i]
            local id = word == "NO SEAL" and "palSeal" or "palBlessing"
            S.Hint(id, word, nil, "miss", M.HINT_TIME, nil, M.HINT_ICON[word] or 19740)
        end
        return
    end
    -- Fallback when Twist.lua is loaded standalone without Specs.lua:
    if not hint then
        hint = CreateFrame("Frame", "HIVECombatHint", UIParent)
        hint:SetFrameStrata("MEDIUM")
        hint:SetSize(M.W, M.HINT_H)
        hint.plates = { NoticePlate(hint), NoticePlate(hint) }
    end
    hint:SetScale(ns.WarningScale and ns.WarningScale() or ns.TwistScale())
    hint:ClearAllPoints()
    local hx, hy = ns.Hammer.HintPlace()
    hint:SetPoint("BOTTOMLEFT", UIParent, "CENTER", hx, hy)
    local widest = 0
    for i, plate in ipairs(hint.plates) do
        local word = words[i]
        if word then
            local pw = PaintNotice(plate, word) or 0
            plate:ClearAllPoints()
            plate:SetPoint("BOTTOMLEFT", hint, "BOTTOMLEFT", 0, (#words - i) * (M.HINT_H + M.HINT_GAP))
            plate:SetWidth(pw)
            widest = math.max(widest, pw)
        end
        plate:SetShown(word ~= nil)
    end
    hint.hpWidth = widest
    hint:Show()
    if UIX and UIX.Arrive then
        for i, plate in ipairs(hint.plates) do if words[i] then UIX.Arrive(plate) end end
    end
    local run = hintRun
    ns.After(M.HINT_TIME, function()
        if run == hintRun then hint:Hide() end
    end)
end

-- A fight starts or ends: the warning behind the seal is the addon's own frame and may be shown.
function T.OnCombat(entering)
    inFight = entering
    if entering and T.HidePreview then T.HidePreview() end
    for _, seal in pairs(seals) do
        seal.warn:SetShown(seal.on and entering)
    end
    T.CombatHint(entering)
end

-- How far a sample reaches past its tile, in the tile's units: left, right, top, bottom. state
-- "ready": its highlight around it; seal: the seal's display beside or above it, at the size set. The settings'
-- stage lays its samples out by this (Options.lua), the unlocked tile's frame shows it, so that nothing
-- of them stands out of either.
-- anySpec: the seal's display counted as the look has it, whether the tile is on for this spec or not (Hammer.lua,
-- RowPlace: the holy row stands at one height in every spec).
function T.SampleExtent(state, seal, anySpec)
    local style = Style()
    local l, r, t, b = 0, 0, 0, 0
    if state == "ready" then
        local gw, gh = style.hug[3], style.hug[4]
        local gx, gy = math.max(0.2 * gw, M.BRACKET_OUT), math.max(0.2 * gh, M.BRACKET_OUT)
        if T.Whole() and T.RowGlow(ns.db.twistGlow) ~= "proc" then gx, gy = 0, 0 end
        l, r, t, b = HugReach(style, gx, gy)
    end
    -- The holy spells stand in their own row over the main place (Hammer.lua, RowPlace), none beside the tile.
    if seal and (anySpec or TwistOn()) and ns.db.sealChip then
        local k, key = SealScale(), select(2, SealStyle())
        if key == "label" then
            l = math.max(l, T.RowGap() + M.LABEL_W * k)
            -- Centred on the tile: what it is higher reaches out half above, half below.
            local over = (LabelHeight(k) * k - style.h) / 2
            t, b = math.max(t, over), math.max(b, over)
        else
            t = math.max(t, T.SealTopHeight(check.SealHostSize() or style.w))
        end
    end
    return l, r, t, b
end

-- The seal's display as plain frames beside a sample tile (or standalone), for the settings: Command, 24 seconds.
-- up: the seal shown, the pattern's first unless given.
local function SealSample(parent, tile, standalone, hostW, hostH, up, shapes)
    local db = ns.db
    local want = standalone and (db and db.sealChip == true) or check.SealChipOn()
    if not want then return nil end
    local style, key = SealStyle()
    local f = shapes and shapes[key]
    local main = up or sealByKey[db.twistA] or T.SEALS[1]
    local color = SEAL_FAMILIES[2].color
    for i = 1, #SEAL_FAMILIES do
        if SEAL_FAMILIES[i][1] == main.seal then color = SEAL_FAMILIES[i].color end
    end
    if not f then
        f = CreateFrame("Frame", nil, parent)
        PlaceSeal(f, style, tile, standalone == true, hostW, hostH)
        f:SetFrameLevel(tile:GetFrameLevel() + 5)
        f.hpCardW, f.hpSeal = M.LABEL_W, true
        local icon, time, bar = style.face(f, color, main.seal)
        f.sampleIcon, f.sampleBar = icon, bar
        if bar then bar:SetValue(0.8) end
        time:SetText("24")
        if shapes then shapes[key] = f end
    else
        PlaceSeal(f, style, tile, standalone == true, hostW, hostH)
        if rawget(f, "sampleBar") then f.sampleBar:SetStatusBarColor(color[1], color[2], color[3]) end
    end
    if rawget(f, "sampleIcon") then f.sampleIcon:SetTexture(Icon(main)) end
    if key == "label" then
        local joined = check.Joined(standalone)
        Join(check.cells[f], joined)
        if joined and not rawget(f, "seam") then
            f.seam = T.Seam(f)
            f.seam:SetFrameLevel(f:GetFrameLevel() + 8)
        end
        if rawget(f, "seam") then T.PlaceSeam(f.seam, tile) end
    end
    return f
end
function T.SealSample(parent, tile, standalone, hostW, hostH, up, shapes)
    -- Beside another tile's sample (Holy Shock's) it is sized and placed by that one, whatever tile this player has.
    M.other = hostH and { hostW, hostH, T.Fields().h } or nil
    local ok, seal = pcall(SealSample, parent, tile, standalone, hostW, hostH, up, shapes)
    M.other = nil
    if not ok then error(seal, 0) end
    return seal
end

-- One icon and one caption per host. Their contents and geometry are mutable.
function T.UpdateSampleSeal(shapes, parent, tile, enabled, standalone, hostW, hostH)
    local active
    if enabled then active = T.SealSample(parent, tile, standalone, hostW, hostH, nil, shapes) end
    for _, f in pairs(shapes) do f:SetShown(f == active) end
    return active
end

-- The copies of a seal the player's swings have stored, as Detect.lua counts them along. When
-- they reach the number set for that seal it is time to twist, and the sound for it plays, once.
-- Detect reports only copies confirmed by own landed results or matching Echoes.
local dueSeal, dueCount, dueOwner
function ns.OnCopies(seal, count, owner)
    local db = ns.db
    if not (ns.sealClass and seal) then return end
    if owner and owner ~= dueOwner then dueSeal, dueCount, dueOwner = nil, nil, owner end
    -- A speculative failed switch must not forget the preceding full stack.
    if count == 0 and seal ~= dueSeal then return end
    local was = (dueSeal == seal) and dueCount or 0
    dueSeal, dueCount = seal, count
    T.copies = nil
    if count > 0 then T.heardAt = ns.Now() end   -- the detection hears this player's blows
    for i = 1, #T.SEALS do
        if Name(T.SEALS[i]) == seal.name then T.copies = { key = T.SEALS[i].key, count = count, at = ns.Now() }; break end
    end
    -- Keep the confirmed cycle current while hidden; showing the tile again
    -- must neither replay an old threshold nor suppress a genuinely new one.
    if not TwistOn() then return end
    local a, b = sealByKey[db.twistA] or T.SEALS[1], sealByKey[db.twistB] or T.SEALS[2]
    -- Match the visual rules: identical sides never ask for a seal change.
    if a == b then return end
    local at = (Name(a) == seal.name and db.twistAtA) or (Name(b) == seal.name and db.twistAtB) or nil
    if at and count >= at and was < at then ns.PlaySoundKey(db.sndTwist) end
end

-- "3 / 3", "3 / 1" or nil: what the two numbers amount to.
function T.Pattern()
    local a, b = ns.db.twistAtA, ns.db.twistAtB
    if a == 3 and b == 3 then return "swap" end
    if a == 3 and b == 1 then return "main" end
    return nil
end

function T.SetPattern(pattern)
    if pattern == "swap" then ns.db.twistAtA, ns.db.twistAtB = 3, 3 end
    if pattern == "main" then ns.db.twistAtA, ns.db.twistAtB = 3, 1 end
end

-- The preview of the window's Preview button: the paladin's own displays where
-- they stand, in the look and with the settings chosen, as plain frames of the addon's own beside the
-- damage cards. The game's buttons are not touched and nothing is registered. Copies being stored
-- (seconds and count, the active seal with its time), then time to twist with the highlight chosen,
-- then the name of the seal that is up; the holy row above. Specs.Preview owns the warnings. Gone
-- after a few seconds, and at once as a fight starts; nothing of it in a fight. A display of the same
-- kind that is up for real is not covered: its preview is left out (an aura that cannot be read counts
-- as up), so that nothing stands twice (else three TWIST plaques at once).
M.PREVIEW_STEP = 2
M.PREVIEW_RESERVE = 1   -- the hard end: the whole run and this much more, whatever became of its steps
local preview, previewRun = nil, 0

local function AuraUp(id)
    local auras = C_UnitAuras
    if not auras then return true end
    if auras.GetPlayerAuraBySpellID then
        local ok, aura = pcall(auras.GetPlayerAuraBySpellID, id)
        if not ok or not ns.Plain(aura) then return true end
        return aura ~= nil
    end
    local okN, name = pcall(C_Spell.GetSpellName, id)
    if not (okN and type(name) == "string" and auras.GetAuraDataBySpellName) then return false end
    local ok, aura = pcall(auras.GetAuraDataBySpellName, "player", name, "HELPFUL")
    if not ok or not ns.Plain(aura) then return true end
    return aura ~= nil
end

-- What an empty tile is made from, as one key.
function T.EmptyKey()
    local db = ns.db
    return table.concat({ tostring(db.twistA), tostring(db.twistB), tostring(db.twistAtA), tostring(db.twistAtB) }, " ")
end
-- Copies of either seal of the pattern are up; true as well where auras are not to be read.
function T.EchoUp()
    local db = ns.db
    local a, b = sealByKey[db.twistA] or T.SEALS[1], sealByKey[db.twistB] or T.SEALS[2]
    return AuraUp(a.echo) or AuraUp(b.echo)
end
-- The real tile is up while copies of a seal of the pattern are stored.
local function RealTile()
    local db = ns.db
    if not (root and root:IsShown() and TwistOn()) then return false end
    local a, b = sealByKey[db.twistA] or T.SEALS[1], sealByKey[db.twistB] or T.SEALS[2]
    return AuraUp(a.echo) or AuraUp(b.echo)
end

-- The real display of the active seal is up while a seal is.
local function RealSeal()
    local host = (TwistOn() and root) or check.sealRoot
    if not (host and host:IsShown() and check.SealChipOn()) then return false end
    for i = 1, #SEAL_FAMILIES do
        for j = 1, #SEAL_FAMILIES[i] do
            if AuraUp(SEAL_FAMILIES[i][j]) then return true end
        end
    end
    return false
end

-- The faces one after the other as in a fight.
function T.PreviewStates()
    return { "build", "ready", "swing" }
end

-- A slider can visit dozens of values in one drag. Keep only the four
-- distinct faces, the two seal shapes and one group per holy spell selection.
local function BuildPreview(states)
    if not preview then
        local style = Style()
        preview = CreateFrame("Frame", "HIVECombatTwistPreview", UIParent)
        preview:SetFrameStrata("TOOLTIP")
        preview:SetScript("OnUpdate", function(self)
            if not self.hpUntil or ns.Now() >= self.hpUntil then T.HidePreview() end
        end)
        preview:SetSize(style.w, style.h)
        preview.parts, preview.faces, preview.seals, preview.spells = {}, {}, {}, {}
    end
    local parts = preview.parts
    for _, part in pairs(parts) do part:Hide() end
    for _, state in ipairs(states) do
        local key = state == "swing" and (ns.db.twistAtB or 3) > 1 and "fresh" or state
        local face = preview.faces[key]
        if face then
            face:RefreshTile()
        else
            face = T.Sample(preview, state, { seal = false, veng = false, reusable = true })
            face:SetAllPoints(preview)
            face:Hide()
            preview.faces[key] = face
        end
        parts[state] = face
    end
    local active = TwistOn()
    local solo = not active and not (check.RetShockOn() or check.AbilityCardOn()) and check.SealChipOn()
    parts.seal = T.UpdateSampleSeal(preview.seals, preview, preview, active or solo, solo)
    if parts.seal then parts.seal:Hide() end
    if ns.Hammer and ns.Hammer.Sample then
        local key = ns.Hammer.SampleKey()
        parts.hammer = preview.spells[key] or ns.Hammer.Sample(preview)
        preview.spells[key] = parts.hammer
    end
end

local function PreviewStep(run, state)
    if run ~= previewRun or not preview then return end
    local db = ns.db
    if InCombatLockdown() then
        preview:Hide()
        return
    end
    local parts = preview.parts
    local tile = TwistOn() and not RealTile()
    -- The faces this run began with: a setting changed meanwhile has other ones, and parts holds only these.
    for _, key in ipairs(preview.states) do parts[key]:SetShown(tile and key == state) end
    -- Only the faces that are time to twist have a highlight. Asked of the one of copies being stored,
    -- the call failed in the client, and the preview stood there ("stuck").
    local sample = parts[state]
    if tile and type(sample.SetGlow) == "function" then sample:SetGlow(db.twistGlow, db.twistGlowColor) end
    if parts.seal then
        parts.seal:SetShown((TwistOn() or (not check.RetShockOn() and not check.AbilityCardOn() and check.SealChipOn())) and not RealSeal())
    end
    local hammer = ns.HolyCuesOn(db) and (parts.hammer and parts.hammer.count or 0) > 0
        and not (ns.Hammer.Showing and ns.Hammer.Showing())
    -- The preview stands at the main place: the holy row over it, as in a fight.
    local _, _, lift = ns.Hammer.RowPlace()
    if parts.hammer then
        parts.hammer:ClearAllPoints()
        -- In the free mode the spells' own anchor holds them, as in a fight (Hammer.lua, SlotPos).
        local specs = ns.Specs
        if specs and specs.SideDockMode and specs.SideDockMode("holySpellsDock") == "free" and ns.Prot and ns.Prot.holyAnchor then
            parts.hammer:SetPoint("CENTER", specs.AnchorFrame(ns.Prot.holyAnchor), "CENTER", 0, 0)
        else
            parts.hammer:SetPoint("BOTTOM", preview, "CENTER", 0, lift)
        end
        parts.hammer:SetShown(hammer)
    end
end

-- Ends the preview, whoever asks: everything of it hangs on the one frame hidden here.
function T.HidePreview()
    previewRun = previewRun + 1
    if preview then
        preview.hpUntil = nil
        preview:Hide()
    end
end

-- One step of a run, and only of the run that is current. A step that fails ends the preview: it
-- never stands half shown with no step left to take it away.
local function PreviewGuard(run, state)
    if run ~= previewRun then return end
    local ok, err = pcall(PreviewStep, run, state)
    if not ok then
        if ns.DEV and ns.Trace then ns.Trace("PRV", "step", state, tostring(err)) end
        if run == previewRun then T.HidePreview() end
    end
end

function T.Preview()
    local db = ns.db
    if not (db and ns.sealClass) or InCombatLockdown() or ns.unlocked then return end
    T.HidePreview()
    if not ns.ClassDisplaysOn() then return end
    local run = previewRun
    local states = T.PreviewStates()
    BuildPreview(states)
    preview:SetScale(ns.TwistScale())
    if preview.parts and preview.parts.hammer and ns.Hammer.Refit then ns.Hammer.Refit(preview.parts.hammer) end
    preview:ClearAllPoints()
    preview:SetPoint("CENTER", UIParent, "CENTER", T.MainPlace())
    -- The hard end, kept by the frame itself while it shows: no timer of the steps is needed for it.
    preview.states = states
    preview.hpUntil = ns.Now() + #states * M.PREVIEW_STEP + M.PREVIEW_RESERVE
    preview:Show()
    PreviewGuard(run, states[1])
    for i = 2, #states do ns.After((i - 1) * M.PREVIEW_STEP, function() PreviewGuard(run, states[i]) end) end
    ns.After(#states * M.PREVIEW_STEP, function() if run == previewRun then T.HidePreview() end end)
    local parts = preview.parts
    return preview:IsShown() and (parts.build:IsShown() or (parts.seal and parts.seal:IsShown())
        or (parts.hammer and parts.hammer:IsShown()))
end

T.L = L

-- ---------------------------------------------------------------------------------------------
-- /hc check (one copy of /hc check finds a fault in every feature). The tile is
-- the game's own containers: what they draw (copies, TWIST, the highlight) is not read back; what is told
-- is what the addon set, why a half stays off, and out of a fight which echo and seal are up. Words and
-- counts only, no amount, no name, nothing secret.
-- ---------------------------------------------------------------------------------------------
function T.Note(what)
    check.recent[check.next] = { at = ns.Now(), what = tostring(what):sub(1, 40) }
    check.next = check.next % 6 + 1
end
-- A decision only where it changed (the tile is applied often).
function T.NoteState(state)
    if state ~= check.state then check.state = state; T.Note(state) end
end

-- An aura of the player's: "up", "no", or "?" while auras are secret or the read failed.
function check.Aura(id)
    local auras = C_UnitAuras
    if not (auras and auras.GetPlayerAuraBySpellID) or Restricted() then return "?" end
    local ok, aura = pcall(auras.GetPlayerAuraBySpellID, id)
    if not ok or not ns.Plain(aura) then return "?" end
    if aura == nil then return "no" end
    local n = aura.applications
    return (ns.Plain(n) and type(n) == "number") and ("up" .. math.min(n, 9)) or "up"
end

function check.FamilyUp(index)
    for j = 1, #SEAL_FAMILIES[index] do
        local r = check.Aura(SEAL_FAMILIES[index][j])
        if r == "?" then return "?" end
        if r ~= "no" then return true end
    end
    return false
end

-- Which seal a cast put up, by its spell ID alone: Command's proc (20424) has the seal's name and is none. A seal
-- outside the pattern's six (Crusader, Martyrdom) is "other"; any other spell nil.
local familyKey = {}
for i = 1, #SEAL_FAMILIES do
    local key = "other"
    for j = 1, #T.SEALS do if T.SEALS[j].seal == SEAL_FAMILIES[i][1] then key = T.SEALS[j].key end end
    for j = 1, #SEAL_FAMILIES[i] do familyKey[SEAL_FAMILIES[i][j]] = key end
end
function T.SealCast(id) return familyKey[id] end
-- The seal up and when it ends, read from the auras while they are open; false where none is, nil where unread.
function T.ReadSeal()
    local auras = C_UnitAuras
    if not (auras and auras.GetPlayerAuraBySpellID) or Restricted() then return nil end
    for id, key in pairs(familyKey) do
        local ok, aura = pcall(auras.GetPlayerAuraBySpellID, id)
        if not ok or not ns.Plain(aura) then return nil end
        if type(aura) == "table" then
            local ends = aura.expirationTime
            return key, ns.Plain(ends) and type(ends) == "number" and ends > 0 and ends or nil
        end
    end
    return false
end
-- Why the tile shows nothing now, or nil where it may show (what the game draws then is its own).
function check.TileWhy(db, a, b)
    if ns.sealClass == nil then return "class:unread" end
    if not ns.sealClass then return "class:notPaladin" end
    if not TwistOn() then
        if ns.TwistMode and ns.TwistMode(db.twist) == "off" then return "option:off" end
        if ns.wrathKnown == false then return "talent:noUnsealedWrath" end
        return "auto:spec"
    end
    if a == b then return "pattern:sameSeal" end
    if not root then return T.error and "build:failed" or "notBuilt" end
    return nil
end

function T.CheckLines()
    local out, db = {}, ns.db or {}
    -- Plain lines, no "SP " and no wrapping: /hc check (Events.lua) wraps each under this piece's name; a line's
    -- own label names its part.
    local function Line(label, parts)
        out[#out + 1] = (label and (label .. ": ") or "") .. table.concat(parts, " ")
    end
    local a, b = sealByKey[db.twistA] or T.SEALS[1], sealByKey[db.twistB] or T.SEALS[2]
    local why = check.TileWhy(db, a, b)
    local style = "panel"
    Line(nil, { "tile=" .. (why and "off" or "on"), "why=" .. (why or "-"), "style=" .. tostring(style),
        "pattern=" .. a.key .. tostring(db.twistAtA or 3) .. "/" .. b.key .. tostring(db.twistAtB or 3)
            .. "(" .. tostring(T.Pattern() or "custom") .. ")",
        "glow=" .. tostring(db.twistGlow) .. "/" .. tostring(db.twistGlowColor) })
    -- What the addon set on each half of the look shown: on, or what keeps it off (stale: a part the game kept closed).
    local halves, clocks = {}, {}
    local pair = rules.panel
    if pair then
        for i, rule in ipairs(pair) do
            local done = rule.done or {}
            local stale = {}
            for _, part in ipairs({ "base", "ready", "icon", "at", "marks", "baseAt", "armed" }) do
                if part ~= "armed" or rule.ready.armed then
                    if done[part] == nil then stale[#stale + 1] = part end
                end
            end
            halves[#halves + 1] = "half" .. i .. "=" .. (rule.enabled and "on" or "off")
                .. (#stale > 0 and ("(unset:" .. table.concat(stale, ","):sub(1, 30) .. ")") or "")
                .. (rule.failed and ("(refused:" .. tostring(rule.failed):sub(1, 24) .. ")") or "")
            clocks[i] = rule.ready.clock or "-"
        end
    else
        halves[1] = "halves=notBuilt"
    end
    local built = 0
    for _ in pairs(looks) do built = built + 1 end
    halves[#halves + 1] = "looks=" .. built
    halves[#halves + 1] = "shown=" .. tostring(root and root:IsShown() == true or false)
    -- A change waiting: the halves show the settings of before until it is taken.
    halves[#halves + 1] = "pending=" .. (pending and (Restricted() and "secret" or "retry") or "no")
    halves[#halves + 1] = "retries=" .. refused .. (retryDue and "(due)" or "")
    halves[#halves + 1] = "unlocked=" .. tostring(mover ~= nil and mover:IsShown() == true)
    if pair then halves[#halves + 1] = "twistTime=" .. table.concat(clocks, "/") end
    Line("state", halves)
    -- Out of a fight: which seal's copies are stored (its echo with the count) and which seal is up;
    -- the phase the tile stands in follows from these. In a fight: "?" (secret).
    local phase = { "echo " .. a.key .. "=" .. check.Aura(a.echo), "echo " .. b.key .. "=" .. check.Aura(b.echo) }
    local up = {}
    local unread = false
    for i = 1, #SEAL_FAMILIES do
        local r = check.FamilyUp(i)
        if r == "?" then unread = true; break end
        if r then up[#up + 1] = (T.SEALS[i] and T.SEALS[i].key or ("f" .. i)):sub(1, 6) end
    end
    phase[#phase + 1] = "sealUp=" .. (unread and "?" or (#up > 0 and table.concat(up, ",") or "none"))
    local secret = Restricted()
    phase[#phase + 1] = "auras=" .. (secret and "secret" or "readable")
    Line("phase", phase)
    -- The seal's display beside the tile, Taunt Guard, and the reminder at a fight's start.
    local _, sealKey = SealStyle()
    local chip = seals[sealKey]
    local guard = check.tauntGuard
    local sealOn = check.SealChipOn()
    local sealMode = not sealOn and "off" or (TwistOn() and "twist" or (check.RetShockOn() and "retShock" or "solo"))
    Line("seal", { "chip=" .. (sealOn and "on" or "off") .. "(" .. sealMode .. ")", "style=" .. tostring(sealKey),
        "built=" .. tostring(chip ~= nil), "enabled=" .. tostring(chip ~= nil and chip.on == true),
        "warn=" .. tostring(chip ~= nil and chip.warn:IsShown() == true), "fight=" .. tostring(inFight),
        "tauntGuard=" .. (check.TauntGuardWanted() and (guard and guard.on and "on" or "pending") or "off"),
        "hint=" .. (db.combatHint and "on" or "off") .. "(" .. tostring(T.hintWhy or "none") .. ")" })
    -- What the look draws now (the marks, the time's place, the seal's size, the band, the notices).
    local st = Style()
    local marks = st.box[3] .. "x" .. st.box[4]
    local specHint = ns.Specs and ns.Specs.HintPlate
        and (ns.Specs.HintPlate("palSeal") or ns.Specs.HintPlate("palBlessing"))
    local hintKind = (specHint and specHint.hpNotice and "notice")
        or ((hint and hint.plates and hint.plates[1].hpNotice) and "notice")
        or (hint and "plate" or "notBuilt")
    local hintW = (specHint and specHint:IsShown() == true and specHint.GetWidth and math.floor((specHint:GetWidth() or 0) + 0.5))
        or (hint and hint:IsShown() == true and (hint.hpWidth or 0)) or 0
    local guardW = (guard and guard.holder and guard.holder.GetWidth and math.floor((guard.holder:GetWidth() or M.GUARD_W) + 0.5)) or M.GUARD_W
    local guardH = (ns.UI and ns.UI.NOTICE and ns.UI.NOTICE.H) or M.BADGE_H
    -- The seal as it is drawn: the caption is as wide as its host and stops growing where that has no more room.
    local k = check.ShapeScale()
    local w, h = M.LABEL_W, LabelHeight(k)
    if sealKey == "caption" then
        w, h = (check.SealHostSize() or M.CAPTION_W) / k, M.CAPTION_H
    end
    Line("look", { "marks=" .. marks, "time=mid", ("seal=%dx%d@%.2f"):format(w, h, k),
        "joint=" .. tostring(chip ~= nil and chip.joint or "none"),
        "hint=" .. hintKind .. "(" .. tostring(hintW) .. ")",
        "guard=" .. guardW .. "x" .. guardH })
    if T.error then Line("error", { ns.ErrorText(T.error):sub(1, 70) }) end
    local list = {}
    for i = 0, 5 do
        local e = check.recent[((check.next - 1 - i - 1) % 6) + 1]
        if e then list[#list + 1] = string.format("%.0fs:%s;", math.min(9999, ns.Now() - e.at), e.what) end
    end
    if #list > 0 then Line("last", list) end
    return out
end

-- The tile's pieces for the spec features' tiles (Specs.lua, S.Kit), so that they look as this tile
-- does: the plaque with its words, the highlight of the Tile look page, the icon's crop. Plaques beyond
-- TWIST's yellow and the armed seal's green are hollow, each in one signal (ns.UI.SIGNAL): wait (slate, a
-- wait: STRIKE 3), warn (ember, a warning: TAUNTS, the chips), amber (only just: SHIELD), block (sky, a guard: SPELL
-- BLOCK), run (emerald, running: BLOCK while Shield Block holds) and now (gold, a tip that is no action: MARK). The old
-- names stay; miss and guard are the same plaques under the signals' names.
local function Hollow(name, tone)
    local signal = ns.UI and ns.UI.SIGNAL and ns.UI.SIGNAL[tone]
        or { line = { 0.290, 0.322, 0.384 }, text = { 0.765, 0.788, 0.831 } }
    return { name = name, hollow = true, tone = tone, line = signal.line, text = signal.text }
end
PLAQUES.wait = Hollow("wait", "wait")
PLAQUES.warn = Hollow("warn", "miss")
PLAQUES.amber = Hollow("amber", "amber")
PLAQUES.block = Hollow("block", "guard")
PLAQUES.run = Hollow("run", "run")
PLAQUES.now = Hollow("now", "now")
PLAQUES.miss, PLAQUES.guard = PLAQUES.warn, PLAQUES.block
-- A row tile's ground, as the twist row's: black with cut corners, dark between the icons at its ends (icon: how wide).
local function RowGround(parent, icon)
    local cell = Cell(parent)
    local ground, light = Solid(parent, "BORDER", INK), Solid(parent, "ARTWORK", { 1, 1, 1 }, M.LIGHT)
    ground:SetPoint("TOPLEFT", icon + 1, -1)
    ground:SetPoint("BOTTOMRIGHT", -(icon + 1), 1)
    Blend(ground, INK, M.RAISED)
    light:SetPoint("TOPLEFT", icon + 1, -1)
    light:SetPoint("TOPRIGHT", -(icon + 1), -1)
    light:SetHeight(1)
    cell.middle = ground
    return cell
end
-- A field that is no picture all over: the same ground with an icon of the given width at its left, or none.
local function Plain(parent, icon)
    local cell = Cell(parent)
    local ground, light = Solid(parent, "BORDER", INK), Solid(parent, "ARTWORK", { 1, 1, 1 }, M.LIGHT)
    ground:SetPoint("TOPLEFT", 1, -1)
    ground:SetPoint("BOTTOMRIGHT", -1, 1)
    Blend(ground, INK, M.RAISED)
    light:SetPoint("TOPLEFT", icon or 1, -1)
    light:SetPoint("TOPRIGHT", -1, -1)
    light:SetHeight(1)
    if icon then
        local line = Solid(parent, "ARTWORK", { 0, 0, 0 })
        line:SetPoint("TOPLEFT", icon - 1, -1)
        line:SetPoint("BOTTOMLEFT", icon - 1, 1)
        line:SetWidth(1)
    end
    return cell
end
-- A field beside another one, flush with it: its frame lies over that one's line, and it fills the steps which that
-- one's cut corners leave. at: "left", "right" or "both", where a neighbour stands, or nil for a field alone; level: they are as high.
local function JoinAt(cell, frame, at, level)
    if not cell.steps then
        local steps = {}
        for i, p in ipairs({ { "BOTTOMRIGHT", "BOTTOMLEFT" }, { "TOPRIGHT", "TOPLEFT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "TOPRIGHT" } }) do
            local step = Solid(frame, "BACKGROUND", { 0, 0, 0 })
            step:SetPoint(p[1], frame, p[2], 0, 0)
            step:SetSize(1, 1)
            steps[i] = step
        end
        cell.steps = steps
    end
    local left, right = at == "left" or at == "both", at == "right" or at == "both"
    Ends(cell, not left, not right)
    cell.steps[1]:SetShown(left); cell.steps[2]:SetShown(left and level == true)
    cell.steps[3]:SetShown(right); cell.steps[4]:SetShown(right and level == true)
end
-- The fields at a row's two ends (S.Field): cut corners outside, square where the row goes on.
local function RowEnds(left, right)
    if left and rawget(left, "hpCell") then Ends(left.hpCell, true, false) end
    if right and rawget(right, "hpCell") then Ends(right.hpCell, false, true) end
end
T.Kit = {
    RowGround = RowGround, Plain = Plain, RowEnds = RowEnds, Ends = Ends, Corners = Corners, Blend = Blend, RAISED = M.RAISED, LIGHT = M.LIGHT,
    Solid = Solid, Crop = Crop, Glow = Glow, Plate = Plate, PlaqueFill = PlaqueFill, PlaqueText = PlaqueText,
    FitPlaque = FitPlaque, PLAQUES = PLAQUES, EMERALD = EMERALD, YELLOW = YELLOW, SILVER = SILVER, EMPTY = EMPTY,
    BADGE_H = M.BADGE_H, BADGE_SIZE = M.BADGE_SIZE, TEXT_DROP = M.TEXT_DROP, TEXT_NUDGE = M.TEXT_NUDGE, MissingSeal = MissingSeal,
    FIT_MIN = M.FIT_MIN, Cell = Cell, JoinLeft = JoinLeft, Join = JoinAt, Rim = Rim, Lit = Lit, INK = INK, TRACK = MARK_TRACK, SHINE = M.SHINE,
    -- Whether a plate was filled hollow (PlaqueFill with a hollow palette), and with which signal.
    IsHollow = function(plate) return type(plate) == "table" and rawget(plate, "hpHollow") == true end,
    ToneOf = function(plate) return type(plate) == "table" and rawget(plate, "hpTone") or nil end,
    GlowReach = function(...) return T.GlowReachFor(...) end, GlowRoom = function(...) return T.GlowRoomFor(...) end,
}
