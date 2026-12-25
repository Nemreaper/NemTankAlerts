-- Nem: Tank Alerts — Profile Storage, Sanitization, Migration, and Character Key Resolution
-- Reunites profile schema defaults, payload sanitization, palette/legacy migration,
-- and fail-closed character-key binding into one self-contained module.

local _, ns = ...
ns = type(ns) == "table" and ns or {}

local CR = ns.ClientRead
local L = ns.L
local UI = ns.UI

local PS = {}
ns.ProfileStore = PS

local pairs, ipairs = pairs, ipairs
local type, pcall, select, rawget = type, pcall, select, rawget
local math_floor, math_max, math_min = math.floor, math.max, math.min

local IsSecret = CR.IsSecret
local PlainNumber = CR.PlainNumber
local PlainString = CR.PlainString
local PlainNonEmptyString = CR.PlainNonEmptyString
local PlainBoolean = CR.PlainBoolean
local PlainTable = CR.PlainTable
local SafeField = CR.SafeField
local SafeQuery = CR.SafeQuery
local Clamp = CR.Clamp

local DEFAULT_FONT_NAME = "Gotham Narrow Ultra"
local ALERT_OFFSET_LIMIT = 400
local UNRESOLVED_CHAR_KEY = "?"
local DEFAULT_COLOR = { r = 1, g = 1, b = 1 }

PS.DEFAULT_FONT_NAME = DEFAULT_FONT_NAME
PS.ALERT_OFFSET_LIMIT = ALERT_OFFSET_LIMIT
PS.UNRESOLVED_CHAR_KEY = UNRESOLVED_CHAR_KEY

local CORE_DEFAULTS = {
    schemaVersion = 2,
    alertPaletteVersion = 2,
    enabled = true,
    combatOnly = true,
    flash = true,
    flashStyle = "pulse",
    fontSize = 25,
    fontName = DEFAULT_FONT_NAME,
    fontOutline = "OUTLINE",
    soundChannel = "Master",
    voiceEnabled = true,
    muteReadyOnPull = true,
    disableInTown = false,
    muteVoiceInSoloWorld = false,
    point = "CENTER",
    relativePoint = "CENTER",
    relativeTo = "UIParent",
    x = 0,
    y = 180,
    singleAlertMode = false,
    alertOffsets = {},
    localeOverride = "auto",
    specs = {},
}
PS.CORE_DEFAULTS = CORE_DEFAULTS

local function Wipe(t)
    if wipe then return wipe(t) end
    for key in pairs(t) do t[key] = nil end
    return t
end
PS.Wipe = Wipe

local function Copy(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local out = {}
    seen[value] = out
    for key, item in pairs(value) do out[Copy(key, seen)] = Copy(item, seen) end
    return out
end
PS.Copy = Copy

local function MergeDefaults(dst, defaults)
    for key, value in pairs(defaults) do
        if dst[key] == nil then
            dst[key] = Copy(value)
        elseif type(dst[key]) == "table" and type(value) == "table" then
            MergeDefaults(dst[key], value)
        end
    end
    return dst
end
PS.MergeDefaults = MergeDefaults

local function ClampAlertOffset(value)
    value = PlainNumber(value)
    if not value then return nil end
    value = math_floor(value + 0.5)
    return math_max(-ALERT_OFFSET_LIMIT, math_min(ALERT_OFFSET_LIMIT, value))
end
PS.ClampAlertOffset = ClampAlertOffset

-- Cuts after at most maxChars UTF-8 characters, never inside one.
-- The edit box limit (SetMaxLetters) counts characters, not bytes.
local function TruncateUTF8(value, maxChars)
    local count, index, length = 0, 1, #value
    while index <= length do
        if count >= maxChars then return value:sub(1, index - 1) end
        local byte = value:byte(index)
        local width = byte >= 0xF0 and 4 or byte >= 0xE0 and 3 or byte >= 0xC0 and 2 or 1
        if index + width - 1 > length then return value:sub(1, index - 1) end
        index = index + width
        count = count + 1
    end
    return value
end
PS.TruncateUTF8 = TruncateUTF8

local function DefaultAlertConfig(alert)
    local cfg = {
        enabled = alert.defaultEnabled ~= false,
        soundEnabled = alert.defaultSoundEnabled ~= false,
        soundName = alert.sound,
        text = nil,
        color = Copy(alert.defaultColor or DEFAULT_COLOR),
    }
    if alert.kind == "power" and alert.belowMax ~= nil then
        cfg.belowMax = alert.belowMax
    end
    return cfg
end
PS.DefaultAlertConfig = DefaultAlertConfig

local function LegacyValue(profile, alert, field)
    local legacy = alert.legacyKey
    if not legacy or alert.skipLegacyMigration then return nil end
    if field == "enabled" then return profile[legacy .. "Enabled"] end
    if field == "soundEnabled" then return profile[legacy .. "SoundEnabled"] end
    if field == "soundName" then return profile[legacy .. "SoundName"] end
    if field == "text" then
        if profile[legacy .. "AlertText"] ~= nil then return profile[legacy .. "AlertText"] end
        return type(profile.customTexts) == "table" and profile.customTexts[legacy] or nil
    end
    if field == "color" then
        return type(profile.alertColors) == "table" and profile.alertColors[legacy] or nil
    end
    return nil
end

local function EnsureAlertConfigDefaults(cfg, alert)
    if cfg.enabled == nil then cfg.enabled = alert.defaultEnabled ~= false end
    if cfg.soundEnabled == nil then cfg.soundEnabled = alert.defaultSoundEnabled ~= false end
    if cfg.soundName == nil then cfg.soundName = alert.sound end
    local defaultColor = alert.defaultColor or DEFAULT_COLOR
    local color = cfg.color
    if color == nil then
        cfg.color = { r = defaultColor.r, g = defaultColor.g, b = defaultColor.b }
    elseif type(color) == "table" then
        if color.r == nil then color.r = defaultColor.r end
        if color.g == nil then color.g = defaultColor.g end
        if color.b == nil then color.b = defaultColor.b end
    end
    if alert.kind == "power" and alert.belowMax ~= nil and cfg.belowMax == nil then
        cfg.belowMax = alert.belowMax
    end
    return cfg
end
PS.EnsureAlertConfigDefaults = EnsureAlertConfigDefaults

local function EnsureSpecSettings(profile, module, migrateLegacy)
    profile.specs = type(profile.specs) == "table" and profile.specs or {}
    local spec = profile.specs[module.specKey]
    if type(spec) ~= "table" then spec = {}; profile.specs[module.specKey] = spec end
    spec.alerts = type(spec.alerts) == "table" and spec.alerts or {}

    for _, alert in ipairs(module.alerts) do
        local cfg = spec.alerts[alert.key]
        if type(cfg) ~= "table" then cfg = {}; spec.alerts[alert.key] = cfg end
        if migrateLegacy then
            for _, field in ipairs({ "enabled", "soundEnabled", "soundName", "text", "color" }) do
                local value = LegacyValue(profile, alert, field)
                if value ~= nil and cfg[field] == nil then cfg[field] = Copy(value) end
            end
        end
        EnsureAlertConfigDefaults(cfg, alert)
    end
    return spec
end
PS.EnsureSpecSettings = EnsureSpecSettings

function PS.GetAlertConfig(db, module, alert)
    if not db then return DefaultAlertConfig(alert) end
    local specs = db.specs
    local spec = type(specs) == "table" and specs[module.specKey]
    if type(spec) == "table" and type(spec.alerts) == "table" then
        local cfg = spec.alerts[alert.key]
        if type(cfg) == "table" then
            return EnsureAlertConfigDefaults(cfg, alert)
        end
    end
    spec = EnsureSpecSettings(db, module, false)
    return spec.alerts[alert.key]
end

local function SanitizeString(value, maxLength)
    local plain = PlainString(value)
    if not plain then return nil end
    return TruncateUTF8(plain, maxLength)
end

local function SanitizeBoolean(value, fallback)
    local plain = PlainBoolean(value)
    return plain == nil and fallback or plain
end

-- Saved media names are kept even when unregistered: a SharedMedia provider can
-- load after this addon. Rendering and playback fall back while it is absent.
local function StoredMediaName(value, maxLength)
    local name = SanitizeString(value, maxLength)
    if not name or name == "" then return nil end
    return name
end

local function ResolveSpecList(specList)
    if type(specList) == "table" then return specList end
    local nta = ns.NTA
    return type(nta) == "table" and type(nta.specList) == "table" and nta.specList or {}
end

local VALID_CHANNELS = { Master = true, SFX = true, Music = true, Ambience = true, Dialog = true }
local VALID_ANCHORS = {
    TOPLEFT = true, TOP = true, TOPRIGHT = true,
    LEFT = true, CENTER = true, RIGHT = true,
    BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

local function SanitizeProfile(input, specList, migrateRemovedFont)
    input = PlainTable(input)
    if not input then return nil end
    local specs = ResolveSpecList(specList)
    local migrateFont = migrateRemovedFont or (ns.NTA and ns.NTA.MigrateRemovedFont)
    local out = Copy(CORE_DEFAULTS)
    local migrateColors = (PlainNumber(input.alertPaletteVersion) or 0) < CORE_DEFAULTS.alertPaletteVersion
    out.enabled = SanitizeBoolean(input.enabled, true)
    out.combatOnly = SanitizeBoolean(input.combatOnly, true)
    out.singleAlertMode = SanitizeBoolean(input.singleAlertMode, false)
    out.flash = SanitizeBoolean(input.flash, true)
    out.flashStyle = PlainString(input.flashStyle) == "fade" and "fade" or "pulse"
    out.fontSize = math_floor(Clamp(input.fontSize, 1, 100, 25) + 0.5)
    if type(migrateFont) == "function" then migrateFont(input) end
    out.fontName = StoredMediaName(input.fontName, 100) or DEFAULT_FONT_NAME
    local fontOutline = PlainString(input.fontOutline)
    out.fontOutline = (fontOutline == "" or fontOutline == "THICKOUTLINE")
        and fontOutline or "OUTLINE"
    local soundChannel = PlainString(input.soundChannel)
    out.soundChannel = VALID_CHANNELS[soundChannel] and soundChannel or "Master"
    out.voiceEnabled = SanitizeBoolean(input.voiceEnabled, true)
    out.muteReadyOnPull = SanitizeBoolean(input.muteReadyOnPull, true)
    out.disableInTown = SanitizeBoolean(input.disableInTown, false)
    out.muteVoiceInSoloWorld = SanitizeBoolean(input.muteVoiceInSoloWorld, false)
    local point, relativePoint = PlainString(input.point), PlainString(input.relativePoint)
    out.point = VALID_ANCHORS[point] and point or "CENTER"
    out.relativePoint = VALID_ANCHORS[relativePoint] and relativePoint or "CENTER"
    local relativeTo = SanitizeString(input.relativeTo, 100)
    out.relativeTo = relativeTo == "UIParent" and relativeTo or "UIParent"
    out.x = Clamp(input.x, -10000, 10000, 0)
    out.y = Clamp(input.y, -10000, 10000, 180)
    out.alertOffsets = {}
    local incomingOffsets = PlainTable(input.alertOffsets) or {}
    for _, module in ipairs(specs) do
        for _, alert in ipairs(module.alerts) do
            local offset = ClampAlertOffset(incomingOffsets[alert.key])
            if offset ~= nil then out.alertOffsets[alert.key] = offset end
        end
    end
    local validLocales = { auto = true }
    if L and type(L.GetAvailableLocales) == "function" then
        for _, info in ipairs(L:GetAvailableLocales()) do
            if type(info) == "table" and type(info.Key) == "string" then validLocales[info.Key] = true end
        end
    end
    local localeOverride = SanitizeString(input.localeOverride, 8)
    out.localeOverride = validLocales[localeOverride] and localeOverride or "auto"
    out.specs = {}

    local incomingSpecs = PlainTable(input.specs) or {}
    for _, module in ipairs(specs) do
        local srcSpec = PlainTable(incomingSpecs[module.specKey]) or {}
        local srcAlerts = PlainTable(srcSpec.alerts) or {}
        local dstSpec = { alerts = {} }
        out.specs[module.specKey] = dstSpec
        for _, alert in ipairs(module.alerts) do
            local src = PlainTable(srcAlerts[alert.key]) or {}
            local cfg = DefaultAlertConfig(alert)
            cfg.enabled = SanitizeBoolean(src.enabled, cfg.enabled)
            cfg.soundEnabled = SanitizeBoolean(src.soundEnabled, cfg.soundEnabled)
            cfg.soundName = StoredMediaName(src.soundName, 100) or alert.sound
            cfg.text = SanitizeString(src.text, 120)
            if alert.kind == "power" and alert.belowMax ~= nil then
                local rawBelow = PlainNumber(src.belowMax)
                if rawBelow ~= nil then
                    rawBelow = math_floor(rawBelow + 0.5)
                    cfg.belowMax = (rawBelow == 0 or rawBelow == 1) and rawBelow or cfg.belowMax
                end
            end
            local color = PlainTable(src.color)
            if color then
                local r = select(1, SafeField(color, "r"))
                local g = select(1, SafeField(color, "g"))
                local b = select(1, SafeField(color, "b"))
                local nr, ng, nb = PlainNumber(r), PlainNumber(g), PlainNumber(b)
                -- Only an exact old default is eligible. Once upgraded, even a
                -- deliberate return to that old color remains a custom choice.
                local oldDefault = false
                if migrateColors and nr and ng and nb then
                    local previous = alert.previousDefaultColor
                    if previous and nr == previous.r and ng == previous.g and nb == previous.b then
                        oldDefault = true
                    elseif type(alert.previousDefaultColors) == "table" then
                        for _, prev in ipairs(alert.previousDefaultColors) do
                            if nr == prev.r and ng == prev.g and nb == prev.b then
                                oldDefault = true
                                break
                            end
                        end
                    end
                end
                if not oldDefault then
                    cfg.color = {
                        r = Clamp(r, 0, 1, cfg.color.r),
                        g = Clamp(g, 0, 1, cfg.color.g),
                        b = Clamp(b, 0, 1, cfg.color.b),
                    }
                end
            end
            dstSpec.alerts[alert.key] = cfg
        end
    end
    return out
end
PS.SanitizeProfile = SanitizeProfile

local function MigrateProfile(profile, specList, migrateRemovedFont)
    if not PlainTable(profile) then return false end
    local specs = ResolveSpecList(specList)
    local oldVersion = PlainNumber(profile.schemaVersion) or 0
    local oldPaletteVersion = PlainNumber(profile.alertPaletteVersion) or 0
    MergeDefaults(profile, CORE_DEFAULTS)
    profile.alertPaletteVersion = oldPaletteVersion
    local migrateLegacy = oldVersion < 2
    for _, module in ipairs(specs) do EnsureSpecSettings(profile, module, migrateLegacy) end

    local sanitized = SanitizeProfile(profile, specs, migrateRemovedFont)
    if not sanitized then return false end
    for key in pairs(CORE_DEFAULTS) do
        if key ~= "specs" then profile[key] = Copy(sanitized[key]) end
    end
    for _, module in ipairs(specs) do
        local current = EnsureSpecSettings(profile, module, false)
        local clean = sanitized.specs[module.specKey]
        for _, alert in ipairs(module.alerts) do
            current.alerts[alert.key] = Copy(clean.alerts[alert.key])
        end
    end
    profile.schemaVersion = CORE_DEFAULTS.schemaVersion
    return true
end
PS.MigrateProfile = MigrateProfile

function PS.UnwrapProfilePayload(payload, specList, migrateRemovedFont)
    if type(payload) ~= "table" or payload._nta ~= true or type(payload.data) ~= "table" then return nil end
    return SanitizeProfile(payload.data, specList, migrateRemovedFont)
end

function PS.SelectLocale(profile)
    local requested = profile and profile.localeOverride or nil
    if requested == nil or requested == "auto" then
        local ok, locale = false, nil
        if type(GetLocale) == "function" then ok, locale = pcall(GetLocale) end
        requested = ok and PlainString(locale) or "enUS"
    end
    local available = false
    if L and type(L.GetAvailableLocales) == "function" then
        for _, info in ipairs(L:GetAvailableLocales()) do
            if info.Key == requested then available = true; break end
        end
    end
    if L and type(L.ApplyLocale) == "function" then
        L:ApplyLocale(available and requested or "enUS")
    end
end

-- Strictly fail-closed via ClientRead: if issecretvalue is absent or throws,
-- regional flag and name components are UNKNOWN (nil).
local function RegionalNames()
    local fn = rawget(_G, "RegionalUniqueNamesEnabled")
    if type(fn) ~= "function" then return false end
    local ok, enabled = pcall(fn)
    if not ok or IsSecret(enabled) then return nil end
    if type(enabled) ~= "boolean" then return enabled and true or false end
    return enabled
end

-- Returns key, regional first name, isRegional. When regional naming is enabled
-- or unreadable, only a plain first name and surname may resolve the key.
-- Otherwise the key is nil and the caller must not persist a binding or migrate.
local function CharacterKey()
    local regional = RegionalNames()
    if regional ~= false then
        local first, surname = SafeQuery(rawget(_G, "UnitNameUnmodified"), "player")
        first, surname = PlainNonEmptyString(first), PlainNonEmptyString(surname)
        if not first or not surname then
            local fallbackFirst, fallbackSurname = SafeQuery(UnitName, "player")
            fallbackFirst, fallbackSurname = PlainNonEmptyString(fallbackFirst), PlainNonEmptyString(fallbackSurname)
            if fallbackFirst and fallbackSurname then
                first, surname = fallbackFirst, fallbackSurname
            else
                first = first or fallbackFirst
                surname = surname or fallbackSurname
            end
        end
        if first and surname then
            return first .. " " .. surname, first, true
        end
        return nil, nil, false
    end
    local name = PlainNonEmptyString((SafeQuery(rawget(_G, "UnitNameUnmodified"), "player")))
        or PlainNonEmptyString((SafeQuery(UnitName, "player")))
        or "?"
    local realm = PlainString((SafeQuery(GetRealmName))) or "Realm"
    return name .. " - " .. realm, nil, false
end
PS.CharacterKey = CharacterKey

local function IsValidProfileName(sv, profileName)
    if type(profileName) ~= "string" or profileName == "" then return false end
    if sv.profiles ~= nil then
        return type(sv.profiles) == "table" and type(sv.profiles[profileName]) == "table"
    end
    return true
end

local function MigrateRegionalProfileKey(sv, newKey, first)
    if type(sv) ~= "table" or type(sv.profileKeys) ~= "table" then return end
    if type(newKey) ~= "string" or newKey == "" or type(first) ~= "string" or first == "" then return end
    if sv.profileKeys[newKey] ~= nil then return end

    -- Legacy keys carry only the first name. Once another two-name character
    -- with that first name is bound, any legacy key could be either one's.
    local sibling = first .. " "
    for key in pairs(sv.profileKeys) do
        if type(key) == "string" and key ~= newKey and key:sub(1, #sibling) == sibling
            and not key:find(" - ", 1, true) then
            return
        end
    end

    -- A legacy key adopted once is tagged with its new owner and never adopted again.
    local claims = type(sv.regionalLegacyClaims) == "table" and sv.regionalLegacyClaims or nil
    local function Adopt(legacyKey, profileName)
        if not claims then
            claims = {}
            sv.regionalLegacyClaims = claims
        end
        claims[legacyKey] = newKey
        sv.profileKeys[newKey] = profileName
    end

    local blankKey = first .. " - "
    local blankProfile = sv.profileKeys[blankKey]
    if not (claims and claims[blankKey]) and IsValidProfileName(sv, blankProfile) then
        Adopt(blankKey, blankProfile)
        return
    end

    local escapedFirst = first:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    local pattern = "^" .. escapedFirst .. " %- .+"
    local matchedKey, matchedProfile, matchCount = nil, nil, 0
    for key, profileName in pairs(sv.profileKeys) do
        if type(key) == "string" and key:find(pattern) and not (claims and claims[key])
            and IsValidProfileName(sv, profileName) then
            matchCount = matchCount + 1
            if matchCount > 1 then return end
            matchedKey, matchedProfile = key, profileName
        end
    end
    if matchCount == 1 then
        Adopt(matchedKey, matchedProfile)
    end
end
PS.MigrateRegionalProfileKey = MigrateRegionalProfileKey

function PS.InitializeDatabase(nta, diagLog)
    local repaired = NemTankAlertsSV ~= nil and type(NemTankAlertsSV) ~= "table"
    if type(NemTankAlertsSV) ~= "table" then NemTankAlertsSV = {} end
    -- Repair the envelope before the shared database or locale touches it.
    -- Keep valid sibling profiles and scalar legacy settings available to migration.
    if type(NemTankAlertsSV.profiles) ~= "table" then
        repaired = repaired or NemTankAlertsSV.profiles ~= nil
        NemTankAlertsSV.profiles = {}
    end
    if type(NemTankAlertsSV.profileKeys) ~= "table" then
        repaired = repaired or NemTankAlertsSV.profileKeys ~= nil
        NemTankAlertsSV.profileKeys = {}
    end
    for name, profile in pairs(NemTankAlertsSV.profiles) do
        if type(name) ~= "string" or name == "" then
            NemTankAlertsSV.profiles[name] = nil; repaired = true
        elseif type(profile) ~= "table" then
            NemTankAlertsSV.profiles[name] = {}; repaired = true
        end
    end
    for character, name in pairs(NemTankAlertsSV.profileKeys) do
        if type(name) ~= "string" or type(NemTankAlertsSV.profiles[name]) ~= "table" then
            NemTankAlertsSV.profileKeys[character] = nil; repaired = true
        end
    end
    nta.profileEnvelopeRepaired = repaired
    if repaired and type(diagLog) == "function" then
        diagLog("profile", "repaired malformed profile envelope")
    end
    if UI and type(UI.RestoreGothamFont) == "function" then
        UI.RestoreGothamFont(NemTankAlertsSV)
    end
    local charKey, regionalFirst, isRegional = CharacterKey()
    nta.charKeyUnresolved = charKey == nil
    if charKey == nil then
        -- The identity is UNKNOWN. Bind this session in memory only: profiles
        -- stay shared, but no character key is written or migrated.
        nta.profiles = UI.MakeProfileDB({ profiles = NemTankAlertsSV.profiles, profileKeys = {} },
            UNRESOLVED_CHAR_KEY, "Default")
    else
        if isRegional then
            MigrateRegionalProfileKey(NemTankAlertsSV, charKey, regionalFirst)
        end
        nta.profiles = UI.MakeProfileDB(NemTankAlertsSV, charKey, "Default")
    end
    nta.profileDB = nta.profiles
    nta.db = nta.profiles:ActiveTable()
    MigrateProfile(nta.db, nta.specList, nta.MigrateRemovedFont)
    PS.SelectLocale(nta.db)
end

function PS.ClearAlertTextOverrides()
    local sv = NemTankAlertsSV
    if type(sv) ~= "table" or type(sv.profiles) ~= "table" then return 0 end
    local cleared = 0
    for _, profile in pairs(sv.profiles) do
        if type(profile) == "table" and type(profile.specs) == "table" then
            for _, spec in pairs(profile.specs) do
                if type(spec) == "table" and type(spec.alerts) == "table" then
                    for _, cfg in pairs(spec.alerts) do
                        if type(cfg) == "table" and cfg.text ~= nil then
                            cfg.text = nil
                            cleared = cleared + 1
                        end
                    end
                end
            end
        end
    end
    return cleared
end
