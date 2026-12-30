local ADDON, ns = ...
local L = ns.L

-- Report card shown when a session ends, with buttons to share it.
local Report = {}
ns.Report = Report

local W = 340
local PAD = 14
local ROW_H = 18
local MAX_ROWS = 11
local MIN_COMPARE = 600 -- sessions shorter than this don't count for the average

local function Plain(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""))
end

function Report:Build()
    local UI, C = ns.UI, ns.UI.C
    local f = CreateFrame("Frame", "TrackNTraceReport", UIParent)
    self.frame = f
    f:SetWidth(W)
    f:SetPoint("CENTER", 0, 80)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    tinsert(UISpecialFrames, "TrackNTraceReport")
    UI.Backdrop(f)

    local mark = UI.Tex(f, "ARTWORK", C.accent)
    mark:SetSize(3, 14)
    mark:SetPoint("TOPLEFT", PAD, -12)
    local title = UI.Text(f, 13, C.text)
    title:SetPoint("LEFT", mark, "RIGHT", 8, 0)
    title:SetText(L["Session report"])
    local close = UI.Button(f, 20, 18, false, 11)
    close:SetPoint("TOPRIGHT", -8, -9)
    close.text:SetText("x")
    close:SetScript("OnClick", function() f:Hide() end)

    self.when = UI.Text(f, 10, C.muted)
    self.when:SetPoint("TOPLEFT", PAD, -34)
    self.when:SetWidth(W - 2 * PAD)

    self.total = UI.Text(f, 20, C.text)
    self.total:SetPoint("TOPLEFT", PAD, -54)
    self.rate = UI.Text(f, 11, C.text, "RIGHT")
    self.rate:SetPoint("TOPRIGHT", -PAD, -52)
    self.vs = UI.Text(f, 10, C.muted, "RIGHT")
    self.vs:SetPoint("TOPRIGHT", -PAD, -68)

    local line = UI.Tex(f, "ARTWORK", C.border)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", PAD, -88)
    line:SetPoint("TOPRIGHT", -PAD, -88)

    self.rows = {}
    for i = 1, MAX_ROWS do
        local y = -98 - (i - 1) * ROW_H
        local l = UI.Text(f, 11, C.muted)
        l:SetPoint("TOPLEFT", PAD, y)
        local v = UI.Text(f, 11, C.text, "RIGHT")
        v:SetPoint("TOPRIGHT", -PAD, y)
        v:SetWidth(W - 2 * PAD - 100)
        self.rows[i] = { label = l, value = v }
    end

    self.buttons = {}
    local defs = {
        { L["Share to party"], function() Report:Share("group") end },
        { L["Share to guild"], function() Report:Share("GUILD") end },
        { L["Export"], function() ns.Export:Session(Report.session) end },
    }
    local bw = (W - 2 * PAD - 8) / 3
    for i, d in ipairs(defs) do
        local b = UI.Button(f, bw, 24, i == 1, 10)
        b.text:SetText(d[1])
        b:SetScript("OnClick", d[2])
        b:SetPoint("BOTTOMLEFT", PAD + (i - 1) * (bw + 4), 12)
        self.buttons[i] = b
    end
end

-- Average gold/h of earlier sessions long enough to compare.
local function AverageGPH(except)
    local total, n = 0, 0
    for _, s in ipairs(ns.char.history) do
        if s ~= except and s.elapsed >= MIN_COMPARE then
            local r = ns.Rates(s, false)
            if r.goldPerHour then
                total, n = total + r.goldPerHour, n + 1
            end
        end
    end
    return n > 0 and total / n or nil
end

local function BestMob(s)
    local best
    for _, m in ipairs(ns.MobRows(s)) do
        if m.count >= 3 and (not best or m.value > best.value) then best = m end
    end
    return best
end

local function BestLap(s)
    if not s.laps or #s.laps < 2 then return nil end
    local best, bestStats
    for i, lap in ipairs(s.laps) do
        local st = ns.LapStats(s, lap)
        if st.elapsed >= 180 and st.goldPerHour and (not bestStats or st.goldPerHour > bestStats.goldPerHour) then
            best, bestStats = i, st
        end
    end
    return best, bestStats
end

local RECORD_TEXT = { gph = "gold/h", xph = "XP/h", kph = "kills/h", drop = L["biggest drop"], level = L["fastest level"] }

function Report:Show(s)
    if not self.frame then self:Build() end
    self.session = s
    local live = s == ns.char.session
    local r = ns.Rates(s, live)
    local C = ns.UI.C

    self.when:SetText((s.label and (s.label .. "  ·  ") or "") .. date("%a %d.%m. %H:%M", s.startTime)
        .. "  ·  " .. ns.FormatDuration(r.elapsed))
    self.total:SetText(ns.FormatMoney(r.sum.total))
    self.rate:SetText(r.goldPerHour and (ns.FormatMoney(r.goldPerHour) .. L[" / hour"]) or "")
    local avg = AverageGPH(s)
    if avg and avg > 0 and r.goldPerHour then
        local diff = (r.goldPerHour - avg) / avg
        local color = diff >= 0 and "|cff5cd68c+" or "|cfff07373"
        self.vs:SetText(color .. math.floor(diff * 100 + 0.5) .. L["%|r vs your average"])
    else
        self.vs:SetText(L["first session to compare"])
    end

    local rows = {
        { L["Kills"], ns.FormatNumber(s.kills) .. (r.killsPerHour and ("  |cff8c94a6" .. ns.FormatNumber(r.killsPerHour) .. "/h|r") or "") },
        { L["Experience"], ns.FormatNumber(s.xp) .. (r.xpPerHour and ("  |cff8c94a6" .. ns.FormatNumber(r.xpPerHour) .. "/h|r") or "") },
        { L["Raw gold"], ns.FormatMoney(s.copper) },
        { L["Loot value"], ns.FormatMoney(r.sum.gearValue + r.sum.otherValue) },
    }
    if s.levels and s.levels > 0 then rows[#rows + 1] = { L["Levels"], "+" .. s.levels } end
    if s.deaths and s.deaths > 0 then rows[#rows + 1] = { L["Deaths"], s.deaths } end
    if s.bestDrop then rows[#rows + 1] = { L["Best drop"], (s.bestDrop.link:gsub("[%[%]]", "")) } end
    local mob = BestMob(s)
    if mob then rows[#rows + 1] = { L["Best mob"], mob.name .. "  |cff8c94a6" .. ns.FormatMoney(mob.perKill) .. "/kill|r" } end
    local lap, lapStats = BestLap(s)
    if lap then
        rows[#rows + 1] = { L["Best lap"], "#" .. lap .. " " .. (s.laps[lap].zone or "") .. "  |cff8c94a6" .. ns.FormatMoney(lapStats.goldPerHour) .. "/h|r" }
    end
    if s.records and next(s.records) then
        local names = {}
        for key in pairs(s.records) do names[#names + 1] = RECORD_TEXT[key] or key end
        table.sort(names)
        rows[#rows + 1] = { "|cffffc23dRecords|r", "|cffffc23d" .. table.concat(names, ", ") .. "|r" }
    end
    for i, row in ipairs(self.rows) do
        local d = rows[i]
        row.label:SetShown(d ~= nil)
        row.value:SetShown(d ~= nil)
        if d then
            row.label:SetText(d[1])
            row.value:SetText(d[2])
        end
    end
    self.frame:SetHeight(98 + math.min(#rows, MAX_ROWS) * ROW_H + 50)

    self.buttons[1]:SetEnabled(IsInGroup())
    self.buttons[1]:SetAlpha(IsInGroup() and 1 or 0.4)
    self.buttons[2]:SetEnabled(IsInGuild())
    self.buttons[2]:SetAlpha(IsInGuild() and 1 or 0.4)
    self.frame:Show()
end

-- One chat line: duration, kills, earnings, rates and the best drop.
function Report:ChatLine(s)
    local r = ns.Rates(s, s == ns.char.session)
    local parts = {
        "Track'n'Trace: " .. ns.FormatDuration(r.elapsed),
        ns.FormatNumber(s.kills) .. L[" kills"],
        Plain(ns.FormatMoney(r.sum.total)) .. L[" earned"] .. (r.goldPerHour and (" (" .. Plain(ns.FormatMoney(r.goldPerHour)) .. "/h)") or ""),
    }
    if r.xpPerHour and r.xpPerHour > 0 then parts[#parts + 1] = ns.FormatNumber(r.xpPerHour) .. " xp/h" end
    local line = table.concat(parts, " | ")
    if s.bestDrop and #line + #s.bestDrop.link < 240 then
        line = line .. L[" | best drop "] .. s.bestDrop.link
    end
    return line
end

function Report:Share(channel)
    local s = self.session
    if not s then return end
    if channel == "group" then
        if IsInGroup(LE_PARTY_CATEGORY_INSTANCE or 2) then channel = "INSTANCE_CHAT"
        elseif IsInRaid() then channel = "RAID"
        elseif IsInGroup() then channel = L["PARTY"]
        else return end
    end
    C_ChatInfo.SendChatMessage(self:ChatLine(s), channel)
end
