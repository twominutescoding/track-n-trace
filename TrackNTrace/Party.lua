local ADDON, ns = ...
local L = ns.L

-- Party leaderboard: group members running Track'n'Trace share their
-- session rates through addon messages.
local P = {}
ns.Party = P

local PREFIX = "TnT1"
local EXPIRE = 120     -- seconds without an update before a member drops off
local THROTTLE = 5

P.members = {}
local lastSent = -100

function P:Init()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    end
end

local function Channel()
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE or 2) then return "INSTANCE_CHAT" end
    if IsInRaid() then return "RAID" end
    if IsInGroup() then return L["PARTY"] end
end

local function Payload(s)
    local r = ns.Rates(s, true)
    local dropID = s.bestDrop and C_Item.GetItemInfoInstant(s.bestDrop.link) or 0
    return table.concat({
        "S", math.floor(r.goldPerHour or 0), math.floor(r.xpPerHour or 0), s.kills,
        math.floor(r.elapsed), math.floor(s.bestDrop and s.bestDrop.v or 0), dropID or 0,
    }, "|")
end

function P:Broadcast(force)
    local s = ns.char and ns.char.session
    if not s or not ns.db.settings.party.share then return end
    local channel = Channel()
    if not channel or not C_ChatInfo or not C_ChatInfo.SendAddonMessage then return end
    if C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return end
    if not force and GetTime() - lastSent < THROTTLE then return end
    lastSent = GetTime()
    C_ChatInfo.SendAddonMessage(PREFIX, Payload(s), channel)
end

function P:OnMessage(prefix, text, _, sender)
    if ns.IsSecret(prefix) or prefix ~= PREFIX then return end
    if ns.IsSecret(text) or ns.IsSecret(sender) or not text or not sender then return end
    local name = Ambiguate(sender, "none")
    if name == UnitName("player") then return end
    local kind, gph, xph, kills, elapsed, dropV, dropID = strsplit("|", text)
    if kind ~= "S" then return end
    self.members[name] = {
        gph = tonumber(gph) or 0, xph = tonumber(xph) or 0, kills = tonumber(kills) or 0,
        elapsed = tonumber(elapsed) or 0, dropV = tonumber(dropV) or 0, dropID = tonumber(dropID) or 0,
        at = GetTime(),
    }
    ns.Changed()
end

function P:Roster()
    if not IsInGroup() then
        wipe(self.members)
    else
        -- Joining a group: share right away so the board fills quickly.
        self:Broadcast()
    end
    ns.Changed()
end

-- Members (and you), best gold/h first. Each: { name, you, gph, xph, kills, elapsed, dropV, dropID }
function P:Rows()
    local now = GetTime()
    local rows = {}
    for name, m in pairs(self.members) do
        if now - m.at > EXPIRE then
            self.members[name] = nil
        else
            m.name = name
            rows[#rows + 1] = m
        end
    end
    local s = ns.char and ns.char.session
    if s and #rows > 0 then
        local r = ns.Rates(s, true)
        rows[#rows + 1] = {
            name = UnitName("player"), you = true, gph = r.goldPerHour or 0, xph = r.xpPerHour or 0,
            kills = s.kills, elapsed = r.elapsed, dropV = s.bestDrop and s.bestDrop.v or 0,
            dropID = s.bestDrop and C_Item.GetItemInfoInstant(s.bestDrop.link) or 0,
        }
    end
    table.sort(rows, function(a, b) return a.gph > b.gph end)
    return rows
end

-- Your place on the board: rank, size (nil when alone).
function P:Rank()
    local rows = self:Rows()
    if #rows < 2 then return nil end
    for i, r in ipairs(rows) do
        if r.you then return i, #rows end
    end
end
