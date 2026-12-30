local ADDON, ns = ...
local L = ns.L

-- Farm Coach: your zones ranked by what they paid across all characters,
-- your pace against your usual rate in the current zone, and a nudge to a
-- better spot when the current one dries up.
local Coach = {}
ns.Coach = Coach

local MIN_TIME = 600        -- a zone needs 10 minutes of history to be ranked
local SLOW = -0.4           -- 40% below usual counts as drying up
local MIN_IN_ZONE = 15 * 60 -- only nudge after 15 minutes in the current lap
local LEVEL_RANGE = 4       -- for XP, only suggest zones near your level
local COACH_ICON = "Interface\\Icons\\INV_Misc_Spyglass_03"

local cache, cacheVersion = nil, -1

-- Zone stats merged over every character's all-time data.
function Coach:Zones()
    if cacheVersion == ns.dataVersion and cache then return cache end
    local merged = {}
    for _, c in pairs(ns.db.chars) do
        for zone, z in pairs(c.allTime and c.allTime.zones or {}) do
            local m = merged[zone]
            if not m then
                m = { zone = zone, t = 0, copper = 0, value = 0, xp = 0, kills = 0, lvlSec = 0, xpMob = 0, xpQuest = 0, quests = 0 }
                merged[zone] = m
            end
            m.t = m.t + z.t
            m.copper = m.copper + z.copper
            m.value = m.value + z.value
            m.xp = m.xp + z.xp
            m.kills = m.kills + z.kills
            m.lvlSec = m.lvlSec + (z.lvlSec or 0)
            m.xpMob = m.xpMob + (z.xpMob or 0)
            m.xpQuest = m.xpQuest + (z.xpQuest or 0)
            m.quests = m.quests + (z.quests or 0)
        end
    end
    for _, m in pairs(merged) do
        if m.t > 0 then
            m.gph = (m.copper + m.value) / m.t * 3600
            m.xph = m.xp / m.t * 3600
            m.kph = m.kills / m.t * 3600
            m.level = m.lvlSec > 0 and m.lvlSec / m.t or nil
        end
    end
    cache, cacheVersion = merged, ns.dataVersion
    return merged
end

-- Ranked zones with enough history, best gold per hour first.
function Coach:Ranked()
    local rows = {}
    for _, m in pairs(self:Zones()) do
        if m.t >= MIN_TIME then rows[#rows + 1] = m end
    end
    table.sort(rows, function(a, b) return a.gph > b.gph end)
    return rows
end

local function AtMaxLevel()
    local maxLevel = GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion()
    local level = UnitLevel("player")
    return maxLevel and not ns.IsSecret(level) and level >= maxLevel
end

-- Your pace in the current zone: { ratio, usual, trend, zone } or nil.
function Coach:Pace(session)
    if not session then return nil end
    local zone = ns.CurrentZone()
    local usual = self:Zones()[zone]
    if not usual or usual.t < MIN_TIME or not usual.gph or usual.gph <= 0 then return nil end
    local r = ns.Rates(session, true)
    if not r.trendPerHour then return nil end
    return { ratio = r.trendPerHour / usual.gph - 1, usual = usual.gph, trend = r.trendPerHour, zone = zone }
end

function Coach:PaceText(session)
    local p = self:Pace(session)
    if not p then return nil end
    local pct = math.floor(p.ratio * 100 + 0.5)
    local color = pct >= 0 and "|cff5cd68c+" or (p.ratio <= SLOW and "|cfff07373" or "|cffffc23d")
    return color .. pct .. "%|r", p
end

-- Best other zone: by gold, or by XP near your level while leveling.
function Coach:Suggestion(exceptZone)
    local level = UnitLevel("player")
    local leveling = not AtMaxLevel()
    local best
    for _, m in ipairs(self:Ranked()) do
        if m.zone ~= exceptZone then
            local fits = not leveling or not m.level or ns.IsSecret(level) or math.abs(m.level - level) <= LEVEL_RANGE
            if fits then
                if leveling then
                    if not best or m.xph > best.xph then best = m end
                elseif not best or m.gph > best.gph then
                    best = m
                end
            end
        end
    end
    return best, leveling
end

-- Called once a minute: nudge once per lap when the spot dries up.
function Coach:Check(session)
    if not session or not ns.db.settings.coach.alerts then return end
    local lap = session.laps and session.laps[#session.laps]
    if not lap or lap.coached then return end
    local inLap = ns.LiveElapsed(session) - lap.start.e
    if inLap < MIN_IN_ZONE then return end
    local p = self:Pace(session)
    if not p or p.ratio > SLOW then return end
    local best, leveling = self:Suggestion(p.zone)
    lap.coached = true
    local sub
    if best then
        sub = L["Try "] .. best.zone .. ": "
            .. (leveling and (ns.FormatNumber(best.xph) .. " xp/h") or (ns.FormatMoney(best.gph) .. "/h")) .. L[" for you"]
    else
        sub = L["Your usual here is "] .. ns.FormatMoney(p.usual) .. "/h"
    end
    ns.Alerts:Toast({
        icon = COACH_ICON, color = ns.UI.C.warn,
        title = L["This spot is drying up  "] .. math.floor(p.ratio * 100 + 0.5) .. "%",
        sub = sub,
    })
end

local MIN_QUESTS, MIN_KILLS = 3, 10

-- Questing or grinding in a zone: { questShare, perQuest, perKill, killsPerQuest, minutesPerQuest }
function Coach:QuestOrGrind(zone)
    local m = self:Zones()[zone or ns.CurrentZone()]
    if not m or m.quests < MIN_QUESTS or m.kills < MIN_KILLS or m.xpMob <= 0 then return nil end
    local r = {
        questShare = m.xpQuest / math.max(1, m.xpQuest + m.xpMob),
        perQuest = m.xpQuest / m.quests,
        perKill = m.xpMob / m.kills,
    }
    r.killsPerQuest = r.perQuest / r.perKill
    -- How long those kills take at your kill speed here.
    if m.kph and m.kph > 0 then r.minutesPerQuest = r.killsPerQuest / m.kph * 60 end
    return r
end

-- One line of advice, or nil without enough data.
function Coach:QuestOrGrindText(zone)
    local q = self:QuestOrGrind(zone)
    if not q then return nil end
    local text = L["1 quest = "] .. math.floor(q.killsPerQuest + 0.5) .. L[" kills"]
    if q.minutesPerQuest then text = text .. L[" (about "] .. math.floor(q.minutesPerQuest + 0.5) .. L[" min of grinding)"] end
    text = text .. "  ·  " .. L["quests give "] .. ns.FormatPercent(q.questShare) .. L[" of your XP here"]
    return text, q
end

-- Rows for the "Coach" list.
function Coach:Rows()
    local here = ns.CurrentZone()
    local level = UnitLevel("player")
    local rows = {}
    for i, m in ipairs(self:Ranked()) do
        local near = m.level and not ns.IsSecret(level) and math.abs(m.level - level) <= LEVEL_RANGE
        rows[#rows + 1] = {
            name = "#" .. i .. "  " .. m.zone .. (m.zone == here and L["  |cff5cd68chere|r"] or "")
                .. (m.level and (L["  |cff8c94a6lv "] .. math.floor(m.level + 0.5) .. "|r") or ""),
            icon = "Interface\\Icons\\INV_Misc_Map_01",
            countText = (ns.FormatNumber(m.xph / 1000) .. "k xp/h"),
            valueText = ns.FormatMoney(m.gph) .. "|cff8c94a6/h|r",
            tip = {
                { L["Time farmed"], ns.FormatDuration(m.t) },
                { L["Kills / hour"], ns.FormatNumber(m.kph) },
                { L["Experience / hour"], ns.FormatNumber(m.xph) },
                { L["Average level"], m.level and string.format("%.1f", m.level) or "-" },
                { L["Good for your level"], near and "yes" or (m.level and "no" or "-") },
            },
        }
    end
    return rows
end
