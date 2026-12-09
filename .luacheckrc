-- luacheck config for Thick as Thieves (WoW Forever, Lua 5.1)
-- Only global-variable checks are enabled: they catch misspelled names and
-- locals used before they're defined, which break the addon in game.
-- Style warnings never block a release.
std = "lua51"
max_line_length = false
only = { "1" }

-- Globals the suite creates
globals = {
    "ThickAsThieves", "ThickAsThievesDB", "ThickAsThieves_OnAddonCompartmentClick",
    "ThickAsThieves_BRDBuddyDB", "SLASH_THICKASTHIEVESPP1", "SLASH_THICKASTHIEVESPP2", "ThickAsThieves_LockpickingDB",
    "ThickAsThieves_PoisonsDB", "SLASH_THICKASTHIEVESPOISON1", "ThickAsThieves_ConsumablesDB",
    "ThickAsThieves_CombatDB",
    "PoisonManager",        -- kept so existing PoisonMgr macros keep working
    "SLASH_THICKASTHIEVES1", "SLASH_THICKASTHIEVES2", "SlashCmdList",
    "StaticPopupDialogs",
}

-- WoW API and UI globals the suite reads
read_globals = {
    -- Lua helpers WoW adds
    "date", "time", "strsplit", "strtrim", "wipe", "tinsert", "CopyTable",
    "hooksecurefunc", "issecretvalue", "BreakUpLargeNumbers",
    -- namespaces
    "C_AddOns", "MenuUtil", "C_Container", "C_CurveUtil", "C_Secrets", "UnitLevel", "UnitClassification", "C_Intl", "geterrorhandler", "GetNumSkillLines", "GetSkillLineInfo", "AuctionHouseFrame", "AuctionFrame", "C_Texture", "C_Item", "C_NamePlate", "C_Spell", "C_Timer", "Enum", "Item", "Settings",
    -- functions
    "CreateFrame", "WorldFrame", "MerchantFrame", "GetTradeSkillNumMade", "GetTradeSkillReagentItemLink", "BuyMerchantItem", "C_MerchantFrame", "C_UnitAuras", "GetMerchantItemID", "GetMerchantItemInfo", "GetMerchantItemMaxStack", "GetMerchantNumItems", "IsSpellKnown", "ClearOverrideBindings", "SetOverrideBindingClick", "GetBindingText", "IsAltKeyDown", "IsControlKeyDown", "IsShiftKeyDown", "CreateFont", "CreateColor", "GetAddOnMetadata", "GetContainerItemID", "UseContainerItem", "GetSpellInfo",
    "GetLootSlotInfo", "GetLootSlotLink", "GetLootSlotType", "GetLootSourceInfo", "GetNumLootItems",
    "GetInventoryItemID", "GetWeaponEnchantInfo", "GetItemInfo", "GetItemIcon", "GetItemCount",
    "GetItemInfoInstant", "UnitClass", "C_TradeSkillUI", "CloseTradeSkill", "DoTradeSkill",
    "ExpandTradeSkillSubClass", "GetNumTradeSkills", "GetTradeSkillInfo", "GetTradeSkillItemLink",
    "GetTradeSkillLine", "GetTradeSkillNumReagents", "GetTradeSkillReagentInfo",
    "CreateMacro", "EditMacro", "GetMacroBody", "GetMacroIndexByName", "GetMacroInfo", "PickupMacro", "GetCursorPosition", "GetInstanceInfo", "GetMoney", "GetTime",
    "HideUIPanel", "InCombatLockdown", "IsInInstance", "IsPlayerSpell", "IsStealthed",
    "PanelTemplates_SetNumTabs", "PanelTemplates_SetTab", "PanelTemplates_TabResize",
    "PlaySound", "StaticPopup_Show", "UnitCanAttack", "UnitExists", "UnitGUID", "UnitIsDead",
    "UnitIsUnit", "UnitName", "UnitTokenFromGUID", "GameTooltip_Hide",
    "UnitPower", "UnitPowerMax", "UnitPowerPercent", "UnitPowerType", "ColorPickerFrame", "unpack",
    "NineSliceUtil", "ButtonFrameTemplate_HideButtonBar", "PanelTemplates_TabResize",
    "PanelTemplates_SetNumTabs", "PanelTemplates_SetTab", "SETTINGS", "NOT_BOUND", "COLOR", "REMOVE", "GetSpellBaseCooldown", "UnitAffectingCombat", "GetPowerRegen", "AuraContainerSortMethod", "AuraContainerSortDirection",
    -- frames and tables
    "GameTooltip", "Minimap", "SettingsPanel", "UIParent", "UISpecialFrames", "SOUNDKIT", "_G",
    -- global strings
    "YES", "NO", "LOCKED", "MAX_TRADE_ITEMS", "ERR_ALREADY_PICKPOCKETED", "INSTANCE_RESET_SUCCESS",
    "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE",
    -- optional addons
    "Auctionator", "TSM_API",
}
