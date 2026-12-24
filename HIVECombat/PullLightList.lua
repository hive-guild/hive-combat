-- PullLightList.lua: the pull light's list (PullLight.lua): the healers and whoever has no role yet beside the
-- light, the game's mana bar under each name, a click to set a role by hand.
--
-- Split off from PullLight.lua: that file's main chunk is near Lua 5.1's limit of 200 locals,
-- one more and the addon would not load. The light hands over what both use through ns.PullLight (PL.share); the
-- list's frame itself is the light's (PL.list, made in Build), the rows hang in it.
local _, ns = ...
if ns.legacyPresent then return end
local PL = ns.PullLight
if not (PL and PL.share and ns.UI) then return end
local L = ns.L
local sh = PL.share
local Db, Locked, Call, Present, Usable, GateBool, Saved = sh.Db, sh.Locked, sh.Call, sh.Present, sh.Usable, sh.GateBool, sh.Saved
local Solid, Text, ClassColor = sh.Solid, sh.Text, sh.ClassColor
local DIM, TAGS, MANA = sh.DIM, sh.TAGS, sh.MANA
local LIST_PAD, ROW_H, ROW_W, ROW_GAP = sh.LIST_PAD, sh.ROW_H, sh.ROW_W, sh.ROW_GAP
local members = PL.members

-- The list's own measures (rows 168 x 28 of key, raised and the rule; the class icon 20
-- in a key 22 at 3/3; the role glyph beside it, not over it: a key 16 at 27/6 with the role's colour 14 and
-- its letter 12; the name 12 at 47/3; the mana bar key 117 x 6 at 47/19 on the track, filled in the guard's line; the
-- tags as pills 16 high with a 12 word). Every colour a token of UI.lua.
local UI = ns.UI
local C, SIG = UI.COLOR, UI.SIGNAL
local LIST_ROWS = 8
PL.maxListHeight = LIST_ROWS * (ROW_H + ROW_GAP) - ROW_GAP + 2 * LIST_PAD
local LIST_ICON, BADGE, NAME_X = 20, 14, 47
local ICON_X, BADGE_X, BADGE_Y, BAR_Y, BAR_W = 3, 27, 6, 19, 117
local PILL_H, PILL_SIZE, PILL_PAD, PILL_GAP = 16, 12, 10, 4
local BAR_TEX = sh.SHAPES .. "bar"

-- ---------------------------------------------------------------------------------------------
-- The list: the healers (and who has no role yet), the game's mana bar under each name.
-- ---------------------------------------------------------------------------------------------
local rows = {}
PL.rows = rows
-- The role's colour: a healer runs (emerald), a damage dealer is dim, one without a role is gold: "set it here".
local ROLE_COLOR = { healer = SIG.run.line, dps = C.dim, unknown = SIG.now.line }
-- The tags' tones: dead and offline are missing (ember), far is "only just" (amber).
local TAG_TONE = { DEAD = SIG.miss, OFFLINE = SIG.miss, FAR = SIG.amber }

local function CycleRole(e)
    if Locked() or not (e and e.full) then return end
    local saved = Saved()
    local now = saved[e.full]
    if now == nil then
        saved[e.full] = (e.role == "healer" and not e.unknown) and "dps" or "healer"
    elseif now == "healer" then saved[e.full] = "dps"
    else saved[e.full] = nil end
    PL.Rebuild()
    if ns.Plates and ns.Plates.RefreshRoles then ns.Plates.RefreshRoles() end
end

local function ClassIconPath(class)
    return UI.ClassIconPath(class)
end

-- Shared row visuals for both the live list (Row) and the options preview (PullLightPage.lua).
local function DecorateRow(r, subBase)
    local sb = subBase or 0
    -- The row's material: key all round, raised inside, the rule's hairline along its top.
    local rowEdge = Solid(r, "BACKGROUND", C.key, sb)
    rowEdge:SetAllPoints(r)
    local rowBg = Solid(r, "BACKGROUND", C.raised, sb + 1)
    rowBg:SetPoint("TOPLEFT", r, "TOPLEFT", 1, -1)
    rowBg:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -1, 1)
    local rowRule = Solid(r, "BACKGROUND", C.rule, sb + 2)
    rowRule:SetPoint("TOPLEFT", rowBg, "TOPLEFT", 0, 0)
    rowRule:SetPoint("TOPRIGHT", rowBg, "TOPRIGHT", 0, 0)
    rowRule:SetHeight(1)
    -- Class icon (20 inside a key 22 at 3/3).
    local iconBg = Solid(r, "ARTWORK", C.key, 0)
    iconBg:SetSize(LIST_ICON + 2, LIST_ICON + 2)
    iconBg:SetPoint("TOPLEFT", r, "TOPLEFT", ICON_X, -ICON_X)
    local icon = r:CreateTexture(nil, "ARTWORK", nil, 1)
    icon:SetPoint("TOPLEFT", iconBg, "TOPLEFT", 1, -1)
    icon:SetSize(LIST_ICON, LIST_ICON)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.iconBg, r.icon = iconBg, icon
    -- The role glyph beside the icon (H / D / ?): the role's colour 14 in a key 16, the letter 12 in the ink.
    local badgeBg = Solid(r, "ARTWORK", C.key, 2)
    badgeBg:SetSize(BADGE + 2, BADGE + 2)
    badgeBg:SetPoint("TOPLEFT", r, "TOPLEFT", BADGE_X, -BADGE_Y)
    local glyph = Solid(r, "ARTWORK", C.dim, 3)
    glyph:SetSize(BADGE, BADGE)
    glyph:SetPoint("TOPLEFT", badgeBg, "TOPLEFT", 1, -1)
    r.glyph = glyph
    r.letter = Text(r, PILL_SIZE, C.ink, "")
    r.letter:SetPoint("CENTER", glyph, "CENTER", 0, UI.FigureDrop(PILL_SIZE))
    -- Class-coloured name, 12.
    r.name = Text(r, PILL_SIZE, C.text)
    r.name:SetPoint("TOPLEFT", r, "TOPLEFT", NAME_X, -3)
    r.name:SetWidth(ROW_W - NAME_X - 4)
    r.name:SetJustifyH("LEFT")
    -- The mana bar: key 117 x 6, the track inside it.
    local barRim = Solid(r, "BORDER", C.key, 0)
    barRim:SetPoint("TOPLEFT", r, "TOPLEFT", NAME_X, -BAR_Y)
    barRim:SetSize(BAR_W, 6)
    local track = Solid(r, "BORDER", C.track, 1)
    track:SetPoint("TOPLEFT", barRim, "TOPLEFT", 1, -1)
    track:SetPoint("BOTTOMRIGHT", barRim, "BOTTOMRIGHT", -1, 1)
    r.barRim, r.track = barRim, track
end

-- A pill's even width from its plain word (12, 10 of room), the design's measure where the client gives none yet.
local function PillWidth(fs, word)
    local w = UI.TextWidth(fs)
    if not (w and w > 0) then w = #word * 8.5 end
    return 2 * math.ceil((w + PILL_PAD) / 2)
end

-- A pill for a status tag (DEAD, OFFLINE, FAR): 16 high, the tone's line 1 all round, ink inside, the word 12 in the
-- tone's text.
local function Pill(parent, tone)
    local p = CreateFrame("Frame", nil, parent)
    p:SetHeight(PILL_H)
    p.edge = Solid(p, "BACKGROUND", tone.line, 0)
    p.edge:SetAllPoints(p)
    local fill = Solid(p, "BACKGROUND", C.ink, 1)
    fill:SetPoint("TOPLEFT", p, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -1, 1)
    p.text = Text(p, PILL_SIZE, tone.text, "")
    UI.Shadow(p.text, true)
    p.text:SetPoint("CENTER", p, "CENTER", 0, UI.FigureDrop(PILL_SIZE))
    function p.SetPill(word)
        local t = TAG_TONE[word] or SIG.miss
        UI.Paint(p.edge, t.line)
        UI.Tint(p.text, t.text)
        p.text:SetText(word)
        p.w = PillWidth(p.text, word)
        p:SetWidth(p.w)
        return p.w
    end
    return p
end

local function Row(i)
    if rows[i] then return rows[i] end
    if Locked() then return nil end
    local list = PL.list   -- the light's frame for the list (PullLight.lua, Build)
    local r = CreateFrame("Button", nil, list)
    r:SetSize(ROW_W, ROW_H)
    r:SetPoint("TOPLEFT", list, "TOPLEFT", LIST_PAD, -LIST_PAD - (i - 1) * (ROW_H + ROW_GAP))
    DecorateRow(r, 0)
    -- Plain status tag pill (DEAD / OFFLINE).
    local tagPill = Pill(r, SIG.miss)
    tagPill:SetPoint("TOPRIGHT", r, "TOPRIGHT", -3, -2)
    tagPill:Hide()
    r.tagPill = tagPill
    r.tag = tagPill.text
    -- FAR pill: two gates, the game's answers whether the range was checked and whether out of it.
    local far1 = CreateFrame("Frame", nil, r)
    far1:SetAllPoints(r)
    far1:SetAlpha(0)
    local far2 = CreateFrame("Frame", nil, far1)
    far2:SetAllPoints(r)
    far2:SetAlpha(0)
    local farPill = Pill(far2, SIG.amber)
    farPill:SetPoint("TOPRIGHT", r, "TOPRIGHT", -3, -2)
    farPill.SetPill("FAR")
    r.far, r.farPill = farPill.text, farPill
    r.far1, r.far2 = far1, far2
    local bar = CreateFrame("StatusBar", nil, r)
    bar:SetAllPoints(r.track)
    bar:SetStatusBarTexture(BAR_TEX)
    local guard = SIG.guard.line
    bar:SetStatusBarColor(guard[1], guard[2], guard[3], 1)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    r.bar = bar
    r:SetScript("OnClick", function(self) CycleRole(self.member) end)
    r:SetScript("OnEnter", function(self)
        local tip = _G.GameTooltip
        if not tip or not self.member then return end
        tip:SetOwner(self, "ANCHOR_RIGHT")
        ns.UI.TipTitle(tip, self.member.name or "")
        local e = self.member
        local srcMap = {
            role = L.PULL_SRC_ROLE, manual = L.PULL_SRC_MANUAL, talent = L.PULL_SRC_TALENT,
            aura = L.PULL_SRC_AURA, cast = L.PULL_SRC_CAST, castHeal = L.PULL_SRC_CAST, guess = L.PULL_SRC_GUESS,
        }
        local srcText = e.source and srcMap[e.source] or nil
        if srcText and not e.unknown then
            local roleWord = e.role == "healer" and (L.PULL_ROLE_HEALER or "Healer") or (L.PULL_ROLE_DPS or "DPS")
            ns.UI.TipLine(tip, roleWord .. " · " .. srcText)
        end
        ns.UI.TipLine(tip, L.PULL_ROLE_TIP)
        tip:Show()
    end)
    r:SetScript("OnLeave", function() if _G.GameTooltip then _G.GameTooltip:Hide() end end)
    rows[i] = r
    return r
end

local function Paint(r, e)
    r.member = e
    local role = e.unknown and "unknown" or e.role
    UI.Paint(r.glyph, ROLE_COLOR[role] or DIM)
    -- The letter always in the ink: dark on emerald, slate and gold alike.
    r.letter:SetText(role == "healer" and "H" or (role == "unknown" and "?" or "D"))
    if r.icon then
        local path = ClassIconPath(e.class)
        if path then
            r.icon:SetTexture(path)
            r.icon:Show()
            if r.iconBg then r.iconBg:Show() end
        else
            r.icon:SetTexture(nil)
            r.icon:Hide()
            if r.iconBg then r.iconBg:Hide() end
        end
    end
    r.name:SetText(e.name or "?")
    -- The class colour, lighter where it falls under 4.5 : 1 on the row (the shaman's blue).
    local c = ClassColor(e.class)
    if ns.CardHeadColor then c = ns.CardHeadColor(c) end
    r.name:SetTextColor(c[1], c[2], c[3])
end

-- The members the list shows: healers, then whoever has no role yet, then DPS-specced hybrids while no healer
-- is known (so a leveling off-spec healer is still one click away), then whoever was set by hand.
local listedBuf = {}
local function Listed()
    local out = listedBuf
    for i = #out, 1, -1 do out[i] = nil end
    for _, e in ipairs(members) do if e.role == "healer" then out[#out + 1] = e end end
    for _, e in ipairs(members) do if e.unknown then out[#out + 1] = e end end
    if PL.needRoles then
        for _, e in ipairs(members) do if e.inferredDps and not e.set then out[#out + 1] = e end end
    end
    for _, e in ipairs(members) do if e.set and e.role ~= "healer" then out[#out + 1] = e end end
    return out
end

local listed = {}
-- The name runs to the row's end, or to the tag's start where there is one (plain words of the addon's own): the
-- widest pill that may stand there (its own, or FAR, whose gates the game holds).
local function NameWidth(r, tagged)
    local t = tagged == true
    local room = 0
    if t then
        room = math.max(r.farPill and r.farPill.w or 0, (r.tagPill and r.tagPill:IsShown() and r.tagPill.w) or 0) + PILL_GAP
    end
    if r._nameRoom == room then return end
    r._nameRoom = room
    r.name:SetWidth(ROW_W - NAME_X - 4 - room)
end

local function Bar(r, on)
    local b = on == true
    if r._barOn == b then return end
    r._barOn = b
    if r.barRim then r.barRim:SetShown(b) end
    r.track:SetShown(b)
    r.bar:SetShown(b)
end

local function SetTag(r, text)
    text = text or ""
    if r._tagText == text then return end
    r._tagText = text
    if text ~= "" then
        r.tagPill.SetPill(text)
        r.tagPill:Show()
    else
        r.tag:SetText("")
        r.tagPill:Hide()
    end
end

local function UpdateRows(sample)
    if not (PL.list and PL.list:IsShown()) then return end
    local range = Db().pullRange ~= false
    for i, r in ipairs(rows) do
        local e = listed[i]
        if e and r:IsShown() then
            if sample then
                SetTag(r, "")
                r.far1:SetAlpha(0)
                NameWidth(r, false)
                Bar(r, true)
                pcall(r.bar.SetMinMaxValues, r.bar, 0, 1)
                pcall(r.bar.SetValue, r.bar, e.sample or 0.7)
            else
                SetTag(r, e.why and TAGS[e.why] or "")
                -- FAR only where it turns the light: a healer, the setting on, nothing worse to say.
                local okR, inRange, checked = false, nil, nil
                if range and e.role == "healer" and not e.self and not e.why and Present(e.unit) then
                    if PL.RangeOf then
                        okR, inRange, checked = PL.RangeOf(e.unit)
                    else
                        okR, inRange, checked = Call(_G.UnitInRange, e.unit)
                    end
                end
                if okR then
                    r._farOff = false
                    GateBool(r.far1, checked, 1, 0)
                    GateBool(r.far2, inRange, 0, 1)
                elseif not r._farOff then
                    r.far1:SetAlpha(0)
                    r._farOff = true
                end
                NameWidth(r, e.why ~= nil or okR)
                if Usable(e.unit) then
                    Bar(r, true)
                    local okM, max = Call(_G.UnitPowerMax, e.unit, MANA)
                    local okV, value = Call(_G.UnitPower, e.unit, MANA)
                    if not (okM and okV and pcall(r.bar.SetMinMaxValues, r.bar, 0, max) and pcall(r.bar.SetValue, r.bar, value)) then
                        r.bar:SetMinMaxValues(0, 1)
                        r.bar:SetValue(0)
                    end
                else
                    -- No mana to show (a form, dead, away): no bar rather than an empty one.
                    Bar(r, false)
                end
            end
        end
    end
end

-- The options page's and the unlocked light's sample (no group): plain values, nothing of a fight in them.
local SAMPLE = { { role = "healer", sample = 0.72, class = "PRIEST" },
    { name = "?", role = "dps", unknown = true, sample = 0.45, class = "DRUID" } }

-- Builds one static preview row using the exact same row chrome as the live list (PullLightPage.lua).
local function BuildSampleRow(panel, top, entry)
    local r = CreateFrame("Frame", nil, panel)
    r:SetSize(ROW_W, ROW_H)
    r:SetPoint("TOPLEFT", panel, "TOPLEFT", LIST_PAD, -top)
    DecorateRow(r, 3)
    local preview = {
        name = entry.unknown and "?" or (L.PULL_ROLE_HEALER or "Healer"),
        role = entry.role, unknown = entry.unknown, class = entry.class,
    }
    Paint(r, preview)
    local fill = r:CreateTexture(nil, "ARTWORK", nil, 1)
    fill:SetTexture(BAR_TEX)
    local guard = SIG.guard.line
    fill:SetVertexColor(guard[1], guard[2], guard[3], 1)
    fill:SetPoint("TOPLEFT", r.track, "TOPLEFT", 0, 0)
    -- Whole units of the track's 115.
    fill:SetSize(math.floor((BAR_W - 2) * entry.sample + 0.5), 4)
    return r
end

local function FillList(sample)
    local list = PL.list
    local wantList = PL.Style() == "list" or (PL.flyout == true and not sample and not Locked())
    if sample and SAMPLE[1] then SAMPLE[1].name = L.PULL_ROLE_HEALER or "Healer" end
    local source = sample and SAMPLE or Listed()
    for i = 1, #listed do listed[i] = nil end
    for i = 1, math.min(#source, LIST_ROWS) do
        if wantList then
            local r = Row(i)
            if r then
                listed[#listed + 1] = source[i]
                Paint(r, source[i])
            end
        end
    end
    for i, r in ipairs(rows) do r:SetShown(wantList and listed[i] ~= nil) end
    local h = math.max(1, #listed) * (ROW_H + ROW_GAP) - ROW_GAP + 2 * LIST_PAD
    list.height = h
    list:SetHeight(h)
    list:SetShown(wantList and #listed > 0)
end

-- For the light (PullLight.lua: Rebuild, the tick) and the options page's sample (PullLightPage.lua).
PL.FillList, PL.UpdateRows, PL.BuildSampleRow = FillList, UpdateRows, BuildSampleRow
sh.SAMPLE, sh.ClassIconPath = SAMPLE, ClassIconPath
sh.LIST_ICON, sh.BADGE, sh.NAME_X, sh.BAR_TEX = LIST_ICON, BADGE, NAME_X, BAR_TEX
