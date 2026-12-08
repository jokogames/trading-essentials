---@class TradingEssentials
local ns = select(2, ...)
local L = ns.L
---@class TradingEssentials.UI
local UI = ns.UI

local CHECKBOX_SIZE = 18
-- Below the list: where the recipes come from and the unprofitable crafts box.
local FOOTER_HEIGHT = CHECKBOX_SIZE + UI.GAP

local FILTERS = {
    { value = "ready", label = L["Craftable now"] },
    { value = "short", label = L["Missing a few"] },
    { value = "all", label = L["All"] },
}

local TILES = {
    { key = "recipes", label = L["Known recipes"], icon = "Interface\\Icons\\INV_Scroll_04" },
    { key = "ready", label = L["Craftable now"], icon = "Interface\\Icons\\Trade_BlackSmithing" },
    {
        key = "gain",
        label = L["Possible gain"],
        icon = "Interface\\Icons\\INV_Misc_Coin_01",
        hint = L["What the crafts your stock allows would earn, profitable ones only"],
    },
}

local filter = "ready"
local search = ""
local craftsTable, tiles, unprofitableBox = nil, nil, nil

local function MoneyColumn(key, title, signed)
    return {
        key = key,
        title = title,
        width = 112,
        align = "RIGHT",
        text = function(row)
            return signed and ns.FormatSignedMoney(row[key]) or ns.FormatMoney(row[key])
        end,
        color = signed and function(row)
            return UI.ColorForAmount(row[key])
        end or nil,
    }
end

-- Rows under the filter and search, and totals that ignore them both.
local function BuildRows()
    local showUnprofitable = ns.Crafting.IsUnprofitableShown()
    local rows = {}
    local totals = { recipes = 0, ready = 0, gain = 0 }
    for _, row in ipairs(ns.Crafting.GetRows(UI.GetCharacterFilter())) do
        local profitable = ns.Crafting.IsProfitable(row)
        totals.recipes = totals.recipes + 1
        if row.possible > 0 then
            totals.ready = totals.ready + 1
            if profitable then
                totals.gain = totals.gain + row.totalGain
            end
        end
        if
            (profitable or showUnprofitable)
            and ns.Crafting.MatchesFilter(row, filter)
            and UI.MatchesSearch(row.name, search)
        then
            rows[#rows + 1] = row
        end
    end
    return rows, totals
end

local function ShowRowTooltip(owner, row)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(row.name, 1, 1, 1)
    local crafters = {}
    for index, key in ipairs(row.crafters) do
        crafters[index] = ns.ColoredCharacterName(key)
    end
    UI.AddValueLine(GameTooltip, L["Known by"], table.concat(crafters, ", "))

    GameTooltip:AddLine(" ")
    for _, slot in ipairs(row.components) do
        local name = ns.GetItemDetails(slot.itemID) or L["Unknown item"]
        local color = slot.held >= slot.quantity and UI.Colors.text or UI.Colors.loss
        GameTooltip:AddDoubleLine(
            name,
            ("%s / %s"):format(BreakUpLargeNumbers(slot.held), BreakUpLargeNumbers(slot.quantity)),
            0.8,
            0.8,
            0.8,
            color[1],
            color[2],
            color[3]
        )
    end
    if #row.missing > 0 then
        UI.AddValueLine(GameTooltip, L["Missing for one craft"], ns.FormatMoney(row.missingCost))
    end

    GameTooltip:AddLine(" ")
    UI.AddValueLine(GameTooltip, L["Cost per craft"], ns.FormatMoney(row.cost))
    UI.AddValueLine(GameTooltip, L["Value after the cut"], ns.FormatMoney(row.sale))
    UI.AddValueLine(GameTooltip, L["Gain per craft"], ns.FormatSignedMoney(row.gain))
    local profit = ns.Profit.GetRecent(row.itemID)
    if profit and profit.sellThrough then
        UI.AddValueLine(GameTooltip, L["Sold %"], ns.FormatPercent(profit.sellThrough))
    end
    if profit and profit.timeToSell then
        UI.AddValueLine(GameTooltip, L["Time to sell"], ns.FormatDuration(profit.timeToSell))
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["Click to open the recipe, Shift-click to track it."], 0.5, 0.5, 0.5, true)
    GameTooltip:Show()
end

local function KnowsRecipe(row)
    for _, key in ipairs(row.crafters) do
        if key == ns.playerKey then
            return true
        end
    end
    return false
end

-- Shift-click tracks the recipe, as in the profession window, which puts it on the
-- shopping list; a plain click opens it there. Both only work for the character
-- logged in.
local function OnRowClick(_, row)
    if not KnowsRecipe(row) then
        local crafters = {}
        for index, key in ipairs(row.crafters) do
            crafters[index] = ns.ColoredCharacterName(key)
        end
        ns.Print(L["This recipe is known by %s."]:format(table.concat(crafters, ", ")))
        return
    end
    if IsModifiedClick("RECIPEWATCHTOGGLE") then
        C_TradeSkillUI.SetRecipeTracked(row.recipeID, not C_TradeSkillUI.IsRecipeTracked(row.recipeID, false), false)
    else
        C_TradeSkillUI.OpenRecipe(row.recipeID)
    end
end

local function Refresh()
    local rows, totals = BuildRows()
    craftsTable.Empty:SetText(
        ns.Crafting.HasRecipes(UI.GetCharacterFilter()) and L["Nothing to show yet."]
            or L["Open a profession window to add its recipes."]
    )
    craftsTable:SetRows(rows)
    tiles.recipes:SetValue(ns.FormatCount(totals.recipes))
    tiles.ready:SetValue(ns.FormatCount(totals.ready))
    tiles.gain:SetValue(ns.FormatMoney(totals.gain))
    unprofitableBox:SetChecked(ns.Crafting.IsUnprofitableShown())
end

UI.RegisterTab({
    key = "crafts",
    title = L["Crafts"],
    Build = function(pane, toolbar)
        local segments = UI.CreateSegments(toolbar, FILTERS, filter, function(value)
            filter = value
            Refresh()
        end)
        segments:SetPoint("LEFT", toolbar, "LEFT")

        local searchBox = UI.CreateSearchBox(toolbar, function(text)
            search = text
            Refresh()
        end)
        searchBox:SetPoint("RIGHT", toolbar, "RIGHT")

        local tilesHeight
        tiles, tilesHeight = UI.CreateTiles(pane, TILES, #TILES)

        local sourceLabel = pane:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        sourceLabel:SetPoint("LEFT", pane, "BOTTOMLEFT", 2, CHECKBOX_SIZE / 2)
        sourceLabel:SetText(L["Recipes are read when you open a profession window."])

        local unprofitableLabel = pane:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        unprofitableLabel:SetPoint("RIGHT", pane, "BOTTOMRIGHT", 0, CHECKBOX_SIZE / 2)
        unprofitableLabel:SetText(L["Show unprofitable crafts"])
        unprofitableBox = CreateFrame("CheckButton", nil, pane, "UICheckButtonTemplate")
        unprofitableBox:SetSize(CHECKBOX_SIZE, CHECKBOX_SIZE)
        unprofitableBox:SetPoint("RIGHT", unprofitableLabel, "LEFT", -2, 0)
        unprofitableBox:SetScript("OnClick", function(self)
            ns.Crafting.SetUnprofitableShown(self:GetChecked() and true or false)
            Refresh()
        end)

        craftsTable = UI.CreateTable(pane, {
            columns = {
                {
                    key = "name",
                    title = L["Recipe"],
                    width = 260,
                    item = true,
                    ascendingFirst = true,
                    sort = function(row)
                        return row.name and row.name:lower()
                    end,
                },
                {
                    key = "possible",
                    title = L["Possible"],
                    width = 70,
                    align = "RIGHT",
                    text = function(row)
                        return ns.FormatCount(row.possible)
                    end,
                },
                MoneyColumn("cost", L["Cost"]),
                MoneyColumn("sale", L["Sale"]),
                MoneyColumn("gain", L["Gain"], true),
                {
                    key = "margin",
                    title = L["Margin"],
                    width = 56,
                    align = "RIGHT",
                    text = function(row)
                        return ns.FormatPercent(row.margin, true)
                    end,
                    color = function(row)
                        return UI.ColorForAmount(row.margin)
                    end,
                },
                MoneyColumn("totalGain", L["Total gain"], true),
            },
            sort = { key = "totalGain", ascending = false },
            onEnter = ShowRowTooltip,
            onClick = OnRowClick,
        })
        craftsTable:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -tilesHeight - UI.GAP)
        craftsTable:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, FOOTER_HEIGHT)
    end,
    Refresh = Refresh,
})
