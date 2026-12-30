local ADDON, ns = ...
local L = ns.L

-- Toasts for drops worth at least the configured threshold (per item).
local Alerts = {}
ns.Alerts = Alerts

local MAX_TOASTS = 3
local TOAST_W, TOAST_H = 290, 46
local SOUNDS = { "IG_BACKPACK_COIN_SELECT", "UI_EPICLOOT_TOAST" }
local EPIC_SOUNDS = { "UI_LEGENDARY_LOOT_TOAST", "UI_EPICLOOT_TOAST" }
local TEST_LINK = "|cffffffff|Hitem:6948::::::::1:::::::::|h[Hearthstone]|h|r"

function Alerts:Build()
    local UI, C = ns.UI, ns.UI.C
    local anchor = CreateFrame("Frame", "TrackNTraceToastAnchor", UIParent)
    anchor:SetSize(TOAST_W, 1)
    anchor:SetPoint("TOP", UIParent, "TOP", 0, -170)
    self.anchor = anchor
    self.free, self.active = {}, {}

    for i = 1, MAX_TOASTS do
        local t = CreateFrame("Button", nil, UIParent)
        t:SetSize(TOAST_W, TOAST_H)
        t:SetFrameStrata("HIGH")
        t:Hide()
        UI.Backdrop(t)
        local bar = UI.Tex(t, "ARTWORK", C.accent)
        bar:SetPoint("TOPLEFT", 1, -1)
        bar:SetPoint("BOTTOMLEFT", 1, 1)
        bar:SetWidth(2)
        t.frameTex = UI.Tex(t, "ARTWORK", C.border)
        t.frameTex:SetSize(32, 32)
        t.frameTex:SetPoint("LEFT", 10, 0)
        t.icon = t:CreateTexture(nil, "OVERLAY")
        t.icon:SetSize(30, 30)
        t.icon:SetPoint("CENTER", t.frameTex)
        t.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        t.name = UI.Text(t, 12, C.text)
        t.name:SetPoint("TOPLEFT", t.frameTex, "TOPRIGHT", 10, -2)
        t.name:SetPoint("RIGHT", -10, 0)
        t.sub = UI.Text(t, 10, C.muted)
        t.sub:SetPoint("BOTTOMLEFT", t.frameTex, "BOTTOMRIGHT", 10, 2)
        t.sub:SetPoint("RIGHT", -10, 0)

        local ag = t:CreateAnimationGroup()
        local fadeIn = ag:CreateAnimation("Alpha")
        fadeIn:SetFromAlpha(0)
        fadeIn:SetToAlpha(1)
        fadeIn:SetDuration(0.2)
        fadeIn:SetOrder(1)
        local hold = ag:CreateAnimation("Alpha")
        hold:SetFromAlpha(1)
        hold:SetToAlpha(1)
        hold:SetDuration(4.5)
        hold:SetOrder(2)
        local fadeOut = ag:CreateAnimation("Alpha")
        fadeOut:SetFromAlpha(1)
        fadeOut:SetToAlpha(0)
        fadeOut:SetDuration(0.6)
        fadeOut:SetOrder(3)
        ag:SetScript("OnFinished", function() Alerts:Release(t) end)
        t.anim = ag

        t:SetScript("OnClick", function(self) self.anim:Stop(); Alerts:Release(self) end)
        t:SetScript("OnEnter", function(self)
            if self.item then ns.UI.ItemTooltip(self, self.item) end
        end)
        t:SetScript("OnLeave", function() GameTooltip:Hide() end)
        self.free[i] = t
    end
end

function Alerts:Release(t)
    t:Hide()
    for i, a in ipairs(self.active) do
        if a == t then table.remove(self.active, i) break end
    end
    table.insert(self.free, t)
    self:Stack()
end

function Alerts:Stack()
    for i, t in ipairs(self.active) do
        t:ClearAllPoints()
        t:SetPoint("TOP", self.anchor, "TOP", 0, -(i - 1) * (TOAST_H + 6))
    end
end

local function PlayAlertSound(epic)
    if not SOUNDKIT then return end
    for _, name in ipairs(epic and EPIC_SOUNDS or SOUNDS) do
        if SOUNDKIT[name] then
            PlaySound(SOUNDKIT[name])
            return
        end
    end
end

-- Generic toast: { icon, title, sub, color = { r, g, b }, item = tooltip data }
function Alerts:Toast(opts)
    if not self.anchor then return end
    local t = table.remove(self.free)
    if not t then
        -- All toasts busy: recycle the oldest.
        t = table.remove(self.active, 1)
        t.anim:Stop()
    end
    table.insert(self.active, t)

    local c = opts.color or ns.UI.C.accent
    t.icon:SetTexture(opts.icon)
    t.frameTex:SetColorTexture(c[1], c[2], c[3], 1)
    t.name:SetText(opts.title)
    t.sub:SetText(opts.sub or "")
    t.item = opts.item

    self:Stack()
    t:SetAlpha(0)
    t:Show()
    t.anim:Stop()
    t.anim:Play()
    if ns.db.settings.alerts.sound then PlayAlertSound(opts.epic) end
end

function Alerts:Show(link, count, unit, vendor, ah, epic)
    local quality = ns.Quality(link)
    local r, g, b = ns.UI.QualityColor(quality)
    local _, _, _, _, icon = C_Item.GetItemInfoInstant(link)
    local source = (ah and ah >= (vendor or 0)) and "auction" or "vendor"
    local value = ns.FormatMoney(unit) .. " " .. source
    if count > 1 then value = value .. "  ·  " .. ns.FormatMoney(unit * count) .. L[" total"] end
    self:Toast({
        icon = icon, color = { r, g, b },
        title = (link:gsub("[%[%]]", "")) .. (count > 1 and ("  |cff8c94a6x" .. count .. "|r") or ""),
        sub = (epic and L["|cffff8000Huge drop|r  ·  "] or L["Valuable drop  ·  "]) .. value,
        item = { link = link, vendor = vendor, ah = ah }, epic = epic,
    })
end

function Alerts:Check(link, count, unit, vendor, ah)
    local s = ns.db.settings.alerts
    if not s.enabled or not self.anchor or not unit or unit < s.threshold then return end
    self:Show(link, count, unit, vendor, ah, unit >= s.threshold * (s.epic or 5))
end

-- Shows the most valuable item of the session, or a Hearthstone if none.
function Alerts:Test()
    local session = ns.char and ns.char.session
    local top = session and ns.Summarize(session).list[1]
    if top then
        self:Show(top.link, top.count, top.unit or 0, top.vendor, top.ah)
    else
        self:Show(TEST_LINK, 1, ns.db.settings.alerts.threshold, ns.db.settings.alerts.threshold, nil)
    end
end
