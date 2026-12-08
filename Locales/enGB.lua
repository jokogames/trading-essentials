if GetLocale() ~= "enGB" then
    return
end

---@class TradingEssentials
local ns = select(2, ...)

-- Same words as the keys: only the order of day and month differs.
ns.Translation = {
    ["%m/%d"] = "%d/%m",
}
