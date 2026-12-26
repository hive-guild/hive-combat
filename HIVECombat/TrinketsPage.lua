-- TrinketsPage.lua: the ALL CLASSES -> Trinket Menu options page with the Auto-Queue and Preset editor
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

local function Db() return ns.db or ns.DEFAULTS end
local function Off() return not TRK.Enabled() end
local function PxFormat(v) return ("%d px"):format(math.floor(v + 0.5)) end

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
local function BuildAutoQueueEditor(page, kit)
    local COL, SIG = UI.COLOR, UI.SIGNAL
    local editSlot = 13
    local editSpec, lastSpec = TRK.SpecKey(), TRK.SpecKey()
    local copyFrom, copyToken = nil, 0   -- a copy that would replace something waits for a second click

    local strip, specBar, specTabs, PaintSpecs = ns.Consumables.SpecStrip(page, function(key)
        editSpec, copyFrom = key, nil
        page._trkRefreshAQ()
    end, L.TRK_SPEC_TAB_ACTIVE, L.TRK_SPEC_TAB_TIP)
    kit.Place(page, strip, 40)
    page._trkSpecBar, page._trkSpecTabs = specBar, specTabs

    -- Slot selector + On/Off switch + Add/Clear actions
    local ctrlRow = kit.Row(page, L.TRK_AQ_SLOT13, L.TRK_AQ_TIP)
    local slotSeg = ns.WinKit.Segments(ctrlRow, 172, {
        { 13, L.TRK_SLOT1 },
        { 14, L.TRK_SLOT2 },
    }, function() return editSlot end, function(v)
        editSlot = v
        if page._trkRefreshAQ then page._trkRefreshAQ() end
    end)
    local enToggle = kit.Toggle(ctrlRow, function()
        local sp = TRK.EnsureSpecProfile(editSpec)
        return sp.queue[editSlot].enabled == true
    end, function(on)
        TRK.SetAutoQueueEnabled(editSlot, on, editSpec)
    end)
    ctrlRow.control = enToggle
    ctrlRow.sideButton = slotSeg
    ctrlRow.setting = "trinketPreSwap30"
    ctrlRow.dimBy = Off

    local actRow = kit.Row(page, L.TRK_AQ_LIST, L.TRK_AQ_LIST_TIP)
    local addBagBtn = kit.Button(actRow, L.TRK_AQ_ADD_BAG, 152, false, function()
        local bags = TRK.ScanBags(true)
        local sp = TRK.EnsureSpecProfile(editSpec)
        local cfg = sp.queue[editSlot]
        local have = {}
        for i = 1, #cfg.items do have[cfg.items[i]] = true end
        for i = 1, #bags do
            if not have[bags[i].itemID] then
                TRK.AddQueueItem(editSlot, bags[i].itemID, editSpec)
                break
            end
        end
    end)
    local addEqBtn = kit.Button(actRow, L.TRK_AQ_ADD_EQUIP, 148, false, function()
        local fn = _G.GetInventoryItemID
        if type(fn) ~= "function" then return end
        local ok, id = pcall(fn, "player", editSlot)
        if ok and type(id) == "number" and id > 0 then
            TRK.AddQueueItem(editSlot, id, editSpec)
        end
    end)
    local clrBtn = kit.Button(actRow, L.TRK_AQ_CLEAR, 98, false, function()
        TRK.ClearQueueSlot(editSlot, editSpec)
    end)
    actRow.control = addEqBtn
    actRow.sideButton = addBagBtn
    actRow.auxButton = clrBtn
    actRow.wide = true
    actRow.dimBy = Off

    -- Dynamic list container (reuses row frames across refreshes)
    local wrap = CreateFrame("Frame", nil, page)
    wrap:SetHeight(48)
    wrap.dynamicHeight = 48
    kit.Place(page, wrap, 48)

    local box = CreateFrame("Frame", nil, wrap)
    box:SetPoint("TOPLEFT", wrap, "TOPLEFT", 8, -2)
    box:SetPoint("TOPRIGHT", wrap, "TOPRIGHT", -8, -2)
    box.bg = UI.Fill(box, "BACKGROUND", COL.inset, 0.95)
    box.bg:SetAllPoints()
    UI.Border(box, COL.line, 1, "BORDER", 1)

    local WK = ns.WinKit
    local emptyFs = WK.Body(box, "HINT", COL.dim, L.TRK_AQ_EMPTY)
    emptyFs:SetPoint("LEFT", box, "LEFT", 10, 0)
    box.emptyFs = emptyFs

    local rows = {}
    local pickBtns = {}
    local pickHead = UI.Text(box, UI.TYPE.MICRO, COL.muted, L.TRK_AQ_PICK_HINT)
    pickHead:Hide()

    local stopBar = CreateFrame("Frame", nil, box)
    stopBar:SetHeight(16)
    stopBar.line = UI.Fill(stopBar, "ARTWORK", SIG.amber.line, 0.65)
    stopBar.line:SetPoint("LEFT", stopBar, "LEFT", 8, 0)
    stopBar.line:SetPoint("RIGHT", stopBar, "RIGHT", -8, 0)
    stopBar.line:SetHeight(1)
    stopBar.tx = UI.Text(stopBar, UI.TYPE.MICRO, SIG.amber.text, L.TRK_AQ_STOP_LABEL)
    stopBar.tx:SetPoint("CENTER", stopBar, "CENTER", 0, 0)
    stopBar:Hide()

    local function EnsurePickBtn(idx)
        if pickBtns[idx] then return pickBtns[idx] end
        local b = CreateFrame("Button", nil, box)
        b:SetSize(24, 24)
        b.bg = UI.Fill(b, "BACKGROUND", COL.bg, 0.96)
        b.bg:SetAllPoints()
        b.ico = b:CreateTexture(nil, "ARTWORK")
        b.ico:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
        b.ico:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
        b.ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        if UI.IconVignette then b.vig = UI.IconVignette(b, b.ico, 1) end
        b.rim = UI.Border(b, COL.line, 1, "OVERLAY", 1)
        b:SetScript("OnClick", function(self)
            if self._itemID then TRK.AddQueueItem(editSlot, self._itemID, editSpec) end
        end)
        b:SetScript("OnEnter", function(self)
            UI.PaintBorder(self.rim, SIG.now.line, 1)
            if self._itemID and UI.ShowTip then
                UI.ShowTip(self, ItemNameSafe(self._itemID), L.TRK_AQ_LIST_TIP)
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
        r.bg = UI.Fill(r, "BACKGROUND", COL.raised, 0.88)
        r.bg:SetAllPoints()
        r.rim = UI.Border(r, COL.line, 1, "BORDER", 1)

        r.num = UI.Text(r, UI.TYPE.MICRO, COL.muted, tostring(idx))
        r.num:SetPoint("LEFT", r, "LEFT", 8, 0)
        r.ico = r:CreateTexture(nil, "ARTWORK")
        r.ico:SetSize(20, 20)
        r.ico:SetPoint("LEFT", r, "LEFT", 24, 0)
        r.ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        if UI.IconVignette then r.icoVig = UI.IconVignette(r, r.ico, 1) end
        r.name = UI.Text(r, UI.TYPE.MICRO, COL.text, "")
        r.name:SetPoint("LEFT", r, "LEFT", 50, 0)
        r.name:SetPoint("RIGHT", r, "RIGHT", -150, 0)
        r.name:SetJustifyH("LEFT")

        local function MiniBtn(w, label, glyph, onClick)
            local b = CreateFrame("Button", nil, r)
            b:SetSize(w, 20)
            b.bg = UI.Fill(b, "BACKGROUND", COL.bg, 0.92)
            b.bg:SetAllPoints()
            b.rim = UI.Border(b, COL.line, 1, "OVERLAY", 1)
            b.tx = UI.Text(b, UI.TYPE.MICRO, COL.dim, label)
            b.tx:SetPoint("CENTER", b, "CENTER", 0, 0)
            b._glyph = glyph
            if glyph and UI.Control then
                local g = UI.Control(b, glyph, 12, nil, COL.dim)
                if g then b.tx:SetAlpha(0) end
            end
            b:SetScript("OnClick", onClick)
            b:SetScript("OnEnter", function(self)
                if self._dimmed then return end
                UI.Paint(self.bg, COL.hover, 0.96)
                UI.PaintBorder(self.rim, self._active and SIG.amber.line or COL.edge2, 1)
                if self._glyph and UI.ControlTint then UI.ControlTint(self, COL.text) end
                if not self._glyph then UI.Tint(self.tx, self._active and SIG.amber.text or COL.text) end
            end)
            b:SetScript("OnLeave", function(self)
                UI.Paint(self.bg, COL.bg, 0.92)
                UI.PaintBorder(self.rim, self._active and SIG.amber.line or COL.line, 1)
                local col = self._dimmed and COL.muted or (self._active and SIG.amber.text or COL.dim)
                if self._glyph and UI.ControlTint then UI.ControlTint(self, col) end
                if not self._glyph then UI.Tint(self.tx, col) end
            end)
            return b
        end
        r.del = MiniBtn(24, "x", "close", function() TRK.RemoveQueueItem(editSlot, idx, editSpec) end)
        r.del:SetPoint("RIGHT", r, "RIGHT", -6, 0)
        r.dn = MiniBtn(24, "v", "down", function() TRK.MoveQueueItem(editSlot, idx, 1, editSpec) end)
        r.dn:SetPoint("RIGHT", r.del, "LEFT", -4, 0)
        r.up = MiniBtn(24, "^", "up", function() TRK.MoveQueueItem(editSlot, idx, -1, editSpec) end)
        r.up:SetPoint("RIGHT", r.dn, "LEFT", -4, 0)
        r.stop = MiniBtn(52, L.TRK_AQ_STOP, nil, function() TRK.SetStopAt(editSlot, idx, editSpec) end)
        r.stop:SetPoint("RIGHT", r.up, "LEFT", -4, 0)

        rows[idx] = r
        return r
    end

    -- The class's other specs as icons: a click takes over what the picked one has.
    local copyRow = kit.Row(page, L.TRK_COPY, L.TRK_COPY_TIP)
    local copyBox = CreateFrame("Frame", nil, copyRow)
    copyBox:SetHeight(28)
    copyRow.control = copyBox
    copyRow.dimBy = Off
    local copyBtns = {}
    page._trkCopyBtns, page._trkCopyRow = copyBtns, copyRow
    local function EnsureCopyBtn(i)
        if copyBtns[i] then return copyBtns[i] end
        local b = CreateFrame("Button", nil, copyBox)
        b:SetSize(28, 28)
        b:SetPoint("RIGHT", copyBox, "RIGHT", -(i - 1) * 34, 0)
        b.ico = b:CreateTexture(nil, "ARTWORK")
        b.ico:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
        b.ico:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
        b.ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.rim = UI.Border(b, COL.line, 1, "OVERLAY", 1)
        b:SetScript("OnClick", function(self)
            if copyFrom ~= self._specKey and TRK.SpecInUse(editSpec) then
                copyFrom, copyToken = self._specKey, copyToken + 1
                local token = copyToken
                ns.After(4, function()
                    if token == copyToken and copyFrom then
                        copyFrom = nil
                        if page:IsShown() then page._trkRefreshAQ() end
                    end
                end)
                page._trkRefreshAQ()
                if UI.ShowTip then UI.ShowTip(self, self._label, L.TRK_COPY_AGAIN) end
                return
            end
            copyFrom = nil
            TRK.CopySpec(self._specKey, editSpec)
        end)
        b:SetScript("OnEnter", function(self)
            UI.PaintBorder(self.rim, SIG.now.line, 1)
            if UI.ShowTip then
                UI.ShowTip(self, self._label, copyFrom == self._specKey and L.TRK_COPY_AGAIN or L.TRK_COPY_TIP)
            end
        end)
        b:SetScript("OnLeave", function(self)
            UI.PaintBorder(self.rim, copyFrom == self._specKey and SIG.amber.line or COL.line, 1)
            if UI.HideTip then UI.HideTip() end
        end)
        copyBtns[i] = b
        return b
    end

    local hidRow = kit.Row(page, L.TRK_HIDDEN, L.TRK_RESET_HIDDEN_TIP)
    local hidBtn = kit.Button(hidRow, L.TRK_RESET_HIDDEN:format(0), 172, false, function()
        TRK.ClearHidden(editSpec)
    end, L.TRK_RESET_HIDDEN_TIP)
    hidRow.control, page._trkHidBtn = hidBtn, hidBtn
    hidRow.dimBy = Off

    local function RefreshSpecs()
        local active, choices = TRK.SpecKey(), TRK.SpecChoices()
        local found = false
        for _, ch in ipairs(choices) do found = found or ch.key == editSpec end
        if active ~= lastSpec or not found then editSpec, lastSpec, copyFrom = active, active, nil end
        PaintSpecs(choices, editSpec)
        local n, label = 0, nil
        for i = #choices, 1, -1 do
            local ch = choices[i]
            if ch.key == editSpec then
                label = ch.label
            else
                n = n + 1
                local b = EnsureCopyBtn(n)
                b._specKey, b._label = ch.key, ch.label
                b.ico:SetTexture(ns.Consumables.SpecIcon(ch.key))
                UI.PaintBorder(b.rim, copyFrom == ch.key and SIG.amber.line or COL.line, 1)
                b:Show()
            end
        end
        for i = n + 1, #copyBtns do copyBtns[i]:Hide() end
        copyBox:SetWidth(math.max(28, n * 34 - 6))
        hidBtn.label:SetText(L.TRK_RESET_HIDDEN:format(TRK.HiddenCount(editSpec)))
        copyRow.label:SetText(copyFrom and L.TRK_COPY_SURE:format(label or "") or L.TRK_COPY)
    end

    local function RefreshAQ()
        RefreshSpecs()
        local sp = TRK.EnsureSpecProfile(editSpec)
        local cfg = sp.queue[editSlot]
        local n = math.min(#cfg.items, 12)
        local have = {}
        for i = 1, #cfg.items do have[cfg.items[i]] = true end
        ctrlRow.label:SetText(editSlot == 13 and L.TRK_AQ_SLOT13 or L.TRK_AQ_SLOT14)
        if enToggle.Refresh then enToggle:Refresh() end
        if slotSeg.Refresh then slotSeg:Refresh() end

        -- Collect unique available trinkets (equipped + bags) not yet in this slot's Auto-Queue for 1-click picking
        local avail = {}
        local seenAvail = {}
        local getEq = _G.GetInventoryItemID
        if type(getEq) == "function" then
            for _, eqSlot in ipairs({ 13, 14 }) do
                local ok, id = pcall(getEq, "player", eqSlot)
                if ok and type(id) == "number" and id > 0 and not have[id] and not seenAvail[id] then
                    seenAvail[id] = true
                    avail[#avail + 1] = id
                end
            end
        end
        local bags = TRK.ScanBags(false)
        for i = 1, #bags do
            local id = bags[i].itemID
            if id and id > 0 and not have[id] and not seenAvail[id] then
                seenAvail[id] = true
                avail[#avail + 1] = id
            end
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
                UI.PaintBorder(r.stop.rim, isStop and SIG.amber.line or COL.line, 1)
                UI.Tint(r.stop.tx, isStop and SIG.amber.text or COL.dim)
                r.up._dimmed = (i == 1)
                r.dn._dimmed = (i == n)
                r.up:SetAlpha(i == 1 and 0.35 or 1)
                r.dn:SetAlpha(i == n and 0.35 or 1)
                local belowStop = cfg.stopAt > 0 and i > cfg.stopAt
                r:SetAlpha(belowStop and 0.55 or 1)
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

        local pickN = math.min(#avail, 12)
        if pickN > 0 then
            y = y + 4
            pickHead:ClearAllPoints()
            pickHead:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -y)
            pickHead:Show()
            y = y + 16
            for i = 1, pickN do
                local pb = EnsurePickBtn(i)
                pb._itemID = avail[i]
                pb.ico:SetTexture(ItemIconSafe(avail[i]))
                pb:ClearAllPoints()
                pb:SetPoint("TOPLEFT", box, "TOPLEFT", 10 + (i - 1) * 28, -y)
                pb:Show()
            end
            y = y + 28
        else
            pickHead:Hide()
        end
        for i = pickN + 1, #pickBtns do pickBtns[i]:Hide() end

        box:SetHeight(y + 4)
        wrap.dynamicHeight = y + 10
        wrap:SetHeight(y + 10)
        wrap:SetAlpha(Off() and 0.45 or 1)
        if kit.Relayout then kit.Relayout(page) end
    end

    wrap.Refresh = RefreshAQ
    page._trkRefreshAQ = RefreshAQ
    page.FitContents = RefreshAQ   -- another menu text size: the empty text may need a second line
    local function RefreshAll()
        RefreshAQ()
        if page._trkRefreshExtras then page._trkRefreshExtras() end
    end
    TRK.OnListChange(function()
        if page:IsShown() then RefreshAll() end
    end)
    page:HookScript("OnShow", function()
        editSpec, copyFrom = TRK.SpecKey(), nil
        RefreshAll()
    end)
    RefreshAQ()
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

        -- Keys and Riding share the left column, as high together as Look & List beside them; the lists go across below.
        kit.Heading(page, L2.TRK_SEC_MAIN, "INV_Misc_Key_03")
        -- Dedicated Hotkey rows for BOTH trinket slots (synced with Quick bind & WoW Key Bindings)
        kit.KeybindRow(page, TRK.BIND_13, L2.TRK_BIND_13, L2.TRK_BIND_TIP).dimBy = Off
        kit.KeybindRow(page, TRK.BIND_14, L2.TRK_BIND_14, L2.TRK_BIND_TIP).dimBy = Off
        local main = kit.Row(page, L2.TRK_KB_BTN, L2.TRK_KB_TIP)
        local kb = kit.Button(main, L2.TRK_KB_START, 196, false, function()
            if TRK.ToggleQuickBind then TRK.ToggleQuickBind() end
        end, L2.TRK_KB_TIP)
        main.control, main.setting = kb, "trinketMenu"

        kit.Heading(page, L2.TRK_SEC_LOOK, "INV_Jewelry_Talisman_01")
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
        kit.SliderRow(page, "trinketSlotSize", L2.TRK_SLOT_SIZE, L2.TRK_SLOT_SIZE_TIP, 36, 48, 4, PxFormat, true).dimBy = Off
        kit.SliderRow(page, "trinketGap", L2.TRK_GAP, L2.TRK_GAP_TIP, 0, 20, 1, PxFormat, true).dimBy = Off
        kit.ToggleRow(page, "trinketBg", L2.TRK_BG, L2.TRK_BG_TIP).dimBy = Off
        kit.ToggleRow(page, "trinketShowBuff", L2.TRK_SHOW_BUFF, L2.TRK_SHOW_BUFF_TIP).dimBy = Off
        kit.ToggleRow(page, "trinketShowEquipCd", L2.TRK_SHOW_EQ, L2.TRK_SHOW_EQ_TIP).dimBy = Off
        kit.ToggleRow(page, "trinketShowReady", L2.TRK_SHOW_READY, L2.TRK_SHOW_READY_TIP).dimBy = Off

        kit.Heading(page, L2.TRK_SEC_MOUNT, "INV_Misc_PocketWatch_01")
        kit.ToggleRow(page, "trinketMountSwap", L2.TRK_MOUNT_SWAP, L2.TRK_MOUNT_SWAP_TIP).dimBy = Off
        kit.SegmentRow(page, "trinketMountSlot", L2.TRK_MOUNT_SLOT, L2.TRK_MOUNT_SLOT_TIP, 220, {
            { 13, L2.TRK_SLOT1 },
            { 14, L2.TRK_SLOT2 },
        }).dimBy = function() return Off() or Db().trinketMountSwap ~= true end
        kit.ToggleRow(page, "trinketMountNoInst", L2.TRK_MOUNT_NOINST,
            L2.TRK_MOUNT_NOINST_TIP .. "\n" .. L2.TRK_GUARD_NOTE).dimBy = function()
            return Off() or Db().trinketMountSwap ~= true
        end

        local mPickRow = kit.Row(page, L2.TRK_MOUNT_PICK, L2.TRK_MOUNT_PICK_TIP)
        local mResetBtn = kit.Button(mPickRow, L2.TRK_MOUNT_RESET, 72, false, function()
            TRK.SetMountItem(0)
            if mPickRow.Refresh then mPickRow:Refresh() end
        end)
        local mUseBtn = kit.Button(mPickRow, L2.TRK_MOUNT_USE_EQ, 148, false, function()
            local slot = (Db().trinketMountSlot == 13) and 13 or 14
            local fn = _G.GetInventoryItemID
            if type(fn) == "function" then
                local ok, id = pcall(fn, "player", slot)
                if ok and type(id) == "number" and id > 0 then TRK.SetMountItem(id) end
            end
            if mPickRow.Refresh then mPickRow:Refresh() end
        end)
        mPickRow.control = mUseBtn
        mPickRow.sideButton = mResetBtn
        mPickRow.dimBy = function() return Off() or Db().trinketMountSwap ~= true end
        mPickRow.Refresh = function(self)
            local id = TRK.GetMountItem()
            self.label:SetText(L2.TRK_MOUNT_PICK .. ": " .. (id > 0 and ItemNameSafe(id) or L2.TRK_MOUNT_AUTO))
        end
        mPickRow:Refresh()

        kit.Heading(page, L2.TRK_SEC_AQ, "INV_Misc_Gem_Ruby_01")
        BuildAutoQueueEditor(page, kit)
        kit.ToggleRow(page, "trinketPreSwap30", L2.TRK_PRESWAP, L2.TRK_PRESWAP_TIP).dimBy = Off

        page._trkRefreshExtras = function()
            if mPickRow.Refresh then mPickRow:Refresh() end
        end
        page._trkRefreshExtras()
    end,
})

return TRK
