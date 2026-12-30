local ADDON, ns = ...
local L = ns.L

-- Auction list: items in your bags worth much more at the auction house
-- than at a vendor, shown next to the auction house when you open it.
local A = {}
ns.AHList = A

local W = 290
local PAD = 10
local ROW_H = 20
local ROWS = 14

-- { link, id, count, ah, vendor, total }, best total first.
function A:Scan()
    local s = ns.db.settings.ahList
    local byID, rows = {}, {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.hyperlink and not info.isBound and info.itemID then
                local e = byID[info.itemID]
                if e then
                    e.count = e.count + (info.stackCount or 1)
                else
                    local ah = ns.AuctionPrice(info.hyperlink)
                    local vendor = ns.VendorPrice(info.hyperlink) or 0
                    if ah and ah >= s.minPrice and (vendor <= 0 or ah >= vendor * s.ratio) then
                        e = { link = info.hyperlink, id = info.itemID, count = info.stackCount or 1, ah = ah, vendor = vendor }
                        byID[info.itemID] = e
                        rows[#rows + 1] = e
                    end
                end
            end
        end
    end
    local sum = 0
    for _, e in ipairs(rows) do
        e.total = e.ah * e.count
        sum = sum + e.total
    end
    table.sort(rows, function(a, b) return a.total > b.total end)
    return rows, sum
end

function A:Build()
    local UI, C = ns.UI, ns.UI.C
    local f = CreateFrame("Frame", "TrackNTraceAHList", UIParent)
    self.frame = f
    f:SetSize(W, 74 + ROWS * ROW_H)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    UI.Backdrop(f)

    local mark = UI.Tex(f, "ARTWORK", C.accent)
    mark:SetSize(3, 14)
    mark:SetPoint("TOPLEFT", PAD, -10)
    local title = UI.Text(f, 12, C.text)
    title:SetPoint("LEFT", mark, "RIGHT", 8, 0)
    title:SetText(L["To auction"])
    local close = UI.Button(f, 20, 18, false, 11)
    close:SetPoint("TOPRIGHT", -6, -7)
    close.text:SetText("x")
    close:SetScript("OnClick", function() f:Hide() end)

    self.summary = UI.Text(f, 10, C.muted)
    self.summary:SetPoint("TOPLEFT", PAD, -32)
    self.summary:SetWidth(W - 2 * PAD)

    self.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, f)
        r:SetSize(W - 2 * PAD, ROW_H)
        r:SetPoint("TOPLEFT", PAD, -50 - (i - 1) * ROW_H)
        r.hl = UI.Tex(r, "BACKGROUND", C.panel)
        r.hl:SetAllPoints()
        r.hl:Hide()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(16, 16)
        r.icon:SetPoint("LEFT", 2, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.value = UI.Text(r, 10, C.text, "RIGHT")
        r.value:SetPoint("RIGHT", -4, 0)
        r.value:SetWidth(80)
        r.name = UI.Text(r, 10, C.text)
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.name:SetPoint("RIGHT", r.value, "LEFT", -4, 0)
        r:SetScript("OnEnter", function(self)
            self.hl:Show()
            if self.entry then
                ns.UI.ItemTooltip(self, { link = self.entry.link, vendor = self.entry.vendor, ah = self.entry.ah })
                GameTooltip:AddDoubleLine(L["In your bags"], self.entry.count .. "x  =  " .. ns.FormatMoney(self.entry.total), 0.6, 0.6, 0.6, 1, 1, 1)
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
        self.rows[i] = r
    end
    self.empty = UI.Text(f, 10, C.muted, "CENTER")
    self.empty:SetPoint("CENTER", 0, -10)
    self.empty:SetWidth(W - 2 * PAD)
    self.empty:SetWordWrap(true)
end

function A:Refresh()
    if not self.frame or not self.frame:IsShown() then return end
    local rows, sum = self:Scan()
    local s = ns.db.settings.ahList
    self.summary:SetText(#rows .. L[" items worth "] .. ns.FormatMoney(sum) .. "  ·  " .. L["auction at least "]
        .. s.ratio .. L["x vendor"])
    self.empty:SetShown(#rows == 0)
    self.empty:SetText(ns.AuctionSource() and L["Nothing in your bags is worth listing right now."]
        or L["Install Auctionator (or TSM) and scan the auction house to see what's worth selling."])
    for i, r in ipairs(self.rows) do
        local e = rows[i]
        r.entry = e
        r:SetShown(e ~= nil)
        if e then
            local _, _, _, _, icon = C_Item.GetItemInfoInstant(e.link)
            r.icon:SetTexture(icon)
            r.name:SetText((e.link:gsub("[%[%]]", "")) .. (e.count > 1 and ("  |cff8c94a6x" .. e.count .. "|r") or ""))
            r.value:SetText(ns.FormatMoney(e.ah))
        end
    end
end

function A:Place()
    local f = self.frame
    f:ClearAllPoints()
    local ah = _G.AuctionHouseFrame or _G.AuctionFrame
    if ah and ah:IsShown() then
        f:SetPoint("TOPLEFT", ah, "TOPRIGHT", 8, 0)
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 300, 0)
    end
end

function A:Show()
    if not self.frame then self:Build() end
    self:Place()
    self.frame:Show()
    self:Refresh()
end

function A:Toggle()
    if self.frame and self.frame:IsShown() then self.frame:Hide() else self:Show() end
end

function A:OnShow()
    if not ns.db.settings.ahList.auto then return end
    -- The auction house frame is shown a moment after the event.
    C_Timer.After(0.2, function()
        if #self:Scan() > 0 then self:Show() end
    end)
end

function A:OnClose()
    if self.frame then self.frame:Hide() end
end
