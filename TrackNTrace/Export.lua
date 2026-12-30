local ADDON, ns = ...
local L = ns.L

-- A window with selectable text to copy a session summary or a CSV.
local Export = {}
ns.Export = Export

local W, H = 440, 320

function Export:Build()
    local UI, C = ns.UI, ns.UI.C
    local f = CreateFrame("Frame", "TrackNTraceExport", UIParent)
    self.frame = f
    f:SetSize(W, H)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    tinsert(UISpecialFrames, "TrackNTraceExport")
    UI.Backdrop(f)

    local mark = UI.Tex(f, "ARTWORK", C.accent)
    mark:SetSize(3, 14)
    mark:SetPoint("TOPLEFT", 12, -12)
    self.title = UI.Text(f, 12, C.text)
    self.title:SetPoint("LEFT", mark, "RIGHT", 8, 0)
    local hint = UI.Text(f, 9, C.muted, "RIGHT")
    hint:SetPoint("TOPRIGHT", -40, -14)
    hint:SetText(L["Ctrl+C to copy"])
    local close = UI.Button(f, 20, 18, false, 11)
    close:SetPoint("TOPRIGHT", -8, -9)
    close.text:SetText("x")
    close:SetScript("OnClick", function() f:Hide() end)

    local scroll = CreateFrame("ScrollFrame", nil, f)
    scroll:SetPoint("TOPLEFT", 12, -36)
    scroll:SetPoint("BOTTOMRIGHT", -12, 12)
    self.scroll = scroll

    -- Import mode: a button and a status line under the text.
    self.status = UI.Text(f, 10, C.muted)
    self.status:SetPoint("BOTTOMLEFT", 12, 16)
    self.status:SetWidth(W - 150)
    self.action = UI.Button(f, 120, 22, true, 10)
    self.action:SetPoint("BOTTOMRIGHT", -12, 10)
    self.action:SetScript("OnClick", function() Export:OnAction() end)
    self.action:Hide()
    UI.Tex(f, "BACKGROUND", C.panel):SetAllPoints(scroll)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFont(UI.FONT, 11, "")
    edit:SetTextColor(unpack(C.text))
    edit:SetWidth(W - 40)
    edit:SetTextInsets(8, 8, 8, 8)
    edit:SetMaxLetters(0)
    edit:SetScript("OnEscapePressed", function() f:Hide() end)
    scroll:SetScrollChild(edit)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, edit:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 40)))
    end)
    self.edit = edit
end

local function SetMode(self, import)
    self.importing = import or nil
    self.action:SetShown(import)
    self.status:SetShown(import)
    self.scroll:SetPoint("BOTTOMRIGHT", -12, import and 40 or 12)
end

function Export:ShowImport()
    if not self.frame then self:Build() end
    SetMode(self, true)
    self.parsed, self.armed, self.done = nil, nil, nil
    self.title:SetText(L["Import backup"])
    self.status:SetText(L["Paste a backup code here with Ctrl+V, then press Import."])
    self.action.text:SetText(L["Import"])
    self.edit:SetText("")
    self.frame:Show()
    self.edit:SetFocus()
end

function Export:OnAction()
    if self.done then
        ns.Backup:Reload()
        return
    end
    local parsed, err = ns.Backup:Parse(self.edit:GetText())
    if not parsed then
        self.status:SetText("|cfff07373" .. err .. "|r")
        self.armed = nil
        self.action.text:SetText(L["Import"])
        return
    end
    if not self.armed then
        self.armed = true
        self.status:SetText(ns.Backup:Describe(parsed) .. L["  ·  this replaces the current data"])
        self.action.text:SetText(L["Click again to replace"])
        return
    end
    ns.Backup:Apply(parsed)
    self.done = true
    self.status:SetText("|cff5cd68c" .. L["Imported. Reload to finish."] .. "|r")
    self.action.text:SetText(L["Reload UI"])
end

function Export:Show(title, text)
    if not self.frame then self:Build() end
    SetMode(self, false)
    self.title:SetText(title)
    self.edit:SetText(text)
    self.frame:Show()
    self.edit:SetFocus()
    self.edit:HighlightText()
end

local function Plain(copper)
    return (ns.FormatMoney(copper):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

function Export:Session(s)
    if not s then ns.Print(L["nothing to export yet."]) return end
    local live = s == ns.char.session
    local r = ns.Rates(s, live)
    local lines = {
        "Track'n'Trace session" .. (s.label and (" - " .. s.label) or ""),
        date("%d.%m.%Y %H:%M", s.startTime) .. "  (" .. ns.FormatDuration(r.elapsed) .. ")",
        "",
        L["Kills: "] .. s.kills .. " (" .. s.killingBlows .. L[" killing blows, "] .. s.deaths .. L[" deaths)"],
        L["Raw gold: "] .. Plain(s.copper),
        L["Gear value: "] .. Plain(r.sum.gearValue),
        L["Other loot: "] .. Plain(r.sum.otherValue),
        L["Total earned: "] .. Plain(r.sum.total) .. (r.goldPerHour and ("  (" .. Plain(r.goldPerHour) .. L[" / hour)"]) or ""),
        L["Experience: "] .. ns.FormatNumber(s.xp) .. (r.xpPerHour and ("  (" .. ns.FormatNumber(r.xpPerHour) .. L[" / hour)"]) or ""),
        "",
        L["Top items:"],
    }
    for i = 1, math.min(10, #r.sum.list) do
        local e = r.sum.list[i]
        lines[#lines + 1] = "  " .. e.count .. "x " .. (C_Item.GetItemInfo(e.link) or e.link:match("%[(.-)%]") or "?") .. "  " .. Plain(e.total)
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = L["Top mobs:"]
    local mobs = ns.MobRows(s)
    for i = 1, math.min(10, #mobs) do
        local m = mobs[i]
        lines[#lines + 1] = "  " .. m.count .. "x " .. m.name .. (m.value > 0 and ("  " .. Plain(m.perKill) .. L[" / kill"]) or "")
    end
    self:Show(L["Export session"], table.concat(lines, "\n"))
end

function Export:History(list)
    local rows = { "date,label,minutes,kills,killing_blows,deaths,raw_copper,loot_value_copper,total_copper,gold_per_hour_copper,xp,xp_per_hour" }
    for _, s in ipairs(list) do
        local r = ns.Rates(s, false)
        local label = (s.label or ""):gsub(",", " ")
        rows[#rows + 1] = table.concat({
            date("%Y-%m-%d %H:%M", s.startTime), label, math.floor(s.elapsed / 60), s.kills, s.killingBlows, s.deaths,
            s.copper, math.floor(r.sum.gearValue + r.sum.otherValue), math.floor(r.sum.total),
            math.floor(r.goldPerHour or 0), s.xp, math.floor(r.xpPerHour or 0),
        }, ",")
    end
    self:Show(L["Export history (CSV)"], table.concat(rows, "\n"))
end
