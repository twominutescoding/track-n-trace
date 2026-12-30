local ADDON, ns = ...
local L = ns.L

-- Backup and restore. Addons can't write files, so a backup is a text code
-- you copy out and paste back. Before every destructive action a snapshot
-- of the character is kept inside the saved variables too.
local B = {}
ns.Backup = B

local HEADER = "TNT1"
local MAX_SNAPSHOTS = 3

---------------------------------------------------------------------------
-- Serializer: length-prefixed strings, so item links and any byte survive.
---------------------------------------------------------------------------

local function Serialize(v, out)
    local t = type(v)
    if t == "table" then
        out[#out + 1] = "{"
        for k, val in pairs(v) do
            local kt, vt = type(k), type(val)
            if (kt == "string" or kt == "number") and vt ~= "function" and vt ~= "userdata" then
                Serialize(k, out)
                Serialize(val, out)
            end
        end
        out[#out + 1] = "}"
    elseif t == "string" then
        out[#out + 1] = "s" .. #v .. ":" .. v
    elseif t == "number" then
        out[#out + 1] = "n" .. string.format("%.17g", v) .. ";"
    elseif t == "boolean" then
        out[#out + 1] = v and "T" or "F"
    end
end

local function Deserialize(s, pos)
    local c = s:sub(pos, pos)
    if c == "{" then
        local t = {}
        pos = pos + 1
        while s:sub(pos, pos) ~= "}" do
            if pos > #s then error("unexpected end") end
            local k, v
            k, pos = Deserialize(s, pos)
            v, pos = Deserialize(s, pos)
            t[k] = v
        end
        return t, pos + 1
    elseif c == "s" then
        local colon = s:find(":", pos, true)
        local len = tonumber(s:sub(pos + 1, colon - 1))
        if not len then error("bad string") end
        return s:sub(colon + 1, colon + len), colon + len + 1
    elseif c == "n" then
        local semi = s:find(";", pos, true)
        local n = tonumber(s:sub(pos + 1, semi - 1))
        if not n then error("bad number") end
        return n, semi + 1
    elseif c == "T" then
        return true, pos + 1
    elseif c == "F" then
        return false, pos + 1
    end
    error("bad token at " .. pos)
end

---------------------------------------------------------------------------
-- Base64 (no "|", which edit boxes treat as escape codes) and a checksum.
---------------------------------------------------------------------------

local ALPHA = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local ENC, DEC = {}, {}
for i = 1, 64 do
    ENC[i - 1] = ALPHA:sub(i, i)
    DEC[ALPHA:byte(i)] = i - 1
end

local function Encode(s)
    local out = {}
    for i = 1, #s, 3 do
        local a, b, c = s:byte(i, i + 2)
        local n = a * 65536 + (b or 0) * 256 + (c or 0)
        local c1 = math.floor(n / 262144) % 64
        local c2 = math.floor(n / 4096) % 64
        local c3 = math.floor(n / 64) % 64
        local c4 = n % 64
        out[#out + 1] = ENC[c1] .. ENC[c2] .. (b and ENC[c3] or "=") .. (c and ENC[c4] or "=")
    end
    return table.concat(out)
end

local function Decode(s)
    s = s:gsub("[^%w%+/=]", "")
    local out = {}
    for i = 1, #s, 4 do
        local q = { s:byte(i, i + 3) }
        local v = {}
        for j = 1, 4 do v[j] = q[j] and DEC[q[j]] end
        if not (v[1] and v[2]) then break end
        local n = v[1] * 262144 + v[2] * 4096 + (v[3] or 0) * 64 + (v[4] or 0)
        local a, b, c = math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256
        out[#out + 1] = string.char(a) .. (v[3] and string.char(b) or "") .. (v[4] and string.char(c) or "")
    end
    return table.concat(out)
end

-- Adler-32 style checksum, enough to catch a cut-off paste.
local function Checksum(s)
    local a, b = 1, 0
    for i = 1, #s do
        a = (a + s:byte(i)) % 65521
        b = (b + a) % 65521
    end
    return string.format("%04x%04x", b, a)
end

---------------------------------------------------------------------------
-- Export / import
---------------------------------------------------------------------------

-- kind: "char" (this character) or "account" (everything).
function B:Code(kind)
    local payload
    if kind == "account" then
        local copy = {}
        for k, v in pairs(ns.db) do
            if k ~= "snapshots" then copy[k] = v end
        end
        payload = { kind = "account", t = time(), version = ns.version, db = copy }
    else
        payload = { kind = "char", t = time(), version = ns.version, key = ns.charKey, char = ns.char }
    end
    local out = {}
    Serialize(payload, out)
    local raw = table.concat(out)
    return HEADER .. ":" .. Checksum(raw) .. ":" .. Encode(raw)
end

function B:Export(kind)
    local code = self:Code(kind)
    local title = kind == "account" and L["Backup: whole account"] or (L["Backup: "] .. ns.charKey)
    ns.Export:Show(title, code)
    ns.Print(L["backup created"] .. "  ·  " .. math.floor(#code / 1024 + 0.5) .. " KB  ·  " .. L["copy it with Ctrl+C and keep it somewhere safe."])
end

-- Returns the payload table, or nil and an error message.
function B:Parse(text)
    text = strtrim(text or "")
    local header, sum, body = text:match("^(%w+):(%x+):(.+)$")
    if header ~= HEADER then return nil, L["This is not a Track'n'Trace backup."] end
    local raw = Decode(body)
    if Checksum(raw) ~= sum then return nil, L["The backup is incomplete or damaged. Copy all of it and try again."] end
    local ok, payload = pcall(Deserialize, raw, 1)
    if not ok or type(payload) ~= "table" or (payload.kind ~= "char" and payload.kind ~= "account") then
        return nil, L["The backup could not be read."]
    end
    return payload
end

function B:Describe(p)
    local when = date("%d.%m.%Y %H:%M", p.t or 0)
    if p.kind == "account" then
        local n = 0
        for _ in pairs(p.db.chars or {}) do n = n + 1 end
        return L["Whole account"] .. "  ·  " .. n .. L[" characters"] .. "  ·  " .. when
    end
    local sessions = p.char and p.char.history and #p.char.history or 0
    return (p.key or "?") .. "  ·  " .. sessions .. L[" sessions"] .. "  ·  " .. when
end

-- Writes a parsed backup into the saved data. A reload makes it live.
function B:Apply(p)
    if p.kind == "account" then
        self:Snapshot(L["before import"])
        local snapshots = ns.db.snapshots
        wipe(ns.db)
        for k, v in pairs(p.db) do ns.db[k] = v end
        ns.db.snapshots = snapshots
    else
        local key = p.key or ns.charKey
        if key == ns.charKey then self:Snapshot(L["before import"]) end
        ns.db.chars[key] = p.char
    end
end

function B:Reload()
    if C_UI and C_UI.Reload then C_UI.Reload() elseif ReloadUI then ReloadUI() end
end

---------------------------------------------------------------------------
-- Snapshots of this character, kept in the saved variables
---------------------------------------------------------------------------

function B:Snapshot(reason)
    local db = ns.db
    db.snapshots = db.snapshots or {}
    table.insert(db.snapshots, 1, { t = time(), reason = reason, key = ns.charKey, char = CopyTable(ns.char) })
    while #db.snapshots > MAX_SNAPSHOTS do table.remove(db.snapshots) end
end

function B:Snapshots()
    return ns.db.snapshots or {}
end

function B:Restore(index)
    local snap = self:Snapshots()[index]
    if not snap then return end
    ns.db.chars[snap.key] = CopyTable(snap.char)
    ns.Print(L["snapshot restored, reloading..."])
    self:Reload()
end
