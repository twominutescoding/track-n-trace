local ADDON, ns = ...
local L = ns.L

local UI = { view = "session", scope = "char", settingsTab = "general" }
ns.UI = UI

local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
UI.FONT = FONT
local W, H = 440, 572
local PAD = 14
local ROW_H, ROWS, ROWS_WITH_TIMELINE = 22, 9, 7
local HIST_ROW_H, HIST_ROWS = 38, 11
local TL_BARS = 18
local SHORT_SESSION = 600

local C = {
    bg          = { 0.067, 0.075, 0.094, 0.97 },
    border      = { 1, 1, 1, 0.08 },
    panel       = { 0.114, 0.125, 0.157, 1 },
    panelHover  = { 0.157, 0.169, 0.212, 1 },
    accent      = { 1, 0.761, 0.239, 1 },
    accentDim   = { 1, 0.761, 0.239, 0.35 },
    accentHover = { 1, 0.835, 0.42, 1 },
    xp          = { 0.5, 0.706, 1, 1 },
    good        = { 0.361, 0.839, 0.549, 1 },
    warn        = { 0.94, 0.63, 0.25, 1 },
    bad         = { 0.94, 0.45, 0.45, 1 },
    text        = { 0.93, 0.94, 0.96, 1 },
    muted       = { 0.55, 0.58, 0.65, 1 },
    dark        = { 0.07, 0.07, 0.09, 1 },
}
UI.C = C

UI.EMPTY = ns.EnsureStats({})
local EMPTY = UI.EMPTY

local STATE_TEXT = { active = L["Active"], paused = L["Paused"], afk = L["AFK, not counting"], idle = L["Idle, time not counted"], none = L["No active session"] }

function UI.StatusDot(state)
    local c = (state == "active" or state == true) and C.good or (state == "none" or state == false) and C.muted or C.warn
    return ns.Swatch(c[1], c[2], c[3], 7)
end

function UI.QualityColor(q)
    if q and C_Item.GetItemQualityColor then
        local r, g, b = C_Item.GetItemQualityColor(q)
        if r then return r, g, b end
    end
    return 1, 1, 1
end

---------------------------------------------------------------------------
-- Flat widgets (shared with Mini, Hud, Alerts and Export)
---------------------------------------------------------------------------

local function Tex(parent, layer, color, sub)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub)
    t:SetColorTexture(unpack(color))
    return t
end
UI.Tex = Tex

local function Text(parent, size, color, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(FONT, size, "")
    fs:SetTextColor(unpack(color))
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
end
UI.Text = Text

-- 1px border plus background, like the main window.
function UI.Backdrop(f)
    local border = Tex(f, "BACKGROUND", C.border, -8)
    border:SetAllPoints()
    local bg = Tex(f, "BACKGROUND", C.bg, -7)
    bg:SetPoint("TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", -1, 1)
end

local function Button(parent, w, h, primary, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = Tex(b, "BACKGROUND", C.panel)
    b.bg:SetAllPoints()
    b.text = Text(b, size or 11, C.text, "CENTER")
    b.text:SetPoint("CENTER")
    function b:SetPrimary(on)
        self.primary = on
        self.bg:SetColorTexture(unpack(on and C.accent or C.panel))
        self.text:SetTextColor(unpack(on and C.dark or C.text))
    end
    b:SetScript("OnEnter", function(self)
        self.bg:SetColorTexture(unpack(self.primary and C.accentHover or C.panelHover))
    end)
    b:SetScript("OnLeave", function(self)
        self.bg:SetColorTexture(unpack(self.primary and C.accent or C.panel))
    end)
    b:SetPrimary(primary)
    return b
end
UI.Button = Button

local function Check(parent, label, get, set, width)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or (W - 2 * PAD), 20)
    local box = Tex(b, "ARTWORK", C.panel)
    box:SetSize(16, 16)
    box:SetPoint("LEFT")
    local fill = Tex(b, "OVERLAY", C.accent)
    fill:SetSize(8, 8)
    fill:SetPoint("CENTER", box)
    local t = Text(b, 12, C.text)
    t:SetPoint("LEFT", box, "RIGHT", 10, 0)
    t:SetText(label)
    b.label = t
    function b:Update() fill:SetShown(get() and true or false) end
    b:SetScript("OnClick", function(self) set(not get()); self:Update(); ns.Changed() end)
    b:SetScript("OnEnter", function() box:SetColorTexture(unpack(C.panelHover)) end)
    b:SetScript("OnLeave", function() box:SetColorTexture(unpack(C.panel)) end)
    return b
end

-- Segmented control: options = { { key, label }, ... }
local function Segmented(parent, options, w, get, set)
    local seg = CreateFrame("Frame", nil, parent)
    seg:SetSize(#options * (w + 4) - 4, 20)
    seg.buttons = {}
    for i, def in ipairs(options) do
        local b = Button(seg, w, 20, false, 10)
        b:SetPoint("LEFT", (i - 1) * (w + 4), 0)
        b.text:SetText(def[2])
        b:SetScript("OnClick", function() set(def[1]); seg:Update(); ns.Changed() end)
        b.key = def[1]
        seg.buttons[i] = b
    end
    function seg:Update()
        for _, b in ipairs(self.buttons) do b:SetPrimary(b.key == get()) end
    end
    return seg
end
UI.Segmented = Segmented

-- [-] value [+] over a fixed list of values.
local function Stepper(parent, values, get, set, format, w)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(22 + 4 + (w or 70) + 4 + 22, 20)
    local minus = Button(f, 22, 20)
    minus.text:SetText("-")
    minus:SetPoint("LEFT")
    local label = Text(f, 12, C.text, "CENTER")
    label:SetWidth(w or 70)
    label:SetPoint("LEFT", minus, "RIGHT", 4, 0)
    local plus = Button(f, 22, 20)
    plus.text:SetText("+")
    plus:SetPoint("LEFT", label, "RIGHT", 4, 0)
    local function Step(dir)
        local vals = type(values) == "function" and values() or values
        local idx = 1
        for i, v in ipairs(vals) do if v <= get() then idx = i end end
        idx = math.max(1, math.min(#vals, idx + dir))
        set(vals[idx])
        f:Update()
        ns.Changed()
    end
    minus:SetScript("OnClick", function() Step(-1) end)
    plus:SetScript("OnClick", function() Step(1) end)
    function f:Update() label:SetText(format(get())) end
    return f
end

-- Two-click confirmation for destructive buttons, no popup needed.
local function Confirming(button, label, action)
    button.text:SetText(label)
    button:SetScript("OnClick", function(self)
        if self.armed then
            self.armed = nil
            self.text:SetText(label)
            action()
        else
            self.armed = true
            self.text:SetText(L["Click again to confirm"])
            C_Timer.After(3, function()
                if self.armed then self.armed = nil; self.text:SetText(label) end
            end)
        end
    end)
end

local function Scrollbar(parent, height)
    local track = Tex(parent, "ARTWORK", C.panel)
    track:SetSize(3, height)
    local thumb = Tex(parent, "OVERLAY", C.muted)
    thumb:SetWidth(3)
    local bar = { track = track }
    function bar:SetHeight(h)
        height = h
        track:SetHeight(h)
    end
    function bar:Update(offset, visible, total)
        local show = total > visible
        track:SetShown(show)
        thumb:SetShown(show)
        if not show then return end
        local h = math.max(16, height * visible / total)
        thumb:SetHeight(h)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", track, "TOP", 0, -(height - h) * offset / (total - visible))
    end
    return bar
end
UI.Scrollbar = Scrollbar

local function EditBox(parent, w, h)
    local e = CreateFrame("EditBox", nil, parent)
    e:SetSize(w, h)
    e:SetFont(FONT, 11, "")
    e:SetTextColor(unpack(C.text))
    e:SetAutoFocus(true)
    e:SetTextInsets(6, 6, 0, 0)
    Tex(e, "BACKGROUND", C.panelHover):SetAllPoints()
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus(); self:Hide() end)
    return e
end
UI.EditBox = EditBox

---------------------------------------------------------------------------
-- Timeline: gold (raw + loot value) bars and XP dots per 5 minutes
---------------------------------------------------------------------------

local function LastBucket(tl)
    local last = 0
    for i in pairs(tl) do if i > last then last = i end end
    return last
end

function UI.Timeline(parent, w, h)
    local t = CreateFrame("Frame", nil, parent)
    t:SetSize(w, h)
    Tex(t, "BACKGROUND", C.panel):SetAllPoints()
    t.title = Text(t, 9, C.muted)
    t.title:SetPoint("TOPLEFT", 8, -6)
    t.title:SetText(L["GOLD / 5 MIN "] .. ns.Swatch(C.accent[1], C.accent[2], C.accent[3], 7)
        .. L["    XP "] .. ns.Swatch(C.xp[1], C.xp[2], C.xp[3], 7))
    t.range = Text(t, 9, C.muted, "RIGHT")
    t.range:SetPoint("TOPRIGHT", -8, -6)

    local chartW, chartH = w - 16, h - 24
    local bw = chartW / TL_BARS
    t.slots = {}
    for i = 1, TL_BARS do
        local slot = CreateFrame("Frame", nil, t)
        slot:SetSize(bw, chartH)
        slot:SetPoint("BOTTOMLEFT", 8 + (i - 1) * bw, 6)
        slot.bar = Tex(slot, "ARTWORK", C.accentDim)
        slot.bar:SetPoint("BOTTOMLEFT", 1, 0)
        slot.bar:SetWidth(math.max(1, bw - 2))
        slot.dot = Tex(slot, "OVERLAY", C.xp)
        slot.dot:SetSize(3, 3)
        slot:EnableMouse(true)
        slot:SetScript("OnEnter", function(self)
            if not self.index then return end
            local b = self.bucket or { c = 0, v = 0, x = 0, k = 0 }
            local from = (self.index - 1) * ns.BUCKET / 60
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(string.format(L["Minute %d - %d"], from, from + ns.BUCKET / 60), 1, 1, 1)
            GameTooltip:AddDoubleLine(L["Raw gold"], ns.FormatMoney(b.c), 0.6, 0.6, 0.6, 1, 1, 1)
            GameTooltip:AddDoubleLine(L["Loot value"], ns.FormatMoney(b.v), 0.6, 0.6, 0.6, 1, 1, 1)
            GameTooltip:AddDoubleLine(L["Experience"], ns.FormatNumber(b.x), 0.6, 0.6, 0.6, 1, 1, 1)
            GameTooltip:AddDoubleLine(L["Kills"], b.k, 0.6, 0.6, 0.6, 1, 1, 1)
            GameTooltip:Show()
        end)
        slot:SetScript("OnLeave", function() GameTooltip:Hide() end)
        t.slots[i] = slot
    end

    function t:Set(stats, live)
        local tl = stats.timeline
        if not tl then self:Hide() return false end
        self:Show()
        local last = live and (math.floor(stats.elapsed / ns.BUCKET) + 1) or math.max(1, LastBucket(tl))
        local first = math.max(1, last - TL_BARS + 1)
        local maxGold, maxXP = 0, 0
        for i = first, last do
            local b = tl[i]
            if b then
                maxGold = math.max(maxGold, b.c + b.v)
                maxXP = math.max(maxXP, b.x)
            end
        end
        for i, slot in ipairs(self.slots) do
            local idx = first + i - 1
            local b = tl[idx]
            slot.index, slot.bucket = idx <= last and idx or nil, b
            slot:SetShown(idx <= last)
            local gold = b and (b.c + b.v) or 0
            slot.bar:SetHeight(maxGold > 0 and math.max(1, gold / maxGold * chartH) or 1)
            slot.bar:SetColorTexture(unpack((live and idx == last) and C.accent or C.accentDim))
            local xp = b and b.x or 0
            slot.dot:SetShown(xp > 0)
            slot.dot:ClearAllPoints()
            slot.dot:SetPoint("BOTTOM", slot, "BOTTOM", 0, maxXP > 0 and (xp / maxXP * (chartH - 3)) or 0)
        end
        self.range:SetText(L["peak "] .. ns.FormatMoney(maxGold) .. "  ·  " .. ((last - first + 1) * ns.BUCKET / 60) .. L[" min"])
        return true
    end

    return t
end

---------------------------------------------------------------------------
-- Tooltips for items, mobs and cards
---------------------------------------------------------------------------

local RULE_TEXT = { vendor = L["vendor price only"], exclude = L["excluded from value"] }

-- Wowhead link in a copy box (the game can't open a browser).
function UI.Wowhead(entry)
    local url
    if entry.link then
        local id = C_Item.GetItemInfoInstant(entry.link)
        if id then url = "https://www.wowhead.com/forever/item=" .. id end
    elseif entry.mob then
        url = "https://www.wowhead.com/forever/search?q=" .. entry.name:gsub(" ", "+")
    end
    if url then ns.Export:Show(L["Wowhead link"], url) end
end

function UI.ItemTooltip(owner, e)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(e.link)
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine(L["Vendor"], ns.FormatMoney(e.vendor), 0.6, 0.6, 0.6, 1, 1, 1)
    GameTooltip:AddDoubleLine(L["Auction"], e.ah and ns.FormatMoney(e.ah) or "-", 0.6, 0.6, 0.6, 1, 1, 1)
    if e.count then
        GameTooltip:AddDoubleLine(L["Looted"], e.count .. "x  =  " .. ns.FormatMoney(e.total), 0.6, 0.6, 0.6, 1, 1, 1)
    end
    local id = C_Item.GetItemInfoInstant(e.link)
    local rule = id and ns.db.settings.itemRules[id]
    if rule then
        GameTooltip:AddLine(L["Price rule: "] .. (RULE_TEXT[rule] or ns.FormatMoney(rule)), 1, 0.76, 0.24)
    end
    local wid = id and ns.db.settings.watch[id]
    if wid then GameTooltip:AddLine(L["Watched in the compact window"], 1, 0.76, 0.24) end
    if e.count then
        GameTooltip:AddLine(L["Right-click: automatic / vendor only / excluded"], 0.5, 0.5, 0.5)
        GameTooltip:AddLine(L["Shift-right-click: watch  ·  Ctrl-right-click: remove from stats  ·  Ctrl-click: Wowhead"], 0.5, 0.5, 0.5)
    end
    GameTooltip:Show()
end

local function TopDrops(drops, corpses, n)
    local list = {}
    for id, count in pairs(drops or {}) do list[#list + 1] = { id = id, count = count } end
    table.sort(list, function(a, b) return a.count > b.count end)
    local out = {}
    for i = 1, math.min(n, #list) do
        local name = C_Item.GetItemInfo(list[i].id) or ("item " .. list[i].id)
        out[i] = { name = name, rate = corpses > 0 and list[i].count / corpses or 0 }
    end
    return out
end
UI.TopDrops = TopDrops

local function MobTooltip(owner, e)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(e.name, 1, 1, 1)
    GameTooltip:AddDoubleLine(L["Kills"], e.count, 0.6, 0.6, 0.6, 1, 1, 1)
    GameTooltip:AddDoubleLine(L["Value per kill"], ns.FormatMoney(e.perKill), 0.6, 0.6, 0.6, 1, 1, 1)
    GameTooltip:AddDoubleLine(L["Total value"], ns.FormatMoney(e.value), 0.6, 0.6, 0.6, 1, 1, 1)
    GameTooltip:AddDoubleLine(L["Looted corpses"], e.corpses .. "  (" .. ns.FormatPercent(e.empty) .. L[" empty)"], 0.6, 0.6, 0.6, 1, 1, 1)
    GameTooltip:AddDoubleLine(L["Share of loot value"], ns.FormatPercent(e.share or 0), 0.6, 0.6, 0.6, 1, 1, 1)
    if e.xpPerKill then
        local left = UnitXPMax("player") - UnitXP("player")
        GameTooltip:AddDoubleLine(L["XP per kill"], ns.FormatNumber(e.xpPerKill), 0.6, 0.6, 0.6, 1, 1, 1)
        if not ns.IsSecret(left) and left > 0 then
            GameTooltip:AddDoubleLine(L["Kills to level"], ns.FormatNumber(math.ceil(left / e.xpPerKill)), 0.6, 0.6, 0.6, 1, 1, 1)
        end
    end
    local drops = TopDrops(e.drops, e.corpses, 5)
    if #drops > 0 then
        GameTooltip:AddLine(" ")
        for _, d in ipairs(drops) do
            GameTooltip:AddDoubleLine(d.name, ns.FormatPercent(d.rate), 0.85, 0.85, 0.85, 1, 1, 1)
        end
    end
    GameTooltip:AddLine(L["Right-click: hide this mob  ·  Ctrl-click: Wowhead"], 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------

function UI:Build()
    local s = ns.db.settings
    local f = CreateFrame("Frame", "TrackNTraceFrame", UIParent)
    self.frame = f
    f:SetSize(W, H)
    f:SetPoint(s.frame.point, UIParent, s.frame.point, s.frame.x, s.frame.y)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        s.frame.point, s.frame.x, s.frame.y = point, x, y
    end)
    f:Hide()
    tinsert(UISpecialFrames, "TrackNTraceFrame")
    UI.Backdrop(f)

    -- Header
    local mark = Tex(f, "ARTWORK", C.accent)
    mark:SetSize(4, 18)
    mark:SetPoint("TOPLEFT", PAD, -14)
    local title = Text(f, 15, C.text)
    title:SetPoint("LEFT", mark, "RIGHT", 10, 0)
    title:SetText("Track'n'Trace")
    local ver = Text(f, 10, C.muted)
    ver:SetPoint("LEFT", title, "RIGHT", 8, -1)
    ver:SetText("v" .. ns.version)

    local close = CreateFrame("Button", nil, f)
    close:SetSize(28, 28)
    close:SetPoint("TOPRIGHT", -8, -8)
    local x = Text(close, 15, C.muted, "CENTER")
    x:SetPoint("CENTER", 0, 1)
    x:SetText("x")
    close:SetScript("OnEnter", function() x:SetTextColor(unpack(C.text)) end)
    close:SetScript("OnLeave", function() x:SetTextColor(unpack(C.muted)) end)
    close:SetScript("OnClick", function() f:Hide() end)

    local compact = Button(f, 64, 20, false, 10)
    compact:SetPoint("RIGHT", close, "LEFT", -4, 0)
    compact.text:SetText(L["Compact"])
    compact:SetScript("OnClick", function()
        f:Hide()
        ns.Mini:Show()
    end)

    -- Tabs
    self.tabs = {}
    local tabs = { { "session", L["Session"] }, { "all", L["All time"] }, { "history", L["History"] }, { "settings", L["Settings"] } }
    local tabW = (W - 2 * PAD) / #tabs
    for i, def in ipairs(tabs) do
        local t = CreateFrame("Button", nil, f)
        t:SetSize(tabW, 30)
        t:SetPoint("TOPLEFT", PAD + (i - 1) * tabW, -44)
        t.key = def[1]
        t.text = Text(t, 12, C.muted, "CENTER")
        t.text:SetPoint("CENTER")
        t.text:SetText(def[2])
        t.bar = Tex(t, "ARTWORK", C.accent)
        t.bar:SetHeight(2)
        t.bar:SetPoint("BOTTOMLEFT", 10, 0)
        t.bar:SetPoint("BOTTOMRIGHT", -10, 0)
        t:SetScript("OnClick", function()
            UI.view, UI.detail, UI.compare, UI.picking, UI.offset = def[1], nil, nil, nil, 0
            UI:Refresh()
        end)
        t:SetScript("OnEnter", function(self) if UI.view ~= self.key then self.text:SetTextColor(unpack(C.text)) end end)
        t:SetScript("OnLeave", function(self) if UI.view ~= self.key then self.text:SetTextColor(unpack(C.muted)) end end)
        self.tabs[i] = t
    end
    local line = Tex(f, "ARTWORK", C.border)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", PAD, -74)
    line:SetPoint("TOPRIGHT", -PAD, -74)

    self:BuildStats(f)
    self:BuildHistory(f)
    self:BuildCompare(f)
    self:BuildSettings(f)

    local elapsed = 0
    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if UI.dirty or elapsed >= 1 then
            elapsed, UI.dirty = 0, false
            UI:Refresh()
        end
    end)
    f:SetScript("OnShow", function() UI:Refresh() end)
end

local LIST_MODES = {
    { "gear", L["Gear"] }, { "all", L["Loot"] }, { "mobs", L["Mobs"] }, { "sources", L["Source"] },
    { "zones", L["Zones"] }, { "ledger", L["Ledger"] }, { "laps", L["Laps"] }, { "party", L["Party"] },
    { "coach", L["Coach"] }, { "days", L["Days"] }, { "runs", L["Runs"] }, { "pvp", L["PvP"] }, { "best", L["Best"] }, { "chars", L["Chars"] },
}

-- Which list modes each view offers.
local function ModesFor(view, scope, live)
    local m = { gear = true, all = true, mobs = true, sources = true, zones = true, ledger = true }
    if view == "all" then
        m.best, m.days, m.runs, m.pvp = true, true, true, true
        if scope == "account" then m.chars = true end
    else
        m.laps = true
        if live then m.coach = true end
        if live and ns.PvP:HasData(ns.char.session) then m.pvp = true end
        if live and (IsInGroup() or next(ns.Party.members)) then m.party = true end
    end
    return m
end

function UI:BuildStats(f)
    local v = CreateFrame("Frame", nil, f)
    v:SetAllPoints()
    self.stats = v
    self.offset = 0

    -- Info bar with up to three buttons
    v.info = Text(v, 11, C.text)
    v.info:SetPoint("TOPLEFT", PAD, -94)
    v.buttons = {}
    for i = 1, 5 do
        local b = Button(v, 66, 24, false, 10)
        if i == 1 then b:SetPoint("TOPRIGHT", -PAD, -88) else b:SetPoint("RIGHT", v.buttons[i - 1], "LEFT", -4, 0) end
        b:SetScript("OnClick", function(self) if self.action then self.action() end end)
        v.buttons[i] = b
    end
    v.rename = EditBox(v, 200, 22)
    v.rename:SetPoint("TOPLEFT", PAD, -89)
    v.rename:Hide()
    v.rename:SetScript("OnEnterPressed", function(self)
        local s = ns.char.history[UI.detail]
        if s then
            local text = strtrim(self:GetText() or "")
            s.label = text ~= "" and text or nil
        end
        self:ClearFocus()
        self:Hide()
        ns.Changed()
    end)

    -- Goal row
    v.goalText = Text(v, 9, C.muted)
    v.goalText:SetPoint("TOPLEFT", PAD, -118)
    v.goalTrack = Tex(v, "ARTWORK", C.panel)
    v.goalTrack:SetHeight(3)
    v.goalTrack:SetPoint("LEFT", v.goalText, "RIGHT", 8, 0)
    v.goalTrack:SetPoint("RIGHT", v, "RIGHT", -PAD, 0)
    v.goalFill = Tex(v, "OVERLAY", C.accent)
    v.goalFill:SetHeight(3)
    v.goalFill:SetPoint("LEFT", v.goalTrack, "LEFT")

    -- Cards
    v.cards = {}
    local gap = 8
    local cardW = (W - 2 * PAD - 2 * gap) / 3
    for i = 1, 6 do
        local c = CreateFrame("Frame", nil, v)
        c:SetSize(cardW, 60)
        local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
        c:SetPoint("TOPLEFT", PAD + col * (cardW + gap), -138 - row * (60 + gap))
        c.bg = Tex(c, "BACKGROUND", C.panel)
        c.bg:SetAllPoints()
        c.label = Text(c, 9, C.muted)
        c.label:SetPoint("TOPLEFT", 10, -9)
        c.value = Text(c, 15, C.text)
        c.value:SetPoint("TOPLEFT", 10, -23)
        c.value:SetWidth(cardW - 20)
        c.sub = Text(c, 9, C.muted)
        c.sub:SetPoint("BOTTOMLEFT", 10, 8)
        c.sub:SetWidth(cardW - 20)
        c:EnableMouse(true)
        c:SetScript("OnEnter", function(self)
            if not self.tip then return end
            self.bg:SetColorTexture(unpack(C.panelHover))
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            for _, l in ipairs(self.tip) do
                if l[2] then
                    GameTooltip:AddDoubleLine(l[1], l[2], 0.6, 0.6, 0.6, 1, 1, 1)
                else
                    GameTooltip:AddLine(l[1], 1, 1, 1)
                end
            end
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function(self) self.bg:SetColorTexture(unpack(C.panel)); GameTooltip:Hide() end)
        v.cards[i] = c
    end
    v.cards[5].accentBar = Tex(v.cards[5], "ARTWORK", C.accent)
    v.cards[5].accentBar:SetSize(2, 60)
    v.cards[5].accentBar:SetPoint("LEFT")

    v.timeline = UI.Timeline(v, W - 2 * PAD, 48)
    v.timeline:SetPoint("TOPLEFT", PAD, -274)

    -- List modes (positioned by LayoutList)
    v.modes = {}
    for i, def in ipairs(LIST_MODES) do
        local b = Button(v, 55, 20, false, 10)
        b.text:SetText(def[2])
        b.key = def[1]
        b:SetScript("OnClick", function()
            ns.db.settings.listMode = def[1]
            UI.offset = 0
            UI:Refresh()
        end)
        v.modes[i] = b
    end
    v.chips = Text(v, 9, C.muted)
    v.search = EditBox(v, 110, 16)
    v.search:SetAutoFocus(false)
    v.search:SetFont(FONT, 10, "")
    v.search:Show()
    v.search.hint = Text(v.search, 9, C.muted)
    v.search.hint:SetPoint("LEFT", 6, 0)
    v.search.hint:SetText(L["Search"])
    v.search:SetScript("OnTextChanged", function(self)
        self.hint:SetShown(self:GetText() == "")
        UI.filter = strtrim(self:GetText() or ""):lower()
        UI.offset = 0
        UI:Refresh()
    end)
    v.search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    v.search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    -- Rows
    local list = CreateFrame("Frame", nil, v)
    list:SetWidth(W - 2 * PAD)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta)
        UI.offset = math.max(0, (UI.offset or 0) - delta * 3)
        UI:Refresh()
    end)
    v.list = list
    v.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, list)
        r:SetSize(W - 2 * PAD - 8, ROW_H)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.hl = Tex(r, "BACKGROUND", C.panel)
        r.hl:SetAllPoints()
        r.hl:Hide()
        r.bar = Tex(r, "BACKGROUND", C.accentDim, 1)
        r.bar:SetPoint("LEFT", 24, 0)
        r.bar:SetHeight(ROW_H - 8)
        r.bar:Hide()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(16, 16)
        r.icon:SetPoint("LEFT", 4, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.value = Text(r, 11, C.text, "RIGHT")
        r.value:SetPoint("RIGHT", -6, 0)
        r.value:SetWidth(96)
        r.count = Text(r, 11, C.muted, "RIGHT")
        r.count:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
        r.count:SetWidth(44)
        r.name = Text(r, 11, C.text)
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.name:SetPoint("RIGHT", r.count, "LEFT", -6, 0)
        r:SetScript("OnEnter", function(self)
            self.hl:Show()
            local e = self.entry
            if not e then return end
            if e.link then UI.ItemTooltip(self, e)
            elseif e.mob then MobTooltip(self, e)
            elseif e.tip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                for _, l in ipairs(e.tip) do GameTooltip:AddDoubleLine(l[1], l[2], 0.6, 0.6, 0.6, 1, 1, 1) end
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self, button)
            local e = self.entry
            if not e then return end
            if button == "LeftButton" and IsControlKeyDown() then
                UI.Wowhead(e)
            elseif button == "RightButton" and e.mob then
                ns.ToggleIgnoreMob(e.name)
            elseif button == "RightButton" and e.link and e.count then
                if IsControlKeyDown() then
                    ns.RemoveItem(e.link)
                elseif IsShiftKeyDown() then
                    ns.ToggleWatch(e.link)
                else
                    ns.CycleItemRule(e.link)
                    UI.ItemTooltip(self, e)
                end
            end
        end)
        v.rows[i] = r
    end
    v.empty = Text(list, 11, C.muted, "CENTER")
    v.empty:SetPoint("CENTER")
    v.scroll = Scrollbar(v, ROW_H * ROWS)
    v.scroll.track:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, 0)

    v.footer = Text(v, 9, C.muted)
    v.footer:SetPoint("BOTTOMLEFT", PAD, 12)
    v.footer:SetWidth(W - 2 * PAD)
end

-- Mode buttons available in the current view.
function UI:LayoutModes(available)
    local v = self.stats
    local shown = {}
    for _, b in ipairs(v.modes) do
        local on = available[b.key] and true or false
        b:SetShown(on)
        if on then shown[#shown + 1] = b end
    end
    local w = math.floor((W - 2 * PAD - 4 * (#shown - 1)) / #shown)
    for i, b in ipairs(shown) do
        b:SetWidth(w)
        b.text:SetFont(FONT, w < 48 and 9 or 10, "")
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", v, "TOPLEFT", PAD + (i - 1) * (w + 4), v.listTop)
    end
end

-- With the timeline the list starts lower and shows fewer rows.
function UI:LayoutList(withTimeline)
    local v = self.stats
    local top = withTimeline and -332 or -274
    v.listTop = top
    local rows = withTimeline and ROWS_WITH_TIMELINE or ROWS
    v.visibleRows = rows
    v.chips:ClearAllPoints()
    v.chips:SetPoint("TOPLEFT", PAD, top - 26)
    v.chips:SetWidth(W - 2 * PAD - 118)
    v.search:ClearAllPoints()
    v.search:SetPoint("TOPRIGHT", v, "TOPRIGHT", -PAD, top - 23)
    v.list:ClearAllPoints()
    v.list:SetPoint("TOPLEFT", PAD, top - 42)
    v.list:SetHeight(ROW_H * rows)
    v.scroll:SetHeight(ROW_H * rows)
end

function UI:BuildHistory(f)
    local v = CreateFrame("Frame", nil, f)
    v:SetAllPoints()
    v:Hide()
    self.history = v
    v.head = Text(v, 10, C.muted)
    v.head:SetPoint("TOPLEFT", PAD, -94)
    v.export = Button(v, 80, 20, false, 10)
    v.export:SetPoint("TOPRIGHT", -PAD, -90)
    v.export.text:SetText(L["Export CSV"])
    v.export:SetScript("OnClick", function() ns.Export:History(ns.char.history) end)
    v.cancel = Button(v, 60, 20, false, 10)
    v.cancel:SetPoint("RIGHT", v.export, "LEFT", -4, 0)
    v.cancel.text:SetText(L["Cancel"])
    v.cancel:SetScript("OnClick", function() UI.picking = nil; UI:Refresh() end)

    v.rows = {}
    local top = -116
    for i = 1, HIST_ROWS do
        local r = CreateFrame("Button", nil, v)
        r:SetSize(W - 2 * PAD - 8, HIST_ROW_H - 4)
        r:SetPoint("TOPLEFT", PAD, top - (i - 1) * HIST_ROW_H)
        r.bg = Tex(r, "BACKGROUND", C.panel)
        r.bg:SetAllPoints()
        r.date = Text(r, 11, C.text)
        r.date:SetPoint("TOPLEFT", 10, -5)
        r.date:SetWidth(W - 2 * PAD - 100)
        r.dur = Text(r, 11, C.muted, "RIGHT")
        r.dur:SetPoint("TOPRIGHT", -10, -5)
        r.line = Text(r, 10, C.muted)
        r.line:SetPoint("BOTTOMLEFT", 10, 5)
        r.line:SetWidth(W - 2 * PAD - 30)
        r:SetScript("OnEnter", function(self) self.bg:SetColorTexture(unpack(C.panelHover)) end)
        r:SetScript("OnLeave", function(self) self.bg:SetColorTexture(unpack(C.panel)) end)
        r:SetScript("OnClick", function(self)
            if UI.picking then
                UI.compare, UI.picking = { UI.picking, self.index }, nil
            else
                UI.detail, UI.offset = self.index, 0
            end
            UI:Refresh()
        end)
        v.rows[i] = r
    end
    v:EnableMouseWheel(true)
    v:SetScript("OnMouseWheel", function(_, delta)
        UI.histOffset = math.max(0, (UI.histOffset or 0) - delta)
        UI:Refresh()
    end)
    v.empty = Text(v, 11, C.muted, "CENTER")
    v.empty:SetPoint("CENTER")
    v.empty:SetText(L["No finished sessions yet."])
    v.scroll = Scrollbar(v, HIST_ROW_H * HIST_ROWS - 4)
    v.scroll.track:SetPoint("TOPRIGHT", v, "TOPRIGHT", -PAD, top)
end

local COMPARE_ROWS = {
    L["Duration"], L["Kills"], L["Kills / hour"], L["Raw gold"], L["Loot value"], L["Total earned"], L["Gold / hour"],
    L["Experience"], L["XP / hour"], L["Deaths"], L["Items looted"], L["Zone"],
}

function UI:BuildCompare(f)
    local v = CreateFrame("Frame", nil, f)
    v:SetAllPoints()
    v:Hide()
    self.compareView = v
    v.back = Button(v, 66, 24, false, 10)
    v.back:SetPoint("TOPRIGHT", -PAD, -88)
    v.back.text:SetText(L["Back"])
    v.back:SetScript("OnClick", function() UI.compare = nil; UI:Refresh() end)
    local title = Text(v, 11, C.text)
    title:SetPoint("TOPLEFT", PAD, -94)
    title:SetText(L["Session comparison"])
    local colA, colB = PAD + 130, PAD + 280
    v.headA = Text(v, 10, C.accent, "RIGHT")
    v.headA:SetPoint("TOPRIGHT", v, "TOPLEFT", colA + 120, -126)
    v.headA:SetWidth(140)
    v.headB = Text(v, 10, C.xp, "RIGHT")
    v.headB:SetPoint("TOPRIGHT", v, "TOPLEFT", colB + 120, -126)
    v.headB:SetWidth(140)
    v.cells = {}
    for i, label in ipairs(COMPARE_ROWS) do
        local y = -148 - (i - 1) * 26
        local bg = Tex(v, "BACKGROUND", C.panel)
        bg:SetPoint("TOPLEFT", PAD, y + 4)
        bg:SetPoint("TOPRIGHT", -PAD, y + 4)
        bg:SetHeight(22)
        bg:SetShown(i % 2 == 1)
        local l = Text(v, 11, C.muted)
        l:SetPoint("TOPLEFT", PAD + 10, y)
        l:SetText(label)
        local a = Text(v, 11, C.text, "RIGHT")
        a:SetPoint("TOPRIGHT", v, "TOPLEFT", colA + 120, y)
        a:SetWidth(140)
        local b = Text(v, 11, C.text, "RIGHT")
        b:SetPoint("TOPRIGHT", v, "TOPLEFT", colB + 120, y)
        b:SetWidth(140)
        v.cells[i] = { a, b }
    end
end

local IDLE_STEPS = { 0, 2, 5, 10, 15 }
local THRESHOLDS = { 10000, 20000, 50000, 100000, 250000, 500000, 1000000 }
local GOLD_GOALS = { 100000, 250000, 500000, 1000000, 2500000, 5000000, 10000000 }
local KILL_GOALS = { 50, 100, 200, 300, 500, 1000 }
local STALE_STEPS = { 0, 3, 7, 14, 30 }

function UI:BuildSettings(f)
    local v = CreateFrame("Frame", nil, f)
    v:SetAllPoints()
    v:Hide()
    self.settings = v
    local s = ns.db.settings
    local col2 = PAD + 206
    v.widgets = {}

    v.sub = Segmented(v, { { "general", L["General"] }, { "display", L["Display"] }, { "prices", L["Prices"] }, { "more", L["More"] }, { "hud", L["HUD"] }, { "data", L["Data"] } }, 64,
        function() return UI.settingsTab end, function(val) UI.settingsTab = val; UI:Refresh() end)
    v.sub:SetPoint("TOPLEFT", PAD, -88)
    v.pages = {}

    local function Page(key)
        local p = CreateFrame("Frame", nil, v)
        p:SetAllPoints()
        v.pages[key] = p
        return p
    end
    local function Heading(p, text, y)
        local h = Text(p, 10, C.muted)
        h:SetPoint("TOPLEFT", PAD, y)
        h:SetText(text)
    end
    local function Label(p, text, y, size)
        local t = Text(p, size or 12, size and C.muted or C.text)
        t:SetPoint("TOPLEFT", PAD, y)
        t:SetText(text)
        return t
    end
    local function Wrapped(p, size, color, x, y)
        local t = Text(p, size, color)
        t:SetPoint("TOPLEFT", x, y)
        t:SetWidth(W - PAD - x)
        t:SetWordWrap(true)
        t:SetJustifyV("TOP")
        return t
    end
    local function Add(w) v.widgets[#v.widgets + 1] = w; return w end
    local function AddCheck(p, label, x, y, get, set)
        local c = Add(Check(p, label, get, set, 200))
        c:SetPoint("TOPLEFT", x, y)
    end
    local function Right(w, y) w:SetPoint("TOPRIGHT", -PAD, y); return Add(w) end

    -- General
    local g = Page("general")
    Heading(g, L["SESSIONS"], -122)
    AddCheck(g, L["New session on every login"], PAD, -138, function() return s.autoSession end, function(val) s.autoSession = val end)
    AddCheck(g, L["Pause while AFK"], col2, -138, function() return s.pauseAFK end, function(val) s.pauseAFK = val end)
    Label(g, L["Stop counting after no activity for"], -166)
    Right(Stepper(g, IDLE_STEPS, function() return s.idleMinutes end, function(val) s.idleMinutes = val end,
        function(val) return val == 0 and "off" or (val .. L[" min"]) end), -163)
    AddCheck(g, L["Report when a session ends"], PAD, -188, function() return s.report end, function(val) s.report = val end)
    AddCheck(g, L["New lap when the zone changes"], col2, -188, function() return s.autoLap end, function(val) s.autoLap = val end)
    AddCheck(g, L["Pause at vendor, mailbox, auction house and bank"], PAD, -212, function() return s.pauseAtVendor end, function(val) s.pauseAtVendor = val end)

    Heading(g, L["MINIMAP ICON"], -234)
    AddCheck(g, L["Show minimap button"], PAD, -250, function() return not s.minimap.hide end,
        function(val) s.minimap.hide = not val; ns.Minimap:Update() end)
    Label(g, L["Left-click opens"], -278)
    Right(Segmented(g, { { "full", L["Full window"] }, { "compact", L["Compact"] } }, 86,
        function() return s.openMode end, function(val) s.openMode = val end), -275)

    Heading(g, L["SESSION GOAL"], -310)
    Right(Segmented(g, { { "off", L["Off"] }, { "gold", L["Gold"] }, { "kills", L["Kills"] }, { "level", L["Level"] } }, 50,
        function() return s.goal.kind end, function(val) s.goal.kind = val; UI:Refresh() end), -306)
    v.goalGold = Label(g, L["Earn this session"], -338)
    v.goalGoldStep = Right(Stepper(g, GOLD_GOALS, function() return s.goal.gold end, function(val) s.goal.gold = val end, ns.FormatMoney), -335)
    v.goalKills = Label(g, L["Kill this many mobs"], -338)
    v.goalKillsStep = Right(Stepper(g, KILL_GOALS, function() return s.goal.kills end, function(val) s.goal.kills = val end, tostring), -335)
    v.goalLevel = Label(g, L["Reach level"], -338)
    v.goalLevelStep = Right(Stepper(g, function()
        local lvl, max = UnitLevel("player"), (GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion()) or 60
        local t = {}
        for i = lvl + 1, math.max(lvl + 1, max) do t[#t + 1] = i end
        return t
    end, function() return math.max(s.goal.level, UnitLevel("player") + 1) end, function(val) s.goal.level = val end, tostring), -335)

    local cmds = Wrapped(g, 9, C.muted, PAD, -438)
    cmds:SetText("/tnt  ·  mini  ·  hud  ·  start  ·  stop  ·  pause  ·  lap  ·  report  ·  export  ·  minimap  ·  price")

    -- Display
    local d = Page("display")
    Heading(d, L["MINI HUD"], -122)
    AddCheck(d, L["Show mini HUD"], PAD, -138, function() return s.hud.show end, function(val) s.hud.show = val; ns.Hud:Update() end)
    AddCheck(d, L["Lock position"], col2, -138, function() return s.hud.locked end, function(val) s.hud.locked = val end)
    AddCheck(d, L["Hide in combat"], PAD, -162, function() return s.hud.hideInCombat end, function(val) s.hud.hideInCombat = val; ns.Hud:Update() end)

    Heading(d, L["DROP ALERTS"], -198)
    AddCheck(d, L["Alert on valuable drops"], PAD, -214, function() return s.alerts.enabled end, function(val) s.alerts.enabled = val end)
    AddCheck(d, L["Play a sound"], col2, -214, function() return s.alerts.sound end, function(val) s.alerts.sound = val end)
    Label(d, L["When one item is worth"], -242)
    local test = Button(d, 46, 20, false, 10)
    test.text:SetText(L["Test"])
    test:SetPoint("TOPRIGHT", -PAD, -239)
    test:SetScript("OnClick", function() ns.Alerts:Test() end)
    local thr = Add(Stepper(d, THRESHOLDS, function() return s.alerts.threshold end, function(val) s.alerts.threshold = val end, ns.FormatMoney))
    thr:SetPoint("RIGHT", test, "LEFT", -8, 0)

    Heading(d, L["TOOLTIPS"], -278)
    AddCheck(d, L["Add stats to mob and item tooltips"], PAD, -294, function() return s.tooltips.enabled end, function(val) s.tooltips.enabled = val end)
    AddCheck(d, L["Only while Shift is held"], PAD, -318, function() return s.tooltips.shift end, function(val) s.tooltips.shift = val end)

    Heading(d, L["LISTS"], -354)
    AddCheck(d, L["Hide grey (poor) items in loot lists"], PAD, -370, function() return s.hideGrey end, function(val) s.hideGrey = val end)

    Heading(d, L["BAGS AND GROUP"], -406)
    AddCheck(d, L["Warn before bags are full"], PAD, -422, function() return s.bags.warn end, function(val) s.bags.warn = val end)
    AddCheck(d, L["Share my stats with my group"], col2, -422, function() return s.party.share end, function(val) s.party.share = val end)
    AddCheck(d, L["Coach: tell me when a spot dries up"], PAD, -474, function() return s.coach.alerts end, function(val) s.coach.alerts = val end)
    Label(d, L["Warn when bags fill up within"], -450)
    Right(Stepper(d, { 5, 10, 15, 20, 30 }, function() return s.bags.minutes end, function(val) s.bags.minutes = val end,
        function(val) return val .. L[" min"] end), -447)

    -- Prices
    local pr = Page("prices")
    Heading(pr, L["ITEM VALUE"], -122)
    Label(pr, L["Value an item at"], -142)
    Right(Segmented(pr, { { "best", L["Best price"] }, { "low", L["Conservative"] }, { "vendor", L["Vendor only"] } }, 80,
        function() return s.price.mode end, function(val) s.price.mode = val end), -139)
    Wrapped(pr, 10, C.muted, PAD, -164):SetText(L["Best: the higher of vendor and auction. Conservative: the lower of the two, for items that may not sell."])
    AddCheck(pr, L["Subtract the 5% auction cut"], PAD, -194, function() return s.price.ahCut end, function(val) s.price.ahCut = val end)
    AddCheck(pr, L["Count disenchant value (TSM)"], col2, -194, function() return s.price.disenchant end, function(val) s.price.disenchant = val end)
    Label(pr, L["Ignore auction prices older than"], -222)
    Right(Stepper(pr, STALE_STEPS, function() return s.price.staleDays end, function(val) s.price.staleDays = val end,
        function(val) return val == 0 and "never" or (val .. L[" days"]) end), -219)

    Heading(pr, L["PER-ITEM RULES"], -258)
    Wrapped(pr, 11, C.text, PAD, -274):SetText(L["Right-click an item in a loot list to switch it between automatic, vendor only and excluded. For your own price, type /tnt price, shift-click the item and add an amount, e.g. 12g 50s."])
    v.rules = Label(pr, "", -322, 10)
    local clearRules = Button(pr, 110, 20, false, 10)
    clearRules:SetPoint("TOPRIGHT", -PAD, -319)
    Confirming(clearRules, L["Clear rules"], function() wipe(s.itemRules); ns.Changed() end)

    Heading(pr, L["SOURCE"], -356)
    v.prices = Wrapped(pr, 11, C.text, PAD, -372)

    Heading(pr, L["AUCTION LIST"], -420)
    AddCheck(pr, L["Show it at the auction house"], PAD, -436, function() return s.ahList.auto end, function(val) s.ahList.auto = val end)
    local showAH = Button(pr, 90, 20, false, 10)
    showAH:SetPoint("TOPRIGHT", -PAD, -436)
    showAH.text:SetText(L["Show now"])
    showAH:SetScript("OnClick", function() ns.AHList:Toggle() end)
    Label(pr, L["List items worth at least"], -464)
    Right(Stepper(pr, { 2, 3, 5, 10 }, function() return s.ahList.ratio end, function(val) s.ahList.ratio = val end,
        function(val) return val .. L["x vendor"] end, 80), -461)
    Label(pr, L["and at least"], -492)
    Right(Stepper(pr, { 1000, 5000, 10000, 50000, 100000 }, function() return s.ahList.minPrice end, function(val) s.ahList.minPrice = val end,
        ns.FormatMoney, 80), -489)

    -- HUD: fields, order, layout and size
    local hp = Page("hud")
    Heading(hp, L["HUD FIELDS"], -122)
    Wrapped(hp, 10, C.muted, PAD + 220, -122):SetText(L["Tick what the HUD shows; arrows change the order. Empty fields hide themselves."])
    v.hudRows = {}
    local hs = ns.db.settings.hud
    for i = 1, #ns.Hud.FIELDS do
        local y = -140 - (i - 1) * 21
        local row = {}
        row.check = Check(hp, "", function() local key = hs.fields[i]; return key and hs.enabled[key] end,
            function(val) local key = hs.fields[i]; if key then hs.enabled[key] = val or nil; ns.Hud:Refresh() end end, 190)
        row.check:SetPoint("TOPLEFT", PAD, y)
        row.label = row.check.label
        row.up = Button(hp, 20, 18, false, 10)
        row.up.text:SetText("^")
        row.up:SetPoint("TOPLEFT", PAD + 196, y - 1)
        row.up:SetScript("OnClick", function() ns.Hud:Move(i, -1); UI:RefreshSettings() end)
        row.down = Button(hp, 20, 18, false, 10)
        row.down.text:SetText("v")
        row.down:SetPoint("LEFT", row.up, "RIGHT", 2, 0)
        row.down:SetScript("OnClick", function() ns.Hud:Move(i, 1); UI:RefreshSettings() end)
        v.widgets[#v.widgets + 1] = row.check
        v.hudRows[i] = row
    end
    local layoutY = -140 - #ns.Hud.FIELDS * 21 - 8
    local lay = Label(hp, L["Layout"], layoutY - 3)
    lay:ClearAllPoints()
    lay:SetPoint("TOPLEFT", PAD + 250, -170)
    local seg = Segmented(hp, { { false, L["Row"] }, { true, L["Column"] } }, 66,
        function() return hs.vertical and true or false end, function(val) hs.vertical = val; ns.Hud:Refresh() end)
    seg:SetPoint("TOPLEFT", PAD + 250, -190)
    v.widgets[#v.widgets + 1] = seg
    local size = Label(hp, L["Size"], -228)
    size:ClearAllPoints()
    size:SetPoint("TOPLEFT", PAD + 250, -228)
    local scale = Stepper(hp, { 0.8, 0.9, 1, 1.1, 1.25, 1.5 }, function() return hs.scale or 1 end,
        function(val) hs.scale = val; ns.Hud:Update() end, function(val) return math.floor(val * 100 + 0.5) .. "%" end, 66)
    scale:SetPoint("TOPLEFT", PAD + 250, -248)
    v.widgets[#v.widgets + 1] = scale
    local reset = Button(hp, 136, 20, false, 10)
    reset:SetPoint("TOPLEFT", PAD + 250, -290)
    Confirming(reset, L["Default fields"], function() hs.fields, hs.enabled = nil, nil; ns.Hud:EnsureFields(); ns.Hud:Refresh() end)

    -- PvP counter: its own strip, shown in a match or always
    local pvpHead = Text(hp, 10, C.muted)
    pvpHead:SetPoint("TOPLEFT", PAD + 250, -336)
    pvpHead:SetText(L["PVP COUNTER"])
    local pvpSeg = Segmented(hp, { { "auto", L["Auto"] }, { "always", L["Always"] }, { "off", L["Off"] } }, 52,
        function() return s.pvp.show end, function(val) s.pvp.show = val; ns.PvP:Update() end)
    pvpSeg:SetPoint("TOPLEFT", PAD + 250, -354)
    v.widgets[#v.widgets + 1] = pvpSeg
    Wrapped(hp, 10, C.muted, PAD + 250, -380):SetText(L["Auto: shows itself in battlegrounds and arenas. Always: also elsewhere, with this session's totals. /tnt pvp switches."])

    -- Data: backups, snapshots and resets
    local da = Page("data")
    Heading(da, L["BACKUP"], -122)
    local bChar = Button(da, 200, 26, true)
    bChar:SetPoint("TOPLEFT", PAD, -140)
    bChar.text:SetText(L["Back up this character"])
    bChar:SetScript("OnClick", function() ns.Backup:Export("char") end)
    local bAcc = Button(da, 200, 26)
    bAcc:SetPoint("LEFT", bChar, "RIGHT", 8, 0)
    bAcc.text:SetText(L["Back up account"])
    bAcc:SetScript("OnClick", function() ns.Backup:Export("account") end)
    local bImp = Button(da, 200, 26)
    bImp:SetPoint("TOPLEFT", PAD, -172)
    bImp.text:SetText(L["Import a backup"])
    bImp:SetScript("OnClick", function() ns.Export:ShowImport() end)
    Wrapped(da, 10, C.muted, PAD, -206):SetText(L["A backup is a text code: copy it into a text file. For a full copy on disk, also save WTF\\Account\\<account>\\SavedVariables\\TrackNTrace.lua from your game folder."])

    Heading(da, L["SNAPSHOTS"], -250)
    v.snaps = {}
    for i = 1, 3 do
        local y = -268 - (i - 1) * 28
        local t = Text(da, 11, C.text)
        t:SetPoint("TOPLEFT", PAD, y - 4)
        t:SetWidth(W - 2 * PAD - 130)
        local b = Button(da, 120, 22, false, 10)
        b:SetPoint("TOPRIGHT", -PAD, y)
        Confirming(b, L["Restore"], function() ns.Backup:Restore(i) end)
        v.snaps[i] = { text = t, button = b }
    end
    v.noSnaps = Text(da, 10, C.muted)
    v.noSnaps:SetPoint("TOPLEFT", PAD, -272)
    v.noSnaps:SetText(L["No snapshots yet. One is made before every reset, delete or import."])

    Heading(da, L["RESET"], -364)
    local reset = Button(da, 190, 26)
    reset:SetPoint("TOPLEFT", PAD, -380)
    Confirming(reset, L["Reset all-time stats"], function() ns.ResetAllTime() end)
    local clear = Button(da, 190, 26)
    clear:SetPoint("LEFT", reset, "RIGHT", 8, 0)
    Confirming(clear, L["Clear session history"], function() ns.ClearHistory() end)

    -- More
    local mo = Page("more")
    Heading(mo, L["AT THE MERCHANT"], -122)
    AddCheck(mo, L["Sell grey items"], PAD, -138, function() return s.merchant.sellGreys end, function(val) s.merchant.sellGreys = val end)
    AddCheck(mo, L["Repair everything"], col2, -138, function() return s.merchant.repair end, function(val) s.merchant.repair = val end)
    Wrapped(mo, 10, C.muted, PAD, -162):SetText(L["Sales and repairs go into the ledger."])

    Heading(mo, L["HUD LOOK"], -192)
    AddCheck(mo, L["Click-through (no mouse)"], PAD, -208, function() return s.hud.clickThrough end, function(val) s.hud.clickThrough = val; ns.Hud:Update() end)
    Label(mo, L["Opacity"], -236)
    Right(Stepper(mo, { 0.3, 0.5, 0.7, 0.85, 1 }, function() return s.hud.alpha end, function(val) s.hud.alpha = val; ns.Hud:Update() end,
        function(val) return math.floor(val * 100 + 0.5) .. "%" end), -233)

    Heading(mo, L["ALERTS"], -270)
    AddCheck(mo, L["Tell me when rested XP runs out"], PAD, -286, function() return s.rested.alert end, function(val) s.rested.alert = val end)
    Label(mo, L["Huge drop tier at"], -314)
    Right(Stepper(mo, { 3, 5, 10, 20 }, function() return s.alerts.epic end, function(val) s.alerts.epic = val end,
        function(val) return val .. L["x threshold"] end, 90), -311)

    Heading(mo, L["HIDDEN AND WATCHED"], -350)
    v.hiddenInfo = Label(mo, "", -368, 10)
    local unhide = Button(mo, 120, 20, false, 10)
    unhide:SetPoint("TOPRIGHT", -PAD, -365)
    Confirming(unhide, L["Show all mobs"], function() wipe(s.ignoredMobs); ns.Changed() end)
    v.watchInfo = Label(mo, "", -396, 10)
    local unwatch = Button(mo, 120, 20, false, 10)
    unwatch:SetPoint("TOPRIGHT", -PAD, -393)
    Confirming(unwatch, L["Clear watch list"], function() wipe(s.watch); ns.Changed() end)
    Wrapped(mo, 10, C.muted, PAD, -424):SetText(L["Right-click a mob to hide it. Shift-right-click an item to watch it in the compact window, ctrl-right-click to remove it from stats, ctrl-click for a Wowhead link. Item goals: /tnt goal <item> <count>. Problems: /tnt debug."])

    Heading(mo, L["GROUP CHAT AT THE END"], -484)
    AddCheck(mo, L["Dungeon run"], PAD, -500, function() return s.announce.dungeon end, function(val) s.announce.dungeon = val end)
    AddCheck(mo, L["Battleground or arena"], col2, -500, function() return s.announce.pvp end, function(val) s.announce.pvp = val end)
    Label(mo, L["Sign with"], -528)
    Right(Segmented(mo, { { "off", L["Nothing"] }, { "name", L["Name"] }, { "url", L["Link"] } }, 56,
        function() return s.announce.sign end, function(val) s.announce.sign = val end), -525)
end

---------------------------------------------------------------------------
-- Refresh
---------------------------------------------------------------------------

function UI:RequestRefresh()
    self.dirty = true
end

function UI:Toggle()
    if not self.frame then return end
    self.frame:SetShown(not self.frame:IsShown())
end

function UI:Show(view)
    self.view, self.detail = view or self.view, nil
    self.frame:Show()
    self:Refresh()
end

function UI:Refresh()
    if not self.frame or not self.frame:IsShown() or not ns.char then return end
    for _, t in ipairs(self.tabs) do
        local active = t.key == self.view
        t.text:SetTextColor(unpack(active and C.text or C.muted))
        t.bar:SetShown(active)
    end
    local view = self.view
    local compare = view == "history" and self.compare ~= nil
    local detail = view == "history" and not compare and self.detail ~= nil
    self.stats:SetShown(view == "session" or view == "all" or detail)
    self.history:SetShown(view == "history" and not compare and not detail)
    self.compareView:SetShown(compare)
    self.settings:SetShown(view == "settings")
    if not detail then self.stats.rename:Hide() end

    if self.settings:IsShown() then
        self:RefreshSettings()
    elseif self.history:IsShown() then
        self:RefreshHistory()
    elseif compare then
        self:RefreshCompare()
    else
        self:RefreshStats()
    end
end

local function SetButtons(buttons, defs)
    for i, b in ipairs(buttons) do
        local d = defs[i]
        b:SetShown(d ~= nil)
        if d then
            b.text:SetText(d[1])
            b:SetPrimary(d[2])
            b.action = d[3]
        end
    end
end

local function TipLines(...)
    return { ... }
end

-- Rows for the list in the current mode.
local function ListEntries(mode, stats, sum, live)
    local entries, empty = {}, L["Nothing here yet."]
    local hideGrey = ns.db.settings.hideGrey
    if mode == "gear" or mode == "all" then
        for _, e in ipairs(sum.list) do
            if (mode == "all" or e.gear) and not (hideGrey and e.quality == 0) then
                local _, _, _, _, icon = C_Item.GetItemInfoInstant(e.link)
                e.icon, e.name = icon, (e.link:gsub("[%[%]]", ""))
                e.countText = e.count .. "x"
                e.valueText = e.unit and ns.FormatMoney(e.total) or "..."
                entries[#entries + 1] = e
            end
        end
        empty = mode == "gear" and L["No gear looted yet."] or L["Nothing looted yet."]
    elseif mode == "mobs" then
        for _, e in ipairs(ns.MobRows(stats)) do
            e.mob, e.icon = true, "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
            e.countText = e.count .. "x"
            e.valueText = e.value > 0 and (ns.FormatMoney(e.perKill) .. " |cff8c94a6/kill|r") or ""
            entries[#entries + 1] = e
        end
        empty = L["No kills yet."]
    elseif mode == "sources" then
        for key, src in pairs(stats.sources) do
            local value = src.copper + src.value
            entries[#entries + 1] = {
                name = ns.SOURCES[key] or key, icon = "Interface\\Icons\\INV_Misc_Bag_10", sort = value,
                countText = src.n .. "x", valueText = ns.FormatMoney(value),
                tip = TipLines({ L["Loot windows"], src.n }, { L["Raw gold"], ns.FormatMoney(src.copper) },
                    { L["Item value"], ns.FormatMoney(src.value) },
                    { L["Per hour"], ns.PerHour(src.n, stats.elapsed) and (ns.FormatNumber(ns.PerHour(src.n, stats.elapsed)) .. L[" / hour"]) or "-" }),
            }
        end
        empty = L["No loot sources yet."]
    elseif mode == "zones" then
        for zone, z in pairs(stats.zones) do
            local gold = z.copper + z.value
            local gph = ns.PerHour(gold, z.t)
            local xph = ns.PerHour(z.xp, z.t)
            entries[#entries + 1] = {
                name = zone, icon = "Interface\\Icons\\INV_Misc_Map_01", sort = gph or 0,
                countText = xph and (ns.FormatNumber(xph / 1000) .. "k xp/h") or "-",
                valueText = gph and (ns.FormatMoney(gph) .. "|cff8c94a6/h|r") or "-",
                tip = TipLines({ L["Time"], ns.FormatDuration(z.t) }, { L["Kills"], z.kills }, { L["Gold earned"], ns.FormatMoney(gold) },
                    { L["Experience"], ns.FormatNumber(z.xp) },
                    { L["XP from quests"], ns.FormatNumber(z.xpQuest or 0) .. ((z.quests or 0) > 0 and ("  (" .. z.quests .. " " .. L["quests"] .. ")") or "") },
                    { L["Questing or grinding"], ns.Coach:QuestOrGrindText(zone) or "-" }),
            }
        end
        empty = L["No zones yet."]
    elseif mode == "ledger" then
        local net = 0
        for key, l in pairs(stats.ledger) do
            local delta = l.inc - l.exp
            net = net + delta
            entries[#entries + 1] = {
                name = ns.LEDGER[key] or key, icon = "Interface\\Icons\\INV_Misc_Coin_01", sort = math.abs(delta),
                countText = l.n .. "x",
                valueText = (delta >= 0 and "|cff5cd68c+|r" or "") .. ns.FormatMoney(delta),
                tip = TipLines({ L["Income"], ns.FormatMoney(l.inc) }, { L["Spent"], ns.FormatMoney(l.exp) }, { L["Transactions"], l.n }),
            }
        end
        if #entries > 0 then
            table.sort(entries, function(a, b) return a.sort > b.sort end)
            table.insert(entries, 1, {
                name = L["|cffffffffNet change|r"], icon = "Interface\\Icons\\INV_Misc_Coin_02", countText = "",
                valueText = (net >= 0 and "|cff5cd68c+|r" or "") .. ns.FormatMoney(net),
            })
            return entries, empty
        end
        empty = L["No money moved yet."]
    elseif mode == "laps" then
        for i, lap in ipairs(stats.laps or {}) do
            local st = ns.LapStats(stats, lap)
            entries[#entries + 1] = {
                name = "#" .. i .. "  " .. (lap.zone or "?") .. (st.live and L["  |cff5cd68cnow|r"] or ""),
                icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
                countText = ns.FormatDuration(st.elapsed),
                valueText = st.goldPerHour and (ns.FormatMoney(st.goldPerHour) .. "|cff8c94a6/h|r") or "-",
                tip = TipLines({ L["Kills"], st.kills .. (st.killsPerHour and ("  (" .. ns.FormatNumber(st.killsPerHour) .. "/h)") or "") },
                    { L["Earned"], ns.FormatMoney(st.total) }, { L["Raw gold"], ns.FormatMoney(st.copper) },
                    { L["Loot value"], ns.FormatMoney(st.loot) },
                    { L["XP / hour"], st.xpPerHour and ns.FormatNumber(st.xpPerHour) or "-" }),
            }
        end
        return entries, live and L["Press Lap to split the session."] or L["No laps in this session."]
    elseif mode == "best" then
        return ns.Records:Rows(), L["No records yet. Rates count after 15 minutes of a session."]
    elseif mode == "coach" then
        return ns.Coach:Rows(), L["Zones show up after 10 minutes of farming in them."]
    elseif mode == "days" then
        local keys = {}
        for day in pairs(stats.days or {}) do keys[#keys + 1] = day end
        table.sort(keys, function(a, b) return a > b end)
        -- Group into weeks; bars compare days with the best day shown.
        local weeks, order, best = {}, {}, 1
        for _, day in ipairs(keys) do
            local dd = stats.days[day]
            local wk = dd.week or "?"
            if not weeks[wk] then
                weeks[wk] = { t = 0, earned = 0, xp = 0, kills = 0, levels = 0, days = {} }
                order[#order + 1] = wk
            end
            local w = weeks[wk]
            local earned = dd.copper + dd.value
            w.t, w.earned, w.xp, w.kills, w.levels = w.t + dd.t, w.earned + earned, w.xp + dd.xp, w.kills + dd.kills, w.levels + (dd.levels or 0)
            w.days[#w.days + 1] = day
            best = math.max(best, earned)
        end
        for _, wk in ipairs(order) do
            local w = weeks[wk]
            local num = wk:match("W(%d+)")
            entries[#entries + 1] = {
                name = "|cffffffff" .. (num and (L["Week "] .. tonumber(num) .. "  ·  " .. wk:sub(1, 4)) or L["Earlier"]) .. "|r"
                    .. (w.levels > 0 and ("  |cff5cd68c+" .. w.levels .. " " .. L["lvl"] .. "|r") or ""),
                icon = "Interface\\Icons\\INV_Misc_Book_11",
                countText = ns.FormatDuration(w.t), valueText = ns.FormatMoney(w.earned),
                tip = TipLines({ L["Gold / hour"], ns.PerHour(w.earned, w.t) and ns.FormatMoney(ns.PerHour(w.earned, w.t)) or "-" },
                    { L["Experience"], ns.FormatNumber(w.xp) }, { L["Kills"], w.kills }, { L["Levels"], w.levels }),
            }
            for _, day in ipairs(w.days) do
                local dd = stats.days[day]
                local earned = dd.copper + dd.value
                local y, mo, da = day:match("(%d+)-(%d+)-(%d+)")
                entries[#entries + 1] = {
                    name = "   " .. (y and (da .. "." .. mo .. "." .. y) or day),
                    icon = "Interface\\Icons\\INV_Misc_PocketWatch_02",
                    countText = ns.FormatDuration(dd.t), valueText = ns.FormatMoney(earned), bar = earned / best,
                    tip = TipLines({ L["Gold / hour"], ns.PerHour(earned, dd.t) and ns.FormatMoney(ns.PerHour(earned, dd.t)) or "-" },
                        { L["Experience"], ns.FormatNumber(dd.xp) }, { L["Kills"], dd.kills }, { L["Levels"], dd.levels or 0 }),
                }
            end
        end
        return entries, L["Days show up once you have played with Track'n'Trace."]
    elseif mode == "runs" then
        local runs = {}
        if UI.scope == "account" then
            for _, ch in pairs(ns.db.chars) do for _, run in ipairs(ch.runs or {}) do runs[#runs + 1] = run end end
            table.sort(runs, function(a, b) return a.t > b.t end)
        else
            runs = ns.char.runs or {}
        end
        for _, run in ipairs(runs) do
            local earned = run.copper + run.loot
            entries[#entries + 1] = {
                name = (run.name or "?") .. "  |cff8c94a6" .. date("%d.%m. %H:%M", run.t) .. "|r",
                icon = "Interface\\Icons\\INV_Misc_Key_03",
                countText = ns.FormatDuration(run.elapsed), valueText = ns.FormatMoney(earned),
                tip = TipLines({ L["Kills"], run.kills }, { L["Raw gold"], ns.FormatMoney(run.copper) }, { L["Loot value"], ns.FormatMoney(run.loot) },
                    { L["Experience"], ns.FormatNumber(run.xp) },
                    { L["Gold / hour"], ns.PerHour(earned, run.elapsed) and ns.FormatMoney(ns.PerHour(earned, run.elapsed)) or "-" }),
            }
        end
        return entries, L["Dungeon runs show up after you finish one (laps must be on)."]
    elseif mode == "pvp" then
        local since = stats ~= ns.char.allTime and UI.scope ~= "account" and stats.startTime or nil
        local icon = UnitFactionGroup("player") == "Horde" and "Interface\\Icons\\INV_BannerPVP_01" or "Interface\\Icons\\INV_BannerPVP_02"
        for _, m in ipairs(ns.PvP:Matches(UI.scope, since)) do
            local running = m == ns.PvP.match
            local elapsed = m.elapsed or (time() - m.t)
            local result = m.result and ns.PvP.RESULT_TEXT[m.result] or (running and ("|cffffc23d" .. L["now"] .. "|r") or "")
            entries[#entries + 1] = {
                name = m.name .. "  |cff8c94a6" .. date("%d.%m. %H:%M", m.t) .. "|r  " .. result,
                icon = icon,
                countText = ns.FormatDuration(elapsed), valueText = ns.FormatNumber(m.hk) .. " " .. L["HK"],
                tip = TipLines({ L["Honorable kills"], m.hk }, { L["Killing blows"], m.pvpKills }, { L["Deaths"], m.pvpDeaths },
                    { L["Honor"], ns.FormatNumber(m.honor) },
                    { L["Honor / hour"], ns.PerHour(m.honor, elapsed) and ns.FormatNumber(ns.PerHour(m.honor, elapsed)) or "-" }),
            }
        end
        return entries, L["Battlegrounds and arenas show up here after you play one."]
    elseif mode == "party" then
        for _, m in ipairs(ns.Party:Rows()) do
            local drop = m.dropID and m.dropID > 0 and (C_Item.GetItemInfo(m.dropID) or ("item " .. m.dropID)) or "-"
            entries[#entries + 1] = {
                name = m.you and ("|cffffc23d" .. m.name .. L[" (you)|r"]) or m.name,
                icon = "Interface\\Icons\\INV_Misc_GroupNeedMore",
                countText = m.kills .. L[" kills"],
                valueText = ns.FormatMoney(m.gph) .. "|cff8c94a6/h|r",
                tip = TipLines({ L["XP / hour"], ns.FormatNumber(m.xph) }, { L["Session"], ns.FormatDuration(m.elapsed) },
                    { L["Best drop"], drop .. (m.dropV > 0 and ("  " .. ns.FormatMoney(m.dropV)) or "") }),
            }
        end
        return entries, L["Nobody in your group shares stats yet. They need Track'n'Trace too."]
    elseif mode == "chars" then
        for key, c in pairs(ns.db.chars) do
            if c.allTime then
                local r = ns.Rates(c.allTime, false)
                entries[#entries + 1] = {
                    name = key, icon = "Interface\\Icons\\INV_Misc_GroupNeedMore", sort = r.sum.total,
                    countText = r.goldPerHour and (ns.FormatMoney(r.goldPerHour) .. "/h") or "-",
                    valueText = ns.FormatMoney(r.sum.total),
                    tip = TipLines({ L["Gold on hand"], ns.FormatMoney(c.money) }, { L["Tracked"], ns.FormatDuration(c.allTime.elapsed) }, { L["Kills"], c.allTime.kills },
                        { L["Experience"], ns.FormatNumber(c.allTime.xp) }),
                }
            end
        end
        empty = L["No characters yet."]
    end
    if mode ~= "gear" and mode ~= "all" and mode ~= "mobs" then
        table.sort(entries, function(a, b) return (a.sort or 0) > (b.sort or 0) end)
    end
    return entries, empty
end

function UI:RefreshStats()
    local v = self.stats
    local c = ns.char
    local stats, info
    local buttons = {}
    local live = false

    if self.view == "session" then
        stats = c.session or EMPTY
        live = c.session ~= nil
        local state = ns.SessionState(c.session)
        if live then
            local r = ns.Rates(stats, true)
            info = UI.StatusDot(state) .. "  " .. STATE_TEXT[state] .. "  ·  " .. ns.FormatDuration(r.elapsed)
                .. L["  ·  since "] .. date("%H:%M", stats.startTime)
                .. (r.combatShare and (L["  ·  combat "] .. ns.FormatPercent(r.combatShare)) or "")
            buttons = {
                { L["Stop"], false, function() ns.StopSession() end },
                { L["New"], false, function() ns.StartSession(false) end },
                { stats.paused and L["Resume"] or L["Pause"], stats.paused, function() ns.TogglePause() end },
                { L["Lap"], false, function() ns.NewLap("manual") end },
            }
        else
            info = UI.StatusDot("none") .. L["  No active session"]
            buttons = { { L["Start"], true, function() ns.StartSession(false) end } }
        end
    elseif self.view == "all" then
        stats = self.scope == "account" and ns.AccountStats() or c.allTime
        info = L["Tracked "] .. ns.FormatDuration(stats.elapsed) .. L[" since "] .. date("%d.%m.%Y", stats.startTime)
        if self.scope == "account" then
            local gold = 0
            for _, ch in pairs(ns.db.chars) do gold = gold + (ch.money or 0) end
            info = info .. "  ·  " .. ns.FormatMoney(gold) .. L[" on all characters"]
        end
        buttons = {
            { L["Account"], self.scope == "account", function() UI.scope = "account"; UI:Refresh() end },
            { L["Character"], self.scope ~= "account", function()
                UI.scope = "char"
                if ns.db.settings.listMode == "chars" then ns.db.settings.listMode = "gear" end
                UI:Refresh()
            end },
        }
    else
        stats = c.history[self.detail]
        if not stats then
            self.detail = nil
            return self:Refresh()
        end
        info = (stats.label and ("|cffffffff" .. stats.label .. "|r  ·  ") or "")
            .. date("%d.%m. %H:%M", stats.startTime) .. "  ·  " .. ns.FormatDuration(stats.elapsed)
        local idx = self.detail
        buttons = {
            { L["Back"], false, function() UI.detail = nil; UI:Refresh() end },
            { L["Compare"], false, function() UI.picking, UI.detail = idx, nil; UI:Refresh() end },
            { L["Rename"], false, function()
                v.rename:SetText(stats.label or "")
                v.rename:Show()
                v.rename:SetFocus()
            end },
            { L["Report"], false, function() ns.Report:Show(stats) end },
            { L["Delete"], false, function()
                if UI.deleteArmed == idx then
                    UI.deleteArmed, UI.detail = nil, nil
                    ns.DeleteSession(idx)
                else
                    UI.deleteArmed = idx
                    ns.Print(L["click Delete again to remove this session."])
                    C_Timer.After(3, function() if UI.deleteArmed == idx then UI.deleteArmed = nil end end)
                end
            end },
        }
    end
    v.info:SetText(info)
    local bw = #buttons >= 5 and 48 or (#buttons >= 4 and 52 or 66)
    v.info:SetWidth(W - 2 * PAD - (bw + 4) * #buttons - 6)
    for _, b in ipairs(v.buttons) do b:SetWidth(bw) end
    SetButtons(v.buttons, buttons)

    local rates = ns.Rates(stats, live)
    local sum = rates.sum
    local function Rate(value, money)
        local r = ns.PerHour(value, rates.elapsed)
        if not r then return L["- / hour"] end
        return (money and ns.FormatMoney(r) or ns.FormatNumber(r)) .. L[" / hour"]
    end

    -- Goal
    local frac, label, eta
    if self.view == "session" and live then frac, label, eta = ns.GoalProgress(stats, rates) end
    v.goalText:SetShown(frac ~= nil)
    v.goalTrack:SetShown(frac ~= nil)
    v.goalFill:SetShown(frac ~= nil and frac > 0)
    if frac then
        v.goalText:SetText(L["GOAL  "] .. label .. "  ·  " .. ns.FormatPercent(frac)
            .. (eta and ("  ·  ~" .. ns.FormatDuration(eta)) or (frac >= 1 and L["  ·  done"] or "")))
        v.goalFill:SetWidth(math.max(1, (v.goalTrack:GetWidth() or 0) * frac))
    end

    -- Cards
    local xpSub = Rate(stats.xp, false)
    if rates.levelIn then xpSub = xpSub .. L["  ·  lvl "] .. ns.FormatDuration(rates.levelIn) end
    local trend = rates.trendPerHour and ("  ·  15m " .. ns.FormatMoney(rates.trendPerHour)) or ""
    local xpOther = math.max(0, stats.xp - stats.xpMob - stats.xpQuest)
    local cards = {
        { L["KILLS"], ns.FormatNumber(stats.kills), ns.FormatNumber(stats.killingBlows) .. " KB  ·  " .. stats.deaths .. L[" deaths"],
            TipLines({ L["Kills"] }, { L["Kills / hour"], rates.killsPerHour and ns.FormatNumber(rates.killsPerHour) or "-" },
                { L["Killing blows"], stats.killingBlows }, { L["Deaths"], stats.deaths },
                { L["Time in a group"], rates.elapsed > 0 and ns.FormatPercent(math.min(1, (stats.groupTime or 0) / rates.elapsed)) or "-" },
                { L["Time in combat"], rates.combatShare and ns.FormatPercent(rates.combatShare) or "-" }) },
        { L["RAW GOLD"], ns.FormatMoney(stats.copper), Rate(stats.copper, true) },
        { L["GEAR VALUE"], ns.FormatMoney(sum.gearValue), sum.gearCount .. L[" items"] },
        { L["OTHER LOOT"], ns.FormatMoney(sum.otherValue), sum.otherCount .. L[" items"] },
        { L["TOTAL EARNED"], ns.FormatMoney(sum.total), Rate(sum.total, true) .. trend,
            TipLines({ L["Total earned"] }, { L["Pace vs usual here"], live and ns.Coach:PaceText(stats) or "-" },
                { L["Gold / hour (coin + loot)"], rates.goldPerHour and ns.FormatMoney(rates.goldPerHour) or "-" },
                { L["Gold / hour (coin only)"], rates.coinPerHour and ns.FormatMoney(rates.coinPerHour) or "-" },
                { L["Items / hour"], ns.PerHour(sum.gearCount + sum.otherCount, rates.elapsed) and ns.FormatNumber(ns.PerHour(sum.gearCount + sum.otherCount, rates.elapsed)) or "-" },
                { L["Last 15 minutes"], rates.trendPerHour and (ns.FormatMoney(rates.trendPerHour) .. L[" / hour"]) or "-" }) },
        { L["EXPERIENCE"], ns.FormatNumber(stats.xp), xpSub,
            TipLines({ L["Experience"] }, { L["XP / hour"], rates.xpPerHour and ns.FormatNumber(rates.xpPerHour) or "-" },
                { L["From mobs"], ns.FormatNumber(stats.xpMob) }, { L["From quests"], ns.FormatNumber(stats.xpQuest) },
                { L["Other (exploring...)"], ns.FormatNumber(xpOther) },
                { L["XP per kill"], rates.xpPerKill and ns.FormatNumber(rates.xpPerKill) or "-" },
                { L["Kills to level"], rates.killsToLevel and ns.FormatNumber(rates.killsToLevel) or "-" },
                { L["Rested lasts"], rates.restedKills and (rates.restedKills .. L[" kills"]) or "-" },
                { L["Level in"], rates.levelIn and ns.FormatDuration(rates.levelIn) or "-" },
                { L["Questing or grinding here"], ns.Coach:QuestOrGrindText() or L["needs 3 quests and 10 kills here"] },
                { L["Ready to turn in"], ns.Quests.readyCount > 0 and (ns.FormatNumber(ns.Quests.readyXP) .. L[" XP in "] .. ns.Quests.readyCount .. L[" quests"]) or "-" }) },
    }
    for i, def in ipairs(cards) do
        local card = v.cards[i]
        card.label:SetText(def[1])
        card.value:SetText(def[2])
        card.sub:SetText(def[3])
        card.tip = def[4]
    end

    self:LayoutList(v.timeline:Set(stats, live))
    local available = ModesFor(self.view, self.scope, live)
    self:LayoutModes(available)

    -- List
    local mode = ns.db.settings.listMode
    if not available[mode] then mode = "gear" end
    for _, m in ipairs(v.modes) do m:SetPrimary(m.key == mode) end
    local entries, emptyText = ListEntries(mode, stats, sum, live)
    if UI.filter and UI.filter ~= "" then
        local filtered = {}
        for _, e in ipairs(entries) do
            local name = (e.name or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", ""):lower()
            if name:find(UI.filter, 1, true) then filtered[#filtered + 1] = e end
        end
        entries = filtered
        emptyText = L["Nothing matches \""] .. UI.filter .. "\"."
    end
    v.empty:SetText(emptyText)
    v.empty:SetShown(#entries == 0)

    -- Quality chips for loot lists
    if mode == "gear" or mode == "all" then
        local parts = {}
        for q = 0, 5 do
            local n = sum.quality[q]
            if n and n > 0 then
                local r, g, b = UI.QualityColor(q)
                parts[#parts + 1] = ns.Swatch(r, g, b, 7) .. " " .. n
            end
        end
        v.chips:SetText(table.concat(parts, "     ") .. (ns.db.settings.hideGrey and L["     |cff8c94a6grey hidden|r"] or ""))
    elseif mode == "mobs" then
        v.chips:SetText(L["value per kill uses looted corpses  ·  hover a mob for drop rates"])
    elseif mode == "ledger" then
        v.chips:SetText(L["every change in money, sorted by size"])
    elseif mode == "laps" then
        v.chips:SetText(ns.db.settings.autoLap and L["a new lap starts when you change zone, or press Lap"] or L["press Lap to start a new lap"])
    elseif mode == "party" then
        v.chips:SetText(L["group members with Track'n'Trace, best gold per hour first"])
    elseif mode == "best" then
        v.chips:SetText(L["your personal records on this character"])
    elseif mode == "days" then
        v.chips:SetText(L["weeks and days: time played, gold and levels"])
    elseif mode == "runs" then
        v.chips:SetText(L["each dungeon visit, newest first"])
    elseif mode == "pvp" then
        local hph = ns.PvP:HonorPerHour(stats)
        v.chips:SetText(L["W-L"] .. " " .. (stats.bgWins or 0) .. "-" .. (stats.bgLosses or 0) .. "  ·  " .. ns.FormatNumber(stats.hk or 0) .. " " .. L["HK"]
            .. "  ·  " .. ns.FormatNumber(stats.pvpKills or 0) .. " " .. L["KB"] .. "  ·  " .. ns.FormatNumber(stats.honor or 0) .. " " .. L["honor"]
            .. (hph and ("  ·  " .. ns.FormatNumber(hph) .. L["/h"]) or ""))
    elseif mode == "coach" then
        local text, p = ns.Coach:PaceText(c.session)
        local best, leveling = ns.Coach:Suggestion(ns.CurrentZone())
        v.chips:SetText((text and (L["pace "] .. text .. L[" vs your usual "] .. ns.FormatMoney(p.usual) .. L["/h here"]) or L["pace shows after 15 minutes in a zone you know"])
            .. (best and (L["  ·  best for you: "] .. best.zone) or ""))
    else
        v.chips:SetText("")
    end

    local wide = mode == "zones" or mode == "chars" or mode == "laps" or mode == "party" or mode == "best" or mode == "coach"
        or mode == "days" or mode == "runs" or mode == "pvp"
    local visible = v.visibleRows
    self.offset = math.min(self.offset or 0, math.max(0, #entries - visible))
    for i, r in ipairs(v.rows) do
        local e = i <= visible and entries[i + self.offset] or nil
        r.entry = e
        r:SetShown(e ~= nil)
        if e then
            r.icon:SetTexture(e.icon)
            r.name:SetText(e.name)
            r.count:SetWidth(wide and 80 or 44)
            r.count:SetText(e.countText)
            r.value:SetText(e.valueText)
            r.bar:SetShown(e.bar ~= nil and e.bar > 0)
            if e.bar then r.bar:SetWidth(math.max(1, (W - 2 * PAD - 160) * e.bar)) end
        end
    end
    v.scroll:Update(self.offset, visible, #entries)

    local source = ns.AuctionSource()
    local footer = L["Value: "] .. (ns.db.settings.price.mode == "vendor" and L["vendor only"]
        or (L["vendor and "] .. (source or L["auction (install Auctionator)"])))
    local n, nextIn = ns.InstanceStatus()
    if n > 0 then
        footer = footer .. L["  ·  instances "] .. n .. "/" .. ns.INSTANCE_LIMIT
            .. (n >= ns.INSTANCE_LIMIT and nextIn and (L["  ·  next in "] .. ns.FormatDuration(nextIn)) or "")
    end
    if sum.pending then footer = footer .. L["  ·  loading item data..."] end
    v.footer:SetText(footer)
end

function UI:RefreshHistory()
    local v = self.history
    local list = ns.char.history
    v.head:SetText(self.picking and L["|cffffc23dPick a session to compare with|r"] or (#list .. L[" sessions  ·  short ones are dimmed"]))
    v.cancel:SetShown(self.picking ~= nil)
    local maxOffset = math.max(0, #list - HIST_ROWS)
    self.histOffset = math.min(self.histOffset or 0, maxOffset)
    v.empty:SetShown(#list == 0)
    for i, r in ipairs(v.rows) do
        local idx = i + self.histOffset
        local s = list[idx]
        r.index = idx
        r:SetShown(s ~= nil)
        if s then
            local items = 0
            for _, n in pairs(s.items) do items = items + n end
            local sum = ns.Summarize(s)
            r.date:SetText((s.label and (s.label .. "  |cff8c94a6") or "") .. date("%a %d.%m.  %H:%M", s.startTime)
                .. (s.label and "|r" or "") .. (s.auto and L["  |cff8c94a6auto|r"] or "")
                .. (self.picking == idx and L["  |cffffc23d(selected)|r"] or ""))
            r.dur:SetText(ns.FormatDuration(s.elapsed))
            r.line:SetText(ns.FormatNumber(s.kills) .. L[" kills  ·  "] .. ns.FormatMoney(sum.total) .. L[" earned  ·  "]
                .. items .. L[" items  ·  "] .. ns.FormatNumber(s.xp) .. " xp")
            r:SetAlpha(s.elapsed < SHORT_SESSION and 0.5 or 1)
        end
    end
    v.scroll:Update(self.histOffset, HIST_ROWS, #list)
end

local function TopZone(s)
    local best, t = "-", -1
    for zone, z in pairs(s.zones or {}) do
        if z.t > t then best, t = zone, z.t end
    end
    return best
end

function UI:RefreshCompare()
    local v = self.compareView
    local list = ns.char.history
    local a, b = list[self.compare[1]], list[self.compare[2]]
    if not a or not b then self.compare = nil return self:Refresh() end
    local function Head(s) return s.label or date("%d.%m. %H:%M", s.startTime) end
    v.headA:SetText(Head(a))
    v.headB:SetText(Head(b))
    local function Values(s)
        local r = ns.Rates(s, false)
        local items = 0
        for _, n in pairs(s.items) do items = items + n end
        return {
            ns.FormatDuration(s.elapsed), ns.FormatNumber(s.kills),
            r.killsPerHour and ns.FormatNumber(r.killsPerHour) or "-",
            ns.FormatMoney(s.copper), ns.FormatMoney(r.sum.gearValue + r.sum.otherValue), ns.FormatMoney(r.sum.total),
            r.goldPerHour and ns.FormatMoney(r.goldPerHour) or "-", ns.FormatNumber(s.xp),
            r.xpPerHour and ns.FormatNumber(r.xpPerHour) or "-", tostring(s.deaths or 0), tostring(items), TopZone(s),
        }
    end
    local va, vb = Values(a), Values(b)
    for i, cells in ipairs(v.cells) do
        cells[1]:SetText(va[i])
        cells[2]:SetText(vb[i])
    end
end

function UI:RefreshSettings()
    local v = self.settings
    v.sub:Update()
    for key, p in pairs(v.pages) do p:SetShown(key == self.settingsTab) end
    for _, w in ipairs(v.widgets) do w:Update() end
    local kind = ns.db.settings.goal.kind
    v.goalGold:SetShown(kind == "gold"); v.goalGoldStep:SetShown(kind == "gold")
    v.goalKills:SetShown(kind == "kills"); v.goalKillsStep:SetShown(kind == "kills")
    v.goalLevel:SetShown(kind == "level"); v.goalLevelStep:SetShown(kind == "level")
    local n = 0
    for _ in pairs(ns.db.settings.itemRules) do n = n + 1 end
    v.rules:SetText(n == 0 and L["No item rules yet."] or (n .. (n == 1 and L[" item has"] or L[" items have"]) .. L[" a price rule."]))
    if v.hudRows then
        local fields = ns.db.settings.hud.fields
        for i, row in ipairs(v.hudRows) do
            local f = ns.Hud.BY_KEY[fields[i]]
            if row.label and row.label.SetText then row.label:SetText(f and f.name or "") end
        end
    end
    local snaps = ns.Backup:Snapshots()
    for i, row in ipairs(v.snaps) do
        local snap = snaps[i]
        row.text:SetShown(snap ~= nil)
        row.button:SetShown(snap ~= nil)
        if snap then
            row.text:SetText(date("%d.%m. %H:%M", snap.t) .. "  ·  " .. (snap.reason or "") .. "  |cff8c94a6" .. (snap.key or "") .. "|r")
        end
    end
    v.noSnaps:SetShown(#snaps == 0)
    local hidden, watched = 0, 0
    for _ in pairs(ns.db.settings.ignoredMobs) do hidden = hidden + 1 end
    for _ in pairs(ns.db.settings.watch) do watched = watched + 1 end
    v.hiddenInfo:SetText(hidden .. (hidden == 1 and L[" mob hidden"] or L[" mobs hidden"]))
    v.watchInfo:SetText(watched .. (watched == 1 and L[" item watched"] or L[" items watched"]))
    local source = ns.AuctionSource()
    v.prices:SetText(source and (L["Auction prices come from "] .. source .. L[". Scan the auction house there to keep them fresh."])
        or L["No auction addon found, so only vendor prices are used. Install Auctionator (or TSM) and scan the auction house."])
end
