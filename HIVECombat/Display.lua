-- Display.lua: the proc messages, drawn at the target's nameplate.
--
-- The engine draws the damage numbers itself and takes no lines from addons, so a message is an own
-- frame riding on the nameplate. It sits beside the plate, not above it: the damage numbers rise
-- through the space above and would run over it. A message is a card: the icon, a small caption over
-- the damage, every kind on one grid. Amounts are secret in
-- combat: they go through the engine's formatter into the FontString, unread, so no text width is
-- ever asked for during a fight. An amount the target's hits did not bring can come
-- from the player's own combat log line instead, shown in a field of its own (SetLine).
local _, ns = ...
if ns.legacyPresent then return end -- Migration.lua owns the paused upgrade session.
local Plain = ns.Plain
local L = ns.L

local function PlayerClass() return ns.PlayerClass and ns.PlayerClass() or nil end

local D_LAY
do
    local TOKENS = ns.UI and ns.UI.COLOR or {}
    D_LAY = {
        POOL = 6,
        COMPACT_POOL = 8,
        SLOTS = 3,
        MESSAGE_STRATA = "DIALOG",
        COMPACT_STRATA = "HIGH",
        ICON_SIZE = 34,
        SLOT_H = 66,
        FRAME_W = 200,
        -- Off-target amounts sit on the side facing their plate, a pixel away.
        COMPACT_ICON = 18,
        COMPACT_DAMAGE = 20,
        COMPACT_GAP = 5,
        COMPACT_LEAD = 5,
        COMPACT_PAD = 3,
        COMPACT_SOLID = 65,
        COMPACT_W = 87,
        COMPACT_SIDE_GAP = 6,
        COMPACT_DOCK_PAD = 8,
        COMPACT_TOP_GAP = 16,
        COMPACT_SLOT_H = 28,
        MAIN_SIZE = 29,
        WF_SIZE = 24,
        NOTE_WAIT = 0.15,
        HEAD_SIZE = 14,
        PLAIN_SIZE = 29,
        DAMAGE_SIZE = 29,
        CRIT_SCALE = 1.15,
        HEADLINE_MAX = 4,
        TEXT_GAP = 10,
        HEAD_RAISE = 6,
        AMOUNT_FOOT = -9,
        CARD_W = 190,
        CARD_SOLID = 136,
        CARD_SOLID_PAIR = 216,
        CARD_LEAD = 8,
        CARD_PAD = 12,
        CARD_DOCK_PAD = 11,    -- 3 clear of a signet
        EDGE_W = 2,
        EDGE_INSET = 2,
        CARD_INK = TOKENS.ink or { 0.055, 0.067, 0.086 },
        CARD_ALPHA = ns.UI and ns.UI.INK_ALPHA and ns.UI.INK_ALPHA.card or 0.88,
        CARD_RULE_ALPHA = 0.5,
        CARD_SHEEN_ALPHA = 0.32,
        CARD_RULE = TOKENS.rule or { 0.153, 0.180, 0.224 },
        MOVER_GOLD = TOKENS.gold or { 1.000, 0.812, 0.329 },
        MOVER_TEXT = TOKENS.goldText or { 1.000, 0.860, 0.450 },
        MOVER_HOVER = TOKENS.raised or { 0.098, 0.118, 0.153 },
        LINE_ALIGN = 10,
        SHADE = 2,
        PLUS_SIZE = 17,
        PLUS_COLOR = TOKENS.neutral or { 0.70, 0.72, 0.76 },
        SIDE_GAP = 40,
        TOP_GAP = 38,
        HOLD = 1.6,
        FADE = 0.45,
        -- Keep four clear pixels between a rising card and a new crit.
        RISE = 2,
        POP = 0.14,
        POP_FROM = 1.015,
        POP_STRONG = 1.025,
        POP_NONE = 1.00,
        FLASH = 0.32,
        SHOWN_AMOUNTS = 4,
        LINE_MAX = 4,
        PLUS_PAD = 6,
        PLUS_RAISE = 5,
        LINE_PAD = 2,
        LINE_END = 3,
        LINE_INK = 2,
        ICON_WINDFURY = "Interface\\Icons\\Spell_Nature_Windfury",
        ICON_WF_WEAPON = "Interface\\Icons\\Spell_Nature_Cyclone",
        ICON_SEAL = "Interface\\Icons\\Ability_Warrior_InnerRage",
        BADGE_SIZE = 14,
        BADGE_IN = 4,
        WRATH_SPELL = 1310735,
        ICON_WRATH_FALLBACK = "Interface\\Icons\\Spell_Holy_SealOfWrath",
        WINDFURY_COLOR = { 0.55, 0.86, 1.00 },
        EXTRA_NEUTRAL = TOKENS.neutral or { 0.70, 0.72, 0.76 },
        AMOUNT_COLOR = { 1.00, 0.95, 0.84 },
        SEAL_COLORS = {
            { 1.00, 0.84, 0.38 },
            { 1.00, 0.84, 0.38 },
            { 1.00, 0.66, 0.22 },
            { 1.00, 0.46, 0.24 },
        },
        COMMAND_COLORS = {
            { 1.00, 0.84, 0.38 },
            { 1.00, 0.66, 0.22 },
            { 1.00, 0.46, 0.24 },
        },
        MUTED_COLOR = { 0.60, 0.62, 0.68 },
        PLAIN_EDGE = { 0.69, 0.70, 0.74 },
        REST_COLOR = "|cffb0b3bc",
        REST_TINT = { 176 / 255, 179 / 255, 188 / 255 },
        REST_ICON = "|T%s:12:12:0:0:64:64:5:59:5:59|t ",
        SEPARATOR = "  |cff626a76|||r  ",
        DE_SEAL_SHORT = {
            ["Siegel der Rechtschaffenheit"] = "RECHTSCHAFFENHEIT",
            ["Siegel des Befehls"]           = "BEFEHL",
            ["Siegel des Märtyrers"]         = "MÄRTYRER",
            ["Siegel der Vergeltung"]        = "VERGELTUNG",
            ["Siegel des Blutes"]            = "BLUT",
            ["Siegel der Verderbnis"]        = "VERDERBNIS",
        },
        PURE_CASTER_PREVIEW = {
            MAGE    = { title = "COUNTERSPELL", spell = 2139,  key = "counterspell" },
            PRIEST  = { title = "SILENCE",      spell = 15487, key = "silence" },
            WARLOCK = false,
        },
        CASTER_PREVIEW_COLOR = TOKENS.cardEmber or { 1.000, 0.420, 0.478 },
    }
end

local function HitSize(size, crit)
    if not crit then return size end
    return math.ceil(size * (ns.db.critScale or D_LAY.CRIT_SCALE))
end

-- Reserve the same two margins across a stack, even on a hit that does not
-- crit. Above the default 115% the larger digits need a little more room.
local function ExtraPad(compact)
    local size = compact and D_LAY.COMPACT_DAMAGE or D_LAY.DAMAGE_SIZE
    local extra = HitSize(size, true) - math.ceil(size * D_LAY.CRIT_SCALE)
    return math.max(0, math.ceil(extra * 0.4))
end

local function SlotHeight(compact)
    return (compact and D_LAY.COMPACT_SLOT_H or D_LAY.SLOT_H) + 2 * ExtraPad(compact)
end

local wrathIcon
local function WrathIcon()
    if wrathIcon then return wrathIcon end
    local get = C_Spell and C_Spell.GetSpellTexture
    local ok, texture = false, nil
    if type(get) == "function" then ok, texture = pcall(get, D_LAY.WRATH_SPELL) end
    if ok and texture ~= nil and ns.Plain(texture) and (type(texture) == "number" or type(texture) == "string") then
        wrathIcon = texture
    else
        wrathIcon = D_LAY.ICON_WRATH_FALLBACK
    end
    return wrathIcon
end


local pool, compactPool, standIn = {}, {}, nil
local function ForEachPooled(fn)
    for i = 1, #pool do fn(pool[i]) end
    for i = 1, #compactPool do fn(compactPool[i]) end
end
local STANDIN_KEY = {}
local anchorSlots = setmetatable({}, { __mode = "k" })   -- anchor (plate or STANDIN_KEY) -> { [1..SLOTS] = frame }
local compactSlots = setmetatable({}, { __mode = "k" })  -- plate -> { [1..SLOTS] = compact frame } (opposite side)
local plateGen = setmetatable({}, { __mode = "k" })      -- plate frame -> recycle generation counter
local unitPlateCache = setmetatable({}, { __mode = "v" }) -- nameplate unit token -> last seen plate frame
local nextSeq = 0
local live = 0     -- messages on screen
-- For /hc check: the last card that came up (its kind, when, at a plate or the stand-in) and why cards were left
-- out, by reason (counts since the login). Words and counts only.
-- headPlain: captions the client would not take whole, shown as the kind and its count alone (Head).
-- subPlain: second amounts the client would not format already in the caption's part (SubFormatted refused), so the
-- caption went on with the addon's own part alone (Command's count, ×n or nothing) and the amount was left out; Head
-- then takes that plain text and headPlain stays as it is.
local cardCheck = { dropped = {}, evicted = 0, cEvicted = 0, headPlain = 0, subPlain = 0 }
local function Dropped(why) cardCheck.dropped[why] = (cardCheck.dropped[why] or 0) + 1 end

local function SamePath(path)
    if type(path) ~= "string" then return nil end
    return (path:lower():gsub("/", "\\"))
end

-- What was set while the addon's own font could still change (Media.lua, HouseFont: a font file
-- stands only a moment after a fresh start of the game), each with what was asked for it last:
-- set anew when the font has come (HouseFontRefresh).
local early = setmetatable({}, { __mode = "k" })
-- A text that takes a window's face after all (Media.lua, ns.SetBodyFont).
function ns.ForgetFont(fs) early[fs] = nil end

-- flags: "OUTLINE" unless given; the settings window sets its text without one.
-- path: the font the settings name, tried first; one that does not load falls back to the addon's own,
-- and is tried again the next time (a chosen Expressway may stand only a moment later).
local function SetFont(fs, size, flags, path, keepStatus)
    flags = flags or "OUTLINE"
    local open = ns.HouseFontOpen()
    if not open and path and fs.fontWanted ~= nil and fs._fPath == path and fs._fSize == size and fs._fFlags == flags then
        return
    end
    local own = ns.HouseFont()
    local target = path or own
    if open then
        local rec = early[fs]
        if not rec then rec = {}; early[fs] = rec end
        rec[1], rec[2] = size, flags
        rec[3] = (path and SamePath(path) ~= SamePath(own)) and path or nil
        rec[4] = keepStatus or nil
    end
    if fs.fontWanted ~= nil and fs._fPath == target and fs._fSize == size and fs._fFlags == flags then return end
    fs.bodyWanted = nil
    local actual = ns.ApplyFontFile(fs, target, size, flags)
    if actual == target then
        fs._fPath, fs._fSize, fs._fFlags = target, size, flags
        fs.fontWanted = true
    else
        fs._fPath, fs._fSize, fs._fFlags, fs.fontWanted = nil, nil, nil, nil
    end
    if (path or not ns.font) and not keepStatus then ns.font = actual or "Standard" end
end
-- Large damage figures on cards: HIVE Highway (Blue Highway Bold) is a
-- condensed street-sign typeface whose tall narrow digits look vertically stretched at large sizes, whereas
-- combat-log lines (SetLine / HIVEAmount) already use Overpass Bold. When the house font is selected,
-- render direct hit figures and "+" separators in Overpass Bold too so live lines, direct hits and
-- previews match.
local function FigureFont(font)
    local chosen = ns.db and ns.db.font
    if (chosen == nil or chosen == "own:House") and ns.BodyFont then
        local body = ns.BodyFont()
        if type(body) == "string" and body ~= "" then return body end
    end
    return font
end

ns.SetFont = SetFont

-- The addon's own font has come, or another one has: what was set before takes it now. Not in a
-- fight (the tile's texts are on the game's aura buttons): Events.lua asks again as one ends.
local earlyDue = false
function ns.HouseFontRefresh()
    if not earlyDue or (InCombatLockdown and InCombatLockdown()) then return end
    earlyDue = false
    local list = early
    early = setmetatable({}, { __mode = "k" })
    for fs, asked in pairs(list) do
        fs.fontWanted = nil
        pcall(SetFont, fs, asked[1], asked[2], asked[3], asked[4])
    end
    -- What is laid out by the width of its texts is laid out anew.
    if ns.Twist and ns.Twist.Apply then pcall(ns.Twist.Apply) end
    if ns.Hammer and ns.Hammer.Update then pcall(ns.Hammer.Update) end
    if ns.MeleeRange and ns.MeleeRange.Update then pcall(ns.MeleeRange.Update) end
    if ns.Reminders and ns.Reminders.Refresh then pcall(ns.Reminders.Refresh) end
    if ns.PullLight and ns.PullLight.root and ns.PullLight.Rebuild then pcall(ns.PullLight.Rebuild) end
    if ns.RealLoot and ns.RealLoot.RefreshFonts then pcall(ns.RealLoot.RefreshFonts) end
    if ns.Plates and ns.Plates.RefreshFonts then pcall(ns.Plates.RefreshFonts) end
    if ns.RaidAssist and ns.RaidAssist.RefreshFonts then pcall(ns.RaidAssist.RefreshFonts) end
    if ns.CombatGuard and ns.CombatGuard.RefreshFonts then pcall(ns.CombatGuard.RefreshFonts) end
    if ns.EndgameProcs and ns.EndgameProcs.RefreshFonts then pcall(ns.EndgameProcs.RefreshFonts) end
    if ns.PullOpener and ns.PullOpener.RefreshFonts then pcall(ns.PullOpener.RefreshFonts) end
    if ns.CombatTimer and ns.CombatTimer.RefreshFonts then pcall(ns.CombatTimer.RefreshFonts) end
    if ns.Consumables and ns.Consumables.RefreshFonts then pcall(ns.Consumables.RefreshFonts) end
    if ns.Trinkets and ns.Trinkets.RefreshFonts then pcall(ns.Trinkets.RefreshFonts) end
    if ns.RaidDebuffs and ns.RaidDebuffs.RefreshFonts then pcall(ns.RaidDebuffs.RefreshFonts) end
    if ns.Hunter and ns.Hunter.RefreshFonts then pcall(ns.Hunter.RefreshFonts) end
    if ns.Specs and ns.Specs.RefreshFonts then pcall(ns.Specs.RefreshFonts) end
    if ns.CheckWindow and ns.CheckWindow.RefreshFont then pcall(ns.CheckWindow.RefreshFont) end
    if ns.OptionsChanged then pcall(ns.OptionsChanged) end
    -- The movers' name tabs are as wide as their names in this font: unlocked before it came, they are laid anew, as
    -- after a drag (UI.LayMoverTabs; out of a fight, as this whole refresh).
    if ns.unlocked and ns.UI and ns.UI.LayMoverTabs then pcall(ns.UI.LayMoverTabs) end
end
function ns.HouseFontCame()
    earlyDue = true
    -- A frame on: the font is told in the middle of setting one.
    ns.After(0, ns.HouseFontRefresh)
end

-- An amount from one of the player's own combat log lines. The game hands the line over wrapped:
-- it can be set into a FontString and is drawn, but cannot be read, cut or measured by the addon.
-- So the client's own layout does the cutting, with two texts of the same line and a frame that
-- clips (the fonts, and what one alone got wrong: Media.lua):
--   amount  the line in the amount font: its raid markers, then its figures, the letters empty.
--           Only a line whose amount is its only figures is set (Media.lua, LineIsClean): what
--           was blocked, absorbed or overkill would stand beside the amount.
--   blank   the line in the blank font, never seen: it ends behind the line's raid markers, at
--           the amount's beginning or the few pixels past it that the amount font leaves free
--           before each figure (Media.lua, AMOUNT_SHIFT).
--   field   a frame that clips the amount text: from where the blank text ends, so that the
--           markers lie outside it, to where the amount text ends. No width is set or asked
--           for anywhere, so nothing can cut into the amount.
-- The amount takes the card's colour, outline and shadow. Returns the amount text; the others hang on it.
-- The push mode (Media.lua): a message's only amount from a line may have figures in
-- parentheses behind it, what was blocked, absorbed or overkill. The line is set in the push font,
-- whose "(" puts all behind it far to the right: the amount text then ends far behind the amount,
-- and the field no longer ends with it but has a width of its own (Media.lua, PUSH_FIELD) from
-- where the blank text ends. What the check asks then is "exactly one number outside
-- parentheses". At an overkill the amount is the line's, Blizzard's: the hit less the overkill.
-- Two or three amounts in a message go on as before: the second hangs on where the first ends.
local function NewLine(f)
    local field = CreateFrame("Frame", nil, f)
    field:SetClipsChildren(true)
    field:Hide()
    local fs = field:CreateFontString(nil, "OVERLAY")
    -- Override the log's inline colours only on the visible amount. The line itself stays opaque.
    fs:SetFixedColor(true)
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetShadowOffset(1, -1)
    fs:SetWordWrap(false)
    fs:Hide()
    local blank = f:CreateFontString(nil, "BACKGROUND")
    blank:SetAlpha(0)
    blank:SetWordWrap(false)
    blank:Hide()
    -- The same line in the amount font without the spaces SetLine puts behind it: it ends where the amount does (EndOf).
    local tail = f:CreateFontString(nil, "BACKGROUND")
    tail:SetAlpha(0)
    tail:SetWordWrap(false)
    tail:Hide()
    fs.field, fs.blank, fs.tail = field, blank, tail
    return fs
end

local function ShowLine(fs, shown)
    fs:SetShown(shown)
    fs.blank:SetShown(shown)
    fs.tail:SetShown(shown and not fs.push)
    fs.field:SetShown(shown)
end

-- Where a line's amount stands: its near edge at a point of another region, as any figure's
-- would. The amount font draws a figure fs.reach to the right of where it stands, so the texts
-- are hung that much further left (but for the LINE_INK the field begins into the amount),
-- and the field reaches that much past the end of its text.
-- In the push mode the texts hang by where the field begins, and mirrored the amount begins a slot
-- of figures (Media.lua, PUSH_SLOT) before its anchor: its end is not known. A shorter amount
-- stands that much further from the icon, a longer one reaches towards it; none is cut, the field
-- is as wide as nine figures. LINE_ALIGN as the right-hand amount has it: the same texts.
local function PlaceLine(fs, mirrored, region, point, x, y)
    local blank, field, tail = fs.blank, fs.field, fs.tail
    local reach = fs.reach or 0
    fs:ClearAllPoints()
    tail:ClearAllPoints()
    blank:ClearAllPoints()
    field:ClearAllPoints()
    if fs.push then
        blank:SetPoint("BOTTOMRIGHT", region, point, x - reach + D_LAY.LINE_INK - (mirrored and (fs.slot - D_LAY.LINE_ALIGN) or 0), y)
        fs:SetPoint("BOTTOMLEFT", blank, "BOTTOMLEFT", 0, 0)
        tail:SetPoint("BOTTOMLEFT", blank, "BOTTOMLEFT", 0, 0)
        field:SetPoint("TOPLEFT", blank, "TOPRIGHT", 0, D_LAY.LINE_PAD)
        field:SetPoint("BOTTOMRIGHT", blank, "BOTTOMRIGHT", fs.span, -D_LAY.LINE_PAD)
        return
    end
    if mirrored then
        -- By the end of the amount, whatever the spaces behind the drawn text are wide on this screen.
        tail:SetPoint("BOTTOMRIGHT", region, point, x - reach + D_LAY.LINE_END, y)
        blank:SetPoint("BOTTOMLEFT", tail, "BOTTOMLEFT", 0, 0)
    else
        blank:SetPoint("BOTTOMRIGHT", region, point, x - reach + D_LAY.LINE_INK, y)
        tail:SetPoint("BOTTOMLEFT", blank, "BOTTOMLEFT", 0, 0)
    end
    fs:SetPoint("BOTTOMLEFT", blank, "BOTTOMLEFT", 0, 0)
    field:SetPoint("TOPLEFT", blank, "TOPRIGHT", 0, D_LAY.LINE_PAD)
    field:SetPoint("BOTTOMRIGHT", fs, "BOTTOMRIGHT", reach + D_LAY.LINE_PAD, -D_LAY.LINE_PAD)
end

-- Where a line's amount ends as a plain figure's text would, on its right or its left: a text and how far from it.
local function EndOf(fs, left)
    if left then return fs.blank, (fs.reach or 0) - 2 end
    return fs.tail, (fs.reach or 0) - D_LAY.LINE_END + D_LAY.LINE_INK
end

-- The size a line's amount has on the screen, of what the settings make of a message.
function ns.LinePx(size)
    return ns.AmountPx(size or D_LAY.DAMAGE_SIZE) * ns.MessageScale()
end

-- A message's scale: global master scale × message Size setting.
function ns.MessageScale()
    if ns.ElementScale then return ns.ElementScale("scale") end
    return ns.db and tonumber(ns.db.scale) or 1
end

-- A common reference for the options sample and the automatic timer.
-- Real plates can move anywhere. Never read a live plate's coordinates.
ns.SAMPLE_PLATE_W = 148
function ns.SideCardInset()
    return ns.SAMPLE_PLATE_W / 2 + (D_LAY.SIDE_GAP - D_LAY.CARD_LEAD) * ns.MessageScale()
end

-- Sets a line into its field. false when the fonts cannot be had, when the line has figures
-- beside its amount or when the client refuses the text: the caller then leaves the field out,
-- as any other font would show the whole line. The setting and runtime format/font checks
-- must succeed before a combat-log amount can be drawn.
-- alone: the message's only amount from a line, the one that may have the push mode.
-- lastPush: the outermost line of a multi-line card (mirrored or non-mirrored) may fall back to push
-- mode when a normal hit line fails (blocked/absorbed/overkill), keeping tight glyph bounds for clean hits.
-- try: a no is not told in /hc check, the caller asks again.
local function ConcatText(a, b) return a .. b end
local function ReadPlateUnit(plate) return plate.namePlateUnitToken end

ns.linesSet = {}
local function SetLine(fs, text, size, alone, lastPush, try)
    if ns.DEV and ns.db.wfLines ~= true then return false end
    -- Checked at the size it has on the screen: a message drawn smaller leaves less room (Media.lua).
    local screen = ns.LinePx(size)
    local amount, blank = ns.AmountFonts(screen)
    if not amount then
        if ns.DEV then ns.Trace("AMTL", "font") end
        return false
    end
    -- Where the client lays its lines out as the push mode needs them (Media.lua, PushWhy), and
    -- otherwise as before: a line with a second number gets no amount.
    local push = false
    if alone then
        local pushed, under = ns.PushFonts(screen)
        if pushed then amount, blank, push = pushed, under, true end
    end
    local clean, framed, single = ns.LineIsClean(text, push)
    if not clean and not push and lastPush then
        local pushed, under = ns.PushFonts(screen)
        if pushed then
            local pClean, pFramed, pSingle = ns.LineIsClean(text, true)
            if pClean then
                amount, blank, push = pushed, under, true
                clean, framed, single = pClean, pFramed, pSingle
            end
        end
    end
    if ns.DEV then ns.Trace("AMTL", clean and "ok" or "layout", framed, single, push and "push" or nil) end
    -- For /hc check: how the last lines were counted, framed/alone, p for the push mode and + for one
    -- of several lines. Counts only, never the line.
    if clean or not try then
        local seen = ns.linesSet
        seen[#seen + 1] = (clean and "ok:" or "no:") .. tostring(framed) .. "/" .. tostring(single)
            .. (push and "p" or "") .. ((alone or try) and "" or "+")
        if #seen > 8 then table.remove(seen, 1) end
    end
    if not clean then return false end
    local px = ns.FontSize(amount, size)
    -- The shifted last glyph can overhang the FontString's OWN logical bounds. Extending
    -- the outer clipping frame alone does not prevent that truncation (client, 19:31).
    -- Spaces add layout room without visible ink or inspecting the protected line. Each is a pixel of the screen wide,
    -- which can be less than a unit: so many more of them. Nothing hangs on where they end.
    local reach = push and ns.PushReach(px) or ns.AmountShift(px)
    local pad = math.ceil((reach + D_LAY.LINE_PAD + D_LAY.LINE_END) / math.min(1, ns.ScreenPixel() / ns.MessageScale()))
    local wanted = (push and "push" or "amount") .. px .. "/" .. pad
    if fs.fontWanted ~= wanted then
        fs.fontWanted = nil
        fs:SetFont(amount, px, "OUTLINE")
        fs.blank:SetFont(blank, px, "OUTLINE")
        fs.tail:SetFont(amount, px, "OUTLINE")
        if SamePath(fs:GetFont()) ~= SamePath(amount) or SamePath(fs.blank:GetFont()) ~= SamePath(blank) then return false end
        fs.fontWanted, fs.push = wanted, push
        fs.reach = reach
        fs.span, fs.slot = push and ns.PushField(px) or nil, push and ns.PushSlot(px) or nil
        fs.padStr = string.rep(" ", pad)
    end
    local padded, shown = pcall(ConcatText, text, fs.padStr or "")
    if not (padded and pcall(fs.blank.SetText, fs.blank, text) and pcall(fs.tail.SetText, fs.tail, text)
        and pcall(fs.SetText, fs, shown)) then
        pcall(fs.blank.SetText, fs.blank, "")
        pcall(fs.tail.SetText, fs.tail, "")
        pcall(fs.SetText, fs, "")
        return false
    end
    return true
end

local function ClearAnchorSlot(f)
    local key, slot = rawget(f, "slotAnchor"), rawget(f, "slot")
    if not (key and slot) then return end
    local map = rawget(f, "isCompact") and compactSlots or anchorSlots
    local bucket = map[key]
    if bucket and bucket[slot] == f then
        bucket[slot] = nil
        local any = false
        for i = 1, D_LAY.SLOTS do
            if bucket[i] then any = true; break end
        end
        if not any then map[key] = nil end
    end
end

local function Release(f)
    if rawget(f, "slot") then live = live - 1 end
    f:Hide()
    ClearAnchorSlot(f)
    f.slot, f.slotAnchor, f.plate, f.plateUnit, f.payload, f.shownSeq = nil, nil, nil, nil, nil, nil
end

local function NewText(f, size)
    local fs = f:CreateFontString(nil, "OVERLAY")
    SetFont(fs, size)
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetShadowOffset(1, -1)
    fs:SetText("")
    return fs
end

-- What sets a critical amount apart beside its size (critStyle). It keeps the colour of its damage. Every piece hangs on
-- the amount by its anchors and stands by the figures, not by their text's box: how high they stand in it is known from
-- the font's size alone (FOOT, CAP), for an amount is secret in a fight and never measured. A line of the log in the push
-- mode ends nowhere the addon knows: the spark then stands behind the caption (Crit.PaintHead).
--   star   a small spark at its upper corner, as an exponent stands
--   line   a line under it
--   word   CRIT behind it
--   size   nothing but the size
ns.CRIT_STYLES = { "star", "line", "word", "size" }
local HeadColor   -- set beside the caption's other parts
local Crit = {
    -- Of the size, as the client draws Overpass (measured on a recording of 26.12.2026): a figure's foot over that of its
    -- box, its height, and how much higher than the middle it stands in a box hung by its middle.
    FOOT = 0.295, CAP = 0.715, MID = 0.075,
    WORD_W = 31, WORD_H = 14, WORD_IN = 3, STAR = 16, HEAD_FOOT = 0.21, HEAD_STAR = 11,
    -- From the end of an amount's text, right of it and left of it. The client ends the text about 5 past the last figure
    -- and begins it 2 before the first, and the spark's points fade out 3 before its own rim.
    WORD_GAP = -1, WORD_GAP_LEFT = 2, STAR_GAP = -6, STAR_GAP_LEFT = -3, HEAD_GAP = -3,
}
for i = 1, #ns.CRIT_STYLES do Crit[ns.CRIT_STYLES[i]] = true end
function Crit.Style()
    local style = ns.db and ns.db.critStyle
    return Crit[style] == true and style or "star"
end
-- An amount's font size as the client has it, and how much lower its box hangs than a normal hit's, so that both stand on
-- one line: a larger figure has a larger foot under it.
function Crit.Set(fs, px, normal)
    fs.critPx = px
    fs.critDrop = math.floor(Crit.FOOT * (px - normal) + 0.5)
    fs.critMid = math.floor(Crit.MID * px + 0.5)
end
function Crit.Drop(fs) return fs and rawget(fs, "critDrop") or 0 end
-- Beside a small icon the amounts hang by their middle: so much lower, and their figures are in the icon's middle.
function Crit.Mid(fs) return fs and rawget(fs, "critMid") or 0 end
-- The figures in their box: how far over its foot they begin, and how high they are.
function Crit.Ink(fs)
    local px = rawget(fs, "critPx") or D_LAY.DAMAGE_SIZE
    return math.floor(Crit.FOOT * px + 0.5), math.floor(Crit.CAP * px + 0.5)
end
-- The amounts of a card in one row: its figures, then its log lines. Returns the text, whether it is critical and whether
-- its end is unknown.
function Crit.At(f, figures, i)
    if i <= figures then return f.amounts[i], f.critFigures[i] == true, false end
    local fs = f.lines[i - figures]
    return fs, f.critLines[i - figures] == true, rawget(fs, "push") == true
end
-- An amount's end on its right or its left: a text, and how far from that text's own end.
function Crit.End(fs, left)
    if not rawget(fs, "tail") then return fs, 0 end
    local at, off = EndOf(fs, left)
    return at, left and off - 2 or off   -- a critical line has two spaces behind its amount, which move where it begins
end
-- The word or the spark behind an amount, where it has one: what follows in the row hangs on it. raise: its foot over the foot of a
-- normal hit's box.
function Crit.Word(f, figures, i, style)
    style = style or Crit.Style()
    if style ~= "word" and style ~= "star" or i < 1 then return nil end
    local fs, crit, push = Crit.At(f, figures, i)
    if not crit or push then return nil end
    local tag = f.critWords[i]
    if not tag then
        tag = f:CreateTexture(nil, "ARTWORK")
        tag.label = NewText(f, 12)
        tag.label:SetShadowOffset(0, 0)
        tag.label:Hide()
        tag.label:SetPoint("LEFT", tag, "LEFT", Crit.WORD_IN, 0)   -- the client ends its box a little past the last letter
        tag.label:SetTextColor(D_LAY.CARD_INK[1], D_LAY.CARD_INK[2], D_LAY.CARD_INK[3])
        f.critWords[i] = tag
    end
    local foot, high = Crit.Ink(fs)
    local star = style == "star" and ns.UI and ns.UI.SHAPE and ns.UI.SHAPE.star
    if tag.style ~= style then
        tag.style, tag.star = style, star and tag:SetTexture(star) ~= false or false
        if not tag.star then tag:SetColorTexture(1, 1, 1, 1) end
        tag:SetSize(tag.star and Crit.STAR or Crit.WORD_W, tag.star and Crit.STAR or Crit.WORD_H)
    end
    tag.gap, tag.wide = tag.star and Crit.STAR_GAP or Crit.WORD_GAP, tag.star and Crit.STAR or Crit.WORD_W
    tag.over = tag.star and foot + high + 2 - Crit.STAR or foot + math.floor((high - Crit.WORD_H) / 2 + 0.5)
    tag.raise = tag.over - Crit.Drop(fs)
    return tag
end
-- What the row is laid out by beside its lengths: which amounts have the word, and how low each hangs (Layout).
function Crit.RowKey(f, figures, lines, compact)
    local key = 0
    for i = 1, figures + lines do
        local fs = Crit.At(f, figures, i)
        local tag = Crit.Word(f, figures, i)
        key = key * 128 + (compact and Crit.Mid(fs) or Crit.Drop(fs)) * 4 + (tag and (tag.star and 2 or 1) or 0)
    end
    return key
end
function Crit.PlaceWord(f, figures, i, near, far, dir, compact, style)
    local tag = Crit.Word(f, figures, i, style)
    if not tag then return nil end
    local fs = Crit.At(f, figures, i)
    local at, off = Crit.End(fs, dir < 0)
    if rawget(fs, "tail") and dir < 0 then far = near end   -- a line's amount begins where the text of its markers ends
    local gap = off + dir * (tag.star and (dir < 0 and Crit.STAR_GAP_LEFT or Crit.STAR_GAP) or dir < 0 and Crit.WORD_GAP_LEFT or Crit.WORD_GAP)
    tag:ClearAllPoints()
    if compact then
        tag:SetPoint(near, at, far, gap, Crit.Mid(fs))
    else
        tag:SetPoint("BOTTOM" .. near, at, "BOTTOM" .. far, gap, tag.over)
    end
    return tag
end
-- A piece of a card, kept with it.
function Crit.Piece(f, key, sub, texture, color)
    local piece = f.critPieces[key]
    if not piece then
        piece = f:CreateTexture(nil, "BACKGROUND", nil, sub)
        if texture then piece:SetTexture(texture) else piece:SetColorTexture(1, 1, 1, 1) end
        f.critPieces[key] = piece
    end
    f.critShown[#f.critShown + 1] = piece
    piece:ClearAllPoints()
    piece:SetVertexColor(color[1], color[2], color[3])
    piece:Show()
    return piece
end
function Crit.Clear(f)
    for i = #f.critShown, 1, -1 do f.critShown[i]:Hide(); f.critShown[i] = nil end
    for _, tag in pairs(f.critWords) do tag:Hide(); tag.label:Hide() end
    for i = 1, D_LAY.HEADLINE_MAX do f.critFigures[i] = nil end
    for i = 1, D_LAY.LINE_MAX do f.critLines[i] = nil end
end
-- A bar under an amount, x past its figures at either end, from y0 to y1 over the foot of their box.
function Crit.Lay(piece, fs, x, y0, y1)
    local from, off = Crit.End(fs, true)
    local to, past = Crit.End(fs)
    piece:SetPoint("BOTTOMLEFT", from, rawget(fs, "tail") and "BOTTOMRIGHT" or "BOTTOMLEFT", off - x, y0)
    piece:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", past + x, y0)
    piece:SetHeight(y1 - y0)
end
-- A crit in the caption, where the seal that is up tells its own hit: the same style, small. The word has no room there, the
-- spark stands for it. HEAD_*: the caption's font in its box, as FOOT and CAP are the figures'.
function Crit.HeadStar(f, i)
    local style = Crit.Style()
    return (style == "star" or style == "word") and i % 2 == 1 and f.cap.crits[(i + 1) / 2] == true
        and ns.UI and ns.UI.SHAPE and ns.UI.SHAPE.star ~= nil
end
-- lost: a critical amount under the caption ends nowhere the addon knows. Its spark stands behind the caption's last text.
function Crit.PaintHead(f, lost)
    local cap, style = f.cap, Crit.Style()
    if style == "size" then return end
    -- Beside its icon the amount is gray: the mark has the light of a plain seal hit.
    local color = cap.icon and D_LAY.AMOUNT_COLOR or HeadColor(cap.color or D_LAY.AMOUNT_COLOR)
    local star = ns.UI and ns.UI.SHAPE and ns.UI.SHAPE.star
    local function Spark(key, fs, gap, left)
        local px = rawget(fs, "captionPx") or D_LAY.HEAD_SIZE
        local piece = Crit.Piece(f, key, 1, star, color)
        piece:SetPoint(left and "BOTTOMRIGHT" or "BOTTOMLEFT", fs, left and "BOTTOMLEFT" or "BOTTOMRIGHT", left and -gap or gap,
            math.floor(Crit.HEAD_FOOT * px + 0.5) + math.floor(Crit.CAP * px + 0.5) + 2 - Crit.HEAD_STAR)
        piece:SetSize(Crit.HEAD_STAR, Crit.HEAD_STAR)
    end
    for i = 1, cap.shown, 2 do
        if cap.crits[(i + 1) / 2] then
            local fs = cap.pieces[i]
            if Crit.HeadStar(f, i) then
                Spark("headStar" .. i, fs, Crit.HEAD_GAP)
            elseif style == "line" then
                local foot = math.floor(Crit.HEAD_FOOT * (fs.captionPx or D_LAY.HEAD_SIZE) + 0.5)
                Crit.Lay(Crit.Piece(f, "headLine" .. i, -4, nil, color), fs, 0, foot - 3, foot - 2)
            end
        end
    end
    if lost and star and cap.shown == 0 and (f.hasKind or f.hasSub) then Spark("lostStar", f.head, 1, f.hpMirrored) end
end
-- Drawn once the row stands. Returns whether a critical amount had no place for its mark (Crit.PaintHead).
function Crit.Paint(f, color, figures, lines, compact, style)
    style = style or Crit.Style()
    local lost = false
    if style == "size" then return false end
    for i = 1, figures + lines do
        local fs, crit, push = Crit.At(f, figures, i)
        if crit and push then
            lost = true
        elseif crit and style == "line" then
            local foot, gap = Crit.Ink(fs), compact and 2 or 3
            Crit.Lay(Crit.Piece(f, "under" .. i, -5, nil, { 0, 0, 0 }), fs, -1, foot - gap - 3, foot - gap + 1)
            Crit.Lay(Crit.Piece(f, "line" .. i, -4, nil, color), fs, -2, foot - gap - 2, foot - gap)
        elseif crit then
            local tag = f.critWords[i]
            if tag then
                tag:SetVertexColor(color[1], color[2], color[3])
                tag:Show()
                if not tag.star then
                    SetFont(tag.label, 12, "", ns.FontPath(ns.db.font))
                    tag.label:SetText("CRIT")
                    tag.label:Show()
                end
            end
        end
    end
    return lost
end

-- The card a class sees for its own damage, as a sample: a rogue's Death Mark or sword hit, a hunter's Raptor Strike,
-- a warrior's sword hit. nil where the seals, Windfury or an item's proc are the main card.
function ns.ClassCardSample()
    local S, db, class = ns.Specs, ns.db, PlayerClass()
    if not (S and S.Has and db) then return nil end
    local title, spell, color
    if class == "ROGUE" and S.Has("deathMark") and db.rogueDeathMark ~= false then
        title, spell = "Death Mark", 1316709
    elseif class == "HUNTER" and S.Knows("raptorStrike") ~= false and db.hunterRaptorCard ~= false then
        title, spell = "Raptor Strike", 2973
    elseif ns.ExtraAttacks and ns.ExtraAttacks.SwordSample then
        title, spell, color = ns.ExtraAttacks.SwordSample()
    end
    if not title then return nil end
    return { title = title, icon = ns.UI.SpellTexture(spell), color = color or ns.UI.ClassColor(class),
        hits = { { amount = 398, crit = true } }, crit = true, preview = true, still = true }
end

-- The colour of the main card's amounts, the same as on the stage above the settings. A paladin's is Command's, also
-- while the seal cards are off.
function ns.MainCardColor()
    local class = PlayerClass()
    if class == "PALADIN" then
        return D_LAY.COMMAND_COLORS[ns.SealPreviewKind(true) == "command" and 1 or 2]
    end
    local card = ns.ClassCardSample()
    if card then return card.color end
    if (class == "MAGE" or class == "PRIEST" or class == "WARLOCK") and ns.RaidAssist and ns.RaidAssist.ItemProcColor then
        return ns.RaidAssist.ItemProcColor()
    end
    return D_LAY.WINDFURY_COLOR
end

-- Compare styles side by side without changing the saved style or emitting
-- a card. Use the actual amount font, baseline and marks of a critical hit.
function ns.CritExample(parent, style)
    local f = CreateFrame("Frame", nil, parent)
    local base = D_LAY.DAMAGE_SIZE
    local amount = NewText(f, base)
    amount:SetText("398")
    f.amounts, f.critWords, f.critFigures, f.critLines = { amount }, {}, {}, {}
    f.critPieces, f.critShown = {}, {}
    function f:Refresh()
        local font = FigureFont(ns.FontPath(ns.db.font))
        local px = HitSize(base, true)
        local color = ns.MainCardColor()
        amount:SetTextColor(color[1], color[2], color[3])
        SetFont(amount, px, nil, font, true)
        Crit.Set(amount, ns.FontSize(font, px), ns.FontSize(font, base))
        Crit.Clear(self)
        self.critFigures[1] = true
        local tag = Crit.PlaceWord(self, 1, 1, "LEFT", "RIGHT", 1, false, style)
        local extra = tag and tag.wide + tag.gap or 0
        amount:ClearAllPoints()
        amount:SetPoint("CENTER", self, "CENTER", -math.floor(extra / 2), -Crit.Mid(amount))
        Crit.Paint(self, color, 1, 0, false, style)
    end
    return f
end

-- parent: the settings window builds its samples from the same frame the fight uses.
local function NewMessage(parent)
    local f = CreateFrame("Frame", nil, parent or UIParent)
    f:SetSize(D_LAY.FRAME_W, D_LAY.ICON_SIZE)
    f:SetFrameStrata(D_LAY.MESSAGE_STRATA)
    f:Hide()

    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(D_LAY.ICON_SIZE, D_LAY.ICON_SIZE)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    f.shade = f:CreateTexture(nil, "BACKGROUND")
    f.shade:SetColorTexture(0, 0, 0, 0.45)
    f.shade:SetPoint("TOPLEFT", f.icon, "TOPLEFT", D_LAY.SHADE - 1, -D_LAY.SHADE + 1)
    f.shade:SetPoint("BOTTOMRIGHT", f.icon, "BOTTOMRIGHT", D_LAY.SHADE + 1, -D_LAY.SHADE - 1)

    f.edge = f:CreateTexture(nil, "BORDER")
    f.edge:SetColorTexture(0, 0, 0, 1)
    f.edge:SetPoint("TOPLEFT", f.icon, "TOPLEFT", -1, 1)
    f.edge:SetPoint("BOTTOMRIGHT", f.icon, "BOTTOMRIGHT", 1, -1)

    f.flash = f:CreateTexture(nil, "OVERLAY")
    f.flash:SetAllPoints(f.icon)
    f.flash:SetColorTexture(1, 1, 1, 1)
    f.flash:SetBlendMode("ADD")
    f.flash:SetAlpha(0)

    local UI = ns.UI
    local shape = UI and UI.SHAPE
    if UI and UI.IconVignette then
        local v = UI.IconVignette(f, f.icon)
        if v then f.iconVignette = v end
    end

    -- All seal procs (AllSeals.lua): Unsealed Wrath's icon in the seal icon's corner marks a release.
    f.wrathEdge = f:CreateTexture(nil, "OVERLAY", nil, 1)
    f.wrathEdge:SetColorTexture(0, 0, 0, 1)
    f.wrathEdge:SetSize(D_LAY.BADGE_SIZE + 2, D_LAY.BADGE_SIZE + 2)
    f.wrathEdge:SetPoint("CENTER", f.icon, "BOTTOMRIGHT", -D_LAY.BADGE_IN, D_LAY.BADGE_IN)
    f.wrathEdge:Hide()
    f.wrathMark = f:CreateTexture(nil, "OVERLAY", nil, 2)
    f.wrathMark:SetSize(D_LAY.BADGE_SIZE, D_LAY.BADGE_SIZE)
    f.wrathMark:SetPoint("CENTER", f.wrathEdge, "CENTER", 0, 0)
    f.wrathMark:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.wrathMark:Hide()

    -- The card behind it all: a dark field, then its fade, a hairline along the top and, on a missed interrupt or
    -- taunt alone (payload.missCard, a warning), the edge in its colour. PlaceCard anchors the backing behind the amounts.
    f.card = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    f.card:SetColorTexture(D_LAY.CARD_INK[1], D_LAY.CARD_INK[2], D_LAY.CARD_INK[3], D_LAY.CARD_ALPHA)
    f.card:SetSize(D_LAY.CARD_SOLID, D_LAY.ICON_SIZE + 2 * D_LAY.CARD_PAD)
    if shape and shape.sheen then
        f.cardSheen = f:CreateTexture(nil, "BACKGROUND", nil, -7)
    end
    f.cardFade = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    f.cardFade:SetSize(D_LAY.CARD_W - D_LAY.CARD_SOLID, D_LAY.ICON_SIZE + 2 * D_LAY.CARD_PAD)
    f.cardRule = f:CreateTexture(nil, "BACKGROUND", nil, -6)
    f.cardRule:SetSize(D_LAY.CARD_W, 1)
    -- One mask per existing region. No extra frames or measurements and
    -- no visible change of slope where the solid background ends.
    f.smoothCard = shape and shape.cardFade and shape.cardTop and shape.sheen
        and f.cardFade:SetTexture(shape.cardFade) ~= false
        and f.cardRule:SetTexture(shape.cardFade) ~= false
        and f.cardSheen:SetTexture(shape.cardTop) ~= false or false
    if f.smoothCard then
        local ink, rule = D_LAY.CARD_INK, D_LAY.CARD_RULE
        f.cardFade:SetVertexColor(ink[1], ink[2], ink[3], D_LAY.CARD_ALPHA)
        f.cardRule:SetVertexColor(rule[1], rule[2], rule[3], D_LAY.CARD_RULE_ALPHA)
        f.cardSheen:SetVertexColor(1, 1, 1, D_LAY.CARD_SHEEN_ALPHA)
    else
        -- Updating while the game is open can leave new textures unindexed.
        f.cardFade:SetColorTexture(1, 1, 1, 1)
        f.cardRule:SetColorTexture(1, 1, 1, 1)
        if shape and shape.sheen then UI.SetShape(f.cardSheen, shape.sheen) end
    end
    f.cardEdge = f:CreateTexture(nil, "BORDER")
    f.cardEdge:SetColorTexture(1, 1, 1, 1)
    f.cardEdge:SetSize(D_LAY.EDGE_W, D_LAY.ICON_SIZE)
    f.cardEdge:Hide()

    f.main = NewText(f, D_LAY.MAIN_SIZE)
    -- The caption: one text over the damage, the kind in capitals and behind it what the message
    -- tells beside its damage, set in one go (Head). As two texts side by side, the second hung on
    -- where the first ends, COMMAND runs into its 2/3 in the client. The two parts stay texts of their own as they
    -- were set (the kind; what follows it, formatted by the engine first), never drawn: alpha 0, no place.
    f.head = NewText(f, D_LAY.HEAD_SIZE)
    f.kindText = NewText(f, D_LAY.HEAD_SIZE)
    f.kindText:SetAlpha(0)
    f.sub = NewText(f, D_LAY.HEAD_SIZE)
    f.sub:SetAlpha(0)
    -- What the head is made of (Kind, Sub, SubFormatted): a table of the addon's own, not keys on the frame.
    f.cap = { crits = {}, pieces = {}, shown = 0 }

    -- The headline of a release: one text per hit, so that a critical one can stand larger.
    -- Each hangs on the one before it; no width is ever asked for.
    f.amounts = {}
    for i = 1, D_LAY.HEADLINE_MAX do
        f.amounts[i] = NewText(f, D_LAY.DAMAGE_SIZE)
        f.amounts[i]:Hide()
    end
    -- A small neutral separator stays independent of either hit.
    f.figPluses = {}
    for i = 2, D_LAY.HEADLINE_MAX do
        f.figPluses[i] = NewText(f, D_LAY.PLUS_SIZE)
        f.figPluses[i]:Hide()
    end

    -- Amounts from the player's own combat log lines, a field each behind the figures (SetLine).
    -- They take their fonts when they are first filled: the amount font and the blank one, no other.
    f.lines = {}
    for i = 1, D_LAY.LINE_MAX do f.lines[i] = NewLine(f) end
    -- The "+" before each such field that follows an amount (as between
    -- Command's figures). Plain text of the addon's own; nothing of the line is read.
    f.pluses = {}
    for i = 1, D_LAY.LINE_MAX do
        f.pluses[i] = NewText(f, D_LAY.PLUS_SIZE)
        f.pluses[i]:Hide()
    end

    local ag = f:CreateAnimationGroup()
    ag:SetToFinalAlpha(true)
    local pop = ag:CreateAnimation("Scale")
    pop:SetDuration(D_LAY.POP)
    pop:SetSmoothing("OUT")
    local flash = ag:CreateAnimation("Alpha")
    f.flashAnim = flash
    flash:SetTarget(f.flash)
    flash:SetFromAlpha(0.8)
    flash:SetToAlpha(0)
    flash:SetDuration(D_LAY.FLASH)
    flash:SetSmoothing("OUT")
    local rise = ag:CreateAnimation("Translation")
    rise:SetOffset(0, D_LAY.RISE)
    rise:SetStartDelay(D_LAY.HOLD)
    rise:SetDuration(D_LAY.FADE)
    rise:SetSmoothing("IN")
    local fade = ag:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetStartDelay(D_LAY.HOLD)
    fade:SetDuration(D_LAY.FADE)
    ag:SetScript("OnFinished", function() Release(f) end)
    f.ag, f.pop, f.rise, f.fade = ag, pop, rise, fade
    -- Which amounts are critical, and what shows it (Crit).
    f.critFigures, f.critLines, f.critWords, f.critPieces, f.critShown = {}, {}, {}, {}, {}
    return f
end
ns.NewMessage = NewMessage

local function Acquire(compact)
    local list = compact and compactPool or pool
    local limit = compact and D_LAY.COMPACT_POOL or D_LAY.POOL
    for i = 1, #list do
        if not list[i]:IsShown() then return list[i] end
    end
    if #list < limit then
        local f = NewMessage()
        if compact then f.isCompact = true end
        list[#list + 1] = f
        return f
    end
    local oldest = list[1]
    local oldestSeq = rawget(oldest, "shownSeq") or 0
    for i = 2, #list do
        local cand = list[i]
        local seq = rawget(cand, "shownSeq") or 0
        if seq < oldestSeq then
            oldest, oldestSeq = cand, seq
        end
    end
    oldest.ag:Stop()
    Release(oldest)
    if compact then cardCheck.cEvicted = cardCheck.cEvicted + 1 else cardCheck.evicted = cardCheck.evicted + 1 end
    return oldest
end

local function FreeSlot(anchorKey, compact)
    local map = compact and compactSlots or anchorSlots
    local bucket = map[anchorKey]
    if not bucket then
        bucket = {}
        map[anchorKey] = bucket
        return 1, bucket
    end
    for i = 1, D_LAY.SLOTS do
        if not bucket[i] then return i, bucket end
    end
    local oldestSlot = 1
    local oldestSeq = rawget(bucket[1], "shownSeq") or 0
    for i = 2, D_LAY.SLOTS do
        local seq = rawget(bucket[i], "shownSeq") or 0
        if seq < oldestSeq then
            oldestSlot, oldestSeq = i, seq
        end
    end
    local f = bucket[oldestSlot]
    f.ag:Stop()
    Release(f)
    map[anchorKey] = bucket
    return oldestSlot, bucket
end

local function StandIn()
    if standIn then return standIn end
    local f = CreateFrame("Frame", "HIVECombatAnchor", UIParent)
    f:SetFrameStrata("MEDIUM")
    local ms = ns.MessageScale and ns.MessageScale() or 1
    f:SetSize(math.floor(D_LAY.FRAME_W * ms + 0.5), math.floor(26 * ms + 0.5))
    f:SetPoint("CENTER", UIParent, "CENTER", ns.db.x, ns.db.y)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    local function SaveStandInScreen(sx, sy, skipPropagate)
        ns.SetOption("x", math.floor(sx + 0.5))
        ns.SetOption("y", math.floor(sy + 0.5))
        ns.PlaceAnchor()
        if not skipPropagate and ns.UI and ns.UI.Unlock and ns.UI.Unlock.PropagateDocks then
            pcall(ns.UI.Unlock.PropagateDocks, "standIn")
        end
        if ns.UI and ns.UI.LayMoverTabs then pcall(ns.UI.LayMoverTabs) end
    end
    if ns.UI and ns.UI.Unlock and ns.UI.Unlock.Register then
        ns.UI.Unlock.Register({
            key = "standIn", label = ns.L and ns.L.ANCHOR or "Messages", frame = f, mover = f,
            scaleKey = "scale",
            getScale = function() return 1 end,
            getScreenPos = function()
                local db = ns.db or {}
                return math.floor((tonumber(db.x) or 260) + 0.5), math.floor((tonumber(db.y) or 40) + 0.5)
            end,
            setScreenPos = SaveStandInScreen,
            resetPos = function()
                ns.SetOption("x", ns.FreshOf("x"))
                ns.SetOption("y", ns.FreshOf("y"))
                ns.SetOption("scale", ns.FreshOf("scale"))
                ns.PlaceAnchor()
            end,
        })
    end
    f:SetScript("OnMouseDown", function(self)
        if self.unlocked and ns.UI and ns.UI.Unlock then ns.UI.Unlock.Select("standIn") end
    end)
    f:SetScript("OnDragStart", function(self)
        local locked = ns.UI and ns.UI.CombatLocked and ns.UI.CombatLocked() or (InCombatLockdown and InCombatLockdown() == true)
        if not self.unlocked or locked then self.dragBlocked = true; return end
        self.dragBlocked = false
        self.dragging = true
        if self.StartMoving then self:StartMoving() end
        if ns.UI and ns.UI.Unlock then ns.UI.Unlock.BeginDrag("standIn") end
    end)
    f:SetScript("OnHide", function(self)
        local was = self.dragging
        self.dragging = false
        if was then
            self.dragBlocked = true
            if ns.UI and ns.UI.Unlock then ns.UI.Unlock.EndDrag(true) end
        end
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
        if was then ns.PlaceAnchor() end
    end)
    f:SetScript("OnDragStop", function(self)
        self.dragging = false
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
        local locked = ns.UI and ns.UI.CombatLocked and ns.UI.CombatLocked() or (InCombatLockdown and InCombatLockdown() == true)
        if self.dragBlocked or not self.unlocked or locked then
            self.dragBlocked = false
            if ns.UI and ns.UI.Unlock then ns.UI.Unlock.EndDrag(true) end
            return
        end
        local sx, sy
        if ns.UI and ns.UI.Unlock then sx, sy = ns.UI.Unlock.EndDrag(false) end
        if type(sx) == "number" and type(sy) == "number" and (not ns.Plain or (ns.Plain(sx) and ns.Plain(sy))) then
            SaveStandInScreen(sx, sy)
            if ns.UI and ns.UI.Unlock then ns.UI.Unlock.RefreshToolbar() end
            return
        end
        local cx, cy = self:GetCenter()
        local ux, uy = UIParent:GetCenter()
        local P = ns.Plain
        if (not P or (P(cx) and P(cy) and P(ux) and P(uy)))
            and type(cx) == "number" and type(cy) == "number" and type(ux) == "number" and type(uy) == "number" then
            SaveStandInScreen(cx - ux, cy - uy)
        end
        if ns.UI and ns.UI.Unlock then ns.UI.Unlock.RefreshToolbar() end
    end)
    -- Unlocked, it wears the movers' chrome (UI.MoverChrome: gold fill and line, a black inner line, its name
    -- as a tab over its top-left) on a child of its own that shows only while unlocked; the frame itself is the messages'
    -- anchor and always stands. Without UI.lua (an update not yet restarted) the plain box of before.
    local UI = ns.UI
    if UI and UI.MoverChrome then
        local host = CreateFrame("Frame", nil, f)
        host:SetAllPoints(f)
        host:Hide()
        local chrome = UI.MoverChrome(host, { label = ns.L.ANCHOR, color = UI.MOVER_EDGE, handle = f, inline = true, hover = false })
        f.chromeHost, f.chrome = host, chrome
        f:SetScript("OnEnter", function(self)
            if not self.unlocked then return end
            if chrome.SetHover then chrome.SetHover(true) end
        end)
        f:SetScript("OnLeave", function()
            if chrome.SetHover then chrome.SetHover(false) end
        end)
        f:EnableMouse(false)
        standIn = f
        return f
    end
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(D_LAY.CARD_INK[1], D_LAY.CARD_INK[2], D_LAY.CARD_INK[3], 0.86)
    f.edges = {}
    for i = 1, 4 do
        local e = f:CreateTexture(nil, "BORDER")
        e:SetColorTexture(D_LAY.MOVER_GOLD[1], D_LAY.MOVER_GOLD[2], D_LAY.MOVER_GOLD[3], 0.85)
        e:Hide()
        f.edges[i] = e
    end
    f.edges[1]:SetPoint("TOPLEFT"); f.edges[1]:SetPoint("TOPRIGHT"); f.edges[1]:SetHeight(1)
    f.edges[2]:SetPoint("BOTTOMLEFT"); f.edges[2]:SetPoint("BOTTOMRIGHT"); f.edges[2]:SetHeight(1)
    f.edges[3]:SetPoint("TOPLEFT"); f.edges[3]:SetPoint("BOTTOMLEFT"); f.edges[3]:SetWidth(1)
    f.edges[4]:SetPoint("TOPRIGHT"); f.edges[4]:SetPoint("BOTTOMRIGHT"); f.edges[4]:SetWidth(1)
    f.label = f:CreateFontString(nil, "OVERLAY")
    SetFont(f.label, 12)   -- the movers' names' size (UI.lua MoverChrome)
    f.label:SetTextColor(D_LAY.MOVER_TEXT[1], D_LAY.MOVER_TEXT[2], D_LAY.MOVER_TEXT[3])
    f.label:SetPoint("CENTER")
    f.label:SetText(ns.L.ANCHOR)
    f:SetScript("OnEnter", function(self)
        if not self.unlocked then return end
        self.bg:SetColorTexture(D_LAY.MOVER_HOVER[1], D_LAY.MOVER_HOVER[2], D_LAY.MOVER_HOVER[3], 0.92)
        for i = 1, 4 do self.edges[i]:SetColorTexture(D_LAY.MOVER_GOLD[1], D_LAY.MOVER_GOLD[2], D_LAY.MOVER_GOLD[3], 1) end
        if GameTooltip and ns.L and ns.L.MOVER_DRAG_TIP then
            GameTooltip:SetOwner(self, "ANCHOR_TOP", 0, 4)
            -- Without UI.lua there is no tip set (UI.TIP): the client's own colours, none of the addon's own.
            GameTooltip:SetText(ns.L.ANCHOR)
            GameTooltip:AddLine(ns.L.MOVER_DRAG_TIP, nil, nil, nil, true)
            GameTooltip:Show()
        end
    end)
    f:SetScript("OnLeave", function(self)
        self.bg:SetColorTexture(D_LAY.CARD_INK[1], D_LAY.CARD_INK[2], D_LAY.CARD_INK[3], 0.86)
        for i = 1, 4 do self.edges[i]:SetColorTexture(D_LAY.MOVER_GOLD[1], D_LAY.MOVER_GOLD[2], D_LAY.MOVER_GOLD[3], 0.85) end
        if GameTooltip then GameTooltip:Hide() end
    end)
    f.bg:Hide()
    f.label:Hide()
    f:EnableMouse(false)
    standIn = f
    return f
end

-- Repositions the stand-in anchor from saved coordinates (used when settings are reset).
function ns.PlaceAnchor()
    if not standIn then return end
    local ms = ns.MessageScale and ns.MessageScale() or 1
    standIn:SetSize(math.floor(D_LAY.FRAME_W * ms + 0.5), math.floor(26 * ms + 0.5))
    standIn:ClearAllPoints()
    standIn:SetPoint("CENTER", UIParent, "CENTER", ns.db.x, ns.db.y)
end

-- The stand-in is where messages go while the target has no nameplate; unlocked, it shows and drags.
function ns.SetAnchorUnlocked(unlock)
    if not unlock and not standIn then return end
    local f = StandIn()
    local wasDragging = f.dragging
    f.unlocked = unlock
    if unlock then
        f.dragBlocked = false
        ns.PlaceAnchor()
    elseif wasDragging then
        f.dragging = false
        f.dragBlocked = true
    end
    if f.SetFrameStrata then f:SetFrameStrata(unlock and "DIALOG" or "MEDIUM") end
    if not unlock and f.StopMovingOrSizing then f:StopMovingOrSizing() end
    if not unlock and wasDragging then ns.PlaceAnchor() end
    f:EnableMouse(unlock)
    if f.chromeHost then
        f.chromeHost:SetShown(unlock)
        if unlock and ns.UI and ns.UI.LayMoverTabs then ns.UI.LayMoverTabs() end
        return
    end
    f.bg:SetShown(unlock)
    f.label:SetShown(unlock)
    if f.edges then
        for i = 1, 4 do f.edges[i]:SetShown(unlock) end
    end
end

-- Another frame of the addon's at the spot for messages without a nameplate, slot by slot (PullLight.lua's card).
function ns.AnchorStandIn(f, slot)
    f:ClearAllPoints()
    f:SetPoint("BOTTOM", StandIn(), "BOTTOM", 0, ((slot or 1) - 1) * SlotHeight(false))
end

local function UnitPlate(unit)
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if ok and Plain(plate) and plate then return plate end
    return nil
end
local function TargetPlate() return UnitPlate("target") end
ns.TargetPlate = TargetPlate

-- A detector may wait for the complete hit window before displaying a card.
-- Capture only identity here: no frame, visible message, anchor or measurement.
-- O(1) generation counters per plate frame and unit token replace weak-table scans on
-- NAME_PLATE_UNIT_ADDED/REMOVED while preserving exact invalidation for pre-card captures.
local unitGen = {}
local function PlateUnit(plate)
    local ok, unit = pcall(ReadPlateUnit, plate)
    if ok and Plain(unit) and type(unit) == "string" then return unit end
end
local function UnitIdentity(unit)
    if not _G.UnitGUID then return nil end
    local ok, guid = pcall(_G.UnitGUID, unit)
    if ok and Plain(guid) and type(guid) == "string" then return guid end
end
local function AnchorInvalidated(anchor)
    if not anchor then return false end
    if anchor.removed then return true end
    local plate = anchor.plate
    if plate and anchor.gen ~= nil and (plateGen[plate] or 0) ~= anchor.gen then return true end
    local unit = anchor.unit
    if unit and anchor.unitGen ~= nil and (unitGen[unit] or 0) ~= anchor.unitGen then return true end
    return false
end
ns.AnchorInvalidated = AnchorInvalidated
function ns.CaptureMessageAnchor(unit)
    local targetUnit = (Plain(unit) and type(unit) == "string" and unit ~= "") and unit or "target"
    local plate = UnitPlate(targetUnit)
    local anchor = { plate = plate }
    if plate then
        local fromPlate = PlateUnit(plate)
        local pUnit = fromPlate or (targetUnit:sub(1, 9) == "nameplate" and targetUnit or nil)
        anchor.unit, anchor.guid = pUnit, UnitIdentity(targetUnit)
        anchor.unitFromPlate = fromPlate ~= nil
        anchor.gen = plateGen[plate] or 0
        if pUnit then
            unitPlateCache[pUnit] = plate
            anchor.unitGen = unitGen[pUnit] or 0
        end
    end
    return anchor -- an absent original plate must not become the next target's
end
local function CapturedPlate(anchor, away)
    local plate = anchor.plate
    if not plate or AnchorInvalidated(anchor) then return nil end
    local ok, shown = pcall(plate.IsShown, plate)
    if not (ok and Plain(shown) and shown == true) then return nil end
    if anchor.unit then
        local pu = PlateUnit(plate)
        if anchor.unitFromPlate then
            if pu ~= anchor.unit or UnitPlate(anchor.unit) ~= plate then return nil end
        else
            if (pu and pu ~= anchor.unit) or UnitPlate(anchor.unit) ~= plate then return nil end
        end
        if anchor.guid and UnitIdentity(anchor.unit) ~= anchor.guid then return nil end
    end
    -- Even without a readable plate token, never follow a recycled frame to
    -- the new target. Returning to the original is safe only with its identity.
    if away and TargetPlate() == plate and not (anchor.guid and UnitIdentity("target") == anchor.guid) then return nil end
    return plate
end

-- The card, hung on the icon: it begins CARD_LEAD before the icon's near edge and runs away from
-- the plate, with a solid backing and a fade, mirrored on the plate's left side.
-- For long rows, the client lays out the far edge from the final rendered amount.
local CLEAR = CreateColor(D_LAY.CARD_INK[1], D_LAY.CARD_INK[2], D_LAY.CARD_INK[3], 0)
local INK = CreateColor(D_LAY.CARD_INK[1], D_LAY.CARD_INK[2], D_LAY.CARD_INK[3], D_LAY.CARD_ALPHA)
local RULE_ON = CreateColor(D_LAY.CARD_RULE[1], D_LAY.CARD_RULE[2], D_LAY.CARD_RULE[3], D_LAY.CARD_RULE_ALPHA)
local RULE_OFF = CreateColor(D_LAY.CARD_RULE[1], D_LAY.CARD_RULE[2], D_LAY.CARD_RULE[3], 0)
local SHEEN_ON = CreateColor(1, 1, 1, D_LAY.CARD_SHEEN_ALPHA)
local SHEEN_OFF = CreateColor(1, 1, 1, 0)
local function PlaceCard(f, mirrored, edge, figures, lines, compact, under)
    mirrored = mirrored == true
    compact = compact == true
    local extra = ExtraPad(compact)
    local tail, tailIsLine
    local captionEnd = not mirrored and f.cap.pieces[f.cap.shown] or f.head
    local after = D_LAY.TEXT_GAP
    local pairSolid = false
    if compact then
        -- Let the native anchor follow a wide hit on either side of the plate.
        if figures > 0 then tail = Crit.Word(f, figures, figures) or f.amounts[figures] end
    elseif figures + lines >= 2 then
        -- Keep the backing under wide pairs and crits. Both ends use the row's existing
        -- anchors so a protected amount never has to be read or measured.
        -- A pushed last line uses a fixed wide clipping field (PUSH_FIELD); do not stretch the card to it.
        if lines > 0 and rawget(f.lines[lines], "push") == true then
            if figures + lines >= 3 then
                after = 110  -- space for the final separator and the pushed amount
                if lines > 1 then tail, tailIsLine = f.lines[lines - 1].field, true
                elseif figures > 0 then tail, tailIsLine = f.amounts[figures], false end
            end
        elseif lines > 0 then
            tail, tailIsLine = f.lines[lines].field, true
        else
            tail, tailIsLine = f.amounts[figures], false
        end
        tail = tail and Crit.Word(f, figures, figures + lines) or tail
        if figures + lines == 2 then
            pairSolid = not tail
            -- Two short hits can be narrower than the seal contribution or
            -- Windfury source above. Allow that caption room before the fade.
            if f.hasSub then after = 38 end
        end
    elseif f.hasSub or (f.hasKind and #f.cap.kind > 10) then
        -- A long name, the Windfury source or a second seal's small amount
        -- can extend well beyond a single hit. Follow the caption itself.
        tail = captionEnd
    elseif figures + lines == 1 then
        tail = Crit.Word(f, figures, 1)
    end
    local word = tail ~= nil and tail == f.critWords[figures + lines] and tail or nil
    local rowEnd = figures + lines > 0 and Crit.At(f, figures, figures + lines) or nil
    -- How far the end the backing hangs on stands from a normal hit's: another size or style on the same card moves it.
    local hang = compact and (word and 0 or Crit.Mid(rowEnd)) or word and -word.raise or Crit.Drop(rowEnd)
    local lift = tail == captionEnd and tail ~= f.head and tail.captionLift or 0
    under = under == true
    local changed = f._cardMirrored ~= mirrored or f._cardCompact ~= compact or f._cardPad ~= extra or f._edgeUnder ~= under
    if changed or rawget(f, "_cardTail") ~= tail or f._cardPair ~= pairSolid or f._cardAfter ~= after or f._cardLift ~= lift
        or f._cardHang ~= hang then
        local near, far, dir = "LEFT", "RIGHT", 1
        if mirrored then near, far, dir = "RIGHT", "LEFT", -1 end
        local iconH = compact and D_LAY.COMPACT_ICON or D_LAY.ICON_SIZE
        local pad = (compact and D_LAY.COMPACT_PAD or D_LAY.CARD_PAD) + extra
        local lead = compact and D_LAY.COMPACT_LEAD or D_LAY.CARD_LEAD
        local solid = compact and D_LAY.COMPACT_SOLID or D_LAY.CARD_SOLID
        local cardW = compact and D_LAY.COMPACT_W or D_LAY.CARD_W
        local h = iconH + 2 * pad
        f.card:ClearAllPoints()
        f.card:SetSize(pairSolid and D_LAY.CARD_SOLID_PAIR or solid, h)
        if changed then
            f.cardFade:SetSize(cardW - solid, h)
            f.cardRule:SetSize(cardW, 1)
            f.wasCompact = compact or nil
        end
        f.card:SetPoint("TOP" .. near, f.icon, "TOP" .. near, -dir * lead, pad)
        if compact and tail then
            f.card:SetPoint(far, tail, far, dir * D_LAY.COMPACT_GAP, word and 0 or Crit.Mid(tail))
        elseif tail == captionEnd then
            f.card:SetPoint("TOP" .. far, tail, "TOP" .. far, dir * D_LAY.TEXT_GAP, D_LAY.CARD_PAD - D_LAY.HEAD_RAISE - lift)
        elseif tail then
            local bottom = -D_LAY.CARD_PAD - D_LAY.AMOUNT_FOOT + (word and -word.raise or (tailIsLine and D_LAY.LINE_PAD or 0) + Crit.Drop(rowEnd))
            f.card:SetPoint("BOTTOM" .. far, tail, "BOTTOM" .. far, dir * after, bottom)
        end
        if changed then
            f._cardPad = extra
            f.cardFade:ClearAllPoints()
            f.cardFade:SetPoint("TOP" .. near, f.card, "TOP" .. far, 0, 0)
            local cardSheen = rawget(f, "cardSheen")
            if cardSheen then
                cardSheen:ClearAllPoints()
                cardSheen:SetPoint("TOP" .. near, f.card, "TOP" .. near, 0, 0)
                cardSheen:SetPoint("BOTTOM" .. far, f.cardFade, "BOTTOM" .. far, 0, 0)
            end
            f.cardRule:ClearAllPoints()
            f.cardRule:SetPoint("TOP" .. near, f.card, "TOP" .. near, 0, 0)
            f.cardRule:SetPoint("TOP" .. far, f.cardFade, "TOP" .. far, 0, 0)
            f.cardEdge:ClearAllPoints()
            f._edgeUnder = under
            if under then
                f.cardEdge:SetPoint("BOTTOMLEFT", f.card, "BOTTOMLEFT", 0, 0)
                f.cardEdge:SetPoint("BOTTOMRIGHT", f.card, "BOTTOMRIGHT", 0, 0)
                f.cardEdge:SetSize(D_LAY.COMPACT_SOLID, D_LAY.EDGE_W)
            else
                f.cardEdge:SetPoint("TOP" .. near, f.card, "TOP" .. near, compact and 0 or dir * D_LAY.EDGE_INSET, compact and 0 or -pad)
                f.cardEdge:SetSize(D_LAY.EDGE_W, compact and h or iconH)
            end
            -- A gradient runs from left to right: the dark end is the near one.
            if f.smoothCard then
                local left, right = mirrored and 1 or 0, mirrored and 0 or 1
                f.cardFade:SetTexCoord(left, right, 0, 1)
                f.cardRule:SetTexCoord(left, right, 0, 1)
                cardSheen:SetTexCoord(left, right, 0, 1)
            elseif mirrored then
                f.cardFade:SetGradient("HORIZONTAL", CLEAR, INK)
                f.cardRule:SetGradient("HORIZONTAL", RULE_OFF, RULE_ON)
                if cardSheen then cardSheen:SetGradient("HORIZONTAL", SHEEN_OFF, SHEEN_ON) end
            else
                f.cardFade:SetGradient("HORIZONTAL", INK, CLEAR)
                f.cardRule:SetGradient("HORIZONTAL", RULE_ON, RULE_OFF)
                if cardSheen then cardSheen:SetGradient("HORIZONTAL", SHEEN_ON, SHEEN_OFF) end
            end
        end
        f._cardMirrored, f._cardCompact = mirrored, compact
        f._cardTail, f._cardPair, f._cardAfter, f._cardLift, f._cardHang = tail, pairSolid, after, lift, hang
    end
    if f.edgeColor ~= edge then
        f.cardEdge:SetVertexColor(edge[1], edge[2], edge[3], 1)
        f.edgeColor = edge
    end
end

-- Icon at the near end, text running away from the plate; mirrored on its left side. Over the
-- damage the caption: the kind, then what goes with it, read from left to right on either side.
-- figures: the damage is that many single figures instead of the one main text.
-- lines: and that many amounts from combat log lines behind them, each in its field.
local function Layout(f, mirrored, figures, lines, compact)
    lines = lines or 0
    mirrored = mirrored == true
    compact = compact == true
    local extra = ExtraPad(compact)
    local hasKind = f.hasKind == true
    local hasSub = f.hasSub == true
    local words = Crit.RowKey(f, figures, lines, compact)
    if f._layWords == words and f.cap.shown == 0 and f._layCaption == 0 and lines == 0 and f._layLines == 0
        and f._layMirrored == mirrored and f._layFigures == figures
        and f._layCompact == compact and f._layPad == extra and f._layHasKind == hasKind and f._layHasSub == hasSub then
        return
    end
    f._layCaption, f._layWords = f.cap.shown, words
    f._layMirrored, f._layFigures, f._layLines, f._layCompact = mirrored, figures, lines, compact
    f._layHasKind, f._layHasSub, f._layPad = hasKind, hasSub, extra
    local textGap = compact and D_LAY.COMPACT_GAP or D_LAY.TEXT_GAP
    local near, far, dir = "LEFT", "RIGHT", 1
    if mirrored then near, far, dir = "RIGHT", "LEFT", -1 end
    f.hpMirrored = mirrored
    f.icon:ClearAllPoints()
    f.icon:SetPoint(near, f, near, 0, 0)
    f.main:ClearAllPoints()
    f.main:SetJustifyH(near)
    f.head:SetJustifyH(near)
    f.main:SetShown(figures == 0 and lines == 0)
    -- The caption: one line at the icon, read from left to right on either side (mirrored it ends at the icon).
    -- Its parts keep their shown state as what was set (Kind, Sub); they are never drawn.
    f.kindText:SetShown(not compact and hasKind)
    f.sub:SetShown(not compact and hasSub)
    f.head:SetShown(not compact and (hasKind or hasSub))
    -- Keep name, count and seal icon together. Only an independently sized
    -- contribution needs extra anchors. Start at the icon on either side.
    local previous, rise = f.icon, -D_LAY.HEAD_RAISE - extra
    for i = 0, f.cap.shown do
        local index = mirrored and f.cap.shown - i or i
        local fs = index == 0 and f.head or f.cap.pieces[index]
        local lift = index == 0 and 0 or fs.captionLift
        fs:ClearAllPoints()
        -- The spark at an amount's right has its room, whichever of the two comes next there.
        local star = i > 0 and Crit.HeadStar(f, mirrored and index or index - 1) and Crit.HEAD_STAR - 5 or 0
        fs:SetPoint("TOP" .. near, previous, "TOP" .. far, dir * ((i == 0 and textGap or 4) + star), lift - rise)
        previous, rise = fs, lift
    end
    -- The damage stands on one line by its feet, a little under the icon's (compact: vertically centered on the icon).
    for i = 1, D_LAY.HEADLINE_MAX do
        local fs = f.amounts[i]
        fs:SetShown(i <= figures)
        if i <= figures then
            -- On one line by their feet: the larger figure of a crit rises above the others.
            fs:ClearAllPoints()
            if i == 1 then
                if compact then
                    fs:SetPoint(near, f.icon, far, dir * textGap, -Crit.Mid(fs))
                else
                    fs:SetPoint("BOTTOM" .. near, f.icon, "BOTTOM" .. far, dir * textGap, D_LAY.AMOUNT_FOOT - extra - Crit.Drop(fs))
                end
            else
                local plus = f.figPluses[i]
                local word = Crit.PlaceWord(f, figures, i - 1, near, far, dir, compact)
                plus:ClearAllPoints()
                if word and compact then
                    plus:SetPoint(near, word, far, dir * D_LAY.PLUS_PAD, 0)
                    fs:SetPoint(near, plus, far, dir * D_LAY.PLUS_PAD, -Crit.Mid(fs))
                elseif word then
                    plus:SetPoint("BOTTOM" .. near, word, "BOTTOM" .. far, dir * D_LAY.PLUS_PAD, D_LAY.PLUS_RAISE - word.raise)
                    fs:SetPoint("BOTTOM" .. near, plus, "BOTTOM" .. far, dir * D_LAY.PLUS_PAD, -D_LAY.PLUS_RAISE - Crit.Drop(fs))
                elseif compact then
                    plus:SetPoint(near, f.amounts[i - 1], far, dir * D_LAY.PLUS_PAD, Crit.Mid(f.amounts[i - 1]))
                    fs:SetPoint(near, plus, far, dir * D_LAY.PLUS_PAD, -Crit.Mid(fs))
                else
                    plus:SetPoint("BOTTOM" .. near, f.amounts[i - 1], "BOTTOM" .. far, dir * D_LAY.PLUS_PAD, D_LAY.PLUS_RAISE + Crit.Drop(f.amounts[i - 1]))
                    fs:SetPoint("BOTTOM" .. near, plus, "BOTTOM" .. far, dir * D_LAY.PLUS_PAD, -D_LAY.PLUS_RAISE - Crit.Drop(fs))
                end
            end
        end
        if i > 1 then f.figPluses[i]:SetShown(i <= figures) end
    end
    -- The fields of line amounts go on where the figures end, or stand in their place. Each that
    -- follows an amount has a neutral "+" before it, at
    -- PLUS_PAD from the ink on either side; the field then begins behind the "+".
    local pc = f.plusColor or D_LAY.WINDFURY_COLOR
    local baseFont, plusFont, keepPlusStatus
    if lines > 0 and (lines > 1 or figures > 0) then
        baseFont = f.main.GetFont and select(1, f.main:GetFont()) or nil
        plusFont = FigureFont(baseFont)
        keepPlusStatus = plusFont ~= baseFont
    end
    for i = 1, D_LAY.LINE_MAX do
        local fs, plus = f.lines[i], f.pluses[i]
        ShowLine(fs, i <= lines)
        local hasPlus = i <= lines and (i > 1 or figures > 0)
        plus:SetShown(hasPlus)
        if hasPlus then
            SetFont(plus, D_LAY.PLUS_SIZE, nil, plusFont, keepPlusStatus)
            plus:SetTextColor(unpack(D_LAY.PLUS_COLOR))
            plus:SetText("+")
            plus:ClearAllPoints()
        end
        if i <= lines then
            fs:SetTextColor(pc[1], pc[2], pc[3])
            local before = f.lines[i - 1]
            local word = Crit.PlaceWord(f, figures, figures + i - 1, near, far, dir, compact)
            if word then
                plus:SetPoint("BOTTOM" .. near, word, "BOTTOM" .. far, dir * D_LAY.PLUS_PAD, D_LAY.PLUS_RAISE - word.raise)
                PlaceLine(fs, mirrored, plus, "BOTTOM" .. far, dir * D_LAY.PLUS_PAD, -D_LAY.PLUS_RAISE - Crit.Drop(fs))
            elseif before then
                -- Behind the amount before it: its last figure ends its reach past the end of its
                -- text, and mirrored its first begins as far past the end of its markers.
                if mirrored then
                    local at, off = EndOf(before, true)
                    plus:SetPoint("BOTTOMRIGHT", at, "BOTTOMRIGHT", off - D_LAY.PLUS_PAD,
                        D_LAY.PLUS_RAISE + Crit.Drop(before))
                    PlaceLine(fs, true, plus, "BOTTOMLEFT", -D_LAY.PLUS_PAD, -D_LAY.PLUS_RAISE - Crit.Drop(fs))
                else
                    -- Behind the amount before it the "+" takes the same LINE_INK as the field behind it does in
                    -- PlaceLine, so that it stands as far from either amount (without it: "412+ 398").
                    local at, off = EndOf(before)
                    plus:SetPoint("BOTTOMLEFT", at, "BOTTOMRIGHT", off + D_LAY.PLUS_PAD,
                        D_LAY.PLUS_RAISE + Crit.Drop(before))
                    PlaceLine(fs, false, plus, "BOTTOMRIGHT", D_LAY.PLUS_PAD, -D_LAY.PLUS_RAISE - Crit.Drop(fs))
                end
            elseif figures > 0 then
                -- PLUS_PAD from the figure too, as between two figures (a figure
                -- leaves next to no room behind it, so the "+" stood against it).
                plus:SetPoint("BOTTOM" .. near, f.amounts[figures], "BOTTOM" .. far, dir * D_LAY.PLUS_PAD,
                    D_LAY.PLUS_RAISE + Crit.Drop(f.amounts[figures]))
                PlaceLine(fs, mirrored, plus, "BOTTOM" .. far, dir * D_LAY.PLUS_PAD, -D_LAY.PLUS_RAISE - Crit.Drop(fs))
            else
                local gap = textGap + (mirrored and 0 or D_LAY.LINE_ALIGN)
                PlaceLine(fs, mirrored, f.icon, "BOTTOM" .. far, dir * gap, D_LAY.AMOUNT_FOOT - extra - Crit.Drop(fs))
            end
        end
    end
    Crit.PlaceWord(f, figures, figures + lines, near, far, dir, compact)
    -- A count as the headline stands on the figures' foot, as they would.
    f.main:SetPoint("BOTTOM" .. near, f.icon, "BOTTOM" .. far, dir * textGap, D_LAY.AMOUNT_FOOT - extra)
    f.pop:SetOrigin(near, 0, 0)
end

-- Anchors a message to a nameplate as the settings say; false when the plate refuses the anchor.
-- Where a message in a slot hangs on the plate: its point, the plate's, and the offset in its units.
local function CompactSide()
    local pos = ns.db and ns.db.pos
    if pos == "top" then return "top" end
    -- Off-target AoE mini-cards sit opposite the main-target card stack so stacked plates never collide with Slot 2/3.
    return pos == "left" and "right" or "left"
end

local function AnchorSpec(slot, compact, dockOff)
    local db = ns.db
    if compact then
        local up = (slot - 1) * SlotHeight(true)
        local side = CompactSide()
        if side == "top" then return "BOTTOM", "TOP", 0, D_LAY.COMPACT_TOP_GAP + up end
        local gap = (dockOff and dockOff > 0) and (dockOff + D_LAY.COMPACT_DOCK_PAD) or D_LAY.COMPACT_SIDE_GAP
        if side == "left" then return "RIGHT", "LEFT", -gap, up end
        return "LEFT", "RIGHT", gap, up
    end
    local up = (slot - 1) * SlotHeight(false) + (db.oy or 0)
    local ox = db.ox or 0
    if db.pos == "top" then return "BOTTOM", "TOP", ox, D_LAY.TOP_GAP + up end
    -- Signets set to the cards' own side (Layout > Position) need more room than the cards' gap has.
    local gap = math.max(D_LAY.SIDE_GAP, (dockOff and dockOff > 0) and dockOff + D_LAY.CARD_DOCK_PAD or 0)
    if db.pos == "left" then return "RIGHT", "LEFT", -gap + ox, up end
    return "LEFT", "RIGHT", gap + ox, up
end
ns.MessageAnchor = AnchorSpec

local function Anchor(f, slot, plate, compact)
    local dockOff = 0
    local side = compact and CompactSide() or ns.db.pos ~= "top" and (ns.db.pos == "left" and "left" or "right") or "top"
    if side ~= "top" and ns.Plates and ns.Plates.SideOffset then
        local okD, off = pcall(ns.Plates.SideOffset, plate, side)
        if okD and Plain(off) and type(off) == "number" and off > 0 then
            local ms = ns.MessageScale and ns.MessageScale() or 1
            if not (Plain(ms) and type(ms) == "number" and ms > 0) then ms = 1 end
            dockOff = off / ms
        end
    end
    local point, relPoint, x, y = AnchorSpec(slot, compact, dockOff)
    f:ClearAllPoints()
    return (pcall(f.SetPoint, f, point, plate, relPoint, x, y))
end
ns.AnchorMessage = Anchor

-- A signet appeared beside a plate or left it (Plates.lua): the cards there keep clear of it.
function ns.RestackCards(plate)
    for p = 1, 2 do
        local list = p == 1 and compactPool or pool
        for i = 1, #list do
            local f = list[i]
            if f:IsShown() and rawget(f, "plate") == plate and rawget(f, "slot") then
                Anchor(f, f.slot, plate, p == 1)
            end
        end
    end
end

-- How far a message reaches, in its own units from its frame's lower left corner: the icon and the
-- card, and the caption and the damage as far as their texts go. For the settings' stage, whose
-- samples have plain sample amounts: no secret is measured here.
function ns.MessageBox(f)
    local mirrored = f.hpMirrored == true
    local compact = rawget(f, "wasCompact") == true
    local dir = mirrored and -1 or 1
    local iconSize = compact and D_LAY.COMPACT_ICON or D_LAY.ICON_SIZE
    local cardW = compact and D_LAY.COMPACT_W or D_LAY.CARD_W
    local extra = ExtraPad(compact)
    local pad = (compact and D_LAY.COMPACT_PAD or D_LAY.CARD_PAD) + extra
    local iconNear = mirrored and (compact and D_LAY.COMPACT_W or D_LAY.FRAME_W) or 0
    local iconFar = iconNear + dir * iconSize
    local cardNear = iconNear - dir * (compact and D_LAY.COMPACT_LEAD or D_LAY.CARD_LEAD)
    local x0, x1 = math.min(cardNear, cardNear + dir * cardW), math.max(cardNear, cardNear + dir * cardW)
    local y0, y1 = -pad, iconSize + pad
    local function Width(fs)
        if not (fs and fs:IsShown()) then return 0, 0 end
        local text = fs:GetText()
        if text == "" then return 0, 0 end
        local w = fs:GetStringWidth() or 0
        if w <= 0 and type(text) ~= "string" then return 0, 0 end
        local _, size = fs:GetFont()
        return w, tonumber(size) or D_LAY.DAMAGE_SIZE
    end
    -- The damage: its figures one after another, or the one main text.
    local row, tallest = 0, 0
    for i = 1, D_LAY.HEADLINE_MAX do
        local w, size = Width(f.amounts[i])
        row, tallest = row + w, math.max(tallest, size)
        local pw = Width(f.figPluses[i])
        if pw > 0 then row = row + pw + 2 * D_LAY.PLUS_PAD end
    end
    for _, tag in pairs(f.critWords) do if tag:IsShown() then row = row + tag.gap + tag.wide end end
    local mw, msize = Width(f.main)
    row, tallest = math.max(row, mw), math.max(tallest, msize)
    -- The caption: one line, the kind and what follows it.
    local caption = Width(f.head)
    -- Only the settings' plain samples are measured here.
    for i = 1, f.cap.shown do caption = caption + 4 + Width(f.cap.pieces[i]) end
    local tail = rawget(f, "_cardTail")
    if tail == f.head or (tail and tail == f.cap.pieces[f.cap.shown]) then
        caption = caption + D_LAY.TEXT_GAP + D_LAY.CARD_W - D_LAY.CARD_SOLID
    elseif tail then
        row = row + (compact and D_LAY.COMPACT_GAP + D_LAY.COMPACT_W - D_LAY.COMPACT_SOLID
            or f._cardAfter + D_LAY.CARD_W - D_LAY.CARD_SOLID)
    end
    local reach = (compact and D_LAY.COMPACT_GAP or D_LAY.TEXT_GAP) + math.max(row, caption)
    local textEnd = iconFar + dir * reach
    x0, x1 = math.min(x0, textEnd), math.max(x1, textEnd)
    -- A mini-card has no caption, and its amount stands centred on the icon.
    if compact then return x0, y0, x1, y1 end
    y1 = math.max(y1, D_LAY.ICON_SIZE + D_LAY.HEAD_RAISE + extra, D_LAY.AMOUNT_FOOT - extra + tallest)
    y0 = math.min(y0, D_LAY.AMOUNT_FOOT - extra)
    return x0, y0, x1, y1
end
ns.MESSAGE_SIZE = { D_LAY.FRAME_W, D_LAY.ICON_SIZE }
ns.COMPACT_SIZE = { D_LAY.COMPACT_W, D_LAY.COMPACT_ICON }

-- Bring the combat card into a fixed menu row. Only plain demonstration
-- hits reach this path. All spacing and fonts are the ones used in combat.
function ns.FitMessageSample(f, fade)
    local pad = D_LAY.CARD_PAD + ExtraPad(false)
    local height = D_LAY.ICON_SIZE + 2 * pad
    local corner = f.hpMirrored and "TOPRIGHT" or "TOPLEFT"
    f.icon:ClearAllPoints()
    f.icon:SetPoint(corner, f, corner, f.hpMirrored and -D_LAY.CARD_LEAD or D_LAY.CARD_LEAD, -pad)
    local x0, _, x1 = ns.MessageBox(f)
    local solid = math.ceil(x1 - x0) - (D_LAY.CARD_W - D_LAY.CARD_SOLID)
    solid = math.max(solid, D_LAY.CARD_LEAD + D_LAY.ICON_SIZE + 2 * D_LAY.TEXT_GAP + math.ceil(ns.UI.TextWidth(f.head)))
    f.card:ClearAllPoints()
    f.card:SetPoint(corner, f, corner, 0, 0)
    f.card:SetSize(solid, height)
    f.cardFade:SetSize(fade, height)
    f:SetSize(solid + fade, height)
    return solid + fade, height
end

-- A target change does not remove its plate. A delayed message keeps the
-- captured original until its actual removal, never borrowing the next target.
local function ResolvePlate(payload)
    if payload.anchor then return CapturedPlate(payload.anchor, payload.away) end
    if not payload.away then return TargetPlate() end
    return nil
end

-- Which hits are Command's (c1..c2) and which the active seal's own (r1..r2; an empty range has its
-- last before its first). The events of one frame do not tell the hits apart; their order does, and
-- it is the server's, which is not fixed: the copies mostly come first, the active seal's own hit
-- last, and where the client named the active seal first (restFirst, Detect.lua: SealFirst) the other
-- way round. Only the swing's own hits (heard): an extra attack's come behind them.
local function Parts(payload)
    local n = math.min(#payload.hits, payload.heard or #payload.hits)
    if payload.generic then return 1, n, 1, 0 end
    local rest = math.min(payload.restN or 0, n)
    if rest > 0 then
        if payload.restFirst and not payload.renderHits then return rest + 1, n, 1, rest end
        return 1, n - rest, n - rest + 1, n
    end
    local command = math.min(payload.command or 0, n)
    return 1, command, command + 1, n
end

-- Appends the amounts of hits first..last to a format and its arguments, joined by " + ". An amount
-- is secret in combat: the engine formats it, and it is never read here.
local amountFormats = { "%s" }
for n = 2, D_LAY.SHOWN_AMOUNTS do amountFormats[n] = amountFormats[n - 1] .. " + %s" end
local function Amounts(payload, first, last, parts, args, cap)
    local hits = payload.renderHits or payload.hits
    if not hits then return false end
    local count = 0
    for i = first, math.min(last, first + D_LAY.SHOWN_AMOUNTS - 1) do
        local hit = hits[i]
        if hit then
            local okFmt, formatted = pcall(BreakUpLargeNumbers, hit.amount)
            if okFmt and formatted ~= nil then
                count = count + 1
                args[#args + 1] = formatted
                cap.crits[count] = hit.crit == true
                if cap.crits[count] then cap.hasCrit = true end
            end
        end
    end
    if count == 0 then return false end
    parts[#parts + 1] = amountFormats[count]
    return true
end

local function HexRGB(r, g, b)
    return ("|cff%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

local hexCache = setmetatable({}, { __mode = "k" })
local function Hex(color)
    local cached = hexCache[color]
    if cached then return cached end
    cached = HexRGB(color[1], color[2], color[3])
    hexCache[color] = cached
    return cached
end

-- Scratch table for Windfury's single verified fallbackHit.
local fallbackHits = {}
local fallbackPayload = { hits = fallbackHits }

-- Each hit keeps the damage colour. Only the critical figure grows, never its neighbours.
-- Skips individual hits that the engine refuses to format instead of discarding valid siblings.
local function Headline(f, payload, first, last, size, color, font)
    local hits = payload.renderHits or payload.hits
    if not hits then return 0 end
    local figFont = FigureFont(font)
    local keepStatus = figFont ~= font
    local figures = math.min(last - first + 1, D_LAY.HEADLINE_MAX)
    local more = (last - first + 1) - figures
    local neutral = D_LAY.PLUS_COLOR
    local shown = 0
    local lastFs, lastFmt
    for i = 1, figures do
        local hit = hits[first + i - 1]
        if hit then
            local okFmt, formatted = pcall(BreakUpLargeNumbers, hit.amount)
            if okFmt and formatted ~= nil then
                local idx = shown + 1
                local fs = f.amounts[idx]
                -- The separator stays small even between two critical hits.
                local plus = f.figPluses[idx]
                if plus then
                    SetFont(plus, D_LAY.PLUS_SIZE, nil, figFont, keepStatus)
                    plus:SetTextColor(unpack(neutral))
                    plus:SetText("+")
                end
                SetFont(fs, HitSize(size, hit.crit), nil, figFont, keepStatus)
                Crit.Set(fs, ns.FontSize(figFont, HitSize(size, hit.crit)), ns.FontSize(figFont, size))
                fs:SetTextColor(color[1], color[2], color[3])
                if pcall(fs.SetFormattedText, fs, "%s", formatted) then
                    shown = idx
                    f.critFigures[idx] = hit.crit == true
                    lastFs, lastFmt = fs, formatted
                end
            end
        end
    end
    if lastFs and more > 0 then
        pcall(lastFs.SetFormattedText, lastFs, "%s" .. Hex(neutral) .. " +" .. more .. "|r", lastFmt)
    end
    return shown
end

-- Only an independently paired hit can identify a crit. Never inspect a log line for it.
-- If the larger size fails the client's font checks, still try the ordinary size.
local function HitLine(f, slot, payload, index, size, alone, lastPush)
    local fs, list = f.lines[slot], payload.lines
    local crit = (payload.lineCrits and payload.lineCrits[index])
        or (#list == 1 and payload.fallbackHit and payload.fallbackHit.crit)
    f.critLines[slot] = crit == true
    local scaled = HitSize(size, crit)
    -- A crit's mark needs the end of its amount: first the way that knows it, the push mode only for a line that has more
    -- figures than its amount.
    if crit and alone and Crit.Style() ~= "size" then
        for _, px in ipairs({ scaled, size }) do
            if SetLine(fs, list[index], px, false, false, true) then
                Crit.Set(fs, ns.AmountPx(px), ns.AmountPx(size))
                return true
            end
        end
    end
    if scaled ~= size and SetLine(fs, list[index], scaled, alone, lastPush) then
        Crit.Set(fs, ns.AmountPx(scaled), ns.AmountPx(size))
        return true
    end
    Crit.Set(fs, ns.AmountPx(size), ns.AmountPx(size))
    return SetLine(fs, list[index], size, alone, lastPush)
end

-- Fills the line fields with the first count of a payload's lines (texts of the player's own
-- combat log lines); returns how many it took.
-- Two-pass rescue: Pass 1 places clean lines with tight glyph bounds (no push); Pass 2 rescues
-- one deferred line (e.g. Overkill/Blocked/Absorbed) into the outermost field via push mode
-- (on either side, mirrored or not), or as a single line when all lines failed Pass 1.
local function Lines(f, payload, count, size, skip, alone)
    local shown, from = 0, skip or 0
    local limit = math.min(count, D_LAY.LINE_MAX)
    local lastIdx = math.min(from + count, from + D_LAY.LINE_MAX, #payload.lines)
    local deferred
    for i = from + 1, lastIdx do
        if HitLine(f, shown + 1, payload, i, size, alone, false) then
            shown = shown + 1
        elseif not alone then
            if not deferred then deferred = {} end
            deferred[#deferred + 1] = i
        end
    end
    if deferred and shown < limit then
        local rescueAlone = (shown == 0)
        for i = 1, #deferred do
            if HitLine(f, shown + 1, payload, deferred[i], size, rescueAlone, not rescueAlone) then
                shown = shown + 1
                break
            end
        end
    end
    return shown
end

-- The caption's two parts: the kind in capitals (Kind) and what follows it (Sub), each kept in its own text as it was
-- set, and the one line drawn of them (Head). An empty part leaves no gap, so that the other stands at the icon.
-- Between the kind and what follows: two spaces, the room the caption's parts had between them before (6).
local HEAD_SPACE = "  "
-- A kind in a class's colour too dark to read on the card's ink (under 4.5 : 1, WCAG) is drawn lighter; the card's
-- edge keeps the colour (the shaman's #0070DE, 3.9 : 1, as #4D9DF0). Others: a step at a time to white.
local HEAD_LIFT = { ["0070de"] = { 0.302, 0.616, 0.941 } }
local function Luminance(c)
    local function L1(v) return v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end
    return 0.2126 * L1(c[1]) + 0.7152 * L1(c[2]) + 0.0722 * L1(c[3])
end
local INK_LUMINANCE = Luminance(D_LAY.CARD_INK)
local function Readable(c) return (Luminance(c) + 0.05) / (INK_LUMINANCE + 0.05) >= 4.5 end
local lifted = setmetatable({}, { __mode = "k" })
HeadColor = function(c)
    if lifted[c] then return lifted[c] end
    local key = ("%02x%02x%02x"):format(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
    local out = c
    if HEAD_LIFT[key] then
        out = HEAD_LIFT[key]
    else
        local step = 0
        while not Readable(out) and step < 20 do
            step = step + 1
            local t = step * 0.05
            out = { c[1] + (1 - c[1]) * t, c[2] + (1 - c[2]) * t, c[3] + (1 - c[3]) * t }
        end
    end
    lifted[c] = out
    return out
end
ns.CardHeadColor = HeadColor

local function Kind(f, text, color)
    f.kindText:SetText(text or "")
    f.hasKind = text ~= nil and text ~= ""
    f.cap.kind = f.hasKind and text or nil
    if color then
        f.kindText:SetTextColor(color[1], color[2], color[3])
        f.cap.color = color
    end
end

-- Plain: what follows the kind as a text of the addon's own (an origin, a count): the head takes it as it is.
local function Sub(f, text)
    f.sub:SetText(text)
    f.hasSub = text ~= ""
    local cap = f.cap
    cap.format, cap.args, cap.n, cap.plain = nil, nil, 0, text
end

-- With amounts in it: the engine formats them, unread. false when it refused. plain: the part of it that is the
-- addon's own (Command's count), which the head keeps where the client refuses the whole line.
local function SubFormatted(f, plain, format, ...)
    if pcall(f.sub.SetFormattedText, f.sub, format, ...) then
        f.hasSub = true
        local cap = f.cap
        local args = cap.args
        if not args then args = {}; cap.args = args end
        local n = select("#", ...)
        for i = 1, n do args[i] = select(i, ...) end
        for i = n + 1, #args do args[i] = nil end
        cap.format, cap.n, cap.plain = format, n, plain
        return true
    end
    -- The second amount is left out (the caller falls back to Sub): /hc check counts it, as Head's own refusals.
    cardCheck.subPlain = cardCheck.subPlain + 1
    return false
end

-- A FontString has one size. When the caption itself contains a crit, keep
-- its public name, count and icon together, with one native field per hit.
-- If any field is refused, fall back to the single, normally sized caption.
local function CaptionHits(f, color, font)
    local cap = f.cap
    local n = cap.n * 2 - 1
    local tint = cap.icon and D_LAY.REST_TINT or color
    for i = 1, n do
        local fs = cap.pieces[i]
        if not fs then
            fs = NewText(f, D_LAY.HEAD_SIZE)
            fs:SetWordWrap(false)
            cap.pieces[i] = fs
        end
        local index = (i + 1) / 2
        local number = i % 2 == 1
        local size = HitSize(D_LAY.HEAD_SIZE, number and cap.crits[index])
        SetFont(fs, size, nil, font)
        fs.captionLift, fs.captionPx = math.ceil((size - D_LAY.HEAD_SIZE) / 2), size
        fs:SetTextColor(tint[1], tint[2], tint[3])
        if number then
            if not pcall(fs.SetFormattedText, fs, "%s", cap.args[index]) then
                for j = 1, i do cap.pieces[j]:Hide() end
                return false
            end
        else
            fs:SetText("+")
        end
        fs:Show()
    end
    cap.shown = n
    local prefix = cap.kind or ""
    if cap.plain then prefix = prefix .. HEAD_SPACE .. cap.plain end
    if cap.icon ~= nil and cap.icon ~= "" then
        prefix = prefix .. (cap.plain and D_LAY.SEPARATOR or HEAD_SPACE) .. cap.icon:sub(1, -2)
    elseif cap.plain and cap.icon then
        prefix = prefix .. D_LAY.SEPARATOR
    end
    f.head:SetText(prefix)
    return true
end

-- The caption as one line: the kind in its colour, then what follows it, in one SetFormattedText, so
-- that nothing in it is laid out by the width of another text. Where the client refuses it (an amount it will not
-- format), the kind and its count stand all the same: "COMMAND  2/3", never the one run into the other.
local headArgs = {}
local function Head(f, font)
    local head, cap = f.head, f.cap
    local c = HeadColor(cap.color or D_LAY.AMOUNT_COLOR)
    head:SetTextColor(c[1], c[2], c[3])
    local kind = f.hasKind and cap.kind or nil
    if not f.hasSub then
        head:SetText(kind or "")
        return
    end
    if cap.hasCrit and cap.n > 0 and (Crit.Style() ~= "size" or HitSize(D_LAY.HEAD_SIZE, true) > D_LAY.HEAD_SIZE)
        and CaptionHits(f, c, font) then return end
    local format, args, n
    if cap.format then
        format, args, n = cap.format, cap.args, cap.n
    else
        format, headArgs[1], n = "%s", cap.plain, 1
        args = headArgs
    end
    if kind then
        format = "%s" .. HEAD_SPACE .. format
        for i = n, 1, -1 do headArgs[i + 1] = args[i] end
        headArgs[1] = kind
        args, n = headArgs, n + 1
    end
    local ok = pcall(head.SetFormattedText, head, format, unpack(args, 1, n))
    if args == headArgs then
        for i = 1, n do headArgs[i] = nil end
    end
    if ok then return end
    cardCheck.headPlain = cardCheck.headPlain + 1
    local plain = cap.plain
    if plain == "" then plain = nil end
    head:SetText((kind or "") .. ((kind and plain) and HEAD_SPACE or "") .. (plain or ""))
end

-- The texts of a seal message. Returns how many figures and line amounts the damage is made of.
--   A release of Command's copies: what it did is the headline, each copy's damage a large
--   figure, a critical one larger still. Over it, small: COMMAND, the count ("2/3"), and what the
--   seal that is up did, grey behind its own icon and apart from Command's. None of three going
--   off: "0/3", muted, as the headline. The amounts cannot be added up: they are secret.
--   Copies of a seal that always hits going off: their damage in one line, the seal's name over it.
--   No Command in it: the hits counted together, as before.
-- The escaped vertical bar separates the active seal's contribution from the stored copies.
local function ShortSealName(name)
    if type(name) ~= "string" or name == "" then return nil end
    local de = D_LAY.DE_SEAL_SHORT[name]
    if de then return de end
    local short = name:gsub("^Seal of the ", ""):gsub("^Seal of ", "")
    if short == "" then return nil end
    return (ns.Upper or string.upper)(short)
end

-- The caption of a seal card: the seal's own name wherever the addon knows it (never
-- "SEALS" at the nameplate where a name can stand). English names lose
-- their "Seal of"; German damage seals use static nominative short names. Command is COMMAND,
-- as on its ordinary card, in every language. Only a seal that does damage names a card
-- (Wisdom, Light, Justice or Crusader before would put a surely wrong name on it).
local function SealCaption(seal)
    if type(seal) ~= "table" then return L.CARD_SEALS end
    if seal.chance == true then return L.CARD_COMMAND end
    local name = seal.always and ns.Plain(seal.name) and type(seal.name) == "string" and seal.name or nil
    return ShortSealName(name) or L.CARD_SEALS
end

-- A seal's name keeps one colour, however many copies went off: how many the count beside it and the figures tell.
local function TitleColor(color, colors) return color == D_LAY.MUTED_COLOR and color or colors[1] end

local sealParts, sealArgs, sealOwn = {}, {}, {}
local function ClearList(t)
    for i = #t, 1, -1 do t[i] = nil end
end
local function SetSeal(f, payload, color, font)
    if payload.kill or payload.uncounted then
        -- Proven own Holy amounts, with no claim about their count. Their seal is the
        -- positively named hit's, or the release's when the split is uncertain.
        -- The client formats the same opaque inputs as on a normal card.
        Kind(f, SealCaption(payload.amountSeal or payload.sourceSeal), D_LAY.PLAIN_EDGE)
        -- Same card as during the fight; uncertainty removes the split/count,
        -- not a separate visual treatment for a killing blow.
        Sub(f, "")
        local figures = Headline(f, payload, 1, #payload.hits, D_LAY.DAMAGE_SIZE, color, font)
        if figures == 0 then f.main:SetText("") end
        return figures, 0
    end
    if payload.plain then
        -- The copies as the headline; the active seal's own hit in the caption with its small icon,
        -- as in a release of Command's copies. Command's proc comes after the copies, unless the
        -- client named it first (Detect.lua, Classify).
        local n = math.min(#payload.hits, payload.heard or #payload.hits)
        local own = math.min(payload.own or 0, n)
        local ownFirst = payload.ownFirst and not payload.renderHits
        local o1 = ownFirst and 1 or n - own + 1
        local h1 = ownFirst and own + 1 or 1
        local figures = Headline(f, payload, h1, h1 + n - own - 1, D_LAY.PLAIN_SIZE, color, font)
        if figures == 0 then f.main:SetText("") end
        -- The seal whose copies these are, where it is known.
        local name = Plain(payload.name) and type(payload.name) == "string" and payload.name or nil
        local short = ShortSealName(name)
        Kind(f, short or (payload.single and L.CARD_SEALS) or nil, D_LAY.PLAIN_EDGE)
        if own > 0 then
            ClearList(sealParts); ClearList(sealArgs)
            if Amounts(payload, o1, o1 + own - 1, sealParts, sealArgs, f.cap) then
                local icon = payload.rest and D_LAY.REST_ICON:format(tostring(payload.rest)) or ""
                f.cap.icon = icon
                if SubFormatted(f, nil, icon .. D_LAY.REST_COLOR .. sealParts[1] .. "|r", unpack(sealArgs, 1, #sealArgs)) then
                    ClearList(sealParts); ClearList(sealArgs)
                    return figures, 0
                end
            end
            ClearList(sealParts); ClearList(sealArgs)
        end
        -- No proc of Command among them: how many, beside the seal's name.
        -- More than three cannot all be copies (the server keeps three): no count then.
        if figures > 1 and figures <= 3 and name then
            Sub(f, D_LAY.REST_COLOR .. "×" .. figures .. "|r")
        else
            Sub(f, "")
        end
        return figures, 0
    end
    local c1, c2, r1, r2 = Parts(payload)
    ClearList(sealParts); ClearList(sealArgs)
    local figures, lines = 0, 0
    local counted   -- Command's count as the caption has it: what stands of it where the client refuses the rest
    if payload.generic then
        -- Copies of no counted seal: the seal before names them where it is known. Not the
        -- one up: its name on another seal's copies would be wrong.
        Kind(f, SealCaption(payload.sourceSeal), TitleColor(color, D_LAY.SEAL_COLORS))
        f.main:SetText("×" .. payload.count)
        if c2 >= c1 then Amounts(payload, c1, c2, sealParts, sealArgs, f.cap) end
    else
        Kind(f, L.CARD_COMMAND, TitleColor(color, D_LAY.COMMAND_COLORS))
        local count = payload.stacks and (payload.command .. "/" .. payload.stacks) or ("×" .. payload.command)
        -- All seal procs: Command's lone proc while it is up is one hit, no count beside it.
        if payload.single then count = "" end
        if c2 >= c1 then figures = Headline(f, payload, c1, c2, D_LAY.DAMAGE_SIZE, color, font) end
        -- Copies whose own hit on the target never came (the target died of the release): their
        -- amounts from their lines, behind the figures of those that did.
        if payload.lines then
            local missing = math.min(#payload.lines, (payload.command or 0) - math.max(0, c2 - c1 + 1))
            -- The active seal's own hit that came only as a line is the first line: not a copy's.
            local skip = payload.restFirst and math.max(0, (payload.restN or 0) - (r2 - r1 + 1)) or 0
            if missing > 0 then lines = Lines(f, payload, missing, D_LAY.DAMAGE_SIZE, skip, missing == 1 and figures == 0) end
        end
        if figures > 0 or lines > 0 then
            if count ~= "" then
                counted = payload.stacks and (Hex(color) .. payload.command .. "|r" .. D_LAY.REST_COLOR .. "/" .. payload.stacks .. "|r")
                    or (Hex(color) .. count .. "|r")
                sealParts[#sealParts + 1] = counted
            end
        else
            f.main:SetText(count)
        end
    end
    if r2 >= r1 then
        ClearList(sealOwn)
        if Amounts(payload, r1, r2, sealOwn, sealArgs, f.cap) then
            local icon = payload.rest and D_LAY.REST_ICON:format(tostring(payload.rest)) or ""
            f.cap.icon = icon
            sealParts[#sealParts + 1] = icon .. D_LAY.REST_COLOR .. sealOwn[1] .. "|r"
        end
        ClearList(sealOwn)
    end
    if #sealParts == 0 or not SubFormatted(f, counted, table.concat(sealParts, D_LAY.SEPARATOR), unpack(sealArgs, 1, #sealArgs)) then
        Sub(f, counted or "")
    end
    ClearList(sealParts); ClearList(sealArgs)
    return figures, lines
end

-- Spec card filler (Specs.lua, S.Card): own word, colour and lines/headline, or plain text.
local function FillSpec(f, payload, font)
    local compact = payload.compact == true
    local color = payload.color or D_LAY.AMOUNT_COLOR
    local edge = color
    local hasIcon = payload.icon ~= nil
    f.icon:SetTexture(hasIcon and payload.icon or nil)
    SetFont(f.main, payload.textSize or (compact and D_LAY.COMPACT_DAMAGE or D_LAY.MAIN_SIZE), nil, font)
    if compact then
        Kind(f, nil)
        Sub(f, "")
    else
        Kind(f, payload.title and (ns.Upper or string.upper)(payload.title) or nil, color)
        Sub(f, payload.sub and (D_LAY.REST_COLOR .. payload.sub .. "|r") or "")
    end
    local dmgSize = compact and D_LAY.COMPACT_DAMAGE or D_LAY.DAMAGE_SIZE
    local lines, figures, strong, triedHeadline = 0, 0, false, false
    if payload.lines and #payload.lines > 0 then
        lines = Lines(f, payload, #payload.lines, dmgSize, nil, #payload.lines == 1)
    elseif payload.hits and #payload.hits > 0 then
        triedHeadline = true
        figures = Headline(f, payload, 1, #payload.hits, dmgSize, color, font)
        if payload.strong or payload.crit then strong = true end
    end
    if lines == 0 and figures == 0 then
        if payload.text then
            f.main:SetText(payload.text)
        else
            if not payload.preview then return false, triedHeadline and "headline" or nil end
            f.main:SetText("")
        end
    end
    if payload.muted then color = D_LAY.MUTED_COLOR end
    return true, color, edge, strong, figures, lines, hasIcon
end

-- Windfury / Extra Attack card filler.
local function FillWindfury(f, payload, font)
    local unnamed = payload.named == false
    local own = unnamed and D_LAY.EXTRA_NEUTRAL or D_LAY.WINDFURY_COLOR
    local edge, color = own
    local label = unnamed and L.CARD_EXTRA or "Windfury"
    local count = (payload.count or 0) > 1 and ("|cffffffff×" .. payload.count .. "|r") or ""
    local class = PlayerClass()
    local origin = payload.named ~= false and (payload.family == "weapon" and "weapon"
        or (payload.family == "totem" or (class and class ~= "SHAMAN")) and "totem") or nil
    if origin then
        count = D_LAY.REST_COLOR .. L["CARD_WF_" .. origin:upper()] .. "|r" .. (count ~= "" and (" " .. count) or "")
    end
    -- A card that does not say Windfury does not picture it either.
    local plain = unnamed and ns.ExtraAttacks and ns.ExtraAttacks.UnnamedIcon and ns.ExtraAttacks.UnnamedIcon()
    f.icon:SetTexture(plain or origin == "weapon" and D_LAY.ICON_WF_WEAPON or D_LAY.ICON_WINDFURY)
    SetFont(f.main, D_LAY.WF_SIZE, nil, font)
    Kind(f, (ns.Upper or string.upper)(label), own)
    local hits, lines, figures, note = payload.hits, 0, 0, false
    local fromLines = payload.lines and #payload.lines > 0
    if fromLines then
        lines = Lines(f, payload, #payload.lines, D_LAY.DAMAGE_SIZE, nil, #payload.lines == 1)
    end
    if lines == 0 and not fromLines and hits and #hits > 0 then
        figures = Headline(f, payload, 1, #hits, D_LAY.DAMAGE_SIZE, own, font)
    end
    if lines == 0 and figures == 0 and payload.fallbackHit then
        fallbackHits[1] = payload.fallbackHit
        figures = Headline(f, fallbackPayload, 1, 1, D_LAY.DAMAGE_SIZE, own, font)
        fallbackHits[1] = nil
    end
    if figures > 0 or lines > 0 then
        color = own
        Sub(f, count)
    elseif payload.reason then
        f.main:SetText(L["WF_" .. string.upper(payload.reason)] or L.WF_AVOIDED)
        Sub(f, count)
        color = D_LAY.MUTED_COLOR
    else
        color = D_LAY.MUTED_COLOR
        f.main:SetText(label .. ((payload.count or 0) > 1 and (" ×" .. payload.count) or ""))
        Kind(f, nil)
        Sub(f, "")
        note = true
    end
    return color, edge, figures, lines, note
end

-- Seal release card filler.
local function FillSeal(f, payload, quiet, font)
    f.icon:SetTexture((payload.amountSeal and payload.amountSeal.icon) or payload.icon or D_LAY.ICON_SEAL)
    local size, strong, color = D_LAY.MAIN_SIZE, false
    if quiet then
        color = D_LAY.MUTED_COLOR
    elseif payload.plain or payload.kill or payload.uncounted then
        color, size = D_LAY.AMOUNT_COLOR, D_LAY.PLAIN_SIZE
    elseif payload.generic then
        color = D_LAY.SEAL_COLORS[math.min(payload.count, #D_LAY.SEAL_COLORS)]
        strong = payload.crit == true or payload.count >= 3
    else
        color = D_LAY.COMMAND_COLORS[math.max(1, math.min(payload.command, #D_LAY.COMMAND_COLORS))]
        size = D_LAY.DAMAGE_SIZE
        local c1, c2 = Parts(payload)
        local crit = false
        local hits = payload.renderHits or payload.hits
        for i = c1, c2 do crit = crit or (hits[i] and hits[i].crit == true) end
        strong = crit or payload.command >= 2
    end
    local edge = ((payload.plain or payload.kill or payload.uncounted) and not quiet) and D_LAY.PLAIN_EDGE or color
    SetFont(f.main, size, nil, font)
    local figures, lines = SetSeal(f, payload, color, font)
    return color, edge, strong, figures, lines
end

-- Texts, icon and colour of a message, and the animation from its start. Also run on a message
-- that is already up when its burst gets another hit: it counts up where it stands.
-- payload.still: a sample in the settings window, which stays as it is.
local function Fill(f, kind, payload)
    local strong, figures, lines, color, edge = false
    local windfury = kind == "windfury"
    local quiet = payload.whiff == true or payload.again == true
    local compact = payload.compact == true
    local mirrored = compact and (CompactSide() == "left") or (not compact and ns.db.pos == "left")
    local font = ns.FontPath(ns.db.font)
    local cap = f.cap
    for i = 1, cap.shown do cap.pieces[i]:Hide() end
    cap.shown, cap.hasCrit, cap.icon = 0, false, nil
    Crit.Clear(f)
    SetFont(f.head, D_LAY.HEAD_SIZE, nil, font)
    SetFont(f.sub, D_LAY.HEAD_SIZE, nil, font)
    SetFont(f.kindText, D_LAY.HEAD_SIZE, nil, font)
    f.icon:SetDesaturated(kind == "seal" and payload.whiff == true)
    if kind == "seal" and payload.unsealed == true then
        f.wrathMark:SetTexture(WrathIcon())
        f.wrathMark:Show(); f.wrathEdge:Show()
    else
        f.wrathMark:Hide(); f.wrathEdge:Hide()
    end
    local note, hasIcon = false, true
    if kind == "spec" then
        local okSpec, c, e, s, fig, ln, ico = FillSpec(f, payload, font)
        if not okSpec then Release(f); return false, c end
        color, edge, strong, figures, lines, hasIcon = c, e, s, fig, ln, ico
    elseif windfury then
        color, edge, figures, lines, note = FillWindfury(f, payload, font)
    else
        color, edge, strong, figures, lines = FillSeal(f, payload, quiet, font)
    end
    if ns.DEV and windfury then
        ns.Trace("WFD", note and "note" or (payload.reason and not (lines > 0 or figures > 0) and payload.reason) or "amount",
            lines, figures, payload.lines and #payload.lines or 0)
    end
    -- A missed extra attack waits for the way it missed (Detect.lua): no note meanwhile.
    if note and not payload.preview and not (ns.DEV and payload.settled and not payload.awaiting) then
        Release(f)
        -- Development shows the note once the amount had its time to come, and only then.
        if ns.DEV and not payload.settleDue then
            payload.settleDue = true
            ns.After(D_LAY.NOTE_WAIT, function()
                local shown = payload.frame
                if shown and shown.payload == payload and shown:IsShown() then return end
                payload.settled = true
                ns.Emit(kind, payload)
            end)
        end
        return false
    end
    local iconSize = compact and D_LAY.COMPACT_ICON or D_LAY.ICON_SIZE
    f:SetSize(compact and D_LAY.COMPACT_W or D_LAY.FRAME_W, iconSize)
    f.icon:SetShown(hasIcon)
    f.edge:SetShown(hasIcon)
    f.shade:SetShown(hasIcon)
    local iconVignette = rawget(f, "iconVignette")
    if iconVignette then iconVignette:SetShown(hasIcon) end
    f.icon:SetSize(hasIcon and iconSize or 0.001, iconSize)
    -- A window's still sample of a miss is known by the ember only a miss has.
    local ember = ns.UI and ns.UI.COLOR and ns.UI.COLOR.cardEmber
    f.cardEdge:SetShown(compact or payload.missCard == true or (payload.still == true and ember ~= nil and payload.color == ember))
    f.plusColor = color
    Head(f, font)
    Layout(f, mirrored, figures, lines, compact)
    PlaceCard(f, mirrored, edge, figures, lines, compact, compact and CompactSide() == "top")
    f.main:SetTextColor(color[1], color[2], color[3])
    -- A message with an amount from a line neither jumps nor rises: whether a field's frame
    -- (NewLine) moves with an animation of the message has not been seen, and where it does not,
    -- a line's raid marker would stand in the field for the length of the jump.
    local still = windfury or (lines or 0) > 0 or ns.db.softMotion == false
    local from = (quiet or still) and D_LAY.POP_NONE or (strong and D_LAY.POP_STRONG or D_LAY.POP_FROM)
    f.pop:SetScaleFrom(from, from)
    f.pop:SetScaleTo(1, 1)
    f.rise:SetOffset(0, still and 0 or (compact and 1 or D_LAY.RISE))
    -- Retain the short flash for missed interrupts and taunts even when ordinary cards stay still.
    local noFlash = quiet or (windfury and figures == 0 and lines == 0) or (ns.db.softMotion == false and not payload.missCard)
    f.flashAnim:SetFromAlpha(noFlash and 0 or (payload.missCard and 0.8 or 0.4))
    local lost = Crit.Paint(f, color, figures, lines or 0, compact)
    if not compact then Crit.PaintHead(f, lost) end
    local hold = ns.db.hold or D_LAY.HOLD
    f.rise:SetStartDelay(hold)
    f.fade:SetStartDelay(hold)
    f:SetAlpha(1)
    f:Show()
    f.ag:Stop()
    if not payload.still then f.ag:Play() end
    return true
end
ns.FillMessage = Fill

-- Last public boundary, also checked again when a seal sound is due.
-- A confirmed Windfury proc keeps its sound without borrowing a log amount.
local function LogAllows(payload)
    if payload.preview or payload.noLog then return true end
    if ns.LogStatus then return ns.LogStatus(payload.logProof) == nil end
    return not payload.logProof or ns.LogProofValid(payload.logProof)
end
function ns.HideLogMessages()
    ForEachPooled(function(f)
        local payload = rawget(f, "payload")
        if payload and not payload.preview and f:IsShown() then Release(f) end
    end)
end
local previewGeneration = 0
local previewSpot = nil
function ns.HidePreviewMessages()
    previewGeneration = previewGeneration + 1
    previewSpot = nil
    ForEachPooled(function(f)
        local payload = rawget(f, "payload")
        if payload and payload.preview and f:IsShown() then Release(f) end
    end)
end

-- A collision-free position nearest the requested point is either at
-- that point or flush with a screen or obstacle edge on each axis.
-- Try the usual gutter first. Only a crowded screen can lose that space.
local function PreviewSpace(cx, by, hw, hh, l, b, r, t, obs)
    local minX, maxX = math.ceil(-hw + l), math.floor(hw - r)
    local minY, maxY = math.ceil(-hh + b), math.floor(hh - t)
    if minX > maxX then minX, maxX = (l - r) / 2, (l - r) / 2 end
    if minY > maxY then minY, maxY = (b - t) / 2, (b - t) / 2 end
    local x0, y0 = math.max(minX, math.min(maxX, cx)), math.max(minY, math.min(maxY, by))
    local function area(x, y, gap)
        local total = 0
        for i = 1, #obs do
            local o = obs[i]
            local dx = math.min(x + r, o[3] + gap) - math.max(x - l, o[1] - gap)
            if dx > 0 then
                local dy = math.min(y + t, o[4] + gap) - math.max(y - b, o[2] - gap)
                if dy > 0 then total = total + dx * dy end
            end
        end
        return total
    end
    if area(x0, y0, 12) == 0 then return x0, y0 end
    local xs, ys = { x0, minX, maxX }, { y0, maxY, minY }
    local bestX, bestY = x0, y0
    for gap = 12, 0, -12 do
        local nx, ny = 3, 3
        for i = 1, #obs do
            local o = obs[i]
            local left, right = math.floor(o[1] - gap - r), math.ceil(o[3] + gap + l)
            local up, down = math.ceil(o[4] + gap + b), math.floor(o[2] - gap - t)
            if left >= minX and left <= maxX then nx = nx + 1; xs[nx] = left end
            if right >= minX and right <= maxX then nx = nx + 1; xs[nx] = right end
            if up >= minY and up <= maxY then ny = ny + 1; ys[ny] = up end
            if down >= minY and down <= maxY then ny = ny + 1; ys[ny] = down end
        end
        local least, distance = math.huge, math.huge
        for i = 1, nx do
            local x = xs[i]
            for j = 1, ny do
                local y = ys[j]
                local d = math.abs(x - cx) + math.abs(y - by)
                if least > 0 or d < distance then
                    local covered = area(x, y, gap)
                    if covered < least or (covered == least and d < distance) then
                        bestX, bestY, least, distance = x, y, covered, d
                    end
                end
            end
        end
        if least == 0 then break end
    end
    return bestX, bestY
end

-- A preview can reuse any combat frame. Never measure its text, even
-- for a sample. Reserve the full two-hit backing (including its fade)
-- and room for the entrance and rise of both cards in the stack.
local function PreviewStandInPos(ms, slots)
    if previewSpot and previewSpot.gen == previewGeneration then
        return previewSpot.cx, previewSpot.by, previewSpot.moved
    end
    local db = ns.db or {}
    local cx = tonumber(db.x) or 260
    local by = (tonumber(db.y) or 40) - math.floor(13 * ms + 0.5)
    local obs = ns.Specs and ns.Specs.PreviewObstacles and ns.Specs.PreviewObstacles() or {}
    local sw, sh = UIParent and UIParent.GetWidth and UIParent:GetWidth(), UIParent and UIParent.GetHeight and UIParent:GetHeight()
    local hw = (Plain(sw) and type(sw) == "number" and sw >= 480) and (sw / 2 - 8) or 632
    local hh = (Plain(sh) and type(sh) == "number" and sh >= 320) and (sh / 2 - 8) or 352
    local near = D_LAY.FRAME_W / 2 + D_LAY.CARD_LEAD
    local far = D_LAY.CARD_SOLID_PAIR + (D_LAY.CARD_W - D_LAY.CARD_SOLID) - near
    local left, right = near * D_LAY.POP_STRONG, far * D_LAY.POP_STRONG
    if db.pos == "left" then left, right = right, left end
    local pad = D_LAY.CARD_PAD + ExtraPad(false)
    local top = (slots - 1) * SlotHeight(false) + D_LAY.ICON_SIZE + pad + D_LAY.RISE
    local x, y = PreviewSpace(cx, by, hw, hh, left * ms, pad * ms, right * ms, top * ms, obs)
    local moved = x ~= cx or y ~= by
    previewSpot = { gen = previewGeneration, cx = x, by = y, moved = moved }
    return x, y, moved
end

function ns.RevokeMessage(payload)
    if not payload then return false end
    local f = payload.frame
    if f and rawget(f, "payload") == payload then
        f.ag:Stop()
        Release(f)
        return true
    end
    return false
end

function ns.HideDisabledMessages()
    ForEachPooled(function(f)
        local payload = rawget(f, "payload")
        if payload and f:IsShown() and not ns.CardOn(payload) then Release(f) end
    end)
end

-- Seals can count up over several frames. Decide their sound only after the detector's
-- accepted hit window; Windfury still sounds on the next frame. Visuals never wait for this.
local function QueueSound(kind, payload)
    local db = ns.db
    -- A spec feature's card plays its own sound where it has one (Specs.lua, S.Sound).
    if kind == "spec" then return end
    if payload.kill or payload.silent or payload.sounded or payload.soundQueued or not ns.ProcsOn(db) then return end
    -- Sounds are for copies of Command going off. Copies of a seal that always hits are none,
    -- and Command's own proc landing with them is none either.
    if kind == "seal" and payload.plain then return end
    if kind == "seal" and not ns.ProcListening("seals") then return end
    if kind == "windfury" then
        if payload.confirmed ~= true and not payload.preview then return end
        if db.sndWindfury == "none" then return end
    elseif db.sndSeal1 == "none" and db.sndSeal2 == "none" and db.sndSeal3 == "none" then
        return
    end
    local proof = kind == "seal" and ns.CaptureLogProof and ns.CaptureLogProof()
    payload.soundQueued = true
    local delay = kind == "seal" and payload.soundAt and math.max(0, payload.soundAt - ns.Now()) or 0
    ns.After(delay, function()
        payload.soundQueued, payload.sounded = nil, true
        -- A reset or disabling the event while queued cancels the old sound.
        if ns.db ~= db or not ns.ProcsOn(db) or payload.silent then return end
        if kind == "seal" and (not ns.ProcListening("seals") or payload.plain or payload.lone or not LogAllows(payload)
            or (proof and not ns.LogProofValid(proof))) then return end
        if kind == "windfury" and not ns.ProcListening("windfury") then return end
        local setting = ns.SoundSetting(kind, payload.command)
        if setting then ns.PlaySoundKey(db[setting]) end
    end)
end
-- Detect can also queue a sound directly. Within Emit the seal has already
-- passed the same gate. A delayed sound always checks again when it fires.
function ns.QueueSound(kind, payload)
    if kind ~= "seal" or LogAllows(payload) then QueueSound(kind, payload) end
end

local function Show(kind, payload)
    -- An unconfirmed extra swing may get its Totem event later. Check on every
    -- update; the payload's sounded/queued flags still guarantee one sound.
    QueueSound(kind, payload)
    if kind ~= "seal" and not LogAllows(payload) then
        -- Only a frame that still shows this payload: a card that faded gave its frame back to the
        -- pool, and another card may stand in it now.
        local f = payload.frame
        if f and f.payload == payload then Release(f) end
        Dropped("log")
        return
    end
    local f = payload.frame
    if f and f.payload == payload and f:IsShown() then
        Fill(f, kind, payload)
        return
    end
    local compact = payload.compact == true
    local plate = ResolvePlate(payload)
    if payload.noStandIn and not plate then Dropped("noPlate"); return end
    f = Acquire(compact)
    f.payload, payload.frame = payload, f
    f:SetScale(ns.MessageScale())
    -- A preview is asked for with the settings open: it has to show above them.
    -- Compact off-target cards sit one stratum below main-target cards so a passing mob never covers the main stack.
    f:SetFrameStrata(payload.preview and "TOOLTIP" or (compact and D_LAY.COMPACT_STRATA or D_LAY.MESSAGE_STRATA))
    local okFill, dropWhy = Fill(f, kind, payload)
    if okFill == false then Dropped(dropWhy or "empty"); return end
    -- Only a visible message may claim a slot and evict an earlier message.
    if plate and not Anchor(f, 1, plate, compact) then plate = nil end
    if payload.noStandIn and not plate then f.ag:Stop(); Release(f); Dropped("noPlate"); return end
    local anchorKey = plate or STANDIN_KEY
    local slot, bucket = FreeSlot(anchorKey, compact)
    bucket[slot], f.slot, f.slotAnchor = f, slot, anchorKey
    nextSeq = nextSeq + 1
    f.shownSeq = nextSeq
    live = live + 1
    if plate then
        if slot ~= 1 then Anchor(f, slot, plate, compact) end
        f.plate = plate
        local pUnit = PlateUnit(plate) or (payload.anchor and payload.anchor.unit)
        f.plateUnit = pUnit
        if pUnit then unitPlateCache[pUnit] = plate end
    else
        f.plate, f.plateUnit = nil, nil
        f:ClearAllPoints()
        if payload.preview then
            local ms = ns.MessageScale and ns.MessageScale() or 1
            if ms <= 0 then ms = 1 end
            local cx, by, moved = PreviewStandInPos(ms, payload.previewSlots or 1)
            if moved then
                f:SetPoint("BOTTOM", UIParent, "CENTER", cx / ms, by / ms + (slot - 1) * SlotHeight(false))
            else
                f:SetPoint("BOTTOM", StandIn(), "BOTTOM", 0, (slot - 1) * SlotHeight(false))
            end
        else
            f:SetPoint("BOTTOM", StandIn(), "BOTTOM", 0, (slot - 1) * SlotHeight(false))
        end
    end
    if ns.DEV then ns.count.shown = ns.count.shown + 1 end
    if not payload.preview then cardCheck.kind, cardCheck.at, cardCheck.plate = kind, ns.Now(), rawget(f, "plate") and true or false end
    -- When a message really came up, for the trace: what was seen in game against what was decided.
    ns.Trace("SHOW", kind, payload.whiff and "silent" or payload.command, payload.stacks, rawget(f, "plate") and "plate" or "stand",
        payload.lines and ("lines" .. #payload.lines) or nil)
end

function ns.Emit(kind, payload)
    local db = ns.db
    local show = ns.CardOn(payload)
    if not show and (kind == "spec" or not ns.ProcsOn(db)) then Dropped("cardsOff"); return end
    if kind == "windfury" and not ns.ProcListening("windfury") then Dropped("windfuryOff"); return end
    if kind == "seal" and not ns.ProcListening("seals") then Dropped("sealsOff"); return end
    if kind == "seal" and not LogAllows(payload) then Dropped("log"); return end
    -- "Proc messages" off, a proc sound on: the sound alone, no card.
    -- No preview then either, as before.
    if not show and payload.preview then return end
    if not show then Dropped("cardsOff") end
    local ok, err = pcall(show and Show or QueueSound, kind, payload)
    if not ok then
        ns.lastError = ns.ErrorText and ns.ErrorText(err) or (Plain(err) and tostring(err) or "?")
        ns.NoteError("display", err)
        ns.Trace("ERR", ns.lastError)
    end
end

-- Where a frame stands on the screen. The client may refuse to measure a frame hung on a nameplate
-- at all (seen in game: "Can't measure restricted regions"), rather than tell a secret.
local function Corner(f)
    return f:GetLeft(), f:GetBottom()
end

local function DetachPlate(plate, unit)
    for p = 1, 2 do
        local list = p == 1 and pool or compactPool
        for i = 1, #list do
            local f = list[i]
            local payload = rawget(f, "payload")
            local anchor = payload and payload.anchor
            local fPlate = rawget(f, "plate")
            local fPlateUnit = rawget(f, "plateUnit")
            if f:IsShown() and fPlate and ((plate and fPlate == plate) or (unit and fPlateUnit == unit)
                or (anchor and (AnchorInvalidated(anchor) or (unit and anchor.unit == unit)))) then
                ClearAnchorSlot(f)
                -- Where it stands, if the addon may know: then it stays there on the screen. In a fight
                -- the client refuses to measure it, and it goes to the place of messages without a
                -- plate, which can be moved. Off-target AoE cards (noStandIn) simply release
                -- rather than piling onto StandIn when several mobs die at once.
                local measured, left, bottom = pcall(Corner, f)
                f.plate, f.plateUnit = nil, nil
                f:ClearAllPoints()
                if measured and type(left) == "number" and type(bottom) == "number" and Plain(left) and Plain(bottom) then
                    f.slotAnchor = nil
                    f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
                elseif payload and payload.noStandIn then
                    f.ag:Stop()
                    Release(f)
                else
                    local s, b = FreeSlot(STANDIN_KEY)
                    b[s], f.slot, f.slotAnchor = f, s, STANDIN_KEY
                    f:SetPoint("BOTTOM", StandIn(), "BOTTOM", 0, (s - 1) * SlotHeight(false))
                end
            end
        end
    end
end

-- A nameplate going away must not take its messages along: a target that dies of the very release
-- loses its plate in that moment, and the message would never be seen. It stays where it stands,
-- on the screen instead of on the plate, so that it does not travel on with the plate's next unit.
function ns.OnPlateRemoved(unit)
    if not Plain(unit) or type(unit) ~= "string" then return end
    local plate = UnitPlate(unit) or unitPlateCache[unit]
    unitPlateCache[unit] = nil
    unitGen[unit] = (unitGen[unit] or 0) + 1
    if plate then plateGen[plate] = (plateGen[plate] or 0) + 1 end
    if live == 0 then return end
    DetachPlate(plate, unit)
end

-- A nameplate frame bound to a new unit has been recycled: invalidate any older capture or live
-- card still pointing at that frame so a delayed killing-blow card finishes on StandIn instead.
function ns.OnPlateAdded(unit)
    if not Plain(unit) or type(unit) ~= "string" then return end
    local plate = UnitPlate(unit)
    if not plate then return end
    unitPlateCache[unit] = plate
    unitGen[unit] = (unitGen[unit] or 0) + 1
    plateGen[plate] = (plateGen[plate] or 0) + 1
    if live == 0 then return end
    DetachPlate(plate, unit)
end

-- The sample of a line's amount: a line as the game builds one (Media.lua, MadeLine), both units
-- with a raid marker, which its field has to leave out, the hit critical. Its amount is 412.
ns.SAMPLE_LINE = ns.MadeLine("Training Dummy", "412", "(Critical)")
-- ... and in the push mode one that was blocked, absorbed and killed too: 412 and nothing else.
ns.SAMPLE_PUSH_LINE = ns.MadeLine("Training Dummy", "412", "(12 Blocked) (7 Absorbed) (140 Overkill) (Critical)")

-- Personal previews follow the current talents. The guide keeps its own
-- examples, including for specs and classes the player isn't using.
-- example: for the settings, which show what a card looks like while the cards are off too.
function ns.SealPreviewKind(example)
    if not ns.sealClass or not (example or ns.ProcCardsOn()) or not ns.db.seals then return end
    if ns.wrathKnown ~= false then return "seal" end
    if not ns.AllSealsOn or not ns.AllSealsOn() then return end
    if ns.Specs and ns.Specs.Talent and ns.Specs.Talent("sealOfCommand") == false then return end
    return "command"
end

-- What a fight shows, with made-up amounts: one Command hit, two of three
-- copies released with Righteousness up, or a release with no hits ("whiff").
function ns.Sample(kind, lineTest)
    if kind == "windfury" then
        -- Only /hc test exercises the real line renderer and reports its loaded version and
        -- blocker. Appearance previews always use an explicit numeric sample. A failed test
        -- must not silently substitute that sample and look like a working renderer.
        if ns.DEV and lineTest then
            local off = ((ns.DEV and not ns.db.wfLines) or not ns.db.windfury) and "setting" or ns.DigitsWhy()
            ns.Print(L.TEST_WFLINES:format(ns.VERSION, off and (L["LINES_" .. off:upper()] or L.LINES_OFF:format(off)) or L.LINES_READY))
            if (off == "font" or off == "widths") and ns.amountCheck then ns.Print("  " .. ns.amountCheck) end
            -- The push mode: whether a blocked, absorbed or killing hit gets its amount, and why not.
            if not off then
                ns.Print("  push: " .. (ns.PushWhy(ns.LinePx()) or "ok") .. (ns.pushCheck and (" " .. ns.pushCheck) or ""))
                if ns.PushFonts(ns.LinePx()) then return { named = true, preview = true, lines = { ns.SAMPLE_PUSH_LINE } } end
            end
            return { named = true, preview = true, lines = off and {} or { ns.SAMPLE_LINE } }
        end
        return { named = true, preview = true, hits = { { amount = 412 } } }
    end
    if kind == "command" then
        return {
            count = 1, command = 1, single = true, lone = true, silent = true, preview = true,
            icon = ns.previewIcon, hits = { { amount = 412 } },
        }
    end
    if kind == "whiff" then
        return {
            count = 1, command = 0, stacks = 3, whiff = true, icon = ns.previewIcon, rest = ns.previewRest, preview = true, restN = 1,
            hits = { { amount = 66 } },
        }
    end
    return {
        count = 3, command = 2, stacks = 3, crit = true, icon = ns.previewIcon, rest = ns.previewRest, preview = true, restN = 1,
        hits = { { amount = 412 }, { amount = 398, crit = true }, { amount = 66 } },   -- the copies first, as mostly in game
    }
end

-- /hc check (Events.lua): the pool (made of its most, on screen), the slots taken, the last card and why cards were
-- left out. Reads the addon's own frames only.
ns.Cards = ns.Cards or {}
function ns.Cards.CheckLines()
    local shown, cShown = 0, 0
    for i = 1, #pool do if pool[i]:IsShown() then shown = shown + 1 end end
    for i = 1, #compactPool do if compactPool[i]:IsShown() then cShown = cShown + 1 end end
    local used, cUsed = 0, 0
    for _, bucket in pairs(anchorSlots) do
        for i = 1, D_LAY.SLOTS do if bucket[i] then used = used + 1 end end
    end
    for _, bucket in pairs(compactSlots) do
        for i = 1, D_LAY.SLOTS do if bucket[i] then cUsed = cUsed + 1 end end
    end
    local why = {}
    for key, n in pairs(cardCheck.dropped) do why[#why + 1] = key .. "=" .. (n >= 1000 and "999+" or n) end
    table.sort(why)
    local last = cardCheck.kind and (tostring(cardCheck.kind) .. " " .. string.format("%.0fs", math.min(9999, ns.Now() - cardCheck.at)) .. " at="
        .. (cardCheck.plate and "plate" or "standIn")) or "none"
    local plate = "?"
    if type(ns.TargetPlate) == "function" then
        local okP, p = pcall(ns.TargetPlate)
        if okP then plate = p ~= nil and "T" or "F" end
    end
    local cPart = #compactPool > 0 and (" cpool=" .. #compactPool .. "/" .. D_LAY.COMPACT_POOL
        .. " cfree=" .. (D_LAY.COMPACT_POOL - cShown) .. " cslots=" .. cUsed
        .. " cevict=" .. cardCheck.cEvicted) or ""
    return {
        "pool=" .. #pool .. "/" .. D_LAY.POOL .. " free=" .. (D_LAY.POOL - shown) .. " slots=" .. used .. "/" .. D_LAY.SLOTS
            .. " evicted=" .. cardCheck.evicted .. cPart .. " plate=" .. plate .. " last=" .. last,
        "dropped=" .. (#why > 0 and table.concat(why, " ") or "none") .. " headPlain=" .. cardCheck.headPlain
            .. " subPlain=" .. cardCheck.subPlain,
    }
end

local function PreviewLocked()
    return InCombatLockdown and InCombatLockdown() == true
end

-- What a missed interrupt or taunt looks like for the class: its settings' preview. The first kind that is on.
local MISS_PREVIEW = {
    PALADIN = { { "protTauntCard", "TAUNT", 20271 } },
    WARRIOR = { { "interruptCard", "PUMMEL", 6552 }, { "warriorTauntCard", "TAUNT", 355 } },
    DRUID   = { { "interruptCard", "FERAL CHARGE", 16979 }, { "bearGrowlCard", "GROWL", 6795 } },
    ROGUE   = { { "interruptCard", "KICK", 1766 } },
    SHAMAN  = { { "interruptCard", "EARTH SHOCK", 8042 } },
    MAGE    = { { "interruptCard", "COUNTERSPELL", 2139 } },
    PRIEST  = { { "interruptCard", "SILENCE", 15487 } },
}
function ns.MissPreviewCard(class)
    for _, kind in ipairs(MISS_PREVIEW[class or ns.PlayerClass() or ""] or {}) do
        if ns.db[kind[1]] ~= false then
            return { title = kind[2], text = L.MISS_RESISTED, color = D_LAY.CASTER_PREVIEW_COLOR,
                icon = ns.UI.SpellTexture(kind[3]), still = true }
        end
    end
end

function ns.CasterPreviewCard(class)
    class = class or (ns.PlayerClass and ns.PlayerClass())
    if not class then return nil end
    local card = D_LAY.PURE_CASTER_PREVIEW[class]
    if card == false then return false end
    if not card then return nil end
    -- Suppress only when the class's interrupt spell is positively unlearned for this class.
    if card.key and ns.Specs and ns.Specs.class == class and ns.Specs.Knows
        and ns.Specs.Knows(card.key) == false then
        return false
    end
    return {
        title = card.title,
        text = L.MISS_RESISTED or "Resisted",
        color = D_LAY.CASTER_PREVIEW_COLOR,
        icon = ns.UI and ns.UI.SpellTexture and ns.UI.SpellTexture(card.spell) or nil,
        still = true,
    }
end

local function EmitCasterPreview(casterCard, silent)
    if not ns.MissCardsOn() or ns.db.interruptCard == false then return end
    local card = {
        missCard = true,
        title = casterCard.title,
        text = casterCard.text,
        color = casterCard.color,
        icon = casterCard.icon,
        preview = true,
        silent = silent == true,
    }
    ns.Emit("spec", card)
    if not silent and ns.db.sndInterrupt and ns.db.sndInterrupt ~= "none"
        and ns.PlaySoundKey then
        ns.PlaySoundKey(ns.db.sndInterrupt)
    end
    return card.frame ~= nil
end

function ns.Preview(phase)
    if PreviewLocked() then return end
    local lineTest = phase == true
    if phase ~= "before" and phase ~= "after" then phase = "combat" end
    ns.HidePreviewMessages()
    if ns.Twist and ns.Twist.HidePreview then ns.Twist.HidePreview() end
    if ns.Reminders and ns.Reminders.HidePreview then ns.Reminders.HidePreview() end
    if phase ~= "combat" then
        if ns.Specs then return ns.Specs.Preview(phase) end
        return
    end
    local generation = previewGeneration
    local class = ns.PlayerClass and ns.PlayerClass()
    local casterCard = nil
    if not lineTest and class then casterCard = ns.CasterPreviewCard(class) end
    local shown = false
    -- Show the class's own HUD previews first so stand-in preview cards can measure their
    -- real occupied boxes and avoid overlapping normal HUD elements when no nameplate is targeted.
    for _, module in ipairs({ ns.Twist, ns.Reminders, ns.Specs }) do
        if module and module.Preview then
            local ok, result = pcall(module.Preview)
            if ok and result then shown = true end
            if not ok and ns.DEV and ns.Trace then ns.Trace("PRV", "err", tostring(result)) end
        end
    end
    if casterCard then
        shown = EmitCasterPreview(casterCard, false) == true or shown
    elseif casterCard ~= false then
        -- Warlocks and healers without an interrupt (casterCard == false) show only their spec tiles/chips below.
        local sealKind = ns.SealPreviewKind()
        local sample = ns.Sample("windfury", lineTest)
        sample.previewSlots = sealKind and ns.db.windfury and 2 or 1
        ns.Emit("windfury", sample)
        if sample.frame ~= nil then shown = true end
        if sealKind then
            shown = true
            ns.After(0.5, function()
                if generation ~= previewGeneration or PreviewLocked() then return end
                local current = ns.SealPreviewKind()
                if not current then return end
                local sealSample = ns.Sample(current)
                sealSample.previewSlots = sample.previewSlots
                ns.Emit("seal", sealSample)
            end)
        end
    end
    return shown
end

-- For a setting that is being dragged: one message at the target, at most every 0.4 s.
-- When the next one is due: a time, not a flag, so that a callback that never came cannot hold it.
local previewDue
function ns.PreviewSoon()
    if PreviewLocked() or not TargetPlate() then return end
    local now = ns.Now()
    if previewDue and now < previewDue then return end
    previewDue = now + 0.4
    local generation = previewGeneration
    ns.After(0.4, function()
        if generation ~= previewGeneration or PreviewLocked() or not TargetPlate() then return end
        local class = ns.PlayerClass and ns.PlayerClass()
        local casterCard = nil
        if class then casterCard = ns.CasterPreviewCard(class) end
        if casterCard then
            EmitCasterPreview(casterCard, true)
            return
        elseif casterCard == false then
            return
        end
        -- Match the Preview button, silently while a setting moves.
        local wf = ns.Sample("windfury")
        wf.silent = true
        ns.Emit("windfury", wf)
        local sealKind = ns.SealPreviewKind()
        if sealKind then
            local sample = ns.Sample(sealKind)
            sample.silent = true
            ns.Emit("seal", sample)
        end
    end)
end
