-- RaidDebuffsPage.lua: standalone ALL CLASSES -> Raid Debuffs options page for RaidDebuffs.lua.
--
-- Split off from RaidDebuffs.lua to keep every file under Lua 5.1's slot/upvalue limits.
-- Creates no frames and registers no events at file load time; builds lazily when the settings
-- window opens, reusing a fixed pre-allocated row pool across filter/reorder/split updates.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
local RD = ns.RaidDebuffs
local Data = ns.RaidDebuffsData
if not (S and RD and Data and RD.module) then return end
local L = ns.L
local UI = ns.UI
local m = RD.module

S.Text({
    RD_WARN_LIMIT_HINT = { "No sound and no border change in combat", "Kein Ton und kein Rahmenwechsel im Kampf" },
    RD_GRID_FMT_ONE = { "%d x %d px (1 row · %d active)", "%d x %d px (1 Zeile · %d aktiv)" },
    RD_GRID_FMT_MULTI = { "%d x %d px (%d rows · %d active)", "%d x %d px (%d Zeilen · %d aktiv)" },
    RD_GRID_EMPTY = {
        "Nothing picked yet. Choose below or take a preset.",
        "Noch nichts ausgewählt. Such dir unten was aus oder nimm eine Vorlage.",
    },
    RD_COUNT_FMT = { "%d selected", "%d ausgewählt" },
    RD_CAT_ALL = { "All", "Alle" },
    RD_CAT_GROUPS_SHORT = { "One Counts", "Einer zählt" },
    RD_CAT_RAID_SHORT = { "Raid", "Raid" },
    RD_CAT_PERSONAL_SHORT = { "Your Own", "Eigene" },
    RD_PRESET_TIP = { "You can still change everything afterwards.", "Du kannst danach noch alles ändern." },
    RD_SPLIT_SUB = { "Split into %d icons", "Aufgeteilt in %d Symbole" },
    RD_SPLIT_TIP = { "One icon for all of them, or one each.", "Ein Symbol für alle oder für jeden ein eigenes." },
    RD_OWN_TIP = { "Any counts everyone's, Own only yours.", "Alle zählt die von jedem, Eigen nur deine." },
    RD_PERSONAL_LOCK_TIP = {
        "On Forever it only helps you, so you only see your own.",
        "Auf Forever hilft er nur dir, deshalb siehst du nur deinen.",
    },
    RD_YOUR_CLASS_TIP = { "Your class can cast this", "Kann deine Klasse wirken" },
})

local C = {
    MAX_ROWS = 40,
    ROW_H = 52,
    PRESET_H = 36,
    CAT_H = 36,
    PENDING_H = 32,
    PERSONAL_NOTE_H = 56,
    ARROW_W = 20,
    CHECK_SZ = 16,
    ICON_SZ = 26,
    ICON_LEFT = 74,
    TEXT_LEFT = 108,
    SPLIT_W = 84,
    OWN_W = 92,
    CATS = {
        { key = "all", labelKey = "RD_CAT_ALL" },
        { key = "group", labelKey = "RD_CAT_GROUPS_SHORT" },
        { key = "raid", labelKey = "RD_CAT_RAID_SHORT" },
        { key = "personal", labelKey = "RD_CAT_PERSONAL_SHORT" },
    },
}

local function Db() return ns.db or {} end
local function Off() return not RD.Enabled() end
local function NotHighlight() return Off() or Db().rdMissing ~= "highlight" end
local function WarnMasterDim() return Off() or Db().rdTimer == false end
local function WarnSubDim() return Off() or Db().rdTimer == false or Db().rdWarn == false end
local function BgDim() return Off() or Db().rdMissing == "hide" end
local function ClassNow() return (ns.PlayerClass and ns.PlayerClass()) or S.class end

local function IntFormat(v) return ("%d"):format(math.floor((tonumber(v) or 0) + 0.5)) end
local function PxFormat(v) return ("%d px"):format(math.floor((tonumber(v) or 0) + 0.5)) end
local function SecFormat(v) return ("%d s"):format(math.floor((tonumber(v) or 0) + 0.5)) end

local function BuildSearchTip(def, subText)
    local parts = {}
    if def.nameEn and def.nameEn ~= "" then parts[#parts + 1] = def.nameEn end
    if def.nameDe and def.nameDe ~= "" and def.nameDe ~= def.nameEn then parts[#parts + 1] = def.nameDe end
    if subText and subText ~= "" then parts[#parts + 1] = subText end
    if def.members then
        for i = 1, #def.members do
            local mem = def.members[i]
            if mem.nameEn then parts[#parts + 1] = mem.nameEn end
            if mem.nameDe and mem.nameDe ~= mem.nameEn then parts[#parts + 1] = mem.nameDe end
        end
    end
    return table.concat(parts, " · ")
end

local function BuildUserTip(def, isSplitHeader, canApply)
    local lines = {}
    if isSplitHeader and def.members then
        lines[#lines + 1] = L.RD_SPLIT_SUB:format(#def.members)
    else
        local sub = Data.EntrySub(def)
        if sub ~= "" then lines[#lines + 1] = sub end
    end
    if def.members and not isSplitHeader then
        local names = {}
        for i = 1, #def.members do names[i] = Data.EntryName(def.members[i]) end
        lines[#lines + 1] = table.concat(names, ", ")
    end
    if canApply and not isSplitHeader then
        lines[#lines + 1] = L.RD_YOUR_CLASS_TIP
    end
    if def.personal then
        lines[#lines + 1] = L.RD_PERSONAL_LOCK_TIP
    end
    return table.concat(lines, "\n")
end

-- ---------------------------------------------------------------------------------------------
-- Debuff & non-stacking group manager (role presets, category filter, searchable pooled rows)
-- ---------------------------------------------------------------------------------------------
local function BuildDebuffManager(page, kit, debuffsHead)
    local COL, SIG = UI.COLOR, UI.SIGNAL
    local WK = ns.WinKit
    local WIN = WK and WK.WIN or { HOVER = 0.05, ROW = 15, HINT = 13, MIN = 12 }
    local state = {
        cat = "all",
        rows = {},
        flat = {},
        presetBtns = {},
        catTabs = {},
    }

    -- Live active debuff counter right-aligned in the "Tracked Debuffs" section heading.
    local countFs
    if debuffsHead then
        countFs = WK.Text(debuffsHead, "META", COL.dim, "")
        countFs:SetPoint("RIGHT", debuffsHead, "BOTTOMRIGHT", -8, 14)
        countFs:SetJustifyH("RIGHT")
    end

    local function SetBtnColor(btn, col)
        btn.restColor = col
        if btn.label then UI.Tint(btn.label, col) end
    end

    local function SmallBtn(parent, txt, w, onClick, tip)
        local b = kit.Button(parent, txt, w, false, onClick, tip)
        local arrow = txt == "^" or txt == "v"
        WK.Compact(b, w, 32, arrow)
        if arrow then UI.Action(b, txt == "^" and "up" or "down", "only", 16) end
        return b
    end

    -- 5 Role Presets strip (Tank · Melee · Caster · Healer · Raid Lead).
    local presetWrap = CreateFrame("Frame", nil, page)
    presetWrap:SetHeight(C.PRESET_H)
    local presetBar = CreateFrame("Frame", nil, presetWrap)
    presetBar:SetHeight(C.PRESET_H)
    presetBar:SetPoint("TOPLEFT", presetWrap, "TOPLEFT", 8, 0)
    presetBar:SetPoint("TOPRIGHT", presetWrap, "TOPRIGHT", -8, 0)
    UI.Fill(presetBar, "BACKGROUND", COL.inset, 1):SetAllPoints()
    UI.Border(presetBar, COL.line, 1, "BORDER", 0.85)

    local RefreshAll

    for i = 1, #Data.PRESETS do
        local p = Data.PRESETS[i]
        local b = CreateFrame("Button", nil, presetBar)
        b:SetHeight(C.PRESET_H - 2)
        b.bg = UI.Fill(b, "BACKGROUND", COL.menuHover, 0)
        b.bg:SetAllPoints()
        b.sep = UI.Fill(b, "BORDER", COL.line, 0.45)
        b.sep:SetWidth(1)
        b.sep:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -4)
        b.sep:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 4)
        b.sep:SetShown(i > 1)
        b.accent = UI.Fill(b, "OVERLAY", COL.lit, 1)
        b.accent:SetHeight(2)
        b.accent:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 1, 0)
        b.accent:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 0)
        b.accent:Hide()
        local labelKey = "RD_PRESET_" .. p.key:upper()
        local pLabel = L[labelKey] or p.nameEn or p.key
        b.lbl = WK.Text(b, "META", COL.dim, pLabel)
        b.lbl:SetAllPoints(b)
        b.lbl:SetJustifyH("CENTER")
        b.lbl:SetJustifyV("MIDDLE")
        if b.lbl.SetWordWrap then b.lbl:SetWordWrap(false) end
        b._presetKey = p.key
        b._presetLabel = pLabel
        b:SetScript("OnClick", function(self)
            RD.ApplyPreset(self._presetKey)
        end)
        b:SetScript("OnEnter", function(self)
            if not self._active then UI.Paint(self.bg, COL.menuHover, WIN.HOVER) end
            if UI.ShowTip then
                local names = {}
                for j = 1, #p.keys do
                    local d = Data.BY_KEY[p.keys[j]]
                    if d then names[#names + 1] = Data.EntryName(d) end
                end
                UI.ShowTip(self, self._presetLabel, L.RD_PRESET_TIP .. "\n" .. table.concat(names, ", "))
            end
        end)
        b:SetScript("OnLeave", function(self)
            if not self._active then UI.Paint(self.bg, COL.menuHover, 0) end
            if UI.HideTip then UI.HideTip() end
        end)
        state.presetBtns[i] = b
    end
    kit.Place(page, presetWrap, C.PRESET_H + 4)

    -- Category filter strip (All · Groups · Raid · Personal).
    local catWrap = CreateFrame("Frame", nil, page)
    catWrap:SetHeight(C.CAT_H)
    local catBar = CreateFrame("Frame", nil, catWrap)
    catBar:SetHeight(C.CAT_H)
    catBar:SetPoint("TOPLEFT", catWrap, "TOPLEFT", 8, 0)
    catBar:SetPoint("TOPRIGHT", catWrap, "TOPRIGHT", -8, 0)
    UI.Fill(catBar, "BACKGROUND", COL.inset, 1):SetAllPoints()
    UI.Border(catBar, COL.line, 1, "BORDER", 0.85)

    for i = 1, #C.CATS do
        local catDef = C.CATS[i]
        local tb = CreateFrame("Button", nil, catBar)
        tb:SetHeight(C.CAT_H - 2)
        tb.bg = UI.Fill(tb, "BACKGROUND", COL.menuHover, 0)
        tb.bg:SetAllPoints()
        tb.sep = UI.Fill(tb, "BORDER", COL.line, 0.45)
        tb.sep:SetWidth(1)
        tb.sep:SetPoint("TOPLEFT", tb, "TOPLEFT", 0, -4)
        tb.sep:SetPoint("BOTTOMLEFT", tb, "BOTTOMLEFT", 0, 4)
        tb.sep:SetShown(i > 1)
        tb.accent = UI.Fill(tb, "OVERLAY", COL.lit, 1)
        tb.accent:SetHeight(2)
        tb.accent:SetPoint("BOTTOMLEFT", tb, "BOTTOMLEFT", 1, 0)
        tb.accent:SetPoint("BOTTOMRIGHT", tb, "BOTTOMRIGHT", -1, 0)
        tb.accent:Hide()
        tb.lbl = WK.Text(tb, "META", COL.dim, L[catDef.labelKey] or catDef.key)
        tb.lbl:SetAllPoints(tb)
        tb.lbl:SetJustifyH("CENTER")
        tb.lbl:SetJustifyV("MIDDLE")
        if tb.lbl.SetWordWrap then tb.lbl:SetWordWrap(false) end
        tb._catKey = catDef.key
        tb:SetScript("OnClick", function(self)
            if state.cat ~= self._catKey then
                state.cat = self._catKey
                RefreshAll()
            end
        end)
        tb:SetScript("OnEnter", function(self)
            if state.cat ~= self._catKey then UI.Paint(self.bg, COL.menuHover, WIN.HOVER) end
        end)
        tb:SetScript("OnLeave", function(self)
            if state.cat ~= self._catKey then UI.Paint(self.bg, COL.menuHover, 0) end
        end)
        state.catTabs[i] = tb
    end
    kit.Place(page, catWrap, C.CAT_H + 8)

    -- Honest Forever personal-debuff note (shown on the Personal tab).
    local pNote = CreateFrame("Frame", nil, page)
    pNote:SetHeight(C.PERSONAL_NOTE_H)
    local pBox = CreateFrame("Frame", nil, pNote)
    pBox:SetPoint("TOPLEFT", pNote, "TOPLEFT", 8, 0)
    pBox:SetPoint("BOTTOMRIGHT", pNote, "BOTTOMRIGHT", -8, 4)
    UI.Fill(pBox, "BACKGROUND", COL.inset, 0.95):SetAllPoints()
    UI.Border(pBox, COL.line, 1, "BORDER", 0.75)
    local pEdge = UI.Fill(pBox, "ARTWORK", SIG.guard.line, 1)
    pEdge:SetWidth(2)
    pEdge:SetPoint("TOPLEFT", pBox, "TOPLEFT", 1, -1)
    pEdge:SetPoint("BOTTOMLEFT", pBox, "BOTTOMLEFT", 1, 1)
    local pText = WK.Body(pBox, "HINT", COL.dim, L.RD_HINT_PERSONAL)
    pText:SetPoint("LEFT", pBox, "LEFT", 10, 0)
    function pNote:measure()
        return math.max(C.PERSONAL_NOTE_H, WK.TextHeight(pText, 566, WIN.HINT) + 18)
    end
    kit.Place(page, pNote, C.PERSONAL_NOTE_H, function() return state.cat == "personal" end)

    local function BuildControls(r, idx)
        -- Subtle hairline between debuff rows.
        local rowRule = UI.Fill(r, "BACKGROUND", COL.line, 0.35)
        rowRule:SetHeight(1)
        rowRule:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 8, 0)
        rowRule:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -8, 0)

        local upBtn = SmallBtn(r, "^", C.ARROW_W, function()
            local item = state.flat[idx]
            if item and item.topKey then RD.MoveOrder(item.topKey, -1, state.cat) end
        end)
        upBtn:SetPoint("LEFT", r, "LEFT", 4, 0)

        local dnBtn = SmallBtn(r, "v", C.ARROW_W, function()
            local item = state.flat[idx]
            if item and item.topKey then RD.MoveOrder(item.topKey, 1, state.cat) end
        end)
        dnBtn:SetPoint("LEFT", upBtn, "RIGHT", 2, 0)

        -- Tree connector line shown on split member child rows.
        local branchV = UI.Fill(r, "ARTWORK", COL.line, 0.85)
        branchV:SetSize(2, C.ROW_H - 12)
        branchV:SetPoint("LEFT", r, "LEFT", 26, 0)
        local branchH = UI.Fill(r, "ARTWORK", COL.line, 0.85)
        branchH:SetSize(20, 1)
        branchH:SetPoint("LEFT", branchV, "RIGHT", 0, 0)
        branchV:Hide()
        branchH:Hide()

        -- Compact HIVE check indicator (16x16 square box, ember fill + white inner mark when active).
        local chk = CreateFrame("Frame", nil, r)
        chk:SetSize(C.CHECK_SZ, C.CHECK_SZ)
        chk:SetPoint("LEFT", r, "LEFT", 52, 0)
        chk.bg = UI.Fill(chk, "BACKGROUND", COL.track, 1)
        chk.bg:SetAllPoints()
        chk.rim = UI.Border(chk, COL.line, 1, "BORDER", 1)
        chk.dot = UI.Fill(chk, "ARTWORK", COL.inset, 1)
        chk.dot:SetSize(6, 6)
        chk.dot:SetPoint("CENTER", chk, "CENTER", 0, 0)
        chk.dot:Hide()

        -- Framed 22x22 runtime WoW spell icon (1 px black key line) + 4 px gold class-duty pip (matches HUD).
        local icoBox = CreateFrame("Frame", nil, r)
        icoBox:SetSize(C.ICON_SZ, C.ICON_SZ)
        icoBox:SetPoint("LEFT", r, "LEFT", C.ICON_LEFT, 0)
        UI.Fill(icoBox, "BACKGROUND", COL.key, 1):SetAllPoints()
        local ico = icoBox:CreateTexture(nil, "ARTWORK")
        ico:SetPoint("TOPLEFT", icoBox, "TOPLEFT", 1, -1)
        ico:SetPoint("BOTTOMRIGHT", icoBox, "BOTTOMRIGHT", -1, 1)
        ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        UI.Unsnap(ico)

        local classPip = CreateFrame("Frame", nil, icoBox)
        classPip:SetSize(6, 6)
        classPip:SetPoint("TOPRIGHT", icoBox, "TOPRIGHT", -1, -1)
        UI.Fill(classPip, "BACKGROUND", COL.key, 1):SetAllPoints(classPip)
        local pipDot = UI.Fill(classPip, "OVERLAY", SIG.now.line, 1)
        pipDot:SetPoint("TOPLEFT", classPip, "TOPLEFT", 1, -1)
        pipDot:SetPoint("BOTTOMRIGHT", classPip, "BOTTOMRIGHT", -1, 1)
        classPip:Hide()

        -- Right-hand controls: initialized with the longest label so SizeButton reserves enough room in EN & DE.
        local ownInit = L.RD_PERSONAL_TAG or L.RD_ANY
        local ownBtn = SmallBtn(r, ownInit, C.OWN_W, function()
            local item = state.flat[idx]
            if not (item and item.def) or item.def.personal or item.splitHeader then return end
            RD.SetOwn(item.def.key, not RD.IsOwn(item.def.key))
        end, L.RD_OWN_TIP)
        ownBtn:SetPoint("RIGHT", r, "RIGHT", -8, 0)
        r.ownOnly = WK.Text(r, "META", SIG.guard.text, L.RD_PERSONAL_TAG)
        r.ownOnly:SetPoint("RIGHT", r, "RIGHT", -12, 0)
        r.ownOnly:Hide()

        local splitInit = (#(L.RD_GROUP or "") > #(L.RD_SPLIT or "")) and L.RD_GROUP or L.RD_SPLIT
        local splitBtn = SmallBtn(r, splitInit, C.SPLIT_W, function()
            local item = state.flat[idx]
            if not (item and item.groupKey) then return end
            RD.SetSplit(item.groupKey, not RD.IsSplit(item.groupKey))
        end, L.RD_SPLIT_TIP)
        splitBtn:SetPoint("RIGHT", ownBtn, "LEFT", -4, 0)

        -- Group explanations use their actual wrapping width. A child
        -- without an explanation sits on the icon's centre line.
        function r:measure()
            local w = WK.InnerWidth() - C.TEXT_LEFT - (rawget(self, "textInset") or 0)
            local lh = WK.TextHeight(self.label, w, WIN.ROW)
            local hasSub = self.hint:GetText() ~= ""
            local sh = hasSub and WK.TextHeight(self.hint, w, WIN.HINT) + 2 or 0
            local h = math.max(C.ROW_H, 4 * math.ceil((lh + sh + 12) / 4))
            local top = math.floor((h - lh - sh) / 2)
            self.label:ClearAllPoints()
            self.label:SetPoint("TOPLEFT", self, "TOPLEFT", C.TEXT_LEFT, -top)
            self.hint:ClearAllPoints()
            self.hint:SetPoint("TOPLEFT", self, "TOPLEFT", C.TEXT_LEFT, -top - lh - 2)
            self.hint:SetShown(hasSub)
            return h
        end

        r:SetScript("OnClick", function()
            local item = state.flat[idx]
            if not (item and item.def) then return end
            if item.splitHeader then
                RD.SetSplit(item.groupKey, false)
            else
                RD.SetPicked(item.def.key, not RD.IsPicked(item.def.key))
            end
        end)
        r:SetScript("OnEnter", function(self)
            UI.Paint(self.hover, COL.menuHover, WIN.HOVER)
            if self._tipTitle and UI.ShowTip then
                UI.ShowTip(self, self._tipTitle, self._tipText or "")
            end
        end)
        r:SetScript("OnLeave", function(self)
            UI.Paint(self.hover, COL.menuHover, 0)
            if UI.HideTip then UI.HideTip() end
        end)

        r.upBtn, r.dnBtn, r.branchV, r.branchH = upBtn, dnBtn, branchV, branchH
        r.chk, r.icoBox, r.ico, r.classPip, r.ownBtn, r.splitBtn = chk, icoBox, ico, classPip, ownBtn, splitBtn
    end

    -- The search index keeps the same row objects through filtering and splits.
    for i = 1, C.MAX_ROWS do
        local idx = i
        local r = WK.IndexRow(page, "", nil, " ", function() return state.flat[idx] ~= nil end, C.ROW_H)
        r.setting = "rdPicked,rdOrder,rdSplit,rdOwn"
        local sItems = rawget(page, "searchItems")
        r._searchItem = sItems and sItems[#sItems] or nil
        state.rows[i] = r
    end

    local function LayoutStrip(bar, btns)
        local n = #btns
        if n == 0 then return end
        local barW = bar.GetWidth and bar:GetWidth() or 0
        if not (type(barW) == "number" and barW > 120) then barW = 580 end
        local innerW = barW - 2
        local eachW = math.floor(innerW / n)
        for i = 1, n do
            local b = btns[i]
            local w = (i == n) and (innerW - (n - 1) * eachW) or eachW
            b:SetWidth(w)
            b:ClearAllPoints()
            b:SetPoint("LEFT", bar, "LEFT", 1 + (i - 1) * eachW, 0)
        end
    end

    local function BindControls(r, item, def, isSplitHead, name, sub, class)
        local isMember = item.isMember == true
        local isGroup = item.groupKey ~= nil
        local picked = not isSplitHead and RD.IsPicked(def.key) or false
        local own = RD.IsOwn(def.key)
        local canApply = Data.CanClassApply(def, class)

        r.upBtn:SetShown(not isMember)
        r.dnBtn:SetShown(not isMember)
        if not isMember then
            r.upBtn:SetAlpha((item.topPos or 1) > 1 and 1 or 0.30)
            r.dnBtn:SetAlpha((item.topPos or 1) < (item.topTotal or 1) and 1 or 0.30)
        end
        r.branchV:SetShown(isMember)
        r.branchH:SetShown(isMember)

        r.chk:SetShown(not isSplitHead)
        if not isSplitHead then
            UI.Paint(r.chk.bg, picked and COL.menuMark or COL.track, 1)
            UI.PaintBorder(r.chk.rim, picked and COL.menuMark or COL.line, 1)
            r.chk.dot:SetShown(picked)
        end

        local tex = Data.ResolveIcon(def, class)
        if tex then r.ico:SetTexture(tex) end
        local litIcon = isSplitHead or picked
        if r.ico.SetDesaturated then r.ico:SetDesaturated(not litIcon) end
        r.ico:SetVertexColor(litIcon and 1 or 0.62, litIcon and 1 or 0.62, litIcon and 1 or 0.62, 1)
        if r.classPip then r.classPip:SetShown(canApply and not isSplitHead) end

        r.label:SetText(name)
        UI.Tint(r.label, (picked or isSplitHead) and COL.text or COL.dim)
        r.hint:SetText(sub)
        UI.Tint(r.hint, canApply and SIG.now.text or COL.muted)

        -- Right buttons: Split/Group for groups, Any/Own/Own-only for tracked rows.
        r.ownBtn:SetShown(not isSplitHead and not def.personal)
        r.ownOnly:SetShown(not isSplitHead and def.personal == true)
        r.splitBtn:SetShown(isGroup)
        if isGroup then
            r.splitBtn:ClearAllPoints()
            if isSplitHead then
                r.splitBtn:SetPoint("RIGHT", r, "RIGHT", -8, 0)
                if r.splitBtn.label then r.splitBtn.label:SetText(L.RD_GROUP) end
                SetBtnColor(r.splitBtn, SIG.guard.text)
            else
                r.splitBtn:SetPoint("RIGHT", r.ownBtn, "LEFT", -4, 0)
                if r.splitBtn.label then r.splitBtn.label:SetText(L.RD_SPLIT) end
                SetBtnColor(r.splitBtn, COL.text)
            end
        end
        if not isSplitHead and not def.personal then
            r.ownBtn.label:SetText(own and L.RD_OWN or L.RD_ANY)
            SetBtnColor(r.ownBtn, own and SIG.guard.text or COL.dim)
        end
        r.textInset = 16 + (isSplitHead and 0 or C.OWN_W) +
            (isGroup and (C.SPLIT_W + (isSplitHead and 0 or 4)) or 0)
        r._tipTitle = name
        r._tipText = BuildUserTip(def, isSplitHead, canApply)
    end

    RefreshAll = function(noRelayout)
        local entries = RD.GetEntries()
        local class = ClassNow()
        local slots = RD.ResolveSlots()
        local activeCount = #slots

        if countFs then
            countFs:SetText(L.RD_COUNT_FMT:format(activeCount))
            UI.Tint(countFs, activeCount > 0 and not Off() and SIG.run.text or COL.dim)
        end

        -- Update Role Presets strip.
        LayoutStrip(presetBar, state.presetBtns)
        local curPreset = RD.ActivePreset()
        for i = 1, #state.presetBtns do
            local b = state.presetBtns[i]
            local active = curPreset == b._presetKey
            b._active = active
            UI.Paint(b.bg, COL.selected, active and 0.9 or 0)
            b.accent:SetShown(active)
            UI.Tint(b.lbl, active and COL.text or COL.dim)
        end

        -- Count entries per category and update Category Filter strip.
        local counts = { all = #entries, group = 0, raid = 0, personal = 0 }
        for i = 1, #entries do
            local k = entries[i].kind
            if counts[k] ~= nil then counts[k] = counts[k] + 1 end
        end
        LayoutStrip(catBar, state.catTabs)
        for i = 1, #state.catTabs do
            local tb = state.catTabs[i]
            local cDef = C.CATS[i]
            local isSel = state.cat == tb._catKey
            tb.lbl:SetText(("%s (%d)"):format(L[cDef.labelKey] or cDef.key, counts[tb._catKey] or 0))
            UI.Paint(tb.bg, COL.selected, isSel and 0.9 or 0)
            tb.accent:SetShown(isSel)
            UI.Tint(tb.lbl, isSel and COL.text or COL.dim)
        end

        -- Build flattened visible row list respecting active order, category filter and split groups.
        local flat = {}
        local visiblePosition, total = 0, counts[state.cat]
        local nEntries = #entries
        for i = 1, nEntries do
            local e = entries[i]
            if state.cat == "all" or e.kind == state.cat then
                visiblePosition = visiblePosition + 1
                if e.kind == "group" and RD.IsSplit(e.key) and e.members then
                    flat[#flat + 1] = {
                        def = e,
                        topKey = e.key,
                        topPos = visiblePosition,
                        topTotal = total,
                        groupKey = e.key,
                        splitHeader = true,
                    }
                    for j = 1, #e.members do
                        flat[#flat + 1] = {
                            def = e.members[j],
                            parentKey = e.key,
                            isMember = true,
                        }
                    end
                else
                    flat[#flat + 1] = {
                        def = e,
                        topKey = e.key,
                        topPos = visiblePosition,
                        topTotal = total,
                        groupKey = e.kind == "group" and e.key or nil,
                    }
                end
            end
        end
        state.flat = flat

        -- Keep the search text current even before the controls are needed.
        for i = 1, C.MAX_ROWS do
            local r = state.rows[i]
            local item = flat[i]
            if item and item.def then
                local def = item.def
                local isSplitHead = item.splitHeader == true
                local name = Data.EntryName(def)
                local sub
                if isSplitHead and def.members then
                    sub = L.RD_SPLIT_SUB:format(#def.members)
                else
                    sub = Data.EntrySub(def)
                end
                if r._searchItem then
                    r._searchItem.label = name
                    r._searchItem.hint = sub
                    r._searchItem.tip = BuildSearchTip(def, sub)
                end
                if rawget(r, "upBtn") then
                    BindControls(r, item, def, isSplitHead, name, sub, class)
                end
            else
                r._tipTitle = nil
                r._tipText = nil
                if r._searchItem then
                    r._searchItem.label = ""
                    r._searchItem.hint = ""
                    r._searchItem.tip = ""
                end
            end
        end

        if not noRelayout and kit.Relayout and page.viewport and type(rawget(page.viewport, "view")) == "number" then
            kit.Relayout(page)
        end
    end

    local function Hook(frame, script, fn)
        local prev = frame.GetScript and frame:GetScript(script)
        if type(prev) == "function" then
            frame:SetScript(script, function(...)
                prev(...)
                fn(...)
            end)
        else
            frame:SetScript(script, fn)
        end
    end

    RD.OnListChange(function()
        RefreshAll(not (page.IsShown and page:IsShown()))
    end)
    Hook(page, "OnShow", function()
        RefreshAll()
    end)
    Hook(page, "OnHide", function()
        if state.cat ~= "all" then
            state.cat = "all"
            RefreshAll(true)
        end
    end)

    WK.OnVisit(page, function()
        for i, row in ipairs(state.rows) do BuildControls(row, i) end
        if rawget(page, "_rdState") then RefreshAll(true) end
    end)
    RefreshAll(true)
    page._rdState = state
    page._rdPresetBar = presetBar
    page._rdCatBar = catBar
    page._rdRefresh = RefreshAll
    return RefreshAll
end

-- ---------------------------------------------------------------------------------------------
-- Register standalone ALL CLASSES -> Raid Debuffs page (order = 17, beside Consumables & Pull)
-- ---------------------------------------------------------------------------------------------
S.Page({
    key = "raidDebuffs",
    group = "all",
    name = L.PAGE_RAID_DEBUFFS,
    sub = L.PAGE_SUB_RAID_DEBUFFS,
    module = m,
    order = 17,
    icon = "Ability_Warrior_Sunder",
    sample = RD.Sample,
    build = function(page, kit)
        local COL, SIG = UI.COLOR, UI.SIGNAL
        local WK = ns.WinKit

        -- Amber OOC pending banner shown only while edits wait for combat to end.
        local pendWrap = CreateFrame("Frame", nil, page)
        pendWrap:SetHeight(C.PENDING_H)
        local pendBox = CreateFrame("Frame", nil, pendWrap)
        pendBox:SetPoint("TOPLEFT", pendWrap, "TOPLEFT", 8, -2)
        pendBox:SetPoint("BOTTOMRIGHT", pendWrap, "BOTTOMRIGHT", -8, 2)
        UI.Fill(pendBox, "BACKGROUND", COL.inset, 0.96):SetAllPoints()
        UI.Border(pendBox, SIG.amber.line, 1, "BORDER", 0.65)
        local pendEdge = UI.Fill(pendBox, "ARTWORK", SIG.amber.line, 1)
        pendEdge:SetWidth(3)
        pendEdge:SetPoint("TOPLEFT", pendBox, "TOPLEFT", 1, -1)
        pendEdge:SetPoint("BOTTOMLEFT", pendBox, "BOTTOMLEFT", 1, 1)
        local pendText = (WK and WK.Body) and WK.Body(pendBox, UI.TYPE.LABEL, SIG.amber.text, L.RD_PENDING_NOTE)
            or kit.Text(pendBox, UI.TYPE.LABEL, SIG.amber.text, L.RD_PENDING_NOTE)
        pendText:SetPoint("LEFT", pendBox, "LEFT", 10, 0)
        pendText:SetPoint("RIGHT", pendBox, "RIGHT", -8, 0)
        pendText:SetJustifyH("LEFT")
        if pendText.SetWordWrap then pendText:SetWordWrap(false) end
        kit.Place(page, pendWrap, C.PENDING_H, function() return RD.IsPending() == true end)
        page._rdPending = pendWrap

        -- Section 1: Visibility & Target
        kit.Heading(page, L.RD_SEC_GENERAL, "Ability_Warrior_Sunder")
        local shownIn = kit.SegmentRow(page, "rdShow", L.RD_SHOW, L.RD_SHOW_TIP, 344, {
            { "always", L.RD_SHOW_ALWAYS },
            { "party", L.RD_SHOW_PARTY },
            { "raid", L.RD_SHOW_RAID },
            { "partyRaid", L.RD_SHOW_PARTY_RAID },
        }); shownIn.wide = true; shownIn.dimBy = Off
        kit.SegmentRow(page, "rdTarget", L.RD_TARGET, L.RD_TARGET_TIP, 304, {
            { "all", L.RD_TARGET_ALL },
            { "elite", L.RD_TARGET_ELITE },
            { "boss", L.RD_TARGET_BOSS },
        }).dimBy = Off

        -- Section 2: Missing Debuffs & Warnings
        kit.Heading(page, L.RD_SEC_MISSING, "Spell_Shadow_CurseOfSargeras")
        kit.SegmentRow(page, "rdMissing", L.RD_MISSING, L.RD_MISSING_TIP, 288, {
            { "dim", L.RD_MISSING_DIM },
            { "highlight", L.RD_MISSING_HIGHLIGHT },
            { "hide", L.RD_MISSING_HIDE },
        }).dimBy = Off
        kit.ToggleRow(page, "rdHighlightCombat", L.RD_HIGHLIGHT_COMBAT, L.RD_HIGHLIGHT_COMBAT_TIP).dimBy = NotHighlight
        kit.ToggleRow(page, "rdWarn", L.RD_WARN, L.RD_WARN_TIP, L.RD_WARN_LIMIT_HINT).dimBy = WarnMasterDim
        kit.SliderRow(page, "rdWarnAt", L.RD_WARN_AT, L.RD_WARN_AT_TIP, 3, 10, 1, SecFormat, true).dimBy = WarnSubDim
        kit.ToggleRow(page, "rdWarnBlink", L.RD_WARN_BLINK, L.RD_WARN_BLINK_TIP).dimBy = WarnSubDim

        -- Section 3: Grid & Size + live pixel readout & Unlock button
        kit.Heading(page, L.RD_SEC_LAYOUT, "INV_Misc_Map_01")
        kit.SliderRow(page, "rdPerRow", L.RD_PER_ROW, L.RD_PER_ROW_TIP, 1, 16, 1, IntFormat, true).dimBy = Off
        kit.SegmentRow(page, "rdGrowH", L.RD_GROW_H, L.RD_GROW_H_TIP, 228, {
            { "left", L.RD_GROW_LEFT },
            { "center", L.RD_GROW_CENTER },
            { "right", L.RD_GROW_RIGHT },
        }).dimBy = Off
        kit.SegmentRow(page, "rdGrowV", L.RD_GROW_V, L.RD_GROW_V_TIP, 200, {
            { "down", L.RD_GROW_DOWN },
            { "up", L.RD_GROW_UP },
        }).dimBy = Off
        kit.SliderRow(page, "rdSize", L.RD_SIZE, L.RD_SIZE_TIP, 28, 44, 2, PxFormat, true).dimBy = Off
        kit.SliderRow(page, "rdGapX", L.RD_GAP_X, L.RD_GAP_X_TIP, 0, 12, 2, PxFormat, true).dimBy = Off
        kit.SliderRow(page, "rdGapY", L.RD_GAP_Y, L.RD_GAP_Y_TIP, 0, 12, 2, PxFormat, true).dimBy = Off

        -- Section 4: Icon Details (rdBg dims automatically in Hide mode)
        kit.Heading(page, L.RD_SEC_DISPLAY, "INV_Misc_Gem_Variety_02")
        kit.ToggleRow(page, "rdBg", L.RD_BG, L.RD_BG_TIP).dimBy = BgDim
        kit.ToggleRow(page, "rdSwipe", L.RD_SWIPE, L.RD_SWIPE_TIP).dimBy = Off
        kit.ToggleRow(page, "rdTimer", L.RD_TIMER, L.RD_TIMER_TIP).dimBy = Off
        kit.ToggleRow(page, "rdStacks", L.RD_STACKS, L.RD_STACKS_TIP).dimBy = Off
        kit.ToggleRow(page, "rdClassMark", L.RD_CLASS_MARK, L.RD_CLASS_MARK_TIP).dimBy = Off

        -- Section 5: Tracked Debuffs (Presets + Categories + Searchable Rows)
        local debuffsHead = kit.Heading(page, L.RD_SEC_DEBUFFS, nil, L.RD_SEC_DEBUFFS)
        BuildDebuffManager(page, kit, debuffsHead)
    end,
})

return RD
