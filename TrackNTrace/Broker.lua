local ADDON, ns = ...
local L = ns.L

-- LibDataBroker feed for Titan Panel, ElvUI datatexts, Bazooka and similar.
-- Only active when another addon already provides LibDataBroker.
local Broker = {}
ns.Broker = Broker

function Broker:Init()
    local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
    if not ldb then return end
    self.obj = ldb:NewDataObject("Track'n'Trace", {
        type = "data source",
        label = "Track'n'Trace",
        text = "-",
        icon = "Interface\\Icons\\INV_Misc_Coin_02",
        OnClick = function(_, button)
            if button == "RightButton" then ns.SessionClick() else ns.OpenMain() end
        end,
        OnTooltipShow = function(tooltip)
            if not ns.char then return end
            local s = ns.char.session
            tooltip:AddLine("Track'n'Trace", 1, 0.76, 0.24)
            if s then
                local r = ns.Rates(s, true)
                tooltip:AddDoubleLine(L["Gold / hour"], r.goldPerHour and ns.FormatMoney(r.goldPerHour) or "-", 0.6, 0.6, 0.6, 1, 1, 1)
                tooltip:AddDoubleLine(L["XP / hour"], r.xpPerHour and ns.FormatNumber(r.xpPerHour) or "-", 0.6, 0.6, 0.6, 1, 1, 1)
                tooltip:AddDoubleLine(L["Kills"], s.kills, 0.6, 0.6, 0.6, 1, 1, 1)
            else
                tooltip:AddLine(L["No active session"], 0.6, 0.6, 0.6)
            end
            tooltip:AddLine(L["Left-click: open  ·  Right-click: start/stop  ·  Shift-right-click: start over"], 0.5, 0.5, 0.5)
        end,
    })
end

function Broker:Refresh()
    if not self.obj or not ns.char then return end
    local s = ns.char.session
    if not s then
        self.obj.text = "stopped"
        return
    end
    local r = ns.Rates(s, true)
    self.obj.text = (r.goldPerHour and ns.FormatMoney(r.goldPerHour) or "-") .. "/h  "
        .. (r.xpPerHour and (ns.FormatNumber(r.xpPerHour) .. " xp/h") or "")
end
