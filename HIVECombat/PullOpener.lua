-- PullOpener.lua: Pre-Cast Timer for all 9 classes in WoW Forever (Interface 16001).
--
-- Invisible during normal play; wakes only out of combat when a pull timer runs
-- via Blizzard's /countdown (START_PLAYER_COUNTDOWN), DBM (D5/D4 PT), or BigWigs (Pull).
-- Reads your spec's live cast time (including Haste & talents via C_Spell.GetSpellInfo, plain OOC),
-- adds projectile flight time where applicable, and cues the moment to press your pre-cast
-- ("in 1.4 s" -> gold "Now") so your opener lands right on 0.0 s without ninja-pulling.
-- Disappears immediately when you start casting the opener or enter combat (reads no secret values).
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L

local PO = {}
ns.PullOpener = PO

-- The transparent anchor reserves room for long localized names and a double-digit timer.
-- Only the content grows, once per opener. No movement as the tenths tick down.
local C = {
    W = 304, MIN_W = 252, H = 28, ICON = 26, TEXT_X = 38, CLOCK_W = 62, GAP = 11,
    TICK = 0.05,
    PRE_LEAD = 0.15,   -- allow 150 ms for human reaction
    END_HOLD = 1.2,    -- keep the cue visible briefly around 0.0 s if not cast yet
}

S.Text({
    PO_ANCHOR = { "Pre-Cast", "Pre-Cast" },
    PO_SEC = { "Pre-Cast", "Pre-Cast" },
    PO_ENABLE_TIP = {
        "Counts down to the moment you start casting. Works with /countdown, DBM and BigWigs.",
        "Zählt runter, bis du loszaubern musst. Geht mit /countdown, DBM und BigWigs.",
    },
    PO_BUSY = {
        "A pull timer is running. Try again after it.",
        "Gerade läuft ein Pull-Timer. Probier es danach noch mal.",
    },
    PO_COMBAT = { "Not in combat. Try again after the fight.", "Geht nicht im Kampf. Probier es danach noch mal." },
    PO_SND_SEC = { "Pre-Cast", "Pre-Cast" },
    PO_SND = { "Cast Now", "Jetzt zaubern" },
    PO_SND_TIP = { "The moment you start casting.", "In dem Moment, in dem du loszauberst." },
    PO_PULL = { "Pull %s", "Pull %s" },
    PO_CAST_IN = { "in %s", "in %s" },
    PO_NOW = { "Now", "Jetzt" },
    -- Only while the client's spell names are unavailable.
    PO_PYROBLAST = { "Pyroblast", "Pyroschlag" },
    PO_ARCANE_BLAST = { "Arcane Blast", "Arkanschlag" },
    PO_FROSTBOLT = { "Frostbolt", "Frostblitz" },
    PO_FIREBALL = { "Fireball", "Feuerball" },
    PO_WRATH = { "Wrath", "Zorn" },
    PO_STARFIRE = { "Starfire", "Sternenfeuer" },
    PO_MIND_BLAST = { "Mind Blast", "Gedankenschlag" },
    PO_IMMOLATE = { "Immolate", "Feuerbrand" },
    PO_SHADOW_BOLT = { "Shadow Bolt", "Schattenblitz" },
    PO_LIGHTNING_BOLT = { "Lightning Bolt", "Blitzschlag" },
    PO_AIMED_SHOT = { "Aimed Shot", "Gezielter Schuss" },
    PO_SNIPER_SHOT = { "Sniper Shot", "Scharfschützenschuss" },
})

-- PullOpener resolves spells on demand out of combat via S.Rank(key) so S.Refresh pays zero extra calls.

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    START_PLAYER_COUNTDOWN = true,
    CANCEL_PLAYER_COUNTDOWN = true,
    CHAT_MSG_ADDON = true,
    UNIT_SPELLCAST_START = true,
    UNIT_SPELLCAST_SUCCEEDED = true,
}

local m = S.Module({
    key = "pullOpener",
    classes = nil,
    defaults = {
        pullOpener = false,
        sndPullOpener = "none",
    },
    events = EVENTS,
})
PO.module = m
S.Want(EVENTS)

local function Db() return ns.db or {} end
local function OpenerOn() return Db().pullOpener == true and not ns.WarningsOnly() end
local function Class() return S.class or (ns.PlayerClass and ns.PlayerClass()) or nil end
---@secret-guard v accessible
local function Num(v) return Plain(v) and type(v) == "number" end
local function Short(tenths)
    return ("%d%s%d s"):format(math.floor(tenths / 10), L.NUMBER_DOT or ".", tenths % 10)
end

local function HighestKnown(key)
    local list = S.RANKS and S.RANKS[key]
    if type(list) == "table" and ns.PlayerKnows then
        for i = #list, 1, -1 do
            if ns.PlayerKnows(list[i]) == true then return list[i] end
        end
    end
    if S.Knows and S.Knows(key) == true then return S.Rank(key) end
    return nil
end

local function Knows(key)
    return HighestKnown(key) ~= nil
end

local function SpellCastSeconds(key, fallback)
    local id = HighestKnown(key) or S.Rank(key)
    local api = _G.C_Spell and _G.C_Spell.GetSpellInfo
    if id and type(api) == "function" then
        local ok, info = pcall(api, id)
        if ok and Plain(info) and type(info) == "table" and Num(info.castTime) then
            return info.castTime / 1000
        end
    end
    return fallback
end

local function SpellName(key, fallback)
    local id = HighestKnown(key) or S.Rank(key)
    local name = id and S.SpellName and S.SpellName(id)
    if type(name) == "string" and name ~= "" then return name end
    return fallback
end

local function CastOpener(key, fallbackName, fallbackCast, travel, fallbackIcon)
    local cast = SpellCastSeconds(key, fallbackCast)
    -- Pre-Cast Timer is only for spells with an actual cast time (> 0).
    -- Instants (Holy Shield, Seal of Command, Bloodrage, Stealth, Rejuvenation, PW:S, Riptide, ...) are never shown.
    if not (type(cast) == "number" and cast > 0) then return nil end
    return {
        key = key,
        name = SpellName(key, fallbackName),
        lead = cast + (travel or 0),
        icon = HighestKnown(key) or S.Rank(key) or fallbackIcon,
    }
end

-- Picks the class/spec's cast-time pre-pull opener grounded in WoW Forever raid meta.
-- Returns { key, name, lead (seconds before 0.0), icon } or nil for specs without a cast-time opener.
local function ResolveOpener(class)
    class = class or Class()
    if class == "MAGE" then
        if S.Has("heatingUp") and Knows("pyroblast") then
            return CastOpener("pyroblast", L.PO_PYROBLAST, 3.5, 0.5, 11366)
        elseif S.Has("arcanePower") and Knows("arcaneBlast") then
            return CastOpener("arcaneBlast", L.PO_ARCANE_BLAST, 1.5, 0.1, 400574)
        elseif Knows("frostbolt") then
            return CastOpener("frostbolt", L.PO_FROSTBOLT, 2.5, 0.5, 116)
        elseif Knows("fireball") then
            return CastOpener("fireball", L.PO_FIREBALL, 3.0, 0.5, 133)
        end
        return nil
    elseif class == "DRUID" then
        -- Balance (wowsims/forever PR #1435): with Eclipse, pre-cast Wrath to build 2 Eclipse stacks before Starfire;
        -- fall back to Starfire when Wrath is unknown or only Moonkin Form (without Eclipse) is talented.
        if S.Has("eclipse") then
            if Knows("wrath") then
                local op = CastOpener("wrath", L.PO_WRATH, 1.5, 0.6, 5176)
                if op then return op end
            end
            if Knows("starfire") then
                return CastOpener("starfire", L.PO_STARFIRE, 3.0, 0.2, 2912)
            end
        elseif S.Has("moonkinForm") then
            if Knows("starfire") then
                local op = CastOpener("starfire", L.PO_STARFIRE, 3.0, 0.2, 2912)
                if op then return op end
            end
            if Knows("wrath") then
                return CastOpener("wrath", L.PO_WRATH, 1.5, 0.6, 5176)
            end
        end
        return nil
    elseif class == "PRIEST" then
        if (S.Has("shadowform") or S.Has("improvedMindFlay")) and Knows("mindBlast") then
            return CastOpener("mindBlast", L.PO_MIND_BLAST, 1.5, 0, 8092)
        end
        return nil
    elseif class == "WARLOCK" then
        if S.Has("conflagrate") and Knows("immolate") then
            return CastOpener("immolate", L.PO_IMMOLATE, 1.5, 0.2, 348)
        elseif Knows("shadowBolt") then
            return CastOpener("shadowBolt", L.PO_SHADOW_BOLT, 2.5, 0.5, 686)
        end
        return nil
    elseif class == "SHAMAN" then
        if (S.Has("lightningMastery") or S.Has("elementalFocus")) and Knows("lightningBolt") then
            return CastOpener("lightningBolt", L.PO_LIGHTNING_BOLT, 2.0, 0.5, 403)
        end
        return nil
    elseif class == "HUNTER" then
        -- Marksmanship opens with Sniper Shot, one cast before the pull (wowsims turret.apl.siml; 4 s, 1.60.1.71619).
        if S.Has("sniperShot") and Knows("sniperShot") then
            return CastOpener("sniperShot", L.PO_SNIPER_SHOT, 4.0, 0.4, 1310687)
        end
        -- Survival that stays in melee walks in and casts nothing before the pull (melee.apl.siml).
        local H = ns.Hunter
        if H and H.StaysInMelee and H.StaysInMelee() then return nil end
        if Knows("aimedShot") then
            return CastOpener("aimedShot", L.PO_AIMED_SHOT, 2.0, 0.4, 19434)
        end
        return nil
    end
    -- Paladin, Warrior, Rogue and healer/melee specs have no cast-time pre-pull opener.
    return nil
end
PO.ResolveOpener = ResolveOpener
function PO.Supported(class)
    return ResolveOpener(class) ~= nil
end

local st = {
    active = false,
    startedAt = 0,
    pullAt = 0,
    total = 0,
    opener = nil,
    cued = false,
    source = "none",
    unlocked = false,
    prefixes = false,
    lastOpener = nil,
    lastCueLeft = nil,
}
PO.state = st

-- 0/-22 (12 more clear of the melee cue's pill under it), 0/-34, -44 before.
local anchor = S.Anchor("pullOpener", L.PO_ANCHOR, 0, -22, C.W, C.H)
anchor.module = m
anchor.scaleKey = "bannerScale"
anchor.free = true
anchor.enabled = function() return OpenerOn() and ResolveOpener() ~= nil end
PO.anchor = anchor

local ui = { frame = nil }
PO.ui = ui

local function BuildCardFace(parent)
    local UI = ns.UI
    local color, size, signal = UI.COLOR, UI.TYPE, UI.SIGNAL
    local face = CreateFrame("Frame", nil, parent)
    face:SetSize(C.MIN_W, C.H)
    face:SetPoint("CENTER", parent, "CENTER", 0, 0)
    local box = UI.Fill(face, "BACKGROUND", color.key)
    box:SetSize(C.ICON + 2, C.ICON + 2)
    box:SetPoint("LEFT", face, "LEFT", 0, 0)
    local icon = face:CreateTexture(nil, "ARTWORK")
    icon:SetSize(C.ICON, C.ICON)
    icon:SetPoint("CENTER", box, "CENTER", 0, 0)
    local crop = UI.BANNER.CROP
    icon:SetTexCoord(crop, 1 - crop, crop, 1 - crop)
    UI.Unsnap(icon)

    local function Label(tint, align)
        local text = face:CreateFontString(nil, "OVERLAY")
        text:SetWordWrap(false)
        text:SetJustifyH(align)
        text:SetJustifyV("TOP")
        UI.Tint(text, tint)
        UI.Shadow(text, true)
        return text
    end
    local title, status, clock = Label(color.text, "LEFT"), Label(color.text, "RIGHT"), Label(signal.wait.text, "LEFT")
    local right = C.CLOCK_W + C.GAP
    clock:SetPoint("TOPLEFT", face, "TOPRIGHT", -C.CLOCK_W, -5)
    status:SetPoint("TOPRIGHT", face, "TOPRIGHT", -right, -1)
    title:SetPoint("TOPLEFT", face, "TOPLEFT", C.TEXT_X, -3)
    -- Only the name may shorten. The cue and pull clock always have their own space.
    title:SetPoint("TOPRIGHT", status, "TOPLEFT", -7, -2)

    local track = UI.Fill(face, "BORDER", color.raised)
    track:SetPoint("BOTTOMLEFT", face, "BOTTOMLEFT", C.TEXT_X, 2)
    track:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", -right, 2)
    track:SetHeight(2)
    local key = UI.Fill(face, "BACKGROUND", color.key, 0.75)
    key:SetPoint("TOPLEFT", track, "TOPLEFT", -1, 1)
    key:SetPoint("BOTTOMRIGHT", track, "BOTTOMRIGHT", 1, -1)
    local bar = UI.Fill(face, "ARTWORK", signal.wait.text)
    bar:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", 0, 0)
    bar:SetHeight(2)
    bar:Hide()

    local card = { banner = face, title = title, status = status, clock = clock, icon = icon, track = track, bar = bar }
    function card:Progress(share)
        self.share = math.max(0, math.min(1, share))
        local width = math.floor(self.share * (self.width - C.TEXT_X - right) + 0.5)
        if self.pixels == width then return end
        self.pixels = width
        if width > 0 then bar:SetWidth(width) end
        bar:SetShown(width > 0)
    end
    function card:Layout()
        -- Reserve the whole cue for this countdown, including the waiting phase.
        local need = C.TEXT_X + UI.TextWidth(title) + 7 + (self.long and 70 or 56) + right
        self.width = math.max(C.MIN_W, math.min(C.W, math.ceil(need / 2) * 2))
        face:SetWidth(self.width)
        if self.share then self:Progress(self.share) end
    end
    function card:Fonts()
        local path = ns.FontPath(Db().font)
        ns.SetFont(title, size.TIME, "OUTLINE", path, true)
        ns.SetFont(status, size.STATUS, "OUTLINE", path, true)
        ns.SetFont(clock, size.LABEL, "OUTLINE", path, true)
        if self._head then self:Layout() end
    end
    card:Fonts()
    function card:Paint(opener, pullLeft, total, go)
        if self.go ~= go then
            self.go = go
            if go then status:SetText(L.PO_NOW); self._castTenth = nil end
            UI.Tint(status, go and signal.now.text or color.text)
            UI.Paint(bar, go and signal.now.line or signal.wait.text)
        end
        if self._iconKey ~= opener.icon then
            local tex = S.SpellTexture(opener.icon)
            icon:SetTexture(tex)
            box:SetShown(tex ~= nil)
            self._iconKey = tex and opener.icon or nil
        end
        local headText, long = opener.name or L.PO_ANCHOR, total >= 10
        if self._head ~= headText or self.long ~= long then
            title:SetText(headText)
            self._head, self.long = headText, long
            self:Layout()
        end
        local pullTenth = math.floor(math.max(0, pullLeft) * 10 + 0.5)
        if self._pullTenth ~= pullTenth then
            clock:SetText(L.PO_PULL:format(Short(pullTenth)))
            self._pullTenth = pullTenth
        end
        local lead = opener.lead or 1.5
        local castIn = pullLeft - lead
        if go then
            self:Progress(lead > 0 and pullLeft / lead or 0)
        else
            local castTenth = math.floor(math.max(0, castIn) * 10 + 0.5)
            if self._castTenth ~= castTenth then
                status:SetText(L.PO_CAST_IN:format(Short(castTenth)))
                self._castTenth = castTenth
            end
            self:Progress(1 - castIn / math.max(0.1, total - lead))
        end
    end
    return card
end

local function EnsureFrame()
    if ui.frame then return ui.frame end
    local f = S.AnchorFrame(anchor)
    f:SetFrameStrata("MEDIUM")
    ui.card = BuildCardFace(f)
    f:Hide()
    ui.frame = f
    return f
end

local driver = CreateFrame("Frame")
driver:Hide()
local acc = 0

-- The test runs on a menu example, never on this driver's live anchor.
-- Even an incoming countdown while opted out ends the example.
local demo, busyUntil
local examples = setmetatable({}, { __mode = "kv" })
local watching = setmetatable({}, { __mode = "k" })

-- Only the real countdown may give a cast cue. Leave menu layout intact
-- while it is running, and keep the actual timer above our own windows.
local function Front(on)
    -- The phase preview and placement also borrow this anchor. On return
    -- they restore its old strata, even if a real countdown has since begun.
    local strata = on and "DIALOG" or "MEDIUM"
    if ui.frame and ui.frame:GetFrameStrata() ~= strata then ui.frame:SetFrameStrata(strata) end
end

function PO.StopTest()
    if not demo then return end
    local sample = demo
    demo = nil
    sample:SetScript("OnUpdate", nil)
    sample:Rest()
end

function PO.TestUnavailable()
    if S.inCombat or S.Locked() then return L.PO_COMBAT end
    if st.active or (busyUntil and busyUntil > ns.Now()) then return L.PO_BUSY end
    if not ResolveOpener() then return L.V1_NO_SPELL end
end

local function Stop(why)
    if why ~= "off" and why ~= "optOff" and why ~= "cast" and why ~= "noCastOpener" then busyUntil = nil end
    if st.active then
        for banner in pairs(examples) do banner:Show() end
        Front(false)
    end
    st.active = false
    st.cued = false
    st.opener = nil
    driver:Hide()
    if ui.frame then ui.frame:Hide() end
    if why then S.Note(m, "stop:" .. why) end
end
PO.Stop = Stop

local function Tick()
    if st.unlocked and not st.active and not S.inCombat and OpenerOn() then
        local op = ResolveOpener()
        if not op then
            if ui.frame then ui.frame:Hide() end
            return
        end
        EnsureFrame()
        ui.card:Paint(op, op.lead + 2, math.max(6, op.lead + 3), false)
        ui.frame:Show()
        return
    end
    if not st.active or S.inCombat or not OpenerOn() then
        if st.active then Stop(S.inCombat and "combat" or "off") end
        if ui.frame then ui.frame:Hide() end
        return
    end
    local now = ns.Now()
    local pullLeft = st.pullAt - now
    if pullLeft < -C.END_HOLD then
        Stop("done")
        return
    end
    local op = st.opener or ResolveOpener()
    if not op then Stop("noCastOpener"); return end
    local margin = (op.lead and op.lead > 0) and C.PRE_LEAD or 0
    local go = pullLeft <= ((op.lead or 0) + margin)
    if go and not st.cued then
        st.cued = true
        st.lastOpener = op.key
        st.lastCueLeft = math.max(0, pullLeft)
        S.Sound("sndPullOpener")
        S.Note(m, "go:" .. tostring(op.key))
    end
    EnsureFrame()
    local menu, intro = _G.HIVECombatWindow, _G.HIVECombatIntro
    Front((menu and menu:IsShown()) or (intro and intro:IsShown()) or false)
    ui.card:Paint(op, math.max(0, pullLeft), st.total, go)
    if not ui.frame:IsShown() then ui.frame:Show() end
end

driver:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (tonumber(elapsed) or 0)
    if acc < C.TICK then return end
    acc = 0
    Tick()
end)
PO.driver = driver

local function Start(seconds, source)
    local secs = tonumber(seconds)
    PO.StopTest()
    busyUntil = secs and secs > 0 and secs <= 60 and (ns.Now() + secs) or nil
    if not OpenerOn() or S.inCombat then return false end
    if not secs or secs <= 0 or secs > 60 then Stop("cancel"); return false end
    local op = ResolveOpener()
    if not op then Stop("noCastOpener"); return false end
    local now = ns.Now()
    st.unlocked = false
    st.active = true
    for banner in pairs(examples) do banner:Hide() end
    st.startedAt = now
    st.pullAt = now + secs
    st.total = secs
    st.opener = op
    st.cued = false
    st.source = source or "countdown"
    acc = 0
    S.Note(m, ("start %s %.0fs %s"):format(st.source, secs, tostring(st.opener.key)))
    Tick()
    driver:Show()
    return true
end
PO.Start = Start

function PO.Test(seconds, example)
    local reason = PO.TestUnavailable()
    if reason or not example then return false, reason end
    local op = ResolveOpener()
    if not op then return false, L.V1_NO_SPELL end
    PO.StopTest()
    demo = example
    local duration = tonumber(seconds) or 6
    local finish, elapsed = ns.Now() + duration, 0
    example:SetAlpha(1)
    example.card:Paint(op, duration, duration, false)
    example:SetScript("OnUpdate", function(self, dt)
        elapsed = elapsed + dt
        if elapsed < C.TICK then return end
        elapsed = 0
        local left = finish - ns.Now()
        if left <= 0 or S.inCombat or S.Locked() or st.active then PO.StopTest(); return end
        self.card:Paint(op, left, duration, left <= op.lead + C.PRE_LEAD)
    end)
    return true
end

anchor.OnUnlock = function(on)
    if on then PO.StopTest() end
    st.unlocked = on == true and not st.active
    Tick()
end

function PO.RefreshFonts()
    if S.Locked() then return end
    if ui.card then ui.card:Fonts() end
    for _, card in pairs(examples) do card:Fonts() end
end

local function WatchingPreview()
    for frame in pairs(watching) do
        if frame:IsVisible() then return true end
    end
    return false
end
local function OpenerWanted(class)
    if not OpenerOn() and not WatchingPreview() then return false end
    local cls = class or Class()
    if st.openerClass ~= cls then st.hasOpener, st.openerClass = nil, cls end
    if st.hasOpener == nil then st.hasOpener = ResolveOpener(cls) ~= nil end
    return st.hasOpener == true
end
function m.WantsEvent(_, event, class)
    if event == "CHAT_MSG_ADDON" then return OpenerWanted(class) end
    if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_SUCCEEDED" then
        return st.active == true or OpenerWanted(class)
    end
    return true
end
local function RegisterPrefixes()
    if st.prefixes or S.inCombat or S.Locked() or not OpenerWanted() then return end
    local reg = _G.C_ChatInfo and _G.C_ChatInfo.RegisterAddonMessagePrefix
    if type(reg) ~= "function" then return end
    pcall(reg, "D5")
    pcall(reg, "D4")
    pcall(reg, "BigWigs")
    st.prefixes = true
end

-- When opted out, listen for DBM/BigWigs only while a matching menu preview
-- is visible. A real countdown blocks the test, but Start still gates the HUD and sound.
local function WatchPreview(sample, visible)
    if watching[sample] == (visible or nil) then return end
    watching[sample] = visible or nil
    if OpenerOn() then return end
    if S.inCombat or S.Locked() then S.registerPending = true; return end
    st.hasOpener = nil
    RegisterPrefixes()
    S.RegisterWanted()
end

local function ParseAddonPull(prefix, msg)
    if not (Plain(prefix) and Plain(msg) and type(prefix) == "string" and type(msg) == "string") then return nil end
    if prefix == "D5" or prefix == "D4" then
        local secs = msg:match("^PT\t(%d+%.?%d*)") or msg:match("\tPT\t(%d+%.?%d*)")
        if secs then return tonumber(secs), "dbm" end
    elseif prefix == "BigWigs" then
        local secs = msg:match("^T:Pull (%d+%.?%d*)") or msg:match("^Pull (%d+%.?%d*)")
            or msg:match("^P%^Pull%^(%d+%.?%d*)")
        if secs then return tonumber(secs), "bw" end
    end
end
PO.ParseAddonPull = ParseAddonPull

function m.OnEvent(_, event, a1, a2, a3)
    if event == "PLAYER_ENTERING_WORLD" then
        busyUntil = nil
        if st.active then Stop("world") end
        PO.StopTest()
        st.hasOpener = nil
        RegisterPrefixes()
    elseif event == "START_PLAYER_COUNTDOWN" then
        -- Blizzard signature: initiatedBy, timeRemaining, totalTime
        local secs = Num(a2) and a2 or (Num(a1) and a1 or nil)
        if secs then Start(secs, "blizz") end
    elseif event == "CANCEL_PLAYER_COUNTDOWN" then
        busyUntil = nil
        if st.active then Stop("cancelled") end
    elseif event == "CHAT_MSG_ADDON" then
        if S.inCombat or (not st.active and not OpenerWanted()) then return end
        local secs, src = ParseAddonPull(a1, a2)
        if secs ~= nil then
            if secs <= 0 then busyUntil = nil; Stop(src .. ":cancel") else Start(secs, src) end
        end
    elseif event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not st.active then return end
        if Plain(a1) and a1 == "player" and Plain(a3) and type(a3) == "number" then
            if st.opener and S.Is(st.opener.key, a3) then
                Stop("cast")
            end
        end
    end
end

function m.OnCombat(_, entering)
    if entering then PO.StopTest() end
    if entering and st.active then Stop("combat") end
    if not entering then RegisterPrefixes() end
end

function m.OnOptionCombat()
    if not OpenerOn() and (st.active or st.unlocked) then
        st.unlocked = false
        Stop("optOff")
    end
end

function m.OnProfile()
    PO.StopTest()
    PO.RefreshFonts()
    st.hasOpener = nil
    RegisterPrefixes()
    m.OnOptionCombat()
end

function m.State()
    if not OpenerOn() then return false, "option:pullOpener" end
    if not ResolveOpener() then return false, "noCastOpener" end
    return true, nil
end

function m.Check(_, add)
    local op = ResolveOpener()
    add("active=" .. (st.active and "T" or "F"))
    if st.source ~= "none" then add("src=" .. tostring(st.source)) end
    if op then add(("opener=%s(%.1fs)"):format(tostring(op.key), tonumber(op.lead) or 0)) end
    if st.lastOpener then add(("last=%s@%.2fs"):format(tostring(st.lastOpener), tonumber(st.lastCueLeft) or 0)) end
    -- The same diagnostic states as before: hidden, waiting, ready.
    local card = ui.card
    add("ui=" .. ((ui.frame and ui.frame:IsShown() and card) and (card.go and "now" or "guard") or "-"))
end

function PO.Sample(parent, wait)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(C.W, C.H)
    local card = BuildCardFace(f)
    examples[card.banner] = card
    card.banner:SetShown(not st.active)
    function f:Rest()
        local op = rawget(self, "exampleOp")
        if not op then return end
        card:Paint(op, op.lead + (wait and 2 or 0), math.max(6, op.lead + 3), not wait)
    end
    function f.Refresh()
        if demo == f then return end
        local op = ResolveOpener()
        f.exampleOp = op
        f:SetShown(op ~= nil)
        f:Rest()
    end
    f:SetScript("OnShow", function(self) if wait then WatchPreview(self, true) end end)
    f:SetScript("OnHide", function(self)
        if demo == self then PO.StopTest() end
        if wait then WatchPreview(self, false) end
    end)
    function f.Scale() return ns.BannerScale() end
    function f.Extent() return 0, 0, 0, 0 end
    f.Refresh()
    if wait and f:IsVisible() then WatchPreview(f, true) end
    f.card = card
    return f
end

-- The reserved space for the menu and the placement handle.
function PO.Size()
    return C.W, C.H
end

return PO
