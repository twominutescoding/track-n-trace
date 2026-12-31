local ADDON, ns = ...
local L = ns.L

-- PvP counter: honorable kills, killing blows, deaths and honor for each
-- battleground or arena match and for the session. The counter strip shows
-- itself in a match and, if you like, everywhere.
local P = {}
ns.PvP = P

local MAX_MATCHES = 50
local H = 34
local CELL_PAD = 10
local CELLS = 7

-- Built on first use from the client's own (localized) message formats.
local HK_RANK, HK_NORANK, HONOR_AWARD
local function BuildPatterns()
    HK_RANK = ns.PatternFrom(COMBATLOG_HONORGAIN)          -- "%s dies, honorable kill Rank: %s (Estimated Honor Points: %d)"
    HK_NORANK = ns.PatternFrom(COMBATLOG_HONORGAIN_NO_RANK) -- "%s dies, honorable kill (Estimated Honor Points: %d)"
    HONOR_AWARD = ns.PatternFrom(COMBATLOG_HONORAWARD)      -- "You have been awarded %d honor points."
end

local honorSeen = false   -- once honor messages arrive, they are the HK source
local lastHonorAt = -100

-- "pvp" (battleground) or "arena" while inside one, else nil.
function P:Kind()
    local inside, kind = IsInInstance()
    if ns.IsSecret(inside) or ns.IsSecret(kind) or not inside then return nil end
    if kind == "pvp" or kind == "arena" then return kind end
end

-- Adds to the session, all-time stats and the running match.
local function Add(field, n)
    ns.Each(function(s) s[field] = (s[field] or 0) + n end)
    if P.match then P.match[field] = (P.match[field] or 0) + n end
end

---------------------------------------------------------------------------
-- Counting
---------------------------------------------------------------------------

function P:OnHonor(msg)
    if not msg or ns.IsSecret(msg) then return end
    if not (HK_RANK or HK_NORANK or HONOR_AWARD) then BuildPatterns() end
    local honor
    if HK_RANK then
        local _, _, n = msg:match(HK_RANK)
        honor = tonumber(n)
    end
    if not honor and HK_NORANK then
        local _, n = msg:match(HK_NORANK)
        honor = tonumber(n)
    end
    if honor then
        honorSeen, lastHonorAt = true, GetTime()
        Add("hk", 1)
        Add("honor", honor)
    elseif HONOR_AWARD then
        local n = tonumber(msg:match(HONOR_AWARD))
        if n then Add("honor", n) end
    end
    ns.Changed()
end

-- A player died near you (PARTY_KILL). kb: you or your pet landed the blow.
function P:OnKill(kb)
    if kb then Add("pvpKills", 1) end
    -- Without honor messages (grey targets, or a client that sends none),
    -- the kill itself counts as the honorable kill.
    if not honorSeen then
        local at = GetTime()
        C_Timer.After(1.5, function()
            if not honorSeen and math.abs(lastHonorAt - at) > 2 then Add("hk", 1); ns.Changed() end
        end)
    end
    ns.Changed()
end

function P:OnDeath()
    if self.match then Add("pvpDeaths", 1) end
end

---------------------------------------------------------------------------
-- Matches
---------------------------------------------------------------------------

function P:Check()
    if not ns.char then return end
    local kind = self:Kind()
    -- A match saved before a /reload or disconnect.
    if not self.match and ns.char.pvpMatch then self.match = ns.char.pvpMatch end
    if self.match and (not kind or time() - self.match.t > 3 * 3600) then self:Finish() end
    if kind and not self.match then
        local name = GetInstanceInfo()
        if not name or ns.IsSecret(name) or name == "" then name = kind == "arena" and L["Arena"] or L["Battleground"] end
        self.match = { name = name, kind = kind, t = time(), hk = 0, pvpKills = 0, pvpDeaths = 0, honor = 0 }
        ns.char.pvpMatch = self.match
    end
    self:Update()
    ns.Changed()
end

-- winner: faction or team index from PVP_MATCH_COMPLETE, else asked for.
function P:CheckWinner(winner)
    local m = self.match
    if not m or m.result then return end
    if winner == nil and GetBattlefieldWinner then
        local ok, w = pcall(GetBattlefieldWinner)
        if ok then winner = w end
    end
    if winner == nil or ns.IsSecret(winner) then return end
    local mine
    if m.kind == "arena" and GetBattlefieldArenaFaction then
        local ok, f = pcall(GetBattlefieldArenaFaction)
        if ok and not ns.IsSecret(f) then mine = f end
    else
        local f = UnitFactionGroup("player")
        mine = (f == "Horde" and 0) or (f == "Alliance" and 1) or nil
    end
    if mine == nil then return end
    if winner == 255 then m.result = "draw" else m.result = (winner == mine) and "win" or "loss" end
    m.elapsed = time() - m.t
    -- A moment later, so the last honor of the match is in.
    C_Timer.After(2, function() ns.Announce:Match(m) end)
    ns.Changed()
end

function P:Finish()
    local m = self.match
    self.match = nil
    if ns.char then ns.char.pvpMatch = nil end
    if not m or not ns.char then return end
    m.elapsed = m.elapsed or (time() - m.t)
    -- Left in the first seconds with nothing done: not worth a row.
    if m.elapsed < 60 and m.hk == 0 and m.honor == 0 and not m.result then return end
    ns.Each(function(s)
        s.bgs = (s.bgs or 0) + 1
        s.bgTime = (s.bgTime or 0) + m.elapsed
        if m.result == "win" then s.bgWins = (s.bgWins or 0) + 1 end
        if m.result == "loss" then s.bgLosses = (s.bgLosses or 0) + 1 end
    end)
    ns.char.pvp = ns.char.pvp or {}
    table.insert(ns.char.pvp, 1, m)
    while #ns.char.pvp > MAX_MATCHES do table.remove(ns.char.pvp) end
    ns.Changed()
end

-- Matches since a time (nil = all), newest first, across characters for "account".
function P:Matches(scope, since)
    local list = {}
    local function AddFrom(c)
        for _, m in ipairs(c.pvp or {}) do
            if not since or m.t >= since then list[#list + 1] = m end
        end
    end
    if scope == "account" then
        for _, c in pairs(ns.db.chars) do AddFrom(c) end
        table.sort(list, function(a, b) return a.t > b.t end)
    else
        AddFrom(ns.char)
    end
    if self.match and (not since or self.match.t >= since) then table.insert(list, 1, self.match) end
    return list
end

-- Honor per hour of battleground time, counting the running match.
function P:HonorPerHour(s)
    local t = (s.bgTime or 0) + ((self.match and not self.match.result) and (time() - self.match.t) or 0)
    return ns.PerHour(s.honor or 0, t)
end

function P:HasData(s)
    return self.match ~= nil or (s and ((s.hk or 0) > 0 or (s.bgs or 0) > 0 or (s.pvpKills or 0) > 0))
end

local RESULT_TEXT = { win = "|cff5cd68c" .. L["Win"] .. "|r", loss = "|cfff07373" .. L["Loss"] .. "|r", draw = L["Draw"] }
P.RESULT_TEXT = RESULT_TEXT

---------------------------------------------------------------------------
-- Counter strip
---------------------------------------------------------------------------

function P:Build()
    local UI, C = ns.UI, ns.UI.C
    local s = ns.db.settings.pvp
    local f = CreateFrame("Button", "TrackNTracePvP", UIParent)
    self.frame = f
    f:SetHeight(H)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:RegisterForClicks("LeftButtonUp")
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if not ns.db.settings.hud.locked then self:StartMoving() end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        ns.SavePosition(self, s)
        ns.RestorePosition(self, s)
    end)
    f:SetScript("OnClick", function()
        if IsShiftKeyDown() or IsAltKeyDown() then ns.Announce:PostNow(true) else P:OpenList() end
    end)
    f:SetScript("OnEnter", function(self) P:ShowTooltip(self) end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ns.RestorePosition(f, s, -140, 250)
    UI.Backdrop(f)
    f:Hide()

    self.cells = {}
    for i = 1, CELLS do
        local cell = {}
        cell.label = UI.Text(f, 8, C.muted)
        cell.value = UI.Text(f, 11, C.text)
        cell.sep = UI.Tex(f, "ARTWORK", C.border)
        self.cells[i] = cell
    end

    local events = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "CHAT_MSG_COMBAT_HONOR_GAIN",
            "UPDATE_BATTLEFIELD_SCORE", "PVP_MATCH_COMPLETE" }) do
        pcall(events.RegisterEvent, events, e) -- not every event exists on every client
    end
    events:SetScript("OnEvent", function(_, event, ...)
        if event == "CHAT_MSG_COMBAT_HONOR_GAIN" then P:OnHonor(...)
        elseif event == "UPDATE_BATTLEFIELD_SCORE" then P:CheckWinner()
        elseif event == "PVP_MATCH_COMPLETE" then P:CheckWinner((...))
        else P:Check() end
    end)
    self:Check()
end

function P:OpenList()
    ns.db.settings.listMode = "pvp"
    ns.UI.view = self.match and ns.char.session and "session" or "all"
    ns.UI:Show()
end

function P:Shown()
    local mode = ns.db.settings.pvp.show
    if mode == "off" or not ns.char then return false end
    return mode == "always" or self.match ~= nil
end

function P:Update()
    if not self.frame then return end
    self.frame:SetShown(self:Shown())
    self.frame:SetAlpha(ns.db.settings.hud.alpha or 1)
    self.frame:SetScale(ns.db.settings.hud.scale or 1)
    self:Refresh()
end

function P:Refresh()
    local f = self.frame
    if not f then return end
    if f:IsShown() ~= self:Shown() then f:SetShown(self:Shown()) end
    if not f:IsShown() then return end
    local m = self.match
    local defs
    if m then
        defs = {
            { m.name:upper(), m.result and RESULT_TEXT[m.result] or ns.FormatDuration(time() - m.t) },
            { L["HK"], ns.FormatNumber(m.hk) },
            { L["KB"], ns.FormatNumber(m.pvpKills) },
            { L["DEATHS"], ns.FormatNumber(m.pvpDeaths) },
            { L["HONOR"], ns.FormatNumber(m.honor) },
        }
    else
        local s = ns.char.session or ns.char.allTime
        local hph = self:HonorPerHour(s)
        defs = {
            { L["PVP"], ns.char.session and L["session"] or L["all time"] },
            { L["HK"], ns.FormatNumber(s.hk or 0) },
            { L["KB"], ns.FormatNumber(s.pvpKills or 0) },
            { L["HONOR"], ns.FormatNumber(s.honor or 0) },
            { L["HONOR / H"], hph and ns.FormatNumber(hph) or "-" },
            { L["W-L"], (s.bgWins or 0) .. "-" .. (s.bgLosses or 0) },
        }
    end
    local x = 0
    for i, cell in ipairs(self.cells) do
        local d = defs[i]
        cell.label:SetShown(d ~= nil)
        cell.value:SetShown(d ~= nil)
        cell.sep:SetShown(d ~= nil and i > 1)
        if d then
            cell.label:SetText(d[1])
            cell.value:SetText(d[2])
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
    end
    f:SetSize(x, H)
end

function P:ShowTooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L["PvP counter"], 1, 0.76, 0.24)
    local function Block(title, s)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(title, 0.55, 0.58, 0.65)
        local function Line(l, r) GameTooltip:AddDoubleLine(l, r, 0.6, 0.6, 0.6, 1, 1, 1) end
        Line(L["Honorable kills"], ns.FormatNumber(s.hk or 0))
        Line(L["Killing blows"], ns.FormatNumber(s.pvpKills or 0))
        Line(L["Honor"], ns.FormatNumber(s.honor or 0))
        local hph = self:HonorPerHour(s)
        Line(L["Honor / hour"], hph and ns.FormatNumber(hph) or "-")
        Line(L["Wins - losses"], (s.bgWins or 0) .. " - " .. (s.bgLosses or 0))
    end
    if ns.char.session then Block(L["This session"], ns.char.session) end
    Block(L["All time"], ns.char.allTime)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["Click: list of matches  ·  Drag to move"], 0.5, 0.5, 0.5)
    GameTooltip:AddLine(L["Shift- or alt-click: post stats to your group"], 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

-- /tnt pvp: auto -> always -> off.
function P:CycleMode()
    local s = ns.db.settings.pvp
    s.show = (s.show == "auto" and "always") or (s.show == "always" and "off") or "auto"
    local names = { auto = L["auto (battlegrounds and arenas)"], always = L["always"], off = L["off"] }
    ns.Print(L["PvP counter: "] .. names[s.show])
    self:Update()
end
