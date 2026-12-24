-- PullLightPage.lua: the pull light's options page (PullLight.lua): ALL CLASSES → Pull light, its sidebar mark and
-- the sample of the three states, the list and the card.
--
-- Split off from PullLight.lua: that file's main chunk is near Lua 5.1's limit of 200 locals,
-- one more and the addon would not load. The light, its list (PullLightList.lua) and its card (PullLightCard.lua)
-- hand over what the page draws with through ns.PullLight (PL.share). Loaded after them: the page is registered
-- where it always was, after everything else of the light.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
local PL = ns.PullLight
if not (S and PL and PL.share) then return end
local L = ns.L
local m = PL.module
local sh = PL.share
local Db, Solid, Box = sh.Db, sh.Solid, sh.Box
local Face, FaceSize, CardFace, Style, BigRaid = PL.Face, PL.FaceSize, PL.CardFace, PL.Style, PL.BigRaid
local ORDER, STATE_COLOR, SAMPLE, ROASTS, german = sh.ORDER, sh.STATE_COLOR, sh.SAMPLE, PL.ROASTS, sh.german
local PAD, LAMP, GAP, LIST_GAP, LIST_PAD = sh.PAD, sh.LAMP, sh.GAP, sh.LIST_GAP, sh.LIST_PAD
local ROW_W, ROW_H, ROW_GAP = sh.ROW_W, sh.ROW_H, sh.ROW_GAP
local CARD_W, CARD_H = sh.CARD_W, sh.CARD_H
local DISC = sh.SHAPES .. "circle"
local UI = ns.UI

-- ---------------------------------------------------------------------------------------------
-- The options page: ALL CLASSES → Pull light. Few rows, sound defaults.
-- ---------------------------------------------------------------------------------------------
-- The sidebar's mark: a small light, the green lamp lit (Options.lua asks for it by drawIcon). The
-- box and the three dots on whole units at any size the sidebar asks (the lamps' gaps spread as whole units, the rest
-- at the foot), colours from the tokens.
local function DrawIcon(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    local w = math.floor(size * 0.56)
    local x = math.floor((size - w) / 2)
    Box(f, x, 0, w, size)
    local lamp = math.max(3, math.floor(size / 5))
    local gap = math.floor((size - 2 - 3 * lamp) / 4)
    local left = x + math.floor((w - lamp) / 2)
    for i, s in ipairs(ORDER) do
        local dot = f:CreateTexture(nil, "ARTWORK")
        dot:SetTexture(DISC)
        local k = s == "green" and 1 or 0.85
        local c = STATE_COLOR[s]
        dot:SetVertexColor(c[1] * k, c[2] * k, c[3] * k, 1)
        dot:SetSize(lamp, lamp)
        dot:SetPoint("TOPLEFT", f, "TOPLEFT", left, -(1 + gap * i + lamp * (i - 1)))
    end
    return f
end
PL.DrawIcon = DrawIcon

local function Off() return Db().pullLight == "off" end
local STRICT_HINT = {
    healer = { relaxed = "PULL_STRICT_HINT_RELAXED_H", normal = "PULL_STRICT_HINT_NORMAL_H", strict = "PULL_STRICT_HINT_STRICT_H" },
    dps = { relaxed = "PULL_STRICT_HINT_RELAXED", normal = "PULL_STRICT_HINT_NORMAL", strict = "PULL_STRICT_HINT_STRICT" },
}

S.Page({
    key = "pull", group = "all", name = L.PAGE_PULL, module = m, order = 20, drawIcon = DrawIcon,
    build = function(page, kit)
        local L2 = kit.L
        local function StrictHint()
            if BigRaid() then return L2[STRICT_HINT.healer.relaxed] end
            local map = PL.UseDps() and STRICT_HINT.dps or STRICT_HINT.healer
            return L2[map[Db().pullStrict] or map.normal]
        end
        -- The sections' icons: a lantern, a mana potion, a red ticket.
        kit.Heading(page, L2.PULL_SEC_LIGHT, "INV_Misc_Lantern_01")
        -- Changing the role while editing a disabled module must never turn it on.
        local _, setMode = kit.Bind("pullLight")
        kit.SegmentRow(page, "pullLight", L2.PULL_MODE, L2.PULL_MODE_TIP, 252,
            { { "auto", L2.PULL_MODE_AUTO }, { "always", L2.PULL_MODE_ALWAYS } }, false, L2.PULL_MODE_HINT, nil,
            function() return Off() and Db().pullResume or Db().pullLight end,
            function(v)
                if Off() then ns.SetOption("pullResume", v) else setMode(v) end
            end)
        kit.SegmentRow(page, "pullStyle", L2.PULL_STYLE, L2.PULL_STYLE_TIP, 300,
            { { "list", L2.PULL_STYLE_LIST }, { "light", L2.PULL_STYLE_LIGHT }, { "dot", L2.PULL_STYLE_DOT } }).dimBy = Off
        kit.SegmentRow(page, "pullCombat", L2.PULL_COMBAT, L2.PULL_COMBAT_TIP, 252,
            { { "show", L2.PULL_COMBAT_SHOW }, { "dim", L2.PULL_COMBAT_DIM }, { "hide", L2.PULL_COMBAT_HIDE } }).dimBy = Off
        kit.Heading(page, L2.PULL_SEC_GROUP, "INV_Potion_76")
        local strict = kit.SegmentRow(page, "pullStrict", L2.PULL_STRICT, L2.PULL_STRICT_TIP, 252,
            { { "relaxed", L2.PULL_STRICT_RELAXED }, { "normal", L2.PULL_STRICT_NORMAL }, { "strict", L2.PULL_STRICT_STRICT } },
            false, StrictHint())
        -- The hint names the levels of the choice made (asked again on every change, as the dimming is).
        strict.dimBy = function()
            if strict.hint then strict.hint:SetText(StrictHint()) end
            return Off()
        end
        kit.ToggleRow(page, "pullDps", L2.PULL_DPS, L2.PULL_DPS_TIP).dimBy = Off
        kit.ToggleRow(page, "pullRange", L2.PULL_RANGE, L2.PULL_RANGE_TIP).dimBy = Off
        kit.Heading(page, L2.PULL_SEC_RED, "INV_Misc_Ticket_Darkmoon_01")
        local roast = kit.ToggleRow(page, "pullRoast", L2.PULL_ROAST, L2.PULL_ROAST_TIP, L2.PULL_ROAST_HINT)
        -- The speed camera's flash over the whole screen, its own switch (some players cannot take a flash).
        local flash = kit.ToggleRow(page, "pullFlash", L2.PULL_FLASH or "Screen flash", L2.PULL_FLASH_TIP)
        flash.dimBy = Off
        kit.ToggleRow(page, "pullHorn", L2.V1_HORN, L2.V1_HORN_TIP, L2.V1_HORN_HINT).dimBy = Off
        roast.dimBy = Off
        -- Try it: every case of the card once, one after the other.
        if kit.Button then
            local try = kit.Button(roast, L2.PULL_TRY or "Test", 116, false, function() PL.Demo() end, L2.PULL_TRY_TIP)
            ns.UI.Action(try, "eye")
            roast.sideButton = try
        end
    end,
    sample = function(parent)
        -- The three states side by side, the list beside them where the style has one, and the card; from plain
        -- values, nothing of a fight in them. Made anew as the style changes (the window asks Refresh), sized by the
        -- light's own size.
        local f = CreateFrame("Frame", nil, parent)
        f:SetSize(1, 1)
        -- Cache each style+roast variant by key so toggling options reuses frames instead of leaking new ones.
        local builtByKey, shownKey = {}, nil
        function f.Refresh()
            local style = Style()
            local roast = Db().pullRoast ~= false
            local key = style .. (roast and "+card" or "")
            local alpha = Db().pullLight == "off" and 0.4 or 1
            local cached = builtByKey[key]
            if cached then
                if shownKey and shownKey ~= key and builtByKey[shownKey] then builtByKey[shownKey].frame:Hide() end
                cached.frame:SetAlpha(alpha)
                cached.frame:Show()
                f:SetSize(cached.w, cached.h)
                shownKey = key
                return
            end
            if shownKey and builtByKey[shownKey] then builtByKey[shownKey].frame:Hide() end
            local box = CreateFrame("Frame", nil, f)
            box:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
            local w, h = FaceSize(style)
            local x, height = 0, h
            if style == "dot" and roast then
                -- Stack the three compact dots on the left, beside the card at ~0.83x instead of shrinking vertically.
                local dotGap = 5
                for i, state in ipairs({ "green", "yellow", "red" }) do
                    local face = Face(box, state, style)
                    face:SetPoint("TOPLEFT", box, "TOPLEFT", 0, -((i - 1) * (h + dotGap)))
                end
                x = w
                height = 3 * h + 2 * dotGap
            else
                local faceGap = style == "list" and 6 or 8
                for i, state in ipairs({ "green", "yellow", "red" }) do
                    local face = Face(box, state, style)
                    face:SetPoint("TOPLEFT", box, "TOPLEFT", x, 0)
                    x = x + w + (i < 3 and faceGap or 0)
                end
            end
            if style == "list" then
                local panel = CreateFrame("Frame", nil, box)
                panel:SetPoint("TOPLEFT", box, "TOPLEFT", x + LIST_GAP, 0)
                local rowsH = #SAMPLE * (ROW_H + ROW_GAP) - ROW_GAP + 2 * LIST_PAD
                panel:SetSize(ROW_W + 2 * LIST_PAD, rowsH)
                -- The live list's material (PullLight.lua, Build): key, ink 0.94, the rule, the guard's link.
                UI.Slab(panel, { alpha = 0.94, rule = true, sheen = true })
                local listLink = Solid(panel, "BORDER", UI.SIGNAL.guard.line, 2)
                listLink:SetPoint("RIGHT", panel, "TOPLEFT", 0, -(PAD + LAMP * 1.5 + GAP))
                listLink:SetSize(LIST_GAP, 2)
                for n, e in ipairs(SAMPLE) do
                    local top = LIST_PAD + (n - 1) * (ROW_H + ROW_GAP)
                    PL.BuildSampleRow(panel, top, e)
                end
                x = x + LIST_GAP + ROW_W + 2 * LIST_PAD
                height = math.max(height, rowsH)
            end
            if roast then
                -- Place the RAN A RED card beside the lights (vertically centered) so the preview fills the wide stage
                -- and stays large and legible instead of shrinking to half height.
                local cardGap = 14
                local card = CardFace(box)
                card.main:SetText(ROASTS.dead[1][german and 2 or 1])
                card.sub:SetText(L.PULL_WHY_DEAD:format(L.PULL_ROLE_HEALER))
                -- As wide as the real card would stand with this text (PullLightCard.lua).
                local cardW = PL.FitCards and PL.FitCards(nil, { card }) or CARD_W
                card:SetFoot(0.62)
                local totalH = math.max(height, CARD_H)
                card:SetPoint("TOPLEFT", box, "TOPLEFT", x + cardGap, -math.floor((totalH - CARD_H) / 2))
                x = x + cardGap + cardW
                height = totalH
            end
            box:SetSize(x, height)
            f:SetSize(x, height)
            box:SetAlpha(alpha)
            builtByKey[key] = { frame = box, w = x, h = height }
            shownKey = key
        end
        f.Refresh()
        function f.Scale() return tonumber(Db().pullScale) or 1 end
        return f
    end,
})
