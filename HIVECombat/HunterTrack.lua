-- HunterTrack.lua: dungeon & raid Improved Tracking hotkey support for WoW Forever (Interface 16001).
--
-- Outside instances UnitCreatureType("target") is readable and Hunter.lua switches tracking directly
-- on a single keypress. Inside dungeons and raids UnitCreatureType("target") is a Secret Value even
-- before the pull. This module keeps the SAME keybind (HIVECOMBAT_TRACK) useful in instances without
-- ever reading, comparing or leaking a secret value:
--
--   1. Verified boss shortcut: when ENCOUNTER_START delivers a plain encounterID from Forever's
--      unambiguous boss catalog (244 encounters, verified against Forever build 1.60.1.71346) AND
--      TargetIsBoss() confirms UnitIsUnit("target", "bossN") == true plainly, one keypress switches
--      directly to that boss's creature type. Clears on ENCOUNTER_END, zone change or reload.
--   2. Dungeon trash — Picker mode (default, db.hunterTrackDungeon == "picker"):
--      Pressing HIVECOMBAT_TRACK toggles a compact, fixed-order 7-icon tracking bar right at the cursor
--      (Beasts, Dragonkin, Demons, Elementals, Giants, Undead, Humanoids). The 7 buttons sit at static,
--      non-secret positions and call C_Minimap.SetTracking(idx, true) on click.
--      A non-interactive StatusBar(0..16) fed directly with the raw secret creature-type ID positions a
--      clipped highlight window (SetClipsChildren(true), EnableMouse(false)) over the exact matching
--      slot 1..7 (IDs 0 and 8..16 fall outside the 7 slots — no false glow on Critters/Mechanicals).
--      Inside that clipped window sit 7 static gold frames anchored to slots 1..7, each shown only when
--      that tracking spell is learned and NOT already active. Lua never reads the secret type.
--   3. Dungeon trash — Cycle mode (optional, db.hunterTrackDungeon == "cycle"):
--      Each press switches to the next learned, inactive tracking spell, prioritizing the creature types
--      known for the current Forever instance (GetInstanceInfo), and refreshes the native target icon so
--      the player immediately sees it vanish once the right tracking is active.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
local H = ns.Hunter
if not (S and H and H.TrackAPI) then return end
local Plain, L = ns.Plain, ns.L

local DT = {}
H.TrackDungeon = DT
ns.HunterTrack = DT
local api = H.TrackAPI

-- Unambiguous Forever boss encounterID -> CreatureType ID (1..7).
-- Extracted from Forever 1.60.1.71346 DungeonEncounter & Dungeon Journal data (244 encounters, 0 type conflicts).
-- Phase-1 raids The Barrow Deeps (map 3052) and Hyjal Summit (map 2981) still have encrypted/unpopulated
-- DungeonEncounter & Creature rows in public 1.60.1.71346 DB2; never guess unverified IDs or types (Picker +
-- ALL_ORDER cycle handle both raids until unencrypted boss data is published).
-- CreatureType IDs: 1=Beast, 2=Dragonkin, 3=Demon, 4=Elemental, 5=Giant, 6=Undead, 7=Humanoid.
local BOSS_ENCOUNTERS = {
    [227] = 7, [228] = 4, [229] = 7, [231] = 7, [232] = 4, [233] = 7, [234] = 7, [235] = 5,
    [236] = 7, [237] = 7, [238] = 7, [239] = 4, [240] = 7, [241] = 7, [242] = 7, [244] = 5,
    [267] = 7, [268] = 7, [269] = 7, [270] = 1, [271] = 7, [272] = 7, [273] = 1, [274] = 1,
    [275] = 2, [343] = 3, [344] = 4, [345] = 7, [346] = 3, [347] = 6, [348] = 6, [349] = 3,
    [350] = 4, [361] = 7, [362] = 7, [363] = 7, [364] = 7, [365] = 7, [366] = 7, [367] = 7,
    [368] = 7, [422] = 4, [424] = 3, [425] = 7, [426] = 5, [427] = 7, [428] = 1, [429] = 4,
    [444] = 7, [446] = 7, [447] = 7, [448] = 7, [449] = 6, [450] = 7, [472] = 6, [473] = 6,
    [474] = 6, [475] = 7, [476] = 7, [477] = 7, [478] = 3, [479] = 6, [480] = 6, [481] = 7,
    [482] = 6, [483] = 6, [484] = 6, [486] = 2, [487] = 2, [488] = 7, [490] = 2, [491] = 2,
    [493] = 2, [547] = 7, [549] = 5, [551] = 4, [552] = 7, [553] = 7, [554] = 5, [585] = 7,
    [586] = 7, [587] = 1, [588] = 7, [589] = 1, [590] = 7, [591] = 4, [592] = 7, [593] = 7,
    [595] = 7, [596] = 6, [597] = 7, [598] = 6, [599] = 7, [600] = 7, [1084] = 2, [2732] = 7,
    [2733] = 7, [2734] = 7, [2735] = 7, [2741] = 7, [2742] = 7, [2743] = 7, [2744] = 7, [2745] = 7,
    [2746] = 7, [2747] = 7, [2748] = 7, [2749] = 7, [2750] = 6, [2751] = 6, [2752] = 7, [2753] = 1,
    [2754] = 7, [2755] = 7, [2756] = 7, [2757] = 7, [2758] = 7, [2759] = 7, [2760] = 7, [2761] = 1,
    [2762] = 7, [2763] = 7, [2764] = 7, [2765] = 1, [2766] = 7, [2768] = 7, [2769] = 4, [2773] = 7,
    [2774] = 7, [2775] = 7, [2776] = 7, [2777] = 1, [2778] = 7, [2779] = 6, [2780] = 6, [2781] = 7,
    [2782] = 6, [2783] = 7, [2784] = 6, [2785] = 6, [2789] = 7, [2790] = 7, [2792] = 3, [2793] = 3,
    [2794] = 6, [2795] = 6, [2796] = 7, [2797] = 6, [2798] = 6, [2799] = 6, [2800] = 6, [2801] = 7,
    [2802] = 7, [2803] = 7, [2804] = 6, [2805] = 6, [2806] = 6, [2807] = 6, [2808] = 6, [2809] = 6,
    [2810] = 6, [2811] = 6, [2812] = 6, [2813] = 6, [2814] = 7, [2911] = 7, [2912] = 1, [2913] = 7,
    [2914] = 7, [2915] = 7, [2916] = 1, [3055] = 7, [3062] = 4, [3063] = 7, [3068] = 1, [3069] = 2,
    [3070] = 7, [3298] = 4, [3299] = 3, [3300] = 3, [3301] = 4, [3302] = 4, [3303] = 4, [3310] = 7,
    [3311] = 7, [3312] = 4, [3315] = 1, [3316] = 3, [3322] = 6, [3323] = 1, [3327] = 1, [3334] = 3,
    [3336] = 4, [3353] = 1, [3354] = 6, [3355] = 6, [3357] = 6, [3403] = 7, [3408] = 6, [3409] = 2,
    [3410] = 7, [3411] = 6, [3412] = 6, [3415] = 7, [3418] = 7, [3449] = 7, [3450] = 7, [3451] = 7,
    [3452] = 7, [3453] = 7, [3474] = 6, [3475] = 7, [3476] = 7, [3479] = 7, [3480] = 1, [3481] = 1,
    [3482] = 4, [3493] = 6, [3494] = 4, [3495] = 4, [3496] = 7, [3498] = 1, [3499] = 1, [3500] = 1,
    [3501] = 1, [3502] = 5, [3503] = 1, [3504] = 1, [3505] = 1, [3507] = 1, [3511] = 4, [3582] = 7,
    [3584] = 2, [3585] = 2, [3586] = 2, [3587] = 2, [3588] = 2, [3589] = 7, [3597] = 1, [3600] = 1,
    [3644] = 4, [3676] = 7, [3759] = 7, [3761] = 7,
}
DT.BOSS_ENCOUNTERS = BOSS_ENCOUNTERS

-- Forever instanceID -> ordered creature types for cycle priority (most frequent first).
local INSTANCE_TYPES = {
    [33] = { 7, 6, 1, 3 },         -- Shadowfang Keep
    [34] = { 7 },                   -- The Stockade
    [36] = { 7 },                   -- The Deadmines
    [43] = { 7, 1, 2, 4 },         -- Wailing Caverns
    [47] = { 7, 1 },               -- Razorfen Kraul
    [48] = { 7, 1, 4 },            -- Blackfathom Deeps
    [70] = { 7, 5, 4 },            -- Uldaman
    [90] = { 7, 4 },               -- Gnomeregan
    [109] = { 2, 7, 1, 6 },        -- Sunken Temple
    [129] = { 6, 7 },              -- Razorfen Downs
    [189] = { 6, 7 },              -- Scarlet Monastery
    [209] = { 7, 6 },              -- Zul'Farrak
    [229] = { 7, 1, 2, 3, 4 },     -- Blackrock Spire (LBRS/UBRS)
    [230] = { 7, 4, 5, 1, 3, 6 },  -- Blackrock Depths
    [249] = { 2 },                 -- Onyxia's Lair
    [289] = { 6, 7 },              -- Scholomance
    [329] = { 6, 7, 3 },           -- Stratholme
    [349] = { 4, 7, 1, 3, 5 },     -- Maraudon
    [389] = { 7 },                 -- Ragefire Chasm
    [429] = { 7, 3, 6, 4 },        -- Dire Maul
    [2959] = { 4, 3, 7 },          -- Dalaran
    [2970] = { 7, 4, 6 },          -- Drowned City
    [2974] = { 1, 3, 4, 6 },       -- Blackmaw Hold
    [2994] = { 7, 2 },             -- Alcaz Prison
    [2998] = { 1, 4 },             -- Excavation Site
    [2999] = { 6, 1 },             -- Ruins of Lordaeron
    [3001] = { 1, 5 },             -- Shaper's Terrace
    [3039] = { 7 },                -- Kroldok
    [3065] = { 4, 6, 7 },          -- Hall of Thanes
}
DT.INSTANCE_TYPES = INSTANCE_TYPES

local ALL_ORDER = { 7, 6, 1, 3, 4, 2, 5 }   -- Humanoid, Undead, Beast, Demon, Elemental, Dragonkin, Giant
local SLOTS = 16                             -- 1..7 are valid creature types; 0 and 8..16 fall outside.
local CELL_W, CELL_H, PAD = 32, 32, 6
local BAR_W = 7 * CELL_W + 2 * PAD
local BAR_H = CELL_H + 2 * PAD + 14          -- extra 14 px header strip
local HEAD_SIZE = 12                         -- No text under 12

-- tokens (UI.COLOR / UI.SIGNAL), with this file's values where UI.lua is missing until the game restarts:
-- the material of a banner (key line, obsidian, the rule's hairline), the active tracking in "run", the target's
-- type in "now", a slot not learned drained and darkened as a waiting field.
local UIK = ns.UI or {}
local COLOR = UIK.COLOR or {}
local INK = S.INK   -- UI.COLOR.ink and .dim, their fallback in Specs.lua
local RULE = COLOR.rule or { 0.153, 0.180, 0.224 }
local DIM = S.DIM
local MUTED = COLOR.muted or { 0.455, 0.494, 0.557 }
local GOLD = UIK.SIGNAL and UIK.SIGNAL.now.line or { 1.000, 0.812, 0.329 }
local GREEN = UIK.SIGNAL and UIK.SIGNAL.run.line or { 0.227, 0.816, 0.471 }
local INK_ALPHA = UIK.INK_ALPHA and UIK.INK_ALPHA.banner or 0.94
local WAIT_SHADE = S.TILE and S.TILE.WAIT_SHADE or 0.56

local st = {
    encounterID = nil,
    encounterKind = nil,
    instanceID = nil,
    cycleIdx = 0,
    picker = nil,
    last = "idle",
}
DT.state = st

local function ReadInstance()
    local get = _G.GetInstanceInfo
    if type(get) ~= "function" then st.instanceID = nil; return nil end
    local ok, _, _, _, _, _, _, _, id = pcall(get)
    if ok and Plain(id) and type(id) == "number" and id > 0 then
        st.instanceID = id
        return id
    end
    st.instanceID = nil
    return nil
end

function DT.OnEncounterStart(encounterID)
    if Plain(encounterID) and type(encounterID) == "number" then
        st.encounterID = encounterID
        st.encounterKind = BOSS_ENCOUNTERS[encounterID]
        st.last = st.encounterKind and ("enc:" .. encounterID .. "->" .. st.encounterKind) or ("enc:" .. encounterID .. ":unknown")
    else
        st.encounterID, st.encounterKind = nil, nil
        st.last = "enc:secret"
    end
end

function DT.OnEncounterEnd()
    st.encounterID, st.encounterKind = nil, nil
end

function DT.OnZone()
    st.encounterID, st.encounterKind = nil, nil
    st.cycleIdx = 0
    ReadInstance()
    if st.picker and st.picker:IsShown() then st.picker:Hide() end
end

-- Boss 1-press shortcut: only when ENCOUNTER_START gave a verified boss type AND TargetIsBoss() is plainly true.
-- Never guesses on adds, multi-boss unknowns, or pre-pull targets.
function DT.BossKind()
    if not st.encounterKind then return nil end
    if api.TargetBossUnit and api.TargetBossUnit() == true then
        return st.encounterKind
    end
    return nil
end

-- Ordered list of learned tracking creature-type IDs, prioritizing the current Forever instance when known.
local function CycleCandidates()
    local inst = ReadInstance()
    local order = (inst and INSTANCE_TYPES[inst]) or ALL_ORDER
    local list, seen = {}, {}
    local active, indexByKey = api.Tracking()
    if not active then return nil end
    for _, kind in ipairs(order) do
        local c = api.CREATURE[kind]
        if c and indexByKey and indexByKey[c.key] then
            list[#list + 1] = kind
            seen[kind] = true
        end
    end
    -- Append every remaining learned tracking type once after the instance priorities so off-priority
    -- mobs (e.g. hounds in Scarlet Monastery) always stay reachable in Cycle mode.
    for _, kind in ipairs(ALL_ORDER) do
        local c = api.CREATURE[kind]
        if not seen[kind] and c and indexByKey and indexByKey[c.key] then
            list[#list + 1] = kind
            seen[kind] = true
        end
    end
    return list, active
end
DT.CycleCandidates = CycleCandidates

-- Cycle mode: switches to the next learned, inactive candidate and refreshes the native target icon.
function DT.Cycle()
    local list, active = CycleCandidates()
    if not (list and #list > 0) then
        st.last = "cycle:none"
        return false
    end
    local n = #list
    for step = 1, n do
        local idx = ((st.cycleIdx + step - 1) % n) + 1
        local kind = list[idx]
        local c = api.CREATURE[kind]
        local isOn = false
        for id in pairs(active) do if S.Is(c.key, id) then isOn = true; break end end
        if not isOn then
            st.cycleIdx = idx
            local ok = api.ApplyTracking(c.key, kind, "cycle")
            if ok then
                st.last = "cycle->" .. kind
                api.RefreshNative()
            end
            return ok
        end
    end
    st.last = "cycle:already"
    return false
end

-- ---------------------------------------------------------------------------------------------
-- Fixed 7-slot Tracking Bar with native client-driven StatusBar(0..16) highlight.
-- Built once (out of combat when first shown, or pre-built OOC on login/profile so opening it
-- in combat never creates frames!). All 7 buttons are static non-secret frames.
-- ---------------------------------------------------------------------------------------------
local function Border4(f, color, layer, sub)
    local edges = {}
    for i = 1, 4 do
        local t = f:CreateTexture(nil, layer or "BORDER", nil, sub or 0)
        t:SetColorTexture(color[1], color[2], color[3], 1)
        edges[i] = t
    end
    edges[1]:SetPoint("TOPLEFT"); edges[1]:SetPoint("TOPRIGHT"); edges[1]:SetHeight(2)
    edges[2]:SetPoint("BOTTOMLEFT"); edges[2]:SetPoint("BOTTOMRIGHT"); edges[2]:SetHeight(2)
    edges[3]:SetPoint("TOPLEFT"); edges[3]:SetPoint("BOTTOMLEFT"); edges[3]:SetWidth(2)
    edges[4]:SetPoint("TOPRIGHT"); edges[4]:SetPoint("BOTTOMRIGHT"); edges[4]:SetWidth(2)
    return edges
end

local function BuildPicker()
    if st.picker then return st.picker end
    if S.Locked() then return nil end
    local f = CreateFrame("Frame", "HIVECombatTrackPicker", UIParent)
    f:SetSize(BAR_W, BAR_H)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:Hide()
    -- The material: the key line all round, obsidian inside, the rule's hairline along the top (no gold
    -- rim: gold says "now", which the bar is not).
    if UIK.Slab then
        f.slab = UIK.Slab(f, { alpha = INK_ALPHA, rule = true })
    else
        local key = f:CreateTexture(nil, "BACKGROUND")
        key:SetColorTexture(0, 0, 0, 1)
        key:SetAllPoints()
        local bg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
        bg:SetColorTexture(INK[1], INK[2], INK[3], INK_ALPHA)
        bg:SetPoint("TOPLEFT", 1, -1); bg:SetPoint("BOTTOMRIGHT", -1, 1)
        local rule = f:CreateTexture(nil, "BACKGROUND", nil, 2)
        rule:SetColorTexture(RULE[1], RULE[2], RULE[3], 1)
        rule:SetPoint("TOPLEFT", 1, -1); rule:SetPoint("TOPRIGHT", -1, -1); rule:SetHeight(1)
    end

    local head = f:CreateFontString(nil, "OVERLAY")
    ns.SetFont(head, HEAD_SIZE, "")
    head:SetTextColor(DIM[1], DIM[2], DIM[3])
    head:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -4)
    head:SetText(L.HUNTER_PICKER_HEAD or "TRACKING")
    f.head = head

    local hint = f:CreateFontString(nil, "OVERLAY")
    ns.SetFont(hint, HEAD_SIZE, "")
    hint:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
    hint:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -4)
    hint:SetText(L.HUNTER_PICKER_CLOSE or "Right-click")
    f.hint = hint

    -- Container for the 7 static buttons in fixed creature-type ID order 1..7.
    local strip = CreateFrame("Frame", nil, f)
    strip:SetSize(7 * CELL_W, CELL_H)
    strip:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", PAD, PAD)
    f.strip = strip

    f.slots = {}
    for id = 1, 7 do
        local c = api.CREATURE[id]
        local b = CreateFrame("Button", nil, strip)
        b:SetSize(CELL_W, CELL_H)
        b:SetPoint("TOPLEFT", strip, "TOPLEFT", (id - 1) * CELL_W, 0)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        local icon = b:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
        icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.icon = icon
        local activeRim = Border4(b, GREEN, "OVERLAY", 1)
        for _, e in ipairs(activeRim) do e:Hide() end
        b.activeRim = activeRim
        local hover = b:CreateTexture(nil, "OVERLAY", nil, 2)
        hover:SetColorTexture(1, 1, 1, 0.16)
        hover:SetPoint("TOPLEFT", icon); hover:SetPoint("BOTTOMRIGHT", icon)
        hover:Hide()
        b.hover = hover
        b.kind, b.key = id, c.key
        b:SetScript("OnEnter", function(self)
            self.hover:Show()
            if GameTooltip then
                local name = S.SpellName(S.Rank(self.key) or S.RANKS[self.key][1]) or c.word
                GameTooltip:SetOwner(self, "ANCHOR_TOP", 0, 4)
                ns.TipTitle(GameTooltip, name)
                GameTooltip:Show()
            end
        end)
        b:SetScript("OnLeave", function(self)
            self.hover:Hide()
            if GameTooltip then GameTooltip:Hide() end
        end)
        b:SetScript("OnClick", function(self, btn)
            if btn == "RightButton" then f:Hide(); return end
            api.ApplyTracking(self.key, self.kind, "picker")
            f:Hide()
        end)
        f.slots[id] = b
    end

    -- Native client-driven highlight: StatusBar(0..16) positions a clipped 1-cell window H right over
    -- slot `id` (1..7). Values 0 or 8..16 move H completely outside the 7-slot strip (zero false glow!).
    -- Inside H sit 7 static gold frames anchored to slots 1..7; only learned & inactive slots are shown.
    local bar = CreateFrame("StatusBar", nil, strip)
    bar:SetMinMaxValues(0, SLOTS)
    bar:SetReverseFill(false)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetAlpha(0)
    bar:SetSize(SLOTS * CELL_W, CELL_H)
    bar:SetPoint("TOPLEFT", strip, "TOPLEFT", 0, 0)
    bar:EnableMouse(false)
    local fill = bar:GetStatusBarTexture()
    local hlWin = CreateFrame("Frame", nil, strip)
    hlWin:SetSize(CELL_W, CELL_H)
    hlWin:SetClipsChildren(true)
    hlWin:EnableMouse(false)
    hlWin:SetFrameLevel(strip:GetFrameLevel() + 10)
    if fill then hlWin:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0) end
    hlWin:Hide()
    local glows = {}
    for id = 1, 7 do
        local g = CreateFrame("Frame", nil, hlWin)
        g:SetAllPoints(f.slots[id])
        g:EnableMouse(false)
        Border4(g, GOLD, "OVERLAY", 4)
        g:Hide()
        glows[id] = g
    end
    f.bar, f.fill, f.hlWin, f.glows = bar, fill, hlWin, glows

    f:SetScript("OnMouseUp", function(self, btn)
        if btn == "RightButton" then self:Hide() end
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "HIVECombatTrackPicker") end
    st.picker = f
    return f
end
DT.BuildPicker = BuildPicker
DT.Picker = function() return st.picker end

-- Detach hlWin from the secret StatusBar fill back onto the public strip before moving or restyling
-- (matches CreatureDisplay.lua 0.59.1: avoids secret-rect layout corruption across target switches).
local function DetachHighlight(f)
    if not (f and f.hlWin and f.strip) then return end
    f.hlWin:ClearAllPoints()
    f.hlWin:SetPoint("TOPLEFT", f.strip, "TOPLEFT", 0, 0)
end

-- Refreshes icons, active rims and native highlight on the picker (combat-safe: no frame creation).
function DT.RefreshPicker(rawKind)
    local f = st.picker
    if not f then return false end
    DetachHighlight(f)
    local active, indexByKey = api.Tracking()
    for id = 1, 7 do
        local b = f.slots[id]
        local key = b.key
        local knows = S.Knows(key) == true or (indexByKey ~= nil and indexByKey[key] ~= nil)
        local isOn = false
        if active then
            for spell in pairs(active) do if S.Is(key, spell) then isOn = true; break end end
        end
        local tex
        if C_Spell and C_Spell.GetSpellTexture then
            local ok, got = pcall(C_Spell.GetSpellTexture, S.RANKS[key][1])
            if ok and Plain(got) and got then tex = got end
        end
        if tex then b.icon:SetTexture(tex) end
        -- Not learned: drained and darkened, opaque.
        local shade = knows and 1 or WAIT_SHADE
        b.icon:SetDesaturated(not knows)
        b.icon:SetVertexColor(shade, shade, shade)
        b.icon:SetAlpha(1)
        for _, e in ipairs(b.activeRim) do e:SetShown(isOn) end
        f.glows[id]:SetShown(knows and not isOn)
    end
    if rawKind ~= nil and f.fill and type(f.bar.SetValue) == "function" then
        local ok = pcall(f.bar.SetValue, f.bar, rawKind)
        if ok then
            f.hlWin:ClearAllPoints()
            f.hlWin:SetPoint("TOPRIGHT", f.fill, "TOPRIGHT", 0, 0)
            f.hlWin:Show()
        else
            f.hlWin:Hide()
        end
    else
        f.hlWin:Hide()
    end
    return true
end

local function PlaceAtCursor(f)
    DetachHighlight(f)
    f:ClearAllPoints()
    local get = _G.GetCursorPosition
    local scale = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    if type(get) == "function" and type(scale) == "number" and scale > 0 then
        local ok, cx, cy = pcall(get)
        if ok and Plain(cx) and Plain(cy) and type(cx) == "number" and type(cy) == "number" then
            f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx / scale, cy / scale + 28)
            return
        end
    end
    f:SetPoint("CENTER", UIParent, "CENTER", 0, -40)
end

function DT.TogglePicker(rawKind)
    local f = st.picker or BuildPicker()
    if not f then
        st.last = "picker:locked"
        return false
    end
    if f:IsShown() then
        DetachHighlight(f)
        f:Hide()
        st.last = "picker:closed"
        return true
    end
    PlaceAtCursor(f)
    f:Show()
    DT.RefreshPicker(rawKind)
    st.last = "picker:open"
    return true
end

function DT.HidePicker()
    if st.picker and st.picker:IsShown() then
        DetachHighlight(st.picker)
        st.picker:Hide()
    end
end

function DT.CheckParts(add)
    local mode = (ns.db and ns.db.hunterTrackDungeon) or "picker"
    local enc = st.encounterID and (tostring(st.encounterID) .. "->" .. tostring(st.encounterKind or "?")) or "none"
    local inst = st.instanceID and tostring(st.instanceID) or "-"
    local learned = 0
    local _, indexByKey = api.Tracking()
    for id = 1, 7 do
        local c = api.CREATURE and api.CREATURE[id]
        local key = c and c.key
        if key and (S.Knows(key) == true or (indexByKey ~= nil and indexByKey[key] ~= nil)) then learned = learned + 1 end
    end
    local apiOk = (_G.C_Minimap and type(_G.C_Minimap.GetTrackingInfo) == "function") and "T" or "F"
    add("trackDungeon mode=" .. tostring(mode) .. " enc=" .. enc .. " inst=" .. inst)
    add("picker=" .. (st.picker and (st.picker:IsShown() and "open" or "ready") or "unbuilt")
        .. " learned=" .. learned .. "/7 api=" .. apiOk .. " last=" .. tostring(st.last):sub(1, 28))
end

return DT
