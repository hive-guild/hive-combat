-- LootFeed.lua: what the player just looted, a line each with what a vendor pays for it, for every class.
--
-- Reads the game's own loot and coin lines (CHAT_MSG_LOOT, CHAT_MSG_MONEY) by the client's format strings, so it
-- works in every language and with every way to loot. It never touches the loot window. Name and quality stand in the
-- link, the vendor's price comes from the game (C_Item.GetItemInfo), nothing from another addon.
-- What is bought, mailed, traded or taken from a bank is no loot. Off by default: many players have a feed like this
-- from another addon already, and two of them would stand there. Works on events; a single timer runs
-- only while lines stand.
local _, ns = ...
if ns.legacyPresent then return end
local S = ns.Specs
if not S then return end
local Plain, L, UI = ns.Plain, ns.L, ns.UI

local LF = {}
ns.LootFeed = LF

local W, ROW, ICON, MAX = 312, 30, 24, 6
local TEXT = 15
local TEXT_X, PAD, GAP, COUNT_GAP = 37, 9, 9, 5
-- Below this much ground the words need an outline of their own. Above it a shadow is enough: at this size an outline
-- with a shadow fills in the letters.
local BARE, SHADOW = 0.4, 0.4
local HEIGHT = MAX * ROW + 2
-- After a look at a line it stays this long at least; what a closing window still hands over arrives within QUIET.
local LINGER, QUIET = 1, 1
local COIN_ICON = "Interface\\Icons\\INV_Misc_Coin_02"
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
-- The coins of the game's own purse. The older UI-GoldIcon and its kin are 16 pixels wide and blur beside the figures.
local COINS = {
    { 10000, "|A:coin-gold:16:16:1:0|a" },
    { 100, "|A:coin-silver:16:16:1:0|a" },
    { 1, "|A:coin-copper:16:16:1:0|a" },
}
local TOK = UI.COLOR

S.Text({
    LOOT_COINS = { "Coins", "Münzen" },
    LOOT_IN_BAGS = { "%d in bags", "%d in Taschen" },
    LOOT_QUALITY = { "Show From", "Zeigen ab" },
    LOOT_ALL = { "All", "Alles" },
    LOOT_COMMON = { "Common", "Gewöhnlich" },
    LOOT_UNCOMMON = { "Uncommon", "Ungewöhnlich" },
    LOOT_RARE = { "Rare", "Selten" },
    LOOT_GROUND = { "Background", "Hintergrund" },
    LOOT_ALONE = { "Hide Other Loot Displays", "Andere Beute-Anzeigen ausblenden" },
    LOOT_ALONE_TIP = {
        "The game's own pop-ups and the loot feeds of EllesmereUI and Naowh Forever. The loot window stays.",
        "Die Einblendungen des Spiels und die Beute-Anzeigen von EllesmereUI und Naowh Forever. Das Beutefenster bleibt.",
    },
    LOOT_HOLD = { "Hide After", "Ausblenden nach" },
    LOOT_SAMPLE_FANG = { "Gahz'rilla Fang", "Fangzahn von Gahz'rilla" },
    LOOT_SAMPLE_WRAPS = { "Warden's Wraps", "Aufseherwickeltücher" },
    LOOT_SAMPLE_CLOTH = { "Mageweave Cloth", "Magiestoff" },
    LOOT_SAMPLE_SWEAT = { "Troll Sweat", "Trollschweiß" },
    LOOT_SAMPLE_STONE = { "Invader's Scourgestone", "Geißelstein des Eindringlings" },
})

local EVENTS = {
    CHAT_MSG_LOOT = true,
    CHAT_MSG_MONEY = true,
    GET_ITEM_INFO_RECEIVED = true,
    BAG_UPDATE_DELAYED = true,
    PLAYER_INTERACTION_MANAGER_FRAME_HIDE = true,
}

local function Db() return ns.db or ns.DEFAULTS end
local function On() return Db().lootFeed == true and not ns.WarningsOnly() end
local function Ground() return math.max(0, math.min(1, tonumber(Db().lootFeedGround) or 0.8)) end
local function Hold() return tonumber(Db().lootFeedHold) or 5 end

local m = S.Module({
    key = "lootFeed",
    classes = nil,
    defaults = {
        lootFeed = false,
        lootFeedQuality = 0,
        lootFeedCoins = true,
        lootFeedAlone = true,
        lootFeedGround = 0.8,
        lootFeedHold = 5,
        lootFeedScale = 1,
    },
    events = EVENTS,
    WantsEvent = function() return On() end,
})
LF.module = m
S.Want(EVENTS)

-- ---------------------------------------------------------------------------------------------
-- Reading the game's lines
-- ---------------------------------------------------------------------------------------------
-- A format string of the client as a pattern. Both orders of "%s" and "%d" occur (also as "%2$d").
local function Pattern(key, pushed)
    local fmt = _G[key]
    if type(fmt) ~= "string" or fmt == "" then return end
    local item, count = fmt:find("%%%d?%$?s"), fmt:find("%%%d?%$?d")
    local pattern = fmt:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
        :gsub("%%%%%d?%%?%$?s", "(.+)"):gsub("%%%%%d?%%?%$?d", "(%%d+)")
    return { text = "^" .. pattern .. "$", countFirst = item and count and count < item, pushed = pushed }
end

local patterns
local function Patterns()
    if patterns then return patterns end
    patterns = {}
    -- The one with a count first: the plain form would take "x2" for a part of the link.
    for _, key in ipairs({ "LOOT_ITEM_SELF", "LOOT_ITEM_BONUS_ROLL_SELF", "LOOT_ITEM_PUSHED_SELF" }) do
        local pushed = key == "LOOT_ITEM_PUSHED_SELF"
        patterns[#patterns + 1] = Pattern(key .. "_MULTIPLE", pushed)
        patterns[#patterns + 1] = Pattern(key, pushed)
    end
    return patterns
end

-- Some lines, a catch from fishing among them, name the item without a link: "[Name]".
local function Unlinked(text)
    local title = text:match("^%[(.-)%]$")
    local instant = title and _G.C_Item and _G.C_Item.GetItemInfoInstant
    if not instant then return end
    local ok, id = pcall(instant, title)
    if ok and Plain(id) and type(id) == "number" then return "item:" .. id, title end
end

-- The player's own item in a loot line: its link, how many, whether it was handed over rather than looted, its name.
function LF.ReadItem(text)
    if not Plain(text) or type(text) ~= "string" then return end
    for _, p in ipairs(Patterns()) do
        local a, b = text:match(p.text)
        if a then
            local link, count = a, b
            if p.countFirst then link, count = b, a end
            local title
            if link:find("|Hitem:", 1, true) then title = link:match("|h%[(.-)%]|h") else link, title = Unlinked(link) end
            if link then return link, tonumber(count) or 1, p.pushed, title end
        end
    end
end

local amounts
function LF.ReadCoins(text)
    if not Plain(text) or type(text) ~= "string" then return 0 end
    if not amounts then
        amounts = {}
        for i, key in ipairs({ "GOLD_AMOUNT", "SILVER_AMOUNT", "COPPER_AMOUNT" }) do
            local p = Pattern(key)
            amounts[i] = p and p.text:sub(2, -2) or "$^"
        end
    end
    local copper = 0
    for i, unit in ipairs(COINS) do copper = copper + (tonumber(text:match(amounts[i])) or 0) * unit[1] end
    return copper
end

-- The two largest coins of an amount: "2g 44s", "12s 12c", "71c".
function LF.Money(copper)
    local out, taken = "", 0
    for _, unit in ipairs(COINS) do
        local n = math.floor(copper / unit[1])
        copper = copper - n * unit[1]
        if taken > 0 or n > 0 then
            taken = taken + 1
            if n > 0 then out = out .. (out ~= "" and "  " or "") .. n .. unit[2] end
        end
        if taken == 2 then break end
    end
    return out
end

-- Windows that hand items over. Their items come as the same "You receive item" line as a quest's reward.
local HANDOVER = { "Merchant", "MailInfo", "TradePartner", "Banker", "CharacterBanker", "AccountBanker", "GuildBanker", "Auctioneer" }
local quietUntil = 0
local function HandedOver()
    if ns.Now() < quietUntil then return true end
    local manager, types = _G.C_PlayerInteractionManager, _G.Enum and _G.Enum.PlayerInteractionType
    if not (manager and types) then return false end
    for _, name in ipairs(HANDOVER) do
        if types[name] then
            local ok, open = pcall(manager.IsInteractingWithNpcOfType, types[name])
            if ok and Plain(open) and open == true then return true end
        end
    end
    return false
end

-- What the game knows of an item: its icon at once, the vendor's price as soon as the client has it (else nil).
local function ItemInfo(link, id)
    local item = _G.C_Item
    local icon, price
    if item and item.GetItemIconByID then
        local ok, v = pcall(item.GetItemIconByID, id)
        if ok and Plain(v) then icon = v end
    end
    if item and item.GetItemInfo then
        local ok, name, _, _, _, _, _, _, _, _, _, sell = pcall(item.GetItemInfo, link)
        if ok and Plain(name) and name and Plain(sell) and type(sell) == "number" then price = sell end
    end
    return icon, price
end

local function InBags(link)
    local item = _G.C_Item
    if not (item and item.GetItemCount) then return 0 end
    local ok, n = pcall(item.GetItemCount, link)
    return ok and Plain(n) and type(n) == "number" and n or 0
end

-- ---------------------------------------------------------------------------------------------
-- The lines. The live feed and the samples are the same board.
-- ---------------------------------------------------------------------------------------------
local function QualityColor(quality)
    local item = _G.C_Item
    if quality and item and item.GetItemQualityColor then
        local ok, r, g, b = pcall(item.GetItemQualityColor, quality)
        if ok and Plain(r) and type(r) == "number" then return r, g, b end
    end
    return 1, 1, 1
end

local function BuildRow(box)
    local f = CreateFrame("Frame", nil, box)
    f:SetSize(W - 2, ROW)
    f.icon = UI.Unsnap(f:CreateTexture(nil, "ARTWORK"))
    f.icon:SetSize(ICON, ICON)
    f.icon:SetPoint("LEFT", f, "LEFT", 4, 0)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local function Word(justify)
        local fs = f:CreateFontString(nil, "OVERLAY")
        fs:SetWordWrap(false)
        fs:SetJustifyH(justify)
        return fs
    end
    f.d = {}   -- what stands in it: see Add
    f.name, f.count, f.value = Word("LEFT"), Word("LEFT"), Word("RIGHT")
    f.name:SetPoint("LEFT", f, "LEFT", TEXT_X, 0)
    f.count:SetPoint("LEFT", f.name, "RIGHT", COUNT_GAP, 0)
    f.value:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
    UI.Tint(f.count, TOK.dim)
    return f
end

local function PaintRow(f)
    local d = f.d
    -- The house font is a bold one, made for a number in a fight. Names to read take the menu's half-bold face; a
    -- font the player chose stays.
    local chosen = Db().font
    local house = chosen == nil or chosen == "own:House"
    local font = house and ns.MenuFace("strong") or ns.FontPath(chosen)
    local size = house and TEXT or TEXT + 1
    local free = d.price == 0 and not d.coins
    local bare = Ground() < BARE
    for _, fs in ipairs({ f.name, f.count, f.value }) do
        ns.SetFont(fs, free and fs == f.value and size - 1 or size, bare and "OUTLINE" or "", font)
        UI.Shadow(fs, not bare)
        fs:SetShadowColor(0, 0, 0, SHADOW)
    end
    f.icon:SetTexture(d.texture or UNKNOWN_ICON)
    local r, g, b = QualityColor(d.quality)
    f.name:SetTextColor(r, g, b)
    f.count:SetText(not d.coins and d.qty > 1 and ("×" .. d.qty) or "")
    if free then
        -- What no vendor buys: how many there are by now.
        local n = d.bags or InBags(d.link)
        f.value:SetText(n > 0 and L.LOOT_IN_BAGS:format(n) or "")
    else
        f.value:SetText(d.price and LF.Money(d.price * d.qty) or "")
    end
    UI.Tint(f.value, free and TOK.dim or TOK.text)
    -- The count and the value always stand in full, a long name gives way.
    f.name:SetWidth(0)
    f.name:SetText(d.title)
    local function Width(fs)
        local w = math.ceil(UI.TextWidth(fs))
        return w > 0 and w + 2 or 0
    end
    local value, count, name = Width(f.value), Width(f.count), Width(f.name)
    local room = W - 2 - TEXT_X - PAD - (value > 0 and value + GAP or 0) - (count > 0 and count + COUNT_GAP or 0)
    f.name:SetWidth(math.max(1, name > 0 and math.min(name, room) or room))
end

-- point: where it hangs in its parent. At "BOTTOM" the newest line stands at the foot and older ones move up.
local function NewBoard(parent, point)
    local board = { rows = {}, pool = {} }
    local box = CreateFrame("Frame", nil, parent)
    board.box = box
    box:SetPoint(point, parent, point, 0, 0)
    box:SetSize(W, ROW + 2)
    local ground = UI.Fill(box, "BACKGROUND", TOK.ink, 1)
    ground:SetAllPoints()
    ground:SetAlpha(Ground())
    board.ground = ground
    box:Hide()

    -- From the foot up: the coins, then the newest item, above it the older ones.
    function board:Layout()
        local n = #self.rows
        local at = 0
        local function Put(row)
            row:ClearAllPoints()
            row:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 1, 1 + at * ROW)
            row.d.at = at
            at = at + 1
        end
        for i = 1, n do if self.rows[i].d.coins then Put(self.rows[i]) end end
        for i = n, 1, -1 do if not self.rows[i].d.coins then Put(self.rows[i]) end end
        box:SetHeight(math.max(1, n) * ROW + 2)
        box:SetShown(n > 0)
    end

    function board:Drop(row)
        for i = #self.rows, 1, -1 do if self.rows[i] == row then table.remove(self.rows, i) end end
        if rawget(row, "hpLeave") then row.hpLeave:Stop() end
        row.d.fading = nil
        row:Hide()
        self.pool[#self.pool + 1] = row
    end

    function board:Clear()
        for i = #self.rows, 1, -1 do self:Drop(self.rows[i]) end
        self:Layout()
    end

    -- data: { key, title, qty, price (each, nil while unknown), quality, texture, link, id, bags, coins, expires }
    function board:Add(data)
        local row
        for _, r in ipairs(self.rows) do if r.d.key == data.key then row = r end end
        if row then
            local d = row.d
            d.qty, d.price, d.expires = d.qty + data.qty, data.price or d.price, data.expires
            if d.fading then row.hpLeave:Stop(); d.fading = nil end
        else
            row = table.remove(self.pool) or BuildRow(box)
            row.d = {}
            for k, v in pairs(data) do row.d[k] = v end
            self.rows[#self.rows + 1] = row
            local gone = #self.rows > MAX and self:Least()
            if gone then self:Drop(gone) end
            if gone == row then return end
            row:Show()
        end
        PaintRow(row)
        self:Layout()
        return row
    end

    -- The line that makes room in a big pull: of the lowest quality the oldest, so that no good drop is pushed out.
    function board:Least()
        local least
        for _, r in ipairs(self.rows) do
            if not r.d.coins and (not least or r.d.quality < least.d.quality) then least = r end
        end
        return least
    end

    function board:Paint()
        ground:SetAlpha(Ground())
        for _, row in ipairs(self.rows) do PaintRow(row) end
    end
    return board
end

-- ---------------------------------------------------------------------------------------------
-- The live feed
-- ---------------------------------------------------------------------------------------------
local anchor = S.Anchor("lootFeed", L.MOD_LOOT, 480, 140, W, HEIGHT)
anchor.free = true
anchor.module = m
anchor.scaleKey = "lootFeedScale"
anchor.enabled = On
LF.anchor = anchor
-- Its own place is right of the middle, above the notices: on a small screen as far out and up as there is room.
anchor.AutoPlace = function(x, y)
    local width = UIParent:GetWidth()
    if Plain(width) and type(width) == "number" and width >= 480 then
        x = math.min(x, math.floor((width / 2 - 4) / S.AnchorScale(anchor) - W / 2))
    end
    local top = S.AutoTop(UIParent:GetHeight())
    if top then y = math.min(y, math.floor(top / S.AnchorScale(anchor) - HEIGHT / 2)) end
    return x, y
end

local st = { items = 0, coins = 0, other = 0, handed = 0, secret = 0, unlocked = false }
LF.state = st
local live, token, hovered = nil, 0, nil

local function Board()
    if not live then live = NewBoard(S.AnchorFrame(anchor), "BOTTOM"); LF.board = live end
    return live
end

local Step
local function Arm()
    token = token + 1
    if hovered then return end
    local soonest
    for _, row in ipairs(live.rows) do
        if not row.d.fading and (not soonest or row.d.expires < soonest) then soonest = row.d.expires end
    end
    if not soonest then return end
    local mine = token
    ns.After(soonest - ns.Now(), function() if mine == token then Step() end end)
end

Step = function()
    local now = ns.Now()
    for i = #live.rows, 1, -1 do
        local row = live.rows[i]
        if not row.d.fading and row.d.expires <= now + 0.01 then
            local d = row.d
            d.fading = true
            row.hpLeave:Play()
            -- An animation does not end while the interface is hidden.
            ns.After(UI.MOTION.LEAVE + 0.1, function()
                if row.d == d and d.fading then live:Drop(row); live:Layout() end
            end)
        end
    end
    Arm()
end

local function Leave(row)
    if hovered ~= row then return end
    hovered = nil
    if GameTooltip and GameTooltip:IsOwned(row) then GameTooltip:Hide() end
    local stay = ns.Now() + LINGER
    for _, r in ipairs(live.rows) do if r.d.expires < stay then r.d.expires = stay end end
    Arm()
end

-- While the pointer is on a line all of them stay. Clicks go through to the game, also in a fight.
local function Enter(row)
    if row.d.fading then return end
    hovered = row
    token = token + 1
    if not (row.d.link and GameTooltip) then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(row.d.link)
    local n = InBags(row.d.link)
    if n > 0 then GameTooltip:AddLine(L.LOOT_IN_BAGS:format(n), TOK.dim[1], TOK.dim[2], TOK.dim[3]) end
    GameTooltip:Show()
end

local function Show(data)
    local board = Board()
    data.expires = ns.Now() + Hold()   -- known before another line makes room: that one may be under the pointer
    local row = board:Add(data)
    if not row then return end
    if not rawget(row, "hpLeave") then
        UI.AddLeave(row)
        row.hpLeave:SetScript("OnFinished", function()
            -- A line that found more of its item in the meantime stays.
            if row.d.fading then board:Drop(row); board:Layout() end
        end)
        row:SetScript("OnEnter", Enter)
        row:SetScript("OnLeave", Leave)
        row:SetScript("OnHide", Leave)
        row:SetMouseClickEnabled(false)
        row:SetMouseMotionEnabled(true)
    end
    if st.unlocked then board.box:Hide() end
    Arm()
end

-- ---------------------------------------------------------------------------------------------
-- The only one: what else shows the same loot steps back while this feed is on, and returns as it was
-- ---------------------------------------------------------------------------------------------
-- The game's own pop-ups for items and coins (AlertFrames.lua). The one for a legendary stays.
local POPUPS = { "SHOW_LOOT_TOAST", "SHOW_LOOT_TOAST_UPGRADE", "LOOT_ITEM_ROLL_WON" }
local silenced, hidden = {}, {}

-- The feeds of other addons. Only their frame is hidden, their settings are never touched.
local function OtherFeeds()
    local eui = _G.EllesmereUI
    local element = type(eui) == "table" and type(eui._unlockRegisteredElements) == "table"
        and eui._unlockRegisteredElements.EUI_LootFeed
    local theirs
    if type(element) == "table" and type(element.getFrame) == "function" then
        local ok, frame = pcall(element.getFrame, "EUI_LootFeed")
        theirs = ok and frame or nil
    end
    return theirs, _G.NaowhForeverLootFeed
end

local function HideFeed(frame)
    if type(frame) == "table" and frame.IsShown and frame:IsShown() then
        frame:Hide()
        hidden[frame] = true
    end
end

local function Alone()
    if S.Locked() then return end   -- nothing is registered or taken out in a fight; its end reads the settings anew
    local alert = _G.AlertFrame
    if On() and Db().lootFeedAlone ~= false then
        for _, event in ipairs(POPUPS) do
            if alert and alert:IsEventRegistered(event) then
                alert:UnregisterEvent(event)
                silenced[event] = true
            end
        end
        local one, two = OtherFeeds()
        HideFeed(one)
        HideFeed(two)
    else
        for event in pairs(silenced) do alert:RegisterEvent(event) end
        for frame in pairs(hidden) do frame:Show() end
        silenced, hidden = {}, {}
    end
end

local function OnItem(text)
    local link, count, pushed, title = LF.ReadItem(text)
    if not link then st.other = st.other + 1; return end
    if pushed and HandedOver() then st.handed = st.handed + 1; return end
    local id = tonumber(link:match("item:(%d+)"))
    if not (id and title) then st.other = st.other + 1; return end
    local quality = tonumber(link:match("|cnIQ(%d+):"))
    if not quality and _G.C_Item and _G.C_Item.GetItemQualityByID then
        local ok, q = pcall(_G.C_Item.GetItemQualityByID, link)
        quality = ok and Plain(q) and type(q) == "number" and q or nil
    end
    st.items = st.items + 1
    if (quality or 1) < (tonumber(Db().lootFeedQuality) or 0) then return end
    local icon, price = ItemInfo(link, id)
    if not price and _G.C_Item and _G.C_Item.RequestLoadItemDataByID then pcall(_G.C_Item.RequestLoadItemDataByID, id) end
    Show({ key = id .. title, title = title, qty = count, price = price, quality = quality or 1,
        texture = icon, link = link, id = id })
end

local function OnCoins(text)
    local copper = LF.ReadCoins(text)
    if copper <= 0 then return end
    st.coins = st.coins + 1
    if Db().lootFeedCoins == false then return end
    Show({ key = "coins", coins = true, title = L.LOOT_COINS, qty = copper, price = 1, texture = COIN_ICON })
end

function m.OnEvent(_, event, arg)
    if not On() then return end
    if event == "CHAT_MSG_LOOT" or event == "CHAT_MSG_MONEY" then
        if not Plain(arg) then st.secret = st.secret + 1; return end
        Alone()   -- a feed switched on since then
        if event == "CHAT_MSG_LOOT" then OnItem(arg) else OnCoins(arg) end
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        local types = _G.Enum and _G.Enum.PlayerInteractionType
        for _, name in ipairs(types and HANDOVER or {}) do
            if types[name] == arg then quietUntil = ns.Now() + QUIET end
        end
    elseif live then
        for _, row in ipairs(live.rows) do
            if event == "BAG_UPDATE_DELAYED" then
                if row.d.price == 0 then PaintRow(row) end
            elseif row.d.id ~= nil and row.d.id == arg and not row.d.price then
                local icon, price = ItemInfo(row.d.link, row.d.id)
                row.d.texture, row.d.price = icon or row.d.texture, price
                PaintRow(row)
            end
        end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Samples: unlocked, in the preview and in the menu
-- ---------------------------------------------------------------------------------------------
local ICONS = "Interface\\Icons\\"
local SAMPLES = {
    { key = "stone", title = L.LOOT_SAMPLE_STONE, qty = 1, price = 0, bags = 127, quality = 1, texture = ICONS .. "INV_Jewelry_Talisman_13" },
    { key = "sweat", title = L.LOOT_SAMPLE_SWEAT, qty = 2, price = 71, quality = 0, texture = ICONS .. "INV_Potion_15" },
    { key = "wraps", title = L.LOOT_SAMPLE_WRAPS, qty = 1, price = 7307, quality = 2, texture = ICONS .. "INV_Chest_Leather_04" },
    { key = "cloth", title = L.LOOT_SAMPLE_CLOTH, qty = 4, price = 250, quality = 1, texture = ICONS .. "INV_Fabric_Mageweave_01" },
    { key = "fang", title = L.LOOT_SAMPLE_FANG, qty = 1, price = 24493, quality = 3, texture = ICONS .. "INV_Misc_MonsterFang_01" },
    { key = "coins", coins = true, title = L.LOOT_COINS, qty = 1106, price = 1, texture = COIN_ICON },
}

-- As the player has set it: what the settings leave out is missing here as well.
local function FillSample(board, from)
    board:Clear()
    board:Paint()
    for i = from, #SAMPLES do
        local data = SAMPLES[i]
        if data.coins and Db().lootFeedCoins ~= false
            or not data.coins and data.quality >= (tonumber(Db().lootFeedQuality) or 0) then
            board:Add(data)
        end
    end
end

local sample
local function Refresh()
    if st.unlocked and On() then
        sample = sample or NewBoard(S.AnchorFrame(anchor), "BOTTOM")
        FillSample(sample, 1)
    elseif sample then
        sample:Clear()
    end
    if not live then return end
    if not On() then
        token, hovered = token + 1, nil
        live:Clear()
    else
        live:Paint()
        live:Layout()
        if st.unlocked then live.box:Hide() end
    end
end

anchor.OnUnlock = function(on)
    st.unlocked = on == true
    Refresh()
end

function LF.RefreshFonts()
    if live then live:Paint() end
    if sample then sample:Paint() end
    if LF.menu then LF.menu:Paint() end
end

function m.OnProfile()
    Refresh()
    Alone()
end
function m.OnOptionCombat() Refresh() end

function m.State()
    if not Db().lootFeed then return false, "option:lootFeed" end
    if ns.WarningsOnly() then return false, "warningsOnly" end
    return true
end

function m.Check(_, add)
    if not On() then return end   -- m.State says why
    add(("from=%d coins=%s hold=%d lines=%d seen=%d/%d other=%d handed=%d secret=%d popups=%s feeds=%s"):format(
        tonumber(Db().lootFeedQuality) or 0, Db().lootFeedCoins ~= false and "T" or "F", Hold(),
        live and #live.rows or 0, st.items, st.coins, st.other, st.handed, st.secret,
        next(silenced) and "off" or "-", next(hidden) and "off" or "-"))
end

-- from: the first of SAMPLES in it. The menu takes what its stage holds at full size.
function LF.Sample(parent, from)
    local f = CreateFrame("Frame", nil, parent)
    local board = NewBoard(f, "TOPLEFT")
    LF.menu = board
    function f.Refresh()
        FillSample(board, from or 4)
        f:SetSize(W, math.max(1, #board.rows) * ROW + 2)
    end
    function f.Scale() return S.AnchorScale(anchor) end
    f.Refresh()
    f.board = board
    return f
end

local function Off() return not Db().lootFeed end

S.Page({
    key = "lootFeed",
    group = "all",
    name = L.MOD_LOOT,
    module = m,
    order = 26,
    icon = "INV_Misc_Bag_08",
    sample = LF.Sample,
    build = function(page, kit)
        local L2 = kit.L
        kit.SegmentRow(page, "lootFeedQuality", L2.LOOT_QUALITY, "", 352, { { 0, L2.LOOT_ALL }, { 1, L2.LOOT_COMMON },
            { 2, L2.LOOT_UNCOMMON }, { 3, L2.LOOT_RARE } }).dimBy = Off
        kit.ToggleRow(page, "lootFeedCoins", L2.LOOT_COINS, "").dimBy = Off
        kit.ToggleRow(page, "lootFeedAlone", L2.LOOT_ALONE, L2.LOOT_ALONE_TIP).dimBy = Off
        kit.SliderRow(page, "lootFeedGround", L2.LOOT_GROUND, "", 0, 1, 0.05,
            function(v) return ("%d%s%%"):format(math.floor(v * 100 + 0.5), L2.PERCENT_GAP or "") end, true).dimBy = Off
        kit.SliderRow(page, "lootFeedHold", L2.LOOT_HOLD, "", 3, 15, 1,
            function(v) return ("%d s"):format(math.floor(v + 0.5)) end, true).dimBy = Off
    end,
})

return LF
