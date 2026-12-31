-- Media.lua: the sounds and fonts a setting can name, and how one is played or resolved.
--
-- A setting holds a key, never a path: "none", "own:<file>" (shipped with the addon), "kit:<id>"
-- (one of the game's sound kits), "game:<path>" (a font of the game) or "lsm:<name>" (whatever other
-- addons registered with LibSharedMedia, when one of them brought the library). A key that no
-- longer resolves, its addon gone, is silence or the addon's own font.
--
-- The addon's own font, "own:House", is HIVE Highway for everyone
-- (Media/HIVEHighway.ttf, design v2),
-- built by tools/house_font.py from the unchanged originals only, Blue Highway Bold (Typodermic, CC0)
-- as TrueType with its capitals 0.70 em high, as Overpass's, and Overpass Bold's glyphs for the
-- characters it lacks (Cyrillic among them), as a whole under the SIL Open Font License
-- (Media/HIVEHighway-OFL.txt). Nothing of EllesmereUI's "EUI Highway" is in it. It stands at the size
-- asked for, with EllesmereUI and without. Expressway itself may never be shipped
-- (Typodermic's licence). "own:Overpass" keeps the shipped Overpass (Media/Overpass-OFL.txt)
-- as a choice; "ext:Expressway", an earlier choice, still names Expressway where its file is there.
-- Overpass stays the font of the amounts (HIVEAmount and the others are made from it) and, with the
-- house font chosen, of the running text of the windows (ns.SetBodyFont).
local _, ns = ...
-- Once, at 0.80.0: every saved choice of font becomes HIVE Highway (Core.lua,
-- ns.InitDB); a choice made after that stays. The marker is the addon's own, no setting to reset.
-- Before the paused upgrade session returns: InitDB runs in it too and must not lose the marker.
if ns.DEFAULTS and ns.DEFAULTS.fontV2 == nil then ns.DEFAULTS.fontV2 = false end
if ns.INTERNAL_KEYS then ns.INTERNAL_KEYS.fontV2 = true end
if ns.legacyPresent then return end -- Migration.lua owns the paused upgrade session.
local L = ns.L

local SOUND_DIR = "Interface\\AddOns\\HIVECombat\\Media\\Sounds\\"
local CUSTOM_SOUND_DIR = "Interface\\AddOns\\HIVECombatSounds\\"
local CUSTOM_SOUND_MAX = 50
local CUSTOM_SOUND_EXT = { ogg = true, mp3 = true }
ns.CUSTOM_SOUND_DIR = CUSTOM_SOUND_DIR
ns.CUSTOM_SOUND_MAX = CUSTOM_SOUND_MAX
function ns.SafeSoundCheck(v)
    if type(v) == "string" and v:sub(1, 5) == "file:" then return "file:custom" end
    return tostring(v)
end
local FONT_DIR  = "Interface\\AddOns\\HIVECombat\\Media\\"

-- Written by tools/sounds.py. The count chimes play one rising note per seal.
local OWN_SOUNDS = {
    { "Chime1", "Chime" },
    { "Chime2", "Chime, 2 notes" },
    { "Chime3", "Chime, 3 notes" },
    { "Chime4", "Chime, 4 notes" },
    { "Spark", "Spark" },
    { "Nudge", "Nudge" },
    { "Tick", "Tick" },
    { "Bell", "Bell" },
    { "Gust", "Gust" },
    -- The pull light's (PullLight.lua): a pull on red.
    { "Camera", "Speed camera" },
    { "Horn", "Horn" },
    -- Not made by tools/sounds.py.
    { "Saber", "Saber" },
}

-- Sound kits by the IDs of the client's own SOUNDKIT table (1.60.1.70862).
local GAME_SOUNDS = {
    { 8959, "Raid Warning" },
    { 8960, "Ready Check" },
    { 3175, "Map Ping" },
    { 12889, "Alarm Clock" },
    { 12867, "Alarm Clock 2" },
    { 12197, "Boss Emote" },
    { 37666, "Boss Whisper" },
    { 8459, "PvP Queue Ready" },
    { 878, "Quest Complete" },
    { 880, "Group Invite" },
    { 3081, "Whisper" },
    { 18019, "Toast" },
    { 31578, "Epic Loot" },
    { 63971, "Legendary Loot" },
    { 278769, "Event Chime" },
    { 120, "Coins" },
}

local BUILTIN_SOUND_NAMES = { none = true }
if L and L.NONE then BUILTIN_SOUND_NAMES[L.NONE:lower()] = true end
for i = 1, #OWN_SOUNDS do BUILTIN_SOUND_NAMES[OWN_SOUNDS[i][2]:lower()] = true end
for i = 1, #GAME_SOUNDS do BUILTIN_SOUND_NAMES[GAME_SOUNDS[i][2]:lower()] = true end

local EXPRESSWAY = "Interface\\AddOns\\EllesmereUI\\media\\fonts\\Expressway.TTF"
ns.TIMER_FONT = FONT_DIR .. "HIVETimer.ttf"
local HIGHWAY    = FONT_DIR .. "HIVEHighway.ttf"
local OVERPASS   = FONT_DIR .. "Overpass-Bold.ttf"
-- Overpass runs a tenth wider than Expressway, which every size in the addon was laid out for: Overpass is
-- asked a size smaller. HIVE Highway the size itself: Blue Highway's own widths are within a few hundredths of
-- what the file shipped before had (tools/house_font.py), a little under Expressway's.
local OVERPASS_SCALE = 0.92
-- The fonts an amount from a combat log line is set in (tools/amount_fonts.py, Media/HIVEAmount.txt):
-- Overpass Bold with every glyph but the figures emptied, and the same with the figures emptied too.
local AMOUNT     = FONT_DIR .. "HIVEAmount.ttf"
local BLANK      = FONT_DIR .. "HIVEBlank.ttf"
local COUNT      = FONT_DIR .. "HIVECount.ttf"
-- And for a line whose extra figures stand in parentheses (the push mode, below): the amount font
-- with a parenthesis that pushes what follows it away, and the count font with one that a number
-- behind it falls into.
local PUSH       = FONT_DIR .. "HIVEPush.ttf"
local PAREN      = FONT_DIR .. "HIVECountParen.ttf"

local GAME_FONTS = {
    { "Fonts\\FRIZQT__.TTF", "Friz Quadrata" },
    { "Fonts\\ARIALN.TTF", "Arial Narrow" },
    { "Fonts\\MORPHEUS.TTF", "Morpheus" },
    { "Fonts\\skurri.ttf", "Skurri" },
}

ns.DEFAULT_FONT = "own:House"
ns.EXPRESSWAY_FONT = "ext:Expressway"
ns.OVERPASS_FONT = "own:Overpass"

-- The addon's own fonts are files of its own. A FontString has no font until one loads, so a file
-- that is not there leaves none, and this client loads a font file only once a text is set in it,
-- and a moment after that (seen in game; more of it below, at the amount fonts). What was set
-- before a font stood was left in the game's own font. So HIVE Highway and Overpass are asked for
-- with texts of their own, a no is asked again, and when one stands whatever was set before is set
-- anew (Display.lua, ns.HouseFontCame; the running text here, RefreshBodyFonts). Until Highway
-- stands, the addon shows in Overpass where that stands, and then in Highway without a reload. No
-- other addon is waited for: both files are the addon's own.
-- Two texts each, as it is not known which of them makes the client load a file: one off the
-- screen, as Overpass has had from the start (Twist.lua), and one on it that is never seen.
local LOAD_TEXT = "HIVE Combat"
local HOUSE_ASK = 0.5   -- seconds between two askings
-- Not without end: a font file new to the addon's folder does not load before the game is started anew
-- (an update with only a /reload: new files need a restart of the client). The addon's own fonts are
-- asked for HOUSE_WAIT from the first asking at most, then no more: the addon says once in the chat that a restart
-- is needed (L.FONT_RESTART), Overpass stays where it stands (the game's own font where it does not either), and
-- /hc check names it (wait=gaveUp). A slow start of the game has its fonts within seconds.
local HOUSE_WAIT = 180  -- seconds
local houseSince, houseGaveUp, houseSaid
local probes = {}
local function Stands(path)
    local pair = probes[path]
    if pair == true then return true end
    if not pair then
        local off, on = UIParent:CreateFontString(nil, "BACKGROUND"), UIParent:CreateFontString(nil, "BACKGROUND")
        off:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", -50, -50)
        on:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
        on:SetAlpha(0)
        pair = { off, on }
        probes[path] = pair
    end
    local stands = false
    for i = 1, #pair do
        local probe = pair[i]
        if not probe:GetFont() then
            pcall(probe.SetFont, probe, path, 12, "")
            if not probe:GetFont() then pcall(probe.SetText, probe, path == ns.TIMER_FONT and "01:42" or LOAD_TEXT) end
        end
        stands = stands or probe:GetFont() ~= nil
    end
    if not stands then return false end
    for i = 1, #pair do
        pcall(pair[i].SetText, pair[i], "")
        pair[i]:Hide()
    end
    probes[path] = true
    return true
end

local asked                    -- when the addon's own fonts were last asked for
local highway, overpass, timer = false, false, false
-- An earlier choice of Expressway (ext:Expressway) is asked for where EllesmereUI is installed, a
-- while at most: EllesmereUI no longer brings the file, and the cards stand in Highway meanwhile.
local EXPRESSWAY_WAIT = 180    -- seconds
local expressway = false
local expresswayAsked, expresswaySince

-- EllesmereUI is installed: Expressway may be had from it.
local function Ellesmere()
    return (C_AddOns and C_AddOns.DoesAddOnExist and C_AddOns.DoesAddOnExist("EllesmereUI")) and true or false
end

local RefreshSoon   -- the running text set anew (below, at ns.SetBodyFont)

-- The addon's own font as it stands now: Highway once it stands, Overpass before it (the step
-- between; a text set while neither stands keeps the game's font until one does).
local function House()
    return highway and HIGHWAY or OVERPASS
end

-- HOUSE_WAIT is over and a font is still missing: no more asking, the probes' texts emptied, one line in the chat.
local function GiveUp()
    houseGaveUp = true
    for _, pair in pairs(probes) do
        if pair ~= true then
            for i = 1, #pair do
                pcall(pair[i].SetText, pair[i], "")
                pair[i]:Hide()
            end
        end
    end
    if not houseSaid and ns.Print and L and L.FONT_RESTART then
        houseSaid = true
        ns.Print(L.FONT_RESTART)
    end
end

function ns.HouseFont()
    if (highway and overpass and timer) or houseGaveUp then return House() end
    local now = GetTime()
    if asked and now - asked < HOUSE_ASK then return House() end
    asked = now
    houseSince = houseSince or now
    local came = false
    if not highway and Stands(HIGHWAY) then highway, came = true, true end
    if not overpass and Stands(OVERPASS) then overpass, came = true, true end
    if not timer and Stands(ns.TIMER_FONT) then timer, came = true, true end
    -- One stands at last: what was set before it stood is set anew.
    if came then
        RefreshSoon()
        if ns.HouseFontCame then ns.HouseFontCame() end
    end
    if not (highway and overpass and timer) and now - houseSince >= HOUSE_WAIT then GiveUp() end
    return House()
end
-- Whether a font of the addon's own may still come: a packaged face is asked for, does not stand, and
-- HOUSE_WAIT is not over.
function ns.HouseFontOpen()
    return not (highway and overpass and timer) and not houseGaveUp
end

-- An earlier choice of Expressway: whether its file stands. Asked at most every HOUSE_ASK, and for
-- EXPRESSWAY_WAIT from the first asking; only where EllesmereUI is installed.
local function ExpresswayStands()
    if expressway then return true end
    if not Ellesmere() then return false end
    local now = GetTime()
    expresswaySince = expresswaySince or now
    if now - expresswaySince > EXPRESSWAY_WAIT then return false end
    if expresswayAsked and now - expresswayAsked < HOUSE_ASK then return false end
    expresswayAsked = now
    if not Stands(EXPRESSWAY) then return false end
    expressway = true
    RefreshSoon()
    return true
end

-- The size to ask a font for so that it fills about what the same size of Expressway would: Highway and
-- Expressway the size itself, Overpass and the amount fonts made from it a tenth smaller.
function ns.FontSize(path, size)
    if path == OVERPASS or path == AMOUNT or path == BLANK or path == PUSH then return math.floor(size * OVERPASS_SCALE + 0.5) end
    return size
end

-- An amount from one of the player's own combat log lines. The line cannot be read, only shown,
-- so three fonts and the client's own layout leave its amount and nothing else (Display.lua, NewLine):
--   the amount font draws the line's figures and no letter; the blank font draws nothing, so the
--   line set in it ends where the amount begins, behind the line's raid markers, and the amount's
--   field begins there. That leaves every figure of the line. A line that has figures beside its
--   amount (what was blocked, absorbed or overkill, figures in a name) is not shown at all: the
--   count font draws the figures and the comma as solid blocks with pair kerning, so that blocks
--   side by side overlap and a numeric word, "1,234" too, fits its field. Separate numeric words
--   need separate lines (LineIsClean).
-- An amount of a thousand and more stands with a separator, as the game writes it
-- (BreakUpLargeNumbers): "1,234", in a German client "1.234", in an esES one "1234". The amount font draws neither, so
-- it stands as 1234, whole. With the figures kerned alone, "1,234" is
-- two blocks, wider than the field, and whether "1,234 (12 Blocked)" takes a line more than
-- "1,234" alone hangs on what a client does with a word that wide, which the check would not ask
-- (a client that lets it stand on its line would pass the check and show
-- 123412). So the comma is a block, kerned into the figures, and the check asks that it is and
-- that such an amount takes three lines alone and more with a blocked part. A comma elsewhere in
-- a line counts as a figure would: that line shows no amount. The period cannot be a block: it
-- ends every line's school ("Physical."). A German "1.234" is one block only where the client
-- lays an empty glyph out as nothing; the German check asks that too (LocaleLinesWhy).
-- What went wrong with one font and a field of a fixed width, seen in game: a
-- blocked hit's 412 and its "(12 Blocked)" stood as 41212, raid markers stood before the amount,
-- and two markers pushed a 206 out of its field until "2" was left of it.
--
-- What the client does with a font of that kind, measured there the same day with the test
-- addon's digits font (figures where they stand, all else empty) on 115 of the player's own
-- lines and a made-up one taken apart: a raid marker is as wide as the font is high; an empty
-- glyph adds nothing, whatever its advance; colours and links add nothing; but every space adds
-- a pixel. The blank line therefore ends a pixel past the amount's beginning for each space
-- behind the amount: one for a plain hit, two for a critical one (a line with more behind its
-- amount is not shown). So the amount font draws each figure AMOUNT_SHIFT to the right of where
-- it stands: the field can begin that far into the amount without cutting a figure, and never
-- begins before it, where a marker ends. An earlier build of the amount and the blank font
-- (figures half a font height to the right) stood in the client once, at /hc test (16:57: 412
-- and nothing else, on a black ground then) and passed that build's check. The old count font
-- failed in the client at 19:02: oversized words were clipped, not put on separate lines.
-- The replacement's kerning and 72px field distinguished a clean line (3) from blocked,
-- overkill and numbered-name examples (4) at 19:24. Actual combat remains to be checked.
local AMOUNT_SHIFT = 0.60   -- of the font's height; tools/amount_fonts.py builds the font by it
-- The count font's figures are this wide, in font heights, and its field this wide, in pixels,
-- at COUNT_PX. A numeric word fits the 72px field; two do not. The 44px pass checks only that
-- a wrapped client token is broken at all, never how many numeric words it contains.
local COUNT_ADVANCE = 8
local COUNT_PX, COUNT_FIELD, COUNT_NARROW = 8, 72, 44
-- The wide frame: a client that breaks a line after the last glyph
-- with a width, not before the word that no longer fits, carries the head's inkless words and their
-- spaces (a pixel each) onto the amount's line. Seven of them took "412" past the 72px field
-- ("Your Windfury Weapon hit Low Plains Buzzard": every such line refused). Framed by five markers
-- with no space between them (40 at 8px) in a field of 100, the amount's line has room for about
-- thirty, and still a marker and a number (40 + 64), or two numbers, cannot share one. Used where
-- the client passes the check with it (ns.countWide); otherwise the 72px field as before.
local COUNT_WIDE_FIELD, WIDE_MARKERS = 100, 5

-- The push mode: a hit that was blocked,
-- absorbed or killed its target has a second number in its line, always in parentheses behind
-- the period ("412 Physical. (12 Blocked)", "128 Physical. (140 Overkill)"; Blizzard's
-- CombatLogUtil.GenerateDamageResultString). The amount stands as before, the line in the push
-- font: its "(" is a tiny square at the end of an advance of PUSH_ADVANCE, so everything behind
-- a parenthesis stands that far to the right, and the field, PUSH_FIELD wide from where the blank
-- line ends, holds the amount and nothing else. The count font for it lets a number behind a "("
-- fall together, so that the check's question becomes "exactly one number outside parentheses".
-- What is shown at an overkill is the line's amount: Blizzard's, the hit less the overkill
-- (Blizzard_CombatLogProcessor.lua, "amount = amount - overkill"), never anything counted here.
-- A "(" in the target's name pushes the amount itself away: the field stays empty, no number.
-- The field begins a pixel into the amount for every space behind it (a blocked, absorbed and
-- critical overkill has many): the push font draws its figures PUSH_SHIFT to the right, enough
-- for PUSH_TAIL spaces at the smallest size a message can have (half of 28, 13 pixels).
-- Its right end is no longer the amount's: a mirrored amount begins PUSH_SLOT of the widest
-- figure (FIGURE_EM) before its anchor, and a message with more than one amount from a line
-- goes on as before (Display.lua). All of it is asked of the client first (PushWhy); where it
-- does not hold, a line with a second number gets no amount, as before.
local PUSH_SHIFT = 1.50     -- of the font's height; tools/amount_fonts.py builds HIVEPush by it
local PUSH_ADVANCE = 16     -- of the font's height: the parenthesis' advance in HIVEPush
local PUSH_FIELD = 9        -- of the font's height: the field (nine figures and the shift)
local PUSH_SLOT = 4         -- figures
local FIGURE_EM = 0.6575    -- Overpass Bold's widest figure ("0", 1315 of 2000)
local PUSH_TAIL = 16        -- spaces: Blizzard's most behind an amount are 13 (enUS), 14 (deDE)
local PAREN_MAX = 12        -- pixels at COUNT_PX that a number in parentheses may still take

-- This client loads a font file only once a text is set in it that it has to lay out. SetFont
-- alone answers no and GetFont nothing, however often and whenever they are asked. Seen in game,
-- with the client's reads of the files watched: of nine files asked for after
-- login, the five that were also given a text on the screen were read, each in its second, and
-- the four that were only asked for were not; the two fonts below were read two seconds after
-- the first /reload that gave them a text, having never been read in a day of asking. So each
-- has a text of its own on the screen from the start (LOAD_TEXT, above): letters, which none of them
-- draws. It is the text the two fonts of the earlier build were seen to load with; whether
-- another would do, one without any width, has not been tried. The third font has now been
-- measured after loading in the client too. A missing font is asked again at the next fight.
local MARKER = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8.blp:0|t"

-- A line as the game builds one of a swing (Blizzard_CombatLogProcessor.lua, GenerateMessage):
-- a raid marker on each unit, the units and the action as links (whose data, figures and spaces
-- among it, is no part of what is laid out), spell, amount and school in the colour of the
-- player's own lines made brighter. For the check below and for /hc test. MadeHead: up to its
-- target, MadeLine: all of it. words: the line's language (English unless given).
-- The words of a swing's line. A letter draws nothing in any of the three fonts: what the words
-- change is where their spaces stand, and a word with a figure in it would be a number. first and
-- last make the target's name; letters are signs of the language that the check asks the fonts
-- to leave without ink.
local ENGLISH = {
    your = "Your", melee = "Melee", hit = "hit", school = "Physical", crit = "(Critical)",
    blocked = "(%s Blocked)", absorbed = "(%s Absorbed)", overkill = "(%s Overkill)", separator = ",",
    first = "Hollow", last = "Mob", letters = "",
}
local function MadeHead(target, unmarked, words)
    words = words or ENGLISH
    local mark = "|Hicon:%d:%s|h|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_%d.blp:0|t|h"
    return (unmarked and "" or mark:format(4, "source", 3)) .. "|Hunit:Player-1-00000001:Sample|h" .. words.your .. "|h "
        .. "|Haction:SWING_DAMAGE|h|cffffffff" .. words.melee .. "|r|h |Haction:SWING_DAMAGE|h" .. words.hit .. "|h "
        .. (unmarked and "" or mark:format(128, "dest", 8)) .. "|Hunit:Creature-0-1-2-3-4-0000000001:" .. target .. "|h" .. target .. "|h"
end
local function MadeLine(target, amount, result, unmarked, words)
    words = words or ENGLISH
    return MadeHead(target, unmarked, words) .. " |cffffffff" .. amount .. "|r |cffffffff" .. words.school .. "|r."
        .. (result and (" " .. result) or "")
end
ns.MadeLine = MadeLine

-- German and Spanish, as the client has them: its own strings (GlobalStrings), read where the
-- check is made, so that the check's lines are the client's. In Blizzard's live and classic
-- clients (Ketho's BlizzardInterfaceResources, deDE and esES/esMX) their lines
-- are built as English ones are: "Euer Schlag trifft <Ziel> 412 Körperlicher. (Kritisch)",
-- "Tu Golpe alcanzó <objetivo> 412 Físico. (Crítico)", the same format, the target's marker before
-- its name, the amount behind it, results behind the period. Between thousands: "." in German,
-- nothing in esES ("1234"), "," in esMX. That Forever's are the same is not known: they are asked,
-- and a client whose are otherwise is not taken. A plain string or nil.
local function Said(name)
    local text = _G[name]
    if type(text) == "string" and ns.Plain(text) then return text end
    return nil
end
local LINE_FORMAT = "%s %s %s %s %s. %s %11$s"   -- TEXT_MODE_A_STRING_1: source, spell, action, target, value, result
local UNIT_FORMAT = "%s|Hunit:%s:%s|h%s|h"       -- a unit: its raid marker, then its name
local GERMAN_WORDS = {
    your = "UNIT_YOU_SOURCE_POSSESSIVE", melee = "ACTION_SWING", hit = "ACTION_SWING_DAMAGE",
    school = "STRING_SCHOOL_PHYSICAL", crit = "TEXT_MODE_A_STRING_RESULT_CRITICAL",
}
local GERMAN_RESULTS = {
    blocked = "TEXT_MODE_A_STRING_RESULT_BLOCK", absorbed = "TEXT_MODE_A_STRING_RESULT_ABSORB",
    overkill = "TEXT_MODE_A_STRING_RESULT_OVERKILLING",
}
-- The languages checked in their own words: the target's name of the check's lines, and the
-- letters beyond ASCII the three fonts have to leave without ink (Media/HIVE*.ttf: all of them
-- are empty glyphs, tools/amount_fonts.py). A separator the check knows how to ask: "." (a German
-- "1.234": one block only where the client lays an empty glyph out as nothing), "," (a block of
-- the count font, as in English) or none at all ("1234"). Any other ("1 234": two words) is not.
local LANGUAGES = {
    deDE = { first = "Große", last = "Ödnis", letters = "ÄÖÜäöüß" },
    esES = { first = "Dragón", last = "Añejo", letters = "ÁÉÍÓÚÜÑáéíóúüñ" },
    esMX = { first = "Dragón", last = "Añejo", letters = "ÁÉÍÓÚÜÑáéíóúüñ" },
}
local SEPARATORS = { ["."] = true, [","] = true, [""] = true }
local function LocaleWords(locale)
    local language = LANGUAGES[locale]
    if not language then return nil end
    local separator = Said("LARGE_NUMBER_SEPERATOR")
    if Said("TEXT_MODE_A_STRING_1") ~= LINE_FORMAT or Said("TEXT_MODE_A_STRING_VALUE_SCHOOL") ~= "%s %s"
        or Said("TEXT_MODE_A_STRING_SOURCE_UNIT") ~= UNIT_FORMAT or Said("TEXT_MODE_A_STRING_DEST_UNIT") ~= UNIT_FORMAT
        or not (separator and SEPARATORS[separator]) then
        return nil
    end
    local words = { separator = separator, first = language.first, last = language.last, letters = language.letters }
    for key, name in pairs(GERMAN_WORDS) do
        local text = Said(name)
        -- No figure, no code of the chat's, no place of a format.
        if not text or text == "" or text:find("[%d|%%]") then return nil end
        words[key] = text
    end
    for key, name in pairs(GERMAN_RESULTS) do
        local text = Said(name)
        if not text then return nil end
        local rest, places = text:gsub("%%[sd]", "")
        if places ~= 1 or rest:find("[%d|%%]") then return nil end
        words[key] = text
    end
    return words
end
local function Locale() return GetLocale and GetLocale() end
-- The language whose own words the checks ask besides English, or nil (English, or not checked).
local function OwnWords()
    local locale = Locale()
    if type(locale) == "string" and LANGUAGES[locale] then return locale end
end
-- How wide one pixel of the screen is in UIParent's units, where the rulers stand: 1 where the UI scale
-- fits the screen pixel for pixel (every width then a whole number), more at a smaller
-- UI scale (1080 pixels high at 0.64: 1.11). A space adds a pixel of the screen, not a unit: six of
-- them are 6.7 wide there (seen as "font layout failed", no amount at all).
-- 1 where the client does not tell, or tells something out of reason.
local function ScreenPixel()
    local getScale = UIParent and UIParent.GetEffectiveScale
    local getSize = GetPhysicalScreenSize
    if type(getScale) ~= "function" or type(getSize) ~= "function" then return 1 end
    local okS, effective = pcall(getScale, UIParent)
    local okP, _, high = pcall(getSize)
    if not (okS and okP and ns.Plain(effective) and ns.Plain(high)) then return 1 end
    if type(effective) ~= "number" or type(high) ~= "number" or effective <= 0 or high <= 0 then return 1 end
    local pixel = 768 / high / effective
    if pixel ~= pixel or pixel < 0.2 or pixel > 4 then return 1 end
    return pixel
end
ns.ScreenPixel = ScreenPixel
-- The count fonts stand in a frame of the screen's own pixels (seen at
-- 1440 pixels high with the UI scale off, UIParent's 0.64 made the 8-unit count font 9.6 pixels, drawn
-- as 10; a figure took 68.3 of the 72-unit field, and the slack the line count needs was gone). Scaled
-- by ScreenPixel, one of its units is one pixel, and the count font is laid out as on a client that
-- fits the screen pixel for pixel. Hidden: nothing in it is drawn, only measured.
local countHolder
local function CountHolder()
    if not countHolder then
        countHolder = CreateFrame("Frame", nil, UIParent)
        countHolder:Hide()
    end
    local pixel = ScreenPixel()
    if countHolder.pixel ~= pixel then
        countHolder:SetScale(pixel)
        countHolder.pixel = pixel
    end
    return countHolder
end
local function CountFont(path) return path == COUNT or path == PAREN end
-- These fonts render normal Windfury damage, independently of developer diagnostics.
local warm = {}
local function Warm(path)
    if warm[path] then return end
    local fs = UIParent:CreateFontString(nil, "BACKGROUND")
    warm[path] = fs
    fs:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
    pcall(fs.SetFont, fs, path, 24, "")
    pcall(fs.SetText, fs, LOAD_TEXT)
end
local rulers = {}
local function Ruler(path, px)
    local fs = rulers[path]
    if not fs then
        -- Anchored to nothing: drawn nowhere, and its widths can be asked for.
        fs = (CountFont(path) and CountHolder() or UIParent):CreateFontString(nil, "BACKGROUND")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        rulers[path] = fs
    end
    if CountFont(path) then CountHolder() end
    local got, size = fs:GetFont()
    if not got or size ~= px then
        pcall(fs.SetFont, fs, path, px, "")
        got = fs:GetFont()
        -- Not standing yet: a text to lay out, which is what makes the client load the file.
        if not got then
            pcall(fs.SetText, fs, LOAD_TEXT)
            if fs.GetStringWidth then pcall(fs.GetStringWidth, fs) end
            got = fs:GetFont()
        end
    end
    if type(got) == "string" and (got:lower():gsub("/", "\\")) == path:lower() then return fs end
    return nil
end
Warm(AMOUNT)
Warm(BLANK)
Warm(COUNT)
Warm(PUSH)
Warm(PAREN)
Ruler(AMOUNT, 24)
Ruler(BLANK, 24)
Ruler(PUSH, 24)
ns.countWide = true
local WIDE_MARKER = MARKER:rep(WIDE_MARKERS)

-- How many lines a text takes in the count font's field. framed: with a raid marker before the
-- text and one behind it, so that its first and its last line have something with a width in
-- them whatever the line holds; a client that makes no line of words without any width could
-- otherwise count a line less. Framed, a line whose amount is its only word with a figure takes
-- three (what stands before it, the amount, what stands behind it), and more for every other
-- such word. nil where the client does not tell.
-- The field is set at every call: the client loads a font when it will, and one that came to
-- stand by itself between two calls has to find its field made.
local counters = {}
local pathLower = {}
local function WrapCount(mark, text) return mark .. " " .. text .. " " .. mark end
local function Count(text, framed, path, holder)
    path = path or COUNT
    holder = holder or CountHolder()
    local fs = counters[path]
    if not fs then
        fs = holder:CreateFontString(nil, "BACKGROUND")
        fs:SetWordWrap(true)
        if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end
        if fs.SetMaxLines then fs:SetMaxLines(0) end
        counters[path] = fs
    end
    local got, size = fs:GetFont()
    if not got or size ~= COUNT_PX then
        fs.hpFontOk = nil
        pcall(fs.SetFont, fs, path, COUNT_PX, "")
        got, size = fs:GetFont()
        if not got then
            -- Not standing yet: a text to lay out, which is what makes the client load the file.
            pcall(fs.SetText, fs, LOAD_TEXT)
            return nil
        end
    end
    if fs.hpFontOk ~= got or size ~= COUNT_PX then
        local want = pathLower[path]
        if not want then want = path:lower(); pathLower[path] = want end
        if not (type(got) == "string" and (got:lower():gsub("/", "\\")) == want) then return nil end
        fs.hpFontOk = got
    end
    -- A numeric run now FITS the framed field (kerning overlaps its solid digit glyphs).
    -- The separate narrow pass only checks that a wrapped client line is actually broken;
    -- it must not be used to count numeric words. Oversized words did not work in this client.
    local wide = ns.countWide
    local width = framed and (wide and COUNT_WIDE_FIELD or COUNT_FIELD) or COUNT_NARROW
    if fs.hpWidth ~= width then
        fs:SetWidth(width)
        fs.hpWidth = width
    end
    if framed then
        local mark = wide and WIDE_MARKER or MARKER
        local ok, joined = pcall(WrapCount, mark, text)
        if not ok then return nil end
        text = joined
    end
    if not (fs.GetNumLines and pcall(fs.SetText, fs, text)) then return nil end
    local told, lines = pcall(fs.GetNumLines, fs)
    pcall(fs.SetText, fs, "")
    if told and ns.Plain(lines) and type(lines) == "number" then return lines end
    return nil
end
local function Lines(text, path) return Count(text, true, path) end
local function Counting(path) return counters[path] and counters[path]:GetFont() end

-- Whether a line's amount is its only word with a figure. The line itself is not read: the
-- client is asked how many lines it takes. false where that cannot be told.
-- paren: in the push mode's count font, where a number in parentheses is no word with a figure:
-- whether the amount is the line's only number outside parentheses.
-- The line by itself has to break too, into two lines or three: a client that kept a line it
-- was handed wrapped in one piece would count the two markers and the line, three as well, and
-- every line would pass for one with its amount alone.
function ns.LineIsClean(text, paren)
    local path = paren and PAREN or COUNT
    local holder = CountHolder()
    local framed = Count(text, true, path, holder)
    if framed ~= 3 then return false, framed end
    local alone = Count(text, false, path, holder)
    return alone == 2 or alone == 3, framed, alone
end

local function Width(fs, text)
    if not (fs.GetStringWidth and pcall(fs.SetText, fs, text)) then return nil end
    local ok, width = pcall(fs.GetStringWidth, fs)
    if ok and ns.Plain(width) and type(width) == "number" then return width end
    return nil
end

-- The amount fonts' size for a size of the addon's own font (they are Overpass: ns.FontSize).
function ns.AmountPx(size)
    return ns.FontSize(AMOUNT, size)
end

-- How far the field has to reach past the end of a line's text: a figure at the end of it is
-- drawn AMOUNT_SHIFT beyond where the text ends.
function ns.AmountShift(px)
    return math.ceil(AMOUNT_SHIFT * px)
end

-- nil when an amount can be shown from a line at a font of px, or why not: "font" (one of the
-- two has not loaded) or "widths" (the client does not lay a made-up line out as the field needs
-- it). px is the size on the screen: a message drawn smaller has its spaces as wide and its
-- figures less far from where they stand, so the check is made at that size. The line is one
-- as the game builds it, a marker on each unit, a critical hit. What is asked of it:
--   the blank line is its two markers and its spaces, nothing else: no letter and no figure of
--     the blank font has a width;
--   the amount line is that and its figures: no letter of the amount font has a width;
--   and the blank line ends at the amount's beginning or past it, but less than AMOUNT_SHIFT
--     past it: the field begins behind every marker and before the amount's first figure.
--   and in the count font's field a line with nothing but its amount takes three lines, one
--     with a blocked part, with figures in a name or with both takes more, with raid markers
--     and without, down to a single figure. Pair kerning must keep a multi-digit word within
--     the field; a client ignoring the font's kern table must never pass.
--   and an amount of a thousand and more is one block as any other amount is: its separator
--     kerned into its figures (grouped), three lines alone, more with a blocked part.
-- All of this is asked of lines the addon made up. That the client breaks a line the game
-- handed over wrapped just as it breaks these is not shown by it: LineIsClean asks that of every
-- such line itself, and the eye has to see once that a blocked hit stays without an amount.
-- Widths and lines are all it sees: that the field's frame clips and that a figure moved out of
-- its advance is drawn whole is for the eye, at /hc test (seen there once).
-- In a German or Spanish client the same is asked again of lines in the client's own words
-- (LocaleWords), its letters beyond ASCII left without ink in all three fonts; where that fails: "locale".
-- Only a yes is kept, for its size and for the session; a no is asked again as the next fight
-- begins.
-- ns.amountCheck: what was found, for the trace and /hc status.
local function More(n) return n ~= nil and n > 3 end
local function N(v) return type(v) == "number" and string.format("%.1f", v) or "?" end

-- Whether lines in these words are laid out as the field needs them at a font of px, and what was
-- found. amount, blank: the two rulers at that size.
local function Check(words, px, amount, blank)
    local target = words.first .. " " .. words.last
    local function Made(name, figures, result, unmarked) return MadeLine(name, figures, result, unmarked, words) end
    local function Result(kind, figures) return (words[kind]:gsub("%%[sd]", figures, 1)) end
    local thousand = "1" .. words.separator .. "234"
    local clean = Lines(Made(target, "412", words.crit))
    local blocked = Lines(Made(target, "412", Result("blocked", "12")))
    local named = Lines(Made(target .. " 9-60", "412"))
    local both = Lines(Made(words.first .. " 60 " .. words.last, "412", Result("blocked", "12") .. " " .. Result("overkill", "140")))
    local thousands = Lines(Made(target, thousand))
    -- The same without raid markers, and with one figure where there were two: the narrowest
    -- word with a figure there is has to take a line of its own as well.
    local bare = Lines(Made(target, "412", words.crit, true))
    local bareBlocked = Lines(Made(target, "412", Result("blocked", "1"), true))
    local bareNamed = Lines(Made(words.last .. " 7", "412", nil, true))
    local one = Lines(Made(target, "9", Result("overkill", "1")))
    -- A line by itself, not framed: two lines or three, as LineIsClean asks of a real one.
    local alone = Count(Made(target, "412", words.crit, true), false)
    -- Both glyph width and pair kerning are required. A long advance alone caused the original
    -- failure; a client ignoring kerning would split a multi-digit amount into separate lines.
    -- And a thousands amount as wide as any other: its separator kerned in, not a block apart.
    local single = Ruler(COUNT, COUNT_PX)
    local narrowest = single and Width(single, "1 x")
    local joined = single and Width(single, "412 x")
    local grouped = single and Width(single, thousand .. " x")
    local unseen = (single and words.letters ~= "") and Width(single, words.letters) or 0
    if single then pcall(single.SetText, single, "") end
    local field = ns.countWide and COUNT_WIDE_FIELD or COUNT_FIELD
    -- In the wide frame a head of eight inkless words, as a mob of five names has, takes no line of
    -- its own with the amount (the 72px field's lines could not).
    local long = ns.countWide and Lines(Made(words.first .. " " .. words.first .. " " .. words.last .. " " .. words.last
        .. " " .. words.last, "412", words.crit, true)) or 3
    local countedFirst = field > COUNT_ADVANCE * COUNT_PX and narrowest ~= nil and joined ~= nil
        and narrowest > COUNT_NARROW + 2 and joined < field and long == 3
        and math.abs(joined - narrowest) < 4
        and clean == 3 and bare == 3 and (alone == 2 or alone == 3)
        and More(blocked) and More(named) and More(both) and More(bareBlocked) and More(bareNamed) and More(one)
    local counted = countedFirst
    -- Asked only of a client that passed all that (a client's recorded lines answer no more).
    local thousandsBlocked = counted and Lines(Made(target, thousand, Result("blocked", "12"))) or nil
    counted = counted and grouped ~= nil and math.abs(grouped - joined) < 4
        and thousands == 3 and More(thousandsBlocked)
    -- The spaces in the head; a letter behind what is measured, as a width ends at the ink of
    -- a figure that stands last and not where the next glyph would begin.
    local head = MadeHead(target, nil, words)
    local _, headSpaces = (words.your .. words.melee .. words.hit .. target):gsub(" ", "")
    headSpaces = headSpaces + 3
    local marker, letters = Width(blank, MARKER), Width(blank, words.your .. words.melee .. ".()" .. words.letters)
    local inked = words.letters ~= "" and Width(amount, words.letters) or 0
    local spaces = Width(blank, "a b c d e f g")
    -- Six spaces of a pixel each, never less wide than six units allow (a client whose space is a
    -- whole letter wide still fails).
    local pixel = ScreenPixel()
    local limit = 6.6 * math.max(1, pixel)
    local headBlank, headAmount = Width(blank, head), Width(amount, head)
    local begins, ends = Width(amount, head .. " x"), Width(blank, Made(target, "412", words.crit))
    local figures, whole = Width(amount, "412 x"), Width(amount, head .. " |cffffffff412|r x")
    local ok = counted and marker and letters and spaces and headBlank and headAmount and begins and ends and figures and whole
        and inked and unseen
        and marker > 2 and figures > 2 and letters < 0.5 and inked < 0.5 and unseen < 0.5 and spaces < limit
        and math.abs(headBlank - (2 * marker + headSpaces * spaces / 6)) < 1.5
        and math.abs(headAmount - headBlank) < 0.5
        and math.abs((whole - begins) - figures) < 1.5
        -- 2.5: the texts on the screen have an outline, which makes a text two wider
        and ends - begins > -0.5 and ends - begins < AMOUNT_SHIFT * px - 2.5
    pcall(amount.SetText, amount, "")
    pcall(blank.SetText, blank, "")
    local found = string.format("px=%d marker=%s letters=%s spaces=%s head=%s/%s begins=%s ends=%s figures=%s both=%s shift=%.1f"
        .. " lines=%s/%s/%s/%s/%s bare=%s/%s/%s one=%s alone=%s figure=%s joined=%s grouped=%s thousands=%s/%s pixel=%.2f"
        .. " frame=%s long=%s",
        px, N(marker), N(letters), N(spaces), N(headBlank), N(headAmount), N(begins), N(ends), N(figures), N(whole), AMOUNT_SHIFT * px,
        tostring(clean), tostring(blocked), tostring(named), tostring(both), tostring(thousands),
        tostring(bare), tostring(bareBlocked), tostring(bareNamed), tostring(one), tostring(alone), N(narrowest), N(joined),
        N(grouped), tostring(thousands), tostring(thousandsBlocked), pixel, ns.countWide and "wide" or "narrow", tostring(long))
    if words.letters ~= "" then found = found .. string.format(" umlauts=%s/%s", N(inked), N(unseen)) end
    -- What failed, each with what it measured: short enough for one line of /hc check, where the
    -- whole of found would not fit. Only what is said, not what is decided.
    local missed = {}
    local function Miss(pass, what) if not pass then missed[#missed + 1] = what end end
    Miss(countedFirst, string.format("lines=%s/%s/%s/%s/%s/%s/%s/%s alone=%s figure=%s joined=%s long=%s", tostring(clean),
        tostring(bare), tostring(blocked), tostring(named), tostring(both), tostring(bareBlocked), tostring(bareNamed),
        tostring(one), tostring(alone), N(narrowest), N(joined), tostring(long)))
    Miss(not countedFirst or counted, string.format("grouped=%s/%s thousands=%s/%s", N(grouped), N(joined),
        tostring(thousands), tostring(thousandsBlocked)))
    Miss(marker and marker > 2, "marker=" .. N(marker))
    Miss(figures and figures > 2, "figures=" .. N(figures))
    Miss(letters and letters < 0.5, "letters=" .. N(letters))
    Miss(inked and unseen and inked < 0.5 and unseen < 0.5, "umlauts=" .. N(inked) .. "/" .. N(unseen))
    Miss(spaces and spaces < limit, string.format("spaces=%s>%.1f", N(spaces), limit))
    Miss(headBlank and marker and spaces and math.abs(headBlank - (2 * marker + headSpaces * spaces / 6)) < 1.5
        and headAmount and math.abs(headAmount - headBlank) < 0.5, "head=" .. N(headBlank) .. "/" .. N(headAmount))
    Miss(whole and begins and figures and math.abs((whole - begins) - figures) < 1.5,
        "both=" .. N(whole) .. "-" .. N(begins) .. "/" .. N(figures))
    Miss(ends and begins and ends - begins > -0.5 and ends - begins < AMOUNT_SHIFT * px - 2.5,
        string.format("ends=%s-%s/%.1f", N(ends), N(begins), AMOUNT_SHIFT * px))
    -- "wide": the count was made in the wide frame (nothing: the 72px one).
    local said = string.format("px=%d pixel=%.2f %s", px, pixel, ns.countWide and "wide " or "")
        .. (#missed > 0 and table.concat(missed, " ") or "ok")
    return ok and true or false, found, said
end

local amountsOk, pushOk = {}, {}
-- The frame the count is made in, wide or the 72px one. A change of it makes every yes before it
-- worthless: they were asked in the other.
local function SetWide(wide)
    if ns.countWide == wide then return end
    ns.countWide = wide
    for key in pairs(amountsOk) do amountsOk[key] = nil end
    for key in pairs(pushOk) do pushOk[key] = nil end
end
-- The yeses of the wide frame, kept while the 72px one is tried, to have them back where it fails too.
local function Kept()
    local amounts, pushes = {}, {}
    for key, v in pairs(amountsOk) do amounts[key] = v end
    for key, v in pairs(pushOk) do pushes[key] = v end
    return function()
        ns.countWide = true
        for key, v in pairs(amounts) do amountsOk[key] = v end
        for key, v in pairs(pushes) do pushOk[key] = v end
    end
end
-- Sizes the push mode failed in both frames at: not tried in the 72px one again
-- (otherwise every line of such a client asked both frames anew).
local pushNarrowFailed = {}
-- Check in English and in the client's own words, in the frame as it stands: ok, what was found,
-- what failed, and why not ("widths" or "locale").
local function Checked(px, amount, blank, own)
    local ok, found, missed = Check(ENGLISH, px, amount, blank)
    local checked, short = found, "en " .. missed
    if not ok then return false, checked, short, "widths" end
    if own then
        local words = LocaleWords(own)
        local fine, said, mine = false, "words", "words"
        if words then fine, said, mine = Check(words, px, amount, blank) end
        checked, short = found .. " | " .. own .. " " .. said, own .. " " .. mine
        if not fine then return false, checked, short, "locale" end
    end
    return true, checked, short
end
function ns.LineAmountsWhy(px)
    px = math.max(1, math.floor((px or 24) + 0.5))
    local own = OwnWords()
    local key = own and (own .. px) or px
    if amountsOk[key] then
        ns.amountCheck = amountsOk[key]
        return nil
    end
    local amount, blank = Ruler(AMOUNT, px), Ruler(BLANK, px)
    -- Asked first: it gives a count font that has not loaded a text, which makes the client load it.
    Lines(MadeLine("Hollow Mob", "412", "(Critical)"))
    if not (amount and blank and Counting(COUNT)) then
        ns.amountCheck = "amount=" .. (amount and "yes" or "no") .. " blank=" .. (blank and "yes" or "no")
            .. " count=" .. (Counting(COUNT) and "yes" or "no")
        ns.amountMissed = ns.amountCheck
        return "font"
    end
    local ok, found, missed, why = Checked(px, amount, blank, own)
    -- The wide frame failed: the 72px one, as before. Kept for the session where that one passes;
    -- where neither does, the wide one is asked again next time.
    if not ok and ns.countWide then
        SetWide(false)
        local fine, said, short, because = Checked(px, amount, blank, own)
        -- What the 72px frame found is told either way: it is the one that was in use before.
        found, why = said .. " | wide: " .. missed, because
        if fine then ok, missed = true, short else missed = short; SetWide(true) end
    end
    ns.amountCheck, ns.amountMissed = found, missed
    if not ok then return why end
    amountsOk[key] = ns.amountCheck
    return nil
end

-- nil where an amount may be taken from a line in the client's language, or why not: "locale".
-- English (enUS, enGB): the lines the check was made for and the only ones seen in game. German
-- (deDE) and Spanish (esES, esMX): where the client builds its lines as English ones are built
-- (LocaleWords) and lines in its own words pass the check at the size a message has on the screen
-- (LineAmountsWhy). Other languages are not taken: where one puts the amount before the target, the target's raid
-- marker would move the field into the amount, and nothing here would tell.
function ns.LocaleLinesWhy(px)
    local locale = Locale()
    if locale == "enUS" or locale == "enGB" then return nil end
    local own = OwnWords()
    if not own or not LocaleWords(own) then return "locale" end
    if ns.LineAmountsWhy(px or (ns.LinePx and ns.LinePx()) or nil) == "locale" then return "locale" end
    return nil
end

-- nil when the push mode can be had at a font of px (the size on the screen), or why not: what
-- LineAmountsWhy says, "font" (one of its two fonts has not loaded) or "push" (the client does
-- not lay a line out as the push mode needs it). Asked of made-up lines as LineAmountsWhy's, in
-- English and, in a German or Spanish client, in its own words:
--   the push font's parenthesis pushes what stands behind it PUSH_ADVANCE on, the blank font's
--     nothing; and the push font draws no letter;
--   in the paren count font a number in parentheses ("(150", "(1,050") falls together, a figure
--     alone stays a block;
--   a line with exactly one number outside parentheses takes three lines there: a plain hit, a
--     critical one, blocked, absorbed, overkill, all of these at once, the most spaces behind an
--     amount there are, "1,234" with "(1,050 Overkill)", without raid markers; one with a figure
--     in the target's name, a second number without parentheses, or a number in the name besides
--     the blocked part, takes more; a line by itself two or three, as LineIsClean asks;
--   the field begins behind the raid markers and before the amount's first figure, for the line
--     with the most spaces behind its amount too; eight of the widest figures end inside it; the
--     first parenthesis' square, and so all that stands behind it, lies beyond its end, and so
--     does the amount of a line whose target has a "(" in its name, and that "(" itself.
-- The statement of the check is now "exactly one number outside parentheses": a number in
-- parentheses is never in the field, so it is not asked for. Only a yes is kept, for its size and
-- for the session; ns.pushCheck: what was found.
local function PushCheck(words, px, push, blank)
    local target = words.first .. " " .. words.last
    local function Made(name, figures, result, unmarked) return MadeLine(name, figures, result, unmarked, words) end
    local function Result(kind, figures) return (words[kind]:gsub("%%[sd]", figures, 1)) end
    local block, absorb, overkill = Result("blocked", "12"), Result("absorbed", "7"), Result("overkill", "140")
    local all = block .. " " .. absorb .. " " .. overkill .. " " .. words.crit
    -- The most spaces behind an amount, made up of parentheses with a figure in each.
    local function Behind(result)
        local _, n = (" " .. words.school .. ". " .. result):gsub(" ", "")
        return n
    end
    local tail = all
    while Behind(tail) < PUSH_TAIL do tail = tail .. " (7 x)" end
    local sep = words.separator
    local thousand = "1" .. sep .. "234"
    local counted, lines = true, {}
    local function Takes(three, ...)
        local n = Lines(Made(...), PAREN)
        lines[#lines + 1] = tostring(n)
        if three then counted = counted and n == 3 else counted = counted and More(n) end
    end
    Takes(true, target, "412")
    Takes(true, target, "412", words.crit)
    Takes(true, target, "412", block)
    Takes(true, target, "412", absorb .. " " .. words.crit)
    Takes(true, target, "128", overkill)
    Takes(true, target, "9", all)
    Takes(true, target, "9", tail)
    Takes(true, target, thousand, Result("overkill", "1" .. sep .. "050"))
    Takes(true, target, "412", block, true)
    Takes(true, target, "7", overkill, true)
    Takes(false, target .. " 9-60", "412", overkill)
    Takes(false, words.last .. " 7", "412", block, true)
    Takes(false, target, "412", "7")
    Takes(false, target, thousand, "7")
    Takes(false, words.first .. " 60 " .. words.last, "412", block)
    local alone = Count(Made(target, "412", block, true), false, PAREN)
    counted = counted and (alone == 2 or alone == 3)
    local single = Ruler(PAREN, COUNT_PX)
    local figure = single and Width(single, "1 x")
    local collapsed = single and Width(single, "(150 x")
    local grouped = single and Width(single, "(1" .. sep .. "050 x")
    if single then pcall(single.SetText, single, "") end
    local pushed, unpushed = Width(push, "(9 x"), Width(blank, "(9")
    local head = MadeHead(target, nil, words)
    local begins = Width(push, head .. " x")
    local headPush, headBlank = Width(push, head), Width(blank, head)
    local plain = Width(blank, Made(target, "412"))
    local widest = Width(blank, Made(target, "9", tail))
    local eight = Width(push, "00000000 x")
    -- A line up to its first parenthesis: in the push font it ends at the parenthesis' square.
    local probe = Made(target, "412", "(")
    local square, squareStarts = Width(push, probe), Width(blank, probe)
    local named = words.last .. " (7)"
    local namedBegins, namedStarts = Width(push, MadeHead(named, nil, words) .. " x"), Width(blank, Made(named, "412"))
    local namedSquare = Width(push, MadeHead(words.last .. " (", nil, words))
    local field, shift, dot = PUSH_FIELD * px, PUSH_SHIFT * px, 0.1 * px
    local ok = counted and figure and collapsed and grouped and pushed and unpushed and begins and headPush and headBlank
        and plain and widest and eight and square and squareStarts and namedBegins and namedStarts and namedSquare
        and figure > COUNT_NARROW + 2 and collapsed < PAREN_MAX and grouped < PAREN_MAX
        and pushed >= (PUSH_ADVANCE - 0.5) * px and unpushed < 0.5
        and math.abs(headPush - headBlank) < 0.5
        and plain - begins > -0.5 and widest - begins > -0.5
        -- 2.5: the texts on the screen have an outline, which makes a text two wider
        and widest - begins < shift - 2.5
        and (eight - 1) + shift + 1 < field
        and square - dot - squareStarts >= field
        and namedBegins - namedStarts >= field and namedSquare - dot - namedStarts >= field
    local found = string.format("px=%d lines=%s alone=%s figure=%s paren=%s/%s pushed=%s/%s head=%s/%s begins=%s ends=%s/%s"
        .. " eight=%s square=%s named=%s/%s field=%.1f shift=%.1f",
        px, table.concat(lines, "/"), tostring(alone), N(figure), N(collapsed), N(grouped), N(pushed), N(unpushed),
        N(headPush), N(headBlank), N(begins), N(plain), N(widest), N(eight), N(square and squareStarts and square - squareStarts),
        N(namedBegins and namedStarts and namedBegins - namedStarts), N(namedSquare and namedStarts and namedSquare - namedStarts),
        field, shift)
    pcall(push.SetText, push, "")
    pcall(blank.SetText, blank, "")
    return ok and true or false, found
end

function ns.PushWhy(px)
    px = math.max(1, math.floor((px or 24) + 0.5))
    local own = OwnWords()
    local key = own and (own .. px) or px
    if pushOk[key] then
        ns.pushCheck = pushOk[key]
        return nil
    end
    local why = ns.LineAmountsWhy(px)
    if why then return why end
    local push, blank = Ruler(PUSH, px), Ruler(BLANK, px)
    -- Asked first: it gives a count font that has not loaded a text, which makes the client load it.
    Lines(MadeLine("Hollow Mob", "412", "(12 Blocked)"), PAREN)
    local paren = Ruler(PAREN, COUNT_PX)
    if not (push and blank and paren and Counting(PAREN)) then
        ns.pushCheck = "push=" .. (push and "yes" or "no") .. " paren=" .. ((paren and Counting(PAREN)) and "yes" or "no")
        return "font"
    end
    local function Pushed()
        local ok, found = PushCheck(ENGLISH, px, push, blank)
        if ok and own then
            local words = LocaleWords(own)
            local fine, said = false, "words"
            if words then fine, said = PushCheck(words, px, push, blank) end
            ok, found = fine, found .. " | " .. own .. " " .. said
        end
        return ok, found
    end
    local ok, found = Pushed()
    -- Not with the wide frame: the 72px one, where the lines and the push mode both pass in it.
    if not ok and ns.countWide and not pushNarrowFailed[key] then
        local back = Kept()
        SetWide(false)
        local fine, said = false, nil
        if not ns.LineAmountsWhy(px) then fine, said = Pushed() end
        if fine then
            ok, found = true, said .. " | wide: " .. found
        else
            pushNarrowFailed[key] = true
            SetWide(true)
            back()
        end
    end
    ns.pushCheck = found
    if not ok then return "push" end
    pushOk[key] = found
    return nil
end

-- The push mode's two fonts, once it can be had at a font of px on the screen (PushWhy).
function ns.PushFonts(px)
    if ns.PushWhy(px) then return nil end
    return PUSH, BLANK
end
-- Its sizes in a message, for a font of px: how far a figure stands right of where it is set, how
-- wide the field is, and how far before its anchor a mirrored amount begins.
function ns.PushReach(px) return math.ceil(PUSH_SHIFT * px) end
function ns.PushField(px) return math.ceil(PUSH_FIELD * px) end
function ns.PushSlot(px) return math.ceil(PUSH_SLOT * FIGURE_EM * px) end

-- The two fonts' paths, once an amount can be shown with them at a font of px on the screen.
function ns.AmountFonts(px)
    if ns.LineAmountsWhy(px) then return nil end
    return AMOUNT, BLANK
end

local function SharedMedia()
    local stub = _G.LibStub
    if not stub then return nil end
    local ok, lib = pcall(stub, "LibSharedMedia-3.0", true)
    if ok and type(lib) == "table" then return lib end
    return nil
end

-- The names another addon registered for a media type, sorted, each with its path.
local function Shared(mediaType)
    local lib = SharedMedia()
    local out = {}
    if not lib then return out end
    local ok, names = pcall(lib.List, lib, mediaType)
    if not ok or type(names) ~= "table" then return out end
    for i = 1, #names do
        local name = names[i]
        local found, path = pcall(lib.Fetch, lib, mediaType, name, true)
        if found and path and name ~= "None" then out[#out + 1] = { name = name, path = path } end
    end
    return out
end

local customSoundListeners = {}

local function ValidCustomPath(path)
    if type(path) ~= "string" or path == "" or #path > 240 then return false end
    local p = path:gsub("/", "\\")
    if p:find("%c") or p:find('[<>:"|%?%*]') or p:find("^%a:") or p:find("^\\") then return false end
    if p:find("%.%.\\") or p:find("\\%.%.$") or p == ".." then return false end
    local ext = p:match("%.([%a%d]+)$")
    if not (ext and CUSTOM_SOUND_EXT[ext:lower()]) then return false end
    return true
end

local function CustomStem(path)
    if type(path) ~= "string" then return nil end
    local base = path:match("([^\\/]+)$") or path
    local stem = base:gsub("%.[%a%d]+$", "")
    return stem ~= "" and stem or base
end

-- Normalizes a player-entered custom sound filename or relative path.
-- Bare filenames resolve under Interface\AddOns\HIVECombatSounds\ so addon updates never wipe them.
function ns.NormalizeCustomSound(input)
    if type(input) ~= "string" then return nil, "invalid" end
    local s = input:gsub("^%s+", ""):gsub("%s+$", "")
    if s == "" then return nil, "empty" end
    s = s:gsub("/", "\\"):gsub("^\\+", ""):gsub("\\+", "\\")
    if s == "" or s:find("%c") or s:find('[<>:"|%?%*]') or s:find("^%a:") then return nil, "invalid" end
    if s == ".." or s:find("^%.%.\\") or s:find("\\%.%.\\") or s:find("\\%.%.$") then return nil, "invalid" end
    local base = s:match("([^\\]+)$") or ""
    if base == "" or base == "." or base == ".." then return nil, "invalid" end
    local ext = base:match("%.([%a%d]+)$")
    if not ext then
        s = s .. ".ogg"
    elseif not CUSTOM_SOUND_EXT[ext:lower()] then
        return nil, "invalid"
    end
    local low = s:lower()
    local path
    if low:sub(1, 10) == "interface\\" or low:sub(1, 6) == "sound\\" then
        path = s
    elseif low:sub(1, 7) == "addons\\" then
        path = "Interface\\" .. s
    elseif low:sub(1, 17) == "hivecombatsounds\\" then
        path = "Interface\\AddOns\\" .. s
    else
        path = CUSTOM_SOUND_DIR .. s
    end
    if not ValidCustomPath(path) then return nil, "invalid" end
    return path, CustomStem(path)
end

local function RawCustomSounds()
    local raw = ns.db and type(ns.db.customSounds) == "table" and ns.db.customSounds or nil
    local out, seen = {}, {}
    if not raw then return out end
    for i = 1, #raw do
        local item = raw[i]
        local path = type(item) == "table" and item.path or (type(item) == "string" and item or nil)
        if type(path) == "string" and ValidCustomPath(path) then
            local id = path:lower()
            if not seen[id] then
                seen[id] = true
                out[#out + 1] = { path = path, name = CustomStem(path) }
            end
        end
    end
    return out
end

function ns.GetCustomSounds()
    local out = RawCustomSounds()
    if #out == 0 then return out end
    local stemCount, dirCount = {}, {}
    for i = 1, #out do
        local key = out[i].name:lower()
        stemCount[key] = (stemCount[key] or 0) + 1
    end
    for i = 1, #out do
        local e = out[i]
        if (stemCount[e.name:lower()] or 0) > 1 then
            local folder = e.path:match("\\([^\\]+)\\[^\\]+$") or ""
            local dk = e.name:lower() .. "|" .. folder:lower()
            dirCount[dk] = (dirCount[dk] or 0) + 1
        end
    end
    local labelCount = {}
    for i = 1, #out do
        local e = out[i]
        local sk = e.name:lower()
        if (stemCount[sk] or 0) > 1 then
            local folder = e.path:match("\\([^\\]+)\\[^\\]+$") or ""
            local ext = e.path:match("%.([%a%d]+)$")
            local dk = sk .. "|" .. folder:lower()
            local label = (dirCount[dk] or 0) > 1 and ext and (e.name .. "." .. ext:lower()) or e.name
            if (dirCount[dk] or 0) < (stemCount[sk] or 0) and folder ~= "" then
                label = label .. " (" .. folder .. ")"
            end
            e.name = label
            local lk = label:lower()
            labelCount[lk] = (labelCount[lk] or 0) + 1
        end
    end
    -- Deep nested collisions (e.g. foo\ui\horns\ding.ogg vs bar\ui\horns\ding.ogg): widen parent path until unique.
    local function ParentChain(path, depth)
        local parts = {}
        for seg in path:gmatch("[^\\]+") do parts[#parts + 1] = seg end
        local stop = #parts - 1
        if stop < 1 then return nil end
        local start = math.max(1, stop - depth + 1)
        return table.concat(parts, "/", start, stop), start == 1
    end
    local depth = 2
    while true do
        local dupes = false
        for i = 1, #out do
            if (labelCount[out[i].name:lower()] or 0) > 1 then dupes = true; break end
        end
        if not dupes then break end
        local allTop = true
        for i = 1, #out do
            local e = out[i]
            if (labelCount[e.name:lower()] or 0) > 1 then
                local chain, atTop = ParentChain(e.path, depth)
                if not atTop then allTop = false end
                if chain and chain ~= "" then
                    local stem = CustomStem(e.path)
                    local ext = e.path:match("%.([%a%d]+)$")
                    e.name = (ext and (stem .. "." .. ext:lower()) or stem) .. " (" .. chain .. ")"
                end
            end
        end
        labelCount = {}
        for i = 1, #out do
            local lk = out[i].name:lower()
            labelCount[lk] = (labelCount[lk] or 0) + 1
        end
        if allTop then break end
        depth = depth + 1
    end
    -- Distinguish custom files whose bare stem matches a stock, None/Keiner, or SharedMedia sound name.
    local customTag = L.GROUP_CUSTOM or "Custom"
    local taken = {}
    for k in pairs(BUILTIN_SOUND_NAMES) do taken[k] = true end
    local shared = Shared("sound")
    for i = 1, #shared do
        if shared[i].name then taken[shared[i].name:lower()] = true end
    end
    local finalCount = {}
    for i = 1, #out do
        local e = out[i]
        if taken[e.name:lower()] then
            e.name = e.name .. " (" .. customTag .. ")"
        end
        local fk = e.name:lower()
        finalCount[fk] = (finalCount[fk] or 0) + 1
    end
    for i = 1, #out do
        local e = out[i]
        if (finalCount[e.name:lower()] or 0) > 1 then
            local file = e.path:match("([^\\]+)$") or e.name
            e.name = file .. " (" .. customTag .. ")"
        end
    end
    return out
end

local function NotifyCustomSounds()
    for i = 1, #customSoundListeners do
        pcall(customSoundListeners[i])
    end
end

function ns.OnCustomSoundsChange(fn)
    if type(fn) == "function" then customSoundListeners[#customSoundListeners + 1] = fn end
end

function ns.AddCustomSound(input)
    local path, name = ns.NormalizeCustomSound(input)
    if not path then return nil, false, name end
    if not ns.db then return nil, false, "nodb" end
    local list = RawCustomSounds()
    local target = path:lower()
    for i = 1, #list do
        if list[i].path:lower() == target then
            return list[i], false, "exists"
        end
    end
    if #list >= CUSTOM_SOUND_MAX then return nil, false, "full" end
    local entry = { path = path, name = name }
    list[#list + 1] = entry
    ns.db.customSounds = list
    local ok, willPlay = pcall(PlaySoundFile, path, ns.SoundChannel())
    local played = ok and willPlay == true
    NotifyCustomSounds()
    return entry, played, nil
end

function ns.RemoveCustomSound(path)
    if not (ns.db and type(path) == "string" and path ~= "") then return false end
    local list = RawCustomSounds()
    local target = path:lower()
    local nextList, removed = {}, false
    for i = 1, #list do
        if list[i].path:lower() == target then
            removed = true
        else
            nextList[#nextList + 1] = list[i]
        end
    end
    if not removed then return false end
    ns.db.customSounds = #nextList > 0 and nextList or nil
    local deadKey = ("file:" .. target)
    for k, v in pairs(ns.db) do
        if type(k) == "string" and k:sub(1, 3) == "snd" and type(v) == "string" and v:lower() == deadKey then
            ns.db[k] = "none"
        end
    end
    NotifyCustomSounds()
    return true
end

-- A single search result doesn't need to enumerate other addons' shared media.
function ns.SoundLabel(key)
    if type(key) ~= "string" or key == "none" then return L.NONE end
    local kind, name = key:match("^(%a+):(.+)$")
    if kind == "file" then
        local target = name:lower()
        local list = ns.GetCustomSounds()
        for i = 1, #list do
            if list[i].path:lower() == target then return list[i].name end
        end
        return CustomStem(name) or name
    end
    local list = kind == "own" and OWN_SOUNDS or kind == "kit" and GAME_SOUNDS
    if list then
        for _, entry in ipairs(list) do
            if tostring(entry[1]) == name then return entry[2] end
        end
    end
    return name or L.NONE
end

-- Entries of a picker: { key, label, group }, group naming where the entry comes from.
function ns.SoundList()
    local list = { { key = "none", label = L.NONE } }
    for i = 1, #OWN_SOUNDS do
        list[#list + 1] = { key = "own:" .. OWN_SOUNDS[i][1], label = OWN_SOUNDS[i][2], group = ns.TITLE }
    end
    local custom = ns.GetCustomSounds()
    for i = 1, #custom do
        list[#list + 1] = { key = "file:" .. custom[i].path, label = custom[i].name, group = L.GROUP_CUSTOM }
    end
    for i = 1, #GAME_SOUNDS do
        list[#list + 1] = { key = "kit:" .. GAME_SOUNDS[i][1], label = GAME_SOUNDS[i][2], group = L.GROUP_GAME }
    end
    local shared = Shared("sound")
    for i = 1, #shared do
        list[#list + 1] = { key = "lsm:" .. shared[i].name, label = shared[i].name, group = L.GROUP_SHARED }
    end
    return list
end

local function SharedPath(mediaType, name)
    local lib = SharedMedia()
    if not lib then return nil end
    local ok, path = pcall(lib.Fetch, lib, mediaType, name, true)
    if ok then return path end
    return nil
end

-- The name of a sound another addon brought and that is gone with it; nil for all others.
function ns.SoundGone(key)
    local name = type(key) == "string" and key:match("^lsm:(.+)$")
    return name and not SharedPath("sound", name) and name or nil
end

-- Plays the sound a key names; false when there is nothing to play.
-- Through the channel chosen on the Sounds page (Core.lua, ns.SoundChannel), whose game slider sets the volume.
function ns.PlaySoundKey(key)
    if type(key) ~= "string" or key == "none" then return false end
    local CHANNEL = ns.SoundChannel()
    local kind, name = key:match("^(%a+):(.+)$")
    if kind == "own" then
        local ok, played = pcall(PlaySoundFile, SOUND_DIR .. name .. ".ogg", CHANNEL)
        return ok and played ~= false
    elseif kind == "file" then
        if not ValidCustomPath(name) then return false end
        local ok, played = pcall(PlaySoundFile, name, CHANNEL)
        return ok and played ~= false
    elseif kind == "kit" and tonumber(name) then
        return (pcall(PlaySound, tonumber(name), CHANNEL, false))
    elseif kind == "lsm" then
        local path = SharedPath("sound", name)
        if path then
            local ok, played = pcall(PlaySoundFile, path, CHANNEL)
            return ok and played ~= false
        end
    end
    return false
end

local fontKeyKind, fontKeyName = {}, {}
function ns.FontPath(key)
    if type(key) ~= "string" then return nil end
    if key == ns.DEFAULT_FONT then return ns.HouseFont() end
    if key == ns.OVERPASS_FONT then
        ns.HouseFont()
        return overpass and OVERPASS or nil
    end
    -- Expressway, an earlier choice, where its file is there; otherwise nothing, and the addon's own font.
    if key == ns.EXPRESSWAY_FONT then return ExpresswayStands() and EXPRESSWAY or nil end
    local kind = fontKeyKind[key]
    local name
    if kind == nil then
        kind, name = key:match("^(%a+):(.+)$")
        fontKeyKind[key] = kind or false
        fontKeyName[key] = name or false
    elseif kind then
        name = fontKeyName[key]
    end
    if kind == "own" then return ns.HouseFont() end
    if kind == "game" then return name end
    if kind == "lsm" then return SharedPath("font", name) end
    return nil
end

-- The windows' own faces (the menu follows HIVE Guild Tools): Inter for what is read, Big
-- Shoulders Display for a page's title, Barlow Condensed in capitals for the small heads. The font a
-- player chooses is the cards' and leaves the windows alone. All three are Latin only: a client in
-- another script, and one whose folder is new since its start (HOUSE_WAIT), reads Overpass instead.
local MENU = {
    body = FONT_DIR .. "Inter-Regular.ttf", strong = FONT_DIR .. "Inter-SemiBold.ttf",
    title = FONT_DIR .. "BigShouldersDisplay-Black.ttf", caps = FONT_DIR .. "BarlowCondensed-BoldCaps.ttf",
}
local LATIN = { enUS = true, enGB = true, deDE = true, frFR = true, esES = true, esMX = true, itIT = true, ptBR = true }
local menuStands, menuAsked = {}, {}
function ns.MenuFace(face)
    local path = MENU[face or "body"]
    if not LATIN[Locale() or "enUS"] then ns.HouseFont(); return OVERPASS end
    if menuStands[path] then return path end
    local now = GetTime()
    if not (menuAsked[path] and now - menuAsked[path] < HOUSE_ASK) and not houseGaveUp then
        menuAsked[path] = now
        if Stands(path) then
            menuStands[path] = true
            RefreshSoon()
            return path
        end
    end
    ns.HouseFont()
    return OVERPASS
end
-- Amount figures on the cards stand in Overpass beside the house font (Display.lua, FigureFont).
function ns.BodyFont()
    local key = ns.db and ns.db.font
    if type(key) ~= "string" or key == ns.DEFAULT_FONT then
        ns.HouseFont()
        return OVERPASS
    end
    return ns.FontPath(key) or OVERPASS
end

-- Every text set by SetBodyFont, with what was asked for it: set anew when a font comes
-- (RefreshBodyFonts), so that a window made before its font stood is not left in the game's own font. Weak: a text gone is gone from here too.
local body = setmetatable({}, { __mode = "k" })
local bodyListeners = {}
-- One subscription per module at load, in TOC order. Consumers never need
-- to replace RefreshBodyFonts or wrap callbacks scheduled by another module.
function ns.WatchBodyFonts(fn)
    bodyListeners[#bodyListeners + 1] = fn
end
local samePathCache = {}
local function SamePath(path)
    if type(path) ~= "string" then return nil end
    local norm = samePathCache[path]
    if norm then return norm end
    norm = (path:lower():gsub("/", "\\"))
    samePathCache[path] = norm
    return norm
end
-- Forever sometimes reports false on a successful SetFont. Verify the resulting
-- face AND size. Rejected changes can leave the old size in exactly the right face.
local function TryFont(fs, path, size, flags)
    local height = ns.FontSize(path, size)
    local before = SamePath(fs:GetFont())
    local ok, accepted = pcall(fs.SetFont, fs, path, height, flags)
    if not ok then return false end
    local actual, current = fs:GetFont()
    local name = SamePath(actual)
    if not name or type(current) ~= "number" or math.abs(current - height) > 0.01 then return false end
    return name == SamePath(path) or (accepted ~= false and name ~= before)
end

-- Don't cache a temporary fallback. The next refresh may already see the chosen file.
function ns.ApplyFontFile(fs, path, size, flags)
    if TryFont(fs, path, size, flags) then return path end
    local house = ns.HouseFont()
    if SamePath(house) ~= SamePath(path) and TryFont(fs, house, size, flags) then return house end
    fs:SetFontObject(GameFontNormalLarge)
    local standard = fs:GetFont()
    if standard then pcall(fs.SetFont, fs, standard, size, flags) end
end

local function ApplyBody(fs, size, flags, face)
    local path = ns.MenuFace(face)
    local wanted = path .. size .. flags
    if fs.bodyWanted == wanted then return end
    fs.fontWanted = nil
    fs.bodyWanted = ns.ApplyFontFile(fs, path, size, flags) == path and wanted or nil
end
-- fs: a FontString of a window; size: in pixels (Overpass is asked ns.FontSize of it); flags: "" unless
-- given (window text has no outline); face: "body" unless given (MENU).
function ns.SetBodyFont(fs, size, flags, face)
    flags = flags or ""
    local kept = body[fs]
    if not kept or kept[1] ~= size or kept[2] ~= flags or kept[3] ~= face then body[fs] = { size, flags, face } end
    if ns.ForgetFont then ns.ForgetFont(fs) end
    ApplyBody(fs, size, flags, face)
end
-- Explicit invalidations reapply every face. Reopening a window only retries
-- missing files and rejected requests. ApplyBody checks the current face first.
function ns.RefreshBodyFonts(retryOnly)
    local changed = not retryOnly
    for fs, kept in pairs(body) do
        local before = fs.bodyWanted
        if not retryOnly or not before or not menuStands[MENU[kept[3] or "body"]] then
            if not retryOnly then fs.bodyWanted = nil end
            pcall(ApplyBody, fs, kept[1], kept[2], kept[3])
            if before ~= fs.bodyWanted then changed = true end
        end
    end
    if changed then
        for i = 1, #bodyListeners do
            local ok, err = pcall(bodyListeners[i])
            if not ok then ns.NoteError("bodyFont", err) end
        end
    end
end
-- Small heads and titles stand in capitals. string.upper knows ASCII alone: the Latin letters of the
-- client's Western languages are two bytes in UTF-8, C3 A0..BE, their capitals 32 lower.
local UPPER_C3 = {}
for i = 0xA0, 0xBE do if i ~= 0xB7 then UPPER_C3["\195" .. string.char(i)] = "\195" .. string.char(i - 32) end end
function ns.Upper(text)
    text = (text or ""):gsub("\195\159", "SS"):upper()   -- ß has no capital in most fonts
    return (text:gsub("\195[\160-\190]", UPPER_C3))
end
-- A frame on: a font is told in the middle of setting one.
local refreshPending = false
local function RefreshReadyFaces()
    refreshPending = false
    ns.RefreshBodyFonts()
end
RefreshSoon = function()
    if refreshPending then return end
    refreshPending = true
    if ns.After then ns.After(0, RefreshReadyFaces) else RefreshReadyFaces() end
end

-- /hc check (Events.lua): the font chosen, the one the cards stand in now and the running text's (the files' names
-- only), which of the addon's own fonts stands, and an earlier choice of Expressway. Reads only: nothing is asked of
-- the client here (Stands makes texts), and no wait is started.
local function YN(v) return v and "T" or "F" end
local function FileName(path) path = path and tostring(path) or "none"; return path:match("([^\\/]+)$") or path end
ns.Fonts = ns.Fonts or {}
function ns.Fonts.CheckLines()
    local db = ns.db or {}
    local key = db.font
    local chosen = type(key) == "string" and key or "?"
    -- The windows' font as it stands, without asking anything.
    local text = menuStands[MENU.body] and MENU.body or OVERPASS
    local said = "no"
    if Ellesmere() and key == ns.EXPRESSWAY_FONT and not expressway then
        said = expresswaySince and (GetTime() - expresswaySince <= EXPRESSWAY_WAIT and "asking" or "gaveUp") or "notAsked"
    end
    return {
        "chosen=" .. chosen:sub(1, 28) .. " active=" .. FileName(ns.font):sub(1, 28) .. " body=" .. FileName(text):sub(1, 24),
        "highway=" .. YN(highway) .. " overpass=" .. YN(overpass) .. " house=" .. FileName(House()):sub(1, 20)
            .. " migrated=" .. YN(db.fontV2) .. " locale=" .. tostring(GetLocale and GetLocale() or "?"):sub(1, 5),
        "expressway=" .. YN(expressway) .. " ellesmere=" .. YN(Ellesmere()) .. " asked=" .. said,
        -- The addon's own fonts: still asked for, given up after HOUSE_WAIT (restart named in the chat), or all stand.
        "wait=" .. ((highway and overpass and timer) and "done" or houseGaveUp and "gaveUp" or houseSince and "asking" or "notAsked")
            .. " since=" .. (houseSince and string.format("%.0fs", math.min(9999, GetTime() - houseSince)) or "-")
            .. " restartSaid=" .. YN(houseSaid) .. " timer=" .. YN(timer)
            .. " figDrop=" .. tostring(ns.UI and ns.UI.FigureDropFactor and ns.UI.FigureDropFactor() or "?"),
    }
end

-- A closed picker only needs the selected name. Shared names are present
-- in the key even when the file is unavailable or still loading.
function ns.FontLabel(key)
    if key == ns.DEFAULT_FONT then return "HIVE Highway" end
    if key == ns.OVERPASS_FONT then return "Overpass" end
    local name = type(key) == "string" and key:match("^%a+:(.+)$")
    if name and key:sub(1, 5) == "game:" then
        for _, entry in ipairs(GAME_FONTS) do
            if entry[1] == name then return entry[2] end
        end
    end
    return name or L.NONE
end

-- Each entry carries its path, so a picker can show every name in its own font.
function ns.FontList()
    local list, seen = {}, {}
    local function add(key, label, path, group)
        local id = tostring(path):lower()
        if seen[id] then return end
        seen[id] = true
        list[#list + 1] = { key = key, label = label, path = path, group = group }
    end
    -- The house font by its own name and file, whether it stands yet or not (a picker row in a font
    -- that does not stand yet shows in the addon's font as it stands: Display.lua, SetFont).
    ns.HouseFont()
    add(ns.DEFAULT_FONT, ns.FontLabel(ns.DEFAULT_FONT), HIGHWAY, ns.TITLE)
    add(ns.OVERPASS_FONT, ns.FontLabel(ns.OVERPASS_FONT), OVERPASS, ns.TITLE)
    for i = 1, #GAME_FONTS do
        add("game:" .. GAME_FONTS[i][1], GAME_FONTS[i][2], GAME_FONTS[i][1], L.GROUP_GAME)
    end
    local shared = Shared("font")
    for i = 1, #shared do
        add("lsm:" .. shared[i].name, shared[i].name, shared[i].path, L.GROUP_SHARED)
    end
    return list
end

-- What a picker shows for a key that is set.
function ns.MediaLabel(list, key)
    for i = 1, #list do
        if list[i].key == key then return list[i].label, list[i].icon end
    end
    if type(key) == "string" and key:sub(1, 5) == "file:" then return ns.SoundLabel(key) end
    local name = type(key) == "string" and key:match("^%a+:(.+)$")
    return name or L.NONE
end

-- The sound setting of a proc: Windfury, or seals by how many procs of Command were in the swing
-- (three stored copies at most). No Command proc, no sound: nil.
function ns.SoundSetting(kind, command)
    if kind == "windfury" then return "sndWindfury" end
    if not command or command < 1 then return nil end
    return "sndSeal" .. math.min(3, command)
end
