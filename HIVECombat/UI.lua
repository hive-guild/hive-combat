-- UI.lua: shared visual tokens, pixel-snapped drawing primitives, safe drag/window chrome,
-- draggable scrollbars, class colours/icons and unified unlock movers for HIVE Combat.
--
-- Loaded right after Media.lua so every window and HUD module can share one look without
-- duplicating helpers. Registers no events and creates no frames at file load time;
-- scale watching starts lazily when the first
-- window opens out of combat.
local _, ns = ...
if ns.legacyPresent then return end -- Migration.lua owns the paused upgrade session.

local UI = {}
ns.UI = UI

-- ---------------------------------------------------------------------------------------------
-- Design tokens: Graphite and silver for controls, ember for focus, gold for combat signals and the wordmark.
-- ---------------------------------------------------------------------------------------------
local COLOR = {
    bg         = { 0.031, 0.035, 0.051 },   -- #08090D
    side       = { 0.059, 0.067, 0.090 },   -- #0F1117
    box        = { 0.086, 0.098, 0.125 },   -- #161920
    inset      = { 0.043, 0.051, 0.071 },   -- #0B0D12
    menuRaised = { 0.137, 0.157, 0.200 },   -- #232833
    raised     = { 0.098, 0.118, 0.153 },   -- HUD chips and bars
    hover      = { 0.165, 0.188, 0.247 },   -- #2A303F
    line       = { 0.196, 0.220, 0.267 },   -- #323844
    edge2      = { 0.333, 0.392, 0.482 },   -- #55647B
    track      = { 0.133, 0.157, 0.200 },   -- stone3
    text       = { 0.933, 0.941, 0.953 },
    navText    = { 0.894, 0.906, 0.937 },   -- #E4E7EF
    dim        = { 0.686, 0.722, 0.780 },
    muted      = { 0.651, 0.690, 0.761 },   -- #A6B0C2
    accent     = { 0.941, 0.176, 0.294 },   -- ember
    solid      = { 0.784, 0.102, 0.224 },   -- emberSolid
    lit        = { 1.000, 0.420, 0.478 },   -- emberText
    onAccent   = { 1, 1, 1 },
    white      = { 1, 1, 1 },
    black      = { 0, 0, 0 },
    plate      = { 0.07, 0.06, 0.04 },
    health     = { 0.78, 0.25, 0.30 },
    gold       = { 1.000, 0.812, 0.329 },   -- HIVE's gold, the edge of the logo's card
    selected   = { 0.188, 0.220, 0.278 },   -- #303847
    menuMark   = { 0.835, 0.882, 0.949 },   -- #D5E1F2
    menuOn     = { 0.957, 0.973, 1.000 },   -- #F4F8FF
    menuHover  = { 0.902, 0.933, 1.000 },   -- #E6EEFF
    switchOff  = { 0.380, 0.427, 0.506 },   -- #616D81
    switchHover = { 0.400, 0.447, 0.529 },  -- #667287
    ok         = { 0.227, 0.816, 0.471 },   -- green status bar when the HIVE combat log is active
    info       = { 0.302, 0.639, 1.000 },   -- calm blue bar for supported foreign filter (MSBT)
    warnInk    = { 0.090, 0.100, 0.120 },   -- warning/card dark ground
    sealInk    = { 0.373, 0.082, 0.141 },   -- missing seal, fading to ink under the word
    warnEdge   = { 0.940, 0.180, 0.290 },   -- warning left accent
    goldText   = { 1.000, 0.860, 0.450 },
    goldEdge   = { 1.000, 0.760, 0.200 },
    -- The Signal design: the material every HUD part is made of.
    ink        = { 0.055, 0.067, 0.086 },   -- #0E1116 obsidian ground (opacity by use, see UI.INK_ALPHA)
    key        = { 0, 0, 0 },               -- the black 1px key line around a part
    rule       = { 0.153, 0.180, 0.224 },   -- #272E39 hairline
    cardEmber  = { 1.000, 0.420, 0.478 },  -- #FF6B7A the one ember of a card's miss line
    neutral    = { 0.700, 0.720, 0.760 },   -- #B2B8C2 an extra attack's card of no known source (Extra.lua)
}
UI.COLOR = COLOR

-- One colour, one meaning: each signal has a line/edge colour and a text colour for a word set on
-- obsidian. Filled plaques (twist, swing) keep their gradients in Twist.lua; everything else is hollow in a tone.
--   now   gold      press it, ready, time to switch        run   emerald  active, covered, a good window
--   miss  ember     missing, wrong, danger                 amber amber    a warning ahead, only just
--   guard sky       defence, a resource, information       wait  slate    waits, later
local SIGNAL = {
    now   = { line = { 1.000, 0.812, 0.329 }, text = { 1.000, 0.890, 0.540 } },   -- #FFCF54 / #FFE38A
    run   = { line = { 0.227, 0.816, 0.471 }, text = { 0.620, 0.945, 0.755 } },   -- #3AD078 / #9EF1C1
    miss  = { line = { 0.941, 0.176, 0.294 }, text = { 1.000, 0.620, 0.655 } },   -- #F02D4B / #FF9EA7
    amber = { line = { 0.961, 0.620, 0.141 }, text = { 1.000, 0.825, 0.400 } },   -- #F59E24 / #FFD266
    guard = { line = { 0.302, 0.639, 1.000 }, text = { 0.690, 0.875, 1.000 } },   -- #4DA3FF / #B0DFFF
    wait  = { line = { 0.290, 0.322, 0.384 }, text = { 0.765, 0.788, 0.831 } },   -- #4A5262 / #C3C9D4
}
UI.SIGNAL = SIGNAL

-- The type scale, in pixels at the house font; nothing on the screen is set below MICRO.
UI.TYPE = { MICRO = 12, LABEL = 13, WORD = 14, TIME = 16, STATUS = 18, CLOCK = 20, AMOUNT = 31, CRIT = 36 }

-- Whether a tone is a warning: miss (missing, danger) or amber (running short). Only a warning carries the coloured edge at
-- its left; everywhere else the word's colour says it alone. t: a tone of UI.Tone.
function UI.IsWarning(t)
    return t ~= nil and (t.line == SIGNAL.miss.line or t.line == SIGNAL.amber.line)
end

-- A signal by its name (UI.SIGNAL) or by an older word for it (the kit's palettes, "gold" hints): the table with .line
-- and .text, and its name. fallback: the signal to take for nil or a word not known.
local TONE_ALIAS = {
    gold = "now", ready = "now", twist = "now", tip = "now",
    ok = "run", swing = "run", emerald = "run", green = "run",
    warn = "miss", ember = "miss", red = "miss", alarm = "miss",
    info = "guard", block = "guard", blue = "guard", sky = "guard",
    slate = "wait", grey = "wait", gray = "wait",
}
function UI.Tone(t, fallback)
    if t == true then return SIGNAL.now, "now" end   -- a plain flag: a tip
    local ty = type(t)
    if ty == "string" then
        local sig = SIGNAL[t]
        if sig then return sig, t end
        local alias = TONE_ALIAS[t]
        if alias then return SIGNAL[alias], alias end
    elseif ty == "table" and t.line and t.text then
        return t
    end
    if fallback ~= nil and fallback ~= t then return UI.Tone(fallback) end
    return nil
end

local BRAND = "Interface\\AddOns\\HIVECombat\\Media\\Brand\\"
local SHAPE_DIR = "Interface\\AddOns\\HIVECombat\\Media\\Shapes\\"
local WORDMARK = { right = 153 / 256, bottom = 36 / 64, ratio = 153 / 36, height = 16 }
UI.BRAND = BRAND
UI.WORDMARK = WORDMARK
local SHAPE = {
    circle   = SHAPE_DIR .. "circle.tga",
    ring     = SHAPE_DIR .. "ring.tga",
    housing  = SHAPE_DIR .. "housing.tga",
    bar      = SHAPE_DIR .. "bar.tga",
    switch   = SHAPE_DIR .. "switch.tga",
    sheen    = SHAPE_DIR .. "sheen.tga",
    divider  = SHAPE_DIR .. "divider.tga",
    vignette = SHAPE_DIR .. "vignette.tga",
    glowEdge = SHAPE_DIR .. "glow_edge.tga",
    cardFade = SHAPE_DIR .. "card_fade.tga",
    cardTop  = SHAPE_DIR .. "card_top.tga",
    star     = SHAPE_DIR .. "crit_star.tga",
}
UI.SHAPE = SHAPE

local CLASS_ICON = {
    PALADIN = "ClassIcon_Paladin", SHAMAN = "ClassIcon_Shaman", WARRIOR = "ClassIcon_Warrior",
    DRUID   = "ClassIcon_Druid",   ROGUE  = "ClassIcon_Rogue",  HUNTER  = "ClassIcon_Hunter",
    MAGE    = "ClassIcon_Mage",    WARLOCK = "ClassIcon_Warlock", PRIEST = "ClassIcon_Priest",
}
UI.CLASS_ICON = CLASS_ICON

-- Official WoW Forever (1.60.1.71091) talent-tree header icons from TraitNodeGroupDisplayInfo -> SkillLine.
-- Druid Feral (Cat) keeps Cat Form to stay distinct from Bear's Bear Form; Rogue splits across all
-- three trees (Assassination, Combat, Subtlety); Priest Holy / Discipline uses the Holy talent-tree icon.
local SPEC_ICON = {
    ret          = "Spell_Holy_AuraOfLight",          -- Paladin Retribution (SkillLine 184, FileID 135873)
    prot         = "Spell_Holy_DevotionAura",         -- Paladin Protection (SkillLine 267, FileID 135893)
    healPaladin  = "Spell_Holy_HolyBolt",             -- Paladin Holy (SkillLine 594, FileID 135920)
    enh          = "Spell_Nature_LightningShield",    -- Shaman Enhancement (SkillLine 373, FileID 136051)
    elemental    = "Spell_Nature_Lightning",          -- Shaman Elemental (SkillLine 375, FileID 136048)
    healShaman   = "Spell_Nature_MagicImmunity",      -- Shaman Restoration (SkillLine 374, FileID 136052)
    warriorTank  = "Ability_Warrior_DefensiveStance", -- Warrior Protection (SkillLine 257, FileID 132341)
    arms         = "Ability_Rogue_Eviscerate",        -- Warrior Arms (SkillLine 26, FileID 132292)
    fury         = "Ability_Warrior_InnerRage",       -- Warrior Fury (SkillLine 256, FileID 132347)
    bear         = "Ability_Racial_BearForm",         -- Druid Feral Combat / Bear (SkillLine 134, FileID 132276)
    feral        = "Ability_Druid_CatForm",           -- Druid Feral (Cat; distinct from Bear, FileID 132115)
    balance      = "Spell_Nature_StarFall",           -- Druid Balance (SkillLine 574, FileID 136096)
    healDruid    = "Spell_Nature_HealingTouch",       -- Druid Restoration (SkillLine 573, FileID 136041)
    rogueAssa    = "Ability_Rogue_Eviscerate",        -- Rogue Assassination (SkillLine 253, FileID 132292)
    rogueCombat  = "Ability_BackStab",                -- Rogue Combat (SkillLine 38, FileID 132090)
    rogueSub     = "Ability_Stealth",                 -- Rogue Subtlety (SkillLine 39, FileID 132320)
    rogue        = "Ability_BackStab",                -- Fallback alias (Combat tree dagger)
    hunter       = "Ability_Hunter_SwiftStrike",      -- Hunter Survival (SkillLine 51, FileID 132215)
    hunterBM     = "Ability_Hunter_BeastTaming",      -- Hunter Beast Mastery (SkillLine 50, FileID 132164)
    hunterMM     = "Ability_Marksmanship",            -- Hunter Marksmanship (SkillLine 163, FileID 132222)
    mageArcane   = "Spell_Holy_MagicalSentry",        -- Mage Arcane (SkillLine 237, FileID 135932)
    mageFire     = "Spell_Fire_FireBolt02",           -- Mage Fire (SkillLine 8, FileID 135810)
    mageFrost    = "Spell_Frost_FrostBolt02",         -- Mage Frost (SkillLine 6, FileID 135846)
    wlAff        = "Spell_Shadow_DeathCoil",          -- Warlock Affliction (SkillLine 355, FileID 136145)
    wlDemo       = "Spell_Shadow_Metamorphosis",      -- Warlock Demonology (SkillLine 354, FileID 136172)
    wlDestro     = "Spell_Shadow_RainOfFire",         -- Warlock Destruction (SkillLine 593, FileID 136186)
    priestShadow = "Spell_Shadow_ShadowWordPain",     -- Priest Shadow (SkillLine 78, FileID 136207)
    healPriest   = "Spell_Holy_HolyBolt",             -- Priest Holy (SkillLine 56, FileID 135920)
}
UI.SPEC_ICON = SPEC_ICON

local CLASS_FALLBACK = {
    PALADIN = { 0.961, 0.549, 0.729 }, SHAMAN  = { 0.000, 0.439, 0.867 },
    WARRIOR = { 0.780, 0.612, 0.431 }, DRUID   = { 1.000, 0.490, 0.039 },
    ROGUE   = { 1.000, 0.957, 0.408 }, HUNTER  = { 0.667, 0.827, 0.447 },
    MAGE    = { 0.247, 0.780, 0.922 }, WARLOCK = { 0.529, 0.533, 0.933 },
    PRIEST  = { 1.000, 1.000, 1.000 },
}

-- Window scaling shared across Options, Intro and CheckWindow (matches pixel-perfect UIs).
local WINDOW_SHARE = 0.52
local WINDOW_H = 720
local SCALE_MAX = 2
local DEFAULT_PAD = 22

UI.px = 1

-- ---------------------------------------------------------------------------------------------
-- Pixel math & drawing primitives
-- ---------------------------------------------------------------------------------------------
local function PlainNum(v)
    return type(v) == "number" and (not ns.Plain or ns.Plain(v))
end
UI.PlainNum = PlainNum

-- The windows' scale: integer steps only (1.0 or 2.0). WoW rasterizes FontStrings at their
-- unscaled UI size and GPU-stretches child frames with fractional SetScale (like 1.25 or 1.5), which
-- made text inside 1440p windows look hard-scaled and unevenly spaced while 1.0 HUD elements stayed crisp.
-- With the actual 644 px window height, 1080p-1600p render 1:1 native pixel-perfect (scale 1.0) and 4K+ scale 2.0.
UI.WINDOW_STEPS = { 1.0, 2.0 }
function UI.WindowScale()
    local ok, height = false, nil
    if UIParent and UIParent.GetHeight then ok, height = pcall(UIParent.GetHeight, UIParent) end
    if not (ok and PlainNum(height) and height > 0) then return 1 end
    local wanted = math.max(1, math.min(SCALE_MAX, height * WINDOW_SHARE / WINDOW_H))
    local best, gap = 1, math.huge
    for _, step in ipairs(UI.WINDOW_STEPS) do
        local d = math.abs(step - wanted)
        if d < gap - 1e-9 then best, gap = step, d end
    end
    return best
end

function UI.PixelSize(frame, fallbackScale)
    local okE, effective = false, nil
    if frame and frame.GetEffectiveScale then okE, effective = pcall(frame.GetEffectiveScale, frame) end
    local okP, _, physical = false, nil, nil
    if GetPhysicalScreenSize then okP, _, physical = pcall(GetPhysicalScreenSize) end
    if okE and okP and PlainNum(effective) and effective > 0 and PlainNum(physical) and physical > 0 then
        local px = 768 / physical / effective
        if px == px and px >= 0.1 and px <= 8 then return px end
    end
    local s = fallbackScale
    if not PlainNum(s) and frame and frame.GetScale then
        local okS, got = pcall(frame.GetScale, frame)
        if okS then s = got end
    end
    return (PlainNum(s) and s > 0) and (1 / s) or 1
end

function UI.WholePixels(frame, units)
    local px = UI.PixelSize(frame)
    local minPx = math.max(1, math.ceil((units or 1) / px - 1e-6))
    return minPx * px
end

-- A figure in the middle of its box, centred to the pixel:
-- across by the box's middle, upright by the figures' own middle, not their line's, each font by its own measures:
--   Overpass Bold: figures from the baseline to 0.71 em (0..1424 of 2000), the line from -0.38 to 0.88 em, so the
--     figures' middle is 0.1 em above the line's: a figure set in the middle of its line stands that much too high
--     (16 px: 1.6 px; at 14 px the plaques' TEXT_DROP of -1, measured in the client). Every font not named here keeps it.
--   HIVE Highway (tools/house_font.py): figures 0..718 of 1026 units (round ones -10..728), the line
--     -240..960, so their middles are a unit apart: 0.
-- Every text that asks for it stands in the house font (ns.SetFont without a path: only the cards take the chosen
-- font, and they do not ask), so the house font's value is the default, also while Overpass stands in for Highway
-- after a fresh start (Media.lua): the anchors are set once and fit as Highway comes; a font change in the settings
-- moves none of them. path: a text in another font names its file. Whole units, as the plaques'.
UI.FIGURE_DROP = 0.1          -- Overpass Bold and every font not measured here
UI.FIGURE_DROP_HOUSE = 0      -- HIVE Highway
function UI.FigureDropFactor(path)
    if path == nil or (type(path) == "string" and path:lower():find("hivehighway", 1, true)) then
        return UI.FIGURE_DROP_HOUSE
    end
    return UI.FIGURE_DROP
end
function UI.FigureDrop(size, path)
    local drop = math.floor((size or 12) * UI.FigureDropFactor(path) + 0.5)
    return drop == 0 and 0 or -drop   -- never -0, which a check line would print as "-0"
end

function UI.Unsnap(tex)
    if not tex then return tex end
    if tex.SetSnapToPixelGrid then pcall(tex.SetSnapToPixelGrid, tex, false) end
    if tex.SetTexelSnappingBias then pcall(tex.SetTexelSnappingBias, tex, 0) end
    return tex
end

local function Paint(tex, color, alpha)
    tex:SetColorTexture(color[1], color[2], color[3], alpha ~= nil and alpha or (color[4] or 1))
end
UI.Paint = Paint

local function Fill(parent, layer, color, alpha, sublevel)
    local t = sublevel ~= nil and parent:CreateTexture(nil, layer, nil, sublevel) or parent:CreateTexture(nil, layer)
    Paint(t, color, alpha)
    UI.Unsnap(t)
    return t
end
UI.Fill = Fill

-- A piece running from one colour at its foot to another at its top. Without gradients it keeps the mean of the two.
function UI.Blend(tex, foot, top)
    Paint(tex, COLOR.white, 1)
    local color = _G.CreateColor
    if type(color) == "function" and tex.SetGradient and pcall(tex.SetGradient, tex, "VERTICAL",
        color(foot[1], foot[2], foot[3], 1), color(top[1], top[2], top[3], 1)) then return end
    Paint(tex, { (foot[1] + top[1]) / 2, (foot[2] + top[2]) / 2, (foot[3] + top[3]) / 2 })
end
-- The HUD tiles' material: a dark ground a little lighter at the top (UI.Blend from ink to raised) with a fine light on
-- its upper edge, black round it with its corners cut by one step.
UI.LIGHT = 0.09

local function Tint(fs, color, alpha)
    if alpha ~= nil then
        fs:SetTextColor(color[1], color[2], color[3], alpha)
    else
        fs:SetTextColor(color[1], color[2], color[3])
    end
end
UI.Tint = Tint

local function Text(parent, size, color, text, flags)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    if ns.SetFont then
        ns.SetFont(fs, size, flags or "")
    elseif fs.SetFontObject then
        fs:SetFontObject(GameFontNormalLarge)
    end
    Tint(fs, color)
    fs:SetText(text or "")
    return fs
end
UI.Text = Text

-- Four pixel-snapped 1px edges inside `parent`; returned so callers can recolour on hover.
local function Border(parent, color, px, layer, alpha)
    local size = px or UI.px or 1
    local draw = layer or "BORDER"
    local e = {}
    for i = 1, 4 do e[i] = Fill(parent, draw, color, alpha) end
    e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT"); e[1]:SetHeight(size)
    e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT"); e[2]:SetHeight(size)
    e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT"); e[3]:SetWidth(size)
    e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT"); e[4]:SetWidth(size)
    return e
end
UI.Border = Border

local function PaintBorder(edges, color, alpha)
    if not edges then return end
    for i = 1, 4 do Paint(edges[i], color, alpha) end
end
UI.PaintBorder = PaintBorder

-- A missing texture can draw green regardless of its tint. Use the game's circle as
-- a texture so PanelEnds can still crop each corner to its own quarter.
function UI.SetShape(tex, path)
    if tex:SetTexture(path) ~= false then return end
    if path == SHAPE.circle and tex:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask") ~= false then
        tex.hpCircleMask = true
        return
    end
    -- Keep signals tintable and omit unavailable decoration.
    local tintable = path == SHAPE.switch or path == SHAPE.circle or path == SHAPE.bar
    Paint(tex, COLOR.white, tintable and 1 or 0)
end

function UI.Shape(parent, layer, path, sublevel)
    local tex = UI.Unsnap(parent:CreateTexture(nil, layer, nil, sublevel or 0))
    UI.SetShape(tex, path)
    return tex
end

function UI.PaintSwitch(t, on, hover)
    local track = on and (hover and COLOR.menuOn or COLOR.menuMark) or (hover and COLOR.switchHover or COLOR.switchOff)
    local knob = on and COLOR.inset or (hover and COLOR.white or COLOR.text)
    t.track:SetVertexColor(track[1], track[2], track[3])
    t.knob:SetVertexColor(knob[1], knob[2], knob[3])
    if t.lastOn == on then return end
    t.lastOn = on
    t.knob:ClearAllPoints()
    if on then t.knob:SetPoint("RIGHT", t, "RIGHT", -2, 0)
    else t.knob:SetPoint("LEFT", t, "LEFT", 2, 0) end
end

-- Rounded ends use the same opaque fill and the four quarters of the
-- switch knob. They remain attached when a translated label wraps.
function UI.PanelEnds(parent, body, color, radius)
    local ends = {}
    local function End(edge, base, mirror)
        local span = Fill(parent, "BACKGROUND", color)
        span:SetPoint(edge .. "LEFT", body, base .. "LEFT", radius, 0)
        span:SetPoint(edge .. "RIGHT", body, base .. "RIGHT", -radius, 0)
        span:SetHeight(radius)
        ends[#ends + 1] = span
        for i = 0, 1 do
            local side = i == 0 and "LEFT" or "RIGHT"
            local cap = UI.Shape(parent, "BACKGROUND", SHAPE.circle)
            cap:SetSize(radius, radius)
            cap:SetPoint(edge .. side, body, base .. side)
            cap:SetTexCoord(i / 2, (i + 1) / 2, mirror, mirror + 0.5)
            cap:SetVertexColor(color[1], color[2], color[3])
            ends[#ends + 1] = cap
        end
    end
    End("BOTTOM", "TOP", 0)
    End("TOP", "BOTTOM", 0.5)
    return ends
end

function UI.PaintChoice(b, chosen, hover)
    b.chosen = chosen
    local tab = b.pageTab
    if tab then
        b.fill:SetVertexColor(COLOR.menuHover[1], COLOR.menuHover[2], COLOR.menuHover[3], chosen and 1 or hover and 0.6 or 0)
    else
        Paint(b.fill, chosen and COLOR.selected or COLOR.menuHover, chosen and 1 or hover and 0.08 or 0)
    end
    Paint(b.mark, hover and COLOR.menuOn or (tab and COLOR.lit or COLOR.menuMark))
    b.mark:SetShown(chosen)
    Tint(b.label, chosen and COLOR.menuOn or hover and COLOR.text or COLOR.dim)
end

function UI.SetupChoice(b, pageTab)
    b.pageTab = pageTab == true
    if pageTab then
        UI.SetShape(b.fill, SHAPE.sheen)
        b.fill:SetTexCoord(0, 1, 1, 0)
    end
    local mark = Fill(b, "ARTWORK", COLOR.lit, 1, 1)
    mark:SetPoint("BOTTOMLEFT", b.fill, "BOTTOMLEFT")
    mark:SetPoint("BOTTOMRIGHT", b.fill, "BOTTOMRIGHT")
    mark:SetHeight(pageTab and 2 or 1)
    mark:Hide()
    b.mark = mark
    b:SetScript("OnEnter", function(self) UI.PaintChoice(self, self.chosen, true) end)
    b:SetScript("OnLeave", function(self) UI.PaintChoice(self, self.chosen) end)
end

function UI.ResizeBorder(edges, px)
    if not edges then return end
    local size = px or UI.px or 1
    edges[1]:SetHeight(size)
    edges[2]:SetHeight(size)
    edges[3]:SetWidth(size)
    edges[4]:SetWidth(size)
end

-- Outer 1px black contrast contour around a floating window (Guild Tools style), so dark panels
-- stay crisp over bright WoW zones and busy combat effects.
local function LayoutOutline(e, parent, size)
    e[1]:ClearAllPoints()
    e[1]:SetPoint("BOTTOMLEFT", parent, "TOPLEFT", -size, 0)
    e[1]:SetPoint("BOTTOMRIGHT", parent, "TOPRIGHT", size, 0)
    e[1]:SetHeight(size)
    e[2]:ClearAllPoints()
    e[2]:SetPoint("TOPLEFT", parent, "BOTTOMLEFT", -size, 0)
    e[2]:SetPoint("TOPRIGHT", parent, "BOTTOMRIGHT", size, 0)
    e[2]:SetHeight(size)
    e[3]:ClearAllPoints()
    e[3]:SetPoint("TOPRIGHT", parent, "TOPLEFT", 0, 0)
    e[3]:SetPoint("BOTTOMRIGHT", parent, "BOTTOMLEFT", 0, 0)
    e[3]:SetWidth(size)
    e[4]:ClearAllPoints()
    e[4]:SetPoint("TOPLEFT", parent, "TOPRIGHT", 0, 0)
    e[4]:SetPoint("BOTTOMLEFT", parent, "BOTTOMRIGHT", 0, 0)
    e[4]:SetWidth(size)
end

function UI.Outline(parent, px, alpha)
    local size = px or UI.px or 1
    local a = alpha or 0.90
    local e = { parent = parent }
    for i = 1, 4 do e[i] = Fill(parent, "BACKGROUND", COLOR.black, a, -2) end
    LayoutOutline(e, parent, size)
    return e
end

function UI.ResizeOutline(edges, px)
    if not edges then return end
    local parent = edges.parent or (edges[1] and edges[1].GetParent and edges[1]:GetParent())
    if not parent then UI.ResizeBorder(edges, px); return end
    LayoutOutline(edges, parent, px or UI.px or 1)
end

-- Dark recessed box: 1px black outline, inner ink surface, subtle top hairline, optional left accent.
function UI.Box(parent, x, y, w, h, opts)
    local sub = opts and opts.sub or 0
    local ink = opts and opts.ink or COLOR.warnInk
    local ruleColor = opts and opts.rule or COLOR.line
    local outline = Fill(parent, "BACKGROUND", COLOR.black, opts and opts.outlineAlpha or 1, sub)
    if x ~= nil and y ~= nil then
        outline:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
        outline:SetSize(w, h)
    else
        outline:SetAllPoints(parent)
    end
    local body = Fill(parent, "BACKGROUND", ink, opts and opts.alpha or 1, sub + 1)
    body:SetPoint("TOPLEFT", outline, "TOPLEFT", 1, -1)
    body:SetPoint("BOTTOMRIGHT", outline, "BOTTOMRIGHT", -1, 1)
    local rule
    if not (opts and opts.noRule) then
        rule = Fill(parent, "BACKGROUND", ruleColor, opts and opts.ruleAlpha or 1, sub + 2)
        rule:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
        rule:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, 0)
        rule:SetHeight(1)
    end
    local accent
    if opts and opts.accent then
        accent = Fill(parent, "ARTWORK", opts.accent, opts.accentAlpha or 1)
        accent:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
        accent:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
        accent:SetWidth(opts.accentW or 2)
    end
    return outline, body, rule, accent
end

-- ---------------------------------------------------------------------------------------------
-- Game spell icons & unified 9-class colours
-- ---------------------------------------------------------------------------------------------
function UI.SpellTexture(spellID)
    if type(spellID) ~= "number" then return nil end
    local get = C_Spell and C_Spell.GetSpellTexture
    if type(get) ~= "function" then return nil end
    local ok, tex = pcall(get, spellID)
    if ok and tex ~= nil and (not ns.Plain or ns.Plain(tex)) then return tex end
    return nil
end

function UI.SpellIcon(parent, spellID, size)
    local texture
    if type(spellID) == "string" and spellID ~= "" then
        texture = spellID:find("\\", 1, true) and spellID or ("Interface\\Icons\\" .. spellID)
    else
        texture = UI.SpellTexture(spellID)
        if not texture then return nil end
    end
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    icon:SetTexture(texture)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return icon
end

function UI.ClassIconPath(class)
    if type(class) ~= "string" then return nil end
    local name = CLASS_ICON[class:upper()]
    return name and ("Interface\\Icons\\" .. name) or nil
end

-- Accepts either "PALADIN" or "paladin". Returns { r, g, b } for any of the 9 Forever classes,
-- or nil for an unknown token (e.g. "all" in Options' sidebar).
local classColorCache, classColorRef, classColorApi = {}, nil, nil
function UI.ClassColor(token)
    if type(token) ~= "string" then return nil end
    local colors = _G.RAID_CLASS_COLORS
    local classColor = _G.C_ClassColor
    if colors ~= classColorRef or classColor ~= classColorApi then
        classColorCache, classColorRef, classColorApi = {}, colors, classColor
    end
    local cached = classColorCache[token]
    if cached ~= nil then return cached or nil end
    local upper = CLASS_FALLBACK[token] and token or token:upper()
    local fallback = CLASS_FALLBACK[upper]
    if not fallback then
        classColorCache[token] = false
        return nil
    end
    local color = type(colors) == "table" and colors[upper] or nil
    if type(color) ~= "table" and classColor and classColor.GetClassColor then
        local ok, got = pcall(classColor.GetClassColor, upper)
        if ok then color = got end
    end
    local out
    if type(color) == "table" and PlainNum(color.r) and PlainNum(color.g) and PlainNum(color.b) then
        out = { color.r, color.g, color.b }
    else
        out = { fallback[1], fallback[2], fallback[3] }
    end
    classColorCache[token] = out
    classColorCache[upper] = out
    return out
end

function UI.ClassColorRGB(token)
    local c = UI.ClassColor(token)
    if c then return c[1], c[2], c[3] end
    return 0.80, 0.80, 0.80
end

-- ---------------------------------------------------------------------------------------------
-- Tooltips, buttons, header chrome & safe dragging
-- ---------------------------------------------------------------------------------------------
-- Tooltip headings share one gold, independent of the menu hover colour.
UI.TIP = {
    title = COLOR.goldText,
    text  = COLOR.text,
    hint  = COLOR.dim,
    warn  = SIGNAL.miss.text,
    dim   = COLOR.dim,
    gold  = COLOR.goldText,
    ok    = SIGNAL.run.text,
    info  = SIGNAL.guard.text,
}
-- The r, g, b of a kind of tip line ("title", "text", "hint", "warn"); "text" where the kind is none of them.
function UI.TipColor(kind)
    local c = UI.TIP[kind] or UI.TIP.text
    return c[1], c[2], c[3]
end
-- The tip's first line, its title.
function UI.TipTitle(tt, text, kind)
    if not (tt and tt.SetText) then return end
    local r, g, b = UI.TipColor(kind or "title")
    tt:SetText(text or "", r, g, b)
end
-- A line under it, wrapped unless nowrap: kind "text" (the default), "hint" or "warn"; "title" for a title added as a
-- line (a tip built with AddLine alone).
function UI.TipLine(tt, text, kind, nowrap)
    if not (tt and tt.AddLine) then return end
    local r, g, b = UI.TipColor(kind or "text")
    tt:AddLine(text or "", r, g, b, nowrap ~= true)
end

-- The game's own tooltip: the title, why the setting rests, then its text. It is never hidden while
-- another owner holds it.
local function ShowTip(owner, title, tip, paused)
    if type(tip) == "function" then tip = tip() end
    local tt = GameTooltip
    if not ((tip or paused) and tt) then return end
    tt:SetOwner(owner, "ANCHOR_RIGHT", 6, 0)
    if tt.ClearLines then tt:ClearLines() end
    UI.TipTitle(tt, title)
    if paused then UI.TipLine(tt, paused, "warn") end
    if tip and tip ~= "" then UI.TipLine(tt, tip) end
    tt:Show()
end
local function HideTip(owner)
    local tt = GameTooltip
    if not tt or (owner and tt.IsOwned and not tt:IsOwned(owner)) then return end
    tt:Hide()
end
UI.ShowTip, UI.HideTip = ShowTip, HideTip

-- WoW's own item tooltip with at most two lines of ours under it (no card of our own).
-- fill(tt) puts the item in and answers what the client did; title stands where there is no item, or none yet. Each line
-- is { text, kind }. What you wear is not shown beside it, even with "always compare" on; the client takes that back as
-- the tooltip hides, and Shift compares as everywhere. An owner with an UpdateTooltip is asked again by the client while
-- it is hovered, as its own bag slots are: cooldowns run, and item data that came late fills in.
UI.ITEM_TIP_LINES = 2
function UI.ShowItemTip(owner, title, fill, lines)
    local tt = GameTooltip
    if not (owner and tt and tt.SetOwner) then return end
    tt:SetOwner(owner, "ANCHOR_RIGHT", 6, 0)
    tt.suppressAutomaticCompareItem = true
    local ok, shown = false, nil
    if fill then ok, shown = pcall(fill, tt) end
    if not (ok and ns.Plain(shown) and shown == true) then
        if tt.ClearLines then tt:ClearLines() end
        UI.TipTitle(tt, title)
    end
    for i = 1, math.min(UI.ITEM_TIP_LINES, #lines) do UI.TipLine(tt, lines[i][1], lines[i][2]) end
    tt:Show()
end

-- A pooled row may change while a mouse button is down. A live value
-- update is harmless, but a new destination needs a new click.
function UI.ClickEntry(button, identity, pick)
    local function Target(entry) return entry and (identity and entry[identity] or entry) or false end
    button:SetScript("OnMouseDown", function(self, key)
        if key == "LeftButton" or key == "RightButton" then
            self[key == "RightButton" and "heldRight" or "heldLeft"] = Target(rawget(self, "entry"))
        end
    end)
    button:SetScript("OnClick", function(self, key)
        local field = key == "RightButton" and "heldRight" or "heldLeft"
        local held, entry = rawget(self, field), rawget(self, "entry")
        self[field] = nil
        if entry and (held == nil or held == Target(entry)) then pick(entry, key) end
    end)
end

function UI.Button(parent, text, width, primary, onClick, tip, px)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 22)
    b.primary = primary == true
    b.ghost = false
    b.restAlpha = 0.5
    b.restColor = COLOR.text
    b.bg = Fill(b, "BACKGROUND", COLOR.track, 0.5)
    b.bg:SetAllPoints()
    b.edges = Border(b, COLOR.line, px)
    b.label = Text(b, 12, COLOR.text, text)
    b.label:SetAllPoints(b)
    b.label:SetJustifyH("CENTER")
    b.label:SetJustifyV("MIDDLE")
    b.glow = Fill(b, "ARTWORK", COLOR.white, 0)
    b.glow:SetAllPoints()
    -- Reserve red for replacing a binding, settings or slots.
    function b:SetPrimary(on, destructive)
        self.primary = on == true
        self.destructive = self.primary and destructive == true
        self.primaryColor = self.primary and (self.destructive and COLOR.onAccent or COLOR.inset)
        local bgAlpha = self.primary and 1 or (self.ghost and 0 or self.restAlpha)
        local edgeAlpha = self.primary and 1 or 0
        Paint(self.bg, self.destructive and COLOR.solid or self.primary and COLOR.menuMark or COLOR.menuRaised, bgAlpha)
        PaintBorder(self.edges, self.destructive and COLOR.solid or self.primary and COLOR.menuMark or COLOR.line, edgeAlpha)
        Tint(self.label, self.primaryColor or self.restColor)
        UI.ControlTint(self, self.primaryColor or self.restColor)
        Paint(self.glow, COLOR.white, 0)
    end
    function b:SetGhost(on)
        self.ghost = on == true
        self.restAlpha = self.ghost and 0 or 0.5
        self.restColor = self.ghost and COLOR.dim or COLOR.text
        self:SetPrimary(self.primary, self.destructive)
    end
    b:SetPrimary(primary)
    b:SetScript("OnEnter", function(self)
        if self.primary then
            Paint(self.glow, self.destructive and COLOR.white or COLOR.menuHover, 0.05)
        else
            if self.ghost then Paint(self.bg, COLOR.menuHover, 0.05)
            else Paint(self.bg, COLOR.selected, 0.75) end
            PaintBorder(self.edges, COLOR.menuMark, self.ghost and 0.4 or 0.8)
            Tint(self.label, COLOR.text)
        end
        UI.ControlTint(self, self.primaryColor or COLOR.text)
        ShowTip(self, self.label.GetText and self.label:GetText() or text, tip)
    end)
    b:SetScript("OnLeave", function(self)
        if self.primary then
            Paint(self.glow, COLOR.white, 0)
        elseif self.ghost then
            Paint(self.bg, COLOR.track, 0)
            PaintBorder(self.edges, COLOR.line, 0)
            Tint(self.label, self.restColor)
        else
            Paint(self.bg, COLOR.menuRaised, self.restAlpha)
            PaintBorder(self.edges, COLOR.line, 0)
            Tint(self.label, self.restColor)
        end
        UI.ControlTint(self, self.primaryColor or self.restColor)
        HideTip(self)
    end)
    b:SetScript("OnClick", onClick)
    return b
end

function UI.GhostButton(parent, text, width, onClick, tip, px)
    local b = UI.Button(parent, text, width, false, onClick, tip, px)
    b:SetGhost(true)
    return b
end

function UI.CloseButton(header, pad, onClick)
    local close = CreateFrame("Button", nil, header)
    close:SetSize(28, 28)
    close:SetPoint("RIGHT", header, "RIGHT", -((pad or DEFAULT_PAD) - 8), 0)
    close.hover = Fill(close, "BACKGROUND", COLOR.white, 0)
    close.hover:SetAllPoints()
    close.label = Text(close, 18, COLOR.dim, "×")
    close.label:SetPoint("CENTER", 0, 0)
    close.restColor = COLOR.dim
    UI.Action(close, "close", "only", 16)
    close:SetScript("OnEnter", function(self)
        Paint(self.hover, COLOR.menuHover, 0.05)
        Tint(self.label, COLOR.lit)
        UI.ControlTint(self, COLOR.lit)
    end)
    close:SetScript("OnLeave", function(self)
        Paint(self.hover, COLOR.white, 0)
        Tint(self.label, COLOR.dim)
        UI.ControlTint(self, COLOR.dim)
    end)
    close:SetScript("OnClick", onClick)
    return close
end

-- Native texel rectangles in the 256 x 256 atlas.
-- Use a filtered texture only for our artwork. Never change Blizzard icon filtering.
local SIGNETS = {
    { 158, 69, 25 }, { 1, 69, 33 }, { 181, 1, 41 },
    { 129, 1, 50 }, { 69, 1, 58 }, { 1, 1, 66 },
}
local WORDS = {
    { 140, 130, 45, 10 }, { 78, 130, 60, 14 }, { 1, 130, 75, 18 },
    { 108, 104, 90, 21 }, { 1, 104, 105, 24 }, { 36, 69, 120, 28 },
}
local function BrandTexture(tex, name)
    local path = BRAND .. name
    local ok, loaded = pcall(tex.SetTexture, tex, path, nil, nil, "TRILINEAR")
    if ok and loaded ~= false then return true end
    ok, loaded = pcall(tex.SetTexture, tex, path)
    return ok and loaded ~= false
end

-- Dedicated logo textures only. A minimap collector may copy the whole
-- source file and discard its UVs, so keep the standalone signet here.
-- round: without its ground, for the round button on the minimap.
function UI.SetBrandIcon(tex, round)
    UI.Unsnap(tex)
    if not (round and BrandTexture(tex, "minimap")) and not BrandTexture(tex, "icon") then
        tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    end
    tex:SetTexCoord(0, 1, 0, 1)
end

local function BrandRect(tex, rects, height)
    local best, distance = nil, math.huge
    for _, r in ipairs(rects) do
        local d = math.abs(height - (r[4] or r[3]))
        if d <= distance then best, distance = r, d end
    end
    if not BrandTexture(tex, "header") then return false end
    local x, y, w, h = best[1], best[2], best[3], best[4] or best[3]
    tex:SetTexCoord(x / 256, (x + w) / 256, y / 256, (y + h) / 256)
    return true
end

function UI.ApplyBrand(header, px)
    local b = header and header.brand
    if not b then return end
    px = px or UI.PixelSize(header)
    local function round(n) return math.floor(n + 0.5) end
    local side, width, height = round(33 / px), round(60 / px), round(14 / px)
    local signet, word = b.signet, b.word
    if not BrandRect(signet, SIGNETS, side) then
        UI.SetBrandIcon(signet)
    end
    if not BrandRect(word, WORDS, height) then
        BrandTexture(word, "wordmark")
        word:SetTexCoord(0, WORDMARK.right, 0, WORDMARK.bottom)
    end
    local left = round(b.pad / px)
    local h = header:GetHeight() / px
    signet:ClearAllPoints()
    signet:SetSize(side * px, side * px)
    signet:SetPoint("TOPLEFT", header, "TOPLEFT", left * px, -round((h - side) / 2) * px)
    -- The wordmark and COMBAT under it, together as high as the signet.
    word:ClearAllPoints()
    word:SetSize(width * px, height * px)
    word:SetPoint("TOPLEFT", signet, "TOPRIGHT", round(9 / px) * px, -round(1 / px) * px)
    b.title:ClearAllPoints()
    b.title:SetPoint("TOPLEFT", word, "BOTTOMLEFT", 0, -round(4 / px) * px)
end

-- The head of every window: HIVE's signet and wordmark, COMBAT under it in gold and the logo's face.
function UI.BrandHead(header, opts)
    local signet = UI.Unsnap(header:CreateTexture(nil, "ARTWORK"))
    local word = UI.Unsnap(header:CreateTexture(nil, "ARTWORK"))
    local title = header:CreateFontString(nil, "OVERLAY")
    ns.SetBodyFont(title, 15, "", "title")
    Tint(title, COLOR.gold)
    title:SetText(ns.BRAND_LABEL)
    header.brand = { signet = signet, word = word, title = title, pad = opts and opts.pad or DEFAULT_PAD }
    UI.ApplyBrand(header)
    return word
end

-- Safe combat check (pcall + ns.Plain so secret values or restricted calls never throw).
local function CombatLocked()
    local f = _G.InCombatLockdown
    if type(f) ~= "function" then return false end
    local ok, v = pcall(f)
    return ok and (not ns.Plain or ns.Plain(v)) and v == true
end
UI.CombatLocked = CombatLocked

-- Safe drag helper: guards combat lockdown (unless allowInCombat), tracks active drag state,
-- and always calls StopMovingOrSizing() if target or handle hides mid-drag (ESC / combat start).
function UI.MakeDraggable(handle, target, opts)
    target = target or handle
    opts = opts or {}
    target:SetMovable(true)
    if opts.clamp ~= false then target:SetClampedToScreen(true) end
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    local dragging = false
    local function CancelDrag()
        if not dragging then return end
        dragging = false
        if target.StopMovingOrSizing then target:StopMovingOrSizing() end
        if opts.onCancel then opts.onCancel(target) end
    end
    handle:SetScript("OnDragStart", function()
        if not opts.allowInCombat and CombatLocked() then return end
        if opts.guard and not opts.guard() then return end
        dragging = true
        if opts.onStart then opts.onStart(target) end
        if target.StartMoving then target:StartMoving() end
    end)
    handle:SetScript("OnDragStop", function()
        local was = dragging
        dragging = false
        if target.StopMovingOrSizing then target:StopMovingOrSizing() end
        if was and opts.onStop then opts.onStop(target) end
    end)
    local function ChainHide(frame)
        local prev = frame.GetScript and frame:GetScript("OnHide")
        frame:SetScript("OnHide", function(self, ...)
            CancelDrag()
            if prev then prev(self, ...) end
        end)
    end
    ChainHide(target)
    if handle ~= target then ChainHide(handle) end
    return CancelDrag
end

-- Use the same names, modifier order and ignored keys as the game's
-- binding menu. A modifier on its own is only the start of a chord.
function UI.KeyCombo(input)
    if type(input) ~= "string" or input == "" then return end
    local key = _G.GetConvertedKeyOrButton(input):upper()
    if key == "ESCAPE" or _G.IsKeyPressIgnoredForBinding(key) then return end
    return _G.CreateKeyChordStringUsingMetaKeyState(key)
end

-- Only our own edit boxes may give the keyboard back when combat starts. A
-- player typing in chat or another addon's window keeps their text and focus.
do
    local edits = {}
    function UI.EditBox(parent)
        local box = CreateFrame("EditBox", nil, parent)
        box:SetAutoFocus(false)
        if box:HasFocus() then box:ClearFocus() end
        edits[#edits + 1] = box
        return box
    end
    function UI.ReleaseFocus()
        for _, box in ipairs(edits) do
            if box.HasFocus and box:HasFocus() then box:ClearFocus() end
        end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Draggable 4px scrollbar (track + thumb + hover + click-on-track + OnHide cleanup)
-- ---------------------------------------------------------------------------------------------
function UI.Scrollbar(parent, opts)
    opts = opts or {}
    local width = opts.width or 4
    local hitW = math.max(width + 4, 8)
    local minThumb = opts.minThumb or 24
    local track = CreateFrame("Button", nil, parent)
    track:SetWidth(hitW)
    track:EnableMouse(true)
    track:Hide()

    local rail = Fill(track, "BACKGROUND", COLOR.line, 0.55)
    rail:SetWidth(width)
    rail:SetPoint("TOPRIGHT", track, "TOPRIGHT", 0, 0)
    rail:SetPoint("BOTTOMRIGHT", track, "BOTTOMRIGHT", 0, 0)

    local thumb = CreateFrame("Button", nil, track)
    thumb:SetWidth(hitW)
    thumb:SetHeight(minThumb)
    thumb:EnableMouse(true)
    thumb:RegisterForDrag("LeftButton")
    local pill = Fill(thumb, "OVERLAY", COLOR.dim, 0.78)
    pill:SetWidth(width)
    pill:SetPoint("TOPRIGHT", thumb, "TOPRIGHT", 0, 0)
    pill:SetPoint("BOTTOMRIGHT", thumb, "BOTTOMRIGHT", 0, 0)

    local curScroll, curMax, curView, thumbH = 0, 0, 0, minThumb
    local dragging, dragStartY, dragStartScroll = false, 0, 0

    -- Only a clipped list needs a soft edge. Leave the thumb, dropdowns
    -- and every mouse target clear, and remove it at the end of the list.
    local function Edges(on)
        if not opts.edgeInset then return end
        if on and not rawget(track, "upper") then
            local shade = CreateFrame("Frame", nil, parent)
            shade:SetFrameLevel(parent:GetFrameLevel() + 14)
            shade:SetAllPoints(parent)
            local bg = COLOR.bg
            local solid = CreateColor(bg[1], bg[2], bg[3], 1)
            local clear = CreateColor(bg[1], bg[2], bg[3], 0)
            local function Edge(at, from, to)
                local tex = Fill(shade, "OVERLAY", COLOR.white)
                tex:SetPoint(at .. "LEFT", shade, at .. "LEFT", 0, 0)
                tex:SetPoint(at .. "RIGHT", shade, at .. "RIGHT", -opts.edgeInset, 0)
                tex:SetHeight(14)
                tex:SetGradient("VERTICAL", from, to)
                return tex
            end
            track.upper = Edge("TOP", clear, solid)
            track.lower = Edge("BOTTOM", solid, clear)
        end
        if rawget(track, "upper") then
            track.upper:SetShown(on and curScroll > 0)
            track.lower:SetShown(on and curScroll < curMax)
        end
    end

    local function StopThumbDrag()
        if not dragging then return end
        dragging = false
        thumb:SetScript("OnUpdate", nil)
        Paint(pill, COLOR.dim, 0.78)
    end

    thumb:SetScript("OnEnter", function()
        Paint(pill, COLOR.menuOn, 0.92)
    end)
    thumb:SetScript("OnLeave", function()
        if not dragging then Paint(pill, COLOR.dim, 0.78) end
    end)
    thumb:SetScript("OnDragStart", function()
        if curMax <= 0 then return end
        local getCursor = _G.GetCursorPosition
        if type(getCursor) ~= "function" then return end
        local okC, _, cy = pcall(getCursor)
        if not (okC and PlainNum(cy)) then return end
        dragging = true
        dragStartY = cy
        dragStartScroll = curScroll
        Paint(pill, COLOR.menuMark, 0.95)
        thumb:SetScript("OnUpdate", function()
            local okN, _, nowY = pcall(getCursor)
            if not (okN and PlainNum(nowY)) then StopThumbDrag(); return end
            local okE, eff = false, 1
            if track.GetEffectiveScale then okE, eff = pcall(track.GetEffectiveScale, track) end
            if not (okE and PlainNum(eff) and eff > 0) then eff = 1 end
            local travel = math.max(1, curView - thumbH)
            local delta = (dragStartY - nowY) / eff
            local targetScroll = math.max(0, math.min(curMax, dragStartScroll + delta * curMax / travel))
            if opts.onScroll then opts.onScroll(math.floor(targetScroll + 0.5)) end
        end)
    end)
    thumb:SetScript("OnDragStop", StopThumbDrag)
    thumb:SetScript("OnHide", StopThumbDrag)
    track:SetScript("OnHide", StopThumbDrag)

    track:SetScript("OnClick", function(self)
        if curMax <= 0 or not opts.onScroll then return end
        local getCursor = _G.GetCursorPosition
        if type(getCursor) ~= "function" then return end
        local okC, _, cy = pcall(getCursor)
        local okT, top = false, nil
        if self.GetTop then okT, top = pcall(self.GetTop, self) end
        local okE, eff = false, 1
        if self.GetEffectiveScale then okE, eff = pcall(self.GetEffectiveScale, self) end
        if not (okC and PlainNum(cy) and okT and PlainNum(top) and okE and PlainNum(eff) and eff > 0) then return end
        local yInTrack = top - (cy / eff)
        local travel = math.max(1, curView - thumbH)
        local frac = math.max(0, math.min(1, (yInTrack - thumbH / 2) / travel))
        opts.onScroll(math.floor(frac * curMax + 0.5))
    end)

    function track:Update(scroll, maxScroll, viewH, contentH)
        curMax = math.max(0, maxScroll or 0)
        curView = math.max(0, viewH or 0)
        curScroll = math.max(0, math.min(scroll or 0, curMax))
        local scrolls = curMax > 0 and curView > 0 and (contentH or 0) > curView
        self:SetShown(scrolls)
        Edges(scrolls)
        if not scrolls then StopThumbDrag(); return end
        local px = UI.PixelSize(self)
        thumbH = math.min(curView, math.max(minThumb, math.floor(curView * curView / contentH / px + 0.5) * px))
        thumb:SetHeight(thumbH)
        local travel = math.max(0, curView - thumbH)
        local offset = math.min(travel, math.floor(travel * (curScroll / curMax) / px + 0.5) * px)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, -offset)
    end

    track.rail = rail
    track.thumb = thumb
    track.pill = pill
    return track
end

-- ---------------------------------------------------------------------------------------------
-- The Signal design: the HUD's shared building blocks. Whole units at the tiles' factor 1.0 (one unit is
-- one screen pixel at a pixel-perfect UI), no text under UI.TYPE.MICRO, one material (the black key line, obsidian ink,
-- a signal edge at the left), one colour
-- per meaning (UI.SIGNAL).
-- Nothing here is made at load time: every block is built when a module asks for it.
-- ---------------------------------------------------------------------------------------------
local WHITE = "Interface\\Buttons\\WHITE8X8"

-- A text's width as the client measures it, 0 where it cannot (no font yet, a secret).
-- A text's own width: unbounded where the client has it, as GetStringWidth stops at the width of a FontString held by two
-- points (a banner's name line, cut at its right; else a long German boss name would not widen its card).
local function StrW(fs)
    if not fs then return 0 end
    local get = fs.GetUnboundedStringWidth or fs.GetStringWidth
    if not get then return 0 end
    local ok, w = pcall(get, fs)
    if ok and PlainNum(w) and w > 0 then return w end
    if get == fs.GetStringWidth or not fs.GetStringWidth then return 0 end
    ok, w = pcall(fs.GetStringWidth, fs)
    return (ok and PlainNum(w) and w > 0) and w or 0
end
UI.TextWidth = StrW

-- Original vector controls in a single texture. The
-- screen size selects the source tile. A one-texel rim separates neighbours.
-- Only menu actions use this atlas. Spells and items keep their native art.
do
    local names = {
        "search", "unlock", "lock", "eye", "close", "check",
        "left", "right", "up", "down", "minus", "plus",
        "grid", "snap", "magnet", "frames", "link", "unlink",
        "move", "restore", "copy", "settings", "play", "guide",
        "trash", "keyboard",
        "swords", "bell", "cards", "tools",
    }
    local sizes = { 12, 13, 14, 15, 16, 17, 18, 19, 20, 22, 24, 26, 28, 32, 36 }
    local index, tiles, actions = {}, {}, {}
    for i, name in ipairs(names) do index[name] = i - 1 end
    -- The four sidebar symbols fit in previously unused cells at 11 sizes.
    -- Unchanged controls retain their original coordinates and all 15 sizes.
    local y, standard, navSizes = 0, index.swords, {}
    for _, size in ipairs(sizes) do
        local pitch = size + 1
        local cols = math.floor(255 / pitch)
        tiles[size] = { top = y + 1, cols = cols, pitch = pitch }
        local rows = math.ceil(standard / cols)
        if rows * cols >= #names then navSizes[#navSizes + 1] = size end
        y = y + rows * pitch
    end
    -- The sidebar's symbols, the set HIVE Guild Tools uses (Lucide), in a texture of their own.
    local navNames = {
        "blades", "alert", "card", "ban", "timer", "hourglass", "light", "skull",
        "food", "gem", "potion", "coins", "layout", "sound", "fine", "book", "bag",
    }
    local navVariants = { 14, 15, 16, 17, 18, 20, 22, 24, 27, 30, 32 }
    local navIndex, navTiles = {}, {}
    for i, name in ipairs(navNames) do navIndex[name] = i - 1 end
    y = 0
    for _, size in ipairs(navVariants) do
        local pitch = size + 1
        local cols = math.floor(255 / pitch)
        navTiles[size] = { top = y + 1, cols = cols, pitch = pitch }
        y = y + math.ceil(#navNames / cols) * pitch
    end
    local function round(n) return math.floor(n + 0.5) end

    function UI.ControlTint(owner, color, alpha)
        local tex = rawget(owner, "hcGlyph")
        if tex and color then tex:SetVertexColor(color[1], color[2], color[3], alpha or 1) end
    end

    -- Place on whole physical pixels relative to the control's top left. With
    -- no inset, centre the symbol in both directions (close and arrow buttons).
    function UI.Control(owner, name, size, inset, color, px)
        local nav = navIndex[name] ~= nil
        local id = nav and navIndex[name] or index[name]
        if not id then return end
        local tex = rawget(owner, "hcGlyph")
        if not tex then
            tex = UI.Unsnap(owner:CreateTexture(nil, "ARTWORK", nil, 2))
            owner.hcGlyph = tex
        end
        if not rawget(tex, "hcLoaded") then
            if not BrandTexture(tex, nav and "nav" or "controls") then tex:Hide(); return end
            tex.hcLoaded = true
        end
        px = px or UI.PixelSize(owner)
        local side = math.max(1, round(size / px))
        if rawget(tex, "hcName") ~= name or rawget(tex, "hcSide") ~= side then
            local variants = nav and navVariants or id >= standard and navSizes or sizes
            local native = variants[1]
            for _, candidate in ipairs(variants) do
                if math.abs(side - candidate) <= math.abs(side - native) then native = candidate end
            end
            local tile, height = (nav and navTiles or tiles)[native], 1024
            local left = 1 + id % tile.cols * tile.pitch
            local top = tile.top + math.floor(id / tile.cols) * tile.pitch
            tex:SetTexCoord(left / 256, (left + native) / 256, top / height, (top + native) / height)
            tex.hcName, tex.hcNative, tex.hcSide = name, native, side
        end
        local x = round(inset and inset / px or (owner:GetWidth() / px - side) / 2)
        local dy = round((owner:GetHeight() / px - side) / 2)
        tex:ClearAllPoints()
        tex:SetPoint("TOPLEFT", owner, "TOPLEFT", x * px, -dy * px)
        tex:SetSize(side * px, side * px)
        UI.ControlTint(owner, color or COLOR.dim)
        tex:Show()
        return tex
    end

    local function Fit(b, a)
        local px, label = UI.PixelSize(b), b.label
        local size = a.size or (ns.db and ns.db.largeText and 18 or 16)
        local side, gap = round(size / px) * px, round(6 / px) * px
        local word = a.only and 0 or StrW(label)
        local left = a.fixed or (b:GetWidth() - side - gap - word) / 2
        local color = rawget(b, "primaryColor") or rawget(b, "restColor") or COLOR.text
        local icon
        if a.only or (word > 0 and left >= 4) then
            icon = UI.Control(b, a.name, size, not a.only and left or nil, color, px)
        end
        if a.only then
            -- Keep the original symbol usable if the client has not indexed the new file yet.
            label:SetAlpha(icon and 0 or 1)
            return
        end
        label:ClearAllPoints()
        if icon or a.fixed then
            local x = icon and round((left + side + gap) / px) * px or a.fixed
            label:SetPoint("LEFT", b, "LEFT", x, 0)
            label:SetPoint("RIGHT", b, "RIGHT", a.fixed and -28 or -2, 0)
            label:SetJustifyH("LEFT")
        else
            if rawget(b, "hcGlyph") then b.hcGlyph:Hide() end
            label:SetAllPoints(b)
            label:SetJustifyH("CENTER")
        end
        label:SetWordWrap(false)
    end

    -- A number is the left inset for a picker. Other labelled actions centre
    -- the icon and the measured word as one unit. Narrow buttons keep the word.
    function UI.Action(b, name, mode, size)
        local a = actions[b] or {}
        a.name, a.only, a.fixed, a.size = name, mode == "only", type(mode) == "number" and mode or nil, size
        actions[b] = a
        Fit(b, a)
        return b
    end
    function UI.RefreshActions()
        for b, a in pairs(actions) do Fit(b, a) end
    end
end

-- The client's one-unit drop shadow, or none.
local function Shadow(fs, on)
    if not (fs and fs.SetShadowOffset) then return end
    if on == false then
        fs:SetShadowOffset(0, 0)
        return
    end
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetShadowOffset(1, -1)
end
UI.Shadow = Shadow

local function Font(fs, size, flags)
    if ns.SetFont then ns.SetFont(fs, size, flags or "") end
end

-- Tapered 1px horizontal divider using Media/Shapes/divider.tga, tinted via SetVertexColor.
function UI.Divider(parent, color, alpha, sublevel)
    local c = color or COLOR.line
    local a = alpha ~= nil and alpha or (c[4] or 1)
    local t = UI.Shape(parent, "ARTWORK", SHAPE.divider, sublevel)
    t:SetVertexColor(c[1], c[2], c[3], a)
    t:SetHeight(1)
    return t
end

-- Where the examples stand: enemies (foe: the name on the nameplate, or its text's key) and places of the game, four times as wide
-- as high.
-- x: the middle of what a narrower box shows of it; y: how much of what a flatter one leaves out goes from the top;
-- dim: its light behind bars, texts and lists.
local SCENE_DIR = "Interface\\AddOns\\HIVECombat\\Media\\Scenes\\"
UI.SCENES = {
    gahzrilla  = { file = SCENE_DIR .. "gahzrilla.blp",  x = 0.53, y = 0.3, dim = 0.4,  foe = "Gahz'rilla" },
    gharalis   = { file = SCENE_DIR .. "gharalis.blp",   x = 0.48, y = 0.9, dim = 0.6,  foe = "Gharalis" },
    devilsaur  = { file = SCENE_DIR .. "devilsaur.blp",  x = 0.62, y = 0.4, dim = 0.35, foe = "FOE_DEVILSAUR" },
    balnazzar  = { file = SCENE_DIR .. "balnazzar.blp",  x = 0.50, y = 0.2, dim = 0.6,  foe = "Balnazzar" },
    valdrus    = { file = SCENE_DIR .. "valdrus.blp",    x = 0.42, y = 0.9, dim = 0.4,  foe = "Valdrus" },
    ashenvale  = { file = SCENE_DIR .. "ashenvale.blp",  x = 0.50, y = 1,   dim = 0.65 },
    hyjal      = { file = SCENE_DIR .. "hyjal.blp",      x = 0.40, y = 0.6, dim = 0.24 },
    library    = { file = SCENE_DIR .. "library.blp",    x = 0.60, y = 1,   dim = 0.9 },
    maraudon   = { file = SCENE_DIR .. "maraudon.blp",   x = 0.50, y = 0.4, dim = 0.32 },
    orgbank    = { file = SCENE_DIR .. "orgbank.blp",    x = 0.50, y = 0,   dim = 0.6 },
    stratholme = { file = SCENE_DIR .. "stratholme.blp", x = 0.60, y = 0.3, dim = 0.85 },
    study      = { file = SCENE_DIR .. "study.blp",      x = 0.60, y = 0.6, dim = 0.85 },
    ungoro     = { file = SCENE_DIR .. "ungoro.blp",     x = 0.45, y = 0.9, dim = 0.4 },
}
-- Which one belongs to a page of the menu: another enemy for each spec of a class, a place of its own for what is no fight.
UI.SCENE_OF = {
    seals = "gharalis", prot = "balnazzar", healPaladin = "gahzrilla",
    arms = "devilsaur", fury = "gahzrilla", warriorTanking = "gharalis",
    druidTanking = "devilsaur", feral = "valdrus", balance = "gharalis", healDruid = "balnazzar",
    rogueAssa = "balnazzar", rogueCombat = "gahzrilla", rogueSub = "valdrus",
    hunter = "gharalis", hunterBM = "devilsaur", hunterMM = "gahzrilla",
    mageArcane = "valdrus", mageFire = "gharalis", mageFrost = "balnazzar",
    wlAff = "gahzrilla", wlDemo = "balnazzar", wlDestro = "devilsaur",
    priestShadow = "gharalis", healPriest = "valdrus",
    reminders = "gahzrilla", elemental = "devilsaur", healShaman = "gharalis",
    abilityCard = "hyjal", classExtras = "ashenvale",
    messages = "gahzrilla", itemProcs = "devilsaur", combatGuard = "stratholme", combatTimer = "ashenvale",
    pull = "valdrus", pullOpener = "valdrus", raidDebuffs = "gharalis",
    consumables = "library", trinkets = "study", raidAssist = "ungoro", realLoot = "maraudon", lootFeed = "orgbank",
    look = "balnazzar", placement = "gharalis", scale = "devilsaur",
}
-- Its picture on a texture of the given size: cut, never stretched.
function UI.FitScene(tex, key, width, height)
    local scene = UI.SCENES[key]
    if rawget(tex, "hpScene") ~= key then tex.hpScene = key; UI.SetShape(tex, scene.file) end
    local wide, high = math.min(1, width / (4 * height)), math.min(1, 4 * height / width)
    local left, top = math.min(1 - wide, math.max(0, scene.x - wide / 2)), (1 - high) * scene.y
    tex:SetTexCoord(left, left + wide, top, top + high)
end
function UI.PreviewStage(parent)
    local stage = CreateFrame("Frame", nil, parent)
    stage:SetClipsChildren(true)
    Fill(stage, "BACKGROUND", COLOR.inset, 1, 1):SetAllPoints()
    local scene, place, fitted = UI.Unsnap(stage:CreateTexture(nil, "BACKGROUND", nil, 2)), "gahzrilla", false
    scene:SetAllPoints()
    stage.previewScene = scene
    -- Over what stands in it, so that nothing it clips ends in an open edge.
    local rim = CreateFrame("Frame", nil, stage)
    rim:SetAllPoints()
    rim:SetFrameLevel(stage:GetFrameLevel() + 60)
    UI.Border(rim, COLOR.line)
    function stage:FitScene(width, height)
        self:SetSize(width, height)
        UI.FitScene(scene, place, width, height)
        fitted = true
    end
    -- page: the page of the menu it stands on (UI.SCENE_OF). Returns the scene.
    function stage:Place(page)
        local to = UI.SCENE_OF[page] or "gahzrilla"
        if to ~= place then
            place = to
            self:Light(self.lit)
            if fitted then self:FitScene(self:GetWidth(), self:GetHeight()) end
        end
        return UI.SCENES[place]
    end
    -- In full light it is the scene the frames stand in; behind bars, texts and lists it steps back.
    function stage:Light(on)
        local k = on and 1 or UI.SCENES[place].dim
        scene:SetVertexColor(k, k, k)
        self.lit = on == true
    end
    function stage:ShowScene(on) self:SetShown(on) end
    stage:Light(false)
    return stage
end

-- Subtle inner icon depth shadow + top catchlight using Media/Shapes/vignette.tga (sits over icon ARTWORK, under OVERLAY text/chips).
function UI.IconVignette(parent, anchor, sublevel)
    local v = UI.Shape(parent, "ARTWORK", SHAPE.vignette, sublevel or 1)
    v:SetAllPoints(anchor or parent)
    return v
end

-- The material: the key line all round, the obsidian ink inside it (alpha by kind: UI.INK_ALPHA), optionally the
-- rule's hairline along the top, subtle top sheen, the signal edge at the left (3 units; the chips' 2) and soft edge glow.
-- The edge stands on warnings only (UI.IsWarning): a card of the HUD that is none asks for no edge.
-- On BACKGROUND from `sub` (at most 3) up, the edge on ARTWORK. opts: { alpha, rule = true, sheen, edge = tone, edgeW, edgeGlow, edgeGlowW, edgeGlowAlpha, sub }.
UI.INK_ALPHA = { hud = 0.92, card = 0.88, band = 0.88, notice = 0.87, banner = 0.94, chip = 0.84, plaque = 0.96 }
UI.EDGE = 3
function UI.Slab(frame, opts)
    opts = opts or {}
    local sub = opts.sub or 0
    local key = Fill(frame, "BACKGROUND", COLOR.key, 1, sub)
    key:SetAllPoints(frame)
    local ink = Fill(frame, "BACKGROUND", COLOR.ink, opts.alpha or UI.INK_ALPHA.hud, sub + 1)
    ink:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    ink:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    local slab = { key = key, ink = ink }
    if opts.rule then
        local rule = Fill(frame, "BACKGROUND", COLOR.rule, 1, sub + 2)
        rule:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        rule:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
        rule:SetHeight(1)
        slab.rule = rule
    end
    if opts.sheen then
        local sheen = UI.Shape(frame, "BACKGROUND", SHAPE.sheen, sub + 3)
        sheen:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        sheen:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
        local sa = type(opts.sheen) == "number" and opts.sheen or (opts.sheenAlpha or 1)
        sheen:SetVertexColor(1, 1, 1, sa)
        slab.sheen = sheen
    end
    local edgeTone
    if opts.edge then
        edgeTone = UI.Tone(opts.edge, "miss")
        local edge = Fill(frame, "ARTWORK", edgeTone.line, 1)
        edge:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        edge:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
        edge:SetWidth(opts.edgeW or UI.EDGE)
        slab.edge = edge
    end
    local glowAlpha = opts.edgeGlowAlpha or 1
    if opts.edgeGlow then
        local glow = UI.Shape(frame, "BACKGROUND", SHAPE.glowEdge, sub + 4)
        local gw = opts.edgeGlowW or (type(opts.edgeGlow) == "number" and opts.edgeGlow) or 48
        if slab.edge then
            glow:SetPoint("TOPLEFT", slab.edge, "TOPRIGHT", 0, 0)
            glow:SetPoint("BOTTOMLEFT", slab.edge, "BOTTOMRIGHT", 0, 0)
        else
            glow:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
            glow:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
        end
        glow:SetWidth(gw)
        if edgeTone then
            glow:SetVertexColor(edgeTone.line[1], edgeTone.line[2], edgeTone.line[3], glowAlpha)
        else
            glow:Hide()
        end
        slab.edgeGlow = glow
        slab._edgeGlowAlpha = glowAlpha
    end
    function slab:SetEdge(tone, fallback)
        if tone == false or (tone == nil and fallback == nil) then
            if self._edgeShown ~= false then
                if self.edge then self.edge:Hide() end
                if self.edgeGlow then self.edgeGlow:Hide() end
                self._edgeShown, self._edgeCol = false, nil
            end
            return nil
        end
        local t, keyName = UI.Tone(tone, fallback or "miss")
        if not t then
            if self._edgeShown ~= false then
                if self.edge then self.edge:Hide() end
                if self.edgeGlow then self.edgeGlow:Hide() end
                self._edgeShown, self._edgeCol = false, nil
            end
            return nil
        end
        if self._edgeShown == true and self._edgeCol == t.line then return t, keyName end
        if self.edge then
            Paint(self.edge, t.line)
            self.edge:Show()
        end
        if self.edgeGlow then
            self.edgeGlow:SetVertexColor(t.line[1], t.line[2], t.line[3], self._edgeGlowAlpha or 1)
            self.edgeGlow:Show()
        end
        self._edgeShown, self._edgeCol = true, t.line
        return t, keyName
    end
    slab.SetTone = slab.SetEdge
    return slab
end

-- Four lines of `px` (1) at `inset` inside a frame, in one colour; sides: which to draw ("tlrb", all by default).
-- Returns { top, left, right, bottom } (nil for a side not drawn).
function UI.Lines(frame, color, inset, layer, sub, sides, px)
    local i, w = inset or 0, px or 1
    sides = sides or "tlrb"
    local out = {}
    local function Line(name)
        local t = Fill(frame, layer or "OVERLAY", color, 1, sub)
        out[name] = t
        return t
    end
    if sides:find("t", 1, true) then
        local t = Line("top")
        t:SetPoint("TOPLEFT", frame, "TOPLEFT", i, -i); t:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -i, -i); t:SetHeight(w)
    end
    if sides:find("b", 1, true) then
        local t = Line("bottom")
        t:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", i, i); t:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -i, i); t:SetHeight(w)
    end
    if sides:find("l", 1, true) then
        local t = Line("left")
        t:SetPoint("TOPLEFT", frame, "TOPLEFT", i, -i); t:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", i, i); t:SetWidth(w)
    end
    if sides:find("r", 1, true) then
        local t = Line("right")
        t:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -i, -i); t:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -i, i); t:SetWidth(w)
    end
    return out
end

local LINE_KEYS = { "top", "left", "right", "bottom" }
function UI.PaintLines(lines, color, alpha)
    if not lines then return end
    for i = 1, 4 do
        local k = LINE_KEYS[i]
        if lines[k] then Paint(lines[k], color, alpha) end
    end
end

-- ---------------------------------------------------------------------------------------------
-- A time (until ready or until the end) as one figure: whole seconds from 10 on, one decimal under 10 ("9.4",
-- never "10.0"); cut, not rounded up, so a figure never stands longer than its time. The game's own countdowns
-- (SetDurationText) take the same rule through UI.TimeFormatter.
-- ---------------------------------------------------------------------------------------------
do
    local tenthByDot = {}
    local wholeCache = {}
    function UI.TimeText(seconds)
        if not PlainNum(seconds) then return "" end
        if seconds >= 10 then
            local n = math.floor(seconds)
            if n <= 900 then
                local s = wholeCache[n]
                if s then return s end
                s = ("%d"):format(n)
                wholeCache[n] = s
                return s
            end
            return ("%d"):format(n)
        end
        local s = seconds > 0 and seconds or 0
        local n = math.floor(s * 10 + 1e-6)
        -- Subtracting two timestamps can leave a fresh ten-second aura a
        -- fraction below ten. Carry the corrected tenth into the whole label.
        if n == 100 then return "10" end
        local dot = (ns.L and ns.L.NUMBER_DOT) or "."
        local tbl = tenthByDot[dot]
        if not tbl then
            tbl = {}
            for i = 0, 99 do
                local txt = ("%.1f"):format(i / 10)
                if dot ~= "." then txt = txt:gsub("%.", dot, 1) end
                tbl[i] = txt
            end
            tenthByDot[dot] = tbl
        end
        return tbl[n] or ""
    end
end

-- The game's numeric formatter with the same breakpoints (C_StringUtil); a client that refuses the decimal step gets
-- whole seconds; nil where there is none. Made once, at a module's build out of combat.
local timeFormatter
function UI.TimeFormatter()
    if timeFormatter ~= nil then return timeFormatter or nil end
    timeFormatter = false
    local su = _G.C_StringUtil
    if not (su and type(su.CreateNumericRuleFormatter) == "function") then return nil end
    local ok, made = pcall(su.CreateNumericRuleFormatter)
    if not (ok and made and made.SetBreakpoints) then return nil end
    if pcall(made.SetBreakpoints, made, { { threshold = 0, step = 0.1, format = "%.1f" }, { threshold = 10, step = 1, format = "%d" } })
        or pcall(made.SetBreakpoints, made, { { threshold = 0, step = 1, format = "%d" } }) then
        timeFormatter = made
    end
    return timeFormatter or nil
end

-- ---------------------------------------------------------------------------------------------
-- A cooldown frame of the addon's own. noCooldownCount tells OmniCC, EllesmereUI and ElvUI to leave it alone
-- (else they lay a second figure over it); the sweep at most 0.45 dark; the game's own countdown, where shown,
-- in the house font, set once as it is built (out of combat). opts: { size = 16, hideNumbers, swipe = 0.45, name }.
-- ---------------------------------------------------------------------------------------------
UI.SWIPE = 0.45
function UI.CountdownFont(cooldown, size)
    if not cooldown then return false end
    cooldown.hpCountdownSize = size
    local fs
    if cooldown.GetCountdownFontString then
        local ok, got = pcall(cooldown.GetCountdownFontString, cooldown)
        if ok then fs = got end
    end
    if not fs and cooldown.GetRegions then
        local ok, a, b, c, d = pcall(cooldown.GetRegions, cooldown)
        if ok then
            for _, r in ipairs({ a, b, c, d }) do
                if type(r) == "table" and r.GetObjectType then
                    local okT, kind = pcall(r.GetObjectType, r)
                    if okT and kind == "FontString" then fs = r; break end
                end
            end
        end
    end
    if not (fs and fs.SetFont) then return false end
    Font(fs, size or UI.TYPE.TIME, "OUTLINE")
    cooldown.hpCountdown = fs
    return true
end

function UI.Cooldown(parent, opts)
    opts = opts or {}
    local ok, cooldown = pcall(CreateFrame, "Cooldown", opts.name, parent, "CooldownFrameTemplate")
    if not (ok and cooldown) then return nil end
    cooldown.noCooldownCount = true
    if cooldown.SetSwipeColor then pcall(cooldown.SetSwipeColor, cooldown, 0, 0, 0, opts.swipe or UI.SWIPE) end
    if cooldown.SetHideCountdownNumbers then cooldown:SetHideCountdownNumbers(opts.hideNumbers == true) end
    if opts.hideNumbers ~= true then UI.CountdownFont(cooldown, opts.size or UI.TYPE.TIME) end
    return cooldown
end

-- ---------------------------------------------------------------------------------------------
-- Motion: 1.08 to 1 in 0.12 s (notices 1.03, cards keep their own pop);
-- urgent, the edge pulses twice as it comes; going, 0.3 s. Text never breathes and never falls under alpha 0.85:
-- nothing here moves a text's alpha (the pulse is the edge's, the leave the whole part's as it goes).
-- Inside the game's aura buttons hand the groups to the button (button:AddAuraShownAnimation(frame.hpPop)).
-- ---------------------------------------------------------------------------------------------
UI.MOTION = { POP_FROM = 1.08, POP = 0.12, PULSES = 2, PULSE = 0.15, PULSE_LOW = 0.25, LEAVE = 0.3, TEXT_ALPHA = 0.85 }
function UI.AddPop(frame, from)
    if not (frame and frame.CreateAnimationGroup) then return nil end
    local M = UI.MOTION
    from = from or M.POP_FROM
    local group = frame:CreateAnimationGroup()
    local scale = group:CreateAnimation("Scale")
    if scale.SetScaleFrom then
        scale:SetScaleFrom(from, from)
        scale:SetScaleTo(1, 1)
    elseif scale.SetFromScale then
        scale:SetFromScale(from, from)
        scale:SetToScale(1, 1)
    end
    scale:SetDuration(M.POP)
    if scale.SetSmoothing then scale:SetSmoothing("OUT") end
    if scale.SetOrigin then scale:SetOrigin("CENTER", 0, 0) end
    frame.hpPop = group
    return group
end

-- count pulses of a region's alpha (an edge, a frame of lines), down to PULSE_LOW and back.
function UI.AddPulse(region, count)
    if not (region and region.CreateAnimationGroup) then return nil end
    local M = UI.MOTION
    local group = region:CreateAnimationGroup()
    for i = 1, count or M.PULSES do
        local out = group:CreateAnimation("Alpha")
        out:SetFromAlpha(1); out:SetToAlpha(M.PULSE_LOW); out:SetDuration(M.PULSE); out:SetOrder(2 * i - 1)
        local back = group:CreateAnimation("Alpha")
        back:SetFromAlpha(M.PULSE_LOW); back:SetToAlpha(1); back:SetDuration(M.PULSE); back:SetOrder(2 * i)
    end
    region.hpPulse = group
    return group
end

function UI.AddLeave(frame)
    if not (frame and frame.CreateAnimationGroup) then return nil end
    local group = frame:CreateAnimationGroup()
    local fade = group:CreateAnimation("Alpha")
    fade:SetFromAlpha(1); fade:SetToAlpha(0); fade:SetDuration(UI.MOTION.LEAVE)
    group:SetScript("OnFinished", function() frame:Hide() end)
    frame.hpLeave = group
    return group
end

-- Notice rows are reused. An old flash must never carry over into a
-- different word when the stack contracts or a newer warning replaces it.
function UI.StopArrival(frame, pulse)
    local pop = rawget(frame, "hpPop")
    local region = pulse or rawget(frame, "hpEdgePulse")
    local group = region and rawget(region, "hpPulse")
    if pop then pop:Stop() end
    if group then group:Stop() end
    return pop, group
end

-- Only time-sensitive warnings override the routine motion preference.
function UI.Arrive(frame, pulse, urgent)
    if not frame then return end
    local leave = rawget(frame, "hpLeave")
    if leave then leave:Stop() end
    local pop, group = UI.StopArrival(frame, pulse)
    if not urgent and ns.db and ns.db.softMotion == false then return end
    if pop then pop:Play() end
    if group then group:Play() end
end

-- Going: faded out in 0.3 s and hidden (at once where it has no leave, or is hidden already).
function UI.Leave(frame)
    if not (frame and frame:IsShown()) then return end
    local leave = rawget(frame, "hpLeave")
    if leave then leave:Play() else frame:Hide() end
end

-- ---------------------------------------------------------------------------------------------
-- A short line beside the icon, full contrast under the last
-- letter, then a soft end within the existing padding. A native cover
-- must hide the row underneath all the way to its last pixel. Plaques
-- converted to chips reuse their own ink and left rim. The line shows on
-- a warning alone (UI.IsWarning). Without it a chip's icon and word move
-- in to the *_BARE places; a notice's only where it stands alone
-- (opts.alone): in a column every row keeps one line of icons and words.
function UI.SignalStrip(frame, layout, alpha, opaque, ink, edge)
    if ink then
        ink:ClearAllPoints()
        Paint(ink, COLOR.ink, alpha)
    else
        ink = Fill(frame, "BACKGROUND", COLOR.ink, opaque and 1 or alpha)
    end
    local tail
    if not opaque and SHAPE.cardFade then
        tail = UI.Unsnap(frame:CreateTexture(nil, "BACKGROUND"))
        if tail:SetTexture(SHAPE.cardFade) ~= false then
            tail:SetVertexColor(COLOR.ink[1], COLOR.ink[2], COLOR.ink[3], alpha)
            tail:SetWidth(layout.PAD_R)
            tail:SetPoint("TOPRIGHT", frame, "TOPRIGHT")
            tail:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT")
        else
            tail:Hide()
            tail = nil
        end
    end
    ink:SetPoint("TOPLEFT", frame, "TOPLEFT")
    ink:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", tail and -layout.PAD_R or 0, 0)
    edge = edge or Fill(frame, "ARTWORK", SIGNAL.miss.line)
    edge:ClearAllPoints()
    edge:SetSize(layout.EDGE, layout.EDGE_H)
    edge:SetPoint("LEFT", frame, "LEFT", layout.EDGE_X, 0)
    return ink, edge, tail
end

-- Routine missing buffs share neutral lettering. The edge still
-- carries the signal, and only a warning has one. Danger, resource and timing cues keep their colour.
-- The same row can switch between two warnings of equal tone.
-- ---------------------------------------------------------------------------------------------
UI.NOTICE = { H = 24, EDGE = 2, EDGE_H = 12, EDGE_X = 0, BOX = 20, BOX_X = 5, BOX_X_BARE = 3, PAD_ICON = 32, PAD_ICON_BARE = 29,
    PAD = 11, PAD_BARE = 8, PAD_R = 12, WORD = 15, SUB = 12, SUB_GAP = 7, MIN_W = 96, CROP = 0.08 }
UI.NOTICE_SEAL = { H = 28, EDGE_H = 22, BOX = 22, PAD_ICON = 34, WORD = 17, GAP = 5, PAD_R = 49, MIN_W = 163, TAIL = 42 }
UI.NOTICE_SIDE = { H = 24, BOX = 18, PAD_ICON = 28, WORD = 14, GAP = 4, PAD_R = 14, MIN_W = 96, TAIL = 12 }

-- The seal has its own dark red lead-in. Leave full contrast under both words, then let the tail disappear.
local function SealLead(n)
    local lead = Fill(n, "BACKGROUND", COLOR.sealInk, 0.85)
    lead:SetPoint("TOPLEFT", n, "TOPLEFT")
    lead:SetPoint("BOTTOMLEFT", n, "BOTTOMLEFT")
    lead:SetWidth(48)
    if type(_G.CreateColor) == "function" and lead.SetGradient then
        local c, d = COLOR.sealInk, COLOR.ink
        Paint(lead, COLOR.white)
        if not pcall(lead.SetGradient, lead, "HORIZONTAL", _G.CreateColor(c[1], c[2], c[3], 0.75),
            _G.CreateColor(d[1], d[2], d[3], 0.95)) then Paint(lead, c, 0.85) end
    end
    return lead
end

local function ApplyNoticeTail(n, opaque)
    local layout = n.layout
    local seal = layout == UI.NOTICE_SEAL
    local tail = rawget(n, "tail")
    local fade = tail and (not rawget(n, "_joinRight")) and (layout.TAIL or UI.NOTICE.PAD_R) or 0
    local alpha = opaque and 1 or (seal and 0.95 or UI.INK_ALPHA.notice)
    if tail then
        tail:SetShown(fade > 0)
        if fade > 0 then tail:SetWidth(fade) end
        tail:SetVertexColor(COLOR.ink[1], COLOR.ink[2], COLOR.ink[3], alpha)
    end
    Paint(n.ink, COLOR.ink, alpha)
    n.ink:ClearAllPoints()
    n.ink:SetPoint("TOPLEFT", n, "TOPLEFT", seal and 48 or 0, 0)
    n.ink:SetPoint("BOTTOMRIGHT", n, "BOTTOMRIGHT", -fade, 0)
end

-- Keep the plate itself reusable when the missing seal expires and a normal reminder takes its place.
local function NoticeLayout(n, layout, opaque)
    local base = UI.NOTICE
    local seal = layout == UI.NOTICE_SEAL
    n.layout = layout
    n:SetHeight(layout.H)
    n.edge:SetHeight(layout.EDGE_H or base.EDGE_H)
    n.iconBox:SetSize(layout.BOX, layout.BOX)
    Font(n.text, layout.WORD, "")
    if layout ~= base then
        if not rawget(n, "prefix") then
            local no = n:CreateFontString(nil, "OVERLAY")
            Shadow(no, true)
            n.prefix = no
        end
        Font(n.prefix, layout.WORD, "")
        Tint(n.prefix, seal and SIGNAL.miss.text or SIGNAL.wait.text)
        n.prefix:SetText("NO")
        n.prefix:Show()
    elseif rawget(n, "prefix") then
        n.prefix:Hide()
    end
    if seal and not rawget(n, "lead") then n.lead = SealLead(n) end
    if rawget(n, "lead") then n.lead:SetShown(seal) end
    if layout ~= UI.NOTICE_SIDE then n._joinRight = false end
    ApplyNoticeTail(n, opaque)
    n._toneTbl, n.hpPad = nil, nil
end

function UI.Notice(parent, opts)
    opts = opts or {}
    local N = UI.NOTICE
    local n = CreateFrame(opts.button and "Button" or "Frame", opts.name, parent)
    n.layout = N
    n:SetHeight(N.H)
    n.ink, n.edge, n.tail = UI.SignalStrip(n, N, UI.INK_ALPHA.notice, opts.opaque)
    local box = CreateFrame("Frame", nil, n)
    box:SetSize(N.BOX, N.BOX)
    box:SetPoint("LEFT", n, "LEFT", N.BOX_X, 0)
    Fill(box, "BACKGROUND", COLOR.key):SetAllPoints(box)
    local icon = box:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", box, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(N.CROP, 1 - N.CROP, N.CROP, 1 - N.CROP)
    UI.Unsnap(icon)
    box:Hide()
    n.iconBox, n.icon = box, icon
    local word = n:CreateFontString(nil, "OVERLAY")
    Font(word, N.WORD, "")
    Shadow(word, true)
    if word.SetWordWrap then word:SetWordWrap(false) end
    word:SetPoint("LEFT", n, "LEFT", N.PAD, UI.FigureDrop(N.WORD))
    local sub = n:CreateFontString(nil, "OVERLAY")
    Font(sub, N.SUB, "")
    Shadow(sub, true)
    Tint(sub, COLOR.dim)
    sub:SetPoint("LEFT", word, "RIGHT", N.SUB_GAP, 0)
    n.text, n.sub = word, sub
    n.hpPad = N.PAD
    n.hpBare = false
    n._iconTex = false
    if opts.pop ~= false then UI.AddPop(n, 1.03) end
    function n:NaturalWidth()
        local layout = self.layout
        local w = (self.hpPad or N.PAD) + StrW(self.text) + layout.PAD_R
        if layout.GAP then w = w + StrW(self.prefix) + layout.GAP end
        if rawget(self, "hpHasSub") then w = w + N.SUB_GAP + StrW(self.sub) end
        return math.max(layout.MIN_W, 2 * math.ceil(w / 2))
    end
    function n:SetJoinRight(joined)
        local j = joined == true
        if rawget(self, "_joinRight") == j then return end
        self._joinRight = j
        ApplyNoticeTail(self, opts.opaque)
    end
    function n:SetSignal(tone, urgent)
        local t, key = UI.Tone(tone, "miss")
        local strong = urgent == true or opts.urgent == true
        self.hpTone = key or "miss"
        self.hpNotice = true
        if self._toneTbl ~= t or self.hpUrgent ~= strong then
            self._toneTbl, self.hpUrgent = t, strong
            Paint(self.edge, t.line, t == SIGNAL.miss and not strong and 0.68 or 1)
            local warning = UI.IsWarning(t)
            self.edge:SetShown(warning and self.layout ~= UI.NOTICE_SIDE)
            local bare = opts.alone == true and not warning
            if self.hpBare ~= bare then
                self.hpBare = bare
                self.iconBox:ClearAllPoints()
                self.iconBox:SetPoint("LEFT", self, "LEFT", bare and N.BOX_X_BARE or N.BOX_X, 0)
            end
            Tint(self.text, t == SIGNAL.miss and (not strong or self.layout == UI.NOTICE_SEAL) and COLOR.text or t.text)
        end
    end
    function n:SetNotice(text, subText, tone, texture, urgent)
        local layout = text == "NO SEAL" and UI.NOTICE_SEAL
            or (text == "NO BLESSING" or text == "NO AURA") and UI.NOTICE_SIDE or N
        if layout ~= self.layout then NoticeLayout(self, layout, opts.opaque) end
        self:SetSignal(tone, urgent or layout == UI.NOTICE_SEAL)
        local pad
        if self.hpBare then pad = texture and N.PAD_ICON_BARE or N.PAD_BARE else pad = texture and layout.PAD_ICON or N.PAD end
        local tex = texture or false
        if self._iconTex ~= tex then
            self._iconTex = tex
            if texture then
                self.icon:SetTexture(texture)
                self.iconBox:Show()
            else
                self.icon:SetTexture(nil)
                self.iconBox:Hide()
            end
        end
        if self.hpPad ~= pad then
            self.hpPad = pad
            self.text:ClearAllPoints()
            if layout.GAP then
                self.prefix:ClearAllPoints()
                self.prefix:SetPoint("LEFT", self, "LEFT", pad, UI.FigureDrop(layout.WORD))
                self.text:SetPoint("LEFT", self.prefix, "RIGHT", layout.GAP, 0)
            else
                self.text:SetPoint("LEFT", self, "LEFT", pad, UI.FigureDrop(layout.WORD))
            end
        end
        local txt = text or ""
        if self._text ~= txt then
            self._text = txt
            self.text:SetText(layout.GAP and txt:sub(4) or txt)
        end
        local hasSub = type(subText) == "string" and subText ~= ""
        self.hpHasSub = hasSub
        local subStr = hasSub and subText or ""
        if self._sub ~= subStr then
            self._sub = subStr
            self.sub:SetText(subStr)
        end
        return self:NaturalWidth()
    end
    return n
end

-- ---------------------------------------------------------------------------------------------
-- The banner: the Pre-Cast Timer, the Loot Real card, the ticket, OUT OF RANGE, the combat log's hint. 46 high;
-- key, ink 0.94, the rule's hairline, edge 3 in its tone on a warning (without one icon, text and foot move 4 in); the icon 32 in a 34 box of key at 10/6; the head 13 in the
-- tone's text (OUTLINE) at 53/6, a meta 12 dim at the right (7 down), the status 18 (OUTLINE) at 53/21, a second meta 12
-- dim at the right (26 down), a foot of 2 at the bottom (track, filled in the tone's line). Compact (opts.compact): 32
-- high, the icon 22 in a 24 box at 8/4, the head 12 at 39/3, a line 14 at 39/16, no rule, no foot.
-- opts: { compact, w, tone = "guard", button, name, pop = false }. b:SetTone(t), b:SetStatusTone(t), b:SetFoot(frac or
-- nil), b:SetBannerIcon(texture), b:NaturalWidth(minW).
-- ---------------------------------------------------------------------------------------------
UI.BANNER = { H = 46, EDGE = 3, ICON = 34, ICON_X = 10, ICON_Y = 6, TEXT_X = 53, HEAD = 13, HEAD_Y = 6, META = 12,
    META_Y = 7, STATUS = 18, STATUS_Y = 21, SUB = 12, SUB_Y = 26, PAD_R = 10, GAP = 12, FOOT = 2, FOOT_X = 4, W = 288, CROP = 0.08, BARE = 4 }
UI.BANNER_COMPACT = { H = 32, ICON = 24, ICON_X = 8, ICON_Y = 4, TEXT_X = 39, HEAD = 12, HEAD_Y = 3, LINE = 14, LINE_Y = 16,
    PAD_R = 10, W = 150 }
function UI.Banner(parent, opts)
    opts = opts or {}
    local compact = opts.compact == true
    local B, F = compact and UI.BANNER_COMPACT or UI.BANNER, UI.BANNER
    local b = CreateFrame(opts.button and "Button" or "Frame", opts.name, parent)
    b:SetSize(opts.w or B.W, B.H)
    b.hpCompact = compact
    local slab = UI.Slab(b, {
        alpha = UI.INK_ALPHA.banner,
        rule = not compact,
        edge = opts.tone or "guard",
        edgeW = F.EDGE,
        sheen = true,
        edgeGlow = true,
        edgeGlowW = compact and 44 or 60,
        edgeGlowAlpha = 0.85,
    })
    b.slab, b.key, b.ink, b.rule, b.edge, b.sheen, b.edgeGlow = slab, slab.key, slab.ink, slab.rule, slab.edge, slab.sheen, slab.edgeGlow
    local box = CreateFrame("Frame", nil, b)
    box:SetSize(B.ICON, B.ICON)
    box:SetPoint("TOPLEFT", b, "TOPLEFT", B.ICON_X, -B.ICON_Y)
    Fill(box, "BACKGROUND", COLOR.key):SetAllPoints(box)
    local icon = box:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", box, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -1, 1)
    if opts.brandIcon then
        UI.SetBrandIcon(icon)
    else
        icon:SetTexCoord(F.CROP, 1 - F.CROP, F.CROP, 1 - F.CROP)
        UI.Unsnap(icon)
        b.iconVignette = UI.IconVignette(box, icon, 1)
    end
    b.iconBox, b.icon = box, icon
    b.hpIn = 0              -- how far icon, text and foot moved in: BARE without the edge
    local lefts = {}
    local function Line(size, flags, x, y, right)
        local fs = b:CreateFontString(nil, "OVERLAY")
        Font(fs, size, flags)
        if flags == "" then Shadow(fs, true) end
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        if not right then lefts[#lefts + 1] = { fs, x, y } end
        if right then
            fs:SetPoint("TOPRIGHT", b, "TOPRIGHT", -x, -y)
            if fs.SetJustifyH then fs:SetJustifyH("RIGHT") end
        else
            fs:SetPoint("TOPLEFT", b, "TOPLEFT", x, -y)
            if fs.SetJustifyH then fs:SetJustifyH("LEFT") end
        end
        return fs
    end
    b.head = Line(B.HEAD, "OUTLINE", B.TEXT_X, B.HEAD_Y)
    if compact then
        b.line = Line(B.LINE, "", B.TEXT_X, B.LINE_Y)
        Tint(b.line, COLOR.text)
    else
        b.meta = Line(F.META, "", F.PAD_R, F.META_Y, true)
        Tint(b.meta, COLOR.dim)
        b.status = Line(F.STATUS, "OUTLINE", F.TEXT_X, F.STATUS_Y)
        Tint(b.status, COLOR.text)
        b.sub = Line(F.SUB, "", F.PAD_R, F.SUB_Y, true)
        Tint(b.sub, COLOR.dim)
        local track = Fill(b, "ARTWORK", COLOR.track, 1, 1)
        track:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", F.FOOT_X, 1)
        track:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
        track:SetHeight(F.FOOT)
        local fill = Fill(b, "ARTWORK", COLOR.gold, 1, 2)
        fill:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", F.FOOT_X, 1)
        fill:SetHeight(F.FOOT)
        fill:SetWidth(1)
        track:Hide(); fill:Hide()
        b.track, b.foot = track, fill
    end
    function b:SetTone(tone)
        if tone ~= nil and self.hpTone == tone then
            local sig = SIGNAL[tone]
            if sig and self._toneCol == sig.line then return sig end
        end
        local t, key = UI.Tone(tone, "guard")
        if self._toneCol == t.line and self.hpTone == key then return t end
        local warning = UI.IsWarning(t)
        self.slab:SetEdge(warning and t)
        local move = warning and 0 or F.BARE
        if self.hpIn ~= move then
            self.hpIn = move
            box:ClearAllPoints()
            box:SetPoint("TOPLEFT", self, "TOPLEFT", B.ICON_X - move, -B.ICON_Y)
            for _, l in ipairs(lefts) do
                l[1]:ClearAllPoints()
                l[1]:SetPoint("TOPLEFT", self, "TOPLEFT", l[2] - move, -l[3])
            end
            if rawget(self, "foot") then
                for _, part in ipairs({ self.track, self.foot }) do
                    part:ClearAllPoints()
                    part:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", warning and F.FOOT_X or 1, 1)
                end
                self.track:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -1, 1)
                self._footFill = nil
            end
        end
        Tint(self.head, t.text)
        if rawget(self, "foot") then Paint(self.foot, t.line) end
        self._toneCol = t.line
        self.hpTone = key
        return t
    end
    function b:SetStatusTone(tone)
        if not rawget(self, "status") then return end
        local t = tone and UI.Tone(tone)
        local col = t and t.text or COLOR.text
        if self._statusCol == col then return end
        Tint(self.status, col)
        self._statusCol = col
    end
    -- The foot as a share (0..1) of its length, in whole units; nil hides it.
    function b:SetFoot(share)
        if not rawget(self, "foot") then return end
        if not PlainNum(share) then
            if self._footShown ~= false then
                self.track:Hide(); self.foot:Hide()
                self._footShown, self._footFill = false, nil
            end
            return
        end
        local okW, w = pcall(self.GetWidth, self)
        local length = ((okW and PlainNum(w)) and w or F.W) - (self.hpIn > 0 and 1 or F.FOOT_X) - 1
        local fill = math.floor(math.max(0, math.min(1, share)) * length + 0.5)
        if self._footShown == true and self._footFill == fill then return end
        self.track:Show()
        if fill > 0 then self.foot:SetWidth(fill); self.foot:Show() else self.foot:Hide() end
        self._footShown, self._footFill = true, fill
    end
    function b:SetBannerIcon(texture)
        self.icon:SetTexture(texture)
        self.iconBox:SetShown(texture ~= nil)
    end
    -- As wide as its plain texts want (the width from the text where every part is plain), minW at least.
    function b:NaturalWidth(minW)
        local w
        if rawget(self, "hpCompact") then
            w = B.TEXT_X - self.hpIn + math.max(StrW(self.head), StrW(self.line)) + B.PAD_R
        else
            local top = StrW(self.head) + (StrW(self.meta) > 0 and (F.GAP + StrW(self.meta)) or 0)
            local low = StrW(self.status) + (StrW(self.sub) > 0 and (F.GAP + StrW(self.sub)) or 0)
            w = F.TEXT_X - self.hpIn + math.max(top, low) + F.PAD_R
        end
        return math.max(minW or 0, math.ceil(w))
    end
    b:SetTone(opts.tone or "guard")
    if opts.pop ~= false then
        UI.AddPop(b)
        UI.AddPulse(b.edge, UI.MOTION.PULSES)
        b.hpEdgePulse = b.edge
    end
    return b
end

-- ---------------------------------------------------------------------------------------------
-- The signet: HUD 24 (Gear Procs, tank cooldowns), nameplate 26 (LOOSE, TAUNT, %, OP, EXEC). The key all
-- round, a line of the tone inside it at the top, left and right (the bottom too where it has no foot: its foot runs
-- between the side lines, so line and foot never melt into one thick stripe), the icon 2 in with the 0.15 crop, the foot
-- 2 high (track, the tone's line; a StatusBar, so the game can run it: SetDurationBar), the time 13 in the middle with
-- the figures' drop. No bevel, no shadow. opts: { size = 24, tone = "run", foot = true, time = true, name, pop = false }.
-- s:SetTone(t), s:SetFoot(share or nil), s:SetDim(on) (waiting: drained and darkened, opaque).
-- ---------------------------------------------------------------------------------------------
UI.SIGNET = { HUD = 34, PLATE = 26, INSET = 2, FOOT = 3, FOOT_PLATE = 2, TIME = 16, TIME_PLATE = 13, CROP = 0.15, DIM = 0.56 }
function UI.Signet(parent, opts)
    opts = opts or {}
    local G = UI.SIGNET
    local n = opts.size or G.HUD
    local compact = n < 30
    local footH = compact and G.FOOT_PLATE or G.FOOT
    local timeSize = opts.timeSize or (compact and G.TIME_PLATE or G.TIME)
    local s = CreateFrame("Frame", opts.name, parent)
    s:SetSize(n, n)
    s.key = Fill(s, "BACKGROUND", COLOR.key)
    s.key:SetAllPoints(s)
    local icon = s:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", s, "TOPLEFT", G.INSET, -G.INSET)
    icon:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -G.INSET, G.INSET)
    icon:SetTexCoord(G.CROP, 1 - G.CROP, G.CROP, 1 - G.CROP)
    UI.Unsnap(icon)
    s.iconVignette = UI.IconVignette(s, icon, 1)
    s.icon = icon
    -- The lines on a frame of their own over the icon: they pulse together.
    local rim = CreateFrame("Frame", nil, s)
    rim:SetAllPoints(s)
    rim:SetFrameLevel(s:GetFrameLevel() + 1)
    local withFoot = opts.foot ~= false
    s.lines = UI.Lines(rim, COLOR.gold, 1, "OVERLAY", 0, withFoot and "tlr" or "tlrb")
    s.rim = rim
    if withFoot then
        local track = Fill(rim, "ARTWORK", COLOR.track, 1)
        track:SetPoint("BOTTOMLEFT", s, "BOTTOMLEFT", G.INSET, 1)
        track:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -G.INSET, 1)
        track:SetHeight(footH)
        local foot = CreateFrame("StatusBar", nil, rim)
        foot:SetPoint("BOTTOMLEFT", s, "BOTTOMLEFT", G.INSET, 1)
        foot:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -G.INSET, 1)
        foot:SetHeight(footH)
        foot:SetStatusBarTexture(WHITE)
        foot:SetMinMaxValues(0, 1)
        foot:SetValue(1)
        s.track, s.foot = track, foot
    end
    if opts.time ~= false then
        local over = CreateFrame("Frame", nil, s)
        over:SetAllPoints(s)
        over:SetFrameLevel(s:GetFrameLevel() + 3)
        local time = over:CreateFontString(nil, "OVERLAY")
        Font(time, timeSize, "OUTLINE")
        Tint(time, COLOR.white)
        time:SetPoint("CENTER", s, "CENTER", 0, UI.FigureDrop(timeSize))
        s.time, s.over = time, over
    end
    function s:SetTone(tone)
        if tone ~= nil and self.hpTone == tone then
            local sig = SIGNAL[tone]
            if sig and self._toneCol == sig.line then return sig end
        end
        local t, key = UI.Tone(tone, "run")
        if self._toneCol == t.line and self.hpTone == key then return t end
        UI.PaintLines(self.lines, t.line)
        if rawget(self, "foot") then self.foot:SetStatusBarColor(t.line[1], t.line[2], t.line[3]) end
        self._toneCol = t.line
        self.hpTone = key
        return t
    end
    function s:SetFoot(share)
        if not rawget(self, "foot") then return end
        if not PlainNum(share) then
            if self._footShown ~= false then
                self._footShown, self._footVal = false, nil
                self.foot:Hide(); self.track:Hide()
            end
            return
        end
        local v = math.max(0, math.min(1, share))
        if self._footShown ~= true then
            self.track:Show(); self.foot:Show()
            self._footShown = true
        end
        if self._footVal ~= v then
            self.foot:SetValue(v)
            self._footVal = v
        end
    end
    function s:SetDim(on)
        local dim = on == true
        if self.hpDim == dim then return end
        local v = dim and G.DIM or 1
        self.icon:SetDesaturated(dim)
        self.icon:SetVertexColor(v, v, v)
        self.hpDim = dim
    end
    s:SetTone(opts.tone or "run")
    if opts.pop ~= false then
        UI.AddPop(s, 1.03)
        UI.AddPulse(rim, UI.MOTION.PULSES)
        s.hpEdgePulse = rim
    end
    return s
end

-- ---------------------------------------------------------------------------------------------
-- The corner chip: how many (stacks, charges, copies) at the bottom right of a field, 13 on raised with its key
-- line (13 wide for one figure, 19 for two), the key on the field's own right and bottom line. A game's stack count
-- goes into chip.text (button:SetApplicationCount); a count of the addon's own through chip:SetCount (shown from 1).
-- opts: { field = parent, wide, up, plain = the figure alone, outlined }.
-- ---------------------------------------------------------------------------------------------
UI.COUNT = { H = 16, W = 13, WIDE = 19, SIZE = 13 }
local countText = {}
for i = 1, 99 do countText[i] = tostring(i) end
function UI.CountChip(parent, opts)
    opts = opts or {}
    local C = UI.COUNT
    local chip = CreateFrame("Frame", nil, parent)
    local function Lay(wide)
        chip.hpWide = wide == true
        chip:SetSize((wide and C.WIDE or C.W) + 2, C.H)
    end
    Lay(opts.wide)
    chip:SetPoint("BOTTOMRIGHT", opts.field or parent, "BOTTOMRIGHT", 0, opts.up or 0)   -- up: over a line at the foot
    chip:SetFrameLevel(parent:GetFrameLevel() + 2)
    chip.key = Fill(chip, "BACKGROUND", COLOR.key)
    chip.key:SetAllPoints(chip)
    local ground = Fill(chip, "BORDER", COLOR.raised)
    ground:SetPoint("TOPLEFT", chip, "TOPLEFT", 1, -1)
    ground:SetPoint("BOTTOMRIGHT", chip, "BOTTOMRIGHT", -1, 1)
    chip.ground = ground
    local text = chip:CreateFontString(nil, "OVERLAY")
    Font(text, C.SIZE, opts.plain and "OUTLINE" or "")
    if opts.plain then
        chip.key:Hide()
        ground:Hide()
    end
    Tint(text, COLOR.text)
    text:SetPoint("CENTER", ground, "CENTER", 0, UI.FigureDrop(C.SIZE))
    chip.text = text
    -- A count of the addon's own: nil or 0 hides the chip, 1 and up show it (the last charge is the one that counts).
    function chip:SetCount(count)
        if not PlainNum(count) or count <= 0 then
            if self._countVal ~= 0 then
                self:Hide()
                self._countVal = 0
            end
            return
        end
        if self._countVal == count then return end
        local wide = count >= 10
        if wide ~= self.hpWide then Lay(wide) end
        self.text:SetText(countText[count] or ("%d"):format(count))
        self:Show()
        self._countVal = count
    end
    return chip
end

-- ---------------------------------------------------------------------------------------------
-- The chip under a tile (NO REND, RAKE, MF ...): a notice in small. 18 high, a short edge of 2 in its tone
-- on a warning (miss by default; none on a tip in now), the icon 14 at 4/2 (crop 0.08, no box), the word 12 light in the tone at 21 (7
-- without an icon), 7 to its right. opts: { tone, w }. c:SetChip(word, tone, texture) returns its natural width.
-- ---------------------------------------------------------------------------------------------
UI.CHIP = { H = 18, EDGE = 2, EDGE_H = 12, EDGE_X = 0, ICON = 14, ICON_X = 4, ICON_X_BARE = 2, ICON_Y = 2, TEXT_X = 21, TEXT_BARE = 7, PAD_R = 7, SIZE = 12, CROP = 0.08 }
function UI.Chip(parent, opts)
    opts = opts or {}
    local C = UI.CHIP
    local c = CreateFrame("Frame", nil, parent)
    c:SetSize(opts.w or 58, C.H)
    c.ink, c.edge, c.tail = UI.SignalStrip(c, C, UI.INK_ALPHA.chip)
    c.hpTone = opts.tone or "miss"
    local icon = c:CreateTexture(nil, "OVERLAY")
    icon:SetSize(C.ICON, C.ICON)
    icon:SetPoint("TOPLEFT", c, "TOPLEFT", C.ICON_X, -C.ICON_Y)
    icon:SetTexCoord(C.CROP, 1 - C.CROP, C.CROP, 1 - C.CROP)
    UI.Unsnap(icon)
    icon:Hide()
    local word = c:CreateFontString(nil, "OVERLAY")
    Font(word, C.SIZE, "")
    Shadow(word, true)
    if word.SetWordWrap then word:SetWordWrap(false) end
    if word.SetJustifyH then word:SetJustifyH("LEFT") end
    c.icon, c.word = icon, word
    c.hpBare = false
    c._iconTex = false
    function c:SetChip(text, tone, texture)
        local t, key = UI.Tone(tone or self.hpTone, "miss")
        self.hpTone = key
        if self._toneTbl ~= t then
            self._toneTbl = t
            Paint(self.edge, t.line)
            Tint(self.word, t.text)
            local bare = not UI.IsWarning(t)
            if self.hpBare ~= bare then
                self.hpBare = bare
                self.edge:SetShown(not bare)
                self.icon:SetPoint("TOPLEFT", self, "TOPLEFT", bare and C.ICON_X_BARE or C.ICON_X, -C.ICON_Y)
            end
        end
        local x = texture and (self.hpBare and C.TEXT_X - (C.ICON_X - C.ICON_X_BARE) or C.TEXT_X) or C.TEXT_BARE
        local tex = texture or false
        if self._iconTex ~= tex then
            self._iconTex = tex
            if texture then
                self.icon:SetTexture(texture)
                self.icon:Show()
            else
                self.icon:SetTexture(nil)
                self.icon:Hide()
            end
        end
        if self.hpTextX ~= x then
            self.word:ClearAllPoints()
            self.word:SetPoint("LEFT", self, "LEFT", x, UI.FigureDrop(C.SIZE))
            self.hpTextX = x
        end
        local txt = text or ""
        if self._text ~= txt then
            self._text = txt
            self.word:SetText(txt)
        end
        return math.ceil(x + StrW(self.word) + C.PAD_R)
    end
    return c
end

-- ---------------------------------------------------------------------------------------------
-- Marks: only where they count something (twist copies, Holy Strikes since the shield, Arcane charges, sniper
-- shots), only under the main word's plaque, never over an icon. n segments 3 high, 2 apart, whole widths (18 for one
-- or two, 14 for three, 12 for more), on one black carrier one unit round the row. opts: { width, max = n }.
-- m:SetMark(i, on, tone), m:FillMarks(k, tone) (the first k lit), m:LayMarks(n) (fewer or more, up to max).
-- ---------------------------------------------------------------------------------------------
UI.MARKS = { H = 3, GAP = 2, W2 = 18, W3 = 14, WN = 12 }
-- The card, the one face of every class tile (Twist.lua, Specs.lua, AbilityCard.lua). W: the picture and its plaque; FIELD: how high
-- the picture and the fields beside it are; HEAD: the plaque, which shares one black line with the picture; SIZE: its word, REST: the
-- word of what only waits, smaller, so that the step to take is the one that is read first.
UI.CARD = { W = 66, FIELD = 34, HEAD = 21, SIZE = 16, REST = 13, TIME = 18 }
UI.CARD.H = UI.CARD.FIELD + UI.CARD.HEAD - 1
function UI.MarkWidth(n)
    local K = UI.MARKS
    return n <= 2 and K.W2 or (n == 3 and K.W3 or K.WN)
end
function UI.Marks(parent, n, opts)
    opts = opts or {}
    local K = UI.MARKS
    local m = CreateFrame("Frame", nil, parent)
    m.carrier = Fill(m, "BACKGROUND", COLOR.key)
    m.carrier:SetAllPoints(m)
    m.segs = {}
    local most = math.max(n, opts.max or n)
    for i = 1, most do m.segs[i] = Fill(m, "ARTWORK", COLOR.track) end
    function m:LayMarks(count)
        local w = type(opts.width) == "function" and opts.width(count) or opts.width or UI.MarkWidth(count)
        self:SetSize(count * w + (count - 1) * K.GAP + 2, K.H + 2)
        for i, seg in ipairs(self.segs) do
            seg:ClearAllPoints()
            if i <= count then
                seg:SetSize(w, K.H)
                seg:SetPoint("TOPLEFT", self, "TOPLEFT", 1 + (i - 1) * (w + K.GAP), -1)
                seg:Show()
            else
                seg:Hide()
            end
        end
        self.hpCount, self.hpW = count, w
        self._fillK, self._fillTone = nil, nil
    end
    function m:SetMark(i, on, tone)
        local seg = self.segs[i]
        if not seg then return end
        local col = on and UI.Tone(tone, "now").line or COLOR.track
        if seg._markCol == col then return end
        Paint(seg, col)
        seg._markCol = col
    end
    function m:FillMarks(k, tone)
        k = k or 0
        if self._fillK == k and self._fillTone == tone then return end
        for i = 1, rawget(self, "hpCount") or 0 do self:SetMark(i, i <= k, tone) end
        self._fillK, self._fillTone = k, tone
    end
    m:LayMarks(n)
    return m
end

-- ---------------------------------------------------------------------------------------------
-- The band: one plate of the tiles' ground under a group of fields (black round it, its corners cut), exactly as high as the
-- fields, so a group reads as one instrument. Drawn on the host's lowest BACKGROUND sublevels; the gaps between the
-- fields keep their glow room (S.GlowRoom) and lie on the band. A part hidden takes its place with it: b:SpanVisible
-- spans the first to the last part shown. b:Span(first, last), b:Hide(); b:SetShown(on) shows or hides it where it lies.
-- ---------------------------------------------------------------------------------------------
-- opts.plain: the holy spells' own, a flat one with square corners (ink 0.88).
function UI.Band(host, opts)
    local band, plain = { host = host }, opts ~= nil and opts.plain == true
    band.key = Fill(host, "BACKGROUND", COLOR.key, 1, -8)
    band.sides = Fill(host, "BACKGROUND", COLOR.key, 1, -8)
    band.ink = Fill(host, "BACKGROUND", COLOR.ink, plain and UI.INK_ALPHA.band or 1, -7)
    if not plain then UI.Blend(band.ink, COLOR.ink, COLOR.raised) end
    band.light = Fill(host, "BACKGROUND", COLOR.white, UI.LIGHT, -6)
    band.light:SetHeight(1)
    -- The point that cuts each corner of the ground.
    band.dots = {}
    for i = 1, 4 do
        band.dots[i] = Fill(host, "BACKGROUND", COLOR.key, 1, -5)
        band.dots[i]:SetSize(1, 1)
    end
    function band:SetShown(on)
        local cut = on and not plain
        self.key:SetShown(on); self.ink:SetShown(on); self.sides:SetShown(cut); self.light:SetShown(cut)
        for i = 1, 4 do self.dots[i]:SetShown(cut) end
    end
    function band:Span(first, last)
        if not (first and last) then self:Hide(); return end
        if self.first == first and self.last == last and self._shown then return end
        local function Lay(tex, x, y)
            tex:ClearAllPoints()
            tex:SetPoint("TOPLEFT", first, "TOPLEFT", x, -y)
            tex:SetPoint("BOTTOMRIGHT", last, "BOTTOMRIGHT", -x, y)
        end
        Lay(self.key, plain and 0 or 2, 0); Lay(self.sides, 0, 2); Lay(self.ink, 1, 1)
        self.light:ClearAllPoints()
        self.light:SetPoint("TOPLEFT", first, "TOPLEFT", 1, -1)
        self.light:SetPoint("TOPRIGHT", last, "TOPRIGHT", -1, -1)
        for i = 1, 4 do self.dots[i]:ClearAllPoints() end
        self.dots[1]:SetPoint("TOPLEFT", first, "TOPLEFT", 1, -1)
        self.dots[2]:SetPoint("TOPRIGHT", last, "TOPRIGHT", -1, -1)
        self.dots[3]:SetPoint("BOTTOMLEFT", first, "BOTTOMLEFT", 1, 1)
        self.dots[4]:SetPoint("BOTTOMRIGHT", last, "BOTTOMRIGHT", -1, 1)
        self:SetShown(true)
        self.first, self.last, self._shown = first, last, true
    end
    function band:SpanVisible(parts)
        local first, last
        if parts then
            for i = 1, #parts do
                local p = parts[i]
                if p and p:IsShown() then
                    first = first or p
                    last = p
                end
            end
        end
        if first then self:Span(first, last) else self:Hide() end
        return first ~= nil
    end
    function band:Hide()
        if self._shown == false then return end
        self:SetShown(false)
        self.first, self.last, self._shown = nil, nil, false
    end
    band:Hide()
    return band
end

-- ---------------------------------------------------------------------------------------------
-- Out-of-combat handles. Names remain legible at every HUD scale. Every selected
-- mover shares one gold highlight (UI.MOVER_EDGE); linked groups keep sky blue when idle.
UI.MOVER_EDGE = SIGNAL.now.line
UI.MOVER = { FILL = 0.05, HOVER = 0.14, TAB_H = 20, TAB_PAD = 7, TAB_SIZE = 13 }
local movers = setmetatable({}, { __mode = "k" })
UI.movers = movers

local function MoverVisible(frame)
    if not (frame and frame.IsShown and frame:IsShown()) then return false end
    -- Child handles can be shown themselves after their sample parent is hidden.
    if frame.IsVisible then
        local ok, visible = pcall(frame.IsVisible, frame)
        if not ok or not ns.Plain(visible) or visible == false then return false end
    end
    return true
end

local function MarkChrome(t) if t then t.hpChrome = true end return t end

function UI.MoverChrome(frame, opts)
    opts = opts or {}
    local MV = UI.MOVER
    local edgeColor = opts.color or UI.MOVER_EDGE
    local fillAlpha = opts.fillAlpha or MV.FILL
    local hoverAlpha = opts.hoverAlpha or (opts.fillAlpha and (fillAlpha + 0.08) or MV.HOVER)
    local edgeAlpha = opts.edgeAlpha or 1
    local px = opts.px or 1
    local bg = MarkChrome(Fill(frame, "BACKGROUND", edgeColor, fillAlpha))
    bg:SetAllPoints()
    local edges = Border(frame, edgeColor, px, "BORDER", edgeAlpha)
    for i = 1, 4 do MarkChrome(edges[i]) end
    local inner = UI.Lines(frame, COLOR.key, px, "BORDER", 1, "tlrb", px)
    for _, k in ipairs({ "top", "left", "right", "bottom" }) do MarkChrome(inner[k]) end
    local chrome = { bg = bg, edges = edges, inner = inner, frame = frame, rect = opts.rect, prefer = opts.tabSide }
    local function Extent(v)
        if type(v) == "function" then
            local ok, got = pcall(v)
            v = ok and got or 0
        end
        return (PlainNum(v) and v > 0) and math.ceil(v) or 0
    end
    function chrome.Over() return Extent(opts.over) end
    function chrome.Under() return Extent(opts.under) end
    function chrome.Side() return Extent(opts.side) end
    local handle = opts.handle or frame
    chrome.handle, chrome.inline = handle, opts.inline
    local function Active()
        local u = UI.Unlock
        local key = chrome.key or rawget(handle, "hpUnlockKey")
        return key and u and u.activeKey == key
    end
    local function RefreshInk()
        local chosen = Active() or chrome.hover
        local ink = chosen and edgeColor or (chrome.linked and SIGNAL.guard.line or COLOR.dim)
        Paint(bg, ink, chosen and hoverAlpha or fillAlpha)
        PaintBorder(edges, ink, chosen and 1 or edgeAlpha * 0.82)
        if chrome.tab then
            Paint(chrome.tab.fill, chosen and edgeColor or COLOR.inset, 0.98)
            Paint(chrome.tab.mark, chosen and COLOR.menuOn or ink)
            Tint(chrome.label, chosen and COLOR.ink or (chrome.linked and SIGNAL.guard.text or COLOR.text))
        end
    end
    local function Hover(on)
        chrome.hover = on
        RefreshInk()
    end
    chrome.SetHover = Hover
    local label
    if opts.label ~= false then
        local tab = CreateFrame("Frame", nil, frame)
        tab:SetHeight(MV.TAB_H)
        tab:SetWidth(MV.TAB_H)
        tab.fill = MarkChrome(Fill(tab, "BACKGROUND", COLOR.inset, 0.98))
        tab.fill:SetAllPoints(tab)
        tab.mark = MarkChrome(Fill(tab, "BORDER", COLOR.dim, 1))
        tab.mark:SetPoint("TOPLEFT"); tab.mark:SetPoint("BOTTOMLEFT"); tab.mark:SetWidth(2)
        label = Text(tab, MV.TAB_SIZE, COLOR.text, opts.label or "", "")
        label:SetPoint("LEFT", tab, "LEFT", MV.TAB_PAD, 0)
        label:SetWordWrap(false)
        label.hpChrome, tab.hpChrome = true, true
        chrome.tab, chrome.label, chrome.name = tab, label, opts.label or ""
        function chrome.FitTab()
            local large = ns.db and ns.db.largeText
            local size = large and 15 or MV.TAB_SIZE
            chrome.height = large and 22 or MV.TAB_H
            if ns.SetFont then ns.SetFont(label, size, "") end
            label:SetText(chrome.name .. (chrome.linked and (" · " .. ns.L.MOVE_LINKED) or ""))
            tab:SetHeight(chrome.height)
            tab:SetWidth(math.max(MV.TAB_H, math.ceil(StrW(label)) + 2 * MV.TAB_PAD))
        end
        function chrome.SetTabSide(side, x, y)
            chrome.tabSide = side or "above"
            tab:ClearAllPoints()
            if side == "inside" then
                tab:SetPoint("CENTER", frame, "CENTER", 0, 0)
            elseif side == "below" then
                tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", x or 0, y or -chrome.Under())
            else
                tab:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", x or 0, y or chrome.Over())
            end
        end
        function chrome.SetLabel(text)
            chrome.name = text or ""
            local key = chrome.key or rawget(handle, "hpUnlockKey")
            local item = key and UI.Unlock and UI.Unlock.items[key]
            if item then item.label = chrome.name end
            chrome.FitTab()
        end
        function chrome.RefreshTab()
            -- A pair with another field between its two icons has two handles and one name.
            tab:SetShown(not chrome.secondary and label:IsShown())
            RefreshInk()
        end
        chrome.FitTab()
        chrome.SetTabSide(opts.tabSide)
        movers[chrome] = true
        -- The caption is part of the handle: dragging on its name should work even if
        -- the underlying spell is small or another addon covers the icon.
        tab:EnableMouse(true)
        tab:RegisterForDrag("LeftButton")
        tab:SetScript("OnEnter", function() Hover(true) end)
        tab:SetScript("OnLeave", function() Hover(false) end)
        tab:SetScript("OnMouseDown", function()
            if ns.unlocked and not CombatLocked() then
                UI.Unlock.Select(chrome.key or rawget(handle, "hpUnlockKey"))
            end
        end)
        local function Forward(script)
            tab:SetScript(script, function(_, ...)
                if not ns.unlocked or CombatLocked() then return end
                local fn = handle:GetScript(script)
                if fn then fn(handle, ...) end
            end)
        end
        Forward("OnDragStart")
        Forward("OnDragStop")
        tab:EnableMouseWheel(true)
        Forward("OnMouseWheel")
    end
    if opts.hover ~= false then
        local function Chain(script, fn)
            local prev = frame.GetScript and frame:GetScript(script)
            frame:SetScript(script, function(self, ...)
                if prev then prev(self, ...) end
                fn()
            end)
        end
        Chain("OnEnter", function() Hover(true) end)
        Chain("OnLeave", function() Hover(false) end)
    end
    RefreshInk()
    return chrome
end

-- A mover's rectangle in UIParent's units from its middle (x0, y0, x1, y1) and its scale against UIParent: its own
-- rect function, else the client's measure of the frame; nil where neither answers plainly.
local function MoverRect(chrome)
    if chrome.rect then
        local ok, x0, y0, x1, y1, s = pcall(chrome.rect)
        if ok and PlainNum(x0) and PlainNum(y0) and PlainNum(x1) and PlainNum(y1) then return x0, y0, x1, y1, PlainNum(s) and s or 1 end
        return nil
    end
    local f = chrome.frame
    local ok, l, b, w, h = pcall(function() return f:GetLeft(), f:GetBottom(), f:GetWidth(), f:GetHeight() end)
    if not (ok and PlainNum(l) and PlainNum(b) and PlainNum(w) and PlainNum(h)) then return nil end
    local okE, es = pcall(f.GetEffectiveScale, f)
    local okU, us = pcall(UIParent.GetEffectiveScale, UIParent)
    local okW, uw = pcall(UIParent.GetWidth, UIParent)
    local okH, uh = pcall(UIParent.GetHeight, UIParent)
    if not (okE and okU and okW and okH and PlainNum(es) and PlainNum(us) and us > 0 and PlainNum(uw) and PlainNum(uh)) then
        return nil
    end
    local k = es / us
    local x0, y0 = l * k - uw / 2, b * k - uh / 2
    return x0, y0, x0 + w * k, y0 + h * k, k
end

local function Meets(a, b)
    return a[1] < b[3] - 0.01 and b[1] < a[3] - 0.01 and a[2] < b[4] - 0.01 and b[2] < a[4] - 0.01
end

-- Work in screen coordinates. Prefer an edge on the frame itself. If the vertical
-- spaces are taken, use either side, then a short leader to the nearest free line.
local function LabelSpot(e, list, placed, halfW, halfH)
    local r, top, foot = e.r, e.top, e.foot
    local left, right, w, h = r[1], r[3], e.w, e.h
    local function Free(rect)
        if rect[1] < -halfW or rect[3] > halfW or rect[2] < -halfH or rect[4] > halfH then return false end
        for _, o in ipairs(list) do
            if o ~= e and Meets(rect, o.hit or o.r) then return false end
        end
        for _, p in ipairs(placed) do
            if Meets(rect, p) then return false end
        end
        return true
    end
    local midX, midY = (left + right) / 2, (top + foot) / 2
    local function Try(x, y, side)
        local box = { x, y, x + w, y + h, side = side }
        if Free(box) then return box end
    end
    if e.chrome.inline and w <= right - left and h <= top - foot then
        local inside = Try(midX - w / 2, midY - h / 2, "inside")
        if inside then return inside end
    end
    local below = e.chrome.prefer == "below"
    local function Edge(x, gap)
        x = math.max(-halfW, math.min(halfW - w, x))
        local upper, lower = top + gap, foot - h - gap
        if below then return Try(x, lower, "below") or Try(x, upper, "above") end
        return Try(x, upper, "above") or Try(x, lower, "below")
    end
    local best = Edge(left, 0) or Edge(midX - w / 2, 0) or Edge(right - w, 0)
    if best then return best end
    -- A shield can have a spell immediately beside it. Keep its caption
    -- below the row, including when another caption already uses the first line.
    if below then
        best = Edge(left, h + 4) or Edge(midX - w / 2, h + 4) or Edge(right - w, h + 4)
        if best then return best end
    end
    -- Dense groups benefit from a side label before a distant label above or below.
    local function Beside(y)
        local hit = e.hit or r
        return Try(hit[3] + 4, y, "side") or Try(hit[1] - w - 4, y, "side")
    end
    best = Beside(midY - h / 2) or Beside(top - h) or Beside(foot)
    if best then return best end
    for gap = 4, math.max(halfH * 2, 128), 4 do
        best = Edge(midX - w / 2, gap) or Edge(left, gap) or Edge(right - w, gap)
            or Beside(midY - h / 2 + gap) or Beside(midY - h / 2 - gap)
        if best then return best end
    end
    return { left, top, left + w, top + h, side = "above" }
end

local function PlaceCaption(e, box)
    local c, r, side = e.chrome, e.r, box.side
    local tab = c.tab
    if side == "below" then
        c.SetTabSide(side, box[1] - r[1], box[4] - e.y0)
    else
        c.SetTabSide(side, box[1] - r[1], box[2] - e.y1)
    end
    -- Leaders are children of the caption so no stray lines can survive a hide.
    local dx = math.max(0, r[1] - box[3]) - math.max(0, box[1] - r[3])
    local dy = math.max(0, r[2] - box[4]) - math.max(0, box[2] - r[4])
    if dx ~= 0 or dy ~= 0 then
        if not c.leadX then
            c.leadX = MarkChrome(Fill(tab, "BACKGROUND", COLOR.dim, 0.84))
            c.leadY = MarkChrome(Fill(tab, "BACKGROUND", COLOR.dim, 0.84))
        end
        local x = math.max(box[1], math.min(box[3], (r[1] + r[3]) / 2)) - box[1]
        local y = math.max(box[2], math.min(box[4], (r[2] + r[4]) / 2)) - box[2]
        c.leadX:ClearAllPoints()
        c.leadX:SetSize(math.max(1, math.abs(dx)), 1)
        c.leadX:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", x + math.min(dx, 0), y)
        c.leadY:ClearAllPoints()
        c.leadY:SetSize(1, math.max(1, math.abs(dy)))
        c.leadY:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", x + dx, y + math.min(0, dy))
    end
    if c.leadX then
        c.leadX:SetShown(dx ~= 0)
        c.leadY:SetShown(dy ~= 0)
    end
end

-- A small viewport still gets full-size editor controls.
function UI.ToolbarInset(height)
    return PlainNum(height) and height <= 768 and 4 or 20
end

function UI.LayMoverTabs()
    if CombatLocked() then return 0 end
    local list = {}
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    local halfW = PlainNum(width) and width >= 480 and width / 2 - 4 or 960
    local halfH = PlainNum(height) and height >= 320 and height / 2 - 4 or 540
    for chrome in pairs(movers) do
        local f = chrome.frame
        if chrome.tab and MoverVisible(f) and chrome.label:IsShown() then
            chrome.RefreshTab()
            chrome.FitTab()
            local x0, y0, x1, y1, s = MoverRect(chrome)
            if x0 and s > 0 then
                -- Text has the menu's scale, independent of the combat HUD's 50–200% slider.
                chrome.tab:SetScale(1 / s)
                local top, foot = y1 + chrome.Over() * s, y0 - chrome.Under() * s
                local pad = chrome.Side and chrome.Side() * s or 0
                list[#list + 1] = { chrome = chrome, r = { x0, foot, x1, top }, hit = { x0 - pad, foot, x1 + pad, top },
                    y0 = y0, y1 = y1, top = top, foot = foot, w = chrome.tab:GetWidth(), h = chrome.height }
            end
        end
    end
    table.sort(list, function(a, b)
        if a.top ~= b.top then return a.top > b.top end
        if a.r[1] ~= b.r[1] then return a.r[1] < b.r[1] end
        return a.chrome.name < b.chrome.name
    end)
    local placed, below = {}, 0
    local bar = _G.HIVECombatUnlockBar
    if bar and bar:IsShown() then
        local x0, y0, x1, y1 = MoverRect({ frame = bar })
        if not x0 then
            -- On the first frame the client may still be resolving the top anchor.
            local scale = rawget(bar, "editorScale") or 1
            x1, y1 = bar:GetWidth() * scale / 2, halfH + 4 - UI.ToolbarInset(height) * scale
            x0, y0 = -x1, y1 - bar:GetHeight() * scale
        end
        placed[1] = { x0 - 4, y0 - 4, x1 + 4, y1 + 4 }
    end
    local obstacles = #placed
    for _, e in ipairs(list) do
        if not e.chrome.secondary then
            local box = LabelSpot(e, list, placed, halfW, halfH)
            PlaceCaption(e, box)
            placed[#placed + 1] = box
            if box.side == "below" then below = below + 1 end
        end
    end
    UI.tabCheck = { laid = #placed - obstacles, below = below }
    return below
end

-- ---------------------------------------------------------------------------------------------
-- Lazy scale-change watcher (no load-time events; never registers/unregisters or rescales in combat)
-- ---------------------------------------------------------------------------------------------
local scaleWatcher
local scaleCallbacks = {}
local scaleRegistered = false
local scaleRegisterWaiting = false
local scaleRefreshPending = false
local scaleRefreshWaiting = false
local scaleCheck = { changes = 0, deferred = 0 }

local function FireScaleRefresh()
    scaleCheck.changes = scaleCheck.changes + 1
    for i = 1, #scaleCallbacks do
        pcall(scaleCallbacks[i])
    end
    if UI.Unlock and UI.Unlock.ReflowDocks then UI.Unlock.ReflowDocks() end
    UI.RefreshActions()
end

local FlushScaleRefresh
FlushScaleRefresh = function()
    scaleRefreshWaiting = false
    if not scaleRefreshPending then return end
    if CombatLocked() then
        if ns.After then
            scaleRefreshWaiting = true
            ns.After(1, FlushScaleRefresh)
        end
        return
    end
    scaleRefreshPending = false
    FireScaleRefresh()
end

local TryRegisterWatcher
TryRegisterWatcher = function()
    scaleRegisterWaiting = false
    if not scaleWatcher or scaleRegistered then return end
    if CombatLocked() then
        if ns.After then
            scaleRegisterWaiting = true
            ns.After(1, TryRegisterWatcher)
        end
        return
    end
    local ok1 = pcall(scaleWatcher.RegisterEvent, scaleWatcher, "UI_SCALE_CHANGED")
    local ok2 = pcall(scaleWatcher.RegisterEvent, scaleWatcher, "DISPLAY_SIZE_CHANGED")
    if ok1 and ok2 then
        scaleRegistered = true
        if scaleRefreshPending then
            scaleRefreshPending = false
            FireScaleRefresh()
        end
    elseif ns.After then
        scaleRegisterWaiting = true
        ns.After(1, TryRegisterWatcher)
    end
end

function UI.WatchScale(fn)
    if type(fn) ~= "function" then return end
    for i = 1, #scaleCallbacks do
        if scaleCallbacks[i] == fn then return end
    end
    scaleCallbacks[#scaleCallbacks + 1] = fn
    if not scaleWatcher then
        scaleWatcher = CreateFrame("Frame")
        scaleWatcher:SetScript("OnEvent", function()
            if CombatLocked() then
                scaleRefreshPending = true
                scaleCheck.deferred = scaleCheck.deferred + 1
                if not scaleRefreshWaiting and ns.After then
                    scaleRefreshWaiting = true
                    ns.After(1, FlushScaleRefresh)
                end
                return
            end
            FireScaleRefresh()
        end)
        TryRegisterWatcher()
    elseif not scaleRegistered and not scaleRegisterWaiting then
        TryRegisterWatcher()
    end
end

function UI.CheckLines()
    local res = "?"
    if GetPhysicalScreenSize then
        local ok, pw, ph = pcall(GetPhysicalScreenSize)
        if ok and PlainNum(pw) and PlainNum(ph) then
            res = string.format("%.0fx%.0f", pw, ph)
        end
    end
    local uiScale = "?"
    if UIParent and UIParent.GetEffectiveScale then
        local ok, s = pcall(UIParent.GetEffectiveScale, UIParent)
        if ok and PlainNum(s) then uiScale = string.format("%.2f", s) end
    end
    local winScale = UI.WindowScale()
    local px = UI.PixelSize(UIParent, 1)
    local watch = scaleRegistered and "on" or (scaleWatcher and "wait" or "idle")
    -- The movers' name tabs as last laid (how many, how many under their frame).
    local tabs = UI.tabCheck
    return {
        ("res=%s uiScale=%s winScale=%.2f px=%.2f watch=%s cb=%d chg=%d def=%d%s"):format(
            res, uiScale, winScale, px, watch, #scaleCallbacks, scaleCheck.changes, scaleCheck.deferred,
            scaleRefreshPending and " pend=T" or ""),
        ("kit=v2 tabs=%s below=%s fitMin=%d grid=%d snap=%s dock=%s"):format(tabs and tostring(tabs.laid) or "-",
            tabs and tostring(tabs.below) or "-", (ns.Twist and ns.Twist.Kit and ns.Twist.Kit.FIT_MIN) or 0,
            (ns.db and tonumber(ns.db.unlockGrid)) or 32, "T", "T"),
    }
end

-- ---------------------------------------------------------------------------------------------
-- Unlock v3: full-screen pixel grid with gold X=0/Y=0 axes, live drag coordinates,
-- floating nudge/scale toolbar, alignment guides and magnetic edge docking.
-- Strictly out of combat; no frames created at load time (lazy build on first unlock).
-- ---------------------------------------------------------------------------------------------
do
    -- makers: frames that get made with their first use, by the function that makes them. Something may hang on them before that.
    local U = { items = {}, order = {}, linked = {}, makers = {}, activeKey = nil, dragging = nil }
    UI.Unlock = U
    local L = ns.L

    local SNAP_DIST = 8
    local AXIS_DIST = 8
    local lastGridStep = 32
    local gridFrame, gridLines, guideV, guideH, coordBadge, toolbar

    local function Db() return ns.db or {} end
    local function GridStep()
        local v = tonumber(Db().unlockGrid)
        if v == 0 or v == 8 or v == 16 or v == 32 or v == 64 then return v end
        return 32
    end
    local function DockGap()
        local v = tonumber(Db().unlockDockGap)
        if v == 0 or v == 4 or v == 8 then return v end
        return 4
    end
    local function SnapOn() return true end
    local function DockOn() return true end
    local function ShiftHeld()
        local fn = _G.IsShiftKeyDown
        if type(fn) ~= "function" then return false end
        local ok, down = pcall(fn)
        return ok and down == true
    end
    local function CtrlHeld()
        local fn = _G.IsControlKeyDown
        if type(fn) ~= "function" then return false end
        local ok, down = pcall(fn)
        return ok and down == true
    end
    local function KeyboardFocusActive()
        local fn = _G.GetCurrentKeyBoardFocus
        if type(fn) ~= "function" then return false end
        local ok, focus = pcall(fn)
        return ok and focus ~= nil
    end

    local function ScreenSize()
        local okW, uw = pcall(UIParent.GetWidth, UIParent)
        local okH, uh = pcall(UIParent.GetHeight, UIParent)
        if okW and okH and PlainNum(uw) and PlainNum(uh) and uw >= 480 and uh >= 320 then return uw, uh end
        return 1920, 1080
    end

    local function ItemScale(item)
        if not item then return 1 end
        if type(item.getScale) == "function" then
            local ok, s = pcall(item.getScale)
            if ok and PlainNum(s) and s > 0 then return s end
        end
        if item.scaleKey and ns.ElementScale then return ns.ElementScale(item.scaleKey) end
        return ns.TwistScale and ns.TwistScale() or 1
    end

    local function ItemRect(item, live)
        if not item then return nil end
        if not live and type(item.getRect) == "function" then
            local ok, x0, y0, x1, y1, s = pcall(item.getRect)
            if ok and PlainNum(x0) and PlainNum(y0) and PlainNum(x1) and PlainNum(y1) then
                return x0, y0, x1, y1, PlainNum(s) and s or ItemScale(item)
            end
        end
        local f = item.frame
        if not f then return nil end
        local ok, l, b, w, h = pcall(function() return f:GetLeft(), f:GetBottom(), f:GetWidth(), f:GetHeight() end)
        if not (ok and PlainNum(l) and PlainNum(b) and PlainNum(w) and PlainNum(h)) then return nil end
        local uw, uh = ScreenSize()
        local okE, es = pcall(f.GetEffectiveScale, f)
        local okU, us = pcall(UIParent.GetEffectiveScale, UIParent)
        local k = (okE and okU and PlainNum(es) and PlainNum(us) and us > 0) and (es / us) or ItemScale(item)
        local x0, y0 = l * k - uw / 2, b * k - uh / 2
        return x0, y0, x0 + w * k, y0 + h * k, k
    end

    local function ItemVisible(item)
        if not item then return false end
        local m = item.mover or item.frame
        return MoverVisible(m) and rawget(m, "showUnlock") ~= false
    end

    -- Linked fields use the very same key as the free mover. A selection survives
    -- detaching, returning to the main tile and changes to the enabled spells.
    local function Current(key)
        local item = U.linked[key] or U.items[key]
        if ItemVisible(item) then return item end
    end
    U.Current = Current

    local function Magnet(key)
        local docks, S = Db().anchorDocks, ns.Specs
        local dock = S and type(docks) == "table" and docks[S.DockName(key)]
        if type(dock) == "table" and dock.target then return dock end
    end

    -- The frame at the head of what a name hangs in; nil in a circle.
    local function Head(name)
        local docks, S = Db().anchorDocks, ns.Specs
        if not S then return name end
        for _ = 1, 24 do
            local d = docks[name]
            if type(d) ~= "table" or type(d.target) ~= "string" or not S.DockedFrame(d.target) then return name end
            name = S.DockName(d.target)
        end
    end
    local function DockItem(key)
        local make = not U.items[key] and U.makers[key]
        if make then pcall(make) end
        return U.items[key] or (ns.Specs and ns.Specs.DockItem and ns.Specs.DockItem(key))
    end
    -- Takes a frame off the one it hangs on. What made room for it at the edge of the screen goes back to where it was put, or stays
    -- where it is seen: beside a frame that stays there itself (stay).
    local function Unlink(key, stay)
        local docks, S = Db().anchorDocks, ns.Specs
        if not S then return end
        local name = S.DockName(key)
        if type(docks) ~= "table" or not docks[name] then return end
        local head = Head(name)
        local on = head and head ~= name and S.DockedFrame(head)
        local item = on and DockItem(on)
        local ok, x, y
        if item and stay then ok, x, y = pcall(item.getScreenPos) end
        docks[name] = nil
        if not item then return end
        if ok then
            local okNow, nowX, nowY = pcall(item.getScreenPos)
            if okNow and (nowX ~= x or nowY ~= y) then pcall(item.setScreenPos, x, y, true) end
        end
        S.PlaceRoot(head)   -- also where nothing is docked any more
        U.PropagateDocks(head)
    end

    local function SaveDock(key, dock)
        local db, S = Db(), ns.Specs
        if not S then return end
        Unlink(key)
        if not dock then return end
        local target = U.items[dock.target]
        if db.layoutV3 then
            if target and target.pinTarget then target.pinTarget(dock.target) else S.PinDockTarget(dock.target) end
        end
        if dock.target == "abilityCardTile" then dock.target = S.DockName(dock.target) end   -- this class's, whoever else has one
        dock.tile = S.DockClass(key) and key or nil
        db.anchorDocks = db.anchorDocks or {}
        db.anchorDocks[S.DockName(key)] = dock
    end

    local function SidePosition(a)
        if a.linkedPos then return a.linkedPos() end
        local f = a.sideTarget
        if not f then return end
        local ok, x, y = pcall(f.GetCenter, f)
        local okP, px, py = pcall(UIParent.GetCenter, UIParent)
        if not (ok and okP and PlainNum(x) and PlainNum(y) and PlainNum(px) and PlainNum(py)) then return end
        -- The two Protection shields can straddle Vengeance. Collapse that gap when
        -- detaching, keeping the middle of the visible pair in place.
        if a.sideSecond then
            local ok2, x2 = pcall(a.sideSecond.GetCenter, a.sideSecond)
            if ok2 and PlainNum(x2) then x = (x + x2) / 2 end
        end
        local scale = ns.Specs and ns.Specs.AnchorScale(a) or 1
        return x * scale - px, y * scale - py
    end

    local function ChangeLink(a, attach, x, y, dock)
        if not ns.unlocked or not a or not a.side or not Current(a.key) or CombatLocked() then return end
        local S = ns.Specs
        if not S or S.inCombat or not ns.db or (a.noHost and a.noHost()) then return end
        if attach then
            ns.SetOption(a.linkKey, S.SideDockMode() == "free" and "main" or "auto")
            -- The free anchor goes away. Keep its former children where they
            -- are, without claiming they still follow an invisible frame.
            for key, child in pairs(ns.db.anchorDocks or {}) do
                if type(child) == "table" and child.target == a.key then Unlink(key, true) end
            end
        else
            if not (PlainNum(x) and PlainNum(y)) then x, y = SidePosition(a) end
            if not (PlainNum(x) and PlainNum(y)) then return end
            local scale = S.AnchorScale(a)
            ns.SetOption(a.key .. "X", ns.TwistSaved(x, scale))
            ns.SetOption(a.key .. "Y", ns.TwistSaved(y, scale))
            ns.SetOption(a.linkKey, S.SideDockMode() == "free" and "auto" or "free")
        end
        SaveDock(a.key, dock)
        U.activeKey = a.key
        S.OnOption()
        if not attach then U.PropagateDocks(a.key) end
        U.RefreshToolbar()
        if ns.OptionsChanged then ns.OptionsChanged() end
        return true
    end

    function U.ToggleLink()
        if not ns.unlocked or CombatLocked() or U.dragging then return end
        local key = U.activeKey
        local item = Current(key)
        if not item then return end
        if not item.linked and Magnet(key) then
            local ok, x, y = pcall(item.getScreenPos)
            Unlink(key, true)
            if ok and PlainNum(x) and PlainNum(y) then pcall(item.setScreenPos, x, y) end   -- alone it may have another size there
            U.RefreshToolbar()
            return
        end
        if ns.Specs and ns.Specs.anchors then ChangeLink(ns.Specs.anchors[key], not item.linked) end
    end

    -- Cycle check before writing a parent dock so A -> B -> A is impossible. A class's tiles have one place, and what is counted from
    -- it (relClass) goes along with it.
    local function WouldCycle(childKey, targetKey)
        local S = ns.Specs
        if not childKey or not targetKey or not S then return true end
        local docks = Db().anchorDocks
        local seen, cur = { [S.DockName(childKey)] = true }, S.DockName(targetKey)
        for _ = 1, 24 do
            if not cur then return false end
            if seen[cur] then return true end
            seen[cur] = true
            local d, a = type(docks) == "table" and docks[cur], S.anchors[cur]
            cur = type(d) == "table" and d.target or a and a.relClass and "main" .. a.relClass or nil
            cur = cur and S.DockName(cur)
        end
        return true
    end

    -- The saved point is the frame centre. A face can end before the right edge
    -- (compact SHIELD) or extend past it. A live drag measures the entire frame,
    -- whereas a saved rect already includes the signed extension. Use the same
    -- distances from the saved point to both visible edges in either case.
    -- sides: what stands left, right and over it and is no part of its frame (a paladin's tiles: Twist.lua, T.Beside).
    local function DockWidths(item, width, saved)
        if item and item.sides then
            local l, r = item.sides()
            local half = (saved and width - l - r or width) / 2
            return half + l, half + r
        end
        local extra = item and item.extraRight and item.extraRight() or 0
        local left = (width - (saved and extra or 0)) / 2
        return left, left + extra
    end
    -- The same up and down.
    local function DockHeights(item, height, saved)
        local top = 0
        if item and item.sides then top = select(3, item.sides()) end
        local half = (saved and height - top or height) / 2
        return half + top, half
    end
    -- What lines up with a frame goes by its own middle.
    local function Middle(item, x0, y0, x1, y1)
        local l, r, t = 0, 0, 0
        if item and item.sides then l, r, t = item.sides() end
        return (x0 + l + x1 - r) / 2, (y0 + y1 - t) / 2
    end

    -- Snap a dragged center (sx, sy in UIParent screen units from screen center) for an item of width w and height h.
    -- Returns snapped sx, sy, optional guideX, guideY, and optional dock table { target, side, align, gap }.
    function U.ComputeSnap(key, sx, sy, w, h)
        local snapX, snapY = sx, sy
        local gx, gy, dock, crossCentre
        if ShiftHeld() then return math.floor(sx + 0.5), math.floor(sy + 0.5), nil, nil, nil end

        local gap = DockGap()

        -- 1. Magnetic edge-snap & alignment guides against other visible unlocked movers.
        if DockOn() then
            local selfItem = U.items[key]
            local left, right = DockWidths(selfItem, w or 0, false)
            local up, down = DockHeights(selfItem, h or 0, false)
            local skipTarget = selfItem and type(selfItem.ignoreTarget) == "function" and selfItem.ignoreTarget or nil
            local bestDx, bestDy = SNAP_DIST + 1, SNAP_DIST + 1
            -- The two axes compete independently. If a closer centre line
            -- replaces an edge it also discards that edge's magnetic link.
            local sideX, targetX, centreY, sideY, targetY, centreX, alignedLeft
            for _, otherKey in ipairs(U.order) do
                if otherKey ~= key and not (skipTarget and skipTarget(otherKey)) then
                    local other = U.items[otherKey]
                    if ItemVisible(other) then
                        local ox0, oy0, ox1, oy1 = ItemRect(other)
                        if ox0 then
                            local ocx, ocy = Middle(other, ox0, oy0, ox1, oy1)
                            -- Horizontal edge docking (left-of or right-of other when vertically overlapping/near).
                            local vNear = (sy + up >= oy0 - 24) and (sy - down <= oy1 + 24)
                            if vNear then
                                local rightOf = ox1 + gap + left
                                local dR = math.abs(sx - rightOf)
                                if dR <= SNAP_DIST and dR < bestDx then
                                    bestDx, snapX, gx = dR, rightOf, ox1 + gap / 2
                                    sideX, targetX, centreY = "right", otherKey, ocy
                                end
                                local leftOf = ox0 - gap - right
                                local dL = math.abs(sx - leftOf)
                                if dL <= SNAP_DIST and dL < bestDx then
                                    bestDx, snapX, gx = dL, leftOf, ox0 - gap / 2
                                    sideX, targetX, centreY = "left", otherKey, ocy
                                end
                            end
                            -- Horizontal center/edge alignment.
                            local dCx = math.abs(sx - ocx)
                            if dCx <= SNAP_DIST and dCx < bestDx then
                                bestDx, snapX, gx = dCx, ocx, ocx
                                sideX, targetX, alignedLeft = nil, nil, nil
                            end
                            local dLeftAlign = math.abs((sx - left) - ox0)
                            if dLeftAlign <= SNAP_DIST and dLeftAlign < bestDx then
                                bestDx, snapX, gx = dLeftAlign, ox0 + left, ox0
                                sideX, targetX, alignedLeft = nil, nil, otherKey
                            end
                            -- Vertical edge docking (above or below other when horizontally overlapping/near).
                            local hNear = (sx + right >= ox0 - 24) and (sx - left <= ox1 + 24)
                            if hNear then
                                local aboveOf = oy1 + gap + down
                                local dA = math.abs(sy - aboveOf)
                                if dA <= SNAP_DIST and dA < bestDy then
                                    bestDy, snapY, gy = dA, aboveOf, oy1 + gap / 2
                                    sideY, targetY, centreX = "top", otherKey, ocx
                                end
                                local belowOf = oy0 - gap - up
                                local dB = math.abs(sy - belowOf)
                                if dB <= SNAP_DIST and dB < bestDy then
                                    bestDy, snapY, gy = dB, belowOf, oy0 - gap / 2
                                    sideY, targetY, centreX = "bottom", otherKey, ocx
                                end
                            end
                            -- Vertical center alignment (prefer the horizontal dock target on equal distance).
                            local dCy = math.abs(sy - ocy)
                            if dCy <= SNAP_DIST and (dCy < bestDy or (dCy == bestDy and otherKey == targetX)) then
                                bestDy, snapY, gy = dCy, ocy, ocy
                                sideY, targetY = nil, nil
                            end
                        end
                    end
                end
            end
            if targetX and not WouldCycle(key, targetX) then
                dock = { target = targetX, side = sideX, align = "centerY", gap = gap }
                crossCentre = centreY
            elseif targetY and not WouldCycle(key, targetY) then
                dock = { target = targetY, side = sideY, align = alignedLeft == targetY and "leftEdge" or "centerX", gap = gap }
                crossCentre = centreX
            end
        end

        -- 2. Center axes magnet (X = 0 and Y = 0 always win when very close and not edge-docked on that axis).
        if SnapOn() and not gx and math.abs(snapX) <= AXIS_DIST then snapX, gx = 0, 0 end
        if SnapOn() and not gy and math.abs(snapY) <= AXIS_DIST then snapY, gy = 0, 0 end

        -- 3. Grid snap for any axis not already locked to an axis or neighbor.
        local step = GridStep()
        if SnapOn() and step > 0 then
            if not gx then snapX = math.floor(snapX / step + 0.5) * step end
            if not gy then snapY = math.floor(snapY / step + 0.5) * step end
        end

        snapX, snapY = math.floor(snapX + 0.5), math.floor(snapY + 0.5)
        if dock and dock.align ~= "leftEdge" then
            local offset = (dock.align == "centerY" and snapY or snapX) - crossCentre
            if math.abs(offset) > 0.5 then dock.offset = offset end
        end
        return snapX, snapY, gx, gy, dock
    end

    local function EnsureGrid()
        if gridFrame then return gridFrame end
        local g = CreateFrame("Frame", "HIVECombatUnlockGrid", UIParent)
        -- Dim the scene only while editing. All samples live above HIGH and stay at full contrast.
        g:SetFrameStrata("HIGH")
        g:SetFrameLevel(1)
        g:SetAllPoints(UIParent)
        g:EnableMouse(false)
        gridLines = {}
        g.shade = Fill(g, "BACKGROUND", COLOR.inset, 0.46)
        g.shade:SetAllPoints()
        g.axisV = Fill(g, "ARTWORK", SIGNAL.now.line, 0.64)
        g.axisV:SetPoint("TOP", g, "TOP", 0, 0)
        g.axisV:SetPoint("BOTTOM", g, "BOTTOM", 0, 0)
        g.axisH = Fill(g, "ARTWORK", SIGNAL.now.line, 0.64)
        g.axisH:SetPoint("LEFT", g, "LEFT", 0, 0)
        g.axisH:SetPoint("RIGHT", g, "RIGHT", 0, 0)

        -- Alignment guide lines (sky blue, shown while dragging).
        local guideHost = CreateFrame("Frame", nil, UIParent)
        guideHost:SetFrameStrata("TOOLTIP")
        guideHost:SetAllPoints(UIParent)
        guideHost:EnableMouse(false)
        guideV = Fill(guideHost, "OVERLAY", SIGNAL.guard.line, 0.85)
        guideV:SetWidth(1); guideV:Hide()
        guideH = Fill(guideHost, "OVERLAY", SIGNAL.guard.line, 0.85)
        guideH:SetHeight(1); guideH:Hide()
        g.guideHost = guideHost

        -- Floating live coordinate badge beside the dragged frame.
        local badge = CreateFrame("Frame", nil, guideHost)
        badge:SetSize(132, 22)
        UI.Slab(badge, { alpha = 0.96 })
        badge.text = Text(badge, UI.TYPE.LABEL, COLOR.text, "", "")
        badge.text:SetPoint("CENTER", badge, "CENTER", 0, UI.FigureDrop(UI.TYPE.LABEL))
        badge:Hide()
        coordBadge = badge

        g:Hide()
        gridFrame = g
        return g
    end

    function U.DrawGrid()
        if not gridFrame then return end
        local step = GridStep()
        local uw, uh = ScreenSize()
        local used, px = 0, UI.PixelSize(gridFrame)
        local function Line(vertical, offset, alpha)
            used = used + 1
            local t = gridLines[used]
            if not t then t = Fill(gridFrame, "BORDER", COLOR.white, alpha); gridLines[used] = t end
            t:ClearAllPoints()
            Paint(t, COLOR.white, alpha)
            if vertical then
                t:SetPoint("TOP", gridFrame, "TOP", offset, 0)
                t:SetPoint("BOTTOM", gridFrame, "BOTTOM", offset, 0)
                t:SetWidth(px)
            else
                t:SetPoint("LEFT", gridFrame, "LEFT", 0, offset)
                t:SetPoint("RIGHT", gridFrame, "RIGHT", 0, offset)
                t:SetHeight(px)
            end
            t:Show()
        end
        -- Count from the centre in both directions. A fixed line budget used to cut off
        -- whole areas on ultrawide screens, most obviously below the centre on the 8 grid.
        local function Axis(vertical, extent)
            if step == 0 then return end
            local count = math.min(1024, math.floor(extent / (2 * step)))
            for i = 1, count do
                local alpha = i % 4 == 0 and 0.17 or (step == 8 and 0.045 or 0.075)
                local d = math.floor(i * step / px + 0.5) * px
                Line(vertical, d, alpha)
                Line(vertical, -d, alpha)
            end
        end
        Axis(true, uw)
        Axis(false, uh)
        for i = used + 1, #gridLines do gridLines[i]:Hide() end
        gridFrame.axisV:SetWidth(px)
        gridFrame.axisH:SetHeight(px)
        gridFrame.axisV:SetShown(step > 0)
        gridFrame.axisH:SetShown(step > 0)
        guideV:SetWidth(px)
        guideH:SetHeight(px)
        local size = Db().largeText and 15 or UI.TYPE.LABEL
        ns.SetFont(coordBadge.text, size, "")
        coordBadge.text:ClearAllPoints()
        coordBadge.text:SetPoint("CENTER", coordBadge, "CENTER", 1, UI.FigureDrop(size))
    end

    local function HideGuides()
        if guideV then guideV:Hide() end
        if guideH then guideH:Hide() end
        if coordBadge then coordBadge:Hide() end
    end

    local function ShowGuides(gx, gy, sx, sy, dock)
        if not gridFrame then return end
        local px = UI.PixelSize(gridFrame)
        if gx then
            gx = math.floor(gx / px + 0.5) * px
            guideV:ClearAllPoints()
            guideV:SetPoint("TOP", gridFrame.guideHost, "TOP", gx, 0)
            guideV:SetPoint("BOTTOM", gridFrame.guideHost, "BOTTOM", gx, 0)
            Paint(guideV, gx == 0 and SIGNAL.now.line or SIGNAL.guard.line, 0.90)
            guideV:Show()
        else
            guideV:Hide()
        end
        if gy then
            gy = math.floor(gy / px + 0.5) * px
            guideH:ClearAllPoints()
            guideH:SetPoint("LEFT", gridFrame.guideHost, "LEFT", 0, gy)
            guideH:SetPoint("RIGHT", gridFrame.guideHost, "RIGHT", 0, gy)
            Paint(guideH, gy == 0 and SIGNAL.now.line or SIGNAL.guard.line, 0.90)
            guideH:Show()
        else
            guideH:Hide()
        end
        if coordBadge then
            if dock and dock.target then
                local tItem = U.items[dock.target]
                coordBadge.text:SetText(tostring(tItem and tItem.label or dock.target))
                Tint(coordBadge.text, SIGNAL.guard.text)
                local bw = math.max(88, math.ceil(StrW(coordBadge.text)) + 16)
                coordBadge:SetSize(bw, 22)
                coordBadge:ClearAllPoints()
                coordBadge:SetPoint("CENTER", gridFrame.guideHost, "CENTER", sx, sy - 30)
                coordBadge:Show()
            else
                coordBadge:Hide()
            end
        end
    end

    local function ApplyScaleStep(item, delta)
        if not (item and item.scaleKey and ns.db) then return end
        local cur = tonumber(ns.db[item.scaleKey]) or 1
        local nextVal = math.floor(math.max(0.5, math.min(2.0, cur + delta)) * 20 + 0.5) / 20
        if ns.Specs and ns.Specs.SetHUDScale then ns.Specs.SetHUDScale(item.scaleKey, nextVal) else ns.SetOption(item.scaleKey, nextVal) end
        if ns.PlaceAnchor then pcall(ns.PlaceAnchor) end
        if ns.Specs and ns.Specs.OnOption then pcall(ns.Specs.OnOption, item.scaleKey) end
        if ns.Twist and ns.Twist.Apply then pcall(ns.Twist.Apply) end
        if ns.Hammer and ns.Hammer.Update then pcall(ns.Hammer.Update) end
        if ns.MeleeRange and ns.MeleeRange.Place then pcall(ns.MeleeRange.Place) end
        if ns.Reminders and ns.Reminders.Refresh then pcall(ns.Reminders.Refresh) end
        if ns.OptionsChanged then pcall(ns.OptionsChanged) end
        U.ReflowDocks()
        U.RefreshToolbar()
    end

    -- A docked bar grows away from the adjacent edge. Keep its assigned
    -- gap and cross-axis offset instead of fitting around the old centre.
    function U.DockRoom(key, w, h)
        local d = Magnet(key)
        if not (d and ns.Specs) then return end
        local on = ns.Specs.DockedFrame(d.target)
        local item = on and DockItem(on)
        local x0, y0, x1, y1 = ItemRect(item)
        if not x0 then return end
        local gap, offset = tonumber(d.gap) or DockGap(), tonumber(d.offset) or 0
        local midX, midY = Middle(item, x0, y0, x1, y1)
        local width, height
        if d.side == "left" or d.side == "right" then
            width = w / 2 + (d.side == "left" and x0 or -x1) - gap
            height = h - math.abs(2 * midY + 2 * offset)
        else
            width = d.align == "leftEdge" and (w / 2 - x0) or (w - math.abs(2 * midX + 2 * offset))
            height = h / 2 + (d.side == "bottom" and y0 or -y1) - gap
        end
        if width > 8 and height > 8 then return width - 8, height - 8 end
    end

    -- Where the middle of a docked frame stands beside another one (on) and its rect. left, right, up, down: how far it reaches from
    -- there itself.
    local function Beside(d, on, x0, y0, x1, y1, left, right, up, down)
        local gap, offset = tonumber(d.gap) or DockGap(), tonumber(d.offset) or 0
        local x, y = Middle(on, x0, y0, x1, y1)
        x, y = x + offset, y + offset
        if d.side == "right" then x = x1 + gap + left
        elseif d.side == "left" then x = x0 - gap - right
        else
            if d.align == "leftEdge" then x = x0 + left end
            y = d.side == "top" and y1 + gap + down or y0 - gap - up
        end
        return x, y
    end
    -- How far it reaches from its middle: left, right, up and down, and how far down with the lines under it.
    local function Extent(item)
        local w, h
        if item and item.getSize then w, h = item.getSize() elseif item then
            local x0, y0, x1, y1 = ItemRect(item)
            if x0 then w, h = x1 - x0, y1 - y0 end
        end
        if not (PlainNum(w) and PlainNum(h)) then return end
        local left, right = DockWidths(item, w, true)
        local up, down = DockHeights(item, h, true)
        return left, right, up, down, down + (item.foot and item.foot() or 0)
    end
    -- What hangs on a frame now, by the names in db.anchorDocks: the frame it hangs on and its own (S.DockedFrame), one after the other.
    local function Hanging(name, seen)
        local docks, S, out = Db().anchorDocks, ns.Specs, {}
        if not S then return out end
        for child, d in pairs(type(docks) == "table" and docks or {}) do
            if type(d) == "table" and type(d.target) == "string" and not seen[child] and S.DockName(d.target) == name then
                local on, key = S.DockedFrame(d.target), S.DockedFrame(child, d.tile)
                if on and key then
                    seen[child] = true
                    out[#out + 1] = { name = child, dock = d, on = DockItem(on), item = DockItem(key) }
                end
            end
        end
        return out
    end
    -- How far a frame reaches from its middle with all that hangs on it. l, r, t, b: itself. fits: it needs its middle there alone
    -- (Specs.lua, S.FitsItself). A class's place has several tiles, one under the other: something hangs on one of them, and where one
    -- of them hangs on something the others come along.
    function U.Reach(name, l, r, t, b, fits, seen)
        local toL, toR, toT, toB = l, r, t, b
        if fits then toL, toR, toT, toB = 0, 0, 0, 0 end
        if next(Db().anchorDocks or {}) == nil or not ns.Specs then return toL, toR, toT, toB end
        seen = seen or { [name] = true }
        local S, class = ns.Specs, ns.Specs.DockClass(name)
        for _, child in ipairs(Hanging(name, seen)) do
            local left, right, up, half, down = Extent(child.item)
            if left then
                local x0, y0, x1, y1 = -l, -b, r, t
                if class then x0, y0, x1, y1 = S.MainBox(class, child.on.key) end
                local x, y = Beside(child.dock, child.on, x0, y0, x1, y1, left, right, up, half)
                local a, own = S.anchors[child.item.key], S.DockClass(child.name)
                if a and a.Least then
                    local w, h = a.Least()
                    local atX, atY = Beside(child.dock, child.on, x0, y0, x1, y1, w / 2, w / 2, h / 2, h / 2)
                    toL, toR, toT, toB = math.max(toL, w / 2 - atX), math.max(toR, w / 2 + atX), math.max(toT, h / 2 + atY), math.max(toB, h / 2 - atY)
                elseif own then
                    local _, low, _, high = S.MainBox(own, child.item.key)
                    y = y - select(2, Middle(child.item, 0, low, 0, high))
                    x0, y0, x1, y1 = S.MainBox(own)
                    left, right, up, down = -x0, x1, y1, -y0
                end
                left, right, up, down = U.Reach(child.name, left, right, up, down, S.FitsItself(child.item.key), seen)
                toL, toR, toT, toB = math.max(toL, left - x), math.max(toR, right + x), math.max(toT, up + y), math.max(toB, down - y)
            end
        end
        return toL, toR, toT, toB
    end
    -- Puts what hangs on a frame beside it, on its side and at its gap, and what hangs on that in turn.
    local function LayTree(name, seen)
        for _, child in ipairs(Hanging(name, seen)) do
            local item = child.item
            local x0, y0, x1, y1 = ItemRect(child.on)
            if x0 and item and type(item.setScreenPos) == "function" then
                if type(item.onParentMove) == "function" then pcall(item.onParentMove) end
                local left, right, up, down = Extent(item)
                if left then
                    local x, y = Beside(child.dock, child.on, x0, y0, x1, y1, left, right, up, down)
                    pcall(item.setScreenPos, math.floor(x + 0.5), math.floor(y + 0.5), true)
                end
            end
            LayTree(child.name, seen)
        end
        -- A tile that stands beside a class's place went along with it, and what hangs on that one follows.
        if not ns.Specs then return end
        local class = ns.Specs.DockClass(name)
        for key, rel in pairs(class and ns.Specs.REL_TILES or {}) do
            if rel[1] == class and not seen[key] and not Magnet(key) then seen[key] = true; LayTree(key, seen) end
        end
    end
    -- Lays all anew that hangs together with a frame, from its head: that one makes room on the screen for the others.
    function U.PropagateDocks(key)
        local docks = Db().anchorDocks
        if not ns.Specs or type(docks) ~= "table" or not next(docks) then return end
        local name = ns.Specs.DockName(key)
        name = Head(name) or name
        ns.Specs.PlaceRoot(name)
        LayTree(name, { [name] = true })
    end

    -- A scale edit can resize several links at once, including a parent
    -- outside the placement editor. Reposition each tree from its root.
    function U.ReflowDocks()
        local docks = Db().anchorDocks
        if U._reflowing or not ns.Specs then return end
        U.docksPending = false
        if type(docks) ~= "table" or not next(docks) or U.dragging then return end
        if CombatLocked() then U.docksPending = true; return end
        U._reflowing = true
        local ok, err = pcall(function()
            -- Twice: a frame drawn smaller at the edge of the screen has its own size again only where the first pass puts it.
            for _ = 1, 2 do
                local done = {}
                for name in pairs(docks) do
                    local head = Head(name)
                    if head and not done[head] then done[head] = true; U.PropagateDocks(head) end
                end
            end
        end)
        U._reflowing = false
        if not ok and ns.NoteError then ns.NoteError("reflowDocks", err) end
    end

    local nudgeSeq = 0
    local function NudgeActive(dx, dy, stepOverride)
        if not ns.unlocked or CombatLocked() or U.dragging then return false end
        local item = Current(U.activeKey)
        if not (item and ItemVisible(item) and type(item.getScreenPos) == "function" and type(item.setScreenPos) == "function") then
            return false
        end
        local ok, sx, sy = pcall(item.getScreenPos)
        if not (ok and PlainNum(sx) and PlainNum(sy)) then return false end
        local step = stepOverride or (CtrlHeld() and 10 or 1)
        Unlink(item.key, true)
        local nx, ny = math.floor(sx + dx * step + 0.5), math.floor(sy + dy * step + 0.5)
        pcall(item.setScreenPos, nx, ny)
        U.PropagateDocks(item.key)
        U.RefreshToolbar()
        if gridFrame and not U.dragging then
            ShowGuides(nx == 0 and 0 or nil, ny == 0 and 0 or nil, nx, ny, nil)
            nudgeSeq = nudgeSeq + 1
            local seq = nudgeSeq
            if ns.After then
                ns.After(1.2, function()
                    if nudgeSeq == seq and not U.dragging then HideGuides() end
                end)
            end
        end
        return true
    end

    local ARROW_DIRS = {
        UP    = { 0, 1 },
        DOWN  = { 0, -1 },
        LEFT  = { -1, 0 },
        RIGHT = { 1, 0 },
    }
    local function SetBarKeyboard(bar, on)
        if not bar or CombatLocked() then return end
        if on then
            local okProp = bar.SetPropagateKeyboardInput ~= nil and pcall(bar.SetPropagateKeyboardInput, bar, true)
            if okProp and bar.EnableKeyboard then pcall(bar.EnableKeyboard, bar, true) end
        else
            if bar.EnableKeyboard then pcall(bar.EnableKeyboard, bar, false) end
            if bar.SetPropagateKeyboardInput then pcall(bar.SetPropagateKeyboardInput, bar, true) end
        end
    end

    local function ShowList(bar)
        local panel = bar.list
        if panel:IsShown() then panel:Hide(); return end
        local entries = {}
        for key in pairs(U.items) do
            local item = not U.linked[key] and Current(key)
            if item then entries[#entries + 1] = item end
        end
        for _, item in pairs(U.linked) do
            if ItemVisible(item) then entries[#entries + 1] = item end
        end
        table.sort(entries, function(a, b)
            if a.label == b.label then return a.key < b.key end
            return (a.label or a.key) < (b.label or b.key)
        end)
        local _, height = ScreenSize()
        local per = math.min(14, math.max(6, math.floor((height - 150) / 30)))
        local cols = math.min(2, math.max(1, math.ceil(#entries / per)))
        local rows = math.ceil(#entries / cols)
        panel:SetSize(cols * 342 + 12, rows * 30 + 12)
        for i, item in ipairs(entries) do
            local b = panel.rows[i]
            if not b then
                b = UI.Button(panel, "", 338, false, function(self) U.Select(self.key) end)
                b.label:ClearAllPoints()
                b.label:SetPoint("LEFT", b, "LEFT", 8, 0)
                b.state = Text(b, 13, COLOR.dim, "")
                b.state:SetPoint("RIGHT", b, "RIGHT", -8, 0)
                b:SetHeight(28)
                panel.rows[i] = b
            end
            local status = item.linked and L.MOVE_LINKED or (Magnet(item.key) and L.MOVE_MAGNET or L.MOVE_FREE)
            b.key = item.key
            ns.SetFont(b.label, ns.db.largeText and 15 or 14, "")
            b.label:SetText(item.label or item.key)
            b.state:SetText(status)
            if StrW(b.label) + StrW(b.state) + 32 > 338 then b.state:SetText("") end
            b:SetPrimary(item.key == U.activeKey)
            Tint(b.state, b.primaryColor or (item.linked and SIGNAL.guard.text or COLOR.dim))
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", panel, "TOPLEFT", 8 + math.floor((i - 1) / rows) * 342, -6 - (i - 1) % rows * 30)
            b:Show()
        end
        for i = #entries + 1, #panel.rows do panel.rows[i]:Hide() end
        panel:Show()
        HideTip()
    end

    function U.ResetActive()
        if not ns.unlocked or CombatLocked() or U.dragging then return false end
        local key = U.activeKey
        local item = Current(key)
        if not (item and ns.db) then return false end
        Unlink(key)
        if item.scaleKey and ns.Specs and ns.Specs.SetHUDScale then ns.Specs.SetHUDScale(item.scaleKey, ns.FreshOf(item.scaleKey)) end
        if type(item.resetPos) == "function" then
            pcall(item.resetPos)
        else
            local a = ns.Specs and ns.Specs.anchors and ns.Specs.anchors[key]
            if a then
                local mc = a.mainClass or (a.mainAllClasses and ns.PlayerClass())
                if mc then
                    local kx, ky = ns.Specs.MainKeys(mc)
                    ns.SetOption(kx, ns.FreshOf(kx))
                    ns.SetOption(ky, ns.FreshOf(ky))
                elseif a.relClass then
                    ns.SetOption(a.key .. "DX", ns.FreshOf(a.key .. "DX"))
                    ns.SetOption(a.key .. "DY", ns.FreshOf(a.key .. "DY"))
                else
                    ns.SetOption(a.key .. "X", ns.FreshOf(a.key .. "X"))
                    ns.SetOption(a.key .. "Y", ns.FreshOf(a.key .. "Y"))
                    if a.side and a.linkKey then ns.SetOption(a.linkKey, ns.FreshOf(a.linkKey)) end
                end
                local sk = a.scaleKey or "twistScale"
                ns.SetOption(sk, ns.FreshOf(sk))
                if ns.Specs.OnOption then pcall(ns.Specs.OnOption) end
            elseif item.scaleKey then
                ns.SetOption(item.scaleKey, ns.FreshOf(item.scaleKey))
            end
        end
        U.PropagateDocks(key)
        U.SyncSides()
        U.RefreshToolbar()
        UI.LayMoverTabs()
        if ns.OptionsChanged then pcall(ns.OptionsChanged) end
        return true
    end

    local function EnsureToolbar()
        if toolbar then return toolbar end
        local bar = CreateFrame("Frame", "HIVECombatUnlockBar", UIParent)
        bar:SetFrameStrata("FULLSCREEN_DIALOG")
        bar:SetSize(480, 40)
        bar:SetPoint("TOP", UIParent, "TOP", 0, -UI.ToolbarInset(UIParent:GetHeight()))
        bar:SetClampedToScreen(true)
        bar:EnableMouse(true)
        UI.Slab(bar, { alpha = 0.94, rule = true })
        UI.MakeDraggable(bar, bar, { onStop = UI.LayMoverTabs })
        bar.words = {}
        local function SmallBtn(w, label, onClick, tip, primary)
            local b = UI.Button(bar, label, w, primary, function(self, button)
                if not ns.unlocked or CombatLocked() or U.dragging then return end
                if self ~= bar.names then bar.list:Hide() end
                onClick(self, button)
            end, tip)
            b:SetSize(w, 28)
            b.label:SetWordWrap(false)
            bar.words[#bar.words + 1] = b.label
            return b
        end

        bar.names = SmallBtn(112, L.MOVE_NAMES, function() ShowList(bar) end, L.MOVE_NAMES_TIP)
        bar.list = CreateFrame("Frame", nil, bar)
        bar.list:SetPoint("TOPLEFT", bar.names, "BOTTOMLEFT", 0, -4)
        bar.list:SetFrameLevel(bar:GetFrameLevel() + 15)
        bar.list:SetClampedToScreen(true)
        bar.list:EnableMouse(true)
        bar.list.rows = {}
        UI.Slab(bar.list, { alpha = 1, rule = true })
        bar.list:Hide()
        bar.selName = Text(bar, 15, COLOR.menuOn, "")
        bar.selName:SetJustifyH("LEFT")
        bar.selName:SetWordWrap(false)
        bar.linkBtn = SmallBtn(88, L.MOVE_DETACH, U.ToggleLink, function()
            return bar.attach and L.MOVE_ATTACH_TIP or L.MOVE_DETACH_TIP
        end)
        bar.scMinus = SmallBtn(26, "-", function() ApplyScaleStep(Current(U.activeKey), -0.05) end, L.MOVE_SCALE_TIP)
        bar.scText = Text(bar, 13, COLOR.text, "100%", "")
        bar.scText:SetJustifyH("CENTER")
        bar.scText:SetWordWrap(false)
        bar.scPlus = SmallBtn(26, "+", function() ApplyScaleStep(Current(U.activeKey), 0.05) end, L.MOVE_SCALE_TIP)
        bar.words[#bar.words + 1] = bar.scText

        local function SyncGrid()
            U.DrawGrid()
            U.RefreshToolbar()
            if ns.OptionsChanged then ns.OptionsChanged() end
        end
        bar.gridBtn = SmallBtn(76, L.MOVE_GRID, function()
            local cur = GridStep()
            if cur > 0 then
                lastGridStep = cur
                ns.SetOption("unlockGrid", 0)
            else
                ns.SetOption("unlockGrid", lastGridStep > 0 and lastGridStep or 32)
            end
            SyncGrid()
        end, L.UNLOCK_GRID_TIP)
        bar.gridBtn.on = Fill(bar.gridBtn, "OVERLAY", SIGNAL.guard.line, 1)
        bar.gridBtn.on:SetHeight(2)
        bar.gridBtn.on:SetPoint("BOTTOMLEFT", bar.gridBtn, "BOTTOMLEFT", 0, 0)
        bar.gridBtn.on:SetPoint("BOTTOMRIGHT", bar.gridBtn, "BOTTOMRIGHT", 0, 0)

        bar.resetBtn = SmallBtn(72, L.MOVE_RESET, U.ResetActive, L.MOVE_RESET_TIP)
        bar.lockBtn = SmallBtn(76, L.MOVE_DONE, function()
            if ns.SetUnlocked then ns.SetUnlocked(false) end
        end, nil, true)

        bar:SetScript("OnKeyDown", function(self, key)
            if CombatLocked() then return end
            if not ns.unlocked then
                if self.SetPropagateKeyboardInput then pcall(self.SetPropagateKeyboardInput, self, true) end
                return
            end
            if KeyboardFocusActive() then
                if self.SetPropagateKeyboardInput then pcall(self.SetPropagateKeyboardInput, self, true) end
                return
            end
            if key == "ESCAPE" and self.list:IsShown() then
                self.list:Hide()
                pcall(self.SetPropagateKeyboardInput, self, false)
                return
            end
            local dir = ARROW_DIRS[key]
            if not dir then
                if self.SetPropagateKeyboardInput then pcall(self.SetPropagateKeyboardInput, self, true) end
                return
            end
            local step = CtrlHeld() and 10 or 1
            if NudgeActive(dir[1], dir[2], step) then
                if self.SetPropagateKeyboardInput then pcall(self.SetPropagateKeyboardInput, self, false) end
            elseif self.SetPropagateKeyboardInput then
                pcall(self.SetPropagateKeyboardInput, self, true)
            end
        end)

        bar.signs = { scMinus = "minus", scPlus = "plus" }
        bar:Hide()
        toolbar = bar
        return bar
    end

    function U.RefreshToolbar()
        local bar = toolbar
        if not bar or not ns.unlocked or CombatLocked() then return end
        local step, large = GridStep(), Db().largeText
        local uw, uh = ScreenSize()
        local btnH = large and 30 or 28
        local barH = large and 44 or 40
        local iconSz = large and 16 or 14
        local fontSz = large and 15 or 13
        local padX, gap, groupGap = 8, 6, 10

        for _, word in ipairs(bar.words) do ns.SetFont(word, fontSz, "") end
        ns.SetFont(bar.selName, large and 16 or 14, "")

        local item = Current(U.activeKey)
        if not item then
            local class = ns.PlayerClass()
            for _, k in ipairs(ns.Specs and ns.Specs.MAIN_TILES[class] or {}) do
                item = Current(k)
                if item then break end
            end
            if not item then item = Current("abilityCardTile") end
            if not item then
                for _, k in ipairs(U.order) do
                    item = Current(k)
                    if item then break end
                end
            end
            U.activeKey = item and item.key or nil
        end
        for chrome in pairs(movers) do
            if chrome.frame:IsShown() then chrome.RefreshTab() else chrome.hover = nil end
        end

        local key = item and item.key
        local a = key and ns.Specs and ns.Specs.anchors and ns.Specs.anchors[key]
        local side = a and a.side and not (a.noHost and a.noHost())
        local dock = item and not item.linked and Magnet(key)
        bar.attach = side and not (item.linked or dock)
        local showLink = side or dock ~= nil

        local function FitActionBtn(b, iconName, minW)
            local word = StrW(b.label)
            if word <= 0 then word = #(b.label:GetText() or "") * (large and 9 or 8) end
            -- UI.Action drops the glyph when (w - iconSz - 6 - word) / 2 < 4; +24 keeps generous air in EN & DE.
            local bw = 2 * math.ceil(math.max(minW or 0, math.ceil(word) + iconSz + 24) / 2)
            b:SetSize(bw, btnH)
            UI.Action(b, iconName, nil, iconSz)
            return bw
        end

        local x = padX
        bar.names.label:SetText(L.MOVE_NAMES)
        local wNames = FitActionBtn(bar.names, "frames", 88)
        bar.names:ClearAllPoints()
        bar.names:SetPoint("LEFT", bar, "LEFT", x, 0)
        x = x + wNames + groupGap

        bar.selName:SetWidth(0)
        bar.selName:SetText(item and (item.label or item.key) or "-")
        local selW = math.max(64, math.min(156, math.ceil(StrW(bar.selName)) + 4))
        bar.selName:SetWidth(selW)
        bar.selName:ClearAllPoints()
        bar.selName:SetPoint("LEFT", bar, "LEFT", x, 0)
        x = x + selW + groupGap

        bar.linkBtn:SetShown(showLink)
        if showLink then
            bar.linkBtn.label:SetText(bar.attach and L.MOVE_ATTACH or L.MOVE_DETACH)
            local wLink = FitActionBtn(bar.linkBtn, bar.attach and "link" or "unlink", 72)
            bar.linkBtn:ClearAllPoints()
            bar.linkBtn:SetPoint("LEFT", bar, "LEFT", x, 0)
            x = x + wLink + gap
        end

        local stepBtnW = large and 28 or 26
        local scW = large and 44 or 38
        local sc = (item and item.scaleKey and tonumber(Db()[item.scaleKey])) or 1
        bar.scText:SetText(("%d%%"):format(math.floor(sc * 100 + 0.5)))
        bar.scMinus:SetSize(stepBtnW, btnH)
        bar.scMinus:ClearAllPoints()
        bar.scMinus:SetPoint("LEFT", bar, "LEFT", x, 0)
        x = x + stepBtnW + 2
        bar.scText:SetWidth(scW)
        bar.scText:ClearAllPoints()
        bar.scText:SetPoint("LEFT", bar, "LEFT", x, 0)
        x = x + scW + 2
        bar.scPlus:SetSize(stepBtnW, btnH)
        bar.scPlus:ClearAllPoints()
        bar.scPlus:SetPoint("LEFT", bar, "LEFT", x, 0)
        x = x + stepBtnW + groupGap
        for control, name in pairs(bar.signs) do UI.Action(bar[control], name, "only", iconSz) end

        bar.gridBtn.label:SetText(L.MOVE_GRID)
        bar.gridBtn.on:SetShown(step > 0)
        local wGrid = FitActionBtn(bar.gridBtn, "grid", 60)
        bar.gridBtn:ClearAllPoints()
        bar.gridBtn:SetPoint("LEFT", bar, "LEFT", x, 0)
        x = x + wGrid + gap

        bar.resetBtn.label:SetText(L.MOVE_RESET)
        local wReset = FitActionBtn(bar.resetBtn, "restore", 64)
        bar.resetBtn:ClearAllPoints()
        bar.resetBtn:SetPoint("LEFT", bar, "LEFT", x, 0)
        x = x + wReset + gap

        bar.lockBtn.label:SetText(L.MOVE_DONE)
        local wDone = FitActionBtn(bar.lockBtn, "check", 66)
        bar.lockBtn:ClearAllPoints()
        bar.lockBtn:SetPoint("LEFT", bar, "LEFT", x, 0)
        x = x + wDone + padX

        local width = 2 * math.ceil(x / 2)
        bar:SetSize(width, barH)
        -- Reflow on a viewport change, never on a nudge or selection. The
        -- toolbar can be dragged away from the very frame being adjusted.
        if bar.screenW ~= uw or bar.screenH ~= uh then
            bar.screenW, bar.screenH = uw, uh
            bar:ClearAllPoints()
            bar:SetPoint("TOP", UIParent, "TOP", 0, -UI.ToolbarInset(uh))
        end
        bar.editorScale = uw > 0 and uw < width + 16 and math.max(0.5, (uw - 16) / width) or 1
        bar:SetScale(bar.editorScale)
    end

    function U.Select(key)
        if not key or not Current(key) then return end
        if toolbar and toolbar.list then toolbar.list:Hide() end
        U.activeKey = key
        U.RefreshToolbar()
    end

    function U.Register(spec)
        if type(spec) ~= "table" or not spec.key then return end
        if not U.items[spec.key] then U.order[#U.order + 1] = spec.key end
        U.items[spec.key] = spec
        -- Mouse-wheel live scaling and click-to-select right on the mover while unlocked!
        local m = spec.mover or spec.frame
        if m then m.hpUnlockKey = spec.key end
        if m and m.EnableMouseWheel and not rawget(m, "hpWheelHooked") then
            m.hpWheelHooked = true
            m:EnableMouseWheel(true)
            m:SetScript("OnMouseWheel", function(_, delta)
                if not ns.unlocked or CombatLocked() then return end
                U.Select(spec.key)
                ApplyScaleStep(spec, (tonumber(delta) or 0) > 0 and 0.05 or -0.05)
            end)
        end
        if m and m.HookScript and not rawget(m, "hpSelectHooked") then
            m.hpSelectHooked = true
            pcall(m.HookScript, m, "OnMouseDown", function()
                if not ns.unlocked or CombatLocked() then return end
                U.Select(spec.key)
            end)
        end
    end

    -- A linked field keeps its real parent and any Blizzard aura containers until the
    -- drop succeeds. Move a lightweight outline instead. Combat or a hidden source
    -- cancels it without committing a half-finished detach.
    local function SideHandle(a, target, chrome)
        local m
        if chrome then
            m = chrome.frame
        else
            m = CreateFrame("Frame", nil, UIParent)
            m:SetFrameStrata("DIALOG")
            m:SetFrameLevel(60)
            local function Glow()
                local _, up = ns.Specs.GlowRoom(a.h, a.h)
                return up
            end
            local function GlowSide()
                local side = ns.Specs.GlowRoom(a.h, a.h)
                return side
            end
            chrome = UI.MoverChrome(m, { label = a.label, over = Glow, under = Glow, side = GlowSide })
        end
        local proxy = CreateFrame("Frame", nil, UIParent)
        proxy:SetFrameStrata("FULLSCREEN")
        proxy:EnableMouse(false)
        Fill(proxy, "BACKGROUND", COLOR.inset, 0.86):SetAllPoints()
        Border(proxy, SIGNAL.guard.line, 1)
        proxy.name = Text(proxy, 14, SIGNAL.guard.text, a.label)
        proxy.name:SetPoint("BOTTOM", proxy, "TOP", 0, 4)
        proxy:Hide()
        local h = { mover = m, chrome = chrome, target = target, proxy = proxy }
        chrome.linked = true
        m:SetScript("OnMouseDown", function()
            if ns.unlocked and not CombatLocked() then U.Select(a.key) end
        end)
        m:EnableMouseWheel(true)
        m:SetScript("OnMouseWheel", function(_, delta)
            if not ns.unlocked or CombatLocked() or U.dragging then return end
            U.Select(a.key)
            ApplyScaleStep(Current(a.key), delta > 0 and 0.05 or -0.05)
        end)
        UI.MakeDraggable(m, proxy, {
            guard = function()
                if not ns.unlocked or not U.linked[a.key] or U.dragging then return false end
                local x, y = SidePosition(a)
                if not (PlainNum(x) and PlainNum(y)) then return false end
                local s = ns.Specs.AnchorScale(a)
                proxy:SetSize(a.w * s, a.h * s)
                proxy:ClearAllPoints()
                proxy:SetPoint("CENTER", UIParent, "CENTER", x, y)
                return true
            end,
            onStart = function()
                proxy:Show()
                U.BeginDrag(a.key, proxy)
            end,
            onCancel = function()
                U.EndDrag(true)
                proxy:Hide()
            end,
            onStop = function()
                local cancelled = not ns.unlocked or CombatLocked() or not U.linked[a.key]
                local x, y, dock = U.EndDrag(cancelled)
                proxy:Hide()
                if not cancelled and x and y then ChangeLink(a, false, x, y, dock) end
            end,
        })
        return h
    end

    local function ShowSide(a, target, chrome, secondary)
        local cache = a.handles
        if not cache then cache = {}; a.handles = cache end
        local h = cache[target]
        if not h then
            h = SideHandle(a, target, chrome)
            cache[target] = h
        end
        if not chrome then
            h.mover:SetScale(ns.Specs.AnchorScale(a))
            h.mover:ClearAllPoints()
            h.mover:SetAllPoints(target)
        end
        h.mover:Show()
        h.mover:EnableMouse(true)
        h.chrome.secondary = secondary
        h.chrome.key = a.key
        return h
    end

    function U.SyncSides()
        local S = ns.Specs
        if not S or CombatLocked() or not ns.unlocked then return end
        for _, a in ipairs(S.sideAnchors) do
            local first, second
            U.linked[a.key] = nil
            if a.sideTarget and ns.ClassDisplaysOn() and S.Active(a.module)
                and S.SideDockMode(a) ~= "free" and a.sideWanted() and not (a.noHost and a.noHost())
                and MoverVisible(a.sideTarget) then
                first = ShowSide(a, a.sideTarget, a.sideChrome, false)
                if a.sideSecond then second = ShowSide(a, a.sideSecond, nil, true) end
                -- Keep a stable handler for a visible group, even when the holy sample changes width.
                if not a.linkedItem then
                    a.linkedItem = {
                        linked = true, key = a.key, label = a.label, scaleKey = "twistScale",
                        getScreenPos = function() return SidePosition(a) end,
                        setScreenPos = function(x, y) return ChangeLink(a, false, x, y) end,
                    }
                end
                a.linkedItem.frame, a.linkedItem.mover = a.sideTarget, first.mover
                U.linked[a.key] = a.linkedItem
            end
            if a.handles then
                for _, h in pairs(a.handles) do
                    if h ~= first and h ~= second then h.mover:Hide() end
                end
            end
        end
        U.RefreshToolbar()
        UI.LayMoverTabs()
    end

    local dragDriver
    function U.BeginDrag(key, proxy)
        if CombatLocked() or not ns.unlocked then return end
        local item = Current(key)
        if not item then return end
        U.Select(key)
        U.dragging = { key = key, item = proxy and { frame = proxy } or item, proxy = proxy }
        EnsureGrid()
        if not dragDriver then
            dragDriver = CreateFrame("Frame")
            dragDriver:Hide()
            dragDriver:SetScript("OnUpdate", function()
                local d = U.dragging
                if not d or CombatLocked() then U.EndDrag(true); return end
                local x0, y0, x1, y1 = ItemRect(d.item, true)
                if not x0 then return end
                local cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
                local sx, sy, gx, gy, dock = U.ComputeSnap(d.key, cx, cy, x1 - x0, y1 - y0)
                d.sx, d.sy, d.dock = sx, sy, dock
                ShowGuides(gx, gy, sx, sy, dock)
            end)
        end
        dragDriver:Show()
    end

    function U.EndDrag(cancel)
        local d = U.dragging
        U.dragging = nil
        if dragDriver then dragDriver:Hide() end
        HideGuides()
        if cancel or not d or CombatLocked() then return nil, nil, nil end
        local x0, y0, x1, y1 = ItemRect(d.item, true)
        local sx, sy, dock = d.sx, d.sy, d.dock
        if x0 then
            local gx, gy
            sx, sy, gx, gy, dock = U.ComputeSnap(d.key, (x0 + x1) / 2, (y0 + y1) / 2, x1 - x0, y1 - y0)
            local _ = gx or gy
        end
        if ns.db and not d.proxy and sx and sy then
            SaveDock(d.key, DockOn() and dock or nil)
        end
        U.RefreshToolbar()
        return sx, sy, dock
    end

    function U.RestoreKeyboard()
        if not ns.unlocked and toolbar then SetBarKeyboard(toolbar, false) end
    end

    local function ReflowEditor()
        if not ns.unlocked or CombatLocked() or U.dragging then return end
        U.DrawGrid()
        U.RefreshToolbar()
        UI.LayMoverTabs()
    end

    function U.SetUnlocked(on)
        if on and CombatLocked() then return end
        if on then
            local g = EnsureGrid()
            U.DrawGrid()
            g:Show()
            local bar = EnsureToolbar()
            if not bar:IsShown() then bar.screenW, bar.screenH = nil, nil end
            bar:Show()
            U.SyncSides()
            SetBarKeyboard(bar, true)
            UI.WatchScale(ReflowEditor)
            -- GetLeft/GetBottom on a newly shown sample can arrive a frame late.
            if ns.After then ns.After(0, UI.LayMoverTabs) end
        else
            U.EndDrag(true)
            for k, item in pairs(U.linked) do
                local a = ns.Specs and ns.Specs.anchors and ns.Specs.anchors[k]
                if a and a.handles then
                    for _, h in pairs(a.handles) do h.mover:Hide() end
                else
                    item.mover:Hide()
                end
                U.linked[k] = nil
            end
            if gridFrame then gridFrame:Hide() end
            if toolbar then
                SetBarKeyboard(toolbar, false)
                toolbar.list:Hide()
                toolbar:Hide()
            end
        end
    end
end

local function RefreshMenuFonts()
    UI.RefreshActions()
    if ns.unlocked and not CombatLocked() then
        UI.LayMoverTabs()
        UI.Unlock.RefreshToolbar()
    end
end
if ns.WatchBodyFonts then ns.WatchBodyFonts(RefreshMenuFonts) end
