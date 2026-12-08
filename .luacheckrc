-- Luacheck configuration: the WoW client runs Lua 5.1, and every game global the
-- addon touches is declared below, so that a typo or a leaked global is a warning.

std = "lua51"
-- Translations are single strings that cannot be wrapped; StyLua sets the width of code.
max_line_length = false
exclude_files = { ".git/", ".github/", "art/", "Media/" }

-- Globals the addon writes: its saved variables and what the client reads by name.
globals = {
    "TradingEssentialsDB",
    "TradingEssentials_OnAddonCompartmentClick",
    "SLASH_TRADINGESSENTIALS1",
    "SlashCmdList",
    -- The game's auction house window: the addon's tab sets its display mode.
    "AuctionHouseFrame",
}

-- The game API the addon reads.
read_globals = {
    -- Lua extensions of the client
    "date",
    "time",
    "wipe",

    -- Namespaces and mixins
    "C_AuctionHouse",
    "C_Bank",
    "C_Container",
    "C_CurrencyInfo",
    "C_Item",
    "C_Timer",
    "C_TradeSkillUI",
    "Enum",
    "ItemLocation",
    "MinimalSliderWithSteppersMixin",
    "ScrollBoxConstants",
    "ScrollUtil",
    "Settings",
    "TooltipDataProcessor",

    -- Functions
    "BreakUpLargeNumbers",
    "ButtonFrameTemplate_HideButtonBar",
    "ClearOverrideBindings",
    "CreateDataProvider",
    "CreateFrame",
    "CreateScrollBoxListLinearView",
    "GetAutoCompleteRealms",
    "GetCursorPosition",
    "GetInboxHeaderInfo",
    "GetInboxInvoiceInfo",
    "GetInboxItem",
    "GetInboxNumItems",
    "GetInboxText",
    "GetLocale",
    "GetMoney",
    "GetNormalizedRealmName",
    "GetRealmName",
    "hooksecurefunc",
    "InCombatLockdown",
    "IsModifiedClick",
    "PanelTemplates_DeselectTab",
    "PanelTemplates_SelectTab",
    "PanelTemplates_SetNumTabs",
    "PanelTemplates_SetTab",
    "SetOverrideBinding",
    "UnitClass",
    "UnitName",

    -- Frames and tables
    "GameTooltip",
    "ItemRefTooltip",
    "ITEM_QUALITY_COLORS",
    "Minimap",
    "RAID_CLASS_COLORS",
    "UIParent",
    "UISpecialFrames",

    -- Game strings
    "AUCTION_EXPIRED_MAIL_SUBJECT",
    "AUCTION_SOLD_MAIL_SUBJECT",
    "AUCTION_WON_MAIL_SUBJECT",
    "DEFAULTS",

    -- Other addons, nil when they are not installed
    "Auctionator",
    "LibStub",
}

-- The tests run the addon in a fake client they build and inspect through _G.
files["tests/"] = {
    globals = {
        "_G",
        -- Replaced or recorded by the fake client during a test.
        "C_AuctionHouse",
        "C_CurrencyInfo",
        "GameTooltip",
    },
    read_globals = {
        -- The mail functions the addon hooks, called as a player would.
        "AutoLootMailItem",
        "TakeInboxItem",
        "TakeInboxMoney",
        "TradingEssentialsMainFrame",
        "TradingEssentialsMinimapButton",
        "TradingEssentialsExportFrame",
        "TradingEssentialsAuctionHouseTab",
    },
}
