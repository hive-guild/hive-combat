-- CheckWindow.lua: the window of the hidden /hc check (Events.lua builds its lines).
--
-- What /hc check says stands here, and only here, as text to copy: a box
-- with every line, all of it marked when the window comes up, so that Ctrl+C takes it at once. The
-- box cannot be changed: whatever is typed puts the text back and marks it again. The Copy
-- button selects plain text and asks for Ctrl+C. Addons must not call the protected clipboard
-- function. This window needs no event registrations and may open in a fight.
-- No button anywhere opens it and nothing mentions it: only the command does.
local _, ns = ...
if ns.legacyPresent or not ns.UI then return end -- Migration.lua owns pause; a /reload without restart waits for UI.lua.
local L = ns.L

-- The menu's look (ns.WinKit): its type roles, title and footer. The report remains a single plain EditBox
-- with one selection, including when a long diagnostic line wraps.
local W, PAD, HEADER_H, HEAD_H, FOOTER_H = 640, 20, 52, 44, 44
local BOX_GAP = 16
local BOX_H, BOX_MAX_H = 200, 424
local TEXT_SIZE, LINE_H = 13, 18

local C = {}
ns.CheckWindow = C

local window
local text = ""            -- what the box holds; typing puts it back
-- The text without colours, textures and links: what is copied.
local function Plain(s)
    s = tostring(s or "")
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|H.-|h(.-)|h", "%1")
    return s
end
C.Plain = Plain

local function Hint(key, lit)
    if not window then return end
    window.hint:SetText(L[key])
    ns.UI.Tint(window.hint, lit and ns.UI.COLOR.lit or ns.UI.COLOR.dim)
end

local function MarkAll()
    if not window then return end
    window.box:SetFocus()
    if window.selectAll then window.selectAll() else window.box:HighlightText() end
end

local function OnCopy()
    MarkAll()
    Hint("CHECK_PRESS", true)
end

-- The menu's kit. After an update without a restart the menu may be missing (Modules.lua): the check still opens then.
local function Kit()
    if ns.WinKit then return ns.WinKit end
    local UI, WIN = ns.UI, { ALPHA = 1, PAGE_TITLE = 30, BODY = 13, HINT = 12, META = 12 }
    return { WIN = WIN, Button = UI.Button, Ghost = UI.GhostButton, Close = UI.CloseButton, Brand = UI.BrandHead,
        Text = function(parent, role, color, words) return UI.Text(parent, WIN[role], color, words) end }
end

local function Build()
    local UI, WK = ns.UI, Kit()
    local COLOR = UI.COLOR
    local f = CreateFrame("Frame", "HIVECombatCheck", UIParent)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    local scale = UI.WindowScale()
    f:SetScale(scale)
    local px = UI.PixelSize(f, scale)
    f:SetSize(W, HEADER_H + HEAD_H + BOX_H + BOX_GAP + FOOTER_H)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    UI.Fill(f, "BACKGROUND", COLOR.bg, WK.WIN.ALPHA):SetAllPoints()
    f.outline = UI.Outline(f, px)
    f.border = UI.Border(f, COLOR.line, px)
    f:Hide()

    local header = CreateFrame("Frame", nil, f)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(HEADER_H)
    UI.MakeDraggable(header, f, { allowInCombat = true })
    WK.Brand(header, { pad = PAD })
    f.header = header
    f.close = WK.Close(header, PAD, function() f:Hide() end)
    f.head = WK.Text(f, "PAGE_TITLE", COLOR.text, ns.Upper(L.CHECK_TITLE))
    f.head:SetPoint("LEFT", f, "TOPLEFT", PAD, -(HEADER_H + 18))
    f.linesMeta = WK.Text(f, "META", COLOR.muted)
    f.linesMeta:SetPoint("RIGHT", f, "TOPRIGHT", -PAD, -(HEADER_H + 18))

    -- The text: a scrollable box on the ground of the menu's boxes, every line of it, marked as it comes up.
    local inset = CreateFrame("Frame", nil, f)
    inset:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -(HEADER_H + HEAD_H))
    inset:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -(HEADER_H + HEAD_H))
    inset:SetHeight(BOX_H)
    UI.Fill(inset, "BACKGROUND", COLOR.box):SetAllPoints()
    f.insetBorder = UI.Border(inset, COLOR.line, px)
    local scroll = CreateFrame("ScrollFrame", nil, inset)
    scroll:SetPoint("TOPLEFT", inset, "TOPLEFT", 12, -12)
    scroll:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -16, 12)
    scroll:EnableMouseWheel(true)
    local scrollbar
    local function PlainNum(v)
        return type(v) == "number" and (not ns.Plain or ns.Plain(v))
    end
    local function ReadNum(obj, method, fallback)
        local fn = obj and obj[method]
        if type(fn) ~= "function" then return fallback end
        local ok, v = pcall(fn, obj)
        return (ok and PlainNum(v)) and v or fallback
    end
    local function SyncScrollbar()
        if not scrollbar then return end
        local maxScroll = ReadNum(scroll, "GetVerticalScrollRange", 0)
        if maxScroll < 0 then maxScroll = 0 end
        local cur = ReadNum(scroll, "GetVerticalScroll", 0)
        local viewH = math.max(1, (f.boxH and (f.boxH - 24)) or ReadNum(scroll, "GetHeight", BOX_H - 24))
        local contentH = f.contentH or (viewH + maxScroll)
        if maxScroll == 0 and contentH > viewH then maxScroll = contentH - viewH end
        scrollbar:Update(cur, maxScroll, viewH, contentH)
    end
    if UI.Scrollbar then
        scrollbar = UI.Scrollbar(inset, {
            width = 4,
            minThumb = 20,
            onScroll = function(v)
                if scroll.SetVerticalScroll then pcall(scroll.SetVerticalScroll, scroll, v) end
                SyncScrollbar()
            end,
        })
        scrollbar:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -4, -12)
        scrollbar:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -4, 12)
    end
    scroll:SetScript("OnMouseWheel", function(self, delta)
        if not PlainNum(delta) then return end
        if self.UpdateScrollChildRect then pcall(self.UpdateScrollChildRect, self) end
        local step = LINE_H * 3
        local maxScroll = ReadNum(self, "GetVerticalScrollRange", 0)
        if maxScroll < 0 then maxScroll = 0 end
        local cur = ReadNum(self, "GetVerticalScroll", 0)
        local nextScroll = math.max(0, math.min(maxScroll, cur - delta * step))
        if self.SetVerticalScroll then pcall(self.SetVerticalScroll, self, nextScroll) end
        SyncScrollbar()
    end)
    local box = UI.EditBox(scroll)
    box:SetWidth(W - 2 * PAD - 28)
    box:SetHeight(BOX_H - 16)
    box:SetMultiLine(true)
    box:SetJustifyH("LEFT")
    box:SetJustifyV("TOP")
    box:SetAutoFocus(false)
    box:SetMaxLetters(0)
    ns.SetBodyFont(box, TEXT_SIZE, "")
    box:SetTextColor(COLOR.text[1], COLOR.text[2], COLOR.text[3])
    -- Typing changes nothing: the text comes back, marked.
    local syncing, syncSeq = false, 0
    local function BeginSync()
        syncSeq = syncSeq + 1
        syncing = true
    end
    local function EndSync()
        local seq = syncSeq
        if ns.After then
            ns.After(0, function() if syncSeq == seq then syncing = false end end)
        else
            syncing = false
        end
    end
    local function SelectAll()
        BeginSync()
        box:HighlightText()
        EndSync()
    end
    box:SetScript("OnTextChanged", function(self, typed)
        if typed then
            BeginSync()
            self:SetText(text)
            if self.SetCursorPosition then self:SetCursorPosition(0) end
            self:HighlightText()
            EndSync()
        end
    end)
    box:SetScript("OnEditFocusGained", SelectAll)
    box:SetScript("OnEscapePressed", function() f:Hide() end)
    box:SetScript("OnMouseUp", SelectAll)
    box:SetScript("OnCursorChanged", function(_, _, y, _, h)
        if syncing or not PlainNum(y) then return end
        if not (scroll.GetVerticalScroll and scroll.SetVerticalScroll and scroll.GetHeight) then return end
        local top = -y
        local bottom = top + (PlainNum(h) and h or LINE_H)
        local cur = ReadNum(scroll, "GetVerticalScroll", 0)
        local view = math.max(1, ReadNum(scroll, "GetHeight", BOX_H - 16))
        if top < cur then
            pcall(scroll.SetVerticalScroll, scroll, math.max(0, top))
        elseif bottom > cur + view then
            local maxScroll = ReadNum(scroll, "GetVerticalScrollRange", 0)
            pcall(scroll.SetVerticalScroll, scroll, math.min(math.max(0, maxScroll), bottom - view))
        end
        SyncScrollbar()
    end)
    f.beginSync, f.endSync, f.selectAll, f.syncScrollbar = BeginSync, EndSync, SelectAll, SyncScrollbar
    if scroll.SetScrollChild then scroll:SetScrollChild(box) end
    f.box, f.inset, f.scroll, f.scrollbar = box, inset, scroll, scrollbar
    f.ruler = f:CreateFontString(nil, "BACKGROUND")
    f.ruler:SetWidth(W - 2 * PAD - 28)
    f.ruler:SetWordWrap(true)
    f.ruler:Hide()

    -- Footer: what Ctrl+C does, Copy and Close.
    local foot = UI.Fill(f, "ARTWORK", COLOR.line)
    foot:SetHeight(px)
    foot:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", PAD, FOOTER_H)
    foot:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD, FOOTER_H)
    f.footRule = foot
    f.hint = WK.Text(f, "HINT", COLOR.dim, L.CHECK_KEYS)
    f.hint:SetPoint("LEFT", f, "BOTTOMLEFT", PAD, FOOTER_H / 2)
    f.copy = WK.Button(f, L.CHECK_COPY, 112, true, OnCopy, nil, px)
    f.copy:SetPoint("RIGHT", f, "BOTTOMRIGHT", -PAD, FOOTER_H / 2)
    f.closeButton = WK.Ghost(f, L.CHECK_CLOSE, 96, function() f:Hide() end, nil, px)
    f.closeButton:SetPoint("RIGHT", f.copy, "LEFT", -8, 0)
    UI.Action(f.copy, "copy")

    local prevHide = f.GetScript and f:GetScript("OnHide")
    f:SetScript("OnHide", function(self, ...)
        if prevHide then prevHide(self, ...) end
        box:ClearFocus()
        if ns.Intro and ns.Intro.OnWindowClosed then ns.Intro.OnWindowClosed() end
        if ns.db and ns.db.layoutNotice and ns.Intro and ns.Intro.LayoutNotice then ns.After(0, ns.Intro.LayoutNotice) end
    end)
    UI.WatchScale(function()
        local nextScale = UI.WindowScale()
        f:SetScale(nextScale)
        local nextPx = UI.PixelSize(f, nextScale)
        UI.ApplyBrand(header, nextPx)
        UI.ResizeOutline(f.outline, nextPx)
        for _, edges in ipairs({ f.border, f.insetBorder, f.closeButton.edges, f.copy.edges }) do
            UI.ResizeBorder(edges, nextPx)
        end
        foot:SetHeight(nextPx)
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "HIVECombatCheck") end
    return f
end

-- Shows the lines (a list of texts), or puts them into the window that is up already.
local function Reflow()
    -- Count wrapped rows from the cleaned text (including embedded newlines, UTF-8 char count).
    local rows, lineCount = 0, 0
    for line in (text .. "\n"):gmatch("(.-)\n") do
        lineCount = lineCount + 1
        local chars = #(line:gsub("[\128-\191]", ""))
        local ruler = window.ruler
        ruler:SetText(line)
        local n = ruler.GetNumLines and ruler:GetNumLines()
        local width = ns.UI.TextWidth(ruler)
        -- A late font can still report zero. Keep the end of the report reachable.
        local estimate = width > 0 and math.ceil(width / (W - 2 * PAD - 28))
            or math.ceil(chars / (TEXT_SIZE == 13 and 84 or 74))
        rows = rows + math.max(1, type(n) == "number" and n or 0, estimate)
    end
    local lineH = LINE_H
    local boxH = math.min(BOX_MAX_H, math.max(BOX_H, 4 * math.ceil((rows * lineH + 24) / 4)))
    local contentH = math.max(boxH - 24, rows * lineH)
    window.boxH, window.contentH = boxH, contentH
    window.inset:SetHeight(boxH)
    window:SetHeight(HEADER_H + HEAD_H + boxH + BOX_GAP + FOOTER_H)
    window.box:SetHeight(contentH)
    if window.linesMeta and L.CHECK_LINES then
        window.linesMeta:SetText(L.CHECK_LINES:format(lineCount))
    end
    window.ruler:SetText("")
    if window.syncScrollbar then window.syncScrollbar() end
end

function C.Show(lines)
    if ns.WinKit then ns.WinKit.SyncType() end
    if not window then
        local ok, result = pcall(Build)
        if not ok then
            ns.lastError = ns.ErrorText(result)
            ns.NoteError("checkWindow", result)
            return false
        end
        window = result
    end
    local list = {}
    if type(lines) == "table" then
        for i = 1, #lines do list[i] = tostring(lines[i]) end
    elseif lines ~= nil then
        list[1] = tostring(lines)
    end
    text = Plain(table.concat(list, "\n"))
    C.RefreshFont()
    if window.beginSync then window.beginSync() end
    window.box:SetText(text)
    if window.box.SetCursorPosition then window.box:SetCursorPosition(0) end
    window.copy.label:SetText(L.CHECK_COPY)
    Hint("CHECK_KEYS", false)
    if ns.Intro and ns.Intro.OnMenuOpen then ns.Intro.OnMenuOpen() end
    window:Show()
    MarkAll()
    if window.scroll then
        if window.scroll.UpdateScrollChildRect then window.scroll:UpdateScrollChildRect() end
        if window.scroll.SetVerticalScroll then window.scroll:SetVerticalScroll(0) end
    end
    if window.syncScrollbar then window.syncScrollbar() end
    if window.endSync then window.endSync() end
    return true
end

function C.RefreshFont()
    if not (window and window.box) then return end
    TEXT_SIZE = Kit().WIN.BODY
    LINE_H = TEXT_SIZE + 5
    ns.SetBodyFont(window.box, TEXT_SIZE, "")
    ns.SetBodyFont(window.ruler, TEXT_SIZE, "")
    Reflow()
end
function C.IsShown() return window ~= nil and window:IsShown() end
function C.Hide() if C.IsShown() then window:Hide() end end
function C.Text() return text end

