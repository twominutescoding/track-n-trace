local ADDON, ns = ...

-- Strings fall back to English: L["Kills"] is "Kills" unless the client's
-- language has a translation.
local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L
ns.locale = GetLocale()

local ALIASES = { esMX = "esES" }

function ns.AddLocale(code, strings)
    if code ~= ns.locale and code ~= ALIASES[ns.locale] then return end
    for key, value in pairs(strings) do rawset(L, key, value) end
end
