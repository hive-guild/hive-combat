-- TrinketsPage.lua: the ALL CLASSES -> Trinket Menu options page with the Priority List editor
-- for the optional trinket menu (Trinkets.lua).
--
-- Split off from Trinkets.lua to stay well under Lua 5.1's slot/upvalue limits.
-- Creates no frames at file load time; builds lazily when the settings window opens.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
local TRK = ns.Trinkets
if not (S and TRK and TRK.module) then return end
local L = ns.L
local UI = ns.UI
local m = TRK.module

S.Text({
    TRK_SEC_KEYS_MOUNT = { "Keys & Riding", "Tasten & Reiten" },
    TRK_KB_STOP = { "Stop", "Beenden" },
    TRK_COPY_BTN = { "Copy from...", "Kopieren von…" },
    TRK_COPY_EMPTY_TIP = { "No other spec has a list yet.", "Kein anderer Spec hat bisher eine Liste." },
    TRK_COPY_ITEM_FMT = { "%s (%d)", "%s (%d)" },
    TRK_COPY_TARGET = { "Replace %s's lists?", "Listen von %s ersetzen?" },
    TRK_CLEAR_BTN = { "Clear", "Leeren" },
    TRK_CLEAR_TARGET = { "Clear %s?", "%s leeren?" },
    TRK_CONFIRM_COPY = { "Replace", "Ersetzen" },
    TRK_CONFIRM_CLEAR = { "Clear", "Leeren" },
    TRK_CANCEL = { "Cancel", "Abbrechen" },
})

local MAX_TABS = 5

local function Db() return ns.db or ns.DEFAULTS end
local function Off() return not TRK.Enabled() end
local function MountOn() return Db().trinketMountSwap == true end

local function ItemNameSafe(itemID)
    if not itemID or itemID <= 0 then return L.TRK_PRESET_EMPTY end
    local fn = (_G.C_Item and _G.C_Item.GetItemInfo) or _G.GetItemInfo
    if type(fn) == "function" then
        local ok, name = pcall(fn, itemID)
        if ok and type(name) == "string" and (not ns.Plain or ns.Plain(name)) and name ~= "" then
            return name
        end
    end
    return "Item #" .. tostring(itemID)
end

local function ItemIconSafe(itemID)
    if not itemID or itemID <= 0 then return TRK.CONST.ICON_FALLBACK end
    local fn = (_G.C_Item and _G.C_Item.GetItemIconByID) or _G.GetItemIcon
    if type(fn) == "function" then
        local ok, tex = pcall(fn, itemID)
        if ok and (not ns.Plain or ns.Plain(tex)) and tex then return tex end
    end
    return TRK.CONST.ICON_FALLBACK
end

-- ---------------------------------------------------------------------------------------------
-- Priority lists of both slots, for the spec picked in the strip above them
-- ---------------------------------------------------------------------------------------------
local function FillAutoQueue(page, kit, head, strip, ctrlRow, wrap, actWrap, hidRow)
    local COL, SIG = UI.COLOR, UI.SIGNAL
    local WK = ns.WinKit
    local editSlot = 13
    local pickPage = 1
    local editSpec, lastSpec = TRK.SpecKey(), TRK.SpecKey()
    page._trkEditSpec = editSpec
    local pending

    local RefreshAQ

    -- Header line: Priority List title, active slot count and Quick Bind button (matches ConsumablesPage).
    local quickBindBtn = kit.Button(head, L.TRK_KB_BTN, 148, false, function()
        if TRK.ToggleQuickBind then TRK.ToggleQuickBind() end
        RefreshAQ()
    end, L.TRK_KB_TIP)
    head.control = quickBindBtn
    local hLabel = head.label
    WK.Font(WK.Track(hLabel, "SECTION"), "SECTION")
    UI.Tint(hLabel, COL.navText)
    hLabel:SetText(ns.Upper(L.TRK_AQ_LIST))
    local countFs = WK.Text(head, "META", COL.dim, "")
    countFs:SetPoint("LEFT", hLabel, "RIGHT", 12, 0)
    function head:measure()
        local h = WK.WIN.BTN_H + 20
        local lh = WK.TextHeight(hLabel, math.ceil(UI.TextWidth(hLabel)) + 2, WK.WIN.SECTION)
        hLabel:ClearAllPoints()
        hLabel:SetPoint("TOPLEFT", self, "TOPLEFT", 8, -math.floor((h - lh) / 2))
        quickBindBtn:ClearAllPoints()
        quickBindBtn:SetPoint("RIGHT", self, "TOPRIGHT", -8, -h / 2)
        self.stacked, self.controlWidth = false, quickBindBtn:GetWidth()
        return h
    end

    local copyMenu
    local function HideCopyMenu()
        if copyMenu and copyMenu:IsShown() then copyMenu:Hide() end
    end

    local _, specBar, specTabs, PaintSpecs = ns.Consumables.SpecStrip(page, function(key)
        pending = nil
        HideCopyMenu()
        editSpec, pickPage = key, 1
        page._trkEditSpec = editSpec
        RefreshAQ()
    end, L.TRK_SPEC_TAB_ACTIVE, L.TRK_SPEC_TAB_TIP, strip)
    page._trkSpecBar, page._trkSpecTabs = specBar, specTabs

    -- Slot selector + Auto-Swap switch.
    local slotSeg = WK.Segments(ctrlRow, 172, {
        { 13, L.TRK_SLOT1 },
        { 14, L.TRK_SLOT2 },
    }, function() return editSlot end, function(v)
        pending = nil
        HideCopyMenu()
        editSlot, pickPage = v, 1
        RefreshAQ()
    end)
    local enToggle = kit.Toggle(ctrlRow, function()
        local sp = TRK.EnsureSpecProfile(editSpec)
        return sp.queue[editSlot].enabled == true
    end, function(on)
        TRK.SetAutoQueueEnabled(editSlot, on, editSpec)
    end)
    ctrlRow.control = enToggle
    ctrlRow.sideButton = slotSeg
    page._trkSlotSeg = slotSeg

    local function Add(id)
        pending = nil
        HideCopyMenu()
        TRK.AddQueueItem(editSlot, id, editSpec)
    end

    -- Dynamic list container (reuses row frames across refreshes).
    local box = CreateFrame("Frame", nil, wrap)
    box:SetPoint("TOPLEFT", wrap, "TOPLEFT", 8, -2)
    box:SetPoint("TOPRIGHT", wrap, "TOPRIGHT", -8, -2)
    box.bg = UI.Fill(box, "BACKGROUND", COL.inset, 0.95)
    box.bg:SetAllPoints()
    UI.Border(box, COL.line, 1, "BORDER", 1)

    local emptyFs = WK.Body(box, "HINT", COL.dim, L.TRK_AQ_EMPTY)
    emptyFs:SetPoint("LEFT", box, "LEFT", 10, 0)
    box.emptyFs = emptyFs

    local rows = {}
    local pickBtns = {}
    local pickHead = WK.Text(box, "META", COL.dim, L.TRK_AQ_PICK_HINT)
    pickHead:Hide()

    local stopBar = CreateFrame("Frame", nil, box)
    stopBar:SetHeight(16)
    stopBar.tx = WK.Text(stopBar, "META", COL.menuMark, L.TRK_AQ_STOP_LABEL)
    stopBar.tx:SetPoint("CENTER", stopBar, "CENTER", 0, 0)
    local left = UI.Fill(stopBar, "ARTWORK", COL.line, 1)
    left:SetHeight(1)
    left:SetPoint("TOPLEFT", stopBar, "LEFT")
    left:SetPoint("TOPRIGHT", stopBar.tx, "LEFT", -10, 0)
    local right = UI.Fill(stopBar, "ARTWORK", COL.line, 1)
    right:SetHeight(1)
    right:SetPoint("TOPLEFT", stopBar.tx, "RIGHT", 10, 0)
    right:SetPoint("TOPRIGHT", stopBar, "RIGHT")
    stopBar:Hide()

    local function EnsurePickBtn(idx)
        if pickBtns[idx] then return pickBtns[idx] end
        local b = CreateFrame("Button", nil, box)
        b:SetSize(28, 28)
        b.bg = UI.Fill(b, "BACKGROUND", COL.bg, 0.96)
        b.bg:SetAllPoints()
        b.ico = b:CreateTexture(nil, "ARTWORK")
        b.ico:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
        b.ico:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
        b.ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        if UI.IconVignette then b.vig = UI.IconVignette(b, b.ico, 1) end
        b.rim = UI.Border(b, COL.line, 1, "OVERLAY", 1)
        UI.ClickEntry(b, nil, Add)
        b:SetScript("OnEnter", function(self)
            UI.PaintBorder(self.rim, COL.menuMark, 1)
            if rawget(self, "entry") and UI.ShowTip then
                UI.ShowTip(self, ItemNameSafe(self.entry), L.TRK_AQ_LIST_TIP)
            end
        end)
        b:SetScript("OnLeave", function(self)
            UI.PaintBorder(self.rim, COL.line, 1)
            if UI.HideTip then UI.HideTip() end
        end)
        b:Hide()
        pickBtns[idx] = b
        return b
    end

    local function EnsureRow(idx)
        if rows[idx] then return rows[idx] end
        local r = CreateFrame("Frame", nil, box)
        r:SetHeight(28)
        r.bg = UI.Fill(r, "BACKGROUND", COL.menuRaised, 0.88)
        r.bg:SetAllPoints()
        r.rim = UI.Border(r, COL.line, 1, "BORDER", 1)

        r.num = WK.Text(r, "META", COL.dim, tostring(idx))
        r.num:SetPoint("CENTER", r, "LEFT", 14, 0)
        r.ico = r:CreateTexture(nil, "ARTWORK")
        r.ico:SetSize(20, 20)
        r.ico:SetPoint("LEFT", r, "LEFT", 28, 0)
        r.ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        if UI.IconVignette then r.icoVig = UI.IconVignette(r, r.ico, 1) end
        r.name = WK.Text(r, "BODY", COL.text, "")
        r.name:SetPoint("LEFT", r, "LEFT", 56, 0)
        r.name:SetPoint("RIGHT", r, "RIGHT", -174, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)

        local function MiniBtn(w, label, glyph, onClick)
            local b = CreateFrame("Button", nil, r)
            b:SetSize(w, 24)
            b.bg = UI.Fill(b, "BACKGROUND", COL.bg, 0.92)
            b.bg:SetAllPoints()
            b.rim = UI.Border(b, COL.line, 1, "OVERLAY", 1)
            b.tx = WK.Text(b, "META", COL.dim, label)
            b.tx:SetPoint("CENTER", b, "CENTER", 0, 0)
            b._glyph = glyph
            if glyph and UI.Control then
                local g = UI.Control(b, glyph, 16, nil, COL.dim)
                if g then b.tx:SetAlpha(0) end
            end
            b:SetScript("OnClick", onClick)
            b:SetScript("OnEnter", function(self)
                if self._dimmed then return end
                UI.Paint(self.bg, COL.hover, 0.96)
                UI.PaintBorder(self.rim, self._active and COL.accent or COL.edge2, 1)
                if self._glyph and UI.ControlTint then UI.ControlTint(self, COL.text) end
                if not self._glyph then UI.Tint(self.tx, self._active and COL.lit or COL.text) end
            end)
            b:SetScript("OnLeave", function(self)
                UI.Paint(self.bg, COL.bg, 0.92)
                UI.PaintBorder(self.rim, self._active and COL.accent or COL.line, 1)
                local col = self._dimmed and COL.muted or (self._active and COL.lit or COL.dim)
                if self._glyph and UI.ControlTint then UI.ControlTint(self, col) end
                if not self._glyph then UI.Tint(self.tx, col) end
            end)
            return b
        end
        r.del = MiniBtn(28, "x", "close", function() TRK.RemoveQueueItem(editSlot, idx, editSpec) end)
        r.del:SetPoint("RIGHT", r, "RIGHT", -6, 0)
        r.dn = MiniBtn(28, "v", "down", function() TRK.MoveQueueItem(editSlot, idx, 1, editSpec) end)
        r.dn:SetPoint("RIGHT", r.del, "LEFT", -4, 0)
        r.up = MiniBtn(28, "^", "up", function() TRK.MoveQueueItem(editSlot, idx, -1, editSpec) end)
        r.up:SetPoint("RIGHT", r.dn, "LEFT", -4, 0)
        r.stop = MiniBtn(60, L.TRK_AQ_STOP, nil, function() TRK.SetStopAt(editSlot, idx, editSpec) end)
        r.stop:SetPoint("RIGHT", r.up, "LEFT", -4, 0)

        rows[idx] = r
        return r
    end

    -- Footer actions below the list (1:1 with ConsumablesPage: Copy from..., ghost Clear, inline confirm bar).
    local actions = CreateFrame("Frame", nil, actWrap)
    actions:SetHeight(32)
    actions:SetPoint("TOPLEFT", actWrap, "TOPLEFT", 8, 0)
    actions:SetPoint("TOPRIGHT", actWrap, "TOPRIGHT", -8, 0)

    copyMenu = CreateFrame("Frame", nil, actions)
    copyMenu:SetFrameLevel(actions:GetFrameLevel() + 20)
    copyMenu.bg = UI.Fill(copyMenu, "BACKGROUND", COL.bg, 0.98)
    copyMenu.bg:SetAllPoints()
    UI.Border(copyMenu, COL.menuMark, 1, "BORDER", 0.9)
    copyMenu:Hide()

    local confirm = CreateFrame("Frame", nil, actWrap)
    confirm:SetPoint("TOPLEFT", actWrap, "TOPLEFT", 8, 0)
    confirm:SetPoint("BOTTOMRIGHT", actWrap, "BOTTOMRIGHT", -8, 4)
    confirm.question = WK.Body(confirm, "HINT", SIG.amber.text, "")
    confirm.question:SetPoint("LEFT", confirm, "LEFT", 0, 0)
    confirm.apply = kit.Button(confirm, L.TRK_CONFIRM_COPY, 132, true, function()
        local choice = pending
        if not choice or choice.target ~= editSpec then return end
        pending = nil
        if choice.source then TRK.CopySpec(choice.source, editSpec)
        else TRK.ClearQueueSlot(editSlot, editSpec) end
        RefreshAQ()
    end)
    if confirm.apply.SetPrimary then confirm.apply:SetPrimary(true, true) end
    confirm.apply:SetPoint("RIGHT", confirm, "RIGHT", 0, 0)
    confirm.cancel = kit.Button(confirm, L.TRK_CANCEL, 112, false, function()
        pending = nil
        RefreshAQ()
    end)
    confirm.cancel:SetPoint("RIGHT", confirm.apply, "LEFT", -8, 0)
    confirm:Hide()

    local function SpecLabelNow(key)
        return ns.Consumables and ns.Consumables.SpecLabel and ns.Consumables.SpecLabel(key) or tostring(key)
    end

    local function RequestChange(source)
        HideCopyMenu()
        if source then
            if not TRK.SpecInUse(editSpec) then
                TRK.CopySpec(source, editSpec)
                return
            end
            pending = { source = source, target = editSpec }
            confirm.question:SetText(L.TRK_COPY_TARGET:format(SpecLabelNow(editSpec)))
            confirm.apply.label:SetText(L.TRK_CONFIRM_COPY)
        else
            local cfg = TRK.EnsureSpecProfile(editSpec).queue[editSlot]
            if #cfg.items == 0 then return end
            pending = { source = nil, target = editSpec }
            local slotLabel = editSlot == 13 and L.TRK_SLOT1 or L.TRK_SLOT2
            confirm.question:SetText(L.TRK_CLEAR_TARGET:format(slotLabel))
            confirm.apply.label:SetText(L.TRK_CONFIRM_CLEAR)
        end
        RefreshAQ()
    end

    local copyRows = {}
    for i = 1, MAX_TABS do
        local cb = CreateFrame("Button", nil, copyMenu)
        cb:SetHeight(32)
        cb:SetPoint("TOPLEFT", copyMenu, "TOPLEFT", 4, -(4 + (i - 1) * 34))
        cb:SetPoint("TOPRIGHT", copyMenu, "TOPRIGHT", -4, -(4 + (i - 1) * 34))
        cb.bg = UI.Fill(cb, "BACKGROUND", COL.menuRaised, 0.6)
        cb.bg:SetAllPoints()
        cb.ico = cb:CreateTexture(nil, "ARTWORK")
        cb.ico:SetSize(20, 20)
        cb.ico:SetPoint("LEFT", cb, "LEFT", 6, 0)
        cb.ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        cb.lbl = WK.Text(cb, "META", COL.text, "")
        cb.lbl:SetPoint("LEFT", cb.ico, "RIGHT", 6, 0)
        cb.lbl:SetPoint("RIGHT", cb, "RIGHT", -6, 0)
        cb.lbl:SetJustifyH("LEFT")
        cb:SetScript("OnEnter", function(self) UI.Paint(self.bg, COL.selected, 1) end)
        cb:SetScript("OnLeave", function(self) UI.Paint(self.bg, COL.menuRaised, 0.6) end)
        cb:SetScript("OnClick", function(self)
            if self._srcKey then RequestChange(self._srcKey) end
        end)
        cb:Hide()
        copyRows[i] = cb
    end

    local function CopySources()
        local out = {}
        for _, ch in ipairs(TRK.SpecChoices()) do
            if ch.key ~= editSpec and (ch.count > 0 or TRK.SpecInUse(ch.key)) then
                out[#out + 1] = ch
            end
        end
        return out
    end

    local copyBtn
    copyBtn = kit.Button(actions, L.TRK_COPY_BTN, 156, false, function()
        if copyMenu:IsShown() then copyMenu:Hide(); return end
        local sources = CopySources()
        if #sources == 0 then return end
        local shown = math.min(#sources, MAX_TABS)
        for i = 1, MAX_TABS do
            local cb = copyRows[i]
            local src = sources[i]
            if src and i <= shown then
                cb._srcKey = src.key
                cb.ico:SetTexture(ns.Consumables.SpecIcon(src.key))
                cb.lbl:SetText(src.count > 0 and L.TRK_COPY_ITEM_FMT:format(src.label, src.count) or src.label)
                cb:Show()
            else
                cb._srcKey = nil
                cb:Hide()
            end
        end
        copyMenu:SetSize(264, 8 + shown * 34 - 2)
        copyMenu:ClearAllPoints()
        copyMenu:SetPoint("BOTTOMLEFT", copyBtn, "TOPLEFT", 0, 4)
        copyMenu:Show()
    end)
    copyBtn:SetPoint("LEFT", actions, "LEFT", 0, 0)
    UI.Action(copyBtn, "copy")
    copyBtn:HookScript("OnEnter", function(self)
        if UI.ShowTip then UI.ShowTip(self, L.TRK_COPY_BTN, self._tip or L.TRK_COPY_TIP) end
    end)

    local clearBtn = kit.Button(actions, L.TRK_CLEAR_BTN, 104, false, function()
        RequestChange(nil)
    end)
    clearBtn:SetPoint("LEFT", copyBtn, "RIGHT", 8, 0)
    if clearBtn.SetGhost then clearBtn:SetGhost(true) end

    local hidBtn = kit.Button(hidRow, L.TRK_RESET_HIDDEN:format(0), 172, false, function()
        TRK.ClearHidden(editSpec)
    end, L.TRK_RESET_HIDDEN_TIP)
    hidRow.control, page._trkHidBtn = hidBtn, hidBtn

    local function SetEntry(button, id)
        local before = rawget(button, "entry")
        if before ~= id then
            if before then UI.HideTip(button) end
            button.entry = id
        end
    end

    RefreshAQ = function(fitting)
        local kbOn = TRK.IsQuickBind and TRK.IsQuickBind() or false
        quickBindBtn.label:SetText(kbOn and L.TRK_KB_STOP or L.TRK_KB_BTN)
        if quickBindBtn.SetPrimary then quickBindBtn:SetPrimary(kbOn) end
        UI.Action(quickBindBtn, kbOn and "check" or "keyboard")

        local active, choices = TRK.SpecKey(), TRK.SpecChoices()
        local found = false
        for _, ch in ipairs(choices) do found = found or ch.key == editSpec end
        if active ~= lastSpec or not found then
            pending = nil
            HideCopyMenu()
            editSpec, lastSpec, pickPage = active, active, 1
        end
        page._trkEditSpec = editSpec
        PaintSpecs(choices, editSpec)

        local hidden = TRK.HiddenCount(editSpec)
        hidBtn.label:SetText(L.TRK_RESET_HIDDEN:format(hidden))

        local sp = TRK.EnsureSpecProfile(editSpec)
        local cfg = sp.queue[editSlot]
        local maximum = TRK.CONST.MAX_QUEUE
        local n = math.min(#cfg.items, maximum)
        local have = {}
        for i = 1, #cfg.items do have[cfg.items[i]] = true end
        ctrlRow.label:SetText(editSlot == 13 and L.TRK_AQ_SLOT13 or L.TRK_AQ_SLOT14)
        countFs:SetText(("%d / %d"):format(n, maximum))
        if enToggle.Refresh then enToggle:Refresh() end
        if slotSeg.Refresh then slotSeg:Refresh() end

        if n == 0 and pending and not pending.source then pending = nil end
        local footerH = 36
        actions:SetShown(not pending)
        confirm:SetShown(pending ~= nil)
        if pending then
            WK.FitButton(confirm.apply)
            local width = WK.InnerWidth() - confirm.apply:GetWidth() - confirm.cancel:GetWidth() - 24
            footerH = math.max(footerH, WK.TextHeight(confirm.question, width, WK.WIN.HINT) + 12)
        end
        actWrap.dynamicHeight = footerH
        actWrap:SetHeight(footerH)

        clearBtn:SetAlpha(n > 0 and 1 or 0.4)
        local sources = CopySources()
        copyBtn:SetAlpha(#sources > 0 and 1 or 0.4)
        copyBtn._tip = #sources > 0 and L.TRK_COPY_TIP or L.TRK_COPY_EMPTY_TIP
        if #sources == 0 then HideCopyMenu() end

        -- Collect unique available trinkets (equipped + bags) not yet in this slot's list for 1-click picking.
        local avail, seenAvail = {}, {}
        local function Offer(id)
            if id and not have[id] and not seenAvail[id] then
                seenAvail[id] = true
                avail[#avail + 1] = id
            end
        end
        if n < maximum then
            Offer(TRK.EquippedID(13))
            Offer(TRK.EquippedID(14))
            local bags = TRK.ScanBags(false)
            for i = 1, #bags do Offer(bags[i].itemID) end
        end

        local y
        if n == 0 then
            emptyFs:Show()
            stopBar:Hide()
            for i = 1, #rows do rows[i]:Hide() end
            local h = math.max(36, WK.TextHeight(emptyFs, WK.InnerWidth() - 28, WK.WIN.HINT) + 12)
            emptyFs:ClearAllPoints()
            emptyFs:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -8)
            y = h
        else
            emptyFs:Hide()
            stopBar:Hide()
            y = 6
            for i = 1, n do
                local r = EnsureRow(i)
                local id = cfg.items[i]
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", box, "TOPLEFT", 6, -y)
                r:SetPoint("TOPRIGHT", box, "TOPRIGHT", -6, -y)
                r.num:SetText(tostring(i))
                r.ico:SetTexture(ItemIconSafe(id))
                r.name:SetText(ItemNameSafe(id))
                local isStop = cfg.stopAt == i
                r.stop._active = isStop
                UI.PaintBorder(r.stop.rim, isStop and COL.accent or COL.line, 1)
                UI.Tint(r.stop.tx, isStop and COL.lit or COL.dim)
                r.up._dimmed = (i == 1)
                r.dn._dimmed = (i == n)
                r.up:SetEnabled(i > 1)
                r.dn:SetEnabled(i < n)
                r.up:SetAlpha(i == 1 and 0.35 or 1)
                r.dn:SetAlpha(i == n and 0.35 or 1)
                local belowStop = cfg.stopAt > 0 and i > cfg.stopAt
                r:SetAlpha(belowStop and 0.72 or 1)
                r:Show()
                y = y + 32
                if isStop then
                    stopBar:ClearAllPoints()
                    stopBar:SetPoint("TOPLEFT", box, "TOPLEFT", 6, -y)
                    stopBar:SetPoint("TOPRIGHT", box, "TOPRIGHT", -6, -y)
                    stopBar:Show()
                    y = y + 20
                end
            end
            for i = n + 1, #rows do rows[i]:Hide() end
        end

        local offset, pickN, current, pages = TRK.PageItems(#avail, TRK.CONST.LIST_ROWS, pickPage)
        pickPage = current
        if pages > 1 and not TRK.pickPager then
            TRK.pickPager = TRK.PageBar(box, function(step)
                pickPage = pickPage + step
                RefreshAQ()
            end)
            WK.Font(WK.Track(TRK.pickPager.label, "META"), "META")
        end
        if TRK.pickPager then TRK.pickPager:Fit(current, pages) end
        if pickN > 0 then
            y = y + 4
            pickHead:ClearAllPoints()
            pickHead:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -y)
            pickHead:Show()
            y = y + 20
            for i = 1, pickN do
                local pb = EnsurePickBtn(i)
                SetEntry(pb, avail[offset + i])
                pb.ico:SetTexture(ItemIconSafe(pb.entry))
                pb:ClearAllPoints()
                pb:SetPoint("TOPLEFT", box, "TOPLEFT", 10 + (i - 1) * 34, -y)
                pb:Show()
            end
            if pages > 1 then
                TRK.pickPager:ClearAllPoints()
                TRK.pickPager:SetPoint("TOPRIGHT", box, "TOPRIGHT", -10, -y - 2)
            end
            y = y + 34
        else
            pickHead:Hide()
        end
        for i = pickN + 1, #pickBtns do
            SetEntry(pickBtns[i], nil)
            pickBtns[i]:Hide()
        end

        box:SetHeight(y + 4)
        wrap.dynamicHeight = y + 10
        wrap:SetHeight(y + 10)
        if kit.Relayout and not fitting then kit.Relayout(page) end
    end

    wrap.Refresh = RefreshAQ
    page._trkRefreshAQ = RefreshAQ
    page._trkCopyBtn, page._trkCopyMenu, page._trkCopyRows = copyBtn, copyMenu, copyRows
    page._trkClearBtn, page._trkConfirm, page._trkQuickBindBtn = clearBtn, confirm, quickBindBtn
    page.FitContents = function() RefreshAQ(true) end
    local function RefreshAll()
        RefreshAQ()
        if page._trkRefreshExtras then page._trkRefreshExtras() end
    end
    TRK.OnListChange(function(editedSpec)
        if pending and (editedSpec == pending.source or editedSpec == pending.target) then pending = nil end
        if page:IsVisible() then RefreshAll() end
    end)
    page:HookScript("OnShow", function()
        pending = nil
        HideCopyMenu()
        editSpec, pickPage = TRK.SpecKey(), 1
        page._trkEditSpec = editSpec
        RefreshAll()
    end)
    page:HookScript("OnHide", function()
        pending = nil
        HideCopyMenu()
    end)
    RefreshAQ(true)
end

-- ---------------------------------------------------------------------------------------------
-- Register standalone ALL CLASSES -> Trinket Menu page (order = 19, right beside Consumables)
-- ---------------------------------------------------------------------------------------------
S.Page({
    key = "trinkets",
    group = "all",
    name = L.TRK_PAGE,
    sub = L.TRK_PAGE_SUB,
    module = m,
    order = 19,
    icon = "INV_Jewelry_Talisman_01",
    sample = TRK.Sample,
    build = function(page, kit)
        local L2 = kit.L
        local WK = ns.WinKit

        -- Primary task first: Priority List (1:1 layout with ConsumablesPage).
        local head = WK.IndexRow(page, L2.TRK_AQ_LIST, L2.TRK_AQ_LIST_TIP)
        head.setting = "trinketMenu"
        head.searchItem.section = L2.TRK_AQ_LIST .. " · " .. L2.TRK_KB_BTN
        local strip = CreateFrame("Frame", nil, page)
        kit.Place(page, strip, 40)
        local ctrl = WK.IndexRow(page, L2.TRK_AQ_SLOT13, L2.TRK_AQ_TIP)
        ctrl.setting = "trinketPreSwap30"
        ctrl.dimBy = Off
        local wrap = CreateFrame("Frame", nil, page)
        wrap:SetHeight(48)
        wrap.dynamicHeight = 48
        kit.Place(page, wrap, 48)
        local actWrap = CreateFrame("Frame", nil, page)
        actWrap:SetHeight(36)
        actWrap.dynamicHeight = 36
        kit.Place(page, actWrap, 36)

        -- Left column: Keys & Riding (mount sub-options appear only while Mount Trinket is enabled).
        kit.Heading(page, L2.TRK_SEC_KEYS_MOUNT).column = 1
        kit.KeybindRow(page, TRK.BIND_13, L2.TRK_BIND_13, L2.TRK_BIND_TIP).dimBy = Off
        kit.KeybindRow(page, TRK.BIND_14, L2.TRK_BIND_14, L2.TRK_BIND_TIP).dimBy = Off
        kit.ToggleRow(page, "trinketMountSwap", L2.TRK_MOUNT_SWAP, L2.TRK_MOUNT_SWAP_TIP).dimBy = Off
        kit.SegmentRow(page, "trinketMountSlot", L2.TRK_MOUNT_SLOT, L2.TRK_MOUNT_SLOT_TIP, 220, {
            { 13, L2.TRK_SLOT1 },
            { 14, L2.TRK_SLOT2 },
        }, false, nil, MountOn).dimBy = Off
        kit.ToggleRow(page, "trinketMountNoInst", L2.TRK_MOUNT_NOINST,
            L2.TRK_MOUNT_NOINST_TIP .. "\n" .. L2.TRK_GUARD_NOTE, nil, MountOn).dimBy = Off

        local mPickRow = kit.Row(page, L2.TRK_MOUNT_PICK, L2.TRK_MOUNT_PICK_TIP, nil, MountOn)
        local mResetBtn = kit.Button(mPickRow, L2.TRK_MOUNT_RESET, 72, false, function()
            TRK.SetMountItem(0)
            if mPickRow.Refresh then mPickRow:Refresh() end
        end)
        local mUseBtn = kit.Button(mPickRow, L2.TRK_MOUNT_USE_EQ, 148, false, function()
            local slot = (Db().trinketMountSlot == 13) and 13 or 14
            local id = TRK.EquippedID(slot)
            if id then TRK.SetMountItem(id) end
            if mPickRow.Refresh then mPickRow:Refresh() end
        end)
        mPickRow.control = mUseBtn
        mPickRow.sideButton = mResetBtn
        mPickRow.dimBy = Off
        mPickRow.Refresh = function(self)
            local id = TRK.GetMountItem()
            self.label:SetText(L2.TRK_MOUNT_PICK .. ": " .. (id > 0 and ItemNameSafe(id) or L2.TRK_MOUNT_AUTO))
        end
        mPickRow:Refresh()

        -- Right column: Look & List (icon size lives centrally under Layout > Sizes; Hidden row only when > 0).
        kit.Heading(page, L2.TRK_SEC_LOOK).column = 2
        kit.SegmentRow(page, "trinketLayout", L2.TRK_LAYOUT, L2.TRK_LAYOUT_TIP, 210, {
            { "row", L2.TRK_LAYOUT_ROW },
            { "col", L2.TRK_LAYOUT_COL },
        }).dimBy = Off
        kit.SegmentRow(page, "trinketFlyoutTrigger", L2.TRK_TRIGGER, L2.TRK_TRIGGER_TIP, 286, {
            { "hover", L2.TRK_TRIG_HOVER },
            { "click", L2.TRK_TRIG_CLICK },
            { "shift", L2.TRK_TRIG_SHIFT },
        }).dimBy = Off
        kit.SegmentRow(page, "trinketFlyoutView", L2.TRK_VIEW, L2.TRK_VIEW_TIP, 250, {
            { "grid", L2.TRK_VIEW_GRID },
            { "list", L2.TRK_VIEW_LIST },
        }).dimBy = Off
        kit.ToggleRow(page, "trinketPreSwap30", L2.TRK_PRESWAP, L2.TRK_PRESWAP_TIP).dimBy = Off
        local hidRow = WK.IndexRow(page, L2.TRK_HIDDEN, L2.TRK_RESET_HIDDEN_TIP, nil, function()
            return TRK.HiddenCount(rawget(page, "_trkEditSpec") or TRK.SpecKey()) > 0
        end)
        hidRow.dimBy = Off

        WK.OnVisit(page, function()
            FillAutoQueue(page, kit, head, strip, ctrl, wrap, actWrap, hidRow)
        end)

        page._trkRefreshExtras = function()
            if mPickRow.Refresh then mPickRow:Refresh() end
        end
        page._trkRefreshExtras()
    end,
})

return TRK
