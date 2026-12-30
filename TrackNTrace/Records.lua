local ADDON, ns = ...
local L = ns.L

-- Personal records: best rates per session, biggest drop, and the fastest
-- time per level across all characters.
local R = {}
ns.Records = R

local MIN_ELAPSED = 900 -- rates from sessions shorter than 15 minutes are noise
local TROPHY = "Interface\\Icons\\INV_Misc_Trophy_Gold"

R.DEFS = {
    gph = { label = L["Gold per hour"], money = true },
    xph = { label = L["XP per hour"] },
    kph = { label = L["Kills per hour"] },
    drop = { label = L["Biggest drop"], money = true },
}

function R:Init()
    local c = ns.char
    c.records = c.records or {}
    c.levelTimes = c.levelTimes or {}
    ns.db.levelBest = ns.db.levelBest or {}
    -- Time on the current level only counts from a level-up we saw.
    local level = UnitLevel("player")
    if not c.levelMark or c.levelMark.level ~= level then
        c.levelMark = { level = level, at = c.allTime.elapsed, partial = true }
    end
end

local function Format(key, v)
    if R.DEFS[key].money then return ns.FormatMoney(v) end
    return ns.FormatNumber(v)
end
R.Format = Format

local function Announce(title, sub, color)
    ns.Alerts:Toast({ icon = TROPHY, title = L["|cffffc23dNew record:|r "] .. title, sub = sub, color = color })
end

-- Checks a session's rates. A record held by an earlier session that this
-- one beats is announced once; first-ever values are set quietly.
function R:CheckRates(s, announce)
    if not s or not ns.char then return end
    local live = s == ns.char.session
    local elapsed = live and ns.LiveElapsed(s) or s.elapsed
    if elapsed < MIN_ELAPSED then return end
    local r = ns.Rates(s, live)
    local recs = ns.char.records
    local values = { gph = r.goldPerHour, xph = r.xpPerHour, kph = r.killsPerHour }
    for key, value in pairs(values) do
        if value and value > 0 then
            local cur = recs[key]
            if not cur or value > cur.v then
                local id = s.id or s.startTime
                local beaten = cur and cur.session ~= id
                recs[key] = { v = value, t = time(), session = id, prev = beaten and cur.v or (cur and cur.prev) }
                if beaten then
                    s.records = s.records or {}
                    s.records[key] = true
                    if announce then
                        Announce(R.DEFS[key].label .. "  " .. Format(key, value), L["previous best "] .. Format(key, cur.v))
                    end
                end
            end
        end
    end
end

function R:CheckDrop(link, unit)
    if not ns.char or not unit or unit <= 0 then return end
    local recs = ns.char.records
    local cur = recs.drop
    if cur and unit <= cur.v then return end
    recs.drop = { v = unit, link = link, t = time(), prev = cur and cur.v }
    if cur then
        local s = ns.char.session
        if s then
            s.records = s.records or {}
            s.records.drop = true
        end
        local quality = ns.Quality(link)
        local r, g, b = ns.UI.QualityColor(quality)
        local _, _, _, _, icon = C_Item.GetItemInfoInstant(link)
        ns.Alerts:Toast({
            icon = icon, color = { r, g, b },
            title = L["|cffffc23dNew record:|r "] .. (link:gsub("[%[%]]", "")),
            sub = L["Biggest drop ever  ·  "] .. ns.FormatMoney(unit) .. L["  (was "] .. ns.FormatMoney(cur.v) .. ")",
            item = { link = link },
        })
    end
end

-- Time per level, compared across all characters on the account.
function R:LevelUp(level)
    local c = ns.char
    local mark = c.levelMark
    local now = c.allTime.elapsed + (c.allTime.pending or 0)
    if mark and mark.level == level - 1 and not mark.partial then
        local secs = now - mark.at
        if secs > 0 then
            c.levelTimes[mark.level] = secs
            local best = ns.db.levelBest[mark.level]
            if not best or secs < best.secs then
                ns.db.levelBest[mark.level] = { secs = secs, char = ns.charKey, t = time() }
                if best then
                    local s = c.session
                    if s then
                        s.records = s.records or {}
                        s.records.level = true
                    end
                    Announce(L["level "] .. mark.level .. L[" in "] .. ns.FormatDuration(secs),
                        L["fastest on any character  ·  was "] .. ns.FormatDuration(best.secs))
                end
            end
        end
    end
    c.levelMark = { level = level, at = now }
end

-- Rows for the "Best" list: { name, countText, valueText, tip }
function R:Rows()
    local rows = {}
    local recs = ns.char.records
    for _, key in ipairs({ "gph", "xph", "kph" }) do
        local rec = recs[key]
        if rec then
            rows[#rows + 1] = {
                name = R.DEFS[key].label, icon = TROPHY,
                countText = date("%d.%m.", rec.t), valueText = Format(key, rec.v),
                tip = { { L["Set on"], date("%d.%m.%Y %H:%M", rec.t) }, { L["Previous"], rec.prev and Format(key, rec.prev) or "-" } },
            }
        end
    end
    if recs.drop then
        local _, _, _, _, icon = C_Item.GetItemInfoInstant(recs.drop.link)
        rows[#rows + 1] = {
            name = (recs.drop.link:gsub("[%[%]]", "")), icon = icon, link = recs.drop.link,
            countText = date("%d.%m.", recs.drop.t), valueText = ns.FormatMoney(recs.drop.v),
        }
    end
    -- Fastest levels on this character, newest first.
    local levels = {}
    for level in pairs(ns.char.levelTimes) do levels[#levels + 1] = level end
    table.sort(levels, function(a, b) return a > b end)
    for i = 1, math.min(8, #levels) do
        local level = levels[i]
        local secs = ns.char.levelTimes[level]
        local best = ns.db.levelBest[level]
        local isBest = best and best.char == ns.charKey and best.secs == secs
        rows[#rows + 1] = {
            name = L["Level "] .. level .. (isBest and L["  |cffffc23dbest|r"] or ""), icon = "Interface\\Icons\\Spell_Holy_Heal",
            countText = best and not isBest and (L["best "] .. ns.FormatDuration(best.secs)) or "",
            valueText = ns.FormatDuration(secs),
            tip = best and { { L["Fastest on account"], ns.FormatDuration(best.secs) }, { L["By"], best.char or "?" } } or nil,
        }
    end
    return rows
end
