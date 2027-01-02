-- Warlock.lua: Affliction (Wrack 3-DoT sync + Nightfall), Demonology (Demonic Brand stacks + Searing Pain),
-- and Destruction (Conflagrate + Immolate + Shadowburn) tiles for WoW Forever (Interface 16001).
--
-- Each tile is one card, its head and its picture the spell to press next: WRACK with its time or DOTS, BOLT over it;
-- BRAND (Searing Pain) with the brand's charges, SOUL FIRE over it; CONFLAG, BURN (Shadowburn) or WAIT.
--
-- Grounded in Forever game data (wowsims/forever a73af71451, rechecked at c83d90c):
--   * Affliction: Wrack (1316697, 6 s channel) doubles tick speed of own Corruption (172..25311), Bane of
--     Agony (980..11713) and Siphon Life (18265..18881). Three native HARMFUL|PLAYER missing-DoT tags
--     (COR / BOA / SL) sit side-by-side below the tile — when all three vanish, all 3 DoTs are active for
--     full Wrack value. A target holds one bane of a warlock's (deactivateOtherBanes, agony.go/doom.go): Bane of
--     Doom (603) on it hides BOA too. Nightfall (talent 18094, buff 17941 Shadow Trance, 10 s) overlays BOLT
--     natively once Wrack has finished (the sim's Wrack channel breaks for missing DoTs only, aff_wrack.build.json).
--   * Demonology: Demonic Brand (talent 1293695, enemy debuff 1293696 with charges) drawn natively via
--     HARMFUL|PLAYER AuraContainer + SetApplicationCount on the picture. Only Searing Pain (5676..17923) brands
--     (talents_demonology.go:315-345): it is the picture, with a native NO BRAND tag below the tile. Decimation
--     (talent 440870, buff 440873 on Shadow Bolt / Searing Pain hits at or under 35%) overlays SOUL FIRE natively
--     while Soul Fire (60 s cooldown) can be cast.
--   * Destruction: Conflagrate (1293817..18932, 10 s CD) + Shadowburn (17877..18871, 15 s CD) with native
--     HARMFUL|PLAYER NO IMMOLATE indicator below the tile (Immolate 348..25309). Shadowburn is advised only with
--     Shadow and Flame (426316; at 5/5 it refunds the Soul Shard, talents_destruction.go:192-239). Bane of Havoc
--     mirrors damage dealt to other targets only (bane_of_havoc.go:8-10): no reminder on the current target.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L = ns.Plain, ns.L

local W = {}
ns.Warlock = W


local C = {
    TICK = 0.08,
    CONFLAG_CD = 10,
    SBURN_CD = 15,
    WRACK_DUR = 6.0,
    SOULFIRE_CD = 60,      -- 45 % less for each point of Decimation (440870): 33 s, 6 s
    H = S.CARD.H,
    -- The chips 18 high with their word at 12: with the icon a chip needs 21 + word + 7.
    CHIP_W = 50,
    TAG_W = 92,
    IMMO_W = 100,
    SF_W = 80,
    TAG_H = S.TILE.TAG_H,
}

S.Text({
    WL_PAGE_AFF = { "Affliction", "Gebrechen" },
    WL_PAGE_SUB_AFF = { "Wrack, Nightfall and DoTs", "Wrack, Einbruch der Nacht und DoTs" },
    WL_PAGE_SUB_DEMO = { "Demonic Brand, Soul Fire and your demon", "Demonic Brand, Seelenfeuer und dein Dämon" },
    WL_PAGE_SUB_DESTRO = { "Conflagrate, Shadowburn and Immolate", "Feuersbrunst, Schattenbrand und Feuerbrand" },
    WL_PAGE_DEMO = { "Demonology", "Dämonologie" },
    WL_PAGE_DESTRO = { "Destruction", "Zerstörung" },
    WL_SEC_AFF = { "Class Tile", "Klassenkachel" },
    WL_SEC_DEMO = { "Class Tile", "Klassenkachel" },
    WL_SEC_DESTRO = { "Class Tile", "Klassenkachel" },
    WL_ANCHOR_AFF = { "Affliction Tile", "Gebrechen-Kachel" },
    WL_ANCHOR_DEMO = { "Demonology Tile", "Dämonologie-Kachel" },
    WL_ANCHOR_DESTRO = { "Destruction Tile", "Zerstörungs-Kachel" },
    WL_COR_ANCHOR = { "Corruption", "Verderbnis" },
    WL_BOA_ANCHOR = { "Bane of Agony", "Fluch der Pein" },
    WL_SL_ANCHOR = { "Siphon Life", "Lebensentzug" },
    WL_BRAND_ANCHOR = { "Demonic Brand", "Demonic Brand" },
    WL_IMMO_ANCHOR = { "Immolate", "Feuerbrand" },
    WL_SF_SHADOW_ANCHOR = { "+Shadow", "+Schatten" },
    WL_SF_FIRE_ANCHOR = { "+Fire", "+Feuer" },
    WL_AUTO = { "Auto", "Auto" },
    WL_ON = { "On", "An" },
    WL_OFF = { "Off", "Aus" },
    WL_AFF_TILE = { "Affliction Tile", "Gebrechen-Kachel" },
    WL_AFF_TILE_TIP = {
        "How long Wrack still channels, and BOLT on Nightfall.",
        "Wie lange Wrack noch läuft, und BOLT bei Einbruch der Nacht.",
    },
    WL_AFF_DOTS = { "Missing DoTs", "Fehlende DoTs" },
    WL_AFF_DOTS_TIP = {
        "COR, BOA and SL in combat. Bane of Doom counts as your bane too.",
        "COR, BOA und SL im Kampf. Fluch der Verdammnis zählt auch als dein Fluch.",
    },
    WL_AFF_NF_WRACK = { "Nightfall during Wrack", "Einbruch der Nacht während Wrack" },
    WL_AFF_NF_WRACK_TIP = {
        "Off waits with BOLT until Wrack is done.",
        "Aus wartet mit BOLT, bis Wrack durch ist.",
    },
    WL_DEMO_TILE = { "Demonology Tile", "Dämonologie-Kachel" },
    WL_DEMO_TILE_TIP = {
        "Demonic Brand charges on your target, and SOUL FIRE when Decimation makes it fast and free.",
        "Demonic-Brand-Ladungen am Ziel, und SOUL FIRE, wenn Dezimierung es schnell und gratis macht.",
    },
    WL_DEMO_BRAND = { "Demonic Brand", "Demonic Brand" },
    WL_DEMO_BRAND_TIP = {
        "Timer turns amber in the last 2.5 s to refresh with Searing Pain. NO BRAND when it's missing.",
        "Wird in den letzten 2,5 s orange fürs Erneuern mit Sengender Schmerz. Fehlt es, steht NO BRAND.",
    },
    WL_DEMO_NOPET = { "No Demon", "Kein Dämon" },
    WL_DEMO_NOPET_TIP = {
        "NO PET in combat, and in dungeons and raids. Needs Demonic Brand or Demonic Pact.",
        "NO PET im Kampf und in Dungeons und Raids. Braucht Demonic Brand oder Demonic Pact.",
    },
    WL_DESTRO_TILE = { "Destruction Tile", "Zerstörungs-Kachel" },
    WL_DESTRO_TILE_TIP = {
        "CONFLAG for Conflagrate, BURN for Shadowburn. BURN only comes with Shadow and Flame, because that can refund "
            .. "the shard.",
        "CONFLAG für Feuersbrunst, BURN für Schattenbrand. BURN kommt nur mit Schatten und Flamme, weil du damit den "
            .. "Splitter zurückbekommen kannst.",
    },
    WL_DESTRO_IMMO = { "No Immolate", "Kein Feuerbrand" },
    WL_DESTRO_IMMO_TIP = { "NO IMMOLATE in combat.", "NO IMMOLATE im Kampf." },
    WL_DESTRO_SF = { "Shadow and Flame", "Schatten und Flamme" },
    WL_DESTRO_SF_TIP = {
        "+SHADOW or +FIRE when that buff is down and you can bring it back.",
        "+SHADOW oder +FIRE, wenn der Buff fehlt und du ihn zurückholen kannst.",
    },
})

S.WatchKnown("wrack", "corruption", "baneOfAgony", "siphonLife", "shadowBolt", "searingPain", "soulFire", "conflagrate", "shadowburn", "immolate")
S.Watch("conflagrate", C.CONFLAG_CD)
S.Watch("shadowburn", C.SBURN_CD)
S.Watch("soulFire", C.SOULFIRE_CD)
-- Decimation takes 45 % of it per point (both where the rank was not told); used only where the client gives no answer.
function W.SyncSoulFireBase()
    local rank = S.TalentRank("decimation") or (S.Has("decimation") and 2 or 0)
    S.Watch("soulFire").base = C.SOULFIRE_CD * (1 - 0.45 * rank)
end

local EVENTS = {
    PLAYER_ENTERING_WORLD = true,
    ZONE_CHANGED_NEW_AREA = true,
    LOADING_SCREEN_DISABLED = true,
    PLAYER_MOUNT_DISPLAY_CHANGED = true,
    PLAYER_DEAD = true,
    PLAYER_ALIVE = true,
    PLAYER_UNGHOST = true,
    UNIT_SPELLCAST_SUCCEEDED = true,
    UNIT_SPELLCAST_CHANNEL_START = true,
    UNIT_SPELLCAST_CHANNEL_STOP = true,
    UNIT_SPELLCAST_CHANNEL_UPDATE = true,
    SPELL_UPDATE_COOLDOWN = true,
    PLAYER_TARGET_CHANGED = true,
    UNIT_PET = true,
}

local m = S.Module({
    key = "warlock",
    classes = { WARLOCK = true },
    tile = true,
    hints = true,
    defaults = {
        wlAff = "auto",
        wlAffDots = true,
        wlAffNightfallWrack = false,
        wlDemo = "auto",
        wlDemoBrand = true,
        wlDemoNoPet = true,
        wlDestro = "auto",
        wlDestroImmo = true,
        wlDestroSF = true,
    },
    events = EVENTS,
})
W.module = m
S.Want(EVENTS)

local Db, Num, TF = S.Db, S.Num, S.TF

-- ---------------------------------------------------------------------------------------------
-- /hc check's words (a copy of the report tells why a tile showed or not). Words, counts and
-- settings only: no amount, no name, no protected value; what the game draws in its containers (BOLT, SOUL FIRE,
-- the brand's charges, the chips) is never read back.
-- ---------------------------------------------------------------------------------------------
local SpellWord, Seen, Where = S.CastWord, S.Seen, S.PlaceWord

local journal = S.Journal(m)
local Say, Unsay, Fail = journal.Say, journal.Unsay, journal.Fail

function W.AffOn()
    local v = Db().wlAff
    if v == "on" then return true end
    if v == "off" then return false end
    return S.Has("wrack") or S.Has("nightfall")
end
function W.DemoOn()
    local v = Db().wlDemo
    if v == "on" then return true end
    if v == "off" then return false end
    return S.Has("demonicBrand")
end
function W.DestroOn()
    local v = Db().wlDestro
    if v == "on" then return true end
    if v == "off" then return false end
    return S.Has("conflagrate") or S.Has("baneOfHavoc")
end
local function AffOn() return S.Stands(m) and W.AffOn() end
local function DemoOn() return S.Stands(m) and W.DemoOn() end
local function DestroOn() return S.Stands(m) and W.DestroOn() end
-- Bane of Havoc without Conflagrate: the card waits for Shadowburn then, and without that one too it names Shadow Bolt.
local function NoConflag() return DestroOn() and S.Knows("conflagrate") == false end
local function NoBurn() return DestroOn() and S.Knows("shadowburn") == false end

local TargetEnemy = S.TargetEnemy

local st = {
    chanKind = nil, -- "wrack"
    chanEnd = nil,
    chanDur = 0,
    nfWhy = "none",
    affDotsWhy = "none",
    brandWhy = "none",
    noBrandWhy = "none",
    decWhy = "none",
    destroDotsWhy = "none",
    sfWhy = "none",
    sbWhy = "none",   -- Shadowburn's last decision: "ready", "noSaf" (no Shadow and Flame), "cd" or "none"
    petRead = "unread",
    petShown = nil,
}
W.state = st

local function ChannelLeft(kind, now)
    if st.chanKind ~= kind or not st.chanEnd then return 0 end
    local left = st.chanEnd - now
    if left <= 0 then st.chanKind, st.chanEnd = nil, nil; return 0 end
    return left
end
W.ChannelLeft = ChannelLeft

-- The channel's cast GUID as its start named it: a stop of another cast (a channel clipped by the next one, its stop
-- coming after the new start) does not end the new bar. Unreadable or empty: any stop ends it.
local function Guid(v)
    if Plain(v) and type(v) == "string" and v ~= "" then return v end
end

local function ReadChannel(kind, fallback, now, isUpdate)
    local fn = _G.UnitChannelInfo
    if type(fn) == "function" then
        local ok, _, _, _, startMs, endMs = pcall(fn, "player")
        if ok and Num(startMs) and Num(endMs) then
            if endMs > startMs then
                local startSec, endSec = startMs / 1000, endMs / 1000
                if endSec > now and startSec <= now + 0.5 then
                    st.chanKind, st.chanDur, st.chanEnd = kind, endSec - startSec, endSec
                    return
                end
            end
        end
    end
    if isUpdate and st.chanKind == kind and st.chanEnd then return end
    st.chanKind, st.chanDur, st.chanEnd = kind, fallback, now + fallback
end

-- ---------------------------------------------------------------------------------------------
-- Shared tile & native AuraContainer helpers.
-- ---------------------------------------------------------------------------------------------
local PAIR = {   -- the two ends of a row (Specs.lua, S.CardPair)
    aff = { own = { wrack = true }, keep = "wrack", mate = "shadowBolt" },
    demo = { own = { searingPain = true, demonicBrand = true }, keep = "demonicBrand", mate = "soulFire" },
    destro = { own = { conflagrate = true }, keep = "conflagrate", mate = "shadowburn" },
}
local function BaseTile(parent, which)
    local K = S.Kit()
    if not K then return nil end
    local t = { parent = parent }
    S.CardOnly(t, PAIR[which])
    if which == "destro" then S.CardSides(t, "conflagrate", "shadowburn") end
    S.HeadPlates(t, parent, { "wait", "twist", "swing", "run" })
    -- The tiles hold the game's aura containers: laid out of a fight only (Relay asks).
    function t.Lay() return (S.CardLay(t)) end
    return t
end



-- The word, its spell's picture (lit or waiting; sweep false: without its cooldown) and whether it is highlighted.
local function Paint(t, word, kind, spell, lit, glow, sweep)
    S.HeadSay(t, word, kind, spell)
    S.CardSpell(t.main, spell, sweep)
    S.Lit(t.main, lit)
    S.CardRelay(t)
    S.SyncGateGlows(t)
    S.GlowOn(t, glow)
end

-- A buff of the player's own drawn natively over the card, its word and its spell's picture (Nightfall's BOLT,
-- Decimation's SOUL FIRE). o: { prefix, why = st field, ranks = S.RANKS key, group = aura group, word, spell }.
local function AttachBuffOverlay(t, o)
    local p = o.prefix
    if t[p .. "Built"] or t[p .. "Failed"] then return end
    if S.Locked() then t[p .. "Pending"] = true; return end
    t[p .. "Pending"] = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t[p .. "Failed"], st[o.why] = true, whyA; return end
    local K = S.Kit()
    local ids = {}
    for _, id in ipairs(S.RANKS[o.ranks]) do ids[id] = true end
    local ok, err = pcall(function()
        local wrap = CreateFrame("Frame", nil, t.parent)
        S.PlacePlaque(wrap, t.parent)
        wrap:SetSize(S.CARD.W, S.CARD.HEAD)
        wrap:SetFrameLevel(t.parent:GetFrameLevel() + 10)
        wrap:Show()
        wrap:SetAlpha(0)
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetSize(1, 1)
        box:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraGroup(o.group, "HELPFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(1, 1)
                b:EnableMouse(false)
                local face = CreateFrame("Frame", nil, b, "DisableUntrustedLayoutScriptsTemplate")
                face:SetAllPoints(wrap)
                face:SetFrameLevel(wrap:GetFrameLevel() + 1)
                S.HeadFill(face, K.PLAQUES.twist, o.word, "picture")
                S.HeadPicture(face, o.spell)
                S.GateGlow(t, face, b, t.main, face:GetFrameLevel() + 1)
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        t[p .. "Wrap"], t[p .. "Box"] = wrap, box
    end)
    if not ok then
        t[p .. "Failed"], st[o.why] = true, tostring(err):sub(1, 32)
        S.RetryField(t, p, function() AttachBuffOverlay(t, o) end)
        return
    end
    t[p .. "Built"], st[o.why] = true, "built"
    t[p .. "Side"] = S.AuraSide(t.parent, o.group, o.ranks, o.spell)
    t.heldProc = t[p .. "Side"]
end

local NIGHTFALL = { prefix = "nf", why = "nfWhy", ranks = "nightfallBuff", group = "Nightfall", word = "BOLT", spell = "shadowBolt" }
local DECIMATION = { prefix = "dec", why = "decWhy", ranks = "decimationBuff", group = "Decimation", word = "SOUL FIRE", spell = "soulFire" }
local function AttachNightfall(t) AttachBuffOverlay(t, NIGHTFALL) end
local function AttachDecimation(t) AttachBuffOverlay(t, DECIMATION) end

local AFF_CHIPS = {
    { key = "cor", anchorKey = "wlCor", labelKey = "WL_COR_ANCHOR", x = -56, group = "WLCor", ranks = "corruption", label = "COR" },
    -- One bane per target: Bane of Doom there is the bane too (sm_ruin/aff_wrack builds cast it on long fights).
    { key = "boa", anchorKey = "wlBoa", labelKey = "WL_BOA_ANCHOR", x = 0, group = "WLBoA", ranks = "baneOfAgony", also = "baneOfDoom", label = "BOA" },
    { key = "sl", anchorKey = "wlSl", labelKey = "WL_SL_ANCHOR", x = 56, group = "WLSL", ranks = "siphonLife", label = "SL" },
}

local function AffChipWanted(def)
    if not (AffOn() and Db().wlAffDots ~= false) then return false end
    if def.also then return S.Knows(def.ranks) ~= false or S.Knows(def.also) == true end
    return S.Knows(def.ranks) ~= false
end

local function DemoBrandWanted()
    return DemoOn() and Db().wlDemoBrand ~= false and S.Has("demonicBrand")
end

local function DestroImmoWanted()
    return DestroOn() and Db().wlDestroImmo ~= false and S.Knows("immolate") ~= false
end

local function DestroSFWanted()
    return DestroOn() and Db().wlDestroSF ~= false and S.Has("shadowAndFlame")
end

local Update -- forward declaration for chip callbacks
local function OnWlChipUnlock(ch, on)
    if on or ch.frame then Update(ns.Now()) end
end

local affChips = {}
for _, def in ipairs(AFF_CHIPS) do
    local ch
    ch = S.ChipAnchor({
        key = def.anchorKey, label = L[def.labelKey], class = "WARLOCK", ownerKey = "wlAffTile", module = m,
        x = def.x, y = S.CHIP_Y, w = C.CHIP_W, h = C.TAG_H, fixedW = true,
        word = def.label, decor = def.ranks,
        group = def.group, unit = "target", filter = "HARMFUL|PLAYER",
        ranks = def.also and { def.ranks, def.also } or def.ranks,
        enabled = function() return AffChipWanted(def) end,
        onUnlock = function(on) OnWlChipUnlock(ch, on) end,
    })
    affChips[def.key] = ch
end

local brandChip
brandChip = S.ChipAnchor({
    key = "wlBrand", label = L.WL_BRAND_ANCHOR, class = "WARLOCK", ownerKey = "wlDemoTile", module = m,
    x = 0, y = S.CHIP_Y, w = C.TAG_W, h = C.TAG_H, fixedW = true,
    word = "NO BRAND", decor = "demonicBrandDebuff",
    group = "WLNoBrand", unit = "target", filter = "HARMFUL|PLAYER", ranks = "demonicBrandDebuff",
    enabled = DemoBrandWanted,
    onUnlock = function(on) OnWlChipUnlock(brandChip, on) end,
})

local immoChip
immoChip = S.ChipAnchor({
    key = "wlImmo", label = L.WL_IMMO_ANCHOR, class = "WARLOCK", ownerKey = "wlDestroTile", module = m,
    x = 0, y = S.CHIP_Y, w = C.IMMO_W, h = C.TAG_H, fixedW = true,
    word = "NO IMMOLATE", decor = "immolate",
    group = "WLImmo", unit = "target", filter = "HARMFUL|PLAYER", ranks = "immolate",
    enabled = DestroImmoWanted,
    onUnlock = function(on) OnWlChipUnlock(immoChip, on) end,
})

local sfShadowChip, sfFireChip
sfShadowChip = S.ChipAnchor({
    key = "wlSfShadow", label = L.WL_SF_SHADOW_ANCHOR, class = "WARLOCK", ownerKey = "wlDestroTile", module = m,
    x = -98, y = S.CHIP_Y, w = C.SF_W, h = C.TAG_H, fixedW = true,
    word = "+SHADOW", decor = "conflagrate", tone = "now", plaqueKind = "now",
    group = "WLSFShadow", unit = "player", filter = "HELPFUL|PLAYER", ranks = "shadowAndFlameShadowBuff",
    enabled = DestroSFWanted,
    onUnlock = function(on) OnWlChipUnlock(sfShadowChip, on) end,
})
sfFireChip = S.ChipAnchor({
    key = "wlSfFire", label = L.WL_SF_FIRE_ANCHOR, class = "WARLOCK", ownerKey = "wlDestroTile", module = m,
    x = 98, y = S.CHIP_Y, w = C.SF_W, h = C.TAG_H, fixedW = true,
    word = "+FIRE", decor = "shadowburn", tone = "now", plaqueKind = "now",
    group = "WLSFFire", unit = "player", filter = "HELPFUL|PLAYER", ranks = "shadowAndFlameFireBuff",
    enabled = DestroSFWanted,
    onUnlock = function(on) OnWlChipUnlock(sfFireChip, on) end,
})

W.chips = {
    cor = affChips.cor, boa = affChips.boa, sl = affChips.sl,
    brand = brandChip, immo = immoChip, sfShadow = sfShadowChip, sfFire = sfFireChip,
}
W.chipAnchors = {
    cor = affChips.cor.anchor, boa = affChips.boa.anchor, sl = affChips.sl.anchor,
    brand = brandChip.anchor, immo = immoChip.anchor,
    sfShadow = sfShadowChip.anchor, sfFire = sfFireChip.anchor,
}

-- Both Brand builds leave room for Searing Pain in the last 2.5 seconds.
-- A miss cannot renew Brand. The target aura alone supplies the clock.
local function BrandTime(t, ids)
    local fmt = S.NumberRules({
        { threshold = 0, step = 0.1, min = 0.1, format = "%.1f" },
        { threshold = 2.5, format = "" },
    })
    if not fmt then return end
    local wrap = CreateFrame("Frame", nil, t.main)
    wrap:SetAllPoints(t.main)
    wrap:SetFrameLevel(t.main:GetFrameLevel() + 3)
    wrap:SetAlpha(0)
    local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
    box:SetAllPoints(wrap)
    if box:SetUnit("target") == false then return end
    local bound
    local added = box:AddAuraSlot("BrandTime", "HARMFUL|PLAYER", {
        candidateFilters = { includeSpellIDs = ids },
        initializeFrame = function(b)
            b:SetAllPoints(box)
            b:EnableMouse(false)
            local time = b:CreateFontString(nil, "OVERLAY")
            ns.SetFont(time, S.CARD.TIME, "OUTLINE")
            -- In a row's narrower picture clear of the count.
            if S.CARD.ROW then
                ns.SetFont(time, S.TILE.TIME_CHIP, "OUTLINE")
                time:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -3)
            else
                time:SetPoint("CENTER", b)
            end
            local color = ns.UI.SIGNAL.amber.text
            time:SetTextColor(color[1], color[2], color[3])
            bound = b:SetDurationText(time, { textFormatter = fmt }) ~= false
        end,
    })
    if added == false or not bound then wrap:Hide(); return end
    box:Show()
    t.brandTime, t.brandClock = wrap, box
end

local function CastingPain()
    local current = _G.C_Spell and _G.C_Spell.IsCurrentSpell
    local rank = S.Rank("searingPain")
    if type(current) ~= "function" or not rank then return false end
    local ok, value = pcall(current, rank)
    return ok and Plain(value) and value == true
end

local function AttachDemonicBrand(t)
    if t.brandBuilt or t.brandFailed then return end
    if S.Locked() then t.brandPending = true; return end
    t.brandPending = false
    local okA, whyA = S.EnsureAuraContainer()
    if not okA then t.brandFailed, st.brandWhy = true, whyA; return end
    local ids = {}
    for _, id in ipairs(S.RANKS.demonicBrandDebuff) do ids[id] = true end
    local ok, err = pcall(function()
        -- Demonic Brand (1293696) is an enemy debuff with charges (wowsims/forever talents_demonology.go:328).
        local box = CreateFrame("AuraContainer", nil, t.main, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetAllPoints(t.main)
        -- Its count stands over the picture and under SOUL FIRE's.
        box:SetFrameLevel(t.main:GetFrameLevel() + 2)
        if box:SetUnit("target") == false then error("unit refused") end
        local added = box:AddAuraGroup("DemonicBrand", "HARMFUL|PLAYER", {
            maxFrameCount = 1,
            candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = S.CARD.PIC, elementHeight = S.CARD.FIELD, elementSpacing = 0 },
            initializeFrame = function(b)
                b:SetSize(S.CARD.PIC, S.CARD.FIELD)
                b:EnableMouse(false)
                -- The game's charges as the picture's count, the last one too: that is the one to renew at.
                if b.SetApplicationCount then
                    local chip = S.NativeCount(b, t.main, { min = 1, formatter = S.KeepOne() })
                    t.brandChip = chip or t.brandChip
                end
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        t.brandBox = box
    end)
    if not ok then
        t.brandFailed, st.brandWhy = true, tostring(err):sub(1, 32)
        S.RetryField(t, "brand", function() AttachDemonicBrand(t) end)
        return
    end
    t.brandBuilt, st.brandWhy = true, "built"
    pcall(BrandTime, t, ids)
end

-- ---------------------------------------------------------------------------------------------
-- Three independent staggered movable tiles (Affliction -190, Demo -252, Destro -314).
-- ---------------------------------------------------------------------------------------------
local affAnchor = S.Anchor("wlAffTile", L.WL_ANCHOR_AFF, 0, -190, S.CARD.W, C.H)
local demoAnchor = S.Anchor("wlDemoTile", L.WL_ANCHOR_DEMO, 0, -252, S.CARD.W, C.H)
local destroAnchor = S.Anchor("wlDestroTile", L.WL_ANCHOR_DESTRO, 0, -314, S.CARD.W, C.H)
affAnchor.module, demoAnchor.module, destroAnchor.module = m, m, m
affAnchor.enabled, demoAnchor.enabled, destroAnchor.enabled = AffOn, DemoOn, DestroOn
affAnchor.bottomExtra = function() return S.ChipBottomExtra(affAnchor, "WARLOCK") end
demoAnchor.bottomExtra = function() return S.ChipBottomExtra(demoAnchor, "WARLOCK") end
destroAnchor.bottomExtra = function() return S.ChipBottomExtra(destroAnchor, "WARLOCK") end
W.anchors = { aff = affAnchor, demo = demoAnchor, destro = destroAnchor }

local tiles, unlocked = {}, {}
W.tiles = tiles

local function AttachParts(which, t)
    if which == "aff" then AttachNightfall(t) end
    if which == "demo" then AttachDemonicBrand(t); AttachDecimation(t) end
end

local function EnsureTile(which, on, a)
    if tiles[which] or not on() then return end
    local f = S.AnchorFrame(a)
    S.Visible(f, false)   -- unseen until it is built: a build that breaks off leaves no black field
    local t = BaseTile(f, which)
    if not t then return end
    if which == "aff" then
        -- Wrack's channel: its time in the picture, what is left of it as the line at its foot.
        S.FieldRun(t.main, "run")
        t.seconds = S.FieldTime(t.main)
    end
    t.frame, t.anchor, a.w = f, a, t.width
    AttachParts(which, t)
    S.Visible(f, false)
    tiles[which] = t
end

local function EnsureTiles()
    if not S.Active(m) or S.Locked() then return end
    EnsureTile("aff", AffOn, affAnchor)
    EnsureTile("demo", DemoOn, demoAnchor)
    EnsureTile("destro", DestroOn, destroAnchor)
end
W.EnsureTiles = EnsureTiles

local function Sweeps()
    if not ns.ClassDisplaysEnabled() then return end
    for _, t in pairs(tiles) do S.CardSpell(t.main) end
end

-- Wrack channels: it runs, with its time and foot line rather than a highlight (nothing to press while it runs; BOLT
-- brings its own). Between two of them Wrack waits for the DoTs.
local function PaintAff(t, now, isPreview)
    -- An example before Wrack is learned: Nightfall's bolt.
    local own = isPreview and S.Example("wlAff")
    if own then
        S.SetTime(t.main, nil); S.SetRun(t.main, nil)
        local due = own.palette ~= "wait"
        Paint(t, own.state, own.palette, own.spell, due, due, false)
        return
    end
    local left = isPreview and 3.4 or ChannelLeft("wrack", now)
    local dur = isPreview and C.WRACK_DUR or st.chanDur
    local running = left > 0
    -- Before Wrack is learned the filler that Nightfall is for.
    local spell = (running or S.Knows("wrack") ~= false) and "wrack" or "shadowBolt"
    Paint(t, running and "WRACK" or "DOTS", running and "run" or "wait", spell, running, false, false)
    S.SetTime(t.main, running and left or nil)
    S.SetRun(t.main, running and dur > 0 and left / dur or nil, "run")
end

-- Searing Pain, lit while it can be cast at the target; whether the brand is missing the game tells natively (NO BRAND),
-- the addon never reads it.
local function PaintDemo(t, isPreview, enemy)
    if enemy == nil then enemy = TargetEnemy() == true end
    local spReady = isPreview or (enemy and S.Knows("searingPain") == true and S.Usable("searingPain") == true
        and S.InRange("searingPain") == true and not S.Moving("searingPain"))
    -- An example before Searing Pain is learned: Decimation's bolt.
    local own = isPreview and S.Example("wlDemo")
    if own and not own.own then Paint(t, own.state, own.palette, own.spell, true, true, false)
    else own = nil; Paint(t, "BRAND", "wait", "searingPain", spReady, false, false) end
    if t.brandTime then
        local armed = not isPreview and spReady and DemoBrandWanted() and not st.castingPain and S.CastRemaining() == 0
        S.Visible(t.brandTime, armed)
        st.brandTime = armed and "armed" or "held"
    end
    -- The preview's charges as the game draws them in a fight; there its own stand down.
    local charges = isPreview and not own and (S.Has("demonicBrand") or not DemoOn()) and 3 or nil
    if charges or rawget(t.main, "hpCount") then S.SetCount(t.main, charges) end
end

-- SOUL FIRE only while Soul Fire can be cast (6 s with both points of Decimation, so twice within its 10 s buff,
-- which every Shadow Bolt or Searing Pain under 35% renews): the buff itself is drawn by the game.
local function DecimationOn(enemy)
    -- An enemy in Soul Fire's range too (else a far target keeps SOUL FIRE lit).
    if enemy == nil then enemy = TargetEnemy() == true end
    return S.inCombat and DemoOn() and S.Has("decimation") and S.Knows("soulFire") == true and S.Castable("soulFire")
        and enemy and S.InRange("soulFire") == true and not S.Moving("soulFire")
end

-- Why SOUL FIRE may show or not, a word: the game then shows it while Decimation is up (never read here).
local function DecimationWhy()
    if not DemoOn() then return "tileOff" end
    if not S.Has("decimation") then return "noTalent:decimation" end
    if S.Knows("soulFire") ~= true then return "soulFire:unknown" end
    if not S.inCombat then return "ooc" end
    if S.Ready("soulFire") ~= "ready" then return "soulFire:cd" end
    if S.Usable("soulFire") ~= true then return "soulFire:unusable" end
    if TargetEnemy() ~= true then return "noEnemy" end
    if S.InRange("soulFire") ~= true then return "soulFire:range" end
    if S.Moving("soulFire") then return "soulFire:moving" end
    return "armed"
end

local function PetState()
    local okE, exists = pcall(_G.UnitExists, "pet")
    if not okE then st.petRead = "noapi"; return nil end
    if not Plain(exists) then st.petRead = "secret"; return nil end
    if exists ~= true then st.petRead = "plain"; return false, false end
    local okD, dead = pcall(_G.UnitIsDead, "pet")
    if not okD or not Plain(dead) then st.petRead = "secret"; return nil end
    st.petRead = "plain"
    return true, dead == true
end

-- Demonology NO PET warning: active in combat and OOC inside dungeons & raids (including while mounted)
-- when Demonic Brand or Demonic Pact is learned and no living demon is out (plain UnitExists / UnitIsDead only).
local function PetWarningOn()
    local db = Db()
    return db.combatWarnings ~= false and db.wlDemoNoPet ~= false
        and (S.Has("demonicBrand") or S.Has("demonicPact"))
end
local function UpdateDemoPet(forceDead)
    local want = PetWarningOn() and S.Active(m) and not (forceDead or S.PlayerDead())
        and (S.inCombat or S.InGroupInstance() == true)
    if not want then
        if st.petShown or S.Hinting("wlDemoPet") then S.Unhint("wlDemoPet") end
        st.petShown = nil
        return
    end
    local exists, dead = PetState()
    if exists == nil then
        if st.petShown or S.Hinting("wlDemoPet") then S.Unhint("wlDemoPet") end
        st.petShown = nil
        return
    end
    if exists == false or dead == true then
        local kind = dead and "dead" or "none"
        if st.petShown ~= kind or not S.Hinting("wlDemoPet") then
            S.Hint("wlDemoPet", "NO PET", dead and "dead" or nil, false, nil, nil, 688)
            st.petShown = kind
            Say("noPet", kind)
        end
    else
        if st.petShown or S.Hinting("wlDemoPet") then S.Unhint("wlDemoPet") end
        st.petShown = nil
    end
end
W.UpdateDemoPet = UpdateDemoPet

local function PaintDestro(t, isPreview, preEnemy)
    local enemy = preEnemy ~= nil and (preEnemy == true) or (TargetEnemy() == true)
    -- One's own example tells Conflagrate as a fight does, only once it is learned, and Shadowburn before that.
    local own = isPreview and S.Example("wlDestro")
    local conReady
    if isPreview then conReady = not own and not NoConflag()
    else conReady = enemy and S.Knows("conflagrate") == true and S.Castable("conflagrate") and S.InRange("conflagrate") == true end
    local sbUp = own and own.spell == "shadowburn" or not isPreview and (enemy and S.Knows("shadowburn") == true and S.Castable("shadowburn") and S.InRange("shadowburn") == true)
    -- Without Shadow and Flame every Shadowburn spends a Soul Shard. Keep its clock, but no standing advice.
    local sbReady = sbUp and S.Has("shadowAndFlame")
    if not isPreview then
        st.sbWhy = sbReady and "ready" or (sbUp and "noSaf" or "cd")
        st.destroWhy = conReady and "conflag:ready" or (sbReady and "sb:ready" or (enemy and "none ready" or "noTarget"))
        if S.inCombat then Say("destro", st.destroWhy, st.sbWhy) end
    end
    if conReady then Paint(t, "CONFLAG", "twist", "conflagrate", true, true, not isPreview)
    elseif sbReady then Paint(t, "SHADOWBURN", "twist", "shadowburn", true, true)
    else Paint(t, "WAIT", "wait", not NoConflag() and "conflagrate" or NoBurn() and "shadowBolt" or "shadowburn", false, false) end
    S.SideSpells(t, "conflagrate", "shadowburn", not isPreview, not isPreview)
    if t.flankL then
        S.Lit(t.flankL, conReady)
        S.Lit(t.flankR, sbReady)
    end
    return enemy, conReady, sbReady
end

local function UpdateChips(enemy, conReady, sbReady)
    local anyAffBuilt, anyAffPend, affFail = false, false, nil
    for i = 1, #AFF_CHIPS do
        local def = AFF_CHIPS[i]
        local ch = affChips[def.key]
        local want = AffChipWanted(def)
        local knows = S.Knows(def.ranks) == true or (def.also ~= nil and S.Knows(def.also) == true)
        local showLive, winShown, pvpPaused = ch.Apply(want, enemy == true and knows)
        ch.armWhy = showLive and "armed" or (not want and "off") or (not S.inCombat and "ooc")
            or (pvpPaused and "pvp") or (not knows and "noSpell") or (not winShown and "fight") or "noTarget"
        if ch.built then anyAffBuilt = true end
        if ch.pending then anyAffPend = true end
        if ch.failed and not affFail then affFail = ch.why end
    end
    st.affDotsWhy = anyAffBuilt and "built" or affFail or (anyAffPend and "pending") or "none"

    local wantBrand = DemoBrandWanted()
    local liveBrand = enemy == true and S.Knows("searingPain") == true and not st.castingPain
    local showBrand, brandShown, brandPvp = brandChip.Apply(wantBrand, liveBrand)
    st.noBrandWhy = brandChip.why
    brandChip.armWhy = showBrand and "armed" or (not wantBrand and "off") or (not S.inCombat and "ooc")
        or (brandPvp and "pvp") or (S.Knows("searingPain") ~= true and "noSpell") or (not brandShown and "fight") or "noTarget"

    local wantImmo = DestroImmoWanted()
    local liveImmo = enemy == true and S.Knows("immolate") == true
    local showImmo, immoShown, immoPvp = immoChip.Apply(wantImmo, liveImmo)
    st.destroDotsWhy = immoChip.why
    immoChip.armWhy = showImmo and "armed" or (not wantImmo and "off") or (not S.inCombat and "ooc")
        or (immoPvp and "pvp") or (S.Knows("immolate") ~= true and "noSpell") or (not immoShown and "fight") or "noTarget"

    local wantSF = DestroSFWanted()
    local showS, sShown, sPvp = sfShadowChip.Apply(wantSF, enemy == true and conReady == true)
    local showF, fShown, fPvp = sfFireChip.Apply(wantSF, enemy == true and sbReady == true)
    st.sfWhy = (sfShadowChip.built or sfFireChip.built) and "built"
        or (sfShadowChip.failed and sfShadowChip.why) or (sfFireChip.failed and sfFireChip.why)
        or ((sfShadowChip.pending or sfFireChip.pending) and "pending") or "none"
    sfShadowChip.armWhy = showS and "armed" or (not wantSF and "off") or (not S.inCombat and "ooc")
        or (sPvp and "pvp") or (not sShown and "fight") or "idle"
    sfFireChip.armWhy = showF and "armed" or (not wantSF and "off") or (not S.inCombat and "ooc")
        or (fPvp and "pvp") or (not fShown and "fight") or "idle"
end

local function RefreshTargetAuras()
    for _, def in ipairs(AFF_CHIPS) do
        if AffChipWanted(def) then affChips[def.key].RefreshTarget() end
    end
    if DemoOn() and tiles.demo and tiles.demo.brandBox and tiles.demo.brandBox.UpdateAllAuras then
        pcall(tiles.demo.brandBox.UpdateAllAuras, tiles.demo.brandBox)
    end
    if DemoBrandWanted() then
        brandChip.RefreshTarget()
        local box = tiles.demo and tiles.demo.brandClock
        if box then pcall(box.UpdateAllAuras, box) end
    end
    if DestroImmoWanted() then immoChip.RefreshTarget() end
end

Update = function(now)
    now = now or ns.Now()
    if not S.Active(m) then return end
    local enabled = ns.ClassDisplaysEnabled()
    if enabled and st.disabled then
        RefreshTargetAuras()
        Sweeps()
    end
    st.disabled = not enabled
    EnsureTiles()
    if PetWarningOn() or st.petShown then UpdateDemoPet() end
    local enemy = S.inCombat and (TargetEnemy() == true) or false
    local affOn, demoOn, destroOn = AffOn(), DemoOn(), DestroOn()
    if tiles.aff then
        local show = affOn and (S.inCombat or unlocked.aff)
        local wrack = ChannelLeft("wrack", now) > 0
        local nfWrack = Db().wlAffNightfallWrack == true
        -- Nightfall makes Shadow Bolt instant. It still needs a target in range.
        local mask = not affOn and "tileOff" or (wrack and not nfWrack and "wrack")
            or not enemy and "noTarget" or S.Far("shadowBolt") and "range" or "armed"
        if tiles.aff.nfWrap then S.Visible(tiles.aff.nfWrap, mask == "armed") end
        S.Visible(tiles.aff.nfSide, S.inCombat and affOn and mask ~= "armed")
        if S.inCombat then
            -- BOLT held back while Wrack channels by default (wowsims); optional toggle allows immediate clipping.
            st.nfMask = mask
            Say("aff", show and "shown" or "off", st.nfMask)
        end
        if show then
            PaintAff(tiles.aff, now, not S.inCombat and unlocked.aff)
            S.Visible(tiles.aff.frame, true)
        else
            S.Visible(tiles.aff.frame, false)
        end
    end
    st.castingPain = demoOn and enemy and CastingPain()
    if tiles.demo then
        local show = demoOn and (S.inCombat or unlocked.demo)
        local dec = DecimationOn(enemy)
        if tiles.demo.decWrap then S.Visible(tiles.demo.decWrap, dec) end
        S.Visible(tiles.demo.decSide, S.inCombat and demoOn and S.Has("decimation") and not dec)
        if S.inCombat then Say("demo", show and "shown" or "off", dec and "soulFire:armed" or "soulFire:held") end
        if show then
            local preview = not S.inCombat and unlocked.demo
            PaintDemo(tiles.demo, preview, enemy)
            S.Visible(tiles.demo.frame, true)
        else
            S.Visible(tiles.demo.frame, false)
        end
    end
    local conReady, sbReady = false, false
    if tiles.destro then
        local show = destroOn and (S.inCombat or unlocked.destro)
        if show then
            local preview = not S.inCombat and unlocked.destro
            local _, cr, sr = PaintDestro(tiles.destro, preview, enemy)
            if not preview then conReady, sbReady = cr, sr end
            S.Visible(tiles.destro.frame, true)
        else
            S.Visible(tiles.destro.frame, false)
        end
    elseif destroOn and S.inCombat and enemy then
        conReady = S.Knows("conflagrate") == true and S.Castable("conflagrate") and S.InRange("conflagrate") == true
        sbReady = S.Has("shadowAndFlame") and S.Knows("shadowburn") == true and S.Castable("shadowburn") and S.InRange("shadowburn") == true
    end
    UpdateChips(enemy, conReady, sbReady)
    if not S.Locked() then
        -- A highlight kind changed: the tiles laid anew out of a fight (Paint does not in one).
        for _, t in pairs(tiles) do S.CardRelay(t) end
    end
end
W.Update = Update

local function Unlock(which)
    return function(on)
        unlocked[which] = on == true
        if not S.inCombat then
            local ok, err = pcall(Update, ns.Now())
            if not ok then Fail(err) end
        end
    end
end
affAnchor.OnUnlock, demoAnchor.OnUnlock, destroAnchor.OnUnlock = Unlock("aff"), Unlock("demo"), Unlock("destro")

-- The tick runs in a fight only, and only for a warlock: OnCombat shows it (S.Active modules only), the fight's end
-- hides it (else every class runs this OnUpdate every frame, in and out of combat).
local function AnySpecOn()
    return AffOn() or DemoOn() or DestroOn() or PetWarningOn()
end
local driver = CreateFrame("Frame")
driver:Hide()
W.driver = driver
local acc, cachedStep = 0, 0.2
driver:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    local step = st.chanEnd and ns.ClassDisplaysOn() and C.TICK or cachedStep
    if acc < step then return end
    acc = 0
    if not (ns.db and S.Active(m) and S.inCombat) then driver:Hide(); return end
    local on = AnySpecOn()
    cachedStep = (AffOn() or DemoOn() or DestroOn()) and 0.2 or 1.0
    local fn = ns.ClassDisplaysEnabled() and Update or UpdateDemoPet
    local ok, err = pcall(fn, ns.Now())
    if not ok then Fail(err) end
    if not on then driver:Hide() end
end)
local function Drive(on)
    if on and AnySpecOn() then
        cachedStep = (AffOn() or DemoOn() or DestroOn()) and 0.2 or 1.0
        driver:Show()
    else
        driver:Hide()
    end
end
function m.OnOptionCombat()
    Drive(S.inCombat)
    local ok, err = pcall(Update, ns.Now())
    if not ok then Fail(err) end
end

function m.OnEvent(_, event, a1, a2, a3, a4)
    -- Remember the player's channel and cooldowns across a display pause without repainting.
    local enabled = ns.ClassDisplaysEnabled()
    local live = enabled and S.inCombat
    local now = ns.Now()
    if event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
        if Plain(a1) and a1 == "player" and Num(a3) then
            local upd = event == "UNIT_SPELLCAST_CHANNEL_UPDATE"
            if S.Is("wrack", a3) then
                if not upd then st.chanGuid = Guid(a2) end
                ReadChannel("wrack", C.WRACK_DUR, now, upd)
                if live then Update(now) end
            end
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if Plain(a1) and a1 == "player" then
            -- The stop of an older cast (a channel clipped by the next one, its stop after the new start) keeps the bar.
            local guid = Guid(a2)
            if guid and st.chanGuid and guid ~= st.chanGuid then return end
            st.chanKind, st.chanEnd, st.chanGuid = nil, nil, nil
            if live then Update(now) end
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if Plain(a1) and a1 == "player" and Num(a3) then
            if S.Is("conflagrate", a3) then S.Cast("conflagrate"); Sweeps(); if live then Update(now) end
            elseif S.Is("shadowburn", a3) then S.Cast("shadowburn"); Sweeps(); if live then Update(now) end
            elseif S.Is("soulFire", a3) then W.SyncSoulFireBase(); S.Cast("soulFire"); if live then Update(now) end
            end
        end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        if S.CooldownEvent(a1, a2, a3, a4) == false then return end
        Sweeps()
        if live then Update(now) end
    elseif event == "PLAYER_TARGET_CHANGED" and enabled then
        RefreshTargetAuras()
        if live then Update(now) end
    elseif event == "UNIT_PET" then
        if S.inCombat or S.InGroupInstance() == true or st.petShown then UpdateDemoPet() end
    elseif event == "ZONE_CHANGED_NEW_AREA" or event == "LOADING_SCREEN_DISABLED"
        or event == "PLAYER_MOUNT_DISPLAY_CHANGED"
        or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        UpdateDemoPet()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_DEAD" then
        st.chanKind, st.chanEnd, st.chanGuid = nil, nil, nil
        if event == "PLAYER_ENTERING_WORLD" then Drive(S.inCombat) end
        EnsureTiles()
        Update(now)
        if event == "PLAYER_DEAD" then UpdateDemoPet(true) end
    end
end

function m.OnOOCSync()
    if S.inCombat then return end
    UpdateDemoPet()
end

function m.OnCombat(_, entering)
    if entering then Unsay() end
    local now = ns.Now()
    Drive(entering)
    if entering then
        RefreshTargetAuras()
        Update(now)
        return
    end
    st.chanKind, st.chanEnd, st.chanGuid = nil, nil, nil
    EnsureTiles()
    for which, t in pairs(tiles) do AttachParts(which, t) end
    Update(now)
end

function m.OnProfile()
    if not S.Active(m) then return end
    EnsureTiles()
    for which, t in pairs(tiles) do
        AttachParts(which, t)
        -- The ranks may have changed, and a picture can come a moment after the login.
        local spell = rawget(t.main, "hpSpell")
        if spell then S.SetIcon(t.main, spell) end
    end
    Update(ns.Now())
    S.SyncMains("WARLOCK")
end

-- Why a tile shows or not, a word: class, option, noTalent, notBuilt, ooc/unlocked, shown.
local function TileWhy(which, on, option, talents)
    if not S.Active(m) then return "class" end
    if not ns.ClassDisplaysEnabled() then return "classDisplays" end
    local v = Db()[option]
    if v == "off" then return "option" end
    if not on() then return "noTalent:" .. talents end
    if not tiles[which] then return S.Locked() and "notBuilt(combat)" or "notBuilt" end
    if not S.inCombat then return unlocked[which] and "unlocked" or "ooc" end
    return "shown"
end

local function Chips(list)
    local out = {}
    for _, def in ipairs(list) do
        local chip = affChips[def.key]
        out[#out + 1] = def.key .. ":" .. Seen(chip and chip.win)
    end
    return table.concat(out, " ")
end

-- /hc check: talents and each tile's setting (kept as before), then one block per spec: whether its tile shows and
-- why, its game-drawn parts and their last decision, its spells as the tile asks them, its display and anchor. Runs
-- without tiles (another spec, switched off, before their first build): it then says why there is none.
function m.Check(_, add)
    add(("talents wr=%s nf=%s db=%s dp=%s dm=%s cf=%s bh=%s sf=%s"):format(TF(S.Talent("wrack")), TF(S.Talent("nightfall")),
        TF(S.Talent("demonicBrand")), TF(S.Talent("demonicPact")), TF(S.Talent("decimation")), TF(S.Talent("conflagrate")),
        TF(S.Talent("baneOfHavoc")), TF(S.Talent("shadowAndFlame"))))
    add(("aff=%s/%s demo=%s/%s destro=%s/%s chan=%s"):format(tostring(Db().wlAff), AffOn() and "on" or "off",
        tostring(Db().wlDemo), DemoOn() and "on" or "off", tostring(Db().wlDestro), DestroOn() and "on" or "off",
        tostring(st.chanKind or "none")))
    -- One part each: a refusal's reason can be long (S.Wrap cuts a part at 74 characters).
    add("nf=" .. st.nfWhy); add("affDots=" .. st.affDotsWhy); add("brand=" .. st.brandWhy)
    add(("noBrand=%s/%s"):format(st.noBrandWhy, tostring(Db().wlDemoBrand ~= false)))
    if DemoOn() then add("brandTime=" .. tostring(st.brandTime or "none")) end
    add("dec=" .. st.decWhy); add("sp=" .. TF(S.Knows("searingPain"))); add("destroDots=" .. st.destroDotsWhy)
    add("sb=" .. st.sbWhy)
    local aff, demo, destro = tiles.aff, tiles.demo, tiles.destro
    local now = ns.Now()
    add("nfSide=" .. Seen(aff and aff.nfSide) .. " decSide=" .. Seen(demo and demo.decSide))
    -- Affliction: Wrack's channel, Nightfall's BOLT (held while Wrack channels), the COR / BOA / SL chips.
    add("aff: why=" .. TileWhy("aff", AffOn, "wlAff", "wrack/nightfall"))
    add("frame=" .. Seen(aff and aff.frame) .. " wrack=" .. (ChannelLeft("wrack", now) > 0 and "channel" or "off") .. " nf=" .. Seen(aff and aff.nfWrap)
        .. "/" .. tostring(st.nfMask or "none"))
    add("affChips=" .. (Db().wlAffDots ~= false and "on" or "off") .. " " .. Chips(AFF_CHIPS)
        .. " wr=" .. SpellWord("wrack", true))
    add("affPos=" .. affChips.cor.PosTag("cor") .. " " .. affChips.boa.PosTag("boa") .. " " .. affChips.sl.PosTag("sl"))
    -- Demonology: the brand's charges (the game's), NO BRAND, SOUL FIRE (Decimation).
    add("demo: why=" .. TileWhy("demo", DemoOn, "wlDemo", "demonicBrand"))
    add("frame=" .. Seen(demo and demo.frame) .. " brandBox=" .. (demo and demo.brandBox and "built" or "none") .. " noBrand="
        .. Seen(brandChip.win) .. " " .. brandChip.PosTag("pos"))
    add("soulFire=" .. Seen(demo and demo.decWrap) .. "/" .. DecimationWhy() .. " sf=" .. SpellWord("soulFire")
        .. " sp=" .. SpellWord("searingPain", true))
    local petStatus = (Db().combatWarnings == false or Db().wlDemoNoPet == false) and "off"
        or (not (S.Has("demonicBrand") or S.Has("demonicPact")) and "noDemo")
        or (st.petShown or (S.inCombat and (st.petRead == "plain" and "ok" or st.petRead) or "ooc"))
    add("noPet=" .. petStatus .. " petRead=" .. st.petRead)
    -- Destruction: Conflagrate, Shadowburn's gate (Shadow and Flame), NO IMMOLATE, +SHADOW / +FIRE.
    add("destro: why=" .. TileWhy("destro", DestroOn, "wlDestro", "conflagrate/havoc"))
    add("frame=" .. Seen(destro and destro.frame) .. " rec=" .. tostring(st.destroWhy or "none") .. " immo="
        .. Seen(immoChip.win))
    add("sfBuffs=" .. (Db().wlDestroSF == false and "off" or st.sfWhy) .. " sfS="
        .. Seen(sfShadowChip.win) .. " sfF=" .. Seen(sfFireChip.win))
    add("destroPos=" .. immoChip.PosTag("immo") .. " " .. sfShadowChip.PosTag("sfS") .. " " .. sfFireChip.PosTag("sfF"))
    add("cf=" .. SpellWord("conflagrate") .. " sbSpell=" .. SpellWord("shadowburn") .. " saf=" .. TF(S.Talent("shadowAndFlame"))
        .. " immolate=" .. TF(S.Knows("immolate")))
    -- Each card's word and its picture's spell, Wrack's time, the brand's charges (the game's count), the highlights
    -- inside the BOLT and SOUL FIRE faces.
    for _, which in ipairs({ "aff", "demo", "destro" }) do
        local t = tiles[which]
        if t then
            add(("%sCard=%s/%s pic=%s glow=%s"):format(which, tostring(t.word or "-"), tostring(t.kind or "-"),
                tostring(rawget(t.main, "hpSpell") or "-"), tostring(t.glow or "none")))
            if which == "destro" then S.CheckSides(t, add) end
        end
    end
    local time = aff and aff.seconds
    add(("look wrackTime=%s brandCount=%s gateGlow=%d/%d"):format(
        time and time:IsShown() and (rawget(time, "text") or time:GetText() or "") or "-", demo and demo.brandChip and "native" or "none",
        aff and aff.gateGlows and #aff.gateGlows or 0, demo and demo.gateGlows and #demo.gateGlows or 0))
    add("anchors aff=" .. Where(affAnchor))
    add("demo=" .. Where(demoAnchor))
    add("destro=" .. Where(destroAnchor))
    add("glow=" .. S.GlowKind())
    S.OptsLine(add, m.defaults)
    if journal.errors > 0 then add("errors=" .. journal.errors) end
end

-- ---------------------------------------------------------------------------------------------
-- Spec option pages (Affliction, Demonology, Destruction) and stage previews.
-- ---------------------------------------------------------------------------------------------
local function Sample(paint, which, mine)
    return function(parent)
        return S.CardSample(parent, function(holder) return BaseTile(holder, which) end, function(t, d)
            t.card.hpCools = d and d.cools
            paint(t)
            if not d or d.own then return end
            local lit = d.palette ~= "wait"
            Paint(t, d.state, d.palette, d.spell, lit, lit, false)
            if t.flankL then
                S.Lit(t.flankL, d.spell == "conflagrate")
                S.Lit(t.flankR, d.spell == "shadowburn")
            end
            S.SetTime(t.main, nil)
            S.SetRun(t.main, nil)
            if rawget(t.main, "hpCount") then S.SetCount(t.main, nil) end
        end, S.CARD.W, C.H, mine)
    end
end
local AffSample = Sample(function(t) PaintAff(t, ns.Now(), true) end, "aff", AffOn)
local DemoSample = Sample(function(t) PaintDemo(t, true) end, "demo", DemoOn)
local DestroSample = Sample(function(t) PaintDestro(t, true) end, "destro", DestroOn)
-- own: the page's own sample shows that word already.
local Aff, Demo, Destro = S.WordsOf(AffOn), S.WordsOf(DemoOn), S.WordsOf(DestroOn)
-- Nightfall comes before Wrack is learned: its Shadow Bolt is what the card waits for then.
local function NoWrack() return AffOn() and not S.Has("wrack") and S.Has("nightfall") end
local function Neither() return AffOn() and not S.Has("wrack") and not S.Has("nightfall") end
S.Words("wlAff", {
    { usual = true, state = "WRACK", palette = "run", spell = "wrack", own = true, when = Aff("wrack"), "Wrack is channeling. The number shows how long.",
        "Du kanalisierst Wrack. Die Zahl zeigt, wie lange noch." },
    { state = "DOTS", palette = "wait", spell = "wrack", when = Aff("wrack"), "Wrack isn't channeling. Renew your DoTs, then start it again.",
        "Gerade läuft kein Wrack. Erneuere deine DoTs, dann kanalisier es wieder." },
    { state = "DOTS", palette = "wait", spell = "shadowBolt", when = NoWrack, "Renew your DoTs until Nightfall procs.",
        "Erneuere deine DoTs, bis Einbruch der Nacht auslöst." },
    { state = "BOLT", palette = "twist", spell = "shadowBolt", when = Aff("nightfall"), "Nightfall procced. Shadow Bolt is instant.",
        "Einbruch der Nacht hat ausgelöst. Schattenblitz geht sofort." },
    { state = "DOTS", palette = "wait", spell = "shadowBolt", when = Neither, "Nothing is due. Renew your DoTs.",
        "Gerade ist nichts fällig. Erneuere deine DoTs." },
}, AffOn)
S.Words("wlDemo", {
    { usual = true, state = "BRAND", palette = "wait", spell = "searingPain", own = true, when = Demo("demonicBrand"),
        "Demonic Brand's charges on your target. Refresh them with Searing Pain.",
        "Die Ladungen von Demonic Brand am Ziel. Sengender Schmerz erneuert sie." },
    { state = "SOUL FIRE", palette = "twist", spell = "soulFire", when = Demo("decimation"),
        "Decimation procced. Cast Soul Fire.", "Dezimierung hat ausgelöst. Wirke Seelenfeuer." },
    { state = "BRAND", palette = "wait", spell = "searingPain", own = true, when = function() return DemoOn() and not S.Has("demonicBrand") end,
        "Nothing is due. Searing Pain is ready.", "Gerade ist nichts fällig. Sengender Schmerz ist bereit." },
}, DemoOn)
S.Words("wlDestro", {
    { usual = true, state = "CONFLAG", palette = "twist", spell = "conflagrate", own = true, when = Destro("conflagrate"), "Conflagrate is ready.", "Feuersbrunst ist bereit." },
    -- Without Shadow and Flame every Shadowburn spends a Soul Shard, and the card does not advise it.
    { state = "SHADOWBURN", palette = "twist", spell = "shadowburn", cools = "conflagrate", when = Destro("shadowAndFlame", function() return not NoBurn() end),
        "Shadowburn is ready.", "Schattenbrand ist bereit." },
    { state = "WAIT", palette = "wait", spell = "shadowburn", own = true, when = function() return NoConflag() and not NoBurn() and not S.Has("shadowAndFlame") end,
        "Shadowburn with its cooldown. It costs a Soul Shard, so the tile leaves it to you.",
        "Schattenbrand mit seiner Abklingzeit. Er kostet einen Seelensplitter, deshalb überlässt ihn die Kachel dir." },
    { state = "WAIT", palette = "wait", spell = "shadowBolt", own = true, when = function() return NoConflag() and NoBurn() end,
        "Nothing is due. Keep casting Shadow Bolt.", "Gerade ist nichts fällig. Wirk weiter Schattenblitz." },
}, DestroOn)

S.Page({
    key = "wlAff", group = "warlock", name = L.WL_PAGE_AFF, module = m, order = 80, icon = S.SPEC_ICON.wlAff,
    sub = L.WL_PAGE_SUB_AFF,
    sample = AffSample,
    build = function(page, kit)
        local Lk = kit.L
        kit.Heading(page, Lk.WL_SEC_AFF, 1316697)
        kit.SegmentRow(page, "wlAff", Lk.WL_AFF_TILE, Lk.WL_AFF_TILE_TIP, 180,
            { { "auto", Lk.WL_AUTO }, { "on", Lk.WL_ON }, { "off", Lk.WL_OFF } })
        kit.ToggleRow(page, "wlAffDots", Lk.WL_AFF_DOTS, Lk.WL_AFF_DOTS_TIP)
        kit.Needs(kit.ToggleRow(page, "wlAffNightfallWrack", Lk.WL_AFF_NF_WRACK, Lk.WL_AFF_NF_WRACK_TIP), "nightfall")
    end,
})

S.Page({
    key = "wlDemo", group = "warlock", name = L.WL_PAGE_DEMO, module = m, order = 82, icon = S.SPEC_ICON.wlDemo,
    sub = L.WL_PAGE_SUB_DEMO,
    sample = DemoSample,
    build = function(page, kit)
        local Lk = kit.L
        kit.Heading(page, Lk.WL_SEC_DEMO, 1293695)
        kit.SegmentRow(page, "wlDemo", Lk.WL_DEMO_TILE, Lk.WL_DEMO_TILE_TIP, 180,
            { { "auto", Lk.WL_AUTO }, { "on", Lk.WL_ON }, { "off", Lk.WL_OFF } })
        kit.ToggleRow(page, "wlDemoBrand", Lk.WL_DEMO_BRAND, Lk.WL_DEMO_BRAND_TIP)
        kit.ToggleRow(page, "wlDemoNoPet", Lk.WL_DEMO_NOPET, Lk.WL_DEMO_NOPET_TIP)
    end,
})

S.Page({
    key = "wlDestro", group = "warlock", name = L.WL_PAGE_DESTRO, module = m, order = 84, icon = S.SPEC_ICON.wlDestro,
    sub = L.WL_PAGE_SUB_DESTRO,
    sample = DestroSample,
    build = function(page, kit)
        local Lk = kit.L
        kit.Heading(page, Lk.WL_SEC_DESTRO, 1293817)
        kit.SegmentRow(page, "wlDestro", Lk.WL_DESTRO_TILE, Lk.WL_DESTRO_TILE_TIP, 180,
            { { "auto", Lk.WL_AUTO }, { "on", Lk.WL_ON }, { "off", Lk.WL_OFF } })
        kit.ToggleRow(page, "wlDestroImmo", Lk.WL_DESTRO_IMMO, Lk.WL_DESTRO_IMMO_TIP)
        kit.Needs(kit.ToggleRow(page, "wlDestroSF", Lk.WL_DESTRO_SF, Lk.WL_DESTRO_SF_TIP), "shadowAndFlame")
    end,
})

return W
