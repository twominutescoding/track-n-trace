local ADDON, ns = ...
local L = ns.L

local MM = {}
ns.Minimap = MM

local ICON = "Interface\\Icons\\INV_Misc_Coin_02"
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local function Circle(parent, layer, size, color, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetSize(size, size)
    t:SetPoint("CENTER")
    if color then t:SetColorTexture(unpack(color)) end
    local mask = parent:CreateMaskTexture()
    mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(t)
    t:AddMaskTexture(mask)
    return t
end

function MM:Build()
    local C = ns.UI.C
    local b = CreateFrame("Button", "TrackNTraceMinimapButton", Minimap)
    self.button = b
    b:SetSize(32, 32)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")

    b.ring = Circle(b, "BACKGROUND", 32, C.border, 0)
    b.disc = Circle(b, "BACKGROUND", 30, C.bg, 1)
    b.icon = Circle(b, "ARTWORK", 20)
    b.icon:SetTexture(ICON)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- Green dot while a session is running.
    b.dot = b:CreateTexture(nil, "OVERLAY")
    b.dot:SetSize(8, 8)
    b.dot:SetPoint("BOTTOMRIGHT", -3, 3)
    b.dot:SetColorTexture(0.36, 0.84, 0.55, 1)
    local dotMask = b:CreateMaskTexture()
    dotMask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    dotMask:SetAllPoints(b.dot)
    b.dot:AddMaskTexture(dotMask)

    b:SetScript("OnClick", function(_, button)
        if button == "RightButton" then ns.SessionClick() else ns.OpenMain() end
    end)
    b:SetScript("OnEnter", function(self)
        self.ring:SetColorTexture(unpack(C.accent))
        MM:ShowTooltip(self)
    end)
    b:SetScript("OnLeave", function(self)
        self.ring:SetColorTexture(unpack(C.border))
        GameTooltip:Hide()
    end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local scale = Minimap:GetEffectiveScale()
            local cx, cy = GetCursorPosition()
            ns.db.settings.minimap.angle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
            MM:UpdatePosition()
        end)
        GameTooltip:Hide()
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)

    self:UpdatePosition()
    self:Update()
end

function MM:UpdatePosition()
    local angle = math.rad(ns.db.settings.minimap.angle or 220)
    local r = Minimap:GetWidth() / 2 + 6
    self.button:ClearAllPoints()
    self.button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
end

function MM:Update()
    local b = self.button
    if not b then return end
    b:SetShown(not ns.db.settings.minimap.hide)
    b.dot:SetShown(ns.char and ns.char.session ~= nil)
end

function MM:ShowTooltip(owner, anchor)
    local c = ns.char
    if not c then return end
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_LEFT")
    GameTooltip:AddLine("Track'n'Trace", 1, 0.76, 0.24)
    local s = c.session
    if s then
        local r = ns.Rates(s, true)
        local function Line(label, value) GameTooltip:AddDoubleLine(label, value, 0.6, 0.6, 0.6, 1, 1, 1) end
        Line(L["Session"], ns.FormatDuration(r.elapsed) .. (s.paused and L["  (paused)"] or ""))
        Line(L["Kills"], ns.FormatNumber(s.kills))
        Line(L["Raw gold"], ns.FormatMoney(s.copper))
        Line(L["Loot value"], ns.FormatMoney(r.sum.gearValue + r.sum.otherValue))
        Line(L["Gold / hour"], r.goldPerHour and ns.FormatMoney(r.goldPerHour) or "-")
        Line(L["Last 15 min"], r.trendPerHour and (ns.FormatMoney(r.trendPerHour) .. L[" / hour"]) or "-")
        Line(L["Experience"], ns.FormatNumber(s.xp))
        Line(L["XP / hour"], r.xpPerHour and ns.FormatNumber(r.xpPerHour) or "-")
        if r.killsToLevel then Line(L["Kills to level"], ns.FormatNumber(r.killsToLevel)) end
        if r.restedKills then Line(L["Rested lasts"], r.restedKills .. L[" kills"]) end
    else
        GameTooltip:AddLine(L["No active session"], 0.6, 0.6, 0.6)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["Left-click: open  ·  Right-click: start/stop session  ·  Shift-right-click: start over  ·  Drag: move"], 0.5, 0.5, 0.5, true)
    GameTooltip:Show()
end

-- Addon compartment (the addon list button by the minimap); the TOC looks
-- these up by global name.
function TrackNTrace_OnCompartmentClick(_, button)
    if button == "RightButton" then ns.SessionClick() else ns.OpenMain() end
end

function TrackNTrace_OnCompartmentEnter(_, frame)
    MM:ShowTooltip(frame)
end

function TrackNTrace_OnCompartmentLeave()
    GameTooltip:Hide()
end
