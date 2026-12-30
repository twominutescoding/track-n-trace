local ADDON, ns = ...
local L = ns.L

-- Mini HUD: one always-visible strip with session time, gold/h, XP/h, time
-- to level, and the goal and instance count when they apply.
-- Left-click opens the window, right-click starts/stops the session.
local Hud = {}
ns.Hud = Hud

local H = 34
local CELL_PAD = 10
local MAX_CELLS = 8
local STATE_TEXT = { paused = "paused", afk = "afk", idle = "idle" }

function Hud:Build()
    local UI, C = ns.UI, ns.UI.C
    local s = ns.db.settings.hud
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
        if button == "RightButton" then ns.ToggleSession() else ns.OpenMain() end
    end)
    f:SetScript("OnEnter", function(self)
        ns.Minimap:ShowTooltip(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(s.locked and L["Position locked (unlock in Settings)"] or L["Drag to move"], 0.5, 0.5, 0.5)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ns.RestorePosition(f, s, -140, 300)
    UI.Backdrop(f)

    self.cells = {}
    for i = 1, MAX_CELLS do
        local cell = {}
        cell.label = UI.Text(f, 8, C.muted)
        cell.value = UI.Text(f, 11, C.text)
        if i > 1 then
            cell.sep = UI.Tex(f, "ARTWORK", C.border)
            cell.sep:SetWidth(1)
        end
        self.cells[i] = cell
    end

    self:Update()
end

-- Visibility from settings and combat state.
function Hud:Update()
    local f = self.frame
    if not f then return end
    local s = ns.db.settings.hud
    f:SetShown(s.show and not (s.hideInCombat and ns.inCombat))
    f:SetAlpha(s.alpha or 1)
    f:EnableMouse(not s.clickThrough)
    self:Refresh()
end

function Hud:Refresh()
    local f = self.frame
    if not f or not f:IsShown() or not ns.char then return end
    local session = ns.char.session
    local defs
    if session then
        local state = ns.SessionState(session)
        local r = ns.Rates(session, true)
        defs = {
            { L["SESSION"], ns.UI.StatusDot(state) .. " " .. (STATE_TEXT[state] or ns.FormatDuration(r.elapsed)) },
            { L["GOLD / H"], r.goldPerHour and ns.FormatMoney(r.goldPerHour) or "-" },
            { L["XP / H"], r.xpPerHour and ns.FormatNumber(r.xpPerHour) or "-" },
            { L["LEVEL IN"], r.levelIn and ns.FormatDuration(r.levelIn) or "-" },
        }
        local frac = ns.GoalProgress(session, r)
        if frac then defs[#defs + 1] = { L["GOAL"], ns.FormatPercent(frac) } end
        local pace = ns.Coach:PaceText(session)
        if pace then defs[#defs + 1] = { L["PACE"], pace } end
        local rank, size = ns.Party:Rank()
        if rank then defs[#defs + 1] = { "PARTY", "#" .. rank .. L[" of "] .. size } end
        local minutes, free = ns.Bags:Forecast()
        if (minutes and minutes <= 30) or free <= 4 then
            defs[#defs + 1] = { L["BAGS"], free .. (minutes and ("  ~" .. math.floor(minutes + 0.5) .. "m") or "") }
        end
    else
        defs = { { L["SESSION"], ns.UI.StatusDot("none") .. L[" stopped"] }, { L["GOLD / H"], "-" }, { L["XP / H"], "-" } }
    end
    local n = ns.InstanceStatus()
    if n > 0 then defs[#defs + 1] = { L["INSTANCES"], n .. "/" .. ns.INSTANCE_LIMIT } end

    -- Lay cells out left to right, each as wide as its widest text.
    local x = 0
    for i, cell in ipairs(self.cells) do
        local d = defs[i]
        cell.label:SetShown(d ~= nil)
        cell.value:SetShown(d ~= nil)
        if cell.sep then cell.sep:SetShown(d ~= nil) end
        if d then
            cell.label:SetText(d[1])
            cell.value:SetText(d[2])
            local w = math.max(cell.label:GetStringWidth(), cell.value:GetStringWidth()) + 2 * CELL_PAD
            if cell.sep then
                cell.sep:ClearAllPoints()
                cell.sep:SetPoint("TOPLEFT", f, "TOPLEFT", x, -6)
                cell.sep:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, 6)
            end
            cell.label:ClearAllPoints()
            cell.label:SetPoint("TOPLEFT", f, "TOPLEFT", x + CELL_PAD, -6)
            cell.value:ClearAllPoints()
            cell.value:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x + CELL_PAD, 6)
            x = x + math.ceil(w)
        end
    end
    f:SetWidth(x)
end
