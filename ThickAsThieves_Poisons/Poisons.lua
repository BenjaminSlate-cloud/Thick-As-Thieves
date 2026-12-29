-- Thick as Thieves: Poisons module
-- One action bar macro (PoisonMgr): each press puts the next poison on the
-- weapon that needs it (or refreshes the one with least time left). If that
-- poison isn't in your bags, the press opens Poisons and the next press crafts
-- one. Event-driven, no always-on OnUpdate.

local ADDON  = ...
local TAT    = ThickAsThieves
local UI     = TAT.UI
local MODULE = "Poisons"
local issecret = TAT.issecret
local isRogue = false

local SLOTS      = { "mh", "oh" }
local SLOT_ID    = { mh = 16, oh = 17 }
local SLOT_LABEL = { mh = "Main Hand", oh = "Off Hand" }
local POISONS_SPELL = 2842          -- the Poisons tradeskill
local PENDING_TIME  = 5             -- seconds a slot is skipped after a click applies to it
local DEFAULT_ICON  = "Interface\\Icons\\Ability_Poisons"

local DEFAULTS = {
    mh = 8927,          -- Instant Poison V
    oh = 8985,          -- Deadly Poison IV
    autoClose = true,   -- close the Poisons window after crafting
    restock = true,     -- buy Vanish and Blind reagents at vendors (only without Reagent Economy)
    reagents = { [5140] = 10, [5530] = 10 },   -- item ID -> how many to keep in bags
    poisonStock = true, -- buy reagents for your chosen poisons (only without Reagent Economy)
    poisonTarget = {},  -- poison item ID -> how many to be able to have; default a full stack
    recipes = {},       -- poison item ID -> { made = n, reagents = { [itemID] = count } }, read from Poisons
    ignoreTalent = false, -- debug: restock even with Reagent Economy (/tat restock force)
}

---------------------------------------------------------------------------
-- Poison data (Classic item IDs; rank I has no numeral in its name)
---------------------------------------------------------------------------
local ROMAN = { "", " II", " III", " IV", " V", " VI" }
local FAMILIES = {
    { "Instant Poison",      { 6947, 6949, 6950, 8926, 8927, 8928 } },
    { "Deadly Poison",       { 2892, 2893, 8984, 8985, 20844 } },
    { "Crippling Poison",    { 3775, 3776 } },
    { "Mind-numbing Poison", { 5237, 6951, 9186 } },
    { "Wound Poison",        { 10918, 10920, 10921, 10922 } },
}
local POISONS = {}      -- ordered list { id = , name = (English) }
local BY_ID = {}
for _, fam in ipairs(FAMILIES) do
    for rank, id in ipairs(fam[2]) do
        local p = { id = id, name = fam[1] .. ROMAN[rank] }
        POISONS[#POISONS + 1] = p
        BY_ID[id] = p
    end
end

---------------------------------------------------------------------------
-- API wrappers (work on both the old and the C_ namespaced calls)
---------------------------------------------------------------------------
local DB
local GetTime, InCombatLockdown = GetTime, InCombatLockdown

local function Print(text) TAT.Msg(text, MODULE) end
local function Debug(...) TAT.Debug(MODULE, ...) end

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return GetSpellInfo and (GetSpellInfo(id))
end
local POISONS_NAME = SpellName(POISONS_SPELL) or "Poisons"

local function ItemInfo(id)
    if C_Item and C_Item.GetItemInfo then return C_Item.GetItemInfo(id) end
    return GetItemInfo(id)
end

local function ItemName(id)
    if not id then return "None" end
    local name = ItemInfo(id)
    if name then return name end
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    return BY_ID[id] and BY_ID[id].name or ("Item " .. id)
end

local function ItemIcon(id)
    if not id then return DEFAULT_ICON end
    local icon
    if C_Item and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(id)
    elseif GetItemIcon then icon = GetItemIcon(id) end
    return icon or DEFAULT_ICON
end

local function ItemCount(id)
    if not id then return 0 end
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id) or 0 end
    return GetItemCount(id) or 0
end

local function IsWeapon(itemID)
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not getInstant then return true end
    local _, _, _, _, _, classID = getInstant(itemID)
    return classID == nil or classID == 2            -- 2 = Weapon
end

---------------------------------------------------------------------------
-- Weapon state
---------------------------------------------------------------------------
local pending = { mh = 0, oh = 0 }   -- slot -> time until which it's skipped
local pendingLeft = { mh = 0, oh = 0 } -- seconds left on the slot when we clicked

-- equipped, has poison, seconds left. Only a poison counts: a sharpening
-- stone, weightstone or oil is also a temporary enchant, so the weapon's
-- tooltip is read to tell them apart. When the tooltip can't be read (in
-- combat), the game's enchant info is used as before.
local function SlotState(key)
    local item = GetInventoryItemID("player", SLOT_ID[key])
    if not item or not IsWeapon(item) then return false, false, 0 end
    local hasMH, mhExp, _, _, hasOH, ohExp = GetWeaponEnchantInfo()
    local hasAny, exact = hasMH, mhExp
    if key == "oh" then hasAny, exact = hasOH, ohExp end
    -- where the game hides its enchant info, it can't be tested or used in
    -- arithmetic (that errors): drop it and go by the tooltip alone
    if issecret(hasAny) then hasAny = nil end
    if issecret(exact) then exact = nil end
    local enchants = TAT.WeaponEnchants(SLOT_ID[key])
    -- tooltip unreadable, or the game reports an enchant the tooltip doesn't
    -- show yet: trust the game rather than re-applying over a poison
    if not enchants or (#enchants == 0 and hasAny) then
        return true, hasAny and true or false, (exact or 0) / 1000
    end
    for _, e in ipairs(enchants) do
        if e.name:lower():find("poison", 1, true) then
            -- the game's timer is exact; use it when the poison is the only enchant
            local left = (#enchants == 1 and exact) and exact / 1000 or e.left
            return true, true, left
        end
    end
    return true, false, 0
end

local function NeedsPoison(key)
    if not DB[key] then return false end
    local equipped, has, left = SlotState(key)
    if not equipped then return false end
    if pending[key] > GetTime() then return false end
    return not has
end

local function FormatLeft(sec)
    if sec >= 60 then return math.floor(sec / 60) .. " min" end
    return math.floor(sec) .. " sec"
end

---------------------------------------------------------------------------
-- Tradeskill (Poisons window)
---------------------------------------------------------------------------
local tradeOpen = false
local problem                       -- last reason a craft click couldn't craft (shown in tooltip)
local craft = { left = 0, name = nil, weOpened = false }

local TS = C_TradeSkillUI
local legacyTS = GetNumTradeSkills and GetTradeSkillInfo and DoTradeSkill and true

local function TradeLine()
    if GetTradeSkillLine then return GetTradeSkillLine() end
    if TS and TS.GetBaseProfessionInfo then
        local info = TS.GetBaseProfessionInfo()
        return info and info.professionName
    end
end

local function PoisonsOpen()
    if not tradeOpen then return false end
    local line = TradeLine()
    return line == nil or line == POISONS_NAME
end

-- recipe handle and number craftable for the recipe that makes itemID
local function FindRecipe(itemID)
    local name = ItemName(itemID)
    if legacyTS then
        if ExpandTradeSkillSubClass then ExpandTradeSkillSubClass(0) end
        for i = 1, GetNumTradeSkills() do
            local rName, kind, avail = GetTradeSkillInfo(i)
            if kind ~= "header" then
                local link = GetTradeSkillItemLink and GetTradeSkillItemLink(i)
                local made = link and tonumber(link:match("item:(%d+)"))
                if made == itemID or rName == name then return i, avail or 0 end
            end
        end
    elseif TS and TS.GetAllRecipeIDs then
        for _, rid in ipairs(TS.GetAllRecipeIDs() or {}) do
            local info = TS.GetRecipeInfo(rid)
            if info and info.name == name then return rid, info.numAvailable or 0 end
        end
    end
    Debug("Recipe not found. Classic crafting API: " .. (legacyTS and "yes" or "no") ..
        ", C_TradeSkillUI: " .. (TS and "yes" or "no") .. ".")
end

local function ReportMissingReagents(index, itemID)
    local missing = {}
    if legacyTS and GetTradeSkillNumReagents then
        for r = 1, (GetTradeSkillNumReagents(index) or 0) do
            local rName, _, need, have = GetTradeSkillReagentInfo(index, r)
            if rName and need and (have or 0) < need then
                missing[#missing + 1] = string.format("%s (%d/%d)", rName, have or 0, need)
            end
        end
    end
    problem = "Not enough reagents for " .. ItemName(itemID) .. ": " ..
        (#missing > 0 and (table.concat(missing, ", ") .. ".") or "check the Poisons window.")
    Debug(problem)
end

-- Read every poison recipe's reagents from the open Poisons window and save
-- them, so restocking uses the game's real recipes.
local function LearnRecipes()
    if not PoisonsOpen() then return end
    local learned = 0
    if legacyTS and GetTradeSkillNumReagents and GetTradeSkillReagentItemLink then
        for i = 1, GetNumTradeSkills() do
            local _, kind = GetTradeSkillInfo(i)
            local link = kind ~= "header" and GetTradeSkillItemLink and GetTradeSkillItemLink(i)
            local made = link and tonumber(link:match("item:(%d+)"))
            if made and BY_ID[made] then
                local rec = { made = math.max((GetTradeSkillNumMade and GetTradeSkillNumMade(i)) or 1, 1), reagents = {} }
                for r = 1, (GetTradeSkillNumReagents(i) or 0) do
                    local _, _, count = GetTradeSkillReagentInfo(i, r)
                    local rlink = GetTradeSkillReagentItemLink(i, r)
                    local rid = rlink and tonumber(rlink:match("item:(%d+)"))
                    if rid and count then rec.reagents[rid] = count end
                end
                if next(rec.reagents) then DB.recipes[made] = rec; learned = learned + 1 end
            end
        end
    elseif TS and TS.GetAllRecipeIDs and TS.GetRecipeSchematic then
        for _, rid in ipairs(TS.GetAllRecipeIDs() or {}) do
            local ok, sch = pcall(TS.GetRecipeSchematic, rid, false)
            local made = ok and sch and sch.outputItemID
            if made and BY_ID[made] then
                local rec = { made = math.max(sch.quantityMin or 1, 1), reagents = {} }
                for _, slot in ipairs(sch.reagentSlotSchematics or {}) do
                    local first = slot.reagents and slot.reagents[1]
                    if first and first.itemID and slot.quantityRequired then
                        rec.reagents[first.itemID] = slot.quantityRequired
                    end
                end
                if next(rec.reagents) then DB.recipes[made] = rec; learned = learned + 1 end
            end
        end
    end
    if learned > 0 then Debug("Read " .. learned .. " poison recipes from " .. POISONS_NAME .. ".") end
end

local function CraftPoison(itemID)
    local index, avail = FindRecipe(itemID)
    if not index then
        problem = "Couldn't find " .. ItemName(itemID) .. " in Poisons. You may not know it yet, " ..
            "or a search or filter in the Poisons window is hiding it."
        Debug(problem)
        return
    end
    if avail < 1 then ReportMissingReagents(index, itemID) return end
    local n = 1                                  -- one per click
    craft.left, craft.name = n, ItemName(itemID)
    problem = nil
    Debug("Crafting " .. craft.name .. " (" .. (legacyTS and "DoTradeSkill" or "C_TradeSkillUI.CraftRecipe") ..
        ", recipe " .. index .. ").")
    if legacyTS then DoTradeSkill(index, n) else TS.CraftRecipe(index, n) end
end

---------------------------------------------------------------------------
-- Deciding the next click
---------------------------------------------------------------------------
-- { kind = "apply"|"open"|"craft"|"none", key = slot, id = itemID }
local function NextAction()
    local key
    for _, k in ipairs(SLOTS) do       -- a weapon with no poison comes first (crafts if needed)
        if NeedsPoison(k) then key = k break end
    end
    if not key then                    -- both poisoned: refresh the one with least time left,
        local best                     -- as long as its poison is in your bags
        for _, k in ipairs(SLOTS) do
            local equipped, _, left = SlotState(k)
            if DB[k] and equipped and pending[k] <= GetTime() and ItemCount(DB[k]) > 0
                and (not best or left < best) then
                key, best = k, left
            end
        end
    end
    if not key then return { kind = "none" } end
    local id = DB[key]
    -- any temporary enchant (a poison, or a stone or oil) makes the game ask to replace it
    local hasMH, _, _, _, hasOH = GetWeaponEnchantInfo()
    local has = hasMH
    if key == "oh" then has = hasOH end
    -- where the game hides its enchant info, it can't be truth-tested (that
    -- errors): show the hint anyway, since it only says what to do if asked
    local replace = issecret(has) or (has and true or false)
    if ItemCount(id) > 0 then return { kind = "apply", key = key, id = id, replace = replace } end
    if PoisonsOpen() then return { kind = "craft", key = key, id = id } end
    return { kind = "open", key = key, id = id }
end

---------------------------------------------------------------------------
-- The action bar macro
-- The addon rewrites the PoisonMgr macro's text (out of combat) so the macro
-- always does the next step: /use the poison on a weapon, /cast Poisons, or
-- craft one.  Every version ends with /run PoisonManager.Run() for bookkeeping.
---------------------------------------------------------------------------
local current                        -- what the macro does next (from NextAction)
local OpenPicker, PickupPoisonMacro, RefreshTab     -- defined further down
local ImportLegacy, RetireLegacy                    -- one-time import; defined further down
local MACRO_NAME = "PoisonMgr"

local function MacroBody(a)
    local run = "/run PoisonManager.Run()"
    if a.kind == "apply" then
        return "/use item:" .. a.id .. "\n/use " .. SLOT_ID[a.key] .. "\n" .. run
    elseif a.kind == "open" then
        return "/cast " .. POISONS_NAME .. "\n" .. run
    end
    return run
end

local function SyncMacro()
    if InCombatLockdown() or not current or not GetMacroIndexByName then return end
    local index = GetMacroIndexByName(MACRO_NAME)
    if not index or index == 0 then return end
    local body = MacroBody(current)
    if GetMacroBody and GetMacroBody(index) == body then return end
    local _, icon = GetMacroInfo(index)
    EditMacro(index, MACRO_NAME, icon, body)
    Debug("Macro updated: " .. (body:gsub("\n", " | ")))
end

-- Works out the next step and updates the macro.  Macros can't be changed in
-- combat, so in combat the macro keeps the step it had when combat started.
local function Recompute()
    if not DB or InCombatLockdown() then return end
    current = NextAction()
    SyncMacro()
    if RefreshTab then RefreshTab() end
end

-- Runs at the end of the macro, after its /use or /cast lines.
local function AfterRun()
    local a = current
    if a.kind == "apply" then
        pending[a.key] = GetTime() + PENDING_TIME
        pendingLeft[a.key] = select(3, SlotState(a.key))
        Debug("Applying " .. ItemName(a.id) .. " to " .. SLOT_LABEL[a.key] .. ".")
    elseif a.kind == "open" then
        craft.weOpened = true
        Debug("No " .. ItemName(a.id) .. " in your bags. Opening " .. POISONS_NAME .. "; press again to craft.")
    elseif a.kind == "craft" and not InCombatLockdown() then
        CraftPoison(a.id)
    elseif a.kind == "none" then
        Debug("Nothing to do: both weapons are poisoned and there's no poison in your bags to refresh with.")
    end
    if C_Timer then C_Timer.After(0.2, function() Recompute() end) end
end

-- The macro calls PoisonManager.Run(); the name is kept so existing PoisonMgr
-- macros from the standalone addon keep working.
PoisonManager = { Run = function() if DB and current then AfterRun() end end }

local function NextText()
    local a = current or { kind = "none" }
    local t = {
        apply = a.id and ("Apply " .. ItemName(a.id) .. " to " .. SLOT_LABEL[a.key]),
        open  = a.id and ("Open " .. POISONS_NAME .. " to craft " .. ItemName(a.id) .. " (none in bags)"),
        craft = a.id and ("Craft " .. ItemName(a.id)),
        none  = "Nothing (no poison in your bags to refresh with)",
    }
    return t[a.kind] or "Nothing", a
end

local function ShowStatus(tt)
    tt:AddLine(MODULE, 1, 0.96, 0.41)
    for _, k in ipairs(SLOTS) do
        local equipped, has, left = SlotState(k)
        local status
        if not DB[k] then status = "|cff999999Not set|r"
        elseif not equipped then status = "|cff999999No weapon|r"
        elseif has then status = FormatLeft(left) .. " left"
        else status = "|cffd9534fNo poison|r" end
        tt:AddDoubleLine(SLOT_LABEL[k] .. ": " .. ItemName(DB[k]),
            status .. (DB[k] and ("  (" .. ItemCount(DB[k]) .. " in bags)") or ""), 1, 1, 1, 1, 1, 1)
    end
    local text, a = NextText()
    tt:AddLine("Next press: " .. text, 0.4, 0.87, 0.4, true)
    if problem and a.kind == "craft" then tt:AddLine(problem, 1, 0.3, 0.3, true) end
    if a.kind == "apply" and a.replace then
        tt:AddLine("If the game asks to replace the current enchant, click Yes.", 0.4, 0.8, 1, true)
    end
end

---------------------------------------------------------------------------
-- Poison picker and the action bar macro button
---------------------------------------------------------------------------
local picker

-- Creates (or updates) the per-character PoisonMgr macro and puts
-- it on the cursor so it can be dropped on an action bar.
function PickupPoisonMacro()
    if InCombatLockdown() then Print("Can't create the macro in combat. Try again after combat.") return end
    Recompute()
    local body = MacroBody(current or { kind = "none" })
    local index = GetMacroIndexByName(MACRO_NAME)
    if index and index > 0 then
        local _, icon = GetMacroInfo(index)
        EditMacro(index, MACRO_NAME, icon, body)
    else
        local ok, made = pcall(CreateMacro, MACRO_NAME, "Ability_Poisons", body, true)
        if not ok or not made then
            ok, made = pcall(CreateMacro, MACRO_NAME, "INV_MISC_QUESTIONMARK", body, true)
        end
        if not ok or not made then
            Print("Couldn't create the macro. Your character-specific macro slots may be full.")
            return
        end
        index = made
    end
    PickupMacro(index)
    Debug("The " .. MACRO_NAME .. " macro is on your cursor.")
end

local function SetPoison(key, id)
    DB[key] = id
    Recompute()
    TAT.UpdateWindow()
end

local ROW = 20
function OpenPicker(key, anchor)
    if not picker then
        picker = UI.SmallWindow("PoisonManagerPicker", 250, (#POISONS + 1) * ROW + 48, "Choose Poison")
        picker.rows = {}
        local function Row(i, id)
            local r = CreateFrame("Button", nil, picker)
            r:SetSize(226, ROW)
            r:SetPoint("TOPLEFT", 12, -36 - (i - 1) * ROW)
            local hl = UI.Fill(r, "HIGHLIGHT", UI.C.ground800)
            hl:SetAllPoints()
            r.icon = UI.Icon(r, 14)
            r.icon.holder:SetPoint("LEFT", 2, 0)
            r.text = r:CreateFontString(nil, "OVERLAY", UI.FONT_SMALL)
            r.text:SetPoint("LEFT", 24, 0)
            r.count = r:CreateFontString(nil, "OVERLAY", UI.FONT_SMALL)
            r.count:SetPoint("RIGHT", -4, 0)
            r.count:SetTextColor(0.61, 0.56, 0.45)
            r.id = id
            r:SetScript("OnClick", function(self)
                SetPoison(picker.key, self.id)
                picker:Hide()
            end)
            picker.rows[i] = r
        end
        Row(1, nil)
        for i, p in ipairs(POISONS) do Row(i + 1, p.id) end
    end
    picker.key = key
    for _, r in ipairs(picker.rows) do
        r.icon:SetTexture(r.id and ItemIcon(r.id) or nil)
        r.icon.holder:SetShown(r.id ~= nil)
        local selected = (r.id == DB[key]) and (TAT.Accent("> ")) or ""
        r.text:SetText(selected .. (r.id and ItemName(r.id) or "None"))
        r.count:SetText(r.id and ItemCount(r.id) > 0 and ItemCount(r.id) or "")
    end
    picker:ClearAllPoints()
    picker:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0)
    picker:Show()
end

local ARABIC = { ["1"] = "", ["2"] = " ii", ["3"] = " iii", ["4"] = " iv", ["5"] = " v", ["6"] = " vi" }

-- "deadly 4", "Deadly Poison IV", "instant poison v" -> item ID
local function MatchPoison(text)
    local q = strtrim(text):lower():gsub("%s+(%d)$", function(d) return ARABIC[d] or (" " .. d) end)
    q = q:gsub("%s+i$", "")                    -- "rank I" has no numeral
    local found
    for _, p in ipairs(POISONS) do
        local en, loc = p.name:lower(), ItemName(p.id):lower()
        if q == en or q == loc then return p.id end
    end
    -- "deadly iv" -> "deadly poison iv": match family start + same rank suffix
    for _, p in ipairs(POISONS) do
        local family, rank = p.name:lower():match("^(.-) poison(.*)$")
        local qFamily, qRank = q:match("^(%S+)(.*)$")
        qRank = (qRank or ""):gsub("^ poison", "")
        if family and qFamily and family:find(qFamily, 1, true) == 1 and qRank == rank then
            if found then return nil end      -- ambiguous
            found = p.id
        end
    end
    return found
end

local function PrintStatus()
    for _, k in ipairs(SLOTS) do
        local equipped, has, left = SlotState(k)
        local state
        if not DB[k] then state = "no poison chosen"
        elseif not equipped then state = "no weapon equipped"
        elseif has then state = FormatLeft(left) .. " left"
        else state = "no poison applied" end
        local bags = DB[k] and string.format(" (%d in bags)", ItemCount(DB[k])) or ""
        Print(string.format("%s: %s%s, %s.", SLOT_LABEL[k], ItemName(DB[k]), bags, state))
    end
end

---------------------------------------------------------------------------
-- Reagent restock: a Buy reagents button beside the vendor window (at vendors
-- that sell any of these) tops up the reagents your class abilities use
-- (Flash Powder for Vanish, Blinding Powder for Blind) and your poisons'
-- reagents to the amounts you set. Nothing is bought until you click it.
-- Only offered without the Reagent Economy legacy talent, which removes those
-- reagent costs. Buys only what the vendor sells and what you can afford.
---------------------------------------------------------------------------
local REAGENT_ECONOMY = 1225503
local REAGENTS = {
    { id = 5140, name = "Flash Powder",    use = "Vanish" },
    { id = 5530, name = "Blinding Powder", use = "Blind" },
}
local RESTOCK_STEP, RESTOCK_MAX = 5, 100

-- Classic recipes, used until the Poisons window has been opened once
-- (LearnRecipes then replaces them with the game's own).
local DECAY, PAIN, DEATHWEED, AGONY, DETERIORATION = 2928, 2930, 5173, 8923, 8924
local EMPTY, LEADED, CRYSTAL = 3371, 3372, 8925
local CLASSIC_RECIPES = {
    [6947]  = { [DECAY] = 1, [EMPTY] = 1 },                      -- Instant Poison
    [6949]  = { [DECAY] = 3, [LEADED] = 1 },                     -- Instant Poison II
    [6950]  = { [DECAY] = 4, [LEADED] = 1 },                     -- Instant Poison III
    [8926]  = { [DETERIORATION] = 2, [CRYSTAL] = 1 },            -- Instant Poison IV
    [8927]  = { [DETERIORATION] = 3, [CRYSTAL] = 1 },            -- Instant Poison V
    [8928]  = { [DETERIORATION] = 4, [CRYSTAL] = 1 },            -- Instant Poison VI
    [2892]  = { [DEATHWEED] = 5, [LEADED] = 1 },                 -- Deadly Poison
    [2893]  = { [DEATHWEED] = 7, [LEADED] = 1 },                 -- Deadly Poison II
    [8984]  = { [DEATHWEED] = 5, [CRYSTAL] = 1 },                -- Deadly Poison III
    [8985]  = { [DEATHWEED] = 7, [CRYSTAL] = 1 },                -- Deadly Poison IV
    [20844] = { [DEATHWEED] = 7, [CRYSTAL] = 1 },                -- Deadly Poison V
    [3775]  = { [PAIN] = 1, [EMPTY] = 1 },                       -- Crippling Poison
    [3776]  = { [PAIN] = 3, [LEADED] = 1 },                      -- Crippling Poison II
    [5237]  = { [DECAY] = 1, [PAIN] = 1, [EMPTY] = 1 },          -- Mind-numbing Poison
    [6951]  = { [DECAY] = 4, [PAIN] = 4, [LEADED] = 1 },         -- Mind-numbing Poison II
    [9186]  = { [DETERIORATION] = 2, [AGONY] = 2, [CRYSTAL] = 1 }, -- Mind-numbing Poison III
    [10918] = { [PAIN] = 1, [DEATHWEED] = 1, [LEADED] = 1 },     -- Wound Poison
    [10920] = { [PAIN] = 1, [DEATHWEED] = 2, [LEADED] = 1 },     -- Wound Poison II
    [10921] = { [AGONY] = 1, [DEATHWEED] = 2, [CRYSTAL] = 1 },   -- Wound Poison III
    [10922] = { [AGONY] = 2, [DEATHWEED] = 2, [CRYSTAL] = 1 },   -- Wound Poison IV
}

local VIALS = { [EMPTY] = true, [LEADED] = true, [CRYSTAL] = true }

local function IsVial(rid)
    if VIALS[rid] then return true end
    local name = ItemInfo(rid)
    return name and name:find("Vial") ~= nil
end

-- The recipe for a poison: read from the Poisons window, else Classic. Every
-- poison is bottled in a vial, so if the recipe lists none (the game may leave
-- it out), the Classic vial for that poison is added.
local function Recipe(id)
    local learned = DB.recipes[id]
    local classic = CLASSIC_RECIPES[id]
    if not learned then return classic and { made = 1, reagents = classic, source = "Classic" } end
    local reagents, hasVial = {}, false
    for rid, n in pairs(learned.reagents) do
        reagents[rid] = n
        if IsVial(rid) then hasVial = true end
    end
    if not hasVial and classic then
        for rid, n in pairs(classic) do
            if VIALS[rid] then reagents[rid] = n end
        end
    end
    return { made = learned.made, reagents = reagents, source = hasVial and "Poisons window" or "Poisons window, vial added" }
end

local function StackSize(id)
    local n = C_Item and C_Item.GetItemMaxStackSizeByID and C_Item.GetItemMaxStackSizeByID(id)
    if not n and GetItemInfo then n = select(8, GetItemInfo(id)) end
    return (n and n > 1) and n or 20
end

-- How many of a poison you want to be able to have: your setting, or a full stack.
local function PoisonTarget(id)
    return DB.poisonTarget[id] or StackSize(id)
end

-- The chosen poisons, each once (both weapons may use the same one).
local function ChosenPoisons()
    local list, seen = {}, {}
    for _, k in ipairs(SLOTS) do
        local id = DB[k]
        if id and not seen[id] then seen[id] = true; list[#list + 1] = id end
    end
    return list
end

-- Item ID -> how many to have in bags after restocking.
local function RestockWants()
    local wants = {}
    if DB.restock then
        for _, r in ipairs(REAGENTS) do wants[r.id] = DB.reagents[r.id] or 0 end
    end
    if DB.poisonStock then
        for _, id in ipairs(ChosenPoisons()) do
            local rec = Recipe(id)
            local crafts = rec and math.ceil(math.max(0, PoisonTarget(id) - ItemCount(id)) / rec.made) or 0
            if crafts > 0 then
                for rid, count in pairs(rec.reagents) do
                    wants[rid] = (wants[rid] or 0) + crafts * count
                end
            end
        end
    end
    return wants
end

local function HasReagentEconomy()
    if IsPlayerSpell and IsPlayerSpell(REAGENT_ECONOMY) then return true end
    if IsSpellKnown and IsSpellKnown(REAGENT_ECONOMY) then return true end
    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, REAGENT_ECONOMY)
        if ok and aura then return true end
    end
    return false
end

-- Restocking is skipped with Reagent Economy, unless the debug override is on.
local function RestockBlocked()
    return HasReagentEconomy() and not DB.ignoreTalent
end

local function MerchantItem(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local info = C_MerchantFrame.GetItemInfo(i)
        if info then return info.price or 0, info.stackCount or 1, info.numAvailable or -1, info.hasExtendedCost end
    end
    local _, _, price, stack, avail, _, ext = GetMerchantItemInfo(i)
    return price or 0, stack or 1, avail or -1, ext
end

-- Every item restocking could buy: Vanish and Blind reagents and every known
-- poison reagent. A vendor selling any of them gets the Buy reagents button.
local function RestockItems()
    local items = {}
    for _, r in ipairs(REAGENTS) do items[r.id] = true end
    for _, rec in pairs(CLASSIC_RECIPES) do for rid in pairs(rec) do items[rid] = true end end
    for _, rec in pairs(DB.recipes) do for rid in pairs(rec.reagents) do items[rid] = true end end
    return items
end

-- What this vendor would sell us now: list of { index, id, count, cost },
-- the total cost, and whether anything is short (gold or vendor stock).
local function PlanRestock()
    local wants = RestockWants()
    local plan, total, short = {}, 0, false
    for i = 1, GetMerchantNumItems() do
        local id = GetMerchantItemID(i)
        local want = id and wants[id]
        local missing = want and (want - ItemCount(id)) or 0
        if missing > 0 then
            local price, stack, avail, extended = MerchantItem(i)
            if not extended then
                -- the vendor sells in lots of `stack`; buy whole lots (rounding up)
                stack = math.max(stack, 1)
                local lots = math.ceil(missing / stack)
                if avail >= 0 then lots = math.min(lots, avail) end
                if price > 0 then lots = math.min(lots, math.floor((GetMoney() - total) / price)) end
                if lots * stack < missing then short = true end
                if lots > 0 then
                    plan[#plan + 1] = { index = i, id = id, count = lots * stack, lots = lots, stack = stack,
                                        cost = price * lots }
                    total = total + price * lots
                end
            end
        end
    end
    return plan, total, short
end

local function ListText(plan)
    local parts = {}
    for _, p in ipairs(plan) do parts[#parts + 1] = ("%d %s"):format(p.count, ItemName(p.id)) end
    if #parts <= 1 then return parts[1] or "" end
    return table.concat(parts, ", ", 1, #parts - 1) .. " and " .. parts[#parts]
end

local function Restock()
    if not isRogue or not (DB.restock or DB.poisonStock) or RestockBlocked() then return end
    local plan, total, short = PlanRestock()
    if #plan == 0 then
        Print(short and "Couldn't buy any reagents: not enough gold, or the vendor is out."
                     or "Nothing to buy. You have all the reagents you need.")
        return
    end
    for _, p in ipairs(plan) do
        if p.stack > 1 then
            for _ = 1, p.lots do BuyMerchantItem(p.index, 1) end          -- one lot per purchase
        else
            local left, max = p.count, math.max(GetMerchantItemMaxStack(p.index) or p.count, 1)
            while left > 0 do
                local n = math.min(left, max)
                BuyMerchantItem(p.index, n)
                left = left - n
            end
        end
    end
    Print(("Bought %s for %s."):format(ListText(plan), TAT.Money(total)))
    if short then Print("Couldn't buy all your reagents: not enough gold, or the vendor is out.") end
end

-- Buy reagents button (a poison icon) beside the vendor window, shown only at vendors that
-- sell something restocking could buy. Nothing is bought until you click it.
local buyButton
local function UpdateBuyButton()
    local frame = MerchantFrame
    if not frame then return end
    local show = isRogue and frame:IsShown() and (DB.restock or DB.poisonStock) and not RestockBlocked()
    if show then
        show = false
        local items = RestockItems()
        for i = 1, GetMerchantNumItems() do
            if items[GetMerchantItemID(i)] then show = true break end
        end
    end
    if not show then
        if buyButton then buyButton:Hide() end
        return
    end
    if not buyButton then
        buyButton = UI.IconButton(frame, DEFAULT_ICON, 34, function()
            Restock()
            C_Timer.After(0.5, UpdateBuyButton)
        end, function(tt)
            local plan, total, short = PlanRestock()
            tt:AddLine("Buy reagents")
            if #plan == 0 then
                tt:AddLine(short and "Not enough gold, or the vendor is out." or "You have all the reagents you need.", 1, 1, 1, true)
            else
                for _, p in ipairs(plan) do
                    tt:AddDoubleLine(("%d %s"):format(p.count, ItemName(p.id)), TAT.Money(p.cost), 1, 1, 1, 1, 1, 1)
                end
                tt:AddDoubleLine("Total", TAT.Money(total), 1, 0.96, 0.41, 1, 1, 1)
                if short then tt:AddLine("Not enough gold, or the vendor is out, for some of it.", 1, 0.67, 0, true) end
            end
            tt:AddLine("Amounts are set on the Poisons tab (/tat poisons).", 0.6, 0.6, 0.6, true)
        end)
        buyButton:SetPoint("TOPLEFT", frame, "TOPRIGHT", 6, -28)
    end
    buyButton:Show()
end

---------------------------------------------------------------------------
-- Poisons tab in the stats window
---------------------------------------------------------------------------
local PAGE_W = UI.PAGE_W
local slotRows, nextLine = {}, nil
local reagentNote, restockCheck, reagentRows = nil, nil, {}
local poisonCheck, poisonRows = nil, {}

local function BuildTab(page)
    local y = UI.Header(page, "Weapons", -10, PAGE_W)
    for _, k in ipairs(SLOTS) do
        local row = {}
        row.icon = UI.Icon(page, 30)
        row.icon.holder:SetPoint("TOPLEFT", 16, y + 2)
        row.slot = UI.Label(page, SLOT_LABEL[k], 56, y)
        row.name = UI.Label(page, nil, 56, y - 17, UI.FONT_SMALL)
        row.state = UI.Value(page, PAGE_W - 104, y)
        row.bags = UI.Value(page, PAGE_W - 104, y - 17, UI.FONT_SMALL)
        row.change = UI.Button(page, "Change", 80, function(self) OpenPicker(k, self) end)
        row.change:SetPoint("TOPRIGHT", page, "TOPLEFT", PAGE_W - 12, y + 2)
        slotRows[k] = row
        y = y - 46
    end
    y = UI.Header(page, "Next Press", y + 5, PAGE_W)
    nextLine = UI.Label(page, nil, 16, y)
    nextLine:SetWidth(PAGE_W - 32)
    y = UI.Header(page, "Action Bar Macro", y - 40, PAGE_W)
    local mb = UI.Button(page, "Get Action Bar Macro", 180, function() PickupPoisonMacro() end,
        "Puts the PoisonMgr macro on your cursor. Drop it on an action bar and bind a key to that slot.", true)
    mb:SetPoint("TOPLEFT", 16, y)

    -- Reagents: a restock checkbox and a target per reagent, or a note when
    -- Reagent Economy makes them unnecessary
    y = UI.Header(page, "Reagents", y - 34, PAGE_W)
    reagentNote = UI.Label(page, nil, 16, y, UI.FONT_SMALL)
    reagentNote:SetWidth(PAGE_W - 32)
    local h
    restockCheck, h = UI.Check(page, {
        label = "Restock Vanish and Blind Reagents at Vendors",
        tooltip = "At a vendor that sells them, the poison icon next to the vendor window buys Flash Powder and Blinding Powder up to the amounts below.",
        get = function() return DB.restock end,
        set = function(v) DB.restock = v; TAT.UpdateWindow() end,
    }, 16, y)
    y = y - h - 2
    for i, r in ipairs(REAGENTS) do
        local row = {}
        row.icon = UI.Icon(page, 18)
        row.icon.holder:SetPoint("TOPLEFT", 18, y + 1)
        row.name = UI.Label(page, nil, 46, y)
        row.count = UI.Value(page, PAGE_W - 118, y, UI.FONT_SMALL)
        local function Step(d)
            local v = math.max(0, math.min(RESTOCK_MAX, (DB.reagents[r.id] or 0) + d))
            DB.reagents[r.id] = v
            TAT.UpdateWindow()
        end
        row.minus = UI.Button(page, "-", 22, function() Step(-RESTOCK_STEP) end)
        row.minus:SetPoint("TOPRIGHT", page, "TOPLEFT", PAGE_W - 74, y + 3)
        row.target = UI.Value(page, PAGE_W - 40, y)
        row.plus = UI.Button(page, "+", 22, function() Step(RESTOCK_STEP) end)
        row.plus:SetPoint("TOPRIGHT", page, "TOPLEFT", PAGE_W - 12, y + 3)
        reagentRows[i] = row
        y = y - 26
    end

    poisonCheck, h = UI.Check(page, {
        label = "Buy Reagents for My Poisons at Vendors",
        tooltip = "The poison icon at vendors also buys what you need to craft each weapon's poison up to the amount below (a full stack unless you change it). "
            .. "Counts the poisons and reagents already in your bags.",
        get = function() return DB.poisonStock end,
        set = function(v) DB.poisonStock = v; TAT.UpdateWindow() end,
    }, 16, y - 4)
    y = y - h - 6
    for i = 1, #SLOTS do
        local row = {}
        row.icon = UI.Icon(page, 18)
        row.icon.holder:SetPoint("TOPLEFT", 18, y + 1)
        row.name = UI.Label(page, nil, 46, y)
        row.count = UI.Value(page, PAGE_W - 118, y, UI.FONT_SMALL)
        local function Step(d)
            local id = row.id
            if not id then return end
            local v = math.max(0, math.min(RESTOCK_MAX, PoisonTarget(id) + d))
            DB.poisonTarget[id] = (v == StackSize(id)) and nil or v
            TAT.UpdateWindow()
        end
        row.minus = UI.Button(page, "-", 22, function() Step(-RESTOCK_STEP) end)
        row.minus:SetPoint("TOPRIGHT", page, "TOPLEFT", PAGE_W - 74, y + 3)
        row.target = UI.Value(page, PAGE_W - 40, y)
        row.plus = UI.Button(page, "+", 22, function() Step(RESTOCK_STEP) end)
        row.plus:SetPoint("TOPRIGHT", page, "TOPLEFT", PAGE_W - 12, y + 3)
        poisonRows[i] = row
        y = y - 26
    end
end

local function Muted(v, on) return on and tostring(v) or ("|cff999999" .. v .. "|r") end

local function UpdateReagents()
    local talent = RestockBlocked()
    restockCheck:SetShown(not talent)
    for i, r in ipairs(REAGENTS) do
        local row = reagentRows[i]
        for _, part in ipairs({ row.icon.holder, row.name, row.count, row.minus, row.target, row.plus }) do
            part:SetShown(not talent)
        end
        if not talent then
            row.icon:SetTexture(ItemIcon(r.id))
            row.icon:SetDesaturated(not DB.restock)
            local name = ItemName(r.id)
            if name:match("^Item %d") then name = r.name end   -- item data still loading
            row.name:SetText(("%s |cff999999(%s)|r"):format(name, r.use))
            row.count:SetText(("%d in bags"):format(ItemCount(r.id)))
            row.target:SetText(Muted(DB.reagents[r.id] or 0, DB.restock))
        end
    end
    poisonCheck:SetShown(not talent)
    local chosen = ChosenPoisons()
    for i, row in ipairs(poisonRows) do
        local id = chosen[i]
        row.id = id
        local show = not talent and id ~= nil
        for _, part in ipairs({ row.icon.holder, row.name, row.count, row.minus, row.target, row.plus }) do
            part:SetShown(show)
        end
        if show then
            row.icon:SetTexture(ItemIcon(id))
            row.icon:SetDesaturated(not DB.poisonStock)
            local known = Recipe(id) and "" or "  |cffe0a040(recipe unknown)|r"
            row.name:SetText(ItemName(id) .. known)
            row.count:SetText(("%d in bags"):format(ItemCount(id)))
            row.target:SetText(Muted(PoisonTarget(id), DB.poisonStock))
        end
    end
    if talent then
        reagentNote:SetText("|cff999999You have Reagent Economy, so reagent restocking is off.|r")
        reagentNote:Show()
    else
        restockCheck:Refresh()
        poisonCheck:Refresh()
        reagentNote:Hide()
        local debug = DB.ignoreTalent and HasReagentEconomy()
        restockCheck.Text:SetText("Restock Vanish and Blind Reagents at Vendors"
            .. (debug and "  |cff88ccff(debug: ignoring Reagent Economy)|r" or ""))
    end
end

local function UpdateTab()
    if not DB then return end
    for _, k in ipairs(SLOTS) do
        local row = slotRows[k]
        local equipped, has, left = SlotState(k)
        row.icon:SetTexture(DB[k] and ItemIcon(DB[k]) or DEFAULT_ICON)
        row.icon:SetDesaturated(not DB[k])
        row.name:SetText(DB[k] and ItemName(DB[k]) or "|cff999999No poison chosen|r")
        local state
        if not DB[k] then state = UI.NONE
        elseif not equipped then state = "|cff999999No weapon|r"
        elseif has then state = "|cff8fcf6f" .. FormatLeft(left) .. " left|r"
        else state = "|cffd9534fNo poison|r" end
        row.state:SetText(state)
        row.bags:SetText(DB[k] and ("%d in bags"):format(ItemCount(DB[k])) or "")
    end
    local text, a = NextText()
    if not isRogue then text = "|cff999999Poisons are for rogues.|r" end
    nextLine:SetText(text .. ((isRogue and a.kind == "apply" and a.replace)
        and "\n|cff66ccffIf the game asks to replace the current enchant, click Yes.|r" or ""))
    UpdateReagents()
end

function RefreshTab() TAT.UpdateWindow() end

---------------------------------------------------------------------------
-- One-time import from the standalone Poison Manager addon (per character).
-- It must be enabled for this login so its data can be read; it's then
-- turned off for the next reload.
---------------------------------------------------------------------------
local LEGACY = "PoisonManager"
local importedNow = false

function ImportLegacy()
    if DB.version or DB.imported then return end
    local old = TAT.LegacyData("PoisonManagerDB")
    if not old then return end
    DB.mh, DB.oh, DB.autoClose = old.mh, old.oh, old.autoClose
    DB.imported = time()
    importedNow = true
end

function RetireLegacy()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(LEGACY)
    if not loaded then return end
    if _G.PoisonManagerMinimapButton then _G.PoisonManagerMinimapButton:Hide() end
    if C_AddOns.DisableAddOn then C_AddOns.DisableAddOn(LEGACY) end
    C_Timer.After(4, function()
        if importedNow then Print("Imported your poison choices from Poison Manager.") end
        Print("Poison Manager is now part of Thick as Thieves, so the old addon has been turned off. " ..
            "Type /reload to finish. Your PoisonMgr macro keeps working.")
    end)
end

---------------------------------------------------------------------------
-- Commands: /tat <command>, and /poison <command> for players used to the old addon
---------------------------------------------------------------------------
local function RunCommand(msg)
    if not DB then return end
    local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
    cmd = cmd:lower()
    if cmd == "" then
        TAT.OpenWindow("poisons")
    elseif cmd == "mh" or cmd == "oh" then
        if rest:lower() == "none" then SetPoison(cmd, nil) Print(SLOT_LABEL[cmd] .. " poison cleared.") return end
        local id = MatchPoison(rest)
        if id then
            SetPoison(cmd, id)
            Print(SLOT_LABEL[cmd] .. " poison set to " .. ItemName(id) .. ".")
        else
            Print("Didn't recognize \"" .. rest .. "\". Try something like \"instant 5\" or \"Deadly Poison IV\".")
        end
    elseif cmd == "status" then PrintStatus()
    elseif cmd == "macro" then PickupPoisonMacro()
    elseif cmd == "restock" and rest:lower() == "recipes" then
        -- debug: show the recipes restocking uses for your chosen poisons
        for _, k in ipairs(SLOTS) do
            local id = DB[k]
            local rec = id and Recipe(id)
            if not id then
                Print(SLOT_LABEL[k] .. ": no poison chosen.")
            elseif not rec then
                Print(("%s: %s, recipe unknown. Open Poisons once."):format(SLOT_LABEL[k], ItemName(id)))
            else
                local parts = {}
                for rid, n in pairs(rec.reagents) do parts[#parts + 1] = ("%d %s"):format(n, ItemName(rid)) end
                table.sort(parts)
                Print(("%s: %s makes %d from %s (%s)."):format(SLOT_LABEL[k], ItemName(id), rec.made,
                    table.concat(parts, ", "), rec.source))
            end
        end
    elseif cmd == "restock" and rest:lower() == "force" then
        -- debug: let restocking run even with Reagent Economy
        DB.ignoreTalent = not DB.ignoreTalent
        Print(("Debug: restocking now %s Reagent Economy. Reagent Economy is %s on this character.")
            :format(DB.ignoreTalent and "ignores" or "respects", HasReagentEconomy() and "detected" or "not detected"))
        TAT.UpdateWindow()
    elseif cmd == "restock" then
        if RestockBlocked() then
            Print("You have Reagent Economy, so reagent restocking is off. (/tat restock force overrides this for testing.)")
        else
            local on = not (DB.restock or DB.poisonStock)
            DB.restock, DB.poisonStock = on, on
            Print(on and "Reagent restocking on, for Vanish, Blind and your poisons. At a vendor that sells them, click the poison icon next to the vendor window."
                      or "Reagent restocking off.")
            TAT.UpdateWindow()
        end
    else
        Print("Unknown command. Type /tat help to see all commands.")
    end
end

SLASH_THICKASTHIEVESPOISON1 = "/poison"
SlashCmdList.THICKASTHIEVESPOISON = RunCommand

local function Cmd(word, usage, help)
    return { word = word, usage = usage, help = help,
             run = function(args) RunCommand(word .. (args ~= "" and (" " .. args) or "")) end }
end

---------------------------------------------------------------------------
-- The suite's Status tab: each weapon's poison, the next press, reagents
---------------------------------------------------------------------------
local GAIN, WARN, LOSS, MUTED = "|cff8fcf6f", "|cffe0a040", "|cffd9534f", "|cff9c8f74"
local LOW_LEFT = 10 * 60                          -- under 10 minutes left shows orange

local function ShortLeft(sec)
    if sec >= 3600 then return ("%dh %02dm"):format(sec / 3600, (sec % 3600) / 60) end
    if sec >= 60 then return math.floor(sec / 60) .. "m" end
    return math.floor(sec) .. "s"
end

local lastCard                   -- in combat the weapon details can be hidden: show the last reading
local function StatusCard()
    if not DB or not isRogue then return nil end
    if InCombatLockdown() then return lastCard end
    local rows = {}
    for _, k in ipairs(SLOTS) do
        local equipped, has, left = SlotState(k)
        local value
        if not DB[k] then value = UI.NONE
        elseif not equipped then value = MUTED .. "No Weapon|r"
        elseif has then value = (left < LOW_LEFT and WARN or GAIN) .. ShortLeft(left) .. "|r"
        else value = LOSS .. "None|r" end
        local sub = SLOT_LABEL[k]
        if DB[k] then
            local n = ItemCount(DB[k])
            local c = n == 0 and LOSS or (n < 5 and WARN or "")
            sub = ("%s  ·  %s%d in bags%s"):format(sub, c, n, c ~= "" and "|r" or "")
        end
        rows[#rows + 1] = {
            icon = DB[k] and ItemIcon(DB[k]) or DEFAULT_ICON, dim = not DB[k],
            label = DB[k] and ItemName(DB[k]) or (MUTED .. "No Poison Chosen|r"),
            sub = sub, value = value,
        }
    end
    local text = NextText()
    lastCard = { title = MODULE, order = 10, rows = rows, note = "|cff8fcf6fNext Press:|r " .. text }
    return lastCard
end

local function StatusSupplies()
    if not DB or not isRogue then return nil end
    local rows = {}
    for _, r in ipairs(REAGENTS) do
        local n, want = ItemCount(r.id), DB.restock and (DB.reagents[r.id] or 0) or 0
        local name = ItemName(r.id)
        if name:match("^Item %d") then name = r.name end
        rows[#rows + 1] = { icon = ItemIcon(r.id), label = name,
            value = (n < want and WARN or "") .. n .. (n < want and "|r" or "") }
    end
    return rows
end

local function StatusActions()
    if not isRogue then return nil end
    return { { text = "Get Action Bar Macro", onClick = function() PickupPoisonMacro() end, primary = true,
               tooltip = "Puts the PoisonMgr macro on your cursor. Drop it on an action bar and bind a key to that slot." } }
end

---------------------------------------------------------------------------
-- Register with the suite
---------------------------------------------------------------------------
TAT.RegisterModule("poisons", {
    status = StatusCard,
    supplies = StatusSupplies,
    actions = StatusActions,
    title = MODULE,
    order = 20,
    icon = DEFAULT_ICON,
    description = "Apply, refresh and craft poisons from one action bar macro.",
    tabs = {
        { key = "poisons", title = "Poisons", build = BuildTab, update = UpdateTab },
    },
    settings = {
        { label = "Close the Poisons Window After Crafting",
          tooltip = "After the macro crafts a poison, close the Poisons window it opened.",
          get = function() return DB.autoClose end,
          set = function(v) DB.autoClose = v end },
    },
    buildSettings = function(panel, y)
        local mb = UI.Button(panel, "Get Action Bar Macro", 180, function() PickupPoisonMacro() end,
            "Puts the PoisonMgr macro on your cursor. Drop it on an action bar and bind a key to that slot.", true)
        mb:SetPoint("TOPLEFT", 20, y - 10)
    end,
    commands = {
        Cmd("poisons", "/tat poisons",           "Open the stats window on the Poisons tab"),
        Cmd("mh",      "/tat mh <poison>",       "Choose the main hand poison, e.g. /tat mh instant 5, or none"),
        Cmd("oh",      "/tat oh <poison>",       "Choose the off hand poison, e.g. /tat oh deadly 4, or none"),
        Cmd("status",  "/tat status",            "Show each weapon's poison, time left and bag count"),
        Cmd("macro",   "/tat macro",             "Put the PoisonMgr macro on your cursor"),
        Cmd("restock", "/tat restock",           "Turn reagent restocking at vendors on or off (Vanish, Blind and poisons)"),
        Cmd("restock force"),                    -- debug, not listed: ignore Reagent Economy
        Cmd("restock recipes"),                  -- debug, not listed: print the recipes restocking uses
    },
    minimapTooltip = function(tt)
        if DB and isRogue then ShowStatus(tt) end
    end,
})

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local queued = false
local function SoonRecompute()          -- coalesces bursts of BAG_UPDATE
    if queued then return end
    queued = true
    C_Timer.After(0.3, function() queued = false Recompute() end)
end

local learnQueued = false
ev:RegisterEvent("ADDON_LOADED")
ev:SetScript("OnEvent", function(self, event, arg1, _, arg3)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        self:UnregisterEvent("ADDON_LOADED")
        ThickAsThieves_PoisonsDB = ThickAsThieves_PoisonsDB or {}
        DB = ThickAsThieves_PoisonsDB
        ImportLegacy()
        TAT.SetupDB(DB, 1, nil, DEFAULTS)
        local _, class = UnitClass("player")
        isRogue = class == "ROGUE"
        if not isRogue then return end              -- nothing to do for other classes
        self:RegisterEvent("PLAYER_LOGIN")
        -- BAG_UPDATE_DELAYED fires once after a burst of bag changes, so plain
        -- BAG_UPDATE (once per bag, per change) isn't needed
        for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED",
            "PLAYER_EQUIPMENT_CHANGED", "PLAYER_REGEN_ENABLED",
            "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "TRADE_SKILL_UPDATE", "GET_ITEM_INFO_RECEIVED",
            "MERCHANT_SHOW", "MERCHANT_UPDATE", "MERCHANT_CLOSED" }) do
            pcall(self.RegisterEvent, self, e)        -- skip any event this client lacks
        end
        -- your own casts and weapons only (not every unit in a group)
        for _, e in ipairs({ "UNIT_INVENTORY_CHANGED", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED" }) do
            pcall(self.RegisterUnitEvent, self, e, "player")
        end
        C_Timer.NewTicker(15, function() Recompute() end)   -- poison timers tick down
        return
    end

    if event == "PLAYER_LOGIN" then RetireLegacy() return end
    if event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then C_Timer.After(0.2, UpdateBuyButton) return end
    if event == "MERCHANT_CLOSED" then if buyButton then buyButton:Hide() end return end
    if event == "TRADE_SKILL_SHOW" or (event == "TRADE_SKILL_UPDATE" and not learnQueued) then
        -- read recipes once the window has filled in (UPDATE can fire in bursts)
        learnQueued = true
        C_Timer.After(0.5, function() learnQueued = false; LearnRecipes() end)
    end
    if event == "TRADE_SKILL_SHOW" then tradeOpen = true
    elseif event == "TRADE_SKILL_CLOSE" then
        tradeOpen, craft.weOpened, craft.left, problem = false, false, 0, nil
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if not BY_ID[arg1] and not DB.reagents[arg1] then return end
        TAT.UpdateWindow()
    elseif event == "UNIT_INVENTORY_CHANGED" then
        if arg1 ~= "player" then return end
        for _, k in ipairs(SLOTS) do           -- poison landed: stop skipping that slot
            local _, has, left = SlotState(k)
            if has and left > pendingLeft[k] + 5 then pending[k], pendingLeft[k] = 0, left end
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
        -- in instances the spell ID can be hidden: it can't be compared, so
        -- this cast can't be counted toward the craft
        if issecret(arg1) or issecret(arg3) then return end
        if arg1 ~= "player" or craft.left <= 0 then return end
        if SpellName(arg3) ~= craft.name then return end
        craft.left = (event == "UNIT_SPELLCAST_SUCCEEDED") and craft.left - 1 or 0
        if craft.left <= 0 and event == "UNIT_SPELLCAST_SUCCEEDED" then
            Debug("Done crafting " .. craft.name .. ".")
            if DB.autoClose and craft.weOpened and CloseTradeSkill then CloseTradeSkill() end
        end
    end
    SoonRecompute()
end)
