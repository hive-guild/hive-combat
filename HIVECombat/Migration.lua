-- Migration.lua: coexistence notice only, no settings import.
-- Every functional module returns before allocating frames, timers or handlers in this case.
-- SavedVariables are available at our ADDON_LOADED, never at Lua file evaluation time.
local ADDON, ns = ...
if not ns.legacyPresent then return end

local L = ns.L
local ownLoaded, entered, shown = false, false, false
local POPUP = "HIVECOMBAT_MIGRATION"

local function Fighting()
    return (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player"))
end

local function Notice(force)
    if not ownLoaded or (shown and not force) then return end
    if Fighting() then
        if force and ns.Print and L.LEGACY_REMOVE then ns.Print(L.LEGACY_REMOVE) end
        return
    end
    local message = L.LEGACY_REMOVE
    if not (_G.StaticPopupDialogs and _G.StaticPopup_Show) then return end
    _G.StaticPopupDialogs[POPUP] = {
        text = ns.TITLE .. "\n\n" .. message, button1 = L.LEGACY_OK,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    shown = _G.StaticPopup_Show(POPUP) ~= nil
end

-- Uses the normal deferred start and checked registrations. A refused event is retried
-- out of combat; neither the notice nor DB initialization runs half-started.
local function Loaded()
    ownLoaded = true
    -- While paused no class has registered its options or layout keys. Leave
    -- the native profile intact until all modules can perform the upgrade.
    local db = _G.HIVECombatDB
    if type(db) == "table" and next(db) then ns.db = db else ns.InitDB() end
end
local EVENTS = { "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED" }
local frame, start
local function OnEvent(_, event, addon)
    if not start.live then return end
    if event == "ADDON_LOADED" then
        if addon == ADDON then Loaded() end
        if entered then Notice() end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then
        if event == "PLAYER_ENTERING_WORLD" then entered = true end
        Notice()
    end
end
start = {
    register = function()
        if not frame then
            frame = CreateFrame("Frame")
            frame:SetScript("OnEvent", OnEvent)
        end
        return ns.Listen(frame, EVENTS)
    end,
    loaded = function() Loaded(); if entered then Notice() end end,
    world = function() entered = true; Notice() end,
}
-- Keep legacy aliases with the old runtime while both folders are present. This unique command
-- reopens the instructions without changing its slash table (or printing diagnostics).
-- Set as the file loads: it registers nothing, and no refused start can keep it away.
SLASH_HIVECOMBAT1 = "/hivecombat"
SLASH_HIVECOMBAT2 = "/hc"
ns.ShowLegacyNotice = function() Notice(true) end
SlashCmdList.HIVECOMBAT = function() Notice(true) end
ns.Start(start)
