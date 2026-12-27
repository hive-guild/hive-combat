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

local UI = ns.UI
local COLOR = UI.COLOR
local Paint, Fill, Tint = UI.Paint, UI.Fill, UI.Tint
local SpellIcon, PaintBorder = UI.SpellIcon, UI.PaintBorder
local ShowTip, HideTip, ClassColor = UI.ShowTip, UI.HideTip, UI.ClassColor

local OpenPage                          -- forward declaration for BuildPageHead sub-tab lookup and OnHide
local PAGES                             -- forward declaration for BuildPageHead sub-tab lookup
local opened = {}                       -- by page: what is read anew as it opens
local widgets = {}
-- Bundled window/scale/UI substates so top-level locals and BuildWindow upvalues stay well under Lua 5.1 limits.
local winCtx = {
    window = nil,
    pageHead = nil,
    stage = nil,
    list = nil,
    catcher = nil,
    nav = nil,       -- the sidebar
    pages = nil,     -- the built pages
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
    HEADER_H = 52, HEAD_H = 44, STAGE_H = 124, FOOTER_H = 44,
    STAGE_TOP = 6, STAGE_PAD = 12, STAGE_GAP = 16, STAGE_SCALE = 1.0,
    NAV_ROW_H = 30, NAV_CAPTION_H = 26, NAV_GAP = 8, NAV_X = 20, NAV_ICON = 16, NAV_TEXT_X = 47, TAB_H = 28,
    ROW_H = 38, HINT_H = 52, SECTION_H = 24, AFTER_FIGHT = 0.5, GAP = 12,
    BOX_GAP = 16, BOX_PAD = 4, BOX_BELOW = 18,               -- between the columns, round a box's rows, under a box
    AT_W = 84, SEAL_PICKER_W = 228, SLIDER_W = 120, VALUE_W = 48, PICKER_W = 168,
    PLATE_W = ns.SAMPLE_PLATE_W, PLATE_H = 20, LIST_ROWS = 10, LIST_ROW_H = 30, SCROLL_STEP = 48,
    TITLE = 22, PAGE_TITLE = 30, SECTION = 12, ROW = 13, HINT = 12, NAV = 13, META = 12, BUTTON = 13,
    BODY = 13, CLOSE = 22, BTN_H = 28, HOVER = 0.05, ALPHA = 1, MIN = 12,
    RESET_W = 180,   -- the footer's reset, as wide armed as at rest (no jump to the left)
    SEG_INSET = 3,   -- the chosen option's ground, inside the frame around them all
    SEG_PAD = 20,    -- a choice's option: its word and 10 on either side at least (Segments' Fit)
    BTN_PAD = 12,    -- a button: its word and 12 on either side at least (WK.Button, WK.Ghost)
    -- (In this table, not as locals of their own: the main chunk stays within Lua 5.1's slots.)
    LOG_STATUS_H = 40,
    SUB_GROUPS = {
        { key = "class", name = L.MOD_SPEC, tabs = {} },
        { key = "feed", name = L.MOD_PROC,
            tabs = { { "messages", L.TAB_CARDS }, { "extra", L.TAB_EXTRA }, { "itemProcs", L.MOD_DAMAGE } } },
        { key = "layout", name = L.V1_LAYOUT,
            tabs = { { "scale", L.TAB_SCALE }, { "placement", L.TAB_POSITION }, { "look", L.TAB_STYLE } } },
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
    TITLE = { 22, 24 }, PAGE_TITLE = { 30, 32 }, SECTION = { 12, 13 },
    ROW = { 13, 15 }, HINT = { 12, 14 }, NAV = { 13, 15 }, META = { 12, 14 },
    BUTTON = { 13, 15 }, BODY = { 13, 15 },
    BTN_H = { 28, 32 }, ROW_H = { 38, 44 }, HINT_H = { 52, 60 }, NAV_ROW_H = { 30, 32 }, TAB_H = { 28, 32 },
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
    -- Every window button 24 high and as wide as asked, up to the next four (a spec page's 146 is 148).
    -- A word that would be cut short in the button asked for widens it (German "Entsperren" in 96,
    -- "Schnell-Tasten" in 116): to the word and 12 on either side, measured once as the button is made. A button
    -- whose word fits with 4 beside it keeps its width (the small "<" and ">" of an order row stay 20).
    local function SizeButton(b)
        if b.label then WK.Font(WK.Track(b.label, "BUTTON"), "BUTTON") end
        local okW, w = pcall(b.GetWidth, b)
        if okW and type(w) == "number" and w > 0 then
            if b.label then WK.buttons[b] = w end
            local word = b.label and UI.TextWidth and UI.TextWidth(b.label)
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
function WK.BarWidth(frame) return UI.WholePixels and UI.WholePixels(frame or winCtx.window, 2) or 2 end

local function Toggle(parent, get, set)
    local t = CreateFrame("Button", nil, parent)
    t:SetSize(32, 18)
    t.track = Fill(t, "BACKGROUND", COLOR.track)
    t.track:SetAllPoints()
    t.rim = Border(t, COLOR.line)
    t.knob = Fill(t, "ARTWORK", COLOR.dim)
    t.knob:SetSize(12, 12)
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
    widgets[#widgets + 1] = t
    return t
end

-- choices: { { value, label }, ... }; the chosen one is underlined. Every option is as wide as its word and
-- SEG_PAD, at least width / n where a width is given (the counts 1, 2, 3 stand under each other).
local function Segments(parent, width, choices, get, set)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize(width, WIN.BTN_H)
    s.least = #choices[1][2] <= 2 and math.floor(width / #choices) or 0
    s.bg = Fill(s, "BACKGROUND", COLOR.track, 0.5)
    s.bg:SetAllPoints()
    Border(s, COLOR.line)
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
    widgets[#widgets + 1] = s
    return s
end
WK.Segments = Segments

-- A slim track with its filled part in the accent colour; the value stands to its right. A range
-- around zero fills from the middle, so an offset of nothing shows as nothing. Right-click resets
-- to defaultValue when provided.
local function Slider(parent, min, max, step, format, get, set, defaultValue)
    local s = CreateFrame("Slider", nil, parent)
    s:SetSize(WIN.SLIDER_W, 16)
    s:SetOrientation("HORIZONTAL")
    s:SetMinMaxValues(min, max)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    local track = Fill(s, "BACKGROUND", COLOR.track)
    track:SetHeight(4)
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    local thumb = Fill(s, "OVERLAY", COLOR.text)
    thumb:SetSize(8, 16)
    s:SetThumbTexture(thumb)
    local fill = Fill(s, "ARTWORK", COLOR.menuOn)
    fill:SetHeight(4)
    local centered = min < 0
    local function PaintFill(v)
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
        v = Snap(v)
        self.value:SetText(format(v))
        PaintFill(v)
        if not refreshing then set(v) end
    end)
    s:SetScript("OnEnter", function()
        Paint(thumb, COLOR.white)
        Paint(fill, COLOR.lit)
    end)
    s:SetScript("OnLeave", function()
        Paint(thumb, COLOR.text)
        Paint(fill, COLOR.menuOn)
    end)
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
        refreshing = true
        self:SetValue(get())
        refreshing = false
        self.value:SetText(format(get()))
        PaintFill(get())
    end
    widgets[#widgets + 1] = s
    return s
end

-- Every picker, including the preview phases, uses the same open/closed cue.
local function Chevron(parent)
    local c = CreateFrame("Frame", nil, parent)
    function c:SetUp(up)
        self.up = up == true
        self:SetSize(14, 14)
        local icon = UI.Control(self, self.up and "up" or "down", 14, nil, self.up and COLOR.lit or COLOR.dim, winCtx.PX)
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
    return type(v) == "number" and (not ns.Plain or ns.Plain(v))
end
local function CombatLocked()
    return UI.CombatLocked and UI.CombatLocked() or (InCombatLockdown and InCombatLockdown() == true)
end

local function RestoreKeybindCapture()
    local b = kbState.restore
    if not b or CombatLocked() then return end
    kbState.restore = nil
    if b.EnableKeyboard then pcall(b.EnableKeyboard, b, false) end
    if b.SetPropagateKeyboardInput then pcall(b.SetPropagateKeyboardInput, b, true) end
    b:Show()
    b:Refresh()
end
ns.RestoreKeybindCapture = RestoreKeybindCapture

local function StopKeybindCapture()
    if kbState.stop then kbState.stop() end
end
ns.StopKeybindCapture = StopKeybindCapture

local function ClearListKeys()
    if not winCtx.list or CombatLocked() then return end
    if winCtx.list.EnableKeyboard then pcall(winCtx.list.EnableKeyboard, winCtx.list, false) end
    if winCtx.list.SetPropagateKeyboardInput then pcall(winCtx.list.SetPropagateKeyboardInput, winCtx.list, true) end
end

local function CloseList(byEsc)
    if winCtx.list then
        local owner = rawget(winCtx.list, "owner")
        if type(owner) == "table" and owner.SetOpen then owner:SetOpen(false) end
        closingByEsc = byEsc == true
        if not CombatLocked() then
            if winCtx.list.EnableKeyboard then pcall(winCtx.list.EnableKeyboard, winCtx.list, false) end
            if not closingByEsc and winCtx.list.SetPropagateKeyboardInput then
                pcall(winCtx.list.SetPropagateKeyboardInput, winCtx.list, true)
            end
        end
        winCtx.list:Hide()
        if closingByEsc and ns.After then
            ns.After(0, function()
                if winCtx.list and not winCtx.list:IsShown() then ClearListKeys() end
            end)
        end
        closingByEsc = false
    end
    if winCtx.catcher then winCtx.catcher:Hide() end
end

function WK.EndExample()
    if ns.PullOpener and ns.PullOpener.StopTest then ns.PullOpener.StopTest() end
end

function ns.EndMenuInput()
    StopKeybindCapture()
    WK.EndExample()
    if winCtx.disarmReset then winCtx.disarmReset() end
    if winCtx.list and winCtx.list:IsShown() then CloseList() end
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
    Fill(f, "BACKGROUND", COLOR.raised, 1):SetAllPoints()
    f.outline = UI.Outline(f, winCtx.PX)
    f.border = Border(f, COLOR.line, winCtx.PX)
    f.scrollbar = UI.Scrollbar(f, {
        width = 4,
        minThumb = 18,
        onScroll = function(v)
            f:Scroll(math.floor(v / WIN.LIST_ROW_H + 0.5))
        end,
    })
    f.scrollbar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
    f.scrollbar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
    f.owner = false
    f.rows = {}
    for i = 1, WIN.LIST_ROWS do
        local row = CreateFrame("Button", nil, f)
        row:SetHeight(WIN.LIST_ROW_H)
        row:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -2 - (i - 1) * WIN.LIST_ROW_H)
        row:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -2 - (i - 1) * WIN.LIST_ROW_H)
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
            if self.entry then Paint(self.hover, COLOR.menuHover, WIN.HOVER) end
        end)
        row:SetScript("OnLeave", function(self) Paint(self.hover, COLOR.menuHover, 0) end)
        row:SetScript("OnClick", function(self)
            if self.entry then f:Pick(self.entry) end
        end)
        f.rows[i] = row
    end

    function f:Render()
        local chosen = self.owner.get()
        local total = #self.lines
        for i = 1, WIN.LIST_ROWS do
            local row, line = self.rows[i], self.lines[self.offset + i]
            row.entry = line and line.entry
            row:SetShown(line ~= nil)
            if line and line.entry then
                local entry = line.entry
                if entry.path then ns.SetFont(row.label, WIN.BUTTON, "", entry.path) else WK.Font(row.label, "BUTTON") end
                row.label:SetText(entry.label)
                row.icon:SetShown(entry.icon ~= nil)
                if entry.icon then row.icon:SetTexture(entry.icon) end
                row.label:ClearAllPoints()
                row.label:SetPoint("LEFT", row, "LEFT", entry.icon and 36 or 12, 0)
                row.label:SetPoint("RIGHT", row, "RIGHT", -4, 0)
                local on = entry.key == chosen
                Tint(row.label, on and COLOR.white or COLOR.text)
                row.mark:SetShown(on)
            elseif line then
                WK.Font(row.label, "META")
                row.label:SetText(line.caption)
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
            self:Render()
        else
            CloseList()
        end
    end

    -- owner: the picker; its entries become lines, a caption wherever the group changes.
    function f:Open(owner)
        local prev = rawget(self, "owner")
        if type(prev) == "table" and prev ~= owner and prev.SetOpen then prev:SetOpen(false) end
        self.owner = owner
        self.lines = {}
        local group, chosenAt = nil, 1
        local entries = owner.entries()
        for i = 1, #entries do
            local entry = entries[i]
            if entry.group and entry.group ~= group then
                group = entry.group
                self.lines[#self.lines + 1] = { caption = group }
            end
            self.lines[#self.lines + 1] = { entry = entry }
            if entry.key == owner.get() then chosenAt = #self.lines end
        end
        local listH = math.min(#self.lines, WIN.LIST_ROWS) * WIN.LIST_ROW_H + 4
        self:SetScale(winCtx.scale)
        self:SetSize(owner.width, listH)
        self:ClearAllPoints()
        local okB, bottom = false, nil
        if owner.GetBottom then okB, bottom = pcall(owner.GetBottom, owner) end
        if okB and PlainNum(bottom) and bottom - listH - 2 < 16 then
            self:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, 2)
        else
            self:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
        end
        if owner.SetOpen then owner:SetOpen(true) end
        local baseLvl = (winCtx.window and winCtx.window.GetFrameLevel and winCtx.window:GetFrameLevel()) or 20
        if winCtx.catcher.SetFrameLevel then winCtx.catcher:SetFrameLevel(baseLvl + 20) end
        if self.SetFrameLevel then self:SetFrameLevel(baseLvl + 30) end
        winCtx.catcher:Show()
        self:Show()
        if not CombatLocked() then
            local okProp = self.SetPropagateKeyboardInput ~= nil and pcall(self.SetPropagateKeyboardInput, self, true)
            if okProp and self.EnableKeyboard then pcall(self.EnableKeyboard, self, true) end
        end
        self:Scroll(chosenAt - math.floor(WIN.LIST_ROWS / 2))
    end

    f:SetScript("OnKeyDown", function(self, key)
        if key == "ESCAPE" then
            if not CombatLocked() and self.SetPropagateKeyboardInput then
                pcall(self.SetPropagateKeyboardInput, self, false)
            end
            CloseList(true)
        elseif not CombatLocked() and self.SetPropagateKeyboardInput then
            pcall(self.SetPropagateKeyboardInput, self, true)
        end
    end)
    f:SetScript("OnHide", function(self)
        local owner = rawget(self, "owner")
        if type(owner) == "table" and owner.SetOpen then owner:SetOpen(false) end
        if not CombatLocked() then
            if self.EnableKeyboard then pcall(self.EnableKeyboard, self, false) end
            if not closingByEsc and self.SetPropagateKeyboardInput then
                pcall(self.SetPropagateKeyboardInput, self, true)
            end
        end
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
    p.bg = Fill(p, "BACKGROUND", COLOR.track, 0.5)
    p.bg:SetAllPoints()
    p.edges = Border(p, COLOR.line)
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
        PaintBorder(self.edges, self.open and COLOR.menuMark or COLOR.line)
        Paint(self.bg, self.open and COLOR.selected or COLOR.track, self.open and 0.8 or 0.5)
        self.chevron:SetUp(self.open)
    end
    function p:Refresh()
        self:SetHeight(WIN.BTN_H)
        local key = get()
        if inFont then ns.SetFont(self.label, WIN.BUTTON, "", ns.FontPath(key)) end
        local all, icon = entries(), nil
        for i = 1, #all do
            if all[i].key == key then icon = all[i].icon end
        end
        self.icon:SetShown(icon ~= nil)
        if icon then self.icon:SetTexture(icon) end
        self.label:ClearAllPoints()
        self.label:SetPoint("LEFT", self, "LEFT", icon and 28 or 8, 0)
        self.label:SetPoint("RIGHT", self, "RIGHT", -24, 0)
        self.label:SetText(ns.MediaLabel(all, key))
        Tint(self.label, key == "none" and COLOR.dim or COLOR.text)
    end
    p.set = function(key)
        set(key)
        p:Refresh()
    end
    p:SetScript("OnEnter", function(self) PaintBorder(self.edges, COLOR.menuOn) end)
    p:SetScript("OnLeave", function(self) PaintBorder(self.edges, self.open and COLOR.menuMark or COLOR.line) end)
    p:SetScript("OnClick", function(self)
        if not winCtx.list then winCtx.list = BuildList() end
        if winCtx.list:IsShown() and winCtx.list.owner == self then
            CloseList()
        else
            winCtx.list:Open(self)
        end
    end)
    widgets[#widgets + 1] = p
    return p
end

-- Unlocks and locks everything that can be dragged; every such button shows the same state.
local function UnlockButton(parent, width, tip)
    local b = Button(parent, L.MOVE, math.max(width, 124), false, function()
        if not ns.unlocked and CombatLocked() then
            if ns.Print then ns.Print(L.UNLOCK_COMBAT) end
            return
        end
        ns.SetUnlocked(not ns.unlocked)
    end, tip or L.FALLBACK_TIP)
    function b:Refresh()
        self.label:SetText(ns.unlocked and L.LOCK or L.MOVE)
        self:SetPrimary(ns.unlocked)
        UI.Action(self, ns.unlocked and "lock" or "unlock")
    end
    widgets[#widgets + 1] = b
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
    page.items[#page.items + 1] = { frame = frame, height = height, visible = visible }
end

-- Only plain option text is measured. A constrained FontString may report its
-- clipped width, so decide between one and two rows with the unbounded width.
function WK.Snap(value)
    local px = winCtx.PX or 1
    return math.floor(value / px + 0.5) * px
end
-- The room in a row between its two insets of 8: of the column being laid out (Relayout), else of the whole page.
function WK.InnerWidth() return (winCtx.rowWidth or WIN.PAGE_W - 2 * WIN.BOX_PAD) - 16 end
function WK.TextHeight(fs, width, size)
    fs:SetWidth(width)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(true)
    local lines = 1
    if fs.GetNumLines then
        local ok, n = pcall(fs.GetNumLines, fs)
        if ok and ns.Plain(n) and type(n) == "number" and n > 0 then lines = n end
    end
    if lines == 1 and UI.TextWidth(fs) > width then
        lines = math.max(2, math.ceil(UI.TextWidth(fs) / math.max(1, width - size)))
    end
    local h = lines * (size + 2)
    if fs.GetStringHeight then
        local ok, n = pcall(fs.GetStringHeight, fs)
        if ok and ns.Plain(n) and type(n) == "number" and n > h then h = n end
    end
    return math.ceil(h)
end

WK.missed = { interruptCard = true, protTauntCard = true, warriorTauntCard = true, bearGrowlCard = true }
WK.routine = { enabled = true, holyCues = true, windfury = true, twist = true, seals = true,
    combatTimer = true, pullOpener = true, realLoot = true, raidMana = true,
    consumables = true, trinketMenu = true, rdOn = true, endgameProcs = true, tankCDTimers = true,
    combatPotions = true, fearWard = true, xaShow = true, trinketDamageProcs = true }
function WK.PauseReason(row, dim)
    local key = rawget(row, "setting")
    if key == "consumables" and ns.Consumables and ns.Consumables.HeldInCombat()
        and (ns.WarningsOnly() or not ns.db.consumables) then return L.CONS_HELD end
    if key == "trinketMenu" and ns.Trinkets and ns.Trinkets.HeldInCombat()
        and (ns.WarningsOnly() or not ns.db.trinketMenu) then return L.TRK_HELD end
    if ns.WarningsOnly() and WK.routine[key] then return L.V1_WARNING_PAUSED end
    if WK.missed[key] and not ns.MissCardsOn() then return L.V1_MISSES_PAUSED end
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
        or (source == "twist" and ns.TwistOn and not ns.TwistOn()))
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

function WK.MeasureRow(item, dim, needs, previous, said)
    local row = item.frame
    local measure = rawget(row, "measure")
    if measure then return measure(row, dim) end
    local control = rawget(row, "control")
    if not control then
        local role = rawget(row, "wordRole")
        if role then
            local w = WK.InnerWidth() + 8 - row.wordLeft
            local h = WK.TextHeight(row.text, w, WIN[role])
            return math.max(item.height, 4 * math.ceil((h + 8) / 4))
        end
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
    -- Said once over the page where the whole module rests (Modules.lua, Summary).
    local def = rawget(row:GetParent(), "module")
    local off = def and not ns.Modules.On(def)   -- then the page dims as a whole (Relayout)
    local whole = off or def and ns.Modules.Pause(def) ~= nil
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
    -- Leave dependants editable so a preference can be prepared while paused.
    Tint(label, row.paused and COLOR.dim or COLOR.text)
    if not rawget(row, "orderRow") then control:SetAlpha(row.paused and not off and 0.6 or 1) end
    local beside = math.max(1, w - cw - 16)
    local stacked = UI.TextWidth(label) > beside and cw > 0
    local lw = stacked and w or beside
    row.stacked, row.controlWidth = stacked, cw
    label:ClearAllPoints()
    local lh = WK.TextHeight(label, lw, WIN.ROW)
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
    local minimum = descH > 0 and WIN.HINT_H or WIN.ROW_H
    local height = math.max(minimum, 4 * math.ceil((needed + ((descH > 0 or stacked) and 16 or 8)) / 4))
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
    b = { rules = {}, edges = {} }
    b.bg = Fill(page, "BACKGROUND", COLOR.box, 1)
    local h, v = winCtx.scaleTracked.h, winCtx.scaleTracked.v
    for side = 1, 4 do
        local e = Fill(page, "BORDER", COLOR.line, 1)
        if side <= 2 then
            e:SetHeight(winCtx.PX)
            e:SetPoint(side == 1 and "TOPLEFT" or "BOTTOMLEFT", b.bg)
            e:SetPoint(side == 1 and "TOPRIGHT" or "BOTTOMRIGHT", b.bg)
            h[#h + 1] = e
        else
            e:SetWidth(winCtx.PX)
            e:SetPoint(side == 3 and "TOPLEFT" or "TOPRIGHT", b.bg)
            e:SetPoint(side == 3 and "BOTTOMLEFT" or "BOTTOMRIGHT", b.bg)
            v[#v + 1] = e
        end
        b.edges[side] = e
    end
    function b:Show(on)
        self.bg:SetShown(on)
        for _, e in ipairs(self.edges) do e:SetShown(on) end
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
    local groups, group = {}, nil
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
                group[#group + 1] = item
                if own then group.bare = true end
                if own or rawget(frame, "wide") or rawget(frame, "orderRow") then group.wide = true end
            end
        end
    end
    local bottom, count = { 0, 0 }, { 0, 0 }
    local pad = WIN.BOX_PAD
    -- A head that only repeats the page's title says nothing.
    local _, entry = WK.IndexOf(page.key)
    local titled = ns.Modules.ForPage(entry)
    local title = titled and ns.Upper(ns.Modules.Name(titled))
    for i, g in ipairs(groups) do
        local box = PageBox(page, i)
        box:Show(#g > 0 and not g.bare)
        if g.head and (#g == 0 or g.head.frame.caption:GetText() == title) then
            g.head.frame:Hide()
            g.head = nil
        end
        if #g > 0 then
            local col, x, w = 1, 0, WIN.PAGE_W
            if g.wide then
                bottom[1] = math.max(bottom[1], bottom[2])
            else
                w = (WIN.PAGE_W - WIN.BOX_GAP) / 2
                if count[2] < count[1] then col, x = 2, w + WIN.BOX_GAP end
                count[col] = count[col] + #g + 1
            end
            local y = bottom[col]
            if g.head then
                local head = g.head.frame
                head:SetSize(w, WIN.SECTION_H)
                head:ClearAllPoints()
                head:SetPoint("TOPLEFT", page, "TOPLEFT", WK.Snap(x), WK.Snap(-y))
                g.head.y, g.head.measured = y, WIN.SECTION_H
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
                local measured = WK.MeasureRow(item, dim, needs, previousPause, said)
                previousPause = rawget(frame, "paused")
                if not measured and (rawget(frame, "dimBy") or needs) then frame:SetAlpha((dim or needs) and 0.6 or 1) end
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
                box.bg:SetPoint("TOPLEFT", page, "TOPLEFT", WK.Snap(x), WK.Snap(-top))
                box.bg:SetSize(w, WK.Snap(y - top))
            end
            bottom[col] = y + WIN.BOX_BELOW
            if g.wide then bottom[2], count = bottom[1], { 0, 0 } end
        end
    end
    for i = #groups + 1, #(rawget(page, "boxes") or {}) do page.boxes[i]:Show(false) end
    local y = math.max(0, math.max(bottom[1], bottom[2]) - WIN.BOX_BELOW)
    local def = rawget(page, "module")
    page:SetAlpha(def and not ns.Modules.On(def) and 0.6 or 1)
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
    local scrollbar = UI.Scrollbar(viewport, {
        width = 4,
        minThumb = 24,
        edgeInset = 12,
        onScroll = function(v)
            page.scroll = v
            viewport:Fit()
        end,
    })
    scrollbar:SetPoint("TOPRIGHT", viewport, "TOPRIGHT", 0, 0)
    scrollbar:SetPoint("BOTTOMRIGHT", viewport, "BOTTOMRIGHT", 0, 0)
    viewport.scrollbar = scrollbar
    function viewport:Fit()
        local view = self.view or 0
        local most = math.max(0, (page.contentH or 0) - view)
        page.scroll = math.max(0, math.min(page.scroll or 0, most))
        local scrolls = most > 0 and view > 0
        page:ClearAllPoints()
        page:SetPoint("TOPLEFT", self, "TOPLEFT", 0, page.scroll)
        page:SetPoint("TOPRIGHT", self, "TOPRIGHT", -12, page.scroll)  -- keep controls aligned across tabs
        self:EnableMouseWheel(scrolls)
        scrollbar:Update(page.scroll, most, view, page.contentH or 0)
    end
    viewport:SetScript("OnMouseWheel", function(self, delta)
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
    local class = ns.PlayerClass and ns.PlayerClass()
    return class == "MAGE" or class == "PRIEST" or class == "WARLOCK"
end
function WK.Melee() return not WK.PureCaster() end

-- Which pages have something to show: a spec's own sample, a tile, or cards at the sample plate.
WK.CARD_PAGES = { messages = true, misses = true, scale = true, placement = true, look = true }
function WK.HasStage(page)
    return winCtx.stage ~= nil and (winCtx.stage.specPage ~= false or winCtx.stage.twist or WK.CARD_PAGES[page.key] == true)
end

-- Under the window's head: the page's title with its tabs, what it shows in a fight, its settings.
function WK.PlacePage()
    local f, index = winCtx.window, winCtx.shownPage
    if not (f and index and winCtx.pages) then return end
    local head, stage, page = winCtx.pageHead, winCtx.stage, winCtx.pages[index]
    local y = -WIN.HEADER_H - head:Fit()
    local shown = WK.HasStage(PAGES[index])
    stage:SetShown(shown)
    if shown then
        stage:ClearAllPoints()
        stage:SetPoint("TOPLEFT", f, "TOPLEFT", WIN.NAV_W + WIN.PAD, y)
        y = y - WIN.STAGE_H - WIN.GAP
        local def = rawget(page, "module")
        stage:SetAlpha(def and not ns.Modules.On(def) and 0.7 or 1)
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
function WK.IndexOf(key)
    for i, page in ipairs(PAGES) do if page.key == key then return i, page end end
end

-- The player's class, as the game names it ("PALADIN"); nil until the game says.
local function PlayerClass() return ns.PlayerClass and ns.PlayerClass() or nil end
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
    if ns.PullLight and ns.PullLight.Movable and ns.PullLight.Movable() and L.PULL_ANCHOR then
        text = base == "MOVE_FRAMES_HINT" and (text .. " · " .. L.PULL_ANCHOR) or (text .. " " .. (L.PULL_MOVE_TIP or ""))
    end
    return text
end

-- The head over a box, in small capitals. color: a class's own section (the Sounds page).
local function Section(page, title, visible, color)
    local s = CreateFrame("Frame", nil, page)
    s:SetHeight(WIN.SECTION_H)
    s.isSection = true
    s.caption = Text(s, "SECTION", color or COLOR.dim, ns.Upper(title))
    s.caption:SetPoint("TOPLEFT", s, "TOPLEFT", 0, -2)
    rawset(page, "_curSection", title)
    Place(page, s, WIN.SECTION_H, visible)
    return s
end

-- A text that is there: an empty one stands for "the name says it all".
function WK.Said(text) return text ~= "" and text or nil end

-- A labelled line of a page; under the mouse it lifts a little and explains itself. hint: a short
-- line under the label, where its name alone does not say enough. visible: shown only when it says.
local function Row(page, label, tip, hint, visible, height)
    local row = CreateFrame("Button", nil, page)
    hint, tip = WK.Said(hint), WK.Said(tip)
    height = height or (hint and WIN.HINT_H or WIN.ROW_H)
    row:SetHeight(height)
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
    Place(page, row, height, visible)
    local sItems = rawget(page, "searchItems")
    if not sItems then sItems = {}; rawset(page, "searchItems", sItems) end
    row.searchItem = {
        row = row, label = label, tip = tip, hint = hint, section = rawget(page, "_curSection"), visible = visible,
    }
    sItems[#sItems + 1] = row.searchItem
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
local function PaladinLookKey()
    if not Paladin() then return nil end
    local protActive = ns.Prot ~= nil and ns.Prot.Active ~= nil and ns.Prot.Active() == true
    local twistOn = ns.TwistOn and ns.TwistOn() or (ns.db ~= nil and ns.db.twist == true)
    if protActive or (not twistOn and ProtTiles()) then return "prot" end
    if not twistOn and RetShockTile() then return "retShock" end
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

-- Reads and writes one setting; every change repaints the stage. atTarget: the change is also
-- shown once at the target's nameplate, where it will be seen in a fight.
local function Bind(key, atTarget)
    local function get() return ns.db[key] end
    local function set(value)
        ns.SetOption(key, value)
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
            or key == "consumableScale" or key == "rdBarScale" or key == "pullScale" or key == "realScale") then
            if ns.PlaceAnchor then pcall(ns.PlaceAnchor) end
            if ns.UI and ns.UI.Unlock then
                if ns.UI.Unlock.ReflowDocks then ns.UI.Unlock.ReflowDocks() end
                if ns.unlocked and ns.UI.Unlock.RefreshToolbar then pcall(ns.UI.Unlock.RefreshToolbar) end
            end
        end
        if (key == "globalScale" or key == "twistScale" or key == "warningScale")
            and ns.MeleeRange and ns.MeleeRange.Place then pcall(ns.MeleeRange.Place) end
        if (key == "unlockGrid" or key == "unlockSnap" or key == "unlockDock" or key == "unlockDockGap")
            and ns.UI and ns.UI.Unlock then
            pcall(ns.UI.Unlock.DrawGrid)
            pcall(ns.UI.Unlock.RefreshToolbar)
        end
        if key == "minimap" and ns.MinimapButton then ns.MinimapButton.Refresh() end
        -- Another font: the windows' running text follows it (Media.lua, ns.SetBodyFont).
        if key == "font" and ns.RefreshBodyFonts then ns.RefreshBodyFonts() end
        -- Switched off or on: the combat log's hint above the chat goes or comes (Events.lua).
        -- A proc sound alone keeps the log watched too (Core.lua, ns.ProcsOn).
        if (key == "enabled" or key == "procModule" or key == "classDisplays" or key == "missCards" or key == "warningsOnly" or WK.missed[key]
            or key == "windfury" or key == "seals" or key == "plateOverpower" or PROC_SOUND[key]) and ns.RefreshLogHint then ns.RefreshLogHint() end
        ns.OptionsChanged()
        if atTarget then ns.PreviewSoon() end
    end
    return get, set
end

local function ToggleRow(page, key, label, tip, hint, visible)
    hint = WK.Said(hint)
    local row = Row(page, label, tip, hint, visible)
    local toggle = Toggle(row, Bind(key))
    row.control = toggle
    toggle:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    if hint and row.hint then
        row.hint:SetPoint("TOPRIGHT", row, "TOPRIGHT", -(8 + 40 + 16), -28)
        row.hint:SetJustifyH("LEFT")
        row.hint:SetWordWrap(false)
    end
    row:SetScript("OnClick", function() toggle:Flip() end)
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
    local row = Row(page, label, fullTip, hint, visible)
    local get, set = Bind(key, not quiet)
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
    row.setting = key
    row.slider, row.control = slider, slider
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
    local row = Row(page, label, tip, hint, visible, hint and WIN.HINT_H or nil)
    if not get then get, set = Bind(key, atTarget) end
    AnchorSegments(row, Segments(row, width, choices, get, set), hint)
    row.setting = key
    if key then WK.labels[key] = label end
    return row
end

-- A choice from a list: the picker on the right of its row. When the row carries a hint, place the
-- picker top-right and run the hint underneath it across the row (as SegmentRow does).
local function PickerRow(page, key, label, tip, entries, hint)
    hint = WK.Said(hint)
    local row = Row(page, label, tip, hint, nil, hint and WIN.HINT_H or nil)
    local get, set = Bind(key)
    -- Not audible: choosing closes the list.
    AnchorSegments(row, Picker(row, WIN.PICKER_W, entries, get, set, false), hint)
    row.setting = key
    if key then WK.labels[key] = label end
    return row
end

-- The lists of sounds and fonts, gathered once each time the window comes up: every control asks
-- for its list whenever any setting changes, and gathering asks other addons' library entry by entry.
local listed = {}
local function Listed(gather)
    return function()
        if not listed[gather] then listed[gather] = gather() end
        return listed[gather]
    end
end

local function FontRow(page)
    local row = Row(page, L.FONT, L.FONT_TIP)
    local get, set = Bind("font", true)
    row.control = Picker(row, WIN.PICKER_W, Listed(ns.FontList), get, set, false, true)
    row.control:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.setting = "font"
    return row
end

-- A sound: the picker, and a button to hear what is chosen once more (dimmed while set to "none").
local function SoundRow(page, key, label, tip, visible)
    local row = Row(page, label, tip or L.SND_TIP, nil, visible)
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
    widgets[#widgets + 1] = play
    row.play, row.control = play, picker
    row.setting = key
    if key then WK.labels[key] = label end
    return row
end

local function Pixels(v) return ("%d"):format(v) end
-- As the client's language writes them: "1.6 s" and "100%", in German "1,6 s" and "100 %".
local function Percent(v) return ("%d%s%%"):format(math.floor(v * 100 + 0.5), L.PERCENT_GAP or "") end
local function Seconds(v) return (("%.1f s"):format(v):gsub("%.", L.NUMBER_DOT or ".", 1)) end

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
    Fill(bar, "BACKGROUND", COLOR.track, 0.5):SetAllPoints()
    bar.edges = Border(bar, COLOR.line)
    h.subBar = bar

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
        UI.SetupChoice(b)
        b:SetScript("OnClick", function(self)
            WIN.LAST_SUB[self._group] = self._index
            OpenPage(self._index)
        end)
        bar.btns[i] = b
        return b
    end

    function h:ShowPage(page)
        local def = ns.Modules.ForPage(page)
        self.def = def or false
        local sg = WIN.SUB_OF[page.key]
        self.title:SetText(ns.Upper(def and ns.Modules.Name(def) or sg and sg.name or page.name))
        self.power:Refresh(def or false)
        local n = 0
        for _, tab in ipairs(sg and sg.tabs or {}) do
            local index, p = WK.IndexOf(tab[1])
            if p and PageShown(p) then
                n = n + 1
                local b = Tab(n)
                b._group, b._index, b._tabKey = sg.key, index, tab[1]
                b.label:SetText(tab[2] or p.name)
                UI.PaintChoice(b, tab[1] == page.key)
            end
        end
        bar.count = n > 1 and n or 0
        for i, b in ipairs(bar.btns) do b:SetShown(i <= bar.count) end
        bar:SetShown(bar.count > 0)
        self:Show()
        self:Fit()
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

-- The stand-in nameplate of the samples: a page can show cards without an enemy anywhere near.
function WK.SamplePlate(parent)
    local plate = CreateFrame("Frame", nil, parent)
    plate:SetSize(WIN.PLATE_W, WIN.PLATE_H)
    Fill(plate, "BACKGROUND", COLOR.plate):SetAllPoints()
    local health = Fill(plate, "ARTWORK", COLOR.health)
    health:SetPoint("TOPLEFT", 1, -1)
    health:SetPoint("BOTTOMLEFT", 1, 1)
    health:SetWidth(WIN.PLATE_W * 0.62)
    local name = plate:CreateFontString(nil, "OVERLAY")
    ns.SetFont(name, 13, "OUTLINE")
    -- On the plate's middle and as wide as the name is, as on a nameplate in the game (held to the plate's
    -- 148 until then, the German "Trainingsattrappe" was cut short).
    name:SetPoint("CENTER", plate, "CENTER", 0, 0)
    name:SetWordWrap(false)
    name:SetText(L.DUMMY)
    return plate
end

-- Where a filled card reaches beside a sample plate centred at px, py: left, bottom, right, top.
function WK.CardBox(card, slot, px, py, compact)
    local k = ns.MessageScale()
    local size = compact and ns.COMPACT_SIZE or ns.MESSAGE_SIZE
    -- Its anchor on the plate, the offset in the card's units.
    local point, rel, ox, oy = ns.MessageAnchor(slot, compact)
    local ax = px + (rel == "RIGHT" and WIN.PLATE_W / 2 or (rel == "LEFT" and -WIN.PLATE_W / 2 or 0)) + ox * k
    local ay = py + (rel == "TOP" and WIN.PLATE_H / 2 or 0) + oy * k
    local left = ax - (point == "RIGHT" and size[1] or (point == "BOTTOM" and size[1] / 2 or 0)) * k
    local bottom = ay - (point == "BOTTOM" and 0 or size[2] / 2) * k
    local x0, y0, x1, y1 = ns.MessageBox(card)
    return left + x0 * k, bottom + y0 * k, left + x1 * k, bottom + y1 * k
end

-- The stage: the very frames a fight shows, always there where a page has any.
local STAGE_W = WIN.PAGE_W
local function BuildStage(parent)
    local s = CreateFrame("Frame", nil, parent)
    s.isStage = true
    s:SetPoint("TOPLEFT", parent, "TOPLEFT", WIN.NAV_W + WIN.PAD, -WIN.HEADER_H - WIN.HEAD_H)
    s:SetSize(STAGE_W, WIN.STAGE_H)
    s:SetClipsChildren(true)
    Fill(s, "BACKGROUND", COLOR.stage):SetAllPoints()
    s.border = Border(s, COLOR.line)

    local world = CreateFrame("Frame", nil, s)
    world:SetSize(10, 10)
    world:SetPoint("CENTER")
    world:SetScale(WIN.STAGE_SCALE)
    s.world = world

    s.plate = WK.SamplePlate(world)

    s.samples = {}
    local singleCommand = ns.Sample("command")
    singleCommand.still = true
    for slot, kind in ipairs({ "seal", "windfury" }) do
        local f = ns.NewMessage(world)
        f:SetFrameStrata(parent:GetFrameStrata())
        f:SetFrameLevel(world:GetFrameLevel() + 5)
        local payload = ns.Sample(kind)
        payload.still = true
        s.samples[slot] = { frame = f, kind = kind, payload = payload }
    end

    -- The twist tile's two faces, built when its page is first opened and again when its seals change.
    local tiles, tilesFor
    local tileSamples = {}
    function s:ShowTiles(show)
        local db = ns.db
        local key = ns.Twist.SampleKey()
        if show and ns.sealClass and tilesFor ~= key then
            if tiles then tiles:Hide() end
            tiles, tilesFor = tileSamples[key], key
            if not tiles then
                tiles = CreateFrame("Frame", nil, self)
                tileSamples[key] = tiles
                tiles:SetAllPoints(self)
                -- Both faces with all that reaches past them (Extent), side by side or one over
                -- the other, whichever lets them stand larger; scaled to fit inside the open strip.
                local box = CreateFrame("Frame", nil, tiles)
                local build = ns.Twist.Sample(box, "build")
                tiles.ready = ns.Twist.Sample(box, "ready")
                local w, h = ns.Twist.Size()
                local bl, br, bt, bb = build.Extent()
                local rl, rr, rt, rb = tiles.ready.Extent()
                local bw, bh, rw, rh = bl + w + br, bt + h + bb, rl + w + rr, rt + h + rb
                local areaW, areaH = STAGE_W - 2 * WIN.STAGE_PAD, WIN.STAGE_H - 2 * WIN.STAGE_TOP
                local wide = { bw + WIN.STAGE_GAP + rw, math.max(bh, rh) }
                local tall = { math.max(bw, rw), bh + WIN.STAGE_GAP + rh }
                local function Fit(size) return math.min(1, areaW / size[1], areaH / size[2]) end
                local side = Fit(wide) >= Fit(tall)
                local size = side and wide or tall
                local k = Fit(size)
                box:SetSize(size[1], size[2])
                box:SetScale(k)
                box:SetPoint("CENTER", tiles, "TOP", 0, -(WIN.STAGE_TOP + areaH / 2) / k)
                if side then
                    build:SetPoint("TOPLEFT", box, "TOPLEFT", bl, -((size[2] - bh) / 2 + bt))
                    tiles.ready:SetPoint("TOPLEFT", box, "TOPLEFT", bw + WIN.STAGE_GAP + rl, -((size[2] - rh) / 2 + rt))
                else
                    build:SetPoint("TOPLEFT", box, "TOPLEFT", (size[1] - bw) / 2 + bl, -bt)
                    tiles.ready:SetPoint("TOPLEFT", box, "TOPLEFT", (size[1] - rw) / 2 + rl, -(bh + WIN.STAGE_GAP + rt))
                end
                tiles.box = box
            end
        end
        if tiles then
            tiles.ready:SetGlow(db.twistGlow, db.twistGlowColor)
            tiles:SetShown(show == true)
            tiles:SetAlpha((ns.TwistOn and ns.TwistOn() or db.twist == true) and 1 or 0.3)
        end
        self.world:SetShown(not show)
    end

    -- Which samples a page shows: the twist tile's faces (a paladin's tile pages), a spec feature's tile
    -- (its own page, or the Tile look page for a class whose tiles are the spec features'), else the plate.
    local specSamples = {}
    s.specPage = false
    function s:Pick(page)
        -- The Ret tab also configures the seal and Vengeance on Holy Shield builds.
        local protRet = page.key == "seals" and Paladin() and ns.Prot and ns.Prot.Active()
            and ns.Specs.Has("holyShield") and not ns.TwistOn()
        local palLook = protRet and "prot" or page.key == "look" and PaladinLookKey() or nil
        local retShockStage = page.key == "seals" and Paladin() and not (ns.TwistOn and ns.TwistOn()) and RetShockTile()
        self.twist = page.tile == true and Paladin() and not palLook and not retShockStage
        self.sealsOnly, self.missOnly = page.key == "seals", page.key == "misses"
        self.cardsElsewhere = page.key ~= "messages" and not self.missOnly
        local spec = page.spec
        -- No Windfury and no seals for a pure caster: its proc cards are those of its items.
        if WK.CARD_PAGES[page.key] and not self.missOnly and not page.tile and WK.PureCaster() and ns.RaidAssist
            and ns.RaidAssist.ItemProcSample then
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
        elseif not spec and page.tile and not Paladin() and ns.Specs and ns.Specs.TilePage then
            spec = ns.Specs.TilePage()
        end
        self.specPage = spec and spec.sample and spec or false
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
            local ok, sample = pcall(spec.sample, holder)
            if not ok or not sample then holder:Hide(); return false end
            holder.sample = sample
            specSamples[spec.key] = holder
        end
        local sample = holder.sample
        self.activeSample = sample
        if sample.Refresh then pcall(sample.Refresh, sample) end
        local areaW, areaH = STAGE_W - 2 * WIN.STAGE_PAD, WIN.STAGE_H - 2 * WIN.STAGE_TOP
        local okS, w, h = false, nil, nil
        if sample.GetSize then okS, w, h = pcall(sample.GetSize, sample) end
        w = (okS and PlainNum(w)) and w or (PlainNum(rawget(sample, "width")) and rawget(sample, "width")) or 1
        h = (okS and PlainNum(h)) and h or (PlainNum(rawget(sample, "height")) and rawget(sample, "height")) or 1
        local padL, padR, padT, padB = SpecExtent(sample)
        -- A sample may say its own size (the pull light's); else the tile look's.
        local scaleFn = rawget(sample, "Scale")
        local want = type(scaleFn) == "function" and scaleFn() or (ns.TwistScale and ns.TwistScale() or 1)
        if not (PlainNum(want) and want > 0) then want = 1 end
        local k = math.min(want, areaW / math.max(w + padL + padR, 1), areaH / math.max(h + padT + padB, 1))
        sample:SetScale(k)
        sample:ClearAllPoints()
        sample:SetPoint("CENTER", holder, "TOP", (padL - padR) / 2, -(WIN.STAGE_TOP + areaH / 2) / k - (padT - padB) / 2)
        holder:Show()
        return true
    end

    function s:Refresh()
        local db = ns.db
        self:ShowTiles(self.twist == true)
        if self:ShowSpec(self.specPage) then
            self.world:Hide()
            return
        end
        if self.twist then return end
        self.plate:ClearAllPoints()
        if db.pos == "top" then
            self.plate:SetPoint("CENTER", self.world, "CENTER", 0, -68)
        else
            self.plate:SetPoint("CENTER", self.world, "CENTER", db.pos == "left" and 95 or -95, -30)
        end
        local slot = 0
        -- What the stage shows, in the world's units around its middle: the plate, then every card.
        local px, py = 0, -68
        if db.pos ~= "top" then px, py = db.pos == "left" and 95 or -95, -30 end
        local box = { px - WIN.PLATE_W / 2, py - WIN.PLATE_H / 2, px + WIN.PLATE_W / 2, py + WIN.PLATE_H / 2 }
        local k = ns.MessageScale()
        local missCard = self.missOnly and ns.MissPreviewCard(PlayerClass()) or nil
        for i = 1, #self.samples do
            local sample = self.samples[i]
            local f = sample.frame
            local kind, payload = sample.kind, sample.payload
            -- A talent change can replace the release with a single hit on this same stage.
            local on = false
            if self.missOnly then
                on = sample.kind == "windfury" and missCard ~= nil
                kind, payload = "spec", missCard
            elseif sample.kind == "seal" then
                local variant = ns.SealPreviewKind(true)
                on = variant ~= nil
                if variant == "command" then payload = singleCommand end
            elseif sample.kind == "windfury" and not self.sealsOnly then
                on = db.windfury ~= false
            end
            if on then
                slot = slot + 1
                if kind ~= "spec" then payload.icon = ns.previewIcon end
                ns.AnchorMessage(f, slot, self.plate)
                f:SetScale(k)
                ns.FillMessage(f, kind, payload)
                local x0, y0, x1, y1 = WK.CardBox(f, slot, px, py)
                box[1], box[2] = math.min(box[1], x0), math.min(box[2], y0)
                box[3], box[4] = math.max(box[3], x1), math.max(box[4], y1)
            else
                f:Hide()
            end
        end
        -- The stage's own scale where all of it fits inside the open preview strip.
        local areaW, areaH = STAGE_W - 2 * WIN.STAGE_PAD, WIN.STAGE_H - 2 * WIN.STAGE_TOP
        local bw, bh = box[3] - box[1], box[4] - box[2]
        local fit = math.min(WIN.STAGE_SCALE, areaW / bw, areaH / bh)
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
    { key = "misses", group = "all", name = L.MOD_MISS, visible = function() return ns.Modules.Available(ns.Modules.byKey.missCards) end },
    { key = "messages", group = "all", name = L.PAGE_MESSAGES },
    { key = "placement", group = "all", name = L.PAGE_PLACEMENT },
    { key = "sounds", group = "all", name = L.PAGE_SOUNDS },
    { key = "log", group = "all", name = L.PAGE_LOG },
    -- One page per spec: Retribution holds the seals and the twist tile (key "seals"; "twist"
    -- still opens it).
    { key = "look", group = "all", name = L.PAGE_LOOK, tile = true, visible = HasTiles },
    { key = "seals", group = "paladin", name = L.PAGE_RET, tile = true, icon = UI.SPEC_ICON.ret },
    { key = "reminders", group = "shaman", name = L.PAGE_ENH, icon = UI.SPEC_ICON.enh },
    { key = "scale", group = "all", name = L.PAGE_SCALE },
}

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

local function SceneCard(world, def, classColor)
    if type(def) == "function" then def = def() end
    local f = ns.NewMessage(world)
    local kind, payload = def
    if def == "seal" or def == "windfury" then
        payload = ns.Sample(def)
        payload.icon = ns.previewIcon
    else
        kind = "spec"
        payload = { title = def.title, sub = def.sub, text = def.text, preview = true, icon = Texture(def.icon),
            color = def.color == "class" and classColor or def.color }
    end
    payload.still = true
    f:SetFrameLevel(world:GetFrameLevel() + 5)
    if not ns.FillMessage(f, kind, payload) then f:Hide(); return nil end
    return f
end

-- Lays the scene's pieces in its world (the world's units), then scales the world to fit the box. The tile at the tile
-- look's size and the cards at the cards' (as the game shows them beside each other), the cards and warnings in a
-- column right of the tile.
local function BuildScene(box, spec, classColor, boxW)
    local scene = spec.scene or {}
    local world = CreateFrame("Frame", nil, box)
    world:SetSize(10, 10)
    local tile, tw, th = nil, 0, 0
    local tileW, padL, padR, padT, padB = 0, 0, 0, 0, 0
    local ts = ns.TwistScale and ns.TwistScale() or 1
    if scene.tile then
        local ok, made = pcall(scene.tile, world)
        if not ok then error(made, 0) end
        tile = made
        if tile then
            if tile.Refresh then pcall(tile.Refresh, tile) end
            tile:SetScale(ts)
            local w, h = Size(tile)
            tileW = w
            padL, padR, padT, padB = SpecExtent(tile)
            tw, th = (w + padL + padR) * ts, (h + padT + padB) * ts
        end
    end
    -- The chips and tags the game draws under the tile from its own containers (RAKE/RIP, NO REND ...): the same plaques.
    local below = nil
    if tile and scene.below and ns.Specs and ns.Specs.SampleTags then
        below = ns.Specs.SampleTags(world, scene.below)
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
    for _, def in ipairs(scene.cards or {}) do
        local card = SceneCard(world, def, classColor)
        if card then
            card:SetScale(ks)
            local x0, y0, x1, y1 = ns.MessageBox(card)
            column[#column + 1] = { frame = card, card = true, x0 = x0, y1 = y1, w = (x1 - x0) * ks, h = (y1 - y0) * ks }
        end
    end
    for _, hint in ipairs(scene.hints or {}) do
        local plate = ns.Specs and ns.Specs.SampleHint and ns.Specs.SampleHint(world, hint[1], hint[2], hint[3], hint[4])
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

-- The scenes of one class, when it is opened (and again after a fight, for one opened during it): each
-- spec's box gets its scene once.
local function OpenScenes(class, again)
    if not again then guideCheck.opened = guideCheck.opened + 1 end
    -- What a scene looks like hangs on the tile look, the seals, the cards' size and crits and the font (else
    -- a scene built before a change keeps the old look until /reload): each look its own scene, kept, so that going
    -- back to an earlier look shows the scene built for it again instead of making frames anew.
    local db = ns.db or {}
    local key = table.concat({ ns.Twist and ns.Twist.SampleKey and ns.Twist.SampleKey() or "",
        tostring(ns.TwistScale and ns.TwistScale()), tostring(ns.MessageScale and ns.MessageScale()),
        tostring(db.critScale), tostring(db.critStyle), tostring(db.font), tostring(db.twistGlow), tostring(db.twistGlowColor),
        tostring(db.pos), tostring(winCtx.scale) }, "|")
    local fighting = InCombatLockdown()
    for _, spec in ipairs(class.specs) do
        local box = spec.box
        if box and spec.built and spec.builtFor ~= key and not fighting then
            if spec.world then spec.world:Hide() end
            spec.built = nil
        end
        if box and not spec.built then
            if fighting then
                box.later:Show()
                spec.waiting = true
                if not again then guideCheck.deferred = guideCheck.deferred + 1 end
            else
                box.later:Hide()
                spec.waiting, spec.built, spec.builtFor = nil, true, key
                spec.worlds = spec.worlds or {}
                local kept = spec.worlds[key]
                if kept then
                    kept:Show()
                    spec.world, spec.state = kept, "built"
                    spec.sceneH = rawget(kept, "sceneH")
                else
                    local ok, world = pcall(BuildScene, box, spec, class.color, SCENE_FIT.BOX_W)
                    if not ok then
                        spec.world, spec.state = nil, "failed"
                        ns.NoteError("guide " .. tostring(spec.key), world)
                    else
                        spec.world, spec.state = world, world and "built" or "empty"
                        spec.sceneH = world and rawget(world, "sceneH") or nil
                        if world then spec.worlds[key] = world end
                    end
                end
            end
        end
    end
end

-- Menu, guide and search use the player's talents. Changing a display
-- override must never change which spec the menu says the player has.
function WK.PlayerPage()
    local own = ns.Intro and ns.Intro.SpecPage and ns.Intro.SpecPage()
    if own then return own end
    -- A page can already be useful before its main tile is learned.
    local S, cls = ns.Specs, PlayerClass()
    if not (S and S.Has) then return end
    if cls == "DRUID" and S.Has("moonkinForm") then return "balance" end
    if cls == "PALADIN" and (ns.PaladinRetDps() or S.Has("sealOfCommand")) then return "seals" end
    if cls == "MAGE" and S.Has("improvedScorch") then return "mageFire" end
end

local guidePages = { ret = "seals", enh = "reminders", warriorTank = "warriorTanking", bear = "druidTanking" }

function WK.ForClass(activeOnly)
    local own, fallback = WK.PlayerPage()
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

-- A read-only view in the space normally occupied by the page header, preview and settings.
-- Build it on the first visit, so opening the normal options creates no foreign class controls.
-- The guide uses the same text sizes as the rest of the menu. The expanded
-- class descriptions sit above their own preview, even while fonts load.
local function BuildClassGuide(parent)
    local GUIDE_TEXT_W = WIN.PAGE_W - 2 * WIN.BOX_PAD - 16
    local SCENE_BOX_W = SCENE_FIT.BOX_W
    local page = NewPage(parent, -WIN.HEADER_H - WIN.HEAD_H)
    local view = WIN.H - WIN.HEADER_H - WIN.HEAD_H - WIN.FOOTER_H - 8
    page.items = {}
    page.viewport.view = view
    page.viewport:SetHeight(view)
    page:SetHeight(view)
    local selected, own, activePage
    local detailLayouts = {}
    for _, class in ipairs(ns.ClassGuide.classes) do
        local color = ClassColor(class.group)
        local row = CreateFrame("Button", nil, page)
        row:SetHeight(48)
        local bg = Fill(row, "BACKGROUND", COLOR.raised, 0)
        bg:SetPoint("TOPLEFT")
        bg:SetPoint("BOTTOMRIGHT")
        local tint = Fill(row, "BACKGROUND", color, 0, 1)
        tint:SetAllPoints(bg)
        local topRule = Fill(row, "ARTWORK", COLOR.line, 0.7)
        topRule:SetHeight(winCtx.PX)
        topRule:SetPoint("TOPLEFT", bg, "TOPLEFT", 0, 0)
        topRule:SetPoint("TOPRIGHT", bg, "TOPRIGHT", 0, 0)
        winCtx.scaleTracked.h[#winCtx.scaleTracked.h + 1] = topRule
        local classIcon = UI.ClassIconPath and WK.FramedIcon(row, UI.ClassIconPath(class.group), 20)
        row.label = Text(row, "ROW", COLOR.text, L["NAV_" .. class.group:upper()])
        if classIcon then
            classIcon:SetPoint("LEFT", bg, "LEFT", 12, 0)
            row.label:SetPoint("LEFT", classIcon, "RIGHT", 12, 0)
            row.classIcon = classIcon
        else
            row.label:SetPoint("LEFT", bg, "LEFT", 12, 0)
        end
        -- Calm inline metadata (no 9 px bordered badge box); keeps row.youBadge.shown semantics intact.
        local youBadge = CreateFrame("Frame", nil, row)
        youBadge:SetSize(72, 16)
        youBadge:SetPoint("LEFT", row.label, "RIGHT", 8, 0)
        youBadge.label = Text(youBadge, "META", color, "· " .. (L.GUIDE_YOUR_CLASS or "Your class"))
        youBadge.label:SetPoint("LEFT", youBadge, "LEFT", 0, 0)
        youBadge.label:SetJustifyH("LEFT")
        youBadge.label:SetJustifyV("MIDDLE")
        youBadge:Hide()
        row.youBadge = youBadge
        local mark = CreateFrame("Frame", nil, row)
        mark:SetSize(16, 16)
        mark:SetPoint("RIGHT", bg, "RIGHT", -10, 0)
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
        row.meta = Body(row, "HINT", COLOR.dim, specNames)
        row.meta:SetWordWrap(false)
        row.meta:SetJustifyH("RIGHT")
        row.meta:SetPoint("RIGHT", mark, "LEFT", -10, 0)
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
                UI.Action(mark, open and "minus" or "plus", "only", 16)
            end
            UI.ControlTint(mark, (open or hover) and COLOR.menuOn or COLOR.dim)
            Paint(bg, COLOR.raised, (open or hover) and 0.55 or 0)
            Paint(tint, color, mine and ((open or hover) and 0.10 or 0.05) or (open and 0.04 or 0))
            Tint(row.label, (open or hover or mine) and color or COLOR.text)
        end
        row:SetScript("OnEnter", function() Style(true) end)
        row:SetScript("OnLeave", function() Style(false) end)
        local entry
        row:SetScript("OnClick", function()
            if selected == class then
                -- Clear orphaned waiting flags on collapse so /hc check never reports stale waiting scenes.
                for _, s in ipairs(class.specs) do s.waiting = nil end
                selected = nil
            else
                if selected then for _, s in ipairs(selected.specs) do s.waiting = nil end end
                selected = class
                OpenScenes(class)
            end
            page:Relayout()
            -- Keep the chosen class and its first example together, even
            -- when opening the last class below a previously expanded one.
            page.scroll = selected and math.max(0, (entry.y or 0) - 16) or 0
            page.viewport:Fit()
        end)
        class.color = color
        Place(page, row, 48, function()
            local mine = own == class.group
            youBadge:SetShown(mine)
            if mine then FitBadge(youBadge, 44) end
            local used = 44 + UI.TextWidth(row.label) + (mine and 8 + youBadge:GetWidth() or 0) + 52
            row.meta:SetText(specNames)
            if UI.TextWidth(row.meta) + used > GUIDE_TEXT_W then row.meta:SetText(metaText) end
            Style(false)
            return true
        end)
        entry = page.items[#page.items]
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
            block.name = Text(block, "ROW", COLOR.text, spec.name)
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
            block.description = Body(block, "HINT", COLOR.dim, spec.text)
            block.description:SetJustifyH("LEFT")
            block.description:SetJustifyV("TOP")
            block.description:SetSpacing(4)
            block.description:SetWordWrap(true)
            block.description:SetPoint("TOPLEFT", block, "TOPLEFT", inset, -28)
            -- Under the words, an open recessed scene strip (no 4-sided box or IN COMBAT kicker).
            if spec.scene then
                local box = CreateFrame("Frame", nil, block)
                box:SetSize(SCENE_BOX_W, SCENE_H)
                box:SetClipsChildren(true)
                Fill(box, "BACKGROUND", COLOR.inset):SetAllPoints()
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
        local function MeasureDetails()
            -- In fours: the shared words 12 down, a spec 16 under the one before, its scene 12 under
            -- its words.
            local hTotal = 0
            if shared then
                hTotal = 4 * math.ceil((WK.TextHeight(shared, SCENE_BOX_W, WIN.HINT) + 16) / 4)
            end
            local first
            if class.group == own and activePage then
                for i, b in ipairs(blocks) do
                    if (guidePages[b.spec.key] or b.spec.key) == activePage then first = i; break end
                end
            end
            for i = 1, #blocks do
                local index = i
                if first and i <= first then index = i == 1 and first or i - 1 end
                local b = blocks[index]
                local block, spec = b.frame, b.spec
                if spec.activeBadge then
                    spec.activeBadge:SetShown(i == 1 and first ~= nil)
                    if i == 1 and first then FitBadge(spec.activeBadge, 46) end
                end
                block:ClearAllPoints()
                block:SetPoint("TOPLEFT", details, "TOPLEFT", 16, -hTotal - 12)
                block:SetPoint("TOPRIGHT", details, "TOPRIGHT", -16, -hTotal - 12)
                local h = 4 * math.ceil((28 + WK.TextHeight(block.description, b.width, WIN.HINT + 2)) / 4)
                if spec.box then
                    local sceneH = (spec.built and PlainNum(spec.sceneH)) and spec.sceneH or SCENE_H
                    spec.box:ClearAllPoints()
                    spec.box:SetPoint("TOPLEFT", block, "TOPLEFT", 0, -(h + 12))
                    spec.box:SetHeight(sceneH)
                    h = h + 12 + sceneH
                end
                block:SetHeight(h)
                hTotal = hTotal + h + 16
            end
            details:SetHeight(hTotal)
            return hTotal
        end
        Place(page, details, MeasureDetails(), function() return selected == class end)
        detailLayouts[#detailLayouts + 1] = { row = entry, group = class.group, title = row.label:GetText(),
            item = page.items[#page.items], measure = MeasureDetails }
    end
    function page:Relayout()
        activePage = selected and WK.PlayerPage()
        for _, dl in ipairs(detailLayouts) do dl.item.height = dl.measure() end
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
    end
    function page:Reset()
        if selected then for _, s in ipairs(selected.specs) do s.waiting = nil end end
        selected = nil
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
        Tint(e.label, on and COLOR.text or e.off and COLOR.muted or COLOR.navText)
        UI.Control(e, e.icon, WIN.NAV_ICON, WIN.NAV_X, e.active and COLOR.text or COLOR.muted)
        Paint(e.lift, COLOR.raised, e.active and 1 or e.hovered and 0.5 or 0)
        e.mark:SetShown(e.active)
    end
    local function Entry(key, name, icon, onClick, def)
        local e = CreateFrame("Button", nil, bar)
        e.key, e.icon, e.def, e.active, e.hovered, e.off = key, icon, def or false, false, false, false
        e.lift = Fill(e, "BACKGROUND", COLOR.raised, 0)
        e.lift:SetAllPoints()
        e.mark = Fill(e, "ARTWORK", COLOR.accent)
        e.mark:SetWidth(WK.BarWidth(bar))
        e.mark:SetPoint("TOPLEFT")
        e.mark:SetPoint("BOTTOMLEFT")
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
        Entry(def.key, "", def.icon, function()
            local index = ns.Modules.Destination(def)
            local sg = index and WIN.SUB_OF[PAGES[index].key]
            Open(sg and sg.key, index)
        end, def)
    end
    for id, name in ipairs(ns.Modules.groups) do bar.captions[id] = Text(bar, "SECTION", COLOR.dim, ns.Upper(name)) end
    local foot = { Entry("layout", L.V1_LAYOUT, "layout", function() Open("layout", WK.IndexOf("scale")) end),
        Entry("sounds", L.MOD_AREA_SOUNDS, "sound", function() onPick((WK.IndexOf("sounds"))) end),
        Entry("log", L.TAB_LOG, "scroll", function() onPick((WK.IndexOf("log"))) end) }
    local rule = Fill(bar, "ARTWORK", COLOR.line)
    rule:SetHeight(winCtx.PX)
    winCtx.scaleTracked.h[#winCtx.scaleTracked.h + 1] = rule

    function bar:Relayout()
        local y = 4
        local function Put(e)
            e:SetHeight(WIN.NAV_ROW_H)
            e:ClearAllPoints()
            e:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -y)
            e:SetPoint("TOPRIGHT", self, "TOPRIGHT", -1, -y)
            Style(e)
            y = y + WIN.NAV_ROW_H
        end
        for id, caption in ipairs(self.captions) do
            local any = false
            for _, def in ipairs(ns.Modules.list) do
                local e = self.entries[def.key]
                if def.group == id then
                    local shown = ns.Modules.Available(def)
                    e:SetShown(shown)
                    if shown then
                        if not any then
                            any = true
                            if id > 1 then y = y + WIN.NAV_GAP end
                            caption:ClearAllPoints()
                            caption:SetPoint("TOPLEFT", self, "TOPLEFT", WIN.NAV_X, -y - 7)
                            y = y + WIN.NAV_CAPTION_H
                        end
                        local on, paused = ns.Modules.On(def), ns.Modules.Pause(def) ~= nil
                        e.off = not on or paused
                        e.label:SetText(ns.Modules.Name(def))
                        e.state:SetText(not on and L.MOD_OFF or paused and L.MOD_PAUSED or "")
                        -- A long name keeps its room: dimmed it stands anyway, and its tooltip says why.
                        local room = WIN.NAV_W - WIN.NAV_TEXT_X - 14 - 8 - UI.TextWidth(e.label)
                        e.state:SetShown(UI.TextWidth(e.state) <= room)
                        Put(e)
                    end
                end
            end
            caption:SetShown(any)
        end
        y = WIN.H - WIN.HEADER_H - 4 * WIN.NAV_ROW_H - 10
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
        local key = def and def.key or sg and sg.key or page and page.key or "guide"
        for _, e in pairs(self.entries) do e.active = e.key == key; Style(e) end
    end

    local guide
    function bar.OpenGuide()
        WK.EndExample()
        if winCtx.disarmReset then winCtx.disarmReset() end
        local srch = rawget(parent, "search")
        if srch and srch.Clear then srch.Clear(false) end
        CloseList()
        if not guide then guide = BuildClassGuide(parent); winCtx.guideView = guide end
        winCtx.pages[winCtx.shownPage]:SetShown(false)
        winCtx.stage:Hide()
        winCtx.pageHead:ShowPage({ key = "guide", group = "all", name = ns.ClassGuide.title })
        bar:Mark(0)
        guide:Reset()
        guide:SetShown(true)
    end
    function bar:CloseGuide()
        if guide and guide:IsShown() then guide:SetShown(false) end
    end
    foot[4] = Entry("guide", ns.ClassGuide.title, "book", function()
        if guide and guide:IsShown() then onPick(winCtx.shownPage) else bar.OpenGuide() end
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
        ns.db.layoutBackup, ns.db.layoutV3 = nil, true
    end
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
    if ns.RefreshBodyFonts then ns.RefreshBodyFonts() end
    ns.OptionsChanged(true)
end

-- A text across the page, left-aligned and wrapped, in a frame of its own height. left: where it begins.
local function Words(page, size, color, text, height, left)
    local f = CreateFrame("Frame", nil, page)
    f:SetHeight(height)
    f.wordRole, f.wordLeft = size, left or 8
    f.text = Body(f, size, color, text)
    f.text:SetPoint("TOPLEFT", f, "TOPLEFT", f.wordLeft, -2)
    f.text:SetJustifyH("LEFT")
    f.text:SetWordWrap(true)
    return f
end

-- The combat log on its own page. The HIVE log is the only way (Events.lua writes it at logout):
-- what it does in a few fixed words, its details in their tip. Under
-- them, only while Events.lua says the HIVE lines are not read, what is missing and what to do; it
-- is read anew as the window comes up, as this page opens and once a fight is over (BuildWindow),
-- never by an event registered for it. Then the extra lines, each with its own switch (the
-- shield line a paladin's), and a reload offered while a change waits for one (never
-- in a fight). The two say different things and can stand together, one under the other. A page of
-- its own: on Messages the window grew past a small screen.
local LOG_LINES = {
    { "logSwingMisses", "LOG_SWING_MISSES" }, { "logSpellMisses", "LOG_SPELL_MISSES" },
    { "logExtraAttacks", "LOG_EXTRA_ATTACKS" }, { "logShieldHits", "LOG_SHIELD_HITS", Paladin },
}
local function CombatLogRows(page)
    local status = Words(page, "ROW", COLOR.text, "", WIN.LOG_STATUS_H, 20)
    -- A thin mark beside the words: ember when something blocks numbers, calm blue for MSBT.
    status.mark = Fill(status, "ARTWORK", COLOR.accent)
    status.mark:SetWidth(2)
    status.mark:SetPoint("TOPLEFT", status.text, "TOPLEFT", -10, 0)
    status.mark:SetPoint("BOTTOMLEFT", status.text, "BOTTOMLEFT", -10, 0)
    status.key, status.ok = false, false
    function status:Refresh()
        local key, active = WK.LogStatus()
        self.key, self.ok = key or false, active == true
        local msgKey = self.key and WK.LOG_STATUS[self.key] or nil
        if (self.key == "filter" or self.key == "unsupported") and ns.LogFilterRepairable then
            local okR, rep, kind = pcall(ns.LogFilterRepairable)
            if okR and rep == true then
                msgKey = kind == "renamed" and "LOG_STATUS_REPAIR_RENAMED"
                    or (kind == "verbose" and "LOG_STATUS_REPAIR_VERBOSE" or "LOG_STATUS_REPAIR_CHANGED")
            elseif self.key == "unsupported" and ns.LogStep then
                local okS, step = pcall(ns.LogStep)
                if okS and step == "verbose" then msgKey = "LOG_STATUS_VERBOSE" end
            end
        end
        self.text:SetText(msgKey and L[msgKey] or "")
        Paint(self.mark, (self.key == "msbt" or self.key == "nsctr") and COLOR.info or COLOR.accent)
    end
    widgets[#widgets + 1] = status
    page.logStatus = status
    Place(page, status, WIN.LOG_STATUS_H, function() return status.key ~= false end)

    local repairRow = Row(page, L.LOG_REPAIR_ROW, L.LOG_REPAIR_TIP, nil, function()
        if InCombatLockdown() or not ns.LogFilterRepairable then return false end
        local ok, rep = pcall(ns.LogFilterRepairable)
        return ok and rep == true
    end)
    repairRow.button = Button(repairRow, L.LOG_HINT_REPAIR_BTN, 160, true, function()
        if InCombatLockdown() or not ns.RequestLogFilterRepair then return end
        ns.RequestLogFilterRepair()
    end)
    repairRow.button:SetPoint("RIGHT", repairRow, "RIGHT", -8, 0)
    repairRow.label:SetPoint("RIGHT", repairRow.button, "LEFT", -12, 0)
    repairRow.label:SetJustifyH("LEFT")
    repairRow.control = repairRow.button
    page.logRepair = repairRow

    local okRow = Words(page, "ROW", COLOR.text, L.LOG_STATUS_OK, 28, 20)
    okRow.mark = Fill(okRow, "ARTWORK", COLOR.ok)
    okRow.mark:SetWidth(2)
    okRow.mark:SetPoint("TOPLEFT", okRow.text, "TOPLEFT", -10, 0)
    okRow.mark:SetPoint("BOTTOMLEFT", okRow.text, "BOTTOMLEFT", -10, 0)
    page.logOk = okRow
    Place(page, okRow, 28, function() return status.ok == true end)
    opened[page] = function()
        status:Refresh()
        Relayout(page)
    end

    Section(page, L.SEC_LOG_LINES, nil, nil, "INV_Misc_Note_01")
    for _, line in ipairs(LOG_LINES) do
        ToggleRow(page, line[1], L[line[2]], L[line[2] .. "_TIP"], L[line[2] .. "_HINT"], line[3])
    end
    local reloadRow = Row(page, L.LOG_RELOAD, L.LOG_TIP, nil, function()
        return WK.LogPending() and not InCombatLockdown()
    end)
    reloadRow.button = Button(reloadRow, L.LOGCOLORS_RELOAD, 132, true, function()
        if InCombatLockdown() or not ReloadUI then return end
        ReloadUI()
    end)
    reloadRow.button:SetPoint("RIGHT", reloadRow, "RIGHT", -8, 0)
    reloadRow.control = reloadRow.button
    page.logReload = reloadRow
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
    else
        f.wayIn = Text(foot, "META", COLOR.muted, ns.VERSION .. " · /hc")
        f.wayIn:SetPoint("LEFT")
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
        winCtx.phase = key
        if ns.Preview(key) == false then
            ns.Print(key == "before" and L.V1_BEFORE_EMPTY or key == "after" and L.V1_AFTER_EMPTY or L.V1_NO_PREVIEW)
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
    f.intro = GhostButton(foot, L.INTRO_BUTTON, 72, function()
        if ns.Intro and ns.Intro.Show then ns.Intro.Show() end
    end)
    f.intro:SetPoint("RIGHT", test, "LEFT", -8, 0)
    -- Back to the defaults takes two clicks: the first only arms the button, for a few seconds.
    local reset = GhostButton(foot, L.RESET, WIN.RESET_W, nil, L.RESET_TIP)
    reset:SetPoint("RIGHT", f.intro, "LEFT", -4, 0)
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
        listed = {}
        fought, waited = false, 0
        -- The running text in the font that stands now (a chosen font may come only after the window was built).
        if ns.RefreshBodyFonts then ns.RefreshBodyFonts() end
        if winCtx.list and not winCtx.list:IsShown() then ClearListKeys() end
        RestoreKeybindCapture()
        local cls, active = PlayerClass(), WK.ForClass(true)
        if cls ~= winCtx.lastClass or winCtx.lastActive ~= active then
            winCtx.lastClass, winCtx.lastActive = cls, active
            WIN.LAST_SUB.class = nil
            for _, page in ipairs(winCtx.pages) do Relayout(page) end
            OpenPage((WK.FirstPage()))
        end
        ns.OptionsChanged()
    end)
    f:SetScript("OnUpdate", function(_, elapsed)
        waited = waited + (tonumber(elapsed) or 0)
        if waited < WIN.AFTER_FIGHT then return end
        waited = 0
        local fighting = CombatLocked()
        if fighting and kbState.stop then StopKeybindCapture() end
        if fought and not fighting then
            if winCtx.list and not winCtx.list:IsShown() then ClearListKeys() end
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
local function BuildSoundsPage(sounds)
    PickerRow(sounds, "soundChannel", L.SOUND_CHANNEL, L.SOUND_CHANNEL_TIP, function()
        local channels = {}
        for n, key in ipairs(ns.SOUND_CHANNELS) do
            local game = _G[CHANNEL_NAMES[key]]
            local label = (type(game) == "string" and game ~= "") and game or L["CHANNEL_" .. key:upper()]
            channels[n] = { key = key, label = label }
        end
        return channels
    end)
    Section(sounds, L.SEC_EXTRA, WK.Melee, nil, "INV_Misc_Bell_01")
    SoundRow(sounds, "sndWindfury", L.SND_WINDFURY, L.SND_WINDFURY_TIP, WK.Melee)
    SoundRow(sounds, "sndHoJ", L.SND_HOJ, L.SND_HOJ_TIP, WK.Melee)
    SoundRow(sounds, "sndExtraAttack", L.XA_SND, L.XA_SND_TIP, WK.Melee)
    -- The pull light's (PullLight.lua): a pull on red, every class that shows the light.
    if ns.PullLight and L.SND_PULL then
        Section(sounds, L.SEC_PULL_SOUND, nil, nil, "INV_Misc_Lantern_01")
        SoundRow(sounds, "sndPull", L.SND_PULL, L.SND_PULL_TIP)
    end
    if ns.RealLoot and L.SND_REAL_LOOT then
        Section(sounds, L.SEC_REAL_SOUND, nil, nil, "INV_Misc_Coin_16")
        SoundRow(sounds, "sndRealLoot", L.SND_REAL_LOOT, L.SND_REAL_LOOT_TIP)
    end
    if ns.PullOpener and L.PO_SND then
        local opener = function() return ns.PullOpener.Supported() == true end
        Section(sounds, L.PO_SND_SEC, opener)
        SoundRow(sounds, "sndPullOpener", L.PO_SND, L.PO_SND_TIP, opener)
    end
    local paladin, shaman = ClassColor("paladin"), ClassColor("shaman")
    Section(sounds, L.SND_SEC_SEALS or L.SEC_SEALS, Paladin, paladin, "Spell_Holy_AuraOfLight")
    SoundRow(sounds, "sndSeal1", L.SND_SEAL1, nil, Paladin)
    SoundRow(sounds, "sndSeal2", L.SND_SEAL2, nil, Paladin)
    SoundRow(sounds, "sndSeal3", L.SND_SEAL3, nil, Paladin)
    Section(sounds, L.SND_SEC_TWIST or L.SEC_TWIST, Paladin, paladin, 20154)
    SoundRow(sounds, "sndTwist", L.SND_TWIST, L.SND_TWIST_TIP, Paladin)
    SoundRow(sounds, "sndHammer", L.SND_HAMMER, L.SND_HAMMER_TIP, Paladin)
    Section(sounds, L.SND_SEC_SHAMAN or L.SEC_SHAMAN, Shaman, shaman, "Spell_Nature_LightningShield")
    SoundRow(sounds, "sndTotem", L.SND_TOTEM, L.SND_TOTEM_TIP, Shaman)
    SoundRow(sounds, "sndImbue", L.SND_IMBUE, L.SND_IMBUE_TIP, Shaman)
    -- The spec features' sounds (Specs.lua, S.SoundRow), each under a section of its class, in its colour.
    local section, group
    for _, sound in ipairs(ns.Specs and ns.Specs.sounds or {}) do if not sound.placed then
        local token = (sound.group or ""):upper()
        local visible
        if token ~= "" and token ~= "ALL" then
            visible = token == "PALADIN" and Paladin or (token == "SHAMAN" and Shaman) or ClassIs(token)
        end
        if sound.section ~= section or sound.group ~= group then
            section, group = sound.section, sound.group
            local icon = sound.icon or (UI.CLASS_ICON and UI.CLASS_ICON[token]) or "INV_Misc_Bell_01"
            Section(sounds, L[section] or section, visible, (token ~= "" and token ~= "ALL") and ClassColor(sound.group) or nil, icon)
        end
        SoundRow(sounds, sound.key, L[sound.label] or sound.label, L[sound.tip] or sound.tip, visible)
    end end
end

local function TwistEnabled() return ns.TwistOn and ns.TwistOn() or (ns.db ~= nil and ns.db.twist == true) end
local function OtherPaladinTiles() return ProtTiles() or HolyPaladinTile() or RetShockTile() end
local function TwistOff() return Paladin() and ns.db ~= nil and not TwistEnabled() and not OtherPaladinTiles() end
local function SealChipOff()
    if ns.SealChipOn then return not ns.SealChipOn() end
    return not (ns.db and TwistEnabled() and ns.db.sealChip)
end
local function BuildLookPage(look)
    Section(look, L.SEC_TILE, nil, nil, "INV_Misc_Gem_Variety_02")
    SegmentRow(look, "tileLayout", L.TILE_LAYOUT, L.TILE_LAYOUT_TIP, 168,
        { { "card", L.TILE_LAYOUT_CARD }, { "row", L.TILE_LAYOUT_ROW } })
    -- The tiles are built once, as the addon loads: another layout stands after a reload.
    local again = Row(look, L.LOG_RELOAD, L.TILE_LAYOUT_TIP, nil, function()
        return ns.db ~= nil and (ns.db.tileLayout == "row") ~= ns.tileRow and not InCombatLockdown()
    end)
    again.button = Button(again, L.LOGCOLORS_RELOAD, 132, true, function()
        if InCombatLockdown() or not ReloadUI then return end
        ReloadUI()
    end)
    again.button:SetPoint("RIGHT", again, "RIGHT", -8, 0)
    again.control, look.tileReload = again.button, again
    ToggleRow(look, "softMotion", L.V1_MOTION, L.V1_MOTION_TIP, L.V1_MOTION_HINT)
    Section(look, L.SEC_HIGHLIGHT, nil, nil, "Spell_Holy_AuraOfLight")
    PickerRow(look, "twistGlow", L.GLOW, L.GLOW_TIP, function()
        local kinds = {}
        -- Workaround for wowlua-ls 1.0.0 scope bug inside chained PickerRow(...).dimBy
        ---@diagnostic disable-next-line: undefined-global
        for n, kind in ipairs(ns.Twist.GLOWS) do kinds[n] = { key = kind, label = L["GLOW_" .. kind:upper()] } end
        return kinds
    end).dimBy = TwistOff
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
    look.items[#look.items].visible = Paladin
end

-- The spec features' pages (Specs.lua, S.Page): built here, apart from BuildWindow, which is near Lua
-- 5.1's upvalue limit. Each page builds its rows with the window's own pieces (SpecKit).
local SpecKit
local function BuildSpecPages(built)
    for i, page in ipairs(built) do
        local spec = PAGES[i].spec
        if spec and spec.build then
            if spec.segW then rawset(page, "segW", spec.segW) end
            local ok, err = pcall(spec.build, page, SpecKit)
            if not ok then
                ns.lastError = "options " .. tostring(spec.key) .. ": " .. tostring(err)
                ns.NoteError("options", err)
            end
        end
    end
end

-- "Needs <Talent>": a row whose feature hangs on a talent the player has not learned stays, dimmed,
-- and says which. Each argument a talent key of Specs.lua, or a list of which any will
-- do. A talent not readable (nil) counts as missing, as everywhere.
local function Needs(row, ...)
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
                if not have then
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
    widgets[#widgets + 1] = widget
    return row
end

-- A row that captures and displays a WoW keybinding (for Bindings.xml actions such as CLICK Frame:LeftButton).
local MODIFIER_KEYS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true, UNKNOWN = true }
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
        if b.EnableKeyboard then pcall(b.EnableKeyboard, b, false) end
        if b.SetPropagateKeyboardInput then
            if fromKey == true and ns.After then
                -- Defer propagation restore by one frame so ESC or the bound key stays consumed in OnKeyDown.
                ns.After(0, function()
                    if not capturing and not CombatLocked() then pcall(b.SetPropagateKeyboardInput, b, true) end
                end)
            else
                pcall(b.SetPropagateKeyboardInput, b, true)
            end
        end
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
            self.label:SetText(confirmKey and (L.HUNTER_KEY_IN_USE or "In use — press again")
                or (L.HUNTER_PRESS_KEY or "Press a key..."))
            self:SetPrimary(true, confirmKey ~= nil)
            return
        end
        local text = BindingLabel(binding)
        self.restColor = text and COLOR.text or COLOR.dim
        self.label:SetText(text or L.HUNTER_UNBOUND or "Not bound")
        self:SetPrimary(false)
    end
    b:SetScript("OnClick", function(_, button)
        if capturing then StopCapture(); return end
        if CombatLocked() then ns.Print(L.IN_COMBAT); return end
        if button == "RightButton" then
            ApplyBinding(nil)
            return
        end
        if kbState.stop then kbState.stop() end
        -- Check SetPropagateKeyboardInput before enabling keyboard capture so a restricted client can never trap input.
        if b.SetPropagateKeyboardInput then
            local okProp = pcall(b.SetPropagateKeyboardInput, b, false)
            if not okProp then return end
        end
        capturing, confirmKey = true, nil
        kbState.stop = StopCapture
        if b.EnableKeyboard then pcall(b.EnableKeyboard, b, true) end
        b:Refresh()
    end)
    b:SetScript("OnKeyDown", function(_, key)
        if not capturing then return end
        if CombatLocked() then StopCapture(); ns.Print(L.IN_COMBAT); return end
        if key == "ESCAPE" then StopCapture(true); return end
        if MODIFIER_KEYS[key] then return end
        local prefix = ""
        if type(_G.IsControlKeyDown) == "function" and _G.IsControlKeyDown() then prefix = prefix .. "CTRL-" end
        if type(_G.IsAltKeyDown) == "function" and _G.IsAltKeyDown() then prefix = prefix .. "ALT-" end
        if type(_G.IsShiftKeyDown) == "function" and _G.IsShiftKeyDown() then prefix = prefix .. "SHIFT-" end
        local combo = prefix .. key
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
    end)
    b:SetScript("OnHide", function() StopCapture(false) end)
    b:Refresh()
    widgets[#widgets + 1] = b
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
    bar.bg = Fill(bar, "BACKGROUND", COLOR.raised, 0.45)
    bar.bg:SetAllPoints()
    bar.rim = Border(bar, COLOR.line, winCtx.PX, "BORDER", 0.9)

    local lbl = Body(bar, "HINT", COLOR.dim, opts.prompt or "")
    lbl:SetPoint("LEFT", bar, "LEFT", 10, 0)
    lbl:SetJustifyH("LEFT")
    if lbl.SetWordWrap then lbl:SetWordWrap(false) end

    local idEdit = UI.EditBox(bar)
    idEdit:SetSize(opts.inputWidth or 88, WIN.BTN_H)
    idEdit:SetAutoFocus(false)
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
    idEdit:SetScript("OnEditFocusGained", function(self) PaintBorder(self.rim, COLOR.menuMark, 1) end)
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

SpecKit = {
    -- Shared by a class's every spec page ("<Topic> · all specs"): the paladin's Holy spells, the shaman's totems,
    -- weapon and shield (Reminders.lua, Enhancement.lua's shield and re-drop words; each for every shaman spec).
    PaladinCues = function(page)
        Section(page, L.PALADIN_CUES_SEC or L.PALADIN_CUES, nil, nil, 24275)
        ToggleRow(page, "holyCues", L.V1_HOLY, L.V1_HOLY_TIP)
        ToggleRow(page, "hammer", L.HAMMER, L.HAMMER_TIP).dimBy = "holyCues"
        ToggleRow(page, "exorcism", L.EXORCISM, L.EXORCISM_TIP).dimBy = "holyCues"
        ToggleRow(page, "holyWrath", L.HOLY_WRATH, L.HOLY_WRATH_TIP).dimBy = "holyCues"
        local hintRow = ToggleRow(page, "combatHint", L.COMBAT_HINT, L.COMBAT_HINT_TIP, L.COMBAT_HINT_HINT)
        hintRow.dimBy = "combatWarnings"
    end,
    ShamanCues = function(page)
        Section(page, L.SEC_SHAMAN_SHARED, nil, nil, 8512)
        ToggleRow(page, "totemHint", L.TOTEM_HINT, L.TOTEM_HINT_TIP, L.TOTEM_HINT_HINT)
        ToggleRow(page, "totemRedrop", L.REDROP_OPT, L.ENH_REDROP_TIP).dimBy = "totemHint"
        ToggleRow(page, "totemCoverage", L.COVERAGE, L.COVERAGE_TIP, L.COVERAGE_HINT)
        SpecKit.SegmentRow(page, "coverStyle", L.COVER_STYLE, L.COVER_STYLE_TIP, 180,
            { { "card", L.COVER_STYLE_CARD }, { "compact", L.COVER_STYLE_COMPACT } }).dimBy = "totemCoverage"
        ToggleRow(page, "totemCoverSelf", L.COVER_SELF_OPT, L.COVER_SELF_TIP, L.COVER_SELF_HINT).dimBy = "totemCoverage"
        ToggleRow(page, "imbueHint", L.IMBUE_HINT, L.IMBUE_HINT_TIP, L.IMBUE_HINT_HINT)
        ToggleRow(page, "imbueSoon", L.IMBUE_SOON_OPT, L.IMBUE_SOON_TIP, L.IMBUE_SOON_HINT)
        if L.ENH_SHIELD then
            SpecKit.SegmentRow(page, "shamanShield", L.ENH_SHIELD, L.ENH_SHIELD_TIP, 260, { { "auto", L.RANGE_AUTO },
                { "water", L.ENH_SHIELD_WATER }, { "lightning", L.ENH_SHIELD_LIGHTNING }, { "off", L.RANGE_OFF } })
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
    Section = Section, Heading = function(page, title, icon) return Section(page, title, nil, nil, icon) end, Row = Row,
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
local function OrderRow(page, def)
    local S = ns.Specs
    local vis = def.class and ClassIs(def.class) or nil
    local label = L[def.labelKey] or def.labelKey or def.key
    local row = Row(page, label, L.TILE_ORDER_TIP, L.TILE_ORDER_HINT, vis, 68)
    row.orderRow = true
    local byKey = {}
    for _, item in ipairs(def.items) do byKey[item.key] = item end

    local resetBtn = Button(row, L.TILE_ORDER_RESET, 56, false, function()
        S.ResetTileOrder(def.key)
        if row.Refresh then row:Refresh() end
        if ns.RefreshOptions then ns.RefreshOptions() end
    end, L.TILE_ORDER_TIP)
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
        inner:SetColorTexture(COLOR.raised[1], COLOR.raised[2], COLOR.raised[3], 1)

        local idx = i
        local leftBtn = Button(chip, "<", 20, false, function()
            if idx > 1 then
                S.SwapTileOrder(def.key, def.default, idx, idx - 1)
                if row.Refresh then row:Refresh() end
                if ns.RefreshOptions then ns.RefreshOptions() end
            end
        end)
        leftBtn:SetPoint("LEFT", chip, "LEFT", 2, 0)

        local icon = chip:CreateTexture(nil, "OVERLAY")
        icon:SetSize(16, 16)
        icon:SetPoint("LEFT", leftBtn, "RIGHT", 4, 0)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

        local name = Text(chip, "META", COLOR.text)
        name:SetPoint("LEFT", icon, "RIGHT", 4, 0)
        name:SetJustifyH("LEFT")

        local rightBtn = Button(chip, ">", 20, false, function()
            if idx < n then
                S.SwapTileOrder(def.key, def.default, idx, idx + 1)
                if row.Refresh then row:Refresh() end
                if ns.RefreshOptions then ns.RefreshOptions() end
            end
        end)
        rightBtn:SetPoint("RIGHT", chip, "RIGHT", -2, 0)

        WK.Compact(leftBtn, 20, 28, true)
        WK.Compact(rightBtn, 20, 28, true)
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
            if tex then
                chip.icon:SetTexture(tex)
                chip.icon:Show()
                chip.name:ClearAllPoints()
                chip.name:SetPoint("LEFT", chip.icon, "RIGHT", 4, 0)
            else
                chip.icon:Hide()
                chip.name:ClearAllPoints()
                chip.name:SetPoint("LEFT", chip.leftBtn, "RIGHT", 4, 0)
            end
            local isDE = _G.GetLocale and _G.GetLocale() == "deDE"
            chip.name:SetPoint("RIGHT", chip.rightBtn, "LEFT", -3, 0)
            chip.name:SetWordWrap(false)
            chip.name:SetText((isDE and item.de) or item.label or key)
            -- A name a little too wide for a chip of four ("Reserves" in 69): one size down (never under 12).
            WK.Font(chip.name, "META")
            local nw = UI.TextWidth and UI.TextWidth(chip.name) or 0
            if ns.Plain(nw) and type(nw) == "number" and nw > cw - (tex and 71 or 51) then
                ns.SetBodyFont(chip.name, WIN.MIN, "")
            end
            chip.leftBtn:SetAlpha(i > 1 and 1 or 0.3)
            chip.rightBtn:SetAlpha(i < n and 1 or 0.3)
        end
        local custom = ns.db and type(ns.db.tileOrder) == "table" and ns.db.tileOrder[def.key] ~= nil
        resetBtn:SetAlpha(custom and 1 or 0.45)
    end
    row.orderKey, row.chips, row.resetBtn = def.key, chips, resetBtn
    row:Refresh()
    widgets[#widgets + 1] = row
    return row
end

function WK.BuildMisses(page)
    -- With one kind alone the page's own switch is its switch. A kind turned off before keeps its row.
    local function Both(key, there)
        return function()
            if not there() then return false end
            local tanks = Paladin() or ClassIs("WARRIOR")() or ClassIs("DRUID")()
            return ns.Interrupts and ns.Interrupts.Supported() and tanks or ns.db ~= nil and ns.db[key] == false
        end
    end
    if ns.Interrupts then
        ToggleRow(page, "interruptCard", L.INT_CARD, L.INT_CARD_TIP, L.INT_CARD_HINT,
            Both("interruptCard", ns.Interrupts.Supported))
    end
    Needs(ToggleRow(page, "protTauntCard", L.PROT_CARD, L.PROT_CARD_TIP, nil, Both("protTauntCard", Paladin)), "holyShield")
    ToggleRow(page, "warriorTauntCard", L.TANK_TAUNT_CARD, L.TANK_TAUNT_CARD_TIP, nil, ClassIs("WARRIOR"))
    ToggleRow(page, "bearGrowlCard", L.TANK_GROWL_CARD, L.TANK_GROWL_CARD_TIP, nil, ClassIs("DRUID"))
end

local function BuildMessagesPages(messages, placement, scalePage)
    -- Messages: what is shown, and how its text looks.
    Section(messages, L.SEC_SHOWN, nil, nil, "INV_Misc_Note_01")
    -- The module's own switch stands in the page's head. This one only for who turned the cards off and kept the sounds.
    ToggleRow(messages, "enabled", L.SHOW_PROCS, L.ENABLED_TIP, nil, function() return ns.db ~= nil and ns.db.enabled == false end)
    ToggleRow(messages, "windfury", L.SHOW_WINDFURY, L.WINDFURY_TIP, nil, WK.Melee).dimBy = WindfuryRowOff
    -- (The OUT OF MELEE pill is a warning and stands with the others: Warnings & tools > Combat guard,
    -- CombatGuard.lua. The minimap button stands with what is placed: Layout & scale > Position & grid.)
    -- A test, under Windfury, which it is about: only on the author's machine (ns.DEV), never in
    -- a release.
    if ns.DEV then ToggleRow(messages, "wfLines", L.WF_LINES, L.WF_LINES_TIP).dimBy = "enabled" end
    Section(messages, L.SEC_TEXT, nil, nil, "INV_Misc_Book_09")
    FontRow(messages)
    local crits = {}
    for n, kind in ipairs(ns.CRIT_STYLES) do crits[n] = { key = kind, label = L["CRIT_" .. kind:upper()] } end
    PickerRow(messages, "critStyle", L.CRIT_STYLE, L.CRIT_STYLE_TIP, function() return crits end).dimBy = "enabled"
    SliderRow(messages, "critScale", L.CRIT_LARGER, L.CRIT_TIP, 1, 1.5, 0.05, Percent).dimBy = "enabled"
    SliderRow(messages, "hold", L.HOLD_FOR, L.HOLD_TIP, 0.5, 4, 0.1, Seconds).dimBy = function()
        return not (ns.ProcCardsOn() or ns.MissCardsOn())
    end

    -- Placement: what can be dragged and how it snaps first (what a player opens this page for), then where the
    -- messages sit at the plate, the tiles' sides and order, and the minimap button (until then the
    -- nameplate's rows led and the unlock button stood two views down).
    -- Only where there is something to put back.
    local layout = Row(placement, L.V1_APPLY_LAYOUT, L.V1_APPLY_LAYOUT_TIP, nil, function()
        return ns.CanRestoreLayout() or not ns.IsDefaultLayout()
    end)
    layout.control = Button(layout, L.V1_APPLY_LAYOUT, 156, false, function()
        if CombatLocked() then return end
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
    widgets[#widgets + 1] = layout
    Section(placement, L.SEC_UNLOCK_GRID or "Unlock grid & docking", nil, nil, "INV_Misc_Gear_01")
    SegmentRow(placement, "unlockGrid", L.UNLOCK_GRID or "Grid size", L.UNLOCK_GRID_TIP, 220,
        { { 0, L.RANGE_OFF or "Off" }, { 8, "8" }, { 16, "16" }, { 32, "32" }, { 64, "64" } })
    ToggleRow(placement, "unlockSnap", L.UNLOCK_SNAP or "Snap to grid & center", L.UNLOCK_SNAP_TIP)
    ToggleRow(placement, "unlockDock", L.UNLOCK_DOCK or "Magnetic docking", L.UNLOCK_DOCK_TIP)
    SegmentRow(placement, "unlockDockGap", L.UNLOCK_DOCK_GAP or "Dock gap", L.UNLOCK_DOCK_GAP_TIP, 168,
        { { 0, "0 px" }, { 4, "4 px" }, { 8, "8 px" } }).dimBy = function() return ns.db and ns.db.unlockDock == false end

    Section(placement, L.SEC_NAMEPLATE, nil, nil, "INV_Misc_Note_01")
    SegmentRow(placement, "pos", L.SIDE, L.POS_TIP, 216,
        { { "left", L.POS_LEFT }, { "top", L.POS_TOP }, { "right", L.POS_RIGHT } }, true)
    SliderRow(placement, "ox", L.SHIFT_X, L.SHIFT_X_TIP, -200, 200, 5, Pixels)
    SliderRow(placement, "oy", L.SHIFT_Y, L.SHIFT_Y_TIP, -200, 200, 5, Pixels)
    if ns.Plates and ns.Plates.Supported and L.PLATE_SIGNETS_SEC then
        local plateVis = ns.Plates.Supported
        Section(placement, L.PLATE_SIGNETS_SEC, plateVis, nil, "Ability_Warrior_BattleShout")
        SegmentRow(placement, "plateDockSide", L.PLATE_DOCK_SIDE, L.PLATE_DOCK_SIDE_TIP, 180,
            { { "auto", L.RANGE_AUTO }, { "left", L.POS_LEFT }, { "right", L.POS_RIGHT } }, false, nil, plateVis)
        SliderRow(placement, "plateTargetGap", L.PLATE_TARGET_GAP, L.PLATE_TARGET_GAP_TIP, 0, 80, 1, Pixels, true, nil, plateVis)
        SliderRow(placement, "plateDockGap", L.PLATE_DOCK_GAP, L.PLATE_DOCK_GAP_TIP, 0, 80, 1, Pixels, true, nil, plateVis)
    end
    if ns.MultiDot then
        local supported = ns.MultiDot.Supported
        Section(placement, L.DOTS_TITLE, supported, nil, "Spell_Shadow_AbominationExplosion")
        ToggleRow(placement, "multiDot", L.DOTS_ON, L.DOTS_ON_TIP, nil, supported).dimBy = "classDisplays"
        SliderRow(placement, "dotScale", L.DOTS_SIZE, L.DOTS_SIZE_TIP, 0.8, 1.6, 0.05, Percent, true, nil, supported).dimBy = "multiDot"
    end
    Section(placement, L.SEC_TILE_LAYOUT, nil, nil, "INV_Misc_Gem_Variety_02")
    SegmentRow(placement, "tileSideDock", L.TILE_SIDE_DOCK, L.TILE_SIDE_DOCK_TIP, 248,
        { { "balanced", L.TILE_DOCK_BALANCED }, { "left", L.POS_LEFT }, { "right", L.POS_RIGHT }, { "free", L.TILE_DOCK_FREE } })
    if ns.Specs and ns.Specs.TileOrders then
        for _, def in ipairs(ns.Specs.TileOrders) do
            OrderRow(placement, def)
        end
    end
    Section(placement, L.SEC_MINIMAP, nil, nil, "INV_Misc_Spyglass_03")
    ToggleRow(placement, "minimap", L.MINIMAP, L.MINIMAP_TIP, L.MINIMAP_HINT)

    -- Unified Sizes & Scale page: master globalScale + every HUD element's own slider.
    if scalePage then
        local function TankClass()
            local c = PlayerClass()
            return c == "WARRIOR" or c == "DRUID" or c == "PALADIN"
        end
        SegmentRow(scalePage, "largeText", L.V1_TEXT_SIZE, L.V1_TEXT_TIP, 196,
            { { false, L.V1_NORMAL }, { true, L.V1_LARGE } })
        SliderRow(scalePage, "globalScale", L.GLOBAL_SCALE or "Overall scale", L.GLOBAL_SCALE_TIP,
            0.6, 1.6, 0.05, Percent, true, L.GLOBAL_SCALE_HINT)
        Section(scalePage, L.SEC_SCALE_ELEMENTS or "Individual element sizes", nil, nil, "INV_Misc_Gem_Variety_02")
        SliderRow(scalePage, "twistScale", L.SCALE_TILES or "Class tiles", L.TILE_SIZE_TIP, 0.6, 2.0, 0.05, Percent, true, nil, HasTiles)
        SliderRow(scalePage, "scale", L.SCALE_CARDS or "Proc cards", L.SCALE_TIP, 0.5, 2.0, 0.05, Percent)
        SliderRow(scalePage, "gearProcScale", L.MOD_GEAR, L.GEAR_PROC_SCALE_TIP, 0.5, 2.0, 0.05, Percent, true)
        SliderRow(scalePage, "tankCdScale", L.TANK_CD_SCALE or "Tank cooldown timers", L.TANK_CD_SCALE_TIP, 0.5, 2.0, 0.05, Percent, true, nil, TankClass)
        SliderRow(scalePage, "warningScale", L.WARNING_SCALE or "Combat warnings & melee", L.WARNING_SCALE_TIP, 0.5, 2.0, 0.05, Percent, true)
        SliderRow(scalePage, "pullScale", L.PAGE_PULL or "Pull light", L.PULL_SIZE_TIP, 0.5, 2.0, 0.05, Percent, true)
        SliderRow(scalePage, "bannerScale", L.MOD_PRECAST, L.BANNER_SCALE_TIP, 0.5, 2.0, 0.05, Percent, true, nil,
            function() return ns.PullOpener.Supported() end)
        if ns.CombatTimer then
            SliderRow(scalePage, "combatTimerScale", L.MOD_TIMER, L.COMBAT_TIMER_SCALE_TIP, 0.5, 2.0, 0.05, Percent, true)
        end
        if ns.Consumables then
            local row = SliderRow(scalePage, "consumableScale", L.CONS_SCALE, L.CONS_SCALE_TIP, 0.5, 2.0, 0.05, Percent, true)
            function row:Refresh()
                local fitted = ns.Consumables.FittedPercent()
                self.label:SetText(fitted and (L.CONS_SCALE .. " " .. L.CONS_SCALE_FIT_TAG:format(fitted)) or L.CONS_SCALE)
            end
            widgets[#widgets + 1] = row
            function ns.Consumables.RefreshScaleLabel()
                row:Refresh()
                if scalePage:IsVisible() then Relayout(scalePage) end
            end
        end
        if ns.RaidDebuffs then
            SliderRow(scalePage, "rdBarScale", L.MOD_DEBUFF, L.RD_SCALE_TIP, 0.5, 2.0, 0.05, Percent, true)
        end
        if ns.Trinkets then
            SliderRow(scalePage, "trinketScale", L.TRK_SCALE or "Trinket Menu", L.TRK_SCALE_TIP, 0.5, 2.0, 0.05, Percent, true)
        end
        SliderRow(scalePage, "realScale", L.MOD_REAL, L.REAL_SCALE_TIP, 0.5, 2.0, 0.05, Percent, true)
        if ns.Plates and ns.Plates.Supported and L.PLATE_SIGNET_SIZE then
            SliderRow(scalePage, "plateSignetSize", L.PLATE_SIGNET_SIZE, L.PLATE_SIGNET_SIZE_TIP, 20, 36, 2, Pixels, true, nil, ns.Plates.Supported)
        end
        -- A size of a module that is off is dimmed as the module is in the sidebar.
        local owner = { twistScale = "classDisplays", scale = "procModule", gearProcScale = "gearTimers", warningScale = "combatWarnings",
            pullScale = "pullLight", bannerScale = "pullOpener", combatTimerScale = "combatTimer", consumableScale = "consumables",
            rdBarScale = "rdOn", trinketScale = "trinketMenu", realScale = "realLoot" }
        for _, item in ipairs(scalePage.items) do
            local def = ns.Modules.byKey[owner[rawget(item.frame, "setting") or ""] or ""]
            if def then item.frame.dimBy = function() return not ns.Modules.On(def) end end
        end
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
        function() return ns.TwistMode and ns.TwistMode() or "auto" end,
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
    end
    if ns.RetShock and L.RET_SHOCK_SEC then
        Section(twist, L.RET_SHOCK_SEC, nil, nil, 20473)
        SegmentRow(twist, "retShock", L.RET_SHOCK_OPT, L.RET_SHOCK_TIP, 180,
            { { "auto", L.RANGE_AUTO }, { "on", L.RANGE_ON }, { "off", L.RANGE_OFF } })
    end
    -- What stands on the bar with the tile, from left to right.
    Section(twist, L.SEC_BAR or L.SEC_ACTIVE_SEAL, nil, nil, 20154)
    ToggleRow(twist, "sealChip", L.SEAL_CHIP, L.SEAL_CHIP_TIP)
    if ns.TwistJudge then ToggleRow(twist, "twistJudge", L.TWIST_JUDGE, L.TWIST_JUDGE_TIP, L.TWIST_JUDGE_HINT).dimBy = "twist" end
    if ns.RetShock and L.RET_VENG_OPT then
        ToggleRow(twist, "retVengeance", L.RET_VENG_OPT, L.RET_VENG_TIP)
    end
    SpecKit.PaladinCues(twist)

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
            if tab[1] == pageDef.key then tabLabel = tab[2] or tabLabel; break end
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
    return (s:lower():gsub("Ä", "ae"):gsub("Ö", "oe"):gsub("Ü", "ue")
        :gsub("ä", "ae"):gsub("ö", "oe"):gsub("ü", "ue"):gsub("ß", "ss"):gsub("ẞ", "ss")
        -- U+2011 (pasted non-breaking hyphen) is input only. Highway has no glyph for it.
        :gsub("’", ""):gsub("'", ""):gsub("\226\128\145", "-"):gsub("–", "-")
        :gsub("[%s%-_!]+", " "):gsub("pre cast", "precast"):match("^%s*(.-)%s*$"))
end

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
    dotScale = "multidot size|dot timer|dot groesse|list size|skalierung",
    hunterWeave = "weave|hit|stay|back|raptor strike|raptorstoss|mongoose bite|mungobiss", hunterTrap = "trap", hunterHawk = "hawk", hunterSniper = "sniper",
    shamanShield = "no shield|no water shield", imbueHint = "no weapon imbue", imbueSoon = "imbue ends soon",
    totemHint = "no windfury totem|totem out of range", totemRedrop = "re drop totem|redrop totem",
    eleFireTotem = "no fire totem", eleFlame = "no flame", enhFlameShock = "flame shock first|shock", eleLowMana = "low mana",
    eleManaTide = "mana tide", healShaman = "mana tide|ch +50%", healPaladin = "vigil shock|fast hl|holy light",
    healDruid = "free heal|innervate", healPriest = "inner focus|pi +20%",
    warriorShieldWarn = "no shield|shield on", warriorRend = "no rend|prot rend|defensive rend", protShieldWarn = "no shield", protBlock = "spell block",
    armsRend = "no rend", armsDance = "dump rage", armsTile = "overpower|execute|bloodthrill",
    furyGoreDrinker = "gore drinker|goredrinker", furyRend = "no rend|rend weave|fury rend",
    priestTile = "hold flay|blast|death", priestDeathHpMin = "low hp", priestPain = "no pain", priestPlague = "no plague",
    wlDemoNoPet = "no pet", wlDemoBrand = "no brand", wlDestroImmo = "no immolate",
    wlAff = "wrack|bolt", wlDestro = "conflag", wlDemo = "soul fire", wlAffDots = "cor|boa|sl",
    feralTile = "shift|shred", feralMissing = "rake|rip", balanceNoMoonkin = "no moonkin", balanceTile = "starfire",
    mageArcane = "too late|missiles|hold blast|wrath", mageArcaneMode = "conserve",
    mageFire = "fb > pyro|fb pyro|pyro|fire blast", mageFrostFoF = "shatter|lance x3", mageFrost = "cone",
    mageScorch = "no scorch|missing scorch|versengen fehlt|fehlendes versengen",
    mageScorchTimer = "scorch|scorch timer|versengen|versengen timer|versengen stapel|fire vulnerability|feuerverwundbarkeit",
    enabled = "proc messages|proc meldungen|proc cards|proc karten",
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
        .. "|fist of shahram|flame wrath|eskhandars right claw|eskhandars rechte klaue|hexcalibur|quelserrar|tier 0"
        .. "|crusaders wrath|the furious storm|divine protection|natures bounty|wild heart",
    combatPotions = "spellblasting|frenzy potion|menders potion|potion of venomous blood|mighty rage|maechtige wut|free action|freie aktion"
        .. "|living action|lebhafte aktion|limited invulnerability|begrenzte unverwundbarkeit|restorative|erholungstrank"
        .. "|swiftness potion|hurtigkeit|stoneshield|steinschild|oil of immolation|oel des feuerbrandes",
    fearWard = "fear ward|furchtzauberschutz|fear protection|furchtschutz",
    trinketDamageProcs = "rotcleaver|thunderfury|buriza do kyanon|wyrmthalak|highborne|forschungstafel|darkmoon card maelstrom|mahlstrom karte"
        .. "|prism of duality|deathbringer|secarealas|yjnraathma|soulrip|riftbite|rumination|shadow oil|schattenoel"
        .. "|frost oil|frostoel|firestone|feuerstein|weapon oil|waffenoel|schmuckstueck",
    plateExecute = "execute hammer of wrath shadow word death on nameplates|hinrichten hammer des zorns schattenwort tod namensplakette",
    plateOverpower = "overpower bloodthrill on nameplates|ueberwaeltigen namensplakette",
    flameWrath = "flame wrath",
}

function WK.Aliases(page, item)
    local group = WIN.SUB_OF[page.key]
    local legacy = group and ({ layout = L.NAV_LAYOUT, warnings = L.NAV_WARNINGS, feed = L.NAV_FEED,
        helpers = L.NAV_WARNINGS })[group.key] or ""
    local key = rawget(item.row, "setting")
    if key == "scale" then return legacy .. " " .. L.SCALE .. " " .. L.PAGE_MESSAGES end
    if key == "twistScale" then return legacy .. " " .. L.TILE_SIZE .. " " .. L.PAGE_LOOK end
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

local function SearchMatches(query)
    local out = {}
    if type(query) ~= "string" or not (winCtx.pages and PAGES) then return out end
    local q = FoldText(query):match("^%s*(.-)%s*$")
    if q == "" then return out end
    local tokens = {}
    for tok in q:gmatch("%S+") do tokens[#tokens + 1] = tok end
    if #tokens == 0 then return out end
    local order, own = 0, WK.PlayerPage()
    -- Module names and familiar aliases are direct destinations, even when
    -- their settings are collapsed or excluded by the current list filter.
    for _, def in ipairs(ns.Modules.list) do
        local dest = ns.Modules.Destination(def)
        local label = ns.Modules.Name(def)
        local name, terms = FoldText(label), FoldText(def.terms)
        local matches = dest ~= nil and ns.Modules.Available(def)
        for _, tok in ipairs(tokens) do
            if not (name:find(tok, 1, true) or terms:find(tok, 1, true)) then matches = false; break end
        end
        if matches and q:sub(1, 3) ~= "no " then
            order = order + 1
            out[#out + 1] = {
                module = def, pageIndex = dest, pageKey = PAGES[dest].key, row = winCtx.nav.entries[def.key],
                label = label, breadcrumb = "", sub = ns.Modules.Status(def), tip = def.desc,
                score = name == q and 800 or 90 * #tokens + 40 + (name:find(q, 1, true) and 80 or 0) + (name:sub(1, #q) == q and 100 or 0), order = order,
            }
        end
    end
    for pageIdx, pageDef in ipairs(PAGES) do
        local page = winCtx.pages[pageIdx]
        local sItems = page and rawget(page, "searchItems")
        if sItems and PageShown(pageDef) then
            local crumb = PageBreadcrumb(pageDef)
            local crumbLow = FoldText(crumb)
            local pageNameLow = FoldText(tostring(pageDef.name or ""))
            for _, item in ipairs(sItems) do
                if not item.visible or item.visible() == true then
                    local label = type(item.label) == "string" and item.label or ""
                    local hint = type(item.hint) == "string" and item.hint or ""
                    local tip = type(item.tip) == "string" and item.tip or ""
                    local sec = type(item.section) == "string" and item.section or ""
                    local ix = IndexItem(pageDef, item)
                    local ok, score = true, 0
                    for _, tok in ipairs(tokens) do
                        if ix.name:sub(1, #tok) == tok then score = score + 100
                        elseif ix.name:find(tok, 1, true) then score = score + 75
                        elseif ix.terms:find(tok, 1, true) then score = score + 70
                        elseif ix.detail:find(tok, 1, true) then score = score + 50
                        elseif crumbLow:find(tok, 1, true) or pageNameLow:find(tok, 1, true) then score = score + 40
                        elseif ix.other:find(tok, 1, true) then score = score + 20
                        else ok = false; break end
                    end
                    -- "NO SCORCH" is one HUD cue. A stray "no" somewhere
                    -- in the tooltip of a raid debuff isn't that warning.
                    if ok and q:sub(1, 3) == "no " then
                        ok = ix.terms:find(q, 1, true) or ix.name:find(q, 1, true)
                            or ix.detail:find(q, 1, true) or ix.other:find(q, 1, true)
                    end
                    if ix.terms:find("|" .. q .. "|", 1, true) then
                        -- The same cue may have distinct switches for several specs; with no learned spec yet, prefer the default-on switch.
                        local defBoost = (own == nil and item.row and item.row.setting and ns.DEFAULTS and ns.DEFAULTS[item.row.setting] == true) and 10 or 0
                        score = score + 500 + (pageDef.key == own and 100 or 0) + defBoost
                    elseif ix.name == q then score = score + 400
                    elseif ix.name:find(q, 1, true) then score = score + 80 end
                    if ok and label ~= "" then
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
        local bar = Fill(row, "ARTWORK", COLOR.menuMark, 1)
        bar:SetWidth(3)
        bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
        bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 2)
        row._searchFlash, row._searchBar = fl, bar
    end
    row._searchSeq = (rawget(row, "_searchSeq") or 0) + 1
    local seq = row._searchSeq
    row._searchFlash:Show()
    row._searchBar:Show()
    if ns.After then
        ns.After(1.8, function()
            if rawget(row, "_searchSeq") == seq then
                if rawget(row, "_searchFlash") then row._searchFlash:Hide() end
                if rawget(row, "_searchBar") then row._searchBar:Hide() end
            end
        end)
    end
end

local function JumpToMatch(entry)
    if not (entry and entry.pageIndex and winCtx.pages and winCtx.pages[entry.pageIndex]) then return false end
    OpenPage(entry.pageIndex)
    local page = winCtx.pages[entry.pageIndex]
    if entry.module then
        FlashRow(winCtx.pageHead.power)
        return true
    end
    Relayout(page)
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

local function BuildSearch(f, header, rightAnchor)
    local wrap = CreateFrame("Frame", nil, header)
    wrap:SetSize(220, WIN.BTN_H)
    wrap:SetPoint("RIGHT", rightAnchor, "LEFT", -4, 0)
    wrap.bg = Fill(wrap, "BACKGROUND", COLOR.inset, 0.95)
    wrap.bg:SetAllPoints()
    wrap.border = Border(wrap, COLOR.line, winCtx.PX)

    local clearBtn = CreateFrame("Button", nil, wrap)
    clearBtn:SetSize(24, 24)
    clearBtn:SetPoint("RIGHT", wrap, "RIGHT", -2, 0)
    clearBtn.label = Text(clearBtn, "ROW", COLOR.dim, "×")
    clearBtn.label:SetPoint("CENTER", clearBtn, "CENTER", 0, 0)
    clearBtn.restColor = COLOR.dim
    UI.Action(clearBtn, "close", "only", 14)
    clearBtn:SetScript("OnEnter", function(self)
        Tint(self.label, COLOR.lit); UI.ControlTint(self, COLOR.lit); ShowTip(self, L.SEARCH_CLEAR_TIP, "")
    end)
    clearBtn:SetScript("OnLeave", function(self)
        Tint(self.label, COLOR.dim); UI.ControlTint(self, COLOR.dim); HideTip(self)
    end)
    clearBtn:Hide()

    local box = UI.EditBox(wrap)
    wrap:EnableMouse(true)
    wrap:SetScript("OnMouseDown", function() box:SetFocus() end)
    if box.SetAutoFocus then box:SetAutoFocus(false) end
    if box.SetMaxLetters then box:SetMaxLetters(48) end
    if box.SetTextInsets then box:SetTextInsets(2, 2, 0, 0) end
    WK.Font(WK.Track(box, "META"), "META")
    if box.SetTextColor then box:SetTextColor(COLOR.text[1], COLOR.text[2], COLOR.text[3]) end

    local ph = Body(wrap, "META", COLOR.dim, L.SEARCH_PLACEHOLDER or "Search options...")
    ph:SetPoint("LEFT", box, "LEFT", 2, 0)
    ph:SetPoint("RIGHT", box, "RIGHT", -2, 0)
    ph:SetJustifyH("LEFT")
    if ph.SetJustifyV then ph:SetJustifyV("MIDDLE") end
    ph:SetWordWrap(false)

    -- Results overlay over the right content area (sidebar stays clickable, header search stays focused).
    local panel = CreateFrame("Frame", nil, f)
    panel:SetPoint("TOPLEFT", f, "TOPLEFT", WIN.NAV_W + 1, -WIN.HEADER_H)
    panel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, WIN.FOOTER_H)
    panel:SetFrameLevel(f:GetFrameLevel() + 25)
    Fill(panel, "BACKGROUND", COLOR.bg):SetAllPoints()
    panel:EnableMouse(true)
    panel:Hide()

    local head = CreateFrame("Frame", nil, panel)
    head:SetPoint("TOPLEFT", panel, "TOPLEFT", WIN.PAD, -8)
    head:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -WIN.PAD, -8)
    head:SetHeight(24)
    local countText = Text(head, "META", COLOR.dim, "")
    countText:SetPoint("LEFT", head, "LEFT", 4, 0)
    local headRule = Fill(head, "ARTWORK", COLOR.line, 0.65)
    headRule:SetHeight(winCtx.PX)
    headRule:SetPoint("BOTTOMLEFT")
    headRule:SetPoint("BOTTOMRIGHT")
    winCtx.scaleTracked.h[#winCtx.scaleTracked.h + 1] = headRule

    local emptyTitle = Text(panel, "SECTION", COLOR.text, "")
    emptyTitle:SetPoint("TOPLEFT", panel, "TOPLEFT", WIN.PAD + 8, -48)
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
    vp:SetPoint("TOPLEFT", panel, "TOPLEFT", WIN.PAD, -36)
    vp:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -WIN.PAD, 8)
    vp:SetClipsChildren(true)
    local content = CreateFrame("Frame", nil, vp)
    content:SetPoint("TOPLEFT", vp, "TOPLEFT", 0, 0)
    content:SetPoint("TOPRIGHT", vp, "TOPRIGHT", 0, 0)
    local scrollVal, contentH, viewH = 0, 0, 0
    local FitResults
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
        -- The anchored viewport may still report its previous size on the
        -- first keypress. The menu's height and both insets are already known.
        local vh = f:GetHeight() - WIN.HEADER_H - WIN.FOOTER_H - 36 - 8
        local most = math.max(0, contentH - vh)
        viewH = vh
        scrollVal = math.max(0, math.min(scrollVal, most))
        local scrolls = most > 0
        content:ClearAllPoints()
        content:SetPoint("TOPLEFT", vp, "TOPLEFT", 0, scrollVal)
        content:SetPoint("TOPRIGHT", vp, "TOPRIGHT", -12, scrollVal)
        vp:EnableMouseWheel(scrolls)
        sb:Update(scrollVal, most, vh, contentH)
    end
    vp:SetScript("OnMouseWheel", function(_, delta)
        scrollVal = scrollVal - (tonumber(delta) or 0) * WIN.SCROLL_STEP
        FitResults()
    end)

    local pool, currentResults = {}, {}
    local api = { wrap = wrap, box = box, panel = panel, results = currentResults, pool = pool,
        clear = clearBtn, placeholder = ph }
    local tipOwner
    local function EndTip()
        if tipOwner then HideTip(tipOwner); tipOwner = nil end
    end
    local function PaintResult(btn)
        if not btn then return end
        local selected = btn.index == api.selected
        Paint(btn.bg, btn.hovered and COLOR.selected or COLOR.raised, (selected or btn.hovered) and 1 or 0)
        Paint(btn.bar, COLOR.menuMark, selected and 1 or 0)
        Tint(btn.title, selected and COLOR.white or COLOR.text)
    end
    local function Select(index)
        local old = api.selected
        api.selected = index
        PaintResult(pool[old])
        local btn = pool[index]
        if not btn then return end
        PaintResult(btn)
        if btn.top < scrollVal then scrollVal = btn.top
        elseif btn.bottom > scrollVal + viewH then scrollVal = math.min(btn.top, btn.bottom - viewH) end
        FitResults()
    end
    function api.Fit()
        wrap:SetSize(220, WIN.BTN_H)
        local side = ns.db.largeText and 18 or 16
        api.icon = UI.Control(wrap, "search", side, 10, api.focus and COLOR.text or COLOR.dim, winCtx.PX)
        box:ClearAllPoints()
        box:SetPoint("TOPLEFT", wrap, "TOPLEFT", api.icon and side + 16 or 8, 0)
        box:SetPoint("BOTTOMRIGHT", wrap, "BOTTOMRIGHT", -26, 0)
    end
    api.Fit()

    function api.Clear(keepFocus)
        EndTip()
        api.selected = nil
        api.query = nil
        currentResults = {}
        api.results = currentResults
        if box:GetText() ~= "" then box:SetText("") end
        ph:Show()
        clearBtn:Hide()
        panel:Hide()
        if not keepFocus and box.ClearFocus then box:ClearFocus() end
    end

    local function ResultButton(i)
        local btn = pool[i]
        if btn then return btn end
        btn = CreateFrame("Button", nil, content)
        btn.index, btn.hovered = i, false
        btn.bg = Fill(btn, "BACKGROUND", COLOR.raised, 0)
        btn.bg:SetAllPoints()
        btn.bar = Fill(btn, "ARTWORK", COLOR.menuMark, 0)
        btn.bar:SetWidth(2)
        btn.bar:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, -4)
        btn.bar:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 4)
        btn.title = Text(btn, "ROW", COLOR.text, "")
        btn.title:SetPoint("TOPLEFT", btn, "TOPLEFT", 10, -5)
        btn.title:SetJustifyH("LEFT")
        btn.title:SetWordWrap(false)
        btn.crumb = Text(btn, "META", COLOR.dim, "")
        btn.crumb:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -8, -6)
        btn.crumb:SetJustifyH("RIGHT")
        btn.crumb:SetWordWrap(false)
        btn.sub = Body(btn, "HINT", COLOR.muted, "")
        btn.sub:SetJustifyH("LEFT")
        btn.sub:SetWordWrap(false)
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
        btn:SetScript("OnClick", function(self)
            local entry = self.entry
            if not entry then return end
            api.Clear(false)
            JumpToMatch(entry)
        end)
        pool[i] = btn
        return btn
    end

    function api.Search(query, refresh)
        -- The sidebar stays live while a query is open. An option or
        -- talent change can alter both a result's status and its destination.
        local previous = refresh and currentResults[api.selected]
        local previousTop = previous and pool[api.selected].top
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
        if #matches == 0 then
            countText:SetText((L.SEARCH_COUNT or "%d matching options"):format(0))
            emptyTitle:SetText((L.SEARCH_EMPTY or "No options match \"%s\""):format((trimmed:gsub("|", "||"))))
            WK.TextHeight(emptyTitle, WIN.PAGE_W - 16, WIN.SECTION)
            emptyTitle:Show()
            emptyHint:Show()
            vp:Hide()
            for _, btn in ipairs(pool) do btn:Hide() end
            return matches
        end
        emptyTitle:Hide()
        emptyHint:Hide()
        vp:Show()
        countText:SetText(#matches == 1 and (L.SEARCH_ONE or "1 matching option")
            or (L.SEARCH_COUNT or "%d matching options"):format(#matches))
        local yOff, keep = 0, nil
        for i, entry in ipairs(matches) do
            if previous and entry.row == previous.row then keep = i end
            local btn = ResultButton(i)
            btn.entry = entry
            btn.hovered = false
            PaintResult(btn)
            btn.title:SetText(entry.label)
            btn.crumb:SetText(entry.breadcrumb)
            btn.sub:SetText(entry.sub or "")
            -- A long breadcrumb gets its own line. Keep the searchable label
            -- intact at both menu sizes, even with a wide external typeface.
            local available = WIN.PAGE_W - 24
            local crumbW = UI.TextWidth(btn.crumb)
            local below = UI.TextWidth(btn.title) + crumbW + 12 > available
            local titleH = WK.TextHeight(btn.title, below and available or math.max(1, available - crumbW - 12), WIN.ROW)
            local nextY = 6 + titleH + 2
            btn.crumb:ClearAllPoints()
            if below then
                btn.crumb:SetPoint("TOPLEFT", btn, "TOPLEFT", 10, -nextY)
                nextY = nextY + WK.TextHeight(btn.crumb, available, WIN.META) + 2
            else
                btn.crumb:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -8, -6)
                btn.crumb:SetJustifyH("RIGHT")
                btn.crumb:SetWidth(math.ceil(crumbW) + 2)
                btn.crumb:SetWordWrap(false)
            end
            btn.sub:ClearAllPoints()
            btn.sub:SetPoint("TOPLEFT", btn, "TOPLEFT", 10, -nextY)
            -- Keep the list scannable even for the longest translated hint.
            -- Its full text remains available at the destination and on hover.
            local subH = 0
            if entry.sub ~= "" and UI.TextWidth(btn.sub) <= available then
                subH = WK.TextHeight(btn.sub, available, WIN.HINT)
            end
            btn.sub:SetShown(subH > 0)
            local height = 4 * math.ceil((nextY + subH + 6) / 4)
            btn.top, btn.bottom = yOff, yOff + height
            btn:SetHeight(height)
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -yOff)
            btn:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -yOff)
            btn:Show()
            yOff = yOff + height
        end
        for i = #matches + 1, #pool do pool[i]:Hide() end
        contentH = yOff
        content:SetHeight(math.max(contentH, 1))
        FitResults()
        if keep and pool[keep].top == previousTop then
            -- Manual scrolling can leave the keyboard row outside the view.
            -- Don't pull the list back to it on a status-only change.
            api.selected = keep
            PaintResult(pool[keep])
        else
            Select(keep or 1)
        end
        return matches
    end

    function api.Refresh()
        if panel:IsShown() then api.Search(api.query, true) end
    end

    clearBtn:SetScript("OnClick", function() api.Clear(false) end)
    box:SetScript("OnTextChanged", function(self) api.Search(self:GetText() or "") end)
    box:SetScript("OnArrowPressed", function(_, key)
        if not api.selected or not panel:IsShown() then return end
        if key == "UP" then Select(math.max(1, api.selected - 1))
        elseif key == "DOWN" then Select(math.min(#currentResults, api.selected + 1)) end
    end)
    box:SetScript("OnEnterPressed", function()
        if currentResults[api.selected] then
            local hit = currentResults[api.selected]
            api.Clear(false)
            JumpToMatch(hit)
        end
    end)
    box:SetScript("OnEscapePressed", function() api.Clear(false) end)
    box:SetScript("OnEditFocusGained", function()
        api.focus = true; PaintBorder(wrap.border, COLOR.menuMark); UI.ControlTint(wrap, COLOR.text)
    end)
    box:SetScript("OnEditFocusLost", function()
        api.focus = false; PaintBorder(wrap.border, COLOR.line); UI.ControlTint(wrap, COLOR.dim)
    end)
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

local function IndexPageWidgets(builtPages)
    local pageByFrame = {}
    local pageWidgets = {}
    local pageDirty = {}
    for i = 1, #builtPages do
        local p = builtPages[i]
        pageByFrame[p] = p
        if p.content then pageByFrame[p.content] = p end
        pageDirty[p] = true
    end
    local globalWidgets = {}
    for i = 1, #widgets do
        local w = widgets[i]
        local owner
        local cur = w
        for _ = 1, 16 do
            if type(cur) ~= "table" then break end
            owner = pageByFrame[cur]
            if owner then break end
            local gp = cur.GetParent
            cur = type(gp) == "function" and gp(cur) or nil
        end
        if owner then
            local list = pageWidgets[owner]
            if not list then list = {}; pageWidgets[owner] = list end
            list[#list + 1] = w
        else
            globalWidgets[#globalWidgets + 1] = w
        end
    end
    winCtx.pageWidgets = pageWidgets
    winCtx.pageDirty = pageDirty
    winCtx.globalWidgets = globalWidgets
end

local function RefreshWidgetList(list)
    if not list then return end
    for i = 1, #list do list[i]:Refresh() end
end

OpenPage = function(index)
    WK.EndExample()
    if winCtx.disarmReset then winCtx.disarmReset() end
    local f = winCtx.window
    local srch = f and rawget(f, "search")
    if srch and srch.Clear then srch.Clear(false) end
    if winCtx.nav then winCtx.nav:CloseGuide() end
    CloseList()
    StopKeybindCapture()
    winCtx.shownPage = index
    local builtPages = winCtx.pages
    for i = 1, #builtPages do builtPages[i]:SetShown(i == index) end
    local curPage = builtPages[index]
    if curPage and winCtx.pageDirty and winCtx.pageDirty[curPage] then
        winCtx.pageDirty[curPage] = false
        RefreshWidgetList(winCtx.pageWidgets[curPage])
    end
    winCtx.stage:Pick(PAGES[index])
    winCtx.pageHead:ShowPage(PAGES[index])
    winCtx.nav:Mark(index)
    WK.PlacePage()
    if winCtx.stage:IsShown() then winCtx.stage:Refresh() end
    Relayout(curPage)
    PageOpened(curPage)
end

local function BuildAllPages(builtPages)
    local byKey = {}
    for i, page in ipairs(builtPages) do
        byKey[page.key] = page
        page.module = ns.Modules.ForPage(PAGES[i])
    end
    local messages, placement, sounds, log = byKey.messages, byKey.placement, byKey.sounds, byKey.log
    local look, seals, reminders, scalePage = byKey.look, byKey.seals, byKey.reminders, byKey.scale
    BuildMessagesPages(messages, placement, scalePage)
    WK.BuildMisses(byKey.misses)
    -- Sounds, all on one page: a paladin's seals and twist among them.
    BuildSoundsPage(sounds)
    -- Combat log: how it is written for exact numbers, and its extra lines one by one.
    CombatLogRows(log)
    BuildRetPage(seals)
    -- Tile look: the tile, its highlight and the active seal, the preview above showing every choice.
    BuildLookPage(look)
    BuildSpecPages(builtPages)
    BuildShamanPage(reminders)
end

local function OnWindowHide(self, prevHide, ...)
    WK.EndExample()
    if winCtx.disarmReset then winCtx.disarmReset() end
    if prevHide then prevHide(self, ...) end
    if ns.Intro and ns.Intro.OnWindowClosed then ns.Intro.OnWindowClosed() end
    if ns.db and ns.db.layoutNotice and ns.Intro and ns.Intro.LayoutNotice then ns.After(0, ns.Intro.LayoutNotice) end
    local srch = rawget(self, "search")
    if srch and srch.Clear then srch.Clear(false) end
    CloseList()
    StopKeybindCapture()
    if winCtx.guideView and winCtx.guideView:IsShown() then OpenPage(winCtx.shownPage) end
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
    end
    -- An open class guide: its scenes stand in a fight's pixels, their world at 1 / scale (OpenScenes keys them by
    -- it); built anew for the new scale and measured again, out of a fight.
    if not InCombatLockdown() then
        if ctx.guideView and ctx.guideView:IsShown() then
            ctx.guideView:Scenes()
            ctx.guideView:Relayout()
        elseif ctx.shownPage and ctx.pages then
            WK.PlacePage()
            Relayout(ctx.pages[ctx.shownPage])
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
    local edge = Fill(f, "BORDER", COLOR.line)
    edge:SetPoint("TOPRIGHT", side)
    edge:SetPoint("BOTTOMRIGHT", side)
    edge:SetWidth(winCtx.PX)
    winCtx.scaleTracked.v[#winCtx.scaleTracked.v + 1] = edge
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
    Search.Build(f, header, f.close)

    winCtx.pageHead = BuildPageHead(f)
    f.pageHead = winCtx.pageHead
    winCtx.stage = BuildStage(f)
    f.stage = winCtx.stage
    winCtx.pages = {}
    for i = 1, #PAGES do
        local page = NewPage(f, -WIN.HEADER_H - WIN.HEAD_H)
        page.items, page.key = {}, PAGES[i].key
        winCtx.pages[i] = page
    end
    BuildAllPages(winCtx.pages)
    winCtx.nav = BuildNav(f, OpenPage)
    f.sidebar = winCtx.nav
    f.footer = BuildFooter(f)
    IndexPageWidgets(winCtx.pages)
    WatchFights(f)
    local prevHide = f.GetScript and f:GetScript("OnHide")
    f:SetScript("OnHide", function(self, ...) OnWindowHide(self, prevHide, ...) end)
    UI.WatchScale(function() ApplyWindowScale(winCtx) end)
    winCtx.nav:Relayout()
    for i = 1, #widgets do widgets[i]:Refresh() end
    for _, page in ipairs(winCtx.pages) do
        winCtx.pageDirty[page] = false
        Relayout(page)
    end
    winCtx.window = f
    OpenPage((WK.FirstPage()))
    if UISpecialFrames then table.insert(UISpecialFrames, "HIVECombatWindow") end
    return f
end

-- A setting changed, or the window came up: every control and the stage take the settings anew.
-- What the player's class shows is looked at again too: the class is known only a moment after login.
function ns.OptionsChanged(refreshAll)
    local typeChanged = WK.SyncType()
    if typeChanged then CloseList() end
    if ns.Intro and ns.Intro.Refresh then ns.Intro.Refresh() end
    if not (winCtx.window and winCtx.nav) then return end
    if not winCtx.window:IsShown() then
        -- Mark all pages dirty so the next open refreshes them without doing work while hidden.
        if winCtx.pages and winCtx.pageDirty then
            for i = 1, #winCtx.pages do winCtx.pageDirty[winCtx.pages[i]] = true end
        end
        return
    end
    winCtx.window.search.Fit()
    if typeChanged then refreshAll = true end
    if not refreshAll and winCtx.pageHead and winCtx.pageHead.title and winCtx.pageHead.title.GetStringWidth then
        local pw = winCtx.pageHead.title:GetStringWidth()
        if winCtx.lastHeadProbeW ~= nil and pw ~= winCtx.lastHeadProbeW then
            refreshAll = true
        end
        winCtx.lastHeadProbeW = pw
    end
    if not refreshAll and winCtx.globalWidgets and winCtx.pageWidgets and winCtx.pageDirty then
        RefreshWidgetList(winCtx.globalWidgets)
        local pages = winCtx.pages
        local shown = winCtx.shownPage
        for i = 1, #pages do
            local p = pages[i]
            if i == shown then
                winCtx.pageDirty[p] = false
                RefreshWidgetList(winCtx.pageWidgets[p])
            else
                winCtx.pageDirty[p] = true
            end
        end
    else
        for i = 1, #widgets do widgets[i]:Refresh() end
        if winCtx.pages and winCtx.pageDirty then
            for i = 1, #winCtx.pages do winCtx.pageDirty[winCtx.pages[i]] = false end
        end
    end
    winCtx.nav:Relayout()
    winCtx.window.search.Refresh()
    if winCtx.guideView and winCtx.guideView:IsShown() then
        winCtx.guideView:Scenes()
        winCtx.guideView:Relayout()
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
        winCtx.pageHead:ShowPage(PAGES[winCtx.shownPage])
        winCtx.nav:Mark(winCtx.shownPage)
        WK.PlacePage()
        if winCtx.stage:IsShown() then winCtx.stage:Refresh() end
    end
end

-- The running text set anew (Media.lua, ns.RefreshBodyFonts: another font chosen, or a font that came a frame later):
-- what this window lays out by the width of its texts follows it, the footer's tour button and an open class guide.
-- Media.lua offers no callback of its own, so its function is wrapped here, once Media.lua has made it;
-- its delayed refresh asks for ns.RefreshBodyFonts by name and so comes through here as well.
do
    local refreshBody = ns.RefreshBodyFonts
    if refreshBody then
        function ns.RefreshBodyFonts(...)
            refreshBody(...)
            if WK.FitAddOns then WK.FitAddOns() end
            if ns.CheckWindow and ns.CheckWindow.IsShown and ns.CheckWindow.IsShown() then ns.CheckWindow.RefreshFont() end
            if not winCtx.window then return end
            if not winCtx.window:IsShown() or InCombatLockdown() then return end
            if winCtx.guideView and winCtx.guideView:IsShown() then
                winCtx.guideView:Relayout()
            elseif winCtx.shownPage then
                for _, widget in ipairs(widgets) do
                    if rawget(widget, "Fit") then widget:Fit() end
                end
                winCtx.nav:Relayout()
                winCtx.pageHead:ShowPage(PAGES[winCtx.shownPage])
                WK.PlacePage()
                local page = winCtx.pages[winCtx.shownPage]
                if rawget(page, "FitContents") then page.FitContents() end
                Relayout(page)
            end
            local search = rawget(winCtx.window, "search")
            if search then search.Refresh() end
        end
    end
end

-- Refreshes the Combat log page's status line when the player switches filters while that page is open.
function ns.RefreshLogStatus()
    if not (winCtx.window and winCtx.window:IsShown() and winCtx.shownPage and PAGES[winCtx.shownPage] and PAGES[winCtx.shownPage].key == "log") then return end
    if InCombatLockdown() then return end
    local page = winCtx.pages[winCtx.shownPage]
    if page and page.logStatus and page.logStatus.Refresh then
        page.logStatus:Refresh()
        Relayout(page)
    end
end

-- The page with that key opened, where the player's class has it; false where it has not.
function ns.OpenOptionsPage(key)
    if not (winCtx.window and winCtx.nav) then return false end
    if key == "twist" then key = "seals" end   -- the twist tile lives on the Retribution page
    for i, page in ipairs(PAGES) do
        if page.key == key and PageShown(page) then
            OpenPage(i)
            return true
        end
    end
    return false
end

-- The window up, at that page where the player's class has it (the tour's lines, Intro.lua).
function ns.ShowOptionsPage(key)
    if not (winCtx.window and winCtx.window:IsShown()) then ns.ToggleOptions() end
    if winCtx.window and winCtx.window.Raise then winCtx.window:Raise() end
    return ns.OpenOptionsPage(key)
end

-- Opens the settings window directly on the read-only Class guide (/hc guide, Intro, AddOns panel).
function ns.ShowClassGuide()
    if not (winCtx.window and winCtx.window:IsShown()) then ns.ToggleOptions() end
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
    end
    local class = WIN.SUB_GROUPS[1]
    for _, page in ipairs(PAGES) do
        if page.group ~= "all" then
            class.tabs[#class.tabs + 1] = { page.key, page.name }
            WIN.SUB_OF[page.key] = class
        end
    end
    class.tabs[#class.tabs + 1] = { "classExtras", L.MOD_MORE }
    WIN.SUB_OF.classExtras = class
    for _, sg in ipairs(WIN.SUB_GROUPS) do
        for _, tab in ipairs(sg.tabs) do
            local _, page = WK.IndexOf(tab[1])
            if not tab[2] and page then tab[2] = page.name end
        end
    end
end

function ns.ToggleOptions()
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
        OpenPage(last and PageShown(PAGES[last]) and last or (WK.FirstPage()))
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
        local state = active and L.ADDONS_STATUS_ON or L.ADDONS_STATUS_OFF
        statusText:SetText(clsName and (clsName .. " · " .. state) or state)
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
    lines[2] = "moved=" .. (#moved > 0 and table.concat(moved, ",") or "none")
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
    lines[4] = "window=" .. (winCtx.window and (winCtx.window:IsShown() and "shown" or "built") or "none")
        .. " pages=" .. #PAGES .. " specPages=" .. #(S and S.pages or {})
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
    lines[5] = ("guide scenes=%d/%d empty=%d waiting=%d deferred=%d opened=%d failed=%s k=%s stacked=%d"):format(built,
        total, empty, waiting, guideCheck.deferred, guideCheck.opened,
        #failed > 0 and table.concat(failed, ","):sub(1, 60) or "none", #scales > 0 and table.concat(scales, ",") or "-",
        stacked)
    return lines
end
-- The key of the page the window opens at (WK.FirstPage: the sidebar's first entry).
function ns.Options.FirstPage()
    local page = PAGES[(WK.FirstPage())]
    return page and page.key or nil
end
ns.Options.Search = Search.Matches
ns.Options.JumpTo = Search.JumpTo
