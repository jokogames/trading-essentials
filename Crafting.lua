---@class TradingEssentials
local ns = select(2, ...)

-- What each character can craft from the stock, and what it would earn at the auction
-- house. The game only lists a profession's recipes while its window is open, so the
-- recipes a character learned are kept from the last time each profession was opened.
--
-- A craft costs its components at their auction house price, even those already held:
-- selling them as they are is what crafting gives up. It brings the least quantity it is
-- sure to make, at the base quality, once the auction house took its cut.
---@class TradingEssentials.CraftRow
---@field recipeID integer
---@field name string
---@field itemID integer
---@field outputQuantity integer
---@field crafters string[]
---@field possible integer
---@field components { itemID: integer, held: integer, quantity: integer }[]
---@field missing table[]
---@field missingCost? integer
---@field holdsSome boolean
---@field cost? number
---@field sale? number
---@field gain? number
---@field margin? number
---@field totalGain? number

---@class TradingEssentials.Crafting
local Crafting = {}
ns.Crafting = Crafting

local READ_DELAY_SECONDS = 0.5

-- Recording ------------------------------------------------------------------------

-- Only the player's own professions: not a linked one, a guild member's or an NPC's.
local function IsOwnProfessionOpen()
    return C_TradeSkillUI.IsTradeSkillReady()
        and not C_TradeSkillUI.IsTradeSkillLinked()
        and not C_TradeSkillUI.IsTradeSkillGuild()
        and not C_TradeSkillUI.IsNPCCrafting()
end

-- The components a craft cannot do without, by slot, with every quality of each.
local function ReadSlots(schematic)
    local slots = {}
    for _, slot in ipairs(schematic.reagentSlotSchematics) do
        if slot.reagentType == Enum.CraftingReagentType.Basic then
            local tiers = {}
            for _, reagent in ipairs(slot.reagents) do
                if reagent.itemID then
                    table.insert(tiers, reagent.itemID)
                end
            end
            if #tiers > 0 then
                table.insert(slots, { tiers = tiers, quantity = slot.quantityRequired })
            end
        end
    end
    return slots
end

-- A recipe worth listing makes an item: not a recraft, a salvage or an enchantment.
local function ReadRecipe(recipeID)
    local info = C_TradeSkillUI.GetRecipeInfo(recipeID)
    if not info or not info.learned or info.isRecraft or info.isSalvageRecipe then
        return nil
    end
    local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
    if not schematic or not schematic.outputItemID then
        return nil
    end
    local slots = ReadSlots(schematic)
    if #slots == 0 then
        return nil
    end
    return {
        name = info.name,
        outputItemID = schematic.outputItemID,
        outputQuantity = schematic.quantityMin or 1,
        slots = slots,
    }
end

-- Replaces what is known of the open profession for this character.
local function ReadOpenProfession()
    if not ns.playerKey or not IsOwnProfessionOpen() then
        return
    end
    local profession = C_TradeSkillUI.GetBaseProfessionInfo()
    if not profession or not profession.professionID then
        return
    end
    local recipes = {}
    for _, recipeID in ipairs(C_TradeSkillUI.GetAllRecipeIDs()) do
        recipes[recipeID] = ReadRecipe(recipeID)
    end
    local character = ns.GetCharacter()
    character.professions = character.professions or {}
    character.professions[profession.professionID] = {
        name = profession.professionName,
        readAt = time(),
        recipes = recipes,
    }
    ns.Publish("CRAFTS_CHANGED")
end

local function RequestRead()
    ns.Debounce("readProfession", READ_DELAY_SECONDS, ReadOpenProfession)
end

ns.OnEvent("TRADE_SKILL_SHOW", RequestRead)
ns.OnEvent("TRADE_SKILL_LIST_UPDATE", RequestRead)
ns.OnEvent("NEW_RECIPE_LEARNED", RequestRead)

-- Whether any character's professions were read yet.
---@param characterKey? string
---@return boolean
function Crafting.HasRecipes(characterKey)
    for key, character in pairs(ns.db.characters) do
        if (not characterKey or key == characterKey) and character.professions and next(character.professions) then
            return true
        end
    end
    return false
end

-- Analysis -------------------------------------------------------------------------

-- What a character can use to craft: their bags and bank, and the warband bank. Bound
-- components count, since they still serve a craft.
local function HeldByCharacter(stockRows, characterKey)
    local held = {}
    for itemID, row in pairs(stockRows) do
        local own = row.characters[characterKey] or {}
        local quantity = (own.bags or 0) + (own.bank or 0) + row.warband
        if quantity > 0 then
            held[itemID] = quantity
        end
    end
    return held
end

local function SlotHeld(held, slot)
    local total = 0
    for _, itemID in ipairs(slot.tiers) do
        total = total + (held[itemID] or 0)
    end
    return total
end

-- One recipe for one crafter: how many crafts the stock allows, and what one is missing.
local function Analyze(recipe, held)
    local possible, missing, components, holdsSome = nil, {}, {}, false
    for _, slot in ipairs(recipe.slots) do
        local have = SlotHeld(held, slot)
        holdsSome = holdsSome or have > 0
        table.insert(components, { itemID = slot.tiers[1], held = have, quantity = slot.quantity })
        local crafts = math.floor(have / slot.quantity)
        possible = possible and math.min(possible, crafts) or crafts
        if have < slot.quantity then
            table.insert(missing, { itemID = slot.tiers[1], tiers = slot.tiers, quantity = slot.quantity - have })
        end
    end
    return possible or 0, missing, components, holdsSome
end

-- What buying the missing components of one craft costs, or nil when a price is unknown.
local function MissingCost(missing)
    local total = 0
    for _, item in ipairs(missing) do
        local unit = ns.Stats.GetUnitPrice(item.itemID)
        if not unit then
            return nil
        end
        item.unitPrice = unit
        total = total + unit * item.quantity
    end
    return total
end

-- One row per recipe, for one character or the whole account, where a recipe known to
-- several characters goes to the one who can craft it the most:
-- { recipeID, name, itemID, outputQuantity, slots, crafter, crafters, possible, components
--   ({ itemID, held, quantity } per slot), missing, missingCost, holdsSome, cost, sale, gain,
--   margin, totalGain }.
---@param characterKey? string
---@return TradingEssentials.CraftRow[]
function Crafting.GetRows(characterKey)
    local stockRows = {}
    for _, row in ipairs(ns.Stockpile.GetRows(nil, true)) do
        stockRows[row.itemID] = row
    end
    local rowsByRecipe, heldByCharacter = {}, {}
    for key, character in pairs(ns.db.characters) do
        if (not characterKey or key == characterKey) and character.professions then
            for _, profession in pairs(character.professions) do
                for recipeID, recipe in pairs(profession.recipes) do
                    heldByCharacter[key] = heldByCharacter[key] or HeldByCharacter(stockRows, key)
                    local possible, missing, components, holdsSome = Analyze(recipe, heldByCharacter[key])
                    local row = rowsByRecipe[recipeID]
                    if not row then
                        row = {
                            recipeID = recipeID,
                            name = recipe.name,
                            itemID = recipe.outputItemID,
                            outputItemID = recipe.outputItemID,
                            outputQuantity = recipe.outputQuantity,
                            slots = recipe.slots,
                            crafters = {},
                        }
                        rowsByRecipe[recipeID] = row
                    end
                    row.crafters[#row.crafters + 1] = key
                    local better = not row.crafter
                        or possible > row.possible
                        or (possible == row.possible and key < row.crafter)
                    if better then
                        row.crafter, row.possible, row.missing, row.holdsSome = key, possible, missing, holdsSome
                        row.components = components
                    end
                end
            end
        end
    end

    local rows = {}
    for _, row in pairs(rowsByRecipe) do
        table.sort(row.crafters)
        ns.RememberItem(row.itemID)
        row.cost, row.sale, row.gain = ns.Shopping.GetEconomics(row)
        row.margin = row.gain and row.cost and row.cost > 0 and row.gain / row.cost or nil
        row.totalGain = row.gain and row.possible > 0 and row.gain * row.possible or nil
        row.missingCost = MissingCost(row.missing)
        rows[#rows + 1] = row
    end
    return rows
end

-- Whether a row is shown under a filter: "ready" can be crafted now, "short" lacks some
-- of its components but holds others, "all" is every recipe.
---@param row TradingEssentials.CraftRow
---@param filter "ready"|"short"|"all"
---@return boolean
function Crafting.MatchesFilter(row, filter)
    if filter == "ready" then
        return row.possible > 0
    elseif filter == "short" then
        return row.possible == 0 and row.holdsSome
    end
    return true
end

-- A craft that earns something. One with no known gain is not, until a price is known.
---@param row TradingEssentials.CraftRow
---@return boolean
function Crafting.IsProfitable(row)
    return row.gain ~= nil and row.gain > 0
end

---@return boolean
function Crafting.IsUnprofitableShown()
    return ns.db.ui.showUnprofitable == true
end

---@param shown boolean
function Crafting.SetUnprofitableShown(shown)
    ns.db.ui.showUnprofitable = shown or nil
    ns.Publish("CRAFTS_CHANGED")
end
