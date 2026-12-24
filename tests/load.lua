-- Loads every file of the TOC in its order, for all nine classes in English and German, against a client that
-- knows frames and little else. From the repository's root:  lua5.1 tests/load.lua
local ROOT = arg[1] or "HIVECombat"
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

local files = {}
for line in io.lines(ROOT .. "/HIVECombat.toc") do
    line = line:gsub("\r", ""):match("^%s*(.-)%s*$")
    if line:match("%.lua$") and line:sub(1, 1) ~= "#" then files[#files + 1] = line end
end
assert(#files > 0, "the TOC lists no Lua file")

local function Widget()
    local widget = { scripts = {} }
    function widget:SetScript(event, fn) self.scripts[event] = fn end
    function widget:HookScript(event, fn) self.scripts[event] = self.scripts[event] or fn end
    function widget:GetScript(event) return self.scripts[event] end
    function widget.CreateTexture() return Widget() end
    function widget.CreateFontString() return Widget() end
    function widget.CreateAnimationGroup() return Widget() end
    function widget.CreateAnimation() return Widget() end
    return setmetatable(widget, { __index = function(_, key)
        if type(key) == "string" and key:match("^%u") then return function() end end
    end })
end

local function Client(class, locale)
    local env = {}
    for _, name in ipairs({ "assert", "error", "getmetatable", "ipairs", "math", "next", "pairs", "pcall", "print", "rawequal",
        "rawget", "rawset", "select", "setmetatable", "string", "table", "tonumber", "tostring", "type", "unpack", "xpcall" }) do
        env[name] = _G[name]
    end
    env._G = env
    env.date, env.time, env.wipe = os.date, os.time, function(t) for k in pairs(t) do t[k] = nil end return t end
    env.CreateFrame = function(_, name)
        local frame = Widget()
        if name then env[name] = frame end
        return frame
    end
    env.UIParent, env.GameTooltip, env.SlashCmdList, env.UISpecialFrames = Widget(), Widget(), {}, {}
    env.GetTime = function() return 100 end
    env.GetLocale = function() return locale end
    env.UnitClass = function() return class, class end
    env.InCombatLockdown = function() return false end
    env.hooksecurefunc = function() end
    env.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
    env.C_Timer = { After = function() end, NewTicker = function() return Widget() end }
    return env
end

for _, locale in ipairs({ "enUS", "deDE" }) do
    for _, class in ipairs(CLASSES) do
        local env, ns = Client(class, locale), {}
        for _, file in ipairs(files) do
            local chunk = assert(loadfile(ROOT .. "/" .. file:gsub("\\", "/")))
            setfenv(chunk, env)
            local ok, err = pcall(chunk, "HIVECombat", ns)
            assert(ok, ("%s, %s, %s: %s"):format(file, class, locale, tostring(err)))
        end
        assert(env.SlashCmdList.HIVECOMBAT, "/hc is missing")
    end
end
print(("%d files load for %d classes in 2 languages"):format(#files, #CLASSES))
