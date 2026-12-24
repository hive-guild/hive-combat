-- Twist.lua: the twist tile, a paladin's rotation helper for Unsealed Wrath.
--
-- One tile in the HUD. While copies of a seal are stored (its "echo" buff) it shows that seal with
-- the number stored and a strip of three fields. Once as many are stored as the player set for that
-- seal, the tile turns into the seal to switch to, with a gold glow and a TWIST badge, and stays
-- so until the swing with the new seal sets the copies off.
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
M.FIELD_W, M.FIELD_H = 18, 5     -- the strip: three fields between one-unit lines
M.ZOOM = 0.30           -- how much of an icon's edge is cut away
M.BADGE_H, M.BADGE_SIZE = 18, 14   -- the plaque: room above and below its word

local SILVER   = { 0.80, 0.80, 0.83 }
local EMPTY    = { 0.16, 0.16, 0.16 }
local EMERALD  = { 0.30, 0.86, 0.52 }
local YELLOW   = { 1.00, 0.80, 0.30 }   -- time to twist: the plaque and, with the pips, the marks under it
local BADGE_TEXT = { 0.055, 0.063, 0.055 }
-- The copies are marks, the signals' colours on the track (UI.SIGNAL; the old ones without UI.lua). Stored:
-- slate's light (wait), time to twist: gold (now), swung: emerald (run). The kit keeps its YELLOW/EMERALD/SILVER/EMPTY.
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
local Seconds           -- defined with the faces, used by all of them
M.TIME_SIZE = 16     -- how long the stored copies keep, in the middle of the icon
-- Words on a plaque, by the house font's own middle as figures are (UI.FigureDrop at the word's 14: HIVE Highway 0,
-- Overpass -1, the -1 once measured in the client), so that a word and a figure stand alike.
M.TEXT_DROP = (ns.UI and ns.UI.FigureDrop) and ns.UI.FigureDrop(M.BADGE_SIZE) or -1
local moverTiles = {}   -- the sample the mover shows, one per look
-- "Judgement first" on Command's side (decided in TwistJudge.lua): its native faces, the
-- palette and mark colour they are drawn with, and what the addon last set (J.Set).
local J = {}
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

-- An icon cut to a shape of w by h, its edge zoomed away.
local function Crop(texture, w, h)
    w, h = w or M.W, h or M.H
    local wide, tall = 1 - M.ZOOM, (1 - M.ZOOM) * h / w
    if tall > wide then wide, tall = (1 - M.ZOOM) * w / h, 1 - M.ZOOM end
    texture:SetTexCoord(0.5 - wide / 2, 0.5 + wide / 2, 0.5 - tall / 2, 0.5 + tall / 2)
end

-- A strip of fields, black lines between and around them. bar: what fills it. Three fields as
-- made; Fields lays it out again for as many as it takes to be time (at 3 / 1
-- the side that twists at one showed one field of three, which read as copies still to store).
-- fieldW, left, bottom: how wide a field of three is and where the strip starts; the tile's foot
-- unless given. Its width stays whatever the number.
-- gap: the black between two fields (1; the row's marks 2: 3 high, 2 apart, one black carrier round them).
local function Strip(parent, bar, color, fieldW, left, bottom, fieldH, gap)
    fieldW, left, bottom, fieldH, gap = fieldW or M.FIELD_W, left or 1, bottom or 1, fieldH or M.FIELD_H, gap or 1
    local width = 3 * fieldW + 2 * gap
    local back = Solid(parent, "BORDER", { 0, 0, 0 })
    back:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", left - 1, bottom - 1)
    back:SetSize(width + 2, fieldH + 2)
    local strip = { parent = parent, left = left, bottom = bottom, width = width, fieldH = fieldH, gap = gap, empties = {}, lines = {} }
    for i = 0, 2 do
        local empty = Solid(parent, "ARTWORK", MARK_TRACK)
        empty:SetSize(fieldW, fieldH)
        empty:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", left + i * (fieldW + gap), bottom)
        strip.empties[i + 1] = empty
    end
    bar:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", left, bottom)
    bar:SetSize(width, fieldH)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(color[1], color[2], color[3])
    -- The lines between the fields lie over the fill.
    local lines = CreateFrame("Frame", nil, bar)
    lines:SetAllPoints(bar)
    for i = 1, 2 do
        local line = Solid(lines, "OVERLAY", { 0, 0, 0 })
        line:SetSize(gap, fieldH)
        line:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", i * (fieldW + gap) - gap, 0)
        strip.lines[i] = line
    end
    strip.bar = bar
    bar.hpStrip = strip
end

-- A strip laid out for n fields in its width, its gap of black between them; the last takes what is
-- left. The bar runs over n then, a field for each copy.
local function Fields(bar, n)
    local strip = bar and bar.hpStrip
    if type(strip) ~= "table" then return end
    n = math.max(1, math.min(3, n or 3))
    local gap = strip.gap or 1
    local w = math.floor((strip.width - (n - 1) * gap) / n)
    local x = strip.left
    for i = 1, 3 do
        local empty = strip.empties[i]
        if i <= n then
            local fw = (i == n) and (strip.left + strip.width - x) or w
            empty:ClearAllPoints()
            empty:SetPoint("BOTTOMLEFT", strip.parent, "BOTTOMLEFT", x, strip.bottom)
            empty:SetSize(fw, strip.fieldH)
            empty:Show()
            if i < n then
                local line = strip.lines[i]
                line:ClearAllPoints()
                line:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", x + fw - strip.left, 0)
                line:Show()
            end
            x = x + fw + gap
        else
            empty:Hide()
        end
    end
    for i = n, 2 do strip.lines[i]:Hide() end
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

local function Glow(parent, button, gw, gh)
    gw, gh = gw or M.W, gh or M.H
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
    inner[1]:SetPoint("TOPLEFT", 1, -1); inner[1]:SetPoint("TOPRIGHT", -1, -1); inner[1]:SetHeight(1)
    inner[2]:SetPoint("BOTTOMLEFT", 1, 1); inner[2]:SetPoint("BOTTOMRIGHT", -1, 1); inner[2]:SetHeight(1)
    inner[3]:SetPoint("TOPLEFT", 1, -1); inner[3]:SetPoint("BOTTOMLEFT", 1, 1); inner[3]:SetWidth(1)
    inner[4]:SetPoint("TOPRIGHT", -1, -1); inner[4]:SetPoint("BOTTOMRIGHT", -1, 1); inner[4]:SetWidth(1)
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

-- What a plaque is filled with ("filled means now"): only TWIST (gold: act now; EXECUTE too) and SWING
-- (green: the window is open) are filled, each one calm flat field of its signal's colour with the word dark on it
-- (no gradient, no bright upper line, no light under the word). Every other plaque is hollow
-- (PLAQUES.wait, warn, amber, block, run, now at the kit's end): obsidian, a line in its tone, the word light in that
-- tone.
local PLAQUES = {
    twist = { name = "twist", fill = MARK_NOW, text = { 0.071, 0.055, 0.016 } },   -- #FFCF54, #120E04
    swing = { name = "swing", fill = MARK_RUN, text = { 0.016, 0.071, 0.039 } },   -- #3AD078, #04120A
}
M.PLAQUE_INK_ALPHA = 0.96    -- a hollow plaque's obsidian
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
    local fill = Solid(plate, "ARTWORK", palette.fill)
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    plate.hpFill = fill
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
-- hpFull: a name that may be shortened. Where it does not fit at the smallest size either, as
-- many of its letters as fit stand there with a period ("RIGHTEOUSN."), never a cut-off word.
-- 12 at the least (the word 14, shrunk to 12 at most, then shortened).
M.FIT_MIN = 12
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
    -- hpMin: a text of a look that is not the kit's may keep its own smallest size (the panel look's seal name, 10,
    -- until it is drawn anew); every other word stops at FIT_MIN.
    local least = rawget(text, "hpMin")
    if type(least) ~= "number" then least = M.FIT_MIN end
    if size < least then
        size = least
        text.hpSize = size
    end
    local full = text.hpFull
    if type(full) ~= "string" then full = nil end
    if full then text:SetText(full) end
    ns.SetFont(text, size, "")
    while size > least and (text:GetStringWidth() or 0) > room do
        size = size - 1
        ns.SetFont(text, size, "")
    end
    if not full or (text:GetStringWidth() or 0) <= room then return end
    local letters = {}
    for letter in full:gmatch("[%z\1-\127\194-\244][\128-\191]*") do letters[#letters + 1] = letter end
    for n = #letters - 1, 1, -1 do
        text:SetText(table.concat(letters, "", 1, n) .. ".")
        if (text:GetStringWidth() or 0) <= room then return end
    end
end

-- How long the stored copies still keep: the game writes it (one figure one place): in the middle of the
-- icon it belongs to, white with its outline and the figures' own middle (UI.FigureDrop), no shaded box over half the
-- icon. field: the icon's region; size: 16 in a 34 or taller field (TIME), 14 beside
-- a corner chip; chipW: where a count's chip stands at the foot's right, the figure keeps to the room left of it.
local function Drop(size)
    return UIX and UIX.FigureDrop and UIX.FigureDrop(size) or 0
end
function Seconds(holder, field, size, chipW)
    size = size or M.TIME_SIZE
    local time = holder:CreateFontString(nil, "OVERLAY")
    ns.SetFont(time, size, "OUTLINE")
    if chipW then
        time:SetPoint("LEFT", field, "LEFT", 0, Drop(size))
        time:SetPoint("RIGHT", field, "RIGHT", -chipW, Drop(size))
    else
        time:SetPoint("CENTER", field, "CENTER", 0, Drop(size))
    end
    time:SetJustifyH("CENTER")
    time:SetTextColor(1, 1, 1, 1)
    time.hpTimeMid = true
    return time
end

-- The count the game writes, in the corner chip at the foot's right (UI.CountChip: 13 on raised, the key
-- line round it): the base only stands while a copy is stored, so the chip never stands empty. Without UI.lua the
-- figure alone at the foot's right, as before. Returns the text the game fills and the chip's width.
local function CountChipOn(holder, field, wide, y)
    if UIX and UIX.CountChip then
        local chip = UIX.CountChip(holder, { field = field, wide = wide })
        chip:ClearAllPoints()
        chip:SetPoint("BOTTOMRIGHT", field, "BOTTOMRIGHT", 0, y or 0)
        chip:SetFrameLevel(holder:GetFrameLevel() + 1)
        chip.text:SetText("")
        chip.hpTwistCount = true
        local C = UIX.COUNT
        return chip.text, (wide and C.WIDE or C.W) + 2, chip
    end
    local count = holder:CreateFontString(nil, "OVERLAY")
    ns.SetFont(count, 13, "OUTLINE")
    count:SetPoint("BOTTOMRIGHT", field, "BOTTOMRIGHT", -2, 2 + (y or 0))
    count:SetTextColor(1, 1, 1)
    return count, 15
end

-- A thin edge under the copies that runs out with their time: the game runs it from the echo.
-- Its upper line is the lower line of whatever lies on it.
local function TimeEdge(parent, left, bottom, width)
    local back = Solid(parent, "BORDER", { 0, 0, 0 })
    back:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", left, bottom)
    back:SetSize(width, 4)
    local empty = Solid(parent, "ARTWORK", MARK_TRACK)
    empty:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", left + 1, bottom + 1)
    empty:SetSize(width - 2, 2)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", left + 1, bottom + 1)
    bar:SetSize(width - 2, 2)
    bar:SetStatusBarTexture(M.WHITE)
    bar:SetStatusBarColor(1, 1, 1, 0.9)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    return bar
end

-- A plaque of its own size, its word in the middle; kept inside it as "SWING" is.
local function Plate(parent, palette, word, width, height, size)
    local plate = CreateFrame("Frame", nil, parent)
    plate:SetSize(width, height)
    PlaqueFill(plate, palette)
    local text = PlaqueText(plate, word, palette, size)
    text:SetPoint("CENTER", 0, M.TEXT_DROP)
    text.hpRoom, text.hpSize = width - 6, size or M.BADGE_SIZE
    FitPlaque(text)
    plate.word = text
    return plate, text
end

-- Compact: one row as high as the seal's label beside it. The stored seal small at the left, the
-- copies as three standing fields, the time edge under the row. When it is time the plaque covers
-- the fields and the seal to switch to takes the small icon's place.
M.COMPACT_W, M.COMPACT_H, M.COMPACT_FIELD = 69, 24, 14
M.COMPACT_LEFT = M.COMPACT_H     -- where the fields start: after the small icon and its line
M.COMPACT_PLAQUE = M.COMPACT_W - M.COMPACT_LEFT + 1
M.COMPACT_WORD = 13

local function CompactIcon(parent)
    Solid(parent, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetSize(M.COMPACT_H - 2, M.COMPACT_H - 2)
    Crop(icon, M.COMPACT_H - 2, M.COMPACT_H - 2)
    return icon
end

local function CompactBase(parent, bar)
    local icon = CompactIcon(parent)
    Strip(parent, bar, MARK_WAIT, M.COMPACT_FIELD, M.COMPACT_LEFT, 1, M.COMPACT_H - 2)
    return icon, nil, nil, nil, TimeEdge(parent, 0, -3, M.COMPACT_W)
end

local function CompactReady(parent, button)
    local icon = CompactIcon(parent)
    local top, pick = Glow(parent, button, M.COMPACT_W, M.COMPACT_H)
    local plate, text = Plate(parent, J.palette or PLAQUES.twist, "TWIST", M.COMPACT_PLAQUE, M.COMPACT_H, M.COMPACT_WORD)
    plate:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
    plate:SetFrameLevel(top:GetFrameLevel() + 1)
    return { icon = icon, badge = text, glow = pick, plate = plate }
end

-- The card: the same in a row. Stored seal at the left, count and marks in the middle, at the right the seal to switch
-- to, waiting until it is time. 192 wide: its middle as wide as every spec tile's plaque and
-- its room (Specs.lua, S.TILE.PLATE_W 88), its TWIST and SWING plaques that wide too.
-- The copies are marks under the plaque, 3 high and 2 apart on one black carrier (14 each, 46
-- with their gaps, in the middle: 73..119, their foot 6 over the tile's: the plaque 3..21 from the top, the marks 25..28),
-- the time in the middle of the stored seal, the seal to switch to waiting (drained, 0.56, opaque), the middle obsidian.
M.CARD_W, M.CARD_H, M.CARD_ICON, M.CARD_FIELD = 184, 32, 44, 14
M.CARD_MARK_H, M.CARD_MARK_GAP, M.CARD_MARK_FOOT = 3, 2, 4
M.CARD_STRIP_X = (M.CARD_W - (3 * M.CARD_FIELD + 2 * M.CARD_MARK_GAP)) / 2   -- 69: the marks in the middle
M.CARD_BADGE_W = 84                     -- the plaque, as every spec tile's (S.TILE.PLATE_W)
M.WAIT_SHADE = 0.56                     -- a field that waits: drained and darkened, opaque

local function CardMiddle(parent, layer)
    local middle = Solid(parent, layer, INK)
    middle:SetPoint("TOPLEFT", M.CARD_ICON + 1, -1)
    middle:SetPoint("BOTTOMRIGHT", -(M.CARD_ICON + 1), 1)
    return middle
end

local function CardBase(parent, bar)
    Solid(parent, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
    CardMiddle(parent, "BORDER")
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetSize(M.CARD_ICON - 1, M.CARD_H - 2)
    Crop(icon, M.CARD_ICON - 1, M.CARD_H - 2)
    local target = parent:CreateTexture(nil, "ARTWORK")
    target:SetPoint("TOPRIGHT", -1, -1)
    target:SetSize(M.CARD_ICON - 1, M.CARD_H - 2)
    Crop(target, M.CARD_ICON - 1, M.CARD_H - 2)
    target:SetDesaturated(true)
    target:SetVertexColor(M.WAIT_SHADE, M.WAIT_SHADE, M.WAIT_SHADE)
    target.hpWait = true
    Strip(parent, bar, MARK_WAIT, M.CARD_FIELD, M.CARD_STRIP_X, M.CARD_MARK_FOOT, M.CARD_MARK_H, M.CARD_MARK_GAP)
    local over = CreateFrame("Frame", nil, parent)
    over:SetAllPoints(parent)
    over:SetFrameLevel(bar:GetFrameLevel() + 2)
    local count = over:CreateFontString(nil, "OVERLAY")
    ns.SetFont(count, 14, "OUTLINE")
    count:SetPoint("TOP", parent, "TOP", 0, -4)
    count:SetTextColor(1, 1, 1)
    return icon, count, target, Seconds(over, icon, M.TIME_SIZE)
end

local function CardReady(parent, button)
    CardMiddle(parent, "BACKGROUND")
    local full = CreateFrame("StatusBar", nil, parent)
    Strip(parent, full, J.mark or MARK_NOW, M.CARD_FIELD, M.CARD_STRIP_X, M.CARD_MARK_FOOT, M.CARD_MARK_H, M.CARD_MARK_GAP)
    full:SetMinMaxValues(0, 3)
    full:SetValue(3)
    local plaque = CreateFrame("Frame", nil, parent)
    plaque:SetSize(M.CARD_BADGE_W, M.BADGE_H)
    plaque:SetPoint("TOP", parent, "TOP", 0, -3)
    plaque:SetFrameLevel(full:GetFrameLevel() + 3)
    local palette = J.palette or PLAQUES.twist
    PlaqueFill(plaque, palette)
    local text = PlaqueText(plaque, "TWIST", palette)
    text:SetPoint("CENTER", 0, M.TEXT_DROP)
    local spot = CreateFrame("Frame", nil, parent)
    spot:SetSize(M.CARD_ICON, M.CARD_H)
    spot:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
    Solid(spot, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
    local icon = spot:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    Crop(icon, M.CARD_ICON - 2, M.CARD_H - 2)
    local _, pick = Glow(spot, button, M.CARD_ICON, M.CARD_H)
    return { icon = icon, badge = text, glow = pick, full = full, plate = plaque }
end

-- The card: a dark
-- panel with a header bar. While copies are stored the bar is neutral, the stored seal's name and
-- the count the game writes ("2/3"); under it the seal and the strip of three fields. When it is
-- time the bar is the yellow TWIST plaque and the seal the one to switch to, the strip yellow; once
-- that seal is up, the green SWING plaque lies over TWIST and the strip turns green.
-- The bar holds the name alone: with the seconds and the count beside it there was no room, and
-- the seconds stood over the name's first letters ("12MMAND"). The seconds
-- and the count stand on the icon as on any buff: how long at the top left, how many at the foot
-- on the right. 62 by 56, about the room of
-- the old pips (58 by 57 with their marks). 64 wide, so that the name stands at 12
-- and "COMMAND" keeps whole; the time in the middle of the icon's room left of the count, which stands in the corner
-- chip; no shades over the icon; the key line round it and obsidian inside.
M.PANEL_W, M.PANEL_H, M.PANEL_HEAD = 64, 56, 16
M.PANEL_FIELD, M.PANEL_FOOT = 18, 3        -- the strip: three fields at the panel's foot
M.PANEL_STRIP_X = (M.PANEL_W - (3 * M.PANEL_FIELD + 2)) / 2   -- 4: in the middle
M.PANEL_WORD = 12                         -- the plaque's word
M.PANEL_NAME = 12                         -- the seal's name in the neutral bar (nothing under 12)
M.PANEL_PAD = 3                          -- the name's room: the bar less this on either side
M.PANEL_TIME = 14                         -- the seconds beside the count's chip
M.PANEL_ICON_FOOT = M.PANEL_FOOT + M.FIELD_H + 2   -- the icon's lower edge, from the panel's foot
M.PANEL_INK = INK                         -- HIVE's obsidian
M.PANEL_BAR = { 0.098, 0.118, 0.153 }    -- HIVE's stone2 (UI.COLOR.raised)
M.PANEL_EDGE = { 0, 0, 0 }               -- the key line round it

local function PanelGround(parent)
    Solid(parent, "BACKGROUND", M.PANEL_EDGE):SetAllPoints()
    local ink = Solid(parent, "BACKGROUND", M.PANEL_INK)
    ink:SetDrawLayer("BACKGROUND", 1)
    ink:SetPoint("TOPLEFT", 1, -1)
    ink:SetPoint("BOTTOMRIGHT", -1, 1)
end

local function PanelIcon(parent)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -(M.PANEL_HEAD + 1))
    icon:SetPoint("BOTTOMRIGHT", -1, M.PANEL_ICON_FOOT)
    Crop(icon, M.PANEL_W - 2, M.PANEL_H - M.PANEL_HEAD - M.PANEL_ICON_FOOT - 1)
    return icon
end

local function PanelBase(parent, bar)
    PanelGround(parent)
    local head = Solid(parent, "BORDER", M.PANEL_BAR)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(M.PANEL_HEAD - 1)
    local icon = PanelIcon(parent)
    Strip(parent, bar, MARK_WAIT, M.PANEL_FIELD, M.PANEL_STRIP_X, M.PANEL_FOOT)
    local over = CreateFrame("Frame", nil, parent)
    over:SetAllPoints(parent)
    over:SetFrameLevel(bar:GetFrameLevel() + 2)
    -- The stored seal's name, alone in the bar, set with the pattern (ApplyRule).
    local name = over:CreateFontString(nil, "OVERLAY")
    ns.SetFont(name, M.PANEL_NAME, "")
    name:SetPoint("TOPLEFT", parent, "TOPLEFT", M.PANEL_PAD, -3)
    name:SetTextColor(MARK_WAIT[1], MARK_WAIT[2], MARK_WAIT[3])
    name:SetJustifyH("LEFT")
    name.hpRoom, name.hpSize = M.PANEL_W - 2 * M.PANEL_PAD, M.PANEL_NAME
    -- Held to the bar's width on one line whatever is measured: a name set before its font stood
    -- (a fresh start) is measured as nothing and stood out of the bar and past TWIST ("NESS").
    -- The client cuts what does not fit; FitPlaque shortens it once it can.
    name:SetWidth(M.PANEL_W - 2 * M.PANEL_PAD)
    name:SetWordWrap(false)
    if name.SetMaxLines then name:SetMaxLines(1) end
    -- How many in the corner chip ("2/3", wide), how long in the middle of the room left of it.
    local count, chipW = CountChipOn(over, icon, true)
    return icon, count, nil, Seconds(over, icon, M.PANEL_TIME, chipW), nil, name
end

local function PanelReady(parent, button)
    PanelGround(parent)
    local icon = PanelIcon(parent)
    local full = CreateFrame("StatusBar", nil, parent)
    Strip(parent, full, J.mark or MARK_NOW, M.PANEL_FIELD, M.PANEL_STRIP_X, M.PANEL_FOOT)
    full:SetMinMaxValues(0, 3)
    full:SetValue(3)
    local top, pick = Glow(parent, button, M.PANEL_W, M.PANEL_H)
    full:SetFrameLevel(top:GetFrameLevel() + 1)
    local plate, text = Plate(parent, J.palette or PLAQUES.twist, "TWIST", M.PANEL_W, M.PANEL_HEAD, M.PANEL_WORD)
    plate:SetPoint("TOP", parent, "TOP", 0, 0)
    plate:SetFrameLevel(top:GetFrameLevel() + 1)
    return { icon = icon, badge = text, glow = pick, full = full, plate = plate }
end

-- A seal's name in the card's bar: kept to be fitted again whenever it is set (FitPlaque).
local function SetName(text, name)
    text.hpFull = name
    text:SetText(name)
    FitPlaque(text)
end

-- The looks the tile can take. count: how the number stored is written.
T.STYLES = { "card", "panel", "compact" }
local STYLE = {
    -- name: the stored seal's name stands in the header bar.
    panel = { w = M.PANEL_W, h = M.PANEL_H, base = PanelBase, ready = PanelReady, count = "%d/3",
        strip = { M.PANEL_FIELD, M.PANEL_STRIP_X, M.PANEL_FOOT }, readyColor = MARK_NOW, badgeW = M.PANEL_W, badgeH = M.PANEL_HEAD,
        badgeSize = M.PANEL_WORD },
    -- labelH: the seal's display as high as the row (56 x 34 beside it at 1.0, one band with it).
    card = { w = M.CARD_W, h = M.CARD_H, base = CardBase, ready = CardReady, count = "%d / 3",
        strip = { M.CARD_FIELD, M.CARD_STRIP_X, M.CARD_MARK_FOOT, M.CARD_MARK_H, M.CARD_MARK_GAP },
        badgeW = M.CARD_BADGE_W, labelH = M.CARD_H,
        underBase = true, readyColor = MARK_NOW },
    -- covered: the plaque lies over the fields, so copies beyond the number set are not drawn.
    -- labelH: the seal's label is as high as the row. footer: what hangs below it (the time edge).
    compact = { w = M.COMPACT_W, h = M.COMPACT_H, base = CompactBase, ready = CompactReady,
        strip = { M.COMPACT_FIELD, M.COMPACT_LEFT, 1, M.COMPACT_H - 2 }, covered = true, footer = 3, labelH = M.COMPACT_H,
        underBase = true, badgeW = M.COMPACT_PLAQUE, badgeH = M.COMPACT_H, badgeSize = M.COMPACT_WORD },
}
local function Style()
    return STYLE[ns.db.twistStyle] or STYLE.card
end

-- How far the chosen highlight reaches past the tile, left, right, top and bottom (Glow): the game's
-- proc artwork is drawn at 1.4 times what it lights, the brackets BRACKET_OUT outside it; the rim and none
-- stay within the tile. The row lights only the seal to switch to, at its right end. What stands beside the tile keeps clear of it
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
function T.GlowReach(kind)
    local style = Style()
    local gw, gh = style.w, style.h
    if style == STYLE.card then gw, gh = M.CARD_ICON, M.CARD_H end
    local x, y = T.GlowReachFor(kind, gw, gh)
    if style == STYLE.card then return 0, x, y, y end
    return x, x, y, y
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
    return { w = style.w, h = style.h, strip = { unpack(style.strip) } }
end

local function Filters(seal)
    return { includeSpellIDs = { [seal.echo] = true } }
end

-- Shows 1, 2, 3; the game's own default leaves a single stack without a number.
-- A look's count against the number the side twists at: "2/3", and "0/1" for a side at one.
function T.CountFormat(format, at)
    return (tostring(format or "%d"):gsub("3$", tostring(at or 3)))
end

local function CountFormatter(format)
    if not (C_StringUtil and C_StringUtil.CreateNumericRuleFormatter) then return nil end
    local ok, formatter = pcall(C_StringUtil.CreateNumericRuleFormatter)
    if not ok or not formatter then return nil end
    if not pcall(formatter.SetBreakpoints, formatter, { { threshold = 0, format = "" }, { threshold = 1, format = format } }) then return nil end
    return formatter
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
-- The levels of one half of the pattern, from the tile's: its base, its ready face over it and the
-- copies beyond, and over all of the ready face the seal to switch to with SWING (BuildRule).
M.BAND = 40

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

-- The time edge, run by the game from the aura's time. A client that will not run it leaves it full.
local function DurationBar(button, bar)
    if not bar then return end
    local running = Enum and Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.RemainingTime
    pcall(button.SetDurationBar, button, bar, { direction = running })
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

-- Fields beyond the first n of the strip, filled by the game as further copies are stored: the
-- button shows from n copies on, and its bar runs from n to three over the fields that are left.
local function MoreFields(button, style, n, tint)
    local fieldW, left, bottom, gap = style.strip[1], style.strip[2], style.strip[3], style.strip[5] or 1
    local bar = CreateFrame("StatusBar", nil, button)
    bar:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", left + n * (fieldW + gap), bottom)
    local fieldH = style.strip[4] or M.FIELD_H
    bar:SetSize((3 - n) * fieldW + (2 - n) * gap, fieldH)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    local color = tint or style.readyColor or MARK_RUN
    bar:SetStatusBarColor(color[1], color[2], color[3])
    local lines = CreateFrame("Frame", nil, bar)
    lines:SetAllPoints(bar)
    for i = 1, 2 - n do
        local line = Solid(lines, "OVERLAY", { 0, 0, 0 })
        line:SetSize(gap, fieldH)
        line:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", i * (fieldW + gap) - gap, 0)
    end
    button:SetApplicationBar(bar, { minApplications = n, maxApplications = 3 })
end

-- The plaque that says the seal to switch to is already up: nothing left to do but to swing.
-- It lies exactly over "TWIST" and is the game's to show, from that seal's buff; its container
-- is a child of the ready face, so it is only there while it is time to twist.
-- over: the TWIST plaque. SWING takes its size and is held on it, so that it covers it wherever it
-- stands; and it stands higher than everything of the ready face (BuildRule). Two plaques of one frame level are drawn layer by layer together: the
-- yellow fill over the green one and both words to see, "SWISG" (in the row).
local function ArmedPlate(button, style, over)
    -- Laid out as "TWIST" is, in its place: the word alone, in the middle.
    local plate, text = Plate(button, PLAQUES.swing, "SWING", style.badgeW, style.badgeH or M.BADGE_H, style.badgeSize)
    plate:SetPoint("CENTER", over, "CENTER", 0, 0)
    return text, plate
end

-- Under "SWING" the marks are green as its plaque is: one piece, as "TWIST" is with yellow. Yellow
-- says switch, green that it is done. The marks are drawn again over the
-- yellow ones, as far as it took to be time; ApplyRule sets how far.
local function ArmedMarks(button, style)
    local full = CreateFrame("StatusBar", nil, button)
    Strip(button, full, MARK_RUN, style.strip[1], style.strip[2], style.strip[3], style.strip[4], style.strip[5])
    full:SetMinMaxValues(0, 3)
    full:SetValue(3)
    return full
end

-- Copies stored beyond that are the game's to fill on buttons of their own, yellow; under "SWING"
-- the same in green, inside the button of the seal that is up, so that no yellow field is left
-- standing. Should the client refuse a container that deep, only these fields stay yellow.
local function ArmedMore(button, style, n)
    local more = { on = false }
    local ok = pcall(function()
        local container = CreateFrame("AuraContainer", nil, button, "CustomAuraContainerTemplate")
        container:SetAllPoints(button)
        container:SetFrameLevel(button:GetFrameLevel() + 3 + n)
        container:SetEnabled(false)
        container:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None)
        container:AddAuraSlot("Echo", "HELPFUL", {
            candidateFilters = { includeSpellIDs = {} },
            initializeFrame = function(b)
                b:SetFrameLevel(container:GetFrameLevel() + 1)
                b:SetAllPoints(container)
                b:EnableMouse(false)
                MoreFields(b, style, n, MARK_RUN)
            end,
        })
        more.container = container
    end)
    return ok and more or nil
end

local function BuildRule(index, style, look)
    -- done: what each part was last set for (ApplyRule); the ready face is built for three.
    local rule = { base = {}, ready = {}, more = {}, armedMore = {}, done = { at = 3 }, style = style }
    local base, ready = rule.base, rule.ready
    local seconds = SecondsFormatter()
    local function Time(button, text)
        if not text then return end
        if not (seconds and pcall(button.SetDurationText, button, text, { textFormatter = seconds })) then
            pcall(button.SetDurationText, button, text, {})
        end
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
            local time, edge
            base.icon, base.count, base.target, time, edge, base.name = style.base(button, base.bar)
            button:SetIcon(base.icon)
            button:SetApplicationBar(base.bar, { maxApplications = 3 })
            if base.count then button:SetApplicationCount(base.count, { formatter = CountFormatter(style.count) }) end
            Time(button, time)
            DurationBar(button, edge)
        end,
    })

    -- On a frame of the addon's own: in a fight its alpha alone gives way to "Judgement first" (J.Set).
    rule.wrap = CreateFrame("Frame", nil, look)
    rule.wrap:SetAllPoints(look)
    ready.container = NewContainer(rule.wrap, index * M.BAND + 5)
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
            local face = style.ready(ready.gate, button)
            ready.icon, ready.badge, ready.glow, ready.plate, ready.full = face.icon, face.badge, face.glow, face.plate, face.full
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
                local top = ready.gate:GetFrameLevel()
                for _, part in pairs({ face.plate, face.full }) do top = math.max(top, part:GetFrameLevel()) end
                armed:SetFrameLevel(math.max(root:GetFrameLevel() + index * M.BAND + 20, top + 2))
                armed:SetEnabled(false)
                armed:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None)
                armed:AddAuraSlot("Seal", "HELPFUL", {
                    candidateFilters = { includeSpellIDs = {} },
                    initializeFrame = function(seal)
                        seal:SetFrameLevel(armed:GetFrameLevel() + 1)
                        seal:SetAllPoints(armed)
                        seal:EnableMouse(false)
                        local plate
                        ready.armedText, plate = ArmedPlate(seal, style, face.plate)
                        plate:SetFrameLevel(seal:GetFrameLevel() + 10)
                        if style.readyColor then
                            ready.armedFull = ArmedMarks(seal, style)
                            for n = 1, 2 do rule.armedMore[n] = ArmedMore(seal, style, n) end
                        end
                    end,
                })
                ready.armed = armed
            end)
        end,
    })

    -- Copies beyond the number it takes: one button for a pattern that twists at one, one for two.
    for n = 1, 2 do
        local more = { on = false }
        more.container = NewContainer(look, index * M.BAND + 5 + n)
        more.container:AddAuraSlot("Echo", "HELPFUL", {
            candidateFilters = { includeSpellIDs = {} },
            initializeFrame = function(button)
                button:SetFrameLevel(more.container:GetFrameLevel() + 1)
                button:SetAllPoints(more.container)
                button:EnableMouse(false)
                if not style.covered then MoreFields(button, style, n) end
            end,
        })
        rule.more[n] = more
    end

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
local function ApplyRule(rule, from, to, at, enabled)
    rule.failed = nil
    local ready, armed, style = rule.ready, rule.ready.armed, rule.style
    local echo = Filters(from)
    Listen(rule, "base", rule.base.container, "Echo", echo, from.key)
    Listen(rule, "ready", ready.container, "Echo", echo, from.key)
    for n = 1, 2 do
        Listen(rule, "more" .. n, rule.more[n].container, "Echo", echo, from.key)
        if rule.armedMore[n] then Listen(rule, "armedMore" .. n, rule.armedMore[n].container, "Echo", echo, from.key) end
    end
    Step(rule, "icon", to.key, function() ready.icon:SetTexture(Icon(to)) end)
    if rule.base.target then Step(rule, "target", to.key, function() rule.base.target:SetTexture(Icon(to)) end) end
    if armed then Listen(rule, "armed", armed, "Seal", { includeSpellIDs = SealIDs(to) }, to.key) end
    -- Set again every time, as the plaques' words: one written before its font stood stays empty.
    Step(rule, "badge", nil, function()
        ready.badge:SetText("TWIST")
        FitPlaque(ready.badge)
    end)
    if rule.base.name then
        Step(rule, "name", nil, function()
            SetName(rule.base.name, T.ShortName(from))
            rule.done.nameFor = from.key
        end)
    end
    if ready.armedText then
        Step(rule, "swing", nil, function()
            ready.armedText:SetText("SWING")
            FitPlaque(ready.armedText)
        end)
    end
    Step(rule, "glow", tostring(ns.db.twistGlow) .. tostring(ns.db.twistGlowColor), ready.glow, ns.db.twistGlow, ns.db.twistGlowColor)
    Step(rule, "at", at, function() ready.button:SetApplicationBar(ready.gate, { minApplications = at, maxApplications = at }) end)
    -- The fields as many as it takes to be time on this side, the copies counted against that number,
    -- and when it is time all of them full: yellow under TWIST, green under SWING (at 3 / 1
    -- one field of three read as copies still being stored).
    Step(rule, "fields", at, function()
        Fields(rule.base.bar, at)
        for _, bar in ipairs({ ready.full, ready.armedFull }) do
            if bar then
                Fields(bar, at)
                bar:SetMinMaxValues(0, at)
                bar:SetValue(at)
            end
        end
    end)
    Step(rule, "baseAt", at, function()
        rule.base.button:SetApplicationBar(rule.base.bar, { maxApplications = at })
        if rule.base.count then
            rule.base.button:SetApplicationCount(rule.base.count, { formatter = CountFormatter(T.CountFormat(style.count, at)) })
        end
    end)
    -- A half whose parts for the seals set now could not be set yet (the game kept its buttons
    -- closed) stays off until they are: it would show the seal of before, its name, or SWING for the
    -- wrong seal. Rather nothing for a moment than something wrong. Its container is no part of a
    -- button and can always be switched.
    local done = rule.done
    local baseStale = (rule.base.target and done.target ~= to.key)
        or (rule.base.name and done.nameFor ~= from.key)
    local readyStale = done.icon ~= to.key or (armed and done.armed ~= to.key) or done.at ~= at
        or done.fields ~= at or done.baseAt ~= at
    -- Every container of the half listening to the echo of the seal set now, or none of it shows.
    for _, part in ipairs({ "base", "ready", "more1", "more2" }) do
        if done[part] ~= from.key then baseStale = true end
    end
    for n = 1, 2 do
        if rule.armedMore[n] and done["armedMore" .. n] ~= from.key then readyStale = true end
    end
    -- One half shows whole or not at all: its copies without the plaque would say it is not time yet.
    enabled = enabled and not (baseStale or readyStale)
    -- SWING first: a half that cannot show it when its seal is up would say TWIST when it is done.
    if armed then
        Switch(rule, "armed", armed, enabled)
        if done["armed:on"] ~= enabled then enabled = false end
    end
    Switch(rule, "base", rule.base.container, enabled)
    Switch(rule, "ready", ready.container, enabled)
    -- Copies beyond the number set are no longer drawn on their own: once it is time all the fields
    -- are full. Their containers stay off.
    for n = 1, 2 do
        Switch(rule, "more" .. n, rule.more[n].container, false)
        if rule.armedMore[n] then Switch(rule, "armedMore" .. n, rule.armedMore[n].container, false) end
    end
    rule.enabled = enabled
    return rule.failed
end

-- "Judgement first" (TwistJudge.lua): Seal of Command is up, its copies are enough to twist, and Judgement is ready
-- or will be before the next swing and the global cooldown after it. Judgement does not use the seal up in Forever, so
-- it still unleashes Command and the switch follows (wowsims/forever, retribution default.apl.siml, "Judgement
-- outlasts the swap"). Two faces more on the half that leaves Command, in the ready face's place and form:
--   now   filled, Judgement's icon, the highlight: judge now
--   soon  hollow, the icon dimmed as every field that waits, no highlight: hold the seal, Judgement comes first
-- The copies are the game's to compare here too (the same gate). Which of the three faces may be seen is the alpha of
-- three frames of the addon's own, the one thing that may change in a fight. A face that could not be set up is never
-- chosen: TWIST stays, as before.
J.KINDS = { "now", "soon" }
J.ICON = 20271
function J.Icon()
    local ok, icon = pcall(C_Spell.GetSpellTexture, J.ICON)
    return ok and ns.Plain(icon) and icon or nil
end
-- A ready face of the look, drawn for one of the two kinds.
function J.Face(style, kind, parent, button)
    if kind == "soon" then J.palette, J.mark = PLAQUES.wait, MARK_WAIT end
    local ok, face = pcall(style.ready, parent, button)
    J.palette, J.mark = nil, nil
    if not ok then error(face, 0) end
    if kind == "soon" then
        face.icon:SetDesaturated(true)
        face.icon:SetVertexColor(M.WAIT_SHADE, M.WAIT_SHADE, M.WAIT_SHADE)
        face.glow("none")
    end
    return face
end
function J.Wanted(db, a, b)
    return db.twistJudge ~= false and a ~= b and (a.key == "command" or b.key == "command")
end
function J.Build(rule, index, look)
    local style, trees = rule.style, {}
    for _, kind in ipairs(J.KINDS) do
        local tree = {}
        tree.wrap = CreateFrame("Frame", nil, look)
        tree.wrap:SetAllPoints(look)
        tree.wrap:SetAlpha(0)
        tree.container = NewContainer(tree.wrap, index * M.BAND + 5)
        tree.container:AddAuraSlot("Echo", "HELPFUL", {
            candidateFilters = { includeSpellIDs = {} },
            initializeFrame = function(button)
                tree.button = button
                button:SetFrameLevel(tree.container:GetFrameLevel() + 1)
                button:SetAllPoints(tree.container)
                button:EnableMouse(false)
                tree.gate = CreateFrame("StatusBar", nil, button)
                tree.gate:SetAllPoints(button)
                tree.face = J.Face(style, kind, tree.gate, button)
                button:SetApplicationBar(tree.gate, { minApplications = 3, maxApplications = 3 })
            end,
        })
        if not tree.face then error("no face", 0) end
        trees[kind] = tree
    end
    rule.judge = trees
end
-- As ApplyRule, for the two faces: rule.judgeOn only where every part of both was taken.
function J.Apply(rule, index, look, from, at, on)
    rule.judgeOn = false
    if not rule.judge then
        -- Frames cannot be destroyed: a client that will not build the faces is not asked again and again.
        if not on or rule.judgeFailed then return end
        local ok, err = pcall(J.Build, rule, index, look)
        if not ok then
            rule.judgeFailed = tostring(err)
            if ns.NoteError then ns.NoteError("twistJudge", err) end
            return
        end
    end
    local before = rule.failed   -- the half's own refusal, kept for /hc check
    rule.failed = nil
    local done, whole = rule.done, true
    for _, kind in ipairs(J.KINDS) do
        local tree, name = rule.judge[kind], "judge:" .. kind
        local face = tree.face
        if on then
            Listen(rule, name, tree.container, "Echo", Filters(from), from.key)
            Step(rule, name .. ":icon", nil, function() face.icon:SetTexture(J.Icon()) end)
            Step(rule, name .. ":badge", nil, function()
                face.badge:SetText("JUDGE")
                FitPlaque(face.badge)
            end)
            if kind == "now" then
                Step(rule, name .. ":glow", tostring(ns.db.twistGlow) .. tostring(ns.db.twistGlowColor), face.glow,
                    ns.db.twistGlow, ns.db.twistGlowColor)
            end
            Step(rule, name .. ":at", at, function()
                tree.button:SetApplicationBar(tree.gate, { minApplications = at, maxApplications = at })
                if face.full then
                    Fields(face.full, at)
                    face.full:SetMinMaxValues(0, at)
                    face.full:SetValue(at)
                end
            end)
        end
        local ok = on and done[name] == from.key and done[name .. ":at"] == at
        Switch(rule, name, tree.container, ok == true)
        if done[name .. ":on"] ~= true then whole = false end
    end
    rule.judgeOn = on and whole and rule.enabled == true
    local failed = rule.failed
    rule.failed = before or failed
    return failed
end
-- The face seen: "now", "soon" or nil (TWIST and SWING). Alphas of the addon's own frames: in a fight too.
function J.Set(state, force)
    if not force and J.state == state then return end
    J.state = state
    -- Every look built, not the one chosen: a look chosen in a fight only stands once it is over (T.Apply).
    for _, pair in pairs(rules) do
        for i = 1, 2 do
            local rule = pair[i]
            local seen = rule.judge and rule.judgeOn and state or nil
            if rule.judgeSeen ~= seen then
                rule.judgeSeen = seen
                rule.wrap:SetAlpha(seen and 0 or 1)
                for j = 1, #J.KINDS do
                    local kind = J.KINDS[j]
                    rule.judge[kind].wrap:SetAlpha(seen == kind and 1 or 0)
                end
            end
        end
    end
end
T.SetJudge = J.Set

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

-- Host size for the active seal display: the Twist tile, the 21/0/30 Holy Shock Ret tile, or nil when standalone.
function check.SealHostSize()
    if check.TwistArmed() then
        local st = Style()
        return st.w, st.h, st.labelH
    end
    if check.RetShockOn() and ns.RetShock.Size then
        local w, h = ns.RetShock.Size()
        return w, h, h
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
                    local pop, pulse = rawget(notice, "hpPop"), notice.edge and rawget(notice.edge, "hpPulse")
                    if button.AddAuraShownAnimation then
                        if pop then pcall(button.AddAuraShownAnimation, button, pop) end
                        if pulse then pcall(button.AddAuraShownAnimation, button, pulse) end
                    end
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
                    local pop, pulse = rawget(notice, "hpPop"), notice.edge and rawget(notice.edge, "hpPulse")
                    if button.AddAuraShownAnimation then
                        if pop then pcall(button.AddAuraShownAnimation, button, pop) end
                        if pulse then pcall(button.AddAuraShownAnimation, button, pulse) end
                    end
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
        local chosen = STYLE[db.twistStyle] and db.twistStyle or "card"
        local on = twistOn and a ~= b
        local now = Rules(chosen)
        -- First what is the addon's own and can always be done: the chosen look shown, the others not.
        for key, look in pairs(looks) do look:SetShown(key == chosen) end
        for key, pair in pairs(rules) do
            if key ~= chosen then
                Try(ApplyRule, pair[1], a, b, db.twistAtA or 3, false)
                Try(ApplyRule, pair[2], b, a, db.twistAtB or 3, false)
            end
        end
        Try(ApplyRule, now[1], a, b, db.twistAtA or 3, on)
        Try(ApplyRule, now[2], b, a, db.twistAtB or 3, on)
        Try(T.ApplySeal)
        Try(check.ApplyTauntGuard)
        -- "Judgement first": only the half that leaves Command, in the look shown.
        local judge = on and J.Wanted(db, a, b)
        for key, pair in pairs(rules) do
            for i = 1, 2 do
                local from = i == 1 and a or b
                local at = (i == 1 and db.twistAtA or i == 2 and db.twistAtB) or 3
                Try(J.Apply, pair[i], i, looks[key], from, at, judge and key == chosen and from.key == "command")
            end
        end
        J.Set(J.state, true)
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
-- the preview. "swing": the ready face with the green SWING plaque over TWIST, as once the seal to
-- switch to is up.
function T.Sample(parent, state)
    local style = Style()
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(style.w, style.h)
    local db = ns.db
    local a, b = sealByKey[db.twistA] or T.SEALS[1], sealByKey[db.twistB] or T.SEALS[2]
    local at = db.twistAtA or 3
    -- "judge" / "judgeSoon": the side that leaves Command, whichever it is.
    local judge = (state == "judge" and "now") or (state == "judgeSoon" and "soon") or nil
    if judge and a.key ~= "command" then a, b, at = b, a, db.twistAtB or 3 end
    if state == "ready" or state == "swing" or judge then
        -- A ready face that leaves part of the base to see lies over it, as in the game.
        if style.underBase then
            local icon, _, target, time, edge = style.base(f, CreateFrame("StatusBar", nil, f))
            icon:SetTexture(Icon(a))
            if target then target:SetTexture(Icon(b)) end
            if time then time:SetText("9") end
            if edge then edge:SetValue(0.6) end
        end
        local face = CreateFrame("Frame", nil, f)
        face:SetAllPoints(f)
        local ready = judge and J.Face(style, judge, face) or style.ready(face)
        ready.icon:SetTexture(judge and J.Icon() or Icon(b))
        if judge then
            ready.badge:SetText("JUDGE")
            FitPlaque(ready.badge)
        end
        if ready.full then
            Fields(ready.full, at)
            ready.full:SetMinMaxValues(0, at)
            ready.full:SetValue(at)
        end
        f.parts = { badge = ready.badge }
        if state == "swing" then
            -- Laid out as the game's SWING is (ArmedPlate, ArmedMarks): over TWIST, the marks green.
            local plate, word = Plate(face, PLAQUES.swing, "SWING", style.badgeW, style.badgeH or M.BADGE_H, style.badgeSize)
            plate:SetPoint("CENTER", ready.plate, "CENTER", 0, 0)
            plate:SetFrameLevel(face:GetFrameLevel() + 30)
            if style.readyColor then
                local marks = ArmedMarks(face, style)
                Fields(marks, at)
                marks:SetMinMaxValues(0, at)
                marks:SetValue(at)
                marks:SetFrameLevel(face:GetFrameLevel() + 29)
            end
            f.parts.swing = word
        end
        f.SetGlow = function(_, kind, color) ready.glow(judge == "soon" and "none" or kind, color) end
        f:SetGlow(db.twistGlow, db.twistGlowColor)
    else
        local bar = CreateFrame("StatusBar", nil, f)
        local icon, count, target, time, edge, name = style.base(f, bar)
        icon:SetTexture(Icon(a))
        if name then SetName(name, T.ShortName(a)) end
        if edge then edge:SetValue(0.6) end
        if target then target:SetTexture(Icon(b)) end
        if time then time:SetText("12") end
        -- Copies being stored: one short of the side's number, counted against it.
        local stored = math.max(at - 1, 0)
        Fields(bar, at)
        bar:SetMinMaxValues(0, at)
        bar:SetValue(stored)
        if count then count:SetText(T.CountFormat(style.count, at):format(stored)) end
        f.parts = { name = name, count = count, time = time }
    end
    function f.Extent()
        return T.SampleExtent((state == "swing" or judge) and "ready" or state, false)
    end
    return f
end

-- Everything a sample tile is made from, as one key: a sample built for other settings is built
-- anew. Its look, its seals, the number each side twists at, the seal's display and whether it is
-- shown. The highlight is set on it every time it shows (else the settings'
-- samples keep the numbers of before until a /reload).
function T.SampleKey()
    local db = ns.db
    return table.concat({ tostring(db.twistStyle), tostring(db.twistA), tostring(db.twistB), tostring(db.twistAtA),
        tostring(db.twistAtB), tostring(db.sealStyle), tostring(db.sealScale), tostring(db.sealChip), tostring(db.twist), tostring(db.twistJudge),
        tostring(db.retShock), tostring(ns.HolyCuesOn(db)), tostring(db.hammer), tostring(db.exorcism), tostring(db.holyWrath),
        tostring(T.SideGap()), tostring(CaptionGap()), tostring(check.TauntGuardWanted()),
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
            local chrome = ns.UI.MoverChrome(chromeFrame, { label = L.TWIST_TILE, handle = mover, px = 1, hover = false, rect = Rect,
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
    local soloSeal = not twistOn and not check.RetShockOn() and check.SealChipOn()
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
            local k = check.ShapeScale(M.LABEL_W * 2)
            local sw = sealKey == "caption" and M.LABEL_W * 2 or (sealKey == "column" and M.COLUMN_W or M.LABEL_W) * k
            local sh = sealKey == "column" and M.LABEL_H or (sealKey == "caption" and M.CAPTION_H or M.LABEL_H) * k
            mover:SetSize(sw, sh)
        else
            mover:SetSize(style.w, style.h)
        end
        local key = T.SampleKey()
        for k, tile in pairs(moverTiles) do tile:SetShown((twistOn or soloSeal) and k == key) end
        local l, r, t, b = 0, 0, 0, 0
        if twistOn then
            if not moverTiles[key] then
                local tile = T.Sample(mover, "ready")
                tile:SetAllPoints()
                tile.seal = T.SealSample(tile, tile)
                moverTiles[key] = tile
            end
            moverTiles[key]:SetGlow(db.twistGlow, db.twistGlowColor)
            l, r, t, b = T.SampleExtent("ready", true)
        elseif soloSeal then
            if not moverTiles[key] then
                local holder = CreateFrame("Frame", nil, mover)
                holder:SetAllPoints()
                holder.seal = T.SealSample(holder, holder, true)
                moverTiles[key] = holder
            end
        end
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
T.SEAL_STYLES = { "label", "column", "caption" }
M.CAPTION_H = 22
-- The label: the Protection paladin's seal field (Prot.lua, 56 x 34: the icon 32, the time 16 in the middle of the room
-- right of it), one seal shape for both specs, at factor 1.0.
M.LABEL_W, M.LABEL_H = 56, 34
M.COLUMN_W = 22     -- two digits of the figure fit with air
local seals = {}       -- by shape: { warn, container, on }
local inFight = false

local function Ground(parent, fill)
    Solid(parent, "BACKGROUND", { 0, 0, 0 }):SetAllPoints()
    local inner = Solid(parent, "BORDER", fill)
    inner:SetPoint("TOPLEFT", 1, -1)
    inner:SetPoint("BOTTOMRIGHT", -1, 1)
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
-- FitPlaque). It does not breathe (the word would be half seen half the time): as it
-- comes, the edge pulses twice (UI.Arrive in T.OnCombat). Returns the word.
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
    text:SetPoint("CENTER", (M.WARN_EDGE + 1) / 2, Drop(size))
    text:SetTextColor(M.WARN_TEXT[1], M.WARN_TEXT[2], M.WARN_TEXT[3])
    text:SetShadowColor(0, 0, 0, 1)
    text:SetShadowOffset(1, -1)
    text:SetWordWrap(false)
    text.hpSize = math.max(M.FIT_MIN, size)
    warn.hpGround, warn.hpWord = M.SEAL_INK, text
    text:SetText(word)
    if spellID then SetWarnIcon(warn, spellID) end
    if UIX and UIX.AddPulse then
        UIX.AddPulse(edge, UIX.MOTION.PULSES)
        warn.hpEdgePulse = edge
    end
    return text
end

-- The band: the seal's display and the row tile stand on one obsidian band, as high as the row, its gap
-- filled (the key line over and under it, obsidian 0.88 between). Drawn by the display itself, so it shows only where
-- the display does (a seal up, or its warning in a fight), never on its own; the tile's own black ground is the rest
-- of the band. Only for a row (Style().labelH) with the label or the column: their height is the row's on screen.
M.BAND_INK = UIX and UIX.INK_ALPHA and UIX.INK_ALPHA.band or 0.88
local function Bridge(parent, to)
    local key = Solid(parent, "BACKGROUND", { 0, 0, 0 })
    key:SetPoint("TOPLEFT", parent, "TOPRIGHT", 0, 0)
    key:SetPoint("BOTTOMRIGHT", to, "BOTTOMLEFT", 0, 0)
    local ink = Solid(parent, "BORDER", INK, M.BAND_INK)
    ink:SetPoint("TOPLEFT", key, "TOPLEFT", 0, -1)
    ink:SetPoint("BOTTOMRIGHT", key, "BOTTOMRIGHT", 0, 1)
    key.hpBand, ink.hpBand = true, true
    return { key = key, ink = ink }
end
local function ShowBridge(bridge, on)
    if not bridge then return end
    bridge.key:SetShown(on)
    bridge.ink:SetShown(on)
end
-- Whether the seal's display stands on a band with a row tile now: a row look (Twist or Holy Shock Ret), label or column beside it.
local function Banded()
    local _, _, labelH = check.SealHostSize()
    return labelH ~= nil and (ns.db and ns.db.sealStyle) ~= "caption"
end

-- The label's height in its own units (k: its scale). Where the tile is a row (labelH), the label is
-- as high as the row on screen at any seal size (in every style at one
-- height); otherwise its own height, centred on the tile.
local function LabelHeight(k)
    local _, _, row = check.SealHostSize()
    return row and row / (k or 1) or M.LABEL_H
end

-- place: size and place of the shape's holder against the tile (or a sample of it). The holder
-- carries the size set for the seal as its scale, so k divides what must not grow with it: the
-- gap to the tile, and the side that follows the tile. face: what stands while a seal is up; it
-- returns the icon, the figure and the bar, whichever it has, for the game to fill.
local SEAL_STYLE = {
    -- A field at the tile's left side, as high as the row (56 x 34 at the Row look): the icon 32 and the seconds 16.
    label = {
        place = function(f, to, k, _, _, standalone)
            f:SetSize(M.LABEL_W, standalone and M.LABEL_H or LabelHeight(k))
            if standalone then
                f:SetPoint("CENTER", to, "CENTER", 0, 0)
            else
                f:SetPoint("RIGHT", to, "LEFT", -T.SideGap() / k, 0)
            end
        end,
        -- Its icon fills its height, which follows the tile's look: set again whenever it is placed.
        fit = function(icon, k, standalone)
            local size = (standalone and M.LABEL_H or LabelHeight(k)) - 2
            icon:SetSize(size, size)
            Crop(icon, size, size)
        end,
        face = function(parent)
            Ground(parent, M.SEAL_INK)
            local icon = MiniIcon(parent, M.LABEL_H - 2)
            -- The seconds centred in the room right of the icon.
            local time = Figure(parent, nil, M.TIME_SIZE)
            local drop = Drop(M.TIME_SIZE)
            time:SetPoint("LEFT", icon, "RIGHT", 0, drop)
            time:SetPoint("RIGHT", parent, "RIGHT", -1, drop)
            time:SetJustifyH("CENTER")
            time.hpTimeMid = true
            return icon, time, nil
        end,
        warn = function(warn) WarnFace(warn, "NO SEAL", M.BADGE_SIZE) end,
    },
    -- A slim column on the tile's left edge, in the seal's colour, running down. No icon.
    column = {
        place = function(f, to, k, height, _, standalone)
            f:SetSize(M.COLUMN_W, (standalone and M.LABEL_H or height) / k)
            if standalone then
                f:SetPoint("CENTER", to, "CENTER", 0, 0)
            else
                f:SetPoint("BOTTOMRIGHT", to, "BOTTOMLEFT", -T.SideGap() / k, 0)
            end
        end,
        face = function(parent, color)
            Ground(parent, M.SEAL_INK)
            local bar = TimeBar(parent, color, true)
            bar:SetPoint("TOPLEFT", 1, -1)
            bar:SetPoint("BOTTOMRIGHT", -1, 1)
            local time = Figure(parent, bar, 14)
            time:SetPoint("BOTTOM", parent, "BOTTOM", 0, 4)
            return nil, time, bar
        end,
        warn = function(warn) WarnFace(warn, "!", 22) end,
    },
    -- A caption on top of the tile, as wide as it: mini icon, seconds, a line that runs out. A choice
    -- besides the others.
    caption = {
        place = function(f, to, k, _, width, standalone)
            if standalone then
                f:SetSize((M.LABEL_W * 2) / k, M.CAPTION_H)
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
    return math.max(0.6, math.min(2.5, tonumber(ns.db.sealScale) or 1)) * M.SEAL_BASE
end
check.SealScale = SealScale
-- The scale the chosen shape stands at. The caption is as wide as its host, so on a narrow one it grows only as far as
-- NO SEAL and two figures still have room in it. hostW: the host's width, else the one now.
M.CAPTION_MIN = 54      -- the caption's least width in its own units: "NO SEAL" at 12 (44), its edge and air
local function ShapeScale(hostW)
    local k = SealScale()
    if ns.db.sealStyle ~= "caption" then return k end
    return math.min(k, (hostW or check.SealHostSize() or M.LABEL_W * 2) / M.CAPTION_MIN)
end
check.ShapeScale = ShapeScale

-- Width occupied on the Twist / Holy Shock tile's left edge by the active seal indicator (in tile units),
-- so Hammer.lua in tileSideDock="left" mode clears the seal cleanly without overlapping.
function T.SealLeftWidth()
    local db = ns.db or {}
    if not check.SealChipOn() or db.sealStyle == "caption" then return 0 end
    local w = check.SealHostSize()
    if not w then return 0 end
    local k = SealScale()
    local base = db.sealStyle == "column" and M.COLUMN_W or M.LABEL_W
    return base * k + T.SideGap()
end
-- What the seal's caption takes over the tile, its gap with it (0 for the shapes beside it).
function T.SealTopHeight(hostW)
    if (ns.db or {}).sealStyle ~= "caption" then return 0 end
    return CaptionGap() + M.CAPTION_H * ShapeScale(hostW)
end

local function PlaceSeal(holder, style, to, standalone, hostW, hostH)
    local k = ShapeScale(standalone and M.LABEL_W * 2 or hostW or Style().w)
    holder:ClearAllPoints()
    holder:SetScale(k)
    style.place(holder, to, k, hostH or Style().h, hostW or Style().w, standalone == true)
end

-- The holder is the addon's own frame and takes size, place and scale; warning and container
-- fill it, the container held at its corners so that the game's layout cannot close it.
local function BuildSeal(style, anchorFrame)
    local sRoot = anchorFrame or (TwistOn() and root) or check.EnsureSealRoot()
    local seal = { on = false, icons = {}, host = sRoot }
    local holder = CreateFrame("Frame", nil, sRoot)
    seal.holder = holder
    local warn = CreateFrame("Frame", nil, holder)
    warn:SetAllPoints(holder)
    style.warn(warn)
    warn:Hide()
    seal.warn = warn
    -- The band's gap to the tile, in the warning and in every seal's face (Bridge; shown as ApplySeal says).
    seal.bridges = { Bridge(warn, sRoot) }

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
                local icon, time, bar = style.face(button, family.color)
                if icon then
                    button:SetIcon(icon)
                    seal.icons[#seal.icons + 1] = icon
                end
                local bridge = Bridge(button, seal.host or sRoot)
                ShowBridge(bridge, seal.banded == true)
                seal.bridges[#seal.bridges + 1] = bridge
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
                for _, bridge in ipairs(seal.bridges) do
                    local parent = bridge.key:GetParent()
                    bridge.key:ClearAllPoints()
                    bridge.key:SetPoint("TOPLEFT", parent, "TOPRIGHT", 0, 0)
                    bridge.key:SetPoint("BOTTOMRIGHT", anchorFrame, "BOTTOMLEFT", 0, 0)
                end
            end)
            if okP then seal.host = anchorFrame else failed = failed or tostring(errP) end
        end
        seal.holder:SetShown(show)
        if show then
            seal.holder:SetAlpha(visible and 1 or 0)
            PlaceSeal(seal.holder, style, anchorFrame, standalone, hostW, hostH)
            -- The icons are in the game's buttons: fitted when the label's height has changed.
            local k = SealScale()
            local height = standalone and M.LABEL_H or LabelHeight(k)
            if style.fit and seal.fitted ~= height then
                local ok, err = pcall(function()
                    for _, icon in ipairs(seal.icons) do style.fit(icon, k, standalone) end
                end)
                if ok then seal.fitted = height else failed = failed or tostring(err) end
            end
            -- The band's gap to the tile: only where the display stands beside a row, as high as it.
            local banded = not standalone and Banded()
            if seal.bandedDone ~= banded then
                local ok, err = pcall(function()
                    for _, bridge in ipairs(seal.bridges) do ShowBridge(bridge, banded) end
                end)
                seal.banded = banded
                if ok then seal.bandedDone = banded else failed = failed or tostring(err) end
            end
            if seal.warn.hpWord then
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
-- NO BLESSING and NO SEAL share the warning column. Only the urgent
-- missing seal keeps a red word as well as the short red line beside the icon.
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

local function HintPlate(index)
    local plate = NoticePlate(hint)
    plate:SetPoint("BOTTOMLEFT", hint, "BOTTOMLEFT", 0, (index - 1) * (M.HINT_H + M.HINT_GAP))
    return plate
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
        hint.plates = { HintPlate(1), HintPlate(2) }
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
        -- Its edge pulses twice as it comes; behind a seal that is up nothing of it is seen.
        if seal.on and entering and UIX and UIX.Arrive then UIX.Arrive(seal.warn) end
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
    local l, r, t, b = 0, 0, 0, style.footer or 0
    if state == "ready" then
        local gw, gh = style.w, style.h
        if style == STYLE.card then gw, gh = M.CARD_ICON, M.CARD_H end
        local gx, gy = math.max(0.2 * gw, M.BRACKET_OUT), math.max(0.2 * gh, M.BRACKET_OUT)
        if style ~= STYLE.card then l = math.max(l, gx) end
        r, t, b = math.max(r, gx), math.max(t, gy), math.max(b, gy)
    end
    -- The holy spells stand in their own row over the main place (Hammer.lua, RowPlace), none beside the tile.
    if seal and (anySpec or TwistOn()) and ns.db.sealChip then
        local k, key = SealScale(), select(2, SealStyle())
        if key == "label" then
            l = math.max(l, T.SideGap() + M.LABEL_W * k)
            -- Centred on the tile: what it is higher reaches out half above, half below.
            local over = (LabelHeight(k) * k - style.h) / 2
            t, b = math.max(t, over), math.max(b, over)
        elseif key == "column" then
            l = math.max(l, T.SideGap() + M.COLUMN_W * k)
        else
            t = math.max(t, T.SealTopHeight(check.SealHostSize() or style.w))
        end
    end
    return l, r, t, b
end

-- The seal's display as plain frames beside a sample tile (or standalone), for the settings: Command, 24 seconds.
function T.SealSample(parent, tile, standalone, hostW, hostH)
    local db = ns.db
    local want = standalone and (db and db.sealChip == true) or check.SealChipOn()
    if not want then return nil end
    local style = SealStyle()
    local f = CreateFrame("Frame", nil, parent)
    PlaceSeal(f, style, tile, standalone == true, hostW, hostH)
    f:SetFrameLevel(tile:GetFrameLevel() + 5)
    local main = sealByKey[db.twistA] or T.SEALS[1]
    local color = SEAL_FAMILIES[2].color
    for i = 1, #SEAL_FAMILIES do
        if SEAL_FAMILIES[i][1] == main.seal then color = SEAL_FAMILIES[i].color end
    end
    local icon, time, bar = style.face(f, color)
    if icon then
        if style.fit then style.fit(icon, SealScale(), standalone == true) end
        icon:SetTexture(Icon(main))
    end
    -- On the band with the tile, as in a fight.
    local banded = not standalone and ((hostH ~= nil and db.sealStyle ~= "caption") or Banded())
    if banded then f.hpBridge = Bridge(f, tile) end

    if bar then bar:SetValue(0.8) end
    time:SetText("24")
    return f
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
-- then SWING; Hammer of Wrath's tile and NO BLESSING beside, each only where it is switched on. Gone
-- after a few seconds, and at once as a fight starts; nothing of it in a fight. A display of the same
-- kind that is up for real is not covered: its preview is left out (an aura that cannot be read counts
-- as up), so that nothing stands twice (else three TWIST plaques at once).
M.PREVIEW_STEP = 2
M.PREVIEW_RESERVE = 1   -- the hard end: the whole run and this much more, whatever became of its steps
local preview, previewFor, previewRun = nil, nil, 0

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

-- The faces one after the other as in a fight: with "Judgement first" switched on, gray and gold JUDGE come before TWIST.
function T.PreviewStates()
    local db = ns.db
    local a, b = sealByKey[db.twistA] or T.SEALS[1], sealByKey[db.twistB] or T.SEALS[2]
    return J.Wanted(db, a, b) and { "build", "judgeSoon", "judge", "ready", "swing" } or { "build", "ready", "swing" }
end

local function BuildPreview(key)
    local style = Style()
    if preview then
        for _, part in pairs(preview.parts) do part:Hide() end
    else
        preview = CreateFrame("Frame", "HIVECombatTwistPreview", UIParent)
        preview:SetFrameStrata("TOOLTIP")
        preview:SetScript("OnUpdate", function(self)
            if not self.hpUntil or ns.Now() >= self.hpUntil then T.HidePreview() end
        end)
        preview.samples = {}
    end
    preview:SetSize(style.w, style.h)
    -- Frames cannot be destroyed. Reuse a previously shown configuration,
    -- just as the unlocked mover does, rather than leak another set each time
    -- the player returns to it. The key includes the neighbours' clearances.
    if preview.samples[key] then
        preview.parts = preview.samples[key]
        return
    end
    local parts = {}
    for _, state in ipairs(T.PreviewStates()) do
        parts[state] = T.Sample(preview, state)
        parts[state]:SetAllPoints(preview)
    end
    local soloSeal = not TwistOn() and not check.RetShockOn() and check.SealChipOn()
    parts.seal = (TwistOn() or soloSeal) and T.SealSample(preview, preview, soloSeal) or nil
    if ns.Hammer and ns.Hammer.Sample then
        parts.hammer = ns.Hammer.Sample(preview)
    end
    -- NO BLESSING as in a fight: a notice.
    local hintPlate = NoticePlate(preview)
    hintPlate:SetWidth(PaintNotice(hintPlate, "NO BLESSING"))
    parts.hint = hintPlate
    for _, part in pairs(parts) do part:Hide() end
    preview.parts = parts
    preview.samples[key] = parts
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
        parts.seal:SetShown((TwistOn() or (not check.RetShockOn() and check.SealChipOn())) and not RealSeal())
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
            parts.hammer:SetPoint("LEFT", specs.AnchorFrame(ns.Prot.holyAnchor), "LEFT", 0, 0)
        else
            parts.hammer:SetPoint("BOTTOM", preview, "CENTER", 0, lift)
        end
        parts.hammer:SetShown(hammer)
    end
    -- Paladin NO BLESSING / NO SEAL live in Specs.lua's unified specHint column;
    -- Specs.Preview() renders them there (respecting combatWarnings and combatHint), so hide legacy parts.hint
    -- here to avoid showing duplicate NO BLESSING banners at two different screen positions.
    if parts.hint then parts.hint:SetShown(false) end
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
    local _, hostName = ns.Hammer.Host()
    local key = T.SampleKey() .. " " .. hostName
    if previewFor ~= key then
        BuildPreview(key)
        previewFor = key
    end
    preview:SetScale(ns.TwistScale())
    if preview.parts and preview.parts.hammer and ns.Hammer.Refit then ns.Hammer.Refit(preview.parts.hammer) end
    preview:ClearAllPoints()
    preview:SetPoint("CENTER", UIParent, "CENTER", T.MainPlace())
    -- The hard end, kept by the frame itself while it shows: no timer of the steps is needed for it.
    local states = T.PreviewStates()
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
-- The half that leaves Command: "on", or why "Judgement first" cannot show.
function T.JudgeState()
    local db = ns.db
    local a, b = sealByKey[db.twistA] or T.SEALS[1], sealByKey[db.twistB] or T.SEALS[2]
    if db.twistJudge == false then return "option:twistJudge" end
    if not TwistOn() then return "tileOff" end
    if not J.Wanted(db, a, b) then return "pattern:noCommand" end
    local pair = root and rules[STYLE[db.twistStyle] and db.twistStyle or "card"]
    if not pair then return "notBuilt" end
    local rule = pair[a.key == "command" and 1 or 2]
    if rule.judgeOn then return "on", rule.judgeSeen end
    if rule.judgeFailed then return "failed" end
    return rule.judge and "refused" or "notBuilt"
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
    local style = STYLE[db.twistStyle] and db.twistStyle or "card?"
    Line(nil, { "tile=" .. (why and "off" or "on"), "why=" .. (why or "-"), "style=" .. tostring(style),
        "pattern=" .. a.key .. tostring(db.twistAtA or 3) .. "/" .. b.key .. tostring(db.twistAtB or 3)
            .. "(" .. tostring(T.Pattern() or "custom") .. ")",
        "glow=" .. tostring(db.twistGlow) .. "/" .. tostring(db.twistGlowColor) })
    -- What the addon set on each half of the look shown: on, or what keeps it off (stale: a part the game kept closed).
    local halves = {}
    local pair = rules[STYLE[db.twistStyle] and db.twistStyle or "card"]
    if pair then
        for i, rule in ipairs(pair) do
            local done = rule.done or {}
            local stale = {}
            for _, part in ipairs({ "base", "ready", "more1", "more2", "icon", "at", "fields", "baseAt", "armed" }) do
                if part ~= "armed" or rule.ready.armed then
                    if done[part] == nil then stale[#stale + 1] = part end
                end
            end
            halves[#halves + 1] = "half" .. i .. "=" .. (rule.enabled and "on" or "off")
                .. (#stale > 0 and ("(unset:" .. table.concat(stale, ","):sub(1, 30) .. ")") or "")
                .. (rule.failed and ("(refused:" .. tostring(rule.failed):sub(1, 24) .. ")") or "")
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
    local st = STYLE[db.twistStyle] or STYLE.card
    local marks = st.strip and (st.strip[4] or M.FIELD_H) .. "h/" .. (st.strip[5] or 1) or "-"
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
        w, h = (check.SealHostSize() or M.LABEL_W * 2) / k, M.CAPTION_H
    elseif sealKey == "column" then
        w = M.COLUMN_W
    end
    Line("look", { "marks=" .. marks, "time=mid", ("seal=%dx%d@%.2f"):format(w, h, k),
        "band=" .. (chip ~= nil and chip.banded == true and "on" or (Banded() and "ready" or "off")),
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
-- TWIST's yellow and SWING's green are hollow, each in one signal (ns.UI.SIGNAL): wait (slate, a
-- wait: STRIKE 3, JUDGE while Judgement is not ready yet), warn (ember, a warning: TAUNTS, the chips), amber (only just: SHIELD), block (sky, a guard: SPELL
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
T.Kit = {
    Solid = Solid, Crop = Crop, Glow = Glow, Plate = Plate, PlaqueFill = PlaqueFill, PlaqueText = PlaqueText,
    FitPlaque = FitPlaque, PLAQUES = PLAQUES, EMERALD = EMERALD, YELLOW = YELLOW, SILVER = SILVER, EMPTY = EMPTY,
    BADGE_H = M.BADGE_H, BADGE_SIZE = M.BADGE_SIZE, TEXT_DROP = M.TEXT_DROP, WarnFace = WarnFace,
    FIT_MIN = M.FIT_MIN,
    -- Whether a plate was filled hollow (PlaqueFill with a hollow palette), and with which signal.
    IsHollow = function(plate) return type(plate) == "table" and rawget(plate, "hpHollow") == true end,
    ToneOf = function(plate) return type(plate) == "table" and rawget(plate, "hpTone") or nil end,
    GlowReach = function(...) return T.GlowReachFor(...) end, GlowRoom = function(...) return T.GlowRoomFor(...) end,
}
