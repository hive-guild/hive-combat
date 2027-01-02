-- SpecKit.lua: shared Card and Row class-tile building blocks, fields, timers, counts, glows and word lists.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns._specs
if not (S and S.RANKS and S.AnchorFrame) then return end
local Plain = ns.Plain
local Locked, TF = S.Locked, S.TF
local SIGNAL = ns.UI.SIGNAL
local german = (GetLocale and GetLocale() == "deDE") or false

-- What a class's card can say, in the order a fight brings it (key: its page's). An entry is what the module's own paint
-- takes, with what it tells the player as [1] in English and [2] in German. The menu plays them on the page's example. on:
-- whether the page's tile is the one this player sees in a fight; a spell not learned yet has no word there. usual: the word
-- the module's own example stands on. cools: the spell at a row's other end that is on cooldown then.
S.WORDS = {}
function S.Words(key, list, on)
    for _, d in ipairs(list) do
        d.text = german and d[2] or d[1]
        local spell, when = d.spell, d.when
        if on and type(spell) == "string" then
            d.when = function() return (not when or when()) and not (on() and S.Knows(spell) == false) end
        end
    end
    S.WORDS[key] = list
end
-- Which of them a build has (d.when). on: as above; another spec's page is an example and says them all. The maker it returns
-- takes the talents, any of them, and what else must hold.
function S.WordsOf(on)
    return function(talents, also)
        return function()
            if also and not also() then return false end
            if not talents or not on() then return true end
            for key in talents:gmatch("%S+") do if S.Has(key) then return true end end
            return false
        end
    end
end

-- Whether a word is framed, nil where its palette says so. glow can be a question: not in every build is it.
function S.Framed(d)
    if type(d.glow) == "function" then return d.glow() end
    return d.glow
end
-- The word that shows a card at its best: the first gold one with a frame, else another with a frame, else one that is no
-- waiting, else the first there is. can: whether the build has a word (d.when).
function S.BestWord(key, can)
    local glows, lit, first
    for _, d in ipairs(S.WORDS[key] or {}) do
        if can(d) then
            local framed = S.Framed(d)
            if d.palette == "twist" and framed ~= false then return d end
            glows, lit, first = glows or framed and d or nil, lit or d.palette ~= "wait" and d or nil, first or d
        end
    end
    return glows or lit or first
end
-- The word an own tile stands on where nothing plays it, and whether that is the usual one: the build has it, and the module's
-- example shows it with all that belongs to it (usual can be a question: a setting may say which). Else the best of the build's
-- own; nil where it has none.
function S.OwnWord(key, can)
    can = can or function(d) return not d.when or d.when() end
    for _, d in ipairs(S.WORDS[key] or {}) do
        local usual = d.usual
        if type(usual) == "function" then usual = usual() end
        if usual and can(d) then return d, true end
    end
    return S.BestWord(key, can), false
end
-- What the card writes for one of them.
function S.SaidWord(d)
    local word = d.word or d.state
    return type(word) == "function" and word() or S.HeadWord(word, d.spell)
end
-- The same for a module's paint, unlocked and in the preview of a fight. sample: its example.
function S.Example(key, sample)
    local d, usual = S.OwnWord(key)
    return not usual and d or sample
end

-- ---------------------------------------------------------------------------------------------
-- The tile kit: the twist tile's pieces (Twist.lua, T.Kit) for the features' tiles, so that they look
-- as it does. Built on demand: Twist.lua loads before this file.
-- ---------------------------------------------------------------------------------------------
-- Shared tile geometry across every spec and class (32 px row height,
-- 44 x 32 wide icons, 32 x 32 square fields, 34 x 34 HUD signets), keeping every edge on whole pixels at 1.0.
S.TILE = { H = 32, ICON_W = 44, FIELD = 32, SMALL = 26, MID = 80, GAP = 4, GROUP_GAP = 10, PLAQUE_H = 18, PLAQUE_SIZE = 14,
    PLAQUE_MIN = 12,                         -- FitPlaque shrinks a plaque's word to 12 at most, then shortens it
    -- One measure for the same piece in every spec (the same building blocks, sizes and gaps for every class).
    LABEL_H = 16, LABEL_SIZE = 13,           -- LABEL_H: the height of a label's row
    LABEL_ROW = 14, LABEL_GAP = 6,           -- A state's word over a field (S.Label): 13 OUTLINE in a row of 14, 6 over it
    TAUNT_W = 58,                            -- the room TAUNT / TAUNTS takes (warrior, bear, Protection paladin)
    PLATE_W = 84, PLATE_SMALL_W = 56,        -- the plaque in a tile's middle (84 x 18; the small one 56 x 18)
    TIME_ROOM = 16,                          -- two digits of seconds at a head's right
    -- One figure one place: the time in the middle of its field (16 in a 32, 14 in a 26 or beside a corner chip, 16
    -- in a 34 HUD signet), the count in the corner chip at the bottom right (13 on raised, 16 high, 13 / 19 wide).
    TIME_SIZE = 16, TIME_SMALL = 14, TIME_CHIP = 14, TIME_SIGNET = 16, TIME_MINI = 13,
    COUNT_SIZE = 13, COUNT_H = 16, COUNT_W = 13, COUNT_WIDE = 19,
    WAIT_SHADE = 0.56,                       -- Waiting: drained and darkened to 0.56, opaque
    SWIPE = 0.45,                            -- the sweep at most this dark
    RUN_H = 2,                               -- Running: the foot line in the signal, inside the key line
    SEC_W = 30, SEC_H = 16, SEC_SIZE = 14,   -- the seconds' shaded field (top left); v2: TIME_* in the middle
    STACK_SIZE = 16,                         -- the stack count (top right); v2: COUNT_* in the corner chip
    TAG_H = 18, TAG_SIZE = 12,               -- Chips under a tile
    MARK_H = 18, MARK_SIZE = 12,             -- the MARK chip beside the target's nameplate
    MARKS_H = 3, MARKS_GAP = 2,              -- Marks under a plaque (UI.Marks)
    HINT_H = 24,                             -- A notice
    SIGNET = 34, PLATE_SIGNET = 26,          -- A signet in the HUD, at a nameplate (26)
    BAR_H = 32, BAR_TITLE_SIZE = 13,         -- HUD bars; title as a blade's head
    BAR_ICON = 26, BAR_TAG_SIZE = 12,        -- the bar's icon and its small tag left of the timer
}

-- A blade, the banner (UI.Banner): the floating HUD card with an icon at the left, a head
-- over a status line, a meta at the right on the head's line and a foot that counts down (the Pre-Cast Timer, the Loot
-- Real card, the ticket). 46 high; the icon 34 at LEAD 10, the text at LEAD + ICON + GAP (53), PAD 10 to the right; the
-- head 13 in the signal, the status 18, the meta and second line 12 dim, the foot 2. The compact one (OUT OF RANGE, the
-- combat log's hint): 32 high, the icon 24 at 8, the head 12, the line 14. (LEAD/GAP/PAD 9, MAIN 17, SUB 11,
-- CLOCK 13, BAR 3.)
S.BLADE = {
    H = 46, ICON = 34, EDGE = 3, LEAD = 10, GAP = 9, PAD = 10,
    HEAD = 13, MAIN = 18, SUB = 12, CLOCK = 12,
    BAR = 2,
    COMPACT_H = 32, COMPACT_ICON = 24, COMPACT_LEAD = 8, COMPACT_HEAD = 12, COMPACT_LINE = 14,
}

function S.Kit() return ns.Twist and ns.Twist.Kit end

-- The time's size in a field h high: 16 in a 32+, 14 in a 26 or beside a corner chip, 13 smaller.
function S.TimeSize(h, besideChip)
    local T = S.TILE
    if besideChip then return T.TIME_CHIP end
    if not (Plain(h) and type(h) == "number") or h >= T.FIELD then return T.TIME_SIZE end
    if h >= T.SMALL then return T.TIME_SMALL end
    return T.TIME_MINI
end

local function Measure(region, fallbackW, fallbackH)
    local okW, w = pcall(region.GetWidth, region)
    local okH, h = pcall(region.GetHeight, region)
    w = (okW and Plain(w) and type(w) == "number" and w > 0) and w or fallbackW
    h = (okH and Plain(h) and type(h) == "number" and h > 0) and h or fallbackH
    return w, h
end

-- A field: the key line round an icon cut to 0.15-0.85, on whole pixels; the game's sweep over
-- it at most 0.45 dark and, where it shows, the game's own countdown in the house font (16 in a 34, 14 in a 28, 13
-- smaller), with noCooldownCount so that OmniCC, EllesmereUI or ElvUI lay no second figure over it (UI.Cooldown). Its
-- states and figures come on demand: S.Lit / S.FieldState (ready, running, waiting, missing), S.SetTime (the time in the
-- middle), S.SetCount / S.NativeCount (the count in the corner chip), S.SetRun (the running foot line), S.SetMiss.
function S.Field(parent, size, iconKey, timeSize)
    local UI = ns.UI
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    -- Black round the icon, its corners cut by a step (the twist tile's ground).
    f.hpCell = S.Kit().Cell(f)
    local key = f.hpCell.ground
    f.hpKey = key
    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.15, 0.85, 0.15, 0.85)
    UI.Unsnap(key); UI.Unsnap(icon)
    f.icon = icon
    UI.IconVignette(f, icon, 1)
    if iconKey then S.SetIcon(f, iconKey) end
    local cooldown = UI.Cooldown(f, { size = timeSize or S.TimeSize(size), swipe = S.TILE.SWIPE })
    if cooldown then
        cooldown:SetAllPoints(icon)
        f.cooldown = cooldown
    end
    return f
end

-- What stands over a field's icon and sweep (time, count, foot line, missing frame): one frame a few levels over it.
local function Over(field)
    local over = rawget(field, "hpOver")
    if over then return over end
    over = CreateFrame("Frame", nil, field)
    over:SetAllPoints(field)
    over:SetFrameLevel(field:GetFrameLevel() + 4)
    field.hpOver = over
    return over
end

-- The time in the middle of the field, white, OUTLINE, the figures' drop (UI.FigureDrop); in a field 40 and wider
-- with a corner chip, in the middle of the room left of the chip and at 14, so that "3.8" keeps air to it (Holy Shield,
-- Maelstrom); a 34 field with a count shows its time as the running foot line instead (S.SetRun). opts: { size, chip }.
local Drop, SpecTone = ns.UI.FigureDrop, ns.UI.Tone

function S.FieldTime(field, opts)
    opts = opts or {}
    local fs = rawget(field, "hpTime")
    if not fs then
        fs = Over(field):CreateFontString(nil, "OVERLAY")
        fs:SetTextColor(1, 1, 1)
        field.hpTime = fs
    end
    local w, h = Measure(field, S.TILE.FIELD, S.TILE.FIELD)
    local chip = opts.chip
    if chip == nil then chip = rawget(field, "hpCount") ~= nil end
    -- A card's own picture is wide enough for both; its square field has the time at the top left then, as Vengeance has.
    local card = rawget(field, "hpCardW")
    local cardFace = rawget(field, "hpCardFace") == true
    local beside = chip and w >= 40 and not card
    local corner = opts.corner or (chip and (card == S.CARD.FIELD or (cardFace and card == ns.UI.CARD.FIELD)))
    local nudge = S.Kit().TEXT_NUDGE
    local size = opts.size or (corner and S.TILE.TIME_CHIP)
        or (rawget(field, "hpCard") and (cardFace and ns.UI.CARD.TIME or S.CARD.TIME))
        or S.TimeSize(h, beside)
    ns.SetFont(fs, size, "OUTLINE")
    fs:ClearAllPoints()
    if corner then
        fs:SetPoint("TOPLEFT", field, "TOPLEFT", 4, -3)
    elseif beside then
        local room = w - (S.TILE.COUNT_W + 2)
        fs:SetPoint("CENTER", field, "LEFT", math.floor(room / 2 + 0.5) + nudge, Drop(size))
    else
        fs:SetPoint("CENTER", field, "CENTER", nudge, Drop(size) + S.CardUp(field))
    end
    fs.hpSize, fs.hpBeside = size, beside
    return fs
end

-- seconds: a plain number (UI.TimeText: whole from 10 on, one decimal under it), a text as it is, nil to clear.
function S.SetTime(field, value)
    local fs = rawget(field, "hpTime") or S.FieldTime(field)
    if value == nil or value == false then
        if field._timeKey ~= false then
            fs:SetText(""); fs:Hide()
            field._timeKey = false
        end
        return fs
    end
    local nextKey
    if type(value) == "number" then
        if Plain(value) then
            local key = value >= 10 and (1000 + math.floor(value)) or math.floor(math.max(0, value) * 10 + 1e-6)
            if field._timeKey == key then return fs end
            fs:SetText(ns.UI.TimeText(value))
            nextKey = key
        else
            fs:SetText("")
            nextKey = nil
        end
    else
        local s = tostring(value)
        if field._timeKey == s then return fs end
        fs:SetText(s)
        nextKey = s
    end
    fs:Show()
    field._timeKey = nextKey
    return fs
end

-- The count of the addon's own (charges of Shield Block, Holy Shield, Reckless Swings) in the corner chip, shown
-- from 1: the last charge is the most important figure. opts: { wide }.
function S.FieldCount(field, opts)
    local chip = rawget(field, "hpCount")
    if chip then return chip end
    local plain = (opts and opts.plain ~= nil) and opts.plain or (not S.CARD.ROW or rawget(field, "hpCardFace") == true)
    chip = ns.UI.CountChip(Over(field), { field = field, wide = opts and opts.wide, up = plain and S.CardFoot(field) or S.TILE.RUN_H, plain = plain })
    if plain and rawget(field, "hpCardW") then S.CardCount(chip) end
    chip:Hide()
    field.hpCount = chip
    -- A time already there moves beside the chip (a field 40 and wider).
    if rawget(field, "hpTime") then S.FieldTime(field) end
    return chip
end

function S.SetCount(field, count)
    local chip = S.FieldCount(field)
    if chip then chip:SetCount(count) end
    return chip
end

-- The figure of a count the game writes from its first stack on (Maelstrom, Heating Up), at the place of every count: a
-- plain one, so nothing stands there while it is empty. The field alone: hpCardW says it is one of a card.
function S.CountFigure(field)
    local chip = S.FieldCount(field)
    if not chip then return S.FieldTime(field) end
    chip:Show()
    return chip.text
end

-- The game's stack count of a native aura container's button (Redoubt, Flurry, Lacerate, Eclipse, Demonic Brand,
-- Maelstrom ...) in a corner chip of the field `host`. Called in the container's initializeFrame. The chip stands on a
-- bar the game shows from `min` (2) stacks on, as Reckoning's (Prot.lua): the game hides its figure at 1, and an empty
-- chip would stand there. Returns the chip, the bar, and whether the game took both. opts.formatter: the game's count
-- formatter, handed to SetApplicationCount with the chip in the one call (Fingers of Frost keeps its last stack's "1").
function S.NativeCount(button, host, opts)
    opts = opts or {}
    local gate = CreateFrame("StatusBar", nil, opts.parent or button)
    gate:SetAllPoints(host or button)
    local plain = opts.plain or not S.CARD.ROW or (host and rawget(host, "hpCardFace") == true)
    local chip = ns.UI.CountChip(gate, {
        field = gate,
        wide = opts.wide,
        up = plain and (opts.up or (host and S.CardFoot(host))) or S.TILE.RUN_H,
        plain = plain,
    })
    if plain and (opts.up == S.CARD.COUNT or (host and rawget(host, "hpCardW"))) then S.CardCount(chip) end
    local okCount = pcall(button.SetApplicationCount, button, chip.text, opts.formatter and { formatter = opts.formatter } or {})
        or (opts.formatter and pcall(button.SetApplicationCount, button, chip.text, {}))
        or pcall(button.SetApplicationCount, button, chip.text)
    local okBar = pcall(button.SetApplicationBar, button, gate,
        { minApplications = opts.min or 2, maxApplications = opts.max or 9 })
    return chip, gate, okCount and okBar
end

-- Compact 32x32 stack+timer aura face (Redoubt, Vengeance):
-- full-width 2 px top duration bar over a dark track + 1 px black divider, subtle top contrast shade over the icon,
-- 13 px OUTLINE remaining seconds at top-left (completely clear of the 15x16 corner chip at bottom-right).
-- opts.foot: Vengeance, a field of the twist row and the same wherever else it stands: rounded, the bar at the foot, the seconds 14 and the count a plain figure over it.
-- Works identically for live AuraContainer buttons (via S.BindTimedStack) and static unlock/options samples.
S.VENGEANCE_ART = 132275 -- Forever spell 20050, shared by the live aura and movable samples
function S.TimedStackFace(parent, opts)
    opts = opts or {}
    if S.CARD.ROW and opts.foot and not opts.keepFoot then
        -- As these fields stood beside the row: the line along the top, the time under it, the count in a box.
        local plain = {}
        for k, v in pairs(opts) do plain[k] = v end
        plain.foot = nil
        opts = plain
    end
    local UI = ns.UI
    local size = opts.size or S.TILE.FIELD
    local runH = S.TILE.RUN_H
    local face = CreateFrame("Frame", nil, parent)
    if opts.fillParent then
        face:SetAllPoints(parent)
    else
        local align = opts.align or "TOPLEFT"
        face:SetSize(size, size)
        face:SetPoint(align, parent, align, 0, 0)
    end
    local kit = opts.foot and S.Kit() or nil
    if opts.foot then
        face.hpCardW = size   -- one of the fields beside a card
        if opts.keepFoot then face.hpCardFace = true end
    end
    local key, cell
    if kit then
        cell = kit.Cell(face)
        key = cell.ground
    else
        key = face:CreateTexture(nil, "BACKGROUND")
        key:SetColorTexture(0, 0, 0, 1)
        key:SetAllPoints(face)
    end
    local icon = face:CreateTexture(nil, "ARTWORK", nil, 0)
    icon:SetPoint("TOPLEFT", face, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.15, 0.85, 0.15, 0.85)
    if opts.art then
        icon:SetTexture(opts.art)
    elseif opts.icon and C_Spell and type(C_Spell.GetSpellTexture) == "function" then
        local okTex, tex = pcall(C_Spell.GetSpellTexture, opts.icon)
        if okTex and Plain(tex) and tex then icon:SetTexture(tex) end
    end
    local shade = face:CreateTexture(nil, "ARTWORK", nil, 1)
    shade:SetPoint("TOPLEFT", face, "TOPLEFT", 1, -1)
    shade:SetPoint("TOPRIGHT", face, "TOPRIGHT", -1, -1)
    shade:SetHeight(math.floor(size * 0.56))
    shade:SetColorTexture(1, 1, 1, 1)
    local okGrad = type(_G.CreateColor) == "function" and shade.SetGradient
        and pcall(shade.SetGradient, shade, "VERTICAL", _G.CreateColor(0, 0, 0, 0), _G.CreateColor(0, 0, 0, 0.52))
    if not okGrad then shade:SetColorTexture(0, 0, 0, 0.28) end
    local barBack, barTrack
    -- Both ends of the bar: along the top, along the bottom (opts.bottom), or on the card's strip at the foot.
    local edge, up, inset, high = "TOP", -1, cell and 2 or 1, runH
    if opts.foot then
        local cardFace = opts.keepFoot == true
        edge, up, inset, high = "BOTTOM", cardFace and 3 or S.CARD.LINE, cardFace and 4 or S.CARD.IN, UI.MARKS.H
        barBack = S.CardStrip(face, face)
        barTrack = barBack[3]
        icon:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", -1, 8)
    elseif opts.bottom then
        edge, up, inset, high = "BOTTOM", 1, 1, runH
    end
    local function Along(region, by)
        region:SetPoint(edge .. "LEFT", face, edge .. "LEFT", by, up)
        region:SetPoint(edge .. "RIGHT", face, edge .. "RIGHT", -by, up)
    end
    if not barBack then
        barBack = face:CreateTexture(nil, "ARTWORK", nil, 2)
        barBack:SetColorTexture(0, 0, 0, 0.90)
        Along(barBack, 1)
        barBack:SetHeight(runH + 1)
        local trackCol = UI.COLOR.track
        barTrack = face:CreateTexture(nil, "ARTWORK", nil, 3)
        barTrack:SetColorTexture(trackCol[1], trackCol[2], trackCol[3], 1)
        Along(barTrack, inset)
        barTrack:SetHeight(runH)
        UI.Unsnap(barBack); UI.Unsnap(barTrack)
    end
    UI.Unsnap(key); UI.Unsnap(shade)
    local bar = CreateFrame("StatusBar", nil, face)
    bar:SetFrameLevel(face:GetFrameLevel() + 1)
    Along(bar, inset)
    bar:SetHeight(high)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    local tone = SpecTone(opts.tone, "run")
    local col = tone.line
    bar:SetStatusBarColor(col[1], col[2], col[3])
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(opts.barShare or 1)
    local textHolder = CreateFrame("Frame", nil, face)
    textHolder:SetAllPoints(face)
    textHolder:SetFrameLevel(bar:GetFrameLevel() + 2)
    local secs = textHolder:CreateFontString(nil, "OVERLAY")
    ns.SetFont(secs, opts.foot and S.TILE.TIME_CHIP or S.TILE.TIME_MINI, "OUTLINE")
    secs:SetTextColor(1, 1, 1)
    -- Seconds at the top left, stacks at the bottom right. In a field beside a card both stand in its corners, a few pixels apart:
    -- one over the other, they are read as two numbers and not as "24.5".
    secs:SetJustifyH("LEFT")
    secs:SetPoint("TOPLEFT", textHolder, "TOPLEFT", 3, opts.foot and -1 or opts.bottom and -2 or -4)
    if opts.secs ~= nil then secs:SetText(tostring(opts.secs)) end
    local chipPlain = opts.foot == true or opts.bottom == true
    local chipUp = opts.foot and S.CARD.COUNT or (opts.bottom and (runH + 1) or nil)
    local chip
    if opts.stacks ~= nil then
        chip = UI.CountChip(textHolder, { field = face, up = chipUp, plain = chipPlain })
        chip:SetFrameLevel(textHolder:GetFrameLevel() + 1)
        if opts.foot then S.CardCount(chip) end
        chip:SetCount(opts.stacks)
    end
    face.hpBar, face.hpChip = bar, chip   -- as measured by the tests with every other field's
    return {
        frame = face, cell = cell, icon = icon, fixedIcon = opts.art ~= nil, shade = shade, barBack = barBack, barTrack = barTrack,
        bar = bar, textHolder = textHolder, secs = secs, chip = chip, chipUp = chipUp, plain = chipPlain,
    }
end

-- Binds a native AuraContainer button to a S.TimedStackFace (icon, top duration bar, top-left whole seconds,
-- bottom-right corner chip from opts.min to opts.max).
function S.BindTimedStack(button, faceObj, opts)
    opts = opts or {}
    if not faceObj.fixedIcon then pcall(button.SetIcon, button, faceObj.icon) end
    local running = _G.Enum and _G.Enum.StatusBarTimerDirection and _G.Enum.StatusBarTimerDirection.RemainingTime
    local okBar = pcall(button.SetDurationBar, button, faceObj.bar, running ~= nil and { direction = running } or {})
    local secFmt, stackFmt
    local su = _G.C_StringUtil
    if su and type(su.CreateNumericRuleFormatter) == "function" then
        local ok1, f1 = pcall(su.CreateNumericRuleFormatter)
        if ok1 and f1 and pcall(f1.SetBreakpoints, f1, { { threshold = 0, step = 1, format = "%d" } }) then
            secFmt = f1
        end
        local ok2, f2 = pcall(su.CreateNumericRuleFormatter)
        if ok2 and f2 and pcall(f2.SetBreakpoints, f2, { { threshold = 0, format = "" }, { threshold = 1, format = "%d" } }) then
            stackFmt = f2
        end
    end
    local okTime = (secFmt and pcall(button.SetDurationText, button, faceObj.secs, { textFormatter = secFmt }))
        or pcall(button.SetDurationText, button, faceObj.secs, {})
    local chip, gate, okCount = S.NativeCount(button, faceObj.frame, {
        parent = faceObj.frame,
        min = opts.min or 1,
        max = opts.max or 5,
        formatter = stackFmt,
        up = faceObj.chipUp,
        plain = faceObj.plain,
    })
    if gate and gate.SetFrameLevel then
        gate:SetFrameLevel(faceObj.textHolder:GetFrameLevel() + 1)
        if chip and chip.SetFrameLevel then chip:SetFrameLevel(gate:GetFrameLevel() + 1) end
    end
    return chip, gate, okCount == true, okTime == true, okBar == true
end

-- ---------------------------------------------------------------------------------------------
-- The card: every class's tile, built as the twist tile is. One picture under a head: both name the same spell, the one to press
-- next. Beside it stands only what the action bar does not tell (stacks, procs, windows, the swing), as wide at the left as at the right,
-- all of it flush on one line at the foot. A filled head (gold: now, green: it runs) brings the frame round the whole card with it,
-- also where the game draws it.
-- ---------------------------------------------------------------------------------------------
-- One size for every spec, the twist tile's: 66 wide. LINE: where every foot line and every mark stands, over the field's foot,
-- and IN from its sides. A time stands in the middle of the picture that is seen (UP over the field's own middle where a line or marks
-- stand at the foot), a count clear over them (COUNT), at the same height on every field, also on one without a line.
S.CARD = { LINE = 3, IN = 4, UP = 3, COUNT = 5, ZOOM = 0.18, MID = 0.45, WORD_ROOM = 4 }
for k, v in pairs(ns.UI.CARD) do S.CARD[k] = v end
-- PIC: how wide the picture is, ROOM: what the word has, WX: how far right of its head's middle it stands.
S.CARD.PIC, S.CARD.ROOM, S.CARD.WX = S.CARD.W, S.CARD.W - 2, 0
-- The row (tileLayout, chosen before the tiles are built: Core.lua, ns.tileRow), as the tiles stood until 1.5.1: a picture at
-- either end with a place of its own, the word on its plaque between them (PLATE wide in a middle of MID_W), brackets
-- round the picture that is meant. All of it 32 high. A head is as large as the whole row and draws its plaque in the middle.
if ns.tileRow then
    local D = S.CARD
    D.ROW, D.PIC, D.MID_W, D.PLATE, D.GAP = true, 44, 96, 84, 4
    D.W, D.H, D.HEAD, D.FIELD, D.SIZE, D.REST, D.TIME = 2 * D.PIC + D.MID_W, 32, 32, 32, 14, 14, 16
    D.ROOM, D.LINE, D.IN, D.UP = D.PLATE - 6, 1, 2, 0
end
S.CARD.T = S.CARD.W + 2 * (S.CARD.FIELD - 1)
do
    local D = S.CARD
    local rims = setmetatable({}, { __mode = "k" })   -- the frames the heads bring: in the colour chosen, or none
    local seen = {}
    local function Golds() return ns.Twist and ns.Twist.GLOW_COLORS or {} end
    -- As on the twist tile nothing reaches out of its field but the game's own glow: that one shines out from behind the card and
    -- under the fields beside it, and the card has its frame as well.
    local function DressRim(rim)
        local on = S.GlowKind() ~= "none" and (rim.row or rim.over or rawget(rim.host, "hpMeant") ~= nil)
        local c = rim.now and Golds()[rawget(rim.host, "hpMeant") or S.GlowColor()] or rim.color
        rim.on, rim.c = on, c
        for i = 1, #rim do
            rim[i]:SetShown(on)
            rim[i]:SetVertexColor(c[1], c[2], c[3])
        end
    end
    function S.SyncCardRims()
        local kind, color = S.GlowKind(), S.GlowColor()
        if (seen.kind == kind and seen.color == color) or Locked() then return end
        local all = true
        for _, rim in pairs(rims) do if not pcall(DressRim, rim) then all = false end end
        if all then seen.kind, seen.color = kind, color end
    end

    -- Every head stands at the same place, the addon's own as those the game shows.
    function S.PlacePlaque(plate, row) plate:SetPoint("TOP", row, "TOP", 0, 0) end

    -- Whether the picture itself is what the head means now, and in which colour (nil: it is not). One of the addon's own heads
    -- frames the card only then; a head that points to a field beside it leaves the frame to that field.
    local function Mean(host, color)
        if rawget(host, "hpMeant") == color then return end
        host.hpMeant = color
        for _, rim in ipairs(rawget(host, "hpHeadRims") or {}) do DressRim(rim) end
    end

    -- What does not fit over the picture says the same in one short word.
    S.HEAD_WORDS = {
        ["OVERPOWER"] = "OP", ["INNER FOCUS"] = "FOCUS", ["HOLY LIGHT"] = "LIGHT", ["CRIT SHOCK"] = "CRIT",
        ["FREE CAST"] = "FREE", ["HOLD BLAST"] = "HOLD", ["ARCANE BLAST"] = "ARCANE", ["SHADOWBURN"] = "BURN",
        ["COOL"] = "SNIPER", ["BUILD"] = "FIRE BLAST", ["BLOODTHIRST"] = "BLOOD", ["WHIRLWIND"] = "WHIRL",
    }
    -- While nothing is due a card names the spell it waits for, in gray.
    S.WAIT_WORDS = {
        shank = "SHANK", holyShock = "SHOCK", riptide = "RIPTIDE", manaTideTotem = "MANA TIDE", wildGrowth = "GROWTH", swiftmend = "MEND",
        innervate = "INNERVATE", penance = "PENANCE", prayerOfMending = "MENDING", powerInfusion = "INFUSION", innerFocus = "INNER FOCUS",
        mortalStrike = "MORTAL", spearingStrike = "SPEAR", overpower = "OVERPOWER", stormstrike = "STORM", earthShock = "SHOCK", shred = "SHRED",
        wrack = "WRACK", shadowBolt = "BOLT", shiftingPower = "SHIFT", summonHawk = "HAWK", mindBlast = "BLAST", conflagrate = "CONFLAG",
        shadowburn = "BURN", divineFavor = "FAVOR", riposte = "RIPOSTE", rupture = "RUPTURE",
        arcaneMissiles = "MISSILES", [635] = "HOLY LIGHT",
    }
    -- Beside the picture there is room for these as they are, and the texts call them so (S.Text).
    if D.ROW then
        S.ROW_WORDS = { OP = "OVERPOWER", BLOOD = "BLOODTHIRST", WHIRL = "WHIRLWIND", FREE = "FREE CAST", FOCUS = "INNER FOCUS",
            CRIT = "CRIT SHOCK" }
        for _, word in pairs(S.ROW_WORDS) do S.HEAD_WORDS[word] = nil end
    end
    function S.HeadWord(word, spell)
        if word == "WAIT" or word == "DOTS" then word = S.WAIT_WORDS[spell] or word end
        return S.HEAD_WORDS[word] or word
    end

    -- The foot of a field on which something runs down, the same as under the marks: a ground of ink that closes the picture off
    -- with a black line, and on it the track of what is gone. layer: over what it is drawn. Returns its pieces.
    function S.CardStrip(parent, field, layer)
        local K, T = S.Kit(), {}
        local cardFace = field and rawget(field, "hpCardFace") == true
        local inset, lineY = cardFace and 4 or D.IN, cardFace and 3 or D.LINE
        for i, p in ipairs({ { K.INK, 1, 1, 6 }, { { 0, 0, 0 }, 1, 7, 1 }, { K.TRACK, inset, lineY, ns.UI.MARKS.H } }) do
            local t = K.Solid(parent, layer or "ARTWORK", p[1])
            t:SetDrawLayer(layer or "ARTWORK", 1 + i)
            t:SetPoint("BOTTOMLEFT", field, "BOTTOMLEFT", p[2], p[3])
            t:SetPoint("BOTTOMRIGHT", field, "BOTTOMRIGHT", -p[2], p[3])
            t:SetHeight(p[4])
            T[i] = t
        end
        function T.Show(_, on)
            for i = 1, 3 do T[i]:SetShown(on ~= false) end
        end
        function T.Hide() T.Show(T, false) end
        return T
    end

    -- The row's card a frame belongs to: its own tile's, or that of the tile it hangs in.
    local function RowCard(part)
        for _ = 1, 8 do
            if not part then return nil end
            local card = rawget(part, "hpRowCard")
            if card then return card end
            part = part.GetParent and part:GetParent() or nil
        end
    end
    -- The plaque in the row's middle, a little higher where marks stand under it; its word with it.
    local function LayRowHead(plate, lift)
        plate.hpFill:SetPoint("CENTER", 0, lift)
        plate.hpEdge:SetPoint("CENTER", 0, lift)
        if plate.word then plate.word:SetPoint("CENTER", S.Kit().TEXT_NUDGE, S.Kit().TEXT_DROP + lift) end
    end
    local function RowHeadFill(plate, palette, word, over, host)
        local K, card = S.Kit(), RowCard(host or plate)
        plate.hpPlaque, plate.hpHead, plate.hpAlone = palette.name, true, over == "alone"
        if over ~= "alone" and card then
            -- Its own dark ground, so that a head over another one covers all of it.
            plate.hpBand = K.Solid(plate, "BORDER", K.INK)
            plate.hpBand:SetPoint("CENTER")
            plate.hpBand:SetSize(D.MID_W - 2, D.H - 2)
        end
        plate.hpEdge = K.Solid(plate, "ARTWORK", palette.hollow and palette.line or { 0, 0, 0 })
        plate.hpEdge:SetSize(D.PLATE, 18)
        plate.hpFill = K.Solid(plate, "ARTWORK", palette.hollow and K.INK or palette.fill)
        plate.hpFill:SetDrawLayer("ARTWORK", 1)
        plate.hpFill:SetSize(D.PLATE - 2, 16)
        if palette.hollow then plate.hpHollow, plate.hpTone = true, palette.tone end
        local text = K.PlaqueText(plate, S.HeadWord(word or ""), palette, D.SIZE)
        text.hpRoom = D.ROOM
        if K.FitPlaque then K.FitPlaque(text) end
        plate.word = text
        LayRowHead(plate, card and card.hpLift or 0)
        if card and over ~= "alone" then card.hpHeads[#card.hpHeads + 1] = plate end
        return text
    end
    local function RowLift(card, lift)
        if not card or card.hpLift == lift then return end
        card.hpLift = lift
        for _, plate in ipairs(card.hpHeads) do pcall(LayRowHead, plate, lift) end
    end
    -- The brackets inside a picture's corners: what lies over the picture covers them with it.
    local function RowBrackets(on, at)
        local rim = {}
        for i, c in ipairs({ { "TOPLEFT", 1, -1 }, { "TOPRIGHT", -1, -1 }, { "BOTTOMLEFT", 1, 1 }, { "BOTTOMRIGHT", -1, 1 } }) do
            for j, size in ipairs({ { 11, 2 }, { 2, 11 } }) do
                local line = on:CreateTexture(nil, "OVERLAY", nil, 2)
                line:SetTexture("Interface\\Buttons\\WHITE8X8")
                ns.UI.Unsnap(line)
                line:SetPoint(c[1], at, c[1], 0, 0)
                line:SetSize(size[1], size[2])
                rim[2 * i - 2 + j] = line
            end
        end
        return rim
    end
    S.RowBrackets = RowBrackets
    -- A head's colours and its word. over: it lies over the others (the game's or a curve's) and covers their frame too:
    -- "picture", where its word is the picture's spell, brings one of its own, "beside" none. "alone": it stands without its
    -- card (out of a fight), in a box of its own. host: the tile, for a head of the addon's own.
    function S.HeadFill(plate, palette, word, over, host)
        if D.ROW then return RowHeadFill(plate, palette, word, over, host) end
        local K = S.Kit()
        plate.hpPlaque, plate.hpHead = palette.name, true
        if over == "alone" then K.Cell(plate) end
        local fill, light = K.Solid(plate, "ARTWORK", { 1, 1, 1 }), K.Solid(plate, "ARTWORK", { 1, 1, 1 }, palette.hollow and K.LIGHT or K.SHINE)
        fill:SetPoint("TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMRIGHT", -1, 1)
        light:SetDrawLayer("ARTWORK", 1)
        light:SetPoint("TOPLEFT", 1, -1)
        light:SetPoint("TOPRIGHT", -1, -1)
        light:SetHeight(1)
        plate.hpFill, plate.hpLight = fill, light
        if palette.hollow then
            plate.hpHollow, plate.hpTone = true, palette.tone
            K.Blend(fill, K.TRACK, K.RAISED)
        else
            K.Blend(fill, K.Lit(palette.fill))
        end
        if over ~= "alone" then
            -- On the head itself, so that what lies over what stays the heads' own order.
            local framed = over == "picture" and not palette.hollow
            local rim = { plate = plate, over = over ~= nil, host = host or {}, now = framed and palette.name == "twist" or not over and palette.name ~= "swing",
                color = over and not framed and { 0, 0, 0 } or palette.fill or palette.line }
            if host and not over then
                host.hpHeadRims = rawget(host, "hpHeadRims") or {}
                host.hpHeadRims[#host.hpHeadRims + 1] = rim
            end
            local foot = D.HEAD - (host and rawget(host, "hpCardTall") or D.H)
            for i, p in ipairs({ { "TOPLEFT", 1, -1, "TOPRIGHT", -1, -1 }, { "BOTTOMLEFT", 1, foot + 1, "BOTTOMRIGHT", -1, foot + 1 },
                { "TOPLEFT", 1, -1, "BOTTOMLEFT", 1, foot + 1 }, { "TOPRIGHT", -1, -1, "BOTTOMRIGHT", -1, foot + 1 } }) do
                local line = plate:CreateTexture(nil, "ARTWORK", nil, 3)
                line:SetTexture("Interface\\Buttons\\WHITE8X8")
                ns.UI.Unsnap(line)
                line:SetPoint(p[1], plate, p[1], p[2], p[3])
                line:SetPoint(p[4], plate, p[4], p[5], p[6])
                if i <= 2 then line:SetHeight(1) else line:SetWidth(1) end
                rim[i] = line
            end
            plate.hpCardRim = rim
            rims[plate] = rim
            DressRim(rim)
            for _, p in ipairs({ { "BOTTOMLEFT", 1 }, { "BOTTOMRIGHT", -1 } }) do
                local dot = K.Solid(plate, "OVERLAY", { 0, 0, 0 })
                dot:SetPoint(p[1], plate, p[1], p[2], foot + 1)
                dot:SetSize(1, 1)
            end
        end
        for _, p in ipairs({ { "TOPLEFT", 1 }, { "TOPRIGHT", -1 } }) do
            local dot = K.Solid(plate, "OVERLAY", { 0, 0, 0 })
            dot:SetPoint(p[1], p[2], -1)
            dot:SetSize(1, 1)
        end
        local text = K.PlaqueText(plate, S.HeadWord(word or ""), palette, palette.name == "wait" and D.REST or D.SIZE)
        text:SetPoint("CENTER", K.TEXT_NUDGE, K.TEXT_DROP)
        text.hpRoom = (host and rawget(host, "hpCardWide") or D.W) - D.WORD_ROOM
        if K.FitPlaque then K.FitPlaque(text) end
        plate.word = text
        return text
    end
    -- One of the addon's own heads, or one that a frame of the addon's own shows over them (over).
    function S.Head(parent, palette, word, over)
        local plate = CreateFrame("Frame", nil, parent)
        if D.ROW and not RowCard(parent) then plate:SetSize(D.PLATE, 18) else plate:SetSize(rawget(parent, "hpCardWide") or D.W, D.HEAD) end
        S.PlacePlaque(plate, parent)
        return plate, S.HeadFill(plate, palette, word, over, parent)
    end

    function S.CardCrop(texture, field)
        local w = rawget(field, "hpCardW") or D.FIELD
        if rawget(field, "hpCard") then S.Kit().Crop(texture, w - 2, (rawget(field, "hpCardH") or D.FIELD) - 2 - (rawget(field, "hpMarks") or 0), D.ZOOM, D.MID)
        else texture:SetTexCoord(0.15, 0.85, 0.15, 0.85) end
    end
    -- The highlight of one of its fields in the host's frame (button: the game's, which plays it). The picture has its frame
    -- from the head; a field beside it one of its own.
    -- own: the module's own highlight of it, which says too whether the heads frame the card.
    function S.CardGlow(host, button, field, own)
        local K, smallPick, bigPick = S.Kit(), nil, nil
        if D.ROW then
            -- What the game lights over the picture brings its brackets with its own (S.HeadPicture).
            if not own and (rawget(field, "hpCore") or rawget(field, "hpCard")) then return nil, function() end end
            local at = CreateFrame("Frame", nil, host, button and "DisableUntrustedLayoutScriptsTemplate" or nil)
            at:SetAllPoints(field)
            at:SetFrameLevel(host:GetFrameLevel())
            local wide = rawget(field, "hpRowW") or D.FIELD
            local lit, pick = K.Glow(at, button, wide, math.min(wide, D.H))
            local marks = RowBrackets(at, at)
            return lit, function(kind, color)
                local corners = kind ~= nil and kind ~= "none" and kind ~= "proc" and kind ~= "rim"
                local c = Golds()[color] or Golds().gold or { 1, 1, 1 }
                for i = 1, #marks do marks[i]:SetShown(corners); marks[i]:SetVertexColor(c[1], c[2], c[3]) end
                pick(corners and "none" or kind or "none", color)
            end
        end
        local function Build(card)
            local at = CreateFrame("Frame", nil, host, button and "DisableUntrustedLayoutScriptsTemplate" or nil)
            at:SetAllPoints(card or field)
            at:SetFrameLevel(host:GetFrameLevel())
            return K.Glow(at, button, card and card.hpW or rawget(field, "hpCardH") or D.FIELD,
                card and card.hpF + D.H - D.FIELD or rawget(field, "hpCardH") or D.FIELD, nil, nil, card and card:GetFrameLevel() - 1)
        end
        -- What it is as it is built; a field that changes its place later (S.CardShape) gets the other then.
        local top
        if rawget(field, "hpCard") then top, bigPick = Build(field.hpCard) else top, smallPick = Build() end
        return top, function(kind, color)
            S.SyncCardRims()
            local card = rawget(field, "hpCard")
            if card and own then Mean(card:GetParent(), kind ~= nil and kind ~= "none" and (color or "gold") or nil) end
            if kind ~= "proc" and kind ~= "none" then kind = card and "none" or "rim" end
            if card and not bigPick then bigPick = select(2, Build(card))
            elseif not card and not smallPick then smallPick = select(2, Build()) end
            if bigPick then bigPick(card and kind or "none", color) end
            if smallPick then smallPick(card and "none" or kind, color) end
        end
    end
    -- What every class's card does alike.
    -- Its words: one plaque per colour the class uses, hidden until S.HeadSay shows one.
    local function HeadPlate(t, kind)
        local plate, text = S.Head(t.headOn, S.Kit().PLAQUES[kind], "")
        plate:SetFrameLevel(t.headOn:GetFrameLevel() + 6)
        plate:Hide()
        t.plates[kind] = { plate = plate, text = text }
    end
    function S.HeadPlates(t, parent, kinds)
        t.plates, t.headOn = {}, parent
        for _, kind in ipairs(kinds) do HeadPlate(t, kind) end
    end
    -- The word now, in its colour. spell: the one a waiting card names.
    function S.HeadSay(t, word, kind, spell)
        kind = kind or "wait"
        if t.kind ~= kind then
            if not t.plates[kind] then HeadPlate(t, kind) end   -- a head the game draws in a fight, here in a picture
            for k, p in pairs(t.plates) do p.plate:SetShown(k == kind) end
            t.kind, t.word = kind, nil
        end
        if t.word == word and t.wordSpell == spell then return end
        local text = t.plates[kind].text
        text.hpFull = nil
        text:SetText(S.HeadWord(word, spell))
        S.Kit().FitPlaque(text)
        t.word, t.wordSpell = word, spell
    end
    -- Its highlight on or off, in the kind and colour chosen (kind: another one). Returns whether that changed anything.
    function S.GlowOn(t, on, kind)
        local color = S.GlowColor()
        on, kind = on and true or false, kind or S.GlowKind()
        if t.glowOn == on and t.glowKind == kind and t.glowColor == color then return false end
        t.glowOn, t.glowKind, t.glowColor = on, kind, color
        t.glow = on and kind or "none"
        t.main.glow(t.glow, color)
        if t.stackGlow then S.Visible(t.stackGlow, t.glow ~= "proc") end
        return true
    end
    -- A card as a picture of itself, for a page's example, the guide and the welcome: build(holder) makes it, paint(t, d) puts
    -- a state into it, its sample where d is nil. f.Say(d): another of its states (S.Words) until f.Say(nil); d.secs: the
    -- seconds the game writes into that head. mine: tells whether it is the tile this player has.
    local function Never() return false end
    function S.CardSample(parent, build, paint, w, h, mine)
        local f = CreateFrame("Frame", nil, parent)
        local holder = CreateFrame("Frame", nil, f)
        holder:SetSize(w or D.W, h or D.H)
        holder:SetPoint("CENTER", f, "CENTER", 0, 0)
        local t, said = build(holder), nil
        if not t then return nil end
        t.mine = mine or Never
        function f.Refresh()
            t.glowOn, t.layKind, t.sampled = nil, nil, nil   -- a talent or a setting may have changed under the same word
            paint(t, said)
            S.HeadSeconds(t, said and said.secs, 15)
            f:SetSize(t.width, h or D.H)
        end
        function f.Say(d) said = d; f.Refresh() end
        f.tile = t
        f.Refresh()
        return f
    end
    -- A highlight on a field that comes and goes with what the game shows (owner: its frame; button: the game's own, which
    -- plays it), at a level of its own. as: the field as S.CardGlow takes it, where that is not the frame itself.
    function S.GateGlow(t, owner, button, field, level, as)
        local host = CreateFrame("Frame", nil, owner, "DisableUntrustedLayoutScriptsTemplate")
        host:SetAllPoints(field)
        host:SetFrameLevel(level)
        local _, pick = S.CardGlow(host, button and button.AddAuraShownAnimation and button or nil, as or field)
        local kind, color = S.GlowKind(), S.GlowColor()
        pick(kind, color)
        t.gateGlows = t.gateGlows or {}
        t.gateGlows[#t.gateGlows + 1] = pick
        t.gateGlowKind, t.gateGlowColor = kind, color
    end
    -- An instant cast can cover another ready spell. Its picture always follows the
    -- native stack gate. Its outer light is needed only when the base is dark.
    -- Mirror the threshold under our own wrapper so combat changes only its alpha.
    function S.AuraGlow(t, parent, ids, stacks)
        if D.ROW then return end   -- the picture already owns the row's brackets
        local wrap = CreateFrame("Frame", nil, parent)
        wrap:SetAllPoints(parent)
        wrap:SetAlpha(0)
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetSize(1, 1)
        box:SetPoint("TOPLEFT")
        if box:SetUnit("player") == false then error("unit refused") end
        local added = box:AddAuraGroup("StackGlow", "HELPFUL|PLAYER", {
            maxFrameCount = 1, candidateFilters = { includeSpellIDs = ids },
            layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
            initializeFrame = function(button)
                button:SetSize(1, 1)
                button:EnableMouse(false)
                if not stacks then
                    S.GateGlow(t, button, button, t.main, parent:GetFrameLevel() + 3)
                    return
                end
                local gate = CreateFrame("StatusBar", nil, button)
                gate:SetAllPoints(wrap)
                button:SetApplicationBar(gate, { minApplications = stacks, maxApplications = stacks })
                S.GateGlow(t, gate, button, t.main, parent:GetFrameLevel() + 3)
            end,
        })
        if added == false then error("group refused") end
        box:Show()
        return wrap
    end
    function S.StackGlow(t, parent, ids, stacks)
        t.stackGlow = S.AuraGlow(t, parent, ids, stacks)
        if t.stackGlow then t.stackGlow:SetAlpha(t.glow == "proc" and 0 or 1) end
    end
    -- Their kind and colour as chosen now, picked out of a fight only.
    function S.SyncGateGlows(t)
        if not (t and t.gateGlows) or S.Locked() then return end
        local kind, color = S.GlowKind(), S.GlowColor()
        if t.gateGlowKind == kind and t.gateGlowColor == color then return end
        local all = true
        for _, pick in ipairs(t.gateGlows) do if not pcall(pick, kind, color) then all = false end end
        if all then t.gateGlowKind, t.gateGlowColor = kind, color end
    end
    -- w: how wide, S.CARD.W unless given (S.CardWide changes it later, the heads with it).
    function S.CardWide(parent, card, w)
        card.hpW, parent.hpCardWide = w, w
        card:SetWidth(w)
        for _, rim in ipairs(rawget(parent, "hpHeadRims") or {}) do
            rim.plate:SetWidth(w)
            rim.plate.word.hpRoom = w - D.WORD_ROOM
        end
    end
    -- field: how high its picture and what stands there is, S.CARD.FIELD unless given.
    function S.CardFrame(parent, w, field)
        local card = CreateFrame("Frame", nil, parent)
        card.hpF = field or D.FIELD
        parent.hpCardTall = card.hpF + (D.ROW and w and w ~= D.W and 20 or D.H - D.FIELD)
        card:SetFrameLevel(parent:GetFrameLevel())
        card:SetSize(D.W, parent.hpCardTall)
        S.CardWide(parent, card, w or D.W)
        card:SetPoint("TOP", parent, "TOP", 0, 0)
        card.hpCell = S.Kit().Cell(card)
        if D.ROW and (w or D.W) == D.W then
            local band = S.Kit().Solid(card, "BORDER", S.Kit().INK)
            band:SetPoint("TOPLEFT", 1, -1)
            band:SetPoint("BOTTOMRIGHT", -1, 1)
            parent.hpRowCard, card.hpHeads, card.hpLift, card.hpPair = card, {}, 0, {}
            card.hpMate, card.hpMain = false, false
        end
        return card
    end
    -- What stands at the two ends of a row (nothing of it in a card). home: the end of the card's main picture, "left" unless
    -- said. own: the spells that picture keeps, its first one (keep) also while another is meant; any other is shown at the
    -- other end, where mate waits. take: a field beside the card has that end instead ("left" or "right": which one first).
    local function RowSide(card, home) return ((card.hpPair.home or "left") == "left") == home and "LEFT" or "RIGHT" end
    local function RowShape(f, w)
        local h = math.min(w, D.H)
        f.hpRowW = w
        f:SetSize(w, h)
        S.Kit().Crop(f.icon, w - 2, h - 2)
        if rawget(f, "hpTime") then S.FieldTime(f) end
    end
    local function RowPut(card, f, home)
        RowShape(f, D.PIC)
        f:ClearAllPoints()
        f:SetPoint("BOTTOM" .. RowSide(card, home), card, "BOTTOM" .. RowSide(card, home), 0, 0)
    end
    function S.CardPair(parent, card, pair)
        if not D.ROW then return end
        card.hpPair = pair or {}
        if not card.hpPair.mate then return end
        local mate = S.Field(parent, D.FIELD)
        RowPut(card, mate, false)
        S.CardLights(mate)
        card.hpMate = mate
        if mate.cooldown then ns.UI.CountdownFont(mate.cooldown, D.TIME) end
        S.CardSpell(mate, card.hpPair.mate, false)
        S.Lit(mate, false)
        return mate
    end
    -- Whether a spell is shown at the other end; the field that shows it now.
    local function AtMate(card, key)
        local pair = card.hpPair
        return card.hpMate and pair.own ~= nil and key ~= nil and not pair.own[key]
    end
    function S.CardMeant(f)
        local card = rawget(f, "hpCore")
        return card and card.hpMate and rawget(f, "hpAway") and card.hpMate or f
    end
    -- A field made the card's picture, or (no card) one that stands beside it. Out of a fight only.
    function S.CardShape(f, card, size)
        if D.ROW then
            -- Before the way out: a field that is the picture again after another one had its place is itself unchanged.
            if card and rawget(card, "hpMate") and card.hpMain then card.hpMate:SetShown(card.hpMain == f) end
            if rawget(f, "hpCore") == card and rawget(f, "hpRowW") == (card and D.PIC or size or D.FIELD) then return end
            f.hpCore = card
            if not card then RowShape(f, size or D.FIELD); return end
            if not rawget(card, "hpPair") then
                -- A small tile of its own (the off-tank's taunt): one field under its word.
                RowShape(f, size or D.FIELD)
                f:ClearAllPoints()
                f:SetPoint("BOTTOM", card, "BOTTOM", 0, 0)
                return
            end
            RowPut(card, f, true)
            -- The other end waits only for the picture it was made for.
            card.hpMain = card.hpMain or f
            if card.hpMate then card.hpMate:SetShown(card.hpMain == f) end
            return
        end
        local h = card and card.hpF or size or D.FIELD
        local w = card and card.hpW or h
        if rawget(f, "hpCardW") == w and rawget(f, "hpCard") == card then return end
        f.hpCard, f.hpCardW, f.hpCardH = card, w, h
        f:SetSize(w, h)
        local cell = f.hpCell
        S.Kit().Join(cell, f, nil)
        -- The black under the picture and its cut corners are the card's.
        cell.ground:SetShown(card == nil); cell.sides:SetShown(card == nil)
        if card then
            cell.dots[1]:Hide(); cell.dots[2]:Hide()
            f:ClearAllPoints()
            f:SetPoint("BOTTOM", card, "BOTTOM", 0, 0)
        end
        S.CardCrop(f.icon, f)
        if rawget(f, "hpTime") then S.FieldTime(f) end
        if rawget(f, "cooldown") then ns.UI.CountdownFont(f.cooldown, card and D.TIME or S.TimeSize(h)) end
    end
    -- Its highlight in a frame over it (host: what it hangs in, the field unless given; hung in the game's curves it frames
    -- nothing by itself, the head those show does).
    function S.CardLights(f, host)
        local wrap = CreateFrame("Frame", nil, host or f)
        wrap:SetAllPoints(f)
        wrap:SetFrameLevel(f:GetFrameLevel() + 6)   -- over what stands at the foot: the frame is closed there too
        local _, pick = S.CardGlow(wrap, nil, f, host == nil)
        f.glowTop, f.glow = wrap, pick
        pick("none")
        if D.ROW then
            -- The brackets go to whichever of the two pictures is meant, also when that changes under them.
            f.hpPick = pick
            function f.glow(kind, color)
                f.hpGlow, f.hpGlowColor = kind, color
                local to = S.CardMeant(f)
                if to ~= f then to.hpPick(kind, color); pick("none") else
                    local card = rawget(f, "hpCore")
                    if card and card.hpMate and card.hpMain == f then card.hpMate.hpPick("none") end
                    pick(kind, color)
                end
            end
            return wrap, f.glow
        end
        return wrap, pick
    end
    -- t.left and t.right, one of them the card's picture (main), the other the field at its left. nested: "left" or
    -- "right", whose highlight hangs in two frames for the game's curves (open: shown until they are set).
    function S.CardFields(t, main, nested, open)
        local parent = t.parent
        t.card = S.CardFrame(parent)
        for _, name in ipairs({ "left", "right" }) do
            local big = name == main
            local f = S.Field(parent, D.FIELD, nil, big and D.TIME or nil)
            S.CardShape(f, big and t.card or nil)
            if big then t.main, t.mainKey = f, name else t.side, t.sideKey = f, name end
            local host
            if nested == name then
                f.glowReady = CreateFrame("Frame", nil, f)
                f.glowReady:SetAllPoints(f)
                f.glowMana = CreateFrame("Frame", nil, f.glowReady)
                f.glowMana:SetAllPoints(f)
                if not open then f.glowReady:SetAlpha(0); f.glowMana:SetAlpha(0) end
                host = f.glowMana
            end
            S.CardLights(f, host)
            t[name] = f
        end
        S.CardLay(t)
    end
    -- The card alone: one picture, always the spell the head names. t.main, its highlight, t.Lay's S.CardLay.
    function S.CardOnly(t, pair)
        t.card = S.CardFrame(t.parent)
        S.CardPair(t.parent, t.card, pair)
        t.main = S.Field(t.parent, D.FIELD, nil, D.TIME)
        S.CardShape(t.main, t.card)
        S.CardLights(t.main)
        S.CardLay(t)
        return t.main
    end
    -- The picture's spell. A card shows no cooldown, the action bar does; allowCooldown: tanks and the fixed weave fields run theirs
    -- (sweep false: not now). Anew only where it changed; S.CardSpell(f) after a cast or SPELL_UPDATE_COOLDOWN sets the
    -- sweep of the same spell again.
    function S.CardSpell(f, key, sweep, allowCooldown)
        if key == nil and rawget(f, "hpFlankL") then
            S.CardSpell(f.hpFlankL)
            S.CardSpell(f.hpFlankR)
        end
        if D.ROW then
            local card = rawget(f, "hpCore")
            local mate = card and card.hpMain == f and card.hpMate or nil
            local function Put(field, spell, run)
                if spell == nil then spell, run = rawget(field, "hpShown"), rawget(field, "hpRuns") end
                if spell == nil then return end
                if field.hpShown ~= spell then S.Picture(field.icon, spell) end
                field.hpShown, field.hpRuns = spell, run
                if not field.cooldown then return end
                if run then S.Sweep(field.cooldown, spell) else pcall(field.cooldown.Clear, field.cooldown) end
            end
            if key == nil then
                if rawget(f, "hpRuns") then Put(f) end
                if mate and rawget(mate, "hpRuns") then Put(mate) end
                return
            end
            sweep = sweep ~= false
            if f.hpSpell == key and f.hpSweep == sweep then return end
            f.hpSpell, f.hpSweep = key, sweep
            if not mate then Put(f, key, sweep); return end
            local away, pair = AtMate(card, key), card.hpPair
            f.hpAway = away
            Put(away and mate or f, key, sweep)
            local rest = away and pair.keep or not away and pair.mate
            if rest then Put(away and f or mate, rest, sweep) end
            if rawget(f, "hpGlow") then f.glow(f.hpGlow, f.hpGlowColor) end
            S.Lit(f, true)   -- whoever paints says otherwise
            return
        end
        if key == nil then
            if f.hpSpell and f.hpSweep and f.cooldown then S.Sweep(f.cooldown, f.hpSpell) end
            return
        end
        sweep = allowCooldown == true and sweep ~= false
        if f.hpSpell == key and f.hpSweep == sweep then return end
        if f.hpSpell ~= key then S.SetIcon(f, key) end
        f.hpSpell, f.hpSweep = key, sweep
        if not f.cooldown then return end
        if sweep then S.Sweep(f.cooldown, key) else pcall(f.cooldown.Clear, f.cooldown) end
    end
    -- The picture that goes with a head the game or a curve shows over the card (face: that head's frame, over = "picture" in
    -- S.HeadFill): it covers the card's own picture and all that stands on it. spell: a key of S.RANKS or a spell's ID;
    -- strip: closed off at the foot for a line of its own. Returns the frame that measures it (nothing is drawn on it).
    function S.HeadPicture(face, spell, strip)
        local K = S.Kit()
        -- The measuring frames and the textures anchored to them must inherit the same
        -- layout restrictions from face, whether it belongs to an aura button or a plain tile.
        local at = CreateFrame("Frame", nil, face)
        local function Draw(place, key, foot)
            local ground = K.Solid(face, "BACKGROUND", { 0, 0, 0 })
            ground:SetPoint("TOPLEFT", place, "TOPLEFT", D.ROW and 0 or 1, 0)
            ground:SetPoint("BOTTOMRIGHT", place, "BOTTOMRIGHT", D.ROW and 0 or -1, D.ROW and 0 or 1)
            local icon = face:CreateTexture(nil, "BORDER")
            icon:SetPoint("TOPLEFT", place, "TOPLEFT", 1, -1)
            icon:SetPoint("BOTTOMRIGHT", place, "BOTTOMRIGHT", -1, foot and 8 or 1)
            ns.UI.Unsnap(icon)
            if D.ROW then K.Crop(icon, D.PIC - 2, D.H - 2) else K.Crop(icon, D.W - 2, D.FIELD - 2 - (foot and 7 or 0), D.ZOOM, D.MID) end
            S.Picture(icon, key, nil, true)
            ns.UI.IconVignette(face, icon, 0):SetDrawLayer("BORDER", 1)
            return icon
        end
        if D.ROW then
            local card = RowCard(face)
            local away = card ~= nil and AtMate(card, spell)
            local x = (D.MID_W + D.PIC) / 2
            if (card and RowSide(card, not away) or "LEFT") == "LEFT" then x = -x end
            at:SetSize(D.PIC, D.H)
            at:SetPoint("CENTER", face, "CENTER", x, 0)
            face.hpPicture, face.hpPictureAt = Draw(at, spell), at
            -- The other end as it waits, over the brackets that may stand there.
            local rest = card and card.hpMate and (away and card.hpPair.keep or not away and card.hpPair.mate)
            if rest or (card and rawget(card, "hpSideClocks")) then
                local other = CreateFrame("Frame", nil, face)
                other:SetSize(D.PIC, D.H)
                other:SetPoint("CENTER", face, "CENTER", -x, 0)
                if rawget(card, "hpSideClocks") then
                    at.hpOther = other
                    -- Cover the old brackets and inner rim, leaving the live
                    -- spell, time and sweep underneath this native head.
                    for _, edge in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
                        local line = K.Solid(face, "OVERLAY", { 0, 0, 0 })
                        line:SetPoint(edge, other, edge, 0, 0)
                        if edge == "TOP" or edge == "BOTTOM" then line:SetSize(D.PIC, 2)
                        else line:SetSize(2, D.H) end
                    end
                else
                    Draw(other, rest)
                end
            end
            -- A waiting or informational head covers the old brackets without lighting new ones.
            if rawget(face, "hpHollow") then return at end
            local rim = RowBrackets(face, at)
            rim.row, rim.over, rim.now, rim.host, rim.color = true, true, true, {}, { 1, 1, 1 }
            rims[at] = rim
            DressRim(rim)
            return at
        end
        at:SetPoint("TOPLEFT", face, "TOPLEFT", 0, D.FIELD - D.H)
        at:SetSize(D.W, D.FIELD)
        at.hpCardW = D.W
        local icon = Draw(at, spell, strip)
        if strip then S.CardStrip(face, at, "BORDER") end
        face.hpPicture, face.hpPictureAt = icon, at
        return at
    end
    -- A third field (Fire Nova, a trap, Cold Snap ...), at the card's right.
    function S.CardThird(parent)
        local f = S.Field(parent, D.FIELD)
        S.CardShape(f)
        S.CardLights(f)
        return f
    end
    -- A leveling character may have learned only one of the two spells: a plain field stands beside the card then, so that
    -- there is no hole, and with neither of them nothing does (gone). In a row the one end stays empty.
    -- A preview or a different action taking the same end restores it.
    local function Missing(f, missing, gone)
        if missing or rawget(f, "hpMissing") then
            local plain = rawget(f, "hpPlain")
            if plain then plain:SetShown(missing) end
            S.Visible(f, not missing or plain ~= nil and not gone)
            f.hpMissing = missing
        end
        return not missing
    end
    local function SideKnown(f, key, live, gone) return Missing(f, live and S.Knows(key) == false, gone) end
    -- What is not learned is missing on the player's own tile, in a fight, unlocked and in its example (t.mine: whether a
    -- sample's page is the player's own).
    local function Own(t) return t.mine == nil or t.mine() end
    -- Over the picture of what is not learned: the plain field of S.CardFill.
    local function PlainField(f)
        local plain = S.Kit().Solid(f, "ARTWORK", { 1, 1, 1 })
        plain:SetDrawLayer("ARTWORK", 2)
        plain:SetAllPoints(f.icon)
        ns.UI.Blend(plain, S.Kit().TRACK, S.Kit().RAISED)
        plain:Hide()
        f.hpPlain = plain
    end
    -- The same for a field a tile has beside its card on its own. learned: whether the build has what it is for.
    function S.SideLearned(t, f, learned)
        if not (D.ROW or rawget(f, "hpPlain")) then PlainField(f) end
        return Missing(f, Own(t) and not learned)
    end
    -- The two ends of a row, whatever spells they show now.
    local function RowKnown(t)
        for i = 1, 2 do
            local f = i == 1 and t.main or t.card.hpMate
            if f then SideKnown(f, rawget(f, "hpShown"), Own(t)) end
        end
    end
    -- In a row these are already the two spell pictures. Only change the
    -- sweep on a matching spell, never replace an active window or its time.
    local function RowClock(f, left, right, runL, runR)
        if not f then return end
        local key = rawget(f, "hpShown")
        if not key or key ~= left and key ~= right then return end
        local run = not rawget(f, "hpMissing") and ((key == left and runL == true) or (key == right and runR == true))
        if f.hpRuns == run then return end
        f.hpRuns = run
        if not f.cooldown then return end
        if run then S.Sweep(f.cooldown, key) else pcall(f.cooldown.Clear, f.cooldown) end
    end
    function S.SideSpells(t, left, right, runL, runR)
        if D.ROW then
            RowKnown(t)
            RowClock(t.main, left, right, runL, runR)
            RowClock(t.card.hpMate, left, right, runL, runR)
        else
            local live = Own(t)
            local none = live and S.Knows(left) == false and S.Knows(right) == false
            S.CardSpell(t.flankL, left, SideKnown(t.flankL, left, live, none) and runL == true, true)
            S.CardSpell(t.flankR, right, SideKnown(t.flankR, right, live, none) and runR == true, true)
        end
    end
    -- Laid anew only where the highlight's kind changed, and out of a fight: a card holds the game's aura containers.
    function S.CardRelay(t)
        if D.ROW and t.card then RowKnown(t) end
        if not t.Lay or t.layKind == S.GlowKind() or S.Locked() then return false end
        local w = t.Lay()
        if t.anchor then t.anchor.w = w end
        return true
    end
    function S.CheckSides(t, add)
        if not (t and t.main and t.card) then return end
        local a, b = t.flankL, t.flankR
        if D.ROW then
            a, b = t.main, t.card.hpMate
            if t.card.hpPair.home == "right" then a, b = b, a end
        end
        if not (a and b) then return end
        local key, run = D.ROW and "hpShown" or "hpSpell", D.ROW and "hpRuns" or "hpSweep"
        local function Side(f) return tostring(rawget(f, key) or "-") .. "/" .. (rawget(f, "hpMissing") and "none" or TF(rawget(f, run))) end
        add("sides=" .. Side(a) .. "," .. Side(b))
    end
    function S.CardSides(t, left, right)
        if D.ROW then t.card.hpSideClocks = true; return end
        t.flankL, t.flankR = S.CardThird(t.parent), S.CardThird(t.parent)
        t.main.hpFlankL, t.main.hpFlankR = t.flankL, t.flankR
        PlainField(t.flankL)
        PlainField(t.flankR)
        S.SideSpells(t, left, right, false, false)
        S.CardLay(t)
    end
    -- Plain fields where a side has fewer than the other (a talent not learned): a row is as wide at the left as at the
    -- right. owner keeps them; S.CardFill(owner, parent, left, right) fills the shorter list at its end.
    function S.CardFill(owner, parent, left, right)
        if D.ROW then owner.hpBlanks = rawget(owner, "hpBlanks") or {}; return end
        local blanks = rawget(owner, "hpBlanks") or {}
        owner.hpBlanks = blanks
        local short, miss = #left < #right and left or right, math.abs(#left - #right)
        for i = 1, math.max(miss, #blanks) do
            local f = blanks[i]
            if not f and i <= miss then
                f = S.Field(parent, D.FIELD)
                f.icon:SetColorTexture(1, 1, 1, 1)
                ns.UI.Blend(f.icon, S.Kit().TRACK, S.Kit().RAISED)
                S.CardShape(f)
                f.hpBlank, blanks[i] = true, f
            end
            f:SetShown(i <= miss)
            if i <= miss then short[#short + 1] = f end
        end
    end
    -- Any number of fields beside the card, both lists from it outwards; the card in the middle of the parent, which
    -- is as wide on both sides. Returns the width.
    function S.CardRow(parent, card, left, right)
        local gap, K = S.CardRoom(), S.Kit()
        S.CardFill(parent, parent, left, right)
        if D.ROW and rawget(card, "hpPair") and card.hpPair.take then
            -- One of them has the open end of the row.
            local first, second = left, right
            if card.hpPair.take == "right" then first, second = right, left end
            local f, only = nil, card.hpPair.only
            if only then
                for _, list in ipairs({ left, right }) do for i, one in ipairs(list) do if one == only then f = table.remove(list, i); break end end end
            else
                f = table.remove(first, 1) or table.remove(second, 1)
            end
            for _, list in ipairs({ left, right }) do for _, side in ipairs(list) do RowShape(side, D.FIELD) end end
            if f then RowPut(card, f, false); f:SetFrameLevel(card:GetFrameLevel() + 2) end
        end
        for _, side in ipairs({ { left, "BOTTOMRIGHT", "BOTTOMLEFT", -gap, "right" }, { right, "BOTTOMLEFT", "BOTTOMRIGHT", gap, "left" } }) do
            local to = card
            for i, f in ipairs(side[1]) do
                f:ClearAllPoints()
                f:SetPoint(side[2], to, side[3], side[4], 0)
                if rawget(f, "hpCell") then K.Join(f.hpCell, f, gap < 0 and side[5] or nil, i > 1) end
                to = f
            end
        end
        local w = card.hpW + 2 * math.max(#left, #right) * (D.FIELD + gap)
        parent:SetSize(w, D.H)
        S.SyncCardRims()
        return w
    end
    -- What the picture counts (charges, copies): marks along its foot, as the twist tile's. most: LayMarks may set up to
    -- so many later. m.On(on) shows them or gives the picture its whole height again.
    function S.CardMarks(f, n, most)
        local row = D.ROW and RowCard(f)
        if row then
            -- Under the plaque, in the middle of the row.
            local m = ns.UI.Marks(row, n, { max = most })
            m:SetPoint("BOTTOM", row, "BOTTOM", 0, 3)
            m:SetFrameLevel(row:GetFrameLevel() + 12)
            function m.On(on)
                if m.on == on then return end
                m.on = on
                RowLift(row, on and 4 or 0)
                m:SetShown(on)
            end
            m.On(true)
            return m
        end
        local strip = S.CardStrip(f, f)
        strip[3]:SetAlpha(0)   -- the marks bring their own
        local m = ns.UI.Marks(f, n, { max = most })
        -- However many, they fill the foot as far as a line does, 2 apart, on whole points: where that leaves one over it goes to
        -- the outer ones.
        local lay, all = m.LayMarks, (rawget(f, "hpCardW") or D.PIC) - 2 * D.IN
        function m:LayMarks(count)
            lay(self, count)
            local function Edge(i)
                local at = i * (all + 2) / count
                return at < (all + 2) / 2 and math.ceil(at) or math.floor(at)
            end
            for i = 1, count do
                local x = Edge(i - 1)
                self.segs[i]:SetSize(Edge(i) - 2 - x, ns.UI.MARKS.H)
                self.segs[i]:SetPoint("TOPLEFT", self, "TOPLEFT", 1 + x, -1)
            end
            self:SetSize(all + 2, ns.UI.MARKS.H + 2)
        end
        m:LayMarks(n)
        m.carrier:SetAlpha(0)
        m:SetPoint("BOTTOM", f, "BOTTOM", 0, D.LINE - 1)
        m:SetFrameLevel(f:GetFrameLevel() + 3)
        function m.On(on)
            if m.on == on then return end
            m.on, f.hpMarks = on, on and 7 or nil
            if rawget(f, "hpTime") then S.FieldTime(f) end
            f.icon:SetPoint("BOTTOMRIGHT", -1, on and 8 or 1)
            S.CardCrop(f.icon, f)
            strip:Show(on)
            m:SetShown(on)
        end
        m.On(true)
        return m
    end
    -- How far over a field's middle its time stands: in the middle of the picture that is seen, so over the middle where marks or a
    -- line stand at the foot, else right in it.
    function S.CardUp(f)
        if rawget(f, "hpMarks") or (rawget(f, "hpCardW") and rawget(f, "hpRun")) then
            return rawget(f, "hpCardFace") and 3 or D.UP
        end
        return 0
    end
    -- A count on a card: as large as the time at the other corner, and as far from its sides.
    function S.CardCount(chip)
        ns.SetFont(chip.text, S.TILE.TIME_CHIP, "OUTLINE")
        chip.text:ClearAllPoints()
        chip.text:SetPoint("BOTTOMRIGHT", chip, "BOTTOMRIGHT", -4, 2)
        chip.text:SetJustifyH("RIGHT")
        return chip
    end
    -- How far over a field's foot its count stands: over the line or the marks there, at one height on every field of a tile.
    function S.CardFoot(f) return rawget(f, "hpCardW") and D.COUNT or S.TILE.RUN_H end
    -- The seal's display keeps its cut corners beside the card, as it stands alone out of a fight: a seam over both closes them
    -- (the twist tile's own, T.Seam; mirrored: the steps alone).
    function S.CardSeam(card, side, on)
        card.hpSeams = rawget(card, "hpSeams") or {}
        local seam = card.hpSeams[side]
        if not seam then
            if not on then return end
            if side == "LEFT" and ns.Twist and ns.Twist.Seam then
                seam = ns.Twist.Seam(card)
                seam:SetSize(3, D.FIELD)
                seam:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", -1, 0)
                for i, part in ipairs(seam.parts) do part.across:SetSize(i == 2 and 3 or 2, 1) end
            else
                seam = CreateFrame("Frame", nil, card)
                for _, y in ipairs({ 0, D.FIELD - 2 }) do
                    local step = S.Kit().Solid(seam, "ARTWORK", { 0, 0, 0 })
                    step:SetSize(2, 2)
                    step:SetPoint("BOTTOM" .. side, card, "BOTTOM" .. side, side == "LEFT" and -1 or 1, y)
                end
            end
            seam:SetFrameLevel(card:GetFrameLevel() + 20)
            card.hpSeams[side] = seam
        end
        seam:SetShown(on == true)
    end
    -- From the card to a field beside it: one black line for both, on a row a gap, whatever the highlight is.
    function S.CardRoom() return D.ROW and D.GAP or -1 end
    -- A field as high as the side ones (or its frame), docked at the card or placed freely. Returns where it stands.
    function S.CardDock(t, child, anchor, field)
        local gap, mode = S.CardRoom(), S.SideDockMode(anchor)
        if mode == "left" then S.AttachSide(child, t.side, gap, anchor)
        else S.AttachSide(child, t.card, gap, anchor, (D.FIELD - D.H) / 2) end
        field = field or child
        t.over = mode == "left" and D.FIELD + gap or 0   -- how far it reaches out of the tile's frame
        local free = gap >= 0 or (mode == "free" and anchor ~= nil)
        S.Kit().Join(field.hpCell, field, not free and (mode == "left" and "right" or "left") or nil, mode == "left")
        return mode
    end
    -- The tile's size and where its fields stand, from the highlight chosen. It holds the game's aura containers: laid out
    -- of a fight only. Returns the width and the room under it.
    -- t.sealed: the seal's display stands at the left (Holy Shock): t.side goes to the right, and the tile is the card alone as the
    -- twist tile's is, what is beside it hangs on it.
    function S.CardLay(t)
        if t.heldProc then S.PlaceAuraSide(t.heldProc, t.parent) end
        local gap = S.CardRoom()
        local w = D.W + ((t.sealed or not t.side) and 0 or 2 * (D.FIELD + gap))
        if t.flankL then
            w = S.CardRow(t.parent, t.card, { t.flankL }, { t.flankR })
        else
            t.parent:SetSize(w, D.H)
        end
        if t.side then
            t.side:ClearAllPoints()
            if D.ROW and not t.sealed then
                -- Its window has the other end of the row while it runs.
                RowPut(t.card, t.side, false)
                t.side:SetFrameLevel(t.card:GetFrameLevel() + 4)
                w = D.W
                t.parent:SetSize(w, D.H)
            elseif t.sealed then t.side:SetPoint("BOTTOMLEFT", t.card, "BOTTOMRIGHT", gap, 0)
            else t.side:SetPoint("BOTTOMRIGHT", t.card, "BOTTOMLEFT", -gap, 0) end
            S.Kit().Join(t.side.hpCell, t.side, gap < 0 and (t.sealed and "left" or "right") or nil)
        end
        t.width, t.layKind = w, S.GlowKind()
        local _, up = S.GlowRoom(D.W, D.H)
        t.belowGap = math.max(4, up)
        S.SyncCardRims()
        return w, up
    end
    -- Where a field with a frame of its own (the scorch timer, Vengeance) stands from the tile's edge: x and y for its
    -- LEFT at the tile's RIGHT, or its RIGHT at the tile's LEFT.
    function S.CardEdge(side)
        local y = (D.FIELD - D.H) / 2
        if side == "left" then return -S.CardRoom(), y end
        return -D.FIELD, y
    end
end

-- Only the game knows which aura is up. Prepare a square beside the main
-- picture before combat. While it runs the caller changes only its own wrapper.
function S.PlaceAuraSide(wrap, host)
    if not wrap or S.Locked() then return end
    local gap = S.CardRoom()
    if wrap.gap == gap then return end
    wrap:ClearAllPoints()
    wrap:SetPoint("BOTTOMLEFT", host, "BOTTOMRIGHT", gap, 0)
    wrap.gap = gap
    local field = rawget(wrap, "field")
    if field and not S.AurasClosed() then S.Kit().Join(field.hpCell, field, gap < 0 and "left" or nil) end
end

function S.NumberRules(rules)
    local make = _G.C_StringUtil and _G.C_StringUtil.CreateNumericRuleFormatter
    if type(make) ~= "function" then return end
    local ok, fmt = pcall(make)
    if not ok or not fmt then return end
    local bound, accepted = pcall(fmt.SetBreakpoints, fmt, rules)
    if bound and accepted ~= false then return fmt end
end

function S.AuraClockOptions(amberAt)
    local opts = { textFormatter = S.NumberRules({
        { threshold = 0, step = 0.1, min = 0.1, format = "%.1f" },
        { threshold = 3, step = 1, format = "%d" },
    }) }
    if amberAt then
        local ok, color = pcall(function()
            local curve, warm, white = _G.C_CurveUtil.CreateColorCurve(), ns.UI.SIGNAL.amber.text, ns.UI.COLOR.white
            curve:SetType(Enum.LuaCurveType.Step)
            curve:AddPoint(0, CreateColor(warm[1], warm[2], warm[3], 1))
            curve:AddPoint(amberAt, CreateColor(white[1], white[2], white[3], 1))
            return { curve = curve, property = Enum.DurationTextBindingProperty.RemainingDuration }
        end)
        if ok then opts.textColor = color end
    end
    return opts
end

function S.BindFieldTimer(b, f, opts)
    local fmt = S.WholeSecFormatter()
    local basic = fmt and { textFormatter = fmt } or {}
    local ok, took = pcall(b.SetDurationText, b, f.hpTime, opts or basic)
    if opts and (not ok or took == false) then ok, took = pcall(b.SetDurationText, b, f.hpTime, basic) end
    if not ok or took == false then ok, took = pcall(b.SetDurationText, b, f.hpTime, {}) end
    if not ok or took == false then f.hpTime:Hide() end
    local dir = Enum and Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.RemainingTime
    local bar = S.SetRun(f, 1, "run")
    local bound, accepted = pcall(b.SetDurationBar, b, bar, dir ~= nil and { direction = dir } or {})
    if not bound or accepted == false then S.SetRun(f, nil) end
    return ok and took ~= false, bound and accepted ~= false
end

function S.AuraSide(host, group, rankKey, spell, target, opts)
    if S.AurasClosed() then return end
    local size = S.CARD.FIELD
    local wrap = CreateFrame("Frame", nil, host)
    wrap:SetSize(size, size)
    wrap:SetAlpha(0)
    S.PlaceAuraSide(wrap, host)
    local ok = pcall(function()
        local ids = {}
        for _, id in ipairs(S.RANKS[rankKey]) do ids[id] = true end
        local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
        box:SetAllPoints(wrap)
        if box:SetUnit(target and "target" or "player") == false then error("unit refused") end
        local spec = {
            candidateFilters = { includeSpellIDs = ids },
            initializeFrame = function(b)
                b:SetSize(size, size)
                if target then b:SetPoint("TOPLEFT", box, "TOPLEFT") end
                b:EnableMouse(false)
                local f = S.Field(b, size)
                S.CardShape(f)
                f:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
                S.Kit().Join(f.hpCell, f, rawget(wrap, "gap") < 0 and "left" or nil)
                if target then
                    if b:SetIcon(f.icon) == false then error("icon refused") end
                else
                    S.Picture(f.icon, spell, nil, true)
                end
                S.FieldRun(f, "run")
                S.FieldTime(f)
                wrap.time, wrap.bar = S.BindFieldTimer(b, f, opts)
                wrap.field = f
            end,
        }
        local added
        if target then
            added = box:AddAuraSlot(group .. "Side", "HARMFUL|PLAYER", spec)
        else
            spec.maxFrameCount = 1
            spec.layout = { elementWidth = size, elementHeight = size, elementSpacing = 0 }
            added = box:AddAuraGroup(group .. "Side", "HELPFUL|PLAYER", spec)
        end
        if added == false then error("group refused") end
        box:Show()
        wrap.box = box
    end)
    if ok then return wrap end
    wrap:Hide()
end


-- Native timed plaque face inside an AuraContainer button (e.g. Clearcasting FREE CAST on Enhancement/Elemental):
-- stays inside the plaque bounds shared with higher-priority BOLT/MASTERY overlays, adds
-- a 2 px native SetDurationBar foot line over a dark contrast track and native whole-second SetDurationText on the
-- right. The word always shares the tile's axis, even if the client declines SetDurationText.
do
    local wholeSecFmt
    local function WholeSecFormatter()
        if wholeSecFmt ~= nil then return wholeSecFmt or nil end
        wholeSecFmt = false
        local su = _G.C_StringUtil
        if su and type(su.CreateNumericRuleFormatter) == "function" then
            local ok, f = pcall(su.CreateNumericRuleFormatter)
            if ok and f and pcall(f.SetBreakpoints, f, { { threshold = 0, step = 1, format = "%d" } }) then
                wholeSecFmt = f
            end
        end
        return wholeSecFmt or nil
    end

    S.WholeSecFormatter = WholeSecFormatter

    -- The line at a head's foot, its ground and the seconds at its right; Room(timed, text) puts the word beside them.
    local function HeadClock(face, word, pal)
        local K, runH = S.Kit(), S.TILE.RUN_H
        local barBack = face:CreateTexture(nil, "ARTWORK", nil, 3)
        barBack:SetColorTexture(0, 0, 0, 0.85)
        ns.UI.Unsnap(barBack)
        -- The plaque the line and the seconds stand on: all of the head, in a row only what is filled of it.
        local on = S.CARD.ROW and rawget(face, "hpFill") or face
        local barIn = on == face and 2 or 1
        barBack:SetPoint("BOTTOMLEFT", on, "BOTTOMLEFT", barIn, 1)
        barBack:SetPoint("BOTTOMRIGHT", on, "BOTTOMRIGHT", -barIn, 1)
        barBack:SetHeight(runH + 1)

        local bar = CreateFrame("StatusBar", nil, face)
        bar:SetFrameLevel(face:GetFrameLevel() + 1)
        bar:SetPoint("BOTTOMLEFT", on, "BOTTOMLEFT", barIn, 1)
        bar:SetPoint("BOTTOMRIGHT", on, "BOTTOMRIGHT", -barIn, 1)
        bar:SetHeight(runH)
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        bar:SetStatusBarColor(0.800, 1.000, 0.878)
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(1)

        local yOff = K.TEXT_DROP   -- in the middle of what the line leaves
        local secs = face:CreateFontString(nil, "OVERLAY")
        ns.SetFont(secs, S.TILE.PLAQUE_MIN, "")
        local ink = pal.text
        secs:SetTextColor(ink[1], ink[2], ink[3])
        secs:SetShadowOffset(0, 0)
        secs:SetWordWrap(false)
        if secs.SetMaxLines then secs:SetMaxLines(1) end
        secs:SetJustifyH("RIGHT")
        secs:SetPoint("RIGHT", on, "RIGHT", -3, yOff)
        return bar, barBack, secs, function(timed, text)
            -- In the middle; a word too long to stand there beside its seconds in the middle of what they leave.
            local time = timed and S.TILE.TIME_ROOM or 0
            local long = timed and #text > 6
            word:ClearAllPoints()
            word:SetPoint("CENTER", on, "CENTER", long and -math.floor(time / 2) or K.TEXT_NUDGE, yOff)
            word.hpRoom, word.hpFull = S.CARD.ROOM - (long and time or 2 * time), text
            K.FitPlaque(word)
        end
    end

    -- The same on a preview's head, for a word the game writes with its buff's seconds; left: nil without them.
    function S.HeadSeconds(t, left, dur)
        local p = t.plates[t.kind]
        local clock = rawget(p, "clock")
        if not clock then
            if not left then return end
            clock = { HeadClock(p.plate, p.text, S.Kit().PLAQUES[t.kind]) }
            clock.room, p.clock = p.text.hpRoom, clock
        end
        for i = 1, 3 do clock[i]:SetShown(left ~= nil) end
        if left then clock[1]:SetValue(left / dur); clock[3]:SetText(tostring(left)) end
        clock[4](left ~= nil, S.HeadWord(t.word, t.wordSpell))
        if not left then p.text.hpRoom = clock.room; S.Kit().FitPlaque(p.text) end
    end

    -- The seconds beside the word of an own tile's example (d.secs) while it is unlocked. Without any they go again: first of all, as
    -- the word they stand beside is still on the tile then.
    function S.TileSeconds(t, secs)
        if rawget(t, "hpSecs") == secs then return end
        t.hpSecs = secs
        S.HeadSeconds(t, secs, 15)
    end

    function S.BindTimedPlaque(button, wrap, wordText, paletteKey, opts)
        local K = S.Kit()
        local pal = K.PLAQUES[paletteKey or "swing"] or K.PLAQUES.swing
        local face = CreateFrame("Frame", nil, button, "DisableUntrustedLayoutScriptsTemplate")
        face:SetAllPoints(wrap)
        face:SetFrameLevel(wrap:GetFrameLevel() + 1)
        wordText = S.HeadWord(wordText)
        local word = S.HeadFill(face, pal, wordText, opts and opts.over or "beside")
        if opts and opts.picture then return S.TimedPicture(button, face, word, pal, opts) end

        local bar, barBack, secs, Room = HeadClock(face, word, pal)
        local okBar = false
        if type(button.SetDurationBar) == "function" then
            local running = _G.Enum and _G.Enum.StatusBarTimerDirection and _G.Enum.StatusBarTimerDirection.RemainingTime
            local ok, res = pcall(button.SetDurationBar, button, bar, running ~= nil and { direction = running } or {})
            okBar = ok and res ~= false
        end
        if not okBar then
            bar:Hide()
            barBack:Hide()
        end
        local okTime = false
        if type(button.SetDurationText) == "function" then
            local fmt = WholeSecFormatter()
            local ok, res
            if fmt then ok, res = pcall(button.SetDurationText, button, secs, { textFormatter = fmt }) end
            if not (ok and res ~= false) then ok, res = pcall(button.SetDurationText, button, secs, {}) end
            okTime = ok and res ~= false
        end
        if not okTime then secs:Hide() end
        Room(okTime, wordText)
        face.bar, face.barBack, face.secs, face.word = bar, barBack, secs, word
        return face, okTime, okBar
    end

    -- The same with its own picture (opts.picture: its spell): the word alone in the head, its seconds in the middle of the
    -- picture and its line at the foot, as on every field.
    function S.TimedPicture(button, face, word, pal, opts)
        local at = S.HeadPicture(face, opts.picture, true)
        local bar = CreateFrame("StatusBar", nil, face)
        bar:SetFrameLevel(face:GetFrameLevel() + 1)
        bar:SetPoint("BOTTOMLEFT", at, "BOTTOMLEFT", S.CARD.IN, S.CARD.LINE)
        bar:SetPoint("BOTTOMRIGHT", at, "BOTTOMRIGHT", -S.CARD.IN, S.CARD.LINE)
        bar:SetHeight(ns.UI.MARKS.H)
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        local tone = pal and pal.fill or { 1, 1, 1 }
        bar:SetStatusBarColor(tone[1], tone[2], tone[3])
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(1)
        local running = _G.Enum and _G.Enum.StatusBarTimerDirection and _G.Enum.StatusBarTimerDirection.RemainingTime
        local okBar, took = pcall(button.SetDurationBar, button, bar, running ~= nil and { direction = running } or {})
        okBar = okBar and took ~= false
        if not okBar then bar:Hide() end
        local over = CreateFrame("Frame", nil, face, "DisableUntrustedLayoutScriptsTemplate")
        over:SetAllPoints(at)
        over:SetFrameLevel(face:GetFrameLevel() + 2)
        local secs = over:CreateFontString(nil, "OVERLAY")
        ns.SetFont(secs, S.CARD.TIME, "OUTLINE")
        secs:SetTextColor(1, 1, 1)
        local drop = ns.UI.FigureDrop(S.CARD.TIME)
        secs:SetPoint("CENTER", at, "CENTER", S.Kit().TEXT_NUDGE, drop + S.CARD.UP)
        local fmt, okTime, res = WholeSecFormatter(), false, nil
        if fmt then okTime, res = pcall(button.SetDurationText, button, secs, { textFormatter = fmt }) end
        if not (okTime and res ~= false) then okTime, res = pcall(button.SetDurationText, button, secs, {}) end
        okTime = okTime and res ~= false
        if not okTime then secs:Hide() end
        face.bar, face.secs, face.word = bar, secs, word
        return face, okTime, okBar
    end

    -- Reusable lazy OOC timed plaque sibling frame on UIParent, centred on the tile so it
    -- shares the exact tile plaque spot while the tile sits at alpha 0 out of combat. Used consistently across
    -- every Clearcasting spec (Shaman Enhancement/Elemental, Druid Balance/Feral/Restoration).
    function S.OocPlaque(opts)
        local p = {
            built = false, failed = false, pending = false, retry = false,
            why = "none", arm = "idle", time = nil, bar = nil,
            wrap = nil, box = nil, scale = nil, scalePending = false,
        }

        function p.SyncScale()
            if not p.wrap then return end
            local scale = ns.TwistScale()
            if p.scale == scale then return end
            if Locked() then p.scalePending = true; return end
            p.scalePending = false
            p.scale = scale
            p.wrap:SetScale(scale)
        end

        function p.Attach(parent)
            if not parent or p.built or p.failed then return end
            if Locked() or (S.AurasClosed and S.AurasClosed()) then
                p.pending = true
                if not Locked() and not p.retry then
                    p.retry = true
                    ns.After(1, function()
                        p.retry = false
                        if p.pending then
                            p.Attach(parent)
                            if opts.onRetry then pcall(opts.onRetry) end
                        end
                    end)
                end
                return
            end
            p.pending = false
            local okA, whyA = S.EnsureAuraContainer()
            if not okA then p.failed, p.why = true, whyA; return end
            local ids = {}
            for _, id in ipairs(S.RANKS[opts.rankKey] or {}) do ids[id] = true end
            local ok, err = pcall(function()
                local wrap = CreateFrame("Frame", nil, UIParent)
                wrap:SetFrameStrata("MEDIUM")
                wrap:SetSize(S.CARD.W, S.CARD.HEAD)
                local scale = ns.TwistScale()
                wrap:SetScale(scale)
                S.PlacePlaque(wrap, parent)
                wrap:SetFrameLevel(parent:GetFrameLevel() + (opts.level or 8))
                wrap:Show()
                wrap:SetAlpha(0)
                local box = CreateFrame("AuraContainer", nil, wrap, "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
                box:SetSize(1, 1)
                box:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
                if box:SetUnit("player") == false then error("unit refused") end
                local added = box:AddAuraGroup(opts.group, "HELPFUL|PLAYER", {
                    maxFrameCount = 1,
                    candidateFilters = { includeSpellIDs = ids },
                    layout = { elementWidth = 1, elementHeight = 1, elementSpacing = 0 },
                    initializeFrame = function(b)
                        b:SetSize(1, 1)
                        b:EnableMouse(false)
                        local _, okTime, okBar = S.BindTimedPlaque(b, wrap, opts.word or "FREE CAST", opts.palette or "swing", { over = "alone" })
                        p.time, p.bar = okTime, okBar
                    end,
                })
                if added == false then error("group refused") end
                box:Show()
                p.wrap, p.box, p.scale = wrap, box, scale
            end)
            if not ok then
                p.failed, p.why = true, tostring(err):sub(1, 32)
                S.RetryAura(p, function()
                    if p.built or not p.failed then return end
                    p.failed = false
                    p.Attach(parent)
                    if p.built and opts.onRetry then pcall(opts.onRetry) end
                end)
                return
            end
            p.built, p.why = true, "built"
        end

        function p.Sync(parent, on, optOn, unlocked, skipWhy)
            local owned = parent and parent.hcAnchorKey and S.UnifiedCardOwns and S.UnifiedCardOwns(parent.hcAnchorKey)
            local wantOoc = on == true and optOn == true and not owned and not S.inCombat and not unlocked and ns.ClassDisplaysOn()
            if wantOoc and parent and not p.built and not p.failed then
                p.Attach(parent)
            elseif on == true and optOn == true and S.inCombat and parent and not p.built and not p.failed then
                p.pending = true
            elseif not (on == true and optOn == true) then
                p.pending = false
            end
            p.SyncScale()
            if p.wrap then S.Visible(p.wrap, wantOoc) end
            local arm
            if not optOn then arm = "option"
            elseif not on then arm = skipWhy or "tileOff"
            elseif S.inCombat then arm = "fight"
            elseif unlocked then arm = "unlocked"
            elseif p.built then arm = "armed"
            elseif p.failed then arm = "failed"
            elseif p.pending then arm = "pending"
            else arm = "idle" end
            p.arm = arm
            return arm
        end

        function p.Status()
            if p.built then return "built" end
            if p.failed then return "failed:" .. tostring(p.why):sub(1, 24) end
            if p.pending then return "pending" end
            return "none"
        end

        function p.Reset()
            p.built, p.failed, p.pending, p.retry = false, false, false, false
            p.why, p.arm, p.time, p.bar = "none", "idle", nil, nil
            p.wrap, p.box, p.scale, p.scalePending = nil, nil, nil, false
        end

        return p
    end
end

-- Running: a foot line of 2 in the signal (run by default) inside the key line, a black line over it; a StatusBar
-- the module (or the game: SetDurationBar) runs from 1 to 0. It is no count: counts are figures (S.SetCount).
function S.FieldRun(field, tone)
    local bar = rawget(field, "hpRun")
    if not bar then
        local over = Over(field)
        local card = rawget(field, "hpCardW") ~= nil
        local cardFace = rawget(field, "hpCardFace") == true
        local inset = cardFace and 4 or (card and S.CARD.IN or 2)
        local up = cardFace and 3 or (card and S.CARD.LINE or 1)
        local high = card and ns.UI.MARKS.H or S.TILE.RUN_H
        local back
        if card then
            back = S.CardStrip(over, field)
        else
            back = over:CreateTexture(nil, "ARTWORK")
            back:SetColorTexture(0, 0, 0, 0.85)
            ns.UI.Unsnap(back)
            back:SetPoint("BOTTOMLEFT", field, "BOTTOMLEFT", 1, 1)
            back:SetPoint("BOTTOMRIGHT", field, "BOTTOMRIGHT", -1, 1)
            back:SetHeight(S.TILE.RUN_H + 1)
        end
        bar = CreateFrame("StatusBar", nil, over)
        -- Clear of the points that cut the field's corners.
        bar:SetPoint("BOTTOMLEFT", field, "BOTTOMLEFT", inset, up)
        bar:SetPoint("BOTTOMRIGHT", field, "BOTTOMRIGHT", -inset, up)
        bar:SetHeight(high)
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(1)
        bar.back = back
        bar:Hide(); back:Hide()
        field.hpRun = bar
        if card and rawget(field, "hpTime") then S.FieldTime(field) end   -- the middle over it
        tone = tone or "run"
    end
    if tone and bar.hpTone ~= tone then
        local t, keyName = SpecTone(tone, "run")
        if bar._runCol ~= t.line then
            bar._runCol = t.line
            bar:SetStatusBarColor(t.line[1], t.line[2], t.line[3])
        end
        bar.hpTone = keyName
    end
    return bar
end

-- share: what is left (0..1), nil hides the line.
function S.SetRun(field, share, tone)
    local bar = S.FieldRun(field, tone)
    if not (Plain(share) and type(share) == "number") then
        if bar._runShown ~= false then
            bar:Hide(); bar.back:Hide()
            bar._runShown, bar._runVal = false, nil
        end
        return bar
    end
    if rawget(field, "hpMarks") then return bar end   -- its foot is the marks': the time stands as a figure
    local v = math.max(0, math.min(1, share))
    if bar._runVal ~= v then
        bar:SetValue(v)
        bar._runVal = v
    end
    if bar._runShown ~= true then
        bar:Show(); bar.back:Show()
        bar._runShown = true
    end
    return bar
end

-- Missing: a frame of one unit in ember on the key line (and a notice says what is missing).
local MISS_EDGE_KEYS = { "top", "left", "right", "bottom" }
function S.SetMiss(field, on)
    local want = on == true
    local lines = rawget(field, "hpMiss")
    if not lines then
        if not (want and ns.UI.Lines) then return end
        lines = ns.UI.Lines(Over(field), SIGNAL.miss.line, 0, "OVERLAY", 7)
        -- Along the key line, whose corners are cut.
        if rawget(field, "hpCell") then
            for _, side in ipairs({ { "top", "TOPLEFT", "TOPRIGHT", 2, 0 }, { "bottom", "BOTTOMLEFT", "BOTTOMRIGHT", 2, 0 },
                { "left", "TOPLEFT", "BOTTOMLEFT", 0, 2 }, { "right", "TOPRIGHT", "BOTTOMRIGHT", 0, 2 } }) do
                local line, x, y = lines[side[1]], side[4], side[5]
                line:SetPoint(side[2], field, side[2], x, -y)
                line:SetPoint(side[3], field, side[3], -x, y)
            end
        end
        field.hpMiss = lines
    elseif field.hpMissing == want then
        return
    end
    for i = 1, 4 do lines[MISS_EDGE_KEYS[i]]:SetShown(want) end
    field.hpMissing = want
end

-- In one call: "ready" (lit; the module shows its glow), "run" (lit, the foot line at share in tone), "wait"
-- (drained and darkened, opaque), "miss" (lit, the ember frame), "off" or nil (lit, nothing more).
function S.FieldState(field, state, share, tone)
    S.Lit(field, state ~= "wait")
    if state == "miss" or rawget(field, "hpMiss") then S.SetMiss(field, state == "miss") end
    if state == "run" then
        S.SetRun(field, share or 1, tone)
    elseif rawget(field, "hpRun") then
        S.SetRun(field, nil)
    end
    field.hpState = state
end

-- A word over a field only where it tells a state (TAUNT under Seal of Fury, TAUNTS, x2): 13 OUTLINE, its foot
-- 6 over the field or the highlight's room (S.GlowRoom), whichever is more; gold for ready (now), light ember for a
-- warning (miss), dim otherwise. Static names (SWIFT, TRAP, NOVA, SPEAR, SNAP) are none. nil or "" hides it.
function S.Label(field, word, tone)
    local fs = rawget(field, "hpLabel")
    if not fs then
        fs = field:CreateFontString(nil, "OVERLAY")
        ns.SetFont(fs, S.TILE.LABEL_SIZE, "OUTLINE")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        field.hpLabel = fs
    end
    if word == nil or word == "" then
        if fs._lblWord ~= "" then
            fs._lblWord, fs._lblTone, fs._lblGlow = "", nil, nil
            fs:SetText(""); fs:Hide()
        end
        return fs
    end
    local gk = S.GlowKind()
    if fs._lblWord == word and fs._lblTone == tone and fs._lblGlow == gk then return fs end
    local w, h = Measure(field, S.TILE.FIELD, S.TILE.FIELD)
    local _, up = S.GlowRoom(w, h)
    fs:ClearAllPoints()
    fs:SetPoint("BOTTOM", field, "TOP", 0, math.max(S.TILE.LABEL_GAP, up or 0))
    local _, name = SpecTone(tone)
    local c = name == "now" and SIGNAL.now.line or (name == "miss" and SIGNAL.miss.text) or S.DIM
    fs:SetTextColor(c[1], c[2], c[3])
    fs:SetText(word)
    fs:Show()
    fs.hpTone = name
    fs._lblWord, fs._lblTone, fs._lblGlow = word, tone, gk
    return fs
end

-- A spell's picture on a texture (specs: spell IDs or keys of S.RANKS, the first the client tells). None told, which
-- happens for a moment after a login: the question mark, never the bare black ground or the last spell's picture, and it
-- is asked for again every second. calm: only out of a fight, for what hangs in the game's own frames.
S.NO_ICON = 134400   -- Interface\\Icons\\INV_Misc_QuestionMark
do
    local untold, waiting = {}, false
    -- Auto Shot is a hunter's whole card between two strikes: its icon from the game's data, whatever the client tells.
    local ART = { autoShot = 132369 }
    local function Told(a, b)
        local texture = ART[a] or S.SpellTexture(a)
        if texture == nil and b ~= nil then texture = S.SpellTexture(b) end
        if texture == 0 then return nil end   -- no file: drawn as nothing
        return texture
    end
    local Ask
    local function Again()
        if waiting then return end
        waiting = true
        ns.After(1, Ask)
    end
    function Ask()
        waiting = false
        local locked = Locked()
        for texture, want in pairs(untold) do
            if not (locked and want.calm) then
                local got = Told(want.a, want.b)
                if got then untold[texture] = nil; texture:SetTexture(got) else want.left = want.left - 1 end
                if want.left <= 0 then untold[texture] = nil end   -- a minute: the client does not know it
            end
        end
        if next(untold) then Again() end
    end
    function S.Picture(texture, a, b, calm)
        local got = Told(a, b)
        texture:SetTexture(got or S.NO_ICON)
        if got then untold[texture] = nil; return end
        untold[texture] = { a = a, b = b, calm = calm, left = 60 }
        Again()
    end
    -- The texture shows something else now.
    function S.PictureDone(texture) untold[texture] = nil end
end
-- Of a row's two pictures it is the one that shows this spell, wherever the frame around them points.
function S.SetIcon(field, key)
    local card = S.CARD.ROW and rawget(field, "hpCore")
    local mate = card and card.hpMain == field and card.hpMate
    S.Picture((mate and rawget(mate, "hpShown") == key and mate or field).icon, key)
end

-- Bright and lit, or waiting: drained and darkened to S.TILE.WAIT_SHADE, opaque, so the world does not
-- show through it (transparent it looks milky on a bright world). field.hpShade: the shade it has.
local function Shade(field, on)
    local lit = on == true
    if field._lit == lit then return end
    field._lit = lit
    local v = lit and 1 or S.TILE.WAIT_SHADE
    field.icon:SetDesaturated(not lit)
    field.icon:SetVertexColor(v, v, v)
    field.icon:SetAlpha(1)
    field.hpShade = v
end
function S.Lit(field, on)
    local card = S.CARD.ROW and rawget(field, "hpCore")
    if card and card.hpMate and card.hpMain == field then
        -- Of a row's two pictures the one that is meant takes it; the other is dark only while its spell cools, in an example
        -- where its word says so (S.Words, cools).
        local to = S.CardMeant(field)
        local rest = to == field and card.hpMate or field
        local key = rawget(rest, "hpShown")
        Shade(rest, not (key and (key == rawget(card, "hpCools") or S.Ready and S.Ready(key) == "cooling")))
        return Shade(to, on)
    end
    return Shade(field, on)
end

-- Settings the tile kit follows: the tile look's highlight (Tile look page).
function S.GlowKind() return ns.Twist.GlowKind() end
function S.GlowColor() return ns.db and ns.db.twistGlowColor or "gold" end
-- The room the chosen highlight wants beside a lit field of w x h (h defaults to w), and over it for a
-- label: every tile keeps its neighbours that far, so a highlight never lies on another field (Twist.lua,
-- GlowRoomFor).
function S.GlowRoom(w, h) return S.Kit().GlowRoom(S.GlowKind(), w, h or w) end

-- All spec core files have loaded cleanly; publish ns.Specs for downstream modules.
ns.Specs = S
ns._specs = nil

