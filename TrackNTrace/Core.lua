local ADDON, ns = ...
local L = ns.L

ns.version = C_AddOns and C_AddOns.GetAddOnMetadata(ADDON, "Version") or "dev"
if ns.version:find("^@") then ns.version = "dev" end

local MAX_HISTORY = 30
local MAX_LOG = 150
local GUID_CACHE_LIMIT = 600
ns.BUCKET = 300           -- timeline bucket length in seconds of session time
ns.INSTANCE_LIMIT = 5     -- instances per hour on Forever
ns.UNKNOWN_MOB = L["Unknown (instance)"]

-- Midnight/Forever "secret values": comparing, indexing or doing math on one
-- throws, so every value coming from an event or Unit* call is checked first.
ns.secretHits = 0
local function IsSecret(v)
    if issecretvalue ~= nil and issecretvalue(v) == true then
        ns.secretHits = ns.secretHits + 1
        return true
    end
    return false
end
ns.IsSecret = IsSecret

function ns.Print(msg)
    print("|cffffc23dTrack'n'Trace|r: " .. msg)
end

local DEFAULTS = {
    autoSession = true,
    report = true,            -- report card when a session ends
    autoLap = true,           -- new lap when the zone changes
    pauseAFK = true,
    pauseAtVendor = true,     -- merchant, mail, AH and bank time doesn't count
    idleMinutes = 5,          -- 0 = off
    listMode = "gear",
    hideGrey = false,
    openMode = "full",        -- what the minimap icon opens: "full" or "compact"
    minimap = { hide = false, angle = 220 },
    frame = { point = "CENTER", x = 0, y = 0 },
    mini = { expanded = false, tab = "recent" },
    hud = { show = true, locked = false, hideInCombat = false, alpha = 1, clickThrough = false,
        vertical = false, scale = 1, fields = nil, enabled = nil }, -- fields/enabled filled by Hud
    alerts = { enabled = true, sound = true, threshold = 50000, epic = 5 }, -- epic tier = threshold x epic
    tooltips = { enabled = true, shift = false },
    price = { mode = "best", ahCut = true, disenchant = false, staleDays = 7 },
    goal = { kind = "off", gold = 500000, kills = 200, level = 0 },
    itemRules = {},           -- itemID -> "vendor" | "exclude" | copper
    bags = { warn = true, minutes = 10 },
    coach = { alerts = true },
    merchant = { sellGreys = false, repair = false },
    ahList = { auto = true, ratio = 3, minPrice = 10000 },
    rested = { alert = true },
    ignoredMobs = {},         -- mob name -> true
    watch = {},               -- itemID -> true
    party = { share = true },
    pvp = { show = "auto" },  -- PvP counter: "auto" (in a match), "always" or "off"
    announce = { dungeon = false, pvp = false, sign = "name" }, -- group chat line at the end; sign: "name" | "url" | "off"
}

local function ApplyDefaults(t, d)
    for k, v in pairs(d) do
        if t[k] == nil then
            t[k] = type(v) == "table" and CopyTable(v) or v
        elseif type(v) == "table" and type(t[k]) == "table" then
            ApplyDefaults(t[k], v)
        end
    end
end

local STAT_FIELDS = {
    elapsed = 0, kills = 0, killingBlows = 0, xp = 0, levels = 0, copper = 0,
    deaths = 0, combat = 0, xpMob = 0, xpMobBase = 0, xpKills = 0, xpQuest = 0, groupTime = 0, quests = 0,
    hk = 0, pvpKills = 0, pvpDeaths = 0, honor = 0, bgs = 0, bgWins = 0, bgLosses = 0, bgTime = 0,
}
local STAT_TABLES = { "items", "mobs", "mobLoot", "sources", "zones", "ledger", "mobXP", "days" }

-- Fills fields added in later versions, so old saved stats keep working.
function ns.EnsureStats(s)
    for k, v in pairs(STAT_FIELDS) do if s[k] == nil then s[k] = v end end
    for _, k in ipairs(STAT_TABLES) do if s[k] == nil then s[k] = {} end end
    s.startTime = s.startTime or GetServerTime()
    return s
end

local function NewStats()
    local s = ns.EnsureStats({ startTime = GetServerTime(), startLevel = UnitLevel("player") })
    return s
end
ns.NewStats = NewStats

-- Applies fn to all-time stats and to the active session, if any.
local function Each(fn)
    local c = ns.char
    if not c then return end
    fn(c.allTime)
    if c.session then fn(c.session) end
end
ns.Each = Each

ns.dataVersion = 0

function ns.Changed()
    ns.dataVersion = ns.dataVersion + 1
    if ns.UI then ns.UI:RequestRefresh() end
    if ns.Mini then ns.Mini:RequestRefresh() end
    if ns.Hud then ns.Hud:Refresh() end
    if ns.PvP then ns.PvP:Refresh() end
    if ns.Minimap then ns.Minimap:Update() end
end

-- Opens whatever the minimap icon is set to open.
function ns.OpenMain()
    if ns.db.settings.openMode == "compact" then ns.Mini:Toggle() else ns.UI:Toggle() end
end

local function CurrentZone()
    local z = GetRealZoneText and GetRealZoneText() or GetZoneText()
    if not z or z == "" or IsSecret(z) then return "Unknown" end
    return z
end
ns.CurrentZone = CurrentZone

-- Per-day totals on all-time stats: { t, copper, value, xp, kills }
local function Day(s)
    if not ns.char or s ~= ns.char.allTime then return nil end
    local key = date("%Y-%m-%d")
    local d = s.days[key]
    if not d then
        d = { t = 0, copper = 0, value = 0, xp = 0, kills = 0, levels = 0, week = date("%Y-W%W") }
        s.days[key] = d
    end
    return d
end

local function Zone(s, zone)
    zone = zone or CurrentZone()
    local z = s.zones[zone]
    if not z then
        z = { t = 0, copper = 0, value = 0, xp = 0, kills = 0, xpMob = 0, xpQuest = 0, quests = 0 }
        s.zones[zone] = z
    end
    return z
end

---------------------------------------------------------------------------
-- Session clock: seconds only count once activity (kill, loot, XP) follows
-- within the idle limit, so time spent in town is taken back automatically.
---------------------------------------------------------------------------

function ns.SessionState(s)
    if not s then return "none" end
    if s.paused then return L["paused"] end
    if ns.db.settings.pauseAFK and UnitIsAFK("player") then return L["afk"] end
    if s.idle then return L["idle"] end
    return "active"
end

-- Elapsed time including seconds that are still waiting for activity.
function ns.LiveElapsed(s)
    return s.elapsed + ((not s.idle and s.pending) or 0)
end

local function Flush(s)
    local p = (not s.idle and s.pending) or 0
    if p > 0 then
        s.elapsed = s.elapsed + p
        local z = Zone(s)
        z.t = z.t + p
        local level = UnitLevel("player")
        if not IsSecret(level) then z.lvlSec = (z.lvlSec or 0) + p * level end
        local d = Day(s)
        if d then d.t = d.t + p end
    end
    s.pending, s.idle = 0, nil
end

local function Activity()
    Each(Flush)
end

local context = {}          -- merchant/mail/ah/taxi/trainer/trade/bank -> true while open

-- True while at a merchant, mailbox, auction house or bank.
function ns.AtVendor()
    return context.merchant or context.mail or context.ah or context.bank or false
end

local function Tick()
    local settings = ns.db.settings
    local afk = settings.pauseAFK and UnitIsAFK("player")
    local vendor = settings.pauseAtVendor and ns.AtVendor()
    local limit = (settings.idleMinutes or 0) * 60
    local grouped = IsInGroup()
    Each(function(s)
        if ns.inCombat then s.combat = s.combat + 1 end
        if s.paused or afk or vendor then return end
        if grouped then s.groupTime = s.groupTime + 1 end
        s.pending = (s.pending or 0) + 1
        if limit == 0 then
            Flush(s)
        elseif s.pending > limit then
            s.pending, s.idle = limit + 1, true
        end
    end)
end

---------------------------------------------------------------------------
-- Session timeline and transaction log
---------------------------------------------------------------------------

local function Bucket(s)
    if not s or not s.timeline then return nil end
    local i = math.floor(s.elapsed / ns.BUCKET) + 1
    local b = s.timeline[i]
    if not b then
        b = { c = 0, v = 0, x = 0, k = 0 }
        s.timeline[i] = b
    end
    return b
end

local function Log(s, entry)
    if not s or not s.log then return nil end
    entry.t = GetServerTime()
    table.insert(s.log, 1, entry)
    while #s.log > MAX_LOG do table.remove(s.log) end
    return entry
end

-- Item values need cached item data; uncached items wait here until
-- GET_ITEM_INFO_RECEIVED, then their timeline/log/alert updates run.
local pending = {}

local function Valuate(link, fn)
    local unit, vendor, ah = ns.ItemValue(link)
    if unit then
        fn(unit, vendor, ah)
    else
        pending[#pending + 1] = { link = link, fn = fn, at = GetTime() }
    end
end

local function ResolvePending()
    local now = GetTime()
    for i = #pending, 1, -1 do
        local p = pending[i]
        local unit, vendor, ah = ns.ItemValue(p.link)
        if unit then
            table.remove(pending, i)
            p.fn(unit, vendor, ah)
        elseif now - p.at > 60 then
            table.remove(pending, i)
        end
    end
end

---------------------------------------------------------------------------
-- Loot context: what the open loot window came from (mob, node, chest...)
---------------------------------------------------------------------------

ns.SOURCES = {
    mob = L["Mobs"], skinning = L["Skinning"], mining = L["Mining"], herbalism = L["Herbalism"],
    fishing = L["Fishing"], pickpocket = L["Pick Pocket"], chest = L["Chests & objects"], container = L["Containers"],
}

-- Classic spell IDs for gathering casts; names are looked up too, so other
-- ranks and locales still match.
local GATHER_SPELLS = {
    mining = { 2575, 2576, 3564, 10248 },
    herbalism = { 2366, 2368, 3570, 11993 },
    skinning = { 8613, 8617, 8618, 10768 },
    pickpocket = { 921 },
}
local gatherByID, gatherByName = {}, {}
local function BuildGatherLookup()
    for kind, ids in pairs(GATHER_SPELLS) do
        for _, id in ipairs(ids) do
            gatherByID[id] = kind
            local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
            if name and not IsSecret(name) then gatherByName[name] = kind end
        end
    end
    gatherByName["Mining"], gatherByName["Herb Gathering"] = "mining", "herbalism"
    gatherByName["Skinning"], gatherByName["Pick Pocket"] = "skinning", "pickpocket"
end

local lastGather, lastGatherAt = nil, -100
local lootCtx -- { cat, zone, at, items = { [itemID] = mobName }, moneyMob }
local lootedGUIDs, killedGUIDs = {}, {}
local lootedCount, killedCount = 0, 0
local hiddenKills = 0 -- secret kills counted as Unknown, waiting for their corpse
local unnamed = {}    -- killed GUIDs counted as Unknown because we never saw a name

local function RememberGUID(set, guid, countName)
    if not set[guid] then
        if countName == "looted" then
            lootedCount = lootedCount + 1
            if lootedCount > GUID_CACHE_LIMIT then wipe(set); lootedCount = 1 end
        else
            killedCount = killedCount + 1
            if killedCount > GUID_CACHE_LIMIT then wipe(set); killedCount = 1 end
        end
    end
    set[guid] = true
end

local function LootContext()
    if lootCtx and (lootCtx.open or GetTime() - lootCtx.at < 3) then return lootCtx end
    return nil
end

local function MobLoot(s, name)
    local m = s.mobLoot[name]
    if not m then
        m = { corpses = 0, copper = 0, value = 0, drops = {} }
        s.mobLoot[name] = m
    end
    return m
end

local function Source(s, cat)
    local src = s.sources[cat]
    if not src then
        src = { n = 0, copper = 0, value = 0 }
        s.sources[cat] = src
    end
    return src
end

---------------------------------------------------------------------------
-- Recording
---------------------------------------------------------------------------

function ns.AddKill(name, killingBlow)
    Activity()
    local zone = CurrentZone()
    Each(function(s)
        s.kills = s.kills + 1
        if killingBlow then s.killingBlows = s.killingBlows + 1 end
        if name then s.mobs[name] = (s.mobs[name] or 0) + 1 end
        local z = Zone(s, zone)
        z.kills = z.kills + 1
        local d = Day(s)
        if d then d.kills = d.kills + 1 end
    end)
    local b = Bucket(ns.char.session)
    if b then b.k = b.k + 1 end
    ns.Changed()
end

-- A kill counted as "Unknown" gets its real name once its corpse is looted.
local function RenameUnknown(name)
    Each(function(s)
        local n = s.mobs[ns.UNKNOWN_MOB]
        if n and n > 0 then
            s.mobs[ns.UNKNOWN_MOB] = n > 1 and n - 1 or nil
            s.mobs[name] = (s.mobs[name] or 0) + 1
        end
    end)
end

function ns.AddItem(link, count)
    Activity()
    local ctx = LootContext()
    local cat = ctx and ctx.cat or "mob"
    local zone = ctx and ctx.zone or CurrentZone()
    local id = C_Item.GetItemInfoInstant(link)
    local mob = ctx and ctx.items[id]
    Each(function(s)
        s.items[link] = (s.items[link] or 0) + count
        if mob and id then
            local m = MobLoot(s, mob)
            m.drops[id] = (m.drops[id] or 0) + count
        end
    end)
    local s = ns.char.session
    local entry = Log(s, { k = "item", link = link, n = count })
    local b = Bucket(s)
    Valuate(link, function(unit, vendor, ah)
        local total = unit * count
        if entry then entry.v = total end
        if b then b.v = b.v + total end
        Each(function(st)
            if not st.bestDrop or unit > st.bestDrop.v then st.bestDrop = { v = unit, link = link } end
            local z = Zone(st, zone)
            z.value = z.value + total
            local d = Day(st)
            if d then d.value = d.value + total end
            local src = Source(st, cat)
            src.value = src.value + total
            if mob then
                local m = MobLoot(st, mob)
                m.value = m.value + total
            end
        end)
        ns.Alerts:Check(link, count, unit, vendor, ah)
        ns.Records:CheckDrop(link, unit)
        ns.Changed()
    end)
    ns.Changed()
end

local lootMoneyPending, lootMoneyAt = 0, -100

function ns.AddCopper(copper)
    Activity()
    lootMoneyPending, lootMoneyAt = lootMoneyPending + copper, GetTime()
    local ctx = LootContext()
    local cat = ctx and ctx.cat or "mob"
    local mob = ctx and ctx.moneyMob
    Each(function(s)
        s.copper = s.copper + copper
        local z = Zone(s)
        z.copper = z.copper + copper
        local d = Day(s)
        if d then d.copper = d.copper + copper end
        local src = Source(s, cat)
        src.copper = src.copper + copper
        if mob then
            local m = MobLoot(s, mob)
            m.copper = m.copper + copper
        end
    end)
    local s = ns.char.session
    Log(s, { k = "money", c = copper })
    local b = Bucket(s)
    if b then b.c = b.c + copper end
    ns.Changed()
end

function ns.AddXP(xp)
    Activity()
    Each(function(s)
        s.xp = s.xp + xp
        local z = Zone(s)
        z.xp = z.xp + xp
        local d = Day(s)
        if d then d.xp = d.xp + xp end
    end)
    local b = Bucket(ns.char.session)
    if b then b.x = b.x + xp end
    ns.Changed()
end

---------------------------------------------------------------------------
-- Ledger: every change in money, with a category from what was open
---------------------------------------------------------------------------

ns.LEDGER = {
    loot = L["Loot"], quest = L["Quests"], vendor = L["Vendor"], repair = L["Repairs"], mail = L["Mail & AH sales"],
    ah = L["Auction house"], flight = L["Flights"], training = L["Training"], trade = L["Trade"], other = L["Other"],
}

local lastMoney
local questMoneyPending, questMoneyAt = 0, -100
local repairCost = 0

local function CurrentContext()
    for _, k in ipairs({ "merchant", "mail", "ah", "taxi", "trainer", "trade", "bank" }) do
        if context[k] then return k end
    end
end

local function Book(cat, delta)
    Each(function(s)
        local l = s.ledger[cat]
        if not l then
            l = { inc = 0, exp = 0, n = 0 }
            s.ledger[cat] = l
        end
        if delta > 0 then l.inc = l.inc + delta else l.exp = l.exp - delta end
        l.n = l.n + 1
    end)
    if cat ~= "loot" then Log(ns.char.session, { k = "ledger", cat = cat, c = delta }) end
    ns.Changed()
end

local function Categorize(delta, ctx)
    local now = GetTime()
    if delta > 0 and lootMoneyPending > 0 and now - lootMoneyAt < 3 then
        local take = math.min(delta, lootMoneyPending)
        lootMoneyPending = lootMoneyPending - take
        Book("loot", take)
        delta = delta - take
    end
    if delta > 0 and questMoneyPending > 0 and now - questMoneyAt < 3 then
        local take = math.min(delta, questMoneyPending)
        questMoneyPending = questMoneyPending - take
        Book("quest", take)
        delta = delta - take
    end
    if delta == 0 then return end
    local cat = "other"
    if ctx == "merchant" then
        cat = "vendor"
        if delta < 0 then
            local cost = GetRepairAllCost()
            if not IsSecret(cost) and cost and cost < repairCost then cat = "repair" end
            repairCost = cost or 0
        end
    elseif ctx == "mail" then cat = "mail"
    elseif ctx == "ah" then cat = "ah"
    elseif ctx == "taxi" and delta < 0 then cat = "flight"
    elseif ctx == "trainer" and delta < 0 then cat = "training"
    elseif ctx == "trade" then cat = "trade"
    end
    Book(cat, delta)
end

---------------------------------------------------------------------------
-- Instance lockouts: entries into new instances during the last hour
---------------------------------------------------------------------------

local insideInstance = false

local function CheckInstance()
    local inside, kind = IsInInstance()
    if IsSecret(inside) or IsSecret(kind) then return end
    if not (inside and (kind == "party" or kind == "raid")) then
        if insideInstance then
            insideInstance = false
            ns.NewLap("leave")
        end
        return
    end
    if insideInstance then return end
    insideInstance = true
    local name, _, _, _, _, _, _, id = GetInstanceInfo()
    local inst = ns.db.instances
    if IsSecret(id) then id = name end
    if inst.lastID ~= id or inst.resetSinceLast then
        table.insert(inst.entries, { t = time(), name = not IsSecret(name) and name or "?" })
    end
    inst.lastID, inst.resetSinceLast = id, nil
    ns.NewLap("instance")
    ns.Changed()
end

-- Entries during the last hour and seconds until the oldest one expires.
function ns.InstanceStatus()
    local inst = ns.db.instances
    local now = time()
    for i = #inst.entries, 1, -1 do
        if now - inst.entries[i].t >= 3600 then table.remove(inst.entries, i) end
    end
    local n = #inst.entries
    local nextIn = n > 0 and (inst.entries[1].t + 3600 - now) or nil
    return n, nextIn
end

---------------------------------------------------------------------------
-- Laps: a session split into parts, each with its own rates
---------------------------------------------------------------------------

local MIN_LAP = 180 -- shorter laps are merged when the zone changes again

local function LapSnap(s, live)
    local sum = live and ns.Summarize(s) or ns.ComputeSummary(s)
    return {
        e = live and ns.LiveElapsed(s) or s.elapsed, k = s.kills, c = s.copper, x = s.xp,
        v = sum.gearValue + sum.otherValue,
    }
end

function ns.NewLap(reason)
    local s = ns.char and ns.char.session
    if not s then return end
    Flush(s)
    s.laps = s.laps or {}
    local cur = s.laps[#s.laps]
    local snap = LapSnap(s)
    if cur and not cur.finish then
        if reason == "zone" and snap.e - cur.start.e < MIN_LAP and not cur.instance then
            cur.zone = CurrentZone()
            return
        end
        if reason == "zone" and cur.instance then return end -- zone changes inside a run
        cur.finish = snap
        if cur.instance then ns.RecordRun(s, cur) end
    end
    table.insert(s.laps, { zone = CurrentZone(), start = snap, reason = reason,
        instance = reason == "instance" and CurrentZone() or nil })
    if reason == "manual" then ns.Print(L["lap "] .. #s.laps .. L[" started."]) end
    ns.Changed()
end

-- Finished instance laps become dungeon runs, kept per character.
function ns.RecordRun(s, lap)
    local c = ns.char
    c.runs = c.runs or {}
    local st = ns.LapStats(s, lap)
    if st.elapsed < 60 then return end
    table.insert(c.runs, 1, {
        name = lap.instance, t = time(), elapsed = st.elapsed, kills = st.kills,
        copper = st.copper, loot = st.loot, xp = st.xp,
    })
    while #c.runs > 50 do table.remove(c.runs) end
    ns.Announce:Run(c.runs[1])
end

-- Totals and rates for one lap of a session.
function ns.LapStats(s, lap)
    local live = not lap.finish and s == (ns.char and ns.char.session)
    local fin = lap.finish or LapSnap(s, live)
    local st = lap.start
    local r = {
        elapsed = fin.e - st.e, kills = fin.k - st.k, copper = fin.c - st.c, xp = fin.x - st.x,
        loot = math.max(0, fin.v - st.v), live = live,
    }
    r.total = r.copper + r.loot
    r.goldPerHour = ns.PerHour(r.total, r.elapsed)
    r.xpPerHour = ns.PerHour(r.xp, r.elapsed)
    r.killsPerHour = ns.PerHour(r.kills, r.elapsed)
    return r
end

---------------------------------------------------------------------------
-- Sessions
---------------------------------------------------------------------------

function ns.StartSession(auto)
    local c = ns.char
    if c.session then ns.StopSession(true, auto) end
    c.session = NewStats()
    c.session.auto = auto or nil
    c.session.timeline = {}
    c.session.log = {}
    c.session.laps = {}
    c.session.id = GetServerTime() .. "-" .. math.random(100000, 999999)
    ns.NewLap("start")
    if not auto then ns.Print(L["new session started."]) end
    ns.Changed()
end

-- silent: no chat line; noReport: no report card (e.g. the automatic
-- archive of last login's session).
function ns.StopSession(silent, noReport)
    local c = ns.char
    local s = c.session
    if not s then return end
    Flush(s)
    local lap = s.laps and s.laps[#s.laps]
    if lap and not lap.finish then lap.finish = LapSnap(s) end
    s.endTime = GetServerTime()
    s.endLevel = UnitLevel("player")
    s.paused = nil
    -- Lock item values at the prices they had when the session ended.
    local sum = ns.ComputeSummary(s)
    s.final = { gearValue = sum.gearValue, otherValue = sum.otherValue }
    c.session = nil
    -- Empty sessions (e.g. log in, log out) aren't worth keeping in history.
    if s.kills > 0 or s.copper > 0 or s.xp > 0 or next(s.items) then
        table.insert(c.history, 1, s)
        while #c.history > MAX_HISTORY do table.remove(c.history) end
    end
    ns.Records:CheckRates(s, not noReport)
    if not silent then ns.Print(L["session stopped."]) end
    if not noReport and ns.db.settings.report and s.elapsed >= 60 then ns.Report:Show(s) end
    ns.Changed()
end

function ns.ToggleSession()
    if ns.char.session then ns.StopSession() else ns.StartSession(false) end
end

-- Right-click on the minimap button, HUD or broker: start/stop, or with
-- shift held, start over (the current session goes to History).
function ns.SessionClick()
    if IsShiftKeyDown() then ns.StartSession(false) else ns.ToggleSession() end
end

function ns.TogglePause()
    local s = ns.char.session
    if not s then return end
    if s.paused then
        s.paused = nil
    else
        Flush(s)
        s.paused = true
    end
    ns.Changed()
end

-- Removes an item from the session and all-time stats (e.g. a lucky drop that skews the rates).
function ns.RemoveItem(link)
    local c = ns.char
    local n = c.session and c.session.items[link] or c.allTime.items[link]
    if not n then return end
    if c.session then c.session.items[link] = nil end
    local left = (c.allTime.items[link] or 0) - n
    c.allTime.items[link] = left > 0 and left or nil
    ns.Print(L["removed "] .. link .. " x" .. n .. L[" from your stats."])
    ns.Changed()
end

function ns.ToggleWatch(link)
    local id = C_Item.GetItemInfoInstant(link)
    if not id then return end
    local w = ns.db.settings.watch
    w[id] = not w[id] or nil
    ns.Print((w[id] and L["watching "] or L["stopped watching "]) .. link)
    ns.Changed()
end

function ns.ToggleIgnoreMob(name)
    local ig = ns.db.settings.ignoredMobs
    ig[name] = not ig[name] or nil
    ns.Print((ig[name] and L["hiding "] or L["showing "]) .. name .. L[" in lists and tooltips."])
    ns.Changed()
end

function ns.DeleteSession(index)
    ns.Backup:Snapshot(L["before deleting a session"])
    table.remove(ns.char.history, index)
    ns.Changed()
end

-- Count of an item (by ID) in a stats table.
function ns.ItemCount(stats, id)
    local n = 0
    for link, count in pairs(stats.items) do
        if C_Item.GetItemInfoInstant(link) == id then n = n + count end
    end
    return n
end

function ns.ResetAllTime()
    ns.Backup:Snapshot(L["before reset"])
    ns.char.allTime = NewStats()
    ns.Print(L["all-time stats reset."])
    ns.Changed()
end

function ns.ClearHistory()
    ns.Backup:Snapshot(L["before clearing history"])
    wipe(ns.char.history)
    ns.Changed()
end

---------------------------------------------------------------------------
-- Chat message parsing (built from localized global strings)
---------------------------------------------------------------------------

local function PatternFrom(fmt)
    if type(fmt) ~= "string" then return nil end
    local p = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    p = p:gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
    return "^" .. p
end
ns.PatternFrom = PatternFrom

local LOOT_MULTI = PatternFrom(LOOT_ITEM_SELF_MULTIPLE)
local LOOT_SINGLE = PatternFrom(LOOT_ITEM_SELF)
local XP_DIES = PatternFrom(COMBATLOG_XPGAIN_FIRSTPERSON)
local RESET_DONE = PatternFrom(INSTANCE_RESET_SUCCESS)
local GOLD_P = GOLD_AMOUNT and GOLD_AMOUNT:gsub("%%d", "(%%d+)")
local SILVER_P = SILVER_AMOUNT and SILVER_AMOUNT:gsub("%%d", "(%%d+)")
local COPPER_P = COPPER_AMOUNT and COPPER_AMOUNT:gsub("%%d", "(%%d+)")

local function ParseMoney(msg)
    local function amount(p) return p and tonumber(msg:match(p)) or 0 end
    return amount(GOLD_P) * 10000 + amount(SILVER_P) * 100 + amount(COPPER_P)
end
ns.ParseMoney = ParseMoney

---------------------------------------------------------------------------
-- Mob name cache: kill events only give a GUID, so remember names of units
-- we've seen (target, mouseover, nameplates, corpses we hover).
---------------------------------------------------------------------------

local guidNames, guidCount = {}, 0

local function Remember(unit)
    local guid = UnitGUID(unit)
    if not guid or IsSecret(guid) then return end
    local isPlayer = UnitIsPlayer(unit)
    if IsSecret(isPlayer) or isPlayer then return end
    local name = UnitName(unit)
    if not name or IsSecret(name) then return end
    if not guidNames[guid] then
        guidCount = guidCount + 1
        if guidCount > GUID_CACHE_LIMIT then
            wipe(guidNames)
            guidCount = 1
        end
    end
    guidNames[guid] = name
end

local function SameGUID(a, b)
    if not a or not b or IsSecret(a) or IsSecret(b) then return false end
    return a == b
end

local function NameForGUID(guid)
    if not guid or IsSecret(guid) then return nil end
    if guid:find("^Player%-") then return L["Players (PvP)"] end
    if guidNames[guid] then return guidNames[guid] end
    for _, unit in ipairs({ "target", "mouseover", "focus" }) do
        if SameGUID(UnitGUID(unit), guid) then
            local name = UnitName(unit)
            if name and not IsSecret(name) then return name end
        end
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local H = {}
local lastKillAt = -100
local lastXP, lastMax

local function SnapshotXP()
    lastXP, lastMax = UnitXP("player"), UnitXPMax("player")
    if IsSecret(lastXP) or IsSecret(lastMax) then lastXP, lastMax = nil, nil end
end

function H.ADDON_LOADED(name)
    if name ~= ADDON then return end
    TrackNTraceDB = TrackNTraceDB or {}
    local db = TrackNTraceDB
    db.settings = db.settings or {}
    ApplyDefaults(db.settings, DEFAULTS)
    db.chars = db.chars or {}
    db.instances = db.instances or { entries = {} }
    ns.db = db
end

function H.PLAYER_LOGIN()
    local key = UnitName("player") .. "-" .. (GetRealmName() or "")
    local c = ns.db.chars[key] or {}
    c.allTime = ns.EnsureStats(c.allTime or NewStats())
    c.history = c.history or {}
    for _, s in ipairs(c.history) do ns.EnsureStats(s) end
    if c.session then ns.EnsureStats(c.session) end
    c.class = select(2, UnitClass("player"))
    ns.db.chars[key] = c
    ns.char, ns.charKey = c, key
    lastMoney = GetMoney()
    c.money = lastMoney
    BuildGatherLookup()

    ns.UI:Build()
    ns.Mini:Build()
    ns.Hud:Build()
    ns.PvP:Build()
    ns.Alerts:Build()
    ns.Minimap:Build()
    ns.Tooltips:Init()
    ns.Broker:Init()
    ns.Records:Init()
    ns.Party:Init()
    ns.Bags:Update()

    local ticks = 0
    C_Timer.NewTicker(1, function()
        ticks = ticks + 1
        Tick()
        ns.Hud:Refresh()
        ns.PvP:Refresh()
        ns.Broker:Refresh()
        if ticks % 30 == 0 then
            ns.Bags:Sample()
            ns.Party:Broadcast()
        end
        if ticks % 60 == 0 then
            ns.Records:CheckRates(ns.char.session, true)
            ns.Coach:Check(ns.char.session)
        end
    end)
end

function H.PLAYER_ENTERING_WORLD(isInitialLogin)
    SnapshotXP()
    if isInitialLogin then
        if ns.db.settings.autoSession then
            ns.StartSession(true)
        elseif ns.char.session then
            ns.Print(L["resuming your session."])
        end
    end
    CheckInstance()
    ns.Changed()
end

function H.ZONE_CHANGED_NEW_AREA()
    CheckInstance()
    if ns.db.settings.autoLap then ns.NewLap("zone") end
end

function H.PARTY_KILL(attackerGUID, targetGUID)
    lastKillAt = GetTime()
    local kb = SameGUID(attackerGUID, UnitGUID("player")) or SameGUID(attackerGUID, UnitGUID("pet"))
    if IsSecret(targetGUID) then
        -- In a battleground or arena, a hidden kill is an enemy player.
        if ns.PvP.match then ns.PvP:OnKill(kb) end
        hiddenKills = hiddenKills + 1
        ns.AddKill(ns.UNKNOWN_MOB, false)
        return
    end
    RememberGUID(killedGUIDs, targetGUID, "killed")
    if targetGUID:find("^Player%-") then ns.PvP:OnKill(kb) end
    local name = NameForGUID(targetGUID)
    if not name then unnamed[targetGUID] = true end
    ns.AddKill(name or ns.UNKNOWN_MOB, kb)
end

-- "X dies, you gain N experience." gives XP per kill, and is the fallback
-- kill counter when PARTY_KILL doesn't fire.
function H.CHAT_MSG_COMBAT_XP_GAIN(msg)
    if not XP_DIES or IsSecret(msg) then return end
    local name, amount = msg:match(XP_DIES)
    amount = tonumber(amount)
    if not name or not amount then return end
    -- Rested bonus appears in parentheses after the base message.
    local bonus = tonumber(msg:match("%((%+?%d+)") or "") or 0
    Each(function(s)
        local m = s.mobXP[name]
        if not m then
            m = { xp = 0, n = 0 }
            s.mobXP[name] = m
        end
        m.xp, m.n = m.xp + amount, m.n + 1
        local z = Zone(s)
        z.xpMob = (z.xpMob or 0) + amount
        s.xpMob = s.xpMob + amount
        s.xpMobBase = s.xpMobBase + math.max(0, amount - math.abs(bonus))
        s.xpKills = s.xpKills + 1
    end)
    local heardAt = GetTime()
    C_Timer.After(1, function()
        if math.abs(lastKillAt - heardAt) > 1.5 then ns.AddKill(name, false) end
    end)
end

function H.QUEST_TURNED_IN(_, xpReward, moneyReward)
    if not IsSecret(xpReward) and xpReward and xpReward > 0 then
        Each(function(s)
            s.xpQuest = s.xpQuest + xpReward
            s.quests = (s.quests or 0) + 1
            local z = Zone(s)
            z.xpQuest = (z.xpQuest or 0) + xpReward
            z.quests = (z.quests or 0) + 1
        end)
    end
    if not IsSecret(moneyReward) and moneyReward and moneyReward > 0 then
        questMoneyPending, questMoneyAt = questMoneyPending + moneyReward, GetTime()
    end
    ns.Changed()
end

function H.PLAYER_XP_UPDATE(unit)
    if unit and unit ~= "player" then return end
    local cur, max = UnitXP("player"), UnitXPMax("player")
    if IsSecret(cur) or IsSecret(max) or not lastXP then
        SnapshotXP()
        return
    end
    local gain
    if cur >= lastXP then
        gain = cur - lastXP
    else
        gain = (lastMax - lastXP) + cur -- leveled up
    end
    lastXP, lastMax = cur, max
    if gain > 0 then ns.AddXP(gain) end
end

function H.PLAYER_LEVEL_UP(level)
    Each(function(s)
        s.levels = s.levels + 1
        local d = Day(s)
        if d then d.levels = (d.levels or 0) + 1 end
    end)
    if not IsSecret(level) then
        Log(ns.char.session, { k = "level", n = level })
        ns.Records:LevelUp(level)
    end
    ns.Changed()
end

function H.PLAYER_DEAD()
    Each(function(s) s.deaths = s.deaths + 1 end)
    ns.PvP:OnDeath()
    Log(ns.char.session, { k = "death", zone = CurrentZone() })
    ns.Changed()
end

function H.UNIT_SPELLCAST_SUCCEEDED(unit, _, spellID)
    if unit ~= "player" or IsSecret(spellID) or not spellID then return end
    local kind = gatherByID[spellID]
    if not kind and C_Spell and C_Spell.GetSpellName then
        local name = C_Spell.GetSpellName(spellID)
        if name and not IsSecret(name) then kind = gatherByName[name] end
    end
    if kind then lastGather, lastGatherAt = kind, GetTime() end
end

function H.LOOT_OPENED(_, isFromItem)
    local recentGather = GetTime() - lastGatherAt < 6 and lastGather or nil
    local ctx = { cat = "mob", zone = CurrentZone(), at = GetTime(), open = true, items = {} }
    local guids, firstGUID = {}, nil
    for slot = 1, GetNumLootItems() do
        local src = { GetLootSourceInfo(slot) }
        local slotType = GetLootSlotType(slot)
        local link = GetLootSlotLink(slot)
        for i = 1, #src, 2 do
            local guid = src[i]
            if guid and not IsSecret(guid) then
                firstGUID = firstGUID or guid
                guids[guid] = true
                local name = NameForGUID(guid)
                if link and not IsSecret(link) then
                    local id = C_Item.GetItemInfoInstant(link)
                    if id then ctx.items[id] = ctx.items[id] or name end
                elseif slotType == 2 then
                    ctx.moneyMob = ctx.moneyMob or name
                end
            end
        end
    end

    if not IsSecret(isFromItem) and isFromItem then
        ctx.cat = "container"
    elseif IsFishingLoot() then
        ctx.cat = "fishing"
    elseif firstGUID and firstGUID:find("^GameObject") then
        ctx.cat = (recentGather == "mining" or recentGather == "herbalism") and recentGather or "chest"
    elseif recentGather == "skinning" or recentGather == "pickpocket" then
        ctx.cat = recentGather
    end
    lootCtx = ctx

    Each(function(s)
        local src = Source(s, ctx.cat)
        src.n = src.n + 1
    end)

    -- Corpses: count each once, and count kills the game didn't report
    -- (dungeon trash is hidden from addons on Forever).
    if ctx.cat == "mob" then
        for guid in pairs(guids) do
            if (guid:find("^Creature") or guid:find("^Vehicle")) and not lootedGUIDs[guid] then
                RememberGUID(lootedGUIDs, guid, "looted")
                local name = NameForGUID(guid) or ns.UNKNOWN_MOB
                Each(function(s)
                    local m = MobLoot(s, name)
                    m.corpses = m.corpses + 1
                end)
                if killedGUIDs[guid] then
                    if unnamed[guid] and name ~= ns.UNKNOWN_MOB then RenameUnknown(name) end
                    unnamed[guid] = nil
                elseif hiddenKills > 0 then
                    hiddenKills = hiddenKills - 1
                    if name ~= ns.UNKNOWN_MOB then RenameUnknown(name) end
                else
                    ns.AddKill(name, false)
                end
            end
        end
    end
    Activity()
    ns.Changed()
end

function H.LOOT_CLOSED()
    if lootCtx then
        lootCtx.open = nil
        lootCtx.at = GetTime()
    end
end

-- Only "You receive loot" counts; "You receive item" also fires for vendor
-- purchases and quest rewards.
function H.CHAT_MSG_LOOT(msg)
    if IsSecret(msg) then return end
    local item, count = nil, 1
    if LOOT_MULTI then item, count = msg:match(LOOT_MULTI) end
    if not item and LOOT_SINGLE then item = msg:match(LOOT_SINGLE) end
    if not item then return end
    local link = item:match("(|c.-|h|r)") or item:match("(|H.-|h.-|h)")
    if not link then return end
    ns.AddItem(link, tonumber(count) or 1)
end

function H.CHAT_MSG_MONEY(msg)
    if IsSecret(msg) then return end
    local copper = ParseMoney(msg)
    if copper > 0 then ns.AddCopper(copper) end
end

function H.PLAYER_MONEY()
    local cur = GetMoney()
    if IsSecret(cur) then return end
    ns.char.money = cur
    if not lastMoney then lastMoney = cur return end
    local delta = cur - lastMoney
    lastMoney = cur
    if delta == 0 then return end
    local ctx = CurrentContext()
    -- Loot and quest messages may arrive just after the money changes.
    C_Timer.After(0.4, function() Categorize(delta, ctx) end)
end

function H.CHAT_MSG_SYSTEM(msg)
    if RESET_DONE and not IsSecret(msg) and msg:match(RESET_DONE) then
        ns.db.instances.resetSinceLast = true
    end
end

local function Open(key, on)
    return function()
        context[key] = on or nil
        if key == "merchant" and on then
            local cost = GetRepairAllCost()
            repairCost = (not IsSecret(cost) and cost) or 0
        end
    end
end
local merchantOpen = Open("merchant", true)
H.MERCHANT_SHOW = function()
    merchantOpen()
    ns.Merchant:OnShow()
end
H.MERCHANT_CLOSED = Open("merchant", false)
H.BANKFRAME_OPENED, H.BANKFRAME_CLOSED = Open("bank", true), Open("bank", false)
H.MAIL_SHOW, H.MAIL_CLOSED = Open("mail", true), Open("mail", false)
local ahOpen, ahClose = Open("ah", true), Open("ah", false)
H.AUCTION_HOUSE_SHOW = function()
    ahOpen()
    ns.AHList:OnShow()
end
H.AUCTION_HOUSE_CLOSED = function()
    ahClose()
    ns.AHList:OnClose()
end
H.TAXIMAP_OPENED, H.TAXIMAP_CLOSED = Open("taxi", true), Open("taxi", false)
H.TRAINER_SHOW, H.TRAINER_CLOSED = Open("trainer", true), Open("trainer", false)
H.TRADE_SHOW, H.TRADE_CLOSED = Open("trade", true), Open("trade", false)

function H.PLAYER_TARGET_CHANGED() Remember("target") end
function H.UPDATE_MOUSEOVER_UNIT() Remember("mouseover") end
function H.NAME_PLATE_UNIT_ADDED(unit) Remember(unit) end

function H.GET_ITEM_INFO_RECEIVED()
    ResolvePending()
    ns.dataVersion = ns.dataVersion + 1
    if ns.UI then ns.UI:RequestRefresh() end
    if ns.Mini then ns.Mini:RequestRefresh() end
end

function H.PLAYER_REGEN_DISABLED()
    ns.inCombat = true
    ns.Hud:Update()
end

function H.PLAYER_REGEN_ENABLED()
    ns.inCombat = false
    ns.Hud:Update()
end

function H.PLAYER_FLAGS_CHANGED()
    ns.Changed()
end

function H.CHAT_MSG_ADDON(...) ns.Party:OnMessage(...) end
function H.QUEST_LOG_UPDATE() ns.Quests:Update() end

local lastRested
function H.UPDATE_EXHAUSTION()
    local rested = GetXPExhaustion()
    if IsSecret(rested) then return end
    rested = rested or 0
    if lastRested and lastRested > 0 and rested == 0 and ns.db.settings.rested.alert then
        ns.Alerts:Toast({ icon = "Interface\\Icons\\Spell_Nature_Sleep", title = L["Rested XP used up"],
            sub = L["Kills give normal XP from now on  ·  rest in an inn to build it up"], color = ns.UI.C.xp })
    end
    lastRested = rested
end
function H.GROUP_ROSTER_UPDATE() ns.Party:Roster() end
function H.BAG_UPDATE_DELAYED()
    ns.Bags:Update()
    ns.AHList:Refresh()
end

local frame = CreateFrame("Frame")
for event in pairs(H) do frame:RegisterEvent(event) end
frame:SetScript("OnEvent", function(_, event, ...) H[event](...) end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

local HELP = "/tnt  ·  mini  ·  hud  ·  start  ·  reset  ·  stop  ·  pause  ·  lap  ·  report  ·  export  ·  minimap  ·  price <item> <gold|vendor|exclude|clear>  ·  goal <item> <count>  ·  ah  ·  pvp  ·  backup [account]  ·  import  ·  debug"

SLASH_TRACKNTRACE1 = "/tnt"
SLASH_TRACKNTRACE2 = "/trackntrace"
SLASH_TRACKNTRACE3 = "/wt"
SlashCmdList.TRACKNTRACE = function(input)
    input = strtrim(input or "")
    local cmd, rest = input:match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if cmd == "" then
        ns.UI:Toggle()
    elseif cmd == "mini" then
        ns.Mini:Toggle()
    elseif cmd == "hud" then
        ns.db.settings.hud.show = not ns.db.settings.hud.show
        ns.Hud:Update()
    elseif cmd == "start" or cmd == "reset" or cmd == "new" then
        ns.StartSession(false)
    elseif cmd == "stop" then
        ns.StopSession()
    elseif cmd == "pause" then
        ns.TogglePause()
    elseif cmd == "lap" then
        ns.NewLap("manual")
    elseif cmd == "report" then
        local s = ns.char.session or ns.char.history[1]
        if s then ns.Report:Show(s) end
    elseif cmd == "export" then
        ns.Export:Session(ns.char.session or ns.char.history[1])
    elseif cmd == "minimap" then
        ns.db.settings.minimap.hide = not ns.db.settings.minimap.hide
        ns.Minimap:Update()
    elseif cmd == "price" then
        ns.SetPriceRule(rest)
    elseif cmd == "goal" then
        local link = rest:match("(|c.-|h|r)")
        local id = link and C_Item.GetItemInfoInstant(link)
        local count = tonumber((link and rest:gsub("|c.-|h|r", "") or rest):match("(%d+)"))
        if id and count then
            local g = ns.db.settings.goal
            g.kind, g.itemID, g.itemLink, g.itemCount = "item", id, link, count
            ns.Print(L["goal: loot "] .. count .. "x " .. link)
            ns.Changed()
        else
            ns.Print("usage: /tnt goal <shift-click item> <count>")
        end
    elseif cmd == "ah" then
        ns.AHList:Toggle()
    elseif cmd == "pvp" then
        ns.PvP:CycleMode()
    elseif cmd == "backup" then
        ns.Backup:Export(rest:lower():find("account") and "account" or "char")
    elseif cmd == "import" then
        ns.Export:ShowImport()
    elseif cmd == "debug" then
        local _, _, _, toc = GetBuildInfo()
        ns.Print("version " .. ns.version .. "  ·  interface " .. tostring(toc) .. "  ·  prices: " .. (ns.AuctionSource() or L["vendor only"]))
        ns.Print("secret values seen " .. ns.secretHits .. "  ·  kills waiting for a corpse " .. hiddenKills
            .. "  ·  corpses " .. lootedCount .. "  ·  kill events " .. killedCount)
        ns.Print("characters " .. (function() local n = 0 for _ in pairs(ns.db.chars) do n = n + 1 end return n end)()
            .. "  ·  sessions " .. #ns.char.history .. "  ·  in combat " .. tostring(ns.inCombat or false)
            .. "  ·  at vendor " .. tostring(ns.AtVendor()))
    else
        ns.Print(HELP)
    end
end
