local ADDON, ns = ...
local L = ns.L

-- Adds kill and drop stats to mob and item tooltips.
local T = {}
ns.Tooltips = T

local MIN_CORPSES = 3 -- drop rates from fewer corpses are just noise

local function Enabled()
    local s = ns.db.settings.tooltips
    return ns.char and s.enabled and (not s.shift or IsShiftKeyDown())
end

local function Line(tooltip, label, value)
    tooltip:AddDoubleLine(label, value, 0.6, 0.6, 0.6, 1, 1, 1)
end

local function MobLines(tooltip, name)
    local stats = ns.char.allTime
    local kills = stats.mobs[name]
    if not kills or ns.db.settings.ignoredMobs[name] then return end
    local m = stats.mobLoot[name] or { corpses = 0, copper = 0, value = 0, drops = {} }
    local value = m.copper + m.value
    tooltip:AddLine(" ")
    tooltip:AddDoubleLine("Track'n'Trace", ns.FormatNumber(kills) .. L[" kills"], 1, 0.76, 0.24, 1, 1, 1)
    if value > 0 then Line(tooltip, L["Value per kill"], ns.FormatMoney(value / kills)) end
    if m.corpses > 0 then Line(tooltip, L["Empty corpses"], ns.FormatPercent(math.max(0, 1 - m.corpses / kills))) end
    local x = stats.mobXP[name]
    if x and x.n > 0 then
        local per = x.xp / x.n
        local left = UnitXPMax("player") - UnitXP("player")
        Line(tooltip, L["XP per kill"], ns.FormatNumber(per)
            .. ((not ns.IsSecret(left) and left > 0) and ("  ·  " .. ns.FormatNumber(math.ceil(left / per)) .. L[" to level"]) or ""))
    end
    if m.corpses >= MIN_CORPSES then
        for _, d in ipairs(ns.UI.TopDrops(m.drops, m.corpses, 3)) do
            Line(tooltip, d.name, ns.FormatPercent(d.rate))
        end
    end
end

-- itemID -> looted count, rebuilt when data changes.
local counts, countsVersion = {}, -1
local function LootedCount(id)
    if countsVersion ~= ns.dataVersion then
        wipe(counts)
        for link, n in pairs(ns.char.allTime.items) do
            local itemID = C_Item.GetItemInfoInstant(link)
            if itemID then counts[itemID] = (counts[itemID] or 0) + n end
        end
        countsVersion = ns.dataVersion
    end
    return counts[id]
end

local function BestSource(id)
    local bestName, bestRate
    for name, m in pairs(ns.char.allTime.mobLoot) do
        local n = m.drops and m.drops[id]
        if n and m.corpses >= MIN_CORPSES then
            local rate = n / m.corpses
            if not bestRate or rate > bestRate then bestName, bestRate = name, rate end
        end
    end
    return bestName, bestRate
end

local function ItemLines(tooltip, id)
    local looted = LootedCount(id)
    if not looted then return end
    tooltip:AddLine(" ")
    tooltip:AddDoubleLine("Track'n'Trace", L["looted "] .. ns.FormatNumber(looted) .. "x", 1, 0.76, 0.24, 1, 1, 1)
    local name, rate = BestSource(id)
    if name then Line(tooltip, name, ns.FormatPercent(rate) .. L[" drop rate"]) end
end

function T:Init()
    if not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum.TooltipDataType) then return end
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip)
        if tooltip ~= GameTooltip or not Enabled() then return end
        local _, unit = tooltip:GetUnit()
        if not unit or ns.IsSecret(unit) then return end
        local isPlayer = UnitIsPlayer(unit)
        if ns.IsSecret(isPlayer) or isPlayer then return end
        local name = UnitName(unit)
        if not name or ns.IsSecret(name) then return end
        MobLines(tooltip, name)
    end)
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        if tooltip ~= GameTooltip or not Enabled() then return end
        local id = data and data.id
        if not id or ns.IsSecret(id) then return end
        ItemLines(tooltip, id)
    end)
end
