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
    -- Never cut the line itself (it may end in an item link): shorten or drop the signature.
    if #line + #tail > MAX_LEN and mode == "url" then tail = " - Track'n'Trace" end
    if #line + #tail > MAX_LEN then tail = "" end
    -- Too long even unsigned: drop whole " | " parts from the end.
    while #line > MAX_LEN and line:find(" | ") do line = line:match("^(.*) | ") end
    -- Last resort: remove links, then cut.
    if #line > MAX_LEN then line = line:gsub("|c%x%x%x%x%x%x%x%x|H.-|h|r", ""):gsub("|H.-|h", ""):sub(1, MAX_LEN) end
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

-- Session line: time, kills, earnings, rates and the best drop.
function A:SessionLine(s)
    return (ns.Report:ChatLine(s):gsub("^Track'n'Trace: ", L["Session"] .. " "))
end

-- PvP totals outside a match.
function A:PvPLine(s)
    local hph = ns.PvP:HonorPerHour(s)
    local parts = {
        L["PvP"] .. " " .. ns.FormatNumber(s.hk or 0) .. " " .. L["HK"],
        ns.FormatNumber(s.pvpKills or 0) .. " " .. L["KB"],
        ns.FormatNumber(s.honor or 0) .. " " .. L["honor"] .. (hph and (" (" .. ns.FormatNumber(hph) .. L["/h"] .. ")") or ""),
        L["W-L"] .. " " .. (s.bgWins or 0) .. "-" .. (s.bgLosses or 0),
    }
    return table.concat(parts, " | ")
end

-- Shift- or alt-click on the HUD or the PvP counter: post right now.
-- pvp: the click came from the PvP counter.
local lastPost = -100
function A:PostNow(pvp)
    if GetTime() - lastPost < 5 then return end
    local c = ns.char
    local line
    if ns.PvP.match then
        line = self:MatchLine(ns.PvP.match)
    elseif pvp then
        line = self:PvPLine(c.session or c.allTime)
    elseif c.session then
        line = self:SessionLine(c.session)
    else
        ns.Print(L["No active session"])
        return
    end
    if self:Send(line) then
        lastPost = GetTime()
    else
        ns.Print(L["not in a group: "] .. line)
    end
end

function A:Run(run)
    if ns.db.settings.announce.dungeon then self:Send(self:RunLine(run)) end
end

function A:Match(m)
    if m.announced then return end
    m.announced = true
    if ns.db.settings.announce.pvp then self:Send(self:MatchLine(m)) end
end
