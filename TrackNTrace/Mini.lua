local ADDON, ns = ...
local L = ns.L

-- Compact window: the basics at a glance, expandable to a timeline, a log of
-- recent transactions and the most valuable items.
local Mini = {}
ns.Mini = Mini

local W = 260
local PAD = 10
local ROW_H = 18
local STAT_ROWS = 13
local FEED_ROWS = 8

local COIN_ICON = "Interface\\Icons\\INV_Misc_Coin_01"
local LEVEL_ICON = "Interface\\Icons\\Spell_Holy_Heal"
local DEATH_ICON = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
local LEDGER_ICON = "Interface\\Icons\\INV_Misc_Coin_02"

local function SavePosition(f, store)
    store.left, store.top = f:GetLeft(), f:GetTop()
end

local function RestorePosition(f, store, defaultX, defaultY)
    f:ClearAllPoints()
    if store.left and store.top then
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", store.left, store.top)
    else
        f:SetPoint("TOPLEFT", UIParent, "CENTER", defaultX, defaultY)
    end
end
ns.SavePosition, ns.RestorePosition = SavePosition, RestorePosition

function Mini:Build()
    local UI, C = ns.UI, ns.UI.C
    local s = ns.db.settings.mini
    local f = CreateFrame("Frame", "TrackNTraceMini", UIParent)
    self.frame = f
    f:SetWidth(W)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition(self, s)
        RestorePosition(self, s)
    end)
    RestorePosition(f, s, 320, 80)
    f:Hide()
    tinsert(UISpecialFrames, "TrackNTraceMini")
    UI.Backdrop(f)

    -- Header
    local mark = UI.Tex(f, "ARTWORK", C.accent)
    mark:SetSize(3, 14)
    mark:SetPoint("TOPLEFT", PAD, -10)
    local title = UI.Text(f, 12, C.text)
    title:SetPoint("LEFT", mark, "RIGHT", 8, 0)
    title:SetText("Track'n'Trace")

    local close = UI.Button(f, 20, 18, false, 11)
    close:SetPoint("TOPRIGHT", -6, -7)
    close.text:SetText("x")
    close:SetScript("OnClick", function() f:Hide() end)
    local full = UI.Button(f, 34, 18, false, 10)
    full:SetPoint("RIGHT", close, "LEFT", -4, 0)
    full.text:SetText(L["Full"])
    full:SetScript("OnClick", function()
        f:Hide()
        ns.UI:Show()
    end)
    self.more = UI.Button(f, 40, 18, false, 10)
    self.more:SetPoint("RIGHT", full, "LEFT", -4, 0)
    self.more:SetScript("OnClick", function()
        s.expanded = not s.expanded
        Mini:Refresh()
    end)

    -- Status line with New, Pause and Start/Stop
    self.status = UI.Text(f, 11, C.text)
    self.status:SetPoint("TOPLEFT", PAD, -36)
    self.status:SetWidth(W - 2 * PAD - 132)
    self.toggle = UI.Button(f, 40, 18, false, 10)
    self.toggle:SetPoint("TOPRIGHT", -PAD, -32)
    self.toggle:SetScript("OnClick", function() ns.ToggleSession() end)
    self.pause = UI.Button(f, 46, 18, false, 10)
    self.pause:SetPoint("RIGHT", self.toggle, "LEFT", -4, 0)
    self.pause:SetScript("OnClick", function() ns.TogglePause() end)
    self.new = UI.Button(f, 36, 18, false, 10)
    self.new:SetPoint("RIGHT", self.pause, "LEFT", -4, 0)
    self.new.text:SetText(L["New"])
    self.new:SetScript("OnClick", function() ns.StartSession(false) end)
    self.new:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L["Start over"], 1, 1, 1)
        GameTooltip:AddLine(L["The current session is saved to History and a new one starts."], 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    self.new:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Label / value rows (filled dynamically)
    self.rows = {}
    for i = 1, STAT_ROWS do
        local y = -56 - (i - 1) * ROW_H
        local l = UI.Text(f, 11, C.muted)
        l:SetPoint("TOPLEFT", PAD, y)
        local v = UI.Text(f, 11, C.text, "RIGHT")
        v:SetPoint("TOPRIGHT", -PAD, y)
        v:SetWidth(W - 2 * PAD - 90)
        self.rows[i] = { label = l, value = v }
    end

    -- Expanded part (anchored below the visible rows in Refresh)
    local ex = CreateFrame("Frame", nil, f)
    ex:SetSize(W, 250)
    self.expanded = ex
    local line = UI.Tex(ex, "ARTWORK", C.border)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", PAD, 0)
    line:SetPoint("TOPRIGHT", -PAD, 0)

    self.timeline = UI.Timeline(ex, W - 2 * PAD, 50)
    self.timeline:SetPoint("TOPLEFT", PAD, -8)
    self.noTimeline = UI.Text(ex, 10, C.muted, "CENTER")
    self.noTimeline:SetPoint("TOP", 0, -28)
    self.noTimeline:SetText(L["Start a session to see the timeline."])

    self.tabs = UI.Segmented(ex, { { "recent", L["Recent"] }, { "top", L["Top items"] }, { "mobs", L["Mobs"] }, { "party", L["Party"] }, { "ah", L["AH"] } }, 44,
        function() return s.tab end,
        function(val) s.tab = val; Mini.offset = 0; Mini:Refresh() end)
    self.tabs:SetPoint("TOPLEFT", PAD, -66)

    local list = CreateFrame("Frame", nil, ex)
    list:SetPoint("TOPLEFT", PAD, -92)
    list:SetSize(W - 2 * PAD, ROW_H * FEED_ROWS)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta)
        Mini.offset = math.max(0, (Mini.offset or 0) - delta * 2)
        Mini:Refresh()
    end)
    self.feed = {}
    for i = 1, FEED_ROWS do
        local r = CreateFrame("Button", nil, list)
        r:SetSize(W - 2 * PAD - 6, ROW_H)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
        r.hl = UI.Tex(r, "BACKGROUND", C.panel)
        r.hl:SetAllPoints()
        r.hl:Hide()
        r.time = UI.Text(r, 9, C.muted)
        r.time:SetPoint("LEFT", 2, 0)
        r.time:SetWidth(30)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(14, 14)
        r.icon:SetPoint("LEFT", 34, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.value = UI.Text(r, 10, C.text, "RIGHT")
        r.value:SetPoint("RIGHT", -4, 0)
        r.value:SetWidth(76)
        r.name = UI.Text(r, 10, C.text)
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.name:SetPoint("RIGHT", r.value, "LEFT", -4, 0)
        r:SetScript("OnEnter", function(self)
            self.hl:Show()
            if self.item then UI.ItemTooltip(self, self.item) end
        end)
        r:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
        self.feed[i] = r
    end
    self.empty = UI.Text(list, 10, C.muted, "CENTER")
    self.empty:SetPoint("CENTER")
    self.scroll = UI.Scrollbar(ex, ROW_H * FEED_ROWS)
    self.scroll.track:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, 0)

    local elapsed = 0
    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if Mini.dirty or elapsed >= 1 then
            elapsed, Mini.dirty = 0, false
            Mini:Refresh()
        end
    end)
    f:SetScript("OnShow", function() Mini:Refresh() end)
end

function Mini:RequestRefresh() self.dirty = true end

function Mini:Toggle()
    if self.frame then self.frame:SetShown(not self.frame:IsShown()) end
end

function Mini:Show()
    self.frame:Show()
end

local function ItemName(link)
    return (link:gsub("[%[%]]", ""))
end

local STATE_TEXT = { active = L["Session"], paused = L["Paused"], afk = L["AFK"], idle = L["Idle"], none = L["No active session"] }

function Mini:Refresh()
    local f = self.frame
    if not f or not f:IsShown() or not ns.char then return end
    local UI = ns.UI
    local session = ns.char.session
    local stats = session or UI.EMPTY
    local state = ns.SessionState(session)
    local r = ns.Rates(stats, session ~= nil)

    if session then
        self.status:SetText(UI.StatusDot(state) .. "  " .. STATE_TEXT[state] .. "  ·  " .. ns.FormatDuration(r.elapsed))
        self.toggle.text:SetText(L["Stop"])
        self.toggle:SetPrimary(false)
        self.pause:Show()
        self.new:Show()
        self.pause.text:SetText(session.paused and L["Resume"] or L["Pause"])
        self.pause:SetPrimary(session.paused and true or false)
    else
        self.status:SetText(UI.StatusDot("none") .. L["  No active session"])
        self.toggle.text:SetText(L["Start"])
        self.toggle:SetPrimary(true)
        self.pause:Hide()
        self.new:Hide()
    end

    local rows = {
        { L["Kills"], ns.FormatNumber(stats.kills) .. "  |cff8c94a6(" .. ns.FormatNumber(stats.killingBlows) .. " KB)|r" },
        { L["Raw gold"], ns.FormatMoney(stats.copper) },
        { L["Loot value"], ns.FormatMoney(r.sum.gearValue + r.sum.otherValue) },
        { L["Gold / hour"], r.goldPerHour and ns.FormatMoney(r.goldPerHour) or "-" },
        { L["Last 15 min"], r.trendPerHour and (ns.FormatMoney(r.trendPerHour) .. " |cff8c94a6/h|r")
            .. (session and ns.Coach:PaceText(session) and ("  " .. ns.Coach:PaceText(session)) or "") or "-" },
        { L["XP / hour"], r.xpPerHour and ns.FormatNumber(r.xpPerHour) or "-" },
        { L["Level in"], r.levelIn and (ns.FormatDuration(r.levelIn)
            .. (r.killsToLevel and ("  |cff8c94a6(" .. ns.FormatNumber(r.killsToLevel) .. L[" kills)|r"]) or "")) or "-" },
    }
    local frac, label, eta = ns.GoalProgress(session, r)
    if frac then
        rows[#rows + 1] = { L["Goal"], ns.FormatPercent(frac) .. (eta and ("  |cff8c94a6~" .. ns.FormatDuration(eta) .. "|r") or "") }
    end
    rows[#rows + 1] = { L["Bags"], ns.Bags:Text() }
    for id in pairs(ns.db.settings.watch) do
        if #rows < STAT_ROWS - 1 then
            local name = C_Item.GetItemInfo(id) or ("item " .. id)
            rows[#rows + 1] = { "|cffffc23d" .. name .. "|r", ns.FormatNumber(ns.ItemCount(stats, id)) .. "x" }
        end
    end
    local n, nextIn = ns.InstanceStatus()
    if n > 0 then
        rows[#rows + 1] = { L["Instances"], n .. "/" .. ns.INSTANCE_LIMIT
            .. ((n >= ns.INSTANCE_LIMIT and nextIn) and (L["  |cff8c94a6next "] .. ns.FormatDuration(nextIn) .. "|r") or "") }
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

    local rowsBottom = 56 + #rows * ROW_H + 6
    local open = ns.db.settings.mini.expanded
    self.more.text:SetText(open and L["Less"] or L["More"])
    self.expanded:ClearAllPoints()
    self.expanded:SetPoint("TOPLEFT", 0, -rowsBottom)
    self.expanded:SetShown(open)
    f:SetHeight(rowsBottom + (open and 254 or 0))
    if not open then return end

    local hasTimeline = session and self.timeline:Set(session, true)
    if not hasTimeline then self.timeline:Hide() end
    self.noTimeline:SetShown(not hasTimeline)
    self.tabs:Update()

    -- Entries: { time, icon, name, value, item = tooltip data }
    local entries = {}
    local tab = ns.db.settings.mini.tab
    if tab == "recent" then
        for _, e in ipairs(session and session.log or {}) do
            local t = date("%H:%M", e.t)
            if e.k == "item" then
                local _, _, _, _, icon = C_Item.GetItemInfoInstant(e.link)
                local name = ItemName(e.link) .. (e.n > 1 and ("  |cff8c94a6x" .. e.n .. "|r") or "")
                local _, vendor, ah = ns.ItemValue(e.link)
                entries[#entries + 1] = { t, icon, name, e.v and ns.FormatMoney(e.v) or "...", { link = e.link, vendor = vendor, ah = ah } }
            elseif e.k == "money" then
                entries[#entries + 1] = { t, COIN_ICON, L["|cffffd24aLooted gold|r"], ns.FormatMoney(e.c) }
            elseif e.k == "ledger" then
                local color = e.c >= 0 and "|cff5cd68c" or "|cfff07373"
                entries[#entries + 1] = { t, LEDGER_ICON, color .. (ns.LEDGER[e.cat] or e.cat) .. "|r",
                    (e.c >= 0 and "+" or "") .. ns.FormatMoney(e.c) }
            elseif e.k == "level" then
                entries[#entries + 1] = { t, LEVEL_ICON, L["|cff5cd68cReached level "] .. e.n .. "|r", "" }
            elseif e.k == "death" then
                entries[#entries + 1] = { t, DEATH_ICON, L["|cfff07373Died|r  |cff8c94a6"] .. (e.zone or "") .. "|r", "" }
            end
        end
        self.empty:SetText(session and L["Nothing happened yet."] or L["No active session."])
    elseif tab == "top" then
        for _, e in ipairs(r.sum.list) do
            local _, _, _, _, icon = C_Item.GetItemInfoInstant(e.link)
            entries[#entries + 1] = { e.count .. "x", icon, ItemName(e.link), e.unit and ns.FormatMoney(e.total) or "...", e }
        end
        self.empty:SetText(L["Nothing looted yet."])
    elseif tab == "ah" then
        local rows = ns.AHList:Scan()
        for _, e in ipairs(rows) do
            local _, _, _, _, icon = C_Item.GetItemInfoInstant(e.link)
            entries[#entries + 1] = { e.count .. "x", icon, (e.link:gsub("[%[%]]", "")), ns.FormatMoney(e.total),
                { link = e.link, vendor = e.vendor, ah = e.ah } }
        end
        self.empty:SetText(L["Nothing in your bags is worth listing right now."])
    elseif tab == "party" then
        for i, m in ipairs(ns.Party:Rows()) do
            entries[#entries + 1] = { "#" .. i, "Interface\\Icons\\INV_Misc_GroupNeedMore",
                m.you and ("|cffffc23d" .. m.name .. "|r") or m.name, ns.FormatMoney(m.gph) .. " |cff8c94a6/h|r" }
        end
        self.empty:SetText(L["Nobody in your group shares stats yet."])
    else
        for _, m in ipairs(ns.MobRows(stats)) do
            entries[#entries + 1] = { m.count .. "x", DEATH_ICON, m.name, m.value > 0 and (ns.FormatMoney(m.perKill) .. " |cff8c94a6/k|r") or "" }
        end
        self.empty:SetText(L["No kills yet."])
    end
    self.empty:SetShown(#entries == 0)

    self.offset = math.min(self.offset or 0, math.max(0, #entries - FEED_ROWS))
    for i, row in ipairs(self.feed) do
        local e = entries[i + self.offset]
        row:SetShown(e ~= nil)
        if e then
            row.time:SetText(e[1])
            row.icon:SetTexture(e[2])
            row.name:SetText(e[3])
            row.value:SetText(e[4])
            row.item = e[5]
        end
    end
    self.scroll:Update(self.offset, FEED_ROWS, #entries)
end
