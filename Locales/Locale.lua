local _, ns = ...

local L = {}
ns.L = L

local active, defaults, registry = {}, {}, {}
local soundRegistry = {}
local soundOverrideProviders = {}
local currentLocale = "enUS"

local displayNames = {
    enUS = "English",
    deDE = "Deutsch",
    esES = "Español",
    esMX = "Español (México)",
    frFR = "Français",
    itIT = "Italiano",
    koKR = "한국어",
    ptBR = "Português",
    ruRU = "Русский",
    zhCN = "简体中文",
    zhTW = "繁體中文",
}

function L:SetDefaultStrings(t)
    for k, v in pairs(t) do defaults[k] = v end
end

function L:RegisterLocale(key, t)
    registry[key] = t
end

function L:ApplyLocale(key)
    wipe(active)
    currentLocale = key
    local r = registry[key]
    if r then
        for k, v in pairs(r) do active[k] = v end
    end
end

function L:RegisterSounds(key, t)
    soundRegistry[key] = t
end

function L:RegisterSoundOverrideProvider(fn)
    if type(fn) ~= "function" then return false end
    for i = 1, #soundOverrideProviders do
        if soundOverrideProviders[i] == fn then return true end
    end
    soundOverrideProviders[#soundOverrideProviders + 1] = fn
    return true
end

function L:GetSoundOverride(name)
    for i = #soundOverrideProviders, 1, -1 do
        local path = soundOverrideProviders[i](self, name, currentLocale)
        if type(path) == "string" and path ~= "" then return path end
    end
    local r = soundRegistry[currentLocale]
    return r and r[name] or nil
end

function L:GetLocale()
    return currentLocale
end

function L:GetDefaultString(key)
    return defaults[key] or key
end

function L:GetDisplayName(key)
    return displayNames[key] or key
end

-- A locale is *registered* as soon as its stub file loads, but most stubs are
-- still empty. Registration and selectability are therefore separate: a saved
-- profile naming an empty locale stays valid, while the language dropdown only
-- offers locales that actually translate something. Otherwise the UI advertises
-- ten languages that silently render as English.
function L:IsRegisteredLocale(key)
    return registry[key] ~= nil
end

function L:GetLocaleCoverage(key)
    local r = registry[key]
    if type(r) ~= "table" then return 0 end
    local n = 0
    for _ in pairs(r) do n = n + 1 end
    return n
end

function L:GetAvailableLocales()
    local out = {}
    for key in pairs(registry) do
        if key == "enUS" or self:GetLocaleCoverage(key) > 0 then
            out[#out + 1] = { Key = key, Name = displayNames[key] or key }
        end
    end
    table.sort(out, function(a, b) return a.Name < b.Name end)
    return out
end

setmetatable(L, {
    __index = function(_, key)
        if type(key) == "string" then
            return active[key] or defaults[key] or key
        end
        return nil
    end,
})
