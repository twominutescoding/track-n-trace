local ADDON, ns = ...
local L = ns.L

local requested = {}

-- Vendor sell price in copper, or nil while the item isn't cached yet
-- (GET_ITEM_INFO_RECEIVED triggers a refresh once it is).
function ns.VendorPrice(link)
    local name, _, _, _, _, _, _, _, _, _, sellPrice = C_Item.GetItemInfo(link)
    if not name then
        local id = C_Item.GetItemInfoInstant(link)
        if id and not requested[id] then
            requested[id] = true
            C_Item.RequestLoadItemDataByID(id)
        end
        return nil
    end
    return sellPrice or 0
end

function ns.AuctionSource()
    if Auctionator and Auctionator.API and Auctionator.API.v1
        and Auctionator.API.v1.GetAuctionPriceByItemLink then
        return "Auctionator"
    end
    if TSM_API and TSM_API.GetCustomPriceValue and TSM_API.ToItemString then
        return "TSM"
    end
    if AucAdvanced and AucAdvanced.API and AucAdvanced.API.GetMarketValue then
        return "Auctioneer"
    end
    if OEMarketInfo then
        return "Oribos Exchange"
    end
end

-- Raw auction price, ignoring prices older than the stale limit.
function ns.AuctionPrice(link)
    local source = ns.AuctionSource()
    local ok, price
    if source == "Auctionator" then
        local api = Auctionator.API.v1
        ok, price = pcall(api.GetAuctionPriceByItemLink, ADDON, link)
        local stale = ns.db.settings.price.staleDays
        if ok and price and stale and stale > 0 and api.GetAuctionAgeByItemLink then
            local okAge, age = pcall(api.GetAuctionAgeByItemLink, ADDON, link)
            if okAge and type(age) == "number" and age > stale then price = nil end
        end
    elseif source == "TSM" then
        ok, price = pcall(function()
            return TSM_API.GetCustomPriceValue("dbminbuyout", TSM_API.ToItemString(link))
        end)
    elseif source == "Auctioneer" then
        ok, price = pcall(AucAdvanced.API.GetMarketValue, link)
    elseif source == "Oribos Exchange" then
        ok, price = pcall(function()
            local t = {}
            OEMarketInfo(link, t)
            return t.market or t.region
        end)
    end
    if ok and type(price) == "number" and price > 0 then return price end
end

-- Disenchant value; only TSM exposes one.
function ns.DisenchantPrice(link)
    if not (TSM_API and TSM_API.GetCustomPriceValue and TSM_API.ToItemString) then return nil end
    local ok, price = pcall(function()
        return TSM_API.GetCustomPriceValue("destroy", TSM_API.ToItemString(link))
    end)
    if ok and type(price) == "number" and price > 0 then return price end
end

-- Per-unit value under the current price settings, plus vendor and AH
-- (after cut) prices; nil when nothing is known yet.
function ns.ItemValue(link)
    local p = ns.db.settings.price
    local id = C_Item.GetItemInfoInstant(link)
    local rule = id and ns.db.settings.itemRules[id]
    local vendor = ns.VendorPrice(link)
    if type(rule) == "number" then return rule, vendor, nil end

    local ah
    if rule ~= "vendor" and p.mode ~= "vendor" then
        ah = ns.AuctionPrice(link)
        if ah and p.ahCut then ah = math.floor(ah * 0.95) end
    end
    if rule == "exclude" then return 0, vendor, ah end
    local de = (p.disenchant and rule ~= "vendor" and p.mode ~= "vendor") and ns.DisenchantPrice(link) or nil
    if vendor == nil and ah == nil and de == nil then return nil end

    local best
    if p.mode == "low" and ah then
        best = (vendor and vendor > 0) and math.min(ah, vendor) or ah
    else
        best = math.max(vendor or 0, ah or 0, de or 0)
    end
    return best, vendor, ah
end

function ns.IsGear(link)
    local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(link)
    return classID == Enum.ItemClass.Weapon or classID == Enum.ItemClass.Armor
end

function ns.Quality(link)
    local q = C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(link)
    if q == nil then q = select(3, C_Item.GetItemInfo(link)) end
    return q
end

-- "/tnt price <item link> 12g 50s | vendor | exclude | clear"
function ns.SetPriceRule(text)
    local link = text:match("(|c.-|h|r)") or text:match("(|H.-|h.-|h)")
    local id = link and C_Item.GetItemInfoInstant(link) or tonumber(text:match("^(%d+)"))
    if not id then
        ns.Print("usage: /tnt price <shift-click item> <12g 50s | vendor | exclude | clear>")
        return
    end
    local rest = (link and text:gsub("|c.-|h|r", "") or text:gsub("^%d+", "")):lower()
    local rules = ns.db.settings.itemRules
    if rest:find("clear") then
        rules[id] = nil
    elseif rest:find("vendor") then
        rules[id] = "vendor"
    elseif rest:find("exclude") then
        rules[id] = "exclude"
    else
        local g = tonumber(rest:match("(%d+)%s*g")) or 0
        local s = tonumber(rest:match("(%d+)%s*s")) or 0
        local c = tonumber(rest:match("(%d+)%s*c")) or 0
        if g + s + c == 0 then g = tonumber(rest:match("(%d+%.?%d*)")) or 0 end
        rules[id] = math.floor(g * 10000 + s * 100 + c)
    end
    ns.Print(L["price rule for "] .. (link or ("item " .. id)) .. ": " .. tostring(rules[id] and
        (type(rules[id]) == "number" and ns.FormatMoney(rules[id]) or rules[id]) or "automatic"))
    ns.Changed()
end

-- Cycles an item through automatic -> vendor only -> excluded.
function ns.CycleItemRule(link)
    local id = C_Item.GetItemInfoInstant(link)
    if not id then return end
    local rules = ns.db.settings.itemRules
    local cur = rules[id]
    if cur == nil then rules[id] = "vendor"
    elseif cur == "vendor" then rules[id] = "exclude"
    else rules[id] = nil end
    ns.Changed()
    return rules[id]
end

-- Totals and a value-sorted item list for one stats table. Cached for a few
-- seconds because the HUD, both windows and the tooltip all ask every second.
local cache = setmetatable({}, { __mode = "k" })

function ns.Summarize(stats)
    local key = ns.dataVersion .. ":" .. math.floor(GetTime() / 5)
    local hit = cache[stats]
    if hit and hit.key == key then return hit.sum end
    local sum = ns.ComputeSummary(stats)
    cache[stats] = { key = key, sum = sum }
    return sum
end

function ns.ComputeSummary(stats)
    local sum = { gearValue = 0, otherValue = 0, gearCount = 0, otherCount = 0, list = {}, quality = {} }
    for link, count in pairs(stats.items) do
        local unit, vendor, ah = ns.ItemValue(link)
        if unit == nil then sum.pending = true end
        local gear = ns.IsGear(link)
        local total = (unit or 0) * count
        local q = ns.Quality(link)
        if q then sum.quality[q] = (sum.quality[q] or 0) + count end
        if gear then
            sum.gearValue = sum.gearValue + total
            sum.gearCount = sum.gearCount + count
        else
            sum.otherValue = sum.otherValue + total
            sum.otherCount = sum.otherCount + count
        end
        sum.list[#sum.list + 1] = {
            link = link, count = count, unit = unit, total = total,
            vendor = vendor, ah = ah, gear = gear, quality = q,
        }
    end
    table.sort(sum.list, function(a, b)
        if a.total ~= b.total then return a.total > b.total end
        return a.link < b.link
    end)
    -- Finished sessions keep the loot value they ended with.
    if stats.final then
        sum.gearValue, sum.otherValue = stats.final.gearValue, stats.final.otherValue
    end
    sum.total = stats.copper + sum.gearValue + sum.otherValue
    return sum
end

---------------------------------------------------------------------------
-- Rates
---------------------------------------------------------------------------

-- Per-hour rate; nil for the first minute, and the first 5 minutes are
-- smoothed so one lucky early drop doesn't show a huge rate.
function ns.PerHour(value, elapsed)
    if not elapsed or elapsed < 60 then return nil end
    return value / math.max(elapsed, 300) * 3600
end

local TREND_BUCKETS = 3 -- last 15 minutes

function ns.Rates(stats, live)
    local sum = ns.Summarize(stats)
    local elapsed = live and ns.LiveElapsed(stats) or stats.elapsed
    local r = {
        sum = sum,
        elapsed = elapsed,
        goldPerHour = ns.PerHour(sum.total, elapsed),
        coinPerHour = ns.PerHour(stats.copper, elapsed),
        xpPerHour = ns.PerHour(stats.xp, elapsed),
        killsPerHour = ns.PerHour(stats.kills, elapsed),
    }
    if stats.combat and elapsed > 0 then r.combatShare = math.min(1, stats.combat / math.max(elapsed, 1)) end

    -- Trend: gold/h over the last 15 minutes of the timeline.
    if live and stats.timeline and elapsed >= ns.BUCKET then
        local cur = math.floor(stats.elapsed / ns.BUCKET) + 1
        local total, secs = 0, 0
        for i = math.max(1, cur - TREND_BUCKETS + 1), cur do
            local b = stats.timeline[i]
            if b then total = total + b.c + b.v end
            secs = secs + (i == cur and (stats.elapsed % ns.BUCKET) or ns.BUCKET)
        end
        if secs >= 60 then r.trendPerHour = total / secs * 3600 end
    end

    if stats.xpKills and stats.xpKills > 0 then
        r.xpPerKill = stats.xpMob / stats.xpKills
        r.basePerKill = (stats.xpMobBase or 0) > 0 and stats.xpMobBase / stats.xpKills or r.xpPerKill
    end

    if live then
        local maxLevel = GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion()
        local level, cur, max = UnitLevel("player"), UnitXP("player"), UnitXPMax("player")
        if not (ns.IsSecret(level) or ns.IsSecret(cur) or ns.IsSecret(max))
            and not (maxLevel and level >= maxLevel) and max > cur then
            local left = max - cur
            if r.xpPerHour and r.xpPerHour > 0 then r.levelIn = left / r.xpPerHour * 3600 end
            if r.xpPerKill and r.xpPerKill > 0 then r.killsToLevel = math.ceil(left / r.xpPerKill) end
            local rested = GetXPExhaustion and GetXPExhaustion()
            if rested and not ns.IsSecret(rested) and rested > 0 and r.basePerKill and r.basePerKill > 0 then
                r.restedKills = math.floor(rested / r.basePerKill)
            end
        end
    end
    return r
end

-- Progress toward the session goal: fraction, label and seconds left.
function ns.GoalProgress(stats, rates)
    local g = ns.db.settings.goal
    if g.kind == "off" or not stats then return nil end
    if g.kind == "gold" then
        local done = rates.sum.total
        local eta = rates.goldPerHour and rates.goldPerHour > 0 and (g.gold - done) / rates.goldPerHour * 3600
        return math.min(1, done / math.max(1, g.gold)), L["Earn "] .. ns.FormatMoney(g.gold), done < g.gold and eta or nil
    elseif g.kind == "kills" then
        local eta = rates.killsPerHour and rates.killsPerHour > 0 and (g.kills - stats.kills) / rates.killsPerHour * 3600
        return math.min(1, stats.kills / math.max(1, g.kills)), g.kills .. L[" kills"], stats.kills < g.kills and eta or nil
    elseif g.kind == "level" then
        local level, cur, max = UnitLevel("player"), UnitXP("player"), UnitXPMax("player")
        if ns.IsSecret(cur) or ns.IsSecret(max) then return nil end
        local target = g.level > level and g.level or level + 1
        local start = stats.startLevel or level
        local now = level + (max > 0 and cur / max or 0)
        local frac = (now - start) / math.max(0.01, target - start)
        local eta = (target == level + 1) and rates.levelIn or nil
        return math.max(0, math.min(1, frac)), L["Reach level "] .. target, eta
    elseif g.kind == "item" and g.itemID and g.itemCount then
        local have = ns.ItemCount(stats, g.itemID)
        local perHour = ns.PerHour(have, rates.elapsed)
        local eta = perHour and perHour > 0 and (g.itemCount - have) / perHour * 3600
        local name = g.itemLink and g.itemLink:match("%[(.-)%]") or ("item " .. g.itemID)
        return math.min(1, have / math.max(1, g.itemCount)), g.itemCount .. "x " .. name, have < g.itemCount and eta or nil
    end
end

---------------------------------------------------------------------------
-- Account-wide totals: numbers summed, tables merged
---------------------------------------------------------------------------

local SKIP = { startTime = true, startLevel = true, timeline = true, log = true, final = true, pending = true, idle = true }

local function Add(into, from)
    for k, v in pairs(from) do
        if not SKIP[k] then
            if type(v) == "number" then
                into[k] = (into[k] or 0) + v
            elseif type(v) == "table" then
                into[k] = into[k] or {}
                Add(into[k], v)
            end
        end
    end
end

function ns.MergeStats(list)
    local merged = ns.EnsureStats({})
    local start
    for _, s in ipairs(list) do
        Add(merged, s)
        if s.startTime and (not start or s.startTime < start) then start = s.startTime end
    end
    merged.startTime = start or merged.startTime
    return merged
end

local accountCache = {}
function ns.AccountStats()
    if accountCache.version == ns.dataVersion and accountCache.stats then return accountCache.stats end
    local list = {}
    for _, c in pairs(ns.db.chars) do
        if c.allTime then list[#list + 1] = c.allTime end
    end
    accountCache.version, accountCache.stats = ns.dataVersion, ns.MergeStats(list)
    return accountCache.stats
end

---------------------------------------------------------------------------
-- Per-mob economy
---------------------------------------------------------------------------

-- Rows of { name, kills, corpses, value, perKill, empty } sorted by kills.
function ns.MobRows(stats, includeIgnored)
    local rows = {}
    local ignored = ns.db.settings.ignoredMobs
    local total = 0
    for _, m in pairs(stats.mobLoot) do total = total + m.copper + m.value end
    for name, kills in pairs(stats.mobs) do
        local m = stats.mobLoot[name] or { corpses = 0, copper = 0, value = 0 }
        local value = m.copper + m.value
        local x = stats.mobXP and stats.mobXP[name]
        if not ignored[name] or includeIgnored then
            rows[#rows + 1] = {
                name = name, count = kills, corpses = m.corpses, value = value,
                perKill = kills > 0 and value / kills or 0,
                empty = kills > 0 and math.max(0, 1 - m.corpses / kills) or 0,
                drops = m.drops,
                share = total > 0 and value / total or 0,
                xpPerKill = x and x.n > 0 and x.xp / x.n or nil,
                ignored = ignored[name],
            }
        end
    end
    table.sort(rows, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.name < b.name
    end)
    return rows
end

---------------------------------------------------------------------------
-- Formatting
---------------------------------------------------------------------------

local Group = BreakUpLargeNumbers or tostring

function ns.FormatNumber(n)
    return Group(math.floor(n + 0.5))
end

function ns.FormatMoney(copper)
    if not copper then return "-" end
    local neg = copper < 0
    copper = math.floor(math.abs(copper) + 0.5)
    local g = math.floor(copper / 10000)
    local s = math.floor(copper % 10000 / 100)
    local c = copper % 100
    local G, S, C = "|cffffd24ag|r", "|cffc9ccd6s|r", "|cffe0915ac|r"
    local text
    if g > 0 then
        text = Group(g) .. G .. " " .. s .. S
    elseif s > 0 then
        text = s .. S .. " " .. c .. C
    else
        text = c .. C
    end
    return neg and ("-" .. text) or text
end

function ns.FormatDuration(sec)
    sec = math.floor(sec or 0)
    local h, m = math.floor(sec / 3600), math.floor(sec % 3600 / 60)
    if h > 0 then return string.format("%dh %02dm", h, m) end
    return string.format("%dm %02ds", m, sec % 60)
end

function ns.FormatPercent(f)
    return math.floor(f * 100 + 0.5) .. "%"
end

-- Inline colored square for font strings (safe in every font, unlike glyphs).
function ns.Swatch(r, g, b, size)
    size = size or 8
    return string.format("|TInterface\\Buttons\\WHITE8X8:%d:%d:0:0:8:8:0:8:0:8:%d:%d:%d|t",
        size, size, math.floor(r * 255), math.floor(g * 255), math.floor(b * 255))
end
