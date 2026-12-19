-- Thick as Thieves: Consumables module
-- Reminds you, out of combat, when a consumable you use is missing or about to
-- run out: poisons, weapon enhancements (a sharpening stone, weightstone or
-- oil: a weapon holds one at a time), and food.
-- Each kind has its own settings. A small reminder panel lists what's needed.

local ADDON  = ...
local TAT    = ThickAsThieves
local UI     = TAT.UI
local MODULE = "Consumables"
local issecret = TAT.issecret
local isRogue = select(2, UnitClass("player")) == "ROGUE"      -- poisons are for rogues
local DB                                          -- ThickAsThieves_ConsumablesDB (per character)

local SLOTS      = { "mh", "oh" }
local SLOT_ID    = { mh = 16, oh = 17 }
local SLOT_LABEL = { mh = "Main Hand", oh = "Off Hand" }
local SLOT_SHORT = { mh = "MH", oh = "OH" }

-- The kinds of consumable, in display order. Weapon kinds are read from the
-- weapon's tooltip (the green "<name> (<time>)" line a temporary enchant adds),
-- matched by these words; food is the Well Fed buff.
local KINDS = {
    { key = "poison", title = "Poisons",                     noun = "poison", short = "Poison",
      icon = "Interface\\Icons\\Ability_Poisons",            words = { "poison" } },
    -- stones and oils don't stack on one weapon, so they're one kind
    { key = "enhance", title = "Weapon Enhancements",        noun = "stone or oil", short = "Enhancement",
      icon = "Interface\\Icons\\INV_Stone_SharpeningStone_01",
      words = { "sharpen", "weighted", "weightstone", " oil" } },
    { key = "food",   title = "Food",                        noun = "food buff", short = "Food",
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
    enhance = { mh = false, oh = false, warn = 5 },
    food   = { on = true, warn = 5 },
}
local WARN_STEP, WARN_MAX = 1, 30

local DB_VERSION = 2
local MIGRATIONS = {
    -- 2: stones and oils become one kind, Weapon Enhancements: a hand is
    -- watched if either was, and it warns at the earlier of the two
    [2] = function(db)
        local stone, oil = db.stone, db.oil
        if stone or oil then
            stone, oil = stone or {}, oil or {}
            db.enhance = {
                mh = (stone.mh or oil.mh) and true or false,
                oh = (stone.oh or oil.oh) and true or false,
                warn = math.max(stone.warn or 5, oil.warn or 5),
            }
        end
        db.stone, db.oil = nil, nil
    end,
}

---------------------------------------------------------------------------
-- Reading what you have
---------------------------------------------------------------------------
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
-- Also returns whether the slot holds a weapon, and whether its tooltip could
-- be read (it can't while item data is still loading).
local function WeaponEnchants(slot)
    local found = {}
    if not HasWeapon(slot) then return found, false, true end
    local list = TAT.WeaponEnchants(SLOT_ID[slot])
    for _, e in ipairs(list or {}) do
        local kind = KindOf(e.name)
        if kind then found[kind] = e end
    end
    return found, true, list ~= nil
end

-- The Well Fed buff: seconds left, or nil when you don't have it. The second
-- return is true when some buff was hidden by the game, so a missing Well Fed
-- can't be told apart from a hidden one.
local FOOD_ICON = 136000                          -- Spell_Misc_Food
local function FoodLeft()
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
    local hidden = false
    for i = 1, 40 do
        local aura = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
        if not aura then break end
        local name, icon = aura.name, aura.icon
        if issecret(name) or issecret(icon) then
            hidden = true
        elseif name == "Well Fed" or icon == FOOD_ICON then
            local exp = aura.expirationTime
            if issecret(exp) or not exp or exp == 0 then return math.huge end
            return exp - GetTime()
        end
    end
    return nil, hidden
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

local MISSING_C, LOW_C = "|cffd9534f", "|cffe0a040"

-- Current state of everything, and the reminders that are due, one per kind:
-- state[kind][slot] = { name, left } or false (none) or nil (no weapon);
-- reminders = { { kind, status, missing, chat } }. status is the short text for
-- the panel ("Missing", "MH missing", "OH 4 min", "MH missing · OH 4 min");
-- missing is true when anything is missing (red) rather than only low (orange).
local function Check()
    local state, reminders = {}, {}
    local weapons = {}
    for _, slot in ipairs(SLOTS) do
        local found, has, known = WeaponEnchants(slot)
        weapons[slot] = { found = found, has = has, known = known }
    end
    for _, k in ipairs(KINDS) do
        local cfg = DB[k.key]
        state[k.key] = {}
        if k.key == "poison" and not isRogue then
            -- other classes can't use poisons: never remind
        elseif k.key == "food" then
            local left, hidden = FoodLeft()
            state.food.on = left and { name = "Well Fed", left = left } or false
            -- buffs hidden by the game: don't call the food missing when it may not be
            if cfg.on and not left and not hidden then
                reminders[#reminders + 1] = { kind = k, missing = true,
                    status = MISSING_C .. "Missing|r", chat = "No food buff" }
            elseif cfg.on and left and left < cfg.warn * 60 then
                reminders[#reminders + 1] = { kind = k,
                    status = LOW_C .. Minutes(left) .. "|r", chat = ("Food buff: %s left"):format(Minutes(left)) }
            end
        else
            local parts, chat, missing, all = {}, {}, false, true
            for _, slot in ipairs(SLOTS) do
                local w = weapons[slot]
                local e = w.found[k.key]
                state[k.key][slot] = w.has and (e or false) or nil
                if cfg[slot] and w.has and w.known then
                    if not e then
                        missing = true
                        parts[#parts + 1] = MISSING_C .. SLOT_SHORT[slot] .. " missing|r"
                        chat[#chat + 1] = ("%s: none"):format(SLOT_LABEL[slot])
                    elseif e.left < cfg.warn * 60 then
                        all = false
                        parts[#parts + 1] = LOW_C .. SLOT_SHORT[slot] .. " " .. Minutes(e.left) .. "|r"
                        chat[#chat + 1] = ("%s: %s left"):format(SLOT_LABEL[slot], Minutes(e.left))
                    end
                end
            end
            if #parts > 0 then
                local status = table.concat(parts, "  |cff999999·|r  ")
                -- every watched hand missing: just "Missing"
                local watched = (cfg.mh and weapons.mh.has and weapons.mh.known and 1 or 0)
                    + (cfg.oh and weapons.oh.has and weapons.oh.known and 1 or 0)
                if missing and all and #parts == watched then status = MISSING_C .. "Missing|r" end
                reminders[#reminders + 1] = { kind = k, missing = missing, status = status,
                    chat = ("%s: %s"):format(k.short, table.concat(chat, ", ")) }
            end
        end
    end
    return state, reminders
end

---------------------------------------------------------------------------
-- Reminder panel: one row per reminder, icon and text. Out of combat only.
---------------------------------------------------------------------------
local panel, rows = nil, {}
local MAX_ROWS = #KINDS
local ROW_H, PAD = 20, 10

local function CreatePanel()
    panel = UI.Panel("ThickAsThievesConsumablesPanel", UIParent, DB.panelPos)
    panel:SetFrameStrata("MEDIUM")
    for i = 1, MAX_ROWS do
        local y = -PAD - 2 - (i - 1) * ROW_H
        local icon = UI.Icon(panel, 14)
        icon.holder:SetPoint("TOPLEFT", PAD, y)
        local label = panel:CreateFontString(nil, "ARTWORK", UI.FONT_SMALL)
        label:SetPoint("LEFT", icon.holder, "RIGHT", 6, 0)
        local status = panel:CreateFontString(nil, "ARTWORK", UI.FONT_SMALL)
        status:SetPoint("RIGHT", panel, "TOPRIGHT", -PAD - 4, y - 8)
        status:SetJustifyH("RIGHT")
        rows[i] = { icon = icon, label = label, status = status }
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
    local labelW, statusW = 0, 0
    for i = 1, MAX_ROWS do
        local row, r = rows[i], reminders[i]
        row.icon.holder:SetShown(r ~= nil)
        row.label:SetShown(r ~= nil)
        row.status:SetShown(r ~= nil)
        if r then
            row.icon:SetTexture(r.kind.icon)
            row.label:SetText(r.kind.short)
            row.status:SetText(r.status)
            labelW = math.max(labelW, row.label:GetStringWidth())
            statusW = math.max(statusW, row.status:GetStringWidth())
        end
    end
    -- icon, label, a gap, then the status right-aligned; room for the cut corner
    panel:SetSize(PAD + 20 + labelW + 18 + statusW + PAD + 8, PAD * 2 + #reminders * ROW_H - 4)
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
    Check_(page, { label = "Only Remind Me in Dungeons and Raids",
        tooltip = "Reminders only show inside dungeons and raids. Reminders never show in combat.",
        get = function() return DB.onlyInstances end, set = function(v) DB.onlyInstances = v; Refresh() end }, 16, y)
    y = y - 24
    Check_(page, { label = "Show the Reminder Panel",
        tooltip = "A small panel lists what's missing or running out. Click it to open this tab; drag to move; drag its corner to resize.",
        get = function() return DB.showPanel end, set = function(v) DB.showPanel = v; Refresh() end }, 16, y)
    y = y - 33

    for _, k in ipairs(KINDS) do
        y = UI.Header(page, k.title, y, PAGE_W, k.icon)
        local cfg = function() return DB[k.key] end
        if k.key == "food" then
            Check_(page, { label = "Remind Me to Eat",
                tooltip = "Reminds you when you don't have the Well Fed buff.",
                get = function() return DB.food.on end, set = Setter(cfg, "on") }, 16, y)
        else
            for i, slot in ipairs(SLOTS) do
                Check_(page, { label = SLOT_LABEL[slot],
                    tooltip = ("Remind me when my %s has no %s."):format(SLOT_LABEL[slot]:lower(), k.noun),
                    get = function() return DB[k.key][slot] end, set = Setter(cfg, slot) }, 16 + (i - 1) * 110, y)
            end
        end
        UI.Label(page, "Warn At", PAGE_W - 196, y - 3, UI.FONT_SMALL):SetTextColor(0.61, 0.56, 0.45)
        steppers[#steppers + 1] = UI.Stepper(page, PAGE_W - 12, y,
            function() return DB[k.key].warn end,
            function(v) DB[k.key].warn = v; Refresh() end,
            WARN_STEP, 1, WARN_MAX, function(v) return v .. " min" end)
        statusLines[k.key] = UI.Label(page, nil, 16, y - 24, UI.FONT_SMALL)
        statusLines[k.key]:SetWidth(PAGE_W - 32)
        y = y - 48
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
        DB = TAT.SetupDB(ThickAsThieves_ConsumablesDB, DB_VERSION, MIGRATIONS, DEFAULTS)
        CreatePanel()
        for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED",
            "PLAYER_REGEN_DISABLED", "PLAYER_EQUIPMENT_CHANGED" }) do
            pcall(self.RegisterEvent, self, e)
        end
        -- only your own buffs and weapons (not every unit in a group)
        pcall(self.RegisterUnitEvent, self, "UNIT_AURA", "player")
        pcall(self.RegisterUnitEvent, self, "UNIT_INVENTORY_CHANGED", "player")
        C_Timer.NewTicker(20, Refresh)            -- times count down
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        if panel then panel:Hide() end
        return
    end
    if event == "UNIT_AURA" and InCombatLockdown() then return end   -- reminders wait for combat to end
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
            for _, r in ipairs(reminders) do TAT.Msg(r.chat .. ".", MODULE) end
        end
    end
end

-- The suite's Status tab: food, and the weapon enhancement on each weapon.
local function ShortLeft(sec)
    if sec == math.huge then return "On" end
    if sec >= 3600 then return ("%dh %02dm"):format(sec / 3600, (sec % 3600) / 60) end
    return math.max(1, math.floor(sec / 60 + 0.5)) .. "m"
end

local function StatusCard()
    if not DB then return nil end
    -- the last reading (taken on every change, and every 20 seconds) rather
    -- than reading tooltips again on each refresh of the window
    local state = lastState or (not InCombatLockdown() and Check())
    if not state then return nil end
    local rows = {}
    local food = state.food and state.food.on
    if DB.food.on or food then
        rows[#rows + 1] = { icon = BY_KEY.food.icon, label = "Food", detail = food and food.name or nil,
            value = food and ((food.left < DB.food.warn * 60 and LOW_C or "") .. ShortLeft(food.left)
                .. (food.left < DB.food.warn * 60 and "|r" or "")) or (MISSING_C .. "None|r") }
    end
    for _, slot in ipairs(SLOTS) do
        local found = state.enhance[slot]                -- nil: no weapon; false: none on it
        if found then
            local low = found.left < DB.enhance.warn * 60
            rows[#rows + 1] = { icon = BY_KEY.enhance.icon, label = SLOT_LABEL[slot], detail = found.name,
                value = (low and LOW_C or "") .. ShortLeft(found.left) .. (low and "|r" or "") }
        elseif found == false and DB.enhance[slot] then
            rows[#rows + 1] = { icon = BY_KEY.enhance.icon, dim = true,
                label = SLOT_LABEL[slot], value = MISSING_C .. "None|r" }
        end
    end
    if #rows == 0 then return nil end
    return { title = MODULE, order = 20, rows = rows }
end

TAT.RegisterModule("consumables", {
    status = StatusCard,
    title = MODULE,
    order = 25,
    icon = "Interface\\Icons\\Spell_Misc_Food",
    description = "Reminders for poisons, weapon enhancements (stones and oils) and food.",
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
