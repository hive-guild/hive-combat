-- A visual receiver for UnitCreatureType's numeric result. The game owns the
-- status bar value and its fill position. Neither is queried by addon code.
local _, ns = ...
local Display = {}
ns.CreatureDisplay = Display
local SLOTS = 16 -- supported tracking types are 1–7; higher values select empty space
local stats = { views = 0, draws = 0, fails = 0, lastErr = nil }

function Display.Create(parent, kinds, build)
    local function construct()
        local viewport = CreateFrame("Frame", nil, parent)
        viewport:Hide()
        viewport:SetClipsChildren(true)
        viewport:EnableMouse(false)
        local bar = CreateFrame("StatusBar", nil, viewport)
        bar:SetMinMaxValues(0, SLOTS)
        bar:SetReverseFill(true)
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        bar:SetAlpha(0)
        bar:EnableMouse(false)
        bar:SetPoint("TOPRIGHT", viewport, "TOPRIGHT")
        local fill = bar:GetStatusBarTexture() -- texture handle, before setting any target value
        if not fill or type(bar.SetValue) ~= "function" then return end
        local cells, cellList = {}, {}
        for i = 1, #kinds do
            local kind = kinds[i]
            local cell = CreateFrame("Frame", nil, viewport)
            cell:EnableMouse(false)
            cell:SetPoint("TOPLEFT", viewport, "TOPLEFT")
            cell:Hide()
            cells[kind] = cell
            cellList[i] = { kind = kind, cell = cell }
            build(cell, kind)
        end
        return { frame = viewport, bar = bar, fill = fill, cells = cells, cellList = cellList, detached = true }
    end
    local ok, view = pcall(construct)
    if ok then
        if view then stats.views = stats.views + 1 end
        return view
    end
    stats.fails = stats.fails + 1
    stats.lastErr = (ns.ErrorText and ns.ErrorText(view) or tostring(view)):sub(1, 36)
    if ns.NoteError then ns.NoteError("creature", view) end
end

-- Detach cells from the status bar's secret fill back onto the public viewport
-- before moving, scaling or restyling (avoids secret-rect layout corruption).
local function Detach(view)
    if not (view and view.cellList and view.frame) or view.detached then return end
    local list = view.cellList
    for i = 1, #list do
        local cell = list[i].cell
        cell:ClearAllPoints()
        cell:SetPoint("TOPLEFT", view.frame, "TOPLEFT")
    end
    view.detached = true
end

function Display.Detach(view)
    if view and not view.detached then pcall(Detach, view) end
end

function Display.Hide(view)
    if view then
        if not view.fed and not view.frame:IsShown() then return end
        view.frame:Hide()
        view.fed = false
        if not view.detached then pcall(Detach, view) end
    end
end

local function Draw(view, value, w, h, revision, prepare)
    local resized = view.w ~= w or view.h ~= h
    local needsSize = resized or not view.fed
    -- Callers that pass prepare restyle cells from public state (active tracking, cooldown sweeps)
    -- and therefore always run the full Detach -> prepare -> SetValue -> re-anchor sequence.
    if not resized and view.fed and view.revision == revision and not prepare then return end
    -- Restyle cells while anchored to the public viewport, then show and feed
    -- the native reverse-fill status bar before restoring fill-relative offsets.
    local list = view.cellList
    local alreadyDetached = view.detached == true
    for i = 1, #list do
        local entry = list[i]
        local cell = entry.cell
        if not alreadyDetached then
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", view.frame, "TOPLEFT")
        end
        if needsSize then cell:SetSize(w, h) end
        if prepare then prepare(cell, entry.kind) end
    end
    if needsSize then
        view.frame:SetSize(w, h)
        view.bar:ClearAllPoints()
        view.bar:SetSize(w * SLOTS, h)
        view.bar:SetPoint("TOPRIGHT", view.frame, "TOPRIGHT")
        view.w, view.h = w, h
    end
    view.frame:Show()
    view.bar:SetValue(value)
    for i = 1, #list do
        local entry = list[i]
        local cell = entry.cell
        cell:ClearAllPoints()
        cell:SetPoint("TOPLEFT", view.fill, "TOPLEFT", (entry.kind - 1) * w, 0)
    end
    view.fed, view.revision, view.detached = true, revision, false
end

function Display.Draw(view, value, w, h, revision, prepare)
    local ok, err = pcall(Draw, view, value, w, h, revision, prepare)
    if ok then
        stats.draws = stats.draws + 1
    else
        stats.fails = stats.fails + 1
        stats.lastErr = (ns.ErrorText and ns.ErrorText(err) or tostring(err)):sub(1, 36)
        Display.Hide(view)
        if ns.NoteError then ns.NoteError("creature", err) end
    end
    return ok
end

function Display.CheckLines()
    return {
        ("views=%d draws=%d fails=%d%s"):format(stats.views, stats.draws, stats.fails,
            stats.lastErr and (" err=" .. stats.lastErr) or ""),
    }
end
