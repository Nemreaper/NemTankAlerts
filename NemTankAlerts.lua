-- Nem: Tank Alerts
-- Event-driven Patch 12.1 tank alerts with fail-closed secret-value handling.

local ADDON_NAME, ns = ...
local L = ns.L
local UI = ns.UI

local NTA = {}
_G.NemTankAlerts = NTA
ns.NTA = NTA
NTA.UI = UI

local NTA_VERSION = "12.1.17"
local NTA_MEDIA = "Interface\\AddOns\\NemTankAlerts\\Media\\"
local NTA_FOREVER_MEDIA = "Interface\\AddOns\\NemTankAlerts\\Forever\\Media\\"
local NTA_FONTS = "Interface\\AddOns\\NemTankAlerts\\Fonts\\"
local GCD_SPELL_ID = 61304
-- SpellConstantsDocumentation.lua, live build 69814.
local GLOBAL_RECOVERY_CATEGORY = 133
local MAX_SELECTED_COOLDOWN = 60

NTA.VERSION = NTA_VERSION
NTA.ADDON_NAME = ADDON_NAME
NTA.VOICE_PRIO_LOW = 1
NTA.VOICE_PRIO_NORMAL = 2
NTA.VOICE_PRIO_HIGH = 3
NTA.VOICE_PRIO_CRITICAL = 4

local pairs, ipairs = pairs, ipairs
local math_abs, math_floor, math_max, math_min = math.abs, math.floor, math.max, math.min
local string_format, string_lower = string.format, string.lower
local table_insert, table_sort = table.insert, table.sort
local type, tostring = type, tostring
local pcall = pcall

local function Wipe(t)
    if wipe then return wipe(t) end
    for key in pairs(t) do t[key] = nil end
    return t
end

local function Copy(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local out = {}
    seen[value] = out
    for key, item in pairs(value) do out[Copy(key, seen)] = Copy(item, seen) end
    return out
end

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

-- A failed secret check is itself unreadable. Callers never interpret that as a value.
local function IsSecret(value)
    if type(issecretvalue) ~= "function" then return true end
    local ok, result = pcall(issecretvalue, value)
    if not ok then return true end
    if result == false then return false end
    return true
end

local function PlainNumber(value)
    if IsSecret(value) then return nil end
    if type(value) ~= "number" then return nil end
    if value ~= value or value == math.huge or value == -math.huge then return nil end
    return value
end

local function PlainString(value)
    if IsSecret(value) or type(value) ~= "string" then return nil end
    return value
end

local function PlainBoolean(value)
    if IsSecret(value) then return nil end
    if type(value) ~= "boolean" then return nil end
    return value
end

local function SafeField(record, key)
    if IsSecret(record) then return nil, false end
    local kind = type(record)
    if kind ~= "table" and kind ~= "userdata" then return nil, false end
    local ok, value = pcall(function() return record[key] end)
    if not ok or IsSecret(value) then return nil, false end
    return value, true
end

local testClockProvider
local function SafeNow()
    local provider = testClockProvider or GetTime
    if type(provider) ~= "function" then return nil end
    local ok, value = pcall(provider)
    return ok and PlainNumber(value) or nil
end

-- Deterministic simulator seam. Production never sets this provider.
function NTA:_SetClockForTests(provider)
    testClockProvider = type(provider) == "function" and provider or nil
end

local function Clamp(value, lo, hi, fallback)
    value = PlainNumber(value)
    if not value then return fallback end
    return math_max(lo, math_min(hi, value))
end

local diag
local function ReportError(label, err)
    local message = string_format("Nem: Tank Alerts [%s]: %s", tostring(label), tostring(err))
    if diag and type(diag.Log) == "function" then pcall(diag.Log, diag, "error", "%s", message) end
    local ok, handler = false, nil
    if type(geterrorhandler) == "function" then ok, handler = pcall(geterrorhandler) end
    if ok and type(handler) == "function" then pcall(handler, message) end
end

local function SafeCall(label, fn, ...)
    if type(fn) ~= "function" then return false, nil end
    local ok, result, extra = pcall(fn, ...)
    if not ok then ReportError(label, result) end
    return ok, result, extra
end
NTA.SafeCall = SafeCall

local function DiagLog(category, fmt, ...)
    if diag and type(diag.Log) == "function" then pcall(diag.Log, diag, category, fmt, ...) end
end

-- Performance collection is opt-in and event-driven. It never creates a timer.
local perf = { enabled = false, rows = {} }
local function PerfStart()
    if not perf.enabled or type(debugprofilestop) ~= "function" then return nil end
    local ok, value = pcall(debugprofilestop)
    return ok and PlainNumber(value) or nil
end

local function PerfStop(label, started)
    if not started or type(debugprofilestop) ~= "function" then return end
    local ok, finished = pcall(debugprofilestop)
    finished = ok and PlainNumber(finished) or nil
    if not finished then return end
    local elapsed = math_max(0, finished - started)
    local row = perf.rows[label] or { calls = 0, total = 0, max = 0 }
    row.calls = row.calls + 1
    row.total = row.total + elapsed
    row.max = math_max(row.max, elapsed)
    perf.rows[label] = row
end

function NTA:GetPerformanceSnapshot()
    return Copy(perf)
end

local function Msg(text)
    text = tostring(text)
    DiagLog("nta", "%s", text)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cffcd7f32Nem: Tank Alerts:|r " .. text)
    end
end

local function ColorText(hex, text)
    return "|c" .. hex .. tostring(text) .. "|r"
end

local function CmdLine(command, description)
    return "  " .. ColorText("ffffd700", command) .. "  —  " .. description
end

local function AliasCmdLine(command)
    return "  " .. string_format(L["(All commands also work with %s)"], ColorText("ffffd700", command))
end

-- ============================================================
-- Media
-- ============================================================

local BUNDLED_FONTS = {
    ["Accidental Presidency"]        = NTA_FONTS .. "Accidental Presidency.ttf",
    ["Action Man"]                   = NTA_FONTS .. "ActionMan.ttf",
    ["Alba Super"]                   = NTA_FONTS .. "ALBAS___.ttf",
    ["Arm Wrestler"]                 = NTA_FONTS .. "ArmWrestler.ttf",
    ["Avant Garde LT Book"]          = NTA_FONTS .. "AvantGarde_LT_Book_Regular.ttf",
    ["Baars"]                        = NTA_FONTS .. "BAARS___.TTF",
    ["Blazed"]                       = NTA_FONTS .. "Blazed.ttf",
    ["Boris Black Bloxx"]            = NTA_FONTS .. "BorisBlackBloxx.ttf",
    ["Boris Black Bloxx Dirty"]      = NTA_FONTS .. "BorisBlackBloxxDirty.ttf",
    ["Cabin"]                        = NTA_FONTS .. "Cabin-Regular.ttf",
    ["Celestia Medium Redux"]        = NTA_FONTS .. "CelestiaMediumRedux1.55.ttf",
    ["Century Gothic"]               = NTA_FONTS .. "centurygothic.ttf",
    ["Collegia"]                     = NTA_FONTS .. "COLLEGIA.ttf",
    ["Continuum Medium"]             = NTA_FONTS .. "ContinuumMedium.ttf",
    ["DejaVu Sans"]                  = NTA_FONTS .. "DejaVuSans.ttf",
    ["DejaVu Sans Bold"]             = NTA_FONTS .. "DejaVuSans-Bold.ttf",
    ["Die Die Die"]                  = NTA_FONTS .. "DieDieDie.ttf",
    ["Diogenes"]                     = NTA_FONTS .. "DIOGENES.ttf",
    ["Disko"]                        = NTA_FONTS .. "Disko.ttf",
    ["Expressway Bold"]              = NTA_FONTS .. "Expressway-Bold.ttf",
    ["Fraks"]                        = NTA_FONTS .. "FRAKS___.ttf",
    ["Gotham Narrow Ultra"]          = NTA_FONTS .. "GothamNarrow-Ultra.ttf",
    ["Homespun"]                     = NTA_FONTS .. "Homespun.ttf",
    ["Impact"]                       = NTA_FONTS .. "impact.ttf",
    ["JetBrains Mono"]               = NTA_FONTS .. "JetBrainsMono-Regular.ttf",
    ["Liberation Sans"]              = NTA_FONTS .. "LiberationSans-Regular.ttf",
    ["Liberation Serif"]             = NTA_FONTS .. "LiberationSerif-Regular.ttf",
    ["Mystik Orbs"]                  = NTA_FONTS .. "MystikOrbs.ttf",
    ["Nanum Gothic"]                 = NTA_FONTS .. "NanumGothic-Regular.ttf",
    ["Nunito"]                       = NTA_FONTS .. "Nunito-Regular.ttf",
    ["PT Sans Narrow Bold"]          = NTA_FONTS .. "PTSansNarrow-Bold.ttf",
    ["Pokemon Solid"]                = NTA_FONTS .. "Pokemon Solid.ttf",
    ["Prototype"]                    = NTA_FONTS .. "Prototype.ttf",
    ["Roboto Condensed Bold"]        = NTA_FONTS .. "RobotoCondensed-Bold.ttf",
    ["Rock Show Whiplash"]           = NTA_FONTS .. "Rock Show Whiplash.ttf",
    ["SF Diego Sans"]                = NTA_FONTS .. "SF Diego Sans.ttf",
    ["Solange"]                      = NTA_FONTS .. "Solange.ttf",
    ["Starcine"]                     = NTA_FONTS .. "starcine.ttf",
    ["Trashco"]                      = NTA_FONTS .. "trashco.ttf",
    ["Ubuntu Condensed"]             = NTA_FONTS .. "Ubuntu-C.ttf",
    ["Ubuntu Light"]                 = NTA_FONTS .. "Ubuntu-L.ttf",
    ["Verdana"]                      = NTA_FONTS .. "Verdana.ttf",
    ["Waltograph UI"]                = NTA_FONTS .. "waltographUI.ttf",
    ["X360"]                         = NTA_FONTS .. "X360.ttf",
    ["Yanone Kaffeesatz"]            = NTA_FONTS .. "YanoneKaffeesatz-Regular.ttf",
}
local DEFAULT_FONT_NAME = "Gotham Narrow Ultra"
local ALERT_FALLBACK_FONT_NAME = "Roboto Condensed Bold"
local UI_FONT_NAME = "Prototype"
local UI_FALLBACK_FONT_NAME = "PT Sans Narrow Bold"

-- David explicitly restored all 32 quarantined fonts on 2026-09-05.
-- Keep their saved selections. Fritz Quadrata was not in that restoration.
local REMOVED_FONTS = { ["Fritz Quadrata"] = true }

function NTA.MigrateRemovedFont(profile)
    if type(profile) ~= "table" or not REMOVED_FONTS[profile.fontName] then return false end
    profile.fontName = DEFAULT_FONT_NAME
    return true
end

local BUNDLED_SOUNDS = {
    ["Bell"]               = NTA_MEDIA .. "Bell.ogg",
    ["Bleeper"]            = NTA_MEDIA .. "Bleeper.ogg",
    ["Drums"]              = NTA_MEDIA .. "Drums.ogg",
    ["Heartbeat Single"]   = NTA_MEDIA .. "HeartbeatSingle.ogg",
    ["Lamp"]               = NTA_MEDIA .. "Lamp.ogg",
    ["Metal Gear Spotted"] = NTA_MEDIA .. "MetalGearSpotted.ogg",
    ["Oh No"]              = NTA_MEDIA .. "OhNo.ogg",
    ["Ping"]               = NTA_MEDIA .. "Ping.ogg",
    ["Redfox"]             = NTA_MEDIA .. "Redfox.ogg",
    ["Robot Blip"]         = NTA_MEDIA .. "RobotBlip.ogg",
    ["Sharp Punch"]        = NTA_MEDIA .. "SharpPunch.ogg",
    ["Shotgun"]            = NTA_MEDIA .. "Shotgun.ogg",
    ["Sonar"]              = NTA_MEDIA .. "Sonar.ogg",
    ["Sonarr"]             = NTA_MEDIA .. "Sonarr.ogg",
    ["Water Drop"]         = NTA_MEDIA .. "WaterDrop.ogg",
}

local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
if LSM then
    for name, path in pairs(BUNDLED_FONTS) do LSM:Register("font", name, path) end
    for name, path in pairs(BUNDLED_SOUNDS) do LSM:Register("sound", name, path) end
end

-- Fetches without LSM's own default, so an unregistered name reads as absent.
local function FetchSharedMedia(mediaType, name)
    if not LSM or type(LSM.Fetch) ~= "function" or type(name) ~= "string" then return nil end
    local ok, path = pcall(LSM.Fetch, LSM, mediaType, name, true)
    if ok and type(path) == "string" and path ~= "" then return path end
    return nil
end

-- Re-resolve the live HUD face when the saved SharedMedia font registers late.
if LSM and type(LSM.RegisterCallback) == "function" then
    LSM.RegisterCallback(NTA, "LibSharedMedia_Registered", function(_, mediaType, key)
        if mediaType == "font" and NTA.db and key == NTA.db.fontName then NTA:ApplyDisplaySettings() end
    end)
end

-- Forever-only voices register here; retail never calls it. The first registration of a name wins.
function NTA:RegisterBundledSound(name, path)
    if type(name) ~= "string" or name == "" or type(path) ~= "string" or path == "" then return false end
    if BUNDLED_SOUNDS[name] then return true end
    if not path:find("Interface\\", 1, true) then path = NTA_MEDIA .. path end
    BUNDLED_SOUNDS[name] = path
    if LSM then LSM:Register("sound", name, path) end
    return true
end

local FONT_NAMES = {}
local function RefreshFontNames()
    for index = #FONT_NAMES, 1, -1 do FONT_NAMES[index] = nil end
    local seen = {}
    for name in pairs(BUNDLED_FONTS) do
        seen[name] = true
        FONT_NAMES[#FONT_NAMES + 1] = name
    end
    if LSM and type(LSM.HashTable) == "function" then
        local mediaType = LSM.MediaType and LSM.MediaType.FONT or "font"
        local ok, sharedFonts = pcall(LSM.HashTable, LSM, mediaType)
        if ok and type(sharedFonts) == "table" then
            for name, path in pairs(sharedFonts) do
                if name ~= "Friz Quadrata TT" and type(path) == "string" and not seen[name] then
                    seen[name] = true
                    FONT_NAMES[#FONT_NAMES + 1] = name
                end
            end
        end
    end
    table_sort(FONT_NAMES)
end
RefreshFontNames()

local CJK_LOCALES = { zhCN = true, zhTW = true, koKR = true }
local CYRILLIC_LOCALES = { ruRU = true }
-- Measured glyph exclusions: restored faces require all 66 Russian letters.
-- Keep each saved choice and substitute only its displayed face for this locale.
local NO_CYRILLIC_FONTS = {
    ["Accidental Presidency"] = true,
    ["Action Man"] = true,
    ["Alba Super"] = true,
    ["Arm Wrestler"] = true,
    ["Avant Garde LT Book"] = true,
    ["Baars"] = true,
    ["Blazed"] = true,
    ["Boris Black Bloxx"] = true,
    ["Boris Black Bloxx Dirty"] = true,
    ["Cabin"] = true,
    ["Collegia"] = true,
    ["Continuum Medium"] = true,
    ["Die Die Die"] = true,
    ["Diogenes"] = true,
    ["Disko"] = true,
    ["Fraks"] = true,
    ["Mystik Orbs"] = true,
    ["Nanum Gothic"] = true,
    ["Pokemon Solid"] = true,
    ["Prototype"] = true,
    ["SF Diego Sans"] = true,
    ["Solange"] = true,
    ["Starcine"] = true,
    ["Trashco"] = true,
    ["Waltograph UI"] = true,
    ["Yanone Kaffeesatz"] = true,
}
-- Restored faces require all 58 measured Western European accent characters.
-- Existing bundled exclusions retain their previous behavior.
local LATIN_EXT_LOCALES = {
    deDE = true, frFR = true, esES = true, esMX = true, ptBR = true, itIT = true,
}
local NO_LATIN_EXT_FONTS = {
    ["Accidental Presidency"] = true,
    ["Action Man"] = true,
    ["Alba Super"] = true,
    ["Arm Wrestler"] = true,
    ["Die Die Die"] = true,
    ["Fraks"] = true,
    ["Mystik Orbs"] = true,
    ["Nanum Gothic"] = true,
    ["SF Diego Sans"] = true,
    ["Trashco"] = true,
}
local CJK_FONT_CANDIDATES = {
    zhTW = { "Fonts\\ARKai_T.ttf", "Fonts\\bKAI00M.ttf", "Fonts\\ARHei.ttf", "Fonts\\bHEI00M.ttf", "Fonts\\ARKai_C.ttf" },
    zhCN = { "Fonts\\ARHei.ttf", "Fonts\\ARKai_C.ttf", "Fonts\\bHEI00M.ttf", "Fonts\\bKAI00M.ttf" },
    koKR = { "Fonts\\2002.ttf", "Fonts\\K_Pagetext.TTF", "Fonts\\bHEI00M.ttf" },
}
local cjkFontResolved, fontProbeFS, fontPathUsable = {}, nil, {}
local fontProbeSerial = 0

local function IsUsableFontPath(path)
    if type(path) ~= "string" or path == "" then return false end
    if fontPathUsable[path] ~= nil then return fontPathUsable[path] end
    if not UIParent or not UIParent.CreateFontString
        or type(CreateFont) ~= "function" then return false end
    -- Attaching a distinct Font initializes cold faces without coupling paths.
    -- Setter return values do not establish that the requested face loaded.
    local ok, loaded = pcall(function()
        fontProbeSerial = fontProbeSerial + 1
        local fontProbeObject = CreateFont("NemTankAlertsFontProbe" .. fontProbeSerial)
        fontProbeFS = fontProbeFS or UIParent:CreateFontString(nil, "ARTWORK")
        fontProbeObject:SetFont(path, 12, "")
        fontProbeFS:SetFontObject(fontProbeObject)
        return fontProbeFS:GetFont()
    end)
    fontPathUsable[path] = ok and type(loaded) == "string"
        and loaded:gsub("/", "\\"):lower() == path:gsub("/", "\\"):lower()
    return fontPathUsable[path]
end

local function ResolveCJKFont(locale)
    if cjkFontResolved[locale] ~= nil then return cjkFontResolved[locale] or nil end
    for _, path in ipairs(CJK_FONT_CANDIDATES[locale] or {}) do
        if IsUsableFontPath(path) then
            cjkFontResolved[locale] = path
            return path
        end
    end
    cjkFontResolved[locale] = false
    return nil
end

local function LocaleFontOverride()
    local locale = L and L:GetLocale() or "enUS"
    if CJK_LOCALES[locale] then return ResolveCJKFont(locale) or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF" end
    return nil
end

local function IsCyrillicLocale()
    local locale = L and L:GetLocale() or "enUS"
    return CYRILLIC_LOCALES[locale] == true
end

local function IsLatinExtLocale()
    local locale = L and L:GetLocale() or "enUS"
    return LATIN_EXT_LOCALES[locale] == true
end

local function ResolveAvailableFontPath(name)
    local bundled = BUNDLED_FONTS[name]
    if bundled then return IsUsableFontPath(bundled) and bundled or nil end
    local path = FetchSharedMedia("font", name)
    if path then
        path = path:gsub("/", "\\")
        if IsUsableFontPath(path) then return path end
    end
    return nil
end

local function ResolveUIFont()
    local localePath = LocaleFontOverride()
    if localePath then return localePath end
    if IsCyrillicLocale() then return BUNDLED_FONTS[UI_FALLBACK_FONT_NAME] end
    return ResolveAvailableFontPath(UI_FONT_NAME) or BUNDLED_FONTS[UI_FALLBACK_FONT_NAME]
end

local function ResolveFontPath(name)
    local localePath = LocaleFontOverride()
    if localePath then return localePath end
    name = name or DEFAULT_FONT_NAME
    -- A saved SharedMedia face that is not registered yet renders the default.
    -- The saved name is kept, so the face returns once its addon registers it.
    if not BUNDLED_FONTS[name] and not FetchSharedMedia("font", name) then name = DEFAULT_FONT_NAME end
    if (IsCyrillicLocale() and NO_CYRILLIC_FONTS[name])
        or (IsLatinExtLocale() and NO_LATIN_EXT_FONTS[name]) then
        name = ALERT_FALLBACK_FONT_NAME
    end
    return ResolveAvailableFontPath(name)
        or BUNDLED_FONTS[ALERT_FALLBACK_FONT_NAME]
end

local function GetSoundPath(name)
    name = PlainString(name)
    if not name then return nil end
    local override = L and L:GetSoundOverride(name)
    if type(override) == "string" and override ~= "" then return override end
    if BUNDLED_SOUNDS[name] then return BUNDLED_SOUNDS[name] end
    if LSM then
        local ok, path = pcall(LSM.Fetch, LSM, "sound", name)
        if ok and type(path) == "string" then return path:gsub("/", "\\") end
    end
    return BUNDLED_SOUNDS["Robot Blip"]
end

local function IsSoundAvailable(name)
    if name == "None" or name == "Mute" then return true end
    local override = L and L:GetSoundOverride(name)
    if type(override) == "string" and override ~= "" then return true end
    return BUNDLED_SOUNDS[name] ~= nil or FetchSharedMedia("sound", name) ~= nil
end

-- ============================================================
-- Spec registry and profile storage
-- ============================================================

local CORE_DEFAULTS = {
    schemaVersion = 2,
    alertPaletteVersion = 1,
    enabled = true,
    combatOnly = true,
    flash = true,
    flashStyle = "pulse",
    fontSize = 25,
    fontName = DEFAULT_FONT_NAME,
    fontOutline = "OUTLINE",
    soundChannel = "Master",
    voiceEnabled = true,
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

NTA.specs = {}
NTA.specList = {}
NTA.specIDMap = {}
NTA.trackedSpellIDs = {}

local ALERT_OFFSET_LIMIT = 400
local VALID_ALERT_KINDS = { power = true, ability = true, ledger = true }

local function ClampAlertOffset(value)
    value = PlainNumber(value)
    if not value then return nil end
    value = math_floor(value + 0.5)
    return math_max(-ALERT_OFFSET_LIMIT, math_min(ALERT_OFFSET_LIMIT, value))
end
NTA.ClampAlertOffset = ClampAlertOffset

local function ValidateAlert(specKey, alert, seen)
    if type(alert) ~= "table" then return false, "alert is not a table" end
    if type(alert.key) ~= "string" or alert.key == "" then return false, "missing key" end
    if seen[alert.key] then return false, "duplicate key " .. alert.key end
    seen[alert.key] = true
    if not VALID_ALERT_KINDS[alert.kind] then return false, "invalid kind for " .. alert.key end
    if not PlainNumber(alert.spellID) or alert.spellID <= 0 then return false, "invalid spellID for " .. alert.key end
    if type(alert.sound) ~= "string" or type(alert.soundFile) ~= "string" then
        return false, "missing sound metadata for " .. alert.key
    end
    if alert.kind == "power" and not PlainNumber(alert.powerType) then
        return false, "missing powerType for " .. alert.key
    end
    if alert.kind == "ability" or alert.kind == "ledger" then
        local cd = PlainNumber(alert.baseCooldown)
        if not cd or cd <= 0 or cd > MAX_SELECTED_COOLDOWN then
            return false, "cooldown outside 0 < cd <= 60 for " .. alert.key
        end
        if type(alert.usesCharges) ~= "boolean" then
            return false, "missing charge model for " .. alert.key
        end
        if alert.usesCharges and alert.chargeMode ~= "cap" and alert.chargeMode ~= "ready" then
            return false, "missing charge alert mode for " .. alert.key
        end
        if alert.kind == "ledger" then
            local duration = PlainNumber(alert.predictionDuration)
            if not duration or duration <= 0 or duration > MAX_SELECTED_COOLDOWN then
                return false, "invalid ledger prediction for " .. alert.key
            end
        end
    end
    for _, field in ipairs({ "text", "spellFallback", "textSpellFallback" }) do
        if alert[field] ~= nil and type(alert[field]) ~= "string" then
            return false, "invalid " .. field .. " for " .. alert.key
        end
    end
    if alert.rank ~= nil and not PlainNumber(alert.rank) then
        return false, "invalid rank for " .. alert.key
    end
    if alert.yOffset ~= nil then
        local offset = PlainNumber(alert.yOffset)
        if not offset or offset < -ALERT_OFFSET_LIMIT or offset > ALERT_OFFSET_LIMIT then
            return false, "yOffset outside +/-" .. ALERT_OFFSET_LIMIT .. " for " .. alert.key
        end
    end
    if alert.spellVariants ~= nil then
        if type(alert.spellVariants) ~= "table" or #alert.spellVariants < 2 then
            return false, "invalid spell variants for " .. alert.key
        end
        alert.variantBySpellID = {}
        for _, variant in ipairs(alert.spellVariants) do
            local spellID = PlainNumber(variant.spellID)
            if not spellID or spellID <= 0 or type(variant.sound) ~= "string"
                or type(variant.soundFile) ~= "string" then
                return false, "invalid spell variant for " .. alert.key
            end
            if alert.variantBySpellID[spellID] then
                return false, "duplicate spell variant for " .. alert.key
            end
            alert.variantBySpellID[spellID] = variant
        end
        if not alert.variantBySpellID[alert.spellID] then
            return false, "base spell missing from variants for " .. alert.key
        end
    end
    alert.storageID = specKey .. "." .. alert.key
    alert.specKey = specKey
    return true
end

function NTA:RegisterSpec(specKey, module)
    if type(specKey) ~= "string" or type(module) ~= "table" then return false end
    if self.specs[specKey] then ReportError("register", "duplicate spec " .. specKey); return false end
    if type(module.class) ~= "string" or not PlainNumber(module.specID)
        or type(module.specName) ~= "string" or type(module.alerts) ~= "table" then
        ReportError("register:" .. specKey, "invalid module contract")
        return false
    end
    if self.specIDMap[module.specID] then
        ReportError("register:" .. specKey, "duplicate specialization ID")
        return false
    end

    local seen = {}
    for _, alert in ipairs(module.alerts) do
        local ok, err = ValidateAlert(specKey, alert, seen)
        if not ok then ReportError("register:" .. specKey, err); return false end
    end

    module.specKey = specKey
    self.specs[specKey] = module
    self.specIDMap[module.specID] = module
    table_insert(self.specList, module)

    for _, alert in ipairs(module.alerts) do
        local variants = alert.spellVariants or { alert }
        for _, variant in ipairs(variants) do
            self.trackedSpellIDs[variant.spellID] = alert
            local path = variant.soundPath or (NTA_MEDIA .. variant.soundFile)
            local previous = BUNDLED_SOUNDS[variant.sound]
            if previous and previous ~= path then
                ReportError("register:" .. specKey, "conflicting sound " .. variant.sound)
                return false
            end
            BUNDLED_SOUNDS[variant.sound] = path
            if LSM then LSM:Register("sound", variant.sound, path) end
        end
    end
    return true
end

local function DefaultAlertConfig(alert)
    return {
        enabled = true,
        soundEnabled = true,
        soundName = alert.sound,
        text = nil,
        color = Copy(alert.defaultColor or { r = 1, g = 1, b = 1 }),
    }
end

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

local function EnsureSpecSettings(profile, module, migrateLegacy)
    profile.specs = type(profile.specs) == "table" and profile.specs or {}
    local spec = profile.specs[module.specKey]
    if type(spec) ~= "table" then spec = {}; profile.specs[module.specKey] = spec end
    spec.alerts = type(spec.alerts) == "table" and spec.alerts or {}

    for _, alert in ipairs(module.alerts) do
        local cfg = spec.alerts[alert.key]
        if type(cfg) ~= "table" then cfg = {}; spec.alerts[alert.key] = cfg end
        local defaults = DefaultAlertConfig(alert)
        if migrateLegacy then
            for _, field in ipairs({ "enabled", "soundEnabled", "soundName", "text", "color" }) do
                local value = LegacyValue(profile, alert, field)
                if value ~= nil and cfg[field] == nil then cfg[field] = Copy(value) end
            end
        end
        MergeDefaults(cfg, defaults)
    end
    return spec
end

local MigrateProfile

function NTA:GetAlertConfig(module, alert)
    if not self.db then return DefaultAlertConfig(alert) end
    local specs = self.db.specs
    local spec = type(specs) == "table" and specs[module.specKey]
    if type(spec) == "table" and type(spec.alerts) == "table" then
        local cfg = spec.alerts[alert.key]
        if type(cfg) == "table" then
            MergeDefaults(cfg, DefaultAlertConfig(alert))
            return cfg
        end
    end
    spec = EnsureSpecSettings(self.db, module, false)
    return spec.alerts[alert.key]
end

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
NTA.TruncateUTF8 = TruncateUTF8

local function SanitizeString(value, maxLength)
    if IsSecret(value) or type(value) ~= "string" then return nil end
    return TruncateUTF8(value, maxLength)
end

local function SanitizeBoolean(value, fallback)
    local plain = PlainBoolean(value)
    return plain == nil and fallback or plain
end

local function PlainTable(value)
    if IsSecret(value) or type(value) ~= "table" then return nil end
    return value
end

-- Saved media names are kept even when unregistered: a SharedMedia provider can
-- load after this addon. Rendering and playback fall back while it is absent.
local function StoredMediaName(value, maxLength)
    local name = SanitizeString(value, maxLength)
    if not name or name == "" then return nil end
    return name
end

local function SanitizeProfile(input)
    input = PlainTable(input)
    if not input then return nil end
    local out = Copy(CORE_DEFAULTS)
    local migrateColors = (PlainNumber(input.alertPaletteVersion) or 0) < CORE_DEFAULTS.alertPaletteVersion
    out.enabled = SanitizeBoolean(input.enabled, true)
    out.combatOnly = SanitizeBoolean(input.combatOnly, true)
    out.singleAlertMode = SanitizeBoolean(input.singleAlertMode, false)
    out.flash = SanitizeBoolean(input.flash, true)
    out.flashStyle = PlainString(input.flashStyle) == "fade" and "fade" or "pulse"
    out.fontSize = math_floor(Clamp(input.fontSize, 1, 100, 25) + 0.5)
    NTA.MigrateRemovedFont(input)
    out.fontName = StoredMediaName(input.fontName, 100) or DEFAULT_FONT_NAME
    local fontOutline = PlainString(input.fontOutline)
    out.fontOutline = (fontOutline == "" or fontOutline == "THICKOUTLINE")
        and fontOutline or "OUTLINE"
    local validChannels = { Master = true, SFX = true, Music = true, Ambience = true, Dialog = true }
    local soundChannel = PlainString(input.soundChannel)
    out.soundChannel = validChannels[soundChannel] and soundChannel or "Master"
    out.voiceEnabled = SanitizeBoolean(input.voiceEnabled, true)
    local validAnchors = {
        TOPLEFT = true, TOP = true, TOPRIGHT = true,
        LEFT = true, CENTER = true, RIGHT = true,
        BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
    }
    local point, relativePoint = PlainString(input.point), PlainString(input.relativePoint)
    out.point = validAnchors[point] and point or "CENTER"
    out.relativePoint = validAnchors[relativePoint] and relativePoint or "CENTER"
    local relativeTo = SanitizeString(input.relativeTo, 100)
    out.relativeTo = relativeTo == "UIParent" and relativeTo or "UIParent"
    out.x = Clamp(input.x, -10000, 10000, 0)
    out.y = Clamp(input.y, -10000, 10000, 180)
    out.alertOffsets = {}
    local incomingOffsets = PlainTable(input.alertOffsets) or {}
    for _, module in ipairs(NTA.specList) do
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
    for _, module in ipairs(NTA.specList) do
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
            local color = PlainTable(src.color)
            if color then
                local r = select(1, SafeField(color, "r"))
                local g = select(1, SafeField(color, "g"))
                local b = select(1, SafeField(color, "b"))
                local previous = alert.previousDefaultColor
                -- Only an exact old default is eligible. Once upgraded, even a
                -- deliberate return to that old color remains a custom choice.
                local oldDefault = migrateColors and previous
                    and PlainNumber(r) == previous.r and PlainNumber(g) == previous.g
                    and PlainNumber(b) == previous.b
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

MigrateProfile = function(profile)
    if not PlainTable(profile) then return false end
    local oldVersion = PlainNumber(profile.schemaVersion) or 0
    local oldPaletteVersion = PlainNumber(profile.alertPaletteVersion) or 0
    MergeDefaults(profile, CORE_DEFAULTS)
    profile.alertPaletteVersion = oldPaletteVersion
    local migrateLegacy = oldVersion < 2
    for _, module in ipairs(NTA.specList) do EnsureSpecSettings(profile, module, migrateLegacy) end

    local sanitized = SanitizeProfile(profile)
    if not sanitized then return false end
    for key in pairs(CORE_DEFAULTS) do
        if key ~= "specs" then profile[key] = Copy(sanitized[key]) end
    end
    for _, module in ipairs(NTA.specList) do
        local current = EnsureSpecSettings(profile, module, false)
        local clean = sanitized.specs[module.specKey]
        for _, alert in ipairs(module.alerts) do
            current.alerts[alert.key] = Copy(clean.alerts[alert.key])
        end
    end
    profile.schemaVersion = CORE_DEFAULTS.schemaVersion
    return true
end

function NTA:_MigrateProfileForTests(profile)
    return MigrateProfile(profile)
end

function NTA:UnwrapProfilePayload(payload)
    if type(payload) ~= "table" or payload._nta ~= true or type(payload.data) ~= "table" then return nil end
    return SanitizeProfile(payload.data)
end

-- ============================================================
-- Guarded gameplay readers
-- ============================================================

local state = {
    inCombat = false,
    activeSpecID = nil,
    activeModule = nil,
    ledger = {},
    latches = {},
    results = {},
    resolvedSpellIDs = {},
    chargeMaximums = {},
    provenExpiries = {},
    wakeGeneration = 0,
    scheduledWakeAt = nil,
    knownWakes = {},
    dead = nil,
    inPetBattle = false,
    contextSuppressed = false,
    activationTime = 0,
    readDiagnostics = {},
    readSignatures = {},
}

-- Diagnostic capture uses the API response already being evaluated. Snapshots
-- never re-query cooldowns outside their event context or retain secret values.
local diagnosticRead
local diagnosticEventPayload
local READ_DIAGNOSTIC_FIELDS = {
    charges = { "currentCharges", "maxCharges", "isActive", "cooldownStartTime", "cooldownDuration", "chargeModRate" },
    cooldown = { "isEnabled", "isActive", "isOnGCD", "startTime", "duration", "modRate", "activeCategory" },
}

local function DiagnosticScalar(value)
    if IsSecret(value) then return "UNKNOWN" end
    local kind = type(value)
    if kind == "nil" or kind == "boolean" or kind == "number" then return tostring(value) end
    return kind
end

local function DiagnosticsActive()
    if not diag or type(diag.IsActive) ~= "function" then return false end
    local ok, active = pcall(diag.IsActive, diag)
    return ok and active == true
end

local function CaptureReadRecord(spellID, channel, ok, record)
    local trace = diagnosticRead
    if not trace or trace.spellID ~= spellID then return end
    if not ok then trace[channel] = "ERROR"; return end
    if IsSecret(record) then trace[channel] = "UNKNOWN"; return end
    if record == nil then trace[channel] = "nil"; return end
    local fields = {}
    for _, key in ipairs(READ_DIAGNOSTIC_FIELDS[channel]) do
        local rendered
        if key == "isOnGCD" and not trace.cooldownEvent then
            rendered = "OUTSIDE_EVENT"
        else
            local value, readable = SafeField(record, key)
            rendered = readable and DiagnosticScalar(value) or "UNKNOWN"
        end
        fields[#fields + 1] = key .. "=" .. rendered
    end
    trace[channel] = table.concat(fields, " ")
end

local function FinishReadDiagnostic(alert, trace, value, spellID, decision, now, wakeAt)
    if not trace then return end
    trace.value = value == nil and "UNKNOWN" or tostring(value)
    trace.spellID, trace.decision, trace.at = spellID, decision or alert.kind, now
    trace.wakeAt = wakeAt
    trace.charges, trace.cooldown = trace.charges or "-", trace.cooldown or "-"
    local signature = string_format("spell=%s value=%s decision=%s charges={%s} cooldown={%s}",
        tostring(spellID), trace.value, trace.decision, trace.charges,
        (trace.cooldown:gsub("isOnGCD=[^ ]+", "isOnGCD=EVENT_ONLY")))
    state.readDiagnostics[alert.storageID] = trace
    if state.readSignatures[alert.storageID] ~= signature then
        state.readSignatures[alert.storageID] = signature
        DiagLog("read", "%s event=%s payload={%s} spell=%s value=%s decision=%s charges={%s} cooldown={%s} timing={total=%s remaining=%s wakeAt=%s}",
            alert.key, trace.event, trace.eventPayload, tostring(spellID), trace.value, trace.decision,
            trace.charges, trace.cooldown, tostring(trace.cooldownTotal), tostring(trace.cooldownRemaining), tostring(wakeAt))
    end
end

function NTA:_GetReadDiagnosticsForTests()
    return Copy(state.readDiagnostics)
end

local function SafeSpellKnown(spellID)
    if not C_SpellBook or type(C_SpellBook.IsSpellInSpellBook) ~= "function"
        or not Enum or not Enum.SpellBookSpellBank then return nil end
    local bank = Enum.SpellBookSpellBank.Player
    if IsSecret(bank) or bank == nil then return nil end
    local ok, known = pcall(C_SpellBook.IsSpellInSpellBook, spellID, bank, false)
    if not ok then return nil end
    return PlainBoolean(known)
end

local function ResolveAlertSpellID(alert)
    -- Only Forever\ForeverTank.lua sets resolveSpell; retail alerts never carry it.
    if alert.resolveSpell then return alert.resolveSpell(alert) end
    if not alert.spellVariants then
        local known = SafeSpellKnown(alert.spellID)
        return known == true and alert.spellID or nil, known
    end

    if alert.overrideBaseSpellID and C_Spell and type(C_Spell.GetOverrideSpell) == "function" then
        local ok, value = pcall(C_Spell.GetOverrideSpell, alert.overrideBaseSpellID)
        if not ok or IsSecret(value) then return nil, nil end
        local spellID = PlainNumber(value)
        if not spellID or not alert.variantBySpellID[spellID] then return nil, nil end
        local known = SafeSpellKnown(spellID)
        if known == true then return spellID, true end
        return nil, known
    end

    local active, unknown = nil, false
    for _, variant in ipairs(alert.spellVariants) do
        local known = SafeSpellKnown(variant.spellID)
        if known == true then
            if active then return nil, nil end
            active = variant.spellID
        elseif known == nil then
            unknown = true
        end
    end
    if unknown then return nil, nil end
    if active then return active, true end
    return nil, false
end

local pendingSpellLoads = {}

local function RequestSpellNameLoad(spellID)
    spellID = PlainNumber(spellID)
    if not spellID or pendingSpellLoads[spellID] then return end
    pendingSpellLoads[spellID] = true
    if C_Spell and type(C_Spell.RequestLoadSpellData) == "function" then
        pcall(C_Spell.RequestLoadSpellData, spellID)
    end
end

local function SafeSpellName(spellID)
    if not C_Spell or type(C_Spell.GetSpellInfo) ~= "function" then return nil end
    local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
    if not ok or IsSecret(info) then
        RequestSpellNameLoad(spellID)
        return nil
    end
    local name, known = SafeField(info, "name")
    local plain = known and PlainString(name) or nil
    if plain and plain ~= "" then
        pendingSpellLoads[spellID] = nil
        return plain
    end
    RequestSpellNameLoad(spellID)
    return nil
end

local function CallDurationMethod(value, method)
    local fn, known = SafeField(value, method)
    if not known or type(fn) ~= "function" then return nil end
    local ok, result = pcall(fn, value)
    return ok and PlainNumber(result) or nil
end

local function ReadDurationValue(value)
    local direct = PlainNumber(value)
    if direct then
        if direct < 0 then return nil, true end
        return { total = direct }
    end
    if IsSecret(value) then return nil end
    local kind = type(value)
    if kind ~= "table" and kind ~= "userdata" then return nil end

    local total = CallDurationMethod(value, "GetTotalDuration")
    local remaining = CallDurationMethod(value, "GetRemainingDuration")
    if (total and total < 0) or (remaining and remaining < 0) then return nil, true end
    if not total then
        local startTime = CallDurationMethod(value, "GetStartTime")
        local endTime = CallDurationMethod(value, "GetEndTime")
        if startTime and endTime and endTime >= startTime then total = endTime - startTime end
    end
    if not total and not remaining then return nil end
    return { total = total, remaining = remaining }
end

local function ReadRawCooldown(spellID, cooldownEvent)
    if not C_Spell or type(C_Spell.GetSpellCooldown) ~= "function" then return nil, "cooldown-api-missing" end
    local ok, info = pcall(C_Spell.GetSpellCooldown, spellID)
    CaptureReadRecord(spellID, "cooldown", ok, info)
    if not ok or IsSecret(info) or info == nil then return nil, "cooldown-record-unknown" end

    local enabledValue, enabledKnown = SafeField(info, "isEnabled")
    if not enabledKnown then return nil, "cooldown-enabled-unknown" end
    local enabled = PlainBoolean(enabledValue)
    if enabled == nil then return nil, "cooldown-enabled-unknown" end
    if not enabled then return { ready = false, disabled = true }, "cooldown-disabled" end

    -- isOnGCD is documented only in SPELL_UPDATE_COOLDOWN callback context.
    local onGCD
    if cooldownEvent then
        local gcdValue, gcdKnown = SafeField(info, "isOnGCD")
        if gcdKnown then onGCD = PlainBoolean(gcdValue) end
        if onGCD == true then return { gcd = true }, "cooldown-gcd" end
    end

    -- Contradictory readable timing is malformed even with an inactive flag.
    -- Protected timing is different: the independent inactive proof still works.
    local durationValue, durationKnown = SafeField(info, "duration")
    local duration, invalidDuration
    if durationKnown then duration, invalidDuration = ReadDurationValue(durationValue) end
    if invalidDuration then return nil, "cooldown-duration-invalid" end

    -- Patch 12.1 exposes isActive as NeverSecret. A definite false proves the
    -- spell has no active cooldown even when the timing fields are protected.
    local activeValue, activeKnown = SafeField(info, "isActive")
    if not activeKnown then return nil, "cooldown-active-unknown" end
    local active
    if activeValue ~= nil then
        active = PlainBoolean(activeValue)
        if active == nil then return nil, "cooldown-active-unknown" end
        if active == false then return { ready = true, remaining = 0, total = 0, start = 0 }, "cooldown-inactive" end
    end

    -- A matching cooldown event can prove the spell is cooling down without
    -- exposing its duration. Keep that definite false so the next ready edge
    -- can rearm its voice. No duration or expiry is invented.
    local function UnknownTiming(decision)
        if active == true and onGCD == false then
            return { ready = false, nonGCD = true }, "cooldown-active"
        end
        return nil, decision
    end

    if not durationKnown then return UnknownTiming("cooldown-duration-unknown") end
    if not duration then return UnknownTiming("cooldown-duration-unknown") end
    local total = duration.total
    if total == 0 then return { ready = true, remaining = 0, total = total, start = 0 }, "cooldown-zero" end

    local now = SafeNow()
    if not now then return UnknownTiming("cooldown-clock-unknown") end
    local remaining = duration.remaining
    local startTime
    if not remaining then
        local startValue, startKnown = SafeField(info, "startTime")
        if not startKnown then return UnknownTiming("cooldown-start-unknown") end
        startTime = PlainNumber(startValue)
        if not startTime or not total then return UnknownTiming("cooldown-start-unknown") end
        -- Blizzard's cooldown broadcaster uses start + duration and transports
        -- modRate separately for presentation. Timing is already in clock seconds.
        remaining = math_max(0, startTime + total - now)
    else
        local startValue, startKnown = SafeField(info, "startTime")
        startTime = startKnown and PlainNumber(startValue) or nil
    end
    return {
        ready = remaining <= 0,
        nonGCD = onGCD == false,
        remaining = remaining,
        total = total,
        start = startTime,
        wakeAt = now + remaining,
    }, "cooldown-timing"
end

local function SameAsGlobalCooldown(raw)
    if not raw or not raw.total or raw.total <= 0 or raw.total > 2 then return false end
    local gcd = ReadRawCooldown(GCD_SPELL_ID)
    if not gcd or gcd.ready or not gcd.total then return false end
    if math_abs(raw.total - gcd.total) > 0.05 then return false end
    if raw.start and gcd.start and math_abs(raw.start - gcd.start) <= 0.05 then return true end
    return false
end

local function ReadAbilityCooldown(alert, spellID, cooldownEvent, retainGCD, externalProvenAt)
    local raw, decision = ReadRawCooldown(spellID, cooldownEvent)
    if not raw then return nil, nil, decision end
    local id = alert.storageID
    local now = SafeNow()
    local function ProvenExpiryAt()
        if retainGCD == false then return nil end
        local expiry = state.provenExpiries[id]
        local stored = expiry and expiry.spellID == spellID and expiry.at or nil
        if stored and externalProvenAt then
            return math_max(stored, externalProvenAt)
        end
        return stored or externalProvenAt
    end
    local function ProvenExpiryElapsed()
        local at = ProvenExpiryAt()
        return at ~= nil and now ~= nil and now >= at
    end
    -- GCD is continuity evidence only, never a new ability-ready observation.
    -- Exception: an independently observed non-GCD cooldown for this exact
    -- spell that has already elapsed proves readiness across chained GCDs.
    local function RetainGCD()
        if retainGCD ~= false and state.resolvedSpellIDs[id] == spellID and state.results[id] == true then
            return true, nil, decision
        end
        if ProvenExpiryElapsed() then
            return true, nil, "cooldown-proven-expiry"
        end
        return nil, nil, decision
    end
    if raw.gcd then return RetainGCD() end
    if diagnosticRead then
        diagnosticRead.cooldownTotal, diagnosticRead.cooldownRemaining = raw.total, raw.remaining
    end
    if raw.disabled then
        state.provenExpiries[id] = nil
        return false, nil, decision
    end
    if raw.total and raw.total > MAX_SELECTED_COOLDOWN + 0.05 then
        state.provenExpiries[id] = nil
        DiagLog("safety", "%s live cooldown %.2f exceeds 60s", alert.storageID, raw.total)
        return nil, raw.wakeAt, "cooldown-over-limit"
    end

    local ready = raw.ready
    if not ready and not raw.nonGCD and raw.total and raw.total <= 2 and alert.baseCooldown > 2 then
        if SameAsGlobalCooldown(raw) then
            decision = "cooldown-gcd-math"
            return RetainGCD()
        elseif ProvenExpiryElapsed() then
            return true, nil, "cooldown-proven-expiry"
        else
            -- A short readable duration can be GCD residue. UNKNOWN avoids a false falling
            -- edge and therefore avoids replay when the GCD ends. Keep an earlier proven
            -- non-GCD expiry wake if one is already pending.
            local wakeAt = raw.wakeAt
            local provenAt = ProvenExpiryAt()
            if provenAt and now and provenAt > now and (not wakeAt or provenAt < wakeAt) then
                wakeAt = provenAt
            end
            return nil, wakeAt, "cooldown-short-unknown"
        end
    end

    if ready then
        state.provenExpiries[id] = nil
    elseif raw.wakeAt then
        state.provenExpiries[id] = { spellID = spellID, at = raw.wakeAt }
    else
        state.provenExpiries[id] = nil
    end
    return ready and true or false, raw.wakeAt, decision
end

local function ChargeInfoActive(info)
    local activeValue, activeKnown = SafeField(info, "isActive")
    if not activeKnown then return nil end
    return PlainBoolean(activeValue)
end

local function ChargeWakeAt(info, durationValue)
    local now = SafeNow()
    if not now or ChargeInfoActive(info) ~= true then return nil end
    local duration = ReadDurationValue(durationValue)
    if not duration then return nil end
    if duration.remaining then
        local wakeAt = now + math_max(0, duration.remaining)
        return wakeAt > now and wakeAt or nil
    end
    if not duration.total or duration.total <= 0 then return nil end
    local startValue, startKnown = SafeField(info, "cooldownStartTime")
    if not startKnown then return nil end
    local startTime = PlainNumber(startValue)
    if not startTime then return nil end
    local wakeAt = startTime + duration.total
    return wakeAt > now and wakeAt or nil
end

local function ReadChargeAbility(alert, spellID, cooldownEvent, reason)
    local id = alert.storageID
    local previousMaximum = state.chargeMaximums[id]
    if reason == "cooldown" and previousMaximum and state.resolvedSpellIDs[id] == spellID then
        -- A cooldown notification has no authority over the independent charge
        -- snapshot. A proven max-one still uses its separately observed cooldown.
        if previousMaximum == 1 then return ReadAbilityCooldown(alert, spellID, cooldownEvent) end
        local wakeAt, now = state.knownWakes[id], SafeNow()
        if not wakeAt or not now or wakeAt > now then
            return state.results[id], wakeAt, nil, true
        end
        -- A separately authorized charge deadline is already due. Consume its
        -- single observation here before this evaluation retires the old callback.
    end
    state.chargeMaximums[id] = nil
    if not C_Spell or type(C_Spell.GetSpellCharges) ~= "function" then
        return nil, nil, "charge-api-missing"
    end
    local ok, info = pcall(C_Spell.GetSpellCharges, spellID)
    CaptureReadRecord(spellID, "charges", ok, info)
    if not ok or IsSecret(info) or info == nil then return nil, nil, "charge-record-unknown" end

    local maxValue, maxKnown = SafeField(info, "maxCharges")
    local maxCharges = maxKnown and PlainNumber(maxValue) or nil
    if not maxCharges or maxCharges < 1 or maxCharges ~= math_floor(maxCharges) then
        return nil, nil, "charge-maximum-unknown"
    end
    local currentValue, currentKnown = SafeField(info, "currentCharges")
    local currentCharges = currentKnown and PlainNumber(currentValue) or nil
    -- Readable malformed numbers contradict the record. Do not confuse them
    -- with genuinely protected counts eligible for the inactive-recharge proof.
    if currentKnown and type(currentValue) == "number" and (not currentCharges
        or currentCharges < 0 or currentCharges > maxCharges or currentCharges ~= math_floor(currentCharges)) then
        return nil, nil, "charge-count-invalid"
    end
    state.chargeMaximums[id] = maxCharges

    -- A one-charge record is not a multi-charge recharge channel. In particular,
    -- isActive=false here does not establish that the actual cooldown is ready.
    if maxCharges == 1 then
        local wakeAt, now = state.knownWakes[id], SafeNow()
        if reason == "charges" and previousMaximum == 1 and state.resolvedSpellIDs[id] == spellID
            and (not wakeAt or (now and wakeAt > now)) then
            -- Revalidate the maximum, but do not reinterpret a cooldown outside
            -- its event context. Its prior observation and timestamp still apply.
            return state.results[id], wakeAt, nil, true
        end
        -- Switching from multi-charge to max-one needs its own cooldown proof.
        return ReadAbilityCooldown(alert, spellID, cooldownEvent, previousMaximum == 1)
    end
    state.provenExpiries[id] = nil

    local durationValue, durationKnown = SafeField(info, "cooldownDuration")
    local wakeAt = durationKnown and ChargeWakeAt(info, durationValue) or nil
    local active = ChargeInfoActive(info)
    local result, decision

    if currentCharges then
        if currentCharges < 0 or currentCharges > maxCharges then return nil, wakeAt, "charge-count-invalid" end
        decision = "charge-count"
        if alert.chargeMode == "cap" then result = currentCharges >= maxCharges
        else result = currentCharges >= 1 end
    elseif alert.chargeMode == "cap" and active ~= nil then
        result = not active
        decision = active and "charge-active" or "charge-inactive"
    elseif alert.chargeMode == "ready" and active == false then
        result = true
        decision = "charge-inactive"
    end

    if result == nil then return nil, wakeAt, "charge-count-unknown" end
    return result, wakeAt, decision
end

-- Only Patch 12.1 NeverSecret power types may drive a branch. Everything else is
-- UNKNOWN, which suppresses. The static allowlist is the contract; the C_Secrets
-- predicates are a runtime second line of defense for restricted states.
local SAFE_POWER_TYPES = { [4] = true, [5] = true, [7] = true, [9] = true, [12] = true, [16] = true, [19] = true }

local function ReadPlayerPower(powerType)
    if not SAFE_POWER_TYPES[powerType] then return nil, nil end
    if type(UnitPower) ~= "function" or type(UnitPowerMax) ~= "function" then return nil, nil end

    if C_Secrets and type(C_Secrets.GetPowerTypeSecrecy) == "function"
        and Enum and Enum.SecrecyLevel and Enum.SecrecyLevel.NeverSecret ~= nil then
        local ok, secrecy = pcall(C_Secrets.GetPowerTypeSecrecy, powerType)
        if not ok or IsSecret(secrecy) or secrecy ~= Enum.SecrecyLevel.NeverSecret then return nil, nil end
    end
    if C_Secrets and type(C_Secrets.ShouldUnitPowerBeSecret) == "function" then
        local ok, secret = pcall(C_Secrets.ShouldUnitPowerBeSecret, "player", powerType)
        if not ok or PlainBoolean(secret) ~= false then return nil, nil end
    end
    if C_Secrets and type(C_Secrets.ShouldUnitPowerMaxBeSecret) == "function" then
        local ok, secret = pcall(C_Secrets.ShouldUnitPowerMaxBeSecret, "player", powerType)
        if not ok or PlainBoolean(secret) ~= false then return nil, nil end
    end

    local okCurrent, current = pcall(UnitPower, "player", powerType)
    local okMaximum, maximum = pcall(UnitPowerMax, "player", powerType)
    if not okCurrent or not okMaximum then return nil, nil end
    return PlainNumber(current), PlainNumber(maximum)
end

local function EvaluatePower(alert)
    local known = SafeSpellKnown(alert.spellID)
    if known == nil then return nil, nil, nil end
    if not known then return false, nil, nil end
    local current, maximum = ReadPlayerPower(alert.powerType)
    if not current or not maximum then return nil, nil, alert.spellID end
    if maximum <= 0 then return false, nil, alert.spellID end
    return current >= maximum, nil, alert.spellID
end

local function EvaluateAbility(alert, cooldownEvent, reason)
    local spellID, known, provenReadyAt = ResolveAlertSpellID(alert)
    if known == nil then return nil, nil, nil, "spell-unknown" end
    if not known then return false, nil, nil, "spell-absent" end
    if diagnosticRead then diagnosticRead.spellID = spellID end
    local value, wakeAt, decision, retained
    if alert.usesCharges then value, wakeAt, decision, retained = ReadChargeAbility(alert, spellID, cooldownEvent, reason)
    else value, wakeAt, decision = ReadAbilityCooldown(alert, spellID, cooldownEvent, nil, provenReadyAt) end
    return value, wakeAt, spellID, decision, retained
end

local function EvaluateLedger(alert)
    local spellID, known = ResolveAlertSpellID(alert)
    if known == nil then return nil, nil, nil end
    if not known then return false, nil, nil end
    local ledger = state.ledger[spellID]
    if not ledger or not ledger.predictedEnd then return nil, nil, spellID end
    local now = SafeNow()
    if not now then return nil, ledger.predictedEnd, spellID end
    if now >= ledger.predictedEnd then return true, nil, spellID end
    return false, ledger.predictedEnd, spellID
end

local function EvaluateAlert(alert, cooldownEvent, reason)
    if alert.kind == "power" then return EvaluatePower(alert) end
    if alert.kind == "ledger" then return EvaluateLedger(alert) end
    return EvaluateAbility(alert, cooldownEvent, reason)
end

-- ============================================================
-- Display and audio
-- ============================================================

local displayFrame, moverFrame
local alertRows = {}
local singleAlertDisplayID
local suspendedUntil
local suspensionGeneration = 0
local function CancelSuspension()
    suspendedUntil = nil
    suspensionGeneration = suspensionGeneration + 1
end
local ResolveAlertY
local FLASH_STYLES = {
    pulse = { from = 1.0, to = 0.15, duration = 0.45 },
    fade = { from = 1.0, to = 0.60, duration = 0.80 },
}

local function ResolveRelativeFrame(db)
    if db.relativeTo and db.relativeTo ~= "UIParent" then
        return _G[db.relativeTo] or UIParent
    end
    return UIParent
end

local function GetClassTheme()
    local classToken
    if type(UnitClass) == "function" then
        local ok, a, b = pcall(UnitClass, "player")
        if ok then classToken = PlainString(b) or PlainString(a) end
    end
    if classToken and C_ClassColor and type(C_ClassColor.GetClassColor) == "function" then
        local ok, color = pcall(C_ClassColor.GetClassColor, classToken)
        if ok and not IsSecret(color) and color then
            local r, kr = SafeField(color, "r")
            local g, kg = SafeField(color, "g")
            local b, kb = SafeField(color, "b")
            r, g, b = kr and PlainNumber(r), kg and PlainNumber(g), kb and PlainNumber(b)
            if r and g and b then return r, g, b end
        end
    end
    return 0, 0.8, 1.0
end

-- The suite frames every on-screen alert in asterisks. It decorates the authored
-- default only -- a player's custom text is shown exactly as typed.
local function Decorate(text)
    if type(text) ~= "string" or text == "" then return text end
    return "* " .. text .. " *"
end

local function AlertDisplaySpellID(alert, spellID)
    spellID = spellID or state.resolvedSpellIDs[alert.storageID]
    if not spellID then spellID = select(1, ResolveAlertSpellID(alert)) end
    return spellID or alert.spellID
end

local function AlertSpellName(module, alert, spellID)
    return SafeSpellName(AlertDisplaySpellID(alert, spellID))
end

-- Alert strings are authored as a template ("%s READY") plus an English fallback
-- ("SHIELD SLAM READY"). The template is what gets localized; the live localized
-- spell name is substituted into it. Only when that name is unreadable -- or the
-- client is already English -- does the authored fallback stand in, and then the
-- English template goes with it so the two halves cannot disagree. This is the
-- same contract the sibling addons use, so a translator sees one template per
-- phrasing instead of one string per spell.
function NTA._UpperUTF8(s)
    if type(s) ~= "string" or s == "" then return s end
    local sbyte, schar, ssub = string.byte, string.char, string.sub
    local out = {}
    local i, len = 1, #s
    while i <= len do
        local b1 = sbyte(s, i)
        if b1 == 0x7C and i < len then
            -- Preserve WoW escape sequences (|cAARRGGBB, |r, ||) intact.
            local b2 = sbyte(s, i + 1)
            if b2 == 0x63 and i + 9 <= len and ssub(s, i + 2, i + 9):match("^[0-9a-fA-F]+$") then
                out[#out + 1] = ssub(s, i, i + 9)
                i = i + 10
            elseif b2 == 0x72 or b2 == 0x7C then
                out[#out + 1] = ssub(s, i, i + 1)
                i = i + 2
            else
                out[#out + 1] = "|"
                i = i + 1
            end
        elseif b1 >= 0x61 and b1 <= 0x7A then
            out[#out + 1] = schar(b1 - 32)
            i = i + 1
        elseif b1 == 0xC3 and i < len then
            local b2 = sbyte(s, i + 1)
            if (b2 >= 0xA0 and b2 <= 0xB6) or (b2 >= 0xB8 and b2 <= 0xBE) then
                out[#out + 1] = schar(0xC3, b2 - 0x20)
            elseif b2 == 0x9F then
                out[#out + 1] = "SS"
            elseif b2 == 0xBF then
                out[#out + 1] = schar(0xC5, 0xB8)
            else
                out[#out + 1] = ssub(s, i, i + 1)
            end
            i = i + 2
        elseif b1 == 0xD0 and i < len then
            local b2 = sbyte(s, i + 1)
            if b2 >= 0xB0 and b2 <= 0xBF then
                out[#out + 1] = schar(0xD0, b2 - 0x20)
            else
                out[#out + 1] = ssub(s, i, i + 1)
            end
            i = i + 2
        elseif b1 == 0xD1 and i < len then
            local b2 = sbyte(s, i + 1)
            if b2 >= 0x80 and b2 <= 0x8F then
                out[#out + 1] = schar(0xD0, b2 + 0x20)
            elseif b2 == 0x91 then
                out[#out + 1] = schar(0xD0, 0x81)
            else
                out[#out + 1] = ssub(s, i, i + 1)
            end
            i = i + 2
        elseif b1 >= 0xC2 and b1 <= 0xDF and i < len then
            out[#out + 1] = ssub(s, i, i + 1)
            i = i + 2
        elseif b1 >= 0xE0 and b1 <= 0xEF and i + 2 <= len then
            out[#out + 1] = ssub(s, i, i + 2)
            i = i + 3
        elseif b1 >= 0xF0 and b1 <= 0xF4 and i + 3 <= len then
            out[#out + 1] = ssub(s, i, i + 3)
            i = i + 4
        else
            out[#out + 1] = ssub(s, i, i)
            i = i + 1
        end
    end
    return table.concat(out)
end

local function GetAlertString(module, alert, field, spellID)
    local template = alert[field]
    if type(template) ~= "string" or template == "" then return nil end
    if not template:find("%s", 1, true) then return L[template] end

    local displayID = AlertDisplaySpellID(alert, spellID)
    local name = SafeSpellName(displayID)
    local failed = name == nil
    local value = failed and L:GetDefaultString(template) or L[template]
    local english = failed or L:GetLocale() == "enUS"
    -- The authored English name follows the resolved variant, as the voice cue does.
    local variant = alert.variantBySpellID and alert.variantBySpellID[displayID]
    local source = variant and variant.spellFallback and variant or alert
    if field == "label" then
        if english then name = source.spellFallback end
    elseif english then
        name = source.textSpellFallback or source.spellFallback
    else
        name = NTA._UpperUTF8(name)
    end
    if type(name) ~= "string" or name == "" then return nil end
    local ok, rendered = pcall(string_format, value, name)
    return ok and rendered or name
end

local function GetAlertLabel(module, alert, spellID)
    return GetAlertString(module, alert, "label", spellID)
        or AlertSpellName(module, alert, spellID)
        or alert.spellFallback or alert.key
end

-- What an alert renders when the player has not overridden its text. The options
-- panel needs this same string to tell "untouched" from "customised", so both go
-- through here rather than each rebuilding it and drifting apart.
local function GetAlertDefaultText(module, alert, spellID)
    return Decorate(GetAlertString(module, alert, "text", spellID)
        or GetAlertLabel(module, alert, spellID))
end

local function GetAlertText(module, alert, spellID)
    local cfg = NTA:GetAlertConfig(module, alert)
    if type(cfg.text) == "string" and cfg.text ~= "" then return cfg.text end
    return GetAlertDefaultText(module, alert, spellID)
end

local function AlertOwnsSound(alert, name)
    if alert.sound == name then return true end
    for _, variant in ipairs(alert.spellVariants or {}) do
        if variant.sound == name then return true end
    end
    return false
end

local function DefaultAlertSound(alert, spellID)
    local variant = alert.variantBySpellID and alert.variantBySpellID[spellID]
    return variant and variant.sound or alert.sound
end

-- A saved sound whose SharedMedia provider has not registered it plays the
-- alert's own cue. The saved name is kept.
local function AlertPlaybackSound(alert, selected, spellID)
    if not selected or selected == alert.sound or not IsSoundAvailable(selected) then
        return DefaultAlertSound(alert, spellID)
    end
    return selected
end

local function SoundDisplayName(name)
    name = PlainString(name)
    if not name then return L["None"] end
    for _, module in ipairs(NTA.specList) do
        for _, alert in ipairs(module.alerts) do
            if alert.sound == name then
                local className = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[module.class]
                return (className or L[module.className or module.class]) .. ": " .. GetAlertLabel(module, alert)
            end
            for _, variant in ipairs(alert.spellVariants or {}) do
                if variant.sound == name then
                    local className = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[module.class]
                    return (className or L[module.className or module.class]) .. ": "
                        .. (SafeSpellName(variant.spellID) or variant.spellFallback
                            or alert.spellFallback or alert.key)
                end
            end
        end
    end
    return L[name]
end

local function IsTTSSound(name)
    return type(name) == "string" and name:find(":", 1, true) ~= nil
end

local VOICE_START_INTERVAL = 2.0
local VOICE_COOLDOWN_SECONDS = 4.0
local VOICE_CUE_DURATION_GUESS = 3.0

-- Generated per-locale lengths include bundled effects. Unknown custom audio has
-- bounded conservative ownership only: its true end is not known or truncated.
local function VoiceCueDuration(path)
    -- Basename matches outside this addon are not measured catalog assets.
    if type(path) ~= "string" or (path:sub(1, #NTA_MEDIA) ~= NTA_MEDIA
        and path:sub(1, #NTA_FOREVER_MEDIA) ~= NTA_FOREVER_MEDIA) then
        return VOICE_CUE_DURATION_GUESS
    end
    local durations = ns.VoiceDurations
    if type(durations) ~= "table" or type(path) ~= "string" then return VOICE_CUE_DURATION_GUESS end
    local file = path:match("([^\\/]+)$")
    if not file then return VOICE_CUE_DURATION_GUESS end
    local locale = (L and L.GetLocale and L:GetLocale()) or "enUS"
    local scoped = durations[locale]
    local seconds = type(scoped) == "table" and scoped[file] or nil
    if type(seconds) ~= "number" then
        scoped = durations["enUS"]
        seconds = type(scoped) == "table" and scoped[file] or nil
    end
    if type(seconds) ~= "number" or seconds <= 0 then return VOICE_CUE_DURATION_GUESS end
    return seconds
end

local voice = {
    active = false,
    handle = nil,
    priority = 0,
    rank = nil,
    expectedEnd = 0,
    lastEnd = 0,
    lastStart = nil,
    combatStart = 0,
    combatStartUsed = false,
    perAlertLast = {},
}

local function VoiceTick(now)
    if voice.active and now >= voice.expectedEnd then
        voice.lastEnd = voice.expectedEnd
        voice.active = false
        voice.handle = nil
        voice.priority = 0
        voice.rank = nil
    end
end

local function VoiceStopCurrent(now)
    if not voice.active then return true end
    if not voice.handle or type(StopSound) ~= "function" then return false end
    local ok, stopped = pcall(StopSound, voice.handle)
    -- Native normal nil is compatible; explicit rejection or opaque status is
    -- not proof of a stop. Keep the bounded tail/handle until its known end.
    if not ok or IsSecret(stopped) or (stopped ~= nil and stopped ~= true) then return false end
    voice.lastEnd = now
    voice.active = false
    voice.handle = nil
    voice.priority = 0
    voice.rank = nil
    return true
end

local function VoiceStart(path, name, priority, rank, now, markCombatWindow)
    local ok, played, handle = pcall(PlaySoundFile, path, NTA.db.soundChannel or "Master")
    local willPlay = ok and PlainBoolean(played) or nil
    if willPlay ~= true then return false end
    voice.active = true
    voice.handle = PlainNumber(handle)
    voice.priority = priority or NTA.VOICE_PRIO_NORMAL
    voice.rank = rank
    voice.expectedEnd = now + VoiceCueDuration(path)
    voice.perAlertLast[name] = now
    voice.lastStart = now
    if markCombatWindow then voice.combatStartUsed = true end
    return true
end

local function VoiceTryPlay(path, name, priority, rank, force, now)
    VoiceTick(now)
    -- Rank, priority, display mode and generic effect naming grant no bypass.
    local last = voice.perAlertLast[name]
    local deadline = math_max(voice.lastStart and voice.lastStart + VOICE_START_INTERVAL or 0,
        voice.active and voice.expectedEnd or 0, last and last + VOICE_COOLDOWN_SECONDS or 0)
    if now < deadline then return false, deadline end
    return VoiceStart(path, name, priority, rank, now, false)
end

-- One logically cancellable known-deadline wake; never a queue of filenames.
local audioWakeAt
local audioGeneration = 0
local function CancelAudioWake()
    audioWakeAt = nil
    audioGeneration = audioGeneration + 1
end
local function ScheduleAudioWake(deadline)
    if not deadline then CancelAudioWake(); return end
    if audioWakeAt == deadline then return end
    CancelAudioWake()
    local now = SafeNow()
    if not now or deadline <= now or not C_Timer or type(C_Timer.After) ~= "function" then return end
    audioWakeAt = deadline
    local generation = audioGeneration
    local ok = SafeCall("audio:schedule", C_Timer.After, deadline - now, function()
        if generation ~= audioGeneration then return end
        audioWakeAt = nil
        SafeCall("audio:deadline", NTA.EvaluateCurrentSpec, NTA, "audio-deadline")
    end)
    if not ok then CancelAudioWake() end
end

function NTA:GetVoiceSnapshot()
    return Copy(voice)
end

function NTA:_ResetVoiceForTests()
    CancelAudioWake()
    if voice.active and voice.handle and type(StopSound) == "function" then pcall(StopSound, voice.handle) end
    voice.active = false
    voice.handle = nil
    voice.priority = 0
    voice.rank = nil
    voice.expectedEnd = 0
    voice.lastEnd = 0
    voice.lastStart = nil
    voice.combatStart = 0
    voice.combatStartUsed = false
    Wipe(voice.perAlertLast)
end

local function TryPlaySound(name, priority, force, rank, semanticKey)
    if not name or name == "" or name == "None" or name == "Mute" then return false end
    if not NTA.db then return false end
    local path = GetSoundPath(name)
    if not path or type(PlaySoundFile) ~= "function" then return false end

    local now = SafeNow()
    if not now then return false end
    if IsTTSSound(name) then
        if NTA.db.voiceEnabled == false then return false end
        if NTA.suppressCueUntil and now < NTA.suppressCueUntil then return false, NTA.suppressCueUntil end
        if not rank and now - state.activationTime < 1.5 then return false, state.activationTime + 1.5 end
    end
    return VoiceTryPlay(path, semanticKey or name, priority, rank, force, now)
end

function NTA:PreviewSound(name, priority)
    if not name or name == "" or name == "None" or name == "Mute" then return false end
    local path = GetSoundPath(name)
    if not path or type(PlaySoundFile) ~= "function" or not self.db then return false end
    local ok, played = pcall(PlaySoundFile, path, self.db.soundChannel or "Master")
    return ok and PlainBoolean(played) == true
end

local function ApplyFlash()
    if not displayFrame then return end
    local db = NTA.db or CORE_DEFAULTS
    -- Rows inherit one running pulse, including alerts that become ready later.
    local frame = displayFrame
    if not frame.animGroup then
        local group = frame:CreateAnimationGroup()
        group:SetLooping("REPEAT")
        frame.animGroup = group
        frame.fadeOut = group:CreateAnimation("Alpha")
        frame.fadeOut:SetOrder(1)
        frame.fadeIn = group:CreateAnimation("Alpha")
        frame.fadeIn:SetOrder(2)
    end
    local shown = false
    for _, row in pairs(alertRows) do
        if row:IsShown() then shown = true; break end
    end
    if shown and db.flash ~= false then
        local style = FLASH_STYLES[db.flashStyle] or FLASH_STYLES.pulse
        if frame.flashStyle ~= style then
            if frame.animGroup:IsPlaying() then frame.animGroup:Stop() end
            frame.fadeOut:SetFromAlpha(style.from); frame.fadeOut:SetToAlpha(style.to); frame.fadeOut:SetDuration(style.duration)
            frame.fadeIn:SetFromAlpha(style.to); frame.fadeIn:SetToAlpha(style.from); frame.fadeIn:SetDuration(style.duration)
            frame.flashStyle = style
        end
        if not frame.animGroup:IsPlaying() then frame.animGroup:Play() end
    else
        if frame.animGroup:IsPlaying() then frame.animGroup:Stop() end
        frame:SetAlpha(1)
    end
end

local function GetOrCreateRow(module, alert)
    local id = alert.storageID
    if alertRows[id] then return alertRows[id] end
    local row = CreateFrame("Frame", nil, displayFrame)
    row:SetSize(520, 34)
    row.storageID = id
    row.module = module
    row.alert = alert
    row.textFS = row:CreateFontString(nil, "OVERLAY")
    row.textFS:SetPoint("CENTER")
    row.textFS:SetJustifyH("CENTER")
    row.textFS:SetShadowOffset(2, -2)
    row.textFS:SetWordWrap(false)
    row:Hide()
    alertRows[id] = row
    return row
end

function NTA:CreateDisplayFrame()
    if displayFrame then return displayFrame end
    local frame = CreateFrame("Frame", "NemTankAlertsFrame", UIParent,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    frame:SetSize(900, 160)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(false)
    displayFrame = frame
    self.display = frame

    local mover = CreateFrame("Frame", "NemTankAlertsMoverFrame", frame,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    mover:SetIgnoreParentAlpha(true)
    mover:SetAllPoints(frame)
    mover:SetFrameStrata("DIALOG")
    mover:SetClampedToScreen(true)
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    if mover.SetBackdrop then
        mover:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
        })
        mover:SetBackdropColor(0.05, 0.05, 0.05, 0.65)
        local r, g, b = GetClassTheme()
        mover:SetBackdropBorderColor(r, g, b, 0.9)
    end
    local text = mover:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetPoint("CENTER")
    text:SetText(L["Alert frame unlocked. Drag to reposition."])
    mover:SetScript("OnDragStart", function() frame:StartMoving() end)
    mover:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        local point, relativeTo, relativePoint, x, y = frame:GetPoint()
        local snapped = false
        if point == "CENTER" and (not relativePoint or relativePoint == "CENTER")
            and type(x) == "number" and math.abs(x) <= 3 then
            x = 0
            y = math_floor((y or 0) + 0.5)
            snapped = true
        elseif frame.GetCenter and UIParent and UIParent.GetCenter then
            local fx, fy = frame:GetCenter()
            local ux, uy = UIParent:GetCenter()
            if type(fx) == "number" and type(fy) == "number"
                and type(ux) == "number" and type(uy) == "number"
                and ux > 0 and uy > 0 then
                local dx = fx - ux
                local dy = fy - uy
                if math.abs(dx) <= 3 then
                    point, relativeTo, relativePoint = "CENTER", UIParent, "CENTER"
                    x, y = 0, math_floor(dy + 0.5)
                    snapped = true
                end
            end
        end
        if NTA.db then
            NTA.db.point = point or "CENTER"
            NTA.db.relativeTo = (relativeTo and relativeTo ~= UIParent) and relativeTo:GetName() or "UIParent"
            NTA.db.relativePoint = relativePoint or "CENTER"
            NTA.db.x = math_floor((x or 0) + 0.5)
            NTA.db.y = math_floor((y or 0) + 0.5)
            if snapped then
                frame:ClearAllPoints()
                frame:SetPoint(NTA.db.point, UIParent, NTA.db.relativePoint, NTA.db.x, NTA.db.y)
            end
        end
        if NTA.RefreshPreview then NTA.RefreshPreview() end
    end)
    mover:Hide()
    mover.text = text
    moverFrame = mover
    self:ApplyDisplaySettings()
    return frame
end

function NTA:ApplyDisplaySettings()
    if not displayFrame then return end
    local db = self.db or CORE_DEFAULTS
    displayFrame:ClearAllPoints()
    displayFrame:SetPoint(db.point or "CENTER", ResolveRelativeFrame(db), db.relativePoint or "CENTER",
        Clamp(db.x, -10000, 10000, 0), Clamp(db.y, -10000, 10000, 180))
    local fontPath = ResolveFontPath(db.fontName)
    local fontSize = math_floor(Clamp(db.fontSize, 1, 100, 25) + 0.5)
    local outline = db.fontOutline or "OUTLINE"
    local scale = fontSize / 25
    if moverFrame then
        if moverFrame.text then moverFrame.text:SetText(L["Alert frame unlocked. Drag to reposition."]) end
        if moverFrame.SetBackdropBorderColor then
            local r, g, b = GetClassTheme()
            moverFrame:SetBackdropBorderColor(r, g, b, 0.9)
        end
    end
    for _, row in pairs(alertRows) do
        UI.ApplyFont(row.textFS, fontPath, fontSize, outline)
        row:ClearAllPoints()
        row:SetPoint("CENTER", displayFrame, "CENTER", 0, ResolveAlertY(row.module, row.alert) * scale)
    end
    ApplyFlash()
end

function NTA:ClearActiveAlerts()
    CancelAudioWake()
    for _, row in pairs(alertRows) do
        row:Hide()
    end
    ApplyFlash()
    state.results = {}
    Wipe(state.chargeMaximums)
    Wipe(state.resolvedSpellIDs)
    Wipe(state.provenExpiries)
    singleAlertDisplayID = nil
    CancelSuspension()
end

-- Every alert owns a fixed rung on the 25px ladder so a given alert always
-- appears in the same place, whatever else is on screen. Single-alert mode
-- collapses the ladder to Tank's Y = 50 lane and shows only the highest-ranked alert.
ResolveAlertY = function(module, alert)
    local db = NTA.db
    if not db then return alert.yOffset or 0 end
    if db.singleAlertMode then return 50 end
    local saved = db.alertOffsets and PlainNumber(db.alertOffsets[alert.key])
    return saved or alert.yOffset or 0
end
NTA.ResolveAlertY = ResolveAlertY

local function SuspendOwner(now, deadline)
    if not now then return false end
    if not suspendedUntil then
        deadline = deadline or now + 2.0
        if deadline <= now then return false end
        suspendedUntil = deadline
        suspensionGeneration = suspensionGeneration + 1
        local generation = suspensionGeneration
        if C_Timer and type(C_Timer.After) == "function" then
            SafeCall("owner:schedule", C_Timer.After, deadline - now, function()
                if generation ~= suspensionGeneration then return end
                SafeCall("owner:expiry", NTA.EvaluateCurrentSpec, NTA, "presentation-expiry")
            end)
        end
    end
    return now < suspendedUntil
end

local function RenderResults(module, results)
    local active = {}
    for _, result in ipairs(results) do
        if result.value == true then active[#active + 1] = result end
    end
    table_sort(active, function(a, b)
        local ap, bp = a.alert.priority or 2, b.alert.priority or 2
        if ap ~= bp then return ap > bp end
        return a.order < b.order
    end)

    local db = NTA.db or CORE_DEFAULTS
    local winner, winnerRank
    if db.singleAlertMode then
        local incumbent = singleAlertDisplayID
        local held
        for _, result in ipairs(active) do
            local rank = result.alert.rank or (1000 + result.order)
            if not winnerRank or rank < winnerRank then winner, winnerRank = result, rank end
            if result.alert.storageID == incumbent then held = result end
        end
        local uncertain = false
        for _, result in ipairs(results) do
            if result.alert.storageID == incumbent and result.value == nil then uncertain = true end
        end
        local now = SafeNow()
        if held then
            CancelSuspension()
            winner = held
            winnerRank = held.alert.rank or (1000 + held.order)
        elseif incumbent and uncertain and now then
            if SuspendOwner(now) then
                winner, winnerRank = nil, nil
            else
                CancelSuspension()
                singleAlertDisplayID = nil
            end
        else
            CancelSuspension()
            singleAlertDisplayID = nil
        end
        active = winner and { winner } or {}
        if winner then singleAlertDisplayID = winner.alert.storageID end
    else
        singleAlertDisplayID = nil
        CancelSuspension()
    end

    local shown = {}
    for _, result in ipairs(active) do shown[result.alert.storageID] = true end
    for id, row in pairs(alertRows) do
        if not shown[id] then
            row:Hide()
        end
    end

    local fontPath = ResolveFontPath(db.fontName)
    local fontSize = math_floor(Clamp(db.fontSize, 1, 100, 25) + 0.5)
    local scale = fontSize / 25
    for _, result in ipairs(active) do
        local alert = result.alert
        local cfg = NTA:GetAlertConfig(module, alert)
        local row = GetOrCreateRow(module, alert)
        row:ClearAllPoints()
        row:SetPoint("CENTER", displayFrame, "CENTER", 0, ResolveAlertY(module, alert) * scale)
        UI.ApplyFont(row.textFS, fontPath, fontSize, db.fontOutline or "OUTLINE")
        row.textFS:SetText(GetAlertText(module, alert, result.spellID))
        local color = cfg.color or alert.defaultColor or { r = 1, g = 1, b = 1 }
        row.textFS:SetTextColor(Clamp(color.r, 0, 1, 1), Clamp(color.g, 0, 1, 1), Clamp(color.b, 0, 1, 1))
        row:Show()
    end
    ApplyFlash()
    return winner, winnerRank
end

local function TestResults(module)
    local results = {}
    if module then
        for order, alert in ipairs(module.alerts) do
            local cfg = NTA:GetAlertConfig(module, alert)
            if cfg.enabled ~= false then
                results[#results + 1] = { alert = alert, value = true, order = order }
            end
        end
    end
    return results
end

-- ============================================================
-- Evaluation, ledger, and one-shot wakes
-- ============================================================

local function CancelWake()
    state.wakeGeneration = state.wakeGeneration + 1
    state.scheduledWakeAt = nil
    Wipe(state.knownWakes)
end

local function StopRuntimePresentation(stopTestMode)
    if stopTestMode then NTA.testMode = false end
    VoiceStopCurrent(SafeNow() or 0)
    NTA:ClearActiveAlerts()
    CancelWake()
    Wipe(state.ledger)
end

local function ScheduleWakeAt(wakeAt)
    wakeAt = PlainNumber(wakeAt)
    local now = SafeNow()
    if not wakeAt or not now or wakeAt <= now or not C_Timer or type(C_Timer.After) ~= "function" then
        CancelWake()
        return
    end
    if state.scheduledWakeAt and math_abs(state.scheduledWakeAt - wakeAt) < 0.04 then return end
    state.wakeGeneration = state.wakeGeneration + 1
    local generation = state.wakeGeneration
    state.scheduledWakeAt = wakeAt
    local delay = math_max(0.01, wakeAt - now + 0.03)
    local ok = SafeCall("wake:schedule", C_Timer.After, delay, function()
        if generation ~= state.wakeGeneration then return end
        state.scheduledWakeAt = nil
        SafeCall("wake:evaluate", NTA.EvaluateCurrentSpec, NTA, "known-expiry")
    end)
    if not ok and generation == state.wakeGeneration then CancelWake() end
end

local function ResetLatches(module, value)
    if not module then return end
    for _, alert in ipairs(module.alerts) do state.latches[alert.storageID] = value end
end

local function EventNumber(value)
    if IsSecret(value) then return nil, false end
    if value == nil then return nil, true end
    local number = PlainNumber(value)
    if not number or number < 0 or number ~= math_floor(number) then return nil, false end
    return number, true
end

local function CooldownEventScope(spellID, baseSpellID, category, recovery)
    local spell, spellKnown = EventNumber(spellID)
    local base, baseKnown = EventNumber(baseSpellID)
    local cat, categoryKnown = EventNumber(category)
    local startRecovery, recoveryKnown = EventNumber(recovery)
    return {
        all = spellKnown and spell == nil,
        spellID = spell, baseSpellID = base, category = cat, recovery = startRecovery,
        known = spellKnown and baseKnown and categoryKnown and recoveryKnown,
    }
end

local function EventMatchesAlert(alert, spellID)
    return spellID ~= nil and (spellID == alert.spellID or spellID == alert.overrideBaseSpellID
        or spellID == state.resolvedSpellIDs[alert.storageID] or NTA.trackedSpellIDs[spellID] == alert)
end

-- Preserve an observation only when this event does not update its channel.
-- A protected event scope is uncertain, never a nil/global cooldown update.
local function SelectAlertObservation(alert, reason, context, now)
    if reason == "opaque-cast" then return false, false end
    if reason == "presentation-expiry" or reason == "audio-deadline" then return false, false end
    if reason == "power" or reason == "runes" then return alert.kind == "power", false end
    if reason == "charges" then return alert.usesCharges == true, false end
    if reason == "own-cast" then return EventMatchesAlert(alert, context), false end
    if reason == "known-expiry" then
        local wakeAt = state.knownWakes[alert.storageID]
        return wakeAt ~= nil and now ~= nil and wakeAt <= now, false
    end
    if reason == "cooldown" then
        if alert.kind ~= "ability" then return false, false end
        if type(context) ~= "table" then return true, context == true end
        if context.all or context.recovery == GLOBAL_RECOVERY_CATEGORY
            or EventMatchesAlert(alert, context.spellID) or EventMatchesAlert(alert, context.baseSpellID) then
            return true, true
        end
        if not context.known or (context.category and context.category ~= 0)
            or (context.recovery and context.recovery ~= 0) then
            -- A shared/unknown category might affect this spell, but does not
            -- establish that its callback-only GCD flag belongs to this update.
            return true, false
        end
        return false, false
    end
    -- Lifecycle, talents, options and explicit refreshes revalidate every row.
    return true, false
end

local function SafeBooleanCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if not ok then return nil end
    return PlainBoolean(value)
end

local function IsContextSuppressed(checkMountTaxi)
    if SafeBooleanCall(_G.UnitHasVehicleUI, "player") == true then return true end
    local actionBar = _G.C_ActionBar
    local overrideFn = (type(actionBar) == "table" and type(actionBar.HasOverrideActionBar) == "function")
        and actionBar.HasOverrideActionBar or rawget(_G, "HasOverrideActionBar")
    if SafeBooleanCall(overrideFn) == true then return true end
    if state.inPetBattle == true then return true end
    local petBattles = rawget(_G, "C_PetBattles")
    if type(petBattles) == "table" and SafeBooleanCall(petBattles.IsInBattle) == true then return true end
    if checkMountTaxi and state.inCombat ~= true then
        if SafeBooleanCall(_G.IsMounted) == true then return true end
        if SafeBooleanCall(_G.UnitOnTaxi, "player") == true then return true end
    end
    return false
end

local function EvaluateCurrentSpec(self, reason, context)
    local started = PerfStart()
    local module = state.activeModule
    diagnosticRead = nil
    local tracing = DiagnosticsActive()
    if not tracing then
        Wipe(state.readDiagnostics)
        Wipe(state.readSignatures)
    end
    -- Explicit previews never displace live combat or survive runtime teardown.
    if self.testMode and (state.inCombat ~= false or state.dead ~= false
        or not self.db or not self.db.enabled or not module) then
        StopRuntimePresentation(true)
    end
    if self.testMode then
        Wipe(state.readDiagnostics)
        Wipe(state.readSignatures)
        RenderResults(module, TestResults(module))
        PerfStop("evaluate:test", started)
        return
    end
    if not self.db or not self.db.enabled or not module or state.dead ~= false then
        StopRuntimePresentation(); PerfStop("evaluate:none", started); return
    end
    local hiddenOutOfCombat = self.db.combatOnly ~= false and state.inCombat ~= true
    if IsContextSuppressed(not hiddenOutOfCombat) then
        state.contextSuppressed = true
        VoiceStopCurrent(SafeNow() or 0)
        self:ClearActiveAlerts()
        CancelWake()
        PerfStop("evaluate:suppressed", started)
        return
    end
    local resumingFromContext = state.contextSuppressed == true
    state.contextSuppressed = false

    local results, earliestWake, rising = {}, nil, {}
    -- Commit episode edges only after evaluation and rendering succeed. A partial
    -- exception is not evidence of a false edge for already announced alerts.
    local nextLatches = Copy(state.latches)
    local now = SafeNow()
    -- Keep event-observed deadlines through unreadable updates. Expiry callbacks
    -- may consume them, but cannot discover deadlines and rearm themselves.
    for order, alert in ipairs(module.alerts) do
        local cfg = self:GetAlertConfig(module, alert)
        local observe, cooldownEvent = SelectAlertObservation(alert, reason, context, now)
        local id = alert.storageID
        local value, wakeAt, spellID = state.results[id], state.knownWakes[id], state.resolvedSpellIDs[id]
        -- An event can arrive between the known deadline and its queued callback.
        -- Consume that due observation before retiring/cancelling its one-shot.
        if reason ~= "presentation-expiry" and reason ~= "audio-deadline"
            and not observe and wakeAt and now and wakeAt <= now then observe = true end
        local decision, retained
        local trace = tracing and observe and {
            event = PlainString(reason) or "unknown-event",
            cooldownEvent = cooldownEvent == true,
            eventPayload = diagnosticEventPayload or "-",
        } or nil
        diagnosticRead = trace
        if cfg.enabled == false then
            value = false
            decision = "disabled"
            observe = true
            spellID, wakeAt = nil, nil
            state.chargeMaximums[id] = nil
            state.provenExpiries[id] = nil
            if alert.kind == "ledger" then state.ledger[alert.spellID] = nil end
        elseif observe then
            value, wakeAt, spellID, decision, retained = EvaluateAlert(alert, cooldownEvent, reason)
        end
        diagnosticRead = nil
        if observe and not retained then
            FinishReadDiagnostic(alert, trace, value, spellID, decision, now, wakeAt)
        end
        local previousSpellID = state.resolvedSpellIDs[id]
        if cfg.enabled == false or (value == false and not spellID)
            or (spellID and previousSpellID and spellID ~= previousSpellID) then
            state.provenExpiries[id] = nil
        end
        if cfg.enabled == false or value == true or (value == false and not spellID)
            or (spellID and previousSpellID and spellID ~= previousSpellID) then
            state.knownWakes[id] = nil
        end
        if observe and reason ~= "known-expiry" and value ~= true and wakeAt and now and wakeAt > now then
            state.knownWakes[id] = wakeAt
        end
        if spellID then state.resolvedSpellIDs[alert.storageID] = spellID
        elseif value == false then state.resolvedSpellIDs[alert.storageID] = nil end

        local previous = state.latches[alert.storageID]
        if value ~= nil then
            if reason == "test-stop" or resumingFromContext then
                nextLatches[alert.storageID] = value
            elseif value and previous ~= true and cfg.soundEnabled ~= false then
                rising[#rising + 1] = { alert = alert, cfg = cfg, order = order, spellID = spellID }
            else
                nextLatches[alert.storageID] = value
            end
        end
        results[#results + 1] = { alert = alert, value = value, order = order, spellID = spellID }
        state.results[alert.storageID] = value
    end

    if hiddenOutOfCombat then
        state.latches = nextLatches
        -- Real source events can establish a falling edge between pulls. They
        -- never grant OOC presentation, speech, or a gameplay discovery timer.
        VoiceStopCurrent(SafeNow() or 0)
        self:ClearActiveAlerts()
        CancelWake()
        PerfStop("evaluate:ooc", started)
        return
    end
    local winner, winnerRank = RenderResults(module, results)
    state.latches = nextLatches
    local single = self.db.singleAlertMode and not self.testMode
    table_sort(rising, function(a, b)
        local ap, bp = a.alert.priority or NTA.VOICE_PRIO_NORMAL, b.alert.priority or NTA.VOICE_PRIO_NORMAL
        if ap ~= bp then return ap > bp end
        return a.order < b.order
    end)
    local audioDeadline
    for _, candidate in ipairs(rising) do
        if not single or (winner and candidate.alert.storageID == winner.alert.storageID) then
            local selected = AlertPlaybackSound(candidate.alert, candidate.cfg.soundName, candidate.spellID)
            local played, deadline = TryPlaySound(selected, candidate.alert.priority, false,
                single and winnerRank or nil, candidate.alert.storageID)
            if played then
                state.latches[candidate.alert.storageID] = true
            elseif deadline and (not audioDeadline or deadline < audioDeadline) then
                audioDeadline = deadline
            end
        end
    end
    ScheduleAudioWake(audioDeadline)
    -- Presentation/audio deadlines cannot consume gameplay expiry authority.
    if reason == "presentation-expiry" or reason == "audio-deadline" then
        PerfStop("evaluate:" .. module.specKey, started)
        return
    end
    for id, wakeAt in pairs(state.knownWakes) do
        if now and wakeAt <= now then
            state.knownWakes[id] = nil
        elseif now and (not earliestWake or wakeAt < earliestWake) then
            earliestWake = wakeAt
        end
    end
    if earliestWake then ScheduleWakeAt(earliestWake) else CancelWake() end
    PerfStop("evaluate:" .. module.specKey, started)
    if diag and type(diag.Debug) == "function" then
        pcall(diag.Debug, diag, "eval", "%s reason=%s wake=%s", module.specKey, tostring(reason), tostring(earliestWake))
    end
end

function NTA:EvaluateCurrentSpec(reason, context)
    local incumbent, deadline = singleAlertDisplayID, suspendedUntil
    local ok = SafeCall("evaluate", EvaluateCurrentSpec, self, reason, context)
    if not ok then
        -- An exception is UNKNOWN, not permission to leave stale advice visible.
        -- Retain successful-announcement latches but retire actionable evidence.
        diagnosticRead = nil
        CancelAudioWake()
        for _, row in pairs(alertRows) do row:Hide() end
        ApplyFlash()
        Wipe(state.results)
        -- Error containment is not death/module teardown. Retain identity and
        -- inert ledger/capacity facts, but never expose stale actionable results.
        singleAlertDisplayID = incumbent
        CancelSuspension()
        if not incumbent or not SuspendOwner(SafeNow(), deadline) then
            singleAlertDisplayID = nil
        end
        CancelWake()
    end
    return ok
end

function NTA:GetAlertStateSnapshot()
    return Copy(state.results)
end

function NTA:GetSchedulerSnapshot(spellID)
    local ledger = PlainNumber(spellID) and state.ledger[spellID] or nil
    return {
        now = SafeNow(),
        generation = state.wakeGeneration,
        scheduledWakeAt = state.scheduledWakeAt,
        ledger = ledger and Copy(ledger) or nil,
    }
end

-- Casts prompt a fresh observation. Only duration-based alerts own a cast ledger.
-- A cast never overrides readable charge refunds or cooldown resets.
local function RecordOwnCast(spellID)
    local alert = NTA.trackedSpellIDs[spellID]
    local module = state.activeModule
    if not alert or not module or alert.specKey ~= module.specKey then return false end
    if alert.kind ~= "ledger" then
        if alert.kind ~= "ability" then return false end
        -- A known consuming cast also ends prior ready/GCD continuity. The
        -- following event read may still prove a real refund/reset immediately.
        state.results[alert.storageID], state.knownWakes[alert.storageID], state.provenExpiries[alert.storageID] = nil, nil, nil
        return true
    end
    if not NTA.db.enabled or state.dead ~= false then return false end
    if NTA:GetAlertConfig(module, alert).enabled == false then
        state.ledger[spellID] = nil
        return false
    end
    local now = SafeNow()
    if not now then return false end
    state.ledger[spellID] = { castAt = now, predictedEnd = now + alert.predictionDuration }
    DiagLog("ledger", "cast spell=%d predicted=%.2f", spellID, now + alert.predictionDuration)
    return true
end

local function ActivateSpecID(specID)
    local module = NTA.specIDMap[specID]
    local old = state.activeModule
    local function transition()
        if old ~= module then
            StopRuntimePresentation()
        end
        state.activeSpecID = specID
        state.activeModule = module
        NTA.activeSpec = specID
        NTA.activeModule = module
        if module and NTA.db then EnsureSpecSettings(NTA.db, module, false) end
        if old ~= module then
            state.contextSuppressed = false
            ResetLatches(old, false)
            ResetLatches(module, false)
            state.activationTime = SafeNow() or 0
        end
        if NTA.panel and NTA.panel.onShow and not state.inCombat then
            SafeCall("options:rebuild", NTA.panel.onShow)
        end
    end
    local ok = SafeCall("activate:" .. tostring(specID), transition)
    if not ok then
        state.activeModule = nil
        NTA.activeModule = nil
        StopRuntimePresentation()
        return
    end
    SafeCall("activate:evaluate", NTA.EvaluateCurrentSpec, NTA, "activate")
end

function NTA:ActivateSpecID(specID)
    specID = PlainNumber(specID)
    if not specID then return false end
    ActivateSpecID(specID)
    return state.activeSpecID == specID and state.activeModule ~= nil
end

local specIDCache, specReadDegraded = nil, false

local function CurrentSpecID(allowCache)
    local getSpec, getInfo
    if C_SpecializationInfo then
        getSpec = C_SpecializationInfo.GetSpecialization
        getInfo = C_SpecializationInfo.GetSpecializationInfo
    end
    getSpec = type(getSpec) == "function" and getSpec or GetSpecialization
    getInfo = type(getInfo) == "function" and getInfo or GetSpecializationInfo
    if type(getSpec) ~= "function" or type(getInfo) ~= "function" then return nil end
    local okIndex, index = pcall(getSpec)
    index = okIndex and PlainNumber(index) or nil
    if not index then return allowCache and specIDCache or nil, true end
    local okInfo, specID = pcall(getInfo, index)
    specID = okInfo and PlainNumber(specID) or nil
    if not specID then return allowCache and specIDCache or nil, true end
    specIDCache = specID
    return specID, false
end

-- An unreadable specialization is a restricted-state artifact, not a spec change.
-- Falling back to the last spec that read cleanly keeps a mid-combat lockdown from
-- silently unloading every alert; the degraded flag makes that visible in /nemd.
function NTA:ActivateCurrentSpec()
    local specID, degraded = CurrentSpecID(true)
    if degraded ~= specReadDegraded then
        specReadDegraded = degraded
        DiagLog("spec", "read degraded=%s cached=%s", tostring(degraded), tostring(specIDCache))
    end
    if specID then ActivateSpecID(specID)
    else
        state.activeSpecID, state.activeModule = nil, nil
        self.activeSpec, self.activeModule = nil, nil
        StopRuntimePresentation()
    end
end

function NTA:IsSpecReadDegraded() return specReadDegraded end

-- ============================================================
-- Options
-- ============================================================

local function SoundNamesForModule(module)
    local names, seen = {}, {}
    for name in pairs(BUNDLED_SOUNDS) do
        local isTankCue = IsTTSSound(name)
        local include = not isTankCue
        if module and isTankCue then
            for _, alert in ipairs(module.alerts) do
                if AlertOwnsSound(alert, name) then include = true; break end
            end
        end
        if include and not seen[name] then seen[name] = true; names[#names + 1] = name end
    end
    table_sort(names, function(a, b)
        local aTTS, bTTS = IsTTSSound(a), IsTTSSound(b)
        if aTTS ~= bTTS then return aTTS end
        local aName = PlainString(SoundDisplayName(a)) or a
        local bName = PlainString(SoundDisplayName(b)) or b
        return string_lower(aName) < string_lower(bName)
    end)
    return names
end

function NTA:RestoreDefaults()
    if not self.db then return end
    local db = self.db
    local locale = db.localeOverride
    for key, value in pairs(CORE_DEFAULTS) do
        if key ~= "localeOverride" and key ~= "specs" and key ~= "alertOffsets" then
            db[key] = Copy(value)
        end
    end
    db.localeOverride = locale or "auto"
    db.specs = type(db.specs) == "table" and db.specs or {}
    db.alertOffsets = type(db.alertOffsets) == "table" and db.alertOffsets or {}
    local module = state.activeModule
    if module then
        local spec = EnsureSpecSettings(db, module, false)
        for _, alert in ipairs(module.alerts) do
            spec.alerts[alert.key] = DefaultAlertConfig(alert)
            db.alertOffsets[alert.key] = nil
        end
    end
    ResetLatches(module, false)
    self:ApplyDisplaySettings()
    self:ClearActiveAlerts()
    self:EvaluateCurrentSpec("restore-defaults")
    if self.panel and self.panel.onShow then self.panel.onShow() end
    Msg(L["Default settings restored."])
end

function NTA:ClearAlertTextOverrides()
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

function NTA:ToggleLockFrame()
    if not moverFrame then return end
    self.frameUnlocked = not self.frameUnlocked
    if self.frameUnlocked then moverFrame:Show(); Msg(L["Alert frame unlocked. Drag to reposition."])
    else moverFrame:Hide(); Msg(L["Alert frame locked."]) end
    if self.panel then self.panel:RefreshButtons() end
    if self.RefreshPreview then self.RefreshPreview() end
end

function NTA:SetFrameUnlocked(unlocked)
    unlocked = unlocked and true or false
    if (self.frameUnlocked == true) ~= unlocked then self:ToggleLockFrame() end
    return self.frameUnlocked == true
end

function NTA:SetEnabled(enabled)
    if not self.db then return false end
    self.db.enabled = enabled and true or false
    if self.db.enabled then
        self:EvaluateCurrentSpec("enabled")
    else
        StopRuntimePresentation(true)
    end
    if self.panel and self.panel.onShow then self.panel.onShow() end
    return self.db.enabled
end

function NTA:CenterFramePosition()
    if not self.db then return end
    self.db.point, self.db.relativePoint, self.db.relativeTo = "CENTER", "CENTER", "UIParent"
    self.db.x, self.db.y = 0, 180
    self:ApplyDisplaySettings()
    if self.RefreshPreview then self.RefreshPreview() end
    Msg(L["Alert position reset to center."])
end

NTA.testMode = false
-- NemDiagnostics v3 moved alert-state discovery into per-addon providers. One row
-- per alert, in the shared shape the sibling addons emit, so /nemd output can be
-- read across the suite without knowing which addon produced it.
local function WriteDiagnosticSnapshot(log)
    local module = state.activeModule
    log:Log("snap", "readTrace=2 spec=%s id=%s degraded=%s testMode=%s enabled=%s combatOnly=%s inCombat=%s", tostring(module and module.specKey or "none"),
        tostring(state.activeSpecID or 0), tostring(NTA:IsSpecReadDegraded()), tostring(NTA.testMode == true),
        tostring(NTA.db and NTA.db.enabled), tostring(NTA.db and NTA.db.combatOnly), tostring(state.inCombat))
    if not module or type(module.alerts) ~= "table" then return end

    local now = SafeNow() or 0
    for _, alert in ipairs(module.alerts) do
        local cfg = NTA:GetAlertConfig(module, alert)
        local row = alertRows[alert.storageID]
        local spellID = state.resolvedSpellIDs[alert.storageID]
        local ledger = spellID and state.ledger[spellID] or nil
        local readyIn = "-"
        if ledger and PlainNumber(ledger.predictedEnd) then
            readyIn = string_format("%.1f", math_max(0, ledger.predictedEnd - now))
        end
        log:Log("snap", "%s shown=%s active=%s enabled=%s spell=%s armed=%s readyIn=%s mode=%s y=%s",
            alert.key,
            tostring(row and row:IsShown() or false),
            tostring(state.results[alert.storageID]),
            tostring(not cfg or cfg.enabled ~= false),
            tostring(spellID or "-"),
            tostring(ledger ~= nil),
            readyIn,
            tostring(alert.chargeMode or alert.kind),
            tostring(ResolveAlertY(module, alert)))
        local trace = state.readDiagnostics[alert.storageID]
        if trace then
            log:Log("read", "%s event=%s age=%s payload={%s} spell=%s value=%s decision=%s charges={%s} cooldown={%s} timing={total=%s remaining=%s wakeAt=%s}",
                alert.key, trace.event, trace.at and string_format("%.2f", math_max(0, now - trace.at)) or "UNKNOWN",
                trace.eventPayload, tostring(trace.spellID), trace.value, trace.decision, trace.charges, trace.cooldown,
                tostring(trace.cooldownTotal), tostring(trace.cooldownRemaining), tostring(trace.wakeAt))
        end
    end
end

function NTA:ToggleTestMode()
    local module = state.activeModule
    if self.testMode then
        self.testMode = false
        -- Prime readable gameplay edges on exit without treating the end of the
        -- preview as a cast. Briefly suppress TTS while unknown state settles.
        self.suppressCueUntil = (SafeNow() or 0) + 1.0
        self:ClearActiveAlerts()
        self:EvaluateCurrentSpec("test-stop")
        Msg(L["Test mode stopped."])
    elseif state.inCombat ~= false then
        Msg(L["Test mode is unavailable during combat."])
    elseif not self.db or not self.db.enabled or state.dead ~= false then
        return
    elseif module then
        local results = TestResults(module)
        if #results == 0 then
            Msg(L["Every alert for this specialization is switched off."])
            if self.panel then self.panel:RefreshButtons() end
            return
        end
        VoiceStopCurrent(SafeNow() or 0)
        CancelWake()
        self:ClearActiveAlerts()
        self.testMode = true
        RenderResults(module, results)
        Msg(L["Test mode active."])
    else
        Msg(L["No supported Tank spec active."])
    end
    if self.panel then self.panel:RefreshButtons() end
end

function NTA:BuildOptionsPanel()
    if self.panel or not UI then return self.panel end
    local PAL = UI.PALETTE
    local panel = UI:CreatePanel({
        floating        = true,
        width           = 880,
        height          = 600,
        frameName       = "NemTankAlertsOptionsPanel",
        name            = "Nem: Tank Alerts",
        title           = "Nem: Tank Alerts",
        version         = "v" .. NTA_VERSION,
        slashHint       = "/nta",
        logo            = NTA_MEDIA .. "logo",
        emblemFrame     = NTA_MEDIA .. "emblem-frame",
        emblemMark      = NTA_MEDIA .. "emblem-mark",
        description     = L["Tank active mitigation, resource-cap, charge-cap, and short rotational cooldown alerts. Type /nta to open options."],
        stubDescription = L["Opens in a movable dark-slate window so Blizzard's Settings menu never covers your combat HUD while positioning or testing alerts."],
        openButtonText  = L["Open Configuration"],
        slashCommands   = {
            { "/nta",        L["Open options"] },
            { "/nta test",   L["Toggle test mode"] },
            { "/nta toggle", L["Toggle on/off"] },
            { "/nta reset",  L["Reset current profile settings"] },
        },
        theme           = GetClassTheme,
        uiFont          = ResolveUIFont,
    })
    self.panel = panel
    self.uiPanel = panel
    self.optionsPanel = panel.root
    panel:Register()
    self.optionsCategoryID = panel.categoryID

    -- ============================================================
    -- Collapsible Live HUD Preview (Tactical Calibration Stage)
    -- ============================================================
    local preview = panel:CreateHudPreview({
        height               = 96,
        collapseText         = L["Collapse"],
        expandText           = L["Expand"],
        steadyText           = L["Steady Inspect"],
        resumeText           = L["Resume Pulse"],
        defaultCollapsedTabs = { [3] = true, [4] = true },
    })

    local outlines = {
        { text = L["None"],          value = "" },
        { text = L["Outline"],       value = "OUTLINE" },
        { text = L["Thick Outline"], value = "THICKOUTLINE" },
    }
    local function OutlineText()
        local v = NTA.db.fontOutline or "OUTLINE"
        for _, item in ipairs(outlines) do if item.value == v then return item.text end end
        return L["Outline"]
    end

    local styles = {
        { text = L["Intense Pulse"], value = "pulse" },
        { text = L["Subtle Fade"],   value = "fade" },
        { text = L["Static"],        value = "static" },
    }
    local function FlashValue()
        return NTA.db.flash == false and "static" or (NTA.db.flashStyle or "pulse")
    end
    local function FlashText()
        local v = FlashValue()
        for _, item in ipairs(styles) do if item.value == v then return item.text end end
        return L["Intense Pulse"]
    end

    local previewAlertKey = nil
    local function UpdatePreview()
        if not preview then return end
        local db = NTA.db or CORE_DEFAULTS
        local module = state.activeModule
        local previewLines = {}
        if module and module.alerts then
            if previewAlertKey then
                for _, alert in ipairs(module.alerts) do
                    if alert.key == previewAlertKey then
                        local cfg = NTA:GetAlertConfig(module, alert)
                        local col = cfg.color or alert.defaultColor or { r = 1, g = 1, b = 1 }
                        previewLines[1] = {
                            text  = GetAlertText(module, alert, state.resolvedSpellIDs[alert.storageID]),
                            color = col,
                        }
                        break
                    end
                end
            end
            if #previewLines == 0 then
                local limit = db.singleAlertMode and 1 or 3
                for _, alert in ipairs(module.alerts) do
                    local cfg = NTA:GetAlertConfig(module, alert)
                    if cfg.enabled ~= false then
                        local col = cfg.color or alert.defaultColor or { r = 1, g = 1, b = 1 }
                        previewLines[#previewLines + 1] = {
                            text  = GetAlertText(module, alert, state.resolvedSpellIDs[alert.storageID]),
                            color = col,
                        }
                        if #previewLines >= limit then break end
                    end
                end
            end
        end
        local fontSizeVal = math_floor(Clamp(db.fontSize, 1, 100, 25) + 0.5)
        local yVal = PlainNumber(db.y) or CORE_DEFAULTS.y
        local xVal = PlainNumber(db.x) or CORE_DEFAULTS.x
        preview:Update({
            fontPath   = ResolveFontPath(db.fontName),
            fontSize   = fontSizeVal,
            fontFlags  = db.fontOutline or "OUTLINE",
            flash      = db.flash ~= false,
            flashStyle = db.flashStyle or "pulse",
            unlocked   = NTA.frameUnlocked == true,
            summary    = string_format("%s · %s · %dpx · %s · %s",
                L["Live HUD"], db.fontName or DEFAULT_FONT_NAME,
                fontSizeVal, OutlineText(), FlashText()),
            anchorText = string_format("%s (%d, %s%d)",
                db.point or "CENTER", xVal, yVal >= 0 and "+" or "", yVal),
            lines      = previewLines,
        })
    end
    self.RefreshPreview = UpdatePreview

    -- ============================================================
    -- Sidebar Navigation (4 tabs) + Pinned Quick Toggles
    -- ============================================================
    local _, alertsTab   = panel:AddTab(L["Alerts"])
    local _, displayTab  = panel:AddTab(L["Display"])
    local _, audioTab    = panel:AddTab(L["Audio"])
    local _, profilesTab = panel:AddTab(L["Profiles"])

    local syncSingleToggles
    local refreshActiveOffsetBoxes

    local function SetSingleAlertMode(value)
        NTA.db.singleAlertMode = value and true or false
        singleAlertDisplayID = nil
        CancelSuspension()
        CancelAudioWake()
        if syncSingleToggles then syncSingleToggles() end
        if refreshActiveOffsetBoxes then refreshActiveOffsetBoxes() end
        NTA:ApplyDisplaySettings()
        NTA:EvaluateCurrentSpec("single-alert-mode")
        UpdatePreview()
    end

    local swQuickEnable = panel:AddQuickToggle({
        label = L["Enable Addon"],
        get   = function() return NTA.db.enabled end,
        set   = function(value) NTA:SetEnabled(value) end,
    })
    local swQuickCombat = panel:AddQuickToggle({
        label = L["Combat Only"],
        get   = function() return NTA.db.combatOnly end,
        set   = function(value)
            NTA.db.combatOnly = value and true or false
            NTA:EvaluateCurrentSpec("combat-only")
            UpdatePreview()
        end,
    })
    local swQuickSingle = panel:AddQuickToggle({
        label = L["Single Alert Mode"],
        get   = function() return NTA.db.singleAlertMode end,
        set   = SetSingleAlertMode,
    })
    syncSingleToggles = function()
        if swQuickSingle then swQuickSingle:Refresh() end
    end

    -- ============================================================
    -- Display Tab (Tab 2 — Bounded 560px Sparse Form)
    -- ============================================================
    local dispContent = displayTab.content
    local typoCard = panel:Card(dispContent, {
        title    = L["HUD Typography"],
        subtitle = L["Gotham Narrow Ultra default"],
        maxWidth = 560,
    })
    typoCard:SetPoint("TOPLEFT", dispContent, "TOPLEFT", 0, 0)

    local tb = typoCard.body
    local function WhiteRowLabel(parent, text, y)
        local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetPoint("TOPLEFT", parent, "TOPLEFT", 2, y)
        fs:SetText(text)
        fs:SetTextColor(1, 1, 1, 1)
        panel:Reface(fs, 12, "")
        return fs
    end

    -- R3-7: unified 264px column width giving 3-segment controls >= 10px side padding while aligning one crisp right edge
    local CTRL_X = 152
    local CTRL_W = 264

    -- Alert Font (Flat scrollable LSM preview dropdown)
    WhiteRowLabel(tb, L["Alert Font"], -6)
    local function GetFontItems()
        RefreshFontNames()
        local items = {}
        for _, fontName in ipairs(FONT_NAMES) do
            local path = BUNDLED_FONTS[fontName]
            if not path and LSM then
                local ok, fetched = pcall(LSM.Fetch, LSM, "font", fontName)
                if ok and type(fetched) == "string" then path = fetched:gsub("/", "\\") end
            end
            items[#items + 1] = { text = fontName, value = fontName, font = path }
        end
        return items
    end
    local fontDD = panel:FlatDropdown(tb, {
        name      = "NemTankAlertsFontDrop",
        width     = CTRL_W,
        height    = 24,
        menuWidth = CTRL_W,
        itemsFn   = GetFontItems,
        get       = function() return NTA.db.fontName or DEFAULT_FONT_NAME end,
        set       = function(name)
            NTA.db.fontName = name
            NTA:ApplyDisplaySettings()
            UpdatePreview()
        end,
    })
    fontDD:SetPoint("TOPLEFT", tb, "TOPLEFT", CTRL_X, -2)
    self.fontDropdown = fontDD

    WhiteRowLabel(tb, L["Font Size"], -38)
    local fsSlider = panel:FillSlider(tb, {
        min   = 1, max = 100, step = 1, width = CTRL_W,
        get   = function() return NTA.db.fontSize or 25 end,
        set   = function(value)
            NTA.db.fontSize = math_floor(value + 0.5)
            NTA:ApplyDisplaySettings()
            UpdatePreview()
        end,
    })
    fsSlider:SetPoint("TOPLEFT", tb, "TOPLEFT", CTRL_X, -34)

    WhiteRowLabel(tb, L["Font Outline"], -70)
    local segOutline = panel:SegmentedControl(tb, {
        width = CTRL_W, height = 24,
        items = outlines,
        get   = function() return NTA.db.fontOutline or "OUTLINE" end,
        set   = function(value)
            NTA.db.fontOutline = value
            NTA:ApplyDisplaySettings()
            UpdatePreview()
        end,
    })
    segOutline:SetPoint("TOPLEFT", tb, "TOPLEFT", CTRL_X, -66)

    WhiteRowLabel(tb, L["Flash Style"], -102)
    local segFlash = panel:SegmentedControl(tb, {
        width = CTRL_W, height = 24,
        items = styles,
        get   = FlashValue,
        set   = function(value)
            if value == "static" then
                NTA.db.flash = false
            else
                NTA.db.flash = true
                NTA.db.flashStyle = value
            end
            NTA:ApplyDisplaySettings()
            UpdatePreview()
        end,
    })
    segFlash:SetPoint("TOPLEFT", tb, "TOPLEFT", CTRL_X, -98)
    local typoH = typoCard:FitHeight(124)

    -- Localization card (Single Alert Mode lives strictly in sidebar)
    local behCard = panel:Card(dispContent, {
        title    = L["Localization"],
        maxWidth = 560,
    })
    behCard:SetPoint("TOPLEFT", typoCard, "BOTTOMLEFT", 0, -10)

    local bb = behCard.body
    WhiteRowLabel(bb, L["Language"], -6)
    local function LanguageText()
        local locale = NTA.db.localeOverride
        if not locale or locale == "auto" then return L["Auto (client default)"] end
        return L:GetDisplayName(locale)
    end
    local languageDD = panel:FlatDropdown(bb, {
        name    = "NemTankAlertsLanguageDrop",
        width   = CTRL_W,
        height  = 24,
        getText = LanguageText,
        get     = function() return NTA.db.localeOverride or "auto" end,
        itemsFn = function()
            local items = {
                { text = L["Auto (client default)"], value = "auto" },
            }
            for _, info in ipairs(L:GetAvailableLocales()) do
                items[#items + 1] = { text = info.Name, value = info.Key }
            end
            return items
        end,
        set     = function(key)
            NTA.db.localeOverride = key
            ReloadUI()
        end,
    })
    languageDD:SetPoint("TOPLEFT", bb, "TOPLEFT", CTRL_X, -2)
    local behH = behCard:FitHeight(28)
    displayTab.scroll:SetContentHeight(typoH + behH + 20)

    -- ============================================================
    -- Audio Tab (Tab 3 — Bounded 560px Sparse Form)
    -- ============================================================
    local audContent = audioTab.content
    local audCard = panel:Card(audContent, {
        title    = L["Global Audio Settings"],
        maxWidth = 560,
    })
    audCard:SetPoint("TOPLEFT", audContent, "TOPLEFT", 0, 0)

    local ab = audCard.body
    WhiteRowLabel(ab, L["Enable Voice Alerts"], -5)
    local swVoice = panel:ToggleSwitch(ab, {
        get = function() return NTA.db.voiceEnabled end,
        set = function(value) NTA.db.voiceEnabled = value and true or false end,
    })
    swVoice:SetPoint("TOPLEFT", ab, "TOPLEFT", CTRL_X, -5)

    local channels = {
        { text = L["Master"],   value = "Master" },
        { text = L["Music"],    value = "Music" },
        { text = L["Effects"],  value = "SFX" },
        { text = L["Ambience"], value = "Ambience" },
        { text = L["Dialog"],   value = "Dialog" },
    }
    WhiteRowLabel(ab, L["Output Channel"], -37)
    local channelDD = panel:FlatDropdown(ab, {
        width  = 220,
        height = 24,
        items  = channels,
        get    = function() return NTA.db.soundChannel or "Master" end,
        set    = function(value) NTA.db.soundChannel = value end,
    })
    channelDD:SetPoint("TOPLEFT", ab, "TOPLEFT", CTRL_X, -33)
    local audH = audCard:FitHeight(60)

    -- P1 / M9: Full-width 4-column horizontal priority legend strips (16px left/right card margins, even 4-tile split)
    local prioCard = panel:Card(audContent, {
        title    = L["Voice Queue Priority Reference"],
        subtitle = L["Higher orders first · All cues share pacing"],
    })
    prioCard:SetPoint("TOPLEFT", audCard, "BOTTOMLEFT", 0, -10)
    prioCard:SetPoint("TOPRIGHT", audCard, "BOTTOMRIGHT", 0, -10)

    local pb = prioCard.body
    local TIERS = {
        { name = "CRITICAL (4)", desc = L["Highest priority"], bar = { 0.94, 0.35, 0.35 }, title = { 1.0,  0.54, 0.54 } },
        { name = "HIGH (3)",     desc = L["Urgent / CC"],     bar = { 0.96, 0.68, 0.28 }, title = { 1.0,  0.76, 0.42 } },
        { name = "NORMAL (2)",   desc = L["Standard alerts"], bar = { 0.72, 0.78, 0.88 }, title = { 0.88, 0.91, 0.96 } },
        { name = "LOW (1)",      desc = L["Maintenance"],     bar = { 0.44, 0.50, 0.60 }, title = { 0.58, 0.64, 0.72 } },
    }
    local tierCols = {}
    for i, tier in ipairs(TIERS) do
        tierCols[i] = panel:PriorityLegendStrip(pb, {
            name   = tier.name,
            desc   = tier.desc,
            bar    = tier.bar,
            title  = tier.title,
            height = 38,
        })
    end
    local function LayoutPriorityLegend()
        local cardW = (prioCard.GetWidth and prioCard:GetWidth()) or 0
        local pbW = (pb.GetWidth and pb:GetWidth()) or 0
        local audW = (audContent.GetWidth and audContent:GetWidth()) or 0
        local fullW = (cardW and cardW > 120) and cardW
            or ((pbW and pbW > 120) and (pbW + 24))
            or ((audW and audW > 120) and audW)
            or 680
        local margin = 16
        local padX = margin - 12 -- card.body is inset 12px -> +4px achieves crisp 16px card margins
        local innerW = math_max(120, fullW - margin * 2)
        local gap = 8
        local tileW = math_floor((innerW - 3 * gap) / 4)
        for i, col in ipairs(tierCols) do
            local w = (i == 4) and (innerW - (tileW + gap) * 3) or tileW
            col:SetWidth(w)
            col:ClearAllPoints()
            col:SetPoint("TOPLEFT", pb, "TOPLEFT", padX + (i - 1) * (tileW + gap), 0)
        end
    end
    if audContent.GetWidth and audContent:GetWidth() > 120 then
        prioCard:SetWidth(audContent:GetWidth())
    elseif audCard.GetWidth and audCard:GetWidth() > 120 then
        prioCard:SetWidth(audCard:GetWidth())
    end
    LayoutPriorityLegend()
    pb:SetScript("OnSizeChanged", LayoutPriorityLegend)
    if prioCard.HookScript then prioCard:HookScript("OnSizeChanged", LayoutPriorityLegend) end
    if audContent.HookScript then
        audContent:HookScript("OnSizeChanged", function(_, w)
            if w and w > 120 then prioCard:SetWidth(w) end
            LayoutPriorityLegend()
        end)
    end
    local prioH = prioCard:FitHeight(38)
    audioTab.scroll:SetContentHeight(audH + prioH + 20)

    -- ============================================================
    -- Profiles Tab (Tab 4)
    -- ============================================================
    panel:BuildProfilesTab(profilesTab, {
        mgr    = self.profiles,
        reload = ReloadUI,
        wrap   = function(active) return { _nta = true, v = NTA_VERSION, data = active } end,
        unwrap = function(payload) return NTA:UnwrapProfilePayload(payload) end,
        text   = {
            profilesTitle        = L["Profiles"],
            importExportTitle    = L["Import / Export"],
            importExportSubtitle = L["Share or paste a Nem profile string"],
            importPlaceholder    = L["Paste a Nem profile string here to import, or click Export..."],
            current              = L["Current Profile"],
            new                  = L["New Profile"],
            newPlaceholder       = L["Profile name..."],
            selectPlaceholder    = L["Select…"],
            add                  = L["Add"],
            existing             = L["Existing Profiles"],
            copyFrom             = L["Copy From"],
            delete               = L["Delete a Profile"],
            export               = L["Export"],
            import               = L["Import"],
            copied               = L["Copied!"],
            exported             = L["Profile exported. Press Ctrl+C to copy."],
            imported             = L["Settings imported. Reloading UI..."],
            invalid              = L["That import string is not valid."],
            notMine              = L["That string is not a Nem: Tank Alerts profile."],
            confirmImport        = L["Overwrite the active profile with the imported settings?"],
            confirmCopy          = L["Overwrite the active profile with \"%s\"?"],
            confirmDelete        = L["Delete the profile \"%s\"?"],
        },
    })

    -- ============================================================
    -- Unsupported-Spec Gate (centered dark-slate card)
    -- ============================================================
    local gate = CreateFrame("Frame", nil, panel.root,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    gate:SetPoint("TOPLEFT", panel.titleBar, "BOTTOMLEFT", 0, 0)
    gate:SetPoint("BOTTOMRIGHT", panel.root, "BOTTOMRIGHT", -1, 1)
    if gate.SetBackdrop then
        gate:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        gate:SetBackdropColor(PAL.BG_CANVAS[1], PAL.BG_CANVAS[2], PAL.BG_CANVAS[3], PAL.BG_CANVAS[4])
    end
    gate:Hide()

    local gateCard = panel:Card(gate, { width = 460, height = 210 })
    gateCard:SetPoint("CENTER", gate, "CENTER", 0, 10)

    local gateSeat = CreateFrame("Frame", nil, gateCard)
    gateSeat:SetSize(52, 52)
    gateSeat:SetPoint("TOP", gateCard, "TOP", 0, -20)
    local gateSeatTex = gateSeat:CreateTexture(nil, "ARTWORK", nil, -1)
    gateSeatTex:SetAllPoints(true)
    if gateSeatTex.SetTexture and UI.MEDIA and UI.MEDIA.seat then
        gateSeatTex:SetTexture(UI.MEDIA.seat)
    end
    local gateLogo = CreateFrame("Frame", nil, gateSeat)
    gateLogo:SetSize(38, 38)
    gateLogo:SetPoint("CENTER", gateSeat, "CENTER", 0, 0)
    local gateFrameTex = gateLogo:CreateTexture(nil, "ARTWORK", nil, 0)
    gateFrameTex:SetAllPoints(true)
    gateFrameTex:SetTexture(NTA_MEDIA .. "emblem-frame", nil, nil, "TRILINEAR")
    if gateFrameTex.SetSnapToPixelGrid then gateFrameTex:SetSnapToPixelGrid(false) end
    if gateFrameTex.SetTexelSnappingBias then gateFrameTex:SetTexelSnappingBias(0) end
    local gateMarkTex = gateLogo:CreateTexture(nil, "ARTWORK", nil, 1)
    gateMarkTex:SetAllPoints(true)
    gateMarkTex:SetTexture(NTA_MEDIA .. "emblem-mark", nil, nil, "TRILINEAR")
    if gateMarkTex.SetSnapToPixelGrid then gateMarkTex:SetSnapToPixelGrid(false) end
    if gateMarkTex.SetTexelSnappingBias then gateMarkTex:SetTexelSnappingBias(0) end
    panel:TrackColor(function(r, g, b)
        local lr, lg, lb = UI.ComputeLightColor(r, g, b)
        gateMarkTex:SetVertexColor(lr, lg, lb, 1)
    end)

    local gateHeader = gateCard:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    panel:Reface(gateHeader, 18, "")
    gateHeader:SetPoint("TOP", gateSeat, "BOTTOM", 0, -12)
    gateHeader:SetText(L["Spec Not Supported"])
    gateHeader:SetTextColor(1, 1, 1, 1)

    local gateText = gateCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    panel:Reface(gateText, 12, "")
    gateText:SetPoint("TOP", gateHeader, "BOTTOM", 0, -10)
    gateText:SetWidth(420)
    gateText:SetJustifyH("CENTER")
    gateText:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
    gateText:SetText(L["Only Blood, Vengeance, Guardian, Brewmaster, and Protection tank specializations are supported."])

    local function ShowGate()
        if preview then preview.frame:Hide() end
        panel.body:Hide()
        panel.footerBar:Hide()
        panel:SetSpecBadge(nil)
        gate:Show()
    end
    local function HideGate()
        gate:Hide()
        if preview then preview.frame:Show() end
        panel.body:Show()
        panel.footerBar:Show()
        panel:SelectTab(panel.activeTab or 1)
    end

    -- ============================================================
    -- Dynamic Unified Alerts Workspace (per active spec, cached)
    -- ============================================================
    local PRIO_BADGES = {
        [NTA.VOICE_PRIO_CRITICAL] = { tag = "CRIT", bg = { 0.94, 0.27, 0.27, 0.16 }, color = { 1.0,  0.48, 0.48 }, border = { 0.94, 0.27, 0.27, 0.48 } },
        [NTA.VOICE_PRIO_HIGH]     = { tag = "HIGH", bg = { 0.96, 0.62, 0.04, 0.15 }, color = { 1.0,  0.75, 0.36 }, border = { 0.96, 0.62, 0.04, 0.45 } },
        [NTA.VOICE_PRIO_NORMAL]   = { tag = "NORM", bg = { 0.58, 0.64, 0.72, 0.14 }, color = { 0.80, 0.84, 0.90 }, border = { 0.58, 0.64, 0.72, 0.34 } },
        [NTA.VOICE_PRIO_LOW]      = { tag = "LOW",  bg = { 0.40, 0.45, 0.54, 0.12 }, color = { 0.58, 0.64, 0.72 }, border = { 0.40, 0.45, 0.54, 0.28 } },
    }

    local dynamicByModule = {}
    local visibleDynamic

    local function BuildDynamic(module)
        local root = CreateFrame("Frame", nil, alertsTab.content)
        root:SetPoint("TOPLEFT", alertsTab.content, "TOPLEFT", 0, 0)
        root:SetPoint("TOPRIGHT", alertsTab.content, "TOPRIGHT", 0, 0)

        local alertsCard = panel:Card(root, {
            title     = L["Spec Alerts"],
            subtitle  = L["Visual & audio controls per alert"],
            padBottom = 12,
        })
        alertsCard:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
        alertsCard:SetPoint("TOPRIGHT", root, "TOPRIGHT", 0, 0)
        local listBody = alertsCard.body

        -- Toolbar: Search filter (M8 built-in search glyph + clear button) + Compact Rows + Mute All
        local toolbar = CreateFrame("Frame", nil, listBody)
        toolbar:SetHeight(24)
        toolbar:SetPoint("TOPLEFT", listBody, "TOPLEFT", 0, 0)
        toolbar:SetPoint("TOPRIGHT", listBody, "TOPRIGHT", 0, 0)

        local compactMode = false
        local filterText = ""
        local ReflowCards

        local searchBox = panel:CreateSearchBox(toolbar, {
            width       = 210,
            height      = 24,
            placeholder = L["Filter alerts..."],
            onTextChanged = function(_, txt)
                filterText = string_lower((txt or ""):match("^%s*(.-)%s*$"))
                if ReflowCards then ReflowCards() end
            end,
        })
        searchBox:SetPoint("LEFT", toolbar, "LEFT", 0, 0)

        local muteBtn = panel:FlatButton(toolbar, {
            text = L["Mute All"], width = 92, height = 24, fontSize = 11,
        })
        muteBtn:SetPoint("RIGHT", toolbar, "RIGHT", 0, 0)

        local compactBtn = panel:FlatButton(toolbar, {
            text = L["Compact Rows"], width = 104, height = 24, fontSize = 11,
            onClick = function(btn)
                compactMode = not compactMode
                btn:SetVariant(compactMode and "primary" or "default")
                if ReflowCards then ReflowCards() end
            end,
        })
        compactBtn:SetPoint("RIGHT", muteBtn, "LEFT", -6, 0)

        local listHost = CreateFrame("Frame", nil, listBody)
        listHost:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, -6)
        listHost:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", 0, -6)

        local function BuildSoundItems()
            local names = SoundNamesForModule(module)
            local hasTTS, hasGeneric = false, false
            for _, soundName in ipairs(names) do
                if IsTTSSound(soundName) then hasTTS = true else hasGeneric = true end
            end
            local showHeaders = hasTTS and hasGeneric
            local ttsHeader, genericHeader = false, false
            local items = {}
            for _, soundName in ipairs(names) do
                if IsTTSSound(soundName) then
                    if showHeaders and not ttsHeader then
                        items[#items + 1] = { header = true, text = L["Class TTS"] }
                        ttsHeader = true
                    end
                elseif showHeaders and not genericHeader then
                    items[#items + 1] = { header = true, text = L["Generic"] }
                    genericHeader = true
                end
                items[#items + 1] = { text = SoundDisplayName(soundName), value = soundName }
            end
            return items
        end

        local alertCards = {}
        local offsetRows = {}
        local soundWidgets = {}

        local function AllSoundAlertsMuted()
            local anySound = false
            for _, alert in ipairs(module.alerts) do
                anySound = true
                if NTA:GetAlertConfig(module, alert).soundEnabled ~= false then return false end
            end
            return anySound
        end

        local function RefreshMuteButton()
            local muted = AllSoundAlertsMuted()
            muteBtn:SetText(muted and L["Unmute All"] or L["Mute All"])
            muteBtn:SetVariant(muted and "primary" or "default")
        end

        muteBtn:SetScript("OnClick", function()
            local target = AllSoundAlertsMuted()
            for _, alert in ipairs(module.alerts) do
                NTA:GetAlertConfig(module, alert).soundEnabled = target
            end
            for _, sw in ipairs(soundWidgets) do sw.refresh() end
            RefreshMuteButton()
        end)

        local function RefreshOffsetBoxes()
            local editable = not NTA.db.singleAlertMode
            for _, entry in ipairs(offsetRows) do
                local box = entry.box
                if box.SetLocked then
                    box:SetLocked(not editable)
                else
                    if box.SetEnabled then box:SetEnabled(editable) end
                    box:EnableMouse(editable)
                    if not editable then
                        box:ClearFocus()
                        local lc = PAL.TEXT_LOCKED or PAL.TEXT_SECONDARY
                        box:SetTextColorOverride(lc[1], lc[2], lc[3])
                    else
                        box:SetTextColorOverride(1, 1, 1)
                    end
                    box:SetAlpha(1)
                end
                entry.lockIcon:SetShown(not editable)
                entry.lockHit:SetShown(not editable)
            end
        end

        local function ResolveActivePreviewKey()
            if previewAlertKey ~= nil then
                return previewAlertKey
            end
            local firstVisibleKey = nil
            for _, entry in ipairs(alertCards) do
                if entry.card:IsShown() then
                    local k = entry.alert.key
                    if not firstVisibleKey then firstVisibleKey = k end
                    if NTA:GetAlertConfig(module, entry.alert).enabled ~= false then
                        return k
                    end
                end
            end
            return firstVisibleKey
        end

        local function RefreshPreviewRowSelection()
            for _, entry in ipairs(alertCards) do
                if entry.paintPreview then entry.paintPreview() end
            end
        end

        for _, definition in ipairs(module.alerts) do
            local alert = definition
            local alertKey = alert.key
            local function Config() return NTA:GetAlertConfig(module, alert) end
            local function GetAlertColor()
                return Config().color or alert.defaultColor or { r = 1, g = 1, b = 1 }
            end

            local card = CreateFrame("Frame", nil, listHost,
                BackdropTemplateMixin and "BackdropTemplate" or nil)
            card:SetHeight(58)
            card:EnableMouse(true)
            if card.SetBackdrop then
                card:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    tile = false, edgeSize = 1,
                    insets = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                card:SetBackdropColor(0, 0, 0, 0)
                card:SetBackdropBorderColor(0, 0, 0, 0)
            end
            panel:ApplyMachinedPlate(card, PAL.BG_RAISED)

            -- E5: Subtle left class wash + class inner border when clicked to preview in Live HUD
            local previewWash = card:CreateTexture(nil, "ARTWORK", nil, -1)
            previewWash:SetWidth(120)
            previewWash:SetPoint("TOPLEFT", card, "TOPLEFT", 4, -1)
            previewWash:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 4, 1)
            if previewWash.SetBlendMode then previewWash:SetBlendMode("ADD") end
            previewWash:Hide()
            card.previewWash = previewWash

            local rowHovered = false
            local function PaintRowPreview(r, g, b)
                if not r then r, g, b = panel.theme() end
                local t = UI.ComputeAccentTiers(r, g, b)
                local activePreviewKey = ResolveActivePreviewKey()
                local selected = (activePreviewKey ~= nil and activePreviewKey == alertKey)
                if selected then
                    if card.SetBackdropBorderColor then
                        card:SetBackdropBorderColor(t.lr, t.lg, t.lb, math_max(0.55, t.strokeAlpha * 0.85))
                    end
                    if previewWash.SetColorTexture then previewWash:SetColorTexture(1, 1, 1, 1) end
                    if previewWash.SetGradient and CreateColor then
                        previewWash:SetGradient("HORIZONTAL",
                            CreateColor(t.r, t.g, t.b, t.cardBleedA),
                            CreateColor(t.r, t.g, t.b, 0))
                    end
                    if previewWash.SetBlendMode then previewWash:SetBlendMode("ADD") end
                    previewWash:Show()
                else
                    previewWash:Hide()
                    if card.SetBackdropBorderColor then
                        if rowHovered then
                            card:SetBackdropBorderColor(1, 1, 1, 0.16)
                        else
                            card:SetBackdropBorderColor(0, 0, 0, 0)
                        end
                    end
                end
            end
            panel:TrackColor(PaintRowPreview)

            card:SetScript("OnEnter", function()
                rowHovered = true
                PaintRowPreview()
            end)
            card:SetScript("OnLeave", function()
                rowHovered = false
                PaintRowPreview()
            end)
            card:SetScript("OnMouseUp", function(_, button)
                if button and button ~= "LeftButton" then return end
                if previewAlertKey == alertKey then
                    previewAlertKey = nil
                else
                    previewAlertKey = alertKey
                end
                RefreshPreviewRowSelection()
                UpdatePreview()
            end)

            -- 3px solid left-edge HUD color bar (updates live on color picker change)
            local colorBar = card:CreateTexture(nil, "ARTWORK")
            colorBar:SetWidth(3)
            colorBar:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1)
            colorBar:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 1, 1)
            do
                local c0 = GetAlertColor()
                colorBar:SetColorTexture(c0.r, c0.g, c0.b, 1)
            end

            -- Line 1
            local line1 = CreateFrame("Frame", nil, card)
            line1:SetHeight(24)
            line1:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -4)
            line1:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, -4)

            local eyeIcon = panel:KitIcon(line1, "eye", 13, "ARTWORK")
            eyeIcon:SetPoint("LEFT", line1, "LEFT", 0, 0)

            local function UpdateCardVisualState()
                local on = Config().enabled ~= false
                card:SetAlpha(on and 1 or 0.50)
                if on then
                    eyeIcon:SetVertexColor(0.86, 0.90, 0.96, 1)
                else
                    eyeIcon:SetVertexColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 0.85)
                end
            end

            local enSwitch = panel:ToggleSwitch(line1, {
                width = 28, height = 15,
                get   = function() return Config().enabled ~= false end,
                set   = function(value)
                    Config().enabled = value and true or false
                    UpdateCardVisualState()
                    RefreshPreviewRowSelection()
                    NTA:EvaluateCurrentSpec("option")
                    UpdatePreview()
                end,
            })
            enSwitch:SetPoint("LEFT", eyeIcon, "RIGHT", 5, 0)

            local eb -- forward-declared so live color picker updates Text: color immediately
            local swatch = panel:ColorSwatch(line1, {
                size = 11,
                get  = function() return Config().color end,
                set  = function(r, g, b)
                    Config().color = { r = r, g = g, b = b }
                    colorBar:SetColorTexture(r, g, b, 1)
                    if eb and eb.SetTextColorOverride then eb:SetTextColorOverride(r, g, b) end
                    NTA:EvaluateCurrentSpec("color")
                    UpdatePreview()
                end,
            })
            swatch:SetPoint("LEFT", enSwitch, "RIGHT", 7, 0)

            local lbl = line1:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            lbl:SetPoint("LEFT", swatch, "RIGHT", 7, 0)
            lbl:SetJustifyH("LEFT")
            lbl:SetText(GetAlertLabel(module, alert))
            lbl:SetTextColor(1, 1, 1, 1)
            panel:Reface(lbl, 12, "")

            -- M9: Standardized 18px priority chip (CRIT / HIGH / NORM / LOW)
            local pInfo = PRIO_BADGES[alert.priority or NTA.VOICE_PRIO_NORMAL] or PRIO_BADGES[NTA.VOICE_PRIO_NORMAL]
            local prioBox = panel:PriorityChip(line1, pInfo)
            prioBox:SetPoint("LEFT", lbl, "RIGHT", 6, 0)

            -- Right side of Line 1 (anchored right-to-left)
            local playBtn = panel:FlatButton(line1, {
                icon     = "play-triangle",
                iconSize = 10,
                width    = 24,
                height   = 24,
                tooltip  = L["Play voice cue"],
                onClick  = function()
                    local selected = AlertPlaybackSound(alert, Config().soundName,
                        state.resolvedSpellIDs[alert.storageID])
                    NTA:PreviewSound(selected, alert.priority)
                end,
            })
            playBtn:SetPoint("RIGHT", line1, "RIGHT", 0, 0)

            local ddS = panel:FlatDropdown(line1, {
                width     = 220,
                height    = 22,
                menuWidth = 250,
                itemsFn   = BuildSoundItems,
                get       = function() return Config().soundName or alert.sound end,
                getText   = function() return SoundDisplayName(Config().soundName or alert.sound) end,
                set       = function(name) Config().soundName = name end,
            })
            ddS:SetPoint("RIGHT", playBtn, "LEFT", -4, 0)
            ddS.Refresh = function()
                local cfg = Config()
                ddS:SetDefaultText(SoundDisplayName(cfg.soundName or alert.sound))
            end

            local sfxSwitch
            local sfxIcon = panel:KitIcon(line1, "speaker", 13, "ARTWORK")

            local function SyncSoundState()
                local on = Config().soundEnabled ~= false
                ddS:SetAlpha(on and 1 or 0.40)
                playBtn:SetAlpha(on and 1 or 0.45)
                sfxIcon:SetCell(on and "speaker" or "speaker-muted")
                if on then
                    sfxIcon:SetVertexColor(0.86, 0.90, 0.96, 1)
                else
                    sfxIcon:SetVertexColor(PAL.TEXT_MUTED[1], PAL.TEXT_MUTED[2], PAL.TEXT_MUTED[3], 0.85)
                end
            end

            sfxSwitch = panel:ToggleSwitch(line1, {
                width = 26, height = 15,
                get   = function() return Config().soundEnabled ~= false end,
                set   = function(value)
                    Config().soundEnabled = value and true or false
                    SyncSoundState()
                    RefreshMuteButton()
                end,
            })
            sfxSwitch:SetPoint("RIGHT", ddS, "LEFT", -6, 0)
            sfxIcon:SetPoint("RIGHT", sfxSwitch, "LEFT", -5, 0)
            ddS.soundSwitch = sfxSwitch
            SyncSoundState()

            local function soundRefresh()
                sfxSwitch:Refresh()
                ddS:Refresh()
                SyncSoundState()
            end
            soundWidgets[#soundWidgets + 1] = { refresh = soundRefresh }

            -- Y-offset EditBox + lock glyph when Single Alert Mode is ON + "Y:" label
            local yb = panel:FlatEditBox(line1, {
                width = 44, height = 22, maxLetters = 5, justify = "CENTER", whiteText = true,
            })
            yb:SetPoint("RIGHT", sfxIcon, "LEFT", -10, 0)

            local lockIcon = panel:KitIcon(line1, "lock", 11, "OVERLAY")
            lockIcon:SetPoint("RIGHT", yb, "LEFT", -3, 0)
            local lockCol = PAL.TEXT_LOCKED or PAL.TEXT_SECONDARY
            lockIcon:SetVertexColor(lockCol[1], lockCol[2], lockCol[3], 1)
            lockIcon:Hide()

            local yLbl = line1:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            yLbl:SetPoint("RIGHT", yb, "LEFT", -17, 0)
            yLbl:SetText("Y:")
            yLbl:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
            panel:Reface(yLbl, 10, "")

            -- Hover target covering locked Y: field + lock glyph so tooltip always fires while disabled
            local lockHit = CreateFrame("Frame", nil, line1)
            lockHit:SetPoint("TOPLEFT", lockIcon, "TOPLEFT", -2, 4)
            lockHit:SetPoint("BOTTOMRIGHT", yb, "BOTTOMRIGHT", 0, 0)
            lockHit:EnableMouse(true)
            lockHit:SetScript("OnEnter", function(s)
                GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
                GameTooltip:SetText(L["Vertical Position"], 1, 1, 1)
                GameTooltip:AddLine(L["Locked while Single Alert Mode is enabled"], 1, 0.72, 0.30, true)
                GameTooltip:Show()
            end)
            lockHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
            lockHit:Hide()

            offsetRows[#offsetRows + 1] = { box = yb, lockIcon = lockIcon, lockHit = lockHit }

            local function ShowSavedOffset(s)
                local savedY = NTA.db.alertOffsets and NTA.db.alertOffsets[alert.key]
                s:SetText(tostring(savedY or alert.yOffset or 0))
                s:SetCursorPosition(0)
            end
            ShowSavedOffset(yb)

            yb:HookScript("OnEnter", function(s)
                GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
                GameTooltip:SetText(L["Vertical Position"], 1, 1, 1)
                GameTooltip:AddLine(L["Height of this alert above or below the frame anchor. Blank restores the default."],
                    nil, nil, nil, true)
                GameTooltip:Show()
            end)
            yb:HookScript("OnLeave", function() GameTooltip:Hide() end)
            yb:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
            yb:SetScript("OnEscapePressed", function(s) ShowSavedOffset(s); s:ClearFocus() end)
            yb:SetScript("OnEditFocusLost", function(s)
                local raw = s:GetText()
                local value = raw ~= "" and ClampAlertOffset(tonumber(raw)) or nil
                NTA.db.alertOffsets = NTA.db.alertOffsets or {}
                if value == nil or value == (alert.yOffset or 0) then
                    NTA.db.alertOffsets[alert.key] = nil
                else
                    NTA.db.alertOffsets[alert.key] = value
                end
                ShowSavedOffset(s)
                NTA:ApplyDisplaySettings()
            end)

            -- Line 2: Editable Text: input rendered in this alert's own HUD color (D1)
            local line2 = CreateFrame("Frame", nil, card)
            line2:SetHeight(22)
            line2:SetPoint("TOPLEFT", line1, "BOTTOMLEFT", 46, -3)
            line2:SetPoint("TOPRIGHT", line1, "BOTTOMRIGHT", 0, -3)

            local txtLbl = line2:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            txtLbl:SetPoint("LEFT", line2, "LEFT", 0, 0)
            txtLbl:SetText(L["Text:"])
            txtLbl:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
            panel:Reface(txtLbl, 10, "")

            local resetBtn = panel:FlatButton(line2, {
                text = L["Reset"], width = 54, height = 20, fontSize = 10,
            })
            resetBtn:SetPoint("RIGHT", line2, "RIGHT", 0, 0)
            resetBtn:Hide()

            local initCol = GetAlertColor()
            eb = panel:FlatEditBox(line2, {
                height     = 20,
                maxLetters = 120,
                textColor  = { initCol.r, initCol.g, initCol.b },
            })
            eb:SetPoint("LEFT", txtLbl, "RIGHT", 6, 0)
            eb:SetPoint("RIGHT", line2, "RIGHT", 0, 0)

            local function SyncResetButton()
                local saved = Config().text
                local hasCustom = (saved ~= nil and saved ~= "")
                resetBtn:SetShown(hasCustom)
                eb:ClearAllPoints()
                eb:SetPoint("LEFT", txtLbl, "RIGHT", 6, 0)
                if hasCustom then
                    eb:SetPoint("RIGHT", resetBtn, "LEFT", -6, 0)
                else
                    eb:SetPoint("RIGHT", line2, "RIGHT", 0, 0)
                end
            end

            local function RefreshTextBox()
                local curCol = GetAlertColor()
                colorBar:SetColorTexture(curCol.r, curCol.g, curCol.b, 1)
                eb:SetTextColorOverride(curCol.r, curCol.g, curCol.b)
                eb:SetText(GetAlertText(module, alert))
                eb:SetCursorPosition(0)
                SyncResetButton()
            end
            RefreshTextBox()

            resetBtn:SetScript("OnClick", function()
                Config().text = nil
                RefreshTextBox()
                NTA:EvaluateCurrentSpec("text")
                UpdatePreview()
            end)

            eb:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
            eb:SetScript("OnEscapePressed", function(box) RefreshTextBox(); box:ClearFocus() end)
            eb:SetScript("OnEditFocusLost", function(box)
                local value = box:GetText()
                -- The box is filled from GetAlertText, so the "did the player
                -- actually change anything" test has to compare against that same
                -- default. Comparing against a label-built string meant focusing
                -- the box and clicking away silently pinned the current rendering
                -- as a custom override, freezing it against spell and locale changes.
                local default = GetAlertDefaultText(module, alert)
                local cfg = Config()
                if value == "" or value == default then cfg.text = nil
                else cfg.text = TruncateUTF8(value, 120) end
                RefreshTextBox()
                NTA:EvaluateCurrentSpec("text")
                UpdatePreview()
            end)

            UpdateCardVisualState()

            alertCards[#alertCards + 1] = {
                card      = card,
                line2     = line2,
                alert     = alert,
                label     = lbl,
                editBox   = eb,
                offsetBox    = yb,
                resetBtn     = resetBtn,
                paintPreview = PaintRowPreview,
                refresh      = function()
                    lbl:SetText(GetAlertLabel(module, alert))
                    enSwitch:Refresh()
                    swatch:Refresh()
                    ShowSavedOffset(yb)
                    RefreshTextBox()
                    soundRefresh()
                    UpdateCardVisualState()
                    PaintRowPreview()
                end,
            }
        end

        ReflowCards = function()
            local y = 0
            local cardH = compactMode and 33 or 58
            local rowGap = 4
            for _, entry in ipairs(alertCards) do
                local match = true
                if filterText ~= "" then
                    local lblLow = string_lower(entry.label:GetText() or "")
                    local txtLow = string_lower(entry.editBox:GetText() or "")
                    match = (lblLow:find(filterText, 1, true) ~= nil)
                        or (txtLow:find(filterText, 1, true) ~= nil)
                end
                if match then
                    entry.card:SetHeight(cardH)
                    entry.line2:SetShown(not compactMode)
                    entry.card:ClearAllPoints()
                    entry.card:SetPoint("TOPLEFT", listHost, "TOPLEFT", 0, -y)
                    entry.card:SetPoint("TOPRIGHT", listHost, "TOPRIGHT", 0, -y)
                    if entry.card._plateFill then
                        entry.card._plateFill:SetColorTexture(PAL.BG_RAISED[1], PAL.BG_RAISED[2], PAL.BG_RAISED[3], PAL.BG_RAISED[4])
                    end
                    entry.card:Show()
                    y = y + cardH + rowGap
                else
                    entry.card:Hide()
                end
            end
            local listH = math_max(33, y > 0 and (y - rowGap) or 33)
            listHost:SetHeight(listH)
            local cardTotalH = alertsCard:FitHeight(24 + 6 + listH)
            local totalH = cardTotalH + 8
            root:SetHeight(totalH)
            alertsTab.scroll:SetContentHeight(totalH, true)
            RefreshPreviewRowSelection()
        end

        RefreshOffsetBoxes()
        RefreshMuteButton()
        ReflowCards()

        local group = {
            root               = root,
            alertCards         = alertCards,
            refreshOffsetBoxes = RefreshOffsetBoxes,
            refreshMuteButton  = RefreshMuteButton,
            reflow             = ReflowCards,
        }
        dynamicByModule[module] = group
        return group
    end

    local function Rebuild()
        local module = state.activeModule
        if not module or not module.alerts then
            if visibleDynamic then visibleDynamic.root:Hide() end
            visibleDynamic = nil
            refreshActiveOffsetBoxes = nil
            panel:SetTabBadge(1, nil)
            ShowGate()
            panel:RefreshTheme()
            return
        end
        HideGate()

        local badgeName = module.specName or ""
        if module.className and module.className ~= "" then
            badgeName = badgeName ~= "" and (badgeName .. " " .. L[module.className]) or L[module.className]
        end
        panel:SetSpecBadge(badgeName)
        panel:SetTabBadge(1, #module.alerts)

        swQuickEnable:Refresh()
        swQuickCombat:Refresh()
        syncSingleToggles()
        fontDD:Refresh()
        fsSlider:Refresh()
        segOutline:Refresh()
        segFlash:Refresh()
        languageDD:Refresh()
        swVoice:Refresh()
        channelDD:Refresh()
        panel:RefreshButtons()

        local group = dynamicByModule[module] or BuildDynamic(module)
        if visibleDynamic ~= group then
            if visibleDynamic then visibleDynamic.root:Hide() end
            previewAlertKey = nil
            group.root:Show()
            visibleDynamic = group
        end
        refreshActiveOffsetBoxes = group.refreshOffsetBoxes
        for _, entry in ipairs(group.alertCards) do
            entry.refresh()
        end
        group.refreshOffsetBoxes()
        group.refreshMuteButton()
        group.reflow()
        UpdatePreview()
        panel:RefreshTheme()
    end
    panel.onShow = Rebuild

    -- ============================================================
    -- Footer Action Bar (Restore Defaults right-aligned, quiet tertiary)
    -- ============================================================
    panel:SetButtons({
        { text = L["Test"], variant = "primary",
            getText = function() return NTA.testMode and L["Stop Test"] or L["Test"] end,
            onClick = function() NTA:ToggleTestMode() end },
        { text = L["Unlock Frame"],
            getText = function() return NTA.frameUnlocked and L["Lock Frame"] or L["Unlock Frame"] end,
            onClick = function() NTA:ToggleLockFrame() end },
        { text = L["Center Position"], onClick = function() NTA:CenterFramePosition() end },
        { text = L["Restore Defaults"], variant = "danger", align = "right", onClick = function()
            panel:Confirm(L["Restore all settings to defaults?"], function()
                NTA:RestoreDefaults()
            end)
        end },
    })
    self.testBtn = panel.buttons[1]
    self.lockBtn = panel.buttons[2]
    self.RefreshOptions = function()
        if panel.root:IsShown() then Rebuild() end
    end

    Rebuild()
    return panel
end

function NTA:OpenOptions()
    local inCombat
    if type(InCombatLockdown) == "function" then
        local ok, value = pcall(InCombatLockdown)
        if ok then inCombat = PlainBoolean(value) end
    end
    if inCombat ~= false then Msg(L["Can't open options during combat."]); return end
    local panel = self:BuildOptionsPanel()
    if panel then
        self._panelWasOpen = true
        panel:Open()
    end
end

-- ============================================================
-- Lifecycle and event routing
-- ============================================================

local function SelectLocale(profile)
    local requested = profile.localeOverride
    if requested == nil or requested == "auto" then
        local ok, locale = false, nil
        if type(GetLocale) == "function" then ok, locale = pcall(GetLocale) end
        requested = ok and PlainString(locale) or "enUS"
    end
    local available = false
    for _, info in ipairs(L:GetAvailableLocales()) do if info.Key == requested then available = true; break end end
    L:ApplyLocale(available and requested or "enUS")
end

local function PlainOrEmpty(v)
    if type(v) ~= "string" then return nil end
    if type(_G.issecretvalue) == "function" then
        local ok, secret = pcall(_G.issecretvalue, v)
        if not ok or secret then return nil end
    end
    return v
end

local function Plain(v)
    v = PlainOrEmpty(v)
    if v == nil or v == "" then return nil end
    return v
end

local function SafeQuery(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if not ok then return nil end
    return a, b
end

local function RegionalNames()
    local fn = _G.RegionalUniqueNamesEnabled
    if type(fn) ~= "function" then return false end
    local ok, enabled = pcall(fn)
    if not ok then return nil end
    if type(_G.issecretvalue) == "function" then
        local secretOk, secret = pcall(_G.issecretvalue, enabled)
        if not secretOk or secret then return nil end
    end
    if type(enabled) ~= "boolean" then return enabled and true or false end
    return enabled
end

-- Returns key, regional first name, isRegional. When regional naming is enabled
-- or unreadable, only a plain first name and surname may resolve the key.
-- Otherwise the key is nil and the caller must not persist a binding or migrate.
local function CharacterKey()
    local regional = RegionalNames()
    if regional ~= false then
        local first, surname = SafeQuery(_G.UnitNameUnmodified, "player")
        first, surname = Plain(first), Plain(surname)
        if not first or not surname then
            local fallbackFirst, fallbackSurname = SafeQuery(UnitName, "player")
            fallbackFirst, fallbackSurname = Plain(fallbackFirst), Plain(fallbackSurname)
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
    local name = Plain((SafeQuery(_G.UnitNameUnmodified, "player")))
        or Plain((SafeQuery(UnitName, "player")))
        or "?"
    local realm = PlainOrEmpty((SafeQuery(GetRealmName))) or "Realm"
    return name .. " - " .. realm, nil, false
end

local UNRESOLVED_CHAR_KEY = "?"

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

local function InitializeDatabase()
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
    NTA.profileEnvelopeRepaired = repaired
    if repaired then DiagLog("profile", "repaired malformed profile envelope") end
    UI.RestoreGothamFont(NemTankAlertsSV)
    local charKey, regionalFirst, isRegional = CharacterKey()
    NTA.charKeyUnresolved = charKey == nil
    if charKey == nil then
        -- The identity is UNKNOWN. Bind this session in memory only: profiles
        -- stay shared, but no character key is written or migrated.
        NTA.profiles = UI.MakeProfileDB({ profiles = NemTankAlertsSV.profiles, profileKeys = {} },
            UNRESOLVED_CHAR_KEY, "Default")
    else
        if isRegional then
            MigrateRegionalProfileKey(NemTankAlertsSV, charKey, regionalFirst)
        end
        NTA.profiles = UI.MakeProfileDB(NemTankAlertsSV, charKey, "Default")
    end
    NTA.profileDB = NTA.profiles
    NTA.db = NTA.profiles:ActiveTable()
    MigrateProfile(NTA.db)
    SelectLocale(NTA.db)
end

local function ReadPlayerDeathState(recoveryEvent)
    state.dead = nil
    if type(UnitIsDeadOrGhost) == "function" then
        local ok, value = pcall(UnitIsDeadOrGhost, "player")
        if ok then state.dead = PlainBoolean(value) end
    end
    state.lifeRecoveryPending = recoveryEvent == true and state.dead ~= false
end

-- Only real permitted source handlers may reconcile a provisional resurrection.
-- Explicit death revokes this permission; evaluators and timer wakes never get it.
local function EvaluateSourceEvent(reason, context)
    if state.lifeRecoveryPending then
        local relevant = true
        if reason == "cooldown" then
            relevant = context.all or context.recovery == GLOBAL_RECOVERY_CATEGORY
            if not relevant and context.known and state.activeModule then
                for _, alert in ipairs(state.activeModule.alerts) do
                    if EventMatchesAlert(alert, context.spellID) or EventMatchesAlert(alert, context.baseSpellID) then
                        relevant = true
                        break
                    end
                end
            end
        end
        if relevant then
            ReadPlayerDeathState(true)
            -- Recovery invalidated every channel at death, so seed all of them
            -- once, as on a readable ALIVE/UNGHOST, not only this event's channel.
            if state.dead == false then reason, context = "life-state", nil end
        end
    end
    NTA:EvaluateCurrentSpec(reason, context)
end

function NTA:OnLogin()
    if _G.NemDiagnostics and type(_G.NemDiagnostics.RegisterSource) == "function" then
        diag = _G.NemDiagnostics:RegisterSource("NemTankAlerts", NTA_VERSION, "nta")
        if type(_G.NemDiagnostics.RegisterAlertSnapshotProvider) == "function" then
            _G.NemDiagnostics:RegisterAlertSnapshotProvider("NemTankAlerts", WriteDiagnosticSnapshot)
        end
    end
    if self.profileEnvelopeRepaired then DiagLog("profile", "repaired malformed profile envelope during initialization") end
    if self.charKeyUnresolved then DiagLog("profile", "character key unreadable; profile binding kept in memory") end
    state.inCombat = nil
    if type(InCombatLockdown) == "function" then
        local ok, value = pcall(InCombatLockdown)
        if ok then state.inCombat = PlainBoolean(value) end
    end
    state.activationTime = SafeNow() or 0
    ReadPlayerDeathState()
    NTA:CreateDisplayFrame()
    NTA:BuildOptionsPanel()
    NTA:ActivateCurrentSpec()
    DiagLog("lifecycle", "login version=%s", NTA_VERSION)

    if AddonCompartmentFrame and type(AddonCompartmentFrame.RegisterAddon) == "function" then
        SafeCall("compartment", AddonCompartmentFrame.RegisterAddon, AddonCompartmentFrame, {
            text = "Nem: Tank Alerts", notCheckable = true,
            func = function() NTA:OpenOptions() end,
        })
    end
end

local function HandleEvent(event, ...)
    diagnosticEventPayload = nil
    if event == "SPELL_UPDATE_COOLDOWN" and DiagnosticsActive() then
        local spellID, baseSpellID, category, startRecoveryCategory = ...
        diagnosticEventPayload = string_format("spell=%s base=%s category=%s recovery=%s",
            DiagnosticScalar(spellID), DiagnosticScalar(baseSpellID), DiagnosticScalar(category), DiagnosticScalar(startRecoveryCategory))
    end
    if event == "ADDON_LOADED" then
        local loadedName = PlainString((...))
        if loadedName == ADDON_NAME then InitializeDatabase() end
        return
    end
    if event == "PLAYER_LOGIN" then
        -- An identity unreadable at ADDON_LOADED gets one more read here.
        if not NTA.db or NTA.charKeyUnresolved then InitializeDatabase() end
        NTA:OnLogin()
        return
    end
    if not NTA.db then return end

    if event == "PLAYER_ENTERING_WORLD" then
        state.inPetBattle = false
        ReadPlayerDeathState()
        NTA:ActivateCurrentSpec()
    elseif event == "PLAYER_DEAD" then
        state.dead = true
        state.lifeRecoveryPending = false
        state.contextSuppressed = false
        StopRuntimePresentation()
        NTA:EvaluateCurrentSpec("death")
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        ReadPlayerDeathState(true)
        NTA:EvaluateCurrentSpec("life-state")
    elseif event == "PLAYER_SPECIALIZATION_CHANGED"
        or event == "TRAIT_CONFIG_UPDATED" or event == "SPELLS_CHANGED" then
        if event == "PLAYER_SPECIALIZATION_CHANGED" then
            local unit = PlainString((...))
            if unit ~= "player" then return end
        end
        NTA:ActivateCurrentSpec()
    elseif event == "PLAYER_REGEN_DISABLED" then
        state.inCombat = true
        voice.combatStart = SafeNow() or 0
        voice.combatStartUsed = false
        EvaluateSourceEvent("combat-start")
    elseif event == "PLAYER_REGEN_ENABLED" then
        state.inCombat = false
        voice.combatStart = 0
        voice.combatStartUsed = false
        Wipe(state.ledger)
        CancelWake()
        if specReadDegraded then NTA:ActivateCurrentSpec() end
        EvaluateSourceEvent("combat-end")
    elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" then
        local unit = PlainString((...))
        if unit == "player" then EvaluateSourceEvent("power") end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        EvaluateSourceEvent("cooldown", CooldownEventScope(...))
    elseif event == "SPELL_UPDATE_CHARGES" then
        EvaluateSourceEvent("charges")
    elseif event == "RUNE_POWER_UPDATE" then
        if state.activeModule and state.activeModule.class == "DEATHKNIGHT" then
            EvaluateSourceEvent("runes")
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellID = ...
        unit = PlainString(unit)
        spellID = PlainNumber(spellID)
        if unit == "player" and state.activeModule then
            DiagLog("cast", "spell=%s tracked=%s", tostring(spellID or "UNKNOWN"),
                tostring(spellID ~= nil and NTA.trackedSpellIDs[spellID] ~= nil))
        end
        if unit == "player" and not spellID and state.activeModule then
            -- Identity is unknown, not an unrelated cast. Retire potentially
            -- consumed ability/ledger proof without guessing a spend or duration.
            -- Resource observations have their own channel and remain inert.
            for _, alert in ipairs(state.activeModule.alerts) do
                if alert.kind ~= "power" then
                    local id = alert.storageID
                    state.results[id], state.resolvedSpellIDs[id], state.chargeMaximums[id], state.provenExpiries[id] = nil, nil, nil, nil
                end
            end
            Wipe(state.ledger)
            CancelWake()
            NTA:EvaluateCurrentSpec("opaque-cast")
        elseif unit == "player" and spellID and RecordOwnCast(spellID) then
            NTA:EvaluateCurrentSpec("own-cast", spellID)
        end
    elseif event == "PET_BATTLE_OPENING_START" then
        state.inPetBattle = true
        NTA:EvaluateCurrentSpec("context")
    elseif event == "PET_BATTLE_OVER" then
        state.inPetBattle = false
        NTA:EvaluateCurrentSpec("context")
    elseif event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE" then
        local unit = PlainString((...))
        if unit == "player" then NTA:EvaluateCurrentSpec("context") end
    elseif event == "UPDATE_OVERRIDE_ACTIONBAR" or event == "PLAYER_MOUNT_DISPLAY_CHANGED"
        or event == "PLAYER_CONTROL_LOST" or event == "PLAYER_CONTROL_GAINED" then
        NTA:EvaluateCurrentSpec("context")
    elseif event == "SPELL_DATA_LOAD_RESULT" then
        local loadedSpellID, success = ...
        loadedSpellID = PlainNumber(loadedSpellID)
        success = PlainBoolean(success)
        if loadedSpellID and pendingSpellLoads[loadedSpellID] then
            pendingSpellLoads[loadedSpellID] = nil
            if success == true then
                local module = state.activeModule
                if module and NTA.db and NTA.db.enabled then
                    for _, alert in ipairs(module.alerts) do
                        local row = alertRows[alert.storageID]
                        if row and row.textFS and row:IsShown() then
                            local sid = state.resolvedSpellIDs[alert.storageID]
                            if AlertDisplaySpellID(alert, sid) == loadedSpellID then
                                row.textFS:SetText(GetAlertText(module, alert, sid))
                            end
                        end
                    end
                end
                if NTA.panel and NTA.panel.onShow and NTA.panel.IsShown and NTA.panel:IsShown() and not state.inCombat then
                    SafeCall("options:spell-load", NTA.panel.onShow)
                end
            end
        end
    end
end

local eventFrame = CreateFrame("Frame", "NemTankAlertsEventFrame")
for _, event in ipairs({
    "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD",
    "TRAIT_CONFIG_UPDATED", "SPELLS_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "RUNE_POWER_UPDATE",
    "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_CHARGES",
    "UPDATE_OVERRIDE_ACTIONBAR", "PET_BATTLE_OPENING_START", "PET_BATTLE_OVER",
    "PLAYER_MOUNT_DISPLAY_CHANGED", "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED",
    "SPELL_DATA_LOAD_RESULT",
}) do eventFrame:RegisterEvent(event) end
for _, event in ipairs({
    "PLAYER_SPECIALIZATION_CHANGED", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE",
}) do eventFrame:RegisterUnitEvent(event, "player") end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local started = PerfStart()
    SafeCall("event:" .. tostring(event), HandleEvent, event, ...)
    diagnosticRead, diagnosticEventPayload = nil, nil
    PerfStop("event:" .. tostring(event), started)
end)

local PRIMARY_COMMAND = "/nta"
local COMMAND_ALIASES = { "/nemtank", "/nemtankalerts" }
local NEEDS_SUPPORT = {
    on = true, off = true, toggle = true, test = true,
    unlock = true,
}

local function ShowPerformance()
    local labels = {}
    for label in pairs(perf.rows) do labels[#labels + 1] = label end
    table_sort(labels)
    Msg(string_format("performance %s, %d rows", perf.enabled and "on" or "off", #labels))
    for _, label in ipairs(labels) do
        local row = perf.rows[label]
        Msg(string_format("%s calls=%d avg=%.3fms max=%.3fms", label, row.calls,
            row.calls > 0 and row.total / row.calls or 0, row.max))
    end
end

local function HandleDebugArgument(argument)
    local perfCommand = argument:match("^perf%s*(%S*)")
    if perfCommand ~= nil then
        perfCommand = string_lower(perfCommand ~= "" and perfCommand or "show")
        if perfCommand == "on" then perf.enabled = true; Msg("performance instrumentation enabled")
        elseif perfCommand == "off" then perf.enabled = false; Msg("performance instrumentation disabled")
        elseif perfCommand == "reset" then Wipe(perf.rows); Msg("performance counters reset")
        else ShowPerformance() end
        return true
    end
    return false
end

function NTA:RunDebug()
    local module = state.activeModule
    Msg("version=" .. tostring(self.VERSION)
        .. "  spec=" .. tostring(module and module.specKey or "none")
        .. "  specID=" .. tostring(state.activeSpecID or 0))
    Msg("enabled=" .. tostring(self.db and self.db.enabled)
        .. "  combatOnly=" .. tostring(self.db and self.db.combatOnly)
        .. "  voiceEnabled=" .. tostring(self.db and self.db.voiceEnabled)
        .. "  singleAlertMode=" .. tostring(self.db and self.db.singleAlertMode))
    ShowPerformance()
    if diag then
        -- Keep the complete current-spec snapshot in one diagnostics page entry.
        local lines = {}
        WriteDiagnosticSnapshot({ Log = function(_, category, fmt, ...)
            lines[#lines + 1] = category .. " " .. string_format(fmt, ...)
        end })
        DiagLog("snap", "%s", table.concat(lines, "\n"))
    end
end

function NTA._LocalizedSpecName(specID, fallback)
    if type(specID) == "number" then
        local getSpec = C_SpecializationInfo and C_SpecializationInfo.GetSpecialization or GetSpecialization
        local getInfo = C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo or GetSpecializationInfo
        if type(getSpec) == "function" and type(getInfo) == "function" then
            local okIndex, index = pcall(getSpec)
            index = okIndex and PlainNumber(index) or nil
            if index then
                local okInfo, id, name = pcall(getInfo, index)
                if okInfo and PlainNumber(id) == specID and not IsSecret(name) then
                    local accessible = true
                    local canAccess = _G.canaccessvalue
                    if type(canAccess) == "function" then
                        local okAccess, allowed = pcall(canAccess, name)
                        accessible = okAccess and allowed == true
                    end
                    if accessible and type(name) == "string" and name ~= "" then
                        return name
                    end
                end
            end
        end
    end
    return fallback
end

function NTA:HandleSlashCommand(message)
    message = PlainString(message) or ""
    local command, argument = message:match("^%s*(%S*)%s*(.-)%s*$")
    command = string_lower(command or "")

    local module = state.activeModule
    if NEEDS_SUPPORT[command] and not module and not (command == "test" and self.testMode) then
        Msg(L["Your current spec is not supported."])
        return
    end

    if command == "" then
        self:OpenOptions()
    elseif command == "on" then
        self:SetEnabled(true)
        Msg(L["Addon enabled."])
    elseif command == "off" then
        self:SetEnabled(false)
        Msg(L["Addon disabled."])
    elseif command == "toggle" then
        if self.db and self:SetEnabled(not self.db.enabled) then Msg(L["Addon enabled."])
        else Msg(L["Addon disabled."]) end
    elseif command == "test" then
        self:ToggleTestMode()
    elseif command == "center" then
        self:CenterFramePosition()
    elseif command == "unlock" then
        self:SetFrameUnlocked(true)
    elseif command == "lock" then
        self:SetFrameUnlocked(false)
    elseif command == "status" then
        local specName = module and NTA._LocalizedSpecName(state.activeSpecID, module.specName) or L["None"]
        Msg(string_format(L["Current Spec: %s (ID: %s)"], specName, tostring(state.activeSpecID or 0)))
        Msg("  " .. L["Enable Addon"] .. ": " .. tostring(self.db and self.db.enabled or false))
        Msg("  " .. L["Active Profile"] .. ": "
            .. tostring(self.profiles and self.profiles:ActiveName() or "Default"))
        Msg("  " .. L["Test Mode"] .. ": " .. tostring(self.testMode == true))
    elseif command == "reset" then
        local function Reset()
            NTA:RestoreDefaults()
        end
        if self.panel and self.panel.Confirm then
            self.panel:Confirm(L["Restore all settings to defaults?"], Reset)
        else
            Reset()
        end
    elseif command == "resettext" then
        local function ClearText()
            local cleared = NTA:ClearAlertTextOverrides()
            if NTA.panel and NTA.panel.onShow then NTA.panel.onShow() end
            NTA:EvaluateCurrentSpec("reset-text")
            Msg(string_format(L["Custom alert text cleared: %s"], cleared))
        end
        if self.panel and self.panel.Confirm then
            self.panel:Confirm(L["Clear custom alert text in all profiles?"], ClearText)
        else
            ClearText()
        end
    elseif command == "debug" then
        if HandleDebugArgument(string_lower(argument or "")) then return end
        local diagnostics = _G.NemDiagnostics
        if diagnostics then
            if not diagnostics:IsActive() then diagnostics:Start("debug") end
            diagnostics:Mark(PRIMARY_COMMAND .. " debug")
        end
        self:RunDebug()
        if diagnostics then
            diagnostics:Show()
            if type(diagnostics.RenderPages) == "function" and type(diagnostics.ShowPage) == "function" then
                diagnostics:ShowPage(#diagnostics:RenderPages())
            end
        end
    elseif command == "version" then
        Msg(string_format(L["Version: %s"], self.VERSION))
    elseif command == "help" then
        Msg(L["|cffffd700Nem: Tank Alerts — Commands:|r"])
        Msg(CmdLine(PRIMARY_COMMAND, L["Open options"]))
        Msg(CmdLine(PRIMARY_COMMAND .. " on", L["Enable addon"]))
        Msg(CmdLine(PRIMARY_COMMAND .. " off", L["Disable addon"]))
        Msg(CmdLine(PRIMARY_COMMAND .. " toggle", L["Toggle on/off"]))
        Msg(CmdLine(PRIMARY_COMMAND .. " test", L["Toggle test mode"]))
        Msg(CmdLine(PRIMARY_COMMAND .. " center", L["Reset alert anchor to screen center"]))
        Msg(CmdLine(PRIMARY_COMMAND .. " unlock|lock", L["Toggle frame mover"]))
        Msg(CmdLine(PRIMARY_COMMAND .. " status", L["Show current status"]))
        Msg(CmdLine(PRIMARY_COMMAND .. " reset", L["Reset current profile settings"]))
        Msg(CmdLine(PRIMARY_COMMAND .. " resettext", L["Clear custom alert text across all profiles and specs"]))
        Msg(CmdLine(PRIMARY_COMMAND .. " debug", L["Open diagnostics readout"]))
        Msg(CmdLine(PRIMARY_COMMAND .. " version", L["Show addon version"]))
        Msg(CmdLine(PRIMARY_COMMAND .. " help", L["Show this list"]))
        for _, alias in ipairs(COMMAND_ALIASES) do Msg(AliasCmdLine(alias)) end
    else
        Msg(string_format(L["Unknown command '%s'. Type %s help for available commands."], command, PRIMARY_COMMAND))
    end
end

SLASH_NEMTANKALERTS1 = PRIMARY_COMMAND
SLASH_NEMTANKALERTS2 = COMMAND_ALIASES[1]
SLASH_NEMTANKALERTS3 = COMMAND_ALIASES[2]
SlashCmdList.NEMTANKALERTS = function(message)
    NTA:HandleSlashCommand(message)
end
