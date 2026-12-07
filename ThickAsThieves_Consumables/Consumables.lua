-- Thick as Thieves: Consumables module
-- Reminds you, out of combat, when a consumable you use is missing or about to
-- run out: poisons, sharpening stones and weightstones, weapon oils, and food.
-- Each kind has its own settings. A small reminder panel lists what's needed.

local ADDON  = ...
local TAT    = ThickAsThieves
local UI     = TAT.UI
local MODULE = "Consumables"
local issecret = TAT.issecret
local DB                                          -- ThickAsThieves_ConsumablesDB (per character)

local SLOTS      = { "mh", "oh" }
local SLOT_ID    = { mh = 16, oh = 17 }
local SLOT_LABEL = { mh = "Main hand", oh = "Off hand" }

-- The kinds of consumable, in display order. Weapon kinds are read from the
-- weapon's tooltip (the green "<name> (<time>)" line a temporary enchant adds),
-- matched by these words; food is the Well Fed buff.
local KINDS = {
    { key = "poison", title = "Poisons",                     noun = "poison",
      icon = "Interface\\Icons\\Ability_Poisons",            words = { "poison" } },
    { key = "stone",  title = "Sharpening stones and weightstones", noun = "stone",
      icon = "Interface\\Icons\\INV_Stone_SharpeningStone_01", words = { "sharpen", "weighted", "weightstone" } },
    { key = "oil",    title = "Weapon oils",                 noun = "oil",
      icon = "Interface\\Icons\\INV_Potion_100",             words = { " oil" } },
    { key = "food",   title = "Food",                        noun = "food buff",
      icon = "Interface\\Icons\\Spell_Misc_Food" },
}
local BY_KEY = {}
for _, k in ipairs(KINDS) do BY_KEY[k.key] = k end

local DEFAULTS = {
    onlyInstances = true,      -- remind only in dungeons and raids
    showPanel = true,          -- the reminder panel
    panelPos = { "TOP", "TOP", 0, -200 },
    panelScale = 1,
    poison = { mh = true,  oh = true,  warn = 5 },   -- warn = minutes left
    stone  = { mh = false, oh = false, warn = 5 },
    oil    = { mh = false, oh = false, warn = 5 },
    food   = { on = true, warn = 5 },
}
local WARN_STEP, WARN_MAX = 1, 30

---------------------------------------------------------------------------
-- Reading what you have
---------------------------------------------------------------------------
local scanner
local function Scanner()
    if not scanner then
        scanner = CreateFrame("GameTooltip", "ThickAsThievesConsumablesScan", nil, "GameTooltipTemplate")
    end
    scanner:SetOwner(WorldFrame, "ANCHOR_NONE")
    return scanner
end

-- "(30 min)", "(45 sec)", "(1 hour)" -> seconds
local function ParseTime(text)
    local n, unit = text:match("%((%d+)%s*(%a+)%)%s*$")
    n = tonumber(n)
    if not n then return nil end
    unit = unit:lower()
    if unit:find("^h") then return n * 3600 end
    if unit:find("^s") then return n end
    return n * 60
end

local function KindOf(text)
    local lower = " " .. text:lower()
    for _, k in ipairs(KINDS) do
        for _, w in ipairs(k.words or {}) do
            if lower:find(w, 1, true) then return k.key end
        end
    end
end

-- Does this slot hold a weapon (not a shield or held-in-off-hand item)?
local function HasWeapon(slot)
    local id = GetInventoryItemID("player", SLOT_ID[slot])
    if not id then return false end
    local classID = C_Item and C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(id))
    if not classID and GetItemInfoInstant then classID = select(6, GetItemInfoInstant(id)) end
    return classID == nil or classID == 2
end

-- kind -> { name, left (seconds) } for the temporary enchants on one weapon.
local function WeaponEnchants(slot)
    local found = {}
    if not HasWeapon(slot) then return found, false end
    local tt = Scanner()
    tt:ClearLines()
    tt:SetInventoryItem("player", SLOT_ID[slot])
    for i = 2, tt:NumLines() do
        local fs = _G["ThickAsThievesConsumablesScanTextLeft" .. i]
        local text = fs and fs:GetText()
        if text and not issecret(text) then
            local r, g, b = fs:GetTextColor()
            local left = ParseTime(text)
            if left and g > 0.9 and r < 0.2 and b < 0.2 then          -- green timed line
                local kind = KindOf(text)
                if kind then found[kind] = { name = text:gsub("%s*%(.-%)%s*$", ""), left = left } end
            end
        end
    end
    tt:Hide()
    return found, true
end

-- The Well Fed buff: seconds left, or nil when you don't have it.
local FOOD_ICON = 136000                          -- Spell_Misc_Food
local function FoodLeft()
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
    for i = 1, 40 do
        local aura = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
        if not aura then break end
        local name, icon = aura.name, aura.icon
        if not issecret(name) and not issecret(icon) and (name == "Well Fed" or icon == FOOD_ICON) then
            local exp = aura.expirationTime
            if not exp or issecret(exp) or exp == 0 then return math.huge end
            return exp - GetTime()
        end
    end
    return nil
end

local function InInstance()
    local inside, kind = IsInInstance()
    return inside and (kind == "party" or kind == "raid")
end

local function Minutes(secs)
    if secs == math.huge then return "on" end
    if secs >= 3600 then return ("%dh %dm"):format(secs / 3600, (secs % 3600) / 60) end
    return ("%d min"):format(math.max(1, math.floor(secs / 60 + 0.5)))
end

-- Current state of everything, and the reminders that are due:
-- state[kind][slot] = { name, left } or false; reminders = { { kind, slot, text, missing } }
local function Check()
    local state, reminders = {}, {}
    local weapons = {}
    for _, slot in ipairs(SLOTS) do
        local found, has = WeaponEnchants(slot)
        weapons[slot] = { found = found, has = has }
    end
    for _, k in ipairs(KINDS) do
        local cfg = DB[k.key]
        state[k.key] = {}
        if k.key == "food" then
            local left = FoodLeft()
            state.food.on = left and { name = "Well Fed", left = left } or false
            if cfg.on then
                if not left then
                    reminders[#reminders + 1] = { kind = k, text = "No food buff", missing = true }
                elseif left < cfg.warn * 60 then
                    reminders[#reminders + 1] = { kind = k, text = ("Food buff: %s left"):format(Minutes(left)) }
                end
            end
        else
            for _, slot in ipairs(SLOTS) do
                local w = weapons[slot]
                local e = w.found[k.key]
                state[k.key][slot] = w.has and (e or false) or nil
                if cfg[slot] and w.has then
                    if not e then
                        reminders[#reminders + 1] = { kind = k, slot = slot, missing = true,
                            text = ("%s: no %s"):format(SLOT_LABEL[slot], k.noun) }
                    elseif e.left < cfg.warn * 60 then
                        reminders[#reminders + 1] = { kind = k, slot = slot,
                            text = ("%s %s: %s left"):format(SLOT_LABEL[slot], k.noun, Minutes(e.left)) }
                    end
                end
            end
        end
    end
    return state, reminders
end

---------------------------------------------------------------------------
-- Reminder panel: one row per reminder, icon and text. Out of combat only.
---------------------------------------------------------------------------
local panel, rows = nil, {}
local MAX_ROWS = 7

local function CreatePanel()
    panel = UI.Panel("ThickAsThievesConsumablesPanel", UIParent, DB.panelPos)
    panel:SetFrameStrata("MEDIUM")
    local title = panel:CreateFontString(nil, "ARTWORK", UI.FONT_EYEBROW)
    title:SetPoint("TOPLEFT", 10, -9)
    title:SetText("CONSUMABLES")
    for i = 1, MAX_ROWS do
        local icon = UI.Icon(panel, 14)
        icon.holder:SetPoint("TOPLEFT", 10, -24 - (i - 1) * 19)
        local text = panel:CreateFontString(nil, "ARTWORK", UI.FONT_SMALL)
        text:SetPoint("LEFT", icon.holder, "RIGHT", 6, 0)
        rows[i] = { icon = icon, text = text }
    end
    panel:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" and not self.dragged then TAT.OpenWindow("consumables") end
        self.dragged = false
    end)
    panel:HookScript("OnDragStart", function(self) self.dragged = true end)
    panel:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(MODULE)
        GameTooltip:AddLine("Click to change reminders. Drag to move.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    panel:SetScript("OnLeave", GameTooltip_Hide)
    UI.ScaleGrip(panel, {
        get = function() return DB.panelScale end,
        set = function(v) DB.panelScale = v end,
        posTable = DB.panelPos,
    })
    panel:Hide()
end

local function UpdatePanel(reminders)
    if not panel then return end
    local show = DB.showPanel and #reminders > 0 and not InCombatLockdown()
        and (not DB.onlyInstances or InInstance())
    if not show then panel:Hide() return end
    local width = 110
    for i = 1, MAX_ROWS do
        local row, r = rows[i], reminders[i]
        row.icon.holder:SetShown(r ~= nil)
        row.text:SetShown(r ~= nil)
        if r then
            row.icon:SetTexture(r.kind.icon)
            row.text:SetText(r.missing and ("|cffff4040" .. r.text .. "|r") or ("|cffffaa00" .. r.text .. "|r"))
            width = math.max(width, row.text:GetStringWidth() + 46)
        end
    end
    panel:SetSize(width, 30 + math.min(#reminders, MAX_ROWS) * 19)
    panel:Show()
end

local lastState
local function Refresh()
    if not DB or InCombatLockdown() then
        if panel then panel:Hide() end
        return
    end
    local state, reminders = Check()
    lastState = state
    UpdatePanel(reminders)
    TAT.UpdateWindow()
end

---------------------------------------------------------------------------
-- Consumables tab: general options, then a section per kind
---------------------------------------------------------------------------
local PAGE_W = UI.PAGE_W
local checks, steppers, statusLines = {}, {}, {}

local function Check_(page, def, x, y)
    local cb = UI.Check(page, def, x, y)
    checks[#checks + 1] = cb
    return cb
end

local function Setter(tbl, key) return function(v) tbl()[key] = v; Refresh() end end

local function BuildTab(page)
    local y = UI.Header(page, "Reminders", -10, PAGE_W)
    Check_(page, { label = "Only remind me in dungeons and raids",
        tooltip = "Reminders only show inside dungeons and raids. Reminders never show in combat.",
        get = function() return DB.onlyInstances end, set = function(v) DB.onlyInstances = v; Refresh() end }, 16, y)
    y = y - 24
    Check_(page, { label = "Show the reminder panel",
        tooltip = "A small panel lists what's missing or running out. Click it to open this tab; drag to move; drag its corner to resize.",
        get = function() return DB.showPanel end, set = function(v) DB.showPanel = v; Refresh() end }, 16, y)
    y = y - 30

    for _, k in ipairs(KINDS) do
        y = UI.Header(page, k.title, y, PAGE_W)
        local cfg = function() return DB[k.key] end
        if k.key == "food" then
            Check_(page, { label = "Remind me to eat",
                tooltip = "Reminds you when you don't have the Well Fed buff.",
                get = function() return DB.food.on end, set = Setter(cfg, "on") }, 16, y)
        else
            for i, slot in ipairs(SLOTS) do
                Check_(page, { label = SLOT_LABEL[slot],
                    tooltip = ("Remind me when my %s has no %s."):format(SLOT_LABEL[slot]:lower(), k.noun),
                    get = function() return DB[k.key][slot] end, set = Setter(cfg, slot) }, 16 + (i - 1) * 110, y)
            end
        end
        UI.Label(page, "Warn at", PAGE_W - 196, y - 3, UI.FONT_SMALL):SetTextColor(0.6, 0.6, 0.6)
        steppers[#steppers + 1] = UI.Stepper(page, PAGE_W - 12, y,
            function() return DB[k.key].warn end,
            function(v) DB[k.key].warn = v; Refresh() end,
            WARN_STEP, 1, WARN_MAX, function(v) return v .. " min" end)
        statusLines[k.key] = UI.Label(page, nil, 16, y - 24, UI.FONT_SMALL)
        statusLines[k.key]:SetWidth(PAGE_W - 32)
        y = y - 60
    end
end

local function StatusText(k)
    local s = lastState and lastState[k.key]
    if not s then return "" end
    local function One(e)
        if e == nil then return "|cff999999no weapon|r" end
        if e == false then return "|cff999999none|r" end
        return ("%s, %s"):format(e.name, Minutes(e.left))
    end
    if k.key == "food" then return "Now: " .. One(s.on) end
    return ("Main hand: %s     Off hand: %s"):format(One(s.mh), One(s.oh))
end

local function UpdateTab()
    if not DB then return end
    if not lastState and not InCombatLockdown() then lastState = Check() end
    for _, cb in ipairs(checks) do cb:Refresh() end
    for _, st in ipairs(steppers) do st:Refresh() end
    for _, k in ipairs(KINDS) do statusLines[k.key]:SetText(StatusText(k)) end
end

---------------------------------------------------------------------------
-- Events and registration
---------------------------------------------------------------------------
local queued = false
local function Soon()
    if queued then return end
    queued = true
    C_Timer.After(0.5, function() queued = false; Refresh() end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        self:UnregisterEvent("ADDON_LOADED")
        ThickAsThieves_ConsumablesDB = ThickAsThieves_ConsumablesDB or {}
        DB = TAT.SetupDB(ThickAsThieves_ConsumablesDB, 1, nil, DEFAULTS)
        CreatePanel()
        for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED",
            "PLAYER_REGEN_DISABLED", "UNIT_INVENTORY_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "UNIT_AURA" }) do
            pcall(self.RegisterEvent, self, e)
        end
        C_Timer.NewTicker(20, Refresh)            -- times count down
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        if panel then panel:Hide() end
        return
    end
    if (event == "UNIT_AURA" or event == "UNIT_INVENTORY_CHANGED") and arg1 ~= "player" then return end
    Soon()
end)

local function RunCommand(msg)
    msg = strtrim((msg or ""):lower())
    if msg == "" then
        TAT.OpenWindow("consumables")
    elseif msg == "check" then
        local _, reminders = Check()
        if #reminders == 0 then
            TAT.Msg("Nothing missing or running out.", MODULE)
        else
            for _, r in ipairs(reminders) do TAT.Msg(r.text .. ".", MODULE) end
        end
    end
end

TAT.RegisterModule("consumables", {
    title = MODULE,
    order = 25,
    icon = "Interface\\Icons\\Spell_Misc_Food",
    description = "Reminders for poisons, sharpening stones and weightstones, weapon oils and food.",
    tabs = {
        { key = "consumables", title = MODULE, build = BuildTab, update = UpdateTab },
    },
    commands = {
        { word = "consumables", usage = "/tat consumables", help = "Open the Consumables tab",
          run = function() RunCommand("") end },
        { word = "consumables check", usage = "/tat consumables check", help = "List what's missing or running out in chat",
          run = function() RunCommand("check") end },
    },
})
