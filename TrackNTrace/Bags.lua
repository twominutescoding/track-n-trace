local ADDON, ns = ...
local L = ns.L

-- Bag space forecast: how fast loot fills your bags, and a warning before
-- they are full.
local B = {}
ns.Bags = B

local WINDOW = 20 * 60    -- seconds of samples used for the rate
local MIN_SPAN = 5 * 60   -- need at least this much history for a forecast
local LOW_SLOTS = 2
local BAG_ICON = "Interface\\Icons\\INV_Misc_Bag_08"

local samples = {}
local warnedForecast, warnedLow = false, false

-- Free slots in general-purpose bags (profession bags don't count).
function B:Free()
    local free, total = 0, 0
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local f, family = C_Container.GetContainerNumFreeSlots(bag)
        if f and (family == 0 or family == nil) then
            free = free + f
            total = total + (C_Container.GetContainerNumSlots(bag) or 0)
        end
    end
    return free, total
end

function B:Sample()
    local now = GetTime()
    local free = self:Free()
    local last = samples[#samples]
    -- Selling or deleting frees slots; start over from the new level.
    if last and free > last.free then wipe(samples) end
    samples[#samples + 1] = { t = now, free = free }
    while samples[1] and now - samples[1].t > WINDOW do table.remove(samples, 1) end
    self:Check(free)
end

-- Minutes until the bags are full, or nil when it can't be told yet.
function B:Forecast()
    local free = self:Free()
    local first = samples[1]
    if not first then return nil, free end
    local span = GetTime() - first.t
    if span < MIN_SPAN then return nil, free end
    local used = first.free - free
    if used <= 0 then return nil, free end
    return free / (used / (span / 60)), free
end

function B:Check(free)
    if not ns.db then return end
    local s = ns.db.settings.bags
    if not s.warn or not ns.Alerts.anchor then return end
    local minutes = self:Forecast()
    if free <= LOW_SLOTS then
        if not warnedLow then
            warnedLow = true
            ns.Alerts:Toast({ icon = BAG_ICON, title = L["Bags almost full"],
                sub = free == 0 and L["No free slots left"] or (free .. (free == 1 and L[" slot"] or L[" slots"]) .. L[" left"]),
                color = ns.UI.C.warn })
        end
    else
        warnedLow = false
    end
    if minutes and minutes <= s.minutes and free > LOW_SLOTS then
        if not warnedForecast then
            warnedForecast = true
            ns.Alerts:Toast({ icon = BAG_ICON, title = L["Bags full in ~"] .. math.max(1, math.floor(minutes + 0.5)) .. L[" min"],
                sub = free .. L[" slots left  ·  time for a vendor run"], color = ns.UI.C.warn })
        end
    elseif not minutes or minutes > s.minutes * 1.5 then
        warnedForecast = false
    end
end

function B:Update()
    if not ns.char then return end
    local free = self:Free()
    local last = samples[#samples]
    if not last or free > last.free then
        if last then wipe(samples) end
        samples[1] = { t = GetTime(), free = free }
    end
    self:Check(free)
    ns.Changed()
end

-- "12 free · ~14m"
function B:Text()
    local minutes, free = self:Forecast()
    return free .. L[" free"] .. (minutes and ("  ·  ~" .. ns.FormatDuration(minutes * 60)) or "")
end
