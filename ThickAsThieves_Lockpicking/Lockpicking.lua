-- Thick as Thieves: Lockpicking module
-- Pick locked boxes in your bags by right-clicking them, or by hovering them
-- and pressing a key of your choice.

local ADDON   = ...
local TAT     = ThickAsThieves
local MODULE  = "Lockpicking"
local UI      = TAT.UI
local issecret = TAT.issecret
local DB                                         -- ThickAsThieves_LockpickingDB (saved)

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return GetSpellInfo and (GetSpellInfo(id))
end

---------------------------------------------------------------------------
-- Hovering a locked box in your bags (or in the trade window's "Will not be
-- traded" slot) puts an invisible secure button over it. Right-click casts
-- Pick Lock on that box; left-clicks pass through to the item as normal.
-- If you've set a key, it's bound to that button only while you hover the
-- box (an override binding), so the key works as normal the rest of the time.
-- Spells can only be cast from clicks through secure buttons, and those can't
-- be moved or bound in combat, so this only works out of combat. No polling:
-- it reacts to the item tooltip being shown.
---------------------------------------------------------------------------
local PICK_LOCK = 1804
local TRADE_SLOT = MAX_TRADE_ITEMS or 7          -- the "Will not be traded" slot

local picker                                     -- the secure overlay button

local function PickLockName()
    return SpellName(PICK_LOCK) or "Pick Lock"
end

local function CanPickLocks()
    if not DB or not (DB.enabled or DB.key) then return false end
    if InCombatLockdown() then return false end
    return IsPlayerSpell and IsPlayerSpell(PICK_LOCK)
end

-- Does the tooltip that was just filled in say "Locked"?
local function TooltipSaysLocked(tt)
    local name = tt:GetName()
    for i = 2, math.min(tt:NumLines(), 8) do
        local fs = _G[name .. "TextLeft" .. i]
        local text = fs and fs:GetText()
        if text and not issecret(text) and text == (LOCKED or "Locked") then return true end
    end
end

local function HidePicker()
    if picker and picker:IsShown() and not InCombatLockdown() then
        ClearOverrideBindings(picker)
        picker:Hide()
        picker:ClearAllPoints()
        picker.owner = nil
    end
end

local function CreatePicker()
    picker = CreateFrame("Button", "ThickAsThievesLockpick", UIParent, "SecureActionButtonTemplate")
    picker:SetFrameStrata("TOOLTIP")
    picker:RegisterForClicks("RightButtonUp", "RightButtonDown")
    picker:SetAttribute("type2", "macro")        -- right button only; left does nothing here
    if picker.SetPassThroughButtons then
        pcall(picker.SetPassThroughButtons, picker, "LeftButton")   -- left clicks reach the item
    end
    picker:SetScript("OnEnter", function(self)
        if self.showTip then self.showTip() end
    end)
    picker:SetScript("OnLeave", function()
        GameTooltip:Hide()
        HidePicker()
    end)
    -- runs only while the overlay is shown: drop it if the bag or trade window
    -- closes, or the mouse moves off the box (needed when only the key is used,
    -- because then the overlay doesn't take the mouse)
    picker:SetScript("OnUpdate", function(self)
        if not self.owner or not self.owner:IsVisible() or not self.owner:IsMouseOver()
            or not GameTooltip:IsShown() then
            HidePicker()
        end
    end)
    picker:Hide()
end

-- Put the overlay over `owner` with the macro that picks this box.
-- Only ever cover a single item slot. Some bag addons and tooltip settings
-- hand the tooltip to the whole screen (UIParent) instead of the slot; an
-- overlay sized to that would swallow every right-click on screen.
local MAX_SLOT_SIZE = 80
local function IsItemSlot(owner)
    if owner == UIParent or owner == WorldFrame then return false end
    if not (owner.IsObjectType and owner:IsObjectType("Button")) then return false end
    local w, h = owner:GetSize()
    if issecret(w) or issecret(h) then return false end
    return w > 0 and h > 0 and w <= MAX_SLOT_SIZE and h <= MAX_SLOT_SIZE
end

local function ShowPicker(owner, macro, showTip)
    if not CanPickLocks() or not owner or owner == picker or not IsItemSlot(owner) then return end
    if not picker then CreatePicker() end
    picker:ClearAllPoints()
    picker:SetAllPoints(owner)
    picker:SetFrameLevel(owner:GetFrameLevel() + 10)
    picker:SetAttribute("macrotext2", macro)
    picker:EnableMouse(DB.enabled and true or false)   -- right-click only when that's on
    picker.owner, picker.showTip = owner, showTip
    picker:Show()
    ClearOverrideBindings(picker)
    if DB.key then
        -- the key "right-clicks" the overlay, which runs the same macro
        SetOverrideBindingClick(picker, true, DB.key, picker:GetName(), "RightButton")
    end
end

local function AddHint(tt)
    local key = DB.key and UI.KeyText(DB.key)
    local text
    if DB.enabled and key then text = ("Right-click or press %s to pick the lock"):format(key)
    elseif key then text = ("Press %s to pick the lock"):format(key)
    else text = "Right-click to pick the lock" end
    tt:AddLine(text, 0.4, 0.8, 1)
    tt:Show()
end

-- Bags: Blizzard bags and most bag addons fill the tooltip with SetBagItem.
hooksecurefunc(GameTooltip, "SetBagItem", function(tt, bag, slot)
    if not CanPickLocks() or not TooltipSaysLocked(tt) then return end
    local owner = tt:GetOwner()
    if owner == picker then AddHint(tt); return end
    AddHint(tt)
    ShowPicker(owner, ("/cast %s\n/use %d %d"):format(PickLockName(), bag, slot), function()
        GameTooltip:SetOwner(picker, "ANCHOR_RIGHT")
        GameTooltip:SetBagItem(bag, slot)
    end)
end)

-- Trade window: the other player's box in the "Will not be traded" slot.
hooksecurefunc(GameTooltip, "SetTradeTargetItem", function(tt, index)
    if index ~= TRADE_SLOT or not CanPickLocks() or not TooltipSaysLocked(tt) then return end
    local owner = tt:GetOwner()
    if owner == picker then AddHint(tt); return end
    local button = _G["TradeRecipientItem" .. TRADE_SLOT .. "ItemButton"]
    if not button then return end
    AddHint(tt)
    ShowPicker(owner, ("/cast %s\n/click %s"):format(PickLockName(), button:GetName()), function()
        GameTooltip:SetOwner(picker, "ANCHOR_RIGHT")
        GameTooltip:SetTradeTargetItem(TRADE_SLOT)
    end)
end)

-- Hide the overlay when combat starts, and after a successful pick
-- (the box is unlocked, so the next right-click should open it normally).
local lockpickEvents = CreateFrame("Frame")
lockpickEvents:RegisterEvent("PLAYER_REGEN_DISABLED")
lockpickEvents:RegisterEvent("TRADE_CLOSED")
lockpickEvents:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
lockpickEvents:SetScript("OnEvent", function(_, event, _, _, spellID)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if issecret(spellID) or spellID ~= PICK_LOCK then return end
        GameTooltip:Hide()
    end
    HidePicker()
end)

---------------------------------------------------------------------------
-- Lockpicking tab in the stats window, and the Options page
---------------------------------------------------------------------------
local RIGHT_CLICK = {
    label = "Right-Click Locked Boxes to Pick the Lock",
    tooltip = "Right-click a locked box in your bags, or in the trade window's \"Will not be traded\" slot, to cast Pick Lock on it. Rogues only, out of combat.",
    get = function() return DB.enabled end,
    set = function(v) DB.enabled = v; HidePicker() end,
}

local function SetKey(key)
    DB.key = key
    HidePicker()
    if key then
        TAT.Msg(("Hover a locked box and press %s to pick it."):format(UI.KeyText(key)), MODULE)
    else
        TAT.Msg("Pick lock key cleared.", MODULE)
    end
    TAT.UpdateWindow()
end

local KEY_HELP = "Hover a locked box in your bags, or in the trade window's \"Will not be traded\" slot, " ..
    "then press this key to pick it. The key only does this while you're hovering a locked box; " ..
    "the rest of the time it does what it normally does."

-- Key row: label, key button. Returns the key button and the y below the row.
local function KeyRow(parent, x, y)
    UI.Label(parent, "Pick Lock Key", x, y - 3)
    local kb = UI.KeyButton(parent, 140, function() return DB.key end, SetKey)
    kb:SetPoint("TOPLEFT", x + 110, y)
    -- what the key does lives in its tooltip, not on the page
    kb:HookScript("OnEnter", function()
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(KEY_HELP .. " Not in combat.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    return kb, y - 30
end

local tabCheck, tabKey, tabStatus
local function BuildTab(page)
    local W = UI.PAGE_W
    local y = UI.Header(page, "Pick Lock", -10, W)
    local h
    tabCheck, h = UI.Check(page, RIGHT_CLICK, 16, y)
    y = y - h - 4
    tabKey, y = KeyRow(page, 16, y)
    y = UI.Header(page, "Status", y - 4, W)
    tabStatus = UI.Label(page, nil, 16, y)
    tabStatus:SetWidth(W - 32)
end

local function UpdateTab()
    if not DB then return end
    tabCheck:Refresh()
    tabKey:Refresh()
    local status
    if not (IsPlayerSpell and IsPlayerSpell(PICK_LOCK)) then
        status = "|cff999999You don't know Pick Lock on this character.|r"
    elseif not (DB.enabled or DB.key) then
        status = "|cffe0a040Off: turn on right-click or set a key.|r"
    elseif DB.enabled and DB.key then
        status = ("Right-click or press %s on a locked box."):format(UI.KeyText(DB.key))
    elseif DB.key then
        status = ("Press %s on a locked box."):format(UI.KeyText(DB.key))
    else
        status = "Right-click a locked box."
    end
    tabStatus:SetText(status)
end

---------------------------------------------------------------------------
-- Saved data and registration with the suite
---------------------------------------------------------------------------
local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, name)
    if name ~= ADDON then return end
    ThickAsThieves_LockpickingDB = ThickAsThieves_LockpickingDB or {}
    DB = TAT.SetupDB(ThickAsThieves_LockpickingDB, 1, nil, { enabled = true })   -- DB.key: nil until set
    self:UnregisterAllEvents()
end)

-- The suite's Status tab: your lockpicking skill, or whether Pick Lock is set up.
local function LockpickingSkill()
    if not (GetNumSkillLines and GetSkillLineInfo) then return nil end
    for i = 1, GetNumSkillLines() do
        local name, header, _, rank, _, _, maxRank = GetSkillLineInfo(i)
        if not header and name == "Lockpicking" then return rank, maxRank end
    end
end

local function StatusSupplies()
    if not DB or not (IsPlayerSpell and IsPlayerSpell(PICK_LOCK)) then return nil end
    local icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(PICK_LOCK)
    local rank, maxRank = LockpickingSkill()
    if rank then
        return { { icon = icon, label = "Lockpicking", value = ("%d / %d"):format(rank, maxRank) } }
    end
    local on = DB.enabled or DB.key
    return { { icon = icon, label = PickLockName(), value = on and "|cff8fcf6fOn|r" or "|cffe0a040Off|r" } }
end

TAT.RegisterModule("lockpicking", {
    supplies = StatusSupplies,
    title = MODULE,
    order = 30,
    icon = (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(PICK_LOCK))
        or "Interface\\Icons\\INV_Misc_Key_03",
    description = "Right-click a locked box, or hover it and press your key, to pick the lock.",
    tabs = {
        { key = "lockpicking", title = MODULE, build = BuildTab, update = UpdateTab },
    },
    settings = { RIGHT_CLICK },
    buildSettings = function(panel, y)
        local kb = KeyRow(panel, 18, y - 6)
        panel:HookScript("OnShow", function() kb:Refresh() end)
    end,
})
