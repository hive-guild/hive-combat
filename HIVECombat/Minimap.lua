-- The minimap button: HIVE Combat's icon on the minimap's edge, a click
-- opens the settings, a drag moves it along the edge (the angle is saved). The same in the game's
-- AddOns menu (TOC: AddonCompartmentFunc). Built like LibDBIcon's buttons, so that button
-- collectors (EllesmereUI's flyout and the like) take it as one of theirs: `.icon` is the icon.
-- Nothing here is protected: it may be built and shown in a fight too.

local _, ns = ...
local L = ns.L

local ICON = "Interface\\AddOns\\HIVECombat\\Media\\Brand\\icon"
local SHAPES = "Interface\\AddOns\\HIVECombat\\Media\\Shapes\\"
-- Guild Tools' theme from the addon's tokens (UI.COLOR): inset #0b0d11 (plate), edge2 #36404d (ring),
-- accent #f02d4b (ring under the mouse). UI.lua's values where it did not load (a paused upgrade, Migration.lua).
local COLOR = ns.UI and ns.UI.COLOR or {}
local VOID = COLOR.inset or { 0.043, 0.051, 0.067 }
local EDGE = COLOR.edge2 or { 0.212, 0.251, 0.302 }
local EMBER = COLOR.accent or { 0.941, 0.176, 0.294 }
-- The addon's one set of tip colours (UI.TIP): the title gold, the version and each line's words as a
-- hint (dim), what to do (the click, the drag) in the text's white.
local SET = ns.UI and ns.UI.TIP or {}
local TIP = { title = SET.title or { 1.000, 0.860, 0.450 }, key = SET.text or { 0.933, 0.941, 0.953 },
    line = SET.hint or { 0.686, 0.722, 0.780 } }
local function Hex(c) return ("%02x%02x%02x"):format(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5),
    math.floor(c[3] * 255 + 0.5)) end
-- "Left-click: settings": the action in the key colour, after it the line's own.
local function TipLine(tip, text)
    if type(text) ~= "string" then return end
    local key, rest = text:match("^(.-)(:.*)$")
    if key and key ~= "" then
        tip:AddLine("|cff" .. Hex(TIP.key) .. key .. "|r" .. rest, TIP.line[1], TIP.line[2], TIP.line[3])
    else
        tip:AddLine(text, TIP.line[1], TIP.line[2], TIP.line[3])
    end
end
local M = {}
ns.MinimapButton = M

local button
local placed = "never"   -- the last placing's outcome, for /hc check

local function CoreReady()
    return ns.UI ~= nil and ns.Modules ~= nil and ns.Specs ~= nil
end

local function Open()
    if not CoreReady() and not ns.legacyPresent and ns.Print and L.RESTART_AFTER_UPDATE then
        ns.Print(L.RESTART_AFTER_UPDATE)
    elseif ns.ToggleOptions then
        ns.ToggleOptions()
    end
end

local function OnClick(_, btn)
    if ns.legacyPresent then
        if ns.ShowLegacyNotice then ns.ShowLegacyNotice() end
        return
    end
    if not CoreReady() then
        if ns.Print and L.RESTART_AFTER_UPDATE then ns.Print(L.RESTART_AFTER_UPDATE) end
        return
    end
    if btn == "RightButton" then
        local locked = ns.UI and ns.UI.CombatLocked and ns.UI.CombatLocked()
            or (InCombatLockdown and InCombatLockdown() == true)
        if not ns.unlocked and locked then
            if ns.Print then ns.Print(L.UNLOCK_COMBAT) end
        elseif ns.SetUnlocked and ns.SetUnlocked(not ns.unlocked) ~= false then
            if ns.Print then ns.Print(ns.unlocked and L.MOVE_ON or L.MOVE_OFF) end
        end
        return
    end
    if _G.IsShiftKeyDown and _G.IsShiftKeyDown() and ns.Preview then
        ns.Preview()
        return
    end
    Open()
end

local function Tooltip(owner, anchor, drag)
    local tip = _G.GameTooltip
    if not tip then return end
    tip:SetOwner(owner, anchor or "ANCHOR_LEFT")
    local t, v = TIP.title, TIP.line
    if tip.AddDoubleLine and ns.VERSION then
        tip:AddDoubleLine(ns.TITLE or "HIVE Combat", ns.VERSION, t[1], t[2], t[3], v[1], v[2], v[3])
    else
        tip:AddLine(ns.TITLE or "HIVE Combat", t[1], t[2], t[3])
    end
    if ns.legacyPresent then
        TipLine(tip, L.LEGACY_CLICK)
    else
        TipLine(tip, L.MINIMAP_CLICK)
        TipLine(tip, L.MINIMAP_RIGHT)
        TipLine(tip, L.MINIMAP_SHIFT)
        if drag then TipLine(tip, L.MINIMAP_DRAG) end
    end
    tip:Show()
end

-- The minimap's shapes as LibDBIcon knows them (GetMinimapShape): for each quarter (1 bottom right,
-- 2 bottom left, 3 top right, 4 top left) whether its edge is round there. A shape not named here is
-- square all round, as before.
local SHAPES_ROUND = {
    ["ROUND"] = { true, true, true, true },
    ["SQUARE"] = { false, false, false, false },
    ["CORNER-TOPLEFT"] = { false, false, false, true },
    ["CORNER-TOPRIGHT"] = { false, false, true, false },
    ["CORNER-BOTTOMLEFT"] = { false, true, false, false },
    ["CORNER-BOTTOMRIGHT"] = { true, false, false, false },
    ["SIDE-LEFT"] = { false, true, false, true },
    ["SIDE-RIGHT"] = { true, false, true, false },
    ["SIDE-TOP"] = { false, false, true, true },
    ["SIDE-BOTTOM"] = { true, true, false, false },
    ["TRICORNER-TOPLEFT"] = { false, true, true, true },
    ["TRICORNER-TOPRIGHT"] = { true, false, true, true },
    ["TRICORNER-BOTTOMLEFT"] = { true, true, false, true },
    ["TRICORNER-BOTTOMRIGHT"] = { true, true, true, false },
}

-- True when a button collector (EllesmereUI, MBB, MinimapButtonButton, ...) has adopted our button.
-- Some collectors reparent the button; others (like EllesmereUI's minimap bar) leave GetParent() on
-- Minimap and only re-anchor and shrink it. Never drag or re-place a collected button.
local selfPlaced, wasReparented = false, false
local function OwnedByCollector()
    local map = _G.Minimap
    if not (button and map) then return false end
    if button:GetParent() ~= map then
        wasReparented = true
        return true
    end
    local w, h = button:GetWidth() or 36, button:GetHeight() or 36
    if type(w) == "number" and type(h) == "number" and w > 0 and h > 0 and math.min(w, h) < 30 then
        return true
    end
    -- If a reparenting collector released the button back to Minimap, allow Place() to re-anchor it.
    if wasReparented then return false end
    if selfPlaced and button.GetPoint then
        local ok, pt, relTo = pcall(button.GetPoint, button, 1)
        if ok and pt ~= nil and (relTo ~= map or pt ~= "CENTER") then return true end
    end
    return false
end

-- On the minimap's edge at the saved angle: where the minimap is round there on a circle, else along
-- the square (many UI packs), as LibDBIcon does. Not where a button collector (MinimapButtonButton,
-- MBB, EllesmereUI's flyout and the like) has taken the button into its own frame or bar: it stays there.
local function Place()
    local map = _G.Minimap
    if not (button and map) then return end
    if OwnedByCollector() then placed = "collector"; return end
    local angle = math.rad(tonumber(ns.db and ns.db.minimapAngle) or ns.DEFAULTS.minimapAngle)
    local x, y = math.cos(angle), math.sin(angle)
    local mw, mh = map:GetWidth(), map:GetHeight()
    -- A minimap not laid out yet (or replaced by a UI pack) has no size: placed once it has.
    if type(mw) ~= "number" or type(mh) ~= "number" or mw <= 0 or mh <= 0 then placed = "noSize"; return end
    local w, h = mw / 2 + 5, mh / 2 + 5
    local shape = _G.GetMinimapShape and _G.GetMinimapShape() or "ROUND"
    local quarter = (x < 0 and 2 or 1) + (y > 0 and 2 or 0)
    local round = SHAPES_ROUND[shape]
    if round and round[quarter] then
        x, y = x * w, y * h
    else
        local dw, dh = math.sqrt(2 * w * w) - 10, math.sqrt(2 * h * h) - 10
        x = math.max(-w, math.min(x * dw, w))
        y = math.max(-h, math.min(y * dh, h))
    end
    button:ClearAllPoints()
    button:SetPoint("CENTER", map, "CENTER", x, y)
    selfPlaced, wasReparented = true, false
    placed = shape and tostring(shape):sub(1, 12) or "ok"
end

local function Drag()
    local map = _G.Minimap
    -- In a collector's frame or bar the angle stays as it was (Place leaves the button there).
    if not map or OwnedByCollector() then return end
    local mx, my = map:GetCenter()
    local cx, cy = _G.GetCursorPosition()
    local scale = map:GetEffectiveScale()
    -- A minimap another addon hid or has not laid out has no center: no angle then.
    if not (mx and my and cx and cy and scale and scale > 0) then return end
    ns.db.minimapAngle = math.floor(math.deg(math.atan2(cy / scale - my, cx / scale - mx)) + .5)
    Place()
end

local function Build()
    local map = _G.Minimap
    if not map then return end
    -- Built like HIVE Guild Tools' button: a dark round plate with a thin
    -- ring, the icon big on it, the ring in HIVE-Rot under the mouse. Every texture sits inside the
    -- button (no Blizzard border of fixed size): in a collector's row (EllesmereUI shrinks the
    -- buttons to its box) nothing sticks out, plate and ring go and the icon fills the box like
    -- the other addons' icons.
    button = CreateFrame("Button", "HIVECombatMinimapButton", map)
    button:SetSize(36, 36)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(map:GetFrameLevel() + 8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    local function Shape(layer, name)
        if ns.UI then return ns.UI.Shape(button, layer, ns.UI.SHAPE[name]) end
        local tex = button:CreateTexture(nil, layer)
        if tex:SetTexture(SHAPES .. name) == false then tex:SetColorTexture(0, 0, 0, 0) end
        return tex
    end
    local plate = Shape("BACKGROUND", "circle")
    plate:SetAllPoints()
    plate:SetVertexColor(VOID[1], VOID[2], VOID[3], 0.96)
    button.plate = plate
    local ring = Shape("BORDER", "ring")
    ring:SetAllPoints()
    ring:SetVertexColor(EDGE[1], EDGE[2], EDGE[3], 1)
    button.ring = ring
    local icon = button:CreateTexture(nil, "ARTWORK")
    button.icon = icon
    local shown
    -- The round button brings its own ground; a collector's square box gets the icon with its own.
    local function Picture(round)
        if shown == round then return end
        shown = round
        if ns.UI and ns.UI.SetBrandIcon then ns.UI.SetBrandIcon(icon, round)
        elseif icon:SetTexture(ICON) == false then icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark") end
    end
    function button:Fit()
        local size = math.min(self:GetWidth() or 0, self:GetHeight() or 0)
        local compact = size < 30
        Picture(not compact)
        -- Whole units: 2 in the round 36, where the picture itself keeps clear of the ring.
        local inset = compact and math.max(1, math.floor(size * 0.06 + 0.5)) or math.floor(size / 18)
        self.plate:SetShown(not compact)
        self.ring:SetShown(not compact)
        self.icon:ClearAllPoints()
        self.icon:SetPoint("TOPLEFT", inset, -inset)
        self.icon:SetPoint("BOTTOMRIGHT", -inset, inset)
    end
    button:SetScript("OnSizeChanged", function(self) self:Fit() end)
    button:Fit()
    -- EllesmereUI lifts every child frame of a clicked flyout button above it, its own box behind
    -- the icon included; the icon then stays dimmed (seen with Guild Tools). Nothing of ours is a
    -- child frame, so after a click every child goes back below the button.
    button:SetScript("PostClick", function(self)
        local level = math.max(0, self:GetFrameLevel() - 1)
        for _, child in ipairs({ self:GetChildren() }) do child:SetFrameLevel(level) end
    end)
    button:SetScript("OnClick", OnClick)
    button:SetScript("OnEnter", function(self)
        self.ring:SetVertexColor(EMBER[1], EMBER[2], EMBER[3], 1)
        -- In a collector's frame or bar dragging does nothing (Drag), so the tip does not offer it.
        Tooltip(self, "ANCHOR_LEFT", not OwnedByCollector())
    end)
    button:SetScript("OnLeave", function(self)
        self.ring:SetVertexColor(EDGE[1], EDGE[2], EDGE[3], 1)
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)
    button:SetScript("OnDragStart", function(self)
        if OwnedByCollector() then return end
        if _G.GameTooltip then _G.GameTooltip:Hide() end
        self:SetScript("OnUpdate", Drag)
    end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    -- Hidden mid-drag (a collector closed) it gets no OnDragStop: the drag ends here.
    button:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    -- Placed again once the minimap has its size (UI packs lay it out late).
    button:SetScript("OnShow", function() Place() end)
    -- ... and whenever the minimap changes its size (a UI pack that lays it out after our start, or
    -- makes it square or larger): else the button stood off the edge, or nowhere, until a /reload.
    if type(map.HookScript) == "function" then pcall(map.HookScript, map, "OnSizeChanged", function() Place() end) end
    Place()
end

-- Shown or hidden as the setting says (ns.db.minimap); built the first time it is wanted.
function M.Refresh()
    if not ns.db then return end
    if not button then
        if not ns.db.minimap then return end
        Build()
        if not button then return end
    end
    button:SetShown(ns.db.minimap == true)
end

function M.Button() return button end

-- /hc check (Events.lua): the setting, whether the button is built and shown, where it hangs (the minimap or a
-- button collector's frame) and how it was last placed (the minimap's shape, "noSize", "collector").
function M.CheckLines()
    local db = ns.db or {}
    local parent = "none"
    if button then
        local p = button:GetParent()
        parent = p == _G.Minimap and "minimap" or (p and "collector" or "none")
    end
    local shown = button and button:IsShown() and "T" or "F"
    return { "setting=" .. (db.minimap == true and "T" or "F") .. " built=" .. (button and "T" or "F") .. " shown=" .. shown
        .. " parent=" .. parent .. " angle=" .. tostring(tonumber(db.minimapAngle) or "?") .. " placed=" .. placed
        .. " compartment=" .. (type(_G.HIVECombat_OnAddonCompartmentClick) == "function" and "T" or "F") }
end

-- The game's AddOns menu (named in the TOC).
function HIVECombat_OnAddonCompartmentClick(_, btn) OnClick(nil, btn) end
function HIVECombat_OnAddonCompartmentEnter(_, owner) Tooltip(owner or _G.UIParent, "ANCHOR_LEFT") end
function HIVECombat_OnAddonCompartmentLeave() if _G.GameTooltip then _G.GameTooltip:Hide() end end
