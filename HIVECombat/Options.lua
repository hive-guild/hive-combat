-- Options.lua: the settings window, and its entry under Options > AddOns.
--
-- An own window, built from plain textures: no Blizzard template in it. It is laid out as HIVE Guild
-- Tools': the modules in the menu on the left, on the right a page's title with its switch
-- and its tabs, the very frames a fight shows, and the settings in boxes in two columns. A page says what
-- there is to set and nothing about itself; what a name cannot say stands in a row's tooltip. The entry
-- under Options > AddOns only opens this window: the settings are kept in one place.
local _, ns = ...
if ns.legacyPresent or not ns.UI or not ns.Modules then return end -- The client may still have the older TOC cached.
local L = ns.L
do
    local isDE = _G.GetLocale and _G.GetLocale() == "deDE"
    if not L.SEC_SHAMAN_TABS then L.SEC_SHAMAN_TABS = isDE and "Totems & Waffe" or "Totems & Weapon" end
    if not L.PLATE_GAP then L.PLATE_GAP = isDE and "Abstand" or "Gap" end
end

local UI = ns.UI
local COLOR = UI.COLOR
local Paint, Fill, Tint = UI.Paint, UI.Fill, UI.Tint
local SpellIcon, PaintBorder = UI.SpellIcon, UI.PaintBorder
local ShowTip, HideTip, ClassColor = UI.ShowTip, UI.HideTip, UI.ClassColor

local OpenPage                          -- forward declaration for BuildPageHead sub-tab lookup and OnHide
local PAGES                             -- forward declaration for BuildPageHead sub-tab lookup
local opened = {}                       -- by page: what is read anew as it opens
local globalWidgets = {}

-- A page owns all its controls, including non-frame refreshers (talent notes).
-- Controls outside pages, like the power switch, follow the window instead.
local function TrackWidget(widget, parent)
    local owner = parent or widget
    while owner do
        local list = rawget(owner, "optionWidgets")
        if list then
            list[#list + 1] = widget
            return
        end
        owner = owner.GetParent and owner:GetParent()
    end
    globalWidgets[#globalWidgets + 1] = widget
end
-- Bundled window/scale/UI substates so top-level locals and BuildWindow upvalues stay well under Lua 5.1 limits.
local winCtx = {
    window = nil,
    pageHead = nil,
    stage = nil,
    list = nil,
    catcher = nil,
    nav = nil,       -- the sidebar
    pages = nil,     -- only visited or searched pages, keyed by their index in PAGES
    shownPage = nil, -- index of the open page
    guideView = nil, -- the class guide's page, once built (BuildNav)
    scale = 1,       -- of the window and the list its pickers open
    PX = 1,          -- one screen pixel in the window's units: every hairline is this thick at any scale
    scaleTracked = { borders = {}, h = {}, v = {}, v2 = {}, keys = {}, bars = {} },
}

-- ---------------------------------------------------------------------------------------------
-- The windows' kit: one set of type sizes and faces (Media.lua, MENU), one hover, one button height. Shared with
-- Intro.lua and CheckWindow.lua (ns.WinKit); built on UI.lua's pieces, whose own sizes it sets to the windows'.
-- Every measure is even, so that at any integer UI.WindowScale every edge lands on a whole pixel.
-- ---------------------------------------------------------------------------------------------
local WIN = {
    W = 992, H = 688, PAD = 20, NAV_W = 216, PAGE_W = 736,   -- the page: W - NAV_W - 2 PAD; its scrollbar in the pad
    HEADER_H = 52, HEAD_H = 44, STAGE_H = 120, FOOTER_H = 44,
    STAGE_TOP = 4, STAGE_PAD = 12, STAGE_SCALE = 1.0, STACK_H = 136,
    -- A class's own page: the fight with its card in it, the card's words under it and what the chosen one means.
    SCENE_H = 148, SCENE_FOOT = 12, SCENE_PLATE = 34, SCENE_X = 15, CHIP_H = 26, WORDS_H = 54,
    NAV_ROW_H = 32, NAV_CAPTION_H = 26, NAV_GAP = 8, NAV_X = 18, NAV_ICON = 20, NAV_TEXT_X = 48, TAB_H = 28,
    ROW_H = 36, HINT_H = 52, SECTION_H = 22, AFTER_FIGHT = 0.5, GAP = 12,
    BOX_RADIUS = 6, BOX_GAP = 16, BOX_PAD = 4, BOX_BELOW = 12,               -- between the columns, round a box's rows, under a box
    SINGLE_W = 528,
    AT_W = 84, SEAL_PICKER_W = 228, SLIDER_W = 120, VALUE_W = 48, PICKER_W = 168, MEDIA_W = 280,
    PLATE_H = 20, LIST_ROWS = 10, LIST_ROW_H = 30, SCROLL_STEP = 48,
    TITLE = 22, PAGE_TITLE = 30, SECTION = 13, ROW = 14, HINT = 12, NAV = 14, META = 12, BUTTON = 13,
    BODY = 13, CLOSE = 22, BTN_H = 28, HOVER = 0.05, ALPHA = 1, INACTIVE = 0.95, MIN = 12,
    RESET_W = 180,   -- the footer's reset, as wide armed as at rest (no jump to the left)
    SEG_INSET = 3,   -- the chosen option's ground, inside the frame around them all
    SEG_PAD = 20,    -- a choice's option: its word and 10 on either side at least (Segments' Fit)
    BTN_PAD = 12,    -- a button: its word and 12 on either side at least (WK.Button, WK.Ghost)
    -- (In this table, not as locals of their own: the main chunk stays within Lua 5.1's slots.)
    SUB_GROUPS = {
        { key = "class", name = L.MOD_SPEC, tabs = {} },
        { key = "feed", name = L.MOD_PROC,
            tabs = { { "messages", L.TAB_CARDS }, { "itemProcs", L.MOD_DAMAGE } } },
        { key = "pullTools", name = L.MOD_PULL_TOOLS, navKey = "pullLight", tabTitle = true,
            tabs = { { "pull", L.MOD_PULL }, { "pullOpener", L.MOD_PRECAST } } },
        { key = "layout", name = L.V1_LAYOUT,
            tabs = { { "scale", L.TAB_SCALE }, { "placement", L.TAB_POSITION }, { "look", L.TAB_STYLE },
                { "share", L.TAB_SHARE } } },
    },
    SUB_OF = {},
    LAST_SUB = {},
    FACE = { TITLE = "title", PAGE_TITLE = "title", SECTION = "caps", BUTTON = "strong", NAV = "strong" },   -- every other role: "body"
}
for _, sg in ipairs(WIN.SUB_GROUPS) do
    for _, tab in ipairs(sg.tabs) do WIN.SUB_OF[tab[1]] = sg end
end
-- The kit's pieces live in ns.WinKit (one local here: the main chunk stays under Lua 5.1's 200 locals).
local WK = { WIN = WIN, typefaces = {}, buttons = {}, labels = {} }
ns.WinKit = WK
-- The menu's text size is its own (V1_TEXT_SIZE). References stay on the existing frames, so changing
-- it never rebuilds a window or its input handlers.
WK.typeSizes = {
    TITLE = { 22, 24 }, PAGE_TITLE = { 30, 32 }, SECTION = { 14, 15 },
    ROW = { 14, 15 }, HINT = { 12, 14 }, NAV = { 14, 15 }, META = { 12, 14 },
    BUTTON = { 13, 15 }, BODY = { 13, 15 },
    BTN_H = { 28, 32 }, ROW_H = { 36, 40 }, HINT_H = { 52, 60 }, TAB_H = { 28, 32 },
}
function WK.Track(fs, role)
    if type(role) == "string" then WK.typefaces[fs] = role end
    return fs
end
function WK.Font(fs, role) ns.SetBodyFont(fs, WIN[role] or role, "", WIN.FACE[role]) end
local function Text(parent, role, color, text)
    local fs = WK.Track(parent:CreateFontString(nil, "OVERLAY"), role)
    WK.Font(fs, role)
    Tint(fs, color)
    fs:SetText(text or "")
    return fs
end
WK.Text = Text
function WK.FitButton(button)
    local original = WK.buttons[button]
    if not original then return end
    local word = UI.TextWidth(button.label) or 0
    local width = word + 8 > original and word + 2 * WIN.BTN_PAD or original
    button:SetSize(4 * math.ceil(width / 4), WIN.BTN_H)
end
function WK.SyncType()
    local level = ns.db and ns.db.largeText and 2 or 1
    if WK.level == level then return false end
    WK.level = level
    for name, sizes in pairs(WK.typeSizes) do WIN[name] = sizes[level] end
    for fs, role in pairs(WK.typefaces) do WK.Font(fs, role) end
    for button in pairs(WK.buttons) do WK.FitButton(button) end
    if ns.CheckWindow and ns.CheckWindow.RefreshFont then ns.CheckWindow.RefreshFont() end
    if WK.FitAddOns then WK.FitAddOns() end
    UI.RefreshActions()
    return true
end
do
    -- A text that may run over several lines.
    function WK.Body(parent, role, color, text)
        local fs = Text(parent, role, color, text)
        fs:SetSpacing(2) -- WK.TextHeight already reserves two pixels per line
        return fs
    end
    -- Snap ordinary window buttons to the next four units (146 becomes 148).
    -- A word that would be cut short in the button asked for widens it (German "Entsperren" in 96,
    -- "Tasten belegen" in 116): to the word and 12 on either side, measured once as the button is made. A button
    -- whose word fits with 4 beside it keeps its width.
    local function SizeButton(b)
        if b.label then WK.Font(WK.Track(b.label, "BUTTON"), "BUTTON") end
        local okW, w = pcall(b.GetWidth, b)
        if okW and type(w) == "number" and w > 0 then
            if b.label then WK.buttons[b] = w end
            local word = b.label and UI.TextWidth(b.label)
            if ns.Plain(word) and type(word) == "number" and word + 8 > w then w = word + 2 * WIN.BTN_PAD end
            if w % 4 ~= 0 then w = 4 * math.ceil(w / 4) end
            b:SetSize(w, WIN.BTN_H)
        else
            b:SetHeight(WIN.BTN_H)
        end
        return b
    end
    local symbol = { ["<"] = "left", [">"] = "right", ["+"] = "plus", ["-"] = "minus", ["×"] = "close", x = "close" }
    function WK.Button(parent, text, width, primary, onClick, tip, px)
        local b = SizeButton(UI.Button(parent, text, width, primary, onClick, tip, px))
        if symbol[text] then UI.Action(b, symbol[text], "only", 16) end
        return b
    end
    function WK.Ghost(parent, text, width, onClick, tip, px)
        return SizeButton(UI.GhostButton(parent, text, width, onClick, tip, px))
    end
    -- Dense lists own their row pitch. Keep the text preference live without
    -- rescaling a nested button to the size of a page action on a font switch.
    function WK.Compact(b, width, height, ghost)
        WK.buttons[b] = nil
        if b.label then
            WK.Font(WK.Track(b.label, "META"), "META")
            b.label:SetWordWrap(false)
        end
        b:SetSize(width, height)
        if ghost and b.SetGhost then b:SetGhost(true) end
        return b
    end
    -- The × of a window's head: the glyph 20, the one hover of the windows.
    function WK.Close(header, pad, onClick)
        local close = UI.CloseButton(header, pad, onClick)
        ns.SetBodyFont(close.label, WIN.CLOSE, "")
        close:SetScript("OnEnter", function(self)
            Paint(self.hover, COLOR.menuHover, WIN.HOVER)
            Tint(self.label, COLOR.lit)
            UI.ControlTint(self, COLOR.lit)
        end)
        return close
    end
    -- The head's lockup (UI.BrandHead); the version and a context beside it.
    function WK.Brand(header, opts)
        opts = opts or {}
        local anchor = UI.BrandHead(header, { pad = opts.pad })
        if opts.context then
            header.context = Text(header, "META", COLOR.dim, opts.context)
            header.context:SetPoint("LEFT", anchor, "RIGHT", 16, 0)
        end
        return anchor
    end
    -- A window's icon (one rule for every window, as the Intro's): the game's icon, crop .08, in a 1-px key line.
    function WK.FitKey(icon, px)
        local key = icon and rawget(icon, "hpKey")
        if not key then return end
        key:ClearAllPoints()
        key:SetPoint("TOPLEFT", icon, "TOPLEFT", -px, px)
        key:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", px, -px)
    end
    function WK.KeyLine(parent, icon, px)
        if not icon then return nil end
        icon.hpKey = Fill(parent, "BORDER", COLOR.key or { 0, 0, 0 }, 1)
        WK.FitKey(icon, px)
        return icon
    end
end
local Body = WK.Body

local function Border(parent, color, px, layer, alpha)
    local e = UI.Border(parent, color, px or winCtx.PX, layer, alpha)
    winCtx.scaleTracked.borders[#winCtx.scaleTracked.borders + 1] = e
    return e
end
local function Button(parent, text, width, primary, onClick, tip)
    local b = WK.Button(parent, text, width, primary, onClick, tip, winCtx.PX)
    if b.edges then winCtx.scaleTracked.borders[#winCtx.scaleTracked.borders + 1] = b.edges end
    return b
end
local function GhostButton(parent, text, width, onClick, tip)
    local b = WK.Ghost(parent, text, width, onClick, tip, winCtx.PX)
    if b.edges then winCtx.scaleTracked.borders[#winCtx.scaleTracked.borders + 1] = b.edges end
    return b
end
-- A window icon with its key line, kept one screen pixel wide at any scale.
function WK.FramedIcon(parent, spellID, size)
    local icon = WK.KeyLine(parent, SpellIcon(parent, spellID, size), winCtx.PX)
    if icon then
        winCtx.scaleTracked.keys[#winCtx.scaleTracked.keys + 1] = icon
    end
    return icon
end
-- Use the same artwork for a tab and its page, including the hand-drawn pull light.
function WK.PageIcon(parent, page, size, fallback)
    if page.drawIcon then
        local ok, drawn = pcall(page.drawIcon, parent, size)
        if ok and drawn then return drawn end
    end
    return WK.FramedIcon(parent, page.icon or fallback, size)
end
-- A bar two units wide in whole pixels (the sidebar's mark, the class guide's stripes).
function WK.BarWidth(frame) return UI.WholePixels(frame or winCtx.window, 3) or 3 end

local function Toggle(parent, get, set)
    local t = CreateFrame("Button", nil, parent)
    -- Include the padding in the hit target without enlarging the mark.
    t:SetSize(32, 28)
    t.track = UI.Shape(t, "BACKGROUND", UI.SHAPE.switch)
    t.track:SetSize(32, 18)
    t.track:SetPoint("CENTER")
    t.knob = UI.Shape(t, "ARTWORK", UI.SHAPE.circle)
    t.knob:SetSize(14, 14)
    local hovered = false
    function t:Refresh()
        UI.PaintSwitch(self, get() == true, hovered)
    end
    function t:Flip()
        set(get() ~= true)
        self:Refresh()
    end
    t:SetScript("OnEnter", function(self) hovered = true; self:Refresh() end)
    t:SetScript("OnLeave", function(self) hovered = false; self:Refresh() end)
    t:SetScript("OnClick", t.Flip)
    TrackWidget(t)
    return t
end

-- choices: { { value, label }, ... }; the chosen one is underlined. Every option is as wide as its word and
-- SEG_PAD, at least width / n where a width is given (the counts 1, 2, 3 stand under each other).
local function Segments(parent, width, choices, get, set)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize(width, WIN.BTN_H)
    s.least = #choices[1][2] <= 2 and math.floor(width / #choices) or 0
    s.bg = Fill(s, "BACKGROUND", COLOR.inset, 0.8)
    s.bg:SetAllPoints()
    s.buttons = {}
    local n = #choices
    local base = math.floor(width / n)
    local extra = width - base * n
    local x = 0
    for i = 1, n do
        local each = base + (i <= extra and 1 or 0)
        local b = CreateFrame("Button", nil, s)
        b:SetSize(each, WIN.BTN_H)
        b:SetPoint("LEFT", s, "LEFT", x, 0)
        b.value = choices[i][1]
        b.fill = Fill(b, "ARTWORK", COLOR.selected, 0)
        -- One frame around them all; the chosen one stands free in it, as in HIVE Guild Tools.
        b.fill:SetPoint("TOPLEFT", WIN.SEG_INSET, -WIN.SEG_INSET)
        b.fill:SetPoint("BOTTOMRIGHT", -WIN.SEG_INSET, WIN.SEG_INSET)
        b.label = Text(b, "BUTTON", COLOR.dim, choices[i][2])
        b.label:SetAllPoints(b)
        b.label:SetJustifyH("CENTER")
        b.label:SetJustifyV("MIDDLE")
        b.label:SetWordWrap(false)
        UI.SetupChoice(b)
        b:SetScript("OnClick", function(self)
            set(self.value)
            s:Refresh()
        end)
        s.buttons[i] = b
        x = x + each
    end
    -- Measured again as the settings are read (a font may stand only after the window was built).
    function s:Fit()
        local words = {}
        for i = 1, n do
            local w = UI.TextWidth(self.buttons[i].label)
            words[i] = math.max(self.least, 2 * math.ceil((w + WIN.SEG_PAD) / 2))
        end
        local sig = WIN.BTN_H .. ":" .. table.concat(words, ",")
        if sig == self.fitted then return end
        self.fitted = sig
        local at = 0
        for i = 1, n do
            local b = self.buttons[i]
            b:SetSize(words[i], WIN.BTN_H)
            b:ClearAllPoints()
            b:SetPoint("LEFT", self, "LEFT", at, 0)
            at = at + words[i]
        end
        self:SetSize(at, WIN.BTN_H)
    end
    function s:Refresh()
        self:Fit()
        local value = get()
        for i = 1, #self.buttons do
            local b = self.buttons[i]
            UI.PaintChoice(b, b.value == value)
        end
    end
    TrackWidget(s)
    return s
end
WK.Segments = Segments

-- A slim track with its filled part in the accent colour; the value stands to its right. A range
-- around zero fills from the middle, so an offset of nothing shows as nothing. Right-click resets
-- to defaultValue when provided.
local function Slider(parent, min, max, step, format, get, set, defaultValue)
    local s = CreateFrame("Slider", nil, parent)
    s:SetSize(WIN.SLIDER_W, 28)
    s:SetOrientation("HORIZONTAL")
    s:SetMinMaxValues(min, max)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    local track = Fill(s, "BACKGROUND", COLOR.edge2)
    track:SetHeight(2)
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    local thumb = UI.Shape(s, "OVERLAY", UI.SHAPE.circle)
    thumb:SetSize(14, 14)
    s:SetThumbTexture(thumb)
    local fill = Fill(s, "ARTWORK", COLOR.menuOn)
    fill:SetHeight(2)
    local centered = min < 0
    local negative
    local function PaintFill(v)
        local left = centered and v < 0
        if left == negative then return end
        negative = left
        fill:ClearAllPoints()
        if not centered then
            fill:SetPoint("LEFT", track, "LEFT")
            fill:SetPoint("RIGHT", thumb, "CENTER")
        elseif v >= 0 then
            fill:SetPoint("LEFT", track, "CENTER")
            fill:SetPoint("RIGHT", thumb, "CENTER")
        else
            fill:SetPoint("LEFT", thumb, "CENTER")
            fill:SetPoint("RIGHT", track, "CENTER")
        end
    end
    s.value = Text(parent, "BUTTON", COLOR.text)
    s.value:SetJustifyH("RIGHT")
    s.value:SetWidth(WIN.VALUE_W)
    local function Snap(v)
        v = math.floor(v / step + 0.5) * step
        return math.floor(v * 100 + 0.5) / 100
    end
    local refreshing = false
    s:SetScript("OnValueChanged", function(self, v)
        if refreshing then return end
        if rawget(self, "example") then WK.SelectExample(self, true) end
        v = Snap(v)
        self.value:SetText(format(v))
        PaintFill(v)
        set(v)
    end)
    local function Highlight(self, hover)
        self.hovered = hover
        local selected = rawget(self, "selected")
        local color = hover and COLOR.menuOn or COLOR.white
        thumb:SetVertexColor(color[1], color[2], color[3])
        Paint(fill, hover and COLOR.white or COLOR.menuOn)
        fill:SetHeight(selected and 4 or 2)
    end
    s:SetScript("OnEnter", function(self) Highlight(self, true) end)
    s:SetScript("OnLeave", function(self) Highlight(self, false) end)
    if rawget(parent, "stageExample") then
        s.example = parent.stageExample
        -- The row whose sample stands on the stage has a ground of its own.
        function s:Mark(selected)
            self.selected = selected
            if selected and not rawget(self, "ground") then
                self.ground = Fill(parent, "BORDER", COLOR.menuRaised)
                self.ground:SetPoint("TOPLEFT", 0, -2)
                self.ground:SetPoint("BOTTOMRIGHT", 0, 2)
            end
            if rawget(self, "ground") then self.ground:SetShown(selected) end
            Highlight(self, rawget(self, "hovered"))
        end
        s:SetScript("OnMouseDown", function(self) WK.SelectExample(self) end)
        parent:SetScript("OnClick", function(self) WK.SelectExample(self.slider) end)
    end
    if type(defaultValue) == "number" then
        s:EnableMouse(true)
        s:SetScript("OnMouseUp", function(self, btn)
            if btn == "RightButton" then
                self:SetValue(math.max(min, math.min(max, Snap(defaultValue))))
            end
        end)
    end
    -- Keep the mouse wheel for scrolling the options page: never hijack scroll over sliders.
    s:EnableMouseWheel(false)
    function s:Refresh()
        local value = get()
        refreshing = true
        self:SetValue(value)
        refreshing = false
        self.value:SetText(format(value))
        PaintFill(value)
    end
    TrackWidget(s)
    return s
end

-- Every picker, including the preview phases, uses the same open/closed cue.
local function Chevron(parent)
    local c = CreateFrame("Frame", nil, parent)
    function c:SetUp(up)
        self.up = up == true
        self:SetSize(14, 14)
        local icon = UI.Control(self, self.up and "up" or "down", 14, nil, self.up and COLOR.menuOn or COLOR.dim, winCtx.PX)
        if not icon and not rawget(self, "fallback") then
            self.fallback = UI.Text(self, 13, COLOR.dim)
            self.fallback:SetPoint("CENTER")
        end
        if rawget(self, "fallback") then
            self.fallback:SetShown(not icon)
            self.fallback:SetText(self.up and "^" or "v")
        end
    end
    c:SetUp(false)
    winCtx.scaleTracked.chevrons = winCtx.scaleTracked.chevrons or {}
    winCtx.scaleTracked.chevrons[#winCtx.scaleTracked.chevrons + 1] = c
    return c
end

-- The list a picker opens: every entry, grouped by where it comes from, scrolled by the wheel or bar.
-- It stays open while entries are tried; a click anywhere else or ESC closes it.
local closingByEsc = false
local kbState = {}   -- stop = active StopCapture fn, restore = button hidden during combat to release keyboard
local function PlainNum(v)
    return type(v) == "number" and ns.Plain(v)
end
local function CombatLocked()
    return UI.CombatLocked() or (InCombatLockdown and InCombatLockdown() == true)
end

function WK.EndKeyCapture(frame, fromKey)
    if frame:GetScript("OnEvent") == WK.CancelOutsideCapture then
        frame:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        frame:SetScript("OnEvent", nil)
    end
    frame:SetScript("OnKeyDown", nil)
    pcall(frame.EnableKeyboard, frame, false)
    if fromKey then
        -- Consume this key (especially Escape), unless capture starts again.
        ns.After(0, function()
            if not CombatLocked() and not frame:GetScript("OnKeyDown") then
                pcall(frame.SetPropagateKeyboardInput, frame, true)
            end
        end)
    else
        pcall(frame.SetPropagateKeyboardInput, frame, true)
    end
end

local function RestoreKeybindCapture()
    local b = kbState.restore
    if not b or CombatLocked() then return end
    kbState.restore = nil
    WK.EndKeyCapture(b)
    b:Show()
    b:Refresh()
end
ns.RestoreKeybindCapture = RestoreKeybindCapture

local function StopRowCapture()
    if kbState.stop then kbState.stop() end
    local page = winCtx.pages and winCtx.pages[winCtx.shownPage]
    local stop = page and rawget(page, "stopKeyCapture")
    if stop then stop(false) end
end

-- A click elsewhere abandons the row, including a pending confirmation.
-- Leave mouse buttons on the row itself available for binding.
function WK.CancelOutsideCapture(self)
    if not CombatLocked() and not self:IsMouseMotionFocus() then StopRowCapture() end
end

function ns.EndQuickBind(fromKey)
    local cs, trk = ns.Consumables, ns.Trinkets
    if cs and cs.IsQuickBind() then cs.SetQuickBind(false, fromKey) end
    if trk and trk.IsQuickBind() then trk.SetQuickBind(false, true) end
end

local function StopKeybindCapture()
    StopRowCapture()
    ns.EndQuickBind()
end

-- Idle binding buttons must not listen for keys. Even a handler that
-- returns immediately can prevent the game from receiving movement keys.
function WK.BeginKeyCapture(frame, handler, passThrough)
    UI.ReleaseFocus()
    if CombatLocked() then return false end
    StopKeybindCapture()
    if not pcall(frame.SetPropagateKeyboardInput, frame, passThrough == true) then return false end
    if not pcall(frame.EnableKeyboard, frame, true) then
        pcall(frame.SetPropagateKeyboardInput, frame, true)
        return false
    end
    if not passThrough then
        if not pcall(frame.RegisterEvent, frame, "GLOBAL_MOUSE_DOWN") or not frame:IsEventRegistered("GLOBAL_MOUSE_DOWN") then
            WK.EndKeyCapture(frame)
            return false
        end
        frame:SetScript("OnEvent", WK.CancelOutsideCapture)
    end
    frame:SetScript("OnKeyDown", handler)
    return true
end

local function ClearListKeys()
    local list = winCtx.list
    if list and not list:IsShown() and list:GetScript("OnKeyDown") and not CombatLocked() then
        WK.EndKeyCapture(list)
    end
end

local function CloseList(byEsc)
    if winCtx.list and winCtx.list:IsShown() then
        closingByEsc = byEsc == true
        winCtx.list:Hide()
        closingByEsc = false
    end
    if winCtx.catcher then winCtx.catcher:Hide() end
end

-- /hc kb starts both bars together. Leave the other bar in Quick Bind.
function ns.PrepareQuickBind()
    StopRowCapture()
    CloseList()
    UI.ReleaseFocus()
end

function WK.EndExample()
    if ns.PullOpener and ns.PullOpener.StopTest then ns.PullOpener.StopTest() end
end

function ns.EndMenuInput()
    StopKeybindCapture()
    WK.EndExample()
    if winCtx.disarmReset then winCtx.disarmReset() end
    CloseList()
    UI.ReleaseFocus()
end

local function BuildList()
    winCtx.catcher = CreateFrame("Button", nil, UIParent)
    winCtx.catcher:SetAllPoints(UIParent)
    winCtx.catcher:SetFrameStrata("DIALOG")
    winCtx.catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    winCtx.catcher:SetScript("OnClick", CloseList)
    winCtx.catcher:Hide()

    local f = CreateFrame("Frame", nil, UIParent)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(winCtx.catcher:GetFrameLevel() + 10)
    f:SetScale(winCtx.scale)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    Fill(f, "BACKGROUND", COLOR.box, 1):SetAllPoints()
    f.outline = UI.Outline(f, winCtx.PX)
    f.border = Border(f, COLOR.line, winCtx.PX)
    f.scrollbar = UI.Scrollbar(f, {
        width = 4,
        minThumb = 18,
        onScroll = function(v)
            f:Scroll(math.floor(v / WIN.LIST_ROW_H + 0.5))
        end,
    })
    local body = CreateFrame("Frame", nil, f)
    f.scrollbar:SetPoint("TOPRIGHT", body, "TOPRIGHT", -2, -2)
    f.scrollbar:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -2, 2)
    f.owner = false
    f.rows = {}
    for i = 1, WIN.LIST_ROWS do
        local row = CreateFrame("Button", nil, f)
        row:SetHeight(WIN.LIST_ROW_H)
        row:SetPoint("TOPLEFT", body, "TOPLEFT", 1, -2 - (i - 1) * WIN.LIST_ROW_H)
        row:SetPoint("TOPRIGHT", body, "TOPRIGHT", -8, -2 - (i - 1) * WIN.LIST_ROW_H)
        row.hover = Fill(row, "BACKGROUND", COLOR.menuHover, 0)
        row.hover:SetAllPoints()
        row.mark = Fill(row, "ARTWORK", COLOR.menuMark)
        row.mark:SetSize(2, WIN.LIST_ROW_H - 8)
        row.mark:SetPoint("LEFT", row, "LEFT", 3, 0)   -- 4 from the list's edge
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(16, 16)
        row.icon:SetPoint("LEFT", row, "LEFT", 12, 0)
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.label = Text(row, "BUTTON", COLOR.text)
        row.label:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        row:SetScript("OnEnter", function(self)
            self.hovered = true
            if rawget(self, "entry") and not self.focused then Paint(self.hover, COLOR.menuHover, WIN.HOVER) end
            local room = f:GetWidth() - (rawget(self, "entry") and self.entry.icon and 49 or 25) - (self.focused and 24 or 0)
            if rawget(self, "entry") and UI.TextWidth(self.label) > room then
                ShowTip(self, self.entry.label, "")
            end
        end)
        row:SetScript("OnLeave", function(self)
            self.hovered = false
            if not self.focused then Paint(self.hover, COLOR.menuHover, 0) end
            HideTip(self)
        end)
        UI.ClickEntry(row, "key", function(entry)
            local filter = rawget(f, "filter")
            if filter then filter.box:ClearFocus() end
            f.cursor = false
            f:Pick(entry)
        end)
        f.rows[i] = row
    end

    function f:Render()
        local chosen = self.owner.get()
        local total = #self.lines
        local height = math.max(1, math.min(total, WIN.LIST_ROWS)) * WIN.LIST_ROW_H + 4
        body:SetHeight(height)
        self:SetHeight(height + self.inset)
        local arrow = rawget(self, "arrow")
        if arrow then arrow:Hide() end
        if self.cursor and (self.cursor <= self.offset or self.cursor > self.offset + WIN.LIST_ROWS) then self.cursor = false end
        for i = 1, WIN.LIST_ROWS do
            local row, line = self.rows[i], self.lines[self.offset + i]
            local entry = type(line) == "table" and line or nil
            if rawget(row, "hovered") and rawget(row, "entry") ~= entry then HideTip(row) end
            row.entry = entry
            row:SetShown(line ~= nil)
            row.focused = entry ~= nil and self.cursor == self.offset + i
            Paint(row.hover, row.focused and COLOR.selected or COLOR.menuHover,
                row.focused and 1 or (entry and rawget(row, "hovered") and WIN.HOVER or 0))
            if entry then
                if entry.path then ns.SetFont(row.label, WIN.BUTTON, "", entry.path) else WK.Font(row.label, "BUTTON") end
                row.label:SetText(entry.label)
                row.icon:SetShown(entry.icon ~= nil)
                if entry.icon then row.icon:SetTexture(entry.icon) end
                row.label:ClearAllPoints()
                row.label:SetPoint("LEFT", row, "LEFT", entry.icon and 36 or 12, 0)
                row.label:SetPoint("RIGHT", row, "RIGHT", row.focused and -28 or -4, 0)
                if row.focused then
                    if not arrow then
                        arrow = CreateFrame("Frame", nil, f)
                        arrow:SetSize(20, 20)
                        self.arrow = arrow
                    end
                    arrow:ClearAllPoints()
                    arrow:SetPoint("RIGHT", row, "RIGHT", -2, 0)
                    UI.Control(arrow, "right", 16, nil, COLOR.menuOn, winCtx.PX)
                    arrow:Show()
                end
                local on = entry.key == chosen
                Tint(row.label, (on or row.focused) and COLOR.white or COLOR.text)
                row.mark:SetShown(on)
            elseif line then
                WK.Font(row.label, "SECTION")
                row.label:SetText(ns.Upper(line))
                row.icon:Hide()
                row.label:ClearAllPoints()
                row.label:SetPoint("LEFT", row, "LEFT", 12, 0)
                row.label:SetPoint("RIGHT", row, "RIGHT", -4, 0)
                Tint(row.label, COLOR.dim)
                row.mark:Hide()
            end
        end
        local viewH = math.min(total, WIN.LIST_ROWS) * WIN.LIST_ROW_H
        local contentH = total * WIN.LIST_ROW_H
        local maxScroll = math.max(0, total - WIN.LIST_ROWS) * WIN.LIST_ROW_H
        -- Rail sits at -2/+2 inside a listH = viewH + 4 frame, so its real track height is viewH.
        self.scrollbar:Update(self.offset * WIN.LIST_ROW_H, maxScroll, math.max(0, viewH), contentH)
    end

    function f:Scroll(to)
        self.offset = math.max(0, math.min(math.max(0, #self.lines - WIN.LIST_ROWS), to))
        self:Render()
    end

    function f:Pick(entry)
        local owner = self.owner
        owner.set(entry.key)
        -- A list of sounds stays open: each click plays one, and one listens through several.
        if owner.audible then
            ns.PlaySoundKey(entry.key)
            if self.owner == owner then self:Render() end
        else
            CloseList()
        end
    end

    -- Omit headings for groups with no matches. Keep the text of the
    -- library, never the player's query, for the next search.
    function f:Matches(query)
        local q, chosen = WK.FoldText(query), self.owner.get()
        local group, chosenAt, first
        local lines = {}
        for _, entry in ipairs(self.entries) do
            if q ~= "" and not entry.folded then entry.folded = WK.FoldText(entry.label) end
            if q == "" or entry.folded:find(q, 1, true) then
                if entry.group and entry.group ~= group then
                    group = entry.group
                    lines[#lines + 1] = group
                end
                lines[#lines + 1] = entry
                if entry.key == chosen then chosenAt = #lines end
                first = first or #lines
            end
        end
        self.lines = lines
        self.cursor = q ~= "" and first or false
        local filter = rawget(self, "filter")
        if filter and filter.wrap:IsShown() then
            filter.empty:SetShown(#lines == 0)
            filter.clear:SetShown(query ~= "")
            filter.placeholder:SetShown(query == "")
        end
        return q == "" and (chosenAt or 1) - math.floor(WIN.LIST_ROWS / 2) or 0
    end
    local function MediaSearch()
        local field = WK.QueryField(f, WIN.MEDIA_W - 16, "", true)
        field.empty = Text(body, "NAV", COLOR.dim, L.SEARCH_COUNT:format(0))
        field.empty:SetPoint("CENTER")
        local box = field.box
        local writing
        box:SetScript("OnTextChanged", function()
            if f.owner and not writing then f:Scroll(f:Matches(box:GetText() or "")) end
        end)
        field.clear:SetScript("OnClick", function()
            writing = true
            box:SetText("")
            writing = false
            f:Scroll(f:Matches(""))
        end)
        box:SetScript("OnEscapePressed", function() CloseList(true) end)
        local function Move(step)
            local i = f.cursor or (step == 1 and f.offset or math.min(f.offset + WIN.LIST_ROWS, #f.lines) + 1)
            repeat i = i + step until type(f.lines[i]) ~= "string"
            if not f.lines[i] then return end
            f.cursor = i
            f:Scroll(math.max(i - WIN.LIST_ROWS, math.min(f.offset, i - 1)))
        end
        box:SetScript("OnArrowPressed", function(_, key)
            if key == "UP" then Move(-1) elseif key == "DOWN" then Move(1) end
        end)
        box:SetScript("OnTabPressed", function() Move(_G.IsShiftKeyDown and _G.IsShiftKeyDown() and -1 or 1) end)
        box:SetScript("OnEnterPressed", function()
            if f.cursor and f.lines[f.cursor] then f:Pick(f.lines[f.cursor]) end
        end)
        return field
    end

    local function ListKey(self, key)
        if key == "ESCAPE" then
            if not CombatLocked() then pcall(self.SetPropagateKeyboardInput, self, false) end
            CloseList(true)
        end
    end

    -- Keep the input next to its picker even as the result list shrinks.
    function f:Open(owner)
        local prev = rawget(self, "owner")
        if type(prev) == "table" and prev ~= owner and prev.SetOpen then prev:SetOpen(false) end
        self.owner = owner
        self.entries = owner.entries()
        local media = (owner.audible or rawget(owner, "inFont")) and #self.entries > WIN.LIST_ROWS
        local filter = rawget(self, "filter")
        if media then
            if not filter then filter = MediaSearch(); self.filter = filter end
            filter.placeholder:SetText(owner.audible and L.SEARCH_SOUNDS or L.SEARCH_FONTS)
            filter.Fit()
        end
        if filter then
            filter.wrap:SetShown(media == true)
            filter.empty:Hide()
        end
        local start = self:Matches("")
        self.inset = media and WIN.BTN_H + 12 or 0
        local listH = math.min(#self.lines, WIN.LIST_ROWS) * WIN.LIST_ROW_H + 4 + self.inset
        self:SetScale(winCtx.scale)
        self:SetSize(media and WIN.MEDIA_W or owner.width, listH)
        self:ClearAllPoints()
        local okB, bottom = false, nil
        if owner.GetBottom then okB, bottom = pcall(owner.GetBottom, owner) end
        local dx = media and owner.width - WIN.MEDIA_W or 0
        local floor = 16
        if winCtx.window and winCtx.window:IsShown() and winCtx.window.GetBottom then
            local okW, wb = pcall(winCtx.window.GetBottom, winCtx.window)
            if okW and PlainNum(wb) then floor = math.max(floor, wb + WIN.FOOTER_H + 4) end
        end
        local above = okB and PlainNum(bottom) and bottom - listH - 2 < floor
        if above and owner.GetTop then
            local okT, top = pcall(owner.GetTop, owner)
            local okU, uTop = false, nil
            if UIParent and UIParent.GetTop then okU, uTop = pcall(UIParent.GetTop, UIParent) end
            local ceiling = (okU and PlainNum(uTop) and winCtx.scale > 0) and (uTop / winCtx.scale - 16) or nil
            if okT and PlainNum(top) and ceiling and top + listH + 2 > ceiling and (bottom - 16) > (ceiling - top) then
                above = false
            end
        end
        local side = above and "TOP" or "BOTTOM"
        body:ClearAllPoints()
        body:SetPoint(side .. "LEFT", f, side .. "LEFT")
        body:SetPoint(side .. "RIGHT", f, side .. "RIGHT")
        if media then
            local edge = above and "BOTTOMLEFT" or "TOPLEFT"
            filter.wrap:ClearAllPoints()
            filter.wrap:SetPoint(edge, f, edge, 8, above and 8 or -8)
        end
        if above then
            self:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", dx, 2)
        else
            self:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", dx, -2)
        end
        if owner.SetOpen then owner:SetOpen(true) end
        local baseLvl = (winCtx.window and winCtx.window.GetFrameLevel and winCtx.window:GetFrameLevel()) or 20
        if winCtx.catcher.SetFrameLevel then winCtx.catcher:SetFrameLevel(baseLvl + 20) end
        if self.SetFrameLevel then self:SetFrameLevel(baseLvl + 30) end
        winCtx.catcher:Show()
        self:Show()
        WK.BeginKeyCapture(self, ListKey, true)
        self:Scroll(start)
    end

    f:SetScript("OnHide", function(self)
        if self:IsShown() then self:Hide() end
        winCtx.catcher:Hide()
        local owner = rawget(self, "owner")
        if type(owner) == "table" and owner.SetOpen then owner:SetOpen(false) end
        self.owner, self.lines, self.entries, self.cursor = false, nil, nil, false
        if rawget(self, "filter") then self.filter.box:ClearFocus(); self.filter.box:SetText("") end
        for _, row in ipairs(self.rows) do
            if rawget(row, "hovered") then HideTip(row) end
            row.entry, row.heldLeft, row.heldRight, row.hovered = nil, nil, nil, false
        end
        if not CombatLocked() then WK.EndKeyCapture(self, closingByEsc) end
    end)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(self, delta) self:Scroll(self.offset - delta * 3) end)
    f:Hide()
    return f
end

-- Shows what is chosen and opens the list. entries: a function giving { key, label, group, path }.
-- audible: choosing an entry plays it. inFont: the chosen name is shown in its own font.
local function Picker(parent, width, entries, get, set, audible, inFont)
    local p = CreateFrame("Button", nil, parent)
    p:SetSize(width, WIN.BTN_H)
    p.entries, p.get, p.audible, p.width = entries, get, audible, width
    p.inFont = inFont
    p.bg = Fill(p, "BACKGROUND", COLOR.menuRaised)
    p.bg:SetAllPoints()
    p.edges = Border(p, COLOR.line, nil, nil, 0)
    p.icon = p:CreateTexture(nil, "ARTWORK")
    p.icon:SetSize(16, 16)
    p.icon:SetPoint("LEFT", p, "LEFT", 4, 0)
    p.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    p.label = Text(p, "BUTTON", COLOR.text)
    p.label:SetPoint("RIGHT", p, "RIGHT", -24, 0)
    p.label:SetJustifyH("LEFT")
    p.label:SetWordWrap(false)
    p.chevron = Chevron(p)
    p.chevron:SetPoint("RIGHT", p, "RIGHT", -6, 0)
    p.open = false
    function p:SetOpen(on)
        self.open = on == true
        PaintBorder(self.edges, self.open and COLOR.menuMark or COLOR.line, self.open and 1 or 0)
        Paint(self.bg, self.open and COLOR.selected or COLOR.menuRaised)
        self.chevron:SetUp(self.open)
    end
    function p:Refresh()
        self:SetHeight(WIN.BTN_H)
        local key = get()
        local name, icon
        if inFont then
            ns.SetFont(self.label, WIN.BUTTON, "", ns.FontPath(key))
            name = ns.FontLabel(key)
        elseif audible then
            name = ns.SoundLabel(key)
        else
            name, icon = ns.MediaLabel(entries(), key)
        end
        self.icon:SetShown(icon ~= nil)
        if icon then self.icon:SetTexture(icon) end
        self.label:ClearAllPoints()
        self.label:SetPoint("LEFT", self, "LEFT", icon and 28 or 8, 0)
        self.label:SetPoint("RIGHT", self, "RIGHT", -24, 0)
        self.label:SetText(name)
        Tint(self.label, key == "none" and COLOR.dim or COLOR.text)
    end
    p.set = function(key)
        set(key)
        p:Refresh()
    end
    p:SetScript("OnEnter", function(self) PaintBorder(self.edges, COLOR.menuOn) end)
    p:SetScript("OnLeave", function(self) PaintBorder(self.edges, self.open and COLOR.menuMark or COLOR.line, self.open and 1 or 0) end)
    function p:ToggleList()
        if not winCtx.list then winCtx.list = BuildList() end
        if winCtx.list:IsShown() and winCtx.list.owner == self then
            CloseList()
        else
            winCtx.list:Open(self)
        end
    end
    p:SetScript("OnClick", p.ToggleList)
    TrackWidget(p)
    return p
end

-- Unlocks and locks everything that can be dragged; every such button shows the same state.
local function UnlockButton(parent, width, tip)
    local b = Button(parent, L.MOVE, math.max(width, 124), false, function()
        if not ns.unlocked and CombatLocked() then
            ns.Print(L.UNLOCK_COMBAT)
            return
        end
        ns.SetUnlocked(not ns.unlocked)
    end, tip or L.FALLBACK_TIP)
    function b:Refresh()
        self.label:SetText(ns.unlocked and L.LOCK or L.MOVE)
        self:SetPrimary(ns.unlocked)
        UI.Action(self, ns.unlocked and "lock" or "unlock")
    end
    TrackWidget(b)
    return b
end

-- A small screen needs all its room for the HUD. Return to the same options page
-- after Done, unless combat ended editing or the player reopened the window.
function ns.OnPlacementChange(unlocked)
    local f = winCtx.window
    if not f then return end
    if unlocked then
        if f:IsShown() then
            winCtx.returnFromPlacement = not (ns.Intro and ns.Intro.IsShown())
            f:Hide()
            UI.HideTip()
        end
    elseif winCtx.returnFromPlacement then
        winCtx.returnFromPlacement = nil
        if not CombatLocked() and not (ns.Intro and ns.Intro.IsShown()) then f:Show() end
    end
end

-- Shared UI kit lives in UI.lua (loaded right after Media.lua).

-- What a page holds, top down: sections and rows, each with its height and, where it is not for
-- everyone, whether it is shown now. Relayout stacks what is shown.
local function Place(page, frame, height, visible)
    local item = { frame = frame, height = height, visible = visible }
    local pos = rawget(page, "insertAt")
    if pos then
        table.insert(page.items, pos, item)
        page.insertAt = pos + 1
    else
        page.items[#page.items + 1] = item
    end
end

-- Search needs each label, its visibility and a stable row to jump to.
-- Editors, icons and buttons can wait until the first visit. A delayed
-- block keeps its place between the rows already in the search index.
function WK.OnVisit(page, build)
    local pending = rawget(page, "pendingControls")
    if not pending then return build() end
    pending[#pending + 1] = { build = build, pos = #page.items + 1 }
end

-- Only plain option text is measured. A constrained FontString may report its
-- clipped width, so decide between one and two rows with the unbounded width.
function WK.Snap(value)
    local px = winCtx.PX or 1
    return math.floor(value / px + 0.5) * px
end
-- The room in a row between its two insets of 8: of the column being laid out (Relayout), else of the whole page.
function WK.InnerWidth() return (winCtx.rowWidth or WIN.PAGE_W - 2 * WIN.BOX_PAD) - 16 end
function WK.TextHeight(fs, width, size, natural)
    fs:SetWidth(width)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(true)
    local lines = 1
    if fs.GetNumLines then
        local ok, n = pcall(fs.GetNumLines, fs)
        if ok and ns.Plain(n) and type(n) == "number" and n > 0 then lines = n end
    end
    if lines == 1 then
        natural = natural or UI.TextWidth(fs)
        if natural > width then lines = math.max(2, math.ceil(natural / math.max(1, width - size))) end
    end
    local h = lines * (size + 2)
    if fs.GetStringHeight then
        local ok, n = pcall(fs.GetStringHeight, fs)
        if ok and ns.Plain(n) and type(n) == "number" and n > h then h = n end
    end
    return math.ceil(h)
end

WK.missed = { interruptCard = true, protTauntCard = true, warriorTauntCard = true, bearGrowlCard = true }
WK.routine = { enabled = true, abilityCard = true, holyCues = true, windfury = true, twist = true, seals = true,
    combatTimer = true, pullOpener = true, realLoot = true, lootFeed = true, raidMana = true,
    consumables = true, trinketMenu = true, rdOn = true, endgameProcs = true, tankCDTimers = true,
    combatPotions = true, fearWard = true, xaShow = true, trinketDamageProcs = true }
function WK.PauseReason(row, dim)
    local key = rawget(row, "setting")
    if key == "consumables" and ns.Consumables and ns.Consumables.HeldInCombat()
        and (ns.WarningsOnly() or not ns.db.consumables) then return L.CONS_HELD end
    if key == "trinketMenu" and ns.Trinkets and ns.Trinkets.HeldInCombat()
        and (ns.WarningsOnly() or not ns.db.trinketMenu) then return L.TRK_HELD end
    if ns.WarningsOnly() and WK.routine[key] then return L.V1_WARNING_PAUSED end
    if WK.missed[key] and not ns.MissCardsOn() then
        return (ns.db and ns.db.combatWarnings == false) and L.V1_PAUSED_BY:format(L.MOD_WARN) or L.V1_MISSES_PAUSED
    end
    if not dim then return end
    if key == "pullOpener" then return L.V1_NO_SPELL end
    local source = rawget(row, "dimBy")
    if source == "enabled" or key == "windfury" then return L.V1_CARDS_PAUSED end
    if source == "holyCues" then return L.V1_HOLY_PAUSED end
    if source == "missCards" then return L.V1_MISSES_PAUSED end
    if source == "twist" then return L.V1_PAUSED .. " · " .. L.TWIST end
    if type(source) == "string" and WK.labels[source] then return L.V1_PAUSED_BY:format(WK.labels[source]) end
    return L.V1_PAUSED
end

function WK.Dimmed(frame)
    local source = rawget(frame, "dimBy")
    if type(source) == "function" then return source() == true end
    return type(source) == "string" and ns.db and (ns.db[source] == false or ns.db[source] == "off"
        or (source == "twist" and not ns.TwistOn()))
end

-- A result can be on a page the player hasn't opened (or hasn't opened
-- since changing a master switch). Read its current dependencies on hover.
function WK.HoverPause(row)
    if not row then return end
    if rawget(row, "needsMissing") and rawget(row, "needNote") then return row.needNote:GetText() end
    local reason = WK.PauseReason(row, WK.Dimmed(row))
    local key, db = rawget(row, "setting"), ns.db
    if not reason and db and db.procModule ~= false and not ns.WarningsOnly(db) then
        if (key == "windfury" or key == "sndHoJ") and db.sndHoJ ~= "none" then
            local why = ns.HojSoundPause(db)
            if why == "windfury" then return L.MOD_HOJ_SOUND end
            if why == "otherTalent" and key == "sndHoJ" then return L.MOD_HOJ_TALENT end
        elseif (key == "sndSeal1" or key == "sndSeal2" or key == "sndSeal3") and ns.wrathKnown == false then
            return L.MOD_COPY_SOUND
        end
    end
    return reason == L.V1_PAUSED and L.V1_PAUSED_HINT or reason
end

function WK.MeasureRow(item, dim, needs, previous, said, single, off, whole)
    local row = item.frame
    local measure = rawget(row, "measure")
    if measure then return measure(row, dim) end
    local control = rawget(row, "control")
    if not control then
        return
    end
    local slider, play, side = rawget(row, "slider"), rawget(row, "play"), rawget(row, "sideButton")
    local aux = rawget(row, "auxButton")
    local w = WK.InnerWidth()
    local cw = control:GetWidth()
    if not (ns.Plain(cw) and type(cw) == "number") then cw = 0 end
    if slider then
        local valueW = math.max(WIN.VALUE_W, 4 * math.ceil((UI.TextWidth(slider.value) + 4) / 4))
        slider.value:SetWidth(valueW)
        cw = WIN.SLIDER_W + 8 + valueW
    end
    if play then cw = cw + play:GetWidth() + 4 end
    if side then cw = cw + side:GetWidth() + 8 end
    if aux then cw = cw + aux:GetWidth() + 8 end
    local label = row.label
    local hint = rawget(row, "hint") or rawget(row, "needNote")
    -- "Needs <Talent>" once in a box, at the first row that waits for it (said: what the box has said).
    local want = needs and rawget(row, "needNote") and row.needNote:GetText() or nil
    if rawget(row, "needNote") then row.needNote:SetShown((row.needNote:GetText() or "") ~= "" and not (want and said and said[want])) end
    if want and said then said[want] = true end
    local hasHint = hint and hint:IsShown() and hint:GetText() ~= ""
    local reason = not needs and not whole and WK.PauseReason(row, dim) or nil
    row.paused = reason or want or needs or dim or false
    -- One pause explanation per uninterrupted set of related rows; the full one stands in each row's tooltip.
    local repeated = reason and previous == reason
    -- "Paused" alone says no more than the dimmed row does.
    if repeated or reason == L.V1_PAUSED then reason = nil end
    local note = rawget(row, "pause")
    if reason then
        if not note then note = Body(row, "HINT", COLOR.dim); row.pause = note end
        note:SetText(reason)
    end
    if note then note:SetShown(reason ~= nil) end
    -- Settings stay editable while a module rests. Dim the label once,
    -- keeping secondary text and the selected value readable.
    Tint(label, (row.paused or off) and COLOR.dim or COLOR.text)
    if not rawget(row, "orderRow") then control:SetAlpha(row.paused and not off and WIN.INACTIVE or 1) end
    local beside = math.max(1, w - cw - 16)
    local natural = UI.TextWidth(label)
    local stacked = natural > beside and cw > 0
    local lw = stacked and w or beside
    row.stacked, row.controlWidth = stacked, cw
    label:ClearAllPoints()
    local lh = WK.TextHeight(label, lw, WIN.ROW, natural)
    -- Keep short explanations with their label. If the control is very wide,
    -- give the explanation its own full line, below the tallest actual button.
    local inputH = math.max(WIN.BTN_H, control:GetHeight(), side and side:GetHeight() or 0,
        aux and aux:GetHeight() or 0, play and play:GetHeight() or 0)
    local wide = not stacked and ((hasHint and UI.TextWidth(hint) > lw)
        or (reason and UI.TextWidth(note) > lw * 1.2))
    local descWidth = wide and w or lw
    local hh = hasHint and WK.TextHeight(hint, descWidth, WIN.HINT) or 0
    local nh = reason and WK.TextHeight(note, descWidth, WIN.HINT) or 0
    local descH = (hh > 0 and hh + 4 or 0) + (nh > 0 and nh + 4 or 0)
    local block = lh + (wide and 0 or descH)
    local main = stacked and (block + 8 + inputH) or math.max(inputH, block)
    local needed = main + (wide and descH + 4 or 0)
    local minimum = descH > 0 and WIN.HINT_H or WIN.ROW_H + (single and 8 or 0)
    local height = math.max(minimum, 4 * math.ceil((needed + ((descH > 0 or stacked) and 16 or 8)) / 4))
    if item.low and height == WIN.ROW_H then height = math.min(height, 38) end
    local top = math.floor((height - needed) / 2)
    local textTop = top + (stacked and 0 or math.floor((main - block) / 2))
    local inputY = top + (stacked and (main - inputH / 2) or main / 2)
    local y = wide and (top + main + 8) or (textTop + lh + 4)
    if hasHint then
        hint:ClearAllPoints()
        hint:SetPoint("TOPLEFT", row, "TOPLEFT", WK.Snap(8), WK.Snap(-y))
        y = y + hh + 4
    end
    if reason then
        note:ClearAllPoints()
        note:SetPoint("TOPLEFT", row, "TOPLEFT", WK.Snap(8), WK.Snap(-y))
    end
    label:SetPoint("TOPLEFT", row, "TOPLEFT", WK.Snap(8), WK.Snap(-textTop))
    local right = slider and slider.value or control
    right:ClearAllPoints()
    right:SetPoint("RIGHT", row, "TOPRIGHT", WK.Snap(-8), WK.Snap(-inputY))
    if side then
        side:ClearAllPoints()
        side:SetPoint("RIGHT", control, "LEFT", -8, 0)
    end
    if aux then
        aux:ClearAllPoints()
        aux:SetPoint("RIGHT", side or control, "LEFT", -8, 0)
    end
    -- A second strip below the measured title, hint and Reset action.
    return height + (rawget(row, "orderRow") and 40 or 0)
end

-- A box round a group's rows: textures of the page itself, which lie under the rows by their nature.
local function PageBox(page, i)
    local boxes = rawget(page, "boxes")
    if not boxes then boxes = {}; page.boxes = boxes end
    local b = boxes[i]
    if b then return b end
    b = { rules = {} }
    b.bg = Fill(page, "BACKGROUND", COLOR.box, 1)
    local h = winCtx.scaleTracked.h
    function b:Show(on)
        if self.visible == on then return end
        self.visible = on
        self.bg:SetShown(on)
        if on and not self.caps then self.caps = UI.PanelEnds(page, self.bg, COLOR.box, WIN.BOX_RADIUS) end
        if self.caps then
            for _, cap in ipairs(self.caps) do cap:SetShown(on) end
        end
        if not on then for _, r in ipairs(self.rules) do r:Hide() end end
    end
    -- The hairline over the n-th row but the first.
    function b:Rule(n, x, y, w)
        local r = self.rules[n]
        if not r then
            r = Fill(page, "BORDER", COLOR.line, 0.7)
            r:SetHeight(winCtx.PX)
            h[#h + 1] = r
            self.rules[n] = r
        end
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", page, "TOPLEFT", WK.Snap(x), WK.Snap(-y))
        r:SetWidth(w)
        r:Show()
    end
    boxes[i] = b
    return b
end

-- What a page holds, in groups: a section and the rows under it. A group of plain rows is a box in the column
-- that has less in it so far, counted by its rows and not by their height, so that no box jumps to the other
-- side as a line of text comes or goes. A group with a part of its own (a list, a grid: no row of Row's) takes
-- the whole page and has no box, as such a part brings its own.
local function Relayout(page)
    -- A list may request a reflow while other sections still lack captions.
    -- OpenPage lays out the completed page after all insertions.
    if rawget(page, "pendingControls") or rawget(page, "insertAt") then return end
    local groups, group, sections = {}, nil, 0
    local placed = page.items
    for _, item in ipairs(placed) do
        local frame = item.frame
        local on = not item.visible or item.visible() == true
        frame:SetShown(on)
        if on then
            if rawget(frame, "isSection") then
                group = { head = item }
                groups[#groups + 1] = group
            else
                local own = rawget(frame, "searchItem") == nil or rawget(frame, "measure") ~= nil
                -- Rows before such a part keep their box.
                if not group or own and #group > 0 and not group.bare then group = {}; groups[#groups + 1] = group end
                if #group == 0 then sections = sections + 1 end
                group[#group + 1] = item
                if own then group.bare = true end
                if own or rawget(frame, "wide") or rawget(frame, "orderRow") then group.wide = true end
            end
        end
    end
    local bottom, count = { 0, 0 }, { 0, 0 }
    page.jumpLabel, page.jumpY = nil, nil
    local pad = WIN.BOX_PAD
    -- A head that only repeats the page's title says nothing.
    local _, entry = WK.IndexOf(page.key)
    local titled = ns.Modules.ForPage(entry)
    local title = titled and ns.Upper(ns.Modules.Name(titled))
    -- One pause applies to all of the page's ordinary rows, for this layout only.
    local def = rawget(page, "module")
    local off = def and not ns.Modules.On(def)
    local whole = off or def and ns.Modules.Pause(def) ~= nil
    local function LoneBetweenWide(idx)
        for j = idx - 1, 1, -1 do
            if #groups[j] > 0 then
                if not groups[j].wide then return false end
                break
            end
        end
        for j = idx + 1, #groups do
            if #groups[j] > 0 then
                if not groups[j].wide then return false end
                break
            end
        end
        return true
    end
    for i, g in ipairs(groups) do
        local box = PageBox(page, i)
        box:Show(#g > 0 and not g.bare)
        if g.head and (#g == 0 or g.head.frame.caption:GetText() == title) then
            g.head.frame:Hide()
            g.head = nil
        end
        if #g > 0 then
            local col, x, w = 1, 0, WIN.PAGE_W
            -- One set of ordinary controls shares the axis of its sample.
            -- A lone box before/after a full-width list or table takes full width instead of leaving half a page empty.
            local fixed = g.head and rawget(g.head.frame, "column")
            local single = sections == 1 and not g.wide
            local orphanWide = not g.wide and not single and fixed ~= 2 and LoneBetweenWide(i)
            local fullWide = g.wide or orphanWide
            if fullWide then
                bottom[1] = math.max(bottom[1], bottom[2])
            elseif single then
                w = WIN.SINGLE_W
                x = (WIN.PAGE_W - w) / 2
            else
                w = (WIN.PAGE_W - WIN.BOX_GAP) / 2
                if fixed == 2 or (not fixed and count[2] < count[1]) then col, x = 2, w + WIN.BOX_GAP end
                count[col] = count[col] + #g + 1
            end
            local y = bottom[col]
            if g.head then
                local head = g.head.frame
                head:SetSize(w, WIN.SECTION_H)
                head:ClearAllPoints()
                head:SetPoint("TOPLEFT", page, "TOPLEFT", WK.Snap(x), WK.Snap(-y))
                g.head.y, g.head.measured = y, WIN.SECTION_H
                if rawget(head, "jumpLabel") then
                    -- Keep the title clear of the soft fade at the viewport's top.
                    page.jumpLabel, page.jumpY = head.jumpLabel, math.max(0, y - 16)
                end
                y = y + WIN.SECTION_H
            end
            local top = y
            if not g.bare then y = y + pad / 2 end
            winCtx.rowWidth = w - 2 * pad
            local previousPause, said = nil, {}
            for n, item in ipairs(g) do
                local frame = item.frame
                local needs = rawget(frame, "needsMissing") == true
                local dim = WK.Dimmed(frame)
                frame:SetWidth(winCtx.rowWidth)
                local measured = WK.MeasureRow(item, dim, needs, previousPause, said, single and #g <= 6, off, whole)
                previousPause = rawget(frame, "paused")
                if not measured and (rawget(frame, "dimBy") or needs) then frame:SetAlpha((dim or needs) and WIN.INACTIVE or 1) end
                local h = rawget(frame, "dynamicHeight") or measured
                    or (rawget(frame, "needsTall") and math.max(item.height, WIN.HINT_H) or item.height)
                item.measured, item.y = h, y
                frame:SetHeight(h)
                frame:ClearAllPoints()
                frame:SetPoint("TOPLEFT", page, "TOPLEFT", WK.Snap(x + pad), WK.Snap(-y))
                if not g.bare and n > 1 then box:Rule(n - 1, x + pad + 8, y, winCtx.rowWidth - 16) end
                y = y + h
            end
            winCtx.rowWidth = nil
            if not g.bare then
                for n = #g, #box.rules do if box.rules[n] then box.rules[n]:Hide() end end
                y = y + pad / 2
                box.bg:ClearAllPoints()
                box.bg:SetPoint("TOPLEFT", page, "TOPLEFT", WK.Snap(x), WK.Snap(-top - WIN.BOX_RADIUS))
                box.bg:SetSize(w, WK.Snap(y - top) - 2 * WIN.BOX_RADIUS)
            end
            bottom[col] = y + WIN.BOX_BELOW
            if fullWide then bottom[2], count = bottom[1], { 0, 0 } end
        end
    end
    for i = #groups + 1, #(rawget(page, "boxes") or {}) do page.boxes[i]:Show(false) end
    local y = math.max(0, math.max(bottom[1], bottom[2]) - WIN.BOX_BELOW)
    page:SetAlpha(off and WIN.INACTIVE or 1)
    if placed == page.items and page.viewport then
        page.contentH = y
        page:SetHeight(math.max(page.viewport.view or 0, y))
        page.viewport:Fit()
    end
    return y
end

-- A page inside its viewport, which scrolls it with the mouse wheel or the scrollbar in the window's padding.
-- Shown and hidden together.
local function NewPage(f, y)
    local viewport = CreateFrame("Frame", nil, f)
    viewport.view = 0  -- A populated saved list may reflow while the other pages are still being built.
    viewport:SetPoint("TOPLEFT", f, "TOPLEFT", WIN.NAV_W + WIN.PAD, y)
    viewport:SetWidth(WIN.PAGE_W + 12)
    viewport:SetClipsChildren(true)
    local page = CreateFrame("Frame", nil, viewport)
    page.viewport, page.scroll, page.contentH = viewport, 0, 0
    local scrollbar
    function viewport:Fit()
        local view = self.view or 0
        local most = math.max(0, (page.contentH or 0) - view)
        page.scroll = math.max(0, math.min(page.scroll or 0, most))
        local scrolls = most > 0 and view > 0
        page:ClearAllPoints()
        page:SetPoint("TOPLEFT", self, "TOPLEFT", 0, page.scroll)
        page:SetPoint("TOPRIGHT", self, "TOPRIGHT", -12, page.scroll)  -- keep controls aligned across tabs
        self:EnableMouseWheel(scrolls)
        -- Materialize the rail only if a visible page actually overflows.
        if scrolls and not scrollbar then
            scrollbar = UI.Scrollbar(viewport, {
                width = 4,
                minThumb = 24,
                edgeInset = 12,
                onScroll = function(v)
                    StopRowCapture()
                    page.scroll = v
                    viewport:Fit()
                end,
            })
            scrollbar:SetPoint("TOPRIGHT", viewport, "TOPRIGHT", 0, 0)
            scrollbar:SetPoint("BOTTOMRIGHT", viewport, "BOTTOMRIGHT", 0, 0)
            viewport.scrollbar = scrollbar
        end
        if scrollbar then scrollbar:Update(page.scroll, most, view, page.contentH or 0) end
        local head = winCtx.pageHead
        if head and head.pageKey == page.key then head:UpdateJump(page, most) end
    end
    viewport:SetScript("OnMouseWheel", function(self, delta)
        StopRowCapture()
        page.scroll = (page.scroll or 0) - (tonumber(delta) or 0) * WIN.SCROLL_STEP
        self:Fit()
    end)
    local setShown = page.SetShown
    function page:SetShown(on)
        if on then self.scroll = 0 end
        viewport:SetShown(on)
        setShown(self, on)
        if on then viewport:Fit() end
    end
    return page
end


-- Defined below, before the first page is built.
local Paladin, Shaman

-- Mage, priest and warlock swing no weapon worth a proc: nothing about Windfury or extra attacks for them.
function WK.PureCaster()
    local class = ns.PlayerClass()
    return class == "MAGE" or class == "PRIEST" or class == "WARLOCK"
end
function WK.Melee() return not WK.PureCaster() end

-- Which pages have something to show: a spec's own sample, a tile, or cards at the sample plate.
WK.CARD_PAGES = { messages = true, scale = true, placement = true, look = true }
function WK.HasStage(page)
    return winCtx.stage ~= nil and (winCtx.stage.specPage ~= false or WK.CARD_PAGES[page.key] == true)
end

-- Under the window's head: the page's title with its tabs, what it shows in a fight, its settings.
function WK.PlacePage(headHeight)
    local f, index = winCtx.window, winCtx.shownPage
    if not (f and index and winCtx.pages) then return end
    local head, stage, page = winCtx.pageHead, winCtx.stage, winCtx.pages[index]
    local y = -WIN.HEADER_H - (headHeight or head:Fit())
    local shown = WK.HasStage(PAGES[index])
    stage:ShowScene(shown)
    if shown then
        local spec, height = stage.specPage, WIN.STAGE_H
        if page.key == "messages" or page.key == "placement" then height = WIN.STACK_H end
        if stage.scene then height = WIN.SCENE_H end
        if not stage.sizing and not stage.scene and spec and spec.sampleHeight then
            -- A tall grid needs its timers at the same size as a single row.
            -- Keep the rest of the window still while the last slider moves.
            local needed = 4 * math.ceil((spec.sampleHeight() + 2 * WIN.STAGE_TOP) / 4)
            height = math.max(height, math.min(208, needed))
            local before = rawget(page, "previewHeight")
            if before and page.scroll > 0 then page.scroll = math.max(0, page.scroll + height - before) end
            page.previewHeight = height
        end
        if stage:GetHeight() ~= height then stage:FitScene(WIN.PAGE_W, height) end
        stage:ClearAllPoints()
        stage:SetPoint("TOPLEFT", f, "TOPLEFT", WIN.NAV_W + WIN.PAD, y)
        y = y - height - WIN.GAP
        -- Dimmed with the page's rows: switched off, or paused by something else. In a scene only the tile rests then: a taunt
        -- that missed has its card all the same.
        local def = rawget(page, "module")
        local alpha = def and (not ns.Modules.On(def) or not stage.scene and ns.Modules.Pause(def) ~= nil) and 0.7 or 1
        stage:SetAlpha(alpha)
        if stage.words then
            stage.wordBar:ClearAllPoints()
            stage.wordBar:SetPoint("TOPLEFT", f, "TOPLEFT", WIN.NAV_W + WIN.PAD, y + WIN.GAP - 6)
            stage.wordBar:SetAlpha(alpha)
            y = y - WIN.WORDS_H
        end
    end
    local vp = page.viewport
    vp:ClearAllPoints()
    vp:SetPoint("TOPLEFT", f, "TOPLEFT", WIN.NAV_W + WIN.PAD, y)
    vp.view = WIN.H + y - WIN.FOOTER_H - 8
    vp:SetHeight(vp.view)
    page:SetHeight(math.max(vp.view, page.contentH or 0))
    vp:Fit()
end

-- Assigned after class/spec resolution is available below. Index by key so
-- the order in which modules attach their pages is irrelevant.
function WK.PageAt(i) return PAGES[i] end
function WK.TabName(tab, page)
    local spec = page.spec
    return spec and spec.tabName and spec.tabName() or tab[2] or page.name
end
local pageIndex = {}
function WK.IndexOf(key)
    local i = pageIndex[key]
    if i then return i, PAGES[i] end
end

-- The player's class, as the game names it ("PALADIN"); nil until the game says.
local function PlayerClass() return ns.PlayerClass() end
function Paladin() return ns.sealClass == true or PlayerClass() == "PALADIN" end
function Shaman() return PlayerClass() == "SHAMAN" end
-- Which group of pages the player sees: every class the first, only their own class one of the others.
local SPEC_GROUPS = {
    warrior = "WARRIOR", druid = "DRUID", rogue = "ROGUE", hunter = "HUNTER",
    mage = "MAGE", warlock = "WARLOCK", priest = "PRIEST",
}
local classTest = {}
-- A class's own test, one function per class (the spec pages' and sounds' visible).
local function ClassIs(token)
    if not classTest[token] then
        classTest[token] = function() return PlayerClass() == token end
    end
    return classTest[token]
end
local function GroupShown(group)
    if group == "all" then return true end
    if group == "paladin" then return Paladin() end
    if group == "shaman" then return Shaman() end
    if SPEC_GROUPS[group] then return PlayerClass() == SPEC_GROUPS[group] end
    return false
end
-- A page: its group's, and its own condition where it has one (Tile look: only a class with a tile).
local function PageShown(page)
    return page ~= nil and GroupShown(page.group) and (page.visible == nil or page.visible() == true)
end
-- Whether the player's class has a tile: a paladin's twist tile, or a spec feature's (Specs.lua).
local function HasTiles()
    if Paladin() then return true end
    return ns.Specs ~= nil and ns.Specs.HasTiles ~= nil and ns.Specs.HasTiles() == true
end

-- What can be dragged, by the player's class: no class is told of another's frames.
local function MoveText(base)
    -- A class with the spec features' tiles or reminders is told of those too.
    local spec = ns.Specs and ns.Specs.HasTiles and ns.Specs.HasTiles() and "_TILES" or ""
    local text = L[base .. (Paladin() and "_PALADIN" or (Shaman() and "_SHAMAN" or spec))] or L[base]
    -- The pull light moves with the rest wherever it is on (PullLight.lua).
    if ns.PullLight and ns.PullLight.Movable and ns.PullLight.Movable() and L.PULL_MOVE_TIP then
        text = text .. " " .. L.PULL_MOVE_TIP
    end
    return text
end

-- The head over a box, in small capitals. color: a class's own section (the Sounds page).
local function Section(page, title, visible, color)
    rawset(page, "_curSection", title)
    -- Counters attach to the heading itself. Only its text can wait.
    local s = CreateFrame("Frame", nil, page)
    s:SetHeight(WIN.SECTION_H)
    s.isSection = true
    Place(page, s, WIN.SECTION_H, visible)
    WK.OnVisit(page, function()
        s.caption = Text(s, "SECTION", color or COLOR.navText, ns.Upper(title))
        s.caption:SetPoint("TOPLEFT", s, "TOPLEFT", 0, -2)
    end)
    return s
end

-- A text that is there: an empty one stands for "the name says it all".
function WK.Said(text) return text ~= "" and text or nil end

-- Search needs a stable destination and the text, but no font strings or
-- textures. Custom rows can still request the complete surface immediately.
function WK.DrawRow(row)
    if rawget(row, "label") then return end
    local label, hint = row.searchItem.label, row.searchItem.hint
    row.hover = Fill(row, "BACKGROUND", COLOR.menuHover, 0)
    row.hover:SetAllPoints()
    row.label = Body(row, "ROW", COLOR.text, label)
    if hint then
        row.label:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -7)
        row.hint = Body(row, "HINT", COLOR.dim, hint)
        row.hint:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -28)
    else
        row.label:SetPoint("LEFT", row, "LEFT", 8, 0)
    end
    row:SetScript("OnEnter", function(self)
        Paint(self.hover, COLOR.menuHover, WIN.HOVER)
        local info, pause = self.searchItem, WK.HoverPause(self)
        if info.tip or pause then ShowTip(self, info.label, info.tip, pause) end
    end)
    row:SetScript("OnLeave", function(self)
        Paint(self.hover, COLOR.menuHover, 0)
        HideTip(self)
    end)
end

function WK.IndexRow(page, label, tip, hint, visible, height)
    local row = CreateFrame("Button", nil, page)
    hint, tip = WK.Said(hint), WK.Said(tip)
    height = height or (hint and WIN.HINT_H or WIN.ROW_H)
    row:SetHeight(height)
    Place(page, row, height, visible)
    local sItems = rawget(page, "searchItems")
    if not sItems then sItems = {}; rawset(page, "searchItems", sItems) end
    row.searchItem = {
        row = row, label = label, tip = tip, hint = hint, section = rawget(page, "_curSection"), visible = visible,
    }
    sItems[#sItems + 1] = row.searchItem
    if not rawget(page, "pendingControls") then WK.DrawRow(row) end
    return row
end

local function Row(...)
    local row = WK.IndexRow(...)
    WK.DrawRow(row)
    return row
end

-- The highlight and size serve Protection (active or forced) and Holy Paladin tiles too: dimmed only where no tile uses them.
local function ProtTiles()
    return ns.Prot ~= nil and ((ns.Prot.TilesOn and ns.Prot.TilesOn() == true) or (ns.Prot.Active ~= nil and ns.Prot.Active() == true))
end
local function HolyPaladinTile()
    return ns.Healers ~= nil and ns.Healers.SpecOn ~= nil and ns.Healers.SpecOn("PALADIN") == true
end
local function RetShockTile()
    return ns.RetShock ~= nil and ns.RetShock.TileOn ~= nil and ns.RetShock.TileOn() == true
end
-- Holy Shock's card is the one to look at also while it is switched off, for the build that has it.
local function RetShockLook() return not ns.TwistOn() and (RetShockTile() or ns.Intro.SpecKey() == "retShock") end
local function PaladinLookKey()
    if not Paladin() then return nil end
    if ns.AbilityCard and ns.AbilityCard.Chosen("PALADIN") then return "abilityCard" end
    local own = ns.Specs.PlayerPage()
    if own == "prot" or own == "healPaladin" then return own end   -- the played spec's, switched on or off
    local twistOn = ns.TwistOn() or (ns.db ~= nil and ns.db.twist == true)
    if not twistOn and ProtTiles() then return "prot" end
    if RetShockLook() then return "retShock" end
    if not twistOn and HolyPaladinTile() then return "healPaladin" end
    return nil
end

-- What the reminders of a shaman show is the module's own (Reminders.lua, built apart); it may be missing.
local PROC_SOUND = {}
for _, key in ipairs(ns.PROC_SOUNDS) do PROC_SOUND[key] = true end
local REMINDER_KEYS = { globalScale = true, twistScale = true, warningScale = true, combatWarnings = true,
    bannerScale = true, pullOpener = true, combatTimer = true, combatTimerScale = true, realLoot = true, realScale = true,
    pullLight = true, pullScale = true, pullStyle = true,
    totemHint = true, imbueHint = true, imbueSoon = true, totemCoverage = true,
    coverStyle = true, totemCoverSelf = true,
    shamanShield = true, totemRedrop = true, sndTotem = true, sndImbue = true }
local HAMMER_KEYS = { holyCues = true, classDisplays = true, warningsOnly = true, globalScale = true, twistScale = true, twistGlow = true, twistGlowColor = true,
    retShock = true, retVengeance = true, sealChip = true, sealStyle = true, sealScale = true,
    protTaunt = true, protSwift = true, healPaladin = true, hammer = true, exorcism = true, holyWrath = true }
-- Combat log status helpers live in WK to keep Options.lua comfortably inside Lua 5.1 local headroom.
WK.LOG_STATUS = { reload = "LOG_STATUS_RELOAD", filter = "LOG_STATUS_FILTER", timestamps = "LOG_STATUS_TIMESTAMPS",
    unsupported = "LOG_STATUS_UNSUPPORTED", noaddon = "LOG_STATUS_NOADDON", pet = "LOG_STATUS_PET",
    msbt = "LOG_STATUS_MSBT", nsctr = "LOG_STATUS_NSCTR" }
function WK.LogPending()
    if not ns.LogColorsPending then return false end
    local ok, pending = pcall(ns.LogColorsPending)
    return ok and pending == true
end
function WK.LogStatus()
    if not ns.LogStatus then return nil, false end
    local ok, key = pcall(ns.LogStatus)
    if not ok or not ns.Plain(key) then return nil, false end
    -- Read, but from MSBT's or NameplateSCT Reforged's filter: say what differs there (Events.lua, ns.LogForeign).
    if key == nil then
        if not ns.LogForeign then return nil, false end
        local okF, foreign = pcall(ns.LogForeign)
        if not okF or not ns.Plain(foreign) then return nil, false end
        if not (ns.registered and ns.registered.COMBAT_LOG_MESSAGE == true) then return nil, false end
        if foreign == "msbt" or foreign == "nsctr" then return foreign, false end
        if foreign ~= nil then return nil, false end
        return nil, true
    end
    if type(key) ~= "string" or not WK.LOG_STATUS[key] then return nil, false end
    return key, false
end

local function RefreshReminders()
    if ns.Reminders and ns.Reminders.Refresh then ns.Reminders.Refresh() end
end

-- Repaint the sample without rebuilding navigation and the page. A fitted
-- item bar updates its one dynamic label through RefreshScaleLabel.
function WK.RefreshExample(panel)
    for _, other in pairs(winCtx.pages) do
        if other ~= panel then other.dirty = true end
    end
    winCtx.stage:Pick(PAGES[winCtx.shownPage])
    winCtx.stage:Refresh()
    winCtx.window.search.Refresh()
end

-- Two settings that one control sets together.
WK.TWINS = { trinketDamageProcs = "flameWrath", plateTargetGap = "plateDockGap" }
-- Reads and writes one setting; every change repaints the stage. atTarget: the change is also
-- shown once at the target's nameplate, where it will be seen in a fight.
local function Bind(key, atTarget, panel)
    local function get()
        if key == "abilityCard" and ns.AbilityCard and ns.AbilityCard.IsEnabled then
            return ns.AbilityCard.IsEnabled()
        end
        return ns.db[key]
    end
    local function set(value)
        if panel and panel.key == "scale" then ns.Specs.SetHUDScale(key, value) else ns.SetOption(key, value) end
        if WK.TWINS[key] then ns.SetOption(WK.TWINS[key], value)
        elseif WK.missed[key] and value == true and ns.db and ns.db.missCards == false then ns.SetOption("missCards", true) end
        local live = panel and panel:IsVisible() and not CombatLocked()
        -- New cards read these settings directly in Display. They have no
        -- dependencies on talents, event subscriptions or the player's bags.
        if live and not ns.unlocked and panel.key == "messages" and
            (key == "hold" or key == "critScale" or key == "critStyle") then
            if key ~= "hold" then panel.critChoices:Refresh() end
            WK.RefreshExample(panel)
            if atTarget then ns.PreviewSoon() end
            return
        end
        if live and rawget(panel, "examples") and ns.Specs and ns.Specs.Resize then
            local ok, resized = pcall(ns.Specs.Resize, key)
            if not ok then ns.NoteError("resize", resized) end
            if ok and resized then return WK.RefreshExample(panel) end
        end
        if ns.Modules.byKey[key] or key == "warningsOnly" or key == "enabled" or key == "holyCues" then
            if ns.HidePreviewMessages then ns.HidePreviewMessages() end
            if ns.Twist and ns.Twist.HidePreview then ns.Twist.HidePreview() end
            if ns.Reminders and ns.Reminders.HidePreview then ns.Reminders.HidePreview() end
            if ns.Specs and ns.Specs.HidePreview then ns.Specs.HidePreview(ns.unlocked == true) end
        end
        ns.ApplyEvents()
        ns.Twist.Apply()
        if REMINDER_KEYS[key] or key == "classDisplays" or key == "warningsOnly" then RefreshReminders() end
        -- The spec features take a change at once: their tiles' places and size, what they build (Specs.lua).
        if ns.Specs and ns.Specs.OnOption then pcall(ns.Specs.OnOption, key) end
        -- Refresh Hammer/Exorcism/Holy Wrath and MeleeRange after Specs.OnOption so Prot taunt anchors
        -- already have their updated scale and width.
        if HAMMER_KEYS[key] and ns.Hammer and ns.Hammer.Update then pcall(ns.Hammer.Update) end
        if (key == "globalScale" or key == "scale" or key == "twistScale" or key == "gearProcScale"
            or key == "tankCdScale" or key == "warningScale" or key == "bannerScale"
            or key == "combatTimerScale" or key == "combatTimerStyle" or key == "combatTimerTenths"
            or key == "consumableScale" or key == "trinketScale" or key == "rdBarScale" or key == "pullScale"
            or key == "realScale" or key == "lootFeedScale" or key == "dotScale") then
            if ns.PlaceAnchor then pcall(ns.PlaceAnchor) end
            ns.UI.Unlock.ReflowDocks()
            if ns.unlocked then pcall(ns.UI.Unlock.RefreshToolbar) end
        end
        if (key == "globalScale" or key == "twistScale" or key == "warningScale")
            and ns.MeleeRange and ns.MeleeRange.Place then pcall(ns.MeleeRange.Place) end
        if (key == "unlockGrid" or key == "unlockSnap" or key == "unlockDock" or key == "unlockDockGap") then
            pcall(ns.UI.Unlock.DrawGrid)
            pcall(ns.UI.Unlock.RefreshToolbar)
        end
        if key == "minimap" and ns.MinimapButton then ns.MinimapButton.Refresh() end
        -- Another font: the windows' running text follows it (Media.lua, ns.SetBodyFont).
        if key == "font" then ns.RefreshBodyFonts() end
        -- Switched off or on: the combat log's hint above the chat goes or comes (Events.lua).
        -- A proc sound alone keeps the log watched too (Core.lua, ns.ProcsOn).
        if (key == "enabled" or key == "procModule" or key == "classDisplays" or key == "combatWarnings" or key == "missCards" or key == "warningsOnly" or WK.missed[key]
            or key == "windfury" or key == "seals" or key == "plateOverpower" or PROC_SOUND[key]) and ns.RefreshLogHint then ns.RefreshLogHint() end
        if live and panel.key == "scale" then WK.RefreshExample(panel) else ns.OptionsChanged() end
        if atTarget then ns.PreviewSoon() end
    end
    return get, set
end

local function ToggleRow(page, key, label, tip, hint, visible)
    hint = WK.Said(hint)
    local row = WK.IndexRow(page, label, tip, hint, visible)
    row.searchItem.toggle = true
    WK.OnVisit(page, function()
        local toggle = Toggle(row, Bind(key))
        row.control = toggle
        toggle:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        if hint and row.hint then
            row.hint:SetPoint("TOPRIGHT", row, "TOPRIGHT", -(8 + 40 + 16), -28)
            row.hint:SetJustifyH("LEFT")
            row.hint:SetWordWrap(false)
        end
        row:SetScript("OnClick", function() toggle:Flip() end)
    end)
    row.setting = key
    if key then WK.labels[key] = label end
    return row
end

-- quiet: the setting is not about the messages at the target, so none is shown there for it.
local function SliderRow(page, key, label, tip, min, max, step, format, quiet, hint, visible)
    hint, tip = WK.Said(hint), WK.Said(tip)
    local defVal = ns.FreshOf(key)
    local fullTip = tip
    if type(defVal) == "number" and L.SLIDER_RESET_TIP then
        if type(tip) == "function" then
            fullTip = function()
                local t = tip()
                return t and (t .. "\n" .. L.SLIDER_RESET_TIP) or L.SLIDER_RESET_TIP
            end
        else
            fullTip = tip and (tip .. "\n" .. L.SLIDER_RESET_TIP) or L.SLIDER_RESET_TIP
        end
    end
    local row = WK.IndexRow(page, label, fullTip, hint, visible)
    row.searchItem.format, row.searchItem.range = format, { min, max }
    if rawget(page, "examples") then row.stageExample = page.examples[key] end
    WK.OnVisit(page, function()
        local get, set = Bind(key, not quiet, page)
        local slider = Slider(row, min, max, step, format, get, set, defVal)
        if hint then
            -- Keep slider & value aligned with the label on the upper line so the hint runs below the bar.
            slider.value:SetPoint("RIGHT", row, "TOPRIGHT", -8, -16)
            slider:SetPoint("RIGHT", slider.value, "LEFT", -8, 0)
            row.label:ClearAllPoints()
            row.label:SetPoint("LEFT", row, "TOPLEFT", 8, -16)
            row.hint:ClearAllPoints()
            row.hint:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -32)
            row.hint:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -32)
            row.hint:SetJustifyH("LEFT")
            row.hint:SetWordWrap(false)
        else
            slider.value:SetPoint("RIGHT", row, "RIGHT", -8, 0)
            slider:SetPoint("RIGHT", slider.value, "LEFT", -8, 0)
        end
        row.slider, row.control = slider, slider
    end)
    row.setting = key
    return row
end

local function AnchorSegments(row, segments, hint)
    row.control = segments
    if hint then
        -- Wide choices leave too little space beside them for the translated hint.
        -- Put it below the controls, across the row, with its own vertical space.
        segments:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -4)
        row.hint:ClearAllPoints()
        row.hint:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -34)
        row.hint:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -34)
        row.label:ClearAllPoints()
        row.label:SetPoint("LEFT", row, "TOPLEFT", 8, -18)   -- beside the choices' middle
        row.hint:SetJustifyH("LEFT")
        row.hint:SetWordWrap(false)
    else
        segments:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    end
end

local function SegmentRow(page, key, label, tip, width, choices, atTarget, hint, visible, get, set)
    hint = WK.Said(hint)
    local row = WK.IndexRow(page, label, tip, hint, visible, hint and WIN.HINT_H or nil)
    row.searchItem.choices, row.searchItem.get = choices, get
    WK.OnVisit(page, function()
        local example = rawget(page, "examples") and page.examples[key]
        if not get then get, set = Bind(key, atTarget, example and page) end
        if example then
            local apply = set
            set = function(value)
                WK.SelectExample(row.control, true)
                apply(value)
            end
            row:SetScript("OnClick", function() WK.SelectExample(row.control) end)
        end
        AnchorSegments(row, Segments(row, width, choices, get, set), hint)
        if example then row.control.example = example end
    end)
    row.setting = key
    if key then WK.labels[key] = label end
    return row
end

-- A choice from a list: the picker on the right of its row. When the row carries a hint, place the
-- picker top-right and run the hint underneath it across the row (as SegmentRow does). shown: what stands as chosen, where
-- that is not the setting as it is saved.
local function PickerRow(page, key, label, tip, entries, hint, shown)
    hint = WK.Said(hint)
    local row = WK.IndexRow(page, label, tip, hint, nil, hint and WIN.HINT_H or nil)
    row.searchItem.entries = entries
    WK.OnVisit(page, function()
        local get, set = Bind(key)
        -- Not audible: choosing closes the list.
        AnchorSegments(row, Picker(row, WIN.PICKER_W, entries, shown or get, set, false), hint)
        row:SetScript("OnClick", function() row.control:ToggleList() end)
    end)
    row.setting = key
    if key then WK.labels[key] = label end
    return row
end

-- Enumerate each shared library only on opening its picker. Keep it until
-- the settings window closes so a second choice doesn't fetch it again.
local listed = {}
local function Listed(gather)
    return function()
        if not listed[gather] then listed[gather] = gather() end
        return listed[gather]
    end
end

local function FontRow(page)
    local row = WK.IndexRow(page, L.FONT, L.FONT_TIP)
    row.searchItem.font = true
    WK.OnVisit(page, function()
        local get, set = Bind("font", true)
        row.control = Picker(row, WIN.PICKER_W, Listed(ns.FontList), get, set, false, true)
        row.control:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row:SetScript("OnClick", function() row.control:ToggleList() end)
    end)
    row.setting = "font"
    return row
end

-- A sound: the picker, and a button to hear what is chosen once more (dimmed while set to "none").
local function SoundControls(row, key)
    local get, set = Bind(key)
    local picker = Picker(row, WIN.PICKER_W - 24, Listed(ns.SoundList), get, set, true)
    picker:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    local play = Button(row, L.PLAY, 28, false, function()
        local chosen = get()
        if chosen and chosen ~= "none" then ns.PlaySoundKey(chosen) end
    end)
    play:SetPoint("RIGHT", picker, "LEFT", -4, 0)
    WK.buttons[play] = nil
    play:SetSize(28, WIN.BTN_H)
    UI.Action(play, "play", "only", 12)
    function play:Refresh()
        local chosen = get()
        self:SetSize(28, WIN.BTN_H)
        self:SetAlpha((chosen and chosen ~= "none") and 1 or 0.35)
    end
    TrackWidget(play)
    row.play, row.control = play, picker
    row:SetScript("OnClick", function() picker:ToggleList() end)
end

local function SoundRow(page, key, label, tip, visible)
    local row = WK.IndexRow(page, label, tip or L.SND_TIP, nil, visible)
    row.searchItem.sound = true
    WK.OnVisit(page, function() SoundControls(row, key) end)
    row.setting = key
    if key then WK.labels[key] = label end
    return row
end

local function Pixels(v) return ("%d px"):format(v) end
-- As the client's language writes them: "1.6 s" and "100%", in German "1,6 s" and "100 %".
local function Percent(v) return ("%d%s%%"):format(math.floor(v * 100 + 0.5), L.PERCENT_GAP or "") end
local function Seconds(v) return (("%.1f s"):format(v):gsub("%.", L.NUMBER_DOT or ".", 1)) end

-- A feature's only size slider lives under Layout. Its page links there
-- and the same mapping provides the slider's example in the other direction.
WK.scaleForPage = {
    look = "twistScale", scale = "scale", combatGuard = "warningScale", combatTimer = "combatTimerScale",
    pull = "pullScale", pullOpener = "bannerScale", raidDebuffs = "rdBarScale", consumables = "consumableScale",
    trinkets = "trinketScale", raidAssist = "gearProcScale", realLoot = "realScale", lootFeed = "lootFeedScale",
}

-- A page's title in the title face, the switch of its module right behind it, its tabs at the right end or,
-- where they do not fit there, in lines of their own below; and a line only while the module rests.
local function BuildPageHead(parent)
    local h = CreateFrame("Frame", nil, parent)
    h:SetPoint("TOPLEFT", parent, "TOPLEFT", WIN.NAV_W + WIN.PAD, -WIN.HEADER_H)
    h:SetSize(WIN.PAGE_W, WIN.HEAD_H)
    h.title = Text(h, "PAGE_TITLE", COLOR.text, "")
    h.title:SetWordWrap(false)
    h.title:SetPoint("LEFT", h, "TOPLEFT", 0, -18)
    h.power = ns.Modules.BuildPower(h, { Toggle = Toggle, Bind = Bind })
    h.power:SetPoint("LEFT", h.title, "RIGHT", 14, 0)
    h.note = Body(h, "HINT", COLOR.dim, "")
    h.note:SetJustifyH("LEFT")
    local bar = CreateFrame("Frame", nil, h)
    bar.btns = {}
    h.subBar = bar

    local sizeLink
    local function OfferSize(key)
        if not key then
            if sizeLink then sizeLink:Hide() end
            return
        end
        if not sizeLink then
            sizeLink = GhostButton(h, "", 128, function(b)
                HideTip(b)
                WK.OpenSize(b.sizeKey)
            end, L.NAV_LAYOUT .. " › " .. L.PAGE_SCALE)
            sizeLink:SetPoint("RIGHT", h, "TOPRIGHT", 0, -18)
            h.sizeLink = sizeLink
        end
        sizeLink.sizeKey = key
        local title = L.SCALE .. "  " .. Percent(ns.db[key] or 1)
        if sizeLink.word ~= title or sizeLink.typeSize ~= WIN.BUTTON then
            sizeLink.word, sizeLink.typeSize = title, WIN.BUTTON
            sizeLink.label:SetText(title)
            sizeLink:SetSize(4 * math.ceil((UI.TextWidth(sizeLink.label) + 48) / 4), WIN.BTN_H)
            UI.Action(sizeLink, "grid")
        end
        sizeLink:SetShown(UI.TextWidth(h.title) + 76 + sizeLink:GetWidth() <= WIN.PAGE_W)
    end

    -- On long item pages the second task may be a whole screen away.
    -- One reversible shortcut follows the measured heading, including when
    -- the player scrolls by wheel, filters a list or changes the text size.
    local jump
    function h:UpdateJump(page, limit)
        local target = math.min(limit, rawget(page, "jumpY") or 0)
        OfferSize(target <= 0 and bar.count == 0 and WK.scaleForPage[page.key])
        if target <= 0 or bar.count > 0 then
            if jump then jump:Hide() end
            return
        end
        if not jump then
            jump = GhostButton(self, "", 100, function(b)
                ns.EndMenuInput()
                b.page.scroll = b.dest
                b.page.viewport:Fit()
            end)
            jump:SetPoint("RIGHT", self, "TOPRIGHT", 0, -18)
            self.jump = jump
        end
        local up = page.scroll >= target
        local title = up and L.V1_BACK_TOP or page.jumpLabel
        jump.page, jump.dest = page, up and 0 or target
        if jump.word ~= title or jump.typeSize ~= WIN.BUTTON then
            jump.word, jump.typeSize = title, WIN.BUTTON
            jump.label:SetText(title)
            jump:SetSize(4 * math.ceil((UI.TextWidth(jump.label) + 48) / 4), WIN.BTN_H)
            UI.Action(jump, up and "up" or "down")
        end
        jump:Show()
    end

    local function Tab(i)
        local b = bar.btns[i]
        if b then return b end
        b = CreateFrame("Button", nil, bar)
        b:SetHeight(WIN.TAB_H)
        b.fill = Fill(b, "BACKGROUND", COLOR.selected, 0, 1)
        b.fill:SetPoint("TOPLEFT", WIN.SEG_INSET, -WIN.SEG_INSET)
        b.fill:SetPoint("BOTTOMRIGHT", -WIN.SEG_INSET, WIN.SEG_INSET)
        b.label = Text(b, "BUTTON", COLOR.dim, "")
        b.label:SetPoint("CENTER")
        b.label:SetWordWrap(false)
        UI.SetupChoice(b, true)
        b:SetScript("OnClick", function(self)
            WIN.LAST_SUB[self._group] = self._index
            OpenPage(self._index)
        end)
        bar.btns[i] = b
        return b
    end

    function h:ShowPage(page)
        self.pageKey = page.key
        if rawget(self, "allClasses") then self.allClasses:Hide() end
        if jump then jump:Hide() end
        if sizeLink then sizeLink:Hide() end
        if rawget(self, "fitHint") then self.fitHint:Hide() end
        local def = ns.Modules.ForPage(page)
        self.def = def or false
        local sg = WIN.SUB_OF[page.key]
        self.power:Refresh(def or false)
        local n = 0
        for _, tab in ipairs(sg and sg.tabs or {}) do
            local index, p = WK.IndexOf(tab[1])
            if p and PageShown(p) then
                n = n + 1
                local b = Tab(n)
                b._group, b._index, b._tabKey = sg.key, index, tab[1]
                b.label:SetText(WK.TabName(tab, p))
                UI.PaintChoice(b, tab[1] == page.key)
            end
        end
        bar.count = n > 1 and n or 0
        local headName = (sg and bar.count > 0 and not sg.tabTitle) and sg.name or (def and ns.Modules.Name(def)) or (sg and sg.name) or page.name
        self.title:SetText(ns.Upper(headName))
        for i, b in ipairs(bar.btns) do b:SetShown(i <= bar.count) end
        bar:SetShown(bar.count > 0)
        self:Show()
        return self:Fit()
    end

    -- Lays the head out in the face and size that stand now; returns its height.
    function h:Fit()
        local height = WIN.HEAD_H
        if bar.count > 0 then
            local widths, total = {}, 0
            for i = 1, bar.count do
                widths[i] = 2 * math.ceil((UI.TextWidth(bar.btns[i].label) + 24) / 2)
                total = total + widths[i]
            end
            local beside = WIN.PAGE_W - UI.TextWidth(self.title) - (self.def and 60 or 14) - 16
            local own = total > beside
            bar:ClearAllPoints()
            bar:SetPoint(own and "TOPLEFT" or "TOPRIGHT", self, own and "TOPLEFT" or "TOPRIGHT", 0, own and -WIN.HEAD_H or -4)
            local x, line, widest = 0, 0, 0
            for i = 1, bar.count do
                if x > 0 and x + widths[i] > WIN.PAGE_W then x, line = 0, line + 1 end
                local b = bar.btns[i]
                b:SetSize(widths[i], WIN.TAB_H)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", bar, "TOPLEFT", x, -line * WIN.TAB_H)
                x = x + widths[i]
                widest = math.max(widest, x)
            end
            bar.lineCount = own and line + 1 or 0
            bar:SetSize(widest, (line + 1) * WIN.TAB_H)
            if own then height = height + (line + 1) * WIN.TAB_H + 12 end
        end
        local note = self.def and ns.Modules.Summary(self.def) or nil
        self.note:SetShown(note ~= nil)
        if note then
            self.note:SetText(note)
            local lines = WK.TextHeight(self.note, WIN.PAGE_W, WIN.HINT)
            self.note:ClearAllPoints()
            self.note:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -height + 2)
            height = height + lines + 8
        end
        self:SetHeight(height)
        return height
    end
    return h
end

-- Visual overhang around a spec sample's base size (glow room, auxiliary top labels such as SPEAR/NOVA/TRAP/SNAP,
-- and visible bottom chips) so large tile scales never clip against the open preview strip or Class Guide scene boxes.
local function SpecExtent(sample)
    local extent = rawget(sample, "Extent")
    if type(extent) == "function" then
        local okE, l, r, top, bot = pcall(extent, sample)
        if okE then
            return PlainNum(l) and l or 0, PlainNum(r) and r or 0,
                PlainNum(top) and top or 0, PlainNum(bot) and bot or 0
        end
    end
    local t = rawget(sample, "tile")
    local S = ns.Specs
    local C = S and S.TILE or {}
    if type(t) ~= "table" then
        if rawget(sample, "Scale") == nil and S and S.GlowRoom then
            local s1, u1 = S.GlowRoom(C.ICON_W or 46, C.H or 34)
            local s2, u2 = S.GlowRoom(C.H or 34, C.H or 34)
            local side, up = math.max(s1, s2), math.max(u1, u2)
            return side, side, up, up
        end
        return 0, 0, 0, 0
    end
    local side, up = 0, 0
    if S and S.GlowRoom then
        local s1, u1 = S.GlowRoom(C.ICON_W or 46, C.H or 34)
        local s2, u2 = S.GlowRoom(C.H or 34, C.H or 34)
        side, up = math.max(s1, s2), math.max(u1, u2)
    end
    local padL, padR, padT, padB = side, side, up, up
    -- A side field's word over it (a state word; SPEAR, NOVA, TRAP and SNAP have
    -- none, their modules set label = false): read as the field's own, never the pretend client's stand-in.
    local aux = rawget(t, "spear") or rawget(t, "nova") or rawget(t, "trap") or rawget(t, "snap")
    local auxLabel = type(aux) == "table" and rawget(aux, "label") or nil
    if type(auxLabel) == "table" and aux.IsShown and aux:IsShown() and auxLabel.IsShown and auxLabel:IsShown() then
        local _, auxTop = 0, 0
        if S and S.GlowRoom then _, auxTop = S.GlowRoom(C.H or 34, C.H or 34) end
        padT = math.max(padT, auxTop + (C.LABEL_ROW or C.LABEL_H or 14) + 2)
    end
    for _, key in ipairs({ "rendWin", "dumpWrap", "flameWin", "scorchWin", "painWin", "plagueWin",
        "readyWrap", "deathDangerWrap", "sliceWin", "rupWin", "hemoWin" }) do
        local chip = t[key]
        if chip and chip.IsShown and chip:IsShown() and (not chip.GetAlpha or chip:GetAlpha() > 0) then
            padB = math.max(padB, (t.belowGap or 4) + (C.TAG_H or 16) + 2)
            break
        end
    end
    for _, key in ipairs({ "noBrand", "immo", "sfShadow", "sfFire" }) do
        local chip = t[key]
        local win = type(chip) == "table" and chip.win or nil
        if win and win.IsShown and win:IsShown() then
            padB = math.max(padB, (t.belowGap or 4) + (C.TAG_H or 16) + 2)
            break
        end
    end
    return padL, padR, padT, padB
end

-- The stand-in nameplate of the samples: a page can show cards without an enemy anywhere near. As wide as the player's own
-- are: beside a smaller one a card looked further away than it stands in a fight.
function WK.SamplePlate(parent, label, fraction)
    local plate = CreateFrame("Frame", nil, parent)
    local ground, health = Fill(plate, "BACKGROUND", COLOR.plate), Fill(plate, "ARTWORK", COLOR.health)
    function plate:Fit()
        local w, inset = ns.PlateSize()
        self:SetSize(w, WIN.PLATE_H)
        ground:ClearAllPoints()
        ground:SetPoint("TOPLEFT", inset, 0)
        ground:SetPoint("BOTTOMRIGHT", -inset, 0)
        health:ClearAllPoints()
        health:SetPoint("TOPLEFT", inset + 1, -1)
        health:SetPoint("BOTTOMLEFT", inset + 1, 1)
        health:SetWidth(math.floor((w - 2 * inset) * (fraction or 0.62) + 0.5))
    end
    plate:Fit()
    local name = plate:CreateFontString(nil, "OVERLAY")
    ns.SetFont(name, UI.TYPE.WORD, "OUTLINE")
    -- On the plate's middle and as wide as the name is, as on a nameplate in the game.
    name:SetPoint("CENTER", plate, "CENTER", 0, 0)
    name:SetWordWrap(false)
    function plate:Name(text) name:SetText(text or L.DUMMY) end
    plate:Name(label)
    return plate
end

-- Bounds of one card relative to the centre of its plate.
function WK.CardBox(card, slot, compact)
    local k = ns.MessageScale()
    local size = compact and ns.COMPACT_SIZE or ns.MESSAGE_SIZE
    -- Its anchor on the plate, the offset in the card's units.
    local point, rel, ox, oy = ns.MessageAnchor(slot, compact)
    local plateW = ns.PlateSize()
    local ax = (rel == "RIGHT" and plateW / 2 or (rel == "LEFT" and -plateW / 2 or 0)) + ox * k
    local ay = (rel == "TOP" and WIN.PLATE_H / 2 or 0) + oy * k
    local left = ax - (point == "RIGHT" and size[1] or (point == "BOTTOM" and size[1] / 2 or 0)) * k
    local bottom = ay - (point == "BOTTOM" and 0 or size[2] / 2) * k
    local x0, y0, x1, y1 = ns.MessageBox(card)
    return left + x0 * k, bottom + y0 * k, left + x1 * k, bottom + y1 * k
end

-- The stage: the very frames a fight shows, always there where a page has any.
local STAGE_W = WIN.PAGE_W
local function BuildStage(parent)
    local s = UI.PreviewStage(parent)
    s.isStage = true
    s:SetPoint("TOPLEFT", parent, "TOPLEFT", WIN.NAV_W + WIN.PAD, -WIN.HEADER_H - WIN.HEAD_H)
    s:FitScene(STAGE_W, WIN.STAGE_H)

    -- On Sizes, the combat UI is measured in UIParent units even when the
    -- settings window is doubled. Say when a sample no longer fits at 1:1.
    function s:FitSize(want, limit)
        local head = winCtx.pageHead
        if self.sizing or self.specPage and self.specPage.key == "platePlacement" then
            want = want / winCtx.scale
            if want > limit and not rawget(head, "fitHint") then
                head.fitHint = Body(head, "HINT", COLOR.dim, L.SCALE_PREVIEW_FIT)
                head.fitHint:SetPoint("LEFT", head.title, "RIGHT", 14, 0)
            end
            if rawget(head, "fitHint") then head.fitHint:SetShown(want > limit) end
        elseif rawget(head, "fitHint") then
            head.fitHint:Hide()
        end
        return math.min(want, limit)
    end

    -- Visiting a class or a list does not need a nameplate or any damage cards.
    local world, singleCommand
    local function BuildCards()
        world = CreateFrame("Frame", nil, s)
        world:SetSize(10, 10)
        s.world, s.plate, s.samples = world, WK.SamplePlate(world, nil, 0.63), {}
        s.plate:SetPoint("CENTER", world, "CENTER", 0, 0)
        singleCommand = ns.Sample("command")
        singleCommand.still = true
        for slot, kind in ipairs({ "seal", "windfury" }) do
            local f = ns.NewMessage(world)
            f:SetFrameStrata(parent:GetFrameStrata())
            f:SetFrameLevel(world:GetFrameLevel() + 5)
            local payload = ns.Sample(kind)
            payload.still = true
            s.samples[slot] = { frame = f, kind = kind, payload = payload }
        end
    end

    function s:ShowScene(on)
        self:SetShown(on)
        local bar = rawget(self, "wordBar")
        if bar then bar:SetShown(on and self.words ~= false) end
    end

    -- Which samples a page shows: a spec's card (its own page, or the Tile look page), else the plate. words: what that card
    -- can say (S.WORDS), on its own page.
    local specSamples, asOn, early, none, dim = {}, nil, false, "", false
    s.specPage, s.scene, s.words = false, false, false
    -- A tile's example is asked as if it stood, also while it rests.
    local function Ask(fn, ...) return ns.Intro.Ask(asOn, fn, ...) end
    local function Can(d)
        if early then return false end
        if not d.when then return true end
        local ok, can = Ask(d.when)
        if not ok then ns.NoteError("words " .. tostring(s.specPage.key), can) end
        return ok and can
    end
    -- none: what stands in the place of its words where it has not one; dim: a tile no fight shows is there to look at.
    local function Settle()
        local I, key = ns.Intro, s.specPage and s.specPage.key
        asOn, early = key and I.AsOn(key) or nil, key and I.TooEarly(key) or false
        none, dim = "", asOn ~= nil
        local list = key and ns.Specs.WORDS[key]
        if not list then return end
        for _, d in ipairs(list) do if Can(d) then return end end
        local text, away = I.NoWord(key)
        none, dim = text, dim or away
    end
    function s:Pick(page)
        local foe = self:Place(page.key).foe
        self.foe = foe and (rawget(L, foe) or foe)
        self.sizing = page.key == "scale"
        if self.sizing then
            local panel = winCtx.pages[winCtx.shownPage]
            local selected = rawget(panel, "exampleControl") or panel.cards.slider
            local visible = selected:GetParent().searchItem.visible
            if visible and not visible() then selected = panel.cards.slider end
            if rawget(panel, "exampleControl") ~= selected then WK.SelectExample(selected, true) end
            page = selected.example
        elseif page.key == "placement" then
            local selected = rawget(winCtx.pages[winCtx.shownPage], "exampleControl")
            if selected and ns.Plates and ns.Plates.Supported() then page = selected.example end
        end
        -- The Ret tab also configures the seal and Vengeance on Holy Shield builds.
        local protRet = page.key == "seals" and Paladin() and ns.Prot and ns.Prot.Active()
            and ns.Specs.Has("holyShield") and not ns.TwistOn()
        local palLook = protRet and "prot" or page.key == "look" and PaladinLookKey() or nil
        local retShockStage = page.key == "seals" and Paladin() and RetShockLook()
        self.sealsOnly = page.key == "seals"
        self.cardsElsewhere = page.key ~= "messages"
        local spec = page.spec
        if page.key == "classExtras" and PlayerClass() == "HUNTER" then spec = nil end
        -- No Windfury and no seals for a caster's or a healer's build: its proc cards are those of its items.
        if WK.CARD_PAGES[page.key] and not page.tile and ns.RaidAssist and ns.RaidAssist.ItemProcSample
            and (not ns.Intro.H.SwingCards() or (self.sizing or page.key == "placement") and ns.db.windfury == false and not ns.SealPreviewKind(true)) then
            spec = { key = "itemProcs", sample = ns.RaidAssist.ItemProcSample }
        end
        if not spec and page.key == "reminders" and ns.Enhancement and ns.Enhancement.Sample then
            spec = { key = "enhancement", sample = ns.Enhancement.Sample }
        end
        if not spec and (palLook == "retShock" or retShockStage) and ns.RetShock and ns.RetShock.Sample then
            spec = { key = "retShock", sample = function(host) return ns.RetShock.Sample(host, true) end }
        elseif not spec and palLook and ns.Specs and ns.Specs.pages then
            for _, p in ipairs(ns.Specs.pages) do
                if p.key == palLook and p.sample then spec = p; break end
            end
        elseif not spec and page.tile and Paladin() then
            spec = { key = "seals", sample = ns.TwistJudge.WordSample }
        elseif not spec and page.tile and ns.Specs and ns.Specs.TilePage then
            spec = ns.Specs.TilePage()
        end
        self.specPage = spec and spec.sample and spec or false
        -- The look's page needs its room: there the card stands in the scene without its words.
        local words = not self.sizing and page.key ~= "placement" and spec and ns.Specs.WORDS[spec.key] or false
        self.scene, self.words = words ~= false, page.key ~= "look" and words
        Settle()
        if self.words then self:PlayWords() end
    end

    -- The enemy over the card, with the card of this class's that a fight puts beside its nameplate.
    local GUIDE_KEY = { seals = "ret", retShock = "ret", enhancement = "enh", warriorTanking = "warriorTank", druidTanking = "bear" }
    local function SceneCard(key)
        for _, class in ipairs(ns.ClassGuide.classes) do
            for _, spec in ipairs(class.specs) do
                if spec.key == (GUIDE_KEY[key] or key) then return spec.scene.cards and spec.scene.cards[1], class.group end
            end
        end
    end
    function s:ShowTarget(on)
        local t = rawget(self, "target")
        if not on then if t then t:Hide() end return end
        if not t then
            t = CreateFrame("Frame", nil, self)
            t:SetAllPoints(self)
            t.plate = WK.SamplePlate(t, nil, 0.63)
            t.card = ns.NewMessage(t)
            t.card:SetFrameStrata(parent:GetFrameStrata())
            t.card:SetFrameLevel(t:GetFrameLevel() + 5)
            self.target = t
        end
        t:Show()
        t.plate:Fit()
        t.plate:Name(self.foe)
        local function Stand(x)
            t.plate:ClearAllPoints()
            t.plate:SetPoint("CENTER", t, "TOP", math.floor(x + 0.5), -WIN.SCENE_PLATE)
        end
        local card, group = SceneCard(self.specPage.key)
        if type(card) == "function" then card = card() end
        local kind = type(card) == "string" and card or "spec"
        -- Where a fight would show it with the settings as they are.
        local shown = card ~= nil and not ns.ClassGuide.Lacks(card, self.specPage.key == "enhancement" and "reminders" or self.specPage.key)
        if kind == "spec" then shown = shown and (not card.on or card.on(ns.db) == true)
        else
            shown = shown and ns.ProcCardsOn(ns.db) and not (kind == "windfury" and ns.db.windfury == false)
                and not (kind == "seal" and not ns.SealPreviewKind(true))
        end
        t.card:SetShown(shown)
        if not shown then return Stand(WIN.SCENE_X) end
        local payload
        if kind == "spec" then
            payload = { icon = UI.SpellTexture(card.icon), title = card.title, sub = card.sub, text = card.text,
                color = card.color == "class" and UI.ClassColor(group) or card.color }
        else
            payload = ns.Sample(kind == "seal" and ns.SealPreviewKind(true) or kind)
            payload.icon = ns.previewIcon
        end
        payload.still = true
        ns.AnchorMessage(t.card, 1, t.plate)
        t.card:SetScale(ns.MessageScale())
        ns.FillMessage(t.card, kind, payload)
        -- Beside a wide nameplate the card needs the room: the two of them stand as far over as it takes.
        local x0, _, x1 = WK.CardBox(t.card, 1)
        local half = STAGE_W / 2 - WIN.STAGE_PAD
        Stand(math.max(math.min(WIN.SCENE_X, half - x1), -half - x0))
    end

    -- The words the card can say, played one after the other: as they come in a fight, each with what it tells. A click
    -- holds one, a second click lets them run on. They stand still in a fight and with the animations off.
    local HOLD, at, held, turn, waits, motion = 3.2, 1, false, 0, false, nil
    local Word = ns.Specs.SaidWord
    local function Say()
        local list, bar = s.words, s.wordBar
        local d, count = list[at], 0
        for _, entry in ipairs(list) do if Can(entry) then count = count + 1 end end
        local x = count > 1 and WIN.CHIP_H + 6 or 0
        bar.play:SetShown(count > 1)
        if count == 0 then d = nil end   -- a build without any: the page's example alone
        -- All of them, not up to the first that this page or build has none for.
        for i, chip in pairs(bar.chips) do chip:SetShown(list[i] ~= nil and Can(list[i])) end
        for i, entry in ipairs(list) do
            if Can(entry) then
                local chip = bar.chips[i] or bar:NewChip(i)
                chip.label:SetText(Word(entry))
                chip:SetWidth(2 * math.ceil(UI.TextWidth(chip.label) / 2) + 20)
                chip:ClearAllPoints()
                chip:SetPoint("TOPLEFT", bar, "TOPLEFT", x, 0)
                chip:Paint(i == at and (entry.palette or "wait"))
                chip:Show()
                x = x + chip:GetWidth() + 4
            end
        end
        bar.note:SetText(d and d.text or none)
        bar.note:ClearAllPoints()
        bar.note:SetPoint("TOPLEFT", bar, "TOPLEFT", 2, -(d and WIN.CHIP_H or 0) - 6)
        bar.play:Paint(held)
        local sample = s.activeSample
        if sample and rawget(sample, "Say") then
            local ok, err = Ask(sample.Say, d)
            if not ok then ns.NoteError("words " .. tostring(s.specPage.key), err) end
        end
    end
    -- Where they do not play, the card stands on a word it frames: what the look's page sets is to be seen on it.
    local function Rest()
        local sample = s.activeSample
        if not (sample and rawget(sample, "Say")) then return end
        local ok, err = Ask(sample.Say, ns.Specs.BestWord(s.specPage.key, Can))
        if not ok then ns.NoteError("words " .. tostring(s.specPage.key), err) end
    end
    local function Next()
        for _ = 1, #s.words do
            at = at % #s.words + 1
            if Can(s.words[at]) then return end
        end
    end
    local function Run()
        turn = turn + 1
        local mine = turn
        waits = not held and s.words ~= false
        if not waits then return end
        ns.After(HOLD, function()
            if mine ~= turn then return end
            waits = false
            if held or not s.words or not s:IsVisible() then return end
            if not CombatLocked() then Next(); s:Refresh() end
            Run()
        end)
    end
    function s:PlayWords()
        if not rawget(self, "wordBar") then self.BuildWords() end
        -- Animations switched off or on meanwhile: they stand or run, whatever was held before.
        if motion ~= ns.db.softMotion then motion, held = ns.db.softMotion, not ns.db.softMotion end
        if self.wordsFor == self.specPage.key and self.words[at] and Can(self.words[at]) then
            if not waits then Run() end   -- back from a page without words, where they had come to rest
            return
        end
        self.wordsFor, held = self.specPage.key, not ns.db.softMotion
        -- The first one that asks for something is the first to be seen, else the first this build has.
        local first, due
        for i, d in ipairs(self.words) do
            if Can(d) then first = first or i; if d.palette ~= "wait" then due = due or i end end
        end
        at = due or first or 1
        Run()
    end
    s:HookScript("OnShow", Run)
    function s.BuildWords()
        local bar = CreateFrame("Frame", nil, parent)
        bar:SetSize(WIN.PAGE_W, WIN.WORDS_H - WIN.GAP)
        bar.chips = {}
        bar.note = Body(bar, "BODY", COLOR.text)
        bar.note:SetJustifyH("LEFT")
        local function Key(click)
            local b = CreateFrame("Button", nil, bar)
            b:SetHeight(WIN.CHIP_H)
            b.ground = Fill(b, "BACKGROUND", COLOR.box)
            b.ground:SetAllPoints()
            b:SetScript("OnClick", function() click(b); s:Refresh(); Run() end)
            b:SetScript("OnEnter", function(self)
                self.over = true
                self:Tone()
                if rawget(self, "tip") then UI.ShowTip(self, self.tip, "") end
            end)
            b:SetScript("OnLeave", function(self) self.over = false; self:Tone(); UI.HideTip() end)
            return b
        end
        function bar:NewChip(i)
            local chip = Key(function() if at == i and held then held = false else at, held = i, true end end)
            chip.label = chip:CreateFontString(nil, "OVERLAY")
            ns.SetFont(chip.label, 14, "")
            chip.label:SetPoint("CENTER", 0, UI.FigureDrop(14))
            chip.line = Fill(chip, "ARTWORK", COLOR.text)
            chip.line:SetHeight(2)
            chip.line:SetPoint("BOTTOMLEFT")
            chip.line:SetPoint("BOTTOMRIGHT")
            function chip:Tone()
                -- The one that stands wears its plaque's colours, as on the card.
                local plaque = self.palette and ns.Specs.Kit().PLAQUES[self.palette]
                local fill = plaque and plaque.fill
                local ground = fill or (plaque or self.over) and COLOR.hover or COLOR.box
                Tint(self.label, plaque and self.palette ~= "wait" and plaque.text or (plaque or self.over) and COLOR.text or COLOR.dim)
                self.ground:SetColorTexture(ground[1], ground[2], ground[3], 1)
                self.line:SetShown(plaque ~= nil and not fill)
            end
            function chip:Paint(palette) self.palette = palette or nil; self:Tone() end
            self.chips[i] = chip
            return chip
        end
        bar.play = Key(function() held = not held end)
        bar.play:SetWidth(WIN.CHIP_H)
        bar.play:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
        bar.play.bars = {}
        for i = 1, 2 do
            local line = Fill(bar.play, "ARTWORK", COLOR.text)
            line:SetSize(3, 10)
            line:SetPoint("CENTER", i == 1 and -3 or 3, 0)
            bar.play.bars[i] = line
        end
        function bar.play:Tone()
            local ground = self.over and COLOR.hover or COLOR.box
            self.ground:SetColorTexture(ground[1], ground[2], ground[3], 1)
        end
        function bar.play:Paint(stopped)
            for _, line in ipairs(self.bars) do line:SetShown(not stopped) end
            if stopped then UI.Control(self, "play", 12, nil, COLOR.text) end
            local glyph = rawget(self, "hcGlyph")
            if glyph then glyph:SetShown(stopped) end
            self.tip = stopped and L.WORDS_PLAY or L.WORDS_HOLD
            self:Tone()
        end
        s.wordBar = bar
    end
    function s:ShowSpec(spec)
        self.activeSample = nil
        for key, holder in pairs(specSamples) do
            if not spec or key ~= spec.key then holder:Hide() end
        end
        if not spec then return false end
        local holder = specSamples[spec.key]
        if not holder then
            holder = CreateFrame("Frame", nil, self)
            holder:SetAllPoints(self)
            specSamples[spec.key] = holder
            local ok, sample = Ask(spec.sample, holder)
            if not ok then ns.NoteError("preview " .. spec.key, sample) end
            holder.sample = ok and sample or false
        end
        local sample = holder.sample
        if not sample then holder:Hide(); return true end
        self.activeSample = sample
        if rawget(sample, "Refresh") then
            local ok, err = Ask(sample.Refresh, sample, self.sizing)
            if not ok then
                ns.NoteError("preview " .. spec.key, err)
                holder:Hide()
                return true
            end
        end
        local areaW, areaH = STAGE_W - 2 * WIN.STAGE_PAD, self:GetHeight() - 2 * WIN.STAGE_TOP
        local okS, w, h = false, nil, nil
        if sample.GetSize then okS, w, h = pcall(sample.GetSize, sample) end
        w = (okS and PlainNum(w)) and w or (PlainNum(rawget(sample, "width")) and rawget(sample, "width")) or 1
        h = (okS and PlainNum(h)) and h or (PlainNum(rawget(sample, "height")) and rawget(sample, "height")) or 1
        local padL, padR, padT, padB = SpecExtent(sample)
        -- A sample may say its own size (the pull light's); else the tile look's.
        local scaleFn = rawget(sample, "Scale")
        local want = type(scaleFn) == "function" and scaleFn() or ns.TwistScale()
        if not (PlainNum(want) and want > 0) then want = 1 end
        local k = self:FitSize(want, math.min(areaW / math.max(w + padL + padR, 1), areaH / math.max(h + padT + padB, 1)))
        if self.scene then
            -- In the scene the card stands where a fight has it, under the enemy.
            k = math.min(want, areaW / math.max(w + padL + padR, 1), (WIN.SCENE_H - WIN.SCENE_FOOT - WIN.SCENE_PLATE - 14) / math.max(h, 1))
            sample:SetScale(k)
            sample:ClearAllPoints()
            sample:SetPoint("BOTTOM", holder, "BOTTOM", 0, WIN.SCENE_FOOT / k)
        else
            sample:SetScale(k)
            sample:ClearAllPoints()
            sample:SetPoint("CENTER", holder, "TOP", (padL - padR) / 2, -(WIN.STAGE_TOP + areaH / 2) / k - (padT - padB) / 2)
        end
        holder:SetAlpha(dim and 0.3 or 1)
        holder:Show()
        return true
    end

    function s:Refresh()
        local db = ns.db
        Settle()
        self:Light(self.scene or not self.specPage)
        local spec = self:ShowSpec(self.specPage)
        self:ShowTarget(self.scene)
        if spec then
            if world then world:Hide() end
            if self.words then Say() else Rest() end
            return
        end
        if not world then BuildCards() end
        world:Show()
        self.plate:Fit()
        self.plate:Name(self.foe)
        local slot, plateW = 0, self.plate:GetWidth()
        local box = { -plateW / 2, -WIN.PLATE_H / 2, plateW / 2, WIN.PLATE_H / 2 }
        local k = ns.MessageScale()
        for i = 1, #self.samples do
            local sample = self.samples[i]
            local f = sample.frame
            local kind, payload = sample.kind, sample.payload
            -- A talent change can replace the release with a single hit on this same stage.
            local on = false
            if sample.kind == "seal" then
                local variant = ns.SealPreviewKind(true)
                on = variant ~= nil
                if variant == "command" then payload = singleCommand end
                -- A class without seals has its own card in their place.
                local own = not self.sealsOnly and not on and ns.ClassCardSample()
                if own then on, kind, payload = true, "spec", own end
            elseif sample.kind == "windfury" and not self.sealsOnly then
                on = db.windfury ~= false and (not self.sizing or slot == 0)
            end
            if on then
                slot = slot + 1
                if kind ~= "spec" then payload.icon = ns.previewIcon end
                ns.AnchorMessage(f, slot, self.plate)
                f:SetScale(k)
                ns.FillMessage(f, kind, payload)
                local x0, y0, x1, y1 = WK.CardBox(f, slot)
                box[1], box[2] = math.min(box[1], x0), math.min(box[2], y0)
                box[3], box[4] = math.max(box[3], x1), math.max(box[4], y1)
            else
                f:Hide()
            end
        end
        -- The stage's own scale where all of it fits inside the open preview strip.
        local areaW, areaH = STAGE_W - 2 * WIN.STAGE_PAD, self:GetHeight() - 2 * WIN.STAGE_TOP
        local bw, bh = box[3] - box[1], box[4] - box[2]
        local fit = self:FitSize(WIN.STAGE_SCALE, math.min(areaW / bw, areaH / bh))
        local cx, cy = (box[1] + box[3]) / 2, (box[2] + box[4]) / 2
        self.world:SetScale(fit)
        self.world:ClearAllPoints()
        self.world:SetPoint("CENTER", self, "TOP", -cx, -(WIN.STAGE_TOP + areaH / 2) / fit - cy)
        self.fit, self.box = fit, box
        -- Off, the cards stay as an example: on their own page the whole stage is dimmed (WK.PlacePage), here they are.
        local resting = self.cardsElsewhere and not ns.ProcCardsOn(db)
        self.world:SetAlpha((slot == 0 or resting) and 0.55 or 1)
    end
    return s
end

-- The pages. group: "all", or the one class that has it. tile: the stage shows the twist tile.
local GROUPS = {
    { key = "all", name = L.NAV_ALL },
    { key = "paladin", name = L.NAV_PALADIN },
    { key = "shaman", name = L.NAV_SHAMAN },
    { key = "warrior", name = L.NAV_WARRIOR },
    { key = "druid", name = L.NAV_DRUID },
    { key = "rogue", name = L.NAV_ROGUE },
    { key = "hunter", name = L.NAV_HUNTER },
    { key = "mage", name = L.NAV_MAGE },
    { key = "warlock", name = L.NAV_WARLOCK },
    { key = "priest", name = L.NAV_PRIEST },
}
PAGES = {
    { key = "messages", group = "all", name = L.PAGE_MESSAGES },
    { key = "placement", group = "all", name = L.PAGE_PLACEMENT },
    { key = "sounds", group = "all", name = L.PAGE_SOUNDS },
    { key = "log", group = "all", name = L.PAGE_LOG },
    -- One page per spec: Retribution holds the seals and the twist tile (key "seals"; "twist"
    -- still opens it).
    { key = "look", group = "all", name = L.PAGE_LOOK, tile = true, visible = HasTiles },
    { key = "share", group = "all", name = L.TAB_SHARE, visible = function() return ns.Share ~= nil and ns.Share.Available() end },
    { key = "seals", group = "paladin", name = L.PAGE_RET, tile = true, icon = UI.SPEC_ICON.ret },
    { key = "reminders", group = "shaman", name = L.PAGE_ENH, icon = UI.SPEC_ICON.enh },
    { key = "scale", group = "all", name = L.PAGE_SCALE },
}

for i, page in ipairs(PAGES) do pageIndex[page.key] = i end

-- A spec's scene in the class guide (ClassGuide.lua, SCENES): its sample tile, cards and warnings as a fight shows them,
-- made by the game's own pieces of this addon (the spec page's sample, Display.lua's card, Specs.lua's warning plate).
-- Built when its class is first opened, out of a fight only (a fight shows the words "after the fight" instead and the
-- next opening builds it); nothing here registers an event or touches a module's state. guideCheck: for /hc check.
local SCENE_H, SCENE_TOP, SCENE_PAD, SCENE_GAP = 112, 8, 12, 22
-- The guide's one scale: the world of every scene at 1 / the window's scale, so that inside the
-- window (UI.WindowScale) a scene stands in the very pixels a fight shows it in
-- (1.0 at 1.0, 0.5 at 2.0).
-- SIDE: the box's room left and right; STACK: between a tile and the column under it.
local SCENE_FIT = { SIDE = 6, STACK = 12 }
-- The scene's box: the page less the block's insets.
SCENE_FIT.BOX_W = WIN.PAGE_W - 2 * WIN.BOX_PAD - 2 * 16
local guideCheck = { opened = 0, deferred = 0 }   -- the rest is each spec's own state (spec.state)

local Texture = UI.SpellTexture

-- The scale every scene in the guide shares: a fight's pixels in the window (nothing a scene has).
function SCENE_FIT.Scale()
    local k = PlainNum(winCtx.scale) and winCtx.scale > 0 and winCtx.scale or 1
    return 1 / k
end

-- A frame's size where the client tells it, else what was set (a pretend client's), else nothing.
local function Size(f)
    local ok, w, h = pcall(f.GetSize, f)
    w = (ok and PlainNum(w)) and w or nil
    h = (ok and PlainNum(h)) and h or nil
    local rw, rh = rawget(f, "width"), rawget(f, "height")
    return w or (PlainNum(rw) and rw) or 0, h or (PlainNum(rh) and rh) or 0
end

local function SceneCard(f, def, classColor, page)
    if type(def) == "function" then def = def() end
    if ns.ClassGuide.Lacks(def, page) then f:Hide(); return false end
    local kind, payload = def
    if def == "seal" or def == "windfury" then
        -- Without Unsealed Wrath one's own releases are single hits, and only Command's.
        local single = def == "seal" and ns.sealClass and ns.wrathKnown == false and page == ns.Specs.PlayerPage()
        if single and ns.Specs.Talent("sealOfCommand") == false then f:Hide(); return false end
        payload = ns.Sample(single and "command" or def)
        payload.icon = ns.previewIcon
    else
        kind = "spec"
        payload = { title = def.title, sub = def.sub, text = def.text, preview = true, icon = Texture(def.icon),
            color = def.color == "class" and classColor or def.color }
    end
    payload.still = true
    if ns.FillMessage(f, kind, payload) then return true end
    f:Hide()
    return false
end

-- The options pages of the guide's specs, where they go by another name.
local guidePages = { ret = "seals", enh = "reminders", warriorTank = "warriorTanking", bear = "druidTanking" }

-- Lays the scene's pieces in its world (the world's units), then scales the world to fit the box. The tile at the tile
-- look's size and the cards at the cards' (as the game shows them beside each other), the cards and warnings in a
-- column right of the tile.
local function BuildScene(box, spec, classColor, boxW)
    local scene = spec.scene or {}
    -- One set of native frames per spec. The scene's contents can change
    -- independently of the scale, e.g. after changing a Hunter's Weave card.
    local parts = spec.sceneParts
    if not parts then
        parts = { world = CreateFrame("Frame", nil, box), cards = {}, hints = {} }
        parts.world:SetSize(10, 10)
        spec.sceneParts = parts
    end
    local world, page = parts.world, guidePages[spec.key] or spec.key
    -- Without what this player's own spec does not have.
    local function Own(list)
        local out = {}
        for _, def in ipairs(list or {}) do if not ns.ClassGuide.Lacks(def, page) then out[#out + 1] = def end end
        return out
    end
    local tile, tw, th = nil, 0, 0
    local tileW, padL, padR, padT, padB = 0, 0, 0, 0, 0
    local ts = ns.TwistScale()
    if scene.tile then
        -- Retribution has two: the one shown is that of the build.
        local which = scene.which and scene.which() or "tile"
        parts.tiles = parts.tiles or {}
        tile = parts.tiles[which] or scene.tile(world, which)
        if tile then
            if parts.tiles[which] and rawget(tile, "RefreshTile") then tile:RefreshTile() end
            if parts.tile and parts.tile ~= tile then parts.tile:Hide(); tile:Show() end
            parts.tiles[which], parts.tile = tile, tile
            if rawget(tile, "Refresh") then tile:Refresh() end
            tile:SetAlpha(ns.Intro.SayOwn(page, tile) and 0.3 or 1)
            if rawget(tile, "SetGlow") then tile:SetGlow(ns.Twist.GlowKind(), ns.db.twistGlowColor) end
            tile:SetScale(ts)
            local w, h = Size(tile)
            tileW = w
            padL, padR, padT, padB = SpecExtent(tile)
            tw, th = (w + padL + padR) * ts, (h + padT + padB) * ts
        end
    end
    -- The chips and tags the game draws under the tile from its own containers (RAKE/RIP, NO REND ...): the same plaques.
    local below, tags = nil, Own(scene.below)
    if parts.below then parts.below:SetShown(#tags > 0) end
    if tile and #tags > 0 then
        below = ns.Specs.SampleTags(world, tags, parts.below)
        parts.below = below
        if below then
            below:SetScale(ts)
            local bw, bh = Size(below)
            local _, tileRawH = Size(tile)
            tw = math.max(tw, bw * ts)
            th = (tileRawH + padT + math.max(padB, 4 + bh)) * ts
        end
    end
    local column, cw, ch = {}, 0, 0
    local ks = ns.MessageScale and ns.MessageScale() or 1
    for i, def in ipairs(scene.cards or {}) do
        local card = parts.cards[i]
        if not card then
            card = ns.NewMessage(world)
            card:SetFrameLevel(world:GetFrameLevel() + 5)
            parts.cards[i] = card
        end
        if SceneCard(card, def, classColor, page) then
            card:SetScale(ks)
            local x0, y0, x1, y1 = ns.MessageBox(card)
            column[#column + 1] = { frame = card, card = true, x0 = x0, y1 = y1, w = (x1 - x0) * ks, h = (y1 - y0) * ks }
        end
    end
    local hints = Own(scene.hints)
    for i = #hints + 1, #parts.hints do parts.hints[i]:Hide() end
    for i, hint in ipairs(hints) do
        local plate = ns.Specs.SampleHint(world, hint[1], hint[2], hint[3], hint[4], parts.hints[i])
        parts.hints[i] = plate
        if plate then
            plate:SetScale(ts)
            local w, h = Size(plate)
            column[#column + 1] = { frame = plate, w = w * ts, h = h * ts }
        end
    end
    for i, item in ipairs(column) do
        cw = math.max(cw, item.w)
        ch = ch + item.h + (i > 1 and 8 or 0)
    end
    -- One scale for every scene (fitted each to its box on its own, they would differ widely in size, from 0.55
    -- (Survival) to 1.00 (Retribution)): SCENE_FIT.Scale holds for all of them, and a column that no longer fits
    -- beside its tile goes under it instead of shrinking the scene; the box grows with it. Only a scene still wider
    -- than the box is fitted alone (never seen at
    -- the shipped sizes).
    local areaW = boxW - 2 * SCENE_FIT.SIDE
    local K = SCENE_FIT.Scale()
    local stacked = tile and #column > 0 and (tw + SCENE_GAP + cw) * K > areaW
    local gap = (tile and #column > 0 and not stacked) and SCENE_GAP or 0
    local width, height
    if stacked then
        width, height = math.max(tw, cw), th + SCENE_FIT.STACK + ch
    else
        width, height = tw + gap + cw, math.max(th, ch)
    end
    if width <= 0 or height <= 0 then return nil end
    world:SetSize(width, height)
    if tile then
        tile:ClearAllPoints()
        local innerW = tileW + padL + padR
        local left = stacked and (width - tw) / 2 or 0
        local tileX = left + (tw - innerW * ts) / 2 + padL * ts
        local tileY = (stacked and 0 or (height - th) / 2) + padT * ts
        tile:SetPoint("TOPLEFT", world, "TOPLEFT", tileX / ts, -tileY / ts)
        if below then
            below:ClearAllPoints()
            below:SetPoint("TOP", tile, "BOTTOM", 0, -4)
        end
    end
    local y, x
    if stacked then
        y, x = th + SCENE_FIT.STACK, (width - cw) / 2
    else
        y, x = (height - ch) / 2, tw + gap
    end
    for _, item in ipairs(column) do
        local f = item.frame
        f:ClearAllPoints()
        if item.card then
            f:SetPoint("BOTTOMLEFT", world, "TOPLEFT", x / ks - item.x0, -y / ks - item.y1)
        else
            f:SetPoint("TOPLEFT", world, "TOPLEFT", x / ts, -y / ts)
        end
        f:Show()
        y = y + item.h + 8
    end
    -- Room for what reaches past a tile (a highlight, a plaque over it): the box's padding. The box as high as its
    -- scene needs, in fours, never lower than SCENE_H.
    local k = math.min(K, areaW / width)
    local boxH = math.max(SCENE_H, 4 * math.ceil((SCENE_TOP + height * k + SCENE_PAD) / 4))
    local areaH = boxH - SCENE_TOP - SCENE_PAD
    world:SetScale(k)
    world:ClearAllPoints()
    world:SetPoint("CENTER", box, "TOP", 0, -(SCENE_TOP + areaH / 2) / k)
    world.sceneH, world.sceneK, world.stacked = boxH, k, stacked and true or false
    return world
end

-- Refit only the visible class. In combat leave existing scenes alone and
-- mark new ones for the first refresh out of combat.
local function OpenScenes(class, again)
    if not again then guideCheck.opened = guideCheck.opened + 1 end
    local fighting = InCombatLockdown()
    for _, spec in ipairs(class.specs) do
        local box = spec.box
        if box and not fighting then
            box.later:Hide()
            spec.waiting, spec.built = nil, true
            local ok, world = pcall(BuildScene, box, spec, class.color, SCENE_FIT.BOX_W)
            if not ok then
                ns.NoteError("guide " .. tostring(spec.key), world)
                spec.world, spec.state, spec.sceneH = nil, "failed", nil
            else
                spec.world, spec.state = world, world and "built" or "empty"
                spec.sceneH = world and world.sceneH or nil
            end
            if spec.sceneParts then spec.sceneParts.world:SetShown(spec.world ~= nil) end
        elseif box and not spec.built then
            box.later:Show()
            spec.waiting = true
            if not again then guideCheck.deferred = guideCheck.deferred + 1 end
        end
    end
end

function WK.ForClass(activeOnly)
    local own, fallback = ns.Specs.PlayerPage()
    for i, page in ipairs(PAGES) do
        if page.group ~= "all" and PageShown(page) then
            if page.key == own then return i end
            fallback = fallback or i
        end
    end
    if not activeOnly then return fallback end
end
-- Where the menu opens: the player's own tile, or what every class has.
function WK.FirstPage()
    return WK.ForClass() or (WK.IndexOf("messages"))
end

local function FitBadge(badge, minW)
    if not (badge and badge.label) then return end
    local ok, w = pcall(badge.label.GetStringWidth, badge.label)
    w = (ok and ns.Plain(w) and type(w) == "number" and w > 0) and math.ceil(w) or 0
    badge:SetWidth(math.max(minW or 40, w + 4))
end

-- Only the class that opens needs text, scene boxes and native samples.
-- Keep its controls for the next visit, but measure only the visible class.
function WK.GuideDetails(class, details)
    local SCENE_BOX_W, color = SCENE_FIT.BOX_W, class.color
    local shared
    if class.shared then
        shared = Body(details, "HINT", COLOR.text, class.shared)
        shared:SetSpacing(2)
        shared:SetJustifyH("LEFT")
        shared:SetWordWrap(true)
        shared:SetWidth(SCENE_BOX_W)
        shared:SetPoint("TOPLEFT", details, "TOPLEFT", 16, -12)
    end
    local blocks = {}
    for _, spec in ipairs(class.specs) do
        local block = CreateFrame("Frame", nil, details)
        local icon = WK.FramedIcon(block, spec.icon, 24)
        if icon then icon:SetPoint("TOPLEFT", block, "TOPLEFT", 0, 0) end
        local inset = icon and 32 or 0
        block.name = Text(block, "NAV", COLOR.text, spec.name)
        block.name:SetPoint("TOPLEFT", block, "TOPLEFT", inset, 0)
        -- Calm inline active indicator (no bordered 9 px chip); preserves spec.activeBadge.shown.
        local badge = CreateFrame("Frame", nil, block)
        badge:SetSize(56, 16)
        badge:SetPoint("LEFT", block.name, "RIGHT", 8, 0)
        badge.label = Text(badge, "META", color, "· " .. (L.CLASS_GUIDE_ACTIVE or "Active"))
        badge.label:SetPoint("LEFT", badge, "LEFT", 0, 0)
        badge.label:SetJustifyH("LEFT")
        badge.label:SetJustifyV("MIDDLE")
        badge:Hide()
        spec.activeBadge = badge
        block.activeBadge = badge
        block.description = Body(block, "BODY", COLOR.muted, spec.text)
        block.description:SetJustifyH("LEFT")
        block.description:SetJustifyV("TOP")
        block.description:SetSpacing(4)
        block.description:SetWordWrap(true)
        -- Under the words, an open recessed scene strip (no 4-sided box or IN COMBAT kicker).
        if spec.scene then
            local box = CreateFrame("Frame", nil, block)
            box:SetSize(SCENE_BOX_W, SCENE_H)
            box:SetClipsChildren(true)
            Fill(box, "BACKGROUND", COLOR.inset):SetAllPoints()
            box.scene = UI.Unsnap(box:CreateTexture(nil, "BACKGROUND", nil, 2))
            box.scene:SetAllPoints()
            box.place = UI.SCENE_OF[guidePages[spec.key] or spec.key]
            local dim = UI.SCENES[box.place].dim
            box.scene:SetVertexColor(dim, dim, dim)
            local sTop = Fill(box, "ARTWORK", COLOR.line, 0.7)
            sTop:SetHeight(winCtx.PX)
            sTop:SetPoint("TOPLEFT")
            sTop:SetPoint("TOPRIGHT")
            winCtx.scaleTracked.h[#winCtx.scaleTracked.h + 1] = sTop
            local sBot = Fill(box, "ARTWORK", COLOR.line, 0.7)
            sBot:SetHeight(winCtx.PX)
            sBot:SetPoint("BOTTOMLEFT")
            sBot:SetPoint("BOTTOMRIGHT")
            winCtx.scaleTracked.h[#winCtx.scaleTracked.h + 1] = sBot
            box.later = Body(box, "HINT", COLOR.dim, ns.ClassGuide.sceneLater)
            box.later:SetPoint("CENTER", box, "CENTER", 0, 0)
            box.later:Hide()
            spec.box = box
        end
        blocks[#blocks + 1] = { frame = block, spec = spec, width = SCENE_BOX_W - inset }
    end
    return function(own, activePage, focus)
        -- Use one column width for the entire class. Never shrink an example
        -- to place it beside the description.
        local side = 340
        for _, b in ipairs(blocks) do
            local world = b.spec.world
            if world then side = math.max(side, 4 * math.ceil((Size(world) * world.sceneK + 2 * SCENE_FIT.SIDE) / 4)) end
            if not world or side > 456 then
                side = nil
                break
            end
        end
        local hTotal = 0
        if shared then
            hTotal = 4 * math.ceil((WK.TextHeight(shared, SCENE_BOX_W, WIN.HINT) + 16) / 4)
        end
        local active
        if class.group == own and activePage then
            for i, b in ipairs(blocks) do
                if (guidePages[b.spec.key] or b.spec.key) == activePage then active = i; break end
            end
        end
        local first = focus or active or 1
        for i = 1, #blocks do
            local index = i
            if i <= first then index = i == 1 and first or i - 1 end
            local b = blocks[index]
            local block, spec = b.frame, b.spec
            if spec.activeBadge then
                spec.activeBadge:SetShown(index == active)
                if index == active then FitBadge(spec.activeBadge, 46) end
            end
            -- One's own tile is described with what the build has.
            local page = guidePages[spec.key] or spec.key
            block.description:SetText(ns.ClassGuide.Lacks(spec, page) and ns.Intro.Legend(page) or spec.text)
            block:ClearAllPoints()
            block:SetPoint("TOPLEFT", details, "TOPLEFT", 16, -hTotal - 12)
            block:SetPoint("TOPRIGHT", details, "TOPRIGHT", -16, -hTotal - 12)
            local width = side and (SCENE_BOX_W - side - 16) or b.width
            block.description:ClearAllPoints()
            block.description:SetPoint("TOPLEFT", block, "TOPLEFT", side and 0 or SCENE_BOX_W - b.width, -32)
            local h = 4 * math.ceil((32 + WK.TextHeight(block.description, width, WIN.BODY + 2)) / 4)
            if spec.box then
                local sceneH = (spec.built and PlainNum(spec.sceneH)) and spec.sceneH or SCENE_H
                spec.box:ClearAllPoints()
                spec.box:SetPoint("TOPLEFT", block, "TOPLEFT", side and SCENE_BOX_W - side or 0, side and 0 or -(h + 12))
                spec.box:SetSize(side or SCENE_BOX_W, sceneH)
                UI.FitScene(spec.box.scene, spec.box.place, side or SCENE_BOX_W, sceneH)
                h = side and math.max(h, sceneH) or h + 12 + sceneH
            end
            block:SetHeight(h)
            hTotal = hTotal + h + 16
        end
        details:SetHeight(hTotal)
        return hTotal, first
    end
end

function WK.GuideLinks(row, class, names, open)
    local links = {}
    for i, spec in ipairs(class.specs) do
        local b = CreateFrame("Button", nil, row)
        b.icon = WK.FramedIcon(b, spec.icon, 20)
        if b.icon then b.icon:SetPoint("LEFT", b, "LEFT", 8, 0) end
        b.name = Body(b, "BODY", COLOR.dim, names[i])
        b.name:SetWordWrap(false)
        b.bg = Fill(b, "BACKGROUND", COLOR.menuHover, 0)
        b.bg:SetAllPoints()
        b.underline = Fill(b, "ARTWORK", COLOR.lit)
        b.underline:SetHeight(2)
        b.underline:SetPoint("BOTTOMLEFT", 6, 0)
        function b:Paint(hover)
            Tint(self.name, (hover or self.first) and COLOR.menuOn or COLOR.dim)
            Paint(self.bg, COLOR.menuHover, hover and WIN.HOVER or 0)
            self.underline:SetShown(self.first)
        end
        b:SetScript("OnEnter", function(self) self:Paint(true) end)
        b:SetScript("OnLeave", function(self) self:Paint(false) end)
        b:SetScript("OnClick", function() open(i) end)
        links[i] = b
    end
    row.links = links
    function row:FitLinks(left, first)
        local width, total = WIN.PAGE_W - 2 * WIN.BOX_PAD - 48 - left, 0
        for _, b in ipairs(links) do
            b.textW = math.ceil(UI.TextWidth(b.name))
            total = total + b.textW + 16
        end
        local icons = total + #links * 26 <= width
        local x = left
        local remaining = total + (icons and #links * 26 or 0)
        for i, b in ipairs(links) do
            local withIcon = icons and b.icon
            local w = b.textW + 16 + (withIcon and 26 or 0)
            remaining = remaining - w
            b:ClearAllPoints()
            b:SetPoint("LEFT", self, "LEFT", x, 0)
            b:SetSize(w, 36)
            b.underline:SetWidth(w - 12)
            b.first = i == first
            b:Paint(false)
            if b.icon then
                b.icon:SetShown(icons)
                b.icon.hpKey:SetShown(icons)
            end
            b.name:ClearAllPoints()
            b.name:SetPoint("LEFT", b, "LEFT", withIcon and 34 or 8, 0)
            b:SetShown(total <= width)
            -- Three reading columns, with the two Feral forms sharing
            -- the first. Keep room for long translations to their right.
            local column = #links == 4 and i - 1 or i
            local nextX = column == 0 and 70 or column == 1 and 152 or 300
            x = math.max(x + w, left + math.min(nextX, width - remaining))
        end
        self.meta:SetShown(total > width)
    end
end

-- A read-only view in the space normally occupied by the page header, preview and settings.
-- Build it on the first visit, so opening the normal options creates no foreign class controls.
-- The guide uses the same text sizes as the rest of the menu. The expanded
-- class descriptions sit above their own preview, even while fonts load.
local function BuildClassGuide(parent)
    local rowH = 60
    local page = NewPage(parent, -WIN.HEADER_H - WIN.HEAD_H)
    local view = WIN.H - WIN.HEADER_H - WIN.HEAD_H - WIN.FOOTER_H - 8
    page.items = {}
    page.viewport.view = view
    page.viewport:SetHeight(view)
    page:SetHeight(view)
    local selected, own, focus, first
    local detailLayouts, byClass = {}, {}
    local all = GhostButton(winCtx.pageHead, L.CLASS_GUIDE_ALL, 132, function() page:Reset() end)
    all:SetPoint("RIGHT", winCtx.pageHead, "TOPRIGHT", 0, -18)
    winCtx.pageHead.allClasses = all
    local function Prepare(class, again)
        local dl = byClass[class]
        if not dl.measure then dl.measure = WK.GuideDetails(class, dl.item.frame) end
        OpenScenes(class, again)
    end
    for _, class in ipairs(ns.ClassGuide.classes) do
        local color = ClassColor(class.group)
        local row = CreateFrame("Button", nil, page)
        row:SetHeight(rowH)
        local bg = Fill(row, "BACKGROUND", COLOR.menuRaised, 0)
        bg:SetPoint("TOPLEFT")
        bg:SetPoint("BOTTOMRIGHT")
        local tint = UI.Shape(row, "BORDER", UI.SHAPE.cardFade)
        tint:SetPoint("TOPLEFT", bg)
        tint:SetPoint("BOTTOMLEFT", bg)
        tint:SetWidth(344)
        local topRule = Fill(row, "ARTWORK", COLOR.line, 0.7)
        topRule:SetHeight(winCtx.PX)
        topRule:SetPoint("TOPLEFT", bg, "TOPLEFT", 0, 0)
        topRule:SetPoint("TOPRIGHT", bg, "TOPRIGHT", 0, 0)
        winCtx.scaleTracked.h[#winCtx.scaleTracked.h + 1] = topRule
        local classIcon = WK.FramedIcon(row, UI.ClassIconPath(class.group), 32)
        row.label = Text(row, "NAV", COLOR.text, L["NAV_" .. class.group:upper()])
        if classIcon then
            classIcon:SetPoint("LEFT", bg, "LEFT", 12, 0)
            row.classIcon = classIcon
        end
        local youBadge = CreateFrame("Frame", nil, row)
        youBadge:SetSize(72, 16)
        youBadge:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -2)
        youBadge.label = Text(youBadge, "META", color, L.GUIDE_YOUR_CLASS or "Your class")
        youBadge.label:SetPoint("LEFT", youBadge, "LEFT", 0, 0)
        youBadge.label:SetJustifyH("LEFT")
        youBadge.label:SetJustifyV("MIDDLE")
        youBadge:Hide()
        row.youBadge = youBadge
        local mark = CreateFrame("Frame", nil, row)
        mark:SetSize(20, 20)
        mark:SetPoint("RIGHT", bg, "RIGHT", -14, 0)
        mark.label = Text(mark, "ROW", COLOR.dim, "+")
        mark.label:SetPoint("CENTER")
        mark.restColor = COLOR.dim
        row.fold = mark
        local nSpecs = #class.specs
        local metaText = nSpecs == 1 and (L.GUIDE_SPEC_ONE or "1 spec") or (L.GUIDE_SPECS_FMT or "%d specs"):format(nSpecs)
        local names = {}
        for i, spec in ipairs(class.specs) do
            -- The two Feral tabs already carry the localised form in parentheses.
            names[i] = (class.group == "druid" and spec.name:match("%(([^)]+)%)")) or spec.name
        end
        local specNames = table.concat(names, "  ·  ")
        row.meta = Body(row, "BODY", COLOR.dim, specNames)
        row.meta:SetWordWrap(false)
        row.meta:SetJustifyH("LEFT")
        local details = CreateFrame("Frame", nil, page)
        local detailBg = Fill(details, "BACKGROUND", COLOR.inset, 0.45)
        detailBg:SetPoint("TOPLEFT")
        detailBg:SetPoint("BOTTOMRIGHT")
        local function Style(hover)
            local open = selected == class
            local mine = own == class.group
            if mark.expanded ~= open then
                mark.expanded = open
                mark.label:SetText(open and "-" or "+")
                UI.Action(mark, open and "up" or "down", "only", 18)
            end
            UI.ControlTint(mark, (open or hover) and COLOR.menuOn or COLOR.dim)
            Paint(bg, COLOR.menuRaised, (open or hover) and 0.92 or (mine and 0.5 or 0))
            tint:SetVertexColor(color[1], color[2], color[3], (open or hover) and 0.16 or (mine and 0.12 or 0))
            Tint(row.label, (open or hover or mine) and color or COLOR.text)
        end
        row:SetScript("OnEnter", function() Style(true) end)
        row:SetScript("OnLeave", function() Style(false) end)
        local entry
        local function Open(index)
            focus = index
            if selected == class and not index then
                -- Clear orphaned waiting flags on collapse so /hc check never reports stale waiting scenes.
                for _, s in ipairs(class.specs) do s.waiting = nil end
                selected = nil
            elseif selected ~= class then
                if selected then for _, s in ipairs(selected.specs) do s.waiting = nil end end
                selected = class
                Prepare(class)
            end
            page:Relayout()
            -- Keep the chosen class and its first example together, even
            -- when opening the last class below a previously expanded one.
            page.scroll = selected and math.max(0, (entry.y or 0) - 16) or 0
            page.viewport:Fit()
        end
        row:SetScript("OnClick", function() Open() end)
        WK.GuideLinks(row, class, names, Open)
        class.color = color
        Place(page, row, rowH, function()
            local mine = own == class.group
            youBadge:SetShown(mine)
            if mine then FitBadge(youBadge, 44) end
            row.label:ClearAllPoints()
            row.label:SetPoint("LEFT", bg, "LEFT", 56, mine and 9 or 0)
            local minLeft = 56 + math.max(UI.TextWidth(row.label), mine and youBadge:GetWidth() or 0) + 16
            local left = math.max(204, math.ceil(minLeft))
            row.meta:ClearAllPoints()
            row.meta:SetPoint("LEFT", bg, "LEFT", left, 0)
            row.meta:SetText(specNames)
            if UI.TextWidth(row.meta) > WIN.PAGE_W - left - 64 then row.meta:SetText(metaText) end
            row:FitLinks(left, selected == class and first)
            Style(false)
            return true
        end)
        entry = page.items[#page.items]
        Place(page, details, 0, function() return selected == class end)
        local layout = { row = entry, group = class.group, title = row.label:GetText(), item = page.items[#page.items] }
        byClass[class] = layout
        detailLayouts[#detailLayouts + 1] = layout
    end
    function page:Relayout()
        if selected then
            local dl = byClass[selected]
            dl.item.height, first = dl.measure(own, ns.Specs.PlayerPage(), focus)
            -- A short class at the bottom still opens at the same top inset.
            dl.item.height = math.max(dl.item.height, view - rowH - 16 - dl.below)
            all:SetSize(4 * math.ceil((UI.TextWidth(all.label) + 48) / 4), WIN.BTN_H)
            UI.Action(all, "up")
        end
        all:SetShown(selected ~= nil)
        Relayout(self)
    end
    -- After a fight (OptionsChanged): the open class's scenes that had to wait.
    function page:Scenes(waitingOnly)
        if not selected or InCombatLockdown() then return end
        if waitingOnly then
            local any = false
            for _, spec in ipairs(selected.specs) do if spec.waiting then any = true end end
            if not any then return end
        end
        OpenScenes(selected, true)
        -- A scene built now may stand taller than the box it waited in (cards under the tile): measure again
        -- (else after a fight or a reset the box keeps 114 and clips them).
        self:Relayout()
        return true
    end
    function page:Selection() return selected, focus end
    function page:Reset(selection, spec)
        if selected then for _, s in ipairs(selected.specs) do s.waiting = nil end end
        selected, focus = selection, spec
        if selected then Prepare(selected, true) end
        own = (PlayerClass() or ""):lower()
        table.sort(detailLayouts, function(a, b)
            if a.group ~= b.group then
                if a.group == own then return true end
                if b.group == own then return false end
            end
            return a.title < b.title
        end)
        for i, dl in ipairs(detailLayouts) do
            self.items[2 * i - 1], self.items[2 * i] = dl.row, dl.item
            dl.below = (#detailLayouts - i) * rowH
        end
        self.scroll = 0
        self:Relayout()
    end
    return page
end

-- The menu on the left: every module under what it is about, dimmed and marked where it is off, and at the foot
-- what belongs to no module.
local function BuildNav(parent, onPick)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -WIN.HEADER_H)
    bar:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0)
    bar:SetWidth(WIN.NAV_W)
    bar.entries, bar.captions = {}, {}
    local function Style(e)
        local on = e.active or e.hovered
        Tint(e.label, e.active and COLOR.menuOn or on and COLOR.text or e.off and COLOR.muted or COLOR.navText)
        local tint = e.active and COLOR.menuOn or COLOR.muted
        local height = e:GetHeight()
        if rawget(e, "iconH") == height and e.iconPX == winCtx.PX then
            UI.ControlTint(e, tint)
        elseif UI.Control(e, e.icon, WIN.NAV_ICON, WIN.NAV_X, tint, winCtx.PX) then
            e.iconH, e.iconPX = height, winCtx.PX
        end
        Paint(e.lift, COLOR.raised, e.active and 1 or e.hovered and 0.5 or 0)
        e.mark:SetShown(e.active)
    end
    local function Entry(key, name, icon, onClick, def)
        local e = CreateFrame("Button", nil, bar)
        e.key, e.icon, e.def, e.active, e.hovered, e.off = key, icon, def or false, false, false, false
        -- The open page: a flat ground and a mark at its edge, as in HIVE Guild Tools.
        e.lift = Fill(e, "BACKGROUND", COLOR.raised, 0)
        e.lift:SetPoint("TOPLEFT", 1, -1)
        e.lift:SetPoint("BOTTOMRIGHT", -1, 1)
        e.mark = Fill(e, "ARTWORK", COLOR.accent)
        e.mark:Hide()
        e.mark:SetWidth(WK.BarWidth(bar))
        e.mark:SetPoint("TOPLEFT", e.lift)
        e.mark:SetPoint("BOTTOMLEFT", e.lift)
        winCtx.scaleTracked.bars[#winCtx.scaleTracked.bars + 1] = e.mark
        e.label = Text(e, "NAV", COLOR.navText, name)
        e.label:SetPoint("LEFT", e, "LEFT", WIN.NAV_TEXT_X, 0)
        e.label:SetJustifyH("LEFT")
        e.label:SetWordWrap(false)
        e.state = Text(e, "META", COLOR.muted, "")
        e.state:SetPoint("RIGHT", e, "RIGHT", -14, 0)
        e:SetScript("OnClick", onClick)
        e:SetScript("OnEnter", function(self)
            self.hovered = true
            Style(self)
            if self.def then ShowTip(self, ns.Modules.Name(self.def), self.def.desc, ns.Modules.Pause(self.def)) end
        end)
        e:SetScript("OnLeave", function(self)
            self.hovered = false
            Style(self)
            HideTip(self)
        end)
        bar.entries[key] = e
        return e
    end
    -- A page of several tabs opens at the one that was open last.
    local function Open(group, index)
        local last = WIN.LAST_SUB[group]
        if last and PageShown(PAGES[last]) then index = last end
        if index then onPick(index) end
    end
    for _, def in ipairs(ns.Modules.list) do
        if not def.subOf then
            Entry(def.key, "", def.icon, function()
                local index = ns.Modules.Destination(def)
                local sg = index and WIN.SUB_OF[PAGES[index].key]
                Open(sg and sg.key, index)
            end, def)
        end
    end
    for id, name in ipairs(ns.Modules.groups) do bar.captions[id] = Text(bar, "SECTION", COLOR.dim, ns.Upper(name)) end
    local foot = { Entry("layout", L.V1_LAYOUT, "layout", function() Open("layout", WK.IndexOf("scale")) end),
        Entry("sounds", L.MOD_AREA_SOUNDS, "sound", function() onPick((WK.IndexOf("sounds"))) end),
        Entry("log", L.PAGE_LOG, "fine", function() onPick((WK.IndexOf("log"))) end) }
    -- A light beside it while the combat log gives no numbers: nobody looks for that on their own.
    local trouble = UI.Shape(bar.entries.log, "ARTWORK", UI.SHAPE.circle)
    trouble:SetSize(8, 8)
    trouble:SetPoint("RIGHT", bar.entries.log, "RIGHT", -16, 0)
    trouble:SetVertexColor(COLOR.accent[1], COLOR.accent[2], COLOR.accent[3])
    bar.entries.log.trouble = trouble
    function bar:SyncTrouble() trouble:SetShown((WK.LogFact()) == "bad") end
    local rule = Fill(bar, "ARTWORK", COLOR.line)
    rule:SetHeight(winCtx.PX)
    winCtx.scaleTracked.h[#winCtx.scaleTracked.h + 1] = rule

    function bar:Relayout()
        self:SyncTrouble()
        -- Keep utility actions in a fixed position. Share the remaining
        -- space between the destinations this character can actually use.
        local count, y = 0, 4
        for _, def in ipairs(ns.Modules.list) do
            if not def.subOf then
                local shown = ns.Modules.Available(def)
                self.entries[def.key]:SetShown(shown)
                if shown then count = count + 1 end
            end
        end
        local footer = WIN.H - WIN.HEADER_H - #foot * WIN.NAV_ROW_H - 10
        local height = footer - 16 - y - #self.captions * WIN.NAV_CAPTION_H - (#self.captions - 1) * WIN.NAV_GAP
        local pitch = 2 * math.floor(math.min(36, height / math.max(count, 1)) / 2)
        local function Put(e)
            e:SetHeight(pitch)
            e:ClearAllPoints()
            e:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -y)
            e:SetPoint("TOPRIGHT", self, "TOPRIGHT", -1, -y)
            Style(e)
            y = y + pitch
        end
        for id, caption in ipairs(self.captions) do
            local any = false
            for _, def in ipairs(ns.Modules.list) do
                if not def.subOf and def.group == id then
                    local e = self.entries[def.key]
                    if e:IsShown() then
                        if not any then
                            any = true
                            if id > 1 then y = y + WIN.NAV_GAP end
                            caption:ClearAllPoints()
                            caption:SetPoint("TOPLEFT", self, "TOPLEFT", WIN.NAV_X, -y - 7)
                            y = y + WIN.NAV_CAPTION_H
                        end
                        local on, paused = ns.Modules.On(def), ns.Modules.Pause(def) ~= nil
                        if def.key == "pullLight" and ns.PullOpener and ns.PullOpener.Supported() then
                            local po = ns.Modules.byKey.pullOpener
                            local poOn = po and ns.Modules.On(po)
                            local poPaused = poOn and ns.Modules.Pause(po) ~= nil
                            local plOn, plPaused = on, paused
                            on = plOn or poOn
                            paused = on and (not plOn or plPaused) and (not poOn or poPaused)
                        end
                        e.off = not on or paused
                        e.label:SetText(ns.Modules.NavName(def))
                        e.state:SetText(not on and L.MOD_OFF or paused and L.MOD_PAUSED or "")
                        -- A long name keeps its room: dimmed it stands anyway, and its tooltip says why.
                        e.state:SetShown(e.off and UI.TextWidth(e.state) + UI.TextWidth(e.label) <= WIN.NAV_W - WIN.NAV_TEXT_X - 22)
                        Put(e)
                    end
                end
            end
            caption:SetShown(any)
        end
        y, pitch = footer, WIN.NAV_ROW_H
        rule:ClearAllPoints()
        rule:SetPoint("TOPLEFT", self, "TOPLEFT", WIN.NAV_X, -y + 8)
        rule:SetPoint("TOPRIGHT", self, "TOPRIGHT", -14, -y + 8)
        for _, e in ipairs(foot) do Put(e) end
    end
    function bar:Mark(index)
        local page = PAGES[index]
        local def = page and ns.Modules.ForPage(page)
        local sg = page and WIN.SUB_OF[page.key]
        if sg then WIN.LAST_SUB[sg.key] = index end
        local key = (sg and sg.navKey) or (def and def.key) or (sg and sg.key) or (page and page.key) or "guide"
        for _, e in pairs(self.entries) do
            local active = e.key == key
            if e.active ~= active then e.active = active; Style(e) end
        end
    end

    local guide
    function bar.OpenGuide(resume)
        ns.EndMenuInput()
        local srch = rawget(parent, "search")
        if srch and srch.Clear then srch.Clear(false) end
        if not guide then guide = BuildClassGuide(parent); winCtx.guideView = guide end
        local previous = winCtx.pages[winCtx.shownPage]
        if previous then previous:SetShown(false) end
        winCtx.stage:ShowScene(false)
        winCtx.pageHead:ShowPage({ key = "guide", group = "all", name = ns.ClassGuide.title })
        bar:Mark(0)
        guide:Reset(resume and resume.selection, resume and resume.spec)
        guide:SetShown(true)
        parent.history:Visit(0)
    end
    function bar:CloseGuide()
        if guide and guide:IsShown() then guide:SetShown(false) end
    end
    foot[4] = Entry("guide", ns.ClassGuide.title, "book", function()
        if guide and guide:IsShown() then
            local last = winCtx.shownPage
            onPick(last and PageShown(PAGES[last]) and last or (WK.FirstPage()))
        else
            bar.OpenGuide()
        end
    end)
    return bar
end

local function ResetSettings()
    if ns.Intro and ns.Intro.DismissLayout then ns.Intro.DismissLayout() end
    for key in pairs(ns.DEFAULTS) do
        -- The window's place and what the addon keeps for itself (Core.lua) are no settings to go back on.
        if key ~= "wx" and key ~= "wy" and not ns.INTERNAL_KEYS[key] then ns.SetOption(key, ns.FreshOf(key)) end
    end
    if ns.db then
        ns.db.tileOrder, ns.db.anchorDocks, ns.db.chipAutoDrop = nil, nil, nil
        ns.db.abilityCardPick, ns.db.abilityCardByClass = nil, nil
        ns.db.layoutBackup, ns.db.layoutV3, ns.db.setupBackup = nil, true, nil
        ns.db.pullResume = ns.FreshOf("pullResume")   -- the pull light's choice while it is off, which its row shows
    end
    WK.Settle()
end

-- Every display and the window take the settings anew, after more than one of them changed at once.
function WK.Settle()
    ns.ApplyTrace()
    if ns.PlaceAnchor then ns.PlaceAnchor() end
    ns.Twist.Apply()
    RefreshReminders()
    if ns.Specs and ns.Specs.OnOption then pcall(ns.Specs.OnOption) end
    ns.Hammer.Update()
    if ns.MeleeRange then ns.MeleeRange.Update() end
    if ns.MinimapButton then ns.MinimapButton.Refresh() end
    if ns.unlocked then ns.SetUnlocked(false) end
    if ns.RefreshLogHint then ns.RefreshLogHint() end
    -- The running text follows the font (Media.lua, ns.SetBodyFont): set anew after the reset's.
    ns.RefreshBodyFonts()
    -- What is docked follows, once everything has the size it now has.
    ns.UI.Unlock.ReflowDocks()
    ns.OptionsChanged(true)
end

-- What the menu can set for this character: each setting's control, and whether every class has it. The measure a setup from
-- outside is held against (Share.lua). A setting with a row for each class (the interrupt's sound) goes by the one that shows.
function WK.Controls()
    local out = {}
    for index, def in ipairs(PAGES) do
        if PageShown(def) and def.key ~= "share" then
            for _, item in ipairs(rawget(WK.EnsurePage(index, true), "searchItems") or {}) do
                local key = rawget(item.row, "setting")
                if type(key) == "string" and (item.toggle or item.range or item.choices or item.entries or item.sound or item.font)
                    and (not out[key] or not item.visible or item.visible() == true) then
                    out[key] = { item = item, common = def.group == "all" }
                end
            end
        end
    end
    return out
end

-- The setup as a line of text, and a field for somebody else's (Share.lua).
local function BuildSharePage(page)
    local Share = ns.Share
    local function Field(hint, word, primary, click)
        local box = CreateFrame("Frame", nil, page)
        box.hint = Body(box, "BODY", COLOR.muted, hint)
        box.hint:SetPoint("TOPLEFT", box, "TOPLEFT", 2, -4)
        local edit = UI.EditBox(box)
        box.edit = edit
        edit:SetMaxLetters(0)
        WK.Font(WK.Track(edit, "META"), "META")
        edit:SetTextColor(COLOR.text[1], COLOR.text[2], COLOR.text[3])
        edit:SetTextInsets(8, 8, 0, 0)
        edit:SetJustifyH("LEFT")
        Fill(edit, "BACKGROUND", COLOR.inset, 1):SetAllPoints()
        edit.rim = Border(edit, COLOR.line, winCtx.PX, "BORDER", 1)
        edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        edit:SetScript("OnEditFocusGained", function(self)
            StopKeybindCapture()
            PaintBorder(self.rim, COLOR.menuMark, 1)
            if box.Focus then box:Focus(true) end
        end)
        edit:SetScript("OnEditFocusLost", function(self)
            PaintBorder(self.rim, COLOR.line, 1)
            if box.Focus then box:Focus(false) end
        end)
        box.button = Button(box, word, 120, primary, click)
        box.words = Body(box, "BODY", COLOR.text, "")
        function box:measure()
            local width = WK.InnerWidth() + 16
            local top = 4 + WK.TextHeight(self.hint, width - 4, WIN.BODY) + 8
            edit:SetSize(width - self.button:GetWidth() - 8, WIN.BTN_H)
            edit:ClearAllPoints()
            edit:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -top)
            self.button:ClearAllPoints()
            self.button:SetPoint("LEFT", edit, "RIGHT", 8, 0)
            self.words:ClearAllPoints()
            self.words:SetPoint("TOPLEFT", edit, "BOTTOMLEFT", 2, -8)
            local said = self.words:GetText() ~= "" and WK.TextHeight(self.words, width - 4, WIN.BODY) + 8 or 0
            return 4 * math.ceil((top + WIN.BTN_H + said + 12) / 4)
        end
        Place(page, box, 84)
        return box
    end
    -- One's own: only to be copied. Whatever is typed over it, the code stands there again.
    Section(page, L.SHARE_MINE)
    local mine
    mine = Field(L.SHARE_MINE_HINT, L.SHARE_MARK, false, function() mine.edit:SetFocus() end)
    function mine:Focus(on)
        if on then self.edit:HighlightText() else self.edit:HighlightText(0, 0); self.edit:SetCursorPosition(0) end
    end
    mine.edit:SetScript("OnTextChanged", function(self, typed)
        if not typed then return end
        self:SetText(mine.code)
        self:HighlightText()
    end)
    function mine:Refresh()
        self.code = Share.Code() or ""
        self.edit:SetText(self.code)
        self.edit:SetCursorPosition(0)
    end
    -- Somebody else's: read as it is pasted, taken over by the button alone. What stands there follows the settings as they are,
    -- after a reset as well.
    Section(page, L.SHARE_THEIRS)
    local theirs, done
    local function Show(words, word, enabled)
        theirs.words:SetText(words)
        theirs.button.label:SetText(word)
        WK.FitButton(theirs.button)
        theirs.button:SetEnabled(enabled)
        theirs.button:SetAlpha(enabled and 1 or 0.45)
        Relayout(page)
    end
    function page.ReadSetup()
        theirs.setup = false
        local text = theirs.edit:GetText() or ""
        if text:gsub("%s", "") == "" then
            local back, undone = Share.CanGoBack(), Share.Undone()
            local reload = done and back and (ns.db.tileLayout == "row") ~= (ns.tileRow == true)
            Show(reload and L.SHARE_RELOAD or undone and L.SHARE_RETURNED or back and L.SHARE_KEPT or "",
                undone and L.SHARE_AGAIN or back and L.SHARE_BACK or L.SHARE_TAKE, back)
            return
        end
        local setup, why = Share.Read(text)
        if not setup then Show(L["SHARE_" .. why:upper()], L.SHARE_TAKE, false); return end
        theirs.setup = setup.count > 0 and setup or false
        Show(setup.count == 0 and L.SHARE_SAME or L[setup.own and "SHARE_FOUND" or "SHARE_OTHER"]:format(L["NAV_" .. setup.class:upper()],
            setup.count), L.SHARE_TAKE, setup.count > 0)
    end
    theirs = Field(L.SHARE_THEIRS_HINT, L.SHARE_TAKE, true, function()
        if InCombatLockdown() then ns.Print(L.UNLOCK_COMBAT); return end
        local setup = theirs.setup
        theirs.edit:ClearFocus()
        theirs.edit:SetText("")
        done = true
        if setup then Share.Take(setup) else Share.Back() end
        page.ReadSetup()
    end)
    theirs.Refresh = page.ReadSetup
    theirs.edit:SetScript("OnTextChanged", function(_, typed) if typed then page.ReadSetup() end end)
    page.mine, page.theirs = mine, theirs
    TrackWidget(mine)
    TrackWidget(theirs)
    opened[page] = function()
        Share.Settled()
        done = false
        mine:Refresh()
        page.ReadSetup()
    end
end

-- "Everything OK?": one line for each thing the displays hang on. A light, how it stands and, where a click mends it, that
-- button. Read anew as the page opens, on a change of settings, the game's own among them, and once a fight is over.
-- Every reader returns the light, the words, and the button's word and what it does.
WK.LIGHTS = { ok = COLOR.ok, bad = COLOR.accent, note = COLOR.info, off = COLOR.edge2 }
-- The tiles that want a form or a stance besides the fight; the bear's not once it is switched on for good.
local TILE_FORM = { bearTankTile = "FORM_BEAR", feralTile = "FORM_CAT", warriorTankTile = "FORM_DEFENSIVE" }
function WK.TileFact()
    local S, def, names, due, forms = ns.Specs, ns.Modules.byKey.classDisplays, {}, {}, {}
    if not ns.Modules.On(def) then return "off", L.STATUS_TILE_OFF end
    local pause = ns.Modules.Pause(def)
    if pause then return "off", pause end
    local function InForm(key) forms[#forms + 1] = L.STATUS_TILE_FORM:format(S.anchors[key].label, L[TILE_FORM[key]]) end
    for _, key in ipairs({ "abilityCardTile", unpack(S.MAIN_TILES[PlayerClass()] or {}) }) do
        if S.MainStands(key) then
            local a = S.anchors[key]
            if TILE_FORM[key] and not (key == "bearTankTile" and ns.db.bearGrowlTile == "on") then InForm(key)
            elseif a and a.waits and a.waits() then due[#due + 1] = a.label
            else names[#names + 1] = key == "@twist" and L.TWIST_TILE or a.label end
        end
    end
    -- A druid without talents for one has the bear's in its form all the same.
    if #names + #due + #forms == 0 and PlayerClass() == "DRUID" and ns.db.bearGrowlTile ~= "off" and S.Knows("growl") == true then InForm("bearTankTile") end
    local lines = {}
    if #names > 0 then lines[1] = L.STATUS_TILE:format(table.concat(names, ", ")) end
    if #due > 0 then lines[#lines + 1] = L.STATUS_TILE_DUE:format(table.concat(due, ", ")) end
    for _, line in ipairs(forms) do lines[#lines + 1] = line end
    -- Protection's taunt tile alone: on Auto it comes with a target that breaks loose.
    if #lines == 0 and S.MainStands("protTaunt") then
        local calm = ns.db.protTaunt == "auto" and not ns.db.protOffTank
        return "ok", L[calm and "STATUS_TILE_LOOSE" or "STATUS_TILE"]:format(S.anchors.protTaunt.label)
    end
    -- The talents have one, but the player switched it off, or they have none yet.
    if #lines == 0 then return "off", ns.Intro.OwnOff() and L.STATUS_TILE_OFF or L.STATUS_TILE_NONE end
    return "ok", table.concat(lines, " ")
end
function WK.Reload() if ReloadUI then ReloadUI() end end
function WK.LogFact()
    if not ns.LogWanted(ns.db) then return "off", L.STATUS_LOG_OFF end
    local key, active = WK.LogStatus()
    local pending = WK.LogPending()
    local reload = pending and L.LOGCOLORS_RELOAD or nil
    if active then
        local okD, whyD
        if ns.DigitsWhy then okD, whyD = pcall(ns.DigitsWhy) end
        if not (okD and whyD == "locale") and ns.LocaleLinesWhy then okD, whyD = pcall(ns.LocaleLinesWhy) end
        local locale = _G.GetLocale and _G.GetLocale()
        local checkedLocale = locale == "deDE" or locale == "esES" or locale == "esMX"
        if okD and whyD == "locale" and (not checkedLocale or _G.TEXT_MODE_A_STRING_1 ~= nil) then
            return "note", L.STATUS_LOG_LOCALE, reload, WK.Reload
        end
        if ns.LogGaps(ns.db) then return "note", L.STATUS_LOG_GAPS, reload, WK.Reload end
        local text, last = L.LOG_STATUS_OK, ns.LastCard()
        if pending then text = text .. " " .. L.STATUS_LOG_PENDING
        elseif last then
            text = text .. " " .. L.STATUS_LAST_CARD:format(last < 90 and ("%d s"):format(last) or ("%d min"):format(last / 60 + 0.5))
        end
        return "ok", text, reload, WK.Reload
    end
    if not key then return "off", L.STATUS_UNREAD end
    if key == "msbt" or key == "nsctr" then return "note", L[WK.LOG_STATUS[key]], reload, WK.Reload end
    local ok, repairable, kind = pcall(ns.LogFilterRepairable)
    if ok and repairable == true then
        local undone, lost = ns.LogUndone()
        return "bad", undone and lost or L[kind == "renamed" and "LOG_STATUS_REPAIR_RENAMED"
            or kind == "verbose" and "LOG_STATUS_REPAIR_VERBOSE" or "LOG_STATUS_REPAIR_CHANGED"], L.LOG_HINT_REPAIR_BTN, ns.RequestLogFilterRepair
    end
    local okG, gone = pcall(ns.LogFilterGone)
    if key == "filter" and okG and gone then return "bad", L.LOG_HINT_RESET:format(gone), reload, WK.Reload end
    local okS, step = pcall(ns.LogStep)
    local verbose = key == "unsupported" and okS and step == "verbose"
    return "bad", L[verbose and "LOG_STATUS_VERBOSE" or WK.LOG_STATUS[key]], reload, WK.Reload
end
local function GameSetting(name)
    local get = _G.C_CVar and _G.C_CVar.GetCVar
    local ok, value = pcall(get, name)
    return ok and ns.Plain(value) and value or nil
end
function WK.PlateFact()
    local on = GameSetting("nameplateShowEnemies")
    if on == nil then return "off", L.STATUS_UNREAD end
    -- Without any there is no place to tell.
    local cards = ns.ProcCardsOn(ns.db) or ns.MissCardsOn(ns.db) and ns.Specs.LinesIndependentWanted("miss")
    if on ~= "0" then return "ok", cards and L.STATUS_PLATES_ON or L.MOD_ON .. "." end
    local ok, key = pcall(_G.GetBindingKey, "NAMEPLATES")
    local words = cards and L.STATUS_PLATES_OFF or L.MOD_OFF .. "."
    if ok and ns.Plain(key) and type(key) == "string" and key ~= "" then words = words .. " " .. L.STATUS_PLATES_KEY:format(key) end
    return "note", words
end
-- The switches in front of each sound: with its display off a chosen one stays silent.
local HEARD
do
    local function Card(option) return function(db) return ns.ProcCardsOn(db) and db[option] ~= false end end
    local function Tile() return ns.ClassDisplaysOn() end
    local function Routine() return not ns.WarningsOnly() end
    local function Seal(db) return ns.ProcsOn(db) and db.seals ~= false and ns.wrathKnown ~= false end
    local function Miss(card) return function(db) return ns.MissCardsOn(db) and db[card] ~= false end end
    local function Warn(...)
        local keys = { ... }
        return function(db)
            for _, key in ipairs(keys) do if db.combatWarnings ~= false and db[key] ~= false then return true end end
        end
    end
    HEARD = {
        sndWindfury = function(db) return ns.ProcsOn(db) and db.windfury ~= false end, sndSeal1 = Seal, sndSeal2 = Seal, sndSeal3 = Seal,
        sndHoJ = function(db) return ns.ProcsOn(db) and ns.HojSoundPause(db) == nil end,
        sndExtraAttack = Card("xaShow"), sndDeathMark = Card("rogueDeathMark"),
        sndMaelstrom = function(db) return Card("enhCard")(db) and ns.Enhancement.TileOn() end,
        sndTwist = function(db) return ns.ClassDisplaysOn(db) and ns.TwistOn() end, sndHammer = function(db) return ns.HolyCuesOn(db) and db.hammer ~= false end,
        sndShieldDown = Tile, sndTankCDExpiring = Tile,
        sndTauntMissed = Miss("protTauntCard"), sndTauntResisted = Miss("warriorTauntCard"), sndGrowlResisted = Miss("bearGrowlCard"),
        sndThreatWarn = function() return ns.Plates.ThreatWarnProfile() end, sndTotem = Warn("totemHint"), sndImbue = Warn("imbueHint", "imbueSoon"),
        sndPull = function(db) return db.pullHorn ~= false end, sndPullOpener = Routine, sndRealLoot = Routine, sndConsumable = Routine,
    }
end
function WK.SoundFact()
    local picked, count, channel, gone = 0, 0, ns.SoundChannel(), nil
    -- The rows of the sounds' own page: what this character can hear at all.
    for _, item in ipairs(rawget(WK.EnsurePage((WK.IndexOf("sounds")), true), "searchItems") or {}) do
        local key = rawget(item.row, "setting")
        if type(key) == "string" and key:find("^snd") and (not item.visible or item.visible() == true)
            and ns.db[key] and ns.db[key] ~= "none" then
            picked = picked + 1
            if not HEARD[key] or HEARD[key](ns.db) then count, gone = count + 1, gone or ns.SoundGone(ns.db[key]) end
        end
    end
    if count == 0 then return "off", picked == 0 and L.STATUS_SOUND_NONE or L.STATUS_SOUND_RESTS:format(picked) end
    local function Quiet(switch, volume) return GameSetting(switch) == "0" or tonumber(GameSetting(volume)) == 0 end
    local own = { SFX = "SFX", Music = "Music", Ambience = "Ambience", Dialog = "Dialog" }
    if Quiet("Sound_EnableAllSound", "Sound_MasterVolume")
        or own[channel] and Quiet("Sound_Enable" .. own[channel], "Sound_" .. own[channel] .. "Volume") then
        return "bad", L.STATUS_SOUND_MUTED:format(count)
    end
    if gone then return "bad", L.STATUS_SOUND_GONE:format(gone) end
    return "ok", L.STATUS_SOUND_ON:format(count, L["CHANNEL_" .. channel:upper()])
end
local function StatusPage(page)
    page.checks = {}
    local GAP, LIGHT = 34, 12
    for i, line in ipairs({ { "tile", L.MOD_SPEC, WK.TileFact }, { "log", L.TAB_LOG, WK.LogFact, L.LOG_TIP },
        { "plates", L.STATUS_PLATES, WK.PlateFact }, { "sound", L.MOD_AREA_SOUNDS, WK.SoundFact } }) do
        local row = Row(page, line[2], line[4])
        row.wide = true
        row.light = UI.Shape(row, "ARTWORK", UI.SHAPE.circle)
        row.light:SetSize(LIGHT, LIGHT)
        row.light:SetPoint("LEFT", row, "LEFT", 6, 0)
        WK.Track(row.label, "NAV")
        WK.Font(row.label, "NAV")
        row.words = Body(row, "BODY", COLOR.muted, "")
        row.button = Button(row, "", 148, true, function()
            if InCombatLockdown() then ns.Print(L.UNLOCK_COMBAT) elseif row.mend then row.mend() end
        end)
        row.button:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        if i > 1 then
            local rule = Fill(row, "ARTWORK", COLOR.line, 0.7)
            rule:SetPoint("TOPLEFT")
            rule:SetPoint("TOPRIGHT")
            rule:SetHeight(winCtx.PX)
            winCtx.scaleTracked.h[#winCtx.scaleTracked.h + 1] = rule
        end
        function row:Refresh()
            local word, mend
            self.state, self.said, word, mend = line[3]()
            Tint(self.words, COLOR.muted)
            self.words:SetText(self.said)
            local c = WK.LIGHTS[self.state]
            self.light:SetVertexColor(c[1], c[2], c[3])
            self.mend = word and mend or false
            self.button:SetShown(self.mend ~= false and not InCombatLockdown())
            if self.mend then self.button.label:SetText(word); WK.FitButton(self.button) end
            -- The time since the last card goes on while the page is open.
            local last = line[1] == "log" and ns.LastCard()
            if last and page:IsVisible() and not page.ticks then
                page.ticks = true
                ns.After(last < 90 and 1 or 30, function() page.ticks = nil; if page:IsVisible() then row:Refresh() end end)
            end
        end
        function row:measure()
            local room = WK.InnerWidth() - GAP - (self.button:IsShown() and self.button:GetWidth() + 16 or 0)
            local head = WK.TextHeight(self.label, room, WIN.NAV)
            local height = 24 + head + 4 + WK.TextHeight(self.words, room, WIN.BODY)
            self.label:ClearAllPoints()
            self.label:SetPoint("TOPLEFT", self, "TOPLEFT", GAP, -12)
            self.words:ClearAllPoints()
            self.words:SetPoint("TOPLEFT", self, "TOPLEFT", GAP, -12 - head - 4)
            return 4 * math.ceil(height / 4)
        end
        TrackWidget(row)
        page.checks[line[1]] = row
    end
    -- Nameplates and sounds are the game's own settings: a key pressed or a volume changed with this page open shows at once.
    local watch = CreateFrame("Frame", nil, page)
    watch:SetScript("OnEvent", ns.RefreshLogStatus)
    opened[page] = function()
        if not InCombatLockdown() and not watch:IsEventRegistered("CVAR_UPDATE") then watch:RegisterEvent("CVAR_UPDATE") end
        for _, row in pairs(page.checks) do row:Refresh() end
        Relayout(page)
    end
end

-- The page's footer: the version (on the author's machine, ns.DEV, the diagnostic switch in its place; a release
-- has none), and at the right what concerns all of the addon. Apart from BuildWindow, whose closure has to stay
-- under Lua 5.1's 60 upvalues.
local function BuildFooter(f)
    local foot = CreateFrame("Frame", nil, f)
    foot:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", WIN.NAV_W + WIN.PAD, 0)
    foot:SetSize(WIN.PAGE_W, WIN.FOOTER_H)
    local rule = Fill(foot, "ARTWORK", COLOR.line)
    rule:SetHeight(winCtx.PX)
    rule:SetPoint("TOPLEFT")
    rule:SetPoint("TOPRIGHT")
    winCtx.scaleTracked.h[#winCtx.scaleTracked.h + 1] = rule
    if ns.DEV then
        local traceOn, setTrace = Bind("trace")
        local trace = Toggle(foot, traceOn, function(on)
            setTrace(on)
            ns.ApplyTrace()
        end)
        trace:SetPoint("LEFT")
        local label = CreateFrame("Button", nil, foot)
        label:SetSize(120, 20)
        label:SetPoint("LEFT", trace, "RIGHT", 8, 0)
        label.text = Text(label, "META", COLOR.dim, L.TRACE)
        label.text:SetPoint("LEFT")
        label:SetScript("OnClick", function() trace:Flip() end)
        label:SetScript("OnEnter", function(self) ShowTip(self, L.TRACE, L.TRACE_TIP) end)
        label:SetScript("OnLeave", HideTip)
    end
    f.unlockBtn = UnlockButton(foot, 108, function() return MoveText("FALLBACK_TIP") end)
    f.unlockBtn:SetPoint("RIGHT")
    local function phases()
        return {
            { key = "before", label = L.V1_BEFORE },
            { key = "combat", label = L.V1_FIGHT },
            { key = "after", label = L.V1_AFTER },
        }
    end
    local test = Picker(foot, 148, phases, function() return winCtx.phase or "combat" end, function(key)
        if InCombatLockdown() then ns.Print(L.UNLOCK_COMBAT); return end
        winCtx.phase = key
        if ns.Preview(key) == false then
            local def = ns.Modules.byKey[key == "before" and "pullOpener" or "realLoot"]
            ns.Print(key ~= "combat" and ns.Modules.Pause(def) or key == "before" and L.V1_BEFORE_EMPTY or key == "after" and L.V1_AFTER_EMPTY
                or L.V1_NO_PREVIEW)
        end
    end, false)
    local refresh = test.Refresh
    function test:Refresh()
        refresh(self)
        self.label:SetText(ns.DEV and L.TEST or L.V1_PREVIEW)
        UI.Action(self, "eye", 10)
    end
    test:SetPoint("RIGHT", f.unlockBtn, "LEFT", -8, 0)
    f.phasePicker = test
    f.intro = GhostButton(foot, L.INTRO_BUTTON, 88, function()
        if ns.Intro and ns.Intro.Show then ns.Intro.Show() end
    end, L.HELP_INTRO)
    UI.Action(f.intro, "play")
    if ns.DEV then f.intro:SetPoint("RIGHT", test, "LEFT", -8, 0)
    else f.intro:SetPoint("LEFT", foot, "LEFT", -8, 0) end
    -- Back to the defaults takes two clicks: the first only arms the button, for a few seconds.
    local reset = GhostButton(foot, L.RESET, WIN.RESET_W, nil, L.RESET_TIP)
    reset:SetPoint("RIGHT", ns.DEV and f.intro or test, "LEFT", ns.DEV and -4 or -24, 0)
    f.reset = reset
    local armed
    local function Disarm()
        armed = nil
        reset.label:SetText(L.RESET)
        reset:SetPrimary(false)
        UI.Action(reset, "restore")
    end
    winCtx.disarmReset = function() if armed then Disarm() end end
    reset:SetScript("OnClick", function(self)
        if armed then
            Disarm()
            ResetSettings()
            return
        end
        local token = {}
        armed = token
        self.label:SetText(L.RESET_CONFIRM)
        self:SetPrimary(true, true)
        UI.Action(self, "check")
        ns.After(4, function()
            if armed == token then Disarm() end
        end)
    end)
    Disarm()
    return foot
end

-- As the window comes up every control takes the settings anew. Once a fight is over, what is read of
-- the combat log is read anew too (the status line on its page): while the window is up, by a look
-- every AFTER_FIGHT seconds at whether the fight has ended. Nothing is registered for it, and in a
-- fight nothing is read.
local function WatchFights(f)
    local fought, waited = false, 0
    f:SetScript("OnShow", function()
        fought, waited = false, 0
        local opening = winCtx.openAt
        winCtx.openAt = nil
        -- The running text in the font that stands now (a chosen font may come only after the window was built).
        ns.RefreshBodyFonts(true)
        ClearListKeys()
        RestoreKeybindCapture()
        WK.RefreshWindow(false, opening)
    end)
    f:SetScript("OnUpdate", function(_, elapsed)
        waited = waited + (tonumber(elapsed) or 0)
        if waited < WIN.AFTER_FIGHT then return end
        waited = 0
        local fighting = CombatLocked()
        if fighting and kbState.stop then StopKeybindCapture() end
        if fought and not fighting then
            ClearListKeys()
            RestoreKeybindCapture()
            ns.OptionsChanged()
        elseif not fighting and winCtx.guideView and winCtx.guideView:IsShown() then
            -- A fight over between two looks (under half a second) leaves no trace in "fought": scenes still waiting
            -- are built at the next look out of it.
            winCtx.guideView:Scenes(true)
        end
        fought = fighting
    end)
end

-- What a page reads anew as it opens (opened, filled as its rows are built).
local function PageOpened(page)
    if opened[page] then opened[page]() end
end

-- Sounds and Tile look kept apart from BuildWindow to stay comfortably under Lua 5.1's 60-upvalue limit.
local CHANNEL_NAMES = { Master = "MASTER_VOLUME", SFX = "FX_VOLUME", Music = "MUSIC_VOLUME",
    Ambience = "AMBIENCE_VOLUME", Dialog = "DIALOG_VOLUME" }
local function BuildCustomSounds(sounds)
    Section(sounds, L.SEC_CUSTOM_SOUNDS, nil, nil, "INV_Misc_Bell_01")
    local wrap = CreateFrame("Frame", nil, sounds)
    wrap.wide = true
    local hint = Body(wrap, "HINT", COLOR.dim, L.CUSTOM_SND_HINT)
    hint:SetPoint("TOPLEFT", wrap, "TOPLEFT", 8, -4)
    hint:SetPoint("TOPRIGHT", wrap, "TOPRIGHT", -8, -4)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(true)

    local bar = CreateFrame("Frame", nil, wrap)
    bar:SetHeight(40)
    bar.bg = Fill(bar, "BACKGROUND", COLOR.menuRaised, 0.45)
    bar.bg:SetAllPoints()
    bar.rim = Border(bar, COLOR.line, winCtx.PX, "BORDER", 0.9)

    local edit = UI.EditBox(bar)
    edit:SetHeight(WIN.BTN_H)
    if edit.SetMaxLetters then edit:SetMaxLetters(200) end
    WK.Font(WK.Track(edit, "BODY"), "BODY")
    edit:SetTextColor(COLOR.text[1], COLOR.text[2], COLOR.text[3])
    edit.bg = Fill(edit, "BACKGROUND", COLOR.inset, 1)
    edit.bg:SetAllPoints()
    edit.rim = Border(edit, COLOR.line, winCtx.PX, "BORDER", 1)
    if edit.SetTextInsets then edit:SetTextInsets(8, 8, 0, 0) end

    local prompt = Body(edit, "HINT", COLOR.dim, L.CUSTOM_SND_PROMPT)
    prompt:SetPoint("LEFT", edit, "LEFT", 8, 0)
    prompt:SetPoint("RIGHT", edit, "RIGHT", -8, 0)
    prompt:SetJustifyH("LEFT")
    if prompt.SetWordWrap then prompt:SetWordWrap(false) end
    local function SyncPrompt()
        local txt = edit:GetText()
        prompt:SetShown(not edit:HasFocus() and (type(txt) ~= "string" or txt == ""))
    end

    local statusText, statusColor = nil, COLOR.dim
    local status = Body(wrap, "HINT", COLOR.dim, "")
    status:SetJustifyH("LEFT")
    status:SetWordWrap(true)
    status:Hide()

    local listBox = CreateFrame("Frame", nil, wrap)
    listBox.bg = Fill(listBox, "BACKGROUND", COLOR.inset, 0.85)
    listBox.bg:SetAllPoints()
    Border(listBox, COLOR.line, winCtx.PX, "BORDER", 1)
    listBox:Hide()

    local rows, lastH = {}, 0
    local function EnsureRow(i)
        if rows[i] then return rows[i] end
        local r = CreateFrame("Frame", nil, listBox)
        r.bg = Fill(r, "BACKGROUND", COLOR.menuRaised, 0.5)
        r.bg:SetAllPoints()
        r.del = Button(r, "x", 28, false, function()
            if r._path and ns.RemoveCustomSound(r._path) then
                statusText = nil
                ns.OptionsChanged()
            end
        end)
        WK.Compact(r.del, 28, 28, true)
        UI.Action(r.del, "trash", "only", 14)
        r.del:SetPoint("RIGHT", r, "RIGHT", -4, 0)

        r.play = Button(r, L.PLAY, 28, false, function()
            if r._path then ns.PlaySoundKey("file:" .. r._path) end
        end)
        WK.Compact(r.play, 28, 28, true)
        UI.Action(r.play, "play", "only", 12)
        r.play:SetPoint("RIGHT", r.del, "LEFT", -4, 0)

        r.name = Body(r, "BUTTON", COLOR.text, "")
        r.name:SetPoint("LEFT", r, "LEFT", 8, 0)
        r.name:SetPoint("RIGHT", r.play, "LEFT", -8, 0)
        r.name:SetJustifyH("LEFT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r:Hide()
        rows[i] = r
        return r
    end

    local RefreshCustom
    local function Submit()
        local entry, played, err = ns.AddCustomSound(edit:GetText())
        if entry and not err then
            edit:SetText("")
            statusText = played and L.CUSTOM_SND_ADDED or L.CUSTOM_SND_RESTART
            statusColor = played and UI.SIGNAL.run.text or COLOR.dim
            ns.OptionsChanged()
        elseif err == "exists" then
            statusText, statusColor = L.CUSTOM_SND_EXISTS, COLOR.dim
        elseif err == "full" then
            statusText, statusColor = L.CUSTOM_SND_FULL, COLOR.warn or COLOR.text
        elseif err ~= "empty" then
            statusText, statusColor = L.CUSTOM_SND_INVALID, COLOR.warn or COLOR.text
        end
        SyncPrompt()
        RefreshCustom()
    end

    local addBtn = Button(bar, L.CUSTOM_SND_ADD, 96, false, Submit)
    addBtn:SetHeight(WIN.BTN_H)
    addBtn:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
    edit:SetPoint("LEFT", bar, "LEFT", 6, 0)
    edit:SetPoint("RIGHT", addBtn, "LEFT", -8, 0)

    edit:SetScript("OnEnterPressed", function(self) Submit(); self:ClearFocus(); SyncPrompt() end)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus(); SyncPrompt() end)
    edit:SetScript("OnEditFocusGained", function(self)
        StopKeybindCapture()
        PaintBorder(self.rim, COLOR.menuMark, 1)
        SyncPrompt()
    end)
    edit:SetScript("OnEditFocusLost", function(self)
        PaintBorder(self.rim, COLOR.line, 1)
        SyncPrompt()
    end)
    edit:SetScript("OnTextChanged", function()
        if statusText then statusText = nil; RefreshCustom() end
        SyncPrompt()
    end)

    RefreshCustom = function(fitting)
        local innerW = math.max(200, (WIN.PAGE_W - 2 * WIN.BOX_PAD) - 16)
        local hintH = math.max(18, WK.TextHeight(hint, innerW, WIN.HINT))
        hint:ClearAllPoints()
        hint:SetPoint("TOPLEFT", wrap, "TOPLEFT", 8, -4)
        hint:SetPoint("TOPRIGHT", wrap, "TOPRIGHT", -8, -4)
        local y = 4 + hintH + 8

        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", wrap, "TOPLEFT", 8, -y)
        bar:SetPoint("TOPRIGHT", wrap, "TOPRIGHT", -8, -y)
        y = y + 40

        if statusText and statusText ~= "" then
            status:SetText(statusText)
            status:SetTextColor(statusColor[1], statusColor[2], statusColor[3])
            local stH = math.max(16, WK.TextHeight(status, innerW, WIN.HINT))
            status:ClearAllPoints()
            status:SetPoint("TOPLEFT", wrap, "TOPLEFT", 8, -(y + 4))
            status:SetPoint("TOPRIGHT", wrap, "TOPRIGHT", -8, -(y + 4))
            status:Show()
            y = y + stH + 6
        else
            status:Hide()
        end

        local list = ns.GetCustomSounds()
        local count = #list
        local defaultDir = (ns.CUSTOM_SOUND_DIR or ""):lower()
        if count > 0 then
            local ly = 4
            for i = 1, count do
                local r = EnsureRow(i)
                local item = list[i]
                r._path = item.path
                local display = item.name
                if defaultDir ~= "" and item.path:lower():sub(1, #defaultDir) ~= defaultDir then
                    display = item.name .. "  |cff8c96a6(" .. item.path .. ")|r"
                end
                r.name:SetText(display)
                r:SetHeight(32)
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", listBox, "TOPLEFT", 4, -ly)
                r:SetPoint("TOPRIGHT", listBox, "TOPRIGHT", -4, -ly)
                r:Show()
                ly = ly + 36
            end
            for i = count + 1, #rows do rows[i]._path = nil; rows[i]:Hide() end
            listBox:ClearAllPoints()
            listBox:SetPoint("TOPLEFT", wrap, "TOPLEFT", 8, -(y + 6))
            listBox:SetPoint("TOPRIGHT", wrap, "TOPRIGHT", -8, -(y + 6))
            listBox:SetHeight(ly)
            listBox:Show()
            y = y + 6 + ly + 4
        else
            for i = 1, #rows do rows[i]._path = nil; rows[i]:Hide() end
            listBox:Hide()
            y = y + 6
        end

        if y ~= lastH then
            lastH = y
            wrap.dynamicHeight = y
            wrap:SetHeight(y)
            if not fitting then Relayout(sounds) end
        end
    end

    wrap.edit, wrap.addBtn, wrap.soundRows, wrap.RefreshCustom = edit, addBtn, rows, RefreshCustom
    wrap.setting = "customSounds"
    sounds.customSounds = wrap
    Place(sounds, wrap, 92)
    local sItems = rawget(sounds, "searchItems")
    if not sItems then sItems = {}; rawset(sounds, "searchItems", sItems) end
    sItems[#sItems + 1] = {
        row = wrap, label = L.SEC_CUSTOM_SOUNDS, tip = L.CUSTOM_SND_HINT, section = L.SEC_CUSTOM_SOUNDS,
    }
    sounds.FitContents = function() RefreshCustom(true) end
    ns.OnCustomSoundsChange(function()
        listed[ns.SoundList] = nil
        CloseList()
        RefreshCustom()
    end)
    sounds:HookScript("OnShow", function() RefreshCustom() end)
    RefreshCustom(true)
    SyncPrompt()
end

local function BuildSoundsPage(sounds)
    local function ModOn(modKey)
        return function()
            local def = ns.Modules.byKey[modKey]
            return def ~= nil and ns.Modules.On(def)
        end
    end
    local function MeleeProc()
        return WK.Melee() and ns.Modules.On(ns.Modules.byKey.procModule)
    end
    local function PalRetSound()
        return Paladin() and (ns.wrathKnown ~= false or ns.TwistOn())
    end
    PickerRow(sounds, "soundChannel", L.SOUND_CHANNEL, L.SOUND_CHANNEL_TIP, function()
        local channels = {}
        for n, key in ipairs(ns.SOUND_CHANNELS) do
            local game = _G[CHANNEL_NAMES[key]]
            local label = (type(game) == "string" and game ~= "") and game or L["CHANNEL_" .. key:upper()]
            channels[n] = { key = key, label = label }
        end
        return channels
    end)
    Section(sounds, L.SEC_EXTRA, MeleeProc)
    SoundRow(sounds, "sndWindfury", L.SND_WINDFURY, L.SND_WINDFURY_TIP, MeleeProc)
    SoundRow(sounds, "sndHoJ", L.SND_HOJ, L.SND_HOJ_TIP, MeleeProc)
    SoundRow(sounds, "sndExtraAttack", L.XA_SND, L.XA_SND_TIP, MeleeProc)
    if ns.PullLight and L.SND_PULL then
        local pullVis = ModOn("pullLight")
        Section(sounds, L.SEC_PULL_SOUND, pullVis)
        SoundRow(sounds, "sndPull", L.SND_PULL, L.SND_PULL_TIP, pullVis)
    end
    if ns.RealLoot and L.SND_REAL_LOOT then
        local realVis = ModOn("realLoot")
        Section(sounds, L.SEC_REAL_SOUND, realVis)
        SoundRow(sounds, "sndRealLoot", L.SND_REAL_LOOT, L.SND_REAL_LOOT_TIP, realVis)
    end
    if ns.PullOpener and L.PO_SND then
        local opener = function()
            return ns.PullOpener.Supported() == true and ns.Modules.On(ns.Modules.byKey.pullOpener)
        end
        Section(sounds, L.PO_SND_SEC, opener)
        SoundRow(sounds, "sndPullOpener", L.PO_SND, L.PO_SND_TIP, opener)
    end
    local paladin, shaman = ClassColor("paladin"), ClassColor("shaman")
    Section(sounds, L.SND_SEC_SEALS or L.SEC_SEALS, PalRetSound, paladin)
    SoundRow(sounds, "sndSeal1", L.SND_SEAL1, nil, PalRetSound)
    SoundRow(sounds, "sndSeal2", L.SND_SEAL2, nil, PalRetSound)
    SoundRow(sounds, "sndSeal3", L.SND_SEAL3, nil, PalRetSound)
    Section(sounds, L.SND_SEC_TWIST or L.SEC_TWIST, Paladin, paladin)
    SoundRow(sounds, "sndTwist", L.SND_TWIST, L.SND_TWIST_TIP, PalRetSound)
    SoundRow(sounds, "sndHammer", L.SND_HAMMER, L.SND_HAMMER_TIP, function()
        return Paladin() and (not ns.db or ns.db.holyCues ~= false) and ns.Hammer.Learned()
    end)
    Section(sounds, L.SND_SEC_SHAMAN or L.SEC_SHAMAN, Shaman, shaman)
    SoundRow(sounds, "sndTotem", L.SND_TOTEM, L.SND_TOTEM_TIP, function() return Shaman() and ns.Reminders.HasTotem() ~= false end)
    SoundRow(sounds, "sndImbue", L.SND_IMBUE, L.SND_IMBUE_TIP, Shaman)
    -- The spec features' sounds (Specs.lua, S.SoundRow), filtered by active module and spec.
    local section, group
    for _, sound in ipairs(ns.Specs and ns.Specs.sounds or {}) do if not sound.placed then
        local token = (sound.group or ""):upper()
        local baseVis
        if token ~= "" and token ~= "ALL" then
            baseVis = token == "PALADIN" and Paladin or (token == "SHAMAN" and Shaman) or ClassIs(token)
        end
        local key, sec = sound.key, sound.section
        local rowVis = baseVis
        if key == "sndConsumable" then
            rowVis = ModOn("consumables")
        elseif key == "sndThreatWarn" then
            -- Where the warning itself comes: a druid's in Bear Form, whatever role the group gave.
            rowVis = function() return (not baseVis or baseVis()) and ns.Plates.ThreatWarnProfile() end
        elseif sec == "SEC_PROT" then
            rowVis = function()
                return Paladin() and (key ~= "sndShieldDown" and ns.Prot.Active() or ns.Specs.Has("holyShield"))
            end
        elseif sec == "SEC_TANKING_WARRIOR" then
            rowVis = function()
                return ClassIs("WARRIOR")() and (key ~= "sndTauntResisted" and ns.TankCDs.IsTank() or ns.Tanks.WarriorProfile())
                    and (key ~= "sndTankCDExpiring" or ns.TankCDs.Learned(true))
            end
        elseif sec == "SEC_TANKING_DRUID" then
            rowVis = function()
                if not ClassIs("DRUID")() then return false end
                if key == "sndGrowlResisted" then
                    return not (ns.Specs and ns.Specs.Knows and ns.Specs.Knows("growl") == false)
                end
                return ns.TankCDs.IsTank() and (key ~= "sndTankCDExpiring" or ns.TankCDs.Learned(true))
            end
        elseif sec == "ENH_SND_SEC" then
            rowVis = function()
                return Shaman() and (ns.Specs and ns.Specs.Has("maelstromWeapon") == true)
            end
        elseif sec == "ROGUE_SND_SEC" then
            rowVis = function()
                return ClassIs("ROGUE")() and (ns.Specs and ns.Specs.Has("deathMark") == true)
            end
        elseif key == "sndInterrupt" then
            rowVis = function()
                return (not baseVis or baseVis()) and ns.MissCardsOn() and (not ns.db or ns.db.interruptCard ~= false)
                    and ns.Interrupts.Learned() ~= false
            end
        end
        if sec ~= section or sound.group ~= group then
            section, group = sec, sound.group
            Section(sounds, L[sec] or sec, baseVis, (token ~= "" and token ~= "ALL") and ClassColor(sound.group) or nil)
        end
        SoundRow(sounds, key, L[sound.label] or sound.label, L[sound.tip] or sound.tip, rowVis)
    end end
    BuildCustomSounds(sounds)
end

local function TwistEnabled() return ns.TwistOn() or (ns.db ~= nil and ns.db.twist == true) end
local function OtherPaladinTiles()
    return ProtTiles() or HolyPaladinTile() or RetShockTile()
        or (ns.AbilityCard ~= nil and ns.AbilityCard.Active ~= nil and ns.AbilityCard.Active("PALADIN") == true)
end
local function TwistOff() return Paladin() and ns.db ~= nil and not TwistEnabled() and not OtherPaladinTiles() end
local function SealChipOff()
    return not ns.SealChipOn()
end
local function BuildLookPage(look)
    Section(look, L.SEC_TILE)
    SegmentRow(look, "tileLayout", L.TILE_LAYOUT, L.TILE_LAYOUT_TIP, 168,
        { { "card", L.TILE_LAYOUT_CARD }, { "row", L.TILE_LAYOUT_ROW } })
    -- The tiles are built once, as the addon loads: another layout stands after a reload.
    local again = Row(look, L.LOG_RELOAD, L.TILE_LAYOUT_TIP, nil, function()
        return ns.db ~= nil and (ns.db.tileLayout == "row") ~= ns.tileRow and not InCombatLockdown()
    end)
    again.button = Button(again, L.LOGCOLORS_RELOAD, 132, true, function()
        if InCombatLockdown() then ns.Print(L.UNLOCK_COMBAT) elseif ReloadUI then ReloadUI() end
    end)
    again.button:SetPoint("RIGHT", again, "RIGHT", -8, 0)
    again.control, look.tileReload = again.button, again
    ToggleRow(look, "softMotion", L.V1_MOTION, L.V1_MOTION_TIP, L.V1_MOTION_HINT)
    -- Under it stands which ones: the rest of a tile is no group of its own.
    local _, dockSet = Bind("tileSideDock")
    local dock = SegmentRow(look, "tileSideDock", L.TILE_SIDE_DOCK, L.TILE_SIDE_DOCK_TIP, 196,
        { { "balanced", L.TILE_DOCK_BALANCED }, { "free", L.TILE_DOCK_FREE } }, false, " ",
        function() return ns.Specs ~= nil and #ns.Specs.SideGroups() > 0 end,
        function() return ns.db and ns.db.tileSideDock == "free" and "free" or "balanced" end, dockSet)
    WK.OnVisit(look, function()
        function dock:Refresh() self.hint:SetText(table.concat(ns.Specs.SideGroups(), " · ")) end
        TrackWidget(dock)
    end)
    Section(look, L.SEC_HIGHLIGHT)
    PickerRow(look, "twistGlow", L.GLOW, L.GLOW_TIP, function()
        local kinds = {}
        -- Workaround for wowlua-ls 1.0.0 scope bug inside chained PickerRow(...).dimBy
        ---@diagnostic disable-next-line: undefined-global
        for n, kind in ipairs(ns.Twist.GLOWS) do kinds[n] = { key = kind, label = L["GLOW_" .. kind:upper()] } end
        return kinds
    end, nil, ns.Twist.GlowKind).dimBy = TwistOff
    local colors = {}
    for n, key in ipairs(ns.Twist.GLOW_COLOR_ORDER) do colors[n] = { key, L["COLOR_" .. key:upper()] } end
    SegmentRow(look, "twistGlowColor", L.GLOW_COLOR, L.GLOW_COLOR_TIP, 252, colors).dimBy = TwistOff
    -- The active seal is a paladin's alone.
    Section(look, L.SEC_ACTIVE_SEAL, Paladin, nil, 20154)
    local shapes = {}
    for n, key in ipairs(ns.Twist.SEAL_STYLES) do shapes[n] = { key, L["SEAL_" .. key:upper()] } end
    local shape = SegmentRow(look, "sealStyle", L.SEAL_STYLE, L.SEAL_STYLE_TIP, 252, shapes, nil, nil, Paladin)
    shape.dimBy = SealChipOff
    local size = SliderRow(look, "sealScale", L.SEAL_SIZE, L.SEAL_SIZE_TIP, 0.6, 2.5, 0.05, Percent, true)
    size.dimBy = SealChipOff
    look.items[#look.items].visible, size.searchItem.visible = Paladin, Paladin
    WK.OnVisit(look, function()
        size.hint = Body(size, "HINT", COLOR.dim)
        function size:Refresh()
            local cap = ns.Twist.SealSizeLimit()
            local fixed = ns.db.sealStyle ~= "caption" and cap
            self.label:SetText(fixed and L.SEAL_ALONE or L.SEAL_SIZE)
            self.hint:SetText(fixed and L.SEAL_LINK or cap and L.SEAL_FIT:format(Percent(cap)) or "")
        end
        TrackWidget(size)
    end)
    WK.TileArrangement(look)
end

-- "Needs <Talent>": a row whose feature hangs on a talent the player has not learned stays, dimmed,
-- and says which. Each argument a talent key of Specs.lua, or a list of which any will
-- do. A talent not readable (nil) counts as missing, as everywhere. For a spell a table with learned (a function) and name.
local function Needs(row, ...)
    WK.DrawRow(row)
    local wants = { ... }
    -- Always place "Needs <Talent>" on a dedicated subtitle line below the label so long labels
    -- (e.g. "Sword Specialization / Weaponmaster") never collide with it or push into controls.
    local hadHint = type(row.hint) == "table"
    local note, hint = hadHint and row.hint or nil, nil
    if hadHint then
        local ok, text = pcall(note.GetText, note)
        hint = ok and type(text) == "string" and text or ""
    else
        note = Body(row, "HINT", COLOR.dim, "")
        note:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -24)
        note:Hide()
    end
    local widget = {}
    function widget.Refresh()
        local missing
        for _, want in ipairs(wants) do
            if type(want) ~= "table" or type(want.when) ~= "function" or want.when() then
                local any = type(want) == "table" and want or { want }
                local have = false
                for _, key in ipairs(any) do
                    if ns.Specs and ns.Specs.Talent(key) == true then have = true end
                end
                if type(want) == "table" and want.learned then
                    if not want.learned() then missing = want.name(); break end
                elseif not have then
                    local names = {}
                    for _, key in ipairs(any) do names[#names + 1] = ns.Specs and ns.Specs.TalentName(key) or key end
                    missing = table.concat(names, " / ")
                    break
                end
            end
        end
        row.needsMissing = missing ~= nil
        if not hadHint then
            row.needsTall = missing ~= nil
            row.label:ClearAllPoints()
            if missing then
                row.label:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -6)
                note:SetText(L.NEEDS:format(missing))
                note:Show()
            else
                row.label:SetPoint("LEFT", row, "LEFT", 8, 0)
                note:SetText("")
                note:Hide()
            end
        else
            note:SetText(missing and L.NEEDS:format(missing) or hint or "")
        end
    end
    row.needNote = note
    widget.Refresh()
    TrackWidget(widget, row)
    return row
end

-- A row that captures and displays a WoW keybinding (for Bindings.xml actions such as CLICK Frame:LeftButton).
local function BindingLabel(binding)
    local get = _G.GetBindingKey
    if type(get) ~= "function" then return nil end
    local ok, key = pcall(get, binding)
    if not (ok and type(key) == "string" and key ~= "") then return nil end
    local fmt = _G.GetBindingText
    if type(fmt) == "function" then
        local okF, text = pcall(fmt, key, "KEY_")
        if okF and type(text) == "string" and text ~= "" then return text, key end
    end
    return key, key
end
local function KeybindRow(page, binding, label, tip, hint, visible)
    local fullTip = tip
    if L.KEYBIND_CLEAR_TIP then
        if type(tip) == "function" then
            fullTip = function()
                local t = tip()
                return t and (t .. "\n" .. L.KEYBIND_CLEAR_TIP) or L.KEYBIND_CLEAR_TIP
            end
        else
            fullTip = tip and (tip .. "\n" .. L.KEYBIND_CLEAR_TIP) or L.KEYBIND_CLEAR_TIP
        end
    end
    local row = Row(page, label, fullTip, hint, visible)
    local capturing, confirmKey = false, nil
    local b = Button(row, "", 196, false, nil, fullTip)
    b:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.binding = binding
    local function StopCapture(fromKey)
        if not capturing then return end
        capturing, confirmKey = false, nil
        if kbState.stop == StopCapture then kbState.stop = nil end
        if CombatLocked() then
            -- Never touch EnableKeyboard / SetPropagateKeyboardInput during combat lockdown: hide the
            -- un-protected capture button so it releases all keyboard input immediately, then restore OOC.
            kbState.restore = b
            b:Hide()
            return
        end
        WK.EndKeyCapture(b, fromKey)
        b:SetPrimary(false)
        b:Refresh()
    end
    local function ApplyBinding(newKey)
        if CombatLocked() then ns.Print(L.IN_COMBAT); return end
        local set, get, save, cur = _G.SetBinding, _G.GetBindingKey, _G.SaveBindings, _G.GetCurrentBindingSet
        if type(set) ~= "function" then return end
        local k1, k2
        if type(get) == "function" then
            local ok, a, c = pcall(get, binding)
            if ok then k1, k2 = a, c end
        end
        if newKey then
            local okSet, bound = pcall(set, newKey, binding)
            if not (okSet and bound ~= false) then return end
            -- Only clear the previous primary binding after the new binding succeeded; keep any secondary binding.
            if type(k1) == "string" and k1 ~= "" and k1 ~= newKey then pcall(set, k1) end
        else
            if type(k1) == "string" and k1 ~= "" then pcall(set, k1) end
            if type(k2) == "string" and k2 ~= "" then pcall(set, k2) end
        end
        if type(save) == "function" and type(cur) == "function" then
            local okC, which = pcall(cur)
            if okC and which then pcall(save, which) end
        end
        if ns.Specs and ns.Specs.OnOption then pcall(ns.Specs.OnOption, "keybind") end
        ns.OptionsChanged()
    end
    function b:Refresh()
        if capturing then
            self.label:SetText(confirmKey and (L.HUNTER_KEY_IN_USE or "In use, press again")
                or (L.HUNTER_PRESS_KEY or "Press a key..."))
            self:SetPrimary(true, confirmKey ~= nil)
            return
        end
        local text = BindingLabel(binding)
        self.restColor = text and COLOR.text or COLOR.dim
        self.label:SetText(text or L.HUNTER_UNBOUND or "Not bound")
        self:SetPrimary(false)
    end
    local function CaptureKey(_, key)
        if not capturing then return end
        if CombatLocked() then StopCapture(); ns.Print(L.IN_COMBAT); return end
        if key == "ESCAPE" then StopCapture(true); return end
        local combo = UI.KeyCombo(key)
        if not combo then return end
        -- Require a second press before overwriting an existing binding so players don't accidentally wipe action bars.
        local getAct = _G.GetBindingAction
        if type(getAct) == "function" and confirmKey ~= combo then
            local okA, existing = pcall(getAct, combo)
            if okA and type(existing) == "string" and existing ~= "" and existing ~= binding then
                confirmKey = combo
                b:Refresh()
                return
            end
        end
        StopCapture(true)
        ApplyBinding(combo)
    end
    b:SetScript("OnClick", function(_, button)
        if capturing then StopCapture(); return end
        if CombatLocked() then ns.Print(L.IN_COMBAT); return end
        if button == "RightButton" then
            ApplyBinding(nil)
            return
        end
        if not WK.BeginKeyCapture(b, CaptureKey) then return end
        capturing, confirmKey = true, nil
        kbState.stop = StopCapture
        b:Refresh()
    end)
    b:SetScript("OnHide", function() StopCapture(false) end)
    b:Refresh()
    TrackWidget(b)
    row.control, row.binding = b, binding
    return row
end

-- Drag/drop and Item ID entry share the same baseline. Reserve space for seven digits
-- and the optional school picker even if the player changes text size after opening.
-- Used uniformly by ConsumablesPage.lua and RaidAssist.lua so every custom item input shares one look and rhythm.
function WK.DropInputBar(page, opts, kitOverride)
    opts = opts or {}
    local mkBtn = (kitOverride and kitOverride.Button) or Button
    local mkPlace = (kitOverride and kitOverride.Place) or Place
    local wrap = CreateFrame("Frame", nil, page)
    wrap:SetHeight(48)
    if opts.dimBy ~= nil then wrap.dimBy = opts.dimBy end

    local bar = CreateFrame("Button", nil, wrap)
    bar:SetHeight(44)
    bar:SetPoint("TOPLEFT", wrap, "TOPLEFT", 8, 0)
    bar:SetPoint("TOPRIGHT", wrap, "TOPRIGHT", -8, 0)
    bar.bg = Fill(bar, "BACKGROUND", COLOR.menuRaised, 0.45)
    bar.bg:SetAllPoints()
    bar.rim = Border(bar, COLOR.line, winCtx.PX, "BORDER", 0.9)

    local lbl = Body(bar, "HINT", COLOR.dim, opts.prompt or "")
    lbl:SetPoint("LEFT", bar, "LEFT", 10, 0)
    lbl:SetJustifyH("LEFT")
    if lbl.SetWordWrap then lbl:SetWordWrap(false) end

    local idEdit = UI.EditBox(bar)
    idEdit:SetSize(opts.inputWidth or 88, WIN.BTN_H)
    if idEdit.SetNumeric then idEdit:SetNumeric(true) end
    if idEdit.SetMaxLetters then idEdit:SetMaxLetters(7) end
    WK.Font(WK.Track(idEdit, "META"), "META")
    idEdit:SetTextColor(COLOR.text[1], COLOR.text[2], COLOR.text[3])
    idEdit.bg = Fill(idEdit, "BACKGROUND", COLOR.inset, 1)
    idEdit.bg:SetAllPoints()
    idEdit.rim = Border(idEdit, COLOR.line, winCtx.PX, "BORDER", 1)
    if idEdit.SetTextInsets then idEdit:SetTextInsets(6, 6, 0, 0) end

    local function SubmitText()
        local id = tonumber(idEdit:GetText())
        if id and id > 0 and opts.onSubmit and opts.onSubmit(id) then
            idEdit:SetText("")
            idEdit:ClearFocus()
        end
    end
    local addBtn = mkBtn(bar, opts.addLabel or "Add", opts.addWidth or 68, false, SubmitText, opts.addTip)
    addBtn:SetHeight(WIN.BTN_H)
    addBtn:SetPoint("RIGHT", bar, "RIGHT", -4, 0)

    local editAnchor = addBtn
    if type(opts.extra) == "function" then
        editAnchor = opts.extra(bar, addBtn) or addBtn
    end
    idEdit:SetPoint("RIGHT", editAnchor, "LEFT", -8, 0)

    idEdit:SetScript("OnEnterPressed", function(self)
        local id = tonumber(self:GetText())
        if id and id > 0 and opts.onSubmit and opts.onSubmit(id) then self:SetText("") end
        self:ClearFocus()
    end)
    idEdit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    idEdit:SetScript("OnEditFocusGained", function(self)
        StopKeybindCapture()
        PaintBorder(self.rim, COLOR.menuMark, 1)
    end)
    idEdit:SetScript("OnEditFocusLost", function(self) PaintBorder(self.rim, COLOR.line, 1) end)

    local function AcceptDrop()
        local locked = type(opts.locked) == "function" and opts.locked() or CombatLocked()
        if locked or type(_G.GetCursorInfo) ~= "function" then return end
        local ok, kind, itemID = pcall(_G.GetCursorInfo)
        if ok and kind == "item" and type(itemID) == "number" and itemID > 0 then
            if type(_G.ClearCursor) == "function" then pcall(_G.ClearCursor) end
            if opts.onSubmit then opts.onSubmit(itemID) end
        end
    end
    bar:SetScript("OnReceiveDrag", AcceptDrop)
    bar:SetScript("OnClick", AcceptDrop)
    idEdit:SetScript("OnReceiveDrag", AcceptDrop)
    addBtn:SetScript("OnReceiveDrag", AcceptDrop)
    bar:SetScript("OnEnter", function(self)
        PaintBorder(self.rim, COLOR.menuMark, 0.95)
        Tint(lbl, self.restColor or COLOR.text)
        if opts.tip then ShowTip(self, opts.tipTitle or opts.prompt, opts.tip) end
    end)
    bar:SetScript("OnLeave", function(self)
        PaintBorder(self.rim, self.restRim or COLOR.line, 0.9)
        Tint(lbl, self.restColor or COLOR.dim)
        if opts.tip then HideTip() end
    end)
    bar.label, bar.edit, bar.addBtn, bar.wrap = lbl, idEdit, addBtn, wrap
    wrap.dropBar = bar
    function wrap:measure(dim)
        idEdit:SetHeight(WIN.BTN_H)
        local room = WK.InnerWidth()
        local w = room - 30 - idEdit:GetWidth() - addBtn:GetWidth()
        if editAnchor ~= addBtn then w = w - editAnchor:GetWidth() - 8 end
        local h = math.max(WIN.BTN_H, WK.TextHeight(lbl, w, WIN.HINT)) + 8
        bar:SetHeight(h)
        if opts.dimBy then self:SetAlpha(dim and 0.86 or 1) end
        return math.max(opts.placeHeight or 48, h + 4)
    end
    mkPlace(page, wrap, opts.placeHeight or 48)
    return bar, idEdit, addBtn, wrap
end

local SpecKit
SpecKit = {
    -- Class-wide options now live once on the All Specs tab (classExtras); keep no-ops for spec pages calling them.
    PaladinCues = function() end,
    ShamanCues = function() end,
    BuildPaladinShared = function(page, visible)
        Section(page, L.PALADIN_CUES, visible)
        ToggleRow(page, "holyCues", L.V1_HOLY, L.V1_HOLY_TIP, nil, visible)
        ToggleRow(page, "hammer", L.HAMMER, L.HAMMER_TIP, nil, visible).dimBy = "holyCues"
        ToggleRow(page, "exorcism", L.EXORCISM, L.EXORCISM_TIP, nil, visible).dimBy = "holyCues"
        ToggleRow(page, "holyWrath", L.HOLY_WRATH, L.HOLY_WRATH_TIP, nil, visible).dimBy = "holyCues"
    end,
    BuildShamanShared = function(page, visible)
        Section(page, L.SEC_SHAMAN_TABS, visible)
        ToggleRow(page, "totemHint", L.TOTEM_HINT, L.TOTEM_HINT_TIP, L.TOTEM_HINT_HINT, visible)
        ToggleRow(page, "totemRedrop", L.REDROP_OPT, L.ENH_REDROP_TIP, nil, visible).dimBy = "totemHint"
        ToggleRow(page, "totemCoverage", L.COVERAGE, L.COVERAGE_TIP, L.COVERAGE_HINT, visible)
        SpecKit.SegmentRow(page, "coverStyle", L.COVER_STYLE, L.COVER_STYLE_TIP, 180,
            { { "card", L.COVER_STYLE_CARD }, { "compact", L.COVER_STYLE_COMPACT } }, false, nil, visible).dimBy = "totemCoverage"
        ToggleRow(page, "totemCoverSelf", L.COVER_SELF_OPT, L.COVER_SELF_TIP, L.COVER_SELF_HINT, visible).dimBy = "totemCoverage"
        ToggleRow(page, "imbueHint", L.IMBUE_HINT, L.IMBUE_HINT_TIP, L.IMBUE_HINT_HINT, visible)
        ToggleRow(page, "imbueSoon", L.IMBUE_SOON_OPT, L.IMBUE_SOON_TIP, L.IMBUE_SOON_HINT, visible)
        if L.ENH_SHIELD then
            SpecKit.SegmentRow(page, "shamanShield", L.ENH_SHIELD, L.ENH_SHIELD_TIP, 260, { { "auto", L.RANGE_AUTO },
                { "water", L.ENH_SHIELD_WATER }, { "lightning", L.ENH_SHIELD_LIGHTNING }, { "off", L.RANGE_OFF } }, false, nil, visible)
        end
    end,
    -- A spec page's choices stand in one column (page.segW, from its S.Page: 180 / 240 / 288), so that the left edges
    -- of the bars under each other do not jump; a page without one keeps each row's own width.
    SegmentRow = function(page, key, label, tip, width, ...)
        return SegmentRow(page, key, label, tip, rawget(page, "segW") or width, ...)
    end,
    -- A slider whose 0 turns its feature off says so at 0 ("Off") instead of "0%".
    OffAtZero = function(format)
        return function(v)
            if (tonumber(v) or 0) <= 0 then return L.SLIDER_OFF or "Off" end
            return format(v)
        end
    end,
    Section = Section, Row = Row,
    Heading = function(page, title, _, jumpLabel)
        local head = Section(page, title)
        head.jumpLabel = jumpLabel
        return head
    end,
    ToggleRow = ToggleRow, SliderRow = SliderRow, KeybindRow = KeybindRow,
    SoundRow = SoundRow, PickerRow = PickerRow, Place = Place, Relayout = Relayout, DropInputBar = WK.DropInputBar,
    ShowExample = function(page)
        local stage = winCtx.stage
        if not (stage and stage.specPage and stage.specPage.key == page.key) or CombatLocked() then return end
        stage:Refresh()
        return stage.activeSample
    end,
    Bind = Bind, Needs = Needs, ClassColor = ClassColor, Toggle = Toggle,
    ClassIs = ClassIs, Seconds = Seconds, Percent = Percent, Text = Text, COLOR = COLOR, L = L, Button = Button,
    UnlockButton = UnlockButton,
}

local function WindfuryRowOff()
    local db = ns.db
    -- For a shaman, this very switch can restore the Hand of Justice sound.
    return db ~= nil and db.enabled == false and (not db.sndWindfury or db.sndWindfury == "none")
        and (not db.sndHoJ or db.sndHoJ == "none" or ns.HojSoundPause(db) == "otherTalent")
end

-- The fixed pages' rows, each in a function of its own: BuildWindow stood at Lua 5.1's 60 upvalues
-- (luac5.1 -l); every row helper it named was one of them.
local function OrderControls(row, def)
    local S = ns.Specs
    local byKey = {}
    for _, item in ipairs(def.items) do byKey[item.key] = item end

    local resetBtn = WK.Ghost(row, L.TILE_ORDER_RESET, 136, function()
        S.ResetTileOrder(def.key)
        ns.OptionsChanged()
    end)
    UI.Action(resetBtn, "restore")
    row.control = resetBtn

    local chips = {}
    local n = #def.default
    for i = 1, n do
        local chip = CreateFrame("Frame", nil, row)
        chip:SetHeight(32)
        local bd = chip:CreateTexture(nil, "BORDER")
        bd:SetAllPoints()
        bd:SetColorTexture(COLOR.line[1], COLOR.line[2], COLOR.line[3], 1)
        local inner = chip:CreateTexture(nil, "ARTWORK")
        inner:SetPoint("TOPLEFT", 1, -1)
        inner:SetPoint("BOTTOMRIGHT", -1, 1)
        inner:SetColorTexture(COLOR.menuRaised[1], COLOR.menuRaised[2], COLOR.menuRaised[3], 1)

        local idx = i
        local function Arrow(direction, delta)
            local target = idx + delta
            local arrow = WK.Ghost(chip, direction, 28, function()
                if target < 1 or target > n then return end
                S.SwapTileOrder(def.key, def.default, idx, target)
                ns.OptionsChanged()
            end)
            WK.Compact(arrow, 28, 28, true)
            UI.Action(arrow, delta < 0 and "left" or "right", "only", 16)
            arrow:SetShown(target > 0 and target <= n)
            return arrow
        end
        local leftBtn, rightBtn = Arrow("<", -1), Arrow(">", 1)
        leftBtn:SetPoint("LEFT", chip, "LEFT", 2, 0)
        rightBtn:SetPoint("RIGHT", chip, "RIGHT", -2, 0)
        local icon = chip:CreateTexture(nil, "OVERLAY")
        icon:SetSize(20, 20)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local name = Text(chip, "BUTTON", COLOR.text)
        name:SetJustifyH("LEFT")
        name:SetWordWrap(false)
        chip.leftBtn, chip.rightBtn, chip.icon, chip.name = leftBtn, rightBtn, icon, name
        chips[i] = chip
    end

    function row:Refresh()
        local order = S.TileOrder(def.key, def.default)
        -- In fours: the chips across the page's room at its narrowest (with its scrollbar).
        local avail = WK.InnerWidth()
        local gap = 4
        local cw = 4 * math.floor((avail - (n - 1) * gap) / n / 4)
        for i = 1, n do
            local chip = chips[i]
            local key = order[i]
            local item = byKey[key] or { label = key }
            chip:SetSize(cw, 32)
            chip:ClearAllPoints()
            chip:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8 + (i - 1) * (cw + gap), 8)
            local tex = item.icon and S.SpellTexture and S.SpellTexture(item.icon) or nil
            chip.icon:SetShown(tex ~= nil)
            if tex then chip.icon:SetTexture(tex) end
            local isDE = _G.GetLocale and _G.GetLocale() == "deDE"
            chip.name:SetText((isDE and item.de) or item.label or key)
            WK.Font(chip.name, "BUTTON")
            local iconW = tex and 28 or 0
            local width = UI.TextWidth(chip.name)
            if width + iconW > cw - 68 then
                ns.SetBodyFont(chip.name, WIN.MIN, "")
                width = UI.TextWidth(chip.name)
            end
            local x = math.max(32, math.floor((cw - iconW - width) / 2))
            chip.icon:ClearAllPoints()
            chip.icon:SetPoint("LEFT", chip, "LEFT", x, 0)
            chip.name:ClearAllPoints()
            chip.name:SetPoint("LEFT", chip, "LEFT", x + iconW, 0)
            chip.name:SetPoint("RIGHT", chip, "RIGHT", -32, 0)
        end
        local custom = ns.db and type(ns.db.tileOrder) == "table" and ns.db.tileOrder[def.key] ~= nil
        resetBtn:SetShown(custom)
    end
    row.orderKey, row.chips, row.resetBtn = def.key, chips, resetBtn
    row:Refresh()
    TrackWidget(row)
end

function WK.TileArrangement(look)
    if ns.Specs and ns.Specs.TileOrders then
        Section(look, L.SEC_TILE_LAYOUT)
        for _, def in ipairs(ns.Specs.TileOrders) do
            local vis = def.class and ClassIs(def.class) or nil
            local label = L[def.labelKey] or def.labelKey or def.key
            local row = WK.IndexRow(look, label, L.TILE_ORDER_TIP, nil, vis, 76)
            row.orderRow = true
            WK.OnVisit(look, function() OrderControls(row, def) end)
        end
    end
end

-- Each choice shows its actual glyphs at the selected crit size. Only the
-- labels are needed for search. Create the faces on the first visit.
function WK.CritChoices(page)
    Section(page, L.CRIT_STYLE)
    local row = WK.IndexRow(page, L.CRIT_STYLE, L.CRIT_STYLE_TIP)
    row.setting, row.dimBy = "critStyle", "enabled"
    local choices = {}
    for i, style in ipairs(ns.CRIT_STYLES) do
        choices[i] = { style, L["CRIT_" .. style:upper()] }
    end
    row.searchItem.choices, WK.labels.critStyle = choices, L.CRIT_STYLE
    WK.OnVisit(page, function()
        local get, set = Bind("critStyle", nil, page)
        row.label:Hide()
        row.styles = {}
        for i, choice in ipairs(choices) do
            local b = CreateFrame("Button", nil, row)
            b.value = choice[1]
            local base = Fill(b, "BACKGROUND", COLOR.box)
            base:SetPoint("TOPLEFT", 0, -WIN.BOX_RADIUS)
            base:SetPoint("BOTTOMRIGHT", 0, WIN.BOX_RADIUS)
            UI.PanelEnds(b, base, COLOR.box, WIN.BOX_RADIUS)
            b.fill = Fill(b, "BORDER", COLOR.selected, 0)
            b.fill:SetPoint("BOTTOMLEFT", WIN.BOX_RADIUS, 0)
            b.fill:SetPoint("BOTTOMRIGHT", -WIN.BOX_RADIUS, 0)
            b.fill:SetHeight(32)
            b.label = Text(b, "BUTTON", COLOR.dim, choice[2])
            b.label:SetPoint("BOTTOM", b, "BOTTOM", 0, 10)
            b.example = ns.CritExample(b, b.value)
            b.example:SetPoint("TOPLEFT")
            b.example:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, WIN.BTN_H)
            UI.SetupChoice(b, true)
            b:SetScript("OnClick", function(self) set(self.value) end)
            row.styles[i] = b
        end
        function row:Refresh()
            for _, b in ipairs(self.styles) do
                UI.PaintChoice(b, b.value == get())
                if rawget(b, "check") then b.check:SetShown(b.chosen) end
                b.example:Refresh()
            end
        end
        function row:measure(dim)
            local h, gap = WIN.BTN_H + 52, 8
            local width = (self:GetWidth() + gap) / #self.styles
            self:SetAlpha(dim and WIN.INACTIVE or 1)
            for i, b in ipairs(self.styles) do
                local left = math.floor(width * (i - 1))
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", self, "TOPLEFT", left, 0)
                b:SetSize(math.floor(width * i) - gap - left, h)
                local check = UI.Control(b, "check", 16, 0, COLOR.menuOn)
                b.check = check
                if check then
                    check:ClearAllPoints()
                    check:SetPoint("TOPRIGHT", b, "TOPRIGHT", -8, -8)
                    check:SetShown(b.chosen)
                end
            end
            return h
        end
        TrackWidget(row)
    end)
    return row
end

local function BuildMessagesPage(messages)
    Section(messages, L.SEC_SHOWN)
    -- The module's own switch stands in the page's head. This one only for who turned the cards off and kept the sounds.
    ToggleRow(messages, "enabled", L.SHOW_PROCS, L.ENABLED_TIP, nil, function() return ns.db ~= nil and ns.db.enabled == false end)
    ToggleRow(messages, "windfury", L.SHOW_WINDFURY, L.WINDFURY_TIP, nil, WK.Melee).dimBy = WindfuryRowOff
    if ns.ExtraAttacks then
        ToggleRow(messages, "xaShow", L.XA_PAGE, L.XA_SHOW_TIP, nil, WK.Melee).dimBy = "enabled"
    end
    if ns.DEV then ToggleRow(messages, "wfLines", L.WF_LINES, L.WF_LINES_TIP).dimBy = "enabled" end
    SliderRow(messages, "hold", L.HOLD_FOR, L.HOLD_TIP, 0.5, 4, 0.1, Seconds).dimBy = function()
        return not (ns.ProcCardsOn() or ns.MissCardsOn())
    end
    Section(messages, L.SEC_TEXT)
    FontRow(messages)
    SliderRow(messages, "critScale", L.CRIT_LARGER, L.CRIT_TIP, 1, 1.5, 0.05, Percent).dimBy = "enabled"
    messages.critChoices = WK.CritChoices(messages)
end

local function BuildPlacementPage(placement)
    local _, cards = WK.IndexOf("placement")
    placement.examples = { pos = cards, ox = cards, oy = cards }
    if ns.Plates then
        local pair = { key = "platePlacement", spec = { key = "platePlacement", sample = ns.Plates.PlacementSample } }
        placement.examples.plateDockSide, placement.examples.plateTargetGap = pair, pair
    end
    -- Only where there is something to put back.
    local layout = Row(placement, L.V1_APPLY_LAYOUT, L.V1_APPLY_LAYOUT_TIP, nil, function()
        return ns.CanRestoreLayout() or not ns.IsDefaultLayout()
    end)
    layout.control = Button(layout, L.V1_APPLY_LAYOUT, 156, false, function()
        if CombatLocked() then ns.Print(L.UNLOCK_COMBAT); return end
        local apply = ns.CanRestoreLayout() and ns.RestoreLayout or ns.TryLayout
        if apply() then ns.OptionsChanged() end
    end)
    layout.control:SetPoint("RIGHT", layout, "RIGHT", -8, 0)
    layout.setting = "layoutV3"
    function layout:Refresh()
        local saved = ns.CanRestoreLayout()
        local current = not saved and ns.IsDefaultLayout()
        local item = self.searchItem
        item.label = saved and L.V1_RESTORE or L.V1_APPLY_LAYOUT
        item.hint = saved and L.V1_LAYOUT_SAVED or current and L.V1_LAYOUT_ACTIVE or L.V1_LAYOUT_PROMPT
        item.tip = saved and L.V1_RESTORE_TIP or L.V1_APPLY_LAYOUT_TIP
        self.label:SetText(item.hint)
        self.control.label:SetText(item.label)
        self.control:SetEnabled(not current)
        self.control:SetShown(not current)
        UI.Action(self.control, saved and "restore" or "grid")
    end
    TrackWidget(layout)

    Section(placement, L.SEC_NAMEPLATE)
    SegmentRow(placement, "pos", L.SIDE, L.POS_TIP, 216,
        { { "left", L.POS_LEFT }, { "top", L.POS_TOP }, { "right", L.POS_RIGHT } }, true)
    SliderRow(placement, "ox", L.SHIFT_X, L.SHIFT_X_TIP, -200, 200, 5, Pixels)
    SliderRow(placement, "oy", L.SHIFT_Y, L.SHIFT_Y_TIP, -200, 200, 5, Pixels)
    if ns.Plates and ns.Plates.Supported and L.PLATE_SIGNETS_SEC then
        local plateVis = ns.Plates.Supported
        Section(placement, L.PLATE_SIGNETS_SEC, plateVis)
        SegmentRow(placement, "plateDockSide", L.PLATE_DOCK_SIDE, L.PLATE_DOCK_SIDE_TIP, 180,
            { { "auto", L.RANGE_AUTO }, { "left", L.POS_LEFT }, { "right", L.POS_RIGHT } }, false, nil, plateVis)
        SliderRow(placement, "plateTargetGap", L.PLATE_GAP, L.PLATE_TARGET_GAP_TIP, 0, 80, 1, Pixels, true, nil, plateVis)
    end
    if ns.MultiDot then
        local supported = ns.MultiDot.Supported
        Section(placement, L.DOTS_TITLE, supported)
        ToggleRow(placement, "multiDot", L.DOTS_ON, L.DOTS_ON_TIP, nil, supported).dimBy = "classDisplays"
    end
end

-- A click on a label previews without editing. Bind will refresh the
-- stage on an edit, so switching examples there need not draw it twice.
function WK.SelectExample(control, defer)
    local panel = winCtx.pages[winCtx.shownPage]
    if not panel or not rawget(panel, "examples") or CombatLocked() then return end
    local prev = rawget(panel, "exampleControl")
    if prev == control then return end
    if prev and rawget(prev, "Mark") then prev:Mark(false) end
    panel.exampleControl = control
    if control and rawget(control, "Mark") then control:Mark(true) end
    if not defer then
        winCtx.stage:Pick(PAGES[winCtx.shownPage])
        winCtx.stage:Refresh()
    end
end

local function BuildScalePage(scalePage)
    -- Reuse the feature's own preview without constructing its settings page.
    scalePage.examples = {}
    for name, key in pairs(WK.scaleForPage) do
        local _, page = WK.IndexOf(name)
        scalePage.examples[key] = page
    end
    if ns.Plates then
        scalePage.examples.plateSignetSize = { key = "plateSignetSize", spec = { key = "plateSignetSize", sample = ns.Plates.SizeSample } }
    end
    if ns.TankCDs then
        scalePage.examples.tankCdScale = { key = "tankCdScale", spec = { key = "tankCdScale", sample = ns.TankCDs.Sample } }
    end
    if ns.MultiDot then
        scalePage.examples.dotScale = { key = "dotScale", spec = { key = "dotScale", sample = ns.MultiDot.SizeSample } }
    end
    local function TankSpec()
        return ns.TankCDs ~= nil and ns.TankCDs.IsTank ~= nil and ns.TankCDs.IsTank() == true
    end
    -- Keep related controls together, including on classes without an opener or a tank mode.
    Section(scalePage, L.TAB_CARDS).column = 1
    SegmentRow(scalePage, "largeText", L.V1_TEXT_SIZE, L.V1_TEXT_TIP, 196,
        { { false, L.V1_NORMAL }, { true, L.V1_LARGE } })
    SliderRow(scalePage, "globalScale", L.GLOBAL_SCALE or "Overall", L.GLOBAL_SCALE_TIP,
        0.6, 1.6, 0.05, Percent, true, L.GLOBAL_SCALE_HINT)
    ToggleRow(scalePage, "minimap", L.MINIMAP, L.MINIMAP_TIP, L.MINIMAP_HINT)

    Section(scalePage, L.MOD_GRP_COMBAT).column = 1
    SliderRow(scalePage, "twistScale", L.SCALE_TILES or "Class tiles", L.TILE_SIZE_TIP, 0.5, 2.0, 0.05, Percent, true, nil, HasTiles)
    scalePage.cards = SliderRow(scalePage, "scale", L.SCALE_CARDS or "Proc cards", L.SCALE_TIP, 0.5, 2.0, 0.05, Percent, true)
    SliderRow(scalePage, "warningScale", L.WARNING_SCALE or "Combat warnings & melee", L.WARNING_SCALE_TIP, 0.5, 2.0, 0.05, Percent, true)
    if ns.Plates and ns.Plates.Supported and L.PLATE_SIGNETS_SEC then
        SliderRow(scalePage, "plateSignetSize", L.PLATE_SIGNETS_SEC, nil, 20, 36, 2, Pixels, true, nil, ns.Plates.Supported)
    end
    if ns.MultiDot then
        SliderRow(scalePage, "dotScale", L.DOTS_TITLE, L.DOTS_SIZE_TIP, 0.8, 1.6, 0.05, Percent, true, nil, ns.MultiDot.Supported).dimBy =
            function() return not ns.db.multiDot or not ns.ClassDisplaysOn() end
    end

    Section(scalePage, L.MOD_GRP_GROUP).column = 2
    SliderRow(scalePage, "tankCdScale", L.TANK_CD_SCALE or "Tank cooldown timers", L.TANK_CD_SCALE_TIP, 0.5, 2.0, 0.05, Percent, true, nil, TankSpec)
    if ns.CombatTimer then
        SliderRow(scalePage, "combatTimerScale", L.MOD_TIMER, L.COMBAT_TIMER_SCALE_TIP, 0.5, 2.0, 0.05, Percent, true)
    end
    SliderRow(scalePage, "pullScale", L.PAGE_PULL or "Pull light", L.PULL_SIZE_TIP, 0.5, 2.0, 0.05, Percent, true)
    SliderRow(scalePage, "bannerScale", L.MOD_PRECAST, L.BANNER_SCALE_TIP, 0.5, 2.0, 0.05, Percent, true, nil,
        function() return ns.PullOpener.Supported() end)
    if ns.RaidDebuffs then
        SliderRow(scalePage, "rdBarScale", L.MOD_DEBUFF, L.RD_SCALE_TIP, 0.5, 2.0, 0.05, Percent, true)
    end

    Section(scalePage, L.MOD_GRP_ITEMS).column = 2
    if ns.Consumables then
        local row = SliderRow(scalePage, "consumableScale", L.CONS_SCALE, L.CONS_SCALE_TIP, 0.5, 2.0, 0.05, Percent, true)
        WK.DrawRow(row)
        function row:Refresh()
            local fitted = ns.Consumables.FittedPercent()
            self.label:SetText(fitted and (L.CONS_SCALE .. " " .. L.CONS_SCALE_FIT_TAG:format(fitted)) or L.CONS_SCALE)
        end
        TrackWidget(row)
        function ns.Consumables.RefreshScaleLabel()
            row:Refresh()
            if scalePage:IsVisible() then Relayout(scalePage) end
        end
    end
    if ns.Trinkets then
        SliderRow(scalePage, "trinketScale", L.TRK_SCALE or "Trinket Menu", L.TRK_SCALE_TIP, 0.5, 2.0, 0.05, Percent, true)
    end
    SliderRow(scalePage, "gearProcScale", L.MOD_GEAR, L.GEAR_PROC_SCALE_TIP, 0.5, 2.0, 0.05, Percent, true)
    SliderRow(scalePage, "realScale", L.MOD_REAL, L.REAL_SCALE_TIP, 0.5, 2.0, 0.05, Percent, true)
    SliderRow(scalePage, "lootFeedScale", L.MOD_LOOT, "", 0.5, 2.0, 0.05, Percent, true)
    -- A size of a module that is off is dimmed as the module is in the sidebar.
    local owner = { twistScale = "classDisplays", scale = "procModule", gearProcScale = "gearTimers", warningScale = "combatWarnings",
        pullScale = "pullLight", bannerScale = "pullOpener", combatTimerScale = "combatTimer", consumableScale = "consumables",
        rdBarScale = "rdOn", trinketScale = "trinketMenu", realScale = "realLoot", lootFeedScale = "lootFeed" }
    for _, item in ipairs(scalePage.items) do
        local def = ns.Modules.byKey[owner[rawget(item.frame, "setting") or ""] or ""]
        if def then item.frame.dimBy = function() return not ns.Modules.On(def) end end
        item.low = true   -- up to nine rows in a column: with large text they stand 38 high, so that the page needs no scrolling
    end
end

local function BuildRetPage(seals)
    local twist = seals
    -- Seals: whether and which releases are shown, the switch first and what depends on it under it
    -- (no paladin's switch under ALL CLASSES). How a paladin's own hits are told
    -- is the HIVE log's (Combat log).
    Section(seals, L.SEC_RELEASES, nil, nil, 20375)
    ToggleRow(seals, "seals", L.SHOW_SEALS, L.SEALS_TIP, L.SHOW_SEALS_HINT)
    SegmentRow(seals, "minProcs", L.RELEASES_FROM, L.MIN_PROCS_TIP, 180, { { 1, L.MIN_1 }, { 2, "2+" }, { 3, "3+" } }).dimBy = "seals"
    ToggleRow(seals, "whiff", L.WHIFF, L.WHIFF_TIP).dimBy = "seals"
    -- Every seal hit a card, or releases alone (AllSeals.lua).
    ToggleRow(seals, "allSeals", L.ALL_SEALS, L.ALL_SEALS_TIP, L.ALL_SEALS_HINT).dimBy = "seals"

    -- Twist tile: the rotation, each seal with the count it is switched away at in one row.
    Section(twist, L.SEC_ROTATION, nil, nil, 20154)
    local _, setTwist = Bind("twist")
    SegmentRow(twist, "twist", L.TWIST, L.TWIST_TIP, 180,
        { { "auto", L.RANGE_AUTO }, { "on", L.RANGE_ON }, { "off", L.RANGE_OFF } },
        false, nil, nil,
        function() return ns.TwistMode() end,
        setTwist)
    SegmentRow(twist, nil, L.PATTERN, L.PATTERN_TIP, 180, { { "swap", "3 / 3" }, { "main", "3 / 1" } },
        false, L.PATTERN_HINT, nil, ns.Twist.Pattern, function(pattern)
        ns.Twist.SetPattern(pattern)
        ns.SetOption("twistAtA", ns.db.twistAtA)
        ns.SetOption("twistAtB", ns.db.twistAtB)
        ns.Twist.Apply()
        ns.OptionsChanged()
    end).dimBy = "twist"
    for _, pair in ipairs({ { L.SEAL_A, "twistA", "twistAtA" }, { L.SEAL_B, "twistB", "twistAtB" } }) do
        local row = Row(twist, pair[1], L.AT_TIP)
        row.dimBy = "twist"
        local at = Segments(row, WIN.AT_W, { { 1, "1" }, { 2, "2" }, { 3, "3" } }, Bind(pair[3]))
        at:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        local get, set = Bind(pair[2])
        row.control, row.sideButton = at, Picker(row, WIN.SEAL_PICKER_W, ns.Twist.SealList, get, set, false)
        row.label:SetText("")   -- the seal names itself; the label is the search's
        row.sideButton:SetPoint("RIGHT", at, "LEFT", -8, 0)
        row.setting = pair[2] .. "," .. pair[3]
        row.searchItem.get, row.searchItem.entries = get, ns.Twist.SealList
    end
    SpecKit.PaladinCues(twist)
    -- What stands on the bar with the tile, from left to right.
    Section(twist, L.SEC_BAR or L.SEC_ACTIVE_SEAL, nil, nil, 20154)
    ToggleRow(twist, "sealChip", L.SEAL_CHIP, L.SEAL_CHIP_TIP)
    if ns.TwistJudge then ToggleRow(twist, "twistJudge", L.TWIST_JUDGE, L.TWIST_JUDGE_TIP, L.TWIST_JUDGE_HINT).dimBy = "twist" end
    if ns.RetShock and L.RET_VENG_OPT then
        ToggleRow(twist, "retVengeance", L.RET_VENG_OPT, L.RET_VENG_TIP)
    end
    if ns.RetShock and L.RET_SHOCK_SEC then
        Section(twist, L.RET_SHOCK_SEC, nil, nil, 20473)
        SegmentRow(twist, "retShock", L.RET_SHOCK_OPT, L.RET_SHOCK_TIP, 180,
            { { "auto", L.RANGE_AUTO }, { "on", L.RANGE_ON }, { "off", L.RANGE_OFF } })
    end

end

local function BuildShamanPage(reminders)
    -- The Enhancement tile (Enhancement.lua), then what every shaman spec shares (Reminders.lua): the same section
    -- on Elemental and Restoration (SpecKit.ShamanCues). The shield bar is the widest: every bar takes its width.
    rawset(reminders, "segW", 288)
    if ns.Enhancement and ns.Enhancement.BuildOptions then ns.Enhancement.BuildOptions(reminders, SpecKit) end
    SpecKit.ShamanCues(reminders)
end

-- Live settings search: indexes every Row() across visible pages and sub-tabs,
-- ranks multi-token matches, jumps directly to the option's page + sub-tab, scrolls to it and briefly marks the matching row.
-- Grouped in one table inside a do-block so the main chunk stays well under Lua 5.1's 185-slot budget.
local Search = {}
do
local function PageBreadcrumb(pageDef)
    local sg = WIN.SUB_OF[pageDef.key]
    if sg then
        local tabLabel = pageDef.name or pageDef.key
        for _, tab in ipairs(sg.tabs) do
            if tab[1] == pageDef.key then tabLabel = WK.TabName(tab, pageDef); break end
        end
        return (sg.name or "") .. " › " .. tabLabel
    end
    for _, g in ipairs(GROUPS) do
        if g.key == pageDef.group and g.key ~= "all" then
            return (g.name or "") .. " › " .. (pageDef.name or "")
        end
    end
    return pageDef.name or ""
end

local function FoldText(s)
    if type(s) ~= "string" then return "" end
    -- Lua 5.1's lower() only handles ASCII here. Match the way players
    -- actually type an umlaut, a hyphenated spell or an English possessive.
    s = s:lower()
    if s:find("[\128-\255]") then
        s = s:gsub("Ä", "ae"):gsub("Ö", "oe"):gsub("Ü", "ue")
            :gsub("ä", "ae"):gsub("ö", "oe"):gsub("ü", "ue"):gsub("ß", "ss"):gsub("ẞ", "ss")
            :gsub("’", ""):gsub("\226\128\145", "-"):gsub("–", "-")
    end
    if s:find("'", 1, true) then s = s:gsub("'", "") end
    if not s:find("[%s%-_!]") then return s end
    s = s:gsub("[%s%-_!]+", " ")
    if s:find("pre cast", 1, true) then s = s:gsub("pre cast", "precast") end
    if s:sub(1, 1) == " " then s = s:sub(2) end
    if s:sub(-1) == " " then s = s:sub(1, -2) end
    return s
end

WK.FoldText = FoldText

-- Players often search for the English word they saw in combat, also on
-- deDE. Map that word to the actual control, not an entire page of settings.
local TERMS = {
    pullOpener = "precast|precast timer|precast now|cast in|pull timer|pulltimer|countdown|dbm|bigwigs",
    pullLight = "pull light|pullampel|pull ampel|ampel|pull|slow|stop|set roles",
    pullRange = "out of range", pullRoast = "ran a red|strafzettel",
    pullHorn = "horn|hupe|notfallhupe",
    realLoot = "undermine real|real looted|real gelootet",
    meleeRange = "out of melee", cgHunterViper = "viper on", cgPetTaunt = "pet taunt on",
    cgTrinketWarn = "mount trinket|utility trinket|carrot|karotte",
    trinketMenu = "trinket|trinkets|schmuck|flyout|auto queue|autoqueue|combat queue",
    cgBattleShout = "no battle shout", cgShadowform = "no shadowform",
    cgRoguePoison = "no mh poison|no oh poison|no poisons|poison low|main hand|off hand|haupthand|nebenhand",
    rogueSlice = "no slice", roguePoison = "no poison", rogueHemo = "no hemo",
    rogueAssaRupture = "no rupture", rogueCombatRupture = "no rupture", rogueSubRupture = "no rupture",
    rogueShankAt = "shank", rogueRiposte = "riposte", rogueDeathMark = "death mark",
    hunterMark = "mark|hunters mark|mal des jaegers", hunterNoPet = "no pet", hunterPetLow = "pet low",
    hunterPetOut = "pet out", hunterSting = "no sting", hunterAspectWarn = "pack on|cheetah on",
    hunterTrack = "track|track beasts|track dragonkin|track demons|track elementals|track giants|track undead|track humanoids",
    hunterWeaveView = "auto shot|melee swing|raptor strike|trap cooldown|nahkampfschwung|raptorstoss|falle|weave timer",
    multiDot = "multidot|multi dot|multi-dot|dots|bleeds|blutungen|off target|nebenziele|auf weiteren zielen|corruption|moonfire|pain|flame shock|serpent sting",
    dotScale = "multidot size|dot timer|dot groesse|list size|skalierung|groesse der liste|multi dot liste",
    hunterWeave = "weave|hit|stay|back|raptor strike|raptorstoss|mongoose bite|mungobiss", hunterTrap = "trap", hunterHawk = "hawk", hunterSniper = "sniper",
    shamanShield = "no shield|no water shield", imbueHint = "no weapon imbue", imbueSoon = "imbue ends soon",
    totemHint = "no windfury totem|totem out of range", totemRedrop = "re drop totem|redrop totem",
    eleFireTotem = "no fire totem", eleFlame = "no flame", enhFlameShock = "flame shock first|shock", eleLowMana = "low mana",
    eleManaTide = "mana tide", healShaman = "mana tide|ch +50%", healPaladin = "vigil shock|fast hl|holy light",
    healDruid = "free cast|free heal|innervate", healPriest = "inner focus|pi +20%",
    warriorShieldWarn = "no shield|shield on", warriorRend = "no rend|prot rend|defensive rend", protShieldWarn = "no shield", protBlock = "spell block",
    armsRend = "no rend", armsDance = "dump rage", armsTile = "overpower|execute|bloodthrill",
    furyGoreDrinker = "gore drinker|goredrinker", furyRend = "no rend|rend weave|fury rend",
    priestTile = "hold flay|blast|death", priestDeathHpMin = "low hp", priestPain = "no pain", priestPlague = "no plague",
    wlDemoNoPet = "no pet", wlDemoBrand = "no brand", wlDestroImmo = "no immolate",
    wlAff = "wrack|bolt", wlDestro = "conflag", wlDemo = "soul fire", wlAffDots = "cor|boa|sl",
    feralTile = "shift|shred", feralMissing = "rake|rip", balanceNoMoonkin = "no moonkin", balanceTile = "starfire",
    mageArcane = "too late|missiles|hold blast|wrath", mageArcaneMode = "mana mode|mana-modus|burn",
    mageFire = "fb > pyro|fb pyro|pyro|fire blast", mageFrostFoF = "shatter|lance x3", mageFrost = "cone",
    mageScorch = "no scorch|missing scorch|versengen fehlt|fehlendes versengen",
    mageScorchTimer = "scorch|scorch timer|versengen|versengen timer|versengen stapel|fire vulnerability|feuerverwundbarkeit",
    enabled = "proc messages|proc meldungen|proc cards|proc karten",
    critStyle = "crit|critical hits|kritische treffer|spark|funke|underline|unterstrich|crit tag|crit schild|size only|nur groesser",
    hold = "stays for|duration|bleibt fuer|anzeigedauer",
    globalScale = "groesse|gesamtgroesse|groessen|scale|global scale|size|master",
    twist = "twist|twisting|seal twisting|twist kachel", twistJudge = "judge|judge first|judgement|richturteil",
    seals = "seals|siegel|seal cards|siegelkarten",
    sealChip = "no seal", retShock = "favor|crit shock",
    combatWarnings = "standard combat warnings|combat warnings|kampfwarnungen",
    combatHint = "no blessing|blessing|segen",
    cgMageArmor = "no armor", cgWarlockArmor = "no armor", cgInnerFire = "no inner fire",
    cgPaladinAura = "no aura", cgPaladinRF = "righteous fury on", protNoRF = "no rf|no righteous fury",
    combatTimer = "combat timer|kampftimer|kampf timer|kampfzeit", missCards = "miss|missed|fehlschlag",
    interruptCard = "interrupt|kick|unterbrechung|pummel|earth shock|counterspell|silence|tritt|zuschlagen|erdschock|gegenzauber|stille",
    -- Names the short tooltips no longer list (Felstriker, Thunderfury): typed, they still find their switch.
    endgameProcs = "gear procs|ausruestungs procs|crusader|insight|revelation|destiny|arcanite champion|felstriker|blackblade of shahram"
        .. "|fist of shahram|eskhandars right claw|eskhandars rechte klaue|hexcalibur|quelserrar|tier 0"
        .. "|crusaders wrath|the furious storm|divine protection|natures bounty|wild heart",
    combatPotions = "spellblasting|frenzy potion|menders potion|potion of venomous blood|mighty rage|maechtige wut|free action|freie aktion"
        .. "|living action|lebhafte aktion|limited invulnerability|begrenzte unverwundbarkeit|restorative|erholungstrank"
        .. "|swiftness potion|hurtigkeit|stoneshield|steinschild|oil of immolation|oel des feuerbrandes",
    fearWard = "fear ward|furchtzauberschutz|fear protection|furchtschutz",
    trinketDamageProcs = "rotcleaver|thunderfury|buriza do kyanon|wyrmthalak|highborne|forschungstafel|darkmoon card maelstrom|mahlstrom karte"
        .. "|skullflame shield|schaedelflammenschild|prism of duality|deathbringer|secarealas|yjnraathma|soulrip|riftbite|rumination|shadow oil|schattenoel"
        .. "|frost oil|frostoel|firestone|feuerstein|weapon oil|waffenoel|schmuckstueck|flame wrath",
    xaShow = "extra attacks|extra angriffe|hand of justice|ironfoe|thrash blade|flurry axe|reckoning|sword specialization|weaponmaster|hack and slash",
    plateExecute = "execute hammer of wrath shadow word death on nameplates|hinrichten hammer des zorns schattenwort tod namensplakette",
    plateSignetSize = "nameplate icon size|symbolgroesse|plaketten groesse",
    plateTargetGap = "gap at nameplates|abstand an plaketten|abstand am ziel",
    tileSideDock = "position|class tile|klassenkachel",
    sealScale = "standalone size|groesse ohne kachel",
    twistGlowColor = "highlight color|farbe der hervorhebung",
    trinketFlyoutTrigger = "open list with|auswahl oeffnen mit|right click|rechtsklick|mouse over|drueberfahren|shift halten",
    plateOverpower = "overpower bloodthrill on nameplates|ueberwaeltigen namensplakette",
    customSounds = "custom sound|custom sounds|eigene toene|eigene töne|ogg|mp3|sound folder|sound ordner",
    abilityCard = "unified card|ability card|picklist|custom card|kombikarte|eigene kachel|fury prot|hybrid",
}

local legacyNames = { layout = L.NAV_LAYOUT, warnings = L.NAV_WARNINGS, feed = L.NAV_FEED, helpers = L.NAV_WARNINGS }
function WK.Aliases(page, item)
    local group = WIN.SUB_OF[page.key]
    local legacy = group and legacyNames[group.key] or ""
    local key = rawget(item.row, "setting")
    if key == "scale" then return legacy .. " " .. L.SCALE .. " " .. L.PAGE_MESSAGES end
    if key == "twistScale" then return legacy .. " " .. L.TILE_SIZE .. " " .. L.PAGE_LOOK end
    if legacy == "" then return key end
    return legacy .. " " .. tostring(key or "")
end

local function IndexItem(page, item)
    local key = rawget(item.row, "setting")
    local cached = item.index
    if cached and cached.key == key and cached.label == item.label and cached.hint == item.hint
        and cached.section == item.section and cached.tip == item.tip then return cached end
    local entry = { key = key, label = item.label, hint = item.hint, section = item.section, tip = item.tip,
        name = FoldText(item.label), detail = FoldText(item.hint) .. " " .. FoldText(item.section),
        other = FoldText(item.tip) .. " " .. FoldText(WK.Aliases(page, item)),
        terms = "|" .. (TERMS[key] or "") .. "|" }
    item.index = entry
    return entry
end

-- Tab names and the title of a module may depend on the class or spec.
-- Keep only the current two spellings per definition, never typed queries.
local headings = {}
local function FoldHeading(def, label, detail)
    local entry = headings[def]
    if not entry or entry.label ~= label or entry.detail ~= detail then
        local name = FoldText(label)
        entry = { label = label, detail = detail, name = name, more = label == detail and name or FoldText(detail) }
        headings[def] = entry
    end
    return entry.name, entry.more
end

-- Give a named settings page its own first hit. A partial query still
-- searches individual controls, without duplicating whole sections.
local destinations = {}
for _, link in ipairs({
    { "scale", L.V1_LAYOUT, L.TAB_SCALE }, { "scale", L.TAB_SCALE, L.V1_LAYOUT },
    { "placement", L.TAB_POSITION, L.V1_LAYOUT }, { "look", L.TAB_STYLE, L.V1_LAYOUT }, { "share", L.TAB_SHARE, L.V1_LAYOUT },
    { "sounds", L.MOD_AREA_SOUNDS }, { "log", L.PAGE_LOG }, { "log", L.TAB_LOG, L.PAGE_LOG },
}) do destinations[FoldText(link[2])] = link end
destinations[FoldText(L.PAGE_PLACEMENT)] = destinations[FoldText(L.TAB_POSITION)]
-- What other addons call the same thing, and what one types when something seems wrong.
for title, words in pairs({ [L.TAB_SHARE] = "import|export|profile|profiles|profil|setup|string|code",
    [L.PAGE_LOG] = "status|problem|probleme|fehler|error|hilfe|help" }) do
    for word in words:gmatch("[^|]+") do destinations[word] = destinations[FoldText(title)] end
end
local function SearchMatches(query)
    local out = {}
    if type(query) ~= "string" or not (winCtx.pages and PAGES) then return out end
    local q = FoldText(query)
    if q == "" then return out end
    local exact, warning = "|" .. q .. "|", q:sub(1, 3) == "no "
    local tokens = {}
    for tok in q:gmatch("%S+") do tokens[#tokens + 1] = tok end
    if #tokens == 0 then return out end
    local order, own = 0, ns.Specs.PlayerPage()
    local link = destinations[q]
    if link then
        local dest, def = WK.IndexOf(link[1])
        if PageShown(def) then
            order = 1
            out[1] = { destination = true, pageIndex = dest, pageKey = def.key, row = def,
                label = link[2], breadcrumb = link[3] or "", sub = "", score = 1000, order = order }
        end
    end
    -- Module names and familiar aliases are direct destinations, even when
    -- their settings are collapsed or excluded by the current list filter.
    for _, def in ipairs(ns.Modules.list) do
        local label = ns.Modules.Name(def)
        local name, terms = FoldHeading(def, label, def.terms)
        local matches = not warning
        for _, tok in ipairs(tokens) do
            if not (name:find(tok, 1, true) or terms:find(tok, 1, true)) then matches = false; break end
        end
        local dest = matches and ns.Modules.Available(def) and ns.Modules.Destination(def)
        if dest then
            order = order + 1
            out[#out + 1] = {
                module = def, pageIndex = dest, pageKey = PAGES[dest].key, row = winCtx.nav.entries[def.subOf or def.key],
                label = label, breadcrumb = "", sub = ns.Modules.Status(def), tip = def.desc, query = q,
                score = name == q and 800 or 90 * #tokens + 40 + (name:find(q, 1, true) and 80 or 0) + (name:sub(1, #q) == q and 100 or 0), order = order,
            }
        end
    end
    for pageIdx, pageDef in ipairs(PAGES) do
        local page = PageShown(pageDef) and WK.EnsurePage(pageIdx, true)
        local sItems = page and rawget(page, "searchItems")
        if sItems then
            local crumb = PageBreadcrumb(pageDef)
            local crumbLow, pageNameLow = FoldHeading(pageDef, crumb, pageDef.name)
            for _, item in ipairs(sItems) do
                if not item.visible or item.visible() == true then
                    local ix = IndexItem(pageDef, item)
                    local ok, score = true, 0
                    for i = 1, #tokens do
                        local tok = tokens[i]
                        local at = ix.name:find(tok, 1, true)
                        if at then score = score + (at == 1 and 100 or 75)
                        elseif ix.terms:find(tok, 1, true) then score = score + 70
                        elseif ix.detail:find(tok, 1, true) then score = score + 50
                        elseif crumbLow:find(tok, 1, true) or pageNameLow:find(tok, 1, true) then score = score + 40
                        elseif ix.other:find(tok, 1, true) then score = score + 20
                        else ok = false; break end
                    end
                    -- "NO SCORCH" is one HUD cue. A stray "no" somewhere
                    -- in the tooltip of a raid debuff isn't that warning.
                    if ok and warning then
                        ok = ix.terms:find(q, 1, true) or ix.name:find(q, 1, true)
                            or ix.detail:find(q, 1, true) or ix.other:find(q, 1, true)
                    end
                    if ok and ix.terms:find(exact, 1, true) then
                        -- The same cue may have distinct switches for several specs; with no learned spec yet, prefer the default-on switch.
                        local defBoost = (own == nil and item.row and item.row.setting and ns.DEFAULTS and ns.DEFAULTS[item.row.setting] == true) and 10 or 0
                        score = score + 500 + (pageDef.key == own and 100 or 0) + defBoost
                    elseif ix.name == q then score = score + 400
                    elseif ok and ix.name:find(q, 1, true) then score = score + 80 end
                    if ok and type(item.label) == "string" and item.label ~= "" then
                        local label = item.label
                        local hint = type(item.hint) == "string" and item.hint or ""
                        local tip = type(item.tip) == "string" and item.tip or ""
                        local sec = type(item.section) == "string" and item.section or ""
                        order = order + 1
                        out[#out + 1] = {
                            pageIndex = pageIdx, pageKey = pageDef.key, row = item.row,
                            label = label, breadcrumb = crumb, section = sec,
                            sub = hint ~= "" and hint or (sec ~= label and sec or ""), tip = tip,
                            score = score, order = order, classPage = pageDef.group ~= "all",
                        }
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.order < b.order
    end)
    -- One hit per switch: what holds for every spec of a class stands on each of its spec
    -- pages ("... · all specs"), so the same row was found three times. Among a class's pages the one that is open
    -- wins, then the player's own spec's (else a Holy paladin's search for Exorcism leads to Retribution), then
    -- the first; a key binding's row counts by its binding. Rows of ALL CLASSES pages are left as they are (Sizes and
    -- Tile look both size tiles).
    local function Rank(hit)
        return (hit.pageIndex == winCtx.shownPage and 2) or (own ~= nil and hit.pageKey == own and 1) or 0
    end
    local one, at = {}, {}
    for _, hit in ipairs(out) do
        local setting = hit.classPage and hit.row and (rawget(hit.row, "setting") or rawget(hit.row, "binding"))
        local key = type(setting) == "string" and (setting .. "\0" .. hit.label) or nil
        if not key then
            one[#one + 1] = hit
        elseif not at[key] then
            one[#one + 1] = hit
            at[key] = #one
        elseif Rank(hit) > Rank(one[at[key]]) then
            one[at[key]] = hit
        end
    end
    return one
end

local function FlashRow(row)
    if not row then return end
    if not rawget(row, "_searchFlash") then
        local fl = Fill(row, "BACKGROUND", COLOR.menuHover, 0.08)
        fl:SetAllPoints()
        local bar = Fill(row, "ARTWORK", COLOR.lit, 1)
        bar:SetWidth(3)
        bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
        bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 2)
        UI.AddPulse(bar, 1)
        row._searchFlash, row._searchBar = fl, bar
    end
    row._searchSeq = (rawget(row, "_searchSeq") or 0) + 1
    local seq = row._searchSeq
    row._searchFlash:Show()
    row._searchBar:Show()
    UI.Arrive(row._searchBar, row._searchBar)
    ns.After(1.8, function()
        if rawget(row, "_searchSeq") == seq then
            if rawget(row, "_searchFlash") then row._searchFlash:Hide() end
            if rawget(row, "_searchBar") then row._searchBar:Hide() end
        end
    end)
end

local function JumpToMatch(entry)
    if not (entry and entry.pageIndex and winCtx.pages and PageShown(PAGES[entry.pageIndex])) then return false end
    OpenPage(entry.pageIndex, entry.row)
    local page = winCtx.pages[entry.pageIndex]
    if entry.destination then return true end
    if entry.module then
        if entry.module.key == "missCards" then
            local ql = type(entry.query) == "string" and entry.query:lower() or ""
            local wantTaunt = ql:find("spott", 1, true) or ql:find("taunt", 1, true)
                or ql:find("knurr", 1, true) or ql:find("growl", 1, true)
            local target, fallback
            for _, item in ipairs(page.items) do
                local key = rawget(item.frame, "setting")
                if (key == "missCards" or WK.missed[key]) and item.frame:IsShown() then
                    fallback = fallback or item
                    if wantTaunt then
                        if key == "warriorTauntCard" or key == "bearGrowlCard" or key == "protTauntCard" then
                            target = item
                            break
                        end
                    else
                        target = item
                        break
                    end
                end
            end
            target = target or fallback
            if target then
                if page.viewport then
                    page.scroll = math.max(0, (target.y or 0) - 48)
                    page.viewport:Fit()
                end
                FlashRow(target.frame)
                return true
            end
        end
        FlashRow(winCtx.pageHead.power)
        return true
    end
    local rowY = 0
    for _, item in ipairs(page.items) do
        if item.frame == entry.row then rowY = item.y or 0; break end
    end
    if page.viewport then
        page.scroll = math.max(0, rowY - 48)
        page.viewport:Fit()
    end
    FlashRow(entry.row)
    return true
end

function WK.OpenSize(key)
    local index = WK.IndexOf("scale")
    local page = WK.EnsurePage(index, true)
    for _, item in ipairs(page.searchItems) do
        if rawget(item.row, "setting") == key and (not item.visible or item.visible()) then
            return JumpToMatch({ pageIndex = index, row = item.row })
        end
    end
    return false
end

-- Each visit remembers its own scroll offset, even on a second trip to
-- the same page. Zero denotes the guide. Nothing persists across windows.
function WK.BuildHistory(header)
    local pages, pos = {}, 0
    local h = {}
    local function Remember()
        local visit = pages[pos]
        if not visit then return end
        local page = visit.index == 0 and winCtx.guideView or winCtx.pages[visit.index]
        if not page then return end -- direct launch with an unvisited Back destination
        visit.scroll = page.scroll
        if visit.index == 0 then visit.selection, visit.spec = page:Selection() end
        local example = rawget(page, "exampleControl")
        visit.focusRow = example and example:GetParent()
    end
    local function Target(step)
        local at = pos + step
        while pages[at] do
            local dest = pages[at].index
            if dest == 0 or PageShown(PAGES[dest]) then return at, dest end
            at = at + step
        end
    end
    local function Arrow(step, point, icon, title)
        local b = CreateFrame("Button", nil, header)
        b:SetSize(32, 32)
        b:SetPoint("LEFT", header, "LEFT", WIN.NAV_W + WIN.PAD + point, 0)
        local hover = Fill(b, "BACKGROUND", COLOR.menuHover, 0)
        hover:SetAllPoints()
        b:SetScript("OnEnter", function()
            local _, dest = Target(step)
            if not dest then return end
            Paint(hover, COLOR.menuHover, WIN.HOVER)
            UI.ControlTint(b, COLOR.menuOn)
            ShowTip(b, title, dest == 0 and ns.ClassGuide.title or PageBreadcrumb(PAGES[dest]))
        end)
        b:SetScript("OnLeave", function()
            Paint(hover, COLOR.menuHover, 0)
            UI.ControlTint(b, COLOR.text)
            HideTip(b)
        end)
        b:SetScript("OnClick", function()
            local at, dest = Target(step)
            if not dest then return end
            HideTip(b)
            Paint(hover, COLOR.menuHover, 0)
            Remember()
            pos = at
            local visit = pages[at]
            if dest == 0 then winCtx.nav.OpenGuide(visit) else OpenPage(dest, visit.focusRow) end
            -- Content can shrink while away. Fit clamps the old position.
            local page = dest == 0 and winCtx.guideView or winCtx.pages[dest]
            page.scroll = visit.scroll
            page.viewport:Fit()
        end)
        function b:Fit()
            local enabled = Target(step) ~= nil
            self:SetEnabled(enabled)
            self:SetAlpha(enabled and 1 or 0.35)
            UI.Control(self, icon, 18, nil, COLOR.text, winCtx.PX)
        end
        return b
    end
    h.back = Arrow(-1, -6, "left", L.NAV_BACK)
    h.forward = Arrow(1, 26, "right", L.NAV_FORWARD)

    local home = CreateFrame("Button", nil, header)
    h.home = home
    home:SetHeight(40)
    home:SetPoint("LEFT", h.forward, "RIGHT", 12, 0)
    local emblem = home:CreateTexture(nil, "ARTWORK")
    emblem:SetSize(28, 28)
    emblem:SetPoint("LEFT", home, "LEFT", 6, 0)
    emblem:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    UI.IconVignette(home, emblem)
    local label = Text(home, "BUTTON", COLOR.text)
    label:SetWordWrap(false)
    local spec = Text(home, "META", COLOR.dim)
    spec:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -2)
    spec:SetWordWrap(false)
    home.className, home.specName = label, spec
    local lift = Fill(home, "BACKGROUND", COLOR.menuHover, 0)
    lift:SetAllPoints()
    home:SetScript("OnEnter", function()
        Paint(lift, COLOR.menuHover, WIN.HOVER)
        ShowTip(home, L.NAV_ACTIVE, "")
    end)
    home:SetScript("OnLeave", function() Paint(lift, COLOR.menuHover, 0); HideTip(home) end)
    home:SetScript("OnClick", function()
        local index = WK.ForClass()
        if index then OpenPage(index) end
    end)
    function h:Fit()
        self.back:Fit()
        self.forward:Fit()
        local token, index = PlayerClass(), WK.ForClass()
        local path = UI.ClassIconPath(token)
        home:SetShown(path ~= nil and index ~= nil)
        if not (path and index) then return end
        if token ~= self.class then emblem:SetTexture(path); self.class = token end
        local name = L["NAV_" .. token]
        local active = ns.Specs.PlayerPage() == PAGES[index].key
        label:SetText(name)
        label:ClearAllPoints()
        label:SetPoint("LEFT", emblem, "RIGHT", 10, active and (WIN.META / 2 + 1) or 0)
        Tint(label, ClassColor(token) or COLOR.text)
        spec:SetText(active and PAGES[index].name or "")
        spec:SetShown(active)
        home:SetWidth(math.ceil(math.max(UI.TextWidth(label), UI.TextWidth(spec))) + 56)
    end
    function h:Visit(index)
        if not pages[pos] or pages[pos].index ~= index then
            Remember()
            for i = #pages, pos + 1, -1 do pages[i] = nil end
            local visit
            if pos == 20 then visit = table.remove(pages, 1) else pos = pos + 1 end
            visit = visit or {}
            visit.index, visit.scroll, visit.selection, visit.focusRow = index, 0, nil, nil
            pages[pos] = visit
        end
        self.back:Fit()
        self.forward:Fit()
    end
    function h:Reset() pages, pos = {}, 0 end
    function h:Counts() return math.max(0, pos - 1), #pages - pos end
    return h
end

-- A result is a link, never a second control. Show only values that can
-- be read from a regular binding without opening a page or scanning bags.
local function SearchValue(row)
    local item, key = rawget(row, "searchItem"), rawget(row, "setting")
    if not item then return end
    local v = ns.db[key]
    if item.get then v = item.get()
    elseif key == "abilityCard" and ns.AbilityCard and ns.AbilityCard.IsEnabled then v = ns.AbilityCard.IsEnabled() end
    if item.toggle then return v == true and L.MOD_ON or L.MOD_OFF end
    if item.format and type(v) == "number" then return item.format(v) end
    if item.entries then return ns.MediaLabel(item.entries(), v) end
    if item.sound then return ns.SoundLabel(v) end
    if key == "font" then return ns.FontLabel(v) end
    if item.choices then
        for _, choice in ipairs(item.choices) do
            if choice[1] == v then return choice[2] end
        end
    end
end

function WK.QueryField(parent, width, hint, media)
    local wrap = CreateFrame("Frame", nil, parent)
    wrap.bg = Fill(wrap, "BACKGROUND", COLOR.box)
    wrap.bg:SetAllPoints()
    wrap.border = Border(wrap, COLOR.line, winCtx.PX)

    local clearBtn = CreateFrame("Button", nil, wrap)
    clearBtn:SetSize(40, 24)
    clearBtn:SetPoint("RIGHT", wrap, "RIGHT", -2, 0)
    local keyFill = Fill(clearBtn, "BACKGROUND", COLOR.menuRaised)
    keyFill:SetPoint("TOPLEFT", 2, -2)
    keyFill:SetPoint("BOTTOMRIGHT", -2, 2)
    clearBtn.label = Text(clearBtn, "META", COLOR.navText, "×")
    clearBtn.label:SetPoint("CENTER")
    clearBtn:SetScript("OnEnter", function(self)
        Paint(keyFill, COLOR.selected)
        Tint(self.label, COLOR.menuOn)
        ShowTip(self, L.SEARCH_CLEAR_TIP, "")
    end)
    clearBtn:SetScript("OnLeave", function(self)
        Paint(keyFill, COLOR.menuRaised)
        Tint(self.label, COLOR.navText)
        HideTip(self)
    end)
    clearBtn:Hide()

    local box = UI.EditBox(wrap)
    wrap:EnableMouse(true)
    wrap:SetScript("OnMouseDown", function() box:SetFocus() end)
    box:SetJustifyH("LEFT")
    if box.SetMaxLetters then box:SetMaxLetters(48) end
    if box.SetTextInsets then box:SetTextInsets(2, 2, 0, 0) end
    WK.Font(WK.Track(box, "META"), "META")
    if box.SetTextColor then box:SetTextColor(COLOR.text[1], COLOR.text[2], COLOR.text[3]) end

    local ph = Body(wrap, "META", COLOR.dim, hint)
    ph:SetPoint("LEFT", box, "LEFT", 2, 0)
    ph:SetPoint("RIGHT", box, "RIGHT", -2, 0)
    ph:SetJustifyH("LEFT")
    if ph.SetJustifyV then ph:SetJustifyV("MIDDLE") end
    ph:SetWordWrap(false)

    local api = { wrap = wrap, box = box, clear = clearBtn, placeholder = ph }
    box:SetScript("OnEditFocusGained", function()
        StopKeybindCapture()
        if not media then clearBtn.label:SetText("Esc") end
        api.focus = true; PaintBorder(wrap.border, COLOR.menuMark); UI.ControlTint(wrap, COLOR.text)
    end)
    box:SetScript("OnEditFocusLost", function()
        if not media then clearBtn.label:SetText("×") end
        api.focus = false; PaintBorder(wrap.border, COLOR.line); UI.ControlTint(wrap, COLOR.dim)
    end)
    function api.Fit()
        wrap:SetSize(width, WIN.BTN_H)
        if media then UI.Action(clearBtn, "close", "only", 14) end
        local side = ns.db.largeText and 18 or 16
        api.icon = UI.Control(wrap, "search", side, 10, api.focus and COLOR.text or COLOR.dim, winCtx.PX)
        box:ClearAllPoints()
        box:SetPoint("TOPLEFT", wrap, "TOPLEFT", api.icon and side + 16 or 8, 0)
        box:SetPoint("BOTTOMRIGHT", wrap, "BOTTOMRIGHT", -44, 0)
    end
    api.Fit()

    return api
end

local function BuildSearch(f, header, rightAnchor)
    local api = WK.QueryField(header, 220, L.SEARCH_PLACEHOLDER)
    local wrap, box, clearBtn, ph = api.wrap, api.box, api.clear, api.placeholder
    wrap:SetPoint("RIGHT", rightAnchor, "LEFT", -4, 0)
    -- Results overlay over the right content area (sidebar stays clickable, header search stays focused).
    local panel = CreateFrame("Frame", nil, f)
    panel:SetPoint("TOPLEFT", f, "TOPLEFT", WIN.NAV_W + 1, -WIN.HEADER_H)
    panel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, WIN.FOOTER_H)
    -- Over all of the page: the twist tile's example alone is nearly two hundred levels high (Twist.lua, T.BesideLevel).
    panel:SetFrameLevel(f:GetFrameLevel() + 400)
    Fill(panel, "BACKGROUND", COLOR.bg):SetAllPoints()
    panel:EnableMouse(true)
    panel:Hide()

    local topInset = 48
    local head = CreateFrame("Frame", nil, panel)
    head:SetPoint("TOPLEFT", panel, "TOPLEFT", WIN.PAD, 0)
    head:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -WIN.PAD, 0)
    head:SetHeight(topInset - 4)
    local countText = Text(head, "NAV", COLOR.text, "")
    countText:SetPoint("LEFT", head, "LEFT", 4, 0)
    local function Hint(key, width, label, anchor, point, gap)
        local text = Text(head, "META", COLOR.dim, label)
        text:SetPoint("RIGHT", anchor, point, -gap, 0)
        local cap = Fill(head, "BACKGROUND", COLOR.menuRaised)
        cap:SetSize(width, 22)
        cap:SetPoint("RIGHT", text, "LEFT", -6, 0)
        local legend = Text(head, "META", COLOR.navText, key)
        legend:SetPoint("CENTER", cap)
        return cap
    end
    local enter = Hint("Enter", 48, L.SEARCH_OPEN, head, "RIGHT", 12)
    Hint("Tab", 36, L.SEARCH_NEXT, enter, "LEFT", 20)

    local emptyTitle = Text(panel, "SECTION", COLOR.text, "")
    emptyTitle:SetPoint("TOPLEFT", panel, "TOPLEFT", WIN.PAD + 8, -topInset - 16)
    emptyTitle:SetJustifyH("LEFT")
    emptyTitle:SetWordWrap(true)
    emptyTitle:Hide()
    local emptyHint = Body(panel, "HINT", COLOR.dim, L.SEARCH_EMPTY_HINT or "")
    emptyHint:SetPoint("TOPLEFT", emptyTitle, "BOTTOMLEFT", 0, -8)
    emptyHint:SetWidth(WIN.PAGE_W - 16)
    emptyHint:SetJustifyH("LEFT")
    emptyHint:SetWordWrap(true)
    emptyHint:Hide()

    local vp = CreateFrame("Frame", nil, panel)
    vp:SetPoint("TOPLEFT", panel, "TOPLEFT", WIN.PAD, -topInset)
    vp:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -WIN.PAD, 8)
    vp:SetClipsChildren(true)
    local content = CreateFrame("Frame", nil, vp)
    content:SetPoint("TOPLEFT", vp, "TOPLEFT", 0, 0)
    content:SetPoint("TOPRIGHT", vp, "TOPRIGHT", 0, 0)
    local scrollVal, contentH, pitch = 0, 0, 52
    local pool, spare, currentResults = {}, {}, {}
    local FitResults, DrawResults
    local function ViewHeight()
        -- Anchors can still report their previous extent on the first keypress.
        return f:GetHeight() - WIN.HEADER_H - WIN.FOOTER_H - topInset - 8
    end
    local sb = UI.Scrollbar(vp, {
        width = 4, minThumb = 24, edgeInset = 12,
        onScroll = function(v)
            scrollVal = v
            if FitResults then FitResults() end
        end,
    })
    sb:SetPoint("TOPRIGHT", vp, "TOPRIGHT", 0, 0)
    sb:SetPoint("BOTTOMRIGHT", vp, "BOTTOMRIGHT", 0, 0)

    FitResults = function()
        local vh = ViewHeight()
        local most = math.max(0, contentH - vh)
        scrollVal = math.max(0, math.min(scrollVal, most))
        local scrolls = most > 0
        content:ClearAllPoints()
        content:SetPoint("TOPLEFT", vp, "TOPLEFT", 0, scrollVal)
        content:SetPoint("TOPRIGHT", vp, "TOPRIGHT", -12, scrollVal)
        vp:EnableMouseWheel(scrolls)
        sb:Update(scrollVal, most, vh, contentH)
        DrawResults(math.floor(scrollVal / pitch) + 1, math.min(#currentResults, math.ceil((scrollVal + vh) / pitch)))
    end
    vp:SetScript("OnMouseWheel", function(_, delta)
        scrollVal = scrollVal - (tonumber(delta) or 0) * WIN.SCROLL_STEP
        FitResults()
    end)

    api.panel, api.results, api.pool = panel, currentResults, pool
    local tipOwner, arrow
    local function EndTip()
        if tipOwner then HideTip(tipOwner); tipOwner = nil end
    end
    local function PaintResult(btn)
        if not btn then return end
        local selected = btn.index == api.selected
        Paint(btn.bg, btn.hovered and COLOR.selected or COLOR.menuRaised, (selected or btn.hovered) and 1 or 0)
        Paint(btn.bar, COLOR.lit, selected and 1 or 0)
        UI.ControlTint(btn, selected and COLOR.menuOn or btn.hovered and COLOR.text or COLOR.muted)
        Tint(btn.title, selected and COLOR.menuOn or COLOR.text)
    end
    local function Select(index)
        local old = api.selected
        api.selected = index
        PaintResult(pool[old])
        local top, bottom = (index - 1) * pitch, index * pitch
        if top < scrollVal then scrollVal = top
        elseif bottom > scrollVal + ViewHeight() then scrollVal = math.min(top, bottom - ViewHeight()) end
        FitResults()
        PaintResult(pool[index])
    end
    -- Keep exactly one result list recoverable after a jump. Typing again,
    -- leaving the page or closing the window forgets the query.
    local saved, writing
    local resume = WK.Ghost(header, L.SEARCH_RETURN, 128, function()
        if not saved then return end
        local last = saved
        StopKeybindCapture()
        UI.ReleaseFocus()
        writing = true
        box:SetText(last.query)
        writing = false
        local results = api.Search(last.query)
        for i, hit in ipairs(results) do
            if hit.row == last.row then
                scrollVal = last.scroll
                Select(i)
                break
            end
        end
    end, L.SEARCH_RETURN)
    WK.buttons[resume] = nil
    resume:SetPoint("RIGHT", wrap, "LEFT", -8, 0)
    resume:Hide()
    api.resume = resume

    local function Follow(entry)
        if not entry then return end
        local query, top, count = api.query, scrollVal, #currentResults
        if not JumpToMatch(entry) then return end
        saved = { query = query, row = entry.row, scroll = top }
        resume.label:SetText(count == 1 and L.SEARCH_ONE or L.SEARCH_COUNT:format(count))
        resume:SetSize(math.ceil(UI.TextWidth(resume.label)) + 44, WIN.BTN_H)
        UI.Action(resume, "left")
        resume:Show()
    end

    function api.Clear(keepFocus)
        saved = nil
        resume:Hide()
        EndTip()
        api.selected = nil
        api.query = nil
        currentResults = {}
        api.results = currentResults
        if box:GetText() ~= "" then
            writing = true
            box:SetText("")
            writing = false
        end
        DrawResults(1, 0)
        ph:Show()
        clearBtn:Hide()
        panel:Hide()
        if keepFocus then box:SetFocus() else box:ClearFocus() end
    end

    local retry = WK.Button(panel, L.SEARCH_CLEAR_TIP, 156, false, function() api.Clear(true) end)
    retry:SetPoint("TOPLEFT", emptyHint, "BOTTOMLEFT", 0, -16)
    api.retry = retry

    -- Keep the same symbol at the destination and in the result list.
    local textInset = 44
    local function ResultButton()
        local btn = CreateFrame("Button", nil, content)
        btn.bg = Fill(btn, "BACKGROUND", COLOR.menuRaised, 0)
        btn.bg:SetAllPoints()
        btn.bar = Fill(btn, "ARTWORK", COLOR.menuMark, 0)
        btn.bar:SetWidth(2)
        btn.bar:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, -4)
        btn.bar:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 4)
        btn.title = Text(btn, "NAV", COLOR.text, "")
        btn.title:SetJustifyH("LEFT")
        btn.title:SetWordWrap(false)
        btn.title:SetWidth(WIN.PAGE_W - textInset - 64)
        btn.sub = Body(btn, "HINT", COLOR.muted, "")
        btn.sub:SetJustifyH("LEFT")
        btn.sub:SetWordWrap(false)
        btn.sub:SetWidth(WIN.PAGE_W - textInset - 64)
        btn.sub:SetPoint("LEFT", btn, "LEFT", textInset, -9)
        btn.value = Text(btn, "BUTTON", COLOR.dim, "")
        btn.value:SetPoint("RIGHT", btn, "RIGHT", -40, 0)
        btn.value:SetWordWrap(false)
        btn:SetScript("OnEnter", function(self)
            self.hovered = true
            PaintResult(self)
            if self.entry.tip and self.entry.tip ~= "" then
                tipOwner = self
                ShowTip(self, self.entry.label, self.entry.tip, self.entry.module and ns.Modules.Pause(self.entry.module) or WK.HoverPause(self.entry.row))
            end
        end)
        btn:SetScript("OnLeave", function(self)
            self.hovered = false
            PaintResult(self)
            if tipOwner == self then EndTip() end
        end)
        UI.ClickEntry(btn, "row", Follow)
        return btn
    end

    local function BindResult(btn, i, entry)
        if btn == tipOwner then EndTip() end
        btn.entry, btn.index, btn.hovered = entry, i, false
        local path = entry.breadcrumb
        if entry.module then
            path = entry.sub
        elseif entry.section and entry.section ~= "" and entry.section ~= entry.label
            and not path:find(entry.section, 1, true) then
            path = path == "" and entry.section or (path .. " › " .. entry.section)
        end
        btn.title:SetText(entry.label)
        btn.title:ClearAllPoints()
        btn.title:SetPoint("LEFT", btn, "LEFT", textInset, path == "" and 0 or 8)
        btn.sub:SetText(path)
        btn.sub:SetShown(path ~= "")
        local value = SearchValue(entry.row)
        btn.value:SetText(value or "")
        local room = WIN.PAGE_W - textInset - 64
        -- A long translation keeps priority over the optional value.
        btn.value:SetShown(value ~= nil and math.max(UI.TextWidth(btn.title), UI.TextWidth(btn.sub))
            + UI.TextWidth(btn.value) + 16 <= room)
        btn.top, btn.bottom = (i - 1) * pitch, i * pitch
        btn:SetHeight(pitch)
        local def = entry.module or ns.Modules.ForPage(PAGES[entry.pageIndex])
        local group = WIN.SUB_OF[entry.pageKey]
        local nav = winCtx.nav.entries[def and def.key or group and group.key or entry.pageKey]
        UI.Control(btn, nav and nav.icon or "layout", 20, 12, COLOR.muted, winCtx.PX)
        PaintResult(btn)
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -btn.top)
        btn:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -btn.top)
        btn:Show()
    end

    -- The first letter often matches hundreds of options. WoW never frees
    -- frames, so only bind the visible interval, including either partial row.
    DrawResults = function(first, last)
        for i, btn in pairs(pool) do
            if i < first or i > last then
                if btn == tipOwner then EndTip() end
                btn:Hide()
                btn.entry = nil
                pool[i] = nil
                spare[#spare + 1] = btn
            end
        end
        for i = first, last do
            local btn = pool[i] or table.remove(spare) or ResultButton()
            pool[i] = btn
            if btn.entry ~= currentResults[i] then BindResult(btn, i, currentResults[i]) end
        end
        local selected = pool[api.selected]
        if selected then
            if not arrow then
                arrow = CreateFrame("Frame", nil, content)
                arrow:SetSize(20, 20)
                arrow:SetFrameLevel(content:GetFrameLevel() + 2)
            end
            UI.Control(arrow, "right", 16, nil, COLOR.menuOn, winCtx.PX)
            arrow:ClearAllPoints()
            arrow:SetPoint("RIGHT", selected, "RIGHT", -10, 0)
            arrow:Show()
        elseif arrow then arrow:Hide() end
    end

    function api.Search(query, refresh)
        saved = nil
        resume:Hide()
        -- The sidebar stays live while a query is open. An option or
        -- talent change can alter both a result's status and its destination.
        local previous = refresh and currentResults[api.selected]
        local previousTop = previous and (api.selected - 1) * pitch
        EndTip()
        api.selected = nil
        query = type(query) == "string" and query or ""
        api.query = query
        local trimmed = query:match("^%s*(.-)%s*$")
        ph:SetShown(query == "")
        clearBtn:SetShown(query ~= "")
        if trimmed == "" then
            currentResults = {}
            api.results = currentResults
            DrawResults(1, 0)
            panel:Hide()
            return currentResults
        end
        if not refresh then
            CloseList()
            if winCtx.disarmReset then winCtx.disarmReset() end
            WK.EndExample()
        end
        local matches = SearchMatches(trimmed)
        currentResults = matches
        api.results = matches
        if not previous then scrollVal = 0 end
        panel:Show()
        head:SetShown(#matches > 0)
        retry:SetShown(#matches == 0)
        if #matches == 0 then
            emptyTitle:SetText((L.SEARCH_EMPTY or "No options match \"%s\""):format((trimmed:gsub("|", "||"))))
            WK.TextHeight(emptyTitle, WIN.PAGE_W - 16, WIN.SECTION)
            emptyTitle:Show()
            emptyHint:Show()
            vp:Hide()
            DrawResults(1, 0)
            return matches
        end
        emptyTitle:Hide()
        emptyHint:Hide()
        vp:Show()
        countText:SetText(#matches == 1 and (L.SEARCH_ONE or "1 matching option")
            or (L.SEARCH_COUNT or "%d matching options"):format(#matches))
        local keep
        if previous then
            for i, entry in ipairs(matches) do
                if entry.row == previous.row then keep = i; break end
            end
        end
        pitch = ns.db.largeText and 56 or 52
        contentH = #matches * pitch
        content:SetHeight(contentH)
        if keep and (keep - 1) * pitch == previousTop then
            -- Manual scrolling can leave the keyboard row outside the view.
            -- Don't pull the list back to it on a status-only change.
            api.selected = keep
            FitResults()
        else
            Select(keep or 1)
        end
        return matches
    end

    function api.Refresh()
        if panel:IsShown() then api.Search(api.query, true) end
    end

    clearBtn:SetScript("OnClick", function() api.Clear(box:HasFocus()) end)
    box:SetScript("OnTextChanged", function(self)
        if not writing then api.Search(self:GetText() or "") end
    end)
    box:SetScript("OnTabPressed", function()
        if not api.selected or not panel:IsShown() then return end
        local reverse = _G.IsShiftKeyDown and _G.IsShiftKeyDown()
        Select((api.selected - 1 + (reverse and -1 or 1)) % #currentResults + 1)
    end)
    box:SetScript("OnArrowPressed", function(_, key)
        if not api.selected or not panel:IsShown() then return end
        if key == "UP" then Select(math.max(1, api.selected - 1))
        elseif key == "DOWN" then Select(math.min(#currentResults, api.selected + 1)) end
    end)
    box:SetScript("OnEnterPressed", function()
        Follow(currentResults[api.selected])
    end)
    box:SetScript("OnEscapePressed", function() api.Clear(false) end)
    f.search = api
    return api
end
Search.Matches, Search.JumpTo, Search.Build = SearchMatches, JumpToMatch, BuildSearch
end

local function SaveWindowPos(self)
    -- Both in the window's own units, which is what its anchor offsets are in.
    local okC, cx, cy = pcall(self.GetCenter, self)
    local okU, ux, uy = pcall(UIParent.GetCenter, UIParent)
    local sc = winCtx.scale
    if okC and okU and PlainNum(cx) and PlainNum(cy) and PlainNum(ux) and PlainNum(uy)
        and PlainNum(sc) and sc > 0 then
        ns.SetOption("wx", math.floor(cx - ux / sc + 0.5))
        ns.SetOption("wy", math.floor(cy - uy / sc + 0.5))
    end
end

local pageBuilders = {
    messages = BuildMessagesPage, placement = BuildPlacementPage, scale = BuildScalePage,
    sounds = BuildSoundsPage, log = StatusPage, share = BuildSharePage,
    seals = BuildRetPage, look = BuildLookPage, reminders = BuildShamanPage,
}

local function RefreshWidgetList(list)
    for i = 1, #list do list[i]:Refresh() end
end

function WK.RunBuilder(page, build)
    local ok, err = pcall(build, page, SpecKit)
    if not ok then
        ns.lastError = "options " .. page.key .. ": " .. tostring(err)
        ns.NoteError("options", err)
    end
end

-- Construct a page once. A search also needs the rows of available pages,
-- but never shows a viewport, runs its OnShow or builds a stage sample.
function WK.EnsurePage(index, searching)
    local page = winCtx.pages[index]
    if not page then
        local def = PAGES[index]
        if not def then return end
        page = NewPage(winCtx.window, -WIN.HEADER_H - WIN.HEAD_H)
        page:SetShown(false)
        page.items, page.key, page.module = {}, def.key, ns.Modules.ForPage(def)
        page.optionWidgets = {}
        if searching then page.pendingControls = {} end
        winCtx.pages[index] = page
        local spec = def.spec
        if spec and spec.segW then page.segW = spec.segW end
        local build = spec and spec.build or pageBuilders[def.key]
        if build then WK.RunBuilder(page, build) end
        page.dirty = true
    end
    local pending = rawget(page, "pendingControls")
    if not searching and pending then
        page.pendingControls = nil
        for _, item in ipairs(rawget(page, "searchItems") or {}) do
            if rawget(item.row, "searchItem") then WK.DrawRow(item.row) end
        end
        local count = #page.items
        for _, block in ipairs(pending) do
            page.insertAt = block.pos + #page.items - count
            WK.RunBuilder(page, block.build)
            page.insertAt = nil
        end
        page.dirty = true
    end
    if page.dirty then
        page.dirty = false
        RefreshWidgetList(page.optionWidgets)
    end
    return page
end

OpenPage = function(index, focusRow)
    ns.EndMenuInput()
    local f = winCtx.window
    local srch = f and rawget(f, "search")
    if srch and srch.Clear then srch.Clear(false) end
    if winCtx.nav then winCtx.nav:CloseGuide() end
    local previous = winCtx.pages[winCtx.shownPage]
    if previous and winCtx.shownPage ~= index then previous:SetShown(false) end
    local curPage = WK.EnsurePage(index)
    if winCtx.shownPage ~= index then winCtx.lastHeadProbeW = nil end
    winCtx.shownPage = index
    f.history:Visit(index)
    curPage:SetShown(true)
    if rawget(curPage, "examples") then
        local control = focusRow and (rawget(focusRow, "slider") or rawget(focusRow, "control"))
        if control and rawget(control, "example") then WK.SelectExample(control, true)
        elseif curPage.key == "placement" then WK.SelectExample(nil, true) end
    end
    winCtx.stage:Pick(PAGES[index])
    winCtx.nav:Mark(index)
    WK.PlacePage(winCtx.pageHead:ShowPage(PAGES[index]))
    if winCtx.stage:IsShown() then winCtx.stage:Refresh() end
    Relayout(curPage)
    PageOpened(curPage)
end

local function OnWindowHide(self, prevHide, ...)
    listed = {}
    ns.EndMenuInput()
    if prevHide then prevHide(self, ...) end
    if ns.Intro and ns.Intro.OnWindowClosed then ns.Intro.OnWindowClosed() end
    if ns.db and ns.db.layoutNotice and ns.Intro and ns.Intro.LayoutNotice then ns.After(0, ns.Intro.LayoutNotice) end
    local srch = rawget(self, "search")
    if srch and srch.Clear then srch.Clear(false) end
    if not self:IsShown() then winCtx.nav:CloseGuide() end
    self.history:Reset()
end

-- Keep outer contours and all 1px hairlines/borders crisp after resolution or UI scale changes (lazy OOC watcher).
local function ApplyWindowScale(ctx)
    local f = ctx and ctx.window
    if not f then return end
    ctx.scale = UI.WindowScale()
    f:SetScale(ctx.scale)
    ctx.PX = UI.PixelSize(f, ctx.scale)
    local px, tracked = ctx.PX, ctx.scaleTracked
    UI.ApplyBrand(f.header, px)
    f.search.Fit()
    f.history:Fit()
    UI.ResizeOutline(f.outline, px)
    for i = 1, #tracked.borders do UI.ResizeBorder(tracked.borders[i], px) end
    for i = 1, #tracked.h do tracked.h[i]:SetHeight(px) end
    for i = 1, #tracked.v do tracked.v[i]:SetWidth(px) end
    for i = 1, #tracked.v2 do tracked.v2[i]:SetWidth(2 * px) end
    for i = 1, #tracked.bars do tracked.bars[i]:SetWidth(WK.BarWidth(f)) end
    for i = 1, #tracked.keys do WK.FitKey(tracked.keys[i], px) end
    for _, c in ipairs(tracked.chevrons or {}) do c:SetUp(c.up) end
    if ctx.nav then ctx.nav:Relayout() end
    if ctx.list then
        ctx.list:SetScale(ctx.scale)
        UI.ResizeOutline(ctx.list.outline, px)
        if rawget(ctx.list, "filter") then ctx.list.filter.Fit() end
    end
    -- Keep open scenes at 1 / scale, in the same units as a fight.
    if not InCombatLockdown() then
        if ctx.guideView and ctx.guideView:IsShown() then
            if not ctx.guideView:Scenes() then ctx.guideView:Relayout() end
        elseif ctx.shownPage and ctx.pages then
            WK.PlacePage()
            Relayout(ctx.pages[ctx.shownPage])
            if ctx.stage.sizing and f:IsShown() then ctx.stage:Refresh() end
        end
    end
end

local function BuildWindow()
    local f = CreateFrame("Frame", "HIVECombatWindow", UIParent)
    f:SetFrameStrata("HIGH")
    if f.SetToplevel then f:SetToplevel(true) end
    winCtx.scale = UI.WindowScale()
    f:SetScale(winCtx.scale)
    winCtx.PX = UI.PixelSize(f, winCtx.scale)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetPoint("CENTER", UIParent, "CENTER", ns.db.wx or -360, ns.db.wy or 0)
    f:SetSize(WIN.W, WIN.H)
    Fill(f, "BACKGROUND", COLOR.bg, WIN.ALPHA):SetAllPoints()
    f.outline = UI.Outline(f, winCtx.PX)
    f.border = Border(f, COLOR.line, winCtx.PX)
    local side = Fill(f, "BACKGROUND", COLOR.side, 1, 1)
    side:SetPoint("TOPLEFT")
    side:SetPoint("BOTTOMLEFT")
    side:SetWidth(WIN.NAV_W)
    f:Hide()

    -- Head: the window drags by it (OnHide automatically ends any active drag).
    local header = CreateFrame("Frame", nil, f)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(WIN.HEADER_H)
    UI.MakeDraggable(header, f, {
        allowInCombat = true,
        onStop = SaveWindowPos,
    })
    WK.Brand(header, { pad = WIN.NAV_X })
    f.header = header
    f.close = WK.Close(header, WIN.PAD, function() f:Hide() end)
    f.history = WK.BuildHistory(header)
    Search.Build(f, header, f.close)

    winCtx.pageHead = BuildPageHead(f)
    f.pageHead = winCtx.pageHead
    winCtx.stage = BuildStage(f)
    f.stage = winCtx.stage
    winCtx.pages = {}
    winCtx.nav = BuildNav(f, OpenPage)
    f.sidebar = winCtx.nav
    f.footer = BuildFooter(f)
    WatchFights(f)
    local prevHide = f.GetScript and f:GetScript("OnHide")
    f:SetScript("OnHide", function(self, ...) OnWindowHide(self, prevHide, ...) end)
    UI.WatchScale(function() ApplyWindowScale(winCtx) end)
    winCtx.window = f
    if UISpecialFrames then table.insert(UISpecialFrames, "HIVECombatWindow") end
    return f
end

-- A setting changed, or the window came up: every control and the stage take the settings anew.
-- What the player's class shows is looked at again too: the class is known only a moment after login.
function WK.RefreshWindow(refreshAll, opening)
    local typeChanged = WK.SyncType()
    if typeChanged then CloseList() end
    if ns.Intro and ns.Intro.Refresh then ns.Intro.Refresh() end
    if not (winCtx.window and winCtx.nav) then return end
    if not winCtx.window:IsShown() then
        for _, page in pairs(winCtx.pages) do page.dirty = true end
        return
    end
    winCtx.window.search.Fit()
    winCtx.window.history:Fit()
    RefreshWidgetList(globalWidgets)
    if opening then
        -- OpenPage refreshes the destination and measures it once, after
        -- the window and its fonts are ready. Keep all other pages lazy.
        for _, page in pairs(winCtx.pages) do page.dirty = true end
        winCtx.nav:Relayout()
        if opening == 0 then return winCtx.nav.OpenGuide() end
        return OpenPage(opening)
    end
    if typeChanged then refreshAll = true end
    if not refreshAll and winCtx.pageHead and winCtx.pageHead.title and winCtx.pageHead.title.GetStringWidth then
        local pw = winCtx.pageHead.title:GetStringWidth()
        if winCtx.lastHeadProbeW ~= nil and pw ~= winCtx.lastHeadProbeW then
            refreshAll = true
        end
        winCtx.lastHeadProbeW = pw
    end
    for index, page in pairs(winCtx.pages) do
        page.dirty = not refreshAll and index ~= winCtx.shownPage
        if not page.dirty then RefreshWidgetList(page.optionWidgets) end
    end
    winCtx.nav:Relayout()
    winCtx.window.search.Refresh()
    if winCtx.guideView and winCtx.guideView:IsShown() then
        if not winCtx.guideView:Scenes() then winCtx.guideView:Relayout() end
        return
    end
    if winCtx.shownPage then
        local page = winCtx.pages[winCtx.shownPage]
        if typeChanged and rawget(page, "FitContents") then page.FitContents() end
        Relayout(page)
    end
    if not (winCtx.shownPage and PageShown(PAGES[winCtx.shownPage])) then
        OpenPage((WK.FirstPage()))   -- where the window opens
    else
        winCtx.stage:Pick(PAGES[winCtx.shownPage])
        winCtx.nav:Mark(winCtx.shownPage)
        WK.PlacePage(winCtx.pageHead:ShowPage(PAGES[winCtx.shownPage]))
        if winCtx.stage:IsShown() then winCtx.stage:Refresh() end
    end
end

function ns.OptionsChanged(refreshAll)
    WK.RefreshWindow(refreshAll)
end

-- Font availability can change a frame after the menu was built. Keep this
-- notification separate from the media loader and refit only visible content.
ns.WatchBodyFonts(function()
    if WK.FitAddOns then WK.FitAddOns() end
    if ns.CheckWindow and ns.CheckWindow.IsShown and ns.CheckWindow.IsShown() then ns.CheckWindow.RefreshFont() end
    if not winCtx.window then return end
    if not winCtx.window:IsShown() or InCombatLockdown() then return end
    if winCtx.guideView and winCtx.guideView:IsShown() then
        if not winCtx.guideView:Scenes() then winCtx.guideView:Relayout() end
    elseif winCtx.shownPage then
        for _, widget in ipairs(winCtx.pages[winCtx.shownPage].optionWidgets) do
            if rawget(widget, "Fit") then widget:Fit() end
        end
        for _, page in pairs(winCtx.pages) do page.dirty = true end
        winCtx.nav:Relayout()
        WK.PlacePage(winCtx.pageHead:ShowPage(PAGES[winCtx.shownPage]))
        local page = winCtx.pages[winCtx.shownPage]
        if rawget(page, "FitContents") then page.FitContents() end
        Relayout(page)
    end
    local search = rawget(winCtx.window, "search")
    if search then search.Refresh() end
end)

-- The player switched the combat log's filter while the window is open: its light in the sidebar and, on their page, the lines.
function ns.RefreshLogStatus()
    if not (winCtx.window and winCtx.window:IsShown() and winCtx.shownPage) or InCombatLockdown() then return end
    winCtx.nav:SyncTrouble()
    local page = winCtx.pages[winCtx.shownPage]
    if page and page.key == "log" then opened[page]() end
end

-- The page with that key opened, where the player's class has it; false where it has not.
function ns.OpenOptionsPage(key)
    if not (winCtx.window and winCtx.nav) then return false end
    if key == "twist" then key = "seals"
    elseif key == "extra" then key = "messages"
    elseif key == "misses" then key = "combatGuard" end
    local index, page = WK.IndexOf(key)
    if not PageShown(page) then return false end
    OpenPage(index)
    return true
end

-- The window up, at that page where the player's class has it (the tour's lines, Intro.lua).
function ns.ShowOptionsPage(key)
    if key == "twist" then key = "seals"
    elseif key == "extra" then key = "messages"
    elseif key == "misses" then key = "combatGuard" end
    local shown = winCtx.window and winCtx.window:IsShown()
    if not shown then ns.ToggleOptions(key) end
    if winCtx.window and winCtx.window.Raise then winCtx.window:Raise() end
    if shown then return ns.OpenOptionsPage(key) end
    return winCtx.window ~= nil and winCtx.pageHead.pageKey == key
end

-- Opens the settings window directly on the read-only Class guide (/hc guide, Intro, AddOns panel).
function ns.ShowClassGuide()
    if not ns.Specs then
        if ns.Print and L.RESTART_AFTER_UPDATE then ns.Print(L.RESTART_AFTER_UPDATE) end
        return false
    end
    if not (winCtx.window and winCtx.window:IsShown()) then
        ns.ToggleOptions("guide")
        return winCtx.guideView ~= nil and winCtx.guideView:IsShown()
    end
    if winCtx.window and winCtx.nav and winCtx.nav.OpenGuide then winCtx.nav.OpenGuide(); return true end
    return false
end

-- The spec features' pages (Specs.lua, S.Page), each under its class's group, after the pages there are.
local specPagesAdded = false
local function AddSpecPages()
    if specPagesAdded or not ns.Specs then return end
    specPagesAdded = true
    local sorted = {}
    for _, page in ipairs(ns.Specs.pages) do sorted[#sorted + 1] = page end
    table.sort(sorted, function(a, b) return (a.order or 50) < (b.order or 50) end)
    for _, page in ipairs(sorted) do
        -- A page of ALL CLASSES that only some classes have (Extra attacks: melee): its module's classes.
        local visible = page.visible
        if not visible and page.module and page.module.classes and ns.Specs then
            local module = page.module
            visible = function() return ns.Specs.Active(module) end
        end
        PAGES[#PAGES + 1] = { key = page.key, group = page.group, name = page.name, spec = page, visible = visible,
            icon = page.icon, drawIcon = page.drawIcon, sub = page.sub }
        pageIndex[page.key] = #PAGES
    end
    local class = WIN.SUB_GROUPS[1]
    for _, page in ipairs(PAGES) do
        if page.group ~= "all" then
            class.tabs[#class.tabs + 1] = { page.key, page.name }
            WIN.SUB_OF[page.key] = class
        end
    end
    class.tabs[#class.tabs + 1] = { "abilityCard" }
    WIN.SUB_OF.abilityCard = class
    class.tabs[#class.tabs + 1] = { "classExtras" }
    WIN.SUB_OF.classExtras = class
    for _, sg in ipairs(WIN.SUB_GROUPS) do
        for _, tab in ipairs(sg.tabs) do
            local _, page = WK.IndexOf(tab[1])
            if not tab[2] and page then tab[2] = page.name end
        end
    end
end

function ns.ToggleOptions(destination)
    if not ns.Specs then
        if ns.Print and L.RESTART_AFTER_UPDATE then ns.Print(L.RESTART_AFTER_UPDATE) end
        return
    end
    winCtx.returnFromPlacement = nil
    if ns.unlocked and not CombatLocked() then
        ns.SetUnlocked(false)
    end
    if ns.Intro and ns.Intro.DismissLayout then ns.Intro.DismissLayout(true) end
    WK.SyncType()
    if not winCtx.window then
        AddSpecPages()
        local ok, result = pcall(BuildWindow)
        if not ok then
            winCtx.window = nil
            ns.lastError = tostring(result)
            ns.NoteError("options", result)
            ns.Print(L.NO_OPTIONS:format(ns.lastError))
            return
        end
        winCtx.window = result
    end
    if not winCtx.window:IsShown() then
        local last = winCtx.shownPage
        local cls, active = PlayerClass(), WK.ForClass(true)
        if cls ~= winCtx.lastClass or winCtx.lastActive ~= active then
            winCtx.lastClass, winCtx.lastActive = cls, active
            WIN.LAST_SUB.class, last = nil, nil
        end
        local index, page = WK.IndexOf(destination)
        local home = last and PageShown(PAGES[last]) and last or (WK.FirstPage())
        winCtx.openAt = destination == "guide" and 0 or page and PageShown(page) and index or home
        if winCtx.openAt ~= home then winCtx.window.history:Visit(home) end
        if ns.Intro and ns.Intro.OnMenuOpen then ns.Intro.OnMenuOpen() end
    end
    winCtx.window:SetShown(not winCtx.window:IsShown())
end

-- From Blizzard's settings: theirs close first and our action runs a frame later, out of combat
-- only, so none of their code runs from here.
local function RunFromGameOptions(action)
    if InCombatLockdown() then
        ns.Print(L.IN_COMBAT)
        return
    end
    if SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then HideUIPanel(SettingsPanel) end
    ns.After(0, action)
end

local function OpenFromGameOptions()
    RunFromGameOptions(function()
        if not (winCtx.window and winCtx.window:IsShown()) then ns.ToggleOptions() end
    end)
end

-- The entry under Options > AddOns: the mark, what the addon does, and the two ways in.
function ns.RegisterOptions()
    if ns.category or not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local W, PAD, HEAD_H = 560, 20, 52
    local panel = CreateFrame("Frame")
    local card = CreateFrame("Frame", nil, panel)
    card:SetSize(W, 160)
    card:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)
    Fill(card, "BACKGROUND", COLOR.bg, WIN.ALPHA):SetAllPoints()
    UI.Border(card, COLOR.line, 1)

    local head = CreateFrame("Frame", nil, card)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    head:SetHeight(HEAD_H)
    WK.Brand(head, { pad = PAD })
    local statusText = Text(head, "META", COLOR.muted, "")
    statusText:SetWordWrap(false)
    statusText:SetPoint("RIGHT", head, "RIGHT", -PAD, 0)

    local about = Body(card, "BODY", COLOR.text, L.ABOUT)
    about:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -(HEAD_H + 8))

    local foot = Fill(card, "ARTWORK", COLOR.line)
    foot:SetHeight(1)
    foot:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", PAD, WIN.FOOTER_H)
    foot:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -PAD, WIN.FOOTER_H)
    local wayIn = Text(card, "META", COLOR.muted, ns.VERSION .. " · /hc")
    wayIn:SetPoint("LEFT", card, "BOTTOMLEFT", PAD, WIN.FOOTER_H / 2)
    local open = WK.Button(card, L.OPEN, 160, true, OpenFromGameOptions, nil, 1)
    open:SetPoint("RIGHT", card, "BOTTOMRIGHT", -PAD, WIN.FOOTER_H / 2)
    local guideBtn = WK.Ghost(card, ns.ClassGuide and ns.ClassGuide.title or "Class guide", 128, function()
        RunFromGameOptions(function() ns.ShowClassGuide() end)
    end, nil, 1)
    guideBtn:SetPoint("RIGHT", open, "LEFT", -8, 0)

    local function FitPanel()
        if not panel:IsShown() then return end
        for _, button in ipairs({ open, guideBtn }) do
            local w = math.max(WK.buttons[button], 4 * math.ceil((UI.TextWidth(button.label) + 24 + 2 * WIN.BTN_PAD) / 4))
            button:SetSize(w, WIN.BTN_H)
        end
        card:SetHeight(4 * math.ceil((HEAD_H + 8 + WK.TextHeight(about, W - 2 * PAD, WIN.BODY) + 16 + WIN.FOOTER_H) / 4))
        UI.ApplyBrand(head)
        UI.Action(open, "settings")
        UI.Action(guideBtn, "guide")
    end
    WK.FitAddOns = FitPanel
    panel:SetScript("OnShow", function()
        WK.SyncType()
        UI.WatchScale(FitPanel)
        local active = ns.db == nil or ns.Modules.AnyActive()
        local cls = PlayerClass()
        local clsName = cls and L["NAV_" .. cls] or nil
        if active then
            local ctx = ns.Intro and ns.Intro.HeaderContext and ns.Intro.HeaderContext() or clsName or ""
            statusText:SetText(ctx)
        else
            statusText:SetText(clsName and (clsName .. " · " .. L.ADDONS_STATUS_OFF) or L.ADDONS_STATUS_OFF)
        end
        FitPanel()
    end)
    panel.about, panel.head, panel.status, panel.wayIn = about, head, statusText, wayIn
    panel.card, panel.open, panel.guide = card, open, guideBtn
    ns.category = Settings.RegisterCanvasLayoutCategory(panel, ns.TITLE)
    Settings.RegisterAddOnCategory(ns.category)
end

-- ---------------------------------------------------------------------------------------------
-- /hc check (Events.lua): the look, the places moved away from their defaults, the settings that differ from the
-- defaults (those of no spec feature: Specs.lua lists a feature's own beside it) and the window. Keys and short values
-- only, no name, nothing of a fight.
-- ---------------------------------------------------------------------------------------------
local PLACE_KEYS = { tx = "twist", ty = "twist", remX = "reminders", remY = "reminders",
    shieldX = "shield", shieldY = "shield", coverX = "cover", coverY = "cover", x = "standIn", y = "standIn",
    rx = "range", ry = "range", ox = "message", oy = "message", wx = "window", wy = "window" }
local function CheckShort(v)
    if ns.Specs and ns.Specs.Short then return ns.Specs.Short(v) end
    return tostring(v):sub(1, 16)
end
ns.Options = ns.Options or {}
function ns.Options.CheckLines()
    local db, D = ns.db or {}, ns.DEFAULTS
    local S = ns.Specs
    local lines = {}
    lines[1] = "unlocked=" .. (ns.unlocked and "T" or "F") .. " tile=" .. (ns.tileRow and "row" or "card") .. "/"
        .. CheckShort(db.twistScale) .. " glow=" .. tostring(db.twistGlow) .. "/" .. tostring(db.twistGlowColor)
        .. " cards=" .. CheckShort(db.scale) .. "/" .. tostring(db.pos)
        .. "/" .. tostring(db.critStyle) .. CheckShort(db.critScale)
    -- Moved: the addon's own places and every spec anchor (Specs.lua, S.Anchor: <key>X/<key>Y).
    local moved, seen = {}, {}
    for key, name in pairs(PLACE_KEYS) do
        if db[key] ~= nil and db[key] ~= D[key] and not seen[name] then seen[name] = true; moved[#moved + 1] = name end
    end
    local anchorKeys = {}
    for key in pairs(S and S.anchors or {}) do
        anchorKeys[key .. "X"], anchorKeys[key .. "Y"] = true, true
        local x, y = db[key .. "X"], db[key .. "Y"]
        if (x ~= nil and x ~= D[key .. "X"]) or (y ~= nil and y ~= D[key .. "Y"]) then moved[#moved + 1] = key end
        local dx, dy = db[key .. "DX"], db[key .. "DY"]
        if (dx ~= nil and dx ~= D[key .. "DX"]) or (dy ~= nil and dy ~= D[key .. "DY"]) then moved[#moved + 1] = key .. "(rel)" end
        anchorKeys[key .. "DX"], anchorKeys[key .. "DY"] = true, true
    end
    -- A class's main place (Specs.lua, S.MAIN_TILES; a paladin's is the twist tile's, above).
    for class in pairs(S and S.MAIN_TILES or {}) do
        local kx, ky = S.MainKeys(class)
        if class ~= "PALADIN" then
            anchorKeys[kx], anchorKeys[ky] = true, true
            if (db[kx] ~= nil and db[kx] ~= D[kx]) or (db[ky] ~= nil and db[ky] ~= D[ky]) then moved[#moved + 1] = "main" .. class end
        end
    end
    table.sort(moved)
    -- plate: how wide the examples draw a nameplate, and the air at its sides (Display.lua, ns.PlateSize).
    lines[2] = "plate=" .. table.concat({ ns.PlateSize() }, "/") .. " moved=" .. (#moved > 0 and table.concat(moved, ",") or "none")
    -- What differs from the defaults, but a spec feature's own keys (listed with it) and the places above.
    local own = {}
    for _, m in ipairs(S and S.modules or {}) do
        for key in pairs(m.defaults or {}) do own[key] = true end
    end
    local keys = {}
    for key in pairs(D) do
        if not own[key] and not PLACE_KEYS[key] and not anchorKeys[key] and not (ns.INTERNAL_KEYS or {})[key]
            and key ~= "v" and key ~= "traceLines" then keys[key] = true end
    end
    local changed = S and S.ChangedOptions and S.ChangedOptions(keys) or {}
    lines[3] = "changed=" .. (#changed > 0 and table.concat(changed, " ") or "none")
    local visited, indexed, back, forward = 0, 0, 0, 0
    if winCtx.window then back, forward = winCtx.window.history:Counts() end
    for _, page in pairs(winCtx.pages or {}) do
        if rawget(page, "pendingControls") then indexed = indexed + 1 else visited = visited + 1 end
    end
    lines[4] = "window=" .. (winCtx.window and (winCtx.window:IsShown() and "shown" or "built") or "none")
        .. " pages=" .. #PAGES .. "/" .. #(S and S.pages or {})
        .. " built=" .. visited .. " indexed=" .. indexed .. " history=" .. back .. "/" .. forward
        .. " return=" .. (winCtx.window and winCtx.window.search.resume:IsShown() and "T" or "F")
    -- The class guide's scenes: how many were built, empty, put off by a fight or failed (which), and how many classes
    -- were opened. No class's module is asked: the scenes are samples.
    local total, built, empty, failed, waiting, scales, stacked = 0, 0, 0, {}, 0, {}, 0
    local guideClasses = ns.ClassGuide and rawget(ns.ClassGuide, "classes") or nil
    if guideClasses then
        for _, class in ipairs(guideClasses) do
            for _, spec in ipairs(class.specs) do
                if spec.scene then total = total + 1 end
                if spec.waiting then waiting = waiting + 1 end
                if spec.state == "built" then built = built + 1
                elseif spec.state == "empty" then empty = empty + 1
                elseif spec.state == "failed" then failed[#failed + 1] = tostring(spec.key) end
                -- The one scale the built scenes share (two figures where one was fitted alone), and how many stack.
                local world = spec.state == "built" and spec.world or nil
                local k = world and rawget(world, "sceneK")
                if PlainNum(k) then
                    local tag = ("%.2f"):format(k)
                    if not scales[tag] then scales[tag] = true; scales[#scales + 1] = tag end
                    if rawget(world, "stacked") then stacked = stacked + 1 end
                end
            end
        end
    elseif ns.ClassGuide then
        total = ns.ClassGuide.totalSpecs or 0
    end
    -- waiting: scenes waiting for the fight's end now; deferred: how often one had to wait since login.
    lines[5] = ("guide scenes=%d/%d waiting=%d deferred=%d failed=%s k=%s"):format(built, total, waiting,
        guideCheck.deferred, #failed > 0 and table.concat(failed, ","):sub(1, 60) or "none",
        #scales > 0 and table.concat(scales, ",") or "-")
    if empty > 0 then lines[5] = lines[5] .. " empty=" .. empty end
    -- Keep the common case within two report lines, even after visiting all classes.
    lines[6] = ("opened=%d stacked=%d cardPreview=%s"):format(guideCheck.opened, stacked,
        winCtx.stage and rawget(winCtx.stage, "world") and "built" or "-")
    local jump = winCtx.pageHead and rawget(winCtx.pageHead, "jump")
    if jump and jump:IsVisible() then lines[6] = lines[6] .. (jump.dest == 0 and " jump=top" or " jump=list") end
    local control = winCtx.pageHead and winCtx.pageHead.pageKey == "scale"
        and rawget(winCtx.pages[winCtx.shownPage], "exampleControl")
    if control then lines[6] = lines[6] .. " size=" .. control:GetParent().setting end
    if winCtx.pageHead and winCtx.pageHead.pageKey == "placement" then
        lines[6] = lines[6] .. (winCtx.stage.specPage and winCtx.stage.specPage.key == "platePlacement" and " pos=icons" or " pos=cards")
    end
    local list = winCtx.list
    if list and list:IsShown() and rawget(list, "filter") and list.filter.wrap:IsShown() then
        lines[6] = lines[6] .. " media=" .. (list.owner.audible and "sound" or "font")
            .. (list.filter.clear:IsShown() and "/filter" or "/all")
    end
    return lines
end
-- The key of the page the window opens at (WK.FirstPage: the sidebar's first entry).
function ns.Options.FirstPage()
    local page = PAGES[(WK.FirstPage())]
    return page and page.key or nil
end
ns.Options.Search = Search.Matches
ns.Options.JumpTo = Search.JumpTo
