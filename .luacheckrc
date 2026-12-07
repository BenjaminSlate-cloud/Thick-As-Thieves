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
    "SLASH_THICKASTHIEVES1", "SLASH_THICKASTHIEVES2", "SlashCmdList",
    "StaticPopupDialogs",
}

-- WoW API and UI globals the suite reads
read_globals = {
    -- Lua helpers WoW adds
    "date", "time", "strsplit", "strtrim", "wipe", "tinsert", "CopyTable",
    "hooksecurefunc", "issecretvalue", "BreakUpLargeNumbers",
    -- namespaces
    "C_AddOns", "C_Container", "C_Item", "C_NamePlate", "C_Spell", "C_Timer", "Enum", "Item", "Settings",
    -- functions
    "CreateFrame", "GetAddOnMetadata", "GetCursorPosition", "GetInstanceInfo", "GetMoney", "GetTime",
    "HideUIPanel", "InCombatLockdown", "IsInInstance", "IsPlayerSpell", "IsStealthed",
    "PanelTemplates_SetNumTabs", "PanelTemplates_SetTab", "PanelTemplates_TabResize",
    "PlaySound", "StaticPopup_Show", "UnitCanAttack", "UnitExists", "UnitGUID", "UnitIsDead",
    "UnitIsUnit", "UnitName", "UnitTokenFromGUID", "GameTooltip_Hide",
    -- frames and tables
    "GameTooltip", "Minimap", "SettingsPanel", "UIParent", "UISpecialFrames", "SOUNDKIT", "_G",
    -- global strings
    "YES", "NO", "LOCKED", "MAX_TRADE_ITEMS", "ERR_ALREADY_PICKPOCKETED", "INSTANCE_RESET_SUCCESS",
    "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE",
    -- optional addons
    "Auctionator", "TSM_API",
}
