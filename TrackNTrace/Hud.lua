local ADDON, ns = ...
local L = ns.L

-- Mini HUD: an always-visible strip. Which fields it shows, their order,
-- horizontal or vertical layout and size are set in Settings > HUD.
-- Left-click opens the window, right-click starts/stops the session,
-- shift-right-click starts over, shift- or alt-click posts the stats to the group.
local Hud = {}
ns.Hud = Hud

local H = 34
local ROW_H = 18
local CELL_PAD = 10
local STATE_TEXT = { paused = L["paused"], afk = L["afk"], idle = L["idle"] }

-- Every field: settings label, HUD label, and a value function that
-- returns nil when the field doesn't apply right now.
Hud.FIELDS = {
    { key = "session", name = L["Session time"], label = L["SESSION"], value = function(s, r)
        local state = ns.SessionState(s)
        return ns.UI.StatusDot(state) .. " " .. (STATE_TEXT[state] or ns.FormatDuration(r.elapsed))
    end },
    { key = "gph", name = L["Gold / hour"], label = L["GOLD / H"], value = function(_, r) return r.goldPerHour and ns.FormatMoney(r.goldPerHour) or "-" end },
    { key = "trend", name = L["Last 15 minutes"], label = L["15 MIN / H"], value = function(_, r) return r.trendPerHour and ns.FormatMoney(r.trendPerHour) or nil end },
    { key = "coin", name = L["Gold / hour (coin only)"], label = L["COIN / H"], value = function(_, r) return r.coinPerHour and ns.FormatMoney(r.coinPerHour) or "-" end },
    { key = "earned", name = L["Total earned"], label = L["EARNED"], value = function(_, r) return ns.FormatMoney(r.sum.total) end },
    { key = "xph", name = L["XP / hour"], label = L["XP / H"], value = function(_, r) return r.xpPerHour and ns.FormatNumber(r.xpPerHour) or "-" end },
    { key = "levelin", name = L["Level in"], label = L["LEVEL IN"], value = function(_, r) return r.levelIn and ns.FormatDuration(r.levelIn) or "-" end },
    { key = "ktl", name = L["Kills to level"], label = L["TO LEVEL"], value = function(_, r) return r.killsToLevel and (ns.FormatNumber(r.killsToLevel) .. L[" kills"]) or nil end },
    { key = "rested", name = L["Rested lasts"], label = L["RESTED"], value = function(_, r) return r.restedKills and (r.restedKills .. L[" kills"]) or nil end },
    { key = "kills", name = L["Kills"], label = L["KILLS"], value = function(s) return ns.FormatNumber(s.kills) end },
    { key = "kph", name = L["Kills / hour"], label = L["KILLS / H"], value = function(_, r) return r.killsPerHour and ns.FormatNumber(r.killsPerHour) or "-" end },
    { key = "goal", name = L["Goal"], label = L["GOAL"], value = function(s, r)
        local frac = ns.GoalProgress(s, r)
        return frac and ns.FormatPercent(frac) or nil
    end },
    { key = "pace", name = L["Pace vs usual here"], label = L["PACE"], value = function(s) return (ns.Coach:PaceText(s)) end },
    { key = "party", name = L["Party"], label = L["PARTY"], value = function()
        local rank, size = ns.Party:Rank()
        return rank and ("#" .. rank .. L[" of "] .. size) or nil
    end },
    { key = "bags", name = L["Bags"], label = L["BAGS"], value = function()
        local minutes, free = ns.Bags:Forecast()
        if (minutes and minutes <= 30) or free <= 4 then
            return free .. (minutes and ("  ~" .. math.floor(minutes + 0.5) .. "m") or "")
        end
    end },
    { key = "instances", name = L["Instances"], label = L["INSTANCES"], value = function()
        local n = ns.InstanceStatus()
        return n > 0 and (n .. "/" .. ns.INSTANCE_LIMIT) or nil
    end },
}
local BY_KEY = {}
for _, f in ipairs(Hud.FIELDS) do BY_KEY[f.key] = f end
Hud.BY_KEY = BY_KEY

local DEFAULT_ON = { session = true, gph = true, xph = true, levelin = true, goal = true, pace = true, party = true, bags = true, instances = true }

-- Fills in field order and on/off state, keeping the user's order and
-- appending fields added in later versions.
function Hud:EnsureFields()
    local s = ns.db.settings.hud
    s.fields = s.fields or {}
    s.enabled = s.enabled or CopyTable(DEFAULT_ON)
    local seen = {}
    for i = #s.fields, 1, -1 do
        if not BY_KEY[s.fields[i]] or seen[s.fields[i]] then table.remove(s.fields, i) else seen[s.fields[i]] = true end
    end
    for _, f in ipairs(self.FIELDS) do
        if not seen[f.key] then s.fields[#s.fields + 1] = f.key end
    end
end

function Hud:Move(index, dir)
    local fields = ns.db.settings.hud.fields
    local j = index + dir
    if j < 1 or j > #fields then return end
    fields[index], fields[j] = fields[j], fields[index]
    self:Refresh()
end

function Hud:Build()
    local UI, C = ns.UI, ns.UI.C
    local s = ns.db.settings.hud
    self:EnsureFields()
    local f = CreateFrame("Button", "TrackNTraceHUD", UIParent)
    self.frame = f
    f:SetHeight(H)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if not s.locked then self:StartMoving() end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        ns.SavePosition(self, s)
        ns.RestorePosition(self, s)
    end)
    f:SetScript("OnClick", function(_, button)
        if button == "RightButton" then ns.SessionClick()
        elseif IsShiftKeyDown() or IsAltKeyDown() then ns.Announce:PostNow(false)
        else ns.OpenMain() end
    end)
    f:SetScript("OnEnter", function(self)
        ns.Minimap:ShowTooltip(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(L["Shift- or alt-click: post stats to your group"], 0.5, 0.5, 0.5)
        GameTooltip:AddLine(s.locked and L["Position locked (unlock in Settings)"] or L["Drag to move"], 0.5, 0.5, 0.5)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ns.RestorePosition(f, s, -140, 300)
    UI.Backdrop(f)

    self.cells = {}
    for i = 1, #self.FIELDS do
        local cell = {}
        cell.label = UI.Text(f, 8, C.muted)
        cell.value = UI.Text(f, 11, C.text)
        cell.sep = UI.Tex(f, "ARTWORK", C.border)
        self.cells[i] = cell
    end

    self:Update()
end

-- Visibility, opacity, size and mouse from settings and combat state.
function Hud:Update()
    local f = self.frame
    if not f then return end
    local s = ns.db.settings.hud
    f:SetShown(s.show and not (s.hideInCombat and ns.inCombat))
    f:SetAlpha(s.alpha or 1)
    f:SetScale(s.scale or 1)
    f:EnableMouse(not s.clickThrough)
    self:Refresh()
end

function Hud:Refresh()
    local f = self.frame
    if not f or not f:IsShown() or not ns.char then return end
    local s = ns.db.settings.hud
    local session = ns.char.session
    local defs = {}
    if session then
        local r = ns.Rates(session, true)
        for _, key in ipairs(s.fields) do
            local field = BY_KEY[key]
            if field and s.enabled[key] then
                local value = field.value(session, r)
                if value then defs[#defs + 1] = { field.label, value } end
            end
        end
    else
        defs[1] = { L["SESSION"], ns.UI.StatusDot("none") .. L[" stopped"] }
    end
    if #defs == 0 then defs[1] = { L["SESSION"], "-" } end

    for i, cell in ipairs(self.cells) do
        local shown = defs[i] ~= nil
        cell.label:SetShown(shown)
        cell.value:SetShown(shown)
        cell.sep:SetShown(shown and i > 1)
        if shown then
            cell.label:SetText(defs[i][1])
            cell.value:SetText(defs[i][2])
        end
    end

    if s.vertical then
        -- Label left, value right, one row per field.
        local labelW, valueW = 0, 0
        for i = 1, #defs do
            labelW = math.max(labelW, self.cells[i].label:GetStringWidth())
            valueW = math.max(valueW, self.cells[i].value:GetStringWidth())
        end
        local w = math.ceil(labelW + valueW + 3 * CELL_PAD)
        for i = 1, #defs do
            local cell, y = self.cells[i], -6 - (i - 1) * ROW_H
            cell.label:ClearAllPoints()
            cell.label:SetPoint("TOPLEFT", f, "TOPLEFT", CELL_PAD, y - 2)
            cell.value:ClearAllPoints()
            cell.value:SetPoint("TOPRIGHT", f, "TOPRIGHT", -CELL_PAD, y)
            cell.sep:ClearAllPoints()
            cell.sep:SetHeight(1)
            cell.sep:SetPoint("TOPLEFT", f, "TOPLEFT", CELL_PAD, y + 2)
            cell.sep:SetPoint("TOPRIGHT", f, "TOPRIGHT", -CELL_PAD, y + 2)
        end
        f:SetSize(w, #defs * ROW_H + 10)
    else
        -- Cells left to right, each as wide as its widest text.
        local x = 0
        for i = 1, #defs do
            local cell = self.cells[i]
            local w = math.max(cell.label:GetStringWidth(), cell.value:GetStringWidth()) + 2 * CELL_PAD
            cell.sep:ClearAllPoints()
            cell.sep:SetWidth(1)
            cell.sep:SetPoint("TOPLEFT", f, "TOPLEFT", x, -6)
            cell.sep:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, 6)
            cell.label:ClearAllPoints()
            cell.label:SetPoint("TOPLEFT", f, "TOPLEFT", x + CELL_PAD, -6)
            cell.value:ClearAllPoints()
            cell.value:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x + CELL_PAD, 6)
            x = x + math.ceil(w)
        end
        f:SetSize(x, H)
    end
end
