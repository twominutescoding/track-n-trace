local ADDON, ns = ...
local L = ns.L

-- Group chat line at the end of a dungeon run or a battleground/arena match,
-- optionally signed with the addon's name or link.
local A = {}
ns.Announce = A

A.URL = "github.com/twominutescoding/track-n-trace"
local MAX_LEN = 255

local function Plain(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""))
end

-- Instance group first (dungeon finder, battlegrounds), then raid, then party.
function A:Channel()
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE or 2) then return "INSTANCE_CHAT" end
    if IsInRaid() then return "RAID" end
    if IsInGroup() then return "PARTY" end
end

function A:Sign(line)
    local mode = ns.db.settings.announce.sign
    local tail = (mode == "url" and (" - Track'n'Trace: " .. self.URL)) or (mode == "name" and " - Track'n'Trace") or ""
    if #line + #tail > MAX_LEN then line = line:sub(1, MAX_LEN - #tail) end
    return line .. tail
end

function A:RunLine(run)
    local parts = {
        (run.name or "?") .. L[": done in "] .. ns.FormatDuration(run.elapsed),
        ns.FormatNumber(run.kills) .. L[" kills"],
        Plain(ns.FormatMoney(run.copper + run.loot)) .. L[" earned"],
    }
    if run.xp and run.xp > 0 then parts[#parts + 1] = ns.FormatNumber(run.xp) .. " xp" end
    return table.concat(parts, " | ")
end

function A:MatchLine(m)
    local result = m.result and Plain(ns.PvP.RESULT_TEXT[m.result]) or nil
    local parts = {
        m.name .. ": " .. (result and (result .. L[" in "]) or "") .. ns.FormatDuration(m.elapsed or (time() - m.t)),
        ns.FormatNumber(m.hk) .. " " .. L["HK"],
        ns.FormatNumber(m.pvpKills) .. " " .. L["KB"],
        ns.FormatNumber(m.pvpDeaths) .. " " .. L["deaths"],
    }
    if m.honor > 0 then parts[#parts + 1] = ns.FormatNumber(m.honor) .. " " .. L["honor"] end
    return table.concat(parts, " | ")
end

-- Sends when the matching setting is on and there is a group to send to.
-- Returns true if the line went out.
function A:Send(line)
    local channel = self:Channel()
    if not channel then return false end
    local ok = pcall(C_ChatInfo.SendChatMessage, self:Sign(line), channel)
    return ok
end

function A:Run(run)
    if ns.db.settings.announce.dungeon then self:Send(self:RunLine(run)) end
end

function A:Match(m)
    if m.announced then return end
    m.announced = true
    if ns.db.settings.announce.pvp then self:Send(self:MatchLine(m)) end
end
