-- ConsumablesPage.lua: standalone ALL CLASSES -> Consumables options page & live preview stage
-- for the optional Consumable Bar (Consumables.lua).
--
-- Split off from Consumables.lua to keep every file well under Lua 5.1's slot/upvalue limits.
-- Creates no frames at file load time; builds lazily when the settings window opens.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
local CS = ns.Consumables
if not (S and CS and CS.module) then return end
local L = ns.L
local UI = ns.UI
local m = CS.module

local function Db() return ns.db or ns.DEFAULTS end
local function Off() return not CS.Enabled() end

local SCOPE_CYCLE = { "default", "raid", "both", "party", "off" }
local function ScopeLabel(scope)
    if scope == "raid" then return L.CONS_SCOPE_RAID end
    if scope == "both" then return L.CONS_SCOPE_BOTH end
    if scope == "party" then return L.CONS_SCOPE_PARTY end
    if scope == "off" then return L.CONS_SCOPE_OFF end
    return L.CONS_SCOPE_DEF
end
local function NextScope(cur)
    for i = 1, #SCOPE_CYCLE do
        if SCOPE_CYCLE[i] == cur then
            return SCOPE_CYCLE[(i % #SCOPE_CYCLE) + 1]
        end
    end
    return "raid"
end
local HAND_CYCLE = { 16, 17, "both" }
local function HandLabel(hand)
    if hand == "both" then return "MH+OH" end
    if hand == 17 then return "OH" end
    return "MH"
end
local function NextHand(cur)
    for i = 1, #HAND_CYCLE do
        if HAND_CYCLE[i] == cur then
            return HAND_CYCLE[(i % #HAND_CYCLE) + 1]
        end
    end
    return 17
end

-- ---------------------------------------------------------------------------------------------
-- Live preview stage (reuses every frame across Refresh calls)
-- ---------------------------------------------------------------------------------------------
local SAMPLE_DEFS = {
    { icon = "Interface\\Icons\\INV_Potion_41", state = "run",   time = "48m",  count = 3,  foot = 0.80 },
    { icon = "Interface\\Icons\\INV_Potion_32", state = "amber", time = "3:14", count = 11, foot = 0.16 },
    { icon = "Interface\\Icons\\INV_Potion_105", state = "miss", time = "",     count = 4,  foot = 0 },
    { icon = "Interface\\Icons\\INV_Misc_Food_64", state = "run", time = "14m", count = 18, foot = 0.75 },
    { icon = "Interface\\Icons\\INV_Misc_Rune_04", state = "zero", time = "",   count = 0,  foot = 0 },
}

local function BuildSampleSlot(parent)
    local COL, SIG = UI.COLOR, UI.SIGNAL
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(36, 36)
    f.keyBg = UI.Fill(f, "BACKGROUND", COL.key, 1, 0)
    f.keyBg:SetAllPoints()
    f.inner = CreateFrame("Frame", nil, f)
    f.inner:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    f.inner:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    f.icon = f.inner:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints()
    f.icon:SetTexCoord(0.12, 0.88, 0.12, 0.88)
    UI.Unsnap(f.icon)
    if UI.IconVignette then UI.IconVignette(f.inner, f.icon) end

    f.rim = UI.Border(f.inner, SIG.miss.line, 1, "OVERLAY", 1)
    f.wash = UI.Fill(f.inner, "OVERLAY", SIG.miss.line, 0.16, 0)
    f.wash:SetAllPoints()
    f.missTag = CreateFrame("Frame", nil, f.inner)
    f.missTag:SetSize(12, 12)
    f.missTag:SetPoint("TOPLEFT", f.inner, "TOPLEFT", 1, -1)
    f.missTag.bg = UI.Fill(f.missTag, "BACKGROUND", SIG.miss.line, 1)
    f.missTag.bg:SetAllPoints()
    UI.Border(f.missTag, COL.key, 1, "BORDER", 1)
    f.missTag.tx = UI.Text(f.missTag, UI.TYPE.MICRO, COL.white, "!")
    f.missTag.tx:SetPoint("CENTER", f.missTag, "CENTER", 0, 0)

    f.footTrack = CreateFrame("Frame", nil, f.inner)
    f.footTrack:SetPoint("BOTTOMLEFT", f.inner, "BOTTOMLEFT", 0, 0)
    f.footTrack:SetPoint("BOTTOMRIGHT", f.inner, "BOTTOMRIGHT", 0, 0)
    f.footTrack:SetHeight(3)
    f.footTrack.bg = UI.Fill(f.footTrack, "BACKGROUND", COL.key, 1)
    f.footTrack.bg:SetAllPoints()
    f.foot = UI.Fill(f.footTrack, "ARTWORK", SIG.run.line, 1)
    f.foot:SetPoint("BOTTOMLEFT", f.footTrack, "BOTTOMLEFT", 0, 0)
    f.foot:SetHeight(2)

    f.timeFs = UI.Text(f.inner, UI.TYPE.MICRO, COL.white, "", "OUTLINE")
    f.timeFs:SetPoint("TOP", f.inner, "TOP", 0, -2)

    f.chip = CreateFrame("Frame", nil, f.inner)
    f.chip:SetSize(16, 16)
    f.chip:SetPoint("BOTTOMRIGHT", f.inner, "BOTTOMRIGHT", 0, 0)
    f.chip.bg = UI.Fill(f.chip, "BACKGROUND", COL.ink, 0.96)
    f.chip.bg:SetAllPoints()
    f.chip.rim = UI.Border(f.chip, COL.key, 1, "BORDER", 1)
    f.chip.tx = UI.Text(f.chip, UI.TYPE.MICRO, COL.text, "0")
    f.chip.tx:SetPoint("CENTER", f.chip, "CENTER", 0, UI.FigureDrop(UI.TYPE.MICRO))

    f.under = CreateFrame("Frame", nil, f)
    f.under:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, 0)
    f.under:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, 0)
    f.under:SetHeight(16)
    f.under.bg = UI.Fill(f.under, "BACKGROUND", COL.ink, 0.95)
    f.under.bg:SetAllPoints()
    UI.Border(f.under, COL.key, 1, "BORDER", 1)
    f.under.line = UI.Fill(f.under, "ARTWORK", SIG.run.line, 1)
    f.under.line:SetPoint("BOTTOMLEFT", f.under, "BOTTOMLEFT", 1, 1)
    f.under.line:SetPoint("BOTTOMRIGHT", f.under, "BOTTOMRIGHT", -1, 1)
    f.under.line:SetHeight(2)
    f.under.tx = UI.Text(f.under, UI.TYPE.MICRO, COL.dim, "")
    f.under.tx:SetPoint("CENTER", f.under, "CENTER", 0, UI.FigureDrop(UI.TYPE.MICRO))
    return f
end

local function ApplySampleSlot(f, def, sz, style)
    local COL, SIG = UI.COLOR, UI.SIGNAL
    f:SetSize(sz, sz)
    f.icon:SetTexture(def.icon)
    local isZero = def.state == "zero"
    f.icon:SetDesaturated(isZero)
    if isZero then
        f.icon:SetVertexColor(COL.muted[1], COL.muted[2], COL.muted[3], 1)
    else
        f.icon:SetVertexColor(COL.white[1], COL.white[2], COL.white[3], 1)
    end

    local showRim = (def.state == "miss" or def.state == "amber")
    local rimCol = def.state == "amber" and SIG.amber.line or SIG.miss.line
    for _, e in ipairs(f.rim) do
        e:SetShown(showRim)
        if showRim then UI.Paint(e, rimCol, 1) end
    end
    f.wash:SetShown(def.state == "miss")
    f.missTag:SetShown(def.state == "miss")

    local chipH, chipY = 16, 3
    if CS.CompactChipMetrics then chipH, chipY = CS.CompactChipMetrics(sz) end
    local cntTxt = tostring(def.count)
    f.chip.tx:SetText(cntTxt)
    f.chip:SetSize(#cntTxt >= 2 and 20 or 16, style == "compact" and chipH or 16)
    UI.Paint(f.chip.bg, COL.ink, 0.96)
    if isZero then
        UI.PaintBorder(f.chip.rim, SIG.miss.line, 1)
        UI.Tint(f.chip.tx, SIG.miss.text)
    else
        UI.PaintBorder(f.chip.rim, COL.key, 1)
        UI.Tint(f.chip.tx, COL.text)
    end

    local hasRun = (def.state == "run" or def.state == "amber")
    if style == "compact" then
        f.under:Hide()
        f.footTrack:SetShown(hasRun)
        if hasRun then
            UI.Paint(f.foot, def.state == "amber" and SIG.amber.line or SIG.run.line, 1)
            f.foot:SetWidth(math.max(4, math.floor((sz - 2) * (def.foot or 0.7))))
        end
        f.timeFs:ClearAllPoints()
        f.timeFs:SetPoint("TOP", f.inner, "TOP", 0, sz <= 28 and -1 or -2)
        f.chip:ClearAllPoints()
        f.chip:SetPoint("BOTTOMRIGHT", f.inner, "BOTTOMRIGHT", 0, chipY)
        if hasRun then
            f.timeFs:SetText(def.time)
            UI.Tint(f.timeFs, def.state == "amber" and SIG.amber.text or COL.white)
            f.timeFs:Show()
        else
            f.timeFs:Hide()
        end
    else
        f.footTrack:Hide()
        f.timeFs:Hide()
        f.chip:ClearAllPoints()
        f.chip:SetPoint("BOTTOMRIGHT", f.inner, "BOTTOMRIGHT", 0, 0)
        f.under:Show()
        if def.state == "miss" then
            f.under.tx:SetText(L.CONS_WORD_MISS)
            UI.Tint(f.under.tx, SIG.miss.text)
            UI.Paint(f.under.line, SIG.miss.line, 1)
            f.under.line:Show()
        elseif hasRun then
            f.under.tx:SetText(def.time)
            UI.Tint(f.under.tx, def.state == "amber" and SIG.amber.text or SIG.run.text)
            UI.Paint(f.under.line, def.state == "amber" and SIG.amber.line or SIG.run.line, 1)
            f.under.line:Show()
        else
            f.under.tx:SetText("")
            f.under.line:Hide()
        end
    end
end

function CS.Sample(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(360, 62)
    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("LEFT", f, "LEFT", 0, 0)
    local band = CS.BuildSteppedBand and CS.BuildSteppedBand(bar) or nil
    if not band then UI.Slab(bar, { alpha = UI.INK_ALPHA.band, rule = true }) end

    local slots = {}
    for i = 1, #SAMPLE_DEFS do
        slots[i] = BuildSampleSlot(bar)
    end

    local p1 = UI.Notice(f, { pop = false })
    p1:SetSize(148, 24)
    p1:SetNotice("NO OIL", nil, "miss", "Interface\\Icons\\INV_Potion_105")
    local p2 = UI.Notice(f, { pop = false })
    p2:SetSize(148, 24)
    p2:SetNotice("MONGOOSE", "3m", "amber", "Interface\\Icons\\INV_Potion_32")

    function f.Refresh()
        local sz = math.min(38, CS.SlotSize())
        local style = CS.BarStyle()
        local layout = CS.BarLayout()
        local align = CS.RowAlign and CS.RowAlign() or "left"
        local cellH = style == "bar" and (sz + 16) or sz
        local buckets
        if layout == "col" then
            -- Three positions fit vertically on the sample stage. Fill the
            -- first column from the top before wrapping, just like the HUD.
            buckets = {}
            for i = 1, #slots do
                local col, row = CS.FlowCell(i, 3, true)
                buckets[row + 1] = buckets[row + 1] or {}
                buckets[row + 1][col + 1] = i
            end
        elseif layout == "grid3" then
            buckets = { { 1 }, { 2, 3 }, { 4, 5 } }
        elseif layout == "grid2" then
            buckets = { { 1, 2 }, { 3, 4, 5 } }
        else
            buckets = { { 1, 2, 3, 4, 5 } }
        end
        local cols = 1
        for r = 1, #buckets do
            if #buckets[r] > cols then cols = #buckets[r] end
        end
        local rows = #buckets
        local pad, gap = 4, 4
        local innerW = cols * sz + (cols - 1) * gap
        local bw = pad * 2 + innerW
        local bh = pad * 2 + rows * cellH + (rows - 1) * gap
        bar:SetSize(bw, bh)
        local rowRects = {}
        for r = 1, rows do
            local b = buckets[r]
            local rowW = #b * sz + math.max(0, #b - 1) * gap
            local x0 = pad
            if layout ~= "col" and align == "center" then
                x0 = pad + math.floor((innerW - rowW) / 2)
            elseif layout ~= "col" and align == "right" then
                x0 = pad + (innerW - rowW)
            end
            local yTop = pad + (r - 1) * (cellH + gap)
            local y = -yTop
            rowRects[r] = { xLeft = x0, xRight = x0 + rowW, yTop = yTop, yBot = yTop + cellH }
            for c = 1, #b do
                local s = slots[b[c]]
                s:ClearAllPoints()
                s:SetPoint("TOPLEFT", bar, "TOPLEFT", x0 + (c - 1) * (sz + gap), y)
                ApplySampleSlot(s, SAMPLE_DEFS[b[c]], sz, style)
            end
        end
        if band and band.Layout then
            local bgRects = rowRects
            if layout == "col" then
                bgRects = CS.FlowBands(true, #slots, 3, sz, cellH)
            end
            band:Layout(bgRects, not CS.BarBg or CS.BarBg(), pad)
        end

        local pillsOn = Db().consumableWarnPills ~= false and Db().combatWarnings ~= false
        p1:SetShown(pillsOn)
        p2:SetShown(pillsOn)
        local totalW, totalH = bw, math.max(bh, 52)
        if pillsOn then
            p1:ClearAllPoints()
            p1:SetPoint("TOPLEFT", bar, "TOPRIGHT", 14, -math.max(0, math.floor((bh - 52) / 2)))
            p2:ClearAllPoints()
            p2:SetPoint("TOPLEFT", p1, "BOTTOMLEFT", 0, -4)
            totalW = bw + 14 + 148
        end
        f:SetSize(totalW, totalH)
    end
    function f.Scale() return math.min(1.2, CS.Scale()) end
    function f.Extent() return 0, 2, 0, 2 end
    f.Refresh()
    f.slots, f.p1, f.p2, f.band = slots, p1, p2, band
    return f
end

local MAX_TABS = 5

-- The specs of the player's class side by side (this page and TrinketsPage.lua): onPick(key) on a click. Returns the
-- frame to place, the bar, its tabs and Paint(choices, picked).
function CS.SpecStrip(page, onPick, tipActive, tipOther)
    local COL, SIG = UI.COLOR, UI.SIGNAL
    local WK = ns.WinKit
    local picked
    -- Segmented spec strip: single icon per spec, emerald dot for active, 2px ember underline for selected.
    local specWrap = CreateFrame("Frame", nil, page)
    specWrap:SetHeight(40)
    local specBar = CreateFrame("Frame", nil, specWrap)
    specBar:SetHeight(36)
    specBar:SetPoint("TOPLEFT", specWrap, "TOPLEFT", 8, 0)
    specBar:SetPoint("TOPRIGHT", specWrap, "TOPRIGHT", -8, 0)
    specBar.bg = UI.Fill(specBar, "BACKGROUND", COL.inset, 1)
    specBar.bg:SetAllPoints()
    UI.Border(specBar, COL.line, 1, "BORDER", 0.85)
    local specTabs = {}
    for i = 1, MAX_TABS do
        local tb = CreateFrame("Button", nil, specBar)
        tb:SetHeight(34)
        tb.bg = UI.Fill(tb, "BACKGROUND", COL.menuHover, 0)
        tb.bg:SetAllPoints()
        tb.sep = UI.Fill(tb, "BORDER", COL.line, 0.45)
        tb.sep:SetWidth(1)
        tb.sep:SetPoint("TOPLEFT", tb, "TOPLEFT", 0, -4)
        tb.sep:SetPoint("BOTTOMLEFT", tb, "BOTTOMLEFT", 0, 4)
        tb.sep:SetShown(i > 1)
        tb.accent = UI.Fill(tb, "OVERLAY", COL.menuMark, 1)
        tb.accent:SetHeight(2)
        tb.accent:SetPoint("BOTTOMLEFT", tb, "BOTTOMLEFT", 1, 0)
        tb.accent:SetPoint("BOTTOMRIGHT", tb, "BOTTOMRIGHT", -1, 0)
        tb.accent:Hide()
        tb.dot = UI.Fill(tb, "OVERLAY", SIG.run.line, 1)
        tb.dot:SetSize(4, 4)
        tb.dot:SetPoint("LEFT", tb, "LEFT", 8, 0)
        tb.dot:Hide()
        tb.ico = tb:CreateTexture(nil, "ARTWORK")
        tb.ico:SetSize(18, 18)
        tb.ico:SetPoint("LEFT", tb, "LEFT", 16, 0)
        tb.ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        tb.count = WK.Text(tb, "META", COL.dim, "")
        tb.count:SetPoint("RIGHT", tb, "RIGHT", -10, 0)
        tb.lbl = WK.Text(tb, "META", COL.dim, "")
        tb.lbl:SetPoint("LEFT", tb.ico, "RIGHT", 6, 0)
        tb.lbl:SetJustifyH("LEFT")
        if tb.lbl.SetWordWrap then tb.lbl:SetWordWrap(false) end
        tb:SetScript("OnClick", function(self)
            if self._specKey then onPick(self._specKey) end
        end)
        tb:SetScript("OnEnter", function(self)
            if self._specKey then
                if self._specKey ~= picked then UI.Paint(self.bg, COL.menuHover, WK.WIN.HOVER) end
                if UI.ShowTip then
                    local tip = self._isActive and tipActive or tipOther
                    UI.ShowTip(self, CS.SpecLabel(self._specKey), tip)
                end
            end
        end)
        tb:SetScript("OnLeave", function(self)
            if self._specKey ~= picked then UI.Paint(self.bg, COL.menuHover, 0) end
            if UI.HideTip then UI.HideTip() end
        end)
        tb:Hide()
        specTabs[i] = tb
    end

    return specWrap, specBar, specTabs, function(choices, key)
        picked = key
        local tabCount = math.min(#choices, MAX_TABS)
        local barW = specBar.GetWidth and specBar:GetWidth() or 0
        if not (type(barW) == "number" and barW > 120) then
            local ww = specWrap.GetWidth and specWrap:GetWidth() or 0
            barW = (type(ww) == "number" and ww > 136) and (ww - 16) or WK.InnerWidth()
        end
        local innerW = barW - 2
        local tabW = tabCount > 0 and math.floor(innerW / tabCount) or innerW
        for i = 1, MAX_TABS do
            local tb = specTabs[i]
            local ch = choices[i]
            if ch and i <= tabCount then
                tb._specKey = ch.key
                tb._isActive = ch.active == true
                local w = (i == tabCount) and (innerW - (tabCount - 1) * tabW) or tabW
                tb:SetWidth(w)
                tb:ClearAllPoints()
                tb:SetPoint("LEFT", specBar, "LEFT", 1 + (i - 1) * tabW, 0)
                tb.sep:SetShown(i > 1)
                tb.ico:SetTexture(CS.SpecIcon(ch.key))
                tb.dot:SetShown(ch.active)
                tb.ico:ClearAllPoints()
                tb.ico:SetPoint("LEFT", tb, "LEFT", ch.active and 16 or 8, 0)
                tb.lbl:SetText(ch.label)
                tb.count:SetText(ch.count > 0 and tostring(ch.count) or "")
                local labelW = w - (ch.active and 16 or 8) - 18 - 6 - 10
                local countW = ch.count > 0 and (math.ceil(UI.TextWidth(tb.count)) + 8) or 0
                local short = CS.TAB_SHORT[ch.key]
                if UI.TextWidth(tb.lbl) > labelW and short then
                    tb.lbl:SetText(short[(_G.GetLocale and _G.GetLocale() == "deDE") and 2 or 1])
                end
                local canCount = UI.TextWidth(tb.lbl) + countW <= labelW
                tb.count:SetShown(canCount and ch.count > 0)
                tb.lbl:SetWidth(labelW - (canCount and countW or 0))
                local isSel = ch.key == picked
                UI.Paint(tb.bg, COL.selected, isSel and 0.9 or 0)
                tb.accent:SetShown(isSel)
                UI.Tint(tb.lbl, isSel and COL.text or (ch.active and SIG.run.text or COL.dim))
                tb:Show()
            else
                tb._specKey = nil
                tb._isActive = false
                tb:Hide()
            end
        end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Managed Slot List Widget (spec tabs + slim drop/ID bar + compact per-slot rows)
-- ---------------------------------------------------------------------------------------------
-- The item in the menu may belong to another spec. Ask WoW to display that
-- exact ID and leave its localized stats and use text intact. No aura reads.
local function ItemTip(row)
    local tip = row.detail:IsShown() and L.CONS_FOLD_TIP or L.CONS_EDIT_TIP
    local tt = _G.GameTooltip
    if tt and tt.SetItemByID and tt.SetOwner then
        tt:SetOwner(row, "ANCHOR_RIGHT", 6, 0)
        tt.suppressAutomaticCompareItem = true
        local ok, shown = pcall(tt.SetItemByID, tt, row.itemID)
        if ok and ns.Plain(shown) and shown == true then
            UI.TipLine(tt, tip, "hint")
            tt:Show()
            return
        end
    end
    local effect = CS.ItemEffect(row.itemID, true)
    UI.ShowTip(row, row.nameFs:GetText(), effect and (effect .. "\n\n" .. tip) or tip)
end

local function BuildSlotManager(page, kit, slotsHead, quickBindBtn)
    local COL, SIG = UI.COLOR, UI.SIGNAL
    local WK = ns.WinKit
    local ROW_H, DETAIL_H, MAX_VIS = 48, 44, 4
    local expandedID, pending
    local function ResetEdit()
        expandedID, pending = nil, nil
    end
    local editSpec = CS.ActiveSpec and CS.ActiveSpec() or "default"
    local lastActiveSpec = editSpec
    local pageOffset = 0
    local dropNotice, dropNoticeToken = nil, 0
    local captureBtn, captureSlotIdx, captureItem, pendingRestoreBtn
    local RefreshList, HideCopyMenu, StopKeyCapture

    local function ReleaseDeferredKeyBtn()
        local b = pendingRestoreBtn
        if not b or S.Locked() then return end
        pendingRestoreBtn = nil
        if b.EnableKeyboard then pcall(b.EnableKeyboard, b, false) end
        if b.SetPropagateKeyboardInput then pcall(b.SetPropagateKeyboardInput, b, true) end
        if b.SetPrimary then b:SetPrimary(false) end
    end

    local function BuildKeyCombo(rawKey)
        if CS.BuildKeyCombo then return CS.BuildKeyCombo(rawKey) end
        return nil
    end

    StopKeyCapture = function(fromKey, refreshing)
        local b = captureBtn
        captureBtn, captureSlotIdx, captureItem = nil, nil, nil
        if not b then return end
        if S.Locked() then
            -- Never mutate keyboard flags under combat lockdown; hide immediately and release OOC before re-showing.
            pendingRestoreBtn = b
            b:Hide()
            return
        end
        if b.EnableKeyboard then pcall(b.EnableKeyboard, b, false) end
        if b.SetPropagateKeyboardInput then
            if fromKey == true and ns.After then
                ns.After(0, function()
                    if captureBtn ~= b and not S.Locked() then pcall(b.SetPropagateKeyboardInput, b, true) end
                end)
            else
                pcall(b.SetPropagateKeyboardInput, b, true)
            end
        end
        if b.SetPrimary then b:SetPrimary(false) end
        if not refreshing then RefreshList() end
    end

    -- Subtle right-aligned slot counter directly inside the "Your slots" section heading (no duplicate icon row).
    local specCounter
    if slotsHead then
        specCounter = WK.Text(slotsHead, "META", COL.dim, "")
        specCounter:SetPoint("RIGHT", slotsHead, "BOTTOMRIGHT", -8, 14)
        specCounter:SetJustifyH("RIGHT")
    end

    local specWrap, specBar, specTabs, PaintSpecs = CS.SpecStrip(page, function(key)
        if CS.IsQuickBind() and key ~= CS.ActiveSpec() then CS.SetQuickBind(false) end
        StopKeyCapture(false)
        ResetEdit()
        editSpec = key
        pageOffset = 0
        dropNotice = nil
        HideCopyMenu()
        RefreshList()
    end, L.CONS_SPEC_TAB_ACTIVE, L.CONS_SPEC_TAB_TIP)
    kit.Place(page, specWrap, 40)

    local function ShowDropNotice(msg)
        dropNotice = msg
        dropNoticeToken = dropNoticeToken + 1
        local tok = dropNoticeToken
        if ns.After then
            ns.After(3, function()
                if dropNoticeToken == tok then
                    dropNotice = nil
                    RefreshList()
                end
            end)
        end
    end

    local mkDrop = kit.DropInputBar or WK.DropInputBar
    local drop = mkDrop(page, {
        prompt = L.CONS_DROP_PROMPT, addLabel = L.CONS_ADD_BTN, addWidth = 88,
        addTip = L.CONS_ADD_TIP, locked = S.Locked,
        onSubmit = function(id)
            StopKeyCapture(false)
            HideCopyMenu()
            local added, why = CS.AddSlot(id, editSpec)
            if added then
                dropNotice = nil
                ResetEdit()
                pageOffset = math.floor((#CS.GetSlots(editSpec) - 1) / MAX_VIS) * MAX_VIS
                RefreshList()
            elseif why == "duplicate" then
                local list = CS.GetSlots(editSpec)
                for idx = 1, #list do
                    if list[idx] and list[idx].id == id then
                        pageOffset = math.floor((idx - 1) / MAX_VIS) * MAX_VIS
                        break
                    end
                end
                ShowDropNotice(L.CONS_DROP_DUP)
                RefreshList()
            elseif why == "full" then
                ShowDropNotice(L.CONS_DROP_FULL:format(CS.CONST.MAX_SLOTS, CS.CONST.MAX_SLOTS))
                RefreshList()
            end
            return added
        end,
    }, kit)

    local EMPTY_LIST_H = 44
    local lastListH = EMPTY_LIST_H
    local listWrap = CreateFrame("Frame", nil, page)
    listWrap:SetHeight(EMPTY_LIST_H + 4)
    listWrap.dynamicHeight = EMPTY_LIST_H + 4
    local listBox = CreateFrame("Frame", nil, listWrap)
    listBox:SetHeight(EMPTY_LIST_H)
    listBox:SetPoint("TOPLEFT", listWrap, "TOPLEFT", 8, 0)
    listBox:SetPoint("TOPRIGHT", listWrap, "TOPRIGHT", -8, 0)
    listBox.bg = UI.Fill(listBox, "BACKGROUND", COL.inset, 1)
    listBox.bg:SetAllPoints()
    UI.Border(listBox, COL.line, 1, "BORDER", 0.85)

    local emptyLbl = WK.Body(listBox, "HINT", COL.dim, L.CONS_EMPTY_LIST)
    emptyLbl:SetPoint("LEFT", listBox, "LEFT", 12, 0)
    emptyLbl:SetPoint("RIGHT", listBox, "RIGHT", -12, 0)
    emptyLbl:SetJustifyH("CENTER")

    -- Slot names and stock stay in fixed columns. The optional controls occupy
    -- their own line under the selected item, even when a long name wraps.
    local function SmallBtn(parent, text, w, click, tip, ghost)
        local b = WK.Compact(kit.Button(parent, text, w, false, click, tip), w, 32, ghost)
        if text == "^" or text == "v" then UI.Action(b, text == "^" and "up" or "down", "only", 16)
        elseif text == "×" then UI.Action(b, "trash", "only", 16) end
        return b
    end

    local function Reveal(r)
        local vp = rawget(page, "viewport")
        if not (vp and vp.view > 0) then return end
        for _, item in ipairs(page.items) do
            if item.frame == listWrap and item.y then
                local top = item.y + r.top
                local bottom = top + r:GetHeight() + (r.detail:IsShown() and DETAIL_H or 0)
                page.scroll = math.max(bottom + 4 - vp.view, math.min(page.scroll, top - 4))
                vp:Fit()
                return
            end
        end
    end

    local rows = {}
    local function ShiftSlot(idx, delta)
        local dst = idx + delta
        if dst < 1 or dst > #CS.GetSlots(editSpec) then return end
        StopKeyCapture(false)
        pageOffset = math.floor((dst - 1) / MAX_VIS) * MAX_VIS
        if CS.MoveSlot(idx, delta, editSpec) then Reveal(rows[dst - pageOffset]) end
    end

    for i = 1, MAX_VIS do
        local r = CreateFrame("Button", nil, listBox)
        r:SetHeight(ROW_H)
        r.bg = UI.Fill(r, "BACKGROUND", COL.raised, 0)
        r.bg:SetAllPoints()
        r.rule = UI.Fill(r, "BORDER", COL.line, 0.65)
        r.rule:SetPoint("TOPLEFT", r, "TOPLEFT", 10, 0)
        r.rule:SetPoint("TOPRIGHT", r, "TOPRIGHT", -10, 0)
        r.rule:SetHeight(1)
        r.rule:SetShown(i > 1)
        local detail = CreateFrame("Frame", nil, r)
        detail:SetPoint("TOPLEFT", r, "BOTTOMLEFT", 0, 0)
        detail:SetPoint("TOPRIGHT", r, "BOTTOMRIGHT", 0, 0)
        detail:SetHeight(DETAIL_H)
        UI.Fill(detail, "BACKGROUND", COL.raised, 0.65):SetAllPoints()
        detail:Hide()
        r.detail = detail
        local visIdx = i
        local function RealIdx() return pageOffset + visIdx end
        local function Edit()
            StopKeyCapture(false)
            UI.HideTip()
            HideCopyMenu()
            pending = nil
            if expandedID == r.itemID then expandedID = nil else expandedID = r.itemID end
            RefreshList()
            Reveal(r)
        end
        r:SetScript("OnClick", Edit)
        r:SetScript("OnEnter", function(self)
            UI.Paint(self.bg, COL.selected, 0.8)
            ItemTip(self)
        end)
        r:SetScript("OnLeave", function(self)
            UI.Paint(self.bg, COL.raised, self.detail:IsShown() and 0.65 or 0)
            UI.HideTip()
        end)
        local ico = r:CreateTexture(nil, "ARTWORK")
        ico:SetSize(32, 32)
        ico:SetPoint("LEFT", r, "LEFT", 10, 0)
        ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local nameFs = WK.Text(r, "BUTTON", COL.text, "")
        r.summary = WK.Text(r, "META", COL.dim, "")
        r.count = WK.Text(r, "BUTTON", COL.dim, "")
        r.count:SetJustifyH("RIGHT")
        r.edit = SmallBtn(r, "v", 32, Edit, function()
            return detail:IsShown() and L.CONS_FOLD_TIP or L.CONS_EDIT_TIP
        end, true)
        r.edit:SetPoint("RIGHT", r, "RIGHT", -6, 0)
        local up = SmallBtn(detail, "^", 32, function() ShiftSlot(RealIdx(), -1) end, L.CONS_MOVE_UP, true)
        up:SetPoint("LEFT", detail, "LEFT", 8, 0)
        local dn = SmallBtn(detail, "v", 32, function() ShiftSlot(RealIdx(), 1) end, L.CONS_MOVE_DOWN, true)
        dn:SetPoint("LEFT", up, "RIGHT", 4, 0)
        local delBtn = SmallBtn(detail, "×", 36, function()
            StopKeyCapture(false)
            ResetEdit()
            CS.RemoveSlot(RealIdx(), editSpec)
        end, L.CONS_DELETE_TIP, true)
        delBtn:SetPoint("RIGHT", detail, "RIGHT", -4, 0)
        local modeBtn = SmallBtn(detail, "", 120, function()
            StopKeyCapture(false)
            local idx = RealIdx()
            local s = CS.GetSlots(editSpec)[idx]
            if s and (s.mode == "req" or CS.CanRequire(s.id)) then
                CS.SetSlotField(idx, "mode", s.mode == "req" and "track" or "req", editSpec)
            end
        end, function() return r.canRequire and L.CONS_MODE_TIP or L.CONS_NO_REQ_TIP end)
        modeBtn:SetPoint("LEFT", dn, "RIGHT", 12, 0)
        local scopeBtn = SmallBtn(detail, "", 100, function()
            StopKeyCapture(false)
            local idx = RealIdx()
            local s = CS.GetSlots(editSpec)[idx]
            if s then CS.SetSlotField(idx, "scope", NextScope(s.scope), editSpec) end
        end, L.CONS_SLOT_SCOPE_TIP)
        scopeBtn:SetPoint("LEFT", modeBtn, "RIGHT", 8, 0)
        local keyBtn = SmallBtn(r, L.CONS_KEY_NONE, 76, nil, function()
            local key = rawget(r, "boundKey")
            return key and (key .. "\n" .. L.CONS_KEY_TIP) or L.CONS_KEY_TIP
        end)
        if keyBtn.RegisterForClicks then keyBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp", "Button4Up", "Button5Up") end
        r.count:SetPoint("RIGHT", r.edit, "LEFT", -12, 0)
        keyBtn:SetPoint("RIGHT", r.count, "LEFT", -16, 0)
        keyBtn:SetScript("OnClick", function(self, button)
            if S.Locked() then return end
            HideCopyMenu()
            if CS.IsQuickBind() then CS.SetQuickBind(false) end
            if pending then pending = nil; RefreshList() end
            local idx = RealIdx()
            if captureBtn == self then
                if button == "MiddleButton" or button == "Button4" or button == "Button5" then
                    local map = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }
                    local combo = BuildKeyCombo(map[button])
                    StopKeyCapture(false)
                    if combo then CS.SetSlotField(idx, "key", combo, editSpec) end
                    return
                end
                StopKeyCapture(false)
                return
            end
            if button == "RightButton" then
                StopKeyCapture(false)
                CS.SetSlotField(idx, "key", nil, editSpec)
                return
            end
            if button ~= "LeftButton" or S.Locked() then return end
            StopKeyCapture(false)
            captureBtn, captureSlotIdx, captureItem = self, idx, r.itemID
            if self.SetPrimary then self:SetPrimary(true) end
            if self.label then self.label:SetText(L.CONS_KEY_WAIT) end
            if self.EnableKeyboard then pcall(self.EnableKeyboard, self, true) end
            if self.SetPropagateKeyboardInput then pcall(self.SetPropagateKeyboardInput, self, false) end
        end)
        keyBtn:SetScript("OnKeyDown", function(self, key)
            if captureBtn ~= self then return end
            if type(key) == "string" and key:upper() == "ESCAPE" then
                StopKeyCapture(true)
                return
            end
            local combo = BuildKeyCombo(key)
            if not combo then return end
            local idx = captureSlotIdx or RealIdx()
            StopKeyCapture(true)
            CS.SetSlotField(idx, "key", combo, editSpec)
        end)

        local handBtn = SmallBtn(detail, "MH", 76, function()
            StopKeyCapture(false)
            local idx = RealIdx()
            local slots = CS.GetSlots(editSpec)
            if slots[idx] then
                CS.SetSlotField(idx, "hand", NextHand(slots[idx].hand or 16), editSpec)
            end
        end, L.CONS_HAND_TIP)

        local rowBtn = SmallBtn(detail, "", 84, function()
            StopKeyCapture(false)
            local idx = RealIdx()
            local slots = CS.GetSlots(editSpec)
            if slots[idx] then
                local maxR = CS.MaxRowsForLayout and CS.MaxRowsForLayout() or 2
                local curR = CS.EffectiveSlotRow and CS.EffectiveSlotRow(slots, idx) or 1
                CS.SetSlotField(idx, "row", (curR % maxR) + 1, editSpec)
            end
        end, L.CONS_ROW_TIP)
        r.up, r.dn, r.ico, r.nameFs = up, dn, ico, nameFs
        r.modeBtn, r.scopeBtn, r.keyBtn, r.handBtn, r.rowBtn, r.delBtn = modeBtn, scopeBtn, keyBtn, handBtn, rowBtn, delBtn
        r:Hide()
        rows[i] = r
    end

    kit.Place(page, listWrap, EMPTY_LIST_H + 4)

    -- All bulk actions stay below the items. Replacing a populated list or
    -- clearing it requires a second, explicit choice naming the destination.
    local actWrap = CreateFrame("Frame", nil, page)
    actWrap:SetHeight(32)
    local actions = CreateFrame("Frame", nil, actWrap)
    actions:SetHeight(32)
    actions:SetPoint("TOPLEFT", actWrap, "TOPLEFT", 8, 0)
    actions:SetPoint("TOPRIGHT", actWrap, "TOPRIGHT", -8, 0)
    local copyMenu = CreateFrame("Frame", nil, actions)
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
    confirm.apply = kit.Button(confirm, L.CONS_CONFIRM_COPY, 144, true, function()
        local choice = pending
        if not choice or choice.target ~= editSpec then return end
        ResetEdit()
        pageOffset = 0
        if choice.source then CS.CopySlots(choice.source, editSpec) else CS.ClearSlots(editSpec) end
        RefreshList()
    end)
    if confirm.apply.SetPrimary then confirm.apply:SetPrimary(true, true) end
    confirm.apply:SetPoint("RIGHT", confirm, "RIGHT", 0, 0)
    confirm.cancel = kit.Button(confirm, L.CONS_CANCEL, 112, false, function()
        pending = nil
        RefreshList()
    end)
    confirm.cancel:SetPoint("RIGHT", confirm.apply, "LEFT", -8, 0)
    confirm:Hide()
    local function RequestChange(source)
        StopKeyCapture(false)
        HideCopyMenu()
        if #CS.GetSlots(editSpec) == 0 then
            if source then CS.CopySlots(source, editSpec) end
            return
        end
        pending = { source = source, target = editSpec }
        local text = source and L.CONS_COPY_TARGET or L.CONS_CLEAR_TARGET
        confirm.question:SetText(text:format(CS.SpecLabel(editSpec)))
        confirm.apply.label:SetText(source and L.CONS_CONFIRM_COPY or L.CONS_CONFIRM_CLEAR)
        RefreshList()
    end
    local copyRows = {}
    for i = 1, MAX_TABS do
        local cb = CreateFrame("Button", nil, copyMenu)
        cb:SetHeight(32)
        cb:SetPoint("TOPLEFT", copyMenu, "TOPLEFT", 4, -(4 + (i - 1) * 34))
        cb:SetPoint("TOPRIGHT", copyMenu, "TOPRIGHT", -4, -(4 + (i - 1) * 34))
        cb.bg = UI.Fill(cb, "BACKGROUND", COL.raised, 0.6)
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
        cb:SetScript("OnLeave", function(self) UI.Paint(self.bg, COL.raised, 0.6) end)
        cb:SetScript("OnClick", function(self)
            StopKeyCapture(false)
            if self._srcKey then RequestChange(self._srcKey) end
        end)
        cb:Hide()
        copyRows[i] = cb
    end

    HideCopyMenu = function()
        if copyMenu:IsShown() then copyMenu:Hide() end
    end

    local copyBtn
    copyBtn = kit.Button(actions, L.CONS_COPY_BTN, 156, false, function()
        StopKeyCapture(false)
        if copyMenu:IsShown() then
            copyMenu:Hide()
            return
        end
        local sources = CS.AvailableCopySources and CS.AvailableCopySources(editSpec) or {}
        if #sources == 0 then return end
        local shown = math.min(#sources, MAX_TABS)
        for i = 1, MAX_TABS do
            local cb = copyRows[i]
            local src = sources[i]
            if src and i <= shown then
                cb._srcKey = src.key
                cb.ico:SetTexture(CS.SpecIcon(src.key))
                cb.lbl:SetText(L.CONS_COPY_ITEM_FMT:format(src.label, src.count))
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
        if UI.ShowTip then UI.ShowTip(self, L.CONS_COPY_BTN, self._tip or L.CONS_COPY_TIP) end
    end)

    local clearBtn = kit.Button(actions, L.CONS_CLEAR_BTN, 132, false, function()
        RequestChange(nil)
    end, L.CONS_CLEAR_TIP)
    clearBtn:SetPoint("LEFT", copyBtn, "RIGHT", 8, 0)
    if clearBtn.SetGhost then clearBtn:SetGhost(true) end

    local nextBtn = kit.Button(actions, ">", 36, false, function()
        StopKeyCapture(false)
        local slots = CS.GetSlots(editSpec)
        if pageOffset + MAX_VIS < #slots then
            HideCopyMenu()
            ResetEdit()
            pageOffset = pageOffset + MAX_VIS
            RefreshList()
        end
    end)
    nextBtn:SetPoint("RIGHT", actions, "RIGHT", 0, 0)
    local pageFs = WK.Text(actions, "META", COL.dim, "")
    pageFs:SetWidth(52)
    pageFs:SetJustifyH("CENTER")
    pageFs:SetPoint("RIGHT", nextBtn, "LEFT", -6, 0)
    local prevBtn = kit.Button(actions, "<", 36, false, function()
        StopKeyCapture(false)
        if pageOffset > 0 then
            HideCopyMenu()
            ResetEdit()
            pageOffset = math.max(0, pageOffset - MAX_VIS)
            RefreshList()
        end
    end)
    prevBtn:SetPoint("RIGHT", pageFs, "LEFT", -6, 0)
    kit.Place(page, actWrap, 36)

    RefreshList = function(fitting)
        ReleaseDeferredKeyBtn()
        local kbOn = CS.IsQuickBind()
        if quickBindBtn then
            if quickBindBtn.label then
                quickBindBtn.label:SetText(kbOn and L.CONS_KB_STOP or L.CONS_KB_BTN)
            end
            if quickBindBtn.SetPrimary then quickBindBtn:SetPrimary(kbOn) end
            UI.Action(quickBindBtn, kbOn and "check" or "keyboard")
        end
        local active = CS.ActiveSpec and CS.ActiveSpec() or "default"
        if kbOn then pending = nil end
        if active ~= lastActiveSpec or (kbOn and editSpec ~= active) then
            StopKeyCapture(false, true)
            ResetEdit()
            lastActiveSpec = active
            editSpec = active
            pageOffset = 0
            HideCopyMenu()
        end
        local choices = CS.ClassSpecChoices and CS.ClassSpecChoices() or {}
        local foundEdit = false
        for i = 1, #choices do
            if choices[i].key == editSpec then foundEdit = true; break end
        end
        if not foundEdit then
            StopKeyCapture(false, true)
            ResetEdit()
            HideCopyMenu()
            editSpec = active
            pageOffset = 0
        end

        PaintSpecs(choices, editSpec)

        local slots = CS.GetSlots(editSpec)
        local n = #slots
        -- A HUD drag, deletion or a spec switch can reuse the same row for a
        -- different item while the list is waiting for a key.
        if captureBtn and (kbOn or not slots[captureSlotIdx] or slots[captureSlotIdx].id ~= captureItem) then
            StopKeyCapture(false, true)
        end
        if specCounter then
            local isAct = editSpec == active
            if isAct then
                local count = L.CONS_SPEC_COUNT_FMT:format(n, CS.CONST.MAX_SLOTS)
                local deferred = CS.state.listPending
                specCounter:SetText(deferred and (L.V1_AFTER .. " · " .. count) or count)
                UI.Tint(specCounter, deferred and SIG.now.text or COL.dim)
            else
                specCounter:SetText(L.CONS_SPEC_INACTIVE_FMT:format(n, CS.CONST.MAX_SLOTS))
                UI.Tint(specCounter, SIG.now.text)
            end
        end

        if pageOffset >= n and pageOffset > 0 then
            pageOffset = math.max(0, math.floor((n - 1) / MAX_VIS) * MAX_VIS)
        end
        if n == 0 then pending = nil end
        local footerH = 40
        actions:SetShown(not pending)
        confirm:SetShown(pending ~= nil)
        if pending then
            WK.FitButton(confirm.apply)
            local width = WK.InnerWidth() - confirm.apply:GetWidth() - confirm.cancel:GetWidth() - 24
            footerH = math.max(footerH, WK.TextHeight(confirm.question, width, WK.WIN.HINT) + 12)
        end
        local resize = rawget(actWrap, "dynamicHeight") ~= footerH
        actWrap.dynamicHeight = footerH
        emptyLbl:SetShown(n == 0)
        clearBtn:SetAlpha(n > 0 and 1 or 0.4)
        local copySources = CS.AvailableCopySources and CS.AvailableCopySources(editSpec) or {}
        copyBtn:SetAlpha(#copySources > 0 and 1 or 0.4)
        copyBtn._tip = #copySources > 0 and L.CONS_COPY_TIP or L.CONS_COPY_EMPTY_TIP
        if #copySources == 0 then HideCopyMenu() end

        if drop and drop.label then
            local full = n >= CS.CONST.MAX_SLOTS
            if dropNotice then
                drop.label:SetText(dropNotice)
                drop.restColor = SIG.amber.text
                drop.restRim = SIG.amber.line
                UI.Tint(drop.label, SIG.amber.text)
                UI.PaintBorder(drop.rim, SIG.amber.line, 0.95)
            elseif full then
                drop.label:SetText(L.CONS_DROP_FULL:format(n, CS.CONST.MAX_SLOTS))
                drop.restColor = SIG.amber.text
                drop.restRim = SIG.amber.line
                UI.Tint(drop.label, SIG.amber.text)
                UI.PaintBorder(drop.rim, SIG.amber.line, 0.8)
            else
                drop.label:SetText(L.CONS_DROP_PROMPT)
                drop.restColor = nil
                drop.restRim = nil
                UI.Tint(drop.label, COL.dim)
                UI.PaintBorder(drop.rim, COL.line, 0.9)
            end
            if drop.addBtn then drop.addBtn:SetAlpha(full and 0.45 or 1) end
        end
        local multi = n > MAX_VIS
        prevBtn:SetShown(multi)
        nextBtn:SetShown(multi)
        pageFs:SetShown(multi)
        if multi then
            local curP = math.floor(pageOffset / MAX_VIS) + 1
            local totP = math.ceil(n / MAX_VIS)
            pageFs:SetText(("%d / %d"):format(curP, totP))
            prevBtn:SetAlpha(pageOffset > 0 and 1 or 0.35)
            nextBtn:SetAlpha((pageOffset + MAX_VIS < n) and 1 or 0.35)
        end
        local y = 2
        local multiRow = CS.MaxRowsForLayout() >= 2
        local function SetButton(b, text, col)
            b.restColor = col
            b.label:SetText(text)
            UI.Tint(b.label, col)
        end
        for i = 1, MAX_VIS do
            local r = rows[i]
            local idx = pageOffset + i
            local s = slots[idx]
            if s then
                local name, tex = CS.ItemMeta(s.id)
                local cnt = CS.SlotCount(s.id)
                local isReq, isWpn = s.mode == "req", CS.ResolveKind(s.id) == "weapon"
                local expanded = s.id == expandedID
                r.itemID = s.id
                r.boundKey = s.key
                r.canRequire = CS.CanRequire(s.id)
                r.ico:SetTexture(tex)
                r.nameFs:SetText(name or ("Item #" .. tostring(s.id)))
                r.count:SetText(cnt ~= nil and ("×" .. tostring(cnt)) or "")
                UI.Tint(r.count, cnt == 0 and SIG.miss.text or COL.text)
                UI.Paint(r.bg, COL.raised, expanded and 0.65 or 0)
                r.detail:SetShown(expanded)
                SetButton(r.edit, expanded and "^" or "v", expanded and COL.text or COL.dim)
                UI.Action(r.edit, expanded and "up" or "down", "only", 16)
                local short = s.key and CS.FormatShortKey(s.key)
                if captureBtn ~= r.keyBtn then
                    SetButton(r.keyBtn, short or L.CONS_KEY_NONE, short and COL.text or COL.dim)
                    r.keyBtn:SetShown(expanded and r.keyBtn ~= pendingRestoreBtn)
                end
                local rule = isReq and L.CONS_MODE_REQ or L.CONS_MODE_TRACK
                SetButton(r.modeBtn, rule, isReq and COL.text or SIG.guard.text)
                r.modeBtn:SetAlpha(r.canRequire and 1 or 0.75)
                r.scopeBtn:SetShown(isReq)
                local last = r.modeBtn
                if isReq then
                    local scope = ScopeLabel(s.scope)
                    SetButton(r.scopeBtn, scope, s.scope ~= "default" and COL.white or COL.dim)
                    rule, last = rule .. " · " .. ScopeLabel(CS.EffectiveScope(s)), r.scopeBtn
                end
                r.rowBtn:SetShown(multiRow)
                if multiRow then
                    local row = L.CONS_ROW_FMT:format(CS.EffectiveSlotRow(slots, idx) or 1)
                    SetButton(r.rowBtn, row, COL.text)
                    r.rowBtn:ClearAllPoints()
                    r.rowBtn:SetPoint("LEFT", last, "RIGHT", 8, 0)
                    rule, last = rule .. " · " .. row, r.rowBtn
                end
                r.handBtn:SetShown(isWpn)
                if isWpn then
                    local hand = HandLabel(s.hand)
                    SetButton(r.handBtn, hand, COL.text)
                    r.handBtn:ClearAllPoints()
                    r.handBtn:SetPoint("LEFT", last, "RIGHT", 8, 0)
                    rule = rule .. " · " .. hand
                end
                -- Default items need only an icon, a name and a count. Keep
                -- custom rules and actual bindings visible even when folded.
                local sub = (expanded or isWpn or multiRow or not isReq or s.scope ~= "default") and rule or ""
                if short and not expanded then sub = sub == "" and short or (short .. " · " .. sub) end
                r.summary:SetText(sub)
                r.summary:SetShown(sub ~= "")
                r.up:SetAlpha(idx > 1 and 1 or 0.35)
                r.dn:SetAlpha(idx < n and 1 or 0.35)
                -- The column stays put even at zero stock. Only exceptionally
                -- long names grow the row, leaving all actions on its midline.
                local col = WK.InnerWidth() - 4 - 52 - 6 - r.edit:GetWidth() - 12
                local w = col - math.max(52, math.ceil(UI.TextWidth(r.count)) + 12)
                if expanded then w = w - r.keyBtn:GetWidth() - 16 end
                local nh = WK.TextHeight(r.nameFs, w, WK.WIN.BUTTON)
                local sh = sub ~= "" and WK.TextHeight(r.summary, w, WK.WIN.META) or 0
                local h = math.max(ROW_H, 4 * math.ceil((nh + sh + 12) / 4))
                local top = math.floor((h - nh - sh - (sh > 0 and 2 or 0)) / 2)
                r.nameFs:ClearAllPoints()
                r.nameFs:SetPoint("TOPLEFT", r, "TOPLEFT", 52, -top)
                r.summary:ClearAllPoints()
                r.summary:SetPoint("TOPLEFT", r, "TOPLEFT", 52, -top - nh - 2)
                r.top = y
                r:SetHeight(h)
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", listBox, "TOPLEFT", 2, -y)
                r:SetPoint("TOPRIGHT", listBox, "TOPRIGHT", -2, -y)
                y = y + h + (expanded and DETAIL_H or 0)
                r:Show()
            else
                r:Hide()
                r.detail:Hide()
            end
        end
        local listH = n == 0 and EMPTY_LIST_H or y + 2
        if listH ~= lastListH or resize then
            lastListH = listH
            listBox:SetHeight(listH)
            listWrap.dynamicHeight = listH + 4
            listWrap:SetHeight(listH + 4)
            if kit.Relayout and not fitting then kit.Relayout(page) end
        end
    end

    page.FitContents = function() RefreshList(true) end
    CS.OnListChange(function()
        if not (captureBtn or pendingRestoreBtn) then
            local win = _G.HIVECombatWindow
            if win and win.IsShown and not win:IsShown() and page:GetParent() ~= _G.UIParent then return end
        end
        RefreshList()
    end)
    if CS.OnCombatStart then CS.OnCombatStart(function() StopKeyCapture(false) end) end
    page:HookScript("OnShow", function()
        CS.listOpen = true
        S.RegisterWanted()
        ResetEdit()
        editSpec = CS.ActiveSpec and CS.ActiveSpec() or "default"
        lastActiveSpec = editSpec
        pageOffset = 0
        StopKeyCapture(false)
        HideCopyMenu()
        RefreshList()
    end)
    page:HookScript("OnHide", function()
        CS.listOpen = false
        S.RegisterWanted()
        ResetEdit()
        StopKeyCapture(false)
        HideCopyMenu()
    end)
    RefreshList()
    page._consSpecBar = specBar
    page._consSpecTabs = specTabs
    page._consSpecCounter = specCounter
    page._consListBox = listBox
    page._consRows = rows
    page._consNextBtn, page._consPrevBtn = nextBtn, prevBtn
    page._consClearBtn, page._consConfirm, page._consDrop = clearBtn, confirm, drop
    page._consCopyBtn = copyBtn
    page._consCopyMenu = copyMenu
    page._consCopyRows = copyRows
    page._consQuickBindBtn = quickBindBtn
    return RefreshList
end

-- ---------------------------------------------------------------------------------------------
-- Register standalone ALL CLASSES -> Consumables page (order = 18, right beside Pull light)
-- ---------------------------------------------------------------------------------------------
local function MinFormat(v) return L.CONS_MIN_FMT:format(math.floor(v + 0.5)) end
local function PxFormat(v) return ("%d px"):format(math.floor(v + 0.5)) end
local function WarnMinDim()
    return Off() or (CS.GlobalScope ~= nil and CS.GlobalScope() == "off")
end
local function RowAlignDim()
    return Off() or (CS.MaxRowsForLayout ~= nil and CS.MaxRowsForLayout() < 2)
end

S.Page({
    key = "consumables",
    group = "all",
    name = L.CONS_PAGE,
    sub = L.CONS_PAGE_SUB,
    module = m,
    order = 18,
    icon = "INV_Potion_41",
    sample = CS.Sample,
    build = function(page, kit)
        local L2 = kit.L
        -- Keep the live bar's switch and actions in one measured row. Editing
        -- another spec below never changes what Quick bind targets on the HUD.
        local main = kit.Row(page, L2.CONS_SEC_MAIN, L2.CONS_ENABLE_TIP)
        local kb = kit.Button(main, L2.CONS_KB_BTN, 148, false, function()
            if CS.ToggleQuickBind then CS.ToggleQuickBind() end
        end, L2.CONS_KB_TIP)
        main.control, main.setting = kb, "consumables"
        if rawget(main, "searchItem") then
            main.searchItem.section = L2.CONS_ACTIONS .. " · " .. L2.CONS_KB_BTN
            main.searchItem.label = L2.CONS_ENABLE
        end

        local slotsHead = kit.Heading(page, L2.CONS_SEC_SLOTS, "INV_Misc_Bag_08")
        if slotsHead then slotsHead.measure = function() return 32 end end
        BuildSlotManager(page, kit, slotsHead, kb)

        kit.Heading(page, L2.CONS_CHECKS, "INV_Potion_41")
        kit.SegmentRow(page, "consumableScope", L2.CONS_SCOPE, L2.CONS_SCOPE_TIP, 320, {
            { "raid", L2.CONS_SCOPE_RAID },
            { "both", L2.CONS_SCOPE_BOTH },
            { "party", L2.CONS_SCOPE_PARTY },
            { "off", L2.CONS_SCOPE_OFF },
        }).dimBy = Off
        kit.SegmentRow(page, "consumableShow", L2.CONS_SHOW, L2.CONS_SHOW_TIP, 276, {
            { "always", L2.CONS_SHOW_ALWAYS },
            { "instances", L2.CONS_SHOW_INST },
            { "raid", L2.CONS_SHOW_RAID },
        }).dimBy = Off
        kit.ToggleRow(page, "consumableWarnPills", L2.CONS_PILLS, L2.CONS_PILLS_TIP).dimBy = Off
        kit.SliderRow(page, "consumableWarnMin", L2.CONS_WARN_MIN, L2.CONS_WARN_MIN_TIP, 1, 15, 1, MinFormat, true).dimBy = WarnMinDim

        kit.Heading(page, L2.CONS_SEC_LOOK, "INV_Misc_Gem_Variety_02")
        kit.SegmentRow(page, "consumableStyle", L2.CONS_STYLE, L2.CONS_STYLE_TIP, 200, {
            { "compact", L2.CONS_STYLE_COMPACT },
            { "bar", L2.CONS_STYLE_BAR },
        }).dimBy = Off
        kit.SegmentRow(page, "consumableLayout", L2.CONS_LAYOUT, L2.CONS_LAYOUT_TIP, 320, {
            { "row", L2.CONS_LAYOUT_ROW },
            { "grid2", L2.CONS_LAYOUT_GRID2 },
            { "grid3", L2.CONS_LAYOUT_GRID3 },
            { "col", L2.CONS_LAYOUT_COL },
        }).dimBy = Off
        kit.SegmentRow(page, "consumableRowAlign", L2.CONS_ROW_ALIGN, L2.CONS_ROW_ALIGN_TIP, 252, {
            { "left", L2.CONS_ALIGN_LEFT },
            { "center", L2.CONS_ALIGN_CENTER },
            { "right", L2.CONS_ALIGN_RIGHT },
        }).dimBy = RowAlignDim
        kit.ToggleRow(page, "consumableBg", L2.CONS_BG, L2.CONS_BG_TIP).dimBy = Off
        kit.SliderRow(page, "consumableSlotSize", L2.CONS_SLOT_SIZE, L2.CONS_SLOT_SIZE_TIP, 28, 44, 4, PxFormat, true).dimBy = Off
    end,
})

return CS
