-- Thick as Thieves: core
-- Shared helpers, saved data, module registration and slash commands for the
-- suite's modules (Pickpocket, Poisons). Modules are separate addons that list
-- ThickAsThieves as a dependency and register themselves with TAT.RegisterModule.

local ADDON = ...
local TAT = {}
ThickAsThieves = TAT

local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
TAT.name    = "Thick as Thieves"
TAT.version = GetMeta and GetMeta(ADDON, "Version") or "?"
TAT.icon    = "Interface\\Icons\\ClassIcon_Rogue"
TAT.hex     = "fff569"                      -- rogue class color, the suite's accent
TAT.color   = { 1, 0.96, 0.41 }

TAT.modules = {}                            -- [key] = module definition
TAT.order   = {}                            -- module keys in display order
TAT.issecret = issecretvalue or function() return false end

---------------------------------------------------------------------------
-- Text helpers
---------------------------------------------------------------------------
local function Accent(text) return "|cff" .. TAT.hex .. text .. "|r" end
TAT.Accent = Accent

-- Chat message: "Thick as Thieves: text" or "Pickpocket: text" for a module.
-- Right-clicking the minimap or AddOns-list button: shows or hides the BRD
-- Buddy banner (set by that module when it's loaded), otherwise opens settings.
function TAT.RightClick()
    if TAT.ToggleBanner then TAT.ToggleBanner() else TAT.OpenSettings() end
end

function TAT.Msg(text, source)
    print(Accent((source or TAT.name) .. ":") .. " " .. text)
end

function TAT.Debug(source, ...)
    if TAT.db and TAT.db.debug then
        print("|cff88ccff" .. (source or TAT.name) .. " debug:|r", ...)
    end
end

-- "1 coffer", "3 coffers"
function TAT.Plural(n, word)
    return ("%d %s%s"):format(n, word, n == 1 and "" or "s")
end

-- "Dec 7" or "Dec 7, 2026" (no leading zero on the day)
function TAT.ShortDate(t, withYear)
    local text = date(withYear and "%b %d, %Y" or "%b %d", t)
    return (text:gsub(" 0(%d)", " %1"))
end

-- "1:05:12"
function TAT.Clock(secs)
    secs = math.floor(secs or 0)
    return ("%d:%02d:%02d"):format(math.floor(secs / 3600), math.floor(secs / 60) % 60, secs % 60)
end

-- "41m" or "2h 05m"
function TAT.Hours(secs)
    secs = math.floor(secs or 0)
    if secs < 3600 then return ("%dm"):format(math.floor(secs / 60)) end
    return ("%dh %02dm"):format(math.floor(secs / 3600), math.floor(secs / 60) % 60)
end

---------------------------------------------------------------------------
-- Money: coin icons like the game's own money displays.
-- TAT.Money(12345678)        -> "1,234 [gold] 56 [silver]"
-- TAT.Money(copper, true)    -> plain letters "1,234g 56s" (for narrow spots)
---------------------------------------------------------------------------
local GOLD   = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
local SILVER = "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"
local COPPER = "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t"

local function Thousands(n)
    return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

function TAT.Money(copper, plain)
    copper = math.floor(copper or 0)
    local g = math.floor(copper / 10000)
    local s = math.floor(copper / 100) % 100
    local c = copper % 100
    local gu, su, cu = GOLD, SILVER, COPPER
    if plain then gu, su, cu = "|cffffd700g|r", "|cffc7c7cfs|r", "|cffeda55fc|r" end
    if g > 0 then
        return ("%s%s %d%s"):format(Thousands(g), gu, s, su)
    elseif s > 0 then
        return ("%d%s %d%s"):format(s, su, c, cu)
    end
    return ("%d%s"):format(c, cu)
end

-- Gains in green with "+", losses in red with "-".
function TAT.Signed(copper, plain)
    if copper < 0 then return "|cffff4040-|r" .. TAT.Money(-copper, plain) end
    return "|cff40ff40+|r" .. TAT.Money(copper, plain)
end

---------------------------------------------------------------------------
-- Saved data with versioned migrations (shared by core and modules).
-- TAT.SetupDB(db, version, migrations, defaults) runs each migration once,
-- in order, then fills in any missing defaults. Returns db.
---------------------------------------------------------------------------
function TAT.SetupDB(db, version, migrations, defaults)
    local from = db.version or 1
    for v = from + 1, version do
        if migrations and migrations[v] then migrations[v](db) end
    end
    db.version = version
    for k, v in pairs(defaults or {}) do
        if db[k] == nil then db[k] = type(v) == "table" and CopyTable(v) or v end
    end
    return db
end

-- Temporary enchants on a weapon (poisons, sharpening stones, weightstones,
-- oils), read from the green "<name> (<time>)" lines its tooltip shows.
-- Returns a list of { name, left (seconds) }, or nil when the tooltip can't be
-- read (no weapon, or its text is hidden from addons, as in combat).
local scanner
local UNIT_SECS = { sec = 1, min = 60, hour = 3600, hr = 3600, day = 86400 }

-- Finds the "(30 min)" part anywhere in the line (a line can also carry other
-- brackets, like "Sharpened (+8 Damage) (30 min)" or a charge count).
-- Returns seconds and the line without that part.
local function ParseTime(text)
    for group, n, unit in text:gmatch("(%((%d+)%s*(%a+)%))") do
        unit = unit:lower()
        for key, secs in pairs(UNIT_SECS) do
            if unit:sub(1, #key) == key then
                local name = strtrim((text:gsub(group:gsub("%p", "%%%0"), "", 1)))
                return tonumber(n) * secs, name
            end
        end
    end
end

function TAT.WeaponEnchants(slotID)
    if not GetInventoryItemID("player", slotID) then return nil end
    if not scanner then
        scanner = CreateFrame("GameTooltip", "ThickAsThievesScanTooltip", nil, "GameTooltipTemplate")
    end
    scanner:SetOwner(WorldFrame, "ANCHOR_NONE")
    scanner:ClearLines()
    scanner:SetInventoryItem("player", slotID)
    if scanner:NumLines() < 2 then scanner:Hide(); return nil end      -- item data not loaded yet
    local list = {}
    for i = 2, scanner:NumLines() do
        local fs = _G["ThickAsThievesScanTooltipTextLeft" .. i]
        local text = fs and fs:GetText()
        if text and TAT.issecret(text) then scanner:Hide(); return nil end
        if text then
            local r, g, b = fs:GetTextColor()
            local left, name = ParseTime(text)
            if left and g > 0.9 and r < 0.2 and b < 0.2 then      -- green timed line
                list[#list + 1] = { name = name, left = left }
            end
        end
    end
    scanner:Hide()
    return list
end

-- Saved data from a standalone addon (e.g. Pickpocket Tracker), if that addon
-- is still enabled this session. Modules copy it once into their own data.
function TAT.LegacyData(globalName)
    local data = _G[globalName]
    if type(data) == "table" and next(data) ~= nil then return data end
end

---------------------------------------------------------------------------
-- Modules
-- TAT.RegisterModule("pickpocket", {
--     title = "Pickpocket", icon = "...", order = 10, description = "...",
--     tabs = { { key = "coffers", title = "Coffers", build = fn(page), update = fn() } },
--     settings = { { key = "banner", label = "...", tooltip = "...", get = fn, set = fn(v) } },
--     commands = { { word = "scan", usage = "/tat scan", help = "...", run = fn(args) } },
--     minimapTooltip = fn(tooltip),
-- })
---------------------------------------------------------------------------
-- Modules the suite knows about, so the Options page can show what's missing.
TAT.KNOWN = {
    { addon = "ThickAsThieves_BRDBuddy", title = "BRD Buddy",
      description = "Pickpocket marks, gold per hour, and Blackrock Depths coffer and run stats." },
    { addon = "ThickAsThieves_Poisons", title = "Poisons",
      description = "Apply, refresh and craft poisons from one action bar macro." },
    { addon = "ThickAsThieves_Consumables", title = "Consumables",
      description = "Reminders for poisons, sharpening stones and weightstones, weapon oils and food." },
    { addon = "ThickAsThieves_Lockpicking", title = "Lockpicking",
      description = "Right-click a locked box, or hover it and press your key, to pick the lock." },
    { addon = "ThickAsThieves_Combat", title = "Combat",
      description = "Energy bar colors for the game's resource display, and proc icons beside its Cooldown Manager." },
}

function TAT.RegisterModule(key, def)
    if TAT.modules[key] then return TAT.modules[key] end
    def.key = key
    def.order = def.order or (#TAT.order + 1) * 10
    def.tabs, def.settings, def.commands = def.tabs or {}, def.settings or {}, def.commands or {}
    TAT.modules[key] = def
    TAT.order[#TAT.order + 1] = key
    table.sort(TAT.order, function(a, b) return TAT.modules[a].order < TAT.modules[b].order end)
    if TAT.OnModuleRegistered then TAT.OnModuleRegistered(def) end
    return def
end

function TAT.EachModule()
    local i = 0
    return function()
        i = i + 1
        local key = TAT.order[i]
        return key and TAT.modules[key]
    end
end

---------------------------------------------------------------------------
-- Slash commands: /tat and /thieves
---------------------------------------------------------------------------
local function Help()
    local H = function(t) print(Accent(t)) end
    local L = function(cmd, what) print(("  |cffffffff%s|r  |cffaaaaaa%s|r"):format(cmd, what)) end
    H(TAT.name .. " commands (/tat or /thieves)")
    L("/tat", "Open or close the stats window")
    L("/tat config", "Open Options > AddOns > " .. TAT.name)
    L("/tat help", "Show this list")
    L("/tat debug", "Turn debug messages on or off")
    for m in TAT.EachModule() do
        if #m.commands > 0 then
            H(m.title)
            for _, c in ipairs(m.commands) do
                if c.usage then L(c.usage, c.help) end   -- extra words share one entry
            end
        end
    end
end

SLASH_THICKASTHIEVES1 = "/tat"
SLASH_THICKASTHIEVES2 = "/thieves"
SlashCmdList.THICKASTHIEVES = function(msg)
    msg = strtrim((msg or ""):lower())
    if msg == "" then
        TAT.OpenWindow()
    elseif msg == "help" then
        Help()
    elseif msg == "config" or msg == "options" or msg == "settings" then
        TAT.OpenSettings()
    elseif msg == "debug" then
        TAT.db.debug = not TAT.db.debug
        TAT.Msg(TAT.db.debug and "Debug messages on." or "Debug messages off.")
    else
        -- longest matching module command wins ("coffer reset" before "coffer")
        local best, bestLen
        for m in TAT.EachModule() do
            for _, c in ipairs(m.commands) do
                local w = c.word
                if (msg == w or msg:sub(1, #w + 1) == w .. " ") and (not bestLen or #w > bestLen) then
                    best, bestLen = c, #w
                end
            end
        end
        if best then
            best.run(strtrim(msg:sub(bestLen + 1)))
        else
            TAT.Msg("Unknown command. Type /tat help to see all commands.")
        end
    end
end

---------------------------------------------------------------------------
-- Core saved data and startup
---------------------------------------------------------------------------
local DB_VERSION = 2
local MIGRATIONS = {
    -- 2: window position and last tab moved into db.window
    [2] = function(db)
        if db.winPos or db.winTab then
            db.window = { pos = db.winPos, tab = db.winTab }
        end
        db.winPos, db.winTab = nil, nil
    end,
}
local DEFAULTS = {
    angle = 200, hideMinimap = false, debug = false,
    window = { pos = { "CENTER", "CENTER", 0, 40 } },
}

local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" and name == ADDON then
        ThickAsThievesDB = ThickAsThievesDB or {}
        TAT.db = TAT.SetupDB(ThickAsThievesDB, DB_VERSION, MIGRATIONS, DEFAULTS)
    elseif event == "PLAYER_LOGIN" then
        -- every module has registered by now
        TAT.CreateMinimapButton()
        TAT.RegisterSettings()
        self:UnregisterAllEvents()
    end
end)

-- The game's AddOns button next to the minimap (## AddonCompartmentFunc).
function ThickAsThieves_OnAddonCompartmentClick(_, button)
    if button == "RightButton" then TAT.RightClick() else TAT.OpenWindow() end
end
